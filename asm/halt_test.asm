addi x1,x0,1 # Set a value before halt.
ecall        # Stop the processor.
addi x1,x0,2 # This instruction should never execute.
nop
