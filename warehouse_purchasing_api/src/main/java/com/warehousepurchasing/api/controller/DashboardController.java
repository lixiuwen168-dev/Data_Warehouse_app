package com.warehousepurchasing.api.controller;

import com.warehousepurchasing.api.security.Me;
import com.warehousepurchasing.api.service.DashboardService;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/dashboard")
public class DashboardController {
    private final DashboardService dashboard;
    public DashboardController(DashboardService dashboard) { this.dashboard = dashboard; }

    @GetMapping("/summary")
    public Map<String,Object> summary(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId) {
        return dashboard.summary(me, filter(from,to,supplierId,categoryId));
    }

    @GetMapping("/orders-by-status")
    public List<Map<String,Object>> ordersByStatus(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId) {
        return dashboard.ordersByStatus(me,filter(from,to,supplierId,categoryId));
    }

    @GetMapping("/spend-trend")
    public List<Map<String,Object>> spendTrend(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId, @RequestParam(defaultValue="6") int months) {
        return dashboard.spendTrend(me,filter(from,to,supplierId,categoryId),months);
    }

    @GetMapping("/spend-by-supplier")
    public List<Map<String,Object>> spendBySupplier(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId, @RequestParam(defaultValue="5") int limit) {
        return dashboard.spendBySupplier(me,filter(from,to,supplierId,categoryId),limit);
    }

    @GetMapping("/spend-by-category")
    public List<Map<String,Object>> spendByCategory(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId) {
        return dashboard.spendByCategory(me,filter(from,to,supplierId,categoryId));
    }

    @GetMapping("/stock-by-category")
    public List<Map<String,Object>> stockByCategory(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId) {
        return dashboard.stockByCategory(me,filter(from,to,supplierId,categoryId));
    }

    @GetMapping("/low-stock")
    public List<Map<String,Object>> lowStock(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId, @RequestParam(defaultValue="10") int limit) {
        return dashboard.lowStock(me,filter(from,to,supplierId,categoryId),limit);
    }

    @GetMapping("/near-capacity")
    public List<Map<String,Object>> nearCapacity(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId, @RequestParam(defaultValue="10") int limit) {
        return dashboard.nearCapacity(me,filter(from,to,supplierId,categoryId),limit);
    }

    @GetMapping("/recent-orders")
    public List<Map<String,Object>> recentOrders(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId, @RequestParam(defaultValue="8") int limit) {
        return dashboard.recentOrders(me,filter(from,to,supplierId,categoryId),limit);
    }

    @GetMapping("/recent-receipts")
    public List<Map<String,Object>> recentReceipts(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId, @RequestParam(defaultValue="8") int limit) {
        return dashboard.recentReceipts(me,filter(from,to,supplierId,categoryId),limit);
    }

    @GetMapping("/supplier-performance")
    public List<Map<String,Object>> supplierPerformance(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId) {
        return dashboard.supplierPerformance(me,filter(from,to,supplierId,categoryId));
    }

    @GetMapping("/alerts")
    public List<Map<String,Object>> alerts(@AuthenticationPrincipal Me me, @RequestParam(required=false) LocalDate from,
            @RequestParam(required=false) LocalDate to, @RequestParam(name="supplier_id",required=false) Long supplierId,
            @RequestParam(name="category_id",required=false) Long categoryId) {
        return dashboard.alerts(me,filter(from,to,supplierId,categoryId));
    }

    private DashboardService.Filter filter(LocalDate from,LocalDate to,Long supplierId,Long categoryId) {
        return new DashboardService.Filter(from,to,supplierId,categoryId);
    }
}
