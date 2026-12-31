#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

# Tests for ps-startup-system.ps1, the Windows PowerShell 5.1 startup, and
# for the guard that keeps ps-startup.ps1 out of 5.1.
#
# The file is run in a child pwsh, so its environment changes do not reach
# this session. The static tests hold the rule in the file's header: it is
# complete in itself and keeps to 5.1 syntax. They run everywhere; the tests
# that start a real powershell.exe run on Windows only.

[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
  'PSUseDeclaredVarsMoreThanAssignments', '',
  Justification = 'Pester shares BeforeAll/BeforeEach variables with It blocks, which PSScriptAnalyzer cannot see.')]
param ()

Describe 'ps-startup-system.ps1' {
  BeforeAll {
    $script:checkout = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '../..'))
    $script:system = Join-Path -Path $script:checkout -ChildPath 'ps-startup-system.ps1'
    $script:full = Join-Path -Path $script:checkout -ChildPath 'ps-startup.ps1'
    $script:separator = [IO.Path]::PathSeparator
    $script:localBin = [IO.Path]::Combine($HOME, '.local', 'bin')

    $script:desktop = if ($IsWindows) {
      Get-Command -Name powershell.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    }

    $tokens = $null
    $errors = $null
    $script:ast = [Management.Automation.Language.Parser]::ParseFile($script:system, [ref]$tokens, [ref]$errors)
    $script:parseErrors = $errors

    # Dot-sources File in a child of Shell, after setting PATH to Path, and
    # returns the lines "NAME=value" for DOTFILES, PROJECTS_DIR and PATH.
    function Invoke-Startup {
      param ([string]$Shell, [string]$File, [string]$Path)

      $saved = $env:PATH
      $savedDotfiles = $env:DOTFILES
      $savedProjects = $env:PROJECTS_DIR
      try {
        if ($Path) { $env:PATH = $Path }
        $env:DOTFILES = $null
        $env:PROJECTS_DIR = $null
        $command = ". '$File'; " +
          '"DOTFILES=$env:DOTFILES"; "PROJECTS_DIR=$env:PROJECTS_DIR"; "PATH=$env:PATH"; ' +
          '"functions=$(@(Get-ChildItem Function: | Where-Object Name -like ''*-PathEntry'').Count)"; ' +
          '"leaked=$(@(Get-Variable root, entries, seen, comparer, separator -ErrorAction Ignore).Count)"'
        @(& $Shell -NoProfile -NonInteractive -Command $command 2>&1 | ForEach-Object { "$_" })
      } finally {
        $env:PATH = $saved
        $env:DOTFILES = $savedDotfiles
        $env:PROJECTS_DIR = $savedProjects
      }
    }

    $script:pwsh = (Get-Process -Id $PID).Path
  }

  Describe 'what it sets' {
    BeforeAll {
      # pwsh's own directory first, so the child is found; then a repeat.
      $pwshDir = Split-Path -Parent $script:pwsh
      $extra = Join-Path -Path $TestDrive -ChildPath 'extra'
      $given = $pwshDir, $extra, $script:localBin, $extra -join $script:separator
      $out = Invoke-Startup -Shell $script:pwsh -File $script:system -Path $given
      $path = @(($out | Where-Object { $_ -like 'PATH=*' }).Substring(5) -split [regex]::Escape($script:separator))
    }

    It 'sets DOTFILES to the checkout and PROJECTS_DIR to its parent' {
      $out | Should -Contain "DOTFILES=$($script:checkout)"
      $out | Should -Contain "PROJECTS_DIR=$(Split-Path -Parent $script:checkout)"
    }

    It 'puts ~/.local/bin first on PATH' {
      $path[0] | Should -Be $script:localBin
    }

    It 'leaves each PATH entry once, in its first position' {
      $path | Should -Be $script:localBin, $pwshDir, $extra
    }

    It 'defines none of the interactive setup and leaves no variable behind' {
      $out | Should -Contain 'functions=0'
      $out | Should -Contain 'leaked=0'
    }
  }

  Describe 'the rule that keeps it minimal' {
    It 'parses' {
      $script:parseErrors | Should -BeNullOrEmpty
    }

    It 'dot-sources nothing' {
      $dots = $script:ast.FindAll({
          param ($n)
          $n -is [Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq 'Dot'
        }, $true)
      $dots | Should -BeNullOrEmpty
    }

    It 'runs no command that could load another file' {
      # Where-Object is the one command the file needs.
      $names = @($script:ast.FindAll({
            param ($n)
            $n -is [Management.Automation.Language.CommandAst]
          }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
      $names | Should -Be 'New-Object', 'Split-Path', 'Where-Object'
    }

    It 'invokes only its own script block' {
      $calls = @($script:ast.FindAll({
            param ($n)
            $n -is [Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq 'Ampersand'
          }, $true))
      $calls.Count | Should -Be 1
      $calls[0].CommandElements[0] | Should -BeOfType ([Management.Automation.Language.ScriptBlockExpressionAst])
    }

    It 'names no file or directory of the pwsh 7 setup' {
      $strings = @($script:ast.FindAll({
            param ($n)
            $n -is [Management.Automation.Language.StringConstantExpressionAst] -or
              $n -is [Management.Automation.Language.ExpandableStringExpressionAst]
          }, $true) | ForEach-Object { $_.Value })
      $strings | Where-Object { $_ -match 'startup|hooks|\.ps1|powershell' } | Should -BeNullOrEmpty
    }

    It 'uses no syntax newer than 5.1' {
      $newer = $script:ast.FindAll({
          param ($n)
          $n -is [Management.Automation.Language.TernaryExpressionAst] -or
            $n -is [Management.Automation.Language.PipelineChainAst]
        }, $true)
      $newer | Should -BeNullOrEmpty
      # ?? , ??= and ?. have no node of their own to look for.
      $code = ($script:ast.Extent.Text -split "`n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
      $code | Should -Not -Match '\?\?|\?\.|\?\['
    }

    It 'is ASCII, since 5.1 reads a file without a byte-order mark as ANSI' {
      @([IO.File]::ReadAllBytes($script:system) | Where-Object { $_ -gt 127 }) | Should -BeNullOrEmpty
    }
  }

  Describe 'under Windows PowerShell 5.1' {
    It 'loads without an error and sets the environment' {
      if (-not $script:desktop) {
        Set-ItResult -Skipped -Because 'it needs powershell.exe, which only Windows has'
      }

      $out = Invoke-Startup -Shell $script:desktop.Source -File $script:system
      $out | Should -Contain "DOTFILES=$($script:checkout)"
      $out | Should -Contain "PROJECTS_DIR=$(Split-Path -Parent $script:checkout)"
      $out | Should -Contain 'leaked=0'
      ($out | Where-Object { $_ -like 'PATH=*' }) | Should -BeLike "PATH=$($script:localBin)$($script:separator)*"
      # The five lines asked for, and no error text beside them.
      $out.Count | Should -Be 5
    }

    It 'is refused by ps-startup.ps1, which warns and loads nothing' {
      if (-not $script:desktop) {
        Set-ItResult -Skipped -Because 'it needs powershell.exe, which only Windows has'
      }

      $out = Invoke-Startup -Shell $script:desktop.Source -File $script:full
      $out | Should -Contain 'DOTFILES='
      $out | Should -Contain 'functions=0'
      ($out -join "`n") | Should -Match 'ps-startup\.ps1 is for pwsh 7'
      ($out -join "`n") | Should -Not -Match 'ParserError|At .*:\d+ char:\d+'
    }
  }

  Describe 'ps-startup.ps1' {
    It 'opens with the edition guard, before it sets anything' {
      $fullAst = [Management.Automation.Language.Parser]::ParseFile($script:full, [ref]$null, [ref]$null)
      $first = $fullAst.EndBlock.Statements[0]
      $first | Should -BeOfType ([Management.Automation.Language.IfStatementAst])
      $first.Clauses[0].Item1.Extent.Text | Should -Be '$PSVersionTable.PSEdition -eq ''Desktop'''
      $first.Clauses[0].Item2.Extent.Text | Should -Match '\breturn\b'
    }
  }
}
