# Clawd Agents

Eight pixel-art Claude agents that live on the left edge of your Mac's desktop. Hover one to give it a task: it opens a Claude Code session in Terminal and lights up its ledge while it works. Drag one around to see its power move.

*An unofficial fan project. Not affiliated with or endorsed by Anthropic.*

<p>
  <img src="docs/screenshots/column.png" width="320" alt="The agent column with status lights">
  <img src="docs/screenshots/sprites.png" width="260" alt="All agents and their poses">
</p>

Drag effects (captured on a real desktop, v0.1 art):

<p>
  <img src="docs/screenshots/drag-ada-runes.png" height="150" alt="Ada rune circles">
  <img src="docs/screenshots/drag-max-hud.png" height="150" alt="Max HUD brackets and repulsors">
  <img src="docs/screenshots/drag-jack-bats.png" height="150" alt="Jack bats">
</p>

| Agent | Job | Return move |
|---|---|---|
| Ada | Academic research | Rune circles, then a portal |
| Theo | Tutoring | Shadow clones, then a kunai teleport |
| Max | Vibe coding | Repulsors, then jet flight home |
| Sam | Errands + browser control (`--chrome`) | Web strands, then a web-swing |
| Leo | Quick answers | Static, then a lightning dash |
| Iris | Writing & editing | Cursed wisps, then a domain bubble |
| Jack | Planning & organizing | Bats, then grapple + cape glide |
| Ruby | Health, food & fitness | Embers, then a fireball |

## Install

1. Download `ClawdAgents-v0.1.0-macOS.zip` from [Releases](https://github.com/saiharshilk/clawd-agents/releases/latest) and unzip it.
2. Move **ClawdAgents.app** to Applications.
3. The app isn't notarized, so macOS blocks the first launch. Open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run:
   ```bash
   xattr -dr com.apple.quarantine /Applications/ClawdAgents.app
   ```

Needs macOS 14 or later and the [Claude Code CLI](https://docs.claude.com/en/docs/claude-code) (`claude`) installed. Works on Apple Silicon and Intel.

## Build and run

Requires macOS 14+, Xcode, and the `claude` CLI.

```bash
xcodebuild -project ClawdAgents.xcodeproj -target ClawdAgents -configuration Debug SYMROOT="$PWD/build" build
open build/Debug/ClawdAgents.app
```

Or open `ClawdAgents.xcodeproj` in Xcode and press Run.

## Using it

- **Hover** an agent: a prompt bubble opens. Type, press Return. A Terminal window opens running `claude` in `~/ClawdAgents/<agent>/`.
- **Ledge lights** (one segment per session): green = working, amber = needs your permission, blue = done, red = error. Blue clears when you look at that Terminal window or click **Jump**.
- **Drag** an agent anywhere and let go: it returns home with its own move. Drop it on another agent's spot to swap places.
- **Replies**: when a session finishes, the agent hops and shows the first line of Claude's answer in a speech bubble. Click the bubble to open that session; it also appears under the session in the popup.
- **Working**: an agent with a running session types on a tiny laptop, with code scrolling in its color.
- **Idle**: accessories sway (tassel, headband tail, headphone LEDs, pom-pom, bolts, blindfold knot, belt buckle, flame), and each agent fidgets now and then.
- **Exploring**: every few minutes one agent hops onto the top edge of your front window (or the Dock), walks along it, then parachutes home. Turn it off with **Let Agents Explore** in the menu; **Bring Everyone Home** puts every agent back on its ledge, or send one out with **Go Explore**.
- **Dock**: drop an agent on the Dock and it stays there. Drag it off the Dock and it goes back to its ledge (or use **Come Home from the Dock**).
- **⌥⌘A** brings the agents above your windows; click anywhere to send them back.
- **Menu bar Clawd**: show/hide agents, turn single agents on/off, jump to sessions, edit personas, settings, launch at login.

Agents sit at desktop level, so they show on a normal desktop, not on full-screen Spaces.

## How it works

- Personas: `~/ClawdAgents/<agent>/CLAUDE.md` (created once, yours to edit).
- Status: sessions start with `--settings ~/Library/Application Support/ClawdAgents/hooks.json`. Claude Code hooks run `clawd-status.sh`, which writes `status/<session>.json`; the app watches that folder.
- Your global Claude Code settings are not changed.

Spec: [.plans/clawd-agents-desktop-widget-spec.md](.plans/clawd-agents-desktop-widget-spec.md)

## Ideas board

Ideas from the first inspiration round (all three are now built):

![Ideas](docs/screenshots/ideas.png)

## License

MIT. See [LICENSE](LICENSE).
