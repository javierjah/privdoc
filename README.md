# privdoc

> Apple scattered your privacy across 14 panels. That's not bad design — that's the design. See everything your Mac is sharing, in one screen.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Shell: bash](https://img.shields.io/badge/shell-bash-1f425f.svg)](https://www.gnu.org/software/bash/)
[![Platform: macOS](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](https://www.apple.com/macos/)
[![Version](https://img.shields.io/badge/version-0.3.0-blue.svg)](CHANGELOG.md)
[![Tested: Catalina-Tahoe](https://img.shields.io/badge/tested-Catalina%E2%80%93Tahoe-success.svg)](#tested-on)

---

Your Mac has a microphone, a camera, screen recording, your contacts, your location, and full disk access. Right now, dozens of processes are using those permissions — apps you installed years ago, apps you've already deleted, apps you've never heard of, and a quiet swarm of corporate agents your employer pushed down at enrollment.

You open System Settings → Privacy & Security. You see a list of categories. You click one. You see a list of apps. You click another. Another list. Dozens of panels. No way to see the whole picture. No way to know which app has the most access. No way to spot the app you uninstalled six months ago that still holds the camera permission. No way to know your employer is running 25 background agents on the laptop you take home at night.

This is not an oversight. It is the design.

Apple fragments your privacy controls across dozens of panels because seeing them all in one place would alarm you. The complexity is not a bug — it is the friction that keeps you from asking what your Mac is really sharing, and with whom. The same logic applies to whoever issued you a "managed device": the agents are spread out, named blandly, documented nowhere you'd think to look. Surveillance loves a UI that scrolls.

`privdoc` is a bash script that ignores the panels and reads the underlying databases directly. TCC, LaunchAgents, system extensions, location services, analytics opt-ins — all of it, in one screen. Your Mac stops being a black box. You stop being a guest on your own machine.

Read-only by default. No telemetry. No account. The script only writes anything when you explicitly tell it to, and only to revoke permissions you yourself once granted.

<p align="center">
  <img src="demo/privdoc.gif" alt="privdoc demo" width="600">
</p>

## Table of Contents

- [Install](#install)
- [Use it](#use-it)
- [What it shows](#what-it-shows)
- [Output modes](#output-modes)
- [Suspicious app detection](#suspicious-app-detection)
- [Interactive mode](#interactive-mode)
- [MDM detection](#mdm-detection)
- [System extensions](#system-extensions)
- [How it works](#how-it-works)
- [JSON output](#json-output)
- [Where this came from](#where-this-came-from)
- [Tested on](#tested-on)
- [Troubleshooting / FAQ](#troubleshooting--faq)
- [Requirements](#requirements)
- [Add to the map](#add-to-the-map)
- [License](#license)

## Install

### Homebrew

```bash
brew tap javierjah/privdoc
brew install privdoc
```

### Quick install

```bash
curl -fsSL https://raw.githubusercontent.com/javierjah/privdoc/main/install.sh | bash
```

### Manual

```bash
git clone https://github.com/javierjah/privdoc.git
cd privdoc
make install
```

## Use it

```bash
privdoc                         # Quick actionable overview
privdoc --verbose               # Full audit with all details
privdoc --interactive           # Review suspicious apps one by one
privdoc --verbose --all         # Full audit including denied perms
privdoc --json > audit.json     # Export as JSON
```

### Flags

| Flag | Description |
|------|-------------|
| `--verbose` | Full audit (TCC list, launch agents, network extensions) |
| `--interactive` | Prompt actions on suspicious apps (TTY only) |
| `--raw` | Unfiltered v0.1 output |
| `--tcc` | App permissions only (implies `--verbose`) |
| `--location` | Location Services settings (implies `--verbose`) |
| `--analytics` | Diagnostics & analytics opt-ins (implies `--verbose`) |
| `--ads` | Apple ad tracking (implies `--verbose`) |
| `--siri` | Siri & dictation data (implies `--verbose`) |
| `--agents` | Launch agents & daemons (implies `--verbose`) |
| `--network` | Network extensions (implies `--verbose`) |
| `--all` | Include DENIED permissions (implies `--verbose`) |
| `--include-apple` | Include Apple internal services (implies `--verbose`) |
| `--report` | Plain text output (no colors, pipeable) |
| `--json` | JSON structured output |
| `--help`, `-h` | Show help |
| `--version`, `-v` | Show version |

## What it shows

By default, `privdoc` shows only what matters — the things you should actually look at. The full data is one flag away, but the front page is built around the question "what would I want to know in ten seconds?":

```
privdoc v0.3.0
──────────────────────────────────────
Host:    QXDR7459VM
macOS:   26.3.1
Date:    2026-04-09 00:22:40
FDA:     yes

╭─ At a glance ───────────────────────────────────────
│
│  🎤  Microphone            8 apps
│  📷  Camera                6 apps
│  🖥   Screen Recording      6 apps
│  🔓  Full Disk Access      2 apps
│  ♿  Accessibility         2 apps
│  📶  Bluetooth             3 apps
│  🖼   Photos                2 apps
│  📁  Downloads Folder     12 apps
│
│  ⚠  8 suspicious apps
│  🏢  25 MDM agents (managed by employer)
│  🌐  5 active system extensions
│
│  Location: needs sudo · Analytics: off · Ads: off · Siri: off
│
│  89 Apple internal entries hidden
│  74 denied entries hidden
│  Run with --verbose for full details
│
╰─────────────────────────────────────────────────────
```

**8 apps with microphone access. 6 recording your screen. 2 with full disk access. 8 suspicious apps. 25 corporate agents. 5 system extensions inspecting traffic.** All in one glance. No clicking through 14 System Settings panels. No "we'll show you a summary" — the actual numbers, the actual names.

The default hides Apple's internal entries (89 of them) and denied permissions (74 more) because they're noise that protects the signal. Use `--verbose` to see everything. The script never decides what you can or can't know — it only decides what to put on the front page.

## Output modes

privdoc has three output modes, each a superset of the previous:

| Mode | Trigger | Content |
|------|---------|---------|
| **Gold** (default) | `privdoc` | Dashboard, suspicious cards, MDM summary, active extensions |
| **Verbose** | `--verbose` | Gold + full TCC list + categorized launch agents + all extensions |
| **Raw** | `--raw` | Unfiltered v0.1 output |

Category flags (`--tcc`, `--agents`, `--network`, etc.) and filter flags (`--all`, `--include-apple`) automatically activate verbose mode. You don't need to pass `--verbose` explicitly.

## Suspicious app detection

privdoc identifies apps that deserve attention and shows them as severity-graded cards with copiable remediation commands. The point isn't to alarm you — it's to make sure the things that *should* alarm you don't get lost in the noise:

```
╭─ Suspicious apps ───────────────────────────────────

  ┌─ HIGH RISK ───────────────────────────────────────
  │  com.suofang.jcbqdy
  │  Permissions:  Bluetooth, Camera, Photos
  │  Last granted: 2025-07-09 13:33:20
  │  Reason:       not found on disk; 3 sensitive permissions
  │
  │  sqlite3 ~/Library/Application\ Support/com.apple.TCC/TCC.db \
  │    "DELETE FROM access WHERE client='com.suofang.jcbqdy'"
  └───────────────────────────────────────────────────

  ┌─ ELEVATED ────────────────────────────────────────
  │  com.microsoft.teams2
  │  Permissions:  Camera, Microphone, Screen Recording
  │  Last granted: 2025-06-24 16:42:52
  │  Reason:       3 sensitive permissions
  │
  │  tccutil reset All com.microsoft.teams2
  └───────────────────────────────────────────────────
```

### Severity levels

| Level | Meaning |
|-------|---------|
| **HIGH RISK** | Not found on disk + multiple sensitive permissions. An app you can't find still has camera/mic access. |
| **ELEVATED** | 3+ sensitive permissions (camera, mic, screen recording, FDA, accessibility). |
| **MODERATE** | Not found on disk, or 2 sensitive permissions. |
| **LOW** | Stale entry with minimal permissions. |

### Remediation commands

Each card includes a copiable command. Copy, paste, run — no clicking through three settings panels to revoke one thing:

- **Installed apps**: `tccutil reset All <bundle_id>` — revokes all permissions (reversible, the app will re-request)
- **Stale entries** (app not on disk): `sqlite3 ... DELETE` — removes the orphaned TCC database entry permanently

## Interactive mode

`privdoc --interactive` pauses on each suspicious app and lets you take action without leaving the terminal:

```
  ┌─ HIGH RISK ───────────────────────────────────────
  │  com.suofang.jcbqdy
  │  Permissions:  Bluetooth, Camera, Photos
  │  Reason:       not found on disk; 3 sensitive permissions
  │
  │  [r] Revoke permissions
  │  [s] Open Privacy & Security settings
  │  [i] Investigate (mdfind + codesign)
  │  [n] Next
  │  [q] Quit interactive, show rest static
  └───────────────────────────────────────────────────
  > _
```

| Key | Action |
|-----|--------|
| `r` | Revoke — `tccutil reset` for installed apps, `sqlite3 DELETE` for stale entries (with confirmation) |
| `s` | Opens the relevant System Settings Privacy panel directly |
| `i` | Searches for the app with Spotlight, shows code signature and team identifier |
| `n` | Skip to next card |
| `q` | Exit interactive, render remaining cards as static |

**Revoke has two tiers of confirmation:**
- Installed apps (reversible): `Revoke all for com.example.app? [y/N]`
- Stale entries (destructive): `Type 'delete' to confirm`

Interactive mode only works on a TTY. When piped, it falls back to static cards silently.

## MDM detection

If your Mac is managed by an employer, privdoc shows you exactly what's running on your behalf — and on theirs:

```
╭─ Managed by employer ───────────────────────────────
│
│  This Mac has corporate management software.
│
│  CrowdStrike Falcon           endpoint security
│  Nudge                        update enforcement
│  Munki                        software deployment (11)
│  Microsoft Intune             MDM enrollment (2)
│  Microsoft Defender           endpoint security (5)
│  Qualys Cloud Agent           vulnerability scanner
│  Cision                       corporate tooling (2)
│  Microsoft DLP                data loss prevention
│  PrinterLogic                 print management
│
│  9 vendors, 25 background processes
│  These run at every boot. Removal requires IT.
│  Use --verbose for individual processes.
│
╰─────────────────────────────────────────────────────
```

privdoc recognizes CrowdStrike, Microsoft Defender/Intune/DLP, Munki, Qualys, Jamf, Mosyle, Kandji, Nudge, and others. Unknown MDM agents are shown with their bundle ID so you can investigate. The script won't help you remove them — that's a fight with your IT department, not your terminal — but it will at least tell you what you're carrying.

A managed device is not a personal device. privdoc helps you remember that.

## System extensions

macOS system extensions can inspect all your network traffic or monitor every process on your machine. privdoc separates network extensions from endpoint security so you know exactly what each one does:

```
╭─ Active system extensions ──────────────────────────
│
│  ⚠  These extensions can inspect network traffic,
│     monitor endpoints, or observe system events.
│     Review if you don't recognize them.
│
│  Network extensions (NE)
│    Cisco AnyConnect         com.cisco.anyconnect.macos.acsockext
│    Microsoft Defender       com.microsoft.wdav.netext
│
│  Endpoint security (ES)
│    Microsoft Defender       com.microsoft.wdav.epsext
│    CrowdStrike Falcon       com.crowdstrike.falcon.Agent
│    NordVPN                  com.nordvpn.macos.Shield
│
│  5 active · 2 inactive (use --verbose)
│
╰─────────────────────────────────────────────────────
```

**Network extensions (NE)** can see and filter your network traffic — VPNs, content filters, DNS proxies. **Endpoint security (ES)** extensions monitor process execution, file access, and system events. Both are powerful capabilities, granted with one consent dialog and renewed silently forever after. If you don't recognize one, investigate.

## How it works

1. Reads both user and system TCC databases (`~/Library/Application Support/com.apple.TCC/TCC.db` and `/Library/Application Support/com.apple.TCC/TCC.db`)
2. Builds a bundle ID cache from `/Applications`, `/System/Applications`, and Spotlight to identify which apps are actually installed
3. Cross-references permissions against installed apps to find stale entries and suspicious access patterns
4. Scans LaunchAgents and LaunchDaemons across user, system agent, and system daemon directories
5. Categorizes agents (MDM, VPN, updater, dev tools, other) and groups MDM agents by vendor
6. Parses `systemextensionsctl list` to identify active network and endpoint security extensions
7. Reads system preferences for Location Services, Analytics, Ads, and Siri settings

No dependencies. No runtime. No background daemon. One bash script you can read end to end before running it. It reads your system — never modifies it (unless you explicitly use interactive mode's revoke action). The script is short enough to audit yourself in a sitting. That's not an accident; that's the only way a privacy tool earns trust.

## JSON output

```bash
privdoc --json | jq '.tcc[] | select(.service == "kTCCServiceCamera")'
privdoc --json | jq '.suspicious'
privdoc --json | jq '.launch_agents[] | select(.category == "mdm")'
privdoc --json | jq '.network_extensions'
```

The JSON export includes all data regardless of output mode — TCC permissions, suspicious apps, launch agents, network extensions, location/analytics/ads/siri settings.

## Where this came from

A corporate MacBook with **8 apps accessing the microphone**, **6 recording the screen**, and **25 background MDM agents**. None of it visible in a single view. To assemble the picture privdoc shows in two seconds, I would have had to click through Camera, Microphone, Screen Recording, Full Disk Access, Accessibility, Bluetooth, Contacts, Photos, Downloads, Automation, Input Monitoring — one panel at a time — and still miss the launch agents and the network extensions entirely.

Meanwhile, apps I'd uninstalled months ago still held camera permissions. An app I had never knowingly installed — `com.suofang.jcbqdy` — had Bluetooth, Camera, and Photos. The employer's security suite had 25 processes booting at startup. Two extensions inspected every packet leaving the machine.

None of this is secret. It's all sitting in databases macOS itself maintains. Apple just doesn't ship a screen that shows it together — because together, it tells a story you weren't supposed to read in one sitting. The fragmentation is the cover-up. The "many panels" is the silence.

privdoc is the screen Apple won't ship.

## Tested on

- **macOS Tahoe 26.3** (Apple Silicon) — primary development
- **macOS Sequoia 15.7**
- **macOS Sonoma 14.x**
- **bash 3.2** (macOS default)
- **bash 5.x** (Homebrew)

Older macOS versions (Catalina, Big Sur, Monterey, Ventura) should work but receive less testing. Issues and PRs welcome.

## Troubleshooting / FAQ

### Why does privdoc mention "needs sudo" for Location?

Location Services settings are stored in `/var/db/locationd/`, which requires elevated permissions to read. Without `sudo`, privdoc shows "needs sudo" instead of the actual setting. Everything else works fine without `sudo`. The script asks for the minimum it needs and tells you when it can't see something — instead of just hiding the gap.

### What is Full Disk Access (FDA)?

FDA lets privdoc read the system-level TCC database at `/Library/Application Support/com.apple.TCC/TCC.db`. Without it, you only see your user-level permissions — which means MDM-pushed and system-level grants stay invisible. To grant FDA: System Settings → Privacy & Security → Full Disk Access → add your terminal app. Yes, it's ironic that a privacy audit tool needs Full Disk Access to do its job. Welcome to macOS.

### Why are some apps flagged as "not found on disk"?

These are stale TCC entries — you uninstalled the app but macOS never cleaned up its permissions. The app is gone but its camera/microphone/screen recording access lives on in the database. privdoc provides a `sqlite3 DELETE` command to remove these orphaned entries. This is safe — you're removing permissions for an app that no longer exists. The interesting question is why macOS leaves them lying around at all.

### What's the difference between `tccutil reset` and `sqlite3 DELETE`?

`tccutil reset All <bundle_id>` is Apple's official tool for revoking permissions. It works for installed apps — the app will re-request permissions next time you use it. For apps that are no longer installed, `tccutil` fails with error `-10814` — Apple's tooling refuses to clean up after itself. In that case, privdoc provides a direct `sqlite3 DELETE` command to remove the stale database entry. Sometimes you have to reach past the official tools to do basic housekeeping on your own machine.

### Is privdoc read-only?

By default, yes. `privdoc` only reads databases and system information. It never modifies anything unless you explicitly use `--interactive` mode and choose to revoke permissions. Even then, it asks for confirmation. The script keeps its hands in its pockets unless you tell it otherwise.

### Does it work on Intel Macs?

Yes. privdoc reads databases and system files, not architecture-specific data. It works on both Apple Silicon and Intel Macs.

### Why not Linux?

The TCC database, LaunchAgents, `systemextensionsctl`, and other data sources are macOS-specific. Linux has different privacy models — and frankly, a different relationship between user and operating system. Tools like `apparmor` and `selinux` cover that ground.

### privdoc shows fewer permissions without FDA. Is that normal?

Yes. The system TCC database contains permissions granted by MDM policies and system-level apps. Without FDA, privdoc only sees your user-level database. Grant FDA to your terminal app for complete results.

## Requirements

- **macOS** Catalina (10.15) through Tahoe (26.x)
- **bash 3.2** or newer (the version shipped with macOS works fine)
- **Full Disk Access** recommended for complete results (optional — works without it, just shows fewer entries)

No other dependencies. Doesn't install anything globally except the script itself. Doesn't phone home. Doesn't have a "pro version." Doesn't have a version at all that asks for your email.

## Add to the map

Found a privacy data source privdoc doesn't cover? Open an issue with:

- The data source (database, plist, system command)
- What privacy information it reveals
- Your macOS version

PRs welcome. New modules follow the existing pattern: add an `audit_*()` function for verbose mode, add gold section rendering if the data is actionable by default. Apple keeps adding new permissions, new extension types, new categories of "trust us" — this script needs to grow with them, and it can't grow if only one person is watching.

If you find a data source that reveals something new about what your Mac is sharing, especially something corporate or institutional, send it back. The point isn't just to audit one machine; it's to make the audit cheap enough that everyone can run it.

## License

MIT. Take it, fork it, rename it, run it on every machine in the office, hand it to a journalist, hand it to a union organizer, hand it to your mother. The script is yours the moment you read it. Your Mac shouldn't be a black box you carry in your bag. If this script makes one more box transparent, that's what it's for.