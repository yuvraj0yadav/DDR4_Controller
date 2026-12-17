# DDR4 V04 Interface Specification

## 1. Top-level module

Module: `ddr4_v04_phy_subsystem`

Default parameters include `ROW_WIDTH=16`, `COL_WIDTH=10`, `BANK_COUNT=16`, `BANK_ADDR_WIDTH=4`, `TPOWERUP_CYCLES=10`, `TMOD_CYCLES=4`, `TZQINIT_CYCLES=20`, `TREFI_CYCLES=100` and `TRFC_CYCLES=20`.

The cycle-count defaults are prototype/simulation settings, not a validated DRAM timing profile.

## 2. Top-level ports

| Port | Direction | Width | Description |
|---|---|---:|---|
| `clk` | input | 1 | Clock |
| `rst_n` | input | 1 | Active-low reset |
| `init_start` | input | 1 | Initialization start request |
| `mr0_value`–`mr3_value` | input | 16 each | Mode-register values supplied by integrator |
| `req_valid` | input | 1 | Host request valid |
| `req_ready` | output | 1 | Host request acceptance |
| `req_write` | input | 1 | Select write versus read request |
| `req_bank` | input | `BANK_ADDR_WIDTH` | Flattened bank identifier |
| `req_row` | input | `ROW_WIDTH` | Row address |
| `req_column` | input | `COL_WIDTH` | Column address |
| `init_busy` | output | 1 | Initialization in progress |
| `init_done` | output | 1 | Initialization sequencer completed |
| `controller_busy` | output | 1 | Controller busy indication |
| `controller_error` | output | 1 | Controller error indication |
| `bank_open_status` | output | `BANK_COUNT` | Per-bank open-status vector |
| `refresh_busy` | output | 1 | Refresh operation busy |
| `refresh_due` | output | 1 | Refresh due indication |
| `phy_cmd_ready` | input | 1 | Downstream command consumer ready |
| `phy_cmd_valid` | output | 1 | Output command valid |
| `phy_cmd_opcode` | output | 4 | Internal PHY command opcode |
| `phy_cmd_rank` | output | 1 | Rank field; adapter currently drives zero |
| `phy_cmd_bg` | output | 2 | Bank-group field |
| `phy_cmd_ba` | output | 2 | Bank-address field |
| `phy_cmd_addr` | output | 17 | Row/column/address payload |
| `phy_cmd_mr_index` | output | 2 | Mode-register index |
| `phy_cmd_mr_value` | output | 16 | Mode-register value |
| `adapter_error` | output | 1 | Sticky unsupported-command indication |

## 3. Handshake rules

Host requests are accepted when `req_valid && req_ready` is true on a rising clock edge. The host must hold request fields stable until acceptance.

Downstream commands are accepted when `phy_cmd_valid && phy_cmd_ready` is true on a rising clock edge. The consumer must not assume a command was consumed merely because `phy_cmd_valid` is asserted.

The command stage has one entry. The consumer may deassert `phy_cmd_ready` to apply backpressure; the pending command and its payload are retained until accepted.

## 4. Internal opcode mapping

| Logical command | Internal opcode |
|---|---:|
| `DDR4_CMD_NOP` | `4'h0` |
| `DDR4_CMD_ACT` | `4'h1` |
| `DDR4_CMD_READ` | `4'h2` |
| `DDR4_CMD_WRITE` | `4'h3` |
| `DDR4_CMD_PRE` | `4'h4` |
| `DDR4_CMD_REF` | `4'h5` |
| `DDR4_CMD_MRS` | `4'h6` |
| `DDR4_CMD_ZQCL` | `4'h7` |
| Unsupported command | `4'hF` |

These values describe the project's internal digital interface only. An external PHY must translate them into the target device's physical DDR4 signaling.

## 5. Address and bank mapping

For the four-bit bank configuration, the adapter implements:

- `phy_cmd_bg = cmd_bank[3:2]`
- `phy_cmd_ba = cmd_bank[1:0]`

ACT places the row in the 17-bit address field, zero-extended. READ and WRITE place the column in that field, zero-extended. PRE uses an all-zero address field; A10 is therefore zero and the adapter's PRE mapping is single-bank only. MRS forwards the two-bit index and 16-bit value.

The adapter supports parameter widths from 1 to 17 for row and column and from 1 to 4 for bank address. The four-bit bank split is the intended 16-bank mapping; smaller bank widths are not a substitute for a fully specified DRAM organization.
