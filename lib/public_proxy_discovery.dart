import 'dart:convert';
import 'dart:io';

/// Fetches untrusted public proxy candidates. A successful ping does not imply trust.
class PublicProxyDiscovery {
  static const sourceUrls = [
    'https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/all.txt',
    'https://cdn.jsdelivr.net/gh/monosans/proxy-list@main/proxies/all.txt',
  ];
  static const maxCandidates = 60;
  static const maxResponseBytes = 3 * 1024 * 1024;

  static Future<List<Map<String, Object>>> fetchOutbounds() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = 'FreeRoute-VPN/1.0';
    try {
      String? body;
      Object? lastError;
      for (final source in sourceUrls) {
        try {
          body = await _download(client, Uri.parse(source));
          break;
        } catch (error) {
          lastError = error;
        }
      }
      if (body == null) throw HttpException('无法获取公开代理列表：$lastError');
      final outbounds = <Map<String, Object>>[];
      final seen = <String>{};
      for (final raw in const LineSplitter().convert(body)) {
        final entry = parseEntry(raw, index: outbounds.length + 1);
        if (entry == null) continue;
        final key = '${entry['type']}://${entry['server']}:${entry['server_port']}';
        if (seen.add(key)) outbounds.add(entry);
        if (outbounds.length >= maxCandidates) break;
      }
      if (outbounds.isEmpty) throw const FormatException('列表中没有受支持的 HTTP/SOCKS5 公网节点。');
      return outbounds;
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _download(HttpClient client, Uri uri) async {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 15));
    request.headers.set(HttpHeaders.acceptHeader, 'text/plain');
    final response = await request.close().timeout(const Duration(seconds: 18));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
    }
    if (response.contentLength > maxResponseBytes) {
      throw const FormatException('代理列表超过大小限制。');
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 18))) {
      if (bytes.length + chunk.length > maxResponseBytes) {
        throw const FormatException('代理列表超过大小限制。');
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static Map<String, Object>? parseEntry(String line, {int index = 1}) {
    Uri uri;
    try {
      uri = Uri.parse(line.trim());
    } on FormatException {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    final type = switch (scheme) {
      'http' => 'http',
      'socks5' || 'socks5h' => 'socks',
      _ => null,
    };
    if (type == null || uri.host.isEmpty) return null;
    final address = InternetAddress.tryParse(uri.host);
    if (address == null || address.type != InternetAddressType.IPv4 || !_isPublicIpv4(address)) {
      return null;
    }
    int port;
    try {
      port = uri.port;
    } on FormatException {
      return null;
    } on RangeError {
      return null;
    }
    if (port < 1 || port > 65535) return null;
    final outbound = <String, Object>{
      'type': type,
      'tag': 'public-${type == 'socks' ? 'socks5' : 'http'}-$index',
      'server': address.address,
      'server_port': port,
    };
    if (type == 'socks') outbound['version'] = '5';
    if (uri.userInfo.isNotEmpty) {
      try {
        final parts = uri.userInfo.split(':');
        outbound['username'] = Uri.decodeComponent(parts.first);
        if (parts.length > 1) {
          outbound['password'] = Uri.decodeComponent(parts.skip(1).join(':'));
        }
      } on FormatException {
        return null;
      }
    }
    return outbound;
  }

  static bool _isPublicIpv4(InternetAddress address) {
    final b = address.rawAddress;
    final a = b[0], second = b[1], third = b[2];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && second >= 64 && second <= 127) return false;
    if (a == 169 && second == 254) return false;
    if (a == 172 && second >= 16 && second <= 31) return false;
    if (a == 192 && second == 168) return false;
    if (a == 192 && second == 0) return false;
    if (a == 192 && second == 2) return false;
    if (a == 192 && second == 88 && third == 99) return false;
    if (a == 198 && (second == 18 || second == 19)) return false;
    if (a == 198 && second == 51 && third == 100) return false;
    if (a == 203 && second == 0 && third == 113) return false;
    return true;
  }
}
