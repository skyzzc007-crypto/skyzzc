enum MediaCategory { featured, movie, tv, anime, variety }

enum AccessType { free, subscription, rental, purchase, unknown }

enum SourceKind { inAppStream, officialWeb, catalogOnly }

class CatalogTitle {
  final String id;
  final String title;
  final String originalTitle;
  final String overview;
  final String posterUrl;
  final String backdropUrl;
  final String year;
  final String region;
  final String category;
  final List<String> genres;
  final List<String> cast;
  final String rating;
  final String metadataProvider;

  const CatalogTitle({
    required this.id,
    required this.title,
    this.originalTitle = '',
    this.overview = '',
    this.posterUrl = '',
    this.backdropUrl = '',
    this.year = '',
    this.region = '',
    this.category = '电影',
    this.genres = const [],
    this.cast = const [],
    this.rating = '',
    this.metadataProvider = '',
  });
}

class Episode {
  final String id;
  final String title;
  final int number;
  final String? duration;
  const Episode({required this.id, required this.title, required this.number, this.duration});
}

class PlaybackSource {
  final String id;
  final String name;
  final String url;
  final SourceKind kind;
  final AccessType access;
  final String quality;
  final bool playableInApp;
  final String availabilityNote;
  final List<Episode> episodes;

  const PlaybackSource({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
    this.access = AccessType.unknown,
    this.quality = '画质以来源实际信息为准',
    this.playableInApp = false,
    this.availabilityNote = '',
    this.episodes = const [],
  });
}

class TitleDetail {
  final CatalogTitle title;
  final List<PlaybackSource> sources;
  const TitleDetail({required this.title, this.sources = const []});
}
