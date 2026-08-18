.set noreorder
.set noat
.globl __start
.section text

__start:
.text
    lui $s0, 0x8050     # s0 = 0x80500000
    lui $s1, 0x8070     # s1 = 0x80700000
    lui $s2, 0x8054     # s2 = 0x80540000
    ori $v0, $zero, 0   # v0(max) = 0

loop1:
    beq $s0, $s2, end
    lw $t0, 0($s0)
    sltu $t1, $v0, $t0  #v0 < t0
    beq $t1, $zero, loop1
    addiu $s0, $s0, 4
    ori $v0, $t0, 0
    j loop1
    ori $zero, $zero, 0
end:
    sw  $v0, 0($s1)
    jr  $ra
    ori $zero, $zero, 0 # nop


