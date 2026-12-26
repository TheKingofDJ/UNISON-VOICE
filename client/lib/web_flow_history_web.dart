import 'dart:html' as html;

import 'web_flow_history.dart';

/// Web: real browser history entries for the flow steps.
class WebFlowHistoryApiImpl implements WebFlowHistoryApi {
  @override
  void replace(String state) => html.window.history.replaceState(state, '', '');

  @override
  void push(String state) => html.window.history.pushState(state, '', '');

  @override
  Stream<Object?> get pops =>
      html.window.onPopState.map((event) => event.state);
}
