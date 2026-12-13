package com.warehousepurchasing.api.controller;

import com.warehousepurchasing.api.domain.Registry;
import com.warehousepurchasing.api.security.Jwt;
import com.warehousepurchasing.api.security.Me;
import com.warehousepurchasing.api.service.CrudService;
import com.warehousepurchasing.api.service.AuditLogService;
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
import org.springframework.web.bind.annotation.RequestParam;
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
    private final AuditLogService audit;

    public ApiController(JdbcTemplate jdbc, PasswordEncoder passwordEncoder, Jwt jwt, CrudService crudService,
                         AuditLogService audit) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
        this.jwt = jwt;
        this.crudService = crudService;
        this.audit = audit;
    }

    @GetMapping("/test")
    Map<String, String> test() {
        return Map.of("status", "ok", "message", "Warehouse Purchasing API is running");
    }

    @PostMapping("/auth/login")
    Map<String, Object> login(@RequestBody Map<String, String> body) {
        String username = body.getOrDefault("username", "").trim();
        var users = jdbc.queryForList("SELECT * FROM users WHERE username=?", username);
        if (users.isEmpty()) {
            audit.write(null, "LOGIN_FAILED", "users", null, "Unknown username: " + username);
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Invalid username or password");
        }
        var user = users.get(0);
        long userId = ((Number) user.get("user_id")).longValue();
        String status = (String) user.get("status");
        Boolean locked = jdbc.queryForObject("SELECT locked_until>CURRENT_TIMESTAMP FROM users WHERE user_id=?", Boolean.class, userId);
        if (Boolean.TRUE.equals(locked)) {
            audit.write(userId, "LOGIN_BLOCKED", "users", String.valueOf(userId), "Account is locked");
            throw new ResponseStatusException(HttpStatus.LOCKED, "Account locked until " + user.get("locked_until"));
        }
        if ("Pending".equals(status)) {
            audit.write(userId, "LOGIN_BLOCKED", "users", String.valueOf(userId), "Account is pending Admin approval");
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Account pending Admin approval");
        }
        if (!"Active".equals(status)) {
            audit.write(userId, "LOGIN_BLOCKED", "users", String.valueOf(userId), "Account is disabled");
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Account is disabled");
        }
        if (!passwordEncoder.matches(body.getOrDefault("password", ""), (String) user.get("password_hash"))) {
            jdbc.update("UPDATE users SET failed_logins=CASE WHEN locked_until IS NOT NULL AND locked_until<=CURRENT_TIMESTAMP THEN 1 ELSE failed_logins+1 END," +
                    "locked_until=CASE WHEN (CASE WHEN locked_until IS NOT NULL AND locked_until<=CURRENT_TIMESTAMP THEN 1 ELSE failed_logins+1 END)>=5 " +
                    "THEN CURRENT_TIMESTAMP + INTERVAL '15 minutes' ELSE NULL END WHERE user_id=?", userId);
            audit.write(userId, "LOGIN_FAILED", "users", String.valueOf(userId), "Incorrect password");
            Integer failures = jdbc.queryForObject("SELECT failed_logins FROM users WHERE user_id=?", Integer.class, userId);
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED,
                    failures >= 5 ? "Too many failed logins. Account locked for 15 minutes." : "Invalid username or password");
        }
        if (user.get("role_id") == null) throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Account has no assigned role");
        jdbc.update("UPDATE users SET failed_logins=0,locked_until=NULL,last_login=CURRENT_TIMESTAMP WHERE user_id=?", userId);
        audit.write(userId, "LOGIN", "users", String.valueOf(userId), "Successful login");
        Long employeeId = user.get("employee_id") == null ? null : ((Number) user.get("employee_id")).longValue();
        long roleId = ((Number) user.get("role_id")).longValue();
        Long supplierId = user.get("supplier_id") == null ? null : ((Number) user.get("supplier_id")).longValue();
        String role = jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?", String.class, roleId);
        return Map.of("token", jwt.make(userId, roleId, employeeId, supplierId),
                "user", username, "role", role);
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
    List<Map<String, Object>> lookup(@PathVariable String table,@AuthenticationPrincipal Me principal) {
        String[] reference = Registry.REF.get(table);
        if (reference == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Unknown lookup");
        if(jdbc.queryForList("SELECT 1 FROM permissions WHERE role_id=? AND entity=? AND can_read=TRUE",principal.roleId(),table).isEmpty())
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Lookup access is not available for "+table);
        String filter="";Object owner=null;
        if(table.equals("purchase_orders")) {
            var permission=jdbc.queryForList("SELECT own_only FROM permissions WHERE role_id=? AND entity='purchase_orders' AND can_read=TRUE",principal.roleId());
            String role=jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,principal.roleId());
            if(role.equalsIgnoreCase("Supplier")&&principal.supplierId()==null)
                throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Supplier account is not linked to a supplier");
            if(!permission.isEmpty()&&(Boolean.TRUE.equals(permission.get(0).get("own_only"))||role.equalsIgnoreCase("Supplier"))) {
                if(principal.supplierId()!=null){filter=" WHERE supplier_id=?";owner=principal.supplierId();}
                else {filter=" WHERE employee_id=?";owner=principal.empId();}
            }
        } else if(table.equals("items")) filter=" WHERE is_active=TRUE";
        String sql="SELECT "+reference[0]+" AS id, ("+reference[1]+") AS label FROM "+table+filter+" ORDER BY 2";
        return owner==null?jdbc.queryForList(sql):jdbc.queryForList(sql,owner);
    }

    @GetMapping("/{entity}")
    Map<String,Object> list(@PathVariable String entity, @AuthenticationPrincipal Me principal,
                            @RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="50") int size,
                            @RequestParam(required=false) String search,@RequestParam(required=false) String status,
                            @RequestParam(required=false) String supplier,@RequestParam(required=false) String dateFrom,
                            @RequestParam(required=false) String dateTo,@RequestParam(required=false) String sort,
                            @RequestParam(defaultValue="asc") String direction) {
        return crudService.listPage(entity,principal,page,size,search,status,supplier,dateFrom,dateTo,sort,direction);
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
