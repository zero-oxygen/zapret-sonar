## Изменения

- Движок переведён на zapret2 (`nfqws2`, bol-van/zapret2 v1.0.9) и стратегии Flowseal 2.x (`winws2.exe` + Lua-профили). Поддержка zapret v1 удалена; dual-backend не предусмотрен.
- `lib/translate.sh` понимает диалект Flowseal 2.x: `winws2.exe`, пустые строки внутри `^`-продолжений, подстановки `%LUA%`, `%YoutubeWSProfile%`, `%YoutubeWSOptions%`, `%GameFilter*%`, извлечение портов `--wf-tcp-out/--wf-udp-out`, удаление WinDivert-флагов (`--wf-*`), отказ при неизвестной подстановке `%…%`. Все 24 стратегии Flowseal 2.0.0 проходят `nfqws2 --dry-run`.
- Набор Flowseal теперь включает `lua/` (`blobs.lua`, `zapret-lib.lua`, `zapret-antidpi.lua`, …); без `lua/` набор отклоняется.
- Генерируемый конфиг использует ключи zapret2 (`NFQWS2_ENABLE`, `NFQWS2_PORTS_TCP/UDP`, `NFQWS2_*_PKT_*`, `NFQWS2_OPT`), явно задаёт `QNUM` и `ZAPRET_NFT_TABLE=zapret`, а `NFQWS2_OPT` начинается с `--chdir=<flowseal-current>`, чтобы `blobs.lua` находил `.bin` из набора Flowseal.
- `sonar upgrade` и проверка обновлений переведены на `bol-van/zapret2`; апгрейд движка ставит полное дерево (`nfqws2`, `ip2net`, `mdig`, `lua/`, `common/`, `init.d/`) с бэкапом и откатом.
- `sonar doctor`, ownership/uninstall и `status` учитывают `nfqws2`, `init.d/sysv/zapret2` и nft-объекты zapret2; предпросмотр стратегии показывает Lua-методы, blob-и и профили.
- Миграция zapret-sonar 1.x (zapret v1) на zapret2 без переустановки: `sonar self-update` на 1.4.1 переключает только код, а повторный `sonar self-update` или `sudo sonar migrate` распознаёт движок zapret v1 и выполняет миграцию. Создаётся бэкап `/var/backups/zapret-sonar/pre-v2-*.tar.gz`, ставятся zapret2 и Flowseal 2.x, переносятся пользовательские списки и режимы, конфиг пересобирается для прежней стратегии, сервис перезапускается; при сбое или если прежняя стратегия недоступна при активном сервисе выполняется откат. До завершения миграции несовместимые команды заблокированы с подсказкой.
- `install.sh` ставит zapret2 v1.0.9 и Flowseal 2.0.0, удаляет v1-файлы (`nfq/`, `init.d/sysv/zapret`, старый юнит) и создаёт юнит на основе `init.d/systemd/zapret2.service`.
- Версия 2.0.0.

## Ограничения

- Успешный `sonar check` не доказывает работу Discord Voice и воспроизведения YouTube; отдельные UDP/Voice и throughput probes не реализованы.
- `sha256sum.txt` zapret2 покрывает только бинарники (`nfqws2`, `ip2net`, `mdig`); `lua/`, `init.d/` и `common/` загружаются по TLS.
- UDP conntrack-хук реализован для nftables; ветка iptables не покрыта.
- Полный откат после миграции выполняется из бэкапа `/var/backups/zapret-sonar/pre-v2-*.tar.gz`; старый релиз zapret-sonar остаётся в `releases/previous`.

## English summary

- The engine is now zapret2 (`nfqws2`, bol-van/zapret2 v1.0.9) with Flowseal 2.x strategies (`winws2.exe` + Lua profiles). zapret v1 support is removed; no dual backend.
- `lib/translate.sh` handles the Flowseal 2.x dialect: `winws2.exe`, blank lines inside caret continuations, `%LUA%`/`%YoutubeWS*`/`%GameFilter*` substitutions, `--wf-tcp-out/--wf-udp-out` port extraction, removal of WinDivert flags (`--wf-*`), fail-closed on unknown `%...%`. All 24 Flowseal 2.0.0 strategies pass `nfqws2 --dry-run`.
- The Flowseal set now includes `lua/` (`blobs.lua`, `zapret-lib.lua`, `zapret-antidpi.lua`, ...); a set without `lua/` is rejected.
- The generated config uses zapret2 keys (`NFQWS2_ENABLE`, `NFQWS2_PORTS_TCP/UDP`, `NFQWS2_*_PKT_*`, `NFQWS2_OPT`), sets `QNUM` and `ZAPRET_NFT_TABLE=zapret` explicitly, and starts `NFQWS2_OPT` with `--chdir=<flowseal-current>` so `blobs.lua` finds the Flowseal `.bin` payloads.
- `sonar upgrade` and update checks use `bol-van/zapret2`; the engine upgrade installs the full tree (`nfqws2`, `ip2net`, `mdig`, `lua/`, `common/`, `init.d/`) with backup and rollback.
- `doctor`, ownership/uninstall and `status` understand `nfqws2`, `init.d/sysv/zapret2`, and zapret2 nft objects; the strategy preview shows Lua methods, blobs, and profiles.
- Migration from zapret-sonar 1.x (zapret v1) to zapret2 without reinstalling: `sonar self-update` on 1.4.1 switches the wrapper code only; a second `sonar self-update` or `sudo sonar migrate` detects the zapret v1 engine and performs the migration. It saves a backup to `/var/backups/zapret-sonar/pre-v2-*.tar.gz`, installs zapret2 and Flowseal 2.x, preserves user lists and modes, rebuilds the config for the previous strategy, and restarts the service; failures or a missing previous strategy with an active service roll back. Until migration completes, incompatible commands are blocked with a hint.
- `install.sh` installs zapret2 v1.0.9 and Flowseal 2.0.0, removes v1 files (`nfq/`, `init.d/sysv/zapret`, the old unit) and creates the unit from `init.d/systemd/zapret2.service`.
- Version 2.0.0.

## Limitations

- A passing `sonar check` does not prove Discord Voice or YouTube playback; dedicated UDP/Voice and throughput probes are not implemented.
- zapret2's `sha256sum.txt` covers binaries only (`nfqws2`, `ip2net`, `mdig`); `lua/`, `init.d/` and `common/` are fetched over TLS.
- The UDP conntrack hook is implemented for nftables; the iptables branch is not covered.
- A full rollback after migration is restored from `/var/backups/zapret-sonar/pre-v2-*.tar.gz`; the previous zapret-sonar release stays in `releases/previous`.
