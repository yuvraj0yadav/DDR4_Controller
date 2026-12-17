# DDR4 V04 Prototype Limitations

This document defines the current engineering-evaluation boundary. Do not remove these limitations from external evaluation material unless the RTL and evidence have been updated and reviewed.

## 1. Not a complete DDR4 PHY

The project does not implement:

- DQ write-data serialization or read-data capture.
- DQS generation, capture or training.
- PHY calibration, leveling or training procedures.
- Electrical I/O, termination, impedance calibration or analog circuitry.
- Physical DDR4 command/address pin encoding.
- Board-level timing closure or silicon validation.

The `phy_cmd_*` ports carry an internal digital command representation for an external PHY.

## 2. Controller and protocol scope

- The adapter fixes rank to zero; multi-rank support is not implemented.
- The adapter's PRE command is single-bank only; all-bank PRE is not implemented through this mapping.
- Initialization covers MRS2, MRS3, MRS1, MRS0 and ZQCL only.
- MR4–MR6 are not initialized by this sequencer.
- Mode-register values and initialization delays are supplied by the integrator.
- Default timing and initialization parameters are examples, not a validated profile for a particular DRAM part.
- The host interface is a simplified request interface, not a complete AXI/NoC interface.
- The project does not provide a complete burst payload/data-return subsystem.

## 3. Compliance and validation

No JEDEC compliance claim is made. The RTL regression and generic Yosys synthesis are engineering evidence, not protocol certification, technology-specific PPA, physical design signoff, board validation or silicon validation.

Before deployment, select an exact DRAM component and topology; derive all timing and initialization settings from its datasheet; implement and verify the external PHY; validate command/address and data timing; and perform system-level hardware validation.

## 4. Appropriate evaluation description

Recommended description:

> Parameterized DDR4 digital command-controller subsystem prototype with multi-bank scheduling, configurable timing management, refresh and startup command sequencing, and a backpressure-capable internal command interface intended for integration with an external PHY.

Do not describe this release as a complete DDR4 controller/PHY, JEDEC-certified IP, production-ready IP, or silicon-proven design.
