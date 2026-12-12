extends Node
## BioMech War — Automatic UPnP NAT Port Mapping Helper (v0.2.0).
##
## Runs Godot's built-in UPNP gateway discovery on a background Thread so the
## Start Menu never freezes while waiting up to 2 seconds for a home router to
## answer. Results are marshalled back onto the main thread with call_deferred().
##
## Headless / dedicated servers skip UPnP immediately because data-center hosts
## expose a public IP / firewall rule directly instead of a residential IGD router.

## Fired on the main thread when UPnP discovery + port mapping finishes (or skips).
signal upnp_finished(success: bool, external_ip: String, status_message: String)

const DISCOVER_TIMEOUT_MS: int = 2000
const DISCOVER_TTL: int = 2
const PORT_DESCRIPTION: String = "BioMech War"

var _thread: Thread = null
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

	# Ensure any previous worker thread is cleanly joined before starting a new one.
	_join_thread_if_started()

	_cancel_requested = false
	_request_seq += 1
	var req_id: int = _request_seq

	_thread = Thread.new()
	var err: Error = _thread.start(_discover_and_map_worker.bind(port, req_id))
	if err != OK:
		_thread = null
		upnp_finished.emit(false, "", "Could not start UPnP worker thread (%s)" % error_string(err))


## Removes the active UDP port mapping from the router, if one was created.
func unmap_port() -> void:
	_cancel_requested = true
	if _upnp != null and _mapped_port > 0:
		_upnp.delete_port_mapping(_mapped_port, "UDP")
	_mapped_port = 0
	_upnp = null


func _exit_tree() -> void:
	_cancel_requested = true
	_join_thread_if_started()
	if _upnp != null and _mapped_port > 0:
		_upnp.delete_port_mapping(_mapped_port, "UDP")
	_mapped_port = 0
	_upnp = null


func _join_thread_if_started() -> void:
	if _thread != null:
		if _thread.is_started():
			_thread.wait_to_finish()
		_thread = null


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
	_join_thread_if_started()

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
