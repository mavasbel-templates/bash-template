#!/usr/bin/env bash
# uninstall entry (outside the runtime hexagon). Removes exactly what setup.sh recorded.
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local}"
LIB_DIR="$PREFIX/lib/bash-template"
RECEIPT="$LIB_DIR/receipt"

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
RECEIPT="$LIB_DIR/receipt"

if [ ! -f "$RECEIPT" ]; then
	printf 'nothing to uninstall under %s\n' "$PREFIX"
	exit 0
fi

while IFS= read -r path; do
	[ -n "$path" ] || continue
	rm -f -- "$path"
done <"$RECEIPT"

rm -f -- "$RECEIPT"
rmdir "$LIB_DIR/bin" "$LIB_DIR/lib/adapters" "$LIB_DIR/lib" "$LIB_DIR/locales" "$LIB_DIR" 2>/dev/null || true
printf 'uninstalled bashctl from %s\n' "$PREFIX"
