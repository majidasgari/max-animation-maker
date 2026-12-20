# Starter Location Credits

All four landmark scenes and their semantic metadata were authored procedurally inside this repository.

- **Locations:** Cozy Cafe (`loc_cozy_cafe_01`), Living Room (`loc_living_room_01`), City Alley (`loc_city_alley_01`), Office (`loc_office_01`)
- **Files:** `assets/starter_locations/<slug>/<slug>.tscn` and `<slug>.location.json`
- **License:** `CC0-1.0`
- **Source:** `procedural, max-animation-maker`
- **Generator:** `tools/generate_starter_locations.gd`
- **Notes:** Geometry uses BoxMesh/CylinderMesh primitives and StaticBody3D/CollisionShape3D colliders. Navigation meshes are baked at load time by `SceneManager` and are intentionally not committed as binary navigation files.
