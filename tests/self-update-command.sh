#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

asset_dir="$TEST_DIR/assets"
bash "$PROJECT_DIR/scripts/build-release.sh" "$asset_dir" >/dev/null
release_version=$(sed -n 's/^version=//p' "$PROJECT_DIR/RELEASE")
export ZF_LIBRARY_MODE=1
export ZF_INSTALL_ROOT="$TEST_DIR/install"
export ZF_ZAPRET_BASE="$TEST_DIR/zapret"
export ZF_RUNTIME_DIR="$TEST_DIR/run"
export ZF_UPDATE_CACHE_DIR="$TEST_DIR/cache"
mkdir -p "$ZF_INSTALL_ROOT/releases/old" "$ZF_INSTALL_ROOT/lib" "$ZF_ZAPRET_BASE/nfq2" "$ZF_RUNTIME_DIR" \
    "$ZF_ZAPRET_BASE/init.d/sysv/custom.d"
printf '#!/usr/bin/env bash\nprintf "zapret-sonar 1.2.2\\n"\n' > "$ZF_INSTALL_ROOT/releases/old/zapret-sonar"
chmod +x "$ZF_INSTALL_ROOT/releases/old/zapret-sonar"
ln -s releases/old "$ZF_INSTALL_ROOT/current"
cat > "$ZF_INSTALL_ROOT/zapret-sonar" <<'EOF'
#!/usr/bin/env bash
root=$(cd "$(dirname "$0")" && pwd)
exec "$root/current/zapret-sonar" "$@"
EOF
chmod +x "$ZF_INSTALL_ROOT/zapret-sonar"
printf '#!/usr/bin/env bash\nprintf "github version v1.0.9 (test)\\n"\n' > "$ZF_ZAPRET_BASE/nfq2/nfqws2"
chmod +x "$ZF_ZAPRET_BASE/nfq2/nfqws2"

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"
need_root() { return 0; }
_zf_lock() { :; }
_zf_invalidate_update_caches() { :; }
chown() { :; }
curl() {
    local out="" src
    while (( $# )); do
        if [[ "$1" == -o ]]; then out="$2"; shift 2; else shift; fi
    done
    [[ "$out" == *SHA256SUMS ]] && src="$asset_dir/SHA256SUMS" || src="$asset_dir/zapret-sonar-v$release_version.tar.gz"
    cp "$src" "$out"
}

cmd_self_update --force --version "$release_version" >/dev/null
# Хук ставится из обновлённого кода и должен появиться сразу, не дожидаясь `use`.
hook="$ZF_ZAPRET_BASE/init.d/sysv/custom.d/50-sonar-udp-conntrack"
[[ -f "$hook" && ! -L "$hook" ]] || { printf 'FAIL: self-update did not write the UDP conntrack hook\n' >&2; exit 1; }
[[ "$(stat -c %a "$hook")" == 644 ]]
grep -q 'sonar-udp-conntrack' "$hook"
new_target=$(readlink "$ZF_INSTALL_ROOT/current")
[[ "$new_target" == "releases/$release_version"-* ]]
[[ "$(readlink "$ZF_INSTALL_ROOT/previous")" == releases/old ]]
[[ "$(ZF_LIBRARY_MODE=0 "$ZF_INSTALL_ROOT/zapret-sonar" --version)" == "zapret-sonar $release_version" ]]
cmd_self_update --force --version "$release_version" >/dev/null
[[ "$(readlink "$ZF_INSTALL_ROOT/current")" == "$new_target" ]]
printf 'PASS: self-update command downloads, verifies and activates a release\n'

# SELinux active: release tree is relabeled before the version smoke test.
ln -sfn releases/old "$ZF_INSTALL_ROOT/current"
rm -rf "$ZF_INSTALL_ROOT/releases/$release_version"-*
RELABEL_LOG="$TEST_DIR/restorecon.log"
: > "$RELABEL_LOG"
getenforce() { printf 'Enforcing\n'; }
restorecon() { printf '%s\n' "$*" >> "$RELABEL_LOG"; }
cmd_self_update --force --version "$release_version" >/dev/null
grep -qF "$ZF_INSTALL_ROOT/releases/$release_version" "$RELABEL_LOG"
new_target=$(readlink "$ZF_INSTALL_ROOT/current")
[[ "$new_target" == "releases/$release_version"-* ]]

# SELinux active without restorecon: abort before switching releases.
ln -sfn releases/old "$ZF_INSTALL_ROOT/current"
rm -rf "$ZF_INSTALL_ROOT/releases/$release_version"-*
command() {
    if [[ "${1:-}" == -v && "${2:-}" == restorecon ]]; then return 1; fi
    builtin command "$@"
}
set +e
out=$(cmd_self_update --force --version "$release_version" 2>&1); rc=$?
set -e
unset -f command
(( rc != 0 ))
[[ "$out" == *restorecon* ]]
[[ "$(readlink "$ZF_INSTALL_ROOT/current")" == releases/old ]]
printf 'PASS: self-update restores SELinux contexts and aborts when restorecon is missing\n'
