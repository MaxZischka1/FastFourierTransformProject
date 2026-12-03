//Scans the 8 displayed FFT bins onto the 8x8 LED matrix as bar heights.
module ledDriver #(parameter readDivCount = 16384, parameter N = 16)(
    input logic clk,
    input logic reset,
    input logic [7:0] magIn,
    input logic validI, //output from BinMag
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
        0: lowEdge = N/256;
        1: lowEdge = N/128;
        2: lowEdge = N/64;
        3: lowEdge = N/32;
        4: lowEdge = N/16;
        5: lowEdge = N/8;
        6: lowEdge = N/4;
        7: lowEdge = N*45/128;
        default: lowEdge = N/2;
    endcase
endfunction

logic [3:0] column;
always_comb begin
    column = 4'd8;
    for(int c = 0; c < 8; c++) if(int'(bin) >= lowEdge(c) && int'(bin) < lowEdge(c + 1)) column = 4'(c);
end

function automatic logic [3:0] levelOf(input logic [logN+13:0] energy);
    levelOf = '0;
    for(int k = 0; k < 8; k++) if(energy >= $bits(energy)'(1 << 2*k)) levelOf = 4'(k + 1);
endfunction

logic [logN+13:0] energy [8];
logic [3:0] held [8];

always_ff @(posedge clk) begin
    if(!reset) begin
        writeCounter <= '0;
        for(int i = 0; i < 8; i++) begin
            energy[i] <= '0;
            held[i] <= '0;
        end
    end
    else if(validI) begin
        writeCounter <= writeCounter + 1'b1;
        if(writeCounter == $bits(writeCounter)'(N - 1)) begin
            for(int i = 0; i < 8; i++) begin
                held[i] <= levelOf(energy[i]);
                energy[i] <= '0;
            end
        end
        else if(column != 4'd8) energy[column[2:0]] <= energy[column[2:0]] + $bits(energy[0])'(magIn * magIn);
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
            for(int c = 0; c < 8; c++) colOut[c] <= held[c] > 4'(readCounter); //driving grounding outputs through 3904 selecting which column.
            rowOut <= 8'd1 << readCounter;
        end
    end
end

endmodule
