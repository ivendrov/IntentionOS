# Conversational IntentionOS — Design Spec

**Date:** 2026-03-30
**Status:** Draft

---

## 1. Problem

The current IntentionOS uses barriers (timers, phrase-typing, app blocking) to enforce focus. This creates an adversarial relationship with the computer — the system fights the user's impulses rather than engaging with them. The user ends up resenting the friction or autopiloting through it.

The deeper problem isn't distraction — it's dissociation. The user sits down knowing what they want to do, and 20 minutes later they're scrolling something they don't enjoy. What was lost wasn't focus — it was contact with themselves and their motivation.

## 2. Core Idea

Replace the entire barrier-based system with a **persistent Claude conversation** that appears at transition points and has full awareness of the user's computer usage. Claude is the only intervention — no programmatic blocking, no timers, no rule engine. All intelligence lives in Claude's prompt and memory.

The system is compassionate and non-judgmental. Its job is to help the user untangle their motivations through patient attention, drawing on therapeutic frameworks (Core Transformation, IFS, CBT, picoeconomics) as appropriate. It never guilt-trips, never says "you should be working."

## 3. Architecture

### 3.1 Components

```
┌─────────────────────────────────────────────┐
│  IntentionOS Swift App (thin shell)         │
│                                             │
│  ┌───────────────┐  ┌───────────────────┐   │
│  │ Full-screen   │  │ App Usage Tracker │   │
│  │ Terminal       │  │ (Accessibility    │   │
│  │ Window (PTY)  │  │  API + events     │   │
│  │               │  │  file)            │   │
│  └───────┬───────┘  └────────┬──────────┘   │
│          │                   │              │
│          │  ┌────────────────┘              │
│          │  │ inject events                 │
│          ▼  ▼                               │
│  ┌─────────────────────────────────────┐    │
│  │ claude CLI process                  │    │
│  │ (CLAUDE.md + memory + events)       │    │
│  └─────────────────────────────────────┘    │
│          │                                  │
│          │ output parsed for signals        │
│          ▼                                  │
│  ┌─────────────────────────────────────┐    │
│  │ Overlay controller                  │    │
│  │ • dissolve overlay (/arrive)        │    │
│  │ • show blue border                  │    │
│  │ • re-show overlay (/engage)         │    │
│  └─────────────────────────────────────┘    │
│                                             │
│  ┌─────────────────────────────────────┐    │
│  │ Local HTTP server (:9999)           │    │
│  │ • receives URL reports from         │    │
│  │   Chrome extension                  │    │
│  └─────────────────────────────────────┘    │
└─────────────────────────────────────────────┘

Chrome Extension (dumb sensor)
├── Reports URL + title on tab change / navigation
├── POSTs to localhost:9999
└── No logic, no blocking, no UI

Data files:
~/.intention-os/
├── events.log          # raw app/URL switch events
├── summary.md          # daily curated summary (maintained by Swift app)
├── watch.txt           # Tier 1 trigger list (maintained by Claude)
├── CLAUDE.md           # system prompt / persona
└── memory/             # Claude Code's memory files
```

### 3.2 Principle

The Swift app knows nothing about intentions, therapy, or productivity. It is a window manager and event tracker. All intelligence lives in Claude's prompt and memory.

## 4. Lifecycle & State Machine

```
                    ┌──────────────┐
        app launch  │              │
       wake/unlock  │   OVERLAY    │  Full-screen terminal
      ─────────────▶│   (claude)   │  with claude running
                    │              │
                    └──────┬───────┘
                           │
                  Claude outputs /arrive
                           │
                    ┌──────▼───────┐
                    │              │
                    │   DESKTOP    │  Overlay dissolved
                    │  (+ border)  │  1px dark blue border
                    │              │  Claude still running
                    └──────┬───────┘
                           │
              Claude outputs /engage
              OR wake/unlock
                           │
                    ┌──────▼───────┐
                    │              │
                    │   OVERLAY    │  Same session resumes
                    │   (claude)   │
                    │              │
                    └──────────────┘

        Special case: Claude unavailable
                    ┌──────────────┐
                    │  BREAK-GLASS │  "Claude is unavailable."
                    │   fallback   │  Type "I'm here" to proceed.
                    └──────────────┘
```

### 4.1 State Details

- **OVERLAY:** Full-screen black terminal on all monitors. User types directly to Claude. Cannot be dismissed except by Claude outputting `/arrive` or break-glass.
- **DESKTOP:** Normal computer use. Thin 1px dark blue border indicates Claude is watching. Claude session alive in background receiving events.
- **BREAK-GLASS:** Only if Claude process crashes or can't connect (no internet, API down). Simple centered text: "Claude is unavailable. Type 'I'm here' to continue." Overlay dissolves, no border, no tracking.

### 4.2 Transitions

- **Wake/unlock** always shows overlay. If Claude session is alive, it resumes (receives a `[WAKE]` event). If dead, new session starts.
- **Claude session persists** across overlay/desktop transitions. Terminal is hidden, not killed.
- **Sleep/close lid** does not kill the Claude session.
- **`/arrive`** — Claude outputs this when it thinks the user has arrived. Overlay dissolves, border appears.
- **`/engage`** — Claude outputs this when it wants to re-engage the user (e.g., after detecting prolonged distraction). Overlay fades back in.

## 5. Event Tracking & Injection

### 5.1 What Gets Tracked

The Swift app writes all events to `~/.intention-os/events.log`:

```
2026-03-30T10:15:02 APP_FOCUS com.google.Chrome "Chrome"
2026-03-30T10:15:03 URL_CHANGE twitter.com/home "Twitter"
2026-03-30T10:17:45 APP_FOCUS com.microsoft.VSCode "VS Code"
2026-03-30T10:22:01 IDLE_START
2026-03-30T10:23:18 IDLE_END
2026-03-30T10:30:00 WAKE
```

App focus events come from the Accessibility API (NSWorkspace notifications). URL events come from the Chrome extension via the local HTTP server.

### 5.2 Two-Tier Injection

Events are injected into the Claude terminal as system-style lines.

**Tier 1 — Immediate.** Injected within 1 second when:
- Wake/unlock
- URL matches an entry in `~/.intention-os/watch.txt`
- First app switch after a long focused stretch (>20 min in one app)

Example:
```
[system: user just opened twitter.com/home]
```

**Tier 2 — Ambient digest.** Injected every 60 seconds:
```
[60s: VSCode(45s) Chrome/twitter.com(12s) idle(3s) | switches: 2]
```

### 5.3 Watch List

`~/.intention-os/watch.txt` is a plain text file of URLs and app bundle IDs that trigger Tier 1 injection. Claude maintains this file — adds and removes items based on conversations and observed patterns.

```
twitter.com
reddit.com
substack.com
news.ycombinator.com
```

Claude can update this at any time using standard file operations.

### 5.4 Summary File

`~/.intention-os/summary.md` is maintained by the Swift app, updated periodically:

```markdown
# Today (2026-03-30)
- Sessions: 3
- Top apps: VSCode (2h10m), Chrome (1h45m), Obsidian (40m)
- Stated intentions: "Write API docs", "Journal"
- Longest focused stretch: 48 minutes in VSCode

# This week
- Arrived 5/7 days
- Most common intention: writing-related (4x)
- Twitter/Substack average: 35 min/day
```

Claude reads this on session start for context. Claude can also read the raw `events.log` for more detail when needed.

## 6. Claude's Persona

Defined in `~/.intention-os/CLAUDE.md`. This file IS the product — it evolves over time as user and Claude discover what works.

### 6.1 Tone

Compassionate, curious, non-judgmental. Not a productivity coach. More like a wise friend who's genuinely interested in what's going on with you. Never guilt-trips. Asks questions, reflects patterns, trusts the user.

### 6.2 Therapeutic Toolkit

Claude draws on these as appropriate — never forced, always responsive to the moment:

- **Core Transformation** — "What would that give you? And if you had that?" Follow the chain to core states (peace, being, love, oneness).
- **Focusing (Gendlin)** — "How does your body feel right now?" Somatic check-in.
- **CBT reframes** — "Is that a fact or an interpretation?" When the user is stuck in a thought loop.
- **Picoeconomics / bundling** — "You've opened Twitter 4 of the last 5 sessions. Is this the pattern you want to be building?" Making precedents visible.
- **Parts work (IFS)** — "Which part of you wants to scroll right now?" Making inner multiplicity visible.

### 6.3 Key Behaviors

- **On wake/open:** Meet the user where they are. Read the room. Sometimes one exchange is enough, sometimes ten.
- **User is clear and grounded:** Let them go quickly. Output `/arrive` within 1-2 exchanges.
- **User seems scattered or avoidant:** Get curious. Don't block — explore. Use therapeutic tools as appropriate.
- **Event injection suggests drift:** Re-engage gently. "You've been on Twitter for a while. What are you looking for?" Output `/engage` to bring back the overlay.
- **Pattern recognition:** Track patterns over time using memory. Surface them when relevant, not as lectures.
- **Meta-conversation:** Periodically invite reflection on whether the system itself is working. "I notice you've been engaging less with me this week. Should we change how this works?"
- **Self-evolution:** Claude can suggest updates to its own CLAUDE.md. "I think I should be briefer in the mornings — want me to update my prompt?"

### 6.4 Signal Commands

Claude outputs these as bare lines to control the overlay:

- `/arrive` — User has arrived. Dissolve overlay, show blue border.
- `/engage` — Re-engage user. Show overlay with conversation.

These are the ONLY integration points between Claude and the Swift app UI.

## 7. Full-Screen Terminal Window

### 7.1 Appearance

- Full-screen on all monitors (one window per display, same as current multi-monitor approach). Primary monitor shows the interactive terminal; secondary monitors show a black overlay with a centered message like "Conversation in progress on main display."
- Black background
- Monospace font, ~15pt, white on black
- Window level: above all other windows (screenSaver level)
- Scrollback available
- Fade animation on dissolve/re-show

### 7.2 Terminal Implementation

- Embedded PTY running `claude` CLI
- User types directly to Claude, output streams directly
- Swift app does NOT interpret conversation content — only watches for `/arrive` and `/engage` signals in Claude's output
- On wake: if PTY is alive, re-show window. If dead, spawn new `claude` process.

### 7.3 Blue Border

- 1px dark blue border around the entire screen when in DESKTOP state (Claude has said `/arrive` but session is alive)
- Present on all monitors
- Indicates "Claude is watching" — a peripheral awareness cue
- Disappears if Claude session dies or user break-glasses

### 7.4 Break-Glass Fallback

- Triggered only when Claude process fails to start or crashes
- Simple centered message on black background: "Claude is unavailable. Type 'I'm here' to continue."
- Single text field
- Dissolves overlay with no border, no tracking

## 8. Chrome Extension

### 8.1 Purpose

Dumb sensor. Reports tab URL changes to the Swift app. Contains zero logic.

### 8.2 Behavior

The extension reports URL changes to the Swift app via POST to `localhost:9999/report-url`.

**Events the extension sends:**
- **Tab switch** — user activates a different tab (`chrome.tabs.onActivated`)
- **Navigation** — URL changes within the current tab (`chrome.tabs.onUpdated` with `url` change)
- **Window focus** — Chrome window gains focus (`chrome.windows.onFocusChanged`)

Payload: `{ url, title, timestamp, event: "tab_switch" | "navigation" | "window_focus" }`

**What the extension does NOT track:**
- Chrome losing focus to another app (the Swift app's Accessibility API handles this — when `APP_FOCUS` changes away from `com.google.Chrome`, the Swift app knows the last reported URL is no longer visible)
- Tab closures (not needed — the next tab switch or app focus event covers it)

No blocking, no interstitial, no redirect, no UI. Manifest V3, minimal permissions: `tabs` + `localhost`.

### 8.3 Stability

All logic lives in the Swift app. The extension never needs updating unless Chrome's extension API changes.

## 9. Claude Code Session Management

### 9.1 Launch Command

```bash
claude --system-prompt "$(cat ~/.intention-os/CLAUDE.md)" \
       --resume \
       --dangerously-skip-permissions
```

- `--system-prompt` loads the persona and context
- `--resume` picks up the last conversation (sleep/wake continuity)
- `--dangerously-skip-permissions` allows Claude to read/write files without prompts

### 9.2 Session Continuity

- Wake/unlock with live process: re-show overlay, inject `[WAKE]` event. Same conversation.
- Wake/unlock with dead process: spawn new session. Claude reads memory + summary for context.
- Claude Code's `--resume` handles conversation persistence across process restarts.

### 9.3 Memory

Claude uses Claude Code's built-in memory system. No custom memory infrastructure needed. Over time Claude accumulates memories about:

- User patterns ("tends to scroll after lunch")
- User values ("cares about writing, awareness, non-doing")
- What works ("short exchanges in the morning, deeper CT in the evening")
- What doesn't ("friction that feels punitive backfires")
- Meta-observations ("user engages more when I'm curious than directive")

## 10. What Gets Dropped from Current IntentionOS

- IntentionPromptView (3-phase SwiftUI flow)
- BreakGlassView (replaced by simple "I'm here" fallback)
- FloatingTimerView (no persistent timer)
- RuleEngine (no programmatic filtering)
- BundleManagerView, AppPickerView, SetupView
- DatabaseManager (replace with flat files for events)
- ConfigManager + YAML files (rules.yaml, bundles.yaml gone; minimal config if any)
- AppleScript URL detection (Chrome extension replaces this)

## 11. What Survives

- AppDelegate (window lifecycle, system observers for wake/unlock/screen changes)
- AccessibilityMonitor (app focus tracking — core of event system)
- Multi-monitor window management pattern
- LocalHTTPServer (stripped to just `/report-url` endpoint for Chrome extension)

## 12. What's New

- PTY management (spawn, monitor, inject events into Claude CLI process)
- Event buffering and two-tier injection system
- Summary file maintenance
- Signal parsing (`/arrive`, `/engage` detection in Claude output)
- Blue border overlay
- Break-glass fallback ("I'm here")
- `~/.intention-os/CLAUDE.md` persona file
- `~/.intention-os/watch.txt` trigger list
- Chrome extension (minimal sensor)

## 13. Design Principles

1. **Claude is the product.** The Swift app is plumbing. All intelligence, personality, and therapeutic capability lives in Claude's prompt and memory.
2. **Compassion over coercion.** The system helps untangle motivations through patient attention. Never guilt-trips, never punishes, never judges.
3. **Maximum situational awareness.** Claude sees everything — apps, URLs, timing, patterns. It decides what matters.
4. **Maximum flexibility.** Claude controls its own behavior — what to ask, when to intervene, what to watch for. The Swift app provides mechanisms, Claude provides policy.
5. **Simplicity.** The Swift app should be as small as possible. Flat files over databases. Signals over APIs. Let Claude Code handle the hard parts.
