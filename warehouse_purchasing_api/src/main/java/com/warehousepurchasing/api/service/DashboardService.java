package com.warehousepurchasing.api.service;

import com.warehousepurchasing.api.security.Me;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Read-only, role-filtered SQL aggregates for the web dashboard. */
@Service
public class DashboardService {
    public record Filter(LocalDate from, LocalDate to, Long supplierId, Long categoryId) {}
    private record ReadRule(boolean allowed, boolean ownOnly) {}
    private record SqlWhere(String text, List<Object> args) {}

    private final JdbcTemplate jdbc;

    public DashboardService(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public Map<String, Object> summary(Me me, Filter filter) {
        Map<String, Object> result = new LinkedHashMap<>();
        Map<String, Object> previous = new LinkedHashMap<>();
        result.put("previous_period", previous);
        if (!filtersReadable(me,filter)) return result;
        LocalDate today = LocalDate.now();
        LocalDate start = filter.from() != null ? filter.from() : YearMonth.now().atDay(1);
        LocalDate end = filter.to() != null ? filter.to() : today;
        long days = Math.max(1, java.time.temporal.ChronoUnit.DAYS.between(start, end) + 1);
        LocalDate previousStart = start.minusDays(days);
        LocalDate previousEnd = start.minusDays(1);

        ReadRule po = rule(me, "purchase_orders");
        if (po.allowed()) {
            String approvalStatus = approvalStatus();
            Map<String, Object> current = orderCountMetrics(me, filter, po, start, end, approvalStatus);
            Map<String, Object> old = orderCountMetrics(me, filter, po, previousStart, previousEnd, approvalStatus);
            result.put("open_orders", value(current, "open_orders"));
            result.put("awaiting_approval", value(current, "awaiting_approval"));
            result.put("orders_this_month", value(current, "orders_count"));
            previous.put("open_orders", value(old, "open_orders"));
            previous.put("awaiting_approval", value(old, "awaiting_approval"));
            previous.put("orders_this_month", value(old, "orders_count"));
            if (rule(me,"purchase_order_items").allowed()) {
                result.put("spend_this_month", spendInRange(me, filter, po, start, end));
                result.put("spend_last_month", lastMonthSpend(me, filter, po, today));
                previous.put("spend_this_month", spendInRange(me, filter, po, previousStart, previousEnd));
                previous.put("spend_last_month", lastMonthSpend(me, filter, po, today.minusMonths(1)));
                if (rule(me,"goods_receipts").allowed()) {
                    result.put("overdue_orders", overdue(me, filter, po));
                    previous.put("overdue_orders", overdueForPeriod(me, filter, po, previousStart, previousEnd));
                }
            }
        }

        ReadRule items = rule(me, "items");
        if (items.allowed()) {
            Map<String, Object> inventory = inventoryMetrics(filter);
            result.put("low_stock_count", value(inventory, "low_stock_count"));
            result.put("out_of_stock_count", value(inventory, "out_of_stock_count"));
            previous.put("low_stock_count", null);
            previous.put("out_of_stock_count", null);
            ReadRule lines = rule(me, "purchase_order_items");
            if (lines.allowed()) {
                result.put("stock_value", stockValue(filter));
                previous.put("stock_value", null);
            }
        }

        ReadRule receipts = rule(me, "goods_receipts");
        if (receipts.allowed() && po.allowed() && items.allowed()) {
            Map<String, Object> counts = receiptMetrics(me, filter, receipts, start, end);
            result.put("receipts_this_month", Map.of("count", value(counts, "receipt_count"), "units", value(counts, "units")));
            Map<String, Object> old = receiptMetrics(me, filter, receipts, previousStart, previousEnd);
            previous.put("receipts_this_month", Map.of("count", value(old, "receipt_count"), "units", value(old, "units")));
        }

        if (po.allowed() && rule(me, "purchase_order_items").allowed() && receipts.allowed()) {
            Map<String, Object> fill = fillRate(filter, me, po);
            result.put("fill_rate_percent", value(fill, "fill_rate_percent"));
            previous.put("fill_rate_percent", value(fillRateForPeriod(me, filter, po, previousStart, previousEnd), "fill_rate_percent"));
        }
        return result;
    }

    public List<Map<String, Object>> ordersByStatus(Me me, Filter filter) {
        require(me, "purchase_orders"); require(me, "purchase_order_items");
        requireFilters(me,filter);
        SqlWhere where = orderWhere(me, filter, true);
        String sql = "SELECT p.status,COUNT(*) AS count,COALESCE(SUM(v.total),0) AS total_value " +
                "FROM purchase_orders p LEFT JOIN (SELECT po_id,SUM(quantity*unit_cost) AS total FROM purchase_order_items GROUP BY po_id) v USING(po_id) " +
                where.text() + " GROUP BY p.status ORDER BY p.status";
        return rows(sql, where.args());
    }

    public List<Map<String, Object>> spendTrend(Me me, Filter filter, int months) {
        require(me, "purchase_orders"); require(me, "purchase_order_items");
        requireFilters(me,filter);
        int safeMonths = Math.max(1, Math.min(12, months));
        LocalDate first = filter.from() == null ? YearMonth.now().minusMonths(safeMonths - 1L).atDay(1) : YearMonth.from(filter.from()).atDay(1);
        Filter ranged = mergeDate(filter, first, filter.to() == null ? LocalDate.now() : filter.to());
        SqlWhere where = orderWhere(me, ranged, true);
        String sql = "WITH month_series AS (SELECT generate_series(date_trunc('month',?::date),date_trunc('month',?::date),interval '1 month') AS month_start), " +
                "spend AS (SELECT date_trunc('month',p.order_date)::date AS month,SUM(l.quantity*l.unit_cost) AS spend,COUNT(DISTINCT p.po_id) AS order_count " +
                "FROM purchase_orders p JOIN purchase_order_items l USING(po_id) " + append(where, "p.status<>'Cancelled'") + " " +
                "GROUP BY date_trunc('month',p.order_date)) " +
                "SELECT to_char(m.month_start,'YYYY-MM') AS month,COALESCE(s.spend,0) AS spend,COALESCE(s.order_count,0) AS order_count " +
                "FROM month_series m LEFT JOIN spend s ON s.month=m.month_start::date ORDER BY m.month_start";
        List<Object> args = new ArrayList<>(List.of(first, ranged.to() == null ? LocalDate.now() : ranged.to()));
        args.addAll(where.args());
        return rows(sql, args);
    }

    public List<Map<String, Object>> spendBySupplier(Me me, Filter filter, int limit) {
        require(me, "purchase_orders"); require(me, "purchase_order_items"); require(me, "suppliers");
        requireFilters(me,filter);
        SqlWhere where = orderWhere(me, filter, true);
        return rows("SELECT s.name AS supplier,SUM(l.quantity*l.unit_cost) AS spend,COUNT(DISTINCT p.po_id) AS order_count " +
                "FROM purchase_orders p JOIN suppliers s USING(supplier_id) JOIN purchase_order_items l USING(po_id) " +
                append(where, "p.status<>'Cancelled'") + " GROUP BY s.supplier_id,s.name ORDER BY spend DESC LIMIT ?", withLimit(where.args(), limit));
    }

    public List<Map<String, Object>> spendByCategory(Me me, Filter filter) {
        require(me, "purchase_orders"); require(me, "purchase_order_items"); require(me, "items"); require(me, "categories");
        requireFilters(me,filter);
        SqlWhere where = orderWhere(me, filter, true);
        return rows("SELECT c.name AS category,COALESCE(SUM(l.quantity*l.unit_cost),0) AS spend " +
                "FROM purchase_orders p JOIN purchase_order_items l USING(po_id) JOIN items i USING(item_id) JOIN categories c USING(category_id) " +
                append(where, "p.status<>'Cancelled'") + " GROUP BY c.category_id,c.name ORDER BY spend DESC", where.args());
    }

    public List<Map<String, Object>> stockByCategory(Me me, Filter filter) {
        require(me, "items"); require(me, "categories");
        requireFilters(me,filter);
        SqlWhere where = itemWhere(filter);
        return rows("SELECT c.name AS category,COALESCE(SUM(i.stock_qty),0) AS stock_qty,COALESCE(SUM(i.capacity),0) AS capacity " +
                "FROM items i JOIN categories c USING(category_id) " + where.text() + " GROUP BY c.category_id,c.name ORDER BY stock_qty DESC", where.args());
    }

    public List<Map<String, Object>> lowStock(Me me, Filter filter, int limit) {
        require(me, "items");
        requireFilters(me,filter);
        SqlWhere where = itemWhere(filter);
        boolean suggestions = rule(me, "supplier_items").allowed() && rule(me, "suppliers").allowed();
        String suggestion = suggestions ? "(SELECT s.name FROM supplier_items si JOIN suppliers s USING(supplier_id) WHERE si.item_id=i.item_id ORDER BY si.price,si.lead_days LIMIT 1)" : "NULL::text";
        String sql = "SELECT i.item_id,i.sku,i.name,i.stock_qty,i.reorder_level,i.capacity," + suggestion + " AS supplier_suggestion " +
                "FROM items i " + where.text() + (where.text().contains("WHERE") ? " AND" : " WHERE") + " i.is_active=TRUE AND i.stock_qty<=i.reorder_level " +
                "ORDER BY (i.reorder_level-i.stock_qty) DESC,i.name LIMIT ?";
        return rows(sql, withLimit(where.args(), limit));
    }

    public List<Map<String, Object>> nearCapacity(Me me, Filter filter, int limit) {
        require(me, "items"); requireFilters(me,filter); SqlWhere where = itemWhere(filter);
        return rows("SELECT i.item_id,i.sku,i.name,i.stock_qty,i.capacity,i.reorder_level, " +
                "CASE WHEN i.capacity=0 THEN 0 ELSE ROUND(i.stock_qty::numeric*100/NULLIF(i.capacity,0),1) END AS capacity_percent " +
                "FROM items i " + where.text() + (where.text().contains("WHERE") ? " AND" : " WHERE") +
                " i.is_active=TRUE AND i.capacity>0 AND i.stock_qty::numeric/NULLIF(i.capacity,0)>=0.8 " +
                "ORDER BY i.stock_qty::numeric/NULLIF(i.capacity,0) DESC,i.name LIMIT ?", withLimit(where.args(), limit));
    }

    public List<Map<String, Object>> recentOrders(Me me, Filter filter, int limit) {
        require(me, "purchase_orders"); require(me, "purchase_order_items"); require(me,"goods_receipts"); requireFilters(me,filter);
        SqlWhere where = orderWhere(me, filter, true);
        boolean suppliersReadable=rule(me,"suppliers").allowed();
        String supplierColumn = suppliersReadable ? "s.name" : "CAST(p.supplier_id AS TEXT)";
        String sql = "WITH lines AS (SELECT po_id,SUM(quantity) AS ordered FROM purchase_order_items GROUP BY po_id), " +
                "received AS (SELECT po_id,SUM(received_qty) AS received FROM goods_receipts GROUP BY po_id) " +
                "SELECT p.po_id," + supplierColumn + " AS supplier,p.order_date,p.status,COALESCE(v.total,0) AS total, " +
                "CASE WHEN COALESCE(l.ordered,0)=0 THEN 0 ELSE ROUND(COALESCE(r.received,0)::numeric*100/l.ordered,1) END AS progress_percent " +
                "FROM purchase_orders p " + (suppliersReadable ? "LEFT JOIN suppliers s USING(supplier_id) " : "") +
                "LEFT JOIN (SELECT po_id,SUM(quantity*unit_cost) AS total FROM purchase_order_items GROUP BY po_id) v USING(po_id) " +
                "LEFT JOIN lines l USING(po_id) LEFT JOIN received r USING(po_id) " + where.text() + " ORDER BY p.order_date DESC,p.po_id DESC LIMIT ?";
        return rows(sql, withLimit(where.args(), limit));
    }

    public List<Map<String, Object>> recentReceipts(Me me, Filter filter, int limit) {
        require(me, "goods_receipts"); require(me, "items"); require(me,"purchase_orders"); requireFilters(me,filter);
        SqlWhere where = receiptWhere(me, filter);
        boolean employeesReadable = rule(me, "employees").allowed();
        String receiver = employeesReadable ? "e.name" : "CAST(g.employee_id AS TEXT)";
        String sql = "SELECT g.receipt_id,g.po_id,i.name AS item,g.received_qty AS qty,g.receipt_date," + receiver + " AS received_by " +
                "FROM goods_receipts g JOIN purchase_orders p USING(po_id) JOIN items i USING(item_id) " + (employeesReadable ? "LEFT JOIN employees e USING(employee_id) " : "") + where.text() +
                " ORDER BY g.receipt_date DESC,g.receipt_id DESC LIMIT ?";
        return rows(sql, withLimit(where.args(), limit));
    }

    public List<Map<String, Object>> supplierPerformance(Me me, Filter filter) {
        require(me, "suppliers"); require(me, "purchase_orders"); require(me, "purchase_order_items"); require(me, "goods_receipts");
        requireFilters(me,filter);
        SqlWhere where = orderWhere(me, filter, true);
        String sql = "WITH scoped AS (SELECT p.* FROM purchase_orders p " + where.text() + "), " +
                "orders AS (SELECT s.supplier_id,s.name,COUNT(DISTINCT p.po_id) AS orders, " +
                "AVG(CASE WHEN p.expected_date IS NULL THEN NULL WHEN EXISTS(SELECT 1 FROM goods_receipts g WHERE g.po_id=p.po_id AND g.receipt_date<=p.expected_date) THEN 100.0 ELSE 0.0 END) AS on_time_percent, " +
                "AVG(CASE WHEN p.expected_date IS NULL THEN NULL ELSE GREATEST(0,(SELECT MIN(g.receipt_date) FROM goods_receipts g WHERE g.po_id=p.po_id)-p.expected_date) END) AS avg_delay_days " +
                "FROM scoped p JOIN suppliers s USING(supplier_id) GROUP BY s.supplier_id,s.name), " +
                "fill AS (SELECT p.supplier_id,CASE WHEN SUM(l.quantity)=0 THEN 0 ELSE SUM(COALESCE(g.received,0))::numeric*100/SUM(l.quantity) END AS fill_rate_percent " +
                "FROM scoped p JOIN purchase_order_items l USING(po_id) LEFT JOIN (SELECT po_id,item_id,SUM(received_qty) AS received FROM goods_receipts GROUP BY po_id,item_id) g USING(po_id,item_id) " +
                "GROUP BY p.supplier_id) " +
                "SELECT o.name AS supplier,o.orders,COALESCE(ROUND(o.on_time_percent,1),0) AS on_time_percent,COALESCE(ROUND(o.avg_delay_days,1),0) AS avg_delay_days,COALESCE(ROUND(f.fill_rate_percent,1),0) AS fill_rate_percent " +
                "FROM orders o LEFT JOIN fill f USING(supplier_id) ORDER BY o.name";
        return rows(sql, where.args());
    }

    public List<Map<String, Object>> alerts(Me me, Filter filter) {
        List<Map<String, Object>> alerts = new ArrayList<>();
        ReadRule itemRule = rule(me, "items");
        if (itemRule.allowed()) {
            if (!filtersReadable(me,filter)) return alerts;
            SqlWhere itemScope=itemWhere(filter);
            Map<String, Object> counts = jdbc.queryForMap("SELECT COUNT(*) FILTER(WHERE i.stock_qty<=i.reorder_level) AS low,COUNT(*) FILTER(WHERE i.stock_qty=0) AS out " +
                    "FROM items i " + append(itemScope,"i.is_active=TRUE"), itemScope.args().toArray());
            long low = number(counts.get("low")); long out = number(counts.get("out"));
            if (out > 0) alerts.add(alert("danger", out + (out == 1 ? " item is out of stock" : " items are out of stock"), "/items"));
            else if (low > 0) alerts.add(alert("warning", low + (low == 1 ? " item below reorder level" : " items below reorder level"), "/items"));
            List<Map<String,Object>> capacity = nearCapacity(me, filter, 1);
            if (!capacity.isEmpty()) {
                Map<String,Object> item = capacity.get(0);
                alerts.add(alert("warning", item.get("name") + " is at " + item.get("capacity_percent") + "% capacity", "/items?search=" + item.get("sku")));
            }
        }
        ReadRule po = rule(me, "purchase_orders");
        if (po.allowed() && rule(me,"purchase_order_items").allowed() && rule(me,"goods_receipts").allowed()) {
            SqlWhere where = orderWhere(me, filter, true);
            String sql = "SELECT p.po_id,p.po_number,(CURRENT_DATE-p.order_date) AS age FROM purchase_orders p " + append(where,
                    "p.status IN('Ordered','Partially Received') AND p.order_date<CURRENT_DATE-INTERVAL '14 days' " +
                    "AND EXISTS(SELECT 1 FROM purchase_order_items l WHERE l.po_id=p.po_id AND l.quantity>COALESCE((SELECT SUM(g.received_qty) FROM goods_receipts g WHERE g.po_id=l.po_id AND g.item_id=l.item_id),0)) " +
                    "ORDER BY p.order_date LIMIT 1");
            List<Map<String,Object>> overdue = jdbc.queryForList(sql, where.args().toArray());
            if (!overdue.isEmpty()) alerts.add(alert("danger", overdue.get(0).get("po_number") + " is " + overdue.get(0).get("age") + " days overdue", "/purchase_orders?status=Ordered"));
        }
        return alerts;
    }

    private Map<String, Object> orderCountMetrics(Me me, Filter filter, ReadRule po, LocalDate from, LocalDate to, String approvalStatus) {
        SqlWhere where = orderWhere(me, filter, true, from, to, po.ownOnly());
        String sql = "SELECT COUNT(*) FILTER(WHERE p.status IN('Ordered','Partially Received')) AS open_orders," +
                "COUNT(*) FILTER(WHERE p.status=?) AS awaiting_approval,COUNT(*) AS orders_count FROM purchase_orders p " + where.text();
        List<Object> args = new ArrayList<>(where.args()); args.add(approvalStatus);
        return jdbc.queryForMap(sql,args.toArray());
    }

    private BigDecimal spendInRange(Me me,Filter filter,ReadRule po,LocalDate from,LocalDate to) {
        SqlWhere where=orderWhere(me,filter,true,from,to,po.ownOnly());
        Object value=jdbc.queryForObject("SELECT COALESCE(SUM(l.quantity*l.unit_cost),0) FROM purchase_orders p JOIN purchase_order_items l USING(po_id) " +
                append(where,"p.status<>'Cancelled'"),BigDecimal.class,where.args().toArray());
        return value instanceof BigDecimal decimal ? decimal : BigDecimal.ZERO;
    }

    private Map<String, Object> inventoryMetrics(Filter filter) {
        SqlWhere where = itemWhere(filter);
        return jdbc.queryForMap("SELECT COUNT(*) FILTER(WHERE i.stock_qty<=i.reorder_level) AS low_stock_count, " +
                "COUNT(*) FILTER(WHERE i.stock_qty=0) AS out_of_stock_count FROM items i " + where.text() +
                (where.text().contains("WHERE") ? " AND" : " WHERE") + " i.is_active=TRUE", where.args().toArray());
    }

    private BigDecimal stockValue(Filter filter) {
        SqlWhere where = itemWhere(filter);
        String sql = "SELECT COALESCE(SUM(i.stock_qty*COALESCE((SELECT l.unit_cost FROM purchase_order_items l JOIN purchase_orders p USING(po_id) " +
                "WHERE l.item_id=i.item_id AND p.status NOT IN('Draft','Rejected','Cancelled') ORDER BY p.order_date DESC,p.po_id DESC LIMIT 1),0)),0) AS stock_value FROM items i " +
                where.text() + (where.text().contains("WHERE") ? " AND" : " WHERE") + " i.is_active=TRUE";
        Object result = jdbc.queryForMap(sql, where.args().toArray()).get("stock_value");
        return result instanceof BigDecimal decimal ? decimal : BigDecimal.valueOf(number(result));
    }

    private Map<String, Object> receiptMetrics(Me me, Filter filter, ReadRule rule, LocalDate from, LocalDate to) {
        SqlWhere where = receiptWhere(me, filter, from, to, rule.ownOnly());
        return jdbc.queryForMap("SELECT COUNT(*) AS receipt_count,COALESCE(SUM(g.received_qty),0) AS units FROM goods_receipts g JOIN purchase_orders p USING(po_id) JOIN items i USING(item_id) " + where.text(), where.args().toArray());
    }

    private Map<String, Object> fillRate(Filter filter, Me me, ReadRule po) {
        return fillRateForPeriod(me, filter, po, filter.from(), filter.to());
    }

    private Map<String, Object> fillRateForPeriod(Me me, Filter filter, ReadRule po, LocalDate from, LocalDate to) {
        SqlWhere where = orderWhere(me, filter, false, from, to, po.ownOnly());
        return jdbc.queryForMap("SELECT CASE WHEN COALESCE(SUM(l.quantity),0)=0 THEN 0 " +
                "ELSE ROUND(COALESCE(SUM(g.received),0)::numeric*100/SUM(l.quantity),1) END AS fill_rate_percent " +
                "FROM purchase_orders p JOIN purchase_order_items l USING(po_id) LEFT JOIN " +
                "(SELECT po_id,item_id,SUM(received_qty) AS received FROM goods_receipts GROUP BY po_id,item_id) g USING(po_id,item_id) " +
                append(where, "p.status<>'Draft'"), where.args().toArray());
    }

    private long overdue(Me me, Filter filter, ReadRule po) { return overdueForPeriod(me, filter, po, filter.from(), filter.to()); }

    private long overdueForPeriod(Me me, Filter filter, ReadRule po, LocalDate from, LocalDate to) {
        SqlWhere where = orderWhere(me, filter, false, from, to, po.ownOnly());
        Object value = jdbc.queryForObject("SELECT COUNT(*) FROM purchase_orders p " + append(where,
                "p.status IN('Ordered','Partially Received') AND p.order_date<CURRENT_DATE-INTERVAL '14 days' " +
                "AND EXISTS(SELECT 1 FROM purchase_order_items l WHERE l.po_id=p.po_id AND l.quantity>COALESCE((SELECT SUM(g.received_qty) FROM goods_receipts g WHERE g.po_id=l.po_id AND g.item_id=l.item_id),0))"), Long.class, where.args().toArray());
        return number(value);
    }

    private BigDecimal lastMonthSpend(Me me, Filter filter, ReadRule po, LocalDate reference) {
        YearMonth previousMonth = YearMonth.from(reference).minusMonths(1);
        Filter monthly = new Filter(previousMonth.atDay(1), previousMonth.atEndOfMonth(), filter.supplierId(), filter.categoryId());
        SqlWhere where = orderWhere(me, monthly, true, monthly.from(), monthly.to(), po.ownOnly());
        Object value = jdbc.queryForObject("SELECT COALESCE(SUM(l.quantity*l.unit_cost),0) FROM purchase_orders p JOIN purchase_order_items l USING(po_id) " + append(where,"p.status<>'Cancelled'"), BigDecimal.class, where.args().toArray());
        return value instanceof BigDecimal decimal ? decimal : BigDecimal.ZERO;
    }

    private String approvalStatus() {
        Boolean supported = jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='purchase_orders'::regclass AND contype='c' AND pg_get_constraintdef(oid) ILIKE '%Pending Approval%')", Boolean.class);
        return Boolean.TRUE.equals(supported) ? "Pending Approval" : "Draft";
    }

    private SqlWhere orderWhere(Me me, Filter filter, boolean includeDate) {
        ReadRule permission = rule(me, "purchase_orders");
        return orderWhere(me, filter, includeDate, filter.from(), filter.to(), permission.ownOnly());
    }

    private SqlWhere orderWhere(Me me, Filter filter, boolean includeDate, LocalDate from, LocalDate to, boolean ownOnly) {
        List<String> clauses = new ArrayList<>(); List<Object> args = new ArrayList<>();
        if (includeDate && from != null) { clauses.add("p.order_date>=?"); args.add(from); }
        if (includeDate && to != null) { clauses.add("p.order_date<=?"); args.add(to); }
        if (filter.supplierId() != null) { clauses.add("p.supplier_id=?"); args.add(filter.supplierId()); }
        if (filter.categoryId() != null) { clauses.add("EXISTS(SELECT 1 FROM purchase_order_items ql JOIN items qi USING(item_id) WHERE ql.po_id=p.po_id AND qi.category_id=?)"); args.add(filter.categoryId()); }
        if (ownOnly || me.supplierId() != null) {
            if (me.supplierId() != null) { clauses.add("p.supplier_id=?"); args.add(me.supplierId()); }
            else if (me.empId() != null) { clauses.add("p.employee_id=?"); args.add(me.empId()); }
            else clauses.add("1=0");
        }
        return where(clauses,args);
    }

    private SqlWhere itemWhere(Filter filter) {
        List<String> clauses = new ArrayList<>(); List<Object> args = new ArrayList<>();
        if (filter.categoryId() != null) { clauses.add("i.category_id=?"); args.add(filter.categoryId()); }
        if (filter.supplierId() != null) { clauses.add("EXISTS(SELECT 1 FROM supplier_items si WHERE si.item_id=i.item_id AND si.supplier_id=?)"); args.add(filter.supplierId()); }
        return where(clauses,args);
    }

    private SqlWhere receiptWhere(Me me, Filter filter) {
        ReadRule rule = rule(me,"goods_receipts"); return receiptWhere(me,filter,filter.from(),filter.to(),rule.ownOnly());
    }

    private SqlWhere receiptWhere(Me me, Filter filter, LocalDate from, LocalDate to, boolean ownOnly) {
        List<String> clauses = new ArrayList<>(); List<Object> args = new ArrayList<>();
        if (from != null) { clauses.add("g.receipt_date>=?"); args.add(from); }
        if (to != null) { clauses.add("g.receipt_date<=?"); args.add(to); }
        if (filter.supplierId() != null) { clauses.add("p.supplier_id=?"); args.add(filter.supplierId()); }
        if (filter.categoryId() != null) { clauses.add("i.category_id=?"); args.add(filter.categoryId()); }
        if (ownOnly || me.supplierId() != null) {
            if (me.supplierId() != null) { clauses.add("p.supplier_id=?"); args.add(me.supplierId()); }
            else if (me.empId() != null) { clauses.add("p.employee_id=?"); args.add(me.empId()); }
            else clauses.add("1=0");
        }
        return where(clauses,args);
    }

    private ReadRule rule(Me me, String entity) {
        List<Map<String,Object>> rows = jdbc.queryForList("SELECT can_read,own_only FROM permissions WHERE role_id=? AND entity=?", me.roleId(), entity);
        if (rows.isEmpty()) return new ReadRule(false,false);
        return new ReadRule(Boolean.TRUE.equals(rows.get(0).get("can_read")), Boolean.TRUE.equals(rows.get(0).get("own_only")));
    }

    private void require(Me me, String... entities) {
        for (String entity : entities) if (!rule(me,entity).allowed())
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Dashboard data is not available for " + entity);
    }

    private boolean filtersReadable(Me me, Filter filter) {
        return (filter.supplierId() == null || (rule(me,"suppliers").allowed() && rule(me,"supplier_items").allowed())) &&
                (filter.categoryId() == null || (rule(me,"categories").allowed() && rule(me,"items").allowed()));
    }

    private void requireFilters(Me me, Filter filter) {
        if (!filtersReadable(me,filter)) throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Dashboard filter is not available for this role");
    }

    private String append(SqlWhere where, String predicate) {
        return where.text().contains("WHERE") ? where.text() + " AND " + predicate : where.text() + " WHERE " + predicate;
    }

    private SqlWhere where(List<String> clauses,List<Object> args) { return where(clauses,args,""); }
    private SqlWhere where(List<String> clauses,List<Object> args,String joins) {
        String joinText = joins.isBlank() ? "" : " "+joins+" ";
        String clauseText = clauses.isEmpty() ? "" : "WHERE "+String.join(" AND ",clauses);
        return new SqlWhere(joinText+clauseText,args);
    }

    private List<Map<String,Object>> rows(String sql,List<Object> args) { return jdbc.queryForList(sql,args.toArray()); }
    private List<Object> withLimit(List<Object> args,int limit) { List<Object> result=new ArrayList<>(args); result.add(Math.max(1,Math.min(50,limit))); return result; }
    private Filter mergeDate(Filter source,LocalDate from,LocalDate to) { return new Filter(from,to,source.supplierId(),source.categoryId()); }
    private Map<String,Object> alert(String level,String text,String link) { return Map.of("level",level,"text",text,"link",link); }
    private Object value(Map<String,Object> map,String key) { Object result=map.get(key); return result == null ? 0 : result; }
    private long number(Object value) { return value instanceof Number number ? number.longValue() : 0; }
}
