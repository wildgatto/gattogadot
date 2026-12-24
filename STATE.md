# Application State & Recent Changes

## Active Focus
- **Visual Overhaul Complete**: Borderlands 4 / Ready Player One stylized rendering pipeline (`borderlands_outline.gdshader`, `stylized_terrain.gdshader`), Poly Haven 2K HDRIs & PBR terrain textures, AGX/SDFGI/SSAO/Volumetric Fog/Glow, distant megastructure spire, `AssetResolver` with neon-trimmed sci-fi fallbacks, and first-person `WeaponViewmodel`.

## Recent Changes (Newest First)
- 2026-12-24: Completed Visual Overhaul:
  - Downloaded 2K CC0 Poly Haven HDRIs (`industrial_sunset_puresky`, `syferfontein_0d_clear_puresky`) and PBR terrain maps (`snow_02`, `rocky_terrain_02` — `diff`, `nor_gl`, `rough`) into `packs/base_campaign/assets/`.
  - Added `core/shaders/borderlands_outline.gdshader` (Sobel depth+normal ink outlines, toggled with `F2`) and `core/shaders/stylized_terrain.gdshader` (triplanar PBR + cel-banded lighting + slope blending).
  - Added `core/world/asset_resolver.gd` to auto-load `.glb`/`.gltf` files from `packs/base_campaign/assets/models/` with neon-trimmed sci-fi fallbacks.
  - Upgraded `BiomeProfile`, `corp_wasteland.tres`, `cryo_server_tundra.tres`, `scenes/main.tscn`, and `scripts/main.gd` with `TONE_MAPPER_AGX`, `SDFGI`, `SSAO`, volumetric fog, HDR bloom/glow, `PanoramaSkyMaterial`, and the distant `OmniSpire` megastructure silhouette.
  - Added `core/combat/weapon_viewmodel.gd` mounted to the player `Camera3D` (sway, bob, recoil kick, muzzle flash light, elemental tracer beam on LMB).
  - Updated `scripts/interactable_object.gd` to highlight all nested `MeshInstance3D` surfaces safely.
  - Documented credits and optional manual `.glb` drop-in packs in `packs/base_campaign/assets/CREDITS.md`.
- 2026-12-24: Completed Milestone 1 (mod-first OASIS-scale architecture, `WorldHost`, Borderlands 4 mobility, `SectorGenerator`, Nexus Sector Uplink UI).
- 2026-12-01: Initialized repository with AGENTS.md, HANDOFF.md, and STATE.md.
