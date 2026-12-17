@tool
extends EditorScenePostImport

# Godot 4.8 imports the base PBR layer but drops KHR_materials_clearcoat.
# Recover the authored scalar factors from the GLB's first (JSON) chunk.
func _post_import(scene: Node) -> Object:
	var source := FileAccess.open(get_source_file(), FileAccess.READ)
	source.seek(12)
	var size := source.get_32()
	source.seek(20)
	var gltf: Dictionary = JSON.parse_string(source.get_buffer(size).get_string_from_utf8())
	var coats := {}
	for entry in gltf.materials:
		var layer: Dictionary = entry.get("extensions", {}).get("KHR_materials_clearcoat", {})
		if layer.get("clearcoatFactor", 0.0) > 0.0:
			coats[entry.name] = layer

	for child in scene.get_children():
		if not child is MeshInstance3D:
			continue
		for i in child.mesh.get_surface_count():
			var mat := child.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and coats.has(mat.resource_name):
				var coat: Dictionary = coats[mat.resource_name]
				mat.clearcoat_enabled = true
				mat.clearcoat = coat.get("clearcoatFactor", 0.0)
				mat.clearcoat_roughness = coat.get("clearcoatRoughnessFactor", 0.0)
	return scene
