# Creates only project-local secrets. Existing secrets are never overwritten.
$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
$automationEnv=Join-Path $PSScriptRoot '.env'
$backendEnv=Join-Path $project 'backend/.env'
if(Test-Path -LiteralPath $automationEnv){throw 'automation/.env exists; retain its encryption key and configure rotation manually.'}
if(!(Test-Path -LiteralPath $backendEnv)){throw 'backend/.env missing.'}
$existing=Get-Content -LiteralPath $backendEnv -Raw
if($existing -match '(?m)^AUTOMATION_SIGNING_SECRET=.+$'){throw 'Backend already has an automation secret; configure the matching automation/.env manually.'}
function New-Secret {return [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()}
$secret=New-Secret
$text=Get-Content (Join-Path $PSScriptRoot '.env.example') -Raw
$text=$text.Replace('N8N_ENCRYPTION_KEY=',('N8N_ENCRYPTION_KEY='+(New-Secret))).Replace('N8N_RUNNERS_AUTH_TOKEN=',('N8N_RUNNERS_AUTH_TOKEN='+(New-Secret))).Replace('TICKETFLOW_SECRET=',('TICKETFLOW_SECRET='+$secret))
Set-Content -LiteralPath $automationEnv $text -Encoding utf8NoBOM
# Remove empty placeholders before appending, avoiding duplicate environment entries.
$existing=$existing -replace '(?m)^AUTOMATION_(SIGNING_SECRET|KEY_ID|N8N_URL)=.*\r?\n?',''
Set-Content -LiteralPath $backendEnv ($existing.TrimEnd()+"`nAUTOMATION_KEY_ID=ticketflow-v1`nAUTOMATION_SIGNING_SECRET=$secret`nAUTOMATION_N8N_URL=http://127.0.0.1:5689`n") -Encoding utf8NoBOM
Write-Output 'Local automation keys created. Automation remains disabled. Never regenerate the n8n encryption key for an existing volume.'
