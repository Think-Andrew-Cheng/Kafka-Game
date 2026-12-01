# Asset requirements and provenance

This repository tracks project configuration, scripts, scenes, shaders, and authoring/test tools. Binary assets and generated output are supplied separately. The `godot/assets/` tree in the current development project is approximately 1.79 GiB, including authoring resources and import metadata. Do not commit the entire local project directory indiscriminately.

## Required for the game

Copy the matching `assets/` directory from the development project into `godot/assets/`, preserving its relative paths, then import it with Godot 4.7.2. `asset-manifest.json` records paths, byte sizes, and SHA-256 hashes of the asset files present at the source sync. It excludes Godot's `.import` sidecars and is an inventory of the development assets, not a minimal export manifest or a grant of redistribution rights.

The main asset families are:

| Directory | Contents and provenance |
| --- | --- |
| `assets/chars/`, `assets/anims/` | Microsoft Rocketbox character bodies and motion clips; the existing project credits the library under MIT. |
| `assets/metahuman/` | Epic MetaHuman heads, hair, textures, and baked runtime resources; supplied separately under their applicable Epic terms. |
| `assets/garments/` | Fitted clothing and textures, including the adapted uniforms and linen shirt credited below. |
| `assets/tex/`, `assets/models/`, `assets/hdri/` | Poly Haven textures, scans, and desert lighting; credited by the project as CC0. |
| `assets/voice/` | Recorded/generated dialogue and `index.json`; the project uses a Kokoro-based voice pipeline. |
| `assets/sound/` | Environmental and mechanical sound resources; see the release's third-party notices. |

The Mac release includes detailed third-party notices, Godot engine notices, and license texts. Preserve those notices when packaging a new build. This source update does not assign a new license to the game or change the terms for external assets.

## Clothing credits

- [Long Tunic Police Uniform](https://sketchfab.com/3d-models/long-tunic-police-uniform-3e1a07072ebe4c3595db78afbf1c19ea), Mathew Randall, CC BY-SA 4.0. The Officer and Soldier use adapted, fitted, skinned, and recolored versions. The release includes an editable adapted-uniform bundle and its notice.
- [Linen shirt – Scan – low poly](https://sketchfab.com/3d-models/linen-shirt-scan-low-poly-57bdf801595543f09bf6688475ae370a), Tijerín Art Studio, CC BY 4.0; adapted for the condemned man.
- [A set of Victorian clothes](https://sketchfab.com/3d-models/a-set-of-victorian-clothes-cfe0ad26828a42cebf49aea928ea8a15), deymar, CC BY 4.0; retained as an authoring input in the local project.

The project credits field recordings to SSE Library, Radio Aporee contributors Piotrek Zyla and zizhengliu, DavidDelon, Kenney, and Fantozzi. Consult the packaged notices for source details.

## Optional authoring and video inputs

`assets_src/`, `unreal_metahuman/`, `soundfonts/`, and the external voice-generation environment are not part of this checkout. The original score tools use MuseScore_General.sf3; the local project credits S. Christian Collins, Michael Cowgill, and Frank Wen and records its MIT notice.

`video/` is excluded in full. In particular, the private Prokofiev comparison soundtrack and videos made with it are not included. The code's optional comparison mode does not provide the recording or permission to redistribute it. The regular mix defaults to the original piano score.
