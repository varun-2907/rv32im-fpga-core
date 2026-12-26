addi x1,x0,1 # Loop increment.
addi x2,x0,5 # Loop limit.
addi x3,x0,0 # Accumulator.
loop:
add x3,x3,x1  # Add current increment.
addi x1,x1,1  # Advance the counter.
beq x1,x2,end # Exit when the counter reaches five.
beq x0,x0,loop # Repeat while below the limit.
end:
addi x4,x3,0
nop
