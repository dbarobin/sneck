<div align="center">

<img src="assets/logo/sneck.svg" width="112" alt="">

# Sneck

**Your Mac's settings, one click away.**

[Download](#install) · [Sponsor](https://github.com/sponsors/dbarobin) · [Donate](https://ko-fi.com/robinwen) · [简体中文](README_cn.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/panel-en-dark.png">
  <img src="assets/screenshots/panel-en-light.png" width="330" alt="Sneck's panel: eight switches, with Keep Awake turned on">
</picture>

</div>

Sneck puts 29 switches in your menu bar: keep the Mac awake, connect your headphones, hide the desktop icons, clean the screen. Show the ones you use, in the order you like, and give them keyboard shortcuts. It is free, open source and native.

A *sneck* is a door latch: it is either up or down, and it clicks.

## Switches

| | |
|---|---|
| **Appearance** | Dark Mode · Hide Desktop Icons · Hide Widgets · Stage Manager · Show Hidden Files · Hide Windows · Hide Dock · Hide Menu Bar |
| **Display and power** | Keep Awake · True Tone · Night Shift · Display Sleep · Screen Saver · Screen Resolution · Low Power Mode · Energy Mode · Charging Protection |
| **Devices** | Headphones Connect · Mute Microphone · Play Music · Reverse Scrolling · Do Not Disturb |
| **Maintenance** | Lock Screen · Screen Clean · Lock Keyboard · Empty Trash · Empty Pasteboard · Eject Disk · Xcode Cache Clean |

The switches show what macOS reports. If you change a setting elsewhere, Sneck follows. What your Mac does not support is greyed out, with the reason.

## Install

Sneck needs macOS 14 or later and runs on Apple silicon and Intel. Download `Sneck-x.y.z.dmg` from the [latest release](https://github.com/dbarobin/sneck/releases/latest), or use Homebrew:

```sh
brew tap dbarobin/sneck https://github.com/dbarobin/sneck
brew install --cask dbarobin/sneck/sneck
```

**First launch.** Sneck is not yet signed with a paid developer certificate, so macOS may stop it once. Open System Settings → Privacy & Security and choose **Open Anyway**.

**No icon in the menu bar?** macOS hides icons when the menu bar is full. Open Sneck again to get to its settings, and remove other icons to make room.

## Permissions

Sneck asks only when you first use a switch that needs one.

| Permission | Used by |
|---|---|
| Accessibility, called *System & App Protection Override* from macOS 27.3 | Screen Clean, Lock Keyboard |
| Automation | Empty Trash (Finder), Play Music (Music or Spotify) |
| Bluetooth | Headphones Connect |
| Your password, once | Low Power Mode, Energy Mode, and staying awake with the lid closed |

The password installs a small helper, because macOS lets only an administrator change these settings. The helper can set the energy mode and lid sleep, nothing else. You can remove it in Preferences → General.

Until Sneck has a developer certificate, macOS treats every update as a new app. After an update you may have to grant these permissions again.

Sneck has no account and no tracking. Its only network request is **Check for Updates**, when you click it.

## Good to know

- **Do Not Disturb** needs a shortcut that you create once in the Shortcuts app, since macOS does not let other apps change Focus. Choose Do Not Disturb in Customize for the steps.
- **Charging Protection** uses the charge limit built into macOS 26.4 and later, on Apple silicon, from 80 to 95%.
- **Screen Clean and Lock Keyboard** end when you hold esc for 3 seconds, or after 5 minutes. They cannot block the power button or Touch ID.
- **Show Hidden Files** restarts Finder.
- **Tested on** macOS 27.3 with Apple silicon. Older systems and Intel Macs have had automated tests at most, so [reports are welcome](https://github.com/dbarobin/sneck/issues).

## Contributing

Found a bug or missing a switch? [Open an issue](https://github.com/dbarobin/sneck/issues). To build Sneck yourself or add a switch, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Support

If Sneck saves you some trips to System Settings, you can [sponsor me on GitHub](https://github.com/sponsors/dbarobin) or [buy me a coffee on Ko-fi](https://ko-fi.com/robinwen).

## License

[MIT](LICENSE). Sneck is inspired by [One Switch](https://fireball.studio/oneswitch) and not affiliated with it.
