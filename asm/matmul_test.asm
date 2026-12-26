addi x10, zero, 0
addi x11, zero, 16
addi x12, zero, 32
addi x22, zero, 2

addi x5, zero, 1
sw x5, 0(x10)
addi x5, zero, 2
sw x5, 4(x10)
addi x5, zero, 3
sw x5, 8(x10)
addi x5, zero, 4
sw x5, 12(x10)

addi x5, zero, 5
sw x5, 0(x11)
addi x5, zero, 6
sw x5, 4(x11)
addi x5, zero, 7
sw x5, 8(x11)
addi x5, zero, 8
sw x5, 12(x11)

addi x13, zero, 0
outer_i:
addi x14, zero, 0
outer_j:
addi x16, zero, 0
addi x15, zero, 0
inner_k:
slli x17, x13, 1
add x17, x17, x15
slli x17, x17, 2
add x17, x10, x17
lw x18, 0(x17)
slli x19, x15, 1
add x19, x19, x14
slli x19, x19, 2
add x19, x11, x19
lw x20, 0(x19)
mul x21, x18, x20
add x16, x16, x21
addi x15, x15, 1
blt x15, x22, inner_k
slli x17, x13, 1
add x17, x17, x14
slli x17, x17, 2
add x17, x12, x17
sw x16, 0(x17)
addi x14, x14, 1
blt x14, x22, outer_j
addi x13, x13, 1
blt x13, x22, outer_i
ecall
