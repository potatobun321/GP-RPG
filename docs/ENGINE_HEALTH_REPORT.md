# GP-RPG Engine Health Report & Readiness Assessment

*Last audited against `v6.5+` (`feat/plugins`) codebase.*

---

## 1. Resolved Core & Tooling Items
* **Chunked `SpriteBatch` Sizing (`engine/world/tilemap.lua`):** `16×16` chunks with dynamic capacity scaling for 4-layer + sparse sub-tile rendering and quad-based tileset batching.
* **Tileset Manifests & Quads (`engine/core/factory.lua`, `content/tilesets/`):** Added `Factory.loadTileset` and `quad` support so packed tilesets share a single `Image` and `SpriteBatch` per chunk/layer.
* **Unified `Input.bindings` (`engine/core/input.lua`, `engine/core/camera.lua`, `content/plugins/core_rpg.lua`):** Movement (`WASD`/arrows), `interact`, `free_cam`, `temp_zoom`, `cam_fit`, and `cam_*` all route through `Input.bindings`.
* **`core_rpg` Extraction (`content/plugins/core_rpg.lua`, `engine/ecs/systems.lua`, `scenes/game.lua`):** Moved `PlayerInputSystem` (`pre_update`), `TileEffectSystem` (`update`), `UISystem` HP bar (`ui`), and `interact` (`onKeypressed`) into a drop-in plugin; `engine/ecs/systems.lua` now holds only generic engine systems.
* **`InteractionSystem` & `TileEffectSystem` Polish (`content/plugins/core_rpg.lua`):** `InteractionSystem` prioritizes the faced tile, nearest distance, and `z`-compatibility (checking faced tiles before standing tiles); `TileEffectSystem` applies hazards/healing to any `Transform|Health` entity while keeping transitions/footsteps player-only.
* **Plugin Lifecycle & Transitions (`engine/core/plugin_loader.lua`, `engine/core/transition.lua`):** Fixed `pre_update` `dt` forwarding, `PluginLoader.keypressed` consumption propagation, and same-map `scene` link scanning across Layers `1..3`.
* **`z`-Axis & Safe Auto-Save (`scenes/game.lua`, `engine/state/save_manager.lua`, `main.lua`):** `change_map` and `SaveManager` sync `trans.z`; `love.quit()` and `change_map` only auto-save when `Editor.hasUnsavedEdits` is `true`.
* **Map Editor Modularization & UX (`tools/editor/`):** Split `editor.lua` into `editor.lua`, `palette.lua`, `history.lua`, and `popups.lua`; added `DIM`/`SOLO`/`ALL` layer opacity modes, `Set:` tileset filtering, dual-button (`L`/`R`) tile binding, and viewport-clamped palette scrolling.
* **State Serialization & Validation:** `FlagManager`/`AttributeManager` serialize/deserialize hooks, `Validator.validatePlugin`, and uniform `TokenSystem` dispatch are in place.

---

## 2. Remaining Optional / Future Work
* **Full World-State Persistence (`engine/state/save_manager.lua`):** Currently persists current map, player position (`x, y, z`) + `Health`, `FlagManager`, and `AttributeManager`; non-player entity positions/flags are not serialized yet.
* **RPG Gameplay Pack (`stufftodo/TODO.md`):** Combat, enemy AI, inventory, and quests are not implemented yet and should be built as plugins on top of `core_rpg`.
* **Public Alpha Packaging (`conf.lua`, `main.lua`):** Set `t.console = false` and replace direct `escape` → `love.event.quit()` before distributing standalone builds.
* **Expanded Headless Tests (`tests/run.lua`):** 31/31 unit tests pass; adding `love.*` mocks for `MovementSystem`, `SaveManager`, and `Camera` would further increase coverage.

---

## 3. Readiness Assessment
* **Core Engine Stability:** **Strong.** Hybrid `Tilemap` + cached `Registry` + `LayerStack` + `PluginLoader` + split `Editor` tooling are clean, decoupled, and verified (`31/31` tests passing).
