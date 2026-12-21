(* libraries: test/unit binary compress digest binfmt binfmt/obj *)
(* Unit tests for BinfmtElf (ELF32/64 LE & BE, SHF_COMPRESSED zlib/zstd,
   ET_REL, ET_EXEC, Build-ID surgical update) and BinfmtPe (COFF .obj &
   PE32+ .exe + RFC 1071 checksum) (docs/plans/lib/binfmt.md, M3-M4 & M9). *)
structure BinfmtElfPeTests =
struct
  val check = Expect.that

  fun testElfFormatsAndCompressed () =
    let
      val code = Word8Vector.fromList [0wx8D, 0wx04, 0wx37, 0wxC3]
      val rawDbg = Byte.stringToBytes "DWARF compressed debug section payload repeated repeated repeated!"
      val zPayload = Zlib.compress Deflate.Default rawDbg
      val chdrBuf = ByteBuf.new (24 + Word8Vector.length zPayload)
      val () = (
        ByteBuf.pushU32LE (chdrBuf, 0w1); (* ELFCOMPRESS_ZLIB *)
        ByteBuf.pushU32LE (chdrBuf, 0w0);
        ByteBuf.pushU64LE (chdrBuf, IntInf.fromInt (Word8Vector.length rawDbg));
        ByteBuf.pushU64LE (chdrBuf, IntInf.fromInt 1);
        ByteBuf.pushBytes (chdrBuf, zPayload)
      )
      val elf64 = BinfmtElf.encodeObject {
        target = BinfmtArch.linuxX86_64,
        sections = [
          {name = ".text", shType = BinfmtElf.shtProgbits, flags = IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfExecInstr), addrAlign = IntInf.fromInt 16, entSize = IntInf.fromInt 0, data = code},
          {name = ".debug_str", shType = BinfmtElf.shtProgbits, flags = BinfmtElf.shfCompressed, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = ByteBuf.toVector chdrBuf}
        ],
        symbols = [
          {name = "local_helper", bind = BinfmtElf.StbLocal, symType = BinfmtElf.SttFunc, visibility = BinfmtElf.StvDefault, sectionName = SOME ".text", value = IntInf.fromInt 0, size = IntInf.fromInt 4},
          {name = "add_i32", bind = BinfmtElf.StbGlobal, symType = BinfmtElf.SttFunc, visibility = BinfmtElf.StvDefault, sectionName = SOME ".text", value = IntInf.fromInt 0, size = IntInf.fromInt 4}
        ],
        relocations = [
          {sectionName = ".text", offset = IntInf.fromInt 0, symName = "ext_fn", kind = BinfmtArch.Plt32, addend = IntInf.fromInt ~4}
        ]
      }
      val bid = Sha1.digestString "rune-build-id"
      val withBid = BinfmtElf.setBuildId (bid, elf64)
      val parsed = BinfmtElf.parse BinfmtLimits.strict withBid
      val dbgSec = Option.valOf (BinfmtElf.findSection (".debug_str", parsed))
      val decomp = BinfmtElfCompressed.sectionDataDecompressed BinfmtLimits.strict (parsed, dbgSec)

      (* Big-endian PowerPC64 ELF64 + 32-bit i386 ELF32 *)
      val ppcBe = BinfmtElf.encodeObject {
        target = BinfmtArch.linuxPpc64BE,
        sections = [{name = ".text", shType = BinfmtElf.shtProgbits, flags = IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfExecInstr), addrAlign = IntInf.fromInt 4, entSize = IntInf.fromInt 0, data = Word8Vector.fromList [0wx4E, 0wx80, 0wx00, 0wx20]}],
        symbols = [{name = "blr_fn", bind = BinfmtElf.StbGlobal, symType = BinfmtElf.SttFunc, visibility = BinfmtElf.StvDefault, sectionName = SOME ".text", value = IntInf.fromInt 0, size = IntInf.fromInt 4}],
        relocations = []
      }
      val ppcParsed = BinfmtElf.parse BinfmtLimits.strict ppcBe

      val elf32 = BinfmtElf.encodeObject {
        target = BinfmtArch.linuxI386,
        sections = [{name = ".text", shType = BinfmtElf.shtProgbits, flags = IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfExecInstr), addrAlign = IntInf.fromInt 4, entSize = IntInf.fromInt 0, data = Word8Vector.fromList [0wxC3]}],
        symbols = [{name = "ret32", bind = BinfmtElf.StbGlobal, symType = BinfmtElf.SttFunc, visibility = BinfmtElf.StvDefault, sectionName = SOME ".text", value = IntInf.fromInt 0, size = IntInf.fromInt 1}],
        relocations = []
      }
      val e32Parsed = BinfmtElf.parse BinfmtLimits.strict elf32
    in
      check ("ELF64 ET_REL roundtrip, SHF_COMPRESSED Zlib decompression, and surgical NT_GNU_BUILD_ID",
             #elfType (#header parsed) = BinfmtElf.EtRel
             andalso decomp = rawDbg
             andalso BinfmtElf.buildId parsed = SOME bid
             andalso length (#relocations parsed) = 1);
      check ("ELF64 Big-Endian PowerPC64 and ELF32 i386 encode/parse cleanly",
             #endian (#header ppcParsed) = Binary.BigEndian andalso #arch (#header ppcParsed) = BinfmtArch.PowerPC64
             andalso #width (#header e32Parsed) = BinfmtArch.Bits32 andalso #arch (#header e32Parsed) = BinfmtArch.X86)
    end

  fun testPeAndCoff () =
    let
      val code = Word8Vector.fromList [0wx8D, 0wx04, 0wx11, 0wxC3] (* lea eax, [rcx+rdx]; ret *)
      val coffB = BinfmtPe.encodeCoff {
        arch = BinfmtArch.X86_64,
        sections = [{name = ".text", characteristics = Word32.orb (BinfmtPe.scnCntCode, Word32.orb (BinfmtPe.scnMemExecute, BinfmtPe.scnMemRead)), data = code}],
        symbols = [{name = "win_add_long_symbol_name", value = 0w0, sectionName = SOME ".text", isFunction = true, isExternal = true}],
        relocations = [{sectionName = ".text", offset = 0w0, symName = "ext_win_fn", kind = BinfmtArch.PcRel32}]
      }
      val coffP = BinfmtPe.parse BinfmtLimits.strict coffB

      val peB = BinfmtPe.encodePe64 {
        arch = BinfmtArch.X86_64, imageBase = IntInf.fromInt 0x140000000,
        entryOffset = 0w0, subsystem = 3, code = code,
        rdata = Byte.stringToBytes "hello pe\000", data = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]
      }
      val peP = BinfmtPe.parse BinfmtLimits.strict peB
      val opt = Option.valOf (#optional peP)
    in
      check ("COFF x86-64 object with long string-table symbol & relocation roundtrips",
             BinfmtPe.isCoff coffB
             andalso #kind (#coff coffP) = BinfmtPe.CoffObject
             andalso List.exists (fn s => #name s = "win_add_long_symbol_name") (#symbols coffP)
             andalso length (#relocations coffP) = 1);
      check ("PE32+ image encodes valid Optional Header, sections, RVA mapping, and RFC 1071 checksum",
             BinfmtPe.isPe peB
             andalso #kind (#coff peP) = BinfmtPe.Pe32Plus
             andalso #checksum opt = BinfmtPe.computePeChecksum peB
             andalso Option.isSome (BinfmtPe.rvaToOffset (peP, #entryPointRva opt)))
    end

  val tests =
    Test.describe "binfmt/elf_pe"
      [Test.it "elf-formats-and-compressed" testElfFormatsAndCompressed,
       Test.it "pe-and-coff" testPeAndCoff]
end

structure BinfmtElfPeMain = Main (struct val name = "binfmt/elf_pe" val tests = BinfmtElfPeTests.tests end)
val () = BinfmtElfPeMain.main ()
