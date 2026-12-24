# Application State & Recent Changes

## Active Focus
- **Visual Overhaul Complete**: Stylized ink-outlined sci-fi rendering pipeline (`ink_outline.gdshader`, `stylized_terrain.gdshader`), Poly Haven 2K HDRIs & PBR terrain textures, AGX/SDFGI/SSAO/Volumetric Fog/Glow, distant megastructure spire, `AssetResolver` with neon-trimmed sci-fi fallbacks, and first-person `WeaponViewmodel`.

## Recent Changes (Newest First)
- 2026-12-24: Completed Milestone 3A/3B on `overnight/milestone2` (`CampaignRunner` v2 with `sector_visited`, `dungeon_breached`, `elemental_kill`, `encore_clear`, `hold_zone`, `time_limit_sec`, `choice_branch`; `UplinkZone` ring; `BountyGenerator`; `hostile_merger.json` and `thermal_runaway.json`). `tests/run_all_tests.gd` passes **108/108**.
- 2026-12-24: Completed T18–T20 on `overnight/milestone2` (full Milestone 2 closed out). `tests/run_all_tests.gd` passes 94/94 headless with 0 orphan nodes. Moving into Milestone 3 (Mission Engine v2, BountyGenerator, and two new Evil-AI campaigns).
- 2026-12-24: Completed T13–T17 on `overnight/milestone2` (`SaveManager` persistence, `ModManagerUI` on `M`, modding SDK docs/schemas/example pack, procedural `AudioManager`, and `VFXFactory`). T18–T20 left for the dedicated QA & audit pass.
- 2026-12-24: Completed T07, T09, T11, and T12 on `overnight/milestone2` (4 new `BiomeProfile`s, replayable Simulation Encore boss kiosk, declarative JSON `CampaignRunner` + 3-mission arc, and Rogue-AI Skill Tree UI on `K`). T13–T20 left for tonight's automated run.
- 2026-12-23: Playtest polish pass:
  - Renamed the outline shader to `ink_outline.gdshader` and removed all franchise references across the repo.
  - Set `volumetric_fog_sky_affect = 0.0` and `fog_sky_affect = 0.0`, lowered fog densities (`fog_density = 0.0015`, `volumetric_fog_density = 0.004`), and tuned `Sun` lighting so Poly Haven HDRI skies and `OmniSpire` read clearly.
  - Updated `ink_outline.gdshader` to skip skybox pixels (`raw_depth <= 0.0001`), scale depth thresholds by grazing angle, and fade outlines between `45.0`m and `80.0`m.
  - Textured `test_yard.tscn` ground with triplanar `rocky_terrain_02` PBR maps and added low perimeter barricade walls.
- 2026-12-24: Completed Visual Overhaul:
  - Downloaded 2K CC0 Poly Haven HDRIs (`industrial_sunset_puresky`, `syferfontein_0d_clear_puresky`) and PBR terrain maps (`snow_02`, `rocky_terrain_02` — `diff`, `nor_gl`, `rough`) into `packs/base_campaign/assets/`.
  - Added `core/shaders/ink_outline.gdshader` (Sobel depth+normal ink outlines, toggled with `F2`) and `core/shaders/stylized_terrain.gdshader` (triplanar PBR + cel-banded lighting + slope blending).
  - Added `core/world/asset_resolver.gd` to auto-load `.glb`/`.gltf` files from `packs/base_campaign/assets/models/` with neon-trimmed sci-fi fallbacks.
  - Upgraded `BiomeProfile`, `corp_wasteland.tres`, `cryo_server_tundra.tres`, `scenes/main.tscn`, and `scripts/main.gd` with `TONE_MAPPER_AGX`, `SDFGI`, `SSAO`, volumetric fog, HDR bloom/glow, `PanoramaSkyMaterial`, and the distant `OmniSpire` megastructure silhouette.
  - Added `core/combat/weapon_viewmodel.gd` mounted to the player `Camera3D` (sway, bob, recoil kick, muzzle flash light, elemental tracer beam on LMB).
  - Updated `scripts/interactable_object.gd` to highlight all nested `MeshInstance3D` surfaces safely.
  - Documented credits and optional manual `.glb` drop-in packs in `packs/base_campaign/assets/CREDITS.md`.
- 2026-12-24: Completed Milestone 1 (mod-first OASIS-scale architecture, `WorldHost`, high-mobility combat, `SectorGenerator`, Nexus Sector Uplink UI).
- 2026-12-01: Initialized repository with AGENTS.md, HANDOFF.md, and STATE.md.
