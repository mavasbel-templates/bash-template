# shellcheck shell=bash
# bash-core: pure helpers. No side effects on source.
# UC-BASH-01 happy path; UC-BASH-N1 documented exit codes.

readonly CTL_EXIT_USAGE=2

ctl_die() {
	# usage: ctl_die <exit-code> <message...>
	local code="$1"
	shift
	printf 'error: %s\n' "$*" >&2
	return "$code"
}

ctl_trim() {
	# usage: ctl_trim <value>; prints the value without surrounding whitespace
	local value="$1"
	value="${value#"${value%%[![:space:]]*}"}"
	value="${value%"${value##*[![:space:]]}"}"
	printf '%s' "$value"
}

ctl_greet() {
	# usage: ctl_greet <name>; empty or blank name is a usage error
	local name
	name="$(ctl_trim "$1")"
	if [ -z "$name" ]; then
		ctl_die "$CTL_EXIT_USAGE" "name must not be empty or blank"
		return
	fi
	printf 'Hello, %s!\n' "$name"
}
