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
    private final AuditLogService audit;

    public CrudService(JdbcTemplate jdbc, PasswordEncoder passwordEncoder, AuditLogService audit) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
        this.audit = audit;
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
        if (entity.equals("permissions") && !action.equals("read")) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Use the Admin permission matrix");
        }
        String role = jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?", String.class, me.roleId());
        if (role.equalsIgnoreCase("Auditor") && !action.equals("read")) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Auditor accounts are read-only");
        }
        if (role.equalsIgnoreCase("Approver") && !action.equals("read")
                && !(entity.equals("purchase_orders") && action.equals("update"))) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Approvers may only update purchase order approvals");
        }
        if (role.equalsIgnoreCase("Supplier") && !action.equals("read")
                && !(entity.equals("purchase_orders") && action.equals("update"))) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Supplier accounts are read-only except for expected delivery dates");
        }
        if (role.equalsIgnoreCase("Supplier") && me.supplierId() == null) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Supplier account is not linked to a supplier");
        }
        var rows = jdbc.queryForList("SELECT own_only FROM permissions WHERE role_id=? AND entity=? AND can_" + action,
                me.roleId(), entity);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,
                    "You are not allowed to " + action + " " + entity);
        }
        boolean ownOnly=(Boolean) rows.get(0).get("own_only");
        if (role.equalsIgnoreCase("Supplier")
                && List.of("purchase_orders", "purchase_order_items", "goods_receipts").contains(entity)) {
            ownOnly=true;
        }
        return ownOnly;
    }

    String where(Ent entity) { return String.join("=? AND ", entity.pk()) + "=?"; }

    public List<Map<String, Object>> list(String name, Me me) {
        Ent entity = ent(name);
        boolean ownOnly = perm(me, name, "read");
        String sql = "SELECT * FROM " + name;
        List<Object> args = new ArrayList<>();
        if (ownOnly) {
            switch (name) {
                case "purchase_orders" -> {
                    if (me.supplierId() != null) { sql += " WHERE supplier_id=?"; args.add(me.supplierId()); }
                    else { sql += " WHERE employee_id=?"; args.add(me.empId()); }
                }
                case "purchase_order_items", "goods_receipts" -> {
                    if (me.supplierId() != null) { sql += " WHERE po_id IN (SELECT po_id FROM purchase_orders WHERE supplier_id=?)"; args.add(me.supplierId()); }
                    else { sql += " WHERE po_id IN (SELECT po_id FROM purchase_orders WHERE employee_id=?)"; args.add(me.empId()); }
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

    public Map<String,Object> listPage(String name,Me me,int page,int size,String search,String status,
                                      String supplier,String dateFrom,String dateTo,String sort,String direction) {
        Ent entity=ent(name); boolean own=perm(me,name,"read");
        int safePage=Math.min(1_000_000,Math.max(page,0)), safeSize=Math.min(200,Math.max(1,size));
        List<String> filters=new ArrayList<>(); List<Object> args=new ArrayList<>();
        if (own) {
            if (name.equals("purchase_orders")) {
                if (me.supplierId()!=null) { filters.add("supplier_id=?"); args.add(me.supplierId()); }
                else { filters.add("employee_id=?"); args.add(me.empId()); }
            } else if (List.of("purchase_order_items","goods_receipts").contains(name)) {
                if (me.supplierId()!=null) { filters.add("po_id IN(SELECT po_id FROM purchase_orders WHERE supplier_id=?)"); args.add(me.supplierId()); }
                else { filters.add("po_id IN(SELECT po_id FROM purchase_orders WHERE employee_id=?)"); args.add(me.empId()); }
            } else throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Own-only access is not configured for "+name);
        }
        if(name.equals("items")) filters.add("is_active=TRUE");
        if (search!=null&&!search.isBlank()) {
            List<String> cols=searchColumns(name);
            if (!cols.isEmpty()) { filters.add("("+String.join(" OR ",cols.stream().map(c->"CAST("+c+" AS TEXT) ILIKE ?").toList())+")"); for(int i=0;i<cols.size();i++) args.add("%"+search.trim()+"%"); }
        }
        if (status!=null&&!status.isBlank()&&name.equals("purchase_orders")) { filters.add("status=?");args.add(status); }
        if (supplier!=null&&!supplier.isBlank()&&name.equals("purchase_orders")) { filters.add("supplier_id=?");args.add(Long.valueOf(supplier)); }
        if (dateFrom!=null&&!dateFrom.isBlank()&&List.of("purchase_orders","goods_receipts","supplier_returns").contains(name)) { filters.add((name.equals("purchase_orders")?"order_date":name.equals("goods_receipts")?"receipt_date":"return_date")+">=?");args.add(LocalDate.parse(dateFrom)); }
        if (dateTo!=null&&!dateTo.isBlank()&&List.of("purchase_orders","goods_receipts","supplier_returns").contains(name)) { filters.add((name.equals("purchase_orders")?"order_date":name.equals("goods_receipts")?"receipt_date":"return_date")+"<=?");args.add(LocalDate.parse(dateTo)); }
        String where=filters.isEmpty()?"":" WHERE "+String.join(" AND ",filters);
        long total=num("SELECT COUNT(*) FROM "+name+where,args.toArray());
        List<Object> pagedArgs=new ArrayList<>(args);pagedArgs.add(safeSize);pagedArgs.add(safePage*safeSize);
        List<String> allowedSort=new ArrayList<>(jdbc.queryForList("SELECT column_name FROM information_schema.columns " +
                "WHERE table_schema=current_schema() AND table_name=?",String.class,name));
        if(name.equals("purchase_orders")) allowedSort.add("total");
        String order=sort!=null&&allowedSort.contains(sort)
                ? ("total".equals(sort) ? "(SELECT COALESCE(SUM(quantity*unit_cost),0) FROM purchase_order_items WHERE po_id=purchase_orders.po_id)" : sort)
                : String.join(",",entity.pk());
        String dir="desc".equalsIgnoreCase(direction)?"DESC":"ASC";
        var rows=jdbc.queryForList("SELECT * FROM "+name+where+" ORDER BY "+order+" "+dir+" LIMIT ? OFFSET ?",pagedArgs.toArray());
        for(var row:rows) {
            row.remove("password_hash");
            row.replaceAll((column,value)->value instanceof java.sql.Date date?date.toString():value);
            if(name.equals("purchase_orders")) row.put("total",total(row.get("po_id")));
        }
        return Map.of("rows",rows,"total",total,"page",safePage,"size",safeSize);
    }

    private List<String> searchColumns(String name) {
        return switch(name) {
            case "items" -> List.of("sku","name","barcode");
            case "categories" -> List.of("name","description");
            case "suppliers" -> List.of("name","contact_email","phone");
            case "employees" -> List.of("name","email","position");
            case "purchase_orders" -> List.of("po_number","status","notes");
            case "purchase_order_items" -> List.of("CAST(po_id AS TEXT)","CAST(item_id AS TEXT)");
            case "goods_receipts" -> List.of("CAST(receipt_id AS TEXT)","CAST(po_id AS TEXT)","CAST(item_id AS TEXT)");
            case "supplier_items" -> List.of("CAST(supplier_id AS TEXT)","CAST(item_id AS TEXT)");
            case "supplier_returns" -> List.of("reason","CAST(po_id AS TEXT)","CAST(item_id AS TEXT)");
            case "stock_movements" -> List.of("type","reason","CAST(item_id AS TEXT)");
            case "locations" -> List.of("code","description");
            case "item_locations" -> List.of("CAST(item_id AS TEXT)","CAST(location_id AS TEXT)");
            case "audit_log" -> List.of("action","entity","record_key","details");
            case "permissions" -> List.of("entity");
            case "users" -> List.of("username","status");
            case "roles" -> List.of("name");
            default -> List.of();
        };
    }

    Map<String, Object> fetch(Ent entity, String key) {
        String[] parts = key.split("~");
        List<Object> values = new ArrayList<>();
        for (int i = 0; i < entity.pk().size(); i++) {
            String column = entity.pk().get(i);
            Field field = entity.fields().stream().filter(item -> item.c().equals(column)).findFirst().orElse(null);
            values.add(field != null && field.kind().equals("enum") ? parts[i] : Long.valueOf(parts[i]));
        }
        var rows = jdbc.queryForList("SELECT * FROM " + entity.name() + " WHERE " + where(entity), values.toArray());
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Record not found");
        return new LinkedHashMap<>(rows.get(0));
    }

    Map<String, Object> parse(Ent entity, Map<String, Object> body, boolean edit) {
        Map<String, Object> values = new LinkedHashMap<>();
        for (Field field : entity.fields()) {
            String column = field.c();
            if (edit && entity.ro().contains(column)) continue;
            // Preserve omitted fields so callers can make narrow updates, such as
            // a supplier confirming only the expected delivery date.
            if (edit && !body.containsKey(column)) continue;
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
            if (entity.name().equals("purchase_order_items") && column.equals("unit_cost") && empty && !edit) {
                var supplier = jdbc.queryForObject("SELECT supplier_id FROM purchase_orders WHERE po_id=?",Long.class,body.get("po_id"));
                var prices = jdbc.queryForList("SELECT price FROM supplier_items WHERE supplier_id=? AND item_id=?",supplier,body.get("item_id"));
                if (!prices.isEmpty()) { values.put(column, prices.get(0).get("price")); continue; }
                fail("Enter a unit cost or configure a supplier item price");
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
        if (name.equals("audit_log")) throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Audit records are read-only");
        if (name.equals("stock_movements")) throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Use the stock adjustment endpoint");
        if (name.equals("permissions")) throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Use the Admin permission matrix");
        if (name.equals("users")) throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Use registration and Admin account-management endpoints");
        boolean ownOnly = perm(me, name, action);
        Map<String, Object> old = key == null ? null : fetch(entity, key);
        if (name.equals("items") && action.equals("delete") && exists(
                "SELECT 1 FROM stock_movements WHERE item_id=? UNION ALL " +
                "SELECT 1 FROM purchase_order_items WHERE item_id=? UNION ALL " +
                "SELECT 1 FROM supplier_items WHERE item_id=? UNION ALL " +
                "SELECT 1 FROM item_locations WHERE item_id=? LIMIT 1",
                old.get("item_id"),old.get("item_id"),old.get("item_id"),old.get("item_id"))) {
            jdbc.update("UPDATE items SET is_active=FALSE WHERE item_id=?",old.get("item_id"));
            audit.write(me.userId(),"DELETE","items",key,"Archived product with inventory history");
            return;
        }
        Map<String, Object> values = action.equals("delete")
                ? new LinkedHashMap<>() : parse(entity, body, old != null);
        if (action.equals("update") && values.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "No editable fields were provided");
        }
        Map<String, Object> merged = new LinkedHashMap<>();
        if (old != null) merged.putAll(old);
        merged.putAll(values);
        if (ownOnly) own(name, merged, old, values, me);
        specialPermissions(action,name,values,old,me);
        merged.putAll(values);
        rules(action, name, merged, old, me);

        long openingStock = 0;
        if (name.equals("items") && action.equals("create")) {
            if (values.get("stock_qty") == null) values.put("stock_qty", 0L);
            openingStock = n(values.get("stock_qty"));
            values.put("stock_qty", 0L);
            merged.put("stock_qty", 0L);
        }

        if (name.equals("purchase_orders") && action.equals("create")) {
            values.put("po_number", nextPoNumber());
            merged.putAll(values);
        }

        if (action.equals("create")) {
            jdbc.update("INSERT INTO " + name + "(" + String.join(",", values.keySet()) + ") VALUES(" +
                    String.join(",", Collections.nCopies(values.size(), "?")) + ")", values.values().toArray());
            if(entity.pk().size()==1&&!values.containsKey(entity.pk().get(0))) {
                String pk=entity.pk().get(0);
                Long generated=jdbc.queryForObject("SELECT currval(pg_get_serial_sequence('"+name+"','"+pk+"'))",Long.class);
                values.put(pk,generated);merged.put(pk,generated);
            }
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
        post(action, name, merged, old, me);
        if (name.equals("items") && action.equals("create") && openingStock > 0) {
            long itemId = num("SELECT item_id FROM items WHERE sku=?", values.get("sku"));
            movement(itemId,"COUNT",openingStock,"Opening stock","items",itemId,me.userId());
        }
        String recordKey = key;
        if (action.equals("create")) recordKey = createdKey(name, values);
        audit.write(me.userId(), action.toUpperCase(), name, recordKey,
                action.equals("delete") ? "Deleted record" : "Saved record");
    }

    void specialPermissions(String action,String name,Map<String,Object> values,Map<String,Object> old,Me me) {
        if (old == null || !action.equals("update")) return;
        String role = jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,me.roleId());
        if (role.equalsIgnoreCase("Supplier") && name.equals("purchase_orders")) {
            for (String key: values.keySet()) if (!key.equals("expected_date") && !same(values.get(key),old.get(key)))
                throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Supplier users may only confirm the expected delivery date");
        }
        if (role.equalsIgnoreCase("Approver") && name.equals("purchase_orders")) {
            String next=String.valueOf(values.get("status"));
            if (!"Pending Approval".equals(old.get("status")) || !List.of("Approved","Rejected").contains(next))
                throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Approvers may only approve or reject pending orders");
            for(String field:values.keySet()) if(!List.of("status","cancel_reason").contains(field)&&!same(values.get(field),old.get(field)))
                throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Approvers may only change approval status and reason");
            if (Objects.equals(old.get("employee_id"),me.empId()))
                throw new ResponseStatusException(HttpStatus.FORBIDDEN,"You cannot approve your own order");
            if ("Rejected".equals(next)) {
                String reason=values.get("cancel_reason")==null?"":String.valueOf(values.get("cancel_reason"));
                if (reason.isBlank()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Rejection reason is required");
                values.put("status","Draft");
            } else values.put("approved_by",me.userId());
            values.put("approved_at",java.time.OffsetDateTime.now());
        }
    }

    private boolean same(Object a,Object b) { return Objects.equals(a == null ? null : a.toString(),b == null ? null : b.toString()); }

    private String nextPoNumber() {
        int year=java.time.LocalDate.now().getYear();
        jdbc.execute("SELECT pg_advisory_xact_lock("+year+")");
        Integer next=jdbc.queryForObject("SELECT COALESCE(MAX(CAST(SPLIT_PART(po_number,'-',3) AS INTEGER)),0)+1 " +
                "FROM purchase_orders WHERE po_number LIKE ?",Integer.class,"PO-"+year+"-%");
        return "PO-"+year+"-"+String.format("%04d",next);
    }

    private String createdKey(String name,Map<String,Object> values) {
        if (Registry.ENT.get(name).pk().size()>1) return String.join("~",Registry.ENT.get(name).pk().stream().map(k->String.valueOf(values.get(k))).toList());
        String pk=Registry.ENT.get(name).pk().get(0);
        if (values.containsKey(pk)) return String.valueOf(values.get(pk));
        if (name.equals("items")) return String.valueOf(jdbc.queryForObject("SELECT item_id FROM items WHERE sku=?",Long.class,values.get("sku")));
        if (name.equals("purchase_orders")) return String.valueOf(jdbc.queryForObject("SELECT po_id FROM purchase_orders WHERE po_number=?",Long.class,values.get("po_number")));
        if (name.equals("users")) return String.valueOf(jdbc.queryForObject("SELECT user_id FROM users WHERE username=?",Long.class,values.get("username")));
        return "created";
    }

    private void movement(long itemId,String type,long delta,String reason,String refTable,long refId,long userId) {
        jdbc.update("INSERT INTO stock_movements(item_id,type,qty_change,reason,ref_table,ref_id,user_id) VALUES(?,?,?,?,?,?,?)",
                itemId,type,delta,reason,refTable,refId,userId);
    }

    /** Own-only accounts can only create or change their own purchase records. */
    void own(String name, Map<String, Object> merged, Map<String, Object> old,
             Map<String, Object> values, Me me) {
        if (name.equals("purchase_orders")) {
            if (old != null) {
                Object owner=me.supplierId()!=null?old.get("supplier_id"):old.get("employee_id");
                Object actor=me.supplierId()!=null?me.supplierId():me.empId();
                if (!Objects.equals(owner, actor)) throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Not your record");
            }
            if (me.supplierId()!=null) { values.put("supplier_id",me.supplierId()); merged.put("supplier_id",me.supplierId()); }
            else { values.put("employee_id", me.empId()); merged.put("employee_id", me.empId()); }
        }
        if (name.equals("purchase_order_items")) {
            String ownerColumn=me.supplierId()!=null?"supplier_id":"employee_id";
            Object owner=me.supplierId()!=null?me.supplierId():me.empId();
            var order = jdbc.queryForList("SELECT "+ownerColumn+" FROM purchase_orders WHERE po_id=?", merged.get("po_id"));
            if (order.isEmpty() || !Objects.equals(order.get(0).get(ownerColumn), owner)) {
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
                    String next = String.valueOf(values.get("status")), current = String.valueOf(old.get("status"));
                    String actorRole=jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,me.roleId());
                    if (in(current, "Received", "Cancelled")) fail("A " + current + " order is final");
                    if ("Draft".equals(current) && "Pending Approval".equals(next)) {
                        if (!hasLines(values.get("po_id"))) fail("Add at least one line before submitting");
                    } else if ("Draft".equals(current) && "Approved".equals(next)) {
                        if (!hasLines(values.get("po_id"))) fail("Add at least one line before approval");
                        if (total(values.get("po_id")).compareTo(approvalLimit()) > 0) fail("This order requires Approver review");
                        values.put("approved_by",me.userId());
                        values.put("approved_at",java.time.OffsetDateTime.now());
                    } else if ("Pending Approval".equals(current) && "Draft".equals(next)
                            && values.get("cancel_reason") != null) {
                        if (!actorRole.equalsIgnoreCase("Approver")) fail("Only an Approver can reject an order");
                    } else if ("Pending Approval".equals(current) && "Approved".equals(next)) {
                        if (!actorRole.equalsIgnoreCase("Approver")) fail("Only an Approver can approve this order");
                        values.put("approved_by",me.userId());
                        values.put("approved_at",java.time.OffsetDateTime.now());
                    } else if ("Approved".equals(current) && "Ordered".equals(next)) {
                        if (!hasLines(values.get("po_id"))) fail("Add at least one line before ordering");
                    } else if (!"Cancelled".equals(next)) {
                        fail("Invalid purchase order status transition: " + current + " to " + next);
                    }
                    if ("Cancelled".equals(next)) {
                        if (exists("SELECT 1 FROM goods_receipts WHERE po_id=?", values.get("po_id"))) fail("Cannot cancel an order that has receipts");
                        if (values.get("cancel_reason")==null||String.valueOf(values.get("cancel_reason")).isBlank()) fail("Cancellation reason is required");
                    }
                } else if (action.equals("update") && !"Draft".equals(old.get("status"))) {
                    String role=jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,me.roleId());
                    if (!List.of("Approver","Supplier").contains(role)) fail("Only Draft orders can be edited");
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
            case "supplier_returns" -> validateReturn(action,values,old);
            case "item_locations" -> validateLocation(action,values,old);
            default -> { }
        }
    }

    private boolean hasLines(Object poId) { return exists("SELECT 1 FROM purchase_order_items WHERE po_id=?",poId); }
    private java.math.BigDecimal total(Object poId) {
        return jdbc.queryForObject("SELECT COALESCE(SUM(quantity*unit_cost),0) FROM purchase_order_items WHERE po_id=?",java.math.BigDecimal.class,poId);
    }
    private java.math.BigDecimal approvalLimit() {
        return new java.math.BigDecimal(jdbc.queryForObject("SELECT setting_value FROM settings WHERE setting_key='approval_limit'",String.class));
    }

    private void validateReturn(String action,Map<String,Object> values,Map<String,Object> old) {
        if (action.equals("delete")) return;
        long qty=n(values.get("qty"));
        if (qty<=0) fail("Return quantity must be positive");
        long returned=num("SELECT COALESCE(SUM(qty),0) FROM supplier_returns WHERE po_id=? AND item_id=? AND return_id<>?",
                values.get("po_id"),values.get("item_id"),old==null?-1L:n(old.get("return_id")));
        long received=num("SELECT COALESCE(SUM(received_qty),0) FROM goods_receipts WHERE po_id=? AND item_id=?",
                values.get("po_id"),values.get("item_id"));
        if (returned+qty>received) fail("Supplier return exceeds received quantity");
        long stock=jdbc.queryForObject("SELECT stock_qty FROM items WHERE item_id=? FOR UPDATE",Long.class,values.get("item_id"));
        if (qty>stock) fail("Supplier return exceeds current stock");
    }

    private void validateLocation(String action,Map<String,Object> values,Map<String,Object> old) {
        if(action.equals("delete")) return;
        long itemId=n(values.get("item_id")), qty=n(values.get("qty"));
        long other=num("SELECT COALESCE(SUM(qty),0) FROM item_locations WHERE item_id=? AND location_id<>?",
                itemId,old==null?-1L:n(old.get("location_id")));
        long stock=jdbc.queryForObject("SELECT stock_qty FROM items WHERE item_id=? FOR UPDATE",Long.class,itemId);
        if (other+qty>stock) fail("Location quantities cannot exceed item stock");
    }

    private void validateReceipt(String action, Map<String, Object> values, Map<String, Object> old) {
        if (action.equals("delete")) {
            if (num("SELECT stock_qty FROM items WHERE item_id=?", old.get("item_id")) < n(old.get("received_qty"))) {
                fail("Cannot delete: stock is already below this receipt's quantity");
            }
            return;
        }
        var lines = jdbc.queryForList("SELECT quantity FROM purchase_order_items WHERE po_id=? AND item_id=? FOR UPDATE",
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
    void post(String action, String name, Map<String, Object> values, Map<String, Object> old, Me me) {
        if (name.equals("goods_receipts")) {
            boolean keep=old!=null&&!action.equals("delete")&&Objects.equals(old.get("item_id"),values.get("item_id"));
            if(keep) movement(n(values.get("item_id")),"RECEIPT",n(values.get("received_qty"))-n(old.get("received_qty")),"Receipt correction","goods_receipts",n(values.get("receipt_id")),me.userId());
            else {
                if (old != null) movement(n(old.get("item_id")),"RECEIPT",-n(old.get("received_qty")),"Receipt reversal","goods_receipts",n(old.get("receipt_id")),me.userId());
                if (!action.equals("delete")) movement(n(values.get("item_id")),"RECEIPT",n(values.get("received_qty")),"Goods receipt","goods_receipts",n(values.get("receipt_id")),me.userId());
            }
        } else if (name.equals("supplier_returns")) {
            boolean keep=old!=null&&!action.equals("delete")&&Objects.equals(old.get("item_id"),values.get("item_id"));
            if(keep) movement(n(values.get("item_id")),"RETURN",n(old.get("qty"))-n(values.get("qty")),String.valueOf(values.get("reason")),"supplier_returns",n(values.get("return_id")),me.userId());
            else {
                if (old != null) movement(n(old.get("item_id")),"RETURN",n(old.get("qty")),"Return reversal","supplier_returns",n(old.get("return_id")),me.userId());
                if (!action.equals("delete")) movement(n(values.get("item_id")),"RETURN",-n(values.get("qty")),String.valueOf(values.get("reason")),"supplier_returns",n(values.get("return_id")),me.userId());
            }
            return;
        } else return;
        Object orderId = values.get("po_id");
        if (orderId == null && old != null) orderId=old.get("po_id");
        String status = jdbc.queryForObject("SELECT status FROM purchase_orders WHERE po_id=?", String.class, orderId);
        if (in(status, "Ordered", "Partially Received", "Received")) {
            long open = num("SELECT COUNT(*) FROM purchase_order_items l WHERE l.po_id=? AND l.quantity > " +
                    "(SELECT COALESCE(SUM(received_qty),0) FROM goods_receipts g WHERE g.po_id=l.po_id AND g.item_id=l.item_id)", orderId);
            long received = num("SELECT COUNT(*) FROM goods_receipts WHERE po_id=?", orderId);
            jdbc.update("UPDATE purchase_orders SET status=? WHERE po_id=?",
                    open == 0 ? "Received" : received > 0 ? "Partially Received" : "Ordered", orderId);
                audit.write(me.userId(),"UPDATE","purchase_orders",String.valueOf(orderId),
                        "Receipt changed order status to "+(open == 0 ? "Received" : received > 0 ? "Partially Received" : "Ordered"));
        }
    }


    @Transactional
    public void adjustStock(long itemId,long qty,String type,String reason,Me me,boolean count) {
        if (reason == null || reason.isBlank()) fail("Reason is required");
        if (!List.of("ADJUSTMENT","COUNT").contains(type)) fail("Invalid adjustment type");
        var item=jdbc.queryForMap("SELECT stock_qty,capacity FROM items WHERE item_id=? AND is_active=TRUE FOR UPDATE",itemId);
        long current=n(item.get("stock_qty"));
        long delta=count ? qty-current : qty;
        long next=current+delta;
        if(next<0||next>n(item.get("capacity"))) fail("Stock must stay between zero and capacity ("+item.get("capacity")+")");
        movement(itemId,type,delta,reason,count?"stock_count":"stock_adjustments",itemId,me.userId());
        audit.write(me.userId(),"STOCK_"+type,"items",String.valueOf(itemId),"quantity change="+delta+"; reason="+reason);
    }

    @Transactional
    public List<Map<String,Object>> suggestReorder(Me me) {
        perm(me,"purchase_orders","create");
        var rows=jdbc.queryForList("SELECT DISTINCT ON(i.item_id) i.item_id,i.stock_qty,i.reorder_level,s.supplier_id,si.price " +
                "FROM items i JOIN supplier_items si ON si.item_id=i.item_id JOIN suppliers s ON s.supplier_id=si.supplier_id " +
                "WHERE i.is_active=TRUE AND i.stock_qty<=i.reorder_level ORDER BY i.item_id,si.price,s.supplier_id");
        Map<Long,List<Map<String,Object>>> grouped=new LinkedHashMap<>();
        for(var row:rows) grouped.computeIfAbsent(((Number)row.get("supplier_id")).longValue(),id->new ArrayList<>()).add(row);
        List<Map<String,Object>> created=new ArrayList<>();
        for(var group:grouped.entrySet()) {
            Long employee=me.empId();
            if(employee==null) employee=jdbc.queryForObject("SELECT employee_id FROM users WHERE user_id=?",Long.class,me.userId());
            if(employee==null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Assign an employee to this user before creating orders");
            long supplierId=group.getKey(); String number=nextPoNumber();
            Long poId=jdbc.queryForObject("INSERT INTO purchase_orders(po_number,supplier_id,employee_id,order_date,status) VALUES(?,?,?,CURRENT_DATE,'Draft') RETURNING po_id",
                    Long.class,number,supplierId,employee);
            for(var row:group.getValue()) {
                long itemId=((Number)row.get("item_id")).longValue();
                long quantity=Math.max(1,((Number)row.get("reorder_level")).longValue()-((Number)row.get("stock_qty")).longValue());
                jdbc.update("INSERT INTO purchase_order_items(po_id,item_id,quantity,unit_cost) VALUES(?,?,?,?)",poId,itemId,quantity,row.get("price"));
            }
            created.add(Map.of("po_id",poId,"po_number",number,"supplier_id",supplierId,"lines",group.getValue().size()));
            audit.write(me.userId(),"CREATE","purchase_orders",String.valueOf(poId),"Suggest reorder created "+number);
        }
        return created;
    }
}
