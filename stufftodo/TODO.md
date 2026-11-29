# GP-RPG Next Steps

## Fixes
- [x] **Uniform `TokenSystem` dispatch:** Replaced hardcoded `elseif` branches in `engine/ecs/systems.lua` with table-driven lookup (`PluginLoader.tokens` + `PresetLoader.activePreset.Tokens`), `Prefix_Arg` + structured table args, and `execute(entityId, ctx, args)`.
- [x] **Plugin validation & collision checks:** Added `Validator.validatePlugin` in `engine/core/validator.lua` and collision warnings for `tokens`, `composites`, and `tiles` in `engine/core/plugin_loader.lua`.
- [x] **Decouple hardcoded inputs:** Moved `E` interact, `Shift+F` freecam, and `Shift+Z` zoom to action bindings in `engine/core/input.lua` + `Camera.setTempZoom` in `engine/core/camera.lua`, wired from `scenes/game.lua`.
- [x] **Chunk `SpriteBatch` sizing:** Already chunked at `CHUNK_SIZE * CHUNK_SIZE` (256) in `engine/world/tilemap.lua` (only needs dynamic scaling when 4-layer / sub-tiling is added).
- [x] **Save/load teleport guard:** Already handled in `engine/state/save_manager.lua` (`Context.lastTeleportTile` is recomputed on load).
- [x] **Fix test runner paths & add tests:** Updated `tests/run.lua` require paths and added unit tests for `Validator`, `TokenSystem`, `LayerStack`, and `PluginLoader`.

## Main Features
- [x] **4-Layer Tilemap:** Supported 4 layers (`1..4`, with `layer = 1` default) in `engine/world/tilemap.lua`, `saveMap`/`loadMap`, `scenes/game.lua` (layers `1..3` under entities, layer `4` overhead), and `tools/editor/editor.lua` (`L1`–`L4` selector + layer-aware undo/redo).
- [x] **Sparse Sub-Tiling:** Added `setSubTile`/`getSubTileData` (`16×16` min sub-tiles inside `16..128` base tiles), sparse `subTiles` storage & `saveMap`/`loadMap` serialization, dynamic chunk `SpriteBatch` sizing, and sub-cell collision in `Tilemap:isSolidPixel`.
- [x] **`z`-Axis Visuals:** Offset entity draw `y` by `Transform.z` (`t.y - z`) and added scaled ground shadows in `Systems.RenderSystem` (`engine/ecs/systems.lua`).
- [x] **Plugin System Registration & Pack Manifest:** Added `systems` (`phase = "update"|"draw"|"ui"`, `priority`) + `PluginLoader.runSystems` and `loadAll(filterList)` in `engine/core/plugin_loader.lua`, created `content/pack.lua`, and wired `main.lua` + `scenes/game.lua`.

## Plugin Ideas
- [x] **Parkour (`parkour.lua`):** Built `content/plugins/parkour.lua` with `z`-axis gravity, jumping (`SPACE`), coyote time, wall-vaulting, dust particles, and a `plugin.run parkour` test course.
- **`core_rpg` Extraction:** Move RPG-specific systems (`PlayerInputSystem`, `MovementSystem`, `TileEffectSystem`, HP bar `UISystem`) into a standalone RPG plugin pack.
- **RPG Gameplay Pack:** Turn-based or action combat, enemy AI, inventory, and quest tracking on top of `FlagManager` / `AttributeManager`.
- **Game Feel / Juice Pack:** Squash-and-stretch on jump/land, landing dust particles, hitstop, and screen shake using existing `Camera` and `Audio` hooks.
