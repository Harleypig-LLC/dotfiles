# proj: jump to a project directory under $PROJECTS_DIR. A function, not a
# script in powershell/bin, because only the caller's own session can change
# its location. Port of bin/proj plus the proj() wrapper in
# config/shell-startup/010-general.

if (-not $DOTFILES_INTERACTIVE) {
    return
}

#-----------------------------------------------------------------------------
# No param block: an advanced function, or one with a named parameter, would
# take claude's own -p, -d, -v and the like for itself instead of passing them
# on.

function Global:proj {
    <#
    .SYNOPSIS
    Changes to a project directory, or runs claude in one.

    .DESCRIPTION
    proj [name [-c|--claude [claude args...]]]

    With no name, goes to $PROJECTS_DIR. With a name, goes to
    $PROJECTS_DIR/<name> if it exists; if not, asks whether to create it (1),
    go to $PROJECTS_DIR instead (2), or cancel (3). Any other answer asks
    again; end of input cancels.

    With -c or --claude after the name, runs claude in the project instead,
    passing every later argument to claude, and leaves the session where it
    was. For a missing project, claude runs only after choice 1; choice 2
    outputs $PROJECTS_DIR.

    If the project root holds a .proj file, each non-blank line is a
    directory added with --add-dir, and
    CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1 is set for that run. Only
    $VAR and ${VAR} are expanded in .proj, from environment variables;
    relative paths resolve against the project root. An unset variable or a
    missing directory is an error and claude is not run.

    Any other argument after the name is ignored with a warning.

    PowerShell itself drops a bare -- and splits -x:y before proj sees them;
    quote such an argument to pass it on: proj name -c mcp add srv '--' cmd

    .EXAMPLE
    proj dotfiles -c --continue
    Runs `claude --continue` in $PROJECTS_DIR/dotfiles.
    #>

    # Returns the --add-dir arguments for a .proj file, or $null after
    # reporting an error. Nothing is evaluated: a .proj comes from a repo, so
    # $(...) and backticks must stay literal.
    function Get-AddDirArgument {
        param ([string]$ProjFile)

        $variable = '\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))'
        $root = Split-Path -Parent $ProjFile
        $addDirs = [Collections.Generic.List[string]]::new()

        foreach ($line in Get-Content -LiteralPath $ProjFile -Encoding utf8) {
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }

            $dir = ''
            $end = 0

            foreach ($match in [regex]::Matches($line, $variable)) {
                $name = $match.Groups[1].Value + $match.Groups[2].Value
                $value = [Environment]::GetEnvironmentVariable($name)

                if ($null -eq $value) {
                    Write-Error "proj: .proj: variable '$name' is not set"
                    return $null
                }

                $dir += $line.Substring($end, $match.Index - $end) + $value
                $end = $match.Index + $match.Length
            }

            $dir += $line.Substring($end)

            if (-not [IO.Path]::IsPathRooted($dir)) {
                $dir = Join-Path -Path $root -ChildPath $dir
            }

            if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
                Write-Error "proj: .proj: no such directory: $dir"
                return $null
            }

            $addDirs.Add('--add-dir')
            $addDirs.Add($dir)
        }

        # The comma keeps an empty list from unrolling to $null.
        return , $addDirs.ToArray()
    }

    function Invoke-ProjectClaude {
        param ([string]$Path, [string[]]$ClaudeArgs)

        $projFile = Join-Path -Path $Path -ChildPath '.proj'
        $isGroup = Test-Path -LiteralPath $projFile -PathType Leaf
        $addDirs = @()

        if ($isGroup) {
            $addDirs = Get-AddDirArgument -ProjFile $projFile

            if ($null -eq $addDirs) {
                return
            }
        }

        $savedClaudeMd = $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD
        Push-Location -LiteralPath $Path -ErrorAction Stop

        try {
            if ($isGroup) {
                $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD = '1'
            }

            & claude @addDirs @ClaudeArgs
        } finally {
            $env:CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD = $savedClaudeMd
            Pop-Location
        }
    }

    # PowerShell parses a bare a,b as an array; claude is owed the text typed.
    $words = @(foreach ($arg in $args) { $arg -join ',' })
    $name = $words | Select-Object -First 1
    $rest = @($words | Select-Object -Skip 1)

    if ($name -like '-*') {
        Write-Error "proj: unknown option: $name"
        return
    }

    if (-not $env:PROJECTS_DIR) {
        Write-Error 'proj: PROJECTS_DIR is not set'
        return
    }

    if (-not $name) {
        Set-Location -LiteralPath $env:PROJECTS_DIR
        return
    }

    $claude = $rest.Count -gt 0 -and $rest[0] -cin '-c', '--claude'

    if ($claude) {
        $rest = @($rest | Select-Object -Skip 1)
    } elseif ($rest.Count -gt 0) {
        Write-Warning "proj: ignoring extra arguments: $rest"
    }

    $target = Join-Path -Path $env:PROJECTS_DIR -ChildPath $name

    if (-not (Test-Path -LiteralPath $target -PathType Container)) {
        Write-Host "1) Create $target"
        Write-Host "2) Go to $env:PROJECTS_DIR"
        Write-Host '3) Cancel'

        do {
            $choice = Read-Host -Prompt "'$name' not found. Choose"

            # $null is end of input; looping on it would never end.
            if ($null -eq $choice -or $choice -eq '3') {
                return
            }
        } until ($choice -in '1', '2')

        if ($choice -eq '2') {
            if ($claude) {
                return $env:PROJECTS_DIR
            }

            Set-Location -LiteralPath $env:PROJECTS_DIR
            return
        }

        New-Item -ItemType Directory -Path $target -Force | Out-Null
    }

    if ($claude) {
        Invoke-ProjectClaude -Path $target -ClaudeArgs $rest
        return
    }

    Set-Location -LiteralPath $target
}
