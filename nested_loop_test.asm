addi x1, zero, 3 # Outer-loop counter.
addi x2, zero, 3 # Inner-loop counter.
addi x3, zero, 0 # Shared loop result.
outer:
addi x4, zero, 3
inner:
addi x3, x3, 1
addi x4, x4, -1
bne x4, zero, inner
addi x2, x2, -1
bne x2, zero, outer
ecall
