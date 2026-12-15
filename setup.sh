#!/usr/bin/env bash
# install entry (outside the runtime hexagon). Idempotent; writes a receipt for uninstall.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"

usage() {
	printf 'usage: %s [--prefix <dir>]\n' "$0"
}

while [ "$#" -gt 0 ]; do
	case "$1" in
	--prefix)
		[ "$#" -ge 2 ] || {
			printf 'error: --prefix requires a value\n' >&2
			exit 2
		}
		PREFIX="$2"
		shift 2
		;;
	--prefix=*)
		PREFIX="${1#--prefix=}"
		shift
		;;
	--help | -h)
		usage
		exit 0
		;;
	*)
		printf 'error: unknown option: %s\n' "$1" >&2
		exit 2
		;;
	esac
done

LIB_DIR="$PREFIX/lib/bash-template"
BIN_DIR="$PREFIX/bin"
RECEIPT="$LIB_DIR/receipt"

# Every installed file, relative to the repository and to $LIB_DIR.
FILES=(
	bin/bashctl
	lib/core.sh
	lib/ports.sh
	lib/composition.sh
	lib/adapters/locale_properties.sh
	lib/adapters/locale_embedded.sh
	lib/adapters/secrets_envfile.sh
	lib/adapters/secrets_vault_shape.sh
	locales/en.properties
	locales/es.properties
)

mkdir -p "$LIB_DIR/bin" "$LIB_DIR/lib/adapters" "$LIB_DIR/locales" "$BIN_DIR"
: >"$RECEIPT"
for file in "${FILES[@]}"; do
	mode=0644
	if [ "$file" = bin/bashctl ]; then
		mode=0755
	fi
	install -m "$mode" "$ROOT/$file" "$LIB_DIR/$file"
	printf '%s\n' "$LIB_DIR/$file" >>"$RECEIPT"
done
ln -sfn "$LIB_DIR/bin/bashctl" "$BIN_DIR/bashctl"
printf '%s\n' "$BIN_DIR/bashctl" >>"$RECEIPT"

printf 'installed bashctl into %s\n' "$PREFIX"
printf 'add %s to PATH if needed\n' "$BIN_DIR"
