package com.touchkey.app.touchkey

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

data class MappingEntry(
    val id: String,
    val actionName: String,
    val keyCode: String,
    val gestureType: String, // tap, longPress, swipe, hold
    val x: Float,            // normalized 0.0..1.0
    val y: Float,            // normalized 0.0..1.0
    val endX: Float,         // normalized 0.0..1.0 (for swipe)
    val endY: Float,         // normalized 0.0..1.0 (for swipe)
    val size: Float,         // marker radius/size in dp
    val durationMs: Long,
    val enabled: Boolean,
    val requireShift: Boolean = false,
    val requireCtrl: Boolean = false,
    val requireAlt: Boolean = false
)

data class ControllerSettings(
    val inputSource: String = "both", // physical, scrcpy, both
    val overlayOpacity: Float = 0.75f,
    val buttonSize: Float = 48f,
    val mouseSensitivity: Float = 1.0f,
    val showTargetMarkers: Boolean = true,
    val autoStartOnBoot: Boolean = false
)

object TouchKeyStorage {
    private const val PREFS_NAME = "touchkey_prefs"
    private const val KEY_PROFILES = "profiles_json"
    private const val KEY_ACTIVE_PROFILE_ID = "active_profile_id"
    private const val KEY_SETTINGS = "settings_json"

    private fun prefs(context: Context): SharedPreferences {
        return context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    fun saveProfilesJson(context: Context, json: String) {
        prefs(context).edit().putString(KEY_PROFILES, json).apply()
    }

    fun loadProfilesJson(context: Context): String? {
        return prefs(context).getString(KEY_PROFILES, null)
    }

    fun saveActiveProfileId(context: Context, profileId: String) {
        prefs(context).edit().putString(KEY_ACTIVE_PROFILE_ID, profileId).apply()
    }

    fun loadActiveProfileId(context: Context): String? {
        return prefs(context).getString(KEY_ACTIVE_PROFILE_ID, null)
    }

    fun saveSettingsJson(context: Context, json: String) {
        prefs(context).edit().putString(KEY_SETTINGS, json).apply()
    }

    fun loadSettingsJson(context: Context): String? {
        return prefs(context).getString(KEY_SETTINGS, null)
    }

    fun loadSettings(context: Context): ControllerSettings {
        val raw = loadSettingsJson(context) ?: return ControllerSettings()
        return try {
            val obj = JSONObject(raw)
            ControllerSettings(
                inputSource = obj.optString("inputSource", "both"),
                overlayOpacity = obj.optDouble("overlayOpacity", 0.75).toFloat().coerceIn(0.1f, 1.0f),
                buttonSize = obj.optDouble("buttonSize", 48.0).toFloat().coerceIn(28f, 96f),
                mouseSensitivity = obj.optDouble("mouseSensitivity", 1.0).toFloat().coerceIn(0.2f, 3.0f),
                showTargetMarkers = obj.optBoolean("showTargetMarkers", true),
                autoStartOnBoot = obj.optBoolean("autoStartOnBoot", false)
            )
        } catch (_: Exception) {
            ControllerSettings()
        }
    }

    fun loadActiveMappings(context: Context): List<MappingEntry> {
        val rawProfiles = loadProfilesJson(context) ?: return emptyList()
        val activeId = loadActiveProfileId(context)
        return try {
            val arr = JSONArray(rawProfiles)
            var targetObj: JSONObject? = null
            for (i in 0 until arr.length()) {
                val p = arr.getJSONObject(i)
                if (activeId != null && p.optString("id") == activeId) {
                    targetObj = p
                    break
                }
            }
            if (targetObj == null && arr.length() > 0) {
                targetObj = arr.getJSONObject(0)
            }
            val mappingsArr = targetObj?.optJSONArray("mappings") ?: return emptyList()
            val list = ArrayList<MappingEntry>(mappingsArr.length())
            for (i in 0 until mappingsArr.length()) {
                val m = mappingsArr.getJSONObject(i)
                list.add(
                    MappingEntry(
                        id = m.optString("id", "m_$i"),
                        actionName = m.optString("actionName", "Action"),
                        keyCode = m.optString("keyCode", "").uppercase(),
                        gestureType = m.optString("gestureType", "tap"),
                        x = m.optDouble("x", 0.5).toFloat().coerceIn(0f, 1f),
                        y = m.optDouble("y", 0.5).toFloat().coerceIn(0f, 1f),
                        endX = m.optDouble("endX", m.optDouble("x", 0.5)).toFloat().coerceIn(0f, 1f),
                        endY = m.optDouble("endY", m.optDouble("y", 0.5)).toFloat().coerceIn(0f, 1f),
                        size = m.optDouble("size", 48.0).toFloat().coerceIn(24f, 120f),
                        durationMs = m.optLong("durationMs", 80L).coerceIn(20L, 5000L),
                        enabled = m.optBoolean("enabled", true),
                        requireShift = m.optBoolean("requireShift", false),
                        requireCtrl = m.optBoolean("requireCtrl", false),
                        requireAlt = m.optBoolean("requireAlt", false)
                    )
                )
            }
            list
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun upsertMappingInActiveProfile(context: Context, entry: MappingEntry) {
        val rawProfiles = loadProfilesJson(context) ?: return
        val activeId = loadActiveProfileId(context)
        try {
            val arr = JSONArray(rawProfiles)
            var targetIdx = -1
            for (i in 0 until arr.length()) {
                val p = arr.getJSONObject(i)
                if (activeId != null && p.optString("id") == activeId) {
                    targetIdx = i
                    break
                }
            }
            if (targetIdx == -1 && arr.length() > 0) targetIdx = 0
            if (targetIdx == -1) return

            val profileObj = arr.getJSONObject(targetIdx)
            val mappingsArr = profileObj.optJSONArray("mappings") ?: JSONArray()
            val entryJson = JSONObject().apply {
                put("id", entry.id)
                put("actionName", entry.actionName)
                put("keyCode", entry.keyCode.uppercase())
                put("gestureType", entry.gestureType)
                put("x", entry.x.toDouble())
                put("y", entry.y.toDouble())
                put("endX", entry.endX.toDouble())
                put("endY", entry.endY.toDouble())
                put("size", entry.size.toDouble())
                put("durationMs", entry.durationMs)
                put("enabled", entry.enabled)
                put("requireShift", entry.requireShift)
                put("requireCtrl", entry.requireCtrl)
                put("requireAlt", entry.requireAlt)
            }

            var replaced = false
            for (j in 0 until mappingsArr.length()) {
                val existing = mappingsArr.getJSONObject(j)
                if (existing.optString("id") == entry.id) {
                    mappingsArr.put(j, entryJson)
                    replaced = true
                    break
                }
            }
            if (!replaced) {
                mappingsArr.put(entryJson)
            }
            profileObj.put("mappings", mappingsArr)
            arr.put(targetIdx, profileObj)
            saveProfilesJson(context, arr.toString())
        } catch (_: Exception) {
        }
    }

    fun deleteMappingInActiveProfile(context: Context, mappingId: String) {
        val rawProfiles = loadProfilesJson(context) ?: return
        val activeId = loadActiveProfileId(context)
        try {
            val arr = JSONArray(rawProfiles)
            var targetIdx = -1
            for (i in 0 until arr.length()) {
                val p = arr.getJSONObject(i)
                if (activeId != null && p.optString("id") == activeId) {
                    targetIdx = i
                    break
                }
            }
            if (targetIdx == -1 && arr.length() > 0) targetIdx = 0
            if (targetIdx == -1) return

            val profileObj = arr.getJSONObject(targetIdx)
            val mappingsArr = profileObj.optJSONArray("mappings") ?: return
            val nextArr = JSONArray()
            for (j in 0 until mappingsArr.length()) {
                val existing = mappingsArr.getJSONObject(j)
                if (existing.optString("id") != mappingId) {
                    nextArr.put(existing)
                }
            }
            profileObj.put("mappings", nextArr)
            arr.put(targetIdx, profileObj)
            saveProfilesJson(context, arr.toString())
        } catch (_: Exception) {
        }
    }
}
