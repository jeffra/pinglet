# Pinglet 😎

Pinglet is a macOS menu bar app that pings Cloudflare's `1.1.1.1` and shows average latency in green, amber, or red based on connection health. Click the menu bar item to see the health score, packet loss, latency compared with your usual readings, and a chart that goes back 50 pings.

| 😎 Healthy | 😬 Degraded | 😵 Poor |
| :---: | :---: | :---: |
| <img src="docs/pinglet-healthy-menu.png" width="240" alt="Healthy emoji and green 17 ms in the menu bar, with a score of 100 and a steady plot below"> | <img src="docs/pinglet-degraded-menu.png" width="240" alt="Degraded emoji and amber 26 ms in the menu bar, with a score of 69 and one timeout below"> | <img src="docs/pinglet-severe-menu.png" width="240" alt="Poor health emoji and red 66 ms in the menu bar, with a score of 0 and repeated timeouts below"> |

These examples use sample pings. Each plot scales to its own latency range and marks timeouts with a red ×.

## Auto mode

Check **Auto** in the dropdown to let Pinglet adjust how often it pings. The number next to **Auto** shows the current interval.

- When a network connects or the Mac wakes, Pinglet pings immediately and starts at 1 second. On a stable connection, it steps through 2, 5, 10, and 15 seconds after at least three good replies and 20 seconds at each interval.
- A timeout or a reply that takes at least twice as long as usual and at least 10 ms longer triggers 1-second checks. Three good replies restore the previous interval. If another check finds trouble, Pinglet starts the ramp again.
- Three consecutive timeouts start a backoff at 2 seconds, with further timeouts stepping up to 15 seconds. The first reply brings checks back to 1 second. When macOS reports no network connection, the menu shows **Offline** and pings pause.

Uncheck **Auto** to return to your saved manual setting. The slider offers **Off**, **0.25 s**, **0.5 s**, and whole seconds from **1** to **60**.

## Requirements

- macOS
- Apple's Xcode Command Line Tools

If you need the Command Line Tools, run this once and follow the macOS installer prompts.

```sh
xcode-select --install
```

## Build

```sh
git clone https://github.com/jeffra/pinglet.git
cd pinglet
sh build.sh
```

The build creates `build/pinglet.app`. To try it right away, run this from the repository root.

```sh
open "build/pinglet.app"
```

## Install

If Pinglet is already running, quit it from the menu bar. Then run these commands from the repository root to copy the app to your personal Applications folder and launch it.

```sh
mkdir -p "$HOME/Applications"
ditto "build/pinglet.app" "$HOME/Applications/pinglet.app"
open "$HOME/Applications/pinglet.app"
```

For future launches, open `pinglet.app` from `~/Applications` in Finder.

## License

[MIT License](LICENSE)
