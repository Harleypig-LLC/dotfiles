# Tab completion for proj (powershell/startup/proj.ps1). First-party, like
# config/completions/proj for bash, which it mirrors: there is no generator
# to vendor output from, so it is edited by hand.
#
# Completes the first argument with directory names under $PROJECTS_DIR,
# nested ones included (name1/name2). A word with no separator also matches
# nested project roots by the start of their last component, so
# 'proj spot<Tab>' can become 'proj group/spotlight/'. Every choice ends in
# '/', so a second Tab goes on into the directory.

# Each project root under Directory, relative to Root, descending through
# plain directories (groups) to depth 3. The same walk as list_roots in
# bin/proj.
function Get-ProjRoot {
  [OutputType([string])]
  param ([string]$Root, [string]$Directory, [int]$Depth = 1)

  foreach ($d in Get-ChildItem -LiteralPath $Directory -Directory -ErrorAction Ignore) {
    $git = Join-Path -Path $d.FullName -ChildPath '.git'

    if (Test-Path -LiteralPath $git -PathType Container) {
      [IO.Path]::GetRelativePath($Root, $d.FullName) -replace '\\', '/'
    } elseif (-not (Test-Path -LiteralPath $git) -and $Depth -lt 3) {
      Get-ProjRoot -Root $Root -Directory $d.FullName -Depth ($Depth + 1)
    }
  }
}

# The choices for Word: project paths relative to $PROJECTS_DIR, each with a
# trailing '/', sorted, none twice.
function Get-ProjCompletion {
  [OutputType([string])]
  param ([string]$Word)

  $root = $env:PROJECTS_DIR
  if (-not $root -or -not (Test-Path -LiteralPath $root -PathType Container)) {
    return
  }

  $word = $Word -replace '\\', '/'
  $slash = $word.LastIndexOf('/')
  $parent = if ($slash -ge 0) { $word.Substring(0, $slash + 1) } else { '' }
  $leaf = $word.Substring($slash + 1)
  $found = [Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

  $directory = [IO.Path]::Combine($root, $parent)
  foreach ($d in Get-ChildItem -LiteralPath $directory -Directory -Force -ErrorAction Ignore) {
    if ($d.Name -ne '.git' -and $d.Name -like "$([WildcardPattern]::Escape($leaf))*") {
      $found.Add("$parent$($d.Name)/") | Out-Null
    }
  }

  if ($word -and $slash -lt 0) {
    foreach ($r in Get-ProjRoot -Root $root -Directory $root) {
      if ($r.Contains('/') -and ($r -split '/')[-1] -like "$([WildcardPattern]::Escape($word))*") {
        $found.Add("$r/") | Out-Null
      }
    }
  }

  $found
}

Register-ArgumentCompleter -Native -CommandName proj -ScriptBlock {
  param ($wordToComplete, $commandAst, $cursorPosition)

  # Only the project name is completed, and it is the first argument: the
  # command line up to the cursor is the command and at most one word. A
  # cursor past the text means a space was typed after the last word.
  $typed = $commandAst.ToString()
  $length = [Math]::Max(0, $cursorPosition - $commandAst.Extent.StartOffset)
  $before = $typed.PadRight($length).Substring(0, $length)

  # Nothing returned leaves PowerShell to complete file names, which suits
  # the arguments that follow -c.
  if ($before -notmatch '^\S+\s+\S*$') {
    return
  }

  foreach ($choice in Get-ProjCompletion -Word $wordToComplete) {
    [Management.Automation.CompletionResult]::new($choice, $choice, 'ParameterValue', $choice)
  }
}
