package com.warehousepurchasing.api.domain;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Entity metadata shared by API validation and the Flutter generated forms. */
public final class Registry {
    public record Field(String c, String label, String kind, String ref, boolean req, List<String> options) {}
    public record Ent(String name, List<String> pk, List<String> ro, List<Field> fields) {}

    public static final Map<String, String[]> REF = Map.of(
            "categories", new String[]{"category_id", "name"},
            "suppliers", new String[]{"supplier_id", "name"},
            "employees", new String[]{"employee_id", "name"},
            "items", new String[]{"item_id", "CONCAT(sku, ' ', name)"},
            "purchase_orders", new String[]{"po_id", "po_number"},
            "roles", new String[]{"role_id", "name"},
            "locations", new String[]{"location_id", "code"});
    static final List<String> STATUS = List.of("Draft", "Pending Approval", "Approved", "Rejected",
            "Ordered", "Partially Received", "Received", "Cancelled");
    public static final Map<String, Ent> ENT = new LinkedHashMap<>();

    static Field t(String c, String l) { return new Field(c, l, "text", null, true, null); }
    static Field o(String c, String l) { return new Field(c, l, "text", null, false, null); }
    static Field k(String c, String l, String kind) { return new Field(c, l, kind, null, true, null); }
    static Field sel(String c, String l, String ref, boolean req) { return new Field(c, l, "select", ref, req, null); }
    static void add(String n, List<String> pk, List<String> ro, Field... f) {
        ENT.put(n, new Ent(n, pk, ro, List.of(f)));
    }

    static {
        add("categories", List.of("category_id"), List.of(), t("name", "Name"), o("description", "Description"));
        add("items", List.of("item_id"), List.of("stock_qty"), t("sku", "SKU"), t("name", "Name"),
                sel("category_id", "Category", "categories", true), t("unit", "Unit"),
                new Field("stock_qty", "Current stock", "int", null, false, null), o("barcode", "Barcode"), o("image_url", "Image URL"),
                k("capacity", "Capacity", "int"), k("reorder_level", "Reorder level", "int"));
        add("suppliers", List.of("supplier_id"), List.of(), t("name", "Name"),
                t("contact_email", "Email"), o("phone", "Phone"));
        add("employees", List.of("employee_id"), List.of(), t("name", "Name"),
                t("email", "Email"), t("position", "Position"));
        add("purchase_orders", List.of("po_id"), List.of(), sel("supplier_id", "Supplier", "suppliers", true),
                sel("employee_id", "Employee", "employees", true), k("order_date", "Order date", "date"),
                new Field("expected_date", "Expected delivery", "date", null, false, null), o("notes", "Notes"),
                o("payment_terms", "Payment terms"), o("cancel_reason", "Cancel reason"),
                new Field("status", "Status", "enum", null, true, STATUS));
        add("purchase_order_items", List.of("po_id", "item_id"), List.of("po_id", "item_id"),
                sel("po_id", "PO", "purchase_orders", true), sel("item_id", "Item", "items", true),
                k("quantity", "Quantity", "int"), new Field("unit_cost", "Unit cost", "num", null, false, null));
        add("goods_receipts", List.of("receipt_id"), List.of("po_id", "item_id"),
                sel("po_id", "PO", "purchase_orders", true), sel("item_id", "Item", "items", true),
                sel("employee_id", "Received by", "employees", true), k("receipt_date", "Receipt date", "date"),
                k("received_qty", "Received qty", "int"));
        add("users", List.of("user_id"), List.of(), t("username", "Username"),
                k("password", "Password", "password"), sel("role_id", "Role", "roles", false),
                sel("employee_id", "Employee", "employees", false),
                sel("supplier_id", "Supplier", "suppliers", false),
                new Field("status", "Status", "enum", null, true, List.of("Pending", "Active", "Disabled")));
        add("roles", List.of("role_id"), List.of(), t("name", "Role name"));
        add("supplier_items", List.of("supplier_id", "item_id"), List.of(),
                sel("supplier_id", "Supplier", "suppliers", true), sel("item_id", "Item", "items", true),
                k("price", "Price", "num"), k("lead_days", "Lead days", "int"));
        add("locations", List.of("location_id"), List.of(), t("code", "Location code"), o("description", "Description"));
        add("item_locations", List.of("item_id", "location_id"), List.of(),
                sel("item_id", "Item", "items", true), sel("location_id", "Location", "locations", true),
                k("qty", "Quantity", "int"));
        add("supplier_returns", List.of("return_id"), List.of(),
                sel("po_id", "Purchase order", "purchase_orders", true), sel("item_id", "Item", "items", true),
                k("qty", "Quantity", "int"), t("reason", "Reason"), k("return_date", "Return date", "date"));
        add("stock_movements", List.of("movement_id"), List.of(), sel("item_id", "Item", "items", true),
                new Field("type", "Type", "enum", null, true, List.of("RECEIPT", "ADJUSTMENT", "RETURN", "COUNT")),
                k("qty_change", "Quantity change", "int"), t("reason", "Reason"));
        add("audit_log", List.of("log_id"), List.of(), t("action", "Action"), o("entity", "Entity"),
                o("record_key", "Record key"), o("details", "Details"));
        List<String> names = new ArrayList<>(ENT.keySet());
        names.add("permissions");
        add("permissions", List.of("role_id", "entity"), List.of("role_id", "entity"),
                sel("role_id", "Role", "roles", true), new Field("entity", "Entity", "enum", null, true, names),
                k("can_create", "Can create", "bool"), k("can_read", "Can read", "bool"),
                k("can_update", "Can update", "bool"), k("can_delete", "Can delete", "bool"),
                k("own_only", "Own records only", "bool"));
    }
}
