package com.warehousepurchasing.api.service;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

@Service
public class AuditLogService {
    private final JdbcTemplate jdbc;
    public AuditLogService(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public void write(Long userId, String action, String entity, String recordKey, String details) {
        jdbc.update("INSERT INTO audit_log(user_id,action,entity,record_key,details) VALUES(?,?,?,?,?)",
                userId, action, entity, recordKey, details);
    }
}
