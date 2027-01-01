extends RefCounted
class_name DrEconomy

# Exact port of Dr. Driving 1.73 economy, shop, rewards, rating & achievements (src/economy.rs)

const DrMath = preload("res://game/dr_math.gd")
const DrCars = preload("res://game/dr_cars.gd")
const DrMission = preload("res://game/dr_mission.gd")
const DrSave = preload("res://game/dr_save.gd")

const RENT_DISTANCE: int = 30000
const MAX_DAMAGE: int = 9000
const MAX_UPGRADE: int = 10

const EXCHANGE_RATES := [
	[200, 2],
	[600, 5],
	[1500, 10],
]

enum Outcome {
	SUCCESS = 0,
	ACCIDENT = 1,
	NO_FUEL = 2,
	OPP_WIN = 3,
	OPP_LOSE = 4,
}

const ACHIEVEMENTS: Array[Dictionary] = [
	{"id": 0, "kind": 0, "required": 10000, "coin_reward": 200, "description": "Travel Distance 10+ km"},
	{"id": 1, "kind": 0, "required": 100000, "coin_reward": 500, "description": "Travel Distance 100+ km"},
	{"id": 2, "kind": 1, "required": 1000, "coin_reward": 200, "description": "Drift Length 1+ km"},
	{"id": 3, "kind": 1, "required": 10000, "coin_reward": 1000, "description": "Drift Length 10+ km"},
	{"id": 4, "kind": 2, "required": 10, "coin_reward": 200, "description": "Mission Clear 10+"},
	{"id": 5, "kind": 2, "required": 100, "coin_reward": 500, "description": "Mission Clear 100+"},
	{"id": 6, "kind": 3, "required": 10, "coin_reward": 200, "description": "Speed Mission Clear 10+"},
	{"id": 7, "kind": 4, "required": 10, "coin_reward": 200, "description": "Highway Mission Clear 10+"},
	{"id": 8, "kind": 5, "required": 10, "coin_reward": 200, "description": "Drift Mission Clear 10+"},
	{"id": 9, "kind": 6, "required": 10, "coin_reward": 200, "description": "Fuel Efficiency Mission Clear 10+"},
	{"id": 10, "kind": 7, "required": 10, "coin_reward": 200, "description": "VIP Escort Mission Clear 10+"},
	{"id": 11, "kind": 8, "required": 10, "coin_reward": 200, "description": "Speed Parking Mission Clear 10+"},
	{"id": 12, "kind": 9, "required": 10, "coin_reward": 200, "description": "Lane Submission Clear 10+"},
	{"id": 13, "kind": 9, "required": 100, "coin_reward": 500, "description": "Lane Submission Clear 100+"},
	{"id": 14, "kind": 10, "required": 10, "coin_reward": 200, "description": "Perfect Turn 10+"},
	{"id": 15, "kind": 10, "required": 100, "coin_reward": 500, "description": "Perfect Turn 100+"},
	{"id": 16, "kind": 11, "required": 100, "coin_reward": 200, "description": "Maximum Speed 100+ km/h"},
	{"id": 17, "kind": 12, "required": 10, "coin_reward": 1000, "description": "Driver Level 10"},
	{"id": 18, "kind": 13, "required": 1, "coin_reward": 200, "description": "Duel / MP First Win"},
	{"id": 19, "kind": 13, "required": 10, "coin_reward": 500, "description": "Duel / MP Win 10+"},
	{"id": 20, "kind": 13, "required": 100, "coin_reward": 1000, "description": "Duel / MP Win 100+"},
	{"id": 21, "kind": 14, "required": 10, "coin_reward": 200, "description": "Broken Brake Mission Clear 10+"},
	{"id": 22, "kind": 15, "required": 10, "coin_reward": 200, "description": "Truck Mission Clear 10+"},
	{"id": 23, "kind": 16, "required": 10, "coin_reward": 200, "description": "Lane Mission Clear 10+"},
]

static func base_exp_for_level(level: int) -> int:
	var total: int = 0
	var step_v: int = 4096
	for _i in level:
		total += step_v
		step_v = int((step_v * 5) / 4)
	return total

static func level_for_exp(exp_v: float) -> int:
	var threshold: int = 4096
	var step_v: int = 4096
	for level in 10:
		if exp_v < float(threshold):
			return level
		step_v = int((step_v * 5) / 4)
		threshold += step_v
	return 9

static func class_for_rating(rating: int) -> int:
	if rating < 0: return 0
	if rating < 1000: return 1
	if rating < 2000: return 2
	if rating < 3000: return 3
	if rating < 4000: return 4
	if rating < 6000: return 5
	return 6

static func owns_or_rents(s: DrSave, c: int) -> bool:
	if c < 0 or c >= DrCars.PLAYER_CARS:
		return false
	return s.has_car[c] if c < DrCars.PURCHASABLE_CARS else (s.car_rent[c] > 0)

static func _pay(s: DrSave, price: int) -> String:
	if price < 0:
		var cost: int = -price
		if cost > s.coin:
			return "NotEnough"
		s.coin -= cost
	else:
		if price <= 0 or price > s.gold:
			return "NotEnough"
		s.gold -= price
	return ""

static func buy_car(s: DrSave, c: int) -> String:
	if c < 1 or c >= DrCars.PURCHASABLE_CARS:
		return "InvalidCar"
	if s.has_car[c]:
		return "AlreadyOwned"
	var err: String = _pay(s, int(DrCars.car(c)["price"]))
	if not err.is_empty():
		return err
	s.has_car[c] = true
	return ""

static func rent_car(s: DrSave, c: int) -> String:
	if c < DrCars.PURCHASABLE_CARS or c >= DrCars.PLAYER_CARS:
		return "InvalidCar"
	if s.has_car[c] or s.car_rent[c] > 0:
		return "AlreadyOwned"
	var err: String = _pay(s, int(DrCars.car(c)["price"]))
	if not err.is_empty():
		return err
	s.car_rent[c] = RENT_DISTANCE
	s.car_damage[c] = 0
	return ""

static func buy_coin(s: DrSave, coins: int, gold_cost: int) -> String:
	if coins >= 1 and gold_cost >= 1 and s.gold >= gold_cost:
		s.gold -= gold_cost
		s.coin += coins
		return ""
	return "NotEnough"

# Returns -1 when not upgradable (matches Java returning -1 / Rust None)
static func upgrade_cost(s: DrSave, c: int, ability: int) -> int:
	if c < 0 or c >= DrCars.PLAYER_CARS or ability < 0 or ability > 5 or not owns_or_rents(s, c):
		return -1
	var cost: int = int(DrCars.car(c)["ability"][ability]) * 10 + int(s.upgrade[c][ability]) * 50 - 50
	return maxi(cost, 50)

# Side effect preserved from original: resets that car's damage to 0!
static func upgrade_car(s: DrSave, c: int, ability: int) -> String:
	var cost: int = upgrade_cost(s, c, ability)
	if cost < 0:
		return "NotUpgradable"
	if int(s.upgrade[c][ability]) >= MAX_UPGRADE:
		return "MaxUpgrade"
	if int(s.upgrade[c][ability]) > s.driver_level:
		return "LowDriverLevel"
	if cost > s.coin:
		return "NotEnough"
	s.coin -= cost
	s.upgrade[c][ability] = int(s.upgrade[c][ability]) + 1
	s.car_damage[c] = 0
	return ""

static func repair_cost(c: int, damage: int) -> int:
	if damage == 0:
		return 0
	var d: int = clampi(damage, 1000, 9000)
	return int((int(DrCars.car(c)["repair_cost"]) * d) / 40000)

static func repair_car(s: DrSave, c: int) -> Dictionary:
	if c < 0 or c >= DrSave.MAX_SAVE_CAR or s.car_damage[c] <= 0:
		return {"ok": false, "error": "NothingToRepair", "cost": 0}
	var cost: int = repair_cost(c, s.car_damage[c])
	if s.coin < cost:
		return {"ok": false, "error": "NotEnough", "cost": cost}
	s.coin -= cost
	s.car_damage[c] = 0
	return {"ok": true, "error": "", "cost": cost}

static func gold_for_sku(sku: String) -> int:
	match sku:
		"drdriving.gold200": return 200
		"drdriving.gold600": return 600
		"drdriving.gold1500": return 1500
		_: return -1

static func apply_purchase(s: DrSave, sku: String) -> bool:
	var g: int = gold_for_sku(sku)
	if g < 0:
		return false
	s.gold += g
	s.bought_gold += g
	return true

static func achievement_stat(s: DrSave, kind: int) -> int:
	match kind:
		0: return s.travel_distance
		1: return s.drift_distance
		2: return s.missions_clear_count
		3: return s.mission_clear[0]
		4: return s.mission_clear[1]
		5: return s.mission_clear[2]
		6: return s.mission_clear[3]
		7: return s.mission_clear[4]
		8: return s.mission_clear[5]
		9: return s.sub_mission
		10: return s.perfect_turn
		11: return int(float(s.max_speed) * 0.0036)
		12: return s.driver_level + 1
		13: return s.win
		14: return s.mission_clear[6]
		15: return s.mission_clear[7]
		16: return s.mission_clear[8]
		_: return 0

# run: {mission: int, car: int, travel_distance: float, drift_distance: float, travel_time: float,
#       coins_acquired: int, sub_missions: int, perfect_turns: int, speed_max: float, speed: float, score: float}
static func finish_mission(s: DrSave, run: Dictionary, outcome: int) -> Array[int]:
	var mission_i: int = int(run.get("mission", -1))
	var c: int = int(run.get("car", 0))
	var td: float = float(run.get("travel_distance", 0.0))
	var dd: float = float(run.get("drift_distance", 0.0))
	var tt: float = float(run.get("travel_time", 0.0))
	var smax: float = float(run.get("speed_max", 0.0))
	var spd: float = float(run.get("speed", 0.0))

	s.travel_distance = int(float(s.travel_distance) + td)
	s.drift_distance = int(float(s.drift_distance) + dd)
	s.travel_second = int(float(s.travel_second) + tt)
	s.coin += int(run.get("coins_acquired", 0))
	s.sub_mission += int(run.get("sub_missions", 0))
	s.perfect_turn += int(run.get("perfect_turns", 0))
	if smax * 1000.0 > float(s.max_speed):
		s.max_speed = int(smax * 1000.0)

	if mission_i != DrMission.TRUCK:
		s.car_damage[c] += int(0.05 * td + dd)
		if outcome == Outcome.ACCIDENT:
			var ab_dur: int = int(DrCars.car(c)["ability"][DrCars.ABILITY_DURABILITY])
			var up_dur: int = int(s.upgrade[c][DrCars.ABILITY_DURABILITY])
			var durability: int = ab_dur + 10 + up_dur
			var d: int = int((spd * 3000.0) / float(durability) + 300.0)
			if d < 321:
				d = 321
			s.car_damage[c] += d
		if s.car_damage[c] > MAX_DAMAGE:
			s.car_damage[c] = MAX_DAMAGE
		if c >= DrCars.PURCHASABLE_CARS:
			var left: int = int(float(s.car_rent[c]) - td)
			s.car_rent[c] = left
			if left < 0:
				s.car_rent[c] = 0
				s.car_damage[c] = 0

	var unlocked: Array[int] = []
	for a in ACHIEVEMENTS:
		var aid: int = int(a["id"])
		if s.achievement[aid]:
			continue
		if achievement_stat(s, int(a["kind"])) >= int(a["required"]):
			s.coin += int(a["coin_reward"])
			s.achievement[aid] = true
			unlocked.append(aid)
	return unlocked

static func complete_mission_success(s: DrSave, run: Dictionary) -> Dictionary:
	var mission_i: int = int(run["mission"])
	var sc: float = float(run.get("score", 0.0))
	var td: float = float(run.get("travel_distance", 0.0))
	var record_v: int = maxi(1, int(100.0 * sc))
	var reward_v: int = maxi(25, int(sc * 0.3 + td * 0.01 + 7.0))
	s.coin += reward_v
	s.driver_exp += reward_v * 15
	s.driver_level = level_for_exp(float(s.driver_exp))
	s.missions_clear_count += 1
	if mission_i >= 0 and mission_i < DrSave.MISSION_TYPES:
		s.mission_clear[mission_i] += 1
	var prev: int = s.record[mission_i] if (mission_i >= 0 and mission_i < DrSave.MISSION_TYPES) else 0
	var new_rec: bool = (record_v > prev) if prev > 0 else true
	if new_rec and mission_i >= 0 and mission_i < DrSave.MISSION_TYPES:
		s.record[mission_i] = record_v
	var unlocked: Array[int] = finish_mission(s, run, Outcome.SUCCESS)
	return {
		"reward_coins": reward_v,
		"record": record_v,
		"new_record": new_rec,
		"previous_record": prev,
		"unlocked": unlocked,
	}

static func finish_multiplayer(s: DrSave, run: Dictionary, outcome: int, opp_rating: int, friendly: bool) -> Dictionary:
	var won: bool = (outcome == Outcome.SUCCESS or outcome == Outcome.OPP_LOSE)
	var td: float = float(run.get("travel_distance", 0.0))
	if won:
		var c: int = maxi(5, int(td * 0.06))
		s.coin += c
		s.driver_exp += c * 5
		s.driver_level = level_for_exp(float(s.driver_exp))

	if not friendly:
		var mine: int = s.rating
		var d: int = clampi(int(DrMath.expected_score(float(mine), float(opp_rating)) * 200.0 + 0.5), 1, 199)
		if won:
			var gain: int = 200 - d
			opp_rating -= gain
			if mine < 4000:
				gain = 210 - d
			if mine < 2000:
				gain += 10
			if mine < 1000:
				gain += 10
			s.rating += gain
			s.win += 1
		else:
			s.rating -= d
			var od: int = d
			if opp_rating < 4000:
				od += 10
			if opp_rating < 2000:
				od += 10
			if opp_rating < 1000:
				od += 10
			opp_rating += od
			s.lose += 1

	s.rating = clampi(s.rating, -10000, 10000)
	opp_rating = clampi(opp_rating, -10000, 10000)
	if s.win > 100000:
		s.win = 100000

	var gold_bonus: bool = false
	if won and s.mb < 10000 and (outcome == Outcome.SUCCESS or td > 500.0):
		s.mb += 1
		s.gold += 1
		gold_bonus = true

	var unlocked: Array[int] = finish_mission(s, run, outcome)
	return {
		"won": won,
		"opponent_rating": opp_rating,
		"gold_bonus": gold_bonus,
		"unlocked": unlocked,
	}

static func matchmaking_channel(rating: int) -> int:
	return int((rating + 10000) / 1000) * 10

static func best_car_id(s: DrSave) -> int:
	for i in range(DrCars.PLAYER_CARS - 1, 0, -1):
		if owns_or_rents(s, i):
			return i
	return 0

static func award_offline_gold(s: DrSave, amount: int) -> void:
	if amount > 0:
		s.gold += amount
