#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

export ZF_INSTALL_LIBRARY_MODE=1
export ZAPRET_BASE="$TEST_DIR/zapret"
export BIN_DEST="$TEST_DIR/bin"
export SERVICE_NAME=zapret-test
export ZF_RUNTIME_DIR="$TEST_DIR/run"
mkdir -p "$ZAPRET_BASE" "$BIN_DEST" "$ZF_RUNTIME_DIR"

# shellcheck source=../install.sh
source "$PROJECT_DIR/install.sh"

NFT_MODE=empty
NFT_DELETED="$TEST_DIR/nft-deleted"
nft() {
    local args="$*"
    case "$NFT_MODE" in
        empty)
            [[ "$args" == 'list tables' ]] && return 0
            return 1
            ;;
        error) return 1 ;;
        stoppedtable)
            case "$args" in
                'list tables') printf 'table inet zapret\n' ;;
                'list table inet zapret') printf 'table inet zapret {\n\tset zapret {\n\t}\n\tset nozapret {\n\t}\n}\n' ;;
                'delete table inet zapret') printf 'zapret\n' >> "$NFT_DELETED" ;;
                *) return 1 ;;
            esac
            ;;
        foreignrules)
            case "$args" in
                'list tables') printf 'table inet zapret\n' ;;
                'list table inet zapret') printf 'table inet zapret {\n    chain foreign {\n    }\n}\n' ;;
                'delete table inet zapret') printf 'zapret\n' >> "$NFT_DELETED" ;;
                *) return 1 ;;
            esac
            ;;
        table)
            case "$args" in
                'list tables') printf 'table inet zapret\n' ;;
                'list table inet zapret') cat <<'RULES'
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
                'list table inet foreign') printf 'table inet foreign {\n    chain foreign {\n    }\n}\n' ;;
                'delete table inet zapret') printf 'zapret\n' >> "$NFT_DELETED" ;;
                *) return 1 ;;
            esac
            ;;
    esac
}

write_managed_config() {
    printf '# zapret-sonar-strategy: general.bat\n# zapret-sonar-gamefilter: off\n# zapret-sonar-ipset: none\nFWTYPE=nftables\nQNUM=200\nZAPRET_NFT_TABLE=zapret\n' > "$ZAPRET_BASE/config"
    printf 'FWTYPE=nftables\nQNUM=200\nTABLE=zapret' > "$ZAPRET_BASE/.zapret-sonar-firewall"
}

# 1. Чистая установка: существующей таблицы нет — ничего не удаляется.
rm -f "$ZAPRET_BASE/config" "$ZAPRET_BASE/.zapret-sonar-firewall" "$NFT_DELETED"
NFT_MODE=empty
check_previous_nft_table nftables
[[ ! -e "$NFT_DELETED" ]]
printf 'PASS: clean install does not touch nftables tables\n'

# 2. Таблица есть, но ownership marker отсутствует: отказ без удаления.
write_managed_config
rm -f "$ZAPRET_BASE/.zapret-sonar-firewall" "$NFT_DELETED"
NFT_MODE=table
set +e
out=$( ( check_previous_nft_table nftables ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не принадлежит zapret-sonar'* ]]
[[ ! -e "$NFT_DELETED" ]]
printf 'PASS: unowned nftables table is refused without deletion\n'

# 3. Ownership marker не совпадает с конфигом: отказ.
write_managed_config
printf 'FWTYPE=nftables\nQNUM=201\nTABLE=zapret' > "$ZAPRET_BASE/.zapret-sonar-firewall"
rm -f "$NFT_DELETED"
set +e
out=$( ( check_previous_nft_table nftables ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не принадлежит zapret-sonar'* ]]
[[ ! -e "$NFT_DELETED" ]]
printf 'PASS: mismatched firewall ownership marker is refused\n'

# 4. Marker совпадает, но таблица не распознана как zapret: отказ.
write_managed_config
NFT_MODE=foreignrules
rm -f "$NFT_DELETED"
set +e
out=$( ( check_previous_nft_table nftables ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не распознана как управляемая zapret'* ]]
[[ ! -e "$NFT_DELETED" ]]
printf 'PASS: foreign nftables rules are refused\n'

# 5. Владение подтверждено: таблица удаляется.
write_managed_config
NFT_MODE=table
rm -f "$NFT_DELETED"
check_previous_nft_table nftables
[[ "$INSTALL_PREVIOUS_NFT_TABLE" == zapret ]]
delete_previous_nft_table
[[ "$(cat "$NFT_DELETED")" == zapret ]]
printf 'PASS: owned nftables table is deleted after ownership validation\n'

# 6. Backend iptables: nft-таблица с тем же именем не трогается.
write_managed_config
sed -i 's/^FWTYPE=nftables$/FWTYPE=iptables/' "$ZAPRET_BASE/config"
printf 'FWTYPE=iptables\nQNUM=200\nTABLE=zapret' > "$ZAPRET_BASE/.zapret-sonar-firewall"
rm -f "$NFT_DELETED"
check_previous_nft_table iptables
[[ -z "$INSTALL_PREVIOUS_NFT_TABLE" ]]
delete_previous_nft_table
[[ ! -e "$NFT_DELETED" ]]
printf 'PASS: iptables backend leaves nftables tables untouched\n'

# 7. Ошибка чтения списка таблиц: отказ.
write_managed_config
NFT_MODE=error
set +e
out=$( ( check_previous_nft_table nftables ) 2>&1 ); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'не удалось прочитать nftables tables'* ]]
printf 'PASS: nftables read error aborts table cleanup\n'

# 8. Остановленный сервис оставляет таблицу и множества без цепочек:
#    подтверждённый marker допускает удаление такого остатка.
write_managed_config
NFT_MODE=stoppedtable
rm -f "$NFT_DELETED"
check_previous_nft_table nftables
[[ "$INSTALL_PREVIOUS_NFT_TABLE" == zapret ]]
delete_previous_nft_table
[[ "$(cat "$NFT_DELETED")" == zapret ]]
printf 'PASS: residual table of a stopped service is accepted and deleted\n'

# 9. Сбой до начала изменений не запускает разрушительный откат.
rm -rf "$TEST_DIR/rollback-base" "$TEST_DIR/staging"
mkdir -p "$TEST_DIR/rollback-base" "$TEST_DIR/staging"
printf 'keep\n' > "$TEST_DIR/rollback-base/marker"
ZAPRET_BASE="$TEST_DIR/rollback-base"
# shellcheck disable=SC2034
STAGING="$TEST_DIR/staging"
# shellcheck disable=SC2034
INSTALL_STARTED=1
# shellcheck disable=SC2034
INSTALL_MUTATED=0
# shellcheck disable=SC2034
INSTALL_COMMITTED=0
# shellcheck disable=SC2034
INSTALL_HAD_BASE=1
# shellcheck disable=SC2034
INSTALL_SERVICE_ACTIVE=1
SERVICE_LOG="$TEST_DIR/svc.log"
: > "$SERVICE_LOG"
systemctl() { printf '%s\n' "$*" >> "$SERVICE_LOG"; return 0; }
rollback_install
[[ "$(cat "$ZAPRET_BASE/marker")" == keep ]]
[[ ! -s "$SERVICE_LOG" ]]
printf 'PASS: pre-mutation failure does not touch files or stop the service\n'

# 10. Если сервис не остановился, откат не удаляет рабочее дерево.
rm -rf "$TEST_DIR/rollback-stop" "$TEST_DIR/staging-stop"
mkdir -p "$TEST_DIR/rollback-stop" "$TEST_DIR/staging-stop/rollback"
printf 'keep\n' > "$TEST_DIR/rollback-stop/marker"
ZAPRET_BASE="$TEST_DIR/rollback-stop"
# shellcheck disable=SC2034
STAGING="$TEST_DIR/staging-stop"
# shellcheck disable=SC2034
INSTALL_STARTED=1
# shellcheck disable=SC2034
INSTALL_MUTATED=1
# shellcheck disable=SC2034
INSTALL_COMMITTED=0
# shellcheck disable=SC2034
INSTALL_HAD_BASE=1
# shellcheck disable=SC2034
INSTALL_SERVICE_ACTIVE=1
systemctl() { return 1; }
set +e
( rollback_install ) >/dev/null 2>&1; rc=$?
set -e
(( rc != 0 ))
[[ "$(cat "$ZAPRET_BASE/marker")" == keep ]]
printf 'PASS: rollback does not remove files when the service cannot be stopped\n'
