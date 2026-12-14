#!/usr/bin/env bats
# UC-BASH-01 positive + UC-BASH-N1 negatives, contract per docs CLI section.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CTL="$ROOT/bin/bashctl"
}

@test "version prints the template name and exits 0" {
  run "$CTL" version
  [ "$status" -eq 0 ]
  [ "$output" = "bash-template 0.1.0" ]
}

@test "greet plain name" {
  run "$CTL" greet --name Ada
  [ "$status" -eq 0 ]
  [ "$output" = "Hello, Ada!" ]
}

@test "greet trims surrounding whitespace" {
  run "$CTL" greet --name "  Ada  "
  [ "$status" -eq 0 ]
  [ "$output" = "Hello, Ada!" ]
}

@test "greet accepts --name=value form" {
  run "$CTL" greet --name=Ada
  [ "$status" -eq 0 ]
  [ "$output" = "Hello, Ada!" ]
}

@test "help exits 0 and prints usage" {
  run "$CTL" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"usage: bashctl"* ]]
}

@test "no command is a usage error on stderr" {
  run "$CTL"
  [ "$status" -eq 2 ]
  [[ "$output" == *"missing command"* ]]
}

@test "unknown command is a usage error" {
  run "$CTL" nope
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown command: nope"* ]]
}

@test "unknown option is a usage error" {
  run "$CTL" greet --bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown option: --bogus"* ]]
}

@test "missing --name value is a usage error" {
  run "$CTL" greet --name
  [ "$status" -eq 2 ]
  [[ "$output" == *"--name requires a value"* ]]
}

@test "missing --name is a usage error" {
  run "$CTL" greet
  [ "$status" -eq 2 ]
  [[ "$output" == *"missing required option --name"* ]]
}

@test "blank name is a usage error" {
  run "$CTL" greet --name "   "
  [ "$status" -eq 2 ]
  [[ "$output" == *"name must not be empty"* ]]
}

@test "closed stdout is a runtime error, never fake success" {
  run bash -c "'$CTL' version >&-"
  [ "$status" -ne 0 ]
}

@test "install, verify, reinstall, then uninstall round-trip" {
  local prefix="$BATS_TEST_TMPDIR/prefix"
  run bash "$ROOT/setup.sh" --prefix "$prefix"
  [ "$status" -eq 0 ]
  [ -x "$prefix/bin/bashctl" ]

  run "$prefix/bin/bashctl" greet --name Roundtrip
  [ "$status" -eq 0 ]
  [ "$output" = "Hello, Roundtrip!" ]

  # idempotent reinstall keeps a working binary
  run bash "$ROOT/setup.sh" --prefix "$prefix"
  [ "$status" -eq 0 ]
  run "$prefix/bin/bashctl" version
  [ "$status" -eq 0 ]

  run bash "$ROOT/uninstall.sh" --prefix "$prefix"
  [ "$status" -eq 0 ]
  [ ! -e "$prefix/bin/bashctl" ]
  [ ! -e "$prefix/lib/bash-template" ]

  # second uninstall is a no-op, not an error
  run bash "$ROOT/uninstall.sh" --prefix "$prefix"
  [ "$status" -eq 0 ]
}

@test "setup rejects an unknown option" {
  run bash "$ROOT/setup.sh" --bogus
  [ "$status" -eq 2 ]
}

@test "uninstall rejects an unknown option" {
  run bash "$ROOT/uninstall.sh" --bogus
  [ "$status" -eq 2 ]
}

@test "common helpers are unit-tested in isolation" {
  # shellcheck source=../lib/common.sh
  . "$ROOT/lib/common.sh"
  [ "$(ctl_trim '  x  ')" = "x" ]
  run ctl_greet "   "
  [ "$status" -eq 2 ]
  run ctl_greet "Ada"
  [ "$status" -eq 0 ]
  [ "$output" = "Hello, Ada!" ]
}
