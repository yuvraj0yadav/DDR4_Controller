// ============================================================
// DDR4 Controller IP
// File: ddr4_pkg.sv
// Version: 0.1
// Description: Shared definitions for DDR4 controller RTL
// ============================================================

package ddr4_pkg;

    // --------------------------------------------------------
    // Default controller configuration
    // --------------------------------------------------------

    parameter integer DDR4_DATA_WIDTH       = 64;
    parameter integer DDR4_BYTE_LANES       = 8;
    parameter integer DDR4_BANK_ADDR_WIDTH  = 4;
    parameter integer DDR4_ROW_ADDR_WIDTH   = 16;
    parameter integer DDR4_COL_ADDR_WIDTH   = 10;
    parameter integer DDR4_BANK_GROUP_WIDTH = 2;

    // Initial prototype uses one outstanding scheduler request.
    parameter integer DDR4_MAX_OUTSTANDING  = 1;

    // --------------------------------------------------------
    // Logical DDR4 commands
    // These are internal controller commands, not physical
    // DDR4 command/address pin encodings.
    // --------------------------------------------------------

    typedef enum logic [3:0] {
        DDR4_CMD_NOP   = 4'h0,
        DDR4_CMD_ACT   = 4'h1,
        DDR4_CMD_READ  = 4'h2,
        DDR4_CMD_WRITE = 4'h3,
        DDR4_CMD_PRE   = 4'h4,
        DDR4_CMD_REF   = 4'h5,
        DDR4_CMD_MRS   = 4'h6,
        DDR4_CMD_ZQCL  = 4'h7,
        DDR4_CMD_INVALID = 4'hF
    } ddr4_cmd_t;

    // --------------------------------------------------------
    // Bank states
    // --------------------------------------------------------

    typedef enum logic [2:0] {
        DDR4_BANK_CLOSED      = 3'b000,
        DDR4_BANK_ACTIVATING  = 3'b001,
        DDR4_BANK_OPEN        = 3'b010,
        DDR4_BANK_PRECHARGING = 3'b011,
        DDR4_BANK_REFRESHING  = 3'b100
    } ddr4_bank_state_t;

    // --------------------------------------------------------
    // Scheduler states
    // --------------------------------------------------------

    typedef enum logic [3:0] {
        DDR4_SCHED_IDLE       = 4'b0000,
        DDR4_SCHED_ACTIVATE   = 4'b0001,
        DDR4_SCHED_WAIT_TRCD  = 4'b0010,
        DDR4_SCHED_COLUMN     = 4'b0011,
        DDR4_SCHED_WAIT_TRAS  = 4'b0100,
        DDR4_SCHED_PRECHARGE  = 4'b0101,
        DDR4_SCHED_WAIT_TRP   = 4'b0110,
        DDR4_SCHED_ERROR      = 4'b1111
    } ddr4_sched_state_t;

    // --------------------------------------------------------
    // AXI configuration
    // --------------------------------------------------------

    parameter integer DDR4_AXI_ADDR_WIDTH = 32;
    parameter integer DDR4_AXI_DATA_WIDTH = 64;
    parameter integer DDR4_AXI_ID_WIDTH   = 4;
    parameter integer DDR4_AXI_STRB_WIDTH =
                         DDR4_AXI_DATA_WIDTH / 8;

endpackage

