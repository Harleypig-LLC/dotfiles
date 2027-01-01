# vim setup, mirroring config/shell-startup/vim: point vim at the dotvim
# checkout beside this one. Environment only, so it is set for every
# session.
#
# Unlike the bash module this does nothing where dotvim is not cloned: with
# VIMINIT naming a file that is not there, vim reports an error at every
# start.
#
# PROJECTS_DIR is empty when this checkout sits at the root of a filesystem,
# as it does in the test image.
if (-not $PROJECTS_DIR) {
  return
}

$dotvim = Join-Path -Path $PROJECTS_DIR -ChildPath 'dotvim'

if (-not (Test-Path -LiteralPath (Join-Path -Path $dotvim -ChildPath '.vimrc') `
      -PathType Leaf)) {
  return
}

$env:XDG_DOTVIM = $dotvim
# vim, not PowerShell, expands $XDG_DOTVIM.
$env:VIMINIT = 'source $XDG_DOTVIM/.vimrc'
$env:VIMCONFIG = Join-Path -Path $dotvim -ChildPath '.vim'

# CoC's data directory follows XDG_DATA_HOME, which Windows does not have;
# there CoC keeps its own default.
if ($env:XDG_DATA_HOME) {
  $env:COC_DATA_HOME = Join-Path -Path $env:XDG_DATA_HOME -ChildPath 'vim'
}
