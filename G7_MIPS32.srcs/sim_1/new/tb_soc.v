`timescale 1ns / 1ps

// Run soc_test.mem and check the program's writes to RAM byte address 0x000003F8.
module tb_soc;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg btn3 = 1'b0;
    reg [31:0] checkpoint = 0;
    reg [31:0] expected_checkpoint = 1;
    reg [159:0] step;
    integer errors = 0;

    // 125 MHz at the board input. The Clock Wizard generates the SoC clock.
    always #4 clk = ~clk;

    soc dut (
        .i_clk(clk),
        .i_rst(rst),

        .i_sw(2'b00),
        .i_btn1(1'b0),
        .i_btn3(btn3),

        .o_led(),
        .o_i2s_bck(),
        .o_i2s_lrck(),
        .o_i2s_din()
    );

    always @(*) begin
        case (checkpoint)
            0: step = "STARTUP             ";
            1: step = "ARITHMETIC PASSED   ";
            2: step = "SHIFTS PASSED       ";
            3: step = "RAM PASSED          ";
            4: step = "BRANCHES PASSED     ";
            5: step = "JUMPS PASSED        ";
            6: step = "IRQ3 READY          ";
            7: step = "IRQ3 ISR REACHED    ";
            8: step = "PASS                ";
            9: step = "FAIL                ";
            default: step = "UNEXPECTED          ";
        endcase
    end

    // RAM Write is already qualified by the decoder. Word index 0xFE is byte address 0x3F8.
    always @(posedge dut.soc_clk) begin
        if (!rst && dut.ram_write === 1'b1 && dut._alu_out[9:2] === 8'hFE) begin
            checkpoint = dut._wdata;
            if (checkpoint !== expected_checkpoint) begin
                $display("FAIL: RAM checkpoint = %h, expected %h", checkpoint, expected_checkpoint);
                errors = errors + 1;
                $finish;
            end
            expected_checkpoint = expected_checkpoint + 1;
        end
    end

    initial begin
        // Keep board reset active through the FPGA's global startup reset.
        repeat (25) @(posedge clk);
        #1;
        rst = 1'b0;

        // Press BTN3 once after the program enables IRQ3.
        wait (checkpoint === 32'd6);
        #40;
        btn3 = 1'b1;
        #100;
        btn3 = 1'b0;

        // The ISR writes 7. The main program writes 8 after JR $k1.
        wait (checkpoint === 32'd8);
        #40;
        $display("PASS: SoC program completed all eight RAM checkpoints");
        $finish;
    end

    initial begin
        #20000;
        $display("FAIL: SoC program timed out at RAM checkpoint %h", checkpoint);
        errors = errors + 1;
        $finish;
    end
endmodule

// soc_test.asm listing
// Each row shows the byte PC, the word in soc_test.mem and what the instruction checks.
// Progress is written to RAM at 0x000003F8. Values 1 to 5 cover the CPU tests.
// Value 6 means the CPU is ready for BTN3. Value 7 means the ISR ran.
// Value 8 means the main program resumed after JR $k1. Value 9 means a check failed.
// The ISR leaves IRQ delivery disabled until return and uses $t1 to tell the wait loop it ran.
//
// PC          HEX         Instruction                              Explanation
// 0x00000000  0x08000005  j    main                                Reset skips the vector table / target 0x00000014
// 0x00000004  0x00000000  nop                                      Unused IRQ0 vector
// 0x00000008  0x00000000  nop                                      Unused IRQ1 vector
// 0x0000000C  0x00000000  nop                                      Unused IRQ2 vector
// 0x00000010  0x08000079  j    irq3_isr                            IRQ3 vector / target 0x000001E4
//
// main: (0x00000014)
// Arithmetic and logic
// 0x00000014  0x20080005  addi $t0, $zero, 5                       t0 = 5
// 0x00000018  0x20090003  addi $t1, $zero, 3                       t1 = 3
// 0x0000001C  0x01095020  add  $t2, $t0, $t1                       t2 = 8
// 0x00000020  0x20090008  addi $t1, $zero, 8                       expected ADD result
// 0x00000024  0x1549007D  bne  $t2, $t1, fail                      ADD result must be 8 / target 0x0000021C, displacement +125 word(s)
// 0x00000028  0x01095022  sub  $t2, $t0, $t1                       t2 = 5 - 8 = -3
// 0x0000002C  0x2009FFFD  addi $t1, $zero, -3                      expected SUB result
// 0x00000030  0x1549007A  bne  $t2, $t1, fail                      SUB result must be -3 / target 0x0000021C, displacement +122 word(s)
//
// 0x00000034  0x20090003  addi $t1, $zero, 3                       restore the second logic operand
// 0x00000038  0x01095024  and  $t2, $t0, $t1                       5 AND 3 = 1
// 0x0000003C  0x20090001  addi $t1, $zero, 1                       expected AND result
// 0x00000040  0x15490076  bne  $t2, $t1, fail                      AND result must be 1 / target 0x0000021C, displacement +118 word(s)
// 0x00000044  0x20090003  addi $t1, $zero, 3                       restore the second logic operand
// 0x00000048  0x01095025  or   $t2, $t0, $t1                       5 OR 3 = 7
// 0x0000004C  0x20090007  addi $t1, $zero, 7                       expected OR result
// 0x00000050  0x15490072  bne  $t2, $t1, fail                      OR result must be 7 / target 0x0000021C, displacement +114 word(s)
// 0x00000054  0x20090003  addi $t1, $zero, 3                       restore the second logic operand
// 0x00000058  0x01095026  xor  $t2, $t0, $t1                       5 XOR 3 = 6
// 0x0000005C  0x20090006  addi $t1, $zero, 6                       expected XOR result
// 0x00000060  0x1549006E  bne  $t2, $t1, fail                      XOR result must be 6 / target 0x0000021C, displacement +110 word(s)
//
// 0x00000064  0x2009FFFF  addi $t1, $zero, -1                      signed negative operand
// 0x00000068  0x0128502A  slt  $t2, $t1, $t0                       -1 < 5 gives 1
// 0x0000006C  0x20080001  addi $t0, $zero, 1                       expected true result
// 0x00000070  0x1548006A  bne  $t2, $t0, fail                      signed comparison must be true / target 0x0000021C, displacement +106 word(s)
// 0x00000074  0x0109502A  slt  $t2, $t0, $t1                       1 < -1 gives 0
// 0x00000078  0x15400068  bne  $t2, $zero, fail                    reversed comparison must be false / target 0x0000021C, displacement +104 word(s)
// 0x0000007C  0x20090000  addi $t1, $zero, 0                       save a zero before testing register zero
// 0x00000080  0x20000009  addi $zero, $zero, 9                     attempt to write the zero register
// 0x00000084  0x14090065  bne  $zero, $t1, fail                    register zero must still read zero / target 0x0000021C, displacement +101 word(s)
//
// 0x00000088  0x200A0001  addi $t2, $zero, 1                       RAM checkpoint 1
// 0x0000008C  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  arithmetic and logic passed / RAM byte address 0x000003F8
//
// LUI, shifts, rotate and byte swap
// 0x00000090  0x20080005  addi $t0, $zero, 5                       value to shift
// 0x00000094  0x00085080  sll  $t2, $t0, 2                         Encoded shamt = 2. Current ALU shifts by 1, so 5 << 1 = 10
// 0x00000098  0x2009000A  addi $t1, $zero, 10                      expected SLL result
// 0x0000009C  0x1549005F  bne  $t2, $t1, fail                      SLL must produce 10 / target 0x0000021C, displacement +95 word(s)
// 0x000000A0  0x000A5042  srl  $t2, $t2, 1                         10 >> 1 = 5
// 0x000000A4  0x20090005  addi $t1, $zero, 5                       expected SRL result
// 0x000000A8  0x1549005C  bne  $t2, $t1, fail                      SRL must produce 5 / target 0x0000021C, displacement +92 word(s)
// 0x000000AC  0x00285042  rotr $t2, $t0, 1                         Encoded shamt = 1. Current ALU rotates right by 16, giving 0x00050000
// 0x000000B0  0x3C090005  lui  $t1, 0x0005                         expected ROTR result
// 0x000000B4  0x20080006  addi $t0, $zero, 6                       prepare a new operand for the next SRL
// 0x000000B8  0x15490058  bne  $t2, $t1, fail                      ROTR must swap the two halfwords / target 0x0000021C, displacement +88 word(s)
// 0x000000BC  0x000857C2  srl  $t2, $t0, 31                        Encoded shamt = 31. Current ALU shifts by 1, so 6 >> 1 = 3
// 0x000000C0  0x20090003  addi $t1, $zero, 3                       expected result of the fixed one-bit shift
// 0x000000C4  0x15490055  bne  $t2, $t1, fail                      SRL must produce 3 / target 0x0000021C, displacement +85 word(s)
//
// 0x000000C8  0x3C081234  lui  $t0, 0x1234                         t0 = 0x12340000
// 0x000000CC  0x21085678  addi $t0, $t0, 0x5678                    t0 = 0x12345678
// 0x000000D0  0x7C0850A0  wsbh $t2, $t0                            swap bytes in each halfword -> 0x34127856
// 0x000000D4  0x3C093412  lui  $t1, 0x3412                         upper half of the expected result
// 0x000000D8  0x21297856  addi $t1, $t1, 0x7856                    lower half of the expected result
// 0x000000DC  0x1549004F  bne  $t2, $t1, fail                      WSBH result must be 0x34127856 / target 0x0000021C, displacement +79 word(s)
//
// 0x000000E0  0x200A0002  addi $t2, $zero, 2                       RAM checkpoint 2
// 0x000000E4  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  shifts, LUI, rotate and byte swap passed / RAM byte address 0x000003F8
//
// Data RAM, consecutive loads and immediate use of the loaded value
// 0x000000E8  0x20080015  addi $t0, $zero, 21                      first RAM word
// 0x000000EC  0x2009000A  addi $t1, $zero, 10                      last RAM word
// 0x000000F0  0xAC080000  sw   $t0, 0x0000($zero)                  RAM byte address 0x00000000
// 0x000000F4  0xAC0903FC  sw   $t1, 0x03FC($zero)                  RAM byte address 0x000003FC
// 0x000000F8  0x20080000  addi $t0, $zero, 0                       clear t0 before reading it back
// 0x000000FC  0x20090000  addi $t1, $zero, 0                       clear t1 before reading it back
// 0x00000100  0x8C080000  lw   $t0, 0x0000($zero)                  t0 = 21 after the LW stall
// 0x00000104  0x8C0903FC  lw   $t1, 0x03FC($zero)                  t1 = 10 after the next LW stall
// 0x00000108  0x01095022  sub  $t2, $t0, $t1                       immediately use both load results -> 11
// 0x0000010C  0x2008000B  addi $t0, $zero, 11                      expected result from the two RAM words
// 0x00000110  0x15480042  bne  $t2, $t0, fail                      both loads must have completed correctly / target 0x0000021C, displacement +66 word(s)
//
// 0x00000114  0x200A0003  addi $t2, $zero, 3                       RAM checkpoint 3
// 0x00000118  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  RAM passed / RAM byte address 0x000003F8
//
// Branches. First check untaken cases, then check taken cases.
// 0x0000011C  0x2008FFFF  addi $t0, $zero, -1                      negative input
// 0x00000120  0x20090001  addi $t1, $zero, 1                       positive input
// 0x00000124  0x1109003D  beq  $t0, $t1, fail                      different values must not branch / target 0x0000021C, displacement +61 word(s)
// 0x00000128  0x1529003C  bne  $t1, $t1, fail                      equal values must not branch / target 0x0000021C, displacement +60 word(s)
// 0x0000012C  0x0400003B  bltz $zero, fail                         zero is not negative / target 0x0000021C, displacement +59 word(s)
// 0x00000130  0x0501003A  bgez $t0, fail                           -1 is below zero / target 0x0000021C, displacement +58 word(s)
// 0x00000134  0x19200039  blez $t1, fail                           1 is above zero / target 0x0000021C, displacement +57 word(s)
// 0x00000138  0x1C000038  bgtz $zero, fail                         zero is not positive / target 0x0000021C, displacement +56 word(s)
// 0x0000013C  0x11290001  beq  $t1, $t1, equal                     equal inputs must branch / target 0x00000144, displacement +1 word(s)
// 0x00000140  0x08000087  j    fail                                reached only if the previous branch fell through / target 0x0000021C
// equal: (0x00000144)
// 0x00000144  0x15090001  bne  $t0, $t1, different                 different inputs must branch / target 0x0000014C, displacement +1 word(s)
// 0x00000148  0x08000087  j    fail                                reached only if the previous branch fell through / target 0x0000021C
// different: (0x0000014C)
// 0x0000014C  0x05000001  bltz $t0, negative                       -1 must branch / target 0x00000154, displacement +1 word(s)
// 0x00000150  0x08000087  j    fail                                reached only if the previous branch fell through / target 0x0000021C
// negative: (0x00000154)
// 0x00000154  0x04010001  bgez $zero, nonnegative                  zero qualifies for BGEZ / target 0x0000015C, displacement +1 word(s)
// 0x00000158  0x08000087  j    fail                                reached only if the previous branch fell through / target 0x0000021C
// nonnegative: (0x0000015C)
// 0x0000015C  0x18000001  blez $zero, nonpositive                  zero qualifies for BLEZ / target 0x00000164, displacement +1 word(s)
// 0x00000160  0x08000087  j    fail                                reached only if the previous branch fell through / target 0x0000021C
// nonpositive: (0x00000164)
// 0x00000164  0x1D200001  bgtz $t1, positive                       1 must branch / target 0x0000016C, displacement +1 word(s)
// 0x00000168  0x08000087  j    fail                                reached only if the previous branch fell through / target 0x0000021C
// positive: (0x0000016C)
// 0x0000016C  0x20080002  addi $t0, $zero, 2                       test a negative branch displacement with two iterations
// branch_loop: (0x00000170)
// 0x00000170  0x2108FFFF  addi $t0, $t0, -1                        decrement the loop counter
// 0x00000174  0x1D00FFFE  bgtz $t0, branch_loop                    branch backwards once / target 0x00000170, displacement -2 word(s)
// 0x00000178  0x15000028  bne  $t0, $zero, fail                    loop must stop at zero / target 0x0000021C, displacement +40 word(s)
//
// 0x0000017C  0x200A0004  addi $t2, $zero, 4                       RAM checkpoint 4
// 0x00000180  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  branches passed / RAM byte address 0x000003F8
//
// J, JAL, JR and JALR. Check the saved PC+4 in each subroutine.
// 0x00000184  0x200A000A  addi $t2, $zero, 10                      subroutines add 1 and then 2
// 0x00000188  0x08000064  j    call_jal                            skip the failure instruction / target 0x00000190
// 0x0000018C  0x08000087  j    fail                                reached only if J falls through / target 0x0000021C
// call_jal: (0x00000190)
// 0x00000190  0x0C00007F  jal  add_one                             write the address of return_jal to ra / target 0x000001FC, link 0x00000194
// return_jal: (0x00000194)
// 0x00000194  0x2008000B  addi $t0, $zero, 11                      t2 must be 11 after returning through ra
// 0x00000198  0x15480020  bne  $t2, $t0, fail                      verify the JAL/JR result / target 0x0000021C, displacement +32 word(s)
// 0x0000019C  0x2008020C  addi $t0, $zero, 0x020C                  load the byte address for the register jump
// 0x000001A0  0x01004809  jalr $t1, $t0                            jump to add_two and save return_jalr in t1 / target 0x0000020C, link 0x000001A4
// return_jalr: (0x000001A4)
// 0x000001A4  0x2008000D  addi $t0, $zero, 13                      t2 must be 13 after returning through t1
// 0x000001A8  0x1548001C  bne  $t2, $t0, fail                      verify the JALR/JR result / target 0x0000021C, displacement +28 word(s)
//
// 0x000001AC  0x200A0005  addi $t2, $zero, 5                       RAM checkpoint 5
// 0x000001B0  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  jumps and links passed / RAM byte address 0x000003F8
//
// Bus integration and a single BTN3 interrupt.
// 0x000001B4  0x3C081000  lui  $t0, 0x1000                         base for the unmapped MMIO check
// 0x000001B8  0x8D0A0200  lw   $t2, 0x0200($t0)                    0x10000200 is an unmapped page. t2 should become 0
// 0x000001BC  0x15400017  bne  $t2, $zero, fail                    unmapped read must return zero / target 0x0000021C, displacement +23 word(s)
//
// 0x000001C0  0x20090000  addi $t1, $zero, 0                       The ISR will set t1 to release the wait loop
// 0x000001C4  0x200A0018  addi $t2, $zero, 0x18                    ENABLE bit 4 is global and bit 3 enables IRQ3
// 0x000001C8  0xAD0A0000  sw   $t2, 0($t0)                         Enable IRQ3 at MMIO address 0x10000000
// 0x000001CC  0x200A0006  addi $t2, $zero, 6                       Tell the testbench it can press BTN3
// 0x000001D0  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  RAM checkpoint 6
// wait_irq: (0x000001D4)
// 0x000001D4  0x1120FFFF  beq  $t1, $zero, wait_irq                Stay here until the IRQ3 handler runs / target 0x000001D4, displacement -1 word(s)
// 0x000001D8  0x200A0008  addi $t2, $zero, 8                       Reached only after returning from the ISR
// 0x000001DC  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  RAM checkpoint 8
// passed: (0x000001E0)
// 0x000001E0  0x08000078  j    passed                              Stop changing state after passing / target 0x000001E0
//
// irq3_isr: (0x000001E4)
// 0x000001E4  0x8D1B0008  lw   $k1, 8($t0)                         Read RETURN_PC at MMIO address 0x10000008
// 0x000001E8  0x200A01D4  addi $t2, $zero, 0x01D4                  The IRQ interrupted the wait loop
// 0x000001EC  0x176A000B  bne  $k1, $t2, fail                      The CPU must resume at wait_irq / target 0x0000021C, displacement +11 word(s)
// 0x000001F0  0x20090007  addi $t1, $zero, 7                       Signal that the ISR ran and release the main loop
// 0x000001F4  0xAC0903F8  sw   $t1, 0x03F8($zero)                  RAM checkpoint 7
// 0x000001F8  0x03600008  jr   $k1                                 Return to the interrupted loop / target 0x000001D4
//
// add_one: (0x000001FC)
// 0x000001FC  0x20080194  addi $t0, $zero, 0x0194                  expected PC+4 from JAL
// 0x00000200  0x17E80006  bne  $ra, $t0, fail                      check the link written to ra / target 0x0000021C, displacement +6 word(s)
// 0x00000204  0x214A0001  addi $t2, $t2, 1                         t2 = 11
// 0x00000208  0x03E00008  jr   $ra                                 return to return_jal / target 0x00000194
//
// add_two: (0x0000020C)
// 0x0000020C  0x200801A4  addi $t0, $zero, 0x01A4                  expected PC+4 from JALR
// 0x00000210  0x15280002  bne  $t1, $t0, fail                      check the link written to t1 / target 0x0000021C, displacement +2 word(s)
// 0x00000214  0x214A0002  addi $t2, $t2, 2                         t2 = 13
// 0x00000218  0x01200008  jr   $t1                                 return to return_jalr / target 0x000001A4
//
// fail: (0x0000021C)
// 0x0000021C  0x200A0009  addi $t2, $zero, 9                       RAM checkpoint 9 reports failure
// 0x00000220  0xAC0A03F8  sw   $t2, 0x03F8($zero)                  report the failed check / RAM byte address 0x000003F8
// failed: (0x00000224)
// 0x00000224  0x08000089  j    failed                              stay here when a check fails / target 0x00000224
