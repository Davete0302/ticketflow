# TicketFlow uses PHP 8.5.12 from C:\php84 (directory name retained).
# Usage: .\scripts\php.ps1 php -v
#        .\scripts\php.ps1 composer --version
[CmdletBinding()]
param(
    [Parameter(Position=0)]
    [ValidateSet('php','composer')]
    [string]$Tool='php',
    [Parameter(Position=1,ValueFromRemainingArguments=$true)]
    [string[]]$ToolArguments
)
$ErrorActionPreference='Stop'
$phpRoot='C:\php84'
$php=Join-Path $phpRoot 'php.exe'
$ini=Join-Path $phpRoot 'php.ini'
$composer='C:\ProgramData\ComposerSetup\bin\composer.phar'
if(-not (Test-Path -LiteralPath $php -PathType Leaf)) {
    throw 'PHP runtime missing: C:\php84\php.exe. Check the local PHP installation.'
}
if(-not (Test-Path -LiteralPath $ini -PathType Leaf)){throw 'PHP configuration missing: C:\php84\php.ini.'}
if($Tool -eq 'composer' -and -not (Test-Path -LiteralPath $composer -PathType Leaf)){throw 'Existing Composer PHAR not found.'}
$previousPath=$env:PATH
$previousPhprc=$env:PHPRC
$previousScan=$env:PHP_INI_SCAN_DIR
try {
    # Only this process and its children; no persistent Windows PATH changes.
    $env:PATH="$phpRoot;$previousPath"
    $env:PHPRC=$ini
    $env:PHP_INI_SCAN_DIR=Join-Path $PSScriptRoot '../backend/php-conf.d'
    if($Tool -eq 'composer') { & $php -c $ini $composer @ToolArguments }
    else { & $php -c $ini @ToolArguments }
    $toolExitCode=$LASTEXITCODE
} finally {
    $env:PATH=$previousPath
    $env:PHPRC=$previousPhprc
    $env:PHP_INI_SCAN_DIR=$previousScan
}
exit $toolExitCode



