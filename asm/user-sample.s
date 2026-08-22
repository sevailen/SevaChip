    .set noreorder
    .set noat
    .globl __start
    .section text

__start:
.text
    lui   $s0, 0x8040          # s0 = 0x80400000（输入指针）
    lui   $s1, 0x8070          # s1 = 0x80700000（输入结束）
    lui   $s2, 0x8070          # s2 = 0x80700000（输出指针）
    lui   $s3, 0x5555
    ori   $s3, $s3, 0x5555
    lui   $s4, 0x3333
    ori   $s4, $s4, 0x3333
    lui   $s5, 0x0f0f
    ori   $s5, $s5, 0x0f0f
    lui   $s6, 0x0101
    ori   $s6, $s6, 0x0101
    addiu $v0, $zero, 0

loop:
    beq $s0,$s1,end
    lw $t0,0($s0)
    srl $t1,$t0,1
    and $t2,$t0,$s3
    and $t3,$t1,$s3
    addu $t0,$t2,$t3
    srl $t1,$t0,2
    and $t2,$t0,$s4
    and $t3,$t1,$s4
    addu $t0,$t2,$t3
    srl $t1,$t0,4
    and $t2,$t0,$s5
    and $t3,$t1,$s5
    addu $t0,$t2,$t3
    mul $t0,$t0,$s6        # *0x01010101
    srl $t0,$t0, 24
    addu $v0, $v0, $t0
    j loop
    addiu $s0,$s0,4
end:
    sw    $v0, 0($s2)          # 写结果
    jr    $ra
    ori   $zero, $zero, 0      # nop
