import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/local_store.dart';

void main() {
  test('undecided by default; separate opt-ins stay independent', () async {
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    expect(controller.decided, isFalse);
    expect(controller.cloudAllowed, isFalse);
    expect(controller.storeAllowed, isFalse);

    await controller.setCloudAllowed(true);
    expect(controller.cloudAllowed, isTrue);
    expect(controller.storeAllowed, isFalse, reason: 'the two opt-ins are unbundled');
    expect(controller.decided, isFalse, reason: 'both boxes must be decided before continuing');
    await controller.setStoreAllowed(true);
    expect(controller.decided, isTrue);
  });

  test('decisions persist and can be revoked as easily as granted', () async {
    final store = InMemoryLocalStore();
    final controller = ConsentController(store);
    await controller.load();
    await controller.setCloudAllowed(true);
    await controller.setStoreAllowed(true);

    final reloaded = ConsentController(store);
    await reloaded.load();
    expect(reloaded.cloudAllowed, isTrue);
    expect(reloaded.storeAllowed, isTrue);

    await reloaded.setStoreAllowed(false);
    expect(reloaded.storeAllowed, isFalse);
    expect(reloaded.cloudAllowed, isTrue, reason: 'revoking one must not touch the other');
  });

  test('withdrawAll resets both opt-ins', () async {
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    await controller.setCloudAllowed(true);
    await controller.setStoreAllowed(true);
    await controller.withdrawAll();
    expect(controller.cloudAllowed, isFalse);
    expect(controller.storeAllowed, isFalse);
    expect(controller.decided, isTrue, reason: 'a deliberate withdrawal is a decision');
  });
}
