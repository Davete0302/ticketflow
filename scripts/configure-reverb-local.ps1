$ErrorActionPreference='Stop'
$envPath=Join-Path $PSScriptRoot '../backend/.env'
$text=Get-Content -LiteralPath $envPath -Raw
$settings=[ordered]@{BROADCAST_CONNECTION='reverb';REALTIME_ENABLED='true';REVERB_APP_ID='ticketflow';REVERB_APP_KEY=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(16)).ToLower();REVERB_APP_SECRET=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLower();REVERB_HOST='127.0.0.1';REVERB_PORT='8080';REVERB_SCHEME='http';REVERB_SERVER_HOST='127.0.0.1';REVERB_SERVER_PORT='8080';REVERB_ALLOWED_ORIGINS='127.0.0.1,localhost';REVERB_SCALING_ENABLED='false'}
foreach($entry in $settings.GetEnumerator()){
 $pattern='(?m)^'+[regex]::Escape($entry.Key)+'=.*$'
 if([regex]::IsMatch($text,$pattern)){
  if($entry.Key -in @('REVERB_APP_KEY','REVERB_APP_SECRET')){continue}
  $text=[regex]::Replace($text,$pattern,($entry.Key+'='+$entry.Value))
 }else{$text+="`n$($entry.Key)=$($entry.Value)`n"}
}
[IO.File]::WriteAllText($envPath,$text,[Text.UTF8Encoding]::new($false))
Write-Output 'Configured local Reverb; private app credentials remain in backend/.env.'
