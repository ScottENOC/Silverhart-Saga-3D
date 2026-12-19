class_name GarmentFabricPatterns
extends RefCounted
## Small cached procedural fabric swatches for the 33 catalogue materials.
## The source GLBs contain plain base-colour materials, so these textures make
## each catalogue pattern visible without baking clothing into character bodies.

const TEXTURE_SIZE := 64
static var _cache: Dictionary = {}

static func get_texture(material_id: String) -> Texture2D:
	if _cache.has(material_id):
		return _cache[material_id] as Texture2D
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var u := (float(x) + 0.5) / float(TEXTURE_SIZE)
			var v := (float(y) + 0.5) / float(TEXTURE_SIZE)
			var sample := _sample(material_id, u, v)
			image.set_pixel(x, y, Color(sample, sample, sample, _alpha(material_id, u, v)))
	var texture := ImageTexture.create_from_image(image)
	_cache[material_id] = texture
	return texture

static func _noise(x: float, y: float) -> float:
	var value: float = sin(x * 127.1 + y * 311.7) * 43758.5453
	return value - floor(value)

static func _distance_to_grid(value: float, count: float) -> float:
	var cell := value * count
	return abs((cell - floor(cell)) - 0.5)

static func _sample(id: String, u: float, v: float) -> float:
	var fine_x := _distance_to_grid(u, 18.0)
	var fine_y := _distance_to_grid(v, 18.0)
	var diagonal: float = abs((u * 18.0 + v * 18.0) - round(u * 18.0 + v * 18.0))
	var noise := _noise(floor(u * 14.0), floor(v * 14.0))
	var value: float = 0.88
	match id:
		"solid":
			value = 1.0
		"khaki":
			value = 0.68 + noise * 0.28
		"camo", "hide":
			value = 0.38 if noise < 0.28 else (0.68 if noise < 0.68 else 1.0)
		"kente", "shuka":
			var stripe_x := 1.0 if _distance_to_grid(u, 8.0) < 0.07 else 0.0
			var stripe_y := 1.0 if _distance_to_grid(v, 8.0) < 0.07 else 0.0
			value = 0.38 + 0.62 * maxf(stripe_x, stripe_y)
		"asooke":
			value = 0.48 if _distance_to_grid(u, 24.0) < 0.045 else 0.92
		"ankara":
			value = 0.35 if abs((u * 6.0 - floor(u * 6.0) - 0.5)) + abs((v * 6.0 - floor(v * 6.0) - 0.5)) < 0.22 else 0.95
		"ankara_floral", "tropical":
			var fx: float = u * 5.0 - floor(u * 5.0) - 0.5
			var fy: float = v * 5.0 - floor(v * 5.0) - 0.5
			var radius: float = sqrt(fx * fx + fy * fy)
			value = 0.4 if radius < 0.13 or (radius > 0.22 and radius < 0.28) else 0.95
		"ankara_web":
			value = 0.45 if fine_x < 0.035 or fine_y < 0.035 or diagonal < 0.035 else 0.95
		"adire":
			value = 0.42 if noise > 0.84 else 0.96
		"adire_panel":
			value = 0.48 if _distance_to_grid(u, 4.0) < 0.035 or _distance_to_grid(v, 6.0) < 0.035 else 0.88
		"lace":
			value = 0.5 if fine_x < 0.055 or fine_y < 0.055 else (0.78 if noise > 0.75 else 1.0)
		"damask":
			value = 0.62 + 0.34 * abs(sin(u * 34.0 + sin(v * 24.0)) * cos(v * 27.0))
		"denim":
			value = 0.55 if diagonal < 0.08 else (0.76 if noise > 0.65 else 0.96)
		"foil":
			value = 0.48 + noise * 0.52
		"jersey":
			value = 0.76 if fine_y < 0.07 else 0.96
		"leather", "nappa":
			# Fine-grained hide variation; avoid the large discrete patches used by camouflage.
			var grain: float = _noise(floor(u * 56.0), floor(v * 56.0))
			var broad: float = _noise(floor(u * 7.0), floor(v * 7.0))
			var natural_fibre: float = abs(sin((u * 37.0) + sin(v * 19.0)) * cos(v * 29.0))
			value = 0.78 + grain * 0.10 + broad * 0.05 + natural_fibre * 0.05
		"leopard":
			var lx: float = u * 7.0 - floor(u * 7.0) - 0.5
			var ly: float = v * 7.0 - floor(v * 7.0) - 0.5
			var lr: float = sqrt(lx * lx + ly * ly)
			value = 0.32 if lr > 0.20 and lr < 0.31 else (0.58 if lr < 0.20 else 0.96)
		"linen":
			value = 0.55 if fine_x < 0.06 or fine_y < 0.06 else 0.94
		"patent":
			value = 0.78 + 0.22 * abs(sin(v * 11.0))
		"pleated":
			value = 0.55 + 0.42 * abs(sin(u * 62.0))
		"satin":
			value = 0.72 + 0.28 * abs(sin((u + v) * 22.0))
		"shemagh":
			value = 0.42 if diagonal < 0.06 or abs((u * 18.0 - v * 18.0) - round(u * 18.0 - v * 18.0)) < 0.06 else 0.95
		"striped":
			value = 0.42 if _distance_to_grid(v, 9.0) < 0.13 else 0.96
		"suiting":
			value = 0.52 if _distance_to_grid(u, 28.0) < 0.035 else 0.96
		"tattered":
			value = 0.35 if noise > 0.90 else 0.92
		"techwear":
			value = 0.42 if fine_x < 0.035 or fine_y < 0.035 or (fine_x < 0.08 and fine_y < 0.08) else 0.95
		"workwear":
			value = 0.55 if fine_x < 0.08 or fine_y < 0.08 else 0.92
		_:
			value = 0.9
	return clampf(value, 0.18, 1.0)

static func _alpha(id: String, u: float, v: float) -> float:
	if id == "open_lace":
		var dx := _distance_to_grid(u, 12.0)
		var dy := _distance_to_grid(v, 12.0)
		return 1.0 if dx < 0.065 or dy < 0.065 or abs(dx - dy) < 0.035 else 0.22
	if id == "fishnet":
		var dx := _distance_to_grid(u, 10.0)
		var dy := _distance_to_grid(v, 10.0)
		return 1.0 if dx < 0.075 or dy < 0.075 else 0.18
	return 1.0
