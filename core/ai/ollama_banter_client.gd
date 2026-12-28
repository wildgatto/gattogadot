class_name OllamaBanterClient
extends Node

## Optional, OFF-by-default local Ollama live banter client.
## Uses non-blocking HTTPRequest with a 3.0s timeout.
## Silently falls back to curated built-in persona lines if disabled,
## running headless, unreachable, busy, or timed out.

const SETTINGS_PATH: String = "user://settings.cfg"
const DEFAULT_ENDPOINT: String = "http://localhost:11434"
const DEFAULT_MODEL: String = "gemma4:12b"
const REQUEST_TIMEOUT_SEC: float = 3.0

var enabled: bool = false
var endpoint: String = DEFAULT_ENDPOINT
var model: String = DEFAULT_MODEL

var _http: HTTPRequest = null
var _busy: bool = false
var _active_callback: Callable = Callable()
var _active_fallback: String = ""


func _ready() -> void:
	add_to_group("ollama_banter_client")
	load_settings()
	_ensure_http()


func _ensure_http() -> void:
	if _http != null and is_instance_valid(_http):
		return
	_http = HTTPRequest.new()
	_http.name = "OllamaHTTPRequest"
	_http.timeout = REQUEST_TIMEOUT_SEC
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		enabled = false
		endpoint = DEFAULT_ENDPOINT
		model = DEFAULT_MODEL
		return
	enabled = bool(cfg.get_value("ai", "ollama_banter_enabled", false))
	var ep := str(cfg.get_value("ai", "ollama_endpoint", DEFAULT_ENDPOINT)).strip_edges()
	endpoint = ep if not ep.is_empty() else DEFAULT_ENDPOINT
	var mdl := str(cfg.get_value("ai", "ollama_model", DEFAULT_MODEL)).strip_edges()
	model = mdl if not mdl.is_empty() else DEFAULT_MODEL


func configure(p_enabled: bool, p_endpoint: String, p_model: String) -> void:
	enabled = p_enabled
	var ep := p_endpoint.strip_edges()
	endpoint = ep if not ep.is_empty() else DEFAULT_ENDPOINT
	var mdl := p_model.strip_edges()
	model = mdl if not mdl.is_empty() else DEFAULT_MODEL


func is_available() -> bool:
	return enabled and not endpoint.is_empty() and not model.is_empty() and DisplayServer.get_name() != "headless"


func is_busy() -> bool:
	return _busy


func request_banter(persona_name: String, persona_role: String, context_prompt: String, fallback_line: String, callback: Callable) -> void:
	if not is_available() or _busy:
		if callback.is_valid():
			callback.call(fallback_line)
		return

	_ensure_http()
	var base := endpoint.trim_suffix("/")
	var url := "%s/api/generate" % base
	var full_prompt := (
		"You are %s (%s) in an original cel-shaded sci-fi satire action game. "
		+ "Respond with exactly ONE short witty in-character sentence (max 18 words). No quotes, no hashtags, no markdown. "
		+ "Context: %s"
	) % [persona_name, persona_role, context_prompt]

	var body := JSON.stringify({
		"model": model,
		"prompt": full_prompt,
		"stream": false,
		"options": {
			"num_predict": 42,
			"temperature": 0.85,
		},
	})
	var headers := PackedStringArray(["Content-Type: application/json"])

	_busy = true
	_active_callback = callback
	_active_fallback = fallback_line
	var err := _http.request(url, headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_finish_with(fallback_line)


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var fallback := _active_fallback
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_finish_with(fallback)
		return
	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_finish_with(fallback)
		return
	var line := _sanitize_line(str((parsed as Dictionary).get("response", "")))
	if line.is_empty():
		_finish_with(fallback)
		return
	_finish_with(line)


func _sanitize_line(raw: String) -> String:
	var clean := raw.replace("\r", " ").replace("\n", " ").strip_edges()
	while clean.begins_with("\"") or clean.begins_with("'"):
		clean = clean.substr(1).strip_edges()
	while clean.ends_with("\"") or clean.ends_with("'"):
		clean = clean.substr(0, clean.length() - 1).strip_edges()
	if clean.length() > 140:
		var cut := clean.rfind(".", 140)
		if cut > 20:
			clean = clean.substr(0, cut + 1)
		else:
			clean = clean.substr(0, 137).strip_edges() + "..."
	return clean


func _finish_with(line: String) -> void:
	var cb := _active_callback
	_active_callback = Callable()
	_active_fallback = ""
	_busy = false
	if cb.is_valid():
		cb.call(line)


func _exit_tree() -> void:
	if _http != null and is_instance_valid(_http):
		_http.cancel_request()
	_busy = false
	_active_callback = Callable()
	_active_fallback = ""
