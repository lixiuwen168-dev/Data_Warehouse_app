package com.warehousepurchasing.api.service;

import com.warehousepurchasing.api.security.Me;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class DashboardServiceTest {
    private JdbcTemplate jdbc;
    private DashboardService service;
    private final Me admin = new Me(1, 1, null, null);
    private final DashboardService.Filter emptyFilter = new DashboardService.Filter(null, null, null, null);

    @BeforeEach void setUp() {
        jdbc = mock(JdbcTemplate.class);
        service = new DashboardService(jdbc);
        Map<String,Object> permission = Map.of("can_read", true, "own_only", false);
        when(jdbc.queryForList(contains("FROM permissions"), any(Object[].class))).thenReturn(List.of(permission));
        when(jdbc.queryForList(argThat(sql -> !sql.contains("FROM permissions")), any(Object[].class))).thenReturn(List.of());
        when(jdbc.queryForMap(anyString(), any(Object[].class))).thenReturn(Map.of());
        when(jdbc.queryForObject(anyString(), eq(Boolean.class), any(Object[].class))).thenReturn(false);
        when(jdbc.queryForObject(anyString(), eq(Long.class), any(Object[].class))).thenReturn(0L);
        when(jdbc.queryForObject(anyString(), eq(java.math.BigDecimal.class), any(Object[].class))).thenReturn(java.math.BigDecimal.ZERO);
    }

    @Test void allDashboardEndpointsReturnEmptyResultsForAnEmptyReadableDatabase() {
        assertTrue(service.summary(admin, emptyFilter).containsKey("previous_period"));
        assertTrue(service.ordersByStatus(admin, emptyFilter).isEmpty());
        assertTrue(service.spendTrend(admin, emptyFilter, 6).isEmpty());
        assertTrue(service.spendBySupplier(admin, emptyFilter, 5).isEmpty());
        assertTrue(service.spendByCategory(admin, emptyFilter).isEmpty());
        assertTrue(service.stockByCategory(admin, emptyFilter).isEmpty());
        assertTrue(service.lowStock(admin, emptyFilter, 10).isEmpty());
        assertTrue(service.nearCapacity(admin, emptyFilter, 10).isEmpty());
        assertTrue(service.recentOrders(admin, emptyFilter, 8).isEmpty());
        assertTrue(service.recentReceipts(admin, emptyFilter, 8).isEmpty());
        assertTrue(service.supplierPerformance(admin, emptyFilter).isEmpty());
        assertTrue(service.alerts(admin, emptyFilter).isEmpty());
    }

    @Test void filtersRejectUnReadableSupplierAndCategoryScopes() {
        DashboardService.Filter supplierFilter = new DashboardService.Filter(LocalDate.now(), null, 9L, null);
        when(jdbc.queryForList(contains("FROM permissions"), any(Object[].class))).thenReturn(List.of());
        assertTrue(service.summary(admin, supplierFilter).keySet().equals(java.util.Set.of("previous_period")));
    }
}
