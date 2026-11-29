class_name RainCheckEntry
extends Button
## The online game this machine dropped out of and put off with Not now, GAME.md 10.8, see
## [method ReconnectOffer.put_off]: its rain check, small, hung off the right end of Play Online's
## title while it holds, for the player to go back to when they will rather than be asked again.
## It takes no room of the page's: nothing on it moves for it, the title in the middle as ever,
## and it is drawn smaller still where the screen is too narrow for it beside the title, turned a
## little, as a ticket tucked in beside it would be. Drawn at the screen's own pixels for the size
## it is shown at, so its words and its edges are as sharp as the prompt's, see [DrawnTexture].
## Pressed,
## with a click, a tap, Enter or A, it asks again, see [ReconnectPrompt], Reconnect having the
## cursor; it goes once the game is gone back to, said to be gone, or no longer holds. It wears the
## house's gold frame with the cursor, as the catalog's cards do.

## Its name, which the prompt's own rain check does not share.
const NAME := "RainCheckEntry"
## How big the rain check is drawn against the prompt's at most and at least, how far the frame
## stands off it, how far it stands from the title's words, and how far it keeps off the screen's
## right edge.
const SCALE := 0.56
const LEAST := 0.36
const FRAME_ROOM := 4.0
const BESIDE := 28.0
const EDGE := 24.0
## How far it is turned, and how much room its picture has round the rain check for its shadow.
const TILT := 0.05
const SHADOW_ROOM := 14.0

var ticket: RainCheck
var prompt: ReconnectPrompt

## The screen it is on, which the prompt comes up over, and the title it hangs off.
var _screen: Control
var _title: Label

var _frame := FocusGlide.look()
## The game it is for, its picture, the viewport that is drawn in, and the size it was drawn at.
var _record: Dictionary
var _picture: TextureRect
var _drawn: Node
var _fit := 0.0


## The entry hung off [param title] of [param screen], for the game kept and put off, unless it is
## there already; null for none.
static func add_beside(screen: Control, title: Label) -> RainCheckEntry:
	if not ReconnectOffer.waiting() or title.has_node(NAME):
		return null
	var entry := RainCheckEntry.new()
	entry.name = NAME
	entry._screen = screen
	entry._title = title
	# A label lays out none of its children, so the page's column never hears of it.
	title.add_child(entry)
	title.resized.connect(entry._place)
	screen.resized.connect(entry._place)
	entry._place.call_deferred()
	return entry


## Off the right end of the title's words, level with them, as big as the screen has room for there.
func _place() -> void:
	if not is_instance_valid(_title) or not is_inside_tree():
		return
	var font := _title.get_theme_font(&"font")
	var font_size := _title.get_theme_font_size(&"font_size")
	var words := font.get_string_size(
		_title.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	)
	var from := (_title.size.x + words.x) * 0.5 + BESIDE
	# The room to the screen's right edge, in the title's own units.
	var to_screen := _title.get_global_transform_with_canvas()
	var right := to_screen.affine_inverse() * Vector2(get_viewport_rect().size.x - EDGE, 0.0)
	var fit := clampf((right.x - from - FRAME_ROOM * 2.0) / RainCheck.SIZE.x, LEAST, SCALE)
	_size_to(fit)
	position = Vector2(from, (_title.size.y - size.y) * 0.5)


## Shown at [param fit] of the prompt's rain check, and drawn again at that size once it is up.
func _size_to(fit: float) -> void:
	custom_minimum_size = RainCheck.SIZE * fit + Vector2.ONE * FRAME_ROOM * 2.0
	size = custom_minimum_size
	pivot_offset = size * 0.5
	_picture.position = Vector2.ONE * (FRAME_ROOM - SHADOW_ROOM * fit)
	_picture.size = (RainCheck.SIZE + Vector2.ONE * SHADOW_ROOM * 2.0) * fit
	if is_inside_tree() and not is_equal_approx(fit, _fit):
		_fit = fit
		_draw_picture()


## The rain check drawn afresh into its picture, at as many of the screen's pixels as it is shown
## at, the viewport it was drawn in before gone.
func _draw_picture() -> void:
	if is_instance_valid(_drawn):
		_drawn.queue_free()
	ticket = RainCheck.new()
	ticket.name = "Ticket"
	ticket.show_for(_record)
	ticket.position = Vector2.ONE * SHADOW_ROOM
	var holder := Control.new()
	holder.add_child(ticket)
	var whole := RainCheck.SIZE + Vector2.ONE * SHADOW_ROOM * 2.0
	var pixels := _fit * KeptPictures.scale_of(self)
	_picture.texture = DrawnTexture.of(self, holder, Vector2i(whole), Viewport.MSAA_4X, pixels)
	_drawn = holder.get_parent()


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	for look: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		add_theme_stylebox_override(look, StyleBoxEmpty.new())
	add_to_group(FocusGlide.GROUP)
	PointerHand.point(self, true)
	rotation = TILT
	_picture = TextureRect.new()
	_picture.name = "Picture"
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_picture)
	_size_to(SCALE)
	pressed.connect(ask)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _ready() -> void:
	_record = ReconnectOffer.kept()
	_fit = 0.0
	_size_to(SCALE)
	ScreenReader.name(self, tr("Reconnect"), ticket.read_out())


func _draw() -> void:
	if has_focus():
		draw_style_box(_frame, Rect2(Vector2.ZERO, size))


## Asks again over the screen: Reconnect, or Not now, which leaves it here.
func ask() -> void:
	if prompt != null and is_instance_valid(prompt):
		return
	if not ReconnectOffer.waiting():
		queue_free()
		return
	prompt = ReconnectPrompt.made_for(_screen, ReconnectOffer.kept())
	prompt.put_away.connect(_on_put_away)
	prompt.start()


## The prompt answered: gone back to, or the game gone, and the entry goes with it; put off again,
## and it stays, the cursor back on it.
func _on_put_away() -> void:
	prompt = null
	if not ReconnectOffer.waiting():
		queue_free()
