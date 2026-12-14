extends Node
## Autoload "WebProbe". A tiny test hook. It is switched on by adding ?probe to the page address in a
## browser (or --probe on the command line) and then PerfGovernor prints the frame rate, quality tier and
## draw calls to the console every two seconds. Players never see it.

var enabled := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a) == "--probe":
			enabled = true
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("window.location.search", true)
		if typeof(q) == TYPE_STRING and String(q).contains("probe"):
			enabled = true
	if enabled:
		print("PROBE enabled")
