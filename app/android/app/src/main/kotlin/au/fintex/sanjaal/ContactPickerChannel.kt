package au.fintex.sanjaal

import android.app.Activity
import android.content.Intent
import android.provider.ContactsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Opens the system contact picker and returns only the chosen contact's display
 * name. The address book is never listed, read in bulk or uploaded here, and no
 * phone number ever reaches the app. The platform grants access to the single
 * picked contact, so this needs no READ_CONTACTS permission and no prompt.
 */
class ContactPickerChannel(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "au.fintex.sanjaal/contact-picker").setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> {
                    if (pending != null) {
                        result.error("BUSY", "A contact picker is already open.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        pending = result
                        activity.startActivityForResult(
                            Intent(Intent.ACTION_PICK, ContactsContract.Contacts.CONTENT_URI), requestPick)
                    } catch (_: Exception) {
                        pending = null
                        result.error("PICKER_UNAVAILABLE", "This device has no contact picker.", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != requestPick) return
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        val name = try {
            activity.contentResolver.query(
                uri, arrayOf(ContactsContract.Contacts.DISPLAY_NAME), null, null, null
            )?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
        } catch (_: Exception) {
            null
        }
        result.success(name)
    }

    companion object {
        const val requestPick = 8941
    }
}
