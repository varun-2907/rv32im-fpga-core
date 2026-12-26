#!/usr/bin/env python3
"""Convert a zero-based little-endian RISC-V binary into $readmemh words."""
import argparse
from pathlib import Path


def convert(data):
    padded = data + bytes((-len(data)) % 4)
    return [
        int.from_bytes(padded[offset:offset + 4], "little")
        for offset in range(0, len(padded), 4)
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_bin", type=Path)
    parser.add_argument("output_mem", type=Path)
    parser.add_argument(
        "--max-words",
        type=int,
        default=8192,
        help="reject images larger than this many words (default: %(default)s)",
    )
    args = parser.parse_args()

    data = args.input_bin.read_bytes()
    if not data:
        parser.error("input binary is empty")
    words = convert(data)
    if args.max_words < 1 or len(words) > args.max_words:
        parser.error(
            f"image has {len(words)} words; allowed maximum is {args.max_words}"
        )
    args.output_mem.parent.mkdir(parents=True, exist_ok=True)
    args.output_mem.write_text(
        "".join(f"{word:08x}\n" for word in words),
        encoding="ascii",
    )
    print(f"Converted {len(words)} words -> {args.output_mem}")


if __name__ == "__main__":
    main()
