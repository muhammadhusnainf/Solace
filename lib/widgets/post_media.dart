import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../models.dart';
import '../cached_image.dart';
import '../mk_video.dart';

String videoPosterUrl(String url) {
  final dot = url.lastIndexOf('.');
  final slash = url.lastIndexOf('/');
  if (dot <= slash) return url;
  return '${url.substring(0, dot)}.jpg';
}

class PostMedia extends StatelessWidget {
  const PostMedia({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    if (post.isVideo) return _VideoView(url: post.imageUrl!, autoplay: true);
    return Image(
      image: cachedImage(post.imageUrl!),
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => const SizedBox(
        height: 120,
        child: Center(child: Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}

class PostThumb extends StatelessWidget {
  const PostThumb({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (!post.isVideo) {
      return Image(
        image: cachedImage(post.imageUrl!),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          color: scheme.surfaceContainerHighest,
          child: const Icon(Icons.broken_image_outlined),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Image(
          image: cachedImage(videoPosterUrl(post.imageUrl!)),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Container(
            color: scheme.surfaceContainerHighest,
            child: const Icon(Icons.videocam_outlined),
          ),
        ),
        const Positioned(
          top: 6,
          right: 6,
          child: Icon(Icons.play_circle_fill, color: Colors.white, size: 22),
        ),
      ],
    );
  }
}

bool _videoSoundOn = false;

class UrlVideo extends StatelessWidget {
  const UrlVideo({super.key, required this.url, this.autoplay = false});

  final String url;
  final bool autoplay;

  @override
  Widget build(BuildContext context) =>
      _VideoView(url: url, autoplay: autoplay);
}

class _VideoView extends StatefulWidget {
  const _VideoView({required this.url, required this.autoplay});

  final String url;
  final bool autoplay;

  @override
  State<_VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<_VideoView>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  static _VideoViewState? _active;

  MkController? _controller;
  bool _loading = false;
  bool _failed = false;
  bool _wantPlay = false;
  bool _userPaused = false;
  bool _inFrame = false;
  bool _fullscreen = false;
  Duration _resumeAt = Duration.zero;
  int _token = 0;
  final _detectorKey = UniqueKey();

  @override
  bool get wantKeepAlive => _fullscreen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VisibilityDetectorController.instance.updateInterval =
        const Duration(milliseconds: 150);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pause();
    } else if (_inFrame && widget.autoplay && !_userPaused && !_fullscreen) {
      _play();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _token++;
    if (_active == this) _active = null;
    _controller?.dispose();
    super.dispose();
  }

  void _onVisibility(VisibilityInfo info) {
    if (!mounted || _fullscreen) return;
    final fraction = info.visibleFraction;
    if (fraction >= 0.6) {
      _inFrame = true;
      if (widget.autoplay && !_userPaused) _play();
    } else if (fraction < 0.5) {
      _inFrame = false;
      _userPaused = false;
      _pause();
      if (fraction == 0) _release();
    }
  }

  void _pause() {
    _wantPlay = false;
    _controller?.pause();
  }

  void _play() {
    _wantPlay = true;
    final c = _controller;
    if (c == null) {
      if (!_loading) _start();
      return;
    }
    if (!identical(_active, this)) {
      _active?._pause();
      _active = this;
    }
    c.play();
  }

  void _release() {
    _token++;
    final c = _controller;
    if (c == null && !_loading) return;
    if (c != null) _resumeAt = c.value.position;
    _controller = null;
    _loading = false;
    if (_active == this) _active = null;
    setState(() {});
    if (c != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
    }
  }

  Future<void> _start() async {
    final token = ++_token;
    setState(() {
      _loading = true;
      _failed = false;
    });

    final c = MkController(widget.url);
    try {
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(_videoSoundOn ? 1 : 0);
      if (_resumeAt > Duration.zero &&
          (c.value.duration == Duration.zero ||
              _resumeAt < c.value.duration)) {
        await c.seekTo(_resumeAt);
      }
    } catch (_) {
      c.dispose();
      if (mounted && token == _token) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
      return;
    }

    if (!mounted || token != _token) {
      c.dispose();
      return;
    }

    setState(() {
      _controller = c;
      _loading = false;
    });
    if (_wantPlay) {
      _claimActive();
      await c.play();
    }
  }

  void _onToggle(bool playing) {
    _wantPlay = playing;
    _userPaused = !playing;
    if (playing) _claimActive();
  }

  void _claimActive() {
    final other = _active;
    if (other != null && !identical(other, this)) other._pause();
    _active = this;
  }

  Future<void> _openFullscreen() async {
    final c = _controller;
    if (c == null || _fullscreen) return;
    _fullscreen = true;
    updateKeepAlive();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenVideoPage(
          controller: c,
          onToggle: _onToggle,
        ),
      ),
    );
    _fullscreen = false;
    if (mounted) updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return VisibilityDetector(
      key: _detectorKey,
      onVisibilityChanged: _onVisibility,
      child: _content(),
    );
  }

  Widget _content() {
    final c = _controller;
    if (c == null) return _poster();
    return _VideoSurface(
      controller: c,
      fullscreen: false,
      onExpand: _openFullscreen,
      onToggle: _onToggle,
    );
  }

  Widget _poster() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _userPaused = false;
        _play();
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image(
            image: cachedImage(videoPosterUrl(widget.url)),
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              height: 220,
              width: double.infinity,
              color: Colors.black87,
            ),
          ),
          if (_loading)
            const CircularProgressIndicator(color: Colors.white)
          else if (_failed)
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, color: Colors.white, size: 40),
                SizedBox(height: 4),
                Text('Could not play, tap to retry',
                    style: TextStyle(color: Colors.white)),
              ],
            )
          else
            const Icon(Icons.play_circle_fill, color: Colors.white, size: 64),
        ],
      ),
    );
  }
}

class _FullscreenVideoPage extends StatefulWidget {
  const _FullscreenVideoPage({required this.controller, this.onToggle});

  final MkController controller;
  final ValueChanged<bool>? onToggle;

  @override
  State<_FullscreenVideoPage> createState() => _FullscreenVideoPageState();
}

class _FullscreenVideoPageState extends State<_FullscreenVideoPage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.controller.value.aspectRatio > 1) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: _VideoSurface(
            controller: widget.controller,
            fullscreen: true,
            onExpand: () => Navigator.of(context).pop(),
            onToggle: widget.onToggle,
          ),
        ),
      ),
    );
  }
}

class _VideoSurface extends StatefulWidget {
  const _VideoSurface({
    required this.controller,
    required this.fullscreen,
    required this.onExpand,
    this.onToggle,
  });

  final MkController controller;
  final bool fullscreen;
  final VoidCallback onExpand;
  final ValueChanged<bool>? onToggle;

  @override
  State<_VideoSurface> createState() => _VideoSurfaceState();
}

class _VideoSurfaceState extends State<_VideoSurface> {
  int _skipSeconds = 0;
  bool _fast = false;
  Timer? _skipTimer;

  Duration? _queuedSeek;
  Duration? _wantedPos;
  bool _seeking = false;

  MkController get _c => widget.controller;

  @override
  void dispose() {
    _skipTimer?.cancel();
    if (_fast) _setSpeed(1);
    super.dispose();
  }

  static const _endMargin = Duration(milliseconds: 500);

  void _toggle() {
    final v = _c.value;
    final playing = v.isPlaying;
    if (!playing &&
        v.duration > Duration.zero &&
        v.position >= v.duration - const Duration(milliseconds: 200)) {
      _seekTo(Duration.zero);
    }
    playing ? _c.pause() : _c.play();
    widget.onToggle?.call(!playing);
  }

  void _toggleMute() {
    final turnOn = _c.value.volume == 0;
    _c.setVolume(turnOn ? 1 : 0);
    _videoSoundOn = turnOn;
  }

  Future<void> _seekTo(Duration target) async {
    final total = _c.value.duration;
    if (target < Duration.zero) target = Duration.zero;
    if (total > Duration.zero) {
      final latest = total > _endMargin ? total - _endMargin : Duration.zero;
      if (target > latest) target = latest;
    }

    _wantedPos = target;
    _queuedSeek = target;
    if (_seeking) return;
    _seeking = true;
    try {
      while (_queuedSeek != null) {
        final t = _queuedSeek!;
        _queuedSeek = null;
        await _c.seekTo(t);
      }
    } catch (_) {
    } finally {
      _seeking = false;
      _wantedPos = null;
    }
  }

  void _skip(int seconds) {
    final from = _wantedPos ?? _c.value.position;
    _seekTo(from + Duration(seconds: seconds));

    _skipTimer?.cancel();
    setState(() => _skipSeconds = seconds);
    _skipTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _skipSeconds = 0);
    });
  }

  Future<void> _setSpeed(double speed) async {
    try {
      await _c.setPlaybackSpeed(speed);
    } catch (_) {}
  }

  void _fastStart() {
    if (!_c.value.isPlaying) return;
    _setSpeed(2);
    setState(() => _fast = true);
  }

  void _fastEnd() {
    if (!_fast) return;
    _setSpeed(1);
    setState(() => _fast = false);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _zone({required int flex, required VoidCallback onDoubleTap}) {
    return Expanded(
      flex: flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        onDoubleTap: onDoubleTap,
        onLongPressStart: (_) => _fastStart(),
        onLongPressEnd: (_) => _fastEnd(),
        onLongPressCancel: _fastEnd,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ratio = c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9;

    return AspectRatio(
      aspectRatio: ratio,
      child: Stack(
        alignment: Alignment.center,
        children: [
          MkVideoView(c),
          Row(children: [
            _zone(flex: 3, onDoubleTap: () => _skip(-10)),
            _zone(flex: 4, onDoubleTap: widget.onExpand),
            _zone(flex: 3, onDoubleTap: () => _skip(10)),
          ]),
          IgnorePointer(
            child: ValueListenableBuilder<MkValue>(
              valueListenable: c,
              builder: (context, value, _) => value.isPlaying
                  ? const SizedBox.shrink()
                  : const Icon(Icons.play_circle_fill,
                      color: Colors.white, size: 64),
            ),
          ),
          if (_fast)
            Positioned(
              top: 12,
              child: IgnorePointer(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fast_forward, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text('2x speed', style: TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ),
          if (_skipSeconds != 0)
            Align(
              alignment: _skipSeconds < 0
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _skipSeconds < 0 ? '10 sec back' : '10 sec forward',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<MkValue>(
                  valueListenable: c,
                  builder: (context, value, _) => IconButton(
                    onPressed: _toggleMute,
                    icon: Icon(
                      value.volume == 0 ? Icons.volume_off : Icons.volume_up,
                      color: Colors.white,
                    ),
                    style: IconButton.styleFrom(
                        backgroundColor: Colors.black38),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onExpand,
                  icon: Icon(
                    widget.fullscreen
                        ? Icons.fullscreen_exit
                        : Icons.fullscreen,
                    color: Colors.white,
                  ),
                  style: IconButton.styleFrom(backgroundColor: Colors.black38),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ValueListenableBuilder<MkValue>(
              valueListenable: c,
              builder: (context, value, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_fmt(value.position),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12)),
                        Text(_fmt(value.duration),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
                  MkProgressBar(c, padding: const EdgeInsets.only(top: 6)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
