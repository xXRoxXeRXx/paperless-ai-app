import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

/// The UTI each file extension the app uploads is shared as on iOS.
const _utiByExtension = {
  'pdf': 'com.adobe.pdf',
  'png': 'public.image',
  'jpg': 'public.image',
  'jpeg': 'public.image',
  'tif': 'public.image',
  'tiff': 'public.image',
  'webp': 'public.image',
  'gif': 'public.image',
  'bmp': 'public.image',
  'heic': 'public.image',
  'txt': 'public.plain-text',
  'md': 'net.daringfireball.markdown',
  'csv': 'public.comma-separated-values-text',
  'tsv': 'public.tab-separated-values-text',
  'html': 'public.html',
  'htm': 'public.html',
  'eml': 'com.apple.mail.email',
  'docx': 'org.openxmlformats.wordprocessingml.document',
  'doc': 'com.microsoft.word.doc',
  'xlsx': 'org.openxmlformats.spreadsheetml.sheet',
  'xls': 'com.microsoft.excel.xls',
  'pptx': 'org.openxmlformats.presentationml.presentation',
  'ppt': 'com.microsoft.powerpoint.ppt',
  'odt': 'org.oasis-open.opendocument.text',
  'ods': 'org.oasis-open.opendocument.spreadsheet',
  'odp': 'org.oasis-open.opendocument.presentation',
  'rtf': 'public.rtf',
};

/// Types a text snippet, a selection or a web page is also shared as.
const _snippetTypes = {'public.plain-text', 'public.html', 'public.rtf'};

String _activationRule() {
  final plist = File('ios/ShareExtension/Info.plist').readAsStringSync();
  return RegExp(
    r'<key>NSExtensionActivationRule</key>\s*<string>(.*?)</string>',
    dotAll: true,
  ).firstMatch(plist)!.group(1)!.replaceAll(RegExp(r'\s+'), ' ');
}

String _conforms(String uti) =>
    'ANY \$attachment.registeredTypeIdentifiers UTI-CONFORMS-TO "$uti"';

void main() {
  test('every file type the app uploads has its UTI on iOS', () {
    expect(
      _utiByExtension.keys,
      unorderedEquals(UploadFile.supportedExtensions),
    );
  });

  test('the Share Extension is offered for every file type the app uploads, '
      'up to 20 files', () {
    final rule = _activationRule();

    for (final uti in _utiByExtension.values.toSet()) {
      expect(rule, contains(_conforms(uti)), reason: uti);
    }
    expect(rule, contains('@count == \$extensionItem.attachments.@count'));
    expect(rule, contains('\$extensionItem.attachments.@count &lt;= 20'));
  });

  test('plain text, HTML and RTF offer the Share Extension only as a file, '
      'not as a snippet or a web page', () {
    final rule = _activationRule();

    final asFile =
        '|| ( (${_snippetTypes.map(_conforms).join(' || ')}) '
        'AND ${_conforms('public.file-url')} )';
    expect(rule, contains(asFile));
    // Nowhere else: not on their own, and not links or any text at all.
    final rest = rule.replaceFirst(asFile, '');
    for (final uti in [
      ..._snippetTypes,
      'public.file-url',
      'public.url',
      'public.text',
      'public.data',
    ]) {
      expect(rest, isNot(contains(_conforms(uti))), reason: uti);
    }
  });

  test(
    'the Share Extension loads the files of every type it is offered for',
    () {
      final controller = File('ios/ShareExtension/ShareViewController.swift')
          .readAsStringSync();
      final list = RegExp(
        r'uploadTypes: \[UTType\] = \[(.*?)\]\.compactMap',
        dotAll: true,
      ).firstMatch(controller)!.group(1)!;
      final loaded = {
        for (final m in RegExp(r'"([^"]+)"').allMatches(list)) m.group(1)!,
      };
      final offered = {
        for (final m in RegExp(
          r'UTI-CONFORMS-TO "([^"]+)"',
        ).allMatches(_activationRule()))
          m.group(1)!,
      }..remove('public.file-url');

      expect(loaded, offered);
    },
  );

  // The plugin copies all files into one folder, by name only. The Swift
  // code does not run here, so this only guards that the steps stay in.
  test('the Share Extension hands over files under unique names and deletes '
      'its copies first', () {
    final controller = File('ios/ShareExtension/ShareViewController.swift')
        .readAsStringSync();

    expect(
      controller,
      contains('let loaded = Self.withUniqueNames(files.compactMap { \$0 })'),
    );
    expect(
      controller,
      matches(
        RegExp(
          r'override func saveAndRedirect\(message: String\? = nil\) \{\s*'
          r'deleteLoadedFiles\(\)\s*'
          r'super\.saveAndRedirect\(message: message\)',
        ),
      ),
    );
  });
}
