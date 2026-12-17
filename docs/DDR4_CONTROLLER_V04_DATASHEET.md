# DDR4 Controller V04
## Engineering Evaluation IP Datasheet

**Product:** DDR4 Controller Command Scheduling and PHY Interface Subsystem
**Version:** V04
**Release:** v0.4.0-eval
**Product Status:** Engineering Evaluation Prototype

---

## 1. Product Overview

DDR4 Controller V04 is an engineering evaluation prototype implementing multi-bank command scheduling, global timing management, refresh management, initialization sequencing, and a logical PHY command interface.

It is designed as a foundation for further DDR4 controller IP development and integration with an external DDR4 PHY.

## 2. Key Features

- Multi-bank command scheduling
- Round-robin bank arbitration
- DDR4 global timing management
- Bank-group timing constraints
- Four-activate window (tFAW) enforcement
- Refresh interval and recovery management
- DDR4 initialization sequencing
- PHY command adapter
- One-entry elastic PHY command staging
- Parameter validation and recovery testing

## 3. Architecture

The subsystem consists of:

1. Multi-bank controller
2. Global timing manager
3. Refresh manager
4. Initialization sequencer
5. PHY command adapter
6. PHY command staging interface

## 4. Verification

The engineering evaluation package includes:

- V03 and V04 regression tests
- 44 Global Timing Manager (GTM) parameter validation tests
- Timing-boundary tests
- Refresh and recovery tests
- Customer evaluation testbenches
- Standalone evaluation scripts

## 5. Integration Requirements

An external DDR4 PHY is required.

The external integration must provide:

- Physical DDR4 command/address signaling
- DQ/DQS data transfer
- PHY training and calibration
- Electrical DDR4 I/O implementation
- Memory-device-specific configuration

## 6. Current Development Status

**Engineering Evaluation Prototype — V04**

This release is an engineering prototype and is not a complete production-ready DDR4 controller or PHY.

The following remain outside this release scope:

- Full AXI4 host interface
- Read/write data-path implementation
- Physical DDR4 PHY integration
- PHY training and calibration
- Silicon validation

## 7. Technical Limitations

The following limitations apply to this engineering evaluation release:

- Rank is fixed to zero; multi-rank support is not implemented.
- PRE command mapping supports single-bank precharge only.
- Initialization sequencing covers MRS2, MRS3, MRS1, MRS0 and ZQCL only.
- MR4–MR6 initialization is not implemented.
- Mode-register values and initialization delays must be supplied by the integrator.
- Default timing parameters are examples and are not validated for a specific DRAM component.
- The host interface is simplified and is not a complete AXI4 or NoC interface.
- Complete burst payload handling and read-data return are not implemented.
- No JEDEC compliance certification or silicon validation is claimed.
- The PHY command interface uses an internal digital command representation; physical DDR4 command/address encoding is the responsibility of the external PHY.

## 8. Evaluation Package

**GitHub Repository:**

https://github.com/yuvraj0yadav/DDR4_Controller

**Evaluation Release:** `v0.4.0-eval`

**Customer Evaluation ZIP:** `ddr4_v04_customer_eval_v0.2.zip`

## 9. Licensing and Business Enquiries

This engineering evaluation prototype is available for technical evaluation and potential semiconductor IP licensing discussions.

Further development, customization, and integration requirements can be discussed with prospective customers.

---

**Document Version:** 1.0
**Product Version:** V04
**Release Classification:** Engineering Evaluation
