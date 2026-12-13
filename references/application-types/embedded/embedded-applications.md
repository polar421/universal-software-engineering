---
title: "Embedded applications: firmware structure, RTOS, power and updates"
topic: "application-types/embedded/embedded-applications"
scope: "How to structure embedded application firmware across bare metal and RTOS targets, with hardware abstraction, task design, watchdog, power, secure update and on-target verification"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.mcuboot.com/
  - https://docs.zephyrproject.org/latest/
  - https://www.freertos.org/Documentation/RTOS_book.html
  - https://csrc.nist.gov/pubs/sp/800/193/final
related:
  - references/platforms/embedded-cloud/embedded-and-cloud.md
  - references/languages/families/embedded-hardware.md
  - references/engineering/security/quality-security.md
  - references/engineering/debugging/advanced-debugging.md
---

# Embedded applications

An embedded application is software with a physical contract. It must boot on a
known board, talk to real peripherals, meet deadlines, survive power loss and be
updatable in the field. A host build and a successful flash prove that the
toolchain works; they do not prove that the watchdog, interrupt latency, power
state or update rollback is correct.

This page owns the application structure above the board support package. The
toolchain, linker script, cross-compiler and embedded Linux build mechanics are in
`references/platforms/embedded-cloud/embedded-and-cloud.md`; language-specific
firmware patterns are in `references/languages/families/embedded-hardware.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a bare-metal or RTOS firmware application.
- Deciding how to split board support, drivers, middleware and product logic.
- Adding a watchdog, low-power mode, persistent configuration or field update.
- Diagnosing resets, missed deadlines, stack overflow, flash wear or boot loops.
- Reviewing an OTA design for signature verification, rollback and power loss.
- Preparing host tests and hardware-in-the-loop tests for a device.

Read the platform page first for the cross toolchain and linker model. This page
starts after the board can boot and execute code.

## The model

An embedded product is a layered boot and runtime system:

```text
power-on
  |
  v
ROM / immutable boot ROM
  |
  v
bootloader (secure boot, image selection, rollback)
  |
  v
board support: clocks, pins, memory, devicetree / board files
  |
  v
drivers + HAL: UART, SPI, I2C, ADC, flash, radio, sensors
  |
  v
middleware: RTOS, filesystem, network stack, crypto, OTA client
  |
  v
application: tasks, state machines, control loops, UI/LEDs, telemetry
  |
  v
watchdog, power management, fault handling, logs
```

The bootloader is part of the product's security boundary. If an attacker can
replace the application image or force an old signed image, application-level
authentication does not help.

### Bare metal, RTOS or embedded Linux

| Property | Bare metal | RTOS | Embedded Linux |
| --- | --- | --- | --- |
| Scheduling | Superloop plus interrupts | Preemptive tasks with priorities | Processes and kernel scheduler |
| Isolation | None or MPU regions | Task memory usually shared; MPU optional | Processes with MMU |
| Determinism | Highest, if interrupts are controlled | Bounded with priority analysis | Soft real-time, kernel-dependent |
| Drivers | Application-owned | RTOS device model or vendor HAL | Kernel drivers and userspace |
| Update | Bootloader and image slots | Bootloader and image slots | A/B rootfs or package/image update |
| Best fit | Small control, tight cost | Motor control, radios, multi-task devices | Gateways, appliances, rich UI |

Use bare metal when the product is small, timing is simple and every byte
matters. Use an RTOS when independent activities have different periods,
priorities and blocking behaviour. Use embedded Linux when you need a filesystem,
network stack, multiple processes or a rich UI and can accept boot time and
power cost.

### Hardware abstraction boundary

The application must not call register addresses directly. Define a narrow
interface for each capability and implement it per board:

```text
app/
  control/        control loops, state machines, product rules
  services/       telemetry, settings, update client, diagnostics
  ports/          sensor.h, storage.h, radio.h, clock.h, watchdog.h
  platform/       board_a/ and board_b/ implementations of ports
  rtos/           task creation, queues, timers, critical sections
  boot/           startup, image metadata, rollback flags
tests/
  host/           control and protocol tests with fake ports
  hil/            target-board tests and fixture control
```

A port should express the product need, not the peripheral register:
`read_temperature_c()` and `storage_write_atomic()` are better than
`i2c_read(0x48, 0x00)`. The board implementation owns the bus, address, timing
and error translation.

For Zephyr, devicetree describes hardware and Kconfig selects drivers and
features; the application uses the device model instead of hard-coded pins.
That boundary makes a board change a configuration and driver task, not a
rewrite of the control logic.

### Tasks, priorities and queues

An RTOS application is a set of tasks with deadlines, not a set of threads that
happen to run. For each task, write down its period or trigger, worst-case
execution time, priority, stack budget and shared resources.

| Task type | Trigger | Priority rule | Must not |
| --- | --- | --- | --- |
| Safety/control | Periodic timer | Highest, bounded execution | Allocate, block on slow I/O, log synchronously |
| Sensor acquisition | Timer or interrupt | High, short | Parse or publish on the ISR |
| Protocol/radio | Queue or event | Medium | Hold a lock while waiting for the bus |
| UI/LED | Low-rate timer | Low | Starve control work |
| Maintenance | Idle or low priority | Lowest | Wear flash or block shutdown |

Interrupt handlers should capture a timestamp, move bytes or set an event, then
return. Defer parsing, logging and state transitions to a task. A long ISR
delays every task and can break the control loop.

### Watchdog and reset policy

A watchdog is a liveness contract. Feed it only after all critical tasks have
reported healthy progress, not from a timer interrupt that proves only the timer
works. Use a task-level checkpoint or a windowed watchdog that detects both a
hang and an incorrectly fast feed.

Record the reset cause before clearing it: power-on, watchdog, brown-out,
software reset, fault or update. A device that silently reboots every hour is
not healthy just because it reconnects.

### Power and persistence

Low-power design is a state machine:

```text
run -> idle -> light sleep -> deep sleep -> off
       |          |             |
       +----------+-------------+--> wake source: timer, GPIO, radio, fault
```

Before sleep, stop unused clocks and peripherals, flush durable state, arm the
wake source and confirm the watchdog policy. After wake, reinitialise clocks and
peripherals that lost state; do not assume the peripheral registers survived.

Persistent settings need wear-aware storage. Do not write a counter or timestamp
to the same flash page on every boot. Use append-only records, a ring with
wear levelling, or a small filesystem with power-loss recovery. Keep a schema
version and a factory-default path.

### Field update and rollback

A field update is a recoverable transaction:

```text
download -> verify signature and version -> write inactive slot
         -> verify written image -> mark bootable -> reboot
         -> boot new image -> self-test -> confirm
         -> on failure: bootloader selects previous slot
```

MCUboot provides a secure bootloader and image-slot infrastructure for
microcontrollers. NIST SP 800-193 describes the wider platform firmware
resilience goal: protect firmware from unauthorised change, detect change and
recover to a trusted state. The application must still define version policy,
anti-rollback, key rotation, update authorization and what happens when the
device loses power at every step.

Never overwrite the running image in place unless the platform guarantees atomic
recovery. Keep the previous known-good image until the new image has passed a
self-test and a health window.

## Working knowledge

### Minimal task and queue

The following FreeRTOS-style sketch is illustrative and was not executed. It
shows the boundary between an ISR and a worker task, not a complete product.

```c
#include "FreeRTOS.h"
#include "task.h"
#include "queue.h"

typedef struct {
    uint32_t timestamp_ms;
    int16_t  raw_value;
} sample_t;

static QueueHandle_t sample_queue;

static void sensor_task(void *arg)
{
    sample_t sample;
    for (;;) {
        if (xQueueReceive(sample_queue, &sample, portMAX_DELAY) == pdPASS) {
            process_sample(&sample);
        }
    }
}

void sensor_irq_handler(void)
{
    BaseType_t higher_priority_task_woken = pdFALSE;
    sample_t sample = {
        .timestamp_ms = platform_millis_from_isr(),
        .raw_value = read_sensor_fifo(),
    };
    xQueueSendFromISR(sample_queue, &sample, &higher_priority_task_woken);
    portYIELD_FROM_ISR(higher_priority_task_woken);
}

void app_start(void)
{
    sample_queue = xQueueCreate(16, sizeof(sample_t));
    configASSERT(sample_queue != NULL);
    xTaskCreate(sensor_task, "sensor", 512, NULL, 3, NULL);
}
```

The queue bounds memory and makes backpressure visible. If the producer
overwrites faster than the consumer, drop with a counted policy or block the
producer; do not grow an unbounded queue until RAM is exhausted.

### Atomic settings record

```c
typedef struct {
    uint32_t magic;
    uint16_t schema_version;
    uint16_t payload_len;
    uint32_t sequence;
    uint8_t  payload[64];
    uint32_t crc32;
} settings_record_t;
```

Write a new record to the next slot, flush, verify the CRC, then update the
active-slot pointer. On boot, scan for the highest valid sequence. A torn write
must leave the previous record intact. The exact flash erase granularity,
alignment and cache behaviour are board-specific; verify them on the target.

### OTA state machine

```text
IDLE -> CHECKING -> DOWNLOADING -> VERIFYING -> READY
  ^        |             |            |          |
  |        v             v            v          v
  +----- FAILED <---- RETRY <---- INVALID     REBOOT
                                             |
                                      SELF_TEST -> CONFIRMED
                                             |
                                             +-> ROLLBACK
```

Persist the state and the image slot before reboot. After reboot, the
bootloader must not mark the image confirmed until the application proves that
its peripherals, storage and network path work. A self-test that only checks the
firmware checksum proves nothing about the product.

### Logging and diagnostics

Use a ring buffer in RAM for high-rate diagnostics and a low-rate persistent log
for boot, reset, update and fault events. Add a build id, reset cause, image slot
and boot count to every crash record. Avoid synchronous UART logging in control
paths; it changes timing and can hide race conditions.

## Testing and debugging

Embedded testing has three layers:

| Layer | Runs on | What it can prove |
| --- | --- | --- |
| Host unit tests | Developer machine | Pure control logic, parsers, state machines with fake ports |
| Target integration tests | Board or hardware-in-the-loop fixture | Drivers, timing, flash, radio, power transitions |
| Fault injection | Board with a controllable supply/debug probe | Recovery from brown-out, watchdog, corrupt image and network loss |

At minimum, test:

- boot from erased flash, valid image, corrupt image and interrupted update;
- watchdog reset while each critical task is blocked;
- stack high-water marks for every task and the worst-case interrupt nesting;
- sensor/protocol framing at boundaries and with malformed input;
- power loss during settings write, log append and OTA slot write;
- clock, radio and peripheral reinitialisation after sleep;
- firmware rollback after a failed self-test;
- factory reset and key rotation.

Use SWD/JTAG, RTT or a UART for logs, and a logic analyser or oscilloscope for
timing claims. A debugger that halts the core hides race conditions; use
non-halting tracing or GPIO markers when timing matters.

## Security

- **Secure boot.** Verify the bootloader and application image with a key stored
  in immutable or hardware-protected storage. Do not let unsigned debug images
  boot on production devices.
- **Signed updates.** Verify the image signature before writing or selecting it.
  Bind the signature to the device family and version policy; check anti-rollback
  counters where the threat warrants it.
- **Key storage.** Prefer a hardware root of trust, secure element or protected
  key slot. A key compiled into firmware is recoverable from a dump.
- **Debug access.** Lock or authenticate JTAG/SWD on production units. A open
  debug port can read keys, bypass secure boot or reflash the device.
- **Memory safety.** On C/C++, bound every buffer, check lengths and avoid
  dynamic allocation after initialisation. On Rust, keep `unsafe` blocks small
  and justified. An MPU can contain a bug but is not a substitute for correct code.
- **Attack surface.** Disable unused radios, ports and services. Treat every
  network packet, file and expansion input as hostile. Validate lengths before
  allocation.
- **Supply chain.** Record firmware provenance, sign release artifacts and keep a
  software bill of materials. A secure boot chain with an unverified build is
  still a supply-chain risk.
- **Privacy.** Device identifiers, telemetry and logs can expose users. Define
  retention and redaction before shipping.

## Performance

Embedded performance is about worst-case bounds, not average throughput.

| Metric | How to establish it | Common mistake |
| --- | --- | --- |
| Interrupt latency | GPIO toggle + logic analyser | Trusting a datasheet number without the application |
| Task response time | Trace timestamps and queue delay | Measuring only execution time, not blocking |
| Stack high-water mark | Runtime paint pattern or RTOS API | Sizing from one happy-path run |
| Heap high-water mark | Instrumented allocator | Assuming fragmentation is stable forever |
| Flash/RAM usage | Map file and size report | Optimising the wrong object file |
| Power | Current profile at each sleep state | Averaging away wake spikes |
| Boot time | GPIO marker at first application instruction | Measuring only after the RTOS starts |

Keep control loops allocation-free and bounded. Move compression, hashing,
parsing and network work out of the highest-priority task. Use DMA where it
reduces CPU wake time, but account for cache coherency and buffer ownership.
Measure on the target with the production clock, power supply and radio
configuration.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Device boots then hard-faults | Missing `.data`/`.bss` init, wrong linker script, clock not ready | Check startup code, map file and reset cause |
| Random resets in the field | Watchdog, brown-out, stack overflow or EMI | Capture reset cause; measure supply and stack |
| Firmware works on the bench, fails after update | New image not self-tested; rollback not armed | Require a health window and automatic rollback |
| Settings reset after power loss | Torn write or erase-before-commit | Use double-buffered records and CRC |
| Flash wears out early | Logging or settings write on every boot | Wear levelling, append-only records, write budget |
| OTA bricks a small percentage | Power loss during in-place write | Write inactive slot, verify, atomic boot selection |
| Sensor data corrupt under load | ISR too long or shared buffer race | Short ISR, queue ownership, critical section |
| Battery life far below estimate | Peripheral left on, wake source too frequent | Measure sleep current; audit clocks and GPIO |
| Debug build works, release fails | Optimisation exposes UB or timing assumption | Build release with sanitizers where possible; test the artifact |

## Verification

This page is a design guide; no firmware was compiled or flashed. Verify a real
device with the production board, power supply and debug probe:

1. Record the reset cause and build id on every boot.
2. Force a watchdog reset in each critical task and confirm recovery.
3. Cut power during a settings write and during an OTA slot write; confirm the
   previous valid state returns.
4. Run a signed update, corrupt the signature, and confirm the bootloader rejects
   it without touching the running image.
5. Boot a new image that fails self-test and confirm automatic rollback.
6. Measure interrupt latency, task response, stack high-water marks and sleep
   current on the target.
7. Run host tests and hardware-in-the-loop tests from a clean checkout.

A successful flash and a serial "hello" are the beginning of verification, not
the end.

## Sources

- MCUboot documentation: <https://docs.mcuboot.com/>
- Zephyr Project documentation: <https://docs.zephyrproject.org/latest/>
- FreeRTOS documentation: <https://www.freertos.org/Documentation/RTOS_book.html>
- NIST SP 800-193, Platform Firmware Resiliency Guidelines:
  <https://csrc.nist.gov/pubs/sp/800/193/final>

## Related

- `references/platforms/embedded-cloud/embedded-and-cloud.md` for cross
  toolchains, linker scripts and embedded Linux builds.
- `references/languages/families/embedded-hardware.md` for C, C++, Rust,
  MicroPython and HDL workflows.
- `references/engineering/security/quality-security.md` for threat modelling and
  secure defaults.
- `references/engineering/debugging/advanced-debugging.md` for crash triage and
  evidence discipline.
