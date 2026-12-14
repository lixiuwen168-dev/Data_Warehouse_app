# Warehouse Purchasing API

Spring Boot REST API for the Flutter warehouse purchasing client.

## Source layout

```text
src/
  main/
    java/com/warehousepurchasing/api/
      WarehouseApplication.java
      config/       Demo data bootstrap
      controller/   REST endpoints and error handling
      domain/       Entity and field metadata
      security/     JWT authentication and HTTP security
      service/      CRUD, authorization, and purchasing rules
    resources/
      application.properties
      schema.sql
  test/java/com/warehousepurchasing/api/
    WarehouseApplicationTests.java
```

## Start locally

Install and start PostgreSQL. Create the database once if it does not exist:

```powershell
psql -U postgres -c "CREATE DATABASE warehouse;"
```

Then run these commands from this directory:

```powershell
$env:DB_URL = 'jdbc:postgresql://localhost:5433/warehouse'
$env:DB_USERNAME = 'postgres'
$env:DB_PASSWORD = 'your-postgres-password'
.\gradlew.bat bootRun
```

The application initializes and upgrades tables from `src/main/resources/schema.sql`. A new database is populated with demonstration categories, suppliers, employees, nine roles, permissions, and demo users. Each user's password is the username plus `123` (for example, `warehouse_manager` / `warehouse_manager123`).

If the database already contains users with plain-text `password_hash` values, startup converts them to BCrypt so the same passwords work with the login API. New accounts remain Pending until an Admin assigns a role.

When started locally with Gradle, the API listens on port 8082 by default. Docker Compose publishes the API on port 8083 by default while it listens on 8081 inside the container. Use `http://10.0.2.2:8083` from the Android emulator for Docker Compose, or `http://10.0.2.2:8082` for a local Gradle run. Use your computer's LAN address from a physical phone.
