/// Browser-history sync for the web first-visit flow (login → about →
/// consent). The flow is a state machine, not routes — without history
/// entries the browser Back button leaves the site instead of going back
/// one step.
library;

/// Platform seam: the web binding uses dart:html, tests use a fake.
abstract class WebFlowHistoryApi {
  void replace(String state);
  void push(String state);
  Stream<Object?> get pops;
}

class WebFlowNav {
  WebFlowNav(this._api);

  final WebFlowHistoryApi _api;

  /// Set before [enter]; receives the popped history state (a step name,
  /// or null when the browser left the flow's first entry).
  void Function(Object? state)? onPop;

  bool _attached = false;

  void attach() {
    if (_attached) return;
    _attached = true;
    _api.pops.listen((state) => onPop?.call(state));
  }

  void enter(String step) => _api.replace(step);

  void advance(String step) => _api.push(step);
}
