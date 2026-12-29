import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class MkValue {
  const MkValue({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.isPlaying = false,
    this.volume = 1,
    this.aspectRatio = 0,
  });

  final Duration position;
  final Duration duration;
  final Duration buffered;
  final bool isPlaying;
  final double volume;
  final double aspectRatio;

  MkValue copyWith({
    Duration? position,
    Duration? duration,
    Duration? buffered,
    bool? isPlaying,
    double? volume,
    double? aspectRatio,
  }) {
    return MkValue(
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffered: buffered ?? this.buffered,
      isPlaying: isPlaying ?? this.isPlaying,
      volume: volume ?? this.volume,
      aspectRatio: aspectRatio ?? this.aspectRatio,
    );
  }
}

class MkController extends ValueNotifier<MkValue> {
  MkController(this.url)
      : _player = Player(),
        super(const MkValue()) {
    video = VideoController(_player);
    _ready.future.catchError((_) {});
  }

  final String url;
  final Player _player;
  late final VideoController video;
  final List<StreamSubscription<dynamic>> _subs = [];
  final Completer<void> _ready = Completer<void>();
  bool _disposed = false;

  void _set(MkValue next) {
    if (!_disposed) value = next;
  }

  void _onParams(VideoParams p) {
    final w = p.dw ?? 0;
    final h = p.dh ?? 0;
    if (w <= 0 || h <= 0) return;
    var ratio = w / h;
    if ((p.rotate ?? 0) % 180 != 0) ratio = 1 / ratio;
    _set(value.copyWith(aspectRatio: ratio));
    if (!_ready.isCompleted) _ready.complete();
  }

  void _onError(String message) {
    debugPrint('player error $message');
    if (!_ready.isCompleted) _ready.completeError(StateError(message));
  }

  Future<void> initialize() async {
    final p = _player;
    _subs.addAll([
      p.stream.playing.listen((v) => _set(value.copyWith(isPlaying: v))),
      p.stream.position.listen((v) => _set(value.copyWith(position: v))),
      p.stream.duration.listen((v) => _set(value.copyWith(duration: v))),
      p.stream.buffer.listen((v) => _set(value.copyWith(buffered: v))),
      p.stream.videoParams.listen(_onParams),
      p.stream.error.listen(_onError),
    ]);
    await p.setPlaylistMode(PlaylistMode.single);
    await p.open(Media(url), play: false);
    await _ready.future.timeout(const Duration(seconds: 20));
  }

  Future<void> play() async {
    if (_disposed) return;
    _set(value.copyWith(isPlaying: true));
    await _player.play();
  }

  Future<void> pause() async {
    if (_disposed) return;
    _set(value.copyWith(isPlaying: false));
    await _player.pause();
  }

  Future<void> seekTo(Duration target) async {
    if (_disposed) return;
    _set(value.copyWith(position: target));
    await _player.seek(target);
  }

  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    _set(value.copyWith(volume: volume));
    await _player.setVolume(volume * 100);
  }

  Future<void> setLooping(bool loop) async {
    if (_disposed) return;
    await _player.setPlaylistMode(loop ? PlaylistMode.single : PlaylistMode.none);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    if (_disposed) return;
    await _player.setRate(speed);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (!_ready.isCompleted) _ready.completeError(StateError('disposed'));
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _player.dispose();
    super.dispose();
  }
}

class MkVideoView extends StatelessWidget {
  const MkVideoView(this.controller, {super.key, this.fit = BoxFit.contain});

  final MkController controller;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Video(
      controller: controller.video,
      controls: NoVideoControls,
      fit: fit,
    );
  }
}

class MkProgressBar extends StatefulWidget {
  const MkProgressBar(
    this.controller, {
    super.key,
    this.padding = EdgeInsets.zero,
    this.playedColor = const Color.fromRGBO(255, 0, 0, 0.7),
    this.bufferedColor = const Color.fromRGBO(50, 50, 200, 0.2),
    this.backgroundColor = const Color.fromRGBO(200, 200, 200, 0.5),
  });

  final MkController controller;
  final EdgeInsets padding;
  final Color playedColor;
  final Color bufferedColor;
  final Color backgroundColor;

  @override
  State<MkProgressBar> createState() => _MkProgressBarState();
}

class _MkProgressBarState extends State<MkProgressBar> {
  double? _drag;
  bool _wasPlaying = false;
  DateTime _lastSeek = DateTime.fromMillisecondsSinceEpoch(0);

  MkController get _c => widget.controller;

  double _fractionAt(double dx, double width) {
    final track = width - widget.padding.horizontal;
    if (track <= 0) return 0;
    return ((dx - widget.padding.left) / track).clamp(0.0, 1.0).toDouble();
  }

  void _seekFraction(double fraction, {bool force = false}) {
    final total = _c.value.duration;
    if (total <= Duration.zero) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSeek) < const Duration(milliseconds: 120)) {
      return;
    }
    _lastSeek = now;
    _c.seekTo(total * fraction);
  }

  Widget _bar(double played, double buffered) {
    Widget layer(double factor, Color color) => Positioned.fill(
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: factor,
            child: ColoredBox(color: color),
          ),
        );

    return Padding(
      padding: widget.padding,
      child: SizedBox(
        height: 5,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: widget.backgroundColor)),
            layer(buffered, widget.bufferedColor),
            layer(played, widget.playedColor),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MkValue>(
      valueListenable: _c,
      builder: (context, value, _) {
        final total = value.duration.inMilliseconds;
        double frac(Duration d) => total <= 0
            ? 0
            : (d.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
        final played = _drag ?? frac(value.position);
        final buffered = frac(value.buffered);

        return LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _seekFraction(
                _fractionAt(d.localPosition.dx, width),
                force: true,
              ),
              onHorizontalDragStart: (d) {
                if (total <= 0) return;
                _wasPlaying = _c.value.isPlaying;
                if (_wasPlaying) _c.pause();
                setState(() => _drag = _fractionAt(d.localPosition.dx, width));
              },
              onHorizontalDragUpdate: (d) {
                if (_drag == null) return;
                final f = _fractionAt(d.localPosition.dx, width);
                setState(() => _drag = f);
                _seekFraction(f);
              },
              onHorizontalDragEnd: (_) {
                final f = _drag;
                if (f == null) return;
                _seekFraction(f, force: true);
                setState(() => _drag = null);
                if (_wasPlaying) _c.play();
              },
              child: _bar(played, buffered),
            );
          },
        );
      },
    );
  }
}
