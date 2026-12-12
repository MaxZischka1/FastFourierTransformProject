module formal_dataAdder(
    input logic signed [15:0] data1In,
    input logic signed [15:0] data2In
);
    logic signed [15:0] dataOutEv, dataOutOdd;
    dataAdder dut(.data1In(data1In), .data2In(data2In), .dataOutEv(dataOutEv), .dataOutOdd(dataOutOdd));

    logic signed [31:0] sumWide, diffWide, evWide, oddWide;
    always_comb begin
        sumWide = 32'(data1In) + 32'(data2In);
        diffWide = 32'(data1In) - 32'(data2In);
        evWide = 32'(dataOutEv);
        oddWide = 32'(dataOutOdd);
        assert(2 * evWide <= sumWide && sumWide < 2 * evWide + 2);
        assert(2 * oddWide <= diffWide && diffWide < 2 * oddWide + 2);
        assert(evWide == sumWide >>> 1);
        assert(oddWide == diffWide >>> 1);
        assert(sumWide >= -65536 && sumWide <= 65534);
        assert(diffWide >= -65535 && diffWide <= 65535);
        cover(data1In == 16'sh7fff && data2In == 16'sh7fff);
        cover(data1In == -16'sh8000 && data2In == -16'sh8000);
        cover(data1In == 16'sh7fff && data2In == -16'sh8000);
        cover(data1In == -16'sh8000 && data2In == 16'sh7fff);
        cover(sumWide[0] && sumWide < 0);
        cover(diffWide[0] && diffWide < 0);
    end
endmodule
