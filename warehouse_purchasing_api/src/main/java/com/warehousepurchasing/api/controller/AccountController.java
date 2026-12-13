package com.warehousepurchasing.api.controller;

import com.warehousepurchasing.api.domain.Registry;
import com.warehousepurchasing.api.security.Me;
import com.warehousepurchasing.api.service.AuditLogService;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
public class AccountController {
    private final JdbcTemplate jdbc;
    private final PasswordEncoder encoder;
    private final AuditLogService audit;

    public AccountController(JdbcTemplate jdbc, PasswordEncoder encoder, AuditLogService audit) {
        this.jdbc = jdbc; this.encoder = encoder; this.audit = audit;
    }

    @PostMapping("/auth/register")
    @Transactional
    Map<String, Object> register(@RequestBody Map<String, Object> body) {
        String username = text(body, "username");
        String password = text(body, "password");
        if (username.length() < 3 || password.length() < 8) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Username must be 3+ characters and password 8+ characters");
        }
        Object supplierId = body.get("supplier_id");
        if (supplierId != null && !supplierExists(supplierId)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unknown supplier");
        }
        Long userId = jdbc.queryForObject("INSERT INTO users(username,password_hash,status,supplier_id) " +
                "VALUES(?,?,'Pending',?) RETURNING user_id", Long.class, username, encoder.encode(password), supplierId);
        audit.write(userId, "REGISTER", "users", String.valueOf(userId), "Account awaiting Admin approval");
        return Map.of("message", "Registration submitted. An Admin must approve your account before login.");
    }

    @PostMapping("/auth/change-password")
    @Transactional
    Map<String, String> changePassword(@AuthenticationPrincipal Me me, @RequestBody Map<String, String> body) {
        String oldPassword = body.getOrDefault("old_password", "");
        String newPassword = body.getOrDefault("new_password", "");
        String stored = jdbc.queryForObject("SELECT password_hash FROM users WHERE user_id=?", String.class, me.userId());
        if (!encoder.matches(oldPassword, stored)) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Current password is incorrect");
        if (newPassword.length() < 8) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "New password must be at least 8 characters");
        jdbc.update("UPDATE users SET password_hash=? WHERE user_id=?", encoder.encode(newPassword), me.userId());
        audit.write(me.userId(), "CHANGE_PASSWORD", "users", String.valueOf(me.userId()), "Password changed");
        return Map.of("message", "Password changed");
    }

    @PostMapping("/admin/users/{id}/reset-password")
    @Transactional
    Map<String, String> resetPassword(@PathVariable long id, @RequestBody Map<String, String> body,
                                     @AuthenticationPrincipal Me me) {
        requireAdmin(me);
        String password = body.getOrDefault("password", "");
        if (password.length() < 8) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Password must be at least 8 characters");
        int changed = jdbc.update("UPDATE users SET password_hash=?,failed_logins=0,locked_until=NULL WHERE user_id=?",
                encoder.encode(password), id);
        if (changed == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found");
        audit.write(me.userId(), "RESET_PASSWORD", "users", String.valueOf(id), "Admin reset password");
        return Map.of("message", "Password reset");
    }

    @PostMapping("/admin/users/{id}/approve")
    @Transactional
    Map<String, String> approveUser(@PathVariable long id, @RequestBody Map<String, Object> body,
                                    @AuthenticationPrincipal Me me) {
        requireAdmin(me);
        long roleId = number(body.get("role_id"));
        var roleRows=jdbc.queryForList("SELECT name FROM roles WHERE role_id=?",roleId);
        if (roleRows.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unknown role");
        Object supplierId = body.get("supplier_id");
        if ("Supplier".equalsIgnoreCase(String.valueOf(roleRows.get(0).get("name"))) && supplierId == null)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "A supplier account must be assigned to a supplier");
        if (supplierId != null && !supplierExists(supplierId)) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unknown supplier");
        int updated = jdbc.update("UPDATE users SET role_id=?,status='Active',supplier_id=?,failed_logins=0,locked_until=NULL " +
                        "WHERE user_id=? AND status='Pending'", roleId, supplierId, id);
        if (updated == 0) throw new ResponseStatusException(HttpStatus.CONFLICT, "User is not pending approval");
        audit.write(me.userId(), "APPROVE_USER", "users", String.valueOf(id), "Assigned role_id=" + roleId);
        return Map.of("message", "Account approved");
    }

    @GetMapping("/admin/users/pending")
    List<Map<String,Object>> pendingUsers(@AuthenticationPrincipal Me me) {
        requireAdmin(me);
        return jdbc.queryForList("SELECT user_id,username,supplier_id FROM users WHERE status='Pending' ORDER BY user_id");
    }

    @PutMapping("/admin/users/{id}/status")
    @Transactional
    Map<String,String> setUserStatus(@PathVariable long id,@RequestBody Map<String,String> body,@AuthenticationPrincipal Me me) {
        requireAdmin(me);
        String status=body.getOrDefault("status","");
        if(!List.of("Active","Disabled").contains(status)) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Status must be Active or Disabled");
        if(id==me.userId()&&status.equals("Disabled")) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"You cannot disable your own account");
        var current=jdbc.queryForList("SELECT status,role_id FROM users WHERE user_id=?",id);
        if(current.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"User not found");
        if(status.equals("Active")&&"Pending".equals(current.get(0).get("status"))) throw new ResponseStatusException(HttpStatus.CONFLICT,"Approve the pending account and assign its role first");
        if(status.equals("Active")&&current.get(0).get("role_id")==null) throw new ResponseStatusException(HttpStatus.CONFLICT,"Assign a role before activating this account");
        int updated=jdbc.update("UPDATE users SET status=?,failed_logins=0,locked_until=NULL WHERE user_id=?",status,id);
        if(updated==0) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"User not found");
        audit.write(me.userId(),"SET_USER_STATUS","users",String.valueOf(id),status);
        return Map.of("message","User status updated");
    }

    @GetMapping("/profile")
    Map<String, Object> profile(@AuthenticationPrincipal Me me) {
        return jdbc.queryForMap("SELECT user_id,username,status,role_id,employee_id,supplier_id,last_login " +
                "FROM users WHERE user_id=?", me.userId());
    }

    @PutMapping("/profile")
    @Transactional
    Map<String, String> updateProfile(@AuthenticationPrincipal Me me, @RequestBody Map<String, String> body) {
        String username = body.getOrDefault("username", "").trim();
        if (username.length() < 3) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Username must be 3+ characters");
        jdbc.update("UPDATE users SET username=? WHERE user_id=?", username, me.userId());
        audit.write(me.userId(), "UPDATE_PROFILE", "users", String.valueOf(me.userId()), "Username updated");
        return Map.of("message", "Profile updated");
    }

    @GetMapping("/admin/roles/{roleId}/permissions")
    List<Map<String, Object>> rolePermissions(@PathVariable long roleId, @AuthenticationPrincipal Me me) {
        requireAdmin(me);
        return jdbc.queryForList("SELECT entity,can_create,can_read,can_update,can_delete,own_only " +
                "FROM permissions WHERE role_id=? ORDER BY entity", roleId);
    }

    @PutMapping("/admin/roles/{roleId}/permissions")
    @Transactional
    Map<String, String> updateRolePermissions(@PathVariable long roleId, @RequestBody List<Map<String, Object>> rows,
                                              @AuthenticationPrincipal Me me) {
        requireAdmin(me);
        var roleRows=jdbc.queryForList("SELECT name FROM roles WHERE role_id=?",roleId);
        if(roleRows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Role not found");
        String roleName=String.valueOf(roleRows.get(0).get("name"));
        for (var row : rows) {
            String entity = String.valueOf(row.get("entity"));
            if (!Registry.ENT.containsKey(entity)) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unknown entity: " + entity);
            boolean canCreate=bool(row,"can_create"),canRead=bool(row,"can_read"),canUpdate=bool(row,"can_update"),canDelete=bool(row,"can_delete");
            if (roleName.equalsIgnoreCase("Auditor") && (canCreate||canUpdate||canDelete||bool(row,"own_only")||!canRead))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Auditor permissions must remain read-only across all entities");
            if (roleName.equalsIgnoreCase("Approver") && !entity.equals("purchase_orders") && (canCreate||canUpdate||canDelete))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Approvers cannot be granted write access outside purchase orders");
            if (roleName.equalsIgnoreCase("Supplier") && (!entity.equals("purchase_orders") && (canCreate||canUpdate||canDelete)))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Suppliers cannot be granted write access outside purchase orders");
            if (roleName.equalsIgnoreCase("Supplier") && entity.equals("purchase_orders") && (canCreate||canDelete))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Suppliers may only update expected delivery dates");
            if (entity.equals("permissions") && (canCreate||canUpdate||canDelete))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Use the Admin permission matrix to manage permissions");
            jdbc.update("INSERT INTO permissions(role_id,entity,can_create,can_read,can_update,can_delete,own_only) " +
                            "VALUES(?,?,?,?,?,?,?) ON CONFLICT(role_id,entity) DO UPDATE SET can_create=EXCLUDED.can_create," +
                            "can_read=EXCLUDED.can_read,can_update=EXCLUDED.can_update,can_delete=EXCLUDED.can_delete,own_only=EXCLUDED.own_only",
                    roleId, entity, canCreate, canRead, canUpdate, canDelete, bool(row,"own_only"));
        }
        audit.write(me.userId(), "UPDATE_PERMISSIONS", "roles", String.valueOf(roleId), "Updated " + rows.size() + " permission rows");
        return Map.of("message", "Permissions updated");
    }

    @GetMapping("/audit")
    List<Map<String, Object>> auditLog(@AuthenticationPrincipal Me me,
                                       @RequestParam(required=false) String entity,
                                       @RequestParam(required=false) String action,
                                       @RequestParam(defaultValue="0") int page,
                                       @RequestParam(defaultValue="50") int size) {
        requireRole(me, "Admin", "Auditor");
        int safePage = Math.max(0,page), safeSize = Math.min(200, Math.max(1,size));
        return jdbc.queryForList("SELECT a.*,u.username FROM audit_log a LEFT JOIN users u ON u.user_id=a.user_id " +
                        "WHERE (? IS NULL OR a.entity=?) AND (? IS NULL OR a.action=?) " +
                        "ORDER BY a.created_at DESC LIMIT ? OFFSET ?",
                entity,entity,action,action,safeSize,safePage*safeSize);
    }

    private void requireAdmin(Me me) { requireRole(me,"Admin"); }
    private void requireRole(Me me, String... roles) {
        String name = jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?", String.class, me.roleId());
        for (String role: roles) if (role.equalsIgnoreCase(name)) return;
        throw new ResponseStatusException(HttpStatus.FORBIDDEN, "This action is restricted to " + String.join(" or ",roles));
    }
    private String text(Map<String, Object> map,String key) { return String.valueOf(map.getOrDefault(key, "")).trim(); }
    private long number(Object v) { try { return Long.parseLong(String.valueOf(v)); } catch(Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Invalid role id"); } }
    private boolean exists(String sql,Object... args) { return !jdbc.queryForList(sql,args).isEmpty(); }
    private boolean supplierExists(Object supplierId) { return exists("SELECT 1 FROM suppliers WHERE supplier_id=?", supplierId); }
    private boolean bool(Map<String,Object> row,String key) { return Boolean.parseBoolean(String.valueOf(row.get(key))); }
}
