<h1 align="center">Aerial Screensaver for Omarchy</h1>

<p align="center">
  Apple's Aerial videos as the Omarchy screensaver. Pick the videos and the quality from a panel in the bar, the same way as the Omarchy panels.
</p>

<p align="center">
  This plugin is not the Aerial window overview (<code>reidenxerx.aerial</code>).
</p>

<p align="center">
  <img src="preview.png" alt="The Aerial panel open in the Omarchy bar" width="460">
</p>

## What it shows

- **A switch** at the top right of the panel. When the switch is on, Aerial starts after the `idle.screensaver` timeout. When the switch is off, Omarchy shows its ASCII screensaver, as before.
- **Quality**: 4K SDR (approximately 600 MB for each video) or 1080p SDR (approximately 300 MB). When you change the quality, Aerial downloads the picked videos again. Aerial keeps each old video until its replacement is on disk.
- **Videos**: all 114 videos in Apple's catalog, with a filter for each category (Landscapes, Cities, Space, Underwater) and an **Installed** filter for the videos on disk. Apple gives the same name to many videos, for example five videos called "Dubai". Thus each row also shows Apple's description of the video.
- **A footer that does not scroll**: Apply, Revert, Preview, and Delete all. Delete all asks for a second click.
- **The place on the screensaver**: the bottom-right corner shows the video name and the place that you see. The place changes during the video, at the times in Apple's manifest, as on tvOS.
- **Eleven languages**: English, Spanish, Catalan, French, Dutch, German, Italian, Japanese, Simplified Chinese, Traditional Chinese, and Vietnamese. The panel follows the language that you set in Omarchy, without a restart. Other languages show English. The video names and places come from Apple's English strings, and the notifications are in English.

## Deliberately absent

- **HDR and Dolby Vision**: the screensaver plays only the SDR files. The HDR files are larger, and this plugin was not tested with HDR.
- **A video for each time of day**: tvOS picks day or night videos by the clock. Aerial plays your picks in random order.
- **All videos at once**: the full catalog in 4K is approximately 70 GB (114 videos of approximately 600 MB). You pick the videos that you want.

## Requirements

- Omarchy 4.6 or later. Omarchy 4.5 can also work, but version 1.0.0 was tested only on Omarchy 4.6.1.
- `mpv`, `jq`, `socat`, `curl`, and `python`. `setup` installs the packages that are missing.
- An internet connection to `sylvan.apple.com` for the video list and the videos. Aerial connects only when the cache is older than 30 days, or when you click Apply.
- A GPU that decodes HEVC. On a Radeon 890M, a 4K video used approximately 3% CPU and 22% GPU. In the same test, the Omarchy ASCII screensaver used more CPU and approximately 45% GPU.

## How it works

The Omarchy idle service starts `omarchy-launch-screensaver` from a login shell. That shell puts the Omarchy commands first in `PATH`, so a plugin cannot replace the command. Thus the switch uses the Omarchy `screensaver-off` flag:

1. `aerial enable` sets the flag. The Omarchy idle service continues to run its timers, and the lock timer still works. But the idle service starts no screensaver.
2. The plugin has a background service with its own idle monitor, which uses the same `idle.screensaver` timeout. The shell runs one copy of the service for all monitors. The service runs `aerial launch`.
3. `aerial launch` starts mpv, but not when the session is locked. When Stay Awake is on, or when an app keeps the screen on, the service tries again every 15 seconds.
4. mpv opens one fullscreen window on each monitor, on a special workspace. `aerial-screensaver` gives the window rules to Hyprland, because Omarchy 4.6 has no rules for these windows.
5. The session locks after the `idle.lock` timeout, also while Aerial plays. Hyprland starts its idle time again when a window opens, so the Omarchy idle service alone would lock too late. Thus the plugin service also watches the `idle.lock` timeout and runs `aerial lock-if-playing`. Stay Awake, and an app that keeps the screen on, prevent this lock.
6. When the session locks, the widget in the bar closes Aerial.
7. `aerial disable` clears the flag, but only if `aerial enable` set it.

Keep the widget in the bar, because it closes Aerial at the lock. The tray drawer is part of the bar, and the widget continues to run while the drawer is closed.

The panel reads the state from `aerial state` every 1.5 seconds while it is open, and every 5 seconds during a download. At other times, the plugin reads no state.

The videos come from `sylvan.apple.com`. The certificate of that server comes from Apple's own root CA, which is not in the system trust store. `certs/apple-root-ca.pem` holds that root, with the SHA-256 fingerprint `B0:B1:73:0E:CB:C7:FF:45:05:14:2C:49:F1:29:5E:6E:DA:6B:CA:ED:7E:2C:68:C5:BE:91:B5:A1:10:01:F0:24`. Thus curl checks the TLS certificate. Aerial never uses `curl -k`.

## Install

```bash
omarchy plugin add https://github.com/mcamara/omarchy-aerial-screensaver --enable
~/.config/omarchy/plugins/mcamara.aerial-screensaver/setup
```

`--enable` puts the widget in the bar. To put it in the tray drawer:

```bash
omarchy bar move mcamara.aerial-screensaver --section tray
```

`setup` does these steps:

1. It installs `mpv`, `jq`, `socat`, `curl`, and `python` if they are missing.
2. It links `aerial` and `aerial-screensaver` into `~/.local/bin`. It does not replace a file, or a link to a different command.
3. It asks before it changes the **Screensaver** entry in the Omarchy menu. If you say yes, it adds one line to `~/.config/omarchy/extensions/omarchy-menu.jsonc`, so that the entry runs `aerial play`. That command starts the screensaver that is enabled. If you say no, or if no terminal can show the question, the menu does not change. To change it later, run `setup --menu`.

Then open the panel, pick the videos, click **Apply**, and turn on the switch.

## Remove

```bash
~/.config/omarchy/plugins/mcamara.aerial-screensaver/setup --remove
omarchy plugin remove mcamara.aerial-screensaver
rm -rf ~/.local/share/omarchy-aerial ~/.cache/omarchy-aerial ~/.config/omarchy-aerial
```

`setup --remove` must run before `omarchy plugin remove`, because the script is in the plugin folder. It turns Aerial off and gives the idle screensaver back to Omarchy. It also removes the line in the Omarchy menu and the links in `~/.local/bin`.

## Keyboard

In the panel:

| Key | Action |
|-----|--------|
| `j` / `k`, `↓` / `↑` | move between rows |
| `←` / `→` | change the quality or the filter |
| `enter` / `space` | pick the video, or use the current control |
| `e` | turn Aerial on or off |
| `a` | apply |
| `u` | revert |
| `p` | preview |
| `r` | read the state again |
| `tab` | move to the next panel |
| `esc` | close |

A left click on the bar icon opens the panel. A right click starts a preview.

While the screensaver plays:

| Key | Action |
|-----|--------|
| `←` / `→` | show the previous or the next video |
| all other keys, a click, a mouse movement | close the screensaver |

## Command line

```text
aerial status                        Show the picked videos.
aerial state                         Write the full state as JSON. The plugin reads this output.
aerial apply <4k|1080p> [shot...]    Save the quality and the picks. Then start a download in the background.
aerial sync                          Download the picked videos that are not on disk. Delete the videos that are not picked.
aerial prune                         Stop the download. Remove all picks. Delete all videos.
aerial enable | disable              Turn Aerial on or off.
aerial stop                          Close Aerial.
aerial preview                       Start Aerial now. This command also works when Aerial is off.
aerial play                          Start the screensaver that is enabled.
```

## Files

| Path | Contents |
|---|---|
| `~/.config/omarchy-aerial/` | `selection`, `quality`, `enabled` |
| `~/.local/share/omarchy-aerial/videos/` | `<shot>-<quality>.mov` |
| `~/.cache/omarchy-aerial/` | Apple's manifest, `poi.json` (the places for each video), the download progress |

## Development

`tests/aerial.sh` tests the `aerial` command. It uses a temporary home and stub commands. Thus it does not use the network or change your settings.

`omarchy plugin add` makes a git clone of this repository. The shell does not watch a plugin folder through a symlink. Thus, to test a change from a local clone:

1. Commit the change in your local clone.
2. In `~/.config/omarchy/plugins/mcamara.aerial-screensaver`, run `git pull <path to your local clone> main`.
3. Run `omarchy restart shell`. The shell keeps old QML in its cache, also after it reloads a plugin.

After you push to GitHub, `omarchy plugin update mcamara.aerial-screensaver` gets the change.

## Credits

Apple makes the videos, the descriptions of the places, and the times at which each place starts. This plugin only downloads them from Apple's public server and plays them. The [Aerial screensaver for macOS](https://github.com/JohnCoates/Aerial) by John Coates showed that Apple's catalog can work outside tvOS.

## Licence

The code in this repository is MIT. See [LICENSE](LICENSE).

The videos and their descriptions belong to Apple Inc. The MIT licence does not apply to them. Apple does not sponsor or endorse this plugin. Apple TV is a trademark of Apple Inc.
