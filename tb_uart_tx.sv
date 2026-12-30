`timescale 1ns/1ps

module tb_uart_tx;

    // 1. Parameters (keep CLK_FREQ / BAUD_RATE small for fast simulation)
    localparam int CLK_FREQ     = 1_000_000; // 1 MHz clock (1000 ns period)
    localparam int BAUD_RATE    = 100_000;   // 100 kBaud -> 10 clocks/bit
    localparam int CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;
    localparam time CLK_PERIOD  = 1_000_000_000 / CLK_FREQ; // 1000 ns
    localparam time BIT_TIME    = CLK_PERIOD * CLKS_PER_BIT;

    // 2. Signals connected to the DUT (Device Under Test)
    logic       clk;
    logic       rst_n;
    logic       tx_valid;
    logic [7:0] tx_data;
    logic       tx_ready;
    logic       tx_serial;

    // 3. Instantiate the DUT
    uart_tx #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_valid (tx_valid),
        .tx_data  (tx_data),
        .tx_ready (tx_ready),
        .tx_serial(tx_serial)
    );

    // 4. Clock generator (50% duty cycle)
    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // 5. Task: Drive one byte and verify the serial frame
    task automatic send_and_check(input logic [7:0] data_to_send);
        logic [7:0] received_byte;

        // Wait until TX is ready
        wait (tx_ready === 1'b1);
        @(posedge clk);

        // Drive valid + data for 1 clock cycle
        tx_data  <= data_to_send;
        tx_valid <= 1'b1;
        @(posedge clk);
        tx_valid <= 1'b0;

        // Wait for the falling edge of the START bit
        @(negedge tx_serial);

        // Move to the middle of the START bit to double-check it's low
        #(BIT_TIME / 2);
        if (tx_serial !== 1'b0) begin
            $error("[%0t] FAIL: Start bit was not low!", $time);
        end

        // Sample the 8 data bits (LSB first) in the center of each bit
        for (int i = 0; i < 8; i++) begin
            #(BIT_TIME);
            received_byte[i] = tx_serial;
        end

        // Move to the middle of the STOP bit and verify it's high
        #(BIT_TIME);
        if (tx_serial !== 1'b1) begin
            $error("[%0t] FAIL: Stop bit was not high!", $time);
        end

        // Compare transmitted vs. received byte
        if (received_byte === data_to_send) begin
            $display("[%0t] PASS: Sent 0x%02h | Received 0x%02h",
                     $time, data_to_send, received_byte);
        end else begin
            $error("[%0t] FAIL: Sent 0x%02h | Received 0x%02h",
                   $time, data_to_send, received_byte);
        end
    endtask

    // 6. Main test sequence
    initial begin
        // Optional: dump waveforms for GTKWave / simulator viewer
        $dumpfile("uart_tx.vcd");
        $dumpvars(0, tb_uart_tx);

        // Initialize inputs & assert reset
        rst_n    = 1'b0;
        tx_valid = 1'b0;
        tx_data  = 8'h00;

        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);

        // Check idle line is high
        if (tx_serial !== 1'b1)
            $error("FAIL: Line should idle high after reset!");

        // Run test vectors (edge cases + alternating patterns)
        send_and_check(8'h55); // 0101_0101 (alternating)
        send_and_check(8'hAA); // 1010_1010 (alternating inverted)
        send_and_check(8'h00); // all zeros
        send_and_check(8'hFF); // all ones
        send_and_check(8'hA3); // arbitrary asymmetric byte

        // Let the line sit idle briefly, then finish
        repeat (5) @(posedge clk);
        $display("Simulation complete.");
        $finish;
    end

endmodule