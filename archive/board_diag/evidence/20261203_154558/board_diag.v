module board_diag (
    input wire switch_a0,
    input wire key_k0,
    output wire led_x0,
    output wire led_x1
);
    assign led_x0 = switch_a0;
    assign led_x1 = key_k0;
endmodule
