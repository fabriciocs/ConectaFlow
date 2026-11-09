# PS 5.1 - isolated MySQL 8 recovery test; no existing databases modified.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$container = 'wa-akg-migrate-gate-' + [guid]::NewGuid().ToString('N').Substring(0,10)
$oldUrl = $env:DATABASE_URL
$oldRoot = $env:MYSQL_ROOT_PASSWORD
$oldPwd = $env:MYSQL_PWD
$running = $false
$failed = $false
$dir = Join-Path (Join-Path $env:LOCALAPPDATA 'WA-AKG\MigrationSafety') ('clean-prisma-' + [guid]::NewGuid().ToString('N').Substring(0,12))
New-Item -ItemType Directory -Path $dir -Force | Out-Null
Write-Output ('EVIDENCE_ROOT=' + $dir)
$prisma = Join-Path $root 'node_modules\.bin\prisma.cmd'
function Invoke-Prisma([string[]]$Parameters,[string]$Label) {
  $previous=$ErrorActionPreference; $ErrorActionPreference='Continue'
  try { & $prisma @Parameters 1> (Join-Path $dir ($Label+'.out.log')) 2> (Join-Path $dir ($Label+'.err.log')); $code=$LASTEXITCODE }
  finally { $ErrorActionPreference=$previous }
  Write-Host ($Label + '_EXIT=' + $code)
  return [int]$code
}
try {
  if (-not (Test-Path $prisma)) { throw 'PRISMA_MISSING' }
  $env:MYSQL_ROOT_PASSWORD = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
  $env:MYSQL_PWD = $env:MYSQL_ROOT_PASSWORD
  docker run --rm -d --name $container --tmpfs '/var/lib/mysql:rw,size=2048m' -p '127.0.0.1::3306' -e MYSQL_ROOT_PASSWORD mysql:8.0 --lower-case-table-names=1 | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'CONTAINER_CREATE_FAILED' }
  $running=$true
  $portText = (docker port $container '3306/tcp' | Out-String).Trim()
  $m=[regex]::Match($portText,'^127\.0\.0\.1:(\d+)$')
  if (-not $m.Success -or @('3306','3307') -contains $m.Groups[1].Value) { throw 'NON_DISPOSABLE_PORT' }
  $port=$m.Groups[1].Value
  $ready=$false
  for($i=0;$i -lt 60;$i++){
    docker exec -e MYSQL_PWD $container mysqladmin -uroot -h 127.0.0.1 ping --silent 2>$null | Out-Null
    if($LASTEXITCODE -eq 0){$ready=$true;break}
    Start-Sleep -Seconds 1
  }
  if (-not $ready) { throw 'CONTAINER_NOT_READY' }
  docker exec -e MYSQL_PWD $container mysql -uroot -e 'CREATE DATABASE wa_akg_clean_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci' | Out-Null
  if($LASTEXITCODE -ne 0){throw 'DB_CREATE_FAILED'}
  $env:DATABASE_URL = 'mysql://root:' + $env:MYSQL_ROOT_PASSWORD + '@127.0.0.1:' + $port + '/wa_akg_clean_test'
  Set-Location $root
  $first=Invoke-Prisma @('migrate','deploy','--schema','prisma/schema.prisma') 'first'
  if($first -ne 0){
    $errorOutput=(Get-Content (Join-Path $dir 'first.err.log') -Raw)+(Get-Content (Join-Path $dir 'first.out.log') -Raw)
    if($errorOutput -notmatch 'P3018' -or $errorOutput -notmatch '20261031100000_add_inbound_event_message_id'){throw 'UNEXPECTED_MIGRATION_FAILURE'}
    $q = @'
SELECT CONCAT(
(SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND LOWER(TABLE_NAME)='inboundevent' AND LOWER(COLUMN_NAME)='messageid' AND DATA_TYPE='varchar' AND CHARACTER_MAXIMUM_LENGTH=191 AND IS_NULLABLE='YES'),':',
(SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA=DATABASE() AND LOWER(TABLE_NAME)='inboundevent' AND INDEX_NAME='inbound_event_message_idx' AND LOWER(COLUMN_NAME)='messageid'),':',
(SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA=DATABASE() AND LOWER(TABLE_NAME)='inboundevent' AND CONSTRAINT_NAME='InboundEvent_messageId_fkey' AND LOWER(COLUMN_NAME)='messageid' AND LOWER(REFERENCED_TABLE_NAME)='message'),':',
(SELECT COUNT(*) FROM _prisma_migrations WHERE migration_name='20261031100000_add_inbound_event_message_id' AND finished_at IS NULL AND rolled_back_at IS NULL),':',
(SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL)
);
'@
    $guard=(docker exec -e MYSQL_PWD $container mysql -uroot -N -B -D wa_akg_clean_test -e $q | Out-String).Trim()
    Write-Output ('PRECHECK=' + $guard)
    if($LASTEXITCODE -ne 0 -or $guard -ne '1:1:1:1:11'){throw 'PRECHECK_FAILED'}
    $rows=(docker exec -e MYSQL_PWD $container mysql -uroot -N -B -D wa_akg_clean_test -e 'SELECT (SELECT COUNT(*) FROM User)+(SELECT COUNT(*) FROM Session)+(SELECT COUNT(*) FROM Message)+(SELECT COUNT(*) FROM InboundEvent)+(SELECT COUNT(*) FROM ProcessingResult)' | Out-String).Trim()
    if($LASTEXITCODE -ne 0 -or $rows -ne '0'){throw 'NONEMPTY_TEST_DB'}
    $resolved=Invoke-Prisma @('migrate','resolve','--applied','20261031100000_add_inbound_event_message_id','--schema','prisma/schema.prisma') 'resolve'
    if($resolved -ne 0){throw 'RESOLVE_FAILED'}
  }
  if((Invoke-Prisma @('migrate','deploy','--schema','prisma/schema.prisma') 'deploy') -ne 0){throw 'DEPLOY_FAILED'}
  if((Invoke-Prisma @('migrate','status','--schema','prisma/schema.prisma') 'status') -ne 0){throw 'STATUS_FAILED'}
  $counts=(docker exec -e MYSQL_PWD $container mysql -uroot -N -B -D wa_akg_clean_test -e "SELECT CONCAT((SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL),':',(SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND LOWER(TABLE_NAME)='tenant'),':',(SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND LOWER(TABLE_NAME)='processingresult'))" | Out-String).Trim()
  Write-Output ('SCHEMA_COUNTS='+$counts)
  if($counts -ne '14:1:1'){throw 'SCHEMA_COUNTS_UNEXPECTED'}
  # Run only a controlled Next request handler plus Socket.IO; no WA manager, scheduler or worker.
  $portProbe = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
  $portProbe.Start()
  $appPort = $portProbe.LocalEndpoint.Port
  $portProbe.Stop()
  $env:PORT = [string]$appPort
  $env:HOSTNAME = '127.0.0.1'
  $env:BASE_URL = 'http://127.0.0.1:' + $appPort
  $env:NEXTAUTH_URL = $env:BASE_URL
  $env:NEXT_PUBLIC_APP_URL = $env:BASE_URL
  $env:AUTH_SECRET = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
  $env:WA_AKG_AUTH_STATE_KEY = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
  $env:NODE_ENV = 'production'
  $env:ENABLE_TELEMETRY = 'false'
  $env:DISABLE_TELEMETRY = 'true'
  $env:WA_AKG_MCP_ENABLED = 'false'
  $env:NEXT_TELEMETRY_DISABLED = '1'
  $env:NODE_OPTIONS = '--require=' + (Join-Path $root 'scripts\tenant-e2e-preload.cjs')
  $tsrunner = Join-Path $root 'node_modules\.bin\tsx.cmd'
  if (-not (Test-Path -LiteralPath $tsrunner)) { throw 'TS_RUNNER_MISSING' }
  $oldEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $tsrunner 'scripts/tenant-e2e-network.ts' 1> (Join-Path $dir 'network-e2e.stdout.log') 2> (Join-Path $dir 'network-e2e.stderr.log')
    $httpExit = $LASTEXITCODE
  } finally { $ErrorActionPreference = $oldEap }
  Write-Output ('E2E_PROCESS_EXIT=' + $httpExit)
  Get-Content -LiteralPath (Join-Path $dir 'network-e2e.stdout.log') -Tail 40
  if ($httpExit -ne 0) { throw 'NETWORK_E2E_FAILED' }
  Write-Output 'RESULT=NETWORK_E2E_VERIFIED'
} catch {Write-Output ('RESULT=FAILED:'+ $_.Exception.Message);$failed=$true}
finally{
  if($running){docker stop $container | Out-Null;Write-Output ('CLEANUP_EXIT='+$LASTEXITCODE);if($LASTEXITCODE -ne 0){$failed=$true}}
  $env:DATABASE_URL=$oldUrl;$env:MYSQL_ROOT_PASSWORD=$oldRoot;$env:MYSQL_PWD=$oldPwd
}
if($failed){exit 1}