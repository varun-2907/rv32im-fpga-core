# Arithmetic and comparison setup
addi x1,x0,-12  # Negative signed operand.
addi x2,x0,5    # Positive operand.
sll x3,x2,x0    # Shift left by zero.
slt x4,x1,x2
sltu x5,x1,x2
srli x6,x1,1
srai x7,x1,1
mul x8,x1,x2
mulh x9,x1,x2
mulhsu x10,x1,x2
mulhu x11,x1,x2
div x12,x1,x2
rem x13,x1,x2
divu x14,x1,x0
remu x15,x1,x0
lui x16,0x12345
sw x1,0(x0)
lb x17,0(x0)
lbu x18,0(x0)
lh x19,0(x0)
lhu x20,0(x0)
sb x2,1(x0)
sh x2,2(x0)
lbu x21,1(x0)
lhu x22,2(x0)
addi x23,x0,1
beq x23,x0,fail
bne x23,x0,branch_ok
fail:
addi x24,x0,99
branch_ok:
blt x1,x2,signed_ok
addi x24,x0,98
signed_ok:
bge x2,x1,signed_ge_ok
addi x24,x0,97
signed_ge_ok:
bltu x1,x2,unexpected
bgeu x1,x2,unsigned_ok
unexpected:
addi x24,x0,96
unsigned_ok:
jal x25,jal_target
addi x24,x0,95
jal_target:
addi x26,x25,0
auipc x27,0
addi x27,x27,16
jalr x28,0(x27)
addi x24,x0,94
jalr_target:
addi x29,x28,0
lui x30,0x80000
addi x31,x0,-1
div x24,x30,x31
rem x27,x30,x31
nop
