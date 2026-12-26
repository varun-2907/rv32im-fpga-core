addi x1, x0, 20 # Address 20.
addi x2, x0, 42 # Value 42.
sw x2, 0(x1)    # Store the value.
lw x3, 0(x1)    # Load it back.
add x4, x3, x2  # Test use of the loaded value.
nop
nop
nop
nop
