#!/usr/bin/env bash
# ============================================================================
# lib/migrate.sh — миграция существующей установки zapret v1 на zapret2
#
# Ситуация: sonar 1.4.1 выполнил self-update на 2.x и переключил код обёртки,
# но движок остался zapret v1 (nfq/nfqws), а набор стратегий — Flowseal 1.x.
# cmd_self_update/миграция в 1.4.1 не умеет ставить движок, поэтому это делает
# уже новый код: скачивает zapret2 и Flowseal 2.x, переносит пользовательские
# списки и режимы, пересобирает конфиг и перезапускает сервис.
#
# Всё, что меняется на диске, заранее сохраняется в tar-архив
# (/var/backups/zapret-sonar/pre-v2-*.tar.gz). При сбое установки движка или
# старта сервиса дерево восстанавливается из этого архива.
# ============================================================================

[[ -n "${_ZF_MIGRATE_SH:-}" ]] && return 0
_ZF_MIGRATE_SH=1

# Код 2.x поверх движка zapret v1: незавершённая миграция после self-update.
zf_migrate_pending() {
    # Код 2.x ожидает nfq2/nfqws2; наличие старого nfq/nfqws и отсутствие
    # нового бинарника означает незавершённую миграцию.
    [[ ! -x "$ZF_NFQWS" ]] || return 1
    [[ -x "$ZF_ZAPRET_BASE/nfq/nfqws" || -f "$ZF_ZAPRET_BASE/init.d/sysv/zapret" ]] || return 1
    return 0
}

zf_backup_dir() { printf '%s\n' "${ZF_BACKUP_DIR:-/var/backups/zapret-sonar}"; }

# Восстанавливает SELinux-контексты дерева и systemd-юнита, когда SELinux
# включён (Fedora). Дерево zapret2 копируется из /tmp и сохраняет контекст
# user_tmp_t, с которым systemd не может запустить init-скрипт (203/EXEC).
_zf_migrate_restorecon() {
    zf_restore_security_contexts "$1" "$2"
}

# zf_do_migrate — полная миграция; вызывается от root.
zf_do_migrate() {
    _zf_require_root _migrate
    _zf_lock

    if ! zf_migrate_pending; then
        printf 'миграция не требуется: движок zapret2 уже установлен\n'
        return 0
    fi

    # Как и install.sh: на хосте с включённым SELinux без restorecon
    # установка заведомо не запустится, поэтому проверяем это до изменений.
    if command -v getenforce >/dev/null 2>&1 \
        && [[ "$(getenforce 2>/dev/null || true)" != Disabled ]] \
        && ! command -v restorecon >/dev/null 2>&1; then
        die "миграция: SELinux активен, но не найдена утилита restorecon (пакет policycoreutils)"
    fi

    local arch tmp_dir
    arch=$(_zf_detect_arch)
    tmp_dir=$(mktemp -d) || die "миграция: не удалось создать временную директорию"
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp_dir'" EXIT

    local base="$ZF_ZAPRET_BASE"
    local old_strategy="" gf="off" ipset="none" old_active=0 mutated=0 svc_state
    old_strategy=$(zf_state strategy || true)
    gf=$(zf_state gamefilter || true); gf="${gf:-off}"
    ipset=$(zf_state ipset || true); ipset="${ipset:-none}"
    svc_state=$(systemctl is-active "$ZF_SERVICE" 2>/dev/null || true)
    case "$svc_state" in
        active) old_active=1 ;;
        inactive|failed|unknown|'') old_active=0 ;;
        *) die "миграция: сервис $ZF_SERVICE в переходном состоянии: $svc_state; повторите позже" ;;
    esac

    local old_lists="$base/flowseal-current/lists"
    [[ -d "$old_lists" ]] || old_lists="$base/flowseal-lists"

    # --- Бэкап всего, что понадобится для отката ---
    local systemd_dir="${ZF_SYSTEMD_DIR:-/etc/systemd/system}"
    local backup_dir backup ts
    backup_dir=$(zf_backup_dir)
    ts=$(date '+%Y%m%d-%H%M%S')
    mkdir -p "$backup_dir" || die "миграция: не удалось создать $backup_dir"
    chmod 755 "$backup_dir" || die "миграция: не удалось выставить права на $backup_dir"
    # mktemp исключает перезапись бэкапа, созданного в ту же секунду, и
    # сразу задаёт режим 600 для файла с config и пользовательскими списками.
    local old_umask
    old_umask=$(umask)
    umask 077
    backup=$(mktemp "$backup_dir/pre-v2-$ts.XXXXXX.tar.gz") \
        || die "миграция: не удалось создать файл бэкапа в $backup_dir"
    printf 'Сохранение прежней установки в %s...\n' "$backup"
    tar -czf "$backup" -C "$base" \
        --exclude='./zapret-sonar' --exclude='./.bak' --exclude='./tmp' . \
        || die "миграция: не удалось сохранить бэкап в $backup"
    chmod 600 "$backup" || die "миграция: не удалось выставить права на $backup"
    # Точный установленный юнит тоже часть отката: шаблон из старого дерева
    # не обязан совпадать с тем, что реально лежит в systemd.
    local unit_path="$systemd_dir/$ZF_SERVICE.service"
    local unit_backup="$backup.unit.tar"
    local unit_absent="$backup.unit.absent"
    if [[ -e "$unit_path" || -L "$unit_path" ]]; then
        # tar хранит тип (файл или симлинк) и права; chmod на сам архив не
        # следует по симлинку и не меняет исходный юнит.
        tar -cpf "$unit_backup" -C "$systemd_dir" "$ZF_SERVICE.service" \
            || die "миграция: не удалось сохранить systemd-юнит"
        chmod 600 "$unit_backup" || die "миграция: не удалось выставить права на $unit_backup"
    else
        : > "$unit_absent" || die "миграция: не удалось записать отметку об отсутствии юнита"
        chmod 600 "$unit_absent" || die "миграция: не удалось выставить права на $unit_absent"
    fi
    umask "$old_umask"

    # Параметры firewall прежнего движка: таблицу nftables удаляем только
    # если backend действительно nftables, сервис остановлен, а таблица
    # подтверждённо наша (согласованный marker + правила zapret).
    local old_fwtype="" old_qnum="" old_table="" clean_nft=0
    local marker_file="$base/.zapret-sonar-firewall" marker_fwtype="" marker_qnum="" marker_table=""
    if [[ -f "$base/config" ]]; then
        old_fwtype=$(zf_config_read_literal "$base/config" FWTYPE) || old_fwtype=""
        old_qnum=$(zf_config_read_literal "$base/config" QNUM) || old_qnum=""
        old_table=$(zf_config_read_literal "$base/config" ZAPRET_NFT_TABLE) || old_table=""
    fi
    if [[ -f "$marker_file" && ! -L "$marker_file" ]]; then
        marker_fwtype=$(sed -n 's/^FWTYPE=//p' "$marker_file" | head -1)
        marker_qnum=$(sed -n 's/^QNUM=//p' "$marker_file" | head -1)
        marker_table=$(sed -n 's/^TABLE=//p' "$marker_file" | head -1)
    fi
    [[ -n "$old_fwtype" ]] || old_fwtype="$marker_fwtype"
    [[ -n "$old_qnum" ]] || old_qnum="$marker_qnum"
    [[ -n "$old_qnum" ]] || old_qnum=200
    [[ -n "$old_table" ]] || old_table="$marker_table"
    [[ -n "$old_table" ]] || old_table=zapret
    [[ "$old_table" =~ ^[A-Za-z0-9_.-]+$ ]] || old_table=zapret

    _zf_migrate_marker_matches() {
        local expected_marker
        expected_marker=$(printf 'FWTYPE=%s\nQNUM=%s\nTABLE=%s' "$old_fwtype" "$old_qnum" "$old_table")
        [[ -f "$marker_file" && ! -L "$marker_file" \
            && ( "$EUID" -ne 0 || "$(stat -c %u "$marker_file" 2>/dev/null)" == 0 ) \
            && "$(<"$marker_file")" == "$expected_marker" ]]
    }

    _zf_migrate_clean_nft() {
        local tables
        command -v nft >/dev/null 2>&1 || return 0
        (( clean_nft )) || return 0
        tables=$(nft list tables 2>/dev/null) || return 1
        grep -Fxq "table inet $old_table" <<< "$tables" || return 0
        _zf_migrate_marker_matches || return 1
        zf_nft_table_is_owned "$old_table" "$old_qnum" || return 1
        nft delete table inet "$old_table" >/dev/null 2>&1 || return 1
    }

    _zf_migrate_restore() {
        local restore_ok=1
        if ! systemctl stop "$ZF_SERVICE" >/dev/null 2>&1; then
            return 1
        fi
        _zf_migrate_clean_nft || restore_ok=0
        ( cd "$base" \
            && find . -mindepth 1 -maxdepth 1 \
                ! -name zapret-sonar ! -name .bak ! -name tmp \
                -exec rm -rf -- {} + ) || restore_ok=0
        tar -xzf "$backup" -C "$base" || restore_ok=0
        chown -R root:root "$base" 2>/dev/null || restore_ok=0
        if [[ -f "$unit_backup" ]]; then
            rm -f "$unit_path" || restore_ok=0
            tar -xpf "$unit_backup" -C "$systemd_dir" || restore_ok=0
        elif [[ -f "$unit_absent" ]]; then
            rm -f "$unit_path" || restore_ok=0
        else
            restore_ok=0
        fi
        _zf_migrate_restorecon "$base" "$unit_path" || restore_ok=0
        systemctl daemon-reload >/dev/null 2>&1 || restore_ok=0
        if (( old_active )); then
            systemctl start "$ZF_SERVICE" >/dev/null 2>&1 || restore_ok=0
        fi
        (( restore_ok ))
    }
    _zf_migrate_fail() {
        local reason="$1"
        printf 'ошибка миграции: %s\n' "$reason" >&2
        if (( mutated == 0 )); then
            die "миграция отменена: установка не изменялась"
        fi
        if _zf_migrate_restore; then
            die "миграция отменена; прежняя установка восстановлена из $backup"
        fi
        die "миграция отменена, но восстановление из $backup завершилось ошибкой"
    }
    _zf_migrate_interrupted() {
        trap - INT TERM HUP
        if (( mutated != 0 )); then
            _zf_migrate_restore >/dev/null 2>&1 || true
        fi
        case "${1:-}" in INT) exit 130 ;; TERM) exit 143 ;; HUP) exit 129 ;; esac
    }
    trap '_zf_migrate_interrupted INT' INT
    trap '_zf_migrate_interrupted TERM' TERM
    trap '_zf_migrate_interrupted HUP' HUP

    # Владение nft-таблицей проверяется до остановки сервиса и изменений.
    if command -v nft >/dev/null 2>&1; then
        local tables
        tables=$(nft list tables 2>/dev/null) || _zf_migrate_fail "не удалось прочитать nftables tables"
        if grep -Fxq "table inet $old_table" <<< "$tables"; then
            case "$old_fwtype" in
                iptables) ;;
                nftables)
                    [[ "$old_qnum" =~ ^[0-9]+$ && "$old_qnum" -le 65535 ]] \
                        || _zf_migrate_fail "некорректный QNUM конфига для проверки nftables table inet $old_table"
                    _zf_migrate_marker_matches \
                        || _zf_migrate_fail "таблица nftables inet $old_table не принадлежит zapret-sonar (нет согласованного ownership marker); остановите сервис и удалите таблицу вручную"
                    zf_nft_table_is_owned "$old_table" "$old_qnum" \
                        || _zf_migrate_fail "таблица nftables inet $old_table не распознана как управляемая zapret; удалите её вручную после остановки сервиса"
                    clean_nft=1
                    ;;
                *)
                    _zf_migrate_fail "не удалось подтвердить backend firewall для существующей таблицы nftables inet $old_table; укажите FWTYPE в конфиге или удалите таблицу вручную"
                    ;;
            esac
        fi
    fi

    # --- Скачивание zapret2 (проверенная версия) ---
    local zver="${ZF_MIGRATE_ZAPRET2_VERSION:-v1.0.9}"
    [[ "$zver" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || _zf_migrate_fail "некорректная версия zapret2: $zver"
    printf 'Скачивание zapret2 %s (%s)...\n' "$zver" "$arch"
    curl -fsSL --retry 2 -o "$tmp_dir/zapret2.tar.gz" \
        "https://github.com/bol-van/zapret2/releases/download/$zver/zapret2-$zver.tar.gz" \
        || _zf_migrate_fail "не скачался zapret2 $zver"
    curl -fsSL --retry 2 -o "$tmp_dir/zapret2-sums.txt" \
        "https://github.com/bol-van/zapret2/releases/download/$zver/sha256sum.txt" \
        || _zf_migrate_fail "не скачался sha256sum.txt zapret2"
    zf_validate_safe_archive "$tmp_dir/zapret2.tar.gz" \
        || _zf_migrate_fail "архив zapret2 содержит недопустимые элементы (симлинки, ссылки или файлы вне дерева)"
    tar -xzf "$tmp_dir/zapret2.tar.gz" --no-same-owner --no-same-permissions -C "$tmp_dir" \
        || _zf_migrate_fail "архив zapret2 не распаковался"
    local zroot="$tmp_dir/zapret2-$zver"
    [[ -d "$zroot" ]] || _zf_migrate_fail "в архиве zapret2 нет каталога zapret2-$zver"
    local name
    for name in nfqws2 ip2net mdig; do
        [[ -f "$zroot/binaries/$arch/$name" ]] \
            || _zf_migrate_fail "в релизе zapret2 нет бинарника $arch/$name"
        grep -Eq "^[[:xdigit:]]{64}[[:space:]]+\\*?zapret2-${zver}/binaries/${arch}/${name}$" \
            "$tmp_dir/zapret2-sums.txt" \
            || _zf_migrate_fail "в sha256sum.txt zapret2 нет записи для $arch/$name"
    done
    ( cd "$tmp_dir" && sha256sum -c --ignore-missing --quiet zapret2-sums.txt 2>/dev/null ) \
        || _zf_migrate_fail "sha256 бинарников zapret2 не совпал"

    # --- Скачивание Flowseal 2.x (проверенная версия) ---
    local fver="${ZF_MIGRATE_FLOWSEAL_VERSION:-2.0.0}"
    fver="${fver#v}"
    zf_flowseal_version_supported "$fver" \
        || _zf_migrate_fail "Flowseal $fver несовместим с zapret-sonar $ZF_VERSION (нужен ряд $ZF_FLOWSEAL_SUPPORTED_MAJOR.x)"
    printf 'Скачивание стратегий Flowseal %s...\n' "$fver"
    curl -fsSL --retry 2 -o "$tmp_dir/flowseal.tar.gz" \
        "https://github.com/Flowseal/zapret-discord-youtube/archive/refs/tags/$fver.tar.gz" \
        || _zf_migrate_fail "не скачались стратегии Flowseal $fver"
    zf_validate_safe_archive "$tmp_dir/flowseal.tar.gz" \
        || _zf_migrate_fail "архив Flowseal содержит недопустимые элементы (симлинки, ссылки или файлы вне дерева)"
    mkdir -p "$tmp_dir/fs"
    tar -xzf "$tmp_dir/flowseal.tar.gz" --no-same-owner --no-same-permissions -C "$tmp_dir/fs" \
        || _zf_migrate_fail "архив Flowseal не распаковался"
    local src_dir
    src_dir=$(find "$tmp_dir/fs" -maxdepth 2 -name 'general*.bat' -printf '%h\n' 2>/dev/null | head -1)
    [[ -n "$src_dir" ]] || _zf_migrate_fail "в архиве Flowseal не найдено стратегий general*.bat"
    [[ -d "$src_dir/bin" && -d "$src_dir/lists" && -d "$src_dir/lua" ]] \
        || _zf_migrate_fail "в архиве Flowseal нет bin/, lists/ или lua/"

    # Всё скачано и проверено; только теперь останавливаем прежний сервис
    # и убираем его nft-таблицу, чтобы zapret2 построил её заново.
    if (( old_active )); then
        printf 'Остановка сервиса %s (прежний движок)...\n' "$ZF_SERVICE"
    fi
    if (( old_active || clean_nft )); then
        systemctl stop "$ZF_SERVICE" >/dev/null 2>&1 \
            || _zf_migrate_fail "не удалось остановить сервис $ZF_SERVICE"
    fi
    mutated=1
    _zf_migrate_clean_nft \
        || _zf_migrate_fail "не удалось удалить nftables table inet $old_table"

    # --- Установка движка zapret2 поверх v1 ---
    printf 'Установка движка zapret2 %s в %s...\n' "$zver" "$base"
    rm -rf "$base/nfq" "$base/tpws" "$base/blockcheck.sh"
    rm -f "$base/init.d/sysv/zapret" "$base/init.d/systemd/zapret.service"
    cp -a "$zroot/." "$base/" || _zf_migrate_fail "не удалось скопировать дерево zapret2"
    install -Dm755 "$zroot/binaries/$arch/nfqws2" "$base/nfq2/nfqws2" \
        && install -Dm755 "$zroot/binaries/$arch/ip2net" "$base/ip2net/ip2net" \
        && install -Dm755 "$zroot/binaries/$arch/mdig" "$base/mdig/mdig" \
        || _zf_migrate_fail "не удалось установить бинарники zapret2"
    chown -R root:root "$base" 2>/dev/null || true
    [[ -x "$base/nfq2/nfqws2" ]] || _zf_migrate_fail "nfqws2 не установлен"

    local unit_src="$base/init.d/systemd/zapret2.service"
    [[ -f "$unit_src" ]] || _zf_migrate_fail "в zapret2 нет init.d/systemd/zapret2.service"
    local unit_tmp="$systemd_dir/.$ZF_SERVICE.service.$$"
    if ! sed "s|/opt/zapret2|$base|g" "$unit_src" > "$unit_tmp" \
        || ! chmod 644 "$unit_tmp" \
        || ! mv -Tf "$unit_tmp" "$unit_path"; then
        rm -f "$unit_tmp"
        _zf_migrate_fail "не удалось записать systemd-юнит"
    fi
    systemctl daemon-reload >/dev/null 2>&1 || _zf_migrate_fail "systemctl daemon-reload завершился ошибкой"

    zf_write_udp_conntrack_hook \
        || printf 'ПРЕДУПРЕЖДЕНИЕ: не удалось записать UDP conntrack hook\n' >&2

    # --- Подготовка и активация набора Flowseal ---
    local stage="$base/.flowseal-stage.$$"
    local release current
    release="$base/.flowseal-releases/$fver-$(date +%s)-$$"
    current="$base/flowseal-current"
    rm -rf "$stage"
    zf_prepare_flowseal_tree "$src_dir" "$stage" "$old_lists" \
        || _zf_migrate_fail "не удалось подготовить новый набор Flowseal (прежние списки сохранены в бэкапе)"
    if ! zf_validate_flowseal_tree "$stage"; then
        rm -rf "$stage"
        _zf_migrate_fail "новый набор Flowseal $fver не прошёл проверку стратегий"
    fi
    zf_activate_flowseal_tree "$stage" "$release" "$current" \
        || _zf_migrate_fail "не удалось активировать набор Flowseal $fver"
    chown -R root:root "$release"
    zf_write_flowseal_metadata "$release" "$base/.flowseal-releases" "$fver" \
        || _zf_migrate_fail "не удалось записать metadata Flowseal $fver"
    printf '%s\n' "$fver" > "$base/.flowseal-version" \
        || _zf_migrate_fail "не удалось записать версию Flowseal"

    # Пересобираем конфиг под ту же стратегию, если она есть в новом наборе.
    export ZF_FLOWSEAL_CURRENT="$base/flowseal-current"
    export ZF_STRATEGIES_DIR="$ZF_FLOWSEAL_CURRENT/strategies"
    export ZF_BIN_DIR="$ZF_FLOWSEAL_CURRENT/bin"
    export ZF_LISTS_DIR="$ZF_FLOWSEAL_CURRENT/lists"

    local placed=0
    if [[ -n "$old_strategy" && -f "$ZF_STRATEGIES_DIR/$old_strategy" ]]; then
        printf 'Пересборка конфига для %s...\n' "$old_strategy"
        if ZF_LOCK_HELD=1 cmd_render "$old_strategy" "$gf" "$ipset" >/dev/null 2>&1 \
            && _zf_record_firewall_ownership; then
            placed=1
        fi
    fi
    if (( placed == 0 )); then
        printf 'ВНИМАНИЕ: стратегия %s не применена в Flowseal %s.\n' "${old_strategy:-<не было>}" "$fver" >&2
        # Активный сервис без стратегии — это потеря рабочего состояния:
        # возвращаем прежнюю установку, а не оставляем хост без обхода.
        if (( old_active )); then
            _zf_migrate_fail "прежняя стратегия ${old_strategy:-<не было>} отсутствует в Flowseal $fver или не собралась"
        fi
        # Сервис и до миграции был остановлен: можно оставить без конфига.
        rm -f "$base/config"
        printf 'Выберите стратегию заново: sudo sonar try --keep   (или sudo sonar use <имя>)\n' >&2
    fi

    _zf_migrate_restorecon "$base" "$unit_path" \
        || _zf_migrate_fail "не удалось восстановить SELinux contexts установленных файлов"

    if (( old_active )); then
        printf 'Перезапуск сервиса %s...\n' "$ZF_SERVICE"
        if ! systemctl restart "$ZF_SERVICE" >/dev/null 2>&1; then
            _zf_migrate_fail "сервис $ZF_SERVICE не запустился с zapret2"
        fi
        sleep 1
        if [[ "$(systemctl is-active "$ZF_SERVICE" 2>/dev/null || true)" != active ]]; then
            _zf_migrate_fail "сервис $ZF_SERVICE не активен после запуска с zapret2"
        fi
    fi

    trap - INT TERM HUP
    _zf_invalidate_update_caches 2>/dev/null || true
    rm -rf "$tmp_dir"
    trap - EXIT

    printf '\nМиграция на zapret2 завершена.\n'
    printf '  движок : %s (%s)\n' "$zver" "$(_zf_nfqws_version)"
    printf '  Flowseal: %s\n' "$fver"
    printf '  бэкап  : %s\n' "$backup"
    if (( placed )); then
        printf '  конфиг : %s\n' "$old_strategy"
    else
        printf '  конфиг : не применён — выберите стратегию (sonar try --keep)\n'
    fi
    printf 'Проверьте: sonar doctor && sonar check\n'
}
