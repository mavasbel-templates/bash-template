#!/usr/bin/env bash
# bash-composition: install entry. Idempotent; writes a receipt for uninstall.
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
			printf 'error: --prefix requires a value\n' >&2; exit 2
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

mkdir -p "$LIB_DIR/bin" "$LIB_DIR/lib" "$BIN_DIR"
install -m 0755 "$ROOT/bin/bashctl" "$LIB_DIR/bin/bashctl"
install -m 0644 "$ROOT/lib/common.sh" "$LIB_DIR/lib/common.sh"
ln -sfn "$LIB_DIR/bin/bashctl" "$BIN_DIR/bashctl"

printf '%s\n' "$BIN_DIR/bashctl" "$LIB_DIR/bin/bashctl" "$LIB_DIR/lib/common.sh" >"$RECEIPT"
printf 'installed bashctl into %s\n' "$PREFIX"
printf 'add %s to PATH if needed\n' "$BIN_DIR"
