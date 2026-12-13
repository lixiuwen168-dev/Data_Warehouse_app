package com.warehousepurchasing.api.service;

import com.warehousepurchasing.api.security.Me;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class PurchasingRulesTest {
    @Mock JdbcTemplate jdbc;
    @Mock AuditLogService audit;
    CrudService service;
    @BeforeEach void setUp(){service=new CrudService(jdbc,new BCryptPasswordEncoder(),audit);}

    @Test void largeOrderCannotSkipApprover(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Buyer");
        when(jdbc.queryForObject(contains("SUM(quantity*unit_cost)"),eq(BigDecimal.class),any(Object[].class))).thenReturn(new BigDecimal("6000"));
        when(jdbc.queryForObject(contains("setting_value"),eq(String.class))).thenReturn("5000");
        when(jdbc.queryForList(contains("purchase_order_items WHERE po_id"),any(Object[].class)))
                .thenReturn(List.of(Map.of("item_id",1L)));
        var old=Map.<String,Object>of("status","Draft");
        var values=new LinkedHashMap<String,Object>();values.put("po_id",10L);values.put("status","Approved");
        var error=assertThrows(IllegalArgumentException.class,()->service.rules("update","purchase_orders",values,old,new Me(2,4,6L,null)));
        assertTrue(error.getMessage().contains("requires Approver review"));
    }

    @Test void approverCannotApproveOwnOrder(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Approver");
        var old=Map.<String,Object>of("status","Pending Approval","employee_id",6L);
        var values=new LinkedHashMap<String,Object>();values.put("status","Approved");
        var error=assertThrows(ResponseStatusException.class,()->service.specialPermissions("update","purchase_orders",values,old,new Me(3,5,6L,null)));
        assertEquals(HttpStatus.FORBIDDEN,error.getStatusCode());
    }

    @Test void supplierCannotChangeAnythingExceptExpectedDate(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Supplier");
        var old=Map.<String,Object>of("status","Ordered","notes","original");
        var values=new LinkedHashMap<String,Object>();values.put("notes","changed");
        var error=assertThrows(ResponseStatusException.class,()->service.specialPermissions("update","purchase_orders",values,old,new Me(3,8,null,9L)));
        assertEquals(HttpStatus.FORBIDDEN,error.getStatusCode());
    }

    @Test void auditorCannotWriteAuditRecords(){
        var error=assertThrows(ResponseStatusException.class,()->service.save("delete","audit_log","1",Map.of(),new Me(2,7,4L,null)));
        assertEquals(HttpStatus.FORBIDDEN,error.getStatusCode());
        verifyNoInteractions(jdbc);
    }

    @Test void auditorCannotWriteEvenIfMatrixGrantsPermission(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Auditor");
        var error=assertThrows(ResponseStatusException.class,()->service.perm(new Me(2,7,4L,null),"items","update"));
        assertEquals(HttpStatus.FORBIDDEN,error.getStatusCode());
        verify(jdbc,never()).queryForList(contains("can_update"),any(Object[].class));
    }

    @Test void supplierPurchaseOrdersRemainOwnOnlyIfMatrixFlagIsCleared(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Supplier");
        when(jdbc.queryForList(contains("SELECT own_only"),any(Object[].class))).thenReturn(List.of(Map.of("own_only",false)));
        assertTrue(service.perm(new Me(2,8,null,91L),"purchase_orders","read"));
    }

    @Test void supplierListQueryIsLimitedToItsOwnOrders(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Supplier");
        when(jdbc.queryForList(contains("SELECT own_only"),any(Object[].class))).thenReturn(List.of(Map.of("own_only",true)));
        when(jdbc.queryForObject(contains("COUNT(*) FROM purchase_orders"),eq(Long.class),any(Object[].class))).thenReturn(0L);
        when(jdbc.queryForList(contains("information_schema.columns"),eq(String.class),any(Object[].class)))
                .thenReturn(List.of("po_id","supplier_id","employee_id","order_date","status"));
        when(jdbc.queryForList(contains("SELECT * FROM purchase_orders WHERE supplier_id=?"),any(Object[].class))).thenReturn(List.of());
        service.listPage("purchase_orders",new Me(2,8,null,91L),0,25,"",null,null,null,null,null,"asc");
        verify(jdbc).queryForList(contains("SELECT * FROM purchase_orders WHERE supplier_id=?"),any(Object[].class));
    }

    @Test void adjustmentThatBreaksCapacityIsRejectedBeforeWritingMovement(){
        when(jdbc.queryForMap(contains("SELECT stock_qty,capacity"),any(Object[].class)))
                .thenReturn(Map.of("stock_qty",9L,"capacity",10L));
        var error=assertThrows(IllegalArgumentException.class,()->service.adjustStock(5,2,"ADJUSTMENT","cycle count",new Me(2,1,1L,null),false));
        assertTrue(error.getMessage().contains("capacity"));
        verify(jdbc,never()).update(contains("INSERT INTO stock_movements"),any(Object[].class));
    }

    @Test void deletingRecordWritesAuditEntry(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Admin");
        when(jdbc.queryForList(contains("SELECT own_only"),any(Object[].class))).thenReturn(List.of(Map.of("own_only",false)));
        when(jdbc.queryForList(contains("SELECT * FROM categories WHERE category_id=?"),any(Object[].class)))
                .thenReturn(List.of(Map.of("category_id",41L,"name","Tools","description","Hand tools")));
        service.save("delete","categories","41",Map.of(),new Me(2,1,1L,null));
        verify(audit).write(2L,"DELETE","categories","41","Deleted record");
    }

    @Test void searchAndPaginationUseBoundSearchParameters(){
        when(jdbc.queryForObject(contains("SELECT name FROM roles"),eq(String.class),any(Object[].class))).thenReturn("Admin");
        when(jdbc.queryForList(contains("SELECT own_only"),any(Object[].class))).thenReturn(List.of(Map.of("own_only",false)));
        when(jdbc.queryForObject(contains("COUNT(*) FROM items"),eq(Long.class),any(Object[].class))).thenReturn(1L);
        when(jdbc.queryForList(contains("information_schema.columns"),eq(String.class),any(Object[].class)))
                .thenReturn(List.of("item_id","sku","name","barcode","stock_qty","reorder_level"));
        when(jdbc.queryForList(contains("SELECT * FROM items WHERE is_active=TRUE"),any(Object[].class))).thenReturn(List.of());
        var page=service.listPage("items",new Me(2,1,1L,null),0,10,"bolt",null,null,null,null,null,"asc");
        assertEquals(1L,page.get("total"));
        verify(jdbc).queryForList(contains("ILIKE ?"),any(Object[].class));
    }
}
