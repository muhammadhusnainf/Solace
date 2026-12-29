import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth_provider.dart';
import '../chrome_provider.dart';
import '../feed_provider.dart';
import '../friends_provider.dart';
import '../likes_provider.dart';
import '../moments_provider.dart';
import '../refresh_utils.dart';
import '../sounds.dart';
import '../theme_provider.dart';
import '../widgets/create_moment_dialog.dart';
import '../widgets/create_post_dialog.dart';
import '../widgets/moments_bar.dart';
import '../widgets/offline_notice.dart';
import '../widgets/post_card.dart';
import '../widgets/theme_sheet.dart';
import 'explore_screen.dart';
import 'friends_screen.dart';
import 'journeys_screen.dart';
import 'profile_screen.dart';
import 'scenes_screen.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  int _selectedIndex = 0;

  void _openFriends() {
    ref.invalidate(myFriendsProvider);
    ref.invalidate(incomingRequestsProvider);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Friends')),
          body: const FriendsScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = ref.watch(accentProvider);
    final brightness = Theme.of(context).brightness;
    final soft = softGradient(accent, brightness);
    final bold = boldGradient(accent, brightness, ref.watch(darkShadeProvider));
    final isDark = brightness == Brightness.dark;
    final chrome = ref.watch(chromeProvider);
    final media = MediaQuery.of(context);
    final onDiscover = _selectedIndex == 1;
    final hideable = _selectedIndex <= 1;
    final showTop = _selectedIndex != 2 && !(hideable && chrome.hideTop);
    final showBottom = !(hideable && chrome.hideBottom);

    final topBar = AppBar(
      backgroundColor: bold == null ? null : Colors.transparent,
      flexibleSpace: bold == null
          ? null
          : DecoratedBox(decoration: BoxDecoration(gradient: bold)),
      leading: PopupMenuButton<String>(
        offset: const Offset(0, 20),
        icon: const Icon(Icons.add_box_outlined, size: 30),
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'post', child: Text('Post')),
          const PopupMenuItem(value: 'moment', child: Text('Moment')),
          const PopupMenuItem(value: 'ai', child: Text('AI')),
        ],
        onSelected: (value) {
          if (value == 'post') showCreatePostDialog(context);
          if (value == 'moment') showCreateMomentDialog(context);
        },
      ),
      actions: [
        IconButton(
          tooltip: 'Friends',
          icon: const Icon(Icons.group_outlined),
          onPressed: _openFriends,
        ),
        GestureDetector(
          onLongPress: () {
            Sounds.tap();
            showThemeSheet(context);
          },
          child: IconButton(
            icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            onPressed: () {
              if (ref.read(themeProvider) == ThemeMode.system) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: const Text(
                        'Turn off "Match phone setting" first to switch '
                        'between light and dark.',
                      ),
                      action: SnackBarAction(
                        label: 'Open',
                        onPressed: () => showThemeSheet(context),
                      ),
                    ),
                  );
                return;
              }
              ref.read(themeProvider.notifier).setDark(!isDark);
            },
          ),
        ),
        GestureDetector(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Container(
              width: 76,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Logout',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          onTap: () => ref.read(authProvider.notifier).logout(),
        ),
      ],
    );

    final bottomBar = DecoratedBox(
      decoration: BoxDecoration(gradient: soft),
      child: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          FocusScope.of(context).unfocus();
          ref.read(chromeProvider.notifier).reset();
          setState(() => _selectedIndex = index);
        },
        backgroundColor: soft == null ? null : Colors.transparent,
        elevation: soft == null ? null : 0,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.explore), label: 'Discover'),
          NavigationDestination(icon: Icon(Icons.play_circle), label: 'Scenes'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'Journeys'),
          NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );

    return Scaffold(
      bottomNavigationBar: _Collapse(
        show: showBottom,
        alignment: Alignment.topCenter,
        child: bottomBar,
      ),
      body: Column(
        children: [
          _Collapse(
            show: showTop,
            alignment: Alignment.bottomCenter,
            child: topBar,
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: _selectedIndex != 2,
                    removeBottom: true,
                    child: IndexedStack(
                      index: _selectedIndex,
                      children: [
                        _FeedTab(
                          active: _selectedIndex == 0,
                          bottomInset: media.padding.bottom,
                        ),
                        ExploreScreen(
                          active: onDiscover,
                          topInset: media.padding.top,
                          bottomInset: media.padding.bottom,
                        ),
                        ScenesScreen(active: _selectedIndex == 2),
                        const JourneysScreen(),
                        const _ProfileTab(),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 5,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 220),
                      opacity: showTop ? 1 : 0,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x33000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Collapse extends StatelessWidget {
  const _Collapse({
    required this.show,
    required this.alignment,
    required this.child,
  });

  final bool show;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: show ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) {
        if (t == 0) return const SizedBox(width: double.infinity);
        return ClipRect(
          child: Align(alignment: alignment, heightFactor: t, child: child),
        );
      },
    );
  }
}

class _FeedTab extends ConsumerStatefulWidget {
  const _FeedTab({required this.active, required this.bottomInset});

  final bool active;
  final double bottomInset;

  @override
  ConsumerState<_FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends ConsumerState<_FeedTab> {
  final _scroll = ScrollController();
  late final ScrollBarsWatcher _watcher;

  @override
  void initState() {
    super.initState();
    _watcher = ScrollBarsWatcher(_scroll, (hide) {
      if (!widget.active) return;
      ref.read(chromeProvider.notifier).set(hideTop: hide, hideBottom: hide);
    });
  }

  @override
  void dispose() {
    _watcher.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedProvider);
    final posts = feed.value;
    final hideBottom = ref.watch(chromeProvider).hideBottom && widget.active;

    Future<void> refresh() async {
      ref.invalidate(feedProvider);
      ref.invalidate(momentsProvider);
      await Future.wait([
        settle(ref.read(feedProvider.future)),
        settle(ref.read(momentsProvider.future)),
        settle(ref.read(likesProvider.notifier).refresh()),
      ]);
      if (mounted && ref.read(feedProvider).hasError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Can't refresh right now")),
        );
      }
    }

    Widget content() {
      if (posts == null) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.25),
            if (feed.isLoading)
              const Center(child: CircularProgressIndicator())
            else
              OfflineNotice(onRetry: refresh),
          ],
        );
      }
      return ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(bottom: hideBottom ? widget.bottomInset : 0),
        itemCount: posts.isEmpty ? 2 : posts.length + 1,
        separatorBuilder: (context, i) => const SizedBox(height: 16),
        itemBuilder: (context, i) {
          if (i == 0) return const MomentsBar();
          if (posts.isEmpty) {
            return const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Center(child: Text('No posts yet.')),
            );
          }
          return PostCard(post: posts[i - 1], interactive: true);
        },
      );
    }

    return RefreshIndicator(onRefresh: refresh, child: content());
  }
}

class _ProfileTab extends ConsumerWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    if (userId == null) return const SizedBox.shrink();
    return ProfileView(userId: userId);
  }
}