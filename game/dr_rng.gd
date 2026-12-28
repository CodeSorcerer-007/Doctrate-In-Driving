extends RefCounted
class_name DrRandom

# Bit-exact port of java.util.Random (48-bit LCG) without signed-64-bit multiplication overflow.
# Matches JDK & DrDriving-PC src/rng.rs exactly.
# MULT = 0x5DEECE66D = (0x5DE << 24) + 0xECE66D

const MULT_HI: int = 0x5DE
const MULT_LO: int = 0xECE66D
const ADD: int = 0xB
const MASK24: int = 0xFFFFFF
const MASK48: int = 0xFFFFFFFFFFFF

var _seed_hi: int = 0
var _seed_lo: int = 0

func _init(seed_val: int = 0) -> void:
	set_seed(seed_val)

static func from_entropy() -> DrRandom:
	var t: int = Time.get_ticks_usec() ^ (int(Time.get_unix_time_from_system() * 1000000.0))
	return DrRandom.new(t ^ 0x2545F4914F6CDD1D)

func set_seed(seed_val: int) -> void:
	# ((seed as u64) ^ MULT) & MASK
	var s48: int = (seed_val ^ 0x5DEECE66D) & MASK48
	_seed_hi = (s48 >> 24) & MASK24
	_seed_lo = s48 & MASK24

func _next(bits: int) -> int:
	# 48-bit multiply mod 2^48 using two 24-bit limbs:
	# (hi*2^24 + lo) * (MULT_HI*2^24 + MULT_LO) + ADD  (mod 2^48)
	# = (lo * MULT_LO) + ((hi * MULT_LO + lo * MULT_HI) mod 2^24) * 2^24 + ADD
	# Max intermediate term: 0xFFFFFF * 0xECE66D = 2.6e14 << 9.2e18 (signed 64-bit max!)
	var lo_prod: int = _seed_lo * MULT_LO + ADD
	var carry: int = lo_prod >> 24
	var new_lo: int = lo_prod & MASK24
	var hi_sum: int = ((_seed_hi * MULT_LO) & MASK24) + ((_seed_lo * MULT_HI) & MASK24) + carry
	var new_hi: int = hi_sum & MASK24
	_seed_hi = new_hi
	_seed_lo = new_lo
	var full: int = (new_hi << 24) | new_lo
	var raw: int = full >> (48 - bits)
	# Sign-extend to 32-bit signed int (matching Java `int`)
	if bits == 32 and raw >= 0x80000000:
		return raw - 0x100000000
	return raw

func next_float() -> float:
	return float(_next(24)) / float(1 << 24)

func next_int() -> int:
	return _next(32)

func next_int_bound(bound: int) -> int:
	assert(bound > 0, "bound must be positive")
	if (bound & (-bound)) == bound:
		return (bound * _next(31)) >> 31
	while true:
		var bits: int = _next(31)
		var val: int = bits % bound
		if (bits - val + (bound - 1)) >= 0:
			return val
	return 0
