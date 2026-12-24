(* libraries: test/unit binary unicode digest binfmt *)
(* PE/COFF, Mach-O and ar on every host (docs/plans/performance/ir-and-optimization.md,
   M12, R40-R42): the round trips of elf_pe.sml and macho_ar_dwarf_obj.sml
   that need nothing of lib/binfmt/obj, so that the part of lib/binfmt the
   compiler links is tested under MLton and Poly/ML too. *)
structure BinfmtFormatsTests =
struct
  val check = Expect.that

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
        arch = BinfmtArch.X86_64, imageBase = valOf (IntInf.fromString "5368709120"), (* 0x140000000 *)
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
      check ("PE32+ image: Optional Header, sections, RVA mapping and checksum",
             BinfmtPe.isPe peB
             andalso #kind (#coff peP) = BinfmtPe.Pe32Plus
             andalso #checksum opt = BinfmtPe.computePeChecksum peB
             andalso Option.isSome (BinfmtPe.rvaToOffset (peP, #entryPointRva opt)))
    end

  fun testMachoFatAndAr () =
    let
      val codeX = Word8Vector.fromList [0wx8D, 0wx04, 0wx37, 0wxC3]
      val codeA = Word8Vector.fromList [0wx00, 0wx00, 0wx01, 0wx0B, 0wxC0, 0wx03, 0wx5F, 0wxD6]
      val mX = BinfmtMacho.encodeObject64 {
        arch = BinfmtArch.X86_64,
        sections = [{sectName = "__text", segName = "__TEXT", alignLog2 = 4, flags = 0wx80000400, data = codeX}],
        symbols = [{name = "_mac_add", sectionIndex = 1, isExternal = true, value = IntInf.fromInt 0}],
        relocations = [{sectionIndex = 1, address = 0, symName = "_ext_sym", kind = BinfmtArch.PcRel32}]
      }
      val mA = BinfmtMacho.encodeObject64 {
        arch = BinfmtArch.AArch64,
        sections = [{sectName = "__text", segName = "__TEXT", alignLog2 = 2, flags = 0wx80000400, data = codeA}],
        symbols = [{name = "_mac_add", sectionIndex = 1, isExternal = true, value = IntInf.fromInt 0}],
        relocations = []
      }
      val fat = BinfmtMacho.encodeFat [mX, mA]
      val extA = Option.valOf (BinfmtMacho.extractArch BinfmtLimits.strict (BinfmtArch.AArch64, fat))
      val sigBlob = BinfmtMacho.encodeAdhocCodeSignature {identifier = "rune.test", imageBytes = mA}
      val elfO = BinfmtElf.encodeRelocatable {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", shType = BinfmtElf.shtProgbits, flags = IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfExecInstr),
                     addrAlign = IntInf.fromInt 16, entSize = IntInf.fromInt 0, contents = BinfmtElf.Bytes codeX}],
        symbols = [{name = "ar_exported_fn", bind = BinfmtElf.StbGlobal, symType = BinfmtElf.SttFunc,
                    visibility = BinfmtElf.StvDefault, place = BinfmtElf.InSection 0, value = IntInf.fromInt 0,
                    size = IntInf.fromInt 4}],
        relocations = []
      }
      val gnuAr = BinfmtAr.parse BinfmtLimits.strict (BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("very_long_object_member_name.o", elfO)]})
      val bsdAr = BinfmtAr.parse BinfmtLimits.strict (BinfmtAr.encode {variant = BinfmtAr.BsdMacOs, members = [("long_macho_member.o", mA)]})
    in
      check ("Mach-O 64 thin, Universal Fat (x86_64 + arm64), and ad-hoc SHA-256 SuperBlob roundtrip",
             BinfmtMacho.isFat fat
             andalso #arch (#header extA) = BinfmtArch.AArch64
             andalso List.exists (fn s => #name s = "_mac_add") (#symbols extA)
             andalso Binary.getU32BE (sigBlob, 0) = 0wxFADE0CC0);
      check ("GNU/SysV and BSD/macOS ar archives preserve long member names and resolve symbols via symbol table",
             Option.map #name (BinfmtAr.findDefiningMember ("ar_exported_fn", gnuAr)) = SOME "very_long_object_member_name.o"
             andalso Option.map #name (BinfmtAr.findDefiningMember ("_mac_add", bsdAr)) = SOME "long_macho_member.o")
    end

  val tests =
    Test.describe "binfmt/formats"
      [Test.it "pe-and-coff" testPeAndCoff, Test.it "macho-fat-and-ar" testMachoFatAndAr]
end

structure BinfmtFormatsMain = Main (struct val name = "binfmt/formats" val tests = BinfmtFormatsTests.tests end)
val () = BinfmtFormatsMain.main ()
