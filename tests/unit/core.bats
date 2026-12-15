#!/usr/bin/env bats
# shellcheck disable=SC2034,SC2154 # tests set port globals and read outvars filled by sourced functions
# Unit tier: lib/core.sh and lib/ports.sh in process, no file or environment access.

setup() {
	ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	# shellcheck source=../../lib/core.sh
	. "$ROOT/lib/core.sh"
	# shellcheck source=../../lib/ports.sh
	. "$ROOT/lib/ports.sh"
}

@test "UC-BASH-01 core_trim strips surrounding whitespace" {
	core_trim out "  Ada  "
	[ "$out" = "Ada" ]
}

@test "UC-BASH-01 core_valid_name trims a greeting name" {
	core_valid_name out "  Ada "
	[ "$out" = "Ada" ]
}

@test "UC-BASH-N1 core_valid_name rejects a blank name with 2" {
	run core_valid_name out "   "
	[ "$status" -eq 2 ]
	run core_valid_name out ""
	[ "$status" -eq 2 ]
}

@test "UC-BASH-I18N-01 core_case maps ASCII letters and keeps the rest" {
	core_case out lower "Es-MX_9"
	[ "$out" = "es-mx_9" ]
	core_case out upper "mx*"
	[ "$out" = "MX*" ]
}

@test "UC-BASH-I18N-01 core_normalize_tag normalises POSIX locale names" {
	core_normalize_tag out "es_MX.UTF-8"
	[ "$out" = "es-MX" ]
	core_normalize_tag out "EN"
	[ "$out" = "en" ]
	core_normalize_tag out "pt_br@euro"
	[ "$out" = "pt-BR" ]
	core_normalize_tag out "es-mx"
	[ "$out" = "es-MX" ]
}

@test "UC-BASH-I18N-01 core_normalize_tag maps C, POSIX and empty to no preference" {
	out=x
	core_normalize_tag out "C"
	[ -z "$out" ]
	out=x
	core_normalize_tag out "POSIX"
	[ -z "$out" ]
	out=x
	core_normalize_tag out "C.UTF-8"
	[ -z "$out" ]
	out=x
	core_normalize_tag out ""
	[ -z "$out" ]
}

@test "UC-BASH-I18N-N1 core_normalize_tag rejects malformed tags with 2" {
	local bad
	for bad in "e" "english" "es-" "es_MXX" "e1" "es MX" "e/n"; do
		run core_normalize_tag out "$bad"
		[ "$status" -eq 2 ]
	done
}

@test "UC-BASH-I18N-01 core_locale_chain is exact, base language, then en" {
	core_locale_chain "es-MX"
	[ "${CORE_CHAIN[*]}" = "es-MX es en" ]
	core_locale_chain "es"
	[ "${CORE_CHAIN[*]}" = "es en" ]
	core_locale_chain "en-GB"
	[ "${CORE_CHAIN[*]}" = "en-GB en" ]
	core_locale_chain "en"
	[ "${CORE_CHAIN[*]}" = "en" ]
	core_locale_chain ""
	[ "${CORE_CHAIN[*]}" = "en" ]
}

@test "UC-BASH-I18N-01 core_format fills placeholders and never rescans values" {
	core_format out "Hello, {name}!" "name=Ada"
	[ "$out" = "Hello, Ada!" ]
	core_format out "{a}-{b}" "b=2" "a={b}"
	[ "$out" = "{b}-2" ]
	core_format out "no placeholders"
	[ "$out" = "no placeholders" ]
	core_format out "{v}" "v=x=y"
	[ "$out" = "x=y" ]
}

@test "UC-BASH-I18N-N1 core_format returns 2 on a missing placeholder variable" {
	run core_format out "Hello, {name}!" "nom=Ada"
	[ "$status" -eq 2 ]
	core_format out "Hello, {name}!" || true
	[ "$CORE_ERROR_VAR" = "name" ]
}

@test "UC-BASH-I18N-N1 core_format returns 2 on an unterminated placeholder" {
	run core_format out "Hello, {name"
	[ "$status" -eq 2 ]
}

@test "UC-BASH-I18N-01 core_parse_property_line reads pairs, comments and blanks" {
	core_parse_property_line "greet.hello=Hello, {name}!"
	[ "$CORE_KIND" = pair ]
	[ "$CORE_KEY" = "greet.hello" ]
	[ "$CORE_VALUE" = "Hello, {name}!" ]
	core_parse_property_line "a=b=c\\nd"
	[ "$CORE_VALUE" = "b=c"$'\n'"d" ]
	core_parse_property_line "# comment"
	[ "$CORE_KIND" = skip ]
	core_parse_property_line "   "
	[ "$CORE_KIND" = skip ]
}

@test "UC-BASH-I18N-N1 core_parse_property_line returns 2 on a malformed line" {
	run core_parse_property_line "no separator"
	[ "$status" -eq 2 ]
	run core_parse_property_line "bad key=value"
	[ "$status" -eq 2 ]
	run core_parse_property_line "=value"
	[ "$status" -eq 2 ]
}

@test "UC-BASH-SECRETS-01 core_mask keeps 4 chars of values longer than 8" {
	core_mask out "example-token-not-real"
	[ "$out" = "exam****" ]
	[[ "$out" != *"example-token-not-real"* ]]
	core_mask out "123456789"
	[ "$out" = "1234****" ]
	core_mask out "12345678"
	[ "$out" = "****" ]
	core_mask out ""
	[ "$out" = "****" ]
}

@test "UC-BASH-SECRETS-01 core_parse_env_line reads every supported form" {
	core_parse_env_line "API_TOKEN=example-token-not-real"
	[ "$CORE_KIND" = pair ] && [ "$CORE_KEY" = API_TOKEN ] && [ "$CORE_VALUE" = example-token-not-real ]
	core_parse_env_line "export  A_1 = spaced value "
	[ "$CORE_KEY" = A_1 ] && [ "$CORE_VALUE" = "spaced value" ]
	core_parse_env_line "B='single \$HOME # kept'"
	[ "$CORE_VALUE" = 'single $HOME # kept' ]
	core_parse_env_line 'C="double ${X}"'
	[ "$CORE_VALUE" = 'double ${X}' ]
	core_parse_env_line "D="
	[ "$CORE_KIND" = pair ] && [ -z "$CORE_VALUE" ]
	core_parse_env_line 'E=""'
	[ "$CORE_KIND" = pair ] && [ -z "$CORE_VALUE" ]
	core_parse_env_line "  # comment"
	[ "$CORE_KIND" = skip ]
	core_parse_env_line ""
	[ "$CORE_KIND" = skip ]
}

@test "UC-BASH-SECRETS-N1 core_parse_env_line returns 2 on malformed lines" {
	local bad
	for bad in "no separator" "1KEY=v" "BAD-KEY=v" "=v" 'Q="open' "Q='open" 'Q="a"b"' "Q='" "export"; do
		run core_parse_env_line "$bad"
		[ "$status" -eq 2 ]
	done
}

@test "UC-BASH-SECRETS-01 core_valid_env_key accepts shell names" {
	core_valid_env_key API_TOKEN
	core_valid_env_key _x1
}

@test "UC-BASH-SECRETS-N1 core_valid_env_key rejects other names with 2" {
	run core_valid_env_key "kv/app#token"
	[ "$status" -eq 2 ]
	run core_valid_env_key ""
	[ "$status" -eq 2 ]
}

@test "UC-BASH-SECRETS-01 core_split_name splits path#key" {
	core_split_name "kv/app#token"
	[ "$CORE_PATH" = kv/app ] && [ "$CORE_KEY" = token ]
}

@test "UC-BASH-SECRETS-N1 core_split_name returns 2 without exactly one path and key" {
	local bad
	for bad in "kv/app" "#token" "kv/app#" "a#b#c" ""; do
		run core_split_name "$bad"
		[ "$status" -eq 2 ]
	done
}

@test "UC-BASH-SECRETS-01 core_in_list matches whole comma entries" {
	core_in_list kv/app "kv/other, kv/app"
	core_in_list kv/app "kv/app"
}

@test "UC-BASH-SECRETS-N1 core_in_list returns 4 for anything else" {
	run core_in_list kv/app "kv/application,kv"
	[ "$status" -eq 4 ]
	run core_in_list kv/app ""
	[ "$status" -eq 4 ]
	run core_in_list "" ","
	[ "$status" -eq 4 ]
}

@test "UC-BASH-I18N-01 ports dispatch LocalePort calls to LOCALE_IMPL" {
	stub_translate() { printf -v "$1" '%s' "$2|$3|$4"; }
	stub_negotiate() { printf -v "$1" '%s' "$2"; }
	LOCALE_IMPL=stub
	locale_translate out es greet.hello name=Ada
	[ "$out" = "es|greet.hello|name=Ada" ]
	locale_negotiate out es
	[ "$out" = es ]
}

@test "UC-BASH-SECRETS-01 ports dispatch SecretsPort calls to SECRETS_IMPL" {
	stub_get() { printf -v "$1" '%s' "value-of-$2"; }
	SECRETS_IMPL=stub
	secret_get out API_TOKEN
	[ "$out" = value-of-API_TOKEN ]
}

@test "UC-BASH-SECRETS-N1 ports propagate the adapter return code" {
	stub_get() { return 4; }
	SECRETS_IMPL=stub
	run secret_get out kv/app#token
	[ "$status" -eq 4 ]
}
