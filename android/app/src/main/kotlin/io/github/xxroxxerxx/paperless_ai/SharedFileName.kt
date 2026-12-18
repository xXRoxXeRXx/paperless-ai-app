package io.github.xxroxxerxx.paperless_ai

private const val MAX_NAME_LENGTH = 120

/**
 * The name a shared file is copied under: the last path segment of the
 * name the sending app [reported], without control characters and at most
 * [MAX_NAME_LENGTH] characters long. Null when nothing usable is left, such
 * as for `..`, so a name can never lead out of the copy's folder.
 *
 * Used by [SharedFileIntake]; kept apart so it runs in plain JVM tests.
 */
internal fun safeSharedFileName(reported: String?): String? {
    val name = reported
        ?.substringAfterLast('/')
        ?.substringAfterLast('\\')
        ?.filter { it >= ' ' && it != '\u007f' }
        ?.trim()
        ?.takeLast(MAX_NAME_LENGTH)
    return if (name.isNullOrEmpty() || name == "." || name == "..") null else name
}
