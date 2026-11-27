class_name CamRig
extends Node3D
## The camera: above and behind, looking down at about 52 degrees. It follows whoever's in focus; Q and E turn it,
## the wheel zooms, WASD (or the arrow keys) slide it about, and it drifts back to the party when you move them.

var cam: Camera3D
var focus := Vector3.ZERO
var pan := Vector3.ZERO
var yaw := deg_to_rad(45.0)
var yaw_goal := deg_to_rad(45.0)
var dist := 13.0
var dist_goal := 13.0
const PITCH := deg_to_rad(52.0)


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 400.0
	add_child(cam)


func snap_to(p: Vector3) -> void:
	focus = p
	pan = Vector3.ZERO
	place()


func _process(delta: float) -> void:
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	if move != Vector3.ZERO:
		pan += move.normalized().rotated(Vector3.UP, yaw) * delta * 14.0
	yaw = lerp_angle(yaw, yaw_goal, minf(1.0, delta * 8.0))
	dist = lerpf(dist, dist_goal, minf(1.0, delta * 8.0))
	place()


func place() -> void:
	var c := focus + pan
	var back := Vector3(0, sin(PITCH), cos(PITCH)).rotated(Vector3.UP, yaw) * dist
	position = c
	cam.position = back
	cam.look_at(c + Vector3(0, 0.6, 0), Vector3.UP)


func turn(steps: int) -> void:
	yaw_goal += steps * deg_to_rad(45.0)


func zoom(d: float) -> void:
	dist_goal = clampf(dist_goal + d, 8.0, 30.0)


## The way the camera looks, flat on the ground: walls between it and the party fade.
func flat_forward() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, yaw)
