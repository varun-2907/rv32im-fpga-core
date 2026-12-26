lui x1, 0x80000       # Minimum signed 32-bit value.
addi x2, zero, -1     # Minus-one divisor.
div x3, x1, x2        # Signed division overflow case.
rem x4, x1, x2        # Signed remainder overflow case.
divu x5, x1, x2       # Unsigned division.
remu x6, x1, x2       # Unsigned remainder.
addi x7, zero, 7      # Positive signed operand.
addi x8, zero, -3     # Negative signed operand.
div x9, x7, x8        # Signed positive divided by negative.
rem x10, x7, x8       # Signed remainder.
addi x11, zero, 0     # Memory base address.
addi x12, zero, 0x55  # Test byte pattern.
sw x12, 0(x11)        # Store a word.
lw x13, 0(x11)        # Read it back.
beq x13, x12, taken
addi x14, zero, 99
taken:
addi x14, zero, 1
blt x8, x7, signed_taken
addi x15, zero, 99
signed_taken:
bltu x7, x8, unsigned_taken
addi x16, zero, 99
unsigned_taken:
addi x16, zero, 1
ecall
