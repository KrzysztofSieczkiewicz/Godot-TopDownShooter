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

var _locom_blend_heading_delta: float = 0.0


const REVERSAL_ANGLE_THRESHOLD := PI * 0.85
const MAX_COMPENSATION_RAD := PI * 0.5


func init(visual_pivot: Node3D, skeleton: Skeleton3D):
	_visual_pivot = visual_pivot
	_skeleton = skeleton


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
	
	var heading_delta: float = angle_difference(curr_anim_heading, new_anim_heading)
	
	# Simplified animation switch
	if curr_anim_name != new_anim_name:
		var blend_time: float = moveset.animation_blending_time
		_locom_blend_heading_delta = angle_difference(curr_anim_heading, new_anim_heading)
		
		_locom_blend_from_angle = heading_delta
		_locom_blend_duration = blend_time
		_locom_blend_time_remaining = blend_time
		
		_play_synced(new_anim_name, blend_time)
	
	# Simplified sub-threshold movement compensation
	var animation_angle_delta = _calc_angular_compensation(
			_locom_blend_duration,
			_locom_blend_time_remaining,
			_locom_blend_from_angle)
	_locom_blend_time_remaining = maxf(_locom_blend_time_remaining - delta, 0.0)
	#print("Animation delta: ", animation_angle_delta)
	
	var facing_angle_delta = angle_difference(movement_angle, new_anim_angle)
	#print("Facing delta: ", facing_angle_delta)
	
	var complete_angle_delta: float
	if absf(_locom_blend_heading_delta) > deg_to_rad(60):
		print("Threshold crossed, complete angle: ", complete_angle_delta)
		complete_angle_delta = wrapf(facing_angle_delta, -PI, PI)
	else:
		print("Threshold not")
		complete_angle_delta = facing_angle_delta - animation_angle_delta
	#var complete_angle_delta = clampf(facing_angle_delta - animation_angle_delta, -PI*0.5, PI*0.5)
	#var complete_angle_delta = facing_angle_delta - animation_angle_delta
	
	var t: float = 1.0 - exp(-cursor_responsiveness * delta)
	_visual_pivot.rotation.y = lerp_angle(_visual_pivot.rotation.y, complete_angle_delta, t)



func update_locomotion_semi_old(
	moveset: ILocomotionSet,
	world_velocity: Vector3, 
	facing_basis: Basis,
	delta: float
) -> void:
	var curr_anim_name: String = _locomotion_buffer.animation_name
	var curr_anim_angle: float = _locomotion_buffer.angle_rad
	var curr_anim_heading: float = _locomotion_buffer.heading_rad
	
	var local_velocity: Vector3 = facing_basis.inverse() * world_velocity
	var movement_angle: float = atan2(local_velocity.x, -local_velocity.z)
	
	moveset.update_motion_data(movement_angle, _locomotion_buffer)
	var new_anim_name: String = _locomotion_buffer.animation_name
	var new_anim_angle: float = _locomotion_buffer.angle_rad
	var new_anim_heading: float = _locomotion_buffer.heading_rad
	
	var heading_angle_delta: float
	
	if curr_anim_name != new_anim_name:
		var blend_time: float = moveset.animation_blending_time ### TODO: handle moveset changing
		
		### Confirmed that calculates properly - by what angle must the animation be rotated to preserve "animation heading"
		heading_angle_delta = angle_difference(curr_anim_heading, new_anim_heading)
		
		var active_comp: float = _calc_angular_compensation(
			_locom_blend_duration,
			_locom_blend_time_remaining,
			_locom_angle_compensation_base)
		
		_locom_blend_duration = blend_time
		_locom_blend_time_remaining = blend_time
		_locom_angle_compensation_base = wrapf(active_comp - heading_angle_delta, -PI, PI)
		_play_synced(new_anim_name, blend_time)
		
	var current_angle_compensation: float = _calc_angular_compensation(
		_locom_blend_duration, 
		_locom_blend_time_remaining, 
		_locom_angle_compensation_base
	)
	
	### Confirmed that calculates properly - values don't exceed expected values
	var animation_angle_delta = angle_difference(movement_angle, new_anim_angle)
		
	var travel_residual: float = angle_difference(_locomotion_buffer.angle_rad, movement_angle)
	var target_pivot_y = wrapf(-travel_residual + current_angle_compensation, -PI, PI)
	#var target_pivot_y = wrapf(current_angle_compensation - animation_angle_delta, -PI, PI)
	
	print("Current pivot: ", _visual_pivot.rotation.y)
	print("New pivot rot: ", target_pivot_y)
		
	var t: float = 1.0 - exp(-cursor_responsiveness * delta)
	_visual_pivot.rotation.y = lerp_angle(_visual_pivot.rotation.y, target_pivot_y, t)
	
	_locom_blend_time_remaining = maxf(_locom_blend_time_remaining - delta, 0.0)
	_update_speed_scaling(world_velocity.length(), _locomotion_buffer.speed, delta)



### TODO: introduce animation heading - in which direction (angle) is the animated person facing (for unrotated animation)
### Then you rotate only by "heading angle" difference instead of full rotation
func update_locomotion_old(
	moveset: ILocomotionSet,
	world_velocity: Vector3, 
	facing_basis: Basis,
	delta: float
) -> void:
	var local_velocity: Vector3 = facing_basis.inverse() * world_velocity
	var movement_angle: float = atan2(local_velocity.x, -local_velocity.z)
	
	var prev_anim_name: String = _locomotion_buffer.animation_name
	var prev_anim_angle: float = _locomotion_buffer.angle_rad
	moveset.update_motion_data(movement_angle, _locomotion_buffer)
	var new_anim_name: String = _locomotion_buffer.animation_name
	var new_anim_angle: float = _locomotion_buffer.angle_rad
	
	var current_angle_compensation: float = _calc_angular_compensation(
		_locom_blend_duration, 
		_locom_blend_time_remaining, 
		_locom_angle_compensation_base
	)
	
	# On animation change
	if new_anim_name != prev_anim_name:
		var blend_time: float = moveset.animation_blending_time ### TODO: handle moveset changing
		var angle_delta: float = angle_difference(new_anim_angle, prev_anim_angle)
		
		_locom_angle_compensation_base = _compute_next_compensation_base(
			current_angle_compensation,
			angle_delta
		)
		_locom_blend_duration = blend_time
		_locom_blend_time_remaining = blend_time
		current_angle_compensation = _calc_angular_compensation(
			_locom_blend_duration, 
			_locom_blend_time_remaining, 
			_locom_angle_compensation_base
		)
		_play_synced(new_anim_name, blend_time)
	
	# Compensate sub-animation-switch-angle movement
	var target_pivot_y: float = wrapf(
		-movement_angle + new_anim_angle + current_angle_compensation,
		-PI,
		PI
	)
	var t: float = 1.0 - exp(-cursor_responsiveness * delta)
	_visual_pivot.rotation.y = lerp_angle(_visual_pivot.rotation.y, target_pivot_y, t)
	
	_locom_blend_time_remaining = maxf(_locom_blend_time_remaining - delta, 0.0)
	_update_speed_scaling(world_velocity.length(), _locomotion_buffer.speed, delta)

### Rework and review again - you don't know what it does
func _compute_next_compensation_base(current_comp: float, slot_delta: float) -> float:
	# Near-180° flips sit on the ±PI ambiguity seam; let the animation crossfade carry them.
	if absf(slot_delta) >= REVERSAL_ANGLE_THRESHOLD:
		return 0.0

	var combined: float = wrapf(current_comp + slot_delta, -PI, PI)
	if absf(combined) >= REVERSAL_ANGLE_THRESHOLD:
		return signf(combined) * MAX_COMPENSATION_RAD

	return clampf(combined, -MAX_COMPENSATION_RAD, MAX_COMPENSATION_RAD)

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


func _progress_locomotion_angle_compensation(
	blend_duration: float,
	blend_time_remaining: float,
	curr_blend_heading_compensation: float
) -> float:
	if blend_duration <= 0.0 or blend_time_remaining <= 0.0:
		return 0.0
	var progress: float = 1.0 - (blend_time_remaining / blend_duration)
	return curr_blend_heading_compensation * (1.0 - smoothstep(0.0, 1.0, progress))

	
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
