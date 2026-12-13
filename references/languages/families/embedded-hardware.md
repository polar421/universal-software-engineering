---
title: "Embedded and hardware languages"
topic: "languages/families/embedded-hardware"
scope: "Bare-metal and RTOS C/C++/Rust, MicroPython and CircuitPython, Verilog/SystemVerilog and VHDL workflows"
status: researched
last_verified: 2026-12-05
confidence: medium
sources:
  - https://docs.rust-embedded.org/book/
  - https://interrupt.memfault.com/
  - https://docs.espressif.com/projects/esp-idf/en/latest/
  - https://verilator.org/guide/latest/
  - https://yosyshq.readthedocs.io/
  - https://ghdl.github.io/ghdl/
related:
  - references/platforms/embedded-cloud/embedded-and-cloud.md
  - references/languages/c/c.md
  - references/languages/rust/rust.md
  - references/engineering/debugging/debugging.md
---

# Embedded and hardware languages

Embedded work is defined by constraints the host cannot show you: a fixed memory
map, no operating system unless you bring one, interrupts that preempt at any
instruction, and hardware that misbehaves when accessed in the wrong order.
The language matters less than understanding the boot sequence, the linker
script and the memory-mapped interface.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The embedded model](#the-embedded-model)
- [Rust on bare metal](#rust-on-bare-metal)
- [C and C++ on bare metal](#c-and-c-on-bare-metal)
- [MicroPython and CircuitPython](#micropython-and-circuitpython)
- [Verilog and SystemVerilog](#verilog-and-systemverilog)
- [VHDL](#vhdl)
- [Generated HDL and eBPF](#generated-hdl-and-ebpf)
- [Toolchains, flashing and debugging](#toolchains-flashing-and-debugging)
- [Platform notes](#platform-notes)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting firmware for a Cortex-M, RISC-V, ESP32 or AVR target.
- Bringing up a board: clocks, linker script, startup code, first blink.
- Choosing between bare metal, an RTOS and embedded Linux.
- Writing or verifying synthesizable RTL and its testbench.
- Deciding whether MicroPython is sufficient or C/Rust is required.

For buildroot/Yocto, cross toolchains and embedded Linux userspace read
`references/platforms/embedded-cloud/embedded-and-cloud.md`. For C semantics and
undefined behaviour read `references/languages/c/c.md`.

## The embedded model

### Boot and memory

A microcontroller resets into a vector table. The first word is the initial
stack pointer; the second is the reset handler. Startup code copies initialised
data from flash to RAM, zeroes `.bss`, then calls `main`. On Cortex-M this is
usually provided by the vendor's startup file or by `cortex-m-rt`.

A linker script decides where sections live:

```ld
/* memory.x for cortex-m-rt */
MEMORY
{
  FLASH : ORIGIN = 0x08000000, LENGTH = 256K
  RAM   : ORIGIN = 0x20000000, LENGTH = 64K
}

_stack_start = ORIGIN(RAM) + LENGTH(RAM);
```

`cargo build` for a `no_std` target needs this file on the linker search path
(`-L .` via `.cargo/config.toml`). Getting the sizes wrong produces a binary
that links but faults on boot.

### Memory-mapped I/O and `volatile`

Peripherals are registers at fixed addresses. The compiler must not cache,
reorder or elide those accesses:

```c
#include <stdint.h>

#define GPIOA_BASE 0x40020000UL
#define GPIOA_MODER (*(volatile uint32_t *)(GPIOA_BASE + 0x00U))
#define GPIOA_ODR   (*(volatile uint32_t *)(GPIOA_BASE + 0x14U))

void led_on(void) {
    GPIOA_MODER |= (1U << 10);   /* PA5 as output */
    GPIOA_ODR   |= (1U << 5);
}
```

`volatile` guarantees the access happens, in order relative to other volatile
accesses. It does **not** make `x++` atomic, does not order non-volatile
accesses, and does not replace a memory barrier. Use atomics or a critical
section for shared state.

```c
static volatile uint32_t ticks;

void SysTick_Handler(void) {          /* single writer: the ISR */
    ticks++;
}

uint32_t uptime_ticks(void) {
    return ticks;                     /* 32-bit aligned read is atomic on Cortex-M */
}
```

### Interrupts and concurrency

An interrupt can fire between any two instructions. Rules that prevent most
firmware corruption:

- Keep ISRs short: set a flag or push to a lock-free queue; do work in the main
  loop.
- Share data with `volatile` only when access is naturally atomic; otherwise
  disable interrupts around the access (`critical_section` in Rust,
  `__disable_irq()`/`__enable_irq()` or a HAL lock in C).
- Never call blocking, allocating or non-reentrant functions from an ISR.
- Clear the peripheral interrupt flag before returning, or the ISR re-enters
  forever.
- Understand priority grouping and the fact that a higher-priority interrupt can
  preempt a lower one.

### Bare metal, RTOS or Linux

| Choice | Use when | Cost |
| --- | --- | --- |
| Bare metal superloop | One job, tight timing, tiny memory | Manual scheduling; fragile as features grow |
| RTOS (FreeRTOS, Zephyr, ThreadX) | Several tasks, priorities, queues | Stack sizing, priority inversion, larger footprint |
| Embedded Linux | Networking, filesystems, UI, many processes | Boot time, RAM, power, update complexity |

Choose the smallest model that meets the timing and feature requirements. An
RTOS on a 16 KB device is usually a mistake; a superloop for a networked device
with TLS is usually a bigger one.

## Rust on bare metal

Rust's ownership model helps at the register and task boundary, and the
ecosystem has a mature `no_std` stack.

```bash
rustup target add thumbv7em-none-eabihf
cargo install probe-rs-tools cargo-binutils
cargo new --bin firmware
cd firmware
```

```toml
# .cargo/config.toml
[build]
target = "thumbv7em-none-eabihf"

[target.thumbv7em-none-eabihf]
runner = "probe-rs run --chip nRF52840_xxAA"
rustflags = ["-C", "link-arg=-Tlink.x"]
```

```rust
#![no_std]
#![no_main]

use cortex_m_rt::entry;
use panic_halt as _;          // defines the panic handler

#[entry]
fn main() -> ! {
    loop {
        cortex_m::asm::wfi();  // sleep until an interrupt
    }
}
```

Key crates and what they do:

| Crate | Role |
| --- | --- |
| `cortex-m`, `cortex-m-rt` | Core peripherals, vector table, runtime entry |
| `embedded-hal` | Traits for GPIO, SPI, I2C, serial across HALs |
| `rtic` | Priority-based RTIC scheduler with compile-time resource claims |
| `embassy-executor`, `embassy-*` | Async executor and HALs for many MCUs |
| `defmt` + `probe-rs` | Deferred formatting over RTT; low-cost logging |
| `panic-probe` / `panic-halt` | Panic behaviour for development vs release |
| `esp-idf-hal`, `esp-idf-svc` | ESP32 with the ESP-IDF underneath (std) |

```rust
// embassy-stm32: async blink without an RTOS
#![no_std]
#![no_main]

use embassy_executor::Spawner;
use embassy_stm32::gpio::{Level, Output, Speed};
use embassy_time::{Duration, Timer};
use {defmt_rtt as _, panic_probe as _};

#[embassy_executor::main]
async fn main(_spawner: Spawner) {
    let p = embassy_stm32::init(Default::default());
    let mut led = Output::new(p.PA5, Level::High, Speed::Low);
    loop {
        led.toggle();
        Timer::after(Duration::from_millis(500)).await;
    }
}
```

Notes:

- `unsafe` is still required to access registers; HAL crates encapsulate it.
  Review every `unsafe` block as if it were C.
- `no_std` has no allocator by default. Use `alloc` with a global allocator, or
  prefer fixed buffers (`heapless`).
- Interrupt safety is enforced by ownership in RTIC/Embassy, but shared
  peripherals still need `Mutex<RefCell<...>>` or critical sections.
- Binary size: `cargo size --release`, `cargo bloat --release`. `panic = "abort"`,
  `opt-level = "s"`, LTO and `codegen-units = 1` are the usual levers.

## C and C++ on bare metal

The vendor SDK model is still dominant: CMSIS for ARM, HALs from ST, NXP, Nordic
or Espressif, and a vendor IDE or CMake project.

```bash
# ARM GNU toolchain (Debian/Ubuntu package names)
sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi \
                 libnewlib-arm-none-eabi gdb-multiarch

arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -mfpu=fpv4-sp-d16 \
  -mfloat-abi=hard -O2 -g3 -ffunction-sections -fdata-sections \
  -T linker.ld startup.c main.c -Wl,--gc-sections -o firmware.elf
arm-none-eabi-size firmware.elf
arm-none-eabi-objcopy -O binary firmware.elf firmware.bin
```

- `-ffunction-sections -fdata-sections` plus `--gc-sections` removes unused
  code, which matters on flash-constrained parts.
- `-specs=nano.specs` selects newlib-nano for smaller printf; `-u _printf_float`
  adds float support if needed.
- C++ on MCUs needs `-fno-exceptions -fno-rtti` for small binaries, or a
  carefully configured runtime. Static allocation is the norm; avoid `new` in
  the hot path.
- Use `static_assert`/`_Static_assert` for register layout and buffer sizes.
- Prefer vendor HALs for bring-up, then replace hot paths with direct register
  access only when measurements justify it.

## MicroPython and CircuitPython

Both bring Python to microcontrollers. CircuitPython is Adafruit's fork aimed
at education and quick prototyping; MicroPython is the upstream project with
broader board support and a network stack on some parts.

```bash
# MicroPython: flash the board's UF2/BIN, then use mpremote
pip install mpremote
mpremote connect /dev/ttyACM0 repl
mpremote cp main.py :
mpremote reset
```

```python
# main.py - runs at boot on MicroPython
from machine import Pin
from time import sleep

led = Pin(2, Pin.OUT)
while True:
    led.value(not led.value())
    sleep(0.5)
```

CircuitPython exposes a `CIRCUITPY` USB drive; `code.py` runs at boot and
libraries are copied into `lib/`.

Limits that decide whether Python is viable:

- **Timing.** GC pauses and interpreter overhead make microsecond-level timing
  unreliable. Use `machine.Timer`, PIO (RP2040) or drop to C for hard timing.
- **Memory.** A few hundred KB of RAM, fragmentation after long runs. Avoid
  large allocations in loops; preallocate buffers.
- **Power.** The interpreter keeps the CPU busier than a bare-metal loop;
  measure sleep current before shipping battery products.
- **Packaging.** Freeze modules into the firmware (`mpy-cross`, manifest) when
  startup time or RAM matters.
- **Recovery.** A bad `main.py` can make the board appear dead; know the
  bootloader entry (BOOTSEL, double-reset, esptool) before deploying.

Use MicroPython for prototypes, test rigs, education and low-rate control. Move
to C or Rust when timing, memory or power becomes a requirement.

## Verilog and SystemVerilog

HDLs describe hardware, not software. Statements execute concurrently; a
`for` loop is unrolled at elaboration, and an `always_ff` block models a
register.

```verilog
module blink #(parameter int DIV = 24_000_000) (
    input  logic clk,
    input  logic rst,
    output logic led
);
    logic [31:0] count;

    // Portable Verilog form; use always_ff in pure SystemVerilog.
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            count <= '0;
            led   <= 1'b0;
        end else if (count == DIV - 1) begin
            count <= '0;
            led   <= ~led;
        end else begin
            count <= count + 1'b1;
        end
    end
endmodule
```

Rules that prevent most RTL bugs:

- Use `always_ff` for sequential logic and `always_comb` for combinational
  logic (SystemVerilog). In Verilog-2001, use `always @(posedge clk)` and
  `always @*` with care.
- Nonblocking (`<=`) in sequential blocks, blocking (`=`) in combinational
  blocks. Mixing them creates simulation/synthesis mismatches.
- Every combinational block must assign every output on every path, or you
  infer a latch.
- One clock per always block. Multi-clock logic needs explicit synchronisers
  and CDC constraints.
- Reset strategy: synchronous vs asynchronous, and whether it is asserted per
  domain. Document it.
- `logic` is four-state; use `bit` only when X/Z cannot occur and you want
  two-state simulation.

Testbenches are not optional. A self-checking testbench with assertions catches
regressions that a waveform review misses:

```verilog
module tb_blink;
    logic clk = 0, rst = 1, led;
    blink #(.DIV(4)) dut (.clk(clk), .rst(rst), .led(led));

    always #5 clk = ~clk;

    initial begin
        repeat (2) @(posedge clk);
        rst = 0;
        repeat (20) @(posedge clk);
        if (led !== 1'b0) $fatal(1, "unexpected led state");
        $display("PASS");
        $finish;
    end
endmodule
```

```bash
# Simulation: Icarus Verilog or Verilator
iverilog -g2012 -o sim tb_blink.sv blink.sv && vvp sim

# Verilator lint and binary simulation
verilator --lint-only -Wall blink.sv
verilator --binary --timing --top-module tb_blink tb_blink.sv blink.sv && ./obj_dir/Vtb_blink

# Open-source FPGA flow (iCE40 example)
yosys -p "synth_ice40 -top blink -json blink.json" blink.sv
nextpnr-ice40 --hx1k --package tq144 --json blink.json --pcf pins.pcf --asc blink.asc
icepack blink.asc blink.bin
openFPGALoader -b ice40_generic blink.bin
```

Vendor flows (Quartus, Vivado, Diamond) are required for their devices and for
timing closure. The open flow is excellent for learning, CI linting and small
FPGAs, but it does not replace the vendor timing report for a production board.

## VHDL

VHDL is strongly typed and explicit; the same hardware rules apply, but the
syntax and type system differ.

```vhdl
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity blink is
    generic (DIV : positive := 24_000_000);
    port (
        clk : in  std_logic;
        rst : in  std_logic;
        led : out std_logic
    );
end entity blink;

architecture rtl of blink is
    signal count : unsigned(31 downto 0) := (others => '0');
    signal state : std_logic := '0';
begin
    process (clk, rst)
    begin
        if rst = '1' then
            count <= (others => '0');
            state <= '0';
        elsif rising_edge(clk) then
            if count = to_unsigned(DIV - 1, count'length) then
                count <= (others => '0');
                state <= not state;
            else
                count <= count + 1;
            end if;
        end if;
    end process;

    led <= state;
end architecture rtl;
```

```bash
# GHDL: analyse, elaborate, run
ghdl -a --std=08 blink.vhd tb_blink.vhd
ghdl -e --std=08 tb_blink
ghdl -r --std=08 tb_blink --stop-time=10us --assert-level=error
```

- Use `numeric_std` (not the deprecated `std_logic_arith`), and convert
  explicitly. VHDL does not silently resize.
- `std_logic` is resolved and four-state; `std_ulogic` is unresolved and
  preferred for ports unless multiple drivers are intended.
- Processes are concurrent; signals update at the end of a delta cycle, which
  is why `:=` and `<=` behave differently.
- Testbenches use `assert`/`report` and often a `stop`/`finish` procedure.
  Self-checking benches are the only ones worth keeping in CI.

## Generated HDL and eBPF

Hand-written Verilog/VHDL is not the only way to describe hardware. High-level
HDL generators embed hardware construction in a software language, and eBPF
embeds a verified program in the Linux kernel. Both trade direct control for
abstraction and require understanding the generated artefact.

### Chisel

Chisel is a Scala library for constructing hardware. It generates FIRRTL, which
is lowered to Verilog/SystemVerilog by `firtool`. It is strong for parameterised,
composable designs and is used in RISC-V projects.

```scala
class Counter(width: Int) extends Module {
  val io = IO(new Bundle {
    val tick = Input(Bool())
    val count = Output(UInt(width.W))
  })
  val reg = RegInit(0.U(width.W))
  when(io.tick) { reg := reg + 1.U }
  io.count := reg
}
```

Build with an sbt/Mill project and inspect the generated Verilog before
synthesis. Test with ChiselTest/`chiseltest` or cocotb against the generated
RTL. Do not debug only at the Scala level; timing, reset and synthesis belong to
the RTL.

### Bluespec and SpinalHDL

- **Bluespec SystemVerilog** is rule-based: guarded rules fire atomically, and
the compiler schedules them. It is used in high-assurance hardware and has a
  commercial toolchain; Bluespec Inc. and open-source `bsc` variants exist.
- **SpinalHDL** is a Scala-based HDL generator with strong typing and a
  elaborated netlist. It generates VHDL/Verilog/SystemVerilog and integrates
  with simulators through generated code.

Both raise the abstraction level and both make the generated RTL the thing you
must verify. Keep the generator version pinned; a compiler upgrade can change
the netlist.

### Amaranth

Amaranth is a Python HDL that elaborates to Verilog and simulates in Python. It
is approachable for small FPGA designs and testbenches, but it is a generator,
not a replacement for timing analysis and vendor constraints.

```python
from amaranth import *

class Blinker(Elaboratable):
    def __init__(self, width=24):
        self.width = width
        self.led = Signal()

    def elaborate(self, platform):
        m = Module()
        counter = Signal(self.width)
        m.d.sync += counter.eq(counter + 1)
        m.d.comb += self.led.eq(counter[-1])
        return m
```

Use `python -m amaranth` tooling to elaborate and `yosys`/nextpnr for the FPGA
flow. Verify with a testbench and on hardware; simulation alone does not prove
timing closure.

### eBPF

eBPF programs are written in restricted C, compiled by Clang to BPF bytecode,
verified by the kernel and attached to hooks. They are used for tracing,
networking, security and scheduling.

```c
#include <linux/bpf.h>
#include <bpf/bpf_helpers.h>

SEC("tracepoint/syscalls/sys_enter_execve")
int on_exec(void* ctx) {
    bpf_printk("execve");
    return 0;
}

char LICENSE[] SEC("license") = "GPL";
```

Build with `clang -target bpf -O2 -g -c prog.bpf.c`, inspect with `llvm-objdump`,
load with `bpftool`/libbpf. CO-RE and BTF make programs portable across kernel
layouts but do not guarantee hook availability. The verifier rejects unsafe
pointer arithmetic and unproven bounds; test on the target kernel and keep a
rollback path.

## Toolchains, flashing and debugging

| Tool | Purpose | Example |
| --- | --- | --- |
| `probe-rs` | Flash and debug Rust/Cortex-M with RTT | `probe-rs run --chip nRF52840_xxAA` |
| OpenOCD | Generic JTAG/SWD server | `openocd -f board/st_nucleo_f4.cfg` |
| `gdb-multiarch` | Debug an ELF via OpenOCD | `target extended-remote :3333` |
| `esptool.py` | Flash ESP32/ESP8266 | `esptool.py --chip esp32 write_flash 0x0 boot.bin` |
| `avrdude` | Flash AVR | `avrdude -c usbasp -p m328p -U flash:w:main.hex` |
| `dfu-util` | DFU bootloader devices | `dfu-util -D firmware.dfu` |
| `mpremote` | MicroPython file transfer and REPL | `mpremote cp main.py :` |
| Saleae/DSLogic + sigrok | Logic analysis | `sigrok-cli --driver fx2lafw --config samplerate=1m` |
| Oscilloscope | Analog integrity, power rails | Probe reset, clock, power |

Debugging firmware without a debugger is guesswork. A $20 SWD probe plus
`probe-rs` or OpenOCD gives breakpoints, register inspection and RTT logging.
`defmt`/RTT is far cheaper than UART printf and does not block the target.

## Platform notes

### Linux hosts

- udev rules are required for non-root access to most probes
  (`/etc/udev/rules.d/99-probe.rules`, then reload and replug). Install the
  vendor's rules or the `probe-rs`/OpenOCD package's rules.
- WSL does not pass USB devices through by default. `usbipd-win` can attach a
  probe to WSL2, but flashing from a native Windows tool is usually simpler.
- Serial consoles: `picocom -b 115200 /dev/ttyUSB0` or `tio`. Add the user to
  the `uucp`/`dialout` group.

### Windows hosts

- Vendor IDE installers often bundle the toolchain and drivers; the same
  `arm-none-eabi` toolchain is available standalone.
- WinUSB/libusb drivers may be needed for OpenOCD; Zadig can replace a driver,
  which then breaks vendor tools. Prefer the vendor driver when both are needed.
- Paths with spaces and non-ASCII characters break some Makefile-based SDKs.
  Build from a short ASCII path.

### macOS hosts

Homebrew provides `arm-none-eabi-gcc`, `open-ocd`, `probe-rs` and `iverilog`.
Apple Silicon needs native or Rosetta toolchains; check the binary architecture
with `file`.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | `arm-none-eabi-gcc`, `riscv64-unknown-elf`, OpenOCD, Yosys/Verilator; udev rules for probes. |
| Windows | Vendor IDEs and toolchains; WSL2 or MSYS2 for GNU tools; COM port drivers. |
| Cross-compilation | Cross-compilation is the norm: target triple, sysroot, linker script, startup code. |
| Packaging | Firmware images (hex/bin/UF2), secure boot, signed updates, versioned release artifacts. |
| Security | Memory safety, stack canaries/MPU, secure boot, debug-port lockdown, signed firmware. |
| Debugging | GDB via OpenOCD/J-Link, logic analyser, oscilloscope, `printf` over SWO/RTT. |

## Failure modes

| Symptom | Cause | Diagnosis | Fix |
| --- | --- | --- | --- |
| Board does nothing after flash | Wrong linker script, clock or vector table | Attach debugger; read PC and fault registers | Fix memory map/startup; verify with a minimal blink |
| Hard fault immediately | Stack overflow or unaligned access | Read CFSR/HFSR; check stack usage | Increase stack; fix alignment; enable FPU correctly |
| ISR fires continuously | Flag not cleared | Toggle a pin; inspect the peripheral status register | Clear the correct flag before return |
| Works at -O0, fails at -O2 | Missing `volatile` or data race | Compare disassembly; add barriers | Mark MMIO volatile; use atomics |
| Random corruption | ISR/main shared data without protection | Stress test; inspect critical sections | Critical section or lock-free queue |
| Binary too large | Debug info, unused code, float printf | `arm-none-eabi-size`, `cargo bloat` | `--gc-sections`, LTO, nano specs, remove printf |
| RTL simulates but hardware fails | Latch inference, CDC, timing | Lint, synthesis warnings, timing report | Fix combinational paths; add synchronisers; constrain clocks |
| FPGA works cold, fails warm | Timing margin or power integrity | Vendor timing analysis; scope rails | Close timing; decouple; reduce clock |
| MicroPython board unresponsive | Bad `main.py` or power issue | Bootloader entry; erase flash | Reflash; keep a recovery procedure |
| Flash succeeds but app not started | Bootloader offset or partition table | Read the map file; check the reset vector | Correct the offset/partition |

## Verification

Firmware verification has three layers, and a build only covers the first:

```bash
# 1. Host-side: compile for the target and inspect the image
cargo build --release
cargo size --release
arm-none-eabi-size -A firmware.elf

# 2. Target-side: flash and observe
probe-rs run --chip nRF52840_xxAA target/thumbv7em-none-eabihf/release/firmware

# 3. Hardware-in-the-loop: automated stimulus and measurement
pytest -q tests/hil --port /dev/ttyACM0    # board farm or bench rig
```

For RTL, simulation plus lint is the baseline; timing closure and on-hardware
tests are required before production:

```bash
verilator --lint-only -Wall top.sv
iverilog -g2012 -o sim tb_top.sv top.sv && vvp sim
ghdl -a --std=08 top.vhd tb_top.vhd && ghdl -e --std=08 tb_top && ghdl -r --std=08 tb_top
```

State what was verified where: host build, simulator, evaluation board, or
production hardware. They are not interchangeable.

## Sources

- Rust Embedded Book and the `embedded-hal` documentation.
- Memfault's Interrupt blog for firmware debugging practice.
- ESP-IDF documentation for ESP32 toolchains and Rust bindings.
- Verilator, Icarus Verilog, Yosys and GHDL documentation.
- Vendor reference manuals for register maps and timing (the authority for a
  specific part).

## Related

- `references/platforms/embedded-cloud/embedded-and-cloud.md` — embedded Linux, Yocto,
  cross toolchains and deployment.
- `references/languages/c/c.md` — undefined behaviour and the C memory model.
- `references/languages/rust/rust.md` — ownership, `no_std` and FFI.
- `references/engineering/debugging/debugging.md` — debuggers, traces and fault analysis.
