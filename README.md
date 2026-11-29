# Usage HUD

A small macOS menubar app that shows your Claude Code plan usage at a glance: the 5-hour session and 7-day weekly limits as two rings on a Liquid Glass card. Press **⌥U** from anywhere to show it; your terminal keeps keyboard focus.

- Session and weekly usage with reset times
- Pace prediction under each ring: on pace, high pace (with time until 100%), low pace, or insufficient data
- Works offline from its last reading; refreshes when you open it
- Never touches your Claude credentials

> Unofficial. Not affiliated with or endorsed by Anthropic.

## Requirements

- macOS 26 or later (Liquid Glass)
- Xcode 26 command line tools (Swift 6)
- Claude Code installed and signed in with a Claude subscription (Pro/Max). API-key accounts don't report plan limits.

## Install

```sh
git clone https://github.com/Vihaancoding/usage-hud.git
cd usage-hud
scripts/bundle.sh          # builds dist/UsageHUD.app (ad-hoc signed)
open dist/UsageHUD.app
```

Move `dist/UsageHUD.app` to `/Applications` if you want to keep it. Use the menubar gauge icon for **Launch at Login**, **Diagnostics…** and **Quit**.

## Connect the usage feed (recommended)

The app reads usage from Claude Code's statusline data. A tiny wrapper saves the `rate_limits` part to `~/Library/Application Support/UsageHUD/usage.json`, then passes everything through to your normal statusline unchanged.

1. Back up your settings: `cp ~/.claude/settings.json ~/.claude/settings.json.bak`
2. Edit `statusLine` in `~/.claude/settings.json`. Use the absolute path to your clone:

   ```json
   "statusLine": {
     "type": "command",
     "command": "/usr/bin/python3 -I /ABSOLUTE/PATH/usage-hud/statusline/hud_tee.py YOUR-EXISTING-STATUSLINE-COMMAND"
   }
   ```

   Put your current statusline command after `hud_tee.py`. If you have none, leave it off; the statusline then stays empty.
3. Open **Diagnostics…** from the menubar. "Statusline feed" should say **Installed**, and the feed file updates after your next Claude Code message.

Without the feed, the app falls back to running `claude -p "/usage"` (about 10 s per call, small quota cost), only when its data is older than 5 minutes.

## How the pace prediction works

Each usage change is stored locally (`history.json`, last 8 days). For each window the app measures the recent rate: the last hour for the session, the last 24 hours for the week. If there isn't enough history yet, it measures from the window start (reset time minus 5 h or 7 days). It then projects usage at the real reset time.

| Projected at reset | Shown as |
|---|---|
| ≥ 100% | **High pace** · 100% in 1h 20m (red at ≥ 115%, amber below) |
| 60–99% | **On pace** · 84% at reset (green) |
| < 60% | **Low pace** (grey) |

A hollow dot and `~` mean low confidence. There's no prediction in the first 30 minutes (session) or 24 hours (weekly) after a reset. Hover the line for details. Usage percentages don't reveal token counts, so no token estimate is shown.

## Privacy and security

- Reads only the statusline file and, as a fallback, the output of `claude -p "/usage"`, run by absolute path with fixed arguments and no shell.
- Never reads the Keychain, never sees or stores your OAuth token, makes no network requests of its own.
- Everything stays in `~/Library/Application Support/UsageHUD/`.

## Caveats

- Relies on Claude Code's statusline `rate_limits` field and `/usage` text, which aren't documented APIs. A Claude Code update can break it; Diagnostics shows the CLI version when that happens.
- Ad-hoc signed and built from source. There are no notarized downloads.

## Development

```sh
cd app
swift run UsageHUD          # USAGEHUD_SHOW_ON_LAUNCH=1 opens the HUD at start
swift run usagectl          # print what the HUD would show
swift test
/usr/bin/python3 -I ../statusline/test_hud_tee.py
```

## Uninstall

Quit the app, turn off Launch at Login first if you enabled it, delete the app, restore your `statusLine` setting, and remove `~/Library/Application Support/UsageHUD/`.

## License

MIT. See [LICENSE](LICENSE).
