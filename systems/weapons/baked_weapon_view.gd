## Plays the first-person baked rig on the owning weapon's physics clock. Shared animation resources are read-only.
class_name BakedWeaponView
extends Node3D

# Unit-depth half extents of the 110° horizontal, 16:9 review frame.
const HIP_HALF_WIDTH: float = tan(deg_to_rad(110.0) * 0.5)
const HIP_HALF_HEIGHT: float = HIP_HALF_WIDTH * 9.0 / 16.0
const CLOSEUP_BLEND_SECONDS: float = 0.15
const CLOTH: AudioStream = preload("res://assets/audio/reload.wav")
const CUES: Dictionary[StringName, AudioStream] = {
	&"equip_cloth": CLOTH,
	&"inspect_cloth": CLOTH,
	&"sleeve_move": CLOTH,
	&"glove_shift": CLOTH,
	&"grip_contact": preload("res://assets/audio/reload_shell_in.wav"),
	&"prop_out": preload("res://assets/audio/reload_mag_out.wav"),
	&"prop_seat": preload("res://assets/audio/reload_mag_in.wav"),
	&"action_tick": preload("res://assets/audio/reload_bolt.wav"),
}

## Local offset from the authored pose while the gun is held at the hip.
@export var hip_offset: Vector3 = Vector3.ZERO

var weapon: Weapon
var clip: StringName = &"idle"
var pending_shot: bool = false
var pose_held: bool = false
var _seated: bool = false
var _start_next: bool = true
var _speed: float = 1.0
var _hip_progress: float = 1.0
var _hip: Transform3D
var _ads: Transform3D
var _camera_rest: Transform3D
var _shoulder: Vector3
var _show_arms: bool = true
var _forearms: PackedInt32Array = []
var _wrists: PackedInt32Array = []
var _held_bones: Array[Transform3D] = []
var _held_root: Transform3D
var _arm_meshes: Array[Node3D] = []
@onready var presentation: Node3D = $Model/AR17/Presentation
@onready var model: Node3D = $Model
@onready var tree: AnimationTree = $AnimationTree
@onready var playback: AnimationNodeStateMachinePlayback = tree.get(&"parameters/playback")
@onready var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
@onready var camera_bone: int = skeleton.find_bone("camera")
@onready var _reticle: ReflexReticle = model.find_child("Reticle", true, false) as ReflexReticle


func bind(owner_weapon: Weapon) -> void:
	weapon = owner_weapon
	_held_bones.resize(skeleton.get_bone_count())
	var mount: Node3D = model.find_child("ar17_first_person", true, false) as Node3D
	_hip = (global_transform.affine_inverse() * mount.global_transform).affine_inverse()
	_hip.origin -= weapon.data.hip_position
	var dot: Node3D = model.find_child("ReticleMount", true, false) as Node3D
	var aim_point: Vector3 = to_local(dot.global_position)
	_ads = Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.28) - aim_point - weapon.data.ads_position)
	_camera_rest = skeleton.get_bone_global_pose(camera_bone)
	var shoulder: int = skeleton.find_bone("upper_arm.R")
	_shoulder = to_local(skeleton.to_global(skeleton.get_bone_global_rest(shoulder).origin))
	for arm: Node in model.find_children("arms_placeholder_*", "MeshInstance3D", true, false):
		_arm_meshes.append(arm as Node3D)
	for side: String in ["R", "L"]:
		_forearms.append(skeleton.find_bone("forearm." + side))
		_wrists.append(skeleton.find_bone("hand." + side))
	place(0.0, 1.0)


func place(ads: float, delta: float) -> void:
	var closeup: bool = weapon.is_reloading() or clip == &"inspect"
	_hip_progress = move_toward(_hip_progress, 0.0 if closeup else 1.0, delta / CLOSEUP_BLEND_SECONDS)
	var hip_weight: float = smoothstep(0.0, 1.0, _hip_progress)
	var pose: Transform3D = _hip.translated(_framed_hip_offset())
	pose.basis = _hip.basis.slerp(Basis.IDENTITY, hip_weight)
	# Turn the arms and rifle around the body-side shoulder throughout the close-up.
	pose.origin += _shoulder - pose.basis * _shoulder
	transform = pose.interpolate_with(_ads, ads)
	_reticle.align_to(weapon.camera)


func _framed_hip_offset() -> Vector3:
	if not weapon.camera or not weapon.camera.is_inside_tree():
		return hip_offset
	var projection: Projection = weapon.camera.get_camera_projection()
	# Keep the muzzle to the right and below centre even at the narrowest settings.
	var width: float = clampf(1.0 / (projection.x.x * HIP_HALF_WIDTH), 0.40, 1.0)
	var height: float = clampf(1.0 / (projection.y.y * HIP_HALF_HEIGHT), 0.70, 1.0)
	return hip_offset * Vector3(width, height, height)


func set_arms(shown: bool) -> void:
	if shown == _show_arms:
		return
	_show_arms = shown
	for arm: Node3D in _arm_meshes:
		arm.visible = shown


func wrist_pose(side: int) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_wrists[side])


## Aligns a shared cosmetic attachment to the animated wrist, retaining the shared arm's length.
func worn_forearm(side: int, wrist_offset: Vector3) -> Transform3D:
	var forearm: Transform3D = skeleton.get_bone_global_pose(_forearms[side])
	var wrist: Vector3 = skeleton.get_bone_global_pose(_wrists[side]).origin
	var axis: Vector3 = (wrist - forearm.origin).normalized()
	var basis: Basis = forearm.basis.orthonormalized()
	basis = Basis(Quaternion((basis * wrist_offset).normalized(), axis)) * basis
	return skeleton.global_transform * Transform3D(basis, wrist - basis * wrist_offset)


func camera_delta() -> Transform3D:
	return _camera_rest.affine_inverse() * skeleton.get_bone_global_pose(camera_bone)


func play(action: StringName, speed: float = 1.0) -> void:
	pending_shot = false
	_seated = false
	_speed = speed
	clip = action
	_start_next = true


func clip_length(action: StringName) -> float:
	var node: AnimationNodeAnimation = (
		(tree.tree_root as AnimationNodeStateMachine).get_node(action) as AnimationNodeAnimation
	)
	return tree.get_animation(node.animation).length


func start_shot() -> void:
	play(&"fire")
	pending_shot = true


func hold_pose(hold: bool) -> void:
	pose_held = hold
	if hold:
		_held_root = presentation.transform
		for i: int in _held_bones.size():
			_held_bones[i] = skeleton.get_bone_pose(i)


func advance(delta: float) -> void:
	if _start_next:
		_start_next = false
		if clip == &"idle" and playback.is_playing():
			playback.travel(clip)
		else:
			playback.start(clip, true)
		tree.advance(0.0)
	tree.advance(delta * _speed)
	if pose_held:
		presentation.transform = _held_root
		for i: int in _held_bones.size():
			skeleton.set_bone_pose(i, _held_bones[i])


func animation_event(action: StringName, cue: StringName) -> void:
	if not weapon.active or action != clip:
		return
	if cue == &"shot_commit":
		if pending_shot and weapon.can_fire() and weapon.instance.ammo_in_mag > 0:
			pending_shot = false
			weapon.fire()
	elif cue == &"reload_commit":
		if weapon.is_reloading() and not _seated:
			_seated = true
			weapon.commit_magazine()
	elif CUES.has(cue):
		weapon.pose.play_mech(CUES[cue])


func clip_finished(action: StringName) -> void:
	if action != clip:
		return
	if action == &"reload" or action == &"reload_empty":
		weapon.state = Weapon.State.IDLE
	play(&"idle")
