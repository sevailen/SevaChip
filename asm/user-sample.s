 .set noreorder
    .set noat
    .globl __start
    .text

__start:
    lui   $s0, 0x8040          # s0 = 0x80400000（输入指针）
    lui   $s1, 0x8070          # s1 = 0x80700000（输入结束）
    lui   $s2, 0x8070          # s2 = 0x80700000（输出指针）
    lui   $t5, 0x5555
    ori   $t5, $t5, 0x5555     # t5 = 0x55555555
    lui   $t6, 0x3333
    ori   $t6, $t6, 0x3333     # t6 = 0x33333333
    lui   $t7, 0x0F0F
    ori   $t7, $t7, 0x0F0F     # t7 = 0x0F0F0F0F
    lui   $t8, 0x0101
    ori   $t8, $t8, 0x0101     # t8 = 0x01010101
    ori   $v1, $zero, 0        # v1 = 累加和 = 0

loop:
    lw    $t0, 0($s0)          # t0 = v
    srl   $t1, $t0, 1
    and   $t1, $t1, $t5        # (v>>1)&0x55555555
    subu  $t0, $t0, $t1        # v = v - ((v>>1)&0x55555555)
    and   $t1, $t0, $t6        # v&0x33333333
    srl   $t2, $t0, 2
    and   $t2, $t2, $t6        # (v>>2)&0x33333333
    addu  $t0, $t1, $t2        # (v&..)+((v>>2)&..)
    srl   $t1, $t0, 4
    addu  $t0, $t0, $t1        # v + (v>>4)
    and   $t0, $t0, $t7        # &0x0F0F0F0F
    mul   $t0, $t0, $t8        # *0x01010101
    srl   $t0, $t0, 24         # c = popcount(v)，结果在低 8 位
    addu  $v1, $v1, $t0        # 累加
    addiu $s0, $s0, 4
    bne   $s0, $s1, loop
    nop
    sw    $v1, 0($s2)          # 写结果
    jr    $ra
    nop
