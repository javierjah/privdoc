# privdoc v0.3 UI Redesign — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the default output with a focused "gold" view showing only actionable information (dashboard, suspicious cards, MDM summary, active network extensions), moving full detail behind `--verbose`.

**Architecture:** Single-file bash script (`privdoc`). Current `run_text()` becomes `run_verbose()`. New `run_gold()` renders 5 sections using box-drawing primitives. `--interactive` adds opt-in r/s/i/n/q actions on suspicious cards. Mode selection in `main()`.

**Tech Stack:** Bash 3.2, sqlite3, plutil, defaults, codesign, mdfind, systemextensionsctl, scutil, open — all macOS builtins.

**Spec:** `docs/superpowers/specs/2026-04-08-v03-ui-redesign.md`

---

## File Map

Single file modified: `privdoc` (~1349 lines currently)

| Section | What changes |
|---------|-------------|
| Globals (line ~18-40) | Add `VERBOSE=false`, `INTERACTIVE=false`, `_ACTIVE_EXT_COUNT=0`, `_MDM_VENDOR_DATA=""` |
| Print helpers (line ~63-85) | Add box/card rendering functions |
| Launch agents (line ~830) | Add `_mdm_vendor()` lookup function |
| Network extensions (line ~984) | Add `_count_active_extensions()`, `_parse_active_exts()` |
| New gold modules (~after line 1130) | `gold_dashboard()`, `gold_suspicious()`, `gold_suspicious_interactive()`, `gold_mdm()`, `gold_network()`, `run_gold()` |
| parse_args (line ~1222) | Add `--verbose`, `--interactive`, implicit verbose logic |
| run_text → run_verbose (line ~1254) | Rename |
| main (line ~1321) | Route to `run_gold()` or `run_verbose()` based on flags |
| usage (line ~1187) | Update help text |

---

### Task 1: Box rendering primitives and globals

**Files:**
- Modify: `privdoc:9` (version)
- Modify: `privdoc:18-40` (globals)
- Modify: `privdoc:63-85` (add after print helpers)

- [ ] **Step 1: Bump version and add new globals**

In `privdoc`, change:
```
VERSION="0.2.2"
```
to:
```
VERSION="0.3.0"
```

After `DEBUG_CACHE_BID=""` (line ~36), add:
```bash
VERBOSE=false
INTERACTIVE=false
```

- [ ] **Step 2: Add box rendering functions**

Insert after the `dim()` function (after line ~85), before the JSON helpers section:

```bash
# ── Box rendering (open boxes, no right border) ───────────

BOX_W=50

box_top() {
    local title="$1"
    local line
    line=$(printf '%*s' "$BOX_W" '' | tr ' ' '─')
    printf '\n%b╭─ %s %s%b\n' "$B" "$title" "${line:${#title}}" "$Z"
}

box_line() {
    printf '%b│%b  %s\n' "$B" "$Z" "$1"
}

box_empty() {
    printf '%b│%b\n' "$B" "$Z"
}

box_bottom() {
    local line
    line=$(printf '%*s' "$((BOX_W + 3))" '' | tr ' ' '─')
    printf '%b╰%s%b\n' "$B" "$line" "$Z"
}

card_top() {
    local title="$1" color="${2:-$B}"
    local line
    line=$(printf '%*s' "$((BOX_W - 2))" '' | tr ' ' '─')
    printf '\n  %b┌─ %s %s%b\n' "$color" "$title" "${line:${#title}}" "$Z"
}

card_line() {
    printf '  %b│%b  %s\n' "$B" "$Z" "$1"
}

card_bottom() {
    local line
    line=$(printf '%*s' "$((BOX_W + 1))" '' | tr ' ' '─')
    printf '  %b└%s%b\n' "$B" "$line" "$Z"
}
```

- [ ] **Step 3: Verify box rendering**

Run:
```bash
bash -c 'source privdoc; setup_colors; box_top "Test Box"; box_empty; box_line "Hello world"; box_line "🎤  Microphone   8 apps"; box_empty; box_bottom' 2>/dev/null
```
Expected: Unicode box with ╭╰│ borders, no right border, content indented.

- [ ] **Step 4: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add box rendering primitives and new globals"
```

---

### Task 2: Flags, mode routing, rename run_text

**Files:**
- Modify: `privdoc:1187` (usage)
- Modify: `privdoc:1222` (parse_args)
- Modify: `privdoc:1254` (rename run_text → run_verbose)
- Modify: `privdoc:1321` (main)

- [ ] **Step 1: Update usage text**

Replace the current `usage()` function body with:

```bash
usage() {
    cat <<'EOF'
privdoc — macOS privacy audit tool

Usage: privdoc [OPTIONS]

By default, shows only actionable findings (suspicious apps,
MDM software, active network extensions). Use --verbose for
full detail.

Output modes:
    --verbose       Full audit (TCC list, launch agents, etc.)
    --interactive   Prompt actions on suspicious apps (TTY only)
    --raw           Unfiltered v0.1 output

Categories (imply --verbose):
    --tcc           App permissions (camera, mic, FDA, etc.)
    --location      Location Services settings
    --analytics     Diagnostics & analytics opt-ins
    --ads           Apple ad tracking
    --siri          Siri & dictation data
    --agents        Launch agents & daemons
    --network       Network extensions (VPN, content filters)

Filters (imply --verbose):
    --all           Include DENIED permissions
    --include-apple Include Apple internal services

Other:
    --report        Plain text output (no colors, pipeable)
    --json          JSON structured output
    --debug-cache   Show bundle ID cache diagnostics
    --help, -h      Show this help
    --version, -v   Show version

Examples:
    privdoc                     Quick actionable overview
    privdoc --verbose           Full audit with all details
    privdoc --interactive       Review suspicious apps one by one
    privdoc --verbose --all     Full audit including denied perms
    privdoc --json > audit.json Export as JSON
EOF
}
```

- [ ] **Step 2: Update parse_args**

Add `--verbose` and `--interactive` cases. Add implicit verbose logic after the loop:

```bash
parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --tcc)           RUN_TCC=true;       RUN_ALL=false ;;
            --location)      RUN_LOCATION=true;  RUN_ALL=false ;;
            --analytics)     RUN_ANALYTICS=true; RUN_ALL=false ;;
            --ads)           RUN_ADS=true;       RUN_ALL=false ;;
            --siri)          RUN_SIRI=true;      RUN_ALL=false ;;
            --agents)        RUN_AGENTS=true;    RUN_ALL=false ;;
            --network)       RUN_NETWORK=true;   RUN_ALL=false ;;
            --all)           SHOW_DENIED=true ;;
            --include-apple) SHOW_APPLE=true ;;
            --verbose)       VERBOSE=true ;;
            --interactive)   INTERACTIVE=true ;;
            --raw)           RAW_MODE=true; SHOW_DENIED=true; SHOW_APPLE=true ;;
            --debug-cache)   DEBUG_CACHE=true
                             if [ -n "${2:-}" ] && [ "${2#--}" = "$2" ]; then
                                 DEBUG_CACHE_BID="$2"; shift
                             fi ;;
            --report)        OUTPUT_MODE="report" ;;
            --json)          OUTPUT_MODE="json" ;;
            --help|-h)       usage; exit 0 ;;
            --version|-v)    printf 'privdoc %s\n' "$VERSION"; exit 0 ;;
            "")  ;;
            *)
                printf 'privdoc: unknown option: %s\n\n' "$1" >&2
                usage >&2
                exit 1
                ;;
        esac
        shift
    done

    # Flags that filter/expand verbose content imply --verbose
    if ! $RUN_ALL || $SHOW_DENIED || $SHOW_APPLE; then
        VERBOSE=true
    fi
}
```

- [ ] **Step 3: Rename run_text to run_verbose**

Find `run_text()` and rename to `run_verbose()`. No other changes to the function body.

- [ ] **Step 4: Add run_gold stub and update main**

Add after `run_verbose()`:

```bash
run_gold() {
    print_banner
    check_fda || true
    # Gold sections will be added in subsequent tasks
    printf '\n  (gold mode — sections coming next)\n\n'
}
```

Replace the mode selection in `main()`:

```bash
    if [ "$OUTPUT_MODE" = "json" ]; then
        run_json
    elif $RAW_MODE; then
        run_verbose
    elif $VERBOSE; then
        run_verbose
    else
        run_gold
    fi
```

- [ ] **Step 5: Verify mode routing**

Run:
```bash
bash privdoc 2>&1 | head -10
```
Expected: header + "(gold mode — sections coming next)"

Run:
```bash
bash privdoc --verbose 2>&1 | head -15
```
Expected: v0.2.2 full output (summary, suspicious, TCC)

Run:
```bash
bash privdoc --all 2>&1 | head -15
```
Expected: same as --verbose (implicit verbose)

Run:
```bash
bash privdoc --json 2>&1 | python3 -c "import sys,json; json.load(sys.stdin); print('JSON valid')"
```
Expected: "JSON valid"

- [ ] **Step 6: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add --verbose/--interactive flags, rename run_text to run_verbose, stub run_gold"
```

---

### Task 3: Preload agents and network extension data

**Files:**
- Modify: `privdoc` — `_collect_agents` section (~line 870)
- Modify: `privdoc` — network extensions section (~line 984)
- Modify: `privdoc:1321` (main — data loading)

Gold mode needs MDM agent count and active extension count before rendering. Currently `_AGENTS_RAW` is built lazily inside `audit_launch_agents`. Move the collection to data loading phase.

- [ ] **Step 1: Add global data stores**

After the existing `_SUSPICIOUS=""` global (line ~39), add:

```bash
_ACTIVE_EXT_DATA=""
_ACTIVE_EXT_COUNT=0
_INACTIVE_EXT_COUNT=0
```

- [ ] **Step 2: Add load_agents function**

Add after `_collect_agents()`:

```bash
load_agents() {
    _AGENTS_RAW=""
    _collect_agents "$HOME/Library/LaunchAgents" "user"
    _collect_agents "/Library/LaunchAgents" "global"
    _collect_agents "/Library/LaunchDaemons" "daemon"
}
```

- [ ] **Step 3: Add load_network_extensions function**

Add after `_parse_sysext_text()` (in the network extensions module):

```bash
load_network_extensions() {
    _ACTIVE_EXT_DATA=""
    _ACTIVE_EXT_COUNT=0
    _INACTIVE_EXT_COUNT=0

    local ext_output
    ext_output=$(systemextensionsctl list 2>/dev/null) || return

    local section=""
    while IFS= read -r line; do
        case "$line" in
            *network_extension*)    section="network"; continue ;;
            *endpoint_security*)    section="endpoint"; continue ;;
            ---*)                   section=""; continue ;;
            enabled*active*teamID*) continue ;;
        esac
        [ -z "$section" ] && continue

        local bundle state
        bundle=$(printf '%s' "$line" | grep -oE '[a-zA-Z0-9]+(\.[a-zA-Z0-9_-]+){2,}' | head -1)
        state=$(printf '%s' "$line" | sed -n 's/.*\[\(.*\)\].*/\1/p')
        [ -z "$bundle" ] && continue

        case "$state" in
            *enabled*)
                _ACTIVE_EXT_DATA="${_ACTIVE_EXT_DATA}${section}|${bundle}|$(_translate_sysext_state "$state")
"
                _ACTIVE_EXT_COUNT=$((_ACTIVE_EXT_COUNT + 1)) ;;
            *)
                _INACTIVE_EXT_COUNT=$((_INACTIVE_EXT_COUNT + 1)) ;;
        esac
    done <<< "$ext_output"
}
```

- [ ] **Step 4: Update main() data loading**

In `main()`, after `detect_suspicious`, add:

```bash
    if ! $RAW_MODE; then
        build_bundle_cache
        detect_suspicious
        load_agents
        load_network_extensions
    fi
```

Replace the existing 3-line block with these 5 lines.

- [ ] **Step 5: Update audit_launch_agents to use preloaded data**

In `audit_launch_agents()`, remove the 3 `_collect_agents` calls from the text path (they're now in `load_agents`). The text path already uses `_AGENTS_RAW`. Change:

```bash
    _AGENTS_RAW=""
    _collect_agents "$HOME/Library/LaunchAgents" "user"
    _collect_agents "/Library/LaunchAgents" "global"
    _collect_agents "/Library/LaunchDaemons" "daemon"
```

to just:

```bash
    # _AGENTS_RAW already populated by load_agents() in main
```

- [ ] **Step 6: Verify data preloading**

Run:
```bash
bash privdoc --verbose 2>&1 | grep -c 'homebrew\|com.crowdstrike\|com.microsoft'
```
Expected: same count as before (agents still display correctly).

Run:
```bash
bash privdoc --verbose 2>&1 | grep -E 'installed.*ACTIVE'
```
Expected: same network extensions as before.

- [ ] **Step 7: Commit**

```bash
git add privdoc
git commit -m "refactor: preload agents and network extension data in main for gold mode"
```

---

### Task 4: At-a-glance dashboard (gold_dashboard)

**Files:**
- Modify: `privdoc` — add new function after existing `_minor_item` (~line 1165)

- [ ] **Step 1: Add emoji mapping function**

```bash
_svc_emoji() {
    case "$1" in
        kTCCServiceMicrophone)                   printf '🎤' ;;
        kTCCServiceCamera)                       printf '📷' ;;
        kTCCServiceScreenCapture)                printf '🖥 ' ;;
        kTCCServiceSystemPolicyAllFiles)         printf '🔓' ;;
        kTCCServiceAccessibility)                printf '♿' ;;
        kTCCServiceBluetoothAlways)              printf '📶' ;;
        kTCCServiceAddressBook)                  printf '📇' ;;
        kTCCServicePhotos)                       printf '🖼 ' ;;
        kTCCServiceSystemPolicyDownloadsFolder)  printf '📁' ;;
        kTCCServiceListenEvent)                  printf '⌨️ ' ;;
        *)                                       printf '📋' ;;
    esac
}

_is_high_impact_svc() {
    case "$1" in
        kTCCServiceSystemPolicyAllFiles|kTCCServiceAccessibility) return 0 ;;
        *) return 1 ;;
    esac
}
```

- [ ] **Step 2: Add gold_dashboard function**

```bash
gold_dashboard() {
    [ -z "$_TCC_DATA" ] && return

    box_top "At a glance"
    box_empty

    # TCC category counts
    local svc_list="kTCCServiceMicrophone kTCCServiceCamera kTCCServiceScreenCapture kTCCServiceSystemPolicyAllFiles kTCCServiceAccessibility kTCCServiceListenEvent kTCCServiceBluetoothAlways kTCCServiceAddressBook kTCCServicePhotos kTCCServiceSystemPolicyDownloadsFolder"

    local svc count sname emoji
    for svc in $svc_list; do
        count=$(printf '%s\n' "$_TCC_DATA" | awk -F'|' -v s="$svc" '
            $1 == s && $4 >= 2 && $2 !~ /^com\.apple\./ { n++ } END { print n+0 }
        ')
        [ "$count" -eq 0 ] && continue
        sname=$(tcc_service "$svc")
        emoji=$(_svc_emoji "$svc")
        if _is_high_impact_svc "$svc"; then
            if [ "$OUTPUT_MODE" = "report" ]; then
                box_line "$(printf '%s  %-20s %2d apps  [!]' "$emoji" "$sname" "$count")"
            else
                box_line "$(printf '%s  %-20s %b%2d apps%b' "$emoji" "$sname" "$R" "$count" "$Z")"
            fi
        else
            box_line "$(printf '%s  %-20s %2d apps' "$emoji" "$sname" "$count")"
        fi
    done

    box_empty

    # Suspicious count
    if [ -n "$_SUSPICIOUS" ]; then
        local susp_count
        susp_count=$(printf '%s' "$_SUSPICIOUS" | grep -c '|' 2>/dev/null) || susp_count=0
        box_line "$(printf '%b⚠  %d suspicious app(s)%b' "$R" "$susp_count" "$Z")"
    fi

    # MDM count
    local mdm_count
    mdm_count=$(printf '%s' "$_AGENTS_RAW" | grep -c '^mdm|' 2>/dev/null) || mdm_count=0
    if [ "$mdm_count" -gt 0 ]; then
        box_line "$(printf '🏢  %d MDM agents (managed by employer)' "$mdm_count")"
    fi

    # Active network extensions count
    if [ "$_ACTIVE_EXT_COUNT" -gt 0 ]; then
        box_line "$(printf '🌐  %d active extension(s) inspecting traffic' "$_ACTIVE_EXT_COUNT")"
    fi

    box_empty

    # Oneliner
    local loc ana ads siri
    loc=$(_location_enabled)
    ana=$(read_bool "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory" "AutoSubmit")
    [ "$ana" = "unset" ] && \
        ana=$(read_bool "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory" "ThirdPartyDataSubmit")
    ads=$(read_bool "com.apple.AdLib" "allowApplePersonalizedAdvertising")
    siri=$(read_bool "com.apple.assistant.support" "Assistant Enabled")

    local parts=""
    parts="${parts}$(_minor_item "Location" "$loc" "on" "off" "$Y")"
    parts="${parts} · $(_minor_item "Analytics" "$ana" "sharing" "off" "$R")"
    parts="${parts} · $(_minor_item "Ads" "$ads" "tracking" "off" "$R")"
    parts="${parts} · $(_minor_item "Siri" "$siri" "on" "off" "$Y")"
    box_line "$parts"

    box_empty

    # Hidden counts
    if ! $SHOW_APPLE; then
        local apple_count
        apple_count=$(printf '%s\n' "$_TCC_DATA" | awk -F'|' '
            $4 >= 2 && ($1 ~ /Liverpool|Ubiquity|FileProviderDomain|FileProviderPresence|SystemPolicyAppBundles|SystemPolicyAppData/ || $2 ~ /^com\.apple\./) { n++ }
            END { print n+0 }
        ')
        [ "$apple_count" -gt 0 ] && box_line "$(printf '%b%d Apple internal entries hidden%b' "$D" "$apple_count" "$Z")"
    fi

    if ! $SHOW_DENIED; then
        local denied_count
        denied_count=$(printf '%s\n' "$_TCC_DATA" | awk -F'|' '$4 < 2 { n++ } END { print n+0 }')
        [ "$denied_count" -gt 0 ] && box_line "$(printf '%b%d denied entries hidden%b' "$D" "$denied_count" "$Z")"
    fi

    box_line "$(printf '%bRun with --verbose for full details%b' "$D" "$Z")"

    box_empty
    box_bottom
}
```

- [ ] **Step 3: Update _minor_item to return string instead of printing**

The current `_minor_item` uses `printf` which prints to stdout. For the dashboard, we need it to return a string that `box_line` can wrap. Change `_minor_item`:

```bash
_minor_item() {
    local label="$1" val="$2" on_text="$3" off_text="$4" on_color="${5:-$Y}"
    case "$val" in
        true)       printf '%s: %b%s%b' "$label" "$on_color" "$on_text" "$Z" ;;
        false)      printf '%s: %b%s%b' "$label" "$G" "$off_text" "$Z" ;;
        needs_sudo) printf '%s: %bneeds sudo%b' "$label" "$D" "$Z" ;;
        unset)      printf '%s: %bnot configured%b' "$label" "$D" "$Z" ;;
        *)          printf '%s: %b%s%b' "$label" "$D" "$val" "$Z" ;;
    esac
}
```

This is already correct — `printf` without `\n` outputs to stdout which can be captured with `$()`. The current `_minor_oneliner` uses it inline. No change needed.

- [ ] **Step 4: Wire gold_dashboard into run_gold**

Update `run_gold()`:

```bash
run_gold() {
    print_banner
    check_fda || true
    gold_dashboard
    printf '\n'
}
```

- [ ] **Step 5: Verify dashboard**

Run:
```bash
bash privdoc 2>&1 | head -35
```
Expected: header + box with emoji lines, counts, oneliner, hidden counts.

- [ ] **Step 6: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add at-a-glance dashboard with emoji categories"
```

---

### Task 5: Suspicious cards (static mode)

**Files:**
- Modify: `privdoc` — add `gold_suspicious()` after `gold_dashboard()`

- [ ] **Step 1: Add gold_suspicious function**

```bash
gold_suspicious() {
    [ -z "$_SUSPICIOUS" ] && return

    box_top "Suspicious apps"

    while IFS='|' read -r score client perms last_mod reasons; do
        [ -z "$client" ] && continue

        # Card title with severity color
        local sev_label sev_color
        case "$score" in
            4) sev_label="HIGH RISK"; sev_color="$R" ;;
            3) sev_label="ELEVATED";  sev_color="$Y" ;;
            2) sev_label="MODERATE";  sev_color="$Y" ;;
            *) sev_label="LOW";       sev_color="$D" ;;
        esac

        card_top "$sev_label" "$sev_color"
        card_line "$client"
        [ "$perms" != "none" ] && card_line "Permissions:  $perms"
        card_line "Last granted: $last_mod"
        card_line "Reason:       $reasons"
        card_line ""

        # Show copiable command
        if printf '%s' "$reasons" | grep -qF 'not found on disk'; then
            card_line "$(printf '%bsqlite3 ~/Library/Application\\ Support/com.apple.TCC/TCC.db \\%b' "$D" "$Z")"
            card_line "$(printf '%b  "DELETE FROM access WHERE client='"'"'%s'"'"'"%b' "$D" "$client" "$Z")"
        else
            card_line "$(printf '%btccutil reset All %s%b' "$D" "$client" "$Z")"
        fi

        card_bottom
    done <<< "$_SUSPICIOUS"

    box_bottom
}
```

- [ ] **Step 2: Wire into run_gold**

```bash
run_gold() {
    print_banner
    check_fda || true
    gold_dashboard
    gold_suspicious
    printf '\n'
}
```

- [ ] **Step 3: Verify suspicious cards**

Run:
```bash
bash privdoc 2>&1 | grep -A12 'HIGH RISK'
```
Expected: card with ┌─ HIGH RISK ─...┐, com.suofang.jcbqdy, permissions, sqlite3 command, └─...┘

- [ ] **Step 4: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add suspicious app cards with severity and copiable commands"
```

---

### Task 6: MDM vendor summary

**Files:**
- Modify: `privdoc` — add `_mdm_vendor()` and `gold_mdm()` after `gold_suspicious()`

- [ ] **Step 1: Add vendor lookup function**

```bash
_mdm_vendor() {
    local label="$1"
    case "$label" in
        com.crowdstrike.*)          printf 'CrowdStrike Falcon|endpoint security' ;;
        com.microsoft.wdav*|com.microsoft.fresno*)
                                    printf 'Microsoft Defender|endpoint security' ;;
        com.microsoft.dlp*)         printf 'Microsoft DLP|data loss prevention' ;;
        com.microsoft.intune*)      printf 'Microsoft Intune|MDM enrollment' ;;
        com.googlecode.munki*)      printf 'Munki|software deployment' ;;
        com.qualys*)                printf 'Qualys Cloud Agent|vulnerability scanner' ;;
        com.cision*)                printf 'Cision|corporate tooling' ;;
        com.printerlogic*)          printf 'PrinterLogic|print management' ;;
        com.github.macadmins.Nudge*|com.github.macadmins.nudge*)
                                    printf 'Nudge|update enforcement' ;;
        com.jamf*)                  printf 'Jamf|MDM' ;;
        com.mosyle*)                printf 'Mosyle|MDM' ;;
        com.kandji*)                printf 'Kandji|MDM' ;;
        com.addigy*)                printf 'Addigy|MDM' ;;
        com.filewave*)              printf 'FileWave|MDM' ;;
        *)                          printf '|' ;;
    esac
}
```

- [ ] **Step 2: Add gold_mdm function**

```bash
gold_mdm() {
    local mdm_entries
    mdm_entries=$(printf '%s' "$_AGENTS_RAW" | grep '^mdm|' 2>/dev/null) || return
    [ -z "$mdm_entries" ] && return

    box_top "Managed by employer"
    box_empty
    box_line "This Mac has corporate management software."
    box_empty

    # Group by vendor, count components
    local vendors="" vendor_counts="" total=0
    while IFS='|' read -r _cat label _prog _ral _scope; do
        [ -z "$label" ] && continue
        total=$((total + 1))
        local vendor_info
        vendor_info=$(_mdm_vendor "$label")
        local vname="${vendor_info%%|*}"
        local vdesc="${vendor_info#*|}"

        # Unknown vendor
        if [ -z "$vname" ]; then
            vname="$label"
            vdesc="unknown"
        fi

        # Track unique vendors and their counts
        if printf '%s' "$vendors" | grep -qF "@@${vname}@@"; then
            # Increment count — find and replace in vendor_counts
            local old_count
            old_count=$(printf '%s' "$vendor_counts" | grep -F "@@${vname}@@" | head -1)
            old_count="${old_count#*@@${vname}@@}"
            old_count="${old_count%%@@*}"
            local new_count=$((old_count + 1))
            vendor_counts=$(printf '%s' "$vendor_counts" | sed "s/@@${vname}@@${old_count}@@/@@${vname}@@${new_count}@@/")
        else
            vendors="${vendors}@@${vname}@@"
            vendor_counts="${vendor_counts}@@${vname}@@1@@${vdesc}@@
"
        fi
    done <<< "$mdm_entries"

    # Render vendor lines
    local unique_vendors=0
    while IFS= read -r vc_line; do
        [ -z "$vc_line" ] && continue
        local vn vc vd
        vn="${vc_line#@@}"
        vn="${vn%%@@*}"
        vc=$(printf '%s' "$vc_line" | sed -n 's/.*@@[0-9]*@@\([0-9]*\)@@.*/\1/p')
        # Extract count between second and third @@
        vc="${vc_line#*@@*@@}"
        vc="${vc%%@@*}"
        vd="${vc_line##*@@}"
        # Simpler: parse fields
        local rest="${vc_line#@@*@@}"
        vc="${rest%%@@*}"
        rest="${rest#*@@}"
        vd="${rest%%@@*}"

        local suffix=""
        [ "$vc" -gt 1 ] 2>/dev/null && suffix=" ($vc components)"
        box_line "$(printf '%-28s %b%s%b%s' "$vn" "$D" "$vd" "$Z" "$suffix")"
        unique_vendors=$((unique_vendors + 1))
    done <<< "$vendor_counts"

    box_empty
    box_line "$(printf '%b%d vendor(s), %d background processes%b' "$D" "$unique_vendors" "$total" "$Z")"
    box_line "$(printf '%bThese run at every boot. Removal requires IT.%b' "$D" "$Z")"
    box_line "$(printf '%bUse --verbose for individual processes.%b' "$D" "$Z")"
    box_empty
    box_bottom
}
```

**Note:** The vendor grouping logic above uses `@@` delimiters which is fragile. A simpler approach that avoids this:

- [ ] **Step 2b: Replace with simpler vendor grouping using temp sorting**

Replace the gold_mdm function with this cleaner version:

```bash
gold_mdm() {
    local mdm_entries
    mdm_entries=$(printf '%s' "$_AGENTS_RAW" | grep '^mdm|' 2>/dev/null) || return
    [ -z "$mdm_entries" ] && return

    box_top "Managed by employer"
    box_empty
    box_line "This Mac has corporate management software."
    box_empty

    # Build vendor|description lines, then sort and count
    local vendor_lines="" total=0
    while IFS='|' read -r _cat label _prog _ral _scope; do
        [ -z "$label" ] && continue
        total=$((total + 1))
        local vendor_info
        vendor_info=$(_mdm_vendor "$label")
        local vname="${vendor_info%%|*}"
        local vdesc="${vendor_info#*|}"
        [ -z "$vname" ] && vname="Other ($label)" && vdesc="unknown"
        vendor_lines="${vendor_lines}${vname}|${vdesc}
"
    done <<< "$mdm_entries"

    # Unique vendors with counts
    local unique_vendors=0
    local seen=""
    while IFS='|' read -r vname vdesc; do
        [ -z "$vname" ] && continue
        # Skip if already seen
        case "$seen" in *"|${vname}|"*) continue ;; esac
        seen="${seen}|${vname}|"
        unique_vendors=$((unique_vendors + 1))

        local vc
        vc=$(printf '%s' "$vendor_lines" | grep -cF "${vname}|") || vc=1
        local suffix=""
        [ "$vc" -gt 1 ] && suffix=" ($vc)"
        box_line "$(printf '%-28s %b%s%b%s' "$vname" "$D" "$vdesc" "$Z" "$suffix")"
    done <<< "$vendor_lines"

    box_empty
    box_line "$(printf '%b%d vendor(s), %d background processes%b' "$D" "$unique_vendors" "$total" "$Z")"
    box_line "$(printf '%bThese run at every boot. Removal requires IT.%b' "$D" "$Z")"
    box_line "$(printf '%bUse --verbose for individual processes.%b' "$D" "$Z")"
    box_empty
    box_bottom
}
```

- [ ] **Step 3: Wire into run_gold**

```bash
run_gold() {
    print_banner
    check_fda || true
    gold_dashboard
    gold_suspicious
    gold_mdm
    printf '\n'
}
```

- [ ] **Step 4: Verify MDM summary**

Run:
```bash
bash privdoc 2>&1 | grep -A20 'Managed by employer'
```
Expected: box with vendor names, descriptions, component counts, totals.

- [ ] **Step 5: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add MDM vendor summary with grouped display"
```

---

### Task 7: Active network extensions (gold_network)

**Files:**
- Modify: `privdoc` — add `gold_network()` after `gold_mdm()`

- [ ] **Step 1: Add gold_network function**

```bash
gold_network() {
    [ "$_ACTIVE_EXT_COUNT" -eq 0 ] && return

    box_top "Active network extensions"
    box_empty
    box_line "These extensions can inspect network traffic or monitor endpoints."
    box_empty

    while IFS='|' read -r sec bundle translated; do
        [ -z "$bundle" ] && continue
        local desc="inspects network traffic"
        [ "$sec" = "endpoint" ] && desc="endpoint security"

        # Try to get a friendly name from the vendor
        local friendly=""
        case "$bundle" in
            com.microsoft.wdav.netext*)    friendly="Microsoft Defender" ;;
            com.microsoft.wdav.epsext*)    friendly="Microsoft Defender" ;;
            com.cisco.anyconnect*)         friendly="Cisco AnyConnect" ;;
            com.crowdstrike.falcon*)       friendly="CrowdStrike Falcon" ;;
            com.nordvpn*)                  friendly="NordVPN" ;;
            ch.protonvpn*)                 friendly="ProtonVPN" ;;
            *)                             friendly="" ;;
        esac

        if [ -n "$friendly" ]; then
            box_line "$(printf '%b⚠%b  %-24s %b%s%b' "$Y" "$Z" "$friendly" "$D" "$bundle" "$Z")"
        else
            box_line "$(printf '%b⚠%b  %s' "$Y" "$Z" "$bundle")"
        fi
        box_line "$(printf '   %b%s%b' "$D" "$desc" "$Z")"
        box_empty
    done <<< "$_ACTIVE_EXT_DATA"

    local summary="${_ACTIVE_EXT_COUNT} active"
    [ "$_INACTIVE_EXT_COUNT" -gt 0 ] && summary="${summary} · ${_INACTIVE_EXT_COUNT} inactive (use --verbose)"
    box_line "$(printf '%b%s%b' "$D" "$summary" "$Z")"
    box_empty
    box_bottom
}
```

- [ ] **Step 2: Wire into run_gold**

```bash
run_gold() {
    print_banner
    check_fda || true
    gold_dashboard
    gold_suspicious
    gold_mdm
    gold_network
    printf '\n'
}
```

- [ ] **Step 3: Verify network extensions**

Run:
```bash
bash privdoc 2>&1 | grep -A15 'Active network'
```
Expected: box with active extensions only, friendly names, description, count summary.

- [ ] **Step 4: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add active network extensions gold section"
```

---

### Task 8: Interactive mode for suspicious cards

**Files:**
- Modify: `privdoc` — add `gold_suspicious_interactive()` and action handlers after `gold_suspicious()`

- [ ] **Step 1: Add Settings URL helper**

```bash
_privacy_settings_url() {
    local perms="$1"
    local base="x-apple.systempreferences:com.apple.preference.security?"
    # If single permission type, open specific panel
    case "$perms" in
        Camera)           printf '%sPrivacy_Camera' "$base" ;;
        Microphone)       printf '%sPrivacy_Microphone' "$base" ;;
        "Screen Recording") printf '%sPrivacy_ScreenCapture' "$base" ;;
        "Full Disk Access") printf '%sPrivacy_AllFiles' "$base" ;;
        Accessibility)    printf '%sPrivacy_Accessibility' "$base" ;;
        *)                printf '%sPrivacy' "$base" ;;
    esac
}
```

- [ ] **Step 2: Add investigate action**

```bash
_investigate_app() {
    local client="$1"
    printf '\n    Searching for %s...\n' "$client"

    local found
    found=$(mdfind "kMDItemCFBundleIdentifier == '$client'" 2>/dev/null | head -1)
    if [ -n "$found" ]; then
        printf '    %bFound:%b %s\n' "$G" "$Z" "$found"
        local sig
        if sig=$(codesign -dv "$found" 2>&1); then
            local authority team
            authority=$(printf '%s' "$sig" | grep 'Authority=' | head -1)
            team=$(printf '%s' "$sig" | grep 'TeamIdentifier=')
            [ -n "$authority" ] && printf '    %s\n' "$authority"
            [ -n "$team" ]      && printf '    %s\n' "$team"
        else
            printf '    %bCode signature: not signed or invalid%b\n' "$Y" "$Z"
        fi
    else
        printf '    %bNot found on disk (Spotlight, /Applications)%b\n' "$R" "$Z"
    fi
    printf '\n'
}
```

- [ ] **Step 3: Add revoke action**

```bash
_revoke_app() {
    local client="$1" reasons="$2"
    local is_stale=false
    printf '%s' "$reasons" | grep -qF 'not found on disk' && is_stale=true

    if $is_stale; then
        printf '\n    %b⚠  This will permanently delete the TCC entry for %s.%b\n' "$Y" "$client" "$Z"
        printf '       The app is not on disk, so you cannot undo this from Settings.\n'
        printf '    Type %bdelete%b to confirm > ' "$R" "$Z"
        local confirm
        read confirm
        if [ "$confirm" = "delete" ]; then
            local db="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
            if sqlite3 "$db" "DELETE FROM access WHERE client='$client';" 2>/dev/null; then
                printf '    %bDeleted.%b\n' "$G" "$Z"
            else
                printf '    %bFailed. Try with sudo or check FDA.%b\n' "$R" "$Z"
            fi
        else
            printf '    Cancelled.\n'
        fi
    else
        printf '\n    Revoke all permissions for %b%s%b? [y/N] > ' "$B" "$client" "$Z"
        local confirm
        read -n 1 confirm
        printf '\n'
        case "$confirm" in
            y|Y)
                if tccutil reset All "$client" 2>/dev/null; then
                    printf '    %bRevoked.%b\n' "$G" "$Z"
                else
                    printf '    %bFailed. The app may need to re-request permissions.%b\n' "$Y" "$Z"
                fi ;;
            *)
                printf '    Cancelled.\n' ;;
        esac
    fi
    printf '\n'
}
```

- [ ] **Step 4: Add gold_suspicious_interactive function**

```bash
gold_suspicious_interactive() {
    [ -z "$_SUSPICIOUS" ] && return
    # Only run interactive if stdin is a TTY
    if [ ! -t 0 ]; then
        gold_suspicious
        return
    fi

    box_top "Suspicious apps"

    local quit_interactive=false
    while IFS='|' read -r score client perms last_mod reasons; do
        [ -z "$client" ] && continue

        if $quit_interactive; then
            # Render remaining as static cards
            local sev_label sev_color
            case "$score" in
                4) sev_label="HIGH RISK"; sev_color="$R" ;;
                3) sev_label="ELEVATED";  sev_color="$Y" ;;
                2) sev_label="MODERATE";  sev_color="$Y" ;;
                *) sev_label="LOW";       sev_color="$D" ;;
            esac
            card_top "$sev_label" "$sev_color"
            card_line "$client"
            [ "$perms" != "none" ] && card_line "Permissions:  $perms"
            card_line "Last granted: $last_mod"
            card_line "Reason:       $reasons"
            card_line ""
            if printf '%s' "$reasons" | grep -qF 'not found on disk'; then
                card_line "$(printf '%bsqlite3 ~/Library/Application\\ Support/com.apple.TCC/TCC.db \\%b' "$D" "$Z")"
                card_line "$(printf '%b  "DELETE FROM access WHERE client='"'"'%s'"'"'"%b' "$D" "$client" "$Z")"
            else
                card_line "$(printf '%btccutil reset All %s%b' "$D" "$client" "$Z")"
            fi
            card_bottom
            continue
        fi

        # Interactive card
        local sev_label sev_color
        case "$score" in
            4) sev_label="HIGH RISK"; sev_color="$R" ;;
            3) sev_label="ELEVATED";  sev_color="$Y" ;;
            2) sev_label="MODERATE";  sev_color="$Y" ;;
            *) sev_label="LOW";       sev_color="$D" ;;
        esac

        card_top "$sev_label" "$sev_color"
        card_line "$client"
        [ "$perms" != "none" ] && card_line "Permissions:  $perms"
        card_line "Last granted: $last_mod"
        card_line "Reason:       $reasons"
        card_line ""
        card_line "[r] Revoke permissions"
        card_line "[s] Open Privacy & Security settings"
        card_line "[i] Investigate (mdfind + codesign)"
        card_line "[n] Next"
        card_line "[q] Quit interactive, show rest static"
        card_bottom

        # Read action
        local action=""
        while true; do
            printf '  > '
            read -n 1 action
            printf '\n'
            case "$action" in
                r) _revoke_app "$client" "$reasons"; break ;;
                s)
                    # Determine which settings panel to open
                    local single_perm="$perms"
                    case "$perms" in *,*) single_perm="" ;; esac
                    local url
                    url=$(_privacy_settings_url "$single_perm")
                    open "$url" 2>/dev/null
                    printf '    Opened Privacy & Security settings.\n\n'
                    break ;;
                i) _investigate_app "$client"; break ;;
                n) break ;;
                q) quit_interactive=true; break ;;
                *) printf '    Use r/s/i/n/q\n' ;;
            esac
        done
    done <<< "$_SUSPICIOUS"

    box_bottom
}
```

- [ ] **Step 5: Wire interactive into run_gold**

Update `run_gold()`:

```bash
run_gold() {
    print_banner
    check_fda || true
    gold_dashboard
    if $INTERACTIVE; then
        gold_suspicious_interactive
    else
        gold_suspicious
    fi
    gold_mdm
    gold_network
    printf '\n'
}
```

- [ ] **Step 6: Verify static mode unchanged**

Run:
```bash
bash privdoc 2>&1 | grep -c '┌─'
```
Expected: number of suspicious cards (no interactive prompts).

- [ ] **Step 7: Verify interactive mode**

Run manually in terminal (cannot be automated):
```bash
bash privdoc --interactive
```
Expected: first suspicious card shows [r] [s] [i] [n] [q] options, waits for input. Press `n` to advance, `q` to switch to static.

- [ ] **Step 8: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): add interactive mode with r/s/i/n/q actions on suspicious cards"
```

---

### Task 9: Final wiring and verification

**Files:**
- Modify: `privdoc` — finalize `run_verbose`, verify all modes

- [ ] **Step 1: Ensure run_verbose still works with gold prepended in verbose mode**

`run_verbose()` should also show the gold sections when called from verbose mode. Update:

```bash
run_verbose() {
    print_banner
    check_fda || true

    if $RAW_MODE; then
        if $RUN_ALL || $RUN_TCC;       then audit_tcc; fi
        if $RUN_ALL || $RUN_LOCATION;  then audit_location; fi
        if $RUN_ALL || $RUN_ANALYTICS; then audit_analytics; fi
        if $RUN_ALL || $RUN_ADS;       then audit_ads; fi
        if $RUN_ALL || $RUN_SIRI;      then audit_siri; fi
        if $RUN_ALL || $RUN_AGENTS;    then audit_launch_agents; fi
        if $RUN_ALL || $RUN_NETWORK;   then audit_network_extensions; fi
    else
        # Gold sections first
        gold_dashboard
        [ -n "$_SUSPICIOUS" ] && gold_suspicious

        # Then full detail
        if $RUN_ALL || $RUN_TCC; then
            audit_tcc
        fi
        if $RUN_ALL; then
            _minor_oneliner
        else
            $RUN_LOCATION  && audit_location
            $RUN_ANALYTICS && audit_analytics
            $RUN_ADS       && audit_ads
            $RUN_SIRI      && audit_siri
        fi
        if $RUN_ALL || $RUN_AGENTS;  then audit_launch_agents; fi
        if $RUN_ALL || $RUN_NETWORK; then audit_network_extensions; fi
    fi

    printf '\n'
}
```

Note: in verbose mode, `audit_summary` is replaced by `gold_dashboard`, and `audit_suspicious` is replaced by `gold_suspicious`. The full TCC list, agents, and network extensions are still shown after.

- [ ] **Step 2: Remove duplicate summary/suspicious from verbose**

The old `audit_summary` and text-mode `audit_suspicious` are no longer called in the non-raw path. They are still used by JSON mode (`_summary_json`, `_suspicious_json`). Keep the functions but they are no longer called from `run_verbose`.

- [ ] **Step 3: Full verification matrix**

Run each mode and verify:

```bash
# Gold mode (default)
bash privdoc 2>&1 | head -5   # header
bash privdoc 2>&1 | grep '╭─' # should show: At a glance, Suspicious, Managed by employer, Active network
bash privdoc 2>&1 | grep -c 'TCC PERMISSIONS'  # should be 0 (not in gold)
bash privdoc 2>&1 | grep -c 'LAUNCH AGENTS'    # should be 0 (not in gold)

# Verbose mode
bash privdoc --verbose 2>&1 | grep -c 'TCC PERMISSIONS'  # should be 1
bash privdoc --verbose 2>&1 | grep -c 'LAUNCH AGENTS'    # should be 1
bash privdoc --verbose 2>&1 | grep '╭─'  # should show gold sections too

# Implicit verbose
bash privdoc --all 2>&1 | grep -c 'TCC PERMISSIONS'  # should be 1

# Raw mode
bash privdoc --raw 2>&1 | grep -c '╭─'  # should be 0 (no boxes in raw)

# JSON mode
bash privdoc --json 2>&1 | python3 -c "import sys,json; d=json.load(sys.stdin); print('JSON valid, keys:', len(d))"

# Report mode (no color)
bash privdoc --report 2>&1 | grep -c $'\033'  # should be 0 (no ANSI)
```

- [ ] **Step 4: Commit**

```bash
git add privdoc
git commit -m "feat(v0.3): wire gold sections into verbose mode, complete mode routing"
```

---

## Summary of commits

1. `feat(v0.3): add box rendering primitives and new globals`
2. `feat(v0.3): add --verbose/--interactive flags, rename run_text to run_verbose, stub run_gold`
3. `refactor: preload agents and network extension data in main for gold mode`
4. `feat(v0.3): add at-a-glance dashboard with emoji categories`
5. `feat(v0.3): add suspicious app cards with severity and copiable commands`
6. `feat(v0.3): add MDM vendor summary with grouped display`
7. `feat(v0.3): add active network extensions gold section`
8. `feat(v0.3): add interactive mode with r/s/i/n/q actions on suspicious cards`
9. `feat(v0.3): wire gold sections into verbose mode, complete mode routing`
