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
      seed.sql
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
$env:DB_URL = 'jdbc:postgresql://localhost:5432/warehouse'
$env:DB_USERNAME = 'postgres'
$env:DB_PASSWORD = 'your-postgres-password'
.\gradlew.bat bootRun
```

The application initializes tables from `src/main/resources/schema.sql`. A new database is populated with demonstration records, roles, permissions, and users from `seed.sql` and the demo seeder.

The API listens on port 8081 by default. For the Flutter client, point `API` at this server. Use `10.0.2.2` from an Android emulator and the computer's LAN address from a physical phone.
