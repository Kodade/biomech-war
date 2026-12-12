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

## Seconds before an HTTP request gives up. Keeps the menu responsive if the server is down.
const REQUEST_TIMEOUT: float = 8.0
## Every room code starts with this prefix (Sector 7).
const CODE_PREFIX: String = "S7-"

## What each in-flight request was for, so one completion handler can route the reply.
enum RequestKind { CREATE, RESOLVE, DELETE }


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Register a room on the server. Emits room_created or room_error.
func create_room(server_url: String, host_name: String, address: String, port: int) -> void:
	var body: Dictionary = {
		"host_name": host_name,
		"address": address,
		"port": port,
	}
	_send(RequestKind.CREATE, _base_url(server_url) + "/rooms", HTTPClient.METHOD_POST, JSON.stringify(body), "")


## Look up a room by code. Emits room_resolved or room_error.
func resolve_room(server_url: String, code: String) -> void:
	var clean: String = normalize_code(code)
	if not is_valid_code(clean):
		room_error.emit("\"%s\" is not a valid room code. Codes look like S7-4829." % code.strip_edges())
		return
	_send(RequestKind.RESOLVE, _base_url(server_url) + "/rooms/" + clean.uri_encode(), HTTPClient.METHOD_GET, "", clean)


## Remove a room (host leaving). Fire-and-forget: failures are only printed, never emitted,
## because the room expires on the server by itself anyway.
func delete_room(server_url: String, code: String) -> void:
	var clean: String = normalize_code(code)
	if not is_valid_code(clean):
		return
	_send(RequestKind.DELETE, _base_url(server_url) + "/rooms/" + clean.uri_encode(), HTTPClient.METHOD_DELETE, "", clean)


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

## Strips spaces and a trailing "/" so "http://host:8787/" + "/rooms" stays clean.
func _base_url(server_url: String) -> String:
	var url: String = server_url.strip_edges()
	while url.ends_with("/"):
		url = url.left(url.length() - 1)
	return url


func _send(kind: RequestKind, url: String, method: HTTPClient.Method, body: String, code: String) -> void:
	if not (url.begins_with("http://") or url.begins_with("https://")):
		_fail(kind, "Room server URL must start with http:// or https:// (got \"%s\")." % url)
		return

	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT
	add_child(http)
	# bind() passes the node + context to the handler; the node owns the connection, so
	# freeing the node also drops the connection — nothing can fire on a freed object.
	http.request_completed.connect(_on_request_completed.bind(http, kind, code), CONNECT_ONE_SHOT)

	var headers: PackedStringArray = PackedStringArray(["Accept: application/json"])
	if body != "":
		headers.append("Content-Type: application/json")
	var err: Error = http.request(url, headers, method, body)
	if err != OK:
		http.queue_free()
		_fail(kind, "Could not contact room server at %s (%s)." % [url, error_string(err)])


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray,
		body: PackedByteArray, http: HTTPRequest, kind: RequestKind, code: String) -> void:
	# Always clean up the one-shot request node first.
	http.queue_free()

	if result != HTTPRequest.RESULT_SUCCESS:
		_fail(kind, _describe_transport_error(result))
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	var data: Dictionary = parsed if parsed is Dictionary else {}

	if response_code < 200 or response_code >= 300:
		var server_msg: String = str(data.get("error", ""))
		if response_code == 404 and kind == RequestKind.RESOLVE:
			_fail(kind, "Room %s not found or expired. Ask the host for a fresh code." % code)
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

	var reply_code: String = str(data.get("code", code))
	var address: String = str(data.get("address", ""))
	var port_value: Variant = data.get("port", 0)
	var port: int = int(port_value) if (port_value is int or port_value is float) else 0
	if reply_code == "" or address == "" or port < 1 or port > 65535:
		_fail(kind, "Room server reply was missing code / address / port.")
		return

	match kind:
		RequestKind.CREATE:
			room_created.emit(reply_code, address, port)
		RequestKind.RESOLVE:
			room_resolved.emit(reply_code, address, port, str(data.get("host_name", "HOST")))


## Delete failures stay quiet (just a log line); create/resolve failures reach the UI.
func _fail(kind: RequestKind, message: String) -> void:
	if kind == RequestKind.DELETE:
		print("[RoomCodeClient] delete_room: ", message)
		return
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
