#!/usr/bin/env python3
"""Deterministic astronomical data-table provenance pipeline for lib/astro.

Fetches official upstream astronomical catalogs/series into build/astro-upstream/
(if missing), verifies SHA-256 digests against tools/astro/checksums.sha256,
and generates:
  - lib/astro/astro_iau2000a_data.sml
  - lib/astro/astro_vsop87_data.sml
  - lib/astro/astro_elp2000_data.sml
  - tests/lib/astro/fixtures/bright_stars.tsv
"""

from __future__ import annotations

import argparse
import base64
import gzip
import hashlib
import os
from pathlib import Path
import re
import struct
import sys
import urllib.request


ERFA_NUT00A_URL = "https://raw.githubusercontent.com/liberfa/erfa/master/src/nut00a.c"
IMCCE_VSOP87_BASE = "https://ftp.imcce.fr/pub/ephem/planets/vsop87/"
IMCCE_ELP82B_BASE = "https://ftp.imcce.fr/pub/ephem/moon/elp82b/"
CFA_BSC5_BASE = "https://vizier.cfa.harvard.edu/ftp/cats/V/50/"

VSOP87_BODIES = [
    ("Sun", "sun"),
    ("Mercury", "mer"),
    ("Venus", "ven"),
    ("Earth", "ear"),
    ("Mars", "mar"),
    ("Jupiter", "jup"),
    ("Saturn", "sat"),
    ("Uranus", "ura"),
    ("Neptune", "nep"),
]

UPSTREAM_FILES: dict[str, str] = {
    "erfa/nut00a.c": ERFA_NUT00A_URL,
    "vsop87/README": IMCCE_VSOP87_BASE + "README",
    "vsop87/vsop87.doc": IMCCE_VSOP87_BASE + "vsop87.doc",
    "vsop87/vsop87.chk": IMCCE_VSOP87_BASE + "vsop87.chk",
    "vsop87/vsop87.f": IMCCE_VSOP87_BASE + "vsop87.f",
    **{f"vsop87/VSOP87E.{ext}": f"{IMCCE_VSOP87_BASE}VSOP87E.{ext}" for _, ext in VSOP87_BODIES},
    "elp82b/README": IMCCE_ELP82B_BASE + "README",
    "elp82b/elp82b_1": IMCCE_ELP82B_BASE + "elp82b_1",
    "elp82b/elp82b_2": IMCCE_ELP82B_BASE + "elp82b_2",
    **{f"elp82b/ELP{i}": f"{IMCCE_ELP82B_BASE}ELP{i}" for i in range(1, 37)},
    "bsc5/ReadMe": CFA_BSC5_BASE + "ReadMe",
    "bsc5/catalog.gz": CFA_BSC5_BASE + "catalog.gz",
}

CHUNK_RAW_BYTES = 42000  # Multiple of 3 => 56,000 Base64 chars (< 60 KB per SML literal)
B64_WRAP_COLS = 76


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            buf = f.read(65536)
            if not buf:
                break
            h.update(buf)
    return h.hexdigest()


def ensure_upstream(upstream_dir: Path, fetch_missing: bool) -> None:
    for rel, url in sorted(UPSTREAM_FILES.items()):
        dest = upstream_dir / rel
        if dest.exists():
            continue
        if not fetch_missing:
            raise FileNotFoundError(f"Missing upstream file {dest} (run without --no-fetch to download)")
        dest.parent.mkdir(parents=True, exist_ok=True)
        print(f"Fetching {url} -> {dest}", file=sys.stderr)
        req = urllib.request.Request(url, headers={"User-Agent": "rune-astro-gen-tables/1.0"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            data = resp.read()
        tmp = dest.with_suffix(dest.suffix + ".tmp")
        tmp.write_bytes(data)
        tmp.replace(dest)


def write_checksums(upstream_dir: Path, manifest_path: Path) -> dict[str, str]:
    digests: dict[str, str] = {}
    lines: list[str] = []
    for rel in sorted(UPSTREAM_FILES.keys()):
        p = upstream_dir / rel
        if not p.is_file():
            raise FileNotFoundError(f"Missing upstream file for manifest: {p}")
        d = sha256_file(p)
        digests[rel] = d
        lines.append(f"{d}  {rel}\n")
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text("".join(lines), encoding="ascii")
    return digests


def verify_checksums(upstream_dir: Path, manifest_path: Path) -> dict[str, str]:
    if not manifest_path.is_file():
        raise FileNotFoundError(
            f"Missing SHA-256 manifest {manifest_path}; run with --bootstrap-checksums to create it"
        )
    expected: dict[str, str] = {}
    for lineno, raw in enumerate(manifest_path.read_text(encoding="ascii").splitlines(), start=1):
        if not raw.strip():
            continue
        m = re.fullmatch(r"([0-9a-f]{64})  (.+)", raw)
        if not m:
            raise ValueError(f"{manifest_path}:{lineno}: malformed sha256sum line")
        digest, rel = m.group(1), m.group(2)
        if rel in expected:
            raise ValueError(f"{manifest_path}:{lineno}: duplicate entry {rel}")
        expected[rel] = digest

    missing_in_manifest = sorted(set(UPSTREAM_FILES.keys()) - set(expected.keys()))
    if missing_in_manifest:
        raise ValueError(f"{manifest_path}: missing required upstream files: {missing_in_manifest}")

    actual: dict[str, str] = {}
    for rel in sorted(expected.keys()):
        p = upstream_dir / rel
        if not p.is_file():
            raise FileNotFoundError(f"Missing cached upstream file: {p}")
        got = sha256_file(p)
        if got != expected[rel]:
            raise ValueError(
                f"SHA-256 mismatch for {p}: expected {expected[rel]}, got {got}"
            )
        actual[rel] = got
    return actual


def format_b64_chunks(raw: bytes, indent: str = "    ") -> str:
    """Format raw bytes as a list of Base64 string literals, each <= 56 KB."""
    if not raw:
        return '""'
    parts: list[str] = []
    for off in range(0, len(raw), CHUNK_RAW_BYTES):
        chunk = raw[off : off + CHUNK_RAW_BYTES]
        b64 = base64.b64encode(chunk).decode("ascii")
        lines = [b64[i : i + B64_WRAP_COLS] for i in range(0, len(b64), B64_WRAP_COLS)]
        if len(lines) == 1:
            parts.append(f'{indent}"{lines[0]}"')
        else:
            joined = f"\\\n{indent}\\".join(lines)
            parts.append(f'{indent}"{joined}"')
    if len(parts) == 1:
        return parts[0].lstrip()
    return "(String.concat [\n" + ",\n".join(parts) + f"\n{indent[:-2]}])"


def assert_pure_ascii(text: str, label: str) -> None:
    try:
        text.encode("ascii")
    except UnicodeEncodeError as e:
        raise ValueError(f"Non-ASCII character in generated {label}: {e}") from e


def generate_iau2000a(upstream_dir: Path, digests: dict[str, str], out_path: Path) -> tuple[int, int]:
    src = (upstream_dir / "erfa/nut00a.c").read_text(encoding="ascii")
    m_ls = re.search(r"xls\[\]\s*=\s*\{(.*?)\};", src, re.S)
    m_pl = re.search(r"xpl\[\]\s*=\s*\{(.*?)\};", src, re.S)
    if not m_ls or not m_pl:
        raise ValueError("Could not locate xls[] or xpl[] in erfa/nut00a.c")

    ls_rows = re.findall(r"\{([^}]+)\}", m_ls.group(1))
    pl_rows = re.findall(r"\{([^}]+)\}", m_pl.group(1))
    if len(ls_rows) != 678 or len(pl_rows) != 687:
        raise ValueError(f"Unexpected nut00a term counts: NLS={len(ls_rows)}, NPL={len(pl_rows)}")

    ls_buf = bytearray()
    for r in ls_rows:
        p = [x.strip() for x in r.split(",")]
        if len(p) != 11:
            raise ValueError(f"Unexpected xls row: {r}")
        ints = [int(x) for x in p[:5]]
        floats = [float(x) for x in p[5:]]
        for v in ints:
            if not (-128 <= v <= 127):
                raise ValueError(f"xls multiplier out of Int8 range: {v}")
        ls_buf.extend(struct.pack("<5b6d", *ints, *floats))

    pl_buf = bytearray()
    for r in pl_rows:
        p = [x.strip() for x in r.split(",")]
        if len(p) != 17:
            raise ValueError(f"Unexpected xpl row: {r}")
        ints = [int(x) for x in p[:13]]
        coeffs = [int(x) for x in p[13:]]
        for v in ints:
            if not (-128 <= v <= 127):
                raise ValueError(f"xpl multiplier out of Int8 range: {v}")
        for c in coeffs:
            if not (-32768 <= c <= 32767):
                raise ValueError(f"xpl coeff out of Int16 range: {c}")
        pl_buf.extend(struct.pack("<13b4h", *ints, *coeffs))

    ls_b64 = format_b64_chunks(bytes(ls_buf), indent="      ")
    pl_b64 = format_b64_chunks(bytes(pl_buf), indent="      ")
    sha_prefix = digests["erfa/nut00a.c"][:16]

    sml = f"""(* Generated by tools/astro/gen_tables.py; do not edit.

   IAU 2000A luni-solar (678 terms) and planetary (687 terms) nutation series.
   Upstream provenance (SHA-256 prefix):
     {sha_prefix}  erfa/nut00a.c (liberfa/erfa)

   Coefficients `sp`, `spt`, `cp`, `ce`, `cet`, `se` are in units of
   0.1 microarcsecond (and 0.1 microarcsecond / Julian century for `spt`, `cet`),
   matching ERFA `eraNut00a` verbatim.

   Area: Science and engineering *)
structure AstroIau2000aData =
struct
  type luni_solar_term = {{
    nl : int,
    nlp : int,
    nf : int,
    nd : int,
    nom : int,
    sp : real,
    spt : real,
    cp : real,
    ce : real,
    cet : real,
    se : real
  }}

  type planetary_term = {{
    nl : int,
    nf : int,
    nd : int,
    nom : int,
    nme : int,
    nve : int,
    nea : int,
    nma : int,
    nju : int,
    nsa : int,
    nur : int,
    nne : int,
    npa : int,
    sp : real,
    cp : real,
    se : real,
    ce : real
  }}

  val luniSolarCount : int = {len(ls_rows)}
  val planetaryCount : int = {len(pl_rows)}

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cache = ref NONE
    in
      fn () =>
        case !cache of
          SOME v => v
        | NONE =>
            let
              val v = build ()
            in
              cache := SOME v;
              v
            end
    end

  fun decodeB64 (s : string) : Word8Vector.vector =
    case Base64.decode s of
      SOME v => v
    | NONE => raise Fail "AstroIau2000aData: invalid Base64 payload"

  fun decodeLuniSolar (s : string) : luni_solar_term vector =
    let
      val v = decodeB64 s
      val stride = 53
      val n = Word8Vector.length v div stride
    in
      Vector.tabulate (n, fn i =>
        let
          val off = i * stride
        in
          {{
            nl = Binary.getI8 (v, off),
            nlp = Binary.getI8 (v, off + 1),
            nf = Binary.getI8 (v, off + 2),
            nd = Binary.getI8 (v, off + 3),
            nom = Binary.getI8 (v, off + 4),
            sp = BinaryFloat.getF64LE (v, off + 5),
            spt = BinaryFloat.getF64LE (v, off + 13),
            cp = BinaryFloat.getF64LE (v, off + 21),
            ce = BinaryFloat.getF64LE (v, off + 29),
            cet = BinaryFloat.getF64LE (v, off + 37),
            se = BinaryFloat.getF64LE (v, off + 45)
          }}
        end)
    end

  fun decodePlanetary (s : string) : planetary_term vector =
    let
      val v = decodeB64 s
      val stride = 21
      val n = Word8Vector.length v div stride
    in
      Vector.tabulate (n, fn i =>
        let
          val off = i * stride
        in
          {{
            nl = Binary.getI8 (v, off),
            nf = Binary.getI8 (v, off + 1),
            nd = Binary.getI8 (v, off + 2),
            nom = Binary.getI8 (v, off + 3),
            nme = Binary.getI8 (v, off + 4),
            nve = Binary.getI8 (v, off + 5),
            nea = Binary.getI8 (v, off + 6),
            nma = Binary.getI8 (v, off + 7),
            nju = Binary.getI8 (v, off + 8),
            nsa = Binary.getI8 (v, off + 9),
            nur = Binary.getI8 (v, off + 10),
            nne = Binary.getI8 (v, off + 11),
            npa = Binary.getI8 (v, off + 12),
            sp = Real.fromInt (Binary.getI16LE (v, off + 13)),
            cp = Real.fromInt (Binary.getI16LE (v, off + 15)),
            se = Real.fromInt (Binary.getI16LE (v, off + 17)),
            ce = Real.fromInt (Binary.getI16LE (v, off + 19))
          }}
        end)
    end

  val luniSolarTerms : unit -> luni_solar_term vector =
    once (fn () => decodeLuniSolar
      {ls_b64})

  val planetaryTerms : unit -> planetary_term vector =
    once (fn () => decodePlanetary
      {pl_b64})
end
"""
    assert_pure_ascii(sml, str(out_path))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(sml, encoding="ascii")
    return len(ls_rows), len(pl_rows)


def parse_vsop87e_body(path: Path) -> tuple[list[list[list[tuple[float, float, float]]]], int]:
    # buckets[coord 0..2][alpha 0..5] = list of (A, B, C)
    buckets: list[list[list[tuple[float, float, float]]]] = [
        [[] for _ in range(6)] for _ in range(3)
    ]
    total = 0
    lines = path.read_text(encoding="ascii").splitlines()
    idx = 0
    while idx < len(lines):
        hdr = lines[idx]
        idx += 1
        if not hdr.strip():
            continue
        # Fortran header format: 17x,i1,4x,a7,12x,i1,17x,i1,i7
        iv = int(hdr[17:18])
        ic = int(hdr[41:42])
        it = int(hdr[59:60])
        nterms = int(hdr[60:67])
        if iv != 5 or not (1 <= ic <= 3) or not (0 <= it <= 5):
            raise ValueError(f"Unexpected VSOP87E header in {path}: {hdr!r}")
        coord = ic - 1
        for _ in range(nterms):
            tline = lines[idx]
            idx += 1
            # Term columns: 79x, f18.11 (A), f14.11 (B), f20.11 (C)
            a = float(tline[79:97])
            b = float(tline[97:111])
            c = float(tline[111:131])
            buckets[coord][it].append((a, b, c))
            total += 1
    return buckets, total


def generate_vsop87(upstream_dir: Path, digests: dict[str, str], out_path: Path) -> tuple[int, dict[str, int]]:
    body_counts: dict[str, int] = {}
    body_blobs: list[tuple[str, str, bytes]] = []
    prov_lines: list[str] = []
    total_terms = 0

    for ctor, ext in VSOP87_BODIES:
        rel = f"vsop87/VSOP87E.{ext}"
        buckets, nterms = parse_vsop87e_body(upstream_dir / rel)
        body_counts[ctor] = nterms
        total_terms += nterms
        prov_lines.append(f"     {digests[rel][:16]}  {rel} ({nterms} terms)")

        counts_18 = [len(buckets[c][a]) for c in range(3) for a in range(6)]
        buf = bytearray(struct.pack("<18i", *counts_18))
        for c in range(3):
            for a in range(6):
                for (amp, phase, freq) in buckets[c][a]:
                    buf.extend(struct.pack("<3d", amp, phase, freq))
        body_blobs.append((ctor, ext, bytes(buf)))

    provenance = "\n".join(prov_lines)

    body_defs: list[str] = []
    for ctor, ext, raw in body_blobs:
        b64 = format_b64_chunks(raw, indent="      ")
        body_defs.append(
            f"  val data{ctor} : unit -> term vector vector vector =\n"
            f"    once (fn () => decodeBody\n"
            f"      {b64})"
        )

    match_arms = "\n".join(
        f"      {'  ' if i == 0 else '| '}{ctor} => data{ctor} ()"
        for i, (ctor, _, _) in enumerate(body_blobs)
    )
    count_arms = "\n".join(
        f"      {'  ' if i == 0 else '| '}{ctor} => {body_counts[ctor]}"
        for i, (ctor, _, _) in enumerate(body_blobs)
    )
    name_arms = "\n".join(
        f'      {"  " if i == 0 else "| "}{ctor} => "{ctor}"'
        for i, (ctor, _, _) in enumerate(body_blobs)
    )

    body_defs_str = "\n\n".join(body_defs)

    sml = f"""(* Generated by tools/astro/gen_tables.py; do not edit.

   Full untruncated IMCCE VSOP87E (barycentric rectangular X, Y, Z in AU;
   dynamical equinox and ecliptic J2000.0) for Sun and Mercury-Neptune.
   Upstream provenance (SHA-256 prefix):
{provenance}

   Area: Science and engineering *)
structure AstroVsop87Data =
struct
  datatype body =
      Sun
    | Mercury
    | Venus
    | Earth
    | Mars
    | Jupiter
    | Saturn
    | Uranus
    | Neptune

  type term = {{a : real, b : real, c : real}}

  val totalTerms : int = {total_terms}

  fun bodyTermCount (b : body) : int =
    case b of
{count_arms}

  fun bodyName (b : body) : string =
    case b of
{name_arms}

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cache = ref NONE
    in
      fn () =>
        case !cache of
          SOME v => v
        | NONE =>
            let
              val v = build ()
            in
              cache := SOME v;
              v
            end
    end

  fun decodeB64 (s : string) : Word8Vector.vector =
    case Base64.decode s of
      SOME v => v
    | NONE => raise Fail "AstroVsop87Data: invalid Base64 payload"

  fun decodeBody (s : string) : term vector vector vector =
    let
      val v = decodeB64 s
      val counts = Vector.tabulate (18, fn k =>
        Int32.toInt (Binary.getI32LE (v, k * 4)))
      val off = ref 72
      fun readTerm _ : term =
        let
          val p = !off
        in
          off := p + 24;
          {{
            a = BinaryFloat.getF64LE (v, p),
            b = BinaryFloat.getF64LE (v, p + 8),
            c = BinaryFloat.getF64LE (v, p + 16)
          }}
        end
    in
      Vector.tabulate (3, fn c =>
        Vector.tabulate (6, fn a =>
          Vector.tabulate (Vector.sub (counts, c * 6 + a), readTerm)))
    end

{body_defs_str}

  fun series (b : body) : term vector vector vector =
    case b of
{match_arms}
end
"""
    assert_pure_ascii(sml, str(out_path))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(sml, encoding="ascii")
    return total_terms, body_counts


def parse_elp_main(path: Path) -> bytes:
    lines = [l for l in path.read_text(encoding="ascii").splitlines() if l.strip()]
    buf = bytearray()
    for l in lines[1:]:
        # Fortran: 4i3, 2x, f13.5, 6(2x, f10.2)
        ints = [int(l[3 * j : 3 * (j + 1)]) for j in range(4)]
        for v in ints:
            if not (-128 <= v <= 127):
                raise ValueError(f"ELP main int out of Int8 range in {path}: {v}")
        floats = [float(x) for x in l[12:].split()]
        if len(floats) != 7:
            raise ValueError(f"Expected 7 floats in {path}, got {len(floats)}: {l!r}")
        buf.extend(struct.pack("<4b7d", *ints, *floats))
    return bytes(buf)


def parse_elp_pert(path: Path) -> bytes:
    lines = [l for l in path.read_text(encoding="ascii").splitlines() if l.strip()]
    buf = bytearray()
    for l in lines[1:]:
        # Fortran: 5i3, 1x, f9.5, 1x, f9.5 (trailing column is period, ignored by elp82b)
        ints = [int(l[3 * j : 3 * (j + 1)]) for j in range(5)]
        for v in ints:
            if not (-128 <= v <= 127):
                raise ValueError(f"ELP pert int out of Int8 range in {path}: {v}")
        pha = float(l[16:25])
        amp = float(l[26:35])
        buf.extend(struct.pack("<5b2d", *ints, pha, amp))
    return bytes(buf)


def parse_elp_plan(path: Path) -> bytes:
    lines = [l for l in path.read_text(encoding="ascii").splitlines() if l.strip()]
    buf = bytearray()
    for l in lines[1:]:
        # Fortran: 11i3, 1x, f9.5, 1x, f9.5 (trailing column is period, ignored by elp82b)
        ints = [int(l[3 * j : 3 * (j + 1)]) for j in range(11)]
        for v in ints:
            if not (-128 <= v <= 127):
                raise ValueError(f"ELP plan int out of Int8 range in {path}: {v}")
        pha = float(l[34:43])
        amp = float(l[44:53])
        buf.extend(struct.pack("<11b2d", *ints, pha, amp))
    return bytes(buf)


def generate_elp2000(upstream_dir: Path, digests: dict[str, str], out_path: Path) -> int:
    counts: dict[int, int] = {}
    blobs: dict[int, bytes] = {}
    prov_lines: list[str] = []

    for i in range(1, 37):
        rel = f"elp82b/ELP{i}"
        p = upstream_dir / rel
        if i <= 3:
            raw = parse_elp_main(p)
            cnt = len(raw) // 60
        elif i <= 9 or i >= 22:
            raw = parse_elp_pert(p)
            cnt = len(raw) // 21
        else:
            raw = parse_elp_plan(p)
            cnt = len(raw) // 27
        counts[i] = cnt
        blobs[i] = raw
        prov_lines.append(f"     {digests[rel][:16]}  {rel} ({cnt} terms)")

    total_terms = sum(counts.values())
    if total_terms != 37872:
        raise ValueError(f"Unexpected ELP2000-82B total terms: {total_terms} (expected 37872)")

    provenance = "\n".join(prov_lines)

    val_defs: list[str] = []
    for i in range(1, 4):
        b64 = format_b64_chunks(blobs[i], indent="      ")
        val_defs.append(
            f"  val elp{i} : unit -> main_term vector =\n"
            f"    once (fn () => decodeMain\n"
            f"      {b64})"
        )
    for i in list(range(4, 10)) + list(range(22, 37)):
        b64 = format_b64_chunks(blobs[i], indent="      ")
        val_defs.append(
            f"  val elp{i} : unit -> pert_term vector =\n"
            f"    once (fn () => decodePert\n"
            f"      {b64})"
        )
    for i in range(10, 22):
        b64 = format_b64_chunks(blobs[i], indent="      ")
        val_defs.append(
            f"  val elp{i} : unit -> plan_term vector =\n"
            f"    once (fn () => decodePlan\n"
            f"      {b64})"
        )

    main_cases = "\n".join(
        f"      {'  ' if idx == 0 else '| '}{i} => elp{i} ()"
        for idx, i in enumerate(range(1, 4))
    )
    pert_indices = list(range(4, 10)) + list(range(22, 37))
    pert_cases = "\n".join(
        f"      {'  ' if idx == 0 else '| '}{i} => elp{i} ()"
        for idx, i in enumerate(pert_indices)
    )
    plan_cases = "\n".join(
        f"      {'  ' if idx == 0 else '| '}{i} => elp{i} ()"
        for idx, i in enumerate(range(10, 22))
    )
    count_cases = "\n".join(
        f"      {'  ' if idx == 0 else '| '}{i} => {counts[i]}"
        for idx, i in enumerate(range(1, 37))
    )

    val_defs_str = "\n\n".join(val_defs)

    sml = f"""(* Generated by tools/astro/gen_tables.py; do not edit.

   Full untruncated IMCCE ELP2000-82B lunar ephemeris series (ELP1..ELP36,
   37,872 total terms) per Chapront-Touze & Chapront (1983, 1988).
   Upstream provenance (SHA-256 prefix):
{provenance}

   Area: Science and engineering *)
structure AstroElp2000Data =
struct
  (* Main problem term (ELP1..ELP3): Delaunay multipliers (D, l', l, F) and
     amplitude/derivative coefficients in arcsec (ELP1, ELP2) or km (ELP3). *)
  type main_term = {{
    i1 : int, i2 : int, i3 : int, i4 : int,
    a : real, b1 : real, b2 : real, b3 : real, b4 : real, b5 : real, b6 : real
  }}

  (* Perturbation term (ELP4..ELP9, ELP22..ELP36): zeta multiplier `iz`,
     Delaunay multipliers `(i1..i4)`, phase `pha` (deg), and amplitude `amp`. *)
  type pert_term = {{
    iz : int, i1 : int, i2 : int, i3 : int, i4 : int,
    pha : real, amp : real
  }}

  (* Planetary perturbation term (ELP10..ELP21): 11 integer argument
     multipliers `(i1..i11)`, phase `pha` (deg), and amplitude `amp`. *)
  type plan_term = {{
    i1 : int, i2 : int, i3 : int, i4 : int, i5 : int, i6 : int,
    i7 : int, i8 : int, i9 : int, i10 : int, i11 : int,
    pha : real, amp : real
  }}

  val totalTerms : int = {total_terms}

  fun seriesTermCount (n : int) : int =
    case n of
{count_cases}
      | _ => raise Subscript

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cache = ref NONE
    in
      fn () =>
        case !cache of
          SOME v => v
        | NONE =>
            let
              val v = build ()
            in
              cache := SOME v;
              v
            end
    end

  fun decodeB64 (s : string) : Word8Vector.vector =
    case Base64.decode s of
      SOME v => v
    | NONE => raise Fail "AstroElp2000Data: invalid Base64 payload"

  fun decodeMain (s : string) : main_term vector =
    let
      val v = decodeB64 s
      val stride = 60
      val n = Word8Vector.length v div stride
    in
      Vector.tabulate (n, fn i =>
        let
          val off = i * stride
        in
          {{
            i1 = Binary.getI8 (v, off),
            i2 = Binary.getI8 (v, off + 1),
            i3 = Binary.getI8 (v, off + 2),
            i4 = Binary.getI8 (v, off + 3),
            a = BinaryFloat.getF64LE (v, off + 4),
            b1 = BinaryFloat.getF64LE (v, off + 12),
            b2 = BinaryFloat.getF64LE (v, off + 20),
            b3 = BinaryFloat.getF64LE (v, off + 28),
            b4 = BinaryFloat.getF64LE (v, off + 36),
            b5 = BinaryFloat.getF64LE (v, off + 44),
            b6 = BinaryFloat.getF64LE (v, off + 52)
          }}
        end)
    end

  fun decodePert (s : string) : pert_term vector =
    let
      val v = decodeB64 s
      val stride = 21
      val n = Word8Vector.length v div stride
    in
      Vector.tabulate (n, fn i =>
        let
          val off = i * stride
        in
          {{
            iz = Binary.getI8 (v, off),
            i1 = Binary.getI8 (v, off + 1),
            i2 = Binary.getI8 (v, off + 2),
            i3 = Binary.getI8 (v, off + 3),
            i4 = Binary.getI8 (v, off + 4),
            pha = BinaryFloat.getF64LE (v, off + 5),
            amp = BinaryFloat.getF64LE (v, off + 13)
          }}
        end)
    end

  fun decodePlan (s : string) : plan_term vector =
    let
      val v = decodeB64 s
      val stride = 27
      val n = Word8Vector.length v div stride
    in
      Vector.tabulate (n, fn i =>
        let
          val off = i * stride
        in
          {{
            i1 = Binary.getI8 (v, off),
            i2 = Binary.getI8 (v, off + 1),
            i3 = Binary.getI8 (v, off + 2),
            i4 = Binary.getI8 (v, off + 3),
            i5 = Binary.getI8 (v, off + 4),
            i6 = Binary.getI8 (v, off + 5),
            i7 = Binary.getI8 (v, off + 6),
            i8 = Binary.getI8 (v, off + 7),
            i9 = Binary.getI8 (v, off + 8),
            i10 = Binary.getI8 (v, off + 9),
            i11 = Binary.getI8 (v, off + 10),
            pha = BinaryFloat.getF64LE (v, off + 11),
            amp = BinaryFloat.getF64LE (v, off + 19)
          }}
        end)
    end

{val_defs_str}

  fun mainSeries (n : int) : main_term vector =
    case n of
{main_cases}
      | _ => raise Subscript

  fun pertSeries (n : int) : pert_term vector =
    case n of
{pert_cases}
      | _ => raise Subscript

  fun planSeries (n : int) : plan_term vector =
    case n of
{plan_cases}
      | _ => raise Subscript
end
"""
    assert_pure_ascii(sml, str(out_path))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(sml, encoding="ascii")
    return total_terms


def generate_bright_stars(upstream_dir: Path, out_path: Path) -> int:
    src = upstream_dir / "bsc5/catalog.gz"
    rows: list[str] = ["hr_id\tra_deg\tdec_deg\tvmag\n"]
    count = 0
    with gzip.open(src, "rt", encoding="ascii", errors="replace") as f:
        for line in f:
            hr = int(line[0:4].strip())
            ra_chunk = line[75:83]
            dec_chunk = line[83:90]
            vmag_s = line[102:107].strip()
            if not ra_chunk.strip() or not dec_chunk.strip() or not vmag_s:
                continue
            vm = float(vmag_s)
            if vm < 5.0:
                rah = int(line[75:77])
                ram = int(line[77:79])
                ras = float(line[79:83])
                sign_ch = line[83]
                if sign_ch not in ("+", "-"):
                    raise ValueError(f"Unexpected Dec sign {sign_ch!r} for HR {hr}")
                sign = -1.0 if sign_ch == "-" else 1.0
                ded = int(line[84:86])
                dem = int(line[86:88])
                des = int(line[88:90])
                ra_deg = (rah + ram / 60.0 + ras / 3600.0) * 15.0
                dec_deg = sign * (ded + dem / 60.0 + des / 3600.0)
                rows.append(f"{hr}\t{ra_deg:.8f}\t{dec_deg:.8f}\t{vm:.2f}\n")
                count += 1
    out_text = "".join(rows)
    assert_pure_ascii(out_text, str(out_path))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(out_text, encoding="ascii")
    return count


def main(argv: list[str] | None = None) -> int:
    repo_root = Path(__file__).resolve().parents[2]
    default_upstream = Path(
        os.environ.get("RUNE_ASTRO_UPSTREAM", str(repo_root / "build/astro-upstream"))
    )
    default_manifest = repo_root / "tools/astro/checksums.sha256"

    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--upstream-dir", type=Path, default=default_upstream)
    ap.add_argument("--manifest", type=Path, default=default_manifest)
    ap.add_argument("--no-fetch", action="store_true", help="Fail instead of downloading missing upstream files")
    ap.add_argument(
        "--bootstrap-checksums",
        action="store_true",
        help="Write tools/astro/checksums.sha256 from upstream files (initial manifest creation only)",
    )
    ap.add_argument("--verify-only", action="store_true", help="Verify checksums without regenerating outputs")
    args = ap.parse_args(argv)

    ensure_upstream(args.upstream_dir, fetch_missing=not args.no_fetch)

    if args.bootstrap_checksums:
        digests = write_checksums(args.upstream_dir, args.manifest)
        print(f"Wrote {len(digests)} SHA-256 entries to {args.manifest}")
    else:
        digests = verify_checksums(args.upstream_dir, args.manifest)
        print(f"Verified {len(digests)} SHA-256 entries against {args.manifest}")

    if args.verify_only:
        return 0

    nls, npl = generate_iau2000a(
        args.upstream_dir, digests, repo_root / "lib/astro/astro_iau2000a_data.sml"
    )
    n_vsop, vsop_by_body = generate_vsop87(
        args.upstream_dir, digests, repo_root / "lib/astro/astro_vsop87_data.sml"
    )
    n_elp = generate_elp2000(
        args.upstream_dir, digests, repo_root / "lib/astro/astro_elp2000_data.sml"
    )
    n_stars = generate_bright_stars(
        args.upstream_dir, repo_root / "tests/lib/astro/fixtures/bright_stars.tsv"
    )

    print(f"Generated astro_iau2000a_data.sml: NLS={nls}, NPL={npl} (total={nls + npl})")
    print(f"Generated astro_vsop87_data.sml: total={n_vsop}, bodies={vsop_by_body}")
    print(f"Generated astro_elp2000_data.sml: total={n_elp}")
    print(f"Generated bright_stars.tsv: stars={n_stars}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
