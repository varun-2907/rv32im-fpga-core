#!/usr/bin/env python3
"""Reads RV32IM assembly from a text file and turns it into 32-bit machine words."""
import re
import sys

OP_LOAD = 0b0000011    # Load operations from memory.
OP_IMM = 0b0010011     # Operations with a register and a 12-bit immediate.
OP_AUIPC = 0b0010111   # Add an upper immediate to the program counter.
OP_STORE = 0b0100011   # Store operations into memory.
OP_REG = 0b0110011     # Register-to-register arithmetic and logic.
OP_LUI = 0b0110111     # Load a 20-bit upper immediate.
OP_BRANCH = 0b1100011  # Conditional PC-relative branches.
OP_JALR = 0b1100111    # Register-based jump and link.
OP_JAL = 0b1101111     # PC-relative jump and link.
OP_MISC_MEM = 0b0001111 # Fence-family memory ordering operations.

ABI_REGS = { # Maps assembly register names to RV32 register indices.
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4,
    "t0": 5, "t1": 6, "t2": 7, "s0": 8, "fp": 8, "s1": 9,
    "a0": 10, "a1": 11, "a2": 12, "a3": 13, "a4": 14, "a5": 15,
    "a6": 16, "a7": 17, "s2": 18, "s3": 19, "s4": 20, "s5": 21,
    "s6": 22, "s7": 23, "s8": 24, "s9": 25, "s10": 26, "s11": 27,
    "t3": 28, "t4": 29, "t5": 30, "t6": 31,
}

R_INSTRUCTIONS = { # Maps register instructions to funct7 and funct3 fields.
    "add": (0b0000000, 0b000),
    "sub": (0b0100000, 0b000),
    "sll": (0b0000000, 0b001),
    "slt": (0b0000000, 0b010),
    "sltu": (0b0000000, 0b011),
    "xor": (0b0000000, 0b100),
    "srl": (0b0000000, 0b101),
    "sra": (0b0100000, 0b101),
    "or": (0b0000000, 0b110),
    "and": (0b0000000, 0b111),
    "mul": (0b0000001, 0b000),
    "mulh": (0b0000001, 0b001),
    "mulhsu": (0b0000001, 0b010),
    "mulhu": (0b0000001, 0b011),
    "div": (0b0000001, 0b100),
    "divu": (0b0000001, 0b101),
    "rem": (0b0000001, 0b110),
    "remu": (0b0000001, 0b111),
}

I_INSTRUCTIONS = { # Maps immediate arithmetic instructions to funct3 and an extension field.
    "addi": (0b000, 0),
    "slti": (0b010, 0),
    "sltiu": (0b011, 0),
    "xori": (0b100, 0),
    "ori": (0b110, 0),
    "andi": (0b111, 0),
}

BRANCH_INSTRUCTIONS = { # Maps branch names to their funct3 values.
    "beq": 0b000,
    "bne": 0b001,
    "blt": 0b100,
    "bge": 0b101,
    "bltu": 0b110,
    "bgeu": 0b111,
}

LOAD_INSTRUCTIONS = { # Maps load names to their funct3 values.
    "lb": 0b000, "lh": 0b001, "lw": 0b010,
    "lbu": 0b100, "lhu": 0b101,
}
STORE_INSTRUCTIONS = {"sb": 0b000, "sh": 0b001, "sw": 0b010}


def reg(token): # Converts an ABI name or numeric x-register name to an index.
    token = token.strip().lower()
    if token in ABI_REGS:
        return ABI_REGS[token]
    if re.fullmatch(r"x([0-9]|[12][0-9]|3[01])", token):
        return int(token[1:])
    raise ValueError(f"Bad register name: {token}")


def imm_val(token): # Parses decimal or base-prefixed assembly integers.
    return int(token.strip(), 0)


def require_signed(value, bits, name): # Checks a signed immediate range before encoding.
    low, high = -(1 << (bits - 1)), (1 << (bits - 1)) - 1
    if not low <= value <= high:
        raise ValueError(f"{name} must be between {low} and {high}: {value}")


def encode_r(funct7, rs2, rs1, funct3, rd): # Builds an R-type 32-bit instruction.
    return (funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | OP_REG


def encode_i(imm, rs1, funct3, rd, opcode=OP_IMM): # Builds an I-type instruction.
    require_signed(imm, 12, "I-type immediate")
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode


def encode_s(imm, rs2, rs1, funct3): # Builds an S-type store instruction.
    require_signed(imm, 12, "S-type immediate")
    encoded = imm & 0xFFF
    return (((encoded >> 5) << 25) | (rs2 << 20) | (rs1 << 15) |
            (funct3 << 12) | ((encoded & 0x1F) << 7) | OP_STORE)


def encode_b(imm, rs2, rs1, funct3): # Builds a PC-relative B-type branch.
    if imm & 3:
        raise ValueError("branch offset must be 4-byte aligned for this core")
    require_signed(imm, 13, "branch offset")
    return (((imm >> 12 & 1) << 31) | ((imm >> 5 & 0x3F) << 25) |
            (rs2 << 20) | (rs1 << 15) | (funct3 << 12) |
            ((imm >> 1 & 0xF) << 8) | ((imm >> 11 & 1) << 7) | OP_BRANCH)


def encode_j(imm, rd): # Builds a J-type jump instruction.
    if imm & 3:
        raise ValueError("jump offset must be 4-byte aligned for this core")
    require_signed(imm, 21, "jump offset")
    return (((imm >> 20 & 1) << 31) | ((imm >> 1 & 0x3FF) << 21) |
            ((imm >> 11 & 1) << 20) | ((imm >> 12 & 0xFF) << 12) |
            (rd << 7) | OP_JAL)


def parse_offset_reg(token): # Parses an operand such as 4(x5).
    match = re.fullmatch(r"\s*([+-]?(?:0[xX][0-9a-fA-F]+|[0-9]+))\(([^()]+)\)\s*", token)
    if not match:
        raise ValueError(f"Bad offset(reg) operand: {token}")
    return imm_val(match.group(1)), reg(match.group(2))


def _check_count(mnemonic, operands, expected): # Confirms the assembler received the expected operand count.
    if len(operands) != expected:
        raise ValueError(f"{mnemonic} expects {expected} operand(s), got {len(operands)}")


def assemble(lines): # Converts source lines into (assembly text, machine word) pairs.
    # The first pass collects labels and replaces comments, so branch targets
    # can be resolved without depending on the order of labels in the file.
    cleaned = [] # Instruction lines paired with byte addresses.
    labels = {}  # Assembly labels mapped to byte addresses.
    address = 0  # Byte address of the next instruction.
    for raw in lines:
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        label_match = re.match(r"^([A-Za-z_.$][\w.$]*):(?:\s*(.*))?$", line)
        if label_match:
            label, line = label_match.groups()
            if not re.fullmatch(r"[A-Za-z_.$][\w.$]*", label):
                raise ValueError(f"Invalid label: {label}")
            if label in labels:
                raise ValueError(f"Duplicate label: {label}")
            labels[label] = address
            if not line:
                continue
        cleaned.append((address, line))
        address += 4

    machine_code = []
    for address, line in cleaned:
        parts = re.split(r"[\s,]+", line.strip())
        mnemonic, operands = parts[0].lower(), parts[1:]
        if mnemonic in R_INSTRUCTIONS:
            _check_count(mnemonic, operands, 3)
            funct7, funct3 = R_INSTRUCTIONS[mnemonic]
            rd, rs1, rs2 = reg(operands[0]), reg(operands[1]), reg(operands[2])
            instruction = encode_r(funct7, rs2, rs1, funct3, rd)
        elif mnemonic in I_INSTRUCTIONS:
            _check_count(mnemonic, operands, 3)
            funct3, _ = I_INSTRUCTIONS[mnemonic]
            rd, rs1, imm = reg(operands[0]), reg(operands[1]), imm_val(operands[2])
            instruction = encode_i(imm, rs1, funct3, rd)
        elif mnemonic in ("slli", "srli", "srai"):
            _check_count(mnemonic, operands, 3)
            rd, rs1, shamt = reg(operands[0]), reg(operands[1]), imm_val(operands[2])
            if not 0 <= shamt < 32:
                raise ValueError(f"shift amount must be between 0 and 31: {shamt}")
            funct3 = 0b001 if mnemonic == "slli" else 0b101
            funct7 = 0b0100000 if mnemonic == "srai" else 0
            instruction = ((funct7 << 25) | (shamt << 20) | (rs1 << 15) |
                           (funct3 << 12) | (rd << 7) | OP_IMM)
        elif mnemonic in LOAD_INSTRUCTIONS:
            _check_count(mnemonic, operands, 2)
            rd = reg(operands[0])
            offset, rs1 = parse_offset_reg(operands[1])
            instruction = encode_i(offset, rs1, LOAD_INSTRUCTIONS[mnemonic], rd, OP_LOAD)
        elif mnemonic in STORE_INSTRUCTIONS:
            _check_count(mnemonic, operands, 2)
            rs2 = reg(operands[0])
            offset, rs1 = parse_offset_reg(operands[1])
            instruction = encode_s(offset, rs2, rs1, STORE_INSTRUCTIONS[mnemonic])
        elif mnemonic in BRANCH_INSTRUCTIONS:
            _check_count(mnemonic, operands, 3)
            rs1, rs2 = reg(operands[0]), reg(operands[1])
            target = operands[2]
            offset = labels[target] - address if target in labels else imm_val(target)
            instruction = encode_b(offset, rs2, rs1, BRANCH_INSTRUCTIONS[mnemonic])
        elif mnemonic in ("lui", "auipc"):
            _check_count(mnemonic, operands, 2)
            rd, upper = reg(operands[0]), imm_val(operands[1])
            if not 0 <= upper <= 0xFFFFF:
                raise ValueError(f"U-type immediate must be between 0 and 1048575: {upper}")
            opcode = OP_LUI if mnemonic == "lui" else OP_AUIPC
            instruction = (upper << 12) | (rd << 7) | opcode
        elif mnemonic == "jal":
            if len(operands) == 1:
                rd, target = 1, operands[0]
            else:
                _check_count(mnemonic, operands, 2)
                rd, target = reg(operands[0]), operands[1]
            offset = labels[target] - address if target in labels else imm_val(target)
            instruction = encode_j(offset, rd)
        elif mnemonic == "jalr":
            if len(operands) == 2:
                rd = reg(operands[0])
                offset, rs1 = parse_offset_reg(operands[1])
            else:
                _check_count(mnemonic, operands, 3)
                rd, rs1, offset = reg(operands[0]), reg(operands[1]), imm_val(operands[2])
            instruction = encode_i(offset, rs1, 0b000, rd, OP_JALR)
        elif mnemonic == "fence":
            if operands:
                raise ValueError("fence currently accepts no operands")
            instruction = (0b0000 << 28) | (0b1111 << 24) | (0b1111 << 20) | OP_MISC_MEM
        elif mnemonic in ("ecall", "ebreak"):
            _check_count(mnemonic, operands, 0)
            instruction = 0x00000073 if mnemonic == "ecall" else 0x00100073
        elif mnemonic == "nop":
            _check_count(mnemonic, operands, 0)
            instruction = encode_i(0, 0, 0, 0)
        else:
            raise ValueError(f"Unknown mnemonic: {mnemonic}")

        machine_code.append((line, instruction))

    return machine_code


def main():
    if len(sys.argv) != 3:
        print("Usage: python tools/assemble.py <input.asm> <output.mem>")
        sys.exit(1)

    with open(sys.argv[1], encoding="utf-8") as source:
        lines = source.readlines()
    try:
        machine_code = assemble(lines)
    except ValueError as error:
        print(f"ASSEMBLY ERROR: {error}")
        sys.exit(1)

    with open(sys.argv[2], "w", encoding="ascii") as output:
        for _, instruction in machine_code:
            output.write(f"{instruction:08X}\n")

    print(f"Assembled {len(machine_code)} instructions -> {sys.argv[2]}")
    for line, instruction in machine_code:
        print(f"  {instruction:08X}   {line}")


if __name__ == "__main__":
    main()
