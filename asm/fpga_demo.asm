lui t0,0x10000  # MMIO base address.
addi t1,zero,65 # Character value for the LED test.
sw t1,0(t0)     # Store a byte value to the data address.
addi t1,zero,90 # Value for the LED register.
sw t1,16(t0)    # Set the board LEDs.
loop:
lw t2,20(t0)    # Read the switch register.
sw t2,16(t0)    # Mirror switches onto LEDs.
jal zero,loop   # Repeat the switch loop.
