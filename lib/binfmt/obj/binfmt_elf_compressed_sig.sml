(* The payload of an ELF `SHF_COMPRESSED` section, decompressed by `lib/compress`
   (zlib or zstd), within the limits' `maxDecompressedBytes`
   (docs/plans/lib/binfmt.md, M3).

   Area: Compiler and languages

   See also: `BINFMT_ELF`, `BINFMT_OBJ`, `ZLIB`, `ZSTD` *)
signature BINFMT_ELF_COMPRESSED =
sig
  (* `sectionDataDecompressed limits (elf, sec)` returns `sec`'s payload, transparently decompressing `SHF_COMPRESSED` (`Zlib` or `Zstd`) sections.

     A section without `SHF_COMPRESSED` is returned as it is. Raises
     `BinfmtError.Error` for a truncated header, an unknown algorithm, a
     corrupt stream, or one that would exceed `#maxDecompressedBytes limits`. *)
  val sectionDataDecompressed : BinfmtLimits.limits -> BinfmtElf.elf * BinfmtElf.section -> Word8Vector.vector
end
