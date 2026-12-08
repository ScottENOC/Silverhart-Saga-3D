# Three-character Ara lie-down test scene

Scene: `res://scenes/prototypes/camp_lie_down_test_scene.tscn`

## Run

Open the project in Godot 4.7.2 and run this scene directly (F6). It is deliberately independent of the main menu and campaign world, but it now instantiates the production `CampWorldPresentation` used by the live game. It does not build its own tent, fire or bedroll scene.

## Sequence

The scene creates three authored companion actors through `CampaignCharacterActorFactory`:

1. Wren Talbot
2. Ser Aldric Thorne
3. Mirabel Quill

Each actor enters from the same marked approach, walks to their own bedroll using the production `HexActorPresentation.present_move_to` movement path, and starts `AraCharacterActor.play_camp_activity("sleep")`. The production sleep path plays Ara's one-shot `lie_down` transition and then the looping `sleep` clip. The next character is not spawned until the previous character has completed that transition.

The scene uses the imported Canvas Ridge Tent model from vinish.dev for the two indoor sleepers, while Mirabel uses the existing open-air bedroll. The live camp presenter continues to place the two bedrolls from its authoritative tent sleep positions. The scene holds all three sleeping poses for inspection. Replay restarts the sequence; Pause/Resume freezes the scene tree.

## What it checks

- The three accepted companion GLBs can be created through the production actor factory.
- Each actor exposes an AnimationPlayer with walk, lie-down and sleep clips.
- The production walking presentation reaches the assigned bedroll.
- The real Ara lie-down transition completes before the next actor enters.
- The production transition advances into the looping sleep pose.

This is a visual integration scene, not a claim that all body/bedroll intersections have already passed visual acceptance. Inspect the final poses from the fixed three-quarter camera. No custom pose correction or substitute animation is applied.

## GIF preview

The `Camp lie-down GIF preview` GitHub Actions workflow downloads the selected tent GLB, imports it into Godot, and renders the live campsite presentation with the real Ara character assets at 12 fps. Run `python tools/import-camp-tent.py` locally to install the same model. The model is CC BY 4.0; the required credit is recorded in `CREDITS.md`. It uploads a phone-friendly 720 px looping GIF plus the source PNG frames as the `camp-three-character-lie-down-gif` workflow artifact (7-day retention).

The capture exits unsuccessfully if any character cannot be created, walk, complete the Ara lie-down transition, or enter the sleep hold. This prevents a broken sequence from being reported as a successful preview.
