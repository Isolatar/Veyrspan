extends RefCounted
## Pure ranking. The caller supplies one observer's feasible opportunities,
## never a world, opponent account or unrestricted market catalogue.

const PROCURE := "procure"
const TRADE := "trade"
const PATROL := "patrol"
const REINFORCE := "reinforce"
const BUILD := "construct"
const SETTLE := "settle"
# Provisional percentages. Weights affect priority, never actual prices.
const DOCTRINE := {
	"base:consortium": {TRADE: 150, PATROL: 75, BUILD: 100, REINFORCE: 90, SETTLE: 80},
	"base:directorate": {TRADE: 100, PATROL: 100, BUILD: 140, REINFORCE: 150, SETTLE: 80},
	"base:alliance": {TRADE: 80, PATROL: 180, BUILD: 90, REINFORCE: 130, SETTLE: 140},
}


## Benefits, costs and risk are integer CR or comparable estimates. A
## future payout cannot cover today's purchase. Ties use persistent IDs.
static func choose(doctrine: String, cash: int, floor_cr: int, options: Array) -> Dictionary:
	if not DOCTRINE.has(doctrine) or floor_cr < 0 or cash < floor_cr:
		return {}
	var best := {}
	for row: Dictionary in options:
		if row.spend_cr < 0 or row.spend_cr > cash - floor_cr or row.risk_cr < 0:
			continue
		var net: int = row.benefit_cr - row.spend_cr - row.risk_cr
		var weight: int = DOCTRINE[doctrine].get(row.kind, 100)
		var score := net * weight
		if score <= 0 or (not best.is_empty() and (score < best.score
				or (score == best.score and row.id >= best.id))):
			continue
		best = row.duplicate(true)
		best.merge({"score": score, "net_cr": net, "weight": weight})
	return best
