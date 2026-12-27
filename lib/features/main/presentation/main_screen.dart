import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/di/injection.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../core/widgets/connectivity_banner.dart';
import '../../discover/presentation/discover_screen.dart';
import '../../home/presentation/home_screen.dart';
import '../../library/presentation/library_screen.dart';
import '../../settings/presentation/more_screen.dart';
import '../../settings/presentation/widgets/app_update_dialog.dart';
import '../../settings/services/update_service.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  late final PageController _pageController;
  String? _discoverSortBy;
  String? _discoverSearch;
  DateTime? _lastBackPressTime;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentIndex);
    _checkForUpdate();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _navigateToDiscover({String? sortBy, String? search}) {
    setState(() {
      _discoverSortBy = sortBy;
      _discoverSearch = search;
    });
    _navigateTo(2);
  }

  Future<void> _checkForUpdate() async {
    final updateService = getIt.isRegistered<UpdateService>()
        ? getIt<UpdateService>()
        : UpdateService();
    final updateData = await updateService.checkForUpdate();

    if (updateData != null && mounted) {
      _showUpdateDialog(updateData);
    }
  }

  void _showUpdateDialog(Map<String, dynamic> updateData) {
    AppUpdateDialog.show(context, updateData);
  }

  void _navigateTo(int index) {
    if (index != _currentIndex) {
      setState(() {
        _currentIndex = index;
      });

      if (_pageController.hasClients) {
        _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        key: const ValueKey('home'),
        isActive: _currentIndex == 0,
        onNavigateToDiscover: _navigateToDiscover,
      ),
      LibraryScreen(
        key: const ValueKey('library'),
        isActive: _currentIndex == 1,
      ),
      DiscoverScreen(
        key: const ValueKey('discover'),
        isActive: _currentIndex == 2,
        initialSearch: _discoverSearch,
        sortBy: _discoverSortBy,
      ),
      const MoreScreen(key: ValueKey('more')),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        // If not on Home tab, switch to Home first
        if (_currentIndex != 0) {
          _navigateTo(0);
          return;
        }

        // Double back to exit handler
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Press back again to exit'),
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          SystemNavigator.pop();
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 1024;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final colorScheme = Theme.of(context).colorScheme;

          final content = Stack(
            children: [
              PageView(
                controller: _pageController,
                physics: isDesktop
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                onPageChanged: (index) {
                  if (_currentIndex != index) {
                    setState(() {
                      _currentIndex = index;
                    });
                  }
                },
                children: screens,
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConnectivityBanner(
                      margin: EdgeInsets.fromLTRB(
                        20,
                        0,
                        20,
                        isDesktop ? 16 : 8,
                      ),
                    ),
                    if (!isDesktop)
                      AppBottomNav(
                        currentIndex: _currentIndex,
                        onTap: _navigateTo,
                      ),
                  ],
                ),
              ),
            ],
          );

          if (!isDesktop) {
            return Scaffold(body: content);
          }

          return Scaffold(
            body: Row(
              children: [
                Container(
                  width: 84,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : Colors.white,
                    border: Border(
                      right: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  child: NavigationRail(
                    backgroundColor: Colors.transparent,
                    selectedIndex: _currentIndex,
                    labelType: NavigationRailLabelType.all,
                    indicatorColor: colorScheme.primary.withValues(
                      alpha: isDark ? 0.22 : 0.14,
                    ),
                    selectedIconTheme: IconThemeData(color: colorScheme.primary),
                    unselectedIconTheme: IconThemeData(
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                    selectedLabelTextStyle: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
                    unselectedLabelTextStyle: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                    onDestinationSelected: (index) {
                      AppHaptics.selection();
                      _navigateTo(index);
                    },
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 20),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.menu_book_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: Text('Home'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.collections_bookmark_outlined),
                        selectedIcon: Icon(Icons.collections_bookmark_rounded),
                        label: Text('Library'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.explore_outlined),
                        selectedIcon: Icon(Icons.explore_rounded),
                        label: Text('Discover'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.more_horiz_rounded),
                        selectedIcon: Icon(Icons.more_horiz_rounded),
                        label: Text('More'),
                      ),
                    ],
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          );
        },
      ),
    );
  }
}
