class_name JobBook
extends RefCounted
## The four professions (#311): the rows of `data/professions.json` of the server (this file is its copy), and the choice of the player on this device. The book
## is the page of the menu (`job_page.gd`); in the game the module `jobs` has what the server tells.

const KEY := "k16.job"
const TINT: Dictionary[String, Color] = {"walker": Color("ff8a3c"), "electrician": Color("f2cf4a"), "poacher": Color("9fbf5f"), "feldsher": Color("e6ddd0")}

static var data: Dictionary = (load("res://jobs/professions.json") as JSON).data


static func ids() -> Array:
	return data.jobs.map(func(r: Dictionary) -> String: return r.id)


static func row(job: String) -> Dictionary:
	for r: Dictionary in data.jobs:
		if r.id == job:
			return r
	return {}


## [profession, specialization] of the last stamp, [] = he works as nobody.
static func chosen() -> Array:
	var words := Prefs.text(KEY).split(" ", false)
	return valid(words[0], words[1]) if words.size() == 2 else []


## The pair with names that exist, else [].
static func valid(job: String, spec: String) -> Array:
	var r := row(job)
	return [job, spec] if r and spec in r.specs else []


static func choose(job: String, spec: String) -> void:
	var pair := valid(job, spec)
	Prefs.put(KEY, " ".join(pair) if pair else "")


## The pictures of icons.json.
static func icon(job: String) -> String:
	return "prof.%s" % job


static func spec_icon(spec: String) -> String:
	return "spec.%s" % spec


## The icon of the work `k` of the server.
static func tool_icon(k: String) -> String:
	return {"lamp": "searchlight", "bag": "prof.feldsher", "lift": "spec.ambulance"}.get(k, k)


## How many of the 29 places have a stamp.
static func stamps(bits: int) -> int:
	var n := 0
	while bits:
		n += bits & 1
		bits >>= 1
	return n
