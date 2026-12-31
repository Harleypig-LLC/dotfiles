#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

# Tests for powershell/startup/completions.ps1 and the first-party completers
# in powershell/completions. Each case asks PowerShell's own completion
# (TabExpansion2) what it would offer for a command line, against a projects
# tree under TestDrive. gh is a stub with a stand-in completer, so no test
# needs the real gh or docker.

[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
  'PSUseDeclaredVarsMoreThanAssignments', '',
  Justification = 'Pester shares BeforeAll/BeforeEach variables with It blocks, which PSScriptAnalyzer cannot see.')]
param ()

Describe 'PowerShell completions' {
  BeforeAll {
    $script:checkout = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '../..'))
    $script:loader = [IO.Path]::Combine($script:checkout, 'powershell', 'startup', 'completions.ps1')
    $script:savedProjects = $env:PROJECTS_DIR

    $script:projects = Join-Path -Path $TestDrive -ChildPath 'projects'
    foreach ($dir in 'alpha/.git', 'alps', 'group/spotlight/.git', 'group/other', 'deep/a/b/c/.git',
        'private_dotfiles/github/tokens') {
      [IO.Directory]::CreateDirectory((Join-Path $script:projects $dir)) | Out-Null
    }

    foreach ($scope in 'personal', 'work') {
      [IO.File]::WriteAllText([IO.Path]::Combine($script:projects, 'private_dotfiles', 'github', 'tokens', $scope), '')
    }

    $env:PROJECTS_DIR = $script:projects

    # The commands completed, as stubs: a completer is looked up by name.
    function Global:proj { }
    function Global:gh { }
    function Global:ghx { }

    # Loads the startup module as ps-startup.ps1 does: dot-sourced inside a
    # function, with the two variables it reads.
    function Import-Startup {
      $DOTFILES = $script:checkout
      $DOTFILES_INTERACTIVE = $true
      . $script:loader
    }

    Import-Startup

    # Stands in for the vendored gh completer, which needs the real gh: it
    # offers the fixed words that start with the word typed, and records the
    # command line it was asked about.
    Register-ArgumentCompleter -Native -CommandName gh -ScriptBlock {
      param ($wordToComplete, $commandAst, $cursorPosition)

      $global:ghAskedAbout = $commandAst.ToString()
      'pr', 'workflow', 'list', '--help', '--version' |
        Where-Object { $_ -like "$wordToComplete*" } |
        ForEach-Object { [Management.Automation.CompletionResult]::new($_) }
    }

    function Get-Choice {
      param ([string]$Line)

      $global:ghAskedAbout = $null
      # When a completer offers nothing, PowerShell completes file names
      # instead, as .\name or ./name. Those are not a completer's answer.
      @((TabExpansion2 -inputScript $Line -cursorColumn $Line.Length).CompletionMatches.CompletionText |
          Where-Object { $_ -notmatch '^\.[\\/]' })
    }
  }

  AfterAll {
    $env:PROJECTS_DIR = $script:savedProjects
    Remove-Item -Path Function:proj, Function:gh, Function:ghx -ErrorAction Ignore
    Remove-Variable -Name ghAskedAbout -Scope Global -ErrorAction Ignore
  }

  Describe 'the loader' {
    It 'leaves no helper function in the session' {
      Get-Command -Name Get-ProjRoot, Get-ProjCompletion, Get-GhxScope, ConvertTo-GhLine, Import-Completer, __gh_debug -ErrorAction Ignore |
        Should -BeNullOrEmpty
    }

    It 'does nothing in a non-interactive session' {
      $DOTFILES = $script:checkout
      $DOTFILES_INTERACTIVE = $false
      Mock New-Module { }
      . $script:loader
      Should -Invoke New-Module -Times 0
    }

    It 'skips a tool that is not on PATH' {
      $DOTFILES = $script:checkout
      $DOTFILES_INTERACTIVE = $true
      Mock New-Module { }
      Mock Get-Command { if ($Name -ne 'docker') { [pscustomobject]@{ Name = $Name } } }
      . $script:loader
      Should -Invoke New-Module -Times 0 -ParameterFilter { $Name -eq 'dotfiles.completion.docker' }
      Should -Invoke New-Module -Times 1 -ParameterFilter { $Name -eq 'dotfiles.completion.proj' }
    }
  }

  Describe 'the vendored completers' {
    It '<_>.ps1 parses and registers a completer for <_>' -ForEach 'gh', 'docker' {
      $file = [IO.Path]::Combine($script:checkout, 'powershell', 'completions', "$_.ps1")
      $errors = $null
      $ast = [Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$errors)
      $errors | Should -BeNullOrEmpty
      $ast.Extent.Text | Should -Match "Register-ArgumentCompleter -CommandName '$_'"
    }
  }

  Describe 'proj' {
    It 'offers the directories that start with the word, each with a trailing /' {
      Get-Choice 'proj al' | Should -Be 'alpha/', 'alps/'
    }

    It 'offers every top-level directory for an empty word' {
      Get-Choice 'proj ' | Should -Be 'alpha/', 'alps/', 'deep/', 'group/', 'private_dotfiles/'
    }

    It 'goes on into a directory' {
      Get-Choice 'proj group/' | Should -Be 'group/other/', 'group/spotlight/'
      Get-Choice 'proj group/sp' | Should -Be 'group/spotlight/'
    }

    It 'finds a nested project root by the start of its last component' {
      Get-Choice 'proj spot' | Should -Be 'group/spotlight/'
    }

    It 'does not offer a nested directory that is not a project root' {
      Get-Choice 'proj oth' | Should -BeNullOrEmpty
    }

    It 'stops looking for roots at depth 3' {
      Get-Choice 'proj c' | Should -BeNullOrEmpty
    }

    It 'never offers .git' {
      Get-Choice 'proj alpha/' | Should -BeNullOrEmpty
    }

    It 'completes only the first argument' {
      Get-Choice 'proj alpha ' | Should -BeNullOrEmpty
      Get-Choice 'proj alpha al' | Should -BeNullOrEmpty
    }

    It 'offers nothing when PROJECTS_DIR is unset or missing' {
      $env:PROJECTS_DIR = Join-Path $TestDrive 'nowhere'
      try {
        Get-Choice 'proj al' | Should -BeNullOrEmpty
        $env:PROJECTS_DIR = $null
        Get-Choice 'proj al' | Should -BeNullOrEmpty
      } finally {
        $env:PROJECTS_DIR = $script:projects
      }
    }
  }

  Describe 'ghx' {
    It 'offers gh''s choices and the scope names on the first word' {
      Get-Choice 'ghx ' | Should -Be 'pr', 'workflow', 'list', '--help', '--version', 'personal', 'work'
      Get-Choice 'ghx w' | Should -Be 'workflow', 'work'
      $global:ghAskedAbout | Should -Be 'gh w'
    }

    It 'offers its own options beside gh''s, none twice' {
      Get-Choice 'ghx --' | Should -Be '--help', '--version', '--list'
    }

    It 'hides the scope word from gh' {
      Get-Choice 'ghx work p' | Should -Be 'pr'
      $global:ghAskedAbout | Should -Be 'gh p'
    }

    It 'passes a command line without a scope through' {
      Get-Choice 'ghx pr l' | Should -Be 'list'
      $global:ghAskedAbout | Should -Be 'gh pr l'
    }

    It 'offers no scope name after the first word' {
      Get-Choice 'ghx work w' | Should -Be 'workflow'
      Get-Choice 'ghx pr w' | Should -Be 'workflow'
    }

    It 'offers gh''s choices alone when no scope is configured' {
      $env:PROJECTS_DIR = Join-Path $TestDrive 'nowhere'
      try {
        Get-Choice 'ghx w' | Should -Be 'workflow'
      } finally {
        $env:PROJECTS_DIR = $script:projects
      }
    }
  }
}
