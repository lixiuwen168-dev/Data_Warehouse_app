# Warehouse Purchasing

Warehouse Purchasing is a Flutter client backed by a Spring Boot REST API and a PostgreSQL database.

## Project layout

```text
assets/
  icons/                       Shared Flutter assets
lib/
  app/                         App root and application-wide setup
  core/                        API access, preferences, theme, shared UI
  features/
    account/                   User profile
    admin/                     Accounts, permissions, audit, import, settings
    auth/                      Login and registration
    entities/                  Metadata driven lists and forms
    home/                      Role based dashboard and home widgets
    inventory/                 Stock tools
    reports/                   Purchasing and inventory reports
  main.dart                    Flutter entry point
test/                          Flutter widget tests
warehouse_purchasing_api/      Spring Boot API project
  src/main/java/.../api/
    config/                    Demo database bootstrap
    controller/                REST endpoints and error handling
    domain/                    Entity and field metadata
    security/                  JWT, identity, HTTP security, and CORS
    service/                   CRUD, permissions, and purchasing rules
  src/main/resources/          Runtime configuration and PostgreSQL schema
  src/test/java/               API and workflow tests
  Dockerfile                   Container build
  docker-compose.yml           Local API and database services
warehouse_purchasing_web/      React + Vite web client
  src/app/                     Application and session handling
  src/features/                Authentication and dashboard screens
  src/lib/                     Shared API helper
  .env.example                 Web client API base URL
android/, ios/, linux/,
macos/, web/, windows/          Flutter platform runners
```

The repository has two application roots: the Flutter client at the repository
root and the Spring Boot API in `warehouse_purchasing_api/`. Keep screens and
workflows in their relevant `lib/features/` area. Put cross-feature Flutter
services and shared presentation components in `lib/core/`. Keep API routes,
domain metadata, security, and business rules in their corresponding API layers.
The separate React client is in `warehouse_purchasing_web/` and uses Vite.
Generated Flutter and Gradle output is ignored and should not be used as source.

## Run the API

Install and start PostgreSQL. Create the database once if it does not exist, then start the API:

```powershell
psql -U postgres -c "CREATE DATABASE warehouse;"
cd warehouse_purchasing_api
$env:DB_URL = 'jdbc:postgresql://localhost:5433/warehouse'
$env:DB_USERNAME = 'postgres'
$env:DB_PASSWORD = 'your-postgres-password'
.\gradlew.bat bootRun
```

The API creates and upgrades the schema on startup. On a new database it adds sample categories, suppliers, employees, nine roles, permissions, and these demo accounts (each password is its username plus `123`):

| Username | Password | Role |
| --- | --- | --- |
| `admin` | `admin123` | Admin |
| `purchasing_manager` | `purchasing_manager123` | Purchasing Manager |
| `approver` | `approver123` | Approver |
| `buyer` | `buyer123` | Buyer |
| `warehouse_manager` | `warehouse_manager123` | Warehouse Manager |
| `warehouse_clerk` | `warehouse_clerk123` | Warehouse Clerk |
| `auditor` | `auditor123` | Auditor |
| `supplier` | `supplier123` | Supplier |
| `viewer` | `viewer123` | Viewer |

The configured JWT secret is for local development. Set `JWT_SECRET` to a private value of at least 32 bytes before deploying.

Legacy plain-text values in `users.password_hash` are converted to BCrypt at startup. Existing passwords stay the same for login. Pending registrations need an Admin to assign a role before login. Use the Admin menu for account approvals, permissions, audit, settings, and CSV import; inventory roles can open Stock tools.

## Run the Flutter client

From the project root, run:

```powershell
flutter pub get
flutter run --dart-define=API=http://10.0.2.2:8083
```

Port 8083 connects to the API started by Docker Compose. For a locally started API (`.\gradlew.bat bootRun`), use `flutter run --dart-define=API=http://10.0.2.2:8082` instead. `10.0.2.2` reaches the host computer from the Android emulator. Use your computer's LAN IP address for a physical phone, or set `API` to the API host for another platform.

## Version 2 features

The API applies the idempotent schema upgrades in `warehouse_purchasing_api/src/main/resources/schema.sql` at startup. It includes pending account approval, 15-minute lockout after five failed logins, role permissions, purchase approval and receiving workflows, a stock movement ledger, adjustments and counts, reports, CSV import, and printable purchase orders.

Seeded accounts use each username plus `123` as the password when that username is new. Existing accounts keep their current password. The Admin can approve registrations, assign roles, and configure the purchase approval limit.
