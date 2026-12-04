class_name AnimeCharacterAndShipStylizer
extends Node3D
## Stylized Anime Character & Pirate Ship Visual Enhancer (Godot 4.3+, precision=double).
##
## Finds SphericalPlayer and BuoyantShipVessel (deferred on _ready) and upgrades their
## procedural visuals with 3-band anime cel-shaded styling (anime_cel_material.gdshader
## with StandardMaterial3D fallback), articulated limb swing, fluttering scarf, and
## Going Caravel pirate ship trim, striped mainsail, Jolly Roger pennant, and lantern.

const CEL_SHADER_PATH: String = "res://shaders/anime_cel_material.gdshader"

var _player: Node3D = null
var _ship: Node3D = null
var _cel_shader: Shader = null

var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _scarf_segments: Array[Node3D] = []
var _pennant_segments: Array[Node3D] = []
var _anim_time: float = 0.0
var _stylized_player: bool = false
var _stylized_ship: bool = false


func _ready() -> void:
	if ResourceLoader.exists(CEL_SHADER_PATH):
		_cel_shader = load(CEL_SHADER_PATH) as Shader
	call_deferred("_apply_anime_stylization")


func _process(delta: float) -> void:
	_anim_time += delta
	if not _stylized_player or not _stylized_ship:
		_apply_anime_stylization()

	_animate_explorer(delta)
	_animate_ship_pennant()


func _apply_anime_stylization() -> void:
	if not _stylized_player:
		_player = _find_node_by_class("SphericalPlayer") as Node3D
		if _player != null:
			_build_anime_explorer(_player)
			_stylized_player = true

	if not _stylized_ship:
		_ship = _find_node_by_class("BuoyantShipVessel") as Node3D
		if _ship != null:
			_build_going_caravel_stylization(_ship)
			_stylized_ship = true


func _find_node_by_class(target_class: String) -> Node:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return null
	var stack: Array[Node] = [tree.root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var scr: Variant = cur.get_script()
		if scr is Script and scr.get_global_name() == target_class:
			return cur
		for child: Node in cur.get_children():
			stack.append(child)
	return null


func _make_cel_material(albedo: Color, emission_strength: float = 0.0) -> Material:
	if _cel_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _cel_shader
		sm.set_shader_parameter("albedo_color", albedo)
		return sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = 0.65
	if emission_strength > 0.0:
		mat.emission_enabled = true
		mat.emission = albedo
		mat.emission_energy_multiplier = emission_strength
	return mat


func _add_part(parent: Node3D, part_name: String, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


# ------------------------------------------------------------------------------
# 2.0 m Anime Explorer
# ------------------------------------------------------------------------------

func _build_anime_explorer(player_node: Node3D) -> void:
	if player_node.get_node_or_null("AnimeExplorerRig") != null:
		return

	var rig := Node3D.new()
	rig.name = "AnimeExplorerRig"
	player_node.add_child(rig)

	var mat_skin := _make_cel_material(Color(0.96, 0.78, 0.64))
	var mat_vest := _make_cel_material(Color(0.88, 0.14, 0.16))
	var mat_shorts := _make_cel_material(Color(0.16, 0.34, 0.78))
	var mat_straw := _make_cel_material(Color(0.95, 0.80, 0.30))
	var mat_gold := _make_cel_material(Color(0.98, 0.82, 0.20))

	# Torso (red captain vest)
	var vest_mesh := BoxMesh.new()
	vest_mesh.size = Vector3(0.48, 0.56, 0.28)
	_add_part(rig, "RedCaptainVest", vest_mesh, Vector3(0.0, 1.18, 0.0), mat_vest)

	# Head & Straw Hat with Crimson Ribbon Band
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.20
	head_mesh.height = 0.40
	_add_part(rig, "ExplorerHead", head_mesh, Vector3(0.0, 1.66, 0.0), mat_skin)

	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius = 0.40
	brim_mesh.bottom_radius = 0.42
	brim_mesh.height = 0.04
	_add_part(rig, "StrawHatBrim", brim_mesh, Vector3(0.0, 1.82, 0.0), mat_straw)

	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.20
	crown_mesh.bottom_radius = 0.22
	crown_mesh.height = 0.16
	_add_part(rig, "StrawHatCrown", crown_mesh, Vector3(0.0, 1.91, 0.0), mat_straw)

	var ribbon_mesh := CylinderMesh.new()
	ribbon_mesh.top_radius = 0.225
	ribbon_mesh.bottom_radius = 0.225
	ribbon_mesh.height = 0.05
	_add_part(rig, "StrawHatRibbon", ribbon_mesh, Vector3(0.0, 1.85, 0.0), mat_vest)

	# Articulated Arms
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.08
	arm_mesh.height = 0.54
	_arm_l = _create_limb_pivot(rig, "ArmPivotL", Vector3(-0.32, 1.40, 0.0), arm_mesh, Vector3(0.0, -0.24, 0.0), mat_skin)
	_arm_r = _create_limb_pivot(rig, "ArmPivotR", Vector3(0.32, 1.40, 0.0), arm_mesh, Vector3(0.0, -0.24, 0.0), mat_skin)

	# Articulated Legs (blue shorts + lower leg)
	var short_mesh := CylinderMesh.new()
	short_mesh.top_radius = 0.12
	short_mesh.bottom_radius = 0.11
	short_mesh.height = 0.36
	var calf_mesh := CapsuleMesh.new()
	calf_mesh.radius = 0.08
	calf_mesh.height = 0.42

	_leg_l = _create_limb_pivot(rig, "LegPivotL", Vector3(-0.13, 0.86, 0.0), short_mesh, Vector3(0.0, -0.18, 0.0), mat_shorts)
	_add_part(_leg_l, "CalfL", calf_mesh, Vector3(0.0, -0.52, 0.0), mat_skin)

	_leg_r = _create_limb_pivot(rig, "LegPivotR", Vector3(0.13, 0.86, 0.0), short_mesh, Vector3(0.0, -0.18, 0.0), mat_shorts)
	_add_part(_leg_r, "CalfR", calf_mesh, Vector3(0.0, -0.52, 0.0), mat_skin)

	# Fluttering Scarf Strip
	_scarf_segments.clear()
	var scarf_mesh := BoxMesh.new()
	scarf_mesh.size = Vector3(0.16, 0.04, 0.32)
	var prev_parent: Node3D = rig
	for i: int in range(3):
		var seg_pivot := Node3D.new()
		seg_pivot.name = "ScarfSeg_%d" % i
		seg_pivot.position = Vector3(0.0, 1.44, 0.16) if i == 0 else Vector3(0.0, -0.02, 0.28)
		prev_parent.add_child(seg_pivot)
		_add_part(seg_pivot, "ScarfCloth_%d" % i, scarf_mesh, Vector3(0.0, 0.0, 0.14), mat_gold if i == 2 else mat_vest)
		_scarf_segments.append(seg_pivot)
		prev_parent = seg_pivot


func _create_limb_pivot(parent: Node3D, pivot_name: String, pivot_pos: Vector3, mesh: Mesh, offset: Vector3, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = pivot_pos
	parent.add_child(pivot)
	_add_part(pivot, pivot_name + "_Mesh", mesh, offset, mat)
	return pivot


func _animate_explorer(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var speed: float = 0.0
	if "velocity" in _player:
		var vel: Vector3 = _player.get("velocity")
		speed = vel.length()

	var swing_amp: float = clampf(speed * 0.08, 0.0, 0.72)
	var stride_freq: float = 8.5 if speed > 0.5 else 2.0
	var phase: float = _anim_time * stride_freq
	var swing: float = sin(phase) * swing_amp

	if _arm_l != null:
		_arm_l.rotation.x = swing
	if _arm_r != null:
		_arm_r.rotation.x = -swing
	if _leg_l != null:
		_leg_l.rotation.x = -swing * 1.15
	if _leg_r != null:
		_leg_r.rotation.x = swing * 1.15

	for i: int in range(_scarf_segments.size()):
		var seg: Node3D = _scarf_segments[i]
		if is_instance_valid(seg):
			seg.rotation.x = -0.25 + sin(_anim_time * 6.0 - float(i) * 0.9) * (0.12 + swing_amp * 0.25)


# ------------------------------------------------------------------------------
# Going Caravel Pirate Ship Stylization
# ------------------------------------------------------------------------------

func _build_going_caravel_stylization(ship_node: Node3D) -> void:
	if ship_node.get_node_or_null("GoingCaravelStyle") != null:
		return

	var style_root := Node3D.new()
	style_root.name = "GoingCaravelStyle"
	ship_node.add_child(style_root)

	var mat_trim := _make_cel_material(Color(0.62, 0.36, 0.16))
	var mat_gold := _make_cel_material(Color(0.98, 0.80, 0.22), 0.15)
	var mat_sail_white := _make_cel_material(Color(0.98, 0.96, 0.90))
	var mat_sail_red := _make_cel_material(Color(0.86, 0.18, 0.18))

	# Warm cel-shaded gunwale planking trim
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.35, 0.45, 20.0)
	_add_part(style_root, "PortTimberTrim", rail_mesh, Vector3(-3.8, 2.2, 0.0), mat_trim)
	_add_part(style_root, "StarboardTimberTrim", rail_mesh, Vector3(3.8, 2.2, 0.0), mat_trim)

	# Gilded bowsprit ornament & figurehead finial
	var sprit_mesh := CylinderMesh.new()
	sprit_mesh.top_radius = 0.14
	sprit_mesh.bottom_radius = 0.24
	sprit_mesh.height = 6.5
	var sprit: MeshInstance3D = _add_part(style_root, "GildedBowsprit", sprit_mesh, Vector3(0.0, 2.8, -12.5), mat_gold)
	sprit.rotation.x = deg_to_rad(70.0)

	var finial_mesh := SphereMesh.new()
	finial_mesh.radius = 0.72
	finial_mesh.height = 1.44
	_add_part(style_root, "CaravelFigureheadFinial", finial_mesh, Vector3(0.0, 3.8, -15.4), mat_gold)

	# Billowing striped mainsail
	var sail_base := BoxMesh.new()
	sail_base.size = Vector3(9.6, 8.2, 0.30)
	_add_part(style_root, "StripedMainsail", sail_base, Vector3(0.0, 9.8, -1.2), mat_sail_white)
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(9.65, 1.4, 0.34)
	_add_part(style_root, "MainsailStripeTop", stripe_mesh, Vector3(0.0, 12.2, -1.2), mat_sail_red)
	_add_part(style_root, "MainsailStripeBot", stripe_mesh, Vector3(0.0, 7.4, -1.2), mat_sail_red)

	# Animated flapping red-and-gold Jolly Roger masthead pennant
	_pennant_segments.clear()
	var pen_mesh := BoxMesh.new()
	pen_mesh.size = Vector3(0.10, 0.85, 1.4)
	var pen_parent: Node3D = style_root
	for i: int in range(3):
		var p_piv := Node3D.new()
		p_piv.name = "PennantSeg_%d" % i
		p_piv.position = Vector3(0.0, 16.5, -1.0) if i == 0 else Vector3(0.0, 0.0, 1.35)
		pen_parent.add_child(p_piv)
		_add_part(p_piv, "PennantCloth_%d" % i, pen_mesh, Vector3(0.0, 0.0, 0.7), mat_gold if i == 1 else mat_sail_red)
		_pennant_segments.append(p_piv)
		pen_parent = p_piv

	# Glowing stern cabin lantern
	var lantern_housing := SphereMesh.new()
	lantern_housing.radius = 0.42
	lantern_housing.height = 0.84
	_add_part(style_root, "SternLanternGlobe", lantern_housing, Vector3(0.0, 4.2, 10.2), _make_cel_material(Color(1.0, 0.84, 0.38), 1.8))

	var stern_light := OmniLight3D.new()
	stern_light.name = "SternCabinLanternLight"
	stern_light.position = Vector3(0.0, 4.2, 10.8)
	stern_light.light_color = Color(1.0, 0.78, 0.36)
	stern_light.light_energy = 2.6
	stern_light.omni_range = 22.0
	style_root.add_child(stern_light)


func _animate_ship_pennant() -> void:
	for i: int in range(_pennant_segments.size()):
		var seg: Node3D = _pennant_segments[i]
		if is_instance_valid(seg):
			seg.rotation.y = sin(_anim_time * 5.5 - float(i) * 0.85) * 0.24
