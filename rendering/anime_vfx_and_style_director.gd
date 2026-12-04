class_name AnimeVFXAndStyleDirector
extends Node3D
## Global Anime Ink-Outline Post-Process & Combat / Haki / Devil Fruit VFX Director
## Project "Blue Planet" — Godot 4.3+
##
## - Attaches the full-screen Sobel ink-outline `QuadMesh` (`anime_ink_outline_post.gdshader`)
##   to the active `Camera3D` (guarded safely in headless mode).
## - Spawns animated 3D anime VFX for Conqueror's Haki lightning rings, Mera Mera flame bursts,
##   Ope Ope ROOM domes, Gura Gura air-shatter quake discs, and Coup de Burst / sailing wind streaks.

const OUTLINE_SHADER_PATH: String = "res://shaders/anime_ink_outline_post.gdshader"

@export var enable_ink_outlines: bool = true
@export var enable_sailing_wind_streaks: bool = true

var _outline_quad: MeshInstance3D = null
var _attached_camera: Camera3D = null
var _active_vfx: Array[Dictionary] = []
var _wind_streak_accum_sec: float = 0.0

func _ready() -> void:
	name = "AnimeVFXAndStyleDirector"
	call_deferred("_initialize_post_process_and_signals")

func _initialize_post_process_and_signals() -> void:
	if enable_ink_outlines and not _is_headless():
		_attach_ink_outline_to_active_camera()
	_connect_combat_and_ship_signals()

static func _is_headless() -> bool:
	return OS.has_feature("headless") or DisplayServer.get_name().to_lower() == "headless"

func _attach_ink_outline_to_active_camera() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null or cam == _attached_camera:
		return
	if not ResourceLoader.exists(OUTLINE_SHADER_PATH):
		return
	var sh: Variant = load(OUTLINE_SHADER_PATH)
	if not (sh is Shader):
		return

	if is_instance_valid(_outline_quad):
		_outline_quad.queue_free()

	_outline_quad = MeshInstance3D.new()
	_outline_quad.name = "AnimeSobelOutlineQuad"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	qm.flip_faces = true
	_outline_quad.mesh = qm
	_outline_quad.extra_cull_margin = 16_384.0
	_outline_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := ShaderMaterial.new()
	mat.shader = sh as Shader
	_outline_quad.material_override = mat
	cam.add_child(_outline_quad)
	_attached_camera = cam

func _connect_combat_and_ship_signals() -> void:
	var p: Node = get_parent()
	if p == null:
		return

	var combat: Node = p.get_node_or_null("CombatAndDevilFruitSystem")
	if combat != null:
		if combat.has_signal("ability_triggered"):
			combat.connect("ability_triggered", _on_ability_triggered)
		if combat.has_signal("haki_pulse_emitted"):
			combat.connect("haki_pulse_emitted", _on_haki_pulse_emitted)
		if combat.has_signal("haki_state_updated"):
			combat.connect("haki_state_updated", _on_haki_pulse_emitted)

	var player: Node = p.get_node_or_null("SphericalPlayer")
	if player != null and player.has_signal("haki_state_changed"):
		player.connect("haki_state_changed", _on_player_haki_toggled)

	var ship: Node = p.get_node_or_null("BuoyantShipVessel")
	if ship != null and ship.has_signal("coup_de_burst_fired"):
		ship.connect("coup_de_burst_fired", _on_coup_de_burst_fired)

# ==============================================================================
# 1. RUNTIME VFX ANIMATION & WIND STREAKS
# ==============================================================================
func _process(delta: float) -> void:
	if enable_ink_outlines and not _is_headless() and not is_instance_valid(_attached_camera):
		_attach_ink_outline_to_active_camera()

	_update_active_vfx(delta)

	if enable_sailing_wind_streaks:
		_wind_streak_accum_sec += delta
		if _wind_streak_accum_sec >= 0.14:
			_wind_streak_accum_sec = 0.0
			_check_high_speed_ship_wind_streaks()

func _update_active_vfx(delta: float) -> void:
	var idx: int = _active_vfx.size() - 1
	while idx >= 0:
		var entry: Dictionary = _active_vfx[idx]
		var node: Node3D = entry.get("node") as Node3D
		var t: float = float(entry.get("elapsed", 0.0)) + delta
		var dur: float = float(entry.get("duration", 1.0))

		if not is_instance_valid(node) or t >= dur:
			if is_instance_valid(node):
				node.queue_free()
			_active_vfx.remove_at(idx)
			idx -= 1
			continue

		entry["elapsed"] = t
		var progress: float = clampf(t / maxf(dur, 0.01), 0.0, 1.0)
		var kind: String = str(entry.get("kind", "ring"))

		match kind:
			"expand_ring", "quake_disc":
				var start_s: float = float(entry.get("start_scale", 1.0))
				var end_s: float = float(entry.get("end_scale", 25.0))
				var sc: float = lerpf(start_s, end_s, 1.0 - pow(1.0 - progress, 2.0))
				node.scale = Vector3(sc, 1.0, sc)
				node.rotate_y(delta * 4.0)
			"flame_burst":
				var sc_f: float = lerpf(1.0, float(entry.get("end_scale", 12.0)), progress)
				node.scale = Vector3.ONE * sc_f
				node.position += (entry.get("vel", Vector3.ZERO) as Vector3) * delta
			"room_dome":
				var pulse: float = 1.0 + sin(t * 4.0) * 0.025
				node.scale = Vector3.ONE * float(entry.get("radius", 38.0)) * pulse
			"wind_streak":
				node.position += (entry.get("vel", Vector3.ZERO) as Vector3) * delta

		var mat: StandardMaterial3D = entry.get("mat") as StandardMaterial3D
		if mat != null:
			var base_alpha: float = float(entry.get("base_alpha", 0.85))
			mat.albedo_color.a = base_alpha * (1.0 - progress if kind != "room_dome" else (0.35 if progress < 0.85 else (1.0 - progress) * 2.0))

		idx -= 1

func _check_high_speed_ship_wind_streaks() -> void:
	var p: Node = get_parent()
	if p == null:
		return
	var ship: Node3D = p.get_node_or_null("BuoyantShipVessel") as Node3D
	if ship is RigidBody3D:
		var vel: Vector3 = (ship as RigidBody3D).linear_velocity
		if vel.length() > 14.0:
			spawn_wind_streak(ship.global_position, vel)

# ==============================================================================
# 2. SIGNAL HANDLERS & PROCEDURAL 3D ANIME VFX SPAWNERS
# ==============================================================================
func _on_haki_pulse_emitted(haki_branch: String, _tier: int, radius_m: float) -> void:
	var p: Node = get_parent()
	var player: Node3D = p.get_node_or_null("SphericalPlayer") as Node3D if p != null else null
	var origin: Vector3 = player.global_position if player != null else Vector3.ZERO
	if haki_branch == "conqueror":
		spawn_conqueror_lightning_ring(origin, radius_m)
	else:
		spawn_conqueror_lightning_ring(origin, minf(radius_m, 14.0), Color(0.95, 0.78, 0.22, 0.85))

func _on_player_haki_toggled(obs: bool, _arm: bool, _conq: bool) -> void:
	if obs:
		_on_haki_pulse_emitted("observation", 1, 12.0)

func _on_ability_triggered(ability_id: String, origin_pos: Vector3, _power: float, metadata: Dictionary) -> void:
	match ability_id:
		"haoshoku_burst":
			spawn_conqueror_lightning_ring(origin_pos, 48.0)
		"hiken_wave", "entei_nova":
			spawn_mera_flame_burst(origin_pos, 18.0 if ability_id == "hiken_wave" else 34.0)
		"room_dome":
			spawn_ope_room_dome(origin_pos, float(metadata.get("room_radius_m", 38.0)))
		"kaishin_seaquake", "kabutowari_crush":
			spawn_gura_quake_disc(origin_pos, 55.0 if ability_id == "kaishin_seaquake" else 18.0)
		"pistol_dash", "light_blink":
			spawn_wind_streak(origin_pos, Vector3(0.0, 0.0, -35.0))

func _on_coup_de_burst_fired(_cola_remaining: int, launch_origin: Vector3) -> void:
	spawn_gura_quake_disc(launch_origin, 28.0, Color(0.85, 0.96, 1.0, 0.9))
	for i in range(6):
		spawn_wind_streak(launch_origin + Vector3(randf_range(-5.0, 5.0), randf_range(0.0, 6.0), randf_range(-5.0, 5.0)), Vector3(0.0, -18.0, 28.0))

func spawn_conqueror_lightning_ring(origin: Vector3, max_radius: float = 42.0, col: Color = Color(0.92, 0.08, 0.14, 0.92)) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	mi.mesh = torus
	var mat := _make_vfx_mat(col, col * 1.4)
	mi.material_override = mat
	mi.position = origin + _get_up() * 0.6
	mi.basis = _basis_from_up(_get_up())
	add_child(mi)
	_active_vfx.append({"node": mi, "mat": mat, "kind": "expand_ring", "elapsed": 0.0, "duration": 0.95, "start_scale": 1.0, "end_scale": max_radius, "base_alpha": col.a})

func spawn_mera_flame_burst(origin: Vector3, max_scale: float = 18.0) -> void:
	var up: Vector3 = _get_up()
	for i in range(4):
		var mi := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.8
		sph.height = 1.6
		mi.mesh = sph
		var col := Color(1.0, 0.42 + float(i) * 0.12, 0.06, 0.88)
		var mat := _make_vfx_mat(col, Color(1.0, 0.55, 0.1) * 1.8)
		mi.material_override = mat
		mi.position = origin + up * (1.2 + float(i) * 0.8)
		add_child(mi)
		_active_vfx.append({"node": mi, "mat": mat, "kind": "flame_burst", "elapsed": 0.0, "duration": 0.85, "end_scale": max_scale * (0.5 + float(i) * 0.2), "vel": up * (6.0 + float(i) * 3.0), "base_alpha": 0.88})

func spawn_ope_room_dome(origin: Vector3, radius_m: float = 38.0) -> void:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 32
	sph.rings = 16
	mi.mesh = sph
	var col := Color(0.18, 0.86, 1.0, 0.28)
	var mat := _make_vfx_mat(col, Color(0.25, 0.92, 1.0) * 1.2)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position = origin
	mi.scale = Vector3.ONE * radius_m
	add_child(mi)
	_active_vfx.append({"node": mi, "mat": mat, "kind": "room_dome", "elapsed": 0.0, "duration": 18.0, "radius": radius_m, "base_alpha": 0.28})

func spawn_gura_quake_disc(origin: Vector3, max_radius: float = 50.0, col: Color = Color(0.95, 0.98, 1.0, 0.85)) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.25
	mi.mesh = cyl
	var mat := _make_vfx_mat(col, col * 1.5)
	mi.material_override = mat
	mi.position = origin + _get_up() * 1.0
	mi.basis = _basis_from_up(_get_up())
	add_child(mi)
	_active_vfx.append({"node": mi, "mat": mat, "kind": "quake_disc", "elapsed": 0.0, "duration": 0.75, "start_scale": 1.2, "end_scale": max_radius, "base_alpha": col.a})

func spawn_wind_streak(origin: Vector3, vessel_vel: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.16, 0.16, 8.5)
	mi.mesh = box
	var mat := _make_vfx_mat(Color(0.94, 0.98, 1.0, 0.72), Color(0.85, 0.95, 1.0))
	mi.material_override = mat
	var up: Vector3 = _get_up()
	mi.position = origin + up * randf_range(1.2, 5.5) + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0))
	if vessel_vel.length_squared() > 0.1:
		mi.look_at(mi.position + vessel_vel.normalized(), up)
	add_child(mi)
	_active_vfx.append({"node": mi, "mat": mat, "kind": "wind_streak", "elapsed": 0.0, "duration": 0.55, "vel": -vessel_vel * 0.45, "base_alpha": 0.72})

func _get_up() -> Vector3:
	var fo: Node = get_node_or_null("/root/FloatingOrigin")
	if fo != null and fo.has_method("get_local_up_at_origin"):
		return (fo.call("get_local_up_at_origin") as Vector3).normalized()
	return Vector3.UP

static func _basis_from_up(up_dir: Vector3) -> Basis:
	var y_axis: Vector3 = up_dir.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = ref.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).orthonormalized()

static func _make_vfx_mat(col: Color, emission_col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = emission_col
	return m
