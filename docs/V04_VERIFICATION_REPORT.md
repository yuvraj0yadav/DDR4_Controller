# DDR4 V04 Verification and Synthesis Evidence

## 1. Regression evidence

The recorded run of `bash scripts/run_v04_regression.sh` completed with the final marker:

`ALL DDR4 V03, V04 AND PARAMETER VALIDATION REGRESSIONS PASSED`

The run included V03 regression, V04 timing-manager tests, refresh and bank-maintenance tests, controller and initialization integration tests, 16-bank full-top tests, reset-recovery tests, controller-to-PHY adapter tests, PHY subsystem integration and reset-recovery tests, and global-timing parameter validation.

The parameter-validation script exercised 44 cases: four TIMER_WIDTH boundary cases and four boundary values for each of ten timing parameters. The recorded result was 44 tests and zero failures.

The PHY adapter test reported 16 checks. The subsystem integration test checked command stability under backpressure, the five initialization commands, host ACT/READ generation, and 16-bank BG/BA/address mapping. The recovery test checked reset with a pending initialization command and successful restart.

These are RTL simulation and parameter-validation results. They do not establish JEDEC compliance, physical DDR4 operation or silicon correctness.

## 2. Generic synthesis evidence

The supplied Yosys log records Yosys 0.72+2, SystemVerilog 2017 parsing, hierarchy checking, flattening, `check`, `stat` and Verilog netlist export for `ddr4_multi_bank_controller_v04_full`. Its header reports build success with zero errors and zero warnings.

This run is generic synthesis of the controller full-top. It is not a technology-mapped result for a target process, and it does not represent synthesis of the complete PHY subsystem wrapper.

No area, frequency, power, setup/hold, routed timing or physical signoff claim is made in this report.

## 3. Reproduction

Run from the repository root:

```bash
bash scripts/run_v04_regression.sh
```

Preserve the complete console output and generated logs with the exact source revision used for any customer evaluation. Re-run the regression after any RTL, testbench, script or parameter change.
