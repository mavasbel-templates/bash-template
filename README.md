# Bash Template

Gated bash CLI starter: hexagonal layout with a localised CLI (LocalePort) and
masked secret lookup (SecretsPort), plus an install round-trip. Runs on bash 3.2
and later; `jq` is needed only for the vault-shape secrets backend.

## Quickstart

```sh
bash setup.sh --prefix "$HOME/.local"
bashctl greet --name Ada --lang es
SECRETS_FILE=.env bashctl secret check API_TOKEN
bash uninstall.sh --prefix "$HOME/.local"
```

`setup.sh` installs `bin/`, `lib/` and `locales/` under
`<prefix>/lib/bash-template`, links `<prefix>/bin/bashctl`, and writes a
receipt. `uninstall.sh` removes exactly the receipted paths. Re-running
`setup.sh` is idempotent.

## CLI contract

| Invocation | Exit | Stream |
|---|---|---|
| `bashctl greet --name <name> [--lang <tag>]` | 0 | stdout: `Hello, <name>!` (localised) |
| `bashctl secret check <name>` | 0 | stdout: `<name>=<masked>`, never the value |
| `bashctl version` | 0 | stdout: `bash-template 0.1.0` |
| `bashctl --help` | 0 | stdout: usage |
| closed stdout / runtime failure | 1 | stderr |
| bad input: unknown command or option, blank name, invalid tag, invalid backend, malformed bundle or secrets file, missing placeholder variable | 2 | stderr: `error: …` |
| missing translation, secrets file, secret or `jq` | 3 | stderr: `error: …` |
| secret path not allowed | 4 | stderr: `audit event=secret-denied path=<path>` then `error: …` |

Masking: the first 4 characters plus `****` when the value is longer than 8
characters, else `****`. Error messages carry names, paths and line numbers only.
Noninteractive: never prompts, never reports success after a failed effect.

## Configuration

Read only by `lib/composition.sh`; names are listed in `.env.example`.

| Variable | Meaning |
|---|---|
| `APP_LOCALE`, else `LC_ALL`, else `LANG` | requested locale (`es_MX.UTF-8` → `es-MX`; `C`/`POSIX` skipped); `--lang` wins |
| `LOCALE_BACKEND` | `properties` (default) or `embedded` |
| `LOCALE_DIR` | bundle directory, default `<install>/locales` |
| `SECRETS_BACKEND` | `envfile` (default) or `vault-shape` |
| `SECRETS_FILE` | dotenv file, or JSON shaped like Vault KV-v2 read responses |
| `SECRETS_ALLOWED_PATHS` | comma list of vault paths that may be read |

Locale chain: exact tag → base language → `en`. Vault-shape secret names are
`<path>#<key>`, read from `{"<path>": {"data": {"data": {"<key>": "<value>"}}}}`.

## Architecture

| Layer | Path | Role |
|---|---|---|
| core | `lib/core.sh` | pure functions: tag normalisation, locale chain, placeholder format, property and env-line parsing, mask, name split, allow-list |
| ports | `lib/ports.sh` | LocalePort (`translate`, `negotiate`) and SecretsPort (`get`) contracts and dispatch |
| adapters | `lib/adapters/locale_properties.sh` | LocalePort: `locales/<tag>.properties` (`en`, `es` shipped) |
| | `lib/adapters/locale_embedded.sh` | LocalePort: embedded `en` bundle; also reports locale failures |
| | `lib/adapters/secrets_envfile.sh` | SecretsPort: dotenv file |
| | `lib/adapters/secrets_vault_shape.sh` | SecretsPort: KV-v2-shaped JSON read with `jq`, allow-listed paths |
| composition | `lib/composition.sh` | the only module reading the environment; wires the adapters |
| inbound adapter | `bin/bashctl` | argument parsing, messages through LocalePort, exit codes |
| install | `setup.sh`, `uninstall.sh` | install wiring and receipt |

## Tests

Scenario IDs are in the test names: `UC-BASH-01`/`UC-BASH-N1` (CLI and
install), `UC-BASH-I18N-01`/`-N1`, `UC-BASH-SECRETS-01`/`-N1`. Fixtures use fake
values only.

```sh
bats tests/unit       # core and ports in process, no I/O
bats tests/component  # bin/bashctl use cases with fake adapters
bats tests/live       # adapters against real files and the real jq
bats tests/e2e        # bin/bashctl as a process, install round-trip
```

## Gates

```sh
for f in bin/bashctl setup.sh uninstall.sh scripts/check_secrets.sh scripts/ci_tools.sh lib/*.sh lib/adapters/*.sh; do bash -n "$f"; done
shellcheck -S warning bin/bashctl setup.sh uninstall.sh scripts/check_secrets.sh scripts/ci_tools.sh lib/*.sh lib/adapters/*.sh tests/*/*.bats
shfmt -d .
bats -r tests
bash scripts/check_secrets.sh
```

Tool versions: shfmt 3.15.0, shellcheck 0.12.0, bats-core 1.14.0, jq 1.8.2.
CI (`ubuntu-26.04`) installs exactly these with `bash scripts/ci_tools.sh`, which
verifies each download against a pinned SHA-256 and installs into
`$HOME/.local/bin` (Linux x86_64 only).

Mutation testing is exempt and coverage is not measured for this template; the
negative scenarios in every tier carry the checks.
