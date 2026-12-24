(* SHF_COMPRESSED payloads decompressed (docs/plans/lib/binfmt.md, M3): the
   header is BinfmtElf.compressionHeader's, the stream Zlib's or Zstd's.

   Implements: BINFMT_ELF_COMPRESSED *)
structure BinfmtElfCompressed :> BINFMT_ELF_COMPRESSED =
struct
  structure E = BinfmtError

  fun sectionDataDecompressed (lim : BinfmtLimits.limits) (e : BinfmtElf.elf, s : BinfmtElf.section) : Word8Vector.vector =
    case BinfmtElf.compressionHeader (e, s) of
      NONE => #data s
    | SOME {chType, payload, ...} =>
        if chType = 0w1 then
          Zlib.decompressWithLimit (SOME (#maxDecompressedBytes lim)) payload
          handle _ => E.fail (E.InvalidSection, "ELF-ZLIB", "failed to decompress ZLIB SHF_COMPRESSED section")
        else if chType = 0w2 then
          Zstd.decompressWith {maxOutput = SOME (IntInf.fromInt (#maxDecompressedBytes lim)), maxWindowBytes = SOME (IntInf.fromInt 8388608), multiFrame = false} payload
          handle _ => E.fail (E.InvalidSection, "ELF-ZSTD", "failed to decompress ZSTD SHF_COMPRESSED section")
        else E.fail (E.UnsupportedFormat, "ELF-COMP", "unsupported ELF compression algorithm")
end
