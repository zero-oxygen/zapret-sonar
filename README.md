<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/wordmark-wide.png">
    <img src=".github/assets/wordmark-wide-light.png" alt="zapret-sonar" width="760">
  </picture>
</p>

<h1 align="center">zapret-sonar</h1>

<p align="center">
  <strong>Подбор стратегий <a href="https://github.com/Flowseal/zapret-discord-youtube">Flowseal</a> для <a href="https://github.com/bol-van/zapret2">zapret2</a> на Linux</strong>
</p>

<p align="center">
  TUI на fzf · проверка регрессий · безопасные обновления
</p>

<p align="center">
  <a href="README.md">Русский</a> | <a href="README.en.md">English</a>
</p>

<p align="center">
  <a href="https://github.com/zero-oxygen/zapret-sonar/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/zero-oxygen/zapret-sonar/ci.yml?branch=main&style=flat-square&label=CI" alt="CI"></a>
  <a href="https://github.com/zero-oxygen/zapret-sonar/releases/latest"><img src="https://img.shields.io/github/v/release/zero-oxygen/zapret-sonar?style=flat-square&sort=semver" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/zero-oxygen/zapret-sonar?style=flat-square" alt="License: MIT"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/tested_on-grey?style=flat-square" alt="tested on">
  <img src="https://img.shields.io/badge/Arch_Linux-1793D1?style=flat-square&logo=archlinux&logoColor=white" alt="Arch Linux">
  <img src="https://img.shields.io/badge/Fedora-51A2DA?style=flat-square&logo=fedora&logoColor=white" alt="Fedora">
  <img src="https://img.shields.io/badge/Ubuntu-E95420?style=flat-square&logo=ubuntu&logoColor=white" alt="Ubuntu">
</p>

<p align="center">
  <a href="#быстрый-старт">Быстрый старт</a> · <a href="#команды">Команды</a> · <a href="#tui">TUI</a> · <a href="#если-не-заработало">Если не заработало</a>
</p>

<p align="center">
  <img src="screenshots/demo.gif" alt="Демо sonar-tui: запуск, выбор стратегии и просмотр параметров" width="100%">
</p>

<p align="center">
  Демо. Запуск <code>sonar-tui</code>, выбор стратегии и просмотр её параметров.
</p>

## Что это

Linux-обёртка над [zapret2](https://github.com/bol-van/zapret2) (`nfqws2`) со стратегиями [Flowseal](https://github.com/Flowseal/zapret-discord-youtube) 2.x. Переводит `.bat`-стратегии и Lua-профили в аргументы `nfqws2`, управляет установкой, подбором, проверкой и обновлением.

- GNU/Linux с `systemd`, `nfqws2` и nftables (iptables-legacy поддерживается как вторичный режим).
- Не VPN и не прокси: трафик не отправляется на сторонний сервер.
- Стратегии и списки приходят из Flowseal; результат зависит от провайдера, вида блокировки и протокола.
- `sonar check` проверяет HTTP/CDN-цели и при поддержке `curl` отдельно пробует Discord через HTTP/3 без TCP fallback. Успех не доказывает работу Discord Voice, видео YouTube или самого механизма zapret.
- Профили `Youtube`/`Googlevideo` в Flowseal 2.0.0 ломают TLS у не-браузерных клиентов (Python, yt-dlp, медиаплееры), если провайдер не блокирует YouTube напрямую. Если такие клиенты не работают, выберите стратегию без профиля Youtube, например `general (ALT5).bat`, и проверьте `sonar check`.

> Версия 2.1.0 работает на zapret2 и Flowseal 2.x. Чтобы перевести установку zapret-sonar 1.x (zapret v1, Flowseal 1.x), на 1.4.1 выполните `sonar self-update --version 2.1.0`, затем `sudo sonar migrate`. Подробнее: [Миграция с 1.x](#миграция-с-1x-zapret-v1).

## Быстрый старт

Перед запуском учтите: `sudo sonar try --keep` временно останавливает и многократно перезапускает сервис. На сервере или удалённой машине это может прервать текущие соединения.

`install.sh` скачивает `zapret2` и стратегии Flowseal 2.x из GitHub, проверяет бинарники, устанавливает их в `/opt/zapret` и создаёт systemd-сервис. Автозапуск не включается автоматически.

```bash
git clone --branch v2.1.0 --depth 1 https://github.com/zero-oxygen/zapret-sonar.git
cd zapret-sonar
sudo ./install.sh
sudo sonar try --keep
sonar check
# необязательно, после ручной проверки:
sudo sonar enable
```

`try --keep` оставляет первую стратегию, прошедшую HTTP-проверки без обнаруженных регрессий. Это не значит, что она объективно лучшая для всех сайтов и протоколов. `enable` включает автозапуск уже настроенного сервиса.

`sonar check` только читает состояние и выполняет сетевые проверки, поэтому обычно не требует `sudo`. `sudo sonar enable` меняет systemd-autostart и требует права root.

Установка намеренно показана через checkout, а не через `curl | bash`: перед запуском от root можно просмотреть точную версию установщика. В качестве альтернативы используйте source archive нужного GitHub-тега.

## Миграция с 1.x (zapret v1)

Установка zapret-sonar 1.x переводится на zapret2 и Flowseal 2.x без ручной переустановки:

1. На zapret-sonar 1.4.1 выполните `sonar self-update --version 2.1.0`. Он обновит только код обёртки до 2.1.0, движок останется zapret v1.
2. Затем выполните `sudo sonar migrate` (или ещё раз `sonar self-update`). Команда скачает и проверит zapret2 v1.0.9 и Flowseal 2.0.0, сохранит дерево `/opt/zapret` и systemd-юнит в `/var/backups/zapret-sonar/pre-v2-*` (режим 600), перенесёт пользовательские списки и режимы, пересоберёт конфиг для прежней стратегии и запустит сервис, если он работал. При сбое установка и юнит восстанавливаются из бэкапа.
3. Если сервис работал, а прежней стратегии нет в Flowseal 2.0.0 или конфиг для неё не собирается, миграция отменяется и возвращает прежнюю установку. Если сервис был остановлен, установка останется без активного конфига: выберите стратегию заново (`sudo sonar try --keep`).

Перед миграцией полезно сохранить текущее состояние (`sonar export-diagnostic`, копия `config`, `*-user.txt`). Неуправляемую установку zapret v1 (не zapret-sonar) установщик не перезаписывает: сохраните и уберите её вручную, затем повторите `./install.sh`.

## Если не заработало

```bash
sonar doctor
sonar status
sonar baseline
sonar log
```

`baseline` сам временно останавливает активный сервис, выполняет замер без обхода и восстанавливает его состояние.

Проверьте также:

1. Secure DNS. DoT/DoH рекомендуется и необходим при DNS-подмене провайдером. `sonar status` видит системный DoT через `systemd-resolved`, но не браузерный DoH.
2. IPv6. Текущий конфиг задаёт `DISABLE_IPV6=1`; доступный IPv6 может обходить `nfqws2`.
3. Туннели. Клиентский full-tunnel может направить проверки мимо локального `nfqws2`. Серверный WG/AWG, чей транзит намеренно проходит через NFQUEUE, сам по себе не является ошибкой.
4. Если ни одна стратегия не помогает, используйте `/opt/zapret/blockcheck2.sh` для более глубокого подбора параметров.

## Требования

- GNU/Linux с `systemd`;
- bash 4+, curl, tar, sha256sum, flock, iproute2 и стандартные GNU coreutils/findutils/grep/sed;
- nftables (рекомендуется) или iptables вместе с `ipset` и `ip6tables`;
- `restorecon` из policycoreutils на системах с активным SELinux;
- fzf для TUI (опционально);
- git для показанного способа установки.

Bash completion: `source contrib/bash-completion.sh` или установите файл системно в `/etc/bash_completion.d/zapret-sonar`.

Установка, переустановка, управление сервисом и удаление проверены на Ubuntu Server 26.04 LTS, Arch Linux и Fedora 44 (x86_64). Матрица охватывает nftables, iptables-legacy с ipset и Fedora с SELinux Enforcing.

## Команды

### Подбор стратегии

| Команда | Назначение |
|---|---|
| `sonar list` | Показать стратегии (`*` отмечает применённую) |
| `sudo sonar use alt12` | Применить стратегию по полному имени или уникальной части |
| `sudo sonar try [--keep]` | Перебрать стратегии; `--keep` оставляет первую прошедшую |
| `sonar baseline` | Измерить доступность целей без обхода с безопасным восстановлением сервиса |

### Диагностика

| Команда | Назначение |
|---|---|
| `sonar check [--json\|--json-v2]` | Проверить HTTP/CDN и HTTP/3/QUIC; JSON v1 сохраняет прежний HTTP/content scope, v2 добавляет категории и отдельные результаты |
| `sonar doctor` | Проверить сервис, конфиг, nfqws2 и активную стратегию; `sudo sonar doctor` дополнительно проверяет firewall interception |
| `sonar status [--json]` | Показать состояние, режимы и версии; JSON не включает preflight |
| `sonar validate [--json]` | Проверить все стратегии через трансляцию и `nfqws2 --dry-run`, ничего не применяя |
| `sonar export-diagnostic [--output файл]` | Безопасный JSON для issue без сырого конфига, логов, адресов и пользовательских списков |
| `sonar log [-f] [период]` | Показать журнал systemd |
| `sonar --debug <команда>` | Включить shell trace и подробный curl |

`PASS` означает успешную конкретную проверку, `FAIL` означает ошибку, а `NOT CHECKED` означает, что проверка не дала осмысленного результата. Непроверенная цель не считается пройденной, но сама по себе не делает команду ошибочной; ненулевой код возвращается при наличии `FAIL`. `--json` сохраняет совместимую schema v1 с полем `skipped`, а `--json-v2` возвращает `not_checked` и результаты категорий `http`, `content`, `speed`, `quic`. Для цели скорости ответы 5xx, таймаут или незавершённый редирект дают `NOT CHECKED` после повтора, а не ложный `FAIL`.

QUIC probe использует `curl --http3-only` и отключает proxy, чтобы TCP fallback не дал ложный успех. Если Discord не отвечает, проверяется контрольная HTTP/3-цель: её успех означает `FAIL` только для Discord, а общий сбой обеих целей даёт `NOT CHECKED`. Такой результат показывает различие сетевых путей, но сам по себе не доказывает фильтрацию. Discord Voice/STUN этим probe не проверяется.

Код завершения соответствует результату команды: `0` означает успех, ненулевой код означает ошибку проверки или операции. JSON-команды сохраняют этот контракт, поэтому их можно безопасно использовать в мониторинге и автоматизации.

### Настройка

| Команда | Назначение |
|---|---|
| `sonar site <домен>` | Добавить домен; затем нужен `sudo sonar restart` |
| `sonar site --list` | Показать пользовательские домены |
| `sonar site --remove <домен>` | Удалить домен; затем нужен `sudo sonar restart` |
| `sudo sonar gamefilter off\|tcp\|udp\|both` | Настроить игровые порты и сразу применить конфиг |
| `sudo sonar ipset none\|any\|loaded` | Изменить IP-фильтр; затем нужен `sudo sonar restart`; `any` может сломать доступ к обычным сайтам |

### Обновление и сервис

| Команда | Назначение |
|---|---|
| `sudo sonar update [--force]` | Обновить стратегии, списки, `.bin` и `lua/` Flowseal 2.x |
| `sudo sonar upgrade [--force]` | Обновить движок zapret2 (`nfqws2`, `ip2net`, `mdig`, `lua/`, `common/`, `init.d/`) с проверкой sha256 |
| `sonar self-update [--force] [--version <версия>]` | Обновить zapret-sonar из release asset с проверкой SHA-256 и rollback; на установке с движком zapret v1 вместо обновления завершает миграцию |
| `sudo sonar migrate` | Перевести установку zapret-sonar 1.x (движок zapret v1) на zapret2 и Flowseal 2.x с бэкапом и откатом |
| `sonar snapshots [--json]` | Показать текущий и резервный snapshots Flowseal |
| `sudo sonar rollback [snapshot]` | Переключиться на предыдущий или выбранный snapshot Flowseal |
| `sudo sonar start\|stop\|restart` | Управлять сервисом |
| `sudo sonar enable\|disable` | Управлять автозапуском |
| `sudo sonar uninstall` | Полностью удалить сервис и `/opt/zapret` (пользовательские данные сначала сохраняются в бэкап) |

## TUI

```bash
sonar-tui
```

TUI на [fzf](https://github.com/junegunn/fzf) показывает состояние сервиса и обновлений, позволяет смотреть параметры стратегии перед выбором, запускать проверки и менять настройки. Если `fzf` не установлен, используйте CLI или установите `fzf` отдельно. Проверка обновлений не блокирует интерфейс: пока идёт проверка, в шапке видно «проверка…», затем результат. Автообновление шапки работает, если fzf поддерживает `bg-transform-header`; в старых версиях статус обновится при следующей перерисовке меню.

В разделе настроек доступны добавление, просмотр и удаление пользовательских сайтов, обновление Flowseal, откат snapshots, обновление движка и самого zapret-sonar.

<img src="screenshots/tui-strategy-preview.png" alt="Выбор стратегии с preview" width="700">

<details>
<summary>Остальные скриншоты</summary>

<img src="screenshots/sonar-check.png" alt="sonar check" width="700">

<img src="screenshots/sonar-status.png" alt="sonar status" width="700">

<img src="screenshots/sonar-doctor.png" alt="sonar doctor" width="700">

<img src="screenshots/tui-main-menu.png" alt="Главное меню" width="700">

</details>

## Обновления и откат

- Flowseal собирается в staging и переключается атомарным симлинком `flowseal-current`. Версия фиксируется, а старые snapshots удаляются только после успешного применения активной стратегии.
- При ошибке возвращается предыдущий набор, повторно проверяются конфиг и сервис, а неполное восстановление сообщается явно.
- `sonar update` и `sonar upgrade` сохраняют исходное состояние сервиса: остановленный сервис остаётся остановленным, при сбое выполняется откат набора или дерева движка.
- Миграция 1.x → 2.x при сбое автоматически восстанавливает прежнюю установку и systemd-юнит из `pre-v2-*`.
- Если Flowseal временно недоступен, текущий набор продолжает работать. Посмотрите сохранённые версии через `sonar snapshots` и переключитесь командой `sudo sonar rollback [snapshot]`.

Ручной возврат с 2.x на 1.x не имеет отдельного механизма хранения v1 runtime. Бэкап миграции лежит в `/var/backups/zapret-sonar/pre-v2-<время>.tar.gz` (режим 600), рядом лежит `pre-v2-<время>.tar.gz.unit.tar` или отметка `pre-v2-<время>.tar.gz.unit.absent`.

1. Сначала проверьте целостность бэкапа и наличие файла/отметки юнита. Подставьте фактическое имя файла (его покажет `ls /var/backups/zapret-sonar/pre-v2-*.tar.gz`) в переменную `backup` и убедитесь, что команда не вывела ошибку, прежде чем что-либо удалять:
   ```bash
   backup="/var/backups/zapret-sonar/pre-v2-<время>.tar.gz"
   unit_ok=0
   if sudo test -f "$backup" && sudo tar -tzf "$backup" >/dev/null; then
     if sudo test -f "$backup.unit.tar"; then
       list=$(sudo tar -tf "$backup.unit.tar" 2>/dev/null) && grep -Fxq zapret.service <<< "$list" && unit_ok=1
     elif sudo test -f "$backup.unit.absent"; then
       unit_ok=1
     fi
   fi
   (( unit_ok )) || echo 'backup missing or corrupted: fix before uninstalling'
   ```
2. Остановите сервис и удалите установку 2.x: `sudo sonar uninstall` (он предварительно сохранит пользовательские данные) либо очистите `/opt/zapret` и systemd-юнит вручную.
3. Установите zapret-sonar 1.4.1 из тега: `git clone --branch v1.4.1 --depth 1 https://github.com/zero-oxygen/zapret-sonar.git zapret-sonar-1.4.1 && cd zapret-sonar-1.4.1 && sudo ./install.sh`.
4. Замените установленное дерево набором из бэкапа, сохранив wrapper 1.4.1; перед очисткой дерева ещё раз проверяются архив и наличие данных юнита:
   ```bash
   backup="/var/backups/zapret-sonar/pre-v2-<время>.tar.gz"
   unit_ok=0
   if sudo test -f "$backup" && sudo tar -tzf "$backup" >/dev/null; then
     if sudo test -f "$backup.unit.tar"; then
       list=$(sudo tar -tf "$backup.unit.tar" 2>/dev/null) && grep -Fxq zapret.service <<< "$list" && unit_ok=1
     elif sudo test -f "$backup.unit.absent"; then
       unit_ok=1
     fi
   fi
   if (( unit_ok )); then
     sudo find /opt/zapret -mindepth 1 -maxdepth 1 ! -name zapret-sonar -exec rm -rf -- {} + \
       && sudo tar -xzf "$backup" -C /opt/zapret \
       && sudo chown -R root:root /opt/zapret
   else
     echo 'backup missing or corrupted: tree not cleaned'
   fi
   ```
5. Верните systemd-юнит: если есть `"$backup.unit.tar"`, распакуйте его в `/etc/systemd/system` (`sudo tar -xpf "$backup.unit.tar" -C /etc/systemd/system`); если есть `"$backup.unit.absent"`, удалите `/etc/systemd/system/zapret.service`. На системах с SELinux выполните `sudo restorecon -R -x /opt/zapret` и, когда юнит есть, `sudo restorecon /etc/systemd/system/zapret.service`.
6. Выполните `sudo systemctl daemon-reload` и, если юнит восстановлен, `sudo systemctl start zapret`.

Архивы бэкапа доступны только root.

Для полной переустановки zapret-sonar используйте checkout или source archive нужного GitHub-тега и запустите `install.sh`; runtime asset `zapret-sonar-v*.tar.gz` предназначен для `sonar self-update` и не содержит установщик. Рабочий сервисный конфиг установщик сохраняет.

## Удаление

`sudo sonar uninstall` сохраняет `config`, `config.orig` и пользовательские `*-user.txt` в `/var/backups/zapret-sonar/uninstall-<время>.tar.gz` (режим 600), затем удаляет сервис, unit, правила, симлинки и весь `/opt/zapret`, включая snapshots. Путь к бэкапу печатается перед удалением.

## Ограничения проверок

- YouTube throttling на `googlevideo.com` не измеряется достоверно.
- Discord Voice и другие UDP-сценарии не проверяются. Если Discord HTTP/3 не проходит, а контрольная цель работает, `check` печатает подсказку запустить `sudo sonar doctor`: тот же симптом даёт локальная проблема UDP-conntrack, а не только фильтрация провайдера.
- HTTP/3 проверяется только для одной Discord HTTP-цели; это не покрывает Discord Voice/STUN или произвольные QUIC-сценарии.
- ClientHello curl отличается от браузерного, включая многопакетный TLS.
- `check` может пройти и без zapret, если цели доступны у провайдера; дифференциальную оценку делает `try` относительно baseline.

<details>
<summary>Как это работает, безопасность и структура</summary>

```text
.bat Flowseal 2.x (+ lua/) -> translate.sh -> NFQWS2_OPT -> nfqws2 --dry-run -> config -> systemctl restart
```

1. `lib/translate.sh` извлекает аргументы `winws2.exe`, подставляет `%BIN%`, `%LISTS%`, `%LUA%`, `%GameFilter*%` и `%YoutubeWS*%`, вырезает WinDivert-флаги (`--wf-*`) и отбрасывает Windows batch-команды.
2. Результат проверяется на оставшиеся `%...%` и shell-метасимволы, поскольку config загружается от root.
3. `nfqws2 --dry-run` разбирает аргументы, загружает Lua-скрипты и списки до изменения конфига.
4. Конфиг записывается атомарно и содержит маркеры выбранной стратегии и режимов. Выбранный `FWTYPE` сохраняется между применениями.
5. Сервис перезапускается только после успешной проверки; при ошибке возвращаются прежний конфиг и состояние сервиса.
6. `lib/zconfig.sh` пишет `init.d/sysv/custom.d/50-sonar-udp-conntrack`: в POSTNAT-режиме zapret помечает сгенерированные копии как `notrack`, и без хука UDP-ответы не сопоставляются с соединением и режутся политикой firewall. Хук возвращает tracking только UDP-копиям нефрагментированного IPv4; `sonar doctor` показывает, применён ли он.

Безопасность:

- Файлы установки в `/opt` принадлежат root; `sudoers` не изменяется.
- Исполняемый shell-конфиг создаётся только из санитизированной стратегии.
- Бинарники zapret2 (`nfqws2`, `ip2net`, `mdig`) сверяются с `sha256sum.txt` upstream-релиза; `lua/`, `init.d/` и `common/` в него не входят и загружаются по TLS.
- Архивы Flowseal и zapret2 структурно проверяются до распаковки: отвергаются ссылки, неожиданные типы и пути вне дерева; распаковка идёт без сохранения чужих владельцев и прав, а бинарники zapret2 затем сверяются с `sha256sum.txt`.
- Self-update использует собственный release archive и `SHA256SUMS`, проверяет структуру и синтаксис до атомарного переключения версии.
- Release asset собирается воспроизводимо только после тестов точного коммита тега. GitHub Actions проверяет коммит тега, собирает архив и создаёт черновик релиза. Релиз публикуется вручную.
- У Flowseal нет опубликованного checksum-файла; архив загружается по TLS и проверяется структурно.
- Все операции, изменяющие конфиг, списки, snapshots, бинарники или сервис, используют общий root-owned lock.

Структура:

```text
zapret-sonar                 CLI
zapret-sonar-tui             TUI на fzf
install.sh                   установщик
lib/translate.sh             парсер .bat -> NFQWS2_OPT
lib/zconfig.sh               генерация конфига и ipset-режимы
lib/health.sh                HTTP/content checks, baseline и scoring
lib/flowseal.sh              staging, activation, rollback и pruning
lib/migrate.sh               миграция zapret v1 -> zapret2
tests/                       smoke, safety и pinned Flowseal tests
tests/vm/                    lifecycle-тесты в изолированных VM
schemas/                     версионированные JSON Schema для машинного вывода
scripts/build-release.sh     сборка проверяемого release asset
.github/workflows/ci.yml     ShellCheck, syntax и regression tests
contrib/bash-completion.sh   completion для bash
```

</details>

## Благодарности

- [bol-van/zapret2](https://github.com/bol-van/zapret2): движок обхода DPI (Lua-стратегии)
- [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube): стратегии

## Лицензия

MIT
