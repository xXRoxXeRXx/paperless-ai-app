import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_info/device_name.dart';
import '../credentials/credentials.dart';
import '../instance/instance_sign_in.dart';
import '../instance/sso_browser.dart';
import 'connection_controller.dart';

/// Makes the sign-in for an Instance of a given type. What it returns goes
/// to [ConnectionController.connect], which checks and stores it.
final instanceSignInProvider =
    Provider<InstanceSignIn Function(InstanceType, ConnectionSettings)>((ref) {
      final clients = ref.watch(instanceClientFactoryProvider);
      final browser = ref.watch(ssoBrowserProvider);
      return (type, settings) => InstanceSignIn(
        type: type,
        settings: settings,
        clients: clients,
        browser: browser,
        deviceName: () => ref.read(deviceNameProvider.future),
      );
    });
