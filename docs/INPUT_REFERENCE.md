# Input Reference Guide

Keybindings and control schemes for **GP-RPG (`v6.5+`)**. Gameplay and camera bindings are configurable via `Input.bindings` in `engine/core/input.lua`.

## 1. Gameplay Controls
* **WASD / Arrow Keys:** Move the player character (`move_left`, `move_right`, `move_up`, `move_down`).
* **E:** Interact with faced NPCs or tiles (`interact`).
* **Space:** Jump / wall-vault when the `parkour` plugin is active.
* **Shift + Z:** Temporary Zoom override (`temp_zoom`).
* **Shift + F:** Toggle Free Camera debug mode (`free_cam`); pan with **Arrow Keys** (`cam_left`, `cam_right`, `cam_up`, `cam_down`).

## 2. Global System Controls
* **`** or **~** or **F1:** Toggle the Developer Console.
* **F3:** Toggle the Debug Overlay (top-right dev HUD, Z-axis visualizer, sim pause/step/scale, and overlay toggles).
* **Shift + F3:** Toggle Interactive Debug Inspector (click any tile or entity in-world to inspect).
* **[ / ]:** Nudge player `z` height down/up by `8px` when Debug Overlay is active.
* **F11:** Toggle Fullscreen.

## 3. Map Editor Controls (`edit` in Console)
* **Left-Click (Palette):** Bind tile to Left-Click (`L`).
* **Right-Click (Palette):** Bind tile to Right-Click (`R`, defaults to `void` / erase).
* **Left-Click / Right-Click (Canvas):** Paint bound `L` / `R` tile (or place/remove entities in `ENTITY` mode).
* **L1–L4 / SUB:** Switch active layer (`1–4`) or toggle `16×16` sub-tile mode.
* **Set: / DIM|SOLO|ALL:** Filter palette by tileset manifest and switch inactive-layer opacity (`DIM`, `SOLO`, or `ALL`).
* **Mouse Wheel:** Zoom canvas (or scroll palette when hovering the right panel).
* **Middle Mouse Button (Drag) or Space + Left-Click (Drag):** Pan the map canvas.
* **0 (Zero):** Fit-to-Screen (`cam_fit`).

## 4. Console Controls (`~` / `F1`)
While the console is open, gameplay input is suspended.
* **Up / Down Arrows:** Cycle command history.
* **Tab:** Autocomplete commands.
* **Enter:** Execute command.
