(* libraries: test/unit binary unicode digest x64 aarch64 binfmt native *)
(* Unit tests of lib/native's NativeObject (docs/plans/performance/
   ir-and-optimization.md, M15 and M17): the object an image and its
   program make, read back by BinfmtElf -- its sections, the symbol the
   runtime reads and the description it points at, and the relocations of
   the code's slots and of the description's places; its functions'
   symbols, frames and debug sections, by BinfmtDwarf -- and its refusals.
   For Windows the same in COFF, read back by BinfmtPe, with the unwind
   entry of its code. Linked and run, it is the oracle exe's (tests/runner/oracles.sml), and
   read by other tools NativeChecks.exeDebug's (tests/runner/nativechecks.sml). *)
structure NativeObjectTests =
struct
  structure E = BinfmtElf
  structure P = BinfmtPe

  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val eqInt = Expect.equal (op =, Int.toString)
  val eqStr = Expect.equal (op =, fn s => s)
  fun int k = IntInf.toInt k

  (* code of 16 bytes, then two slots: a reference to the first at 3
     (its addend -4 added), to the second at 9 *)
  val image : NativeImage.image =
    {layoutKey = 7, programHash = 0, programSize = 0, nprog = 1,
     funcs = [{id = 0, start = 0, size = 16, regEntry = 0, frame = 1, need = 33, landings = []}],
     code = Word8Vector.tabulate (32, fn i => if i < 16 then 0wx90 else 0w0),
     helpers = [(16, "grow")], reals = [(24, 0)], flags = 0}
  val program = bytes [1, 2, 3, 4, 5]
  (* a function of the first eight bytes, which every call enters at its
     second or passes there, and which has 16 bytes on the stack from its
     third byte to its fifth, and a stub *)
  val pieces : NativeObject.piece list =
    [{name = "f#0", start = 0, entry = 1, size = 8, stack = NativeObject.Entered [(2, 16), (5, 0)]},
     {name = "stub", start = 8, entry = 0, size = 7, stack = NativeObject.Called}]
  val source : NativeObject.source =
    {unit = "m.sml", directory = "/work", files = ["m.sml", "lib/list.sml"],
     lines = [{at = 0, file = 1, line = 3, column = 5}, {at = 4, file = 2, line = 40, column = 1}, {at = 8, file = 1, line = 0, column = 0}]}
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
     eqInt (".text holds the code up to its slots", 16, fn () => int (#size (section ".text")));
     eqInt (".bss holds the slots", 16, fn () => int (#size (section ".bss")));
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
      Expect.that ("the bytecode there", Word8VectorSlice.vector (Word8VectorSlice.slice (ro, 80, SOME 5)) = program);
      eqInt ("its size", 5, fn () => u64 (ro, 40));
      eqInt ("the table, at 96, from its word at 8", 88, fn () => u64 (ro, 8));
      Expect.that ("the table: the image's file but its code",
                   let val file = NativeImage.encode image
                   in Word8VectorSlice.vector (Word8VectorSlice.slice (ro, 96, SOME (u64 (ro, 48))))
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
                                 else if #shndx sym = #index (sectionOf (e, ".bss.rune.jit")) then 0x100000 else 0
                      val v = IntInf.+ (IntInf.fromInt base, #addend r)
                      val at = int (#offset r)
                    in
                      case #rawType r of
                        1 => put (at, 8, v)
                      | 2 => put (at, 4, IntInf.- (v, IntInf.fromInt (vaddr + at)))
                      | 261 => put (at, 4, IntInf.- (v, IntInf.fromInt (vaddr + at)))   (* R_AARCH64_PREL32 *)
                      | 10 => put (at, 4, v)
                      | k => raise Fail ("relocation " ^ Int.toString k ^ " in " ^ #name s)
                    end) (#relocations e);
      Word8Array.vector a
    end
  val order = Binary.LittleEndian

  fun testSymbols () =
    eqStr ("a local function symbol for each piece, after its file's, by its section",
           "m.sml file; f#0 .text 0 8; stub .text 8 7",
           fn () => String.concatWith "; " (List.mapPartial (fn (s : E.symbol) =>
                      case (#bind s, #symType s) of
                        (E.StbLocal, E.SttFile) => SOME (#name s ^ " file")
                      | (E.StbLocal, E.SttFunc) => SOME (#name s ^ (if #shndx s = #index (section ".text") then " .text " else " ? ")
                                                         ^ Int.toString (int (#value s)) ^ " " ^ Int.toString (int (#size s)))
                      | _ => NONE) (#symbols (elf ()))))

  (* where the frames of an object say a caller's is, at a place of the code *)
  fun rowsOf e =
    let
      val {cies, fdes} = BinfmtDwarf.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = 0x2000} (linkedIn (e, ".eh_frame"))
      fun row pc =
        case List.find (fn (f : BinfmtDwarf.fde) => IntInf.<= (#pcBegin f, pc) andalso IntInf.< (pc, IntInf.+ (#pcBegin f, #pcRange f))) fdes of
          NONE => "none"
        | SOME f =>
            let val cie = valOf (List.find (fn (c : BinfmtDwarf.cie) => #offset c = #cieOffset f) cies)
                val {cfaReg, cfaOffset, savedRegs, ...} = BinfmtDwarf.evaluateUnwind (cie, f, pc)
            in Int.toString cfaReg ^ "+" ^ Int.toString cfaOffset ^ " " ^ Int.toString (List.length savedRegs) end
    in (fdes, row) end
  (* the frames: 64 bytes and what the code has on the stack; a stub's own *)
  fun testFrames () =
    let val (fdes, row) = rowsOf (elf ())
    in
      eqStr ("where the caller's frame is, from rsp, and how many registers are kept there",
             "7+64 7; 7+64 7; 7+80 7; 7+80 7; 7+64 7; 7+8 1; 7+8 1; none",
             fn () => String.concatWith "; " (List.map (fn k => row (IntInf.fromInt (0x1000 + k))) [0, 1, 2, 4, 5, 8, 14, 15]));
      eqStr ("the entries: what comes before every call's way in, the function from there, the stub", "0 1; 1 7; 8 7", fn () =>
             String.concatWith "; " (List.map (fn (f : BinfmtDwarf.fde) => IntInf.toString (IntInf.- (#pcBegin f, 0x1000)) ^ " " ^ IntInf.toString (#pcRange f)) fdes));
      (* the JIT's region, of a section of its own *)
      eqStr ("the region's: all of it", "1048576 67108864", fn () =>
             let
               val e = elf ()
               val s = List.last (List.filter (fn (s : E.section) => #name s = ".eh_frame") (#sections e))
             in
               String.concatWith "; " (List.map (fn (f : BinfmtDwarf.fde) => IntInf.toString (#pcBegin f) ^ " " ^ IntInf.toString (#pcRange f))
                                                (#fdes (BinfmtDwarf.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = 0x2000} (linkedOf (e, s)))))
             end)
    end

  fun testDebug () =
    let
      val none = E.parse BinfmtLimits.defaults (makeOf (16, [], pieces, NONE))
    in
      eqStr ("the lines", "4096 m.sml 3 5; 4100 lib/list.sml 40 1; 4104 m.sml 0 0; 4112 end", fn () =>
             String.concatWith "; " (List.concat (List.map (fn (p : BinfmtDwarf.line_program) =>
               List.map (fn (r : BinfmtDwarf.line_row) =>
                           IntInf.toString (#address r) ^ (if #endSequence r then " end" else " " ^ #file r ^ " " ^ Int.toString (#line r)
                                                                                              ^ " " ^ Int.toString (#column r))) (#rows p))
               (BinfmtDwarf.decodeLineProgram {order = order, addressSize = 8} (linked ".debug_line")))));
      eqStr ("the unit and its functions", "Rune m.sml /work 4096 4112: f#0 4097 4104, stub 4104 4111", fn () =>
             String.concatWith "; " (List.map (fn (u : BinfmtDwarf.compile_unit) =>
               String.concatWith " " [#producer u, #name u, #compDir u, IntInf.toString (#lowPc u), IntInf.toString (#highPc u)] ^ ": "
               ^ String.concatWith ", " (List.map (fn {name, lowPc, highPc} => name ^ " " ^ IntInf.toString lowPc ^ " " ^ IntInf.toString highPc)
                                                  (#subprograms u)))
               (BinfmtDwarf.decodeCompileUnits {order = order, debugInfo = linked ".debug_info", debugAbbrev = #data (section ".debug_abbrev"),
                                                debugStr = Word8Vector.fromList []})));
      Expect.that ("without a source no debug section, and the frames still",
                   List.all (fn n => not (isSome (E.findSection (n, none)))) [".debug_line", ".debug_info", ".debug_abbrev"]
                   andalso isSome (E.findSection (".eh_frame", none)))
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
      eqStr ("the lines' address and the unit's", "257", fn () => of' ".debug_line");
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
      refused ("a function in the slots", fn () => makeOf (16, [], [{name = "g", start = 8, entry = 0, size = 9, stack = NativeObject.Called}], NONE))
    end

  (* the object for Windows: COFF's addends are in the fields, and count
     from the field's end *)
  fun testWindows () =
    let
      val still = List.map (fn {name, start, entry, size, stack} : NativeObject.piece =>
                              {name = name, start = start, entry = entry, size = size,
                               stack = case stack of NativeObject.Entered _ => NativeObject.Entered [] | s => s}) pieces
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
      eqStr ("its sections and their sizes", ".text 16; .rdata 188; .bss 16; .jit 67108864; .xdata 64; .pdata 24; .debug_line; .debug_abbrev; .debug_info",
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
      eqStr ("the symbols", "rune_program 2 2 0; f#0 1 3 0; stub 1 3 8",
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
       Test.it "symbols" testSymbols, Test.it "frames" testFrames, Test.it "debug" testDebug,
       Test.it "aarch64" testAArch64, Test.it "windows" testWindows, Test.it "refusals" testRefusals]
end

structure NativeObjectMain = Main (struct val name = "native/object" val tests = NativeObjectTests.tests end)
val () = NativeObjectMain.main ()
