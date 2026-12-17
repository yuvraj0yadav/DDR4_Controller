# DDR4 V04 Integration Guide

## 1. Integration model

Instantiate `ddr4_v04_phy_subsystem` and connect:

1. A host request source to `req_*`.
2. Initialization configuration to `init_start` and `mr0_value` through `mr3_value`.
3. A downstream PHY command consumer to `phy_cmd_*`.

The downstream consumer is external to this RTL project. It must implement the actual DDR4 PHY behavior and physical interface.

## 2. Clock and reset

Provide the clock expected by the controller and assert/deassert active-low `rst_n` according to the surrounding system's reset strategy. Reset clears controller state, the pending command stage and the adapter sticky error indication.

## 3. Initialization

Supply mode-register values appropriate to the exact DRAM component, speed grade, topology and operating mode. Start initialization using `init_start`. Wait for `init_done` before issuing host traffic. The sequencer sends MRS2, MRS3, MRS1, MRS0 and ZQCL, with delays controlled by its parameters.

Do not use the default delay values as a real device initialization profile. Validate the required sequence and timing against the selected DRAM datasheet and system clock.

## 4. Host request handshake

Present `req_valid` and the request fields. Hold them stable until a rising edge where `req_valid && req_ready` is true. The request interface is a simplified command-level interface; it is not an AXI or full burst/data interface.

## 5. PHY command handshake

The downstream PHY consumer controls `phy_cmd_ready`. A command transfers on a rising edge where `phy_cmd_valid && phy_cmd_ready` is true. If the consumer applies backpressure, the one-entry stage retains the pending command. The consumer must capture all associated command fields on the same accepted transfer.

## 6. Required external PHY responsibilities

An integrating PHY must, at minimum, define and implement the translation from this internal command representation to the selected DDR4 device's physical command/address signaling. A complete memory subsystem also needs the appropriate write-data path, read-data capture/return path, DQ/DQS timing, calibration/training, electrical I/O and board-level timing closure.

Those functions are not supplied by this prototype.
