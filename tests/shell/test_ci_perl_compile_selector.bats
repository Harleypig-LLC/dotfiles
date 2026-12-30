#!/usr/bin/env bats

# Guards the path selector that decides whether the required perl-compile
# job in tests.yml builds a real Perl. A selector that misses a toolchain
# path does not fail: the job skips the build and still reports green, so a
# regression here is invisible in CI. The regex is read out of the workflow
# itself, so these cases test what CI actually runs.

load ../helpers/common

setup() {
  load_bats_libs
  ROOT="$(dotfiles_root)"
}

#----------------------------------------------------------------------------
# Print the single-quoted ERE from the perl-compile job's change detection.
selector_regex() {
  awk '
    /^  perl-compile:/      { in_job = 1; next }
    in_job && /^  [^ ]/     { exit }
    in_job && /'"'"'\^\(/   {
      sub(/^[^'"'"']*'"'"'/, "")
      sub(/'"'"'.*$/, "")
      print
      exit
    }
  ' "$ROOT/.github/workflows/tests.yml"
}

#----------------------------------------------------------------------------
# Assert the selector does (want=match) or does not (want=skip) select path.
check_path() {
  local want=$1 path=$2 re

  re="$(selector_regex)"

  if grep -qE "$re" <<< "$path"; then
    [[ $want == match ]] || fail "selector wrongly matched: $path"

  else
    [[ $want == skip ]] || fail "selector missed: $path"
  fi
}

@test "the perl-compile selector regex can be found in tests.yml" {
  run selector_regex
  assert_success
  assert_output --regexp '^\^\(.*\)\$$'
}

@test "the selector matches every perl-toolchain file" {
  check_path match lib/version-managers/perl
  check_path match config/vmgr/perl
  check_path match config/shell-startup/perl
  check_path match tests/shell/test_integration_vmgr_perl.bats
  check_path match tests/helpers/common.bash
}

@test "the selector matches files under tests/docker/perl/" {
  check_path match tests/docker/perl/Dockerfile
  check_path match tests/docker/perl/some/nested/file
}

@test "the selector skips files outside the perl toolchain" {
  check_path skip tests/docker/vmgr/Dockerfile
  check_path skip tests/docker/perlish/Dockerfile
  check_path skip config/vmgr/python
  check_path skip lib/version-managers/perl.bak
  check_path skip docs/lib/version-managers/perl
  check_path skip README.md
}

#----------------------------------------------------------------------------
# Print the run: script of the job's change-detection step, dedented.
detect_script() {
  awk '
    /^  perl-compile:/                           { in_job = 1; next }
    in_job && /^      - name: Detect perl-tool/  { in_step = 1; next }
    in_step && /^        run: \|$/               { in_run = 1; next }
    in_run && /^ {0,9}[^ ]/                      { exit }
    in_run                                       { sub(/^ {10}/, ""); print }
  ' "$ROOT/.github/workflows/tests.yml"
}

#----------------------------------------------------------------------------
# Make a repo whose HEAD adds the named files on top of a base commit, and
# set BASE to that base.
make_change() {
  local f

  # A hook's GIT_DIR would point these commands at the real repository.
  # shellcheck disable=SC2046  # one variable name per word
  unset $(git rev-parse --local-env-vars)

  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q "$REPO"
  git -C "$REPO" config user.name test
  git -C "$REPO" config user.email test@example.com
  git -C "$REPO" config commit.gpgsign false
  git -C "$REPO" config core.hooksPath /dev/null
  git -C "$REPO" commit -q --allow-empty -m base
  BASE=$(git -C "$REPO" rev-parse HEAD)

  for f in "$@"; do
    mkdir -p "$REPO/$(dirname "$f")"
    echo x > "$REPO/$f"
  done

  git -C "$REPO" add -A
  git -C "$REPO" commit -q --allow-empty -m change
}

#----------------------------------------------------------------------------
# Run the step as Actions does (bash -e) against BASE_SHA=$1, then require
# the outcome $2: build or skip.
check_detect() {
  local base=$1 want=$2 out="$BATS_TEST_TMPDIR/output"

  detect_script > "$BATS_TEST_TMPDIR/detect"
  : > "$out"

  cd "$REPO" || return
  BASE_SHA=$base GITHUB_OUTPUT=$out run bash -e "$BATS_TEST_TMPDIR/detect"
  assert_success

  if [[ $want == build ]]; then
    assert_equal "$(< "$out")" "run=1"

  else
    assert_equal "$(< "$out")" ""
    assert_output --partial "skipping the Perl build"
  fi
}

@test "detection skips the build when nothing in the perl toolchain changed" {
  make_change README.md bin/foo
  check_detect "$BASE" skip
}

@test "detection builds when the perl toolchain changed" {
  make_change README.md config/vmgr/perl
  check_detect "$BASE" build
}

@test "detection builds when the diff fails (#710)" {
  make_change README.md
  check_detect 0000000000000000000000000000000000000001 build
  assert_output --partial "::warning::could not diff"
}

@test "detection builds when the change list is empty (#710)" {
  make_change
  check_detect "$BASE" build
}

@test "detection builds over 50 changed files, and not at 50 (#710)" {
  make_change docs/{1..50}
  check_detect "$BASE" skip

  rm -rf "$REPO"
  make_change docs/{1..51}
  check_detect "$BASE" build
}

@test "detection builds when there is no pull request base" {
  make_change README.md
  check_detect "" build
}
