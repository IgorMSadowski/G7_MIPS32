`timescale 1ns / 1ps

// Exercise the interrupt controller directly. The testbench supplies the CPU's ACK and return.
module tb_irq_soc;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg [3:0] events = 4'b0000;
    reg irq_ack = 1'b0;
    reg irq_return = 1'b0;
    reg [31:0] return_pc = 32'h0000003C;

    reg [7:0] offset = 8'h00;
    reg read_enable = 1'b0;
    reg write_enable = 1'b0;
    reg [31:0] write_data = 32'b0;
    wire [31:0] read_data;

    wire irq_request;
    wire [31:0] irq_vector;

    integer checks = 0;
    integer errors = 0;

    // 50 MHz SoC clock.
    always #10 clk = ~clk;

    interrupt_controller dut (
        .i_clk(clk),
        .i_rst(rst),
        .i_events(events),
        .i_irq_ack(irq_ack),
        .i_irq_return(irq_return),
        .i_return_pc(return_pc),
        .i_offset(offset),
        .i_re(read_enable),
        .i_we(write_enable),
        .i_wdata(write_data),
        .o_irq_request(irq_request),
        .o_irq_vector(irq_vector),
        .o_rdata(read_data)
    );

    task test_irq(input condition, input [511:0] description);
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s", description);
            end
        end
    endtask

    initial begin
        // Reset clears the controller.
        @(posedge clk);
        #1;
        test_irq(!irq_request && !dut.global_enable && dut.pending == 4'b0000, "reset clears request, global enable and pending");
        rst = 1'b0;

        // ENABLE at offset 0x00. Bit 4 enables delivery and bit 3 enables IRQ3.
        write_enable = 1'b1;
        write_data = 32'h00000018;
        @(posedge clk);
        #1;
        write_enable = 1'b0;
        test_irq(dut.global_enable && dut.source_enable == 4'b1000,"ENABLE write enables IRQ3");

        // Send an IRQ3 event for one clock cycle.
        events = 4'b1000;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(dut.pending == 4'b1000 && irq_request && irq_vector == 32'h00000010,"IRQ3 becomes pending and requests vector 0x10");

        // Simulate the CPU accepting the request.
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        test_irq(!irq_request && !dut.global_enable && dut.pending == 4'b0000,"ACK clears IRQ3 pending and masks IRQ delivery");

        // Simulate the ISR reading the return address supplied by the CPU.
        offset = 8'h08;
        read_enable = 1'b1;
        @(posedge clk);
        #1;
        read_enable = 1'b0;
        test_irq(read_data == 32'h0000003C, "RETURN_PC read gives 0x3C");

        // Simulate the CPU completing the return from the ISR.
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;
        test_irq(dut.global_enable && dut.source_enable == 4'b1000 && !irq_request,"return re-enables delivery and preserves the source mask");

        // Enable all four sources. IRQ3 was checked above.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h0000001F;
        @(posedge clk);
        #1;
        write_enable = 1'b0;

        // A single pulse on IRQ0 selects the first vector.
        events = 4'b0001;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000004, "IRQ0 requests vector 0x04");
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;

        // A single pulse on IRQ1 selects the second vector.
        events = 4'b0010;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000008, "IRQ1 requests vector 0x08");
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;

        // A single pulse on IRQ2 selects the third vector.
        events = 4'b0100;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h0000000C, "IRQ2 requests vector 0x0C");
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;

        // IRQ1 wins when IRQ1 and IRQ3 arrive together. IRQ3 waits for return.
        events = 4'b1010;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000008, "IRQ1 has priority over IRQ3");
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        test_irq(dut.pending == 4'b1000 && !irq_request, "ACK leaves only IRQ3 pending and blocks delivery");
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;
        test_irq(irq_request && irq_vector == 32'h00000010, "pending IRQ3 is delivered after return");
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;

        // Leave global enable on but mask IRQ2. Its event must still be readable.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h0000001B;
        @(posedge clk);
        #1;
        write_enable = 1'b0;
        events = 4'b0100;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(!irq_request, "a masked IRQ2 cannot request service");

        offset = 8'h04;
        read_enable = 1'b1;
        @(posedge clk);
        #1;
        read_enable = 1'b0;
        test_irq(read_data == 32'h00000004, "PENDING records the masked IRQ2 event");

        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h00000004;
        @(posedge clk);
        #1;
        write_enable = 1'b0;
        @(posedge clk);
        #1;
        test_irq(!irq_request && dut.pending == 4'b0100, "global disable blocks the now enabled IRQ2");

        write_enable = 1'b1;
        write_data = 32'h00000014;
        @(posedge clk);
        #1;
        write_enable = 1'b0;
        @(posedge clk);
        #1;
        test_irq(irq_request && irq_vector == 32'h0000000C, "enabling delivery releases the pending IRQ2");

        // A second IRQ2 pulse arrives on the same rising edge as ACK.
        irq_ack = 1'b1;
        events = 4'b0100;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        events = 4'b0000;
        test_irq(dut.pending == 4'b0100 && !irq_request, "ACK preserves the new IRQ2 event");
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;
        test_irq(irq_request && irq_vector == 32'h0000000C, "the second IRQ2 event is delivered after return");

        @(posedge clk);
        #1;
        if (errors == 0)
            $display("PASS: %0d interrupt-controller checks", checks);
        else
            $display("FAIL: %0d errors out of %0d IRQ checks", errors, checks);
        $finish;
    end
endmodule
