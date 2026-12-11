import 'dart:async';

import 'package:paperless_ai/core/print/print_service.dart';

/// One print job the app sent to the system print dialog.
typedef FakePrintJob = ({String name, PrintLayout layout});

/// Records what the app sent to the print dialog (device seam).
class FakePrintService implements PrintService {
  /// Print jobs, in order. A test builds the PDF with the job's layout.
  final List<FakePrintJob> jobs = [];

  /// False simulates the user cancelling the print dialog.
  bool confirmPrint = true;

  /// When set, printing throws this.
  Object? failure;

  @override
  Future<bool> printPdf({
    required String name,
    required PrintLayout layout,
  }) async {
    if (failure != null) throw failure!;
    jobs.add((name: name, layout: layout));
    return confirmPrint;
  }
}
