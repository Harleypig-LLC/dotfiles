# Tab completion for ghx (powershell/bin/ghx.ps1): gh under a per-scope
# credential. First-party, like config/completions/ghx for bash, which it
# mirrors, so it is edited by hand.
#
# ghx takes an optional scope word ahead of gh's own arguments. gh's
# completion knows nothing of it, so the scope word is taken out of the
# command line, the command renamed gh, and that line handed to whatever
# completes gh (completions/gh.ps1, which the loader loads first). On the
# first word ghx offers more than gh does: the scope names and its own
# options.

# The configured scopes. The token directory is the registry: a file there
# is a scope and a symlink a short alias. Names only; no file is read.
function Get-GhxScope {
  [OutputType([string])]
  param ()

  $projects = $env:PROJECTS_DIR
  if (-not $projects) {
    $dotfiles = if ($env:DOTFILES) { $env:DOTFILES } else { Join-Path $HOME 'projects/dotfiles' }
    $projects = Split-Path -Parent $dotfiles
  }

  $tokens = Join-Path -Path $projects -ChildPath 'private_dotfiles/github/tokens'
  Get-ChildItem -LiteralPath $tokens -Force -ErrorAction Ignore | ForEach-Object { $_.Name }
}

# The gh command line that Line, a ghx command line up to the cursor, stands
# for: the command renamed, and the scope word, when the first word is one
# and another follows it, removed.
function ConvertTo-GhLine {
  [OutputType([string])]
  param ([string]$Line, [string[]]$Scope)

  if ($Line -match '^\S+\s+(?<scope>\S+)\s+(?<rest>.*)$' -and $Matches['scope'] -in $Scope) {
    return "gh $($Matches['rest'])"
  }

  $Line -replace '^\S+', 'gh'
}

Register-ArgumentCompleter -Native -CommandName ghx -ScriptBlock {
  param ($wordToComplete, $commandAst, $cursorPosition)

  $typed = $commandAst.ToString()
  $length = [Math]::Max(0, $cursorPosition - $commandAst.Extent.StartOffset)
  # A cursor past the text means a space was typed after the last word.
  $before = $typed.PadRight($length).Substring(0, $length)

  $scopes = @(Get-GhxScope)
  $ghLine = ConvertTo-GhLine -Line $before -Scope $scopes

  # Whatever completes gh answers for the rewritten line.
  $fromGh = @([Management.Automation.CommandCompletion]::CompleteInput($ghLine, $ghLine.Length, $null).CompletionMatches)
  $fromGh

  # More on the first word only: the line is the command and one word.
  if ($before -notmatch '^\S+\s+\S*$') {
    return
  }

  $extra = if ($wordToComplete -like '-*') { '--help', '--list' } else { $scopes }
  $offered = @($fromGh | ForEach-Object { $_.CompletionText.Trim() })

  foreach ($choice in $extra) {
    if ($choice -like "$([WildcardPattern]::Escape($wordToComplete))*" -and $choice -notin $offered) {
      [Management.Automation.CompletionResult]::new($choice, $choice, 'ParameterValue', $choice)
    }
  }
}
