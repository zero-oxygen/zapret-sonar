#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MANIFEST="${ZF_VM_UPSTREAM_MANIFEST:-$SCRIPT_DIR/upstream.tsv}"

out=""
url=""
url_count=0
while (( $# > 0 )); do
    case "$1" in
        -o|--output)
            (( $# >= 2 )) || exit 2
            out="$2"
            shift 2
            ;;
        -f|-s|-S|-L|--fail|--silent|--show-error|--location|--retry-all-errors) shift ;;
        --retry|-m|--max-time)
            (( $# >= 2 )) || exit 2
            [[ "$2" =~ ^[0-9]+$ ]] || exit 2
            shift 2
            ;;
        -fsSL) shift ;;
        -*) printf 'unsupported curl fixture option: %s\n' "$1" >&2; exit 2 ;;
        *) url="$1"; url_count=$((url_count + 1)); shift ;;
    esac
done

[[ -n "$url" && "$url_count" == 1 ]] || exit 2

# GitHub "latest release" API used by update checks and migration. The tag
# comes from the pinned manifest so the VM never talks to the network.
case "$url" in
    https://api.github.com/repos/bol-van/zapret2/releases/latest) repo_name=zapret2 ;;
    https://api.github.com/repos/Flowseal/zapret-discord-youtube/releases/latest) repo_name=flowseal ;;
    *) repo_name="" ;;
esac
if [[ -n "$repo_name" ]]; then
    tag=$(awk -F '\t' -v n="$repo_name" '$1 == n && $1 !~ /^#/ { print $3; exit }' "$MANIFEST" \
        | sed -E 's#.*/download/([^/]+)/.*#\1#')
    [[ -n "$tag" ]] || { printf 'VM fixture has no pinned tag for %s\n' "$repo_name" >&2; exit 22; }
    if [[ -n "$out" ]]; then
        printf '{"tag_name":"%s"}\n' "$tag" > "$out"
    else
        printf '{"tag_name":"%s"}\n' "$tag"
    fi
    exit 0
fi

[[ -n "$out" ]] || exit 2
source_file=$(awk -F '\t' -v url="$url" '$1 !~ /^#/ && $3 == url { print $2; found=1; exit } END { if (!found) exit 1 }' "$MANIFEST") || {
    # Self-update/migration fixtures: the locally built release asset.
    case "$url" in
        https://github.com/zero-oxygen/zapret-sonar/releases/download/v*/zapret-sonar-v*.tar.gz|https://github.com/zero-oxygen/zapret-sonar/releases/download/v*/SHA256SUMS)
            asset=${url##*/}
            if [[ -f "$ZF_VM_INPUT_DIR/release-asset/$asset" ]]; then
                install -m 0644 "$ZF_VM_INPUT_DIR/release-asset/$asset" "$out"
                exit 0
            fi
            ;;
    esac
    printf 'unexpected VM fixture URL: %s\n' "$url" >&2
    exit 22
}

expected=$(awk -F '\t' -v url="$url" '$1 !~ /^#/ && $3 == url { print $4; exit }' "$MANIFEST")
actual=$(sha256sum "${ZF_VM_INPUT_DIR:?}/$source_file" | awk '{print $1}')
[[ "$actual" == "$expected" ]] || { printf 'VM fixture checksum mismatch: %s\n' "$source_file" >&2; exit 1; }

install -m 0644 "${ZF_VM_INPUT_DIR:?}/$source_file" "$out"
