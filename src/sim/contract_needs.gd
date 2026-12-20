extends RefCounted
## Trusted simulation inputs for one assessment. Callers rebuild the complete set
## after arrivals and consumption. Never accept a player-provided list of needs.

const Freight := preload("res://src/sim/freight_service.gd")
const World := Freight.World

var rows: Array[Dictionary] = []


func _add(sponsor: String, template: String, target: String, subject := "", quantity := 1,
		inbound := 0, until := World.Clock.MAX_MINUTE) -> void:
	rows.append({"sponsor_id": sponsor, "template_id": template, "target_id": target,
			"subject_id": subject, "quantity": quantity, "inbound": inbound, "until_min": until})


func markets(service: Freight) -> void:
	for gap in service.shortage_report():
		_add(gap.sponsor_id, "base:deliver_shortage", gap.site_id, gap.commodity_id, gap.quantity, gap.inbound)


func escort(service: Freight, owner: String, shipment_id: String, threatened: bool) -> void:
	var trip := service.shipment_view(owner, shipment_id)
	if threatened and trip.get("status") == "in_transit":
		_add(owner, "base:escort_convoy", shipment_id, trip.destination_id, 1, 0, trip.arrival_min)


## Threat identification comes from the sponsor's intelligence, not a fleet scan.
func hunt(world: World, sponsor: String, fleet_id: String, identified_trade_threat: bool) -> void:
	var fleet := world.entity(fleet_id)
	if (not identified_trade_threat or fleet.get("kind") != World.Kind.FLEET
			or fleet.controller_id == sponsor):
		return
	for ship in world.fleet_members(fleet_id):
		if world.battle_state(ship).get("hull", 1) > 0:
			_add(sponsor, "base:hunt_raider", fleet_id)
			return


## Only the public contact ID leaves the sponsor's site register.
func survey(sponsor: String, known_sites: Dictionary, site_id: String) -> void:
	var site: Dictionary = known_sites.get(site_id, {})
	if site.get("surveyed") == false and site.get("of_interest") == true:
		_add(sponsor, "base:survey_site", site_id)


func wreck(world: World, sponsor: String, wreck_id: String, slot: String, customer := "") -> void:
	var yard := world.yard_view(sponsor if customer == "" else customer)
	if not customer.is_empty() and (yard.is_empty() or world.entity(yard.service.station_id).controller_id != sponsor):
		return
	var salvage: Dictionary = yard.get("salvage", {})
	var record: Dictionary = salvage.get("wrecks", {}).get(wreck_id, {})
	if record.get("claim") == "" and record.lots.has(slot):
		_add(sponsor, "base:recover_wreck", wreck_id, record.lots[slot].definition_id, 1, 0, record.expires_min)
