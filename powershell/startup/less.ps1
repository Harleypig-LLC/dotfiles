# less setup, mirroring config/shell-startup/less. Environment only, so it
# is set for every session, not just an interactive one.

if (-not (Get-Command -Name less -CommandType Application -TotalCount 1 `
      -ErrorAction Ignore)) {
  return
}

# bash puts the history file under XDG_CACHE_HOME. Windows has no XDG, and
# there less keeps its own default.
if ($env:XDG_CACHE_HOME) {
  $env:LESSHISTFILE = [IO.Path]::Combine($env:XDG_CACHE_HOME, 'less', 'history')
}

# bash asks less whether it knows --incsearch before adding it. That starts
# a process at every shell start, so here it is assumed: less has had the
# option since version 581 (2021). An older less says so at every run.
$env:LESS = @(
  '--hilite-search'
  '--HILITE-UNREAD'
  '--ignore-case'
  '--LONG-PROMPT'
  '--no-init'
  '--quit-if-one-screen'
  '--RAW-CONTROL-CHARS'
  '--search-skip-screen'
  '--status-column'
  '--tabs=2'
  '--jump-target=3'
  '--QUIET'
  '--incsearch'
) -join ' '

# Colours for text that less shows as blinking, bold, standout, underlined
# or reversed, such as a man page. These are the escapes bin/ansi gives the
# bash module.
$env:LESS_TERMCAP_mb = "`e[91m"
$env:LESS_TERMCAP_md = "`e[95m"
$env:LESS_TERMCAP_me = "`e[0m"
$env:LESS_TERMCAP_so = "`e[93m"
$env:LESS_TERMCAP_se = "`e[0m"
$env:LESS_TERMCAP_us = "`e[92m"
$env:LESS_TERMCAP_ue = "`e[0m"
$env:LESS_TERMCAP_mr = "`e[7m"

# lesspipe.sh as the input filter where it is installed. The bash module's
# other branch evaluates shell code that lesspipe prints, which has no
# counterpart here.
if (Get-Command -Name lesspipe.sh -CommandType Application -TotalCount 1 `
    -ErrorAction Ignore) {
  $env:LESSOPEN = '|lesspipe.sh %s'
}
