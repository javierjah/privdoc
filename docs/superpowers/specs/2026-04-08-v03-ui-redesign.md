# privdoc v0.3 — UI Redesign Spec

## Philosophy

The default shows only actionable information. Detail lives behind flags.

## Modes

Three output modes, each a superset of the previous:

| Mode | Trigger | Content |
|------|---------|---------|
| Gold (default) | `./privdoc` | Header, at-a-glance, suspicious cards, MDM summary, active network extensions |
| Verbose | `--verbose` | Gold + full TCC list + categorized launch agents + full network extensions + oneliner |
| Raw | `--raw` | v0.1 unfiltered output (unchanged) |

### Flag interactions

- `--interactive`: opt-in. Suspicious cards pause for input (r/s/i/n/q). Only on TTY; ignored silently otherwise.
- `--all`, `--include-apple`, `--tcc`, `--agents`, `--network`, `--location`, `--analytics`, `--ads`, `--siri`: implicitly activate `--verbose`. Documented in `--help`.
- `--json`: unchanged, exports full flat data.
- `--report`: no-color text mode. Unicode box chars preserved, ANSI stripped.

### Implementation

- Current `run_text()` renamed to `run_verbose()`.
- New `run_gold()` for the default.
- `main()` selects mode: if any filter/category flag is passed, force verbose. Otherwise, gold unless `--verbose` or `--raw`.

## Box Rendering

Fixed-width open boxes (no right border) for content with emoji. Closed boxes only for pure ASCII content.

Width: 62 columns for the opening line. Content is indented but not right-padded to a border.

```
╭─ Title ──────────────────────────────────────── (open box)
│  content with 🎤 emoji
│  more content
╰──────────────────────────────────────────────── 

┌─ Subtitle ─────────────────────────────────────  (nested card)
│  card content
└────────────────────────────────────────────────
```

### Functions

```
BOX_W=50  (content after ╭─ Title ─)

box_top "Title"     → ╭─ Title ──────────────...
box_line "text"     → │  text
box_empty           → │
box_bottom          → ╰──────────────────────...
card_top "Title"    → ┌─ Title ──────────────...  (nested)
card_line "text"    →   │  text
card_bottom         →   └────────────────────...
```

No `_visual_len` needed for right-border alignment since there is no right border.

### Color vs --report

Emoji rendered in both modes. `--report` strips ANSI codes only. For high-impact indicators: red ANSI in color mode, `[!]` text fallback in `--report` mode.

## Section 1: Header (unchanged)

```
privdoc v0.3.0
──────────────────────────────────────
Host:    QXDR7459VM
macOS:   26.3.1
Date:    2026-04-08 16:15:32
FDA:     yes
```

## Section 2: At-a-glance Dashboard

Open box with emoji-prefixed lines.

```
╭─ At a glance ──────────────────────────────────
│
│  🎤  Microphone         8 apps
│  📷  Camera             7 apps
│  🖥   Screen Recording   6 apps
│  🔓  Full Disk Access   2 apps         ← RED
│  ♿  Accessibility      2 apps         ← RED
│  📁  Downloads         13 apps
│
│  ⚠  8 suspicious apps
│  🏢  19 MDM agents (managed by employer)
│  🌐  2 active extensions inspecting traffic
│
│  Location: needs sudo · Analytics: off · Ads: off · Siri: off
│
│  89 Apple internal entries hidden
│  72 denied entries hidden
│  Run with --verbose for full details
│
╰─────────────────────────────────────────────────
```

### Conditional display rules

- TCC category lines: only if count ≥ 1
- FDA and Accessibility lines: red ANSI color (or `[!]` in --report)
- Suspicious line: only if ≥ 1
- MDM line: only if any agents categorized as `mdm`
- Network ext line: only if ≥ 1 active extension
- Hidden lines: only if count > 0 and respective flags not active
- "Run with --verbose" line: always in gold mode

### Emoji mapping (hardcoded)

| Service ID | Emoji |
|-----------|-------|
| kTCCServiceMicrophone | 🎤 |
| kTCCServiceCamera | 📷 |
| kTCCServiceScreenCapture | 🖥  |
| kTCCServiceSystemPolicyAllFiles | 🔓 |
| kTCCServiceAccessibility | ♿ |
| kTCCServiceBluetoothAlways | 📶 |
| kTCCServiceAddressBook | 📇 |
| kTCCServicePhotos | 🖼  |
| kTCCServiceSystemPolicyDownloadsFolder | 📁 |
| kTCCServiceListenEvent | ⌨️  |
| (fallback) | 📋 |

### Data source

Reuses the same awk queries from current `audit_summary`. Counts from `_TCC_DATA`. MDM count from `_AGENTS_RAW` (filtered to `mdm` category). Active extensions count from `systemextensionsctl` output parsed for `activated enabled`.

## Section 3: Suspicious Apps

### Static mode (default)

Each suspicious app is a nested card inside an open box.

```
╭─ Suspicious apps ──────────────────────────────

  ┌─ HIGH RISK ──────────────────────────────────
  │  com.suofang.jcbqdy
  │  Permissions:  Bluetooth, Camera, Photos
  │  Last granted: 2025-07-09
  │  Reason:       not found on disk; 3 sensitive perms
  │
  │  sqlite3 ~/Library/Application\ Support/com.apple.TCC/TCC.db \
  │    "DELETE FROM access WHERE client='com.suofang.jcbqdy'"
  └──────────────────────────────────────────────

  ┌─ ELEVATED ───────────────────────────────────
  │  com.microsoft.teams2
  │  Permissions:  Camera, Microphone, Screen Recording
  │  Last granted: 2025-06-24
  │  Reason:       3 sensitive permissions
  │
  │  tccutil reset All com.microsoft.teams2
  └──────────────────────────────────────────────

╰─────────────────────────────────────────────────
```

Severity label colors: HIGH RISK = red, ELEVATED = yellow, MODERATE = yellow, LOW = dim.

Command: `tccutil reset All` for installed apps, `sqlite3 DELETE` for stale entries (already implemented in v0.2.2).

If 0 suspicious: section not rendered.

### Interactive mode (`--interactive`)

Same cards but with action prompt after each:

```
  ┌─ HIGH RISK ──────────────────────────────────
  │  com.suofang.jcbqdy
  │  ...
  │
  │  [r] Revoke permissions
  │  [s] Open Privacy & Security settings
  │  [i] Investigate (mdfind + codesign)
  │  [n] Next
  │  [q] Quit interactive, show rest static
  └──────────────────────────────────────────────
  > _
```

#### Actions

| Key | Action | Detail |
|-----|--------|--------|
| `r` | Revoke | Confirmation prompt differs by type (see below) |
| `s` | Settings | Opens System Settings Privacy panel. If single permission type, opens specific panel |
| `i` | Investigate | Runs `mdfind` for bundle ID. If found, runs `codesign -dv` showing Authority + TeamIdentifier |
| `n` | Next | Next card |
| `q` | Quit | Exits interactive, renders remaining suspicious as static |

#### Revoke confirmation (2 tiers)

For `tccutil` (reversible — app is installed):
```
Revoke all for com.microsoft.teams2? [y/N] >
```

For `sqlite3 DELETE` (destructive — app not on disk):
```
⚠  This will permanently delete the TCC entry for com.suofang.jcbqdy.
   The app is not on disk, so you cannot undo this from Settings.
Type 'delete' to confirm >
```

#### Settings URL mapping

| Permission | URL suffix |
|-----------|-----------|
| Camera | Privacy_Camera |
| Microphone | Privacy_Microphone |
| Screen Recording | Privacy_ScreenCapture |
| Full Disk Access | Privacy_AllFiles |
| Accessibility | Privacy_Accessibility |
| (multiple/other) | Privacy (general) |

Base URL: `x-apple.systempreferences:com.apple.preference.security?`

#### Input handling

- `read -n 1` for single-key actions (r/s/i/n/q)
- `read` (full line) for "type delete" confirmation
- Only available when `[ -t 0 ]` (stdin is TTY)

## Section 4: Managed by Employer (MDM)

Open box with vendor-grouped summary.

```
╭─ Managed by employer ──────────────────────────
│
│  This Mac has corporate management software.
│
│  CrowdStrike Falcon         endpoint security
│  Microsoft Defender         endpoint security
│  Microsoft Intune           MDM enrollment
│  Munki (10 components)      software deployment
│  Qualys Cloud Agent         vulnerability scanner
│  ...
│
│  9 vendors, 25 background processes
│  These run at every boot. Removal requires IT.
│  Use --verbose for individual processes.
│
╰─────────────────────────────────────────────────
```

### Vendor lookup table

```
com.crowdstrike.*           → CrowdStrike Falcon     (endpoint security)
com.microsoft.wdav*         → Microsoft Defender     (endpoint security)
com.microsoft.fresno*       → Microsoft Defender     (endpoint security)
com.microsoft.dlp*          → Microsoft DLP          (data loss prevention)
com.microsoft.intune*       → Microsoft Intune       (MDM enrollment)
com.googlecode.munki*       → Munki                  (software deployment)
com.qualys*                 → Qualys Cloud Agent     (vulnerability scanner)
com.cision*                 → Cision                 (corporate tooling)
com.printerlogic*           → PrinterLogic           (print management)
com.github.macadmins.Nudge  → Nudge                  (update enforcement)
com.jamf*                   → Jamf                   (MDM)
com.mosyle*                 → Mosyle                 (MDM)
com.kandji*                 → Kandji                 (MDM)
```

Unrecognized MDM agents: grouped as "Other" with bundle ID shown.

### Data source

From `_AGENTS_RAW` filtered to category `mdm`. Group by vendor prefix, count components per vendor.

### Conditional display

If 0 MDM agents: section not rendered.

## Section 5: Active Network Extensions

Open box. Only active (enabled) extensions. Inactive hidden in default.

```
╭─ Active network extensions ────────────────────
│
│  These extensions can inspect network traffic or monitor endpoints.
│
│  Microsoft Defender         com.microsoft.wdav.netext
│    inspects network traffic
│
│  Cisco AnyConnect           com.cisco.anyconnect.macos.acsockext
│    inspects network traffic
│
│  2 active · 2 inactive (use --verbose)
│
╰─────────────────────────────────────────────────
```

### Data source

From `systemextensionsctl list` output. Already parsed in v0.2.2 `_parse_sysext_text`. Filter to `activated enabled` state for gold mode.

### Conditional display

If 0 active extensions: section not rendered. The at-a-glance line already covers the count.

## Verbose mode (`--verbose`)

Renders all 5 gold sections PLUS:
- Full TCC permissions list (current `audit_tcc`)
- Full categorized launch agents (current `audit_launch_agents`)
- Full network extensions including inactive (current `audit_network_extensions`)

The current v0.2.2 `run_text()` function becomes `run_verbose()`. Gold sections are prepended.

## JSON mode

Unchanged from v0.2.2. All data exported flat.

## New flags summary

| Flag | Behavior |
|------|----------|
| `--verbose` | Gold + full detail |
| `--interactive` | Suspicious cards pause for input. TTY only. |
| `--no-interactive` | Removed (not needed — default is static) |

## Compatibility

- Bash 3.2 strict (macOS default)
- No new external dependencies
- sqlite3, defaults, plutil, codesign, mdfind, systemextensionsctl, scutil, open — all macOS builtins
