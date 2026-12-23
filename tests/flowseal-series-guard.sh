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
mkdir -p "$tree/strategies" "$tree/bin" "$tree/lists" "$ZF_ZAPRET_BASE/nfq" "$ZF_RUNTIME_DIR"
printf '@echo off\n"%%BIN%%winws.exe" --wf-tcp=443 --dpi-desync=fake\n' > "$tree/strategies/general.bat"
printf '@echo off\ninvalid\n' > "$tree/strategies/general (BROKEN).bat"
printf '#!/usr/bin/env bash\nprintf "github version v72.13 (test)\\n"\n' > "$ZF_ZAPRET_BASE/nfq/nfqws"
chmod +x "$ZF_ZAPRET_BASE/nfq/nfqws"
printf '1.10.4\n' > "$ZF_ZAPRET_BASE/.flowseal-version"

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"

[[ "$(zf_flowseal_major 1.10.4)" == 1 ]]
[[ "$(zf_flowseal_major v2.0.0)" == 2 ]]
! zf_flowseal_major main >/dev/null 2>&1
zf_flowseal_version_supported 1.10.4
zf_flowseal_version_supported v1.10.4
! zf_flowseal_version_supported 2.0.0
! zf_flowseal_version_supported main

# Tree generation detection: v1 winws.exe vs v2 (lua/ or winws2.exe).
[[ "$(zf_flowseal_tree_major "$tree")" == 1 ]]
v2_tree="$TEST_DIR/v2tree"
mkdir -p "$v2_tree/strategies" "$v2_tree/lua"
printf '@echo off\nstart "%%BIN%%winws2.exe" --new\n' > "$v2_tree/strategies/general.bat"
[[ "$(zf_flowseal_tree_major "$v2_tree")" == 2 ]]
rm -rf "$v2_tree/lua"
[[ "$(zf_flowseal_tree_major "$v2_tree")" == 2 ]]
printf '@echo off\n"%%BIN%%winws.exe" --new\n' > "$v2_tree/strategies/general.bat"
[[ "$(zf_flowseal_tree_major "$v2_tree")" == 1 ]]

# Update check presents Flowseal 2.x as incompatible instead of offering an update.
mkdir -p "$ZF_UPDATE_CACHE_DIR"
printf 'check_state=ok\nflowseal_local=1.10.4\nflowseal_remote=2.0.0\nzapret_local=v72.13\nzapret_remote=v72.13\nsonar_remote=1.4.1\nlast_check=%s\n' \
    "$(date +%s)" > "$ZF_UPDATE_CACHE_DIR/update-check"
status=$(_zf_update_status)
[[ "$status" == *несовместимы* ]]
[[ "$status" != *"стратегии 2.0.0 (у вас"* ]]
notify=$(_zf_update_notify)
[[ "$notify" == *несовместимы* ]]
[[ "$notify" != *"sudo sonar update"* ]]
printf 'PASS: update check marks Flowseal 2.x as incompatible\n'

# sonar update refuses Flowseal 2.x before downloading or touching the active set.
need_root() { return 0; }
_zf_lock() { :; }
_zf_github_latest_tag() { printf '2.0.0\n'; }
before_link=$(readlink "$tree" 2>/dev/null || true)
set +e
out=$(cmd_update --force 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *несовместим* ]]
[[ "$out" == *'текущий набор не тронут'* ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 1.10.4 ]]
[[ "$(readlink "$tree" 2>/dev/null || true)" == "$before_link" ]]
stage_left=$(compgen -G "$ZF_ZAPRET_BASE/.flowseal-stage.*" || true)
[[ -z "$stage_left" ]]
printf 'PASS: sonar update refuses Flowseal 2.x without touching the current set\n'

# validate shows the translator reason for a failing strategy in human output.
set +e
validate_out=$(cmd_validate 2>&1); rc=$?
set -e
(( rc == 1 ))
[[ "$validate_out" == *'не найден вызов winws.exe'* ]]
printf 'PASS: validate prints the translator reason\n'
