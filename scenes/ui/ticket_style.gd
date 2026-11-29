class_name TicketStyle
extends StyleBox
## The house's ticket, GAME.md 8.1a: the shape every pane, button, box and question is cut from.
## A card of stock with its four corners notched inward the way a ticket is punched, a hairline of
## foil just inside its edge, the fine lines of [Engraving] under it where it asks for them, and
## across a pane with a header a perforation with a bite out of either side.
##
## Drawn rather than taken from a [StyleBoxFlat], which has no inward corner and no perforation.
## The shape and its lines are worked out once for a size and kept, so a control that is only
## redrawn pays for the drawing and not the geometry; a list's rows and a bar's tabs are several
## sizes a draw, so a few sizes are kept at once.

## How many straight pieces a notch, a bite and a chevron are drawn in.
const NOTCH_STEPS := 6
## The holes of a perforation: how far apart, how big, in what ink, in how many straight pieces
## each is drawn round, and how far out past it its edge fades, as an antialiased circle's does.
const HOLE_GAP := 9.0
const HOLE_RADIUS := 1.3
const HOLE_INK := Color(0.25, 0.24, 0.29)
const HOLE_STEPS := 10
const HOLE_SOFT := 1.0
## How far the hairline round a header or a body stops short of the bite at its perforation.
const FRAME_GAP := 3.0
## The lane chevron that says which control has the cursor: how far in from the left edge, how
## tall, how far apart the two of it are, and how thick.
const CHEVRON_AT := 13.0
const CHEVRON_HALF := 6.0
const CHEVRON_GAP := 7.0
const CHEVRON_WIDTH := 2.4
## How far in from the left edge the lane chevron reaches, its stroke included, for what stands on
## a ticket to keep clear of.
const CHEVRON_END := CHEVRON_AT + CHEVRON_GAP + CHEVRON_HALF * 0.85 + CHEVRON_WIDTH * 0.5
## How wide a ticket has to be to wear the chevron: on a button that is only a picture, a trash can
## or an arrow, the chevron would stand on the picture, and the gold round it says enough.
const CHEVRON_ROOM := 110.0
## How the waves across a header are laid: apart, high and long, see [method Engraving.waves].
const WAVE_GAP := 9.0
const WAVE_HEIGHT := 3.5
const WAVE_LENGTH := 130.0
## How many sizes are kept worked out at once.
const KEPT := 8
## How deep and how far apart the teeth of a torn edge are, for paper torn off the house's
## printer, see [member torn].
const TOOTH := 9.0

## The stock, and what it darkens or lightens to at the foot; clear for the same all the way.
@export var fill := HouseTheme.STOCK:
	set = _set_fill
@export var fill_low := Color(0.0, 0.0, 0.0, 0.0):
	set = _set_fill_low
## How deep a notch is cut into each corner, and whether the top two are cut at all: a pane hung
## under a row of tabs has its top edge to give to them.
@export var notch := 9.0:
	set = _set_notch
@export var notch_top := true:
	set = _set_notch_top
## Whether the corners on the left and on the right are notched: square on a side that runs off
## the edge of the screen, where a notch would be a corner nobody sees. And whether the foot's are,
## square for a ticket hung from under something, see [member notch_top].
@export var notch_left := true:
	set = _set_notch_left
@export var notch_right := true:
	set = _set_notch_right
@export var notch_bottom := true:
	set = _set_notch_bottom
## Torn along its top and its foot, the teeth of a printer's blade, rather than notched: a payout
## slip, GAME.md 8.1a.
@export var torn := false:
	set = _set_torn
## Its foot torn by hand rather than by the printer's blade, a strip having been torn off it, see
## [method hand_bite].
@export var foot_by_hand := false:
	set = _set_foot_by_hand
## Where perforations cross, down from the top, and how deep the bite out of either side is.
@export var perforations := PackedFloat32Array():
	set = _set_perforations
## Where tears run down, in from the left, a stub torn off along a line of holes: bitten out of the
## top and the foot as deep as [member bite], see [RainCheck].
@export var tears := PackedFloat32Array():
	set = _set_tears
@export var bite := 10.0:
	set = _set_bite
## The foil hairline inside the edge: round the header, above the first perforation, or round the
## whole ticket where there is none, and round the body under it; how far in it runs.
@export var frame := Color(0.0, 0.0, 0.0, 0.0):
	set = _set_frame
@export var frame_body := Color(0.0, 0.0, 0.0, 0.0):
	set = _set_frame_body
@export var frame_inset := 4.0:
	set = _set_frame_inset
## A line round the outside, the gold of the control with the cursor, and how thick.
@export var border := Color(0.0, 0.0, 0.0, 0.0):
	set = _set_border
@export var border_width := 2.0:
	set = _set_border_width
## The lane chevron at the left end, see [constant CHEVRON_AT]; clear for none.
@export var chevron := Color(0.0, 0.0, 0.0, 0.0):
	set = _set_chevron
## The engraving: its ink, how far down the waves across the head reach, and how big the seal in
## the top right corner is; nothing for either at zero.
@export var engraving := Color(0.0, 0.0, 0.0, 0.0):
	set = _set_engraving
@export var waves := 0.0:
	set = _set_waves
@export var seal := 0.0:
	set = _set_seal
## The license's long arcs rising off the foot, as on a document, GAME.md 9.4a.
@export var arcs := false:
	set = _set_arcs
## A soft shadow under the ticket, how far it spreads and how dark it is at its darkest.
@export var shadow := 0.0:
	set = _set_shadow
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.45):
	set = _set_shadow_color
## The texture over the stock, see [Surface], and how strongly it is laid; and the light falling
## on the ticket from its top left, see [method Surface.light]; nothing for none.
@export var surface := Surface.Kind.NONE:
	set = _set_surface
@export var surface_ink := 0.0:
	set = _set_surface_ink
@export var light := 0.0:
	set = _set_light

## What has been worked out, by size.
var _kept: Dictionary[Vector2, Dictionary] = {}
var _order: Array[Vector2] = []
## The shadow, drawn as a rounded box's soft one: its edge fades in one smooth run rather than in
## the steps a few grown copies of the outline made, which showed as bands.
var _shade: StyleBoxFlat


## A ticket of [param stock] with [param notch]-deep corners and content margins [param across]
## either side and [param down] above and below.
static func cut(stock: Color, notch_depth: float, across: float, down: float) -> TicketStyle:
	var style := TicketStyle.new()
	style.fill = stock
	style.notch = notch_depth
	style.content_margin_left = across
	style.content_margin_right = across
	style.content_margin_top = down
	style.content_margin_bottom = down
	return style


## The outline of a ticket [param size] big with its top left at the origin: [param depth]-deep
## notches, bites [param bite_depth] deep at [param bites] down either side, and the top corners
## left square without [param top_notched].
static func outline(
	size: Vector2,
	depth: float,
	bites := PackedFloat32Array(),
	bite_depth := 10.0,
	top_notched := true,
	serrated := false,
	left_notched := true,
	right_notched := true,
	bottom_notched := true,
	hand_foot := false,
	down_bites := PackedFloat32Array()
) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var n := clampf(depth, 0.0, minf(w, h) * 0.5 - 1.0)
	if serrated:
		n = TOOTH
	# A bite that would run into a notch is left out rather than cut across it.
	var kept := PackedFloat32Array()
	for y: float in bites:
		if y > n + bite_depth and y < h - n - bite_depth:
			kept.append(y)
	bites = kept
	var across := PackedFloat32Array()
	for x: float in down_bites:
		if x > n + bite_depth and x < w - n - bite_depth:
			across.append(x)
	across.sort()
	if serrated:
		return _torn_outline(size, bites, bite_depth, hand_foot)
	var points := PackedVector2Array()
	var right := right_notched and n > 0.0
	var left := left_notched and n > 0.0
	if top_notched and right:
		_arc(points, Vector2(w, 0.0), n, PI, PI * 0.5)
	else:
		points.append(Vector2(w, 0.0))
	for y: float in bites:
		_arc(points, Vector2(w, y), bite_depth, PI * 1.5, PI * 0.5)
	if right and bottom_notched:
		_arc(points, Vector2(w, h), n, PI * 1.5, PI)
	else:
		points.append(Vector2(w, h))
	for i: int in range(across.size() - 1, -1, -1):
		_arc(points, Vector2(across[i], h), bite_depth, 0.0, -PI)
	if left and bottom_notched:
		_arc(points, Vector2(0.0, h), n, TAU, PI * 1.5)
	else:
		points.append(Vector2(0.0, h))
	var up := Array(bites)
	up.reverse()
	for y: float in up:
		_arc(points, Vector2(0.0, y), bite_depth, PI * 0.5, -PI * 0.5)
	if top_notched and left:
		_arc(points, Vector2(0.0, 0.0), n, PI * 0.5, 0.0)
	else:
		points.append(Vector2.ZERO)
	for x: float in across:
		_arc(points, Vector2(x, 0.0), bite_depth, PI, 0.0)
	return points


## The outline of a torn ticket: teeth along its top and its foot, straight sides bitten at
## [param bites].
static func _torn_outline(
	size: Vector2, bites: PackedFloat32Array, bite_depth: float, hand_foot := false
) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var teeth := maxi(roundi(w / (TOOTH * 2.0)), 1)
	var step := w / float(teeth)
	var points := PackedVector2Array([Vector2(0.0, TOOTH)])
	for i: int in teeth:
		points.append(Vector2(float(i) * step + step * 0.5, 0.0))
		points.append(Vector2(float(i + 1) * step, TOOTH))
	for y: float in bites:
		_arc(points, Vector2(w, y), bite_depth, PI * 1.5, PI * 0.5)
	points.append(Vector2(w, h - TOOTH))
	if hand_foot:
		var foot := hand_tear(w, h - TOOTH)
		foot.reverse()
		points.append_array(foot)
	else:
		for i: int in range(teeth - 1, -1, -1):
			points.append(Vector2(float(i) * step + step * 0.5, h))
			points.append(Vector2(float(i) * step, h - TOOTH))
	var up := Array(bites)
	up.reverse()
	for y: float in up:
		_arc(points, Vector2(0.0, y), bite_depth, PI * 0.5, -PI * 0.5)
	return points


## How far into the paper a tear by hand bites at [param x] along it, 0 to 1 of a tooth's depth:
## uneven, never the same twice running, and the same along the foot it was torn from and the top
## of what was torn off it, so the two would fit, see [TornPage].
static func hand_bite(x: float) -> float:
	return 0.5 + 0.5 * sin(x * 0.37) * sin(x * 0.113 + 1.7)


## Where along a tear by hand [param w] long its points are, unevenly apart, both ends included.
static func hand_steps(w: float) -> PackedFloat32Array:
	var steps := PackedFloat32Array()
	var x := 0.0
	while x < w:
		steps.append(x)
		x += 6.0 + 4.0 * absf(sin(x * 0.71))
	steps.append(w)
	return steps


## A tear by hand [param w] long, left to right, a tooth deep down from [param base].
static func hand_tear(w: float, base: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for x: float in hand_steps(w):
		points.append(Vector2(x, base + TOOTH * hand_bite(x)))
	return points


## Points along an arc of [param radius] round [param center] from [param from] to [param to],
## both ends included.
static func _arc(
	points: PackedVector2Array, center: Vector2, radius: float, from: float, to: float
) -> void:
	for s: int in NOTCH_STEPS + 1:
		var angle := lerpf(from, to, float(s) / float(NOTCH_STEPS))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var made := _made(rect.size)
	if shadow > 0.0 and shadow_color.a > 0.0:
		_draw_shadow(to_canvas_item, rect)
	RenderingServer.canvas_item_add_set_transform(to_canvas_item, Transform2D(0.0, rect.position))
	var edge: PackedVector2Array = made["outline"]
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_polygon(to_canvas_item, edge, _fill_inks(edge, rect.size))
		# The polygon's own edge is a staircase; a soft line along it is what makes it a cut.
		RenderingServer.canvas_item_add_polyline(to_canvas_item, made["closed"], [fill], 1.0, true)
		Surface.draw(to_canvas_item, made, edge, rect.size, surface, surface_ink)
		Surface.light(to_canvas_item, edge, rect.size, light)
	Engraving.draw(to_canvas_item, made["lines"], engraving, made["inks"])
	var frames: Array[PackedVector2Array] = made["frames"]
	for i: int in frames.size():
		var ink := frame if i == 0 else frame_body
		if ink.a > 0.0 and frames[i].size() >= 2:
			RenderingServer.canvas_item_add_polyline(to_canvas_item, frames[i], [ink], 1.0, true)
	var holes: Dictionary = made["holes"]
	if not holes["indices"].is_empty():
		RenderingServer.canvas_item_add_triangle_array(
			to_canvas_item, holes["indices"], holes["points"], holes["inks"]
		)
	if border.a > 0.0:
		RenderingServer.canvas_item_add_polyline(
			to_canvas_item, made["border"], [border], border_width, true
		)
	if chevron.a > 0.0 and rect.size.x >= CHEVRON_ROOM:
		var middle := rect.size.y * 0.5
		for i: int in 2:
			var x := CHEVRON_AT + float(i) * CHEVRON_GAP
			var points := PackedVector2Array(
				[
					Vector2(x, middle - CHEVRON_HALF),
					Vector2(x + CHEVRON_HALF * 0.85, middle),
					Vector2(x, middle + CHEVRON_HALF),
				]
			)
			var ink := Color(chevron, chevron.a * (0.5 if i == 0 else 1.0))
			RenderingServer.canvas_item_add_polyline(
				to_canvas_item, points, [ink], CHEVRON_WIDTH, true
			)
	RenderingServer.canvas_item_add_set_transform(to_canvas_item, Transform2D.IDENTITY)


## Everything that depends only on the size, worked out the first time it is asked for.
func _made(size: Vector2) -> Dictionary:
	if _kept.has(size):
		return _kept[size]
	var made := {}
	var edge := outline(
		size,
		notch,
		perforations,
		bite,
		notch_top,
		torn,
		notch_left,
		notch_right,
		notch_bottom,
		foot_by_hand,
		tears
	)
	made["outline"] = edge
	var closed := edge.duplicate()
	closed.append(edge[0])
	made["closed"] = closed
	var lines: Array[PackedVector2Array] = []
	var inks_of: Array[PackedColorArray] = []
	if engraving.a > 0.0:
		var band := minf(waves, size.y)
		if band > 0.0:
			lines.append_array(
				Engraving.waves(
					Rect2(0.0, WAVE_GAP * 0.5, size.x, band), WAVE_GAP, WAVE_HEIGHT, WAVE_LENGTH
				)
			)
		if seal > 0.0:
			var middle := Vector2(size.x - seal * 1.05, seal * 0.85)
			lines.append_array(Engraving.rings(middle, seal, seal * 0.08, 18, 10, 180))
			lines.append_array(Engraving.rosette(middle, seal * 0.62))
		lines = Engraving.inside(lines, edge)
		inks_of = Engraving.faded(lines, engraving, 0.0, maxf(band, seal * 2.2))
		# The arcs rise off the foot, and keep their ink all the way up rather than fading from the top.
		if arcs:
			var risen := Engraving.inside(
				Engraving.arcs(
					Vector2(size.x * 0.62, size.y * 1.9),
					size.y * 1.55,
					9,
					Vector2(size.x * 0.06, size.y * 0.017),
					PI * 1.18,
					PI * 1.82
				),
				edge
			)
			lines.append_array(risen)
			for line: PackedVector2Array in risen:
				inks_of.append(PackedColorArray([engraving]))
	made["lines"] = lines
	made["inks"] = inks_of
	made["frames"] = _frames(size)
	made["holes"] = hole_mesh(_holes(size))
	var half := border_width * 0.5
	var inner := outline(
		size - Vector2.ONE * border_width,
		maxf(notch - half, 0.0),
		_shifted(perforations, -half),
		bite + half,
		notch_top,
		torn,
		notch_left,
		notch_right,
		notch_bottom,
		foot_by_hand,
		_shifted(tears, -half)
	)
	inner.append(inner[0])
	for i: int in inner.size():
		inner[i] += Vector2.ONE * half
	made["border"] = inner
	if _order.size() >= KEPT:
		_kept.erase(_order.pop_front())
	_kept[size] = made
	_order.append(size)
	return made


## The stock at each point of [param edge], running from [member fill] at the top to
## [member fill_low] at the foot. Worked out each draw rather than kept with the shape, so a ticket
## that fades, an item's tag over a kart say, does not throw its shape away every frame.
func _fill_inks(edge: PackedVector2Array, size: Vector2) -> PackedColorArray:
	if fill_low.a <= 0.0:
		return PackedColorArray([fill])
	var inks := PackedColorArray()
	for point: Vector2 in edge:
		inks.append(fill.lerp(fill_low, point.y / size.y))
	return inks


## The hairlines inside the edge: one round the header and one round the body when there is a
## perforation, one round the whole otherwise.
func _frames(size: Vector2) -> Array[PackedVector2Array]:
	var frames: Array[PackedVector2Array] = []
	if frame.a <= 0.0 and frame_body.a <= 0.0:
		return frames
	var inset := frame_inset
	var depth := maxf(notch - inset * 0.5, 2.0)
	# Torn paper is framed inside its teeth, with corners notched the way a certificate's border is.
	var top := inset + (TOOTH if torn else 0.0)
	var foot := size.y - inset - (TOOTH if torn else 0.0)
	if torn:
		depth = 4.0
	var parts: Array[Rect2] = []
	if not tears.is_empty() and perforations.is_empty():
		return _frames_down(size, inset, depth, top, foot)
	if perforations.is_empty():
		parts.append(Rect2(inset, top, size.x - inset * 2.0, foot - top))
	else:
		var first := perforations[0]
		parts.append(Rect2(inset, top, size.x - inset * 2.0, first - bite - FRAME_GAP - top))
		var below := first + bite + FRAME_GAP
		parts.append(Rect2(inset, below, size.x - inset * 2.0, foot - below))
	for i: int in parts.size():
		var part := parts[i]
		if part.size.x < 4.0 or part.size.y < 4.0:
			frames.append(PackedVector2Array())
			continue
		var notched := notch_top or i > 0 or torn
		var line := outline(
			part.size,
			depth,
			PackedFloat32Array(),
			0.0,
			notched,
			false,
			notch_left,
			notch_right,
			notch_bottom or i < parts.size() - 1
		)
		line.append(line[0])
		for p: int in line.size():
			line[p] += part.position
		frames.append(line)
	return frames


## The hairlines inside the edge of a ticket torn down at its first tear: one round the stub on the
## left and one round the rest, each notched at the tear as a corner is, see [member frame] and
## [member frame_body].
func _frames_down(
	size: Vector2, inset: float, depth: float, top: float, foot: float
) -> Array[PackedVector2Array]:
	var frames: Array[PackedVector2Array] = []
	var first := tears[0]
	var stub_end := first - bite * 0.5 - FRAME_GAP
	var body_from := first + bite * 0.5 + FRAME_GAP
	var parts: Array[Rect2] = [
		Rect2(inset, top, stub_end - inset, foot - top),
		Rect2(body_from, top, size.x - inset - body_from, foot - top),
	]
	for i: int in parts.size():
		var part := parts[i]
		if part.size.x < 4.0 or part.size.y < 4.0:
			frames.append(PackedVector2Array())
			continue
		var line := outline(
			part.size,
			depth,
			PackedFloat32Array(),
			0.0,
			notch_top,
			false,
			notch_left or i > 0,
			notch_right or i == 0,
			notch_bottom
		)
		line.append(line[0])
		for p: int in line.size():
			line[p] += part.position
		frames.append(line)
	return frames


func _holes(size: Vector2) -> PackedVector2Array:
	var holes := PackedVector2Array()
	for y: float in perforations:
		var x := bite + 8.0
		while x <= size.x - bite - 8.0:
			holes.append(Vector2(x, y))
			x += HOLE_GAP
	for x: float in tears:
		var y := bite + HOLE_GAP * 0.5
		while y <= size.y - bite - HOLE_GAP * 0.5:
			holes.append(Vector2(x, y))
			y += HOLE_GAP
	return holes


## The holes at [param holes] as one mesh, drawn in one go rather than a draw each: each a disc in
## [constant HOLE_INK], its edge fading out over [constant HOLE_SOFT] as an antialiased circle's
## does. Its points, their inks and the triangles between them.
static func hole_mesh(holes: PackedVector2Array) -> Dictionary:
	var points := PackedVector2Array()
	var inks := PackedColorArray()
	var indices := PackedInt32Array()
	var clear := Color(HOLE_INK, 0.0)
	var inner := HOLE_RADIUS
	var outer := HOLE_RADIUS + HOLE_SOFT
	for hole: Vector2 in holes:
		var middle := points.size()
		points.append(hole)
		inks.append(HOLE_INK)
		for i: int in HOLE_STEPS:
			var toward := Vector2.from_angle(TAU * i / HOLE_STEPS)
			points.append_array([hole + toward * inner, hole + toward * outer])
			inks.append_array([HOLE_INK, clear])
		for i: int in HOLE_STEPS:
			var here := middle + 1 + i * 2
			var next := middle + 1 + ((i + 1) % HOLE_STEPS) * 2
			indices.append_array([middle, here, next])
			indices.append_array([here, here + 1, next + 1, here, next + 1, next])
	return {"points": points, "inks": inks, "indices": indices}


func _draw_shadow(item: RID, rect: Rect2) -> void:
	if _shade == null:
		_shade = StyleBoxFlat.new()
		_shade.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		_shade.anti_aliasing = true
	# Drawn from a box pulled in from the notches and spread the further for it, so the notches cut
	# out of the corners stay clear rather than darkened by the corner of a box they are not.
	var tuck := notch * 0.6
	_shade.shadow_color = shadow_color
	_shade.shadow_size = roundi(shadow + tuck)
	_shade.shadow_offset = Vector2(0.0, shadow * 0.3)
	_shade.set_corner_radius_all(roundi(notch * 0.4))
	_shade.draw(item, rect.grow(-tuck))


static func _shifted(values: PackedFloat32Array, by: float) -> PackedFloat32Array:
	var moved := values.duplicate()
	for i: int in moved.size():
		moved[i] += by
	return moved


## Anything that changes the shape or its lines throws away what was worked out.
func _changed() -> void:
	_kept.clear()
	_order.clear()
	emit_changed()


func _set_fill(value: Color) -> void:
	fill = value
	emit_changed()


func _set_fill_low(value: Color) -> void:
	fill_low = value
	emit_changed()


func _set_notch(value: float) -> void:
	notch = value
	_changed()


func _set_torn(value: bool) -> void:
	torn = value
	_changed()


func _set_foot_by_hand(value: bool) -> void:
	foot_by_hand = value
	_changed()


func _set_arcs(value: bool) -> void:
	arcs = value
	_changed()


func _set_notch_bottom(value: bool) -> void:
	notch_bottom = value
	_changed()


func _set_notch_left(value: bool) -> void:
	notch_left = value
	_changed()


func _set_notch_right(value: bool) -> void:
	notch_right = value
	_changed()


func _set_notch_top(value: bool) -> void:
	notch_top = value
	_changed()


func _set_perforations(value: PackedFloat32Array) -> void:
	if value == perforations:
		return
	perforations = value
	_changed()


func _set_tears(value: PackedFloat32Array) -> void:
	if value == tears:
		return
	tears = value
	_changed()


func _set_bite(value: float) -> void:
	bite = value
	_changed()


func _set_frame(value: Color) -> void:
	frame = value
	_changed()


func _set_frame_body(value: Color) -> void:
	frame_body = value
	_changed()


func _set_frame_inset(value: float) -> void:
	frame_inset = value
	_changed()


func _set_border(value: Color) -> void:
	border = value
	emit_changed()


func _set_border_width(value: float) -> void:
	border_width = value
	_changed()


func _set_chevron(value: Color) -> void:
	chevron = value
	emit_changed()


func _set_engraving(value: Color) -> void:
	engraving = value
	_changed()


func _set_waves(value: float) -> void:
	waves = value
	_changed()


func _set_seal(value: float) -> void:
	seal = value
	_changed()


func _set_shadow(value: float) -> void:
	shadow = value
	_changed()


func _set_shadow_color(value: Color) -> void:
	shadow_color = value
	_changed()


func _set_surface(value: Surface.Kind) -> void:
	surface = value
	_changed()


func _set_surface_ink(value: float) -> void:
	surface_ink = value
	emit_changed()


func _set_light(value: float) -> void:
	light = value
	emit_changed()
