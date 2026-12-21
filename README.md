# Bash Template

Gated bash CLI starter for bash 3.2 and later: a hexagonal layout with a
localised CLI through `LocalePort`, masked secret lookup through `SecretsPort`,
and a receipted install/uninstall round-trip. It never prompts, never prints a
secret value and never reports success after a failed effect. `jq` is needed
only for the `vault-shape` secrets backend.

## Overview

What this template gives you:

- An inbound CLI adapter (`bin/bashctl`) with explicit exit codes and stable
  output contracts.
- Pure, side-effect-free helpers in `lib/core.sh` for locale tags, locale
  chains, placeholder formatting, property and dotenv parsing, name splitting,
  allow-list checks and value masking.
- Two ports in `lib/ports.sh`: `LocalePort` (`translate`, `negotiate`) and
  `SecretsPort` (`get`), dispatched to the adapter selected at runtime.
- Four adapters under `lib/adapters/`:
  - `locale_properties.sh`: reads `locales/<tag>.properties` (`en` and `es` are
    shipped; the chain is exact tag, base language, then `en`).
  - `locale_embedded.sh`: embedded English bundle that also formats locale
    failure messages when a bundle cannot be read.
  - `secrets_envfile.sh`: reads a dotenv file; the last assignment wins.
  - `secrets_vault_shape.sh`: reads a local JSON file shaped like Vault KV-v2
    read responses, with a path allow-list and `jq`; no network and no SDK.
- A composition root (`lib/composition.sh`) that is the only module reading the
  environment and the only place wiring adapters.
- Idempotent install entry `setup.sh` and exact-removal entry `uninstall.sh`.

Boundaries: this is tooling/CLI only. It has no database, HTTP API, daemon or
network client. It requires bash 3.2+ and basic POSIX utilities (`install`,
`ln`, `readlink`, `rmdir`); `jq` is optional and needed only for `vault-shape`.

## Architecture

The runtime follows a hexagonal layout. `core` is pure: no I/O, no environment
reads, no clock and no side effect on source. `ports` are function contracts and
dispatch only. Each adapter implements one port, uses `core` helpers for parsing
and formatting, and returns the shared exit codes (`0` ok, `2` bad input,
`3` missing resource or dependency, `4` denied). `lib/composition.sh` sources
every module and sets `LOCALE_IMPL`, `LOCALE_FALLBACK_IMPL`, `SECRETS_IMPL` and
the adapter construction parameters from the environment. `bin/bashctl` is the
inbound adapter: it parses arguments, calls the core through the ports and maps
errors to exit codes. `setup.sh` and `uninstall.sh` stay outside the runtime
hexagon and only install or remove the receipted files.

![Architecture: bash-template modules and functions](docs/diagrams/architecture.drawio.svg)

| Layer | Path | Real names and role |
|---|---|---|
| core | `lib/core.sh` | `core_trim`, `core_case`, `core_normalize_tag`, `core_locale_chain`, `core_format`, `core_parse_property_line`, `core_valid_env_key`, `core_parse_env_line`, `core_mask`, `core_split_name`, `core_in_list`, `core_valid_name`; pure functions |
| ports | `lib/ports.sh` | `locale_translate`, `locale_negotiate` (LocalePort); `secret_get` (SecretsPort) |
| adapters | `lib/adapters/locale_properties.sh` | `locale_properties_translate`, `locale_properties_negotiate`, `locale_properties_lookup` |
| adapters | `lib/adapters/locale_embedded.sh` | `locale_embedded_translate`, `locale_embedded_negotiate`; also reports locale failures through `cli_locale_failure` |
| adapters | `lib/adapters/secrets_envfile.sh` | `secrets_envfile_get` |
| adapters | `lib/adapters/secrets_vault_shape.sh` | `secrets_vault_shape_get` |
| composition | `lib/composition.sh` | `composition_wire`: reads the environment, sources modules, selects adapters, sets `COMPOSITION_TAG` |
| inbound adapter | `bin/bashctl` | `main`, `cli_dispatch`, `cli_greet`, `cli_secret`, `cli_say`, `cli_fail`, `cli_text`, `cli_locale_failure` |
| install entries | `setup.sh`, `uninstall.sh` | install `FILES` under `<prefix>/lib/bash-template`, link `<prefix>/bin/bashctl`, write and consume the receipt |

## Command sequence

Primary command `bashctl greet --name Ada --lang es`:

1. `main` resolves `BASHCTL_ROOT`, sources `lib/composition.sh` and calls
   `composition_wire`; the root reads the environment and selects the locale
   and secrets adapters.
2. `main` negotiates `CLI_TAG` through `locale_negotiate` and calls
   `cli_dispatch`.
3. `cli_greet` parses `--name`/`--lang`, checks the tag with
   `core_normalize_tag` (bad tag exits `2`), negotiates through
   `locale_negotiate`, validates the name with `core_valid_name` (blank exits
   `2`) and prints the `greet.hello` translation through `cli_say`.
4. On success `bashctl` prints `¡Hola, Ada!` on stdout and exits `0`.

Error paths:

- Missing translation anywhere in the chain: the adapter sets
  `LOCALE_ERROR=missing_key` and returns `3`; `cli_locale_failure` temporar-
  ily switches to the embedded fallback to format `error: translation missing:
  <key>` on stderr and the process exits `3`.
- Malformed bundle, malformed property line or missing placeholder variable:
  exit `2` with a name or `file:line` detail, never a value.
- `bashctl secret check <name>` calls `secret_get`, maps adapter errors to
  `error.secret_<SECRETS_ERROR>` and prints only `<name>=<core_mask value>`.
  Missing file, key or `jq` exits `3`; malformed source exits `2`; a vault path
  outside `SECRETS_ALLOWED_PATHS` writes
  `audit event=secret-denied path=<path>` on stderr and exits `4`.
- Runtime failures such as a closed stdout exit `1`; usage errors exit `2`.

![Sequence: bashctl greet command](docs/diagrams/sequence-cli.drawio.svg)

### Diagrams

| File | Kind | Title | Embed |
|---|---|---|---|
| `docs/diagrams/architecture.drawio` | architecture (module and function) | Architecture: bash-template modules and functions | Architecture |
| `docs/diagrams/sequence-cli.drawio` | sequence | Sequence: bashctl greet command | Command sequence |

Each diagram keeps its Draw.io source and exported `*.drawio.svg` next to it.
To refresh an export after editing a source:

```sh
drawio -x -f svg -e --normalize -o docs/diagrams/architecture.drawio.svg docs/diagrams/architecture.drawio
drawio -x -f svg -e --normalize -o docs/diagrams/sequence-cli.drawio.svg docs/diagrams/sequence-cli.drawio
```

## Quickstart and instructions

Prerequisites: bash 3.2 or later, POSIX utilities (`install`, `ln`, `readlink`),
and `jq` only when using `SECRETS_BACKEND=vault-shape`. For the gates install
the pinned development tools listed in "Tests and gates" (or run
`bash scripts/ci_tools.sh` on Linux x86_64).

Run directly from a checkout:

```sh
bash bin/bashctl version
bash bin/bashctl greet --name Ada
bash bin/bashctl greet --name Ada --lang es
bash bin/bashctl greet --name=Ada --lang=es_MX.UTF-8
bash bin/bashctl --help
```

Expected outputs: `bash-template 0.1.0`, `Hello, Ada!`, `¡Hola, Ada!`,
`¡Hola, Ada!`, and the usage text. Supported locale tags are normalised POSIX
names (`es_MX.UTF-8` becomes `es-MX`); `C`, `POSIX` and empty mean no
preference. Error and help text are translated through the same `LocalePort`.

Secret lookup with the default `envfile` backend:

```sh
printf 'API_TOKEN=example-token-not-real\n' > .env
SECRETS_FILE=.env bash bin/bashctl secret check API_TOKEN
# API_TOKEN=exam****
```

Secret lookup with the `vault-shape` backend:

```sh
cat > vault.json <<'EOF'
{"kv/app": {"data": {"data": {"token": "example-token-not-real"}, "metadata": {"version": 1}}}}
EOF
SECRETS_BACKEND=vault-shape SECRETS_FILE=vault.json SECRETS_ALLOWED_PATHS=kv/app \
  bash bin/bashctl secret check 'kv/app#token'
# kv/app#token=exam****
```

The output is always masked: the first 4 characters plus `****` when the value
is longer than 8 characters, otherwise `****`. Errors carry names, paths and
line numbers only, never values.

Install and uninstall:

```sh
bash setup.sh --prefix "$HOME/.local"
bashctl greet --name Ada --lang es
bash uninstall.sh --prefix "$HOME/.local"
```

`setup.sh` installs `bin/bashctl`, `lib/` and `locales/` under
`<prefix>/lib/bash-template`, links `<prefix>/bin/bashctl` and writes
`<prefix>/lib/bash-template/receipt`. It is idempotent. `uninstall.sh` removes
exactly the receipted paths and is a no-op when the receipt is absent. Add
`<prefix>/bin` to `PATH` if needed. `--prefix` wins over the `PREFIX`
environment variable; the default is `$HOME/.local`.

### CLI contract

| Invocation | Exit | Stream / output |
|---|---|---|
| `bashctl greet --name <name> [--lang <tag>]` | 0 | stdout: `Hello, <name>!` (localised) |
| `bashctl secret check <name>` | 0 | stdout: `<name>=<masked>`, never the value |
| `bashctl version` | 0 | stdout: `bash-template 0.1.0` |
| `bashctl --help`, `bashctl help`, `bashctl greet --help`, `bashctl secret --help` | 0 | stdout: usage |
| closed stdout or runtime failure | 1 | stderr |
| bad input: unknown command or option, blank name, invalid tag, invalid backend, malformed bundle or secrets file, missing placeholder variable | 2 | stderr: `error: …` |
| missing translation, secrets file, secret or `jq` | 3 | stderr: `error: …` |
| secret path not allowed | 4 | stderr: `audit event=secret-denied path=<path>` then `error: …` |

### Configuration

Configuration is read only by `lib/composition.sh`; names are listed in
`.env.example` (names only, never commit real values).

| Variable | Meaning |
|---|---|
| `APP_LOCALE`, else `LC_ALL`, else `LANG` | requested locale (`es_MX.UTF-8` → `es-MX`; `C`/`POSIX` skipped); `--lang` wins |
| `LOCALE_BACKEND` | `properties` (default) or `embedded` |
| `LOCALE_DIR` | bundle directory, default `<install>/locales` |
| `SECRETS_BACKEND` | `envfile` (default) or `vault-shape` |
| `SECRETS_FILE` | dotenv file, or JSON shaped like Vault KV-v2 read responses |
| `SECRETS_ALLOWED_PATHS` | comma-separated vault paths that may be read; whole entries match |

Vault-shape secret names are `<path>#<key>`, read from
`{"<path>": {"data": {"data": {"<key>": "<value>"}}}}`. The envfile grammar
accepts blank lines, `#` comments, optional `export ` and unquoted, single- or
double-quoted values with no interpolation. Property files use `key=value`
lines, `#` comments and `\n` escapes.

## Tests and gates

Scenario IDs are in the test names: `UC-BASH-01`/`UC-BASH-N1` (CLI and
install), `UC-BASH-I18N-01`/`-N1` (locale), `UC-BASH-SECRETS-01`/`-N1`
(secrets). Fixtures use fake values only.

| Tier | Command | Coverage and expected result |
|---|---|---|
| unit | `bats tests/unit` | core and ports in process, no I/O; 25 tests pass including negative cases |
| component | `bats tests/component` | `bin/bashctl` use cases with fake adapters at both ports, no bundle or secrets file and no `jq`; 10 tests pass including negative cases |
| live | `bats tests/live` | adapters against real bundle files, dotenv files, JSON and the real `jq`; 13 tests pass including negative cases |
| e2e | `bats tests/e2e` | `bin/bashctl` as a process through the real composition root plus install/reinstall/uninstall round-trip; 26 tests pass including negative cases and invalid options |

```sh
for f in bin/bashctl setup.sh uninstall.sh scripts/check_secrets.sh scripts/ci_tools.sh lib/*.sh lib/adapters/*.sh; do bash -n "$f"; done
shellcheck -S warning bin/bashctl setup.sh uninstall.sh scripts/check_secrets.sh scripts/ci_tools.sh lib/*.sh lib/adapters/*.sh tests/*/*.bats
shfmt -d .
bats -r tests
bash scripts/check_secrets.sh
```

Expected gate results: `bash -n` exits `0`; shellcheck prints nothing and exits
`0`; `shfmt -d .` prints no diff and exits `0`; `bats -r tests` reports `1..74`
with all 74 tests `ok`; `scripts/check_secrets.sh` scans for secret patterns and
absolute user paths and prints `secrets check: ok`.

Tool versions: shfmt `3.15.0`, shellcheck `0.12.0`, bats-core `1.14.0`, jq
`1.8.2`. CI (`.github/workflows/ci.yml`, `ubuntu-26.04`) runs
`bash scripts/ci_tools.sh` first, which downloads those exact versions on Linux
x86_64, verifies each SHA-256 and installs them into `$HOME/.local/bin`, then
runs each check and each bats tier in a separate step. Mutation testing is
exempt and coverage is not measured for this template; the negative scenarios
in every tier carry the checks.

## Extension recipe

### Add a command to the inbound adapter

1. Add a `cli_<name>` function in `bin/bashctl` and a case arm in
   `cli_dispatch`. Parse arguments explicitly; return `CORE_EXIT_BAD_INPUT`
   (`2`) through `cli_fail` for usage errors and print normal output through
   `cli_say`.
2. Add every user-facing message key to `locales/en.properties`,
   `locales/es.properties` and `LOCALE_EMBEDDED_EN` in
   `lib/adapters/locale_embedded.sh`. The live test keeps the three key sets
   and the `en` values equal.
3. Use `lib/core.sh` helpers for validation and formatting; keep I/O and
   environment reads out of core and keep adapter selection in
   `lib/composition.sh`.
4. If the command adds a new runtime file, add it to the `FILES` array in
   `setup.sh` so install writes it and the receipt removes it on uninstall.
5. Add a positive and a negative test in unit (core behaviour), component
   (fake adapters), live (real adapters/files) and e2e (real process) as
   applicable. Name tests with the scenario ID (`UC-BASH-…-01`,
   `UC-BASH-…-N1`).

### Add a role (new port)

1. Define the function contract in `lib/ports.sh`, for example
   `<Role>_<operation>() { "${<ROLE>_IMPL:?}_<operation>" "$@"; }`, and
   document its return codes and `<ROLE>_ERROR` / `<ROLE>_ERROR_DETAIL`
   globals in the same file.
2. Add one adapter module `lib/adapters/<role>_<backend>.sh` per backend,
   implementing `<impl>_<operation>`. Return the shared `CORE_EXIT_*` codes,
   put results in the caller-named outvar and never print a value on failure.
3. In `lib/composition.sh`, source the new adapter files, add a
   `<ROLE>_BACKEND` case in `composition_wire`, set `<ROLE>_IMPL` and its
   construction parameters, and reject unknown backends with a locale error key
   and `CORE_EXIT_BAD_INPUT`.
4. Add the adapter file to `FILES` in `setup.sh`; add unit tests with a stub
   dispatcher, component tests with a fake adapter, live tests against the real
   dependency and e2e tests for each backend. Add locale keys for any new error
   messages to all three bundles.

### Add an adapter to an existing port

1. Create `lib/adapters/locale_<name>.sh` with `<impl>_translate` and
   `<impl>_negotiate`, or `lib/adapters/secrets_<name>.sh` with
   `<impl>_get`, following the signatures and error globals in `lib/ports.sh`.
2. Source it in `lib/composition.sh` and add its backend value to the matching
   `case` in `composition_wire`; read only its configuration variables there.
3. Add it to `FILES` in `setup.sh`.
4. Add a live test against the real dependency, a component test using the fake
   adapter at the port, and an e2e case that selects the backend through the
   environment. For a locale adapter, `locale_negotiate` returns the first
   accepted tag or `en`; `locale_translate` uses `core_locale_chain`,
   `core_format` and `core_parse_property_line`.

### Add a locale bundle

1. Add `locales/<tag>.properties` with the same key set as
   `locales/en.properties`; the live test compares sorted keys across `en`,
   `es` and the embedded bundle.
2. Add the file to `FILES` in `setup.sh` if shipped with the template.
3. Add a live translation test and, for a new language, a component/e2e
   negotiation check. Only English is embedded; the embedded adapter reports
   locale failures and ignores other tags.

## Use recommendations

Use this template when you need a small, dependency-light bash CLI with
localised messages, masked secret reads, predictable exit codes and a clean
install/uninstall receipt that works on bash 3.2 and later.

Do not use it as-is when you need a daemon, HTTP API, database or persistent
state, rich JSON/YAML processing without external tools, concurrent jobs, or
Windows PowerShell/cmd entry points. `vault-shape` reads a local JSON file and
does not talk to a Vault server; add a real client adapter behind `SecretsPort`
if network access is required.

Rules that keep the template maintainable:

- Keep `lib/core.sh` pure and framework-free; put all I/O, environment reads
  and adapter selection in `lib/composition.sh` or adapters.
- Keep every user-facing string behind a `LocalePort` key; keep `en`, `es` and
  the embedded bundle keys identical.
- Pass results through caller-named variables and return the shared exit codes;
  never return `0` after a failed effect.
- Print only `core_mask` output for secrets; keep audit lines on stderr and
  redact values from every error detail.
- Keep environment and adapter selection in `composition_wire`; tests use fake
  values only and never commit `.env` files.
- Workflow order: validate input with core helpers, call the port, let the
  adapter translate failures, map the error key to an exit code at the CLI, then
  add positive and negative tests in every tier and re-run the whole gate.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `error: lib/composition.sh not found under …` (exit 1) | `bin/bashctl` was copied without `lib/`, or the symlink target was broken. Run it from the checkout or reinstall with `setup.sh`; `bashctl_root` resolves symlinks to the sibling `lib/` directory. |
| `error: translation missing: <key>` (exit 3) | The key is absent from every bundle in the chain. Add it to `locales/en.properties`, `locales/es.properties` and `LOCALE_EMBEDDED_EN`; when using a custom `LOCALE_DIR`, ensure `en.properties` exists there. |
| `error: malformed locale bundle at <file>:<line>` or `missing placeholder variable: <name>` (exit 2) | A property line is not `key=value` with a valid key, or the template uses a placeholder not passed as `name=value`. Fix the line or the call. |
| `error: invalid LOCALE_BACKEND` or `invalid SECRETS_BACKEND` (exit 2) | The environment variable is set to a value other than `properties`/`embedded` or `envfile`/`vault-shape`. Fix the setting; `composition_wire` returns `2` before dispatch. |
| `error: SECRETS_FILE is not set` (exit 3) | The selected secrets backend has no file configured. Set `SECRETS_FILE=.env` (envfile) or `SECRETS_FILE=vault.json` (vault-shape). |
| `error: secrets file not found: <path>` or `secret not found: <name>` (exit 3) | The path passed in `SECRETS_FILE` does not exist, or the dotenv key / JSON path and key are missing. Check the path, spelling and last-assignment rule. |
| `error: required dependency not found: jq` (exit 3) | Vault-shape needs `jq` on `PATH`. Install `jq` 1.8.2 or switch to `SECRETS_BACKEND=envfile`. |
| `audit event=secret-denied path=<path>` then `error: secret path denied: <path>` (exit 4) | The path is not in the comma-separated `SECRETS_ALLOWED_PATHS` list (or the list is empty). Add the exact path; matching is whole-entry only. |
| `error: malformed secrets file at line <n>` or `malformed secrets JSON in <path>` (exit 2) | The dotenv line has an invalid key, unclosed quote or trailing characters after a quote; the JSON does not match `{"<path>": {"data": {"data": {"<key>": "<string>"}}}}`. Fix the source; values are never printed. |
| Closed stdout returns exit 1 | Expected runtime failure: the script writes its output and propagates the write error instead of reporting success. Do not suppress the failing output check. |
| `bats` or gate tool versions differ | CI pins shfmt 3.15.0, shellcheck 0.12.0, bats-core 1.14.0 and jq 1.8.2. Install those versions, or on Linux x86_64 run `bash scripts/ci_tools.sh` to download and verify them. |
| `shfmt -d .` prints a diff | Format the changed shell files with `shfmt -w .` and re-run the gate. |
| README diagram is stale after editing | Re-export the SVG from its Draw.io source with the `drawio -x -f svg -e --normalize` command under "Diagrams"; keep both the `.drawio` source and `.drawio.svg` export committed. |
| `setup.sh` install is missing from `PATH` | Add `<prefix>/bin` to `PATH`; the default prefix is `$HOME/.local`. `uninstall.sh` prints `nothing to uninstall` when no receipt exists. |

## License

Apache License 2.0. See [LICENSE](LICENSE).
