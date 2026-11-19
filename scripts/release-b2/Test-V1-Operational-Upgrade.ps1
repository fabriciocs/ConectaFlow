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
  if(!$p3018Okay){throw 'P3018_PRECONDITION_NOT_REPRODUCED'}
  $migrationName='20261031100000_add_inbound_event_message_id'
  $record=Sql ("SELECT CONCAT(COUNT(*),':',COALESCE(MAX(checksum),'')) FROM _prisma_migrations WHERE migration_name='"+$migrationName+"' AND finished_at IS NULL AND rolled_back_at IS NULL;") $sourceDb
  $expectedChecksum=(Digest (Join-Path $migrations ($migrationName+'\migration.sql'))).Replace('-','').ToLowerInvariant()
  if($record.rc -ne 0 -or $record.out -ne ('1:'+$expectedChecksum)){throw 'FAILED_LEDGER_ROW_OR_CHECKSUM_MISMATCH'}
  $completed=Sql 'SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL;' $sourceDb
  if($completed.rc -ne 0 -or $completed.out -ne '11'){throw 'UNEXPECTED_PRE_RECONCILE_MIGRATION_COUNT'}
  $column=Sql "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='InboundEvent' AND COLUMN_NAME='messageId' AND DATA_TYPE='varchar' AND CHARACTER_MAXIMUM_LENGTH=191 AND IS_NULLABLE='YES';" $sourceDb
  $index=Sql "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='InboundEvent' AND INDEX_NAME='inbound_event_message_idx' AND COLUMN_NAME='messageId' AND NON_UNIQUE=1;" $sourceDb
  $fkSql=@'
SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k
JOIN information_schema.REFERENTIAL_CONSTRAINTS r
ON r.CONSTRAINT_SCHEMA=k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME=k.CONSTRAINT_NAME
WHERE k.TABLE_SCHEMA=DATABASE() AND k.TABLE_NAME='InboundEvent'
AND k.CONSTRAINT_NAME='InboundEvent_messageId_fkey'
AND k.COLUMN_NAME='messageId' AND k.REFERENCED_TABLE_NAME='Message'
AND k.REFERENCED_COLUMN_NAME='id'
AND r.DELETE_RULE='SET NULL' AND r.UPDATE_RULE='CASCADE';
'@
  $fk=Sql $fkSql $sourceDb
  if($column.rc -ne 0 -or $column.out -ne '1' -or $index.rc -ne 0 -or $index.out -ne '1' -or $fk.rc -ne 0 -or $fk.out -ne '1'){
    throw 'MIGRATION_EFFECTS_NOT_IDENTICAL_TO_PREEXISTING_SCHEMA'
  }
  Write-Output 'STATUS=VERIFIED;STEP=P3018_STRICT_PRECONDITIONS;COL=1;INDEX=1;FOREIGN_KEY=1;FAILED_LEDGER=1;COMPLETE_LEDGER=11;CHECKSUM_MATCH=true'
  # The disposable source DB was generated here. Never use resolve on an existing
  # database; require strict checks above even in this dedicated sandbox.
  $resolveRc=Native $node @($prisma,'migrate','resolve','--applied',$migrationName,'--schema',('"'+$schema+'"')) 'v1-sandbox-resolve' $Repo
  if($resolveRc -ne 0){throw 'SANDBOX_MIGRATE_RESOLVE_FAILED'}
  $reconciled=Sql ("SELECT COUNT(*) FROM _prisma_migrations WHERE migration_name='"+$migrationName+"' AND finished_at IS NOT NULL AND rolled_back_at IS NULL;") $sourceDb
  if($reconciled.rc -ne 0 -or $reconciled.out -ne '1'){throw 'MIGRATION_LEDGER_RESOLUTION_NOT_CONFIRMED'}
  Write-Output 'STATUS=VERIFIED;STEP=V1_SANDBOX_LEDGER_RECONCILIATION;APPLIED=1'
  $deployRc=Native $node @($prisma,'migrate','deploy','--schema',('"'+$schema+'"')) 'v1-after-reconcile' $Repo
  if($deployRc -ne 0){throw 'V1_FULL_CHAIN_POST_RECONCILIATION_FAILED'}
  $fullLedger=Sql 'SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL;' $sourceDb
  $pendingFailed=Sql 'SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NULL AND rolled_back_at IS NULL;' $sourceDb
  if($fullLedger.rc -ne 0 -or $fullLedger.out -ne '15' -or $pendingFailed.rc -ne 0 -or $pendingFailed.out -ne '0'){
    throw 'V1_FULL_LEDGER_INCOMPLETE_OR_FAILED'
  }
  $secondRc=Native $node @($prisma,'migrate','deploy','--schema',('"'+$schema+'"')) 'v1-second-deploy' $Repo
  if($secondRc -ne 0){throw 'V1_POST_RECONCILIATION_IDEMPOTENCE_FAILED'}
  # Canary remains only on restored rollback copy, not the reconciled source.
  $canaryDrop=Sql 'DROP TABLE gate_restore_canary;' $sourceDb
  if($canaryDrop.rc -ne 0){throw 'SANDBOX_CANARY_DROP_FAILED'}
  $diffRc=Native $node @($prisma,'migrate','diff','--from-schema-datasource',('"'+$schema+'"'),'--to-schema-datamodel',('"'+$schema+'"'),'--exit-code') 'v1-versus-canonical-schema' $Repo
  Write-Output ('STATUS=TESTED;STEP=V1_SCHEMA_PARITY;PRISMA_DIFF_EXIT='+$diffRc)
  if($diffRc -ne 0){throw 'V1_FINISHED_BUT_SCHEMA_DIFFERS_FROM_V21'}
  Write-Output 'STATUS=VERIFIED;STEP=V1_COMPLETE_SANDBOX;MIGRATIONS=15;SECOND_DEPLOY=0;SCHEMA_DIFF=0'
  $a='tenant-a-'+$id;$b='tenant-b-'+$id
  $ua='user-a-'+$id;$ub='user-b-'+$id
  $sa='session-a-'+$id;$sb='session-b-'+$id
  $sampleUsers=@"
INSERT INTO User (id,name,email,password,role,updatedAt)
VALUES ('$ua','Synthetic A','a-$id@example.invalid','unusable-synthetic-test','USER',NOW(3)),
       ('$ub','Synthetic B','b-$id@example.invalid','unusable-synthetic-test','USER',NOW(3));
INSERT INTO Tenant (id,name,slug,updatedAt)
VALUES ('$a','Synthetic Tenant A','$a',NOW(3)),('$b','Synthetic Tenant B','$b',NOW(3));
INSERT INTO TenantMembership (id,tenantId,userId,role)
VALUES ('membership-a-$id','$a','$ua','OWNER'),('membership-b-$id','$b','$ub','OWNER');
INSERT INTO Session (id,tenantId,userId,name,sessionId,status,updatedAt)
VALUES ('$sa','$a','$ua','Synthetic Session A','$sa','DISCONNECTED',NOW(3)),
       ('$sb','$b','$ub','Synthetic Session B','$sb','DISCONNECTED',NOW(3));
INSERT INTO Contact (id,tenantId,sessionId,jid,updatedAt)
VALUES ('contact-a-$id','$a','$sa','a@invalid',NOW(3)),('contact-b-$id','$b','$sb','b@invalid',NOW(3));
INSERT INTO Message (id,tenantId,sessionId,remoteJid,fromMe,keyId,content)
VALUES ('message-a-$id','$a','$sa','a@invalid',0,'synthetic-a','A synthetic message'),
       ('message-b-$id','$b','$sb','b@invalid',0,'synthetic-b','B synthetic message');
"@
  $seed=Sql $sampleUsers $sourceDb
  if($seed.rc -ne 0){throw 'TWO_TENANT_SYNTHETIC_SEED_FAILED'}
  $matrix=@(
    @{name='tenant-a-visible';query="SELECT COUNT(*) FROM TenantMembership WHERE tenantId='$a' AND userId='$ua' AND status='ACTIVE';";expected='1'},
    @{name='tenant-b-visible';query="SELECT COUNT(*) FROM TenantMembership WHERE tenantId='$b' AND userId='$ub' AND status='ACTIVE';";expected='1'},
    @{name='tenant-a-denied-b';query="SELECT COUNT(*) FROM TenantMembership WHERE tenantId='$b' AND userId='$ua' AND status='ACTIVE';";expected='0'},
    @{name='tenant-b-denied-a';query="SELECT COUNT(*) FROM TenantMembership WHERE tenantId='$a' AND userId='$ub' AND status='ACTIVE';";expected='0'},
    @{name='session-a-scoped';query="SELECT COUNT(*) FROM Session WHERE tenantId='$a' AND userId='$ua';";expected='1'},
    @{name='session-cross-a';query="SELECT COUNT(*) FROM Session WHERE tenantId='$a' AND userId='$ub';";expected='0'},
    @{name='session-cross-b';query="SELECT COUNT(*) FROM Session WHERE tenantId='$b' AND userId='$ua';";expected='0'},
    @{name='contact-a-scoped';query="SELECT COUNT(*) FROM Contact WHERE tenantId='$a' AND sessionId='$sa';";expected='1'},
    @{name='contact-cross-b';query="SELECT COUNT(*) FROM Contact WHERE tenantId='$a' AND sessionId='$sb';";expected='0'},
    @{name='message-a-scoped';query="SELECT COUNT(*) FROM Message WHERE tenantId='$a' AND sessionId='$sa';";expected='1'},
    @{name='message-cross-b';query="SELECT COUNT(*) FROM Message WHERE tenantId='$b' AND sessionId='$sa';";expected='0'}
  )
  $passed=0
  foreach($item in $matrix){
    $answer=Sql $item.query $sourceDb
    $ok=($answer.rc -eq 0 -and $answer.out -eq $item.expected)
    if($ok){$passed++}
    Write-Output ('TENANT_CASE='+$item.name+';PASS='+$ok)
  }
  if($passed -ne $matrix.Count){throw 'TWO_TENANT_DB_SCOPED_MATRIX_FAILED'}
  Write-Output ('STATUS=VERIFIED;STEP=TWO_TENANTS_SYNTHETIC_SQL;PASSED='+$passed+';TOTAL='+$matrix.Count)
  $still=Sql $hashSql $restoredDb
  if($still.rc -ne 0 -or $still.out -ne $restoredHash.out){throw 'RESTORED_DATABASE_WAS_MUTATED'}
  $finalDump=Join-Path $root 'v1-complete-before-upgrade.sql'
  $dumpFullRc=Native $dumpExe @('--no-defaults','--protocol=TCP','--host=127.0.0.1',('--port='+$Port),
    '--user=root','--single-transaction','--set-gtid-purged=OFF','--no-tablespaces',
    '--column-statistics=0','--default-character-set=utf8mb4',
    ('--result-file="'+$finalDump+'"'),$sourceDb) 'full-v1-dump'
  if($dumpFullRc -ne 0 -or !(Test-Path $finalDump) -or (Get-Item $finalDump).Length -lt 50000){
    throw 'V1_FINAL_BACKUP_FAILED'
  }
  $beforeChecksum=Digest $finalDump
  $baselineDb='b2base_'+$id
  $mutatedDb='b2mutated_'+$id
  $rollbackDb='b2rollback_'+$id
  $create=Sql ("CREATE DATABASE "+$baselineDb+" CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; "+
    "CREATE DATABASE "+$mutatedDb+" CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; "+
    "CREATE DATABASE "+$rollbackDb+" CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;")
  if($create.rc -ne 0){throw 'ROLLBACK_COPIES_CREATION_FAILED'}
  $fpSql=@'
SELECT SHA2(CONCAT(
 (SELECT COUNT(*) FROM User),'|',(SELECT COUNT(*) FROM Tenant),'|',
 (SELECT COUNT(*) FROM TenantMembership),'|',(SELECT COUNT(*) FROM Session),'|',
 (SELECT COUNT(*) FROM Contact),'|',(SELECT COUNT(*) FROM Message),'|',
 (SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL),'|',
 COALESCE((SELECT GROUP_CONCAT(CONCAT(id,':',tenantId,':',userId,':',name) ORDER BY id SEPARATOR ';') FROM Session),''),'|',
 COALESCE((SELECT GROUP_CONCAT(CONCAT(id,':',tenantId,':',content) ORDER BY id SEPARATOR ';') FROM Message),'')
),256);
'@
  $expectedFp=Sql $fpSql $sourceDb
  $countTablesSql='SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE();'
  $beforeTables=Sql $countTablesSql $sourceDb
  if($expectedFp.rc -ne 0 -or $expectedFp.out.Length -ne 64 -or [int]$beforeTables.out -lt 40){
    throw 'V1_FINAL_BASELINE_INVALID'
  }
  if((RestoreFile $finalDump $baselineDb) -ne 0 -or (RestoreFile $finalDump $mutatedDb) -ne 0){
    throw 'BEFORE_UPGRADE_RESTORE_FAILED'
  }
  $baselineHash=Sql $fpSql $baselineDb
  if($baselineHash.out -ne $expectedFp.out){throw 'INITIAL_RESTORED_COPY_MISMATCH'}
  $drift=Sql ("UPDATE Session SET name='Synthetic failed upgrade' WHERE id='"+$sa+"'; "+
    "CREATE TABLE gate_failed_upgrade_marker(id INT NOT NULL PRIMARY KEY); "+
    "INSERT INTO gate_failed_upgrade_marker(id) VALUES(1);") $mutatedDb
  $driftHash=Sql $fpSql $mutatedDb
  if($drift.rc -ne 0 -or $driftHash.rc -ne 0 -or $driftHash.out -eq $expectedFp.out){
    throw 'SYNTHETIC_UPGRADE_FAILURE_SIMULATION_INEFFECTIVE'
  }
  if((RestoreFile $finalDump $rollbackDb) -ne 0){throw 'ROLLBACK_RESTORE_FAILED'}
  $backFp=Sql $fpSql $rollbackDb
  $backTables=Sql $countTablesSql $rollbackDb
  $backLedger=Sql 'SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL;' $rollbackDb
  $backMarker=Sql "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='gate_failed_upgrade_marker';" $rollbackDb
  if($backFp.rc -ne 0 -or $backFp.out -ne $expectedFp.out -or
     $backTables.out -ne $beforeTables.out -or $backLedger.out -ne '15' -or
     $backMarker.out -ne '0' -or (Digest $finalDump) -ne $beforeChecksum){
    throw 'ROLLBACK_RECOVERY_INTEGRITY_MISMATCH'
  }
  # Operational router validation on the restored V1 copy ONLY.
  # No V2 ledger conversion, no existing database, no production connection.
  $router=Join-Path $Repo 'scripts\prisma-bootstrap-v2.mjs'
  if(!(Test-Path -LiteralPath $router)){throw 'PRISMA_ROUTER_MISSING'}
  if($rollbackDb -notmatch '^b2rollback_[a-f0-9]{12}$'){throw 'UNEXPECTED_SANDBOX_DATABASE'}
  $env:DATABASE_URL='mysql://root:'+$password+'@127.0.0.1:'+$Port+'/'+$rollbackDb
  try{
    $inspectBefore=Native $node @($router) 'router-inspect-v1-before' $Repo
    if($inspectBefore -ne 0){throw 'ROUTER_V1_INSPECT_FAILED'}
    $beforeState=Get-Content -LiteralPath (Join-Path $root 'router-inspect-v1-before.out.log') -Raw | ConvertFrom-Json
    if($beforeState.status -ne 'INSPECTED' -or $beforeState.database -ne $rollbackDb -or
       $beforeState.lineage -ne 'v1' -or $beforeState.migrationCount -ne 16 -or
       @($beforeState.checksumErrors).Count -ne 0){
      throw 'ROUTER_V1_PREUPGRADE_INVENTORY_INVALID'
    }
    Write-Output 'STATUS=VERIFIED;STEP=V1_ROUTER_INVENTORY;LINEAGE=v1;LEDGER_ROWS=16;APPLIED_MIGRATIONS=15;CHECKSUM_ERRORS=0'
    $wrongDb='b2wrong_'+$id
    $wrongRc=Native $node @($router,'--deploy','--expect-db',$wrongDb,'--allow-legacy-deploy') 'router-deny-wrong-target' $Repo
    $wrongLog=Get-Content -LiteralPath (Join-Path $root 'router-deny-wrong-target.err.log') -Raw
    if($wrongRc -eq 0 -or $wrongLog -notmatch 'EXPECTED_DATABASE_REQUIRED'){
      throw 'ROUTER_WRONG_TARGET_NOT_REJECTED'
    }
    $missingApprovalRc=Native $node @($router,'--deploy','--expect-db',$rollbackDb) 'router-deny-no-legacy-authorization' $Repo
    $approvalLog=Get-Content -LiteralPath (Join-Path $root 'router-deny-no-legacy-authorization.err.log') -Raw
    if($missingApprovalRc -eq 0 -or $approvalLog -notmatch 'LEGACY_DEPLOY_REQUIRES_EXPLICIT_AUTHORIZATION'){
      throw 'ROUTER_MISSING_LEGACY_APPROVAL_NOT_REJECTED'
    }
    Write-Output 'STATUS=VERIFIED;STEP=OPERATIONAL_DENY_GATES;WRONG_DB=DENIED;MISSING_APPROVAL=DENIED'
    $routerRc=Native $node @($router,'--deploy','--expect-db',$rollbackDb,'--allow-legacy-deploy') 'router-v1-allowed-deploy' $Repo
    if($routerRc -ne 0){throw 'ROUTER_V1_ALLOWED_DEPLOY_FAILED'}
    $routerReport=Get-Content -LiteralPath (Join-Path $root 'router-v1-allowed-deploy.out.log') -Raw | ConvertFrom-Json
    if($routerReport.status -ne 'VERIFIED' -or $routerReport.database -ne $rollbackDb -or
       $routerReport.lineage -ne 'v1' -or $routerReport.resultingLineage -ne 'v1' -or
       $routerReport.migrationsAfter -ne 16 -or $routerReport.secondDeployExit -ne 0 -or
       @($routerReport.checksumErrors).Count -ne 0){
      throw 'ROUTER_V1_DEPLOY_CONTRACT_FAILED'
    }
    $inspectAfter=Native $node @($router) 'router-inspect-v1-after' $Repo
    if($inspectAfter -ne 0){throw 'ROUTER_V1_POST_INSPECT_FAILED'}
    $afterState=Get-Content -LiteralPath (Join-Path $root 'router-inspect-v1-after.out.log') -Raw | ConvertFrom-Json
    if($afterState.status -ne 'INSPECTED' -or $afterState.lineage -ne 'v1' -or
       $afterState.migrationCount -ne 16 -or @($afterState.checksumErrors).Count -ne 0){
      throw 'ROUTER_V1_POST_DEPLOY_DRIFT'
    }
    $schemaParityRc=Native $node @($prisma,'migrate','diff','--from-schema-datasource',('"'+$schema+'"'),
      '--to-schema-datamodel',('"'+$schema+'"'),'--exit-code') 'router-v1-physical-parity' $Repo
    if($schemaParityRc -ne 0){throw 'ROUTER_V1_PHYSICAL_SCHEMA_DIFF'}
    $postFp=Sql $fpSql $rollbackDb
    $postTables=Sql $countTablesSql $rollbackDb
    $v1Ledger=Sql "SELECT COUNT(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL;" $rollbackDb
    $v2Ledger=Sql "SELECT COUNT(*) FROM _prisma_migrations WHERE migration_name='20261104000000_v2_initial_schema';" $rollbackDb
    if($postFp.rc -ne 0 -or $postFp.out -ne $expectedFp.out -or
       $postTables.rc -ne 0 -or $postTables.out -ne $beforeTables.out -or
       $v1Ledger.out -ne '15' -or $v2Ledger.out -ne '0' -or
       (Digest $finalDump) -ne $beforeChecksum){
      throw 'ROUTER_POST_UPGRADE_DATA_OR_LEDGER_DRIFT'
    }
    Write-Output ('STATUS=VERIFIED;STEP=OPERATIONAL_V1_ROUTER_DEPLOY;RESULT=PASS;MIGRATIONS=15;V2_LEDGER_ROWS=0;SCHEMA_DIFF=0;SECOND_DEPLOY=0;DATA_FINGERPRINT_UNCHANGED=true')
  }finally{
    $env:DATABASE_URL='mysql://root:'+$password+'@127.0.0.1:'+$Port+'/'+$sourceDb
  }
  $result=0
  Write-Output ('STATUS=VERIFIED;STEP=COMPLETE_V1_BACKUP;BYTES='+(Get-Item $finalDump).Length+
    ';TABLES='+$beforeTables.out+';MIGRATIONS=15;SHA256_IDENTICAL=true')
  Write-Output 'STATUS=VERIFIED;STEP=FAILED_UPGRADE_SIMULATION;MUTATED_ISOLATED_COPY=true'
  Write-Output ('STATUS=VERIFIED;STEP=ROLLBACK_RESTORED_SEPARATE_SCHEMA;TABLES='+$backTables.out+
    ';MIGRATIONS=15;DATA_FINGERPRINT_IDENTICAL=true;FAILED_MARKER_ABSENT=true')
  Write-Output 'LIMITATION=NOT_AN_IN_PLACE_ROLLBACK_OR_REAL_DATABASE_UPGRADE'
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
