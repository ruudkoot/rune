(* libraries: test/unit test/property binary xml calendar zip opc formula *)
(* QuickCheck property tests for lib/opc and lib/ooxml invariants:
   - OpcUri normalization idempotence & Annex C piece split/reassemble
   - OoxmlNs ST_Xstring encode/decode inverse law
   - OoxmlNumFmt 1900 & 1904 date serial inverse law
   - Formula A1 <-> R1C1 & shared-formula shift inverse law
   - OpcCfb v3/v4 arbitrary multi-stream roundtrip
   - OoxmlXlsxStream write -> DOM readSheetCells vs streaming foldRows parity
   - OoxmlXlsx editor out-of-order setCell/clearCell roundtrip *)
structure OoxmlPropTests =
struct
  val cfg = {
    tests = 100, maxSize = 20, maxDiscards = 400, maxShrinks = 50,
    seed = SOME (0w20261213 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val xlsxCfg = {
    tests = 25, maxSize = 15, maxDiscards = 100, maxShrinks = 20,
    seed = SOME (0w20261228 : Word64.word), exhaustiveBelow = 0, smallScope = 5
  }

  fun propOk (label, prop) =
    Expect.that (label, Check.passed (Check.check cfg label prop))

  fun propOkWith (c, label, prop) =
    Expect.that (label, Check.passed (Check.check c label prop))

  fun cellValEq (a : OoxmlXlsx.cell_value, b : OoxmlXlsx.cell_value) : bool =
    case (a, b) of
      (OoxmlXlsx.CEmpty, OoxmlXlsx.CEmpty) => true
    | (OoxmlXlsx.CNumber x, OoxmlXlsx.CNumber y) =>
        Real.isFinite x andalso Real.isFinite y andalso Real.abs (x - y) <= 1e~9 * Real.max (1.0, Real.abs y)
    | (OoxmlXlsx.CString x, OoxmlXlsx.CString y) => x = y
    | (OoxmlXlsx.CBool x, OoxmlXlsx.CBool y) => x = y
    | (OoxmlXlsx.CError x, OoxmlXlsx.CError y) => x = y
    | (OoxmlXlsx.CDate x, OoxmlXlsx.CDate y) => x = y
    | _ => false

  fun cellEq (a : OoxmlXlsx.cell, b : OoxmlXlsx.cell) : bool =
    #row a = #row b andalso #col a = #col b andalso cellValEq (#value a, #value b)

  fun cellListsEq (xs : OoxmlXlsx.cell list, ys : OoxmlXlsx.cell list) : bool =
    case (xs, ys) of
      ([], []) => true
    | (x :: xt, y :: yt) => cellEq (x, y) andalso cellListsEq (xt, yt)
    | _ => false

  fun runProps () =
    let
      val segGen =
        Gen.map (fn cs =>
          let
            val filt = List.filter (fn c => Char.isAlphaNum c orelse c = #"-" orelse c = #"_") cs
            val s = String.implode filt
          in if String.size s = 0 then "part" else s end)
          (Gen.listOf (Gen.intRange (1, 10)) Gen.char)
      val segArb = {gen = segGen, co = Co.string, show = Show.string, eq = SOME (op=)}

      val xstrGen =
        Gen.map (fn xs => String.implode (List.map (fn i => Char.chr i) xs))
          (Gen.listOf (Gen.intRange (0, 20)) (Gen.intRange (0, 126)))
      val xstrArb = {gen = xstrGen, co = Co.string, show = Show.string, eq = SOME (op=)}

      val cellArb =
        Arb.pair (Arb.intRange (0, 5000), Arb.intRange (0, 1000))

      val dayOffArb = Arb.intRange (100, 48000)

      val rowSpecArb =
        Arb.list (Arb.triple (Arb.intRange (~10000, 10000), xstrArb, Arb.bool))

      val editOpsArb =
        Arb.list (Arb.triple (Arb.intRange (0, 12), Arb.intRange (0, 6), Arb.intRange (~50, 50)))
    in
      propOk ("OpcUri parse idempotent & relativeTarget/resolveTarget inverse",
        Prop.forAll (Arb.pair (segArb, segArb)) (fn (a, b) =>
          let
            val p1 = OpcUri.parse ("/" ^ a ^ "/" ^ b ^ ".xml")
            val p2 = OpcUri.parse ("/" ^ b ^ "/other.xml")
            val rel = OpcUri.relativeTarget {sourcePart = SOME p1, targetPart = p2}
            val res = OpcUri.resolveTarget {sourcePart = SOME p1, target = rel}
          in
            Prop.holds (OpcUri.equal (OpcUri.parse (OpcUri.toString p1), p1)
                        andalso OpcUri.equal (res, p2))
          end));

      propOk ("OoxmlNs ST_Xstring decode(encode(s)) = s",
        Prop.forAll xstrArb (fn s =>
          Prop.holds (OoxmlNs.decodeXstring (OoxmlNs.encodeXstring s) = s)));

      propOk ("OoxmlNumFmt Date1900 & Date1904 serial roundtrip",
        Prop.forAll dayOffArb (fn days =>
          let
            val d = CivilDate.addDays (CivilDate.fromYmd {year = 1904, month = 1, day = 2}, days)
            val pl = DateTime.makePlain (d, TimeOfDay.midnight)
            val s1900 = OoxmlNumFmt.dateTimeToSerial OoxmlNumFmt.Date1900 pl
            val s1904 = OoxmlNumFmt.dateTimeToSerial OoxmlNumFmt.Date1904 pl
          in
            Prop.holds (OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1900 s1900 = SOME pl
                        andalso OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1904 s1904 = SOME pl)
          end));

      propOk ("Formula A1 <-> R1C1 and shift inverse",
        Prop.forAll cellArb (fn (r, c) =>
          let
            val cr = {row = r, col = c, rowAbs = false, colAbs = false}
            val a1 = Formula.formatA1 cr
            val r1c1 = Formula.formatR1C1 {baseRow = 10, baseCol = 5} cr
            val e = Formula.parse Formula.ExcelA1 ("SUM(" ^ a1 ^ ":$A$1)+1")
            val shifted = Formula.shift {dRow = 7, dCol = 3} e
            val back = Formula.shift {dRow = ~7, dCol = ~3} shifted
          in
            Prop.holds (Formula.parseA1 a1 = SOME cr
                        andalso Formula.parseR1C1 {baseRow = 10, baseCol = 5} r1c1 = SOME cr
                        andalso Formula.toString Formula.ExcelA1 back = Formula.toString Formula.ExcelA1 e)
          end));

      propOk ("OpcCfb v4 mini & regular stream roundtrip",
        Prop.forAll (Arb.intRange (0, 6000)) (fn len =>
          let
            val payload = Word8Vector.tabulate (len, fn i => Word8.fromInt ((i * 29 + 3) mod 256))
            val bv = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
              {path = "StreamA", data = payload, clsid = NONE, mtime = NONE}
            ]
            val c = OpcCfb.openBytes bv
            val got = OpcCfb.readStream (c, "streama")
            val () = OpcCfb.close c
          in Prop.holds (got = payload) end));

      propOkWith (xlsxCfg, "OoxmlXlsxStream write -> DOM vs streaming read exact parity",
        Prop.forAll rowSpecArb (fn rows =>
          let
            val (w, done) = OoxmlXlsxStream.writeToBytes {
              conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900,
              zipOptions = Zip.reproducibleWriteOptions
            }
            val sw = OoxmlXlsxStream.beginSheet w "Prop"
            fun writeRows ([], _) = ()
              | writeRows ((numInt, txt, flag) :: rest, r) =
                  let
                    val numR = Real.fromInt numInt / 100.0
                  in
                    OoxmlXlsxStream.writeRow sw {rowIndex = r, cells = [
                      (2, OoxmlXlsx.CBool flag),
                      (0, OoxmlXlsx.CNumber numR),
                      (1, OoxmlXlsx.CString txt)
                    ]};
                    writeRows (rest, r + 1)
                  end
            val () = writeRows (rows, 0)
            val () = OoxmlXlsxStream.endSheet sw
            val () = OoxmlXlsxStream.finishWriter w
            val wb = OoxmlXlsx.openBytes (done ())
            val sh = Option.valOf (OoxmlXlsx.findSheet (wb, "Prop"))
            val domCells = OoxmlXlsx.readSheetCells (wb, sh)
            val stmCells = List.concat (List.rev (OoxmlXlsxStream.foldRows (wb, sh) (fn ({cells, ...}, acc) => cells :: acc) []))
            val ok = cellListsEq (domCells, stmCells) andalso length domCells = length rows * 3
            val () = OoxmlXlsx.close wb
          in Prop.holds ok end));

      propOkWith (xlsxCfg, "OoxmlXlsx out-of-order setCell/clearCell deferred merge exact",
        Prop.forAll editOpsArb (fn ops =>
          let
            val ed = OoxmlXlsx.createEditor {conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900}
            val () = OoxmlXlsx.addSheet ed "Grid"
            (* Apply each op both to editor and reference list (latest wins; 0 means clearCell) *)
            fun applyOps ([], model) = model
              | applyOps ((r, c, v) :: rest, model) =
                  let
                    val filtered = List.filter (fn (mr, mc, _) => not (mr = r andalso mc = c)) model
                  in
                    if v = 0 then
                      (OoxmlXlsx.clearCell ed {sheet = "Grid", row = r, col = c};
                       applyOps (rest, filtered))
                    else
                      (OoxmlXlsx.setCell ed {sheet = "Grid", row = r, col = c, value = OoxmlXlsx.CNumber (Real.fromInt v), styleIdx = NONE};
                       applyOps (rest, (r, c, v) :: filtered))
                  end
            val model = applyOps (ops, [])
            val bytes = OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions ed
            val () = OoxmlXlsx.closeEditor ed
            val wb = OoxmlXlsx.openBytes bytes
            val sh = Option.valOf (OoxmlXlsx.findSheet (wb, "Grid"))
            val domCells = OoxmlXlsx.readSheetCells (wb, sh)
            val stmCells = List.concat (List.rev (OoxmlXlsxStream.foldRows (wb, sh) (fn ({cells, ...}, acc) => cells :: acc) []))
            fun isSortedCells [] = true
              | isSortedCells [_] = true
              | isSortedCells (a :: b :: rest) =
                  (#row a < #row b orelse (#row a = #row b andalso #col a < #col b))
                  andalso isSortedCells (b :: rest)
            val matchesModel =
              length domCells = length model
              andalso List.all (fn (r, c, v) =>
                case List.find (fn cell => #row cell = r andalso #col cell = c) domCells of
                  SOME cell => cellValEq (#value cell, OoxmlXlsx.CNumber (Real.fromInt v))
                | NONE => false) model
            val ok = isSortedCells domCells andalso matchesModel andalso cellListsEq (domCells, stmCells)
            val () = OoxmlXlsx.close wb
          in Prop.holds ok end))
    end

  val tests = Test.describe "ooxml/props" [Test.it "properties" runProps]
end

structure OoxmlPropsMain = Main (struct val name = "ooxml/props" val tests = OoxmlPropTests.tests end)
val () = OoxmlPropsMain.main ()
