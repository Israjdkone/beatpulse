extends SceneTree

const PerfilScript = preload("res://perfil_manager.gd")
const NetScript = preload("res://net_manager.gd")

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var manager := PerfilScript.new()
	root.add_child(manager)
	var imagen := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.CORNFLOWER_BLUE)
	var png := imagen.save_png_to_buffer()
	var foto := Marshalls.raw_to_base64(png)
	var textura := manager.textura_desde_base64(foto)
	if textura == null or textura.get_size() != Vector2(32, 32):
		push_error("Una foto PNG válida debe poder mostrarse")
		manager.free()
		quit(1)
		return
	png[16] = 0
	png[17] = 0
	png[18] = 4
	png[19] = 0
	if manager.textura_desde_base64(Marshalls.raw_to_base64(png)) != null:
		push_error("Una foto de red sobredimensionada debe rechazarse antes de decodificar")
		manager.free()
		quit(1)
		return
	if manager.textura_desde_base64("A".repeat(400000)) != null:
		push_error("Una foto de red demasiado grande debe rechazarse")
		manager.free()
		quit(1)
		return
	var archivo := "user://profile-cache-test.png"
	imagen.fill(Color.RED)
	if imagen.save_png(archivo) != OK or not manager.establecer_foto(manager.id_activo, archivo):
		push_error("No se pudo preparar la foto de prueba")
		manager.free()
		quit(1)
		return
	var primera := manager.foto_activa_base64(128)
	if primera.is_empty() or manager.foto_activa_base64(128) != primera:
		push_error("La foto cacheada debe conservar el PNG original")
		manager.free()
		quit(1)
		return
	var red := NetScript.new()
	if not red._validar_foto_local(primera) or red._validar_foto_local("invalida") or not red._validar_foto_local(primera):
		push_error("La validación cacheada debe rechazar fotos inválidas y aceptar los cambios")
		red.free()
		manager.free()
		quit(1)
		return
	red.free()
	var pequena := manager.foto_activa_base64(64)
	if pequena == primera:
		push_error("La caché debe respetar el tamaño solicitado")
		manager.free()
		quit(1)
		return
	manager.foto_activa_base64(128)
	imagen.fill(Color.BLUE)
	if imagen.save_png(archivo) != OK or not manager.establecer_foto(manager.id_activo, archivo):
		push_error("No se pudo cambiar la foto de prueba")
		manager.free()
		quit(1)
		return
	if manager.foto_activa_base64(128) == primera:
		push_error("Cambiar la foto debe invalidar la caché incluso en el mismo segundo")
		manager.free()
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(archivo))
	manager.free()
	print("Validación de fotos de perfiles de red: OK")
	quit(0)
