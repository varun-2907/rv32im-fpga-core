addi x1,x0,1 # Misaligned base address.
lw x2,0(x1)  # This word load should fault.
addi x3,x0,9 # Instruction after the fault.
nop
