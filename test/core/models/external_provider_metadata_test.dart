import 'package:flutter_test/flutter_test.dart';
import 'package:my_manga_reader/core/models/external_provider_metadata.dart';

void main() {
  group('ExternalProviderMetadata', () {
    test('parses camelCase and PascalCase JSON', () {
      final camel = ExternalProviderMetadata.fromJson({
        'provider': 'my_anime_list',
        'externalId': '12345',
        'rating': 8.75,
        'normalizedRating': 8.75,
      });
      expect(camel.displayName, 'MAL');
      expect(camel.externalUrl, 'https://myanimelist.net/manga/12345');
      expect(camel.displayRating, 8.75);

      final pascal = ExternalProviderMetadata.fromJson({
        'Provider': 'MangaBaka',
        'ExternalId': 999,
        'Rating': 86,
        'NormalizedRating': 8.6,
      });
      expect(pascal.normalizedKey, 'mangabaka');
      expect(pascal.displayName, 'MangaBaka');
      expect(pascal.externalId, '999');
      expect(pascal.externalUrl, 'https://mangabaka.org/999');
      expect(pascal.displayRating, 8.6);
    });

    test('normalizes displayRating when only raw rating > 10 is provided', () {
      const item = ExternalProviderMetadata(
        provider: 'kitsu',
        externalId: '42',
        rating: 82.0,
      );
      expect(item.displayRating, closeTo(8.2, 0.001));
      expect(item.externalUrl, 'https://kitsu.io/manga/42');
    });

    test('returns null externalUrl for unknown provider or blank id', () {
      const unknown = ExternalProviderMetadata(
        provider: 'custom_source',
        externalId: 'abc',
      );
      expect(unknown.displayName, 'Custom Source');
      expect(unknown.externalUrl, isNull);

      const blank = ExternalProviderMetadata(
        provider: 'anilist',
        externalId: '  ',
      );
      expect(blank.externalUrl, isNull);
    });
  });
}
