#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

export ZF_LIBRARY_MODE=1
export ZF_ZAPRET_BASE="$TEST_DIR/zapret"
export ZF_BACKUP_DIR="$TEST_DIR/backups"
export ZF_RUNTIME_DIR="$TEST_DIR/run"
export ZF_UPDATE_CACHE_DIR="$TEST_DIR/cache"
mkdir -p "$ZF_ZAPRET_BASE/.flowseal-releases/rel/lists" "$ZF_ZAPRET_BASE/flowseal-current" 2>/dev/null || true
rm -rf "$ZF_ZAPRET_BASE/flowseal-current"
mkdir -p "$ZF_ZAPRET_BASE/.flowseal-releases/rel/lists"
ln -s .flowseal-releases/rel "$ZF_ZAPRET_BASE/flowseal-current"
printf 'managed config\n' > "$ZF_ZAPRET_BASE/config"
printf 'original config\n' > "$ZF_ZAPRET_BASE/config.orig"
printf 'user.example\n' > "$ZF_ZAPRET_BASE/.flowseal-releases/rel/lists/list-general-user.txt"
printf 'exclude.example\n' > "$ZF_ZAPRET_BASE/.flowseal-releases/rel/lists/list-exclude-user.txt"
printf 'not user data\n' > "$ZF_ZAPRET_BASE/.flowseal-releases/rel/lists/list-general.txt"

# shellcheck source=../zapret-sonar
source "$PROJECT_DIR/zapret-sonar"

out=$(_zf_uninstall_backup_user_data)
[[ "$out" == *'пользовательские данные сохранены:'* ]]
backup=$(find "$ZF_BACKUP_DIR" -maxdepth 1 -name 'uninstall-*.tar.gz' | head -1)
[[ -n "$backup" && -f "$backup" ]]
[[ "$(stat -c %a "$backup")" == 600 ]]
mkdir -p "$TEST_DIR/extract"
tar -xzf "$backup" -C "$TEST_DIR/extract"
[[ "$(cat "$TEST_DIR/extract/config")" == 'managed config' ]]
[[ "$(cat "$TEST_DIR/extract/config.orig")" == 'original config' ]]
[[ "$(cat "$TEST_DIR/extract/flowseal-current/lists/list-general-user.txt")" == user.example ]]
[[ "$(cat "$TEST_DIR/extract/flowseal-current/lists/list-exclude-user.txt")" == exclude.example ]]
[[ ! -e "$TEST_DIR/extract/flowseal-current/lists/list-general.txt" ]]
printf 'PASS: uninstall backup preserves config and user lists with mode 600\n'

rm -f "$ZF_ZAPRET_BASE/config" "$ZF_ZAPRET_BASE/config.orig" \
    "$ZF_ZAPRET_BASE/.flowseal-releases/rel/lists/"*-user.txt
count_before=$(find "$ZF_BACKUP_DIR" -maxdepth 1 -name 'uninstall-*.tar.gz' | wc -l)
out=$(_zf_uninstall_backup_user_data)
[[ "$out" == *'не найдены'* ]]
count_after=$(find "$ZF_BACKUP_DIR" -maxdepth 1 -name 'uninstall-*.tar.gz' | wc -l)
[[ "$count_before" == "$count_after" ]]
printf 'PASS: uninstall skips backup when there is no user data\n'

# Несколько бэкапов в одну секунду не перезаписывают друг друга.
printf 'managed config\n' > "$ZF_ZAPRET_BASE/config"
count_before=$(find "$ZF_BACKUP_DIR" -maxdepth 1 -name 'uninstall-*.tar.gz' | wc -l)
out1=$(_zf_uninstall_backup_user_data)
out2=$(_zf_uninstall_backup_user_data)
[[ "$out1" != "$out2" ]]
count_after=$(find "$ZF_BACKUP_DIR" -maxdepth 1 -name 'uninstall-*.tar.gz' | wc -l)
[[ "$count_after" == "$((count_before + 2))" ]]
[[ "$(stat -c %a "$(find "$ZF_BACKUP_DIR" -maxdepth 1 -name 'uninstall-*.tar.gz' | tail -1)")" == 600 ]]
printf 'PASS: uninstall backups in the same second use unique files\n'

# Симлинк среди пользовательских данных: отказ без молчаливой потери.
printf 'target-data\n' > "$TEST_DIR/config-target"
rm -f "$ZF_ZAPRET_BASE/config"
ln -s "$TEST_DIR/config-target" "$ZF_ZAPRET_BASE/config"
set +e
out=$(_zf_uninstall_backup_user_data 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'симлинком'* ]]
rm -f "$ZF_ZAPRET_BASE/config"
printf 'PASS: symlinked user data aborts the uninstall backup\n'

# Ошибка создания каталога бэкапа возвращает ошибку, чтобы удаление не началось.
printf 'managed config\n' > "$ZF_ZAPRET_BASE/config"
printf 'not-a-dir\n' > "$TEST_DIR/backup-file"
set +e
out=$(ZF_BACKUP_DIR="$TEST_DIR/backup-file" _zf_uninstall_backup_user_data 2>&1); rc=$?
set -e
(( rc != 0 ))
[[ "$out" == *'удаление отменено'* ]]
printf 'PASS: backup failure is reported so uninstall stops before removal\n'
