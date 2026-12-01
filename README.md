# GattoGadot — Milestone 1: Simple 3D Foundation

## Project Structure
- `project.godot` — Godot 4 project config with WASD, Sprint (`Shift`), and Interact (`E`) input mappings.
- `scenes/main.tscn` — Playable 3D wasteland test yard with sky/fog lighting, ground plane, Player rig, HUD, a `Vault-Tec Supply Crate`, and a locked `RobCo Security Terminal`.
- `scripts/player.gd` — First-person `CharacterBody3D` controller with mouse look, movement, sprint, jump, and a 3.2m `RayCast3D` interaction detector.
- `scripts/interactable_object.gd` — Reusable `InteractableObject` class (`StaticBody3D`) with green Pip-Boy-style emission highlight on hover and lock state support.
- `scripts/hud.gd` — Minimal crosshair, interaction prompt (`[E] Loot ...`), and status log banner.
- `scripts/main.gd` — Connects player interaction signals to the HUD.

## How to Run on Linux
1. Extract this archive (or sync via `rclone`) into your local workspace.
2. Open **Godot 4** -> **Import** -> select `project.godot`.
3. Press **F5** to launch the test scene.
