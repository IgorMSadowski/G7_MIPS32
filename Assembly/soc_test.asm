# G7 SoC integration test. RAM byte address 0x000003F8 records progress.
# 1 arithmetic/logic, 2 shifts, 3 RAM, 4 branches, 5 jumps.
# 6 IRQ3 ready, 7 ISR reached, 8 resumed after JR $k1, 9 FAIL.
# The work registers are t0, t1 and t2. JAL uses ra and the ISR returns through k1.
# PC is the instruction's byte address. Each HEX word is one line of soc_test.mem.
# Binary layouts: R = op | rs | rt | rd | shamt | funct
#                 I = op | rs | rt | imm16
#                 J = op | target26 (byte target divided by 4)
# Branch target = PC + 4 + (signed imm16 * 4). This core uses no delay slot.

# Reset and IRQ vectors
    j    main                     # PC 0x00000000 | HEX 08000005 | BIN 000010 00000000000000000000000101 | Reset skips the vector table | target 0x00000014
    nop                           # PC 0x00000004 | HEX 00000000 | BIN 000000 00000 00000 00000 00000 000000 | Unused IRQ0 vector
    nop                           # PC 0x00000008 | HEX 00000000 | BIN 000000 00000 00000 00000 00000 000000 | Unused IRQ1 vector
    nop                           # PC 0x0000000C | HEX 00000000 | BIN 000000 00000 00000 00000 00000 000000 | Unused IRQ2 vector
    j    irq3_isr                 # PC 0x00000010 | HEX 08000079 | BIN 000010 00000000000000000001111001 | IRQ3 vector | target 0x000001E4

main:                           # PC 0x00000014
# Arithmetic and logic
    addi $t0, $zero, 5            # PC 0x00000014 | HEX 20080005 | BIN 001000 00000 01000 0000000000000101 | t0 = 5
    addi $t1, $zero, 3            # PC 0x00000018 | HEX 20090003 | BIN 001000 00000 01001 0000000000000011 | t1 = 3
    add  $t2, $t0, $t1            # PC 0x0000001C | HEX 01095020 | BIN 000000 01000 01001 01010 00000 100000 | t2 = 8
    addi $t1, $zero, 8            # PC 0x00000020 | HEX 20090008 | BIN 001000 00000 01001 0000000000001000 | expected ADD result
    bne  $t2, $t1, fail           # PC 0x00000024 | HEX 1549007D | BIN 000101 01010 01001 0000000001111101 | ADD result must be 8 | target 0x0000021C, displacement +125 word(s)
    sub  $t2, $t0, $t1            # PC 0x00000028 | HEX 01095022 | BIN 000000 01000 01001 01010 00000 100010 | t2 = 5 - 8 = -3
    addi $t1, $zero, -3           # PC 0x0000002C | HEX 2009FFFD | BIN 001000 00000 01001 1111111111111101 | expected SUB result
    bne  $t2, $t1, fail           # PC 0x00000030 | HEX 1549007A | BIN 000101 01010 01001 0000000001111010 | SUB result must be -3 | target 0x0000021C, displacement +122 word(s)

    addi $t1, $zero, 3            # PC 0x00000034 | HEX 20090003 | BIN 001000 00000 01001 0000000000000011 | restore the second logic operand
    and  $t2, $t0, $t1            # PC 0x00000038 | HEX 01095024 | BIN 000000 01000 01001 01010 00000 100100 | 5 AND 3 = 1
    addi $t1, $zero, 1            # PC 0x0000003C | HEX 20090001 | BIN 001000 00000 01001 0000000000000001 | expected AND result
    bne  $t2, $t1, fail           # PC 0x00000040 | HEX 15490076 | BIN 000101 01010 01001 0000000001110110 | AND result must be 1 | target 0x0000021C, displacement +118 word(s)
    addi $t1, $zero, 3            # PC 0x00000044 | HEX 20090003 | BIN 001000 00000 01001 0000000000000011 | restore the second logic operand
    or   $t2, $t0, $t1            # PC 0x00000048 | HEX 01095025 | BIN 000000 01000 01001 01010 00000 100101 | 5 OR 3 = 7
    addi $t1, $zero, 7            # PC 0x0000004C | HEX 20090007 | BIN 001000 00000 01001 0000000000000111 | expected OR result
    bne  $t2, $t1, fail           # PC 0x00000050 | HEX 15490072 | BIN 000101 01010 01001 0000000001110010 | OR result must be 7 | target 0x0000021C, displacement +114 word(s)
    addi $t1, $zero, 3            # PC 0x00000054 | HEX 20090003 | BIN 001000 00000 01001 0000000000000011 | restore the second logic operand
    xor  $t2, $t0, $t1            # PC 0x00000058 | HEX 01095026 | BIN 000000 01000 01001 01010 00000 100110 | 5 XOR 3 = 6
    addi $t1, $zero, 6            # PC 0x0000005C | HEX 20090006 | BIN 001000 00000 01001 0000000000000110 | expected XOR result
    bne  $t2, $t1, fail           # PC 0x00000060 | HEX 1549006E | BIN 000101 01010 01001 0000000001101110 | XOR result must be 6 | target 0x0000021C, displacement +110 word(s)

    addi $t1, $zero, -1           # PC 0x00000064 | HEX 2009FFFF | BIN 001000 00000 01001 1111111111111111 | signed negative operand
    slt  $t2, $t1, $t0            # PC 0x00000068 | HEX 0128502A | BIN 000000 01001 01000 01010 00000 101010 | -1 < 5 gives 1
    addi $t0, $zero, 1            # PC 0x0000006C | HEX 20080001 | BIN 001000 00000 01000 0000000000000001 | expected true result
    bne  $t2, $t0, fail           # PC 0x00000070 | HEX 1548006A | BIN 000101 01010 01000 0000000001101010 | signed comparison must be true | target 0x0000021C, displacement +106 word(s)
    slt  $t2, $t0, $t1            # PC 0x00000074 | HEX 0109502A | BIN 000000 01000 01001 01010 00000 101010 | 1 < -1 gives 0
    bne  $t2, $zero, fail         # PC 0x00000078 | HEX 15400068 | BIN 000101 01010 00000 0000000001101000 | reversed comparison must be false | target 0x0000021C, displacement +104 word(s)
    addi $t1, $zero, 0            # PC 0x0000007C | HEX 20090000 | BIN 001000 00000 01001 0000000000000000 | save a zero before testing register zero
    addi $zero, $zero, 9          # PC 0x00000080 | HEX 20000009 | BIN 001000 00000 00000 0000000000001001 | attempt to write the zero register
    bne  $zero, $t1, fail         # PC 0x00000084 | HEX 14090065 | BIN 000101 00000 01001 0000000001100101 | register zero must still read zero | target 0x0000021C, displacement +101 word(s)

    addi $t2, $zero, 1            # PC 0x00000088 | HEX 200A0001 | BIN 001000 00000 01010 0000000000000001 | RAM checkpoint 1
    sw   $t2, 0x03F8($zero)       # PC 0x0000008C | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | arithmetic and logic passed | RAM byte address 0x000003F8

# LUI, shifts, rotate and byte swap
    addi $t0, $zero, 5            # PC 0x00000090 | HEX 20080005 | BIN 001000 00000 01000 0000000000000101 | value to shift
    sll  $t2, $t0, 2              # PC 0x00000094 | HEX 00085080 | BIN 000000 00000 01000 01010 00010 000000 | Encoded shamt = 2. Current ALU shifts by 1, so 5 << 1 = 10
    addi $t1, $zero, 10           # PC 0x00000098 | HEX 2009000A | BIN 001000 00000 01001 0000000000001010 | expected SLL result
    bne  $t2, $t1, fail           # PC 0x0000009C | HEX 1549005F | BIN 000101 01010 01001 0000000001011111 | SLL must produce 10 | target 0x0000021C, displacement +95 word(s)
    srl  $t2, $t2, 1              # PC 0x000000A0 | HEX 000A5042 | BIN 000000 00000 01010 01010 00001 000010 | 10 >> 1 = 5
    addi $t1, $zero, 5            # PC 0x000000A4 | HEX 20090005 | BIN 001000 00000 01001 0000000000000101 | expected SRL result
    bne  $t2, $t1, fail           # PC 0x000000A8 | HEX 1549005C | BIN 000101 01010 01001 0000000001011100 | SRL must produce 5 | target 0x0000021C, displacement +92 word(s)
    rotr $t2, $t0, 1              # PC 0x000000AC | HEX 00285042 | BIN 000000 00001 01000 01010 00001 000010 | Encoded shamt = 1. Current ALU rotates right by 16, giving 0x00050000
    lui  $t1, 0x0005              # PC 0x000000B0 | HEX 3C090005 | BIN 001111 00000 01001 0000000000000101 | expected ROTR result
    addi $t0, $zero, 6            # PC 0x000000B4 | HEX 20080006 | BIN 001000 00000 01000 0000000000000110 | prepare a new operand for the next SRL
    bne  $t2, $t1, fail           # PC 0x000000B8 | HEX 15490058 | BIN 000101 01010 01001 0000000001011000 | ROTR must swap the two halfwords | target 0x0000021C, displacement +88 word(s)
    srl  $t2, $t0, 31             # PC 0x000000BC | HEX 000857C2 | BIN 000000 00000 01000 01010 11111 000010 | Encoded shamt = 31. Current ALU shifts by 1, so 6 >> 1 = 3
    addi $t1, $zero, 3            # PC 0x000000C0 | HEX 20090003 | BIN 001000 00000 01001 0000000000000011 | expected result of the fixed one-bit shift
    bne  $t2, $t1, fail           # PC 0x000000C4 | HEX 15490055 | BIN 000101 01010 01001 0000000001010101 | SRL must produce 3 | target 0x0000021C, displacement +85 word(s)

    lui  $t0, 0x1234              # PC 0x000000C8 | HEX 3C081234 | BIN 001111 00000 01000 0001001000110100 | t0 = 0x12340000
    addi $t0, $t0, 0x5678         # PC 0x000000CC | HEX 21085678 | BIN 001000 01000 01000 0101011001111000 | t0 = 0x12345678
    wsbh $t2, $t0                 # PC 0x000000D0 | HEX 7C0850A0 | BIN 011111 00000 01000 01010 00010 100000 | swap bytes in each halfword -> 0x34127856
    lui  $t1, 0x3412              # PC 0x000000D4 | HEX 3C093412 | BIN 001111 00000 01001 0011010000010010 | upper half of the expected result
    addi $t1, $t1, 0x7856         # PC 0x000000D8 | HEX 21297856 | BIN 001000 01001 01001 0111100001010110 | lower half of the expected result
    bne  $t2, $t1, fail           # PC 0x000000DC | HEX 1549004F | BIN 000101 01010 01001 0000000001001111 | WSBH result must be 0x34127856 | target 0x0000021C, displacement +79 word(s)

    addi $t2, $zero, 2            # PC 0x000000E0 | HEX 200A0002 | BIN 001000 00000 01010 0000000000000010 | RAM checkpoint 2
    sw   $t2, 0x03F8($zero)       # PC 0x000000E4 | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | shifts, LUI, rotate and byte swap passed | RAM byte address 0x000003F8

# Data RAM, consecutive loads and immediate use of the loaded value
    addi $t0, $zero, 21           # PC 0x000000E8 | HEX 20080015 | BIN 001000 00000 01000 0000000000010101 | first RAM word
    addi $t1, $zero, 10           # PC 0x000000EC | HEX 2009000A | BIN 001000 00000 01001 0000000000001010 | last RAM word
    sw   $t0, 0x0000($zero)       # PC 0x000000F0 | HEX AC080000 | BIN 101011 00000 01000 0000000000000000 | RAM byte address 0x00000000
    sw   $t1, 0x03FC($zero)       # PC 0x000000F4 | HEX AC0903FC | BIN 101011 00000 01001 0000001111111100 | RAM byte address 0x000003FC
    addi $t0, $zero, 0            # PC 0x000000F8 | HEX 20080000 | BIN 001000 00000 01000 0000000000000000 | clear t0 before reading it back
    addi $t1, $zero, 0            # PC 0x000000FC | HEX 20090000 | BIN 001000 00000 01001 0000000000000000 | clear t1 before reading it back
    lw   $t0, 0x0000($zero)       # PC 0x00000100 | HEX 8C080000 | BIN 100011 00000 01000 0000000000000000 | t0 = 21 after the LW stall
    lw   $t1, 0x03FC($zero)       # PC 0x00000104 | HEX 8C0903FC | BIN 100011 00000 01001 0000001111111100 | t1 = 10 after the next LW stall
    sub  $t2, $t0, $t1            # PC 0x00000108 | HEX 01095022 | BIN 000000 01000 01001 01010 00000 100010 | immediately use both load results -> 11
    addi $t0, $zero, 11           # PC 0x0000010C | HEX 2008000B | BIN 001000 00000 01000 0000000000001011 | expected result from the two RAM words
    bne  $t2, $t0, fail           # PC 0x00000110 | HEX 15480042 | BIN 000101 01010 01000 0000000001000010 | both loads must have completed correctly | target 0x0000021C, displacement +66 word(s)

    addi $t2, $zero, 3            # PC 0x00000114 | HEX 200A0003 | BIN 001000 00000 01010 0000000000000011 | RAM checkpoint 3
    sw   $t2, 0x03F8($zero)       # PC 0x00000118 | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | RAM passed | RAM byte address 0x000003F8

# Branches. First check untaken cases, then check taken cases.
    addi $t0, $zero, -1           # PC 0x0000011C | HEX 2008FFFF | BIN 001000 00000 01000 1111111111111111 | negative input
    addi $t1, $zero, 1            # PC 0x00000120 | HEX 20090001 | BIN 001000 00000 01001 0000000000000001 | positive input
    beq  $t0, $t1, fail           # PC 0x00000124 | HEX 1109003D | BIN 000100 01000 01001 0000000000111101 | different values must not branch | target 0x0000021C, displacement +61 word(s)
    bne  $t1, $t1, fail           # PC 0x00000128 | HEX 1529003C | BIN 000101 01001 01001 0000000000111100 | equal values must not branch | target 0x0000021C, displacement +60 word(s)
    bltz $zero, fail              # PC 0x0000012C | HEX 0400003B | BIN 000001 00000 00000 0000000000111011 | zero is not negative | target 0x0000021C, displacement +59 word(s)
    bgez $t0, fail                # PC 0x00000130 | HEX 0501003A | BIN 000001 01000 00001 0000000000111010 | -1 is below zero | target 0x0000021C, displacement +58 word(s)
    blez $t1, fail                # PC 0x00000134 | HEX 19200039 | BIN 000110 01001 00000 0000000000111001 | 1 is above zero | target 0x0000021C, displacement +57 word(s)
    bgtz $zero, fail              # PC 0x00000138 | HEX 1C000038 | BIN 000111 00000 00000 0000000000111000 | zero is not positive | target 0x0000021C, displacement +56 word(s)
    beq  $t1, $t1, equal          # PC 0x0000013C | HEX 11290001 | BIN 000100 01001 01001 0000000000000001 | equal inputs must branch | target 0x00000144, displacement +1 word(s)
    j    fail                     # PC 0x00000140 | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if the previous branch fell through | target 0x0000021C
equal:                          # PC 0x00000144
    bne  $t0, $t1, different      # PC 0x00000144 | HEX 15090001 | BIN 000101 01000 01001 0000000000000001 | different inputs must branch | target 0x0000014C, displacement +1 word(s)
    j    fail                     # PC 0x00000148 | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if the previous branch fell through | target 0x0000021C
different:                      # PC 0x0000014C
    bltz $t0, negative            # PC 0x0000014C | HEX 05000001 | BIN 000001 01000 00000 0000000000000001 | -1 must branch | target 0x00000154, displacement +1 word(s)
    j    fail                     # PC 0x00000150 | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if the previous branch fell through | target 0x0000021C
negative:                       # PC 0x00000154
    bgez $zero, nonnegative       # PC 0x00000154 | HEX 04010001 | BIN 000001 00000 00001 0000000000000001 | zero qualifies for BGEZ | target 0x0000015C, displacement +1 word(s)
    j    fail                     # PC 0x00000158 | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if the previous branch fell through | target 0x0000021C
nonnegative:                    # PC 0x0000015C
    blez $zero, nonpositive       # PC 0x0000015C | HEX 18000001 | BIN 000110 00000 00000 0000000000000001 | zero qualifies for BLEZ | target 0x00000164, displacement +1 word(s)
    j    fail                     # PC 0x00000160 | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if the previous branch fell through | target 0x0000021C
nonpositive:                    # PC 0x00000164
    bgtz $t1, positive            # PC 0x00000164 | HEX 1D200001 | BIN 000111 01001 00000 0000000000000001 | 1 must branch | target 0x0000016C, displacement +1 word(s)
    j    fail                     # PC 0x00000168 | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if the previous branch fell through | target 0x0000021C
positive:                       # PC 0x0000016C
    addi $t0, $zero, 2            # PC 0x0000016C | HEX 20080002 | BIN 001000 00000 01000 0000000000000010 | test a negative branch displacement with two iterations
branch_loop:                    # PC 0x00000170
    addi $t0, $t0, -1             # PC 0x00000170 | HEX 2108FFFF | BIN 001000 01000 01000 1111111111111111 | decrement the loop counter
    bgtz $t0, branch_loop         # PC 0x00000174 | HEX 1D00FFFE | BIN 000111 01000 00000 1111111111111110 | branch backwards once | target 0x00000170, displacement -2 word(s)
    bne  $t0, $zero, fail         # PC 0x00000178 | HEX 15000028 | BIN 000101 01000 00000 0000000000101000 | loop must stop at zero | target 0x0000021C, displacement +40 word(s)

    addi $t2, $zero, 4            # PC 0x0000017C | HEX 200A0004 | BIN 001000 00000 01010 0000000000000100 | RAM checkpoint 4
    sw   $t2, 0x03F8($zero)       # PC 0x00000180 | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | branches passed | RAM byte address 0x000003F8

# J, JAL, JR and JALR. Check the saved PC+4 in each subroutine.
    addi $t2, $zero, 10           # PC 0x00000184 | HEX 200A000A | BIN 001000 00000 01010 0000000000001010 | subroutines add 1 and then 2
    j    call_jal                 # PC 0x00000188 | HEX 08000064 | BIN 000010 00000000000000000001100100 | skip the failure instruction | target 0x00000190
    j    fail                     # PC 0x0000018C | HEX 08000087 | BIN 000010 00000000000000000010000111 | reached only if J falls through | target 0x0000021C
call_jal:                       # PC 0x00000190
    jal  add_one                  # PC 0x00000190 | HEX 0C00007F | BIN 000011 00000000000000000001111111 | write the address of return_jal to ra | target 0x000001FC, link 0x00000194
return_jal:                     # PC 0x00000194
    addi $t0, $zero, 11           # PC 0x00000194 | HEX 2008000B | BIN 001000 00000 01000 0000000000001011 | t2 must be 11 after returning through ra
    bne  $t2, $t0, fail           # PC 0x00000198 | HEX 15480020 | BIN 000101 01010 01000 0000000000100000 | verify the JAL/JR result | target 0x0000021C, displacement +32 word(s)
    addi $t0, $zero, 0x020C       # PC 0x0000019C | HEX 2008020C | BIN 001000 00000 01000 0000001000001100 | load the byte address for the register jump
    jalr $t1, $t0                 # PC 0x000001A0 | HEX 01004809 | BIN 000000 01000 00000 01001 00000 001001 | jump to add_two and save return_jalr in t1 | target 0x0000020C, link 0x000001A4
return_jalr:                    # PC 0x000001A4
    addi $t0, $zero, 13           # PC 0x000001A4 | HEX 2008000D | BIN 001000 00000 01000 0000000000001101 | t2 must be 13 after returning through t1
    bne  $t2, $t0, fail           # PC 0x000001A8 | HEX 1548001C | BIN 000101 01010 01000 0000000000011100 | verify the JALR/JR result | target 0x0000021C, displacement +28 word(s)

    addi $t2, $zero, 5            # PC 0x000001AC | HEX 200A0005 | BIN 001000 00000 01010 0000000000000101 | RAM checkpoint 5
    sw   $t2, 0x03F8($zero)       # PC 0x000001B0 | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | jumps and links passed | RAM byte address 0x000003F8

# Bus integration and a single BTN3 interrupt.
    lui  $t0, 0x1000              # PC 0x000001B4 | HEX 3C081000 | BIN 001111 00000 01000 0001000000000000 | base for the unmapped MMIO check
    lw   $t2, 0x0200($t0)         # PC 0x000001B8 | HEX 8D0A0200 | BIN 100011 01000 01010 0000001000000000 | 0x10000200 is an unmapped page; t2 should become 0
    bne  $t2, $zero, fail         # PC 0x000001BC | HEX 15400017 | BIN 000101 01010 00000 0000000000010111 | unmapped read must return zero | target 0x0000021C, displacement +23 word(s)

    addi $t1, $zero, 0            # PC 0x000001C0 | HEX 20090000 | BIN 001000 00000 01001 0000000000000000 | The ISR will set t1 to release the wait loop
    addi $t2, $zero, 0x18         # PC 0x000001C4 | HEX 200A0018 | BIN 001000 00000 01010 0000000000011000 | ENABLE bit 4 is global and bit 3 enables IRQ3
    sw   $t2, 0($t0)              # PC 0x000001C8 | HEX AD0A0000 | BIN 101011 01000 01010 0000000000000000 | Enable IRQ3 at MMIO address 0x10000000
    addi $t2, $zero, 6            # PC 0x000001CC | HEX 200A0006 | BIN 001000 00000 01010 0000000000000110 | Tell the testbench it can press BTN3
    sw   $t2, 0x03F8($zero)       # PC 0x000001D0 | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | RAM checkpoint 6
wait_irq:                       # PC 0x000001D4
    beq  $t1, $zero, wait_irq     # PC 0x000001D4 | HEX 1120FFFF | BIN 000100 01001 00000 1111111111111111 | Stay here until the IRQ3 handler runs | target 0x000001D4, displacement -1 word(s)
    addi $t2, $zero, 8            # PC 0x000001D8 | HEX 200A0008 | BIN 001000 00000 01010 0000000000001000 | Reached only after returning from the ISR
    sw   $t2, 0x03F8($zero)       # PC 0x000001DC | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | RAM checkpoint 8
passed:                         # PC 0x000001E0
    j    passed                   # PC 0x000001E0 | HEX 08000078 | BIN 000010 00000000000000000001111000 | Stop changing state after passing | target 0x000001E0

irq3_isr:                       # PC 0x000001E4
    lw   $k1, 8($t0)              # PC 0x000001E4 | HEX 8D1B0008 | BIN 100011 01000 11011 0000000000001000 | Read RETURN_PC at MMIO address 0x10000008
    addi $t2, $zero, 0x01D4       # PC 0x000001E8 | HEX 200A01D4 | BIN 001000 00000 01010 0000000111010100 | The IRQ interrupted the wait loop
    bne  $k1, $t2, fail           # PC 0x000001EC | HEX 176A000B | BIN 000101 11011 01010 0000000000001011 | The CPU must resume at wait_irq | target 0x0000021C, displacement +11 word(s)
    addi $t1, $zero, 7            # PC 0x000001F0 | HEX 20090007 | BIN 001000 00000 01001 0000000000000111 | Signal that the ISR ran and release the main loop
    sw   $t1, 0x03F8($zero)       # PC 0x000001F4 | HEX AC0903F8 | BIN 101011 00000 01001 0000001111111000 | RAM checkpoint 7
    jr   $k1                      # PC 0x000001F8 | HEX 03600008 | BIN 000000 11011 00000 00000 00000 001000 | Return to the interrupted loop | target 0x000001D4

add_one:                        # PC 0x000001FC
    addi $t0, $zero, 0x0194       # PC 0x000001FC | HEX 20080194 | BIN 001000 00000 01000 0000000110010100 | expected PC+4 from JAL
    bne  $ra, $t0, fail           # PC 0x00000200 | HEX 17E80006 | BIN 000101 11111 01000 0000000000000110 | check the link written to ra | target 0x0000021C, displacement +6 word(s)
    addi $t2, $t2, 1              # PC 0x00000204 | HEX 214A0001 | BIN 001000 01010 01010 0000000000000001 | t2 = 11
    jr   $ra                      # PC 0x00000208 | HEX 03E00008 | BIN 000000 11111 00000 00000 00000 001000 | return to return_jal | target 0x00000194

add_two:                        # PC 0x0000020C
    addi $t0, $zero, 0x01A4       # PC 0x0000020C | HEX 200801A4 | BIN 001000 00000 01000 0000000110100100 | expected PC+4 from JALR
    bne  $t1, $t0, fail           # PC 0x00000210 | HEX 15280002 | BIN 000101 01001 01000 0000000000000010 | check the link written to t1 | target 0x0000021C, displacement +2 word(s)
    addi $t2, $t2, 2              # PC 0x00000214 | HEX 214A0002 | BIN 001000 01010 01010 0000000000000010 | t2 = 13
    jr   $t1                      # PC 0x00000218 | HEX 01200008 | BIN 000000 01001 00000 00000 00000 001000 | return to return_jalr | target 0x000001A4

fail:                           # PC 0x0000021C
    addi $t2, $zero, 9            # PC 0x0000021C | HEX 200A0009 | BIN 001000 00000 01010 0000000000001001 | RAM checkpoint 9 reports failure
    sw   $t2, 0x03F8($zero)       # PC 0x00000220 | HEX AC0A03F8 | BIN 101011 00000 01010 0000001111111000 | report the failed check | RAM byte address 0x000003F8
failed:                         # PC 0x00000224
    j    failed                   # PC 0x00000224 | HEX 08000089 | BIN 000010 00000000000000000010001001 | stay here when a check fails | target 0x00000224
