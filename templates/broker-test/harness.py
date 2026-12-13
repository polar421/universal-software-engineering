#!/usr/bin/env python3
"""Broker-neutral delivery test harness.

The adapter owns the client-specific calls. The harness owns the scenario and
the assertions, so the same checks can run against RabbitMQ, Kafka, Redis
Streams or NATS JetStream without pretending their semantics are identical.

Run the self-test:
    python3 harness.py --selftest
"""

from __future__ import annotations

import argparse
import hashlib
import sys
import time
from dataclasses import dataclass, field
from typing import Protocol


def message_id(payload: bytes) -> str:
    return hashlib.sha256(payload).hexdigest()[:16]


class BrokerAdapter(Protocol):
    def publish(self, payload: bytes) -> None: ...
    def consume(self, timeout: float = 5.0) -> list[bytes]: ...
    def ack(self, payload: bytes) -> None: ...
    def nack(self, payload: bytes, requeue: bool) -> None: ...
    def restart(self) -> None: ...


@dataclass
class Observation:
    name: str
    ok: bool
    detail: dict[str, object] = field(default_factory=dict)

    def line(self) -> str:
        fields = " ".join(f"{key}={value}" for key, value in self.detail.items())
        return f"{self.name}={'ok' if self.ok else 'fail'} {fields}".strip()


class DemoAdapter:
    """In-memory adapter used only by --selftest.

    It models at-least-once delivery: consume() leaves the message pending until
    ack(), and restart() requeues every unacked message.
    """

    def __init__(self) -> None:
        self.queue: list[bytes] = []
        self.pending: list[bytes] = []
        self.acked: list[bytes] = []
        self.dead: list[bytes] = []
        self.restarts = 0

    def publish(self, payload: bytes) -> None:
        self.queue.append(payload)

    def consume(self, timeout: float = 5.0) -> list[bytes]:
        del timeout
        if not self.queue:
            return []
        payload = self.queue.pop(0)
        self.pending.append(payload)
        return [payload]

    def ack(self, payload: bytes) -> None:
        if payload in self.pending:
            self.pending.remove(payload)
            self.acked.append(payload)

    def nack(self, payload: bytes, requeue: bool) -> None:
        if payload not in self.pending:
            return
        self.pending.remove(payload)
        if requeue:
            self.queue.append(payload)
        else:
            self.dead.append(payload)

    def restart(self) -> None:
        self.restarts += 1
        self.queue.extend(self.pending)
        self.pending.clear()


class Harness:
    def __init__(self, adapter: BrokerAdapter, name: str = "broker") -> None:
        self.adapter = adapter
        self.name = name
        self.observations: list[Observation] = []

    def _record(self, name: str, ok: bool, **detail: object) -> Observation:
        observation = Observation(name, ok, detail)
        self.observations.append(observation)
        print(observation.line(), flush=True)
        return observation

    def _drain(self, limit: int = 100) -> int:
        """Consume and acknowledge anything already queued.

        Each check starts from a quiet queue so a leftover message from the
        previous check cannot satisfy (or fail) the next assertion.
        """
        drained = 0
        for _ in range(limit):
            messages = self.adapter.consume(timeout=0)
            if not messages:
                break
            for message in messages:
                self.adapter.ack(message)
                drained += 1
        return drained

    def assert_delivery(self, count: int = 20) -> Observation:
        payloads = [f"{self.name}-{index}-{time.time_ns()}".encode() for index in range(count)]
        for payload in payloads:
            self.adapter.publish(payload)
        received: list[bytes] = []
        deadline = time.time() + 30
        while len(received) < count and time.time() < deadline:
            received.extend(self.adapter.consume(timeout=2))
            for payload in received:
                self.adapter.ack(payload)
        distinct = len({message_id(item) for item in received})
        return self._record(
            f"{self.name}_delivery",
            len(received) == count and distinct == count,
            published=count,
            consumed=len(received),
            distinct=distinct,
        )

    def assert_duplicate_handling(self) -> Observation:
        payload = f"{self.name}-duplicate-{time.time_ns()}".encode()
        self.adapter.publish(payload)
        self.adapter.publish(payload)
        received = []
        deadline = time.time() + 10
        while time.time() < deadline and len(received) < 2:
            received.extend(self.adapter.consume(timeout=1))
        for item in received:
            self.adapter.ack(item)
        ids = {message_id(item) for item in received}
        return self._record(
            f"{self.name}_duplicates",
            len(received) >= 1,
            sent=2,
            received=len(received),
            distinct_ids=len(ids),
            note="consumer-must-dedupe" if len(received) == 2 else "broker-suppressed",
        )

    def assert_pending_redelivery(self) -> Observation:
        payloads = [f"{self.name}-pending-{index}".encode() for index in range(3)]
        for payload in payloads:
            self.adapter.publish(payload)
        pending = []
        for _ in payloads:
            pending.extend(self.adapter.consume(timeout=1))
        self.adapter.restart()
        redelivered = []
        deadline = time.time() + 5
        while time.time() < deadline and len(redelivered) < len(payloads):
            redelivered.extend(self.adapter.consume(timeout=1))
        for payload in redelivered:
            self.adapter.ack(payload)
        return self._record(
            f"{self.name}_pending",
            len(pending) == len(payloads) and len(redelivered) > 0,
            unacked=len(pending),
            redelivered=len(redelivered),
        )

    def assert_restart_persistence(self) -> Observation:
        self._drain()
        payload = f"{self.name}-restart-{time.time_ns()}".encode()
        self.adapter.publish(payload)
        self.adapter.restart()
        started = time.time()
        received = self.adapter.consume(timeout=10)
        recovery_ms = round((time.time() - started) * 1000)
        for item in received:
            self.adapter.ack(item)
        return self._record(
            f"{self.name}_restart",
            payload in received,
            persisted="yes" if payload in received else "no",
            recovery_ms=recovery_ms,
        )

    def summary(self) -> str:
        failed = [item for item in self.observations if not item.ok]
        return (
            f"{self.name}=ok checks={len(self.observations)} "
            f"failed={len(failed)}"
            if not failed
            else f"{self.name}=fail checks={len(self.observations)} failed={len(failed)}"
        )


def selftest() -> int:
    harness = Harness(DemoAdapter(), name="demo")
    harness.assert_delivery(count=10)
    harness.assert_duplicate_handling()
    harness.assert_pending_redelivery()
    harness.assert_restart_persistence()
    print(harness.summary())
    return 0 if all(item.ok for item in harness.observations) else 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--selftest", action="store_true", help="run the in-memory adapter checks")
    args = parser.parse_args()
    if not args.selftest:
        parser.error("nothing to run: implement an adapter and call Harness(adapter, name=...)")
    return selftest()


if __name__ == "__main__":
    sys.exit(main())
