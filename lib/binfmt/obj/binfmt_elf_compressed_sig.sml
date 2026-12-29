(* Decompression of ELF `SHF_COMPRESSED` sections (`Zlib` or `Zstd`) under
   `BinfmtLimits.limits` (docs/plans/lib/binfmt.md, M3).

   Area: Compiler and languages

   See also: `BINFMT_ELF`, `BINFMT_OBJ`, `ZLIB`, `ZSTD` *)
signature BINFMT_ELF_COMPRESSED =
sig
  (* `sectionDataDecompressed limits (elf, sec)` returns `sec`'s payload, decompressing `SHF_COMPRESSED` (`Zlib` or `Zstd`) sections.

     A section without `SHF_COMPRESSED` is returned unchanged.

     Raises: `BinfmtError.Error` on truncated headers, unknown algorithms, corrupt streams, size mismatches in strict mode, or output exceeding `#maxDecompressedBytes limits`. *)
  val sectionDataDecompressed : BinfmtLimits.limits -> BinfmtElf.elf * BinfmtElf.section -> Word8Vector.vector
end
