(* libraries: test/unit binary binfmt binfmt/obj *)
(* Unit tests for BinfmtMacho (thin 64-bit, Universal Fat, ad-hoc SHA-256
   CodeDirectory), BinfmtAr (GNU & BSD archives with symbol index), BinfmtDwarf
   (.debug_line, .debug_info, .eh_frame CFI unwind), BinfmtWasm, BinfmtObj
   mini linker, and BinfmtPretty (docs/plans/lib/binfmt.md, M5-M9). *)
structure BinfmtMachoArDwarfObjTests =
struct
  val check = Expect.that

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

      (* GNU & BSD ar archives with long member names and automatic symbol index *)
      val elfO = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = codeX}],
        symbols = [{name = "ar_exported_fn", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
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

  fun testDwarfWasmAndMiniLinker () =
    let
      (* DWARF v4 .debug_line, .debug_info, and .eh_frame CFI unwind *)
      val lineBytes = BinfmtDwarf.encodeLineProgramV4 {
        order = Binary.LittleEndian, addressSize = 8,
        directories = ["src"], files = [("demo.sml", 1)],
        rows = [
          {address = IntInf.fromInt 0x401000, fileIndex = 1, line = 10, column = 3, isStmt = true},
          {address = IntInf.fromInt 0x401008, fileIndex = 1, line = 12, column = 5, isStmt = true}
        ],
        endAddress = IntInf.fromInt 0x401010
      }
      val progs = BinfmtDwarf.decodeLineProgram {order = Binary.LittleEndian, addressSize = 8} lineBytes
      val loc = BinfmtDwarf.lookupAddress (progs, IntInf.fromInt 0x40100A)

      val cuSpec : BinfmtDwarf.compile_unit = {
        version = 4, producer = "Rune", name = "demo.sml", compDir = "/work",
        lowPc = IntInf.fromInt 0x401000, highPc = IntInf.fromInt 0x401010,
        stmtListOffset = SOME (IntInf.fromInt 0),
        subprograms = [{name = "my_fn", lowPc = IntInf.fromInt 0x401000, highPc = IntInf.fromInt 0x401010}]
      }
      val {debugInfo, debugAbbrev} = BinfmtDwarf.encodeCompileUnitV4 {order = Binary.LittleEndian, addressSize = 8, cu = cuSpec}
      val cus = BinfmtDwarf.decodeCompileUnits {order = Binary.LittleEndian, debugInfo = debugInfo, debugAbbrev = debugAbbrev, debugStr = Word8Vector.fromList []}

      val ehBytes = BinfmtDwarf.encodeEhFrameX64 {
        sectionVaddr = IntInf.fromInt 0x402000,
        fdes = [{pcBegin = IntInf.fromInt 0x401000, pcRange = IntInf.fromInt 16,
                 ops = [BinfmtDwarf.CfaAdvanceLoc 1, BinfmtDwarf.CfaDefCfaOffset 16, BinfmtDwarf.CfaOffset (6, ~16)]}]
      }
      val {cies, fdes} = BinfmtDwarf.decodeEhFrame {order = Binary.LittleEndian, addressSize = 8, sectionVaddr = IntInf.fromInt 0x402000} ehBytes
      val uw = BinfmtDwarf.evaluateUnwind (hd cies, hd fdes, IntInf.fromInt 0x401004)

      (* WebAssembly roundtrip *)
      val wasmB = BinfmtWasm.encode [{id = 0, customName = SOME "rune", data = Byte.stringToBytes "ok"}]
      val wasmP = BinfmtWasm.parse BinfmtLimits.strict wasmB

      (* Mini static linker: obj1 (_start calls helper) + ar(obj2 defines helper) -> ELF64 executable! *)
      val startCode = Word8Vector.fromList [
        0wxE8, 0w0, 0w0, 0w0, 0w0,               (* call helper (rel32 at off 1, addend -4) *)
        0wx89, 0wxC7,                             (* mov edi, eax *)
        0wxB8, 0wx3C, 0w0, 0w0, 0w0,              (* mov eax, 60 (SYS_exit) *)
        0wx0F, 0wx05                              (* syscall *)
      ]
      val helperCode = Word8Vector.fromList [0wxB8, 0wx2A, 0w0, 0w0, 0w0, 0wxC3] (* mov eax, 42; ret *)
      val obj1 = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = startCode}],
        symbols = [{name = "_start", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 14, isGlobal = true, isFunction = true}],
        relocations = [{sectionName = ".text", offset = IntInf.fromInt 1, symName = "helper", kind = BinfmtArch.PcRel32, addend = IntInf.fromInt ~4}]
      }
      val obj2 = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = helperCode}],
        symbols = [{name = "helper", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 6, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val libAr = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("helper.o", obj2)]}
      val linked = BinfmtObj.linkElf64 {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000,
        entrySymbol = "_start", objects = [obj1], archives = [libAr]
      }
      val linkedBin = BinfmtObj.parse BinfmtLimits.strict linked
      val pretty = BinfmtPretty.toPretty 80 linkedBin
    in
      check ("DWARF v4 .debug_line, .debug_info, and .eh_frame CFI unwind roundtrip and evaluate accurately",
             Option.map #line loc = SOME 12 andalso Option.map #file loc = SOME "src/demo.sml"
             andalso length cus = 1 andalso length (#subprograms (hd cus)) = 1
             andalso #cfaOffset uw = 16 andalso List.exists (fn (r, o1) => r = 6 andalso o1 = ~16) (#savedRegs uw));
      check ("WASM codec, pure-SML mini static linker (with .a archive pull & relocation patch), and BinfmtPretty",
             BinfmtWasm.isWasm wasmB andalso length (#sections wasmP) = 1
             andalso #kind linkedBin = BinfmtObj.Executable
             andalso Option.isSome (BinfmtObj.findSymbol ("helper", linkedBin))
             andalso String.isSubstring "ELF Executable" pretty)
    end

  val tests =
    Test.describe "binfmt/macho_ar_dwarf_obj"
      [Test.it "macho-fat-and-ar" testMachoFatAndAr,
       Test.it "dwarf-wasm-and-mini-linker" testDwarfWasmAndMiniLinker]
end

structure BinfmtMachoArDwarfObjMain = Main (struct val name = "binfmt/macho_ar_dwarf_obj" val tests = BinfmtMachoArDwarfObjTests.tests end)
val () = BinfmtMachoArDwarfObjMain.main ()
