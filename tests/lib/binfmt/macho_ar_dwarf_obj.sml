(* libraries: test/unit binary compress json binfmt binfmt/obj *)
(* Unit tests for BinfmtMacho (thin 64-bit, Universal Fat, ad-hoc SHA-256
   CodeDirectory), BinfmtAr (GNU & BSD archives with symbol index), BinfmtDwarf
   (.debug_line, .debug_info, .eh_frame CFI unwind), BinfmtWasm, BinfmtObj
   mini linker, and BinfmtPretty (docs/plans/lib/binfmt.md, M5-M9). *)
structure BinfmtMachoArDwarfObjTests =
struct
  val check = Expect.that

  fun raisesKind (expected : BinfmtError.kind, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle BinfmtError.Error {kind, ...} => kind = expected
         | _ => false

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

  fun testWasmImportsAndBounds () =
    let
      (* Section 2 (import): 3 imports: func env.log, mem env.mem (min=1,max=4), global env.g (i32 mut=0) *)
      val impBuf = ByteBuf.new 64
      fun pushName (b, s) =
        let val v = Byte.stringToBytes s
        in Leb128.pushUnsigned (b, IntInf.fromInt (Word8Vector.length v)); ByteBuf.pushBytes (b, v) end
      val () = (
        Leb128.pushUnsigned (impBuf, IntInf.fromInt 3);
        pushName (impBuf, "env"); pushName (impBuf, "log"); ByteBuf.pushIntByte (impBuf, 0); Leb128.pushUnsigned (impBuf, IntInf.fromInt 0);
        pushName (impBuf, "env"); pushName (impBuf, "mem"); ByteBuf.pushIntByte (impBuf, 2); ByteBuf.pushIntByte (impBuf, 1); Leb128.pushUnsigned (impBuf, IntInf.fromInt 1); Leb128.pushUnsigned (impBuf, IntInf.fromInt 4);
        pushName (impBuf, "env"); pushName (impBuf, "g"); ByteBuf.pushIntByte (impBuf, 3); ByteBuf.pushIntByte (impBuf, 0x7F); ByteBuf.pushIntByte (impBuf, 0)
      )
      (* Section 7 (export): 1 export: func main -> 0 *)
      val expBuf = ByteBuf.new 32
      val () = (
        Leb128.pushUnsigned (expBuf, IntInf.fromInt 1);
        pushName (expBuf, "main"); ByteBuf.pushIntByte (expBuf, 0); Leb128.pushUnsigned (expBuf, IntInf.fromInt 0)
      )
      val wasmBytes = BinfmtWasm.encode [
        {id = 2, customName = NONE, data = ByteBuf.toVector impBuf},
        {id = 7, customName = NONE, data = ByteBuf.toVector expBuf}
      ]
      val parsedW = BinfmtWasm.parse BinfmtLimits.strict wasmBytes
      val parsedObj = BinfmtObj.parse BinfmtLimits.strict wasmBytes

      (* Malformed custom section whose name length exceeds its own section size *)
      val badCustom = Word8Vector.fromList [
        0w0, 0wx61, 0wx73, 0wx6D, 0w1, 0w0, 0w0, 0w0,
        0w0, 0w2, 0w50, 0wx61, (* id=0, sz=2, nameLen=50 > 1 remaining byte *)
        0w0, 0w2, 0w1, 0wx62
      ]
      (* Tight maxSymbols rejects 3 imports *)
      val tinySymLim : BinfmtLimits.limits = {
        mode = BinfmtLimits.Strict, maxFileBytes = 65536, maxSections = 16,
        maxSegments = 16, maxSymbols = 2, maxRelocations = 16,
        maxArchiveMembers = 16, maxDecompressedBytes = 65536, maxDwarfDepth = 16
      }
    in
      check ("WASM Section 2 imports and Section 7 exports decode cleanly in BinfmtWasm and BinfmtObj",
             length (#imports parsedW) = 3
             andalso #imports parsedObj = ["env.log", "env.mem", "env.g"]
             andalso #exports parsedObj = ["main"]);
      check ("WASM rejects custom name exceeding section bounds",
             raisesKind (BinfmtError.TruncatedData, fn () => BinfmtWasm.parse BinfmtLimits.strict badCustom));
      check ("WASM enforces maxSymbols on imports",
             raisesKind (BinfmtError.LimitExceeded, fn () => BinfmtWasm.parse tinySymLim wasmBytes));
      check ("WASM encode rejects out-of-range section id",
             raisesKind (BinfmtError.InvalidSection, fn () =>
               BinfmtWasm.encode [{id = 300, customName = NONE, data = Word8Vector.fromList []}]))
    end

  fun testElfCompressedAndPretty () =
    let
      val rawPayload = Byte.stringToBytes "zstd compressed debug section payload repeated repeated repeated!"
      val zstBytes = Zstd.compress Deflate.Default rawPayload
      val chdr = ByteBuf.new (24 + Word8Vector.length zstBytes)
      val () = (
        ByteBuf.pushU32LE (chdr, 0w2); (* ELFCOMPRESS_ZSTD *)
        ByteBuf.pushU32LE (chdr, 0w0);
        ByteBuf.pushU64LE (chdr, IntInf.fromInt (Word8Vector.length rawPayload));
        ByteBuf.pushU64LE (chdr, IntInf.fromInt 4);
        ByteBuf.pushBytes (chdr, zstBytes)
      )
      val elfBytes = BinfmtElf.encodeObject {
        target = BinfmtArch.linuxX86_64,
        sections = [
          {name = ".debug_zst", shType = BinfmtElf.shtProgbits, flags = BinfmtElf.shfCompressed,
           addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = ByteBuf.toVector chdr}
        ],
        symbols = [], relocations = []
      }
      val objBin = BinfmtObj.parse BinfmtLimits.strict elfBytes
      val secZ = Option.valOf (BinfmtObj.findSection (".debug_zst", objBin))

      (* ch_size mismatch in strict mode *)
      val badChdr = ByteBuf.new (24 + Word8Vector.length zstBytes)
      val () = (
        ByteBuf.pushU32LE (badChdr, 0w2);
        ByteBuf.pushU32LE (badChdr, 0w0);
        ByteBuf.pushU64LE (badChdr, IntInf.fromInt (Word8Vector.length rawPayload + 10));
        ByteBuf.pushU64LE (badChdr, IntInf.fromInt 1);
        ByteBuf.pushBytes (badChdr, zstBytes)
      )
      val badElf = BinfmtElf.encodeObject {
        target = BinfmtArch.linuxX86_64,
        sections = [
          {name = ".debug_bad", shType = BinfmtElf.shtProgbits, flags = BinfmtElf.shfCompressed,
           addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = ByteBuf.toVector badChdr}
        ],
        symbols = [], relocations = []
      }
      val tinyDecompLim : BinfmtLimits.limits = {
        mode = BinfmtLimits.Strict, maxFileBytes = 65536, maxSections = 16,
        maxSegments = 16, maxSymbols = 64, maxRelocations = 64,
        maxArchiveMembers = 16, maxDecompressedBytes = 16, maxDwarfDepth = 16
      }

      (* DWARF summary in BinfmtPretty + 64-bit size in toJson *)
      val lineBytes = BinfmtDwarf.encodeLineProgramV4 {
        order = Binary.LittleEndian, addressSize = 8,
        directories = ["src"], files = [("p.sml", 1)],
        rows = [{address = IntInf.fromInt 0x401000, fileIndex = 1, line = 1, column = 1, isStmt = true}],
        endAddress = IntInf.fromInt 0x401004
      }
      val dwarfElf = BinfmtElf.encodeExecutable {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000, entryOffset = IntInf.fromInt 0,
        code = Word8Vector.fromList [0wxC3], rodata = Word8Vector.fromList [], data = Word8Vector.fromList [],
        symbols = [],
        extraSections = [{name = ".debug_line", shType = BinfmtElf.shtProgbits, flags = IntInf.fromInt 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = lineBytes}]
      }
      val dwarfBin = BinfmtObj.parse BinfmtLimits.strict dwarfElf
      val prettyOut = BinfmtPretty.toPretty 0 dwarfBin
      val hugeSecBin : BinfmtObj.binary = {
        target = #target dwarfBin, kind = #kind dwarfBin, entryPoint = #entryPoint dwarfBin,
        sections = [{name = ".huge", kind = BinfmtObj.Bss, addr = IntInf.fromInt 0x400000, size = IntInf.pow (IntInf.fromInt 2, 40), align = 16, data = Word8Vector.fromList []}],
        symbols = [], relocations = [], imports = [], exports = [], buildId = NONE, linePrograms = [], ehFrame = NONE
      }
      val jsonStr = Json.encode (BinfmtPretty.toJson hugeSecBin)
    in
      check ("ZSTD SHF_COMPRESSED section decompresses and updates size/align in BinfmtObj",
             #data secZ = rawPayload
             andalso #size secZ = IntInf.fromInt (Word8Vector.length rawPayload)
             andalso #align secZ = 4);
      check ("SHF_COMPRESSED exceeding maxDecompressedBytes fails with LimitExceeded in BinfmtObj",
             raisesKind (BinfmtError.LimitExceeded, fn () => BinfmtObj.parse tinyDecompLim elfBytes));
      check ("SHF_COMPRESSED ch_size mismatch fails in Strict mode",
             raisesKind (BinfmtError.InvalidSection, fn () => BinfmtObj.parse BinfmtLimits.strict badElf));
      check ("BinfmtPretty renders DWARF summary and handles 64-bit sizes in JSON",
             String.isSubstring "-- DWARF --" prettyOut
             andalso String.isSubstring ".debug_line: 1 program(s)" prettyOut
             andalso String.isSubstring "1099511627776" jsonStr)
    end

  fun testSymbolLookupAndObjectBuilders () =
    let
      val code = Word8Vector.fromList [0wx90, 0wx90, 0wx90, 0wxC3]
      val dat = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]
      (* COFF alignment preservation and 32-bit width detection *)
      val coff32 = BinfmtObj.buildObject {
        target = BinfmtArch.windowsI386,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 64, data = code}],
        symbols = [{name = "_f", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val parsedCoff32 = BinfmtObj.parse BinfmtLimits.strict coff32
      val coffText = Option.valOf (BinfmtObj.findSection (".text", parsedCoff32))

      (* Mach-O with __data as section 1 and __text as section 2: isFunction must check section kind! *)
      val macObj = BinfmtObj.buildObject {
        target = BinfmtArch.macosX86_64,
        sections = [
          {name = ".data", kind = BinfmtObj.Data, align = 8, data = dat},
          {name = ".text", kind = BinfmtObj.Code, align = 16, data = code},
          {name = ".bss", kind = BinfmtObj.Bss, align = 8, data = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]}
        ],
        symbols = [
          {name = "my_var", sectionName = SOME ".data", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = false},
          {name = "my_fn", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}
        ],
        relocations = []
      }
      val parsedMac = BinfmtObj.parse BinfmtLimits.strict macObj
      val macVar = Option.valOf (BinfmtObj.findSymbol ("_my_var", parsedMac))
      val macFn = Option.valOf (BinfmtObj.findSymbol ("_my_fn", parsedMac))
      val macBss = Option.valOf (BinfmtObj.findSection ("__bss", parsedMac))

      (* symbolAtAddress: sized symbol beats unsized; gap after sized symbol does not match earlier unsized symbol *)
      val synthBin : BinfmtObj.binary = {
        target = BinfmtArch.linuxX86_64, kind = BinfmtObj.Executable, entryPoint = NONE,
        sections = [], relocations = [], imports = [], exports = [], buildId = NONE, linePrograms = [], ehFrame = NONE,
        symbols = [
          {name = "file.c", sectionName = NONE, address = IntInf.fromInt 0, size = IntInf.fromInt 0, isGlobal = false, isDefined = true, isFunction = false},
          {name = "alias_zero", sectionName = SOME ".text", address = IntInf.fromInt 0x401000, size = IntInf.fromInt 0, isGlobal = false, isDefined = true, isFunction = false},
          {name = "real_fn", sectionName = SOME ".text", address = IntInf.fromInt 0x401000, size = IntInf.fromInt 16, isGlobal = true, isDefined = true, isFunction = true}
        ]
      }
    in
      check ("COFF32 width is Bits32 and section alignment 64 roundtrips",
             #width (#target parsedCoff32) = BinfmtArch.Bits32
             andalso #align coffText = 64);
      check ("Mach-O isFunction uses section kind (not hardcoded section 1) and classifies .bss as Bss",
             not (#isFunction macVar) andalso #isFunction macFn andalso #kind macBss = BinfmtObj.Bss);
      check ("symbolAtAddress prefers sized symbol over unsized alias and rejects gap past sized symbol",
             Option.map #name (BinfmtObj.symbolAtAddress (synthBin, IntInf.fromInt 0x401004)) = SOME "real_fn"
             andalso not (Option.isSome (BinfmtObj.symbolAtAddress (synthBin, IntInf.fromInt 0x401020))));
      check ("buildObject rejects unknown Mach-O section in symbol and out-of-range COFF offset",
             raisesKind (BinfmtError.InvalidSymbol, fn () =>
               BinfmtObj.buildObject {
                 target = BinfmtArch.macosX86_64,
                 sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
                 symbols = [{name = "bad", sectionName = SOME ".missing", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
                 relocations = []
               })
             andalso raisesKind (BinfmtError.InvalidSymbol, fn () =>
               BinfmtObj.buildObject {
                 target = BinfmtArch.windowsX86_64,
                 sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
                 symbols = [{name = "neg", sectionName = SOME ".text", offset = IntInf.fromInt ~1, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
                 relocations = []
               }))
    end

  fun testMiniLinkerLocalsAndValidation () =
    let
      (* Two objects both defining a local symbol "local_step" + calling their own local_step! *)
      val codeA = Word8Vector.fromList [
        0wxE8, 0w0, 0w0, 0w0, 0w0, (* 0..4: call local_step (at off 8) *)
        0wx90, 0wx90, 0wx90,       (* 5..7: padding *)
        0wxC3                      (* 8: local_step *)
      ]
      val codeB = Word8Vector.fromList [
        0wxE8, 0w0, 0w0, 0w0, 0w0, (* 0..4: call local_step (at off 6) *)
        0wx90,                     (* 5: padding *)
        0wxC3                      (* 6: local_step *)
      ]
      val objA = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = codeA}],
        symbols = [
          {name = "_start", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 5, isGlobal = true, isFunction = true},
          {name = "local_step", sectionName = SOME ".text", offset = IntInf.fromInt 8, size = IntInf.fromInt 1, isGlobal = false, isFunction = true}
        ],
        relocations = [{sectionName = ".text", offset = IntInf.fromInt 1, symName = "local_step", kind = BinfmtArch.PcRel32, addend = IntInf.fromInt ~4}]
      }
      val objB = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = codeB}],
        symbols = [
          {name = "other_fn", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 5, isGlobal = true, isFunction = true},
          {name = "local_step", sectionName = SOME ".text", offset = IntInf.fromInt 6, size = IntInf.fromInt 1, isGlobal = false, isFunction = true}
        ],
        relocations = [{sectionName = ".text", offset = IntInf.fromInt 1, symName = "local_step", kind = BinfmtArch.PcRel32, addend = IntInf.fromInt ~4}]
      }
      val linked = BinfmtObj.linkElf64 {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000,
        entrySymbol = "_start", objects = [objA, objB], archives = []
      }
      val bin = BinfmtObj.parse BinfmtLimits.strict linked
      val textSec = Option.valOf (BinfmtObj.findSection (".text", bin))
      (* In objA at offset 1: target = off 8, place = off 1, addend = -4 -> disp = 8 - 1 - 4 = 3 *)
      val dispA = Binary.getI32 Binary.LittleEndian (#data textSec, 1)
      (* In objB (aligned to 16) at offset 17: target = 16+6=22, place = 17, addend = -4 -> disp = 22 - 17 - 4 = 1 *)
      val dispB = Binary.getI32 Binary.LittleEndian (#data textSec, 17)

      (* Pull entrySymbol from archive with objects = [] *)
      val ar = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("start.o", objA)]}
      val fromAr = BinfmtObj.linkElf64 {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000,
        entrySymbol = "_start", objects = [], archives = [ar]
      }
      val fromArBin = BinfmtObj.parse BinfmtLimits.strict fromAr

      (* Out-of-bounds relocation offset rejected *)
      val badRelocObj = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = Word8Vector.fromList [0wxC3]}],
        symbols = [{name = "_start", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 1, isGlobal = true, isFunction = true}],
        relocations = [{sectionName = ".text", offset = IntInf.fromInt 10, symName = "_start", kind = BinfmtArch.PcRel32, addend = IntInf.fromInt ~4}]
      }
    in
      check ("mini linker isolates same-named local symbols across objects",
             dispA = Int32.fromInt 3 andalso dispB = Int32.fromInt 1);
      check ("mini linker pulls entrySymbol from archive when objects is empty",
             #kind fromArBin = BinfmtObj.Executable
             andalso Option.isSome (BinfmtObj.findSymbol ("_start", fromArBin)));
      check ("mini linker rejects out-of-bounds relocation offset and non-ELF64 targets",
             raisesKind (BinfmtError.InvalidRelocation, fn () =>
               BinfmtObj.linkElf64 {
                 target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000,
                 entrySymbol = "_start", objects = [badRelocObj], archives = []
               })
             andalso raisesKind (BinfmtError.UnsupportedFormat, fn () =>
               BinfmtObj.linkElf64 {
                 target = BinfmtArch.linuxI386, baseAddr = IntInf.fromInt 0x400000,
                 entrySymbol = "_start", objects = [], archives = []
               }))
    end

  val tests =
    Test.describe "binfmt/macho_ar_dwarf_obj"
      [Test.it "macho-fat-and-ar" testMachoFatAndAr,
       Test.it "dwarf-wasm-and-mini-linker" testDwarfWasmAndMiniLinker,
       Test.it "wasm-imports-and-bounds" testWasmImportsAndBounds,
       Test.it "elf-compressed-and-pretty" testElfCompressedAndPretty,
       Test.it "symbol-lookup-and-object-builders" testSymbolLookupAndObjectBuilders,
       Test.it "mini-linker-locals-and-validation" testMiniLinkerLocalsAndValidation]
end

structure BinfmtMachoArDwarfObjMain = Main (struct val name = "binfmt/macho_ar_dwarf_obj" val tests = BinfmtMachoArDwarfObjTests.tests end)
val () = BinfmtMachoArDwarfObjMain.main ()
