# git's completion comes from the posh-git module, imported the first time
# Tab is pressed after git and not at shell start: the import is slow enough
# to feel, and most sessions never complete a git command.
#
# posh-git registers a completer of its own as it loads, which replaces this
# one, so this runs once in a session. It leaves a prompt that is not
# PowerShell's default alone, and by the first Tab the startup's own prompt
# is in place.
#
# Where posh-git is not installed this offers nothing, and PowerShell
# completes file names as it did before.

$script:poshGitMissing = $false

Register-ArgumentCompleter -Native -CommandName git -ScriptBlock {
  param ($wordToComplete, $commandAst, $cursorPosition)

  if ($script:poshGitMissing) {
    return
  }

  # Get-Module, not Get-Command: asking for a command by name would import
  # the module as a side effect, and record an error where it is missing.
  if (-not (Get-Module -Name posh-git)) {
    if (Get-Module -Name posh-git -ListAvailable) {
      Import-Module -Name posh-git -Global -ErrorAction Ignore
    }

    if (-not (Get-Module -Name posh-git)) {
      # Looked for once: the search reads every module directory.
      $script:poshGitMissing = $true
      return
    }
  }

  # posh-git wants the command line up to the cursor, with the space after
  # the last word that PowerShell leaves off.
  $typed = $commandAst.ToString()
  $length = [Math]::Max(0, $cursorPosition - $commandAst.Extent.StartOffset)

  Expand-GitCommand $typed.PadRight($length).Substring(0, $length)
}
