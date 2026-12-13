# TicketFlow installation guide

**Source review: 13 December 2026.** These are instructions for an operator; no installation, dependency change, build, test or service operation was performed while updating this guide. Commands assume **PowerShell 7** and project root **`D:\Projects\ticketing-system`**, unless a step changes directory. Replace illustrative addresses and placeholders with your deployment values privately.

Existing installation? Back up first and use [upgrade procedures](OPERATIONS.md#upgrade-procedure). Do not overwrite existing environment files, recreate accounts, rotate encryption keys or rerun first-install seeding blindly. Preserve XAMPP and unrelated services. The project launcher does not change global Windows PATH.

## Contents

1. [Requirements and software](#1-requirements-and-software)
2. [Standalone Flutter / SQLite quick start](#2-standalone-flutter-with-sqlite)
3. [Laravel, PHP, Composer and MySQL](#3-laravel-php-composer-and-mysql)
4. [React web client](#4-react-web-client)
5. [Flutter Windows and Android clients](#5-flutter-windows-and-android-clients)
6. [Reverb and scheduler](#6-reverb-and-scheduler)
7. [Dedicated n8n and workflows](#7-dedicated-n8n-and-workflows)
8. [Telegram setup and test](#8-telegram-setup-and-test)
9. [Ollama and AI](#9-ollama-and-ai)
10. [Complete-stack startup / shutdown](#10-complete-stack-startup-and-shutdown)
11. [LAN and production deployment](#11-lan-and-production-deployment)
12. [Troubleshooting, backup and upgrades](#12-troubleshooting-backup-and-upgrades)

## 1. Requirements and software

### Choose the components you actually need

| Component | Standalone Flutter | Shared tickets/web | Live updates | Workflow/AI |
|---|---|---|---|---|
| Flutter SDK + target toolchain | Build/run from source | Only for Flutter clients | Same | Same |
| PHP + Composer + MySQL | Not needed | Required server-side | Same | Same |
| Node/npm | Not needed | React dependency/build/dev tooling | Same | Not Laravel runtime |
| Reverb | Not needed | Optional REST-only operation | Required | Client invalidations; not the inference engine |
| Laravel scheduler | Not needed | Needed for scheduled SLA evaluation | Not the WebSocket server | Required scheduled dispatch/evaluation |
| Docker Desktop + Compose | Not needed | Not required for REST | Not required for Reverb | Required by supplied n8n deployment |
| Ollama/model | Not needed | Not required for tickets | Not required | Required for the supplied local AI path |
| Telegram bot | Not needed | Not required | Not required | Optional approved messaging only; AI does not need it |

### Repository versions and host preparation

- The Flutter manifest requires **Dart >=3.12.2 and <4.0.0**. The recorded workspace SDK is Flutter **3.44.8 / Dart 3.12.2** at `D:\Flutter\flutter`. Retain a compatible SDK; do not upgrade an existing SDK just to run these instructions.
- Windows Flutter builds require Visual Studio's **Desktop development with C++** workload, not only VS Code. Follow the [official Windows toolchain guide](https://docs.flutter.dev/platform-integration/windows/setup).
- Android source builds need Android SDK/device or emulator and JDK-compatible Gradle tooling. This project sets Java/Kotlin target **17** and takes SDK levels from Flutter; do not invent fixed minimum API numbers. See [Flutter Android release guidance](https://docs.flutter.dev/deployment/android).
- `backend/composer.json` requires **PHP ^8.3**. `composer.lock` currently resolves Laravel **13.40.0**, Reverb **1.12.0** and Sanctum **4.3.3**. Recorded local PHP is **8.5.12** at **`C:\php84\php.exe`** despite the directory name; Composer PHAR is expected at `C:\ProgramData\ComposerSetup\bin\composer.phar`.
- Use Composer 2 compatible with the lockfile. The recorded installation was Composer 2.8.9; current platform requirements must pass on the machine being installed.
- Install/use **MySQL 8.x**. The historically checked host had MySQL 8.0.42. Do not upgrade XAMPP or reset an existing database administrator to satisfy this guide.
- The locked Vite is **7.3.7**; its engine constraint is **Node ^20.19.0 or >=22.12.0**. Use a compatible maintained Node release. Lockfile React/TypeScript versions are 19.3.1/5.9.3. Use `npm ci`, not an unreviewed major upgrade. [Vite 7 requirements](https://v7.vite.dev/guide/).
- The supplied Compose file pins n8n **2.50.8** and matching external runners **2.50.8**, in Linux containers. Install Docker Desktop with its required virtualization/WSL setup and Compose v2; [official Compose guidance](https://docs.n8n.io/deploy/host-n8n/install-options/install-using-docker-compose.md) does not replace this project's file.
- For Ollama, memory depends on model, context and concurrency. Historical reference hardware was a 14-core/20-thread i5-13600KF, ~32 GiB RAM and RTX 3060 12 GiB VRAM; this is not a universal minimum or a fresh hardware check. The selected `qwen2.5:7b` quantized download was about 4.7 GB, with additional runtime/context memory required. Check [Ollama hardware support](https://docs.ollama.com/gpu) and [memory/context guidance](https://docs.ollama.com/faq). CPU execution can be substantially slower; lower concurrency/context before assuming a larger model is needed.

For a new Windows machine, install the software from its official installer or verified package source. Example optional package-manager commands (not needed on a prepared host):

```powershell
winget install --id Microsoft.PowerShell --exact
winget install --id Docker.DockerDesktop --exact
# Only if Ollama is absent and local AI is wanted:
winget install --id Ollama.Ollama --exact
```

Open PowerShell 7 after installation. Obtain PHP's compatible Windows build from the official PHP distribution and configure its matching extension DLLs; do not replace an already operational `C:\php84`. Install Composer if absent. On another machine, the hardcoded launcher paths must be deliberately adapted by its operator or replaced by equivalent verified commands; this guide does not edit that code.

### New-machine preparation

Skip components already installed. Put the supplied project files under `D:\Projects\ticketing-system`; the commands below assume that directory exists. Work in an ordinary PowerShell terminal, elevating only for a specific installer/service/firewall step that needs it.

1. **Flutter:** follow [manual SDK installation](https://docs.flutter.dev/install/manual), choosing a release meeting the Dart constraint above. Extract the SDK so `D:\Flutter\flutter\bin\flutter.bat` exists, then install the Windows C++ workload or Android SDK toolchain for the targets you need. Do not extract the SDK inside this project or overwrite an unrelated SDK.
2. **PHP:** use an appropriate Windows build from [official PHP downloads](https://www.php.net/downloads.php?os=windows), with the matching architecture/runtime prerequisites, and extract a fresh installation to `C:\php84` only if that path is not already operational. PHP/INI/extension setup is in §3.1. Existing installations must not be silently replaced.
3. **Composer:** use the [official download instructions](https://getcomposer.org/download/) and verify the current installer checksum there. Select this project's PHP executable if prompted. The launcher expects the PHAR at `C:\ProgramData\ComposerSetup\bin\composer.phar`; if your chosen installation location differs, have an operator deliberately adapt the launcher or invoke that verified PHAR with the same PHP/INI. No global PHP PATH change is needed.
4. **MySQL:** use the official [Windows installer](https://dev.mysql.com/downloads/installer/) for the applicable 8.0 series, or the product's official MSI/configurator for a later compatible 8.x installation. Install Server/client tools, retain the selected service name, bind locally and protect the administrator password. Workbench is optional. Do not reinstall, upgrade or reconfigure an existing XAMPP/MySQL system merely for this guide.
5. **Node/npm:** use a compatible maintained release from [Node downloads](https://nodejs.org/en/download). npm is required for the React client. A portable install may be invoked through its explicit directory; do not overwrite another project's Node installation.
6. **Docker/Ollama:** only for the optional integrations. Install Docker Desktop's prerequisites, select Linux containers and wait for its engine to be ready. Install Ollama only if absent; reuse the existing single model as described in §9.

For a terminal-only Flutter SDK selection, without editing global PATH:

```powershell
$env:PATH = 'D:\Flutter\flutter\bin;' + $env:PATH
flutter --version
node --version
npm --version
```

Run Node/npm checks only if installing React. This PATH change lasts for this PowerShell process and its children. PHP commands below always use the project launcher, independent of another installed PHP. Do not change machine-wide PATH to replace XAMPP.

## 2. Standalone Flutter with SQLite

### Quick start from source

```powershell
Set-Location D:\Projects\ticketing-system\flutter
flutter doctor -v
flutter devices
flutter pub get
flutter run -d windows
```

Expected: the ordinary TicketFlow application opens, not an integration-test harness. Choose **Local Mode**. An empty local workspace offers interactive first-administrator setup; existing workspaces show sign-in. No default username/password exists. Create local users through Administration where authorized.

Only dependency acquisition/source compilation requires the SDK/network; the installed standalone app does not need Laravel, MySQL, Node, Docker, n8n or Ollama at runtime.

### Storage and safe installation

Windows root is `%LOCALAPPDATA%\ticketing_system`. The initial database is under `database\ticketflow.db`; attachments, logs and settings are private subdirectories. After restore, an active `workspaces\<generation>` path can be selected through `settings\workspace.json`. Do not assume the original database file is still active. Android uses private application-support storage, not a shared folder.

To produce a distributable Windows build later:

```powershell
Set-Location D:\Projects\ticketing-system\flutter
flutter build windows --release
```

Expected output: `build\windows\x64\runner\Release\ticketing_system.exe` and its adjacent DLL/data assets. Distribute the **entire Release directory**, not the EXE alone. The project does not supply a signed MSI/automatic updater. Existing user data is separate from the installed binary; back it up before upgrades. The source Windows ICO contains nine resolutions; a running old executable does not acquire a new icon through documentation changes or hot reload.

## 3. Laravel, PHP, Composer and MySQL

### 3.1 PHP and Composer

From project root:

```powershell
Set-Location D:\Projects\ticketing-system
.\scripts\php.ps1 php -v
.\scripts\php.ps1 php --ini
.\scripts\php.ps1 php -m
.\scripts\php.ps1 composer --version
```

Expected on the recorded setup: PHP 8.5.12 from `C:\php84`, its `php.ini`, and the additional project `backend/php-conf.d` scan directory. The launcher restores PATH/PHPRC settings after the command; **do not dot-source it**. `scripts/php84.ps1` is a compatibility alias, not proof that the runtime is PHP 8.4.

If `php.ini` is missing on a new installation, copy `php.ini-development` to `php.ini` in the PHP directory. Set `extension_dir` to that installation's `ext` folder and enable matching extensions including `mbstring`, `openssl`, `pdo_mysql`, `curl`, `fileinfo`, `zip`. Laravel/Composer also need the applicable built-in/extensions such as Ctype, DOM/XML, Filter, Hash, PCRE, PDO, Session, Tokenizer, JSON, Iconv and Phar. Confirm the MySQL PDO driver. Do not copy DLLs from another PHP architecture/build or suppress platform checks.

A new `C:\php84\php.ini` can contain the following extension entries; edit/uncomment each setting once rather than adding duplicate extension directives:

```ini
extension_dir="C:\php84\ext"
extension=mbstring
extension=openssl
extension=pdo_mysql
extension=curl
extension=fileinfo
extension=zip
```

From project root, copy a missing INI only, then edit privately and rerun the PHP/module checks above:

```powershell
if (-not (Test-Path -LiteralPath C:\php84\php.ini)) {
    Copy-Item -LiteralPath C:\php84\php.ini-development -Destination C:\php84\php.ini
}
notepad C:\php84\php.ini
```

Expected: no startup warning and the required modules appear in `php -m`. `openssl` enables secure HTTPS/TLS; do not disable TLS/certificate verification if trust fails. Correct the trusted CA configuration for the installed PHP instead. Locked Composer platform verification below is the final dependency check, not an extension list guessed from another version.
The project INI supplies upload limits (10 MiB individual PHP upload limit, 64 MiB POST, five uploaded files) and 256 MiB PHP memory. Application attachment validation remains authoritative and may be stricter.

### 3.2 Create the dedicated database and account

Skip creation if `ticketflow` / its application account already exist. Use the existing administrator securely; never guess/reset passwords or change unrelated databases. Run a MySQL client with its real installed path, for example:

```powershell
mysql --host=127.0.0.1 --port=3306 --user=root --password
```

`--password` without a value prompts privately. If `mysql` is not on PATH, invoke the known installation's `bin\mysql.exe` directly; do not change global PATH. The following is a **template for a fresh database**. Replace the password placeholder privately before use; do not use it literally or save actual credentials in source/terminal transcripts.

```sql
CREATE DATABASE ticketflow CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'ticketflow_user'@'127.0.0.1' IDENTIFIED BY '<GENERATED_STRONG_APPLICATION_PASSWORD>';
GRANT ALL PRIVILEGES ON ticketflow.* TO 'ticketflow_user'@'127.0.0.1';
SHOW GRANTS FOR 'ticketflow_user'@'127.0.0.1';
EXIT;
```

Grant scope is **ticketflow only**; never grant global privileges or store root credentials in Laravel. Use the host matching the actual connection; this template pairs `127.0.0.1` with that account host. For production, separate reviewed migration/DDL and runtime privileges. If an account/database already exists, inspect and reuse the approved credentials instead of overwriting them.

### 3.3 Environment and dependencies

Create files only when absent:

```powershell
if (-not (Test-Path -LiteralPath backend/.env)) {
    Copy-Item -LiteralPath backend/.env.example -Destination backend/.env
}
notepad backend/.env
```

Set these entries privately; remove duplicate keys in the copied template so the selected value is unambiguous:

```dotenv
APP_NAME=TicketFlow
APP_ENV=local
APP_DEBUG=false
APP_URL=http://127.0.0.1:8000
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=ticketflow
DB_USERNAME=ticketflow_user
DB_PASSWORD=<application password, not root>
CACHE_STORE=file
QUEUE_CONNECTION=sync
BCRYPT_ROUNDS=12
```

Use dotenv quoting for values containing special characters. Keep `backend/.env` private; its ignore pattern is in the repository. Ignore patterns do not protect a manually copied/printed file. Never print full environment/Compose interpolation to demonstrate setup.

```powershell
Push-Location backend
..\scripts\php.ps1 composer install
..\scripts\php.ps1 composer check-platform-reqs --lock
Pop-Location
# Fresh installation only, if APP_KEY is empty:
.\scripts\php.ps1 php backend/artisan key:generate
.\scripts\php.ps1 php backend/artisan config:clear
```

Expected: dependencies match `composer.lock`; platform requirements pass without `--ignore-platform-reqs`. Do not use the skeleton `composer setup` as this project's beginner install shortcut: it bundles extra install/build/migration behavior. Never regenerate an existing APP_KEY during routine restart or upgrade.

### 3.4 Migrations, seeding and administrator

On a **new empty application database**:

```powershell
.\scripts\php.ps1 php backend/artisan migrate
.\scripts\php.ps1 php backend/artisan db:seed
.\scripts\php.ps1 php backend/artisan migrate:status
.\scripts\php.ps1 php backend/artisan ticketflow:bootstrap-admin
```

Expected: migrations are recorded as run; roles, grants and starter compatible categories exist; bootstrap asks for full name, username and a hidden password/confirmation. Use an interactive terminal that hides password input; stop if input is visibly echoed. The CLI accepts 12–72-byte matching passwords and a valid username. Bootstrap refuses when **any user exists**, not merely when an administrator exists. It does not create a second account for password recovery.

Do not use `migrate:fresh`, delete tables or rerun seeding on a populated deployment without review. The seeder inserts default role-permission grants and is not a harmless reset button for a deliberately restricted deployment.

Existing administrator recovery uses the existing secure command:

```powershell
# Replace adminuser with the existing administrator username:
.\scripts\php.ps1 php backend/artisan ticketflow:reset-admin-password adminuser --check
.\scripts\php.ps1 php backend/artisan ticketflow:reset-admin-password adminuser
```

Run in an interactive terminal; passwords are entered/confirmed privately, never arguments. Account/role/data are preserved and authentication tokens are revoked. The command cannot recover an account that does not exist or is not an administrator. Use trusted DBA/backup recovery for other account-integrity problems.

### 3.5 Start REST and verify connectivity

```powershell
.\scripts\php.ps1 php backend/artisan serve --host=127.0.0.1 --port=8000
```

In another terminal:

```powershell
Invoke-RestMethod http://127.0.0.1:8000/api/v1/health
```

Expected fields include `application: ticketflow` and `api_version: 1`. This proves an API response, not authenticated MySQL operations or full integrations. Sign in through a client to exercise actual account/database access. The server serves private attachments through authorized endpoints; do not publish `storage/app/private`.

For database-enforced append-only history, review/install the scoped audit triggers in [Operations](OPERATIONS.md#server-backup-and-history-guards); migrations alone do not guarantee those guards.

## 4. React web client

```powershell
Set-Location D:\Projects\ticketing-system
if (-not (Test-Path -LiteralPath web/.env)) {
    Copy-Item -LiteralPath web/.env.example -Destination web/.env
}
npm --prefix web ci
npm --prefix web run dev
```

Expected: Vite uses **5173**, with strict-port behavior. Open `http://127.0.0.1:5173` and sign in with a Laravel account. The current environment contract is:

```dotenv
VITE_API_BASE_URL=/api/v1
API_PROXY_TARGET=http://127.0.0.1:8000
```

The development proxy forwards `/api` to Laravel. React does not need the MySQL password, integration secrets, bot token or provider API key. Do not put secrets in `VITE_*`; those values are browser-visible. Restart Vite after changing its environment.

Production assets can later be produced with:

```powershell
npm --prefix web run build
```

Serve `web/dist` through a real web server, configure SPA history fallback, and proxy `/api` to Laravel. Vite's development proxy is not included in static production assets; `npm run preview` is not a production deployment/proxy. Prefer a same-origin HTTPS deployment. Cross-origin deployment needs deliberate CORS/trusted-origin review; do not invent a checked-in `backend/config/cors.php` because this source does not contain one.

## 5. Flutter Windows and Android clients

### Windows Server Mode

Use the standalone run/build commands above, then select **Server Mode** in connection settings/login mode controls. On the server computer enter:

```text
http://127.0.0.1:8000
```

For another computer use the deployment's valid HTTPS origin, for example `https://support.example.org`. The Flutter validator rejects credentials, query strings, fragments and non-root paths in the server address: **do not append `/api/v1`**. Non-loopback HTTP, including a plain LAN IP or Android emulator `10.0.2.2`, is rejected by current client code.

Server tokens are stored per origin through platform secure storage. Changing workspace mode does not synchronize SQLite/server data. Sign in with server accounts; local accounts are separate.

### Android development and device installation

```powershell
Set-Location D:\Projects\ticketing-system\flutter
flutter doctor -v
flutter doctor --android-licenses
flutter devices
flutter pub get
flutter run -d <device-id>
# To create an installable APK later:
flutter build apk --release
adb install -r .\build\app\outputs\flutter-apk\app-release.apk
```

Replace `<device-id>` with a device reported by Flutter; enable USB debugging and authorize the computer. Accept licenses only after reviewing them. If `adb` is not on PATH, invoke the Android SDK's `platform-tools\adb.exe` explicitly.

Use a reachable HTTPS server origin for a phone. Its `127.0.0.1` is the phone, not the Windows server. An optional USB development transport is `adb reverse tcp:8000 tcp:8000` plus `adb reverse tcp:8080 tcp:8080`; it does not create TLS, override Android cleartext policy or prove that this build permits HTTP. Do not disable TLS verification or loosen the release manifest just to connect. Prefer proper HTTPS for device/server use.

**Release limitation:** `flutter/android/app/build.gradle.kts` currently uses debug signing for the release build type. The APK command therefore does not produce a production-signed release. Configure a private release/upload keystore and reviewed Gradle signing before real distribution; protect signing material and follow the [official signing guide](https://docs.flutter.dev/deployment/android). Android native startup, release distribution and all platform picker behavior remain unverified in the current evidence. The Windows multi-resolution icon does not establish Android launcher-icon parity.

## 6. Reverb and scheduler

### Reverb configuration

Reverb listens on **8080** for local development. Ensure `REVERB_APP_ID`, a non-empty public app key and a strong secret are set privately in `backend/.env`. Example non-secret endpoint settings:

```dotenv
BROADCAST_CONNECTION=reverb
REALTIME_ENABLED=true
REVERB_APP_ID=ticketflow
REVERB_HOST=127.0.0.1
REVERB_PORT=8080
REVERB_SCHEME=http
REVERB_SERVER_HOST=127.0.0.1
REVERB_SERVER_PORT=8080
REVERB_ALLOWED_ORIGINS=127.0.0.1,localhost
REVERB_SCALING_ENABLED=false
```

`REVERB_APP_KEY` is client-visible configuration, not the secret; generate it rather than copying another deployment. `REVERB_APP_SECRET` stays server-side. The local helper preserves existing key lines, **including empty ones copied from `.env.example`**. Fill empty key/secret values first. A private, no-output generation example for new/blank entries:

```powershell
$envFile = (Resolve-Path backend/.env).Path
$envText = [IO.File]::ReadAllText($envFile).Replace("`r`n", "`n")
foreach ($setting in @('REVERB_APP_KEY', 'REVERB_APP_SECRET')) {
    $empty = '(?m)^' + $setting + '=[ \t]*$'
    $present = '(?m)^' + $setting + '=\S[^\r\n]*$'
    if ($envText -match $present) { continue }
    $generated = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
    if ($envText -match $empty) { $envText = [regex]::Replace($envText, $empty, ($setting + '=' + $generated)) }
    else { $envText += "`n$setting=$generated`n" }
}
[IO.File]::WriteAllText($envFile, $envText, [Text.UTF8Encoding]::new($false))
Remove-Variable envText,generated -ErrorAction SilentlyContinue
# Local-development endpoints only; do not apply this helper to a production endpoint configuration:
.\scripts\configure-reverb-local.ps1
.\scripts\php.ps1 php backend/artisan config:clear
.\scripts\php.ps1 php backend/artisan reverb:start --host=127.0.0.1 --port=8080
```

Clients obtain authorized live configuration and use private-channel authentication. A successful REST health response does not verify the WebSocket connection, handshake, private subscription or cross-client invalidation. For remote use configure reachable WSS/HTTPS host/port, origins and reverse proxy; loopback advertised to a remote client points at that remote device.

### Scheduler

```powershell
.\scripts\php.ps1 php backend/artisan schedule:work
```

Keep one intended scheduler process running. Source schedules SLA evaluation every minute, bounded automation delivery every minute and AI delivery every ten seconds. Workflow 04 additionally has an activated n8n five-minute schedule polling its configured daily time; scheduler startup alone does not activate it.

The supplied path uses durable application tables and scheduled commands with `QUEUE_CONNECTION=sync`; a separate Laravel queue worker/Redis is not a prerequisite for this path. In production supervise the scheduler/Reverb with platform service tooling; account for sub-minute AI dispatch when choosing a scheduling arrangement.

## 7. Dedicated n8n and workflows

### 7.1 First-time private configuration

Use only this project's Compose file. It creates `ticketflow-automation` n8n/runners and a persistent named volume; it does **not** need or manage the shared instance on 5678 or its PostgreSQL container.

```powershell
Set-Location D:\Projects\ticketing-system
# Only for a genuinely new setup with no existing automation/.env or backend signing secret:
.\automation\setup.ps1
```

Expected: a confirmation with no secret values. The script creates `automation/.env`, matching Laravel signing settings, an n8n encryption key and runner authentication token. It refuses existing automation environment/signing material. This is intentional: do not delete existing files to make it run again. For an existing installation, privately retain and reconcile its approved keys instead.

Review the environment contract in [Configuration](CONFIGURATION.md). At minimum:

| Laravel private setting | Dedicated n8n private setting |
|---|---|
| `AUTOMATION_KEY_ID` | matching `TICKETFLOW_KEY_ID` |
| `AUTOMATION_SIGNING_SECRET` | same `TICKETFLOW_SECRET` |
| optional previous ID/secret | corresponding previous ID/secret |
| `AUTOMATION_N8N_URL=http://127.0.0.1:5689` | editor/production webhooks exposed locally on 5689 |
| `AI_N8N_URL=http://127.0.0.1:5689` | same dedicated instance for AI |
| API listener reachable from Docker | `TICKETFLOW_API` with that reachable **origin**, without `/api/v1` |

Never change an existing `N8N_ENCRYPTION_KEY` independently of its stored data; encrypted credentials depend on it. Retain matching `N8N_RUNNERS_AUTH_TOKEN` for n8n and runner. The supplied trusted Code nodes need their environment and crypto allowlists; retain `task-runners.json`, matching runner image and current Compose environment instead of copying generic Docker examples.

### 7.2 Start and verify endpoint reachability

```powershell
docker compose --project-directory automation up -d
docker compose --project-directory automation ps
Invoke-RestMethod http://127.0.0.1:5689/healthz
```

Expected: dedicated n8n/runners running and a healthy endpoint response. Open `http://127.0.0.1:5689` to create/sign in to the **dedicated** n8n owner account. No human n8n password is bundled. Do not edit workflows/credentials in shared n8n on 5678.

Docker's `host.docker.internal` is the route to Windows; container `localhost` is not the Windows host. The template defaults to **`http://host.docker.internal:8001`**, while recorded successful local verification used **8000**. Pick the address/port your actual Docker deployment can reach; do not assume the two configurations are interchangeable.

After privately setting `TICKETFLOW_API`, recreate only this project's services to apply changed environment configuration:

```powershell
docker compose --project-directory automation up -d
# Run the check from the configured container, without printing environment secrets:
docker compose --project-directory automation exec n8n node -e "fetch(process.env.TICKETFLOW_API+'/api/v1/health').then(r=>{if(!r.ok)throw Error('HTTP '+r.status);return r.json()}).then(x=>console.log(x.application,x.api_version)).catch(()=>{console.error('API health failed');process.exitCode=1})"
```

Expected: `ticketflow 1`. If the existing loopback listener is reachable through Docker Desktop, retain it. If not, discover a verified private Docker/WSL adapter and configure a restricted second listener/proxy, for example:

```powershell
Get-NetIPAddress -AddressFamily IPv4 | Where-Object InterfaceAlias -Match 'Docker|WSL|vEthernet' | Select-Object InterfaceAlias,IPAddress,PrefixLength
# Replace with the verified private adapter address, not 0.0.0.0:
$ticketflowBridgeAddress = Read-Host 'Verified Docker-reachable private Windows adapter IPv4'
.\scripts\php.ps1 php backend/artisan serve --host=$ticketflowBridgeAddress --port=8001
```

Set `TICKETFLOW_API=http://<that-address>:8001` privately and restrict any firewall rule to that local address/port, private profile and verified Docker source range. Do not open the listener to the public network. If no safe route exists, integration remains blocked until the operator resolves networking.

### 7.3 Import and activate intended workflows

1. Import `automation/workflows/05-automation-error-handler.json` first using n8n **Import from File**.
2. Import 01–04 for intended external workflows, 06–10 for local AI, and 11 only if the confirmed Telegram test is wanted. The directory is mounted read-only at `/imports` in the dedicated container.
3. An optional bulk **import only** command is below. It does not authorize bulk activation; review how the installed CLI handles existing IDs before re-importing a used instance.

   ```powershell
   docker compose --project-directory automation exec n8n n8n import:workflow --separate --input=/imports
   ```

4. In each workflow's Settings, select the actual imported workflow 05 as its error workflow. Do not assume IDs survived import. Imported exports are inactive.
5. Select any required Telegram credential in the Telegram nodes. Integration signing comes from the private environment/runner configuration, not literal secrets in expressions.
6. Save/publish and activate **only** the intended production workflows in the installed n8n UI. Do not use an “activate all” command. Production webhook paths start `/webhook/`, not `/webhook-test/`.
7. In TicketFlow **Integrations → Automation → Setup Guide**, configure **General Settings, Workflows, Routing Rules and Telegram Destinations**. Workflow cards expose purpose, trigger, setup steps, requirements, examples and configuration shortcuts.
8. Explicitly confirm readiness and enable the required switches only after prerequisites are met. For AI, use the separate **AI Configuration** tab. Saving configuration does not supply missing bot credentials or prove remote activation.

Routing rules read **IF** compatible type/category/priority conditions match, **THEN** assign to an active team/eligible member. Searchable selectors use actual records; agents are filtered by team membership and eligibility. Team records do not have an invented ticket-type field; category compatibility supplies the type filtering. Empty team scope on a destination means all teams within its other approved scope.

Readiness checks are configuration evidence only. **Check n8n Connection** calls its health endpoint without enabling workflows or sending a message. Full verification requires signed dispatch, authorized claim/context, an actual operation and recorded completion. See [workflow catalog](FEATURES.md#automation-catalog).

## 8. Telegram setup and test

Telegram is optional. Keep external Telegram workflows disabled until a recipient is deliberately approved. AI needs no bot.

### 8.1 Bot, group and credential

1. In Telegram, open verified **@BotFather**, send `/newbot`, choose a display name and unique bot username.
2. Save the issued token only in an **n8n Telegram credential** in the dedicated instance. Do not put it in Laravel `.env`, TicketFlow form fields, source, screenshots, a browser URL or command-line arguments. Revoke an exposed token through BotFather and update n8n privately.
3. For a direct chat, open the bot and press Start/send `/start`. Bots cannot start an arbitrary private conversation first.
4. For group alerts, create/choose the intended group, add the bot and permit sending messages. Send a command addressed to the bot, such as `/start@YourBotUsername`, or an appropriate mention so its privacy settings allow an incoming event.
5. Obtain the exact numeric `chat.id`; groups may use negative IDs. A bot username, person username or group title is not the numeric destination ID.

### 8.2 Obtain a Chat ID without exposing the bot token

**If an existing approved incoming Telegram workflow already receives updates**, inspect its event's `message.chat.id` and leave that receiver intact. Do not replace an unrelated bot webhook.

An n8n Telegram Trigger needs a Telegram-reachable HTTPS webhook URL. A purely local `127.0.0.1:5689` editor is **not** automatically reachable from Telegram. Use a dedicated bot plus controlled HTTPS webhook deployment if choosing that approach; do not publicly expose the n8n editor as a shortcut.

For a new dedicated bot with **no active webhook**, an operator can instead retrieve pending updates locally. The [Telegram API](https://core.telegram.org/bots/api#getupdates) documents that polling and webhooks cannot be used simultaneously. Send the command/message first, then run this in a private PowerShell 7 terminal **without transcript, verbose or debug logging**. It reads the token hidden, keeps it only transiently in memory, and prints only chat metadata:

```powershell
$ticketflowBotSecret = Read-Host 'Telegram bot token (hidden; not stored)' -AsSecureString
$ticketflowBotToken = [Net.NetworkCredential]::new('', $ticketflowBotSecret).Password
try {
    $ticketflowUpdates = Invoke-RestMethod -Method Get -Uri ('https://api.telegram.org/bot{0}/getUpdates' -f $ticketflowBotToken) -ErrorAction Stop
    foreach ($update in $ticketflowUpdates.result) {
        $chat = if ($update.message) { $update.message.chat } elseif ($update.channel_post) { $update.channel_post.chat } else { $null }
        if ($null -ne $chat) {
            [pscustomobject]@{ ChatId=$chat.id; Type=$chat.type; Title=$chat.title }
        }
    }
} catch {
    Write-Warning 'Unable to retrieve updates. Check the bot credential, network and whether a webhook already owns this bot. Error details intentionally hidden.'
} finally {
    Remove-Variable ticketflowBotToken,ticketflowBotSecret,ticketflowUpdates,update,chat -ErrorAction SilentlyContinue
}
```

Do not delete an existing webhook or alter the shared n8n instance to make polling work. If no incoming update appears, send a new addressed command and verify the bot/group. The token still belongs only in the persistent n8n credential store. The above is an installation instruction, not a command executed by this documentation update.

### 8.3 Approved destination and explicit test

1. In TicketFlow Automation Configuration → **Telegram Destinations**, add a destination using the numeric Chat ID. Choose allowed ticket types, optional active team scope and supported Critical/SLA/Daily alert types.
2. Verify the recipient and explicitly check approval and enablement. The API validates required fields; saving the destination does not create a bot credential.
3. In n8n select the Telegram credential in intended workflows 02/03/04, configure error workflow 05 and activate only the required ones. Select corresponding TicketFlow workflow switches and global enablement deliberately.
4. For testing, import/activate **11-telegram-connection-test.json**, select its Telegram credential and error workflow 05. This test can be used independently of enabling all external workflows but still requires signing and an enabled, approved destination.
5. In Automation → Setup Guide choose the approved destination, click **Test Telegram Message**, review the recipient and explicitly confirm. It sends one fixed synthetic message with no customer ticket data.
6. Check the chat and recorded result. Success requires Telegram confirmation, not just n8n reachability. If timeout/ambiguous, inspect both before requesting another test. The implementation reserves a durable one-time claim and does not automatically retry a send.

The recorded verification did **not** send a Telegram message or validate workflow 11 live. Operator confirmation and a real deployed workflow are still required.

## 9. Ollama and AI

### 9.1 Reuse the one selected model

```powershell
$ticketflowOllama = Join-Path $env:LOCALAPPDATA 'Programs/Ollama/ollama.exe'
& $ticketflowOllama --version
& $ticketflowOllama list
# Start only if the installed app/server is not already running:
& $ticketflowOllama serve
```

Use separate terminals for commands after `serve`. Expected: Ollama is reachable at `127.0.0.1:11434`. If `qwen2.5:7b` is already listed, do **not** download it again or add models. On a new machine only, after hardware/disk review and if absent:

```powershell
& $ticketflowOllama pull qwen2.5:7b
```

Do not infer available VRAM from a model name. Optional read-only inventory commands for a new host:

```powershell
Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors
Get-CimInstance Win32_ComputerSystem | Select-Object TotalPhysicalMemory
# NVIDIA driver tool, if installed:
nvidia-smi --query-gpu=name,memory.total,memory.free --format=csv
& $ticketflowOllama ps
```

`ollama ps` reports active processor placement; context and concurrency affect memory. Consult [Ollama FAQ](https://docs.ollama.com/faq). These commands are not a new benchmark or guarantee. Keep the existing bounded 7B model and lower limits/concurrency where necessary; no paid API is required.

### 9.2 Laravel and container connectivity

Private Laravel environment endpoints:

```dotenv
AI_OLLAMA_URL=http://127.0.0.1:11434
AI_N8N_OLLAMA_URL=http://host.docker.internal:11434
AI_N8N_URL=http://127.0.0.1:5689
AUTOMATION_N8N_URL=http://127.0.0.1:5689
```

The first is host-side health access; the second must be reachable **from dedicated n8n**. Verify without inference or secret output:

```powershell
Invoke-RestMethod http://127.0.0.1:11434/api/tags
docker compose --project-directory automation exec n8n node -e "fetch('http://host.docker.internal:11434/api/tags').then(r=>{if(!r.ok)throw Error();return r.json()}).then(x=>console.log(x.models.map(m=>m.name))).catch(()=>{console.error('Ollama connectivity failed');process.exitCode=1})"
```

Expected: the configured model appears from both routes. Keep loopback binding if Docker Desktop can reach it, as historical verification did. Do not set Ollama to `0.0.0.0` or create broad LAN/firewall exposure. Resolve any required private adapter/proxy safely before enabling AI.

### 9.3 Activate and use AI

1. Import 06–10 into dedicated n8n, assign imported error workflow 05 and activate intended production AI webhooks. Matching signing/runner variables are shared with the configured integration contract.
2. In **Integrations → AI Configuration**, choose local Ollama and the installed `qwen2.5:7b`, enable only needed features, and review request/concurrency/context/output/timeout limits.
3. Use the available provider-health check. Start the Laravel scheduler. Leave cloud enablement/consent off for this local-only stack; there is no automatic cloud fallback.
4. Optionally enable automatic analysis when local Ollama, AI and Classify are enabled. It applies to eligible new tickets using an available authorized actor; it is not bulk analysis or auto-approval.
5. Use a synthetic authorized ticket to request one summary. Follow pending/processing/completed/failed state and inspect execution/history.
6. Verify signed dispatch → authorized context claim → actual inference → signed completion → validated persisted result. A model list or health response alone proves none of this chain.
7. Review outputs. Apply only intended recommendation fields; assignment can require explicit confirmation. Use Draft fills the composer; a person still edits and sends the reply. Regenerate stale results.

One such summary chain was recorded successful on 11 December 2026. That does not verify every AI workflow, current edits or another machine. See [evidence](VERIFICATION.md).

## 10. Complete-stack startup and shutdown

### Quick Start after installation and configuration

From project root, start **only missing** services. Each long-running command needs its own terminal/supervised process.

| Order | Action / command | Expected result |
|---|---|---|
| 1 | Start the existing MySQL service using its actual service manager/name | Dedicated application database reachable |
| 2 | `.\scripts\php.ps1 php backend/artisan serve --host=127.0.0.1 --port=8000` | REST listener; correct Docker-reachable route also available if needed |
| 3 | `.\scripts\php.ps1 php backend/artisan reverb:start --host=127.0.0.1 --port=8080` | Authorized live updates possible |
| 4 | Start existing Ollama app, or the `ollama.exe serve` command from section 9 only if missing | Existing model available for local AI |
| 5 | Start Docker Desktop, then `docker compose --project-directory automation up -d` | Only dedicated n8n/runners start; persisted workflows remain |
| 6 | `.\scripts\php.ps1 php backend/artisan schedule:work` | One scheduler handles SLA/automation/AI dispatch |
| 7 | `npm --prefix web run dev` | React on 5173 with /api development proxy |
| 8 | Optional Flutter: from `flutter`, `flutter run -d windows` | Choose Server Mode with the correct origin |

Do not rerun migrations, seeding, bootstrap, secret generation, model pulls or workflow imports on every startup. Existing n8n workflows/credentials survive normal container restart through the volume/key. Do not start duplicate scheduler, Reverb or Ollama listeners. If using the alternative Docker-facing API listener, start that configured listener before n8n health/integration checks.

### Shutdown in reverse dependency order

1. Stop development clients/dev servers with Ctrl+C in their own terminals.
2. Stop the **TicketFlow scheduler** with Ctrl+C or its designated service manager; let in-flight work finish where practical. Do not kill every PHP process on the machine.
3. Stop only dedicated automation containers:

   ```powershell
   Set-Location D:\Projects\ticketing-system
   docker compose --project-directory automation stop
   ```

4. Stop the TicketFlow Reverb and API listeners from their own terminals/service manager.
5. Stop an Ollama process you started only if no other project needs it; the tray app may be shared. Do not terminate unrelated consumers automatically.
6. Stop MySQL only if maintenance requires it and no other application needs the shared service. Normal TicketFlow shutdown need not stop MySQL or Docker Desktop.

Do not use Compose `down --volumes`, broad `docker stop` commands, shared n8n 5678 controls, or blanket process termination. See [Operations](OPERATIONS.md) before backup/restore.

## 11. LAN and production deployment

### Customer/employee access

There is no automatic public customer portal. The administrator must provide a real reachable web URL and administrator-created account. React can be served over organization HTTPS; a private deployment may require the approved VPN/network. Flutter Server Mode requires a reachable HTTPS **origin**. Customer/employee `localhost` addresses refer to their own device, not the server.

### Network boundaries

- Prefer one HTTPS application origin serving React and proxying `/api` to Laravel, plus WSS proxying to Reverb.
- Configure SPA history fallback so direct `/tickets/...`, Administration and Help links do not return a web-server 404.
- Point the PHP web root at `backend/public`, never the repository/backend root. Keep `.env`, source/private storage, MySQL 3306, n8n editor 5689 and Ollama 11434 private.
- Configure `APP_URL`, application notification Web URL, trusted proxies/CORS if used, and externally reachable Reverb host/scheme/port/origins. The checked-in development Vite proxy is not a production proxy.
- Do not forward raw 8000/8080 dev servers publicly. Terminate trusted TLS and supervise the intended backend/Reverb/scheduler. Keep debug off and restrict logs.

A Windows firewall example for a deliberately installed HTTPS listener on a **verified private LAN address** (requires elevated PowerShell and operator review):

```powershell
# Substitute the actual adapter address and approved source subnet, never arbitrary Any/Public.
$ticketflowLanAddress = Read-Host 'Verified server private LAN IPv4'
$ticketflowApprovedSubnet = Read-Host 'Approved client subnet in CIDR notation'
New-NetFirewallRule -DisplayName 'TicketFlow HTTPS Private LAN' -Direction Inbound -Action Allow -Protocol TCP -LocalAddress $ticketflowLanAddress -LocalPort 443 -RemoteAddress $ticketflowApprovedSubnet -Profile Private
# To remove only this example rule later:
# Remove-NetFirewallRule -DisplayName 'TicketFlow HTTPS Private LAN'
```

This rule does not install a TLS listener, certificate, DNS or reverse proxy. Use a dedicated Docker-facing rule for a private bridge listener if needed; do not reuse a broad client subnet for databases/model services. Production deployment, certificates, firewall behavior, remote mobile access, service supervision and disaster recovery require deployment-specific verification and are not certified by this guide.

## 12. Troubleshooting, backup and upgrades

Use [Operations](OPERATIONS.md) for symptom-by-symptom recovery, local package restore, MySQL/private-file backups, n8n volume/key backup and a non-destructive upgrade sequence. Use [Verification](VERIFICATION.md) to separate recorded results from open checks. Never reset a database, disable authentication/TLS or regenerate an existing encryption key to clear an installation error.
