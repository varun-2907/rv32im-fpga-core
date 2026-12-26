lui x1,0x10000  # MMIO base address.
addi x2,x0,165  # LED pattern 0xA5.
addi x7,x0,100  # Dividend for the I/O test.
addi x8,x0,3    # Divisor for the I/O test.
div x9,x7,x8    # Exercise division beside MMIO.
addi x3,x1,20   # Switch-register address.
lw x4,0(x3)     # Read switch state.
sw x2,16(x1)    # Write the LED pattern.
nop
