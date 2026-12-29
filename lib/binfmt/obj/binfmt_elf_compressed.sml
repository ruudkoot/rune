(* SHF_COMPRESSED payloads decompressed (docs/plans/lib/binfmt.md, M3): the
   header is BinfmtElf.compressionHeader's, the stream Zlib's or Zstd's.

   Implements: BINFMT_ELF_COMPRESSED *)
structure BinfmtElfCompressed :> BINFMT_ELF_COMPRESSED =
struct
  structure E = BinfmtError

  fun isLimitCode (code : string) : bool =
    code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "INVALID-LIMIT"

  fun sectionDataDecompressed (lim : BinfmtLimits.limits) (e : BinfmtElf.elf, s : BinfmtElf.section) : Word8Vector.vector =
    case BinfmtElf.compressionHeader (e, s) of
      NONE => #data s
    | SOME {chType, size, payload, ...} =>
        let
          val maxOut = #maxDecompressedBytes lim
          val () =
            if maxOut < 0 then
              E.fail (E.LimitExceeded, "ELF-COMP-LIMIT", "negative maxDecompressedBytes limit")
            else if IntInf.< (size, IntInf.fromInt 0) then
              E.fail (E.InvalidSection, "ELF-COMP-SIZE", "negative SHF_COMPRESSED ch_size")
            else if IntInf.> (size, IntInf.fromInt maxOut) then
              E.fail (E.LimitExceeded, "ELF-COMP-LIMIT", "SHF_COMPRESSED ch_size exceeds maxDecompressedBytes")
            else ()
          val out =
            if chType = 0w1 then
              (Zlib.decompressWithLimit (SOME maxOut) payload
               handle Deflate.CompressError {code, message, ...} =>
                 if isLimitCode code then
                   E.fail (E.LimitExceeded, "ELF-ZLIB-LIMIT", "ZLIB SHF_COMPRESSED section exceeds maxDecompressedBytes: " ^ message)
                 else
                   E.fail (E.InvalidSection, "ELF-ZLIB", "failed to decompress ZLIB SHF_COMPRESSED section: " ^ message)
                    | _ =>
                 E.fail (E.InvalidSection, "ELF-ZLIB", "failed to decompress ZLIB SHF_COMPRESSED section"))
            else if chType = 0w2 then
              (Zstd.decompressWith {
                 maxOutput = SOME (IntInf.fromInt maxOut),
                 maxWindowBytes = SOME (IntInf.fromInt 8388608),
                 multiFrame = false
               } payload
               handle Deflate.CompressError {code, message, ...} =>
                 if isLimitCode code then
                   E.fail (E.LimitExceeded, "ELF-ZSTD-LIMIT", "ZSTD SHF_COMPRESSED section exceeds maxDecompressedBytes: " ^ message)
                 else
                   E.fail (E.InvalidSection, "ELF-ZSTD", "failed to decompress ZSTD SHF_COMPRESSED section: " ^ message)
                    | _ =>
                 E.fail (E.InvalidSection, "ELF-ZSTD", "failed to decompress ZSTD SHF_COMPRESSED section"))
            else E.fail (E.UnsupportedFormat, "ELF-COMP", "unsupported ELF compression algorithm")
          val () =
            if #mode lim = BinfmtLimits.Strict andalso IntInf.fromInt (Word8Vector.length out) <> size then
              E.fail (E.InvalidSection, "ELF-COMP-SIZE", "decompressed SHF_COMPRESSED size does not match ch_size")
            else ()
        in
          out
        end
end
