package com.warehousepurchasing.api.controller;

import com.warehousepurchasing.api.security.Jwt;
import com.warehousepurchasing.api.service.AuditLogService;
import com.warehousepurchasing.api.service.CrudService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.server.ResponseStatusException;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class LoginFlowTest {
    @Mock JdbcTemplate jdbc;
    @Mock PasswordEncoder encoder;
    @Mock Jwt jwt;
    @Mock CrudService crud;
    @Mock AuditLogService audit;
    ApiController controller;

    @BeforeEach void setUp(){controller=new ApiController(jdbc,encoder,jwt,crud,audit);}

    @Test void pendingAccountCannotLogInUntilApproved(){
        var user=user("Pending");
        when(jdbc.queryForList(anyString(),any(Object[].class))).thenReturn(List.of(user));
        when(jdbc.queryForObject(contains("locked_until>"),eq(Boolean.class),any(Object[].class))).thenReturn(false);
        var error=assertThrows(ResponseStatusException.class,()->controller.login(Map.of("username","tester","password","correct-password")));
        assertEquals("Account pending Admin approval",error.getReason());
        verify(encoder,never()).matches(anyString(),anyString());
    }

    @Test void fiveBadPasswordsLockAccountAndWriteFailedLoginAudit(){
        var user=user("Active");
        when(jdbc.queryForList(anyString(),any(Object[].class))).thenReturn(List.of(user));
        when(jdbc.queryForObject(contains("locked_until>"),eq(Boolean.class),any(Object[].class))).thenReturn(false);
        when(encoder.matches(anyString(),anyString())).thenReturn(false);
        AtomicInteger failures=new AtomicInteger();
        when(jdbc.queryForObject(contains("SELECT failed_logins"),eq(Integer.class),any(Object[].class)))
                .thenAnswer(invocation->failures.incrementAndGet());
        ResponseStatusException last=null;
        for(int i=0;i<5;i++) last=assertThrows(ResponseStatusException.class,
                ()->controller.login(Map.of("username","tester","password","wrong")));
        assertNotNull(last);
        assertTrue(last.getReason().contains("locked for 15 minutes"));
        verify(jdbc,times(5)).update(contains("failed_logins="),any(Object[].class));
        verify(audit,times(5)).write(eq(7L),eq("LOGIN_FAILED"),eq("users"),eq("7"),eq("Incorrect password"));
    }

    private Map<String,Object> user(String status){
        Map<String,Object> user=new HashMap<>();user.put("user_id",7L);user.put("password_hash","encoded");
        user.put("role_id",3L);user.put("employee_id",4L);user.put("supplier_id",null);user.put("status",status);
        user.put("locked_until",null);return user;
    }
}
