import '../models/catalog_models.dart';

/// Implement only for providers that authorize integration and document playback APIs.
abstract interface class PlaybackSourceAdapter {
  String get id;
  Future<List<PlaybackSource>> findSources(CatalogTitle title);
}

class PlaybackSourceResolver {
  PlaybackSourceResolver(this.adapters);
  final List<PlaybackSourceAdapter> adapters;
  Future<List<PlaybackSource>> resolve(CatalogTitle title) async {
    final results = await Future.wait(adapters.map((adapter) async {
      try { return await adapter.findSources(title); } catch (_) { return const <PlaybackSource>[]; }
    }));
    final unique = <String, PlaybackSource>{};
    for (final source in results.expand((items) => items)) {
      if (source.id.trim().isEmpty || source.url.trim().isEmpty) continue;
      final uri = Uri.tryParse(source.url);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) continue;
      if (source.kind == SourceKind.inAppStream) {
        final path = uri.path.toLowerCase();
        final supported = path.endsWith('.m3u8') || path.endsWith('.mp4') || path.endsWith('.m4v') || path.endsWith('.mov');
        if (!source.playableInApp || !supported) continue;
      } else if (source.playableInApp) {
        continue;
      }
      unique.putIfAbsent(source.id, () => source);
    }
    return unique.values.toList(growable: false);
  }
}