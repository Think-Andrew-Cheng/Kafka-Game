# Development

This is the Godot 4.7.2 development source for **In the Penal Colony: The Apparatus**, synchronized on 1 December 2026. The normal entry point is `scenes/main.tscn`.

## Run

1. Install Godot **4.7.2** and put its executable on `PATH` as `godot`, or set `GODOT` to its executable path.
2. Supply the matching `assets/` directory from the development project. [Asset requirements](../docs/ASSETS.md) explains what is omitted and why. The release ZIP contains a compiled game, not a complete editable asset project.
3. From the repository root, import resources and run:

```sh
godot --headless --path godot --editor --import
godot --path godot
```

For the macOS app installation, the executable is inside `Godot.app/Contents/MacOS/Godot`. For example:

```sh
export GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
"$GODOT" --headless --path godot --editor --import
"$GODOT" --path godot
```

The project uses Forward+ and is configured for Vulkan on macOS. Low quality is available in Settings. The source sync does not change renderer settings or gameplay.

## Check

After importing assets, run the existing regression checks through the portable runner:

```sh
python3 godot/tools/check_game.py --godot "$GODOT"
```

The runner checks startup, performance invariants, UI layout, the four 3D repairs, and the canonical story route. It writes logs and JSON results to ignored `godot/qa-output/` and uses separate test preferences. Each case has a timeout and must produce its expected completion marker; an engine exit code alone does not establish success. Engine errors, warnings, and failed assertions fail the run. The known macOS sandbox certificate-lookup diagnostic is recorded separately.

**Known failure as of 1 December:** the Designer interaction assertions pass, but its automated test exits with a resource-leak diagnostic. The runner correctly reports that case as failed and exits nonzero for the full suite. See the [verification report](../docs/VERIFICATION-2026-12-01.md).

The story autopilot uses automatic puzzle completion. The four repair checks exercise the mechanisms separately with simulated input. These checks do not establish manual playtest quality, native graphics performance, or every ending.

## Project layout

- `scripts/`: story, characters, terrain, UI, sound, 3D repairs, film staging, and motion tracing.
- `scenes/`: the normal main scene.
- `shaders/`: environment, materials, post-processing, and straps.
- `tools/`: regression checks, asset preparation, character inspection, and optional video production.

The authoring tools were developed for this game's existing local assets. Some require external tools and inputs beyond the runtime assets: Unreal and a MetaHuman authoring project, source garment scans, a Kokoro voice-generation environment, FFmpeg, or a SoundFont. They are not needed to play the packaged app. `mh_all.sh` accepts `UNREAL_PROJECT` and `UNREAL_EDITOR`; Godot shell tools accept `GODOT`.

The optional video pipeline uses the original string and piano score by default. No recorded video, commercial comparison recording, model cache, credentials, or generated media is committed. See [asset requirements](../docs/ASSETS.md) before sharing generated content.
