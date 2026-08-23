    .set noreorder
    .set noat
    .globl __start
    .section text

__start:
.text
    lui   $s0, 0x8040          # s0 = 0x80200000（输入指针）
    lui   $s1, 0x8050          # s1 = 0x80400000（输入结束）
    lui   $s2, 0x8050          # s2 = 0x80400000（输出指针）
    #计算32bit中1的个数
    #t0,t1,t2是使用的临时寄存器
    lui   $s3, 0x5555
    ori   $s3, $s3, 0x5555     # 0x55555555
    lui   $s4, 0x3333
    ori   $s4, $s4, 0x3333     # 0x33333333
    lui   $s5, 0x0f0f
    ori   $s5, $s5, 0x0f0f     # 0x0F0F0F0F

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
    srl   $t1, $t3, 1
    and   $t1, $t1, $s3
    and   $t2, $t3, $s3
    addu  $t3, $t1, $t2        # 2位组,得到2bit中1的个数

    srl   $t1, $t3, 2
    and   $t1, $t1, $s4
    and   $t2, $t3, $s4
    addu  $t3, $t1, $t2        # 4位组

    srl   $t1, $t3, 4
    and   $t1, $t1, $s5
    and   $t2, $t0, $s5
    addu  $t3, $t1, $t2        # 8位组：每字节 ≤ 8

    srl   $t1, $t3, 16
    addu  $t3, $t3, $t1        # 低16位 = (b2+b3)<<8 | (b0+b1)
    srl   $t1, $t3, 8
    addu  $t3, $t3, $t1        # 低8位 = 总和 ≤ 32
    andi  $t3, $t3, 0xFF       # t0 = popcount(v)
    sw $t3,0($s2)

    j loop
    addiu $s2,$s2,4
    

#v1 = 32 - v0   #-1
#res = v1 + v0 = -(32-x) + x = 2x - 32 
    
end:
    jr    $ra
    ori   $zero, $zero, 0      # nop
