#Requires -Version 5.1
[CmdletBinding()]
param(
  [string]$Repo='C:\repos\WA-AKG-B2-integration',
  [int]$Port=43308,
  [switch]$PreflightOnly,
  [string]$ReuseSandboxId=''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$baseDir='C:\Program Files\MySQL\MySQL Server 8.0'
$serverExe=Join-Path $baseDir 'bin\mysqld.exe'
$clientExe=Join-Path $baseDir 'bin\mysql.exe'
$adminExe=Join-Path $baseDir 'bin\mysqladmin.exe'
if($Port -lt 10000 -or $Port -gt 60000){throw 'PORT_OUT_OF_RANGE'}
foreach($exe in @($serverExe,$clientExe,$adminExe)){if(!(Test-Path -LiteralPath $exe)){throw 'MYSQL_NATIVE_BINARY_NOT_FOUND'}}
if((git -C $Repo branch --show-current) -ne 'release/b2-integration-20261109'){throw 'WRONG_BRANCH'}
if($ReuseSandboxId -and $ReuseSandboxId -notmatch '^[a-f0-9]{12}$'){throw 'UNSAFE_REUSE_ID'}
$minFree=2GB
if($ReuseSandboxId){$minFree=1GB}
if((Get-PSDrive C).Free -lt $minFree){throw 'INSUFFICIENT_DISK_SPACE'}
$used=@(netstat -ano -p tcp|Where-Object{$_ -match (':'+$Port+'\s') -and $_ -match '\bLISTENING\b|\bOUVINDO\b'})
if($used.Count){throw 'PORT_ALREADY_IN_USE'}
if($PreflightOnly){Write-Output 'STATUS=VERIFIED;GATE=PREFLIGHT;PORT_FREE=true;DISK_OK=true;MYSQL_BINARIES=true';return}
$uuid=$ReuseSandboxId
if(!$uuid){$uuid=[guid]::NewGuid().ToString('N').Substring(0,12)}
$work=Join-Path $env:LOCALAPPDATA ('ConectaFlow\B2\mysql-fresh-'+$uuid)
$data=Join-Path $work 'data'
if($ReuseSandboxId){
  if(!(Test-Path -LiteralPath (Join-Path $data 'auto.cnf')) -or !(Test-Path -LiteralPath (Join-Path $data 'mysql'))){throw 'UNINITIALIZED_REUSE_SANDBOX'}
  $existing=@(Get-CimInstance Win32_Process -Filter 'Name="mysqld.exe"' -ErrorAction SilentlyContinue | Where-Object {([string]$_.CommandLine).Contains($data)})
  if($existing.Count){throw 'SANDBOX_DATA_ALREADY_IN_USE'}
}else{
  if(Test-Path -LiteralPath $work){throw 'SANDBOX_COLLISION'}
  [void][IO.Directory]::CreateDirectory($work)
  $acl=[IO.Directory]::GetAccessControl($work)
  $acl.SetAccessRuleProtection($true,$false)
  $me=[Security.Principal.WindowsIdentity]::GetCurrent().Name
  $rule=New-Object Security.AccessControl.FileSystemAccessRule($me,[Security.AccessControl.FileSystemRights]::FullControl,([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),[Security.AccessControl.PropagationFlags]::None,[Security.AccessControl.AccessControlType]::Allow)
  [void]$acl.AddAccessRule($rule)
  [IO.Directory]::SetAccessControl($work,$acl)
  [void][IO.Directory]::CreateDirectory($data)
}
$logRoot=$work
if($ReuseSandboxId){$logRoot=Join-Path $work ('retry-'+[guid]::NewGuid().ToString('N').Substring(0,8));[void][IO.Directory]::CreateDirectory($logRoot)}
$db='b2_fresh_'+$uuid
$server=$null
$identityVerified=$false
$passwordSet=$false
$password=$null
$result=1
$common=@('--no-defaults','--protocol=TCP','--host=127.0.0.1',('--port='+$Port),'--user=root')
function RunExternal($exe,$argsList,$prefix) {
  $p=Start-Process -FilePath $exe -ArgumentList $argsList -Wait -PassThru -NoNewWindow -RedirectStandardOutput ($prefix+'.out.log') -RedirectStandardError ($prefix+'.err.log')
  return $p.ExitCode
}
try {
  if(!$ReuseSandboxId){
    $argsInit=@('--no-defaults','--initialize-insecure',('--basedir="'+$baseDir+'"'),('--datadir="'+$data+'"'),('--log-error="'+(Join-Path $logRoot 'initialize.mysql.log')+'"'))
    $rc=RunExternal $serverExe $argsInit (Join-Path $logRoot 'initialize')
    if($rc -ne 0){throw 'MYSQL_INITIALIZE_FAILED'}
    Write-Output 'STATUS=VERIFIED;STEP=FRESH_DATADIR_CREATED'
  }else{Write-Output 'STATUS=VERIFIED;STEP=EXISTING_OWN_SANDBOX_REUSED'}
  $argsServer=@('--no-defaults',('--basedir="'+$baseDir+'"'),('--datadir="'+$data+'"'),('--port='+$Port),'--bind-address=127.0.0.1','--mysqlx=OFF','--skip-log-bin','--local-infile=OFF',('--log-error="'+(Join-Path $logRoot 'server.mysql.log')+'"'),('--pid-file="'+(Join-Path $logRoot 'mysqld.pid')+'"'))
  $server=Start-Process -FilePath $serverExe -ArgumentList $argsServer -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $logRoot 'server.stdout.log') -RedirectStandardError (Join-Path $logRoot 'server.stderr.log')
  $output=@()
  for($i=0;$i -lt 50;$i++){
    if($server.HasExited){throw 'MYSQL_SANDBOX_SERVER_EXITED'}
    $prior=$ErrorActionPreference
    $ErrorActionPreference='Continue'
    try{$output=@(& $clientExe @common '--skip-password' '--batch' '--skip-column-names' '--execute=SELECT @@datadir;' 2>$null);$rc=$LASTEXITCODE}
    finally{$ErrorActionPreference=$prior}
    if($rc -eq 0 -and $output.Count){break}
    Start-Sleep -Milliseconds 500
  }
  if($rc -ne 0 -or !$output.Count){throw 'MYSQL_READY_TIMEOUT'}
  $expected=($data.Replace('\','/')).TrimEnd('/').ToLowerInvariant()
  $actual=([regex]::Replace(([string]$output[0]).Replace('\','/'),'/+','/')).TrimEnd('/').ToLowerInvariant()
  if($expected -ne $actual){throw 'MYSQL_SANDBOX_DATADIR_MISMATCH'}
  $identityVerified=$true
  Write-Output ('STATUS=VERIFIED;STEP=SERVER_IDENTITY;PID='+$server.Id)
  if($ReuseSandboxId){
    $schemaProbe='--execute=SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME LIKE ''b2_fresh_%'';'
    $prior=$ErrorActionPreference
    $ErrorActionPreference='Continue'
    try{$rows=@(& $clientExe @common '--skip-password' '--batch' '--skip-column-names' $schemaProbe 2>$null);$probeRc=$LASTEXITCODE}
    finally{$ErrorActionPreference=$prior}
    if($probeRc -ne 0 -or $rows.Count -ne 1 -or [int]$rows[0] -ne 0){throw 'SANDBOX_ALREADY_CONTAINS_TEST_SCHEMAS'}
  }
  $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
  $bytes=New-Object byte[] 36
  try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
  $password=[Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','-').Replace('/','_')
  $psi=New-Object Diagnostics.ProcessStartInfo
  $psi.FileName=$clientExe
  $psi.Arguments=($common+@('--skip-password') -join ' ')
  $psi.UseShellExecute=$false
  $psi.RedirectStandardInput=$true
  $psi.RedirectStandardOutput=$true
  $psi.RedirectStandardError=$true
  $psi.CreateNoWindow=$true
  $p=[Diagnostics.Process]::Start($psi)
  try{
    $p.StandardInput.WriteLine("ALTER USER 'root'@'localhost' IDENTIFIED WITH caching_sha2_password BY '"+$password+"';")
    $p.StandardInput.Close()
    [void]$p.StandardOutput.ReadToEnd()
    [void]$p.StandardError.ReadToEnd()
    [void]$p.WaitForExit(20000)
    if($p.ExitCode -ne 0){throw 'MYSQL_ROOT_CREDENTIAL_ROTATION_FAILED'}
  }finally{$p.Dispose()}
  $passwordSet=$true
  $env:MYSQL_PWD=$password
  $env:DATABASE_URL='mysql://root:'+$password+'@127.0.0.1:'+$Port+'/'+$db
  $sql='CREATE DATABASE '+$db+' CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;'
  $rc=RunExternal $clientExe ($common+@('--execute="'+$sql+'"')) (Join-Path $logRoot 'create-schema')
  if($rc -ne 0){throw 'SANDBOX_SCHEMA_CREATION_FAILED'}
  $node=Join-Path $env:ProgramFiles 'nodejs\node.exe'
  $mig=Start-Process -FilePath $node -WorkingDirectory $Repo -ArgumentList @('scripts/prisma-bootstrap-v2.mjs','--deploy','--expect-db',$db,'--confirm-empty-v2') -Wait -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $logRoot 'prisma.stdout.log') -RedirectStandardError (Join-Path $logRoot 'prisma.stderr.log')
  if($mig.ExitCode -ne 0){throw 'PRISMA_V2_DEPLOY_FAILED'}
  $q='SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = '''+$db+'''; SELECT COUNT(*) FROM '+$db+'._prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL;'
  $prior=$ErrorActionPreference
  $ErrorActionPreference='Continue'
  try{$rows=@(& $clientExe @common '--batch' '--skip-column-names' ('--execute='+$q) 2>$null);$queryRc=$LASTEXITCODE}
  finally{$ErrorActionPreference=$prior}
  if($queryRc -ne 0 -or $rows.Count -lt 2){throw 'INDEPENDENT_SQL_VALIDATION_FAILED'}
  $tables=[int]$rows[0];$migrations=[int]$rows[1]
  if($tables -lt 10 -or $migrations -lt 2){throw 'MIGRATION_COUNTS_NOT_ACCEPTED'}
  $result=0
  Write-Output ('STATUS=VERIFIED;STEP=PRISMA_V2_FRESH;TABLES='+$tables+';MIGRATIONS='+$migrations+';IDEMPOTENCE=SCRIPT_CHECKED')
}catch{
  $cause=[string]$_.Exception.Message -replace '[^A-Za-z0-9_-]','_'
  Write-Output ('STATUS=FAILED;STEP=MYSQL_SANDBOX;CAUSE='+$cause)
}finally{
  if($identityVerified -and $server -and !$server.HasExited){
    $stopArgs=$common+@('shutdown')
    if(!$passwordSet){$stopArgs=$common+@('--skip-password','shutdown')}
    $prior=$ErrorActionPreference
    $ErrorActionPreference='Continue'
    try{$rc=RunExternal $adminExe $stopArgs (Join-Path $logRoot 'shutdown');$server.WaitForExit(15000)|Out-Null}
    catch{$rc=1}
    finally{$ErrorActionPreference=$prior}
    if($server.HasExited){Write-Output ('STATUS=VERIFIED;STEP=SANDBOX_STOPPED;EXIT='+$rc)}
    else{Write-Output ('STATUS=BLOCKED;STEP=SANDBOX_SHUTDOWN;OWN_PID='+$server.Id)}
  }elseif($server -and !$server.HasExited){
    Write-Output ('STATUS=BLOCKED;STEP=SERVER_IDENTITY_UNVERIFIED;OWN_PID='+$server.Id)
  }
  Remove-Item Env:DATABASE_URL -ErrorAction SilentlyContinue
  Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
  $password=$null
  Write-Output ('RESULT_EXIT='+$result+';EVIDENCE_DIR='+$work+';LOG_DIR='+$logRoot)
}
if($result -ne 0){exit $result}
