# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# core: pure functions. No I/O, no environment, no clock, no side effect on source.
# Results go to a caller-named variable (first argument) or to CORE_* globals, so
# callers keep error details without a subshell. Locals are prefixed with __ so a
# caller's variable name never collides with them. Runs on bash 3.2 and later.
# Return codes follow the contract: 0 ok, 2 bad input.

readonly CORE_EXIT_OK=0
readonly CORE_EXIT_RUNTIME=1
readonly CORE_EXIT_BAD_INPUT=2
readonly CORE_EXIT_MISSING=3
readonly CORE_EXIT_DENIED=4
readonly CORE_DEFAULT_TAG=en

readonly __CORE_UPPER=ABCDEFGHIJKLMNOPQRSTUVWXYZ
readonly __CORE_LOWER=abcdefghijklmnopqrstuvwxyz

core_trim() {
	# usage: core_trim <outvar> <value>; strips surrounding whitespace
	local __value="$2"
	__value="${__value#"${__value%%[![:space:]]*}"}"
	__value="${__value%"${__value##*[![:space:]]}"}"
	printf -v "$1" '%s' "$__value"
}

core_case() {
	# usage: core_case <outvar> lower|upper <value>; ASCII letters only
	local __from="$__CORE_UPPER" __to="$__CORE_LOWER" __value="$3" __result="" __char __rest __i
	if [ "$2" = upper ]; then
		__from="$__CORE_LOWER"
		__to="$__CORE_UPPER"
	fi
	for ((__i = 0; __i < ${#__value}; __i++)); do
		__char="${__value:__i:1}"
		__rest="${__from%%"$__char"*}"
		if [ "${#__rest}" -lt "${#__from}" ]; then
			__char="${__to:${#__rest}:1}"
		fi
		__result+="$__char"
	done
	printf -v "$1" '%s' "$__result"
}

core_normalize_tag() {
	# usage: core_normalize_tag <outvar> <raw>
	# es_MX.UTF-8 -> es-MX, EN -> en, C / POSIX / empty -> "" (no preference).
	# Anything else that is not <language>[-<REGION>] returns 2.
	local __raw="$2" __lang __region="" __pattern='^[A-Za-z]{2,3}([-_][A-Za-z]{2})?$'
	__raw="${__raw%%.*}"
	__raw="${__raw%%@*}"
	case "$__raw" in
	"" | C | POSIX)
		printf -v "$1" '%s' ""
		return "$CORE_EXIT_OK"
		;;
	esac
	if ! [[ "$__raw" =~ $__pattern ]]; then
		return "$CORE_EXIT_BAD_INPUT"
	fi
	__lang="${__raw%%[-_]*}"
	core_case __lang lower "$__lang"
	if [ "${#__raw}" -gt "${#__lang}" ]; then
		core_case __region upper "${__raw:${#__lang}+1}"
		__region="-$__region"
	fi
	printf -v "$1" '%s' "$__lang$__region"
}

core_locale_chain() {
	# usage: core_locale_chain <tag>; sets CORE_CHAIN to exact -> base language -> en, no duplicates
	local __tag="$1" __base="${1%%-*}"
	CORE_CHAIN=()
	if [ -n "$__tag" ]; then
		CORE_CHAIN+=("$__tag")
	fi
	if [ -n "$__base" ] && [ "$__base" != "$__tag" ]; then
		CORE_CHAIN+=("$__base")
	fi
	if [ "$__base" != "$CORE_DEFAULT_TAG" ]; then
		CORE_CHAIN+=("$CORE_DEFAULT_TAG")
	fi
}

core_format() {
	# usage: core_format <outvar> <template> [name=value...]
	# Replaces each {name}; values are inserted verbatim and never rescanned.
	# Unknown or unterminated placeholder returns 2 with CORE_ERROR_VAR set.
	local __out="$1" __rest="$2" __result="" __var __value __found __pair
	shift 2
	CORE_ERROR_VAR=""
	while [[ "$__rest" == *"{"* ]]; do
		__result+="${__rest%%"{"*}"
		__rest="${__rest#*"{"}"
		if [[ "$__rest" != *"}"* ]]; then
			CORE_ERROR_VAR="$__rest"
			return "$CORE_EXIT_BAD_INPUT"
		fi
		__var="${__rest%%"}"*}"
		__rest="${__rest#*"}"}"
		__found=0
		for __pair in "$@"; do
			if [ "${__pair%%=*}" = "$__var" ]; then
				__value="${__pair#*=}"
				__found=1
			fi
		done
		if [ "$__found" -eq 0 ]; then
			CORE_ERROR_VAR="$__var"
			return "$CORE_EXIT_BAD_INPUT"
		fi
		__result+="$__value"
	done
	printf -v "$__out" '%s' "$__result$__rest"
}

core_parse_property_line() {
	# usage: core_parse_property_line <line>
	# Sets CORE_KIND=skip for blank and # comment lines, else CORE_KIND=pair with
	# CORE_KEY and CORE_VALUE (\n in the value becomes a newline). Returns 2 when
	# the line is not key=value with a key of [A-Za-z0-9._-].
	local __line __pattern='^[A-Za-z0-9._-]+$'
	core_trim __line "$1"
	CORE_KIND=skip
	CORE_KEY=""
	CORE_VALUE=""
	case "$__line" in
	"" | "#"*) return "$CORE_EXIT_OK" ;;
	*=*) ;;
	*) return "$CORE_EXIT_BAD_INPUT" ;;
	esac
	CORE_KEY="${__line%%=*}"
	if ! [[ "$CORE_KEY" =~ $__pattern ]]; then
		return "$CORE_EXIT_BAD_INPUT"
	fi
	CORE_VALUE="${__line#*=}"
	CORE_VALUE="${CORE_VALUE//\\n/$'\n'}"
	CORE_KIND=pair
}

core_valid_env_key() {
	# usage: core_valid_env_key <key>; 0 when the key is a shell variable name, else 2
	local __pattern='^[A-Za-z_][A-Za-z0-9_]*$'
	if [[ "$1" =~ $__pattern ]]; then
		return "$CORE_EXIT_OK"
	fi
	return "$CORE_EXIT_BAD_INPUT"
}

core_parse_env_line() {
	# usage: core_parse_env_line <line>
	# Grammar: blank | # comment | [export ]KEY=VALUE, VALUE unquoted, 'single' or
	# "double" quoted, no interpolation. Sets CORE_KIND (skip|pair), CORE_KEY,
	# CORE_VALUE. Returns 2 on a malformed line.
	local __line __quote
	core_trim __line "$1"
	CORE_KIND=skip
	CORE_KEY=""
	CORE_VALUE=""
	case "$__line" in
	"" | "#"*) return "$CORE_EXIT_OK" ;;
	"export "*) core_trim __line "${__line#export }" ;;
	esac
	case "$__line" in
	*=*) ;;
	*) return "$CORE_EXIT_BAD_INPUT" ;;
	esac
	core_trim CORE_KEY "${__line%%=*}"
	if ! core_valid_env_key "$CORE_KEY"; then
		return "$CORE_EXIT_BAD_INPUT"
	fi
	core_trim CORE_VALUE "${__line#*=}"
	__quote="${CORE_VALUE:0:1}"
	case "$__quote" in
	"'" | '"')
		CORE_VALUE="${CORE_VALUE:1}"
		if [[ "$CORE_VALUE" != *"$__quote" ]]; then
			return "$CORE_EXIT_BAD_INPUT"
		fi
		CORE_VALUE="${CORE_VALUE%"$__quote"}"
		if [[ "$CORE_VALUE" == *"$__quote"* ]]; then
			return "$CORE_EXIT_BAD_INPUT"
		fi
		;;
	esac
	CORE_KIND=pair
}

core_mask() {
	# usage: core_mask <outvar> <value>; first 4 chars + **** when longer than 8, else ****
	if [ "${#2}" -gt 8 ]; then
		printf -v "$1" '%s****' "${2:0:4}"
	else
		printf -v "$1" '%s' '****'
	fi
}

core_split_name() {
	# usage: core_split_name <name>; <path>#<key> -> CORE_PATH, CORE_KEY; returns 2 otherwise
	CORE_PATH=""
	CORE_KEY=""
	case "$1" in
	?*"#"?*) ;;
	*) return "$CORE_EXIT_BAD_INPUT" ;;
	esac
	CORE_PATH="${1%%#*}"
	CORE_KEY="${1#*#}"
	if [[ "$CORE_KEY" == *"#"* ]]; then
		return "$CORE_EXIT_BAD_INPUT"
	fi
}

core_in_list() {
	# usage: core_in_list <item> <comma-list>; 0 when the item is one of the entries, else 4
	local __entry __list="$2,"
	while [ -n "$__list" ]; do
		core_trim __entry "${__list%%,*}"
		__list="${__list#*,}"
		if [ -n "$__entry" ] && [ "$__entry" = "$1" ]; then
			return "$CORE_EXIT_OK"
		fi
	done
	return "$CORE_EXIT_DENIED"
}

core_valid_name() {
	# usage: core_valid_name <outvar> <raw>; trimmed greeting name, blank returns 2
	local __name
	core_trim __name "$2"
	if [ -z "$__name" ]; then
		return "$CORE_EXIT_BAD_INPUT"
	fi
	printf -v "$1" '%s' "$__name"
}
