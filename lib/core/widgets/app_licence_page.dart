import 'package:material_ui/material_ui.dart';

/// Opens the page with the app's licence and the licences of the packages
/// it uses. Feature code uses this, never Material's [showLicensePage]
/// directly.
void showAppLicencePage(
  BuildContext context, {
  required String applicationName,
  String? applicationVersion,
}) => showLicensePage(
  context: context,
  applicationName: applicationName,
  applicationVersion: applicationVersion,
);
