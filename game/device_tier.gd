extends RefCounted
class_name DeviceTier

# Universal Hardware Spec Auto-Tuner & Capability Locker
# Classifies ANY Android / iOS / Desktop device into LOW (0), MID (1), HIGH (2), ULTRA (3)
# using live GPU adapter name/vendor, total physical RAM, CPU cores, and screen refresh rate.
# Prevents low-tier phones from choking on locked high-res/high-FPS settings while
# automatically unlocking full native PBR/HDR/MSAA/120Hz fidelity on flagship devices.

const TIER_LOW := 0
const TIER_MID := 1
const TIER_HIGH := 2
const TIER_ULTRA := 3

const TIER_NAMES := ["LOW", "MEDIUM", "HIGH", "ULTRA"]

static func detect() -> Dictionary:
	var is_headless := DisplayServer.get_name() == "headless"
	var is_mobile := OS.has_feature("mobile")
	var gpu := RenderingServer.get_video_adapter_name().strip_edges()
	var vendor := RenderingServer.get_video_adapter_vendor().strip_edges()
	var ram_gb := _read_ram_gb()
	var cores := OS.get_processor_count()
	var hz := 60
	if not is_headless:
		var raw_hz := DisplayServer.screen_get_refresh_rate()
		if raw_hz > 1.0:
			hz = roundi(raw_hz)

	var gl := (gpu + " " + vendor).to_lower()
	var tier := TIER_MID

	if not is_mobile:
		# Desktop / laptop GPU classification
		if _has_any(gl, ["rtx", "gtx", "rx ", "radeon rx", "arc ", "apple m", "titan", "quadro"]):
			tier = TIER_ULTRA
		elif _has_any(gl, ["iris xe", "iris plus", "radeon(tm) 7", "radeon 7", "radeon 8", "vega"]):
			tier = TIER_HIGH
		elif is_headless:
			tier = TIER_HIGH
		else:
			tier = TIER_MID
	else:
		# Mobile GPU classification (Qualcomm Adreno, ARM Mali/Immortalis, Samsung Xclipse, Apple, PowerVR)
		tier = _classify_mobile_gpu(gl, ram_gb, cores)

	# Hard RAM safety ceilings so low-memory phones never OOM regardless of GPU label
	if is_mobile and ram_gb > 0.5:
		if ram_gb < 4.3:
			tier = mini(tier, TIER_LOW)
		elif ram_gb < 5.6:
			tier = mini(tier, TIER_MID)
		elif ram_gb < 7.4:
			tier = mini(tier, TIER_HIGH)

	# Build allowed FPS limits filtered by BOTH hardware tier AND panel refresh rate
	var allowed_fps: Array[int] = [30, 40]
	match tier:
		TIER_LOW:
			allowed_fps = [30, 40]
		TIER_MID:
			allowed_fps = [30, 40, 60]
		TIER_HIGH:
			allowed_fps = [30, 40, 60]
			if hz >= 85:
				allowed_fps.append(90)
			if hz >= 110:
				allowed_fps.append(120)
		TIER_ULTRA:
			allowed_fps = [0, 60]
			if hz >= 85 or not is_mobile:
				allowed_fps.append(90)
			if hz >= 110 or not is_mobile:
				allowed_fps.append(120)
			if hz >= 135 or not is_mobile:
				allowed_fps.append(144)

	var default_fps := 40 if tier == TIER_LOW else (60 if tier <= TIER_HIGH else 0)
	var default_quality := tier # Automatically grant the highest safe spec tier!
	var gpu_short := gpu if not gpu.is_empty() else (vendor if not vendor.is_empty() else "UNKNOWN GPU")
	if gpu_short.length() > 26:
		gpu_short = gpu_short.substr(0, 26).strip_edges()

	return {
		"tier": tier,
		"tier_name": TIER_NAMES[tier],
		"max_quality": tier,
		"default_quality": default_quality,
		"allowed_fps": allowed_fps,
		"default_fps": default_fps,
		"gpu": gpu_short,
		"ram_gb": ram_gb,
		"cores": cores,
		"hz": hz,
		"is_mobile": is_mobile,
	}

static func _read_ram_gb() -> float:
	var mem_info := OS.get_memory_info()
	var ram_bytes := int(mem_info.get("physical", 0))
	if ram_bytes > 100_000_000:
		return float(ram_bytes) / 1073741824.0
	# Android / Linux fallback: read MemTotal from /proc/meminfo (in kB)
	if FileAccess.file_exists("/proc/meminfo"):
		var fp := FileAccess.open("/proc/meminfo", FileAccess.READ)
		if fp != null:
			var txt := fp.get_as_text()
			fp.close()
			var kb := _extract_first_int(txt, "MemTotal:\\s+([0-9]+)")
			if kb > 0:
				return float(kb) / 1048576.0
	return 0.0

static func _has_any(haystack: String, needles: Array[String]) -> bool:
	for n in needles:
		if haystack.contains(n):
			return true
	return false

static func _extract_first_int(text: String, prefix_regex: String) -> int:
	var rx := RegEx.new()
	if rx.compile(prefix_regex) != OK:
		return -1
	var m := rx.search(text)
	if m == null:
		return -1
	return m.get_string(1).to_int()

static func _classify_mobile_gpu(gl: String, ram_gb: float, cores: int) -> int:
	# Qualcomm Adreno
	if gl.contains("adreno"):
		var num := _extract_first_int(gl, "adreno[^0-9]*([0-9]{3})")
		if num >= 730 or (num >= 660 and num < 700) or num >= 800:
			return TIER_ULTRA # Snapdragon 888 / 8 Gen 1-3 / 8 Elite
		if num >= 640 and num < 660 or (num >= 710 and num < 730):
			return TIER_HIGH # Snapdragon 855 / 865 / 7+ Gen 2 / 7s
		if num >= 618 and num < 640:
			return TIER_MID # Snapdragon 720G / 730 / 778G / 695
		return TIER_LOW # Adreno 610-616 (incl. Pixel 3a XL Adreno 615), 5xx, 4xx, 3xx

	# ARM Immortalis (always flagship Dimensity 9200/9300/9400 / Tensor / Exynos)
	if gl.contains("immortalis"):
		return TIER_ULTRA

	# ARM Mali
	if gl.contains("mali"):
		var gnum := _extract_first_int(gl, "mali[^0-9a-z]*g([0-9]{2,3})")
		if gnum >= 715 or gnum >= 900:
			return TIER_ULTRA # G715 / G720 / G925
		if gnum in [77, 78, 710, 615] or gnum >= 76 and gnum < 100:
			return TIER_HIGH # Tensor G1-G3, Dimensity 8100/1200, Kirin 990
		if gnum in [52, 57, 68, 610]:
			return TIER_MID
		return TIER_LOW # Mali-G51, G31, Txxx

	# Samsung Xclipse (AMD RDNA2/3 mobile)
	if gl.contains("xclipse"):
		var xnum := _extract_first_int(gl, "xclipse[^0-9]*([0-9]{3})")
		return TIER_ULTRA if xnum >= 920 else TIER_HIGH

	# Apple A-series / M-series (iOS)
	if gl.contains("apple"):
		var anum := _extract_first_int(gl, "a([0-9]{2})")
		if anum >= 15 or gl.contains(" m"):
			return TIER_ULTRA
		if anum >= 12:
			return TIER_HIGH
		return TIER_MID

	# PowerVR (typically budget / older devices)
	if gl.contains("powervr") or gl.contains("img "):
		return TIER_LOW

	# Unknown GPU: safe heuristic based on RAM + CPU cores
	if ram_gb >= 10.5 and cores >= 8:
		return TIER_HIGH
	if ram_gb >= 5.5 and cores >= 6:
		return TIER_MID
	return TIER_LOW

# Concrete rendering parameters per unlocked quality tier (0..3)
static func profile(quality: int, is_mobile: bool) -> Dictionary:
	match clampi(quality, 0, 3):
		TIER_LOW:
			return {
				"label": "LOW  (0.58×)",
				"scale": 0.58 if is_mobile else 0.75,
				"msaa": Viewport.MSAA_DISABLED,
				"far": 165.0 if is_mobile else 220.0,
				"cam_far": 420.0 if is_mobile else 480.0,
				"rear_far": 90.0 if is_mobile else 160.0,
				"mirror_size": Vector2i(288, 48) if is_mobile else Vector2i(512, 84),
				"mirror_skip": 6 if is_mobile else 2,
				"shadow_splits": DirectionalLight3D.SHADOW_ORTHOGONAL,
				"shadow_dist": 44.0,
				"shadow_blur": 0.7,
				"glow": false,
				"aerial_fog": false,
				"fast_mode": true,
				"tile_radius": 1,
				"traffic_shadows": false,
			}
		TIER_MID:
			return {
				"label": "MEDIUM  (0.72×)" if is_mobile else "MEDIUM  (0.85×)",
				"scale": 0.72 if is_mobile else 0.85,
				"msaa": Viewport.MSAA_DISABLED,
				"far": 215.0 if is_mobile else 260.0,
				"cam_far": 470.0 if is_mobile else 500.0,
				"rear_far": 120.0 if is_mobile else 180.0,
				"mirror_size": Vector2i(384, 64) if is_mobile else Vector2i(640, 108),
				"mirror_skip": 3 if is_mobile else 2,
				"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
				"shadow_dist": 62.0,
				"shadow_blur": 1.2,
				"glow": false,
				"aerial_fog": false,
				"fast_mode": true,
				"tile_radius": 1,
				"traffic_shadows": false,
			}
		TIER_HIGH:
			return {
				"label": "HIGH  (0.86×)" if is_mobile else "HIGH  (0.95×)",
				"scale": 0.86 if is_mobile else 0.95,
				"msaa": Viewport.MSAA_DISABLED if is_mobile else Viewport.MSAA_2X,
				"far": 270.0 if is_mobile else 310.0,
				"cam_far": 510.0,
				"rear_far": 160.0 if is_mobile else 200.0,
				"mirror_size": Vector2i(544, 92) if is_mobile else Vector2i(896, 144),
				"mirror_skip": 2 if is_mobile else 1,
				"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if is_mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
				"shadow_dist": 78.0 if is_mobile else 104.0,
				"shadow_blur": 1.6,
				"glow": true,
				"aerial_fog": not is_mobile,
				"fast_mode": false,
				"tile_radius": 1 if is_mobile else 2,
				"traffic_shadows": true,
			}
		_: # TIER_ULTRA
			return {
				"label": "ULTRA  (1.0× HDR)" if is_mobile else "ULTRA  (NATIVE MSAA)",
				"scale": 1.0,
				"msaa": Viewport.MSAA_DISABLED if is_mobile else Viewport.MSAA_4X,
				"far": 320.0 if is_mobile else 360.0,
				"cam_far": 540.0,
				"rear_far": 210.0,
				"mirror_size": Vector2i(640, 112) if is_mobile else Vector2i(1280, 192),
				"mirror_skip": 1,
				"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
				"shadow_dist": 100.0 if is_mobile else 128.0,
				"shadow_blur": 1.8,
				"glow": true,
				"aerial_fog": true,
				"fast_mode": false,
				"tile_radius": 2,
				"traffic_shadows": true,
			}

static func clamp_fps_to_allowed(fps_val: int, allowed: Array) -> int:
	if allowed.has(fps_val):
		return fps_val
	# When migrating from 0 (AUTO) on a capped device, grant its highest safe FPS cap
	if fps_val == 0:
		return int(allowed[allowed.size() - 1])
	var best := int(allowed[0])
	for a_v in allowed:
		var ai := int(a_v)
		if ai != 0 and ai <= fps_val and ai > best:
			best = ai
	return best
