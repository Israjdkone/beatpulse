extends RefCounted

const RUTA := "user://biblioteca_personal.cfg"

var favoritos: Array[String] = []
var colecciones: Dictionary = {}

func cargar() -> void:
	var config := ConfigFile.new()
	var error := config.load(RUTA)
	if error == ERR_FILE_NOT_FOUND:
		return
	if error != OK:
		push_error("No se pudo cargar la biblioteca personal (error %d)." % error)
		return
	var guardados: Variant = config.get_value("biblioteca", "favoritos", [])
	var grupos: Variant = config.get_value("biblioteca", "colecciones", {})
	if not guardados is Array or not grupos is Dictionary:
		push_error("La biblioteca personal tiene un formato inválido.")
		return
	for clave in guardados:
		if clave is String and not clave.is_empty() and not favoritos.has(clave):
			favoritos.append(clave)
	for nombre in grupos:
		if not nombre is String or not grupos[nombre] is Array:
			push_error("Se encontró una colección inválida en la biblioteca personal.")
			continue
		var claves: Array[String] = []
		for clave in grupos[nombre]:
			if clave is String and not clave.is_empty() and not claves.has(clave):
				claves.append(clave)
		colecciones[nombre] = claves

func guardar() -> Error:
	var config := ConfigFile.new()
	config.set_value("biblioteca", "favoritos", favoritos)
	config.set_value("biblioteca", "colecciones", colecciones)
	var error := config.save(RUTA)
	if error != OK:
		push_error("No se pudo guardar la biblioteca personal (error %d)." % error)
	return error
