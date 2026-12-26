addi x1, x0, 1     # First equal operand.
addi x2, x0, 1     # Second equal operand.
beq x1, x2, loop   # Jump past skipped instructions.
addi x3, x0, 99    # This instruction should be skipped.
addi x4, x0, 99    # This instruction should be skipped.
loop:
addi x5, x0, 7
beq x5, x5, done
addi x6, x0, 99
done:
addi x7, x0, 8
nop
nop
nop
