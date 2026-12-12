module formal_mux2 #(parameter size=16)(
    input logic sel,
    input logic [size-1:0] m1,
    input logic [size-1:0] m2
);
    logic [size-1:0] muxOut;
    MUX2 #(.size(size)) dut(.sel(sel), .m1(m1), .m2(m2), .muxOut(muxOut));

    always_comb begin
        if(!sel) assert(muxOut == m1);
        if(sel) assert(muxOut == m2);
        if(m1 != m2) assert((muxOut == m1) != (muxOut == m2));
        cover(!sel && m1 != m2);
        cover(sel && m1 != m2);
    end
endmodule
