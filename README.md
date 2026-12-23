# Dicey

A lightweight roll window for World of Warcraft 3.3.5a (WotLK). When the raid leader, an assist or the master looter posts an item link, Dicey opens a window, tracks `/roll` results and announces the winner.

## Features

- Opens automatically when an item link is posted in raid, party, or raid warning chat by the leader, an assist or the master looter
- Tracks `1-100` rolls live, ranked highest first (ties go to the earlier roll)
- 30-second countdown with automatic "10 seconds" and "5 seconds left" callouts
- Announces the winner (or "Nobody rolled") to the raid or party when the roll ends
- Keeps a short history of the last 5 rolls
- Skins itself to match ElvUI when it is installed

## Installation

1. Download or clone this repository.
2. Place the `Dicey` folder in `World of Warcraft/Interface/AddOns/`.
3. Restart the game, or reload the UI.

## Usage

The window opens by itself when an authorized player posts an item link. Press **Roll** to roll for the item. Only the player who started the roll auto-announces, so the raid isn't spammed. Other players' windows close 5 seconds after the roll ends.

| Command | Description |
| --- | --- |
| `/dicey` | Show or hide the window |
| `/dicey roll [item link]` | Start a roll for an item (leader, assist or master looter only) |
| `/droll [item link]` | Shortcut for `/dicey roll` |
| `/dicey debug` | Open a fake roll with 8 fake rollers, for testing |

> [!NOTE]
> Everyone in the group needs Dicey installed to see the window. Rolls themselves are the standard in-game `/roll`.

## Configuration

There are no options. The roll length, row count and history size are constants at the top of `Dicey.lua`. History is stored in the `DiceyDB` saved variable.

## License

[MIT](LICENSE)
