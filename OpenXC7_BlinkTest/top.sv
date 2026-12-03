module top(
    input  logic a,
    input  logic b,
    output logic y,
    output logic jc1
);
    assign y = a & b;
    assign jc1 = a & b;
endmodule
