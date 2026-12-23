## Изменения

- Движок переведён на zapret2 (`nfqws2`, bol-van/zapret2 v1.0.9), стратегии на Flowseal 2.x (`winws2.exe` и Lua-профили). Поддержка zapret v1 удалена.
- Sonar читает Lua-профили Flowseal 2.x: подстановки `%LUA%`, `%YoutubeWS*%`, `%GameFilter*%`, порты `--wf-tcp-out`/`--wf-udp-out`, пути к спискам и фейкам. Все 24 стратегии Flowseal 2.0.0 прошли `nfqws2 --dry-run`.
- В наборе Flowseal теперь обязателен каталог `lua/`.
- Сгенерированный конфиг использует ключи zapret2 (`NFQWS2_ENABLE`, `NFQWS2_PORTS_TCP/UDP`, `NFQWS2_*_PKT_*`, `NFQWS2_OPT`) и явно задаёт `QNUM=200` и `ZAPRET_NFT_TABLE=zapret`. `NFQWS2_OPT` начинается с `--chdir=<flowseal-current>`, чтобы `blobs.lua` находил `.bin` из набора Flowseal.
- `sonar upgrade` и проверка обновлений работают с `bol-van/zapret2`. Обновление движка ставит полное дерево (`nfqws2`, `ip2net`, `mdig`, `lua/`, `common/`, `init.d/`) с бэкапом и откатом.
- `sonar doctor`, удаление и `status` учитывают `nfqws2`, `init.d/sysv/zapret2` и nft-объекты zapret2. Просмотр стратегии показывает Lua-методы, blob-ы и профили.
- Миграция zapret-sonar 1.x на zapret2 без переустановки. На 1.4.1 выполните `sonar self-update --version 2.0.0`, затем `sudo sonar migrate` (или ещё раз `sonar self-update`). Миграция скачивает проверенные zapret2 v1.0.9 и Flowseal 2.0.0, сохраняет дерево `/opt/zapret` и systemd-юнит в `/var/backups/zapret-sonar/pre-v2-*`, переносит пользовательские списки и режимы, пересобирает конфиг для прежней стратегии и запускает сервис, если он работал. При сбое установка и юнит восстанавливаются из бэкапа. Если сервис работал, а прежняя стратегия недоступна, миграция откатывается. До её завершения несовместимые команды заблокированы с подсказкой.
- `install.sh` ставит zapret2 v1.0.9 и Flowseal 2.0.0, удаляет v1-файлы (`nfq/`, `init.d/sysv/zapret`, старый юнит) и создаёт юнит на основе `init.d/systemd/zapret2.service`.
- Версия 2.0.0.

## Ограничения

- Успешный `sonar check` не доказывает работу Discord Voice и воспроизведения YouTube; отдельные UDP/Voice и throughput probes не реализованы.
- `sha256sum.txt` zapret2 покрывает только бинарники (`nfqws2`, `ip2net`, `mdig`); `lua/`, `init.d/` и `common/` загружаются по TLS.
- UDP conntrack-хук реализован для nftables; ветка iptables не покрыта.
- Автоматический откат при сбое миграции восстанавливает дерево `/opt/zapret` и systemd-юнит из `/var/backups/zapret-sonar/pre-v2-*`. После успешной миграции вернуться к v1 автоматически нельзя. Ручной возврат: остановите сервис (`sudo sonar stop`). Выберите один архив `pre-v2-*.tar.gz` и проверьте, что рядом лежит файл с тем же именем `pre-v2-*.tar.gz.unit.tar` или `pre-v2-*.tar.gz.unit.absent`. Удалите содержимое `/opt/zapret`, кроме каталогов `zapret-sonar`, `.bak` и `tmp`, и распакуйте выбранный архив в `/opt/zapret`. Если есть `.unit.tar`, восстановите юнит командой `tar -xpf <выбранный архив>.unit.tar -C /etc/systemd/system`; если есть `.unit.absent`, удалите `/etc/systemd/system/zapret.service`. Затем выполните `systemctl daemon-reload`, переключите ссылку `/opt/zapret/zapret-sonar/current` на цель из ссылки `previous` и запустите сервис, если он работал до миграции.

## English summary

- The engine is zapret2 (`nfqws2`, bol-van/zapret2 v1.0.9), with Flowseal 2.x strategies (`winws2.exe` and Lua profiles). zapret v1 support is removed.
- Sonar reads Flowseal 2.x Lua profiles: `%LUA%`, `%YoutubeWS*%`, `%GameFilter*%` substitutions, `--wf-tcp-out`/`--wf-udp-out` ports, and paths to lists and payloads. All 24 Flowseal 2.0.0 strategies passed `nfqws2 --dry-run`.
- The Flowseal set now requires the `lua/` directory.
- The generated config uses zapret2 keys (`NFQWS2_ENABLE`, `NFQWS2_PORTS_TCP/UDP`, `NFQWS2_*_PKT_*`, `NFQWS2_OPT`) and sets `QNUM=200` and `ZAPRET_NFT_TABLE=zapret`. `NFQWS2_OPT` starts with `--chdir=<flowseal-current>` so `blobs.lua` finds the `.bin` payloads.
- `sonar upgrade` and update checks use `bol-van/zapret2`. The engine upgrade installs the full tree (`nfqws2`, `ip2net`, `mdig`, `lua/`, `common/`, `init.d/`) with backup and rollback.
- `sonar doctor`, uninstall and `status` understand `nfqws2`, `init.d/sysv/zapret2`, and zapret2 nft objects. The strategy preview shows Lua methods, blobs, and profiles.
- Migration from zapret-sonar 1.x to zapret2 without reinstalling. On 1.4.1 run `sonar self-update --version 2.0.0`, then `sudo sonar migrate` (or `sonar self-update` again). It downloads the verified zapret2 v1.0.9 and Flowseal 2.0.0, saves `/opt/zapret` and the systemd unit under `/var/backups/zapret-sonar/pre-v2-*`, preserves user lists and modes, rebuilds the config for the previous strategy, and starts the service if it was running. On failure the installation and unit are restored from the backup. With a running service and no usable previous strategy the migration rolls back. Until it completes, incompatible commands are blocked with a hint.
- `install.sh` installs zapret2 v1.0.9 and Flowseal 2.0.0, removes v1 files (`nfq/`, `init.d/sysv/zapret`, the old unit) and creates the unit from `init.d/systemd/zapret2.service`.
- Version 2.0.0.

## Limitations

- A passing `sonar check` does not prove Discord Voice or YouTube playback; dedicated UDP/Voice and throughput probes are not implemented.
- zapret2's `sha256sum.txt` covers binaries only (`nfqws2`, `ip2net`, `mdig`); `lua/`, `init.d/`, and `common/` are fetched over TLS.
- The UDP conntrack hook is implemented for nftables; the iptables branch is not covered.
- The automatic rollback on migration failure restores the `/opt/zapret` tree and the systemd unit from `/var/backups/zapret-sonar/pre-v2-*`. After a successful migration there is no automatic way back to v1. Manual return: stop the service (`sudo sonar stop`). Pick one `pre-v2-*.tar.gz` archive and confirm that a file with the same name plus `.unit.tar` or `.unit.absent` sits next to it. Remove the contents of `/opt/zapret` except the `zapret-sonar`, `.bak`, and `tmp` directories, then unpack the chosen archive into `/opt/zapret`. If `<chosen archive>.unit.tar` exists, restore the unit with `tar -xpf <chosen archive>.unit.tar -C /etc/systemd/system`; if `<chosen archive>.unit.absent` exists, delete `/etc/systemd/system/zapret.service`. Then run `systemctl daemon-reload`, point the `/opt/zapret/zapret-sonar/current` symlink to the target stored in `previous`, and start the service if it was running before the migration.
