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
EVENTS_LOG="$TEST_DIR/events.log"
RELABEL_LOG="$TEST_DIR/restorecon.log"
SYSTEMCTL_LOG="$TEST_DIR/systemctl.log"
SERVICE_STATE=inactive
SELINUX_STATE=Disabled
RESTORECON_RC=0
mkdir -p "$TEST_DIR/run" "$TEST_DIR/cache"
no_match() { if grep -Eq -- "$1" "$2"; then printf 'FAIL: unexpected match %s in %s\n' "$1" "$2" >&2; exit 1; fi; }

setup_base() {
    rm -rf "$ZF_ZAPRET_BASE"
    mkdir -p "$ZF_ZAPRET_BASE/nfq2" "$ZF_ZAPRET_BASE/ip2net" "$ZF_ZAPRET_BASE/mdig" \
        "$ZF_ZAPRET_BASE/init.d/sysv/custom.d" "$ZF_ZAPRET_BASE/common" "$ZF_ZAPRET_BASE/lua"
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
    printf 'old stale lua\n' > "$ZF_ZAPRET_BASE/lua/zapret-old.lua"
    printf 'local custom\n' > "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/90-local-custom"
    printf '# zapret-sonar-strategy: general.bat\nFWTYPE=nftables\n' > "$ZF_ZAPRET_BASE/config"
    printf 'FWTYPE=nftables\nQNUM=200\nTABLE=zapret\n' > "$ZF_ZAPRET_BASE/.zapret-sonar-firewall"
    : > "$EVENTS_LOG"; : > "$RELABEL_LOG"; : > "$SYSTEMCTL_LOG"
}

make_upstream() {
    local mode="$1" root="$TEST_DIR/src/zapret2-v99" name
    rm -rf "$TEST_DIR/src"
    mkdir -p "$root/binaries/linux-x86_64" "$root/lua" "$root/init.d/sysv/custom.d" \
        "$root/common" "$root/ip2net" "$root/mdig" "$root/nfq2"
    if [[ "$mode" == bad ]]; then
        printf '#!/usr/bin/env bash\nexit 1\n' > "$root/binaries/linux-x86_64/nfqws2"
    else
        printf '#!/usr/bin/env bash\nprintf "new nfqws2\\n"\n' > "$root/binaries/linux-x86_64/nfqws2"
    fi
    for name in ip2net mdig; do
        printf '#!/usr/bin/env bash\nprintf "new %s\\n"\n' "$name" > "$root/binaries/linux-x86_64/$name"
    done
    chmod +x "$root/binaries/linux-x86_64/"*
    printf 'new common\n' > "$root/common/nft.sh"
    printf 'new lua\n' > "$root/lua/zapret-lib.lua"
    printf 'new lua2\n' > "$root/lua/zapret-antidpi.lua"
    printf '#!/bin/sh\n' > "$root/init.d/sysv/zapret2"
    printf 'upstream custom\n' > "$root/init.d/sysv/custom.d/10-upstream"
    printf 'default config\n' > "$root/config.default"
    tar -czf "$TEST_DIR/zapret2.tar.gz" -C "$TEST_DIR/src" zapret2-v99
    ( cd "$TEST_DIR/src" && sha256sum zapret2-v99/binaries/linux-x86_64/{nfqws2,ip2net,mdig} ) \
        > "$TEST_DIR/sha256sum.txt"
}

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"
_zf_require_root() { :; }
_zf_lock() { :; }
_zf_detect_arch() { printf 'linux-x86_64\n'; }
_zf_invalidate_update_caches() { :; }
chown() { :; }
getenforce() { printf '%s\n' "$SELINUX_STATE"; }
restorecon() {
    printf '%s\n' "$*" >> "$RELABEL_LOG"
    printf 'relabel %s\n' "$*" >> "$EVENTS_LOG"
    return "$RESTORECON_RC"
}
systemctl() {
    printf '%s\n' "$*" >> "$SYSTEMCTL_LOG"
    printf 'systemctl %s\n' "$*" >> "$EVENTS_LOG"
    case "$1" in
        is-active) printf '%s\n' "$SERVICE_STATE"; [[ "$SERVICE_STATE" == active ]] ;;
        stop|start) return 0 ;;
    esac
}
curl() {
    local out="" src
    while (( $# )); do
        if [[ "$1" == -o ]]; then out="$2"; shift 2; else shift; fi
    done
    [[ "$out" == *sha256sum.txt ]] && src="$TEST_DIR/sha256sum.txt" || src="$TEST_DIR/zapret2.tar.gz"
    cp "$src" "$out"
}

# 1. Успешное обновление: старые исчезнувшие файлы удаляются, config/маркер
#    и локальный custom.d сохраняются.
setup_base
SELINUX_STATE=Disabled
SERVICE_STATE=inactive
make_upstream ok
cmd_do_upgrade v99 >/dev/null
[[ "$($ZF_NFQWS)" == 'new nfqws2' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/lua/zapret-lib.lua")" == 'new lua' ]]
[[ -f "$ZF_ZAPRET_BASE/lua/zapret-antidpi.lua" ]]
[[ ! -e "$ZF_ZAPRET_BASE/lua/zapret-old.lua" ]]
[[ "$(cat "$ZF_ZAPRET_BASE/common/nft.sh")" == 'new common' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/config")" == $'# zapret-sonar-strategy: general.bat\nFWTYPE=nftables' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.zapret-sonar-firewall")" == $'FWTYPE=nftables\nQNUM=200\nTABLE=zapret' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/90-local-custom")" == 'local custom' ]]
[[ -f "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/10-upstream" ]]
[[ -f "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/50-sonar-udp-conntrack" ]]
no_match '^(start|stop)' "$SYSTEMCTL_LOG"
printf 'PASS: engine upgrade replaces the tree, drops vanished files and preserves managed data\n'

# 2. Активный сервис: SELinux relabel выполняется до запуска нового движка.
setup_base
SELINUX_STATE=Enforcing
SERVICE_STATE=active
make_upstream ok
cmd_do_upgrade v99 >/dev/null
grep -qF -- "-R -x $ZF_ZAPRET_BASE" "$RELABEL_LOG"
relabel_line=$(grep -n '^relabel ' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
start_line=$(grep -n '^systemctl start' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
[[ -n "$relabel_line" && -n "$start_line" && "$relabel_line" -lt "$start_line" ]]
printf 'PASS: SELinux contexts are restored before the new engine starts\n'

# 3. Неудачный старт/проверка нового движка откатывает точное дерево.
setup_base
SELINUX_STATE=Disabled
SERVICE_STATE=active
make_upstream ok
# новый nfqws2 проходит --version, но сервис не поднимается
systemctl() {
    printf '%s\n' "$*" >> "$SYSTEMCTL_LOG"
    printf 'systemctl %s\n' "$*" >> "$EVENTS_LOG"
    case "$1" in
        is-active) printf '%s\n' "$SERVICE_STATE"; [[ "$SERVICE_STATE" == active ]] ;;
        stop) return 0 ;;
        start)
            if grep -q 'new nfqws2' "$ZF_NFQWS" 2>/dev/null; then return 1; fi
            return 0
            ;;
    esac
}
set +e
out=$( ( cmd_do_upgrade v99 ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'прежнее дерево и сервис восстановлены'* ]]
[[ "$($ZF_NFQWS)" == 'old nfqws2' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/lua/zapret-lib.lua")" == 'old lua' ]]
[[ -f "$ZF_ZAPRET_BASE/lua/zapret-old.lua" ]]
[[ ! -e "$ZF_ZAPRET_BASE/lua/zapret-antidpi.lua" ]]
[[ "$(cat "$ZF_ZAPRET_BASE/config")" == $'# zapret-sonar-strategy: general.bat\nFWTYPE=nftables' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.zapret-sonar-firewall")" == $'FWTYPE=nftables\nQNUM=200\nTABLE=zapret' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/90-local-custom")" == 'local custom' ]]
[[ ! -e "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/50-sonar-udp-conntrack" ]]
# restorecon вызывается и при обычном откате (SELinux выключен — вызовов нет)
[[ ! -s "$RELABEL_LOG" ]]
printf 'PASS: failed new engine start restores the exact previous tree and service\n'

# 4. SELinux enforcing: откат восстанавливает контексты до запуска старого сервиса.
setup_base
SELINUX_STATE=Enforcing
SERVICE_STATE=active
make_upstream bad
set +e
out=$( ( cmd_do_upgrade v99 ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'новый nfqws2 не запускается'* ]]
[[ "$($ZF_NFQWS)" == 'old nfqws2' ]]
[[ -f "$ZF_ZAPRET_BASE/lua/zapret-old.lua" && ! -e "$ZF_ZAPRET_BASE/lua/zapret-antidpi.lua" ]]
[[ ! -e "$ZF_ZAPRET_BASE/init.d/sysv/custom.d/50-sonar-udp-conntrack" ]]
relabel_line=$(grep -n '^relabel ' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
start_line=$(grep -n '^systemctl start' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
[[ -n "$relabel_line" && -n "$start_line" && "$relabel_line" -lt "$start_line" ]]
printf 'PASS: rollback restores SELinux contexts before starting the old service\n'

# 5. SELinux активен без restorecon: отказ до остановки сервиса.
setup_base
SELINUX_STATE=Enforcing
SERVICE_STATE=active
make_upstream ok
command() {
    if [[ "${1:-}" == -v && "${2:-}" == restorecon ]]; then return 1; fi
    builtin command "$@"
}
set +e
out=$( ( cmd_do_upgrade v99 ) 2>&1 ); rc=$?
set -e
unset -f command
(( rc != 0 ))
[[ "$out" == *restorecon* ]]
no_match '^stop' "$SYSTEMCTL_LOG"
[[ "$($ZF_NFQWS)" == 'old nfqws2' ]]
[[ -f "$ZF_ZAPRET_BASE/lua/zapret-old.lua" && ! -e "$ZF_ZAPRET_BASE/lua/zapret-antidpi.lua" ]]
printf 'PASS: missing restorecon aborts engine upgrade before stopping the service\n'

# 6. Файл нового релиза вне списка движка не перезаписывает локальный файл.
setup_base
SELINUX_STATE=Disabled
SERVICE_STATE=inactive
make_upstream ok
printf 'local note\n' > "$ZF_ZAPRET_BASE/notes.txt"
printf 'upstream note\n' > "$TEST_DIR/src/zapret2-v99/notes.txt"
tar -czf "$TEST_DIR/zapret2.tar.gz" -C "$TEST_DIR/src" zapret2-v99
( cd "$TEST_DIR/src" && sha256sum zapret2-v99/binaries/linux-x86_64/{nfqws2,ip2net,mdig} ) \
    > "$TEST_DIR/sha256sum.txt"
set +e
out=$( ( cmd_do_upgrade v99 ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'конфликтующий с локальным файлом'* ]]
[[ "$(cat "$ZF_ZAPRET_BASE/notes.txt")" == 'local note' ]]
[[ "$($ZF_NFQWS)" == 'old nfqws2' ]]
printf 'PASS: upstream file collision outside engine items aborts upgrade before mutation\n'

# 7. Защищённые каталоги (zapret-sonar, .flowseal-releases) не перезаписываются
#    содержимым upstream-архива.
setup_base
SELINUX_STATE=Disabled
SERVICE_STATE=inactive
make_upstream ok
mkdir -p "$ZF_ZAPRET_BASE/zapret-sonar" "$ZF_ZAPRET_BASE/.flowseal-releases/keep"
printf 'local wrapper\n' > "$ZF_ZAPRET_BASE/zapret-sonar/marker"
printf 'local snapshot\n' > "$ZF_ZAPRET_BASE/.flowseal-releases/keep/file"
mkdir -p "$TEST_DIR/src/zapret2-v99/zapret-sonar" "$TEST_DIR/src/zapret2-v99/.flowseal-releases/spoof"
printf 'upstream wrapper\n' > "$TEST_DIR/src/zapret2-v99/zapret-sonar/marker"
printf 'upstream snapshot\n' > "$TEST_DIR/src/zapret2-v99/.flowseal-releases/spoof/file"
tar -czf "$TEST_DIR/zapret2.tar.gz" -C "$TEST_DIR/src" zapret2-v99
( cd "$TEST_DIR/src" && sha256sum zapret2-v99/binaries/linux-x86_64/{nfqws2,ip2net,mdig} ) \
    > "$TEST_DIR/sha256sum.txt"
cmd_do_upgrade v99 >/dev/null
[[ "$(cat "$ZF_ZAPRET_BASE/zapret-sonar/marker")" == 'local wrapper' ]]
[[ "$(cat "$ZF_ZAPRET_BASE/.flowseal-releases/keep/file")" == 'local snapshot' ]]
[[ ! -e "$ZF_ZAPRET_BASE/.flowseal-releases/spoof" ]]
printf 'PASS: upstream archive cannot overwrite protected wrapper or snapshots\n'
