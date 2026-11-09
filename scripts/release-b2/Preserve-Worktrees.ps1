#Requires -Version 5.1
<#
  Snapshot read-only of dirty Git worktrees. Never modifies the source worktrees.
  The snapshot can contain sensitive untracked files and must remain private.
#>
[CmdletBinding()]
param(
  [string]$Repository = 'C:\repos\ConectaFlow',
  [string]$Destination = '',
  [switch]$IncludeClean
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
function RunGit([string]$path,[string[]]$gitArguments) {
  $prior = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { $items = @(& git -C $path @gitArguments 2>$null); $code = $LASTEXITCODE }
  finally { $ErrorActionPreference = $prior }
  if ($code -ne 0) { throw ('GIT_FAILURE: ' + $gitArguments[0] + ';EXIT=' + $code) }
  return $items
}
function HashOrEmpty([string]$path) {
  if (Test-Path -LiteralPath $path -PathType Leaf) {
    $stream = [System.IO.File]::OpenRead($path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([System.BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '') }
    finally { $stream.Dispose(); $sha.Dispose() }
  }
  return ''
}
if (!(Test-Path -LiteralPath (Join-Path $Repository '.git'))) { throw 'NO_GIT_REPO' }
if (!$Destination) {
  $Destination = Join-Path $env:LOCALAPPDATA ('ConectaFlow\B2\preservation-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
}
if (Test-Path -LiteralPath $Destination) { throw 'DESTINATION_ALREADY_EXISTS' }
$null = New-Item -ItemType Directory -Path $Destination -Force
# Use NTFS ACL with inheritance disabled: owner/current user only.
$acl = [System.IO.Directory]::GetAccessControl($Destination)
$acl.SetAccessRuleProtection($true, $false)
$account = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
  $account,
  [System.Security.AccessControl.FileSystemRights]::FullControl,
  ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
  [System.Security.AccessControl.PropagationFlags]::None,
  [System.Security.AccessControl.AccessControlType]::Allow
)
$acl.AddAccessRule($rule)
[System.IO.Directory]::SetAccessControl($Destination, $acl)
$raw = @(RunGit $Repository @('worktree','list','--porcelain'))
$dirs = @($raw | Where-Object { $_ -like 'worktree *' } | ForEach-Object { $_.Substring(9) })
$summary = @()
$index = 0
foreach ($dir in $dirs) {
  if (!(Test-Path -LiteralPath $dir)) { throw 'WORKTREE_PATH_MISSING' }
  $index += 1
  $before = @((RunGit $dir @('status','--porcelain=v1','--untracked-files=all')) | Where-Object { $_ -ne '' })
  if (!$IncludeClean -and $before.Count -eq 0) { continue }
  $folder = Join-Path $Destination ('worktree-' + $index.ToString('00'))
  $null = New-Item -ItemType Directory -Path $folder
  $head = [string]((RunGit $dir @('rev-parse','HEAD')) | Select-Object -First 1)
  $branch = [string]((RunGit $dir @('branch','--show-current')) | Select-Object -First 1)
  $unstagedPatch = Join-Path $folder 'unstaged.patch'
  $stagedPatch = Join-Path $folder 'staged.patch'
  $prior = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & git -C $dir -c core.safecrlf=false diff --no-ext-diff --binary --full-index --output=$unstagedPatch 2>$null
    $unstagedCode = $LASTEXITCODE
    & git -C $dir -c core.safecrlf=false diff --cached --no-ext-diff --binary --full-index --output=$stagedPatch 2>$null
    $stagedCode = $LASTEXITCODE
  } finally { $ErrorActionPreference = $prior }
  if ($unstagedCode -ne 0) { throw 'UNSTAGED_PATCH_FAILED' }
  if ($stagedCode -ne 0) { throw 'STAGED_PATCH_FAILED' }
  $untracked = @((RunGit $dir @('-c','core.quotepath=false','ls-files','--others','--exclude-standard')) | Where-Object { $_ -ne '' })
  $copyRoot = Join-Path $folder 'untracked'
  $null = New-Item -ItemType Directory -Path $copyRoot
  $fileManifest = @()
  foreach ($rel in $untracked) {
    $file = Join-Path $dir $rel
    $item = Get-Item -LiteralPath $file -Force -ErrorAction Stop
    if ($item.PSIsContainer) { throw 'UNEXPECTED_UNTRACKED_DIRECTORY' }
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'SYMLINK_REQUIRES_MANUAL_SNAPSHOT' }
    $target = Join-Path $copyRoot $rel
    $parent = Split-Path -Parent $target
    if (!(Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }
    Copy-Item -LiteralPath $file -Destination $target -Force -ErrorAction Stop
    $expected = HashOrEmpty $file
    $actual = HashOrEmpty $target
    if ($expected -ne $actual) { throw 'SNAPSHOT_HASH_MISMATCH' }
    $fileManifest += [pscustomobject]@{Path=$rel;Sha256=$actual}
  }
  $fileManifest | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $folder 'untracked-hashes.json') -Encoding UTF8
  $after = @((RunGit $dir @('status','--porcelain=v1','--untracked-files=all')) | Where-Object { $_ -ne '' })
  if (($before -join [char]10) -ne ($after -join [char]10)) { throw 'CONCURRENT_WORKTREE_CHANGE' }
  $summary += [pscustomobject]@{
    Id=('worktree-' + $index.ToString('00'));Path=$dir;Branch=$branch;Head=$head;
    Entries=$before.Count;Untracked=$untracked.Count;
    UnstagedPatchSha256=(HashOrEmpty $unstagedPatch);
    StagedPatchSha256=(HashOrEmpty $stagedPatch)
  }
  Write-Output ('SNAPSHOT=' + $index + ';CHANGES=' + $before.Count + ';UNTRACKED=' + $untracked.Count + ';VERIFIED=true')
}
$manifestFile = Join-Path $Destination 'manifest.json'
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestFile -Encoding UTF8
$hash = HashOrEmpty $manifestFile
Write-Output ('STATUS=VERIFIED;PRESERVED_WORKTREES=' + $summary.Count + ';MANIFEST_SHA256=' + $hash + ';PRIVATE_DIRECTORY=' + $Destination)
