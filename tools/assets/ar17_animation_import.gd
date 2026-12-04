@tool
extends EditorScenePostImport
## Imported game clips call their owning viewmodel at the approved 60 fps pose markers.

const EVENTS: Dictionary = {
	&"draw": [[3, &"equip_cloth"], [24, &"grip_contact"]],
	&"fire": [[1, &"shot_commit"], [4, &"action_tick"]],
	&"reload":
	[[8, &"sleeve_move"], [34, &"prop_out"], [80, &"prop_seat"], [80, &"reload_commit"], [110, &"grip_contact"]],
	&"reload_empty":
	[
		[10, &"sleeve_move"],
		[42, &"prop_out"],
		[96, &"prop_seat"],
		[96, &"reload_commit"],
		[122, &"action_tick"],
		[138, &"grip_contact"]
	],
	&"inspect": [[14, &"inspect_cloth"], [85, &"glove_shift"], [194, &"grip_contact"]],
}


func _post_import(scene: Node) -> Object:
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip: StringName in EVENTS:
		var animation: Animation = player.get_animation("ar17_" + String(clip))
		for cue: Array in EVENTS[clip]:
			_add_event(animation, float(cue[0]) / 60.0, &"animation_event", [clip, cue[1]])
		_add_event(animation, animation.length, &"clip_finished", [clip])
	return scene


func _add_event(animation: Animation, time: float, method: StringName, arguments: Array) -> void:
	var track: int = animation.add_track(Animation.TYPE_METHOD)
	animation.track_set_path(track, ^"..")
	animation.track_insert_key(track, time, {"method": method, "args": arguments})
