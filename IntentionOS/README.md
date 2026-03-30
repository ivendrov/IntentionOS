# IntentionOS — Conversational Focus System

A macOS app that replaces traditional app-blocking with a persistent Claude conversation. When you open your laptop, Claude meets you in a full-screen terminal and helps you connect with what you actually want to do — drawing on Core Transformation, IFS, CBT, and picoeconomics as appropriate.

## Architecture

IntentionOS is a **thin Swift shell** around a Claude Code CLI session. The Swift app handles:

- **Window management** — full-screen terminal overlay on wake/unlock, blue border during active sessions
- **Event tracking** — monitors app focus (Accessibility API) and URLs (Chrome extension)
- **Event injection** — feeds usage data into the Claude conversation at two tiers (immediate alerts + 60-second digests)

All intelligence — what to say, when to intervene, how to adapt — lives in Claude's prompt (`~/.intention-os/CLAUDE.md`) and memory.

## Components

```
Sources/
├── App/
│   └── IntentionOSApp.swift         — AppDelegate, state machine, coordinator
├── PTY/
│   ├── PTYManager.swift             — Spawns/manages claude CLI process
│   └── SignalParser.swift           — Detects /arrive and /engage signals
├── Events/
│   ├── EventLogger.swift            — Writes events to ~/.intention-os/events.log
│   ├── EventInjector.swift          — Two-tier injection (immediate + digest)
│   ├── WatchListManager.swift       — Reads watch.txt for Tier 1 triggers
│   └── SummaryManager.swift         — Maintains daily summary in summary.md
├── Views/
│   ├── TerminalWindowController.swift — Full-screen PTY terminal overlay
│   ├── TerminalView.swift           — NSView for rendering PTY output + keyboard
│   ├── BorderWindowController.swift — 1px dark blue border (click-through)
│   └── BreakGlassView.swift         — "I'm here" fallback when Claude is down
├── Services/
│   ├── AccessibilityMonitor.swift   — Tracks focused app via NSWorkspace
│   └── LocalHTTPServer.swift        — Receives URL reports from Chrome extension
└── Config/
    └── Paths.swift                  — Central path constants (~/.intention-os/)

ChromeExtension/
├── manifest.json
└── background.js                    — Reports tab switches + navigation to localhost:9999
```

## Data Files

All stored in `~/.intention-os/`:

| File | Maintained by | Purpose |
|------|--------------|---------|
| `CLAUDE.md` | User + Claude | Claude's persona and system prompt. **This is the product.** |
| `events.log` | Swift app | Raw timestamped events (app focus, URL changes, wake, idle) |
| `summary.md` | Swift app | Daily/weekly usage summary for Claude's context |
| `watch.txt` | Claude | URLs/app IDs that trigger immediate event injection |

## State Machine

```
OVERLAY (full-screen terminal) ──/arrive──▶ DESKTOP (blue border, Claude watching)
       ▲                                           │
       │                                           │
       └─────── /engage or wake/unlock ────────────┘

Special: BREAK-GLASS (Claude unavailable → type "I'm here")
```

## Event Injection

**Tier 1 — Immediate** (< 1 second):
- Wake/unlock events
- URL/app matches in `watch.txt`
- First app switch after 20+ minutes of focus

**Tier 2 — Ambient digest** (every 60 seconds):
- One-line summary: `[60s: VSCode(45s) Chrome(12s) | switches: 2]`

Claude controls the watch list by editing `watch.txt` directly.

## Building

```bash
cd IntentionOS
bash build-app.sh      # Build .app bundle
bash update-app.sh     # Build, install to /Applications, reset permissions
```

Requires: Xcode Command Line Tools, macOS 12+

## Chrome Extension

Load unpacked from `IntentionOS/ChromeExtension/` in `chrome://extensions/` (Developer mode). The extension only POSTs URL changes to localhost:9999. All logic lives in the Swift app.

## Customizing Claude's Behavior

Edit `~/.intention-os/CLAUDE.md`. This file defines Claude's personality, therapeutic approach, and behavioral rules. Claude can also suggest changes to it during conversations.

Key sections:
- **Toolkit** — Which therapeutic frameworks Claude uses (CT, IFS, CBT, picoeconomics)
- **Behaviors** — When Claude lets you through quickly vs. engages deeper
- **Signal commands** — `/arrive` (dissolve overlay) and `/engage` (re-show overlay)

## Design Decisions

1. **Claude Code CLI (not API)** — We run `claude` as a visible terminal session, not via API. This gives us tool use, memory, MCP support, and session persistence for free.

2. **No programmatic blocking** — Claude is the only intervention. No rule engine, no app filtering. If you want to open Twitter, Claude might talk to you about it, but nothing stops you.

3. **Flat files over database** — Events, summaries, and config are plain text files. Claude can read and write them with standard tools. No SQLite, no schema migrations.

4. **Two-tier event injection** — Immediate injection for watched items (sub-second Claude awareness) + periodic digest for everything else. Claude controls the watch list.

5. **Terminal aesthetic** — The overlay is a raw terminal, not a styled UI. This matches the "it's just a conversation" philosophy.

6. **Compassion over coercion** — The system never guilt-trips, never tracks productivity, never says "you should be working." It helps you understand what you want through patient attention.

7. **CLAUDE.md is the product** — The Swift app is plumbing. The real value is in the prompt that defines Claude's persona, which evolves over time through use.
