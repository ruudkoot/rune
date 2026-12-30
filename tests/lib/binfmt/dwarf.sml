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
    | address (_, D.InFrames k) = I k

  (* rows by special opcodes, and past each of their bounds: the line back
     past 5 and on past 8, the address on past 17, 34 and a LEB128's
     byte, a file's change, no line *)
  val rows = [{at = 2, file = 1, line = 10, column = 3}, {at = 5, file = 1, line = 5, column = 3}, {at = 22, file = 1, line = 13, column = 9},
              {at = 39, file = 2, line = 200, column = 1}, {at = 73, file = 2, line = 0, column = 0}, {at = 74, file = 1, line = 7, column = 300},
              {at = 20000, file = 1, line = 7, column = 1}]
  fun linesOf (rows, begins) =
    D.objectLines {order = order, addressSize = 8, directories = ["lib"], files = [("a.sml", 0), ("b.sml", 1)], rows = rows, begins = begins, size = 20005}
  fun lines rows = linesOf (rows, [])
  fun row (r : D.line_row) =
    String.concatWith " " ([Int.toString (IntInf.toInt (#address r) - base)] @ (if #endSequence r then ["end"]
      else [#file r, Int.toString (#line r), Int.toString (#column r)]))

  fun testLines () =
    let
      val section = lines rows
      val bytes = filled (section, fn _ => 8, address)
      fun rowsOf bytes = String.concatWith "; " (List.concat (List.map (fn (p : D.line_program) => List.map row (#rows p))
                                                                       (D.decodeLineProgram {order = order, addressSize = 8} bytes)))
      (* two rows at places where functions begin, and a place that has no row *)
      val marked = filled (linesOf (rows, [2, 30, 74]), fn _ => 8, address)
      (* DW_LNS_set_prologue_end and the special opcode that moves neither the address nor the line *)
      fun marks v = List.length (List.filter (fn i => Word8Vector.sub (v, i) = 0wx0A andalso Word8Vector.sub (v, i + 1) = 0wx12)
                                             (List.tabulate (Word8Vector.length v - 1, fn i => i)))
    in
      eqStr ("one place, the first row's address", "2", fn () =>
             String.concatWith " " (List.map (fn (_, D.InCode k) => Int.toString k | _ => "?") (#places section)));
      eqStr ("the rows read back",
             "2 a.sml 10 3; 5 a.sml 5 3; 22 a.sml 13 9; 39 lib/b.sml 200 1; 73 lib/b.sml 0 0; 74 a.sml 7 300; 20000 a.sml 7 1; 20005 end",
             fn () => rowsOf bytes);
      eqStr ("twice where a function begins",
             "2 a.sml 10 3; 2 a.sml 10 3; 5 a.sml 5 3; 22 a.sml 13 9; 39 lib/b.sml 200 1; 73 lib/b.sml 0 0; 74 a.sml 7 300; 74 a.sml 7 300; 20000 a.sml 7 1; 20005 end",
             fn () => rowsOf marked);
      eqStr ("the second as its prologue's end", "2, of 0", fn () => Int.toString (marks marked) ^ ", of " ^ Int.toString (marks bytes));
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
             String.concatWith " " (List.map (fn (_, D.InCode k) => Int.toString k | (_, D.InLines) => "lines" | (_, D.InAbbrevs) => "abbrevs"
                                               | (_, D.InFrames _) => "frames")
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

  (* .debug_frame's: the CIEs by their offsets, addresses of 8 bytes, and
     rules that are expressions, read back *)
  fun testDebugFrames () =
    let
      val at8 = D.expression [D.OpRegister (14, ~8), D.OpDeref]
      val section =
        D.objectDebugFrames {returnAddress = 16,
                             rules = [[D.CfaDefCfa (7, 8), D.CfaOffset (16, ~8)],
                                      [D.CfaDefCfaExpression at8, D.CfaExpression (16, at8), D.CfaValExpression (40, at8), D.CfaUndefined 3]],
                             functions = [{rule = 1, start = 0, size = 16, ops = [D.CfaAdvanceLoc 4, D.CfaDefCfa (7, 24)]},
                                          {rule = 0, start = 16, size = 100000, ops = []}]}
      val bytes = filled (section, fn D.InCode _ => 8 | _ => 4, fn (_, D.InCode k) => I (base + k) | (_, D.InFrames k) => I k | _ => I 0)
      val {cies, fdes} = D.decodeDebugFrame {order = order, addressSize = 8} bytes
      fun cieOf (f : D.fde) = valOf (List.find (fn (c : D.cie) => #offset c = #cieOffset f) cies)
      fun row (k, pc) = let val f = List.nth (fdes, k) val r = D.evaluateUnwind (cieOf f, f, I (base + pc))
                        in Int.toString (#cfaReg r) ^ "+" ^ Int.toString (#cfaOffset r) ^ " " ^ Int.toString (List.length (#savedRegs r)) end
    in
      eqStr ("the places: each entry's CIE, then its address", "frames 24 code 0 frames 0 code 16", fn () =>
             String.concatWith " " (List.map (fn (_, D.InCode k) => "code " ^ Int.toString k | (_, D.InFrames k) => "frames " ^ Int.toString k | _ => "?")
                                             (#places section)));
      eqStr ("their ranges and CIEs", "0 16 1; 16 100000 0", fn () =>
             String.concatWith "; " (List.map (fn (f : D.fde) =>
               Int.toString (IntInf.toInt (#pcBegin f) - base) ^ " " ^ IntInf.toString (#pcRange f) ^ " "
               ^ (if #offset (cieOf f) = 0 then "0" else "1")) fdes));
      Expect.that ("the rules that are expressions",
                   List.take (#initialOps (List.nth (cies, 1)), 4)
                   = [D.CfaDefCfaExpression at8, D.CfaExpression (16, at8), D.CfaValExpression (40, at8), D.CfaUndefined 3]);
      eqStr ("no CFA of an expression is evaluated", "~1+0 0; 7+24 0; 7+8 1", fn () => String.concatWith "; " [row (0, 3), row (0, 4), row (1, 20)])
    end

  fun testExpressions () =
    let
      fun hex ops = String.concatWith " " (List.map (fn w => StringCvt.padLeft #"0" 2 (Word8.toString w)) (Word8Vector.foldr op:: [] (D.expression ops)))
    in
      eqStr ("numbers, by their size", "30 4F 08 20 08 FF 11 80 02 11 7F", fn () =>
             hex [D.OpConst 0, D.OpConst 31, D.OpConst 32, D.OpConst 255, D.OpConst 256, D.OpConst ~1]);
      eqStr ("registers, past the 32nd by their number", "77 08 8F 78 92 20 00", fn () => hex [D.OpRegister (7, 8), D.OpRegister (31, ~8), D.OpRegister (32, 0)]);
      eqStr ("the rest", "23 90 01 06 94 04 12 13 16 1A 1C 1E 1F 22 24 25 26 29 2E", fn () =>
             hex [D.OpPlusConst 144, D.OpPlusConst 0, D.OpDeref, D.OpDerefSize 4, D.OpDup, D.OpDrop, D.OpSwap, D.OpAnd, D.OpMinus, D.OpMul, D.OpNeg,
                  D.OpPlus, D.OpShl, D.OpShr, D.OpShra, D.OpEq, D.OpNe]);
      (* bra past the second and the jump over the first; then after both, and at the end nop *)
      eqStr ("a choice", "28 05 00 08 40 2F 01 00 31 12", fn () => hex [D.OpChoose ([D.OpConst 1], [D.OpConst 64]), D.OpDup]);
      eqStr ("a choice at the end, in one", "28 03 00 2F 07 00 28 03 00 2F 01 00 31 96", fn () => hex [D.OpChoose ([D.OpChoose ([D.OpConst 1], [])], [])])
    end

  fun testRefusals () =
    let fun refused (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
    in
      refused ("rows not by address", fn () => lines [{at = 5, file = 1, line = 1, column = 1}, {at = 4, file = 1, line = 1, column = 1}]);
      refused ("a row past the code", fn () => lines [{at = 20006, file = 1, line = 1, column = 1}]);
      refused ("frames of no rule", fn () => D.objectFrames {returnAddress = 16, rules = [[]], functions = [{rule = 1, start = 0, size = 1, ops = []}]});
      refused ("frames of no rule in .debug_frame", fn () =>
               D.objectDebugFrames {returnAddress = 16, rules = [[]], functions = [{rule = ~1, start = 0, size = 1, ops = []}]});
      refused ("a choice too long for its jump", fn () => D.expression [D.OpChoose (List.tabulate (32768, fn _ => D.OpDup), [])]);
      refused ("a negative number added without a sign", fn () => D.expression [D.OpPlusConst ~1]);
      refused ("an advance backwards", fn () => D.objectFrames {returnAddress = 16, rules = [[]], functions = [{rule = 0, start = 0, size = 9, ops = [D.CfaAdvanceLoc ~1]}]});
      refused ("negative OpRegister rejected", fn () => D.expression [D.OpRegister (~1, 0)]);
      refused ("zero OpDerefSize rejected", fn () => D.expression [D.OpDerefSize 0]);
      refused ("encodeEhFrameX64 > 2 GiB pcBegin rejected", fn () =>
               D.encodeEhFrameX64 {sectionVaddr = I 0, fdes = [{pcBegin = IntInf.pow (I 2, 34), pcRange = I 16, ops = []}]})
    end

  fun testLookupEndSequence () =
    let
      val section = lines rows
      val bytes = filled (section, fn _ => 8, address)
      val progs = D.decodeLineProgram {order = order, addressSize = 8} bytes
      (* Two sequences with a gap: [0x1000..0x1010) and [0x2000..0x2010) *)
      val s1 = D.encodeLineProgramV4 {
        order = order, addressSize = 8, directories = [], files = [("f1.sml", 0)],
        rows = [{address = I 0x1000, fileIndex = 1, line = 10, column = 1, isStmt = true}],
        endAddress = I 0x1010
      }
      val s2 = D.encodeLineProgramV4 {
        order = order, addressSize = 8, directories = [], files = [("f2.sml", 0)],
        rows = [{address = I 0x2000, fileIndex = 1, line = 20, column = 1, isStmt = true}],
        endAddress = I 0x2010
      }
      val twoProgs = D.decodeLineProgram {order = order, addressSize = 8} (Word8Vector.concat [s1, s2])
    in
      Expect.that ("address at endSequence returns NONE",
                   D.lookupAddress (progs, I (base + 20005)) = NONE);
      Expect.that ("address past endSequence returns NONE",
                   D.lookupAddress (progs, I (base + 50000)) = NONE);
      Expect.that ("address before first row returns NONE",
                   D.lookupAddress (progs, I (base + 1)) = NONE);
      Expect.that ("gap between two sequences returns NONE",
                   D.lookupAddress (twoProgs, I 0x1500) = NONE);
      Expect.that ("addresses inside each sequence resolve accurately",
                   Option.map #line (D.lookupAddress (twoProgs, I 0x1008)) = SOME 10
                   andalso Option.map #line (D.lookupAddress (twoProgs, I 0x2008)) = SOME 20)
    end

  fun testDwarfFixes () =
    let
      fun bytesOf l = Word8Vector.fromList (List.map Word8.fromInt l)
      (* 1. DW_AT_high_pc (constant offset form 6) BEFORE DW_AT_low_pc (addr form 1) *)
      val abbrev1 = bytesOf [1, 0x11, 0, 0x12, 6, 0x11, 1, 0, 0, 0]
      val info1 = bytesOf [20, 0, 0, 0, 4, 0, 0, 0, 0, 0, 8, 1, 32, 0, 0, 0, 0, 16, 64, 0, 0, 0, 0, 0]
      val cu1 = hd (D.decodeCompileUnits {order = order, debugInfo = info1, debugAbbrev = abbrev1, debugStr = bytesOf []})

      (* 2. DWARF v5 CU with DW_FORM_implicit_const (33) *)
      val abbrev5 = bytesOf [1, 0x11, 0, 3, 8, 17, 1, 18, 33, 48, 0, 0, 0]
      val info5 = bytesOf [24, 0, 0, 0, 5, 0, 1, 8, 0, 0, 0, 0, 1, 118, 53, 46, 115, 109, 108, 0, 0, 0, 80, 0, 0, 0, 0, 0]
      val cu5 = hd (D.decodeCompileUnits {order = order, debugInfo = info5, debugAbbrev = abbrev5, debugStr = bytesOf []})

      (* 3. DWARF v5 .debug_line with directory_index resolution *)
      val line5 =
        let
          val hdr = ByteBuf.new 64
          val () = (
            List.app (fn x => ByteBuf.pushIntByte (hdr, x))
              [1, 1, 1, 0xFB, 14, 13, 0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1,
               1, 1, 8, 1];
            ByteBuf.pushString (hdr, "src\000");
            List.app (fn x => ByteBuf.pushIntByte (hdr, x)) [2, 1, 8, 2, 11, 1];
            ByteBuf.pushString (hdr, "main.sml\000");
            ByteBuf.pushIntByte (hdr, 0)
          )
          val prog = ByteBuf.new 32
          val () = (
            List.app (fn x => ByteBuf.pushIntByte (prog, x)) [0, 9, 2];
            ByteBuf.pushU64LE (prog, I 0x401000);
            List.app (fn x => ByteBuf.pushIntByte (prog, x)) [4, 0, 1, 2, 4, 0, 1, 1]
          )
          val hdrV = ByteBuf.toVector hdr
          val progV = ByteBuf.toVector prog
          val bodyLen = 2 + 1 + 1 + 4 + Word8Vector.length hdrV + Word8Vector.length progV
          val out = ByteBuf.new (4 + bodyLen)
        in
          ByteBuf.pushU32LE (out, Word32.fromInt bodyLen);
          ByteBuf.pushU16LE (out, 5);
          ByteBuf.pushIntByte (out, 8);
          ByteBuf.pushIntByte (out, 0);
          ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length hdrV));
          ByteBuf.pushBytes (out, hdrV);
          ByteBuf.pushBytes (out, progV);
          ByteBuf.toVector out
        end
      val progs5 = D.decodeLineProgram {order = order, addressSize = 8} line5
      val hit5 = D.lookupAddress (progs5, I 0x401002)

      (* 4. Big-endian .eh_frame with "zRL" augmentation (R before L) and BE DW_CFA_advance_loc2 *)
      val ehBe =
        let
          val cieB = ByteBuf.new 24
          val () = (
            ByteBuf.pushU32BE (cieB, 0w0); ByteBuf.pushIntByte (cieB, 1);
            ByteBuf.pushString (cieB, "zRL\000");
            List.app (fn x => ByteBuf.pushIntByte (cieB, x)) [1, 0x78, 16, 2, 0x1B, 0xFF, 0x0C, 7, 8];
            while (4 + ByteBuf.length cieB) mod 4 <> 0 do ByteBuf.pushIntByte (cieB, 0)
          )
          val cieV = ByteBuf.toVector cieB
          val fdeOff = 4 + Word8Vector.length cieV
          val fdeB = ByteBuf.new 24
          val pcRel = 0x1000 - (0x2000 + fdeOff + 8)
          val pcRelW = Word32.fromLargeInt (IntInf.mod (I pcRel, IntInf.pow (I 2, 32)))
          val () = (
            ByteBuf.pushU32BE (fdeB, Word32.fromInt (fdeOff + 4));
            ByteBuf.pushU32BE (fdeB, pcRelW);
            ByteBuf.pushU32BE (fdeB, 0wx200);
            List.app (fn x => ByteBuf.pushIntByte (fdeB, x)) [0, 0x03, 0x01, 0x20, 0x0E, 32];
            while (4 + ByteBuf.length fdeB) mod 4 <> 0 do ByteBuf.pushIntByte (fdeB, 0)
          )
          val fdeV = ByteBuf.toVector fdeB
          val out = ByteBuf.new 64
        in
          ByteBuf.pushU32BE (out, Word32.fromInt (Word8Vector.length cieV)); ByteBuf.pushBytes (out, cieV);
          ByteBuf.pushU32BE (out, Word32.fromInt (Word8Vector.length fdeV)); ByteBuf.pushBytes (out, fdeV);
          ByteBuf.pushU32BE (out, 0w0);
          ByteBuf.toVector out
        end
      val beFrames = D.decodeEhFrame {order = Binary.BigEndian, addressSize = 8, sectionVaddr = I 0x2000} ehBe
      val beCie = hd (#cies beFrames)
      val beFde = hd (#fdes beFrames)
      val beUwBefore = D.evaluateUnwind (beCie, beFde, I (0x1000 + 287))
      val beUwAt = D.evaluateUnwind (beCie, beFde, I (0x1000 + 288))

      (* 5. CfaRestore restores CIE initial rule, plus extended reg 70 and positive offset via DW_CFA_offset_extended_sf *)
      val ehExt = D.encodeEhFrameX64 {
        sectionVaddr = I 0x402000,
        fdes = [{pcBegin = I 0x401000, pcRange = I 32,
                 ops = [D.CfaOffset (70, ~16), D.CfaOffset (6, 16), D.CfaOffset (16, ~24),
                        D.CfaAdvanceLoc 4, D.CfaRestore 16, D.CfaRestore 70]}]
      }
      val extFrames = D.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = I 0x402000} ehExt
      val extCie = hd (#cies extFrames)
      val extFde = hd (#fdes extFrames)
      val extBefore = D.evaluateUnwind (extCie, extFde, I 0x401002)
      val extAfter = D.evaluateUnwind (extCie, extFde, I 0x401004)
    in
      Expect.that ("DW_AT_high_pc before DW_AT_low_pc resolves to lowPc + offset",
                   #lowPc cu1 = I 0x401000 andalso #highPc cu1 = I 0x401020);
      Expect.that ("DWARF v5 DW_FORM_implicit_const resolves name, lowPc, highPc",
                   #version cu5 = 5 andalso #name cu5 = "v5.sml"
                   andalso #lowPc cu5 = I 0x500000 andalso #highPc cu5 = I 0x500030);
      Expect.that ("DWARF v5 .debug_line resolves directory_index path",
                   Option.map #file hit5 = SOME "src/main.sml");
      Expect.that ("Big-endian .eh_frame zRL augmentation and BE DW_CFA_advance_loc2",
                   #fdeEncoding beCie = 0x1B andalso #pcBegin beFde = I 0x1000
                   andalso #cfaOffset beUwBefore = 8 andalso #cfaOffset beUwAt = 32);
      Expect.that ("extended reg 70 and positive CfaOffset (6, +16) roundtrip",
                   List.exists (fn (r, o1) => r = 70 andalso o1 = ~16) (#savedRegs extBefore)
                   andalso List.exists (fn (r, o1) => r = 6 andalso o1 = 16) (#savedRegs extBefore)
                   andalso List.exists (fn (r, o1) => r = 16 andalso o1 = ~24) (#savedRegs extBefore));
      Expect.that ("CfaRestore 16 restores CIE initial (16, ~8) and CfaRestore 70 removes reg 70",
                   List.exists (fn (r, o1) => r = 16 andalso o1 = ~8) (#savedRegs extAfter)
                   andalso not (List.exists (fn (r, _) => r = 70) (#savedRegs extAfter)))
    end

  fun testUntrustedDwarf () =
    let
      fun bytesOf l = Word8Vector.fromList (List.map Word8.fromInt l)
      fun noCrash (what, f) =
        Expect.that (what, (ignore (f ()); true) handle BinfmtError.Error _ => true)
      (* Truncated v4 (14B) and v5 (17B) .debug_line *)
      val truncLine4 = bytesOf [10, 0, 0, 0, 4, 0, 0, 0, 0, 0, 1, 1, 1, 0]
      val truncLine5 = bytesOf [13, 0, 0, 0, 5, 0, 8, 0, 0, 0, 0, 0, 1, 1, 1, 0, 1]
      (* .debug_line with 0-length extended op [0, 0] followed by truncated DW_LNE_set_address [0, 1, 2],
         and a unit ending on a truncated 1-byte DW_LNS_fixed_advance_pc [9] *)
      val badLineOps = bytesOf [25, 0, 0, 0, 4, 0, 8, 0, 0, 0, 1, 1, 1, 0xFB, 14, 1, 0, 0, 0, 0, 0, 1, 2, 9, 0, 0, 0, 0, 0]
      val truncFixedAdv = bytesOf [15, 0, 0, 0, 4, 0, 8, 0, 0, 0, 1, 1, 1, 0xFB, 14, 13, 0, 0, 9]
      (* Huge 10-byte ULEB128 in DW_LNS_advance_line (3) and DW_LNS_set_file (4) *)
      val hugeLebLine = bytesOf [28, 0, 0, 0, 4, 0, 8, 0, 0, 0, 1, 1, 1, 0xFB, 14, 13, 0, 0, 3,
                                 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01, 1, 0, 0]
      (* Truncated DWARF v5 .debug_info (11B) and truncated .debug_abbrev (no has_children byte) *)
      val truncInfo5 = bytesOf [20, 0, 0, 0, 5, 0, 1, 8, 0, 0, 0]
      val truncAbbrev = bytesOf [1, 0x11]
      (* Truncated .eh_frame CIE and truncated DW_CFA_advance_loc4 *)
      val truncEh = bytesOf [5, 0, 0, 0, 0, 0, 0, 0, 1]
      val truncCfi = bytesOf [12, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0x78, 16, 0x04, 1, 2]
    in
      noCrash ("truncated v4 .debug_line does not crash", fn () => D.decodeLineProgram {order = order, addressSize = 8} truncLine4);
      noCrash ("truncated v5 .debug_line does not crash", fn () => D.decodeLineProgram {order = order, addressSize = 8} truncLine5);
      noCrash ("malformed extended/fixed_advance_pc .debug_line ops do not crash", fn () => D.decodeLineProgram {order = order, addressSize = 8} badLineOps);
      noCrash ("truncated DW_LNS_fixed_advance_pc at EOF does not crash", fn () => D.decodeLineProgram {order = order, addressSize = 8} truncFixedAdv);
      noCrash ("huge 10-byte LEB128 in .debug_line does not overflow", fn () => D.decodeLineProgram {order = order, addressSize = 8} hugeLebLine);
      noCrash ("truncated v5 .debug_info does not crash", fn () => D.decodeCompileUnits {order = order, debugInfo = truncInfo5, debugAbbrev = truncAbbrev, debugStr = bytesOf []});
      noCrash ("truncated .eh_frame CIE does not crash", fn () => D.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = I 0} truncEh);
      noCrash ("truncated DW_CFA_advance_loc4 does not crash", fn () => D.decodeEhFrame {order = order, addressSize = 8, sectionVaddr = I 0} truncCfi)
    end

  val tests =
    Test.describe "binfmt/dwarf"
      [Test.it "lines" testLines, Test.it "unit" testUnit, Test.it "frames" testFrames, Test.it "debug frames" testDebugFrames,
       Test.it "expressions" testExpressions, Test.it "refusals" testRefusals,
       Test.it "lookup-end-sequence" testLookupEndSequence, Test.it "dwarf-fixes" testDwarfFixes,
       Test.it "untrusted-dwarf" testUntrustedDwarf]
end

structure BinfmtDwarfMain = Main (struct val name = "binfmt/dwarf" val tests = BinfmtDwarfTests.tests end)
val () = BinfmtDwarfMain.main ()
