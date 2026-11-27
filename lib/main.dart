import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/bundled_licences.dart';

void main() {
  registerBundledLicences();
  runApp(const ProviderScope(child: PaperlessAiApp()));
}
