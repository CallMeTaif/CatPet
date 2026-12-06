# CatPet 🐾

Two little pixel-art cats that live on the bottom of your Mac's screen, drawn after my two real cats:

- **Eva**: fluffy white long-hair with a grey tabby patch on the head and back, peach patches and hazel eyes
- **Enel**: extra-fluffy lynx-point Himalayan with a cream coat, smoky grey sides, a grey face, ears and legs, and blue eyes

![sprites](eva_sheet.png) ![sprites](enel_sheet.png)

They walk and run along the top of the Dock, jump, sit, nap (Enel naps more), stretch after waking up, play with their paws, chase your mouse cursor, and visit each other to play or nap together. They float above your windows, have no visible window, and don't get in the way of your work.

- **Click a cat**: a heart pops up and it hops or plays. Click a sleeping cat to wake it up.
- **Drag a cat**: pick it up, move it, and throw it. It lands on its feet.
- **🐾 in the menu bar**: call the cats to the mouse, nap time, hide/show, start at login on/off, quit.

## Build and run

Needs macOS 12 or newer and Apple's Command Line Tools (`xcode-select --install`), or Xcode.

```bash
./build.sh install
```

This builds the app, copies it to `/Applications` and starts it. On first run it turns on **Start when I log in** (macOS 13+), so Eva and Enel are always on your desktop, even after a restart. You can switch that off from the 🐾 menu. Their window floats on every desktop Space and over full-screen apps.

To only build and try it without installing: `./build.sh` then `open CatPet.app`.

## Changing the cats

- Names: edit `CAT_NAMES` at the top of `Sources/main.swift`. Size: change `SCALE`.
- Sprites are in `sprites/` as `<cat>_<animation>_<frame>.png` (40×30 pixels, facing right). They were drawn by `make_sprites.py` (`python3 make_sprites.py sprites`). You can replace them with your own frames, for example cut from an AI-made sprite sheet, as long as the names and size match.
