class_name RoomCodeClient
extends Node
## BioMech War — Room Code Client (Milestone 6B).
##
## Talks to the tiny room-code server in relay-server/ over plain HTTP + JSON so a host
## can turn "my IP and port" into a short code like S7-4829 that friends type to join.
##
## HOW IT WORKS (beginner overview)
##   * create_room()  -> POST   <server>/rooms         { host_name, address, port }
##   * resolve_room() -> GET    <server>/rooms/<CODE>
##   * delete_room()  -> DELETE <server>/rooms/<CODE>
##   v0.2.0 server directory:
##   * register_room()     -> POST <server>/rooms  (same as create_room, + optional metadata)
##   * heartbeat_room()    -> POST <server>/rooms/<CODE>/heartbeat  (refresh TTL + metadata)
##   * list_public_rooms() -> GET  <server>/rooms  (public rooms only -> rooms_listed)
##   Each call spawns its own short-lived HTTPRequest child node. When the request
##   finishes (success, error, or 8 s timeout) the handler reads the result and frees the
##   node, so nothing is left dangling — no SceneTreeTimer lambdas, no leaked nodes.
##
## The server only stores the mapping code -> address:port. The actual game traffic still
## goes straight from client to host over ENet (see network_manager.gd).

## Host side: the server registered our room and handed back a code.
signal room_created(code: String, address: String, port: int)
## Joiner side: the server told us where the room with this code lives.
signal room_resolved(code: String, address: String, port: int, host_name: String)
## Anything went wrong (server offline, bad code, non-2xx reply, garbage JSON, ...).
signal room_error(message: String)
## v0.2.0: the public server directory came back (Array of Dictionaries, one per room:
## code, host_name, map_id, game_mode, bot_difficulty, players, max_players,
## is_dedicated, internet_ready, updated_at).
signal rooms_listed(rooms: Array)
## v0.2.0: a heartbeat refreshed our room's TTL on the server.
signal room_heartbeat_ok(code: String)
## v0.2.0: a list / heartbeat request failed. Kept separate from room_error so a failed
## background heartbeat or browser refresh never looks like a failed host/join attempt.
signal request_failed(err: String)

## Seconds before an HTTP request gives up. Keeps the menu responsive if the server is down.
const REQUEST_TIMEOUT: float = 8.0
## Every room code starts with this prefix (Sector 7).
const CODE_PREFIX: String = "S7-"

## What each in-flight request was for, so one completion handler can route the reply.
enum RequestKind { CREATE, RESOLVE, DELETE, HEARTBEAT, LIST }

## Optional room metadata keys forwarded to the server (anything else is ignored).
const METADATA_KEYS: Array[String] = [
	"host_name", "address", "map_id", "game_mode", "bot_difficulty", "players", "max_players",
	"public", "is_dedicated", "internet_ready", "state", "joinable", "lan_ip", "public_ip", "host",
]

## Only one directory request at a time; extra list_public_rooms() calls while one is in
## flight are ignored (its rooms_listed will answer them all).
var _list_in_flight: bool = false

## Private per-room management tokens issued on POST /rooms (normalized code -> host_token).
## Required as `Authorization: Bearer <token>` on heartbeat and delete mutations.
var _host_tokens: Dictionary = {}

# Only the latest host or join attempt can publish results, even on same-code retries.
var _generation: int = 0


func cancel_pending_request() -> void:
	_generation += 1


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Register a room on the server. Emits room_created or room_error.
## `metadata` (optional) may carry host_name, address, map_id, game_mode, bot_difficulty,
## players, max_players, public, is_dedicated, internet_ready, state, joinable (see METADATA_KEYS).
func create_room(server_url: String, host_name: String, address: String, port: int,
		metadata: Dictionary = {}) -> void:
	_generation += 1
	var body: Dictionary = build_registration_payload(host_name, address, port, metadata)
	_send(RequestKind.CREATE, _base_url(server_url) + "/rooms", HTTPClient.METHOD_POST, JSON.stringify(body), "")


## v0.2.0 name for create_room() — identical arguments and signals (room_created / room_error).
func register_room(server_url: String, host_name: String, address: String, port: int,
		metadata: Dictionary = {}) -> void:
	create_room(server_url, host_name, address, port, metadata)


## Keep a hosted room alive (the server forgets rooms after 30 minutes without one) and
## optionally update its metadata, e.g. {"players": 3, "map_id": "foundry", "address": "203.0.113.5"}.
## Emits room_heartbeat_ok or request_failed.
func heartbeat_room(server_url: String, code: String, metadata: Dictionary = {}, host_token: String = "") -> void:
	var clean: String = normalize_code(code)
	if clean == "":
		request_failed.emit("Cannot send a heartbeat without a room code.")
		return
	var token: String = host_token.strip_edges()
	if token == "":
		token = get_host_token(clean)
	var body: Dictionary = build_heartbeat_payload(metadata)
	_send(RequestKind.HEARTBEAT, _base_url(server_url) + "/rooms/" + clean.uri_encode() + "/heartbeat",
			HTTPClient.METHOD_POST, JSON.stringify(body), clean, token)


## Fetch the public server directory. Emits rooms_listed(rooms) or request_failed(err).
## `server_url` defaults to GameConfig.room_server_url.
func list_public_rooms(server_url: String = "") -> void:
	if _list_in_flight:
		return
	var url: String = server_url if server_url.strip_edges() != "" else GameConfig.room_server_url
	_list_in_flight = true
	_send(RequestKind.LIST, _base_url(url) + "/rooms", HTTPClient.METHOD_GET, "", "")


## Look up a room by code. Emits room_resolved or room_error.
func resolve_room(server_url: String, code: String) -> void:
	_generation += 1
	var clean: String = normalize_code(code)
	if not is_valid_code(clean):
		room_error.emit("\"%s\" is not a valid room code. Codes look like S7-4829." % code.strip_edges())
		return
	_send(RequestKind.RESOLVE, _base_url(server_url) + "/rooms/" + clean.uri_encode(), HTTPClient.METHOD_GET, "", clean)


## Remove a room (host leaving). Fire-and-forget: failures are only printed, never emitted,
## because the room expires on the server by itself anyway.
func delete_room(server_url: String, code: String, host_token: String = "") -> void:
	var clean: String = normalize_code(code)
	if not is_valid_code(clean):
		return
	var token: String = host_token.strip_edges()
	if token == "":
		token = get_host_token(clean)
	_host_tokens.erase(clean)
	_send(RequestKind.DELETE, _base_url(server_url) + "/rooms/" + clean.uri_encode(),
			HTTPClient.METHOD_DELETE, "", clean, token)


## Returns the stored host management token for `code`, or "" if unknown.
func get_host_token(code: String) -> String:
	var clean: String = normalize_code(code)
	if clean == "":
		return ""
	return str(_host_tokens.get(clean, ""))


## Clears the stored host management token for `code`.
func clear_host_token(code: String) -> void:
	var clean: String = normalize_code(code)
	if clean != "":
		_host_tokens.erase(clean)


## Single clean typed registration payload builder shared by create_room / register_room.
func build_registration_payload(host_name: String, address: String, port: int,
		metadata: Dictionary = {}) -> Dictionary:
	var body: Dictionary = {}
	_merge_metadata(body, metadata)
	if host_name.strip_edges() != "":
		body["host_name"] = host_name.strip_edges()
	elif not body.has("host_name"):
		body["host_name"] = host_name
	var clean_addr: String = address.strip_edges()
	if clean_addr != "":
		body["address"] = clean_addr
	elif not body.has("address"):
		body["address"] = ""
	body["port"] = port
	return body


## Single clean typed heartbeat payload builder (keeps allowlisted keys including `address`).
func build_heartbeat_payload(metadata: Dictionary = {}) -> Dictionary:
	var body: Dictionary = {}
	_merge_metadata(body, metadata)
	return body


## "  s7-4829 " -> "S7-4829", and a bare "4829" -> "S7-4829".
static func normalize_code(code: String) -> String:
	var clean: String = code.strip_edges().to_upper()
	if clean.length() == 4 and not clean.begins_with(CODE_PREFIX):
		clean = CODE_PREFIX + clean
	return clean


## True for "S7-" followed by exactly 4 letters/digits.
static func is_valid_code(code: String) -> bool:
	if code.length() != CODE_PREFIX.length() + 4 or not code.begins_with(CODE_PREFIX):
		return false
	for ch in code.substr(CODE_PREFIX.length()):
		var is_digit: bool = ch >= "0" and ch <= "9"
		var is_letter: bool = ch >= "A" and ch <= "Z"
		if not is_digit and not is_letter:
			return false
	return true


# ---------------------------------------------------------------------------
# HTTP plumbing
# ---------------------------------------------------------------------------

## Copies the known metadata keys from `metadata` into the JSON `body`.
func _merge_metadata(body: Dictionary, metadata: Dictionary) -> void:
	for key: String in METADATA_KEYS:
		if not metadata.has(key):
			continue
		if key == "address" or key == "host":
			var addr: String = str(metadata[key]).strip_edges()
			if addr != "":
				body[key] = addr
		else:
			body[key] = metadata[key]

## Strips spaces and a trailing "/" so "http://host:8787/" + "/rooms" stays clean.
func _base_url(server_url: String) -> String:
	var url: String = server_url.strip_edges()
	while url.ends_with("/"):
		url = url.left(url.length() - 1)
	return url


func _send(kind: RequestKind, url: String, method: HTTPClient.Method, body: String, code: String,
		host_token: String = "") -> void:
	if not (url.begins_with("http://") or url.begins_with("https://")):
		_fail(kind, "Room server URL must start with http:// or https:// (got \"%s\")." % url)
		return

	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT
	add_child(http)
	# bind() passes the node + context to the handler; the node owns the connection, so
	# freeing the node also drops the connection — nothing can fire on a freed object.
	http.request_completed.connect(_on_request_completed.bind(http, kind, code, _generation, url), CONNECT_ONE_SHOT)

	var headers: PackedStringArray = PackedStringArray(["Accept: application/json"])
	if body != "":
		headers.append("Content-Type: application/json")
	if host_token != "":
		headers.append("Authorization: Bearer " + host_token)
	var err: Error = http.request(url, headers, method, body)
	if err != OK:
		http.queue_free()
		_fail(kind, "Could not contact room server at %s (%s)." % [url, error_string(err)])


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray,
		body: PackedByteArray, http: HTTPRequest, kind: RequestKind, code: String,
		generation: int, url: String) -> void:
	# Always clean up the one-shot request node first.
	http.queue_free()
	if kind == RequestKind.LIST:
		_list_in_flight = false

	var stale := generation != _generation and kind in [RequestKind.CREATE, RequestKind.RESOLVE, RequestKind.HEARTBEAT]
	if result != HTTPRequest.RESULT_SUCCESS:
		if not stale:
			_fail(kind, _describe_transport_error(result))
		return

	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(body.get_string_from_utf8()) == OK else null
	var data: Dictionary = parsed if parsed is Dictionary else {}

	if stale:
		# Delete an obsolete registration at its original endpoint. Never touch the
		# current token cache, even if both directories issued the same code.
		if kind == RequestKind.CREATE and response_code >= 200 and response_code < 300:
			var old_code := normalize_code(str(data.get("code", "")))
			if is_valid_code(old_code):
				_send(RequestKind.DELETE, url + "/" + old_code, HTTPClient.METHOD_DELETE,
						"", old_code, str(data.get("host_token", "")))
		return

	if response_code < 200 or response_code >= 300:
		var server_msg: String = str(data.get("error", ""))
		if response_code == 404 and kind == RequestKind.RESOLVE:
			_fail(kind, "Room %s not found or expired. Ask the host for a fresh code." % code)
		elif response_code == 404 and kind == RequestKind.HEARTBEAT:
			_fail(kind, "Room %s expired on the server (heartbeat 404)." % code)
		elif server_msg != "":
			_fail(kind, "Room server error %d: %s" % [response_code, server_msg])
		else:
			_fail(kind, "Room server replied with HTTP %d." % response_code)
		return

	if kind == RequestKind.DELETE:
		return  # Nothing to report; the host has already left.

	if not (parsed is Dictionary):
		_fail(kind, "Room server sent an invalid reply (expected JSON object).")
		return

	if kind == RequestKind.HEARTBEAT:
		room_heartbeat_ok.emit(code)
		return

	if kind == RequestKind.LIST:
		var rooms_value: Variant = data.get("rooms", null)
		if not (rooms_value is Array):
			_fail(kind, "Room server sent an invalid directory reply (missing rooms list).")
			return
		var rooms: Array = []
		for entry: Variant in rooms_value:
			if entry is Dictionary:
				rooms.append(entry)
		rooms_listed.emit(rooms)
		return

	var reply_code: String = str(data.get("code", code))
	var address: String = str(data.get("address", ""))
	var port_value: Variant = data.get("port", 0)
	var port: int = int(port_value) if (port_value is int or port_value is float) else 0
	if reply_code == "" or address == "" or port < 1 or port > 65535:
		_fail(kind, "Room server reply was missing code / address / port.")
		return

	match kind:
		RequestKind.CREATE:
			var issued_token: String = str(data.get("host_token", "")).strip_edges()
			if issued_token != "":
				_host_tokens[normalize_code(reply_code)] = issued_token
			room_created.emit(reply_code, address, port)
		RequestKind.RESOLVE:
			room_resolved.emit(reply_code, address, port, str(data.get("host_name", "HOST")))


## Delete failures stay quiet (just a log line); create/resolve failures reach the UI via
## room_error; heartbeat/list failures go to request_failed.
func _fail(kind: RequestKind, message: String) -> void:
	match kind:
		RequestKind.DELETE:
			print("[RoomCodeClient] delete_room: ", message)
		RequestKind.HEARTBEAT, RequestKind.LIST:
			if kind == RequestKind.LIST:
				_list_in_flight = false
			request_failed.emit(message)
		_:
			room_error.emit(message)


func _describe_transport_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:
			return "Room server did not answer within %d seconds." % int(REQUEST_TIMEOUT)
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Room server is unreachable (is it running?)."
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "Could not resolve the room server's hostname."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Secure (TLS) connection to the room server failed."
		_:
			return "Room server request failed (HTTPRequest result %d)." % result
