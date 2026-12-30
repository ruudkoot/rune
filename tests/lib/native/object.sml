(* libraries: test/unit binary unicode digest x64 aarch64 binfmt native *)
(* Unit tests of lib/native's NativeObject (docs/plans/performance/
   ir-and-optimization.md, M15 and M17): the object an image and its
   program make, read back by BinfmtElf -- its sections, the symbol the
   runtime reads and the description it points at, and the relocations of
   the code's slots and of the description's places; its functions'
   symbols, frames and debug sections, by BinfmtDwarf, the rules of
   .debug_frame evaluated over a stack as the VM lays it out -- and its refusals.
   For Windows the same in COFF, read back by BinfmtPe, with the unwind
   entry of its code. Linked and run, it is the oracle exe's (tests/runner/oracles.sml), and
   read by other tools NativeChecks.exeDebug's (tests/runner/nativechecks.sml). *)
structure NativeObjectTests =
struct
  structure E = BinfmtElf
  structure P = BinfmtPe
  structure D = BinfmtDwarf
  structure L = NativeLayout

  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val eqInt = Expect.equal (op =, Int.toString)
  val eqStr = Expect.equal (op =, fn s => s)
  fun int k = IntInf.toInt k

  (* code of 16 bytes, then two slots: a reference to the first at 3
     (its addend -4 added), to the second at 9 *)
  val image : NativeImage.image =
    {layoutKey = 7, programHash = 0, programSize = 0, nprog = 1,
     funcs = [{id = 0, start = 0, size = 16, regEntry = 0, frame = 1, need = 33, landings = [], syncs = [], sets = []}],
     code = Word8Vector.tabulate (32, fn i => if i < 16 then 0wx90 else 0w0),
     helpers = [(16, "grow")], reals = [(24, 0)], flags = 0}
  val program = Word8Vector.tabulate (60, fn i => Word8.fromInt (i + 1))
  (* a function of the first eight bytes, which every call enters at its
     second or passes there, and which has 16 bytes on the stack from its
     third byte to its fifth; a stub, and one that makes the base again *)
  val pieces : NativeObject.piece list =
    [{name = "f#0", start = 0, entry = 1, size = 8, tables = 0, stack = NativeObject.Entered [(2, 16), (5, 0)]},
     {name = "stub", start = 8, entry = 0, size = 4, tables = 0, stack = NativeObject.Called {makesBase = false}},
     {name = "again", start = 12, entry = 0, size = 3, tables = 0, stack = NativeObject.Called {makesBase = true}}]
  (* the program's bytecode is 40 bytes, of which 20 of the second function, which has no other code *)
  val source : NativeObject.source =
    {unit = "m.sml", directory = "/work", files = ["m.sml", "lib/list.sml"],
     lines = [{at = 0, file = 1, line = 0, column = 0}, {at = 1, file = 1, line = 3, column = 5}, {at = 4, file = 2, line = 40, column = 1}],
     bytecode = {size = 40, functions = [{name = "g#1", start = 20, size = 20}], files = ["m.sml"],
                 lines = [{at = 20, file = 1, line = 7, column = 2}, {at = 31, file = 1, line = 8, column = 4}]}}
  fun makeFor target (slotBase, slotRefs, pieces, source) =
    NativeObject.object {target = target, image = image, slotBase = slotBase,
                         slotRefs = List.map (fn (site, slot, relocation) => {site = site, slot = slot, relocation = relocation}) slotRefs,
                         program = program, pieces = pieces, source = source}
  (* (each reference by R_X86_64_PC32) *)
  fun makeOf (slotBase, slotRefs, pieces, source) =
    makeFor NativeObject.linuxX86_64 (slotBase, List.map (fn (site, slot) => (site, slot, 2)) slotRefs, pieces, source)
  fun make () = makeOf (16, [(3, 12), (9, 24)], pieces, SOME source)
  fun elf () = E.parse BinfmtLimits.defaults (make ())
  fun sectionOf (elf, name) = case E.findSection (name, elf) of SOME s => s | NONE => raise Fail ("no section " ^ name)
  fun section name = sectionOf (elf (), name)
  fun u64 (v, at) = int (Binary.getU64LE (v, at))

  fun testSections () =
    (Expect.that ("a relocatable object", #elfType (#header (elf ())) = E.EtRel);
     eqInt (".text holds the code up to its slots, and 16 bytes that debuggers are told of", 32, fn () => int (#size (section ".text")));
     eqInt ("the code alone where there is no source", 16, fn () =>
            int (#size (sectionOf (E.parse BinfmtLimits.defaults (makeOf (16, [], pieces, NONE)), ".text"))));
     eqInt (".bss holds the slots, and addresses for the bytecode and what the runtime adds to it", 16 + 40 + 1048576, fn () => int (#size (section ".bss")));
     eqInt ("the slots alone where there is no source", 16, fn () =>
            int (#size (sectionOf (E.parse BinfmtLimits.defaults (makeOf (16, [], pieces, NONE)), ".bss"))));
     Expect.that (".bss is no bits", #shType (section ".bss") = E.shtNobits);
     eqInt ("the JIT's region, 64 MB", 64 * 1024 * 1024, fn () => int (#size (section ".bss.rune.jit")));
     eqInt ("on its own pages", 4096, fn () => int (#addrAlign (section ".bss.rune.jit"))))

  fun testDescription () =
    let
      val ro = #data (section ".rodata")
      val sym = List.find (fn (s : E.symbol) => #name s = NativeObject.symbol) (#symbols (elf ()))
    in
      eqStr ("the symbol", "rune_program", fn () => NativeObject.symbol);
      Expect.that ("a global object at the start of .rodata, nine words",
                   case sym of SOME s => #bind s = E.StbGlobal andalso #symType s = E.SttObject andalso int (#value s) = 0
                                         andalso int (#size s) = 72
                             | NONE => false);
      eqInt ("the bytecode, 80 bytes on from its word", 80, fn () => u64 (ro, 0));
      Expect.that ("the bytecode there", Word8VectorSlice.vector (Word8VectorSlice.slice (ro, 80, SOME 60)) = program);
      eqInt ("its size", 60, fn () => u64 (ro, 40));
      eqInt ("the table, at 144, from its word at 8", 136, fn () => u64 (ro, 8));
      Expect.that ("the table: the image's file but its code",
                   let val file = NativeImage.encode image
                   in Word8VectorSlice.vector (Word8VectorSlice.slice (ro, 144, SOME (u64 (ro, 48))))
                      = Word8VectorSlice.vector (Word8VectorSlice.slice (file, 0, SOME (Word8Vector.length file - 32)))
                   end);
      eqInt ("the first slot's offset", 16, fn () => u64 (ro, 56));
      eqInt ("the region's size", 64 * 1024 * 1024, fn () => u64 (ro, 64))
    end

  fun testRelocations () =
    let
      val rs = #relocations (elf ())
      fun of' name = List.filter (fn (r : E.relocation) => #targetSectionIndex r = #index (section name)) rs
      fun symOf (r : E.relocation) = List.find (fn (s : E.symbol) => #index s = #symIndex r) (#symbols (elf ()))
      fun sectionOf r = case symOf r of
                          SOME s => (case List.find (fn (x : E.section) => #index x = #shndx s) (#sections (elf ())) of
                                       SOME x => #name x | NONE => "?")
                        | NONE => "?"
    in
      eqStr ("the code's references to its slots: PC32 to .bss, less the slots' base",
             "3 2 ~4 9 2 8", fn () => String.concatWith " " (List.map (fn r => Int.toString (int (#offset r)) ^ " "
                                                                              ^ Int.toString (#rawType r) ^ " "
                                                                              ^ Int.toString (int (#addend r))) (of' ".text")));
      Expect.that ("both to .bss", List.all (fn r => sectionOf r = ".bss") (of' ".text"));
      eqStr ("the description's places: PC64 to the code, the slots and the region",
             "16 24 .text 24 24 .bss 32 24 .bss.rune.jit",
             fn () => String.concatWith " " (List.map (fn r => Int.toString (int (#offset r)) ^ " " ^ Int.toString (#rawType r)
                                                              ^ " " ^ sectionOf r) (of' ".rodata")));
      Expect.that ("no addend in them", List.all (fn (r : E.relocation) => int (#addend r) = 0) (of' ".rodata"))
    end

  (* a section with its relocations applied as a linker applies them, .text
     at 0x1000 and what is not loaded at 0: what a place is given is its
     type's number and what it is of *)
  fun linked name = linkedIn (elf (), name)
  and linkedIn (e, name) = linkedOf (e, sectionOf (e, name))
  (* of the sections of one name, the one of that number from 0 *)
  and nth (e, name, k) = linkedOf (e, List.nth (List.filter (fn (s : E.section) => #name s = name) (#sections e), k))
  and linkedOf (e, s : E.section) =
    let
      val a = Word8Array.array (int (#size s), 0w0)
      val () = Word8Array.copyVec {src = #data s, dst = a, di = 0}
      fun put (at, n, v) = if n = 0 then ()
                           else (Word8Array.update (a, at, Word8.fromInt (int (IntInf.mod (v, 256)))); put (at + 1, n - 1, IntInf.div (v, 256)))
      val vaddr = 0x2000
    in
      List.app (fn (r : E.relocation) =>
                  if #targetSectionIndex r <> #index s then ()
                  else
                    let
                      val sym = valOf (List.find (fn (x : E.symbol) => #index x = #symIndex r) (#symbols e))
                      val base = if #shndx sym = #index (sectionOf (e, ".text")) then 0x1000
                                 else if #shndx sym = #index (sectionOf (e, ".bss")) then 0x8000000
                                 else if #shndx sym = #index (sectionOf (e, ".bss.rune.jit")) then 0x100000 else 0
                      val v = IntInf.+ (IntInf.fromInt base, #addend r)
                      val at = int (#offset r)
                    in
                      case #rawType r of
                        1 => put (at, 8, v)
                      | 2 => put (at, 4, IntInf.- (v, IntInf.fromInt (vaddr + at)))
                      | 261 => put (at, 4, IntInf.- (v, IntInf.fromInt (vaddr + at)))   (* R_AARCH64_PREL32 *)
                      | 10 => put (at, 4, v)
                      | 257 => put (at, 8, v)   (* R_AARCH64_ABS64, _ABS32 *)
                      | 258 => put (at, 4, v)
                      | k => raise Fail ("relocation " ^ Int.toString k ^ " in " ^ #name s)
                    end) (#relocations e);
      Word8Array.vector a
    end
  val order = Binary.LittleEndian

  fun testSymbols () =
    eqStr ("a local function symbol for each piece from its way in, and one of what is before that, after its file's, by its section",
           "m.sml file; f#0.entry .text 0 1; f#0 .text 1 7; stub .text 8 4; again .text 12 3; __morestack .text 16 16; rune_jit .bss.rune.jit 0 67108864",
           fn () => String.concatWith "; " (List.mapPartial (fn (s : E.symbol) =>
                      case (#bind s, #symType s) of
                        (E.StbLocal, E.SttFile) => SOME (#name s ^ " file")
                      | (E.StbLocal, E.SttFunc) => SOME (#name s ^ (case List.find (fn (x : E.section) => #index x = #shndx s) (#sections (elf ())) of
                                                                        SOME x => " " ^ #name x ^ " " | NONE => " ? ")
                                                         ^ Int.toString (int (#value s)) ^ " " ^ Int.toString (int (#size s)))
                      | _ => NONE) (#symbols (elf ()))))
  (* tables after a function's code: data by a symbol of their own, and on
     AArch64 by the names its ABI gives the places where data and code
     begin; not of the function to its symbol, nor what is before its way in *)
  fun testTables () =
    let
      val pieces : NativeObject.piece list =
        [{name = "f#0", start = 0, entry = 0, size = 4, tables = 4, stack = NativeObject.Entered []},
         {name = "g#1", start = 8, entry = 1, size = 4, tables = 0, stack = NativeObject.Entered []},
         {name = "stub", start = 12, entry = 0, size = 4, tables = 0, stack = NativeObject.Called {makesBase = false}}]
      fun shown (s : E.symbol) =
        #name s ^ (case #symType s of E.SttFunc => " code " | E.SttObject => " data " | _ => " ") ^ Int.toString (int (#value s)) ^ " " ^ Int.toString (int (#size s))
      fun symbols target =
        String.concatWith "; " (List.mapPartial (fn (s : E.symbol) =>
          if #bind s = E.StbLocal andalso (case #symType s of E.SttFile => false | E.SttSection => false | _ => #name s <> "") then SOME (shown s) else NONE)
          (#symbols (E.parse BinfmtLimits.defaults (makeFor target (16, [], pieces, NONE)))))
      fun inCoff () =
        String.concatWith "; " (List.mapPartial (fn s : P.symbol =>
          if String.isSuffix ".tables" (#name s) then SOME (#name s ^ " " ^ Int.toString (Word32.toInt (#value s))) else NONE)
          (#symbols (P.parse BinfmtLimits.strict (makeFor NativeObject.windowsX86_64 (16, [], pieces, NONE)))))
    in
      eqStr ("a function's tables are data, after its code", "f#0 code 0 4; g#1.entry code 8 1; g#1 code 9 3; stub code 12 4; f#0.tables data 4 4",
             fn () => symbols NativeObject.linuxX86_64);
      eqStr ("and the places where data and code begin on AArch64",
             "f#0 code 0 4; g#1.entry code 8 1; g#1 code 9 3; stub code 12 4; f#0.tables data 4 4; $x 0 0; $d 4 0; $x 8 0", fn () => symbols NativeObject.linuxAArch64);
      eqStr ("in COFF too", "f#0.tables 4", inCoff)
    end

  (* where the frames of an object say a caller's is, at a place of the
     code: by the last of the entries that have it, which the search table
     leads to, not the walk's below *)
  fun rowsOf e =
    let
      val {cies, fdes} = BinfmtDwarf.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = 0x2000} (linkedIn (e, ".eh_frame"))
      fun row pc =
        case List.find (fn (f : BinfmtDwarf.fde) => IntInf.<= (#pcBegin f, pc) andalso IntInf.< (pc, IntInf.+ (#pcBegin f, #pcRange f))) (List.rev fdes) of
          NONE => "none"
        | SOME f =>
            let val cie = valOf (List.find (fn (c : BinfmtDwarf.cie) => #offset c = #cieOffset f) cies)
                val {cfaReg, cfaOffset, savedRegs, ...} = BinfmtDwarf.evaluateUnwind (cie, f, pc)
            in Int.toString cfaReg ^ "+" ^ Int.toString cfaOffset ^ " " ^ Int.toString (List.length savedRegs) end
    in (fdes, row) end
  (* the frames: 64 bytes and what the code has on the stack; a stub's own *)
  fun startsOf fdes =
    String.concatWith "; " (List.map (fn (f : D.fde) => IntInf.toString (IntInf.- (#pcBegin f, 0x1000)) ^ " " ^ IntInf.toString (#pcRange f)) fdes)
  fun testFrames () =
    let val (fdes, row) = rowsOf (elf ())
        fun piece (name, start, entry, size, stack) : NativeObject.piece = {name = name, start = start, entry = entry, size = size, tables = 0, stack = stack}
        val still = NativeObject.Entered []
        fun entries (pieces, source) = startsOf (#1 (rowsOf (E.parse BinfmtLimits.defaults (makeOf (16, [], pieces, source)))))
    in
      eqStr ("where the caller's frame is, from rsp, and how many registers are kept there",
             "7+64 7; 7+64 7; 7+80 7; 7+80 7; 7+64 7; 7+8 1; 7+8 1; none",
             fn () => String.concatWith "; " (List.map (fn k => row (IntInf.fromInt (0x1000 + k))) [0, 1, 2, 4, 5, 8, 14, 15]));
      eqStr ("the entries, the walk's first: what comes before every call's way in, the function from there, the stubs",
             "0 1; 1 7; 8 4; 12 3; 0 1; 1 7; 8 4; 12 3; 16 16", fn () => startsOf fdes);
      eqStr ("without the walk's where there is no source", "0 1; 1 7; 8 4; 12 3", fn () => entries (pieces, NONE));
      eqStr ("one entry for functions that leave the stack's pointer, but one from its way in for each that moves it", "0 7; 7 2; 9 5; 14 2", fn () =>
             entries ([piece ("a", 0, 1, 3, still), piece ("b", 3, 1, 3, still), piece ("c", 6, 1, 2, NativeObject.Entered [(1, 8)]),
                       piece ("d", 8, 1, 3, still), piece ("e", 11, 1, 3, still), piece ("s", 14, 0, 2, NativeObject.Called {makesBase = false})], NONE));
      (* the JIT's region, of a section of its own *)
      eqStr ("the region's: all of it; and of the bytecode's addresses", "1048576 67108864; 1048576 67108864 | 134217744 1048616", fn () =>
             String.concatWith " | " (List.map (fn k =>
             let
               val e = elf ()
               val s = List.nth (List.filter (fn (s : E.section) => #name s = ".eh_frame") (#sections e), k)
             in
               String.concatWith "; " (List.map (fn (f : BinfmtDwarf.fde) => IntInf.toString (#pcBegin f) ^ " " ^ IntInf.toString (#pcRange f))
                                                (#fdes (BinfmtDwarf.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = 0x2000} (linkedOf (e, s)))))
             end) [1, 2]))
    end

  fun testDebug () =
    let
      val none = E.parse BinfmtLimits.defaults (makeOf (16, [], pieces, NONE))
      val e = elf ()
      fun linesOf section =
        String.concatWith "; " (List.concat (List.map (fn (p : D.line_program) =>
          List.map (fn (r : D.line_row) =>
                      IntInf.toString (#address r) ^ (if #endSequence r then " end" else " " ^ #file r ^ " " ^ Int.toString (#line r)
                                                                                         ^ " " ^ Int.toString (#column r))) (#rows p))
          (D.decodeLineProgram {order = order, addressSize = 8} section)))
      fun unitsOf section =
        String.concatWith "; " (List.map (fn (u : D.compile_unit) =>
          String.concatWith " " [#producer u, #name u, #compDir u, IntInf.toString (#lowPc u), IntInf.toString (#highPc u)] ^ ": "
          ^ String.concatWith ", " (List.map (fn {name, lowPc, highPc} => name ^ " " ^ IntInf.toString lowPc ^ " " ^ IntInf.toString highPc)
                                             (#subprograms u)))
          (D.decodeCompileUnits {order = order, debugInfo = section, debugAbbrev = #data (sectionOf (e, ".debug_abbrev")),
                                 debugStr = Word8Vector.fromList []}))
    in
      eqStr ("the lines, of the functions' code, twice where the function begins", "4096 m.sml 0 0; 4097 m.sml 3 5; 4097 m.sml 3 5; 4100 lib/list.sml 40 1; 4104 end", fn () => linesOf (nth (e, ".debug_line", 0)));
      eqStr ("the unit and its functions", "Rune m.sml /work 4096 4128: f#0 4097 4104, stub 4104 4108, again 4108 4111, rune_native_entered 4112 4128",
             fn () => unitsOf (nth (e, ".debug_info", 0)));
      (* .bss at 134217728, past the slots *)
      eqStr ("the lines of the bytecode", "134217764 m.sml 7 2; 134217775 m.sml 8 4; 134217784 end", fn () => linesOf (nth (e, ".debug_line", 1)));
      eqStr ("its unit: the functions with no other code, and what the runtime adds",
             "Rune m.sml /work 134217744 135266360: g#1 134217764 134217784, rune_apply 134217784 135266360", fn () => unitsOf (nth (e, ".debug_info", 1)));
      Expect.that ("without a source no debug section, and the frames still",
                   List.all (fn n => not (isSome (E.findSection (n, none)))) [".debug_line", ".debug_info", ".debug_abbrev", ".debug_frame"]
                   andalso isSome (E.findSection (".eh_frame", none)))
    end

  (* ---- the walk of .debug_frame ---- *)
  (* a DWARF expression's value: of its bytes, the registers' values, the memory's 32 or 64 bits and what is on its stack *)
  fun evaluate (register : int -> IntInf.int, memory : int * IntInf.int -> IntInf.int) (e, stack) : IntInf.int =
    let
      val word = IntInf.pow (2, 64)
      fun norm x = IntInf.mod (x, word)
      fun shift (oper, a, b) = norm (oper (a, IntInf.pow (2, int b)))
      fun unsigned at = valOf (Leb128.decodeUnsigned (e, at))
      fun signed at = valOf (Leb128.decodeSigned (e, at))
      fun go (at, st) =
        if at >= Word8Vector.length e then hd st
        else
          let val oper = Binary.getU8 (e, at)
          in
            if oper >= 0x30 andalso oper < 0x50 then go (at + 1, IntInf.fromInt (oper - 0x30) :: st)
            else if oper >= 0x70 andalso oper < 0x90 then
              let val (k, next) = signed (at + 1) in go (next, norm (IntInf.+ (register (oper - 0x70), k)) :: st) end
            else
              case (oper, st) of
                (0x06, a :: st) => go (at + 1, memory (8, a) :: st)
              | (0x94, a :: st) => go (at + 2, memory (Binary.getU8 (e, at + 1), a) :: st)
              | (0x08, _) => go (at + 2, IntInf.fromInt (Binary.getU8 (e, at + 1)) :: st)
              | (0x11, _) => let val (k, next) = signed (at + 1) in go (next, norm k :: st) end
              | (0x92, _) => let val (r, next) = unsigned (at + 1) val (k, next) = signed next
                             in go (next, norm (IntInf.+ (register (int r), k)) :: st) end
              | (0x12, a :: st) => go (at + 1, a :: a :: st)
              | (0x13, _ :: st) => go (at + 1, st)
              | (0x16, a :: b :: st) => go (at + 1, b :: a :: st)
              | (0x1A, a :: b :: st) => go (at + 1, IntInf.andb (a, b) :: st)
              | (0x1C, a :: b :: st) => go (at + 1, norm (IntInf.- (b, a)) :: st)
              | (0x1E, a :: b :: st) => go (at + 1, norm (IntInf.* (a, b)) :: st)
              | (0x1F, a :: st) => go (at + 1, norm (IntInf.~ a) :: st)
              | (0x22, a :: b :: st) => go (at + 1, norm (IntInf.+ (a, b)) :: st)
              | (0x23, a :: st) => let val (k, next) = unsigned (at + 1) in go (next, norm (IntInf.+ (a, k)) :: st) end
              | (0x24, a :: b :: st) => go (at + 1, shift (IntInf.*, b, a) :: st)
              | (0x25, a :: b :: st) => go (at + 1, shift (IntInf.div, b, a) :: st)
              | (0x26, a :: b :: st) =>
                  go (at + 1, norm (IntInf.div (if IntInf.< (b, IntInf.pow (2, 63)) then b else IntInf.- (b, word), IntInf.pow (2, int a))) :: st)
              | (0x29, a :: b :: st) => go (at + 1, (if a = b then 1 else 0) :: st)
              | (0x2E, a :: b :: st) => go (at + 1, (if a = b then 0 else 1) :: st)
              | (0x28, a :: st) => go (if a = 0 then at + 3 else at + 3 + Binary.getU16LE (e, at + 1), st)
              | (0x96, st) => go (at + 1, st)
              | (0x2F, _) => go (at + 3 + Binary.getU16LE (e, at + 1), st)
              | _ => raise Fail ("operation " ^ Int.toString oper)
          end
    in go (0, stack) end

  (* A debugger's walk of a stack: of the pc and the other registers, by the
     entries of .debug_frame, the pcs of the frames as the text shows them
     and the CFAs. A register is found where the rules of the frame inside
     put it, a caller's rules at the byte before the place it goes on at. *)
  fun walk (sections, {returnAddress, stack}, memory) (pc, registers) =
    let
      val {cies, fdes} =
        List.foldr (fn ({cies, fdes}, {cies = cs, fdes = fs}) => {cies = List.map (fn c => (List.length fs, c)) cies @ cs, fdes = (List.length fs, fdes) :: fs})
                   {cies = [], fdes = []}
                   (List.map (D.decodeDebugFrame {order = order, addressSize = 8}) sections)
      fun entryOf pc =
        let
          fun first [] = NONE
            | first ((k, fs) :: rest) =
                case List.find (fn (f : D.fde) => IntInf.<= (#pcBegin f, pc) andalso IntInf.< (pc, IntInf.+ (#pcBegin f, #pcRange f))) fs of
                  SOME f => SOME (f, #2 (valOf (List.find (fn (k', c : D.cie) => k = k' andalso #offset c = #cieOffset f) cies)))
                | NONE => first rest
        in first fdes end
      (* the rules at a pc, the last of each register first *)
      fun rulesAt (fde : D.fde, cie : D.cie, pc) =
        let
          fun go ([], _, rs) = rs
            | go (D.CfaAdvanceLoc k :: ops, at, rs) =
                let val at = IntInf.+ (at, IntInf.fromInt k) in if IntInf.> (at, pc) then rs else go (ops, at, rs) end
            | go (oper :: ops, at, rs) = go (ops, at, oper :: rs)
        in go (#ops fde, #pcBegin fde, List.rev (#initialOps cie)) end
      fun frames (0, _, _, _) = ["..."]
        | frames (n, pc, registers, looked) =
            case entryOf looked of
              NONE => [IntInf.toString pc ^ " C"]
            | SOME (fde, cie) =>
                let
                  val rules = rulesAt (fde, cie, looked)
                  fun register r = case List.find (fn (r', _) => r = r') registers of SOME (_, v) => v | NONE => raise Fail ("register " ^ Int.toString r)
                  val eval = evaluate (register, memory)
                  fun first f = case List.mapPartial f rules of x :: _ => SOME x | [] => NONE
                  val cfa = valOf (first (fn D.CfaDefCfa (r, k) => SOME (IntInf.+ (register r, IntInf.fromInt k))
                                           | D.CfaDefCfaExpression x => SOME (eval (x, [])) | _ => NONE))
                  fun rule r = first (fn D.CfaOffset (r', k) => if r = r' then SOME (SOME (memory (8, IntInf.+ (cfa, IntInf.fromInt k)))) else NONE
                                       | D.CfaValExpression (r', x) => if r = r' then SOME (SOME (eval (x, [cfa]))) else NONE
                                       | D.CfaUndefined r' => if r = r' then SOME NONE else NONE
                                       | _ => NONE)
                  val callers = List.mapPartial (fn (r, v) =>
                                  case rule r of
                                    SOME (SOME v) => SOME (r, v)
                                  | SOME NONE => NONE
                                  | NONE => SOME (r, if r = stack then cfa else v)) registers
                  val back = valOf (List.find (fn (r, _) => r = returnAddress) callers)
                in
                  (IntInf.toString pc ^ " cfa " ^ IntInf.toString (if IntInf.< (cfa, IntInf.pow (2, 63)) then cfa else IntInf.- (cfa, IntInf.pow (2, 64))))
                  :: frames (n - 1, #2 back, List.map (fn (r, v) => if r = 32 then (r, #2 back) else (r, v)) callers, IntInf.- (#2 back, 1))
                end
    in String.concatWith "; " (frames (12, pc, registers, pc)) end

  (* A stack of the value stack's: from the outermost frame, whose function
     g is interpreted, one of f, which g called and which called itself, one
     of the JIT's, whose caller f is, one of an interpreted g that the
     runtime pushed above values of its own, and f, stopped: each frame's
     base from the stack's beginning, by words, and the words of its header.
     The return barrier stands for one of the return words. The code is what
     a call has around its jump, by offsets from it, and its landing, by
     offsets from that: back k, that takes k bytes off the base, and to k. *)
  fun walkOn (sections, {bias, vm, base, machine as {returnAddress, stack}, scale, spread, entered, back = backAt},
              {back : IntInf.int -> (int * IntInf.int) list, to : IntInf.int -> (int * IntInf.int) list}) =
    let
      val at = 0x20000 val vmAt = 0x10000 val text = 0x1000 val region = 0x100000 val rodata = 0x8000 val bss = 0x8000000 val sp = 0x7000 val funcs = 0x30000 val shared = 0x40000
      val bytecode = bss + 16
      val retStub = 0x100101 val barrier = 0x100201 val fromC = 0x5550
      fun info (kind, func, pc) = IntInf.+ (IntInf.* (IntInf.+ (IntInf.* (IntInf.fromInt pc, IntInf.pow (2, 32)), IntInf.fromInt (4 * func + kind)), 2), 1)
      (* a landing's word *)
      fun landing k = IntInf.fromInt (text + k + bias)
      val frames =
        [(3, retStub, info (2, 0, 0)),                       (* g, the top level: two registers *)
         (8, retStub, info (0, 1, 31)),                      (* f, called by g at 26 *)
         (13, barrier, 0),                                   (* f, called by f *)
         (18, text + 7 + bias, 0),                           (* the JIT's function, called by f: 32 bytes of registers *)
         (25, region + 0x40 + bias, 0),                      (* g, called by it *)
         (34, retStub, info (1, 1, 36))]                     (* f, called by g: its base told, the values of the runtime's between *)
      val words =
        List.concat (List.map (fn (b, ret, info) => [(at + 8 * (b - 1), IntInf.fromInt ret), (at + 8 * (b - 3), info)]) frames)
        @ [(at + 8 * (34 - 4), 2 * 25 + 1), (vmAt + L.VM_STACK, IntInf.fromInt at), (vmAt + L.VM_FUNCS, IntInf.fromInt funcs),
           (vmAt + L.VM_RET_WORD, IntInf.fromInt retStub), (vmAt + L.VM_BARRIER_STUB, IntInf.fromInt barrier), (vmAt + L.VM_BARRIER_WORD, landing 7),
           (vmAt + L.VM_SHARED, IntInf.fromInt shared), (shared + L.SHARED_LINKED, IntInf.fromInt rodata), (vmAt + L.VM_FP, 13)]
        (* the description's distances to the text and to .bss, whose upper halves COFF leaves *)
        @ List.map (fn (at, from) => (at, IntInf.mod (IntInf.fromInt (from - at), IntInf.pow (2, 32)))) [(rodata + 16, text), (rodata + 24, bss)]
        @ List.tabulate (40, fn k => (sp + 8 * k, IntInf.fromInt (fromC + k)))
      fun from at = List.map (fn (k, v) => (at + k, v))
      val halves = (funcs + L.FUNCTION_SIZE + L.FUNCTION_NLOCALS, 2) :: from (region + 0x40) (back 56) @ from (text + 7) (back 40) @ from (region + 0x140) (to 40)
      (* (the other code read is no instruction asked about) *)
      fun memory (n, a) =
        case List.find (fn (a', _) => int a = a') (if n = 4 then halves else words) of
          SOME (_, v) => v
        | NONE => if n = 4 then 0 else raise Fail ("memory at " ^ IntInf.toString a)
      fun registers (pc, b) =
        [(vm, IntInf.fromInt vmAt), (base, IntInf.fromInt (at + 8 * b)), (stack, IntInf.fromInt sp), (3, 9), (20, 9), (32, pc), (returnAddress, pc)]
        @ (if stack = 31 then [(16, 40)] else [])   (* AArch64's scratch, where a number is made for the base *)
      fun cfa b = Int.toString (scale * (at + 8 * b))
      val outside = [(* f *) "4103 cfa " ^ cfa 8, (* g, at 31 of the bytecode *) Int.toString (bytecode + spread * 31) ^ " cfa " ^ cfa 3,
                     (* what C entered the code by, in the middle of its 16 bytes *) "4120 cfa " ^ Int.toString (sp + entered),
                     Int.toString (fromC + backAt) ^ " C"]
      fun shown (pc, b) = walk (sections, machine, memory) (pc, registers (pc, b))
    in
      eqStr ("every frame: the function's, the interpreted one's below what the runtime pushed, the JIT's, native ones, through the barrier, the outermost, C",
             String.concatWith "; " (["4097 cfa " ^ cfa 34, Int.toString (bytecode + spread * 36) ^ " cfa " ^ cfa 25, Int.toString (region + 0x40) ^ " cfa " ^ cfa 18,
                                      "4103 cfa " ^ cfa 13] @ outside),
             fn () => shown (0x1001, 34));
      eqStr ("where the base is a callee's, at the jump", String.concatWith "; " (["1048896 cfa " ^ cfa 8] @ tl outside), fn () => shown (0x100140, 13));
      eqStr ("and at the landing", String.concatWith "; " outside, fn () => shown (0x1007, 13))
    end

  (* the pieces with the machine stack's pointer never moved, as Windows wants it *)
  val still = List.map (fn {name, start, entry, size, tables, stack} : NativeObject.piece =>
                          {name = name, start = start, entry = entry, size = size, tables = tables,
                           stack = case stack of NativeObject.Entered _ => NativeObject.Entered [] | s => s}) pieces
  fun testWalk () =
    let
      val plus = IntInf.+
      fun up (k : IntInf.int, bits) = IntInf.* (k, IntInf.pow (2, bits))
      (* x86-64's: sub and add of a byte, and of four; the jumps e9, eb and ff *)
      val x64 =
        [{back = fn k => [(0, plus (0xee8349, up (k, 24)))], to = fn k => [(~4, plus (0xc68349, up (k, 24))), (0, 0x123456e9)]},
         {back = fn k => [(0, 0xee8149), (3, k)], to = fn k => [(~7, 0xc68149), (~4, k), (0, 0xe0ff)]},
         {back = fn k => [(0, plus (0xee8349, up (k, 24)))], to = fn k => [(~4, plus (0xc68349, up (k, 24))), (0, 0x12eb)]}]
      (* AArch64's: subs and adds of an immediate, sub and add; by x16, which movz makes; b, and br x17 after a load *)
      val a64 =
        [{back = fn k => [(0, plus (0xf10002d6, up (k, 10)))], to = fn k => [(~4, plus (0xb10002d6, up (k, 10))), (0, 0x14000001)]},
         {back = fn k => [(0, plus (0xd10002d6, up (k, 10)))], to = fn k => [(~8, plus (0x910002d6, up (k, 10))), (~4, 0xf9400011), (0, 0xd61f0220)]},
         {back = fn k => [(0, plus (0xd2800010, up (k, 5))), (4, 0xeb1002d6)], to = fn _ => [(~4, 0xab1002d6), (0, 0xf9400011)]},
         {back = fn k => [(0, plus (0xd2800010, up (k, 5))), (4, 0xeb1002d6)], to = fn _ => [(~8, 0xab1002d6), (~4, 0xf9400011), (0, 0xd61f0220)]},
         {back = fn k => [(0, plus (0xd2800010, up (k, 5))), (4, 0xeb1002d6)], to = fn _ => [(0, 0xeb1002d6)]}]
      fun framesIn e = List.map (fn s => linkedOf (e, s)) (List.filter (fn (s : E.section) => #name s = ".debug_frame") (#sections e))
      (* COFF's: the addend is in the field, and a place in a section is where it is in the object *)
      fun framesInCoff (p : P.pe) =
        List.map (fn s : P.section =>
                    let
                      val a = Word8Array.array (Word8Vector.length (#data s), 0w0)
                      val () = Word8Array.copyVec {src = #data s, dst = a, di = 0}
                      fun base n = case n of ".text" => 0x1000 | ".bss" => 0x8000000 | ".jit" => 0x100000 | _ => raise Fail ("a place in " ^ n)
                    in
                      List.app (fn r : P.relocation =>
                                  if #sectionIndex r = #index s andalso #rawType r = 1 then
                                    let val at = Word32.toInt (#virtualAddress r)
                                    in Binary.setU64LE (a, at, plus (Binary.getU64LE (#data s, at), IntInf.fromInt (base (#symbolName r)))) end
                                  else ()) (#relocations p);
                      Word8Array.vector a
                    end) (List.filter (fn s : P.section => #name s = ".debug_frame") (#sections p))
      val linux = framesIn (elf ())
      val arm = framesIn (E.parse BinfmtLimits.defaults (makeFor NativeObject.linuxAArch64 (16, [], pieces, SOME source)))
      val windows = framesInCoff (P.parse BinfmtLimits.strict (makeFor NativeObject.windowsX86_64 (16, [], still, SOME source)))
      val sysv = {returnAddress = 16, stack = 7}
    in
      (* (where C's frame begins, and the word of the stub's with its return address) *)
      List.app (fn code => (walkOn (linux, {bias = 0, vm = 13, base = 14, machine = sysv, scale = ~1, spread = 1, entered = 64, back = 7}, code);
                            walkOn (windows, {bias = 0, vm = 13, base = 14, machine = sysv, scale = ~1, spread = 1, entered = 304, back = 37}, code))) x64;
      List.app (fn code => walkOn (arm, {bias = 1, vm = 19, base = 22, machine = {returnAddress = 30, stack = 31}, scale = ~2,
                                         spread = 4, entered = 160, back = 7}, code)) a64
    end

  (* AArch64's (M21): each reference of the code by the relocations it is
     given, the description's places R_AARCH64_PREL64, the frames 160 bytes
     and the caller of a stub its x30's, no note, the region on 64 KB *)
  fun testAArch64 () =
    let
      val e = E.parse BinfmtLimits.defaults (makeFor NativeObject.linuxAArch64 (16, [(0, 16, 275), (4, 24, 286)], pieces, SOME source))
      fun of' name =
        String.concatWith " " (List.mapPartial (fn (r : E.relocation) =>
            if #targetSectionIndex r = #index (sectionOf (e, name)) then SOME (Int.toString (#rawType r)) else NONE) (#relocations e))
      val (_, row) = rowsOf e
    in
      Expect.that ("for AArch64", #arch (#header e) = BinfmtArch.AArch64);
      eqStr ("the code's relocations", "275 286", fn () => of' ".text");
      eqStr ("the description's", "260 260 260", fn () => of' ".rodata");
      eqStr ("the lines' address", "257", fn () => of' ".debug_line");
      eqStr ("the walk's entries: each its CIE's place and its address", "258 257 258 257 258 257 258 257 258 257", fn () => of' ".debug_frame");
      eqStr ("the frames", "31+160 20; 31+176 20; 31+160 20; 31+0 0",
             fn () => String.concatWith "; " (List.map (fn k => row (IntInf.fromInt (0x1000 + k))) [0, 2, 5, 8]));
      eqInt ("the JIT's region on pages of 64 KB", 65536, fn () => int (#addrAlign (sectionOf (e, ".bss.rune.jit"))));
      Expect.that ("no note, and .eh_frame no type of its own",
                   not (isSome (E.findSection (".note.gnu.property", e))) andalso #shType (sectionOf (e, ".eh_frame")) = E.shtProgbits)
    end

  fun testRefusals () =
    let fun refused (what, f) = Expect.raises (what, fn Fail _ => true | _ => false, f)
    in
      refused ("slots past the code", fn () => makeOf (33, [], [], NONE));
      refused ("a reference in the slots", fn () => makeOf (16, [(14, 16)], [], NONE));
      refused ("a reference past the code", fn () => makeOf (16, [(3, 40)], [], NONE));
      refused ("a reference site near 2^30", fn () => makeOf (16, [(1073741822, 16)], [], NONE));
      refused ("a function in the slots", fn () => makeOf (16, [], [{name = "g", start = 8, entry = 0, size = 9, tables = 0, stack = NativeObject.Called {makesBase = false}}], NONE));
      refused ("a function size near 2^30", fn () => makeOf (16, [], [{name = "g", start = 8, entry = 0, size = 1073741822, tables = 0, stack = NativeObject.Called {makesBase = false}}], NONE));
      refused ("a function tables size near 2^30", fn () => makeOf (16, [], [{name = "g", start = 8, entry = 0, size = 4, tables = 1073741822, stack = NativeObject.Called {makesBase = false}}], NONE))
    end

  (* the object for Windows: COFF's addends are in the fields, and count
     from the field's end *)
  fun testWindows () =
    let
      fun makeOf pieces = makeFor NativeObject.windowsX86_64 (16, [(3, 12, 2), (9, 24, 2)], pieces, SOME source)
      val v = makeOf still
      val p = P.parse BinfmtLimits.strict v
      fun section name = case List.find (fn s : P.section => #name s = name) (#sections p) of SOME s => s | NONE => raise Fail ("no section " ^ name)
      fun data name = #data (section name)
      fun relocations name = List.map (fn r : P.relocation => (Word32.toInt (#virtualAddress r), #rawType r, #symbolName r))
                                      (List.filter (fn r : P.relocation => #sectionIndex r = #index (section name)) (#relocations p))
      val shown = String.concatWith "; " o List.map (fn (at, t, n) => Int.toString at ^ " " ^ Int.toString t ^ " " ^ n)
      fun i32 (name, at) = Int32.toInt (Binary.getI32LE (data name, at))
    in
      Expect.that ("a COFF object", P.isCoff v andalso #kind (#coff p) = P.CoffObject);
      eqStr ("its sections and their sizes", ".text 32; .rdata 236; .bss 1048632; .jit 67108864; .xdata 64; .pdata 24; .debug_line; .debug_abbrev; .debug_info; "
                                             ^ ".debug_line; .debug_abbrev; .debug_info; .debug_frame; .debug_frame; .debug_frame",
             fn () => String.concatWith "; " (List.map (fn s : P.section => #name s ^ (if String.isPrefix ".debug" (#name s) then "" else " " ^ Int.toString (#sizeOfRawData s))) (#sections p)));
      eqInt ("the JIT's region on its own pages", 4096, fn () => P.sectionAlign (#characteristics (section ".jit")));
      eqStr ("the slots' references", "3 4 .bss; 9 4 .bss", fn () => shown (relocations ".text"));
      eqStr ("less the slots' base, from the field's end", "0 12", fn () => Int.toString (i32 (".text", 3)) ^ " " ^ Int.toString (i32 (".text", 9)));
      eqStr ("the description's places", "16 4 .text; 24 4 .bss; 32 4 .jit", fn () => shown (relocations ".rdata"));
      Expect.that ("each from its own word", List.all (fn at => i32 (".rdata", at) = 4) [16, 24, 32] andalso i32 (".rdata", 0) = 80);
      eqStr ("an unwind entry for the functions, but the stub, and one for the region",
             "0 3 .text; 4 3 .text; 8 3 .xdata; 12 3 .jit; 16 3 .jit; 20 3 .xdata", fn () => shown (relocations ".pdata"));
      eqStr ("their beginnings and ends", "0 8 0 67108864",
             fn () => String.concatWith " " (List.map (fn at => Int.toString (i32 (".pdata", at))) [0, 4, 12, 16]));
      eqStr ("the frame: no prologue of its own, ten registers of 128 bits, the room, eight registers", "1 0 30 0",
             fn () => String.concatWith " " (List.map (fn i => Int.toString (Word8.toInt (Word8Vector.sub (data ".xdata", i)))) [0, 1, 2, 3]));
      eqStr ("the symbols", "rune_program 2 2 0; f#0.entry 1 3 0; f#0 1 3 1; stub 1 3 8; again 1 3 12; __morestack 1 3 16; rune_jit 4 3 0",
             fn () => String.concatWith "; " (List.mapPartial (fn s : P.symbol =>
                        if #storageClass s = 103 orelse Word8Vector.length (#aux s) > 0 then NONE
                        else SOME (#name s ^ " " ^ Int.toString (#sectionNumber s) ^ " " ^ Int.toString (#storageClass s) ^ " "
                                   ^ Int.toString (Word32.toInt (#value s)))) (#symbols p)));
      Expect.that ("the debug sections' addresses of 64 bits, their places in each other of 32",
                   List.exists (fn (_, t, n) => t = 1 andalso n = ".text") (relocations ".debug_line")
                   andalso List.exists (fn (_, t, n) => t = 11 andalso n = ".debug_abbrev") (relocations ".debug_info")
                   andalso List.exists (fn (_, t, n) => t = 11 andalso n = ".debug_line") (relocations ".debug_info"));
      Expect.raises ("a function that moves the stack's pointer", fn Fail _ => true | _ => false, fn () => makeOf pieces)
    end

  val tests =
    Test.describe "native/object"
      [Test.it "sections" testSections, Test.it "description" testDescription, Test.it "relocations" testRelocations,
       Test.it "symbols" testSymbols, Test.it "tables" testTables, Test.it "frames" testFrames, Test.it "debug" testDebug, Test.it "walk" testWalk,
       Test.it "aarch64" testAArch64, Test.it "windows" testWindows, Test.it "refusals" testRefusals]
end

structure NativeObjectMain = Main (struct val name = "native/object" val tests = NativeObjectTests.tests end)
val () = NativeObjectMain.main ()
