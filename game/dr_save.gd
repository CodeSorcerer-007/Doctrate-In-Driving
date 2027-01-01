extends RefCounted
class_name DrSave

# Exact port of Dr. Driving 1.73 SaveGame model (src/save.rs / drdriving.o)
# JSON format is 100% compatible with Dr. Driving Android & DrDriving-PC save.json!

const SERIAL_VERSION: String = "1.0"
const MAX_SAVE_CAR: int = 32
const MAX_ACHIEVEMENT: int = 32
const MISSION_TYPES: int = 9
const MAX_ABILITY: int = 6

var not_first: bool = false
var music_disabled: bool = false
var sound_disabled: bool = false
var left_wheel: bool = false
var right_driver: bool = false
var accel_disabled: bool = true
var show_yard: bool = false
var gui_size: int = 2
var rate_rewarded: bool = false

var driver_level: int = 0
var driver_exp: int = 0
var wheel_sensitivity: int = 0
var coin: int = 0
var gold: int = 0
var bought_gold: int = 0

var has_car: Array[bool] = []
var car_damage: Array[int] = []
var car_rent: Array[int] = []
var upgrade: Array = [] # Array of 32 Array[int] of len 6

var record: Array[int] = []
var mission_clear: Array[int] = []
var achievement: Array[bool] = []

var travel_distance: int = 0
var drift_distance: int = 0
var accident_no: int = 0
var missions_clear_count: int = 0
var travel_second: int = 0
var max_speed: int = 0
var perfect_turn: int = 0
var sub_mission: int = 0
var cs: int = 0

var win: int = 0
var lose: int = 0
var rating: int = 0
var mb: int = 0

func _init() -> void:
	reset_defaults()

func reset_defaults() -> void:
	not_first = false
	music_disabled = false
	sound_disabled = false
	left_wheel = false
	right_driver = false
	accel_disabled = true
	show_yard = false
	gui_size = 2
	rate_rewarded = false
	driver_level = 0
	driver_exp = 0
	wheel_sensitivity = 0
	coin = 0
	gold = 0
	bought_gold = 0

	has_car.resize(MAX_SAVE_CAR)
	has_car.fill(false)
	has_car[0] = true
	car_damage.resize(MAX_SAVE_CAR)
	car_damage.fill(0)
	car_rent.resize(MAX_SAVE_CAR)
	car_rent.fill(0)
	upgrade.clear()
	for _i in MAX_SAVE_CAR:
		var u: Array[int] = [0, 0, 0, 0, 0, 0]
		upgrade.append(u)

	record.resize(MISSION_TYPES)
	record.fill(0)
	mission_clear.resize(MISSION_TYPES)
	mission_clear.fill(0)
	achievement.resize(MAX_ACHIEVEMENT)
	achievement.fill(false)

	travel_distance = 0
	drift_distance = 0
	accident_no = 0
	missions_clear_count = 0
	travel_second = 0
	max_speed = 0
	perfect_turn = 0
	sub_mission = 0
	cs = 0
	win = 0
	lose = 0
	rating = 0
	mb = 0

static func zero_for_country(country: String) -> DrSave:
	var s := DrSave.new()
	var c: String = country.to_lower()
	if c == "kr":
		return s
	if c == "gb" or c == "us":
		s.show_yard = true
	return s

func to_json_string() -> String:
	var m := {}
	m["version"] = SERIAL_VERSION
	m["bNotFirst"] = not_first
	m["musicDisabled"] = music_disabled
	m["soundDisabled"] = sound_disabled
	m["bLeftWheel"] = left_wheel
	m["bAccelDisabled"] = accel_disabled
	m["bRightDriver"] = right_driver
	m["bShowYard"] = show_yard
	m["iGuiSize"] = clampi(gui_size, 0, 2)
	m["bRateRewarded"] = rate_rewarded
	m["iDriverLevel"] = driver_level
	m["iDriverExp"] = driver_exp
	m["iWheelSensitivity"] = clampi(wheel_sensitivity, -4, 4)
	m["iCoin"] = coin
	m["iGold"] = gold
	m["iBoughtGold"] = bought_gold
	for i in MAX_SAVE_CAR:
		m["bHasCar%d" % i] = true if i == 0 else has_car[i]
		m["iCarDamage%d" % i] = car_damage[i]
		var packed: int = 0
		for a in MAX_ABILITY:
			packed += (int(upgrade[i][a]) & 15) << (a * 4)
		m["iUpgrade%d" % i] = packed
		m["iCarRent%d" % i] = car_rent[i]
	for i in MISSION_TYPES:
		m["iRecord%d" % i] = record[i]
		m["iMissionClear%d" % i] = mission_clear[i]
	m["iTravelDistance"] = travel_distance
	m["iDriftDistance"] = drift_distance
	m["iAccidentNo"] = accident_no
	m["iMissionsClearCount"] = missions_clear_count
	m["iTravelSecond"] = travel_second
	m["iMaxSpeed"] = max_speed
	m["iPerfectTurn"] = perfect_turn
	m["iSubMission"] = sub_mission
	for i in MAX_ACHIEVEMENT:
		m["bAchievement%d" % i] = achievement[i]
	m["iCS"] = cs
	m["iWin"] = win
	m["iLose"] = lose
	m["iRating"] = rating
	m["iMB"] = mb
	return JSON.stringify(m)

static func from_json_lenient(s: String) -> DrSave:
	var save := DrSave.new()
	save._load_into(s)
	return save

static func from_json_strict(s: String) -> Dictionary:
	var save := DrSave.new()
	var err: String = save._load_into(s)
	if not err.is_empty():
		return {"ok": false, "error": err, "save": save}
	return {"ok": true, "error": "", "save": save}

static func _get_i(o: Dictionary, k: String) -> Variant:
	if not o.has(k):
		return null
	var v = o[k]
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return int(v)
	return null

static func _get_b(o: Dictionary, k: String) -> Variant:
	if not o.has(k):
		return null
	var v = o[k]
	if typeof(v) == TYPE_BOOL:
		return bool(v)
	return null

func _load_into(s: String) -> String:
	if s.strip_edges().is_empty():
		return ""
	var parsed = JSON.parse_string(s)
	if typeof(parsed) != TYPE_DICTIONARY:
		return "not an object"
	var o: Dictionary = parsed
	if not o.has("version") or typeof(o["version"]) != TYPE_STRING:
		return "no version"
	var version: String = str(o["version"])
	if version != SERIAL_VERSION:
		return "Unexpected loot format %s" % version

	var bval
	var ival
	bval = _get_b(o, "bNotFirst")
	if bval == null: return "missing bNotFirst"
	not_first = bval
	bval = _get_b(o, "musicDisabled")
	if bval == null: return "missing musicDisabled"
	music_disabled = bval
	bval = _get_b(o, "soundDisabled")
	if bval == null: return "missing soundDisabled"
	sound_disabled = bval
	bval = _get_b(o, "bLeftWheel")
	if bval == null: return "missing bLeftWheel"
	left_wheel = bval
	bval = _get_b(o, "bRightDriver")
	if bval == null: return "missing bRightDriver"
	right_driver = bval
	bval = _get_b(o, "bShowYard")
	if bval == null: return "missing bShowYard"
	show_yard = bval
	bval = _get_b(o, "bRateRewarded")
	if bval == null: return "missing bRateRewarded"
	rate_rewarded = bval
	ival = _get_i(o, "iGuiSize")
	gui_size = clampi(ival if ival != null else 2, 0, 2)
	ival = _get_i(o, "iDriverLevel")
	if ival == null: return "missing iDriverLevel"
	driver_level = ival
	ival = _get_i(o, "iDriverExp")
	if ival == null: return "missing iDriverExp"
	driver_exp = ival
	ival = _get_i(o, "iWheelSensitivity")
	if ival == null: return "missing iWheelSensitivity"
	wheel_sensitivity = ival
	ival = _get_i(o, "iCoin")
	if ival == null: return "missing iCoin"
	coin = ival
	ival = _get_i(o, "iGold")
	if ival == null: return "missing iGold"
	gold = ival
	ival = _get_i(o, "iBoughtGold")
	if ival == null: return "missing iBoughtGold"
	bought_gold = ival
	ival = _get_i(o, "iTravelDistance")
	if ival == null: return "missing iTravelDistance"
	travel_distance = ival
	ival = _get_i(o, "iDriftDistance")
	if ival == null: return "missing iDriftDistance"
	drift_distance = ival
	ival = _get_i(o, "iAccidentNo")
	if ival == null: return "missing iAccidentNo"
	accident_no = ival
	ival = _get_i(o, "iMissionsClearCount")
	if ival == null: return "missing iMissionsClearCount"
	missions_clear_count = ival
	ival = _get_i(o, "iTravelSecond")
	if ival == null: return "missing iTravelSecond"
	travel_second = ival
	ival = _get_i(o, "iMaxSpeed")
	if ival == null: return "missing iMaxSpeed"
	max_speed = ival
	ival = _get_i(o, "iPerfectTurn")
	if ival == null: return "missing iPerfectTurn"
	perfect_turn = ival
	ival = _get_i(o, "iSubMission")
	if ival == null: return "missing iSubMission"
	sub_mission = ival
	ival = _get_i(o, "iCS")
	if ival == null: return "missing iCS"
	cs = ival

	for i in 6:
		ival = _get_i(o, "iRecord%d" % i)
		if ival == null: return "missing iRecord%d" % i
		record[i] = ival
		ival = _get_i(o, "iMissionClear%d" % i)
		if ival == null: return "missing iMissionClear%d" % i
		mission_clear[i] = ival
	var caps := [10000, 10000, 10000, 12000, 12000, 10000]
	for i in 6:
		record[i] = mini(record[i], caps[i])
	for i in MAX_ACHIEVEMENT:
		bval = _get_b(o, "bAchievement%d" % i)
		if bval == null: return "missing bAchievement%d" % i
		achievement[i] = bval
	for i in MAX_SAVE_CAR:
		bval = _get_b(o, "bHasCar%d" % i)
		if bval == null: return "missing bHasCar%d" % i
		has_car[i] = bval
		ival = _get_i(o, "iCarDamage%d" % i)
		if ival == null: return "missing iCarDamage%d" % i
		car_damage[i] = ival
		ival = _get_i(o, "iUpgrade%d" % i)
		if ival == null: return "missing iUpgrade%d" % i
		var packed: int = ival
		for a in MAX_ABILITY:
			var sh: int = a * 4
			upgrade[i][a] = ((15 << sh) & packed) >> sh
	has_car[0] = true
	bval = _get_b(o, "bAccelDisabled")
	if bval == null: return "missing bAccelDisabled"
	accel_disabled = bval
	ival = _get_i(o, "iWin")
	if ival == null: return "missing iWin"
	win = ival
	ival = _get_i(o, "iLose")
	if ival == null: return "missing iLose"
	lose = ival
	ival = _get_i(o, "iRating")
	if ival == null: return "missing iRating"
	rating = ival
	for i in MAX_SAVE_CAR:
		ival = _get_i(o, "iCarRent%d" % i)
		if ival == null: return "missing iCarRent%d" % i
		var r: int = ival
		if r < 0 or r > 30000:
			r = 0
		car_rent[i] = r
	ival = _get_i(o, "iMB")
	if ival == null: return "missing iMB"
	mb = ival
	record[6] = mini(record[6], 12000)
	for i in range(6, MISSION_TYPES):
		ival = _get_i(o, "iRecord%d" % i)
		if ival == null: return "missing iRecord%d" % i
		record[i] = ival
		ival = _get_i(o, "iMissionClear%d" % i)
		if ival == null: return "missing iMissionClear%d" % i
		mission_clear[i] = ival
	record[7] = mini(record[7], 12000)
	record[8] = mini(record[8], 10000)
	return ""
