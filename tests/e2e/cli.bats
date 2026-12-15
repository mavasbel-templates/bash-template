#!/usr/bin/env bats
# shellcheck disable=SC2034,SC2154 # tests set port globals and read outvars filled by sourced functions
# e2e tier: bin/bashctl as a process through the real composition root, real
# adapters on per-test temporary files, plus the install round-trip.

bats_require_minimum_version 1.5.0

setup() {
	ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	CTL="$ROOT/bin/bashctl"
	DIR="$BATS_TEST_TMPDIR"
	FAKE=example-token-not-real
	unset APP_LOCALE LC_ALL LANG LOCALE_BACKEND LOCALE_DIR SECRETS_BACKEND SECRETS_FILE SECRETS_ALLOWED_PATHS
}

vault_env() {
	printf '{"kv/app": {"data": {"data": {"token": "%s"}, "metadata": {"version": 1}}}}\n' "$FAKE" >"$DIR/vault.json"
	export SECRETS_BACKEND=vault-shape SECRETS_FILE="$DIR/vault.json" SECRETS_ALLOWED_PATHS=kv/app
}

@test "UC-BASH-01 version prints the template name and exits 0" {
	run "$CTL" version
	[ "$status" -eq 0 ]
	[ "$output" = "bash-template 0.1.0" ]
}

@test "UC-BASH-01 greet plain name" {
	run "$CTL" greet --name Ada
	[ "$status" -eq 0 ]
	[ "$output" = "Hello, Ada!" ]
}

@test "UC-BASH-01 greet trims surrounding whitespace" {
	run "$CTL" greet --name "  Ada  "
	[ "$status" -eq 0 ]
	[ "$output" = "Hello, Ada!" ]
}

@test "UC-BASH-01 greet accepts --name=value form" {
	run "$CTL" greet --name=Ada
	[ "$status" -eq 0 ]
	[ "$output" = "Hello, Ada!" ]
}

@test "UC-BASH-01 help exits 0 and prints usage" {
	run "$CTL" --help
	[ "$status" -eq 0 ]
	[[ "$output" == *"usage: bashctl"* ]]
	run "$CTL" greet --help
	[ "$status" -eq 0 ]
	[[ "$output" == *"usage: bashctl"* ]]
}

@test "UC-BASH-N1 no command is a usage error on stderr" {
	run "$CTL"
	[ "$status" -eq 2 ]
	[[ "$output" == *"missing command"* ]]
}

@test "UC-BASH-N1 unknown command is a usage error" {
	run "$CTL" nope
	[ "$status" -eq 2 ]
	[[ "$output" == *"unknown command: nope"* ]]
}

@test "UC-BASH-N1 unknown option is a usage error" {
	run "$CTL" greet --bogus
	[ "$status" -eq 2 ]
	[[ "$output" == *"unknown option: --bogus"* ]]
}

@test "UC-BASH-N1 missing --name value is a usage error" {
	run "$CTL" greet --name
	[ "$status" -eq 2 ]
	[[ "$output" == *"--name requires a value"* ]]
}

@test "UC-BASH-N1 missing --name is a usage error" {
	run "$CTL" greet
	[ "$status" -eq 2 ]
	[[ "$output" == *"missing required option --name"* ]]
}

@test "UC-BASH-N1 blank name is a usage error" {
	run "$CTL" greet --name "   "
	[ "$status" -eq 2 ]
	[[ "$output" == *"name must not be empty"* ]]
}

@test "UC-BASH-N1 closed stdout is a runtime error, never fake success" {
	# Run the script with bash directly: a Rust `env` (uutils coreutils, Ubuntu 26.04)
	# reopens a closed stdout on /dev/null before it starts bash, so the write succeeds.
	run bash -c "bash '$CTL' version >&-"
	[ "$status" -eq 1 ]
}

@test "UC-BASH-N1 missing lib/composition.sh is a runtime error" {
	mkdir -p "$DIR/broken/bin"
	cp "$CTL" "$DIR/broken/bin/bashctl"
	run "$DIR/broken/bin/bashctl" version
	[ "$status" -eq 1 ]
	[[ "$output" == *"lib/composition.sh not found"* ]]
}

@test "UC-BASH-I18N-01 LANG, LC_ALL and APP_LOCALE select the bundle in that order" {
	# stderr is kept apart: bash 5 warns there when the host lacks a locale named here
	LANG=es_MX.UTF-8 run --separate-stderr "$CTL" greet --name Ada
	[ "$status" -eq 0 ]
	[ "$output" = "¡Hola, Ada!" ]
	LANG=es LC_ALL=C run --separate-stderr "$CTL" greet --name Ada
	[ "$output" = "¡Hola, Ada!" ]
	LANG=es LC_ALL=en_US.UTF-8 run --separate-stderr "$CTL" greet --name Ada
	[ "$output" = "Hello, Ada!" ]
	LC_ALL=en APP_LOCALE=es run --separate-stderr "$CTL" greet --name Ada
	[ "$output" = "¡Hola, Ada!" ]
	APP_LOCALE=fr-CA run --separate-stderr "$CTL" greet --name Ada
	[ "$output" = "Hello, Ada!" ]
	APP_LOCALE="not a tag" LANG=es run --separate-stderr "$CTL" greet --name Ada
	[ "$output" = "¡Hola, Ada!" ]
}

@test "UC-BASH-I18N-01 --lang wins over the environment, errors and help are translated" {
	APP_LOCALE=en run "$CTL" greet --lang es --name Ada
	[ "$status" -eq 0 ]
	[ "$output" = "¡Hola, Ada!" ]
	APP_LOCALE=es run "$CTL" greet --lang en --name Ada
	[ "$output" = "Hello, Ada!" ]
	APP_LOCALE=es run "$CTL" greet --bogus
	[ "$status" -eq 2 ]
	[ "$output" = "error: opción desconocida: --bogus" ]
	APP_LOCALE=es run "$CTL" --help
	[[ "$output" == *"uso: bashctl"* ]]
}

@test "UC-BASH-I18N-01 embedded backend answers in en without bundle files" {
	LOCALE_BACKEND=embedded LOCALE_DIR="$DIR/none" APP_LOCALE=es run "$CTL" greet --name Ada
	[ "$status" -eq 0 ]
	[ "$output" = "Hello, Ada!" ]
}

@test "UC-BASH-I18N-N1 invalid --lang and invalid LOCALE_BACKEND exit 2" {
	run "$CTL" greet --name Ada --lang "e!"
	[ "$status" -eq 2 ]
	[[ "$output" == *"invalid locale tag: e!"* ]]
	LOCALE_BACKEND=other run "$CTL" version
	[ "$status" -eq 2 ]
	[ "$output" = "error: invalid LOCALE_BACKEND: other" ]
}

@test "UC-BASH-I18N-N1 bundle errors: missing key 3, malformed 2, missing placeholder 2" {
	mkdir -p "$DIR/loc"
	printf 'unrelated=x\n' >"$DIR/loc/en.properties"
	LOCALE_DIR="$DIR/loc" run "$CTL" greet --name Ada
	[ "$status" -eq 3 ]
	[ "$output" = "error: translation missing: greet.hello" ]
	printf 'greet.hello\n' >"$DIR/loc/en.properties"
	LOCALE_DIR="$DIR/loc" run "$CTL" greet --name Ada
	[ "$status" -eq 2 ]
	[ "$output" = "error: malformed locale bundle at en.properties:1" ]
	printf 'greet.hello=Hi, {nom}!\n' >"$DIR/loc/en.properties"
	LOCALE_DIR="$DIR/loc" run "$CTL" greet --name Ada
	[ "$status" -eq 2 ]
	[ "$output" = "error: missing placeholder variable: nom" ]
}

@test "UC-BASH-SECRETS-01 envfile secret check prints the masked value only" {
	printf 'export API_TOKEN="%s"\nSHORT=abc\n' "$FAKE" >"$DIR/.env"
	SECRETS_FILE="$DIR/.env" run "$CTL" secret check API_TOKEN
	[ "$status" -eq 0 ]
	[ "$output" = "API_TOKEN=exam****" ]
	[[ "$output" != *"$FAKE"* ]]
	SECRETS_FILE="$DIR/.env" run "$CTL" secret check SHORT
	[ "$output" = "SHORT=****" ]
}

@test "UC-BASH-SECRETS-01 vault-shape secret check prints the masked value only" {
	vault_env
	run "$CTL" secret check "kv/app#token"
	[ "$status" -eq 0 ]
	[ "$output" = "kv/app#token=exam****" ]
	[[ "$output" != *"$FAKE"* ]]
}

@test "UC-BASH-SECRETS-N1 denied path exits 4 with the audit line on stderr" {
	vault_env
	run --separate-stderr "$CTL" secret check "kv/other#token"
	[ "$status" -eq 4 ]
	[ -z "$output" ]
	[ "${stderr_lines[0]}" = "audit event=secret-denied path=kv/other" ]
	[ "${stderr_lines[1]}" = "error: secret path denied: kv/other" ]
	[[ "$stderr" != *"$FAKE"* ]]
}

@test "UC-BASH-SECRETS-N1 missing file, key or jq exit 3" {
	SECRETS_FILE="$DIR/absent.env" run "$CTL" secret check API_TOKEN
	[ "$status" -eq 3 ]
	run "$CTL" secret check API_TOKEN
	[ "$status" -eq 3 ]
	[ "$output" = "error: SECRETS_FILE is not set" ]
	printf 'OTHER=x\n' >"$DIR/.env"
	SECRETS_FILE="$DIR/.env" run "$CTL" secret check API_TOKEN
	[ "$status" -eq 3 ]
	[ "$output" = "error: secret not found: API_TOKEN" ]
	vault_env
	PATH="$DIR/no-tools" run "$BASH" "$CTL" secret check "kv/app#token"
	[ "$status" -eq 3 ]
	[ "$output" = "error: required dependency not found: jq" ]
}

@test "UC-BASH-SECRETS-N1 malformed sources and bad names exit 2 without the value" {
	printf 'API_TOKEN="%s\n' "$FAKE" >"$DIR/.env"
	SECRETS_FILE="$DIR/.env" run "$CTL" secret check API_TOKEN
	[ "$status" -eq 2 ]
	[ "$output" = "error: malformed secrets file at line 1" ]
	SECRETS_FILE="$DIR/.env" run "$CTL" secret check "bad-name"
	[ "$status" -eq 2 ]
	vault_env
	printf '{"kv/app": "%s"' "$FAKE" >"$DIR/vault.json"
	run "$CTL" secret check "kv/app#token"
	[ "$status" -eq 2 ]
	[[ "$output" == *"malformed secrets JSON"* ]]
	[[ "$output" != *"$FAKE"* ]]
	SECRETS_BACKEND=other run "$CTL" secret check API_TOKEN
	[ "$status" -eq 2 ]
	[ "$output" = "error: invalid SECRETS_BACKEND: other" ]
	APP_LOCALE=es SECRETS_BACKEND=other run "$CTL" version
	[ "$output" = "error: SECRETS_BACKEND no válido: other" ]
}

@test "UC-BASH-01 install, verify, reinstall, then uninstall round-trip leaves no file" {
	local prefix="$DIR/prefix"
	run bash "$ROOT/setup.sh" --prefix "$prefix"
	[ "$status" -eq 0 ]
	[ -x "$prefix/bin/bashctl" ]

	run "$prefix/bin/bashctl" greet --name Roundtrip --lang es
	[ "$status" -eq 0 ]
	[ "$output" = "¡Hola, Roundtrip!" ]
	printf 'API_TOKEN=%s\n' "$FAKE" >"$DIR/.env"
	SECRETS_FILE="$DIR/.env" run "$prefix/bin/bashctl" secret check API_TOKEN
	[ "$output" = "API_TOKEN=exam****" ]

	# idempotent reinstall keeps a working binary
	run bash "$ROOT/setup.sh" --prefix "$prefix"
	[ "$status" -eq 0 ]
	run "$prefix/bin/bashctl" version
	[ "$status" -eq 0 ]

	run bash "$ROOT/uninstall.sh" --prefix "$prefix"
	[ "$status" -eq 0 ]
	[ ! -e "$prefix/bin/bashctl" ]
	[ ! -e "$prefix/lib/bash-template" ]
	[ -z "$(find "$prefix" -type f -o -type l)" ]

	# second uninstall is a no-op, not an error
	run bash "$ROOT/uninstall.sh" --prefix "$prefix"
	[ "$status" -eq 0 ]
}

@test "UC-BASH-N1 setup rejects an unknown option" {
	run bash "$ROOT/setup.sh" --bogus
	[ "$status" -eq 2 ]
}

@test "UC-BASH-N1 uninstall rejects an unknown option" {
	run bash "$ROOT/uninstall.sh" --bogus
	[ "$status" -eq 2 ]
}
