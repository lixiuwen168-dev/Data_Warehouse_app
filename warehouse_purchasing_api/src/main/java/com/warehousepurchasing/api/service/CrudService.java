package com.warehousepurchasing.api.service;

import com.warehousepurchasing.api.domain.Registry;
import com.warehousepurchasing.api.domain.Registry.Ent;
import com.warehousepurchasing.api.domain.Registry.Field;
import com.warehousepurchasing.api.security.Me;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Collections;

@Service
public class CrudService {
    private final JdbcTemplate jdbc;
    private final PasswordEncoder passwordEncoder;

    public CrudService(JdbcTemplate jdbc, PasswordEncoder passwordEncoder) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
    }

    static void fail(String message) { throw new IllegalArgumentException(message); }
    static long n(Object value) { return ((Number) value).longValue(); }
    static boolean in(Object value, String... options) { return Arrays.asList(options).contains(value); }
    static LocalDate ld(Object value) {
        return value instanceof LocalDate date ? date : ((java.sql.Date) value).toLocalDate();
    }

    boolean exists(String sql, Object... args) { return !jdbc.queryForList(sql, args).isEmpty(); }
    long num(String sql, Object... args) { return jdbc.queryForObject(sql, Long.class, args); }

    Ent ent(String name) {
        Ent entity = Registry.ENT.get(name);
        if (entity == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Unknown entity");
        return entity;
    }

    /** Checks the action permission and returns whether it is limited to owned records. */
    boolean perm(Me me, String entity, String action) {
        var rows = jdbc.queryForList("SELECT own_only FROM permissions WHERE role_id=? AND entity=? AND can_" + action,
                me.roleId(), entity);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,
                    "You are not allowed to " + action + " " + entity);
        }
        return (Boolean) rows.get(0).get("own_only");
    }

    String where(Ent entity) { return String.join("=? AND ", entity.pk()) + "=?"; }

    public List<Map<String, Object>> list(String name, Me me) {
        Ent entity = ent(name);
        boolean ownOnly = perm(me, name, "read");
        String sql = "SELECT * FROM " + name;
        List<Object> args = new ArrayList<>();
        if (ownOnly) {
            switch (name) {
                case "purchase_orders" -> { sql += " WHERE employee_id=?"; args.add(me.empId()); }
                case "purchase_order_items", "goods_receipts" -> {
                    sql += " WHERE po_id IN (SELECT po_id FROM purchase_orders WHERE employee_id=?)";
                    args.add(me.empId());
                }
                default -> throw new ResponseStatusException(HttpStatus.FORBIDDEN,
                        "Own-only access is not configured for " + name);
            }
        }
        var rows = jdbc.queryForList(sql + " ORDER BY " + String.join(",", entity.pk()), args.toArray());
        for (var row : rows) {
            row.remove("password_hash");
            row.replaceAll((column, value) -> value instanceof java.sql.Date date ? date.toString() : value);
        }
        return rows;
    }

    Map<String, Object> fetch(Ent entity, String key) {
        String[] parts = key.split("~");
        List<Object> values = new ArrayList<>();
        for (int i = 0; i < entity.pk().size(); i++) {
            String column = entity.pk().get(i);
            Field field = entity.f().stream().filter(item -> item.c().equals(column)).findFirst().orElse(null);
            values.add(field != null && field.kind().equals("enum") ? parts[i] : Long.valueOf(parts[i]));
        }
        var rows = jdbc.queryForList("SELECT * FROM " + entity.name() + " WHERE " + where(entity), values.toArray());
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Record not found");
        return new LinkedHashMap<>(rows.get(0));
    }

    Map<String, Object> parse(Ent entity, Map<String, Object> body, boolean edit) {
        Map<String, Object> values = new LinkedHashMap<>();
        for (Field field : entity.f()) {
            String column = field.c();
            if (edit && entity.ro().contains(column)) continue;
            Object value = body.get(column);
            boolean empty = value == null || value.toString().isBlank();
            if (field.kind().equals("bool")) {
                values.put(column, "true".equals(String.valueOf(value)));
                continue;
            }
            if (field.kind().equals("password")) {
                if (!empty) values.put("password_hash", passwordEncoder.encode(value.toString()));
                else if (!edit) fail("Password is required");
                continue;
            }
            if (empty) {
                if (field.req()) fail(field.label() + " is required");
                values.put(column, null);
                continue;
            }
            String text = value.toString().trim();
            values.put(column, switch (field.kind()) {
                case "int", "select" -> Long.valueOf(text);
                case "num" -> new java.math.BigDecimal(text);
                case "date" -> LocalDate.parse(text);
                default -> text;
            });
        }
        return values;
    }

    @Transactional
    public void save(String action, String name, String key, Map<String, Object> body, Me me) {
        Ent entity = ent(name);
        boolean ownOnly = perm(me, name, action);
        Map<String, Object> old = key == null ? null : fetch(entity, key);
        Map<String, Object> values = action.equals("delete")
                ? new LinkedHashMap<>() : parse(entity, body, old != null);
        Map<String, Object> merged = new LinkedHashMap<>();
        if (old != null) merged.putAll(old);
        merged.putAll(values);
        if (ownOnly) own(name, merged, old, values, me);
        rules(action, name, merged, old, me);

        if (action.equals("create")) {
            jdbc.update("INSERT INTO " + name + "(" + String.join(",", values.keySet()) + ") VALUES(" +
                    String.join(",", Collections.nCopies(values.size(), "?")) + ")", values.values().toArray());
        } else {
            Object[] primaryKey = entity.pk().stream().map(old::get).toArray();
            if (action.equals("update")) {
                List<Object> args = new ArrayList<>(values.values());
                args.addAll(Arrays.asList(primaryKey));
                jdbc.update("UPDATE " + name + " SET " + String.join("=?,", values.keySet()) + "=? WHERE " +
                        where(entity), args.toArray());
            } else {
                jdbc.update("DELETE FROM " + name + " WHERE " + where(entity), primaryKey);
            }
        }
        post(action, name, merged, old);
    }

    /** Own-only accounts can only create or change their own purchase records. */
    void own(String name, Map<String, Object> merged, Map<String, Object> old,
             Map<String, Object> values, Me me) {
        if (name.equals("purchase_orders")) {
            if (old != null && !Objects.equals(n(old.get("employee_id")), me.empId())) {
                throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Not your record");
            }
            values.put("employee_id", me.empId());
            merged.put("employee_id", me.empId());
        }
        if (name.equals("purchase_order_items")) {
            var order = jdbc.queryForList("SELECT employee_id FROM purchase_orders WHERE po_id=?", merged.get("po_id"));
            if (order.isEmpty() || !Objects.equals(n(order.get(0).get("employee_id")), me.empId())) {
                throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Not your record");
            }
        }
    }

    void rules(String action, String name, Map<String, Object> values, Map<String, Object> old, Me me) {
        switch (name) {
            case "purchase_orders" -> {
                if (action.equals("delete")) {
                    if (!in(old.get("status"), "Draft", "Cancelled")) fail("Only Draft or Cancelled orders can be deleted");
                } else if (action.equals("create")) {
                    if (!"Draft".equals(values.get("status"))) fail("New orders must start as Draft");
                } else if (!Objects.equals(values.get("status"), old.get("status"))) {
                    String next = (String) values.get("status"), current = (String) old.get("status");
                    if (in(current, "Received", "Cancelled")) fail("A " + current + " order is final");
                    if (in(next, "Partially Received", "Received")) fail("Received statuses are set automatically by goods receipts");
                    if (next.equals("Draft") || (next.equals("Ordered") && !current.equals("Draft"))) fail("Status cannot move backwards");
                    if (next.equals("Ordered") && !exists("SELECT 1 FROM purchase_order_items WHERE po_id=?", values.get("po_id"))) fail("Add at least one line before ordering");
                    if (next.equals("Cancelled") && exists("SELECT 1 FROM goods_receipts WHERE po_id=?", values.get("po_id"))) fail("Cannot cancel an order that has receipts");
                }
            }
            case "purchase_order_items" -> {
                var status = jdbc.queryForList("SELECT status FROM purchase_orders WHERE po_id=?", values.get("po_id"));
                if (!status.isEmpty() && !"Draft".equals(status.get(0).get("status"))) fail("Order lines can only be changed while the order is Draft");
            }
            case "items" -> {
                if (action.equals("update") && n(values.get("capacity")) < n(old.get("stock_qty"))) fail("Capacity cannot be below current stock");
            }
            case "users" -> {
                if (action.equals("delete") && n(old.get("user_id")) == me.userId()) fail("You cannot delete your own account");
            }
            case "goods_receipts" -> validateReceipt(action, values, old);
            default -> { }
        }
    }

    private void validateReceipt(String action, Map<String, Object> values, Map<String, Object> old) {
        if (action.equals("delete")) {
            if (num("SELECT stock_qty FROM items WHERE item_id=?", old.get("item_id")) < n(old.get("received_qty"))) {
                fail("Cannot delete: stock is already below this receipt's quantity");
            }
            return;
        }
        var lines = jdbc.queryForList("SELECT quantity FROM purchase_order_items WHERE po_id=? AND item_id=?",
                values.get("po_id"), values.get("item_id"));
        if (lines.isEmpty()) fail("That item is not on that purchase order");
        var order = jdbc.queryForMap("SELECT status,order_date FROM purchase_orders WHERE po_id=?", values.get("po_id"));
        if (!in(order.get("status"), "Ordered", "Partially Received")) fail("Cannot receive goods against a " + order.get("status") + " order");
        if (ld(values.get("receipt_date")).isBefore(ld(order.get("order_date")))) fail("Receipt date cannot be before the order date");
        long quantity = n(values.get("received_qty"));
        if (quantity <= 0) fail("Received quantity must be positive");
        long prior = num("SELECT COALESCE(SUM(received_qty),0) FROM goods_receipts WHERE po_id=? AND item_id=? AND receipt_id<>?",
                values.get("po_id"), values.get("item_id"), old == null ? -1L : n(old.get("receipt_id")));
        long ordered = n(lines.get(0).get("quantity"));
        if (prior + quantity > ordered) fail("Quantity exceeds order: ordered " + ordered + ", already received " + prior);
        var item = jdbc.queryForMap("SELECT stock_qty,capacity FROM items WHERE item_id=?", values.get("item_id"));
        long newStock = n(item.get("stock_qty")) - (old == null ? 0 : n(old.get("received_qty"))) + quantity;
        if (newStock > n(item.get("capacity"))) fail("Warehouse capacity exceeded: stock would be " + newStock + ", capacity " + n(item.get("capacity")));
        if (newStock < 0) fail("Stock would go negative");
    }

    /** Updates inventory and purchase order status after a goods receipt change. */
    void post(String action, String name, Map<String, Object> values, Map<String, Object> old) {
        if (!name.equals("goods_receipts")) return;
        long delta = (action.equals("delete") ? 0 : n(values.get("received_qty"))) -
                (old == null ? 0 : n(old.get("received_qty")));
        jdbc.update("UPDATE items SET stock_qty=stock_qty+? WHERE item_id=?", delta, values.get("item_id"));
        Object orderId = values.get("po_id");
        String status = jdbc.queryForObject("SELECT status FROM purchase_orders WHERE po_id=?", String.class, orderId);
        if (in(status, "Ordered", "Partially Received", "Received")) {
            long open = num("SELECT COUNT(*) FROM purchase_order_items l WHERE l.po_id=? AND l.quantity > " +
                    "(SELECT COALESCE(SUM(received_qty),0) FROM goods_receipts g WHERE g.po_id=l.po_id AND g.item_id=l.item_id)", orderId);
            long received = num("SELECT COUNT(*) FROM goods_receipts WHERE po_id=?", orderId);
            jdbc.update("UPDATE purchase_orders SET status=? WHERE po_id=?",
                    open == 0 ? "Received" : received > 0 ? "Partially Received" : "Ordered", orderId);
        }
    }
}
