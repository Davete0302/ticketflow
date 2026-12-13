# TicketFlow Flutter client

Flutter provides the Windows/Android application with separate **Local SQLite** and **Laravel Server** modes. Current source documentation was reviewed on **13 December 2026**; recent UI changes are not a newly verified native release.

## Run and connect

Use a Flutter SDK satisfying Dart **>=3.12.2 <4.0.0**; the recorded workspace used Flutter 3.44.8 / Dart 3.12.2 at `D:\Flutter\flutter`. From this directory:

```powershell
flutter pub get
flutter run -d windows
```

- **Local Mode:** no backend required at runtime. First-run setup creates an administrator interactively only for an empty workspace. SQLite/accounts/attachments are independent of server data; no automatic sync is implemented.
- **Server Mode:** use an existing Laravel account and the API **origin**, e.g. `http://127.0.0.1:8000` on the same Windows host. Do not append `/api/v1`. Non-loopback addresses require HTTPS; plain LAN HTTP and emulator `10.0.2.2` are rejected by current validation. Tokens use per-origin secure storage.

Full [standalone installation](../docs/INSTALLATION.md#2-standalone-flutter-with-sqlite) and [Windows/Android build/device instructions](../docs/INSTALLATION.md#5-flutter-windows-and-android-clients) cover exact commands and limitations. Distribute the entire Windows Release bundle. Android release currently has debug signing in source and needs private release signing before real distribution; Android native behavior is not established by the Windows verification.

## Source map

- `lib/main.dart`: startup and application initialization.
- `lib/core/`: models, services/repositories, authentication/access, local SQLite/storage, server API/live integration and state providers.
- `lib/ui/`: shared theme/layout/components, navigation and feature screens.
- `assets/`: TicketFlow brand resources.
- `windows/runner/resources/app_icon.ico`: multi-resolution Windows executable/taskbar resource; changing source does not update an old installed binary.
- `test/`, `integration_test/`: existing verification code; dated results are not a current blanket pass.

Current UI includes a real collapsed icon rail; Administration and Integrations entries with internal tabs; pinned Help/account; compact ticket scope/search/filter-modal/Board–List toolbar; all status columns with independent scrolling and centered floating pagination. Ticket details place the core ticket/conversation first, with compact desktop/collapsed-mobile AI. Stable purpose/identity keys and isolated expansion/scroll storage preserve the prior collision fixes; background refresh should preserve drafts and selection.

Local data starts under `%LOCALAPPDATA%\ticketing_system` on Windows, but restores can switch the active workspace generation. Use the supported [backup/restore flow](../docs/OPERATIONS.md#local-backup-and-restore), not an assumed original database path.

See [mode matrix and permissions](../docs/FEATURES.md), [role-based user guide](../docs/USER_GUIDE.md), [architecture](../docs/ARCHITECTURE.md) and [verification gaps](../docs/VERIFICATION.md). Knowledge Base, configurable server SLA, notifications/live channels, automation and AI require Server Mode; Local mode retains its implemented ticket/report/admin/maintenance capabilities.
