# LED marker: all LEDs on indicates that the program has started.
lui x23, 0x10000
addi x24, zero, 255
sw x24, 16(x23)

# Matrix bases: A at byte 0, B at byte 16, and C at byte 32.
addi x10, zero, 0
addi x11, zero, 16
addi x12, zero, 32
addi x22, zero, 2

# Load A = [[1, 2], [3, 4]] into data memory.
addi x5, zero, 1
sw x5, 0(x10)
addi x5, zero, 2
sw x5, 4(x10)
addi x5, zero, 3
sw x5, 8(x10)
addi x5, zero, 4
sw x5, 12(x10)

# Load B = [[5, 6], [7, 8]] into data memory.
addi x5, zero, 5
sw x5, 0(x11)
addi x5, zero, 6
sw x5, 4(x11)
addi x5, zero, 7
sw x5, 8(x11)
addi x5, zero, 8
sw x5, 12(x11)

# Outer loop selects each row of C.
addi x13, zero, 0
outer_i:
# Middle loop selects each column and clears its accumulator.
addi x14, zero, 0
outer_j:
addi x16, zero, 0
addi x15, zero, 0

# Inner loop loads A[i][k] and B[k][j], multiplies, and accumulates.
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

# Store C[i][j], then show this completed result on the LEDs.
slli x17, x13, 1
add x17, x17, x14
slli x17, x17, 2
add x17, x12, x17
sw x16, 0(x17)
sw x16, 16(x23)

# Advance to the next column, then the next row.
addi x14, x14, 1
blt x14, x22, outer_j
addi x13, x13, 1
blt x13, x22, outer_i

# Stop after all four result values have been displayed.
ecall
