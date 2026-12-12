class_name PrismRibbon
extends Trail3D
## The supporter pack's Prism trail, GAME.md 10.8: a thin ribbon of light split into the colors of
## the spectrum across its width, laid along the kart's line where its exhaust has been and gone in
## under a second, narrower and fainter toward its tail, so a slide leaves an arc of rainbow on the
## felt; brighter in a drift. Light added over the table rather than particles: a band the engine
## lays where the exhaust has been, its spectrum painted across it by [constant SPECTRUM].
## Worked out on every screen from where the kart is, the look alone.

## How long a stretch of it lasts, in seconds; how far apart its points are laid, and how far a
## step may jump before it is taken for a kart put back on the floor and the ribbon starts again.
const LIFE := 0.85
const STEP := 0.15
const MOST_JUMP := 2.5
## How wide it is at the exhaust and how much of that it keeps at its tail, how strong it is
## driven and drifting, and how quickly it eases between the two.
const WIDE := 0.55
const TAIL := 0.45
const DRIVEN := 0.55
const DRIFTING := 0.8
const EASE := 4.0
## The spectrum across it, outside edge to inside, and how much fainter its two outer bands are.
const BANDS: Array[Color] = [
	Color(1.0, 0.2, 0.2),
	Color(1.0, 0.55, 0.15),
	Color(1.0, 0.9, 0.2),
	Color(0.3, 0.9, 0.35),
	Color(0.25, 0.55, 1.0),
	Color(0.6, 0.3, 1.0),
]
const EDGE := 0.6
## The paint, which lays the spectrum across the band and fades it toward the tail.
const SPECTRUM: Shader = preload("res://scenes/kart/prism_ribbon.gdshader")

## Whether the kart is drifting, which the exhaust says, see [method ExhaustSmoke.update_state].
var drifting := false
var _strength := DRIVEN
## Where the exhaust was the frame before; nowhere yet at first.
var _last := Vector3.INF


func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_alignment = LineBase3D.MESH_ALIGNMENT_LOCAL
	tiling_mode = LineBase3D.TILING_MODE_STRETCH
	lifetime = LIFE
	min_section_length = STEP
	width = WIDE
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, TAIL))
	width_curve = taper
	var paint := ShaderMaterial.new()
	paint.shader = SPECTRUM
	var colors := PackedVector3Array()
	for band: Color in BANDS:
		colors.append(Vector3(band.r, band.g, band.b))
	paint.set_shader_parameter(&"bands", colors)
	paint.set_shader_parameter(&"edge", EDGE)
	material_mode = LineBase3D.MATERIAL_MODE_CUSTOM
	material = paint
	color = Color(1.0, 1.0, 1.0, _strength)


func _process(delta: float) -> void:
	var holder := get_parent() as Node3D
	if holder == null or not holder.is_inside_tree():
		return
	step(delta, holder.global_position)


## One frame of [param delta] seconds with the exhaust at [param at]: the ribbon's head moved there,
## brighter or fainter as the kart drifts or not, and started again after a jump too far to drive.
func step(delta: float, at: Vector3) -> void:
	_strength = lerpf(_strength, DRIFTING if drifting else DRIVEN, 1.0 - exp(-EASE * delta))
	color = Color(1.0, 1.0, 1.0, _strength)
	if _last.is_finite() and _last.distance_to(at) > MOST_JUMP:
		clear()
	global_transform = Transform3D(PrismRibbon.heading(basis, at - _last), at)
	_last = at


## Which way a flat trail of the engine's faces when it has moved [param moved] since it last faced
## [param was]: along the move, flat on the table, as the trail lays its width across the way the
## node looks; still the same way when it hardly moved.
static func heading(was: Basis, moved: Vector3) -> Basis:
	moved.y = 0.0
	if not moved.is_finite() or moved.length_squared() < 0.000001:
		return was
	return Basis.looking_at(moved, Vector3.UP, true)
