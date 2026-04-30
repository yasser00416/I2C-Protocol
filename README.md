# I2C-Protocol
I2C (Inter-Integrated Circuit) protocol, a two-wire serial interface (SDA and SCL) developed by Philips for communication between  ICs. It operates on a master/slave hierarchy where the master  controls the clock, addresses slaves, and initiates data transfers.
Key elements include: 
• Start/Stop conditions (SDA changes while SCL is high).  
• 7-bit slave addresses with an 8th bit for read/write.  
• Acknowledge (ACK) and Not Acknowledge (NACK) bits 
for feedback.  
• Data transfers in 8-bit bytes, MSB first, with SDA stable while 
SCL is high.  
• Command bytes to point to specific registers.  
• Combined read/write using a repeated start condition.  
The project included:  
▪ Describing the design using Verilog  
▪ Verifying the design by Verilog testbenches  
▪ Displaying the output waveforms on ModelSim tool to 
check functionality 
