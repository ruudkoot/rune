(* 16 MiB fixed-heap adversarial binary-format bomb proof
   (docs/plans/lib/binfmt.md, M9: lib/binfmt/@bomb-bound). *)
structure BinfmtBombBound =
struct
  fun raisesBinfmt (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn BinfmtError.Error _ => true | _ => false
    }

  fun run () =
    let
      val lim : BinfmtLimits.limits = {
        mode = BinfmtLimits.Strict, maxFileBytes = 4194304, maxSections = 64,
        maxSegments = 32, maxSymbols = 4096, maxRelocations = 4096,
        maxArchiveMembers = 64, maxDecompressedBytes = 65536, maxDwarfDepth = 32
      }

      (* 1. Unknown magic *)
      val unknownMagic = Byte.stringToBytes "NOPE12345678"

      (* 2. Truncated ELF header *)
      val truncElf = Word8Vector.fromList [0wx7F, 0wx45, 0wx4C, 0wx46, 0w2, 0w1, 0w1, 0w0]

      (* 3. Forged ELF e_shnum = 65000 (> maxSections=64) *)
      val elfShBomb =
        let val b = ByteBuf.new 64
            val () = (ByteBuf.pushByte (b, 0wx7F); ByteBuf.pushString (b, "ELF"); ByteBuf.pushByte (b, 0w2); ByteBuf.pushByte (b, 0w1); ByteBuf.pushByte (b, 0w1);
                      ByteBuf.pushZeros (b, 53); ByteBuf.pushU16LE (b, 65000); ByteBuf.pushU16LE (b, 0))
            val () = ByteBuf.setU32LE (b, 40, 0w64) (* shoff = 64 *)
        in ByteBuf.toVector b end

      (* 4. ELF SHF_COMPRESSED Zlib zip-bomb (> maxDecompressedBytes=64KiB) *)
      val bigZeros = Word8Vector.tabulate (200000, fn _ => 0w0)
      val zBomb = Zlib.compress Deflate.Best bigZeros
      val chdr = ByteBuf.new (24 + Word8Vector.length zBomb)
      val () = (ByteBuf.pushU32LE (chdr, 0w1); ByteBuf.pushU32LE (chdr, 0w0); ByteBuf.pushU64LE (chdr, IntInf.fromInt 200000); ByteBuf.pushU64LE (chdr, IntInf.fromInt 1); ByteBuf.pushBytes (chdr, zBomb))
      val elfZ = BinfmtElf.encodeObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".debug_bomb", shType = BinfmtElf.shtProgbits, flags = BinfmtElf.shfCompressed, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = ByteBuf.toVector chdr}],
        symbols = [], relocations = []
      }
      val elfZP = BinfmtElf.parse lim elfZ
      val bombSec = Option.valOf (BinfmtElf.findSection (".debug_bomb", elfZP))

      (* 5. Forged COFF NumberOfSections = 60000 *)
      val coffBomb =
        let val b = ByteBuf.new 20
            val () = (ByteBuf.pushU16LE (b, 0x8664); ByteBuf.pushU16LE (b, 60000); ByteBuf.pushZeros (b, 16))
        in ByteBuf.toVector b end

      (* 6. Forged Mach-O ncmds = 50000 *)
      val machoBomb =
        let val b = ByteBuf.new 32
            val () = (ByteBuf.pushU32LE (b, 0wxFEEDFACF); ByteBuf.pushU32LE (b, 0wx01000007); ByteBuf.pushU32LE (b, 0w3); ByteBuf.pushU32LE (b, 0w1);
                      ByteBuf.pushU32LE (b, 0w50000); ByteBuf.pushU32LE (b, 0w100); ByteBuf.pushZeros (b, 8))
        in ByteBuf.toVector b end

      (* 7. Forged Mach-O Fat nfat_arch = 9999 *)
      val fatBomb = Word8Vector.fromList [0wxCA, 0wxFE, 0wxBA, 0wxBE, 0w0, 0w0, 0wx27, 0wx0F]

      (* 8. Forged ar member size extending beyond EOF *)
      val arBomb = Byte.stringToBytes ("!<arch>\nfoo.o/          0           0     0     100644  99999999  `\n")

      (* 9. Truncated WASM section *)
      val wasmBomb = Word8Vector.fromList [0w0, 0wx61, 0wx73, 0wx6D, 0w1, 0w0, 0w0, 0w0, 0w1, 0wxFF, 0wx01, 0w0]

      (* 10. Signed 32-bit relocation overflow *)
      val patchArr = Word8Array.array (8, 0w0)
    in
      BombHarness.runSuite {
        suite = "binfmt-bomb-bound",
        checks = [
          ("unknown-magic", fn () => raisesBinfmt ("unknown magic", fn () => BinfmtObj.parse lim unknownMagic)),
          ("truncated-elf64", fn () => raisesBinfmt ("truncated ELF64", fn () => BinfmtElf.parse lim truncElf)),
          ("forged-elf-shnum", fn () => raisesBinfmt ("forged ELF shnum=65000", fn () => BinfmtElf.parse lim elfShBomb)),
          ("elf-zlib-bomb", fn () => raisesBinfmt ("ELF SHF_COMPRESSED zip bomb", fn () => BinfmtElfCompressed.sectionDataDecompressed lim (elfZP, bombSec))),
          ("forged-coff-nsecs", fn () => raisesBinfmt ("forged COFF nSecs=60000", fn () => BinfmtPe.parse lim coffBomb)),
          ("forged-macho-ncmds", fn () => raisesBinfmt ("forged Mach-O ncmds=50000", fn () => BinfmtMacho.parse lim machoBomb)),
          ("forged-macho-fat", fn () => raisesBinfmt ("forged Mach-O Fat count=9999", fn () => BinfmtMacho.parseFat lim fatBomb)),
          ("forged-ar-member", fn () => raisesBinfmt ("forged ar truncated member", fn () => BinfmtAr.parse lim arBomb)),
          ("truncated-wasm", fn () => raisesBinfmt ("truncated WASM section", fn () => BinfmtWasm.parse lim wasmBomb)),
          ("reloc32-overflow", fn () => raisesBinfmt ("32-bit relocation overflow", fn () =>
            BinfmtArch.applyRelocation {buf = patchArr, offset = 0, kind = BinfmtArch.PcRel32, placeAddr = IntInf.fromInt 0, symAddr = IntInf.pow (IntInf.fromInt 2, 40), addend = IntInf.fromInt 0, order = Binary.LittleEndian}))
        ]
      }
    end
end

val () = BinfmtBombBound.run ()
