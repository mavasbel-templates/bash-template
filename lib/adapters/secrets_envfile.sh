# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# SecretsPort adapter: a dotenv file (grammar: core_parse_env_line); the last
# assignment of a key wins. Construction parameter: SECRETS_ENVFILE_PATH.

secrets_envfile_get() {
	# usage: secrets_envfile_get <outvar> <name>
	local __out="$1" __name="$2" __file="$SECRETS_ENVFILE_PATH" __line __number=0 __found=1 __value=""
	if ! core_valid_env_key "$__name"; then
		SECRETS_ERROR=invalid_name
		SECRETS_ERROR_DETAIL="$__name"
		return "$CORE_EXIT_BAD_INPUT"
	fi
	if [ -z "$__file" ]; then
		SECRETS_ERROR=file_unset
		SECRETS_ERROR_DETAIL=""
		return "$CORE_EXIT_MISSING"
	fi
	if [ ! -f "$__file" ]; then
		SECRETS_ERROR=file_missing
		SECRETS_ERROR_DETAIL="$__file"
		return "$CORE_EXIT_MISSING"
	fi
	while IFS= read -r __line || [ -n "$__line" ]; do
		__number=$((__number + 1))
		if ! core_parse_env_line "$__line"; then
			SECRETS_ERROR=malformed_line
			SECRETS_ERROR_DETAIL="$__number"
			return "$CORE_EXIT_BAD_INPUT"
		fi
		if [ "$CORE_KIND" = pair ] && [ "$CORE_KEY" = "$__name" ]; then
			__value="$CORE_VALUE"
			__found=0
		fi
	done <"$__file"
	if [ "$__found" -ne 0 ]; then
		SECRETS_ERROR=missing
		SECRETS_ERROR_DETAIL="$__name"
		return "$CORE_EXIT_MISSING"
	fi
	printf -v "$__out" '%s' "$__value"
}
