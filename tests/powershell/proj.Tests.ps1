#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

# Tests for the proj function in powershell/startup/proj.ps1. The module is
# dot-sourced as an interactive session would, and Read-Host is mocked for
# the not-found menu.
#
# claude is always a stub function, which shadows any real one on PATH. It
# fills $script:launch with where it ran, the variable proj sets for a .proj
# group, and its arguments -- so a $null $script:launch means claude was
# never launched.

[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
  'PSUseDeclaredVarsMoreThanAssignments', '',
  Justification = 'Pester shares BeforeAll/BeforeEach variables with It blocks, which PSScriptAnalyzer cannot see.')]
param ()

Describe 'proj' {
  BeforeAll {
    $script:module = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '../../powershell/startup/proj.ps1'))
    $script:savedProjects = $env:PROJECTS_DIR
    $script:savedLocation = Get-Location
    $script:savedClaudeMd = $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD
    $script:projects = Join-Path -Path $TestDrive -ChildPath 'projects'
    [IO.Directory]::CreateDirectory((Join-Path $script:projects 'alpha')) | Out-Null

    $DOTFILES_INTERACTIVE = $true
    . $script:module

    function Global:claude {
      $script:launch = [pscustomobject]@{
        Path     = (Get-Location).Path
        ClaudeMd = $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD
        Args     = $args
      }
      'claude-ran'
    }

    # Makes $PROJECTS_DIR/<Name>, with a .proj when lines are given.
    function script:New-Project {
      param ([string]$Name, [string[]]$Proj)

      $path = Join-Path -Path $script:projects -ChildPath $Name
      [IO.Directory]::CreateDirectory($path) | Out-Null

      if ($Proj) {
        Set-Content -LiteralPath (Join-Path $path '.proj') -Value $Proj
      }

      $path
    }
  }

  BeforeEach {
    $env:PROJECTS_DIR = $script:projects
    Set-Location -LiteralPath $TestDrive
    $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD = $null
    $script:launch = $null
    Mock Write-Host {}
  }

  AfterAll {
    Set-Location -LiteralPath $script:savedLocation
    $env:PROJECTS_DIR = $script:savedProjects
    $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD = $script:savedClaudeMd
    Remove-Item -Path Function:\proj, Function:\claude -ErrorAction SilentlyContinue
  }

  It 'goes to PROJECTS_DIR with no name' {
    proj

    (Get-Location).Path | Should -Be $script:projects
  }

  It 'goes to an existing project, warning of nothing' {
    proj alpha 3>&1 | Should -BeNullOrEmpty

    (Get-Location).Path | Should -Be (Join-Path $script:projects 'alpha')
  }

  It 'creates the project and goes there on choice 1' {
    Mock Read-Host { '1' }

    proj beta

    (Get-Location).Path | Should -Be (Join-Path $script:projects 'beta')
    Test-Path -LiteralPath (Join-Path $script:projects 'beta') -PathType Container | Should -BeTrue
  }

  It 'goes to PROJECTS_DIR on choice 2, creating nothing' {
    Mock Read-Host { '2' }

    proj gamma

    (Get-Location).Path | Should -Be $script:projects
    Test-Path -LiteralPath (Join-Path $script:projects 'gamma') | Should -BeFalse
  }

  It 'stays put on choice 3 and at end of input' {
    Mock Read-Host { '3' }
    proj delta
    (Get-Location).Path | Should -Be $TestDrive.ToString()

    Mock Read-Host { $null }
    proj delta
    (Get-Location).Path | Should -Be $TestDrive.ToString()
    Test-Path -LiteralPath (Join-Path $script:projects 'delta') | Should -BeFalse
  }

  It 'asks again after an answer that is not a choice' {
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('x', '2'))
    Mock Read-Host { $script:answers.Dequeue() }

    proj epsilon

    Should -Invoke Read-Host -Times 2 -Exactly
    (Get-Location).Path | Should -Be $script:projects
  }

  It 'reports an error and stays put when PROJECTS_DIR is unset' {
    $env:PROJECTS_DIR = $null

    $problem = proj alpha 2>&1

    $problem | Should -Match 'PROJECTS_DIR is not set'
    (Get-Location).Path | Should -Be $TestDrive.ToString()
  }

  It 'reports an error for an option in place of the name' {
    $problem = proj -c 2>&1

    $problem | Should -Match 'unknown option: -c'
    (Get-Location).Path | Should -Be $TestDrive.ToString()
    $script:launch | Should -BeNullOrEmpty
  }

  It 'warns about extra arguments without -c and still goes there' {
    $warning = proj alpha bar baz 3>&1

    $warning | Should -Match 'ignoring extra arguments: bar baz'
    (Get-Location).Path | Should -Be (Join-Path $script:projects 'alpha')
    $script:launch | Should -BeNullOrEmpty
  }

  Context 'with -c' {
    It 'runs plain claude in a project with no .proj, then returns' {
      proj alpha -c | Should -Be 'claude-ran'

      $script:launch.Path | Should -Be (Join-Path $script:projects 'alpha')
      $script:launch.ClaudeMd | Should -BeNullOrEmpty
      $script:launch.Args | Should -HaveCount 0
      (Get-Location).Path | Should -Be $TestDrive.ToString()
    }

    It 'passes every later argument to claude, a later -c included' {
      proj alpha -c -c -p --model 'two words' --tools Read,Edit --budget 1.50 '--' ''

      $script:launch.Args -join '|' |
        Should -BeExactly '-c|-p|--model|two words|--tools|Read,Edit|--budget|1.50|--|'
    }

    It 'returns to where it was when claude fails' {
      Mock claude { throw 'broken' }

      New-Project -Name failing -Proj '.' | Out-Null
      { proj failing -c } | Should -Throw 'broken'

      (Get-Location).Path | Should -Be $TestDrive.ToString()
      $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD | Should -BeNullOrEmpty
    }

    It 'launches for a missing project only after Create' {
      Mock Read-Host { '1' }

      proj made -c | Out-Null

      $script:launch.Path | Should -Be (Join-Path $script:projects 'made')
    }

    It 'outputs PROJECTS_DIR on choice 2, without launching or moving' {
      Mock Read-Host { '2' }

      proj unmade -c | Should -Be $script:projects

      $script:launch | Should -BeNullOrEmpty
      (Get-Location).Path | Should -Be $TestDrive.ToString()
    }

    It 'does not launch on choice 3' {
      Mock Read-Host { '3' }

      proj unmade -c

      $script:launch | Should -BeNullOrEmpty
      Test-Path -LiteralPath (Join-Path $script:projects 'unmade') | Should -BeFalse
    }
  }

  Context 'with -c and a .proj' {
    It 'adds each directory and sets the variable for that run only' {
      $bar = New-Project -Name bar -Proj 'inner'  # never read: groups are flat
      $baz = New-Project -Name baz
      $sub = New-Project -Name group/sub
      $group = New-Project -Name group -Proj '$PROJECTS_DIR/bar', '', '${PROJECTS_DIR}/baz', 'sub'

      proj group --claude --resume | Out-Null

      $script:launch.Path | Should -Be $group
      $script:launch.ClaudeMd | Should -Be '1'

      $launched = $script:launch.Args | ForEach-Object { $_ -replace '\\', '/' }
      $expected = '--add-dir', $bar, '--add-dir', $baz, '--add-dir', $sub, '--resume' |
        ForEach-Object { $_ -replace '\\', '/' }
      $launched | Should -Be $expected

      $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD | Should -BeNullOrEmpty
    }

    It 'reports <Problem> and does not launch' -ForEach @(
      @{ Problem = 'an unset variable'; Line = '$PROJ_TEST_NOT_SET/x'; Message = "variable 'PROJ_TEST_NOT_SET' is not set" }
      @{ Problem = 'a PowerShell variable as unset'; Line = '$root'; Message = "variable 'root' is not set" }
      @{ Problem = 'a missing directory'; Line = '$PROJECTS_DIR/nowhere'; Message = 'no such directory: .*nowhere' }
    ) {
      New-Project -Name bad -Proj '.', $Line | Out-Null

      $problem = proj bad -c 2>&1

      $problem | Should -Match $Message
      $script:launch | Should -BeNullOrEmpty
      (Get-Location).Path | Should -Be $TestDrive.ToString()
    }

    It 'never executes $(...) or backticks' {
      $literal = '$(New-Item pwned)', '`New-Item pwned`'
      $literal | ForEach-Object { New-Project -Name "literal/$_" | Out-Null }
      $root = New-Project -Name literal -Proj $literal

      proj literal -c | Out-Null

      $script:launch.Args[1] | Should -BeExactly (Join-Path $root $literal[0])
      $script:launch.Args[3] | Should -BeExactly (Join-Path $root $literal[1])
      Get-ChildItem -Path $TestDrive -Recurse -Filter pwned | Should -BeNullOrEmpty
    }
  }
}
