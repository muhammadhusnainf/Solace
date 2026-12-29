import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../cached_image.dart';
import '../chrome_provider.dart';
import '../feed_provider.dart';
import '../likes_provider.dart';
import '../models.dart';
import '../refresh_utils.dart';
import '../search_provider.dart';
import '../widgets/highlight_text.dart';
import '../widgets/offline_notice.dart';
import '../widgets/post_card.dart';
import '../widgets/post_wall_tile.dart';
import 'profile_screen.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({
    super.key,
    required this.active,
    required this.topInset,
    required this.bottomInset,
  });

  final bool active;
  final double topInset;
  final double bottomInset;

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _debounce;
  String _query = '';
  bool _searching = false;
  double _last = 0;
  double _travel = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final left = !widget.active && oldWidget.active;
    if (left && (_searching || _query.isNotEmpty)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeSearch();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setBars({required bool hideTop, required bool hideBottom}) {
    ref
        .read(chromeProvider.notifier)
        .set(hideTop: hideTop, hideBottom: hideBottom);
  }

  void _onScroll() {
    if (_searching || !_scroll.hasClients) return;
    final offset = _scroll.offset;
    final delta = offset - _last;
    _last = offset;

    if (offset <= 24) {
      _travel = 0;
      _setBars(hideTop: false, hideBottom: false);
      return;
    }
    if (delta == 0) return;
    if ((delta > 0) != (_travel > 0)) _travel = 0;
    _travel += delta;

    if (_travel > 28) {
      if (_scroll.position.maxScrollExtent > 400) {
        _setBars(hideTop: true, hideBottom: true);
      }
    } else if (_travel < -20) {
      _setBars(hideTop: false, hideBottom: false);
    }
  }

  void _openSearch() {
    setState(() => _searching = true);
    _setBars(hideTop: true, hideBottom: false);
    _focus.requestFocus();
  }

  void _closeSearch() {
    _debounce?.cancel();
    _controller.clear();
    _focus.unfocus();
    setState(() {
      _searching = false;
      _query = '';
    });
    _setBars(hideTop: false, hideBottom: false);
  }

  void _onChanged(String text) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _run(text));
  }

  void _run(String text) {
    _debounce?.cancel();
    final term = text.trim();
    if (term != _query) setState(() => _query = term);
  }

  void _clearText() {
    _controller.clear();
    _run('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final chrome = ref.watch(chromeProvider);
    final scheme = Theme.of(context).colorScheme;
    final iconHidden = _searching || chrome.hideTop;

    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Stack(
        children: [
          Positioned.fill(child: _query.isEmpty ? _wall(chrome) : _results()),
          Positioned(
            top: 8,
            right: 12,
            child: IgnorePointer(
              ignoring: iconHidden,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                offset: iconHidden ? const Offset(0, -2.5) : Offset.zero,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: iconHidden ? 0 : 1,
                  child: Material(
                    elevation: 3,
                    shape: const CircleBorder(),
                    color: scheme.surfaceContainerHigh,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _openSearch,
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(Icons.search),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: widget.topInset + 8,
            left: 12,
            right: 12,
            child: IgnorePointer(
              ignoring: !_searching,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _searching ? 1 : 0,
                child: _searchBar(scheme),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchBar(ColorScheme scheme) {
    return Material(
      elevation: 3,
      color: scheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: _closeSearch,
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _run,
                decoration: const InputDecoration(
                  hintText: 'Search posts and people',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
            if (_controller.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: _clearText,
              ),
          ],
        ),
      ),
    );
  }

  Widget _wall(ChromeState chrome) {
    final feed = ref.watch(feedProvider);
    final posts = feed.value;
    final scheme = Theme.of(context).colorScheme;
    final topPad = _searching
        ? widget.topInset + 64
        : (chrome.hideTop ? widget.topInset : 0.0);
    final bottomPad = (chrome.hideBottom ? widget.bottomInset : 0.0) + 2;

    Future<void> refresh() async {
      ref.invalidate(feedProvider);
      await Future.wait([
        settle(ref.read(feedProvider.future)),
        settle(ref.read(likesProvider.notifier).refresh()),
      ]);
    }

    Widget content() {
      if (posts == null) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: topPad + MediaQuery.sizeOf(context).height * 0.2,
            ),
            if (feed.isLoading)
              const Center(child: CircularProgressIndicator())
            else
              OfflineNotice(onRetry: refresh),
          ],
        );
      }
      if (posts.isEmpty) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: topPad + 200),
            const Center(child: Text('Nothing to explore yet.')),
          ],
        );
      }
      final width = MediaQuery.of(context).size.width;
      final columns = width >= 1024 ? 4 : (width >= 640 ? 3 : 2);

      return NotificationListener<ScrollStartNotification>(
        onNotification: (_) {
          FocusScope.of(context).unfocus();
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 72, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Explore posts',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Made for you to discover',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(2, 0, 2, bottomPad),
              sliver: SliverMasonryGrid.count(
  crossAxisCount: columns,
  mainAxisSpacing: 6,
  crossAxisSpacing: 6,
  childCount: posts.length,
  itemBuilder: (context, i) => PostWallTile(post: posts[i]),
),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(onRefresh: refresh, child: content());
  }

  Widget _results() {
    final results = ref.watch(searchProvider(_query));

    return results.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Search failed: $err')),
      data: (data) {
        if (data.isEmpty) {
          return Center(child: Text('No results for "$_query".'));
        }
        return ListView(
          padding: EdgeInsets.only(top: widget.topInset + 64, bottom: 16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (data.users.isNotEmpty) ...[
              const _SectionHeader('People'),
              for (final u in data.users) _UserTile(user: u, query: _query),
            ],
            if (data.posts.isNotEmpty) ...[
              const _SectionHeader('Posts'),
              for (final p in data.posts) ...[
                PostCard(post: p, interactive: true, highlight: _query),
                const SizedBox(height: 16),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({required this.user, required this.query});

  final AppUser user;
  final String query;

  @override
  Widget build(BuildContext context) {
    final hasPic = user.profilePicUrl != null && user.profilePicUrl!.isNotEmpty;

    return ListTile(
      leading: CircleAvatar(
        backgroundImage: hasPic ? cachedImage(user.profilePicUrl!) : null,
        child: hasPic ? null : const Icon(Icons.person),
      ),
      title: HighlightText(
        user.fullName.isNotEmpty ? user.fullName : user.username,
        query: query,
      ),
      subtitle: HighlightText('@${user.username}', query: query),
      onTap: () => openProfile(context, user.id),
    );
  }
}
