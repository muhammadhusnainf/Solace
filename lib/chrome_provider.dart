import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChromeState {
  const ChromeState({this.hideTop = false, this.hideBottom = false});

  final bool hideTop;
  final bool hideBottom;
}

class ChromeNotifier extends Notifier<ChromeState> {
  @override
  ChromeState build() => const ChromeState();

  void set({required bool hideTop, required bool hideBottom}) {
    if (state.hideTop == hideTop && state.hideBottom == hideBottom) return;
    state = ChromeState(hideTop: hideTop, hideBottom: hideBottom);
  }

  void reset() => set(hideTop: false, hideBottom: false);
}

final chromeProvider =
    NotifierProvider<ChromeNotifier, ChromeState>(ChromeNotifier.new);

class ScrollBarsWatcher {
  ScrollBarsWatcher(this.controller, this.onChange) {
    controller.addListener(_tick);
  }

  final ScrollController controller;
  final void Function(bool hide) onChange;
  double _last = 0;
  double _travel = 0;

  void dispose() => controller.removeListener(_tick);

  void _tick() {
    if (!controller.hasClients) return;
    final position = controller.position;
    final offset = position.pixels;
    final delta = offset - _last;
    _last = offset;

    if (offset <= 24) {
      _travel = 0;
      onChange(false);
      return;
    }
    if (delta == 0) return;
    if ((delta > 0) != (_travel > 0)) _travel = 0;
    _travel += delta;

    if (_travel > 28) {
      if (position.maxScrollExtent > 400) onChange(true);
    } else if (_travel < -20) {
      onChange(false);
    }
  }
}
