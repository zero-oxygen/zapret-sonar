#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

export ZF_LIBRARY_MODE=1
export ZF_ZAPRET_BASE="$TEST_DIR/zapret"
export ZF_RUNTIME_DIR="$TEST_DIR/run"
export ZF_UPDATE_CACHE_DIR="$TEST_DIR/cache"
mkdir -p "$ZF_ZAPRET_BASE/nfq2" "$ZF_ZAPRET_BASE/ip2net" "$ZF_ZAPRET_BASE/mdig" \
    "$ZF_ZAPRET_BASE/init.d/sysv/custom.d" "$ZF_ZAPRET_BASE/common" "$ZF_ZAPRET_BASE/lua" "$ZF_RUNTIME_DIR"
for name in nfqws2 ip2net mdig; do
    case "$name" in
        nfqws2) dest="$ZF_ZAPRET_BASE/nfq2/$name" ;;
        *) dest="$ZF_ZAPRET_BASE/$name/$name" ;;
    esac
    printf '#!/usr/bin/env bash\nprintf "old %s\\n"\n' "$name" > "$dest"
    chmod +x "$dest"
done
printf 'old common\n' > "$ZF_ZAPRET_BASE/common/nft.sh"
printf 'old lua\n' > "$ZF_ZAPRET_BASE/lua/zapret-lib.lua"

root="$TEST_DIR/zapret2-v99"
mkdir -p "$root/binaries/linux-x86_64" "$root/lua" "$root/init.d/sysv/custom.d" \
    "$root/common" "$root/ip2net" "$root/mdig" "$root/nfq2"
for name in nfqws2 ip2net mdig; do
    printf '#!/usr/bin/env bash\nprintf "new %s\\n"\n' "$name" > "$root/binaries/linux-x86_64/$name"
    chmod +x "$root/binaries/linux-x86_64/$name"
done
printf 'new common\n' > "$root/common/nft.sh"
printf 'new lua\n' > "$root/lua/zapret-lib.lua"
printf 'new lua2\n' > "$root/lua/zapret-antidpi.lua"
printf '#!/bin/sh\n' > "$root/init.d/sysv/zapret2"
tar -czf "$TEST_DIR/zapret2.tar.gz" -C "$TEST_DIR" zapret2-v99
( cd "$TEST_DIR" && sha256sum zapret2-v99/binaries/linux-x86_64/{nfqws2,ip2net,mdig} ) > "$TEST_DIR/sha256sum.txt"

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"
_zf_require_root() { :; }
_zf_lock() { :; }
_zf_detect_arch() { printf 'linux-x86_64\n'; }
_zf_invalidate_update_caches() { :; }
curl() {
    local out="" src
    while (( $# )); do
        if [[ "$1" == -o ]]; then out="$2"; shift 2; else shift; fi
    done
    [[ "$out" == *sha256sum.txt ]] && src="$TEST_DIR/sha256sum.txt" || src="$TEST_DIR/zapret2.tar.gz"
    cp "$src" "$out"
}
systemctl() {
    case "$1" in
        is-active) printf 'inactive\n'; return 3 ;;
        stop|start) printf '%s\n' "$1" >> "$TEST_DIR/systemctl.log" ;;
    esac
}

cmd_do_upgrade v99 >/dev/null
[[ "$($ZF_NFQWS)" == 'new nfqws2' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/lua/zapret-lib.lua")" == 'new lua' ]]
[[ -f "$ZF_ZAPRET_BASE/lua/zapret-antidpi.lua" ]]
[[ "$(cat "$ZF_ZAPRET_BASE/common/nft.sh")" == 'new common' ]]
[[ -x "$ZF_ZAPRET_BASE/ip2net/ip2net" ]]
[[ "$($ZF_ZAPRET_BASE/ip2net/ip2net)" == 'new ip2net' ]]
[[ ! -e "$TEST_DIR/systemctl.log" ]]
printf 'PASS: engine upgrade replaces the zapret2 tree and preserves an inactive service\n'
