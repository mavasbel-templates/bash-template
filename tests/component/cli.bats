#!/usr/bin/env bats
# shellcheck disable=SC2034,SC2154 # tests set port globals and read outvars filled by sourced functions
# Component tier: bin/bashctl's use cases (cli_dispatch) with fake adapters at
# LocalePort and SecretsPort. No bundle file, no secrets file, no jq.

setup() {
	ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	# shellcheck source=../../bin/bashctl
	. "$ROOT/bin/bashctl"
	set +u

	fake_locale_translate() {
		local out="$1" tag="$2" key="$3"
		shift 3
		if [ "$key" = "${FAKE_MISSING_KEY:-}" ]; then
			LOCALE_ERROR=missing_key
			LOCALE_ERROR_DETAIL="$key"
			return 3
		fi
		printf -v "$out" '[%s] %s %s' "$tag" "$key" "$*"
	}
	fake_locale_negotiate() {
		local out="$1"
		shift
		case "${1:-}" in
		es*) printf -v "$out" '%s' es ;;
		*) printf -v "$out" '%s' en ;;
		esac
	}
	fake_secrets_get() {
		case "$2" in
		API_TOKEN)
			printf -v "$1" '%s' example-token-not-real
			;;
		denied#key)
			printf 'audit event=secret-denied path=%s\n' denied >&2
			SECRETS_ERROR=denied
			SECRETS_ERROR_DETAIL=denied
			return 4
			;;
		*)
			SECRETS_ERROR=missing
			SECRETS_ERROR_DETAIL="$2"
			return 3
			;;
		esac
	}
	LOCALE_IMPL=fake_locale
	LOCALE_FALLBACK_IMPL=fake_locale
	SECRETS_IMPL=fake_secrets
	CLI_TAG=en
}

@test "UC-BASH-01 greet prints the greeting key with the trimmed name" {
	run cli_dispatch greet --name "  Ada "
	[ "$status" -eq 0 ]
	[ "$output" = "[en] greet.hello name=Ada" ]
}

@test "UC-BASH-N1 unknown option, missing value and blank name exit 2" {
	run cli_dispatch greet --bogus
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.unknown_option option=--bogus"* ]]
	run cli_dispatch greet --name
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.option_value option=--name"* ]]
	run cli_dispatch greet --name " "
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.blank_name"* ]]
	run cli_dispatch greet
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.missing_option option=--name"* ]]
	run cli_dispatch
	[ "$status" -eq 2 ]
	run cli_dispatch nope
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.unknown_command command=nope"* ]]
}

@test "UC-BASH-I18N-01 greet --lang negotiates through LocalePort" {
	run cli_dispatch greet --name Ada --lang es_MX.UTF-8
	[ "$status" -eq 0 ]
	[ "$output" = "[es] greet.hello name=Ada" ]
	run cli_dispatch greet --lang=fr --name=Ada
	[ "$output" = "[en] greet.hello name=Ada" ]
}

@test "UC-BASH-I18N-01 help and version are translated keys" {
	run cli_dispatch --help
	[ "$output" = "[en] usage.text " ]
	run cli_dispatch greet --help
	[ "$output" = "[en] usage.text " ]
	run cli_dispatch secret --help
	[ "$output" = "[en] usage.text " ]
	run cli_dispatch version
	[ "$output" = "[en] version.line version=0.1.0" ]
}

@test "UC-BASH-I18N-N1 invalid --lang exits 2" {
	run cli_dispatch greet --name Ada --lang "!!"
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.invalid_locale tag=!!"* ]]
	run cli_dispatch greet --name Ada --lang C
	[ "$status" -eq 2 ]
	run cli_dispatch greet --name Ada --lang
	[ "$status" -eq 2 ]
}

@test "UC-BASH-I18N-N1 a translation missing in the whole chain exits 3 via the fallback" {
	FAKE_MISSING_KEY=greet.hello
	run cli_dispatch greet --name Ada
	[ "$status" -eq 3 ]
	[[ "$output" == *"error.translation_missing detail=greet.hello"* ]]
	FAKE_MISSING_KEY=error.unknown_option
	run cli_dispatch greet --bogus
	[ "$status" -eq 3 ]
}

@test "UC-BASH-SECRETS-01 secret check prints only the masked value" {
	run cli_dispatch secret check API_TOKEN
	[ "$status" -eq 0 ]
	[ "$output" = "[en] secret.masked name=API_TOKEN masked=exam****" ]
	[[ "$output" != *"example-token-not-real"* ]]
}

@test "UC-BASH-SECRETS-N1 a missing secret exits 3 without a value" {
	run cli_dispatch secret check OTHER
	[ "$status" -eq 3 ]
	[[ "$output" == *"error.secret_missing detail=OTHER"* ]]
}

@test "UC-BASH-SECRETS-N1 a denied path exits 4 after the audit line" {
	run cli_dispatch secret check "denied#key"
	[ "$status" -eq 4 ]
	[[ "$output" == *"audit event=secret-denied path=denied"* ]]
	[[ "$output" == *"error.secret_denied detail=denied"* ]]
}

@test "UC-BASH-SECRETS-N1 secret argument errors exit 2" {
	run cli_dispatch secret
	[ "$status" -eq 2 ]
	run cli_dispatch secret fetch
	[ "$status" -eq 2 ]
	[[ "$output" == *"command=secret fetch"* ]]
	run cli_dispatch secret check
	[ "$status" -eq 2 ]
	[[ "$output" == *"error.missing_argument argument=name"* ]]
	run cli_dispatch secret check --bogus
	[ "$status" -eq 2 ]
	run cli_dispatch secret check API_TOKEN extra
	[ "$status" -eq 2 ]
	[[ "$output" == *"option=extra"* ]]
}
