extends RefCounted

const Demo := preload("res://src/app/service_example.gd")
const S := Demo.Scenario
const T := Demo.Service
const World := Demo.World
const Codec := Demo.Codec
const Repository := preload("res://src/persistence/save_repository.gd")
const Auto := preload("res://src/battle/auto_resolver.gd")
const Fits := preload("res://tests/battle/test_tactical_combat.gd")
const A := Demo.HOME
const B := Demo.NEXT
const P := S.OFFICER
const GOLDEN := "res://tests/fixtures/saves/v17.json"


static func run(check: Callable) -> void:
	_entry(check)
	_pay(check)
	_career(check)
	_defection(check)
	_combat(check)
	_replay(check)
	_slots(check)
	var report := Demo.example()
	check.call(not report.is_empty() and report == Demo.example(), "Reproducible career branches")


static func _commission() -> World:
	var w := S.create()
	S.order(w, T.JOIN, {"faction_id": A})
	S.order(w, T.START)
	w.advance_time(T.WATCH_MIN)
	S.order(w, T.PROMOTE, {}, A)
	return w


static func _reserve(w: World) -> String:
	return w.reserve_encounter("contact", "vs_01", Vector2i.ZERO, {"blue": ["watch"], "red": ["pike"]},
			w.revision(), w.now_min())


static func _entry(check: Callable) -> void:
	var w := S.create()
	var before := w.campaign_hash()
	check.call(w.service_view(P).status == "independent" and w.service_view(P).wallet_cr == 0, "Independent start")
	check.call(w.service_view(A).is_empty() and w.payroll_view(P).is_empty()
			and w.player_reputation(B).is_empty(), "Private payroll and service record")
	check.call(S.order(w, T.START) == "invalid_transition", "No duty without membership")
	check.call(S.order(w, T.JOIN, {"faction_id": P}) == "invalid_faction", "Only recruiting factions")
	check.call(S.order(w, T.JOIN, {"faction_id": A}, B) == "unauthorised", "No forced enlistment")
	check.call(S.order(w, T.JOIN, {"faction_id": A, "rank": "Captain"}) == "invalid_faction", "No rank injection")
	var request := {"id": "entry", "actor_id": P, "type": T.JOIN, "expected_revision": 0,
			"payload": {"minute": 1, "faction_id": A}}
	check.call(w.submit(P, request).error_code == "stale_time", "Minute checked")
	request.payload.minute = 0
	check.call(w.submit(A, request).error_code == "invalid_actor", "Independent actor check")
	check.call(w.campaign_hash() == before, "Rejected orders leave all state untouched")
	check.call(w.submit(P, request).accepted, "Enlist")
	request.payload.faction_id = B
	check.call(w.service_view(P).faction_id == A and w.service_view(P).rank == ""
			and w.service_view(P).status == "contractor", "Contractor is a status")
	check.call(w.submit(P, request).error_code == "duplicate_command", "Enlistment cannot replay")
	request.id = "entry2"
	check.call(w.submit(P, request).error_code == "stale_revision", "Stale revision")
	check.call(S.order(w, T.JOIN, {"faction_id": B}) == "invalid_transition", "No simultaneous memberships")
	check.call(S.order(w, T.PROMOTE, {}, A) == "not_eligible", "Service required")
	check.call(S.order(w, T.DEFECT, {"faction_id": B}) == "" and w.service_view(P).dispute.is_empty(),
			"No government dispute for an uncommissioned contractor")
	check.call(S.order(w, T.RESIGN) == "" and S.order(w, T.JOIN, {"faction_id": A}) == "entry_refused",
			"Cannot immediately rejoin a betrayed employer")


static func _pay(check: Callable) -> void:
	var w := S.create()
	S.order(w, T.JOIN, {"faction_id": "consortium"})
	check.call(S.order(w, T.START, {"pay_cr": 999}) == "invalid_payload", "Salary is authored")
	check.call(S.order(w, T.START) == "" and w.service_view(P).duty.fleet_id == S.PERSONAL, "Contractor port watch")
	check.call(w.payroll_view("consortium") == {"available_cr": 520, "escrow_cr": 80}, "Pre-funded watch")
	var before := w.campaign_hash()
	check.call(S.order(w, T.RESIGN) == "on_duty" and S.order(w, T.START) == "on_duty"
			and w.campaign_hash() == before, "No double booking or resignation during duty")
	w.set_paused(true)
	w.advance_time(T.WATCH_MIN)
	check.call(w.now_min() == 0 and w.service_view(P).wallet_cr == 0, "No pay while paused")
	w.set_paused(false)
	w.advance_time(T.WATCH_MIN - 1)
	check.call(w.service_view(P).wallet_cr == 0, "No early pay")
	var loaded := Demo._reload(w)
	check.call(loaded != null and loaded.service_view(P).duty.due_min == T.WATCH_MIN, "Restore active payroll")
	var view := loaded.service_view(P)
	view.duty.escrow_cr = 9999
	loaded.advance_time(1)
	check.call(loaded.service_view(P).wallet_cr == 80 and loaded.service_view(P).completed == 1,
			"Detached projection and exact boundary settlement")
	loaded.advance_time(T.WATCH_MIN * 5)
	w.advance_time(T.WATCH_MIN * 5 + 1)
	check.call(loaded.campaign_hash() == w.campaign_hash() and w.service_view(P).wallet_cr == 80,
			"One settlement independent of time slicing")
	for i in 6:
		S.order(w, T.START)
		w.advance_time(T.WATCH_MIN)
	check.call(S.order(w, T.START) == "unfunded" and w.payroll_view("consortium").available_cr == 40
			and w.service_view(P).wallet_cr == 560, "Treasury runs down without creating credits")
	check.call(w.player_reputation(P).factions.consortium.military_reliability == 7, "Each watch counted once")


static func _career(check: Callable) -> void:
	var w := _commission()
	var post := w.service_view(P)
	check.call(post.rank == "Lieutenant" and post.assigned_fleet == "watch" and post.pay_cr == 120,
			"First commission and salary")
	check.call(w.entity("watch").controller_id == P and w.entity("warden").legal_owner_id == A,
			"Commission grants command only")
	check.call(w.entity("wren").legal_owner_id == P and w.fleet_members(S.PERSONAL) == ["wren"], "Private ship untouched")
	check.call(S.order(w, T.PROMOTE) == "unauthorised" and S.order(w, T.PROMOTE, {}, B) == "unauthorised",
			"Only employer promotes")
	check.call(S.order(w, T.PROMOTE, {}, A) == "not_eligible", "Past service cannot buy a second promotion")
	for rank in ["Commander", "Captain", "Commodore", "Rear Admiral", "Fleet Admiral"]:
		for i in 2:
			S.order(w, T.START)
			w.advance_time(T.WATCH_MIN)
		check.call(S.order(w, T.PROMOTE, {}, A) == "" and w.service_view(P).rank == rank,
				"Earn " + rank)
	check.call(S.order(w, T.PROMOTE, {}, A) == "not_eligible", "Rank ceiling")
	check.call(w.service_view(P).wallet_cr + w.payroll_view(A).available_cr == S.FUNDS[A], "Career payroll conserved")
	check.call(S.order(w, T.RESIGN) == "" and w.entity("watch").controller_id == A, "Resignation recalls commission")
	check.call(w.service_view(P).assigned_fleet == "" and w.service_view(P).status == "independent"
			and w.player_reputation(P).factions[A].relations == -2, "Resignation clears post and changes standing")
	check.call(w.entity("vs_01").sovereign_id == A and w.entity("warden").legal_owner_id == A,
			"Recall changes neither sovereignty nor title")
	check.call(Demo._reload(w) != null, "Replay the full ladder and recall")


static func _defection(check: Callable) -> void:
	var w := _commission()
	var count := w.entity_count()
	S.order(w, T.START)
	w.advance_time(720)
	check.call(w.payroll_view(A).escrow_cr == 120, "Commissioned watch funded")
	check.call(S.order(w, T.DEFECT, {"faction_id": A}) == "invalid_transition", "Cannot defect to self")
	check.call(S.order(w, T.DEFECT, {"faction_id": B}) == "", "Depart mid-watch")
	check.call(w.payroll_view(A) == {"available_cr": 3920, "escrow_cr": 0}
			and w.service_view(P).wallet_cr == 80, "Refund unfinished watch to former employer")
	check.call(w.player_reputation(P).factions[A].relations == -40 and w.service_view(P).rank == "",
			"Defection changes standing and strips commission")
	check.call(w.service_view(P).dispute.owner_id == A and w.entity("watch").controller_id == A
			and w.entity("warden").legal_owner_id == A, "No automatic seizure")
	check.call(Codec.encode(w, "service").text == FileAccess.get_file_as_string(GOLDEN).strip_edges(),
			"Stable disputed schema 17 fixture bytes")
	var before := w.campaign_hash()
	check.call(_reserve(w) == "fleet_unavailable", "Disputed fleet cannot fight")
	check.call(S.order(w, T.START) == "contested" and S.order(w, T.RESIGN) == "contested",
			"Outstanding claim cannot be discarded")
	for actor in [P, B]:
		check.call(S.order(w, T.SETTLE, {"decision": "cede"}, actor) == "unauthorised", "No self-awarded title")
	check.call(S.order(w, T.SETTLE, {"decision": "cede", "ship_id": "wren"}, A) == "invalid_settlement"
			and w.campaign_hash() == before, "No injected property or partial transfer")
	for decision in ["return", "cede"]:
		var branch := Demo._reload(w)
		check.call(branch != null and branch.service_view(P).dispute.owner_id == A, "Restore pending custody")
		check.call(S.order(branch, T.SETTLE, {"decision": decision}, A) == "", "Former government rules on custody")
		var recipient := B if decision == "cede" else A
		var fleet: String = S.FLEETS[recipient]
		check.call(branch.entity("warden").legal_owner_id == recipient and branch.entity("warden").fleet_id == fleet
				and branch.fleet_members(fleet).has("warden"), "Authoritative title and linked roster")
		check.call(branch.entity_count() == count and branch.fleet_members("watch").size()
				+ branch.fleet_members("pike").size() == 2 and branch.fleet_members(S.PERSONAL) == ["wren"],
				"Conserve both state hulls and private fleet")
		check.call(S.order(branch, T.SETTLE, {"decision": decision}, A) == "unauthorised", "No second settlement")
		branch.advance_time(720)
		check.call(branch.service_view(P).wallet_cr == 80 and Demo._reload(branch) != null, "No deferred double pay")
		check.call(S.order(branch, T.START) == "" and branch.payroll_view(B).escrow_cr == 80,
				"New government funds the next assignment")


static func _combat(check: Callable) -> void:
	var w := _commission()
	S.order(w, T.START)
	check.call(_reserve(w) == "fleet_unavailable", "No simultaneous battle and watch")
	w.advance_time(T.WATCH_MIN)
	check.call(_reserve(w) == "", "Assigned fleet ready after duty")
	check.call(S.order(w, T.DEFECT, {"faction_id": B}) == "not_at_boundary"
			and S.order(w, T.RESIGN) == "not_at_boundary", "Reserved fleets cannot change command")
	w.advance_encounter("contact", "deploy", w.revision(), "deployment")
	w.advance_encounter("contact", "start", w.revision(), "active")
	var fits := {"warden": Fits._fit(), "needle": Fits._fit()}
	fits.warden.mounts["front"] = Fits._slot()
	fits.needle.hull = 10
	var fight := Auto.resolve(w.encounter("contact"), Fits._catalogue(), fits)
	check.call(w.commit_battle(fight, "result", w.revision()).error_code == "", "Commit officer-led battle")
	check.call(w.battle_state("warden").controller_id == P, "Historical command recorded")
	S.order(w, T.DEFECT, {"faction_id": B})
	S.order(w, T.SETTLE, {"decision": "cede"}, A)
	var restored := Demo._reload(w)
	check.call(restored != null and restored.entity("warden").legal_owner_id == B
			and restored.battle_state("warden").legal_owner_id == A, "Replay combat before transfer, preserve provenance")


static func _replay(check: Callable) -> void:
	var text := FileAccess.get_file_as_string(GOLDEN).strip_edges()
	var loaded := Codec.decode(text)
	check.call(loaded.error_code == "" and Codec.encode(loaded.world, "service").text == text, "Canonical service save")
	var command := {"id": "service_4", "type": T.DEFECT, "actor_id": P, "expected_revision": 5,
			"payload": {"faction_id": B, "minute": 2160}}
	check.call(loaded.world.submit(P, command).error_code == "duplicate_command", "Replay guard survives loading")
	for fault in ["minute", "rank", "actor", "duplicate", "future", "digest", "title", "manifest", "missing"]:
		var data: Dictionary = JSON.parse_string(text)
		var log: Array = data.history.service.orders
		match fault:
			"minute": log[2].payload.minute = "1439"
			"rank": log[2].payload.rank = "Captain"
			"actor": log[2].actor_id = P
			"duplicate": log[4].id = log[0].id
			"future": log[4].payload.minute = "2161"
			"digest": data.history.service.digest = "forged"
			"title":
				for entity in data.world.entities:
					if entity.id == "warden":
						entity.legal_owner_id = P
			"manifest": data.content_manifest = []
			"missing": log.pop_back()
		data.erase("checksum")
		data.schema_version = 17
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		check.call(Codec.decode(JSON.stringify(data)).error_code != "", "Reject inconsistent save " + fault)


static func _slots(check: Callable) -> void:
	var w := _commission()
	var slot := "service_test_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var path := Repository.DIRECTORY.path_join("slot_" + slot + ".json")
	var first := w.campaign_hash()
	check.call(Repository.save_slot(slot, w, "service").error_code == "", "Write officer posting to a fresh slot")
	S.order(w, T.DEFECT, {"faction_id": B})
	check.call(Repository.save_slot(slot, w, "service").error_code == "", "Replace posting with disputed membership")
	var loaded := Repository.load_slot(slot)
	check.call(loaded.error_code == "" and loaded.source == "primary"
			and loaded.world.campaign_hash() == w.campaign_hash(), "Reload membership from disk")
	var prior := Codec.decode(FileAccess.get_file_as_string(path + ".bak"))
	check.call(prior.error_code == "" and prior.world.campaign_hash() == first, "Backup retains previous commission")
	var current: World = loaded.world
	check.call(S.order(current, T.SETTLE, {"decision": "cede"}, A) == "" and S.order(current, T.START) == "",
			"Settle and continue from the loaded record")
	current.advance_time(T.WATCH_MIN)
	check.call(S.order(current, T.PROMOTE, {}, B) == "" and current.entity("pike").controller_id == P
			and current.fleet_members("pike") == ["needle", "warden"]
			and current.entity("warden").legal_owner_id == B and Demo._reload(current) != null,
			"Recommission after cession without inheriting government title")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
