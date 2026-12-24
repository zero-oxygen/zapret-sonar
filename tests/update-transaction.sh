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
LOG="$TEST_DIR/events.log"
SYSTEMCTL_LOG="$TEST_DIR/systemctl.log"
SERVICE_STATE=inactive
mkdir -p "$ZF_ZAPRET_BASE" "$TEST_DIR/run" "$TEST_DIR/cache"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert_no_match() {
    local pattern="$1" file="$2"
    if grep -Eq -- "$pattern" "$file"; then fail "unexpected match '$pattern' in $file"; fi
}

mkdir -p "$TEST_DIR/source/bin" "$TEST_DIR/source/lists" "$TEST_DIR/source/lua"
printf '@echo off\n"%%BIN%%winws2.exe" --wf-tcp-out=443 --dpi-desync=fake\n' > "$TEST_DIR/source/general.bat"
printf 'lua\n' > "$TEST_DIR/source/lua/blobs.lua"
: > "$TEST_DIR/source/bin/fake.bin"
printf '203.0.113.113/32\n' > "$TEST_DIR/source/lists/ipset-all.txt"
tar -czf "$TEST_DIR/flowseal.tar.gz" -C "$TEST_DIR" source

setup_base() {
    rm -rf "$ZF_ZAPRET_BASE/.flowseal-releases" "$ZF_ZAPRET_BASE/flowseal-current" \
        "$ZF_ZAPRET_BASE/.flowseal-stage."* "$ZF_ZAPRET_BASE/nfq2" \
        "$ZF_ZAPRET_BASE/.flowseal-version" "$ZF_ZAPRET_BASE/.zapret-sonar-firewall"
    mkdir -p "$ZF_ZAPRET_BASE/.flowseal-releases/old/strategies" \
        "$ZF_ZAPRET_BASE/.flowseal-releases/old/bin" \
        "$ZF_ZAPRET_BASE/.flowseal-releases/old/lists" \
        "$ZF_ZAPRET_BASE/nfq2"
    ln -s '.flowseal-releases/old' "$ZF_ZAPRET_BASE/flowseal-current"
    printf '1.0.0\n' > "$ZF_ZAPRET_BASE/.flowseal-version"
    printf '# zapret-sonar-strategy: general.bat\n# zapret-sonar-gamefilter: off\n# zapret-sonar-ipset: none\n' > "$ZF_ZAPRET_BASE/config"
    printf '@echo off\n"%%BIN%%winws2.exe" --wf-tcp-out=443 --dpi-desync=fake\n' \
        > "$ZF_ZAPRET_BASE/.flowseal-releases/old/strategies/general.bat"
    : > "$ZF_ZAPRET_BASE/.flowseal-releases/old/bin/fake.bin"
    printf '203.0.113.113/32\n' > "$ZF_ZAPRET_BASE/.flowseal-releases/old/lists/ipset-all.txt"
    printf '#!/usr/bin/env bash\nprintf "github version v1.0.9 (test)\\n"\n' > "$ZF_ZAPRET_BASE/nfq2/nfqws2"
    chmod +x "$ZF_ZAPRET_BASE/nfq2/nfqws2"
    : > "$LOG"
    : > "$SYSTEMCTL_LOG"
}

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"
need_root() { return 0; }
_zf_lock() { :; }
chown() { :; }
_zf_github_latest_tag() { printf '2.5.0\n'; }
curl() {
    local out=""
    while (( $# )); do
        if [[ "$1" == "-o" ]]; then out="$2"; shift 2; else shift; fi
    done
    cp "$TEST_DIR/flowseal.tar.gz" "$out"
}
systemctl() {
    printf '%s\n' "$*" >> "$SYSTEMCTL_LOG"
    case "$1" in
        is-active) printf '%s\n' "$SERVICE_STATE"; [[ "$SERVICE_STATE" == active ]] ;;
        *) return 0 ;;
    esac
}

# 1. Неактивный сервис: успешное обновление только рендерит конфиг.
setup_base
SERVICE_STATE=inactive
cmd_render() {
    printf 'render %s %s\n' "$1" "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" >> "$LOG"
}
cmd_apply() {
    printf 'apply %s\n' "$1" >> "$LOG"
    return 1
}
cmd_update --force >/dev/null
grep -q '^render general.bat' "$LOG"
assert_no_match '^apply( |$)' "$LOG"
assert_no_match '^(start|restart|stop)' "$SYSTEMCTL_LOG"
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 2.5.0 ]]
[[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/2.5.0-* ]]
printf 'PASS: inactive service stays inactive after a successful update\n'

# 2. Активный сервис: обновление применяет конфиг через cmd_apply.
setup_base
SERVICE_STATE=active
cmd_render() { printf 'render\n' >> "$LOG"; }
cmd_apply() {
    printf 'apply %s %s\n' "$1" "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" >> "$LOG"
}
cmd_update --force >/dev/null
grep -q '^apply general.bat .flowseal-releases/2.5.0-' "$LOG"
assert_no_match '^render( |$)' "$LOG"
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 2.5.0 ]]
printf 'PASS: active service applies the strategy from the new release\n'

# 3. Неудачное применение откатывает набор и не запускает остановленный сервис.
setup_base
SERVICE_STATE=inactive
cmd_render() {
    local cur; cur=$(readlink "$ZF_ZAPRET_BASE/flowseal-current")
    printf 'render %s %s\n' "$1" "$cur" >> "$LOG"
    [[ "$cur" == .flowseal-releases/2.5.0-* ]] && return 1
    return 0
}
cmd_apply() { printf 'apply\n' >> "$LOG"; return 1; }
if ( cmd_update --force ) >/dev/null 2>&1; then
    printf 'FAIL: failed apply reported success\n' >&2
    exit 1
fi
[[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/old ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 1.0.0 ]]
[[ "$(find "$ZF_ZAPRET_BASE/.flowseal-releases" -mindepth 1 -maxdepth 1 -type d | wc -l)" == 1 ]]
assert_no_match '^render general.bat \.flowseal-releases/old$' "$LOG"
assert_no_match '^(start|restart|stop)' "$SYSTEMCTL_LOG"
printf 'PASS: failed update restores the old release without starting the inactive service\n'

# 4. Сбой mktemp для версии запускает тот же откат и возвращает точный
#    конфиг с ownership marker, не пересобирая стратегию.
setup_base
SERVICE_STATE=inactive
printf '# zapret-sonar-strategy: general.bat\nFWTYPE=nftables\nQNUM=300\n# local-keep\n' > "$ZF_ZAPRET_BASE/config"
printf 'FWTYPE=nftables\nQNUM=300\nTABLE=zapret\n' > "$ZF_ZAPRET_BASE/.zapret-sonar-firewall"
cp -a "$ZF_ZAPRET_BASE/config" "$TEST_DIR/config.before"
cp -a "$ZF_ZAPRET_BASE/.zapret-sonar-firewall" "$TEST_DIR/marker.before"
cmd_render() {
    printf 'render %s\n' "$1" >> "$LOG"
    printf '# zapret-sonar-strategy: general.bat\nFWTYPE=nftables\nQNUM=401\n' > "$ZF_ZAPRET_BASE/config"
    printf 'FWTYPE=nftables\nQNUM=401\nTABLE=zapret\n' > "$ZF_ZAPRET_BASE/.zapret-sonar-firewall"
}
cmd_apply() { printf 'apply\n' >> "$LOG"; return 1; }
mktemp() {
    case "${1:-}" in
        */.flowseal-version.*) return 1 ;;
    esac
    command mktemp "$@"
}
set +e
out=$(cmd_update --force 2>&1); rc=$?
set -e
unset -f mktemp
(( rc != 0 ))
[[ "$out" == *'не удалось записать версию Flowseal'* ]]
[[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/old ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 1.0.0 ]]
cmp -s "$ZF_ZAPRET_BASE/config" "$TEST_DIR/config.before"
cmp -s "$ZF_ZAPRET_BASE/.zapret-sonar-firewall" "$TEST_DIR/marker.before"
[[ "$(find "$ZF_ZAPRET_BASE/.flowseal-releases" -mindepth 1 -maxdepth 1 -type d | wc -l)" == 1 ]]
assert_no_match '^apply( |$)' "$LOG"
assert_no_match '^(start|restart|stop)' "$SYSTEMCTL_LOG"
printf 'PASS: version write failure rolls back the update transaction with exact config and marker\n'

# 5. Ошибка API: обновление завершается ошибкой без перехода на main.
setup_base
SERVICE_STATE=inactive
_zf_github_latest_tag() { return 1; }
set +e
out=$(cmd_update --force 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не удалось получить версию Flowseal'* ]]
[[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/old ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 1.0.0 ]]
assert_no_match 'main' "$LOG"
printf 'PASS: GitHub API failure does not fall back to the main branch\n'
_zf_github_latest_tag() { printf '2.5.0\n'; }

# 6. Повторные неудачные попытки сохраняют старый набор и версию.
for attempt in 1 2; do
    setup_base
    cmd_render() { [[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" != .flowseal-releases/2.5.0-* ]]; }
    if ( cmd_update --force ) >/dev/null 2>&1; then
        printf 'FAIL: failed update attempt %d reported success\n' "$attempt" >&2
        exit 1
    fi
    [[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/old ]]
    [[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 1.0.0 ]]
    [[ "$(find "$ZF_ZAPRET_BASE/.flowseal-releases" -mindepth 1 -maxdepth 1 -type d | wc -l)" == 1 ]]
done
printf 'PASS: repeated failed updates preserve the old release and version\n'

# 8. .flowseal-version в виде каталога: mv -Tf не даёт ложного успеха.
setup_base
SERVICE_STATE=inactive
rm -f "$ZF_ZAPRET_BASE/.flowseal-version"
mkdir "$ZF_ZAPRET_BASE/.flowseal-version"
cmd_render() { printf 'render %s\n' "$1" >> "$LOG"; }
set +e
out=$(cmd_update --force 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не удалось зафиксировать версию Flowseal'* ]]
[[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/old ]]
[[ "$(find "$ZF_ZAPRET_BASE/.flowseal-releases" -mindepth 1 -maxdepth 1 -type d | wc -l)" == 1 ]]
printf 'PASS: directory at .flowseal-version does not produce a false success\n'

# 9. Активный сервис: откат возвращает точный конфиг и перезапускает сервис.
setup_base
SERVICE_STATE=active
printf '# zapret-sonar-strategy: general.bat\nFWTYPE=nftables\nQNUM=300\n# local-keep\n' > "$ZF_ZAPRET_BASE/config"
printf 'FWTYPE=nftables\nQNUM=300\nTABLE=zapret\n' > "$ZF_ZAPRET_BASE/.zapret-sonar-firewall"
cp -a "$ZF_ZAPRET_BASE/config" "$TEST_DIR/config.before"
cp -a "$ZF_ZAPRET_BASE/.zapret-sonar-firewall" "$TEST_DIR/marker.before"
cmd_apply() {
    printf 'apply %s\n' "$1" >> "$LOG"
    printf '# zapret-sonar-strategy: general.bat\nFWTYPE=nftables\nQNUM=401\n' > "$ZF_ZAPRET_BASE/config"
    printf 'FWTYPE=nftables\nQNUM=401\nTABLE=zapret\n' > "$ZF_ZAPRET_BASE/.zapret-sonar-firewall"
}
cmd_render() { printf 'render\n' >> "$LOG"; }
mktemp() {
    case "${1:-}" in
        */.flowseal-version.*) return 1 ;;
    esac
    command mktemp "$@"
}
set +e
out=$(cmd_update --force 2>&1); rc=$?
set -e
unset -f mktemp
(( rc != 0 ))
[[ "$out" == *'не удалось записать версию Flowseal'* ]]
[[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" == .flowseal-releases/old ]]
cmp -s "$ZF_ZAPRET_BASE/config" "$TEST_DIR/config.before"
cmp -s "$ZF_ZAPRET_BASE/.zapret-sonar-firewall" "$TEST_DIR/marker.before"
grep -q '^apply general.bat' "$LOG"
grep -q '^restart ' "$SYSTEMCTL_LOG"
printf 'PASS: active service update rollback restores config and restarts service\n'

# 7. Неудачный откат сообщается явно.
setup_base
SERVICE_STATE=inactive
cmd_render() { [[ "$(readlink "$ZF_ZAPRET_BASE/flowseal-current")" != .flowseal-releases/2.5.0-* ]]; }
cmd_apply() { return 1; }
zf_restore_flowseal_tree() { return 1; }
if output=$(cmd_update --force 2>&1); then
    printf 'FAIL: update with failed rollback reported success\n' >&2
    exit 1
fi
[[ "$output" == *'автоматический откат набора Flowseal не удался'* ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-version")" == 1.0.0 ]]
printf 'PASS: failed Flowseal rollback is reported explicitly\n'
