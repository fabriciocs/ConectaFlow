#Requires -Version 5.1
[CmdletBinding()]
param(
  [string]$Repo='C:\repos\WA-AKG-B2-integration',
  [int]$MinimumFreeMB=800
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if((git -C $Repo branch --show-current) -ne 'release/b2-integration-20261109'){throw 'WRONG_BRANCH'}
$next = Join-Path $Repo 'node_modules\next\dist\bin\next'
$node = Join-Path $env:ProgramFiles 'nodejs\node.exe'
if(!(Test-Path -LiteralPath $next) -or !(Test-Path -LiteralPath $node)){throw 'BUILD_TOOLS_NOT_FOUND'}
if((Get-PSDrive C).Free -lt (1.3GB)){throw 'BUILD_START_DISK_TOO_LOW'}
$log=Join-Path $env:LOCALAPPDATA ('ConectaFlow\B2\build-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
[void][IO.Directory]::CreateDirectory($log)
$proc=$null
$aborted=$false
$exitCode=29
$outStream=$null
$errStream=$null
$outTask=$null
$errTask=$null
$env:CI='true'
$env:NEXT_TELEMETRY_DISABLED='1'
try {
  # Process.Start exposes a reliable ExitCode on PowerShell 5.1; Start-Process
  # without -Wait can return $null even after WaitForExit on this Windows host.
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $node
  $psi.Arguments = 'node_modules/next/dist/bin/next build'
  $psi.WorkingDirectory = $Repo
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $proc = [System.Diagnostics.Process]::Start($psi)
  $outStream = [System.IO.File]::Create((Join-Path $log 'next-build.stdout.log'))
  $errStream = [System.IO.File]::Create((Join-Path $log 'next-build.stderr.log'))
  $outTask = $proc.StandardOutput.BaseStream.CopyToAsync($outStream)
  $errTask = $proc.StandardError.BaseStream.CopyToAsync($errStream)
  Write-Output ('STATUS=RUNNING;STEP=NEXT_BUILD;PID='+$proc.Id)
  while(!$proc.HasExited){
    $free=(Get-PSDrive C).Free
    if($free -lt ($MinimumFreeMB*1MB)){
      $aborted=$true
      Write-Output ('STATUS=BLOCKED;STEP=NEXT_BUILD;CAUSE=LOW_DISK;OWN_PID='+$proc.Id)
      # Terminate only the process tree launched by this script.
      & taskkill.exe /PID $proc.Id /T /F 1>(Join-Path $log 'disk-stop.stdout.log') 2>(Join-Path $log 'disk-stop.stderr.log')
      break
    }
    Start-Sleep -Milliseconds 1400
  }
  $finished = $proc.WaitForExit(15000)
  if($finished) {
    $outTask.Wait()
    $errTask.Wait()
    $exitCode = $proc.ExitCode
  }
  if($aborted){Write-Output ('STATUS=BLOCKED;GATE=BUILD;OWN_PID='+$proc.Id)}
  elseif(!$finished){Write-Output ('STATUS=NOT_VERIFIED;GATE=BUILD;REASON=PROCESS_DID_NOT_EXIT')}
  elseif($exitCode -eq 0){Write-Output 'STATUS=TESTED;GATE=BUILD;EXIT=0'}
  else{Write-Output ('STATUS=FAILED;GATE=BUILD;EXIT='+$exitCode)}
}finally{
  if($outStream){$outStream.Dispose()}
  if($errStream){$errStream.Dispose()}
  if($proc){$proc.Dispose()}
  Remove-Item Env:CI -ErrorAction SilentlyContinue
  Remove-Item Env:NEXT_TELEMETRY_DISABLED -ErrorAction SilentlyContinue
  Write-Output ('EVIDENCE_DIR='+$log+';C_FREE_MB='+[math]::Round((Get-PSDrive C).Free/1MB,0))
}
if($aborted){exit 28}
if($exitCode -ne 0){exit $exitCode}
