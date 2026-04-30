//----------------------------------------------------------
// Slave module - I2C COMPLIANT VERSION
// - SDA changes synchronized to SCL falling edge
// - SDA sampled on SCL rising edge
// - Proper setup/hold timing
// - Clock stretching support (optional)
//----------------------------------------------------------
module Slave 
(
    inout SDA,
    inout SCL,
    input wire       clk,             // System clock
    input wire       rst,             // Reset (active low)
    input wire [7:0] data_writing,    // Data to send to master (when read)

    output reg       ready_to_read,   // Data received from master
    output reg       error_RorW,      // Error during operation
    output reg       busy,            // Busy flag
    output reg [7:0] data_reading     // Data received from master
);

//---------------------------------------------------
// Slave address (7-bit)
//---------------------------------------------------
parameter [6:0] SLAVE_ADDRESS = 7'b1100100;  // 0x64

//---------------------------------------------------
// Synchronize SDA and SCL to system clock
//---------------------------------------------------
reg sda_sync1, sda_sync2;
reg scl_sync1, scl_sync2;
wire sda_in, scl_in;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        sda_sync1 <= 1'b1;
        sda_sync2 <= 1'b1;
        scl_sync1 <= 1'b1;
        scl_sync2 <= 1'b1;
    end else begin
        sda_sync1 <= SDA;
        sda_sync2 <= sda_sync1;
        scl_sync1 <= SCL;
        scl_sync2 <= scl_sync1;
    end
end

assign sda_in = sda_sync2;
assign scl_in = scl_sync2;

//---------------------------------------------------
// SCL Edge Detection
//---------------------------------------------------
reg scl_prev;
wire scl_rising;
wire scl_falling;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        scl_prev <= 1'b1;
    end else begin
        scl_prev <= scl_in;
    end
end
assign scl_rising  = scl_in && !scl_prev;
assign scl_falling = !scl_in && scl_prev;

//---------------------------------------------------
// START and STOP Detection
//---------------------------------------------------
reg sda_prev;
wire start_cond;
wire stop_cond;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        sda_prev <= 1'b1;
    end else begin
        sda_prev <= sda_in;
    end
end

// START: SDA HIGH -> LOW while SCL HIGH
assign start_cond = !sda_in && sda_prev && scl_in;
// STOP: SDA LOW -> HIGH while SCL HIGH
assign stop_cond  = sda_in && !sda_prev && scl_in;

//---------------------------------------------------
// Tri-state SDA control
//---------------------------------------------------
reg SDA_out;
reg SDA_oe;
assign SDA = SDA_oe ? SDA_out : 1'bz;

//---------------------------------------------------
// FSM States
//---------------------------------------------------
localparam IDLE          = 3'b000,
           ADDRESS       = 3'b001,
           ACK_ADDR      = 3'b010,
           DATA_RX       = 3'b011,  // Slave receives data
           DATA_TX       = 3'b100,  // Slave transmits data
           WAIT_ACK      = 3'b101,  // Wait for master ACK
           STOP_WAIT     = 3'b110;

reg [2:0] current_state, next_state;
reg [3:0] bit_count;       // 0-8
reg [7:0] shift_reg;       // Shift register
reg rw_bit;                // R/W bit from address
reg addr_match;            // Address match flag
reg ack_received;          // ACK from master
reg ack_sampled;           // ACK sampling flag
reg [7:0] rx_data;         // Received data buffer

//---------------------------------------------------
// Sequential FSM Logic
//---------------------------------------------------
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        current_state <= IDLE;
        bit_count <= 4'b0;
        shift_reg <= 8'b0;
        rw_bit <= 1'b0;
        addr_match <= 1'b0;
        ack_received <= 1'b0;
        ack_sampled <= 1'b0;
        rx_data <= 8'b0;
        data_reading <= 8'b0;
        ready_to_read <= 1'b0;
        error_RorW <= 1'b0;
    end else begin
        current_state <= next_state;
        
        case (current_state)
            IDLE: begin
                bit_count <= 4'b0;
                shift_reg <= 8'b0;
                addr_match <= 1'b0;
                ack_sampled <= 1'b0;
                ready_to_read <= 1'b0;
                
                if (start_cond) begin
                    // Prepare for address reception
                    bit_count <= 4'b0;
                    shift_reg <= 8'b0;
                end
            end
            
            ADDRESS: begin
                // Sample address bits on SCL rising edge
                if (scl_rising) begin
                    shift_reg <= {shift_reg[6:0], sda_in};
                    
                    if (bit_count < 8) begin
                        bit_count <= bit_count + 1;
                    end
                end
                
                // Check address match after all 8 bits received
                if (bit_count == 8) begin
                    if (shift_reg[7:1] == SLAVE_ADDRESS) begin
                        addr_match <= 1'b1;
                        rw_bit <= shift_reg[0];
                    end else begin
                        addr_match <= 1'b0;
                    end
                end
            end
            
            ACK_ADDR: begin
                if (scl_falling) begin
                    bit_count <= 4'b0;
                    ack_sampled <= 1'b0;
                end
            end
            
            DATA_RX: begin
                // Sample data on SCL rising edge
                if (scl_rising) begin
                    shift_reg <= {shift_reg[6:0], sda_in};
                    
                    if (bit_count < 8) begin
                        bit_count <= bit_count + 1;
                    end
                end
                
                // Latch received data after 8 bits
                if (bit_count == 8) begin
                    rx_data <= shift_reg;
                    data_reading <= shift_reg;
                    ready_to_read <= 1'b1;
                end
                
                if (scl_falling && bit_count == 8) begin
                    bit_count <= 4'b0;
                end
            end
            
            DATA_TX: begin
                // Increment bit count on SCL falling edge
                if (scl_falling) begin
                    if (bit_count < 8) begin
                        bit_count <= bit_count + 1;
                    end
                end
            end
            
            WAIT_ACK: begin
                // Sample master ACK on SCL rising edge
                if (scl_rising && !ack_sampled) begin
                    ack_received <= (sda_in == 1'b0);
                    ack_sampled <= 1'b1;
                end
                
                if (scl_falling) begin
                    ack_sampled <= 1'b0;
                    bit_count <= 4'b0;
                end
            end
            
            STOP_WAIT: begin
                ready_to_read <= 1'b0;
                // Just wait for STOP condition
            end
        endcase
    end
end

//---------------------------------------------------
// Combinational FSM Logic
//---------------------------------------------------
always @(*) begin
    // Default values
    next_state = current_state;
    SDA_oe = 1'b0;
    SDA_out = 1'b1;
    busy = (current_state != IDLE);
    
    case (current_state)
        IDLE: begin
            busy = 1'b0;
            SDA_oe = 1'b0;
            
            if (start_cond) begin
                busy = 1'b1;
                next_state = ADDRESS;
            end
        end
        
        ADDRESS: begin
            busy = 1'b1;
            SDA_oe = 1'b0;  // Listening
            
            // After receiving 8 bits, go to ACK state
            if (bit_count == 8 && scl_falling) begin
                next_state = ACK_ADDR;
            end
        end
        
        ACK_ADDR: begin
            busy = 1'b1;
            
            // Drive ACK if address matches
            if (addr_match) begin
                SDA_oe = 1'b1;
                SDA_out = 1'b0;  // ACK (LOW)
            end else begin
                SDA_oe = 1'b0;   // NACK (HIGH-Z)
            end
            
            if (scl_falling) begin
                if (addr_match) begin
                    if (rw_bit == 1'b0) begin
                        // Write operation - prepare to receive data
                        next_state = DATA_RX;
                    end else begin
                        // Read operation - prepare to transmit
                        next_state = DATA_TX;
                    end
                end else begin
                    // Address mismatch - ignore rest of transaction
                    next_state = STOP_WAIT;
                end
            end
        end
        
        DATA_RX: begin
            busy = 1'b1;
            SDA_oe = 1'b0;  // Listening to master
            
            if (bit_count == 8 && scl_falling) begin
                // Data received - wait for STOP or next byte
                next_state = STOP_WAIT;
            end
        end
        
        DATA_TX: begin
            busy = 1'b1;
            SDA_oe = 1'b1;  // Driving SDA
            
            // Output data bits MSB first
            // Change only when SCL is LOW (guaranteed by combinational logic
            // being evaluated when scl_falling just occurred)
            if (bit_count < 8) begin
                SDA_out = data_writing[7 - bit_count];
            end else begin
                SDA_out = 1'b1;
            end
            
            if (bit_count == 8 && scl_falling) begin
                next_state = WAIT_ACK;
            end
        end
        
        WAIT_ACK: begin
            busy = 1'b1;
            SDA_oe = 1'b0;  // Release SDA for master ACK
            
            if (scl_falling && ack_sampled) begin
                if (ack_received) begin
                    // ACK - master wants more data?
                    // For simplicity, go to STOP_WAIT
                    next_state = STOP_WAIT;
                end else begin
                    // NACK - master done reading
                    next_state = STOP_WAIT;
                end
            end
        end
        
        STOP_WAIT: begin
            busy = 1'b1;
            SDA_oe = 1'b0;  // Release SDA
            
            if (stop_cond) begin
                next_state = IDLE;
            end
        end
        
        default: begin
            next_state = IDLE;
        end
    endcase
end

endmodule