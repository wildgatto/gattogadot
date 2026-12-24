# Application State & Recent Changes

## Active Focus
- **Milestone 1 Complete**: Mod-first OASIS-scale core architecture, `WorldHost`, Borderlands 4 player mobility, seeded `SectorGenerator`, and **Nexus Sector Uplink** travel UI.

## Recent Changes (Newest First)
- 2026-12-24: Completed Milestone 1:
  - Moved woodland cat prototype into `prototypes/cat_sandbox/` with updated `ext_resource` paths.
  - Created `core/{autoloads,player,world,combat,ui,interactables}/` and `packs/base_campaign/{maps,biomes}/`.
  - Added autoload singletons `SignalBus`, `ContentRegistry`, and `ModLoader` in `project.godot` (preserving `_mcp_game_helper`).
  - Added `fire`, `alt_fire`, `reload`, `dash` (`Q`/`Ctrl`), `grapple` (`F`), `ordnance` (`G`), `repkit` (`H`), and `weapon_wheel` (`Tab`) input actions.
  - Created `MapDefinition`, `BiomeProfile`, `SectorGenerator`, `corp_wasteland.tres`, `cryo_server_tundra.tres`, `test_yard.tscn`, and `packs/base_campaign/manifest.json`.
  - Refactored `scenes/main.tscn` & `scripts/main.gd` into thin `WorldHost` with `WorldContainer`.
  - Upgraded `scripts/player.gd` with double jump, air-dash, glide-pack, grapple hook, and Ordnance/Repkit cooldown stubs.
  - Upgraded `scripts/interactable_object.gd` (`object_id`, `tags`, `SignalBus.objective_event`, `opens_nexus_terminal`).
  - Upgraded `scenes/hud.tscn` & `scripts/hud.gd` with Sector/Seed display, ability cooldown bar, Compliance Override log feed, and Nexus Sector Uplink travel overlay.
- 2026-12-01: Initialized repository with AGENTS.md, HANDOFF.md, and STATE.md.
