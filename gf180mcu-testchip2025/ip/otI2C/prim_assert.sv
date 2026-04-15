// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Assertion macros — empty stub for FPGA synthesis / tapeout.
// All assertion macros have been removed from the RTL source files.
// This file is kept only as a header guard in case any tool resolves
// the filename.

`ifndef PRIM_ASSERT_SV
`define PRIM_ASSERT_SV

// Sparse FSM flop macro — this generates real logic and must be kept.
// (Not currently used in I2C RTL, but retained for completeness.)
`define PRIM_FLOP_SPARSE_FSM(__name, __d, __q, __type, __resval, __clk, __rst_n, __alert_trigger_sva_en) \
  always_ff @(posedge __clk or negedge __rst_n) begin \
    if (!__rst_n) begin                               \
      __q <= __resval;                                \
    end else begin                                    \
      __q <= __d;                                     \
    end                                               \
  end

`endif // PRIM_ASSERT_SV