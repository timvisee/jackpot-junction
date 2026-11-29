extends GdUnitTestSuite
## A player's word that the host has gone quiet, GAME.md 10.8, see [LostHostLine]: up after two
## seconds with no knock, counting the seconds; gone the moment the host knocks again or the game is
## handed over; never at the host; and told to the HUD while it is up, for a kart under it to show
## through.

var _screen: Control
var _line: LostHostLine


func before_test() -> void:
	_screen = auto_free(Control.new())
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	_line = LostHostLine.add_to(_screen)


## A client's session, its host knocked once and quiet [param quiet] seconds since, the knocks
## counted by hand rather than by its frames.
func _a_client(quiet: float) -> NetSession:
	var session: NetSession = auto_free(NetSession.new())
	add_child(session)
	session.ping.process_mode = Node.PROCESS_MODE_DISABLED
	session.ping._heard = Time.get_ticks_msec()
	session.ping._quiet = quiet
	return session


func test_up_after_two_seconds_counting() -> void:
	var session := _a_client(1.9)
	_line.follow(session)
	assert_bool(_line.visible).is_false()
	assert_bool(_line.is_in_group(HudCovers.GROUP)).is_false()
	session.ping._quiet = LostHostLine.AFTER + 0.1
	_line.follow(session)
	assert_bool(_line.visible).is_true()
	assert_str(_line._words.text).is_equal("Lost connection to the host")
	assert_str(_line._time.text).is_equal("2 s")
	assert_bool(_line.is_in_group(HudCovers.GROUP)).is_true()
	session.ping._quiet = 3.6
	_line.follow(session)
	assert_str(_line._time.text).is_equal("3 s")
	# Under the clock, in the middle of the top of the screen, taking nothing.
	assert_float(_line.offset_top).is_equal(LostHostLine.FROM_TOP)
	assert_int(_line.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_gone_the_moment_the_host_knocks() -> void:
	var session := _a_client(4.0)
	_line.follow(session)
	assert_bool(_line.visible).is_true()
	session.ping._quiet = 0.0
	_line.follow(session)
	assert_bool(_line.visible).is_false()
	assert_bool(_line.is_in_group(HudCovers.GROUP)).is_false()


## The host taken for gone, the handover's dialog takes its place; nor is it up with no game, at
## the host, or before the host has knocked at all.
func test_never_up_otherwise() -> void:
	var session := _a_client(4.0)
	session.ping._gone = true
	_line.follow(session)
	assert_bool(_line.visible).is_false()
	session.ping._gone = false
	_line.follow(null)
	assert_bool(_line.visible).is_false()
	session.is_host = true
	_line.follow(session)
	assert_bool(_line.visible).is_false()
	session.is_host = false
	session.ping._heard = 0
	_line.follow(session)
	assert_bool(_line.visible).is_false()


## Kept by the handover, under its dialog, and following the game this machine plays in only
## while nothing is being handed over.
func test_kept_by_the_handover() -> void:
	var handover: HostHandover = auto_free(HostHandover.new())
	add_child(handover)
	var line := handover.lost_line
	assert_object(line).is_not_null()
	assert_int(line.get_index()).is_less(handover.dialog.get_index())
