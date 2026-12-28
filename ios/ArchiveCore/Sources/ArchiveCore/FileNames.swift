import Foundation

/// Names for the Files app, as the Android file picker shows them.
enum FileNames {
  /// The types the app uploads, by extension; the first one of a type is
  /// its usual extension. The same table as upload_file.dart; a platform
  /// test compares them.
  static let types: [(String, String)] = [
    ("pdf", "application/pdf"),
    ("png", "image/png"),
    ("jpg", "image/jpeg"),
    ("jpeg", "image/jpeg"),
    ("tif", "image/tiff"),
    ("tiff", "image/tiff"),
    ("webp", "image/webp"),
    ("gif", "image/gif"),
    ("bmp", "image/bmp"),
    ("heic", "image/heic"),
    ("txt", "text/plain"),
    ("md", "text/markdown"),
    ("csv", "text/csv"),
    ("tsv", "text/tab-separated-values"),
    ("html", "text/html"),
    ("htm", "text/html"),
    ("eml", "message/rfc822"),
    ("docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"),
    ("doc", "application/msword"),
    ("xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
    ("xls", "application/vnd.ms-excel"),
    ("pptx", "application/vnd.openxmlformats-officedocument.presentationml.presentation"),
    ("ppt", "application/vnd.ms-powerpoint"),
    ("odt", "application/vnd.oasis.opendocument.text"),
    ("ods", "application/vnd.oasis.opendocument.spreadsheet"),
    ("odp", "application/vnd.oasis.opendocument.presentation"),
    ("rtf", "application/rtf"),
  ]

  static func type(of name: String) -> String {
    let own = (name as NSString).pathExtension.lowercased()
    return types.first { $0.0 == own }?.1 ?? "application/octet-stream"
  }

  /// `name` with the id of its Document, as a folder already has the name.
  static func numbered(_ name: String, _ id: Int) -> String {
    let own = (name as NSString).pathExtension
    guard !own.isEmpty, types.contains(where: { $0.0 == own.lowercased() }) else {
      return "\(name) (\(id))"
    }
    return "\((name as NSString).deletingPathExtension) (\(id)).\(own)"
  }

  /// The title a Document gets when the user calls its file `name`; nil
  /// when it keeps the `title` it has. The name it is shown under, `shown`,
  /// is no new title, and neither is one the system made up while two files
  /// had the same name ("Bill 2.pdf" for what is shown as "Bill (42).pdf").
  static func title(_ name: String, id: Int, shown: String, title: String, mimeType: String)
    -> String?
  {
    func base(_ name: String) -> String {
      let own = (name as NSString).pathExtension.lowercased()
      let known = types.contains { $0.0 == own && $0.1 == mimeType }
      let base = known ? (name as NSString).deletingPathExtension : name
      return base.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var new = base(name)
    let old = base(shown)
    let number = " (\(id))"
    if old.hasSuffix(number) {
      let plain = old.dropLast(number.count) + " "
      if new.hasPrefix(plain), new.dropFirst(plain.count).allSatisfy(\.isNumber) { return nil }
    }
    if new.hasSuffix(number) { new = String(new.dropLast(number.count)) }
    return new.isEmpty || new == old || new == title ? nil : new
  }

  /// `name` without what a file name cannot hold, or `untitled`.
  static func clean(_ name: String, untitled: String) -> String {
    let clean =
      name
      .replacingOccurrences(of: #"[/\\:\x00-\x1f\x7f]"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
    // The file system takes 255 bytes; an extension still has to fit.
    var short = clean
    while short.utf8.count > 230 { short.removeLast() }
    // A leading dot would hide the file.
    if short.hasPrefix(".") { short = "_" + short.dropFirst() }
    return short.isEmpty ? untitled : short
  }

  /// `title` as a file name with the extension of `mimeType`.
  static func document(_ title: String, mimeType: String, untitled: String) -> String {
    let name = clean(title, untitled: untitled)
    guard let ending = types.first(where: { $0.1 == mimeType })?.0 else { return name }
    let own = (name as NSString).pathExtension.lowercased()
    if types.contains(where: { $0.0 == own && $0.1 == mimeType }) { return name }
    return "\(name).\(ending)"
  }
}
