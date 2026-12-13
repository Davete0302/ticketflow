# Compatibility alias; the installed runtime is PHP 8.5.12.
& (Join-Path $PSScriptRoot 'php.ps1') @args
exit $LASTEXITCODE
