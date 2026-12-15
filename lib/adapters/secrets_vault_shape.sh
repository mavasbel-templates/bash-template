# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# SecretsPort adapter: a JSON file shaped like Vault KV-v2 read responses,
# {"<path>": {"data": {"data": {"<key>": "<value>"}, "metadata": {...}}}}.
# Secret name is <path>#<key>. Reads the file with jq; no network, no SDK.
# Construction parameters: SECRETS_VAULT_PATH, SECRETS_VAULT_ALLOWED (comma list).

readonly SECRETS_VAULT_QUERY='
if type != "object" then "shape"
elif has($p) | not then "missing"
elif (.[$p] | type == "object" and (.data | type) == "object" and (.data.data | type) == "object") | not then "shape"
elif .[$p].data.data | has($k) | not then "missing"
elif (.[$p].data.data[$k] | type) != "string" then "shape"
else "ok:" + .[$p].data.data[$k] + "."
end'

secrets_vault_shape_get() {
	# usage: secrets_vault_shape_get <outvar> <path#key>
	local __out="$1" __name="$2" __path __key __result
	if ! core_split_name "$__name"; then
		SECRETS_ERROR=invalid_name
		SECRETS_ERROR_DETAIL="$__name"
		return "$CORE_EXIT_BAD_INPUT"
	fi
	__path="$CORE_PATH"
	__key="$CORE_KEY"
	if ! core_in_list "$__path" "$SECRETS_VAULT_ALLOWED"; then
		printf 'audit event=secret-denied path=%s\n' "$__path" >&2
		SECRETS_ERROR=denied
		SECRETS_ERROR_DETAIL="$__path"
		return "$CORE_EXIT_DENIED"
	fi
	if ! command -v jq >/dev/null 2>&1; then
		SECRETS_ERROR=jq_missing
		SECRETS_ERROR_DETAIL=jq
		return "$CORE_EXIT_MISSING"
	fi
	if [ -z "$SECRETS_VAULT_PATH" ]; then
		SECRETS_ERROR=file_unset
		SECRETS_ERROR_DETAIL=""
		return "$CORE_EXIT_MISSING"
	fi
	if [ ! -f "$SECRETS_VAULT_PATH" ]; then
		SECRETS_ERROR=file_missing
		SECRETS_ERROR_DETAIL="$SECRETS_VAULT_PATH"
		return "$CORE_EXIT_MISSING"
	fi
	# jq stderr is dropped: a parse error message can quote file content.
	if ! __result="$(jq -j --arg p "$__path" --arg k "$__key" "$SECRETS_VAULT_QUERY" "$SECRETS_VAULT_PATH" 2>/dev/null)"; then
		__result=shape
	fi
	case "$__result" in
	ok:*)
		__result="${__result#ok:}"
		printf -v "$__out" '%s' "${__result%.}"
		return "$CORE_EXIT_OK"
		;;
	missing)
		SECRETS_ERROR=missing
		SECRETS_ERROR_DETAIL="$__name"
		return "$CORE_EXIT_MISSING"
		;;
	esac
	SECRETS_ERROR=malformed_json
	SECRETS_ERROR_DETAIL="$SECRETS_VAULT_PATH"
	return "$CORE_EXIT_BAD_INPUT"
}
