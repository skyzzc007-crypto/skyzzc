import 'package:flutter_test/flutter_test.dart';
import 'package:freeroute/public_proxy_discovery.dart';

void main() {
  group('PublicProxyDiscovery.parseEntry', () {
    test('accepts public IPv4 HTTP and SOCKS5 proxies', () {
      expect(PublicProxyDiscovery.parseEntry('http://8.8.8.8:8080')?['type'], 'http');
      expect(PublicProxyDiscovery.parseEntry('socks5://1.1.1.1:1080')?['type'], 'socks');
    });

    test('preserves optional credentials', () {
      final value = PublicProxyDiscovery.parseEntry('socks5://user:pass%3Aword@8.8.4.4:1080');
      expect(value?['username'], 'user');
      expect(value?['password'], 'pass:word');
    });

    test('rejects private, special, documentation and benchmark ranges', () {
      for (final address in [
        '10.0.0.1', '127.0.0.1', '169.254.1.2', '192.168.1.2',
        '100.64.0.1', '192.0.2.1', '198.18.0.1', '198.51.100.2',
        '203.0.113.3', '224.0.0.1',
      ]) {
        expect(PublicProxyDiscovery.parseEntry('http://$address:8080'), isNull);
      }
    });

    test('rejects unsupported schemes, hostnames and invalid ports', () {
      expect(PublicProxyDiscovery.parseEntry('socks4://8.8.8.8:1080'), isNull);
      expect(PublicProxyDiscovery.parseEntry('http://proxy.example:8080'), isNull);
      expect(PublicProxyDiscovery.parseEntry('http://8.8.8.8:0'), isNull);
      expect(PublicProxyDiscovery.parseEntry('http://8.8.8.8:99999'), isNull);
      expect(PublicProxyDiscovery.parseEntry('not a proxy'), isNull);
    });
  });
}
