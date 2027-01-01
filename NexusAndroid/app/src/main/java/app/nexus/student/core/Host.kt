package app.nexus.student.core

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import app.nexus.student.school.SchoolWeb
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** What the core asks of Android: a safe place for its key, and the folder the student chose in the system's own picker. */
class Host(private val c: Context) {
    /** Null: not there. An exception: it failed. */
    @Suppress("unused") fun ask(op: ByteArray, name: ByteArray, data: ByteArray): ByteArray? {
        val n = String(name)
        return when (String(op)) {
            "secret.get" -> secret(n)
            "secret.set" -> { keep(n, data); empty }
            "google.pass" -> app.nexus.student.system.Google.again(c, n)?.toByteArray()
            "google.days" -> app.nexus.student.system.Google.again(c, n, app.nexus.student.system.Want.DAYS)?.toByteArray()
            "google.export" -> app.nexus.student.system.Google.again(c, n, app.nexus.student.system.Want.EXPORT)?.toByteArray()
            "secret.drop" -> { prefs.edit().remove(n).commit(); empty }
            "school.run" -> SchoolWeb.run(c, n.substringBefore('\n'), n.substringAfter('\n'), JSONObject(String(data))).toString().toByteArray()
            "school.page" -> SchoolWeb.page(c, n.substringBefore('\n'), n.substringAfter('\n'), JSONObject(String(data))).toString().toByteArray()
            "school.forget" -> { android.os.Handler(android.os.Looper.getMainLooper()).post { SchoolWeb.forget(c, n) }; empty }
            else -> folder(String(op), n.substringBefore('\n'), n.substringAfter('\n'), data)
        }
    }
    private val empty = ByteArray(0)

    // Encrypted with a key that never leaves the Keystore. What is stored is no use on another device, so it is not backed up either (xml/backup.xml).
    private val prefs get() = c.getSharedPreferences("secrets", Context.MODE_PRIVATE)
    private fun key(): SecretKey {
        val s = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (s.getKey("nexus", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder("nexus", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256).build())
        }.generateKey()
    }
    private fun keep(n: String, d: ByteArray) {
        val x = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()); updateAAD(n.toByteArray()) }
        if (!prefs.edit().putString(n, Base64.encodeToString(x.iv + x.doFinal(d), Base64.NO_WRAP)).commit()) error("not kept")
    }
    private fun secret(n: String): ByteArray? {
        val b = Base64.decode(prefs.getString(n, null) ?: return null, Base64.NO_WRAP)
        return Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, b, 0, 12)); updateAAD(n.toByteArray()) }.doFinal(b, 12, b.size - 12)
    }

    // The exchange folder: a tree of the Storage Access Framework, so Google Drive, OneDrive, Nextcloud or a folder of the device.
    private data class Entry(val id: String, val name: String, val size: Long, val at: Long)
    private fun list(tree: Uri): List<Entry> {
        val kids = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree)); val out = mutableListOf<Entry>()
        c.contentResolver.query(kids, arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED), null, null, null)?.use { q -> while (q.moveToNext()) out += Entry(q.getString(0), q.getString(1) ?: "", q.getLong(2), q.getLong(3)) } ?: error("The folder could not be opened.")
        return out
    }
    private fun folder(op: String, where: String, name: String, data: ByteArray): ByteArray? {
        val tree = Uri.parse(where); val r = c.contentResolver; val all = list(tree)
        fun uri(e: Entry) = DocumentsContract.buildDocumentUriUsingTree(tree, e.id)
        val it = all.firstOrNull { e -> e.name == name }
        return when (op) {
            "folder.names" -> all.joinToString("\n") { e -> e.name }.toByteArray()
            "folder.glance" -> all.filter { e -> e.name != name }.sortedBy { e -> e.name }.joinToString("\n") { e -> "${e.name} ${e.size} ${e.at}" }.toByteArray()
            "folder.read" -> it?.let { e -> r.openInputStream(uri(e))?.use { s -> s.readBytes() } }
            "folder.write" -> {
                // Many places cannot rename, so a file is written in place. One that was cut short does not open with the key and is written again next time.
                val to = it?.let(::uri) ?: DocumentsContract.createDocument(r, DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree)), "application/octet-stream", name) ?: error("not made")
                (r.openOutputStream(to, "wt") ?: error("not opened")).use { s -> s.write(data) }; empty
            }
            "folder.remove" -> it?.let { e -> DocumentsContract.deleteDocument(r, uri(e)); empty }
            else -> error("unknown")
        }
    }
}
