package com.warehousepurchasing.api.service;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.annotation.Rollback;
import org.springframework.transaction.annotation.Transactional;

import static org.junit.jupiter.api.Assertions.assertEquals;

@SpringBootTest
class StockMovementsIntegrationTest {
    @Autowired JdbcTemplate jdbc;

    @Test @Transactional @Rollback
    void mixedMovementsKeepStockEqualToMovementSum(){
        String name="movement-test-"+java.util.UUID.randomUUID();
        jdbc.update("INSERT INTO categories(name) VALUES(?)",name);
        Long category=jdbc.queryForObject("SELECT category_id FROM categories WHERE name=?",Long.class,name);
        Long item=jdbc.queryForObject("INSERT INTO items(sku,name,category_id,unit,capacity,stock_qty,reorder_level) " +
                "VALUES(?,?,?,'ea',20,0,2) RETURNING item_id",Long.class,name,name,category);
        add(item,"COUNT",3,"opening");
        add(item,"RECEIPT",5,"receipt");
        add(item,"ADJUSTMENT",-1,"damaged");
        add(item,"RETURN",-2,"supplier return");
        add(item,"COUNT",1,"cycle count");
        Long stock=jdbc.queryForObject("SELECT stock_qty FROM items WHERE item_id=?",Long.class,item);
        Long movementSum=jdbc.queryForObject("SELECT COALESCE(SUM(qty_change),0) FROM stock_movements WHERE item_id=?",Long.class,item);
        Long lastAfter=jdbc.queryForObject("SELECT qty_after FROM stock_movements WHERE item_id=? ORDER BY movement_id DESC LIMIT 1",Long.class,item);
        assertEquals(6L,stock);
        assertEquals(stock,movementSum);
        assertEquals(stock,lastAfter);
    }

    private void add(long item,String type,long delta,String reason){
        jdbc.update("INSERT INTO stock_movements(item_id,type,qty_change,reason) VALUES(?,?,?,?)",item,type,delta,reason);
    }
}
