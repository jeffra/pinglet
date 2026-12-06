# Pinglet

Pinglet is a macOS menu bar app that pings Cloudflare's `1.1.1.1` and shows a connection health score. Click the score to see packet loss, latency compared with your usual readings, and a chart of the last 40 pings. The interval slider lets you pause pings or change how often they run.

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

The build creates `build/Internet Ping.app`. To try it right away, run this from the repository root.

```sh
open "build/Internet Ping.app"
```

## Install

If Pinglet is already running, quit it from the menu bar. Then run these commands from the repository root to copy the app to your personal Applications folder and launch it.

```sh
mkdir -p "$HOME/Applications"
ditto "build/Internet Ping.app" "$HOME/Applications/Internet Ping.app"
open "$HOME/Applications/Internet Ping.app"
```

For future launches, open **Internet Ping** from `~/Applications` in Finder.
