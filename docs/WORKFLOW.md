# First-person weapon production

## Model and art review

- [ ] Give the game prop its own folder under `weapons/<gun>/` in the art workspace. Confirm the exact visual reference and label unverified dimensions. Record source links and keep reference photos separate from texture inputs.
- [ ] Save the reference set, research, Blender file, bake, textures, export and review notes together. Set metric scale, grip origin and camera-facing orientation before blocking.
- [ ] Review the silhouette from both sides, above, behind and through the first-person camera. Check the optic mount, support hand and magazine in that camera before spending the triangle budget.
- [ ] Review high-poly highlights, low-poly seams, tangent normals, AO and curvature. Check the textured prop in Godot under the game's lighting. Keep world and first-person meshes independently replaceable.

## Animation and game review

- [ ] Agree on gameplay durations, the common idle pose, cue frames and which frames change inventory. Use the same arms for authoring across weapons. Save a stepped action, a smooth editable copy and a baked export copy. Show the key poses and stop at each art review.
- [ ] Check the actual imported skeleton and playback bounds. Compare wrist, magazine, optic and camera landmarks against the Blender render. Check sleeves through draw and inspect. Test the frozen pose during hitstop while the event clock keeps running. The AR-17 uses placeholder gloves and Godot's linear skinning changes the upper sleeve silhouette slightly.
- [ ] Pack the animation export with `python tools/assets/pack_ar17_viewmodel.py /path/to/ar17_animated.glb` from the game root. The game copy references three 4K maps in the 16 MiB texture budget and keeps the artist's framing marker. A clean checkout can rebuild it with the registered `ar17_viewmodel` asset recipe. Let the player camera own the viewport.
- [ ] Route input through the owning player. Put the shot, seat, sounds and recovery on animation tracks. Place sound and inventory events in separate tracks when they share a frame. Godot replaces an existing method key at the same timestamp on one track.
- [ ] Initialize the AnimationTree state at zero before its first physics advance. Test one tick before, on and after a seat. The first implementation committed one tick late. Check both interruption outcomes, sustained fire, a limited reserve and modified reload speed.
- [ ] Inspect hip, sight, reload and inspect poses in a real match with its HUD. At hip fire, check that the muzzle and sight clear the centre and the HUD leaves the sight visible. At full aim, check that the dot centres on the same target. Check equipped cuffs and the grenade handoff. Run the tests on both weapon variants and confirm peers use the world model.
- [ ] Stop for review with a match capture, then run the repository checks and independent PR review.

## AR-17 timing

At 60 fps, draw lasts 36 frames, idle loops over 180, fire takes 9, reload takes 120, empty reload takes 150 and inspect takes 210. A valid shot commits on frame 1. Reload commits on frame 80 or 96. A switch before that frame keeps both ammo pools intact. A switch after it retains the transferred rounds. Gameplay fire rate remains 680 RPM. Press **L** to inspect.

The approved source export lives in the art project's `weapons/ar17/export/`. The production scene is `systems/weapons/viewmodels/rifle_viewmodel.tscn`. The match regression is `tests/integration/test_ar17_animation.gd`.

[AR-17 in Halcyon Labs, including both camera poses and the reload](design/reviews/weapon-animation/ar17-match.jpg)

Check the hip angle alongside the Rampart BR from the same match camera. Both rifles point straight ahead at rest. The AR-17's idle clip adds a small sway. Use the authored camera angle for the reload and inspect close-ups. Rotate about the gripping-side shoulder so it stays planted as the hands bring the rifle into view. Check the finger pads on the foregrip, the carry and the seat. Verify the exchange clears the bottom of the match camera at the widest supported field of view. Use the reticle mount for full aim.

[Both reloads and both inspect holds before and after the arm-pose correction](design/reviews/weapon-animation/ar17-supported-hold.jpg)

[AR-17 and Rampart BR from the same doorway](design/reviews/weapon-animation/ar17-rampart.jpg)

For grenade handoffs, compare the controlling wrist on both rigs in camera space through the full transition. The old rifle grip moved the wrist when the shared grenade arms first appeared. The shared arms now sample both baked grips during the handoff. The local hitstop holds the displayed bones and presentation transform while method tracks continue to advance.
