# Godot Engine & GDScript Rules

## Engine & Architecture
- Target Godot 4.x with typed GDScript (`@export`, explicit parameter and return types).
- Follow composition over deep inheritance; communicate upward via `signal` and downward via method calls.
- Keep physics logic in `_physics_process(delta)` and frame/UI updates in `_process(delta)`.

## Scene & Asset Hygiene
- Never hardcode node paths (`$../Foo`) when `@export var target: Node` or unique names (`%Node`) can be used.
- Validate scene parsing and script errors before concluding edits.
- Preload small, constant resources (`const SCENE = preload(...)`); use `ResourceLoader` for large dynamic assets.
