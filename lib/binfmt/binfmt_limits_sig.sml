(* Pre-allocation resource bounds and strict/lenient parsing policy for `lib/binfmt`.

   Area: Compiler and languages

   See also: `BINFMT_ERROR`, `BINFMT_OBJ` *)
signature BINFMT_LIMITS =
sig
  (* Parsing strictness mode. *)
  datatype parse_mode = Strict | Lenient

  (* Resource caps enforced before allocating tables or decompressing sections. *)
  type limits = {
    mode : parse_mode,
    maxFileBytes : int,
    maxSections : int,
    maxSegments : int,
    maxSymbols : int,
    maxRelocations : int,
    maxArchiveMembers : int,
    maxDecompressedBytes : int,
    maxDwarfDepth : int
  }

  (* Default lenient resource limits suitable for general binary inspection.

     Example: `#mode BinfmtLimits.defaults = BinfmtLimits.Lenient` *)
  val defaults : limits

  (* Strict resource limits rejecting truncated tables and malformed headers.

     Example: `#mode BinfmtLimits.strict = BinfmtLimits.Strict` *)
  val strict : limits
end
