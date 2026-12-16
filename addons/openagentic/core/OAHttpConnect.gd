extends RefCounted
class_name OAHttpConnect
## Shared HTTPClient connection helpers for providers.
##
## Godot 4.7's HTTPClient may resolve a hostname to an unreachable IPv6 address
## first and stay in STATUS_CONNECTING until timeout. Resolve an IPv4 address
## explicitly, connect to it, and keep the original hostname for TLS SNI and
## certificate validation (common_name_override). Send the real Host header too.

static func resolve_ipv4(host: String) -> String:
	var h := host.strip_edges()
	if h == "":
		return ""
	var ip := IP.resolve_hostname(h, IP.TYPE_IPV4).strip_edges()
	return ip if ip != "" else h


static func tls_options(scheme: String, hostname: String, connect_host: String):
	if scheme != "https":
		return null
	if hostname != "" and connect_host != hostname:
		return TLSOptions.client(null, hostname)
	return TLSOptions.client()


static func host_header(host: String, scheme: String, port: int) -> String:
	var h := host
	if (scheme == "https" and port != 443) or (scheme == "http" and port != 80):
		h += ":%d" % port
	return h
