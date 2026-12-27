import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher_string.dart';
import '../../../../core/models/external_provider_metadata.dart';
import '../../../../core/services/haptic_service.dart';
import '../../models/manga_detail.dart';

class MangaDetailExternalProviders extends StatelessWidget {
  final MangaDetail manga;

  const MangaDetailExternalProviders({
    super.key,
    required this.manga,
  });

  List<ExternalProviderMetadata> _resolveProviders() {
    final Map<String, ExternalProviderMetadata> byKey = {};

    for (final p in manga.externalProviders) {
      if (p.provider.trim().isEmpty) continue;
      byKey[p.normalizedKey] = p;
    }

    // Merge legacy IDs as fallbacks if not already present
    if (manga.mangaBakaId != null && manga.mangaBakaId! > 0) {
      byKey.putIfAbsent(
        'mangabaka',
        () => ExternalProviderMetadata(
          provider: 'mangabaka',
          externalId: manga.mangaBakaId.toString(),
        ),
      );
    }
    if (manga.malId > 0) {
      byKey.putIfAbsent(
        'my_anime_list',
        () => ExternalProviderMetadata(
          provider: 'my_anime_list',
          externalId: manga.malId.toString(),
        ),
      );
    }
    if (manga.anilistId != null && manga.anilistId! > 0) {
      byKey.putIfAbsent(
        'anilist',
        () => ExternalProviderMetadata(
          provider: 'anilist',
          externalId: manga.anilistId.toString(),
        ),
      );
    }
    if (manga.mangaUpdateId != null && manga.mangaUpdateId! > 0) {
      byKey.putIfAbsent(
        'manga_updates',
        () => ExternalProviderMetadata(
          provider: 'manga_updates',
          externalId: manga.mangaUpdateId.toString(),
        ),
      );
    }

    final list = byKey.values.toList();
    // Preferred ordering: MangaBaka, MAL, AniList, MangaUpdates, Kitsu, then others
    const priority = {
      'mangabaka': 0,
      'my_anime_list': 1,
      'mal': 1,
      'anilist': 2,
      'manga_updates': 3,
      'mangaupdates': 3,
      'kitsu': 4,
      'manga_dex': 5,
      'mangadex': 5,
      'anime_planet': 6,
      'animeplanet': 6,
      'shikimori': 7,
    };

    list.sort((a, b) {
      final pa = priority[a.normalizedKey] ?? 99;
      final pb = priority[b.normalizedKey] ?? 99;
      if (pa != pb) return pa.compareTo(pb);
      return a.displayName.compareTo(b.displayName);
    });

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final providers = _resolveProviders();
    if (providers.isEmpty) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ratedCount = providers.where((p) => p.displayRating != null).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.hub_rounded,
                size: 14,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
              const SizedBox(width: 6),
              Text(
                ratedCount > 0 ? 'RATINGS & SOURCES' : 'EXTERNAL SOURCES',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
              if (ratedCount > 1 && manga.rating != null && manga.rating! > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBBF24).withValues(
                      alpha: isDark ? 0.16 : 0.14,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFFBBF24).withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 12,
                        color: Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'AVG ${manga.rating!.toStringAsFixed(2)}',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFFFCD34D)
                              : const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: providers
                .map((p) => _ProviderCard(provider: p, isDark: isDark))
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _ProviderCard extends StatefulWidget {
  final ExternalProviderMetadata provider;
  final bool isDark;

  const _ProviderCard({
    required this.provider,
    required this.isDark,
  });

  @override
  State<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends State<_ProviderCard> {
  bool _isHovered = false;

  _ProviderTheme _themeFor(String key) {
    switch (key) {
      case 'mangabaka':
        return const _ProviderTheme(
          color: Color(0xFFE11D48),
          icon: Icons.auto_awesome_rounded,
        );
      case 'my_anime_list':
      case 'mal':
        return const _ProviderTheme(
          color: Color(0xFF2E51A2),
          icon: Icons.bookmark_rounded,
        );
      case 'anilist':
        return const _ProviderTheme(
          color: Color(0xFF02A9FF),
          icon: Icons.tv_rounded,
        );
      case 'manga_updates':
      case 'mangaupdates':
        return const _ProviderTheme(
          color: Color(0xFF8C52FF),
          icon: Icons.menu_book_rounded,
        );
      case 'kitsu':
        return const _ProviderTheme(
          color: Color(0xFFFD755C),
          icon: Icons.pets_rounded,
        );
      case 'manga_dex':
      case 'mangadex':
        return const _ProviderTheme(
          color: Color(0xFFFF6740),
          icon: Icons.library_books_rounded,
        );
      case 'anime_planet':
      case 'animeplanet':
        return const _ProviderTheme(
          color: Color(0xFFFC5342),
          icon: Icons.public_rounded,
        );
      case 'shikimori':
        return const _ProviderTheme(
          color: Color(0xFF3F51B5),
          icon: Icons.explore_rounded,
        );
      default:
        return const _ProviderTheme(
          color: Color(0xFF64748B),
          icon: Icons.link_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final url = p.externalUrl;
    final isClickable = url != null;
    final theme = _themeFor(p.normalizedKey);
    final rating = p.displayRating;

    final tooltipParts = <String>[p.displayName];
    if (p.rating != null && p.rating! > 0) {
      final rawText = p.rating! % 1 == 0
          ? p.rating!.toInt().toString()
          : p.rating!.toStringAsFixed(2);
      tooltipParts.add('Raw: $rawText');
    }
    if (isClickable) {
      tooltipParts.add('Open external page');
    }

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.color.withValues(
          alpha: widget.isDark
              ? (_isHovered ? 0.24 : 0.14)
              : (_isHovered ? 0.16 : 0.09),
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.color.withValues(
            alpha: _isHovered ? 0.65 : (widget.isDark ? 0.35 : 0.28),
          ),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(theme.icon, size: 13.5, color: theme.color),
          const SizedBox(width: 6),
          Text(
            p.displayName,
            style: GoogleFonts.inter(
              color: widget.isDark
                  ? Color.lerp(theme.color, Colors.white, 0.25)
                  : theme.color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
          if (rating != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
              decoration: BoxDecoration(
                color: widget.isDark
                    ? Colors.black.withValues(alpha: 0.35)
                    : Colors.white.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 11.5,
                    color: Color(0xFFFBBF24),
                  ),
                  const SizedBox(width: 2.5),
                  Text(
                    rating.toStringAsFixed(1),
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: widget.isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (isClickable) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.open_in_new_rounded,
              size: 11.5,
              color: theme.color.withValues(alpha: 0.85),
            ),
          ],
        ],
      ),
    );

    if (!isClickable) {
      return Tooltip(
        message: tooltipParts.join(' • '),
        child: content,
      );
    }

    return Tooltip(
      message: tooltipParts.join(' • '),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            AppHaptics.lightImpact();
            launchUrlString(url, mode: LaunchMode.externalApplication);
          },
          child: content,
        ),
      ),
    );
  }
}

class _ProviderTheme {
  final Color color;
  final IconData icon;

  const _ProviderTheme({
    required this.color,
    required this.icon,
  });
}
