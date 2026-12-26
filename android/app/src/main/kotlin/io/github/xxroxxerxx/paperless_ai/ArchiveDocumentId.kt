package io.github.xxroxxerxx.paperless_ai

/**
 * The id Android's file picker and other apps know an entry by:
 * `<Account id>/<entry>`. The entry is what lib/features/
 * documents_provider/data/archive_entry_id.dart writes (`root`, `all`,
 * `doc/42`, `tag/7/2`), or `up/<item>` for a file another app is saving.
 * Other apps keep these ids and may send anything, so each is checked.
 *
 * Kept apart from the provider so it runs in plain JVM tests.
 */
internal data class ArchiveDocumentId(val account: String, val entry: String) {
    /** The upload item this file is saved as; null for an entry of the archive. */
    val uploadItem: String?
        get() = if (entry.startsWith(UPLOAD)) entry.substring(UPLOAD.length) else null

    val isDocument: Boolean
        get() = entry.startsWith("doc/")

    /** Where files may be saved: decided for good by the Instance. */
    val takesFiles: Boolean
        get() = entry == ROOT || entry == "all" || entry.startsWith("library/")

    /** Whether it is a folder with an order of its own: the top, and those of Documents. */
    val keepsOrder: Boolean
        get() = entry == ROOT || entry == "all" ||
            (entry.contains('/') && !isDocument && uploadItem == null)

    override fun toString() = "$account/$entry"

    companion object {
        const val ROOT = "root"
        private const val UPLOAD = "up/"
        private val account = Regex("[a-z0-9]{1,64}")
        private val entry =
            Regex("up/[0-9a-f]{24}|(?!up/)[a-z]{1,20}(/[0-9]{1,15}){0,2}")

        fun root(account: String) = ArchiveDocumentId(account, ROOT)

        fun upload(account: String, item: String) = ArchiveDocumentId(account, UPLOAD + item)

        fun parse(text: String?): ArchiveDocumentId? {
            val account = text?.substringBefore('/', "") ?: return null
            val entry = text.substring(minOf(account.length + 1, text.length))
            if (!this.account.matches(account) || !this.entry.matches(entry)) return null
            return ArchiveDocumentId(account, entry)
        }
    }
}

/**
 * The name a file another app saves as [displayName] gets: a plain file
 * name ending in the [extension] of its type, unless it already has one
 * that [isOfType]. "Report v1.2" has none. Null when the name is not usable.
 */
internal fun savedFileName(
    displayName: String?,
    extension: String?,
    isOfType: (extension: String) -> Boolean,
): String? {
    val name = safeSharedFileName(displayName?.replace('/', ' ')) ?: return null
    if (extension == null) return name
    val ending = name.substringAfterLast('.', "").lowercase()
    if (ending == extension || (ending.isNotEmpty() && isOfType(ending))) return name
    return safeSharedFileName("${name.trimEnd('.')}.$extension")
}
