package com.warehousepurchasing.api.controller;

import com.warehousepurchasing.api.domain.Registry;
import com.warehousepurchasing.api.security.Jwt;
import com.warehousepurchasing.api.security.Me;
import com.warehousepurchasing.api.service.CrudService;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
public class ApiController {
    private final JdbcTemplate jdbc;
    private final PasswordEncoder passwordEncoder;
    private final Jwt jwt;
    private final CrudService crudService;

    public ApiController(JdbcTemplate jdbc, PasswordEncoder passwordEncoder, Jwt jwt, CrudService crudService) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
        this.jwt = jwt;
        this.crudService = crudService;
    }

    @GetMapping("/test")
    Map<String, String> test() {
        return Map.of("status", "ok", "message", "Warehouse Purchasing API is running");
    }

    @PostMapping("/auth/login")
    Map<String, Object> login(@RequestBody Map<String, String> body) {
        var users = jdbc.queryForList("SELECT u.user_id,u.password_hash,u.role_id,u.employee_id,r.name AS rname " +
                "FROM users u JOIN roles r ON r.role_id=u.role_id WHERE u.username=?", body.get("username"));
        if (users.isEmpty() || !passwordEncoder.matches(body.getOrDefault("password", ""),
                (String) users.get(0).get("password_hash"))) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Invalid username or password");
        }
        var user = users.get(0);
        Long employeeId = user.get("employee_id") == null ? null : ((Number) user.get("employee_id")).longValue();
        long userId = ((Number) user.get("user_id")).longValue();
        long roleId = ((Number) user.get("role_id")).longValue();
        return Map.of("token", jwt.make(userId, roleId, employeeId),
                "user", body.get("username"), "role", user.get("rname"));
    }

    @GetMapping("/meta")
    Map<String, Object> metadata(@AuthenticationPrincipal Me principal) {
        Map<String, Object> permissions = new LinkedHashMap<>();
        jdbc.queryForList("SELECT * FROM permissions WHERE role_id=?", principal.roleId())
                .forEach(row -> permissions.put((String) row.get("entity"), Map.of(
                        "c", row.get("can_create"), "r", row.get("can_read"),
                        "u", row.get("can_update"), "d", row.get("can_delete"),
                        "own", row.get("own_only"))));
        return Map.of("entities", Registry.ENT.values(), "perms", permissions);
    }

    @GetMapping("/lookup/{table}")
    List<Map<String, Object>> lookup(@PathVariable String table) {
        String[] reference = Registry.REF.get(table);
        if (reference == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Unknown lookup");
        return jdbc.queryForList("SELECT " + reference[0] + " AS id, (" + reference[1] + ") AS label " +
                "FROM " + table + " ORDER BY 2");
    }

    @GetMapping("/{entity}")
    List<Map<String, Object>> list(@PathVariable String entity, @AuthenticationPrincipal Me principal) {
        return crudService.list(entity, principal);
    }

    @PostMapping("/{entity}")
    void create(@PathVariable String entity, @RequestBody Map<String, Object> body,
                @AuthenticationPrincipal Me principal) {
        crudService.save("create", entity, null, body, principal);
    }

    @PutMapping("/{entity}/{key}")
    void update(@PathVariable String entity, @PathVariable String key,
                @RequestBody Map<String, Object> body, @AuthenticationPrincipal Me principal) {
        crudService.save("update", entity, key, body, principal);
    }

    @DeleteMapping("/{entity}/{key}")
    void delete(@PathVariable String entity, @PathVariable String key,
                @AuthenticationPrincipal Me principal) {
        crudService.save("delete", entity, key, Map.of(), principal);
    }
}
