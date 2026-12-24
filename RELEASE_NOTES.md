## Кого касается

Пользователей zapret-sonar 2.x, которые обновляют движок zapret2 или стратегии Flowseal, устанавливают инструмент на системы с nftables/iptables и SELinux, а также тех, кто использовал `MIGRATE_ZAPRET=1` для миграции неуправляемой zapret v1.

## Как обновиться

С 2.0.x: `sonar self-update`. Затем при необходимости `sudo sonar upgrade` и `sudo sonar update`.

Для миграции с zapret-sonar 1.x: на версии 1.4.1 выполните `sonar self-update --version 2.1.0`, затем `sudo sonar migrate`.

## Изменения

- **Сохранение backend и безопасная работа с nftables.** Выбранный в управляемом конфиге `FWTYPE` больше не перезаписывается автоопределением. Перед заменой установки или миграцией проверяется, что nft-таблица принадлежит zapret-sonar (ownership marker и правила); сервис останавливается только после этой проверки, а таблица удаляется только при фактическом backend nftables. При ошибке до начала изменений установка не откатывается разрушительно.
- **SELinux в обновлениях.** Общий helper `restorecon` используется при установке, `sonar upgrade`, `sonar self-update`, откате `upgrade` и откате миграции; контексты восстанавливаются до запуска сервиса. Если SELinux активен, а `restorecon` недоступен, операция отменяется заранее.
- **Точные откаты `upgrade` и `update`.** Обновление движка сохраняет полный снимок рабочего дерева, защищает управляемые config/маркер и локальный `custom.d`, удаляет исчезнувшие upstream-файлы и не перезаписывает локальные файлы вне движка. `sonar update` сохраняет исходное состояние сервиса, точные config и ownership marker; сбой записи версии или каталог вместо `.flowseal-version` откатывают транзакцию.
- **Проверки без proxy и честная скорость.** Все HTTP/media-запросы `sonar check` используют `-q --noproxy '*'`. Для цели скорости ответы 5xx, таймаут, незавершённый редирект и оборванная передача дают `NOT CHECKED` с повтором; известный HTTP-статус (например 451) сохраняется как `FAIL`.
- **Безопасная обработка архивов.** Архивы Flowseal и zapret2 структурно проверяются до распаковки: отвергаются симлинки, неожиданные типы и пути вне дерева; распаковка идёт без сохранения чужих владельцев и прав. Набор Flowseal проверяется и при чистой установке.
- **Меньше неявных обходов.** `sonar update` больше не переключается на ветку `main` при сбое GitHub API. Публичный путь `MIGRATE_ZAPRET=1` удалён: установщик отказывает на неуправляемой zapret v1 с инструкцией, управляемая установка 1.x переводится через `sonar migrate`.
- **Безопаснее установка и удаление.** Установщик не перезаписывает чужие команды в `BIN_DEST` (короткие алиасы пропускаются, канонические имена защищены). Убран побочный `set -e` при чтении конфига. Бэкапы миграции и `uninstall` создаются приватно (режим 600) с уникальными именами; `uninstall` автоматически сохраняет `config`, `config.orig` и пользовательские `*-user.txt` перед удалением и отказывается молча терять симлинки.
- **Документация и подача.** README и README.en обновлены: новый верх с wordmark, demo GIF, social preview и сокращённое описание. Инструкция ручного возврата 2.x → 1.x проверяет целостность архива и юнита до удаления дерева. Форма bug report принимает отчёт без диагностики, если указаны ОС, версия и этап сбоя.

## English summary

- **FWTYPE and nftables ownership.** Managed `FWTYPE` is preserved; before reinstall or migration the nft table must match zapret-sonar ownership marker and rules, and is deleted only for the nftables backend. Failures before mutation no longer trigger a destructive rollback.
- **SELinux on updates.** A shared `restorecon` helper is used by install, `sonar upgrade`, `sonar self-update`, the upgrade rollback and the migration rollback, relabeling before service start; active SELinux without `restorecon` aborts early.
- **Exact rollbacks.** Engine upgrade keeps a full tree snapshot, protects managed config/marker and local `custom.d`, removes vanished upstream files and refuses local-file collisions. `sonar update` preserves service state and exact config/marker; version write failures roll back.
- **Proxy-free checks and honest speed results.** Health curl calls use `-q --noproxy '*'`; speed target 5xx, timeouts, stalled redirects and truncated transfers produce `NOT CHECKED` after a retry, while known HTTP errors such as 451 remain `FAIL`.
- **Archive safety.** Flowseal and zapret2 archives are structurally validated before extraction; links, unexpected types and paths outside the tree are rejected, and Flowseal trees are validated on clean install.
- **Removed implicit paths.** `sonar update` no longer falls back to `main`; `MIGRATE_ZAPRET=1` is removed and the installer refuses unmanaged zapret v1 with instructions (managed 1.x migrates via `sonar migrate`).
- **Safer install and uninstall.** Foreign commands in `BIN_DEST` are not overwritten, the config reader no longer flips `set -e`, migration/uninstall backups are private and unique, and `uninstall` saves user config and `*-user.txt` before removal.
- **Documentation and presentation.** README/README.en have a new header, wordmark, demo GIF, social preview and shorter layout; manual 2.x to 1.x rollback verifies archive and unit data before cleanup; bug report form works without diagnostics when OS, version and failure stage are given.

Version 2.1.0.
