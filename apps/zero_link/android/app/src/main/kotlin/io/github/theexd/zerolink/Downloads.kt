package io.github.theexd.zerolink

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.MediaStore.Downloads.DISPLAY_NAME
import android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI
import android.provider.MediaStore.Downloads.IS_PENDING
import androidx.annotation.Keep
import androidx.annotation.RequiresApi

/** The Downloads that all apps share. `rust/src/android.rs` calls it from any thread. */
@Keep
object Downloads {
    private lateinit var context: Context
    private val files get() = context.contentResolver

    private external fun register()

    fun attach(context: Context) {
        this.context = context
        register()
    }

    /** -1 where apps may not write there without a permission for all files. */
    fun create(name: String): Long {
        if (Build.VERSION.SDK_INT < 29) return -1
        val file = ContentValues().apply {
            put(DISPLAY_NAME, name)
            // Only this app sees it until it is complete.
            put(IS_PENDING, 1)
        }
        return ContentUris.parseId(files.insert(EXTERNAL_CONTENT_URI, file)!!)
    }

    @RequiresApi(29)
    fun open(id: Long): Int = files.openFileDescriptor(uri(id), "rw")!!.detachFd()

    @RequiresApi(29)
    fun finish(id: Long) {
        check(files.update(uri(id), ContentValues().apply { put(IS_PENDING, 0) }, null, null) == 1)
    }

    @RequiresApi(29)
    fun discard(id: Long) {
        files.delete(uri(id), null, null)
    }

    @RequiresApi(29)
    private fun uri(id: Long): Uri = ContentUris.withAppendedId(EXTERNAL_CONTENT_URI, id)
}
