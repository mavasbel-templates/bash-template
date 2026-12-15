# shellcheck shell=bash
# ports: the function contracts adapters implement. The composition root sets
# LOCALE_IMPL and SECRETS_IMPL to an adapter's function prefix; these
# dispatchers hold no logic. Return codes: 0 ok, 2 bad input, 3 missing, 4 denied.

# LocalePort
#   <impl>_translate <outvar> <tag> <key> [name=value...]
#     Looks the key up along core_locale_chain <tag> (exact -> base -> en) and
#     fills the {name} placeholders. 0 ok; 3 key missing in the whole chain;
#     2 malformed bundle or missing placeholder variable.
#   <impl>_negotiate <outvar> <tag...>
#     First accepted tag (exact, then its base language) the adapter has a
#     bundle for; en when none. Always 0.
#   On failure both set LOCALE_ERROR (missing_key | malformed | missing_var)
#   and LOCALE_ERROR_DETAIL (the key, file:line, or variable name; never a value).
locale_translate() { "${LOCALE_IMPL:?}_translate" "$@"; }
locale_negotiate() { "${LOCALE_IMPL:?}_negotiate" "$@"; }

# SecretsPort
#   <impl>_get <outvar> <name>
#     Puts the secret value into <outvar>; callers print only core_mask of it.
#     0 ok; 2 invalid name or malformed source (detail: line number or path);
#     3 missing source, key or dependency; 4 denied path, after one stderr line
#     "audit event=secret-denied path=<path>".
#   On failure sets SECRETS_ERROR (invalid_name | malformed_line |
#   malformed_json | file_unset | file_missing | missing | denied | jq_missing)
#   and SECRETS_ERROR_DETAIL (name, path or line number; never a value).
secret_get() { "${SECRETS_IMPL:?}_get" "$@"; }
