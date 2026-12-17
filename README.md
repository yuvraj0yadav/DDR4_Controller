# DDR4 V04 Digital Command Controller Subsystem

**Status:** Engineering evaluation prototype
**Top-level integration module:** `ddr4_v04_phy_subsystem`

## Overview

This project implements a parameterized DDR4 digital command-controller prototype. It accepts a simplified host read/write request, schedules bank commands, enforces configured timing rules, manages refresh and initialization sequencing, and presents translated commands through a backpressure-capable digital interface intended for connection to an external PHY.

It is **not a complete DDR4 controller/PHY solution**. In particular, it does not implement the physical DQ/DQS data path, PHY training, calibration, electrical interface, or physical DDR4 command/address pin encoding.

## Main capabilities

- Multi-bank scheduling, with a 16-bank configuration in the V04 full-top integration.
- Configurable row, column, bank and timing parameters.
- Global timing checks including tRRD, tFAW, tRC, tRTP, tCCD, tWTR and tWR.
- Refresh management using configurable tREFI and tRFC cycle parameters.
- Startup sequence for MRS2, MRS3, MRS1, MRS0 and ZQCL.
- Logical-command-to-internal-PHY-command adaptation.
- One-entry elastic command stage with ready/valid backpressure.
- Separate controller and adapter error/status indications.

## Top-level interface

Instantiate `rtl/phy/ddr4_v04_phy_subsystem.sv`.

The host request interface consists of `req_valid`, `req_ready`, `req_write`, `req_bank`, `req_row` and `req_column`. Initialization is controlled by `init_start` and the four mode-register value inputs. The downstream command consumer uses `phy_cmd_valid` and `phy_cmd_ready`, with command fields on `phy_cmd_opcode`, `phy_cmd_rank`, `phy_cmd_bg`, `phy_cmd_ba`, `phy_cmd_addr`, `phy_cmd_mr_index` and `phy_cmd_mr_value`.

See [V04 interface specification](docs/V04_INTERFACE_SPEC.md) and [integration guide](docs/V04_INTEGRATION_GUIDE.md).

## Build and regression

From the repository root:

```bash
bash scripts/run_v04_regression.sh
```

The recorded regression run completed the V03/V04 suites, adapter and subsystem integration tests, reset-recovery tests, and 44 global-timing parameter validation cases with zero failures. Re-run the script on the exact release revision before distributing an evaluation package.

## Synthesis evidence

A Yosys 0.72+2 generic synthesis run was performed on `ddr4_multi_bank_controller_v04_full`, using SystemVerilog 2017, hierarchy checking, flattening, `check`, `stat`, and Verilog netlist export. The recorded log reports build success with zero errors and zero warnings.

This is generic synthesis evidence only. It is not technology-mapped PPA, static timing signoff, physical implementation, or silicon validation. The synthesis top was the controller full-top, not the complete controller-to-PHY subsystem wrapper.

## Evaluation status and limitations

This is an engineering evaluation prototype. It must not be represented as JEDEC-compliant, production-ready, silicon-proven, or as a complete DDR4 PHY. The current limitations are listed in [V04 limitations](docs/V04_LIMITATIONS.md).
