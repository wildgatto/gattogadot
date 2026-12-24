# GattoGadot — OASIS-Scale Mod-First Looter-Shooter Platform

An open-source Godot 4.7 (`Forward Plus`) looter-shooter platform inspired by **Borderlands 4**, built around a decoupled mod-first core where the official base campaign (`res://packs/base_campaign/`) loads through the exact same pipeline as community packs (`user://mods/*.pck` / `.zip`).

## Project Structure
- `core/autoloads/` — `SignalBus`, `ContentRegistry`, and `ModLoader`.
- `core/world/` — `MapDefinition`, `BiomeProfile`, and deterministic `SectorGenerator` (`FastNoiseLite` terrain + `MultiMeshInstance3D` props + grapple towers + return terminal).
- `core/player/`, `core/combat/`, `core/ui/`, `core/interactables/` — Reserved core module directories.
- `packs/base_campaign/` — Official campaign pack (`manifest.json`, `maps/test_yard.tscn`, `biomes/corp_wasteland.tres`, `biomes/cryo_server_tundra.tres`).
- `prototypes/cat_sandbox/` — Archived woodland cat prototype (`cat_path_scene.tscn`, `cat.tscn`, `cat.gd`, `cat_path_scene.gd`).
- `scenes/main.tscn` & `scripts/main.gd` — Thin **WorldHost** mounting maps/sectors into `WorldContainer`.
- `scripts/player.gd` — Borderlands-4-style FPS controller (double jump, directional air-dash, glide-pack, grapple hook, Repkit & Ordnance cooldown stubs).
- `scripts/hud.gd` & `scenes/hud.tscn` — Sector/Seed indicator, ability cooldown bar, Compliance Override AI log feed, and **Nexus Sector Uplink** travel overlay.

## How to Run
1. Open **Godot 4.7** -> **Import** -> select `project.godot`.
2. Press **F5** to launch `scenes/main.tscn` (loads `base:test_yard` via `ModLoader` -> `ContentRegistry`).
3. Use `WASD` to move, `Shift` to sprint, `Space` x2 to double-jump, hold `Space` while falling to glide, `Q`/`Ctrl` to dash, `F` to grapple glowing pylons, `G` for Ordnance stub, `H` for Repkit stub, and `E` on the **OmniSynergy Nexus Uplink** terminal to travel to any registered map or unlimited seeded procedural sector.
