# ZoneClock

The time in other cities, right in your Mac's menu bar. For when your team, clients or family live in other time zones.

```
SF 2:41 PM   NY 5:41 PM
```

- **Any city.** Add as many as you like; tick the ones you want in the menu bar.
- **Click it** to see every city with its date and how many hours ahead or behind you it is.
- **One city?** The menu bar shows just its time. With more, each gets its initials (San Francisco → SF). Rename a city to choose the label ("Home", "Office").
- Updates exactly on the minute, after sleep, and when you travel.
- Tiny: one Swift file, no Dock icon, no window, no network.

## Install

1. Download **ZoneClock.zip** from the [latest release](../../releases/latest) and unzip it.
2. Drag **ZoneClock** into your **Applications** folder.
3. Open it. The first time, macOS will say it can't verify the developer (the app isn't notarized by Apple): go to **System Settings → Privacy & Security**, scroll down, click **Open Anyway** next to ZoneClock, then open it again.
4. Click the time in the menu bar → **Add a city…**, and tick **Open at Login**.

Works on macOS 13 (Ventura) or newer, on Apple Silicon and Intel Macs.

## Build from source

Needs the Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh install   # build, copy to /Applications, launch
./build.sh zip       # build ZoneClock.zip for sharing
```

## License

MIT
