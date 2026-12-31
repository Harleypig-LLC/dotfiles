# Startup for Windows PowerShell 5.1, the edition Windows ships as
# powershell.exe ("Desktop"). pwsh 7 ("Core") loads ps-startup.ps1 instead.
#
# 5.1 is treated like a distro's system python: Windows and other tools run
# it, so it is left working and nothing is built on it. This file therefore
# sets the environment a script may need and nothing else:
#
#   DOTFILES      this checkout
#   PROJECTS_DIR  its parent directory
#   PATH          ~/.local/bin first, repeated entries removed
#
# No prompt, alias, function, PSReadLine setting or module, and
# powershell/bin is not put on PATH: every script there requires pwsh 7.
#
# THE RULE THAT KEEPS IT MINIMAL: this file is complete in itself. It never
# dot-sources, imports or runs another file -- not ps-startup.ps1, not a
# powershell/startup module, not a user hook directory. Nothing added to the
# pwsh 7 setup can reach 5.1, because nothing here reads it.
# tests/powershell/ps-startup-system.Tests.ps1 enforces that, and that the
# syntax stays within what 5.1 parses.
#
# Wired by powershell/ps-profile.ps1, which points
# Documents\WindowsPowerShell\profile.ps1 here. See powershell/README.md,
# "Two editions".
#
# Saved as ASCII: 5.1 reads a file without a byte-order mark as the ANSI
# code page, not UTF-8.

# In a child scope, so the working variables are gone when it ends; the
# environment changes are the process's and stay.
& {
  $root = $PSScriptRoot

  $env:DOTFILES = $root
  $env:PROJECTS_DIR = Split-Path -Parent $root

  $separator = [IO.Path]::PathSeparator
  $entries = @([IO.Path]::Combine($HOME, '.local', 'bin')) +
             ($env:PATH -split [regex]::Escape($separator))

  # Windows paths ignore case, so the first of two spellings wins there.
  $comparer = [StringComparer]::Ordinal
  if ([IO.Path]::DirectorySeparatorChar -eq '\') {
    $comparer = [StringComparer]::OrdinalIgnoreCase
  }

  $seen = New-Object 'Collections.Generic.HashSet[string]' -ArgumentList $comparer

  $env:PATH = @($entries | Where-Object { $_ -and $seen.Add($_) }) -join $separator
}
