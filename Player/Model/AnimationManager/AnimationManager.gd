class_name AnimationManager
extends Node

@export var cursor_responsiveness := 30.0

@onready var locomotion_animation_player: AnimationPlayer = $LocomotionAnimator
@onready var torso_animation_player: AnimationPlayer = $TorsoAnimator

var _skeleton: Skeleton3D
var _visual_pivot: Node3D


var _locomotion_buffer := ILocomotionSet.LocomotionResult.new() # Stores LocomotionSet data for current heading

var _locom_angle_compensation_base: float = 0.0 ### When locomotion animation switches - what is the base angle the switching starts from
var _locom_blend_time_remaining: float = 0.0
var _locom_blend_duration: float = 0.0

var _locom_blend_from_angle: float = 0.0


const REVERSAL_ANGLE_THRESHOLD := PI * 0.85
const MAX_COMPENSATION_RAD := PI * 0.5


func init(visual_pivot: Node3D, skeleton: Skeleton3D):
	_visual_pivot = visual_pivot
	_skeleton = skeleton

### TODO: Split into smaller functions
func update_locomotion(
	moveset: ILocomotionSet,
	world_velocity: Vector3,
	facing_basis: Basis,
	delta: float
) -> void:
	var local_velocity: Vector3 = facing_basis.inverse() * world_velocity
	var movement_angle: float = atan2(local_velocity.x, -local_velocity.z)
	
	var curr_anim_name: String = _locomotion_buffer.animation_name
	var curr_anim_angle: float = _locomotion_buffer.angle_rad
	var curr_anim_heading: float = _locomotion_buffer.heading_rad
	moveset.update_motion_data(movement_angle, _locomotion_buffer)
	var new_anim_name: String = _locomotion_buffer.animation_name
	var new_anim_angle: float = _locomotion_buffer.angle_rad
	var new_anim_heading: float = _locomotion_buffer.heading_rad
	
	# Simplified animation switch
	if curr_anim_name != new_anim_name:
		var blend_time: float = moveset.animation_blending_time
		var heading_delta: float = angle_difference(curr_anim_heading, new_anim_heading)
		
		_locom_blend_from_angle = heading_delta
		_locom_blend_duration = blend_time
		_locom_blend_time_remaining = blend_time
		
		_play_synced(new_anim_name, blend_time)
		print("New animation: ", new_anim_name)
	
	# Sub-threshold rotation compensation
	var animation_angle_delta = _calc_angular_compensation(
			_locom_blend_duration,
			_locom_blend_time_remaining,
			_locom_blend_from_angle)
	_locom_blend_time_remaining = maxf(_locom_blend_time_remaining - delta, 0.0)
	
	# Animation-switch rotation compensation
	var facing_angle_delta = angle_difference(movement_angle, new_anim_angle)
	
	var LOCOM_HEADING_CORRECTION_THRESHOLD = deg_to_rad(90) ### TODO: probably add as a parameter to the LocomotionSet, but in general 90 feels ok
	var LOCOM_HEADING_FALLOFF = deg_to_rad(30.0) ### TODO: consider parametrizing after checking with other animations
	var overshoot: float = absf(_locom_blend_from_angle) - LOCOM_HEADING_CORRECTION_THRESHOLD
	var correction_scale: float = 1.0 - clampf(overshoot / LOCOM_HEADING_FALLOFF, 0.0, 1.0)
	var complete_angle_delta = facing_angle_delta - animation_angle_delta * correction_scale

	var t: float = 1.0 - exp(-cursor_responsiveness * delta) # Rotation decay rate, ### TODO: might be simplified
	_visual_pivot.rotation.y = lerp_angle(_visual_pivot.rotation.y, complete_angle_delta, t)


### Review
func _calc_angular_compensation(
	blend_duration: float,
	blend_time_remaining: float,
	curr_blend_ang_compensation: float
) -> float:
	if blend_duration <= 0.0 or blend_time_remaining <= 0.0:
		return 0.0
	var progress: float = 1.0 - (blend_time_remaining / blend_duration)
	return curr_blend_ang_compensation * (1.0 - smoothstep(0.0, 1.0, progress))


func _update_speed_scaling(char_speed: float, anim_move_speed: float, delta: float) -> void:
	if anim_move_speed <= 0.001:
		locomotion_animation_player.speed_scale = 1.0
		return

	var target_scale := char_speed / anim_move_speed
	locomotion_animation_player.speed_scale = move_toward(
		locomotion_animation_player.speed_scale,
		target_scale,
		delta
	)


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
