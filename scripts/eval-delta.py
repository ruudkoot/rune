#!/usr/bin/env python3
"""Extract eval-layer unit files not already present in the support layer."""

import os
import shutil
import struct
import sys


def read_unit_id(path: str) -> str:
    with open(path, "rb") as f:
        data = f.read()
    name_len = struct.unpack("<I", data[16:20])[0]
    return data[20 : 20 + name_len].decode("utf-8")


def resolve_unit(layer_dir: str, line: str) -> str:
    if os.path.exists(line):
        return line
    cand = os.path.join(layer_dir, line)
    if os.path.exists(cand):
        return cand
    return os.path.join(layer_dir, os.path.basename(line))


def main(argv: list[str]) -> int:
    if len(argv) != 4:
        sys.stderr.write("usage: eval-delta.py SUPPORT_DIR STAGE_DIR OUT_DIR\n")
        return 2
    sup_dir, stg_dir, out_dir = argv[1:4]

    with open(os.path.join(sup_dir, "units"), "r", encoding="utf-8") as f:
        sup_lines = [line.strip() for line in f if line.strip()]
    sup_ids = {read_unit_id(resolve_unit(sup_dir, line)) for line in sup_lines}

    with open(os.path.join(stg_dir, "units"), "r", encoding="utf-8") as f:
        stg_lines = [line.strip() for line in f if line.strip()]

    kept: list[str] = []
    for line in stg_lines:
        src = resolve_unit(stg_dir, line)
        if read_unit_id(src) not in sup_ids:
            base = os.path.basename(src)
            kept.append(base)
            shutil.copy2(src, os.path.join(out_dir, base))

    with open(os.path.join(out_dir, "units"), "w", encoding="utf-8") as f:
        f.write("".join(k + "\n" for k in kept))

    if not kept:
        raise AssertionError("empty eval delta layer")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
