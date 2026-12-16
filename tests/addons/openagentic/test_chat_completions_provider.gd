extends SceneTree

const T := preload("res://tests/_test_util.gd")

func _init() -> void:
	var ProviderScript = load("res://addons/openagentic/providers/OADeepSeekChatProvider.gd")
	var HttpScript = load("res://addons/openagentic/core/OAHttpConnect.gd")
	var OpenAgenticScript = load("res://addons/openagentic/OpenAgentic.gd")
	if ProviderScript == null or HttpScript == null or OpenAgenticScript == null:
		T.fail_and_quit(self, "Missing provider/http/OpenAgentic scripts")
		return

	var p = ProviderScript.new("https://api.deepseek.com/chat/completions", "sk-test", 0.7, 512)
	if not T.require_true(self, p.max_tokens == 512 and p._temperature == 0.7, "constructor options should be stored"):
		return
	var info: Dictionary = p._parse_base_url("https://api.deepseek.com/v1")
	if not T.require_true(self, str(info.get("host", "")) == "api.deepseek.com" and int(info.get("port", 0)) == 443, "base URL should parse host/port"):
		return

	var input: Array = [
		{"role": "user", "content": "hello"},
		{"type": "function_call", "call_id": "call_1", "name": "echo", "arguments": "{\"x\":1}"},
		{"type": "function_call_output", "call_id": "call_1", "output": "{\"ok\":true}"},
		{"role": "assistant", "content": "done"},
	]
	var msgs: Array = p._to_chat_messages(input, "system prompt")
	# system, user, assistant(tool_calls), tool, assistant(done)
	if not T.require_true(self, msgs.size() == 5, "expected 5 chat messages, got %d" % msgs.size()):
		return
	if not T.require_true(self, str(msgs[0].get("role", "")) == "system" and str(msgs[0].get("content", "")) == "system prompt", "instructions should become the system message"):
		return
	if not T.require_true(self, str(msgs[2].get("role", "")) == "assistant" and msgs[2].get("tool_calls") is Array and (msgs[2]["tool_calls"] as Array).size() == 1, "function_call should become assistant tool_calls"):
		return
	if not T.require_true(self, str(msgs[3].get("role", "")) == "tool" and str(msgs[3].get("tool_call_id", "")) == "call_1", "function_call_output should become a tool message"):
		return
	if not T.require_true(self, str(msgs[4].get("role", "")) == "assistant" and str(msgs[4].get("content", "")) == "done", "assistant text should be preserved"):
		return

	var tools: Array = p._to_chat_tools([{"type": "function", "name": "echo", "description": "echoes", "parameters": {"type": "object", "properties": {}}}])
	if not T.require_true(self, tools.size() == 1 and str(tools[0]["function"]["name"]) == "echo", "Responses-style tool schema should become Chat Completions tool schema"):
		return

	if not T.require_true(self, HttpScript.host_header("api.deepseek.com", "https", 443) == "api.deepseek.com", "default https port should be omitted from Host"):
		return
	if not T.require_true(self, HttpScript.host_header("example.com", "https", 8443) == "example.com:8443", "non-default port should be in Host"):
		return
	if not T.require_true(self, HttpScript.host_header("example.com", "http", 80) == "example.com", "default http port should be omitted from Host"):
		return

	var oa = OpenAgenticScript.new()
	oa.configure_deepseek("https://api.deepseek.com/chat/completions", "deepseek-flash", "sk-test", 0.5, 384)
	if not T.require_true(self, oa.provider != null and oa.provider is Object and str(oa.model) == "deepseek-flash" and int(oa.provider.max_tokens) == 384, "configure_deepseek should set provider and model"):
		oa.free()
		return
	oa.free()

	# Responses provider must remain constructible after adding the shared helper.
	var ResponsesScript = load("res://addons/openagentic/providers/OAOpenAIResponsesProvider.gd")
	var rp = ResponsesScript.new("https://example.com/v1", "authorization", "token", true)
	if not T.require_true(self, rp != null and rp._headers("example.com").has("host: example.com"), "Responses provider should accept an explicit Host header"):
		return
	T.pass_and_quit(self)
