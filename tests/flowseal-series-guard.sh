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

tree="$ZF_ZAPRET_BASE/flowseal-current"
mkdir -p "$tree/strategies" "$tree/bin" "$tree/lists" "$tree/lua" "$ZF_ZAPRET_BASE/nfq2" "$ZF_RUNTIME_DIR"
printf '@echo off\n"%%BIN%%winws2.exe" --wf-tcp-out=443 --lua-desync=fake:blob=quic_google\n' > "$tree/strategies/general.bat"
printf '@echo off\ninvalid\n' > "$tree/strategies/general (BROKEN).bat"
printf 'lua\n' > "$tree/lua/blobs.lua"
printf '#!/usr/bin/env bash\nprintf "github version v1.0.9 (test)\\n"\n' > "$ZF_ZAPRET_BASE/nfq2/nfqws2"
chmod +x "$ZF_ZAPRET_BASE/nfq2/nfqws2"
printf '1.10.4\n' > "$ZF_ZAPRET_BASE/.flowseal-version"

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"

# Current backend is zapret2: it accepts Flowseal 2.x and refuses other series.
[[ "$ZF_FLOWSEAL_SUPPORTED_MAJOR" == 2 ]]
[[ "$(zf_flowseal_major 2.0.0)" == 2 ]]
[[ "$(zf_flowseal_major v2.1.3)" == 2 ]]
! zf_flowseal_major main >/dev/null 2>&1
zf_flowseal_version_supported 2.0.0
zf_flowseal_version_supported v2.0.0
! zf_flowseal_version_supported 1.10.4
! zf_flowseal_version_supported 3.0.0
! zf_flowseal_version_supported main

# Tree generation detection: v1 winws.exe vs v2 (lua/ or winws2.exe).
v1_tree="$TEST_DIR/v1tree"
mkdir -p "$v1_tree/strategies"
printf '@echo off\n"%%BIN%%winws.exe" --new\n' > "$v1_tree/strategies/general.bat"
[[ "$(zf_flowseal_tree_major "$v1_tree")" == 1 ]]
[[ "$(zf_flowseal_tree_major "$tree")" == 2 ]]
rm -rf "$tree/lua"
[[ "$(zf_flowseal_tree_major "$tree")" == 2 ]]
mkdir -p "$tree/lua"
printf 'lua\n' > "$tree/lua/blobs.lua"

# Update check presents a future Flowseal series as incompatible and keeps
# offering a supported update.
mkdir -p "$ZF_UPDATE_CACHE_DIR"
write_cache() {
    printf 'check_state=ok\nflowseal_local=1.10.4\nflowseal_remote=%s\nzapret_local=v1.0.9\nzapret_remote=v1.0.9\nsonar_remote=1.4.1\nlast_check=%s\n' \
        "$1" "$(date +%s)" > "$ZF_UPDATE_CACHE_DIR/update-check"
}
write_cache 2.0.0
status=$(_zf_update_status)
[[ "$status" == *"стратегии 2.0.0 (у вас 1.10.4)"* ]]
notify=$(_zf_update_notify)
[[ "$notify" == *"sudo sonar update"* ]]
write_cache 3.0.0
status=$(_zf_update_status)
[[ "$status" == *несовместимы* ]]
[[ "$status" != *"стратегии 3.0.0 (у вас"* ]]
notify=$(_zf_update_notify)
[[ "$notify" == *несовместимы* ]]
[[ "$notify" != *"sudo sonar update"* ]]
printf 'PASS: update check marks unsupported Flowseal series as incompatible\n'

# sonar update refuses an unsupported Flowseal series before downloading.
printf '2.0.0\n' > "$ZF_ZAPRET_BASE/.flowseal-version"
need_root() { return 0; }
_zf_lock() { :; }
_zf_github_latest_tag() { printf '3.0.0\n'; }
set +e
out=$(cmd_update --force 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *несовместим* ]]
[[ "$out" == *'текущий набор не тронут'* ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 2.0.0 ]]
stage_left=$(compgen -G "$ZF_ZAPRET_BASE/.flowseal-stage.*" || true)
[[ -z "$stage_left" ]]
printf 'PASS: sonar update refuses an unsupported Flowseal series without touching the current set\n'

# validate shows the translator reason for a failing strategy in human output.
set +e
validate_out=$(cmd_validate 2>&1); rc=$?
set -e
(( rc == 1 ))
[[ "$validate_out" == *'не найден вызов winws2.exe'* ]]
printf 'PASS: validate prints the translator reason\n'
