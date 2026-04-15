// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Single-Port SRAM Wrapper — Simplified for standalone I2C.
// Removed: mubi encoding, ECC, parity, input/output pipelines, RAM tiling.
// These features are all disabled (parameter = 0) in the I2C FIFO instantiation.

`include "prim_assert.sv"

module prim_ram_1p_adv import prim_ram_1p_pkg::*; #(
  parameter  int Depth                = 512,
  parameter  int InstDepth            = Depth,
  parameter  int Width                = 32,
  parameter  int DataBitsPerMask      = 1,
  parameter      MemInitFile          = "",

  // These are kept for port compatibility but MUST be 0 for this simplified version.
  parameter  bit EnableECC            = 0,
  parameter  bit EnableParity         = 0,
  parameter  bit EnableInputPipeline  = 0,
  parameter  bit EnableOutputPipeline = 0,
  parameter  bit HammingECC           = 0
) (
  input clk_i,
  input rst_ni,

  input                               req_i,
  input                               write_i,
  input        [(prim_util_pkg::vbits(Depth))-1:0]               addr_i,
  input        [Width-1:0]            wdata_i,
  input        [Width-1:0]            wmask_i,
  output logic [Width-1:0]            rdata_o,
  output logic                        rvalid_o,
  output logic [1:0]                  rerror_o,

  // Config — accepted but unused in simplified version
  input  ram_1p_cfg_t     [(1)-1:0] cfg_i,
  output ram_1p_cfg_rsp_t [(1)-1:0] cfg_rsp_o,

  output logic                             alert_o
);
  localparam int Aw                   = prim_util_pkg::vbits(Depth);
  localparam int NumRamInst           = 1;
  localparam int InstAw               = prim_util_pkg::vbits(InstDepth);
  // No ECC/parity/pipeline/tiling in simplified version
  // Direct passthrough to single prim_ram_1p instance

  logic [Width-1:0] rdata_sram;

  prim_ram_1p #(
    .MemInitFile     (MemInitFile),
    .Width           (Width),
    .Depth           (Depth),
    .DataBitsPerMask (DataBitsPerMask)
  ) u_mem (
    .clk_i,
    .rst_ni,
    .req_i,
    .write_i,
    .addr_i    (addr_i[InstAw-1:0]),
    .wdata_i,
    .wmask_i,
    .rdata_o   (rdata_sram),
    .cfg_i     (cfg_i[0]),
    .cfg_rsp_o (cfg_rsp_o[0])
  );

  // Read data available directly (no pipeline)
  assign rdata_o  = rdata_sram;

  // rvalid: one cycle after a read request
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      rvalid_o <= 1'b0;
    end else begin
      rvalid_o <= req_i & ~write_i;
    end
  end

  // No ECC/parity → no errors
  assign rerror_o = 2'b00;

  // No mubi integrity checks → no alert
  assign alert_o = 1'b0;

endmodule : prim_ram_1p_adv