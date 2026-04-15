module gf180mcu_fd_sc_mcu7t5v0__nand2_4 (
    input A1,
    input A2,
    output ZN
);
    assign ZN = ~(A1 & A2);
endmodule
