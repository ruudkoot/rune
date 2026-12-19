(* Pre-allocation resource bounds for lib/binfmt (docs/plans/lib/binfmt.md, M2).

   Implements: BINFMT_LIMITS *)
structure BinfmtLimits :> BINFMT_LIMITS =
struct
  datatype parse_mode = Strict | Lenient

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

  val defaults : limits = {
    mode = Lenient,
    maxFileBytes = 268435456,        (* 256 MiB *)
    maxSections = 65536,
    maxSegments = 4096,
    maxSymbols = 2000000,
    maxRelocations = 4000000,
    maxArchiveMembers = 65536,
    maxDecompressedBytes = 67108864, (* 64 MiB *)
    maxDwarfDepth = 128
  }

  val strict : limits = {
    mode = Strict,
    maxFileBytes = 268435456,
    maxSections = 65536,
    maxSegments = 4096,
    maxSymbols = 2000000,
    maxRelocations = 4000000,
    maxArchiveMembers = 65536,
    maxDecompressedBytes = 67108864,
    maxDwarfDepth = 128
  }
end
