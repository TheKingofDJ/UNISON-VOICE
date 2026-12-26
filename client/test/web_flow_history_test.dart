import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/web_flow_history.dart';

class FakeHistoryApi implements WebFlowHistoryApi {
  final List<String> pushed = [];
  String? replaced;
  final _pops = StreamController<Object?>.broadcast();

  @override
  void replace(String state) => replaced = state;

  @override
  void push(String state) => pushed.add(state);

  @override
  Stream<Object?> get pops => _pops.stream;

  void pop(Object? state) => _pops.add(state);
}

void main() {
  test('entering the flow replaces the current entry with the login step',
      () async {
    final api = FakeHistoryApi();
    final nav = WebFlowNav(api)..attach();
    nav.enter('login');
    expect(api.replaced, 'login');
    expect(api.pushed, isEmpty);
  });

  test('advancing pushes one entry per step', () async {
    final api = FakeHistoryApi();
    final nav = WebFlowNav(api)..attach();
    nav.enter('login');
    nav.advance('about');
    nav.advance('consent');
    expect(api.pushed, ['about', 'consent']);
  });

  test('a browser pop to a stored step reports it (Back returns a step)',
      () async {
    final api = FakeHistoryApi();
    final nav = WebFlowNav(api)..attach();
    final seen = <Object?>[];
    nav.onPop = seen.add;
    api.pop('about');
    await pumpEventQueue;
    expect(seen.single, 'about');
  });

  test('a pop with no state (left the site) reports null', () async {
    final api = FakeHistoryApi();
    final nav = WebFlowNav(api)..attach();
    final seen = <Object?>[];
    nav.onPop = seen.add;
    api.pop(null);
    await pumpEventQueue;
    expect(seen.single, isNull);
  });
}
