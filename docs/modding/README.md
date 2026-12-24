# GattoGadot Community Modding SDK

GattoGadot loads its official `base_campaign` and community add-ons through the exact same manifest pipeline (`core/autoloads/mod_loader.gd` -> `ContentRegistry`).

## Installing a Pack

1. Package your pack directory (`res://packs/<your_pack_id>/...`) into a `.pck` or `.zip` archive using Godot's export tools or standard zip.
2. Drop the archive into `user://mods/`.
3. Launch GattoGadot and press **M** to open the **Mod Manager & Pack Validator** UI.
   - Verify the badge reads `[VALID]`.
   - Toggle packs on/off (saved to `user://mods_config.json`; `base_campaign` is always enabled).
   - Restart the game after toggling packs to reload content cleanly.

## Pack Layout

```text
packs/<your_pack_id>/
  manifest.json
  biomes/<biome_id>.tres
  maps/<map_id>.tscn
  campaigns/<campaign_id>.json
  loot/<table_id>.json
  assets/models/<model_id>.glb
```

## Content Types

### 1. Biomes (`BiomeProfile`)
Register `.tres` resources under `"biomes"` in `manifest.json`. They automatically appear in the Nexus Sector Uplink biome selector for procedural sector synthesis.

### 2. Maps (`MapDefinition`)
Register `.tscn` scenes under `"maps"` with `id`, `display_name`, `scene_path`, `biome_id`, and optional spawn coordinates.

### 3. Campaigns (Declarative JSON)
Register mission arcs under `"campaigns"`. Campaigns listen to `SignalBus.objective_event` (`enemy_killed`, `interacted`, `sector_visited`, `dungeon_breached`, `elemental_kill`, `hold_zone`, `encore_clear`, `enemy_subverted`, `convoy_intercepted`, `boss_defeated`, `relay_chain`, `choice_branch`), support tag/`enemy_id`/`boss_id` matching, XP rewards, rogue-AI voiceover logs, `alignment_variant` branching (`chaos_saboteur`, `cold_takeover`, `rogue_wild_card`), and persistent `alignment_flags`.

### 4. Weapon Parts (`weapon_parts.json`)
Register procedural weapon part tables under `"loot_tables"`. See `docs/modding/schemas/weapon_parts.schema.json` and `docs/modding/example_pack/loot/sample_weapon_parts.json`.

### 5. Custom 3D Models (`.glb` / `.gltf`)
Drop `.glb` or `.gltf` files into `assets/models/`. `AssetResolver` automatically loads them by ID and falls back to stylized neon-trimmed sci-fi geometry if no external mesh is present.

## Schemas & Example Pack

- JSON Schemas: `docs/modding/schemas/`
  - `manifest.schema.json`
  - `campaign.schema.json`
  - `weapon_parts.schema.json`
- Ready-to-copy template: `docs/modding/example_pack/`

Validate your JSON files locally before packing:

```bash
python3 -m json.tool manifest.json > /dev/null
```
