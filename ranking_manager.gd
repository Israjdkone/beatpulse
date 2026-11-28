class_name RankingManager
extends Node

const RUTA_RANKING = "user://ranking.json"
const MAX_ENTRADAS_POR_MAPA = 10
const VERSION_PUNTUACION: int = 2

var datos: Dictionary = {
	"score_version": VERSION_PUNTUACION,
	"estadisticas": {
		"partidas_jugadas": 0,
		"tiempo_total_seg": 0.0,
		"score_total": 0,
		"mejor_combo_global": 0,
		"total_300": 0,
		"total_100": 0,
		"total_50": 0,
		"total_miss": 0
	},
	"mapas": {}
}

func _ready():
	cargar()

func cargar():
	if not FileAccess.file_exists(RUTA_RANKING):
		return
	var txt = FileAccess.get_file_as_string(RUTA_RANKING)
	if txt == "":
		return
	var json = JSON.parse_string(txt)
	if typeof(json) == TYPE_DICTIONARY:
		if int(json.get("score_version", 0)) < VERSION_PUNTUACION:
			datos["mapas"] = {}
			datos["estadisticas"] = {
				"partidas_jugadas": 0,
				"tiempo_total_seg": 0.0,
				"score_total": 0,
				"mejor_combo_global": 0,
				"total_300": 0,
				"total_100": 0,
				"total_50": 0,
				"total_miss": 0
			}
			guardar()
			return
		if json.has("estadisticas") and typeof(json["estadisticas"]) == TYPE_DICTIONARY:
			for k in datos["estadisticas"].keys():
				if json["estadisticas"].has(k):
					datos["estadisticas"][k] = json["estadisticas"][k]
		if json.has("mapas") and typeof(json["mapas"]) == TYPE_DICTIONARY:
			datos["mapas"] = json["mapas"]

func guardar():
	datos["score_version"] = VERSION_PUNTUACION
	var f = FileAccess.open(RUTA_RANKING, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(datos, "\t"))
		f.close()

static func clave_mapa(titulo: String, artista: String, version: String) -> String:
	return "%s - %s [%s]" % [titulo.strip_edges(), artista.strip_edges(), version.strip_edges()]

static func calcular_rango(c300: int, c100: int, c50: int, cmiss: int) -> String:
	var total = c300 + c100 + c50 + cmiss
	if total <= 0:
		return "D"
	if c100 == 0 and c50 == 0 and cmiss == 0:
		return "SS"
	var p300 = float(c300) / float(total)
	var p50 = float(c50) / float(total)
	if p300 > 0.90 and p50 <= 0.01 and cmiss == 0:
		return "S"
	if (p300 > 0.80 and cmiss == 0) or p300 > 0.90:
		return "A"
	if (p300 > 0.70 and cmiss == 0) or p300 > 0.80:
		return "B"
	if p300 > 0.60:
		return "C"
	return "D"

static func calcular_variante_combo(resultados: Array, es_final_objeto: bool) -> String:
	if not es_final_objeto or resultados.is_empty():
		return ""
	var todos_300 = true
	var todos_al_menos_100 = true
	for resultado in resultados:
		var puntos = int(resultado)
		if puntos != 300:
			todos_300 = false
		if puntos < 100:
			todos_al_menos_100 = false
	var ultimo_resultado = int(resultados.back())
	if ultimo_resultado == 300:
		if todos_300:
			return "GEKI"
		if todos_al_menos_100:
			return "KATU_300"
	elif ultimo_resultado == 100 and todos_al_menos_100:
		return "KATU_100"
	return ""

static func color_rango(rango: String) -> Color:
	match rango:
		"SS":
			return Color(1.0, 0.92, 0.35)
		"S":
			return Color(1.0, 0.80, 0.25)
		"A":
			return Color(0.35, 0.95, 0.45)
		"B":
			return Color(0.35, 0.78, 1.0)
		"C":
			return Color(0.82, 0.45, 1.0)
		_:
			return Color(1.0, 0.35, 0.35)

static func formatear_score(score: int) -> String:
	return "%08d" % maxi(0, score)

static func formatear_tiempo(seg: float) -> String:
	var total_s = maxi(0, int(round(seg)))
	var h = total_s / 3600
	var m = (total_s % 3600) / 60
	var s = total_s % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, s]
	return "%02d:%02d" % [m, s]

func registrar_partida(titulo: String, artista: String, version: String, score: int, accuracy: float, max_combo: int, c300: int, c100: int, c50: int, cmiss: int, duracion_seg: float) -> Dictionary:
	var rango = calcular_rango(c300, c100, c50, cmiss)
	var fecha = Time.get_datetime_string_from_system(false, true)
	if fecha.length() >= 16:
		fecha = fecha.substr(0, 16).replace("T", " ")
		
	var entrada = {
		"titulo": titulo,
		"artista": artista,
		"version": version,
		"score": score,
		"accuracy": snappedf(accuracy, 0.01),
		"max_combo": max_combo,
		"rango": rango,
		"c300": c300,
		"c100": c100,
		"c50": c50,
		"cmiss": cmiss,
		"duracion_seg": snappedf(duracion_seg, 0.1),
		"fecha": fecha
	}
	
	var est: Dictionary = datos["estadisticas"]
	est["partidas_jugadas"] = int(est.get("partidas_jugadas", 0)) + 1
	est["tiempo_total_seg"] = float(est.get("tiempo_total_seg", 0.0)) + max(0.0, duracion_seg)
	est["score_total"] = int(est.get("score_total", 0)) + maxi(0, score)
	est["mejor_combo_global"] = maxi(int(est.get("mejor_combo_global", 0)), max_combo)
	est["total_300"] = int(est.get("total_300", 0)) + c300
	est["total_100"] = int(est.get("total_100", 0)) + c100
	est["total_50"] = int(est.get("total_50", 0)) + c50
	est["total_miss"] = int(est.get("total_miss", 0)) + cmiss
	
	var clave = clave_mapa(titulo, artista, version)
	var mapas: Dictionary = datos["mapas"]
	var lista: Array = mapas.get(clave, [])
	lista.append(entrada)
	lista.sort_custom(func(a, b):
		var sa = int(a.get("score", 0))
		var sb = int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		return float(a.get("accuracy", 0.0)) > float(b.get("accuracy", 0.0))
	)
	if lista.size() > MAX_ENTRADAS_POR_MAPA:
		lista.resize(MAX_ENTRADAS_POR_MAPA)
	mapas[clave] = lista
	
	guardar()
	return entrada

func obtener_ranking_mapa(titulo: String, artista: String, version: String) -> Array:
	var clave = clave_mapa(titulo, artista, version)
	var mapas: Dictionary = datos["mapas"]
	return mapas.get(clave, [])

func obtener_todos_mejores() -> Array:
	var mejores: Array = []
	var mapas: Dictionary = datos["mapas"]
	for clave in mapas.keys():
		var lista = mapas[clave]
		if typeof(lista) == TYPE_ARRAY and not lista.is_empty():
			mejores.append(lista[0])
	mejores.sort_custom(func(a, b): return int(a.get("score", 0)) > int(b.get("score", 0)))
	return mejores

func obtener_estadisticas() -> Dictionary:
	return datos["estadisticas"]
