# Tab completion, the PowerShell side of config/completions and the
# completion settings in config/readline/inputrc. The completers themselves
# are in powershell/completions; see the README there.

if (-not $DOTFILES_INTERACTIVE) {
  return
}

# Tab lists every choice as a menu to move through, the counterpart of
# inputrc's show-all-if-ambiguous. Bound when inserting only: in vi command
# mode Tab is not a completion key.
if (Get-Command Set-PSReadLineKeyHandler -ErrorAction SilentlyContinue) {
  Set-PSReadLineKeyHandler -Chord Tab -Function MenuComplete
}

# Each completer runs as a module of its own, not dot-sourced: this file is
# dot-sourced inside ps-startup.ps1's loader function, where a completer's
# helper functions would be gone by the time Tab is pressed. The completer
# it registers keeps its module, and so its helpers, alive; the module is
# never imported, so the helpers stay out of the session's own commands.
#
# A tool's completer loads only where the tool is on PATH, in this order:
# ghx hands its command line to gh's completer, so gh comes first.
# load-time only
function Import-Completer {
  param ([string]$Name, [string]$Command = $Name)

  if ($Command -and -not (Get-Command -Name $Command -ErrorAction Ignore)) {
    return
  }

  $file = [IO.Path]::Combine($DOTFILES, 'powershell', 'completions', "$Name.ps1")

  if (Test-Path -LiteralPath $file -PathType Leaf) {
    # Exporting nothing is what keeps the helpers private; the vendored
    # files cannot say so themselves.
    $body = [scriptblock]::Create(
      (Get-Content -LiteralPath $file -Raw) +
      "`nExport-ModuleMember -Function @()")
    New-Module -Name "dotfiles.completion.$Name" -ScriptBlock $body |
      Out-Null
  }
}

Import-Completer -Name gh
Import-Completer -Name docker
Import-Completer -Name git
Import-Completer -Name ghx -Command gh
Import-Completer -Name proj -Command ''
