(* libraries: test/unit binary collections unicode digest binfmt link *)
(* Unit tests of ElfLink on every host (docs/plans/performance/ir-and-optimization.md,
   M12 and M17, R40-R42): objects made by BinfmtElf.encodeRelocatable, an archive by
   BinfmtAr.encode, linked in memory and read back by BinfmtElf.parse. *)
structure LinkTests =
struct
  structure E = BinfmtElf
  fun I n = IntInf.fromInt n
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val text = IntInf.+ (E.shfAlloc, E.shfExecInstr)
  val data = IntInf.+ (E.shfAlloc, E.shfWrite)
  fun sec (name, flags, al, v) =
    {name = name, shType = E.shtProgbits, flags = flags, addrAlign = I al, entSize = I 0, contents = E.Bytes v}
  fun sym (name, bind, ty, place, value) =
    {name = name, bind = bind, symType = ty, visibility = E.StvDefault, place = place, value = I value, size = I 0}

  (* _start: call helper; lea msg(%rip), %rax; ret *)
  val main =
    E.encodeRelocatable
      {target = BinfmtArch.linuxX86_64,
       sections = [sec (".text", text, 16, bytes [0xE8, 0, 0, 0, 0, 0x48, 0x8D, 0x05, 0, 0, 0, 0, 0xC3]),
                   sec (".data", data, 8, bytes [1, 2, 3, 4, 5, 6, 7, 8])],
       symbols = [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0),
                  sym ("msg", E.StbLocal, E.SttObject, E.InSection 1, 0),
                  sym ("helper", E.StbGlobal, E.SttNotype, E.Undefined, 0)],
       relocations = [(0, [{offset = I 1, rawType = 4, target = E.ToSymbol 2, addend = I ~4},
                           {offset = I 8, rawType = 2, target = E.ToSymbol 1, addend = I ~4}])]}
  (* helper: ret *)
  val helper =
    E.encodeRelocatable
      {target = BinfmtArch.linuxX86_64, sections = [sec (".text", text, 16, bytes [0xC3])],
       symbols = [sym ("helper", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], relocations = []}
  val archive = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("helper.o", helper)]}

  (* two objects with debug sections and frames: .debug_str the names
     .debug_info has the offsets of, .debug_info an address of .text too;
     a frame's record of 12 bytes, which leaves a gap after it, and the
     zeros of an end after the first object's *)
  fun debugObject (syms, code, name, frames) =
    E.encodeRelocatable
      {target = BinfmtArch.linuxX86_64,
       sections = [sec (".text", text, 16, code),
                   sec (".debug_info", I 0, 1, bytes [0xAA, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
                   sec (".debug_str", I 0, 1, Byte.stringToBytes (name ^ "\000")),
                   sec (".eh_frame", E.shfAlloc, 8, bytes frames),
                   sec (".comment", I 0, 1, bytes [1])],
       symbols = syms,
       relocations = [(1, [{offset = I 1, rawType = 10, target = E.ToSection 2, addend = I 1},
                           {offset = I 5, rawType = 1, target = E.ToSection 0, addend = I 2}])]}
  val debug1 = debugObject ([sym ("one.c", E.StbLocal, E.SttFile, E.Absolute, 0), sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0),
                             sym ("here", E.StbLocal, E.SttFunc, E.InSection 0, 1), sym ("weak", E.StbWeak, E.SttFunc, E.InSection 0, 2)],
                            bytes [0x90, 0x90, 0xC3], "first", [8, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0])
  val debug2 = debugObject ([sym ("weak", E.StbGlobal, E.SttFunc, E.InSection 0, 0), sym ("here", E.StbLocal, E.SttFunc, E.InSection 0, 0)],
                            bytes [0xC3], "second", [8, 0, 0, 0, 2, 2, 2, 2, 2, 2, 2, 2])

  fun files name =
    case name of
      "main.o" => main
    | "./libh.a" => archive
    | "helper.o" => helper
    | "debug1.o" => debug1
    | "debug2.o" => debug2
    | _ => raise IO.Io {name = name, function = "read", cause = Fail "no such file"}

  fun linkOf inputs = linkWith true inputs
  and linkWith debug inputs =
    ElfLink.link {inputs = inputs, libDirs = ["."], interp = "/lib64/ld-linux-x86-64.so.2", entry = "_start", debug = debug,
                  read = files, exists = fn p => p = "./libh.a"}

  fun le32 (v, off) = Binary.getU32LE (v, off)

  fun testLink () =
    let
      val (exe, st) = linkOf ["main.o", "-lh"] handle ElfLink.Error m => raise Fail ("ElfLink.Error " ^ m)
      val p = E.parse BinfmtLimits.strict exe
      val t = valOf (E.findSection (".text", p))
      val d = valOf (E.findSection (".data", p))
      val code = #data t
      val tAddr = #addr t
    in
      Expect.that ("an executable that starts at _start",
                   #elfType (#header p) = E.EtExec andalso #entry (#header p) = tAddr);
      Expect.that ("two objects, one from the archive, no shared object",
                   #objects st = 2 andalso #members st = 1 andalso #sharedObjects st = 0 andalso #relocations st = 2);
      Expect.that ("the call reaches helper, 16 bytes on", le32 (code, 1) = Word32.fromInt 11
                                                         andalso Word8Vector.sub (code, 16) = 0wxC3);
      Expect.that ("the lea reaches msg",
                   Word32.toLargeInt (le32 (code, 8)) = IntInf.- (#addr d, IntInf.+ (tAddr, I 12)));
      Expect.that ("at 0x400000 and up", IntInf.> (tAddr, I 0x400000));
      Expect.that ("PT_INTERP names the loader", #interp p = SOME "/lib64/ld-linux-x86-64.so.2")
    end

  fun testUndefined () =
    Expect.that ("helper undefined without the archive",
                 (ignore (linkOf ["main.o"]); false) handle ElfLink.Error _ => true)

  fun testTwice () =
    Expect.that ("helper defined twice",
                 (ignore (linkOf ["main.o", "helper.o", "helper.o"]); false) handle ElfLink.Error _ => true)

  val eqStr = Expect.equal (op =, fn s => s)
  (* the debug sections joined and relocated, those of .debug_* alone and only where asked *)
  fun testDebug () =
    let
      val (exe, st) = linkOf ["debug1.o", "debug2.o"]
      val p = E.parse BinfmtLimits.strict exe
      fun section name = E.findSection (name, p)
      fun data name = case section name of SOME s => #data s | NONE => raise Fail ("no section " ^ name)
      val textAt = #addr (valOf (section ".text"))
      val info = data ".debug_info"
      fun at k = IntInf.toInt (IntInf.- (Binary.getU64LE (info, k), textAt))
    in
      eqStr ("the names, one object's after the other's", "first\000second\000", fn () => Byte.bytesToString (data ".debug_str"));
      Expect.that ("each object's part names its own string", le32 (info, 1) = Word32.fromInt 1 andalso le32 (info, 14) = Word32.fromInt 7);
      Expect.that ("and its own code", at 5 = 2 andalso at 18 = 18);
      Expect.that ("the bytes that are not relocated", Word8Vector.sub (info, 0) = 0wxAA andalso Word8Vector.sub (info, 13) = 0wxAA);
      Expect.that ("they are not loaded: at address 0",
                   List.all (fn n => case section n of SOME s => IntInf.toInt (#addr s) = 0 andalso IntInf.toInt (#flags s) = 0 | NONE => false)
                            [".debug_info", ".debug_str", ".symtab", ".strtab"]);
      Expect.that (".comment is left out", not (isSome (section ".comment")));
      Expect.that ("the debug sections' bytes counted", #debugBytes st = 26 + 13);
      let val (exe, st) = linkWith false ["debug1.o", "debug2.o"]
          val p = E.parse BinfmtLimits.strict exe
      in Expect.that ("none where none is asked for, the symbols still",
                      not (isSome (E.findSection (".debug_info", p))) andalso #debugBytes st = 0 andalso #symbols st = 5) end
    end

  (* .symtab: the objects' symbols, the local ones first, a weak one where nothing overrides it *)
  fun testSymbols () =
    let
      val (exe, _) = linkOf ["debug1.o", "debug2.o"]
      val p = E.parse BinfmtLimits.strict exe
      val textAt = #addr (valOf (E.findSection (".text", p)))
      fun one (s : E.symbol) =
        #name s ^ (case #bind s of E.StbLocal => " l " | E.StbGlobal => " g " | _ => " ? ")
        ^ (if #symType s = E.SttFile then "file" else IntInf.toString (IntInf.- (#value s, textAt)))
    in
      eqStr ("each object's locals, then the others, each once", "one.c file; here l 1; here l 16; _start g 0; weak g 16",
             fn () => String.concatWith "; " (List.mapPartial (fn s => if #name s = "" then NONE
                                                                       else SOME (if #symType s = E.SttFile then #name s ^ " file" else one s))
                                                              (#symbols p)))
    end

  (* .eh_frame: no gap and no end but the last, which a reader would stop at *)
  fun testFrames () =
    let
      val (exe, _) = linkOf ["debug1.o", "debug2.o"]
      val v = #data (valOf (E.findSection (".eh_frame", E.parse BinfmtLimits.strict exe)))
      fun show v = String.concatWith " " (List.map Word8.toString (Word8Vector.foldr op:: [] v))
    in
      eqStr ("each record on to the next, then the zeros of the end",
             "C 0 0 0 1 1 1 1 1 1 1 1 0 0 0 0 C 0 0 0 2 2 2 2 2 2 2 2 0 0 0 0 0 0 0 0", fn () => show v)
    end

  val tests =
    Test.describe "link/link"
      [Test.it "link" testLink, Test.it "undefined" testUndefined, Test.it "twice" testTwice,
       Test.it "debug" testDebug, Test.it "symbols" testSymbols, Test.it "frames" testFrames]
end

structure LinkMain = Main (struct val name = "link/link" val tests = LinkTests.tests end)
val () = LinkMain.main ()
