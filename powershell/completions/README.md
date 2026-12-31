# PowerShell tab completion

The PowerShell side of [`config/completions`](../../config/completions),
which does the same for bash. [`startup/completions.ps1`][loader] loads these
in an interactive session, each only where its tool is on `PATH`, and binds
`Tab` to a menu of the choices.

| File | Completes | Kind |
|------|-----------|------|
| `gh.ps1` | `gh` | vendored: `gh completion -s powershell` |
| `docker.ps1` | `docker` | vendored: `docker completion powershell` |
| `ghx.ps1` | `ghx` | first-party |
| `proj.ps1` | `proj` | first-party |

## Vendored

A vendored file is the tool's own output, committed as it came. Loading a
file is far cheaper than running the tool at every shell start, which is why
bash vendors its completions too. The cost is staleness: the file describes
the version that wrote it. Both tools ask the installed binary for the
choices when `Tab` is pressed, so a new subcommand still completes; only a
change to the completion script itself needs a refresh.

Regenerate after an upgrade, from the repo root, in Git Bash:

```bash
gh completion -s powershell | tr -d '\r' > powershell/completions/gh.ps1
docker completion powershell | tr -d '\r' > powershell/completions/docker.ps1
```

`tr` removes the carriage returns the Windows builds write; `.ps1` files are
kept LF in this repo.

Never edit a vendored file: the next regeneration would undo it. The loader
runs each file as a private module, so its helper functions stay out of the
session without the file having to say so.

## First-party

`ghx` and `proj` are ours, so there is nothing to generate and they are
edited by hand. Each mirrors its bash counterpart in `config/completions`:

* `proj.ps1` offers the directories under `$PROJECTS_DIR`, and a nested
  project root by the start of its last component.
* `ghx.ps1` takes the scope word out of the command line and hands the rest
  to gh's completer, so it must load after `gh.ps1`. On the first word it
  adds the scope names and ghx's own options.

## Not here

* **git** has no PowerShell completion of its own.
* **npm**, **cargo** and **poetry** emit none for PowerShell.

[loader]: ../startup/completions.ps1
