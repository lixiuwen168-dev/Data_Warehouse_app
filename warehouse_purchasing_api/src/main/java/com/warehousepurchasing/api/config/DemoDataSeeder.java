package com.warehousepurchasing.api.config;

import com.warehousepurchasing.api.domain.Registry;
import org.springframework.boot.CommandLineRunner;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.init.ScriptUtils;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Component
class DemoDataSeeder implements CommandLineRunner {
    private final JdbcTemplate jdbc;
    private final PasswordEncoder passwordEncoder;

    DemoDataSeeder(JdbcTemplate jdbc, PasswordEncoder passwordEncoder) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
    }

    private static Map<String, String> all(Collection<String> entities, String permissions) {
        Map<String, String> result = new LinkedHashMap<>();
        entities.forEach(entity -> result.put(entity, permissions));
        return result;
    }

    @Override
    public void run(String... args) {
        jdbc.execute((ConnectionCallback<Void>) connection -> {
            ScriptUtils.executeSqlScript(connection, new ClassPathResource("schema.sql"));
            return null;
        });
        installInventoryConstraints();
        seedReferenceData();
        seedRolesAndAccounts();
        ensureRolePermissions();
        upgradeLegacyPasswords();
    }

    private void installInventoryConstraints() {
        jdbc.execute("DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='ck_users_status') THEN " +
                "ALTER TABLE users ADD CONSTRAINT ck_users_status CHECK(status IN ('Pending','Active','Disabled')); END IF; END $$");
        jdbc.execute("CREATE OR REPLACE FUNCTION apply_stock_movement() RETURNS TRIGGER AS $$ " +
                "DECLARE current_qty BIGINT; item_capacity BIGINT; BEGIN " +
                "IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Stock movements are immutable'; END IF; " +
                "SELECT stock_qty,capacity INTO current_qty,item_capacity FROM items WHERE item_id=NEW.item_id FOR UPDATE; " +
                "NEW.qty_after := current_qty + NEW.qty_change; " +
                "IF NEW.qty_after < 0 OR NEW.qty_after > item_capacity THEN RAISE EXCEPTION 'Stock movement would violate 0..capacity'; END IF; " +
                "IF COALESCE((SELECT SUM(qty) FROM item_locations WHERE item_id=NEW.item_id),0) > NEW.qty_after THEN RAISE EXCEPTION 'Stock cannot be reduced below location quantities'; END IF; " +
                "PERFORM set_config('app.stock_movement','on',true); UPDATE items SET stock_qty=NEW.qty_after WHERE item_id=NEW.item_id; " +
                "PERFORM set_config('app.stock_movement','off',true); RETURN NEW; END $$ LANGUAGE plpgsql");
        jdbc.execute("CREATE OR REPLACE FUNCTION prevent_item_stock_direct_update() RETURNS TRIGGER AS $$ BEGIN " +
                "IF ((TG_OP='INSERT' AND NEW.stock_qty<>0) OR (TG_OP='UPDATE' AND NEW.stock_qty<>OLD.stock_qty)) " +
                "AND current_setting('app.stock_movement',true) IS DISTINCT FROM 'on' THEN " +
                "RAISE EXCEPTION 'Update stock through stock_movements'; END IF; RETURN NEW; END $$ LANGUAGE plpgsql");
        jdbc.execute("CREATE OR REPLACE FUNCTION enforce_location_capacity() RETURNS TRIGGER AS $$ DECLARE target_item BIGINT; BEGIN " +
                "target_item := CASE WHEN TG_OP='DELETE' THEN OLD.item_id ELSE NEW.item_id END; " +
                "IF COALESCE((SELECT SUM(qty) FROM item_locations WHERE item_id=target_item),0) > " +
                "COALESCE((SELECT stock_qty FROM items WHERE item_id=target_item),0) THEN RAISE EXCEPTION 'Location quantities cannot exceed item stock'; END IF; " +
                "IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW; END $$ LANGUAGE plpgsql");
        jdbc.execute("DROP TRIGGER IF EXISTS trg_apply_stock_movement ON stock_movements");
        jdbc.execute("CREATE TRIGGER trg_apply_stock_movement BEFORE INSERT OR UPDATE OR DELETE ON stock_movements FOR EACH ROW EXECUTE FUNCTION apply_stock_movement()");
        jdbc.execute("DROP TRIGGER IF EXISTS trg_prevent_item_stock_direct_update ON items");
        jdbc.execute("DROP TRIGGER IF EXISTS trg_prevent_item_stock_insert ON items");
        jdbc.execute("DROP TRIGGER IF EXISTS trg_prevent_item_stock_change ON items");
        jdbc.execute("CREATE TRIGGER trg_prevent_item_stock_insert BEFORE INSERT ON items FOR EACH ROW EXECUTE FUNCTION prevent_item_stock_direct_update()");
        jdbc.execute("CREATE TRIGGER trg_prevent_item_stock_change BEFORE UPDATE OF stock_qty ON items FOR EACH ROW EXECUTE FUNCTION prevent_item_stock_direct_update()");
        jdbc.execute("DROP TRIGGER IF EXISTS trg_location_capacity ON item_locations");
        jdbc.execute("CREATE TRIGGER trg_location_capacity AFTER INSERT OR UPDATE OR DELETE ON item_locations FOR EACH ROW EXECUTE FUNCTION enforce_location_capacity()");
    }

    private void seedReferenceData() {
        jdbc.update("INSERT INTO categories(name,description) VALUES('General','General warehouse items') ON CONFLICT(name) DO NOTHING");
        jdbc.update("INSERT INTO suppliers(name,contact_email,phone) VALUES('Demo Supplier','supplier@example.com','000-000-0000') ON CONFLICT(name) DO NOTHING");
        String[][] employees = {
                {"Purchasing Manager", "purchasing_manager_v2@example.com", "Purchasing Manager"},
                {"Warehouse Buyer", "buyer_v2@example.com", "Buyer"},
                {"Warehouse Clerk", "warehouse_clerk@example.com", "Warehouse Clerk"},
                {"Inventory Viewer", "viewer_v2@example.com", "Viewer"},
                {"Approver", "approver@example.com", "Approver"},
                {"Warehouse Manager", "warehouse_manager@example.com", "Warehouse Manager"},
                {"Auditor", "auditor@example.com", "Auditor"},
                {"System Administrator", "admin@example.com", "Administrator"}
        };
        for (String[] employee : employees) {
            jdbc.update("INSERT INTO employees(name,email,position) VALUES(?,?,?) ON CONFLICT(email) DO NOTHING",
                    employee[0], employee[1], employee[2]);
        }
    }

    private Map<String, Map<String, String>> permissionSets() {
        List<String> entities = new ArrayList<>(Registry.ENT.keySet());
        List<String> business = List.of("categories", "items", "suppliers", "employees", "purchase_orders",
                "purchase_order_items", "goods_receipts", "supplier_items", "supplier_returns", "locations",
                "item_locations", "stock_movements");
        Map<String, Map<String, String>> roles = new LinkedHashMap<>();
        roles.put("Admin", all(entities, "CRUD"));
        roles.get("Admin").put("users","R");
        roles.get("Admin").put("audit_log","R");
        roles.get("Admin").put("stock_movements","R");
        roles.get("Admin").put("permissions","R");
        roles.put("Purchasing Manager", all(business, "CRUD"));
        roles.get("Purchasing Manager").put("stock_movements","R");
        Map<String, String> approver = all(business, "R");
        approver.put("purchase_orders", "RU");
        roles.put("Approver", approver);
        roles.get("Approver").put("stock_movements","R");
        Map<String, String> buyer = all(business, "R");
        buyer.put("items", "CRU"); buyer.put("purchase_orders", "CRU");
        buyer.put("purchase_order_items", "CRU"); buyer.put("supplier_items", "CRU");
        roles.put("Buyer", buyer);
        roles.get("Buyer").put("stock_movements","R");
        Map<String, String> warehouseManager = all(business, "R");
        warehouseManager.put("items", "CRU"); warehouseManager.put("goods_receipts", "CRU");
        warehouseManager.put("locations", "CRU"); warehouseManager.put("item_locations", "CRU");
        roles.put("Warehouse Manager", warehouseManager);
        roles.get("Warehouse Manager").put("stock_movements","R");
        Map<String, String> clerk = all(business, "R");
        clerk.put("goods_receipts", "CRU"); clerk.put("supplier_returns", "CRU");
        roles.put("Warehouse Clerk", clerk);
        roles.get("Warehouse Clerk").put("stock_movements","R");
        roles.put("Auditor", all(entities, "R"));
        Map<String, String> supplier = new LinkedHashMap<>();
        supplier.put("items","R"); supplier.put("purchase_orders", "RU*");
        supplier.put("purchase_order_items", "R*"); supplier.put("goods_receipts","R*");
        roles.put("Supplier", supplier);
        roles.put("Viewer", all(business, "R"));
        roles.get("Viewer").put("stock_movements","R");
        return roles;
    }

    private void seedRolesAndAccounts() {
        Map<String, Map<String, String>> roles = permissionSets();
        for (var entry : roles.entrySet()) {
            jdbc.update("INSERT INTO roles(name) VALUES(?) ON CONFLICT(name) DO NOTHING", entry.getKey());
            long roleId = jdbc.queryForObject("SELECT role_id FROM roles WHERE name=?", Long.class, entry.getKey());
            entry.getValue().forEach((entity, actions) -> upsertPermission(roleId, entity, actions));
            String username = username(entry.getKey());
            Object employeeId = employeeFor(entry.getKey());
            Object supplierId = entry.getKey().equals("Supplier")
                    ? jdbc.queryForObject("SELECT supplier_id FROM suppliers WHERE name='Demo Supplier'", Long.class) : null;
            jdbc.update("INSERT INTO users(username,password_hash,role_id,employee_id,supplier_id,status) " +
                            "VALUES(?,?,?,?,?,'Active') ON CONFLICT(username) DO NOTHING",
                    username, passwordEncoder.encode(username + "123"), roleId, employeeId, supplierId);
            if(entry.getKey().equals("Admin")) jdbc.update("UPDATE users SET employee_id=COALESCE(employee_id,?) WHERE username=?",
                    employeeId,username);
        }
    }

    private String username(String role) {
        return switch (role) {
            case "Admin" -> "admin";
            case "Purchasing Manager" -> "purchasing_manager";
            case "Warehouse Manager" -> "warehouse_manager";
            case "Warehouse Clerk" -> "warehouse_clerk";
            default -> role.toLowerCase().replace(' ', '_');
        };
    }

    private Object employeeFor(String role) {
        String email = switch (role) {
            case "Admin" -> "admin@example.com";
            case "Purchasing Manager" -> "purchasing_manager_v2@example.com";
            case "Warehouse Manager" -> "warehouse_manager@example.com";
            case "Buyer" -> "buyer_v2@example.com";
            case "Warehouse Clerk" -> "warehouse_clerk@example.com";
            case "Approver" -> "approver@example.com";
            case "Viewer" -> "viewer_v2@example.com";
            case "Auditor" -> "auditor@example.com";
            default -> null;
        };
        return email == null ? null : jdbc.queryForObject("SELECT employee_id FROM employees WHERE email=?", Long.class, email);
    }

    private void upsertPermission(long roleId, String entity, String actions) {
        jdbc.update("INSERT INTO permissions(role_id,entity,can_create,can_read,can_update,can_delete,own_only) " +
                        "VALUES(?,?,?,?,?,?,?) ON CONFLICT(role_id,entity) DO NOTHING",
                roleId, entity, actions.contains("C"), actions.contains("R"), actions.contains("U"),
                actions.contains("D"), actions.contains("*"));
    }

    private void ensureRolePermissions() {
        // Reconcile seeded role permissions and keep the Auditor strictly read-only.
        seedRolesAndAccounts();
        jdbc.update("UPDATE permissions SET can_create=FALSE,can_update=FALSE,can_delete=FALSE,own_only=FALSE " +
                "WHERE role_id=(SELECT role_id FROM roles WHERE name='Auditor')");
        jdbc.update("UPDATE permissions SET can_create=FALSE,can_update=FALSE,can_delete=FALSE,own_only=FALSE " +
                "WHERE entity IN('users','audit_log','stock_movements','permissions') AND role_id=(SELECT role_id FROM roles WHERE name='Admin')");
        jdbc.update("INSERT INTO permissions(role_id,entity,can_read) SELECT role_id,'audit_log',TRUE FROM roles " +
                "WHERE name='Auditor' ON CONFLICT(role_id,entity) DO UPDATE SET can_read=TRUE");
    }

    private void upgradeLegacyPasswords() {
        for (var user : jdbc.queryForList("SELECT user_id,password_hash FROM users")) {
            String stored = (String) user.get("password_hash");
            if (stored != null && !stored.matches("\\$2[aby]\\$\\d{2}\\$[./A-Za-z0-9]{53}")) {
                jdbc.update("UPDATE users SET password_hash=? WHERE user_id=?",
                        passwordEncoder.encode(stored), user.get("user_id"));
            }
        }
    }
}
