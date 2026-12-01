@tool
extends EditorPlugin
## Adds the VoidAds AAR, the Google Mobile Ads / UMP dependencies and the
## AdMob application id to Gradle Android exports.

var _export: VoidAdsExport


func _enter_tree() -> void:
	_export = VoidAdsExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class VoidAdsExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "VoidAds"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["void_ads/bin/void_ads.aar"])

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([
			"com.google.android.gms:play-services-ads:25.5.0",
			"com.google.android.ump:user-messaging-platform:4.0.0",
		])

	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		var cfg: GDScript = load("res://game/data/ads_config.gd")
		return '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s"/>\n' % cfg.APP_ID
