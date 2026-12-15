# shellcheck shell=bash disable=SC2034 # results are globals read by the modules that source this one
# composition root: the only module that reads the environment. Sources core,
# ports and adapters, then wires one LocalePort and one SecretsPort adapter.
#   LOCALE_BACKEND=properties|embedded (default properties), LOCALE_DIR (default <root>/locales)
#   APP_LOCALE, else LC_ALL, else LANG: first one that is a locale tag (C and POSIX are skipped)
#   SECRETS_BACKEND=envfile|vault-shape (default envfile), SECRETS_FILE, SECRETS_ALLOWED_PATHS

COMPOSITION_LIB_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
# shellcheck source=core.sh
. "$COMPOSITION_LIB_DIR/core.sh"
# shellcheck source=ports.sh
. "$COMPOSITION_LIB_DIR/ports.sh"
# shellcheck source=adapters/locale_properties.sh
. "$COMPOSITION_LIB_DIR/adapters/locale_properties.sh"
# shellcheck source=adapters/locale_embedded.sh
. "$COMPOSITION_LIB_DIR/adapters/locale_embedded.sh"
# shellcheck source=adapters/secrets_envfile.sh
. "$COMPOSITION_LIB_DIR/adapters/secrets_envfile.sh"
# shellcheck source=adapters/secrets_vault_shape.sh
. "$COMPOSITION_LIB_DIR/adapters/secrets_vault_shape.sh"

composition_wire() {
	# usage: composition_wire <root>
	# Sets LOCALE_IMPL, LOCALE_FALLBACK_IMPL (reports LocalePort failures),
	# SECRETS_IMPL, their construction parameters and COMPOSITION_TAG (requested
	# tag from the environment, "" for none). Returns 2 on an invalid backend with
	# COMPOSITION_ERROR (error key) and COMPOSITION_ERROR_VALUE set; a locale
	# adapter stays wired to report it.
	local __raw __tag
	LOCALE_FALLBACK_IMPL=locale_embedded
	LOCALE_IMPL=locale_embedded
	COMPOSITION_TAG=""
	case "${LOCALE_BACKEND:-properties}" in
	properties)
		LOCALE_IMPL=locale_properties
		LOCALE_PROPERTIES_DIR="${LOCALE_DIR:-$1/locales}"
		;;
	embedded) ;;
	*)
		COMPOSITION_ERROR=error.locale_backend
		COMPOSITION_ERROR_VALUE="$LOCALE_BACKEND"
		return "$CORE_EXIT_BAD_INPUT"
		;;
	esac
	for __raw in "${APP_LOCALE:-}" "${LC_ALL:-}" "${LANG:-}"; do
		__tag=""
		core_normalize_tag __tag "$__raw" || true
		if [ -n "$__tag" ]; then
			COMPOSITION_TAG="$__tag"
			break
		fi
	done
	case "${SECRETS_BACKEND:-envfile}" in
	envfile)
		SECRETS_IMPL=secrets_envfile
		SECRETS_ENVFILE_PATH="${SECRETS_FILE:-}"
		;;
	vault-shape)
		SECRETS_IMPL=secrets_vault_shape
		SECRETS_VAULT_PATH="${SECRETS_FILE:-}"
		SECRETS_VAULT_ALLOWED="${SECRETS_ALLOWED_PATHS:-}"
		;;
	*)
		COMPOSITION_ERROR=error.secrets_backend
		COMPOSITION_ERROR_VALUE="$SECRETS_BACKEND"
		return "$CORE_EXIT_BAD_INPUT"
		;;
	esac
}
