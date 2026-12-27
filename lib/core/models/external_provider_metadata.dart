class ExternalProviderMetadata {
  final String provider;
  final String? externalId;
  final double? rating;
  final double? normalizedRating;

  const ExternalProviderMetadata({
    required this.provider,
    this.externalId,
    this.rating,
    this.normalizedRating,
  });

  String get normalizedKey => provider.trim().toLowerCase();

  double? get displayRating {
    if (normalizedRating != null && normalizedRating! > 0) {
      return normalizedRating;
    }
    if (rating != null && rating! > 0) {
      return rating! > 10 ? rating! / 10.0 : rating;
    }
    return null;
  }

  String get displayName {
    switch (normalizedKey) {
      case 'my_anime_list':
      case 'mal':
        return 'MAL';
      case 'anilist':
        return 'AniList';
      case 'mangabaka':
        return 'MangaBaka';
      case 'manga_updates':
      case 'mangaupdates':
        return 'MangaUpdates';
      case 'kitsu':
        return 'Kitsu';
      case 'anime_planet':
      case 'animeplanet':
        return 'Anime-Planet';
      case 'manga_dex':
      case 'mangadex':
        return 'MangaDex';
      case 'shikimori':
        return 'Shikimori';
      case 'comick':
        return 'ComicK';
      default:
        return provider
            .replaceAll('_', ' ')
            .replaceAll('-', ' ')
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
            .join(' ');
    }
  }

  String? get externalUrl {
    final id = externalId?.trim();
    if (id == null || id.isEmpty) return null;

    switch (normalizedKey) {
      case 'my_anime_list':
      case 'mal':
        return 'https://myanimelist.net/manga/$id';
      case 'anilist':
        return 'https://anilist.co/manga/$id';
      case 'mangabaka':
        return 'https://mangabaka.org/$id';
      case 'manga_updates':
      case 'mangaupdates':
        return 'https://www.mangaupdates.com/series.html?id=$id';
      case 'kitsu':
        return 'https://kitsu.io/manga/$id';
      case 'anime_planet':
      case 'animeplanet':
        return 'https://www.anime-planet.com/manga/$id';
      case 'manga_dex':
      case 'mangadex':
        return 'https://mangadex.org/title/$id';
      case 'shikimori':
        return 'https://shikimori.one/mangas/$id';
      default:
        return null;
    }
  }

  factory ExternalProviderMetadata.fromJson(Map<String, dynamic> json) {
    final rawRating = json['rating'] ?? json['Rating'];
    final rawNormalized = json['normalizedRating'] ?? json['NormalizedRating'];
    final rawId = json['externalId'] ?? json['ExternalId'];

    return ExternalProviderMetadata(
      provider: (json['provider'] ?? json['Provider'] ?? '').toString(),
      externalId: rawId?.toString(),
      rating: rawRating is num
          ? rawRating.toDouble()
          : double.tryParse(rawRating?.toString() ?? ''),
      normalizedRating: rawNormalized is num
          ? rawNormalized.toDouble()
          : double.tryParse(rawNormalized?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'provider': provider,
      'externalId': externalId,
      'rating': rating,
      'normalizedRating': normalizedRating,
    };
  }
}
