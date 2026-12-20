(* libraries: test/unit test/property random csv *)
(* QuickCheck property tests for lib/csv (`CSV`). *)
structure CsvPropsTest =
struct
  val vec = Vector.fromList
  fun toList v = Vector.foldr (op ::) [] v

  fun listOfN (0, _) = Gen.return []
    | listOfN (n, g) = Gen.bind g (fn x => Gen.map (fn xs => x :: xs) (listOfN (n - 1, g)))

  val trickyCells = vec [
    "", " ", "  lead", "trail  ", "a,b", "a\tb", "\"", "\"\"",
    "say \"hi\"", "line1\nline2", "line1\r\nline2", "cr\ronly",
    "normal", "123", "3.14", "true", "2026-01-15", "NA"
  ]

  val genCellChar : char Gen.gen =
    Gen.frequency [
      (6, Gen.map Char.chr (Gen.intRange (32, 126))),
      (2, Gen.elements (vec [#",", #"\"", #"\n", #"\r", #"\t", #" "]))
    ]

  val genCell : string Gen.gen =
    Gen.frequency [
      (3, Gen.elements trickyCells),
      (2, Gen.bind (Gen.intRange (0, 14)) (fn n => Gen.map String.implode (listOfN (n, genCellChar))))
    ]

  val genHeader : string Gen.gen =
    Gen.frequency [
      (2, Gen.bind (Gen.intRange (0, 99)) (fn i => Gen.return ("col_" ^ Int.toString i))),
      (2, genCell)
    ]

  fun genTable (hasHeader : bool) : Csv.table Gen.gen =
    Gen.bind (Gen.intRange (1, 6)) (fn nCols =>
      Gen.bind (Gen.intRange (0, 12)) (fn nRows =>
        Gen.bind
          (if hasHeader then listOfN (nCols, genHeader) else Gen.return [])
          (fn hdrs =>
            Gen.map
              (fn rs => {headers = vec hdrs, rows = vec (List.map vec rs)})
              (listOfN (nRows, listOfN (nCols, genCell))))))

  fun showTable (t : Csv.table) =
    let
      fun showRow r = "[" ^ String.concatWith ", " (List.map Show.string (toList r)) ^ "]"
    in
      "{headers = " ^ showRow (#headers t) ^
      ", rows = [" ^ String.concatWith "; " (List.map showRow (toList (#rows t))) ^ "]}"
    end

  fun tableEq (a : Csv.table, b : Csv.table) =
    #headers a = #headers b andalso #rows a = #rows b

  fun withOpts {delim, quote, hasHeader, trimWhitespace, missingTokens, maxRows, maxFields, maxCellBytes} : Csv.options =
    {delim = delim, quote = quote, hasHeader = hasHeader, trimWhitespace = trimWhitespace,
     missingTokens = missingTokens, maxRows = maxRows, maxFields = maxFields, maxCellBytes = maxCellBytes}

  fun setHasHeader b (o0 : Csv.options) =
    withOpts {delim = #delim o0, quote = #quote o0, hasHeader = b, trimWhitespace = #trimWhitespace o0,
              missingTokens = #missingTokens o0, maxRows = #maxRows o0, maxFields = #maxFields o0,
              maxCellBytes = #maxCellBytes o0}

  fun setMissing ms (o0 : Csv.options) =
    withOpts {delim = #delim o0, quote = #quote o0, hasHeader = #hasHeader o0, trimWhitespace = #trimWhitespace o0,
              missingTokens = ms, maxRows = #maxRows o0, maxFields = #maxFields o0,
              maxCellBytes = #maxCellBytes o0}

  (* ---- Typed cell generators & validators for inferSchema soundness ---- *)

  datatype col_kind = KInt | KInt64 | KReal | KBool | KDate | KMixedNum | KMixedAny

  val genKind : col_kind Gen.gen =
    Gen.elements (vec [KInt, KInt64, KReal, KBool, KDate, KMixedNum, KMixedAny])

  val genIntStr : string Gen.gen =
    Gen.map
      (fn n =>
        let val s = Int.toString n
        in if String.isPrefix "~" s then "-" ^ String.extract (s, 1, NONE) else s end)
      (Gen.intRange (~100000, 100000))

  val genInt64Str : string Gen.gen =
    Gen.frequency [
      (2, genIntStr),
      (2, Gen.elements (vec ["5000000000000000000", "-5000000000000000000", "9223372036854775807", "-9223372036854775808"]))
    ]

  val genRealStr : string Gen.gen =
    Gen.frequency [
      (2, genIntStr),
      (3, Gen.bind (Gen.intRange (~5000, 5000)) (fn a =>
            Gen.map (fn b =>
              let
                val s = Int.toString a
                val sign = if String.isPrefix "~" s then "-" else ""
                val body = if String.isPrefix "~" s then String.extract (s, 1, NONE) else s
              in sign ^ body ^ "." ^ Int.toString b end)
              (Gen.intRange (0, 999))))
    ]

  val genBoolStr : string Gen.gen =
    Gen.elements (vec ["true", "false"])

  fun pad2 n = if n < 10 then "0" ^ Int.toString n else Int.toString n
  fun pad4 n =
    let val s = Int.toString n
    in if size s >= 4 then s else String.implode (List.tabulate (4 - size s, fn _ => #"0")) ^ s end

  val genDateStr : string Gen.gen =
    Gen.bind (Gen.intRange (1900, 2100)) (fn y =>
      Gen.bind (Gen.intRange (1, 12)) (fn m =>
        Gen.map (fn d => pad4 y ^ "-" ^ pad2 m ^ "-" ^ pad2 d) (Gen.intRange (1, 28))))

  val genMissingStr : string Gen.gen =
    Gen.elements (vec ["", "NA", "NULL"])

  fun genTypedCell (k : col_kind) : string Gen.gen =
    let
      val base =
        case k of
          KInt => genIntStr
        | KInt64 => genInt64Str
        | KReal => genRealStr
        | KBool => genBoolStr
        | KDate => genDateStr
        | KMixedNum => Gen.oneOf [genIntStr, genInt64Str, genRealStr]
        | KMixedAny => Gen.oneOf [genIntStr, genRealStr, genBoolStr, genDateStr, genCell]
    in
      Gen.frequency [(5, base), (1, genMissingStr)]
    end

  val genTypedTable : (bool * int * Csv.table) Gen.gen =
    Gen.bind Gen.bool (fn hasHeader =>
      Gen.bind (Gen.intRange (1, 5)) (fn nCols =>
        Gen.bind (listOfN (nCols, genKind)) (fn kinds =>
          Gen.bind (Gen.intRange (1, 15)) (fn nRows =>
            Gen.bind (Gen.intRange (if hasHeader then 0 else 1, 20)) (fn sampleRows =>
              Gen.bind
                (if hasHeader then listOfN (nCols, genHeader) else Gen.return [])
                (fn hdrs =>
                  Gen.map
                    (fn rs => (hasHeader, sampleRows, {headers = vec hdrs, rows = vec (List.map vec rs)}))
                    (listOfN (nRows,
                      let
                        fun drawRow [] = Gen.return []
                          | drawRow (k :: ks) =
                              Gen.bind (genTypedCell k) (fn c => Gen.map (fn cs => c :: cs) (drawRow ks))
                      in drawRow kinds end))))))))

  fun isDigits s = size s > 0 andalso CharVector.all Char.isDigit s

  fun stripSign s =
    if size s > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+")
    then String.extract (s, 1, NONE)
    else s

  fun toSmlIntText s =
    if size s > 0 andalso String.sub (s, 0) = #"-" then "~" ^ String.extract (s, 1, NONE)
    else if size s > 0 andalso String.sub (s, 0) = #"+" then String.extract (s, 1, NONE)
    else s

  fun isCsvInt s =
    isDigits (stripSign s) andalso
    ((isSome (Int.fromString (toSmlIntText s))) handle Overflow => false)

  val minInt64 : IntInf.int = valOf (IntInf.fromString "~9223372036854775808")
  val maxInt64 : IntInf.int = valOf (IntInf.fromString "9223372036854775807")

  fun isCsvInt64 s =
    isDigits (stripSign s) andalso
    (case IntInf.fromString (toSmlIntText s) of
       SOME v => IntInf.>= (v, minInt64) andalso IntInf.<= (v, maxInt64)
     | NONE => false)

  fun isCsvReal s =
    let
      val trimmed = String.map Char.toLower s
    in
      not (String.isPrefix "~" s) andalso
      (case Real.fromString (toSmlIntText trimmed) of
         SOME r => Real.isFinite r
       | NONE => false)
    end

  fun isCsvBool s =
    let val lc = String.map Char.toLower s
    in lc = "true" orelse lc = "false" orelse lc = "1" orelse lc = "0" end

  fun isCsvDate s =
    size s = 10 andalso
    String.sub (s, 4) = #"-" andalso String.sub (s, 7) = #"-" andalso
    isDigits (String.substring (s, 0, 4)) andalso
    isDigits (String.substring (s, 5, 2)) andalso
    isDigits (String.substring (s, 8, 2)) andalso
    let
      val m = valOf (Int.fromString (String.substring (s, 5, 2)))
      val d = valOf (Int.fromString (String.substring (s, 8, 2)))
    in
      m >= 1 andalso m <= 12 andalso d >= 1 andalso d <= 31
    end

  fun acceptsCell (t : Csv.inferred_type, s : string) =
    case t of
      Csv.TInt => isCsvInt s
    | Csv.TInt64 => isCsvInt64 s
    | Csv.TReal => isCsvReal s
    | Csv.TBool => isCsvBool s
    | Csv.TDate => isCsvDate s
    | Csv.TString => true

  (* ---- Properties ---- *)

  fun propRoundtripDefault () =
    Prop.forAllGen (genTable true, showTable) (fn tbl =>
      let
        val text = Csv.toString Csv.defaultOptions tbl
        val parsed = Csv.parseString Csv.defaultOptions text
      in
        Prop.holds (tableEq (parsed, tbl))
      end)

  fun propRoundtripTsvAndNoHeader () =
    Prop.forAllGen
      (Gen.bind (Gen.pair (Gen.bool, Gen.bool)) (fn (isTsv, hasHdr) =>
         Gen.map (fn tbl => (isTsv, hasHdr, tbl)) (genTable hasHdr)),
       fn (isTsv, hasHdr, tbl) =>
         "tsv=" ^ Bool.toString isTsv ^ ", hasHeader=" ^ Bool.toString hasHdr ^ ", " ^ showTable tbl)
      (fn (isTsv, hasHdr, tbl) =>
        let
          val opts = setHasHeader hasHdr (if isTsv then Csv.tsvOptions else Csv.defaultOptions)
          val parsed = Csv.parseString opts (Csv.toString opts tbl)
        in
          Prop.holds (tableEq (parsed, tbl))
        end)

  fun propFoldStringEquivalence () =
    Prop.forAllGen
      (Gen.bind (Gen.pair (Gen.bool, Gen.bool)) (fn (isTsv, hasHdr) =>
         Gen.map (fn tbl => (isTsv, hasHdr, tbl)) (genTable hasHdr)),
       fn (isTsv, hasHdr, tbl) =>
         Bool.toString isTsv ^ "/" ^ Bool.toString hasHdr ^ ": " ^ showTable tbl)
      (fn (isTsv, hasHdr, tbl) =>
        let
          val opts = setHasHeader hasHdr (if isTsv then Csv.tsvOptions else Csv.defaultOptions)
          val text = Csv.toString opts tbl
          val parsed = Csv.parseString opts text
          val folded =
            List.rev (Csv.foldString opts (fn (h, i, fs, acc) => (h, i, fs) :: acc) [] text)
          val expectedRows = Vector.length (#rows parsed)
          val ok =
            List.length folded = expectedRows andalso
            let
              fun checkRows ([], _) = true
                | checkRows ((h, idx, fs) :: rest, expIdx) =
                    h = #headers parsed andalso
                    idx = expIdx andalso
                    fs = Vector.sub (#rows parsed, expIdx) andalso
                    checkRows (rest, expIdx + 1)
            in
              checkRows (folded, 0)
            end
        in
          Prop.holds ok
        end)

  fun propScanSlicesEquivalence () =
    Prop.forAllGen
      (Gen.bind (Gen.pair (Gen.bool, Gen.bool)) (fn (isTsv, hasHdr) =>
         Gen.map (fn tbl => (isTsv, hasHdr, tbl)) (genTable hasHdr)),
       fn (isTsv, hasHdr, tbl) =>
         Bool.toString isTsv ^ "/" ^ Bool.toString hasHdr ^ ": " ^ showTable tbl)
      (fn (isTsv, hasHdr, tbl) =>
        let
          val opts = setHasHeader hasHdr (if isTsv then Csv.tsvOptions else Csv.defaultOptions)
          val text = Csv.toString opts tbl
          val parsed = Csv.parseString opts text
          val scanned =
            List.rev (Csv.scanSlices opts
              (fn (i, ss, acc) => (i, Vector.map Substring.string ss) :: acc)
              [] text)
          val expectedRows = Vector.length (#rows parsed)
          val ok =
            List.length scanned = expectedRows andalso
            let
              fun checkRows ([], _) = true
                | checkRows ((idx, fs) :: rest, expIdx) =
                    idx = expIdx andalso
                    fs = Vector.sub (#rows parsed, expIdx) andalso
                    checkRows (rest, expIdx + 1)
            in
              checkRows (scanned, 0)
            end
        in
          Prop.holds ok
        end)

  fun propInferSchemaSoundness () =
    Prop.forAllGen
      (genTypedTable,
       fn (hasHdr, sr, tbl) =>
         "hasHeader=" ^ Bool.toString hasHdr ^ ", sampleRows=" ^ Int.toString sr ^ ", " ^ showTable tbl)
      (fn (hasHdr, sampleRows, tbl) =>
        let
          val opts = setHasHeader hasHdr (setMissing ["", "NA", "NULL"] Csv.defaultOptions)
          val text = Csv.toString opts tbl
          val cols = Csv.inferSchema {options = opts, sampleRows = sampleRows} text
          val nRows = Vector.length (#rows tbl)
          val nSampled = Int.min (sampleRows, nRows)
          val nCols = Vector.length (Vector.sub (#rows tbl, 0))
          val colsVec = vec cols
          fun colOk j =
            let
              val desc = Vector.sub (colsVec, j)
              fun rowLoop i sawMissing =
                if i >= nSampled then (not sawMissing orelse #nullable desc)
                else
                  let
                    val cell = Vector.sub (Vector.sub (#rows tbl, i), j)
                  in
                    if Csv.isMissing opts cell then rowLoop (i + 1) true
                    else acceptsCell (#colType desc, cell) andalso rowLoop (i + 1) sawMissing
                  end
              val nameOk =
                if hasHdr then #name desc = Vector.sub (#headers tbl, j)
                else #name desc = "col_" ^ Int.toString j
            in
              nameOk andalso rowLoop 0 false
            end
          fun allCols j = j >= nCols orelse (colOk j andalso allCols (j + 1))
        in
          Prop.holds (List.length cols = nCols andalso allCols 0)
        end)

  val tests =
    Test.describe "csv/props"
      [Test.property "roundtrip-default" propRoundtripDefault,
       Test.property "roundtrip-tsv-and-noheader" propRoundtripTsvAndNoHeader,
       Test.property "foldString-equals-parseString" propFoldStringEquivalence,
       Test.property "scanSlices-equals-parseString" propScanSlicesEquivalence,
       Test.property "inferSchema-soundness" propInferSchemaSoundness]
end

structure CsvPropsTestMain = Main (struct val name = "csv/props" val tests = CsvPropsTest.tests end)
val () = CsvPropsTestMain.main ()
