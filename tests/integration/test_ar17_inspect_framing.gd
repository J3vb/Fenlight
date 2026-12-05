## Checks the reverse inspect grip from the production player camera at the narrowest field of view.
extends GutTest


func test_gripping_hand_is_in_the_match_camera_through_the_reverse_inspect_hold() -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	add_child_autofree(viewport)
	var session: GameSession = preload("res://systems/game/game_session.tscn").instantiate()
	session.profile_id = &""
	session.rng_seed = 7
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
