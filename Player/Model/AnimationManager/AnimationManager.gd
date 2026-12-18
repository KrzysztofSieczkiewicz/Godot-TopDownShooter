class_name AnimationManager
extends Node

@onready var locomotion_animation_player: AnimationPlayer = $LocomotionAnimator
@onready var torso_animation_player: AnimationPlayer = $TorsoAnimator

var _skeleton: Skeleton3D
var _visual_pivot: Node3D


var _locomotion_buffer := ILocomotionSet.LocomotionResult.new() # Stores LocomotionSet data for current heading


func init(visual_pivot: Node3D, skeleton: Skeleton3D):
	_visual_pivot = visual_pivot
	_skeleton = skeleton


func update_locomotion(
	moveset: ILocomotionSet,
	world_velocity: Vector3, 
	facing_basis: Basis,
	delta: float):
	
	var old_animation = _locomotion_buffer.animation_name
	
	var local_velocity = facing_basis.inverse() * world_velocity
	var current_move_angle = atan2(local_velocity.x, -local_velocity.z)
	
	moveset.update_motion_data(current_move_angle, _locomotion_buffer)
	#var compensation_angle_rad = wrapf(move_angle_rad - _locomotion_buffer.angle_rad, -PI, PI)
	
	var mesh_offset = -1 * wrapf(current_move_angle - _locomotion_buffer.angle_rad, -PI, PI)
		
	var new_rotation_rad = adjust_mesh_rotation(
		mesh_offset,
		_visual_pivot.rotation.y,
		10,
		delta)
	
	_visual_pivot.rotation.y = new_rotation_rad
	
	_update_speed_scaling(world_velocity.length(), _locomotion_buffer.speed)
	if _locomotion_buffer.animation_name != old_animation:
		_play_synced(_locomotion_buffer.animation_name, moveset.animation_blending_time)


# TODO: make frame independent
func _update_speed_scaling(char_speed: float, anim_move_speed: float):
	if anim_move_speed <= 0.001: 
		locomotion_animation_player.speed_scale = 1.0
		return
	
	var target_scale = char_speed / anim_move_speed
	
	locomotion_animation_player.speed_scale = move_toward(
		locomotion_animation_player.speed_scale, 
		target_scale, 
		0.05
	)


# TODO: work on this - most calculations overlap with update_locomotion
# TODO: organize the code around moving the mesh as skeleton children
func adjust_mesh_rotation(
	target_angle_rad: float,  # desired rotation
	current_rot_rad: float,   # current mesh rotation
	responsitivity_coeff: float, # how responsive should the rotation be
	delta: float) -> float:
	
	return lerp_angle(
		current_rot_rad, 
		target_angle_rad,
		responsitivity_coeff * delta
	)
	
func _damp_angle(current: float, target: float, stiffness: float, delta: float) -> float:
	var weight := 1.0 - exp(-stiffness * delta)
	return lerp_angle(current, target, weight)


func _play_synced(anim_name: String, blending_time: float = 0.0):
	var current_name := locomotion_animation_player.current_animation
	var full_name: String = "Humanoid_normal/" + anim_name # var full_name: String = anim_prefix + anim_name
	
	if current_name == full_name:
		return
	
	var anim_phase := 0.0
	if current_name:
		var current_length: float = locomotion_animation_player.current_animation_length
		if current_length > 0.0001:
			anim_phase = fposmod(locomotion_animation_player.current_animation_position / current_length, 1.0)

	locomotion_animation_player.play(full_name, blending_time)

	var next_anim := locomotion_animation_player.get_animation(full_name)
	if next_anim:
		locomotion_animation_player.seek(anim_phase * next_anim.length, true)
