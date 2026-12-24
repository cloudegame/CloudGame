extends RefCounted
## Сохранение мира (#188): весь граф объектов симуляции (GameWorld и всё, на что он ссылается) ↔ словарь
## без объектов, который можно записать в файл (var_to_bytes / store_var). Без узлов и без файлов.
##
## Как устроено:
## - каждый объект симуляции (RefCounted со скриптом) пишется один раз в таблицу «objects»: путь скрипта и
##   значения его переменных; ссылки на него — пометка {REF: номер}. Так общие объекты (одна карта, один rng
##   на все системы) после загрузки снова общие;
## - RandomNumberGenerator — его seed и state (продолжит ту же последовательность чисел);
## - ссылка на сам скрипт (var gen = SomeScript) — пометка {SCRIPT: путь};
## - Callable не сохраняются: подписки планировщика восстанавливает GameWorld.rewire(). Переменные, которые
##   сохранять не нужно, класс перечисляет в константе SAVE_SKIP.
## Загрузка создаёт объекты пустым конструктором (все аргументы _init — по умолчанию) и ставит переменные.
## Мир после загрузки идёт дальше точно так же, как без сохранения (тест — tests/test_save.gd).

const FORMAT_VERSION := 1  # версия формата: меняется, когда старые сохранения больше не читаются
const REF := "\u0001ref"  # пометка ссылки на объект из таблицы
const SCRIPT := "\u0001script"  # пометка ссылки на скрипт
const SKIP_CONST := "SAVE_SKIP"  # константа класса: имена переменных, которые не сохраняются
const RNG_KIND := "rng"

var objects: Array = []  # таблица объектов при записи: [{script, props} или {kind: rng, seed, state}]
var errors: PackedStringArray = []  # что не удалось сохранить или загрузить (пусто — всё в порядке)
var _ids := {}  # id объекта → номер в таблице (при записи)
var _made: Array = []  # созданные объекты (при чтении), по номерам таблицы


## Мир → словарь {version, root, objects}. Ошибки (неизвестные типы объектов) — в errors.
static func encode(world) -> Dictionary:
	var codec = new()
	var root = codec._value(world)
	return {"version": FORMAT_VERSION, "root": root, "objects": codec.objects, "errors": codec.errors}


## Словарь → мир. root_shell — пустой объект корня (GameWorld без генерации), который заполнится.
## Возвращает {world, errors}; world == null, если данные не читаются.
static func decode(data: Dictionary, root_shell) -> Dictionary:
	var codec = new()
	if int(data.get("version", -1)) != FORMAT_VERSION:
		codec.errors.append("формат %s, нужен %d" % [str(data.get("version", "?")), FORMAT_VERSION])
		return {"world": null, "errors": codec.errors}
	var root = codec._restore(data, root_shell)
	return {"world": root, "errors": codec.errors}


# --- запись ---


func _value(v):
	match typeof(v):
		TYPE_OBJECT:
			return _object_ref(v)
		TYPE_ARRAY:
			var arr: Array = v
			# Массив чисел или строк с типом — без объектов внутри, пишется как есть.
			if arr.is_typed() and arr.get_typed_builtin() != TYPE_OBJECT:
				return arr.duplicate()
			var out := []
			out.resize(arr.size())
			for i in arr.size():
				out[i] = _value(arr[i])
			return out
		TYPE_DICTIONARY:
			var out := {}
			var d: Dictionary = v
			for k in d:
				out[_value(k)] = _value(d[k])
			return out
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			errors.append("значение %s не сохраняется" % type_string(typeof(v)))
			return null
		_:
			return v


func _object_ref(o):
	if o == null or not is_instance_valid(o):
		return null
	if o is Script:
		return {SCRIPT: o.resource_path}
	var id: int = o.get_instance_id()
	if _ids.has(id):
		return {REF: _ids[id]}
	var index := objects.size()
	_ids[id] = index
	objects.append(null)  # место занято до обхода переменных: на объект могут сослаться изнутри
	if o is RandomNumberGenerator:
		objects[index] = {"kind": RNG_KIND, "seed": o.seed, "state": o.state}
		return {REF: index}
	var script = o.get_script()
	if script == null or not (o is RefCounted):
		errors.append("объект %s без скрипта симуляции" % o.get_class())
		return null
	var skip: Array = script.get_script_constant_map().get(SKIP_CONST, [])
	var props := {}
	for p in o.get_property_list():
		if not (p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var pname: String = p["name"]
		if pname in skip:
			continue
		props[pname] = _value(o.get(pname))
	objects[index] = {"script": script.resource_path, "props": props}
	return {REF: index}


# --- чтение ---


func _restore(data: Dictionary, root_shell):
	var table: Array = data.get("objects", [])
	var root_index := -1
	var root_ref = data.get("root")
	if root_ref is Dictionary and root_ref.has(REF):
		root_index = int(root_ref[REF])
	# Сначала создать все объекты (на них ссылаются друг из друга), потом заполнить переменные.
	_made.resize(table.size())
	for i in table.size():
		var entry: Dictionary = table[i]
		if entry.get("kind", "") == RNG_KIND:
			var r := RandomNumberGenerator.new()
			r.seed = entry["seed"]
			r.state = entry["state"]  # state после seed: seed сбрасывает state
			_made[i] = r
		elif i == root_index and root_shell != null:
			_made[i] = root_shell
		else:
			var script = load(entry.get("script", ""))
			if script == null:
				errors.append("нет скрипта %s" % entry.get("script", ""))
				return null
			_made[i] = script.new()
	for i in table.size():
		var entry: Dictionary = table[i]
		if entry.get("kind", "") == RNG_KIND:
			continue
		_fill(_made[i], entry.get("props", {}))
	return _made[root_index] if root_index >= 0 else null


func _fill(o, props: Dictionary) -> void:
	var known := {}
	for p in o.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			known[p["name"]] = true
	for pname in props:
		if not known.has(pname):
			continue  # переменной больше нет в классе — пропускаем
		var value = _decoded(props[pname])
		var current = o.get(pname)
		# Массив с типом (Array[int] …) принимает только массив того же типа.
		if current is Array and value is Array and current.is_typed():
			var typed: Array = current.duplicate()
			typed.clear()
			typed.assign(value)
			value = typed
		elif current is Dictionary and value is Dictionary and current.is_typed():
			var typed_d: Dictionary = current.duplicate()
			typed_d.clear()
			typed_d.assign(value)
			value = typed_d
		o.set(pname, value)


func _decoded(v):
	match typeof(v):
		TYPE_ARRAY:
			var arr: Array = v
			if arr.is_typed():
				return arr
			for i in arr.size():
				arr[i] = _decoded(arr[i])
			return arr
		TYPE_DICTIONARY:
			var d: Dictionary = v
			if d.size() == 1:
				if d.has(REF):
					var idx := int(d[REF])
					return _made[idx] if idx >= 0 and idx < _made.size() else null
				if d.has(SCRIPT):
					return load(d[SCRIPT])
			var out := {}
			for k in d:
				out[_decoded(k)] = _decoded(d[k])
			return out
		_:
			return v
