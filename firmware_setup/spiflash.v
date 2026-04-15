         /////////////////////////////////////////////////////////////////////
        //   //   //   //   //                       //   //   //   //
       //   //   //   //   //  ORIGINAL SPI FLASH   //   //   //   //
      //   //   //   //   //                       //   //   //   //
///////////////////////////////////////////////////////////////////

module spiflash #(
	parameter FILENAME = "firmware.hex"
)(
	input csb,
	input clk,
	inout io0, // MOSI
	inout io1, // MISO
	inout io2,
	inout io3
);
	localparam verbose = 0;
	localparam integer latency = 8;
	
	reg [7:0] buffer;
	reg [3:0] reset_count = 0;
	reg [3:0] reset_monitor = 0;
	integer bitcount = 0;
	integer bytecount = 0;
	integer dummycount = 0;

	reg [7:0] spi_cmd;
	reg [7:0] xip_cmd = 0;
	reg [23:0] spi_addr;

	reg [7:0] spi_in;
	reg [7:0] spi_out;
	reg spi_io_vld;

	// reg powered_up = 0;
	reg powered_up = 1;		// VexRISC core does not properly reset the SPI flash

	localparam [3:0] mode_spi         = 1;
	localparam [3:0] mode_dspi_rd     = 2;
	localparam [3:0] mode_dspi_wr     = 3;
	localparam [3:0] mode_qspi_rd     = 4;
	localparam [3:0] mode_qspi_wr     = 5;
	localparam [3:0] mode_qspi_ddr_rd = 6;
	localparam [3:0] mode_qspi_ddr_wr = 7;

	reg [3:0] mode = 0;
	reg [3:0] next_mode = 0;

	reg io0_oe = 0;
	reg io1_oe = 0;
	reg io2_oe = 0;
	reg io3_oe = 0;

	reg io0_dout = 0;
	reg io1_dout = 0;
	reg io2_dout = 0;
	reg io3_dout = 0;

	assign #1 io0 = io0_oe ? io0_dout : 1'bz;
	assign #1 io1 = io1_oe ? io1_dout : 1'bz;
	assign #1 io2 = io2_oe ? io2_dout : 1'bz;
	assign #1 io3 = io3_oe ? io3_dout : 1'bz;

	wire io0_delayed;
	wire io1_delayed;
	wire io2_delayed;
	wire io3_delayed;

	assign #1 io0_delayed = io0;
	assign #1 io1_delayed = io1;
	assign #1 io2_delayed = io2;
	assign #1 io3_delayed = io3;

	// 16 MB (128Mb) Flash
	reg [7:0] memory [0:16*1024*1024-1];

	initial begin
		$display("Memory 5 bytes = 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x",
			memory[1048576], memory[1048577], memory[1048578],
			memory[1048579], memory[1048580]);
		$display("Reading %s",  FILENAME);
		$readmemh(FILENAME, memory);
		$display("%s loaded into memory", FILENAME);
		$display("Memory 5 bytes = 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x",
			memory[1048576], memory[1048577], memory[1048578],
			memory[1048579], memory[1048580]);
	end

	task spi_action;
		begin
			spi_in = buffer;

			if (bytecount == 1) begin
				spi_cmd = buffer;

				if (spi_cmd == 8'h ab)
					powered_up = 1;

				if (spi_cmd == 8'h b9)
					powered_up = 0;

				if (spi_cmd == 8'h ff)
					xip_cmd = 0;
			end

			if (powered_up && spi_cmd == 'h 03) begin
				if (bytecount == 2)
					spi_addr[23:16] = buffer;

				if (bytecount == 3)
					spi_addr[15:8] = buffer;

				if (bytecount == 4)
					spi_addr[7:0] = buffer;

				if (bytecount >= 4) begin
					buffer = memory[spi_addr];
					spi_addr = spi_addr + 1;
				end
			end

			if (powered_up && spi_cmd == 'h bb) begin
				if (bytecount == 1)
					mode = mode_dspi_rd;

				if (bytecount == 2)
					spi_addr[23:16] = buffer;

				if (bytecount == 3)
					spi_addr[15:8] = buffer;

				if (bytecount == 4)
					spi_addr[7:0] = buffer;

				if (bytecount == 5) begin
					xip_cmd = (buffer == 8'h a5) ? spi_cmd : 8'h 00;
					mode = mode_dspi_wr;
					dummycount = latency;
				end

				if (bytecount >= 5) begin
					buffer = memory[spi_addr];
					spi_addr = spi_addr + 1;
				end
			end

			if (powered_up && spi_cmd == 'h eb) begin
				if (bytecount == 1)
					mode = mode_qspi_rd;

				if (bytecount == 2)
					spi_addr[23:16] = buffer;

				if (bytecount == 3)
					spi_addr[15:8] = buffer;

				if (bytecount == 4)
					spi_addr[7:0] = buffer;

				if (bytecount == 5) begin
					xip_cmd = (buffer == 8'h a5) ? spi_cmd : 8'h 00;
					mode = mode_qspi_wr;
					dummycount = latency;
				end

				if (bytecount >= 5) begin
					buffer = memory[spi_addr];
					spi_addr = spi_addr + 1;
				end
			end

			if (powered_up && spi_cmd == 'h ed) begin
				if (bytecount == 1)
					next_mode = mode_qspi_ddr_rd;

				if (bytecount == 2)
					spi_addr[23:16] = buffer;

				if (bytecount == 3)
					spi_addr[15:8] = buffer;

				if (bytecount == 4)
					spi_addr[7:0] = buffer;

				if (bytecount == 5) begin
					xip_cmd = (buffer == 8'h a5) ? spi_cmd : 8'h 00;
					mode = mode_qspi_ddr_wr;
					dummycount = latency;
				end

				if (bytecount >= 5) begin
					buffer = memory[spi_addr];
					spi_addr = spi_addr + 1;
				end
			end

			spi_out = buffer;
			spi_io_vld = 1;

			if (verbose) begin
				if (bytecount == 1)
					$write("<SPI-START>");
				$write("<SPI:%02x:%02x>", spi_in, spi_out);
			end

		end
	endtask

	task ddr_rd_edge;
		begin
			buffer = {buffer, io3_delayed, io2_delayed, io1_delayed, io0_delayed};
			bitcount = bitcount + 4;
			if (bitcount == 8) begin
				bitcount = 0;
				bytecount = bytecount + 1;
				spi_action;
			end
		end
	endtask

	task ddr_wr_edge;
		begin
			io0_oe = 1;
			io1_oe = 1;
			io2_oe = 1;
			io3_oe = 1;

			io0_dout = buffer[4];
			io1_dout = buffer[5];
			io2_dout = buffer[6];
			io3_dout = buffer[7];

			buffer = {buffer, 4'h 0};
			bitcount = bitcount + 4;
			if (bitcount == 8) begin
				bitcount = 0;
				bytecount = bytecount + 1;
				spi_action;
			end
		end
	endtask

	always @(csb) begin
		if (csb) begin
			if (verbose) begin
				$display("");
				$fflush;
			end
			buffer = 0;
			bitcount = 0;
			bytecount = 0;
			mode = mode_spi;
			io0_oe = 0;
			io1_oe = 0;
			io2_oe = 0;
			io3_oe = 0;

			// Handle MBR.  If in XIP continuous mode, the following
			// 8 clock cycles are normally not expected to be a command.
			// If followed by CSB high, however, if the address bits
			// are consistent with io0 == 1 for 8 clk cycles, then an
			// MBR has been issued and the system must exit XIP
			// continuous mode.
			if (xip_cmd == 8'hbb || xip_cmd == 8'heb
					|| xip_cmd == 8'hed) begin
				if (reset_count == 4'h8 && reset_monitor == 4'h8) begin
					xip_cmd = 8'h00;
					spi_cmd = 8'h03;
				end
			end
		end else
		if (xip_cmd) begin
			buffer = xip_cmd;
			bitcount = 0;
			bytecount = 1;
			spi_action;
		end
	end

	always @(posedge clk or posedge csb) begin
		if (csb == 1'b1) begin
			reset_count = 0;
			reset_monitor = 0;
		end else begin
			if (reset_count < 4'h9) begin
				reset_count = reset_count + 1;
				if (io0_delayed == 1'b1) begin
				    reset_monitor = reset_monitor + 1;
				end
			end
		end
	end

	always @(csb, clk) begin
		spi_io_vld = 0;
		if (!csb && !clk) begin
			if (dummycount > 0) begin
				io0_oe = 0;
				io1_oe = 0;
				io2_oe = 0;
				io3_oe = 0;
			end else
			case (mode)
				mode_spi: begin
					io0_oe = 0;
					io1_oe = 1;
					io2_oe = 0;
					io3_oe = 0;
					io1_dout = buffer[7];
				end
				mode_dspi_rd: begin
					io0_oe = 0;
					io1_oe = 0;
					io2_oe = 0;
					io3_oe = 0;
				end
				mode_dspi_wr: begin
					io0_oe = 1;
					io1_oe = 1;
					io2_oe = 0;
					io3_oe = 0;
					io0_dout = buffer[6];
					io1_dout = buffer[7];
				end
				mode_qspi_rd: begin
					io0_oe = 0;
					io1_oe = 0;
					io2_oe = 0;
					io3_oe = 0;
				end
				mode_qspi_wr: begin
					io0_oe = 1;
					io1_oe = 1;
					io2_oe = 1;
					io3_oe = 1;
					io0_dout = buffer[4];
					io1_dout = buffer[5];
					io2_dout = buffer[6];
					io3_dout = buffer[7];
				end
				mode_qspi_ddr_rd: begin
					ddr_rd_edge;
				end
				mode_qspi_ddr_wr: begin
					ddr_wr_edge;
				end
			endcase
			if (next_mode) begin
				case (next_mode)
					mode_qspi_ddr_rd: begin
						io0_oe = 0;
						io1_oe = 0;
						io2_oe = 0;
						io3_oe = 0;
					end
					mode_qspi_ddr_wr: begin
						io0_oe = 1;
						io1_oe = 1;
						io2_oe = 1;
						io3_oe = 1;
						io0_dout = buffer[4];
						io1_dout = buffer[5];
						io2_dout = buffer[6];
						io3_dout = buffer[7];
					end
				endcase
				mode = next_mode;
				next_mode = 0;
			end
		end
	end

	always @(posedge clk) begin
		if (!csb) begin
			if (dummycount > 0) begin
				dummycount = dummycount - 1;
			end else
			case (mode)
				mode_spi: begin
					buffer = {buffer, io0};
					bitcount = bitcount + 1;
					if (bitcount == 8) begin
						bitcount = 0;
						bytecount = bytecount + 1;
						spi_action;
					end
				end
				mode_dspi_rd, mode_dspi_wr: begin
					buffer = {buffer, io1, io0};
					bitcount = bitcount + 2;
					if (bitcount == 8) begin
						bitcount = 0;
						bytecount = bytecount + 1;
						spi_action;
					end
				end
				mode_qspi_rd, mode_qspi_wr: begin
					buffer = {buffer, io3, io2, io1, io0};
					bitcount = bitcount + 4;
					if (bitcount == 8) begin
						bitcount = 0;
						bytecount = bytecount + 1;
						spi_action;
					end
				end
				mode_qspi_ddr_rd: begin
					ddr_rd_edge;
				end
				mode_qspi_ddr_wr: begin
					ddr_wr_edge;
				end
			endcase
		end
	end
endmodule


         /////////////////////////////////////////////////////////////////////
        //   //   //   //   //                       //   //   //   //
       //   //   //   //   //    BASIC SPI FLASH    //   //   //   //
      //   //   //   //   //                       //   //   //   //
///////////////////////////////////////////////////////////////////
/*
`default_nettype none

module spiflash #(
    parameter FILENAME = "firmware.hex",
    parameter MEM_SIZE = 4096
)(
    input wire csb,
    input wire clk,
    inout wire io0, // MISO/MOSI
    // Dummy pins
    inout wire io1,
    inout wire io2,
    inout wire io3
);

    reg [7:0] shift_reg;
    reg [3:0] bit_count;
    reg [2:0] byte_count;
    reg [7:0] command_reg;
    reg [23:0] addr_reg;
    reg [23:0] next_addr_reg;
    reg [7:0] memory [0:MEM_SIZE-1];
    
    localparam ST_IDLE   = 3'd0;
    localparam ST_CMD    = 3'd1;
    localparam ST_ADDR   = 3'd2;
    localparam ST_SETUP  = 3'd3;
    localparam ST_DATA   = 3'd4;
    
    reg [2:0] state;
    reg powered_up;
    reg io0_oe;
    reg io0_out_val;
    reg io0_out_val_next; 

    initial begin
        integer i;
        for (i = 0; i < MEM_SIZE; i = i + 1) memory[i] = 8'hFF;
        $readmemh(FILENAME, memory);
        $display("[MEMORY CHECK] first 5 loaded bytes...");
        $display("%x %x %x %x %x", memory[0], memory[1], memory[2], memory[3], memory[4]);
        $display("[SPIFLASH] Loaded %s", FILENAME);
        
        powered_up      = 1'b1;
        state           = ST_IDLE;
        bit_count       = 4'd0;
        byte_count      = 3'd0;
        io0_oe          = 1'b0;
        io0_out_val     = 1'b0;
        io0_out_val_next= 1'b0;
        shift_reg       = 8'd0;
        command_reg     = 8'd0;
        addr_reg        = 24'd0;
        next_addr_reg   = 24'd0;
    end

    assign io0 = io0_oe ? io0_out_val : 1'bz;
    assign io1 = 1'bz;
    assign io2 = 1'bz;
    assign io3 = 1'bz;

    always @(posedge clk) begin
        if (csb) begin
            state           <= ST_IDLE;
            bit_count       <= 4'd0;
            byte_count      <= 3'd0;
            io0_oe          <= 1'b0;
            io0_out_val     <= 1'b0;
            io0_out_val_next<= 1'b0;
            shift_reg       <= 8'd0;
            command_reg     <= 8'd0;
        end else begin
            // Output Logic (Phase Shifted)
            if (state == ST_SETUP || state == ST_DATA) begin
                if (powered_up && (command_reg == 8'h03 || command_reg == 8'h0B)) begin
                    io0_out_val_next <= shift_reg[7];
                    io0_oe           <= 1'b1;
                end else begin
                    io0_out_val_next <= 1'b0;
                    io0_oe           <= 1'b0;
                end
            end else begin
                io0_out_val_next <= 1'b0;
                io0_oe           <= 1'b0;
            end
            io0_out_val <= io0_out_val_next;

            case (state)
                ST_IDLE: begin
                    bit_count <= 4'd0;
                    state     <= ST_CMD;
                end

                // FIXED ST_CMD: Shift always, Capture whole reg at count==7
                ST_CMD: begin
                    shift_reg <= {shift_reg[6:0], io0};
                    bit_count <= bit_count + 1'b1;
                    
                    if (bit_count == 4'd7) begin
                        command_reg <= shift_reg; // Capture full shifted byte
                        bit_count   <= 4'd0;
                        byte_count  <= 3'd1;
                        
                        case (shift_reg)
                            8'hAB: powered_up <= 1'b1;
                            8'hB9: powered_up <= 1'b0;
                            8'h03, 8'h0B: state <= ST_ADDR;
                            default: begin 
                                $display("Unknown Command: %h", shift_reg); 
                                state <= ST_IDLE; 
                            end
                        endcase
                    end
                end

                // FIXED ST_ADDR: Same pattern
                ST_ADDR: begin
                    shift_reg <= {shift_reg[6:0], io0};
                    bit_count <= bit_count + 1'b1;
                    
                    if (bit_count == 4'd7) begin
                        if (byte_count == 3'd1)      addr_reg[23:16] <= shift_reg;
                        else if (byte_count == 3'd2) addr_reg[15:8]  <= shift_reg;
                        else if (byte_count == 3'd3) begin
                            addr_reg[7:0] <= shift_reg;
                            state <= ST_SETUP;
                        end
                        byte_count <= byte_count + 1'b1;
                        bit_count  <= 4'd0;
                    end
                end

		ST_SETUP: begin
		    if (powered_up && (command_reg == 8'h03 || command_reg == 8'h0B)) begin
		        if (addr_reg < MEM_SIZE) begin
		            shift_reg <= memory[addr_reg];
		            $display("[SPIFLASH] Sending Byte @ Addr %0d: 0x%02H", addr_reg, memory[addr_reg]);
		        end else begin
		            shift_reg <= 8'h00;
		            $display("[SPIFLASH] Sending Byte @ Addr %0d: 0x00 (Out of Bounds)", addr_reg);
		        end
		    end else begin
		        shift_reg <= 8'h00;
		    end
		    next_addr_reg <= addr_reg + 1'b1;
		    state         <= ST_DATA;
		    bit_count     <= 4'd0; 
		end

                ST_DATA: begin
                    if (bit_count == 4'd7) begin
                        bit_count <= 4'd0;
                        addr_reg  <= next_addr_reg;
                        state     <= ST_SETUP;
                    end else begin
                        shift_reg <= {shift_reg[6:0], 1'b0};
                        bit_count <= bit_count + 1'b1;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
*/

         /////////////////////////////////////////////////////////////////////
        //   //   //   //   //                       //   //   //   //
       //   //   //   //   //   REDONE SPI FLASH    //   //   //   //
      //   //   //   //   //                       //   //   //   //
///////////////////////////////////////////////////////////////////
`default_nettype none
/*
 *  SPDX-FileCopyrightText: 2017 Clifford Wolf
 *  Adapted to Single State Machine for Caravel Simulation
 *
 *  PicoSoC - A simple example SoC using PicoRV32
 *  Copyright (C) 2017  Clifford Wolf <clifford@clifford.at>
 *
 *  Permission to use, copy, modify, and/or distribute this software for any
 *  purpose with or without fee is hereby granted, provided that the above
 *  copyright notice and this permission notice appear in all copies.
 *
 *  THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
 *  WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
 *  MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
 *  ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
 *  WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
 *  ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
 *  OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
 *
 *  SPDX-License-Identifier: ISC
 */

// Simple SPI flash simulation model (Single FSM Version)
// Supports: AB, B9, FF, 03, BB, EB, ED commands
// Supports XIP (Continuous Read Mode)

`default_nettype none
/*
 *  SPDX-FileCopyrightText: 2017 Clifford Wolf
 *  Adapted for Dedicated 4-Wire (MOSI/MISO) Mode
 *
 *  Supports: AB, B9, FF, 03, BB, EB, ED commands
 *  MODE: Dedicated MOSI (io0) and MISO (io1). No tri-state sharing.
 */
`default_nettype none
/*
 *  SPDX-FileCopyrightText: 2017 Clifford Wolf
 *  Adapted for Dedicated 4-Wire (MOSI/MISO) Mode
 *
 *  PicoSoC - A simple example SoC using PicoRV32
 *  Copyright (C) 2017  Clifford Wolf <clifford@clifford.at>
 *
 *  Permission to use, copy, modify, and/or distribute this software for any
 *  purpose with or without fee is hereby granted, provided that the above
 *  copyright notice and this permission notice appear in all copies.
 *
 *  THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
 *  WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
 *  MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
 *  ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
 *  WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
 *  ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
 *  OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
 *
 *  SPDX-License-Identifier: ISC
 */

// Simple SPI flash simulation model (4-Wire Dedicated MOSI/MISO)
// Supports: AB, B9, FF, 03, BB, EB, ED commands
// MODE: Dedicated MOSI (io0) and MISO (io1). No tri-state sharing on io0.
/*
module spiflash #(
    parameter FILENAME = "firmware.hex",
    parameter MEM_SIZE = 16*1024*1024, // 16MB default
    parameter integer latency = 8      // Dummy cycles before data out
)(
    input wire csb,
    input wire clk,
    input wire io0,       // Dedicated MOSI (Input to Flash)
    output reg io1,       // Dedicated MISO (Output from Flash)
    inout wire io2,       // Unused
    inout wire io3        // Unused
);
    localparam verbose = 0;

    // Internal Registers
    reg [7:0] buffer;
    reg [3:0] reset_count = 0;
    reg [3:0] reset_monitor = 0;
    integer bitcount = 0;
    integer bytecount = 0;
    integer dummycount = 0;

    reg [7:0] spi_cmd;
    reg [7:0] xip_cmd = 0;
    reg [23:0] spi_addr;

    reg [7:0] spi_in;
    reg [7:0] spi_out;
    reg spi_io_vld;

    reg powered_up = 1;

    localparam [3:0] mode_spi         = 1;
    localparam [3:0] mode_dspi_rd     = 2;
    localparam [3:0] mode_dspi_wr     = 3;
    localparam [3:0] mode_qspi_rd     = 4;
    localparam [3:0] mode_qspi_wr     = 5;
    localparam [3:0] mode_qspi_ddr_rd = 6;
    localparam [3:0] mode_qspi_ddr_wr = 7;

    reg [3:0] mode = 0;
    reg [3:0] next_mode = 0;

    // Output Control for MISO (io1)
    reg io1_oe = 0;
    reg io1_dout = 0;
    
    // Unused pins forced to High-Z
    assign io2 = 1'bz;
    assign io3 = 1'bz;

    // Delayed Inputs (Sample before edge to mimic setup time)
    reg io0_del;

    // Memory Array
    reg [7:0] memory [0:MEM_SIZE-1];

    // Dedicated Output Driver
    assign io1 = io1_oe ? io1_dout : 1'bz;

    // Initialization
    initial begin
        integer i;
        for (i = 0; i < MEM_SIZE; i = i + 1) memory[i] = 8'hFF;
        $display("Memory 5 bytes = 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x",
            memory[0], memory[1], memory[2], memory[3], memory[4]);
        $display("Reading %s",  FILENAME);
        $readmemh(FILENAME, memory);
        $display("%s loaded into memory", FILENAME);
        $display("Memory 5 bytes = 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x",
            memory[0], memory[1], memory[2], memory[3], memory[4]);
        
        powered_up   = 1'b1;
        mode         = mode_spi;
        next_mode    = 4'd0;
        bitcount     = 0;
        bytecount    = 0;
        dummycount   = 0;
        io1_oe       = 1'b0;
        io1_dout     = 1'b0;
        buffer       = 8'd0;
    end

    // Task: Handle Command Logic and Memory Access
    task spi_action;
        begin
            spi_in = buffer;

            if (bytecount == 1) begin
                spi_cmd = buffer;
                if (spi_cmd == 8'h ab) powered_up = 1;
                if (spi_cmd == 8'h b9) powered_up = 0;
                if (spi_cmd == 8'h ff) xip_cmd = 0;
            end

            if (powered_up && spi_cmd == 8'h 03) begin
                if (bytecount == 2) spi_addr[23:16] = buffer;
                if (bytecount == 3) spi_addr[15:8] = buffer;
                if (bytecount == 4) begin
                    spi_addr[7:0] = buffer;
                    dummycount = latency; // Start dummy cycles
                end
                if (bytecount >= 4) begin
                    if (spi_addr < MEM_SIZE)
                        buffer = memory[spi_addr];
                    else
                        buffer = 8'h00;
                    spi_addr = spi_addr + 1;
                end
            end

            // Simplified support for other modes if needed
            if (powered_up && spi_cmd == 8'h bb) begin
                if (bytecount == 1) mode = mode_dspi_rd;
                if (bytecount == 2) spi_addr[23:16] = buffer;
                if (bytecount == 3) spi_addr[15:8] = buffer;
                if (bytecount == 4) spi_addr[7:0] = buffer;
                if (bytecount == 5) begin
                    xip_cmd = (buffer == 8'h a5) ? spi_cmd : 8'h 00;
                    mode = mode_dspi_wr;
                    dummycount = latency;
                end
                if (bytecount >= 5) begin
                    if (spi_addr < MEM_SIZE) buffer = memory[spi_addr];
                    else buffer = 8'h00;
                    spi_addr = spi_addr + 1;
                end
            end
            
            if (powered_up && spi_cmd == 8'h eb) begin
                if (bytecount == 1) mode = mode_qspi_rd;
                if (bytecount == 2) spi_addr[23:16] = buffer;
                if (bytecount == 3) spi_addr[15:8] = buffer;
                if (bytecount == 4) spi_addr[7:0] = buffer;
                if (bytecount == 5) begin
                    xip_cmd = (buffer == 8'h a5) ? spi_cmd : 8'h 00;
                    mode = mode_qspi_wr;
                    dummycount = latency;
                end
                if (bytecount >= 5) begin
                    if (spi_addr < MEM_SIZE) buffer = memory[spi_addr];
                    else buffer = 8'h00;
                    spi_addr = spi_addr + 1;
                end
            end

            spi_out = buffer;
            spi_io_vld = 1;

            if (verbose) begin
                if (bytecount == 1) $write("<SPI-START>");
                $write("<SPI:%02x:%02x>", spi_in, spi_out);
            end
        end
    endtask

    // SINGLE STATE MACHINE BLOCK
    always @(posedge clk or posedge csb) begin
        if (csb) begin
            // --- Reset on CSB High ---
            if (verbose) begin
                $display("");
                $fflush;
            end
            buffer <= 0;
            bitcount <= 0;
            bytecount <= 0;
            mode <= mode_spi;
            io1_oe <= 0;      // Disable MISO driver
            io1_dout <= 0;
            dummycount <= 0;
            
            if (xip_cmd == 8'hbb || xip_cmd == 8'heb || xip_cmd == 8'hed) begin
                if (reset_count == 4'h8 && reset_monitor == 4'h8) begin
                    xip_cmd <= 8'h00;
                    spi_cmd <= 8'h03;
                end
            end
            
            reset_count <= 0;
            reset_monitor <= 0;
        end 
        else begin
            // --- Active Transaction ---

            // 1. Input Sampling (Register inputs to avoid race conditions)
            io0_del <= io0;

            // 2. Reset Monitor
            if (reset_count < 4'h9) begin
                reset_count <= reset_count + 1;
                if (io0_del == 1'b1)
                    reset_monitor <= reset_monitor + 1;
            end

            // 3. Default Output Control (High-Z during dummy/reset)
            spi_io_vld <= 0;
            if (dummycount > 0) begin
                dummycount <= dummycount - 1;
                io1_oe <= 0; // Force High-Z during dummy cycles
            end 
            else begin
                // 4. Mode Specific Logic
                case (mode)
                    mode_spi: begin
                        // In 4-wire mode:
                        // io0 is always Input (MOSI) - handled by sampling above
                        // io1 is always Output (MISO) when active
                        
                        io1_oe <= 1; // Enable MISO driver
                        io1_dout <= buffer[7]; // Drive MSB

                        // Shift In (MOSI)
                        buffer <= {buffer[6:0], io0_del};
                        bitcount <= bitcount + 1;
                        
                        if (bitcount == 8) begin
                            bitcount <= 0;
                            bytecount <= bytecount + 1;
                            spi_action;
                        end
                    end

                    mode_dspi_rd, mode_qspi_rd: begin
                        // Fallback to single-bit behavior on io1 if these modes are hit
                        io1_oe <= 1;
                        io1_dout <= buffer[7];
                        
                        buffer <= {buffer[6:0], io0_del}; 
                        bitcount <= bitcount + 1;
                        if (bitcount == 8) begin
                            bitcount <= 0;
                            bytecount <= bytecount + 1;
                            spi_action;
                        end
                    end

                    mode_dspi_wr, mode_qspi_wr: begin
                        // Write modes (Master reads status usually, or dummy)
                        io1_oe <= 1;
                        io1_dout <= buffer[6]; // Example
                        
                        buffer <= {buffer[5:0], 2'b00};
                        bitcount <= bitcount + 2;
                        
                        if (bitcount == 8) begin
                            bitcount <= 0;
                            bytecount <= bytecount + 1;
                            spi_action;
                        end
                    end
                    
                    default: begin
                        mode <= mode_spi;
                        io1_oe <= 0;
                    end
                endcase

                // Handle Mode Switch
                if (next_mode != 0) begin
                    mode <= next_mode;
                    next_mode <= 0;
                end
            end
            
            // XIP Re-entry logic (simplified)
            if (!csb && xip_cmd && (bytecount == 0 || mode == mode_spi)) begin
                 buffer <= xip_cmd;
                 bitcount <= 0;
                 bytecount <= 1;
                 spi_action;
            end
        end
    end

endmodule
*/
