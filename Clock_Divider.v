module Clock_Divider (
    input wire clk,
    input wire rst,
    input wire clk_En, // for toggleging SCL
    output reg SCL,
);
    reg [9:0] clk_counter;
    parameter divider_value = 1000; // If we use clk with 400MHz it will divided by 1000 to be SCL=400KHz.

always @(posedge clk or negedge rst) 
begin
    if (!rst) 
    begin
        clk_counter <= 1'b0;
        SCL         <= 1'b1;
    end    
    else if (clk_En) 
    begin
        clk_counter <= clk_counter+1;
        if (clk_counter == (divider_value/2)-1) 
            begin
                clk_counter <= clk_counter + 1;
                SCL <= ~SCL;
            end
        else if (clk_counter == divider_value-1) 
            begin
                clk_counter <= 1'b0;
                SCL <= ~SCL;
            end
        else 
            begin
                clk_counter <= clk_counter + 1;
            end    
    end
    else
    begin
        clk_counter <= 1'b0;
        SCL         <= 1'b1;
    end
end

endmodule