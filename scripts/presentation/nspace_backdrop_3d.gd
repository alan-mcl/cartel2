extends Node3D
class_name NspaceBackdrop3D

const Ascidian := preload("res://scripts/presentation/ascidian.gd")
const FluxLightningPulse := preload("res://scripts/presentation/flux_lightning_pulse.gd")
const NspaceField := preload("res://scripts/presentation/nspace_field.gd")

var _field: NspaceField = null
var _height_scale: float = 600.0
var _camera_z: float = 2500.0

var _camera: Camera3D
var _fold_root: Node3D
var _topo_mesh_instance: MeshInstance3D
var _edge_mesh_instance: MeshInstance3D
var _portal_root: Node3D
var _portal_core: MeshInstance3D
var _portal_halo: MeshInstance3D
var _portal_splash: MeshInstance3D
var _portal_light: OmniLight3D
var _ascidian_root: Node3D
var _ascidian_instances: Array = []

var _topo_material: StandardMaterial3D
var _edge_material: StandardMaterial3D
var _portal_core_material: StandardMaterial3D
var _portal_halo_material: StandardMaterial3D
var _portal_splash_material: StandardMaterial3D
var _ascidian_material: StandardMaterial3D
var _ascidian_mesh_timer: float = 0.0
var _flux_strobe_active: bool = false
var _flux_lightning_topo: FluxLightningPulse = FluxLightningPulse.new()
var _flux_lightning_edge: FluxLightningPulse = FluxLightningPulse.new()
var _base_topo_albedo: Color = Color.WHITE
var _base_edge_albedo: Color = Color.WHITE
var _portal_pulse_phase: float = 0.0
var _portal_drift_phase: float = 0.0
var _portal_halo_rebuild_timer: float = 0.0
var _portal_surface_z: float = 0.0
var _portal_lift: float = 72.0
var _portal_radius: float = 0.0
var _portal_idle_pulse: float = 0.0
var _portal_flux_flash: float = 0.0
var _portal_palette: Dictionary = {}

const PORTAL_PULSE_PERIOD := 4.0
const PORTAL_DRIFT_PERIOD := 7.2
const PORTAL_HALO_REBUILD_SEC := 0.08
const PORTAL_HALO_SEGMENTS := 28
const PORTAL_CORE_COLOR := Color(0.02, 0.02, 0.03, 1.0)
## Float above the host face; stay well below the orthographic camera.
const PORTAL_LIFT_ABOVE_SURFACE := 72.0


func configure(field: NspaceField, height_scale: float) -> void:
	_field = field
	_height_scale = height_scale
	_flux_lightning_topo.reset(90210)
	_flux_lightning_edge.reset(90211)
	_portal_pulse_phase = randf_range(0.0, TAU)
	_portal_drift_phase = randf_range(0.0, TAU)
	_setup_camera()
	_setup_materials()
	_setup_mesh_instances()


func _setup_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "BackdropCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 10.0
	_camera.far = 8000.0
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.current = true
	add_child(_camera)


func _setup_materials() -> void:
	_topo_material = StandardMaterial3D.new()
	_topo_material.vertex_color_use_as_albedo = true
	_topo_material.albedo_color = Color.WHITE
	_topo_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_topo_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_topo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_edge_material = StandardMaterial3D.new()
	_edge_material.vertex_color_use_as_albedo = true
	_edge_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_portal_core_material = StandardMaterial3D.new()
	_portal_core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_portal_core_material.cull_mode = BaseMaterial3D.CULL_BACK
	_portal_core_material.albedo_color = PORTAL_CORE_COLOR

	# Vertex-coloured irregular membrane (alpha, not additive — avoids washout).
	_portal_halo_material = StandardMaterial3D.new()
	_portal_halo_material.vertex_color_use_as_albedo = true
	_portal_halo_material.albedo_color = Color.WHITE
	_portal_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_portal_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_portal_halo_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	_portal_splash_material = StandardMaterial3D.new()
	_portal_splash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_portal_splash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_portal_splash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_portal_splash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_portal_splash_material.albedo_color = Color(0.95, 0.55, 0.25, 0.35)

	_ascidian_material = StandardMaterial3D.new()
	_ascidian_material.vertex_color_use_as_albedo = true
	_ascidian_material.albedo_color = Color.WHITE
	_ascidian_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ascidian_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ascidian_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _setup_mesh_instances() -> void:
	_fold_root = Node3D.new()
	_fold_root.name = "FoldRoot"
	add_child(_fold_root)

	_topo_mesh_instance = MeshInstance3D.new()
	_topo_mesh_instance.name = "TopoMesh"
	_topo_mesh_instance.material_override = _topo_material
	_topo_mesh_instance.sorting_offset = 0.0
	_fold_root.add_child(_topo_mesh_instance)

	_edge_mesh_instance = MeshInstance3D.new()
	_edge_mesh_instance.name = "EdgeMesh"
	_edge_mesh_instance.material_override = _edge_material
	_edge_mesh_instance.sorting_offset = 0.5
	_fold_root.add_child(_edge_mesh_instance)

	_portal_splash = MeshInstance3D.new()
	_portal_splash.name = "PortalSplash"
	_portal_splash.material_override = _portal_splash_material
	_portal_splash.sorting_offset = 0.75
	_fold_root.add_child(_portal_splash)

	_portal_root = Node3D.new()
	_portal_root.name = "PortalRoot"
	_fold_root.add_child(_portal_root)

	_portal_halo = MeshInstance3D.new()
	_portal_halo.name = "PortalHalo"
	_portal_halo.material_override = _portal_halo_material
	_portal_halo.sorting_offset = 1.0
	_portal_root.add_child(_portal_halo)

	_portal_core = MeshInstance3D.new()
	_portal_core.name = "PortalCore"
	_portal_core.material_override = _portal_core_material
	_portal_core.sorting_offset = 1.2
	_portal_root.add_child(_portal_core)

	_portal_light = OmniLight3D.new()
	_portal_light.name = "PortalLight"
	_portal_light.light_color = Color(1.0, 0.62, 0.28)
	_portal_light.light_energy = 2.4
	_portal_light.omni_range = 520.0
	_portal_light.omni_attenuation = 1.35
	_portal_light.shadow_enabled = false
	_portal_root.add_child(_portal_light)

	_ascidian_root = Node3D.new()
	_ascidian_root.name = "Ascidians"
	add_child(_ascidian_root)


func set_fold_transform(pivot: Vector2, angle_rad: float) -> void:
	if _fold_root == null:
		return
	if absf(angle_rad) < 0.0001:
		_fold_root.transform = Transform3D.IDENTITY
		return
	var pivot3 := Vector3(pivot.x, -pivot.y, 0.0)
	var basis := Basis(Vector3(0.0, 0.0, 1.0), -angle_rad)
	var origin := pivot3 - basis * pivot3
	_fold_root.transform = Transform3D(basis, origin)


func clear_fold_transform() -> void:
	if _fold_root != null:
		_fold_root.transform = Transform3D.IDENTITY


func sync_camera_from_2d(camera: Camera2D, viewport_size: Vector2, view_center: Vector2) -> void:
	if _camera == null or camera == null:
		return

	# Default Camera3D orientation looks down world -Z; keep identity rotation so
	# 2D world XY maps to 3D XY (with Y flipped at vertex mapping time).
	_camera.position = Vector3(view_center.x, -view_center.y, _camera_z)
	_camera.basis = Basis.IDENTITY

	var visible_height := viewport_size.y / maxf(camera.zoom.y, 0.001)
	_camera.size = visible_height * 0.5


func rebuild_static() -> void:
	if _field == null:
		return

	_topo_mesh_instance.mesh = _build_topo_mesh()
	_edge_mesh_instance.mesh = _build_edge_mesh()
	_sync_portal_placement()
	_apply_portal_pulse_visuals()


func update_portal(delta: float, palette: Dictionary) -> void:
	if _field == null or _portal_root == null:
		return
	_portal_palette = palette
	if delta > 0.0:
		_portal_pulse_phase = fmod(_portal_pulse_phase + delta * TAU / PORTAL_PULSE_PERIOD, TAU)
		_portal_drift_phase = fmod(_portal_drift_phase + delta * TAU / PORTAL_DRIFT_PERIOD, TAU)
	_portal_idle_pulse = 0.5 + 0.5 * sin(_portal_pulse_phase)
	_portal_halo_rebuild_timer -= delta
	if _portal_halo_rebuild_timer <= 0.0:
		_portal_halo_rebuild_timer = PORTAL_HALO_REBUILD_SEC
		_rebuild_portal_halo_mesh()
	_apply_portal_pulse_visuals(palette)


func update_flux_strobe(delta: float, active: bool, palette: Dictionary) -> void:
	_flux_strobe_active = active
	_portal_palette = palette
	if not active:
		_flux_lightning_topo.reset(90210)
		_flux_lightning_edge.reset(90211)
		_portal_flux_flash = 0.0
		if _topo_material != null:
			_topo_material.albedo_color = _base_topo_albedo
		if _edge_material != null:
			_edge_material.albedo_color = _base_edge_albedo
		_apply_portal_pulse_visuals(palette)
		return

	var flash_topo := _flux_lightning_topo.advance(delta)
	var flash_edge := _flux_lightning_edge.advance(delta)
	_portal_flux_flash = maxf(flash_topo, flash_edge * 0.85)

	var peak := _palette_color(palette, "peak", Color(0.49, 0.91, 1.0, 1.0))
	var trough := _palette_color(palette, "trough", Color(0.10, 0.05, 0.23, 1.0))
	var bright := _palette_color(palette, "bright", Color(0.62, 0.98, 1.0, 1.0))
	var ridge := _palette_color(palette, "ridge", Color(0.50, 0.94, 1.0, 1.0))

	var flash_hi := bright.lerp(Color(1.0, 0.98, 1.0, 1.0), 0.55)
	var flash_lo := trough.lerp(peak, 0.35).darkened(0.22)

	if _topo_material != null:
		_topo_material.albedo_color = flash_lo.lerp(flash_hi, flash_topo)
	if _edge_material != null:
		_edge_material.albedo_color = ridge.lerp(peak, flash_edge)
	_apply_portal_pulse_visuals(palette)


func _palette_color(palette: Dictionary, key: String, fallback: Color) -> Color:
	if palette.is_empty() or not palette.has(key):
		return fallback
	var raw: Variant = palette.get(key)
	if raw is Color:
		return raw
	if typeof(raw) == TYPE_STRING:
		return Color.from_string(str(raw), fallback)
	return fallback


func update_ascidians(delta: float) -> void:
	if _field == null:
		return

	_ascidian_mesh_timer += delta
	var refresh_meshes := _ascidian_mesh_timer >= 0.12
	if refresh_meshes:
		_ascidian_mesh_timer = 0.0

	_update_ascidian_instances(refresh_meshes)


func _build_topo_mesh() -> ArrayMesh:
	var animated: PackedVector2Array = _field.get_animated_vertices()
	var heights: PackedFloat32Array = _field.get_heights()
	var faces: Array = _field.get_faces()

	if animated.is_empty() or faces.is_empty():
		return ArrayMesh.new()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for face_index in range(faces.size()):
		var face_variant = faces[face_index]
		if typeof(face_variant) != TYPE_ARRAY:
			continue
		var face: Array = face_variant
		if face.size() < 3:
			continue

		var indices: Array = []
		for index_variant in face:
			var index := int(index_variant)
			if index < 0 or index >= animated.size():
				continue
			indices.append(index)
		if indices.size() < 3:
			continue

		var fill: Color = _field.get_face_fill_color(face_index)
		fill.a = 1.0
		var anchor := int(indices[0])
		var p_anchor := _map_vertex(animated[anchor], heights[anchor])

		for i in range(1, indices.size() - 1):
			var i1 := int(indices[i])
			var i2 := int(indices[i + 1])
			var p1 := _map_vertex(animated[i1], heights[i1])
			var p2 := _map_vertex(animated[i2], heights[i2])
			if p_anchor.is_equal_approx(p1) or p1.is_equal_approx(p2) or p2.is_equal_approx(p_anchor):
				continue
			for vertex in [p_anchor, p1, p2]:
				st.set_color(fill)
				st.add_vertex(vertex)

	return st.commit()


func _build_edge_mesh() -> ArrayMesh:
	var animated: PackedVector2Array = _field.get_animated_vertices()
	var heights: PackedFloat32Array = _field.get_heights()
	var edges: Array = _field.get_edges()

	if animated.is_empty() or edges.is_empty():
		return ArrayMesh.new()

	var edge_base: Color = _field.get_palette_color("edge", Color(0.35, 0.72, 0.92, 0.82))
	var ridge: Color = _field.get_palette_color("ridge", Color(0.72, 0.96, 1.0, 0.95))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for edge in edges:
		var v0: int = edge.get("v0", 0)
		var v1: int = edge.get("v1", 0)
		if v0 >= animated.size() or v1 >= animated.size():
			continue

		var p0 := _map_vertex(animated[v0], heights[v0])
		var p1 := _map_vertex(animated[v1], heights[v1])
		var height_delta := absf(heights[v0] - heights[v1])
		var edge_col := edge_base.lerp(ridge, clampf(height_delta * 1.8, 0.0, 1.0))
		edge_col.a = 1.0
		var width := lerpf(2.0, 5.0, clampf(height_delta * 2.5, 0.0, 1.0))

		_add_edge_quad(st, p0, p1, width, edge_col)

	return st.commit()


func _sync_portal_placement() -> void:
	if _field == null or _portal_root == null:
		return

	var portal_pos := _field.get_portal_position()
	if portal_pos == Vector2.INF:
		_portal_root.visible = false
		if _portal_splash != null:
			_portal_splash.visible = false
		_portal_radius = 0.0
		return

	_portal_root.visible = true
	if _portal_splash != null:
		_portal_splash.visible = true

	_portal_surface_z = _field.get_portal_host_height() * _height_scale
	_portal_lift = PORTAL_LIFT_ABOVE_SURFACE
	_portal_radius = _field.get_portal_visual_radius()
	_portal_root.position = Vector3(portal_pos.x, -portal_pos.y, _portal_surface_z + _portal_lift)

	_ensure_sphere_mesh(_portal_core, _portal_radius * 0.42, 24, 16)
	_rebuild_portal_halo_mesh()
	_portal_halo_rebuild_timer = PORTAL_HALO_REBUILD_SEC
	_portal_splash.mesh = _build_splash_disc(_portal_radius * 2.4)
	_portal_splash.position = Vector3(portal_pos.x, -portal_pos.y, _portal_surface_z + 1.5)

	if _portal_light != null:
		_portal_light.omni_range = maxf(360.0, _portal_radius * 4.2)


func _ensure_sphere_mesh(instance: MeshInstance3D, radius: float, rings: int, radial: int) -> void:
	if instance == null or radius <= 0.001:
		return
	var sphere := instance.mesh as SphereMesh
	if sphere == null:
		sphere = SphereMesh.new()
		instance.mesh = sphere
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = radial
	sphere.rings = rings


func _build_splash_disc(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := Color(1.0, 1.0, 1.0, 1.0)
	# Local disc in XY; portal splash node carries world position.
	_add_disc_fan(st, Vector3.ZERO, radius, glow, 40)
	# Softer outer falloff ring.
	var outer := Color(1.0, 1.0, 1.0, 0.45)
	_add_annulus(st, Vector3.ZERO, radius * 0.55, radius, outer, 40)
	return st.commit()


func _rebuild_portal_halo_mesh() -> void:
	if _portal_halo == null or _portal_radius <= 0.001:
		return
	_portal_halo.mesh = _build_portal_halo_mesh()


func _build_portal_halo_mesh() -> ArrayMesh:
	var glow_col := _palette_color(_portal_palette, "portal_glow", Color(0.95, 0.55, 0.25, 0.65))
	var host_col := _palette_color(_portal_palette, "portal_host", Color(0.95, 0.55, 0.25, 1.0))
	var orange := glow_col.lerp(host_col, 0.4)
	orange.r = maxf(orange.r, 0.85)
	orange.g = clampf(orange.g, 0.35, 0.62)
	orange.b = minf(orange.b, 0.28)

	var pulse := _portal_idle_pulse
	var flash := _portal_flux_flash
	var membrane_r := _portal_radius * lerpf(1.75, 2.1, pulse)
	var aura_r := _portal_radius * lerpf(2.45, 2.85, pulse)
	var membrane_outline := _portal_irregular_outline(membrane_r)
	var aura_outline := _portal_irregular_outline(aura_r)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var aura_col := orange.lightened(0.08)
	aura_col.a = lerpf(0.14, 0.22, pulse) + 0.08 * flash
	_add_polygon_fan(st, aura_outline, aura_col)

	var membrane_col := orange
	membrane_col.a = lerpf(0.38, 0.52, pulse) + 0.12 * flash
	_add_polygon_fan(st, membrane_outline, membrane_col)

	# Slightly denser inner veil so the black core sits in an orange pocket.
	var veil_outline := PackedVector2Array()
	for point in membrane_outline:
		veil_outline.append(point * 0.72)
	var veil_col := orange.darkened(0.12)
	veil_col.a = lerpf(0.22, 0.34, pulse)
	_add_polygon_fan(st, veil_outline, veil_col)

	return st.commit()


func _portal_irregular_outline(base_radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var t := _portal_drift_phase
	var pulse := _portal_idle_pulse
	var wobble := base_radius * lerpf(0.14, 0.22, pulse)
	for i in range(PORTAL_HALO_SEGMENTS):
		var angle := TAU * float(i) / float(PORTAL_HALO_SEGMENTS)
		# Larger, slower lobes than ascidians — radial spikes, not organic swim wobble.
		var radial := base_radius
		radial += sin(t * 0.85 + angle * 2.0) * wobble * 0.55
		radial += cos(t * 0.55 + angle * 3.5 + 0.7) * wobble * 0.38
		radial += sin(t * 1.1 + angle * 5.0 - 1.3) * wobble * 0.22
		radial += cos(angle * 1.0 + t * 0.35) * wobble * 0.12
		points.append(Vector2.from_angle(angle) * maxf(radial, base_radius * 0.55))
	return points


func _apply_portal_pulse_visuals(palette: Dictionary = {}) -> void:
	if _portal_root == null or not _portal_root.visible:
		return
	if palette.is_empty():
		palette = _portal_palette

	var pulse := _portal_idle_pulse
	var flash := _portal_flux_flash
	var glow_col := _palette_color(palette, "portal_glow", Color(0.95, 0.55, 0.25, 0.65))
	var host_col := _palette_color(palette, "portal_host", Color(0.95, 0.55, 0.25, 1.0))

	if _portal_core_material != null:
		_portal_core_material.albedo_color = PORTAL_CORE_COLOR

	if _portal_splash_material != null:
		var splash := glow_col.lerp(host_col, 0.35)
		splash.a = lerpf(0.14, 0.32, pulse) + 0.16 * flash
		_portal_splash_material.albedo_color = splash

	# Slow breathe on the black core only — no colour brightening.
	_portal_core.scale = Vector3.ONE * lerpf(0.94, 1.06, pulse)

	if _portal_halo != null:
		_portal_halo.position = Vector3.ZERO
		_portal_halo.scale = Vector3.ONE

	if _portal_splash != null:
		var splash_scale := lerpf(0.92, 1.14, pulse) + 0.06 * flash
		_portal_splash.scale = Vector3(splash_scale, splash_scale, 1.0)

	if _portal_light != null:
		_portal_light.light_color = glow_col.lerp(host_col, 0.3 + 0.2 * pulse)
		_portal_light.light_energy = lerpf(1.4, 2.8, pulse) + 1.6 * flash
		_portal_light.omni_range = maxf(360.0, _portal_radius * lerpf(3.6, 4.8, pulse))


func _add_annulus(
	st: SurfaceTool,
	center: Vector3,
	inner_radius: float,
	outer_radius: float,
	color: Color,
	segments: int
) -> void:
	if outer_radius <= 0.001 or outer_radius <= inner_radius:
		return
	inner_radius = maxf(0.0, inner_radius)
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var outer0 := center + Vector3(cos(a0), sin(a0), 0.0) * outer_radius
		var outer1 := center + Vector3(cos(a1), sin(a1), 0.0) * outer_radius
		var inner0 := center + Vector3(cos(a0), sin(a0), 0.0) * inner_radius
		var inner1 := center + Vector3(cos(a1), sin(a1), 0.0) * inner_radius
		st.set_color(color)
		st.add_vertex(outer0)
		st.set_color(color)
		st.add_vertex(outer1)
		st.set_color(color)
		st.add_vertex(inner1)
		st.set_color(color)
		st.add_vertex(outer0)
		st.set_color(color)
		st.add_vertex(inner1)
		st.set_color(color)
		st.add_vertex(inner0)


func _add_disc_fan(st: SurfaceTool, center: Vector3, radius: float, color: Color, segments: int) -> void:
	if radius <= 0.001:
		return
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var p0 := center + Vector3(cos(a0), sin(a0), 0.0) * radius
		var p1 := center + Vector3(cos(a1), sin(a1), 0.0) * radius
		st.set_color(color)
		st.add_vertex(center)
		st.set_color(color)
		st.add_vertex(p0)
		st.set_color(color)
		st.add_vertex(p1)


func _add_edge_quad(st: SurfaceTool, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var dir := (b - a)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	var side := dir.cross(Vector3(0.0, 0.0, 1.0)).normalized()
	if side.length_squared() < 0.001:
		side = Vector3(0.0, 1.0, 0.0)
	var half := side * width * 0.5

	var v0 := a - half
	var v1 := a + half
	var v2 := b + half
	var v3 := b - half
	var normal := Vector3(0.0, 0.0, 1.0)

	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(v0)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(v1)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(v2)

	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(v0)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(v2)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(v3)


func _update_ascidian_instances(refresh_meshes: bool) -> void:
	var ascidians: Array = _field.get_ascidians()

	while _ascidian_instances.size() > ascidians.size():
		var extra: MeshInstance3D = _ascidian_instances.pop_back()
		extra.queue_free()

	while _ascidian_instances.size() < ascidians.size():
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.material_override = _ascidian_material
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_inst.sorting_offset = 4.0
		_ascidian_root.add_child(mesh_inst)
		_ascidian_instances.append(mesh_inst)
		refresh_meshes = true

	for index in range(ascidians.size()):
		var ascidian_variant = ascidians[index]
		if not ascidian_variant is Ascidian:
			continue
		var ascidian: Ascidian = ascidian_variant
		var mesh_inst: MeshInstance3D = _ascidian_instances[index]
		if refresh_meshes or mesh_inst.mesh == null:
			mesh_inst.mesh = _build_ascidian_mesh(ascidian)
		var depth := ascidian.get_swim_depth() * _height_scale
		var pos := ascidian.position
		mesh_inst.position = Vector3(pos.x, -pos.y, depth)
		mesh_inst.visible = true


func _build_ascidian_mesh(ascidian: Ascidian) -> ArrayMesh:
	var outline := ascidian.build_outline()
	if outline.size() < 3:
		return ArrayMesh.new()

	var warm_body := ascidian.get_body_color()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var aura_col := warm_body.lightened(0.28)
	aura_col.a = 0.20
	var aura_outline := PackedVector2Array()
	for point in outline:
		aura_outline.append(point * 1.38)
	_add_polygon_fan(st, aura_outline, aura_col)

	var membrane_col := warm_body
	membrane_col.a = 0.58
	_add_polygon_fan(st, outline, membrane_col)

	var sheen_col := warm_body.lightened(0.35)
	sheen_col.a = 0.28
	var sheen_outline := PackedVector2Array()
	for point in outline:
		sheen_outline.append(point * 0.82)
	_add_polygon_fan(st, sheen_outline, sheen_col)

	var core_col := warm_body.lightened(0.22)
	core_col.a = 0.68
	_add_circle_fan(st, Vector2.ZERO, ascidian.get_radius() * 0.34, core_col, 16)

	var heart_col := warm_body.lightened(0.42)
	heart_col.a = 0.82
	var pulse := sin(ascidian.get_render_time() * ascidian.get_pulse_speed() * 1.35 + ascidian.get_phase_offset()) * 0.5 + 0.5
	var heart_r := ascidian.get_radius() * lerpf(0.12, 0.20, pulse)
	_add_circle_fan(st, Vector2.ZERO, heart_r, heart_col, 12)

	return st.commit()


func _add_polygon_fan(st: SurfaceTool, points: PackedVector2Array, color: Color, normal: Vector3 = Vector3(0, 0, 1)) -> void:
	if points.size() < 3:
		return
	var center := Vector2.ZERO
	for point in points:
		center += point
	center /= float(points.size())

	var center_3d := Vector3(center.x, -center.y, 0.0)
	for i in range(points.size()):
		var a := Vector3(points[i].x, -points[i].y, 0.0)
		var b := Vector3(points[(i + 1) % points.size()].x, -points[(i + 1) % points.size()].y, 0.0)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(center_3d)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(a)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(b)


func _add_circle_fan(st: SurfaceTool, center: Vector2, radius: float, color: Color, segments: int) -> void:
	if radius <= 0.001:
		return
	var center_3d := Vector3(center.x, -center.y, 0.0)
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var p0 := center + Vector2.from_angle(a0) * radius
		var p1 := center + Vector2.from_angle(a1) * radius
		st.set_normal(Vector3(0, 0, 1))
		st.set_color(color)
		st.add_vertex(center_3d)
		st.set_normal(Vector3(0, 0, 1))
		st.set_color(color)
		st.add_vertex(Vector3(p0.x, -p0.y, 0.0))
		st.set_normal(Vector3(0, 0, 1))
		st.set_color(color)
		st.add_vertex(Vector3(p1.x, -p1.y, 0.0))


func _map_vertex(pos: Vector2, height: float) -> Vector3:
	return Vector3(pos.x, -pos.y, height * _height_scale)
