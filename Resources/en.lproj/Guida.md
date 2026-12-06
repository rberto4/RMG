## How it works
RMG runs Windows programs directly on your Mac, with no virtual machines. Two things to know:
- **Container**: a small "Windows PC" with its own C: drive. You install a launcher and its games in it.
- **Game**: a library entry that points to the game’s executable inside a container.

To see the first-launch tour again: **Help → Welcome to RMG**.

## One container per launcher
Create a container for each launcher (one for Steam, one for Epic) and install all of that launcher’s games in it. The launcher is installed and updated once, and problems in one container don’t affect the others.
- A game without a launcher can have a container of its own.
- Before experimenting you can duplicate a container (Containers → Duplicate).

## Choosing graphics
Graphics translate DirectX to Metal. Pick it in “Graphics” in the container settings; a game can use a different one with “Custom settings”.
- **D3DMetal** (default): DirectX 11 and 12. The best for recent games.
- **DXVK**: DirectX 9, 10 and 11 via Vulkan. For older games, installers and many launchers with a web interface (they use Direct3D 10, which D3DMetal lacks).
- **DXMT**: DirectX 10 and 11 directly on Metal. Experimental alternative.
- **WineD3D**: slow but compatible, last resort.

A combination that often works: **container on DXVK** (so the launcher starts) and **game on D3DMetal** with custom settings. A game started from its page uses its own graphics even when it goes through the launcher.

## Installing a launcher or a game
The easiest way is **Containers → Guided Setup**: pick the launcher (Steam, Epic Games, GOG Galaxy, EA app, Ubisoft Connect, Battle.net, Rockstar Games, Amazon Games) and RMG creates the container, downloads the setup from the official site and runs it. Follow the installation; when it’s done, “Start” opens the launcher directly. You can also use the + button, or in an existing container the arrow next to “Start” → “Install a Launcher”. Origin no longer exists: the EA app replaces it.

For other programs use “Add Game” → “Install from a setup”, or Containers → “Run a Program…”.
- Installers always run with DXVK, even if the container uses D3DMetal. Afterwards the container stays as it was.
- RMG keeps a copy of setups (up to 2 GB) so you can run them again with “Reinstall”.
- Some launchers show a black window for a few seconds at first: wait before closing it.

## Games added automatically
Games you install with **Steam, Epic Games, GOG Galaxy and Rockstar Games** appear in the library automatically, with cover and background (outside Steam, art comes from SteamGridDB if you have an API key). RMG checks containers at launch, when you switch back to RMG and every minute, so also when a download finishes. Games you remove from the library aren’t added back (you can always add them by hand). Turn this off in **Settings → General**.

Epic games start through the Epic launcher, like Steam games. GOG games start directly; Rockstar games from their “Play…” program, which opens the launcher.

Steam games only start through Steam: with “Play” RMG has Steam launch them, opening it if needed. Game arguments are passed to Steam.

If the game uses Easy Anti-Cheat (an `EasyAntiCheat` folder next to the game), Steam would start the anti-cheat, which doesn’t work on Mac. RMG opens Steam and tries to start the game directly without it: if that works, you play offline. Some games check that they were started with the anti-cheat and ask Steam to restart them: then the anti-cheat error appears and the game can’t be played on Mac.

## Games that start from a launcher
When adding the game, choose the executable in the **game folder** that starts it (often called “Play…” or “Launcher”). It usually opens a small launcher and then the game.
- RMG considers the game running while a program from its folder is running, so play time is right even if the first executable quits immediately.
- If the game doesn’t start on its own, start the launcher first (add it to the library too) and launch the game from there.

## The game quits right away
If a game quits within a few seconds, its page shows the log errors and likely causes.
- If “Use DXVK” or “Use D3DMetal” appears, press it and try again: RMG recognized the right graphics from the log.
- Turn on “Diagnostic Mode” (settings → Advanced) for a more detailed log, then try again and open the log.
- MetalFX is experimental: if it’s on and the game quits right away, turn it off (settings → Advanced).

## The launcher stays white or black
For a few seconds that’s normal. If it stays that way:
- switch the container to DXVK (many launchers use Direct3D 10);
- many Chromium-based launchers accept arguments that turn off interface acceleration (e.g. `-cef-disable-gpu -cef-disable-gpu-compositing`). Add the launcher to the library and enter them in “Launch arguments”.

## Running a program again
In the container, “Start …” runs the last program again. The arrow next to it shows other recent ones and “Choose a Program…” to open a new one.

## A launcher stops starting after an update
Open the container and, in “Saved Setups”, press “Reinstall” on the launcher setup: it reinstalls over the broken version without touching games. If the setup isn’t listed, run it once with “Run a Program…” and RMG keeps it.

## Anti-cheat
RMG recognizes anti-cheats from their files and tells you on the game page.
- **Kernel-level** (Vanguard, Ricochet, EA Javelin, FACEIT…): the game can’t run on Mac.
- **BattlEye and Easy Anti-Cheat**: online play is almost always blocked. Single player works if the anti-cheat can be turned off, usually in the launcher settings or with a launch argument from the developer. For Steam games with Easy Anti-Cheat RMG tries this automatically (see “Games added automatically”).

## In-game graphics settings
If the game lets you choose between **DirectX 12** and **Vulkan**, choose DirectX 12: with D3DMetal it goes straight to Metal, while Vulkan goes through MoltenVK and is slower.
- If the game already starts in Vulkan and crashes before the menu, change the option in its settings file. It’s usually in Documents on the C: drive (Containers → C: Drive → users → your name → Documents).

## Controllers
Xbox, PlayStation (DualShock 4, DualSense) and Switch Pro controllers work out of the box: games see them as an Xbox controller, with the right buttons on screen.

Other controllers (e.g. a PS2 pad with a USB adapter or a generic pad) are set up once in **Settings → Controllers**: press “Set Up…” and then the buttons RMG asks for. If the pad has an “Analog” button, turn it on first. The setup applies to every container. If a container is already running (e.g. Steam), quit and reopen it.

To test buttons and sticks inside Windows: container page → **Controller**.

### Big Picture
Big Picture is full-screen RMG for the TV and the couch: a large background of the selected game, rows of covers (“Continue Playing”, “All Games”, “Launchers”) and text you can read from a distance.
- Open it with **Start** (Menu on Xbox, Options on PlayStation), with the TV button in the library or with **⇧⌘B**. Select and the center button are left to macOS, which uses them for Apple Games and the Game Mode menu.
- The top-right corner shows the Mac’s battery and, if the controller reports it, the controller’s too.
- **D-pad / stick**: move between covers and rows (also **LB / RB**). **A / ✕** opens the game page, then **A / ✕** again to play; **X / □** plays right away. On launchers **A / ✕** opens the launcher.
- **B / ○** (or **Start** again) goes back and leaves Big Picture. The keyboard works too: arrows, Return, Space and Esc.
- When you quit the game, RMG returns to Big Picture.

**Playing on the TV.** macOS doesn’t let apps start AirPlay on their own, so you connect the TV from the Mac: Control Center → **Screen Mirroring** → choose the TV or AirPlay device. When mirroring, Big Picture appears on the TV right away. If you use the TV as a separate display (or an HDMI cable), RMG lets you know and **Y / △** moves Big Picture to the other display; when you leave, the window goes back where it was. With no other display, **Y / △** shows these steps and opens Settings → Displays. AirPlay adds a little lag: for fast-paced games a cable is better.

### Using RMG with a controller
With RMG in front, press any button: the selection appears and, at the bottom, the button legend (with the Xbox or PlayStation symbols of your controller).
- **LB / RB** (L1 / R1): switch between Library, Containers, Guide and Settings. **Start / Options**: Big Picture.
- **Library**: use the D-pad or left stick to move between the featured game, “Continue Playing” and the grid. **A / ✕** plays, **Y / △** opens the game page, **X / □** shows one container at a time, **B / ○** goes back to all.
- **Containers**: **A / ✕** starts the container’s launcher (or opens its page), **Y / △** opens the page. On the page choose “Start”, “Quit All” or the Windows tools; **B / ○** goes back. On Guided Setup launchers **A / ✕** starts the installation.
- **Guide**: up and down through sections. **Settings**: up and down to scroll; options are changed with the mouse.
- When you quit the game, RMG comes back to the front. Touching the mouse hides the selection.

## Performance
- Keep the RMG Library on a fast APFS disk (internal, Thunderbolt or 10 Gb/s USB 3.1).
- “Advertise AVX” (in Advanced) is needed by many recent games: leave it on.
- “Show FPS” shows FPS and GPU usage: useful to see whether graphics is the bottleneck.
- “Retina Mode” is sharper but much heavier: leave it off for demanding games.

## Containers on different disks
You can keep some containers on the Mac and others on an external SSD.
- In Settings → “Other Disks for Containers” add the other disk (APFS), or “Also Use This Mac”.
- Open a container and choose **Move To…**. RMG copies the container, checks the copy and only then asks whether to move the original to the Trash. Games stay in the library.
- With a disk disconnected, its containers and games stay visible as “Disk not connected” and come back as soon as you reconnect it.
- Games in Mac containers work without the SSD, even if the RMG Library is on it: play time and new games are kept on the Mac and copied back as soon as you reconnect the SSD.

## Updating D3DMetal
When Apple releases a new Game Porting Toolkit, download the DMG and choose Settings → Advanced → “Update from Game Porting Toolkit…”. RMG saves the current version and “Restore” takes you back.
