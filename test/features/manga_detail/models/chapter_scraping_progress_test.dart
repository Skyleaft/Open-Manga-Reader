import 'package:flutter_test/flutter_test.dart';
import 'package:my_manga_reader/features/manga_detail/models/chapter_scraping_progress.dart';

void main() {
  group('ChapterScrapingProgress', () {
    test('parses camelCase and PascalCase payloads and clamps percent', () {
      final p1 = ChapterScrapingProgress.fromMap({
        'mangaId': 'abc-123',
        'mangaTitle': 'Solo Leveling',
        'chapterId': 'ch-1',
        'chapterNumber': 10,
        'downloadedPages': 5,
        'totalPages': 10,
        'percent': 0,
        'status': 'InProgress',
      });
      expect(p1.mangaId, 'abc-123');
      expect(p1.chapterNumber, 10.0);
      expect(p1.percent, 50); // computed fallback

      final p2 = ChapterScrapingProgress.fromMap({
        'MangaId': 'ABC-123',
        'ChapterId': 'CH-1',
        'ChapterNumber': '10',
        'DownloadedPages': 10,
        'TotalPages': 10,
        'Percent': 140,
        'Status': 'Completed',
      });
      expect(p2.percent, 100); // clamped
      expect(p2.isCompleted, isTrue);
    });

    test('isSameAs detects duplicate events case-insensitively', () {
      const a = ChapterScrapingProgress(
        mangaId: 'abc-123',
        mangaTitle: 'Test',
        chapterId: 'ch-1',
        chapterNumber: 1,
        downloadedPages: 3,
        totalPages: 10,
        percent: 30,
        status: 'InProgress',
      );
      const b = ChapterScrapingProgress(
        mangaId: 'ABC-123',
        mangaTitle: 'Test',
        chapterId: 'CH-1',
        chapterNumber: 1,
        downloadedPages: 3,
        totalPages: 10,
        percent: 30,
        status: 'inprogress',
      );
      expect(a.isSameAs(b), isTrue);
    });
  });

  group('ChaptersUpdatedEvent', () {
    test('parses PascalCase keys', () {
      final evt = ChaptersUpdatedEvent.fromMap({
        'MangaId': 'm-1',
        'MangaTitle': 'Test',
        'ChapterId': 'c-1',
        'ChapterNumber': 12.5,
        'PageCount': 24,
      });
      expect(evt.mangaId, 'm-1');
      expect(evt.chapterNumber, 12.5);
      expect(evt.pageCount, 24);
    });
  });
}
