# Game verification — 1 December 2026

## Source and release status

The current local Godot project was compared with the source snapshot used to package Mac playtest 1.0.2 on 17 November. Nineteen existing runtime files differ from that snapshot, and the film and motion-trace scripts and their UID files are new.

This update adds the current configuration, scripts, scenes, shaders, and authoring tools to Git. Runtime code is preserved from the current local project; the only runtime-file cleanup removes trailing whitespace from one comment. Repository integration adds development and asset documentation, ignore rules, a test runner, and configurable paths in four shell tools. The original development project was not edited.

The Mac download remains version **1.0.2**. No replacement app, release asset, or release tag was published by this source update.

## Executed checks

Engine: **Godot 4.7.2.stable.official.ed1daf0bf**, running locally on macOS. Headless runs use isolated preference files and Low quality. Runtime checks first ran against the complete development project; startup, performance, layout, and story checks were also repeated successfully from the new Git checkout with the same local assets and imported resources.

| Check | Result |
| --- | --- |
| Main scene startup | Passed; valley, apparatus, colony, soundscape, and all six MetaHuman characters loaded; exit 0. |
| Performance invariants | Passed: 15 assertions covering chain resource reuse/bounds, character distance culling, daylight updates, and quality settings. These are behavior checks, not an FPS benchmark. |
| UI layout | Passed: 33 assertions across 1600×900, 1280×800, and 960×600. |
| Bed/straps | Functional test passed, including the torn-strap and completed-strap results; exit 0 without game errors. |
| Battery | Functional test passed with the wired result; exit 0 without game errors. |
| Designer | Functional assertions passed for the pinion, oiling, drawing, crank, and worn-cog detour. **Strict check failed on shutdown diagnostics**, detailed below. This test does not complete every Designer repair step. |
| Steering | Functional test passed, including the configured result and its existing jump/fast-drag checks; exit 0 without game errors. |
| Canonical story | Passed; autopilot reached **The Machine Falls Apart**, continued through the town, grave, and boat, and exited 0 without game errors. |
| Native graphics smoke check | Passed on Apple M2 with Vulkan Forward+ at Low quality: loaded the scene, saved a 1280×800 frame, and exited 0 without warnings or errors. The captured valley, apparatus, characters, and dialogue were visually inspected. |

The headless macOS sandbox emitted `Condition "ret != noErr"` from `get_system_ca_certificates`. It was kept separate from game errors in the results.

## Known Designer test shutdown failure

The existing `--designtest` prints `[des] PASS` and exits 0, then Godot reports **5 leaked ObjectDB instances** and **1 resource still in use**. Verbose output identifies `scripts/puzzles.gd` and waiting GDScript function states. The November 17 release validation recorded the same diagnostic.

This remains unresolved. No speculative cleanup change was included in the source update. `tools/check_game.py` checks log diagnostics as well as the process status and completion marker, so it reports this case as failed instead of treating exit 0 as a clean pass.

## Limits

- The story autopilot automatically completes puzzles; it is not a manual playthrough. Individual repair fixtures separately send simulated input.
- This review does not verify all story endings, Intel Macs, or sustained native frame rate.
- The native smoke run took about 97 seconds including loading and 60 rendered frames. Its sampled frame rate varied substantially; this is not a claim of smooth performance.
- The copied Python tools passed syntax compilation, and shell tools passed their interpreter's syntax check. Optional Unreal, voice-generation, and video-production pipelines were not rebuilt.
- Binary assets, generated media, and engine caches are excluded from Git. The asset manifest records the local development inputs, but a fresh source checkout needs those inputs before it can run.
