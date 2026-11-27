import 'package:material_ui/material_ui.dart';

/// Opens the page with the app's licence and the licences of the packages
/// it uses, with [applicationLegalese] (such as a notice) at its top.
/// Feature code uses this, never Material's [showLicensePage] directly.
void showAppLicencePage(
  BuildContext context, {
  required String applicationName,
  String? applicationVersion,
  String? applicationLegalese,
}) => showLicensePage(
  context: context,
  applicationName: applicationName,
  applicationVersion: applicationVersion,
  applicationLegalese: applicationLegalese,
);
