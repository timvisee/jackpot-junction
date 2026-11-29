class_name NoticePane
extends CanvasLayer
## Something the player has to be told and can do nothing about, on the pane every panel in the
## game is cut from: what happened, and a line under it where there is more to it. It takes nobody's
## controls and nothing in it is pressed -- the room goes on around it and the players in it are
## still driving, on the keys and the pads a menu would have taken -- so it goes by itself after a
## few seconds, see the brief hints of GAME.md 9.6.

const LAYER := 40
## How long it stays up, in seconds, unless it is closed first.
const SHOWN_FOR := 4.0
const WIDTH := 560.0

var _pane: PanelContainer
var _title: Label
var _rule: Control
var _message: Label
var _left := 0.0
## What it is to say, kept for when it is built if it is told before it is in the tree.
var _words: Array[String] = ["", ""]


## Puts [param title] up over [param parent], with [param message] under it unless it is empty, in
## the one notice [param parent] has: asked again, the notice already up says it again rather than
## stacking.
static func tell(parent: Node, title: String, message := "") -> NoticePane:
	var notice := parent.get_node_or_null("Notice") as NoticePane
	if notice == null:
		notice = NoticePane.new()
		notice.name = "Notice"
		parent.add_child(notice)
	notice._say(title, message)
	return notice


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	_pane = PanelContainer.new()
	_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane.add_theme_stylebox_override("panel", MenuTheme.pane_style())
	middle.add_child(_pane)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	_pane.add_child(column)
	_title = MenuTheme.title("", Type.TITLE)
	column.add_child(_title)
	_rule = MenuTheme.perforation()
	column.add_child(_rule)
	_message = MenuTheme.subtitle("", Type.BODY)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(WIDTH, 0.0)
	column.add_child(_message)
	_show_words()
	ScreenReader.with_layer(self, middle)


func _say(title: String, message: String) -> void:
	_words = [title, message]
	if _title != null:
		_show_words()
	_left = SHOWN_FOR
	visible = true
	MenuTheme.deal(_pane)
	# Nothing takes the cursor to it, so a screen reader is told it as it comes, after whatever it
	# is saying, see [ScreenReader].
	ScreenReader.say(self, ScreenReader.line([title, message]))


## The title, and the rule and the line under it only where there is a line to say.
func _show_words() -> void:
	_title.text = _words[0]
	_message.text = _words[1]
	_message.visible = not _words[1].is_empty()
	_rule.visible = _message.visible


func _process(delta: float) -> void:
	# Put away once, as its time runs out: put away again every frame after, its fall started
	# afresh each time and never ended, and the notice stayed up for good.
	if not visible or _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		close()


func close() -> void:
	_left = 0.0
	MenuTheme.put_away(_pane, _gone)


## Put away: hidden, and nothing left said, so the same notice told again is read out again.
func _gone() -> void:
	visible = false
	ScreenReader.say(self, "")


## What it says just now, for the tests.
func said() -> String:
	if not visible or _title == null:
		return ""
	return ScreenReader.line([_title.text, _message.text])
