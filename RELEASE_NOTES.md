## Изменения

- Миграция zapret-sonar 1.x на zapret2 теперь работает и на системах с SELinux в режиме enforcing (Fedora). После установки движка и при откате контексты `/opt/zapret` и systemd-юнита восстанавливаются через `restorecon` до запуска сервиса. Если SELinux активен, а `restorecon` недоступен, миграция останавливается до изменения установки.
- В README и README.en добавлено ограничение: профили `Youtube`/`Googlevideo` из Flowseal 2.0.0 ломают TLS у не-браузерных клиентов (Python, yt-dlp, медиаплееры), если провайдер не блокирует YouTube напрямую. В качестве обходного варианта указана стратегия без профиля Youtube, например `general (ALT5).bat`.
- В README.en исправлен путь к `blockcheck2.sh`.
- Версия 2.0.1.

Обновление с 2.0.0: `sonar self-update`. Движок zapret2 и стратегии Flowseal при этом не меняются.

## English summary

- Migration from zapret-sonar 1.x to zapret2 now works on systems with SELinux in enforcing mode (Fedora). After installing the engine and during rollback, `/opt/zapret` and the systemd unit labels are restored with `restorecon` before the service starts. If SELinux is active and `restorecon` is missing, the migration stops before changing the installation.
- README and README.en now document that Flowseal 2.0.0 `Youtube`/`Googlevideo` profiles break TLS for non-browser clients (Python, yt-dlp, media players) when the provider does not block YouTube directly; a strategy without the Youtube profile, such as `general (ALT5).bat`, is suggested as a workaround.
- Fixed the `blockcheck2.sh` path in README.en.
- Version 2.0.1.

Updating from 2.0.0: run `sonar self-update`. The zapret2 engine and Flowseal strategies are not changed.
