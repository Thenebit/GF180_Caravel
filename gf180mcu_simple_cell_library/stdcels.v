// gf180mcu_fd_io_behavioral.v

/* I've already got this one
module gf180mcu_fd_io__bi_24t (A, OE, Y, PAD, CS, SL, IE, PU, PD, DVDD, DVSS, VDD, VSS);
    inout A, OE, Y, PAD, CS, SL, IE, PU, PD;
    input DVDD, DVSS, VDD, VSS;
    assign Y = PAD;
    assign PAD = OE ? A : 1'bz;
endmodule

module gf180mcu_fd_io__in_c (Y, PAD, PU, PD, DVDD, DVSS, VDD, VSS);
    output Y;
    input PAD, PU, PD, DVDD, DVSS, VDD, VSS;
    assign Y = PAD;
endmodule

module gf180mcu_fd_io__in_s (Y, PAD, PU, PD, DVDD, DVSS, VDD, VSS);
    output Y;
    input PAD, PU, PD, DVDD, DVSS, VDD, VSS;
    assign Y = PAD;
endmodule
*/

module gf180mcu_ws_io__dvdd (DVDD, DVSS, VSS);
    inout DVDD, DVSS;
    input VSS;
endmodule

module gf180mcu_ws_io__dvss (DVDD, DVSS, VDD);
    inout DVDD, DVSS;
    input VDD;
endmodule
