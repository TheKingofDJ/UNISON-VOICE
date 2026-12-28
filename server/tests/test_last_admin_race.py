"""The last-admin check and the change it protects are one transaction.

Two admins removing each other at the same moment must never leave the
system without an active admin.
"""
import threading

import pytest

from app.auth.store import AccountsStore


def _store(path) -> AccountsStore:
    store = AccountsStore(str(path))
    store.init_schema()
    return store


def _active_admins(store: AccountsStore) -> int:
    return sum(1 for u in store.list_users() if u["role"] == "admin" and u["active"])


def _hold_after_guard(store: AccountsStore, barrier: threading.Barrier, monkeypatch) -> None:
    """Widens the race window: a thread that passed the guard waits until the
    other one passed it too (or gives up when the other one is locked out)."""
    guard = store._guard_last_admin

    def held(*args, **kwargs):
        guard(*args, **kwargs)
        try:
            barrier.wait(timeout=0.5)
        except threading.BrokenBarrierError:
            pass

    monkeypatch.setattr(store, "_guard_last_admin", held)


@pytest.mark.parametrize("action", ["deactivate_user", "delete_user"])
@pytest.mark.parametrize("workers", ["one_store", "two_stores"])
def test_two_admins_removing_each_other_keep_one(tmp_path, monkeypatch, action, workers):
    first = _store(tmp_path / "accounts.db")
    second = first if workers == "one_store" else _store(tmp_path / "accounts.db")
    a = first.create_user("admina", "Sup3rSecret!2026", role="admin")
    b = first.create_user("adminb", "Sup3rSecret!2026", role="admin")
    barrier = threading.Barrier(2)
    _hold_after_guard(first, barrier, monkeypatch)
    if second is not first:
        _hold_after_guard(second, barrier, monkeypatch)
    outcomes = []

    def remove(store, user_id):
        try:
            getattr(store, action)(user_id)
            outcomes.append("removed")
        except ValueError as exc:
            outcomes.append(str(exc))
        except Exception as exc:  # surfaces lock errors in the assertion
            outcomes.append(repr(exc))

    threads = [threading.Thread(target=remove, args=(first, a)),
               threading.Thread(target=remove, args=(second, b))]
    for t in threads:
        t.start()
    for t in threads:
        t.join(timeout=10)

    assert sorted(outcomes) == ["last_admin", "removed"]
    assert _active_admins(first) == 1


@pytest.mark.parametrize("action", ["deactivate_user", "delete_user"])
def test_rejected_removal_changes_nothing(tmp_path, action):
    store = _store(tmp_path / "accounts.db")
    admin = store.create_user("admina", "Sup3rSecret!2026", role="admin")
    token = store.create_session(admin)

    with pytest.raises(ValueError, match="last_admin"):
        getattr(store, action)(admin)

    assert _active_admins(store) == 1
    assert store.resolve_session(token) is not None


def test_failed_cascade_rolls_back_completely(tmp_path):
    store = _store(tmp_path / "accounts.db")
    user = store.create_user("pilot01", "GutesPasswort!23")
    token = store.create_session(user)
    db = store.connect()
    db.execute("CREATE TRIGGER block_delete BEFORE DELETE ON users "
               "BEGIN SELECT RAISE(ABORT, 'blocked'); END")
    db.commit()

    with pytest.raises(Exception, match="blocked"):
        store.delete_user(user)

    db.commit()  # a later write on the shared connection must not finish it
    assert store.resolve_session(token) is not None
