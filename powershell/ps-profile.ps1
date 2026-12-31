<#
.SYNOPSIS
  Points each PowerShell edition's profile at this checkout's startup file.

.DESCRIPTION
  Windows has two PowerShells, and they share no profile:

    pwsh 7 ("Core")                  Documents\PowerShell\profile.ps1
                                     loads ps-startup.ps1, the full setup
    Windows PowerShell 5.1           Documents\WindowsPowerShell\profile.ps1
    ("Desktop", powershell.exe)      loads ps-startup-system.ps1, which
                                     sets the environment and nothing else

  On Windows this script wires both, whichever edition runs it. Elsewhere
  there is only pwsh, and it wires that one.

  The file written is profile.ps1, the "current user, all hosts" profile,
  so the console, VS Code and any other host load the same thing.

  It can be run again at any time, and changes only what is wrong:

    - no profile.ps1: one is created, holding the startup line.
    - a profile.ps1 whose startup line names another checkout, or a file
      that is gone: that line is replaced. The other lines are kept.
    - a profile.ps1 without the line: the line is added at the end.
    - a per-host profile beside it (Microsoft.PowerShell_profile.ps1,
      Microsoft.VSCode_profile.ps1, ...) that also loads a startup: its
      line is taken out, since the startup must not load twice, and the
      file is removed when nothing else is in it.

  The startup files are found from this script's own location, so it can be
  run from any directory, and $env:DOTFILES is not consulted.

  Each profile reports ok, fixed, would fix or FAILED. The exit code is 1
  when one failed.

.PARAMETER ProfileDirectory
  Wire the profile in this directory only, for the edition running the
  script, instead of the usual locations.

.PARAMETER PassThru
  Write one object per profile (Edition, Profile, Status, Detail) instead
  of the report lines. install-prereqs runs it this way.

.PARAMETER Help
  Show this help.

.EXAMPLE
  ./powershell/ps-profile.ps1 -WhatIf

  Reports what would change, without changing anything.

.NOTES
  Runs under either edition, so it keeps to the syntax 5.1 parses.
#>

[CmdletBinding(SupportsShouldProcess)]
param (
  [string]$ProfileDirectory,

  [switch]$PassThru,

  [Alias('h')]
  [switch]$Help
)

# A line that dot-sources a startup file of this repo, at any path and under
# either quoting. ps1-startup.ps1 is a name an old version of this script
# wrote by mistake.
function Get-StartupLinePattern {
  [CmdletBinding()]
  [OutputType([string])]
  param ()

  '^\s*\.\s+([''"]?)(?<path>.*[\\/]ps1?-startup(-system)?\.ps1)\1\s*$'
}

<#
.SYNOPSIS
  The profile line that dot-sources Path. Single-quoted, so a path holding
  spaces or $ is taken literally; a quote inside it is doubled.
#>
function Get-StartupLine {
  [CmdletBinding()]
  [OutputType([string])]
  param (
    [Parameter(Mandatory)]
    [string]$Path
  )

  ". '{0}'" -f ($Path -replace "'", "''")
}

<#
.SYNOPSIS
  The profile directories to wire, each with its edition and the startup
  file that edition loads.
#>
function Get-ProfileTarget {
  [CmdletBinding()]
  [OutputType([pscustomobject])]
  param (
    [Parameter(Mandatory)]
    [string]$DotfilesRoot,

    [string]$ProfileDirectory
  )

  $startup = @{
    Core    = Join-Path -Path $DotfilesRoot -ChildPath 'ps-startup.ps1'
    Desktop = Join-Path -Path $DotfilesRoot -ChildPath 'ps-startup-system.ps1'
  }

  $edition = [string]$PSVersionTable.PSEdition
  if (-not $startup.ContainsKey($edition)) {
    $edition = 'Core'
  }

  # $IsWindows does not exist in 5.1, which only runs on Windows.
  $onWindows = $edition -eq 'Desktop' -or $IsWindows

  if ($ProfileDirectory) {
    $directories = [ordered]@{ $edition = $ProfileDirectory }
  } elseif ($onWindows) {
    # Not $HOME\Documents: the folder can be redirected, to OneDrive say.
    $documents = [Environment]::GetFolderPath('MyDocuments')
    $directories = [ordered]@{
      Core    = Join-Path -Path $documents -ChildPath 'PowerShell'
      Desktop = Join-Path -Path $documents -ChildPath 'WindowsPowerShell'
    }
  } else {
    $directories = [ordered]@{
      Core = Split-Path -Parent $PROFILE.CurrentUserAllHosts
    }
  }

  foreach ($name in $directories.Keys) {
    [pscustomobject]@{
      Edition   = $name
      Directory = $directories[$name]
      Startup   = $startup[$name]
    }
  }
}

<#
.SYNOPSIS
  Writes Line to Path as UTF-8 with a byte-order mark, which both editions
  read correctly; 5.1 takes a file without one for the ANSI code page.
#>
function Write-ProfileFile {
  [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Repair-ProfileDirectory, its only caller, asks.')]
  [CmdletBinding()]
  param (
    [Parameter(Mandatory)]
    [string]$Path,

    [Parameter(Mandatory)]
    [AllowEmptyString()]
    [string[]]$Line
  )

  $directory = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
  }

  [IO.File]::WriteAllLines($Path, $Line, (New-Object Text.UTF8Encoding $true))
}

<#
.SYNOPSIS
  Makes Directory's profile.ps1 dot-source StartupPath, exactly once, and
  takes any startup line out of the per-host profiles beside it.
#>
function Repair-ProfileDirectory {
  [CmdletBinding(SupportsShouldProcess)]
  [OutputType([pscustomobject])]
  param (
    [Parameter(Mandatory)]
    [string]$Edition,

    [Parameter(Mandatory)]
    [string]$Directory,

    [Parameter(Mandatory)]
    [string]$StartupPath
  )

  $profilePath = Join-Path -Path $Directory -ChildPath 'profile.ps1'
  $pattern = Get-StartupLinePattern
  $want = Get-StartupLine -Path $StartupPath
  $result = [pscustomobject]@{ Edition = $Edition; Profile = $profilePath; Status = 'ok'; Detail = '' }

  if (-not (Test-Path -LiteralPath $StartupPath -PathType Leaf)) {
    $result.Status = 'FAILED'
    $result.Detail = "$StartupPath does not exist"
    return $result
  }

  # Each entry: Path, Lines ($null removes the file) and Note.
  $changes = New-Object Collections.Generic.List[object]

  $exists = Test-Path -LiteralPath $profilePath -PathType Leaf
  $old = @()
  if ($exists) {
    $old = @(Get-Content -LiteralPath $profilePath)
  }

  $new = New-Object Collections.Generic.List[string]
  $placed = $false
  $note = ''

  foreach ($line in $old) {
    $isStartup = $line -match $pattern
    $stale = if ($isStartup) { $Matches['path'] } else { $null }

    if (-not $isStartup) {
      $new.Add($line)
    } elseif (-not $placed) {
      $new.Add($want)
      $placed = $true
      if ($line.Trim() -ne $want) {
        $note = "replaced the line that loaded $stale"
      }
    } else {
      $note = 'removed a repeated startup line'
    }
  }

  if (-not $placed) {
    $new.Add($want)
    $note = if ($exists) { 'added the startup line' } else { 'created' }
  }

  if ($note) {
    $changes.Add(@{ Path = $profilePath; Lines = $new.ToArray(); Note = $note })
  }

  $perHost = @()
  if (Test-Path -LiteralPath $Directory -PathType Container) {
    $perHost = @(Get-ChildItem -LiteralPath $Directory -Filter '*_profile.ps1' -File)
  }

  foreach ($file in $perHost) {
    $lines = @(Get-Content -LiteralPath $file.FullName)
    $kept = @($lines | Where-Object { $_ -notmatch $pattern })

    if ($kept.Count -eq $lines.Count) {
      continue
    }

    if (@($kept | Where-Object { $_ -match '\S' }).Count -eq 0) {
      $changes.Add(@{ Path = $file.FullName; Lines = $null; Note = "removed $($file.Name), which only loaded a startup" })
    } else {
      $changes.Add(@{ Path = $file.FullName; Lines = $kept; Note = "took the startup line out of $($file.Name)" })
    }
  }

  if ($changes.Count -eq 0) {
    return $result
  }

  $result.Detail = @($changes | ForEach-Object { $_.Note }) -join '; '

  if (-not $PSCmdlet.ShouldProcess($profilePath, $result.Detail)) {
    $result.Status = 'would fix'
    return $result
  }

  foreach ($change in $changes) {
    if ($null -eq $change.Lines) {
      Remove-Item -LiteralPath $change.Path -Force
    } else {
      Write-ProfileFile -Path $change.Path -Line $change.Lines
    }
  }

  $result.Status = 'fixed'
  $result
}

# Dot-sourcing (the Pester tests) loads the functions without running them.
if ($MyInvocation.InvocationName -ne '.') {
  if ($Help) {
    Get-Help -Name $MyInvocation.MyCommand.Path -Full
    exit 0
  }

  $targets = Get-ProfileTarget -DotfilesRoot (Split-Path -Parent $PSScriptRoot) -ProfileDirectory $ProfileDirectory

  $results = foreach ($target in $targets) {
    try {
      Repair-ProfileDirectory -Edition $target.Edition -Directory $target.Directory -StartupPath $target.Startup
    } catch {
      [pscustomobject]@{
        Edition = $target.Edition
        Profile = Join-Path -Path $target.Directory -ChildPath 'profile.ps1'
        Status  = 'FAILED'
        Detail  = $_.Exception.Message
      }
    }
  }

  if ($PassThru) {
    $results
  } else {
    foreach ($r in $results) {
      $detail = if ($r.Detail) { " ($($r.Detail))" } else { '' }
      Write-Output "$($r.Edition) profile: $($r.Status)$detail"
      Write-Output "  $($r.Profile)"
    }
  }

  if (@($results | Where-Object { $_.Status -eq 'FAILED' }).Count -gt 0) {
    exit 1
  }
}
