# TicketFlow React web client

Server-only React/TypeScript client for the same Laravel API as Flutter Server Mode. There is no browser SQLite/standalone mode or public registration flow. Current documentation/source baseline: **13 December 2026**.

## Installation and development

Use Node satisfying the locked Vite 7.3.7 requirement **^20.19.0 or >=22.12.0**, and the repository npm lockfile. The lock resolves React 19.3.1 and TypeScript 5.9.3. From project root:

```powershell
if (-not (Test-Path -LiteralPath web/.env)) {
    Copy-Item -LiteralPath web/.env.example -Destination web/.env
}
npm --prefix web ci
npm --prefix web run dev
```

Laravel must be available. Open `http://127.0.0.1:5173`; sign in with an administrator-provisioned server account. Default environment contract:

```dotenv
VITE_API_BASE_URL=/api/v1
API_PROXY_TARGET=http://127.0.0.1:8000
```

Vite binds loopback, uses strict port 5173 and proxies `/api` during development. Browser-visible variables must contain **no secrets**. React keeps its bearer token in memory; reloading can require signing in again. Reverb configuration comes from the authorized API, with private subscription authentication.

## Source and current UI

`src/App.tsx`, `Sidebar.tsx` and `SectionNavigation.tsx` own the shell/navigation. `src/pages/` contains screens; `api.ts`/`auth.tsx` own requests/session; `realtime.ts` owns private live invalidation. Shared `ui.tsx`, `AdminComponents.tsx`, `ConfigurationFields.tsx`, `format.ts` and `styles.css` provide consistent presentation. `helpTopics.ts` supplies searchable role-based in-app tutorials.

Administration and Integrations each use one sidebar entry with internal tabs, preserving existing routes and permission checks. Help/account are pinned; collapsed navigation is a functional icon rail. Shared flex/grid sizing constrains root overflow; wide tables and Kanban scroll internally. Ticket filters use an Apply/Reset/Cancel modal; pagination floats at board bottom-center. Configurable workflow cards/setup/history and separate AI Configuration use actual supported endpoints. Priority chips share solid semantic colors, with neutral ticket cards.

## Production

```powershell
npm --prefix web run build
```

Publish `web/dist` using a reviewed HTTPS web server with SPA fallback and `/api` reverse proxy. Vite's development proxy does not ship with built assets; preview is not production hosting and has no development API proxy. Configure WSS routing separately. Never expose the backend root, private files or integration services.

See [full installation](../docs/INSTALLATION.md#4-react-web-client), [roles and modes](../docs/FEATURES.md), [user guide](../docs/USER_GUIDE.md), [deployment boundaries](../docs/INSTALLATION.md#11-lan-and-production-deployment) and [verification](../docs/VERIFICATION.md). Latest responsive/navigation/admin/layout changes have not received a new browser/build/check pass during this documentation task.
