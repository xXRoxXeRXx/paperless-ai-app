import 'package:paperless_ai/core/links/link_opener.dart';

/// Records the links the app opened in the browser (device seam).
class FakeLinkOpener implements LinkOpener {
  /// Links opened, in order.
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return true;
  }
}
