#!/usr/bin/env bash
# CI tools: pinned versions, sha256-verified, installed into $HOME/.local/bin.
# Linux x86_64 only (the CI runner). Exits non-zero on any download or checksum failure.
set -euo pipefail

if [ "$(uname -s)-$(uname -m)" != Linux-x86_64 ]; then
	echo "error: ci_tools.sh supports Linux x86_64 only" >&2
	exit 1
fi

PREFIX="$HOME/.local"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

# file|url|sha256 (bats-core publishes no checksum; its archive digest was measured once)
while IFS='|' read -r file url sum; do
	curl -fsSL --retry 3 -o "$file" "$url"
	printf '%s  %s\n' "$sum" "$file" >>SHA256SUMS
done <<'EOF'
shfmt|https://github.com/mvdan/sh/releases/download/v3.15.0/shfmt_v3.15.0_linux_amd64|f2492d84c0608cccadabf7b1f94f0b669352f17c5d19ecac5f1418b6835f5e41
shellcheck.tar.xz|https://github.com/koalaman/shellcheck/releases/download/v0.12.0/shellcheck-v0.12.0.linux.x86_64.tar.xz|28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754
bats.tar.gz|https://github.com/bats-core/bats-core/archive/refs/tags/v1.14.0.tar.gz|bb537b70b15b732f6d8827dd6578e3d8ce166636ce1f18ea9a074184fcce9177
jq|https://github.com/jqlang/jq/releases/download/jq-1.8.2/jq-linux-amd64|b1c22172dd303f3be49e935aa56aa48a8b7a46e0bc838b4997d3bb451495870f
EOF

if command -v sha256sum >/dev/null 2>&1; then
	sha256sum -c SHA256SUMS
else
	shasum -a 256 -c SHA256SUMS
fi

mkdir -p "$PREFIX/bin"
install -m 0755 shfmt "$PREFIX/bin/shfmt"
install -m 0755 jq "$PREFIX/bin/jq"
tar -xJf shellcheck.tar.xz
install -m 0755 shellcheck-v0.12.0/shellcheck "$PREFIX/bin/shellcheck"
tar -xzf bats.tar.gz
bash bats-core-1.14.0/install.sh "$PREFIX"

if [ -n "${GITHUB_PATH:-}" ]; then
	echo "$PREFIX/bin" >>"$GITHUB_PATH"
fi
echo "ci tools: installed in $PREFIX/bin"
