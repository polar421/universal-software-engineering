---
title: "Template: broker integration test"
topic: "templates/broker-test/README"
scope: "A broker-neutral delivery, duplicate, acknowledgement, retry and restart harness with a runnable in-memory self-test"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.rabbitmq.com/docs/confirms
  - https://kafka.apache.org/documentation/
  - https://redis.io/docs/latest/develop/data-types/streams/
  - https://docs.nats.io/nats-concepts/jetstream
related:
  - references/engineering/networking/messaging-brokers.md
---

# Broker integration test template

A small harness for testing message delivery, duplicates, acknowledgements,
retries, dead letters and restart recovery against a real broker. It is
deliberately broker-neutral: implement an adapter for the client you use, then
reuse the same assertions.

## Files

- `harness.py`: `Harness` (publish/consume/dedupe/restart/timeout assertions), a
  `BrokerAdapter` protocol and an in-memory `DemoAdapter` used by `--selftest`.
- `README.md`: this file.

## Run the self-test

```bash
python3 harness.py --selftest
```

It proves the assertion logic without a broker. Use it before adapting the
harness so a failure is in the adapter, not the test framework.

## Adapt to a broker

Implement four methods:

```python
class MyAdapter(BrokerAdapter):
    def publish(self, message_id: str, payload: bytes) -> None: ...
    def consume(self, timeout: float) -> list[bytes]: ...
    def ack(self, message: bytes) -> None: ...          # or commit offset
    def nack(self, message: bytes, requeue: bool) -> None: ...
    def restart(self) -> None: ...                       # broker or worker
```

Then run the common checks:

```python
h = Harness(MyAdapter(), name="my-broker")
h.assert_delivery(count=20)
h.assert_duplicate_handling()
h.assert_pending_redelivery()
h.assert_retry_and_dead_letter(attempts=3)
h.assert_restart_persistence()
print(h.summary())
```

Each check returns a dataclass with observed values. Print them; do not write a
pass/fail boolean without the numbers that support it.

## What to record

- messages published, consumed and distinct by ID;
- where duplicates were suppressed (broker or consumer);
- consumer count and the split;
- lag before, during and after draining, using the broker's own metric;
- unacked/pending messages and how they were reclaimed;
- retry attempts and dead-letter destination;
- order within the guaranteed unit;
- backpressure mechanism and the observed drop/delay/block;
- restart recovery in milliseconds, from the restart command to the first
  consume of a pre-restart message.

## Rules

- One broker and one volume per scenario; tear down in a `finally` block.
- Bind test ports to `127.0.0.1`. Do not expose a broker on all interfaces.
- Use exact image tags or digests. A moving `latest` makes the result
  irreproducible.
- Do not claim exactly-once unless you configured and proved it. At-least-once
  plus an idempotent consumer is a different guarantee.
- A graceful restart is not a crash test. Say which one you ran.
- A single-node broker does not prove clustering, failover or replication.

See `references/engineering/networking/messaging-brokers.md` for the semantics and
the lab's observed values.
