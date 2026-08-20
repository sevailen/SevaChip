.set noreorder
.set noat
.globl __start
.section text

__start:
.text
    lui $s0, 0x8040     # s0 = 0x80400000
    lui $s1, 0x8070     # s1 = 0x80700000
    lui $s2, 0x8070     # s2 = 0x80700000
    ori $v0, $zero, 1   # v0 = 1
    lw $v1, 0($s)      # v1 = num[0]
    addiu $s0, $s0, 4
loop1:
    beq $s0, $s2, end
    lw $t0, 0($s0)
    bne $t0, $v1, n_equal
    ori $zero ,$zero, 0
    addiu $v0, $v0, 1
n_equal:
    j loop1
    addiu $s0, $s0, 4
end:
    sw  $v0, 0($s1)
    jr  $ra
    ori $zero, $zero, 0 # nop


