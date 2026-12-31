#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

# Tests for powershell/ps-profile.ps1. Every profile directory is under
# TestDrive: the functions are called with a directory, and the script run
# with -ProfileDirectory, so no test reaches this machine's real profiles.

[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
  'PSUseDeclaredVarsMoreThanAssignments', '',
  Justification = 'Pester shares BeforeAll/BeforeEach variables with It blocks, which PSScriptAnalyzer cannot see.')]
param ()

Describe 'ps-profile.ps1' {
  BeforeAll {
    $script:checkout = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '../..'))
    $script:scriptFile = Join-Path -Path (Join-Path -Path $script:checkout -ChildPath 'powershell') -ChildPath 'ps-profile.ps1'
    . $script:scriptFile

    # A stand-in checkout: only the two startup files' existence matters.
    $script:root = Join-Path -Path $TestDrive -ChildPath 'my dots'
    [IO.Directory]::CreateDirectory($script:root) | Out-Null
    $script:startup = Join-Path -Path $script:root -ChildPath 'ps-startup.ps1'
    $script:system = Join-Path -Path $script:root -ChildPath 'ps-startup-system.ps1'
    [IO.File]::WriteAllText($script:startup, '')
    [IO.File]::WriteAllText($script:system, '')
    $script:want = ". '$($script:startup)'"

    $script:count = 0

    # A fresh profile directory holding the named files; Content is a
    # hashtable of file name to lines.
    function New-ProfileDir {
      param ([hashtable]$Content = @{})

      $script:count++
      $dir = Join-Path -Path $TestDrive -ChildPath "profile$($script:count)"
      [IO.Directory]::CreateDirectory($dir) | Out-Null
      foreach ($name in $Content.Keys) {
        [IO.File]::WriteAllLines((Join-Path -Path $dir -ChildPath $name), [string[]]$Content[$name])
      }

      $dir
    }

    function Repair-TestDir {
      param ([string]$Directory, [switch]$WhatIf)

      Repair-ProfileDirectory -Edition Core -Directory $Directory -StartupPath $script:startup -WhatIf:$WhatIf
    }

    function Read-Profile {
      param ([string]$Directory, [string]$Name = 'profile.ps1')

      @(Get-Content -LiteralPath (Join-Path -Path $Directory -ChildPath $Name))
    }
  }

  Describe 'Get-StartupLine' {
    It 'single-quotes the path and doubles a quote inside it' {
      Get-StartupLine -Path "C:\it's here\ps-startup.ps1" | Should -Be ". 'C:\it''s here\ps-startup.ps1'"
    }
  }

  Describe 'Get-StartupLinePattern' {
    It 'matches <Line>' -ForEach @(
      @{ Line = '. C:\Users\me\old\dotfiles\ps-startup.ps1' }
      @{ Line = ". '/home/me/dots/ps-startup.ps1'" }
      @{ Line = '  . "C:\a b\ps-startup-system.ps1"  ' }
      @{ Line = '. C:\old\ps1-startup.ps1' }
    ) {
      $Line | Should -Match (Get-StartupLinePattern)
    }

    It 'does not match <Line>' -ForEach @(
      @{ Line = '# . C:\dotfiles\ps-startup.ps1' }
      @{ Line = '. C:\dotfiles\other.ps1' }
      @{ Line = '. C:\dotfiles\my-ps-startup.ps1.bak' }
      @{ Line = 'Write-Output ps-startup.ps1' }
    ) {
      $Line | Should -Not -Match (Get-StartupLinePattern)
    }
  }

  Describe 'Get-ProfileTarget' {
    It 'wires the given directory for the running edition only' {
      $t = @(Get-ProfileTarget -DotfilesRoot $script:root -ProfileDirectory 'somewhere')
      $t.Count | Should -Be 1
      $t[0].Edition | Should -Be 'Core'
      $t[0].Directory | Should -Be 'somewhere'
      $t[0].Startup | Should -Be $script:startup
    }

    It 'wires both editions on Windows, each to its own startup file' {
      if (-not $IsWindows) {
        Set-ItResult -Skipped -Because 'only Windows has two PowerShell editions'
      }

      $t = @(Get-ProfileTarget -DotfilesRoot $script:root)
      $t.Edition | Should -Be 'Core', 'Desktop'
      $documents = [Environment]::GetFolderPath('MyDocuments')
      $t[0].Directory | Should -Be (Join-Path $documents 'PowerShell')
      $t[0].Startup | Should -Be $script:startup
      $t[1].Directory | Should -Be (Join-Path $documents 'WindowsPowerShell')
      $t[1].Startup | Should -Be $script:system
    }

    It 'wires only pwsh off Windows' {
      if ($IsWindows) {
        Set-ItResult -Skipped -Because 'Windows has two editions'
      }

      $t = @(Get-ProfileTarget -DotfilesRoot $script:root)
      $t.Count | Should -Be 1
      $t[0].Edition | Should -Be 'Core'
      $t[0].Directory | Should -Be (Split-Path -Parent $PROFILE.CurrentUserAllHosts)
    }
  }

  Describe 'Repair-ProfileDirectory' {
    It 'creates the profile, and its directory, when there is none' {
      $dir = Join-Path -Path $TestDrive -ChildPath 'not/yet/there'
      $r = Repair-TestDir $dir
      $r.Status | Should -Be 'fixed'
      $r.Detail | Should -Be 'created'
      $r.Profile | Should -Be (Join-Path $dir 'profile.ps1')
      Read-Profile $dir | Should -Be $script:want
    }

    It 'writes a byte-order mark, which 5.1 needs to read the file as UTF-8' {
      $dir = New-ProfileDir
      Repair-TestDir $dir | Out-Null
      $bytes = [IO.File]::ReadAllBytes((Join-Path $dir 'profile.ps1'))
      $bytes[0..2] | Should -Be 0xEF, 0xBB, 0xBF
    }

    It 'leaves a correct profile byte for byte' {
      $dir = New-ProfileDir @{ 'profile.ps1' = '# mine', $script:want }
      $before = (Get-FileHash -LiteralPath (Join-Path $dir 'profile.ps1')).Hash
      $r = Repair-TestDir $dir
      $r.Status | Should -Be 'ok'
      $r.Detail | Should -BeNullOrEmpty
      (Get-FileHash -LiteralPath (Join-Path $dir 'profile.ps1')).Hash | Should -Be $before
    }

    It 'replaces a line that loads another checkout, in place' {
      $dir = New-ProfileDir @{ 'profile.ps1' = '# before', '. C:\old\clone\ps-startup.ps1', '# after' }
      $r = Repair-TestDir $dir
      $r.Status | Should -Be 'fixed'
      $r.Detail | Should -Be 'replaced the line that loaded C:\old\clone\ps-startup.ps1'
      Read-Profile $dir | Should -Be '# before', $script:want, '# after'
    }

    It 'replaces a line that loads the other edition''s startup' {
      $dir = New-ProfileDir @{ 'profile.ps1' = ". '$($script:system)'" }
      (Repair-TestDir $dir).Status | Should -Be 'fixed'
      Read-Profile $dir | Should -Be $script:want
    }

    It 'adds the line to a profile that has none, keeping what is there' {
      $dir = New-ProfileDir @{ 'profile.ps1' = '# mine', 'Set-Alias ll Get-ChildItem' }
      $r = Repair-TestDir $dir
      $r.Detail | Should -Be 'added the startup line'
      Read-Profile $dir | Should -Be '# mine', 'Set-Alias ll Get-ChildItem', $script:want
    }

    It 'keeps one startup line when the profile has several' {
      $dir = New-ProfileDir @{ 'profile.ps1' = $script:want, '# mine', '. C:\old\ps-startup.ps1' }
      (Repair-TestDir $dir).Status | Should -Be 'fixed'
      Read-Profile $dir | Should -Be $script:want, '# mine'
    }

    It 'removes a per-host profile that only loaded a startup' {
      $dir = New-ProfileDir @{
        'Microsoft.PowerShell_profile.ps1' = '. C:\old\ps-startup.ps1', ''
        'Microsoft.VSCode_profile.ps1'     = , $script:want
      }
      $r = Repair-TestDir $dir
      $r.Status | Should -Be 'fixed'
      $r.Detail | Should -BeLike '*removed Microsoft.PowerShell_profile.ps1*'
      Join-Path $dir 'Microsoft.PowerShell_profile.ps1' | Should -Not -Exist
      Join-Path $dir 'Microsoft.VSCode_profile.ps1' | Should -Not -Exist
      Read-Profile $dir | Should -Be $script:want
    }

    It 'takes only the startup line out of a per-host profile with more in it' {
      $dir = New-ProfileDir @{
        'profile.ps1'                  = , $script:want
        'Microsoft.VSCode_profile.ps1' = '# vscode only', $script:want
      }
      (Repair-TestDir $dir).Status | Should -Be 'fixed'
      Read-Profile $dir 'Microsoft.VSCode_profile.ps1' | Should -Be '# vscode only'
    }

    It 'leaves a per-host profile that loads no startup alone' {
      $dir = New-ProfileDir @{
        'profile.ps1'                  = , $script:want
        'Microsoft.VSCode_profile.ps1' = , '# vscode only'
      }
      (Repair-TestDir $dir).Status | Should -Be 'ok'
    }

    It 'changes nothing under -WhatIf, and says what it would do' {
      $dir = New-ProfileDir @{ 'Microsoft.PowerShell_profile.ps1' = , '. C:\old\ps-startup.ps1' }
      $r = Repair-TestDir $dir -WhatIf
      $r.Status | Should -Be 'would fix'
      $r.Detail | Should -BeLike 'created; removed Microsoft.PowerShell_profile.ps1*'
      Join-Path $dir 'profile.ps1' | Should -Not -Exist
      Join-Path $dir 'Microsoft.PowerShell_profile.ps1' | Should -Exist
    }

    It 'is ok on a second run' {
      $dir = New-ProfileDir @{ 'Microsoft.PowerShell_profile.ps1' = , '. C:\old\ps-startup.ps1' }
      (Repair-TestDir $dir).Status | Should -Be 'fixed'
      (Repair-TestDir $dir).Status | Should -Be 'ok'
    }

    It 'fails, writing nothing, when the startup file does not exist' {
      $dir = New-ProfileDir
      $r = Repair-ProfileDirectory -Edition Core -Directory $dir -StartupPath (Join-Path $script:root 'gone.ps1')
      $r.Status | Should -Be 'FAILED'
      $r.Detail | Should -BeLike '*gone.ps1 does not exist'
      Join-Path $dir 'profile.ps1' | Should -Not -Exist
    }
  }

  Describe 'the script' {
    It 'writes a profile that loads this checkout''s startup' {
      $dir = New-ProfileDir
      $out = @(& $script:scriptFile -ProfileDirectory $dir)
      $out[0] | Should -Be 'Core profile: fixed (created)'
      $out[1] | Should -Be "  $(Join-Path $dir 'profile.ps1')"
      Read-Profile $dir | Should -Be ". '$(Join-Path $script:checkout 'ps-startup.ps1')'"
    }

    It 'returns objects under -PassThru' {
      $dir = New-ProfileDir
      $r = @(& $script:scriptFile -ProfileDirectory $dir -PassThru -WhatIf)
      $r.Count | Should -Be 1
      $r[0].Edition | Should -Be 'Core'
      $r[0].Status | Should -Be 'would fix'
      Join-Path $dir 'profile.ps1' | Should -Not -Exist
    }
  }
}
