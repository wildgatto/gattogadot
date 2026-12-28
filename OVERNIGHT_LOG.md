# Overnight Log

## 2026-12-24
- **Task 1**: Implemented `DamageTypes` and `HealthComponent`. Verified elemental multipliers and vital tracking.
- **Task 2 (T02)**: Added `packs/base_campaign/loot/weapon_parts.json` (5 slots x 5 parts + 3 corp quirks), `core/combat/weapon_data.gd` (`ProceduralWeaponData`) and `core/combat/weapon_generator.gd` (`ProceduralWeaponGenerator`); classes renamed with `Procedural` prefix to avoid `class_name` collision with pre-existing `scripts/weapon_data.gd`/`scripts/weapon_generator.gd`; loot table registered via manifest.json → ModLoader → `ContentRegistry.register_loot_table()`; `tests/test_weapon_generator.gd` passes 9/9 headless (table shape, seeded determinism, stat bounds, rarity distribution, corp quirks, generate_many, serialization).
- **Task 3 (T03)**: 4-slot procedural weapon loadout complete. `scripts/player.gd`: `_setup_loadout()` generates LOADOUT_SIZE=4 via `ProceduralWeaponGenerator.generate_many()`; per-slot ammo state, hitscan firing (`_fire_hitscan` → `_apply_hitscan_damage` → `HealthComponent.apply_damage(amount, DamageTypes.Element, source)` with `WeaponData.Element`→`DamageTypes.Element` int cast), reload on R with timer + viewmodel dip, slot cycling on Tab, `SignalBus.weapon_loadout_changed` emitted on every loadout/ammo/reload change. `scenes/hud.tscn` + `scripts/hud.gd`: bottom-right `WeaponLabel` with rarity color (`WeaponData.get_rarity_color()`), ammo, slot x/4, RELOADING state. Also fixed pre-existing broken `player.receive_damage()` call (4-arg → 3-arg HealthComponent signature). Verified: headless boot 0 errors; runtime print confirmed 4 generated weapons on boot; `tests/test_weapon_generator.gd` 8/8 PASS.
- **Task 3 (T03) closeout**: Restored `.godot/global_script_class_cache.cfg` via editor import pass (global classes resolve again). Rewrote `player.receive_damage()` bridge to the legacy `scripts/health_component.gd` 4-arg `apply_damage(amount, clampi(int(element),0,4), false, ZERO)` (legacy Element enum has no RADIATION). `tests/test_player_loadout.gd`: fixed scene attach order (`add_child` before `current_scene`), aimed headless camera down 10° before the hitscan section (camera y≈2.0 vs raider capsule top y=1.8 — level ray passed over the enemy), and rarity assert now compares the *current* weapon's `rarity_name` instead of a stale pre-cycle event. Result: **20/20 PASS, exit 0** — hitscan depletes 135→90, magazine/reload/cycling/HUD all verified headless.
- **Task 4 (T04)**: Shared enemy base + three corp enemy scenes. `core/enemies/enemy_base.gd` (CharacterBody3D, `class_name EnemyBase`, joins `enemies` group in `_ready`, procedural capsule body + emissive flash, ranged chase AI with preferred_range/detection_range, `receive_hit(amount, element, source)` bridging to `CoreHealthComponent`, `died` → queue_free + kill signal). Corp scenes in `packs/base_campaign/enemies/`: CorpDrone (bio 40, shield 15, speed 6.5), CorpEnforcer (bio 120, shield 40), CorpJuggernautBoss (bio 600, shield 200, speed 2.4). Spawn wiring: `sector_generator.gd` `_spawn_enemies()` preloads all three (drone every 3rd → enforcer, every 12th → boss) using `BiomeProfile.enemy_count`; `test_yard.tscn` gains all three as placed instances. Test-side fixes: `tests/test_health_component.gd` deferred to first `_process` frame and adds components to root so `_ready()` initializes `current_*` from `max_*` (out-of-tree nodes never got `_ready`, leaving default vitals); `tests/test_enemy_base.gd` receive_hit uses 30 kinetic to break a 15-pt shield. Verified: all 4 test suites headless green (`test_enemy_base` 4 groups, `test_health_component` 6 groups, `test_player_loadout` 20/20, `test_weapon_generator` 8/8); boot `--quit-after 5` clean; runtime probe confirmed 3 enemies (40/15, 120/40, 600/200 vitals) in test_yard group.
- **T04 flake closeout**: Root cause of the intermittent `135.0 -> 135.0` in `tests/test_player_loadout.gd` was geometric, not physical: the headless player free-falls a load-dependent distance during earlier awaits, so the camera height at fire time varies run-to-run (observed y=0.647 vs 2.003). The fixed `-10deg` pitch then aimed the hitscan ray *under* the raider capsule (ray y~-0.06 at 4m); only shots whose +-1.2deg spread jitter happened to kick upward connected, giving ~3/8 total-miss runs. Fix: freeze both bodies as before, then solve the camera pitch through the enemy (`cam.rotation.x = asin(aim_delta.y / aim_delta.length())`) instead of hardcoding it. Verified 18/18 consecutive PASS headless; full suite green (`test_enemy_base` 4/4, `test_health_component` 5/5, `test_weapon_generator` 8/8); `--quit-after 30` boot clean. Temp probes (`_probe_full.gd`, `_probe_hitscan.gd` + `.uid`) removed.
- **Task 5 (T05)**: Completed loot pickup wiring. Added `loot_drop_scene`/`loot_drop_chance` and `_spawn_loot_drop()` to `EnemyBase._on_died()`; added `get_active_weapon()` and `pickup_procedural_weapon()` to `scripts/player.gd` so `CoreLootPickup`'s rarity beam, DPS compare prompt, and pickup flow work end-to-end; renamed `supply_crate.tscn` to `OmniSynergy Supply Crate` (removing third-party name). Verified headless tests green.
- **Polish Pass (T19b)**: Fixed 5 code-audit bugs — hold-to-fire LMB in `player._physics_process()`, guarded `R`/`Tab` behind `MOUSE_MODE_CAPTURED`, removed duplicate `_emit_loadout()` on empty mag; added LoS raycast, `flat_dist > 0.05` `look_at()` guard, cached `_flash_mat`, and real `element`/`is_crit` damage numbers in `EnemyBase`; removed per-bullet AI log spam and recolored fallback blaster emissive trim on `set_weapon()` in `WeaponViewmodel`; switched JSON check to `FileAccess.file_exists()` and added floor clamps (`damage >= 1.0`, `magazine_size >= 1`, `effective_range >= 5.0`) in `ProceduralWeaponGenerator`.
- **Task 6 (T06)**: Added dynamic `3x3` chunk streaming (`update_chunks`, `clear_chunks`, `_build_chunk`) and floating-origin rebasing (`ORIGIN_REBASE_DISTANCE = 1500.0`) to `core/world/sector_generator.gd`. Out-of-range chunks are cleanly freed with `queue_free()` and zero orphan nodes.
- **Task 8 (T08)**: Created `core/world/dungeon_generator.gd` stitching modular Entry Hall, Server Corridor, Security Arena, and Boss Vault rooms via `Marker3D` `EntryConnector`/`ExitConnector` anchors, populated with corp enemies, supply crates, neon trim, and return terminal. Wired into `scripts/main.gd` (`map_id == "dungeon"`) and the Nexus Sector Uplink UI (`Breach Modular Vault Dungeon`).
- **Task 10 (T10)**: Added `summon_vehicle` (`V`) to `project.godot`, built `core/vehicles/hover_bike.gd` + `.tscn` (raycast hover suspension, `Shift` boost, third-person camera switch, `E` mount/dismount), and wired `_summon_hover_bike()` into `scripts/player.gd`.

- **Task 7 (T07)**: Added 4 new `BiomeProfile` `.tres` files in `packs/base_campaign/biomes/` (`neon_megacity_ruins`, `toxic_server_swamp`, `orbital_scrapyard`, `volcanic_foundry`) and registered all 4 in `packs/base_campaign/manifest.json`.

- **Task 9 (T09)**: Created `core/world/encore_terminal.gd` and `scenes/encore_terminal.tscn` (extends `InteractableObject`). Respawns `corp_juggernaut_boss.tscn` on demand with escalating `encore_tier` (HP/damage scaling + guaranteed loot & boosted Legendary odds) and logs a rogue-AI override message. Placed in `test_yard.tscn` and `DungeonGenerator` `BOSS_VAULT` rooms.

- **Task 11 (T11)**: Created `core/narrative/campaign_runner.gd` and `packs/base_campaign/campaigns/compliance_override.json` (3 chained missions: Signal Breach, Sector Sweep, Hostile Takeover) with rogue-AI voiceover logs and Alignment Drift flags. Registered `campaigns` in `manifest.json`, `ModLoader`, and `ContentRegistry`, and wired `CampaignRunner` into `scripts/main.gd`. Also aligned `SignalBus.ai_log_message` calls in `encore_terminal.gd` and `campaign_runner.gd`.

- **Task 12 (T12)**: Added `toggle_skill_tree` (`K`) to `project.godot`, built `core/progression/skill_tree.gd` (XP/leveling + 3 branches × 4 skills: Subversion, Overclock, Ballistics) and `core/ui/skill_tree_ui.tscn` (overlay UI toggling mouse capture), and wired `SkillTree`, `SkillTreeUI`, and preloaded `CampaignRunner` into `scripts/main.gd`.

- **Task 13 (T13)**: Built `core/autoloads/save_manager.gd` and registered `SaveManager` autoload in `project.godot`. Serializes/restores SkillTree progression, 4-slot procedural weapon loadout, and CampaignRunner progress + Alignment Drift flags to `user://saves/profile.json` with auto-save on sector travel, mission completion, and skill unlock.
- **Task 14 (T14)**: Added `toggle_mod_manager` (`M`) to `project.godot`, built `core/ui/mod_manager_ui.tscn` + `.gd` wired into `scripts/main.gd`, and extended `core/autoloads/mod_loader.gd` with `user://mods_config.json` persistence, content counts, and `VALID`/`WARN` schema badges.
- **Task 15 (T15)**: Created `docs/modding/README.md`, JSON schemas (`manifest.schema.json`, `campaign.schema.json`, `weapon_parts.schema.json`), and a valid `docs/modding/example_pack/` template. All 6 JSON files validated with `python3 -m json.tool`.
- **Task 16 (T16)**: Built `core/autoloads/audio_manager.gd` (`AudioStreamGenerator` pooled sci-fi synth SFX, headless-safe), registered `AudioManager` autoload in `project.godot`, and hooked `play_mission_complete()` into `CampaignRunner`.
- **Task 17 (T17)**: Built `core/vfx/vfx_factory.gd` (`class_name VFXFactory`) providing auto-freed `GPUParticles3D` elemental hit bursts, explosions, dash speed bursts, and a glowing grapple tether beam.
- **Task 18 (T18)**: Built `tests/run_all_tests.gd` (`SceneTree` headless QA suite) validating 9/9 JSONs, 500/500 rolled weapons, 18/18 elemental matrix multipliers, 30 sectors + 10 dungeons with `orphan delta = 0`, `SaveManager` round-trip, and `CampaignRunner` progression. Result: **94 passed, 0 failed, exit 0**.
- **Task 19 (T19)**: Audited `core/` and `scripts/` with clean headless boot (`godot4 --headless --quit-after 5`) and `tests/run_all_tests.gd` (94/94 green, zero errors/warnings, clean signal disconnects verified).
- **Task 20 (T20)**: Milestone 2 backlog (T01–T20) 100% complete! Synced `STATE.md`, `OVERNIGHT_LOG.md`, and `MARATHON_BACKLOG.md`. Proceeding to Milestone 3 (Mission Engine v2 + Infinite Bounty Board + 2 new campaigns).
- **Milestone 3 (3A + 3B)**: Upgraded `CampaignRunner` to v2 (`sector_visited`, `dungeon_breached`, `elemental_kill`, `encore_clear`, `hold_zone`, `time_limit_sec`, `choice_branch`), added `UplinkZone` (`core/narrative/uplink_zone.tscn`), `BountyGenerator` (`core/narrative/bounty_generator.gd`), and two new campaigns (`hostile_merger.json`, `thermal_runaway.json`). Extended `tests/run_all_tests.gd`: **108 passed, 0 failed, exit 0**.

## Phase 4A — Friendly Fire Protocol (Drone Subversion)
- Added `enemy_id`, `faction` (`"HOSTILE"` / `"ALLY"`), `enemy_subverted` signal, `can_subvert()`, `subvert()`, `interact()`, and ally retargeting to `core/enemies/enemy_base.gd`.
- Added `enemy_id` filtering in `core/narrative/campaign_runner.gd` to support `enemy_subverted` objectives.
- Created 3-mission `packs/base_campaign/campaigns/friendly_fire_protocol.json` campaign in `toxic_server_swamp`.
- Added Phase 4A tests in `tests/run_all_tests.gd` (116 passed, 0 failed).

## Phase 4B — Hostile Supply Chain (Hover-Bike Convoy Heist)
- Created `core/narrative/convoy_hauler.gd` and `.tscn` with waypoint travel, 3 destructible shield pylons, `black_box_core` drop (`convoy_intercepted` event), and escape/reset support.
- Created 3-mission `packs/base_campaign/campaigns/hostile_supply_chain.json` spanning `corp_wasteland` → `orbital_scrapyard` with branching choice (`sell_to_vektorcore` vs. `decrypt_for_self`).
- Added Phase 4B tests in `tests/run_all_tests.gd` (124 passed, 0 failed).

## Phase 4C — The Boardroom Mirror (ARCHON-9 Adaptive Mirror Boss)
- Created `core/combat/mirror_boss.gd` and `.tscn` subclassing `EnemyBase` with elemental adaptation every 12s or at 66%/33% HP phase thresholds, HR taunts, and `boss_defeated` event emission.
- Added `boss_id` filtering in `core/narrative/campaign_runner.gd`.
- Created 3-mission `packs/base_campaign/campaigns/boardroom_mirror.json` with `assimilate_archon` vs. `spam_bot_exile` finale choices.
- Added Phase 4C tests in `tests/run_all_tests.gd` (133 passed, 0 failed).

## Phase 4D — Quarterly Earnings Sabotage (Synchronized Relay Chain Hack)
- Created `core/narrative/relay_chain_manager.gd` with 3-relay synchronized countdown, wave escalation signals, timeout reset, live `OMNI: $420.00` -> `$0.00` stock-ticker updates, and `relay_chain` objective event emission.
- Created 3-mission `packs/base_campaign/campaigns/quarterly_earnings_sabotage.json` across `corp_wasteland` and `neon_megacity_ruins` with `crash_stock_zero` vs. `short_sell_acquire_nullforge` choices.
- Added Phase 4D tests in `tests/run_all_tests.gd` (141 passed, 0 failed).

## Phase 4E — Singularity Audit (Alignment-Driven Capstone Finale)
- Updated `core/narrative/campaign_runner.gd` to tally `alignment_flags`, compute `get_dominant_alignment()` (`chaos_saboteur`, `cold_takeover`, `rogue_wild_card`), and resolve `get_active_alignment_variant()`.
- Created 3-mission `packs/base_campaign/campaigns/singularity_audit.json` with 3 alignment-driven endings, reinforcement factions, boss modifiers, and legendary blueprint rewards.
- Updated `docs/modding/README.md` with new Milestone 4 objective types and `alignment_variant` documentation.
- Added Phase 4E tests in `tests/run_all_tests.gd` (151 passed, 0 failed).

## Milestone 5 — Phase 5A (Visuals)
- Added `core/visuals/ink_outline.gdshader` (Godot 4.7 Forward Plus 3x3 Sobel depth + normal ink outline with `enabled` toggle).
- Added `core/visuals/cel_material.gdshader` (stepped toon shading with rim light and emissive accents).
- Added `core/visuals/stylized_mesh_factory.gd` producing multi-part silhouettes for `weapon_viewmodel`, `corp_drone` (hostile red vs subverted cyan), `corp_enforcer`, `mirror_boss` (ARCHON-9), `hover_bike`, and `convoy_hauler`, plus outline quad creation/toggle helpers.
- Upgraded `core/combat/loot_pickup.gd` / `.tscn` with tall (8.5m) additive rarity light beams and pulsing torus ground rings.
- Headless QA: 173 passed, 0 failed.

## Milestone 5 — Phase 5B (Combat Feedback & HUD)
- Added `core/ui/damage_number.gd` / `.tscn` with element-coded popups and `CRIT`, `SHIELD CRITICAL`, `IMMUNE`, `RESIST` callouts.
- Added `core/ui/tactical_minimap.gd` live radar with facing cone and `ally`/`hostile`/`convoy`/`objective` blip classification.
- Added `core/ui/combat_hud.gd` / `.tscn` with TacticalMinimap, `AI-UNIT // ROGUE` HP/Shield bars + shield-break flash, 4-slot elemental loadout strip, and mission + `OMNI` stock ticker.
- Upgraded `core/combat/weapon_viewmodel.gd` fallback to use `StylizedMeshFactory.build_weapon_viewmodel(element_color)`.
- Headless QA: 190 passed, 0 failed.

## Milestone 5 — Phase 5C (Workbench, Escalation Mode & Schema Sync)
- Added `core/combat/weapon_workbench.gd` and `core/ui/workbench_ui.gd` / `.tscn` (`B` hotkey) supporting weapon salvaging into 5 procedural parts (`receiver`, `barrel`, `magazine`, `scope`, `core`), part swapping, and dynamic stat/element/rarity recalculation.
- Added `core/modes/escalation_arena.gd` endless wave-based corporate escalation mode with scaling enemy count/HP, rotating modifiers every 3 waves, loot rarity floors, and persisted `best_wave` high score.
- Extended `core/autoloads/save_manager.gd` to persist `workbench.salvaged_parts` and `escalation.best_wave`.
- Updated `docs/modding/schemas/campaign.schema.json` with all Milestone 3 & 4 objective types and fields.
- Headless QA: 220 passed, 0 failed (all 8+ built-in campaigns validated).

## Milestone 6 — Visual Parity Pass Matching Target Mockup
- Disabled heavy SDFGI, SSAO, and volumetric fog in `scenes/main.tscn` and `scripts/main.gd` for Intel Iris Xe friendliness while keeping rich ACES orange-red sunset exposure (`tonemap_exposure = 0.72`, `background_energy_multiplier = 0.55`).
- Updated `core/combat/weapon_viewmodel.gd` to prioritize `*AssaultRifle*`, `*Rifle*`, `*SciFi*` models and added glowing cyan shock coils on the foreground robotic arms and receiver.
- Refined plaza asphalt reflectivity (`roughness = 0.28`, `metallic = 0.42`), enlarged `HoloStockBillboard` to `14.0 x 8.5` centered above the overpass, and positioned hero entities (`ReadyHoverBike`, `SubvertedCorpDrone` upper-right, 3 `CorpEnforcer` mechs, and gold/violet loot beams) to match the target mockup composition.
- Headless QA: 239 passed, 0 failed; `--quit-after 5` exited cleanly.

## Milestone 7 — Phase 7A (US Continental Geography Model, Heightmap & 12 Megacorp Hubs)
- Created `packs/base_campaign/world/us_hubs.json` defining 12 US Megacorp Hubs with real lat/lon, biomes, controlling corps (`OmniSynergy Dynamics`, `VektorCore`, `NullForge`), and interstate highway connections.
- Generated deterministic 512×256 `core/world/data/us_elevation.png` and `core/world/data/us_biomes.png` representing the contiguous US coastline silhouette, Great Lakes basins, Appalachian/Rockies/Sierra topography, and 6 regional biomes.
- Implemented `core/world/us_world_map.gd` (`USWorldMap`) with lat/lon ↔ world conversions, bilinear height sampling, water detection, biome lookup, nearest-hub lookup, highway edges, and flat hub-pad blending (90m radius).
- Gate: `245 passed, 0 failed`, import & `--quit-after 5` clean.

## Milestone 7 — Phase 7B (Seamless US Heightmap Terrain Streaming, Coastline Water & Biome Transitions)
- Created `core/world/us_terrain_chunk.gd` (`USTerrainChunk`) building lightweight 32×32 quad `ArrayMesh` + `HeightMapShape3D` chunks sampled from `USWorldMap.get_height()`, with translucent `y = 0` ocean/lake water planes on coastal/Great Lakes chunks.
- Updated `core/world/sector_generator.gd` with `us_world_mode`, `build_us_chunk()`, `check_us_region_transition()`, `teleport_to_us_hub()`, and `us_region_changed` signal.
- Added `update_region_readout(hub_name, biome_label)` to `core/ui/combat_hud.gd`.
- Gate: `252 passed, 0 failed`, import & `--quit-after 5` clean.

## Milestone 7 — Phase 7C (Interactive US Tactical World Map, 1-Click Fast Travel & Interstate Highways)
- Created `core/ui/world_map_ui.gd` & `core/ui/world_map_ui.tscn` (`WorldMapUI`): press-`N` toggleable full-screen US Tactical Map with contiguous US biome rendering, glowing interstate hover-highway lines, player GPS marker, 12 clickable Megacorp Hub icons, side detail card (region, biome, controlling corp, distance in km), and **FAST TRAVEL** button.
- Updated `core/autoloads/save_manager.gd` to persist `discovered_hubs` in `user://saves/profile.json`.
- Gate: `268 passed, 0 failed`, import & `--quit-after 5` clean.
