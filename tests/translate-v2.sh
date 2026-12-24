#!/usr/bin/env bash
# Контрактный тест транслятора для диалекта Flowseal 2.x (winws2.exe + Lua).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

dir="$TEST_DIR/fs"
mkdir -p "$dir/bin" "$dir/lists" "$dir/lua" "$dir/strategies"
for f in list-general.txt list-exclude.txt ipset-all.txt ipset-exclude.txt; do
    : > "$dir/lists/$f"
done
for f in blobs.lua zapret-lib.lua zapret-antidpi.lua wssize-compensate.lua wssize-retry.lua; do
    : > "$dir/lua/$f"
done

cat > "$dir/strategies/general (ALT).bat" <<'BAT'
@echo off
cd /d "%~dp0"
set "BIN=%~dp0bin\"
set "LISTS=%~dp0lists\"
set "LUA=%~dp0lua\"
start "zapret: %~n0" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,%GameFilterTCP% --wf-udp-out=443,19294-19344,%GameFilterUDP% %YoutubeWSOptions% ^

--blob=zero4:0x00000000 ^

--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init="zero256=string.rep(string.char(0),256)" ^

--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^

%YoutubeWSProfile% ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt" --hostlist="%LISTS%list-general-user.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5
exit /b
set AFTER_WINWS=must-not-leak
BAT

# shellcheck source=../lib/translate.sh
source "$PROJECT_DIR/lib/translate.sh"

zf_translate "$dir/strategies/general (ALT).bat" "$dir/bin" "$dir/lists" off
[[ "$ZF_PORTS_TCP" == "80,443,12" ]]
[[ "$ZF_PORTS_UDP" == "443,19294-19344,12" ]]
[[ "$ZF_OPT" == *"--lua-init=@$dir/lua/blobs.lua"* ]]
[[ "$ZF_OPT" == *"--lua-init=@$dir/lua/wssize-compensate.lua"* ]]
[[ "$ZF_OPT" == *"--name=GooglevideoWS"* ]]
[[ "$ZF_OPT" == *"--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5"* ]]
[[ "$ZF_OPT" == *"--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5"* ]]
[[ "$ZF_OPT" == *"--ipset-exclude=$dir/lists/ipset-exclude.txt"* ]]
[[ "$ZF_OPT" == *"--hostlist=$dir/lists/list-general.txt"* ]]
[[ "$ZF_OPT" == *"--lua-init=zero256=string.rep(string.char(0),256)"* ]]
[[ "$ZF_OPT" != *"%"[A-Za-z0-9_]*"%"* ]]
[[ "$ZF_OPT" != *"--wf-"* ]]
[[ "$ZF_OPT" != *'"'* ]]
[[ "$ZF_OPT" != *"AFTER_WINWS"* ]]
[[ "$ZF_OPT" != *"exit /b"* ]]
# Аргументы после пустой строки внутри продолжения не потеряны.
[[ "$ZF_OPT" == *"--lua-init=@$dir/lua/zapret-lib.lua"* ]]
printf 'PASS: Flowseal 2.x strategy translates to an nfqws2 argument line\n'

refs=$(zf_referenced_files)
grep -qxF "$dir/lua/blobs.lua" <<< "$refs"
grep -qxF "$dir/lua/zapret-lib.lua" <<< "$refs"
grep -qxF "$dir/lua/wssize-compensate.lua" <<< "$refs"
grep -qxF "$dir/lists/list-general.txt" <<< "$refs"
grep -qxF "$dir/lists/ipset-exclude.txt" <<< "$refs"
if grep -q 'zero4' <<< "$refs"; then printf 'FAIL: excluded blob zero4 leaked into refs\n' >&2; exit 1; fi
printf 'PASS: referenced Lua scripts and lists are reported\n'

# GameFilter on/off keeps the firewall port list valid.
zf_translate "$dir/strategies/general (ALT).bat" "$dir/bin" "$dir/lists" both
[[ "$ZF_PORTS_TCP" == "80,443,1024-65535" ]]
[[ "$ZF_OPT" == *"--filter-tcp=80,443"* ]]
printf 'PASS: GameFilter placeholders are substituted\n'

# Unknown placeholder is rejected (fail-closed).
sed 's/%YoutubeWSProfile%/%UnknownThing%/' "$dir/strategies/general (ALT).bat" > "$dir/strategies/bad-placeholder.bat"
if zf_translate "$dir/strategies/bad-placeholder.bat" "$dir/bin" "$dir/lists" off >/dev/null 2>&1; then
    printf 'FAIL: unknown placeholder was accepted\n' >&2
    exit 1
fi
printf 'PASS: unknown placeholder is rejected\n'

# Shell metacharacters are still rejected.
sed 's/--payload=tls_client_hello/--payload=tls_client_hello; touch \/tmp\/x/' "$dir/strategies/general (ALT).bat" > "$dir/strategies/bad-meta.bat"
if zf_translate "$dir/strategies/bad-meta.bat" "$dir/bin" "$dir/lists" off >/dev/null 2>&1; then
    printf 'FAIL: shell metacharacters were accepted\n' >&2
    exit 1
fi
printf 'PASS: shell metacharacters are rejected\n'

# winws.exe (Flowseal 1.x) is no longer accepted by this dialect.
printf '@echo off\n"%s" --wf-tcp=443 --dpi-desync=fake\n' 'winws.exe' > "$dir/strategies/v1.bat"
if zf_translate "$dir/strategies/v1.bat" "$dir/bin" "$dir/lists" off >/dev/null 2>&1; then
    printf 'FAIL: legacy winws.exe strategy was accepted\n' >&2
    exit 1
fi
printf 'PASS: legacy winws.exe strategy is rejected\n'

printf 'All Flowseal 2.x translation tests passed.\n'
