    .set noreorder
    .set noat
    .globl __start
    .section text

__start:
.text
    lui   $s0, 0x8020          # s0 = 0x80200000（输入指针）
    lui   $s1, 0x8040          # s1 = 0x80400000（输入结束）
    lui   $s2, 0x8040          # s2 = 0x80400000（输出指针）
    #计算32bit中1的个数
    #t0,t1,t2是使用的临时寄存器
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
    beq $s0,$s1,end
    lw $t0,0($s0)       #A_array   
    lw $t1,4($s0)       #B_array
    addiu $s0,$s0,4
    #0,0->0;1,1->0;1,0->1
    xor $t3,$t1,$t0     
    #0,0->1;1,1->1;1,0->0
    nor $t3,$t3,$zero
    #0->-1, #1->1 
    
    #计算32bit中1的个数
    srl   $t1, $t0, 1
    and   $t1, $t1, $s3
    and   $t2, $t0, $s3
    addu  $t0, $t1, $t2        # 2位组,得到2bit中1的个数

    srl   $t1, $t0, 2
    and   $t1, $t1, $s4
    and   $t2, $t0, $s4
    addu  $t0, $t1, $t2        # 4位组

    srl   $t1, $t0, 4
    and   $t1, $t1, $s5
    and   $t2, $t0, $s5
    addu  $t0, $t1, $t2        # 8位组：每字节 ≤ 8

    srl   $t1, $t0, 16
    addu  $t0, $t0, $t1        # 低16位 = (b2+b3)<<8 | (b0+b1)
    srl   $t1, $t0, 8
    addu  $t0, $t0, $t1        # 低8位 = 总和 ≤ 32
    andi  $t0, $t0, 0xFF       # t0 = popcount(v)
    addu  $v0, $v0, $t0        # 累加,得到1的个数
    sll $v0,$v0,1
    addiu $v0,$v0,-32           #res = v1 + v0 = -(32-x) + x = 2x - 32 
    
    sw $v0,0($s2)
    j loop
    addiu $s2,$s2,4
    

#v1 = 32 - v0
#res = v1 + v0 = -(32-x) + x = 2x - 32 
    
end:
    jr    $ra
    ori   $zero, $zero, 0      # nop
