#!/usr/bin/env bats

# Unit tests for config/shell-startup/010-general's sudo() wrapper: it echoes
# the expanded command and runs it through the real sudo once, with no
# separate `sudo -v` validate step. `sudo -v` prompts unless every matching
# sudoers rule is NOPASSWD, so it made a NOPASSWD user type a password on
# every call. The function is extracted and eval'd in isolation, as in
# test_shell_startup_git, because 010-general has many unrelated side
# effects. `command sudo` skips the function and resolves through PATH, so a
# stub sudo first on PATH records every real call.

load ../helpers/common

# --separate-stderr (the #763 leading-flag test) needs bats 1.5.
bats_require_minimum_version 1.5.0

setup() {
  load_bats_libs
  eval "$(source_funcs "$(dotfiles_root)/config/shell-startup/010-general" sudo)"

  BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$BIN"
  make_stub "$BIN" sudo 0
  PATH="$BIN:$PATH"
}

@test "sudo wrapper runs the command once and never validates with -v" {
  run sudo true

  assert_success
  assert_output 'Executing: sudo true'
  assert_equal "$(cat "$BIN/sudo.args")" true
}

@test "sudo wrapper passes the real command's exit status through" {
  make_stub "$BIN" sudo 3

  run sudo false

  assert_failure 3
  assert_equal "$(cat "$BIN/sudo.args")" false
}

# #763 - type read a leading flag as its own option and printed
# "type: -n: invalid option" to stderr before the command ran.
@test "sudo wrapper writes nothing to stderr when the first argument is a flag" {
  run --separate-stderr sudo -n true

  assert_success
  assert_output 'Executing: sudo -n true'
  assert_equal "$stderr" ''
  assert_equal "$(cat "$BIN/sudo.args")" '-n true'
}

# #765 - the alias was defined and used on one line of the bash -c payload,
# and bash expands aliases as it reads a line, so the command was not found.
# The stub runs the payload without startup files, so only the payload itself
# can define the alias. setsid detaches it from any terminal: an interactive
# bash stops until it is in the foreground, which hangs `timeout bats ...`.
stub_sudo_running_bash() {
  # shellcheck disable=SC2016  # $@ expands when the stub runs
  make_script_stub "$BIN" sudo \
    'exec setsid --wait bash --norc --noprofile "${@:2}"'

  # type -t reports an alias only while alias expansion is on, as it is in the
  # interactive shells the wrapper serves.
  shopt -s expand_aliases
}

@test "sudo wrapper expands an alias and keeps its arguments intact" {
  stub_sudo_running_bash
  alias zzgreet='printf "<%s>\n" hello'

  run --separate-stderr sudo zzgreet a 'b  c'

  assert_success
  assert_line '<hello>'
  assert_line '<a>'
  assert_line '<b  c>'
}

@test "sudo wrapper passes an aliased command's exit status through" {
  stub_sudo_running_bash
  alias zzfail='(exit 3)'

  run --separate-stderr sudo zzfail

  assert_failure 3
}
