class_name WorldBuilder
extends Node3D
## Builds the complete Kestrel Valley battlefield procedurally: terrain, sky,
## roads, foliage, bases, five objective compounds, collision and animated flags.

const GRID := 112
const WORLD_SIZE := 340.0
const HALF_WORLD := 170.0
const HDR_PATH := "res://assets/cc0/rocky_ridge_puresky/polyhaven_rocky_ridge_puresky/rocky_ridge_puresky_2k.hdr"
const GRASS_DIFF := "res://assets/cc0/grass_ground/polyhaven_grass_ground/grass_ground_diff_2k.jpg"
const GRASS_NOR := "res://assets/cc0/grass_ground/polyhaven_grass_ground/grass_ground_nor_gl_2k.jpg"
const ROCK_DIFF := "res://assets/cc0/rock_ground_02/polyhaven_rock_ground_02/rock_ground_02_diff_2k.jpg"
const ROCK_NOR := "res://assets/cc0/rock_ground_02/polyhaven_rock_ground_02/rock_ground_02_nor_gl_2k.jpg"
const ROADS := [
	[Vector2(0, 122), Vector2(0, -4)],
	[Vector2(0, -4), Vector2(0, -122)],
	[Vector2(0, -4), Vector2(-42, 10)],
	[Vector2(-42, 10), Vector2(-82, 58)],
	[Vector2(-82, 58), Vector2(-12, 116)],
	[Vector2(-12, 116), Vector2(0, 122)],
	[Vector2(0, -4), Vector2(46, -44)],
	[Vector2(46, -44), Vector2(84, -72)],
	[Vector2(84, -72), Vector2(14, -115)],
	[Vector2(14, -115), Vector2(0, -122)],
	[Vector2(-42, 10), Vector2(46, -44)],
]
const FLATS := [
	Vector2(-82, 58), Vector2(-42, 10), Vector2(0, -4), Vector2(46, -44), Vector2(84, -72),
	Vector2(0, 122), Vector2(0, -122), Vector2(10, 24),
]

var flags: Array[Dictionary] = []
var point_roots: Array[Node3D] = []
var spawn_points: Dictionary = {0: [], 1: []}
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var menu_mode := false
var _rng := RandomNumberGenerator.new()
var _terrain_material: ShaderMaterial
var _flag_shader: Shader
var _tree_positions: Array[Vector2] = []


static func height_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := sin(x * 0.031 + 0.4) * cos(z * 0.027 - 0.3) * 2.05 + sin((x + z) * 0.052 + 1.1) * 0.65 + cos(x * 0.083 - z * 0.061) * 0.33
	for f in FLATS:
		var d := p.distance_to(f)
		h *= smoothstep(21.0, 43.0, d)
	var edge := maxf(absf(x), absf(z))
	if edge > 140.0:
		h += pow(clampf((edge - 140.0) / 30.0, 0.0, 1.0), 1.65) * 24.0
	return h


static func road_factor(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 999.0
	for seg in ROADS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return clampf(1.0 - (best - 2.3) / 3.3, 0.0, 1.0)


static func point_position(index: int) -> Vector3:
	var p: Vector3 = GameData.POINTS[index]["pos"]
	return Vector3(p.x, height_at(p.x, p.z), p.z)


func build(as_menu: bool = false) -> void:
	menu_mode = as_menu
	_rng.seed = 300419
	_flag_shader = load("res://shaders/flag.gdshader")
	_build_environment()
	_build_terrain()
	_build_mountains()
	_build_scatter()
	for team in [GameData.TEAM_VANGUARD, GameData.TEAM_LEGION]:
		_build_base(team)
	_build_harbor()
	_build_foundry()
	_build_crossroads()
	_build_relay()
	_build_depot()
	for i in range(GameData.POINTS.size()):
		set_point_state(i, -1, -1, 0.0)
	if menu_mode:
		_build_diorama()
		_build_smoke_columns()


# ---------------------------------------------------------------------------
# Environment, terrain and distant silhouettes
# ---------------------------------------------------------------------------

func _build_environment() -> void:
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	var hdr: Texture2D = load(HDR_PATH)
	if hdr != null:
		sm.panorama = hdr
		sm.energy_multiplier = 0.95
	else:
		var fallback := ProceduralSkyMaterial.new()
		fallback.sky_top_color = Color("#1b3a53")
		fallback.sky_horizon_color = Color("#e3a36d")
		fallback.ground_bottom_color = Color("#1a2020")
		fallback.ground_horizon_color = Color("#b98767")
		sky.sky_material = fallback
	if hdr != null:
		sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3(0.0, deg_to_rad(-58.0), 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.52
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 7.0
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_strength = 0.82
	env.glow_bloom = 0.07
	env.glow_hdr_threshold = 1.25
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.42, 0.5, 0.52)
	env.fog_light_energy = 0.62
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0010
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.2
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-35.0, -39.0, 0.0)
	sun.light_color = Color("#ffe0b8")
	sun.light_energy = 1.18
	sun.shadow_enabled = true
	sun.shadow_bias = 0.055
	sun.shadow_normal_bias = 1.35
	sun.directional_shadow_max_distance = 210.0
	sun.directional_shadow_fade_start = 0.82
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_pancake_size = 30.0
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-52.0, 138.0, 0.0)
	fill.light_color = Color("#8ab8da")
	fill.light_energy = 0.17
	fill.shadow_enabled = false
	add_child(fill)


func _build_terrain() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var step := WORLD_SIZE / float(GRID)
	for iz in range(GRID + 1):
		for ix in range(GRID + 1):
			var x := -HALF_WORLD + ix * step
			var z := -HALF_WORLD + iz * step
			var y := height_at(x, z)
			var eps := 0.8
			var dx := height_at(x + eps, z) - height_at(x - eps, z)
			var dz := height_at(x, z + eps) - height_at(x, z - eps)
			var n := Vector3(-dx, 2.0 * eps, -dz).normalized()
			var slope := 1.0 - n.y
			var rock := clampf((slope - 0.028) / 0.115, 0.0, 1.0)
			rock = maxf(rock, clampf((y - 5.5) / 14.0, 0.0, 0.76))
			var dirt := road_factor(x, z) * 0.95
			verts.append(Vector3(x, y, z))
			normals.append(n)
			uvs.append(Vector2(x, z) * 0.01)
			colors.append(Color(rock, dirt, 0.0, 1.0))
	for iz in range(GRID):
		for ix in range(GRID):
			var a := iz * (GRID + 1) + ix
			var b := a + 1
			var c := a + GRID + 1
			var d := c + 1
			# Godot treats clockwise triangles as front-facing; this winding
			# produces upward-facing normals with the grid laid out in +X / +Z.
			indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = load("res://shaders/terrain.gdshader")
	_terrain_material.set_shader_parameter("grass_tex", load(GRASS_DIFF))
	_terrain_material.set_shader_parameter("grass_nor", load(GRASS_NOR))
	_terrain_material.set_shader_parameter("rock_tex", load(ROCK_DIFF))
	_terrain_material.set_shader_parameter("rock_nor", load(ROCK_NOR))
	_terrain_material.set_shader_parameter("tint", Vector3(0.78, 0.93, 0.68))
	mesh.surface_set_material(0, _terrain_material)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)

	var faces := PackedVector3Array()
	for tri in indices:
		faces.append(verts[tri])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _build_mountains() -> void:
	var root := Node3D.new()
	root.name = "DistantRidges"
	add_child(root)
	var ridge_mat := ModelFactory.material(Color("#425861"), 0.98, 0.0)
	for i in range(26):
		var ang := TAU * float(i) / 26.0 + _rng.randf_range(-0.08, 0.08)
		var radius := _rng.randf_range(268.0, 372.0)
		var height := _rng.randf_range(74.0, 150.0)
		var width := _rng.randf_range(68.0, 118.0)
		var mi := KEEP_SCALE_CYL(radius * sin(ang), radius * cos(ang), width, height)
		mi.material_override = ridge_mat
		mi.rotation.y = _rng.randf_range(0.0, TAU)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	# A nearer band of foothills closes the gap between playable terrain and ridges.
	var hill_mat := ModelFactory.material(Color("#30442f"), 0.98, 0.0)
	for i in range(22):
		var ang := TAU * float(i) / 22.0 + 0.11
		var radius := _rng.randf_range(182.0, 226.0)
		var height := _rng.randf_range(20.0, 54.0)
		var width := _rng.randf_range(38.0, 70.0)
		var mi := KEEP_SCALE_CYL(radius * sin(ang), radius * cos(ang), width, height)
		mi.material_override = hill_mat
		mi.position.y = height * 0.5 - 8.0
		mi.rotation.y = _rng.randf_range(0.0, TAU)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


func KEEP_SCALE_CYL(x: float, z: float, radius: float, height: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius * _rng.randf_range(0.12, 0.3)
	mesh.height = height
	mesh.radial_segments = 7
	mesh.rings = 2
	mi.mesh = mesh
	mi.position = Vector3(x, height * 0.5 - 14.0, z)
	return mi


func _make_multimesh(mesh: Mesh, transforms: Array, colors: Array, mat: Material, cast_shadow: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _is_near_flat(p: Vector2, radius: float) -> bool:
	for f in FLATS:
		if p.distance_to(f) < radius:
			return true
	return false


func _build_scatter() -> void:
	var scatter := Node3D.new()
	scatter.name = "Scatter"
	add_child(scatter)

	# Conifers: three canopy layers per trunk, with per-instance colour variation.
	_tree_positions.clear()
	var attempts := 0
	while _tree_positions.size() < 168 and attempts < 1800:
		attempts += 1
		var x := _rng.randf_range(-150.0, 150.0)
		var z := _rng.randf_range(-150.0, 150.0)
		var p := Vector2(x, z)
		if road_factor(x, z) > 0.03 or _is_near_flat(p, 34.0):
			continue
		if p.length() < 34.0 or absf(x) < 9.0:
			continue
		var ok := true
		for tpos in _tree_positions:
			if p.distance_to(tpos) < 4.6:
				ok = false
				break
		if ok:
			_tree_positions.append(p)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.25
	trunk_mesh.height = 3.2
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.02
	cone_mesh.bottom_radius = 1.55
	cone_mesh.height = 3.1
	cone_mesh.radial_segments = 8
	cone_mesh.rings = 1
	var trunk_mat := ModelFactory.material(Color.WHITE, 0.96, 0.0)
	trunk_mat.vertex_color_use_as_albedo = true
	var leaf_mat := ModelFactory.material(Color.WHITE, 0.94, 0.0)
	leaf_mat.vertex_color_use_as_albedo = true
	var trunk_tf: Array = []
	var trunk_col: Array = []
	var layer_tf: Array = [[], [], []]
	var layer_col: Array = [[], [], []]
	for p in _tree_positions:
		var x := p.x
		var z := p.y
		var base_y := height_at(x, z)
		var s := _rng.randf_range(0.82, 1.42)
		var rot := _rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, rot).scaled(Vector3(s, s, s))
		trunk_tf.append(Transform3D(basis, Vector3(x, base_y + 1.55 * s, z)))
		trunk_col.append(Color("#4a3b2b").lerp(Color("#62503a"), _rng.randf()))
		var leaf_base := Color("#334b2d").lerp(Color("#566a35"), _rng.randf())
		var layer_scales: Array[float] = [1.0, 0.78, 0.54]
		var layer_heights: Array[float] = [2.65, 3.95, 5.05]
		for layer in range(3):
			var scale_t: float = layer_scales[layer] * s * _rng.randf_range(0.92, 1.09)
			var basis_l := Basis(Vector3.UP, rot + layer * 0.7).scaled(Vector3(scale_t, scale_t, scale_t))
			var off_y: float = layer_heights[layer] * s
			layer_tf[layer].append(Transform3D(basis_l, Vector3(x, base_y + off_y, z)))
			var lc: Color = leaf_base.lightened(0.03 * layer).darkened(_rng.randf_range(-0.05, 0.1))
			layer_col[layer].append(lc)
	scatter.add_child(_make_multimesh(trunk_mesh, trunk_tf, trunk_col, trunk_mat))
	for layer in range(3):
		scatter.add_child(_make_multimesh(cone_mesh, layer_tf[layer], layer_col[layer], leaf_mat))

	# Boulders and broken slabs.
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.8
	rock_mesh.height = 1.35
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var rock_mat := ModelFactory.material(Color.WHITE, 0.96, 0.0)
	rock_mat.vertex_color_use_as_albedo = true
	var rock_tf: Array = []
	var rock_col: Array = []
	var rock_tries := 0
	while rock_tf.size() < 92 and rock_tries < 900:
		rock_tries += 1
		var x := _rng.randf_range(-144.0, 144.0)
		var z := _rng.randf_range(-144.0, 144.0)
		if road_factor(x, z) > 0.05 or _is_near_flat(Vector2(x, z), 31.0):
			continue
		var s := _rng.randf_range(0.55, 1.7)
		var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s * _rng.randf_range(0.8, 1.5), s * _rng.randf_range(0.45, 0.9), s * _rng.randf_range(0.8, 1.5)))
		rock_tf.append(Transform3D(b, Vector3(x, height_at(x, z) + 0.15 * s, z)))
		rock_col.append(Color("#67685f").lerp(Color("#8b8874"), _rng.randf()))
	scatter.add_child(_make_multimesh(rock_mesh, rock_tf, rock_col, rock_mat))

	# Dry grass tufts give the ground near-eye texture at almost no cost.
	var tuft_mesh := CylinderMesh.new()
	tuft_mesh.top_radius = 0.008
	tuft_mesh.bottom_radius = 0.075
	tuft_mesh.height = 0.36
	tuft_mesh.radial_segments = 3
	tuft_mesh.rings = 1
	var tuft_mat := ModelFactory.material(Color.WHITE, 0.98, 0.0, Color(0, 0, 0), 0.0, false, false, true)
	tuft_mat.vertex_color_use_as_albedo = true
	var tuft_tf: Array = []
	var tuft_col: Array = []
	var tuft_tries := 0
	while tuft_tf.size() < 2400 and tuft_tries < 8500:
		tuft_tries += 1
		var x := _rng.randf_range(-138.0, 138.0)
		var z := _rng.randf_range(-138.0, 138.0)
		if road_factor(x, z) > 0.12:
			continue
		var s := _rng.randf_range(0.55, 1.15)
		var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.6), s))
		tuft_tf.append(Transform3D(b, Vector3(x, height_at(x, z) + 0.15 * s, z)))
		tuft_col.append(Color("#41552f").lerp(Color("#71814a"), _rng.randf()))
	scatter.add_child(_make_multimesh(tuft_mesh, tuft_tf, tuft_col, tuft_mat, false))


# ---------------------------------------------------------------------------
# Reusable construction helpers
# ---------------------------------------------------------------------------

func _solid_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot_y: float = 0.0, rough: float = 0.82, metal: float = 0.0, mat: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	ModelFactory.add_box(body, Vector3.ZERO, size, color, Vector3.ZERO, rough, metal, mat)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	return body


func _solid_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot_y: float = 0.0, rough: float = 0.82, metal: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	ModelFactory.add_cyl(body, Vector3.ZERO, radius, height, color, Vector3.ZERO, rough, metal, radius, 16)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	body.add_child(cs)
	return body


func _sandbag_wall(parent: Node3D, pos: Vector3, rot_y: float, length: float = 5.6, rows: int = 3) -> StaticBody3D:
	var colors := [Color("#a69672"), Color("#8d7d5d"), Color("#b5a37d"), Color("#786b51")]
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	var bag_count := int(ceil(length / 0.66))
	var bag_w := length / float(bag_count)
	for r in range(rows):
		var stagger := 0.0 if r % 2 == 0 else bag_w * 0.5
		for i in range(bag_count):
			var x := -length * 0.5 + (float(i) + 0.5) * bag_w + stagger
			if x > length * 0.5 - bag_w * 0.22:
				continue
			var y := 0.14 + r * 0.265
			ModelFactory.add_box(body, Vector3(x, y, 0.015 * sin(i * 3.1 + r)), Vector3(bag_w * 0.97, 0.25, 0.65 - 0.33 * minf(r, 1)), colors[(i + r * 2) % colors.size()], Vector3(0, 0.045 * sin(i * 1.7 + r), 0.025 * cos(i * 2.1)), 0.96, 0.0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, rows * 0.26 + 0.08, 0.5)
	cs.shape = shape
	cs.position.y = rows * 0.13
	body.add_child(cs)
	return body


func _barrier(parent: Node3D, pos: Vector3, rot_y: float, length: float = 2.4) -> void:
	_solid_box(parent, pos + Vector3(0, 0.25, 0), Vector3(0.86, 0.5, length), Color("#9b9c92"), rot_y, 0.93, 0.0)
	_solid_box(parent, pos + Vector3(0, 0.76, 0), Vector3(0.38, 0.56, length * 0.96), Color("#b1b1a6"), rot_y, 0.93, 0.0)
	ModelFactory.add_box(parent, pos + Vector3(0, 1.055, 0), Vector3(0.42, 0.045, length * 0.98), Color("#d2c9b4"), Vector3(0, rot_y, 0), 0.9, 0.0)


func _container(parent: Node3D, pos: Vector3, rot_y: float, color: Color, length: float = 6.2, label: String = "IRONLINE LOGISTICS") -> StaticBody3D:
	var body := _solid_box(parent, pos + Vector3(0, 1.32, 0), Vector3(2.45, 2.6, length), color, rot_y, 0.64, 0.38)
	var light := color.lightened(0.11)
	var dark := color.darkened(0.28)
	for side in [-1.0, 1.0]:
		ModelFactory.add_box(body, Vector3(side * 1.235, 0, 0), Vector3(0.055, 2.32, length - 0.2), light, Vector3.ZERO, 0.62, 0.38)
		var ribs := int(length / 0.36)
		for i in range(ribs):
			var z := -length * 0.5 + 0.3 + i * (length - 0.6) / float(ribs - 1)
			ModelFactory.add_box(body, Vector3(side * 1.272, 0, z), Vector3(0.05, 2.2, 0.11), light if i % 2 == 0 else color.darkened(0.05), Vector3.ZERO, 0.67, 0.35)
		# top and bottom frame rails
		ModelFactory.add_box(body, Vector3(side * 1.278, 1.19, 0), Vector3(0.09, 0.16, length + 0.04), dark, Vector3.ZERO, 0.58, 0.45)
		ModelFactory.add_box(body, Vector3(side * 1.278, -1.19, 0), Vector3(0.09, 0.16, length + 0.04), dark, Vector3.ZERO, 0.58, 0.45)
	# Corner castings
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-0.5, 0.5]:
				ModelFactory.add_box(body, Vector3(sx * 1.24, sy * 1.24, sz * length), Vector3(0.19, 0.19, 0.19), dark, Vector3.ZERO, 0.58, 0.55)
	# Roof ridges and end doors
	for i in range(5):
		ModelFactory.add_box(body, Vector3(-0.95 + i * 0.475, 1.315, 0), Vector3(0.22, 0.035, length - 0.15), light if i % 2 == 0 else color, Vector3.ZERO, 0.63, 0.38)
	ModelFactory.add_box(body, Vector3(0, 0, -length * 0.5 - 0.025), Vector3(2.25, 2.25, 0.06), dark, Vector3.ZERO, 0.66, 0.38)
	ModelFactory.add_box(body, Vector3(0, 0, length * 0.5 + 0.035), Vector3(0.045, 2.2, 0.04), dark, Vector3.ZERO, 0.6, 0.5)
	for x in [-0.65, -0.22, 0.22, 0.65]:
		ModelFactory.add_cyl(body, Vector3(x, 0.02, length * 0.5 + 0.075), 0.022, 2.18, Color("#171d1e"), Vector3.ZERO, 0.48, 0.7, 0.022, 8)
		for y in [-0.42, 0.42]:
			ModelFactory.add_box(body, Vector3(x, y, length * 0.5 + 0.1), Vector3(0.12, 0.045, 0.035), Color("#222829"), Vector3.ZERO, 0.5, 0.6)
	var lbl := Label3D.new()
	lbl.text = label
	lbl.font = UiKit.font("bold")
	lbl.font_size = 54
	lbl.pixel_size = 0.008
	lbl.modulate = Color(color.r + 0.1, color.g + 0.1, color.b + 0.1, 0.75)
	lbl.outline_size = 0
	lbl.position = Vector3(-1.31, 0.25, 0.0)
	lbl.rotation = Vector3(0, -PI * 0.5, 0)
	body.add_child(lbl)
	# Raised stencil stripe for squad-colour reading at distance.
	ModelFactory.add_box(body, Vector3(-1.295, -0.75, -length * 0.25), Vector3(0.025, 0.22, 1.65), light.lightened(0.16), Vector3.ZERO, 0.6, 0.35)
	return body


func _facing_center(p: Vector3) -> float:
	return atan2(-p.x, -p.z)


func _hangar(parent: Node3D, pos: Vector3, size: Vector3, rot_y: float, wall: Color, roof: Color, title: String = "") -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var w := size.x
	var h := size.y
	var d := size.z
	ModelFactory.add_box(root, Vector3(0, 0.09, 0), Vector3(w + 0.6, 0.18, d + 0.6), Color("#555b58"), Vector3.ZERO, 0.93, 0.0)
	# Structural pillars
	for sx in [-1.0, 1.0]:
		for sz in [-0.5, 0.0, 0.5]:
			_solid_box(root, Vector3(sx * (w * 0.5 - 0.24), h * 0.5, sz * (d - 0.5)), Vector3(0.48, h, 0.48), wall.darkened(0.12), 0.0, 0.78, 0.2)
		# side lower walls
		_solid_box(root, Vector3(sx * w * 0.5, h * 0.26, 0), Vector3(0.2, h * 0.52, d), wall, 0.0, 0.82, 0.05)
		ModelFactory.add_box(root, Vector3(sx * w * 0.5, h * 0.56, 0), Vector3(0.24, 0.18, d + 0.1), wall.darkened(0.28), Vector3.ZERO, 0.72, 0.2)
		# upper corrugated siding
		for i in range(int(d / 0.65)):
			ModelFactory.add_box(root, Vector3(sx * (w * 0.5 + 0.09), h * 0.79, -d * 0.5 + 0.35 + i * 0.65), Vector3(0.08, h * 0.42, 0.17), wall.lightened(0.05), Vector3.ZERO, 0.82, 0.12)
	# back wall
	_solid_box(root, Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, 0.24), wall.darkened(0.04), 0.0, 0.82, 0.05)
	for i in range(int(w / 0.65)):
		ModelFactory.add_box(root, Vector3(-w * 0.5 + 0.33 + i * 0.65, h * 0.5, -d * 0.5 - 0.14), Vector3(0.19, h - 0.12, 0.05), wall.lightened(0.04), Vector3.ZERO, 0.82, 0.16)
	# pitched roof slab and exposed trusses
	_solid_box(root, Vector3(0, h + 0.22, 0), Vector3(w + 1.2, 0.32, d + 1.0), roof, 0.0, 0.58, 0.45)
	ModelFactory.add_box(root, Vector3(0, h + 0.42, 0), Vector3(w + 1.3, 0.12, 0.32), roof.darkened(0.22), Vector3.ZERO, 0.55, 0.5)
	# front lintel, leaving a generous open bay
	_solid_box(root, Vector3(0, h - 0.38, d * 0.5 - 0.1), Vector3(w, 0.76, 0.36), wall.darkened(0.1), 0.0, 0.78, 0.22)
	ModelFactory.add_box(root, Vector3(0, h - 0.76, d * 0.5 - 0.31), Vector3(w * 0.88, 0.16, 0.12), Color("#d6a33e"), Vector3.ZERO, 0.72, 0.1)
	for i in range(4):
		var tz := -d * 0.5 + 0.8 + i * (d - 1.6) / 3.0
		ModelFactory.add_box(root, Vector3(0, h - 0.12, tz), Vector3(w - 0.6, 0.16, 0.16), wall.darkened(0.35), Vector3.ZERO, 0.65, 0.45)
		ModelFactory.add_box(root, Vector3(-w * 0.27, h - 0.38, tz), Vector3(0.12, 0.5, 0.12), wall.darkened(0.3), Vector3.ZERO, 0.65, 0.4)
		ModelFactory.add_box(root, Vector3(w * 0.27, h - 0.38, tz), Vector3(0.12, 0.5, 0.12), wall.darkened(0.3), Vector3.ZERO, 0.65, 0.4)
	# lamps under the roof
	for x in [-w * 0.24, w * 0.24]:
		ModelFactory.add_box(root, Vector3(x, h - 0.34, 0.0), Vector3(0.9, 0.07, 0.22), Color("#fff0cc"), Vector3.ZERO, 0.3, 0.0, ModelFactory.material(Color("#fff0cc"), 0.4, 0.0, Color("#ffd89a"), 2.4))
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(x, h - 0.7, 0.0)
		lamp.light_color = Color("#ffd6a0")
		lamp.light_energy = 1.1
		lamp.omni_range = 13.0
		lamp.omni_attenuation = 1.3
		root.add_child(lamp)
	if title != "":
		var lbl := Label3D.new()
		lbl.text = title
		lbl.font = UiKit.font("bold")
		lbl.font_size = 88
		lbl.pixel_size = 0.011
		lbl.modulate = Color("#e8dfc2")
		lbl.outline_size = 0
		lbl.position = Vector3(0, h - 0.38, d * 0.5 + 0.095)
		root.add_child(lbl)
	return root


func _watchtower(parent: Node3D, pos: Vector3, rot_y: float, color: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var wood := color
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_solid_box(root, Vector3(sx * 0.95, 2.65, sz * 0.95), Vector3(0.2, 5.3, 0.2), wood.darkened(0.08 * sx * sz), 0.0, 0.86, 0.02)
	# cross braces
	ModelFactory.add_box(root, Vector3(-0.95, 2.45, -0.95), Vector3(0.09, 5.3, 0.12), wood.darkened(0.18), Vector3(deg_to_rad(42), 0, 0), 0.86, 0.02)
	ModelFactory.add_box(root, Vector3(0.95, 2.45, -0.95), Vector3(0.09, 5.3, 0.12), wood.darkened(0.18), Vector3(deg_to_rad(-42), 0, 0), 0.86, 0.02)
	ModelFactory.add_box(root, Vector3(0, 2.45, -0.95), Vector3(3.0, 0.1, 0.11), wood.darkened(0.15), Vector3.ZERO, 0.86, 0.02)
	_solid_box(root, Vector3(0, 5.32, 0), Vector3(2.8, 0.22, 2.8), wood.darkened(0.05), 0.0, 0.86, 0.02)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_solid_box(root, Vector3(sx * 1.15, 7.5, sz * 1.15), Vector3(0.14, 4.2, 0.14), wood.darkened(0.1), 0.0, 0.86, 0.02)
	_solid_box(root, Vector3(0, 9.65, 0), Vector3(3.3, 0.2, 3.3), Color("#38433b"), 0.0, 0.62, 0.35)
	ModelFactory.add_box(root, Vector3(0, 9.85, 0), Vector3(3.5, 0.12, 0.36), Color("#323a34"), Vector3.ZERO, 0.62, 0.35)
	for side in [-1.0, 1.0]:
		ModelFactory.add_box(root, Vector3(side * 1.22, 6.45, 0), Vector3(0.11, 0.12, 2.35), wood.darkened(0.1), Vector3.ZERO, 0.86, 0.02)
		ModelFactory.add_box(root, Vector3(0, 6.45, side * 1.22), Vector3(2.35, 0.12, 0.11), wood.darkened(0.1), Vector3.ZERO, 0.86, 0.02)
	# plank floor
	for i in range(7):
		ModelFactory.add_box(root, Vector3(0, 5.46, -1.2 + i * 0.4), Vector3(2.68, 0.07, 0.34), wood.lightened(0.05 + 0.015 * (i % 3)), Vector3.ZERO, 0.9, 0.02)
	# ladder on the -Z side
	for sx in [-0.3, 0.3]:
		ModelFactory.add_box(root, Vector3(sx, 2.75, -1.22), Vector3(0.075, 5.0, 0.075), Color("#3d3f3b"), Vector3(deg_to_rad(-5), 0, 0), 0.75, 0.35)
	for i in range(13):
		ModelFactory.add_box(root, Vector3(0, 0.5 + i * 0.37, -1.12 - i * 0.03), Vector3(0.68, 0.055, 0.075), Color("#55564e"), Vector3.ZERO, 0.75, 0.35)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 9.1, 0)
	lamp.light_color = Color("#ffd19a")
	lamp.light_energy = 1.4
	lamp.omni_range = 14.0
	root.add_child(lamp)
	ModelFactory.add_box(root, Vector3(0, 9.2, 0), Vector3(0.55, 0.12, 0.3), Color("#ffe3b0"), Vector3.ZERO, 0.3, 0.0, ModelFactory.material(Color("#ffe3b0"), 0.4, 0.0, Color("#ffd39a"), 2.6))


func _light_pole(parent: Node3D, pos: Vector3, rot_y: float = 0.0, energy: float = 1.3) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	ModelFactory.add_cyl(root, Vector3(0, 4.0, 0), 0.1, 8.0, Color("#3d494b"), Vector3.ZERO, 0.6, 0.45, 0.075, 8)
	ModelFactory.add_box(root, Vector3(0, 0.22, 0), Vector3(0.55, 0.44, 0.55), Color("#626966"), Vector3.ZERO, 0.9, 0.0)
	ModelFactory.add_box(root, Vector3(0.55, 7.95, 0), Vector3(1.2, 0.1, 0.11), Color("#3d494b"), Vector3.ZERO, 0.6, 0.45)
	ModelFactory.add_box(root, Vector3(1.02, 7.86, 0), Vector3(0.55, 0.13, 0.32), Color("#ffe8bd"), Vector3.ZERO, 0.4, 0.0, ModelFactory.material(Color("#ffe8bd"), 0.4, 0.0, Color("#ffd58c"), 2.8))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(1.02, 7.55, 0)
	lamp.light_color = Color("#ffcf8f")
	lamp.light_energy = energy
	lamp.omni_range = 17.0
	lamp.omni_attenuation = 1.2
	root.add_child(lamp)


func _fuel_tank(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, label: String = "") -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	_solid_cyl(root, Vector3(0, height * 0.5 + 0.25, 0), radius, height, color, 0.0, 0.55, 0.42)
	for y in [0.35, height * 0.34, height * 0.68, height + 0.25]:
		ModelFactory.add_cyl(root, Vector3(0, y, 0), radius + 0.04, 0.12, color.darkened(0.25), Vector3.ZERO, 0.55, 0.5, radius + 0.04, 20)
	# low domed roof
	ModelFactory.add_sphere(root, Vector3(0, height + 0.27, 0), radius, color.lightened(0.05), Vector3(1.0, 0.23, 1.0), 0.56, 0.4, 18).scale.y = 0.23
	ModelFactory.add_cyl(root, Vector3(radius * 0.48, height + 0.8, 0), 0.13, 0.85, Color("#5c625f"), Vector3.ZERO, 0.55, 0.5, 0.13, 10)
	ModelFactory.add_cyl(root, Vector3(radius * 0.48, height + 1.24, 0), 0.23, 0.16, Color("#767b73"), Vector3.ZERO, 0.55, 0.45, 0.23, 10)
	# ladder
	for sx in [-0.23, 0.23]:
		ModelFactory.add_box(root, Vector3(-radius - 0.1, height * 0.52 + 0.25, sx), Vector3(0.07, height * 0.98, 0.07), Color("#2f3738"), Vector3.ZERO, 0.55, 0.55)
	for i in range(int(height / 0.38)):
		ModelFactory.add_box(root, Vector3(-radius - 0.12, 0.5 + i * 0.38, 0), Vector3(0.055, 0.045, 0.55), Color("#40494a"), Vector3.ZERO, 0.55, 0.55)
	# hazard band
	ModelFactory.add_cyl(root, Vector3(0, height * 0.5 + 0.25, 0), radius + 0.055, 0.25, Color("#d4a43d"), Vector3.ZERO, 0.6, 0.2, radius + 0.055, 20)
	if label != "":
		var lbl := Label3D.new()
		lbl.text = label
		lbl.font = UiKit.font("bold")
		lbl.font_size = 64
		lbl.pixel_size = 0.012
		lbl.modulate = Color("#efe7d1")
		lbl.outline_size = 0
		lbl.position = Vector3(0, height * 0.63, radius + 0.07)
		root.add_child(lbl)


func _barrel_cluster(parent: Node3D, pos: Vector3, count: int, seed_offset: int = 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 717 + seed_offset
	var cols := [Color("#883c2d"), Color("#35505a"), Color("#7d6b3f"), Color("#4d5f45"), Color("#a55a2e")]
	for i in range(count):
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(0.0, 1.3)
		var bp := pos + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var col: Color = cols[rng.randi() % cols.size()]
		ModelFactory.add_cyl(parent, bp + Vector3(0, 0.46, 0), 0.31, 0.92, col, Vector3.ZERO, 0.65, 0.3, 0.31, 12)
		ModelFactory.add_cyl(parent, bp + Vector3(0, 0.7, 0), 0.325, 0.07, col.darkened(0.25), Vector3.ZERO, 0.6, 0.35, 0.325, 12)
		ModelFactory.add_cyl(parent, bp + Vector3(0, 0.18, 0), 0.325, 0.07, col.darkened(0.25), Vector3.ZERO, 0.6, 0.35, 0.325, 12)
		ModelFactory.add_cyl(parent, bp + Vector3(0, 0.94, 0), 0.235, 0.035, col.lightened(0.1), Vector3.ZERO, 0.55, 0.35, 0.235, 12)


func _crate_stack(parent: Node3D, pos: Vector3, rot_y: float, team: int = -1, layout: int = 0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var s := 1.15
	var spots := [Vector3(0, 0, 0), Vector3(1.22, 0, 0.06), Vector3(0.58, 1.0, 0.02), Vector3(0.02, 0, 1.22), Vector3(1.22, 0, 1.26)] if layout == 0 else [Vector3(0, 0, 0), Vector3(0, 0, 1.24), Vector3(0.02, 1.0, 0.58)]
	for i in range(spots.size()):
		var sp: Vector3 = spots[i]
		var crate := ModelFactory.build_crate_model(team if i % 2 == 0 else -1, s)
		crate.position = sp
		crate.rotation.y = 0.08 * sin(i * 2.7)
		root.add_child(crate)
		# Collision boxes for each crate
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(s, s * 0.86, s * 0.82)
		cs.shape = shape
		cs.position = sp + Vector3(0, s * 0.43, 0)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.add_child(cs)
		root.add_child(sb)


func _comms_tower(parent: Node3D, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	ModelFactory.add_box(root, Vector3(0, 0.35, 0), Vector3(8.0, 0.7, 8.0), Color("#6c706d"), Vector3.ZERO, 0.92, 0.0)
	# Main mast
	_solid_box(root, Vector3(0, 12.0, 0), Vector3(0.55, 24.0, 0.55), Color("#7b5144"), 0.0, 0.72, 0.35)
	for level in range(7):
		var y := 2.2 + level * 3.2
		var w := 3.6 - level * 0.42
		for corner in [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(-w, 0, w), Vector3(w, 0, w)]:
			ModelFactory.add_box(root, Vector3(corner.x, y, corner.z), Vector3(0.13, 3.6, 0.13), Color("#7a5042"), Vector3.ZERO, 0.72, 0.35)
		for side in [-1.0, 1.0]:
			ModelFactory.add_box(root, Vector3(0, y + 1.5, side * w), Vector3(w * 2.0, 0.12, 0.12), Color("#7a5042"), Vector3.ZERO, 0.72, 0.35)
			ModelFactory.add_box(root, Vector3(side * w, y + 1.5, 0), Vector3(0.12, 0.12, w * 2.0), Color("#7a5042"), Vector3.ZERO, 0.72, 0.35)
			# diagonal braces in the vertical planes
			var diag_len := sqrt((w * 2.0) * (w * 2.0) + 3.2 * 3.2)
			var ang := atan2(w * 2.0, 3.2)
			ModelFactory.add_box(root, Vector3(0, y + 1.1, side * w), Vector3(0.085, diag_len, 0.085), Color("#6c473b"), Vector3(0, 0, ang if side > 0 else -ang), 0.72, 0.35)
	for i in range(4):
		ModelFactory.add_cyl(root, Vector3(0, 25.6 + i * 0.65, 0), 0.045, 2.4, Color("#a6acaa"), Vector3.ZERO, 0.45, 0.7, 0.02, 8)
	for ang in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var panel := ModelFactory.add_box(root, Vector3(sin(ang) * 0.95, 23.4, cos(ang) * 0.95), Vector3(0.42, 2.0, 0.2), Color("#d6d5cb"), Vector3(0, ang, 0), 0.55, 0.15)
		panel.rotation.y = ang
	# Dish
	var dish := ModelFactory.add_sphere(root, Vector3(1.9, 15.8, 0.2), 1.45, Color("#d8d6c9"), Vector3.ZERO, 0.64, 0.12, 18)
	dish.scale = Vector3(0.3, 1.0, 1.0)
	dish.rotation = Vector3(0.2, 0.0, deg_to_rad(-22))
	ModelFactory.add_cyl(root, Vector3(0.85, 15.7, 0.2), 0.07, 2.0, Color("#7b5144"), Vector3(0, 0, deg_to_rad(90)), 0.6, 0.35, 0.07, 8)
	# Warning beacon
	var beacon_mat := ModelFactory.material(Color("#ff4e36"), 0.5, 0.0, Color("#ff4e36"), 3.0)
	ModelFactory.add_sphere(root, Vector3(0, 28.2, 0), 0.19, Color("#ff4e36"), Vector3.ONE, 0.4, 0.0, 10, beacon_mat)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 28.1, 0)
	light.light_color = Color("#ff563e")
	light.light_energy = 1.4
	light.omni_range = 9.0
	root.add_child(light)


# ---------------------------------------------------------------------------
# Team forward operating bases
# ---------------------------------------------------------------------------

func _build_base(team: int) -> void:
	var center: Vector3 = GameData.TEAM_BASE_POS[team]
	center.y = height_at(center.x, center.z)
	var toward := -1.0 if team == GameData.TEAM_VANGUARD else 1.0
	var color: Color = GameData.TEAM_COLORS[team]
	var root := Node3D.new()
	root.name = "Base_%s" % GameData.TEAM_NAMES[team]
	root.position = center
	add_child(root)
	# Paved compound slab
	ModelFactory.add_box(root, Vector3(0, 0.06, 0), Vector3(39.0, 0.18, 31.0), Color("#666d6b"), Vector3.ZERO, 0.93, 0.0)
	ModelFactory.add_box(root, Vector3(0, 0.155, toward * 13.6), Vector3(8.4, 0.02, 0.52), Color("#d1a13c"), Vector3.ZERO, 0.8, 0.05)
	for i in range(8):
		ModelFactory.add_box(root, Vector3(-3.6 + i * 1.03, 0.17, toward * 13.6), Vector3(0.44, 0.02, 0.55), Color("#222a2a"), Vector3(0.0, deg_to_rad(25.0), 0), 0.8, 0.05)
	# HESCO-style perimeter with a wide central gate
	var wall_col := Color("#938769")
	for side in [-1.0, 1.0]:
		_solid_box(root, Vector3(side * 18.6, 1.2, 0.0), Vector3(1.3, 2.4, 29.5), wall_col, 0.0, 0.95, 0.0)
		for z in range(-13, 14, 3):
			ModelFactory.add_box(root, Vector3(side * 18.6, 2.45, z), Vector3(1.36, 0.12, 0.1), wall_col.darkened(0.2), Vector3.ZERO, 0.95, 0.0)
			ModelFactory.add_box(root, Vector3(side * 19.3, 1.2, z + 1.1), Vector3(0.08, 2.3, 0.08), Color("#7d7259"), Vector3.ZERO, 0.9, 0.1)
		# Front wall wings
		_solid_box(root, Vector3(side * 11.2, 1.2, toward * 14.7), Vector3(13.6, 2.4, 1.3), wall_col, 0.0, 0.95, 0.0)
		_solid_box(root, Vector3(side * 4.9, 1.35, toward * 14.7), Vector3(0.65, 2.7, 1.5), color.darkened(0.25), 0.0, 0.7, 0.25)
	_solid_box(root, Vector3(0, 1.2, -toward * 14.7), Vector3(38.5, 2.4, 1.3), wall_col, 0.0, 0.95, 0.0)
	# Gate overhead sign
	ModelFactory.add_box(root, Vector3(0, 3.6, toward * 14.7), Vector3(10.6, 0.34, 0.25), color.darkened(0.2), Vector3.ZERO, 0.65, 0.35)
	for side in [-1.0, 1.0]:
		ModelFactory.add_cyl(root, Vector3(side * 5.0, 3.25, toward * 14.7), 0.12, 4.6, Color("#394446"), Vector3.ZERO, 0.55, 0.5, 0.1, 10)
	var gate_label := Label3D.new()
	gate_label.text = "FOB %s  //  %s" % [GameData.TEAM_NAMES[team], "KESTREL VALLEY"]
	gate_label.font = UiKit.font("bold")
	gate_label.font_size = 68
	gate_label.pixel_size = 0.011
	gate_label.modulate = color.lightened(0.2)
	gate_label.outline_size = 8
	gate_label.outline_modulate = Color("#091114")
	gate_label.position = Vector3(0, 4.2, toward * 14.8)
	gate_label.rotation.y = 0.0 if team == GameData.TEAM_VANGUARD else PI
	root.add_child(gate_label)

	# Command post
	var hq_pos := Vector3(-12.6, 0.0, -toward * 3.2)
	var hq := _hangar(root, hq_pos, Vector3(9.0, 3.8, 6.6), _facing_center(hq_pos) + (PI if absf(hq_pos.z) > 5.0 else 0.0), Color("#5f6152") if team == GameData.TEAM_VANGUARD else Color("#655847"), Color("#3e463f"), "TOC")
	# Force the HQ opening toward the compound centre regardless of global orientation.
	hq.rotation.y = atan2(-hq_pos.x, -hq_pos.z)
	# Armory container and supply stack
	_container(root, Vector3(13.4, 0.0, -toward * 5.8), PI * 0.5 * toward, Color("#2e5662") if team == GameData.TEAM_VANGUARD else Color("#70452e"), 6.2, "ARMORY // %s" % GameData.TEAM_TAGS[team])
	_crate_stack(root, Vector3(12.8, 0.15, toward * 8.0), 0.14 * toward, team, 0)
	_crate_stack(root, Vector3(-15.2, 0.15, toward * 8.6), -0.2 * toward, team, 1)
	# Motor pool light vehicle parked behind a low barrier
	var vehicle_pos := Vector3(12.6, height_at(center.x + 12.6, center.z - toward * 10.0) - center.y + 0.15, -toward * 10.0)
	var vehicle := ModelFactory.build_vehicle_model(team, "lav")
	vehicle.position = vehicle_pos
	vehicle.rotation.y = deg_to_rad(118.0) if team == GameData.TEAM_VANGUARD else deg_to_rad(-62.0)
	root.add_child(vehicle)
	_solid_box(root, vehicle_pos + Vector3(0, 1.1, 0), Vector3(2.3, 1.9, 4.3), Color(0, 0, 0, 0), vehicle.rotation.y, 0.8, 0.0, ModelFactory.material(Color(0, 0, 0, 0), 0.8, 0.2, Color(0, 0, 0), 0.0, false, true))
	# Defensive positions and lights
	_sandbag_wall(root, Vector3(-8.4, 0.15, toward * 10.2), deg_to_rad(12.0 * toward), 4.6, 3)
	_sandbag_wall(root, Vector3(8.3, 0.15, toward * 10.4), deg_to_rad(-12.0 * toward), 4.6, 3)
	_light_pole(root, Vector3(-16.6, 0.15, toward * 11.2), deg_to_rad(-90.0) * toward, 1.6)
	_light_pole(root, Vector3(16.5, 0.15, toward * 11.0), deg_to_rad(-90.0) * toward, 1.6)
	_barrel_cluster(root, Vector3(14.8, 0.15, toward * 2.0), 5, team * 7)
	# Spawn slots: clear lane through the centre of the gate.
	for i in range(5):
		var sx := -6.4 + i * 3.2
		spawn_points[team].append(center + Vector3(sx, 0.18, -toward * 4.0))
	# Base flag (static cloth; colour tied to the team).
	var flagroot := Node3D.new()
	flagroot.position = Vector3(-4.5, 0.15, -toward * 10.8)
	root.add_child(flagroot)
	ModelFactory.add_cyl(flagroot, Vector3(0, 5.5, 0), 0.09, 11.0, Color("#b7b8af"), Vector3.ZERO, 0.5, 0.65, 0.055, 10)
	ModelFactory.add_cyl(flagroot, Vector3(0, 0.3, 0), 0.36, 0.6, Color("#555c59"), Vector3.ZERO, 0.9, 0.05, 0.24, 10)
	var cloth := ModelFactory.add_quad(flagroot, Vector3(1.75, 9.3, 0), Vector2(3.5, 2.05), color, Vector3.ZERO, false, false)
	var fm := ShaderMaterial.new()
	fm.shader = _flag_shader
	fm.set_shader_parameter("flag_color", Color(color.r, color.g, color.b, 1.0))
	fm.set_shader_parameter("wave_strength", 1.0)
	cloth.material_override = fm


# ---------------------------------------------------------------------------
# Capture-point compounds
# ---------------------------------------------------------------------------

func _make_point_root(index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Objective_%s" % GameData.POINTS[index]["letter"]
	root.position = point_position(index)
	add_child(root)
	point_roots.append(root)
	return root


func _crane(parent: Node3D, pos: Vector3, rot_y: float, yellow: Color = Color("#c69638")) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_solid_box(root, Vector3(sx * 3.4, 7.0, sz * 1.45), Vector3(0.52, 14.0, 0.52), yellow.darkened(0.06 * sx), 0.0, 0.68, 0.32)
		ModelFactory.add_box(root, Vector3(sx * 3.4, 7.0, 0.0), Vector3(0.26, 0.3, 3.4), yellow.darkened(0.14), Vector3.ZERO, 0.68, 0.32)
		ModelFactory.add_box(root, Vector3(sx * 3.4, 4.9, -1.35), Vector3(0.18, 9.2, 0.18), yellow.darkened(0.16), Vector3(deg_to_rad(35), 0, 0), 0.68, 0.32)
		ModelFactory.add_box(root, Vector3(sx * 3.4, 4.9, 1.35), Vector3(0.18, 9.2, 0.18), yellow.darkened(0.16), Vector3(deg_to_rad(-35), 0, 0), 0.68, 0.32)
	_solid_box(root, Vector3(0, 14.3, 0), Vector3(8.3, 0.72, 3.6), yellow, 0.0, 0.65, 0.34)
	ModelFactory.add_box(root, Vector3(0, 14.75, 0), Vector3(8.5, 0.12, 0.8), Color("#30393a"), Vector3.ZERO, 0.55, 0.55)
	ModelFactory.add_box(root, Vector3(1.4, 13.75, 0), Vector3(1.3, 0.45, 1.3), Color("#343f41"), Vector3.ZERO, 0.55, 0.55)
	ModelFactory.add_cyl(root, Vector3(1.4, 10.2, 0), 0.045, 6.8, Color("#202829"), Vector3.ZERO, 0.5, 0.55, 0.045, 8)
	ModelFactory.add_box(root, Vector3(1.4, 6.7, 0), Vector3(0.65, 0.35, 0.35), Color("#2c3435"), Vector3.ZERO, 0.55, 0.55)
	ModelFactory.add_box(root, Vector3(-2.6, 14.85, 0), Vector3(1.5, 0.55, 1.1), Color("#3d4442"), Vector3.ZERO, 0.7, 0.35)
	var cab := ModelFactory.add_box(root, Vector3(3.1, 12.6, 0.15), Vector3(1.35, 1.7, 1.7), Color("#6b7a7e"), Vector3.ZERO, 0.5, 0.25)
	ModelFactory.add_box(cab, Vector3(0, 0.25, 0.86), Vector3(1.05, 0.7, 0.03), Color("#223b47"), Vector3.ZERO, 0.15, 0.55)
	ModelFactory.add_box(root, Vector3(0, 14.65, 1.86), Vector3(8.2, 0.12, 0.1), Color("#1e2526"), Vector3.ZERO, 0.55, 0.5)
	for i in range(6):
		ModelFactory.add_box(root, Vector3(-3.4 + i * 1.36, 14.65, 1.82), Vector3(0.52, 0.15, 0.1), Color("#dcb14f") if i % 2 == 0 else Color("#232a2b"), Vector3.ZERO, 0.65, 0.2)
	var lamp_mat := ModelFactory.material(Color("#ff5a39"), 0.45, 0.0, Color("#ff5a39"), 2.2)
	ModelFactory.add_sphere(root, Vector3(-2.6, 15.25, 0), 0.14, Color("#ff5a39"), Vector3.ONE, 0.4, 0.0, 8, lamp_mat)


func _build_harbor() -> void:
	var root := _make_point_root(0)
	var wall := Color("#465b5f")
	_hangar(root, Vector3(-13.2, 0, 8.5), Vector3(12.6, 6.4, 19.0), _facing_center(Vector3(-13.2, 0, 8.5)), wall, Color("#303b3e"), "HARBOR 04")
	_container(root, Vector3(13.5, 0, 12.2), 0.26, Color("#225b68"), 6.2, "KESTREL PORT AUTHORITY")
	_container(root, Vector3(13.25, 2.64, 12.45), 0.17, Color("#8e442e"), 6.2, "VGD // MARINE DIVISION")
	_container(root, Vector3(15.5, 0, 4.0), 0.3, Color("#9a813b"), 6.2, "IRONLINE FREIGHT")
	_crane(root, Vector3(-15.5, 0, -9.5), deg_to_rad(24.0))
	_crane(root, Vector3(12.0, 0, -18.5), deg_to_rad(-18.0), Color("#b78532"))
	_sandbag_wall(root, Vector3(0.0, 0, 17.6), 0.08, 5.8, 3)
	_sandbag_wall(root, Vector3(-2.0, 0, -17.8), -0.1, 5.2, 3)
	_sandbag_wall(root, Vector3(17.6, 0, -4.5), 1.48, 5.0, 3)
	_sandbag_wall(root, Vector3(-17.8, 0, 0.2), 1.55, 5.4, 3)
	_crate_stack(root, Vector3(5.6, 0, -13.8), 0.3, 0, 0)
	_crate_stack(root, Vector3(-3.8, 0, 10.2), -0.1, 0, 1)
	_watchtower(root, Vector3(-6.2, 0, -14.6), 0.18, Color("#6a6552"))
	_barrel_cluster(root, Vector3(9.2, 0, 17.8), 7, 31)
	_light_pole(root, Vector3(4.8, 0, 16.6), deg_to_rad(195.0), 1.2)
	_add_capture_marker(0, root)


func _build_foundry() -> void:
	var root := _make_point_root(1)
	var wall := Color("#554f45")
	_hangar(root, Vector3(-13.0, 0, -10.0), Vector3(14.4, 7.0, 14.0), _facing_center(Vector3(-13.0, 0, -10.0)), wall, Color("#383a39"), "FOUNDRY 02")
	_hangar(root, Vector3(13.2, 0, -11.4), Vector3(9.6, 5.5, 11.0), _facing_center(Vector3(13.2, 0, -11.4)), Color("#5f5649"), Color("#3a3c3a"), "CASTING BAY")
	_fuel_tank(root, Vector3(14.0, 0, 5.0), 2.7, 8.8, Color("#7d827a"), "SMELT-1")
	_fuel_tank(root, Vector3(11.6, 0, 11.8), 2.2, 7.2, Color("#88765b"), "SMELT-2")
	# Elevated process pipe from the casting bay to the stacks
	ModelFactory.add_cyl(root, Vector3(13.6, 5.15, 1.0), 0.3, 11.0, Color("#8d6044"), Vector3(deg_to_rad(90), 0, 0), 0.6, 0.35, 0.3, 12)
	for z in [-2.5, 1.0, 4.0]:
		ModelFactory.add_box(root, Vector3(13.6, 2.5, z), Vector3(0.26, 5.0, 0.26), Color("#4d5150"), Vector3.ZERO, 0.65, 0.35)
		ModelFactory.add_box(root, Vector3(13.6, 5.0, z), Vector3(1.4, 0.18, 0.28), Color("#4d5150"), Vector3.ZERO, 0.65, 0.35)
	# Smelter control booth
	_solid_box(root, Vector3(6.2, 1.7, 12.8), Vector3(4.0, 3.4, 4.0), Color("#58615f"), 0.18, 0.72, 0.15)
	_solid_box(root, Vector3(6.2, 3.55, 12.8), Vector3(4.6, 0.25, 4.6), Color("#333c3d"), 0.18, 0.65, 0.25)
	ModelFactory.add_box(root, Vector3(6.0, 2.2, 10.68), Vector3(2.3, 0.85, 0.06), Color("#203541"), Vector3(0, 0.18, 0), 0.15, 0.5, ModelFactory.material(Color("#203541"), 0.15, 0.5, Color("#67b7c9"), 0.35))
	_sandbag_wall(root, Vector3(0.2, 0, 17.2), 0.04, 5.8, 3)
	_sandbag_wall(root, Vector3(-16.9, 0, -0.6), 1.52, 5.2, 3)
	_sandbag_wall(root, Vector3(16.8, 0, -1.8), 1.55, 4.6, 3)
	_sandbag_wall(root, Vector3(-10.4, 0, 13.0), 0.68, 4.6, 3)
	_barrier(root, Vector3(3.4, 0, -14.4), 0.06, 3.0)
	_barrier(root, Vector3(-3.4, 0, -14.4), -0.05, 3.0)
	_crate_stack(root, Vector3(5.4, 0, 8.6), -0.2, 1, 0)
	_crate_stack(root, Vector3(-3.8, 0, -11.2), 0.24, 1, 1)
	_barrel_cluster(root, Vector3(10.0, 0, 15.6), 8, 12)
	_light_pole(root, Vector3(-3.8, 0, 13.5), deg_to_rad(170.0), 1.25)
	_add_capture_marker(1, root)


func _build_crossroads() -> void:
	var root := _make_point_root(2)
	# Forward checkpoint containing the road junction.
	_solid_box(root, Vector3(11.0, 1.65, 7.6), Vector3(4.2, 3.3, 4.2), Color("#6e6a5e"), -0.12, 0.88, 0.04)
	_solid_box(root, Vector3(11.0, 3.4, 7.6), Vector3(5.0, 0.24, 5.0), Color("#3d433e"), -0.12, 0.72, 0.2)
	ModelFactory.add_box(root, Vector3(10.55, 2.12, 5.36), Vector3(2.2, 0.82, 0.06), Color("#233540"), Vector3(0, -0.12, 0), 0.15, 0.6, ModelFactory.material(Color("#233540"), 0.15, 0.6, Color("#77c3cf"), 0.3))
	ModelFactory.add_box(root, Vector3(11.0, 3.64, 7.6), Vector3(1.8, 0.3, 0.22), Color("#c8a044"), Vector3(0, -0.12, 0), 0.65, 0.15)
	_sandbag_wall(root, Vector3(-12.4, 0, 10.2), -0.52, 6.0, 3)
	_sandbag_wall(root, Vector3(13.6, 0, -8.2), -0.58, 6.0, 3)
	_sandbag_wall(root, Vector3(-14.0, 0, -8.0), 0.55, 5.6, 3)
	_sandbag_wall(root, Vector3(-6.8, 0, 17.2), 0.04, 4.4, 3)
	_container(root, Vector3(15.8, 0, 11.8), 0.34, Color("#3c5d68"), 6.2, "CHECKPOINT // EAST")
	_container(root, Vector3(-15.6, 0, -11.8), -0.25, Color("#7c4435"), 6.2, "CHECKPOINT // WEST")
	_barrier(root, Vector3(3.6, 0, 1.9), 0.06, 2.6)
	_barrier(root, Vector3(-3.3, 0, -8.8), -0.07, 2.6)
	_barrier(root, Vector3(-5.2, 0, 5.6), 0.9, 2.6)
	_barrier(root, Vector3(5.2, 0, -5.8), 0.92, 2.6)
	_crate_stack(root, Vector3(-5.4, 0, 16.2), 0.28, 0, 1)
	_crate_stack(root, Vector3(7.5, 0, -15.2), -0.14, 1, 0)
	_watchtower(root, Vector3(-15.5, 0, 1.0), 0.1, Color("#5c594c"))
	_barrel_cluster(root, Vector3(7.4, 0, 14.2), 6, 71)
	# Road sign over the south approach
	for side in [-1.0, 1.0]:
		ModelFactory.add_cyl(root, Vector3(side * 3.1, 3.0, 19.0), 0.1, 6.0, Color("#545c5b"), Vector3.ZERO, 0.62, 0.45, 0.08, 8)
	ModelFactory.add_box(root, Vector3(0, 5.45, 19.0), Vector3(7.5, 1.25, 0.12), Color("#2e534b"), Vector3.ZERO, 0.62, 0.2)
	var sign_label := Label3D.new()
	sign_label.text = "CROSSROADS  //  SECTOR C"
	sign_label.font = UiKit.font("bold")
	sign_label.font_size = 62
	sign_label.pixel_size = 0.011
	sign_label.modulate = Color("#f2ece0")
	sign_label.outline_size = 0
	sign_label.position = Vector3(0, 5.46, 18.92)
	sign_label.rotation.y = 0.0
	root.add_child(sign_label)
	_light_pole(root, Vector3(4.6, 0, 14.6), deg_to_rad(190.0), 1.3)
	_add_capture_marker(2, root)


func _build_relay() -> void:
	var root := _make_point_root(3)
	_comms_tower(root, Vector3(-10.2, 0, 8.4))
	_hangar(root, Vector3(12.4, 0, -10.8), Vector3(9.6, 4.2, 8.6), _facing_center(Vector3(12.4, 0, -10.8)), Color("#515c5e"), Color("#30393c"), "RELAY // SIGINT")
	# Generator bank and transformer
	for i in range(3):
		_solid_box(root, Vector3(12.2 + i * 2.0, 0.95, 8.1), Vector3(1.65, 1.9, 2.8), Color("#586b52"), 0.0, 0.72, 0.25)
		for j in range(4):
			ModelFactory.add_box(root, Vector3(12.2 + i * 2.0, 1.55, 6.67), Vector3(1.2, 0.11, 0.06), Color("#20292b"), Vector3.ZERO, 0.55, 0.45)
		ModelFactory.add_cyl(root, Vector3(12.2 + i * 2.0, 2.15, 7.1), 0.13, 0.7, Color("#30393a"), Vector3.ZERO, 0.55, 0.55, 0.13, 9)
		ModelFactory.add_box(root, Vector3(12.2 + i * 2.0, 1.5, 9.53), Vector3(0.95, 0.18, 0.03), GameData.TEAM_COLORS[0], Vector3.ZERO, 0.65, 0.0)
	# Cable drums and terminals
	_crate_stack(root, Vector3(-14.6, 0, -10.0), 0.16, 0, 0)
	_crate_stack(root, Vector3(3.6, 0, 13.6), -0.24, 1, 1)
	_sandbag_wall(root, Vector3(0.2, 0, 16.5), 0.02, 5.2, 3)
	_sandbag_wall(root, Vector3(-16.4, 0, -1.2), 1.54, 5.6, 3)
	_sandbag_wall(root, Vector3(15.8, 0, -0.8), 1.58, 4.6, 3)
	_sandbag_wall(root, Vector3(11.6, 0, 14.0), -0.72, 4.8, 3)
	_barrier(root, Vector3(-2.8, 0, -14.2), 0.08, 2.8)
	_barrier(root, Vector3(2.8, 0, 11.4), -0.1, 2.8)
	_barrel_cluster(root, Vector3(-5.8, 0, 14.3), 6, 55)
	_light_pole(root, Vector3(3.0, 0, 15.6), deg_to_rad(188.0), 1.3)
	# Ground cable reel
	for i in range(3):
		ModelFactory.add_cyl(root, Vector3(-5.0 + i * 0.05, 0.55, -14.0 + i * 0.03), 0.68, 0.6, Color("#2e3332"), Vector3(0, 0, deg_to_rad(90)), 0.78, 0.15, 0.68, 16)
		ModelFactory.add_cyl(root, Vector3(-4.98 + i * 0.05, 0.55, -14.0 + i * 0.03), 0.45, 0.66, Color("#b07839"), Vector3(0, 0, deg_to_rad(90)), 0.82, 0.1, 0.45, 14)
	_add_capture_marker(3, root)


func _build_depot() -> void:
	var root := _make_point_root(4)
	_fuel_tank(root, Vector3(-13.0, 0, -8.6), 3.0, 9.0, Color("#c2c2b3"), "F-01")
	_fuel_tank(root, Vector3(-13.0, 0, 0.0), 3.0, 9.0, Color("#b5b5a6"), "F-02")
	_fuel_tank(root, Vector3(-13.0, 0, 8.6), 3.0, 9.0, Color("#bcb8a2"), "F-03")
	_hangar(root, Vector3(13.2, 0, -10.8), Vector3(10.2, 4.6, 10.0), _facing_center(Vector3(13.2, 0, -10.8)), Color("#5a604d"), Color("#343c36"), "DEPOT 05")
	# Pipe manifold beside the tanks
	for i in range(3):
		var pz := -8.6 + i * 8.6
		ModelFactory.add_cyl(root, Vector3(-7.2, 1.15, pz), 0.14, 6.4, Color("#9a7042"), Vector3(0, 0, deg_to_rad(90)), 0.62, 0.4, 0.14, 10)
		ModelFactory.add_box(root, Vector3(-5.4, 0.55, pz), Vector3(0.28, 1.1, 0.55), Color("#555b58"), Vector3.ZERO, 0.8, 0.1)
	ModelFactory.add_cyl(root, Vector3(-4.2, 1.15, 0), 0.16, 22.0, Color("#8c6540"), Vector3(deg_to_rad(90), 0, 0), 0.62, 0.4, 0.16, 10)
	for z in [-10.0, -5.0, 0.0, 5.0, 10.0]:
		ModelFactory.add_box(root, Vector3(-4.2, 0.58, z), Vector3(0.34, 1.16, 0.34), Color("#555b58"), Vector3.ZERO, 0.8, 0.1)
	# Office / loading dock canopy
	_hangar(root, Vector3(12.4, 0, 9.2), Vector3(9.4, 4.0, 8.6), _facing_center(Vector3(12.4, 0, 9.2)), Color("#66604f"), Color("#3b4038"), "LOADING BAY")
	_solid_box(root, Vector3(1.8, 1.35, 17.0), Vector3(5.2, 2.7, 3.4), Color("#58615d"), 0.06, 0.82, 0.1)
	_solid_box(root, Vector3(1.8, 2.8, 17.0), Vector3(5.8, 0.2, 4.0), Color("#323c3d"), 0.06, 0.72, 0.2)
	ModelFactory.add_box(root, Vector3(1.8, 1.85, 15.26), Vector3(3.0, 0.85, 0.05), Color("#1d333e"), Vector3(0, 0.06, 0), 0.15, 0.55, ModelFactory.material(Color("#1d333e"), 0.15, 0.55, Color("#73bcc6"), 0.35))
	_sandbag_wall(root, Vector3(0.0, 0, -17.8), 0.0, 5.8, 3)
	_sandbag_wall(root, Vector3(-17.8, 0, 1.2), 1.55, 5.0, 3)
	_sandbag_wall(root, Vector3(17.6, 0, 0.2), 1.56, 5.0, 3)
	_sandbag_wall(root, Vector3(7.4, 0, -15.8), -0.42, 4.8, 3)
	_barrier(root, Vector3(3.4, 0, -13.4), 0.04, 2.8)
	_crate_stack(root, Vector3(6.0, 0, 13.3), -0.22, 1, 0)
	_crate_stack(root, Vector3(-1.8, 0, -11.4), 0.17, 1, 1)
	_barrel_cluster(root, Vector3(13.2, 0, -16.2), 8, 91)
	_barrel_cluster(root, Vector3(-2.8, 0, 13.6), 5, 23)
	_watchtower(root, Vector3(-15.6, 0, -16.8), 0.3, Color("#655f4e"))
	_light_pole(root, Vector3(4.2, 0, 13.2), deg_to_rad(188.0), 1.3)
	# Flammable warning board
	_solid_box(root, Vector3(11.0, 1.2, 18.3), Vector3(0.12, 2.4, 2.4), Color("#d0b13d"), 0.0, 0.75, 0.1)
	var warn := Label3D.new()
	warn.text = "FLAMMABLE\nNO SIGNAL"
	warn.font = UiKit.font("bold")
	warn.font_size = 56
	warn.pixel_size = 0.009
	warn.modulate = Color("#151a1a")
	warn.outline_size = 0
	warn.position = Vector3(10.92, 2.3, 18.3)
	warn.rotation.y = -PI * 0.5
	root.add_child(warn)
	_add_capture_marker(4, root)


func _add_capture_marker(index: int, root: Node3D) -> void:
	var col := Color("#aab6b6")
	# Pole and cloth
	ModelFactory.add_cyl(root, Vector3(0, 5.45, 0), 0.09, 10.9, Color("#aeb6b3"), Vector3.ZERO, 0.5, 0.6, 0.055, 10)
	ModelFactory.add_cyl(root, Vector3(0, 0.26, 0), 0.45, 0.52, Color("#5d6663"), Vector3.ZERO, 0.88, 0.05, 0.32, 12)
	ModelFactory.add_sphere(root, Vector3(0, 10.98, 0), 0.14, Color("#d0b46a"), Vector3.ONE, 0.42, 0.65, 10)
	var cloth := ModelFactory.add_quad(root, Vector3(1.8, 9.2, 0), Vector2(3.6, 2.05), col, Vector3.ZERO, false, false)
	var fm := ShaderMaterial.new()
	fm.shader = _flag_shader
	fm.set_shader_parameter("wave_strength", 0.85)
	cloth.material_override = fm

	# Ground control ring
	var ring_mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = GameData.CAPTURE_RADIUS - 0.42
	torus.outer_radius = GameData.CAPTURE_RADIUS
	torus.rings = 96
	torus.ring_segments = 6
	ring_mi.mesh = torus
	ring_mi.position = Vector3(0, 0.22, 0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.5)
	ring_mat.emission_enabled = true
	ring_mat.emission = col
	ring_mat.emission_energy_multiplier = 1.3
	ring_mi.material_override = ring_mat
	root.add_child(ring_mi)
	# Secondary inner dashed ring (short radial tick marks)
	for i in range(16):
		var ang := TAU * float(i) / 16.0
		var tick := ModelFactory.add_box(root, Vector3(sin(ang) * (GameData.CAPTURE_RADIUS - 1.25), 0.23, cos(ang) * (GameData.CAPTURE_RADIUS - 1.25)), Vector3(0.11, 0.035, 1.15), col, Vector3(0, ang, 0), 0.6, 0.0, ModelFactory.material(col, 0.6, 0.0, col, 1.2))
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Tall soft sector beacon
	var beam_mi := MeshInstance3D.new()
	var beam := CylinderMesh.new()
	beam.top_radius = 0.16
	beam.bottom_radius = 1.3
	beam.height = 46.0
	beam.radial_segments = 16
	beam.rings = 1
	beam_mi.mesh = beam
	beam_mi.position = Vector3(0, 23.2, 0)
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.disable_receive_shadows = true
	beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.035)
	beam_mi.material_override = beam_mat
	root.add_child(beam_mi)

	var light := OmniLight3D.new()
	light.position = Vector3(0, 5.2, 0)
	light.light_color = col
	light.light_energy = 0.85
	light.omni_range = 16.0
	light.omni_attenuation = 1.5
	root.add_child(light)

	var lbl := Label3D.new()
	lbl.text = "%s  //  %s" % [GameData.POINTS[index]["letter"], GameData.POINTS[index]["name"]]
	lbl.font = UiKit.font("bold")
	lbl.font_size = 82
	lbl.pixel_size = 0.0125
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.fixed_size = false
	lbl.modulate = col
	lbl.outline_size = 15
	lbl.outline_modulate = Color(0.015, 0.035, 0.045, 0.92)
	lbl.position = Vector3(0, 11.65, 0)
	lbl.render_priority = 3
	root.add_child(lbl)

	flags.append({
		"flag_mat": fm,
		"ring_mat": ring_mat,
		"ring_mi": ring_mi,
		"beam_mat": beam_mat,
		"light": light,
		"label": lbl,
		"ticks": [],
	})


func set_point_state(index: int, owner: int, capturing_team: int = -1, progress: float = 0.0, contested: bool = false) -> void:
	if index < 0 or index >= flags.size():
		return
	var f: Dictionary = flags[index]
	var base_col := GameData.control_color(capturing_team if (capturing_team >= 0 and owner != capturing_team) else owner)
	var flag_col := GameData.control_color(owner)
	if owner < 0:
		flag_col = Color("#8e9c9b")
	var ring_col := base_col
	var alpha := 0.40 + 0.26 * progress
	if contested:
		ring_col = Color("#ffd36a")
		alpha = 0.8
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.006 + index)
	f["flag_mat"].set_shader_parameter("flag_color", Color(flag_col.r, flag_col.g, flag_col.b, 1.0))
	var ring_mat: StandardMaterial3D = f["ring_mat"]
	ring_mat.albedo_color = Color(ring_col.r, ring_col.g, ring_col.b, alpha)
	ring_mat.emission = ring_col
	ring_mat.emission_energy_multiplier = 1.0 + progress * 1.2
	var beam_mat: StandardMaterial3D = f["beam_mat"]
	beam_mat.albedo_color = Color(ring_col.r, ring_col.g, ring_col.b, 0.028 + 0.055 * pulse * (0.5 + progress))
	var light: OmniLight3D = f["light"]
	light.light_color = ring_col
	light.light_energy = 0.65 + 0.55 * progress
	var lbl: Label3D = f["label"]
	lbl.modulate = ring_col.lightened(0.18)


# ---------------------------------------------------------------------------
# Menu diorama and distant smoke
# ---------------------------------------------------------------------------

func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _build_diorama() -> void:
	var root := Node3D.new()
	root.name = "MenuDiorama"
	add_child(root)
	var anch := Vector3(8.0, 0.0, 23.0)
	# Hero TALON-8 APC
	var vp := Vector3(15.2, height_at(15.2, 23.0), 23.0)
	var vehicle := ModelFactory.build_vehicle_model(GameData.TEAM_VANGUARD, "apc")
	vehicle.position = vp
	vehicle.rotation.y = deg_to_rad(64.0)
	root.add_child(vehicle)
	# Fireteam around the vehicle
	var team := GameData.TEAM_VANGUARD
	var actors := [
		{"pos": Vector3(7.0, 0, 28.2), "class": "leader", "rot": -0.2, "pose": "stand"},
		{"pos": Vector3(9.6, 0, 29.0), "class": "rifleman", "rot": -0.35, "pose": "menu_at_ease"},
		{"pos": Vector3(5.2, 0, 25.2), "class": "support", "rot": 0.12, "pose": "menu_at_ease"},
		{"pos": Vector3(11.0, 0, 25.4), "class": "medic", "rot": -0.55, "pose": "stand"},
		{"pos": Vector3(22.6, 0, 17.8), "class": "marksman", "rot": 1.35, "pose": "aim"},
		{"pos": Vector3(-2.2, 0, 24.6), "class": "rifleman", "rot": 0.2, "pose": "stand"},
	]
	for a in actors:
		var p: Vector3 = a["pos"]
		p.y = height_at(p.x, p.z)
		var model := ModelFactory.build_actor_model(team, a["class"], a["pose"])
		model.position = p
		model.rotation.y = float(a["rot"])
		model.scale = Vector3.ONE * 1.04
		root.add_child(model)
	# Ground dressing
	_sandbag_wall(root, Vector3(3.8, height_at(3.8, 30.8), 30.8), 0.08, 5.4, 3)
	_crate_stack(root, Vector3(3.5, height_at(3.5, 27.8), 27.8), 0.12, team, 0)
	_barrel_cluster(root, Vector3(20.2, height_at(20.2, 28.8), 28.8), 5, 5)
	_light_pole(root, Vector3(1.0, height_at(1.0, 32.0), 32.0), deg_to_rad(22.0), 1.6)
	# Distant watchtower and burning fuel drums for depth
	_watchtower(root, Vector3(24.5, height_at(24.5, 10.0), 10.0), -0.35, Color("#666250"))
	var fire_pos := Vector3(21.0, height_at(21.0, 32.0), 32.0)
	var fire_mat := ModelFactory.material(Color("#ff9d3c"), 0.5, 0.0, Color("#ff7a24"), 3.5)
	ModelFactory.add_sphere(root, fire_pos + Vector3(0, 0.7, 0), 0.45, Color("#ff9d3c"), Vector3(1.0, 1.6, 1.0), 0.5, 0.0, 10, fire_mat)
	var fire_light := OmniLight3D.new()
	fire_light.position = fire_pos + Vector3(0, 1.2, 0)
	fire_light.light_color = Color("#ff8d45")
	fire_light.light_energy = 2.6
	fire_light.omni_range = 11.0
	root.add_child(fire_light)
	ModelFactory.add_cyl(root, fire_pos + Vector3(0, 0.46, 0), 0.36, 0.92, Color("#4a3e36"), Vector3.ZERO, 0.8, 0.25, 0.36, 12)


func _build_smoke_columns() -> void:
	var smoke_mats := ModelFactory.material(Color.WHITE, 1.0, 0.0, Color(0, 0, 0), 0.0, true, true, true)
	smoke_mats.vertex_color_use_as_albedo = true
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = smoke_mats
	var spots := [Vector3(-76, 0, 76), Vector3(62, 0, -84), Vector3(118, 0, 22), Vector3(-66, 0, -36)]
	for i in range(spots.size()):
		var p: Vector3 = spots[i]
		var parts := CPUParticles3D.new()
		parts.position = Vector3(p.x, height_at(p.x, p.z) + 3.0, p.z)
		parts.amount = 28
		parts.lifetime = 12.0
		parts.preprocess = 12.0
		parts.randomness = 0.7
		parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		parts.emission_sphere_radius = 2.2
		parts.direction = Vector3(0.35, 1.0, 0.1)
		parts.spread = 16.0
		parts.gravity = Vector3(0.9, 0.55, 0.2)
		parts.initial_velocity_min = 1.4
		parts.initial_velocity_max = 3.2
		parts.scale_amount_min = 2.0
		parts.scale_amount_max = 5.4
		parts.color = Color(0.17, 0.17, 0.16, 0.34) if i != 2 else Color(0.11, 0.11, 0.1, 0.5)
		parts.mesh = mesh
		parts.local_coords = false
		add_child(parts)
