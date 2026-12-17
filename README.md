# Asynchronous FIFO Design and Verification using SystemVerilog

A parameterized, dual-clock Asynchronous FIFO designed in SystemVerilog and verified using Verilator. The project demonstrates RTL design, Clock Domain Crossing (CDC), Gray-code pointer synchronization, assertion-based verification and self-checking testbench development.

## 1. Project Overview

An asynchronous FIFO allows data to be transferred safely between two independent clock domains.

Unlike a synchronous FIFO, the read and write operations are driven by separate clocks, which introduces clock-domain crossing challenges.

This project implements an 8-bit wide, 4-entry asynchronous FIFO using:

- Independent write and read clock domains.
- Binary and Gray-coded read/write pointers.
- Two-stage synchronizers for CDC.
- Full and empty detection logic.
- Asynchronous reset assertion with synchronous deassertion.
- Synchronous read operation with a read-valid indicator.

The design is parameterized and can be configured for different data widths and power-of-two FIFO depths.

## 2. Architecture

### Block Diagram

```text
                 ASYNCHRONOUS FIFO
        +----------------------------------+
        |                                  |
 wr_clk |   +--------------------------+   |
------->|   |       WRITE DOMAIN       |   |
        |   |                          |   |
 wr_en  |   |  Binary Write Pointer    |   |
 wr_data -->|  Gray Write Pointer      |   |
        |   |  FULL Detection          |   |
        |   +------------+-------------+   |
        |                |                 |
        |                v                 |
        |        +---------------+         |
        |        |   FIFO MEMORY |         |
        |        |   4 x 8 bits  |         |
        |        +---------------+         |
        |                |                 |
        |                v                 |
        |   +------------+-------------+   |
 rd_clk |   |       READ DOMAIN        |   |
------->|   |                          |   |
        |   |  Binary Read Pointer     |   |
 rd_en  |   |  Gray Read Pointer       |   |
------->|   |  EMPTY Detection         |   |
        |   +--------------------------+   |
        |                                  |
        +----------------------------------+

       Gray pointers cross clock domains
       through two-stage synchronizers.
```

### Pointer Architecture

The FIFO maintains separate binary and Gray-coded pointers.

For a FIFO with depth 4:

- Address width = 2 bits.
- Pointer width = 3 bits.
- The additional pointer bit tracks the wraparound phase.

Binary pointers are used for memory addressing and local pointer arithmetic.

Gray-coded pointers are used for clock-domain crossing.

Binary-to-Gray conversion:

\[
G = B \oplus (B >> 1)
\]

Only one bit changes between successive Gray-code values, reducing the risk of incoherent multi-bit pointer sampling across clock domains.

### Clock Domain Crossing

The read Gray pointer is synchronized into the write clock domain.

The write Gray pointer is synchronized into the read clock domain.

Each crossing uses a two-stage flip-flop synchronizer.

The `ASYNC_REG` attribute identifies synchronizer registers for supported implementation tools.

### Full and Empty Detection

**Empty condition:**

The next read Gray pointer equals the synchronized write Gray pointer.

**Full condition:**

The next write Gray pointer equals the synchronized read Gray pointer with its two most significant bits inverted.

This full-detection method is used for power-of-two FIFO depths.

## 3. Reset Architecture

The design uses asynchronous reset assertion and synchronous reset deassertion.

Separate reset synchronizers are implemented for the write and read clock domains.

This ensures that reset release occurs synchronously with the corresponding local clock.

## 4. RTL Features

| Feature | Implementation |
|---|---|
| Data width | 8 bits (parameterized) |
| FIFO depth | 4 entries (parameterized) |
| Write clock | Independent |
| Read clock | Independent |
| Pointer encoding | Binary and Gray |
| CDC synchronization | Two-stage synchronizers |
| Full detection | Gray-pointer comparison |
| Empty detection | Gray-pointer comparison |
| Read interface | Synchronous read with `rd_valid` |
| Reset | Asynchronous assertion, synchronous deassertion |

## 5. Verification Methodology

A self-checking SystemVerilog testbench was developed to verify FIFO functionality.

### Reference Model

A SystemVerilog queue acts as the reference FIFO model.

Every accepted write is inserted into the reference queue. Every accepted read is compared against the oldest expected entry.

This verifies FIFO ordering and data integrity.

### Directed Tests

The testbench covers:

1. FIFO filling and full detection.
2. Write attempts while FULL.
3. FIFO draining and empty detection.
4. Read attempts while EMPTY.
5. Pointer wraparound.

### Randomized Testing

Randomized read/write operations and data values are generated to exercise different FIFO occupancy levels and transaction sequences.

### Concurrent Testing

Independent read and write drivers operate using their respective clocks to exercise asynchronous FIFO operation.

### SystemVerilog Assertions

The assertion checker includes:

| Assertion | Purpose |
|---|---|
| Write pointer | Checks pointer advancement on accepted writes |
| Read pointer | Checks pointer advancement on accepted reads |
| Read valid | Checks read-valid timing |
| Write Gray pointer | Checks single-bit Gray transitions |
| Read Gray pointer | Checks single-bit Gray transitions |

The assertions are intended to detect pointer sequencing and Gray-code transition errors.

### Functional Coverage

A covergroup-based functional coverage model tracks:

- FULL and NOT FULL states.
- EMPTY and NOT EMPTY states.
- Write requests.
- Read requests.
- Cross coverage of FIFO status conditions.

## 6. Simulation Results

**Simulation environment:** Verilator 5.054

Final recorded simulation results:

| Metric | Result |
|---|---:|
| FIFO data width | 8 bits |
| FIFO depth | 4 |
| Accepted writes | 73 |
| Accepted reads | 73 |
| Blocked writes | 19 |
| Blocked reads | 27 |
| Remaining reference queue entries | 0 |
| Reported functional coverage | 95% |

The final simulation completed successfully.

The scoreboard reported no data mismatches, and all accepted transactions were drained from the reference queue.

The testbench also exercised write rejection while FULL and read rejection while EMPTY.

## 7. Project Structure

```text
async-fifo-systemverilog/
│
├── design.v
│
├── testbench.v
│
├── fifo_assertions.sv
│
├── README.md
│
└── waveform/
    └── dump.vcd
```

- `design.v` – Asynchronous FIFO RTL and reset synchronizers.
- `testbench.v` – Self-checking testbench, reference queue, directed and randomized tests, concurrent drivers and functional coverage.
- `fifo_assertions.sv` – SystemVerilog assertion checker.
- `waveform/dump.vcd` – Captured simulation waveform, if included.

## 8. Running the Simulation

The project uses Verilator for simulation.

Example compilation command:

```bash
verilator --binary --timing --assert --trace \
    --top-module async_fifo_tb \
    -Wall -Wno-fatal \
    --timescale 1ns/1ps \
    design.v fifo_assertions.sv testbench.v
```

Run the generated executable:

```bash
./obj_dir/Vasync_fifo_tb
```

The exact executable name may depend on the selected top module and simulator configuration.

## 9. Tools and Technologies

- SystemVerilog
- Verilator 5.054
- GTKWave (for VCD waveform inspection)
- Yosys (optional synthesis exploration)

## 10. Design Considerations and Limitations

- The FIFO implementation assumes a power-of-two depth.
- Gray-code synchronization reduces multi-bit CDC incoherency but does not eliminate metastability.
- Physical implementation requires appropriate CDC analysis and Gray-pointer bus skew/max-delay constraints.
- RTL simulation does not model analog metastability.
- The reported 95% functional coverage reflects the implemented covergroup model and is not proof of exhaustive verification.
- The project does not claim formal proof of FIFO correctness or physical CDC sign-off.

## 11. Learning Outcomes

This project demonstrates practical understanding of:

- Asynchronous FIFO architecture.
- Binary and Gray-code pointer design.
- Clock-domain crossing and metastability.
- Two-stage synchronizers.
- Full and empty generation.
- SystemVerilog assertions.
- Self-checking testbenches and scoreboards.
- Randomized and concurrent verification.
- Functional coverage and waveform debugging.

---

**Project:** Asynchronous FIFO Design and Verification  
**Language:** SystemVerilog  
**Simulation:** Verilator  
**Focus:** RTL Design, CDC and Functional Verification
