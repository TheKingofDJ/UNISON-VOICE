import 'web_flow_history.dart';

/// Native: no browser history — no-ops.
class WebFlowHistoryApiImpl implements WebFlowHistoryApi {
  @override
  void replace(String state) {}

  @override
  void push(String state) {}

  @override
  Stream<Object?> get pops => const Stream.empty();
}
