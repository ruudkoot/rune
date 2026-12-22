(* A native executable's object (NATIVE_OBJECT), written by
   BinfmtElf.encodeRelocatable or BinfmtPe.encodeObject, its debug sections by BinfmtDwarf; its
   description of the program is runtime/vm.h's LinkedProgram, word for
   word. *)
structure NativeObject :> NATIVE_OBJECT =
struct
  structure E = BinfmtElf
  structure P = BinfmtPe
  structure D = BinfmtDwarf

  val symbol = "rune_program"

  (* the description's nine words, then the bytecode and the table, each
     at a multiple of 16 *)
  val descSize = 72
  (* the JIT's region, the size runtime/register/jit/compile.c wants, on
     its own pages *)
  val regionSize = 64 * 1024 * 1024
  fun align16 k = (k + 15) div 16 * 16

  (* What the code keeps to (.note.gnu.property, the psABI's
     GNU_PROPERTY_X86_FEATURE_1_AND): the shadow stack (2), since its calls
     and returns are paired -- of helpers and of its own two stubs; SML's
     are jumps, whose return words lie in the VM's stack -- and not tracked
     indirect branches (1), since a landing does not begin with endbr64. *)
  val property =
    let val b = ByteBuf.new 32
    in
      List.app (fn w => ByteBuf.pushU32LE (b, w)) [0w4, 0w16, 0w5];
      ByteBuf.pushString (b, "GNU\000");
      List.app (fn w => ByteBuf.pushU32LE (b, w)) [0wxC0000002, 0w4, 0w2, 0w0];
      ByteBuf.toVector b
    end

  datatype stack = Entered of (int * int) list | Called
  type piece = {name : string, start : int, entry : int, size : int, stack : stack}
  type source = {unit : string, directory : string, files : string list,
                 lines : {at : int, file : int, line : int, column : int} list}

  (* How a debugger finds the caller (DWARF's register numbers: rbx 3, rbp
     6, rsp 7, r12 to r15 their own, the return address 16). The code of a
     function runs in the frame of the stub that C entered it by
     (runtime/register/jit/asm_x64.c, as_stub_enter: rbp, rbx, r12, r13,
     r14 and r15 pushed below the return address, and eight bytes more), as
     runeopt's does (src/opt/x64.sml, cfiFrame), so that the frame of its C
     caller begins 64 bytes above rsp; the frames of the SML functions are
     the VM's, in its value stack, and not told of here (docs/native.md,
     Debug information). A stub the code calls has the call's return
     address on the stack, and its caller is the function. The JIT's
     region holds code of the same kind, tier 2's and the runtime's stubs,
     and has one entry that says so of all of it, though it is not so
     within the stubs that enter and leave it and where the return
     barrier's has registers on the stack (runtime/register/jit/compile.c,
     jit_region_init), whose places the runtime alone knows. *)
  (* What an object says of its machine: its target; the relocations of an
     address, of 32 bits of an offset, and of a distance in 64 bits and in
     32; the pages the JIT's region has its own of; the registers' rules
     where the code has moved the stack's pointer by nothing since the stub
     entered it, which has CFA so many bytes above it (entry), and those of
     code that is called; the return address's column and the stack
     pointer's; the type of .eh_frame's section and the note of what the
     code keeps to. *)
  type elf = {target : BinfmtArch.target, address : int, offset : int, distance64 : int, distance32 : int,
                  page : int, entry : int, entered : D.cfi_op list, called : D.cfi_op list, returnAddress : int, stack : int,
                  unwind : Word32.word, note : Word8Vector.vector option}
  val x86_64 : elf =
    {target = BinfmtArch.linuxX86_64, address = 1, offset = 10, distance64 = 24, distance32 = 2,   (* R_X86_64_64, _32, _PC64, _PC32 *)
     page = 4096, entry = 64, returnAddress = 16, stack = 7,
     entered = [D.CfaOffset (16, ~8), D.CfaOffset (6, ~16), D.CfaOffset (3, ~24), D.CfaOffset (12, ~32),
                D.CfaOffset (13, ~40), D.CfaOffset (14, ~48), D.CfaOffset (15, ~56)],
     called = [D.CfaDefCfa (7, 8), D.CfaOffset (16, ~8)],
     unwind = E.shtX86_64Unwind, note = SOME property}
  (* AArch64's (DWARF's numbers: x0 to x30 their own, sp 31, v0 64): the
     stub (asm_a64.c, as_stub_enter) saves x29 and x30, x19 to x28 and v8
     and v9 in 112 bytes, and v10 to v15 in 48 below them; a stub the code
     calls has its return address in x30, as every function has at its
     beginning. A page may have 64 KB. *)
  val aarch64 : elf =
    {target = BinfmtArch.linuxAArch64, address = 257, offset = 258, distance64 = 260, distance32 = 261,   (* R_AARCH64_ABS64, _ABS32, _PREL64, _PREL32 *)
     page = 65536, entry = 160, returnAddress = 30, stack = 31,
     entered = D.CfaOffset (29, ~112) :: D.CfaOffset (30, ~104)
               :: List.tabulate (10, fn k => D.CfaOffset (19 + k, ~96 + 8 * k))
               @ [D.CfaOffset (72, ~16), D.CfaOffset (73, ~8)]
               @ List.tabulate (6, fn k => D.CfaOffset (74 + k, ~160 + 8 * k)),
     called = [D.CfaDefCfa (31, 0)],
     unwind = E.shtProgbits, note = NONE}
  datatype target = Elf of elf | Coff
  val linuxX86_64 = Elf x86_64
  val linuxAArch64 = Elf aarch64
  val windowsX86_64 = Coff
  (* The entries of the pieces, by their starts. A function's goes from
     where every call passes, where .debug_info has it begin, to where the
     next one's does: lldb counts the places of an entry's rules from the
     function's beginning, not the entry's. So what a function does before
     that place is in the entry of the one before, whose last rule is the
     same, or in one of its own where that is none or a stub. *)
  fun framesOf (entryFrame, pieces : piece list) =
    let
      fun isFunction ({stack = Entered _, ...} : piece) = true
        | isFunction _ = false
      fun frame (rule, from, stop, depths) =
        {rule = rule, start = from, size = stop - from,
         ops = List.rev (#2 (List.foldl (fn ((at, depth), (last, ops)) =>
                                           (at, D.CfaDefCfaOffset (entryFrame + depth) :: D.CfaAdvanceLoc (at - last) :: ops))
                                        (from, []) depths))}
      fun go (_, []) = []
        | go (afterFunction, (p as {start, entry, size, stack, ...} : piece) :: rest) =
            let
              val stop = case rest of
                           q :: _ => if isFunction p andalso isFunction q then #start q + #entry q else #start q
                         | [] => start + size
            in
              case stack of
                Called => frame (1, start, stop, []) :: go (false, rest)
              | Entered depths =>
                  let
                    val depths = List.map (fn (at, depth) => (start + at, depth)) depths
                    val depths = case depths of
                                   [] => []
                                 | _ => if #2 (List.last depths) = 0 then depths else depths @ [(start + size, 0)]
                  in
                    (if afterFunction orelse entry = 0 then [] else [frame (0, start, start + entry, [])])
                    @ frame (0, start + entry, stop, depths) :: go (true, rest)
                  end
            end
    in go (false, pieces) end

  type slot_reference = {site : int, slot : int, relocation : int}

  (* The frame the code runs in on Windows, for its unwinder: what the enter
     stub did (as_stub_enter): eight registers pushed, room made, and in it
     xmm6 to xmm15 kept from 64 bytes up. *)
  val windowsFrame =
    List.map P.Push [5, 3, 12, 13, 14, 15, 7, 6] @ [P.Allocate 232]
    @ List.tabulate (10, fn i => P.SaveXmm (6 + i, 64 + 16 * i))

  (* what the two formats hold alike: the code without its slots, the
     read-only bytes -- the description, the bytecode and the table -- and
     where there is a source its debug sections with the places they leave
     to the linker, the lines', the abbreviations' and the unit's *)
  type parts = {text : Word8Vector.vector, rodata : Word8Vector.vector, slots : int,
                debug : ((string * Word8Vector.vector * (int * D.place) list) list)}

  fun partsOf {image : NativeImage.image, slotBase : int, slotRefs : slot_reference list, program : Word8Vector.vector,
               pieces : piece list, source : source option} : parts =
    let
      val code = #code image
      val ncode = Word8Vector.length code
      val () = if slotBase < 0 orelse slotBase > ncode then raise Fail "native object: the slots outside the code" else ()
      val () = List.app (fn {site, slot, ...} =>
                           (* the slot's offset with the addend added, which takes the
                              field's distance to the instruction's end off *)
                           if site < 0 orelse site + 4 > slotBase orelse slot < slotBase - 16 orelse slot > ncode
                           then raise Fail "native object: a slot's reference outside the code" else ()) slotRefs
      val () = List.app (fn {start, entry, size, ...} : piece =>
                           if start < 0 orelse entry < 0 orelse size < entry orelse start + size > slotBase
                           then raise Fail "native object: a function outside the code" else ()) pieces
      (* the table: the image's file without its code, which the executable
         holds in .text and .bss; its header still says the code's size *)
      val file = NativeImage.encode image
      val table = Word8VectorSlice.vector (Word8VectorSlice.slice (file, 0, SOME (Word8Vector.length file - ncode)))
      val rbcAt = align16 descSize
      val tableAt = align16 (rbcAt + Word8Vector.length program)
      val b = ByteBuf.new (tableAt + Word8Vector.length table)
      fun word k = ByteBuf.pushU64LE (b, IntInf.fromInt k)
      (* the bytecode's place and the table's, from their words; the
         code's and the slots', relocated *)
      val () = (word rbcAt; word (tableAt - 8); word 0; word 0; word 0;
                word (Word8Vector.length program); word (Word8Vector.length table); word slotBase; word regionSize)
      val () = ByteBuf.padAlign (b, 16)
      val () = ByteBuf.pushBytes (b, program)
      val () = ByteBuf.padAlign (b, 16)
      val () = ByteBuf.pushBytes (b, table)
      val order = Binary.LittleEndian
      val debug =
        case source of
          NONE => []
        | SOME {unit, directory, files, lines} =>
            let
              val ls = D.objectLines {order = order, addressSize = 8, directories = [], files = List.map (fn f => (f, 0)) files,
                                      rows = lines, size = slotBase}
              val {debugInfo, debugAbbrev} =
                D.objectUnit {order = order, addressSize = 8, producer = "Rune", name = unit, compDir = directory, size = slotBase,
                              functions = List.map (fn {name, start, entry, size, ...} : piece => {name = name, start = start + entry, size = size - entry})
                                                   pieces}
            in
              [(".debug_line", #bytes ls, #places ls), (".debug_abbrev", debugAbbrev, []),
               (".debug_info", #bytes debugInfo, #places debugInfo)]
            end
    in
      {text = Word8VectorSlice.vector (Word8VectorSlice.slice (code, 0, SOME slotBase)), rodata = ByteBuf.toVector b,
       slots = ncode - slotBase, debug = debug}
    end
  fun unitName (SOME ({unit, ...} : source)) = unit
    | unitName NONE = "rune"

  fun elfObject ({target, address, offset, distance64, distance32, page, entry, entered, called, returnAddress, stack, unwind, note} : elf,
                 {text, rodata, slots, debug} : parts, slotRefs : slot_reference list, slotBase, pieces : piece list, source) =
    let
      val zero = IntInf.fromInt 0
      fun section (name, shType, flags, align, contents) : E.rel_section =
        {name = name, shType = shType, flags = flags, addrAlign = IntInf.fromInt align, entSize = zero, contents = contents}
      val textIx = 0
      val rodataIx = 1
      val bssIx = 2
      val regionIx = 3
      val framesIx = 4
      val regionFramesIx = 5
      val linesIx = 6
      val abbrevIx = 7
      (* the places a debug section leaves to the linker: an address of the
         code -- the section given -- by the relocation given, or an offset
         of 32 bits *)
      fun placed (codeIx, addressType, places) =
        List.map (fn (at, p) =>
                    case p of
                      D.InCode k => {offset = IntInf.fromInt at, rawType = addressType, target = E.ToSection codeIx, addend = IntInf.fromInt k}
                    | D.InLines => {offset = IntInf.fromInt at, rawType = offset, target = E.ToSection linesIx, addend = zero}
                    | D.InAbbrevs => {offset = IntInf.fromInt at, rawType = offset, target = E.ToSection abbrevIx, addend = zero})
                 places
      val rules = [D.CfaDefCfa (stack, entry) :: entered, called]
      fun framesFor functions = D.objectFrames {returnAddress = returnAddress, rules = rules, functions = functions}
      val frames = framesFor (framesOf (entry, pieces))
      val regionFrames = framesFor [{rule = 0, start = 0, size = regionSize, ops = []}]
      val debugIx = List.tabulate (List.length debug, fn k => linesIx + k)
      fun symbolOf (name, bind, symType, place, value, size) : E.rel_symbol =
        {name = name, bind = bind, symType = symType, visibility = E.StvDefault, place = place, value = IntInf.fromInt value,
         size = IntInf.fromInt size}
    in
      E.encodeRelocatable
        {target = target,
         sections = [section (".text", E.shtProgbits, IntInf.orb (E.shfAlloc, E.shfExecInstr), 16, E.Bytes text),
                     section (".rodata", E.shtProgbits, E.shfAlloc, 16, E.Bytes rodata),
                     section (".bss", E.shtNobits, IntInf.orb (E.shfAlloc, E.shfWrite), 8,
                              E.NoBits (IntInf.fromInt slots)),
                     section (".bss.rune.jit", E.shtNobits, IntInf.orb (E.shfAlloc, E.shfWrite), page,
                              E.NoBits (IntInf.fromInt regionSize)),
                     section (".eh_frame", unwind, E.shfAlloc, 8, E.Bytes (#bytes frames)),
                     section (".eh_frame", unwind, E.shfAlloc, 8, E.Bytes (#bytes regionFrames))]
                    @ List.map (fn (name, bytes, _) => section (name, E.shtProgbits, zero, 1, E.Bytes bytes)) debug
                    @ (case note of SOME n => [section (".note.gnu.property", E.shtNote, E.shfAlloc, 8, E.Bytes n)] | NONE => []),
         symbols = symbolOf (symbol, E.StbGlobal, E.SttObject, E.InSection rodataIx, 0, descSize)
                   (* the file the local symbols after it are of, then theirs *)
                   :: symbolOf (unitName source, E.StbLocal, E.SttFile, E.Absolute, 0, 0)
                   :: List.map (fn {name, start, size, ...} : piece =>
                                  symbolOf (name, E.StbLocal, E.SttFunc, E.InSection textIx, start, size)) pieces,
         relocations =
           [(textIx, List.map (fn {site, slot, relocation} => {offset = IntInf.fromInt site, rawType = relocation,
                                                   target = E.ToSection bssIx, addend = IntInf.fromInt (slot - slotBase)})
                              slotRefs),
            (rodataIx, [{offset = IntInf.fromInt 16, rawType = distance64, target = E.ToSection textIx, addend = zero},
                        {offset = IntInf.fromInt 24, rawType = distance64, target = E.ToSection bssIx, addend = zero},
                        {offset = IntInf.fromInt 32, rawType = distance64, target = E.ToSection regionIx, addend = zero}]),
            (framesIx, placed (textIx, distance32, #places frames)),
            (regionFramesIx, placed (regionIx, distance32, #places regionFrames))]
           @ ListPair.map (fn (k, (_, _, places)) => (k, placed (textIx, address, places))) (debugIx, debug)}
    end

  (* the relocations of COFF: an address of 64 bits, a distance from the
     image's base, one from the field's end, and a place in a section *)
  val ADDR64 = 1 val ADDR32NB = 3 val REL32 = 4 val SECREL = 11

  fun coffObject ({text, rodata, slots, debug} : parts, slotBase, slotRefs, pieces : piece list, source) =
    let
      fun section (name, characteristics, align, contents) : P.object_section =
        {name = name, characteristics = characteristics, align = align, contents = contents}
      val readOnly = Word32.orb (P.scnCntInitializedData, P.scnMemRead)
      val zeros = Word32.orb (P.scnCntUninitializedData, Word32.orb (P.scnMemRead, P.scnMemWrite))
      val textIx = 0 val rdataIx = 1 val bssIx = 2 val regionIx = 3 val xdataIx = 4 val pdataIx = 5 val debugIx = 6
      fun reloc (offset, rawType, section, addend) : P.object_reloc =
        {offset = offset, rawType = rawType, target = P.ToSection section, addend = IntInf.fromInt addend}
      (* a distance from its own field, which COFF counts from the field's end *)
      fun relative (offset, section, addend) = reloc (offset, REL32, section, addend + 4)
      fun placed places =
        List.map (fn (at, p) =>
                    case p of
                      D.InCode k => reloc (at, ADDR64, textIx, k)
                    | D.InLines => reloc (at, SECREL, debugIx, 0)
                    | D.InAbbrevs => reloc (at, SECREL, debugIx + 1, 0)) places
      (* one frame for all of it *)
      val () = List.app (fn {name, stack = Entered (_ :: _), ...} : piece =>
                              raise Fail ("native object: " ^ name ^ " moves the stack's pointer, which Windows' unwind entry has no word for")
                           | _ => ()) pieces
      (* the functions' code, which the stubs come after *)
      val codeEnd = List.foldl (fn ({stack = Called, start, ...} : piece, n) => Int.min (n, start) | (_, n) => n) slotBase pieces
      val unwinds = [(textIx, codeEnd), (regionIx, regionSize)]
      val pdata = Word8Vector.tabulate (12 * List.length unwinds, fn _ => 0w0)
    in
      P.encodeObject
        {arch = BinfmtArch.X86_64, file = unitName source,
         sections = [section (".text", Word32.orb (P.scnCntCode, Word32.orb (P.scnMemExecute, P.scnMemRead)), 16, P.Bytes text),
                     section (".rdata", readOnly, 16, P.Bytes rodata),
                     section (".bss", zeros, 8, P.NoBits slots),
                     section (".jit", zeros, 4096, P.NoBits regionSize),
                     section (".xdata", readOnly, 4, P.Bytes (P.encodeUnwindInfo windowsFrame)),
                     section (".pdata", readOnly, 4, P.Bytes pdata)]
                    @ List.map (fn (name, bytes, _) => section (name, Word32.orb (readOnly, P.scnMemDiscardable), 1, P.Bytes bytes)) debug,
         symbols = {name = symbol, place = P.InSection rdataIx, value = 0, function = false, external = true}
                   :: List.map (fn {name, start, ...} : piece =>
                                  {name = name, place = P.InSection textIx, value = start, function = true, external = false}) pieces,
         relocations =
           [(textIx, List.map (fn {site, slot, ...} : slot_reference => relative (site, bssIx, slot - slotBase)) slotRefs),
            (rdataIx, [relative (16, textIx, 0), relative (24, bssIx, 0), relative (32, regionIx, 0)]),
            (pdataIx, List.concat (ListPair.map (fn (k, (section, size)) =>
                                                   [reloc (12 * k, ADDR32NB, section, 0), reloc (12 * k + 4, ADDR32NB, section, size),
                                                    reloc (12 * k + 8, ADDR32NB, xdataIx, 0)])
                                                (List.tabulate (List.length unwinds, fn k => k), unwinds)))]
           @ ListPair.map (fn (k, (_, _, places)) => (debugIx + k, placed places)) (List.tabulate (List.length debug, fn k => k), debug)}
    end

  fun object {target, image, slotBase, slotRefs, program, pieces, source} =
    let
      val parts = partsOf {image = image, slotBase = slotBase, slotRefs = slotRefs, program = program, pieces = pieces, source = source}
    in
      case target of
        Elf machine => elfObject (machine, parts, slotRefs, slotBase, pieces, source)
      | Coff => coffObject (parts, slotBase, slotRefs, pieces, source)
    end
end
