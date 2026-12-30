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

  fun testMachoFixesAndBounds () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      val I = IntInf.fromInt
      (* 1. Multi-section Mach-O alignment: sec2 vmAddr and fileOffset stay congruent *)
      val mAligned = BinfmtMacho.encodeObject64 {
        arch = BinfmtArch.X86_64,
        sections = [
          {sectName = "__text", segName = "__TEXT", alignLog2 = 0, flags = 0wx80000400, data = Word8Vector.fromList [0wx90, 0wx90, 0wxC3]},
          {sectName = "__const", segName = "__TEXT", alignLog2 = 4, flags = 0w0, data = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8]}
        ],
        symbols = [], relocations = []
      }
      val mAP = BinfmtMacho.parse BinfmtLimits.strict mAligned
      val seg = hd (#segments mAP)
      val s2 = List.nth (#sections mAP, 1)

      (* 2. Apple CodeDirectory v2.4 (0x20400) has 88-byte header and exact SHA-256 page hash *)
      val img = Word8Vector.fromList [0wx11, 0wx22, 0wx33, 0wx44]
      val sigBlob = BinfmtMacho.encodeAdhocCodeSignature {identifier = "rune.test", imageBytes = img}
      val cdOff = 20
      val expectedHash = Sha256.digest img
      val gotHash = Word8VectorSlice.vector (Word8VectorSlice.slice (sigBlob, cdOff + 98, SOME 32))

      (* 3. N_ABS (isDefined=true, nSect=0) and N_STAB (isDefined=false, isExternal=false) *)
      val symMacho =
        let
          val b = ByteBuf.new 160
          val strs = Byte.stringToBytes "\000abs_sym\000stab_sym\000undef_sym\000"
        in
          (* mach_header_64 (32B) *)
          ByteBuf.pushU32LE (b, 0wxFEEDFACF); ByteBuf.pushU32LE (b, 0wx01000007); ByteBuf.pushU32LE (b, 0w3);
          ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0w24);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0);
          (* LC_SYMTAB (24B) *)
          ByteBuf.pushU32LE (b, 0w2); ByteBuf.pushU32LE (b, 0w24);
          ByteBuf.pushU32LE (b, 0w56); ByteBuf.pushU32LE (b, 0w3);
          ByteBuf.pushU32LE (b, 0w104); ByteBuf.pushU32LE (b, Word32.fromInt (Word8Vector.length strs));
          (* Sym 0: abs_sym, N_ABS|N_EXT = 0x03, n_sect = 0 *)
          ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushIntByte (b, 0x03); ByteBuf.pushIntByte (b, 0);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU64LE (b, I 42);
          (* Sym 1: stab_sym, N_STAB bit set = 0x2F, n_sect = 1 *)
          ByteBuf.pushU32LE (b, 0w9); ByteBuf.pushIntByte (b, 0x2F); ByteBuf.pushIntByte (b, 1);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU64LE (b, I 0);
          (* Sym 2: undef_sym, N_UNDF|N_EXT = 0x01, n_sect = 0 *)
          ByteBuf.pushU32LE (b, 0w18); ByteBuf.pushIntByte (b, 0x01); ByteBuf.pushIntByte (b, 0);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU64LE (b, I 0);
          ByteBuf.pushBytes (b, strs);
          ByteBuf.toVector b
        end
      val symMP = BinfmtMacho.parse BinfmtLimits.strict symMacho
      fun findSym nm = valOf (List.find (fn s : BinfmtMacho.symbol => #name s = nm) (#symbols symMP))

      (* 4. Untrusted Mach-O inputs *)
      val truncSegCmd =
        let val b = ByteBuf.new 40
        in
          ByteBuf.pushU32LE (b, 0wxFEEDFACF); ByteBuf.pushU32LE (b, 0wx01000007); ByteBuf.pushU32LE (b, 0w3);
          ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0w8);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0wx19); ByteBuf.pushU32LE (b, 0w8); (* LC_SEGMENT_64 too small *)
          ByteBuf.toVector b
        end
      val forgedSectsCmd =
        let val b = ByteBuf.new 104
        in
          ByteBuf.pushU32LE (b, 0wxFEEDFACF); ByteBuf.pushU32LE (b, 0wx01000007); ByteBuf.pushU32LE (b, 0w3);
          ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0w72);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0wx19); ByteBuf.pushU32LE (b, 0w72);
          ByteBuf.pushZeros (b, 56);
          ByteBuf.pushU32LE (b, 0w500); (* nsects = 500 inside 72-byte command! *)
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.toVector b
        end
      val hugeNcmds =
        let val b = ByteBuf.new 32
        in
          ByteBuf.pushU32LE (b, 0wxFEEDFACF); ByteBuf.pushU32LE (b, 0wx01000007); ByteBuf.pushU32LE (b, 0w3);
          ByteBuf.pushU32LE (b, 0w1); ByteBuf.pushU32LE (b, 0wxFFFFFFFF); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.toVector b
        end
      val hugeFatCnt = Word8Vector.fromList [0wxCA, 0wxFE, 0wxBA, 0wxBE, 0wxFF, 0wxFF, 0wxFF, 0wxFF]
      val truncFatSlice =
        let val b = ByteBuf.new 28
        in
          ByteBuf.pushU32BE (b, 0wxCAFEBABE); ByteBuf.pushU32BE (b, 0w1);
          ByteBuf.pushU32BE (b, 0wx01000007); ByteBuf.pushU32BE (b, 0w3);
          ByteBuf.pushU32BE (b, 0w4096); ByteBuf.pushU32BE (b, 0w4096); ByteBuf.pushU32BE (b, 0w12);
          ByteBuf.toVector b
        end
    in
      check ("Mach-O encodeObject64 aligns section vmAddr and keeps fOff - seg.fileOff == vmAddr",
             #addr s2 = I 16
             andalso IntInf.fromInt (#offset s2) = IntInf.+ (#fileOff seg, I 16)
             andalso #fileSize seg = #vmSize seg);
      check ("Mach-O CodeDirectory v2.4 has 88-byte header and exact SHA-256 page hash",
             Binary.getU32BE (sigBlob, cdOff) = 0wxFADE0C02
             andalso Binary.getU32BE (sigBlob, cdOff + 8) = 0wx00020400
             andalso Binary.getU32BE (sigBlob, cdOff + 16) = 0w98
             andalso Binary.getU32BE (sigBlob, cdOff + 20) = 0w88
             andalso Byte.bytesToString gotHash = Byte.bytesToString expectedHash);
      check ("Mach-O N_ABS isDefined=true and N_STAB is neither defined nor external",
             #isDefined (findSym "abs_sym") andalso #isExternal (findSym "abs_sym")
             andalso not (#isDefined (findSym "stab_sym")) andalso not (#isExternal (findSym "stab_sym"))
             andalso not (#isDefined (findSym "undef_sym")) andalso #isExternal (findSym "undef_sym"));
      raisesBinfmt ("truncated LC_SEGMENT_64 fails BinfmtError", fn () => BinfmtMacho.parse BinfmtLimits.strict truncSegCmd);
      raisesBinfmt ("LC_SEGMENT_64 forged nsects fails BinfmtError", fn () => BinfmtMacho.parse BinfmtLimits.strict forgedSectsCmd);
      raisesBinfmt ("Mach-O ncmds = 0xFFFFFFFF fails LimitExceeded", fn () => BinfmtMacho.parse BinfmtLimits.strict hugeNcmds);
      raisesBinfmt ("Mach-O Fat nfat_arch = 0xFFFFFFFF fails LimitExceeded", fn () => BinfmtMacho.parseFat BinfmtLimits.strict hugeFatCnt);
      raisesBinfmt ("Mach-O Fat truncated slice fails in strict mode", fn () => BinfmtMacho.parseFat BinfmtLimits.strict truncFatSlice)
    end

  fun testArFixesAndBounds () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      val hugeSz = Byte.stringToBytes "!<arch>\nfoo.o/          0           0     0     100644  9999999999`\n"
      val bsdHugeNl = Byte.stringToBytes "!<arch>\n#1/9999999999   0           0     0     100644  4         `\nabcd"
      val bsdNegNl = Byte.stringToBytes "!<arch>\n#1/-5           0           0     0     100644  4         `\nabcd"
      val bsdOverNl = Byte.stringToBytes "!<arch>\n#1/99           0           0     0     100644  4         `\nabcd"
      (* Truncated BSD __.SYMDEF with ranBytes = 0x3FFFFFFC must not overflow 4 + ranBytes + 4 *)
      val badBsdSym =
        let val b = ByteBuf.new 80
        in
          ByteBuf.pushString (b, "!<arch>\n");
          ByteBuf.pushString (b, "__.SYMDEF       0           0     0     100644  8         `\n");
          ByteBuf.pushU32LE (b, 0wx3FFFFFFC); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.toVector b
        end
      (* BSD member literally named "#1/weird" roundtrips *)
      val literalHash = BinfmtAr.parse BinfmtLimits.strict
        (BinfmtAr.encode {variant = BinfmtAr.BsdMacOs, members = [("#1/weird", Byte.stringToBytes "payload")]})
    in
      raisesBinfmt ("ar 10-digit size 9999999999 fails without 31-bit Overflow", fn () => BinfmtAr.parse BinfmtLimits.strict hugeSz);
      raisesBinfmt ("ar BSD #1/9999999999 fails without Overflow", fn () => BinfmtAr.parse BinfmtLimits.strict bsdHugeNl);
      raisesBinfmt ("ar BSD #1/-5 fails cleanly", fn () => BinfmtAr.parse BinfmtLimits.strict bsdNegNl);
      raisesBinfmt ("ar BSD #1/99 > member size fails cleanly", fn () => BinfmtAr.parse BinfmtLimits.strict bsdOverNl);
      raisesBinfmt ("ar BSD __.SYMDEF ranBytes overflow fails cleanly", fn () => BinfmtAr.parse BinfmtLimits.strict badBsdSym);
      check ("ar BSD literal '#1/weird' member name roundtrips",
             Option.map #name (BinfmtAr.findMember ("#1/weird", literalHash)) = SOME "#1/weird")
    end

  val tests =
    Test.describe "binfmt/formats"
      [Test.it "pe-and-coff" testPeAndCoff, Test.it "macho-fat-and-ar" testMachoFatAndAr,
       Test.it "macho-fixes-and-bounds" testMachoFixesAndBounds,
       Test.it "ar-fixes-and-bounds" testArFixesAndBounds]
end

structure BinfmtFormatsMain = Main (struct val name = "binfmt/formats" val tests = BinfmtFormatsTests.tests end)
val () = BinfmtFormatsMain.main ()
