.set noreorder
.set noat
.globl __start
.section text

__start:
.text
    lui $s0, 0x8040          
    lui $s1, 0x8044          
    lui $s2, 0x8044          # s2 = 0x80440000
     lui $s3, 0xAAAA
    ori $s3, $s3, 0xAAAA     # 0xAAAAAAAA
    lui $s4, 0x5555
    ori $s4, $s4, 0x5555     # 0x55555555
    lui $s5, 0xCCCC
    ori $s5, $s5, 0xCCCC     # 0xCCCCCCCC
    lui $s6, 0x3333
    ori $s6, $s6, 0x3333     # 0x33333333
    lui $s7, 0xF0F0
    ori $s7, $s7, 0xF0F0     # 0xF0F0F0F0
    lui $t8, 0x0F0F
    ori $t8, $t8, 0x0F0F     # 0x0F0F0F0F
    lui $t9, 0xFF00
    ori $t9, $t9, 0xFF00     # 0xFF00FF00
    lui $v0, 0x00FF
    ori $v0, $v0, 0x00FF     # 0x00FF00FF
loop1:
    beq $s0, $s1, end
    lw $t0, 0($s0)
    addiu $s0, $s0, 4

    and $t1, $t0, $s3
    srl $t1, $t1, 1
    and $t2, $t0, $s4
    sll $t2, $t2, 1
    or  $t0, $t1, $t2

    and $t1, $t0, $s5
    srl $t1, $t1, 2
    and $t2, $t0, $s6
    sll $t2, $t2, 2
    or  $t0, $t1, $t2

    and $t1, $t0, $s7
    srl $t1, $t1, 4
    and $t2, $t0, $t8
    sll $t2, $t2, 4
    or  $t0, $t1, $t2

    and $t1, $t0, $t9
    srl $t1, $t1, 8
    and $t2, $t0, $v0
    sll $t2, $t2, 8
    or  $t0, $t1, $t2

    srl $t1, $t0, 16
    sll $t2, $t0, 16
    or  $t0, $t1, $t2
    sw $t0, 0($s2)
    j loop1
    addiu $s2, $s2, 4
end:
    jr  $ra
    ori $zero, $zero, 0

