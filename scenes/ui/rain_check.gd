class_name RainCheck
extends Control
## The game this machine dropped out of, on a rain check of the House's paper, GAME.md 10.8, see
## [ReconnectPrompt]: a ticket cut as every pane is, notched at its corners, cream, with a hairline
## in the stamp's red inside its edge and the license's arcs rising off its foot. Its stub, on the
## left, a shade darker and torn along a line of holes with a bite out of either edge, says RAIN
## CHECK in the stamp's red over ADMIT ONE and a number; the rest says whose game it is in the
## display cut and till when it holds, and over its right end the House's rubber stamp says where
## it is played, PLAYED ON over STEAM, LAN or SERVER and the server's name, see [NetStamp]. A click
## or a tap on it is Reconnect's, and it shows the pointing hand. The game gone, VOID is struck
## across it.

## A click or a tap on it.
signal chosen

## How big it is, how wide its stub, how deep its corners are notched and the bites of its tear.
const SIZE := Vector2(500.0, 136.0)
const STUB := 120.0
const NOTCH := 9.0
const BITE := 7.0
## How far in from its edges its words stand.
const MARGIN := 18.0
## The stamp: how big, how far in from the right edge its middle is, how far it is turned, and
## its ink, the payout slip's red pressed a little light.
const STAMP_RADIUS := 44.0
const STAMP_IN := 72.0
const STAMP_TURN := -0.18
const STAMP_INK := Color(HouseTheme.STAMP_RED, 0.8)
## How far out past its radius the stamp's outer ring reaches, for the words beside it to keep
## clear of.
const STAMP_REACH := 1.3
## How big whose game it is is set, and on two lines, and how far under it till when stands.
const NAME_SIZE := 36
const NAME_SMALLER := 26
const TILL_GAP := 28.0
## VOID struck across a rain check no good any more: how big, and how far it is turned.
const VOID_SIZE := 60
const VOID_TURN := -0.14
## How far the words under VOID are faded into the paper.
const VOID_FADE := 0.6
## What the stub says, in capitals, shown through tr(); the second is the House's own ticket's.
const RAIN_CHECK := "RAIN CHECK"
const ADMIT_ONE := "ADMIT ONE"
## What it says of till when it holds, and what is struck across it once it is no good, shown
## through tr().
const GOOD_TILL := "Good till %s"
const VOID := "VOID"

## Whose game it is, till when it holds, its number, and where it is played, the stamp's word and
## the line under it.
var game := ""
var till := ""
var number := ""
var where := PackedStringArray(["", ""])
## Whether it is no good any more, the game gone: VOID struck across it.
var voided := false:
	set(value):
		voided = value
		queue_redraw()

var _style: TicketStyle


func _init() -> void:
	custom_minimum_size = SIZE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	PointerHand.point(self, true)
	_style = TicketStyle.cut(HouseTheme.PAPER, NOTCH, 0.0, 0.0)
	_style.fill_low = HouseTheme.PAPER.lerp(HouseTheme.PAPER_LOW, 0.6)
	_style.frame = Color(HouseTheme.STAMP_RED, 0.55)
	_style.frame_body = _style.frame
	_style.frame_inset = 5.0
	_style.engraving = Color(HouseTheme.INK, Engraving.ON_PAPER)
	_style.arcs = true
	_style.tears = PackedFloat32Array([STUB])
	_style.bite = BITE
	_style.shadow = 10.0
	Surface.wear(_style, "slip")


## Says what [param record] keeps, see [ReconnectOffer]: whose game, till when, and where.
func show_for(record: Dictionary) -> void:
	game = ReconnectPrompt.name_of(record)
	till = tr(GOOD_TILL) % clock_of(float(record.get("until", 0.0)))
	var marks := [record.get("lobby", ""), record.get("address", ""), record.get("port", "")]
	number = "#%04d" % (absi(str(marks).hash()) % 10000)  # NO_TRANSLATE
	var config := ReconnectOffer.config_at(record, "", 0)
	where = NetStamp.words_for(config)
	queue_redraw()


## What a screen reader says of it: the stub's words, whose game, till when and where.
func read_out() -> String:
	var parts := PackedStringArray([tr(RAIN_CHECK), game, till, tr(NetStamp.OVER)])
	parts.append_array(where)
	return ScreenReader.line(parts)


## [param unix], a time since the epoch, on this machine's clock, "21:42".
static func clock_of(unix: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var at := Time.get_datetime_dict_from_unix_time(int(unix) + bias)
	return "%02d:%02d" % [int(at["hour"]), int(at["minute"])]


func _draw() -> void:
	var whole := Rect2(Vector2.ZERO, size)
	draw_style_box(_style, whole)
	_draw_tear()
	_draw_stub()
	_draw_body()
	var at := Vector2(size.x - STAMP_IN, size.y * 0.5)
	StampArt.stamp(
		self, at, STAMP_RADIUS, where[0], tr(NetStamp.OVER), where[1], STAMP_TURN, STAMP_INK
	)
	if voided:
		_draw_void(Rect2(STUB + 2.0, 6.0, size.x - STUB - 8.0, size.y - 12.0))


## The stub a shade darker than the rest, up to the line of holes it is torn along and no further
## than the paper goes: round its notched corners and the bites out of either edge at the tear,
## which are cut out of the ticket itself, see [member TicketStyle.tears].
func _draw_tear() -> void:
	var edge := TicketStyle.outline(
		size,
		NOTCH,
		PackedFloat32Array(),
		BITE,
		true,
		false,
		true,
		true,
		true,
		false,
		PackedFloat32Array([STUB])
	)
	var stub := PackedVector2Array(
		[Vector2.ZERO, Vector2(STUB, 0.0), Vector2(STUB, size.y), Vector2(0.0, size.y)]
	)
	for part: PackedVector2Array in Geometry2D.intersect_polygons(stub, edge):
		draw_colored_polygon(part, Color(HouseTheme.PAPER_LOW, 0.35))


## RAIN CHECK in the stamp's red, a word a line, over ADMIT ONE and the number.
func _draw_stub() -> void:
	var display := Type.display_font()
	var wide := STUB - MARGIN * 1.5
	var words := tr(RAIN_CHECK).split(" ", false)
	var size_of := 30
	for word: String in words:
		size_of = mini(size_of, Type.fitting(word, display, 30, wide))
	var line := MARGIN + 26.0
	for word: String in words:
		_write(display, Vector2(MARGIN, line), word, size_of, HouseTheme.STAMP_RED, wide)
		line += size_of * 0.92
	var small := Type.fitting(tr(ADMIT_ONE), Type.STRONG, Type.SMALL, wide)
	var foot := size.y - MARGIN - 18.0
	_write(Type.STRONG, Vector2(MARGIN, foot), tr(ADMIT_ONE), small, HouseTheme.INK, wide)
	var numbers := Type.numbers_text_font()
	_write(numbers, Vector2(MARGIN, foot + 17.0), number, Type.SMALL, HouseTheme.INK_FAINT, wide)


## Whose game it is in the display cut, on two lines for a long name, and till when under it, the
## two together in the middle of the ticket's height.
func _draw_body() -> void:
	var left := STUB + MARGIN + 4.0
	var wide := size.x - STAMP_IN - STAMP_RADIUS * STAMP_REACH - left
	var display := Type.display_font()
	var named := game.to_upper()
	var rows := PackedStringArray([named])
	var big := NAME_SIZE
	if display.get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > wide:
		big = NAME_SMALLER
		rows = Type.rows(named, display, big, wide)
		if rows.size() > 2:
			rows = PackedStringArray([named])
	for row: String in rows:
		big = mini(big, Type.fitting(row, display, big, wide))
	var step := big * 0.95
	var tall := step * rows.size() + TILL_GAP
	var line := (size.y - tall) * 0.5 + big * Type.CAP_HEIGHT + 4.0
	for row: String in rows:
		_write(display, Vector2(left, line), row, big, HouseTheme.INK, wide)
		line += step
	var under := line - step + TILL_GAP
	_write(Type.TEXT, Vector2(left, under), till, Type.LABEL, HouseTheme.INK_FAINT, wide)


## VOID in a box of the stamp's red across [param over], the ticket past its stub, faded under
## it, the way a ticket no good any more is struck.
func _draw_void(over: Rect2) -> void:
	draw_rect(over, Color(HouseTheme.PAPER, VOID_FADE))
	var display := Type.display_font()
	var word := tr(VOID)
	var big := Type.fitting(word, display, VOID_SIZE, over.size.x * 0.6)
	var wide := display.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var cap := big * Type.CAP_HEIGHT
	var box := Rect2(-wide * 0.5 - 16.0, -cap * 0.5 - 12.0, wide + 32.0, cap + 24.0)
	draw_set_transform(over.get_center(), VOID_TURN, Vector2.ONE)
	draw_rect(box, STAMP_INK, false, 5.0)
	_write(display, Vector2(-wide * 0.5, cap * 0.5), word, big, STAMP_INK, -1.0)
	draw_set_transform(Vector2.ZERO)


## [param text] in [param font] at [param font_size] and [param ink], its baseline from [param at],
## cut at [param wide].
func _write(font: Font, at: Vector2, text: String, font_size: int, ink: Color, wide: float) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, wide, font_size, ink)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if (
		(click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT)
		or (touch != null and touch.pressed)
	):
		accept_event()
		chosen.emit()
