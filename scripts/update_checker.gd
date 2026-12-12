extends Node
## BioMech War — Auto-Update Alert (v0.1.6).
##
## Asks GitHub once for the latest published release and, if its version is newer than
## GameConfig.APP_VERSION, emits `update_available`. The Start Menu (scripts/main.gd)
## preloads this script, adds it as a child, connects the signal and calls check_now().
##
## Everything here is best-effort: no network, a GitHub rate limit, or odd JSON are all
## silently ignored, so the menu works the same offline.
## Headless / dedicated servers skip the request entirely.

## Emitted when GitHub has a strictly newer release. `latest_tag` is the raw tag (e.g. "v0.1.7").
signal update_available(latest_tag: String, release_url: String)

const RELEASES_API_URL: String = "https://api.github.com/repos/Kodade/biomech-war/releases/latest"
## Where players download new builds (the site's download section).
const DOWNLOAD_URL: String = "https://biomechwar.kodade.com/#download"
const REQUEST_TIMEOUT: float = 8.0

var _http: HTTPRequest
var _busy: bool = false


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = REQUEST_TIMEOUT
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


## Starts the background check. Safe to call more than once (ignored while busy).
func check_now() -> void:
	if _busy or _http == null:
		return
	if DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		return
	var headers: PackedStringArray = PackedStringArray([
		"User-Agent: BioMechWar/" + GameConfig.APP_VERSION,
		"Accept: application/vnd.github+json",
	])
	var err: Error = _http.request(RELEASES_API_URL, headers, HTTPClient.METHOD_GET)
	_busy = err == OK


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	var tag: String = str(data.get("tag_name", "")).strip_edges()
	if tag == "":
		return
	if is_newer_version(tag, GameConfig.APP_VERSION):
		update_available.emit(tag, DOWNLOAD_URL)


## True when `remote` (e.g. "v0.1.7") is strictly newer than `local` (e.g. "0.1.6").
static func is_newer_version(remote: String, local: String) -> bool:
	var r: Array[int] = parse_semver(remote)
	var l: Array[int] = parse_semver(local)
	if r.is_empty() or l.is_empty():
		return false
	for i: int in range(3):
		if r[i] != l[i]:
			return r[i] > l[i]
	return false


## "v1.2.3" / "1.2.3-beta" -> [1, 2, 3]. Missing parts count as 0; garbage -> [].
static func parse_semver(version: String) -> Array[int]:
	var clean: String = version.strip_edges()
	if clean.begins_with("v") or clean.begins_with("V"):
		clean = clean.substr(1)
	# Drop pre-release / build suffixes like "-beta.1" or "+build5".
	var cut: int = clean.find("-")
	if cut >= 0:
		clean = clean.substr(0, cut)
	cut = clean.find("+")
	if cut >= 0:
		clean = clean.substr(0, cut)
	var parts: PackedStringArray = clean.split(".")
	var out: Array[int] = []
	var invalid: Array[int] = []
	for i: int in range(3):
		if i < parts.size():
			var part: String = parts[i]
			if not part.is_valid_int():
				return invalid
			out.append(part.to_int())
		else:
			out.append(0)
	return out
