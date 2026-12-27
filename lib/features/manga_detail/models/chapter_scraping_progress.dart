class ChapterScrapingProgress {
  final String mangaId;
  final String mangaTitle;
  final String chapterId;
  final double chapterNumber;
  final int downloadedPages;
  final int totalPages;
  final int percent;
  final String status;

  const ChapterScrapingProgress({
    required this.mangaId,
    required this.mangaTitle,
    required this.chapterId,
    required this.chapterNumber,
    required this.downloadedPages,
    required this.totalPages,
    required this.percent,
    required this.status,
  });

  bool get isStarting => status.toLowerCase() == 'starting';
  bool get isInProgress => status.toLowerCase() == 'inprogress';
  bool get isCompleted => status.toLowerCase() == 'completed';
  bool get isFailed => status.toLowerCase() == 'failed';

  factory ChapterScrapingProgress.fromMap(Map<String, dynamic> map) {
    final rawMangaId = map['mangaId'] ?? map['MangaId'];
    final rawMangaTitle = map['mangaTitle'] ?? map['MangaTitle'];
    final rawChapterId = map['chapterId'] ?? map['ChapterId'];
    final rawChapterNumber = map['chapterNumber'] ?? map['ChapterNumber'];
    final rawDownloaded = map['downloadedPages'] ?? map['DownloadedPages'];
    final rawTotal = map['totalPages'] ?? map['TotalPages'];
    final rawPercent = map['percent'] ?? map['Percent'];
    final rawStatus = map['status'] ?? map['Status'];

    final downloadedPages = (rawDownloaded is num)
        ? rawDownloaded.toInt()
        : int.tryParse(rawDownloaded?.toString() ?? '0') ?? 0;
    final totalPages = (rawTotal is num)
        ? rawTotal.toInt()
        : int.tryParse(rawTotal?.toString() ?? '0') ?? 0;
    int percent = (rawPercent is num)
        ? rawPercent.toInt()
        : int.tryParse(rawPercent?.toString() ?? '0') ?? 0;
    if (percent == 0 && totalPages > 0 && downloadedPages > 0) {
      percent = ((downloadedPages / totalPages) * 100).round();
    }
    percent = percent.clamp(0, 100);

    return ChapterScrapingProgress(
      mangaId: rawMangaId?.toString() ?? '',
      mangaTitle: rawMangaTitle?.toString() ?? '',
      chapterId: rawChapterId?.toString() ?? '',
      chapterNumber: (rawChapterNumber is num)
          ? rawChapterNumber.toDouble()
          : double.tryParse(rawChapterNumber?.toString() ?? '0') ?? 0.0,
      downloadedPages: downloadedPages,
      totalPages: totalPages,
      percent: percent,
      status: rawStatus?.toString() ?? 'InProgress',
    );
  }

  bool isSameAs(ChapterScrapingProgress other) {
    return mangaId.toLowerCase() == other.mangaId.toLowerCase() &&
        chapterId.toLowerCase() == other.chapterId.toLowerCase() &&
        chapterNumber == other.chapterNumber &&
        downloadedPages == other.downloadedPages &&
        totalPages == other.totalPages &&
        percent == other.percent &&
        status.toLowerCase() == other.status.toLowerCase();
  }

  Map<String, dynamic> toMap() {
    return {
      'mangaId': mangaId,
      'mangaTitle': mangaTitle,
      'chapterId': chapterId,
      'chapterNumber': chapterNumber,
      'downloadedPages': downloadedPages,
      'totalPages': totalPages,
      'percent': percent,
      'status': status,
    };
  }
}

class ChaptersUpdatedEvent {
  final String mangaId;
  final String mangaTitle;
  final String chapterId;
  final double chapterNumber;
  final int pageCount;

  const ChaptersUpdatedEvent({
    required this.mangaId,
    required this.mangaTitle,
    required this.chapterId,
    required this.chapterNumber,
    required this.pageCount,
  });

  factory ChaptersUpdatedEvent.fromMap(Map<String, dynamic> map) {
    final rawMangaId = map['mangaId'] ?? map['MangaId'];
    final rawMangaTitle = map['mangaTitle'] ?? map['MangaTitle'];
    final rawChapterId = map['chapterId'] ?? map['ChapterId'];
    final rawChapterNumber = map['chapterNumber'] ?? map['ChapterNumber'];
    final rawPageCount = map['pageCount'] ?? map['PageCount'];

    return ChaptersUpdatedEvent(
      mangaId: rawMangaId?.toString() ?? '',
      mangaTitle: rawMangaTitle?.toString() ?? '',
      chapterId: rawChapterId?.toString() ?? '',
      chapterNumber: (rawChapterNumber is num)
          ? rawChapterNumber.toDouble()
          : double.tryParse(rawChapterNumber?.toString() ?? '0') ?? 0.0,
      pageCount: (rawPageCount is num)
          ? rawPageCount.toInt()
          : int.tryParse(rawPageCount?.toString() ?? '0') ?? 0,
    );
  }
}
