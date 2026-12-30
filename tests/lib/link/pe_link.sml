(* libraries: test/unit binary collections unicode digest aarch64 binfmt link *)
(* Unit tests of PeLink on every host (docs/plans/performance/ir-and-optimization.md,
   M20, R40-R42): objects made by BinfmtPe.encodeObject, an archive by
   BinfmtAr.encode, linked in memory and read back by BinfmtPe.parse. That
   Windows runs what it makes is windows/exe's to say. *)
structure PeLinkTests =
struct
  structure P = BinfmtPe
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val code = Word32.orb (P.scnCntCode, Word32.orb (P.scnMemExecute, P.scnMemRead))
  val readOnly = Word32.orb (P.scnCntInitializedData, P.scnMemRead)
  val writable = Word32.orb (readOnly, P.scnMemWrite)
  val zeros = Word32.orb (P.scnCntUninitializedData, Word32.orb (P.scnMemRead, P.scnMemWrite))
  val discardable = Word32.orb (readOnly, P.scnMemDiscardable)
  fun sec (name, flags, al, v) = {name = name, characteristics = flags, align = al, contents = P.Bytes v}
  fun global (name, section, value) = {name = name, place = P.InSection section, value = value, function = section = 0, external = true}
  fun local' (name, section, value) = {name = name, place = P.InSection section, value = value, function = section = 0, external = false}
  fun undefined name = {name = name, place = P.Undefined, value = 0, function = false, external = true}
  fun object (sections, symbols, relocations) =
    P.encodeObject {arch = BinfmtArch.X86_64, file = "t.c", sections = sections, symbols = symbols, relocations = relocations}
  fun rel (offset, typ, sym) = {offset = offset, rawType = typ, target = P.ToSymbol sym, addend = IntInf.fromInt 0}
  fun relS (offset, typ, section, addend) = {offset = offset, rawType = typ, target = P.ToSection section, addend = IntInf.fromInt addend}
  val (ADDR64, ADDR32NB, REL32, SECTION, SECREL) = (1, 3, 4, 10, 11)

  (* start: call helper; call *__imp_ExitProcess(%rip); call puts; ret; and msg, a word that holds its own address *)
  val main =
    object ([sec (".text", code, 16, bytes [0xE8, 0, 0, 0, 0, 0xFF, 0x15, 0, 0, 0, 0, 0xE8, 0, 0, 0, 0, 0xC3]),
             sec (".data", writable, 8, bytes [1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0, 0, 0, 0, 0]),
             sec (".xdata", readOnly, 4, P.encodeUnwindInfo []), sec (".pdata", readOnly, 4, bytes (List.tabulate (12, fn _ => 0)))],
            [global ("start", 0, 0), local' ("msg", 1, 8), undefined "helper", undefined "__imp_ExitProcess", undefined "puts"],
            [(0, [rel (1, REL32, 2), rel (7, REL32, 3), rel (12, REL32, 4)]), (1, [rel (8, ADDR64, 1)]),
             (3, [relS (0, ADDR32NB, 0, 0), relS (4, ADDR32NB, 0, 17), relS (8, ADDR32NB, 2, 0)])])
  (* helper: ret, its unwind entry before start's in the archive's order *)
  val helper = object ([sec (".text", code, 16, bytes [0xC3]), sec (".pdata", readOnly, 4, bytes (List.tabulate (12, fn _ => 0)))],
                       [global ("helper", 0, 0)], [(1, [relS (0, ADDR32NB, 0, 0), relS (4, ADDR32NB, 0, 1), relS (8, ADDR32NB, 0, 0)])])
  fun archiveOf ms = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = ms}
  val table = "# a comment\n\nentry start\nimport ExitProcess KERNEL32.dll\nimport puts msvcrt.dll\nimport strdup msvcrt.dll _strdup\n"
              ^ "data _fmode msvcrt.dll\ndigest 12-34\n"
  fun linkWith (debug, inputs) = PeLink.link {inputs = List.map (fn (n, v) => {name = n, bytes = v, made = false}) inputs, table = PeLink.table table, debug = debug}
  fun linked inputs =
    let val (exe, st) = linkWith (true, inputs) handle PeLink.Error m => raise Fail ("PeLink.Error " ^ m)
    in (exe, P.parse BinfmtLimits.strict exe, st) end
  fun refused (label, why, inputs) =
    Expect.that (label, (ignore (linkWith (true, inputs)); false) handle PeLink.Error m => String.isSubstring why m orelse raise Fail m)

  fun w32 (v, off) = Word32.toLargeIntX (Binary.getU32LE (v, off))
  fun rva (s : P.section) = Word32.toLargeInt (#virtualAddress s)
  fun section (name, p : P.pe) = case List.find (fn s : P.section => #name s = name) (#sections p) of SOME s => s | NONE => raise Fail ("no " ^ name)
  fun missing (name, p : P.pe) = not (List.exists (fn s : P.section => #name s = name) (#sections p))
  fun optional (p : P.pe) = valOf (#optional p)
  val I = IntInf.fromInt
  (* where a call at an offset of .text goes, from .text's beginning *)
  fun goes (text : P.section, off) = IntInf.+ (w32 (#data text, off), I (off + 4))

  fun testLink () =
    let
      val (exe, p, st) = linked [("main.o", main), ("libh.a", archiveOf [("helper.o", helper)])]
      val text = section (".text", p) and data = section (".data", p) and idata = section (".idata", p)
      val base = #imageBase (optional p)
      val slots = #1 (Vector.sub (#dataDirectories (optional p), 12))
      val stub = 32
    in
      Expect.that ("PE32+ of x86-64, from start on", #kind (#coff p) = P.Pe32Plus andalso #entryPointRva (optional p) = #virtualAddress text);
      Expect.that ("two objects, one from the archive", #objects st = 2 andalso #members st = 1 andalso #imports st = 2 andalso #dlls st = 2);
      Expect.that ("the call reaches helper, 32 bytes on", goes (text, 1) = I 32 andalso Word8Vector.sub (#data text, 32) = 0wxC3);
      Expect.that ("the call through the slot of ExitProcess, the first",
                   goes (text, 7) = IntInf.- (Word32.toLargeInt slots, rva text));
      Expect.that ("the call of puts to its stub, which jumps through the second DLL's slot",
                   goes (text, 12) = I 48 andalso Binary.getU16LE (#data text, 48) = 0x25FF
                   andalso goes (text, 50) = IntInf.+ (IntInf.- (Word32.toLargeInt slots, rva text), I 16));
      Expect.that ("the imports, by DLL", #imports p = [{dllName = "KERNEL32.dll", functions = ["ExitProcess"]},
                                                        {dllName = "msvcrt.dll", functions = ["puts"]}]);
      Expect.that ("msg's address, moved with the image",
                   Binary.getU64LE (#data data, 8) = IntInf.+ (base, IntInf.+ (rva data, I 8))
                   andalso #baseRelocs p = [{rva = Word32.+ (#virtualAddress data, 0w8), relocType = 10}]);
      Expect.that ("the unwind entries by address: start's, then helper's",
                   List.map #beginRva (#runtimeFunctions p) = [#virtualAddress text, Word32.+ (#virtualAddress text, 0w32)]
                   andalso #unwindEntries st = 2);
      Expect.that ("the slots are in .idata, which is read-only",
                   IntInf.>= (Word32.toLargeInt slots, rva idata) andalso Word32.andb (#characteristics idata, P.scnMemWrite) = 0w0);
      Expect.that ("no section writable and executable",
                   List.all (fn s : P.section => Word32.andb (#characteristics s, P.scnMemWrite) = 0w0
                                                 orelse Word32.andb (#characteristics s, P.scnMemExecute) = 0w0) (#sections p));
      Expect.that ("it may be moved, past 4 GiB, and its data not run", #dllCharacteristics (optional p) = 0x8160);
      Expect.that ("the same again", #1 (linkWith (true, [("main.o", main), ("libh.a", archiveOf [("helper.o", helper)])])) = exe)
    end

  (* a program that needs only what is given with it: start: ret *)
  fun start (sections, symbols, relocations) =
    object (sec (".text", code, 16, bytes [0xC3]) :: sections, global ("start", 0, 0) :: symbols, relocations)
  fun text' p = #data (section (".text", p))

  (* sections by the name after $, each group's from every object *)
  fun testOrder () =
    let
      fun crt (name, b) = sec (name, readOnly, 1, bytes [b])
      val a = start ([crt (".CRT$XCZ", 9), crt (".CRT$XCA", 1), crt (".rdata$zz", 0x5A), crt (".rdata", 0x41)], [], [])
      val b = object ([crt (".CRT$XCU", 5), crt (".CRT$XCA", 2), crt (".rdata", 0x42)], [], [])
      val (_, p, _) = linked [("a.o", a), ("b.o", b)]
      val rdata = #data (section (".rdata", p))
    in
      Expect.that (".CRT$XCA of both, then $XCU, then $XCZ",
                   Word8VectorSlice.vector (Word8VectorSlice.slice (#data (section (".CRT", p)), 0, SOME 4)) = bytes [1, 2, 5, 9]);
      Expect.that ("the plain sections, then $zz", Word8VectorSlice.vector (Word8VectorSlice.slice (rdata, 0, SOME 3)) = bytes [0x41, 0x42, 0x5A])
    end

  (* A COMDAT section as gcc writes one for a pointer to X: its own symbol
     (static, value 0, the selection in its auxiliary record), then its
     name. encodeObject makes none, so the record is patched. *)
  fun comdat (selection, value) =
    let
      val v = object ([{name = ".rdata$.refptr.X", characteristics = Word32.orb (readOnly, P.scnLnkComdat), align = 8, contents = P.Bytes (bytes [value])}],
                      [global (".refptr.X", 0, 0)], [])
      val p = P.parse BinfmtLimits.strict v
      (* .file's two records, the section's symbol; its auxiliary record's byte 14 *)
      val at = #pointerToSymbolTable (#coff p) + 18 * 3 + 14
    in Word8Vector.mapi (fn (i, b) => if i = at then Word8.fromInt selection else b) v end
  fun testComdat () =
    let
      val user = object ([sec (".data", writable, 8, bytes (List.tabulate (8, fn _ => 0)))], [undefined ".refptr.X", global ("user", 0, 0)], [(0, [rel (0, ADDR64, 0)])])
      val (_, p, st) = linked [("start.o", start ([], [undefined "user"], [])), ("a.o", comdat (2, 7)), ("b.o", comdat (2, 8)), ("user.o", user)]
      val rdata = section (".rdata", p)
    in
      Expect.that ("read back", let val v = P.parse BinfmtLimits.strict (comdat (2, 7))
                                in List.mapPartial P.comdat (#symbols v) = [P.Any] end);
      Expect.that ("one kept, the first", #dropped st = 1 andalso Word8Vector.sub (#data rdata, 0) = 0w7);
      Expect.that ("the reference to it", Binary.getU64LE (#data (section (".data", p)), 0) = IntInf.+ (#imageBase (optional p), rva rdata));
      refused ("two that may not be", "defined twice", [("start.o", start ([], [], [])), ("a.o", comdat (1, 7)), ("b.o", comdat (1, 8))])
    end

  (* the constructors' list, as the C start code walks it *)
  fun testLists () =
    let
      val a = start ([sec (".ctors", writable, 8, bytes (List.tabulate (8, fn _ => 0))), sec (".data", writable, 8, bytes (List.tabulate (8, fn _ => 0)))],
                     [undefined "__CTOR_LIST__", undefined "__image_base__"],
                     [(1, [relS (0, ADDR64, 0, 0)]), (2, [rel (0, ADDR64, 1)])])
      (* (libgcc has an empty list, for linkers that make none) *)
      val empty = object ([sec (".data", writable, 8, bytes (List.tabulate (16, fn k => if k < 8 then 255 else 0)))], [global ("__CTOR_LIST__", 0, 0)], [])
      val (_, p, st) = linked [("a.o", a), ("libgcc.a", archiveOf [("_ctors.o", empty)])]
      val rdata = section (".rdata", p)
      val base = #imageBase (optional p)
      val at = IntInf.toInt (IntInf.- (IntInf.- (Binary.getU64LE (#data (section (".data", p)), 0), base), rva rdata))
      fun word k = Binary.getU64LE (#data rdata, at + 8 * k)
    in
      Expect.that ("the linker's own", #members st = 0);
      Expect.that ("a word of ones, the constructor, a word of zeros",
                   Binary.getI64LE (#data rdata, at) = I ~1 andalso word 1 = IntInf.+ (base, rva (section (".text", p))) andalso word 2 = I 0)
    end

  (* A weak external: the undefined symbol `f` made one of class 105 whose
     auxiliary record names the symbol before it. *)
  fun weak () =
    let
      val v = start ([sec (".text$d", code, 1, bytes [0x90, 0xC3])],
                     [local' ("default", 1, 0), undefined "f", undefined "aux"], [(0, []), (1, [])])
      val p = P.parse BinfmtLimits.strict v
      (* .file 2, two sections 2 each, start, default, f, aux *)
      val f = #pointerToSymbolTable (#coff p) + 18 * 8
    in
      Word8Vector.mapi (fn (i, b) => if i = f + 16 then 0w105 else if i = f + 17 then 0w1
                                     else if i >= f + 18 andalso i < f + 36 then (if i = f + 18 then 0w7 else 0w0) else b) v
    end
  fun testWeak () =
    let
      val caller = object ([sec (".text", code, 16, bytes [0xE8, 0, 0, 0, 0])], [undefined "f"], [(0, [rel (1, REL32, 0)])])
      fun callee inputs = let val (_, p, _) = linked inputs val t = section (".text", p)
                              (* the call is at 16, the second object's code *)
                          in Word8Vector.sub (#data t, IntInf.toInt (goes (t, 17))) end
      val strong = object ([sec (".text", code, 16, bytes [0xCC])], [global ("f", 0, 0)], [])
    in
      Expect.that ("read back", List.mapPartial P.weakDefault (#symbols (P.parse BinfmtLimits.strict (weak ()))) = [7]);
      Expect.that ("its default where nothing defines it", callee [("w.o", weak ()), ("c.o", caller)] = 0wx90);
      Expect.that ("what defines it", callee [("w.o", weak ()), ("c.o", caller), ("s.o", strong)] = 0wxCC);
      Expect.that ("what an archive has of it, once an object asks for it", callee [("w.o", weak ()), ("c.o", caller), ("libs.a", archiveOf [("s.o", strong)])] = 0wxCC)
    end

  fun testDebug () =
    let
      val a = start ([sec (".debug_abbrev", discardable, 1, bytes [1, 2, 3])], [], [])
      val b = object ([sec (".text", code, 16, bytes [0x90, 0xC3]), sec (".debug_abbrev", discardable, 1, bytes [4, 5]),
                       sec (".debug_info", discardable, 1, bytes (List.tabulate (12, fn _ => 0)))], [],
                      [(2, [relS (0, SECREL, 1, 1), relS (4, ADDR64, 0, 1)])])
      val (_, p, st) = linked [("a.o", a), ("b.o", b)]
      val info = #data (section (".debug_info", p))
    in
      Expect.that ("a place in the joined section", Binary.getU32LE (info, 0) = 0w4);
      Expect.that ("an address, as the image is linked",
                   Binary.getU64LE (info, 4) = IntInf.+ (#imageBase (optional p), IntInf.+ (rva (section (".text", p)), I 17)));
      Expect.that ("which the loader does not move", null (#baseRelocs p) andalso #debugBytes st = 1024);
      Expect.that ("none where none is asked for", missing (".debug_info", P.parse BinfmtLimits.strict (#1 (linkWith (false, [("a.o", a), ("b.o", b)])))))
    end

  fun testSymbols () =
    let
      val (_, p, _) = linked [("a.o", start ([], [local' ("a_long_local_name", 0, 0)], [])), ("b.o", object ([sec (".text", code, 16, bytes [0x90])], [global ("other", 0, 0)], []))]
    in
      Expect.eq (fn s => s) ("each by its section and its place there", "start 1:0 2; a_long_local_name 1:0 3; other 1:16 2",
                             fn () => String.concatWith "; " (List.map (fn s : P.symbol => #name s ^ " " ^ Int.toString (#sectionNumber s) ^ ":"
                                                                           ^ Int.toString (Word32.toInt (#value s)) ^ " " ^ Int.toString (#storageClass s)) (#symbols p)))
    end

  (* zeros of a size the file does not hold, and an own section for the JIT's *)
  fun testZeros () =
    let
      val a = start ([{name = ".jit", characteristics = zeros, align = 4096, contents = P.NoBits 65536}, {name = ".bss", characteristics = zeros, align = 8, contents = P.NoBits 24}],
                     [], [(0, [])])
      val (exe, p, _) = linked [("a.o", a)]
      val jit = section (".jit", p)
    in
      Expect.that ("a page's alignment, its size, no bytes",
                   #virtualSize jit = 65536 andalso #sizeOfRawData jit = 0 andalso IntInf.mod (rva jit, I 4096) = I 0
                   andalso #virtualSize (section (".bss", p)) = 24 andalso Word8Vector.length exe < 4096)
    end

  fun testRefused () =
    (refused ("an undefined symbol, named", "undefined symbols f, g", [("a.o", start ([], [undefined "f", undefined "g"], []))]);
     refused ("defined twice", "symbol start defined in a.o and b.o", [("a.o", start ([], [], [])), ("b.o", start ([], [], []))]);
     refused ("no entry", "undefined symbol start", [("a.o", object ([], [], []))]);
     refused ("a DLL's data reached directly", "the data _fmode of a DLL",
              [("a.o", start ([sec (".data", writable, 8, bytes (List.tabulate (8, fn _ => 0)))], [undefined "_fmode"], [(1, [rel (0, ADDR64, 1)])]))]);
     refused ("import tables of its own", ".idata$5", [("a.o", start ([sec (".idata$5", writable, 8, bytes [0])], [], []))]);
     refused ("a relocation of no known type", "relocation 77", [("a.o", start ([sec (".data", writable, 8, bytes [0, 0, 0, 0])], [], [(1, [relS (0, 77, 0, 0)])]))]);
     refused ("a field past the section's end", "past its section's end",
              let val v = start ([sec (".data", writable, 8, bytes [0, 0, 0, 0])], [], [(1, [relS (0, REL32, 0, 0)])])
                  (* the relocation's address, its first byte *)
                  val at = #pointerToRelocations (section (".data", P.parse BinfmtLimits.strict v))
              in [("a.o", Word8Vector.mapi (fn (i, b) => if i = at then 0w2 else b) v)] end);
     refused ("not an object", "a.o", [("a.o", bytes [1, 2, 3])]))

  fun testTable () =
    (Expect.that ("the entry and the imports in order",
                  PeLink.table table = {entry = "start", imports = [{name = "ExitProcess", function = true, dll = "KERNEL32.dll", export = "ExitProcess"},
                                                                    {name = "puts", function = true, dll = "msvcrt.dll", export = "puts"},
                                                                    {name = "strdup", function = true, dll = "msvcrt.dll", export = "_strdup"},
                                                                    {name = "_fmode", function = false, dll = "msvcrt.dll", export = "_fmode"}]});
     Expect.that ("no entry", (ignore (PeLink.table "import a b\n"); false) handle PeLink.Error _ => true);
     Expect.that ("a line of ELF's", (ignore (PeLink.table "entry a\ninterp /lib/ld.so\n"); false) handle PeLink.Error _ => true))

  (* an object past the 256 MiB of a file, and an executable past 2 GiB, as link.sml's *)
  fun testSizes () =
    let
      fun start (sections, more) = object (sec (".text", code, 16, bytes [0xC3]) :: sections, global ("start", 0, 0) :: more, [])
      val block = Word8Array.vector (Word8Array.array (1048576, 0w0))
      val alone = start ([], [])
      val large = Word8Vector.concat (alone :: List.tabulate (256, fn _ => block))
      fun link (v, made) =
        #1 (PeLink.link {inputs = [{name = "the program", bytes = v, made = made}], table = PeLink.table table, debug = true})
      fun zeroed name = {name = name, characteristics = zeros, align = 16, contents = P.NoBits 1073741808}
    in
      Expect.that ("a file past 256 MiB",
                   (ignore (link (large, false)); false)
                   handle PeLink.Error m => String.isSubstring "bytes, more than the 268435456 that the linker takes of a file" m);
      Expect.that ("an object just made", link (large, true) = link (alone, true));
      refused ("2 GiB of zeros", "2 GiB in memory or more", [("a.o", start ([zeroed ".bss", zeroed ".bss$a", zeroed ".jit"], []))])
    end

  fun testEdgeCases () =
    let
      (* .pdata with 16-byte alignment after 1 entry (12 bytes) *)
      val p1 = start ([sec (".pdata", readOnly, 4, bytes (List.tabulate (12, fn _ => 0)))], [],
                      [(1, [relS (0, ADDR32NB, 0, 0), relS (4, ADDR32NB, 0, 1), relS (8, ADDR32NB, 0, 0)])])
      val p2 = object ([sec (".text", code, 16, bytes [0xC3]),
                        sec (".pdata", readOnly, 16, bytes (List.tabulate (12, fn _ => 0)))],
                       [global ("other", 0, 0)],
                       [(1, [relS (0, ADDR32NB, 0, 0), relS (4, ADDR32NB, 0, 1), relS (8, ADDR32NB, 0, 0)])])
      val (_, pp, pst) = linked [("p1.o", p1), ("p2.o", p2)]
      (* .ctors with 16-byte alignment must not leave a null gap after -1 *)
      val c16 = start ([sec (".ctors", writable, 16, bytes (List.tabulate (8, fn _ => 0))),
                        sec (".data", writable, 8, bytes (List.tabulate (8, fn _ => 0)))],
                       [undefined "__CTOR_LIST__"],
                       [(1, [relS (0, ADDR64, 0, 0)]), (2, [rel (0, ADDR64, 1)])])
      val (_, cp, _) = linked [("c16.o", c16)]
      val crdata = section (".rdata", cp)
      val cbase = #imageBase (optional cp)
      val cat = IntInf.toInt (IntInf.- (IntInf.- (Binary.getU64LE (#data (section (".data", cp)), 0), cbase), rva crdata))
      (* SECREL and SECTION to a symbol at the exact end of .text *)
      val endSym = start ([sec (".data", writable, 8, bytes [0, 0, 0, 0, 0, 0, 0, 0])],
                          [local' ("text_end", 0, 1)],
                          [(1, [rel (0, SECREL, 1), rel (4, SECTION, 1)])])
      val (_, ep, _) = linked [("end.o", endSym)]
      val edata = #data (section (".data", ep))
      (* REL32 positive overflow past 2^31 - 1 *)
      val maxS32 = IntInf.- (IntInf.pow (I 2, 31), I 1)
      val relOvf = object ([sec (".text", code, 16, bytes [0xE8, 0, 0, 0, 0, 0xC3]),
                            sec (".data", writable, 8, bytes [0, 0, 0, 0])],
                           [global ("start", 0, 0)],
                           [(0, [{offset = 1, rawType = REL32, target = P.ToSection 1, addend = maxS32}])])
      (* chained forward-referenced Associative COMDAT sections: 0 -> 1 -> 2 (dropped) *)
      val chained =
        let
          val cflag = Word32.orb (readOnly, P.scnLnkComdat)
          val v = object ([{name = ".rdata$a", characteristics = cflag, align = 4, contents = P.Bytes (bytes [1, 2, 3, 4])},
                           {name = ".rdata$b", characteristics = cflag, align = 4, contents = P.Bytes (bytes [5, 6, 7, 8])},
                           {name = ".rdata$.refptr.X", characteristics = cflag, align = 8, contents = P.Bytes (bytes [9])}],
                          [global (".refptr.X", 2, 0)], [])
          val p = P.parse BinfmtLimits.strict v
          val base = #pointerToSymbolTable (#coff p)
          val a0 = base + 18 * 3
          val a1 = base + 18 * 5
          val a2 = base + 18 * 7
        in
          Word8Vector.mapi (fn (i, b) =>
                              if i = a0 + 12 then 0w2 else if i = a0 + 14 then 0w5
                              else if i = a1 + 12 then 0w3 else if i = a1 + 14 then 0w5
                              else if i = a2 + 14 then 0w2
                              else b) v
        end
      val (_, _, chSt) = linked [("start.o", start ([], [], [])), ("a.o", comdat (2, 7)), ("b.o", chained)]
    in
      Expect.that ("16-byte aligned .pdata joins contiguously",
                   #unwindEntries pst = 2 andalso List.length (#runtimeFunctions pp) = 2);
      Expect.that ("16-byte aligned .ctors has no null gap after sentinel",
                   Binary.getI64LE (#data crdata, cat) = I ~1
                   andalso Binary.getU64LE (#data crdata, cat + 8) = IntInf.+ (cbase, rva (section (".text", cp)))
                   andalso Binary.getU64LE (#data crdata, cat + 16) = I 0);
      Expect.that ("SECREL and SECTION to end-of-section symbol succeed",
                   Binary.getU32LE (edata, 0) = 0w1 andalso Binary.getU16LE (edata, 4) = 1);
      refused ("REL32 positive overflow past 2^31 - 1 refused", "does not reach", [("ovf.o", relOvf)]);
      Expect.that ("chained forward Associative COMDAT sections all dropped", #dropped chSt = 3)
    end

  val tests =
    Test.describe "link/pe_link"
      [Test.it "link" testLink, Test.it "order" testOrder, Test.it "comdat" testComdat, Test.it "lists" testLists, Test.it "weak" testWeak,
       Test.it "debug" testDebug, Test.it "symbols" testSymbols, Test.it "zeros" testZeros, Test.it "refused" testRefused, Test.it "table" testTable,
       Test.it "sizes" testSizes, Test.it "edge cases" testEdgeCases]
end

structure PeLinkMain = Main (struct val name = "link/pe_link" val tests = PeLinkTests.tests end)
val () = PeLinkMain.main ()
