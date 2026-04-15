//
// I2C Top-Level Module 
//

`timescale 1ns / 1ps

module i2c #(
  parameter int unsigned InputDelayCycles = 0
) (
  input  logic        clk_i,
  input  logic        rst_ni,

  // ---- Simple register bus ----
  input  logic [6:0]  addr_i,
  input  logic [31:0] wdata_i,
  input  logic        wen_i,
  input  logic        ren_i,
  output logic [31:0] rdata_o,
  output logic        ready_o,

  // ---- I2C bus (active-low open-drain) ----
  input  logic        scl_i,
  output logic        scl_o,
  output logic        scl_en_o,
  input  logic        sda_i,
  output logic        sda_o,
  output logic        sda_en_o
);

  // ---- Internal wiring ----
  i2c_reg_pkg::i2c_reg2hw_t reg2hw;
  i2c_reg_pkg::i2c_hw2reg_t hw2reg;

  logic scl_int;
  logic sda_int;

  // Unused in standalone mode (no SRAM ECC/parity config needed)
  prim_ram_1p_pkg::ram_1p_cfg_t     ram_cfg;
  prim_ram_1p_pkg::ram_1p_cfg_rsp_t ram_cfg_rsp;
  assign ram_cfg = '0;

  // lsio_trigger is an OpenTitan debug/DMA trigger — unused standalone
  logic lsio_trigger;

  //=========================================================================
  // Register File
  //=========================================================================
  i2c_reg_top u_reg (
    .clk_i,
    .rst_ni,

    .addr_i,
    .wdata_i,
    .wen_i,
    .ren_i,
    .rdata_o,
    .ready_o,

    .reg2hw,
    .hw2reg
  );

  ///////////////
  // I2C Core
  //////////
  i2c_core #(
    .InputDelayCycles(InputDelayCycles)
  ) u_i2c_core (
    .clk_i,
    .rst_ni,
    .ram_cfg_i   (ram_cfg),
    .ram_cfg_rsp_o(ram_cfg_rsp),

    .reg2hw,
    .hw2reg,

    .scl_i,
    .scl_o       (scl_int),
    .sda_i,
    .sda_o       (sda_int),

    .lsio_trigger_o(lsio_trigger)
  );

  /////////////////////
  // Open-drain output
  //////////////////
  assign scl_o    = 1'b0;
  assign sda_o    = 1'b0;
  assign scl_en_o = ~scl_int;
  assign sda_en_o = ~sda_int;

  //////////////////////////////////////////////
  // Tie off unused signals to avoid warnings
  ////////////////////////////////////////////
  logic unused_signals;
  assign unused_signals = ^{ram_cfg_rsp, lsio_trigger};

endmodule