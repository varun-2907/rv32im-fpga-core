addi x1,x0,10 # First operand.
addi x2,x0,20 # Second operand.
add x3,x1,x2  # Arithmetic sum.
sub x4,x3,x1  # Arithmetic difference.
and x5,x4,x2  # Bitwise AND.
or x6,x5,x1   # Bitwise OR.
xor x7,x6,x3  # Bitwise XOR.
sw x7,0(x0)
lw x8,0(x0)
add x9,x8,x1
addi x10,x0,30
beq x9,x10,skip
addi x11,x0,99
skip:
addi x12,x0,15
addi x13,x0,15
beq x12,x13,target
addi x14,x0,88
target:
nop
addi x15,x0,123
