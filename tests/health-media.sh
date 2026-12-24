#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

fake_bin="$TEST_DIR/bin"
mkdir -p "$fake_bin"
cat > "$fake_bin/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ "${1:-}" == -q ]] || { printf 'first argument must be -q\n' >&2; exit 64; }

out="" url="" location=0 max_redirs="" proto="" proto_redir="" quiet=0 noproxy=""
while (( $# )); do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        -L) location=1; shift ;;
        --max-redirs) max_redirs="$2"; shift 2 ;;
        --proto) proto="$2"; shift 2 ;;
        --proto-redir) proto_redir="$2"; shift 2 ;;
        -q) quiet=1; shift ;;
        --noproxy) noproxy="$2"; shift 2 ;;
        -m|-r|-w) shift 2 ;;
        -s) shift ;;
        -*) exit 64 ;;
        *) url="$1"; shift ;;
    esac
done

printf 'call\n' >> "${ZF_CURL_ARGS:?}.count"
printf '%s|%s|%s|%s|%s|%s|%s\n' "$url" "$location" "$max_redirs" "$proto" "$proto_redir" "$quiet" "$noproxy" > "${ZF_CURL_ARGS:?}"
case "${ZF_CURL_MODE:-pass}" in
    pass)
        dd if=/dev/zero of="$out" bs=1000001 count=1 status=none
        printf '206|409600'
        ;;
    stale) printf '410|0' ;;
    fail) printf '503|0' ;;
    redirect) printf '302|0' ;;
    slow) exit 28 ;;
    partial) printf '451|0'; exit 18 ;;
    truncated)
        dd if=/dev/zero of="$out" bs=1000001 count=1 status=none
        printf '206|409600'
        exit 18
        ;;
    flaky)
        calls=$(wc -l < "${ZF_CURL_ARGS:?}.count")
        if (( calls == 1 )); then
            printf '503|0'
        else
            dd if=/dev/zero of="$out" bs=1000001 count=1 status=none
            printf '206|409600'
        fi
        ;;
    *) exit 65 ;;
esac
EOF
chmod +x "$fake_bin/curl"

export PATH="$fake_bin:$PATH"
export ZF_CURL_ARGS="$TEST_DIR/curl-args"
export https_proxy="http://127.0.0.1:9"
export ALL_PROXY="socks5://127.0.0.1:9"

# shellcheck source=../lib/health.sh
source "$PROJECT_DIR/lib/health.sh"

speed_spec="${ZF_HEALTH_MEDIA[2]}"
[[ "$speed_spec" == 'https://discord.com/api/download?platform=linux&format=tar.gz|1000000||200' ]]

rm -f "$ZF_CURL_ARGS.count"
output=$(ZF_CURL_MODE=pass zf_check_media "$speed_spec" "$TEST_DIR/result")
[[ "$output" == *'тест скорости пройден'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == PASS && "$reason" == speed_threshold_met ]]
[[ "$http_code" == 206 && "$bytes" == 1000001 && "$speed_kbps" == 400 ]]
IFS='|' read -r url location max_redirs proto proto_redir quiet noproxy < "$ZF_CURL_ARGS"
[[ "$url" == 'https://discord.com/api/download?platform=linux&format=tar.gz' ]]
[[ "$location" == 1 && "$max_redirs" == 3 && "$proto" == '=https' && "$proto_redir" == '=https' ]]
[[ "$quiet" == 1 && "$noproxy" == '*' ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 1 ]]
printf 'PASS: media check disables proxy and quiet rc; speed target passes through bounded HTTPS redirects\n'

rm -f "$ZF_CURL_ARGS.count"
set +e
output=$(ZF_CURL_MODE=stale zf_check_media "$speed_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 2 ))
[[ "$output" == *'NOT CHECKED'* && "$output" == *'HTTP 410'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == NOT_CHECKED && "$reason" == stale_target && "$http_code" == 410 ]]
[[ "$target" == 'https://discord.com/api/download?platform=linux&format=tar.gz' ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 1 ]]

rm -f "$ZF_CURL_ARGS.count"
set +e
output=$(ZF_CURL_MODE=fail zf_check_media "$speed_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 2 ))
[[ "$output" == *'NOT CHECKED'* && "$output" == *'HTTP 503'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == NOT_CHECKED && "$reason" == http_status && "$http_code" == 503 ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 2 ]]

rm -f "$ZF_CURL_ARGS.count"
set +e
output=$(ZF_CURL_MODE=slow zf_check_media "$speed_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 2 ))
[[ "$output" == *'NOT CHECKED'* && "$output" == *'таймаут'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == NOT_CHECKED && "$reason" == connection_failed && "$http_code" == 000 ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 2 ]]

content_spec="${ZF_HEALTH_MEDIA[0]}"
set +e
output=$(ZF_CURL_MODE=fail zf_check_media "$content_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 1 ))
[[ "$output" == *'FAIL'* && "$output" == *'HTTP 503'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == content && "$status" == FAIL && "$reason" == http_status && "$http_code" == 503 ]]

rm -f "$ZF_CURL_ARGS.count"
output=$(ZF_CURL_MODE=flaky zf_check_media "$speed_spec" "$TEST_DIR/result")
[[ "$output" == *'тест скорости пройден'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == PASS && "$reason" == speed_threshold_met && "$http_code" == 206 ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 2 ]]

set +e
output=$(ZF_CURL_MODE=partial zf_check_media "$speed_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 1 ))
[[ "$output" == *'FAIL'* && "$output" == *'HTTP 451'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == FAIL && "$reason" == http_status && "$http_code" == 451 ]]
rm -f "$ZF_CURL_ARGS.count"
set +e
output=$(ZF_CURL_MODE=redirect zf_check_media "$speed_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 2 ))
[[ "$output" == *'NOT CHECKED'* && "$output" == *'HTTP 302'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == NOT_CHECKED && "$reason" == http_status && "$http_code" == 302 ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 2 ]]

rm -f "$ZF_CURL_ARGS.count"
set +e
output=$(ZF_CURL_MODE=truncated zf_check_media "$speed_spec" "$TEST_DIR/result"); rc=$?
set -e
(( rc == 2 ))
[[ "$output" == *'NOT CHECKED'* && "$output" == *'передача прервана'* ]]
IFS=$'\t' read -r category target status reason http_code bytes speed_kbps \
    _http_version _curl_exit_code _control_status _control_target < "$TEST_DIR/result"
[[ "$category" == speed && "$status" == NOT_CHECKED && "$reason" == connection_failed && "$http_code" == 206 ]]
[[ "$(wc -l < "$ZF_CURL_ARGS.count")" == 2 ]]

printf 'PASS: retry succeeds after transient speed failure and partial responses keep the HTTP status\n'

printf 'PASS: Discord media target preserves PASS/FAIL/NOT_CHECKED semantics without proxy interference\n'
