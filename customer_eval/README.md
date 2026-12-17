# DDR4 V04 Digital Controller Subsystem

## Customer Evaluation Package

### Product description

This package contains an engineering evaluation prototype of a
parameterized DDR4 digital command-controller subsystem with an
external PHY interface.

Top-level module:

    ddr4_v04_phy_subsystem

### Contents

- rtl/: Required synthesizable RTL source files.
- tb/: Integration and initialization-reset-recovery testbenches.
- scripts/: Standalone Icarus Verilog evaluation script.

### Requirements

- Icarus Verilog 13.0 or compatible SystemVerilog simulator.
- VVP runtime.

### Run evaluation

From this directory:

    ./scripts/run_customer_eval.sh

The script compiles and executes both included testbenches.

### Interface overview

The subsystem accepts host requests through req_valid/req_ready
and sends logical PHY commands through phy_cmd_valid/phy_cmd_ready.

The PHY command interface includes:

- Internal command opcode
- Rank
- Bank group and bank address
- Address
- Mode-register index and value

A command is transferred when phy_cmd_valid and phy_cmd_ready
are both asserted at the active clock edge.

### Important integration requirements

The opcode values are internal digital command representations.
They are not DDR4 physical command/address pin encodings.

An external PHY must translate these commands into the required
DDR4 physical signaling.

The subsystem does not implement the DQ/DQS data path, PHY
training, calibration, electrical I/O, or board-level timing closure.

The initialization mode-register values and timing parameters
must be configured for the selected DRAM device using its datasheet.

### Current evaluation coverage

The included testbenches cover:

- Initialization command sequence: MRS2, MRS3, MRS1, MRS0, ZQCL.
- Host ACT and READ operations.
- Host WRITE operation to an already-open row.
- WRITE command bank and address mapping.
- 16-bank bank-group/bank-address mapping.
- PHY backpressure and command stability.
- Reset recovery during initialization.
- Host interface reopening after reset recovery.

WRITE coverage verifies command generation and address mapping.
It does not verify DQ write-data transfer or physical DDR4 signaling.

### Evaluation status

Engineering prototype for technical evaluation.

This package does not claim JEDEC compliance, silicon validation,
foundry signoff, or complete DDR4 PHY functionality.
