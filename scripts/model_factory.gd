class_name ModelFactory
extends RefCounted
## Procedural hard-surface models. Everything is built in-engine from primitives,
## so the project has no third-party weapon or character art dependencies.

const C_GUNMETAL := Color("#1b2226")
const C_GUN_DARK := Color("#0d1113")
const C_GUN_LIGHT := Color("#343e43")
const C_POLYMER := Color("#3a3c36")
const C_WOOD := Color("#4d3423")
const C_BRASS := Color("#c5a253")

static var _materials: Dictionary = {}


static func material(color: Color, roughness: float = 0.82, metallic: float = 0.0, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0, unshaded: bool = false, transparent: bool = false, cull_disabled: bool = false) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.2f|%s|%s|%s" % [color.to_html(true), roughness, metallic, emission.to_html(true), emission_energy, unshaded, transparent, cull_disabled]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = 0.45
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if cull_disabled:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = m
	return m


static func add_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, rough: float = 0.8, metal: float = 0.0, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat if mat != null else material(color, rough, metal)
	parent.add_child(mi)
	return mi


static func add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot: Vector3 = Vector3.ZERO, rough: float = 0.75, metal: float = 0.2, top_radius: float = -1.0, segments: int = 12, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat if mat != null else material(color, rough, metal)
	parent.add_child(mi)
	return mi


static func add_sphere(parent: Node3D, pos: Vector3, radius: float, color: Color, scale: Vector3 = Vector3.ONE, rough: float = 0.8, metal: float = 0.0, segments: int = 12, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = max(3, segments / 2)
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale
	mi.material_override = mat if mat != null else material(color, rough, metal)
	parent.add_child(mi)
	return mi


static func add_quad(parent: Node3D, pos: Vector3, size: Vector2, color: Color, rot: Vector3 = Vector3.ZERO, unshaded: bool = true, transparent: bool = false, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat if mat != null else material(color, 1.0, 0.0, color, 1.0, unshaded, transparent, true)
	parent.add_child(mi)
	return mi


static func _gun_colors(team: int) -> Dictionary:
	return {
		"body": C_GUNMETAL,
		"dark": C_GUN_DARK,
		"rail": C_GUN_LIGHT,
		"grip": C_POLYMER,
		"accent": GameData.TEAM_COLORS[team],
	}


static func build_weapon_model(weapon_id: String, team: int, first_person: bool = false) -> Node3D:
	var spec: Dictionary = GameData.WEAPONS[weapon_id]
	var kind: String = spec["class"]
	var root := Node3D.new()
	root.name = "WeaponVisual"
	var c := _gun_colors(team)
	var scale_factor := 1.0 if first_person else 0.92
	root.scale = Vector3.ONE * scale_factor
	var muzzle_z := -1.0

	if kind == "pistol":
		add_box(root, Vector3(0, 0.02, -0.2), Vector3(0.055, 0.085, 0.3), c["body"], Vector3.ZERO, 0.42, 0.65)
		add_box(root, Vector3(0, 0.075, -0.19), Vector3(0.042, 0.028, 0.27), c["rail"], Vector3.ZERO, 0.38, 0.7)
		add_box(root, Vector3(0, -0.105, -0.075), Vector3(0.05, 0.2, 0.095), c["grip"], Vector3(deg_to_rad(-13), 0, 0), 0.72, 0.1)
		add_box(root, Vector3(0, -0.05, -0.2), Vector3(0.04, 0.03, 0.17), c["dark"], Vector3.ZERO, 0.6, 0.5)
		add_cyl(root, Vector3(0, 0.02, -0.38), 0.022, 0.08, c["dark"], Vector3(deg_to_rad(90), 0, 0), 0.35, 0.8)
		for i in range(3):
			add_box(root, Vector3(0, 0.105, -0.3 + i * 0.035), Vector3(0.052, 0.012, 0.018), c["dark"], Vector3.ZERO, 0.6, 0.3)
		add_box(root, Vector3(0.034, 0.0, -0.17), Vector3(0.008, 0.055, 0.18), c["accent"], Vector3.ZERO, 0.7, 0.0)
		muzzle_z = -0.43
	elif kind == "launcher":
		add_cyl(root, Vector3(0, 0.02, -0.25), 0.06, 1.25, Color("#3b4436"), Vector3(deg_to_rad(90), 0, 0), 0.68, 0.25, -1.0, 14)
		add_cyl(root, Vector3(0, 0.02, -0.92), 0.09, 0.12, Color("#222923"), Vector3(deg_to_rad(90), 0, 0), 0.6, 0.3, 0.068, 14)
		add_cyl(root, Vector3(0, 0.02, 0.38), 0.082, 0.14, c["dark"], Vector3(deg_to_rad(90), 0, 0), 0.5, 0.5, 0.078, 14)
		add_box(root, Vector3(0, 0.13, -0.14), Vector3(0.035, 0.1, 0.22), c["body"], Vector3.ZERO, 0.45, 0.6)
		add_box(root, Vector3(0, -0.12, 0.0), Vector3(0.05, 0.22, 0.1), c["grip"], Vector3(deg_to_rad(-8), 0, 0), 0.7, 0.1)
		add_box(root, Vector3(0, -0.1, -0.46), Vector3(0.048, 0.2, 0.08), c["grip"], Vector3(deg_to_rad(10), 0, 0), 0.7, 0.1)
		add_box(root, Vector3(0, 0.02, -0.58), Vector3(0.16, 0.035, 0.025), c["rail"], Vector3.ZERO, 0.4, 0.7)
		add_cyl(root, Vector3(0, 0.085, -0.2), 0.035, 0.34, Color("#6f5a3d"), Vector3(deg_to_rad(90), 0, 0), 0.75, 0.1, 0.045, 12)
		muzzle_z = -1.02
	else:
		# Receiver and stock assembly
		add_box(root, Vector3(0, 0.0, -0.12), Vector3(0.086, 0.12, 0.46), c["body"], Vector3.ZERO, 0.42, 0.65)
		add_box(root, Vector3(0, 0.072, -0.12), Vector3(0.064, 0.034, 0.43), c["rail"], Vector3.ZERO, 0.36, 0.72)
		add_box(root, Vector3(0, 0.02, 0.23), Vector3(0.07, 0.105, 0.26), c["grip"], Vector3.ZERO, 0.7, 0.1)
		add_box(root, Vector3(0, -0.005, 0.42), Vector3(0.095, 0.17, 0.055), c["dark"], Vector3.ZERO, 0.72, 0.08)
		add_box(root, Vector3(0, 0.08, 0.34), Vector3(0.06, 0.045, 0.28), c["dark"], Vector3.ZERO, 0.5, 0.4)
		add_box(root, Vector3(0, -0.125, 0.075), Vector3(0.056, 0.21, 0.095), c["grip"], Vector3(deg_to_rad(-14), 0, 0), 0.72, 0.08)
		add_box(root, Vector3(0, -0.09, 0.01), Vector3(0.018, 0.04, 0.15), c["dark"], Vector3.ZERO, 0.5, 0.5)
		# Handguard
		add_box(root, Vector3(0, 0.01, -0.52), Vector3(0.078, 0.095, 0.4), c["grip"], Vector3.ZERO, 0.69, 0.15)
		for i in range(5):
			add_box(root, Vector3(0, 0.062, -0.36 - i * 0.07), Vector3(0.085, 0.012, 0.03), c["rail"], Vector3.ZERO, 0.42, 0.6)
			add_box(root, Vector3(0.041, 0.012, -0.36 - i * 0.07), Vector3(0.01, 0.04, 0.036), c["dark"], Vector3.ZERO, 0.7, 0.3)
		# Barrel and muzzle
		add_cyl(root, Vector3(0, 0.015, -0.85), 0.018, 0.46, c["dark"], Vector3(deg_to_rad(90), 0, 0), 0.35, 0.85)
		add_cyl(root, Vector3(0, 0.015, -1.085), 0.03, 0.11, c["rail"], Vector3(deg_to_rad(90), 0, 0), 0.38, 0.8, 0.026, 12)
		for i in range(3):
			add_box(root, Vector3(0, 0.04, -1.07 - i * 0.022), Vector3(0.066, 0.012, 0.014), c["dark"], Vector3.ZERO, 0.5, 0.5)
		muzzle_z = -1.16
		# Magazine
		if kind == "lmg":
			add_box(root, Vector3(0, -0.19, -0.06), Vector3(0.18, 0.21, 0.25), Color("#313931"), Vector3.ZERO, 0.78, 0.1)
			add_box(root, Vector3(0.1, -0.17, -0.08), Vector3(0.012, 0.17, 0.2), c["accent"], Vector3.ZERO, 0.6, 0.0)
			add_cyl(root, Vector3(0, 0.02, -1.18), 0.036, 0.34, c["dark"], Vector3(deg_to_rad(90), 0, 0), 0.45, 0.75, 0.045, 12)
			add_box(root, Vector3(0, -0.1, -0.76), Vector3(0.035, 0.04, 0.34), c["rail"], Vector3.ZERO, 0.5, 0.5)
			# Bipod legs folded under the barrel
			add_box(root, Vector3(-0.05, -0.04, -0.86), Vector3(0.024, 0.025, 0.47), c["rail"], Vector3(deg_to_rad(4), deg_to_rad(-5), 0), 0.5, 0.6)
			add_box(root, Vector3(0.05, -0.04, -0.86), Vector3(0.024, 0.025, 0.47), c["rail"], Vector3(deg_to_rad(4), deg_to_rad(5), 0), 0.5, 0.6)
			muzzle_z = -1.36
		elif kind == "dmr":
			add_box(root, Vector3(0, -0.16, -0.08), Vector3(0.06, 0.2, 0.11), c["body"], Vector3(deg_to_rad(8), 0, 0), 0.48, 0.55)
		else:
			add_box(root, Vector3(0, -0.16, -0.09), Vector3(0.055, 0.235, 0.115), c["body"], Vector3(deg_to_rad(11), 0, 0), 0.48, 0.55)
			add_box(root, Vector3(0, -0.265, -0.125), Vector3(0.061, 0.035, 0.12), c["dark"], Vector3(deg_to_rad(11), 0, 0), 0.55, 0.4)
		# Team identification stripe
		add_box(root, Vector3(0.044, 0.0, -0.13), Vector3(0.008, 0.04, 0.24), c["accent"], Vector3.ZERO, 0.65, 0.0)
		add_box(root, Vector3(-0.044, 0.0, -0.13), Vector3(0.008, 0.04, 0.24), c["accent"], Vector3.ZERO, 0.65, 0.0)
		# Sights
		if spec.get("scope", false):
			add_cyl(root, Vector3(0, 0.135, -0.14), 0.052, 0.43, Color("#151b1e"), Vector3(deg_to_rad(90), 0, 0), 0.35, 0.65, 0.052, 16)
			add_cyl(root, Vector3(0, 0.135, -0.38), 0.07, 0.09, c["dark"], Vector3(deg_to_rad(90), 0, 0), 0.3, 0.65, 0.062, 16)
			add_cyl(root, Vector3(0, 0.135, -0.37), 0.052, 0.012, Color("#1c4052"), Vector3(deg_to_rad(90), 0, 0), 0.08, 0.2, 0.052, 16, material(Color("#1c4052"), 0.08, 0.35, Color("#2f8cb5"), 0.9))
			add_box(root, Vector3(0, 0.085, -0.14), Vector3(0.036, 0.055, 0.08), c["dark"], Vector3.ZERO, 0.5, 0.5)
			add_cyl(root, Vector3(0, 0.205, -0.14), 0.023, 0.09, c["rail"], Vector3.ZERO, 0.45, 0.7, 0.023, 10)
			add_cyl(root, Vector3(0.065, 0.135, -0.14), 0.025, 0.08, c["rail"], Vector3(0, 0, deg_to_rad(90)), 0.45, 0.7, 0.025, 10)
		elif spec.get("sights", "IRON") == "HOLO":
			add_box(root, Vector3(0, 0.105, -0.08), Vector3(0.085, 0.03, 0.17), c["dark"], Vector3.ZERO, 0.52, 0.45)
			add_box(root, Vector3(-0.044, 0.165, -0.13), Vector3(0.012, 0.1, 0.025), c["dark"], Vector3.ZERO, 0.5, 0.4)
			add_box(root, Vector3(0.044, 0.165, -0.13), Vector3(0.012, 0.1, 0.025), c["dark"], Vector3.ZERO, 0.5, 0.4)
			add_box(root, Vector3(0, 0.217, -0.13), Vector3(0.096, 0.012, 0.025), c["dark"], Vector3.ZERO, 0.5, 0.4)
			add_quad(root, Vector3(0, 0.166, -0.131), Vector2(0.07, 0.075), Color(0.3, 0.85, 1.0, 0.13), Vector3.ZERO, true, true, material(Color(0.3, 0.85, 1.0, 0.16), 0.1, 0.0, Color(0.3, 0.85, 1.0), 0.8, true, true, true))
			add_box(root, Vector3(0, 0.168, -0.131), Vector3(0.008, 0.008, 0.006), Color("#ff5b38"), Vector3.ZERO, 0.5, 0.0, material(Color("#ff5b38"), 0.5, 0.0, Color("#ff5b38"), 2.0, true))
			add_box(root, Vector3(0, 0.22, -0.13), Vector3(0.008, 0.07, 0.035), c["dark"])
			add_box(root, Vector3(0, 0.22, -0.05), Vector3(0.06, 0.035, 0.04), c["dark"])
		else:
			add_box(root, Vector3(0, 0.115, -0.68), Vector3(0.018, 0.09, 0.025), c["rail"], Vector3.ZERO, 0.5, 0.6)
			add_box(root, Vector3(0, 0.112, -0.22), Vector3(0.055, 0.035, 0.06), c["dark"], Vector3.ZERO, 0.5, 0.5)
			add_box(root, Vector3(-0.024, 0.15, -0.22), Vector3(0.014, 0.05, 0.03), c["rail"], Vector3.ZERO, 0.5, 0.6)
			add_box(root, Vector3(0.024, 0.15, -0.22), Vector3(0.014, 0.05, 0.03), c["rail"], Vector3.ZERO, 0.5, 0.6)
		# Small sling loops and retaining pins
		add_cyl(root, Vector3(0.047, 0.02, 0.13), 0.018, 0.012, c["dark"], Vector3(0, 0, deg_to_rad(90)), 0.5, 0.6, 0.018, 8)
		add_cyl(root, Vector3(-0.047, 0.02, 0.13), 0.018, 0.012, c["dark"], Vector3(0, 0, deg_to_rad(90)), 0.5, 0.6, 0.018, 8)
		add_cyl(root, Vector3(0.047, 0.0, -0.34), 0.013, 0.01, c["dark"], Vector3(0, 0, deg_to_rad(90)), 0.5, 0.6, 0.013, 8)
		add_cyl(root, Vector3(-0.047, 0.0, -0.34), 0.013, 0.01, c["dark"], Vector3(0, 0, deg_to_rad(90)), 0.5, 0.6, 0.013, 8)

	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.018, muzzle_z)
	root.add_child(muzzle)
	root.set_meta("muzzle_z", muzzle_z)
	return root


static func build_actor_model(team: int, class_id: String, pose: String = "stand") -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	var vanguard := team == GameData.TEAM_VANGUARD
	var accent: Color = GameData.TEAM_COLORS[team]
	var fatigues := Color("#2b3e46") if vanguard else Color("#554436")
	var fatigues_dark := Color("#18272d") if vanguard else Color("#30271f")
	var vest := Color("#1e2b30") if vanguard else Color("#2d2923")
	var helmet := Color("#25363d") if vanguard else Color("#39332b")
	var boot := Color("#121719") if vanguard else Color("#1d1915")
	var skin := Color("#b98c6e") if not vanguard else Color("#c69b7d")
	var glove := Color("#1a1d1e")

	var legs := Node3D.new()
	legs.name = "Legs"
	root.add_child(legs)
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LeftLeg" if side < 0 else "RightLeg"
		leg.position = Vector3(0.155 * side, 0.86, 0)
		legs.add_child(leg)
		add_box(leg, Vector3(0, -0.26, 0), Vector3(0.205, 0.48, 0.27), fatigues, Vector3.ZERO, 0.92, 0.0)
		add_box(leg, Vector3(0, -0.63, 0.015), Vector3(0.18, 0.34, 0.23), fatigues_dark, Vector3.ZERO, 0.92, 0.0)
		add_box(leg, Vector3(0, -0.822, -0.055), Vector3(0.21, 0.15, 0.36), boot, Vector3.ZERO, 0.78, 0.05)
		add_box(leg, Vector3(0, -0.47, -0.135), Vector3(0.17, 0.18, 0.09), vest, Vector3.ZERO, 0.82, 0.0) # knee pad
		add_box(leg, Vector3(0.0, -0.12, -0.13), Vector3(0.14, 0.14, 0.06), vest, Vector3.ZERO, 0.86, 0.0) # thigh rig

	var torso := Node3D.new()
	torso.name = "Torso"
	root.add_child(torso)
	add_box(torso, Vector3(0, 1.16, 0), Vector3(0.52, 0.56, 0.30), fatigues, Vector3.ZERO, 0.9, 0.0)
	add_box(torso, Vector3(0, 1.19, -0.02), Vector3(0.56, 0.44, 0.34), vest, Vector3.ZERO, 0.82, 0.06)
	# Magazine pouches
	for x in [-0.19, -0.065, 0.065, 0.19]:
		add_box(torso, Vector3(x, 1.07, -0.205), Vector3(0.105, 0.19, 0.075), fatigues_dark.lightened(0.05), Vector3.ZERO, 0.9, 0.0)
		add_box(torso, Vector3(x, 1.17, -0.246), Vector3(0.095, 0.035, 0.012), vest.lightened(0.12), Vector3.ZERO, 0.85, 0.0)
	# Shoulder accent patches
	for side in [-1.0, 1.0]:
		add_box(torso, Vector3(0.267 * side, 1.31, 0.0), Vector3(0.024, 0.12, 0.15), accent, Vector3.ZERO, 0.65, 0.0)
		add_box(torso, Vector3(0.28 * side, 1.31, 0.0), Vector3(0.012, 0.03, 0.09), Color("#e9f3f0"), Vector3.ZERO, 0.65, 0.0)
	# Backpack / radio
	add_box(torso, Vector3(0, 1.17, 0.255), Vector3(0.39, 0.47, 0.21), fatigues_dark, Vector3.ZERO, 0.88, 0.0)
	add_box(torso, Vector3(0, 1.36, 0.345), Vector3(0.31, 0.085, 0.08), accent.darkened(0.17), Vector3.ZERO, 0.8, 0.0)
	add_box(torso, Vector3(0.1, 1.43, 0.26), Vector3(0.06, 0.24, 0.06), Color("#171c1e"), Vector3.ZERO, 0.6, 0.15)
	add_cyl(torso, Vector3(-0.14, 1.41, 0.29), 0.055, 0.24, Color("#5e5845"), Vector3.ZERO, 0.82, 0.0, 0.052, 10)
	add_box(torso, Vector3(0, 1.11, -0.183), Vector3(0.29, 0.08, 0.035), accent.darkened(0.25), Vector3.ZERO, 0.75, 0.0)
	add_box(torso, Vector3(0, 1.48, 0), Vector3(0.23, 0.12, 0.22), skin, Vector3.ZERO, 0.9, 0.0)

	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.68, 0)
	root.add_child(head)
	add_sphere(head, Vector3.ZERO, 0.17, skin, Vector3(0.93, 1.05, 0.95), 0.86, 0.0, 12)
	add_sphere(head, Vector3(0, 0.055, 0.015), 0.197, helmet, Vector3(1.0, 0.83, 1.04), 0.72, 0.05, 14)
	add_box(head, Vector3(0, 0.025, -0.18), Vector3(0.205, 0.085, 0.035), Color("#11181b"), Vector3.ZERO, 0.55, 0.15) # eye visor / goggles
	add_box(head, Vector3(0.0, 0.025, -0.202), Vector3(0.15, 0.045, 0.014), Color("#233f4b"), Vector3.ZERO, 0.15, 0.6)
	add_box(head, Vector3(0, 0.135, -0.095), Vector3(0.11, 0.03, 0.09), vest, Vector3.ZERO, 0.65, 0.15)
	add_box(head, Vector3(-0.17, 0.02, 0.0), Vector3(0.035, 0.13, 0.13), vest, Vector3.ZERO, 0.8, 0.0) # headset cup
	add_box(head, Vector3(0.17, 0.02, 0.0), Vector3(0.035, 0.13, 0.13), vest, Vector3.ZERO, 0.8, 0.0)
	add_box(head, Vector3(-0.1, -0.055, -0.13), Vector3(0.02, 0.09, 0.02), Color("#1b1f20"), Vector3.ZERO, 0.6, 0.3)

	# Arms and weapon. WeaponMount can be rotated for the aiming pose.
	var weapon_mount := Node3D.new()
	weapon_mount.name = "WeaponMount"
	weapon_mount.position = Vector3(0.23, 1.27, -0.31)
	root.add_child(weapon_mount)
	var wkey := "v_carbine"
	match class_id:
		"medic":
			wkey = "v_compact" if vanguard else "l_compact"
		"support":
			wkey = "v_lmg" if vanguard else "l_lmg"
		"marksman":
			wkey = "v_dmr" if vanguard else "l_dmr"
		"at":
			wkey = "v_carbine" if vanguard else "l_rifle"
		_:
			wkey = "v_carbine" if vanguard else "l_rifle"
	var wm := build_weapon_model(wkey, team, false)
	wm.rotation = Vector3(0, 0, deg_to_rad(0))
	weapon_mount.add_child(wm)

	var right_arm := Node3D.new()
	right_arm.name = "RightArm"
	root.add_child(right_arm)
	add_box(right_arm, Vector3(0.36, 1.27, -0.03), Vector3(0.17, 0.3, 0.21), fatigues, Vector3(deg_to_rad(-20), 0, deg_to_rad(-5)), 0.9, 0.0)
	add_box(right_arm, Vector3(0.32, 1.15, -0.27), Vector3(0.15, 0.17, 0.37), fatigues, Vector3(deg_to_rad(-8), deg_to_rad(9), deg_to_rad(24)), 0.9, 0.0)
	add_box(right_arm, Vector3(0.235, 1.14, -0.41), Vector3(0.105, 0.115, 0.15), glove, Vector3(deg_to_rad(-10), 0, deg_to_rad(22)), 0.84, 0.0)
	add_box(right_arm, Vector3(0.455, 1.32, 0.0), Vector3(0.036, 0.12, 0.16), accent, Vector3(deg_to_rad(-20), 0, deg_to_rad(-5)), 0.65, 0.0)
	var left_arm := Node3D.new()
	left_arm.name = "LeftArm"
	root.add_child(left_arm)
	add_box(left_arm, Vector3(-0.35, 1.27, -0.03), Vector3(0.17, 0.3, 0.21), fatigues, Vector3(deg_to_rad(-20), 0, deg_to_rad(5)), 0.9, 0.0)
	add_box(left_arm, Vector3(-0.23, 1.18, -0.34), Vector3(0.15, 0.17, 0.43), fatigues, Vector3(deg_to_rad(-10), deg_to_rad(-19), deg_to_rad(-38)), 0.9, 0.0)
	add_box(left_arm, Vector3(0.065, 1.17, -0.57), Vector3(0.11, 0.115, 0.17), glove, Vector3(deg_to_rad(-8), deg_to_rad(32), deg_to_rad(-8)), 0.84, 0.0)
	add_box(left_arm, Vector3(-0.45, 1.32, 0.0), Vector3(0.036, 0.12, 0.16), accent, Vector3(deg_to_rad(-20), 0, deg_to_rad(5)), 0.65, 0.0)

	if pose == "aim":
		weapon_mount.rotation.x = deg_to_rad(-2)
	elif pose == "menu_at_ease":
		weapon_mount.rotation.x = deg_to_rad(38)
		weapon_mount.rotation.z = deg_to_rad(12)
		weapon_mount.position.y = 1.2
	return root


static func build_vehicle_model(team: int, kind: String = "ifv", include_turret: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "VehicleVisual"
	var accent: Color = GameData.TEAM_COLORS[team]
	var base := Color("#39433c") if team == GameData.TEAM_VANGUARD else Color("#554836")
	var dark := Color("#1d2421") if team == GameData.TEAM_VANGUARD else Color("#2d2820")
	var rubber := Color("#0e1112")
	if kind == "apc":
		# Eight-wheeled armored personnel carrier
		add_box(root, Vector3(0, 1.22, 0), Vector3(2.7, 1.3, 5.6), base, Vector3.ZERO, 0.75, 0.25)
		add_box(root, Vector3(0, 1.9, 0.25), Vector3(2.3, 0.35, 4.4), base.lightened(0.06), Vector3.ZERO, 0.75, 0.25)
		add_box(root, Vector3(0, 1.55, -2.7), Vector3(2.35, 0.75, 0.6), base.darkened(0.08), Vector3(deg_to_rad(-18), 0, 0), 0.75, 0.25)
		add_box(root, Vector3(0, 1.02, -2.92), Vector3(2.45, 0.36, 0.35), dark, Vector3.ZERO, 0.8, 0.15)
		add_box(root, Vector3(0, 1.02, 2.86), Vector3(2.45, 0.36, 0.3), dark, Vector3.ZERO, 0.8, 0.15)
		for x in [-1.37, 1.37]:
			add_box(root, Vector3(x, 0.98, -0.55), Vector3(0.035, 0.42, 1.1), accent, Vector3.ZERO, 0.6, 0.0)
			add_box(root, Vector3(x, 1.55, 0.25), Vector3(0.035, 0.16, 2.5), accent.darkened(0.1), Vector3.ZERO, 0.6, 0.0)
			for z in [-2.05, -0.7, 0.7, 2.05]:
				add_cyl(root, Vector3(x, 0.55, z), 0.56, 0.42, rubber, Vector3(0, 0, deg_to_rad(90)), 0.88, 0.0, 0.56, 16)
				add_cyl(root, Vector3(x + 0.22 * sign(x), 0.55, z), 0.29, 0.08, base.darkened(0.2), Vector3(0, 0, deg_to_rad(90)), 0.55, 0.4, 0.29, 12)
				add_cyl(root, Vector3(x + 0.27 * sign(x), 0.55, z), 0.11, 0.1, dark, Vector3(0, 0, deg_to_rad(90)), 0.45, 0.5, 0.11, 10)
		add_box(root, Vector3(0.4, 2.17, -0.35), Vector3(0.75, 0.35, 0.85), base.darkened(0.05), Vector3.ZERO, 0.7, 0.3)
		add_cyl(root, Vector3(0.4, 2.43, -0.55), 0.34, 0.28, base.darkened(0.02), Vector3.ZERO, 0.7, 0.3, 0.26, 12)
		add_cyl(root, Vector3(0.4, 2.5, -1.25), 0.045, 1.5, dark, Vector3(deg_to_rad(90), 0, 0), 0.42, 0.65, 0.045, 10)
		add_box(root, Vector3(0.4, 2.52, -1.0), Vector3(0.2, 0.2, 0.48), base, Vector3.ZERO, 0.65, 0.3)
		add_cyl(root, Vector3(-0.55, 2.32, 0.6), 0.4, 0.12, dark, Vector3.ZERO, 0.7, 0.35, 0.4, 14)
		add_cyl(root, Vector3(-0.85, 2.75, 0.95), 0.018, 1.8, Color("#121617"), Vector3.ZERO, 0.5, 0.5, 0.018, 6)
		add_box(root, Vector3(-0.15, 1.95, -2.25), Vector3(0.65, 0.06, 0.75), Color("#1a2b33"), Vector3(deg_to_rad(-16), 0, 0), 0.15, 0.65)
		add_box(root, Vector3(1.42, 1.47, -2.05), Vector3(0.08, 0.26, 0.5), accent, Vector3.ZERO, 0.6, 0.0)
		for z in [-1.7, 1.45]:
			add_box(root, Vector3(1.39, 1.62, z), Vector3(0.03, 0.36, 0.045), dark, Vector3.ZERO, 0.7, 0.3)
		add_box(root, Vector3(0, 1.22, 2.33), Vector3(1.62, 0.82, 0.06), dark, Vector3.ZERO, 0.75, 0.2)
		add_box(root, Vector3(0, 1.72, 2.36), Vector3(1.55, 0.05, 0.035), accent, Vector3.ZERO, 0.6, 0.0)
		# stowage on the roof
		add_cyl(root, Vector3(0.55, 2.18, 1.35), 0.25, 1.4, Color("#4d523e"), Vector3(deg_to_rad(90), 0, 0), 0.9, 0.0, 0.25, 10)
		add_box(root, Vector3(-0.35, 2.18, 1.4), Vector3(0.7, 0.1, 0.65), accent, Vector3.ZERO, 0.6, 0.0)
	else:
		# Four-wheeled light strike vehicle
		add_box(root, Vector3(0, 0.95, 0), Vector3(2.15, 0.8, 4.1), base, Vector3.ZERO, 0.76, 0.25)
		add_box(root, Vector3(0, 1.38, -0.65), Vector3(1.85, 0.5, 2.1), base.lightened(0.06), Vector3(deg_to_rad(8), 0, 0), 0.76, 0.25)
		add_box(root, Vector3(0, 1.55, -0.3), Vector3(1.5, 0.08, 1.3), Color("#1a2b33"), Vector3(deg_to_rad(8), 0, 0), 0.12, 0.6)
		for x in [-1.02, 1.02]:
			add_box(root, Vector3(x, 1.02, -0.2), Vector3(0.035, 0.24, 2.5), accent, Vector3.ZERO, 0.6, 0.0)
			for z in [-1.35, 1.35]:
				add_cyl(root, Vector3(x, 0.5, z), 0.5, 0.4, rubber, Vector3(0, 0, deg_to_rad(90)), 0.88, 0.0, 0.5, 16)
				add_cyl(root, Vector3(x + 0.22 * sign(x), 0.5, z), 0.25, 0.08, base.darkened(0.2), Vector3(0, 0, deg_to_rad(90)), 0.55, 0.4, 0.25, 12)
		add_box(root, Vector3(0, 0.9, -2.15), Vector3(1.8, 0.25, 0.2), Color("#111719"), Vector3.ZERO, 0.6, 0.35)
		add_box(root, Vector3(0.5, 1.62, -2.05), Vector3(0.3, 0.16, 0.06), Color("#ffe0a0"), Vector3.ZERO, 0.3, 0.3, material(Color("#ffe0a0"), 0.3, 0.3, Color("#ffdf9b"), 2.0))
		add_box(root, Vector3(-0.5, 1.62, -2.05), Vector3(0.3, 0.16, 0.06), Color("#ffe0a0"), Vector3.ZERO, 0.3, 0.3, material(Color("#ffe0a0"), 0.3, 0.3, Color("#ffdf9b"), 2.0))
		add_box(root, Vector3(0, 1.6, 0.25), Vector3(1.25, 0.45, 1.45), base.darkened(0.05), Vector3.ZERO, 0.75, 0.3)
		if include_turret:
			add_cyl(root, Vector3(0, 1.98, 0.3), 0.38, 0.22, base.lightened(0.04), Vector3.ZERO, 0.7, 0.35, 0.28, 12)
			add_cyl(root, Vector3(0, 2.02, -0.35), 0.04, 1.25, dark, Vector3(deg_to_rad(90), 0, 0), 0.4, 0.7, 0.04, 10)
			add_box(root, Vector3(0, 2.05, -0.15), Vector3(0.22, 0.22, 0.55), base.darkened(0.05), Vector3.ZERO, 0.65, 0.3)
		add_cyl(root, Vector3(-0.62, 2.2, 1.0), 0.018, 1.7, Color("#121617"), Vector3.ZERO, 0.5, 0.5, 0.018, 6)
		add_box(root, Vector3(-0.3, 1.45, 1.35), Vector3(0.55, 0.08, 0.7), accent, Vector3.ZERO, 0.6, 0.0)
	return root


static func build_crate_model(team: int = -1, size: float = 1.2) -> Node3D:
	var root := Node3D.new()
	var body := Color("#3e4a40") if team <= 0 else Color("#5a4633")
	add_box(root, Vector3(0, size * 0.5, 0), Vector3(size, size * 0.78, size * 0.78), body, Vector3.ZERO, 0.86, 0.12)
	add_box(root, Vector3(0, size * 0.91, 0), Vector3(size * 1.03, size * 0.06, size * 0.81), body.darkened(0.12), Vector3.ZERO, 0.82, 0.12)
	add_box(root, Vector3(0, size * 0.5, -size * 0.395), Vector3(size * 0.18, size * 0.8, 0.03), body.darkened(0.2), Vector3.ZERO, 0.82, 0.15)
	add_box(root, Vector3(0, size * 0.5, size * 0.395), Vector3(size * 0.18, size * 0.8, 0.03), body.darkened(0.2), Vector3.ZERO, 0.82, 0.15)
	if team >= 0:
		add_box(root, Vector3(0, size * 0.67, -size * 0.4), Vector3(size * 0.45, size * 0.11, 0.015), GameData.TEAM_COLORS[team], Vector3.ZERO, 0.65, 0.0)
	return root
