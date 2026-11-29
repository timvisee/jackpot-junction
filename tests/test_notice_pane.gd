extends GdUnitTestSuite
## The notice every room puts up for something a player can do nothing about, see [NoticePane]: a
## headline, a line under it only where there is more to say, and nothing to press, as it goes by
## itself.


## The say of a dedicated server's game come to a player, GAME.md 9.3a: a few words, nothing more.
func test_the_new_host_is_told_in_a_few_words() -> void:
	var room: Node = auto_free(Node.new())
	add_child(room)
	HostSettings.tell_new_host(room)
	await await_idle_frame()
	var notice := room.get_node("Notice") as NoticePane
	assert_str(notice.said()).is_equal("You are now the host")
	assert_bool(notice._message.visible).is_false()
	assert_bool(notice._rule.visible).is_false()
	assert_array(notice.find_children("*", "BaseButton", true, false)).is_empty()
	HostSettings.tell_new_host(room, "Ann")
	assert_str(notice.said()).is_equal("Ann made you the host")


## A notice with more to say shows its line under the headline, and still has nothing to press.
func test_a_line_under_the_headline_where_there_is_one() -> void:
	var notice := NoticePane.tell(self, "Maximum number of players reached", "Room for 2.")
	auto_free(notice)
	await await_idle_frame()
	assert_bool(notice._message.visible).is_true()
	assert_bool(notice._rule.visible).is_true()
	assert_array(notice.find_children("*", "BaseButton", true, false)).is_empty()
	assert_str(notice.said()).contains("Room for 2.")
