`timescale 1ns / 1ps

module tb_i2s;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg [7:0] offset = 8'h00;
    reg read_enable = 1'b0;
    reg write_enable = 1'b0;
    reg [31:0] write_data = 32'b0;
    wire [31:0] read_data;
    wire status_ready = read_data[0];
    wire bck;
    wire lrck;
    wire din;

    reg [1:0] frame_number = 0;
    wire [63:0] phase = (frame_number != 0) ? "FRAMES  " :
                        dut.playback_enable ? "SILENCE " : "IDLE    ";
    reg [3:0] bit_number = 0;
    reg left_msb = 1'b0;
    reg right_msb = 1'b0;
    reg [15:0] left_word = 16'b0;
    reg [15:0] right_word = 16'b0;
    reg [15:0] channel_bits = 16'b0;
    reg [31:0] expected_frame;
    integer next_frame;
    integer frame;
    integer serial_bit;

    // Approximate the 49.156 MHz SoC clock to the nearest picosecond per half-period.
    always #10.172 clk = ~clk;

    I2S dut (
        .i_clk(clk),
        .i_rst(rst),
        .i_offset(offset),
        .i_re(read_enable),
        .i_we(write_enable),
        .i_wdata(write_data),
        .o_rdata(read_data),
        .o_bck(bck),
        .o_lrck(lrck),
        .o_din(din)
    );

    initial begin
        @(posedge clk);
        #1;
        rst = 0;

        // Keep playback off with an explicit write to CONTROL.
        offset = 8'h08;
        write_data = 32'h0000_0000;
        write_enable = 1;
        @(posedge clk);
        #1;
        write_enable = 0;

        // Leave four idle edges between the CONTROL writes, about 100 ns apart.
        repeat (4) begin
            @(posedge clk);
            #1;
            if ({bck, lrck, din} !== 3'b010)
                $fatal(1, "Expected BCK=0, WCLK=1 and DIN=0 while off");
        end

        // Turn playback on with no frames queued.
        offset = 8'h08;
        write_data = 32'h0000_0001;
        write_enable = 1;
        @(posedge clk);
        #1;
        write_enable = 0;

        // STATUS is ready even though playback is already enabled.
        offset = 8'h04;
        read_enable = 1;
        @(posedge clk);
        #1;
        if (status_ready !== 1'b1)
            $fatal(1, "Expected STATUS ready with an empty slot");
        read_enable = 0;

        // Let the left channel send silence. Queue frame 1 when WCLK
        // announces the right channel of the same silent frame.
        @(posedge lrck);
        #1;
        offset = 8'h00;
        write_data = 32'h1111_1111;
        write_enable = 1;
        @(posedge clk);
        #1;
        write_enable = 0;

        for (next_frame = 2; next_frame <= 3; next_frame = next_frame + 1) begin
            // Read STATUS at 0x10000304. Bit 0 is high when the waiting slot is free.
            offset = 8'h04;
            read_enable = 1;
            @(posedge clk);
            #1;
            if (status_ready !== 1'b0)
                $fatal(1, "The waiting slot should be full before frame %0d", next_frame);

            while (status_ready !== 1'b1) begin
                @(posedge clk);
                #1;
            end
            read_enable = 0;

            // Wait two BCK edges so the previous frame is visibly transmitting.
            repeat (2) @(posedge bck);
            #1;
            if (frame_number != next_frame - 1)
                $fatal(1, "Frame %0d was not queued during the previous frame", next_frame);

            // Write the next word to TX_DATA at 0x10000300.
            offset = 8'h00;
            if (next_frame == 2)
                write_data = 32'h2222_2222;
            else
                write_data = 32'h3333_CCCC;
            write_enable = 1;
            @(posedge clk);
            #1;
            write_enable = 0;
        end
    end

    initial begin
        // LRCK changes one bit before the new channel's MSB.
        // On startup, skip the first rising BCK edge after LRCK goes low.
        @(negedge lrck);
        @(posedge bck);

        for (frame = 0; frame <= 3; frame = frame + 1) begin
            for (serial_bit = 0; serial_bit < 32; serial_bit = serial_bit + 1) begin
                @(posedge bck);
                frame_number = frame;
                bit_number = 15 - (serial_bit % 16);
                left_msb = serial_bit == 0;
                right_msb = serial_bit == 16;
                // Rebuild each channel from DIN, starting again at its MSB.
                if (left_msb || right_msb)
                    channel_bits = {15'b0, din};
                else
                    channel_bits = {channel_bits[14:0], din};

                // LRCK switches on the LSB of the channel still being sent.
                if (lrck !== (serial_bit >= 15 && serial_bit < 31))
                    $fatal(1, "Frame %0d, serial bit %0d: wrong LRCK", frame, serial_bit);

                if (serial_bit == 15)
                    left_word = channel_bits;
                if (serial_bit == 31)
                    right_word = channel_bits;
            end

            case (frame)
                0: expected_frame = 32'h0000_0000;
                1: expected_frame = 32'h1111_1111;
                2: expected_frame = 32'h2222_2222;
                3: expected_frame = 32'h3333_CCCC;
            endcase

            if ({left_word, right_word} !== expected_frame)
                $fatal(1, "Frame %0d: expected %h, received %h", frame, expected_frame, {left_word, right_word});
            if (frame == 0)
                $display("Empty playback: left = %h, right = %h", left_word, right_word);
            else
                $display("Frame %0d: left = %h, right = %h", frame, left_word, right_word);
        end

        $display("PASS: I2S idle, empty playback, three frames, STATUS polling and one-bit LRCK delay");
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "Timed out waiting for the I2S frames");
    end

endmodule
