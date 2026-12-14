# Bash Template

Gated bash CLI starter: hexagonal `bash-core` + `bash-ctl` adapter + install round-trip.

## Quickstart

```sh
bash setup.sh --prefix "$HOME/.local"
bashctl greet --name Ada
bash uninstall.sh --prefix "$HOME/.local"
```

`setup.sh` installs `bin/bashctl` and `lib/common.sh` under the prefix, links
`<prefix>/bin/bashctl`, and writes a receipt. `uninstall.sh` removes exactly
the receipted paths. Re-running `setup.sh` is idempotent.

## CLI contract

| Invocation | Exit | Stream |
|---|---|---|
| `bashctl greet --name <name>` | 0 | stdout: `Hello, <name>!` |
| `bashctl version` | 0 | stdout: `bash-template 0.1.0` |
| `bashctl --help` | 0 | stdout: usage |
| missing/unknown command or flag | 2 | stderr: `error: …` |
| blank name | 2 | stderr: `error: …` |
| closed stdout / runtime failure | 1 | stderr |

Noninteractive: never prompts, never reports success after a failed effect.

## Gates

```sh
bash -n bin/bashctl setup.sh uninstall.sh lib/common.sh
shellcheck -S warning bin/bashctl setup.sh uninstall.sh lib/common.sh
shfmt -d -i 2 -ci bin/bashctl setup.sh uninstall.sh lib/common.sh
bats tests
bash scripts/check_secrets.sh
```

## Layout

- `lib/common.sh` — `bash-core` pure helpers (`ctl_trim`, `ctl_greet`, exit codes)
- `bin/bashctl` — `bash-ctl` inbound adapter (argument parsing, diagnostics)
- `setup.sh` / `uninstall.sh` — `bash-composition` install wiring + receipt
- `tests/cli.bats` — `UC-BASH-01` and `UC-BASH-N1` scenarios incl. round-trip
