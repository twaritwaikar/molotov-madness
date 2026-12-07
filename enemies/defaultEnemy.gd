extends CharacterBody3D

const default_speed = 15

@export var speed = default_speed
@export_enum("default", "crazy") var enemy_type = "default"
@export_node_path("CharacterBody3D") var targetCharacter
var target:CharacterBody3D
var isHit = false
var initial_velocity
var time_until_death = 1.5
var total_time_until_death = time_until_death

func _ready():	
	if(OS.get_name()!="Android"):
		$OmniLight3D.queue_free()
	if(enemy_type=="default"):
		target = get_node(targetCharacter)
	if(enemy_type=="crazy"):
		velocity = ($moveTarget.position - position).normalized() * speed
		initial_velocity = velocity
	
#func _input(event):
	#if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		#burn()

func _physics_process(delta):
	#if(enemy_type == "crazy"):
		#if(is_any_colliding()):
			#rotate_y(randf_range(PI/2, 1.5*PI))
			#velocity = ($moveTarget.position - position).normalized() * speed
	if(enemy_type == "default"):
		# The player is freed when it dies, while burning enemies still run.
		if(isHit) and is_instance_valid(target) and target.is_inside_tree() and !target.is_queued_for_deletion():
			velocity = target.position - position
			velocity.y = 0
	#print(velocity, target.position, position, target.position - position)
	velocity = velocity.normalized()
	velocity = velocity * speed

func _process(delta):
	# look_at fails (and logs an error) when the target is too close: enemies standing still,
	# or slowing to a stop while they burn.
	if velocity.length_squared() > 0.0001:
		$MeshInstance3D.look_at(position - velocity)

	var collision = move_and_collide(velocity*delta)
	if collision:
		var shape = collision.get_collider_shape()
		if(enemy_type == "crazy"):
			var x = randf_range(0, 1000)
			velocity = initial_velocity.rotated(Vector3(0, 1, 0), x).normalized() * speed
	
	if(isHit):
		time_until_death -= delta
		$MeshInstance3D.get_surface_override_material(0).albedo_color.a = time_until_death/total_time_until_death
		speed = default_speed * pow(time_until_death/total_time_until_death, 2.0)
		if(time_until_death < 0.5):
			if !$DeathAudioStream.is_playing():
				$DeathAudioStream.play()
		if(time_until_death < 1.0):
			if !$HurtAudioStream.is_playing():
				$HurtAudioStream.play()
			$Fire/GPUParticles3D.emitting = false
		#$MeshInstance3D.get_surface_override_material(0).albedo_color.a = 0
		#$MeshInstance3D.surface_material_override.albedo_color.a = lerp($MeshInstance3D.surface_material_override.albedo_color.a, 0, 0.05)
		if(time_until_death <= 0):
			queue_free()
		

func is_burning():
	return isHit

func burn():
	$Fire/GPUParticles3D.emitting = true
	if !$BurnAudioStream.is_playing():
		$BurnAudioStream.play()
	isHit = true

func _on_body_entered(body):
	if body.get_meta("is_player", false) == true:
		if is_burning():
			State.decrease_health_by(20, State.Cause.CREATURE)
		else:
			State.decrease_health_by(10, State.Cause.CREATURE)
