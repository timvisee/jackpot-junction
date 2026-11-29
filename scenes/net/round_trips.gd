class_name RoundTrips
extends RefCounted
## The last few round trips to a host or a server, timed by a list of games, GAME.md 9.3 and 9.3a,
## and the ping the list shows for it: the middle one of them, so one late answer, or one frame the
## other end took long over, does not move it.

## How many of the latest round trips are kept.
const KEPT := 5

var _times: Array[int] = []


## [param ms], a round trip just timed, in milliseconds, kept with the last few.
func add(ms: int) -> void:
	_times.append(maxi(ms, 1))
	if _times.size() > KEPT:
		_times.pop_front()


## The ping: the middle one of the round trips kept, in milliseconds, or
## [constant SteamPublic.NO_PING] before one has been timed.
func middle() -> int:
	if _times.is_empty():
		return SteamPublic.NO_PING
	var sorted := _times.duplicate()
	sorted.sort()
	return sorted[floori(sorted.size() / 2.0)]
