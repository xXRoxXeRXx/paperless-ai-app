package io.github.xxroxxerxx.paperless_ai

/** What Android's file systems (ext4, f2fs) allow for one name, in bytes. */
private const val MAX_NAME_BYTES = 255

/** A longer ending after the last dot is not taken for an extension. */
private const val MAX_EXTENSION_LENGTH = 16

/**
 * The name a shared file is copied under: the last path segment of the
 * name the sending app [reported], without control characters or stray
 * halves of a surrogate pair, shortened to [MAX_NAME_BYTES] bytes in UTF-8
 * with its extension kept and no character cut in half. Null when nothing
 * usable is left, such as for `..`, so a name can never lead out of the
 * copy's folder.
 *
 * Used by [SharedFileIntake]; kept apart so it runs in plain JVM tests.
 */
internal fun safeSharedFileName(reported: String?): String? {
    val segment = reported
        ?.substringAfterLast('/')
        ?.substringAfterLast('\\')
        ?: return null
    val name = codePoints(segment)
        .filter { it >= ' '.code && it != 0x7f && !isSurrogate(it) }
        .joinToString("") { String(Character.toChars(it)) }
        .trim()
    if (name.isEmpty() || name == "." || name == "..") return null
    return fitted(name).takeIf { it.isNotEmpty() && it != "." && it != ".." }
}

/** [name], shortened at its end but before its extension to fit. */
private fun fitted(name: String): String {
    if (utf8Size(name) <= MAX_NAME_BYTES) return name
    val dot = name.lastIndexOf('.')
    val extension =
        if (dot > 0 && name.length - dot <= MAX_EXTENSION_LENGTH) name.substring(dot) else ""
    val stem = name.substring(0, name.length - extension.length)
    val budget = MAX_NAME_BYTES - utf8Size(extension)
    val kept = StringBuilder()
    var used = 0
    for (codePoint in codePoints(stem)) {
        val size = utf8Size(String(Character.toChars(codePoint)))
        if (used + size > budget) break
        kept.appendCodePoint(codePoint)
        used += size
    }
    return kept.toString().trimEnd() + extension
}

private fun codePoints(text: String): List<Int> {
    val points = ArrayList<Int>(text.length)
    var i = 0
    while (i < text.length) {
        val point = text.codePointAt(i)
        points.add(point)
        i += Character.charCount(point)
    }
    return points
}

/** A half of a surrogate pair standing alone (codePointAt returns it as is). */
private fun isSurrogate(codePoint: Int) = codePoint in 0xD800..0xDFFF

private fun utf8Size(text: String) = text.toByteArray(Charsets.UTF_8).size
