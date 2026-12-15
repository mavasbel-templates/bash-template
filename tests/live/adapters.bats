#!/usr/bin/env bats
# shellcheck disable=SC2034,SC2154 # tests set port globals and read outvars filled by sourced functions
# Live tier: each adapter against its real dependency (bundle files, dotenv
# files, JSON files read by the real jq) in a per-test temporary directory.

setup() {
	ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	# shellcheck source=../../lib/core.sh
	. "$ROOT/lib/core.sh"
	for adapter in locale_properties locale_embedded secrets_envfile secrets_vault_shape; do
		# shellcheck source=/dev/null
		. "$ROOT/lib/adapters/$adapter.sh"
	done
	LOCALE_PROPERTIES_DIR="$ROOT/locales"
	DIR="$BATS_TEST_TMPDIR"
	FAKE=example-token-not-real
}

keys_of() {
	# usage: keys_of <properties-file>; prints the sorted keys
	local line
	while IFS= read -r line; do
		core_parse_property_line "$line"
		if [ "$CORE_KIND" = pair ]; then
			printf '%s\n' "$CORE_KEY"
		fi
	done <"$1" | sort
}

vault_fixture() {
	cat >"$DIR/vault.json" <<EOF
{"kv/app": {"data": {"data": {"token": "$FAKE"}, "metadata": {"version": 1}}},
 "kv/bad": {"data": {"data": {"token": 7}, "metadata": {"version": 1}}},
 "kv/flat": "not-an-object"}
EOF
	SECRETS_VAULT_PATH="$DIR/vault.json"
	SECRETS_VAULT_ALLOWED="kv/app,kv/bad,kv/flat"
}

@test "UC-BASH-I18N-01 shipped en and es bundles and the embedded bundle carry the same keys" {
	printf '%s\n' "$LOCALE_EMBEDDED_EN" >"$DIR/embedded.properties"
	keys_of "$ROOT/locales/en.properties" >"$DIR/en.keys"
	keys_of "$ROOT/locales/es.properties" >"$DIR/es.keys"
	keys_of "$DIR/embedded.properties" >"$DIR/embedded.keys"
	[ -s "$DIR/en.keys" ]
	cmp "$DIR/en.keys" "$DIR/es.keys"
	cmp "$DIR/en.keys" "$DIR/embedded.keys"
	grep -v '^#' "$ROOT/locales/en.properties" >"$DIR/en.values"
	cmp "$DIR/en.values" "$DIR/embedded.properties"
}

@test "UC-BASH-I18N-01 properties adapter translates along the chain" {
	locale_properties_translate out es greet.hello name=Ada
	[ "$out" = "¡Hola, Ada!" ]
	locale_properties_translate out es-MX greet.hello name=Ada
	[ "$out" = "¡Hola, Ada!" ]
	locale_properties_translate out fr greet.hello name=Ada
	[ "$out" = "Hello, Ada!" ]
	printf 'greet.hello=Hej, {name}!\n' >"$DIR/sv.properties"
	printf 'only.en=fallback\n' >"$DIR/en.properties"
	LOCALE_PROPERTIES_DIR="$DIR"
	locale_properties_translate out sv only.en
	[ "$out" = fallback ]
}

@test "UC-BASH-I18N-01 properties adapter negotiates exact, base, then en" {
	locale_properties_negotiate out es
	[ "$out" = es ]
	locale_properties_negotiate out es-MX
	[ "$out" = es ]
	locale_properties_negotiate out fr "" es
	[ "$out" = es ]
	locale_properties_negotiate out fr
	[ "$out" = en ]
	locale_properties_negotiate out
	[ "$out" = en ]
}

@test "UC-BASH-I18N-N1 properties adapter: missing key 3, malformed bundle 2, missing variable 2" {
	run locale_properties_translate out es no.such.key
	[ "$status" -eq 3 ]
	locale_properties_translate out es no.such.key || true
	[ "$LOCALE_ERROR" = missing_key ]
	run locale_properties_translate out es greet.hello
	[ "$status" -eq 2 ]
	printf 'ok=1\nnot a pair\n' >"$DIR/en.properties"
	LOCALE_PROPERTIES_DIR="$DIR"
	run locale_properties_translate out en ok
	[ "$status" -eq 2 ]
	locale_properties_translate out en ok || true
	[ "$LOCALE_ERROR" = malformed ]
	[ "$LOCALE_ERROR_DETAIL" = "en.properties:2" ]
}

@test "UC-BASH-I18N-01 embedded adapter translates en for any tag" {
	locale_embedded_translate out es greet.hello name=Ada
	[ "$out" = "Hello, Ada!" ]
	locale_embedded_negotiate out es
	[ "$out" = en ]
}

@test "UC-BASH-I18N-N1 embedded adapter: missing key 3, missing variable 2" {
	run locale_embedded_translate out en no.such.key
	[ "$status" -eq 3 ]
	run locale_embedded_translate out en greet.hello
	[ "$status" -eq 2 ]
	locale_embedded_translate out en greet.hello || true
	[ "$LOCALE_ERROR" = missing_var ]
	[ "$LOCALE_ERROR_DETAIL" = name ]
}

@test "UC-BASH-SECRETS-01 envfile adapter reads export, quotes and the last assignment" {
	cat >"$DIR/.env" <<EOF
# fixture: fake values only

export API_TOKEN="first-value-not-real"
API_TOKEN='$FAKE'
PLAIN=$FAKE
EOF
	SECRETS_ENVFILE_PATH="$DIR/.env"
	secrets_envfile_get out API_TOKEN
	[ "$out" = "$FAKE" ]
	secrets_envfile_get out PLAIN
	[ "$out" = "$FAKE" ]
}

@test "UC-BASH-SECRETS-N1 envfile adapter: unset or missing file 3, missing key 3" {
	SECRETS_ENVFILE_PATH=""
	run secrets_envfile_get out API_TOKEN
	[ "$status" -eq 3 ]
	SECRETS_ENVFILE_PATH="$DIR/absent.env"
	run secrets_envfile_get out API_TOKEN
	[ "$status" -eq 3 ]
	printf 'OTHER=x\n' >"$DIR/.env"
	SECRETS_ENVFILE_PATH="$DIR/.env"
	run secrets_envfile_get out API_TOKEN
	[ "$status" -eq 3 ]
}

@test "UC-BASH-SECRETS-N1 envfile adapter: malformed line 2 names the line, never the value" {
	printf 'API_TOKEN=%s\nBROKEN="%s\n' "$FAKE" "$FAKE" >"$DIR/.env"
	SECRETS_ENVFILE_PATH="$DIR/.env"
	run secrets_envfile_get out API_TOKEN
	[ "$status" -eq 2 ]
	[[ "$output" != *"$FAKE"* ]]
	secrets_envfile_get out API_TOKEN || true
	[ "$SECRETS_ERROR" = malformed_line ]
	[ "$SECRETS_ERROR_DETAIL" = 2 ]
	run secrets_envfile_get out "kv/app#token"
	[ "$status" -eq 2 ]
}

@test "UC-BASH-SECRETS-01 vault-shape adapter reads path#key with the real jq" {
	command -v jq
	vault_fixture
	secrets_vault_shape_get out "kv/app#token"
	[ "$out" = "$FAKE" ]
}

@test "UC-BASH-SECRETS-N1 vault-shape adapter: denied path exits 4 with one audit line" {
	vault_fixture
	run secrets_vault_shape_get out "kv/secret#token"
	[ "$status" -eq 4 ]
	[ "$output" = "audit event=secret-denied path=kv/secret" ]
	SECRETS_VAULT_ALLOWED=""
	run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 4 ]
	[[ "$output" != *"$FAKE"* ]]
}

@test "UC-BASH-SECRETS-N1 vault-shape adapter: missing path or key 3, bad shape or JSON 2, bad name 2" {
	vault_fixture
	SECRETS_VAULT_ALLOWED="kv/app,kv/bad,kv/flat,kv/none"
	run secrets_vault_shape_get out "kv/none#token"
	[ "$status" -eq 3 ]
	run secrets_vault_shape_get out "kv/app#nokey"
	[ "$status" -eq 3 ]
	run secrets_vault_shape_get out "kv/bad#token"
	[ "$status" -eq 2 ]
	run secrets_vault_shape_get out "kv/flat#token"
	[ "$status" -eq 2 ]
	run secrets_vault_shape_get out "no-key"
	[ "$status" -eq 2 ]
	printf '{"kv/app": {"data": ' >"$DIR/vault.json"
	run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 2 ]
	printf '[1]' >"$DIR/vault.json"
	run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 2 ]
	: >"$DIR/vault.json"
	run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 2 ]
}

@test "UC-BASH-SECRETS-N1 vault-shape adapter: unset or missing file 3, jq missing 3" {
	vault_fixture
	SECRETS_VAULT_PATH=""
	run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 3 ]
	SECRETS_VAULT_PATH="$DIR/absent.json"
	run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 3 ]
	vault_fixture
	PATH="$DIR/no-tools" run secrets_vault_shape_get out "kv/app#token"
	[ "$status" -eq 3 ]
	PATH="$DIR/no-tools" secrets_vault_shape_get out "kv/app#token" || true
	[ "$SECRETS_ERROR" = jq_missing ]
}
