# DDR4 V04 Integration Guide

## 1. Purpose and integration boundary

The `ddr4_v04_phy_subsystem` module combines:

- Multi-bank command scheduling.
- Global timing management.
- Refresh management.
- Startup initialization sequencing.
- Controller-to-PHY command translation.
- A one-entry elastic command output stage.

The subsystem produces an internal digital command representation. It does not implement a physical DDR4 PHY.

The integrating system must provide an external PHY consumer that translates the internal command interface into the selected DRAM's physical command/address signaling and implements the required data and electrical interface.

Refer to `V04_ARCHITECTURE.md` and `V04_INTERFACE_SPEC.md` for the architecture and complete port definitions.

## 2. Integration architecture

The intended connection is:

```text
Host request source
       |
       v
ddr4_v04_phy_subsystem
       |
       | phy_cmd_valid / phy_cmd_ready
       v
External DDR4 PHY
       |
       v
DDR4 memory device
```

The external PHY is not included in this release.

## 3. Clock and reset

Connect `clk` to the clock domain used by the subsystem and its downstream command consumer.

The reset input `rst_n` is active-low. Apply reset according to the system reset strategy and ensure the downstream integration handles reset consistently.

Reset clears controller state, the pending PHY command stage and the adapter's sticky unsupported-command indication.

The subsystem includes reset-recovery verification for reset while an initialization command is pending. The integrating system must still verify reset behavior across the complete controller, PHY and memory system.

## 4. Initialization procedure

1. Apply reset and release `rst_n`.
2. Supply `mr0_value`, `mr1_value`, `mr2_value` and `mr3_value`.
3. Assert `init_start` to begin initialization.
4. Monitor `init_busy` and `init_done`.
5. Do not issue host requests until `init_done` is asserted.

The initialization sequencer emits these commands in order:

1. MRS2
2. MRS3
3. MRS1
4. MRS0
5. ZQCL

The sequencer advances commands through the command handshake. Initialization commands have priority over normal controller commands.

The sequence does not initialize MR4–MR6. Mode-register values and initialization delay parameters must be selected for the exact DRAM component, speed grade, topology, clock and operating mode.

The default initialization delays are prototype/simulation settings, not a validated DRAM initialization profile. Verify the required sequence and timing against the selected DRAM datasheet.

## 5. Host request interface

The host interface is a simplified command-level request interface, not a complete AXI4 or NoC interface.

For a request:

1. Present `req_valid`.
2. Drive `req_write`, `req_bank`, `req_row` and `req_column`.
3. Hold the request and its fields stable until a rising clock edge where `req_valid && req_ready` is true.
4. Treat that edge as the request acceptance event.

Requests are not accepted before initialization completes. Requests may also be blocked while refresh is busy or while the selected bank scheduler cannot accept another request.

The scheduler handles row hits, row conflicts and closed-bank requests through its command sequence. This interface does not provide a complete burst payload or read-data return path.

## 6. Refresh and maintenance behavior

The subsystem includes refresh management and bank-maintenance sequencing.

The refresh manager uses configured `TREFI_CYCLES` and `TRFC_CYCLES` values. These are cycle counts and must be derived from the selected DRAM requirements and controller clock.

During refresh activity, host request acceptance is blocked while `refresh_busy` is asserted. `refresh_due` is a refresh-status indication; it is not a host request acceptance signal.

The maintenance logic can precharge open banks as part of refresh preparation. The external PHY must execute the emitted commands correctly and satisfy the target device's timing requirements.

Do not assume the default refresh parameters are suitable for a real memory device.

## 7. PHY command interface

The downstream PHY consumer controls `phy_cmd_ready`.

A command is transferred only on a rising clock edge where:

`phy_cmd_valid && phy_cmd_ready`

When the consumer applies backpressure by deasserting `phy_cmd_ready`, the one-entry output stage retains the pending command and its associated payload.

The consumer must capture the opcode and all associated fields on the same accepted transfer. It must not treat an asserted `phy_cmd_valid` alone as proof of command acceptance.

The internal opcode values and address mapping are documented in `V04_INTERFACE_SPEC.md`. They are not physical DDR4 command/address pin encodings.

The adapter currently fixes rank to zero. Its PRE mapping supports single-bank precharge only; all-bank precharge is not implemented through this mapping.

## 8. External PHY responsibilities

The external PHY and surrounding memory subsystem must implement and validate, at minimum:

- Translation of internal opcodes into the target device's physical DDR4 command/address signaling.
- Correct physical command/address timing.
- DQ write-data serialization and read-data capture/return.
- DQS generation, capture and training.
- PHY calibration, leveling and training procedures.
- Electrical I/O, termination and impedance calibration.
- Board-level timing closure and system-level validation.

These functions are outside the scope of this prototype.

## 9. Parameter configuration

The subsystem exposes parameters for row, column and bank organization, initialization delays and refresh timing. The integrated controller also uses bank and global timing parameters.

Select parameter values using the exact DRAM datasheet, speed grade, operating mode, topology and controller clock. Check that configured widths and cycle counts are valid for the intended memory organization.

The four-bit bank configuration is the intended 16-bank mapping, with two bank-group bits and two bank-address bits. Smaller bank widths do not define a complete alternative DRAM organization.

Do not use the prototype defaults as production timing or initialization settings without independent validation.

## 10. Status and error signals

- `init_busy`: initialization in progress.
- `init_done`: initialization sequencer completed.
- `controller_busy`: controller busy indication.
- `controller_error`: controller error indication.
- `bank_open_status`: per-bank open-status vector.
- `refresh_busy`: refresh operation busy.
- `refresh_due`: refresh due indication.
- `adapter_error`: sticky unsupported-command indication, cleared by reset.

`controller_error` and `adapter_error` are separate signals. Integrators should monitor both and define an appropriate system-level error response.

Do not interpret `controller_busy` as a complete PHY or memory-system status indication.

## 11. Verification and evaluation evidence

The recorded V04 verification report documents:

- V03 and V04 regression completion.
- 44 parameter-validation cases with zero failures.
- Controller-to-PHY adapter checks.
- Initialization and host command generation checks.
- 16-bank BG/BA/address mapping checks.
- Command stability under downstream backpressure.
- Reset recovery with a pending initialization command.
- Generic Yosys synthesis of the controller full-top.

These results are RTL simulation, parameter-validation and generic synthesis evidence. They do not establish JEDEC compliance, physical DDR4 operation, technology-specific PPA, physical-design signoff or silicon correctness.

See `V04_VERIFICATION_REPORT.md` for the recorded evidence and reproduction command.

## 12. Prototype limitations and deployment requirements

This release is an engineering-evaluation prototype, not a complete DDR4 controller/PHY or production-ready memory subsystem.

Before hardware deployment:

1. Select the exact DRAM component and memory topology.
2. Derive and validate timing and initialization settings from the DRAM datasheet.
3. Implement the external PHY and complete data path.
4. Verify physical command/address and data timing.
5. Perform system-level hardware validation.

See `V04_LIMITATIONS.md` for the complete engineering-evaluation boundary.

Recommended evaluation description:

> Parameterized DDR4 digital command-controller subsystem prototype with multi-bank scheduling, configurable timing management, refresh and startup command sequencing, and a backpressure-capable internal command interface intended for integration with an external PHY.