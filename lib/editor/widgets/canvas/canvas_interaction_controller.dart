import 'package:flutter/foundation.dart';

import 'canvas_models.dart';

class CanvasInteractionController extends ChangeNotifier {
  CanvasInteractionMode _mode = CanvasInteractionMode.idle;
  TransformSession? _session;

  CanvasInteractionMode get mode => _mode;
  TransformSession? get session => _session;
  bool get isIdle => _mode == CanvasInteractionMode.idle;

  void begin(TransformSession session) {
    _mode = session.mode;
    _session = session;
    notifyListeners();
  }

  void markHistoryOpened() {
    final current = _session;
    if (current == null || current.historyOpened) return;
    _session = current.copyWith(historyOpened: true);
    notifyListeners();
  }

  void end() {
    if (_mode == CanvasInteractionMode.idle && _session == null) return;
    _mode = CanvasInteractionMode.idle;
    _session = null;
    notifyListeners();
  }
}
