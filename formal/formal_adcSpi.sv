module formal_adcSpi #(
    parameter internalCount = 6
)(
    input logic clk,
    input logic resetN,
    input logic startTrans,
    input logic dataIn,
    input logic [11:0] adcSample
);

logic scss, sclk, validO;
logic [11:0] dataOut;
logic [$clog2(internalCount)-1:0] internalCounter;
logic [2:0] state;
logic [4:0] fullCounter;
logic changeCount;

adcSpi dut(.startTrans(startTrans), .dataIn(dataIn), .resetN(resetN), .clk(clk),
           .scss(scss), .sclk(sclk), .validO(validO), .dataOut(dataOut),
           .internalCounter(internalCounter), .state(state), .fullCounter(fullCounter), .changeCount(changeCount));

localparam int n = internalCount;
localparam int half = internalCount/2;

logic pastValid = 1'b0;
logic lastScss, lastSclk, lastValid, havePrev, stHeld, stHigh, nullBit;
logic [15:0] csLowCnt, csHighCnt, lvlCnt, sinceFall, sinceValid;
logic [4:0] rises, falls;
logic [11:0] sreg, adcValue;

logic riseNow, fallNow;
logic [15:0] dataAge;
always_comb begin
    riseNow = sclk && !lastSclk;
    fallNow = !sclk && lastSclk;
    dataAge = fallNow ? 16'd0 : sinceFall;
end

function automatic logic [15:0] inc(input logic [15:0] x);
    inc = x + 16'(x != 16'hFFFF);
endfunction

always_ff @(posedge clk) begin
    pastValid <= 1'b1;
    if(!resetN) begin
        lastScss <= 1'b1;
        lastSclk <= 1'b0;
        lastValid <= 1'b0;
        havePrev <= 1'b0;
        stHeld <= 1'b0;
        stHigh <= 1'b1;
        csLowCnt <= '0;
        csHighCnt <= '0;
        lvlCnt <= '0;
        sinceFall <= '0;
        sinceValid <= '0;
        rises <= '0;
        falls <= '0;
    end
    else begin
        lastScss <= scss;
        lastSclk <= sclk;
        lastValid <= validO;
        lvlCnt <= (sclk == lastSclk) ? inc(lvlCnt) : 16'd1;
        csLowCnt <= scss ? 16'd0 : inc(csLowCnt);
        csHighCnt <= scss ? inc(csHighCnt) : 16'd0;
        stHigh <= scss ? (stHigh && startTrans) : 1'b1;
        rises <= scss ? 5'd0 : rises + 5'(riseNow);
        falls <= scss ? 5'd0 : falls + 5'(fallNow);
        sinceFall <= inc(dataAge);
        sinceValid <= validO ? 16'd1 : inc(sinceValid);
        stHeld <= validO ? 1'b1 : (stHeld && startTrans);
        havePrev <= validO ? 1'b1 : ((scss && !lastScss) ? 1'b0 : havePrev);
    end
    if(!scss && riseNow) sreg <= {sreg[10:0], dataIn};
    if(!scss && riseNow && rises == 5'd2) nullBit <= dataIn;
    if(lastScss && !scss) adcValue <= adcSample;
end

`ifdef ADCMODEL
always_comb begin
    if(pastValid && !scss && dataAge >= 16'(half)) begin
        if(falls == 5'd2) assume(!dataIn);
        if(falls >= 5'd3 && falls <= 5'd14) assume(dataIn == adcValue[4'(5'd14 - falls)]);
    end
end
`endif

always_ff @(posedge clk) if(!pastValid) assume(!resetN);

logic abortRise;
always_comb abortRise = scss && !lastScss && !validO;

always_comb begin
    if(pastValid) begin
        if(validO) begin
            assert(!lastValid);
            assert(scss && !lastScss);
            assert(rises == 5'd15 && falls == 5'd14);
            assert(csLowCnt == 16'(15*n));
            assert(nullBit == 1'b0);
            assert(dataOut == sreg);
        end
        if(abortRise) begin
            assert(rises == 5'd3 && falls == 5'd2);
            assert(nullBit == 1'b1);
            assert(csLowCnt == 16'(3*n));
        end
        if(!scss && rises == 5'd3 && nullBit) assert(csLowCnt == 16'(3*n - 1));
        if(!scss) begin
            assert(rises <= 5'd15 && falls <= 5'd14);
            assert(csLowCnt < 16'(15*n));
            if(riseNow) assert((rises == 5'd0) ? (csLowCnt == 16'(n - 2)) : (lvlCnt == 16'(half)));
            if(fallNow) assert(lvlCnt == 16'(n - half));
            if(rises == 5'd0 && !riseNow) assert(!sclk);
            if(rises != 5'd0 && !riseNow && !fallNow) assert(lvlCnt < (sclk ? 16'(n - half) : 16'(half)));
        end
        if(lastScss && !scss) assert(!sclk && !lastSclk);
        if(scss && sclk) assert(validO && !lastScss);
        if(scss && stHigh) assert(csHighCnt < 16'(n));
        if(havePrev && stHeld) assert(sinceValid <= 16'(16*n));
        if(validO && havePrev && stHeld) assert(sinceValid == 16'(16*n));
`ifdef ADCMODEL
        if(validO) assert(dataOut == adcValue);
        if(scss && !lastScss) assert(validO);
`endif
    end
end

logic [15:0] pos, e, ic, fc, phase;
always_comb begin
    ic = 16'(internalCounter);
    fc = 16'(fullCounter);
    pos = fc*16'(n) + ic;
    e = pos - 16'(half + 1);
    phase = (ic >= 16'(half + 2)) ? ic - 16'(half + 2) : ic + 16'(n - half - 2);
end

always_comb begin
    if(pastValid) begin
        assert(ic < 16'(n));
        assert(state <= 3'd5);
        assert(changeCount == (ic == 16'(half)));
        if(!lastScss) assert(csHighCnt == 16'd0);
        if(state != 3'd0) begin
            assert(pos >= 16'(half + 1) && e <= 16'(15*n));
            assert(state == ((e < 16'(n)) ? 3'd1 : (e < 16'(2*n)) ? 3'd2 : (e < 16'(3*n)) ? 3'd3 : (e < 16'(15*n)) ? 3'd4 : 3'd5));
            assert(!validO && !lastValid);
            assert(scss == (e == 16'd0));
            assert(lastScss == (e <= 16'd1));
            assert(sclk == ((state == 3'd5) || (fc >= 16'd1 && ic >= 16'(half))));
            assert(lastSclk == ((ic == 16'd0) ? fc >= 16'd2 : (fc >= 16'd1 && ic > 16'(half))));
            assert(csLowCnt == ((e == 16'd0) ? 16'd0 : e - 16'd1));
            assert(rises == ((fc == 16'd0) ? 5'd0 : 5'(fc) - 5'(ic <= 16'(half))));
            assert(falls == ((fc >= 16'd2) ? 5'(fc) - 5'd1 - 5'(ic == 16'd0) : 5'd0));
            if(fc >= 16'd2 || (fc >= 16'd1 && ic > 16'(half)))
                assert(lvlCnt == ((ic == 16'd0) ? 16'(n - half) : (ic <= 16'(half)) ? ic : ic - 16'(half)));
            if(fc >= 16'd2 && ic >= 16'd1) assert(sinceFall == ic);
            if(scss && stHigh) assert(csHighCnt == ic || csHighCnt == phase);
            if(havePrev && stHeld) assert(sinceValid == e + 16'(n - 1));
            if(state >= 3'd4) begin
                assert(nullBit == 1'b0);
                assert(12'((dataOut ^ sreg) << (5'd15 - rises)) == 12'd0);
`ifdef ADCMODEL
                assert(12'((sreg ^ 12'(adcValue >> (5'd15 - rises))) << (5'd15 - rises)) == 12'd0);
`endif
            end
        end
        else begin
            if(validO) begin
                assert(fc == 16'd15 && ic == 16'(half + 2) && sclk && lvlCnt == 16'd2);
`ifdef ADCMODEL
                assert(sreg == adcValue);
`endif
            end
            else if(!scss) begin
                assert(fc == 16'd3 && ic == 16'(half + 1) && sclk && lastSclk && lvlCnt == 16'd1);
                assert(lastScss == 1'b0 && csLowCnt == 16'(3*n - 1) && rises == 5'd3 && falls == 5'd2 && nullBit);
                assert(!lastValid);
            end
            else if(!lastScss) begin
                assert(fc == 16'd0 && ic == 16'(half + 2) && !sclk && !lastValid);
                assert(csLowCnt == 16'(3*n) && rises == 5'd3 && falls == 5'd2 && nullBit);
            end
            else begin
                assert(fc == 16'd0 && !sclk && csLowCnt == 16'd0 && rises == 5'd0 && falls == 5'd0);
                if(lastValid) assert(phase == 16'd1);
                if(scss && stHigh) assert((csHighCnt == ic && ic <= 16'(half)) || (csHighCnt == phase && phase >= 16'd1 && phase <= 16'(n - 2)));
                if(havePrev && stHeld) assert(sinceValid == phase && ic != 16'(half + 1) && ic != 16'(half + 2));
            end
        end
    end
end

always_comb begin
    if(pastValid && resetN) begin
        cover(validO);
        cover(validO && havePrev && stHeld);
`ifdef ADCMODEL
        cover(validO && dataOut == 12'hA5C);
`else
        cover(abortRise);
        cover(validO && dataOut == 12'h3C9);
`endif
    end
end

endmodule
