//
// I2C Register File Module
//

`timescale 1ns / 1ps

module i2c_reg_top
  import i2c_reg_pkg::*;
(
  input  logic        clk_i,
  input  logic        rst_ni,

  // Wishbone register bus interface
  input  logic [BlockAw-1:0] addr_i,   // 7-bit address (BlockAw=7)
  input  logic [31:0]        wdata_i,
  input  logic               wen_i,
  input  logic               ren_i,
  output logic [31:0]        rdata_o,
  output logic               ready_o,

  // Interface to I2C core
  output i2c_reg2hw_t reg2hw,
  input  i2c_hw2reg_t hw2reg
);

  /////////////////////
  // Register Storage
  //////////////////

  // RW Configuration Registers
  logic [31:0] ctrl_q;
  logic [31:0] timing0_q;
  logic [31:0] timing1_q;
  logic [31:0] timing2_q;
  logic [31:0] timing3_q;
  logic [31:0] timing4_q;
  logic [31:0] timeout_ctrl_q;
  logic [31:0] target_id_q;
  logic [31:0] ovrd_q;
  logic [31:0] host_timeout_ctrl_q;
  logic [31:0] target_timeout_ctrl_q;
  logic [31:0] host_nack_handler_timeout_q;
  logic [31:0] host_fifo_config_q;
  logic [31:0] target_fifo_config_q;

  // FIFO Reset Control — self-clearing bits
  //   [0] rxrst, [1] fmtrst, [2] txrst, [3] acqrst
  logic [3:0] fifo_ctrl_q;

  // FDATA (FMT FIFO write): registered data + one-cycle write pulse
  logic [12:0] fdata_q;
  logic        fdata_qe;

  // TXDATA (TX FIFO write): registered data + one-cycle write pulse
  logic [7:0]  txdata_q;
  logic        txdata_qe;

  // Target ACK Control: registered data + one-cycle write pulse
  logic        ack_ctrl_nack_q;
  logic [8:0]  ack_ctrl_nbytes_q;
  logic        ack_ctrl_qe;

  // Controller Events — sticky W1C + HW set
  //   [0] nack, [1] unhandled_nack_timeout, [2] bus_timeout, [3] arbitration_lost
  logic [3:0] controller_events_q;

  // Target Events — sticky W1C + HW set
  //   [0] tx_pending, [1] bus_timeout, [2] arbitration_lost
  logic [2:0] target_events_q;

  // Target NACK Count — HW-incrementable, SW-writable
  logic [7:0] target_nack_count_q;

  // Interrupt Registers — per OpenTitan I2C spec
  localparam logic [14:0] INTR_RW1C_MASK = 15'b0_1_1_0_0_0_1_1_1_1_1_0_1_0_0_0; // bits 14,13,9,8,7,6,5,3
  logic [14:0] intr_state_q;
  logic [14:0] intr_enable_q;

    // HW event set signals
  wire w_ctrl_evt_nack_de      = hw2reg.controller_events.nack.de;
  wire w_ctrl_evt_nak_tmo_de   = hw2reg.controller_events.unhandled_nack_timeout.de;
  wire w_ctrl_evt_bus_tmo_de   = hw2reg.controller_events.bus_timeout.de;
  wire w_ctrl_evt_arb_lost_de  = hw2reg.controller_events.arbitration_lost.de;
  wire w_tgt_evt_tx_pend_de    = hw2reg.target_events.tx_pending.de;
  wire w_tgt_evt_bus_tmo_de    = hw2reg.target_events.bus_timeout.de;
  wire w_tgt_evt_arb_lost_de   = hw2reg.target_events.arbitration_lost.de;

  // Target NACK count HW update
  wire        w_nack_cnt_de    = hw2reg.target_nack_count.de;
  wire [7:0]  w_nack_cnt_d     = hw2reg.target_nack_count.d;

  // STATUS
  wire w_status_fmtfull         = hw2reg.status.fmtfull.d;
  wire w_status_rxfull          = hw2reg.status.rxfull.d;
  wire w_status_fmtempty        = hw2reg.status.fmtempty.d;
  wire w_status_hostidle        = hw2reg.status.hostidle.d;
  wire w_status_targetidle      = hw2reg.status.targetidle.d;
  wire w_status_rxempty         = hw2reg.status.rxempty.d;
  wire w_status_txfull          = hw2reg.status.txfull.d;
  wire w_status_acqfull         = hw2reg.status.acqfull.d;
  wire w_status_txempty         = hw2reg.status.txempty.d;
  wire w_status_acqempty        = hw2reg.status.acqempty.d;
  wire w_status_ack_ctrl_stretch = hw2reg.status.ack_ctrl_stretch.d;

  // RDATA
  wire [7:0] w_rdata            = hw2reg.rdata.d;

  // ACQDATA
  wire [7:0] w_acqdata_abyte   = hw2reg.acqdata.abyte.d;
  wire [2:0] w_acqdata_signal  = hw2reg.acqdata.signal.d;

  // FIFO levels
  wire [11:0] w_fmtlvl         = hw2reg.host_fifo_status.fmtlvl.d;
  wire [11:0] w_rxlvl          = hw2reg.host_fifo_status.rxlvl.d;
  wire [11:0] w_txlvl          = hw2reg.target_fifo_status.txlvl.d;
  wire [11:0] w_acqlvl         = hw2reg.target_fifo_status.acqlvl.d;

  // VAL (oversampled bus)
  wire [15:0] w_scl_rx         = hw2reg.val.scl_rx.d;
  wire [15:0] w_sda_rx         = hw2reg.val.sda_rx.d;

  // Target ACK control
  wire [8:0] w_ack_ctrl_nbytes = hw2reg.target_ack_ctrl.nbytes.d;

  // ACQ FIFO next data peek
  wire [7:0] w_acq_fifo_next   = hw2reg.acq_fifo_next_data.d;

  ///////////////
  // INTR_STATE
  ////////////
  wire w_intr_rx_overflow_de      = hw2reg.intr_state.rx_overflow.de;
  wire w_intr_scl_interference_de = hw2reg.intr_state.scl_interference.de;
  wire w_intr_sda_interference_de = hw2reg.intr_state.sda_interference.de;
  wire w_intr_stretch_timeout_de  = hw2reg.intr_state.stretch_timeout.de;
  wire w_intr_sda_unstable_de     = hw2reg.intr_state.sda_unstable.de;
  wire w_intr_cmd_complete_de     = hw2reg.intr_state.cmd_complete.de;
  wire w_intr_unexp_stop_de       = hw2reg.intr_state.unexp_stop.de;
  wire w_intr_host_timeout_de     = hw2reg.intr_state.host_timeout.de;

  wire w_intr_fmt_threshold_d   = hw2reg.intr_state.fmt_threshold.d;
  wire w_intr_rx_threshold_d    = hw2reg.intr_state.rx_threshold.d;
  wire w_intr_acq_threshold_d   = hw2reg.intr_state.acq_threshold.d;
  wire w_intr_controller_halt_d = hw2reg.intr_state.controller_halt.d;
  wire w_intr_tx_stretch_d      = hw2reg.intr_state.tx_stretch.d;
  wire w_intr_tx_threshold_d    = hw2reg.intr_state.tx_threshold.d;
  wire w_intr_acq_stretch_d     = hw2reg.intr_state.acq_stretch.d;

  wire [14:0] intr_state_read = {
    intr_state_q[14],            // [14] host_timeout
    intr_state_q[13],            // [13] unexp_stop
    w_intr_acq_stretch_d,        // [12] acq_stretch        
    w_intr_tx_threshold_d,       // [11] tx_threshold       
    w_intr_tx_stretch_d,         // [10] tx_stretch         
    intr_state_q[9],             // [9]  cmd_complete
    intr_state_q[8],             // [8]  sda_unstabl
    intr_state_q[7],             // [7]  stretch_timeout
    intr_state_q[6],             // [6]  sda_interferenc
    intr_state_q[5],             // [5]  scl_interferenc
    w_intr_controller_halt_d,    // [4]  controller_halt    
    intr_state_q[3],             // [3]  rx_overflow 
    w_intr_acq_threshold_d,      // [2]  acq_threshold
    w_intr_rx_threshold_d,       // [1]  rx_threshold
    w_intr_fmt_threshold_d       // [0]  fmt_threshold
  };

  ////////////////////////
  // Register Write Logic
  //////////////////////
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      ctrl_q                       <= 32'h0;
      timing0_q                    <= 32'h0;
      timing1_q                    <= 32'h0;
      timing2_q                    <= 32'h0;
      timing3_q                    <= 32'h0;
      timing4_q                    <= 32'h0;
      timeout_ctrl_q               <= 32'h0;
      target_id_q                  <= 32'h0;
      ovrd_q                       <= 32'h0;
      host_timeout_ctrl_q          <= 32'h0;
      target_timeout_ctrl_q        <= 32'h0;
      host_nack_handler_timeout_q  <= 32'h0;
      host_fifo_config_q           <= 32'h0;
      target_fifo_config_q         <= 32'h0;
      fifo_ctrl_q                  <= 4'h0;
      fdata_q                      <= 13'h0;
      fdata_qe                     <= 1'b0;
      txdata_q                     <= 8'h0;
      txdata_qe                    <= 1'b0;
      ack_ctrl_nack_q              <= 1'b0;
      ack_ctrl_nbytes_q            <= 9'h0;
      ack_ctrl_qe                  <= 1'b0;
      controller_events_q          <= 4'h0;
      target_events_q              <= 3'h0;
      target_nack_count_q          <= 8'h0;
      intr_state_q                 <= 15'h0;
      intr_enable_q                <= 15'h0;
    end else begin

      // Clear one-cycle write pulses
      fdata_qe    <= 1'b0;
      txdata_qe   <= 1'b0;
      ack_ctrl_qe <= 1'b0;

      // Self-clearing FIFO reset bits — return to 0 every cycle
      fifo_ctrl_q <= 4'h0;

      // HW updates for NACK count (before SW so SW write can override)
      if (w_nack_cnt_de)
        target_nack_count_q <= w_nack_cnt_d;

      // SW register writes
      if (wen_i) begin
        case (addr_i)
          ///////////////////////////////////////
          // Standard RW configuration registers
          ///////////////////////////////////////
          I2C_CTRL_OFFSET:    ctrl_q    <= wdata_i;
          I2C_TIMING0_OFFSET: timing0_q <= wdata_i;
          I2C_TIMING1_OFFSET: timing1_q <= wdata_i;
          I2C_TIMING2_OFFSET: timing2_q <= wdata_i;
          I2C_TIMING3_OFFSET: timing3_q <= wdata_i;
          I2C_TIMING4_OFFSET: timing4_q <= wdata_i;
          I2C_OVRD_OFFSET:    ovrd_q    <= wdata_i;
          I2C_TARGET_ID_OFFSET: target_id_q <= wdata_i;

          I2C_TIMEOUT_CTRL_OFFSET:              timeout_ctrl_q              <= wdata_i;
          I2C_HOST_TIMEOUT_CTRL_OFFSET:         host_timeout_ctrl_q         <= wdata_i;
          I2C_TARGET_TIMEOUT_CTRL_OFFSET:       target_timeout_ctrl_q       <= wdata_i;
          I2C_HOST_NACK_HANDLER_TIMEOUT_OFFSET: host_nack_handler_timeout_q <= wdata_i;

          I2C_HOST_FIFO_CONFIG_OFFSET:   host_fifo_config_q   <= wdata_i;
          I2C_TARGET_FIFO_CONFIG_OFFSET: target_fifo_config_q <= wdata_i;

          I2C_FIFO_CTRL_OFFSET: fifo_ctrl_q <= wdata_i[3:0];

          I2C_FDATA_OFFSET: begin
            fdata_q  <= wdata_i[12:0];
            fdata_qe <= 1'b1;
          end

          I2C_TXDATA_OFFSET: begin
            txdata_q  <= wdata_i[7:0];
            txdata_qe <= 1'b1;
          end

          I2C_TARGET_ACK_CTRL_OFFSET: begin
            ack_ctrl_nack_q   <= wdata_i[0];
            ack_ctrl_nbytes_q <= wdata_i[24:16];
            ack_ctrl_qe       <= 1'b1;
          end

          I2C_TARGET_NACK_COUNT_OFFSET: target_nack_count_q <= wdata_i[7:0];

          I2C_CONTROLLER_EVENTS_OFFSET: begin
            controller_events_q <= controller_events_q & ~wdata_i[3:0];
          end

          I2C_TARGET_EVENTS_OFFSET: begin
            target_events_q <= target_events_q & ~wdata_i[2:0];
          end

          I2C_INTR_STATE_OFFSET: begin
            intr_state_q <= intr_state_q & ~(wdata_i[14:0] & INTR_RW1C_MASK);
          end

          I2C_INTR_ENABLE_OFFSET: begin
            intr_enable_q <= wdata_i[14:0];
          end

          default: ; // Writes to unknown addresses are ignored
        endcase
      end

      //     HW sticky event sets.
      //     This prevents the FSM from getting stuck.
      if (w_ctrl_evt_nack_de)
        controller_events_q[0] <= 1'b1;
      if (w_ctrl_evt_nak_tmo_de)
        controller_events_q[1] <= 1'b1;
      if (w_ctrl_evt_bus_tmo_de)
        controller_events_q[2] <= 1'b1;
      if (w_ctrl_evt_arb_lost_de)
        controller_events_q[3] <= 1'b1;

      if (w_tgt_evt_tx_pend_de)
        target_events_q[0] <= 1'b1;
      if (w_tgt_evt_bus_tmo_de)
        target_events_q[1] <= 1'b1;
      if (w_tgt_evt_arb_lost_de)
        target_events_q[2] <= 1'b1;

      ////////////////////////////////////////////////////////
      // INTR_STATE — HW sticky sets 
      ////////////////////////////////////////////////////////
      if (w_intr_rx_overflow_de)      intr_state_q[3]  <= 1'b1;
      if (w_intr_scl_interference_de) intr_state_q[5]  <= 1'b1;
      if (w_intr_sda_interference_de) intr_state_q[6]  <= 1'b1;
      if (w_intr_stretch_timeout_de)  intr_state_q[7]  <= 1'b1;
      if (w_intr_sda_unstable_de)     intr_state_q[8]  <= 1'b1;
      if (w_intr_cmd_complete_de)     intr_state_q[9]  <= 1'b1;
      if (w_intr_unexp_stop_de)       intr_state_q[13] <= 1'b1;
      if (w_intr_host_timeout_de)     intr_state_q[14] <= 1'b1;
    end
  end

  ///////////////////////////////////////////////////////
  // Register Read Logic
  ///////////////////////////////////////////////////////
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      rdata_o <= 32'h0;
      ready_o <= 1'b0;
    end else begin
      ready_o <= ren_i | wen_i;

      if (ren_i) begin
        case (addr_i)
          I2C_INTR_STATE_OFFSET:  rdata_o <= {17'h0, intr_state_read};
          I2C_INTR_ENABLE_OFFSET: rdata_o <= {17'h0, intr_enable_q};

          I2C_CTRL_OFFSET:    rdata_o <= ctrl_q;
          I2C_TIMING0_OFFSET: rdata_o <= timing0_q;
          I2C_TIMING1_OFFSET: rdata_o <= timing1_q;
          I2C_TIMING2_OFFSET: rdata_o <= timing2_q;
          I2C_TIMING3_OFFSET: rdata_o <= timing3_q;
          I2C_TIMING4_OFFSET: rdata_o <= timing4_q;
          I2C_OVRD_OFFSET:    rdata_o <= ovrd_q;
          I2C_TARGET_ID_OFFSET: rdata_o <= target_id_q;

          I2C_TIMEOUT_CTRL_OFFSET:              rdata_o <= timeout_ctrl_q;
          I2C_HOST_TIMEOUT_CTRL_OFFSET:         rdata_o <= host_timeout_ctrl_q;
          I2C_TARGET_TIMEOUT_CTRL_OFFSET:       rdata_o <= target_timeout_ctrl_q;
          I2C_HOST_NACK_HANDLER_TIMEOUT_OFFSET: rdata_o <= host_nack_handler_timeout_q;

          I2C_HOST_FIFO_CONFIG_OFFSET:   rdata_o <= host_fifo_config_q;
          I2C_TARGET_FIFO_CONFIG_OFFSET: rdata_o <= target_fifo_config_q;
          I2C_FIFO_CTRL_OFFSET:          rdata_o <= {28'h0, fifo_ctrl_q};

          I2C_STATUS_OFFSET: begin
            rdata_o <= {21'h0,
              w_status_ack_ctrl_stretch,  // [10]
              w_status_acqempty,          // [9]
              w_status_txempty,           // [8]
              w_status_acqfull,           // [7]
              w_status_txfull,            // [6]
              w_status_rxempty,           // [5]
              w_status_targetidle,        // [4]
              w_status_hostidle,          // [3]
              w_status_fmtempty,          // [2]
              w_status_rxfull,            // [1]
              w_status_fmtfull            // [0]
            };
          end

          ////////////////////////////
          // RDATA — read pops RX FIFO
          //////////////////////////
          I2C_RDATA_OFFSET: rdata_o <= {24'h0, w_rdata};

          //////////////////////////////
          // ACQDATA — read pops ACQ FIFO
          ////////////////////////////
          I2C_ACQDATA_OFFSET: begin
            rdata_o <= {21'h0, w_acqdata_signal, w_acqdata_abyte};
          end

          //////////////////
          // FIFO status
          ////////////////
          I2C_HOST_FIFO_STATUS_OFFSET: begin
            rdata_o <= {4'h0, w_rxlvl, 4'h0, w_fmtlvl};
          end

          I2C_TARGET_FIFO_STATUS_OFFSET: begin
            rdata_o <= {4'h0, w_acqlvl, 4'h0, w_txlvl};
          end

          //////////////////////////////////////////////////
          // VAL — oversampled bus values (live)
          ////////////////////////////////////////////////
          I2C_VAL_OFFSET: begin
            rdata_o <= {w_sda_rx, w_scl_rx};
          end

          /////////////////////////////////////////////////////
          // Sticky event registers (read back stored W1C value)
          ///////////////////////////////////////////////////
          I2C_CONTROLLER_EVENTS_OFFSET: rdata_o <= {28'h0, controller_events_q};
          I2C_TARGET_EVENTS_OFFSET:     rdata_o <= {29'h0, target_events_q};

          ////////////////////////////////////////////////////
          // Target ACK Control readback
          ////////////////////////////////////////////////////
          I2C_TARGET_ACK_CTRL_OFFSET: begin
            rdata_o <= {7'h0, w_ack_ctrl_nbytes, 15'h0, ack_ctrl_nack_q};
          end

          ////////////////////////////////////////////////////
          // ACQ FIFO next data peek (live, no pop)
          //////////////////////////////////////////////////
          I2C_ACQ_FIFO_NEXT_DATA_OFFSET: begin
            rdata_o <= {24'h0, w_acq_fifo_next};
          end

          //////////////////////////////////////////////////
          // Target NACK count
          ///////////////////////////////////////////////
          I2C_TARGET_NACK_COUNT_OFFSET: rdata_o <= {24'h0, target_nack_count_q};

          ///////////////////////////////////////////////////
          // Write-only register readback (last written value)
          ////////////////////////////////////////////////
          I2C_FDATA_OFFSET:  rdata_o <= {19'h0, fdata_q};
          I2C_TXDATA_OFFSET: rdata_o <= {24'h0, txdata_q};

          default: rdata_o <= 32'hDEAD_BEEF;
        endcase
      end
    end
  end

  //////////////////////////
  // reg2hw Output Mapping
  ///////////////////////

  //////////////////////// 
  // Interrupt registers
  /////////////////////
  assign reg2hw.intr_state.host_timeout.q     = intr_state_read[14];
  assign reg2hw.intr_state.unexp_stop.q       = intr_state_read[13];
  assign reg2hw.intr_state.acq_stretch.q      = intr_state_read[12];
  assign reg2hw.intr_state.tx_threshold.q     = intr_state_read[11];
  assign reg2hw.intr_state.tx_stretch.q       = intr_state_read[10];
  assign reg2hw.intr_state.cmd_complete.q     = intr_state_read[9];
  assign reg2hw.intr_state.sda_unstable.q     = intr_state_read[8];
  assign reg2hw.intr_state.stretch_timeout.q  = intr_state_read[7];
  assign reg2hw.intr_state.sda_interference.q = intr_state_read[6];
  assign reg2hw.intr_state.scl_interference.q = intr_state_read[5];
  assign reg2hw.intr_state.controller_halt.q  = intr_state_read[4];
  assign reg2hw.intr_state.rx_overflow.q      = intr_state_read[3];
  assign reg2hw.intr_state.acq_threshold.q    = intr_state_read[2];
  assign reg2hw.intr_state.rx_threshold.q     = intr_state_read[1];
  assign reg2hw.intr_state.fmt_threshold.q    = intr_state_read[0];

  assign reg2hw.intr_enable.host_timeout.q     = intr_enable_q[14];
  assign reg2hw.intr_enable.unexp_stop.q       = intr_enable_q[13];
  assign reg2hw.intr_enable.acq_stretch.q      = intr_enable_q[12];
  assign reg2hw.intr_enable.tx_threshold.q     = intr_enable_q[11];
  assign reg2hw.intr_enable.tx_stretch.q       = intr_enable_q[10];
  assign reg2hw.intr_enable.cmd_complete.q     = intr_enable_q[9];
  assign reg2hw.intr_enable.sda_unstable.q     = intr_enable_q[8];
  assign reg2hw.intr_enable.stretch_timeout.q  = intr_enable_q[7];
  assign reg2hw.intr_enable.sda_interference.q = intr_enable_q[6];
  assign reg2hw.intr_enable.scl_interference.q = intr_enable_q[5];
  assign reg2hw.intr_enable.controller_halt.q  = intr_enable_q[4];
  assign reg2hw.intr_enable.rx_overflow.q      = intr_enable_q[3];
  assign reg2hw.intr_enable.acq_threshold.q    = intr_enable_q[2];
  assign reg2hw.intr_enable.rx_threshold.q     = intr_enable_q[1];
  assign reg2hw.intr_enable.fmt_threshold.q    = intr_enable_q[0];

  assign reg2hw.intr_test  = '0;
  assign reg2hw.alert_test = '0;

  ////////////////////
  // CTRL register
  //////////////////
  assign reg2hw.ctrl.enablehost.q               = ctrl_q[0];
  assign reg2hw.ctrl.enabletarget.q             = ctrl_q[1];
  assign reg2hw.ctrl.llpbk.q                    = ctrl_q[2];
  assign reg2hw.ctrl.nack_addr_after_timeout.q  = ctrl_q[3];
  assign reg2hw.ctrl.ack_ctrl_en.q              = ctrl_q[4];
  assign reg2hw.ctrl.multi_controller_monitor_en.q = ctrl_q[5];
  assign reg2hw.ctrl.tx_stretch_ctrl_en.q       = ctrl_q[6];

  //////////////////////
  // Timing registers
  ///////////////////
  assign reg2hw.timing0.tlow.q  = timing0_q[12:0];
  assign reg2hw.timing0.thigh.q = timing0_q[28:16];

  assign reg2hw.timing1.t_r.q = timing1_q[9:0];
  assign reg2hw.timing1.t_f.q = timing1_q[24:16];

  assign reg2hw.timing2.tsu_sta.q = timing2_q[12:0];
  assign reg2hw.timing2.thd_sta.q = timing2_q[28:16];

  assign reg2hw.timing3.tsu_dat.q = timing3_q[8:0];
  assign reg2hw.timing3.thd_dat.q = timing3_q[28:16];

  assign reg2hw.timing4.tsu_sto.q = timing4_q[12:0];
  assign reg2hw.timing4.t_buf.q   = timing4_q[28:16];

  ///////////////////////////////////////////////
  // FDATA — FMT FIFO write interface
  ////////////////////////////////////////////
  assign reg2hw.fdata.fbyte.q   = fdata_q[7:0];
  assign reg2hw.fdata.fbyte.qe  = fdata_qe;
  assign reg2hw.fdata.start.q   = fdata_q[8];
  assign reg2hw.fdata.start.qe  = fdata_qe;
  assign reg2hw.fdata.stop.q    = fdata_q[9];
  assign reg2hw.fdata.stop.qe   = fdata_qe;
  assign reg2hw.fdata.readb.q   = fdata_q[10];
  assign reg2hw.fdata.readb.qe  = fdata_qe;
  assign reg2hw.fdata.rcont.q   = fdata_q[11];
  assign reg2hw.fdata.rcont.qe  = fdata_qe;
  assign reg2hw.fdata.nakok.q   = fdata_q[12];
  assign reg2hw.fdata.nakok.qe  = fdata_qe;

  ///////////////////////////////////////////////
  // RDATA — RX FIFO read (re pops the FIFO)
  ///////////////////////////////////////////
  assign reg2hw.rdata.re = ren_i && (addr_i == I2C_RDATA_OFFSET);
  assign reg2hw.rdata.q  = 8'h0;  // Unused by core (reads hw2reg.rdata.d instead)

  ///////////////////////////////////////////
  // TXDATA — TX FIFO write interface
  ////////////////////////////////////////
  assign reg2hw.txdata.q  = txdata_q;
  assign reg2hw.txdata.qe = txdata_qe;

  //////////////////////////////////////////////////////////
  // ACQDATA — ACQ FIFO read (both re signals fire together)
  ////////////////////////////////////////////////////////
  assign reg2hw.acqdata.abyte.re  = ren_i && (addr_i == I2C_ACQDATA_OFFSET);
  assign reg2hw.acqdata.signal.re = ren_i && (addr_i == I2C_ACQDATA_OFFSET);
  assign reg2hw.acqdata.abyte.q   = 8'h0;  // Unused by core
  assign reg2hw.acqdata.signal.q  = 3'h0;  // Unused by core

  ///////////////////////////////////////////////////
  // FIFO Control — self-clearing resets
  /////////////////////////////////////////////////
  assign reg2hw.fifo_ctrl.rxrst.q   = fifo_ctrl_q[0];
  assign reg2hw.fifo_ctrl.rxrst.qe  = fifo_ctrl_q[0];
  assign reg2hw.fifo_ctrl.fmtrst.q  = fifo_ctrl_q[1];
  assign reg2hw.fifo_ctrl.fmtrst.qe = fifo_ctrl_q[1];
  assign reg2hw.fifo_ctrl.txrst.q   = fifo_ctrl_q[2];
  assign reg2hw.fifo_ctrl.txrst.qe  = fifo_ctrl_q[2];
  assign reg2hw.fifo_ctrl.acqrst.q  = fifo_ctrl_q[3];
  assign reg2hw.fifo_ctrl.acqrst.qe = fifo_ctrl_q[3];

  /////////////////////////////
  // FIFO Config — thresholds
  ///////////////////////////
  assign reg2hw.host_fifo_config.fmt_thresh.q  = host_fifo_config_q[11:0];
  assign reg2hw.host_fifo_config.fmt_thresh.qe = 1'b0;
  assign reg2hw.host_fifo_config.rx_thresh.q   = host_fifo_config_q[27:16];
  assign reg2hw.host_fifo_config.rx_thresh.qe  = 1'b0;
  assign reg2hw.target_fifo_config.tx_thresh.q   = target_fifo_config_q[11:0];
  assign reg2hw.target_fifo_config.tx_thresh.qe  = 1'b0;
  assign reg2hw.target_fifo_config.acq_thresh.q  = target_fifo_config_q[27:16];
  assign reg2hw.target_fifo_config.acq_thresh.qe = 1'b0;

  /////////////
  // Override
  ///////////
  assign reg2hw.ovrd.txovrden.q = ovrd_q[0];
  assign reg2hw.ovrd.sclval.q   = ovrd_q[1];
  assign reg2hw.ovrd.sdaval.q   = ovrd_q[2];

  ///////////////
  // Target ID
  ////////////
  assign reg2hw.target_id.address0.q = target_id_q[6:0];
  assign reg2hw.target_id.mask0.q    = target_id_q[13:7];
  assign reg2hw.target_id.address1.q = target_id_q[20:14];
  assign reg2hw.target_id.mask1.q    = target_id_q[27:21];

  //////////////////
  // Timeout Control
  ////////////////
  assign reg2hw.timeout_ctrl.val.q  = timeout_ctrl_q[29:0];
  assign reg2hw.timeout_ctrl.mode.q = timeout_ctrl_q[30];
  assign reg2hw.timeout_ctrl.en.q   = timeout_ctrl_q[31];

  ////////////////
  // Host Timeout
  //////////////
  assign reg2hw.host_timeout_ctrl.q = host_timeout_ctrl_q[19:0];

  ///////////////////
  // Target Timeout
  ////////////////
  assign reg2hw.target_timeout_ctrl.val.q = target_timeout_ctrl_q[30:0];
  assign reg2hw.target_timeout_ctrl.en.q  = target_timeout_ctrl_q[31];

  //////////////////////////////
  // Host NACK Handler Timeout
  ////////////////////////////
  assign reg2hw.host_nack_handler_timeout.val.q = host_nack_handler_timeout_q[30:0];
  assign reg2hw.host_nack_handler_timeout.en.q  = host_nack_handler_timeout_q[31];

  ///////////////////////////////////////
  // Controller Events — W1C sticky bits
  //////////////////////////////////////
  assign reg2hw.controller_events.nack.q                    = controller_events_q[0];
  assign reg2hw.controller_events.unhandled_nack_timeout.q  = controller_events_q[1];
  assign reg2hw.controller_events.bus_timeout.q             = controller_events_q[2];
  assign reg2hw.controller_events.arbitration_lost.q        = controller_events_q[3];

  ///////////////////////////////////
  // Target Events — W1C sticky bits
  /////////////////////////////////
  assign reg2hw.target_events.tx_pending.q       = target_events_q[0];
  assign reg2hw.target_events.bus_timeout.q      = target_events_q[1];
  assign reg2hw.target_events.arbitration_lost.q = target_events_q[2];

  //////////////////////
  // Target ACK Control
  //////////////////////
  assign reg2hw.target_ack_ctrl.nack.q    = ack_ctrl_nack_q;
  assign reg2hw.target_ack_ctrl.nack.qe   = ack_ctrl_qe;
  assign reg2hw.target_ack_ctrl.nbytes.q  = ack_ctrl_nbytes_q;
  assign reg2hw.target_ack_ctrl.nbytes.qe = ack_ctrl_qe;

  //////////////////////
  // Target NACK Count
  /////////////////////
  assign reg2hw.target_nack_count.q = target_nack_count_q;

endmodule