# Animation Credits

## Procedural Humanoid Action Library

- **File:** `src/direction/humanoid_actions.gd` (runtime-generated `AnimationLibrary`; no external clip files are downloaded or bundled)
- **Actions:** 27 semantic actions. Shared clip aliases: `walk_to`, `enter`, `exit` -> `walk`. The 25 procedural clips are `idle`, `stand`, `walk`, `run`, `walk_slow`, `wave`, `point`, `talk`, `talk_seated`, `sit`, `sit_idle`, `stand_up`, `lean_back`, `arms_crossed`, `hands_on_hips`, `nod_yes`, `nod_no`, `look_around`, `think`, `bow`, `shrug`, `clap`, `reach`, `wait`, `look_at`.
- **Skeleton profile:** Humanoid skeleton bones used by `RigNormalizer` (`Hips`, `Spine`, `Head`, `LeftUpperLeg`, `RightUpperLeg`, `LeftLowerLeg`, `RightLowerLeg`, `LeftUpperArm`, `RightUpperArm`, `LeftLowerArm`, `RightLowerArm`)
- **License:** `CC0-1.0`
- **Source:** `procedural, max-animation-maker`
- **Notes:** In-house keyframe poses authored directly in GDScript. The Phase 1 preview library (`studio_preview` in `rig_normalizer.gd`) is intentionally left untouched and continues to serve Character Studio previews.
