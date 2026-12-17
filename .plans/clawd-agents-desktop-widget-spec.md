# Clawd Agents: Desktop Widget Spec

A native macOS app that puts 8 animated pixel-art "Clawd" agents in a vertical column on the left edge of the built-in display, just under the menu bar. Each agent has its own name, color, costume and job. Hover an agent to type a task; it opens a Claude Code session in Terminal.app, and the agent's ledge lights up to show the status of each running session. Dragging an agent plays a hero-style effect, and on release the agent returns home with its own signature move.

Inspiration: Claude Code's Clawd mascot (parachute drop, perched on a window edge). The characters are **original designs**. Their costumes and moves are an homage to anime and comic archetypes (web-slinger, ninja, armored tech hero, speedster, etc.). They copy no real character, costume, logo or name.

---

## 1. Decisions from the interview

| Topic | Decision |
|---|---|
| Starting a task | Hover the agent. A popup next to it has a prompt box. Submitting opens a Claude Code session. |
| Where sessions run | **Terminal.app**, running the local `claude` CLI (your existing Claude login, no API key) |
| Status signal | Claude Code **hooks** write status files that the app watches |
| Status display | The **front edge of the agent's ledge** is the light bar. It splits into one segment per session. |
| Concurrency | Several sessions per agent. 1 session = full-width bar; 2 = two segments; and so on. |
| Clearing "done" | A blue segment clears when you jump to that session or close its Terminal window |
| Drag | Each agent has a unique effect while held and a unique "return home" move. **No sound.** No effect on drop itself; the show is the drag and the return. |
| Persona | `CLAUDE.md` in each agent's home folder |
| Home folders | `~/ClawdAgents/<agent>/` (Patch can also target any project folder) |
| Permissions | Claude Code's default permission prompts. Amber light while one is waiting. |
| Tech stack | Native **Swift + AppKit + SpriteKit** |
| Window layer | Desktop level (behind windows, like desktop icons) |
| Placement | **Built-in display only**, left edge, under the menu bar, vertical column, on all Spaces |
| Sprite size | ~64 pt on screen (16×16 pixel art at 4×, nearest-neighbor) |
| Idle | Personality fidgets plus a "working" animation while sessions run. No sleep, no constant breathing. |
| Hover popup | Prompt box, list of running sessions with "jump to", file/folder attach |
| Extras | Launch at login, global hotkey to bring the agents in front of windows |
| Menu bar app | A small pixel-Clawd icon in the menu bar (count of active sessions beside it). Menu: show/hide agents, bring to front, per-agent submenu (show on desktop, new task, open folder, edit persona, jump to sessions), clear finished, settings, launch at login, quit |
| Source control | Git repo in the project folder, ready to push to GitHub later |
| Not wanted | Sound effects, macOS notifications, quick-prompt chips, sleep state |

---

## 2. The roster

All 8 agents share the Clawd body (a blocky body with stubby arms and 4 legs). Each one changes the color, adds one costume piece, and has its own effects. Names can be edited later in Settings.

| # | Name | Job | Palette | Costume | Fidget (idle, every 20–60 s at random) | Working animation | Drag effect (while held) | Return-home move |
|---|---|---|---|---|---|---|---|---|
| 1 | **Scholar** | Academic research (uses the academic-research-skills plugin) | Gold body, violet accents | Tiny mystic cloak, round glasses | Flips the page of a floating book | Reads a floating book; small runes drift up | Two counter-rotating golden rune circles orbit it; glyph sparks | Opens a sparking ring portal under the cursor, steps through, and comes out of a matching ring at home |
| 2 | **Sensei** | Tutoring, quizzes, explaining concepts | Orange body, navy headband | Forehead headband with a metal plate (generic swirl mark) | Spins a kunai on one finger | Writes on a mini chalkboard | 2–3 translucent shadow clones lag behind it along the drag path | Throws a marked kunai that sticks at home, then a yellow flash teleports it to the kunai (afterimage at the start point) |
| 3 | **Patch** | Vibe coding | Crimson body, gold plates | Armored visor with a glowing eye slit | Visor flips up, blinks, flips down | Types on a holographic keyboard; green code lines scroll | Hand repulsors sputter; thin HUD brackets lock onto it | Boot thrusters ignite, it jet-flies home in an arc with a fading contrail, then a brake-burst lands it |
| 4 | **Webby** | Everyday errands, life admin, and **computer control**: sessions start with `--chrome` so it can drive the browser (Claude in Chrome); may use computer-use tools if available | Red body, blue legs | Red-and-blue beanie with a small web pattern | Hangs upside-down from its ledge on a strand, then flips back | Weaves a little web "to-do list" | Sticky web strands stretch back to its empty ledge and snap as you pull farther | Shoots a web line home and swings in 2 arcs (pendulum physics), lands in a three-point crouch |
| 5 | **Bolt** | Quick answers, fast lookups | Bright yellow, red streaks | Lightning-bolt "ear" streaks on the head | Taps one foot at high speed (blur frames) | Runs in place on a tiny treadmill blur | Static arcs crackle around it; spark particles follow fast movement | Zig-zag lightning dash home in 3 jumps, each leaving an afterimage and a lightning trail |
| 6 | **Hex** | Writing and editing | Deep purple, white band | Blindfold band, a small hand sign pose | Lifts the blindfold to peek, then lowers it | Writes with a quill; ink wisps curl | Dark-violet "cursed energy" wisps flicker off its edges | A dome "domain" bubble expands with a hard flash; it vanishes inside, and the dome collapses at home, leaving it there |
| 7 | **Nox** | Planning and organizing (calendars, schedules, priorities) | Charcoal body, yellow accents | Pointy-eared cowl and a short cape | Wraps itself fully in the cape, then flares it open | Pins cards on a tiny cork board | Cape flaps with cursor velocity; 3–4 pixel bats scatter | Fires a grapple line to its ledge, gets yanked up, and glides the last stretch on its cape |
| 8 | **Ember** | Health, food and fitness | Flame orange to red | Flickering fire hair | Juggles a small fireball | Stirs a pot with steam puffs | Embers drip and float up; heat-shimmer rows | Becomes a fireball and rockets home; puff of smoke on landing |

Top-to-bottom order is the table order. You can reorder in Settings.

### Sprite and animation rules
- Base grid: **16×16** per frame for the body. Effects are drawn on a separate, larger layer (up to 64×64 sprite pixels) so they can spill outside the body.
- Scale 4× with nearest-neighbor filtering (`SKTexture.filteringMode = .nearest`). Snap positions to whole pixels so nothing blurs.
- Body animations run at 8–12 fps (stepped, crisp). Movement and particles run at the display rate (60/120 Hz).
- Palette per agent: at most 6 colors plus outline. Effects may use additive blending for glows.
- Each agent needs these animation states: `idle`, `fidget`, `hoverReact` (looks at the cursor, small hop), `working`, `grabbed` (dangle loop: legs kick, body swings with cursor velocity), `return` (signature move), `land`.
- Art is made as PNG sprite sheets (Aseprite-style). Each state is a row, and a JSON atlas gives the frame timing.

---

## 3. Layout

- Display: the **built-in** display (`CGDisplayIsBuiltin`). If the lid is closed and there is no built-in screen, the agents hide until it comes back.
- Area: `visibleFrame` of that screen (below the menu bar), left inset **16 pt**, top inset **12 pt**.
- Each slot is about **64 pt agent + 8 pt ledge + 14 pt gap = ~86 pt**. 8 slots ≈ 690 pt, which fits a MacBook display (~900+ pt usable height). If it doesn't fit (scaled resolution), shrink the gap first, then go down to 3× scale (48 pt).
- **Ledge:** a small pixel platform (~72×8 pt) under each agent, styled to its palette. Its **front edge is the status bar** (see §5).
- Shown on all Spaces, and it stays put during Mission Control (`.canJoinAllSpaces`, `.stationary`, `.ignoresCycle`).

---

## 4. Interaction

### 4.1 Hover → popup
1. The cursor enters an agent's hit box (body + ledge). The agent plays `hoverReact` right away.
2. After **~250 ms** of hovering, a popup slides out to the right of the agent (pixel-styled panel with the agent's accent color, 1-px outline, small pointer toward the agent).
3. Popup contents:
   - Header: agent name + job in one line.
   - **Prompt box** (multi-line, ⏎ submits, ⇧⏎ newline). It takes focus as soon as the popup opens.
   - **Attach**: drop files or folders onto the popup, or click 📎 to pick. Attachments show as chips and are passed to Claude as `@/absolute/path` references.
   - **Working folder** line: shows the agent's home folder. For Patch, a dropdown of recent project folders plus "Choose…".
   - **Sessions list**: one row per session (status dot, first ~40 chars of the prompt, elapsed time, **Jump** button). Jump focuses that Terminal window and clears a blue state.
4. The popup stays while the cursor is over the agent or the popup. It closes ~400 ms after the cursor leaves, unless the prompt box has text or focus (then Esc or clicking away closes it).

### 4.2 Submit → Claude Code session
1. The agent plays a short "go!" frame, and a new **green** segment appears on its ledge.
2. The app writes the prompt to a temporary file (this avoids shell-quoting problems) and asks Terminal.app via AppleScript (`do script`) to run:
   ```sh
   cd ~/ClawdAgents/<agent> && \
   CLAWD_AGENT=<agent> CLAWD_SID=<uuid> \
   claude --settings ~/Library/Application\ Support/ClawdAgents/hooks.json "$(cat /path/to/prompt.txt)"
   ```
   The prompt text includes the `@path` attachment references.
3. The app stores the Terminal window/tab id that `do script` returns, keyed by `CLAWD_SID`, so it can bring that window forward later.
4. Terminal comes to the front (the user can then use Claude Code there).

### 4.3 Drag
- **Mouse down + move > 4 pt** starts a drag. The agent detaches from its ledge, plays `grabbed`, and its **drag effect** starts (table in §2).
- While you drag, the agent and its effects are drawn in a transparent **full-screen overlay window above all apps**, so the effects are visible over open windows.
- Dangle physics: the body tilts by up to ~20° in the direction of cursor velocity, with a spring back to upright.
- **On release:** a ~120 ms pause (anticipation), then the agent's **return-home move** plays, and `land` plays on its ledge. Total return time is 0.6–1.2 s depending on distance. The overlay window then goes away.
- No sound anywhere.
- A drag never starts a session. Dropping an agent back on another agent's slot **swaps** their positions (the swapped agent hops over).

### 4.4 Click
- Clicking an agent (no drag) opens the popup immediately and focuses the prompt box.

### 4.5 Global hotkey
- Default **⌥⌘A** (can be changed in Settings). It raises the column above all windows until you click elsewhere or press the hotkey again. Agents do a quick "hup!" hop when they come forward.

---

## 5. Status lights

The front edge of each ledge is a thin (~3 pt) bar with a 1-px dark outline.

| State | Color | Meaning | Ledge animation |
|---|---|---|---|
| None | Dim, unlit edge | No sessions | — |
| Working | **Green** | Claude is working | Slow pulse plus a scanning highlight |
| Needs you | **Amber** | Waiting on a permission prompt or your input | Faster blink |
| Done | **Blue** | Claude finished its turn | Steady glow |
| Error | **Red** | Session crashed or ended unexpectedly | Steady, with a small "!" pixel above it |

- **Segments:** N sessions means N equal segments with 2-pt gaps, ordered oldest left to newest right. Up to 5 segments. Past 5, the last segment shows a tiny "+n".
- The agent shows `working` while any segment is green. It shows a small "?" bubble while any segment is amber.
- A segment is removed when: you click **Jump** on a blue session, you focus that Terminal window while it is blue, or its Terminal window is closed (SessionEnd hook or window-gone check).

### 5.1 Hook wiring
`~/Library/Application Support/ClawdAgents/hooks.json` is passed with `--settings` (so the user's global Claude Code settings stay untouched). Each hook runs a small bundled script, `clawd-status`, which reads `CLAWD_AGENT` and `CLAWD_SID` from the environment and writes `status/<CLAWD_SID>.json` atomically:

| Claude Code hook | Writes state |
|---|---|
| `SessionStart` | `working` (also records `session_id` from the hook input) |
| `UserPromptSubmit` | `working` |
| `PreToolUse` / `PostToolUse` | `working` (clears amber after a permission is answered) |
| `Notification` (permission / idle prompt) | `needs_input` |
| `Stop` | `done` |
| `SessionEnd` | `ended` (the app removes the segment) |

- The app watches the `status/` folder with a `DispatchSource` file-system watcher and also polls every 2 s as a fallback.
- A 15 s check compares stored Terminal window ids with the windows that exist. A missing window with no `ended` file means the segment is removed. A crash (non-zero exit seen through the window's process being gone with no `Stop`) shows **red**.
- Confirm the exact hook event names and payload fields against the installed Claude Code version during build.

---

## 6. Agent home folders and personas

```
~/ClawdAgents/
  scholar/CLAUDE.md
  sensei/CLAUDE.md
  patch/CLAUDE.md      (default folder; real coding usually happens in a chosen project)
  webby/CLAUDE.md
  bolt/CLAUDE.md
  hex/CLAUDE.md
  nox/CLAUDE.md
  ember/CLAUDE.md
```

- The app creates these on first launch with a starter `CLAUDE.md` for each agent (role, tone, what to save where). It **never overwrites** a file that exists.
- Notes, drafts and research build up in each agent's folder over time.
- **Patch with a project folder:** the session runs in the chosen project. Patch's persona is added with `--append-system-prompt` (read from `~/ClawdAgents/patch/CLAUDE.md`) so the project's own `CLAUDE.md` still applies.
- Starter persona outlines:
  - **Scholar:** rigorous; cites sources; uses the academic-research skills; saves outputs to `scholar/research/`.
  - **Sensei:** Socratic; checks understanding with questions; makes quizzes; keeps a `progress.md` per subject.
  - **Patch:** fast prototyping; runs and verifies its code; short explanations.
  - **Webby:** practical; drafts emails and messages for you to send (never sends anything itself); makes checklists.
  - **Bolt:** answers in ≤5 sentences unless asked for more.
  - **Hex:** edits for clarity and voice; shows the changes it made.
  - **Nox:** turns goals into schedules and prioritized lists.
  - **Ember:** meal plans, recipes, workouts; general wellness only, not medical advice.

---

## 7. Architecture

**Swift 6, macOS 14+, AppKit + SpriteKit, no third-party dependencies.** Menu-bar app (`LSUIElement = YES`, no Dock icon). Not sandboxed: it needs Terminal Apple Events and access to `~/ClawdAgents`.

| Component | Responsibility |
|---|---|
| `HomeWindow` | Borderless, transparent `NSWindow` at desktop-icon level + 1 (`CGWindowLevelForKey(.desktopIconWindow) + 1`), covering only the column's area. Hosts an `SKView` with the agents and ledges. |
| Click-through | Clicks on transparent pixels must reach the Finder desktop: a mouse-move monitor turns `ignoresMouseEvents` on/off depending on whether the cursor is over an agent's or ledge's hit box. |
| `OverlayWindow` | Full-screen transparent window at `.screenSaver`-ish level, created only during a drag and the return move. Never takes key focus. |
| `PopupPanel` | Non-activating `NSPanel` (floating level). Becomes key so the text field can take typing. SwiftUI content inside. |
| `AgentNode` (SpriteKit) | State machine: `idle → fidget → idle`, `hover`, `working`, `grabbed`, `returning`, `landing`. Loads its sprite atlas and effect emitters. |
| `EffectLibrary` | One effect class per agent (rune circles, clones, contrail, web strands with Verlet rope, lightning polyline, domain dome, cape + bats, fireball). Mixes `SKEmitterNode` with hand-made pixel sprites. |
| `SessionManager` | Launches sessions (AppleScript → Terminal), keeps `sid → {agent, prompt, windowId, state, startedAt}`, watches status files, removes ended sessions. Saved to disk so it survives an app restart. |
| `TerminalBridge` | `NSAppleScript` / `osascript` calls: `do script`, find a window by id, bring it forward, check it exists. |
| `SettingsStore` | JSON in Application Support: agents (name, order, hidden, folder), hotkey, scale. |
| `SettingsWindow` | SwiftUI: rename, reorder, hide/show, change folder, open persona file, hotkey, "Reset art", quit. |
| `LoginItem` | `SMAppService.mainApp.register()` for launch at login (toggle in Settings). |
| `Hotkey` | Carbon `RegisterEventHotKey` (needs no Accessibility permission). |
| `clawd-status` | Small shell or Swift CLI in the app bundle that the hooks call. |

### Permissions the user grants once
- **Automation → Terminal** (macOS asks on first launch of a session).
- No Accessibility or Screen Recording permission is needed.

### Performance targets
- Idle: < 1% CPU and < 60 MB RAM. SpriteKit pauses its render loop when nothing animates (`isPaused` between fidgets, or `preferredFramesPerSecond` lowered to 12 at idle).
- Drag and return: steady 120 fps on ProMotion displays.

---

## 8. Edge cases

- **`claude` not on PATH:** on first run, find it (`which claude` through a login shell, plus common install paths) and save the absolute path. If it isn't found, the popup says so and links to install instructions.
- **Display changes** (resolution, lid closed, external monitor plugged in): move the column to the new geometry; hide while there is no built-in display.
- **Desktop icons** on the left edge may sit under the agents. Agents have priority over their own hit boxes only; everything else passes through.
- **Show Desktop / Mission Control:** the column stays visible and stationary.
- **App restart while sessions run:** reload sessions from disk, reconnect window ids, and read the latest status files.
- **Very long prompts or special characters:** always go through the temporary file, never through inline shell strings.
- **Terminal window closed in the middle of a task:** the segment is removed. The session can still be resumed manually with `claude --resume`.
- **Dragging while the popup is open:** the popup closes as the drag starts.
- **Two drags in a row / grabbing mid-return:** the agent can be caught in mid-air, which cancels the return and goes back to `grabbed`.

---

## 9. Build milestones

1. **Skeleton:** menu-bar app, desktop-level transparent column on the built-in display, click-through, 8 placeholder colored Clawds on ledges.
2. **Sessions:** hover popup with prompt box, Terminal launch via AppleScript, hooks + `clawd-status`, segmented status bars, jump-to-session, clearing rules.
3. **Art pass 1:** final 16×16 sprites for all 8 agents (idle, fidget, hoverReact, working, grabbed, land).
4. **Drag + return:** overlay window, dangle physics, all 8 drag effects and return moves, catch in mid-air, swap reordering.
5. **Polish:** attachments, Patch project picker, settings window, hotkey, launch at login, persona starter files, performance tuning.

Review checkpoint after milestones 3 and 4: you look at the agents and ask for changes ("make Webby's swing bigger", "different color for Hex", etc.).

---

## 10. Open items to settle during the build

- Exact hook event names and payloads in the installed Claude Code version (§5.1).
- Whether Terminal's AppleScript window id is stable enough for "jump", or whether the tab's custom title (`CLAWD:<sid>`) should be used as a fallback match.
- Final hotkey (⌥⌘A must not clash with anything you use).

---

## 11. Round 2 additions (built)

- **Look:** all agents share the Claude-orange Clawd body; each keeps one small accessory. Column spreads evenly from under the menu bar to above the Dock.
- **Single instance:** a new launch kills older copies (a copy held by Xcode's debugger can't be killed; stop it in Xcode).
- **Laptop while working:** replaces the plain bob; screen code scrolls in the agent's accent color.
- **Accessory sway:** 2-frame idle loop at ~2.5 fps, phase-offset per agent.
- **Exploring:** every 90–240 s (setting, default on) one idle agent jumps onto the frontmost window's top edge, or onto the Dock if no window has room, walks, fidgets, then parachutes home. Runs in a separate click-through window above all apps. Menu: Let Agents Explore, per-agent Go Explore.
- **Dock perch:** dropping an agent on the Dock keeps it there (position estimated from the Dock's reserved space and icon count). Dragging it off returns it home; menu has Come Home from the Dock. Perches reset on relaunch.
- **Robustness:** watchdog lands any agent whose return takes over 5 s; a lost mouse-up ends the drag.

## 12. Round 3 (built)

- **Normal names:** Scholar → Ada, Sensei → Theo, Patch → Max, Webby → Sam, Bolt → Leo, Hex → Iris, Nox → Jack, Ember → Ruby. Internal ids and folders (`~/ClawdAgents/scholar`, …) are unchanged; existing CLAUDE.md files get their name lines updated, other edits kept. The tables above keep the original names.
- **Missing-agent fixes:** a Dock drop now needs the cursor over the Dock and clear of the column; an explore trip always ends within 30 s even if rendering pauses; menu item **Bring Everyone Home** resets every agent.
