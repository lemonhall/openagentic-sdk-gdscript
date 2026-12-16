extends RefCounted
class_name OADeepSeekChatProvider
## OpenAI-compatible Chat Completions provider (DeepSeek and compatible endpoints) for OpenAgentic.
## Translates Responses-style requests from OAAgentRuntime into Chat Completions calls,
## streams text deltas back as OpenAgentic provider events, and returns tool_calls.

const _OAHttpConnect := preload("res://addons/openagentic/core/OAHttpConnect.gd")

var name: String = "deepseek-chat"
var max_tokens: int = 260
var _base_url := ""
var _api_key := ""
var _temperature := 1.0


func _init(base_url: String, api_key: String, temperature: float = 1.0, max_tokens: int = 260) -> void:
	_base_url = base_url.strip_edges()
	_api_key = api_key.strip_edges()
	_temperature = temperature
	self.max_tokens = maxi(1, max_tokens)


func _tree() -> SceneTree:
	var ml := Engine.get_main_loop()
	return ml as SceneTree


func _parse_base_url(url: String) -> Dictionary:
	var u := url.strip_edges()
	var scheme := "https"
	var rest := u
	if u.begins_with("https://"):
		scheme = "https"
		rest = u.substr(8)
	elif u.begins_with("http://"):
		scheme = "http"
		rest = u.substr(7)
	var slash := rest.find("/")
	var hostport := rest if slash < 0 else rest.substr(0, slash)
	var prefix := "" if slash < 0 else rest.substr(slash)
	var host := hostport
	var port := 443 if scheme == "https" else 80
	var colon := hostport.find(":")
	if colon >= 0:
		host = hostport.substr(0, colon)
		port = int(hostport.substr(colon + 1))
	return {"scheme": scheme, "host": host, "port": port, "path": prefix}


func _flush_chat_pending(msgs: Array, state: Dictionary) -> void:
	var ptext := str(state.get("text", ""))
	var calls: Array = state.get("calls", [])
	if ptext == "" and calls.is_empty():
		return
	var am: Dictionary = {"role": "assistant"}
	if ptext != "":
		am["content"] = ptext
	if not calls.is_empty():
		am["tool_calls"] = calls
	msgs.append(am)
	state["text"] = ""
	state["calls"] = []


func _to_chat_messages(input_items: Array, instructions: String) -> Array:
	var msgs: Array = []
	if instructions.strip_edges() != "":
		msgs.append({"role": "system", "content": instructions})
	var state: Dictionary = {"text": "", "calls": []}
	for item0 in input_items:
		if not (item0 is Dictionary):
			continue
		var item: Dictionary = item0
		var typ := str(item.get("type", ""))
		if typ == "function_call":
			var calls: Array = state["calls"]
			calls.append({"id": str(item.get("call_id", "")), "type": "function", "function": {"name": str(item.get("name", "")), "arguments": str(item.get("arguments", "{}"))}})
		elif typ == "function_call_output":
			_flush_chat_pending(msgs, state)
			msgs.append({"role": "tool", "tool_call_id": str(item.get("call_id", "")), "content": str(item.get("output", ""))})
		elif item.has("role"):
			var role := str(item.get("role", "user"))
			var content = item.get("content", "")
			var text := ""
			if content is String:
				text = content
			elif content is Array:
				var parts: Array = []
				for p0 in content:
					if p0 is Dictionary and str(p0.get("type", "")) == "input_text":
						parts.append(str(p0.get("text", "")))
				text = "".join(PackedStringArray(parts))
			if role == "assistant":
				if not (state["calls"] as Array).is_empty():
					_flush_chat_pending(msgs, state)
				state["text"] = str(state.get("text", "")) + text
			else:
				_flush_chat_pending(msgs, state)
				msgs.append({"role": role, "content": text})
	_flush_chat_pending(msgs, state)
	return msgs


func _to_chat_tools(tools: Array) -> Array:
	var out: Array = []
	for t0 in tools:
		if not (t0 is Dictionary):
			continue
		var t: Dictionary = t0
		if str(t.get("type", "")) != "function":
			continue
		var f: Dictionary = {"name": str(t.get("name", "")), "parameters": t.get("parameters", {"type": "object", "properties": {}})}
		if str(t.get("description", "")) != "":
			f["description"] = str(t.get("description", ""))
		out.append({"type": "function", "function": f})
	return out


func _get_tool_field(tc: Dictionary, key: String, default_val):
	var fn = tc.get("function", {})
	if fn is Dictionary:
		return fn.get(key, default_val)
	return default_val


func stream(req: Dictionary, on_event: Callable) -> void:
	if _api_key == "":
		on_event.call({"type": "done", "error": "missing_api_key"})
		return
	var info := _parse_base_url(_base_url)
	var path := str(info.get("path", ""))
	if path == "" or path == "/":
		path = "/chat/completions"
	elif path.ends_with("/v1") or path.ends_with("/v1/"):
		path = path.rstrip("/") + "/chat/completions"
	elif not path.ends_with("/chat/completions"):
		path = path.rstrip("/") + "/chat/completions"
	var payload: Dictionary = {
		"model": str(req.get("model", "")),
		"messages": _to_chat_messages(req.get("input", []), str(req.get("instructions", ""))),
		"stream": true,
		"temperature": _temperature,
		"max_tokens": max_tokens,
	}
	var tools := _to_chat_tools(req.get("tools", []))
	if tools.size() > 0:
		payload["tools"] = tools
	var body := JSON.stringify(payload)
	var client := HTTPClient.new()
	var scheme := str(info.get("scheme", "https"))
	var host := str(info.get("host", ""))
	var port := int(info.get("port", 443))
	var connect_host := _OAHttpConnect.resolve_ipv4(host)
	var tls = _OAHttpConnect.tls_options(scheme, host, connect_host)
	var err := client.connect_to_host(connect_host, port, tls)
	if err != OK:
		on_event.call({"type": "done", "error": "connect_failed"})
		return
	var t0 := Time.get_ticks_msec()
	while true:
		client.poll()
		var st := client.get_status()
		if st == HTTPClient.STATUS_CONNECTED:
			break
		if st == HTTPClient.STATUS_CANT_CONNECT or st == HTTPClient.STATUS_CONNECTION_ERROR or st == HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			on_event.call({"type": "done", "error": "connection_error"})
			return
		if Time.get_ticks_msec() - t0 > 15000:
			on_event.call({"type": "done", "error": "connect_timeout"})
			return
		await _tree().process_frame
	var headers := PackedStringArray(["content-type: application/json", "accept: text/event-stream", "authorization: Bearer " + _api_key, "host: " + _OAHttpConnect.host_header(host, scheme, port)])
	var rerr := client.request(HTTPClient.METHOD_POST, path, headers, body)
	if rerr != OK:
		on_event.call({"type": "done", "error": "request_failed"})
		return
	while client.get_status() == HTTPClient.STATUS_REQUESTING:
		client.poll()
		await _tree().process_frame
	if not client.has_response():
		on_event.call({"type": "done", "error": "no_response"})
		return
	var code := client.get_response_code()
	if code >= 400:
		var eb := PackedByteArray()
		while client.get_status() == HTTPClient.STATUS_BODY:
			client.poll()
			var ch := client.read_response_body_chunk()
			if ch.size() == 0:
				await _tree().process_frame
				continue
			eb.append_array(ch)
			if eb.size() > 16000:
				break
		var etext := eb.get_string_from_utf8().strip_edges()
		var emsg := etext.left(600)
		var ed = JSON.parse_string(etext)
		if ed is Dictionary and ed.get("error") is Dictionary:
			emsg = str(ed["error"].get("message", emsg))
		on_event.call({"type": "done", "error": "http_%d: %s" % [code, emsg]})
		return
	var parser_buf := PackedByteArray()
	var raw_all := PackedByteArray()
	var tool_acc: Dictionary = {}
	var saw_delta := false
	var done := false
	var emitted_text := false
	var last_finish := ""
	var reasoning_chars := 0
	while client.get_status() == HTTPClient.STATUS_BODY and not done:
		client.poll()
		var chunk := client.read_response_body_chunk()
		if chunk.size() == 0:
			await _tree().process_frame
			continue
		parser_buf.append_array(chunk)
		raw_all.append_array(chunk)
		while true:
			var idx := parser_buf.find(10)
			if idx < 0:
				break
			var line_b := parser_buf.slice(0, idx + 1)
			parser_buf = parser_buf.slice(idx + 1, parser_buf.size())
			var line := line_b.get_string_from_utf8().strip_edges()
			if not line.begins_with("data:"):
				continue
			var data := line.substr(5).strip_edges()
			if data == "[DONE]":
				done = true
				break
			var obj = JSON.parse_string(data)
			if not (obj is Dictionary):
				continue
			saw_delta = true
			if obj.get("error") is Dictionary:
				on_event.call({"type": "done", "error": str(obj["error"].get("message", "upstream_error"))})
				return
			var choices = obj.get("choices", [])
			if not (choices is Array) or choices.size() <= 0:
				continue
			var ch0: Dictionary = choices[0]
			if str(ch0.get("finish_reason", "")) != "":
				last_finish = str(ch0.get("finish_reason", ""))
			var d = ch0.get("delta", {})
			if d is Dictionary:
				if str(d.get("reasoning_content", "")) != "":
					reasoning_chars += str(d.get("reasoning_content", "")).length()
				var cont = d.get("content", "")
				if cont is String and cont != "":
					emitted_text = true
					on_event.call({"type": "text_delta", "delta": cont})
				var tcs = d.get("tool_calls", null)
				if tcs is Array:
					for tc0 in tcs:
						if not (tc0 is Dictionary):
							continue
						var tc: Dictionary = tc0
						var tci := int(tc.get("index", 0))
						if not tool_acc.has(tci):
							tool_acc[tci] = {"id": "", "name": "", "args": ""}
						var acc: Dictionary = tool_acc[tci]
						if str(tc.get("id", "")) != "":
							acc["id"] = str(tc.get("id", ""))
						if _get_tool_field(tc, "name", "") != "":
							acc["name"] = str(acc.get("name", "")) + str(_get_tool_field(tc, "name", ""))
						if _get_tool_field(tc, "arguments", null) is String:
							acc["args"] = str(acc.get("args", "")) + str(_get_tool_field(tc, "arguments", ""))
	if not saw_delta:
		var txt := raw_all.get_string_from_utf8()
		var obj2 = JSON.parse_string(txt)
		if obj2 is Dictionary:
			if obj2.get("error") is Dictionary:
				on_event.call({"type": "done", "error": str(obj2["error"].get("message", "api_error"))})
				return
			var chs = obj2.get("choices", [])
			if chs is Array and chs.size() > 0:
				var m0 = chs[0].get("message", {})
				if m0 is Dictionary:
					if str(m0.get("content", "")) != "":
						emitted_text = true
						on_event.call({"type": "text_delta", "delta": str(m0.get("content", ""))})
					var tcs2 = m0.get("tool_calls", null)
					if tcs2 is Array:
						for i2 in tcs2.size():
							var tc2: Dictionary = tcs2[i2]
							tool_acc[i2] = {"id": str(tc2.get("id", "")), "name": str(_get_tool_field(tc2, "name", "")), "args": str(_get_tool_field(tc2, "arguments", "{}"))}
		else:
			on_event.call({"type": "done", "error": "invalid_response"})
			return
	for tk in tool_acc.keys():
		var a: Dictionary = tool_acc[tk]
		var args_obj: Dictionary = {}
		var parsed_args = JSON.parse_string(str(a.get("args", "{}")))
		if parsed_args is Dictionary:
			args_obj = parsed_args
		var tid := str(a.get("id", ""))
		if tid == "":
			tid = "call_%d" % int(tk)
		on_event.call({"type": "tool_call", "tool_call": {"tool_use_id": tid, "name": str(a.get("name", "")), "input": args_obj}})
	if not emitted_text and tool_acc.is_empty():
		on_event.call({"type": "done", "error": "empty_output(finish=%s,reasoning_chars=%d)" % [last_finish, reasoning_chars]})
		return
	on_event.call({"type": "done"})
