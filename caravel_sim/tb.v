`include "pinout.vh"
`include "defines.v"

module simple_hex_tb;
    reg clock = 1'b0;
    reg RSTB;
    reg power1;

    // Use proper NUM_BIDIR_PADS from the chip definition
    parameter NUM_BIDIR_PADS = 42;
    wire [NUM_BIDIR_PADS-1:0] bidir_in, bidir_out, bidir_oe, bidir_ie;
    wire [NUM_BIDIR_PADS-1:0] bidir_cs, bidir_pu, bidir_pd, bidir_sl;

    // Core signals
    wire gpio;
    wire flash_csb, flash_clk, flash_io0, flash_io1;
    wire rst_n, clk;
    wire npor;
    wire caravel_start_mode;

    // Wishbone signals
    wire user_wb_clk_prebuf, user_wb_clk;
    wire user_wb_rst;
    wire user_wb_cyc, user_wb_stb, user_wb_we;
    wire [3:0] user_wb_sel;
    wire [31:0] user_wb_adr, user_wb_dat_wr, user_wb_dat_rd;
    wire user_wb_ack;

    // Clock generation
    always #25 clock <= (clock === 1'b0);

    initial begin
        power1 = 0;
        #2000;
        power1 = 1;
    end

    initial begin
        RSTB = 0;
        #1000;
        RSTB = 1;
    end

    // Core connections
    assign clk = clock;
    assign rst_n = RSTB;
    assign npor = rst_n;  // Simple power-on-reset
    assign caravel_start_mode = 1'b0; // Normal boot

    // Map GPIO and flash signals to their actual pad indices
    assign gpio = bidir_out[`PAD_GPIO];
    assign bidir_in[`PAD_GPIO] = 1'b0;

    // Flash control signals (outputs from caravel)
    assign flash_csb = bidir_out[`PAD_FLASH_CSB];
    assign flash_clk = bidir_out[`PAD_FLASH_CLK];
    assign flash_io0 = bidir_out[`PAD_FLASH_IO0];  // MOSI

    // Flash data input (MISO from flash to caravel)
    assign bidir_in[`PAD_FLASH_IO0] = 1'b0;  // MOSI input to caravel
    assign bidir_in[`PAD_FLASH_IO1] = flash_io1;

    // Configure flash and GPIO pads (from chip_core.sv)
    assign bidir_pu[`PAD_FLASH_IO1:`PAD_GPIO] = 5'b0010;
    assign bidir_pd[`PAD_FLASH_IO1:`PAD_GPIO] = 5'b0000;
    assign bidir_sl[`PAD_FLASH_IO1:`PAD_GPIO] = 5'b0000;
    assign bidir_cs[`PAD_FLASH_IO1:`PAD_GPIO] = 5'b0000;
    assign bidir_ie[`PAD_FLASH_CLK:`PAD_FLASH_CSB] = 2'b00;

    assign bidir_in[0] = 1'b0;  // Disable debug mode
    assign bidir_in[3] = 1'b1;  // Force CSB HIGH

    // caravel_core instantiation with proper pad mapping
    caravel_core caravel (
        `ifdef USE_POWER_PINS
        .VDD(power1),		
        .VSS(1'b0),		
        `endif
        .rstb(rst_n),
        .clock_core(clk),
        .gpio_out_core(bidir_out[`PAD_GPIO]),
        .gpio_in_core(bidir_in[`PAD_GPIO]),
        .gpio_outenb_core(bidir_oe[`PAD_GPIO]),
        .gpio_inenb_core(bidir_ie[`PAD_GPIO]),

        .flash_csb_frame(bidir_out[`PAD_FLASH_CSB]),
        .flash_clk_frame(bidir_out[`PAD_FLASH_CLK]),
        .flash_csb_oe(bidir_oe[`PAD_FLASH_CSB]),
        .flash_clk_oe(bidir_oe[`PAD_FLASH_CLK]),
        .flash_io0_oe(bidir_oe[`PAD_FLASH_IO0]),
        .flash_io1_oe(bidir_oe[`PAD_FLASH_IO1]),
        .flash_io0_ie(bidir_ie[`PAD_FLASH_IO0]),
        .flash_io1_ie(bidir_ie[`PAD_FLASH_IO1]),
        .flash_io0_do(bidir_out[`PAD_FLASH_IO0]),
        .flash_io1_do(bidir_out[`PAD_FLASH_IO1]),
        .flash_io0_di(bidir_in[`PAD_FLASH_IO0]),
        .flash_io1_di(bidir_in[`PAD_FLASH_IO1]),

        .caravel_io_in(bidir_in[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_out(bidir_out[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_oe(bidir_oe[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_ie(bidir_ie[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_schmitt_sel(bidir_cs[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_pullup_sel(bidir_pu[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_pulldown_sel(bidir_pd[`CARAVEL_IO_PADS-1:0]),
        .caravel_io_slew_sel(bidir_sl[`CARAVEL_IO_PADS-1:0]),

        .user_wb_clk_o(user_wb_clk_prebuf),
        .user_wb_rst_o(user_wb_rst),
        .user_wb_cyc_o(user_wb_cyc),
        .user_wb_stb_o(user_wb_stb),
        .user_wb_we_o(user_wb_we),
        .user_wb_sel_o(user_wb_sel),
        .user_wb_adr_o(user_wb_adr),
        .user_wb_dat_o(user_wb_dat_wr),
        .user_wb_dat_i(user_wb_dat_rd),
        .user_wb_ack_i(user_wb_ack),

        .user_irq_core(1'b0),
        .user_gpio_out({`CARAVEL_IO_PADS{1'b0}}),
        .user_gpio_oeb({`CARAVEL_IO_PADS{1'b1}}),

        .npor(npor),
        .start_mode(caravel_start_mode)
    );

    // Buffer wb clock (as done in chip_core)
    (* keep, dont_touch *) gf180mcu_fd_sc_mcu7t5v0__clkbuf_8 wb_clk_buf (
        .I(user_wb_clk_prebuf),
        .Z(user_wb_clk)
    );

    // SPI flash instantiation
    spiflash #(
        .FILENAME("../gf180mcu-testchip2025/caravel/sim/caravel_sw/uart.hex")
    ) spiflash (
        .csb(flash_csb),
        .clk(flash_clk),
        .io0(flash_io0),
        .io1(flash_io1),
        .io2(),
        .io3()
    );

    // Test completion monitor
    initial begin
        $display("Wait for C demo to complete");
        wait(gpio == 1'b1)
            $display("@ Time: %t C demo Passed", $time);
        #100 $finish;
    end

    initial begin
        wait(bidir_out[1] == 1'b1)
            $display("@ Time %t Test FAILED - Firmware called fail()", $time);
        $finish;
    end

    // Waveform logger & Timeout handler
    initial begin
        $dumpfile("signals.vcd");
        $dumpvars(0, simple_hex_tb);
        #3_000_000;  // 50ms timeout
        $display("Test FAILED - Timeout");
        $finish;
    end

endmodule
