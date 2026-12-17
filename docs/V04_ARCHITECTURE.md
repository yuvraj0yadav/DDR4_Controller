# DDR4 V04 Architecture

## 1. Design boundary

The integrated top is `ddr4_v04_phy_subsystem`. It combines the V04 full controller, command adapter and one-entry PHY command stage. The output is a digital command representation for an external PHY implementation.

```text
Host request
    |
    v
V04 full controller
  - bank scheduling
  - global timing management
  - refresh management
  - initialization sequencer
    |
    | logical DDR4 command + payload
    v
Controller-to-PHY adapter
  - logical command translation
  - bank-group / bank-address split
  - rank fixed to zero
    |
    v
One-entry elastic command stage
    |
    | internal PHY command interface
    v
External PHY consumer (not included)
```

## 2. Controller

`ddr4_multi_bank_controller_v04_full` is the controller integration boundary. It accepts host read/write requests and exposes a logical command stream with `cmd_valid`/`cmd_ready`. Its status includes initialization, busy/error, bank-open and refresh indications.

The full-top parameters include row/column/bank configuration; bank-group configuration; bank timing parameters; global timing parameters; refresh timing; and initialization delays. Parameter values are cycle counts. They must be selected for the actual target DRAM, clock and operating mode before hardware use.

## 3. Initialization

The initialization sequencer emits the following command order:

1. MRS2
2. MRS3
3. MRS1
4. MRS0
5. ZQCL

It inserts configured power-up, mode-register and ZQ initialization waits. A command advances only when `cmd_valid && cmd_ready` is true. The mode-register values are supplied by the integrator.

The RTL comments explicitly describe the default delays as simulation examples, not a device initialization profile. The sequence is not a complete target-specific DDR4 initialization specification.

## 4. Command adapter

`ddr4_controller_phy_adapter` translates the `ddr4_pkg::ddr4_cmd_t` logical command enum into a four-bit internal opcode and associated fields. The opcode values are internal interface definitions, not physical DDR4 command/address pin encodings.

The adapter maps the flattened bank field into BG and BA, fixes rank to zero, places row or column values into a 17-bit address field, and forwards MRS index/value fields. Unsupported logical commands map to `PHY_OP_INVALID`; `cmd_error` is sticky until reset and is set when an unsupported command is accepted.

## 5. Output staging and backpressure

`ddr4_phy_cmd_stage` is a one-entry elastic register. It asserts input-side `cmd_ready` when the stage is empty or the downstream consumer is ready. While a command is pending and downstream `phy_cmd_ready` is low, the registered command payload is retained.

The external consumer must observe `phy_cmd_valid` and accept a command on a clock edge where `phy_cmd_valid && phy_cmd_ready` is true.

## 6. Reset

The integrated blocks use active-low `rst_n`. Reset clears the pending command stage and the adapter's sticky error indication. The subsystem reset-recovery test exercises reset while an initialization command is pending, followed by a fresh initialization sequence.
