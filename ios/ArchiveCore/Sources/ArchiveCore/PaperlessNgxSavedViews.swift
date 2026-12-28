import Foundation

/// How the filter rules of a Paperless-ngx Saved View translate into the
/// parameters of the Document list. The same table as
/// paperless_ngx_saved_views_json.dart; a platform test compares them.
enum PaperlessNgxSavedViews {
  enum Combine {
    /// One rule: its value is the parameter's value.
    case single
    /// One rule: its value is an id.
    case id
    /// One rule per id, joined with commas.
    case ids
  }

  static let ruleParameters: [Int: (String, Combine)] = [
    0: ("title__icontains", .single),
    1: ("content__icontains", .single),
    2: ("archive_serial_number", .single),
    3: ("correspondent__id", .id),
    4: ("document_type__id", .id),
    5: ("is_in_inbox", .single),
    6: ("tags__id__all", .ids),
    8: ("created__lt", .single),
    9: ("created__gt", .single),
    10: ("created__year", .single),
    11: ("created__month", .single),
    12: ("created__day", .single),
    13: ("added__date__lt", .single),
    14: ("added__date__gt", .single),
    15: ("modified__date__lt", .single),
    16: ("modified__date__gt", .single),
    17: ("tags__id__none", .ids),
    19: ("title_content", .single),
    20: ("query", .single),
    21: ("more_like_id", .id),
    22: ("tags__id__in", .ids),
    23: ("archive_serial_number__gt", .single),
    24: ("archive_serial_number__lt", .single),
    25: ("storage_path__id", .id),
    26: ("correspondent__id__in", .ids),
    27: ("correspondent__id__none", .ids),
    28: ("document_type__id__in", .ids),
    29: ("document_type__id__none", .ids),
    30: ("storage_path__id__in", .ids),
    31: ("storage_path__id__none", .ids),
    42: ("custom_field_query", .single),
    43: ("created__lte", .single),
    44: ("created__gte", .single),
    45: ("added__date__lte", .single),
    46: ("added__date__gte", .single),
    48: ("title_search", .single),
    49: ("text", .single),
  ]

  static func view(_ json: Any) -> SavedView? {
    guard let json = json as? [String: Any], let id = json["id"] as? Int,
      let name = (json["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
      !name.isEmpty
    else { return nil }
    return SavedView(
      id: id, name: name,
      query: parameters(
        json["filter_rules"], sortField: json["sort_field"] as? String,
        reverse: json["sort_reverse"] as? Bool ?? false))
  }

  /// Nil when a rule cannot be applied: never a view with a filter left out.
  static func parameters(_ rules: Any?, sortField: String?, reverse: Bool) -> [String: String]? {
    guard let rules = rules as? [Any] else { return nil }
    var values: [Int: [String]] = [:]
    for rule in rules {
      guard let rule = rule as? [String: Any], let type = rule["rule_type"] as? Int,
        let (_, combine) = ruleParameters[type]
      else { return nil }
      let text: String
      switch rule["value"] {
      case let value as String: text = value.trimmingCharacters(in: .whitespacesAndNewlines)
      case let value as Int: text = "\(value)"
      default: return nil
      }
      if text.isEmpty { return nil }
      if combine != .single, Int(text) == nil { return nil }
      values[type, default: []].append(text)
    }
    var parameters: [String: String] = [:]
    if let field = sortField?.trimmingCharacters(in: .whitespacesAndNewlines), !field.isEmpty {
      parameters["ordering"] = (reverse ? "-" : "") + field
    }
    for (type, texts) in values {
      guard let (name, combine) = ruleParameters[type] else { return nil }
      if combine != .ids, texts.count > 1 { return nil }
      parameters[name] = texts.joined(separator: ",")
    }
    return parameters
  }
}
