# PHP runtime and legacy directory name

The project launcher `scripts/php.ps1` records **PHP 8.5.12** at `C:\php84\php.exe`, with `C:\php84\php.ini` and Composer PHAR at `C:\ProgramData\ComposerSetup\bin\composer.phar`. The folder and `scripts/php84.ps1` alias retain the old name; neither guarantees PHP 8.4. This documentation refresh did not run the executable or Composer.

The current backend manifest requires PHP **^8.3**. Its lock resolves Laravel **13.40.0**, Reverb **1.12.0** and Sanctum **4.3.3**. PHP compatibility includes required extensions and locked transitive dependencies; confirm it on the actual host rather than using version-name assumptions or platform-ignore flags.

From project root, operator checks are:

```powershell
.\scripts\php.ps1 php -v
.\scripts\php.ps1 php --ini
.\scripts\php.ps1 php -m
Push-Location backend
..\scripts\php.ps1 composer check-platform-reqs --lock
Pop-Location
```

The launcher selects the existing runtime/INI and project `backend/php-conf.d` overrides for its child process, then restores process environment variables. It does not change the global Windows PATH or XAMPP. Invoke it normally; do not dot-source it.

Use the canonical [PHP/Composer installation steps](INSTALLATION.md#31-php-and-composer), [configuration reference](CONFIGURATION.md) and [verification status](VERIFICATION.md). Old temporary pre-Laravel dependency probes are retired; the actual backend lockfile is now the relevant contract. No PHP reinstall, downgrade or XAMPP change is implied by these instructions.
