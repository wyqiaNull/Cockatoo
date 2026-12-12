# Cockatoo

[中文](README.md) | English

Cockatoo is a desktop pet for macOS. Guide this sulphur-crested cockatoo along the top edge of a window, or glide from one window to another. When it stops for a break, it may raise its crest at you.

![Cockatoo raising its crest, walking, and flying](assets/motion.gif)

## Download and install

[Download Cockatoo v0.1.0 (ZIP)](https://github.com/wyqiaNull/Cockatoo/releases/download/v0.1.0/Cockatoo-v0.1.0-macOS-arm64.zip) for Macs with Apple silicon running macOS 14 or later. Unzip the download, drag `Cockatoo.app` into Applications, and double-click it.

This version has not been notarized by Apple. If macOS says Apple could not verify `Cockatoo.app` the first time you open it, confirm that you downloaded it from this project's release page, then follow these steps.

1. Click **Done** in the alert.
2. Open **System Settings → Privacy & Security**, scroll down to the message about `Cockatoo.app`, and click **Open Anyway**.
3. Follow the prompt to confirm and open the app.

## Build from source

You'll need macOS 14 or later and the Xcode Command Line Tools with Swift 6 or later. Download the project, open Terminal, and run this command from the project root.

```sh
./scripts/build-app.sh && open .build/Cockatoo.app
```

## Controls

When Cockatoo starts, the bird appears at the bottom center of the screen containing your pointer. You can use the keyboard right away.

- Press `A` to move left or `D` to move right.
- Tap the space bar to jump, hold it to fly up, and release it to descend slowly. While airborne, press `A` or `D` to glide onto a window edge or the Dock.
- Press `S` on the top or bottom edge of a window or the Dock to drop through it. Hold `A` or `D` to glide in that direction, or release both to descend straight down. Pressing `S` on the ground keeps you there.
- Hold `Shift` to move at 1.5 times the current horizontal and vertical speeds. Release it to return to normal speed.
- Press `Esc` or click another app to stop controlling Cockatoo. Click the bird or reopen Cockatoo to resume.
- Click and hold the bird to drag it. Release it in midair and it will descend gently from that spot.
- Right-click the bird and choose 设置 (Settings) to adjust its horizontal, ascent, and descent speeds, or 退出 (Quit) to close Cockatoo. Speed changes take effect immediately and are saved for the next launch.

Click the bird icon in the menu bar to hide, show, or quit Cockatoo. Reopening Cockatoo while the bird is hidden shows it and restores keyboard control.

Cockatoo.app saves flight speeds in `~/Library/Preferences/dev.cockatoo.prototype.json`. The first launch after an update carries over speeds saved by the previous version.
