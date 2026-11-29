# GP-RPG Session Handoff

## Project
* **Repo:** `d:\FILES\Dev\GP-RPG6A8\GP-RPGV6.5` (Lua + LÖVE 2D RPG & plugin engine)
* **Test suite:** `lua tests/run.lua` (**32/32 passing**)

---

## What Was Just Completed
1. **Unified `Input.bindings`:**
   * `CoreRPG.PlayerInputSystem`, `Camera` (`cam_fit`, `cam_left/right/up/down`), and `scenes/game.lua` all route through `engine/core/input.lua`.
2. **Tileset Manifests & Quad Rendering:**
   * `engine/core/factory.lua` supports `quad` (`col`/`row`/`spacing`/`margin` or pixel rect) and auto-loads `content/tilesets/*.lua`.
   * `engine/world/tilemap.lua` batches `_quad` tiles per tileset texture per `16×16` chunk.
   * **Sprout Lands** starter PNGs copied to `content/assets/sprout_lands/` with 5 manifests (`sprout_grass`, `sprout_hills`, `sprout_fences`, `sprout_water`, `sprout_props` — 44 tiles).
   * `content/maps/` reset to a clean `map1.json` (`30×30` starter room) + `template.json`; default fallback NPC spawn disabled in `scenes/game.lua`.
3. **Core RPG Plugin Extraction & Fixes:**
   * Extracted `PlayerInputSystem` (`pre_update`), `TileEffectSystem` (`update`), `UISystem` HP bar (`ui`), and `interact` (`onKeypressed`) into `content/plugins/core_rpg.lua`.
   * `InteractionSystem` prioritizes faced tile → nearest distance → compatible `z`, and checks faced tiles before standing tiles.
   * Fixed `PluginLoader.loadAll` (`pre_update` reset), `PluginLoader.runSystems` (`dt` passed to `pre_update`), `PluginLoader.keypressed` consumption, and `Transition.findReturnTile` (scans Layers `1..3`).
   * Gated map auto-save (`love.quit()` and `change_map`) on `Editor.hasUnsavedEdits`.
4. **Map Editor Split & UX:**
   * Split `tools/editor/editor.lua` into `editor.lua`, `palette.lua`, `history.lua`, and `popups.lua`.
   * Added `DIM`/`SOLO`/`ALL` layer opacity (`Tilemap:draw(..., layerAlphas)`), `Set:` tileset filter, dual-button (`L`/`R`) tile binding, and viewport-clamped palette scrolling.
5. **Developer Console & Docs:**
   * Upgraded `engine/core/console.lua` (`print()` logging, table formatting, `\n` splitting + word wrap, `scrollOffset` reset, `Tab`-cycling autocomplete, `tileset.list`, `tp.gx.gy[.z]`, safe `%q` command rewriting, `hasUnsavedEdits` + camera sync on `loadmap`/`newmap`).
   * Updated `docs/ENGINE_HEALTH_REPORT.md` and `docs/INPUT_REFERENCE.md`.
6. **Piskel MCP Setup:**
   * Cloned and built `yafeiaa/piskel-mcp-server` at `C:\Users\GIGA\Tools\piskel-mcp-server\dist\index.js` and registered `"piskel"` in `C:\Users\GIGA\.gemini\config\mcp_config.json`.

---

## Next Goal (Pick Up Here)
1. **Use the `piskel` MCP** to design and export a custom `16×16` redstone spritesheet (`content/assets/redstone/redstone.png`) with off/on states for:
   * `rs_lever`, `rs_plate`, `rs_torch` (inverter), `rs_repeater`, `rs_lamp`, `rs_gate` (and optional `rs_wire` nodes).
2. **Create `content/tilesets/redstone.lua`** manifest referencing the exported spritesheet.
3. **Build `content/plugins/redstone.lua`** using:
   * Fixed-rate logic ticks (`10 Hz` / `0.1s` accumulator) with double-buffered `prevPower` → `nextPower` (`0..15`).
   * Static tiles in `Tilemap` + glowing wire/power overlays in `onDraw` (only calling `world:setTile` when mechanical outputs like `rs_gate` open/close).
   * `E` interaction to flip `rs_lever` and entity-position detection for `rs_plate`.
