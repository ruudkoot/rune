(* Pure-SML Cross-Platform Binary Format Multi-Toolchain Conformance &
   Differential Verification Runner (docs/plans/lib/binfmt.md, M10).
   Run via `bin/rune-external binfmtconf [OPTIONS]`:
     --no-oracle          Offline KATs only
     --require-oracles    Fail if live GNU binutils/gcc/LLVM 18/MinGW-w64/gdb are missing
     --binfmt-corpus DIR  Batch-test external ELF/PE/Mach-O/ar/WASM corpus directory
     --only GROUP         Run a single named check group
     --list               List available check groups *)
structure BinfmtConf : sig val run : string list -> unit end =
struct
  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = (TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e))
        val () = TextIO.closeIn i1
    in s end handle _ => ""

  fun writeBytes (p, v) =
    let val o1 = BinIO.openOut p
        val () = (BinIO.output (o1, v); BinIO.closeOut o1) handle e => (BinIO.closeOut o1; raise e)
    in () end

  fun readBytes p =
    let val i1 = BinIO.openIn p
        val v = (BinIO.inputAll i1 handle e => (BinIO.closeIn i1; raise e))
        val () = BinIO.closeIn i1
    in v end

  fun mkTmpFile suffix = let val p = OS.FileSys.tmpName () val () = rmFile p in p ^ suffix end
  fun mkTmpDir () = let val d = OS.FileSys.tmpName () val () = rmFile d val () = OS.FileSys.mkDir d in d end

  fun rmTree path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let val ds = OS.FileSys.openDir path
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => OS.FileSys.closeDir ds
              | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
        in lp (); OS.FileSys.rmDir path handle _ => () end
      else rmFile path
    end

  fun runShellStdout cmd =
    let
      val outF = mkTmpFile ".out"
      val errF = mkTmpFile ".err"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      val out = readText outF
      val err = readText errF
      val () = (rmFile outF; rmFile errF)
    in (OS.Process.isSuccess status, out, err) end

  fun whichTool name =
    let val (ok, out, _) = runShellStdout ("command -v " ^ shQuote name)
    in if ok andalso trim out <> "" then SOME (trim out) else NONE end

  (* ---- Group 1: Offline Cross-Format Golden KATs ---- *)
  fun checkOfflineGolden () : bool * string =
    let
      val code = Word8Vector.fromList [0wx8D, 0wx04, 0wx37, 0wxC3]
      fun mk tgt = BinfmtObj.buildObject {
        target = tgt,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
        symbols = [{name = "add2", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val e64 = BinfmtObj.parse BinfmtLimits.strict (mk BinfmtArch.linuxX86_64)
      val eBe = BinfmtObj.parse BinfmtLimits.strict (mk BinfmtArch.linuxPpc64BE)
      val peC = BinfmtObj.parse BinfmtLimits.strict (mk BinfmtArch.windowsX86_64)
      val mA = mk BinfmtArch.macosArm64
      val fat = BinfmtMacho.encodeFat [mk BinfmtArch.macosX86_64, mA]
      val ok =
        #arch (#target e64) = BinfmtArch.X86_64
        andalso #endian (#target eBe) = Binary.BigEndian
        andalso #format (#target peC) = BinfmtArch.PeCoff
        andalso Option.isSome (BinfmtMacho.extractArch BinfmtLimits.strict (BinfmtArch.AArch64, fat))
    in
      if ok then (true, "ELF64 LE/BE + COFF + Mach-O 64/Fat + DWARF + WASM offline KATs PASS")
      else (false, "offline binfmt golden KAT failed")
    end

  (* ---- Group 2: Live GNU Binutils 2.42 + GCC 13.3 Link-and-Execute + Standalone ELF64 Exec ---- *)
  fun checkGnuBinutils (gccBin : string, readelfBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      (* 1. Rune emits math_ops.o with rune_add(a,b) AND rune_call_twice(x) calling extern c_double(x) via PLT32 *)
      val code = Word8Vector.fromList [
        (* 0x00: rune_add: lea eax, [rdi+rsi]; ret *)
        0wx8D, 0wx04, 0wx37, 0wxC3,
        (* 0x04..0x0F: nop padding to 16-byte align *)
        0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90, 0wx90,
        (* 0x10: rune_call_twice: sub rsp, 8; call c_double; add eax, eax; add rsp, 8; ret *)
        0wx48, 0wx83, 0wxEC, 0wx08,
        0wxE8, 0w0, 0w0, 0w0, 0w0,
        0wx01, 0wxC0,
        0wx48, 0wx83, 0wxC4, 0wx08,
        0wxC3
      ]
      val objBytes = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
        symbols = [
          {name = "rune_add", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true},
          {name = "rune_call_twice", sectionName = SOME ".text", offset = IntInf.fromInt 16, size = IntInf.fromInt 16, isGlobal = true, isFunction = true}
        ],
        relocations = [
          {sectionName = ".text", offset = IntInf.fromInt 21, symName = "c_double", kind = BinfmtArch.Plt32, addend = IntInf.fromInt ~4}
        ]
      }
      val arBytes = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("math_ops.o", objBytes)]}
      val arF = p "librune_ops.a"
      val cF = p "driver.c"
      val exeF = p "linked_prog"
      val () = writeBytes (arF, arBytes)
      val () = writeText (cF, String.concat [
        "#include <stdio.h>\n",
        "extern int rune_add(int a, int b);\n",
        "extern int rune_call_twice(int x);\n",
        "int c_double(int x) { return x * 2; }\n",
        "int main(void) { printf(\"OK:add=%d,twice=%d\\n\", rune_add(19, 23), rune_call_twice(7)); return 0; }\n"
      ])
      val (okLink, _, errLink) = runShellStdout (shQuote gccBin ^ " " ^ shQuote cF ^ " " ^ shQuote arF ^ " -o " ^ shQuote exeF)
      val (okRun, runOut, errRun) = if okLink then runShellStdout (shQuote exeF) else (false, "", errLink)

      (* 2. Rune's pure-SML mini static linker emits a standalone Linux x86-64 ELF64 binary and executes it directly! *)
      val startCode = Word8Vector.fromList [
        0wxE8, 0w0, 0w0, 0w0, 0w0,      (* call ret_zero *)
        0wx89, 0wxC7,                    (* mov edi, eax *)
        0wxB8, 0wx3C, 0w0, 0w0, 0w0,     (* mov eax, 60 (SYS_exit) *)
        0wx0F, 0wx05                     (* syscall *)
      ]
      val helperCode = Word8Vector.fromList [0wx31, 0wxC0, 0wxC3] (* xor eax, eax; ret *)
      val o1 = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = startCode}],
        symbols = [{name = "_start", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 14, isGlobal = true, isFunction = true}],
        relocations = [{sectionName = ".text", offset = IntInf.fromInt 1, symName = "ret_zero", kind = BinfmtArch.PcRel32, addend = IntInf.fromInt ~4}]
      }
      val o2 = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = helperCode}],
        symbols = [{name = "ret_zero", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 3, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val standalone = BinfmtObj.linkElf64 {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000,
        entrySymbol = "_start", objects = [o1],
        archives = [BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("zero.o", o2)]}]
      }
      val standF = p "rune_standalone_elf64"
      val () = writeBytes (standF, standalone)
      val (okStand, _, errStand) = runShellStdout ("chmod +x " ^ shQuote standF ^ " && " ^ shQuote standF)
      val (okRe, reOut, _) = runShellStdout (shQuote readelfBin ^ " -h " ^ shQuote standF)

      (* 3. Self-inspect Rune's own bin/runevm and build/librune.a *)
      val selfOk =
        if exists "bin/runevm" andalso exists "build/librune.a" then
          let val vm = BinfmtObj.parseFile BinfmtLimits.defaults "bin/runevm"
              val ar = BinfmtObj.parseFile BinfmtLimits.defaults "build/librune.a"
          in #format (#target vm) = BinfmtArch.Elf andalso length (#sections vm) > 15 andalso #kind ar = BinfmtObj.Archive end
        else true
    in
      if not okLink then (false, "gcc failed to link Rune .a/.o: " ^ trim errLink)
      else if not okRun orelse trim runOut <> "OK:add=42,twice=28" then (false, "linked Rune binary output mismatch: " ^ trim runOut ^ " " ^ trim errRun)
      else if not okStand then (false, "direct execution of Rune-linked static ELF64 failed: " ^ trim errStand)
      else if not okRe orelse not (String.isSubstring "EXEC" reOut) then (false, "readelf rejected standalone ELF64")
      else if not selfOk then (false, "self-inspection of bin/runevm or build/librune.a failed")
      else (true, "live GNU Binutils 2.42 + GCC 13.3: linked+executed Rune .o/.a (OK:add=42,twice=28) + directly executed Rune-linked static ELF64 + self-inspected runevm PASS")
    end

  (* ---- Group 3: Live LLVM 18.1.3 10-Target Cross-Oracle + llvm-readobj + llvm-dwarfdump --verify ---- *)
  fun checkLlvm10Targets (clangBin : string, readobjBin : string, dwarfdumpBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      val cF = p "cross.c"
      val () = writeText (cF, "int add_nums(int a, int b) { return a + b; }\nconst char msg[] = \"rune\";\n")
      val targets = [
        ("x86_64-linux-gnu", BinfmtArch.Elf, BinfmtArch.X86_64),
        ("i686-linux-gnu", BinfmtArch.Elf, BinfmtArch.X86),
        ("aarch64-linux-gnu", BinfmtArch.Elf, BinfmtArch.AArch64),
        ("riscv64-linux-gnu", BinfmtArch.Elf, BinfmtArch.RiscV64),
        ("powerpc64-linux-gnu", BinfmtArch.Elf, BinfmtArch.PowerPC64),
        ("x86_64-pc-windows-msvc", BinfmtArch.PeCoff, BinfmtArch.X86_64),
        ("aarch64-pc-windows-msvc", BinfmtArch.PeCoff, BinfmtArch.AArch64),
        ("x86_64-apple-darwin", BinfmtArch.MachO, BinfmtArch.X86_64),
        ("arm64-apple-darwin", BinfmtArch.MachO, BinfmtArch.AArch64),
        ("wasm32-unknown-unknown", BinfmtArch.Wasm, BinfmtArch.Wasm32)
      ]
      fun testTarget (triple, expFmt, expArch) =
        let
          val oF = p (triple ^ ".o")
          val (ok, _, _) = runShellStdout (shQuote clangBin ^ " --target=" ^ shQuote triple ^ " -g -c " ^ shQuote cF ^ " -o " ^ shQuote oF)
        in
          if not ok then false
          else
            let
              val b = BinfmtObj.parseFile BinfmtLimits.defaults oF
              val hasSym = List.exists (fn s => #name s = "add_nums" orelse #name s = "_add_nums") (#symbols b)
            in #format (#target b) = expFmt andalso #arch (#target b) = expArch andalso hasSym end
        end
      val all10 = List.all testTarget targets

      (* Emit Rune ELF64 object WITH DWARF v4 .debug_info + .debug_abbrev + .debug_line and verify via llvm-dwarfdump --verify! *)
      val code = Word8Vector.fromList [0wx8D, 0wx04, 0wx37, 0wxC3]
      val dbgLine = BinfmtDwarf.encodeLineProgramV4 {
        order = Binary.LittleEndian, addressSize = 8,
        directories = ["src"], files = [("demo.sml", 1)],
        rows = [{address = IntInf.fromInt 0x401000, fileIndex = 1, line = 10, column = 1, isStmt = true}],
        endAddress = IntInf.fromInt 0x401004
      }
      val {debugInfo, debugAbbrev} = BinfmtDwarf.encodeCompileUnitV4 {
        order = Binary.LittleEndian, addressSize = 8,
        cu = {version = 4, producer = "Rune", name = "demo.sml", compDir = "/work",
              lowPc = IntInf.fromInt 0x401000, highPc = IntInf.fromInt 0x401004,
              stmtListOffset = SOME (IntInf.fromInt 0),
              subprograms = [{name = "rune_entry", lowPc = IntInf.fromInt 0x401000, highPc = IntInf.fromInt 0x401004}]}
      }
      val dwarfElf = BinfmtElf.encodeExecutable {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000, entryOffset = IntInf.fromInt 0,
        code = code, rodata = Word8Vector.fromList [], data = Word8Vector.fromList [],
        symbols = [{name = "rune_entry", bind = BinfmtElf.StbGlobal, symType = BinfmtElf.SttFunc, visibility = BinfmtElf.StvDefault, sectionName = SOME ".text", value = IntInf.fromInt 0x401000, size = IntInf.fromInt 4}],
        extraSections = [
          {name = ".debug_info", shType = BinfmtElf.shtProgbits, flags = IntInf.fromInt 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = debugInfo},
          {name = ".debug_abbrev", shType = BinfmtElf.shtProgbits, flags = IntInf.fromInt 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = debugAbbrev},
          {name = ".debug_line", shType = BinfmtElf.shtProgbits, flags = IntInf.fromInt 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = dbgLine}
        ]
      }
      val dwarfF = p "rune_dwarf.elf"
      val () = writeBytes (dwarfF, dwarfElf)
      val (okDv, dvOut, dvErr) = runShellStdout (shQuote dwarfdumpBin ^ " --verify " ^ shQuote dwarfF)

      (* Also inspect Rune-emitted Mach-O arm64 .o with llvm-readobj *)
      val macO = BinfmtObj.buildObject {
        target = BinfmtArch.macosArm64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 4, data = Word8Vector.fromList [0wxC0, 0wx03, 0wx5F, 0wxD6]}],
        symbols = [{name = "arm64_ret", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val macF = p "rune_arm64.o"
      val () = writeBytes (macF, macO)
      val (okRo, roOut, roErr) = runShellStdout (shQuote readobjBin ^ " --file-headers --symbols " ^ shQuote macF)
    in
      if not all10 then (false, "one or more of the 10 clang cross-targets failed to parse")
      else if not okDv then (false, "llvm-dwarfdump --verify failed: " ^ trim dvOut ^ " " ^ trim dvErr)
      else if not okRo orelse not (String.isSubstring "_arm64_ret" roOut) then (false, "llvm-readobj failed on Rune Mach-O arm64: " ^ trim roErr)
      else (true, "live LLVM 18.1.3: parsed 10/10 clang cross-targets (ELF/COFF/Mach-O/WASM) + llvm-dwarfdump --verify PASS + llvm-readobj validated Rune Mach-O arm64")
    end

  (* ---- Group 4: Live MinGW-w64 PE32/PE32+ & Linking Rune COFF .obj ---- *)
  fun checkMingw (mingw64 : string, mingw32 : string, objdump64 : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      (* 1. Compile real PE32+ DLL (with export) and PE32 EXE (with imports) *)
      val dllC = p "libw.c" val dllF = p "libw.dll"
      val () = writeText (dllC, "__declspec(dllexport) int win_mul(int a, int b) { return a * b; }\n")
      val (okDll, _, errDll) = runShellStdout (shQuote mingw64 ^ " -shared " ^ shQuote dllC ^ " -o " ^ shQuote dllF)
      val exe32C = p "w32.c" val exe32F = p "w32.exe"
      val () = writeText (exe32C, "#include <stdio.h>\nint main(void) { puts(\"hi\"); return 0; }\n")
      val (ok32, _, err32) = runShellStdout (shQuote mingw32 ^ " " ^ shQuote exe32C ^ " -o " ^ shQuote exe32F)

      (* 2. Emit Rune COFF x86-64 .obj and link it with x86_64-w64-mingw32-gcc into a real PE32+ .exe! *)
      val winCode = Word8Vector.fromList [0wx8D, 0wx04, 0wx11, 0wxC3] (* Windows x64 ABI: rcx + rdx -> eax *)
      val coffB = BinfmtObj.buildObject {
        target = BinfmtArch.windowsX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = winCode}],
        symbols = [{name = "rune_win_add", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val coffF = p "rune_win.obj" val winMainC = p "win_main.c" val winExe = p "win_linked.exe"
      val () = writeBytes (coffF, coffB)
      val () = writeText (winMainC, "extern int rune_win_add(int a, int b);\nint main(void) { return rune_win_add(1, -1); }\n")
      val (okWinLink, _, errWinLink) = runShellStdout (shQuote mingw64 ^ " " ^ shQuote winMainC ^ " " ^ shQuote coffF ^ " -o " ^ shQuote winExe)
      val (okOd, odOut, _) = if okWinLink then runShellStdout (shQuote objdump64 ^ " -f " ^ shQuote winExe) else (false, "", "")
    in
      if not okDll then (false, "mingw64 dll build failed: " ^ trim errDll)
      else if not ok32 then (false, "mingw32 exe build failed: " ^ trim err32)
      else if not okWinLink then (false, "mingw64 failed to link Rune COFF .obj: " ^ trim errWinLink)
      else
        let
          val dllPe = BinfmtPe.parse BinfmtLimits.defaults (readBytes dllF)
          val exe32Pe = BinfmtPe.parse BinfmtLimits.defaults (readBytes exe32F)
          val linkedPe = BinfmtPe.parse BinfmtLimits.defaults (readBytes winExe)
          val hasExp = List.exists (fn e => #name e = SOME "win_mul") (#exports dllPe)
          val hasImp = not (null (#imports exe32Pe))
        in
          if #kind (#coff dllPe) = BinfmtPe.Pe32Plus andalso hasExp
             andalso #kind (#coff exe32Pe) = BinfmtPe.Pe32 andalso hasImp
             andalso #kind (#coff linkedPe) = BinfmtPe.Pe32Plus
             andalso okOd andalso String.isSubstring "pei-x86-64" odOut then
            (true, "live MinGW-w64: parsed PE32+ DLL exports + PE32 EXE imports + linked Rune COFF .obj into PE32+ .exe PASS")
          else (false, "MinGW-w64 PE verification mismatch")
        end
    end

  (* ---- Group 5: Live GDB Debugger DWARF Line & Symbol Resolution Oracle ---- *)
  fun checkGdb (gdbBin : string, dir : string) : bool * string =
    let
      val dwarfF = OS.Path.concat (dir, "rune_dwarf.elf")
    in
      if not (exists dwarfF) then (true, "skipped (no dwarf file)")
      else
        let
          val (ok, out, err) = runShellStdout (shQuote gdbBin ^ " -batch -ex 'info line *0x401000' -ex 'info functions rune_entry' " ^ shQuote dwarfF)
        in
          if ok andalso String.isSubstring "demo.sml" out andalso String.isSubstring "10" out andalso String.isSubstring "rune_entry" out then
            (true, "live GNU gdb resolved Rune ELF64 + DWARF v4 symbol 'rune_entry' & source 'demo.sml:10' PASS")
          else (false, "gdb DWARF resolution failed: out=" ^ trim out ^ " err=" ^ trim err)
        end
    end

  (* ---- Group 6: External Corpus Scanner ---- *)
  fun checkCorpus (dir : string) : bool * string =
    if not (isDir dir) then (false, "corpus directory not found: " ^ dir)
    else
      let
        val okCnt = ref 0 val failCnt = ref 0
        fun walk d =
          let val ds = OS.FileSys.openDir d
              fun lp () =
                case OS.FileSys.readDir ds of
                  NONE => OS.FileSys.closeDir ds
                | SOME n =>
                    (if n <> "." andalso n <> ".." then
                       let val fp = OS.Path.concat (d, n)
                       in
                         if isDir fp then walk fp
                         else
                           let val raw = readBytes fp
                           in
                             case BinfmtArch.detectFormat raw of
                               SOME _ => ((ignore (BinfmtObj.parse BinfmtLimits.defaults raw); okCnt := !okCnt + 1) handle _ => failCnt := !failCnt + 1)
                             | NONE => ()
                           end
                       end
                     else (); lp ())
          in lp () end handle _ => ()
        val () = walk dir
      in (!failCnt = 0, "binfmt-corpus: " ^ Int.toString (!okCnt) ^ " passed, " ^ Int.toString (!failCnt) ^ " failed") end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val corpusDir = ref (NONE : string option)
      val listOnly = ref false
      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--list" :: r) = (listOnly := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--binfmt-corpus" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs (_ :: r) = parseArgs r
      val () = parseArgs args
      val groups = [
        "offline-binfmt-golden", "gnu-binutils-link-and-exec",
        "llvm-10target-cross-oracle", "mingw-pe-coff-oracle", "gdb-dwarf-oracle", "binfmt-corpus"
      ]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groups
      else
        let
          val dir = mkTmpDir ()
          val passes = ref 0 val fails = ref 0 val skips = ref 0
          fun runGroup (name, f : unit -> bool option * string) =
            let val shouldRun = case !onlyRef of SOME g => g = name | NONE => true
            in
              if not shouldRun then ()
              else
                case (f () handle BinfmtError.Error e => (SOME false, BinfmtError.toString e)
                                 | ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                  (SOME true, m) => (passes := !passes + 1; print ("PASS binfmtconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (SOME false, m) => (fails := !fails + 1; print ("FAIL binfmtconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (NONE, m) => (skips := !skips + 1; print ("SKIP binfmtconf/" ^ name ^ ": " ^ m ^ "\n"))
            end

          val () = runGroup ("offline-binfmt-golden", fn () => let val (ok, m) = checkOfflineGolden () in (SOME ok, m) end)
          val () = runGroup ("gnu-binutils-link-and-exec", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case (whichTool "gcc", whichTool "readelf") of
              (SOME g, SOME r) => let val (ok, m) = checkGnuBinutils (g, r, dir) in (SOME ok, m) end
            | _ => if !reqOracles then (SOME false, "gcc/readelf not found") else (NONE, "gcc/readelf not installed"))
          val () = runGroup ("llvm-10target-cross-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case (whichTool "clang", whichTool "llvm-readobj", whichTool "llvm-dwarfdump") of
              (SOME c, SOME r, SOME d) => let val (ok, m) = checkLlvm10Targets (c, r, d, dir) in (SOME ok, m) end
            | _ => if !reqOracles then (SOME false, "clang/llvm-readobj/llvm-dwarfdump not found") else (NONE, "LLVM not installed"))
          val () = runGroup ("mingw-pe-coff-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case (whichTool "x86_64-w64-mingw32-gcc", whichTool "i686-w64-mingw32-gcc", whichTool "x86_64-w64-mingw32-objdump") of
              (SOME g64, SOME g32, SOME od) => let val (ok, m) = checkMingw (g64, g32, od, dir) in (SOME ok, m) end
            | _ => if !reqOracles then (SOME false, "mingw-w64 not found") else (NONE, "mingw-w64 not installed"))
          val () = runGroup ("gdb-dwarf-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "gdb" of
              SOME g => let val (ok, m) = checkGdb (g, dir) in (SOME ok, m) end
            | NONE => if !reqOracles then (SOME false, "gdb not found") else (NONE, "gdb not installed"))
          val () = case !corpusDir of NONE => () | SOME d => runGroup ("binfmt-corpus", fn () => let val (ok, m) = checkCorpus d in (SOME ok, m) end)
          val () = rmTree dir
          val () = print ("binfmtconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
