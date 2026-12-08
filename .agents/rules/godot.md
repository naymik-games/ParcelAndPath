---
trigger: always_on
description: Godot 4.7 GDScript coding standards and Parcel & Path architecture rules.
---

# Parcel & Path — Godot 4.7 Project Rules

## Engine & Language Standards
- **Engine Version:** Godot 4.7 (`Mobile` renderer, Jolt Physics). Use Godot 4 GDScript syntax exclusively (never use Godot 3 conventions such as `onready`, `export`, `KinematicBody`, or `yield`).
- **Strict Static Typing:** Always use explicit type hints for variables, function parameters, and return types (e.g., `var world_pos: Vector2 = Vector2.ZERO`, `func get_parcel(id: int) -> Dictionary:`).
- **Node References:** Prefer typed `@export` references (with `find_child()` auto-resolve fallbacks where appropriate) or `@onready var` with unique scene names (`%NodeName`) over brittle relative `$Node/Path` strings.
- **Signals & Decoupling:** Use typed signals (`signal funds_changed(new_funds: int, delta: int)`). Child nodes and UI sub-modules emit signals up; parent/coordinator nodes call methods down.

## Parcel & Path Spatial & Simulation Architecture
- **Non-Grid-Locked Spatial Math:** Parcel & Path is a freeform 3D procedural city builder (`240x240` world space, `y = 0` ground plane). Keep 2D spatial, polygon clipping, parcel frontage, and road-graph logic in `Vector2(x, z)`, converting cleanly to/from `Vector3(x, y, z)` at rendering/raycast boundaries. Do **not** introduce grid-locked `Vector2i` or `TileMapLayer` assumptions unless explicitly requested.
- **Core Managers & Procedural Generation:** Keep simulation logic in the dedicated managers (`MapGenerator`, `RoadNetwork`, `ZoneManager`, `BuildingManager`, `ServiceBuildingManager`, `EconomyManager`, `TrafficManager`, `MapOverlayRenderer`, `SaveManager`) and keep procedural mesh generation decoupled (`BuildingGenerator`, `ServiceBuildingGenerator`, `TrafficVisualizer`).
- **Modular UI (`scripts/ui/`):** Keep `scripts/ui.gd` as a thin `CanvasLayer` coordinator. Place HUD widgets, panels, and inspection logic in `scripts/ui/*`, reuse `UITheme` (`scripts/ui/ui_theme.gd`) for styling/icons, and preserve both desktop mouse/keyboard and mobile touch ergonomics.
- **Difficulty Modes & Save Compatibility:** Account for `SANDBOX`, `CASUAL`, and `EXPERT` difficulty rules in `EconomyManager.get_mode_rules()` when modifying economy, upkeep, or progression systems. Any new persistent state must be wired into `SaveManager` with backward-compatible defaults for older save files.

## Scene, Style & Project Hygiene
- **Minimal Scene Edits:** Avoid rewriting entire `.tscn` files unless asked. Prefer procedural/scripted setup or minimal targeted edits, keeping node hierarchies flat and modular.
- **Code Style:** Follow official GDScript style guidelines (`snake_case` for functions/variables, `PascalCase` for classes/nodes, `SCREAMING_SNAKE_CASE` for constants).
- **Comments:** Keep comments brief and focused on *why* non-obvious logic exists rather than narrating straightforward code.
- **Architecture Summary:** Refer to `summary.md` for system context before major changes, and update `summary.md` when completing significant new features or architectural changes.
