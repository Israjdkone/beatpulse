class_name BeatpulseStorage
extends RefCounted

const DIR_MAPAS_PRIVADO := "user://mapas"
const DIR_SKINS_PRIVADO := "user://skins"
const DIR_IMPORTADOS_PRIVADO := "user://importados"


static func admite_almacenamiento_publico() -> bool:
	var plugin = _plugin_android()
	return (
		plugin != null
		and bool(plugin.supportsPublicStorage())
	)


static func tiene_acceso_publico() -> bool:
	var plugin = _plugin_android()
	return (
		plugin != null
		and bool(plugin.hasPublicStorageAccess())
	)


static func solicitar_acceso_publico() -> bool:
	var plugin = _plugin_android()
	return (
		plugin != null
		and bool(plugin.requestPublicStorageAccess())
	)


static func directorio_publico() -> String:
	var plugin = _plugin_android()
	if plugin == null or not tiene_acceso_publico():
		return ""
	return str(plugin.getPublicDataDirectory())


static func directorio_importados() -> String:
	var raiz := directorio_publico()
	return raiz.path_join("importados") if not raiz.is_empty() else DIR_IMPORTADOS_PRIVADO


static func directorio_mapas_importacion() -> String:
	var raiz := directorio_publico()
	return raiz.path_join("mapas") if not raiz.is_empty() else DIR_MAPAS_PRIVADO


static func directorio_skins_importacion() -> String:
	var raiz := directorio_publico()
	return raiz.path_join("skins") if not raiz.is_empty() else DIR_SKINS_PRIVADO


static func directorios_mapas() -> Array[String]:
	var directorios: Array[String] = []
	var raiz := directorio_publico()
	if not raiz.is_empty():
		directorios.append(raiz.path_join("mapas"))
	directorios.append(DIR_MAPAS_PRIVADO)
	return directorios


static func directorios_skins() -> Array[String]:
	var directorios: Array[String] = []
	var raiz := directorio_publico()
	if not raiz.is_empty():
		directorios.append(raiz.path_join("skins"))
	directorios.append(DIR_SKINS_PRIVADO)
	return directorios


static func _plugin_android() -> Variant:
	if not OS.has_feature("android") or not Engine.has_singleton("BeatpulseVideo"):
		return null
	return Engine.get_singleton("BeatpulseVideo")
