//Scans the 8 displayed FFT bins onto the 8x8 LED matrix as bar heights.
module ledDriver #(parameter readDivCount = 2048, parameter N = 16, parameter decayDiv = 1048576, parameter stepsPerLed = 2)(
    input logic clk,
    input logic reset,
    input logic [7:0] magIn,
    input logic validI, //output from BinMag
    input logic [4:0] floorLevel,
    output logic [7:0] colOut,
    output logic [7:0] rowOut
);

localparam int logN = $clog2(N);
logic [logN-1:0] writeCounter;

logic [logN-1:0] bin;
always_comb for(int i = 0; i < logN; i++) bin[i] = writeCounter[logN-1-i];

function automatic int lowEdge(input int column);
    if(N < 512) lowEdge = column*N/16 + 1;
    else case(column)
        0: lowEdge = N*64/1024;
        1: lowEdge = N*78/1024;
        2: lowEdge = N*96/1024;
        3: lowEdge = N*117/1024;
        4: lowEdge = N*143/1024;
        5: lowEdge = N*175/1024;
        6: lowEdge = N*214/1024;
        7: lowEdge = N*262/1024;
        default: lowEdge = N*320/1024;
    endcase
endfunction

logic [3:0] column;
always_comb begin
    column = 4'd8;
    for(int c = 0; c < 8; c++) if(int'(bin) >= lowEdge(c) && int'(bin) < lowEdge(c + 1)) column = 4'(c);
end

logic [7:0] binPeak [8];
logic [7:0] target [8];
logic [7:0] shown [8];
logic [3:0] led [8];

localparam int decayWidth = $clog2(decayDiv);
logic [decayWidth-1:0] decayCounter;
logic decayTick;
assign decayTick = decayCounter == decayWidth'(decayDiv - 1);

function automatic logic [3:0] ledsOf(input logic [7:0] level, input logic [4:0] floor);
    int steps;
    steps = level <= 8'(floor) ? 0 : (int'(level) - int'(floor) + stepsPerLed - 1) / stepsPerLed;
    ledsOf = 4'(steps > 8 ? 8 : steps);
endfunction

always_comb for(int i = 0; i < 8; i++) led[i] = ledsOf(shown[i], floorLevel);

always_ff @(posedge clk) begin
    if(!reset) begin
        decayCounter <= '0;
    end
    else begin
        decayCounter <= decayTick ? '0 : decayCounter + 1'b1;
    end
end

always_ff @(posedge clk) begin
    if(!reset) begin
        writeCounter <= '0;
        for(int i = 0; i < 8; i++) begin
            binPeak[i] <= '0;
            target[i] <= '0;
            shown[i] <= '0;
        end
    end
    else begin
        for(int i = 0; i < 8; i++) begin
            if(decayTick && shown[i] > target[i]) shown[i] <= shown[i] - target[i] > 8'd1 + (shown[i] >> 2) ? shown[i] - 8'd1 - (shown[i] >> 2) : target[i];
        end
        if(validI) begin
            writeCounter <= writeCounter + 1'b1;
            if(writeCounter == $bits(writeCounter)'(N - 1)) begin
                for(int i = 0; i < 8; i++) begin
                    target[i] <= binPeak[i];
                    if(binPeak[i] > shown[i]) shown[i] <= binPeak[i];
                    binPeak[i] <= '0;
                end
            end
            else if(column != 4'd8 && magIn > binPeak[column[2:0]]) binPeak[column[2:0]] <= magIn;
        end
    end
end

localparam int divCountWidth = $clog2(readDivCount);
logic [divCountWidth-1 : 0] divCounter;
logic [2:0] readCounter;

always_ff @(posedge clk) begin
    if(!reset) begin
        divCounter <= '0;
        readCounter <= '0;
        colOut <= 8'd0;
        rowOut <= 8'd0;
    end
    else begin
        if(divCounter == divCountWidth'(readDivCount - 1)) begin
            divCounter <= '0;
            readCounter <= readCounter + 1'b1;
        end
        else divCounter <= divCounter + 1'b1;

        if(divCounter < divCountWidth'(readDivCount/16 + 1)) begin
            colOut <= 8'd0;
            rowOut <= 8'd0;
        end
        else begin
            for(int c = 0; c < 8; c++) colOut[c] <= led[c] > 4'(readCounter); //driving grounding outputs through 3904 selecting which column.
            rowOut <= 8'd1 << readCounter;
        end
    end
end

endmodule
