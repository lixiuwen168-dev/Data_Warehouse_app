package com.warehousepurchasing.api.security;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.util.Date;

@Component
public class Jwt {
    private final SecretKey key;

    public Jwt(@Value("${app.jwt.secret}") String secret) {
        key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
    }

    public String make(long userId, long roleId, Long employeeId, Long supplierId) {
        return Jwts.builder().subject(String.valueOf(userId)).claim("rid", roleId)
                .claim("emp", employeeId).claim("sid", supplierId)
                .expiration(new Date(System.currentTimeMillis() + 8 * 3600_000L))
                .signWith(key).compact();
    }

    public Me parse(String token) {
        Claims claims = Jwts.parser().verifyWith(key).build()
                .parseSignedClaims(token).getPayload();
        Number employeeId = claims.get("emp", Number.class);
        Number supplierId = claims.get("sid", Number.class);
        return new Me(Long.parseLong(claims.getSubject()),
                claims.get("rid", Number.class).longValue(),
                employeeId == null ? null : employeeId.longValue(),
                supplierId == null ? null : supplierId.longValue());
    }
}
