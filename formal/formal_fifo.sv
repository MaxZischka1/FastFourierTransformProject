module formal_fifo #(
    parameter width = 12,
    parameter depth = 16,
    parameter spaced = 0
)(
    input logic clock,
    input logic clr,
    input logic write,
    input logic [width-1:0] dataIn,
    input logic pick
);

localparam addr = $clog2(depth);

logic [width-1:0] dataOut;
logic valid;

fifo #(.width(width), .depth(depth)) dut(.clock(clock), .clr(clr), .write(write),
    .dataIn(dataIn), .dataOut(dataOut), .valid(valid));

logic [addr:0] dutWritePtr, dutReadPtr, dutBurstCount;
logic dutBursting;
logic [depth-1:0][width-1:0] dutMem;

logic pastValid = 1'b0;
always_ff @(posedge clock) pastValid <= 1'b1;

always_comb if(!pastValid) assume(clr);

logic [addr:0] occupancy;
logic accept;
assign accept = write && (occupancy != ($bits(occupancy))'(depth));

always_ff @(posedge clock) begin
    if(clr) occupancy <= '0;
    else occupancy <= occupancy + ($bits(occupancy))'(accept) - ($bits(occupancy))'(valid);
end

logic [addr:0] runLen;
always_ff @(posedge clock) begin
    if(clr) runLen <= '0;
    else runLen <= valid ? runLen + 1'b1 : '0;
end

logic [3:0] frames;
always_ff @(posedge clock) begin
    if(clr) frames <= '0;
    else if(valid && runLen == ($bits(runLen))'(depth - 1) && frames != 4'hF) frames <= frames + 1'b1;
end

logic tracking;
logic [addr:0] ahead;
logic [width-1:0] trackedData;
always_ff @(posedge clock) begin
    if(clr) tracking <= 1'b0;
    else if(!tracking) begin
        if(accept && pick) begin
            tracking <= 1'b1;
            trackedData <= dataIn;
            ahead <= occupancy - ($bits(occupancy))'(valid);
        end
    end
    else if(valid) begin
        if(ahead == '0) tracking <= 1'b0;
        else ahead <= ahead - 1'b1;
    end
end

logic [1:0] sinceWrite;
always_ff @(posedge clock) begin
    if(clr) sinceWrite <= 2'd3;
    else if(write) sinceWrite <= '0;
    else if(sinceWrite != 2'd3) sinceWrite <= sinceWrite + 1'b1;
end

always_comb begin
    if(spaced && pastValid && write) assume(sinceWrite >= 2'd2);
end

always_comb begin
    if(pastValid && !clr) begin
        assert(occupancy <= ($bits(occupancy))'(depth));
        if(valid) assert(runLen < ($bits(runLen))'(depth));
        if(valid) assert(occupancy >= ($bits(occupancy))'(depth) - ($bits(occupancy))'(runLen));
        if(valid && runLen != '0) assert(occupancy < ($bits(occupancy))'(depth));
        if(tracking && valid && ahead == '0) assert(dataOut == trackedData);
        if(tracking) assert(ahead < occupancy);
        if(spaced) assert(!(write && !accept));
        assert(dutWritePtr - dutReadPtr == occupancy);
        assert(dutBursting == valid);
        assert(dutBurstCount == (valid ? ($bits(runLen))'(depth) - runLen : '0));
        if(tracking) assert(dutMem[addr'(dutReadPtr + ahead)] == trackedData);
    end
end

always_ff @(posedge clock) begin
    if(pastValid && $past(pastValid) && !clr && !$past(clr)) begin
        if($past(valid) && !valid) assert($past(runLen) == ($bits(runLen))'(depth - 1));
        if(!$past(valid) && valid) assert($past(occupancy) == ($bits(occupancy))'(depth));
        if(!$past(valid) && $past(occupancy) == ($bits(occupancy))'(depth)) assert(valid);
        if($past(write) && !$past(accept)) assert(valid ? runLen == '0 || runLen == ($bits(runLen))'(1) : 1'b0);
    end
end

always_comb begin
    if(pastValid && !clr) begin
        cover(frames == 4'd1 && !valid);
        cover(frames == 4'd2 && !valid);
        cover(tracking && valid && ahead == '0 && runLen == ($bits(runLen))'(depth - 1));
    end
end

logic [2:0] gapLen;
always_ff @(posedge clock) begin
    if(clr) gapLen <= '0;
    else if(valid) gapLen <= '0;
    else if(gapLen != 3'd7) gapLen <= gapLen + 1'b1;
end

always_comb begin
    if(pastValid && !clr && frames != '0 && valid && runLen == '0) assert(gapLen >= 3'd2);
end

if(!spaced) begin : unspacedCovers
    always_comb begin
        if(pastValid && !clr) begin
            cover(write && !accept && valid);
            cover(write && !accept && !valid);
            if(frames == 4'd1 && valid && runLen == '0) cover(gapLen == 3'd2);
        end
    end
end

endmodule
