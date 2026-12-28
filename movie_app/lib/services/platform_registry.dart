import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/catalog_models.dart';

/// Search shortcuts are deliberately labelled as official destinations.
/// They are not represented as scraped availability or guaranteed playback links.
class OfficialPlatform {
  final String id;
  final String name;
  final Uri Function(String keyword) searchUri;
  const OfficialPlatform({required this.id, required this.name, required this.searchUri});

  Future<bool> search(String keyword) async {
    final value = keyword.trim();
    if (value.isEmpty) return false;
    return launchUrl(searchUri(value), mode: LaunchMode.externalApplication);
  }
}

class PlatformRegistry {
  static final List<OfficialPlatform> platforms = [
    OfficialPlatform(
      id: 'youku',
      name: '优酷',
      searchUri: (q) => Uri.https('so.youku.com', '/', {'keyword': q}),
    ),
    OfficialPlatform(
      id: 'tencent',
      name: '腾讯视频',
      searchUri: (q) => Uri.https('v.qq.com', '/x/search/', {'q': q}),
    ),
    OfficialPlatform(
      id: 'iqiyi',
      name: '爱奇艺',
      searchUri: (q) => Uri.https('so.iqiyi.com', '/so/q_' + Uri.encodeComponent(q)),
    ),
    OfficialPlatform(
      id: 'bilibili',
      name: '哔哩哔哩',
      searchUri: (q) => Uri.https('search.bilibili.com', '/all', {'keyword': q}),
    ),
    OfficialPlatform(
      id: 'mgtv',
      name: '芒果TV',
      searchUri: (q) => Uri.https('so.mgtv.com', '/so', {'k': q}),
    ),
    OfficialPlatform(
      id: '1905',
      name: '1905电影网',
      searchUri: (q) => Uri.https('www.1905.com', '/search/', {'q': q}),
    ),
  ];
}

/// Metadata credentials are user-supplied; never embed a private API key in the APK.
/// Metadata describes a title and does not prove a streaming provider has that title.
class MetadataSettings extends ChangeNotifier {
  String _tmdbApiKey = '';
  String get tmdbApiKey => _tmdbApiKey;
  bool get isConfigured => _tmdbApiKey.trim().isNotEmpty;

  void setTmdbApiKey(String value) {
    _tmdbApiKey = value.trim();
    notifyListeners();
  }
}

String accessTypeLabel(AccessType type) {
  switch (type) {
    case AccessType.free: return '免费';
    case AccessType.subscription: return '会员';
    case AccessType.rental: return '租赁';
    case AccessType.purchase: return '购买';
    case AccessType.unknown: return '费用待确认';
  }
}
