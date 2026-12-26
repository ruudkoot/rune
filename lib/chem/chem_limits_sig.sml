(* Explicit pre-allocation, parser nesting, ring-perception, and search-state
   bounds enforced across `lib/chem` to prevent denial-of-service bombs.

   Area: Science and engineering

   Equivalents: RDKit `MolFromSmiles` / `SDMolSupplier` guardrails; OpenBabel
   `OBConversion` bounded SDF/MOL readers.

   See also: `CHEM_ERROR` *)
signature CHEM_LIMITS =
sig
  (* Resource-safety limits checked before allocating tables or recursing in parsers and solvers. *)
  type limits = {
    maxAtoms : int,                  (* Maximum atoms per molecule or crystal unit. *)
    maxBonds : int,                  (* Maximum bonds per molecule. *)
    maxRings : int,                  (* Maximum rings reported by ring perception. *)
    maxRingSize : int,               (* Maximum ring size considered for perception. *)
    maxSmilesBranchDepth : int,      (* Maximum parenthesis nesting in SMILES/SMARTS. *)
    maxRecursiveSmartsDepth : int,   (* Maximum recursion depth for `$(...)` SMARTS. *)
    maxMatchStates : int,            (* Maximum VF2 search states in substructure matching. *)
    maxMcsStates : int,              (* Maximum search states in MCS discovery. *)
    maxInputBytes : IntInf.int,      (* Maximum raw input byte length. *)
    maxDecompressedBytes : IntInf.int, (* Maximum decompressed byte length for `.gz`/`.bz2`/`.xz`/`.zst`. *)
    maxCifColumns : int,             (* Maximum columns in a STAR/CIF `loop_`. *)
    maxCifRows : int,                (* Maximum rows in a STAR/CIF `loop_`. *)
    maxCubeGridPoints : IntInf.int,  (* Maximum 3D volumetric grid points `nx * ny * nz`. *)
    maxSymOps : int,                 (* Maximum crystallographic space-group symmetry operations. *)
    maxConformers : int              (* Maximum conformers generated or stored per molecule. *)
  }

  (* Canonical D12 alias for `limits`. *)
  type t = limits

  (* Production defaults for normal small-molecule, macromolecular, and materials workloads.

     Example: `#maxAtoms defaults = 100000 andalso #maxRings defaults = 4096` *)
  val defaults : limits

  (* Canonical D12 alias for `defaults`. *)
  val default : t

  (* Tight resource caps suitable for untrusted public inputs and 16 MiB fixed-heap environments.

     Example: `#maxAtoms strict <= #maxAtoms defaults andalso IntInf.<= (#maxInputBytes strict, #maxInputBytes defaults)` *)
  val strict : limits

  (* Generous positive resource bounds for trusted large-scale chemistry workloads. *)
  val unlimited : t

  (* `validate lim` checks that every resource cap in `lim` is strictly positive (`> 0`).

     Raises: `ChemError.Error` with `Format` if any cap in `lim` is zero or negative.

     Example: `(validate defaults; validate strict; true)` *)
  val validate : limits -> unit
end
