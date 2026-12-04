## Exercises the imported animation events through the production player, input frames and weapon slots.
extends GutTest

const MATCH: PackedScene = preload("res://systems/game/game_session.tscn")
const DT: float = 1.0 / 60.0


func _player(id: StringName = &"rifle_ar") -> Player:
	var session: GameSession = MATCH.instantiate()
	session.profile_id = &""
	session.rng_seed = 7
	session.starting_loadout = [Content.weapon(&"pistol_service"), Content.weapon(id)]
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
