class_name DeployedBrandingBridge
extends Node

const ICON_SVG_PATH := "res://assets/branding/deployed_icon.svg"
const PROJECT_CFG_PATH := "res://project.godot"
const PRESETS_CFG_PATH := "res://export_presets.cfg"

signal branding_audited(report: Dictionary)

func load_brand_texture() -> Texture2D:
	if not ResourceLoader.exists(ICON_SVG_PATH):
		push_warning("Missing branding SVG at %s" % ICON_SVG_PATH)
		return null
	var res := ResourceLoader.load(ICON_SVG_PATH)
	return res as Texture2D

func audit_icon_wiring() -> Dictionary:
	var svg_exists := FileAccess.file_exists(ICON_SVG_PATH)
	var project_text := _read_text(PROJECT_CFG_PATH)
	var presets_text := _read_text(PRESETS_CFG_PATH)

	var has_app_icon := project_text.contains("config/icon=")
	var has_android_icon := presets_text.contains("launcher_icon") or presets_text.contains("icon")

	var report := {
		"svg_exists": svg_exists,
		"project_has_icon_key": has_app_icon,
		"preset_mentions_icon": has_android_icon,
		"recommended_project_keys": [
			'application/config/name="Deployed"',
			'application/config/icon="res://assets/branding/deployed_icon.svg"',
		],
	}
	branding_audited.emit(report)
	return report

func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	return txt
