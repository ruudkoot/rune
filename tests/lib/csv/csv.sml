(* libraries: test/unit collections io source csv *)
(* Black-box unit and regression tests for lib/csv (`CSV`). *)
structure CsvTest =
struct
  val check = Expect.that

  val vec = Vector.fromList
  fun toList v = Vector.foldr (op ::) [] v
  fun appi f xs =
    let fun go (_, []) = ()
          | go (i, x :: rest) = (f (i, x); go (i + 1, rest))
    in go (0, xs) end

  fun tableEq (a : Csv.table, b : Csv.table) =
    #headers a = #headers b andalso #rows a = #rows b

  fun showTable (t : Csv.table) =
    let
      fun showRow r = "[" ^ String.concatWith ", " (List.map (fn s => "\"" ^ String.toString s ^ "\"") (toList r)) ^ "]"
    in
      "{headers = " ^ showRow (#headers t) ^
      ", rows = [" ^ String.concatWith "; " (List.map showRow (toList (#rows t))) ^ "]}"
    end

  fun eqTable (label, expected, f) =
    Expect.equal (tableEq, showTable) (label, expected, f)

  fun mkTable (hs, rs) : Csv.table =
    {headers = vec hs, rows = vec (List.map vec rs)}

  fun withOpts {delim, quote, hasHeader, trimWhitespace, missingTokens, maxRows, maxFields, maxCellBytes} : Csv.options =
    {delim = delim, quote = quote, hasHeader = hasHeader, trimWhitespace = trimWhitespace,
     missingTokens = missingTokens, maxRows = maxRows, maxFields = maxFields, maxCellBytes = maxCellBytes}

  fun setHasHeader b (o0 : Csv.options) =
    withOpts {delim = #delim o0, quote = #quote o0, hasHeader = b, trimWhitespace = #trimWhitespace o0,
              missingTokens = #missingTokens o0, maxRows = #maxRows o0, maxFields = #maxFields o0,
              maxCellBytes = #maxCellBytes o0}

  fun setTrim b (o0 : Csv.options) =
    withOpts {delim = #delim o0, quote = #quote o0, hasHeader = #hasHeader o0, trimWhitespace = b,
              missingTokens = #missingTokens o0, maxRows = #maxRows o0, maxFields = #maxFields o0,
              maxCellBytes = #maxCellBytes o0}

  fun setMissing ms (o0 : Csv.options) =
    withOpts {delim = #delim o0, quote = #quote o0, hasHeader = #hasHeader o0, trimWhitespace = #trimWhitespace o0,
              missingTokens = ms, maxRows = #maxRows o0, maxFields = #maxFields o0,
              maxCellBytes = #maxCellBytes o0}

  fun setLimits (mr, mf, mb) (o0 : Csv.options) =
    withOpts {delim = #delim o0, quote = #quote o0, hasHeader = #hasHeader o0, trimWhitespace = #trimWhitespace o0,
              missingTokens = #missingTokens o0, maxRows = mr, maxFields = mf, maxCellBytes = mb}

  fun raisesCsv (label, f) =
    Expect.raises (label, fn Csv.CsvError _ => true | _ => false, f)

  fun raisesIo (label, f) =
    Expect.raises (label, fn IO.Io _ => true | _ => false, f)

  fun withTempFile (f : string -> unit) =
    let
      val path = OS.FileSys.tmpName ()
    in
      (f path; OS.FileSys.remove path)
      handle e => ((OS.FileSys.remove path handle _ => ()); raise e)
    end

  fun showInferredType t =
    case t of
      Csv.TInt => "TInt"
    | Csv.TInt64 => "TInt64"
    | Csv.TReal => "TReal"
    | Csv.TBool => "TBool"
    | Csv.TDate => "TDate"
    | Csv.TString => "TString"

  fun showInferredCol ({name, colType, nullable} : Csv.inferred_col) =
    "{name=" ^ name ^ ", colType=" ^ showInferredType colType ^ ", nullable=" ^ Bool.toString nullable ^ "}"

  fun inferredEq (a : Csv.inferred_col list, b : Csv.inferred_col list) = a = b
  fun showInferredList xs = "[" ^ String.concatWith ", " (List.map showInferredCol xs) ^ "]"

  (* ---- Tests ---- *)

  fun testOptionsAndMissing () =
    let
      val d = Csv.defaultOptions
      val t = Csv.tsvOptions
      val custom = setMissing ["", "NA", "NULL", "N/A"] d
    in
      check ("defaultOptions delim is comma", #delim d = #",");
      check ("defaultOptions quote is double-quote", #quote d = #"\"");
      check ("defaultOptions hasHeader is true", #hasHeader d);
      check ("defaultOptions trimWhitespace is false", not (#trimWhitespace d));
      check ("defaultOptions positive limits",
             #maxRows d > 0 andalso #maxFields d > 0 andalso #maxCellBytes d > 0);
      check ("tsvOptions delim is tab", #delim t = #"\t");
      check ("tsvOptions quote is double-quote", #quote t = #"\"");
      check ("tsvOptions hasHeader is true", #hasHeader t);
      check ("tsvOptions positive limits",
             #maxRows t > 0 andalso #maxFields t > 0 andalso #maxCellBytes t > 0);
      check ("isMissing defaultOptions matches its own missingTokens",
             List.all (Csv.isMissing d) (#missingTokens d));
      check ("isMissing defaultOptions rejects arbitrary token",
             not (Csv.isMissing d "definite_non_missing_value"));
      check ("isMissing custom tokens true",
             List.all (Csv.isMissing custom) ["", "NA", "NULL", "N/A"]);
      check ("isMissing custom tokens false (case-sensitive & non-empty)",
             List.all (fn s => not (Csv.isMissing custom s)) ["0", "na", "null", " ", "abc"])
    end

  fun testParseBasic () =
    let
      val d = Csv.defaultOptions
      val noHdr = setHasHeader false d
    in
      eqTable ("empty string with header", mkTable ([], []), fn () => Csv.parseString d "");
      eqTable ("empty string without header", mkTable ([], []), fn () => Csv.parseString noHdr "");
      eqTable ("header only with LF", mkTable (["a", "b", "c"], []), fn () => Csv.parseString d "a,b,c\n");
      eqTable ("header only with CRLF", mkTable (["a", "b", "c"], []), fn () => Csv.parseString d "a,b,c\r\n");
      eqTable ("LF and no trailing newline",
               mkTable (["id", "name"], [["1", "alice"], ["2", "bob"]]),
               fn () => Csv.parseString d "id,name\n1,alice\n2,bob");
      eqTable ("CRLF with trailing newline does not add phantom row",
               mkTable (["id", "name"], [["1", "alice"], ["2", "bob"]]),
               fn () => Csv.parseString d "id,name\r\n1,alice\r\n2,bob\r\n");
      eqTable ("hasHeader = false puts all rows into rows",
               mkTable ([], [["1", "alice"], ["2", "bob"]]),
               fn () => Csv.parseString noHdr "1,alice\r\n2,bob\n");
      eqTable ("TSV parsing",
               mkTable (["k", "v", "note"], [["10", "20", "tab separated"], ["30", "40", "ok"]]),
               fn () => Csv.parseString Csv.tsvOptions "k\tv\tnote\n10\t20\ttab separated\r\n30\t40\tok\r\n")
    end

  fun testParseQuotingAndWhitespace () =
    let
      val d = Csv.defaultOptions
      val trimmed = setTrim true d
    in
      eqTable ("quoted commas, embedded LF/CRLF, escaped quotes, empty cells",
               mkTable (["h1", "h2", "h3", "h4"],
                        [["a,b", "line1\nline2", "say \"hi\"", ""],
                         ["", "\"", "r1\r\nr2", ""],
                         ["", "", "", ""]]),
               fn () =>
                 Csv.parseString d
                   "h1,h2,h3,h4\n\"a,b\",\"line1\nline2\",\"say \"\"hi\"\"\",\n\"\",\"\"\"\",\"r1\r\nr2\",\n,,,\n");
      eqTable ("trailing empty field without newline",
               mkTable (["a", "b", "c"], [["x", "y", ""]]),
               fn () => Csv.parseString d "a,b,c\nx,y,");
      eqTable ("trimWhitespace = false preserves spaces in unquoted fields",
               mkTable (["  a  ", "b "], [[" 1 ", "  2"]]),
               fn () => Csv.parseString d "  a  ,b \n 1 ,  2\n");
      eqTable ("trimWhitespace = true trims outside quotes but preserves inside quotes",
               mkTable (["a", " b "], [["1", "2"], ["  x  ", "y"]]),
               fn () => Csv.parseString trimmed "  a  , \" b \" \n 1 , 2 \n \"  x  \" , y \n");
      eqTable ("TSV quoted tab and newline",
               mkTable (["a", "b"], [["x\ty", "p\nq"]]),
               fn () => Csv.parseString Csv.tsvOptions "a\tb\n\"x\ty\"\t\"p\nq\"\n")
    end

  fun testMalformedErrors () =
    let
      val d = Csv.defaultOptions
      val cases =
        [("unclosed quote at EOF", "a,b\n1,\"unclosed"),
         ("unclosed quote spanning newline", "a,b\n\"hello\nworld"),
         ("unclosed escaped quote at EOF", "a\n\"abc\"\""),
         ("stray quote in unquoted field", "a,b\n1,foo\"bar\n"),
         ("stray quote in header", "a\"b,c\n1,2\n"),
         ("garbage after closing quote", "a,b\n1,\"ok\"tail\n"),
         ("space after closing quote when trimWhitespace=false", "a,b\n1,\"ok\" ,2\n")]
    in
      List.app (fn (lbl, txt) => raisesCsv (lbl, fn () => Csv.parseString d txt)) cases;
      List.app (fn (lbl, txt) =>
        raisesCsv ("foldString " ^ lbl, fn () => Csv.foldString d (fn (_, _, _, n) => n + 1) 0 txt)) cases;
      List.app (fn (lbl, txt) =>
        raisesCsv ("scanSlices " ^ lbl, fn () => Csv.scanSlices d (fn (_, _, n) => n + 1) 0 txt)) cases
    end

  fun testDosLimits () =
    let
      val d = Csv.defaultOptions
      val rowLim = setLimits (2, 100, 1024) d
      val rowLimNoHdr = setHasHeader false rowLim
      val fieldLim = setLimits (100, 3, 1024) d
      val cellLim = setLimits (100, 100, 5) d
    in
      (* maxRows: exact boundary passes, +1 fails *)
      eqTable ("maxRows exact with header",
               mkTable (["a"], [["1"], ["2"]]),
               fn () => Csv.parseString rowLim "a\n1\n2\n");
      raisesCsv ("maxRows exceeded with header",
                 fn () => Csv.parseString rowLim "a\n1\n2\n3\n");
      eqTable ("maxRows exact without header",
               mkTable ([], [["1"], ["2"]]),
               fn () => Csv.parseString rowLimNoHdr "1\n2\n");
      raisesCsv ("maxRows exceeded without header",
                 fn () => Csv.parseString rowLimNoHdr "1\n2\n3\n");

      (* maxFields: exact boundary passes, +1 fails *)
      eqTable ("maxFields exact",
               mkTable (["a", "b", "c"], [["1", "2", "3"]]),
               fn () => Csv.parseString fieldLim "a,b,c\n1,2,3\n");
      raisesCsv ("maxFields exceeded in row",
                 fn () => Csv.parseString fieldLim "a,b,c\n1,2,3,4\n");
      raisesCsv ("maxFields exceeded in header",
                 fn () => Csv.parseString fieldLim "a,b,c,d\n1,2,3,4\n");

      (* maxCellBytes: exact boundary passes, +1 fails *)
      eqTable ("maxCellBytes exact (unquoted & quoted)",
               mkTable (["col1", "col2"], [["12345", "abcde"]]),
               fn () => Csv.parseString cellLim "col1,col2\n12345,\"abcde\"\n");
      raisesCsv ("maxCellBytes exceeded in data",
                 fn () => Csv.parseString cellLim "col1\n123456\n");
      raisesCsv ("maxCellBytes exceeded in quoted cell",
                 fn () => Csv.parseString cellLim "col1\n\"123456\"\n");
      raisesCsv ("maxCellBytes exceeded in header",
                 fn () => Csv.parseString cellLim "123456\na\n");

      (* scanSlices also enforces DoS limits *)
      raisesCsv ("scanSlices maxRows exceeded",
                 fn () => Csv.scanSlices rowLim (fn (_, _, n) => n + 1) 0 "a\n1\n2\n3\n");
      raisesCsv ("scanSlices maxFields exceeded",
                 fn () => Csv.scanSlices fieldLim (fn (_, _, n) => n + 1) 0 "a,b,c\n1,2,3,4\n");
      raisesCsv ("scanSlices maxCellBytes exceeded",
                 fn () => Csv.scanSlices cellLim (fn (_, _, n) => n + 1) 0 "a\n123456\n")
    end

  fun testFoldStringAndFile () =
    let
      val d = Csv.defaultOptions
      val noHdr = setHasHeader false d
      val sample =
        "id,note,val\r\n" ^
        "1,\"multi\nline\r\nrecord\",10\r\n" ^
        "2,\"quoted \"\"text\"\", comma\",20\n" ^
        "3,,30"
      val expected = Csv.parseString d sample

      val folded =
        Csv.foldString d
          (fn (hdrs, idx, fields, acc) => (hdrs, idx, fields) :: acc)
          [] sample
      val foldedRev = List.rev folded

      val foldedNoHdr =
        Csv.foldString noHdr
          (fn (hdrs, idx, fields, acc) => (hdrs, idx, fields) :: acc)
          [] "a,b\n\"x\ny\",z\n"
    in
      Expect.eq Int.toString ("foldString row count", Vector.length (#rows expected), fn () => List.length foldedRev);
      appi (fn (i, (hdrs, idx, fields)) => (
        check ("foldString headers match at " ^ Int.toString i, hdrs = #headers expected);
        Expect.eq Int.toString ("foldString rowIdx", i, fn () => idx);
        check ("foldString fields match at " ^ Int.toString i, fields = Vector.sub (#rows expected, i))
      )) foldedRev;

      Expect.eq Int.toString ("foldString noHeader row count", 2, fn () => List.length foldedNoHdr);
      check ("foldString noHeader rows",
             List.rev foldedNoHdr =
               [(vec [], 0, vec ["a", "b"]),
                (vec [], 1, vec ["x\ny", "z"])]);

      withTempFile (fn path =>
        let
          val () = Csv.toFile d path expected
          val parsedFromFile = Csv.parseFile d path
          val foldedFromFile =
            List.rev (Csv.foldFile d (fn (h, i, fs, acc) => (h, i, fs) :: acc) [] path)
        in
          eqTable ("toFile / parseFile roundtrip", expected, fn () => parsedFromFile);
          Expect.eq Int.toString ("foldFile row count", Vector.length (#rows expected), fn () => List.length foldedFromFile);
          appi (fn (i, (hdrs, idx, fields)) => (
            check ("foldFile headers at " ^ Int.toString i, hdrs = #headers expected);
            Expect.eq Int.toString ("foldFile rowIdx", i, fn () => idx);
            check ("foldFile fields at " ^ Int.toString i, fields = Vector.sub (#rows expected, i))
          )) foldedFromFile
        end);

      raisesIo ("parseFile missing file", fn () => Csv.parseFile d "/no/such/path/csv_test_missing_12345.csv");
      raisesIo ("foldFile missing file", fn () => Csv.foldFile d (fn (_, _, _, n) => n + 1) 0 "/no/such/path/csv_test_missing_12345.csv");
      raisesIo ("toFile unwritable dir", fn () => Csv.toFile d "/no_such_dir_csv_test_12345/out.csv" expected)
    end

  fun testScanSlices () =
    let
      val d = Csv.defaultOptions
      val noHdr = setHasHeader false d
      val sample =
        "a,b,c\r\n" ^
        "123,\"hello, world\",\"say \"\"hi\"\"\"\r\n" ^
        "456,\"line1\nline2\",\n" ^
        "789,plain,last"
      val expected = Csv.parseString d sample
      val scanned =
        List.rev (Csv.scanSlices d
          (fn (idx, slices, acc) => (idx, Vector.map Substring.string slices) :: acc)
          [] sample)
      val scannedNoHdr =
        List.rev (Csv.scanSlices noHdr
          (fn (idx, slices, acc) => (idx, Vector.map Substring.string slices) :: acc)
          [] "1,2\n3,\"4,5\"\n")

      (* Check zero-copy property on unquoted cells: Substring.base shares the input string *)
      val unquotedInput = "h1,h2\nalpha,beta\ngamma,delta\n"
      val sharedFlags =
        Csv.scanSlices d
          (fn (_, slices, acc) =>
            Vector.foldl (fn (ss, a) =>
              let val (s, _, _) = Substring.base ss
              in (s = unquotedInput) andalso a end) acc slices)
          true unquotedInput
    in
      Expect.eq Int.toString ("scanSlices row count", Vector.length (#rows expected), fn () => List.length scanned);
      appi (fn (i, (idx, fields)) => (
        Expect.eq Int.toString ("scanSlices data rowIdx", i, fn () => idx);
        check ("scanSlices fields match parseString at " ^ Int.toString i,
               fields = Vector.sub (#rows expected, i))
      )) scanned;
      check ("scanSlices hasHeader = false",
             scannedNoHdr = [(0, vec ["1", "2"]), (1, vec ["3", "4,5"])]);
      check ("scanSlices unquoted cells share base string", sharedFlags);
      check ("scanSlices empty input",
             Csv.scanSlices d (fn (_, _, n) => n + 1) 0 "" = 0);
      check ("scanSlices header-only input",
             Csv.scanSlices d (fn (_, _, n) => n + 1) 0 "a,b\n" = 0)
    end

  fun testInferSchema () =
    let
      val d = setMissing ["", "NA", "NULL"] Csv.defaultOptions
      val noHdr = setHasHeader false d
      val big64 = "9223372036854775807"
      val eqInf = Expect.equal (inferredEq, showInferredList)

      val text1 =
        "i,i64,r,b,dt,s_int_str,s_dt_str,s_bool_str,all_miss\n" ^
        "10,42,1,true,2026-01-01,100,2026-01-01,true,NA\n" ^
        "-20," ^ big64 ^ ",2.5,false,2026-12-31,hello,not-a-date,maybe,NULL\n" ^
        "NA,0,-3.25,NA,2025-05-05,200,2026-02-02,false,\n"
    in
      eqInf ("widening and nullability across all inferred_type variants",
             [{name = "i", colType = Csv.TInt, nullable = true},
              {name = "i64", colType = Csv.TInt64, nullable = false},
              {name = "r", colType = Csv.TReal, nullable = false},
              {name = "b", colType = Csv.TBool, nullable = true},
              {name = "dt", colType = Csv.TDate, nullable = false},
              {name = "s_int_str", colType = Csv.TString, nullable = false},
              {name = "s_dt_str", colType = Csv.TString, nullable = false},
              {name = "s_bool_str", colType = Csv.TString, nullable = false},
              {name = "all_miss", colType = Csv.TString, nullable = true}],
             fn () => Csv.inferSchema {options = d, sampleRows = 10} text1);

      (* sampleRows limits how many rows are inspected *)
      eqInf ("sampleRows = 1 stops before widening row 2",
             [{name = "x", colType = Csv.TInt, nullable = false},
              {name = "y", colType = Csv.TDate, nullable = false}],
             fn () => Csv.inferSchema {options = d, sampleRows = 1} "x,y\n10,2026-01-01\n3.14,oops\n");

      (* sampleRows = 0 inspects 0 data rows while preserving header names *)
      let
        val cols0 = Csv.inferSchema {options = d, sampleRows = 0} "x,y\n10,hello\n"
      in
        Expect.eq Int.toString ("sampleRows = 0 column count", 2, fn () => List.length cols0);
        check ("sampleRows = 0 preserves names and non-nullable",
               List.map #name cols0 = ["x", "y"] andalso List.all (fn c => not (#nullable c)) cols0)
      end;

      (* synthetic col_N names when hasHeader = false *)
      eqInf ("synthetic col_N names when hasHeader = false",
             [{name = "col_0", colType = Csv.TInt, nullable = false},
              {name = "col_1", colType = Csv.TReal, nullable = false},
              {name = "col_2", colType = Csv.TBool, nullable = true}],
             fn () => Csv.inferSchema {options = noHdr, sampleRows = 10} "1,2.5,true\n2,3,NA\n");

      raisesCsv ("sampleRows < 0 raises CsvError",
                 fn () => Csv.inferSchema {options = d, sampleRows = ~1} "a\n1\n")
    end

  fun testSerializeRoundtrip () =
    let
      val d = Csv.defaultOptions
      val noHdr = setHasHeader false d
      val tbl1 =
        mkTable (["col,1", "col\"2", "col\n3"],
                 [["a,b", "c\"d", "e\nf"],
                  ["", "r\r\ns", "  spaced  "],
                  ["plain", "\"\"\"", "tail"]])
      val tblNoHdr =
        mkTable ([], [["1", "a,b"], ["2", "c\"d"]])
      val tblTsv =
        mkTable (["k\t1", "v"], [["a\tb", "x\ny"], ["", "z"]])
    in
      eqTable ("toString/parseString roundtrip with special chars",
               tbl1, fn () => Csv.parseString d (Csv.toString d tbl1));
      eqTable ("toString/parseString roundtrip hasHeader=false",
               tblNoHdr, fn () => Csv.parseString noHdr (Csv.toString noHdr tblNoHdr));
      eqTable ("toString/parseString roundtrip TSV",
               tblTsv, fn () => Csv.parseString Csv.tsvOptions (Csv.toString Csv.tsvOptions tblTsv));
      withTempFile (fn path =>
        (Csv.toFile d path tbl1;
         eqTable ("toFile/parseFile roundtrip with special chars",
                  tbl1, fn () => Csv.parseFile d path)))
    end

  fun testB18Regressions () =
    let
      val trimLim = setTrim true (setLimits (100, 16, 8) Csv.defaultOptions)
      val spaces100k = CharVector.tabulate (100000, fn _ => #" ")
      val okPayload = "h1,h2\n  hello" ^ spaces100k ^ ",world\n"
      val badPayload = "h1,h2\n  hello" ^ spaces100k ^ "x,world\n"
      val fromStr = Csv.parseString trimLim okPayload
      val bigIntCsv = "id,over64,neg_over64,real_col\n1,99999999999999999999,-9223372036854775809,1.5\n"
      val inferredBig = Csv.inferSchema {options = Csv.defaultOptions, sampleRows = 10} bigIntCsv
    in
      withTempFile (fn path =>
        let
          val () = FileIo.writeText (path, okPayload)
          val fromFile = Csv.parseFile trimLim path
          val foldedFile =
            List.rev (Csv.foldFile trimLim (fn (h, i, fs, acc) => (h, i, fs) :: acc) [] path)
          val foldedStr =
            List.rev (Csv.foldString trimLim (fn (h, i, fs, acc) => (h, i, fs) :: acc) [] okPayload)
        in
          eqTable ("B18: foldFile matches parseString with 100k trailing spaces when trimWhitespace=true",
                   fromStr, fn () => fromFile);
          check ("B18: foldFile and foldString agree on 100k trailing spaces",
                 foldedFile = foldedStr)
        end);
      withTempFile (fn path =>
        let
          val () = FileIo.writeText (path, badPayload)
        in
          raisesCsv ("B18: foldString rejects >maxCellBytes after spaces",
                     fn () => Csv.parseString trimLim badPayload);
          raisesCsv ("B18: foldFile rejects >maxCellBytes after spaces",
                     fn () => Csv.parseFile trimLim path)
        end);
      withTempFile (fn path =>
        let
          val tbl = mkTable (["a", "b"], [["1", "2"]])
          val () = Csv.toFile Csv.defaultOptions path tbl
          val raw = Byte.bytesToString (FileIo.readBytes path)
        in
          check ("B18: toFile emits exact CRLF without \\r\\r\\n",
                 raw = "a,b\r\n1,2\r\n" andalso not (String.isSubstring "\r\r\n" raw))
        end);
      check ("B18: >64-bit integers infer TString instead of silently downgrading to TReal",
             inferredBig =
               [{name = "id", colType = Csv.TInt, nullable = false},
                {name = "over64", colType = Csv.TString, nullable = false},
                {name = "neg_over64", colType = Csv.TString, nullable = false},
                {name = "real_col", colType = Csv.TReal, nullable = false}])
    end

  fun testCsvStreamPosConfig () =
    let
      val defLim = CsvConfig.defaultLimits
      val strLim = CsvConfig.strictLimits
      val cfg = CsvConfig.defaultConfig
      val sample = "a,b\r\n\"x,y\",10\r\n\"p\nq\",20\r\n"
      val rStr = CsvStream.fromString cfg sample
      val evStr = CsvStream.toList rStr
      val rawBytes = Byte.stringToBytes sample
      val totalSz = IntInf.fromInt (Word8Vector.length rawBytes)
      val src1Byte = ByteSource.fromReader {
        size = totalSz,
        readAt = fn (off, len) =>
          let
            val offI = IntInf.toInt off
            val take = Int.min (1, Int.min (len, Word8Vector.length rawBytes - offI))
          in
            Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, offI, SOME take))
          end,
        close = fn () => ()
      }
      val r1Byte = CsvStream.fromSource cfg src1Byte
      val ev1Byte = CsvStream.toList r1Byte
      val (sink, finish) = ByteSink.toBytes ()
      val w = CsvStream.writerToSink cfg sink
      val () = CsvStream.writeRow (w, vec ["a", "b"])
      val () = CsvStream.writeRow (w, vec ["x,y", "10"])
      val () = CsvStream.writeRow (w, vec ["p\nq", "20"])
      val () = CsvStream.finishWriter w
      val written = Byte.bytesToString (finish ())
      val limCfg : CsvConfig.config = {
        delim = #",", quote = #"\"", hasHeader = true, trimWhitespace = false,
        missingTokens = [""],
        limits = {maxRows = 10, maxFields = 10, maxCellBytes = 10, maxInputBytes = IntInf.fromInt 8}
      }
      val limitErr =
        (ignore (CsvStream.toList (CsvStream.fromString limCfg "a,b\n1,23456\n")); NONE)
        handle CsvPos.CsvError info => SOME info
      val syntaxErr =
        (ignore (CsvStream.toList (CsvStream.fromString cfg "a,b\n1,\"unclosed")); NONE)
        handle CsvPos.CsvError info => SOME info
      val foldedCount =
        CsvStream.fold (fn (CsvStream.Row _, n) => n + 1 | (_, n) => n) 0
          (CsvStream.fromString cfg sample)
    in
      check ("CsvConfig limits sanity",
             #maxRows defLim = 1000000 andalso #maxFields defLim = 4096
             andalso #maxCellBytes defLim = 1048576
             andalso IntInf.< (#maxInputBytes strLim, #maxInputBytes defLim)
             andalso #delim CsvConfig.tsvConfig = #"\t");
      check ("CsvStream.toList matches expected events",
             evStr =
               [CsvStream.Header (vec ["a", "b"]),
                CsvStream.Row (0, vec ["x,y", "10"]),
                CsvStream.Row (1, vec ["p\nq", "20"])]);
      check ("CsvStream.next is idempotent at EndOfStream",
             CsvStream.next rStr = CsvStream.EndOfStream andalso
             CsvStream.next rStr = CsvStream.EndOfStream);
      check ("CsvStream 1-byte chunk invariance", ev1Byte = evStr);
      check ("CsvStream.fold counts data rows", foldedCount = 2);
      check ("CsvStream.writerToSink emits exact RFC 4180 CRLF", written = sample);
      check ("CsvStream maxInputBytes raises LimitError",
             case limitErr of SOME {kind = CsvPos.LimitError, ...} => true | _ => false);
      check ("CsvStream syntax error carries line/column and formats cleanly",
             case syntaxErr of
               SOME (info as {kind = CsvPos.SyntaxError, span, ...}) =>
                 #line (#startPos span) = 2 andalso
                 String.isSubstring "SyntaxError" (CsvPos.formatError info)
             | _ => false)
    end

  fun testAuditRegressions () =
    let
      val d = Csv.defaultOptions
      val eqInf = Expect.equal (inferredEq, showInferredList)

      (* 1. inferSchema ragged row 0 wider than header is non-nullable; row 1 wider is nullable *)
      val infRagged0 = Csv.inferSchema {options = d, sampleRows = 10} "a,b\n1,2,3\n4,5,6\n"
      val infRagged1 = Csv.inferSchema {options = d, sampleRows = 10} "a,b\n1,2\n3,4,5\n"

      (* 2. inferSchema trailing-dot & overflowing floats -> TString, valid floats -> TReal *)
      val infFloats =
        Csv.inferSchema {options = d, sampleRows = 10}
          "tdot,tdote,ovf,ldot,sci\n1.,1.e5,1e999,.5,-2.5e-3\n"

      (* 3. quote = space with trimWhitespace = true does not trim quote chars *)
      val spQuoteOpts =
        withOpts {delim = #",", quote = #" ", hasHeader = true, trimWhitespace = true,
                  missingTokens = [""], maxRows = 100, maxFields = 16, maxCellBytes = 1024}
      val spQuoteCfg : CsvConfig.config = {
        delim = #",", quote = #" ", hasHeader = true, trimWhitespace = true,
        missingTokens = [""], limits = CsvConfig.defaultLimits
      }
      val spTbl = mkTable (["h1", "h2"], [["a,b", "x y"], ["plain", "\tval\t"]])
      val spEncoded = Csv.toString spQuoteOpts spTbl
      val spParsed = Csv.parseString spQuoteOpts spEncoded
      val spStreamEvs = CsvStream.toList (CsvStream.fromString spQuoteCfg "\t a,b \t,\t x  y \t\n\t 1 \t,2\n")

      (* 4. CsvStream.fromSource caps readAt <= maxInputBytes + 1 and emits 1-based span on limit *)
      val rawBytes = Byte.stringToBytes "a,b\n1234567890,z\n"
      val rawLen = Word8Vector.length rawBytes
      val overSrc = ByteSource.fromReader {
        size = IntInf.fromInt rawLen,
        readAt = fn (off, len) =>
          let
            val offI = IntInf.toInt off
            val take = Int.min (len, Int.max (0, rawLen - offI))
          in
            Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, offI, SOME take))
          end,
        close = fn () => ()
      }
      val lim8Cfg : CsvConfig.config = {
        delim = #",", quote = #"\"", hasHeader = true, trimWhitespace = false,
        missingTokens = [""],
        limits = {maxRows = 10, maxFields = 10, maxCellBytes = 100, maxInputBytes = IntInf.fromInt 8}
      }
      val limSrcErr =
        (ignore (CsvStream.toList (CsvStream.fromSource lim8Cfg overSrc)); NONE)
        handle CsvPos.CsvError info => SOME info

      val smallBytes = Byte.stringToBytes "a,b\n1,2\n"
      val smallLen = Word8Vector.length smallBytes
      val maxReqRef = ref 0
      val boundedSrc = ByteSource.fromReader {
        size = IntInf.fromInt smallLen,
        readAt = fn (off, len) =>
          let
            val offI = IntInf.toInt off
            val take = Int.min (len, Int.max (0, smallLen - offI))
          in
            if len > !maxReqRef then maxReqRef := len else ();
            Word8VectorSlice.vector (Word8VectorSlice.slice (smallBytes, offI, SOME take))
          end,
        close = fn () => ()
      }
      val boundedEvs = CsvStream.toList (CsvStream.fromSource lim8Cfg boundedSrc)

      (* 5. After fatal syntax error, subsequent CsvStream.next returns EndOfStream *)
      val badReader = CsvStream.fromString CsvConfig.defaultConfig "a,b\n1,foo\"bar\n2,3\n"
      val _ = CsvStream.next badReader
      val hitSyntax =
        (ignore (CsvStream.next badReader); false)
        handle CsvPos.CsvError {kind = CsvPos.SyntaxError, ...} => true
      val afterErr = CsvStream.next badReader

      (* 6. Zero boundary limits *)
      val zeroRowOpts = setLimits (0, 10, 100) d
      val zeroCellOpts = setLimits (10, 10, 0) (setHasHeader false d)
    in
      eqInf ("ragged wider first data row does not falsely mark extra column nullable",
             [{name = "a", colType = Csv.TInt, nullable = false},
              {name = "b", colType = Csv.TInt, nullable = false},
              {name = "col_2", colType = Csv.TInt, nullable = false}],
             fn () => infRagged0);
      eqInf ("ragged wider later data row marks extra column nullable",
             [{name = "a", colType = Csv.TInt, nullable = false},
              {name = "b", colType = Csv.TInt, nullable = false},
              {name = "col_2", colType = Csv.TInt, nullable = true}],
             fn () => infRagged1);
      eqInf ("trailing-dot & overflowing floats infer TString while valid floats infer TReal",
             [{name = "tdot", colType = Csv.TString, nullable = false},
              {name = "tdote", colType = Csv.TString, nullable = false},
              {name = "ovf", colType = Csv.TString, nullable = false},
              {name = "ldot", colType = Csv.TReal, nullable = false},
              {name = "sci", colType = Csv.TReal, nullable = false}],
             fn () => infFloats);
      eqTable ("quote = space with trimWhitespace = true roundtrip", spTbl, fn () => spParsed);
      check ("CsvStream quote = space with trimWhitespace = true preserves quotes",
             spStreamEvs = [CsvStream.Header (vec ["a,b", "x y"]),
                            CsvStream.Row (0, vec ["1", "2"])]);
      check ("fromSource caps readAt <= maxInputBytes + 1 and uses 1-based span on limit",
             !maxReqRef <= 9
             andalso boundedEvs = [CsvStream.Header (vec ["a", "b"]),
                                   CsvStream.Row (0, vec ["1", "2"])]
             andalso (case limSrcErr of
                        SOME {kind = CsvPos.LimitError, span, ...} =>
                          #line (#startPos span) >= 1 andalso #column (#startPos span) >= 1
                      | _ => false));
      check ("CsvStream.next returns EndOfStream after fatal SyntaxError",
             hitSyntax andalso afterErr = CsvStream.EndOfStream);
      eqTable ("maxRows = 0 allows header-only CSV", mkTable (["a", "b"], []),
               fn () => Csv.parseString zeroRowOpts "a,b\n");
      raisesCsv ("maxRows = 0 rejects first data row",
                 fn () => Csv.parseString zeroRowOpts "a,b\n1,2\n");
      eqTable ("maxCellBytes = 0 allows empty cells", mkTable ([], [["", ""]]),
               fn () => Csv.parseString zeroCellOpts ",\n")
    end

  val tests =
    Test.describe "csv"
      [Test.it "options-and-missing" testOptionsAndMissing,
       Test.it "parse-basic" testParseBasic,
       Test.it "parse-quoting-and-whitespace" testParseQuotingAndWhitespace,
       Test.it "malformed-errors" testMalformedErrors,
       Test.it "dos-limits" testDosLimits,
       Test.it "fold-string-and-file" testFoldStringAndFile,
       Test.it "scan-slices" testScanSlices,
       Test.it "infer-schema" testInferSchema,
       Test.it "serialize-roundtrip" testSerializeRoundtrip,
       Test.it "b18-regressions" testB18Regressions,
       Test.it "csv-stream-pos-config" testCsvStreamPosConfig,
       Test.it "audit-regressions" testAuditRegressions]
end

structure CsvTestMain = Main (struct val name = "csv" val tests = CsvTest.tests end)
val () = CsvTestMain.main ()
