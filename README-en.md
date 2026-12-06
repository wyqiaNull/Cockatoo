# Cockatoo

[中文](README.md) | English

Cockatoo is a desktop pet for macOS. Guide this sulphur-crested cockatoo along the top edge of a window, or glide from one window to another. When it stops for a break, it may raise its crest at you.

![Cockatoo raising its crest, walking, and flying](assets/motion.gif)

## Getting started

You'll need macOS 14 or later and the Xcode Command Line Tools with Swift 6 or later. Download the project, open Terminal, and run this command from the project root.

```sh
./scripts/build-app.sh && open .build/Cockatoo.app
```

## Controls

Cockatoo appears at the bottom center of the screen that contains your pointer. **Click the bird first** to control it with the keyboard.

- Press `A` to move left or `D` to move right.
- Tap the space bar to jump, hold it to fly up, and release it to descend slowly. While airborne, press `A` or `D` to glide and land on the top edge of a window.
- Press `Esc` or click another app to stop controlling Cockatoo.

Click the bird icon in the menu bar to hide, show, or quit Cockatoo.
