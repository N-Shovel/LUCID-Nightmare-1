class_name Lucidity
extends Meter
## Filled by noticing dream errors, spent on Bend (and full-power Dawnbreak later).


## Spend `amount` if there's enough. Returns false (and spends nothing) if not.
func try_spend(amount: float) -> bool:
	if value < amount:
		return false
	value -= amount
	return true
