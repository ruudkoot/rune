(* libraries: test/unit binary collections unicode digest aarch64 binfmt link *)
(* Unit tests of ElfLink on every host (docs/plans/performance/ir-and-optimization.md,
   M12, M16, M17, R40-R42): objects made by BinfmtElf.encodeRelocatable, an archive by
   BinfmtAr.encode, linked in memory and read back by BinfmtElf.parse. *)
structure LinkTests =
struct
  structure E = BinfmtElf
  fun I n = IntInf.fromInt n
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val exec = IntInf.+ (E.shfAlloc, E.shfExecInstr)
  val data = IntInf.+ (E.shfAlloc, E.shfWrite)
  fun sec (name, flags, al, v) =
    {name = name, shType = E.shtProgbits, flags = flags, addrAlign = I al, entSize = I 0, contents = E.Bytes v}
  fun sym (name, bind, ty, place, value) =
    {name = name, bind = bind, symType = ty, visibility = E.StvDefault, place = place, value = I value, size = I 0}
  fun undefined name = sym (name, E.StbGlobal, E.SttNotype, E.Undefined, 0)
  fun object (sections, symbols, relocations) =
    E.encodeRelocatable {target = BinfmtArch.linuxX86_64, sections = sections, symbols = symbols, relocations = relocations}
  fun rel (offset, typ, sym, addend) = {offset = I offset, rawType = typ, target = E.ToSymbol sym, addend = I addend}
  val (R_64, R_PC32, R_PLT32, R_GOTPCREL, R_32) = (1, 2, 4, 9, 10)
  val (R_GOTPCRELX, R_REX_GOTPCRELX, R_TPOFF32) = (41, 42, 23)

  (* .note.gnu.property of features f (1 tracked indirect branches, 2 the shadow stack) *)
  fun property f =
    sec (".note.gnu.property", E.shfAlloc, 8,
         bytes [4, 0, 0, 0, 16, 0, 0, 0, 5, 0, 0, 0, 0x47, 0x4E, 0x55, 0, 2, 0, 0, 0xC0, 4, 0, 0, 0, f, 0, 0, 0, 0, 0, 0, 0])
  (* .eh_frame of one function, `size` bytes long, in section 0: a CIE of gcc's, an FDE at 24 whose beginning is relocated *)
  fun frame (aug, enc, size) =
    sec (".eh_frame", E.shfAlloc, 8,
         bytes [20, 0, 0, 0, 0, 0, 0, 0, 1, 0x7A, aug, 0, 1, 0x78, 16, 1, enc, 12, 7, 8, 0x90, 1, 0, 0,
                20, 0, 0, 0, 28, 0, 0, 0, 0, 0, 0, 0, size, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
  fun framed ix = (ix, [{offset = I 32, rawType = R_PC32, target = E.ToSection 0, addend = I 0}])
  val gccFrame = frame (0x52, 0x1B, 16)

  (* _start: call helper; lea msg(%rip), %rax; ret; and msg, a word that holds its own address *)
  val main =
    object ([sec (".text", exec, 16, bytes [0xE8, 0, 0, 0, 0, 0x48, 0x8D, 0x05, 0, 0, 0, 0, 0xC3]),
             sec (".data", data, 8, bytes [1, 2, 3, 4, 5, 6, 7, 8]), property 3, gccFrame],
            [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0),
             sym ("msg", E.StbLocal, E.SttObject, E.InSection 1, 0), undefined "helper"],
            [(0, [rel (1, R_PLT32, 2, ~4), rel (8, R_PC32, 1, ~4)]), (1, [rel (0, R_64, 1, 0)]), framed 3])
  (* helper: ret *)
  val helper =
    object ([sec (".text", exec, 16, bytes [0xC3]), property 2, gccFrame],
            [sym ("helper", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [framed 2])
  val archive = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("helper.o", helper)]}
  fun archiveOf ms = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = ms}

  val table = "# a comment\n\ninterp /lib64/ld-linux-x86-64.so.2\nneeded libm.so.6\nneeded libc.so.6\n"
              ^ "func exit libc.so.6 GLIBC_2.2.5\nfunc fmod libm.so.6 GLIBC_2.2.5\ndata stderr libc.so.6 GLIBC_2.2.5\n"
              ^ "func plain\ndigest 12-34\n"
  fun input (name, v) = {name = name, bytes = v, digest = NONE, made = false}
  fun linkWith debug inputs = ElfLink.link {inputs = List.map input inputs, table = ElfLink.table table, entry = "_start", debug = debug}
  val linkOf = linkWith true
  fun linked inputs =
    let val (exe, st) = linkOf inputs handle ElfLink.Error m => raise Fail ("ElfLink.Error " ^ m)
    in (exe, E.parse BinfmtLimits.strict exe, st) end
  fun refused (label, why, inputs) =
    Expect.that (label, (ignore (linkOf inputs); false) handle ElfLink.Error m => String.isSubstring why m orelse raise Fail m)

  fun le32 (v, off) = Word32.toLargeIntX (Binary.getU32LE (v, off))
  fun le64 (v, off) = Binary.getU64LE (v, off)
  fun section (name, p) = case E.findSection (name, p) of SOME s => s | NONE => raise Fail ("no " ^ name)
  fun missing (name, p) = not (isSome (E.findSection (name, p)))
  fun segments (p : E.elf, t) = List.filter (fn h => #pType h = t) (#phdrs p)
  fun segment (p, t) = case segments (p, t) of [h] => h | _ => raise Fail "not one such segment"
  fun dynamic (p, tag) =
    let val v = #data (section (".dynamic", p))
        fun go i = if i >= Word8Vector.length v then NONE else if le64 (v, i) = tag then SOME (le64 (v, i + 8)) else go (i + 16)
    in go 0 end
  fun relocations p =
    if missing (".rela.dyn", p) then []
    else
      let val v = #data (section (".rela.dyn", p))
      in List.tabulate (Word8Vector.length v div 24, fn i =>
           (le64 (v, 24 * i), IntInf.toInt (le32 (v, 24 * i + 8)), IntInf.toInt (le32 (v, 24 * i + 12)), le64 (v, 24 * i + 16)))
      end

  fun testLink () =
    let
      val (_, p, st) = linked [("main.o", main), ("libh.a", archive)]
      val t = section (".text", p)
      val d = section (".data", p)
      val code = #data t
    in
      Expect.that ("position-independent, from _start on",
                   #elfType (#header p) = E.EtDyn andalso #entry (#header p) = #addr t);
      Expect.that ("two objects, one from the archive", #objects st = 2 andalso #members st = 1 andalso #imports st = 0);
      Expect.that ("the call reaches helper, 16 bytes on", le32 (code, 1) = I 11 andalso Word8Vector.sub (code, 16) = 0wxC3);
      Expect.that ("the lea reaches msg", le32 (code, 8) = IntInf.- (#addr d, IntInf.+ (#addr t, I 12)));
      Expect.that ("PT_INTERP names the loader", #interp p = SOME "/lib64/ld-linux-x86-64.so.2");
      Expect.that ("msg's address the loader's to complete",
                   relocations p = [(#addr d, 8, 0, #addr d)] andalso le64 (#data d, 0) = #addr d
                   andalso dynamic (p, E.dtRelacount) = SOME (I 1));
      Expect.that ("bound at load", dynamic (p, E.dtFlags) = SOME (I 8)
                                    andalso dynamic (p, E.dtFlags1) = SOME (Word32.toLargeInt 0wx08000001))
    end

  fun testHardening () =
    let
      val (_, p, st) = linked [("main.o", main), ("libh.a", archive)]
      val d = section (".data", p)
      val relro = segment (p, E.ptGnuRelro)
      val rw = List.last (segments (p, E.ptLoad))
      val stop = IntInf.+ (#vaddr relro, #memsz relro)
      val hdr = section (".eh_frame_hdr", p) and eh = section (".eh_frame", p) and text = section (".text", p)
      val h = #data hdr
      fun word i = IntInf.+ (#addr hdr, le32 (h, i))
    in
      Expect.that ("RELRO begins with the writable segment and ends on the page .data begins on",
                   #vaddr relro = #vaddr rw andalso stop = #addr d andalso IntInf.mod (stop, I 4096) = I 0
                   andalso IntInf.< (#addr (section (".dynamic", p)), stop));
      Expect.that ("no segment writable and executable",
                   List.all (fn h : E.phdr => Word32.andb (#flags h, 0w3) <> 0w3) (#phdrs p));
      Expect.that ("the stack not executable", #flags (segment (p, E.ptGnuStack)) = 0w6);
      Expect.that ("the features both have: the shadow stack",
                   le32 (#data (section (".note.gnu.property", p)), 24) = I 2
                   andalso #vaddr (segment (p, E.ptGnuProperty)) = #addr (section (".note.gnu.property", p)));
      Expect.that ("the search table's header: its encodings, .eh_frame, two descriptions",
                   #frames st = 2 andalso #vaddr (segment (p, E.ptGnuEhFrame)) = #addr hdr
                   andalso Binary.getU32LE (h, 0) = 0wx3B031B01
                   andalso IntInf.+ (word 4, I 4) = #addr eh andalso le32 (h, 8) = I 2);
      Expect.that ("in order: _start's and helper's, each with its place",
                   word 12 = #addr text andalso word 16 = IntInf.+ (#addr eh, I 24)
                   andalso word 20 = IntInf.+ (#addr text, I 16) andalso word 24 = IntInf.+ (#addr eh, I 72));
      Expect.that ("a build-id of eight bytes",
                   case E.buildId p of SOME v => Word8Vector.length v = 8 | NONE => false)
    end

  (* two descriptions of _start: the later is what the search table leads to *)
  fun testFramesTwice () =
    let
      val twice =
        object ([sec (".text", exec, 16, bytes [0xE8, 0, 0, 0, 0, 0xC3]),
                 sec (".eh_frame", E.shfAlloc, 8,
                      bytes [20, 0, 0, 0, 0, 0, 0, 0, 1, 0x7A, 0x52, 0, 1, 0x78, 16, 1, 0x1B, 12, 7, 8, 0x90, 1, 0, 0,
                             20, 0, 0, 0, 28, 0, 0, 0, 0, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             20, 0, 0, 0, 52, 0, 0, 0, 0, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])],
                [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "helper"],
                [(0, [rel (1, R_PLT32, 1, ~4)]),
                 (1, List.map (fn at => {offset = I at, rawType = R_PC32, target = E.ToSection 0, addend = I 0}) [32, 56])])
      val (_, p, st) = linked [("main.o", twice), ("libh.a", archive)]
      val hdr = section (".eh_frame_hdr", p) and eh = section (".eh_frame", p) and text = section (".text", p)
      val h = #data hdr
      fun word i = IntInf.+ (#addr hdr, le32 (h, i))
    in
      Expect.that ("three descriptions, two in the table", #frames st = 3 andalso le32 (h, 8) = I 2);
      Expect.that ("_start's second, and helper's",
                   word 12 = #addr text andalso word 16 = IntInf.+ (#addr eh, I 48)
                   andalso word 20 = IntInf.+ (#addr text, I 16) andalso word 24 = IntInf.+ (#addr eh, I 96));
      Expect.that ("the first in the section still, as it was linked",
                   IntInf.+ (IntInf.+ (#addr eh, I 32), le32 (#data eh, 32)) = #addr text)
    end

  fun testFeatures () =
    let
      fun features f = let val (_, p, _) = linked [("main.o", main), ("helper.o", f)]
                       in if missing (".note.gnu.property", p) then NONE
                          else SOME (le32 (#data (section (".note.gnu.property", p)), 24)) end
      fun other props = object (sec (".text", exec, 16, bytes [0xC3]) :: props,
                                [sym ("helper", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [])
    in
      Expect.that ("both features where both have them", features (other [property 3]) = SOME (I 3));
      Expect.that ("none where an object says nothing", features (other []) = NONE);
      Expect.that ("none where the objects have none in common",
                   let val (_, p, _) = linked [("main.o", main), ("a.o", other [property 2]),
                                               ("b.o", object ([property 1], [], []))]
                   in missing (".note.gnu.property", p) andalso List.null (segments (p, E.ptGnuProperty)) end)
    end

  (* _start: mov, call and jmp by the slot of `f`, and an add of it; f, defined or not, by the caller *)
  fun bySlot (f, others) =
    object ([sec (".text", exec, 16,
                  bytes [0x48, 0x8B, 0x05, 0, 0, 0, 0,  0x8B, 0x0D, 0, 0, 0, 0,  0xFF, 0x15, 0, 0, 0, 0,
                         0xFF, 0x25, 0, 0, 0, 0,  0x48, 0x03, 0x05, 0, 0, 0, 0])],
            sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0) :: undefined f :: others,
            [(0, [rel (3, R_REX_GOTPCRELX, 1, ~4), rel (9, R_GOTPCRELX, 1, ~4), rel (15, R_GOTPCRELX, 1, ~4),
                  rel (21, R_GOTPCRELX, 1, ~4), rel (28, R_REX_GOTPCRELX, 1, ~4)])])

  fun testRelax () =
    let
      val (_, p, st) = linked [("main.o", bySlot ("helper", [])), ("libh.a", archive)]
      val t = section (".text", p)
      val c = #data t
      fun opc i = Word8.toInt (Word8Vector.sub (c, i))
      fun to at = IntInf.+ (I (at + 4), le32 (c, at))     (* a field's place in .text, that it ends an instruction *)
      val got = section (".got", p)
    in
      Expect.that ("four of five done without the slot", #relocations st = 6 andalso #relaxed st = 4 andalso #gotSlots st = 1);
      Expect.that ("mov is lea", opc 1 = 0x8D andalso to 3 = I 32 andalso opc 7 = 0x8D andalso opc 8 = 0x0D andalso to 9 = I 32);
      Expect.that ("call is addr32 call", opc 13 = 0x67 andalso opc 14 = 0xE8 andalso to 15 = I 32);
      Expect.that ("jmp is jmp and nop", opc 19 = 0xE9 andalso to 20 = I 32 andalso opc 24 = 0x90);
      Expect.that ("add reads the slot, which holds helper's address",
                   opc 26 = 0x03 andalso IntInf.+ (#addr t, to 28) = #addr got
                   andalso le64 (#data got, 0) = IntInf.+ (#addr t, I 32)
                   andalso relocations p = [(#addr got, 8, 0, IntInf.+ (#addr t, I 32))])
    end

  fun testImports () =
    let
      (* exit by a slot, fmod@GLIBC_2.2.5 by a call of another compiler's, a word of stderr's address *)
      val o1 = object ([sec (".text", exec, 16, bytes [0xFF, 0x15, 0, 0, 0, 0, 0xE8, 0, 0, 0, 0, 0xE8, 0, 0, 0, 0]),
                        sec (".data", data, 8, bytes [0, 0, 0, 0, 0, 0, 0, 0])],
                       [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "exit",
                        undefined "fmod@GLIBC_2.2.5", undefined "stderr", undefined "plain",
                        sym ("absent", E.StbWeak, E.SttNotype, E.Undefined, 0)],
                       [(0, [rel (2, R_GOTPCRELX, 1, ~4), rel (7, R_PLT32, 2, ~4), rel (12, R_PLT32, 4, ~4)]),
                        (1, [rel (0, R_64, 3, 8)])])
      val (_, p, st) = linked [("main.o", o1)]
      val t = section (".text", p) and plt = section (".plt", p) and got = section (".got", p)
      val syms = Vector.fromList (#dynSymbols p)
      fun name i = #name (Vector.sub (syms, i))
      val at = #addr got
    in
      Expect.that ("four imports, two stubs, three slots",
                   #imports st = 4 andalso #pltEntries st = 2 andalso #gotSlots st = 3 andalso #relaxed st = 0);
      Expect.that ("undefined and named", Vector.length syms = 5
                                          andalso List.map name [1, 2, 3, 4] = ["exit", "fmod", "plain", "stderr"]
                                          andalso #symType (Vector.sub (syms, 1)) = E.SttFunc
                                          andalso #symType (Vector.sub (syms, 4)) = E.SttObject);
      Expect.that ("the loader's: a slot each, and the word",
                   List.map (fn (a, t, s, add) => (a, t, name s, add)) (relocations p)
                   = [(at, 6, "exit", I 0), (IntInf.+ (at, I 8), 6, "fmod", I 0), (IntInf.+ (at, I 16), 6, "plain", I 0),
                      (#addr (section (".data", p)), 1, "stderr", I 8)]);
      Expect.that ("the call of fmod reaches its stub, which jumps by its slot",
                   IntInf.+ (IntInf.+ (#addr t, I 11), le32 (#data t, 7)) = #addr plt
                   andalso IntInf.+ (IntInf.+ (#addr plt, I 6), le32 (#data plt, 2)) = IntInf.+ (at, I 8));
      Expect.that ("the versions, of the libraries that have them",
                   E.symbolVersions p = Vector.fromList [0, 2, 3, 1, 2] andalso dynamic (p, E.dtVerneednum) = SOME (I 2));
      Expect.that ("the libraries in order", E.neededLibs p = ["libm.so.6", "libc.so.6"])
    end

  (* a weak symbol that is nowhere is 0, whatever else has a slot, and the loader has nothing to do with it *)
  fun testWeak () =
    let
      val o1 = object ([sec (".text", exec, 16, bytes [0x48, 0x8B, 0x05, 0, 0, 0, 0, 0x48, 0x8B, 0x05, 0, 0, 0, 0])],
                       [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0),
                        sym ("absent", E.StbWeak, E.SttNotype, E.Undefined, 0), undefined "_GLOBAL_OFFSET_TABLE_"],
                       [(0, [rel (3, R_REX_GOTPCRELX, 2, ~4), rel (10, R_REX_GOTPCRELX, 1, ~4)])])
      val (_, p, st) = linked [("main.o", o1)]
      val got = section (".got", p)
    in
      Expect.that ("two slots, neither relaxed", #gotSlots st = 2 andalso #relaxed st = 0);
      Expect.that ("the table's address and 0", le64 (#data got, 0) = #addr got andalso le64 (#data got, 8) = I 0);
      Expect.that ("the first the loader's to complete", relocations p = [(#addr got, 8, 0, #addr got)])
    end

  (* Thread-local storage: a zeroed variable of 4 bytes and, after it, one
     aligned to 64, each reached from the thread's end (R_X86_64_TPOFF32).
     They lie past the writable segment, whose addresses lldb 18 loses in a
     process where PT_TLS begins with it (GNU ld lays them out so); but
     behind the initialised ones where there are any, whose image they
     complete. *)
  fun testTls () =
    let
      fun zeroed (al, n) = {name = ".tbss", shType = E.shtNobits, flags = IntInf.+ (data, E.shfTls), addrAlign = I al,
                            entSize = I 0, contents = E.NoBits (I n)}
      fun tls (name, ix) = sym (name, E.StbGlobal, E.SttTls, E.InSection ix, 0)
      val o1 = object ([sec (".text", exec, 16, bytes [0, 0, 0, 0, 0, 0, 0, 0]), zeroed (4, 4),
                        {name = ".bss", shType = E.shtNobits, flags = data, addrAlign = I 32, entSize = I 0, contents = E.NoBits (I 100)}],
                       [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), tls ("small", 1), undefined "wide"],
                       [(0, [rel (0, R_TPOFF32, 1, 0), rel (4, R_TPOFF32, 2, 0)])])
      val o2 = object ([zeroed (64, 8)], [tls ("wide", 0)], [])
      val o3 = object ([sec (".tdata", IntInf.+ (data, E.shfTls), 4, bytes [1, 2, 3, 4])], [tls ("set", 0)], [])
      fun offsets p = let val c = #data (section (".text", p)) in (le32 (c, 0), le32 (c, 4)) end
      val (_, p, _) = linked [("a.o", o1), ("b.o", o2)]
      val t = segment (p, E.ptTls) and rw = List.last (segments (p, E.ptLoad)) and bss = section (".bss", p)
      val stop = IntInf.+ (#vaddr rw, #memsz rw)
      val (_, q, _) = linked [("a.o", o1), ("b.o", o2), ("c.o", o3)]
      val u = segment (q, E.ptTls) and rw' = List.last (segments (q, E.ptLoad))
    in
      Expect.that ("the zeroed ones: 72 bytes at 64, nothing in the file",
                   #memsz t = I 72 andalso #filesz t = I 0 andalso #align t = I 64 andalso IntInf.mod (#vaddr t, I 64) = I 0);
      Expect.that ("past the writable segment, which ends with .bss",
                   stop = IntInf.+ (#addr bss, I 100) andalso IntInf.>= (#vaddr t, stop)
                   andalso #addr (section (".tbss", p)) = #vaddr t);
      Expect.that ("128 and 64 bytes before the thread's end", offsets p = (I ~128, I ~64));
      Expect.that ("behind the initialised one, whose bytes the file has",
                   #filesz u = I 4 andalso #memsz u = I 136 andalso #align u = I 64
                   andalso #addr (section (".tdata", q)) = #vaddr u andalso #vaddr u = #vaddr rw'
                   andalso #addr (section (".tbss", q)) = IntInf.+ (#vaddr u, I 64)
                   andalso #data (section (".tdata", q)) = bytes [1, 2, 3, 4]);
      Expect.that ("the same distances from its end", offsets q = (I ~128, I ~64))
    end

  fun testBuildId () =
    let
      fun id inputs = E.buildId (E.parse BinfmtLimits.strict
                                         (#1 (ElfLink.link {inputs = inputs, table = ElfLink.table table, entry = "_start", debug = true})))
      val m = input ("main.o", main) and h = input ("helper.o", helper)
      val h' = object ([sec (".text", exec, 16, bytes [0xCC]), property 2, gccFrame],
                       [sym ("helper", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [framed 2])
      fun digested d = {name = "helper.o", bytes = helper, digest = SOME d, made = false}
    in
      Expect.that ("the same of the same inputs, whatever their names",
                   id [m, h] = id [input ("another.o", main), h]);
      Expect.that ("another of another input", id [m, h] <> id [m, input ("helper.o", h')]);
      Expect.that ("an input known by its digest", id [m, digested "1"] = id [m, digested "1"]
                                                   andalso id [m, digested "1"] <> id [m, digested "2"])
    end

  fun testRefused () =
    let
      fun one (code, name, typ) =
        object ([sec (".text", exec, 16, bytes code)],
                [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined name], [(0, [rel (1, typ, 1, ~4)])])
      val lea = [0, 0, 0, 0, 0]
      fun plus s = object ([s], [], [])
    in
      refused ("helper undefined without the archive", "undefined symbol helper", [("main.o", main)]);
      refused ("helper defined twice", "defined in", [("main.o", main), ("a.o", helper), ("b.o", helper)]);
      refused ("a library's data reached directly", "-fPIC", [("m.o", one (lea, "stderr", R_PC32))]);
      refused ("a 32-bit address", "R_X86_64_32 is not supported",
               [("m.o", one (lea, "helper", R_32)), ("helper.o", helper)]);
      refused ("an address in the code", "cannot be written",
               [("m.o", one ([0, 0, 0, 0, 0, 0, 0, 0, 0], "helper", R_64)), ("helper.o", helper)]);
      refused ("another version than the table's", "is imported as GLIBC_2.2.5", [("m.o", one (lea, "exit@GLIBC_2.34", R_PLT32))]);
      refused (".init", "a section .init", [("main.o", main), ("helper.o", helper), ("crti.o", plus (sec (".init", exec, 4, bytes [0xC3])))]);
      refused ("frame descriptions of another encoding", ".eh_frame",
               [("main.o", main), ("helper.o", helper), ("x.o", plus (frame (0x52, 0x03, 16)))]);
      refused ("no entry", "undefined symbol _start", [("helper.o", helper)]);
      refused ("a shared object", "not a relocatable object", [("main.o", main), ("libh.so", #1 (linked [("main.o", main), ("h.o", helper)]))])
    end

  fun testTable () =
    let
      val t = ElfLink.table table
      fun bad s = (ignore (ElfLink.table s); false) handle ElfLink.Error _ => true
    in
      Expect.that ("read", #interp t = "/lib64/ld-linux-x86-64.so.2" andalso #needed t = ["libm.so.6", "libc.so.6"]
                           andalso #digest t = SOME "12-34"
                           andalso #imports t = [{name = "exit", function = true, version = SOME ("libc.so.6", "GLIBC_2.2.5")},
                                                 {name = "fmod", function = true, version = SOME ("libm.so.6", "GLIBC_2.2.5")},
                                                 {name = "stderr", function = false, version = SOME ("libc.so.6", "GLIBC_2.2.5")},
                                                 {name = "plain", function = true, version = NONE}]);
      Expect.that ("no loader", bad "needed libc.so.6\n");
      Expect.that ("an unknown line", bad "interp /ld.so\ninput -lc\n");
      Expect.that ("an import cut short", bad "interp /ld.so\nfunc exit libc.so.6\n")
    end

  (* the archive's members that nothing asks for stay out of it *)
  fun testArchive () =
    let
      val other = object ([sec (".text", exec, 16, bytes [0xCC])], [sym ("other", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [])
      val (_, _, st) = linked [("main.o", main), ("libh.a", archiveOf [("other.o", other), ("helper.o", helper)])]
    in Expect.that ("one member of two", #members st = 1 andalso #objects st = 2) end
  (* what two archives have is taken from the first, also where it comes to
     be wanted only by a member of the second *)
  fun testArchives () =
    let
      fun calls (name, callee) =
        object ([sec (".text", exec, 16, bytes [0xE8, 0, 0, 0, 0, 0xC3])],
                [sym (name, E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined callee], [(0, [rel (1, R_PLT32, 1, ~4)])])
      val another = object ([sec (".text", exec, 16, bytes [0x90, 0xC3])], [sym ("helper", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [])
      val first = ("first.a", archiveOf [("another.o", another)])
      val second = ("second.a", archiveOf [("used.o", calls ("used", "helper")), ("helper.o", helper)])
      fun helpers inputs =
        let val (_, p, st) = linked (("main.o", calls ("_start", "used")) :: inputs)
        in (#members st, Word8Vector.sub (#data (section (".text", p)), 32)) end
    in
      Expect.that ("the first's", helpers [first, second] = (2, 0wx90));
      Expect.that ("the other way round, the other's", helpers [second, first] = (2, 0wxC3))
    end

  (* two objects with debug sections: .debug_str the names .debug_info has
     the offsets of, .debug_info an address of .text too *)
  fun debugObject (syms, code, name) =
    object ([sec (".text", exec, 16, code),
             sec (".debug_info", I 0, 1, bytes [0xAA, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
             sec (".debug_str", I 0, 1, Byte.stringToBytes (name ^ "\000")),
             sec (".comment", I 0, 1, bytes [1])],
            syms, [(1, [{offset = I 1, rawType = R_32, target = E.ToSection 2, addend = I 1},
                        {offset = I 5, rawType = R_64, target = E.ToSection 0, addend = I 2}])])
  val debug1 = debugObject ([sym ("one.c", E.StbLocal, E.SttFile, E.Absolute, 0), sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0),
                             sym ("here", E.StbLocal, E.SttFunc, E.InSection 0, 1), sym ("weak", E.StbWeak, E.SttFunc, E.InSection 0, 2)],
                            bytes [0x90, 0x90, 0xC3], "first")
  val debug2 = debugObject ([sym ("weak", E.StbGlobal, E.SttFunc, E.InSection 0, 0), sym ("here", E.StbLocal, E.SttFunc, E.InSection 0, 0)],
                            bytes [0xC3], "second")
  val debugged = [("debug1.o", debug1), ("debug2.o", debug2)]
  val eqStr = Expect.equal (op =, fn s => s)

  (* the debug sections joined and relocated, those of .debug_* alone and only where asked *)
  fun testDebug () =
    let
      val (exe, p, st) = linked debugged
      fun data name = case E.findSection (name, p) of SOME s => #data s | NONE => raise Fail ("no section " ^ name)
      val textAt = #addr (section (".text", p))
      val info = data ".debug_info"
      fun at k = IntInf.toInt (IntInf.- (Binary.getU64LE (info, k), textAt))
    in
      eqStr ("the names, one object's after the other's", "first\000second\000", fn () => Byte.bytesToString (data ".debug_str"));
      Expect.that ("each object's part names its own string", le32 (info, 1) = I 1 andalso le32 (info, 14) = I 7);
      Expect.that ("and its own code", at 5 = 2 andalso at 18 = 18);
      Expect.that ("the bytes that are not relocated", Word8Vector.sub (info, 0) = 0wxAA andalso Word8Vector.sub (info, 13) = 0wxAA);
      Expect.that ("no work for the loader", #dynamicRelocations st = 0);
      Expect.that ("they are not loaded: at address 0",
                   List.all (fn n => let val s = section (n, p) in #addr s = I 0 andalso #flags s = I 0 end)
                            [".debug_info", ".debug_str", ".symtab", ".strtab"]);
      Expect.that (".comment is left out", not (isSome (E.findSection (".comment", p))));
      Expect.that ("the debug sections' bytes counted", #debugBytes st = 26 + 13);
      (* compressed ones (SHF_COMPRESSED) are no part of the whole: their object goes without *)
      let val packed = object ([sec (".debug_str", I 0x800, 1, bytes [1, 0, 0, 0]), sec (".debug_line", I 0, 1, bytes [7])], [], [])
          val (_, p, st) = linked (debugged @ [("packed.o", packed)])
      in Expect.that ("an object with compressed sections goes without its own",
                      #data (section (".debug_str", p)) = data ".debug_str" andalso not (isSome (E.findSection (".debug_line", p)))
                      andalso #debugBytes st = 26 + 13) end;
      let val (exe, st) = linkWith false debugged
          val p = E.parse BinfmtLimits.strict exe
      in Expect.that ("none where none is asked for, the symbols still",
                      not (isSome (E.findSection (".debug_info", p))) andalso #debugBytes st = 0 andalso #symbols st = 5) end
    end

  (* .symtab: the objects' symbols, the local ones first, a weak one where nothing overrides it *)
  fun testSymbols () =
    let
      val (_, p, _) = linked debugged
      val textAt = #addr (section (".text", p))
      fun one (s : E.symbol) =
        #name s ^ (case #bind s of E.StbLocal => " l " | E.StbGlobal => " g " | _ => " ? ")
        ^ (if #symType s = E.SttFile then "file" else IntInf.toString (IntInf.- (#value s, textAt)))
    in
      eqStr ("each object's locals, then the others, each once", "one.c l file; here l 1; here l 16; _start g 0; weak g 16",
             fn () => String.concatWith "; " (List.mapPartial (fn s => if #name s = "" then NONE else SOME (one s)) (#symbols p)))
    end

  (* ---- AArch64 (M21) ---- *)
  structure A = A64
  fun a64 (is, more) =
    let val b = ByteBuf.new 64
    in List.app (fn i => ByteBuf.pushU32LE (b, #1 (A.encode i))) is; sec (".text", exec, 16, ByteBuf.toVector b) :: more end
  fun objectA64 (sections, symbols, relocations) =
    E.encodeRelocatable {target = BinfmtArch.linuxAArch64, sections = sections, symbols = symbols, relocations = relocations}
  fun relA64 (offset, kind, sym, addend) = rel (offset, A.fixkindCode kind, sym, addend)
  fun nothing md = A.Sym {sym = "", add = 0, md = md}
  (* _start: a call of its own and one of a library's; the address of a
     datum, a datum loaded, a library's datum by its slot; a thread-local
     variable's place, eight bytes into a block after four of data *)
  val startA64 =
    objectA64 (a64 ([A.Bl (nothing A.Plain), A.B (nothing A.Plain),
                     A.Adrp (0, nothing A.Plain), A.Arith (A.ADD, A.X, 0, 0, A.Low (nothing A.Plain)), A.Mem (A.LDRX, 1, A.At (0, nothing A.Plain)),
                     A.Adrp (2, nothing A.AtGot), A.Mem (A.LDRX, 2, A.At (2, nothing A.AtGot)),
                     A.Arith (A.ADD, A.X, 3, 3, A.Low (nothing A.AtTprelHi)), A.Arith (A.ADD, A.X, 3, 3, A.Low (nothing A.AtTprelLo))],
                    [sec (".data", data, 8, bytes [1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0, 0, 0, 0, 0]),
                     sec (".tdata", IntInf.+ (data, E.shfTls), 4, bytes [7, 0, 0, 0]),
                     {name = ".tbss", shType = E.shtNobits, flags = IntInf.+ (data, E.shfTls), addrAlign = I 8, entSize = I 0,
                      contents = E.NoBits (I 8)}]),
               [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "helper", undefined "exit", undefined "stderr",
                sym ("datum", E.StbLocal, E.SttObject, E.InSection 1, 8), sym ("mine", E.StbLocal, E.SttTls, E.InSection 3, 0)],
               [(0, [relA64 (0, A.CALL26, 1, 0), relA64 (4, A.JUMP26, 2, 0),
                     relA64 (8, A.ADR_PREL_PG_HI21, 4, 0), relA64 (12, A.ADD_ABS_LO12_NC, 4, 0), relA64 (16, A.LDST64_ABS_LO12_NC, 4, ~8),
                     relA64 (20, A.ADR_GOT_PAGE, 3, 0), relA64 (24, A.LD64_GOT_LO12_NC, 3, 0),
                     relA64 (28, A.TLSLE_ADD_TPREL_HI12, 5, 0), relA64 (32, A.TLSLE_ADD_TPREL_LO12_NC, 5, 0)]),
                (1, [relA64 (8, A.ABS64, 0, 4)])])
  val helperA64 = objectA64 (a64 ([A.Ret 30], []), [sym ("helper", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [])

  fun testAArch64 () =
    let
      val (_, p, st) = linked [("start.o", startA64), ("helper.o", helperA64)]
      val t = section (".text", p) and d = section (".data", p) and got = section (".got", p) and plt = section (".plt", p)
      fun code (s : E.section, k) = Binary.getU32LE (#data s, 4 * k)
      fun is (what, s, k, i) = Expect.eq Word32.toString (what, #1 (A.encode i), fn () => code (s, k))
      fun int n = IntInf.toInt n
      fun away (from : E.section, k, to) = int (IntInf.- (to, IntInf.+ (#addr from, I (4 * k))))
      fun page n = IntInf.div (n, I 4096)
      fun pages (from : E.section, k, to) = 4096 * int (IntInf.- (page to, page (IntInf.+ (#addr from, I (4 * k)))))
      fun low n = int (IntInf.mod (n, I 4096))
      val datum = IntInf.+ (#addr d, I 8)
    in
      Expect.that ("for AArch64, position-independent",
                   #arch (#header p) = BinfmtArch.AArch64 andalso #elfType (#header p) = E.EtDyn);
      Expect.that ("every segment on a page of 64 KB",
                   List.all (fn h : E.phdr => IntInf.mod (#vaddr h, I 65536) = I 0 andalso #align h = I 65536) (segments (p, E.ptLoad)));
      Expect.that ("two imports, a stub, two slots", #imports st = 2 andalso #pltEntries st = 1 andalso #gotSlots st = 2 andalso #relaxed st = 0);
      is ("the call of helper", t, 0, A.Bl (A.Int (away (t, 0, IntInf.+ (#addr t, I 48)))));
      is ("the jump to exit, its stub", t, 1, A.B (A.Int (away (t, 1, #addr plt))));
      is ("the datum's page", t, 2, A.Adrp (0, A.Int (pages (t, 2, datum))));
      is ("and its place in it", t, 3, A.Arith (A.ADD, A.X, 0, 0, A.Imm (low datum)));
      is ("the word before it", t, 4, A.Mem (A.LDRX, 1, A.Off (0, low (#addr d))));
      is ("stderr's slot's page", t, 5, A.Adrp (2, A.Int (pages (t, 5, IntInf.+ (#addr got, I 8)))));
      is ("the slot", t, 6, A.Mem (A.LDRX, 2, A.Off (2, low (IntInf.+ (#addr got, I 8)))));
      (* the block 16 bytes past the thread's pointer, the variable 8 into it *)
      is ("the thread-local variable, high", t, 7, A.Arith (A.ADD, A.X, 3, 3, A.ImmHi 0));
      is ("and low", t, 8, A.Arith (A.ADD, A.X, 3, 3, A.Imm 24));
      is ("the stub: the slot's page", plt, 0, A.Adrp (16, A.Int (pages (plt, 0, #addr got))));
      is ("the slot loaded", plt, 1, A.Mem (A.LDRX, 17, A.Off (16, low (#addr got))));
      is ("and jumped by", plt, 2, A.Br 17);
      Expect.that ("the loader's: the word, relative, then the slots",
                   List.map (fn (a, t, _, add) => (a, t, add)) (relocations p)
                   = [(datum, 1027, IntInf.+ (#addr t, I 4)), (#addr got, 1025, I 0), (IntInf.+ (#addr got, I 8), 1025, I 0)]);
      refused ("objects of two machines", "among those for aarch64", [("start.o", startA64), ("helper.o", helper)]);
      refused ("a call that does not reach", "R_AARCH64_CALL26: a branch of 268369920 bytes does not reach",
               [("far.o", objectA64 (a64 ([A.Bl (nothing A.Plain)], []),
                                     [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), sym ("far", E.StbLocal, E.SttNotype, E.Absolute, 0)],
                                     [(0, [relA64 (0, A.CALL26, 1, 0x10000000)])]))])
    end

  (* A datum of the dynamic loader's own, as gcc's -fstack-protector-strong
     reads AArch64's __stack_chk_guard: by its slot in the offset table, the
     loader among the libraries needed, and its version the loader's. *)
  fun testLoadersData () =
    let
      val guarded =
        objectA64 (a64 ([A.Adrp (3, nothing A.AtGot), A.Mem (A.LDRX, 3, A.At (3, nothing A.AtGot)), A.Mem (A.LDRX, 0, A.Off (3, 0)),
                         A.Bl (nothing A.Plain)], []),
                   [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "__stack_chk_guard", undefined "__stack_chk_fail"],
                   [(0, [relA64 (0, A.ADR_GOT_PAGE, 1, 0), relA64 (4, A.LD64_GOT_LO12_NC, 1, 0), relA64 (12, A.CALL26, 2, 0)])])
      val table = "interp /lib/ld-linux-aarch64.so.1\nneeded libc.so.6\nneeded ld-linux-aarch64.so.1\n"
                  ^ "func __stack_chk_fail libc.so.6 GLIBC_2.17\ndata __stack_chk_guard ld-linux-aarch64.so.1 GLIBC_2.17\n"
      val (exe, st) = ElfLink.link {inputs = [input ("guarded.o", guarded)], table = ElfLink.table table, entry = "_start", debug = true}
      val p = E.parse BinfmtLimits.strict exe
      val syms = Vector.fromList (#dynSymbols p)
      val got = section (".got", p) and t = section (".text", p)
      val slots = List.map (fn (a, ty, s, _) => (#name (Vector.sub (syms, s)), (a, ty))) (relocations p)
      fun slot name = case List.find (fn (n, _) => n = name) slots of SOME (_, at) => at | NONE => raise Fail ("no slot of " ^ name)
      fun code k = Binary.getU32LE (#data t, 4 * k)
      val (guard, _) = slot "__stack_chk_guard"
    in
      Expect.that ("the loader is among the libraries needed", E.neededLibs p = ["libc.so.6", "ld-linux-aarch64.so.1"]);
      Expect.that ("a slot of the offset table each, which the loader writes, and nothing copied",
                   List.length slots = 2 andalso List.all (fn (_, (_, ty)) => ty = 1025) slots andalso #gotSlots st = 2
                   andalso IntInf.>= (guard, #addr got) andalso IntInf.< (guard, IntInf.+ (#addr got, I (Word8Vector.length (#data got)))));
      Expect.that ("the guard an object, not a function",
                   Vector.exists (fn s => #name s = "__stack_chk_guard" andalso #symType s = E.SttObject) syms);
      Expect.eq (String.concatWith "; ")
        ("a version of each library's own", ["libc.so.6 GLIBC_2.17", "ld-linux-aarch64.so.1 GLIBC_2.17"],
         fn () => List.map (fn (library, vs) => String.concatWith " " (library :: List.map #name vs)) (E.versionNeeds p));
      Expect.eq Word32.toString
        ("the code reads that slot", #1 (A.encode (A.Mem (A.LDRX, 3, A.Off (3, IntInf.toInt (IntInf.mod (guard, I 4096)))))), fn () => code 1)
    end

  (* An object of more than the 256 MiB that lib/binfmt reads of a file, its
     sections with their bytes at its beginning: refused from a file, linked
     where the caller has made it, into the executable that the same object
     without what follows them gives. And an executable past 2 GiB, by
     zeros, which no file holds. *)
  fun testSizes () =
    let
      val block = Word8Array.vector (Word8Array.array (1048576, 0w0))
      val large = Word8Vector.concat (main :: List.tabulate (256, fn _ => block))
      fun link (v, made) =
        #1 (ElfLink.link {inputs = [{name = "the program", bytes = v, digest = SOME "1", made = made}, input ("helper.o", helper)],
                          table = ElfLink.table table, entry = "_start", debug = true})
      fun object' (name, n) = object ([sec (".text", exec, 16, bytes [0xC3]),
                                       {name = ".bss", shType = E.shtNobits, flags = data, addrAlign = I 32, entSize = I 0, contents = E.NoBits n}],
                                      [sym (name, E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [])
      val gib = IntInf.pow (I 2, 30)
      val most = IntInf.- (gib, I 1)
    in
      Expect.that ("a file past 256 MiB",
                   (ignore (link (large, false)); false)
                   handle ElfLink.Error m => m = "the program: " ^ Int.toString (Word8Vector.length large)
                                                 ^ " bytes, more than the 268435456 that the linker takes of a file");
      Expect.that ("an object just made", link (large, true) = link (main, true));
      refused ("a section of 1 GiB", "a section size out of range", [("a.o", object' ("_start", gib))]);
      refused ("2 GiB of zeros", "2 GiB in memory or more",
               [("a.o", object' ("_start", most)), ("b.o", object' ("b", most)), ("c.o", object' ("c", most))])
    end

  fun testEdgeCases () =
    let
      fun plus s = object ([s], [], [])
      val startOnly = object ([sec (".text", exec, 16, bytes [0xC3])], [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], [])
      (* non-GNU note with matching property bytes before a real GNU property note, and alone *)
      val fooNote = bytes [4, 0, 0, 0, 16, 0, 0, 0, 5, 0, 0, 0, 0x46, 0x4F, 0x4F, 0, 2, 0, 0, 0xC0, 4, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0]
      val gnuNote = bytes [4, 0, 0, 0, 16, 0, 0, 0, 5, 0, 0, 0, 0x47, 0x4E, 0x55, 0, 2, 0, 0, 0xC0, 4, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0]
      val badNote = sec (".note.gnu.property", E.shfAlloc, 8, fooNote)
      val twoNotes = sec (".note.gnu.property", E.shfAlloc, 8, Word8Vector.concat [fooNote, gnuNote])
      (* truncated FDE (size = 4, only CIE_pointer, no pc_begin) *)
      val shortFde = sec (".eh_frame", E.shfAlloc, 8,
                          bytes [20, 0, 0, 0, 0, 0, 0, 0, 1, 0x7A, 0x52, 0, 1, 0x78, 16, 1, 0x1B, 12, 7, 8, 0x90, 1, 0, 0,
                                 4, 0, 0, 0, 28, 0, 0, 0])
      (* CIE version 4 (unsupported) *)
      val cieV4 = sec (".eh_frame", E.shfAlloc, 8,
                       bytes [20, 0, 0, 0, 0, 0, 0, 0, 4, 0x7A, 0x52, 0, 8, 0, 1, 0x78, 16, 1, 0x1B, 0, 0, 0, 0, 0])
      (* relocation past section end *)
      val oobRel = object ([sec (".text", exec, 16, bytes [0xE8, 0, 0, 0])],
                           [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)],
                           [(0, [rel (2, R_PC32, 0, ~4)])])
      (* unsupported debug relocation with rawType >= 1100 *)
      val badDbg = object ([sec (".text", exec, 16, bytes [0xC3]), sec (".debug_info", I 0, 1, bytes [0, 0, 0, 0, 0, 0, 0, 0])],
                           [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)],
                           [(1, [rel (0, 2000, 0, 0)])])
      (* PLT32 to data import *)
      val callData = object ([sec (".text", exec, 16, bytes [0xE8, 0, 0, 0, 0, 0xC3])],
                             [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "stderr"],
                             [(0, [rel (1, R_PLT32, 1, ~4)])])
      (* TPOFF32 to non-TLS symbol *)
      val badTls = object ([sec (".text", exec, 16, bytes [0, 0, 0, 0, 0xC3]),
                            {name = ".tbss", shType = E.shtNobits, flags = IntInf.+ (data, E.shfTls), addrAlign = I 4, entSize = I 0, contents = E.NoBits (I 4)}],
                           [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)],
                           [(0, [rel (0, R_TPOFF32, 0, 0)])])
      (* AArch64 GOT relocation with non-zero addend *)
      val badA64Got =
        objectA64 (a64 ([A.Adrp (0, nothing A.AtGot)], []),
                   [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "stderr"],
                   [(0, [relA64 (0, A.ADR_GOT_PAGE, 1, 8)])])
      (* big-endian AArch64 object *)
      val beA64 =
        E.encodeRelocatable
          {target = {format = BinfmtArch.Elf, arch = BinfmtArch.AArch64, width = BinfmtArch.Bits64, endian = Binary.BigEndian, os = BinfmtArch.Linux},
           sections = [sec (".text", exec, 4, bytes [0, 0, 0, 0])],
           symbols = [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], relocations = []}
      (* over-page alignment (8192) on x86-64 including .tdata + .tbss *)
      val hiAlign =
        object ([sec (".text", exec, 8192, bytes [0, 0, 0, 0, 0xC3]),
                 sec (".tdata", IntInf.+ (data, E.shfTls), 4, bytes [1, 2, 3, 4]),
                 {name = ".tbss", shType = E.shtNobits, flags = IntInf.+ (data, E.shfTls), addrAlign = I 8192, entSize = I 0, contents = E.NoBits (I 8)}],
                [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0),
                 sym ("bigtls", E.StbGlobal, E.SttTls, E.InSection 2, 0)],
                [(0, [rel (0, R_TPOFF32, 1, 0)])])
    in
      refused (".ctors.100 refused", "a section .ctors.100",
               [("s.o", startOnly), ("c.o", plus (sec (".ctors.100", data, 8, bytes [0, 0, 0, 0, 0, 0, 0, 0])))]);
      refused ("non-power-of-two alignment refused", "not a power of two",
               [("s.o", startOnly), ("b.o", plus (sec (".rodata", E.shfAlloc, 3, bytes [1, 2, 3])))]);
      refused ("truncated FDE refused", ".eh_frame", [("s.o", startOnly), ("f.o", plus shortFde)]);
      refused ("CIE v4 refused", ".eh_frame", [("s.o", startOnly), ("f.o", plus cieV4)]);
      refused ("out-of-bounds relocation offset refused", "past its section's end", [("o.o", oobRel)]);
      refused ("high-numbered unsupported debug relocation refused", "not supported", [("d.o", badDbg)]);
      refused ("PLT32 to data import refused", "shared library's data", [("c.o", callData)]);
      refused ("TPOFF32 to non-TLS symbol refused", "non-TLS", [("t.o", badTls)]);
      refused ("AArch64 GOT reloc with non-zero addend refused", "non-zero addend", [("g.o", badA64Got)]);
      refused ("big-endian object refused", "not a 64-bit little-endian object", [("be.o", beA64)]);
      let
        val (_, p1, _) = linked [("s.o", object ([sec (".text", exec, 16, bytes [0xC3]), badNote],
                                                 [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], []))]
        val (_, p2, _) = linked [("s.o", object ([sec (".text", exec, 16, bytes [0xC3]), twoNotes],
                                                 [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0)], []))]
      in
        Expect.that ("non-GNU property note ignored", missing (".note.gnu.property", p1));
        Expect.that ("GNU property note after non-GNU note parsed",
                     le32 (#data (section (".note.gnu.property", p2)), 24) = I 3)
      end;
      let
        val (_, p, _) = linked [("hi.o", hiAlign)]
        val textLoad = List.nth (segments (p, E.ptLoad), 1)
        val rwLoad = List.last (segments (p, E.ptLoad))
        val tlsSeg = segment (p, E.ptTls)
        val tpoff = le32 (#data (section (".text", p)), 0)
      in
        Expect.that ("over-page .text alignment reflected in PT_LOAD",
                     #align textLoad = I 8192 andalso IntInf.mod (#vaddr textLoad, I 8192) = I 0);
        Expect.that ("over-page .tbss aligns PT_TLS and RW PT_LOAD to 8192",
                     #align rwLoad = I 8192 andalso #align tlsSeg = I 8192
                     andalso IntInf.mod (#vaddr tlsSeg, I 8192) = I 0
                     andalso tpoff = I ~8192)
      end;
      let
        val dupTable = ElfLink.table ("interp /lib64/ld-linux-x86-64.so.2\nneeded libc.so.6\nneeded libc.so.6\nfunc exit libc.so.6 GLIBC_2.2.5\n")
        val o1 = object ([sec (".text", exec, 16, bytes [0xE8, 0, 0, 0, 0, 0xC3])],
                         [sym ("_start", E.StbGlobal, E.SttFunc, E.InSection 0, 0), undefined "exit"],
                         [(0, [rel (1, R_PLT32, 1, ~4)])])
        val (exe, _) = ElfLink.link {inputs = [input ("m.o", o1)], table = dupTable, entry = "_start", debug = false}
        val p = E.parse BinfmtLimits.strict exe
      in
        Expect.that ("duplicate needed deduplicated", E.neededLibs p = ["libc.so.6"] andalso dynamic (p, E.dtVerneednum) = SOME (I 1))
      end
    end

  val tests =
    Test.describe "link/link"
      [Test.it "link" testLink, Test.it "tls" testTls, Test.it "hardening" testHardening, Test.it "frames twice" testFramesTwice,
       Test.it "features" testFeatures,
       Test.it "relax" testRelax, Test.it "imports" testImports, Test.it "weak" testWeak, Test.it "build-id" testBuildId,
       Test.it "refused" testRefused, Test.it "table" testTable, Test.it "archive" testArchive, Test.it "archives" testArchives,
       Test.it "debug" testDebug, Test.it "symbols" testSymbols, Test.it "aarch64" testAArch64,
       Test.it "loader" testLoadersData, Test.it "sizes" testSizes, Test.it "edge cases" testEdgeCases]
end

structure LinkMain = Main (struct val name = "link/link" val tests = LinkTests.tests end)
val () = LinkMain.main ()
