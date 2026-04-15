module gf180mcu_fd_sc_mcu7t5v0__invz_2 (
    input I,
    input EN,
    output ZN
);
    assign ZN = (EN) ? ~I : 1'bz;
endmodule
