class_name ShotTrail
extends Trail3D
## A fading ribbon that follows a shot along its path, GAME.md 5.3: a boomerang's arc drawn behind
## it so the curve reads at a glance, see [BulletArt]. A flat band laid by the engine through where
## the shot has been, brightest at the head and fading to nothing at the tail; once the shot is
## gone it drains the tail and frees itself. It only follows -- nothing of the shot's own, so it
## runs on every machine the same, host and client puppet alike.

## How long a stretch of the band lasts, in seconds, how wide it is at the head, and how bright.
const LIFE := 0.2
const WIDTH := 0.32
const ALPHA := 0.5

var _target: Node3D


## Lays a trail of [param color] under [param parent] that follows [param target] until it is gone.
static func follow(parent: Node, target: Node3D, color: Color) -> ShotTrail:
	var trail := ShotTrail.new()
	trail.name = "ShotTrail"
	trail._target = target
	trail.lifetime = LIFE
	# Flat on the table, as the shot flies, rather than turned to face the camera: across the way it
	# looks, which is the way the shot goes, see [method PrismRibbon.heading].
	trail.mesh_alignment = LineBase3D.MESH_ALIGNMENT_LOCAL
	trail.width = WIDTH
	# Both along the band from its head, where the shot is, to its tail.
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.0))
	trail.width_curve = taper
	var fade := Gradient.new()
	fade.set_color(0, Color(color, ALPHA))
	fade.set_color(1, Color(color, 0.0))
	trail.color_gradient = fade
	var material := SpawnRing.glow(color, ALPHA)
	material.vertex_color_use_as_albedo = true
	trail.material_override = material
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trail)
	trail.global_transform = Transform3D(Basis.IDENTITY, target.global_position)
	return trail


func _process(_delta: float) -> void:
	if is_instance_valid(_target) and _target.is_inside_tree():
		var at := _target.global_position
		global_transform = Transform3D(PrismRibbon.heading(basis, at - global_position), at)
	elif emitting:
		# The shot is gone: the tail drains so the trail fades out rather than vanishing at once.
		emitting = false
	elif get_current_length() <= 0.0:
		queue_free()
