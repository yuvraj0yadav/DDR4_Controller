# HBM4 Controller Learning Project: Requirements Draft

**Status:** Draft 0.2
**Date:** 2026-12-15
**Starting point:** DDR4 controller V03 baseline and V04 extended prototype. The reported V03 regression (5 tests), V04 simulation regression, and 44 parameter-validation tests passed on 2026-12-15.

## 1. Goal

Develop a synthesizable, educational **HBM4 controller model** in stages, using the existing DDR4 RTL as a source of learning and verification patterns. The result is not described as production-ready HBM4 IP. Production use would require full conformance to the applicable JEDEC specification, a compatible HBM4 PHY and package, implementation constraints, and extensive verification.

## 2. Target and boundaries

- **Memory generation:** HBM4, JEDEC JESD270-4.
- **Initial RTL milestone:** a behavioral command and scheduling model, beginning with a deliberately limited channel scope. The exact channel and pseudo-channel interface widths must be checked against the licensed specification before they become RTL parameters.
- **Architecture direction:** keep the HBM4 work in separate files and a separate package. Do not rename DDR4 commands or silently change `rtl/ddr4_pkg.sv` to represent HBM.
- **Out of scope for the first milestone:** designing the analog/high-speed PHY, TSV stack, silicon interposer, package, or claiming JEDEC compliance.
- **Open decision:** whether the project will eventually model a complete stack, an HBM4 channel/subchannel subset, or a system-facing controller plus PHY interface. Decide before defining final ports.

## 3. Publicly confirmed orientation facts

These are orientation facts, not a complete implementation specification:

- HBM4 is standardized as **JESD270-4**.
- Public summaries of the standard describe a **2048-bit aggregate interface** and a maximum standard data rate of **8 Gb/s per pin**, corresponding to up to **2 TB/s per stack**.
- Product implementations may advertise rates beyond the standard's public headline rate; do not treat a vendor's product rate as a universal HBM4 requirement.

Before implementing protocol behavior, record the precise requirement, units, operating condition, and JESD270-4 section/table for every command, timing, initialization, refresh, and interface rule. Obtain the standard from JEDEC or an authorized source; public product pages and news summaries are not sufficient design references.

## 4. Requirements to refine from JESD270-4

The following are mandatory investigation areas. Values and detailed semantics remain **TBD pending specification review**.

1. **Topology and address mapping:** stack, channel, pseudo-channel, bank, row, column, burst, and supported density/configuration options.
2. **Host interface:** request protocol, address mapping, read/write data widths, byte enables, IDs, ordering, outstanding depth, and error reporting.
3. **Command model:** legal command set, command encodings at the controller/PHY boundary, command scheduling, and handshake behavior.
4. **Timing and scheduling:** per-bank, per-bank-group/channel, rank/stack, read/write turnaround, activation limits, precharge, refresh, and all other required timing constraints.
5. **Initialization and maintenance:** reset/power-up, mode/configuration programming, calibration/training ownership, refresh policy, and recovery/error handling.
6. **Data path and integrity:** burst behavior, masks, ECC/parity, write/read latency, data alignment, and PHY interface requirements.
7. **Physical integration boundary:** PHY interface (for example, whether a project-specific DFI-like boundary is appropriate), clocks/resets, training status, and implementation constraints.
8. **Verification:** reference model, directed tests, randomized traffic, assertions/formal properties, coverage goals, and regression automation.

## 5. Staged milestones

### M0 — Baseline and requirements (current)

- Preserve the passing DDR4 V03 baseline.
- Review the available project files and document which behaviors are prototype-only.
- Build a traceable HBM4 requirements table using JESD270-4.

**Exit:** every planned first-milestone feature has a specification reference and a test plan; unresolved choices are explicit.

### M1 — HBM4 types and interface contract

- Add an HBM4-specific package and documented configuration types.
- Define request, response, command, and data interfaces for the agreed limited scope.
- Specify reset, clocking assumptions, handshakes, ordering, and error behavior.

**Exit:** interface review complete; no DDR4-specific type is reused as if it were an HBM4 physical encoding.

### M2 — Single-channel behavioral scheduler

- Implement the first scoped channel/subchannel scheduler using specification-derived timing and state rules.
- Add refresh and required maintenance sequencing in the agreed scope.
- Track bank state and outstanding work explicitly.

**Exit:** directed tests cover required command transitions, timing boundaries, backpressure, and refresh for the scoped model.

### M3 — Data path and concurrency

- Add read/write data buffering, burst handling, ordering, and the chosen integrity features.
- Extend concurrency and arbitration only after the single-scope model is stable.

**Exit:** sustained and randomized traffic passes with no lost, duplicated, or misordered transactions within the declared ordering rules.

### M4 — Scale-out and verification closure

- Scale to the selected number of channels/pseudo-channels and add cross-channel resource rules where required.
- Add assertions/formal checks, coverage reporting, stress tests, and reproducible regressions.

**Exit:** documented coverage and verification results meet project-defined goals; limitations are listed.

### M5 — PHY integration and implementation study

- Select or integrate a compatible HBM4 PHY; define the controller/PHY contract and package assumptions.
- Add timing/implementation constraints and run synthesis and implementation checks with an appropriate tool flow.

**Exit:** integration assumptions, tool results, physical dependencies, and remaining risks are reviewed. RTL simulation alone does not satisfy this milestone.

## 6. DDR4 prototype gap summary

V03 is the established DDR4 prototype baseline. V04 is the extended prototype and adds global timing management, refresh management and integration, initialization sequencing, and reset-recovery behavior. The reported V03 regression (5 tests), V04 simulation regression, and 44 parameter-validation tests passed on 2026-12-15. These are simulation results and do not establish complete JEDEC DDR4 compliance, silicon validation, or hardware interoperability. The existing DDR4 architecture remains a learning reference, not an HBM4 starting implementation. HBM4 work must independently establish its topology, interfaces, command rules, timing, maintenance, data path, and verification requirements from JESD270-4 rather than copying DDR4 assumptions.

## 7. Initial traceability table

| ID | Requirement / decision | Status | Evidence needed |
|---|---|---|---|
| HBM4-001 | Target the HBM4 standard JESD270-4 | Set | Confirm the exact standard revision used |
| HBM4-002 | Keep HBM4 RTL/types separate from DDR4 RTL/types | Set | Source tree and package review |
| HBM4-003 | Declare an initial channel/subchannel scope and address map | Open | JESD270-4 organization and project decision |
| HBM4-004 | Define all modeled commands and legal transitions | Open | JESD270-4 command/state tables |
| HBM4-005 | Derive timing counters and constraints from the standard | Open | JESD270-4 timing tables and operating conditions |
| HBM4-006 | Define refresh, initialization, and maintenance behavior | Open | JESD270-4 procedures and timing tables |
| HBM4-007 | Define host, data, integrity, and ordering behavior | Open | System requirements and selected PHY boundary |
| HBM4-008 | Verify each requirement with tests/assertions | Open | Verification plan and coverage goals |

## 8. References

- JEDEC HBM4 standard announcement, **JESD270-4**: <https://www.jedec.org/news/pressreleases/jedec-and-industry-leaders-collaborate-release-jesd270-4-hbm4-standard>
- Micron HBM4 overview (public product-level interface and bandwidth context): <https://www.micron.com/products/memory/hbm/hbm4>
- Existing learning baseline: `rtl/ddr4_multi_bank_controller_v03.sv`, `rtl/ddr4_bank_scheduler.sv`, and `rtl/ddr4_pkg.sv`.
