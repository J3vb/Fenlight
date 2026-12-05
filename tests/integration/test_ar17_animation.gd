## Exercises the imported animation events through the production player, input frames and weapon slots.
extends GutTest

const MATCH: PackedScene = preload("res://systems/game/game_session.tscn")
const DT: float = 1.0 / 60.0


func _player(id: StringName = &"rifle_ar", viewport: SubViewport = null) -> Player:
	var session: GameSession = MATCH.instantiate()
	session.profile_id = &""
	session.rng_seed = 7
	session.starting_loadout = [Content.weapon(&"pistol_service"), Content.weapon(id)]
	if viewport:
		viewport.add_child(session)
	else:
		add_child_autofree(session)
	var player: Player = session.get_players()[0]
	player.set_physics_process(false)
	_step(player, 37)
	return player


func _step(player: Player, frames: int, buttons: int = 0) -> void:
	var frame: InputFrame = InputFrame.new()
	frame.buttons = buttons
	for i: int in frames:
		player.apply_frame(frame, DT)


func test_reload_seats_once_at_the_mark_and_keeps_recovery_for_both_variants() -> void:
	for id: StringName in [&"rifle_ar", &"rifle_ar_reforged"]:
		var player: Player = _player(id)
		for count: int in [5, 0]:
			_check_reload(player, count)


func _check_reload(player: Player, count: int) -> void:
	var gun: Weapon = player.weapons.current
	var view: BakedWeaponView = gun.baked_view
	var frame: int = 80 if count else 96
	var duration: int = 120 if count else 150
	var mag: int = view.skeleton.find_bone("gun_magazine")
	var rest: Transform3D = view.skeleton.get_bone_pose(mag)
	gun.instance.ammo_in_mag = count
	var reserve: int = gun.instance.ammo_reserve
	_step(player, 1, InputFrame.RELOAD)
	assert_eq(view.clip, &"reload" if count else &"reload_empty")
	_step(player, 48)
	assert_gt(view.skeleton.get_bone_pose(mag).origin.distance_to(rest.origin), 0.02, "magazine visibly moves")
	_step(player, frame - 50)
	assert_eq(gun.instance.ammo_in_mag, count)
	assert_eq(gun.instance.ammo_reserve, reserve)
	_step(player, 1)
	assert_eq(gun.instance.ammo_in_mag, gun.data.magazine_size)
	assert_eq(gun.instance.ammo_reserve, reserve - gun.data.magazine_size + count)
	assert_eq(gun.pose.mech_audio.stream, BakedWeaponView.CUES[&"prop_seat"])
	assert_true(gun.is_reloading())
	_step(player, duration - frame)
	assert_eq(view.clip, &"idle")
	assert_false(gun.is_reloading())
	assert_eq(gun.instance.ammo_reserve, reserve - gun.data.magazine_size + count)


func test_switch_on_either_side_of_seat_then_re_equip() -> void:
	var player: Player = _player()
	var gun: Weapon = player.weapons.current
	for count: int in [0, 3]:
		for seated: bool in [false, true]:
			gun.instance.ammo_in_mag = count
			var reserve: int = gun.instance.ammo_reserve
			var frame: int = 96 if count == 0 else 80
			_step(player, 1, InputFrame.RELOAD)
			_step(player, frame - 2 + int(seated))
			_step(player, 1, InputFrame.SLOT_1)
			_step(player, 151)
			_step(player, 1, InputFrame.SLOT_2)
			assert_eq(gun.baked_view.clip, &"draw")
			_step(player, 36)
			assert_eq(gun.baked_view.clip, &"idle")
			assert_eq(gun.instance.ammo_in_mag, gun.data.magazine_size if seated else count)
			assert_eq(gun.instance.ammo_reserve, reserve - (gun.data.magazine_size - count if seated else 0))


func test_trigger_frame_uses_game_rate_and_transitions_to_empty_reload() -> void:
	var player: Player = _player()
	var gun: Weapon = player.weapons.current
	var view: BakedWeaponView = gun.baked_view
	var initial: int = gun.instance.ammo_in_mag
	_step(player, 1, InputFrame.INSPECT)
	assert_eq(view.clip, &"inspect")
	_step(player, 1, InputFrame.FIRE)
	assert_eq(view.clip, &"fire")
	assert_eq(gun.instance.ammo_in_mag, initial - 1, "first shot commits on F1")
	_step(player, 59, InputFrame.FIRE)
	assert_eq(gun.instance.ammo_in_mag, initial - ceili(gun.data.rounds_per_minute / 60.0))
	_step(player, 120, InputFrame.FIRE)
	assert_eq(gun.instance.ammo_in_mag, 0)
	assert_eq(view.clip, &"reload_empty")
	_step(player, 151)
	assert_eq(gun.instance.ammo_in_mag, initial)
	assert_eq(view.clip, &"idle")


func test_hip_pose_keeps_the_muzzle_and_sight_below_the_crosshair_for_both_variants() -> void:
	for id: StringName in [&"rifle_ar", &"rifle_ar_reforged"]:
		var viewport: SubViewport = SubViewport.new()
		viewport.size = Vector2i(1280, 720)
		add_child_autofree(viewport)
		var player: Player = _player(id, viewport)
		var gun: Weapon = player.weapons.current
		_step(player, 30)
		gun.pose.update(1.0)
		# Let the skeleton apply its idle pose to the attached meshes.
		await wait_process_frames(2)
		var muzzle: Node3D = gun.baked_view.find_child("Muzzle", true, false)
		var hood: MeshInstance3D = gun.baked_view.find_child("ar17_hs510c_hood_low", true, false)
		var aim: Quaternion = player.camera.global_basis.orthonormalized().get_rotation_quaternion()
		var barrel: Quaternion = muzzle.global_basis.orthonormalized().get_rotation_quaternion()
		assert_lt(aim.angle_to(barrel), deg_to_rad(1.0), String(id) + " points straight ahead at the hip")
		for size: Vector2i in [Vector2i(960, 720), Vector2i(1280, 720), Vector2i(1680, 720)]:
			viewport.size = size
			for fov: int in range(70, 121):
				player.camera_rig._on_setting_changed(&"aim", &"fov", fov)
				gun.pose.update(1.0)
				_check_hip_framing(player.camera, muzzle, hood, "%s %s at %s degrees" % [id, size, fov])


func _check_hip_framing(camera: Camera3D, muzzle: Node3D, hood: MeshInstance3D, label: String) -> void:
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var tip: Vector2 = camera.unproject_position(muzzle.global_position) / size
	assert_between(tip.x, 0.50, 0.75, label + " muzzle sits to the right of centre")
	assert_between(tip.y, 0.53, 0.75, label + " muzzle sits below the crosshair and stays in frame")
	for corner: int in 8:
		var point: Vector3 = hood.to_global(hood.get_aabb().get_endpoint(corner))
		var screen: Vector2 = camera.unproject_position(point) / size
		assert_between(screen.x, 0.50, 0.99, label + " sight stays inside the right edge")
		assert_between(screen.y, 0.54, 0.90, label + " sight clears the central view and stays visible")


func test_reload_and_inspect_turn_about_the_shoulder_then_return_to_the_hip_pose() -> void:
	var player: Player = _player()
	var gun: Weapon = player.weapons.current
	var view: BakedWeaponView = gun.baked_view
	player.camera_rig._on_setting_changed(&"aim", &"fov", 110.0)
	gun.pose.update(1.0)
	var hip: Transform3D = view.transform
	var mount: Node3D = view.model.find_child("ar17_first_person", true, false)
	var joint: int = view.skeleton.find_bone("upper_arm.R")
	var shoulder: Vector3 = gun.to_local(view.skeleton.to_global(view.skeleton.get_bone_global_pose(joint).origin))
	for action: StringName in [&"reload", &"reload_empty", &"inspect"]:
		gun.instance.ammo_in_mag = 0 if action == &"reload_empty" else 3
		_step(player, 1, InputFrame.INSPECT if action == &"inspect" else InputFrame.RELOAD)
		assert_eq(view.clip, action)
		for frames: int in [1, 4, 10, 36, 48, 9]:
			_step(player, frames)
			gun.pose.update(frames * DT)
			var position_in_gun: Vector3 = gun.to_local(
				view.skeleton.to_global(view.skeleton.get_bone_global_pose(joint).origin)
			)
			assert_almost_eq(
				position_in_gun, shoulder, Vector3.ONE * 0.001, String(action) + " keeps the shoulder planted"
			)
		var gun_angle: Quaternion = gun.global_basis.orthonormalized().get_rotation_quaternion()
		var mount_angle: Quaternion = mount.global_basis.orthonormalized().get_rotation_quaternion()
		assert_lt(mount_angle.angle_to(gun_angle), deg_to_rad(0.1), "closeup uses the authored camera angle")
		_step(player, 110)
		assert_eq(view.clip, &"idle")
		gun.pose.update(1.0)
		assert_almost_eq(view.position, hip.origin, Vector3.ONE * 0.001)
		assert_lt(view.quaternion.angle_to(hip.basis.get_rotation_quaternion()), deg_to_rad(0.1))


func test_magazine_exchange_stays_below_the_player_camera_in_both_reloads() -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	add_child_autofree(viewport)
	var player: Player = _player(&"rifle_ar", viewport)
	var gun: Weapon = player.weapons.current
	for count: int in [5, 0]:
		gun.instance.ammo_in_mag = count
		_step(player, 1, InputFrame.RELOAD)
		_step(player, 49 if count else 61)
		await wait_process_frames(2)
		for fov: float in [70.0, 110.0, 120.0]:
			player.camera_rig._on_setting_changed(&"aim", &"fov", fov)
			gun.pose.update(1.0)
			var top: float = INF
			for suffix: String in ["", "_floorplate", "_top_prop", "_panel_l", "_panel_r"]:
				var part: MeshInstance3D = gun.baked_view.find_child("ar17_magazine%s_low" % suffix, true, false)
				for corner: int in 8:
					var point: Vector3 = part.to_global(part.get_aabb().get_endpoint(corner))
					top = minf(top, player.camera.unproject_position(point).y)
			assert_gt(top, float(viewport.size.y), "the exchange stays below the frame")
		_step(player, 155)


func test_closeup_turn_covers_the_same_angle_at_different_render_rates() -> void:
	var turn_at_30: float = 0.0
	for rate: int in [30, 60, 120]:
		var player: Player = _player()
		var gun: Weapon = player.weapons.current
		_step(player, 60)
		gun.pose.update(1.0)
		var hip: Quaternion = gun.baked_view.quaternion
		_step(player, 1, InputFrame.INSPECT)
		for frame: int in range(rate / 30):
			gun.pose.update(1.0 / rate)
		var turned: float = rad_to_deg(hip.angle_to(gun.baked_view.quaternion))
		assert_between(turned, 0.5, 3.0, "ease into the closeup over the first 33 ms")
		if rate == 30:
			turn_at_30 = turned
		assert_almost_eq(turned, turn_at_30, 0.02, "the rendered turn depends on elapsed time")
		gun.pose.update(1.0)
		var closeup: Quaternion = gun.baked_view.quaternion
		_step(player, 211)
		for frame: int in range(rate / 30):
			gun.pose.update(1.0 / rate)
		assert_almost_eq(rad_to_deg(closeup.angle_to(gun.baked_view.quaternion)), turn_at_30, 0.02)


func test_ads_centers_the_dot_and_keeps_the_players_camera_and_one_visible_pair_of_arms() -> void:
	var player: Player = _player()
	var gun: Weapon = player.weapons.current
	var view: BakedWeaponView = gun.baked_view
	_step(player, 60, InputFrame.ADS)
	gun.pose.update(1.0)
	player.weapons.arm_view.update_pose()
	var dot: Node3D = view.find_child("ReticleMount", true, false)
	var aim: Vector3 = player.camera.to_local(dot.global_position)
	assert_lt(Vector2(aim.x, aim.y).length(), 0.002)
	assert_lt(aim.z, -player.camera.near)
	assert_eq(get_viewport().get_camera_3d(), player.camera)
	assert_false(player.weapons.arm_view.mesh.visible)
	var arms: Array[Node] = view.find_children("arms_placeholder_*", "MeshInstance3D", true, false)
	assert_eq(arms.size(), 2)
	for arm: Node3D in arms:
		assert_true(arm.is_visible_in_tree())
	_step(player, 1, InputFrame.INSPECT)
	_step(player, 210)
	assert_eq(view.clip, &"idle")


func test_visible_dot_follows_the_gameplay_aim_through_animated_sway_and_camera_kick() -> void:
	for id: StringName in [&"rifle_ar", &"rifle_ar_reforged"]:
		var player: Player = _player(id)
		await get_tree().physics_frame
		var gun: Weapon = player.weapons.current
		var dot: ReflexReticle = gun.baked_view.find_child("Reticle", true, false) as ReflexReticle
		gun.pose.update(1.0)
		assert_false(dot.is_visible_in_tree(), "the aim ray misses the lens at the hip")
		_step(player, 60, InputFrame.ADS)
		gun.pose.update(1.0)
		var min_angle: float = INF
		var max_angle: float = 0.0
		for frame: int in 60:
			_step(player, 1, InputFrame.ADS)
			await get_tree().process_frame
			player.camera.rotate_x(deg_to_rad(0.75 * sin(frame * 0.2)))
			gun.pose.update(DT)
			var line: Vector3 = player.camera.global_position.direction_to(dot.global_position)
			var aim: Vector3 = -PlayerCamera.aim_of(player.camera).z
			var lens_line: Vector3 = player.camera.global_position.direction_to(dot.lens.global_position)
			var lens_angle: float = rad_to_deg(aim.angle_to(lens_line))
			min_angle = minf(min_angle, lens_angle)
			max_angle = maxf(max_angle, lens_angle)
			assert_true(dot.is_visible_in_tree(), "the ray passes through the raised sight")
			assert_lt(rad_to_deg(aim.angle_to(line)), 0.01, "the rendered dot follows the shot axis")
		assert_gt(max_angle - min_angle, 0.3, "the glass moved relative to game aim")
		var origin: Vector3 = player.camera.global_position
		var sight_line: Vector3 = origin.direction_to(dot.global_position)
		var spread: float = gun.get_current_spread()
		watch_signals(gun)
		_step(player, 1, InputFrame.ADS | InputFrame.FIRE)
		assert_signal_emit_count(gun, "traced", 1, "the shot hit the wall in the match")
		if get_signal_emit_count(gun, "traced") == 1:
			var impact: Vector3 = get_signal_parameters(gun, "traced")[0]
			assert_lte(rad_to_deg(sight_line.angle_to(origin.direction_to(impact))), spread + 0.01)


func test_dot_disappears_at_the_concave_edge_of_the_glass() -> void:
	var player: Player = _player()
	var dot: ReflexReticle = player.weapons.current.baked_view.find_child("Reticle", true, false)
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	# The right edge bends inward between the upper and lower portions of the glass.
	for x: float in [0.01490, 0.015035]:
		camera.global_position = dot.lens.to_global(Vector3(x, -0.001834, 0.2))
		camera.look_at(dot.lens.to_global(Vector3(x, -0.001834, 0.0)))
		dot.align_to(camera)
		assert_eq(dot.visible, x < 0.015, "draw the dot only on the glass")


func test_worn_cuffs_follow_the_animated_wrists_during_inspection() -> void:
	var player: Player = _player()
	var arms: PlayerArmView = player.weapons.arm_view
	var view: BakedWeaponView = player.weapons.current.baked_view
	var look: CharacterLook = CharacterLook.new()
	look.slots[&"vest"] = {"visual_id": &"vest_heavy", "rarity": &"legendary"}
	arms.apply_look(look)
	_step(player, 1, InputFrame.INSPECT)
	_step(player, 48)
	arms.update_pose()
	for side: String in ["R", "L"]:
		var joint: int = view.skeleton.find_bone("hand." + side)
		var target: Vector3 = view.skeleton.to_global(view.skeleton.get_bone_global_pose(joint).origin)
		var wrist: int = arms.skeleton.find_bone("hand_" + side)
		var worn: Vector3 = arms.skeleton.to_global(arms.skeleton.get_bone_global_pose(wrist).origin)
		assert_almost_eq(worn, target, Vector3.ONE * 0.002, "gear stays on the visible wrist")


func test_limited_reserve_and_reload_speed_modifier_share_the_seat_event() -> void:
	var player: Player = _player()
	var gun: Weapon = player.weapons.current
	gun.item = ItemInstance.new({"aff": [["reload_pct", 5, 1.0]]})
	gun.instance.ammo_in_mag = 1
	gun.instance.ammo_reserve = 2
	_step(player, 1, InputFrame.RELOAD)
	var multiplier: float = gun._reload_duration / gun.data.reload_time
	assert_lt(multiplier, 1.0)
	var seated_frame: int = ceili(80.0 * multiplier)
	_step(player, seated_frame - 2)
	assert_eq(gun.instance.ammo_in_mag, 1)
	_step(player, 1)
	assert_eq(gun.instance.ammo_in_mag, 3)
	assert_eq(gun.instance.ammo_reserve, 0)
	_step(player, 121)
	assert_false(gun.is_reloading())
	assert_eq(gun.instance.ammo_in_mag, 3)


func test_hitstop_holds_the_visible_skeleton_while_the_shot_still_commits() -> void:
	var player: Player = _player()
	var gun: Weapon = player.weapons.current
	_step(player, 1, InputFrame.INSPECT)
	_step(player, 18)
	var skel: Skeleton3D = gun.baked_view.skeleton
	var wrist: int = skel.find_bone("hand.L")
	var before: Transform3D = skel.get_bone_global_pose(wrist)
	var count: int = gun.instance.ammo_in_mag
	player.weapons.hold(0.025)
	_step(player, 1, InputFrame.FIRE)
	assert_eq(gun.instance.ammo_in_mag, count - 1)
	assert_true(skel.get_bone_global_pose(wrist).is_equal_approx(before), "visible wrist stays frozen")
	player.weapons._process(0.03)
	_step(player, 1)
	assert_false(skel.get_bone_global_pose(wrist).is_equal_approx(before), "baked arm resumes")
