class_name MatchSnapshot
extends RefCounted
## Snapshots for online play, GAME.md 10.3. The host describes the whole match as a dictionary
## thirty times a second with [method build]; a puppet match renders it with [method apply],
## creating and removing puppet karts, bullets, pickups, turrets and bombs by the host's
## instance ids. Kept out of [Match] so both stay readable.
##
## A puppet this is holding may already have been freed by the time the snapshot that drops it
## arrives, so every removal asks before it looks. Naming a freed object at all is the error in
## GDScript, not using it, which is why each one goes through a [Variant] first.

## How far past its own pickup radius a kart may be and still be the one that took something.
## Covers the ground it made up between the snapshot being built and this reading it.
const TAKEN_SLACK := 1.6

## Every item in the game, for looking up held and dropped items by id.
static var _all_items: PowerUpTable


## Everything a client needs to render the match this tick. One section per kind of thing on
## the table, each of which is its own question and answers it on its own.
## [param wire] is the host's account of what it has already told its clients about the floor,
## GAME.md 10.3. Given one, the pickups are sent as what changed, and the parts that hardly ever
## change only now and then, see [SlowParts]; without one, the whole of everything, which is what
## anything asking for a snapshot on its own wants.
static func build(match_node: Match, wire: PickupWire = null) -> Dictionary:
	var floor_state := (
		{"pickups": pickups_now(match_node).values(), "gone": [], "moved": [], "whole": true}
		if wire == null
		else wire.section(match_node)
	)
	var slow := wire.slow if wire != null else null
	if slow != null:
		slow.next(match_node.is_running())
	var data := {
		"state": match_node.state,
		"time": match_node.time_left,
		"countdown": match_node.countdown_left,
		"loading": [match_node.loading.x, match_node.loading.y],
		"payout":
		match_node.arena.junction.payout_multiplier if match_node.arena.junction != null else 1.0,
		"slots": _slots(match_node, slow),
		"karts": _karts(match_node, slow),
		"bullets": _bullets(match_node),
		"pickups": floor_state["pickups"],
		"gone": floor_state["gone"],
		"moved": floor_state["moved"],
		"whole": floor_state["whole"],
		"turrets": _turrets(match_node),
		"bombs": _bombs(match_node),
		"stains": _stains(match_node),
		"jackpots": _jackpots(match_node),
		"crates": _crates(match_node),
		"targets": _targets(match_node),
		"flush": _flush(match_node),
		# Whose flush is still paying and for how long, for the tally under the clock, GAME.md 8.3.
		"flush_lock": [match_node.flush_lock_slot, match_node.flush_lock_left],
		"bounty": match_node.bounty_slot,
		"bounty_left": match_node.bounty_left,
		# How many teams, which the host may change in the waiting room, GAME.md 9.6.
		"teams": match_node.rules.teams,
	}
	# The House's racks at the Final Hand, STORY.md 8.2, while any stand.
	var racks := _racks(match_node)
	if not racks.is_empty():
		data["racks"] = racks
	return data


## The players themselves: what they have scored and are carrying, and the joker pick in front
## of them if one is open.
static func _slots(match_node: Match, slow: SlowParts) -> Array:
	var data: Array = []
	for slot: PlayerSlot in match_node.slots:
		var kart := slot.kart
		var entry := {
			"banked": slot.banked,
			"kills": slot.kills,
			"deaths": slot.deaths,
			"coins": kart.pot.coins,
			"mult": kart.pot.mult,
			"partial": kart.pot.partial(),
			"item": String(kart.held_item.id) if kart.held_item != null else "",
			"reveal": kart.item_reveal_left,
			"queued": kart.queued,
			"jokers": kart.jokers.ids(),
			"human": slot.is_human(),
			"color": slot.color_index,
			"team": slot.team,
			"respawn": slot.respawn_left,
			"menu": kart.menu_open,
			"menu_index": kart.menu_index,
			"nitro_charge": kart.nitro_charge,
			"magnet": kart.pickup_radius_bonus,
			# How slow their line is, for a warning beside their name on every screen.
			"rtt": roundi(slot.round_trip),
		}
		# A name never changes during a match, but a client that joins late, or after a rematch,
		# is told it within half a second rather than looking at a room of strangers called P2,
		# GAME.md 10.3.
		var trait_id := String(slot.bot_trait.id) if slot.bot_trait != null else ""
		var named := {"name": slot.player_name, "trait": trait_id}
		_slow(entry, slow, "slot%d." % slot.index, named, slot.index)  # NO_TRANSLATE
		if slow == null or slow.due(slot.index):
			entry["stats"] = slot.stats.to_array()
		if slot.offer != null and not slot.offer.is_done():
			entry["offer"] = _offer(slot.offer)
		# Who sits a showdown out and when each kart went out of it, for every screen to rank it
		# the same, GAME.md 9.7a.
		if match_node.rules.showdown():
			entry["benched"] = slot.benched
			entry["out"] = slot.out_at
		data.append(entry)
	return data


static func _ids(jokers: Array[Joker]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for joker: Joker in jokers:
		ids.append(joker.id)
	return ids


static func _offer(offer: JokerOffer) -> Dictionary:
	var ids: Array = []
	for joker: Joker in offer.choices:
		ids.append(String(joker.id))
	return {
		"stage": offer.stage,
		"selected": offer.selected,
		"choices": ids,
		"chosen": String(offer.chosen.id) if offer.chosen != null else "",
		"keep": offer.keeping,
		"left": offer.keep_left,
	}


## Puts each of [param parts] into [param entry] that [param slow] wants in this snapshot, see
## [SlowParts], or every one of them for a snapshot that is not counting. [param owner] says whose
## they are, and [param beat] which beat of the slow ones is theirs.
static func _slow(
	entry: Dictionary, slow: SlowParts, owner: String, parts: Dictionary, beat: int
) -> void:
	for key: String in parts:
		if slow == null or slow.wants(owner + key, parts[key], beat):
			entry[key] = parts[key]


## Where every kart is and what it is doing, which is most of what a client draws.
static func _karts(match_node: Match, slow: SlowParts) -> Array:
	var data: Array = []
	for node: Node in match_node.get_children():
		var kart := node as Kart
		if kart == null:
			continue
		var entry := {
			"id": kart.get_instance_id(),
			"slot": kart.slot,
			"color": kart.color_index,
			"team": kart.team,
			"shape": kart.marker_index,
			"x": kart.global_position.x,
			"z": kart.global_position.z,
			"h": kart.motor.heading,
			"vx": kart.motor.velocity.x,
			"vz": kart.motor.velocity.z,
			"alive": kart.alive,
			"prot": kart.protection_left > 0.0,
			"shield": kart.shielded,
			"ring": kart.channel_progress,
			"drift": kart.motor.drifting,
			# How long the slide has run, so a watching client can see the drift sparks earn
			# their boost and flash when it is taken, the same as the driver does.
			"drift_time": kart.motor.drift_time,
			"aim": kart.aim_arrow_visible,
			"nitro": kart.nitro_active,
			"lives": kart.lives,
			"decoy": kart.is_decoy(),
		}
		var dressed := {"style": kart.style.to_array(), "plate": KartVisuals.plate_worn(kart)}
		_slow(entry, slow, "kart%d." % kart.get_instance_id(), dressed, kart.slot)  # NO_TRANSLATE
		data.append(entry)
	return data


static func _bullets(match_node: Match) -> Array:
	var data: Array = []
	for bullet: Bullet in match_node.bullets.bullets:
		(
			data
			. append(
				{
					"id": bullet.get_instance_id(),
					"x": bullet.global_position.x,
					"z": bullet.global_position.z,
					"vx": bullet.velocity.x,
					"vz": bullet.velocity.z,
					"r": bullet.radius,
					"c": bullet.color,
				}
			)
		)
	return data


## Everything lying on the floor right now, by the host's id for each, each kind carrying what it
## takes to build the right one back.
static func pickups_now(match_node: Match) -> Dictionary:
	var data: Dictionary[int, Dictionary] = {}
	for node: Node in match_node.arena.pickups.get_children():
		var pickup := node as Pickup
		if pickup == null or pickup.is_queued_for_deletion():
			continue
		var entry := {
			"id": pickup.get_instance_id(),
			"x": pickup.global_position.x,
			"z": pickup.global_position.z
		}
		# Still in the air. A kart bursting or a crate breaking throws what it was carrying clear
		# of itself, GAME.md 8.3, and a client that only ever saw the chips lying on the floor was
		# missing the half of that a player actually watches.
		var throw := pickup.throw_state()
		if not throw.is_empty():
			entry["from"] = throw[0]
			entry["left"] = throw[1]
		var chip := pickup as Chip
		var die := pickup as MultDie
		var box := pickup as ItemBox
		var card := pickup as FloorJoker
		if chip != null:
			entry["kind"] = "chip"
			entry["value"] = chip.value
			entry["gold"] = chip.gold
			entry["dropped"] = chip.dropped
		elif die != null:
			entry["kind"] = "die"
		elif box != null:
			entry["kind"] = "item"
			entry["item"] = String(box.fixed_item.id) if box.fixed_item != null else ""
		elif card != null:
			entry["kind"] = "joker"
			entry["joker"] = String(card.joker.id)
		else:
			continue
		data[entry["id"]] = entry
	return data


static func _turrets(match_node: Match) -> Array:
	var data: Array = []
	for node: Node in own_nodes(match_node, &"turrets"):
		var turret := node as Turret
		if turret != null and turret.alive:
			var entry := {
				"id": turret.get_instance_id(),
				"x": turret.global_position.x,
				"z": turret.global_position.z,
				"h": turret.rotation.y,
				"c": turret.color,
			}
			# The House's, by its age, which says how far out of the floor it is, STORY.md 8.2.
			if turret is HouseTurret:
				entry["f"] = (turret as HouseTurret).age
			data.append(entry)
	return data


## The House's racks at the Final Hand, STORY.md 8.2: where each stands, on how much floor, how old
## it is, which says how far out of the floor, and whose forecast it was raised at.
static func _racks(match_node: Match) -> Array:
	var data: Array = []
	for node: Node in own_nodes(match_node, HouseRack.GROUP):
		var rack := node as HouseRack
		if rack == null or rack.puppet or rack.is_queued_for_deletion():
			continue
		(
			data
			. append(
				{
					"id": rack.get_instance_id(),
					"x": rack.global_position.x,
					"z": rack.global_position.z,
					"w": rack.footprint.x,
					"d": rack.footprint.y,
					"y": rack.tall,
					"a": rack.age,
					"t": rack.target,
				}
			)
		)
	return data


static func _bombs(match_node: Match) -> Array:
	var data: Array = []
	for node: Node in own_nodes(match_node, &"bombs"):
		var bomb := node as Bomb
		if bomb != null and bomb.alive:
			(
				data
				. append(
					{
						"id": bomb.get_instance_id(),
						"x": bomb.global_position.x,
						"z": bomb.global_position.z,
						"c": bomb.color,
						"armed": bomb.armed,
						"fall": bomb.falling,
					}
				)
			)
	return data


static func _stains(match_node: Match) -> Array:
	var data: Array = []
	for node: Node in own_nodes(match_node, &"oil_stains"):
		var stain := node as OilStain
		if stain != null and not stain.is_queued_for_deletion():
			(
				data
				. append(
					{
						"id": stain.get_instance_id(),
						"owner": stain.owner_slot,
						"x": stain.global_position.x,
						"z": stain.global_position.z,
					}
				)
			)
	return data


static func _jackpots(match_node: Match) -> Array:
	var data: Array = []
	for zone: JackpotZone in match_node.arena.jackpot_zones:
		data.append({"active": zone.active, "chips": zone.chips})
	return data


static func _crates(match_node: Match) -> Array:
	var data: Array = []
	for crate: Crate in match_node.arena.crates:
		data.append(crate.alive)
	return data


## Which shooting targets are still standing, GAME.md 6.2. Only a bullet knocks one down and a
## client runs no bullets of its own, so without this a client watches a gallery nobody can hit.
static func _targets(match_node: Match) -> Array:
	var data: Array = []
	for target: Target in match_node.arena.targets:
		data.append(target.alive)
	return data


static func _flush(match_node: Match) -> Array:
	var data: Array = []
	for pad: FlushPad in match_node.arena.flush_pads:
		var entry := {
			"owner": pad.owner_slot,
			"color": pad.owner_color,
			"disabled": pad.disabled_left,
			"team": pad.owner_team,
		}
		data.append(entry)
	return data


## Renders a host snapshot on a match_node.puppet match.
static func apply(match_node: Match, data: Dictionary) -> void:
	if not match_node.puppet or match_node.arena == null:
		return
	var previous_state := match_node.state
	match_node.heard_at = Time.get_ticks_msec()
	match_node.state = data["state"]
	match_node.time_left = data["time"]
	match_node.countdown_left = data["countdown"]
	var loading: Array = data.get("loading", [0, 0])
	match_node.loading = Vector2i(loading[0], loading[1])
	if match_node.arena.junction != null:
		match_node.arena.junction.payout_multiplier = data["payout"]
	if match_node.state != previous_state and match_node.hud != null:
		match_node.hud.call("_on_state_changed", match_node.state)
		# Straight from nothing to the whistle is a client that has joined on the podium.
		if match_node.state == Match.State.RESULTS and previous_state == Match.State.LOBBY:
			match_node.hud.skip_the_whistle()
	match_node.rules.teams = int(data.get("teams", match_node.rules.teams))
	_ensure_slots(match_node, (data["slots"] as Array).size())
	_apply_karts(match_node, data["karts"])
	_apply_slots(match_node, data["slots"])
	_hear_own_kart(match_node)
	_apply_bullets(match_node, data["bullets"])
	_apply_pickups(match_node, data["pickups"], data.get("gone", []), bool(data.get("whole", true)))
	# The few that are going somewhere: pulled in by a Chip Magnet, or still in the air from
	# whatever dropped them. Everything else is where it was told to be once and stays there.
	for move: Array in data.get("moved", []):
		var moving: Variant = match_node.puppet_pickups.get(move[0])
		if is_instance_valid(moving):
			(moving as Pickup).global_position = Vector3(move[1], 0.0, move[2])
	_apply_turrets(match_node, data["turrets"])
	_apply_racks(match_node, data.get("racks", []))
	_apply_bombs(match_node, data.get("bombs", []))
	_apply_stains(match_node, data.get("stains", []))
	var jackpots: Array = data["jackpots"]
	for i: int in mini(jackpots.size(), match_node.arena.jackpot_zones.size()):
		match_node.arena.jackpot_zones[i].apply_puppet_state(
			jackpots[i]["active"], jackpots[i]["chips"]
		)
	var crates: Array = data["crates"]
	for i: int in mini(crates.size(), match_node.arena.crates.size()):
		var crate := match_node.arena.crates[i]
		if crate.alive and not crates[i]:
			Burst.spawn(match_node, crate.global_position, Palette.BLOCK, 0.9, 18)
		if crate.predicted_break():
			# This client drove through it and says so. Snapshots built before the host heard
			# about that would put the box back under the kart that has already gone through it,
			# so its own answer stands until the host has had time to agree, or not.
			if crates[i]:
				continue
			crate.settle_break(false)
			continue
		crate.visible = crates[i]
		crate.alive = crates[i]
		# A client may have taken this box off the floor itself on the strength of driving through
		# it. If the host says otherwise the box is back, and it has to be solid again with it.
		crate.collision_layer = Layers.WORLD if crates[i] else 0
	var targets: Array = data.get("targets", [])
	for i: int in mini(targets.size(), match_node.arena.targets.size()):
		match_node.arena.targets[i].apply_puppet_state(targets[i])
	match_node.bounty_slot = data.get("bounty", -1)
	match_node.bounty_left = data.get("bounty_left", 0.0)
	for slot: PlayerSlot in match_node.slots:
		if slot.kart != null:
			slot.kart.set_bounty(slot.index == match_node.bounty_slot)
	# Both blinks are about the karts on this screen rather than about anything the host knows,
	# and the snapshot has just said what every pot is worth, so a client works them out itself.
	# A map may have no Junction, GAME.md 6.3, and then there is nothing to blink.
	if match_node.arena.junction != null:
		match_node.arena.junction.hint = match_node.junction_hint()
		match_node.arena.junction.winning = match_node.junction_wins_it()
	# The whistle, GAME.md 8.1. A client never runs one, so the rig would keep sweeping while the
	# standings sat on the screen. Asked after the slots are in, since who won is read off them.
	if match_node.state != previous_state:
		if match_node.state == Match.State.RESULTS:
			MatchEnd.spotlight(match_node)
		elif previous_state == Match.State.RESULTS:
			match_node.arena.disco.clear_focus()
		if match_node.state == Match.State.COUNTDOWN:
			# A fresh match. The host built itself new ones of these when it started again; a
			# client keeps its own and has to be told to put them down, or the new match opens
			# at the excitement level the last one finished at, with the lights still going and
			# somebody still on a killing spree they earned in a game that is over.
			match_node.intensity.reset()
			match_node.announcer.forget_the_match()
			match_node.arena.disco.clear_focus()
	var flush: Array = data.get("flush", [])
	for i: int in mini(flush.size(), match_node.arena.flush_pads.size()):
		match_node.arena.flush_pads[i].apply_puppet_state(
			flush[i]["owner"], flush[i]["color"], flush[i]["disabled"], flush[i].get("team", -1)
		)
	var lock: Array = data.get("flush_lock", [-1, 0.0])
	match_node.flush_lock_slot = int(lock[0])
	match_node.flush_lock_left = float(lock[1])


## Members of a group that belong to this match. A host and a puppet match can share a scene
## tree, in tests and in a future split screen, and must never describe each other's nodes or
## reach into them. Anything that sweeps the tree by group asks this rather than the tree.
static func own_nodes(match_node: Match, group: StringName) -> Array[Node]:
	var result: Array[Node] = []
	for node: Node in match_node.get_tree().get_nodes_in_group(group):
		if match_node.is_ancestor_of(node):
			result.append(node)
	return result


static func _ensure_slots(match_node: Match, count: int) -> void:
	while match_node.slots.size() < count:
		var index := match_node.slots.size()
		var here := _input_here(match_node, index)
		var input: KartInput = here if here != null else KartInput.new()
		match_node.slots.append(PlayerSlot.new(index, input))


## The input this machine is polling for its own player. A puppet match whose session never
## handed one over, as a test driving snapshots directly does, gets one of its own: the local
## slot holds a player's input either way, which is what says somebody is here to play.
static func _local_input(match_node: Match) -> PlayerInput:
	if match_node.local_input == null:
		match_node.local_input = PlayerInput.new(DeviceInput.ANY, 0)
	return match_node.local_input


## The input [param index] is played on at this machine, or null for a seat played elsewhere: the
## first player's, or that of another who sat down beside them, GAME.md 10.3.
static func _input_here(match_node: Match, index: int) -> PlayerInput:
	if match_node.local_seats.has(index):
		return match_node.local_seats[index]
	return _local_input(match_node) if index == match_node.local_slot else null


static func _apply_slots(match_node: Match, entries: Array) -> void:
	for i: int in entries.size():
		var entry: Dictionary = entries[i]
		var slot := match_node.slots[i]
		var here := _input_here(match_node, i)
		if here != null and slot.input != here:
			slot.input = here
		slot.banked = entry["banked"]
		slot.kills = entry["kills"]
		slot.deaths = entry["deaths"]
		slot.color_index = entry["color"]
		slot.team = int(entry.get("team", -1))
		slot.respawn_left = entry["respawn"]
		slot.round_trip = float(entry.get("rtt", 0))
		slot.benched = bool(entry.get("benched", false))
		slot.out_at = int(entry.get("out", -1))
		# Only now and then, see [SlowParts]: missing, they are what they were.
		if entry.has("name"):
			# Somebody else's through this player's Steam filter, GAME.md 10.8.
			var named := str(entry["name"])
			slot.player_name = named if slot.is_local_human() else SteamWords.heard(named)
		if entry.has("stats"):
			slot.stats.from_array(entry["stats"])
		if entry.has("trait"):
			var named := StringName(entry["trait"])
			slot.bot_trait = match_node.bot_traits.by_id(named) if named != &"" else null
		if entry["human"] and not slot.is_human():
			slot.input = NetInput.new()
		elif not entry["human"] and slot.is_human() and not match_node.is_local_seat(i):
			slot.input = KartInput.new()
		if slot.kart != null:
			slot.kart.pot.coins = entry["coins"]
			slot.kart.pot.mult = entry["mult"]
			slot.kart.pot.set_partial(entry.get("partial", 0.0))
			slot.kart.held_item = _item_by_id(entry["item"])
			slot.kart.item_reveal_left = entry["reveal"]
			slot.kart.queued = entry.get("queued", 0)
			slot.kart.pickup_radius_bonus = entry.get("magnet", 1.0)
			# A hand at this machine is opened and walked here, GAME.md 10.3.
			if not match_node.is_local_seat(i):
				slot.kart.menu_open = entry["menu"]
				slot.kart.menu_index = entry["menu_index"]
			if not slot.kart.predicted:
				# A kart driven here spends its own tank and is corrected on it by the message
				# addressed to it, GAME.md 10.3. This figure is a round trip old.
				slot.kart.nitro_charge = entry.get("nitro_charge", 1.0)
			var jokers: Array[Joker] = []
			for id: String in entry["jokers"]:
				var joker := match_node.joker_catalog.by_id(StringName(id))
				if joker != null:
					jokers.append(joker)
			# A card just taken here stays in the hand until the host's word has it too: a
			# snapshot made before the host heard would take it out again, and the hand would be
			# dealt twice more, GAME.md 10.3.
			var before_the_answer := entry.has("offer") and _answered_here(match_node, i, slot)
			if not before_the_answer and not slot.changed_hand_lately():
				slot.kart.jokers.deal(jokers)
		if entry.has("offer") and _answered_here(match_node, i, slot):
			# This player has answered the pick and the host has not heard yet: the snapshot is
			# from before, and does not put the cards back up, GAME.md 10.3.
			pass
		elif entry.has("offer"):
			var offer_data: Dictionary = entry["offer"]
			var choices: Array[Joker] = []
			for id: String in offer_data["choices"]:
				var joker := match_node.joker_catalog.by_id(StringName(id))
				if joker != null:
					choices.append(joker)
			if slot.offer == null or slot.offer.is_done():
				slot.offer = JokerOffer.new(slot.kart, choices)
				slot.offer.choices = choices
				slot.offer.keeping = offer_data.get("keep", false)
				slot.offer.table = match_node
			elif match_node.is_local_seat(i):
				# A card this player had dealt again comes from the host, GAME.md 3.7: the one
				# thing of a pick of its own the host's word changes.
				if _ids(choices) != _ids(slot.offer.choices):
					slot.offer.choices = choices
			else:
				# Somebody else's pick, watched rather than made: the host says where their
				# cursor is and what they have taken.
				slot.offer.choices = choices
				slot.offer.stage = offer_data["stage"]
				slot.offer.selected = offer_data["selected"]
				slot.offer.chosen = (
					match_node.joker_catalog.by_id(StringName(offer_data["chosen"]))
					if offer_data["chosen"] != ""
					else null
				)
			# How long is left to choose a keep, which only the host counts down, see [KeepClock].
			slot.offer.keep_left = float(offer_data.get("left", slot.offer.keep_left))
		else:
			# The host has finished with it: the card is taken, the kart is coming back, and the
			# pick comes off the screen whoever was making it.
			slot.offer = null


## Whether [param slot], seat [param index], answered its pick here so lately that the host may not
## have heard yet, see [constant JokerOffer.ANSWER_HOLD].
static func _answered_here(match_node: Match, index: int, slot: PlayerSlot) -> bool:
	return match_node.is_local_seat(index) and slot.offer != null and slot.offer.answered_lately()


static func _item_by_id(id: String) -> PowerUp:
	if id == "":
		return null
	if _all_items == null:
		_all_items = load("res://data/powerups/all.tres")
	for item: PowerUp in _all_items.entries:
		if item.id == StringName(id):
			return item
	return null


## The ears over the kart this player drives, GAME.md 8.4. On the host they are put there as the
## kart is built; here a snapshot builds it, and which one is ours arrives in a message of its
## own, so it is looked at every snapshot. Without it they stayed in the middle of the room, and
## the one kart that should be loudest was as far off as anybody's.
static func _hear_own_kart(match_node: Match) -> void:
	if match_node.camera_rig == null:
		return
	for index: int in match_node.slots.size():
		if not match_node.is_local_seat(index):
			continue
		var own := match_node.kart_of(index)
		if own != null and not match_node.camera_rig.listener_targets.has(own):
			match_node.refresh_listener()
			return


static func _apply_karts(match_node: Match, entries: Array) -> void:
	var seen: Dictionary[int, bool] = {}
	var delta := float(NetSession.SNAPSHOT_EVERY_TICKS) / Engine.physics_ticks_per_second
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		seen[id] = true
		var kart: Kart = match_node.puppet_karts.get(id)
		var shape := int(entry.get("shape", -1))
		if kart != null:
			kart.team = int(entry.get("team", -1))
		if kart != null and (kart.color_index != entry["color"] or kart.marker_index != shape):
			# In another color since it was built, picked in the lobby, GAME.md 4.4, or on
			# another team, 3.14.
			kart.marker_index = shape
			KartVisuals.recolor(kart, entry["color"])
		if kart != null and entry.has("style"):
			# Dressed again since it was built, on one of the lobby's stalls, GAME.md 9.6.
			var style := PackedInt32Array(entry["style"])
			if style != kart.style.to_array():
				var was := kart.style
				kart.style = KartStyle.from_array(style)
				KartVisuals.redress(kart, was)
		if kart != null and entry.has("plate"):
			# The plate on its back as the host has it, GAME.md 4.4: a learner's L, a license plate,
			# or none, put on or taken off as the host's word changes.
			var worn := SteamWords.heard(str(entry["plate"]))
			if worn != KartVisuals.plate_worn(kart):
				KartVisuals.plate_like(kart.get_node_or_null("Body") as Node3D, worn)
		if kart == null:
			kart = match_node.KART_SCENE.instantiate()
			kart.name = "Puppet%d" % id
			kart.slot = entry["slot"]
			kart.color_index = entry["color"]
			kart.team = int(entry.get("team", -1))
			kart.marker_index = shape
			kart.style = KartStyle.from_array(entry.get("style", null))
			kart.rules = match_node.rules
			if entry["decoy"]:
				kart.decoy_owner = kart
			match_node.add_child(kart)
			kart.make_puppet()
			var plate := SteamWords.heard(str(entry.get("plate", "")))
			KartVisuals.plate_like(kart.get_node_or_null("Body") as Node3D, plate)
			kart.global_position = Vector3(entry["x"], 0.0, entry["z"])
			match_node.puppet_karts[id] = kart
			if not entry["decoy"] and entry["slot"] < match_node.slots.size():
				match_node.slots[entry["slot"]].kart = kart
				match_node.camera_rig.targets.append(kart)
		# The one this player drives sounds like their own; everybody else's sounds like a kart
		# somebody else is driving, which is what a bot sounds like, GAME.md 8.4. Asked every
		# snapshot rather than once at the kart's birth: the host says which slot is ours in a
		# message of its own, which arrives after the first karts have already been built, so a
		# kart that settled its voice on the way in would keep somebody else's all match.
		var mine: bool = match_node.is_local_seat(entry["slot"])
		kart.enable_sound(true, not mine)
		# The kart this player steers reads the input this machine is polling, even though the
		# host is the one moving it. Everything drawn from where they are pointing — the aim
		# guide, the swivel cannon's arrow — then points where their shot is going to go.
		if mine and entry["slot"] < match_node.slots.size():
			kart.input = match_node.slots[entry["slot"]].input
			if match_node.hud != null and not entry["decoy"]:
				match_node.hud.add_block(match_node.slots[entry["slot"]])
		kart.apply_puppet_state(entry, delta)
	for id: int in match_node.puppet_karts.keys():
		if not seen.has(id):
			var gone: Variant = match_node.puppet_karts[id]
			match_node.puppet_karts.erase(id)
			if not is_instance_valid(gone):
				continue
			var kart := gone as Kart
			match_node.camera_rig.targets.erase(kart)
			kart.queue_free()


static func _apply_bullets(match_node: Match, entries: Array) -> void:
	var seen: Dictionary[int, bool] = {}
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		seen[id] = true
		var bullet: Bullet = match_node.puppet_bullets.get(id)
		var velocity := Vector3(entry["vx"], 0.0, entry["vz"])
		if bullet == null:
			bullet = Bullet.new()
			bullet.setup_puppet(
				Vector3(entry["x"], 0.0, entry["z"]), velocity, entry["r"], entry["c"]
			)
			match_node.bullets.add_child(bullet)
			match_node.puppet_bullets[id] = bullet
		else:
			bullet.correct_puppet(Vector3(entry["x"], 0.0, entry["z"]), velocity)
	for id: int in match_node.puppet_bullets.keys():
		if not seen.has(id):
			var gone: Variant = match_node.puppet_bullets[id]
			match_node.puppet_bullets.erase(id)
			if is_instance_valid(gone):
				(gone as Bullet).queue_free()


## The floor, as the whole of it or as what changed, GAME.md 10.3. [param whole] says which: the
## whole floor also takes away anything this machine has that the host does not, which is how a
## client that has missed something is put right, and a difference only ever adds and removes what
## it names.
static func _apply_pickups(
	match_node: Match, entries: Array, gone: Array, whole: bool = true
) -> void:
	var seen: Dictionary[int, bool] = {}
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		seen[id] = true
		if match_node.puppet_pickups.has(id):
			continue
		var pickup: Pickup = null
		match String(entry["kind"]):
			"chip":
				var chip := Chip.new()
				chip.value = entry["value"]
				chip.gold = entry["gold"]
				chip.dropped = entry["dropped"]
				pickup = chip
			"die":
				pickup = MultDie.new()
			"item":
				var box := ItemBox.new()
				box.fixed_item = _item_by_id(entry["item"])
				pickup = box
			"joker":
				var card := FloorJoker.new()
				card.joker = match_node.joker_catalog.by_id(StringName(entry["joker"]))
				pickup = card
		if pickup == null:
			continue
		pickup.position = Vector3(entry["x"], 0.0, entry["z"])
		pickup.monitorable = false
		match_node.arena.pickups.add_child(pickup)
		match_node.puppet_pickups[id] = pickup
		# Caught mid-flight: it carries on from wherever the host had got to rather than starting
		# the throw again, so a client hearing about it late sees the end of the arc instead of a
		# fresh one landing after everybody else's has.
		if entry.has("left"):
			pickup.resume_throw(entry["from"], entry["left"])
	for id: int in gone:
		_take_pickup(match_node, id)
	if not whole:
		return
	for id: int in match_node.puppet_pickups.keys():
		if not seen.has(id):
			_take_pickup(match_node, id)


## One pickup off this machine's floor. The host does not say who took it; the kart on top of it
## did, so whatever it was flows into that kart here the same as it does for the player who took
## it. Saying the same id twice is nothing: a change is repeated for a few snapshots so that
## losing one packet does not leave a chip lying there, and the second telling finds nothing left.
static func _take_pickup(match_node: Match, id: int) -> void:
	if not match_node.puppet_pickups.has(id):
		return
	var leaving: Variant = match_node.puppet_pickups[id]
	match_node.puppet_pickups.erase(id)
	if not is_instance_valid(leaving):
		return
	var pickup := leaving as Pickup
	# Gone over a hole: down it, as on the host, rather than into whoever is nearest.
	if match_node.arena.is_over_pit(pickup.global_position):
		pickup.fall_into_pit()
		return
	var taker := _nearest_puppet_kart(match_node, pickup.global_position)
	if taker != null:
		PickupFlight.take(pickup, taker)
	pickup.queue_free()


## Whose kart took it, judged by who was near enough to. Each kart is asked about its own reach
## rather than a flat distance, because the Chip Magnet triples it: a chip pulled in from three
## meters away was outside the old answer, so nothing flew and the chip simply blinked out, which
## is the one thing GAME.md 8.3 says a pickup never does.
##
## The slack on top is for the moment between the snapshot being built and it being read here,
## in which the kart carried on driving.
static func _nearest_puppet_kart(match_node: Match, point: Vector3) -> Kart:
	var best: Kart = null
	var best_distance := INF
	for kart: Kart in match_node.puppet_karts.values():
		if not kart.alive:
			continue
		var reach := match_node.rules.pickup_radius * kart.pickup_radius_bonus + TAKEN_SLACK
		var distance := kart.global_position.distance_to(point)
		if distance <= reach and distance < best_distance:
			best_distance = distance
			best = kart
	return best


static func _apply_turrets(match_node: Match, entries: Array) -> void:
	var seen: Dictionary[int, bool] = {}
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		seen[id] = true
		var turret: Turret = match_node.puppet_turrets.get(id)
		if turret == null:
			turret = HouseTurret.new() if entry.has("f") else Turret.new()
			turret.puppet = true
			turret.color = entry["c"]
			match_node.add_child(turret)
			turret.collision_layer = 0
			match_node.puppet_turrets[id] = turret
		turret.global_position = Vector3(entry["x"], 0.0, entry["z"])
		turret.rotation.y = entry["h"]
		var house := turret as HouseTurret
		if house != null:
			house.age = float(entry.get("f", 0.0))
			house.lay()
	for id: int in match_node.puppet_turrets.keys():
		if not seen.has(id):
			var gone: Variant = match_node.puppet_turrets[id]
			match_node.puppet_turrets.erase(id)
			if not is_instance_valid(gone):
				continue
			var turret := gone as Turret
			Burst.spawn(match_node, turret.global_position, turret.color, 0.8, 14)
			turret.queue_free()


## Puppet racks mirror the host's, STORY.md 8.2, solid here as well for this screen's own kart; one
## that is no longer in the snapshot has gone into the floor.
static func _apply_racks(match_node: Match, entries: Array) -> void:
	var standing: Dictionary[int, HouseRack] = {}
	for node: Node in own_nodes(match_node, HouseRack.GROUP):
		var rack := node as HouseRack
		if rack != null and rack.puppet and rack.has_meta(&"id"):
			standing[int(rack.get_meta(&"id"))] = rack
	if entries.is_empty() and standing.is_empty():
		return
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		var rack: HouseRack = standing.get(id)
		standing.erase(id)
		if rack == null:
			var at := Vector3(entry["x"], 0.0, entry["z"])
			var across := Vector2(entry["w"], entry["d"])
			var tall := float(entry.get("y", 1.0))
			rack = HouseRack.raise(match_node, at, across, int(entry["t"]), match_node.arena, tall)
			rack.puppet = true
			rack.set_meta(&"id", id)
		rack.age = float(entry["a"])
	for gone: HouseRack in standing.values():
		gone.queue_free()


## Puppet bombs mirror the host's; one that vanishes from the snapshot went off, so its blast
## is shown here too.
## Puppet oil stains mirror the host's; they only ever appear and disappear.
static func _apply_stains(match_node: Match, entries: Array) -> void:
	var seen: Dictionary[int, bool] = {}
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		seen[id] = true
		if match_node.puppet_stains.has(id):
			continue
		var stain := OilStain.new()
		stain.puppet = true
		match_node.add_child(stain)
		stain.collision_layer = 0
		stain.global_position = Vector3(entry["x"], 0.0, entry["z"])
		stain.owner_slot = int(entry.get("owner", -1))
		match_node.puppet_stains[id] = stain
	for id: int in match_node.puppet_stains.keys():
		if not seen.has(id):
			var gone: Variant = match_node.puppet_stains[id]
			match_node.puppet_stains.erase(id)
			if is_instance_valid(gone):
				(gone as OilStain).queue_free()


static func _apply_bombs(match_node: Match, entries: Array) -> void:
	var seen: Dictionary[int, bool] = {}
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		seen[id] = true
		var bomb: Bomb = match_node.puppet_bombs.get(id)
		if bomb == null:
			bomb = Bomb.new()
			bomb.puppet = true
			bomb.color = entry["c"]
			match_node.add_child(bomb)
			bomb.collision_layer = 0
			match_node.puppet_bombs[id] = bomb
		# Glided to rather than set, as a magnet may be dragging it, see [method Bomb.drag].
		bomb.glide_to(Vector3(entry["x"], 0.0, entry["z"]))
		bomb.armed = entry["armed"]
		if entry.get("fall", false):
			bomb.fall()
	for id: int in match_node.puppet_bombs.keys():
		if not seen.has(id):
			var gone: Variant = match_node.puppet_bombs[id]
			match_node.puppet_bombs.erase(id)
			if not is_instance_valid(gone):
				continue
			var bomb := gone as Bomb
			# Gone down a hole rather than up: it went down here too, and is only taken away.
			if bomb.falling:
				bomb.queue_free()
			elif bomb.alive:
				bomb.explode()
