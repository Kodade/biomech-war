@tool
extends EditorScenePostImport
## This asset is local only. Keep it out of world shadows and GI.
func _post_import(scene: Node) -> Object:
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# Embedded image mode leaves vertex tint disabled on imported materials.
		if mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
			var finish := mesh.mesh.surface_get_material(0) as StandardMaterial3D
			finish.vertex_color_use_as_albedo = true
	return scene
