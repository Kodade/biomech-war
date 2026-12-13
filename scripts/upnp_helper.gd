extends Node
## BioMech War — Automatic UPnP NAT Port Mapping Helper (v0.2.0).
##
## Runs Godot's built-in UPNP gateway discovery on a background Thread so the
## Start Menu never freezes while waiting up to 2 seconds for a home router to
## answer. Results are marshalled back onto the main thread with call_deferred().
##
## Headless / dedicated servers skip UPnP immediately because data-center hosts
## expose a public IP / firewall rule directly instead of a residential IGD router.
##
## v0.2.3: the main thread NEVER blocks on Thread.wait_to_finish() while a worker is
## still discovering. Cancelled / superseded workers are "retired": they are marked
## cancelled, finish on their own, and are reaped in _process() once is_alive() is
## false (joining a finished thread returns immediately). Only app shutdown
## (_exit_tree) waits, because Godot requires every started Thread to be joined.

## Fired on the main thread when UPnP discovery + port mapping finishes (or skips).
signal upnp_finished(success: bool, external_ip: String, status_message: String)

const DISCOVER_TIMEOUT_MS: int = 2000
const DISCOVER_TTL: int = 2
const PORT_DESCRIPTION: String = "BioMech War"

## The worker for the CURRENT request (null when idle).
var _thread: Thread = null
## Workers that were cancelled or superseded but may still be running discovery.
var _retired_threads: Array[Thread] = []
var _upnp: UPNP = null
var _mapped_port: int = 0
var _cancel_requested: bool = false
var _request_seq: int = 0


## Starts asynchronous UPnP discovery + UDP port mapping for `port`.
## Safe to call multiple times; any previous mapping is removed first.
func map_port_async(port: int) -> void:
	unmap_port()

	if DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		upnp_finished.emit(false, "", "Dedicated/headless — use server public IP")
		return

	if port < 1 or port > 65535:
		upnp_finished.emit(false, "", "Invalid UDP port for UPnP mapping")
		return

	# Hand any still-running previous worker to the async reaper instead of blocking.
	_retire_current_thread()

	_cancel_requested = false
	_request_seq += 1
	var req_id: int = _request_seq

	_thread = Thread.new()
	var err: Error = _thread.start(_discover_and_map_worker.bind(port, req_id))
	if err != OK:
		_thread = null
		_reap_finished_threads()
		upnp_finished.emit(false, "", "Could not start UPnP worker thread (%s)" % error_string(err))


## Removes the active UDP port mapping from the router, if one was created.
## Any in-flight discovery is cancelled without waiting for it to finish.
func unmap_port() -> void:
	_cancel_requested = true
	_retire_current_thread()
	if _upnp != null and _mapped_port > 0:
		_upnp.delete_port_mapping(_mapped_port, "UDP")
	_mapped_port = 0
	_upnp = null


func _ready() -> void:
	set_process(false)


## Polls retired workers and joins only the ones that have already finished.
func _process(_delta: float) -> void:
	_reap_finished_threads()


func _exit_tree() -> void:
	# App shutdown: Godot requires every started Thread to be joined, so this is the
	# one place we accept waiting (worker discovery is bounded by DISCOVER_TIMEOUT_MS).
	_cancel_requested = true
	_retire_current_thread()
	for t in _retired_threads:
		if t.is_started():
			t.wait_to_finish()
	_retired_threads.clear()
	set_process(false)
	if _upnp != null and _mapped_port > 0:
		_upnp.delete_port_mapping(_mapped_port, "UDP")
	_mapped_port = 0
	_upnp = null


## Moves the current worker (if any) to the retired list and starts the reaper.
func _retire_current_thread() -> void:
	if _thread != null:
		if _thread.is_started():
			_retired_threads.append(_thread)
		_thread = null
	_reap_finished_threads()


## Joins retired workers whose function has returned (instant), keeps the rest, and
## turns per-frame polling on only while something is still running.
func _reap_finished_threads() -> void:
	var still_running: Array[Thread] = []
	for t in _retired_threads:
		if not t.is_started():
			continue
		if t.is_alive():
			still_running.append(t)
		else:
			t.wait_to_finish()
	_retired_threads = still_running
	set_process(not _retired_threads.is_empty())


## Runs on the background Thread. Never touches SceneTree nodes directly.
func _discover_and_map_worker(port: int, req_id: int) -> void:
	var upnp: UPNP = UPNP.new()
	var discover_res: int = upnp.discover(DISCOVER_TIMEOUT_MS, DISCOVER_TTL, "InternetGatewayDevice")
	if discover_res != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_finish_on_main_thread", req_id, false, "", "UPnP gateway discovery failed (code %d)" % discover_res, null, 0)
		return

	var gateway: UPNPDevice = upnp.get_gateway()
	if gateway == null or not gateway.is_valid_gateway():
		call_deferred("_finish_on_main_thread", req_id, false, "", "No valid UPnP Internet Gateway Device found", null, 0)
		return

	# Cancelled (or superseded) while discovery ran: exit early without touching the
	# router. These are plain int/bool reads, which is safe enough for a hint.
	if _cancel_requested or req_id != _request_seq:
		call_deferred("_finish_on_main_thread", req_id, false, "", "UPnP request cancelled", null, 0)
		return

	var map_res: int = upnp.add_port_mapping(port, port, PORT_DESCRIPTION, "UDP")
	if map_res != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_finish_on_main_thread", req_id, false, "", "UPnP port mapping refused (code %d)" % map_res, null, 0)
		return

	var external_ip: String = upnp.query_external_address().strip_edges()
	if external_ip.is_empty() or not external_ip.is_valid_ip_address():
		upnp.delete_port_mapping(port, "UDP")
		call_deferred("_finish_on_main_thread", req_id, false, "", "UPnP mapped port but router did not return a valid external IP", null, 0)
		return

	call_deferred("_finish_on_main_thread", req_id, true, external_ip, "INTERNET READY (UPnP)", upnp, port)


## Executes safely on the main thread via call_deferred().
func _finish_on_main_thread(
	req_id: int,
	success: bool,
	external_ip: String,
	status_message: String,
	upnp_obj: UPNP,
	mapped_port: int
) -> void:
	# The worker queued this call as its last action, so it is finishing (or done).
	# Never join here directly: req_id may belong to a retired worker while _thread is
	# a NEWER request still discovering. Retire the current worker only if this result
	# is for it, then let the reaper join whatever has actually finished.
	if req_id == _request_seq and _thread != null:
		_retire_current_thread()
	else:
		_reap_finished_threads()

	# If unmap_port() or a newer map_port_async() ran while we were discovering, clean up quietly.
	if _cancel_requested or req_id != _request_seq:
		if success and upnp_obj != null and mapped_port > 0:
			upnp_obj.delete_port_mapping(mapped_port, "UDP")
		return

	if success and upnp_obj != null and mapped_port > 0:
		_upnp = upnp_obj
		_mapped_port = mapped_port
	else:
		_upnp = null
		_mapped_port = 0

	upnp_finished.emit(success, external_ip, status_message)
