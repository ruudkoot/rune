(* libraries: test/unit binary unicode digest binfmt *)
(* The part of BinfmtDwarf the native back end links, on every host
   (docs/plans/performance/ir-and-optimization.md, M17, R40-R42): the debug
   sections of a relocatable object, read back once the places they leave
   to a linker are filled in; the forms of a row and of an advance; and
   their refusals. What other tools make of them is NativeChecks.exeDebug's
   (tests/runner/nativechecks.sml). *)
structure BinfmtDwarfTests =
struct
  structure D = BinfmtDwarf
  val I = IntInf.fromInt
  val order = Binary.LittleEndian
  val eqStr = Expect.equal (op =, fn s => s)
  val eqInt = Expect.equal (op =, Int.toString)

  (* a section with its places filled: n bytes, little-endian, of what each is said to be *)
  fun filled ({bytes, places} : D.object_section, size, value) =
    let
      val a = Word8Array.array (Word8Vector.length bytes, 0w0)
      val () = Word8Array.copyVec {src = bytes, dst = a, di = 0}
      fun put (at, n, v) = if n = 0 then ()
                           else (Word8Array.update (a, at, Word8.fromInt (IntInf.toInt (IntInf.mod (v, I 256))));
                                 put (at + 1, n - 1, IntInf.div (v, I 256)))
      val clear = List.all (fn (at, p) => List.all (fn k => Word8Vector.sub (bytes, at + k) = 0w0) (List.tabulate (size p, fn k => k))) places
      val () = List.app (fn (at, p) => put (at, size p, value (at, p))) places
    in Expect.that ("zeros where a place is left", clear); Word8Array.vector a end

  val base = 0x401000
  fun address (_, D.InCode k) = I (base + k)
    | address (_, D.InLines) = I 0x70
    | address (_, D.InAbbrevs) = I 0

  (* rows by special opcodes, and past each of their bounds: the line back
     past 5 and on past 8, the address on past 17, 34 and a LEB128's
     byte, a file's change, no line *)
  val rows = [{at = 2, file = 1, line = 10, column = 3}, {at = 5, file = 1, line = 5, column = 3}, {at = 22, file = 1, line = 13, column = 9},
              {at = 39, file = 2, line = 200, column = 1}, {at = 73, file = 2, line = 0, column = 0}, {at = 74, file = 1, line = 7, column = 300},
              {at = 20000, file = 1, line = 7, column = 1}]
  fun lines rows = D.objectLines {order = order, addressSize = 8, directories = ["lib"], files = [("a.sml", 0), ("b.sml", 1)], rows = rows, size = 20005}
  fun row (r : D.line_row) =
    String.concatWith " " ([Int.toString (IntInf.toInt (#address r) - base)] @ (if #endSequence r then ["end"]
      else [#file r, Int.toString (#line r), Int.toString (#column r)]))

  fun testLines () =
    let val section = lines rows
        val bytes = filled (section, fn _ => 8, address)
    in
      eqStr ("one place, the first row's address", "2", fn () =>
             String.concatWith " " (List.map (fn (_, D.InCode k) => Int.toString k | _ => "?") (#places section)));
      eqStr ("the rows read back",
             "2 a.sml 10 3; 5 a.sml 5 3; 22 a.sml 13 9; 39 lib/b.sml 200 1; 73 lib/b.sml 0 0; 74 a.sml 7 300; 20000 a.sml 7 1; 20005 end",
             fn () => String.concatWith "; " (List.concat (List.map (fn (p : D.line_program) => List.map row (#rows p))
                                                                   (D.decodeLineProgram {order = order, addressSize = 8} bytes))));
      eqStr ("an address between two rows is the first's", "lib/b.sml", fn () =>
             case D.lookupAddress (D.decodeLineProgram {order = order, addressSize = 8} bytes, I (base + 50)) of
               SOME r => #file r | NONE => "none")
    end

  fun testUnit () =
    let
      val {debugInfo, debugAbbrev} =
        D.objectUnit {order = order, addressSize = 8, producer = "Rune", name = "m.sml", compDir = "/work", size = 0x60,
                      functions = [{name = "f", start = 0, size = 0x21}, {name = "List.go", start = 0x30, size = 0x30}]}
      val bytes = filled (debugInfo, fn D.InCode _ => 8 | _ => 4, address)
    in
      eqStr ("the unit and its functions read back",
             "Rune m.sml /work 4198400 4198496 lines 112: f 4198400 4198433, List.go 4198448 4198496",
             fn () => String.concatWith "; " (List.map (fn (u : D.compile_unit) =>
                 String.concatWith " " [#producer u, #name u, #compDir u, IntInf.toString (#lowPc u), IntInf.toString (#highPc u), "lines",
                                        case #stmtListOffset u of SOME k => IntInf.toString k | NONE => "none"] ^ ": "
                 ^ String.concatWith ", " (List.map (fn {name, lowPc, highPc} => String.concatWith " " [name, IntInf.toString lowPc, IntInf.toString highPc])
                                                    (#subprograms u)))
               (D.decodeCompileUnits {order = order, debugInfo = bytes, debugAbbrev = debugAbbrev, debugStr = Word8Vector.fromList []})));
      eqStr ("the places: the abbreviations, the unit's address, its lines, its functions'", "abbrevs 0 lines 0 48", fn () =>
             String.concatWith " " (List.map (fn (_, D.InCode k) => Int.toString k | (_, D.InLines) => "lines" | (_, D.InAbbrevs) => "abbrevs")
                                             (#places debugInfo)))
    end

  (* the frames of a function whose stack moves far apart, and of one that keeps the first of two rules *)
  val vaddr = 0x500000
  fun testFrames () =
    let
      val section =
        D.objectFrames {returnAddress = 16,
                        rules = [[D.CfaDefCfa (7, 64), D.CfaOffset (16, ~8), D.CfaOffset (6, ~16)], [D.CfaDefCfa (7, 8), D.CfaOffset (16, ~8)]],
                        functions = [{rule = 1, start = 0, size = 16, ops = []},
                                     {rule = 0, start = 16, size = 100000,
                                      ops = [D.CfaAdvanceLoc 63, D.CfaDefCfaOffset 80, D.CfaAdvanceLoc 200, D.CfaDefCfaOffset 64,
                                             D.CfaAdvanceLoc 300, D.CfaDefCfaOffset 72, D.CfaAdvanceLoc 70000, D.CfaDefCfaOffset 64]}]}
      val bytes = filled (section, fn _ => 4, fn (at, D.InCode k) => I (base + k - (vaddr + at)) | _ => I 0)
      val {cies, fdes} = D.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = I vaddr} bytes
      fun cfa (k, pc) =
        let val fde = List.nth (fdes, k)
            val cie = valOf (List.find (fn (c : D.cie) => #offset c = #cieOffset fde) cies)
        in Int.toString (#cfaOffset (D.evaluateUnwind (cie, fde, I (base + pc)))) end
    in
      eqInt ("records of 8 bytes and their multiples: no gap after them", 0, fn () => Word8Vector.length (#bytes section) mod 8);
      eqStr ("their ranges", "0 16; 16 100000", fn () =>
             String.concatWith "; " (List.map (fn (f : D.fde) => Int.toString (IntInf.toInt (#pcBegin f) - base) ^ " " ^ IntInf.toString (#pcRange f)) fdes));
      eqStr ("a rule of its own", "8", fn () => cfa (0, 3));
      eqStr ("the frame before, at and after each change, in one, two and four bytes of advance", "64 64 80 80 64 64 72 72 64", fn () =>
             String.concatWith " " (List.map (fn pc => cfa (1, 16 + pc)) [0, 62, 63, 262, 263, 562, 563, 70562, 70563]))
    end

  fun testRefusals () =
    let fun refused (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
    in
      refused ("rows not by address", fn () => lines [{at = 5, file = 1, line = 1, column = 1}, {at = 4, file = 1, line = 1, column = 1}]);
      refused ("a row past the code", fn () => lines [{at = 20006, file = 1, line = 1, column = 1}]);
      refused ("frames of no rule", fn () => D.objectFrames {returnAddress = 16, rules = [[]], functions = [{rule = 1, start = 0, size = 1, ops = []}]});
      refused ("an advance backwards", fn () => D.objectFrames {returnAddress = 16, rules = [[]], functions = [{rule = 0, start = 0, size = 9, ops = [D.CfaAdvanceLoc ~1]}]})
    end

  val tests =
    Test.describe "binfmt/dwarf"
      [Test.it "lines" testLines, Test.it "unit" testUnit, Test.it "frames" testFrames, Test.it "refusals" testRefusals]
end

structure BinfmtDwarfMain = Main (struct val name = "binfmt/dwarf" val tests = BinfmtDwarfTests.tests end)
val () = BinfmtDwarfMain.main ()
