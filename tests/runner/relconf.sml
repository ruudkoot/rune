(* Pure-SML Relational Algebra, Columnar DataFrame, CSV, OLAP, Window,
   As-Of Join, SQLite Pushdown, WCOJ & DBSP IVM Differential Oracle Runner
   (`bin/rune-external relconf`, docs/plans/lib/relation.md M13).

   Verifies 7 differential conformance groups against live host Python 3
   (/usr/bin/python3 with csv, sqlite3, numpy, scipy) AND Rune's lib/sqlite,
   plus --no-oracle deterministic offline checks and graceful SKIP handling
   when optional Python packages are absent:
     1. csv/rfc4180-and-infer
     2. rel/algebra-and-joins
     3. rel/rolap-cube-rollup-grouping-sets
     4. rel/windows-and-stats
     5. rel/asof-join
     6. rel/sqlite-pushdown
     7. rel/ivm-and-wcoj *)
structure RelConf : sig val run : string list -> unit end =
struct
  infix 1 |>
  fun x |> f = f x

  val tmpSeq : int ref = ref 0

  val allCaseNames : string list = [
    "csv/rfc4180-and-infer",
    "rel/algebra-and-joins",
    "rel/rolap-cube-rollup-grouping-sets",
    "rel/windows-and-stats",
    "rel/asof-join",
    "rel/sqlite-pushdown",
    "rel/ivm-and-wcoj"
  ]

  val relTol : real = 1.0e~9
  val absTol : real = 1.0e~12

  (* ---- Shell, Temp-Dir, File & Formatting Helpers ---- *)

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if (OS.FileSys.isLink path handle OS.SysErr _ => false) then
       OS.FileSys.remove path
     else if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun hexEncode (s : string) : string =
    let
      val hexDigits = "0123456789abcdef"
      val n = String.size s
      fun nibble k = String.str (String.sub (hexDigits, k))
      fun go (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val code = Char.ord (String.sub (s, i))
            val hi = code div 16
            val lo = code mod 16
          in
            go (i + 1, nibble lo :: nibble hi :: acc)
          end
    in
      go (0, [])
    end

  fun vecToList v = Vector.foldr (op ::) [] v

  fun fmtReal (r : real) : string =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then (if r > 0.0 then "inf" else "-inf")
    else if Real.== (r, 0.0) then "0.0"
    else
      String.translate (fn #"~" => "-" | c => String.str c)
        (Real.fmt (StringCvt.SCI (SOME 15)) r)

  fun realApprox (a : real, b : real) : bool =
    if Real.isNan a andalso Real.isNan b then true
    else if not (Real.isFinite a) andalso not (Real.isFinite b) then
      (a > 0.0 andalso b > 0.0) orelse (a < 0.0 andalso b < 0.0)
    else if Real.isFinite a andalso Real.isFinite b then
      Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))
    else false

  fun realOptApprox (NONE, NONE) = true
    | realOptApprox (SOME a, SOME b) = realApprox (a, b)
    | realOptApprox _ = false

  fun parsePyFloat (s : string) : real option =
    let
      val t = trim s
    in
      if t = "inf" orelse t = "+inf" then SOME (1.0 / 0.0)
      else if t = "-inf" then SOME (~1.0 / 0.0)
      else if t = "nan" orelse t = "NaN" then SOME (0.0 / 0.0)
      else Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) t)
    end

  (* ---- Context & Oracle Probes ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    pyBaseAvailable : bool,
    pySciAvailable : bool,
    verbose : bool,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    case #filter c of
      NONE => true
    | SOME sub => String.isSubstring sub name

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS relconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ name ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL relconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP relconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, name : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, name, detail)
    else recordFail (c, name, detail)

  fun hasPythonBase () : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c 'import csv, sqlite3, sys; v = sqlite3.sqlite_version_info; sys.exit(0 if v >= (3, 45, 0) else 1)' >/dev/null 2>&1"))

  fun hasPythonNumpyScipy () : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c 'import sqlite3, numpy, scipy' >/dev/null 2>&1"))

  fun runPythonFile (dir : string, script : string, args : string list) : bool * string * string =
    let
      val pyPath = joinPath (dir, "oracle.py")
      val outPath = joinPath (dir, "py_out.txt")
      val errPath = joinPath (dir, "py_err.txt")
      val () = writeTextFile (pyPath, script)
      val argStr = String.concatWith " " (List.map shQuote args)
      val cmd =
        "/usr/bin/python3 " ^ shQuote pyPath
        ^ (if argStr = "" then "" else " " ^ argStr)
        ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath
      val ok = OS.Process.isSuccess (OS.Process.system cmd)
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
    in
      (ok, outTxt, errTxt)
    end

  fun parseLinesNonEmpty (txt : string) : string list =
    List.filter (fn s => s <> "")
      (List.map (fn s =>
        let val n = String.size s
        in if n > 0 andalso String.sub (s, n - 1) = #"\r" then String.substring (s, 0, n - 1) else s end)
        (String.fields (fn c => c = #"\n") txt))

  (* ---- Canonical Cell & Row Serialization for Differential Parity ---- *)

  fun encodeColCell (d : RelCol.col_data, rowIdx : int) : string =
    if RelCol.isNullAt (d, rowIdx) then "N"
    else
      case RelCol.dataKind d of
        RelCol.KReal =>
          (case RelCol.showOptAt (d, rowIdx) of
             NONE => "N"
           | SOME s =>
               (case parsePyFloat s of
                  SOME r => "R:" ^ fmtReal r
                | NONE => "R:" ^ s))
      | RelCol.KInt =>
          "I:" ^ Option.getOpt (RelCol.showOptAt (d, rowIdx), "")
      | RelCol.KInt64 =>
          "I:" ^ Option.getOpt (RelCol.showOptAt (d, rowIdx), "")
      | RelCol.KBool =>
          (case RelCol.showOptAt (d, rowIdx) of
             SOME "true" => "I:1"
           | SOME "false" => "I:0"
           | SOME s => "T:" ^ hexEncode s
           | NONE => "N")
      | RelCol.KDate =>
          "T:" ^ hexEncode (Option.getOpt (RelCol.showOptAt (d, rowIdx), ""))
      | RelCol.KString =>
          "T:" ^ hexEncode (Option.getOpt (RelCol.showOptAt (d, rowIdx), ""))
      | _ =>
          "T:" ^ hexEncode (Option.getOpt (RelCol.showOptAt (d, rowIdx), ""))

  fun relToEncodedRows (r : Rel.t) : string list =
    let
      val m = Rel.materialize r
      val nr = Rel.nrows m
      val cols = Rel.columns m
    in
      List.tabulate (nr, fn i =>
        String.concatWith "|" (List.map (fn d => encodeColCell (d, i)) cols))
    end

  fun encodeSqliteCell (v : SqliteValue.value) : string =
    case v of
      SqliteValue.Null => "N"
    | SqliteValue.Int i =>
        "I:" ^ (if i < (0 : Int64.int) then "-" ^ Int64.toString (Int64.~ i) else Int64.toString i)
    | SqliteValue.Real r => "R:" ^ fmtReal r
    | SqliteValue.Text s => "T:" ^ hexEncode s
    | SqliteValue.Blob b => "T:" ^ hexEncode (Byte.bytesToString b)

  fun querySqliteEncodedRows (db : Sqlite.db, sql : string) : string list =
    List.map (fn row => String.concatWith "|" (List.map encodeSqliteCell (Sqlite.columnValues row)))
      (Sqlite.query (db, sql, []))

  fun cellsEqual (a : string, b : string) : bool =
    if a = b then true
    else if String.isPrefix "R:" a andalso String.isPrefix "R:" b then
      (case (parsePyFloat (String.extract (a, 2, NONE)),
             parsePyFloat (String.extract (b, 2, NONE))) of
         (SOME ra, SOME rb) => realApprox (ra, rb)
       | _ => false)
    else false

  fun rowsEqual (r1 : string, r2 : string) : bool =
    let
      val c1 = String.fields (fn c => c = #"|") r1
      val c2 = String.fields (fn c => c = #"|") r2
    in
      List.length c1 = List.length c2 andalso ListPair.all cellsEqual (c1, c2)
    end

  fun rowListsEqual (xs : string list, ys : string list) : bool =
    List.length xs = List.length ys andalso ListPair.all rowsEqual (xs, ys)

  fun rowListsSortedEqual (xs : string list, ys : string list) : bool =
    let
      val sx = ListSort.sort String.compare xs
      val sy = ListSort.sort String.compare ys
    in
      rowListsEqual (sx, sy)
    end

  fun parseSections (lines : string list) : string list list =
    let
      fun split ([], cur, acc) =
            let val acc' = if List.null cur then acc else List.rev cur :: acc
            in List.rev acc' end
        | split (l :: ls, cur, acc) =
            if String.isPrefix "---SEC " l then
              let val acc' = if List.null cur then acc else List.rev cur :: acc
              in split (ls, [], acc') end
            else
              split (ls, l :: cur, acc)
    in
      split (lines, [], [])
    end

  fun listEqBy eq ([], []) = true
    | listEqBy eq (x :: xs, y :: ys) = eq (x, y) andalso listEqBy eq (xs, ys)
    | listEqBy _ _ = false

  fun optEqBy eq (NONE, NONE) = true
    | optEqBy eq (SOME a, SOME b) = eq (a, b)
    | optEqBy _ _ = false

  fun optListEqBy eq (xs, ys) = listEqBy (optEqBy eq) (xs, ys)

  fun splitDelimited (sep : char) (s : string) : string list =
    if s = "" then [] else String.fields (fn c => c = sep) s

  (* ====================================================================== *)
  (* 1. csv/rfc4180-and-infer                                               *)
  (* ====================================================================== *)

  fun runGroup1Csv (c : ctx) : unit =
    let
      val name = "csv/rfc4180-and-infer"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val csvPayload =
            "id,big,score,active,joined,note\r\n" ^
            "1,5000000000000000000,12.5,true,2026-01-15,\"hello, world\"\r\n" ^
            "2,42,-3.25,false,2026-02-28,\"line1\nline2\"\r\n" ^
            "3,,0.0,TRUE,2026-03-01,\"say \"\"hi\"\"\"\r\n" ^
            "4,100,1e2,FALSE,2026-12-31,\r\n"

          val tsvPayload =
            "k\tv\tnote\n" ^
            "10\t20.5\t\"tab\there\"\n" ^
            "30\t40.25\t\"multi\r\nline\"\n"

          val parsedCsv = Csv.parseString Csv.defaultOptions csvPayload
          val parsedTsv = Csv.parseString Csv.tsvOptions tsvPayload

          (* foldString & scanSlices agreement *)
          val foldedRows =
            List.rev (Csv.foldString Csv.defaultOptions
              (fn (_, _, flds, acc) => flds :: acc) [] csvPayload)
          val sliceRows =
            List.rev (Csv.scanSlices Csv.defaultOptions
              (fn (_, sls, acc) => Vector.map Substring.string sls :: acc) [] csvPayload)

          (* Roundtrip CSV -> RelIo -> CSV -> parse *)
          val inferred = Csv.inferSchema {options = Csv.defaultOptions, sampleRows = 100} csvPayload
          val relInferred = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 100} csvPayload
          val csvOut = RelIo.toCsvString Csv.defaultOptions relInferred
          val reparsed = Csv.parseString Csv.defaultOptions csvOut

          val inferredExpected = [
            {name = "id", colType = Csv.TInt, nullable = false},
            {name = "big", colType = Csv.TInt64, nullable = true},
            {name = "score", colType = Csv.TReal, nullable = false},
            {name = "active", colType = Csv.TBool, nullable = false},
            {name = "joined", colType = Csv.TDate, nullable = false},
            {name = "note", colType = Csv.TString, nullable = true}
          ]

          val offlineOk =
            #headers parsedCsv = Vector.fromList ["id", "big", "score", "active", "joined", "note"]
            andalso Vector.length (#rows parsedCsv) = 4
            andalso Vector.fromList foldedRows = #rows parsedCsv
            andalso Vector.fromList sliceRows = #rows parsedCsv
            andalso #headers parsedTsv = Vector.fromList ["k", "v", "note"]
            andalso Vector.length (#rows parsedTsv) = 2
            andalso inferred = inferredExpected
            andalso Rel.nrows relInferred = 4
            andalso #headers reparsed = #headers parsedCsv
            andalso Vector.length (#rows reparsed) = 4
            andalso Vector.sub (Vector.sub (#rows parsedCsv, 2), 5) = "say \"hi\""
            andalso Vector.sub (Vector.sub (#rows parsedCsv, 1), 5) = "line1\nline2"
            andalso Vector.sub (Vector.sub (#rows parsedTsv, 1), 2) = "multi\r\nline"
            andalso Csv.parseString Csv.defaultOptions (Csv.toString Csv.defaultOptions parsedCsv) = parsedCsv

          fun encodeCsvTable (tbl : Csv.table) : string list =
            let
              fun encRow v =
                String.concatWith "|" (List.map hexEncode (vecToList v))
            in
              encRow (#headers tbl) :: List.map encRow (vecToList (#rows tbl))
            end
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline RFC 4180 CSV/TSV parse, foldString, scanSlices, roundtrip, inferSchema")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then
              recordFail (c, name, "python3 csv oracle unavailable under --oracle-check")
            else
              recordSkip (c, name, "python3 unavailable")
          else
            withTempDir "relconf-csv" (fn dir =>
              let
                val csvPath = joinPath (dir, "in.csv")
                val tsvPath = joinPath (dir, "in.tsv")
                val rtPath = joinPath (dir, "rt.csv")
                val () = writeTextFile (csvPath, csvPayload)
                val () = writeTextFile (tsvPath, tsvPayload)
                val () = writeTextFile (rtPath, csvOut)
                val pyScript =
                  "import csv, sys\n" ^
                  "def dump(path, delim):\n" ^
                  "    with open(path, 'r', encoding='utf-8', newline='') as f:\n" ^
                  "        r = csv.reader(f, delimiter=delim, quotechar='\"', doublequote=True, strict=True)\n" ^
                  "        for row in r:\n" ^
                  "            print('|'.join(cell.encode('utf-8').hex() for cell in row))\n" ^
                  "print('---SEC csv')\n" ^
                  "dump(sys.argv[1], ',')\n" ^
                  "print('---SEC tsv')\n" ^
                  "dump(sys.argv[2], '\\t')\n" ^
                  "print('---SEC rt')\n" ^
                  "dump(sys.argv[3], ',')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [csvPath, tsvPath, rtPath])
                val secs = parseSections (parseLinesNonEmpty pyOut)
                val oracleOk =
                  pyOk andalso List.length secs = 3 andalso
                  encodeCsvTable parsedCsv = List.nth (secs, 0) andalso
                  encodeCsvTable parsedTsv = List.nth (secs, 1) andalso
                  encodeCsvTable reparsed = List.nth (secs, 2)
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then "RFC 4180 CSV/TSV, quoting, roundtrip & inferSchema match Python csv.reader"
                  else "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " err=" ^ pyErr)
              end)
        end
    end

  (* ====================================================================== *)
  (* 2. rel/algebra-and-joins                                               *)
  (* ====================================================================== *)

  fun runGroup2Algebra (c : ctx) : unit =
    let
      val name = "rel/algebra-and-joins"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val cId = RelCol.int "id"
          val cDept = RelCol.int "dept"
          val cSal = RelCol.real "sal"
          val cSal2 = RelCol.real "sal2"
          val cBonus = RelCol.int "bonus"
          val cDname = RelCol.string "dname"
          val cTag = RelCol.string "tag"

          val emp =
            Rel.addKey [RelCol.any cId]
              (Rel.fromColumns
                [RelCol.fromList cId [1, 2, 3, 4, 5],
                 RelCol.fromOptList cDept [SOME 10, SOME 10, SOME 20, NONE, SOME 40],
                 RelCol.fromList cSal [100.0, 200.0, 150.0, 80.0, 300.0],
                 RelCol.fromOptList cBonus [SOME 10, NONE, SOME 20, SOME 5, NONE]])

          val dept =
            Rel.addKey [RelCol.any cDept]
              (Rel.fromColumns
                [RelCol.fromList cDept [10, 20, 30],
                 RelCol.fromList cDname ["eng", "sales", "ops"]])

          (* select with 3-valued Kleene logic: isTrue (and3 (gt3 (sal, 90), or3 (eq3 (dept, 10), isNull bonus))) *)
          val predKleene =
            RelExpr.isTrue
              (RelExpr.and3
                (RelExpr.gt3 (RelExpr.col cSal, RelExpr.litReal 90.0),
                 RelExpr.or3 (RelExpr.eq3 (RelExpr.col cDept, RelExpr.litInt 10),
                              RelExpr.isNull (RelExpr.col cBonus))))
          val rSelect =
            emp
            |> Rel.select predKleene
            |> Rel.extend (cSal2, RelExpr.mul (RelExpr.col cSal, RelExpr.litReal 1.1))
            |> Rel.project [RelCol.any cId, RelCol.any cSal2]

          val rEquijoin =
            Rel.equijoin [RelCol.any cDept] (emp, dept)
            |> Rel.project [RelCol.any cId, RelCol.any cDept, RelCol.any cDname, RelCol.any cSal]

          val rLeft =
            Rel.leftJoin [RelCol.any cDept] (emp, dept)
            |> Rel.project [RelCol.any cId, RelCol.any cDept, RelCol.any cDname]

          (* Relational division: R(id, tag) / S(tag) *)
          val rDivLeft =
            Rel.fromColumns
              [RelCol.fromList cId  [1,   1,   1,   2,   2,   3,   3,   4],
               RelCol.fromList cTag ["a", "b", "c", "a", "b", "a", "c", "b"]]
          val rDivRight =
            Rel.fromColumns
              [RelCol.fromList cTag ["a", "b"]]
          val rDivide = Rel.divide (rDivLeft, rDivRight)

          (* Set ops: union, intersect, difference, distinct *)
          val sA = Rel.fromColumns [RelCol.fromList cId [1, 2, 2, 3, 4]]
          val sB = Rel.fromColumns [RelCol.fromList cId [3, 4, 4, 5]]
          val rUnion = Rel.union (sA, sB)
          val rInter = Rel.intersect (sA, sB)
          val rDiff = Rel.difference (sA, sB)
          val rDist = Rel.distinct sA

          val offlineOk =
            Rel.nrows rSelect = 3 andalso
            Rel.nrows rEquijoin = 3 andalso
            Rel.nrows rLeft = 5 andalso
            vecToList (Rel.getCol cId (Rel.toRel (Rel.orderBy [RelExpr.Order.asc cId] rDivide))) = [1, 2] andalso
            vecToList (Rel.getCol cId (Rel.toRel (Rel.orderBy [RelExpr.Order.asc cId] rUnion))) = [1, 2, 3, 4, 5] andalso
            vecToList (Rel.getCol cId (Rel.toRel (Rel.orderBy [RelExpr.Order.asc cId] rInter))) = [3, 4] andalso
            vecToList (Rel.getCol cId (Rel.toRel (Rel.orderBy [RelExpr.Order.asc cId] rDiff))) = [1, 2] andalso
            vecToList (Rel.getCol cId (Rel.toRel (Rel.orderBy [RelExpr.Order.asc cId] rDist))) = [1, 2, 3, 4]
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline select/Kleene/project/extend/equijoin/leftJoin/divide/union/intersect/difference/distinct")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then
              recordFail (c, name, "python3 sqlite3 oracle unavailable under --oracle-check")
            else
              recordSkip (c, name, "python3/sqlite3 unavailable")
          else
            withTempDir "relconf-alg" (fn dir =>
              let
                val pyScript =
                  "import sqlite3\n" ^
                  "conn = sqlite3.connect(':memory:')\n" ^
                  "cur = conn.cursor()\n" ^
                  "cur.execute('CREATE TABLE emp (id INT, dept INT, sal REAL, bonus INT)')\n" ^
                  "cur.executemany('INSERT INTO emp VALUES (?,?,?,?)', [\n" ^
                  "  (1, 10, 100.0, 10), (2, 10, 200.0, None), (3, 20, 150.0, 20),\n" ^
                  "  (4, None, 80.0, 5), (5, 40, 300.0, None)])\n" ^
                  "cur.execute('CREATE TABLE dept (dept INT, dname TEXT)')\n" ^
                  "cur.executemany('INSERT INTO dept VALUES (?,?)', [(10,'eng'),(20,'sales'),(30,'ops')])\n" ^
                  "cur.execute('CREATE TABLE divL (id INT, tag TEXT)')\n" ^
                  "cur.executemany('INSERT INTO divL VALUES (?,?)', [(1,'a'),(1,'b'),(1,'c'),(2,'a'),(2,'b'),(3,'a'),(3,'c'),(4,'b')])\n" ^
                  "cur.execute('CREATE TABLE divR (tag TEXT)')\n" ^
                  "cur.executemany('INSERT INTO divR VALUES (?)', [('a',),('b',)])\n" ^
                  "cur.execute('CREATE TABLE sA (id INT)')\n" ^
                  "cur.executemany('INSERT INTO sA VALUES (?)', [(1,),(2,),(2,),(3,),(4,)])\n" ^
                  "cur.execute('CREATE TABLE sB (id INT)')\n" ^
                  "cur.executemany('INSERT INTO sB VALUES (?)', [(3,),(4,),(4,),(5,)])\n" ^
                  "def enc(v):\n" ^
                  "    if v is None: return 'N'\n" ^
                  "    if isinstance(v, float): return f'R:{v:.15e}'\n" ^
                  "    if isinstance(v, int): return f'I:{v}'\n" ^
                  "    return 'T:' + str(v).encode('utf-8').hex()\n" ^
                  "def dump(sec, sql):\n" ^
                  "    print('---SEC ' + sec)\n" ^
                  "    for row in cur.execute(sql):\n" ^
                  "        print('|'.join(enc(x) for x in row))\n" ^
                  "dump('select', 'SELECT id, sal * 1.1 FROM emp WHERE (sal > 90.0) AND ((dept = 10) OR (bonus IS NULL))')\n" ^
                  "dump('equijoin', 'SELECT e.id, e.dept, d.dname, e.sal FROM emp e INNER JOIN dept d ON e.dept = d.dept')\n" ^
                  "dump('leftjoin', 'SELECT e.id, e.dept, d.dname FROM emp e LEFT JOIN dept d ON e.dept = d.dept')\n" ^
                  "dump('divide', 'SELECT l.id FROM divL l INNER JOIN divR r ON l.tag = r.tag GROUP BY l.id HAVING COUNT(DISTINCT l.tag) = (SELECT COUNT(*) FROM divR)')\n" ^
                  "dump('union', 'SELECT id FROM sA UNION SELECT id FROM sB')\n" ^
                  "dump('inter', 'SELECT id FROM sA INTERSECT SELECT id FROM sB')\n" ^
                  "dump('diff', 'SELECT id FROM sA EXCEPT SELECT id FROM sB')\n" ^
                  "dump('dist', 'SELECT DISTINCT id FROM sA')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val secs = parseSections (parseLinesNonEmpty pyOut)
                val oracleOk =
                  pyOk andalso List.length secs = 8 andalso
                  rowListsSortedEqual (relToEncodedRows rSelect, List.nth (secs, 0)) andalso
                  rowListsSortedEqual (relToEncodedRows rEquijoin, List.nth (secs, 1)) andalso
                  rowListsSortedEqual (relToEncodedRows rLeft, List.nth (secs, 2)) andalso
                  rowListsSortedEqual (relToEncodedRows rDivide, List.nth (secs, 3)) andalso
                  rowListsSortedEqual (relToEncodedRows rUnion, List.nth (secs, 4)) andalso
                  rowListsSortedEqual (relToEncodedRows rInter, List.nth (secs, 5)) andalso
                  rowListsSortedEqual (relToEncodedRows rDiff, List.nth (secs, 6)) andalso
                  rowListsSortedEqual (relToEncodedRows rDist, List.nth (secs, 7))
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then "all 8 relational algebra/join/division/set ops match Python sqlite3"
                  else "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " err=" ^ pyErr)
              end)
        end
    end

  (* ====================================================================== *)
  (* 3. rel/rolap-cube-rollup-grouping-sets                                 *)
  (* ====================================================================== *)

  fun runGroup3Rolap (c : ctx) : unit =
    let
      val name = "rel/rolap-cube-rollup-grouping-sets"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val cReg = RelCol.string "region"
          val cCat = RelCol.string "cat"
          val cYr = RelCol.int "yr"
          val cAmt = RelCol.real "amt"
          val cVip = RelCol.bool "vip"

          val cSum = RelCol.real "sum_amt"
          val cVipSum = RelCol.real "vip_sum"
          val cCnt = RelCol.int "cnt"
          val cDistCat = RelCol.int "dist_cat"
          val cGrp2 = RelCol.int "grp2"
          val cGrp3 = RelCol.int "grp3"

          val sales =
            Rel.fromColumns
              [RelCol.fromList cReg ["US", "US", "EU", "EU", "US", "APAC"],
               RelCol.fromList cCat ["A",  "B",  "A",  "A",  "A",  "B"],
               RelCol.fromList cYr  [2025, 2025, 2025, 2026, 2026, 2026],
               RelCol.fromList cAmt [10.0, 20.0, 30.0, 5.0,  15.0, 40.0],
               RelCol.fromList cVip [true, false, true, false, true, false]]

          val aggs2 = [
            RelExpr.Agg.sum (cSum, cAmt),
            RelExpr.Agg.filter (RelExpr.col cVip, RelExpr.Agg.sum (cVipSum, cAmt)),
            RelExpr.Agg.count cCnt,
            RelExpr.Agg.grouping (cGrp2, [RelCol.any cReg, RelCol.any cCat])
          ]

          val aggs3 = [
            RelExpr.Agg.sum (cSum, cAmt),
            RelExpr.Agg.filter (RelExpr.col cVip, RelExpr.Agg.sum (cVipSum, cAmt)),
            RelExpr.Agg.count cCnt,
            RelExpr.Agg.countDistinct (cDistCat, RelCol.any cCat),
            RelExpr.Agg.grouping (cGrp3, [RelCol.any cReg, RelCol.any cCat, RelCol.any cYr])
          ]

          fun cfgLattice (lat : bool) : RelPlan.opt_config = {
            pruneProjections = #pruneProjections RelPlan.defaultConfig,
            pushPredicates = #pushPredicates RelPlan.defaultConfig,
            fuseFilters = #fuseFilters RelPlan.defaultConfig,
            pushToBackends = #pushToBackends RelPlan.defaultConfig,
            latticeRollup = lat,
            autoCyclicWcoj = #autoCyclicWcoj RelPlan.defaultConfig
          }

          val rGroupingSets =
            Rel.groupingSets [[RelCol.any cReg, RelCol.any cCat], [RelCol.any cCat], []] aggs2 sales
          val rRollup =
            Rel.rollup [RelCol.any cReg, RelCol.any cCat] aggs2 sales
          val rCubeLat =
            Rel.materializeWith (cfgLattice true)
              (Rel.cube [RelCol.any cReg, RelCol.any cCat, RelCol.any cYr] aggs3 sales)
          val rCubeNoLat =
            Rel.materializeWith (cfgLattice false)
              (Rel.cube [RelCol.any cReg, RelCol.any cCat, RelCol.any cYr] aggs3 sales)

          val offlineOk =
            Rel.nrows rGroupingSets = 7 andalso
            Rel.nrows rRollup = 8 andalso
            rowListsSortedEqual (relToEncodedRows rCubeLat, relToEncodedRows rCubeNoLat)
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline groupingSets, rollup, cube (lattice vs naive), Agg.grouping & Agg.filter")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then
              recordFail (c, name, "python3 sqlite3 oracle unavailable under --oracle-check")
            else
              recordSkip (c, name, "python3/sqlite3 unavailable")
          else
            withTempDir "relconf-rolap" (fn dir =>
              let
                val pyScript =
                  "import sqlite3\n" ^
                  "conn = sqlite3.connect(':memory:')\n" ^
                  "cur = conn.cursor()\n" ^
                  "cur.execute('CREATE TABLE sales (region TEXT, cat TEXT, yr INT, amt REAL, vip INT)')\n" ^
                  "cur.executemany('INSERT INTO sales VALUES (?,?,?,?,?)', [\n" ^
                  "  ('US','A',2025,10.0,1), ('US','B',2025,20.0,0), ('EU','A',2025,30.0,1),\n" ^
                  "  ('EU','A',2026,5.0,0), ('US','A',2026,15.0,1), ('APAC','B',2026,40.0,0)])\n" ^
                  "def enc(v):\n" ^
                  "    if v is None: return 'N'\n" ^
                  "    if isinstance(v, float): return f'R:{v:.15e}'\n" ^
                  "    if isinstance(v, int): return f'I:{v}'\n" ^
                  "    return 'T:' + str(v).encode('utf-8').hex()\n" ^
                  "def qset(dims, active, extra_dist=False):\n" ^
                  "    sel_dims = [d if d in active else 'NULL' for d in dims]\n" ^
                  "    gmask = 0\n" ^
                  "    for d in dims:\n" ^
                  "        gmask = gmask * 2 + (0 if d in active else 1)\n" ^
                  "    aggs = ['SUM(amt)', 'SUM(amt) FILTER (WHERE vip = 1)', 'COUNT(*)']\n" ^
                  "    if extra_dist:\n" ^
                  "        aggs.append('COUNT(DISTINCT cat)')\n" ^
                  "    aggs.append(str(gmask))\n" ^
                  "    grp = (' GROUP BY ' + ', '.join(active)) if active else ''\n" ^
                  "    sql = 'SELECT ' + ', '.join(sel_dims + aggs) + ' FROM sales' + grp\n" ^
                  "    return list(cur.execute(sql))\n" ^
                  "def dump(sec, dims, sets, extra_dist=False):\n" ^
                  "    print('---SEC ' + sec)\n" ^
                  "    for s in sets:\n" ^
                  "        for row in qset(dims, s, extra_dist):\n" ^
                  "            print('|'.join(enc(x) for x in row))\n" ^
                  "dump('gs', ['region','cat'], [['region','cat'], ['cat'], []])\n" ^
                  "dump('rollup', ['region','cat'], [['region','cat'], ['region'], []])\n" ^
                  "cube_sets = [['region','cat','yr'],['region','cat'],['region','yr'],['cat','yr'],['region'],['cat'],['yr'],[]]\n" ^
                  "dump('cube', ['region','cat','yr'], cube_sets, True)\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val secs = parseSections (parseLinesNonEmpty pyOut)
                val oracleOk =
                  pyOk andalso List.length secs = 3 andalso
                  rowListsSortedEqual (relToEncodedRows rGroupingSets, List.nth (secs, 0)) andalso
                  rowListsSortedEqual (relToEncodedRows rRollup, List.nth (secs, 1)) andalso
                  rowListsSortedEqual (relToEncodedRows rCubeLat, List.nth (secs, 2))
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then "groupingSets, rollup & 3D cube (with FILTER & GROUPING bitmasks) match SQLite cuboids"
                  else "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " err=" ^ pyErr)
              end)
        end
    end

  (* ====================================================================== *)
  (* 4. rel/windows-and-stats                                               *)
  (* ====================================================================== *)

  fun runGroup4WindowsAndStats (c : ctx) : unit =
    let
      val name = "rel/windows-and-stats"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val cGrp = RelCol.string "grp"
          val cDay = RelCol.int "day"
          val cScore = RelCol.real "score"
          val cQty = RelCol.int "qty"

          (* Partition A: days [1, 2, 2, 5], scores [10, 20, 30, 40]
             Partition B: days [1, 4, 6],    scores [5, 15, 35] *)
          val rWin =
            Rel.fromColumns
              [RelCol.fromList cGrp   ["A",   "A",   "A",   "A",   "B",  "B",   "B"],
               RelCol.fromList cDay   [1,     2,     2,     5,     1,    4,     6],
               RelCol.fromList cScore [10.0,  20.0,  30.0,  40.0,  5.0,  15.0,  35.0],
               RelCol.fromList cQty   [1,     2,     3,     4,     10,   20,    30]]

          val cRn = RelCol.int "rn"
          val cTile = RelCol.int "tile"
          val cLag = RelCol.real "lag1"
          val cLead = RelCol.real "lead1"
          val cCsum = RelCol.real "csum"
          val cCsumI = RelCol.int "csumI"
          val cCprod = RelCol.real "cprod"
          val cCmin = RelCol.real "cmin"
          val cCmax = RelCol.real "cmax"
          val cRSum = RelCol.real "rsum"
          val cRMean = RelCol.real "rmean"
          val cRMin = RelCol.real "rmin"
          val cRMax = RelCol.real "rmax"
          val cRStd = RelCol.real "rstd"
          val cRRange = RelCol.real "rrange"

          val wMain =
            Rel.window [RelCol.any cGrp] [RelExpr.Order.asc cDay, RelExpr.Order.asc cScore]
              [RelExpr.Win.rowNumber cRn,
               RelExpr.Win.ntile (cTile, 2),
               RelExpr.Win.lag {out = cLag, src = cScore, offset = 1, default = SOME ~1.0},
               RelExpr.Win.lead {out = cLead, src = cScore, offset = 1, default = NONE},
               RelExpr.Win.cumsum (cCsum, cScore),
               RelExpr.Win.cumsumInt (cCsumI, cQty),
               RelExpr.Win.cumprod (cCprod, cScore),
               RelExpr.Win.cummin (cCmin, cScore),
               RelExpr.Win.cummax (cCmax, cScore),
               RelExpr.Win.rolling {out = cRSum, src = cScore, windowSize = 2, minPeriods = 1, aggOp = RelExpr.RollSum},
               RelExpr.Win.rolling {out = cRMean, src = cScore, windowSize = 2, minPeriods = 2, aggOp = RelExpr.RollMean},
               RelExpr.Win.rolling {out = cRMin, src = cScore, windowSize = 2, minPeriods = 1, aggOp = RelExpr.RollMin},
               RelExpr.Win.rolling {out = cRMax, src = cScore, windowSize = 2, minPeriods = 1, aggOp = RelExpr.RollMax},
               RelExpr.Win.rolling {out = cRStd, src = cScore, windowSize = 2, minPeriods = 2, aggOp = RelExpr.RollStd},
               RelExpr.Win.rollingRange {out = cRRange, src = cScore, by = cDay,
                                         inWindow = fn (lo, cur) => cur - lo <= 2, aggOp = RelExpr.RollSum}]
              rWin

          val cRk = RelCol.int "rk"
          val cDrk = RelCol.int "drk"
          val cPct = RelCol.real "pct"
          val cCume = RelCol.real "cume"
          val wRank =
            Rel.window [RelCol.any cGrp] [RelExpr.Order.asc cDay]
              [RelExpr.Win.rank cRk,
               RelExpr.Win.denseRank cDrk,
               RelExpr.Win.percentRank cPct,
               RelExpr.Win.cumeDist cCume]
              rWin

          (* Stats dataset with nulls *)
          val cK = RelCol.string "k"
          val cV = RelCol.real "v"
          val cStd = RelCol.real "std"
          val cVar = RelCol.real "var"
          val cMed = RelCol.real "med"
          val cQ25 = RelCol.real "q25"
          val cQ75 = RelCol.real "q75"
          val rStats =
            Rel.fromColumns
              [RelCol.fromList cK ["g1", "g1", "g1", "g1", "g1", "g2", "g2", "g2"],
               RelCol.fromOptList cV [SOME 12.0, SOME 7.0, NONE, SOME 22.0, SOME 15.0, SOME 3.0, SOME 9.0, SOME 18.0]]

          val statsAgg =
            Rel.orderBy [RelExpr.Order.asc cK]
              (Rel.groupBy [RelCol.any cK]
                [RelExpr.Agg.std (cStd, cV),
                 RelExpr.Agg.var (cVar, cV),
                 RelExpr.Agg.median (cMed, cV),
                 RelExpr.Agg.quantile (cQ25, cV, 0.25),
                 RelExpr.Agg.quantile (cQ75, cV, 0.75)]
                rStats)

          val descRows = Rel.describe rStats
          val descV = valOf (List.find (fn (d : Rel.describe_row) => #col d = "v") descRows)

          val rns = vecToList (Rel.orderedGetCol cRn wMain)
          val rks = vecToList (Rel.orderedGetCol cRk wRank)
          val drks = vecToList (Rel.orderedGetCol cDrk wRank)
          val tiles = vecToList (Rel.orderedGetCol cTile wMain)
          val pcts = vecToList (Rel.orderedGetCol cPct wRank)
          val cumes = vecToList (Rel.orderedGetCol cCume wRank)
          val lags = vecToList (Rel.orderedGetCol cLag wMain)
          val leads = vecToList (Rel.orderedGetColOpt cLead wMain)
          val csums = vecToList (Rel.orderedGetCol cCsum wMain)
          val csumIs = vecToList (Rel.orderedGetCol cCsumI wMain)
          val cprods = vecToList (Rel.orderedGetCol cCprod wMain)
          val cmins = vecToList (Rel.orderedGetCol cCmin wMain)
          val cmaxs = vecToList (Rel.orderedGetCol cCmax wMain)
          val rsums = vecToList (Rel.orderedGetCol cRSum wMain)
          val rmeans = vecToList (Rel.orderedGetColOpt cRMean wMain)
          val rmins = vecToList (Rel.orderedGetCol cRMin wMain)
          val rmaxs = vecToList (Rel.orderedGetCol cRMax wMain)
          val rstds = vecToList (Rel.orderedGetColOpt cRStd wMain)
          val rranges = vecToList (Rel.orderedGetCol cRRange wMain)

          val stStds = vecToList (Rel.orderedGetCol cStd statsAgg)
          val stVars = vecToList (Rel.orderedGetCol cVar statsAgg)
          val stMeds = vecToList (Rel.orderedGetCol cMed statsAgg)
          val stQ25s = vecToList (Rel.orderedGetCol cQ25 statsAgg)
          val stQ75s = vecToList (Rel.orderedGetCol cQ75 statsAgg)

          val offlineOk =
            rns = [1, 2, 3, 4, 1, 2, 3] andalso
            rks = [1, 2, 2, 4, 1, 2, 3] andalso
            drks = [1, 2, 2, 3, 1, 2, 3] andalso
            tiles = [1, 1, 2, 2, 1, 1, 2] andalso
            #count descV = 7 andalso #nullCount descV = 1 andalso
            listEqBy realApprox (rranges, [10.0, 30.0, 60.0, 40.0, 5.0, 15.0, 50.0])
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline all 15 window ops + describe/std/var/median/quantile")
          else if not (#pySciAvailable c) then
            if #strictOracle c then
              recordFail (c, name, "python3 sqlite3/numpy/scipy unavailable under --oracle-check")
            else
              recordSkip (c, name, "numpy/scipy unavailable")
          else
            withTempDir "relconf-win" (fn dir =>
              let
                val pyScript =
                  "import sqlite3, math\n" ^
                  "import numpy as np\n" ^
                  "import scipy.stats as st\n" ^
                  "conn = sqlite3.connect(':memory:')\n" ^
                  "cur = conn.cursor()\n" ^
                  "cur.execute('CREATE TABLE w (grp TEXT, day INT, score REAL, qty INT)')\n" ^
                  "rows = [('A',1,10.0,1),('A',2,20.0,2),('A',2,30.0,3),('A',5,40.0,4),('B',1,5.0,10),('B',4,15.0,20),('B',6,35.0,30)]\n" ^
                  "cur.executemany('INSERT INTO w VALUES (?,?,?,?)', rows)\n" ^
                  "sql_main = '''SELECT\n" ^
                  "  ROW_NUMBER() OVER (PARTITION BY grp ORDER BY day, score),\n" ^
                  "  NTILE(2) OVER (PARTITION BY grp ORDER BY day, score),\n" ^
                  "  LAG(score, 1, -1.0) OVER (PARTITION BY grp ORDER BY day, score),\n" ^
                  "  LEAD(score, 1) OVER (PARTITION BY grp ORDER BY day, score),\n" ^
                  "  SUM(score) OVER (PARTITION BY grp ORDER BY day, score ROWS UNBOUNDED PRECEDING),\n" ^
                  "  SUM(qty) OVER (PARTITION BY grp ORDER BY day, score ROWS UNBOUNDED PRECEDING),\n" ^
                  "  MIN(score) OVER (PARTITION BY grp ORDER BY day, score ROWS UNBOUNDED PRECEDING),\n" ^
                  "  MAX(score) OVER (PARTITION BY grp ORDER BY day, score ROWS UNBOUNDED PRECEDING),\n" ^
                  "  SUM(score) OVER (PARTITION BY grp ORDER BY day, score ROWS BETWEEN 1 PRECEDING AND CURRENT ROW),\n" ^
                  "  MIN(score) OVER (PARTITION BY grp ORDER BY day, score ROWS BETWEEN 1 PRECEDING AND CURRENT ROW),\n" ^
                  "  MAX(score) OVER (PARTITION BY grp ORDER BY day, score ROWS BETWEEN 1 PRECEDING AND CURRENT ROW)\n" ^
                  "FROM w ORDER BY grp, day, score'''\n" ^
                  "main_res = list(cur.execute(sql_main))\n" ^
                  "sql_rank = '''SELECT\n" ^
                  "  RANK() OVER (PARTITION BY grp ORDER BY day),\n" ^
                  "  DENSE_RANK() OVER (PARTITION BY grp ORDER BY day),\n" ^
                  "  PERCENT_RANK() OVER (PARTITION BY grp ORDER BY day),\n" ^
                  "  CUME_DIST() OVER (PARTITION BY grp ORDER BY day)\n" ^
                  "FROM w ORDER BY grp, day, score'''\n" ^
                  "rank_res = list(cur.execute(sql_rank))\n" ^
                  "def fval(v): return 'NONE' if v is None else f'{v:.15e}'\n" ^
                  "print(','.join(str(r[0]) for r in main_res))\n" ^
                  "print(','.join(str(r[1]) for r in main_res))\n" ^
                  "print(','.join(fval(r[2]) for r in main_res))\n" ^
                  "print(','.join(fval(r[3]) for r in main_res))\n" ^
                  "print(','.join(fval(r[4]) for r in main_res))\n" ^
                  "print(','.join(str(r[5]) for r in main_res))\n" ^
                  "print(','.join(fval(r[6]) for r in main_res))\n" ^
                  "print(','.join(fval(r[7]) for r in main_res))\n" ^
                  "print(','.join(fval(r[8]) for r in main_res))\n" ^
                  "print(','.join(fval(r[9]) for r in main_res))\n" ^
                  "print(','.join(fval(r[10]) for r in main_res))\n" ^
                  "# Trailing rollingRange reference over (day, score) order\n" ^
                  "rr_parts = [[(1,10.0),(2,20.0),(2,30.0),(5,40.0)],[(1,5.0),(4,15.0),(6,35.0)]]\n" ^
                  "rr_vals = []\n" ^
                  "for p in rr_parts:\n" ^
                  "    for i, (di, _) in enumerate(p):\n" ^
                  "        rr_vals.append(sum(p[j][1] for j in range(i + 1) if di - p[j][0] <= 2))\n" ^
                  "print(','.join(fval(x) for x in rr_vals))\n" ^
                  "# cumprod, rolling mean, rolling std via numpy\n" ^
                  "parts = [[10.0,20.0,30.0,40.0],[5.0,15.0,35.0]]\n" ^
                  "cprods, rmeans, rstds = [], [], []\n" ^
                  "for p in parts:\n" ^
                  "    cprods.extend(np.cumprod(p).tolist())\n" ^
                  "    for i in range(len(p)):\n" ^
                  "        if i == 0:\n" ^
                  "            rmeans.append(None); rstds.append(None)\n" ^
                  "        else:\n" ^
                  "            win = np.array(p[i-1:i+1])\n" ^
                  "            rmeans.append(float(np.mean(win)))\n" ^
                  "            rstds.append(float(np.std(win, ddof=1)))\n" ^
                  "print(','.join(fval(x) for x in cprods))\n" ^
                  "print(','.join(fval(x) for x in rmeans))\n" ^
                  "print(','.join(fval(x) for x in rstds))\n" ^
                  "print(','.join(str(r[0]) for r in rank_res))\n" ^
                  "print(','.join(str(r[1]) for r in rank_res))\n" ^
                  "print(','.join(fval(r[2]) for r in rank_res))\n" ^
                  "print(','.join(fval(r[3]) for r in rank_res))\n" ^
                  "# Stats + scipy.stats sanity\n" ^
                  "g1 = np.array([12.0, 7.0, 22.0, 15.0])\n" ^
                  "g2 = np.array([3.0, 9.0, 18.0])\n" ^
                  "allv = np.concatenate([g1, g2])\n" ^
                  "assert abs(float(st.tstd(g1)) - float(np.std(g1, ddof=1))) < 1e-12\n" ^
                  "assert abs(float(st.tvar(g1)) - float(np.var(g1, ddof=1))) < 1e-12\n" ^
                  "print(','.join(fval(x) for x in [float(np.std(g1, ddof=1)), float(np.std(g2, ddof=1))]))\n" ^
                  "print(','.join(fval(x) for x in [float(np.var(g1, ddof=1)), float(np.var(g2, ddof=1))]))\n" ^
                  "print(','.join(fval(x) for x in [float(np.median(g1)), float(np.median(g2))]))\n" ^
                  "print(','.join(fval(x) for x in [float(np.quantile(g1, 0.25, method='linear')), float(np.quantile(g2, 0.25, method='linear'))]))\n" ^
                  "print(','.join(fval(x) for x in [float(np.quantile(g1, 0.75, method='linear')), float(np.quantile(g2, 0.75, method='linear'))]))\n" ^
                  "print(f'{len(allv)},1,{float(np.mean(allv)):.15e},{float(st.tstd(allv)):.15e}')\n"

                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val lines = parseLinesNonEmpty pyOut
                fun parseIntLine idx =
                  List.map (fn s => valOf (Int.fromString (trim s))) (splitDelimited #"," (List.nth (lines, idx)))
                fun parseRealLine idx =
                  List.map (fn s => valOf (parsePyFloat s)) (splitDelimited #"," (List.nth (lines, idx)))
                fun parseOptRealLine idx =
                  List.map (fn s => if trim s = "NONE" then NONE else parsePyFloat s)
                    (splitDelimited #"," (List.nth (lines, idx)))

                val oracleOk =
                  pyOk andalso List.length lines = 25 andalso
                  rns = parseIntLine 0 andalso
                  tiles = parseIntLine 1 andalso
                  listEqBy realApprox (lags, parseRealLine 2) andalso
                  optListEqBy realApprox (leads, parseOptRealLine 3) andalso
                  listEqBy realApprox (csums, parseRealLine 4) andalso
                  csumIs = parseIntLine 5 andalso
                  listEqBy realApprox (cmins, parseRealLine 6) andalso
                  listEqBy realApprox (cmaxs, parseRealLine 7) andalso
                  listEqBy realApprox (rsums, parseRealLine 8) andalso
                  listEqBy realApprox (rmins, parseRealLine 9) andalso
                  listEqBy realApprox (rmaxs, parseRealLine 10) andalso
                  listEqBy realApprox (rranges, parseRealLine 11) andalso
                  listEqBy realApprox (cprods, parseRealLine 12) andalso
                  optListEqBy realApprox (rmeans, parseOptRealLine 13) andalso
                  optListEqBy realApprox (rstds, parseOptRealLine 14) andalso
                  rks = parseIntLine 15 andalso
                  drks = parseIntLine 16 andalso
                  listEqBy realApprox (pcts, parseRealLine 17) andalso
                  listEqBy realApprox (cumes, parseRealLine 18) andalso
                  listEqBy realApprox (stStds, parseRealLine 19) andalso
                  listEqBy realApprox (stVars, parseRealLine 20) andalso
                  listEqBy realApprox (stMeds, parseRealLine 21) andalso
                  listEqBy realApprox (stQ25s, parseRealLine 22) andalso
                  listEqBy realApprox (stQ75s, parseRealLine 23) andalso
                  (case splitDelimited #"," (List.nth (lines, 24)) of
                     [cntS, ncS, meanS, stdS] =>
                       Int.fromString cntS = SOME (#count descV) andalso
                       Int.fromString ncS = SOME (#nullCount descV) andalso
                       optEqBy realApprox (#mean descV, parsePyFloat meanS) andalso
                       optEqBy realApprox (#std descV, parsePyFloat stdS)
                   | _ => false)

                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then "all window functions & describe/std/var/median/quantile match sqlite3 + numpy + scipy (relTol=1e-9, absTol=1e-12)"
                  else "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " err=" ^ pyErr)
              end)
        end
    end

  (* ====================================================================== *)
  (* 5. rel/asof-join                                                       *)
  (* ====================================================================== *)

  fun runGroup5Asof (c : ctx) : unit =
    let
      val name = "rel/asof-join"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val cSym = RelCol.string "sym"
          val cTi = RelCol.int "ti"
          val cTid = RelCol.int "tid"
          val cBid = RelCol.real "bid"

          val trades =
            Rel.orderBy [RelExpr.Order.asc cSym, RelExpr.Order.asc cTi]
              (Rel.fromColumns
                 [RelCol.fromList cSym ["AAPL", "AAPL", "AAPL", "GOOG", "MSFT", "MSFT"],
                  RelCol.fromList cTi  [10,     25,     50,     20,     10,     30],
                  RelCol.fromList cTid [1,      2,      3,      4,      5,      6]])
          val quotes =
            Rel.orderBy [RelExpr.Order.asc cSym, RelExpr.Order.asc cTi]
              (Rel.fromColumns
                 [RelCol.fromList cSym ["AAPL", "AAPL", "AAPL", "MSFT", "MSFT"],
                  RelCol.fromList cTi  [12,     30,     45,     10,     22],
                  RelCol.fromList cBid [101.0,  102.0,  103.0,  200.0,  205.0]])

          val jBack = Rel.asofJoin {by = [RelCol.any cSym], on = cTi, direction = RelExpr.Order.backward} (trades, quotes)
          val jFwd = Rel.asofJoin {by = [RelCol.any cSym], on = cTi, direction = RelExpr.Order.forward} (trades, quotes)
          val jNear = Rel.asofJoin {by = [RelCol.any cSym], on = cTi,
                                    direction = RelExpr.Order.nearest (fn (a, b) => Real.fromInt (Int.abs (a - b)))}
                        (trades, quotes)
          val jTol = Rel.asofJoin {by = [RelCol.any cSym], on = cTi,
                                   direction = RelExpr.Order.withTolerance (RelExpr.Order.backward, fn (l, r) => l - r <= 5)}
                       (trades, quotes)

          (* KReal with by = [] *)
          val cTr = RelCol.real "tr"
          val cPx = RelCol.real "px"
          val rTrades = Rel.orderBy [RelExpr.Order.asc cTr]
                          (Rel.fromColumns [RelCol.fromList cTr [1.0, 2.4, 3.6, 5.0]])
          val rQuotes = Rel.orderBy [RelExpr.Order.asc cTr]
                          (Rel.fromColumns [RelCol.fromList cTr [1.0, 2.0, 4.0],
                                            RelCol.fromList cPx [10.0, 20.0, 40.0]])
          val jRealNearTol =
            Rel.asofJoin {by = [], on = cTr,
                          direction = RelExpr.Order.withTolerance
                            (RelExpr.Order.nearest (fn (a, b) => Real.abs (a - b)),
                             fn (a, b) => Real.abs (a - b) <= 0.5)}
              (rTrades, rQuotes)

          val backBids = vecToList (Rel.orderedGetColOpt cBid jBack)
          val fwdBids = vecToList (Rel.orderedGetColOpt cBid jFwd)
          val nearBids = vecToList (Rel.orderedGetColOpt cBid jNear)
          val tolBids = vecToList (Rel.orderedGetColOpt cBid jTol)
          val realNearPxs = vecToList (Rel.orderedGetColOpt cPx jRealNearTol)

          val offlineOk =
            optListEqBy realApprox (backBids, [NONE, SOME 101.0, SOME 103.0, NONE, SOME 200.0, SOME 205.0]) andalso
            optListEqBy realApprox (fwdBids,  [SOME 101.0, SOME 102.0, NONE, NONE, SOME 200.0, NONE]) andalso
            optListEqBy realApprox (nearBids, [SOME 101.0, SOME 102.0, SOME 103.0, NONE, SOME 200.0, SOME 205.0]) andalso
            optListEqBy realApprox (tolBids,  [NONE, NONE, SOME 103.0, NONE, SOME 200.0, NONE]) andalso
            optListEqBy realApprox (realNearPxs, [SOME 10.0, SOME 20.0, SOME 40.0, NONE])
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline asofJoin backward, forward, nearest, withTolerance (KInt grouped & KReal)")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then
              recordFail (c, name, "python3 oracle unavailable under --oracle-check")
            else
              recordSkip (c, name, "python3 unavailable")
          else
            withTempDir "relconf-asof" (fn dir =>
              let
                val pyScript =
                  "import bisect\n" ^
                  "trades = [('AAPL',10),('AAPL',25),('AAPL',50),('GOOG',20),('MSFT',10),('MSFT',30)]\n" ^
                  "quotes = {'AAPL': ([12,30,45],[101.0,102.0,103.0]), 'MSFT': ([10,22],[200.0,205.0])}\n" ^
                  "def asof(mode, tol=None):\n" ^
                  "    out = []\n" ^
                  "    for sym, t in trades:\n" ^
                  "        if sym not in quotes:\n" ^
                  "            out.append('NONE'); continue\n" ^
                  "        ts, vs = quotes[sym]\n" ^
                  "        idx = None\n" ^
                  "        if mode == 'back':\n" ^
                  "            i = bisect.bisect_right(ts, t) - 1\n" ^
                  "            if i >= 0: idx = i\n" ^
                  "        elif mode == 'fwd':\n" ^
                  "            i = bisect.bisect_left(ts, t)\n" ^
                  "            if i < len(ts): idx = i\n" ^
                  "        elif mode == 'near':\n" ^
                  "            i = bisect.bisect_left(ts, t)\n" ^
                  "            cands = []\n" ^
                  "            if i > 0: cands.append(i - 1)\n" ^
                  "            if i < len(ts): cands.append(i)\n" ^
                  "            if cands:\n" ^
                  "                idx = min(cands, key=lambda j: (abs(t - ts[j]), j))\n" ^
                  "        if idx is not None and tol is not None and not tol(t, ts[idx]):\n" ^
                  "            idx = None\n" ^
                  "        out.append('NONE' if idx is None else f'{vs[idx]:.15e}')\n" ^
                  "    return ','.join(out)\n" ^
                  "print(asof('back'))\n" ^
                  "print(asof('fwd'))\n" ^
                  "print(asof('near'))\n" ^
                  "print(asof('back', lambda l, r: l - r <= 5))\n" ^
                  "# KReal nearest + tol\n" ^
                  "rt = [1.0, 2.4, 3.6, 5.0]\n" ^
                  "rq_t, rq_v = [1.0, 2.0, 4.0], [10.0, 20.0, 40.0]\n" ^
                  "rout = []\n" ^
                  "for t in rt:\n" ^
                  "    i = bisect.bisect_left(rq_t, t)\n" ^
                  "    cands = ([i - 1] if i > 0 else []) + ([i] if i < len(rq_t) else [])\n" ^
                  "    idx = min(cands, key=lambda j: (abs(t - rq_t[j]), j))\n" ^
                  "    rout.append(f'{rq_v[idx]:.15e}' if abs(t - rq_t[idx]) <= 0.5 else 'NONE')\n" ^
                  "print(','.join(rout))\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val lines = parseLinesNonEmpty pyOut
                fun parseOptRealLine idx =
                  List.map (fn s => if trim s = "NONE" then NONE else parsePyFloat s)
                    (splitDelimited #"," (List.nth (lines, idx)))
                val oracleOk =
                  pyOk andalso List.length lines = 5 andalso
                  optListEqBy realApprox (backBids, parseOptRealLine 0) andalso
                  optListEqBy realApprox (fwdBids, parseOptRealLine 1) andalso
                  optListEqBy realApprox (nearBids, parseOptRealLine 2) andalso
                  optListEqBy realApprox (tolBids, parseOptRealLine 3) andalso
                  optListEqBy realApprox (realNearPxs, parseOptRealLine 4)
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then "asofJoin backward, forward, nearest & withTolerance match Python reference"
                  else "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " err=" ^ pyErr)
              end)
        end
    end

  (* ====================================================================== *)
  (* 6. rel/sqlite-pushdown                                                 *)
  (* ====================================================================== *)

  fun runGroup6SqlitePushdown (c : ctx) : unit =
    let
      val name = "rel/sqlite-pushdown"
    in
      if not (wantCheck (c, name)) then ()
      else
        withTempDir "relconf-sql" (fn dir =>
          let
            val dbPath = joinPath (dir, "relconf.db")
            val cId = RelCol.int "id"
            val cDept = RelCol.int "dept"
            val cName = RelCol.string "name"
            val cAmt = RelCol.real "amt"
            val cActive = RelCol.bool "active"
            val cDname = RelCol.string "dname"
            val cCnt = RelCol.int "cnt"
            val cSum = RelCol.real "sum_amt"

            val empCols = [RelCol.any cId, RelCol.any cDept, RelCol.any cName, RelCol.any cAmt, RelCol.any cActive]
            val deptCols = [RelCol.any cDept, RelCol.any cDname]

            val empInit =
              Rel.fromColumns
                [RelCol.fromList cId [1, 2, 3, 4, 5, 6],
                 RelCol.fromList cDept [10, 10, 20, 20, 30, 40],
                 RelCol.fromList cName ["alice", "bob", "carol", "carol", "dave", "erin"],
                 RelCol.fromList cAmt [100.0, 250.0, 300.0, 150.0, 50.0, 400.0],
                 RelCol.fromList cActive [true, false, true, true, false, true]]

            val (rowsJoin, rowsGroup, rowsOrderLimit, rowsScanQuery, rowsHybrid,
                 libSqlJoin, libSqlGroup, libSqlOrderLimit, libSqlScanQuery, libSqlHybrid,
                 telOk) =
              Sqlite.withDb dbPath (fn db =>
                let
                  val () = RelSqlite.toTable (db, "emp", empInit)
                  val () = Sqlite.exec (db,
                    "CREATE TABLE dept (dept INTEGER PRIMARY KEY, dname TEXT);" ^
                    "INSERT INTO dept VALUES (10, 'eng'), (20, 'sales'), (30, 'ops');")

                  val empDb = RelSqlite.scanTable (db, "emp", empCols)
                  val deptDb = RelSqlite.scanTable (db, "dept", deptCols)

                  (* 1. Join + Filter + Project *)
                  val qJoin =
                    Rel.equijoin [RelCol.any cDept] (empDb, deptDb)
                    |> Rel.select (RelExpr.ge (RelExpr.col cAmt, RelExpr.litReal 150.0))
                    |> Rel.project [RelCol.any cId, RelCol.any cDname, RelCol.any cAmt]
                    |> Rel.materialize

                  (* 2. GROUP BY + HAVING *)
                  val qGroup =
                    empDb
                    |> Rel.groupBy [RelCol.any cDept] [RelExpr.Agg.count cCnt, RelExpr.Agg.sum (cSum, cAmt)]
                    |> Rel.select (RelExpr.ge (RelExpr.col cCnt, RelExpr.litInt 2))
                    |> Rel.materialize

                  (* 3. ORDER BY + LIMIT *)
                  val qOrderLimit =
                    empDb
                    |> Rel.orderBy [RelExpr.Order.desc cAmt]
                    |> Rel.orderedHead 3
                    |> Rel.toRel
                    |> Rel.project [RelCol.any cId, RelCol.any cName, RelCol.any cAmt]

                  (* 4. scanQuery + LIMIT *)
                  val qScanQuery =
                    RelSqlite.scanQuery (db, "SELECT id, dept, name, amt, active FROM emp WHERE active = 1", empCols)
                    |> Rel.limit 2
                    |> Rel.project [RelCol.any cId, RelCol.any cName]
                    |> Rel.materialize

                  (* 5. Hybrid SQL + UDF predicate splitting *)
                  val udfCount = ref 0
                  val qHybrid =
                    empDb
                    |> Rel.select
                         (RelExpr.andb
                           (RelExpr.ge (RelExpr.col cAmt, RelExpr.litReal 150.0),
                            RelExpr.map (fn s => (udfCount := !udfCount + 1; String.size s <= 4)) (RelExpr.col cName)))
                    |> Rel.project [RelCol.any cId, RelCol.any cName]
                    |> Rel.materialize

                  val telJoin = Rel.lastTelemetry qJoin
                  val telGroup = Rel.lastTelemetry qGroup
                  val telScanQ = Rel.lastTelemetry qScanQuery
                  val telHybrid = Rel.lastTelemetry qHybrid

                  val tOk =
                    #pushedJoin telJoin andalso #pushedFilter telJoin andalso
                    #pushedGroupBy telGroup andalso #pushedFilter telGroup andalso
                    #pushedLimit telScanQ = SOME 2 andalso #rowsFetched telScanQ = 2 andalso
                    #pushedFilter telHybrid andalso #rowsFetched telHybrid = 4 andalso
                    !udfCount = 4 andalso
                    String.isSubstring "INNER JOIN" (RelSqlite.lastSql qJoin) andalso
                    String.isSubstring "GROUP BY" (RelSqlite.lastSql qGroup) andalso
                    String.isSubstring "LIMIT 2" (RelSqlite.lastSql qScanQuery)

                  val sql1 = "SELECT e.id, d.dname, e.amt FROM emp e INNER JOIN dept d ON e.dept = d.dept WHERE e.amt >= 150.0"
                  val sql2 = "SELECT dept, COUNT(*), SUM(amt) FROM emp GROUP BY dept HAVING COUNT(*) >= 2"
                  val sql3 = "SELECT id, name, amt FROM emp ORDER BY amt DESC LIMIT 3"
                  val sql4 = "SELECT id, name FROM (SELECT id, dept, name, amt, active FROM emp WHERE active = 1) LIMIT 2"
                  val sql5 = "SELECT id, name FROM emp WHERE amt >= 150.0 AND LENGTH(name) <= 4"
                in
                  (relToEncodedRows qJoin,
                   relToEncodedRows qGroup,
                   relToEncodedRows qOrderLimit,
                   relToEncodedRows qScanQuery,
                   relToEncodedRows qHybrid,
                   querySqliteEncodedRows (db, sql1),
                   querySqliteEncodedRows (db, sql2),
                   querySqliteEncodedRows (db, sql3),
                   querySqliteEncodedRows (db, sql4),
                   querySqliteEncodedRows (db, sql5),
                   tOk)
                end)

            val libSqliteParityOk =
              telOk andalso
              rowListsSortedEqual (rowsJoin, libSqlJoin) andalso
              rowListsSortedEqual (rowsGroup, libSqlGroup) andalso
              rowListsSortedEqual (rowsOrderLimit, libSqlOrderLimit) andalso
              rowListsSortedEqual (rowsScanQuery, libSqlScanQuery) andalso
              rowListsSortedEqual (rowsHybrid, libSqlHybrid)
          in
            if not (#oracleEnabled c) then
              recordBool (c, name, libSqliteParityOk,
                "offline RelSqlite pushdown (toTable/scanTable/scanQuery/join/group/having/order/limit/hybrid) == lib/sqlite")
            else if not (#pyBaseAvailable c) then
              if #strictOracle c then
                recordFail (c, name, "python3 sqlite3 oracle unavailable under --oracle-check")
              else
                recordSkip (c, name, "python3/sqlite3 unavailable")
            else
              let
                val pyScript =
                  "import sqlite3, sys\n" ^
                  "conn = sqlite3.connect(sys.argv[1])\n" ^
                  "cur = conn.cursor()\n" ^
                  "def enc(v):\n" ^
                  "    if v is None: return 'N'\n" ^
                  "    if isinstance(v, float): return f'R:{v:.15e}'\n" ^
                  "    if isinstance(v, int): return f'I:{v}'\n" ^
                  "    return 'T:' + str(v).encode('utf-8').hex()\n" ^
                  "def dump(sec, sql):\n" ^
                  "    print('---SEC ' + sec)\n" ^
                  "    for row in cur.execute(sql):\n" ^
                  "        print('|'.join(enc(x) for x in row))\n" ^
                  "dump('j', 'SELECT e.id, d.dname, e.amt FROM emp e INNER JOIN dept d ON e.dept = d.dept WHERE e.amt >= 150.0')\n" ^
                  "dump('g', 'SELECT dept, COUNT(*), SUM(amt) FROM emp GROUP BY dept HAVING COUNT(*) >= 2')\n" ^
                  "dump('ol', 'SELECT id, name, amt FROM emp ORDER BY amt DESC LIMIT 3')\n" ^
                  "dump('sq', 'SELECT id, name FROM (SELECT id, dept, name, amt, active FROM emp WHERE active = 1) LIMIT 2')\n" ^
                  "dump('hy', 'SELECT id, name FROM emp WHERE amt >= 150.0 AND LENGTH(name) <= 4')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [dbPath])
                val secs = parseSections (parseLinesNonEmpty pyOut)
                val pyParityOk =
                  pyOk andalso List.length secs = 5 andalso
                  rowListsSortedEqual (rowsJoin, List.nth (secs, 0)) andalso
                  rowListsSortedEqual (rowsGroup, List.nth (secs, 1)) andalso
                  rowListsSortedEqual (rowsOrderLimit, List.nth (secs, 2)) andalso
                  rowListsSortedEqual (rowsScanQuery, List.nth (secs, 3)) andalso
                  rowListsSortedEqual (rowsHybrid, List.nth (secs, 4))
                val ok = libSqliteParityOk andalso pyParityOk
              in
                recordBool (c, name, ok,
                  if ok then "RelSqlite pushdown (scanTable/scanQuery/toTable/JOIN/GROUP BY/HAVING/ORDER BY/LIMIT/hybrid UDF) == lib/sqlite == Python sqlite3"
                  else "libSqliteParityOk=" ^ Bool.toString libSqliteParityOk ^ " pyParityOk=" ^ Bool.toString pyParityOk ^ " err=" ^ pyErr)
              end
          end)
    end

  (* ====================================================================== *)
  (* 7. rel/ivm-and-wcoj                                                    *)
  (* ====================================================================== *)

  fun runGroup7IvmAndWcoj (c : ctx) : unit =
    let
      val name = "rel/ivm-and-wcoj"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          (* ---- Part A: RelIvm IntJoinSum + Z-sets ---- *)
          val cLk = RelCol.int "lk"
          val cLv = RelCol.real "lv"
          val cRk = RelCol.int "rk"
          val cRg = RelCol.int "rg"
          val cGrp = RelCol.int "grp"
          val cSum = RelCol.real "sum"

          fun mkLeft rows =
            Rel.fromColumns
              [RelCol.fromList cLk (List.map #1 rows),
               RelCol.fromList cLv (List.map #2 rows)]
          fun mkRight rows =
            Rel.fromColumns
              [RelCol.fromList cRk (List.map #1 rows),
               RelCol.fromList cRg (List.map #2 rows)]

          val l0 = mkLeft [(1, 10.0), (2, 20.0), (3, 30.0)]
          val r0 = mkRight [(1, 100), (2, 100), (3, 200)]

          val (v0, initPairs) =
            RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cLv, rightKey = cRk, rightGroup = cRg} (l0, r0)

          val lIns1 = mkLeft [(1, 5.0), (4, 40.0)]
          val lDel1 = mkLeft [(2, 20.0)]
          val rIns1 = mkRight [(4, 200)]
          val rDel1 = mkRight [(3, 200)]

          val (v1, delta1) = RelIvm.stepIntJoinSum (v0, lIns1, lDel1, rIns1, rDel1)
          val snap1 =
            RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} v1
            |> Rel.orderBy [RelExpr.Order.asc cGrp]
            |> Rel.toRel
            |> relToEncodedRows

          val lIns2 = mkLeft [(3, 15.0)]
          val lDel2 = mkLeft []
          val rIns2 = mkRight [(3, 300)]
          val rDel2 = mkRight [(1, 100)]
          val (v2, delta2) = RelIvm.stepIntJoinSum (v1, lIns2, lDel2, rIns2, rDel2)
          val snap2 =
            RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} v2
            |> Rel.orderBy [RelExpr.Order.asc cGrp]
            |> Rel.toRel
            |> relToEncodedRows

          (* Z-set join & groupSum step parity *)
          val pairIntStrOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
          val tripleIntStrOrd = OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.string)
          val pairIntOrd = OrdHash.pair (OrdHash.int, OrdHash.int)

          val zR0 = RelIvm.fromList pairIntStrOrd [(1, "a"), (2, "b")]
          val zS0 = RelIvm.fromList pairIntStrOrd [(1, "x"), (2, "y")]
          val (jst0, zj0) =
            RelIvm.initJoin {leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
                             combine = fn ((k, ls), (_, rs)) => (k, ls, rs), outOrd = tripleIntStrOrd}
              (zR0, zS0)
          val dR = RelIvm.fromWeightedList pairIntStrOrd [((1, "a2"), 1), ((2, "b"), ~1)]
          val dS = RelIvm.fromWeightedList pairIntStrOrd [((1, "x2"), 1)]
          val (_, dzj) = RelIvm.stepJoin (jst0, dR, dS)
          val zj1 = RelIvm.toWeightedList (RelIvm.add (zj0, dzj))

          val zg0 = RelIvm.fromList pairIntOrd [(10, 5), (10, 7), (20, 3)]
          val (gst0, zgOut0) =
            RelIvm.initGroupSum {key = #1, keyOrd = OrdHash.int, value = #2,
                                 combine = fn (k, s) => (k, s), outOrd = pairIntOrd} zg0
          val dZg = RelIvm.fromWeightedList pairIntOrd [((10, 5), ~1), ((20, 4), 1), ((30, 9), 1)]
          val (_, dzgOut) = RelIvm.stepGroupSum (gst0, dZg)
          val zg1 = RelIvm.toWeightedList (RelIvm.add (zgOut0, dzgOut))

          (* ---- Part B: RelWcoj (wcojRel + transitiveClosure + cyclic WcojNode) ---- *)
          val cA = RelCol.int "a"
          val cB = RelCol.int "b"
          val cC = RelCol.int "c"
          val cSrc = RelCol.int "src"
          val cDst = RelCol.int "dst"

          fun mkEdge (c1, c2, ps) =
            Rel.fromColumns [RelCol.fromList c1 (List.map #1 ps),
                             RelCol.fromList c2 (List.map #2 ps)]

          val rAB = mkEdge (cA, cB, [(1, 2), (2, 3), (3, 1), (1, 3), (1, 99)])
          val rBC = mkEdge (cB, cC, [(2, 3), (3, 1), (1, 2), (3, 2), (99, 100)])
          val rAC = mkEdge (cA, cC, [(1, 3), (2, 1), (3, 2), (1, 2)])

          val wcojTri =
            RelWcoj.wcojRel {
              atoms = [(["a", "b"], rAB), (["b", "c"], rBC), (["a", "c"], rAC)],
              varOrder = ["a", "b", "c"]
            }
          val autoTri =
            Rel.equijoin [RelCol.any cA, RelCol.any cC]
              (Rel.equijoin [RelCol.any cB] (rAB, rBC), rAC)
          val usesWcoj = RelPlan.usesCyclicWcoj (Rel.optimizePlan autoTri)

          val gEdges = mkEdge (cSrc, cDst, [(1, 2), (2, 3), (3, 4), (4, 2), (5, 6)])
          val tc = RelWcoj.transitiveClosure {edges = gEdges, srcCol = cSrc, dstCol = cDst, maxIters = 20}

          fun sortPairs ps =
            ListSort.sort (fn ((a1, _), (a2, _)) => Int.compare (a1, a2)) ps

          val offlineOk =
            usesWcoj andalso
            List.length initPairs = 2 andalso
            not (List.null delta1) andalso not (List.null delta2) andalso
            rowListsSortedEqual (relToEncodedRows wcojTri, relToEncodedRows autoTri) andalso
            zj1 = [((1, "a", "x"), 1), ((1, "a", "x2"), 1), ((1, "a2", "x"), 1), ((1, "a2", "x2"), 1)] andalso
            zg1 = [((10, 7), 1), ((20, 7), 1), ((30, 9), 1)]
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline RelIvm IntJoinSum + Z-sets & RelWcoj wcojRel + transitiveClosure + cyclic WcojNode")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then
              recordFail (c, name, "python3 oracle unavailable under --oracle-check")
            else
              recordSkip (c, name, "python3 unavailable")
          else
            withTempDir "relconf-ivm-wcoj" (fn dir =>
              let
                val pyScript =
                  "from collections import defaultdict\n" ^
                  "L = {1: [10.0], 2: [20.0], 3: [30.0]}\n" ^
                  "R = {1: [100], 2: [100], 3: [200]}\n" ^
                  "def snap():\n" ^
                  "    acc = defaultdict(float)\n" ^
                  "    for k, ls in L.items():\n" ^
                  "        for g in R.get(k, []):\n" ^
                  "            acc[g] += sum(ls)\n" ^
                  "    return sorted((g, s) for g, s in acc.items() if s != 0.0)\n" ^
                  "# Step 1\n" ^
                  "L[1].append(5.0); L[4] = [40.0]; L[2].remove(20.0)\n" ^
                  "R[4] = [200]; R[3].remove(200)\n" ^
                  "s1 = snap()\n" ^
                  "# Step 2\n" ^
                  "L[3].append(15.0); R[3].append(300); R[1].remove(100)\n" ^
                  "s2 = snap()\n" ^
                  "print('---SEC s1')\n" ^
                  "for g, s in s1: print(f'I:{g}|R:{s:.15e}')\n" ^
                  "print('---SEC s2')\n" ^
                  "for g, s in s2: print(f'I:{g}|R:{s:.15e}')\n" ^
                  "# Triangle WCOJ\n" ^
                  "ab = {(1,2),(2,3),(3,1),(1,3),(1,99)}\n" ^
                  "bc = {(2,3),(3,1),(1,2),(3,2),(99,100)}\n" ^
                  "ac = {(1,3),(2,1),(3,2),(1,2)}\n" ^
                  "tris = sorted((a,b,c) for (a,b) in ab for (b2,c) in bc if b==b2 and (a,c) in ac)\n" ^
                  "print('---SEC tri')\n" ^
                  "for a,b,c2 in tris: print(f'I:{a}|I:{b}|I:{c2}')\n" ^
                  "# Transitive closure\n" ^
                  "edges = [(1,2),(2,3),(3,4),(4,2),(5,6)]\n" ^
                  "reach = set(edges)\n" ^
                  "changed = True\n" ^
                  "while changed:\n" ^
                  "    changed = False\n" ^
                  "    for x,y in list(reach):\n" ^
                  "        for y2,z in list(reach):\n" ^
                  "            if y == y2 and (x,z) not in reach:\n" ^
                  "                reach.add((x,z)); changed = True\n" ^
                  "print('---SEC tc')\n" ^
                  "for x,y in sorted(reach): print(f'I:{x}|I:{y}')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val secs = parseSections (parseLinesNonEmpty pyOut)
                val _ = sortPairs initPairs
                val oracleOk =
                  pyOk andalso List.length secs = 4 andalso
                  rowListsEqual (snap1, List.nth (secs, 0)) andalso
                  rowListsEqual (snap2, List.nth (secs, 1)) andalso
                  rowListsSortedEqual (relToEncodedRows wcojTri, List.nth (secs, 2)) andalso
                  rowListsSortedEqual (relToEncodedRows tc, List.nth (secs, 3))
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then "RelIvm IntJoinSum + Z-sets & RelWcoj wcojRel + transitiveClosure + cyclic WcojNode match Python reference"
                  else "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " err=" ^ pyErr)
              end)
        end
    end

  (* ---- CLI Entry Point ---- *)

  fun run (args : string list) : unit =
    let
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val verboseRef : bool ref = ref false
      val listRef : bool ref = ref false
      val filterRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref 40
      val helpRef : bool ref = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--list" :: rest) = (listRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external relconf [--oracle-check|--no-oracle] [--list] [--filter SUBSTR] [-v|--verbose]\n"
      else if !listRef then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        let
          val pyBase = if !oracleRef then hasPythonBase () else false
          val pySci = if !oracleRef andalso pyBase then hasPythonNumpyScipy () else false
          val c : ctx = {
            oracleEnabled = !oracleRef,
            strictOracle = !strictOracleRef,
            pyBaseAvailable = pyBase,
            pySciAvailable = pySci,
            verbose = !verboseRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref ([] : string list)
          }

          val () = runGroup1Csv c
          val () = runGroup2Algebra c
          val () = runGroup3Rolap c
          val () = runGroup4WindowsAndStats c
          val () = runGroup5Asof c
          val () = runGroup6SqlitePushdown c
          val () = runGroup7IvmAndWcoj c

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val okExit =
            failN = 0 andalso (not (!strictOracleRef) orelse skipN = 0)
            andalso (total > 0)
          val status = if okExit then "PASS" else "FAIL"
        in
          print ("SUMMARY relconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " relconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
