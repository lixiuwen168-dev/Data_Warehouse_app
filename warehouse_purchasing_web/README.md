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

Vite proxies `/api` to `http://localhost:8082`, the port used by this repository's
local Spring Boot configuration. Override `VITE_PROXY_API_TARGET` if your API
uses another host or port. `VITE_API_URL` defaults in the client to
`http://localhost:8080`; setting it to `/api` uses the Vite development proxy.
For production, set `VITE_API_URL` to the API origin, such as
`https://api.example.com`, and configure the API's CORS allow-list for the
website origin.

## Build and tests

```powershell
npm run build
npm test
```

Vite writes production files to `dist/`.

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
