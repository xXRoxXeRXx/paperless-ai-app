import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One scanned page waiting for review.
class ScanPage {
  ScanPage(this.image) : id = _nextId++;

  static int _nextId = 0;

  /// Local id, unique while the app runs; keeps a page apart when moved.
  final int id;

  /// The page as an image (JPEG or PNG).
  final Uint8List image;
}

/// The pages of the scan under review, in order.
class ScanController extends Notifier<List<ScanPage>> {
  @override
  List<ScanPage> build() => const [];

  /// Starts a new scan with [images].
  void start(List<Uint8List> images) =>
      state = [for (final image in images) ScanPage(image)];

  /// Adds [images] after the last page.
  void add(List<Uint8List> images) =>
      state = [...state, for (final image in images) ScanPage(image)];

  /// Puts [image] in place of the page at [index].
  void replace(int index, Uint8List image) =>
      state = [...state]..[index] = ScanPage(image);

  void remove(int index) => state = [...state]..removeAt(index);

  /// Moves the page at [from] so it ends up at position [to].
  void move(int from, int to) {
    final pages = [...state];
    pages.insert(to, pages.removeAt(from));
    state = pages;
  }

  void clear() => state = const [];
}

final scanControllerProvider = NotifierProvider<ScanController, List<ScanPage>>(
  ScanController.new,
);
