#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repo='C:\repos\WA-AKG-B2-integration',[int]$Port=43309,[switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$base='C:\Program Files\MySQL\MySQL Server 8.0'
$serverExe=Join-Path $base 'bin\mysqld.exe'
$clientExe=Join-Path $base 'bin\mysql.exe'
$dumpExe=Join-Path $base 'bin\mysqldump.exe'
$adminExe=Join-Path $base 'bin\mysqladmin.exe'
$node=Join-Path $env:ProgramFiles 'nodejs\node.exe'
$prisma=Join-Path $Repo 'node_modules\prisma\build\index.js'
$v1=Join-Path $Repo 'prisma\migrations'
if((git -C $Repo branch --show-current) -ne 'release/b2-integration-20261109'){throw 'WRONG_BRANCH'}
foreach($p in @($serverExe,$clientExe,$dumpExe,$adminExe,$node,$prisma)){if(!(Test-Path -LiteralPath $p)){throw 'MISSING_RUNTIME'}}
$dirs=@(Get-ChildItem -LiteralPath $v1 -Directory |Sort-Object Name)
if($dirs.Count -ne 15){throw 'V1_EXPECTED_15_MIGRATIONS'}
if((Get-PSDrive C).Free -lt 2GB){throw 'LOW_DISK'}
if(@(netstat -ano -p tcp |Where-Object{$_ -match (':'+$Port+'\s') -and $_ -match 'LISTENING|OUVINDO'}).Count){throw 'PORT_IN_USE'}
if($PreflightOnly){Write-Output ('STATUS=VERIFIED;STEP=PREFLIGHT;V1_MIGRATIONS='+$dirs.Count);return}
$id=[guid]::NewGuid().ToString('N').Substring(0,12)
$root=Join-Path $env:LOCALAPPDATA ('ConectaFlow\B2\v1restore-'+$id)
$data=Join-Path $root 'data'
$stage=Join-Path $root 'stage'
$migrations=Join-Path $stage 'migrations'
$sourceDb='b2v1_'+$id
$restoredDb='b2r_'+$id
if(Test-Path -LiteralPath $root){throw 'SANDBOX_COLLISION'}
[void][IO.Directory]::CreateDirectory($root)
$acl=[IO.Directory]::GetAccessControl($root)
$acl.SetAccessRuleProtection($true,$false)
$identity=[Security.Principal.WindowsIdentity]::GetCurrent().Name
$access=New-Object Security.AccessControl.FileSystemAccessRule($identity,[Security.AccessControl.FileSystemRights]::FullControl,([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),[Security.AccessControl.PropagationFlags]::None,[Security.AccessControl.AccessControlType]::Allow)
[void]$acl.AddAccessRule($access)
[IO.Directory]::SetAccessControl($root,$acl)
[void][IO.Directory]::CreateDirectory($data)
[void][IO.Directory]::CreateDirectory($migrations)
$server=$null
$verifiedIdentity=$false
$passwordSet=$false
$password=$null
$backupOkay=$false
$p3018Okay=$false
$result=1
$common='--no-defaults --protocol=TCP --host=127.0.0.1 --port='+$Port+' --user=root'
function Sql([string]$statement,[string]$database=''){
  $psi=New-Object Diagnostics.ProcessStartInfo
  $psi.FileName=$clientExe
  $psi.Arguments=$common+' --batch --skip-column-names'+$(if($database){' --database='+$database}else{''})+$(if(!$passwordSet){' --skip-password'}else{''})
  $psi.UseShellExecute=$false
  $psi.CreateNoWindow=$true
  $psi.RedirectStandardInput=$true
  $psi.RedirectStandardOutput=$true
  $psi.RedirectStandardError=$true
  $p=[Diagnostics.Process]::Start($psi)
  try{
    $p.StandardInput.WriteLine($statement)
    $p.StandardInput.Close()
    $out=$p.StandardOutput.ReadToEnd()
    [void]$p.StandardError.ReadToEnd()
    [void]$p.WaitForExit(20000)
    return @{rc=[int]$p.ExitCode;out=$out.Trim()}
  }finally{$p.Dispose()}
}
function Native([string]$exe,[string[]]$argv,[string]$prefix,[string]$cwd=''){
  $params=@{FilePath=$exe;ArgumentList=$argv;PassThru=$true;Wait=$true;NoNewWindow=$true;RedirectStandardOutput=(Join-Path $root ($prefix+'.out.log'));RedirectStandardError=(Join-Path $root ($prefix+'.err.log'))}
  if($cwd){$params.WorkingDirectory=$cwd}
  $p=Start-Process @params
  return [int]$p.ExitCode
}
function Digest([string]$file){
  $s=[IO.File]::OpenRead($file)
  $sha=[Security.Cryptography.SHA256]::Create()
  try{return [BitConverter]::ToString($sha.ComputeHash($s))}finally{$s.Dispose();$sha.Dispose()}
}
function RestoreFile([string]$file,[string]$database){
  $psi=New-Object Diagnostics.ProcessStartInfo
  $psi.FileName=$clientExe
  $psi.Arguments=$common+' --database='+$database
  $psi.UseShellExecute=$false
  $psi.CreateNoWindow=$true
  $psi.RedirectStandardInput=$true
  $psi.RedirectStandardOutput=$true
  $psi.RedirectStandardError=$true
  $p=[Diagnostics.Process]::Start($psi)
  try{
    $stream=[IO.File]::OpenRead($file)
    try{$stream.CopyTo($p.StandardInput.BaseStream)}finally{$stream.Dispose();$p.StandardInput.Close()}
    [void]$p.StandardOutput.ReadToEnd()
    [void]$p.StandardError.ReadToEnd()
    [void]$p.WaitForExit(90000)
    return [int]$p.ExitCode
  }finally{$p.Dispose()}
}
try{
  $init=@('--no-defaults','--initialize-insecure',('--basedir="'+$base+'"'),('--datadir="'+$data+'"'),('--log-error="'+(Join-Path $root 'initialize.mysql.log')+'"'))
  if((Native $serverExe $init 'initialize') -ne 0){throw 'MYSQL_INITIALIZE_FAILED'}
  Write-Output 'STATUS=TESTED;STEP=FRESH_DATADIR'
  $run=@('--no-defaults',('--basedir="'+$base+'"'),('--datadir="'+$data+'"'),('--port='+$Port),'--bind-address=127.0.0.1','--mysqlx=OFF','--skip-log-bin','--local-infile=OFF',('--log-error="'+(Join-Path $root 'server.mysql.log')+'"'),('--pid-file="'+(Join-Path $root 'mysqld.pid')+'"'))
  $server=Start-Process -FilePath $serverExe -ArgumentList $run -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $root 'server.out.log') -RedirectStandardError (Join-Path $root 'server.err.log')
  $state=$null
  for($i=0;$i -lt 50;$i++){
    if($server.HasExited){throw 'MYSQL_SERVER_EXITED'}
    $state=Sql 'SELECT @@datadir;'
    if($state.rc -eq 0 -and $state.out){break}
    Start-Sleep -Milliseconds 500
  }
  if(!$state -or $state.rc -ne 0){throw 'MYSQL_SERVER_NOT_READY'}
  $expected=$data.Replace('\','/').TrimEnd('/').ToLowerInvariant()
  $actual=([regex]::Replace($state.out.Replace('\','/'),'/+','/')).TrimEnd('/').ToLowerInvariant()
  if($expected -ne $actual){throw 'MYSQL_DATADIR_IDENTITY_MISMATCH'}
  $process=Get-CimInstance Win32_Process -Filter ('ProcessId='+$server.Id)
  if(!$process -or -not ([string]$process.CommandLine).Contains($data)){throw 'MYSQL_PID_IDENTITY_MISMATCH'}
  $verifiedIdentity=$true
  Write-Output ('STATUS=VERIFIED;STEP=SANDBOX_IDENTITY;PID='+$server.Id)
  $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
  $bytes=New-Object byte[] 36
  try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
  $password=[Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','-').Replace('/','_')
  if((Sql ("ALTER USER 'root'@'localhost' IDENTIFIED WITH caching_sha2_password BY '"+$password+"';")).rc -ne 0){throw 'MYSQL_SET_RANDOM_PASSWORD_FAILED'}
  $passwordSet=$true
  $env:MYSQL_PWD=$password
  $created=Sql ('CREATE DATABASE '+$sourceDb+' CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; CREATE DATABASE '+$restoredDb+' CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;')
  if($created.rc -ne 0){throw 'TEST_SCHEMAS_CREATION_FAILED'}
  Copy-Item -LiteralPath (Join-Path $Repo 'prisma\schema.prisma') -Destination (Join-Path $stage 'schema.prisma')
  Copy-Item -LiteralPath (Join-Path $v1 'migration_lock.toml') -Destination (Join-Path $migrations 'migration_lock.toml')
  foreach($item in $dirs|Select-Object -First 5){Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $migrations $item.Name) -Recurse}
  $env:DATABASE_URL='mysql://root:'+$password+'@127.0.0.1:'+$Port+'/'+$sourceDb
  $schema=Join-Path $stage 'schema.prisma'
  $prefixCode=Native $node @($prisma,'migrate','deploy','--schema',('"'+$schema+'"')) 'v1-first-five' $Repo
  if($prefixCode -ne 0){throw 'V1_FIRST_FIVE_FAILED'}
  $ledger=Sql 'SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL;' $sourceDb
  if($ledger.rc -ne 0 -or $ledger.out -ne '5'){throw 'V1_LEDGER_NOT_FIVE'}
  Write-Output 'STATUS=VERIFIED;STEP=V1_PREFIX_FIVE;MIGRATIONS=5'
  $sentinel=Sql "CREATE TABLE gate_restore_canary (id INT NOT NULL PRIMARY KEY, marker VARCHAR(48) NOT NULL); INSERT INTO gate_restore_canary(id,marker) VALUES(1,'synthetic-one'),(2,'synthetic-two');" $sourceDb
  if($sentinel.rc -ne 0){throw 'CANARY_INSERT_FAILED'}
  $hashSql="SELECT SHA2(GROUP_CONCAT(CONCAT(id,':',marker) ORDER BY id SEPARATOR '|'),256) FROM gate_restore_canary;"
  $sourceHash=Sql $hashSql $sourceDb
  $tableSql="SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE();"
  $sourceTables=Sql $tableSql $sourceDb
  if($sourceHash.rc -ne 0 -or $sourceHash.out.Length -ne 64 -or $sourceTables.rc -ne 0 -or [int]$sourceTables.out -lt 10){throw 'SOURCE_DATA_INTEGRITY_FAILED'}
  $dump=Join-Path $root 'synthetic-v1-prefix5.sql'
  $dumpCode=Native $dumpExe @('--no-defaults','--protocol=TCP','--host=127.0.0.1',('--port='+$Port),'--user=root','--single-transaction','--set-gtid-purged=OFF','--no-tablespaces','--column-statistics=0','--default-character-set=utf8mb4',('--result-file="'+$dump+'"'),$sourceDb) 'mysqldump'
  if($dumpCode -ne 0 -or !(Test-Path -LiteralPath $dump) -or (Get-Item $dump).Length -lt 10000){throw 'BACKUP_COMMAND_FAILED'}
  $dumpHash=Digest $dump
  if((RestoreFile $dump $restoredDb) -ne 0){throw 'RESTORE_COMMAND_FAILED'}
  $restoredHash=Sql $hashSql $restoredDb
  $restoredTables=Sql $tableSql $restoredDb
  $restoredLedger=Sql 'SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL;' $restoredDb
  if($restoredHash.rc -ne 0 -or $restoredHash.out -ne $sourceHash.out -or
     $restoredTables.rc -ne 0 -or $restoredTables.out -ne $sourceTables.out -or
     $restoredLedger.rc -ne 0 -or $restoredLedger.out -ne '5' -or (Digest $dump) -ne $dumpHash){
    throw 'BACKUP_RESTORE_INTEGRITY_MISMATCH'
  }
  $backupOkay=$true
  Write-Output ('STATUS=VERIFIED;STEP=BACKUP_RESTORE;V1_TABLES='+$restoredTables.out+';MIGRATIONS=5;SYNTHETIC_ROWS=2;DUMP_BYTES='+(Get-Item $dump).Length+';CHECKSUM_MATCH=true')
  foreach($item in $dirs|Select-Object -Skip 5){
    Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $migrations $item.Name) -Recurse
  }
  $legacyExit=Native $node @($prisma,'migrate','deploy','--schema',('"'+$schema+'"')) 'v1-full-chain' $Repo
  $legacyStdOut=Get-Content -LiteralPath (Join-Path $root 'v1-full-chain.out.log') -Raw -ErrorAction SilentlyContinue
  $legacyStdErr=Get-Content -LiteralPath (Join-Path $root 'v1-full-chain.err.log') -Raw -ErrorAction SilentlyContinue
  $legacyLogs=[string]$legacyStdOut+[string]$legacyStdErr
  if($legacyExit -ne 0 -and $legacyLogs -match 'P3018' -and $legacyLogs.Contains('20261031100000_add_inbound_event_message_id')){
    $p3018Okay=$true
    Write-Output 'STATUS=BLOCKED_EXPECTED;STEP=V1_FULL_CHAIN;REASON=P3018_HISTORIC_MIGRATION;PRODUCTION_RECONCILIATION_NOT_AUTHORIZED=true'
  }else{
    Write-Output ('STATUS=NOT_VERIFIED;STEP=V1_FULL_CHAIN;EXIT='+$legacyExit+';EXPECTED_P3018_OBSERVED=false')
  }
  $still=Sql $hashSql $restoredDb
  if($still.rc -ne 0 -or $still.out -ne $restoredHash.out){throw 'RESTORED_DATABASE_WAS_MUTATED'}
  $result=0
  Write-Output ('STATUS=VERIFIED;STEP=RESTORE_ISOLATED;SYNTHETIC_HASH_STABLE=true;HISTORIC_P3018_REPRODUCED='+$p3018Okay)
}catch{
  $cause=([string]$_.Exception.Message -replace '[^A-Za-z0-9_-]','_')
  Write-Output ('STATUS=FAILED;STEP=V1_SYNTHETIC_REHEARSAL;REASON='+$cause)
}finally{
  Remove-Item Env:DATABASE_URL -ErrorAction SilentlyContinue
  if($server -and $verifiedIdentity -and !$server.HasExited){
    if($passwordSet){$env:MYSQL_PWD=$password}
    $shutdownArgs=@('--no-defaults','--protocol=TCP','--host=127.0.0.1',('--port='+$Port),'--user=root')
    if(!$passwordSet){$shutdownArgs+='--skip-password'}
    $shutdownArgs+='shutdown'
    try{
      $shutdownRc=Native $adminExe $shutdownArgs 'shutdown'
      [void]$server.WaitForExit(15000)
      Write-Output ('STATUS=TESTED;STEP=SHUTDOWN;EXIT='+$shutdownRc+';SERVER_EXITED='+$server.HasExited)
    }catch{
      Write-Output ('STATUS=BLOCKED;STEP=SHUTDOWN;OWN_PID='+$server.Id)
    }
  }elseif($server -and !$server.HasExited){
    Write-Output ('STATUS=BLOCKED;STEP=SERVER_IDENTITY_UNVERIFIED;OWN_PID='+$server.Id)
  }
  Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
  $password=$null
  Write-Output ('RESULT_EXIT='+$result+';BACKUP_RESTORE_VERIFIED='+$backupOkay+';V1_P3018_REPRODUCED='+$p3018Okay+';EVIDENCE_DIR='+$root)
}
if($result -ne 0){exit $result}
