# Warehouse Purchasing Management website

Responsive React 18 website for the existing Spring Boot + PostgreSQL API. The
website uses the API as its only backend and keeps business rules on the server.

## Run locally

Install Node.js 18 or later. In a terminal at this folder:

```powershell
npm install
Copy-Item .env.example .env.local
npm run dev
```

In development the client uses Vite's `/api` proxy, which forwards to
`http://localhost:8083`, the port published by this repository's Docker Compose
setup. If you start Spring Boot with Gradle instead, set
`VITE_PROXY_API_TARGET=http://localhost:8082`. Override this variable for
another API host or port. Set `VITE_API_URL` to an API origin to bypass the
proxy; when unset in production, the client defaults to `http://localhost:8080`.
For production, set `VITE_API_URL` to the API origin, such as
`https://api.example.com`, and configure the API's CORS allow-list for the
website origin.

## Build and tests

```powershell
npm run build
npm test
```

Vite writes production files to `dist/`.

## Dashboard

The private Dashboard loads summary KPIs, alerts, spending and stock charts,
inventory exceptions, recent purchasing activity, and supplier performance from
the read-only `/api/dashboard/*` endpoints. Each widget loads independently and
uses a 30-second cache. Date, supplier, and category filters are stored in the
URL; the refresh control can update all widgets every 60 seconds. The page also
provides responsive chart/table panels, role-filtered quick actions, a density
setting, and print layout. Widget visibility follows the `/api/meta` read
permissions returned by the API.

The chart panels show monthly spend and order volume, purchase order status,
supplier spend, category spend, and stock compared with category capacity.
Inventory panels highlight low-stock and near-capacity items, while the activity
panels list recent orders and receipts. Values and visibility depend on the
authenticated role and current filters.

## Demo logins

These credentials work when those accounts have been provisioned by the API:

| Username | Password |
| --- | --- |
| `admin` | `admin123` |
| `manager1` | `manager123` |
| `buyer1` | `buyer123` |
| `clerk1` | `clerk123` |
| `viewer1` | `viewer123` |

The API seeder currently provisions `admin`, `purchasing_manager`, `buyer`,
`warehouse_clerk`, `viewer`, and other accounts using each username plus `123`.
The `manager1`, `buyer1`, and `clerk1` aliases above are not created by the
current seeder; the website does not add or change accounts.

## Source layout

```text
src/
  api/          Typed fetch client, JWT header, entities, and lookups
  app/          Route tree
  auth/         Session context, permissions, and protected routes
  components/   Shared shell, metadata forms, tables, dialogs, and toasts
  pages/        Public pages, dashboard, entity views, PO detail, and admin
  test/         Vitest and React Testing Library checks
  types/        API metadata and row types
```
