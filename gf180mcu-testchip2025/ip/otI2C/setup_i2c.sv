`timescale 1ns / 1ps

module setup_i2c
  import i2c_reg_pkg::*;
(
  input  logic        clk_i,
  input  logic        rst_ni,
    
  output logic [6:0]  addr_o,
  output logic [31:0] wdata_o,
  output logic        wen_o,
	
  output logic        done
);

  // Timing, standard -> 100kHz
	localparam [31:0] TIMING0 = (32'd30 << 16) | 32'd30;   // thigh | tlow
	localparam [31:0] TIMING1 = (32'd8  << 16) | 32'd8;    // t_f   | t_r
	localparam [31:0] TIMING2 = (32'd20 << 16) | 32'd20;   // thd_sta | tsu_sta
	localparam [31:0] TIMING3 = (32'd15 << 16) | 32'd15;   // thd_dat | tsu_dat
	localparam [31:0] TIMING4 = (32'd20 << 16) | 32'd20;   // t_buf   | tsu_sto
	
  // Target address 0x50, mask 0x7F
  localparam [31:0] TGT_ID = {4'd0, 7'd0, 7'd0, 7'h7F, 7'h50};
  localparam [6:0] TARGET_ID = 7'h50;

  // FDATA Flags
  localparam [12:0] F_START = 13'h100;
  localparam [12:0] F_STOP  = 13'h200;
  localparam [12:0] F_READ  = 13'h400;

  // Step counter
  localparam [4:0] LAST_STEP = 5'd16; // 19

  logic [4:0] step_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni)
      step_q <= 5'd0;
    else if (step_q < LAST_STEP)
      step_q <= step_q + 5'd1;
  end

  assign done = (step_q == LAST_STEP);

  always_comb begin
    addr_o  = 7'h0;
    wdata_o = 32'h0;
    wen_o   = 1'b0;

    case (step_q)
    // Timings
      5'd0: begin
        addr_o = I2C_TIMING0_OFFSET; wdata_o = TIMING0; wen_o = 1'b1; 
      end
      5'd1: begin
        addr_o = I2C_TIMING1_OFFSET; wdata_o = TIMING1; wen_o = 1'b1; 
      end
      5'd2: begin
        addr_o = I2C_TIMING2_OFFSET; wdata_o = TIMING2; wen_o = 1'b1; 
      end
      5'd3: begin
        addr_o = I2C_TIMING3_OFFSET; wdata_o = TIMING3; wen_o = 1'b1; 
      end
      5'd4: begin
        addr_o = I2C_TIMING4_OFFSET; wdata_o = TIMING4; wen_o = 1'b1; 
      end

    // Target ID
      5'd5: begin
        addr_o = I2C_TARGET_ID_OFFSET; wdata_o = TGT_ID; wen_o = 1'b1; 
      end

    // FIFO Thresholds, diabled
      5'd6: begin
        addr_o = I2C_HOST_FIFO_CONFIG_OFFSET; wdata_o = 32'h0; wen_o = 1'b1; 
      end
      5'd7: begin
        addr_o = I2C_TARGET_FIFO_CONFIG_OFFSET; wdata_o = 32'h0; wen_o = 1'b1; 
      end

    // Timeout, diabled
      5'd8:  begin
        addr_o = I2C_TIMEOUT_CTRL_OFFSET; wdata_o = 32'h0; wen_o = 1'b1; 
      end
      5'd9:  begin
        addr_o = I2C_HOST_TIMEOUT_CTRL_OFFSET; wdata_o = 32'h0; wen_o = 1'b1; 
      end
      5'd10: begin
        addr_o = I2C_TARGET_TIMEOUT_CTRL_OFFSET; wdata_o = 32'h0; wen_o = 1'b1; 
      end
      5'd11: begin
        addr_o = I2C_HOST_NACK_HANDLER_TIMEOUT_OFFSET; wdata_o = 32'h0; wen_o = 1'b1; 
      end

    // FIFO Reset
      5'd12: begin
        addr_o = I2C_FIFO_CTRL_OFFSET; wdata_o = 32'h0000_000F; wen_o = 1'b1; 
      end
      5'd13: begin
        addr_o = I2C_CONTROLLER_EVENTS_OFFSET; wdata_o = 32'h0000_000F; wen_o = 1'b1; 
      end
      5'd14: begin
        addr_o = I2C_TARGET_EVENTS_OFFSET; wdata_o = 32'h0000_000F; wen_o = 1'b1; 
      end

      // Host, Target, Loopback
      5'd15: begin
        addr_o = I2C_CTRL_OFFSET; wdata_o = 32'h0000_0007; wen_o = 1'b1;
      end

      // 5'd16: begin
      //   addr_o = I2C_TXDATA_OFFSET; wdata_o = 32'h0000_00CA; wen_o = 1'b1; 
      // end


      //  master trans
      // 5'd16: begin  // WRITE: START + address + W
      //   addr_o  = I2C_FDATA_OFFSET;
      //   wdata_o = {19'd0, F_START | {5'd0, TARGET_ID, 1'b0}};
      //   wen_o   = 1'b1;
      //   $display("Writing to slave 0x%02h", TARGET_ID);
      // end

      // 5'd17: begin  // WRITE: data byte 0xCA + STOP
      //   addr_o  = I2C_FDATA_OFFSET;
      //   wdata_o = {19'd0, F_STOP | {5'd0, 8'h41}};
      //   wen_o   = 1'b1;
      // end
/*
      5'd18: begin  // READ: START + address + R
        addr_o  = I2C_FDATA_OFFSET;
        wdata_o = {19'd0, F_START | {5'd0, TARGET_ID, 1'b1}};
        wen_o   = 1'b1;
      end

      5'd19: begin  // READ: read 1 byte + STOP
        addr_o  = I2C_FDATA_OFFSET;
        wdata_o = {19'd0, F_STOP | F_READ | {5'd0, 8'd1}};
        wen_o   = 1'b1;
      end
*/
      default: begin
        wen_o = 1'b0; 
      end
    endcase
  end
endmodule