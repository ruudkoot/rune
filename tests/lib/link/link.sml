(* libraries: test/unit binary collections unicode digest binfmt link *)
(* Unit tests of ElfLink on every host (docs/plans/performance/ir-and-optimization.md,
   M12, R40-R42): objects made by BinfmtElf.encodeRelocatable, an archive by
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

  fun files name =
    case name of
      "main.o" => main
    | "./libh.a" => archive
    | "helper.o" => helper
    | _ => raise IO.Io {name = name, function = "read", cause = Fail "no such file"}

  fun linkOf inputs =
    ElfLink.link {inputs = inputs, libDirs = ["."], interp = "/lib64/ld-linux-x86-64.so.2", entry = "_start",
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

  val tests =
    Test.describe "link/link"
      [Test.it "link" testLink, Test.it "undefined" testUndefined, Test.it "twice" testTwice]
end

structure LinkMain = Main (struct val name = "link/link" val tests = LinkTests.tests end)
val () = LinkMain.main ()
