import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/constants/app_colors.dart';
import '../../models/chapter_scraping_progress.dart';

class MangaDetailScrapingProgressCard extends StatelessWidget {
  final ChapterScrapingProgress progress;
  final VoidCallback onDismiss;

  const MangaDetailScrapingProgressCard({
    super.key,
    required this.progress,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCompleted = progress.isCompleted;
    final isFailed = progress.isFailed;
    final isStarting = progress.isStarting;
    final isActive = !isCompleted && !isFailed;
    final displayPercent = progress.percent.clamp(0, 100);

    Color cardColor;
    Color accentColor;
    IconData statusIcon;
    String statusTitle;

    if (isCompleted) {
      cardColor = isDark
          ? Colors.green.withValues(alpha: 0.14)
          : Colors.green.withValues(alpha: 0.08);
      accentColor = Colors.greenAccent[700] ?? Colors.green;
      statusIcon = Icons.check_circle_rounded;
      statusTitle = 'Scraping Completed';
    } else if (isFailed) {
      cardColor = isDark
          ? Colors.red.withValues(alpha: 0.14)
          : Colors.red.withValues(alpha: 0.08);
      accentColor = Colors.redAccent;
      statusIcon = Icons.error_outline_rounded;
      statusTitle = 'Scraping Failed';
    } else {
      cardColor = isDark
          ? AppColors.primary.withValues(alpha: 0.12)
          : AppColors.primary.withValues(alpha: 0.07);
      accentColor = AppColors.primary;
      statusIcon = Icons.cloud_sync_rounded;
      if (isStarting || progress.chapterNumber <= 0) {
        statusTitle = isStarting
            ? 'Queuing scraping task...'
            : 'Scraping chapters...';
      } else {
        final formattedCh = progress.chapterNumber % 1 == 0
            ? progress.chapterNumber.toInt().toString()
            : progress.chapterNumber.toString();
        statusTitle = 'Scraping Chapter $formattedCh';
      }
    }

    final double? progressValue = (isStarting || progress.totalPages <= 0)
        ? null
        : (displayPercent / 100.0).clamp(0.0, 1.0);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.35 : 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: isDark ? 0.08 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isActive && (isStarting || progress.totalPages <= 0)
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accentColor,
                          ),
                        )
                      : Icon(statusIcon, color: accentColor, size: 19),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusTitle,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _buildSubtitle(),
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCompleted || isFailed)
                IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black45,
                  ),
                  onPressed: onDismiss,
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$displayPercent%',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
            ],
          ),
          if (isActive) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progressValue,
                backgroundColor: accentColor.withValues(alpha: 0.18),
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  progress.totalPages > 0
                      ? '${progress.downloadedPages} of ${progress.totalPages} pages'
                      : 'Connecting to worker...',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                Text(
                  progress.status,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _buildSubtitle() {
    if (progress.isCompleted) {
      return 'All chapter pages have been downloaded and processed.';
    }
    if (progress.isFailed) {
      return 'Failed to download chapter pages. Please try again.';
    }
    if (progress.isStarting) {
      return 'Dispatched to scraping worker...';
    }
    return 'Converting and saving high-res WebP pages';
  }
}
