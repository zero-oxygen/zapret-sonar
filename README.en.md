<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/wordmark-wide.png">
    <img src=".github/assets/wordmark-wide-light.png" alt="zapret-sonar" width="760">
  </picture>
</p>

<h1 align="center">zapret-sonar</h1>

<p align="center">
  <strong><a href="https://github.com/Flowseal/zapret-discord-youtube">Flowseal</a> strategies for <a href="https://github.com/bol-van/zapret2">zapret2</a> on Linux</strong>
</p>

<p align="center">
  fzf TUI · regression checks · safe updates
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
  <a href="#quick-start">Quick start</a> · <a href="#commands">Commands</a> · <a href="#tui">TUI</a> · <a href="#if-it-does-not-work">If it does not work</a>
</p>

<p align="center">
  <img src="screenshots/demo.gif" alt="sonar-tui demo: launch, strategy selection and parameter preview" width="100%">
</p>

<p align="center">
  Demo. Launching <code>sonar-tui</code>, selecting a strategy and viewing its parameters.
</p>

## What it is

A Linux wrapper for [zapret2](https://github.com/bol-van/zapret2) (`nfqws2`) built around [Flowseal](https://github.com/Flowseal/zapret-discord-youtube) 2.x strategies. It translates Flowseal `.bat` strategies and Lua profiles into `nfqws2` arguments and manages installation, selection, checks, and updates.

- GNU/Linux with `systemd`, `nfqws2`, and nftables (iptables-legacy is supported as a secondary mode).
- Not a VPN or proxy: traffic is not routed through a third-party server.
- Strategies and lists come from Flowseal; results depend on the provider, blocking method, and protocol.
- `sonar check` tests HTTP/CDN targets and, when supported by the installed `curl`, probes Discord over HTTP/3 without TCP fallback. Success does not prove that Discord Voice, YouTube video, or zapret itself is working.
- Flowseal 2.0.0 `Youtube`/`Googlevideo` profiles break TLS for non-browser clients (Python, yt-dlp, media players) when the provider does not block YouTube directly. If such clients fail, pick a strategy without the Youtube profile, for example `general (ALT5).bat`, and run `sonar check`.

> Version 2.1.0 runs on zapret2 and Flowseal 2.x. To migrate an existing zapret-sonar 1.x installation (zapret v1, Flowseal 1.x), run `sonar self-update --version 2.1.0` on 1.4.1, then `sudo sonar migrate`. See [Migration from 1.x](#migration-from-1x-zapret-v1).

## Quick start

Before running it, note that `sudo sonar try --keep` temporarily stops and repeatedly restarts the service. On a server or remote host, this may interrupt active connections.

`install.sh` downloads `zapret2` and Flowseal 2.x strategies from GitHub, verifies the binaries, installs them under `/opt/zapret`, and creates a systemd service. Autostart is not enabled automatically.

```bash
git clone --branch v2.1.0 --depth 1 https://github.com/zero-oxygen/zapret-sonar.git
cd zapret-sonar
sudo ./install.sh
sudo sonar try --keep
sonar check
# optional, after manual verification:
sudo sonar enable
```

`try --keep` keeps the first strategy that passes the HTTP checks without detected regressions. It is not guaranteed to be the objectively best strategy for every site or protocol. `enable` enables autostart for the configured service.

`sonar check` only reads state and runs network probes, so it normally does not need `sudo`. `sudo sonar enable` changes systemd autostart and requires root privileges.

The documented installation path intentionally uses a checkout instead of `curl | bash`, so you can inspect the exact installer before running it as root. You can also use a source archive from the required GitHub tag.

## Migration from 1.x (zapret v1)

An existing zapret-sonar 1.x installation is moved to zapret2 and Flowseal 2.x without a manual reinstall:

1. On zapret-sonar 1.4.1, run `sonar self-update --version 2.1.0`. It updates only the wrapper code to 2.1.0; the engine stays zapret v1.
2. Then run `sudo sonar migrate` (or `sonar self-update` again). It downloads and verifies zapret2 v1.0.9 and Flowseal 2.0.0, saves `/opt/zapret` and the systemd unit under `/var/backups/zapret-sonar/pre-v2-*` (mode 600), preserves user lists and modes, rebuilds the config for the previous strategy, and starts the service if it was running. On failure the installation and unit are restored from the backup.
3. If the service was running and the previous strategy is missing from Flowseal 2.0.0 or its config cannot be built, the migration is cancelled and the previous installation is restored. If the service was stopped, the migrated installation is left without a config; choose a strategy again (`sudo sonar try --keep`).

Before migrating, it is useful to save the current state (`sonar export-diagnostic`, a copy of `config`, `*-user.txt`). The installer does not overwrite an unmanaged plain zapret v1 deployment (not zapret-sonar): preserve and remove it manually, then rerun `./install.sh`.

## If it does not work

```bash
sonar doctor
sonar status
sonar baseline
sonar log
```

`baseline` temporarily stops an active service, measures connectivity without bypass, and restores the previous service state.

Also check:

1. Secure DNS. DoT/DoH is recommended and required when your provider tampers with DNS. `sonar status` detects system-wide DoT via `systemd-resolved`, but not browser DoH.
2. IPv6. The generated config uses `DISABLE_IPV6=1`; working IPv6 may bypass `nfqws2`.
3. Tunnels. A client-side full tunnel may route checks around local `nfqws2`. A server-side WG/AWG interface intentionally forwarded through NFQUEUE is not an error by itself.
4. If no strategy works, use `/opt/zapret/blockcheck2.sh` for deeper parameter testing.

## Requirements

- GNU/Linux with `systemd`;
- bash 4+, curl, tar, sha256sum, flock, iproute2, and standard GNU coreutils/findutils/grep/sed;
- nftables (recommended), or iptables together with `ipset` and `ip6tables`;
- `restorecon` from policycoreutils on systems with SELinux enabled;
- fzf for the optional TUI;
- git for the installation method shown above.

Bash completion: `source contrib/bash-completion.sh` or install the file system-wide as `/etc/bash_completion.d/zapret-sonar`.

Installation, reinstallation, service management, and uninstall are tested on Ubuntu Server 26.04 LTS, Arch Linux, and Fedora 44 (x86_64). The matrix covers nftables, iptables-legacy with ipset, and Fedora with SELinux enforcing.

## Commands

### Strategy selection

| Command | Purpose |
|---|---|
| `sonar list` | List strategies (`*` marks the active one) |
| `sudo sonar use alt12` | Apply a strategy by full name or unique substring |
| `sudo sonar try [--keep]` | Sweep strategies; `--keep` keeps the first passing one |
| `sonar baseline` | Measure targets without bypass and safely restore the service |

### Diagnostics

| Command | Purpose |
|---|---|
| `sonar check [--json\|--json-v2]` | Check HTTP/CDN and HTTP/3/QUIC; JSON v1 preserves the previous HTTP/content scope, while v2 adds categories and individual results |
| `sonar doctor` | Check the service, config, nfqws2, and active strategy; `sudo sonar doctor` also verifies firewall interception |
| `sonar status [--json]` | Show state, modes, and versions; JSON excludes preflight checks |
| `sonar validate [--json]` | Validate every strategy through translation and `nfqws2 --dry-run` without applying it |
| `sonar export-diagnostic [--output file]` | Safe issue JSON without raw config, logs, addresses, or user lists |
| `sonar log [-f] [period]` | Show the systemd journal |
| `sonar --debug <command>` | Enable shell tracing and verbose curl output |

`PASS` means that a specific check succeeded, `FAIL` means it failed, and `NOT CHECKED` means that the probe could not produce a meaningful result. An unchecked target is not counted as passed but does not fail the command by itself; a non-zero exit code is returned when any check reports `FAIL`. `--json` keeps the compatible v1 schema with its `skipped` field, while `--json-v2` returns `not_checked` and individual `http`, `content`, `speed`, and `quic` results. For the speed target, 5xx responses, timeouts, and unresolved redirects produce `NOT CHECKED` after a retry instead of a false `FAIL`.

The QUIC probe uses `curl --http3-only` with proxies disabled so that TCP fallback cannot produce a false success. If Discord does not respond, a control HTTP/3 target is checked: a successful control means `FAIL` for Discord only, while failure of both targets produces `NOT CHECKED`. This indicates different network paths but does not by itself prove filtering. The probe does not test Discord Voice/STUN.

The process exit status matches the command result: `0` means success and a non-zero status means a failed check or operation. JSON commands preserve this contract and are safe to use in monitoring and automation.

### Configuration

| Command | Purpose |
|---|---|
| `sonar site <domain>` | Add a domain; run `sudo sonar restart` afterward |
| `sonar site --list` | List user domains |
| `sonar site --remove <domain>` | Remove a domain; run `sudo sonar restart` afterward |
| `sudo sonar gamefilter off\|tcp\|udp\|both` | Configure game ports and apply immediately |
| `sudo sonar ipset none\|any\|loaded` | Change IP filtering; run `sudo sonar restart` afterward; `any` may break access to ordinary websites |

### Updates and service

| Command | Purpose |
|---|---|
| `sudo sonar update [--force]` | Update Flowseal 2.x strategies, lists, `.bin` payloads, and `lua/` |
| `sudo sonar upgrade [--force]` | Update the zapret2 engine (`nfqws2`, `ip2net`, `mdig`, `lua/`, `common/`, `init.d/`) with SHA-256 verification |
| `sonar self-update [--force] [--version <version>]` | Update zapret-sonar from a release asset with SHA-256 verification and rollback; on an installation with the zapret v1 engine it performs the migration instead |
| `sudo sonar migrate` | Migrate a zapret-sonar 1.x installation (zapret v1 engine) to zapret2 and Flowseal 2.x with backup and rollback |
| `sonar snapshots [--json]` | List the current and rollback Flowseal snapshots |
| `sudo sonar rollback [snapshot]` | Switch to the previous or selected Flowseal snapshot |
| `sudo sonar start\|stop\|restart` | Control the service |
| `sudo sonar enable\|disable` | Control autostart |
| `sudo sonar uninstall` | Remove the service and the entire `/opt/zapret` tree (user data is backed up first) |

## TUI

```bash
sonar-tui
```

The [fzf](https://github.com/junegunn/fzf)-based TUI shows service and update state, lets you inspect strategy parameters before choosing, runs checks, and changes settings. The TUI currently uses Russian labels. If `fzf` is not installed, use the CLI or install `fzf` separately. Update checks do not block the interface: while the check runs the header shows “checking…”, then the result. Live header updates require an fzf version with `bg-transform-header`; older versions update after the menu is redrawn.

The settings section can add, list, and remove user sites, update Flowseal, roll snapshots back, and update both the engine and zapret-sonar itself.

<img src="screenshots/tui-strategy-preview.png" alt="Strategy preview" width="700">

<details>
<summary>More screenshots</summary>

<img src="screenshots/sonar-check.png" alt="sonar check" width="700">

<img src="screenshots/sonar-status.png" alt="sonar status" width="700">

<img src="screenshots/sonar-doctor.png" alt="sonar doctor" width="700">

<img src="screenshots/tui-main-menu.png" alt="Main menu" width="700">

</details>

## Updates and rollback

- A Flowseal tree is assembled in staging and activated as a whole through the `flowseal-current` symlink. The version is committed and old snapshots are removed only after the active strategy has been applied successfully.
- On failure, the previous tree is restored, config and service are verified again, and incomplete recovery is reported explicitly.
- `sonar update` and `sonar upgrade` preserve the original service state: a stopped service stays stopped, and failures roll back the Flowseal tree or the engine tree.
- A failed 1.x → 2.x migration automatically restores the previous installation and systemd unit from `pre-v2-*`.
- If Flowseal is temporarily unavailable, the active tree keeps working. List retained versions with `sonar snapshots` and switch with `sudo sonar rollback [snapshot]`.

There is no separate retained v1 runtime for a manual return from 2.x to 1.x. The migration backup is `/var/backups/zapret-sonar/pre-v2-<time>.tar.gz` (mode 600), with `pre-v2-<time>.tar.gz.unit.tar` or a `pre-v2-<time>.tar.gz.unit.absent` marker next to it.

1. First verify backup integrity and the unit file/marker. Put the actual file name (shown by `ls /var/backups/zapret-sonar/pre-v2-*.tar.gz`) into the `backup` variable and make sure the command reports no error before removing anything:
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
2. Stop the service and remove the 2.x installation: `sudo sonar uninstall` (it backs up user data first), or clean `/opt/zapret` and the systemd unit manually.
3. Install zapret-sonar 1.4.1 from the tag: `git clone --branch v1.4.1 --depth 1 https://github.com/zero-oxygen/zapret-sonar.git zapret-sonar-1.4.1 && cd zapret-sonar-1.4.1 && sudo ./install.sh`.
4. Replace the installed tree with the backup set while keeping the 1.4.1 wrapper; the archive and unit data are verified again before cleaning the tree:
   ```bash
   backup="/var/backups/zapret-sonar/pre-v2-<time>.tar.gz"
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
5. Restore the systemd unit: if `"$backup.unit.tar"` exists, extract it into `/etc/systemd/system` (`sudo tar -xpf "$backup.unit.tar" -C /etc/systemd/system`); if `"$backup.unit.absent"` exists, remove `/etc/systemd/system/zapret.service`. On systems with SELinux run `sudo restorecon -R -x /opt/zapret` and, when the unit exists, `sudo restorecon /etc/systemd/system/zapret.service`.
6. Run `sudo systemctl daemon-reload` and, if the unit was restored, `sudo systemctl start zapret`.

Backup archives are readable by root only.

For a full zapret-sonar reinstall, use a checkout or source archive of the required GitHub tag and run `install.sh`; the `zapret-sonar-v*.tar.gz` runtime asset is for `sonar self-update` and does not contain the installer. The installer preserves the active service config.

## Uninstall

`sudo sonar uninstall` saves `config`, `config.orig`, and user `*-user.txt` files to `/var/backups/zapret-sonar/uninstall-<time>.tar.gz` (mode 600), then removes the service, unit, firewall rules, symlinks, and all of `/opt/zapret`, including snapshots. The backup path is printed before deletion.

## Check limitations

- YouTube throttling on `googlevideo.com` is not measured reliably.
- Discord Voice and other UDP scenarios are not tested. When Discord HTTP/3 fails while the control target works, `check` prints a hint to run `sudo sonar doctor`: the same symptom is produced by a local UDP conntrack problem, not only by provider filtering.
- HTTP/3 is tested only for one Discord HTTP target; this does not cover Discord Voice/STUN or arbitrary QUIC scenarios.
- curl ClientHello differs from browser traffic, including multi-packet TLS.
- `check` can pass without zapret when targets are already reachable; `try` performs a differential comparison against baseline.

<details>
<summary>How it works, security, and project layout</summary>

```text
Flowseal 2.x .bat (+ lua/) -> translate.sh -> NFQWS2_OPT -> nfqws2 --dry-run -> config -> systemctl restart
```

1. `lib/translate.sh` extracts `winws2.exe` arguments, substitutes `%BIN%`, `%LISTS%`, `%LUA%`, `%GameFilter*%` and `%YoutubeWS*%`, strips WinDivert flags (`--wf-*`), and discards Windows batch commands.
2. The result is checked for unresolved `%...%` placeholders and shell metacharacters because the config is sourced as root.
3. `nfqws2 --dry-run` parses arguments and loads Lua scripts and lists before the config changes.
4. The config is written atomically and stores the selected strategy and modes. The selected `FWTYPE` is preserved between applies.
5. The service is restarted only after successful validation; the previous config and service state are restored on failure.
6. `lib/zconfig.sh` writes `init.d/sysv/custom.d/50-sonar-udp-conntrack`: in zapret's POSTNAT mode generated copies are marked `notrack`, and without the hook UDP replies are not matched to the flow and are dropped by the default firewall policy. The hook restores tracking for unfragmented IPv4 UDP copies only; `sonar doctor` reports whether it is applied.

Security:

- Installed files under `/opt` are root-owned; sudoers is not modified.
- The executable shell config is generated only from sanitized strategy data.
- zapret2 binaries (`nfqws2`, `ip2net`, `mdig`) are verified against the upstream release `sha256sum.txt`; `lua/`, `init.d/`, and `common/` are not listed there and are fetched over TLS.
- Flowseal and zapret2 archives are structurally validated before extraction: links, unexpected types, and paths outside the tree are rejected; extraction does not preserve foreign owners or permissions, and zapret2 binaries are then checked against `sha256sum.txt`.
- Self-update uses a dedicated release archive and `SHA256SUMS`, validating structure and syntax before an atomic version switch.
- The release asset is built reproducibly only after the exact tag commit passes the test suite. GitHub Actions tests the tagged commit, builds the archive, and creates a draft release. The release is published manually.
- Flowseal does not publish a checksum file; its archive is fetched over TLS and validated structurally.
- All operations that mutate config, lists, snapshots, binaries, or service state use one root-owned lock.

Project layout:

```text
zapret-sonar                 CLI
zapret-sonar-tui             fzf TUI
install.sh                   installer
lib/translate.sh             .bat -> NFQWS2_OPT parser
lib/zconfig.sh               config generation and ipset modes
lib/health.sh                HTTP/content checks, baseline, and scoring
lib/flowseal.sh              staging, activation, rollback, and pruning
lib/migrate.sh               zapret v1 -> zapret2 migration
tests/                       smoke, safety, and pinned Flowseal tests
tests/vm/                    lifecycle tests in isolated VMs
schemas/                     versioned JSON Schemas for machine-readable output
scripts/build-release.sh     verified release asset builder
.github/workflows/ci.yml     ShellCheck, syntax, and regression tests
contrib/bash-completion.sh   bash completion
```

</details>

## Credits

- [bol-van/zapret2](https://github.com/bol-van/zapret2): DPI bypass engine (Lua strategies)
- [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube): strategies

## License

MIT
