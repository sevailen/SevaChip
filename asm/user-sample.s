.set noreorder
.set noat
.globl __start
.section text

__start:
.text
    lui $s0, 0x8040     # s0 = 0x80400000
    lui $s1, 0x8050     # s1 = 0x80500000
    lui $s2, 0x8050     # s2 = 0x80500000
    lui $t6, 0xfffe     
    ori $t6, $t6, 1     # t6 = 0xfffe0001
    ori $v1, $zero, 0xffff    # v1 = 0xffff

loop1:
    beq $s0, $s1, end
    lw $v0, 0($s0)          # v0 = n
    sltu $t5, $v0, $t6   # v0 < t6
    bne $t5, $zero, init
    addiu $s0, $s0, 4
    sw $v1, 0($s2)
    j loop1
    addiu $s2, $s2, 4
init:
    xor $t0, $t0, $t0    # t0 = l
    addiu $t1, $v1, 0    # t1 = r
loop2:
    sltu $t5, $t1, $t0  # r < l
    beq $zero, $t5, stat1
    addu $t2, $t0, $t1  
    sw $t1, 0($s2)
    j loop1
    addiu $s2, $s2, 4
stat1:    
    srl $t2, $t2, 1         # t2 = mid
    mul $t3, $t2, $t2   # t3 = temp
    bne $t3, $v0, stat2       # temp == n
    sltu $t5, $v0, $t3      # n < temp
    sw $t2, 0($s2)      
    j loop1
    addiu $s2, $s2, 4
stat2:
    beq $t5, $zero, stat3
    ori $zero, $zero, 0
    j loop2
    addiu $t1, $t1, -1
stat3:
    addiu $t0, $t0, 1
    j loop2
    ori $zero, $zero, 0
end:
    jr  $ra
    ori $zero, $zero, 0 # nop


