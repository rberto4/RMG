<p align="center">
  <img src="docs/icon.png" width="140" alt="RMG icon">
</p>

<h1 align="center">RMG</h1>

<p align="center">
  <b>Your Windows games, on your Mac.</b><br>
  A native game library for macOS — no terminal, no setup.
</p>

<p align="center">
  <img alt="macOS 27+" src="https://img.shields.io/badge/macOS-27%2B-8e44ad">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-required-8e44ad">
  <img alt="MIT" src="https://img.shields.io/badge/license-MIT-blue">
  <img alt="Status" src="https://img.shields.io/badge/status-pre--release-lightgrey">
</p>

<p align="center">
  <img src="docs/screenshots/libreria.png" width="860" alt="RMG library">
</p>

## Features

- **One library.** Covers, artwork, play time and “Continue Playing”, in a familiar Apple-style interface.
- **Launchers in one click.** Steam, Epic Games, GOG Galaxy, EA app, Ubisoft Connect, Battle.net, Rockstar and Amazon Games: RMG downloads, installs and opens them for you.
- **Games appear on their own.** Install with Steam, Epic Games, GOG Galaxy or Rockstar and the game shows up in your library, cover art included.
- **Containers.** Each launcher lives in its own isolated Windows environment, on your Mac or on an external SSD.
- **The right graphics, automatically.** D3DMetal for modern DirectX 11/12 games, DXVK and DXMT for older ones and launchers. Switch per game, instantly.
- **Fixes, not error codes.** When a game quits, RMG reads the log and offers a one-click fix. Anti-cheat is detected and explained up front.
- **Controllers.** Xbox, PlayStation and Switch pads just work; anything else is set up once. Browse and launch from the couch.
- **Big Picture.** A full-screen, controller-first mode for the TV: big artwork, rows of covers, one button to play. Mirror to an AirPlay TV, or send it to another display with one button.
- **Safe by design.** Nothing is deleted without your confirmation, and everything goes to the Trash.
- **Speaks your language.** English, Italiano, Español and Français.

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/container.png" alt="Containers and guided setup"></td>
    <td width="50%"><img src="docs/screenshots/container-dettaglio.png" alt="Container details"></td>
  </tr>
</table>

## Requirements

- Apple Silicon Mac with **macOS 27** or later
- **Rosetta 2** (RMG offers to install it)
- [Sikarugir](https://github.com/Sikarugir-App/Sikarugir), once — RMG copies its Windows components on first launch:
  ```bash
  brew install --cask Sikarugir-App/sikarugir/sikarugir
  ```

## Install

Download the DMG from [Releases](../../releases) and drag RMG to Applications.

RMG isn’t notarized yet: on first launch open **System Settings → Privacy & Security** and click **Open Anyway**.

### Build from source

Only the Command Line Tools are needed — no Xcode.

```bash
git clone https://github.com/rberto4/RMG.git && cd RMG
./make-app.sh    # builds and installs ~/Applications/RMG.app
```

Technical notes: [docs/ARCHITETTURA.md](docs/ARCHITETTURA.md).

## Known limitations

- Games with **kernel-level anti-cheat** (Vanguard, Ricochet, FACEIT…) can’t run. Online play with BattlEye or Easy Anti-Cheat is usually blocked.
- RMG runs Intel builds of Windows games through Rosetta 2.

## Roadmap

- [ ] Clone a container with just its launcher (one sign-in, multiple disks)
- [ ] Install a program into several containers at once
- [ ] Controller Guide-button panel and battery level
- [ ] iCloud save backup
- [ ] Shortcuts, widgets and menu bar
- [ ] Signed and notarized 0.1 release

## Credits

Built on [Wine](https://www.winehq.org), [Sikarugir](https://github.com/Sikarugir-App/Sikarugir), Apple’s [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/), [DXVK](https://github.com/doitsujin/dxvk), [MoltenVK](https://github.com/KhronosGroup/MoltenVK), [DXMT](https://github.com/3Shain/dxmt) and [SteamGridDB](https://www.steamgriddb.com).

RMG is not affiliated with Apple, Valve, Epic Games or any of the projects above, and doesn’t distribute or modify games.

[MIT License](LICENSE). Third-party components keep their own licenses.
