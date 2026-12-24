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
quiet=0 noproxy=""
while (( $# )); do
    case "$1" in
        -q) quiet=1; shift ;;
        --noproxy) noproxy="$2"; shift 2 ;;
        -o|-m|-w) shift 2 ;;
        -s) shift ;;
        -*) exit 64 ;;
        *) break ;;
    esac
done
printf '%s|%s\n' "$quiet" "$noproxy" >> "${ZF_PROXY_ARGS:?}"
url="${@: -1}"
case "$url" in
    */blocked) printf '000' ;;
    *) printf '200' ;;
esac
EOF
chmod +x "$fake_bin/curl"
export PATH="$fake_bin:$PATH"
export ZF_PROXY_ARGS="$TEST_DIR/args"
export https_proxy="http://127.0.0.1:9"
export http_proxy="http://127.0.0.1:9"
export ALL_PROXY="socks5://127.0.0.1:9"

# shellcheck source=../lib/health.sh
source "$PROJECT_DIR/lib/health.sh"
# shellcheck disable=SC2034
ZF_HEALTH_TARGETS_STRICT=("https://example.test/blocked")
# shellcheck disable=SC2034
ZF_HEALTH_TARGETS_CONTROL=("https://example.test/control")

zf_check_host "https://example.test/" "$TEST_DIR/host.result" >/dev/null
IFS=$'\t' read -r _ _ status _ < "$TEST_DIR/host.result"
[[ "$status" == PASS ]]

zf_baseline >/dev/null
# shellcheck disable=SC2034
ZF_BASELINE_BLOCKED=("https://example.test/blocked")
# shellcheck disable=SC2034
ZF_BASELINE_WORKING=("https://example.test/control")
zf_score_strategy >/dev/null || true

total=$(wc -l < "$ZF_PROXY_ARGS")
(( total >= 4 ))
if grep -vqx '1|\*' "$ZF_PROXY_ARGS"; then
    printf 'FAIL: a health curl call did not use -q --noproxy\n' >&2
    cat "$ZF_PROXY_ARGS" >&2
    exit 1
fi
printf 'PASS: health checks ignore proxy environment variables\n'
