class_name AnimeOceanVFX
extends Node3D
## Stylized Anime Cumulus Clouds, Island Shoreline Foam Rings & Ship Wake Spray VFX
## Project "Blue Planet" — Godot 4.3+ Floating-Origin Compatible

const MAX_CLOUD_CLUSTERS: int = 16
const MAX_WAKE_PUFFS: int = 24

@export var auto_animate: bool = true
@export var cloud_band_radius_m: float = 28_000.0
@export var cloud_altitude_m: float = 2_400.0
@export var wake_spawn_interval_sec: float = 0.14

var _cloud_holder: Node3D = null
var _foam_holder: Node3D = null
var _wake_holder: Node3D = null

var _cloud_clusters: Array[Dictionary] = []
var _shore_foam_rings: Dictionary = {} # island_id -> MeshInstance3D
var _wake_puffs: Array[Dictionary] = []

var _island_streamer_ref: Node = null
var _ship_ref: Node3D = null
var _wake_timer_sec: float = 0.0
var _foam_refresh_timer_sec: float = 0.0
var _cel_cloud_mat: ShaderMaterial = null
var _foam_mat: StandardMaterial3D = null


func _ready() -> void:
	name = "AnimeOceanVFX"
	_init_materials()
	_resolve_scene_refs()
	_create_holders()
	_spawn_anime_cumulus_clusters()
	_connect_floating_origin()
	call_deferred("_refresh_shoreline_foam_rings")


func _process(delta: float) -> void:
	if not auto_animate:
		return
	_animate_clouds(delta)
	_animate_shoreline_foam(delta)
	_update_ship_wake_spray(delta)
	_foam_refresh_timer_sec += delta
	if _foam_refresh_timer_sec >= 1.2:
		_foam_refresh_timer_sec = 0.0
		_refresh_shoreline_foam_rings()


func _init_materials() -> void:
	var cel_path: String = "res://shaders/anime_cel_material.gdshader"
	if ResourceLoader.exists(cel_path):
		var sh: Shader = load(cel_path) as Shader
		if sh != null:
			_cel_cloud_mat = ShaderMaterial.new()
			_cel_cloud_mat.shader = sh
			_cel_cloud_mat.set_shader_parameter("albedo_color", Color(0.99, 0.97, 0.92, 1.0))
			_cel_cloud_mat.set_shader_parameter("shadow_color", Color(0.68, 0.76, 0.94, 1.0))

	_foam_mat = StandardMaterial3D.new()
	_foam_mat.albedo_color = Color(0.96, 0.99, 1.0, 0.72)
	_foam_mat.roughness = 0.9
	_foam_mat.emission_enabled = true
	_foam_mat.emission = Color(0.82, 0.94, 1.0)
	_foam_mat.emission_energy_multiplier = 0.25
	_foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func _resolve_scene_refs() -> void:
	var parent: Node = get_parent()
	if parent != null:
		_island_streamer_ref = parent.get_node_or_null("IslandMeshStreamer")
		_ship_ref = parent.get_node_or_null("BuoyantShipVessel") as Node3D


func _create_holders() -> void:
	_cloud_holder = Node3D.new()
	_cloud_holder.name = "AnimeCumulusClusters"
	add_child(_cloud_holder)

	_foam_holder = Node3D.new()
	_foam_holder.name = "IslandShorelineFoamRings"
	add_child(_foam_holder)

	_wake_holder = Node3D.new()
	_wake_holder.name = "ShipWakeSprayPuffs"
	add_child(_wake_holder)


func _connect_floating_origin() -> void:
	var fo: Node = get_node_or_null("/root/FloatingOrigin")
	if fo != null and fo.has_signal("origin_rebased"):
		if not fo.origin_rebased.is_connected(_on_origin_rebased):
			fo.origin_rebased.connect(_on_origin_rebased)


func _on_origin_rebased(delta_local: Vector3) -> void:
	for puff in _wake_puffs:
		var node_p: Node3D = puff.get("node") as Node3D
		if is_instance_valid(node_p):
			node_p.position -= delta_local
	_refresh_shoreline_foam_rings()


func _get_local_up() -> Vector3:
	var fo: Node = get_node_or_null("/root/FloatingOrigin")
	if fo != null and fo.has_method("get_local_up_at_origin"):
		return fo.call("get_local_up_at_origin")
	return Vector3.UP


static func _basis_from_up(up_dir: Vector3) -> Basis:
	var y_axis: Vector3 = up_dir.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = ref.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


# ==============================================================================
# 1. BILLOWING ANIME CUMULUS CLOUD CLUSTERS
# ==============================================================================
func _spawn_anime_cumulus_clusters() -> void:
	var fallback_mat := StandardMaterial3D.new()
	fallback_mat.vertex_color_use_as_albedo = true
	fallback_mat.roughness = 0.95
	fallback_mat.emission_enabled = true
	fallback_mat.emission = Color(0.88, 0.90, 0.98)
	fallback_mat.emission_energy_multiplier = 0.14

	for i in range(MAX_CLOUD_CLUSTERS):
		var cluster := Node3D.new()
		cluster.name = "AnimeCumulus_%d" % i
		var puff_specs: Array[Array] = [
			[Vector3(0.0, 120.0, 0.0), 620.0],
			[Vector3(-420.0, 20.0, 110.0), 460.0],
			[Vector3(440.0, 10.0, -90.0), 480.0],
			[Vector3(120.0, -50.0, 380.0), 390.0]
		]
		for p_idx in range(puff_specs.size()):
			var spec: Array = puff_specs[p_idx]
			var mi := MeshInstance3D.new()
			mi.mesh = _build_cel_cloud_puff_mesh(float(spec[1]))
			mi.position = spec[0]
			mi.material_override = _cel_cloud_mat if _cel_cloud_mat != null else fallback_mat
			cluster.add_child(mi)

		_cloud_holder.add_child(cluster)
		_cloud_clusters.append({
			"node": cluster,
			"angle": (float(i) / float(MAX_CLOUD_CLUSTERS)) * TAU,
			"radius": cloud_band_radius_m * randf_range(0.45, 1.05),
			"alt_offset": cloud_altitude_m + randf_range(-450.0, 850.0),
			"drift_speed": randf_range(0.0025, 0.0065)
		})


func _build_cel_cloud_puff_mesh(rad: float) -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = rad
	sph.height = rad * 1.18
	sph.radial_segments = 14
	sph.rings = 8
	var arrays: Array = sph.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	cols.resize(verts.size())
	var cream_top := Color(1.0, 0.98, 0.93)
	var lavender_bottom := Color(0.68, 0.76, 0.95)
	for v_i in range(verts.size()):
		var t: float = clampf((verts[v_i].y / maxf(rad * 0.55, 1.0)) * 0.5 + 0.5, 0.0, 1.0)
		cols[v_i] = lavender_bottom.lerp(cream_top, 1.0 if t > 0.42 else 0.0)
	arrays[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


func _animate_clouds(delta: float) -> void:
	var up_dir: Vector3 = _get_local_up()
	var up_basis: Basis = _basis_from_up(up_dir)
	for c in _cloud_clusters:
		c["angle"] = float(c["angle"]) + float(c["drift_speed"]) * delta
		var a: float = float(c["angle"])
		var r: float = float(c["radius"])
		var node_c: Node3D = c["node"] as Node3D
		if is_instance_valid(node_c):
			node_c.position = (up_basis.x * cos(a) + up_basis.z * sin(a)) * r + up_dir * float(c["alt_offset"])
			node_c.basis = up_basis


# ==============================================================================
# 2. ISLAND SHORELINE FOAM RINGS
# ==============================================================================
func _refresh_shoreline_foam_rings() -> void:
	if _island_streamer_ref == null or not _island_streamer_ref.has_method("get_streamed_island_ids"):
		return
	var streamed_ids: Array = _island_streamer_ref.call("get_streamed_island_ids")
	var desired: Dictionary = {}
	for id_val in streamed_ids:
		var island_id: String = str(id_val)
		var island_node: Node3D = _island_streamer_ref.get_node_or_null("Island_" + island_id) as Node3D
		if island_node != null:
			desired[island_id] = island_node

	# Remove stale shoreline rings
	var stale: Array[String] = []
	for k in _shore_foam_rings.keys():
		if not desired.has(k):
			stale.append(k)
	for s_id in stale:
		var m: Node = _shore_foam_rings[s_id]
		if is_instance_valid(m):
			m.queue_free()
		_shore_foam_rings.erase(s_id)

	# Add/update rings for streamed islands
	for island_id in desired.keys():
		var island_node: Node3D = desired[island_id]
		if not _shore_foam_rings.has(island_id):
			var ring_mi := MeshInstance3D.new()
			ring_mi.name = "ShoreFoam_" + island_id
			var torus := TorusMesh.new()
			torus.inner_radius = 410.0
			torus.outer_radius = 455.0
			torus.rings = 32
			torus.ring_segments = 8
			ring_mi.mesh = torus
			ring_mi.material_override = _foam_mat
			_foam_holder.add_child(ring_mi)
			_shore_foam_rings[island_id] = ring_mi
		var r_node: Node3D = _shore_foam_rings[island_id]
		if is_instance_valid(r_node):
			r_node.position = island_node.position
			r_node.basis = island_node.basis


func _animate_shoreline_foam(_delta: float) -> void:
	var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.0025) * 0.035
	for k in _shore_foam_rings.keys():
		var r_node: Node3D = _shore_foam_rings[k]
		if is_instance_valid(r_node):
			r_node.scale = Vector3(pulse, 0.35, pulse)


# ==============================================================================
# 3. SHIP WAKE SPRAY PUFFS BEHIND BUOYANTSHIPVESSEL
# ==============================================================================
func _update_ship_wake_spray(delta: float) -> void:
	var up_dir: Vector3 = _get_local_up()
	for idx in range(_wake_puffs.size() - 1, -1, -1):
		var p: Dictionary = _wake_puffs[idx]
		p["age"] = float(p["age"]) + delta
		var node_p: MeshInstance3D = p["node"] as MeshInstance3D
		if not is_instance_valid(node_p) or float(p["age"]) >= float(p["max_age"]):
			if is_instance_valid(node_p):
				node_p.queue_free()
			_wake_puffs.remove_at(idx)
			continue
		var frac: float = float(p["age"]) / float(p["max_age"])
		node_p.scale = Vector3.ONE * lerpf(1.0, 3.2, frac)
		node_p.position += up_dir * (1.8 * delta)

	if _ship_ref == null or not is_instance_valid(_ship_ref):
		return

	var speed_sq: float = 0.0
	if _ship_ref is RigidBody3D:
		speed_sq = (_ship_ref as RigidBody3D).linear_velocity.length_squared()
	elif "linear_velocity" in _ship_ref:
		var lv: Variant = _ship_ref.get("linear_velocity")
		if lv is Vector3:
			speed_sq = (lv as Vector3).length_squared()

	if speed_sq < 4.0:
		return

	_wake_timer_sec += delta
	if _wake_timer_sec >= wake_spawn_interval_sec and _wake_puffs.size() < MAX_WAKE_PUFFS:
		_wake_timer_sec = 0.0
		var stern_offset: Vector3 = -_ship_ref.global_transform.basis.z * 14.0
		for side in [-2.8, 2.8]:
			var puff := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 1.6
			sph.height = 1.8
			sph.radial_segments = 8
			sph.rings = 5
			puff.mesh = sph
			puff.material_override = _foam_mat
			puff.position = _ship_ref.position + stern_offset + _ship_ref.global_transform.basis.x * side
			_wake_holder.add_child(puff)
			_wake_puffs.append({
				"node": puff,
				"age": 0.0,
				"max_age": 1.6
			})
