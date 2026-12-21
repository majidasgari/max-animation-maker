# Third-Party Notices

This file summarizes third-party components used by Max Animation Maker. The
authoritative machine-readable inventory is [addons/LICENSES.json](addons/LICENSES.json).
The project's own source license is not declared in this repository; the owner
must add a top-level `LICENSE` file before a public release.

## Bundled in this repository

- **Godot Engine 4.7.2** — MIT License. Copyright © Godot Engine contributors.
  Source: https://github.com/godotengine/godot
- **NitroxNova/humanizer** — AGPL-3.0. User-approved exception documented in
  `AGENTS.md`. Source: https://github.com/NitroxNova/humanizer. The local
  compatibility patch for exported release templates remains under AGPL-3.0.
  Bundled MakeHuman base assets and community packs are CC0-1.0.
- **V-Sekai/godot-vrm** — MIT License. Source: https://github.com/V-Sekai/godot-vrm
- **Godot-MToon-Shader** — MIT License. Source: https://github.com/V-Sekai/godot-vrm
- **MakeHuman 2 Community CC0 Asset Packs** — CC0-1.0. Source:
  https://github.com/Makehuman-2/MH2_Asset_Repository_CCO/releases/tag/CC0
- **Godette_vrm_v4.vrm** — CC-BY-3.0 (Phase 0 runtime smoke-test sample only).
  Original model by SirRichard94; VRM adaptation by Lyuma.
- **Procedural starter locations, humanoid actions, ambient loop and CC0 kit** —
  CC0-1.0, generated in-house by this repository.
- **Poly Haven assets** — CC0-1.0, downloaded on demand at runtime and not
  bundled. Source: https://polyhaven.com/

## External executables (not linked into the application)

- **FFmpeg** — LGPL-2.1-or-later / GPL-2.0-or-later depending on the build.
  Source: https://ffmpeg.org/. The Linux package copies `/usr/bin/ffmpeg` when
  `tools/ffmpeg/ffmpeg` is not supplied; that build may be dynamically linked
  to system `libav*` libraries. Distributors must comply with the license of
  the exact FFmpeg build they ship.
- **espeak-ng** — GPL-3.0-or-later. Source: https://github.com/espeak-ng/espeak-ng.
  Used as an optional external system executable for the default local TTS.
- **Python 3** — Python Software Foundation License. Used as an optional external
  interpreter for `tools/catalog/catalog_cli.py`.

## Distribution notes

The Humanizer addon is AGPL-3.0. Anyone distributing a binary package that
includes it must also satisfy the AGPL source-availability and notice
requirements. The `humanizer_data/*.zip` packs copied next to exported binaries
are CC0-1.0. `espeak-ng` and a platform-specific FFmpeg binary are not bundled
for Windows or macOS by this repository; users must install them or provide
them separately.
