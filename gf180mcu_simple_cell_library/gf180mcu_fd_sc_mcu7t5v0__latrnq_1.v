module gf180mcu_fd_sc_mcu7t5v0__latrnq_1 (
    input D,
    input E,
    input RN,
    output Q
);
    reg q_reg;
    always @(*) begin
        if (!RN) q_reg = 1'b0;
        else if (E) q_reg = D;
    end
    assign Q = q_reg;
endmodule
