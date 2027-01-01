# Powershell Setup and Configuration

This was developed using Powershell 7+.

## Two editions

Windows has two PowerShells, and they share nothing: not a profile, not
user-installed modules, not the PSReadLine version.

* **pwsh 7** (`pwsh.exe`, edition `Core`) is installed separately and is the
  shell this setup is for. Its profile loads [`ps-startup.ps1`][startup]: the
  prompt, aliases, PSReadLine settings and everything in `startup/`.
* **Windows PowerShell 5.1** (`powershell.exe`, edition `Desktop`) ships with
  Windows, and Windows and other tools run it. It is treated like a distro's
  system python: left working, and nothing is built on it. Its profile loads
  [`ps-startup-system.ps1`][system], which sets `DOTFILES`, `PROJECTS_DIR`
  and `~/.local/bin` on `PATH`, and nothing else.

The two are kept apart by construction. `ps-startup-system.ps1` is one file,
complete in itself: it never loads another file, so nothing added to the
pwsh 7 setup can reach 5.1. `ps-startup.ps1`, for its part, stops with a
warning if 5.1 ever loads it. The scripts in `bin/` require pwsh 7 and are
not on the 5.1 `PATH`.

`$PSVersionTable.PSEdition` says which one a session is.

[`ps-profile.ps1`](ps-profile.ps1) wires both profiles. Each edition reads its
own `profile.ps1`, under `Documents\PowerShell` and
`Documents\WindowsPowerShell`; the script writes the right startup line into
each, and repairs a profile that names another checkout or a file that is
gone. It is safe to run again at any time, `-WhatIf` shows what it would
change, and `install-prereqs` runs it as one of the dotfiles steps.

[startup]: ../ps-startup.ps1
[system]: ../ps-startup-system.ps1

## Tab completion

`gh`, `docker`, `git`, `ghx` and `proj` complete with `Tab`, which lists the choices
as a menu. The completers and how to regenerate the vendored ones are in
[`completions/`](completions/README.md).

## Windows prerequisites: `install-prereqs`

Run this first on a fresh Windows machine, before the profile is wired. It
checks, and installs where needed, the packages a repo or a host needs:

```powershell
install-prereqs dotagents   # one repo's needs, on whatever machine
install-prereqs sweetums    # a host: its repos' lists plus its own extras
install-prereqs             # the repo the current directory is in
```

`install-prereqs` is [`bin/Install-Prereqs.ps1`][script], found by name
because `ps-startup.ps1` puts this `bin` directory on `PATH`. Before the
profile is wired, run it by its path:
`pwsh -File powershell\bin\Install-Prereqs.ps1 <name>`.

* `-WhatIf` reports what would change, without changing anything.
* `-Host` or `-Repo` settles a name that is both a host and a repo.
* Everything that needs admin runs in one elevated window, behind one UAC
  prompt, and only when something needs it.
* Each item reports `ok`, `fixed`, `would fix`, `skipped`,
  `FAILED: <reason>` or `PENDING: <action>`; the script exits 1 on any
  `FAILED` or `PENDING`.

The packages are not in the script. They are in JSON lists, checked against
[`win-prereqs.schema.json`][schema] before anything runs:

* `<repo>/win-prereqs.json`: a repo's own Windows needs. It stands alone,
  independent of any host. This repo's is [`win-prereqs.json`][own].
* `hosts/win-<hostname>.json`: `{ "repos": [...], "packages": [...] }`, the
  repos' lists plus packages for that host only, as in
  [`hosts/win-sweetums.json`][sweetums].

A host name wins if `hosts/win-<name>.json` exists; otherwise a repo of that
name under `$PROJECTS_DIR` (or, when it is unset, the parent of this
checkout) with a `win-prereqs.json`. The `win-` prefix keeps these apart
from the bash/Linux setup.

Each package has a `name`, a `why` (evidence of use: a file and a string
quoted from it in backticks, ``file:`text` ``, rather than a line number that
drifts), and an ordered `install` list of manager specs: `choco`, `winget`,
`npm`, `pip` (into the Python `python3` runs), `uv` (uv tool) or `psgallery`.
A spec may pin a `version`; an npm spec may name a GitHub `source`. Managers
are tried in order; installed by any tool counts as ok; nothing is
uninstalled, and nothing is upgraded unless a pin differs. A `checkOnly` entry
(git) is only looked for. Chocolatey itself is bootstrapped if it is missing.

When dotfiles is part of the target, four built-in steps run as well: the
`~\.local\bin\python3.exe` link to the newest Python, ahead of WindowsApps in
the User `PATH`; `MSYS=winsymlinks:nativestrict`; each PowerShell edition's
profile pointed at this checkout (see *Two editions*); and removing repeated
entries, and those whose directory is missing, from the User and the Machine
`PATH` (the Machine one in the elevated window).

[script]: bin/Install-Prereqs.ps1
[schema]: win-prereqs.schema.json
[own]: ../win-prereqs.json
[sweetums]: ../hosts/win-sweetums.json

## First Steps

I am assuming `git` and `powershell 7+` have been installed and that the
repositories (currently dotfiles, dotvim, and private_dotfiles) have been cloned
in the appropriate locations.

* Wire the profiles of both editions with the `ps-profile.ps1` script:
  `pwsh -File powershell\ps-profile.ps1`. Use `-h` for details. Running
  `install-prereqs` for dotfiles does this too.

* Update your modules and scripts. See `Update-All -h` for details.

* Set the execution policy to `RemoteSigned` (unless you have a different use
  case, in which case you'll know what you need to do).

  Run `Elevate Set-ExecutionPolicy RemoteSigned`. `Elevate` is a script in the
  bin directory this document is stored in. If the command fails, its
  elevated window stays open, with the output readable, until you press
  Enter.

* Install the modules listed in `ps-packages.txt` in this directory.
