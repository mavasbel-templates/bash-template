# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# LocalePort adapter: the en bundle as data inside the program, so messages
# still print when no bundle file can be read. Same grammar as en.properties;
# tests/live keeps both key sets equal.

readonly LOCALE_EMBEDDED_EN='usage.text=usage: bashctl <command> [options]\n\ncommands:\n  greet --name <name> [--lang <tag>]   print a localised greeting\n  secret check <name>                  print a secret, masked\n  version                              print the template version\n\nexit codes:\n  0 success\n  1 runtime error\n  2 bad input\n  3 missing resource or dependency\n  4 denied (audited)
greet.hello=Hello, {name}!
version.line=bash-template {version}
secret.masked={name}={masked}
error.line=error: {message}
error.missing_command=missing command (try --help)
error.unknown_command=unknown command: {command}
error.unknown_option=unknown option: {option}
error.option_value={option} requires a value
error.missing_option=missing required option {option}
error.missing_argument=missing argument <{argument}>
error.blank_name=name must not be empty or blank
error.invalid_locale=invalid locale tag: {tag}
error.locale_backend=invalid LOCALE_BACKEND: {value}
error.secrets_backend=invalid SECRETS_BACKEND: {value}
error.translation_missing=translation missing: {detail}
error.bundle_malformed=malformed locale bundle at {detail}
error.placeholder_missing=missing placeholder variable: {detail}
error.secret_invalid_name=invalid secret name: {detail}
error.secret_malformed_line=malformed secrets file at line {detail}
error.secret_malformed_json=malformed secrets JSON in {detail}
error.secret_file_unset=SECRETS_FILE is not set
error.secret_file_missing=secrets file not found: {detail}
error.secret_missing=secret not found: {detail}
error.secret_denied=secret path denied: {detail}
error.secret_jq_missing=required dependency not found: {detail}'

locale_embedded_translate() {
	# usage: locale_embedded_translate <outvar> <tag> <key> [name=value...]
	# Only en is embedded, and en ends every chain, so the tag never changes the result.
	local __out="$1" __key="$3" __rest="$LOCALE_EMBEDDED_EN"$'\n' __template="" __found=1
	shift 3
	while [ -n "$__rest" ]; do
		core_parse_property_line "${__rest%%$'\n'*}"
		__rest="${__rest#*$'\n'}"
		if [ "$CORE_KIND" = pair ] && [ "$CORE_KEY" = "$__key" ]; then
			__template="$CORE_VALUE"
			__found=0
		fi
	done
	if [ "$__found" -ne 0 ]; then
		LOCALE_ERROR=missing_key
		LOCALE_ERROR_DETAIL="$__key"
		return "$CORE_EXIT_MISSING"
	fi
	if ! core_format "$__out" "$__template" "$@"; then
		LOCALE_ERROR=missing_var
		LOCALE_ERROR_DETAIL="$CORE_ERROR_VAR"
		return "$CORE_EXIT_BAD_INPUT"
	fi
}

locale_embedded_negotiate() {
	# usage: locale_embedded_negotiate <outvar> <tag...>; only en is embedded
	printf -v "$1" '%s' "$CORE_DEFAULT_TAG"
}
