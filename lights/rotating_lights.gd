extends Node3D

@export var speed = 10
# Called when the node enters the scene tree for the first time.
func _ready():
	if State.is_compat:
		# The Compatibility renderer (web) shows shadow acne on the walls with the default bias.
		$SpotLight3D.shadow_normal_bias = 4.0
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	rotate_y(10*delta)
	pass
