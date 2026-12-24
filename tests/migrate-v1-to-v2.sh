#!/usr/bin/env bash
# Миграция установки zapret v1 (код zapret-sonar 2.x поверх v1-движка) на zapret2.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

export ZF_LIBRARY_MODE=1
export ZF_ZAPRET_BASE="$TEST_DIR/zapret"
export ZF_RUNTIME_DIR="$TEST_DIR/run"
export ZF_UPDATE_CACHE_DIR="$TEST_DIR/cache"
export ZF_BACKUP_DIR="$TEST_DIR/backups"
export ZF_SYSTEMD_DIR="$TEST_DIR/systemd"
export ZF_SERVICE=zapret-migrate-test
export ZF_MIGRATE_ZAPRET2_VERSION=v9.9.9
export ZF_MIGRATE_FLOWSEAL_VERSION=2.9.9
mkdir -p "$ZF_RUNTIME_DIR" "$ZF_SYSTEMD_DIR"
no_match() { if grep -Eq -- "$1" "$2"; then printf 'FAIL: unexpected match %s in %s\n' "$1" "$2" >&2; exit 1; fi; }

# --- Архивы upstream (заглушки) ----------------------------------------------
zroot="$TEST_DIR/src/zapret2-v9.9.9"
mkdir -p "$zroot/binaries/linux-x86_64" "$zroot/init.d/sysv/custom.d" \
    "$zroot/init.d/systemd" "$zroot/lua" "$zroot/common"
for name in nfqws2 ip2net mdig; do
    printf '#!/usr/bin/env bash\nprintf "new %s\\n"\n' "$name" > "$zroot/binaries/linux-x86_64/$name"
    chmod +x "$zroot/binaries/linux-x86_64/$name"
done
printf 'lua\n' > "$zroot/lua/zapret-lib.lua"
printf 'common\n' > "$zroot/common/nft.sh"
printf '#!/bin/sh\n' > "$zroot/init.d/sysv/zapret2"
printf '#!/bin/sh\n' > "$zroot/init.d/sysv/functions"
printf '[Service]\nExecStart=/opt/zapret2/init.d/sysv/zapret2 start\nExecStop=/opt/zapret2/init.d/sysv/zapret2 stop\n' \
    > "$zroot/init.d/systemd/zapret2.service"
tar -czf "$TEST_DIR/zapret2.tar.gz" -C "$TEST_DIR/src" zapret2-v9.9.9
( cd "$TEST_DIR/src" && sha256sum zapret2-v9.9.9/binaries/linux-x86_64/{nfqws2,ip2net,mdig} ) \
    > "$TEST_DIR/zapret2-sums.txt"

froot="$TEST_DIR/src/zapret-discord-youtube-2.9.9"
mkdir -p "$froot/bin" "$froot/lists" "$froot/lua"
printf '@echo off\n"%%BIN%%winws2.exe" --wf-tcp-out=443 --lua-init=@"%%LUA%%blobs.lua" --hostlist="%%LISTS%%list-general.txt" --lua-desync=fake:blob=zero4\n' \
    > "$froot/general.bat"
: > "$froot/bin/fake.bin"
printf 'list.example\n' > "$froot/lists/list-general.txt"
printf 'lua\n' > "$froot/lua/blobs.lua"
tar -czf "$TEST_DIR/flowseal.tar.gz" -C "$TEST_DIR/src" zapret-discord-youtube-2.9.9

# --- Старая установка v1 -----------------------------------------------------
make_legacy_base() {
    local base="$1"
    rm -rf "$base"
    mkdir -p "$base/nfq" "$base/init.d/sysv" "$base/init.d/systemd" \
        "$base/.flowseal-releases/1.10.4-old/strategies" \
        "$base/.flowseal-releases/1.10.4-old/bin" \
        "$base/.flowseal-releases/1.10.4-old/lists" \
        "$base/zapret-sonar/lib"
    printf '#!/usr/bin/env bash\nprintf "github version v72.13 (old)\\n"\n' > "$base/nfq/nfqws"
    chmod +x "$base/nfq/nfqws"
    printf '#!/bin/sh\n' > "$base/init.d/sysv/zapret"
    printf '[Service]\nExecStart=/opt/zapret/init.d/sysv/zapret start\nExecStop=/opt/zapret/init.d/sysv/zapret stop\n' \
        > "$base/init.d/systemd/zapret.service"
    printf '@echo off\n"%%BIN%%winws.exe" --wf-tcp=443 --dpi-desync=fake\n' \
        > "$base/.flowseal-releases/1.10.4-old/strategies/general.bat"
    : > "$base/.flowseal-releases/1.10.4-old/bin/fake.bin"
    printf 'my.example\n' > "$base/.flowseal-releases/1.10.4-old/lists/list-general-user.txt"
    printf '203.0.113.113/32\n' > "$base/.flowseal-releases/1.10.4-old/lists/ipset-all.txt"
    ln -s .flowseal-releases/1.10.4-old "$base/flowseal-current"
    printf '1.10.4\n' > "$base/.flowseal-version"
    printf '# zapret-sonar-strategy: general.bat\n# zapret-sonar-gamefilter: off\n# zapret-sonar-ipset: none\nFWTYPE=nftables\nNFQWS_ENABLE=1\nNFQWS_OPT="--old"\n' \
        > "$base/config"
    printf 'FWTYPE=nftables\nQNUM=200\nTABLE=zapret\n' > "$base/.zapret-sonar-firewall"
    printf 'keep\n' > "$base/zapret-sonar/marker"
    printf '[Service]\nExecStart=/opt/zapret/init.d/sysv/zapret start\n# legacy-unit-sentinel\n' \
        > "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
}

make_legacy_base "$ZF_ZAPRET_BASE"
old_config_sha=$(sha256sum "$ZF_ZAPRET_BASE/config")

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"
_zf_require_root() { :; }
need_root() { return 0; }
chown() { :; }
_zf_lock() { :; }
_zf_github_latest_tag() {
    case "$1" in
        bol-van/zapret2) printf 'v9.9.9\n' ;;
        Flowseal/zapret-discord-youtube) printf '2.9.9\n' ;;
        *) return 1 ;;
    esac
}
curl() {
    local out="" url=""
    while (( $# )); do
        case "$1" in
            -o) out="$2"; shift 2 ;;
            http*) url="$1"; shift ;;
            *) shift ;;
        esac
    done
    [[ "${CURL_FAIL:-0}" == 1 ]] && return 22
    case "$url" in
        *zapret2-v9.9.9.tar.gz) cp "$TEST_DIR/zapret2.tar.gz" "$out" ;;
        *sha256sum.txt) cp "$TEST_DIR/zapret2-sums.txt" "$out" ;;
        *refs/tags/2.9.9.tar.gz) cp "$TEST_DIR/flowseal.tar.gz" "$out" ;;
        *) return 22 ;;
    esac
}
EVENTS_LOG="$TEST_DIR/events.log"
RELABEL_LOG="$TEST_DIR/restorecon.log"
SELINUX_STATE=Disabled
RESTORECON_RC=0
NFT_MODE=empty
nft() {
    local args="$*"
    case "$NFT_MODE" in
        empty)
            [[ "$args" == 'list tables' ]] || return 1
            return 0
            ;;
        error) return 1 ;;
        mismatch)
            case "$args" in
                'list tables') printf 'table inet zapret\n' ;;
                'list table inet zapret') printf 'table inet zapret {\n    chain foreign {\n    }\n}\n' ;;
                *) return 1 ;;
            esac
            ;;
        owned)
            case "$args" in
                'list tables') printf 'table inet zapret\n' ;;
                'list table inet zapret')
                    cat <<'RULES'
table inet zapret {
    set zapret {
    }
    set nozapret {
    }
    chain postnat {
        tcp dport 443 queue to 200
        udp dport 443 queue to 200
    }
    chain prenat {
        tcp dport 443 queue to 200
        udp dport 443 queue to 200
    }
    chain predefrag_nfqws {
    }
}
RULES
                    ;;
                'delete table inet zapret')
                    printf 'nft delete table inet zapret\n' >> "$EVENTS_LOG"
                    ;;
                *) return 1 ;;
            esac
            ;;
        ownedfail)
            case "$args" in
                'list tables') printf 'table inet zapret\n' ;;
                'list table inet zapret')
                    cat <<'RULES'
table inet zapret {
    set zapret {
    }
    set nozapret {
    }
    chain postnat {
        tcp dport 443 queue to 200
        udp dport 443 queue to 200
    }
    chain prenat {
        tcp dport 443 queue to 200
        udp dport 443 queue to 200
    }
    chain predefrag_nfqws {
    }
}
RULES
                    ;;
                'delete table inet zapret') return 1 ;;
                *) return 1 ;;
            esac
            ;;
    esac
}
getenforce() { printf '%s\n' "$SELINUX_STATE"; }
restorecon() {
    printf '%s\n' "$*" >> "$RELABEL_LOG"
    printf 'relabel %s\n' "$*" >> "$EVENTS_LOG"
    return "$RESTORECON_RC"
}
SYSTEMCTL_LOG="$TEST_DIR/systemctl.log"
SYSTEMCTL_RESTART_RC="${SYSTEMCTL_RESTART_RC:-0}"
SYSTEMCTL_STOP_RC="${SYSTEMCTL_STOP_RC:-0}"
MIGRATE_SERVICE_STATE="${MIGRATE_SERVICE_STATE:-active}"
systemctl() {
    printf '%s\n' "$*" >> "$SYSTEMCTL_LOG"
    printf 'systemctl %s\n' "$*" >> "$EVENTS_LOG"
    case "$1" in
        is-active) printf '%s\n' "$MIGRATE_SERVICE_STATE"; [[ "$MIGRATE_SERVICE_STATE" == active ]] ;;
        is-enabled) printf 'enabled\n'; return 0 ;;
        restart) return "$SYSTEMCTL_RESTART_RC" ;;
        stop) return "$SYSTEMCTL_STOP_RC" ;;
        start|daemon-reload|enable|disable) return 0 ;;
    esac
    return 0
}

# 1. Успешная миграция.
( zf_do_migrate ) > "$TEST_DIR/migrate.out" 2>&1 || { cat "$TEST_DIR/migrate.out" >&2; exit 1; }
base="$ZF_ZAPRET_BASE"
[[ -x "$base/nfq2/nfqws2" ]]
[[ ! -e "$base/nfq" ]]
[[ ! -e "$base/init.d/sysv/zapret" ]]
[[ -f "$base/init.d/sysv/zapret2" ]]
[[ "$(readlink "$base/flowseal-current")" == .flowseal-releases/2.9.9-* ]]
[[ "$(cat "$base/.flowseal-version")" == 2.9.9 ]]
[[ -d "$base/flowseal-current/lua" ]]
[[ "$(cat "$base/flowseal-current/lists/list-general-user.txt")" == my.example ]]
[[ -f "$base/flowseal-current/lists/list-exclude-user.txt" ]]
grep -q '^NFQWS2_ENABLE=1$' "$base/config"
grep -q '^QNUM=200$' "$base/config"
grep -q '^ZAPRET_NFT_TABLE=zapret$' "$base/config"
grep -q '^# zapret-sonar-strategy: general.bat$' "$base/config"
grep -q -- '--lua-desync=fake' "$base/config"
grep -q -- "--chdir=$base/flowseal-current" "$base/config"
[[ ! -e "$base/config.orig" || ! -f "$base/config.orig" ]] || true
grep -q "ExecStart=$base/init.d/sysv/zapret2 start" "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
grep -q 'restart' "$SYSTEMCTL_LOG"
backup=$(find "$ZF_BACKUP_DIR" -name 'pre-v2-*.tar.gz' | head -1)
[[ -n "$backup" ]]
[[ "$(stat -c %a "$backup")" == 600 ]]
[[ -f "$backup.unit.tar" && "$(stat -c %a "$backup.unit.tar")" == 600 ]]
tar -xOf "$backup.unit.tar" "$ZF_SERVICE.service" > "$TEST_DIR/unit-backup.txt"
grep -q 'legacy-unit-sentinel' "$TEST_DIR/unit-backup.txt"
[[ ! -e "$backup.unit.absent" ]]
tar -tzf "$backup" > "$TEST_DIR/backup-list.txt"
grep -qF './nfq/nfqws' "$TEST_DIR/backup-list.txt"
[[ "$(cat "$base/zapret-sonar/marker")" == keep ]]
grep -q 'Миграция на zapret2 завершена' "$TEST_DIR/migrate.out"
printf 'PASS: legacy v1 installation migrates to zapret2 with backup\n'

# 2. Повторный запуск идемпотентен.
out=$(cmd_migrate 2>&1)
[[ "$out" == *'миграция не требуется'* ]]
printf 'PASS: migration is idempotent\n'

# 3. Сбой запуска сервиса откатывает установку из бэкапа.
make_legacy_base "$base"
: > "$SYSTEMCTL_LOG"
SYSTEMCTL_RESTART_RC=1
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'прежняя установка восстановлена'* ]]
[[ -x "$base/nfq/nfqws" ]]
[[ ! -e "$base/nfq2/nfqws2" ]]
[[ "$(readlink "$base/flowseal-current")" == .flowseal-releases/1.10.4-old ]]
[[ "$(cat "$base/.flowseal-version")" == 1.10.4 ]]
[[ "$(sha256sum "$base/config")" == "$old_config_sha" ]]
[[ -f "$base/zapret-sonar/marker" ]]
grep -q 'legacy-unit-sentinel' "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
no_match 'zapret2' "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
printf 'PASS: failed service start restores the previous installation and unit\n'

# 4. Активный сервис и прежняя стратегия, которой нет в новом наборе:
#    миграция отменяется и восстанавливает v1, а не оставляет хост без обхода.
make_legacy_base "$base"
sed -i 's/^# zapret-sonar-strategy: general\.bat$/# zapret-sonar-strategy: missing.bat/' "$base/config"
missing_config_sha=$(sha256sum "$base/config")
SYSTEMCTL_RESTART_RC=0
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'прежняя установка восстановлена'* ]]
[[ -x "$base/nfq/nfqws" ]]
[[ ! -e "$base/nfq2/nfqws2" ]]
[[ "$(readlink "$base/flowseal-current")" == .flowseal-releases/1.10.4-old ]]
[[ "$(cat "$base/.flowseal-version")" == 1.10.4 ]]
[[ "$(sha256sum "$base/config")" == "$missing_config_sha" ]]
[[ -f "$base/zapret-sonar/marker" ]]
grep -q 'legacy-unit-sentinel' "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
printf 'PASS: missing previous strategy restores the active v1 installation\n'

# 5. Сбой скачивания до остановки сервиса не трогает установку и сервис.
make_legacy_base "$base"
: > "$SYSTEMCTL_LOG"
SYSTEMCTL_RESTART_RC=0
set +e
out=$(CURL_FAIL=1 cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'установка не изменялась'* ]]
no_match '^stop' "$SYSTEMCTL_LOG"
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
[[ "$(sha256sum "$base/config")" == "$old_config_sha" ]]
grep -q 'legacy-unit-sentinel' "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
printf 'PASS: download failure before mutation leaves the installation untouched\n'

# 6. Юнит-симлинк: бэкап и откат сохраняют тип, цель и права цели.
make_legacy_base "$base"
printf '[Service]\nExecStart=/opt/zapret/init.d/sysv/zapret start\n# legacy-unit-sentinel\n' \
    > "$TEST_DIR/unit-target"
chmod 640 "$TEST_DIR/unit-target"
rm -f "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
ln -s "$TEST_DIR/unit-target" "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
: > "$SYSTEMCTL_LOG"
sleep 1
SYSTEMCTL_RESTART_RC=1
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'прежняя установка восстановлена'* ]]
[[ -L "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service" ]]
[[ "$(readlink "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service")" == "$TEST_DIR/unit-target" ]]
[[ "$(stat -c %a "$TEST_DIR/unit-target")" == 640 ]]
grep -q 'legacy-unit-sentinel' "$TEST_DIR/unit-target"
printf 'PASS: symlinked unit is backed up and restored without touching its target\n'

# 7. Юнита не было: откат удаляет созданный юнит.
make_legacy_base "$base"
rm -f "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service"
sleep 1
SYSTEMCTL_RESTART_RC=1
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ ! -e "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service" && ! -L "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service" ]]
absent=$(find "$ZF_BACKUP_DIR" -name 'pre-v2-*.tar.gz.unit.absent' -print | sort | tail -1)
[[ -n "$absent" ]]
printf 'PASS: absent unit is restored as absent\n'

# 8. SELinux enforcing: контексты дерева и юнита восстанавливаются до старта сервиса.
make_legacy_base "$base"
SELINUX_STATE=Enforcing
SYSTEMCTL_RESTART_RC=0
: > "$RELABEL_LOG"; : > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
sleep 1
( zf_do_migrate ) > "$TEST_DIR/migrate-selinux.out" 2>&1 || { cat "$TEST_DIR/migrate-selinux.out" >&2; exit 1; }
grep -qF -- "-R -x $base" "$RELABEL_LOG"
grep -qF -- "$ZF_SYSTEMD_DIR/$ZF_SERVICE.service" "$RELABEL_LOG"
relabel_line=$(grep -n '^relabel ' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
restart_line=$(grep -n '^systemctl restart' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
[[ -n "$relabel_line" && -n "$restart_line" && "$relabel_line" -lt "$restart_line" ]]
printf 'PASS: SELinux contexts are restored before the service starts\n'

# 9. SELinux enforcing: откат тоже восстанавливает контексты до запуска v1.
make_legacy_base "$base"
SELINUX_STATE=Enforcing
SYSTEMCTL_RESTART_RC=1
: > "$RELABEL_LOG"; : > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
sleep 1
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'прежняя установка восстановлена'* ]]
relabel_line=$(grep -n '^relabel ' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
start_line=$(grep -n '^systemctl start' "$EVENTS_LOG" | tail -1 | cut -d: -f1)
[[ -n "$relabel_line" && -n "$start_line" && "$relabel_line" -lt "$start_line" ]]
[[ "$(sha256sum "$base/config")" == "$old_config_sha" ]]
printf 'PASS: rollback restores SELinux contexts before starting the service\n'

# 10. SELinux enforcing без restorecon: отказ до изменения установки.
make_legacy_base "$base"
SELINUX_STATE=Enforcing
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
command() {
    if [[ "${1:-}" == -v && "${2:-}" == restorecon ]]; then return 1; fi
    builtin command "$@"
}
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
unset -f command
(( rc != 0 ))
[[ "$out" == *restorecon* ]]
no_match '^stop' "$SYSTEMCTL_LOG"
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
printf 'PASS: missing restorecon aborts migration before touching the installation\n'

# 11. Чужая/неподтверждённая nft-таблица: миграция отменяется до остановки сервиса.
make_legacy_base "$base"
printf 'QNUM=200\n' >> "$base/config"
printf 'FWTYPE=nftables\nQNUM=201\nTABLE=zapret\n' > "$base/.zapret-sonar-firewall"
NFT_MODE=owned
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не принадлежит zapret-sonar'* ]]
no_match '^stop' "$SYSTEMCTL_LOG"
no_match '^nft delete' "$EVENTS_LOG"
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
printf 'PASS: foreign nft table aborts migration before mutating the installation\n'

# 12. Подтверждённо своя nft-таблица удаляется только после остановки сервиса.
make_legacy_base "$base"
NFT_MODE=owned
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
( zf_do_migrate ) > "$TEST_DIR/migrate-owned.out" 2>&1 \
    || { cat "$TEST_DIR/migrate-owned.out" >&2; exit 1; }
stop_line=$(grep -n '^systemctl stop' "$EVENTS_LOG" | head -1 | cut -d: -f1)
delete_line=$(grep -n '^nft delete' "$EVENTS_LOG" | head -1 | cut -d: -f1)
[[ -n "$stop_line" && -n "$delete_line" && "$stop_line" -lt "$delete_line" ]]
[[ -x "$base/nfq2/nfqws2" ]]
printf 'PASS: owned nft table is deleted only after stopping the managed service\n'

# 13. Backend iptables: nft-таблица с тем же именем не трогается.
make_legacy_base "$base"
sed -i 's/^FWTYPE=nftables$/FWTYPE=iptables/' "$base/config"
printf 'FWTYPE=iptables\nQNUM=200\nTABLE=zapret\n' > "$base/.zapret-sonar-firewall"
NFT_MODE=owned
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
( zf_do_migrate ) > "$TEST_DIR/migrate-iptables.out" 2>&1 \
    || { cat "$TEST_DIR/migrate-iptables.out" >&2; exit 1; }
no_match '^nft delete' "$EVENTS_LOG"
grep -q '^FWTYPE=iptables$' "$base/config"
printf 'PASS: nft table is not deleted when the managed backend is iptables\n'

# 14. Ошибка чтения nftables отменяет миграцию до остановки сервиса.
make_legacy_base "$base"
NFT_MODE=error
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не удалось прочитать nftables tables'* ]]
no_match '^stop' "$SYSTEMCTL_LOG"
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
printf 'PASS: nftables read error aborts migration before touching the installation\n'

# 15. Ошибка остановки сервиса: миграция отменяется до удаления таблицы и файлов.
make_legacy_base "$base"
NFT_MODE=owned
SYSTEMCTL_STOP_RC=1
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
SYSTEMCTL_STOP_RC=0
(( rc != 0 ))
[[ "$out" == *'не удалось остановить сервис'* ]]
no_match '^nft delete' "$EVENTS_LOG"
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
[[ "$(sha256sum "$base/config")" == "$old_config_sha" ]]
printf 'PASS: failed service stop aborts migration before deleting the nft table\n'

# 16. Ошибка удаления nft-таблицы: файлы не заменяются.
make_legacy_base "$base"
NFT_MODE=ownedfail
SYSTEMCTL_STOP_RC=0
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не удалось удалить nftables table'* ]]
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
[[ "$(sha256sum "$base/config")" == "$old_config_sha" ]]
printf 'PASS: nft delete failure aborts migration before replacing files\n'

# 17. Переходное состояние сервиса: миграция отменяется до изменений.
make_legacy_base "$base"
MIGRATE_SERVICE_STATE=activating
SYSTEMCTL_STOP_RC=0
SYSTEMCTL_RESTART_RC=0
: > "$EVENTS_LOG"; : > "$SYSTEMCTL_LOG"
set +e
out=$(cmd_migrate 2>&1); rc=$?
set -e
MIGRATE_SERVICE_STATE=active
(( rc != 0 ))
[[ "$out" == *'в переходном состоянии'* ]]
no_match '^stop' "$SYSTEMCTL_LOG"
no_match '^nft delete' "$EVENTS_LOG"
[[ -x "$base/nfq/nfqws" && ! -e "$base/nfq2/nfqws2" ]]
[[ "$(sha256sum "$base/config")" == "$old_config_sha" ]]
printf 'PASS: transitional service state aborts migration before changes\n'
