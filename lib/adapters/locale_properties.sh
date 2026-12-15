# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# LocalePort adapter: bundles are files <LOCALE_PROPERTIES_DIR>/<tag>.properties
# with key=value lines, # comments and {name} placeholders (see core_parse_property_line).
# Construction parameter: LOCALE_PROPERTIES_DIR (set by the composition root).

locale_properties_lookup() {
	# usage: locale_properties_lookup <outvar> <tag> <key>; 0 found, 3 not found, 2 malformed file
	local __file="$LOCALE_PROPERTIES_DIR/$2.properties" __line __number=0 __found=1 __value=""
	while IFS= read -r __line || [ -n "$__line" ]; do
		__number=$((__number + 1))
		if ! core_parse_property_line "$__line"; then
			LOCALE_ERROR=malformed
			LOCALE_ERROR_DETAIL="$2.properties:$__number"
			return "$CORE_EXIT_BAD_INPUT"
		fi
		if [ "$CORE_KIND" = pair ] && [ "$CORE_KEY" = "$3" ]; then
			__value="$CORE_VALUE"
			__found=0
		fi
	done <"$__file"
	if [ "$__found" -ne 0 ]; then
		return "$CORE_EXIT_MISSING"
	fi
	printf -v "$1" '%s' "$__value"
}

locale_properties_translate() {
	# usage: locale_properties_translate <outvar> <tag> <key> [name=value...]
	local __out="$1" __key="$3" __tag __template="" __rc
	core_locale_chain "$2"
	shift 3
	for __tag in "${CORE_CHAIN[@]}"; do
		if [ ! -f "$LOCALE_PROPERTIES_DIR/$__tag.properties" ]; then
			continue
		fi
		__rc=0
		locale_properties_lookup __template "$__tag" "$__key" || __rc=$?
		if [ "$__rc" -eq "$CORE_EXIT_BAD_INPUT" ]; then
			return "$__rc"
		fi
		if [ "$__rc" -eq 0 ]; then
			if ! core_format "$__out" "$__template" "$@"; then
				LOCALE_ERROR=missing_var
				LOCALE_ERROR_DETAIL="$CORE_ERROR_VAR"
				return "$CORE_EXIT_BAD_INPUT"
			fi
			return "$CORE_EXIT_OK"
		fi
	done
	LOCALE_ERROR=missing_key
	LOCALE_ERROR_DETAIL="$__key"
	return "$CORE_EXIT_MISSING"
}

locale_properties_negotiate() {
	# usage: locale_properties_negotiate <outvar> <tag...>
	local __out="$1" __tag
	shift
	for __tag in "$@"; do
		if [ -n "$__tag" ] && [ -f "$LOCALE_PROPERTIES_DIR/$__tag.properties" ]; then
			printf -v "$__out" '%s' "$__tag"
			return "$CORE_EXIT_OK"
		fi
		if [ -n "$__tag" ] && [ -f "$LOCALE_PROPERTIES_DIR/${__tag%%-*}.properties" ]; then
			printf -v "$__out" '%s' "${__tag%%-*}"
			return "$CORE_EXIT_OK"
		fi
	done
	printf -v "$__out" '%s' "$CORE_DEFAULT_TAG"
}
