#!/usr/bin/env bash
# ============================================================================
# lib/translate.sh — трансляция стратегий Flowseal (.bat) в конфиг zapret2
#
# Стратегии Flowseal 2.x написаны для winws2.exe (Windows/WinDivert, Lua-профили
# ядра zapret2). nfqws2 на Linux понимает тот же диалект опций, кроме отличий
# обвязки:
#
#   1. --wf-tcp* / --wf-udp* — опции WinDivert, nfqws2 их не знает. На Linux
#      их роль выполняет firewall, поэтому порты извлекаются отдельно
#      в NFQWS2_PORTS_TCP / NFQWS2_PORTS_UDP, а сами флаги вырезаются.
#   2. Пути в .bat закавычены ("%LISTS%list.txt"). Внутри NFQWS2_OPT="..."
#      кавычки надо снять, иначе они попадут в имя файла как символы.
#   3. Часть аргументов задаётся переменными из service.bat: %LUA%,
#      %GameFilterTCP%, %GameFilterUDP%, %YoutubeWSProfile%, %YoutubeWSOptions%.
#      Значения по умолчанию соответствуют релизу Flowseal 2.0.0 при отсутствии
#      пользовательских настроек: game filter выключен, YouTube WS включён в
#      режиме ws-disorder.
# ============================================================================

[[ -n "${_ZF_TRANSLATE_SH:-}" ]] && return 0
_ZF_TRANSLATE_SH=1

# Порты для %GameFilterTCP%/%GameFilterUDP% когда фильтр выключен.
# Порт 12 практически не встречается в реальном трафике, но сохраняет
# группу --filter-tcp=12 синтаксически валидной. Пустая подстановка сделала
# бы аргументы "осиротевшими" и они применились бы ко всему трафику.
ZF_GAMEFILTER_OFF="12"
ZF_GAMEFILTER_ON="1024-65535"

# QNUM по умолчанию для nfqws2 --dry-run; совпадает с конфигом zapret-sonar.
ZF_QNUM="${ZF_QNUM:-200}"

# --- Результат трансляции (глобальные, читаются вызывающим) ------------------
ZF_PORTS_TCP=""
ZF_PORTS_UDP=""
ZF_OPT=""

# ---------------------------------------------------------------------------
# zf_translate BAT_FILE BIN_DIR LISTS_DIR [GAME_FILTER]
#
# GAME_FILTER: off (по умолчанию) | tcp | udp | both
# LUA_DIR — соседний с BIN_DIR каталог lua/ набора Flowseal.
# Заполняет ZF_PORTS_TCP, ZF_PORTS_UDP, ZF_OPT. Возвращает 1 при ошибке.
# ---------------------------------------------------------------------------
zf_translate() {
    local bat="$1" bin_dir="$2" lists_dir="$3" game_filter="${4:-off}"
    local lua_dir
    lua_dir="$(dirname "$bin_dir")/lua"

    ZF_PORTS_TCP="" ZF_PORTS_UDP="" ZF_OPT=""

    [[ -f "$bat" ]] || { printf 'translate: файл не найден: %s\n' "$bat" >&2; return 1; }

    # Пробелы в путях сломали бы NFQWS2_OPT: zapret передаёт его в nfqws2 без
    # кавычек, поэтому путь с пробелом распался бы на несколько аргументов.
    local d
    for d in "$bin_dir" "$lists_dir" "$lua_dir"; do
        case "$d" in
            *[[:space:]]*)
                printf 'translate: путь содержит пробел, nfqws2 это не переживёт: %s\n' "$d" >&2
                return 1 ;;
        esac
    done

    local gf_tcp="$ZF_GAMEFILTER_OFF" gf_udp="$ZF_GAMEFILTER_OFF"
    case "$game_filter" in
        both) gf_tcp="$ZF_GAMEFILTER_ON"; gf_udp="$ZF_GAMEFILTER_ON" ;;
        tcp)  gf_tcp="$ZF_GAMEFILTER_ON" ;;
        udp)  gf_udp="$ZF_GAMEFILTER_ON" ;;
        off)  ;;
        *) printf 'translate: неизвестный game_filter: %s\n' "$game_filter" >&2; return 1 ;;
    esac

    local c
    # CRLF → LF, затем берём команду winws2.exe и только её продолжения через
    # ^. В Flowseal 2.x группы аргументов разделены пустыми строками внутри
    # продолжения: cmd их игнорирует, поэтому пустые строки пропускаем, а не
    # считаем концом команды. Batch-команды после запуска не входят в конфиг.
    c=$(tr -d '\r' < "$bat" | awk '
        !found && /winws2\.exe/ { found=1 }
        found {
            if ($0 ~ /^[[:space:]]*$/) next
            line=$0
            sub(/[[:space:]]*$/, "", line)
            carets=0
            while (line ~ /\^$/) { carets++; sub(/\^$/, "", line) }
            literals=""
            for (i=0; i<int(carets/2); i++) literals=literals "__ZF_LITERAL_CARET__"
            print line literals
            if (carets % 2 == 0) exit
        }
    ')
    [[ -n "$c" ]] || { printf 'translate: не найден вызов winws2.exe в %s\n' "$bat" >&2; return 1; }

    # ^! — это экранированный "!" в cmd (delayed expansion), а не продолжение
    # строки. Снимаем ДО обработки продолжений, иначе "^" останется в
    # аргументе и nfqws2 упадёт с "could not read ^!".
    c="${c//^!/!}"

    c=$(printf '%s\n' "$c" | tr '\n' ' ')
    c="${c//__ZF_LITERAL_CARET__/^}"

    # Отрезаем всё до самого winws2.exe (включая путь и закрывающую кавычку).
    c="${c#*winws2.exe\"}"
    c="${c#*winws2.exe}"

    # Значения переменных service.bat по умолчанию (настройки пользователя
    # в Linux-наборе не хранятся). YouTube WS: включён, режим ws-disorder.
    local ws_opts ws_profile
    ws_opts="--wf-tcp-empty=1 --ipcache-hostname=1 --lua-init=@\"${lua_dir}/wssize-compensate.lua\" --lua-init=@\"${lua_dir}/wssize-retry.lua\""
    ws_profile="--name=GooglevideoWS --filter-tcp=443 --hostlist-domains=googlevideo.com --payload=all --in-range=-s1 --lua-desync=wssize_first_retry --lua-desync=wssize_compensate --in-range=x --lua-desync=wssize:wsize=1:scale=1 --payload=tls_client_hello --lua-desync=multidisorder:pos=1,midsld-1:ip_id=zero --new"

    # Подстановка переменных. В оригинале %BIN%, %LISTS%, %LUA% заканчиваются
    # на "\", здесь добавляем "/" вместо него.
    c="${c//%BIN%/$bin_dir/}"
    c="${c//%LISTS%/$lists_dir/}"
    c="${c//%LUA%/$lua_dir/}"
    c="${c//%GameFilterTCP%/$gf_tcp}"
    c="${c//%GameFilterUDP%/$gf_udp}"
    c="${c//%GameFilter%/$gf_tcp}"
    c="${c//%YoutubeWSOptions%/$ws_opts}"
    c="${c//%YoutubeWSProfile%/$ws_profile}"

    # --wf-tcp*/--wf-udp* → порты для firewall (см. заголовок файла).
    local wf_tcp wf_udp
    wf_tcp=$(printf '%s' "$c" | grep -oE -- '--wf-tcp(-out)?=[0-9,-]+' | head -1)
    wf_udp=$(printf '%s' "$c" | grep -oE -- '--wf-udp(-out)?=[0-9,-]+' | head -1)
    ZF_PORTS_TCP="${wf_tcp#*=}"
    ZF_PORTS_UDP="${wf_udp#*=}"
    # Остальные --wf-* (в т.ч. WinDivert-only --wf-tcp-empty=1) вырезаем.
    c=$(printf '%s' "$c" | sed -E 's/--wf-[a-z0-9-]+(=[^ ]*)?//g')

    # Чистка после подстановки плейсхолдеров: схлопнуть повторные запятые,
    # убрать висячие перед пробелом/--/концом строки, выбросить опустевшие
    # --filter-tcp= / --filter-udp=.
    c=$(printf '%s' "$c" | sed -E \
        -e 's/,+/,/g' \
        -e 's/,( |--)/\1/g' \
        -e 's/,$//' \
        -e 's/--filter-tcp=( |$)/\1/g' \
        -e 's/--filter-udp=( |$)/\1/g')

    # Снятие кавычек с путей (см. п.2 в заголовке).
    c="${c//\"/}"

    # Нормализация пробелов.
    c=$(printf '%s' "$c" | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//')

    ZF_PORTS_TCP="${ZF_PORTS_TCP#,}"; ZF_PORTS_TCP="${ZF_PORTS_TCP%,}"
    ZF_PORTS_UDP="${ZF_PORTS_UDP#,}"; ZF_PORTS_UDP="${ZF_PORTS_UDP%,}"

    if [[ -z "$ZF_PORTS_TCP" && -z "$ZF_PORTS_UDP" ]]; then
        printf 'translate: не найдено --wf-tcp/--wf-udp в %s\n' "$bat" >&2
        return 1
    fi
    [[ -n "$c" ]] || { printf 'translate: пустой результат для %s\n' "$bat" >&2; return 1; }

    # Fail-closed: ни одна подстановка не должна остаться литералом.
    if [[ "$c" =~ %[A-Za-z0-9_]+% ]]; then
        printf 'translate: неизвестная подстановка %s в %s\n' "${BASH_REMATCH[0]}" "$bat" >&2
        return 1
    fi

    # Санитизация: конфиг zapret2 исполняется через `.` от root в двойных
    # кавычках NFQWS2_OPT="...", поэтому $, `, \ и " выполнились бы при
    # source конфига, а ; & | < > — в случае, если строка когда-либо попадёт
    # в eval/повторный парсинг. Ни одна легальная стратегия их не использует
    # (проверено на всех 24; EXP.bat использует скобки inline Lua).
    # Скобки допустимы: после подстановки переменной shell их уже не парсит,
    # а nfqws2 получает аргумент как есть.
    # *'\'* — одиночный backslash (в одинарных кавычках \\ = два литерала).
    if [[ "$c" == *'$'* || "$c" == *'`'* || "$c" == *'\'* || "$c" == *'"'* || \
          "$c" == *';'* || "$c" == *'&'* || "$c" == *'|'* || "$c" == *'<'* || \
          "$c" == *'>'* ]]; then
        printf 'translate: стратегия содержит shell-метасимволы, отклонено: %s\n' "$bat" >&2
        return 1
    fi

    ZF_OPT="$c"
    return 0
}

# ---------------------------------------------------------------------------
# zf_referenced_files — файлы, на которые ссылается результат трансляции.
# Печатает по одному пути на строку. Нужно для проверки, что все hostlist,
# ipset и Lua-скрипты на месте: nfqws2 падает при отсутствующем файле.
# Blob-имена (--lua-desync=fake:blob=...) разрешаются через lua/blobs.lua
# и проверяются прогоном nfqws2 --dry-run.
# ---------------------------------------------------------------------------
zf_referenced_files() {
    printf '%s\n' "$ZF_OPT" | tr ' ' '\n' | awk '
        /^--(hostlist|hostlist-exclude|ipset|ipset-exclude)=/ {
            sub(/^--[^=]*=/, ""); print; next
        }
        /^--lua-init=@/ { sub(/^--lua-init=@/, ""); print; next }
    ' | sort -u
}

# ---------------------------------------------------------------------------
# zf_verify NFQWS2_BIN — проверить результат самим nfqws2 (--dry-run).
# Это авторитетная проверка: nfqws2 разбирает аргументы своим парсером,
# загружает Lua-скрипты и списки, и выходит с кодом 0, ничего не запуская.
# ---------------------------------------------------------------------------
zf_verify() {
    local nfqws="$1" out rc
    [[ -x "$nfqws" ]] || { printf 'verify: нет бинарника %s\n' "$nfqws" >&2; return 1; }
    # ZF_OPT намеренно без кавычек — нужно разбиение на аргументы.
    # shellcheck disable=SC2086
    out=$("$nfqws" --dry-run --qnum="$ZF_QNUM" $ZF_OPT 2>&1); rc=$?
    if (( rc != 0 )); then
        printf '%s\n' "$out" | tail -3 >&2
        return 1
    fi
    return 0
}
