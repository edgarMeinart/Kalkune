class_name I18n
extends RefCounted
## The languages of the game: English (the default), Latvian, Russian. The texts are in menu/lang/<area>.json, the same
## keys for each language; `{name}` in a text is a parameter. The names in the data files are Russian: `named` gives
## them in the language of the player.

const LANGS: Array[Array] = [["en", "English"], ["lv", "Latviešu"], ["ru", "Русский"]]
const KEY := "k16.lang"
const AREAS: Array[String] = ["menu", "keys", "hud", "names", "places", "profile", "kit", "shop", "siege", "quests", "ambush", "war", "works", "squads", "turret", "guide", "commander", "campaign", "local", "job", "life"]

static var language := "en":
	set(value):
		language = value if _known(value) else "en"
		TranslationServer.set_locale(language)
		if OS.has_feature("web") and _texts:
			JavaScriptBridge.get_interface("kalkune").page(language, text("page.title"), text("load.gpuLost"), text("menu.reload"), text("load.failedReload"))
static var _texts: Dictionary[String, Dictionary] = {}
static var _names: Dictionary[String, String] = {}      ## the Russian name in lower case -> its key
static var _number := RegEx.create_from_string(" \\d[\\d/]*$")
static var _param := RegEx.create_from_string("\\{(\\w+)\\}")


static func _static_init() -> void:
	for l: Array in LANGS:
		_texts[l[0]] = {}
	for area in AREAS:
		var data: Dictionary = (load("res://menu/lang/%s.json" % area) as JSON).data
		for l: String in _texts:
			_texts[l].merge(data[l])
		if area == "names":
			for key: String in data.ru:
				_names[String(data.ru[key]).to_lower()] = key
	# the engine translates the fixed texts of the pages (a text that is a key) and tells all nodes of a new language
	for l: String in _texts:
		var translation := Translation.new()
		translation.locale = l
		for key: String in _texts[l]:
			translation.add_message(key, _texts[l][key])
		TranslationServer.add_translation(translation)
	language = Prefs.text(KEY)
	if not chosen() and OS.has_feature("web"):      # the first page marks it, the player says yes
		language = first_of(str(JavaScriptBridge.eval("(navigator.languages ?? [navigator.language]).join()", true)))
	elif not chosen() and OS.has_feature("template"):
		language = first_of(OS.get_locale().replace("_", "-"))


## The first language of a list of a browser ("de-DE,lv,en") that the game has, else English.
static func first_of(list: String) -> String:
	for tag in list.to_lower().split(","):
		var l := tag.strip_edges().get_slice("-", 0)
		if _known(l):
			return l
	return "en"


static func _known(l: String) -> bool:
	return _texts.has(l)


## The player chose a language before (else the first page asks).
static func chosen() -> bool:
	return _known(Prefs.text(KEY))


static func choose(l: String) -> void:
	language = l
	Prefs.put(KEY, language)


static func keys() -> Array:
	return _texts.en.keys()


static func has(key: String) -> bool:
	return _texts.en.has(key)


## The text `key` in the language of the player, else in English; `{x}` takes `params.x`.
static func text(key: String, params: Dictionary = {}) -> String:
	var s: String = _texts[language].get(key, _texts.en.get(key, ""))
	if s == "":
		push_error("i18n: no text %s" % key)
		return key
	return _fill(s, params)


static func _fill(s: String, params: Dictionary) -> String:
	if params.is_empty() or not s.contains("{"):
		return s
	var out := ""
	var at := 0
	for m in _param.search_all(s):
		var k := m.get_string(1)
		out += s.substr(at, m.get_start() - at) + (_word(params[k]) if params.has(k) else m.get_string())
		at = m.get_end()
	return out + s.substr(at)


# numbers of JSON are floats: 16.0 is the text 16
static func _word(v: Variant) -> String:
	return str(int(v)) if v is float and v == floorf(v) else str(v)


## The form of a word for the number `n`: the text `key` has its forms with `|` between them. English: one|other;
## Latvian: zero|one|other; Russian: one|few|many.
static func plural(key: String, n: int, params: Dictionary = {}) -> String:
	var forms := text(key).split("|")
	var ten := absi(n) % 10
	var hundred := absi(n) % 100
	var i := 0 if n == 1 else 1
	if language == "lv":
		i = 0 if ten == 0 or (hundred > 10 and hundred < 20) else 1 if ten == 1 else 2
	elif language == "ru":
		i = 0 if ten == 1 and hundred != 11 else 1 if ten > 1 and ten < 5 and (hundred < 12 or hundred > 14) else 2
	var all := params.duplicate()
	all.n = n
	return _fill(forms[mini(i, forms.size() - 1)], all)


## The number `n` as this language writes it, with `digits` after the point.
static func number(n: float, digits := 0) -> String:
	var s := String.num(absf(n), digits).pad_decimals(digits)
	var whole := s.get_slice(".", 0)
	var out := ""
	for i in whole.length():
		if i and (whole.length() - i) % 3 == 0:
			out += "," if language == "en" else " "
		out += whole[i]
	if digits:
		out += ("." if language == "en" else ",") + s.get_slice(".", 1)
	return ("-" if snappedf(n, 10.0 ** -digits) < 0.0 else "") + out


## The key of a name of a data file (`name.room` for `Комната 2`), "" = a name that needs no translation.
static func name_key(russian: String) -> String:
	var s := russian.to_lower()
	return _names.get(s, _names.get(_number.sub(s, ""), ""))


## A name of a data file in the language of the player, with its number.
static func named(russian: String) -> String:
	var key := name_key(russian)
	if key == "":
		return russian
	var m := _number.search(russian)
	return text(key) if _names.has(russian.to_lower()) or m == null else text(key) + m.get_string()
