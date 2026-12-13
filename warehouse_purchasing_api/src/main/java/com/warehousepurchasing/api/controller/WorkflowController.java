package com.warehousepurchasing.api.controller;

import com.warehousepurchasing.api.security.Me;
import com.warehousepurchasing.api.service.AuditLogService;
import com.warehousepurchasing.api.service.CrudService;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api")
public class WorkflowController {
    private final JdbcTemplate jdbc;
    private final CrudService crud;
    private final AuditLogService audit;
    public WorkflowController(JdbcTemplate jdbc,CrudService crud,AuditLogService audit) {
        this.jdbc=jdbc;this.crud=crud;this.audit=audit;
    }

    @GetMapping("/dashboard")
    Map<String,Object> dashboard(@AuthenticationPrincipal Me me) {
        String role=jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,me.roleId());
        if(role.equalsIgnoreCase("Supplier")&&me.supplierId()==null)
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Supplier account is not linked to a supplier");
        String owner=me.supplierId()==null?"":" AND supplier_id="+me.supplierId();
        long open=count("SELECT COUNT(*) FROM purchase_orders WHERE status IN('Pending Approval','Approved','Ordered','Partially Received')"+owner);
        long approval=count("SELECT COUNT(*) FROM purchase_orders WHERE status='Pending Approval'"+owner);
        long overdue=count("SELECT COUNT(*) FROM purchase_orders WHERE expected_date<CURRENT_DATE AND status NOT IN('Received','Cancelled','Rejected')"+owner);
        if(role.equalsIgnoreCase("Supplier")) {
            var supplierSpend=jdbc.queryForObject("SELECT COALESCE(SUM(l.quantity*l.unit_cost),0) FROM purchase_order_items l JOIN purchase_orders p USING(po_id) WHERE p.supplier_id=? AND p.order_date>=DATE_TRUNC('month',CURRENT_DATE) AND p.status NOT IN('Draft','Rejected','Cancelled')",java.math.BigDecimal.class,me.supplierId());
            return Map.of("open_orders",open,"awaiting_approval",approval,"overdue_deliveries",overdue,
                    "low_stock",0,"stock_value",java.math.BigDecimal.ZERO,"spend_month",supplierSpend);
        }
        return Map.of("open_orders",open,
                "awaiting_approval",approval,
                "overdue_deliveries",overdue,
                "low_stock",count("SELECT COUNT(*) FROM items WHERE is_active=TRUE AND stock_qty<=reorder_level"),
                "stock_value",jdbc.queryForObject("SELECT COALESCE(SUM(i.stock_qty*COALESCE((SELECT l.unit_cost FROM purchase_order_items l JOIN purchase_orders p USING(po_id) WHERE l.item_id=i.item_id AND p.status NOT IN('Draft','Rejected','Cancelled') ORDER BY p.order_date DESC,p.po_id DESC LIMIT 1),(SELECT si.price FROM supplier_items si WHERE si.item_id=i.item_id ORDER BY si.price LIMIT 1),0)),0) FROM items i WHERE i.is_active=TRUE",java.math.BigDecimal.class),
                "spend_month",jdbc.queryForObject("SELECT COALESCE(SUM(l.quantity*l.unit_cost),0) FROM purchase_order_items l JOIN purchase_orders p USING(po_id) WHERE p.order_date>=DATE_TRUNC('month',CURRENT_DATE) AND p.status NOT IN('Draft','Rejected','Cancelled')"+(me.supplierId()==null?"":" AND p.supplier_id="+me.supplierId()),java.math.BigDecimal.class));
    }

    @PostMapping("/orders/suggest-reorder")
    List<Map<String,Object>> suggestReorder(@AuthenticationPrincipal Me me) { return crud.suggestReorder(me); }

    @PostMapping("/stock/adjust")
    Map<String,String> adjust(@RequestBody Map<String,Object> body,@AuthenticationPrincipal Me me) {
        requireInventoryRole(me);
        crud.adjustStock(number(body.get("item_id")),number(body.get("quantity")),"ADJUSTMENT",text(body,"reason"),me,false);
        return Map.of("message","Stock adjustment posted");
    }

    @PostMapping("/stock/count")
    Map<String,String> count(@RequestBody Map<String,Object> body,@AuthenticationPrincipal Me me) {
        requireInventoryRole(me);
        crud.adjustStock(number(body.get("item_id")),number(body.get("counted_qty")),"COUNT",text(body,"reason"),me,true);
        return Map.of("message","Stock count posted");
    }

    @GetMapping("/items/barcode/{barcode}")
    Map<String,Object> barcode(@PathVariable String barcode,@AuthenticationPrincipal Me me) {
        if(jdbc.queryForList("SELECT 1 FROM permissions WHERE role_id=? AND entity='items' AND can_read=TRUE",me.roleId()).isEmpty())
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Product access is not available to your role");
        var rows=jdbc.queryForList("SELECT * FROM items WHERE barcode=? AND is_active=TRUE",barcode);
        if(rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"No active product matches this barcode");
        return rows.get(0);
    }

    @PostMapping("/import/{entity}")
    Map<String,Object> importCsv(@PathVariable String entity,@RequestBody Map<String,String> body,@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin");
        if(!List.of("items","suppliers").contains(entity)) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Import supports items and suppliers");
        String csv=body.getOrDefault("csv","");
        List<List<String>> records=parseCsv(csv);
        if(records.size()<2) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"CSV must include a header and at least one row");
        List<String> headers=records.get(0).stream().map(String::trim).toList();int imported=0;List<String> errors=new java.util.ArrayList<>();
        for(int index=1;index<records.size();index++) {
            var record=records.get(index);if(record.stream().allMatch(String::isBlank))continue;
            Map<String,Object> row=new java.util.LinkedHashMap<>();for(int i=0;i<Math.min(headers.size(),record.size());i++) row.put(headers.get(i),record.get(i));
            try { crud.save("create",entity,null,row,me);imported++; }
            catch(Exception e){errors.add("row "+(index+1)+": "+e.getMessage());}
        }
        return Map.of("imported",imported,"errors",errors);
    }

    @GetMapping("/settings/approval-limit")
    Map<String,Object> approvalLimit(@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin");
        return Map.of("approval_limit",jdbc.queryForObject("SELECT setting_value FROM settings WHERE setting_key='approval_limit'",String.class));
    }

    @PutMapping("/settings/approval-limit")
    @Transactional
    Map<String,String> updateApprovalLimit(@RequestBody Map<String,String> body,@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin");
        java.math.BigDecimal value;
        try { value=new java.math.BigDecimal(body.getOrDefault("approval_limit","")); }
        catch(Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Enter a valid approval amount"); }
        if(value.signum()<0) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Approval amount must be zero or greater");
        jdbc.update("UPDATE settings SET setting_value=? WHERE setting_key='approval_limit'",value.toPlainString());
        audit.write(me.userId(),"UPDATE_SETTING","settings","approval_limit",value.toPlainString());
        return Map.of("message","Approval limit updated");
    }

    @GetMapping("/reports/spend")
    List<Map<String,Object>> spend(@RequestParam(required=false) LocalDate from,@RequestParam(required=false) LocalDate to,
                                   @RequestParam(defaultValue="supplier") String group,@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin","Purchasing Manager","Auditor");
        String field=switch(group) { case "category"->"c.name";case "month"->"TO_CHAR(p.order_date,'YYYY-MM')";default->"s.name"; };
        String sql="SELECT "+field+" AS group_name,SUM(l.quantity*l.unit_cost) AS spend FROM purchase_order_items l " +
                "JOIN purchase_orders p USING(po_id) JOIN suppliers s USING(supplier_id) JOIN items i USING(item_id) JOIN categories c USING(category_id) " +
                "WHERE p.status NOT IN('Draft','Rejected','Cancelled') AND (?::date IS NULL OR p.order_date>=?) AND (?::date IS NULL OR p.order_date<=?) " +
                "GROUP BY group_name ORDER BY group_name";
        return jdbc.queryForList(sql,from,from,to,to);
    }

    @GetMapping("/reports/stock-valuation")
    List<Map<String,Object>> valuation(@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin","Purchasing Manager","Auditor");
        return jdbc.queryForList("SELECT i.item_id,i.sku,i.name,i.stock_qty,COALESCE((SELECT l.unit_cost FROM purchase_order_items l JOIN purchase_orders p USING(po_id) WHERE l.item_id=i.item_id AND p.status NOT IN('Draft','Rejected','Cancelled') ORDER BY p.order_date DESC,p.po_id DESC LIMIT 1),(SELECT si.price FROM supplier_items si WHERE si.item_id=i.item_id ORDER BY si.price LIMIT 1),0) AS unit_cost," +
                "i.stock_qty*COALESCE((SELECT l.unit_cost FROM purchase_order_items l JOIN purchase_orders p USING(po_id) WHERE l.item_id=i.item_id AND p.status NOT IN('Draft','Rejected','Cancelled') ORDER BY p.order_date DESC,p.po_id DESC LIMIT 1),(SELECT si.price FROM supplier_items si WHERE si.item_id=i.item_id ORDER BY si.price LIMIT 1),0) AS stock_value " +
                "FROM items i WHERE i.is_active=TRUE ORDER BY i.name");
    }

    @GetMapping("/reports/receipts")
    List<Map<String,Object>> receipts(@RequestParam(required=false) LocalDate from,@RequestParam(required=false) LocalDate to,@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin","Purchasing Manager","Auditor");
        return jdbc.queryForList("SELECT g.*,p.po_number,i.sku,i.name AS item_name,s.name AS supplier_name FROM goods_receipts g " +
                "JOIN purchase_orders p USING(po_id) JOIN items i USING(item_id) JOIN suppliers s USING(supplier_id) " +
                "WHERE (?::date IS NULL OR receipt_date>=?) AND (?::date IS NULL OR receipt_date<=?) ORDER BY receipt_date DESC",from,from,to,to);
    }

    @GetMapping("/reports/suppliers")
    List<Map<String,Object>> suppliers(@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin","Purchasing Manager","Auditor");
        return jdbc.queryForList("SELECT s.supplier_id,s.name,COUNT(g.receipt_id) AS receipts," +
                "AVG(CASE WHEN p.expected_date IS NULL THEN NULL ELSE CASE WHEN g.receipt_date<=p.expected_date THEN 100.0 ELSE 0.0 END END) AS on_time_percent," +
                "AVG(CASE WHEN p.expected_date IS NULL THEN NULL ELSE GREATEST(0,g.receipt_date-p.expected_date) END) AS average_delay_days " +
                "FROM suppliers s LEFT JOIN purchase_orders p USING(supplier_id) LEFT JOIN goods_receipts g USING(po_id) GROUP BY s.supplier_id,s.name ORDER BY s.name");
    }

    @GetMapping("/reports/movements/{itemId}")
    List<Map<String,Object>> movements(@PathVariable long itemId,@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin","Warehouse Manager","Warehouse Clerk","Auditor");
        return jdbc.queryForList("SELECT m.*,u.username FROM stock_movements m LEFT JOIN users u USING(user_id) WHERE item_id=? ORDER BY created_at DESC",itemId);
    }

    @GetMapping("/reports/{name}/csv")
    ResponseEntity<String> csv(@PathVariable String name,@RequestParam(required=false) LocalDate from,@RequestParam(required=false) LocalDate to,@AuthenticationPrincipal Me me) {
        requireRole(me,"Admin","Purchasing Manager","Auditor");
        List<Map<String,Object>> rows=switch(name) {
            case "spend"->spend(from,to,"supplier",me); case "valuation"->valuation(me); case "receipts"->receipts(from,to,me);
            case "suppliers"->suppliers(me); default->throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Unknown report");
        };
        String body=rows.isEmpty()?"":rows.get(0).keySet().stream().map(this::csvCell).collect(Collectors.joining(","))+"\n"+
                rows.stream().map(row->row.values().stream().map(v->csvCell(String.valueOf(v))).collect(Collectors.joining(","))).collect(Collectors.joining("\n"));
        return ResponseEntity.ok().header(HttpHeaders.CONTENT_DISPOSITION,"attachment; filename=warehouse-"+name+".csv")
                .contentType(MediaType.parseMediaType("text/csv; charset=utf-8")).body(body);
    }

    @GetMapping(value="/purchase-orders/{id}/print",produces=MediaType.TEXT_HTML_VALUE)
    String printPo(@PathVariable long id,@AuthenticationPrincipal Me me) {
        var po=jdbc.queryForMap("SELECT p.*,s.name AS supplier_name,e.name AS buyer FROM purchase_orders p JOIN suppliers s USING(supplier_id) JOIN employees e USING(employee_id) WHERE po_id=?",id);
        var own=jdbc.queryForList("SELECT own_only FROM permissions WHERE role_id=? AND entity='purchase_orders' AND can_read=TRUE",me.roleId());
        if(own.isEmpty())throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Purchase order access is not available to your role");
        String role=jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,me.roleId());
        if(role.equalsIgnoreCase("Supplier")&&me.supplierId()==null)throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Supplier account is not linked to a supplier");
        if(Boolean.TRUE.equals(own.get(0).get("own_only"))||role.equalsIgnoreCase("Supplier")){Object key=me.supplierId()!=null?po.get("supplier_id"):po.get("employee_id");Object actor=me.supplierId()!=null?me.supplierId():me.empId();if(!java.util.Objects.equals(key,actor))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Not your purchase order");}
        var lines=jdbc.queryForList("SELECT i.sku,i.name,l.quantity,l.unit_cost,l.quantity*l.unit_cost AS total FROM purchase_order_items l JOIN items i USING(item_id) WHERE po_id=?",id);
        StringBuilder html=new StringBuilder("<html><head><meta charset='utf-8'><title>Purchase Order</title><style>@media print{button{display:none}}body{font:14px Arial;margin:32px}table{width:100%;border-collapse:collapse}td,th{border:1px solid #aaa;padding:8px}</style></head><body><button onclick='print()'>Print</button>");
        html.append("<h1>").append(esc(po.get("po_number"))).append("</h1><p>Supplier: ").append(esc(po.get("supplier_name"))).append("</p><p>Buyer: ").append(esc(po.get("buyer"))).append("</p><p>Status: ").append(esc(po.get("status"))).append("</p><table><tr><th>SKU</th><th>Item</th><th>Qty</th><th>Cost</th><th>Total</th></tr>");
        for(var line:lines) html.append("<tr><td>").append(esc(line.get("sku"))).append("</td><td>").append(esc(line.get("name"))).append("</td><td>").append(esc(line.get("quantity"))).append("</td><td>").append(esc(line.get("unit_cost"))).append("</td><td>").append(esc(line.get("total"))).append("</td></tr>");
        return html.append("</table></body></html>").toString();
    }

    private long count(String sql){return jdbc.queryForObject(sql,Long.class);}
    private List<List<String>> parseCsv(String csv){
        List<List<String>> rows=new java.util.ArrayList<>();List<String> row=new java.util.ArrayList<>();StringBuilder cell=new StringBuilder();boolean quoted=false;
        for(int i=0;i<csv.length();i++){char c=csv.charAt(i);if(c=='"'){if(quoted&&i+1<csv.length()&&csv.charAt(i+1)=='"'){cell.append('"');i++;}else quoted=!quoted;}else if(c==','&&!quoted){row.add(cell.toString().trim());cell.setLength(0);}else if((c=='\n'||c=='\r')&&!quoted){row.add(cell.toString().trim());cell.setLength(0);if(!(row.size()==1&&row.get(0).isEmpty()))rows.add(row);row=new java.util.ArrayList<>();if(c=='\r'&&i+1<csv.length()&&csv.charAt(i+1)=='\n')i++;}else cell.append(c);}
        if(cell.length()>0||!row.isEmpty()){row.add(cell.toString().trim());rows.add(row);}return rows;
    }
    private String csvCell(String v){return "\""+v.replace("\"","\"\"")+"\"";}
    private String esc(Object v){return String.valueOf(v).replace("&","&amp;").replace("<","&lt;").replace(">","&gt;").replace("\"","&quot;");}
    private String text(Map<String,Object> m,String k){return String.valueOf(m.getOrDefault(k,""));}
    private long number(Object v){try{return Long.parseLong(String.valueOf(v));}catch(Exception e){throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Invalid quantity or item id");}}
    private void requireRole(Me me,String... roles){String name=jdbc.queryForObject("SELECT name FROM roles WHERE role_id=?",String.class,me.roleId());for(String role:roles)if(role.equalsIgnoreCase(name))return;throw new ResponseStatusException(HttpStatus.FORBIDDEN,"This action is restricted to "+String.join(" or ",roles));}
    private void requireInventoryRole(Me me){requireRole(me,"Admin","Warehouse Manager","Warehouse Clerk");}
}
