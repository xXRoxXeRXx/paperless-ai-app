import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

void main() {
  group('Instance Type of a stored Account', () {
    test('an Account stored before Instance Types loads as Paperless-AI', () {
      final account = Account.tryParse({
        'id': 'a1',
        'url': 'https://paperless.example',
        'apiKey': 'pai_abcd1234_secret',
        'username': 'anna',
      })!;

      expect(account.credentials.instanceType, InstanceType.paperlessAi);
      expect(account.credentials.apiKey, 'pai_abcd1234_secret');
    });

    test('an unknown Instance Type loads as Paperless-AI', () {
      final account = Account.tryParse({
        'id': 'a1',
        'url': 'https://paperless.example',
        'apiKey': 'key',
        'instanceType': 'somethingNewer',
      })!;

      expect(account.credentials.instanceType, InstanceType.paperlessAi);
    });

    for (final type in InstanceType.values) {
      test('${type.name} survives saving and loading', () {
        final account = Account(
          id: 'n1',
          credentials: Credentials(
            url: InstanceUrl.parse('https://ngx.example'),
            apiKey: '0123456789abcdef',
            instanceType: type,
          ),
          username: 'casey',
        );

        final json = account.toJson();
        final loaded = Account.tryParse(json)!;

        expect(json['instanceType'], type.name);
        // The API Token stays in the field API Keys always used.
        expect(json['apiKey'], '0123456789abcdef');
        expect(loaded.credentials.instanceType, type);
        expect(loaded.credentials.apiKey, '0123456789abcdef');
        expect(loaded.username, 'casey');
      });
    }

    test('Proxy Headers survive saving and loading', () {
      final account = Account(
        id: 'p1',
        credentials: Credentials(
          url: InstanceUrl.parse('https://paperless.example'),
          apiKey: 'key',
          proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]),
        ),
      );

      final json = account.toJson();
      final loaded = Account.tryParse(json)!;

      expect(json['proxyHeaders'], {'X-Proxy-Auth': 'Basic abc'});
      expect(loaded.credentials.proxyHeaders.headers, {
        'X-Proxy-Auth': 'Basic abc',
      });
    });

    test('an Account stored before Proxy Headers loads without any', () {
      final account = Account(
        id: 'p1',
        credentials: Credentials(
          url: InstanceUrl.parse('https://paperless.example'),
          apiKey: 'key',
        ),
      );

      final json = account.toJson();

      expect(json.containsKey('proxyHeaders'), isFalse);
      expect(Account.tryParse(json)!.credentials.proxyHeaders.isEmpty, isTrue);
    });

    test('credentials never print a Proxy Header value', () {
      final credentials = Credentials(
        url: InstanceUrl.parse('https://paperless.example'),
        apiKey: 'key',
        proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]),
      );

      expect(credentials.toString(), contains('X-Proxy-Auth'));
      expect(credentials.toString(), isNot(contains('Basic abc')));
    });

    test('credentials never print their secret', () {
      final credentials = Credentials(
        url: InstanceUrl.parse('https://ngx.example'),
        apiKey: 'secret-token',
        instanceType: InstanceType.paperlessNgx,
      );

      expect(credentials.toString(), isNot(contains('secret-token')));
      expect(credentials.toString(), contains('paperlessNgx'));
    });
  });
}
