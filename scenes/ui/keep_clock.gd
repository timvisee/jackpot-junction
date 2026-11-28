class_name KeepClock
extends Control
## How long is left to choose which joker to keep, GAME.md 9.7, beside the pick's title as a new
## map of a Grand Prix starts, see [JokerKeep]: a ring in the house's foil that drains as the
## seconds go, the whole seconds left in its middle, and in red for the last few, when one of them
## is about to be kept at random. Up only while a keep is being chosen; on a client, as long as the
## host says is left, see [MatchSnapshot].

## How big the clock is across, how far it stands off the title's words, how thick its ring is, and
## how many seconds are the last ones, in red; and its disc, dark under the ring.
const SIDE := 58.0
const GAP := 16.0
const RING := 6.0
const LAST := 5.0
const FOIL := HouseTheme.FOIL
const LATE := Color("#E0533E")
const TRACK := Color(0.0, 0.0, 0.0, 0.7)
## The thin rim round its disc, so the clock stands out from a dark room.
const RIM := Color(HouseTheme.FOIL, 0.55)

var _picker: JokerPicker
var _left := 0.0


## The clock beside [param picker]'s title.
static func add_to(picker: JokerPicker) -> KeepClock:
	var clock := KeepClock.new()
	clock.name = "KeepClock"
	clock._picker = picker
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock.size = Vector2.ONE * SIDE
	clock.z_index = 3
	clock.visible = false
	picker.add_child(clock)
	return clock


func _process(_delta: float) -> void:
	var offer := _picker._watching
	var keeping := (
		_picker.visible
		and offer != null
		and offer.keeping
		and not offer.is_done()
		and offer.keep_left > 0.0
	)
	visible = keeping
	if not keeping:
		return
	_left = offer.keep_left
	# Off the right end of the title's words, level with them, wherever the pick has put them.
	var title := _picker._title
	var font := title.get_theme_font(&"font")
	var font_size := title.get_theme_font_size(&"font_size")
	var words := font.get_string_size(
		title.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	)
	var middle := title.position + title.size * 0.5
	position = Vector2(middle.x + words.x * 0.5 + GAP, middle.y - SIDE * 0.5)
	queue_redraw()


func _draw() -> void:
	var middle := Vector2.ONE * SIDE * 0.5
	var radius := SIDE * 0.5 - RING * 0.5
	var share := clampf(_left / JokerKeep.DEADLINE, 0.0, 1.0)
	var late := _left <= LAST
	var ink := LATE if late else FOIL
	draw_circle(middle, SIDE * 0.5, TRACK)
	draw_arc(middle, SIDE * 0.5 - 0.75, 0.0, TAU, 64, RIM, 1.5, true)
	# From twelve o'clock round, draining the way a clock's hand goes.
	var start := -PI * 0.5
	draw_arc(middle, radius, start, start + TAU * share, 48, ink, RING, true)
	var seconds := str(ceili(_left))
	var font := Type.display_font()
	var font_size := 28
	var wide := font.get_string_size(seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var base := middle + Vector2(-wide.x * 0.5, font.get_ascent(font_size) * 0.5 - 2.0)
	draw_string(font, base, seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
