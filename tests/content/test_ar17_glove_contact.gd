## Checks glove contact on the imported rig through the sampled action poses.
extends GutTest

const RIG: PackedScene = preload("res://assets/models/viewmodels/ar17.glb")
# Distal glove vertices and their nearest surface points, in finger and grip-anchor coordinates.
const THUMB_PAD: Vector3 = Vector3(0.00785, 0.01617, -0.00424)
const RIGHT_GRIP: Vector3 = Vector3(-0.05419, 0.03348, 0.01811)
const INDEX_PAD: Vector3 = Vector3(0.00553, 0.01629, -0.00291)
const LEFT_GRIP: Vector3 = Vector3(0.05473, 0.06381, 0.01850)


func test_gripping_fingers_stay_in_contact_and_the_support_hand_can_leave_and_return() -> void:
	var model: Node3D = RIG.instantiate()
	add_child_autofree(model)
	var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for action: String in ["draw", "idle", "fire", "reload", "reload_empty", "inspect"]:
		player.play("ar17_" + action)
		for fraction: float in [0.1, 0.5, 0.98]:
			player.seek(player.current_animation_length * fraction, true, true)
			var thumb: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone("thumb_03.R")) * THUMB_PAD
			var right: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone("grip_anchor.R")) * RIGHT_GRIP
			assert_lt(thumb.distance_to(right), 0.002, action + " keeps the right thumb on its grip")
			var finger: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone("index_03.L")) * INDEX_PAD
			var left: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone("grip_anchor.L")) * LEFT_GRIP
			if action.begins_with("reload") and fraction < 0.98:
				assert_gt(finger.distance_to(left), 0.05, action + " lets the support hand leave the foregrip")
			else:
				assert_lt(finger.distance_to(left), 0.002, action + " seats the support fingers on the foregrip")


func test_support_index_stays_on_the_magazine_through_both_reload_carries() -> void:
	var model: Node3D = RIG.instantiate()
	add_child_autofree(model)
	var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for action: String in ["reload", "reload_empty"]:
		player.play("ar17_" + action)
		var frames: PackedInt32Array = (
			PackedInt32Array([22, 50, 80]) if action == "reload" else PackedInt32Array([25, 62, 96])
		)
		for frame: int in frames:
			player.seek(frame / 60.0, true, true)
			var finger: Transform3D = skeleton.get_bone_global_pose(skeleton.find_bone("index_03.L"))
			var mag: Transform3D = skeleton.get_bone_global_pose(skeleton.find_bone("gun_magazine"))
			var pad: Vector3 = finger * Vector3(0.00639, 0.01629, 0)
			var face: Vector3 = mag * Vector3(-0.01420, -0.02309, -0.04790)
			assert_lt(pad.distance_to(face), 0.002, action + " keeps the pad on the moving magazine")


func test_gripping_hand_is_in_the_match_camera_through_the_reverse_inspect_hold() -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	add_child_autofree(viewport)
	var session: GameSession = preload("res://systems/game/game_session.tscn").instantiate()
	session.profile_id = &""
	session.starting_loadout = [Content.weapon(&"rifle_ar")]
	viewport.add_child(session)
	await get_tree().physics_frame
	var player: Player = session.get_players()[0]
	player.set_physics_process(false)
	player.camera_rig._on_setting_changed(&"aim", &"fov", 70.0)
	var gun: Weapon = player.weapons.current
	var rig: Skeleton3D = gun.baked_view.skeleton
	var frame: InputFrame = InputFrame.new()
	for tick: int in 236:
		frame.buttons = InputFrame.INSPECT if tick == 60 else 0
		player.apply_frame(frame, 1.0 / 60.0)
		gun.pose.update(1.0 / 60.0)
		if tick in [205, 220, 230, 235]:
			await wait_process_frames(2)
			assert_eq(gun.baked_view.clip, &"inspect")
			for bone: String in ["index_01.R", "index_03.R", "middle_02.R"]:
				var point: Vector3 = rig.to_global(rig.get_bone_global_pose(rig.find_bone(bone)).origin)
				var screen: Vector2 = player.camera.unproject_position(point) / Vector2(viewport.size)
				assert_between(screen.x, 0.0, 1.0, "%s on frame %d horizontal" % [bone, tick - 60])
				assert_between(screen.y, 0.0, 1.0, "%s on frame %d vertical" % [bone, tick - 60])
