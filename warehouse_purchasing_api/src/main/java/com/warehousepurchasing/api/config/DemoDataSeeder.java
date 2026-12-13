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

/** Loads demonstration records and permissions when the database has no roles. */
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
        if (jdbc.queryForObject("SELECT COUNT(*) FROM roles", Long.class) > 0) return;
        jdbc.execute((ConnectionCallback<Void>) connection -> {
            ScriptUtils.executeSqlScript(connection, new ClassPathResource("seed.sql"));
            return null;
        });

        List<String> allEntities = new ArrayList<>(Registry.ENT.keySet());
        List<String> businessEntities = List.of("categories", "items", "suppliers", "employees",
                "purchase_orders", "purchase_order_items", "goods_receipts");
        Map<String, Map<String, String>> rolePermissions = new LinkedHashMap<>();
        rolePermissions.put("Admin", all(allEntities, "CRUD"));
        rolePermissions.put("Manager", all(businessEntities, "CRUD"));
        Map<String, String> buyer = all(businessEntities, "R");
        buyer.put("items", "CRU");
        buyer.put("purchase_orders", "CRUD*");
        buyer.put("purchase_order_items", "CRUD*");
        rolePermissions.put("Buyer", buyer);
        Map<String, String> clerk = all(businessEntities, "R");
        clerk.put("goods_receipts", "CRUD");
        rolePermissions.put("Clerk", clerk);
        rolePermissions.put("Viewer", all(businessEntities, "R"));

        rolePermissions.forEach((role, specification) -> {
            jdbc.update("INSERT INTO roles(name) VALUES(?)", role);
            long roleId = jdbc.queryForObject("SELECT role_id FROM roles WHERE name=?", Long.class, role);
            specification.forEach((entity, actions) -> jdbc.update("INSERT INTO permissions VALUES(?,?,?,?,?,?,?)",
                    roleId, entity, actions.contains("C"), actions.contains("R"),
                    actions.contains("U"), actions.contains("D"), actions.contains("*")));
        });

        Object[][] users = {{"admin", "admin123", "Admin", null}, {"manager1", "manager123", "Manager", 1L},
                {"buyer1", "buyer123", "Buyer", 2L}, {"clerk1", "clerk123", "Clerk", 3L},
                {"viewer1", "viewer123", "Viewer", 4L}};
        for (Object[] user : users) {
            jdbc.update("INSERT INTO users(username,password_hash,role_id,employee_id) " +
                            "VALUES(?,?,(SELECT role_id FROM roles WHERE name=?),?)",
                    user[0], passwordEncoder.encode((String) user[1]), user[2], user[3]);
        }
    }
}
