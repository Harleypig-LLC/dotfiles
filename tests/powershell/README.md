# PowerShell tests

Pester tests for the repo's PowerShell side (e.g. `ps-startup.ps1`,
`powershell/`).

- Files: `*.Tests.ps1`
- Run: `pwsh -c 'Invoke-Pester tests/powershell'`

## On Linux

The suites run under Linux pwsh as well as on Windows. Commands that exist
only on Windows (the `py` launcher) are stubbed before they are mocked, so
the mocks bind. The `Install-Prereqs.Tests.ps1` tests whose fixtures or
expectations are Windows paths (`\` separators, drive letters, the
`;`-separated Machine and User `PATH`) are **skipped** off Windows, each with
that reason in the Pester output. Run on Windows for the full set.

## On Windows only

`ps-startup-system.Tests.ps1` starts a real `powershell.exe` (Windows
PowerShell 5.1) for two tests: that the system startup loads there, and that
`ps-startup.ps1` refuses to. Linux has no 5.1, so they are skipped there, and
the static tests in the same file stand in for them.

See `.claude/TESTS.md` for this repo's test layout and the dotagents repo's
`rules/testing.md` for the multi-language test conventions.
