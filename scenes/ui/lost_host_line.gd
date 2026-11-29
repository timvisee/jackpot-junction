class_name LostHostLine
extends HBoxContainer
## A player's word that the host has gone quiet, GAME.md 10.8: after [constant AFTER] seconds with
## no knock from the host, see [method NetPing.quiet_for], the amber sign of a slow line, "Lost
## connection to the host" and the seconds since the host was last heard, counting up, at the top of
## the screen under the clock. And the host's, cut off from its players while it looks for the game
## they may have gone on with, see [method HostHandover._cut_off]: "Lost connection to the players"
## and the seconds since it last heard any, its room going on meanwhile. Gone the moment the host
## knocks again, or as the game is handed to its next host, whose dialog says the rest; at a game of
## a dedicated server, which is never handed over, up until the connection gives up. Nothing to
## press and nothing to close, and a kart under it shows through it as through the HUD's own panels,
## see [HudCovers].
##
## Kept by [HostHandover], which outlives the rooms as the connection does, under its dialog.

## Seconds without a knock before it shows, and how far under the top of the screen it stands, below
## the clock and the sync light, see [MatchHud].
const AFTER := 2.0
const FROM_TOP := 150.0
## How big the sign is, on a side.
const SIGN := 24.0
## What it says, shown through tr().
const WORDS := "Lost connection to the host"
const CUT_WORDS := "Lost connection to the players"

var _words: Label
var _time: Label
## The whole seconds it says, so the words are set only as they change.
var _said := -1


## The line, hidden, on [param parent], a control over the whole screen.
static func add_to(parent: Control) -> LostHostLine:
	var line := LostHostLine.new()
	line.name = "LostHost"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 10)
	var mark := LagWarning.Sign.new()
	mark.custom_minimum_size = Vector2.ONE * SIGN
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(mark)
	line._words = Type.strong(Label.new(), Type.BODY, HouseTheme.WORDS)
	line._words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudText.shadowed(line._words)
	ScreenReader.live(line._words)
	line.add_child(line._words)
	line._time = Type.numbers(Label.new(), Type.BODY, LagWarning.INK)
	line._time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudText.shadowed(line._time)
	line.add_child(line._time)
	line.visible = false
	parent.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	line.offset_top = FROM_TOP
	return line


## Up or not for [param session], the game this machine plays in, every frame: at a client whose
## host has not knocked for [constant AFTER] seconds, and at a host [param cut_off] from its
## players; never at a host otherwise, nor with no game, null.
func follow(session: NetSession, cut_off := false) -> void:
	var quiet := 0.0
	var hosting := session != null and session.is_host
	if session != null and session.ping != null:
		if hosting and cut_off:
			quiet = maxf(session.ping.deaf_for(), AFTER)
		elif not hosting:
			quiet = session.ping.quiet_for()
	var up := quiet >= AFTER
	var words := tr(CUT_WORDS) if hosting else tr(WORDS)
	if up != visible or (up and _words.text != words):
		visible = up
		_words.text = words if up else ""
		# Told to the HUD while it is up, for a kart under it to show through, see [HudCovers].
		if up:
			add_to_group(HudCovers.GROUP)
		elif is_in_group(HudCovers.GROUP):
			remove_from_group(HudCovers.GROUP)
	var seconds := floori(quiet) if up else -1
	if seconds != _said:
		_said = seconds
		# TRANSLATORS: Seconds since the host was last heard from, after "Lost connection to the host".
		_time.text = tr("%d s") % seconds if up else ""
