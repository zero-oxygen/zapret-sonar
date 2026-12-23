# zapret-sonar

[Русский](README.md) | [English](README.en.md)

[![CI](https://github.com/zero-oxygen/zapret-sonar/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zero-oxygen/zapret-sonar/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/zero-oxygen/zapret-sonar?sort=semver)](https://github.com/zero-oxygen/zapret-sonar/releases/latest)
[![License](https://img.shields.io/github/license/zero-oxygen/zapret-sonar)](LICENSE)

<p align="center">
  <img src=".github/social-preview.png" alt="zapret-sonar" width="640">
</p>

A wrapper for [zapret2](https://github.com/bol-van/zapret2) on Linux with `systemd`, built around [Flowseal](https://github.com/Flowseal/zapret-discord-youtube) 2.x strategies. It translates Flowseal `.bat` strategies (profiles + Lua) into `nfqws2` arguments and manages installation, selection, checks, and updates.

> Version 2.0.0 runs on zapret2 and Flowseal 2.x. To migrate an existing zapret-sonar 1.x installation (zapret v1, Flowseal 1.x), run `sonar self-update --version 2.0.0` on 1.4.1, then `sudo sonar migrate`. See [Migration from 1.x](#migration-from-1x-zapret-v1).

## Navigation

- [Quick start](#quick-start)
- [Migration from 1.x](#migration-from-1x-zapret-v1)
- [What it is and is not](#what-it-is-and-is-not)
- [If it does not work](#if-it-does-not-work)
- [Requirements](#requirements)
- [Commands](#commands)
- [TUI](#tui)
- [Updates and recovery](#updates-and-recovery)
- [Check limitations](#check-limitations)

## Quick start

Before running it, note that `sudo sonar try --keep` temporarily stops and repeatedly restarts the service. On a server or remote host, this may interrupt active connections.

`install.sh` downloads `zapret2` and Flowseal 2.x strategies from GitHub, verifies the binaries, installs them under `/opt/zapret`, and creates a systemd service. Autostart is not enabled automatically: choose a working strategy first.

```bash
git clone https://github.com/zero-oxygen/zapret-sonar.git
cd zapret-sonar
sudo ./install.sh
sudo sonar try --keep
sonar check
sudo sonar enable
```

`try --keep` keeps the first strategy that passes the HTTP checks without detected regressions. It is not guaranteed to be the objectively best strategy for every site or protocol. `enable` enables autostart for the configured service.

`sonar check` only reads state and runs network probes, so it normally does not need `sudo`. `sudo sonar enable` changes systemd autostart and requires root privileges.

The documented installation path intentionally uses a checkout instead of `curl | bash`, so you can inspect the exact installer before running it as root. You can also use a source archive from the required GitHub tag.

## Migration from 1.x (zapret v1)

An existing zapret-sonar 1.x installation is moved to zapret2 and Flowseal 2.x without a manual reinstall:

1. On zapret-sonar 1.4.1, run `sonar self-update --version 2.0.0`. It updates only the wrapper code to 2.0.0; the engine stays zapret v1.
2. Then run `sudo sonar migrate` (or `sonar self-update` again). It downloads and verifies zapret2 v1.0.9 and Flowseal 2.0.0, saves `/opt/zapret` and the systemd unit under `/var/backups/zapret-sonar/pre-v2-*`, preserves user lists and modes, rebuilds the config for the previous strategy, and starts the service if it was running. On failure the installation and unit are restored from the backup.
3. If the service was running and the previous strategy is missing from Flowseal 2.0.0 or its config cannot be built, the migration is cancelled and the previous installation is restored. If the service was stopped, the migrated installation is left without a config; choose a strategy again (`sudo sonar try --keep`).

Before migrating, it is useful to save the current state (`sonar export-diagnostic`, a copy of `config`, `*-user.txt`).

## What it is and is not

- A GNU/Linux tool built around `systemd`, `nfqws2`, and nftables.
- Requires Linux with `systemd`; OpenRC, runit, s6, dinit, and other init systems are not supported currently.
- Not a VPN or proxy: traffic is not routed through a third-party server.
- Compatibility is verified with zapret2 v1.0.9 and Flowseal 2.0.0 (all 24 strategies). Strategies from other Flowseal 2.x versions may use unsupported constructs; the translator then fails with the file and element while leaving the active set untouched.
- Flowseal 2.0.0 `Youtube`/`Googlevideo` profiles break TLS for non-browser clients (Python, yt-dlp, media players) when the provider does not block YouTube directly: browsers and curl pass because their ClientHello differs. If such clients fail, pick a strategy without the Youtube profile (for example, `general (ALT5).bat`) and run `sonar check`.
- Not an independent strategy collection: strategies and lists come from Flowseal.
- Results depend on the provider, blocking method, and protocol.
- Do not install it over another zapret deployment: processes and NFQUEUE rules will conflict.
- To explicitly migrate an unmanaged plain zapret v1 deployment (not zapret-sonar), use `sudo env MIGRATE_ZAPRET=1 ./install.sh`; otherwise the installer stops. A managed zapret-sonar 1.x installation is migrated as described in [Migration from 1.x](#migration-from-1x-zapret-v1).
- `sonar check` tests specific HTTP/CDN targets and, when supported by the installed `curl`, probes Discord over HTTP/3 without TCP fallback. Success does not prove that Discord Voice, YouTube video, or zapret itself is working.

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
- `unzip` only for a Flowseal ZIP archive fallback;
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

`PASS` means that a specific check succeeded, `FAIL` means it failed, and `NOT CHECKED` means that the probe could not produce a meaningful result. An unchecked target is not counted as passed but does not fail the command by itself; a non-zero exit code is returned when any check reports `FAIL`. `--json` keeps the compatible v1 schema with its `skipped` field, while `--json-v2` returns `not_checked` and individual `http`, `content`, `speed`, and `quic` results.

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
| `sudo sonar uninstall` | Remove the service and the entire `/opt/zapret` tree |

## TUI

```bash
sonar-tui
```

The [fzf](https://github.com/junegunn/fzf)-based TUI shows service and update state, lets you inspect strategy parameters before choosing, runs checks, and changes settings. If `fzf` is not installed, use the CLI or install `fzf` separately. Update checks do not block the interface: while the check runs the header shows “checking…”, then the result. Live header updates require an fzf version with `bg-transform-header`; older versions update after the menu is redrawn.

The settings section can add, list, and remove user sites, update Flowseal, roll snapshots back, and update both the engine and zapret-sonar itself.

<img src="screenshots/tui-main-menu.png" alt="Main menu" width="700">

<details>
<summary>More screenshots</summary>

<img src="screenshots/tui-strategy-preview.png" alt="Strategy preview" width="700">

<img src="screenshots/sonar-check.png" alt="sonar check" width="700">

<img src="screenshots/sonar-status.png" alt="sonar status" width="700">

<img src="screenshots/sonar-doctor.png" alt="sonar doctor" width="700">

</details>

## How it works

```text
Flowseal 2.x .bat (+ lua/) -> translate.sh -> NFQWS2_OPT -> nfqws2 --dry-run -> config -> systemctl restart
```

1. `lib/translate.sh` extracts `winws2.exe` arguments, substitutes `%BIN%`, `%LISTS%`, `%LUA%`, `%GameFilter*%` and `%YoutubeWS*%`, strips WinDivert flags (`--wf-*`), and discards Windows batch commands.
2. The result is checked for unresolved `%...%` placeholders and shell metacharacters because the config is sourced as root.
3. `nfqws2 --dry-run` parses arguments and loads Lua scripts and lists before the config changes.
4. The config is written atomically and stores the selected strategy and modes.
5. The service is restarted only after successful validation; the previous config and service state are restored on failure.
6. `lib/zconfig.sh` also writes `init.d/sysv/custom.d/50-sonar-udp-conntrack`. In zapret's POSTNAT mode generated copies are marked `notrack`; for TCP this is harmless because desync runs after the handshake, but for UDP the conntrack entry would never be confirmed, so replies are not matched to the flow and are dropped by the default firewall policy. The hook restores tracking for unfragmented IPv4 UDP copies only, leaving TCP, IPv6 and fragments untouched. `sonar doctor` reports whether it is applied.

## Updates and recovery

- A Flowseal tree is assembled in staging and activated as a whole through the `flowseal-current` symlink.
- The version is committed and old snapshots are removed only after the active strategy has been applied successfully.
- On failure, the previous tree is restored, config and service are verified again, and incomplete recovery is reported explicitly.
- Reinstallation rebuilds a legacy config with the new paths before deleting old directories.
- The installer and engine updater create backups and restore the previous state on failure; a service that was stopped before an engine update remains stopped.
- The background update check stores its user cache in `${XDG_CACHE_HOME:-~/.cache}/zapret-sonar`; mutating operations use a root-owned lock under `/run/zapret-sonar`.

If Flowseal is temporarily unavailable, the active tree keeps working. List retained versions with `sonar snapshots` and switch with `sudo sonar rollback [snapshot]`. For a full zapret-sonar reinstall, use a checkout or source archive of the required GitHub tag and run `install.sh`; the `zapret-sonar-v*.tar.gz` runtime asset is for `sonar self-update` and does not contain the installer. The installer preserves the active service config.

## Security

- Installed files under `/opt` are root-owned; sudoers is not modified.
- The executable shell config is generated only from sanitized strategy data.
- zapret2 binaries (`nfqws2`, `ip2net`, `mdig`) are verified against the upstream release `sha256sum.txt`; `lua/`, `init.d/`, and `common/` are not listed there and are fetched over TLS.
- Self-update uses a dedicated release archive and `SHA256SUMS`, validating structure and syntax before an atomic version switch.
- The release asset is built reproducibly only after the exact tag commit passes the test suite. GitHub Actions tests the tagged commit, builds the archive, and creates a draft release. The release is published manually.
- Flowseal does not publish a checksum file; its archive is fetched over TLS and validated structurally.
- All operations that mutate config, lists, snapshots, binaries, or service state use one root-owned lock.

## Check limitations

- YouTube throttling on `googlevideo.com` is not measured reliably.
- Discord Voice and other UDP scenarios are not tested. When Discord HTTP/3 fails while the control target works, `check` prints a hint to run `sudo sonar doctor`: the same symptom is produced by a local UDP conntrack problem, not only by provider filtering.
- HTTP/3 is tested only for one Discord HTTP target; this does not cover Discord Voice/STUN or arbitrary QUIC scenarios.
- curl ClientHello differs from browser traffic, including multi-packet TLS.
- `check` can pass without zapret when targets are already reachable; `try` performs a differential comparison against baseline.

## Uninstall

`sudo sonar uninstall` removes the service, unit, firewall rules, symlinks, and all of `/opt/zapret`, including `config`, `config.orig`, snapshots, and user `*-user.txt` files. Back up anything you need first.

## Project layout

```text
zapret-sonar                 CLI
zapret-sonar-tui             fzf TUI
install.sh                   installer
lib/translate.sh             .bat -> NFQWS2_OPT parser
lib/zconfig.sh               config generation and ipset modes
lib/health.sh                HTTP/content checks, baseline, and scoring
lib/flowseal.sh              staging, activation, rollback, and pruning
tests/                       smoke, safety, and pinned Flowseal tests
tests/vm/                    lifecycle tests in isolated VMs
schemas/                     versioned JSON Schemas for machine-readable output
scripts/build-release.sh     verified release asset builder
.github/workflows/ci.yml     ShellCheck, syntax, and regression tests
contrib/bash-completion.sh   bash completion
```

## Credits

- [bol-van/zapret2](https://github.com/bol-van/zapret2): DPI bypass engine (Lua strategies)
- [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube): strategies

## License

MIT
