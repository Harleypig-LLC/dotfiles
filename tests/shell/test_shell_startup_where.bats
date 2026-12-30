#!/usr/bin/env bats

# Tests for config/shell-startup/where: the `where` function, which says how
# each name resolves (keyword / builtin / file / function / alias) and where a
# function or alias is defined.
#
# Each test sources the real module in an interactive bash (`bash -i -c`), as
# the shell does at login, so the interactive guard is exercised and the
# function sees the shell's own functions and aliases. HOME and DOTFILES point
# at throwaway directories so the alias search reads only what a test wrote;
# /etc is still searched, so test aliases carry names no system file uses.

bats_require_minimum_version 1.5.0

load ../helpers/common

setup() {
  load_bats_libs

  MODULE="$(dotfiles_root)/config/shell-startup/where"
  FAKE_HOME="$BATS_TEST_TMPDIR/home"
  FAKE_DF="$BATS_TEST_TMPDIR/df"
  mkdir -p "$FAKE_HOME" "$FAKE_DF/config/shell-startup"
}

# Run CODE in an interactive bash with the module sourced. stderr is kept
# apart because a bash -i without a terminal warns about job control there.
where_shell() {
  run --separate-stderr env HOME="$FAKE_HOME" DOTFILES="$FAKE_DF" \
    bash --norc --noprofile -i -c "source '$MODULE'; $1" < /dev/null
}

#-----------------------------------------------------------------------------
# Keywords, builtins, files

@test "where reports a shell keyword" {
  where_shell 'where if'
  assert_success
  assert_output 'if:keyword'
}

@test "where reports a builtin" {
  where_shell 'where cd'
  assert_success
  assert_output 'cd:builtin'
}

@test "where reports a file command with its path" {
  where_shell 'where ls'
  assert_success
  assert_output "ls:file:$(type -p ls)"
}

@test "where reports a missing command" {
  where_shell 'where __no_such_cmd_xyz__'
  assert_success
  assert_output '__no_such_cmd_xyz__ is not found'
}

@test "where handles several names at once, in order" {
  where_shell 'where if cd __no_such_cmd_xyz__'
  assert_success
  assert_line --index 0 'if:keyword'
  assert_line --index 1 'cd:builtin'
  assert_line --index 2 '__no_such_cmd_xyz__ is not found'
}

@test "where with no arguments prints nothing and succeeds" {
  where_shell 'where'
  assert_success
  assert_output ''
}

# Regression: `type -t` read a name starting with - as an option, so every
# such name was "not found". One name per kind of lookup.
@test "where resolves names that start with a dash" {
  local bin="$BATS_TEST_TMPDIR/bin" file="$BATS_TEST_TMPDIR/funcs.sh"
  mkdir -p "$bin"
  printf '#!/bin/sh\n' > "$bin/-whcmd"
  chmod +x "$bin/-whcmd"
  printf -- '-whfunc() {\n  :\n}\n' > "$file"
  printf 'alias -- -whdash=true\n' > "$FAKE_DF/config/shell-startup/mod"

  where_shell "PATH=\"$bin:\$PATH\"; source '$file'; alias -- -whdash=true
    where -whcmd -whfunc -whdash -whnone"
  assert_success
  assert_line --index 0 "-whcmd:file:$bin/-whcmd"
  assert_line --index 1 "-whfunc:function:1:$file"
  assert_line --index 2 "-whdash:alias:1:$FAKE_DF/config/shell-startup/mod"
  assert_line --index 3 '-whnone is not found'
}

#-----------------------------------------------------------------------------
# Functions

@test "where locates a function to the file and line that define it" {
  local file="$BATS_TEST_TMPDIR/funcs.sh"
  printf '# helpers\n\nwhfunc() {\n  :\n}\n' > "$file"

  where_shell "source '$file'; where whfunc"
  assert_success
  assert_output "whfunc:function:3:$file"
}

# Regression: the source path was taken as the text after the last space of
# `declare -F`'s output, so a path with a space in it lost its head.
@test "where locates a function defined in a path with a space" {
  local file="$BATS_TEST_TMPDIR/dir with space/funcs.sh"
  mkdir -p "${file%/*}"
  printf 'whfunc() {\n  :\n}\n' > "$file"

  where_shell "source '$file'; where whfunc"
  assert_success
  assert_output "whfunc:function:1:$file"
}

# Regression: a function not read from a file reports a pseudo-source ($0
# under bash -c, "main" at the prompt), which was printed as a path in $PWD.
@test "a function defined in the shell itself has no location" {
  where_shell 'whfunc() { :; }; eval "whfunc2() { :; }"; where whfunc whfunc2'
  assert_success
  assert_line --index 0 'whfunc:function'
  assert_line --index 1 'whfunc2:function'
}

@test "a function typed at an interactive prompt has no location" {
  run --separate-stderr env HOME="$FAKE_HOME" DOTFILES="$FAKE_DF" \
    bash --norc --noprofile -i <<< "source '$MODULE'
whfunc() { :; }
where whfunc"

  assert_success
  assert_output 'whfunc:function'
}

# Regression: bash records the path as it was given to `source`, so a
# relative one was resolved against the directory `where` ran in. The decoy is
# a file of the same name there, which passed the existence check.
@test "a function sourced by a relative path has no location" {
  local rel="$BATS_TEST_TMPDIR/rel"
  mkdir -p "$rel/sub"
  printf 'whrel() {\n  :\n}\n' > "$rel/lib.sh"
  printf '# decoy\n' > "$rel/sub/lib.sh"

  where_shell "cd '$rel'; source ./lib.sh; cd sub; where whrel"
  assert_success
  assert_output 'whrel:function'
}

#-----------------------------------------------------------------------------
# Aliases

@test "where locates an alias defined in the dotfiles shell modules" {
  printf '# a shell module\nalias whtest=%s\n' "'echo hi'" \
    > "$FAKE_DF/config/shell-startup/mymod"

  where_shell "alias whtest='echo hi'; where whtest"
  assert_success
  assert_output "whtest:alias:2:$FAKE_DF/config/shell-startup/mymod"
}

# Regression: an alias found in no searched file printed nothing at all.
@test "an alias defined nowhere searchable still gets a line" {
  where_shell "alias whnowhere='true'; where whnowhere"
  assert_success
  assert_output 'whnowhere:alias'
}

# Regression: every grep match was collected but only the first was printed.
@test "an alias defined in two searched files gets a line for each" {
  printf 'alias whtwice=true\n' > "$FAKE_DF/config/shell-startup/mod1"
  printf '\nalias whtwice=false\n' > "$FAKE_DF/config/shell-startup/mod2"

  where_shell "alias whtwice=true; where whtwice"
  assert_success
  assert_equal "${#lines[@]}" 2
  assert_line "whtwice:alias:1:$FAKE_DF/config/shell-startup/mod1"
  assert_line "whtwice:alias:2:$FAKE_DF/config/shell-startup/mod2"
}

# Regression: ~/.bashrc linked to $DOTFILES/shell-startup put the same
# definition on two search paths, and it was reported once for each.
@test "a definition reached through a link is reported once" {
  printf 'alias whlinked=true\n' > "$FAKE_DF/shell-startup"
  ln -s "$FAKE_DF/shell-startup" "$FAKE_HOME/.bashrc"

  where_shell "alias whlinked=true; where whlinked"
  assert_success
  assert_output "whlinked:alias:1:$FAKE_DF/shell-startup"
}

@test "an alias name is matched literally, not as a regex" {
  printf 'alias whXY=1\nalias wh..=2\n' > "$FAKE_DF/config/shell-startup/mod"

  where_shell "alias wh..=2; where wh.."
  assert_success
  assert_output "wh..:alias:2:$FAKE_DF/config/shell-startup/mod"
}

@test "a commented-out alias definition is not reported" {
  cat > "$FAKE_DF/config/shell-startup/mod" << 'EOT'
# alias whcomment=1
  #alias whcomment=2
true # alias whcomment=3
alias whother=1 # whcomment=4
true;# "quoted" alias whcomment=5
EOT

  where_shell "alias whcomment=true; where whcomment"
  assert_success
  assert_output 'whcomment:alias'
}

@test "an indented, chained or -- alias definition is located" {
  cat > "$FAKE_DF/config/shell-startup/mod" << 'EOT'
  alias whform=1
true; alias whform=2
alias -- whform=3
EOT

  where_shell "alias whform=true; where whform"
  assert_success
  assert_output "whform:alias:1:$FAKE_DF/config/shell-startup/mod
whform:alias:2:$FAKE_DF/config/shell-startup/mod
whform:alias:3:$FAKE_DF/config/shell-startup/mod"
}

# Regression: only the first alias on a line was located.
@test "an alias defined after others on one line is located" {
  cat > "$FAKE_DF/config/shell-startup/mod" << 'EOT'
alias wha=1 whmany=2
alias wha='a b' whb="c \" # d" whc=e\ f whmany=2
alias wha=1; whmany=2
echo an alias for whmany=2
EOT

  where_shell "alias whmany=2; where whmany"
  assert_success
  assert_output "whmany:alias:1:$FAKE_DF/config/shell-startup/mod
whmany:alias:2:$FAKE_DF/config/shell-startup/mod"
}

# Regression: any # earlier on the line was taken for the start of a comment.
@test "an alias after a # that starts no comment is located" {
  cat > "$FAKE_DF/config/shell-startup/mod" << 'EOT'
((${#x})) && alias whhash=1
x='# a'; alias whhash=2
x=" # b"; alias whhash=3
x=\#; alias whhash=4
EOT

  where_shell "alias whhash=true; where whhash"
  assert_success
  assert_output "whhash:alias:1:$FAKE_DF/config/shell-startup/mod
whhash:alias:2:$FAKE_DF/config/shell-startup/mod
whhash:alias:3:$FAKE_DF/config/shell-startup/mod
whhash:alias:4:$FAKE_DF/config/shell-startup/mod"
}

# Regression: grep's file:line:text output was split at the first colon.
@test "an alias in a path with a colon is located" {
  local df="$BATS_TEST_TMPDIR/d:f"
  mkdir -p "$df/config/shell-startup"
  printf '\nalias whcolon=true\n' > "$df/config/shell-startup/mod"

  where_shell "alias whcolon=true; DOTFILES='$df'; where whcolon"
  assert_success
  assert_output "whcolon:alias:2:$df/config/shell-startup/mod"
}

@test "the shell history is not searched for an alias" {
  printf 'alias whhist=true\n' > "$FAKE_HOME/.bash_history"

  where_shell "alias whhist=true; where whhist"
  assert_success
  assert_output 'whhist:alias'
}

#-----------------------------------------------------------------------------
# The calling shell

# Regression: the function's working variables were not local, so each call
# left them behind in the interactive shell.
@test "a call leaves no variables behind in the calling shell" {
  printf 'alias whleak=true\n' > "$FAKE_DF/config/shell-startup/mod"
  printf 'whfunc() {\n  :\n}\n' > "$BATS_TEST_TMPDIR/funcs.sh"

  where_shell "source '$BATS_TEST_TMPDIR/funcs.sh'; alias whleak=true
    before=; before=\$(compgen -v)
    where whfunc whleak ls if cd nosuch > /dev/null
    comm -13 <(printf '%s\n' \"\$before\") <(compgen -v)"

  assert_success
  assert_output ''
}

@test "a call leaves extdebug off when it was off" {
  printf 'whfunc() {\n  :\n}\n' > "$BATS_TEST_TMPDIR/funcs.sh"

  where_shell "source '$BATS_TEST_TMPDIR/funcs.sh'; shopt -u extdebug
    where whfunc > /dev/null; shopt extdebug"
  assert_output --regexp '^extdebug[[:space:]]+off$'
}

@test "a call leaves extdebug on when it was on" {
  printf 'whfunc() {\n  :\n}\n' > "$BATS_TEST_TMPDIR/funcs.sh"

  where_shell "source '$BATS_TEST_TMPDIR/funcs.sh'; shopt -s extdebug
    where whfunc > /dev/null; shopt extdebug"
  assert_output --regexp '^extdebug[[:space:]]+on$'
}

# Regression: under set -u, reading an unset array element or an unset
# DOTFILES ended the call. The trailing echo proves the line ran to its end.
@test "where works in a shell with set -u" {
  printf 'alias whnounset=true\n' > "$FAKE_HOME/.bashrc"

  where_shell "alias whnounset=true; unset DOTFILES; set -u
    where whnounset; echo done"
  assert_success
  assert_output "whnounset:alias:1:$FAKE_HOME/.bashrc
done"
}

# Regression: the fake HOME has no ~/.bash*, so that search pattern matches
# nothing, which under failglob aborted the command line.
@test "where works in a shell with failglob, and leaves it on" {
  printf 'alias whfailglob=true\n' > "$FAKE_HOME/.profile"

  where_shell "alias whfailglob=true; shopt -s failglob
    where whfailglob; shopt failglob"
  assert_success
  assert_line --index 0 "whfailglob:alias:1:$FAKE_HOME/.profile"
  assert_line --index 1 --regexp '^failglob[[:space:]]+on$'
}

# Regression: 010-general aliases grep, and an alias in effect when the module
# is read becomes part of the function. Source it again under a broken one.
@test "a grep alias in the calling shell does not reach the search" {
  printf 'alias whgrep=true\n' > "$FAKE_DF/config/shell-startup/mod"

  where_shell "alias grep=false whgrep=true; source '$MODULE'; where whgrep"
  assert_success
  assert_output "whgrep:alias:1:$FAKE_DF/config/shell-startup/mod"
}

@test "the module defines nothing in a non-interactive shell" {
  run bash --norc --noprofile -c \
    "source '$MODULE'; declare -F where || echo undefined"
  assert_success
  assert_output 'undefined'
}
