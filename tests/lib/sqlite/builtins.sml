(* libraries: test/unit sqlite *)
(* End-to-end SQL tests for lib/sqlite M12: Core scalar functions, printf/format,
   UTF-8 string/blob functions, 7 aggregates with DISTINCT and FILTER,
   Date/Time functions and modifiers, all 28 ENABLE_MATH_FUNCTIONS math functions,
   and JSON1 scalars, arrows, aggregates, and json_each/json_tree virtual tables. *)
structure SqliteBuiltinsTest =
struct
  val check = Expect.that

  fun valEq (a : SqliteValue.value, b : SqliteValue.value) : bool =
    case (a, b) of
      (SqliteValue.Int x, SqliteValue.Int y) => x = y
    | (SqliteValue.Real x, SqliteValue.Real y) =>
        (not (Real.isFinite x) andalso not (Real.isFinite y) andalso Real.sameSign (x, y))
        orelse Real.== (x, y)
    | (SqliteValue.Text x, SqliteValue.Text y) => x = y
    | (SqliteValue.Null, SqliteValue.Null) => true
    | (SqliteValue.Blob x, SqliteValue.Blob y) => x = y
    | _ => false

  fun scalarQuery (db : Sqlite.db, sql : string) : SqliteValue.value =
    case Sqlite.queryOne (db, sql, []) of
      SOME r => Sqlite.colValue (r, 0)
    | NONE => raise Fail ("expected 1 row from: " ^ sql)

  fun assertClose (label : string, got : real, want : real, tol : real) : unit =
    check (label ^ " (got=" ^ Real.toString got ^ ", want=" ^ Real.toString want ^ ")",
      Real.isFinite got andalso Real.abs (got - want) <= tol)

  fun checkRealSql (db : Sqlite.db, label : string, sql : string, want : real, tol : real) : unit =
    case scalarQuery (db, sql) of
      SqliteValue.Real r => assertClose (label, r, want, tol)
    | other => check (label ^ " expected Real, got " ^ SqliteValue.typeName other, false)

  fun testCoreScalarsSql () =
    Sqlite.withMemory (fn db =>
      let
        val euro = "\226\130\172"
        val snowman = "\226\152\131"
        val () = Sqlite.exec (db, "CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, qty INT)")
        val () = Sqlite.exec (db, "INSERT INTO items(name, qty) VALUES ('alpha', 10), ('beta', 20)")
        val () = check ("changes/total_changes/last_insert_rowid",
          valEq (scalarQuery (db, "SELECT changes()"), SqliteValue.Int 2) andalso
          valEq (scalarQuery (db, "SELECT total_changes()"), SqliteValue.Int 2) andalso
          valEq (scalarQuery (db, "SELECT last_insert_rowid()"), SqliteValue.Int 2))

        val () = check ("sqlite_version/source_id",
          valEq (scalarQuery (db, "SELECT sqlite_version()"), SqliteValue.Text "3.45.1") andalso
          (case scalarQuery (db, "SELECT sqlite_source_id()") of
             SqliteValue.Text s => String.isPrefix "2024-01-30" s
           | _ => false))

        val () = check ("abs/sign/round/typeof",
          valEq (scalarQuery (db, "SELECT abs(-42)"), SqliteValue.Int 42) andalso
          valEq (scalarQuery (db, "SELECT abs('-12.5')"), SqliteValue.Real 12.5) andalso
          valEq (scalarQuery (db, "SELECT sign(-5)"), SqliteValue.Int ~1) andalso
          valEq (scalarQuery (db, "SELECT sign(-0.0)"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT sign('123abc')"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT round(2.5)"), SqliteValue.Real 3.0) andalso
          valEq (scalarQuery (db, "SELECT round(-2.5)"), SqliteValue.Real ~3.0) andalso
          valEq (scalarQuery (db, "SELECT round(3.14159, 2)"), SqliteValue.Real 3.14) andalso
          valEq (scalarQuery (db, "SELECT round(15.0, -1)"), SqliteValue.Real 15.0) andalso
          valEq (scalarQuery (db, "SELECT typeof(X'0102')"), SqliteValue.Text "blob"))

        val () = check ("coalesce/ifnull/iif/nullif/quote",
          valEq (scalarQuery (db, "SELECT coalesce(NULL, NULL, 7, 8)"), SqliteValue.Int 7) andalso
          valEq (scalarQuery (db, "SELECT ifnull(NULL, 9)"), SqliteValue.Int 9) andalso
          valEq (scalarQuery (db, "SELECT iif(1, 'yes', 'no')"), SqliteValue.Text "yes") andalso
          valEq (scalarQuery (db, "SELECT nullif(5, 5)"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT nullif(5, 6)"), SqliteValue.Int 5) andalso
          valEq (scalarQuery (db, "SELECT quote('a''b')"), SqliteValue.Text "'a''b'"))

        val () = check ("char/unicode/concat/concat_ws/hex/unhex",
          valEq (scalarQuery (db, "SELECT char(65, 9731)"), SqliteValue.Text ("A" ^ snowman)) andalso
          valEq (scalarQuery (db, "SELECT unicode('" ^ euro ^ "')"), SqliteValue.Int 8364) andalso
          valEq (scalarQuery (db, "SELECT concat(1, NULL, 'a', X'4142')"), SqliteValue.Text "1aAB") andalso
          valEq (scalarQuery (db, "SELECT concat_ws(',', NULL, 'a', NULL, 'b')"), SqliteValue.Text "a,b") andalso
          valEq (scalarQuery (db, "SELECT hex(X'01ab')"), SqliteValue.Text "01AB") andalso
          valEq (scalarQuery (db, "SELECT hex(unhex('01:ab::cd', ':'))"), SqliteValue.Text "01ABCD") andalso
          valEq (scalarQuery (db, "SELECT unhex('0:abc', ':')"), SqliteValue.Null))

        val () = check ("UTF-8 substr/substring/instr/length/octet_length/trim/replace",
          valEq (scalarQuery (db, "SELECT length('" ^ euro ^ "a" ^ euro ^ "')"), SqliteValue.Int 3) andalso
          valEq (scalarQuery (db, "SELECT octet_length('" ^ euro ^ "a" ^ euro ^ "')"), SqliteValue.Int 7) andalso
          valEq (scalarQuery (db, "SELECT instr('" ^ euro ^ "ab" ^ euro ^ "', 'b')"), SqliteValue.Int 3) andalso
          valEq (scalarQuery (db, "SELECT substr('" ^ euro ^ "a" ^ euro ^ "', 2, 2)"),
                 SqliteValue.Text ("a" ^ euro)) andalso
          valEq (scalarQuery (db, "SELECT substring('abcdef', -2, -2)"), SqliteValue.Text "cd") andalso
          valEq (scalarQuery (db, "SELECT substr('abc', -10, 5)"), SqliteValue.Text "") andalso
          valEq (scalarQuery (db, "SELECT trim('  hi  ')"), SqliteValue.Text "hi") andalso
          valEq (scalarQuery (db, "SELECT ltrim('xyxhi', 'xy')"), SqliteValue.Text "hi") andalso
          valEq (scalarQuery (db, "SELECT rtrim('hixyx', 'xy')"), SqliteValue.Text "hi") andalso
          valEq (scalarQuery (db, "SELECT lower('AbC')"), SqliteValue.Text "abc") andalso
          valEq (scalarQuery (db, "SELECT upper('AbC')"), SqliteValue.Text "ABC") andalso
          valEq (scalarQuery (db, "SELECT replace('aaa', 'a', 'bb')"), SqliteValue.Text "bbbbbb"))

        val () = check ("like/glob/likelihood/likely/unlikely/min/max",
          valEq (scalarQuery (db, "SELECT like('a%', 'Abc')"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT glob('a[0-9]*', 'a3z')"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT '\195\169' LIKE '_'"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT '\195\169' LIKE '__'"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT '\240\159\152\128' LIKE '_'"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT '\240\159\152\128' LIKE '____'"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT '\195\169' GLOB '?'"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT '\240\159\152\128' GLOB '?'"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT '\240\159\152\128' GLOB '????'"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT '\206\178' GLOB '[\206\177-\207\137]'"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT '\206\145' GLOB '[\206\177-\207\137]'"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT '\206\178' GLOB '[^\206\177-\207\137]'"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT '\206\145' GLOB '[^\206\177-\207\137]'"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT likelihood(42, 0.5)"), SqliteValue.Int 42) andalso
          valEq (scalarQuery (db, "SELECT likely(42)"), SqliteValue.Int 42) andalso
          valEq (scalarQuery (db, "SELECT unlikely(42)"), SqliteValue.Int 42) andalso
          valEq (scalarQuery (db, "SELECT min(10, 2, 5)"), SqliteValue.Int 2) andalso
          valEq (scalarQuery (db, "SELECT max(1, 'a')"), SqliteValue.Text "a") andalso
          valEq (scalarQuery (db, "SELECT max(1, NULL)"), SqliteValue.Null))

        val () = check ("printf/format",
          valEq (scalarQuery (db, "SELECT printf('%d %#x %05d %,d %q %Q %w', -5, 255, -5, 1234567, 'a''b', NULL, 'a\"b')"),
                 SqliteValue.Text "-5 0xff -0005 1,234,567 a''b NULL a\"\"b") andalso
          valEq (scalarQuery (db, "SELECT format('%!5s|%!.2s|%*.*f', '" ^ euro ^ "a', '" ^ euro ^ "ab', 6, 2, 3.14159)"),
                 SqliteValue.Text ("   " ^ euro ^ "a|" ^ euro ^ "a|  3.14")))

        val () = check ("random/randomblob/zeroblob/LimitLength",
          (case scalarQuery (db, "SELECT random()") of SqliteValue.Int _ => true | _ => false) andalso
          valEq (scalarQuery (db, "SELECT length(randomblob(8))"), SqliteValue.Int 8) andalso
          valEq (scalarQuery (db, "SELECT length(zeroblob(12))"), SqliteValue.Int 12))

        val prevLim = Sqlite.setLimit (db, Sqlite.LimitLength, 16)
        val tooBigOk =
          (ignore (Sqlite.query (db, "SELECT zeroblob(17)", [])); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrTooBig, ...} => true
        val quoteTooBigOk =
          (ignore (Sqlite.query (db, "SELECT quote('1234567890123456')", [])); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrTooBig, ...} => true
        val _ = Sqlite.setLimit (db, Sqlite.LimitLength, prevLim)
        val () = check ("zeroblob and quote respect LimitLength", tooBigOk andalso quoteTooBigOk)
      in
        ()
      end)

  fun testAggregatesSql () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE TABLE nums (grp TEXT, v INT, tag TEXT)")
        val () = Sqlite.exec (db,
          "INSERT INTO nums VALUES ('a', 10, 'x'), ('a', 10, 'y'), ('a', 20, 'z'), ('a', NULL, 'w'), ('b', 5, 'p')")
        val () = check ("count/sum/total/avg/min/max/group_concat/string_agg",
          valEq (scalarQuery (db, "SELECT count(*) FROM nums WHERE grp='a'"), SqliteValue.Int 4) andalso
          valEq (scalarQuery (db, "SELECT count(v) FROM nums WHERE grp='a'"), SqliteValue.Int 3) andalso
          valEq (scalarQuery (db, "SELECT count(DISTINCT v) FROM nums WHERE grp='a'"), SqliteValue.Int 2) andalso
          valEq (scalarQuery (db, "SELECT sum(v) FROM nums WHERE grp='a'"), SqliteValue.Int 40) andalso
          valEq (scalarQuery (db, "SELECT sum(DISTINCT v) FROM nums WHERE grp='a'"), SqliteValue.Int 30) andalso
          valEq (scalarQuery (db, "SELECT sum(v) FILTER (WHERE tag <> 'z') FROM nums WHERE grp='a'"),
                 SqliteValue.Int 20) andalso
          valEq (scalarQuery (db, "SELECT total(v) FROM nums WHERE grp='missing'"), SqliteValue.Real 0.0) andalso
          valEq (scalarQuery (db, "SELECT avg(v) FROM nums WHERE grp='a'"),
                 SqliteValue.Real (40.0 / 3.0)) andalso
          valEq (scalarQuery (db, "SELECT min(v) FROM nums WHERE grp='a'"), SqliteValue.Int 10) andalso
          valEq (scalarQuery (db, "SELECT max(v) FROM nums WHERE grp='a'"), SqliteValue.Int 20) andalso
          valEq (scalarQuery (db, "SELECT group_concat(tag, '|') FROM nums WHERE grp='b'"),
                 SqliteValue.Text "p") andalso
          valEq (scalarQuery (db, "SELECT string_agg(v, ',') FROM nums WHERE grp='a'"),
                 SqliteValue.Text "10,10,20"))

        val overflowOk =
          (ignore (Sqlite.query (db,
             "SELECT sum(x) FROM (SELECT 9223372036854775807 AS x UNION ALL SELECT 1)", []));
           false)
          handle Sqlite.SqliteError _ => true
        val () = check ("sum(Int64.maxInt + 1) errors on integer overflow", overflowOk)
        val () = check ("sum promotes to real when real present",
          case scalarQuery (db,
                 "SELECT sum(x) FROM (SELECT 9223372036854775807 AS x UNION ALL SELECT 1 UNION ALL SELECT 1.0)") of
            SqliteValue.Real _ => true
          | _ => false)

        val prevLim = Sqlite.setLimit (db, Sqlite.LimitLength, 8)
        val gcTooBig =
          (ignore (Sqlite.query (db, "SELECT group_concat(tag, ',') FROM nums", [])); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrTooBig, ...} => true
        val jgaTooBig =
          (ignore (Sqlite.query (db, "SELECT json_group_array(tag) FROM nums", [])); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrTooBig, ...} => true
        val jgoTooBig =
          (ignore (Sqlite.query (db, "SELECT json_group_object(tag, v) FROM nums", [])); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrTooBig, ...} => true
        val _ = Sqlite.setLimit (db, Sqlite.LimitLength, prevLim)
        val () = check ("group_concat respects LimitLength", gcTooBig)
        val () = check ("json_group_array respects LimitLength", jgaTooBig)
        val () = check ("json_group_object respects LimitLength", jgoTooBig)
      in
        ()
      end)

  fun testDateTimeSql () =
    Sqlite.withMemory (fn db =>
      let
        val () = check ("leap years and negative epochs",
          valEq (scalarQuery (db, "SELECT date('2000-02-29')"), SqliteValue.Text "2000-02-29") andalso
          valEq (scalarQuery (db, "SELECT date('1900-02-29')"), SqliteValue.Text "1900-03-01") andalso
          valEq (scalarQuery (db, "SELECT date('2024-01-31', '+1 month')"), SqliteValue.Text "2024-03-02") andalso
          valEq (scalarQuery (db, "SELECT datetime(-1, 'unixepoch')"),
                 SqliteValue.Text "1969-12-31 23:59:59") andalso
          valEq (scalarQuery (db, "SELECT unixepoch('1969-12-31 23:59:59')"), SqliteValue.Int ~1) andalso
          valEq (scalarQuery (db, "SELECT time('2024-01-01 24:00:00')"), SqliteValue.Text "24:00:00") andalso
          valEq (scalarQuery (db, "SELECT strftime('%Y-%m-%d %H:%M:%S %w %W %j %s', '2024-03-01 14:05:09')"),
                 SqliteValue.Text "2024-03-01 14:05:09 5 09 061 1709301909") andalso
          valEq (scalarQuery (db, "SELECT timediff('2024-03-01 00:00:00', '2024-02-28 00:00:00')"),
                 SqliteValue.Text "+0000-00-02 00:00:00.000") andalso
          valEq (scalarQuery (db, "SELECT timediff('2023-03-01 00:00:00', '2023-02-28 00:00:00')"),
                 SqliteValue.Text "+0000-00-01 00:00:00.000") andalso
          valEq (scalarQuery (db, "SELECT timediff('2024-03-01 00:00:00', '2024-01-31 00:00:00')"),
                 SqliteValue.Text "+0000-00-30 00:00:00.000") andalso
          valEq (scalarQuery (db, "SELECT timediff('2023-03-01 00:00:00', '2023-01-31 00:00:00')"),
                 SqliteValue.Text "+0000-00-29 00:00:00.000") andalso
          valEq (scalarQuery (db, "SELECT timediff('2024-01-31 00:00:00', '2024-03-01 00:00:00')"),
                 SqliteValue.Text "-0000-01-01 00:00:00.000") andalso
          valEq (scalarQuery (db, "SELECT timediff('2024-03-01 00:00:00', '2023-01-31 23:59:59.500')"),
                 SqliteValue.Text "+0001-00-29 00:00:00.500") andalso
          valEq (scalarQuery (db, "SELECT date('2024-03-15', 'start of month', '+14 days', 'weekday 0')"),
                 SqliteValue.Text "2024-03-17"))
        val () = checkRealSql (db, "julianday", "SELECT julianday('2000-01-01 12:00:00')", 2451545.0, 1.0e~9)
      in
        ()
      end)

  fun testMathSql () =
    Sqlite.withMemory (fn db =>
      let
      in
        checkRealSql (db, "acos", "SELECT acos(0.5)", Math.acos 0.5, 1.0e~12);
        checkRealSql (db, "asin", "SELECT asin(0.5)", Math.asin 0.5, 1.0e~12);
        checkRealSql (db, "atan", "SELECT atan(1.0)", Math.atan 1.0, 1.0e~12);
        checkRealSql (db, "atan2", "SELECT atan2(1.0, 1.0)", Math.atan2 (1.0, 1.0), 1.0e~12);
        checkRealSql (db, "acosh", "SELECT acosh(2.0)", Math.ln (2.0 + Math.sqrt 3.0), 1.0e~12);
        checkRealSql (db, "asinh", "SELECT asinh(1.0)", Math.ln (1.0 + Math.sqrt 2.0), 1.0e~12);
        checkRealSql (db, "atanh", "SELECT atanh(0.5)", 0.5 * Math.ln 3.0, 1.0e~12);
        checkRealSql (db, "ceil", "SELECT ceil(1.2)", 2.0, 0.0);
        checkRealSql (db, "ceiling", "SELECT ceiling(-1.2)", ~1.0, 0.0);
        checkRealSql (db, "cos", "SELECT cos(0.0)", 1.0, 1.0e~12);
        checkRealSql (db, "cosh", "SELECT cosh(0.0)", 1.0, 1.0e~12);
        checkRealSql (db, "degrees", "SELECT degrees(pi())", 180.0, 1.0e~12);
        checkRealSql (db, "exp", "SELECT exp(1.0)", Math.e, 1.0e~12);
        checkRealSql (db, "floor", "SELECT floor(-1.2)", ~2.0, 0.0);
        checkRealSql (db, "ln", "SELECT ln(exp(1.0))", 1.0, 1.0e~12);
        checkRealSql (db, "log", "SELECT log(100.0)", 2.0, 1.0e~12);
        checkRealSql (db, "log2arg", "SELECT log(2.0, 8.0)", 3.0, 1.0e~12);
        checkRealSql (db, "log2", "SELECT log2(8.0)", 3.0, 1.0e~12);
        checkRealSql (db, "log10", "SELECT log10(1000.0)", 3.0, 1.0e~12);
        checkRealSql (db, "mod", "SELECT mod(7, 3)", 1.0, 0.0);
        checkRealSql (db, "pi", "SELECT pi()", Math.pi, 0.0);
        checkRealSql (db, "pow", "SELECT pow(2.0, 10.0)", 1024.0, 0.0);
        checkRealSql (db, "power", "SELECT power(2.0, 3.0)", 8.0, 0.0);
        checkRealSql (db, "radians", "SELECT radians(180.0)", Math.pi, 1.0e~12);
        checkRealSql (db, "sin", "SELECT sin(0.0)", 0.0, 1.0e~12);
        checkRealSql (db, "sinh", "SELECT sinh(0.0)", 0.0, 1.0e~12);
        checkRealSql (db, "sqrt", "SELECT sqrt(9.0)", 3.0, 0.0);
        checkRealSql (db, "tan", "SELECT tan(0.0)", 0.0, 1.0e~12);
        checkRealSql (db, "tanh", "SELECT tanh(0.0)", 0.0, 1.0e~12);
        checkRealSql (db, "trunc", "SELECT trunc(-1.9)", ~1.0, 0.0);
        check ("math domain NULLs",
          valEq (scalarQuery (db, "SELECT ln(0.0)"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT sin('abc')"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT mod(7, 0)"), SqliteValue.Null))
      end)

  fun testJson1Sql () =
    Sqlite.withMemory (fn db =>
      let
        val () = check ("JSON1 scalars & arrows",
          valEq (scalarQuery (db, "SELECT json(' { ''a'' : 1 , } ')"), SqliteValue.Text "{\"a\":1}") andalso
          valEq (scalarQuery (db, "SELECT json_array(1, 'hi', NULL)"), SqliteValue.Text "[1,\"hi\",null]") andalso
          valEq (scalarQuery (db, "SELECT json_object('k', 42)"), SqliteValue.Text "{\"k\":42}") andalso
          valEq (scalarQuery (db, "SELECT json_array_length('{\"a\":[1,2,3]}', '$.a')"), SqliteValue.Int 3) andalso
          valEq (scalarQuery (db, "SELECT json_error_position('{\"a\":1}')"), SqliteValue.Int 0) andalso
          valEq (scalarQuery (db, "SELECT json_extract('{\"a\":[10,\"hi\"]}', '$.a[1]')"), SqliteValue.Text "hi") andalso
          valEq (scalarQuery (db, "SELECT '{\"a\":\"hi\"}' -> '$.a'"), SqliteValue.Text "\"hi\"") andalso
          valEq (scalarQuery (db, "SELECT '{\"a\":\"hi\"}' ->> '$.a'"), SqliteValue.Text "hi") andalso
          valEq (scalarQuery (db, "SELECT json_insert('{\"a\":1}', '$.a', 2, '$.b', 3)"),
                 SqliteValue.Text "{\"a\":1,\"b\":3}") andalso
          valEq (scalarQuery (db, "SELECT json_replace('{\"a\":1}', '$.a', 2, '$.b', 3)"),
                 SqliteValue.Text "{\"a\":2}") andalso
          valEq (scalarQuery (db, "SELECT json_set('{\"a\":1}', '$.a', 2, '$.b', 3)"),
                 SqliteValue.Text "{\"a\":2,\"b\":3}") andalso
          valEq (scalarQuery (db, "SELECT json_remove('{\"a\":1,\"b\":2}', '$.a')"),
                 SqliteValue.Text "{\"b\":2}") andalso
          valEq (scalarQuery (db,
                   "SELECT json_patch('{\"a\":\"b\",\"c\":{\"d\":\"e\",\"f\":\"g\"}}', '{\"a\":\"z\",\"c\":{\"f\":null}}')"),
                 SqliteValue.Text "{\"a\":\"z\",\"c\":{\"d\":\"e\"}}") andalso
          valEq (scalarQuery (db, "SELECT json_type('{\"a\":true}', '$.a')"), SqliteValue.Text "true") andalso
          valEq (scalarQuery (db, "SELECT json_valid('{\"a\":1}')"), SqliteValue.Int 1) andalso
          valEq (scalarQuery (db, "SELECT json_quote('a\"b')"), SqliteValue.Text "\"a\\\"b\""))

        val () = check ("-> / ->> arrow edge cases (-1, 1.0, $#)",
          valEq (scalarQuery (db, "SELECT '[10,20,30]' -> -1"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT '[10,20,30]' ->> -2"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT '[10,20,30]' -> 1.0"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT '[10,20,30]' -> '$[#-1]'"), SqliteValue.Text "30") andalso
          valEq (scalarQuery (db, "SELECT '{\"1.5\":\"v\",\"-1\":\"neg\"}' -> 1.5"), SqliteValue.Text "\"v\"") andalso
          valEq (scalarQuery (db, "SELECT '{\"1.5\":\"v\",\"-1\":\"neg\"}' -> -1"), SqliteValue.Text "\"neg\""))

        val () = Sqlite.exec (db, "CREATE TABLE kv (k TEXT, v INT)")
        val () = Sqlite.exec (db, "INSERT INTO kv VALUES ('x', 10), ('y', 20)")
        val () = check ("json_group_array & json_group_object",
          valEq (scalarQuery (db, "SELECT json_group_array(v) FROM kv"), SqliteValue.Text "[10,20]") andalso
          valEq (scalarQuery (db, "SELECT json_group_object(k, v) FROM kv"),
                 SqliteValue.Text "{\"x\":10,\"y\":20}"))

        val () = Sqlite.exec (db, "CREATE TABLE tj_sub (k TEXT, v TEXT)")
        val () = Sqlite.exec (db, "INSERT INTO tj_sub VALUES ('a', '[1,2]'), ('b', 'plain')")
        val () = check ("json_group_array & json_group_object preserve JSON subtype",
          valEq (scalarQuery (db, "SELECT json_group_array(json('[1,2]'))"),
                 SqliteValue.Text "[[1,2]]") andalso
          valEq (scalarQuery (db, "SELECT json_group_object('a', json('[1,2]'))"),
                 SqliteValue.Text "{\"a\":[1,2]}") andalso
          valEq (scalarQuery (db, "SELECT json_group_array(CASE WHEN k='a' THEN json(v) ELSE v END) FROM (SELECT k, v FROM tj_sub ORDER BY k)"),
                 SqliteValue.Text "[[1,2],\"plain\"]") andalso
          valEq (scalarQuery (db, "SELECT json_group_object(k, CASE WHEN k='a' THEN json(v) ELSE v END) FROM (SELECT k, v FROM tj_sub ORDER BY k)"),
                 SqliteValue.Text "{\"a\":[1,2],\"b\":\"plain\"}"))

        val winRows = Sqlite.query (db,
          "SELECT v, json_group_array(v) OVER (ORDER BY v ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING EXCLUDE CURRENT ROW) FROM (SELECT 1 AS v UNION ALL SELECT 2 UNION ALL SELECT 3)", [])
        val () = check ("json_group_array window EXCLUDE CURRENT ROW preserves order",
          List.length winRows = 3 andalso
          valEq (Sqlite.colValue (List.nth (winRows, 0), 1), SqliteValue.Text "[2]") andalso
          valEq (Sqlite.colValue (List.nth (winRows, 1), 1), SqliteValue.Text "[1,3]") andalso
          valEq (Sqlite.colValue (List.nth (winRows, 2), 1), SqliteValue.Text "[2]"))

        val eachRows = Sqlite.query (db, "SELECT key, value, fullkey FROM json_each('{\"x\":10,\"y\":[1,2]}')", [])
        val () = check ("json_each rows = 2", List.length eachRows = 2)

        val treeRows = Sqlite.query (db, "SELECT key, value, fullkey FROM json_tree('{\"a\":[10,20]}')", [])
        val () = check ("json_tree rows = 4", List.length treeRows = 4)
      in
        ()
      end)

  fun testAuditBuiltinsDatetimeJson1 () =
    Sqlite.withMemory (fn db =>
      let
        fun raisesTooBig (sql : string) : bool =
          (ignore (scalarQuery (db, sql)); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrTooBig, ...} => true
        fun raisesSqliteErr (sql : string) : bool =
          (ignore (scalarQuery (db, sql)); false)
          handle Sqlite.SqliteError _ => true
        fun repeatStr (s : string, n : int) : string =
          let
            fun go (0, acc) = String.concat acc
              | go (k, acc) = go (k - 1, s :: acc)
          in
            go (n, [])
          end

        (* 1. printf %Q on numbers & -0.0 formatting *)
        val () = check ("printf %Q and -0.0 semantics",
          valEq (scalarQuery (db, "SELECT printf('%Q', 123)"), SqliteValue.Text "'123'") andalso
          valEq (scalarQuery (db, "SELECT printf('%Q', 1.5)"), SqliteValue.Text "'1.5'") andalso
          valEq (scalarQuery (db, "SELECT printf('%.2f', -0.0)"), SqliteValue.Text "0.00") andalso
          valEq (scalarQuery (db, "SELECT printf('%g', -0.0)"), SqliteValue.Text "0"))

        (* 2. Arity checks for coalesce & string_agg *)
        val () = Sqlite.exec (db, "CREATE TABLE t_sa (x TEXT); INSERT INTO t_sa VALUES ('a'), ('b')")
        val () = check ("coalesce(1 arg) and string_agg(1 arg) raise SqliteError",
          raisesSqliteErr "SELECT coalesce(5)" andalso
          raisesSqliteErr "SELECT string_agg(x) FROM t_sa")

        (* 3. Linear-time KMP replace & instr on repetitive input *)
        val hay = repeatStr ("a", 1500) ^ "b"
        val pat = repeatStr ("a", 400) ^ "b"
        val () = check ("KMP instr & replace on repetitive pattern",
          valEq (scalarQuery (db, "SELECT instr('" ^ hay ^ "', '" ^ pat ^ "')"), SqliteValue.Int 1101) andalso
          valEq (scalarQuery (db, "SELECT length(replace('" ^ hay ^ "', '" ^ pat ^ "', 'X'))"), SqliteValue.Int 1101))

        (* 4. Datetime overflow, trailing spaces, 24:00, subsec rounding, non-text strftime fmt *)
        val () = check ("datetime overflow/24:00/subsec/strftime edge cases",
          valEq (scalarQuery (db, "SELECT date('999999999999999999999999999')"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT date('2024-01-01', 'weekday 1e30')"), SqliteValue.Null) andalso
          valEq (scalarQuery (db, "SELECT date('2024-01-01 ')"), SqliteValue.Text "2024-01-01") andalso
          valEq (scalarQuery (db, "SELECT date('2024-01-01 24:00:00')"), SqliteValue.Text "2024-01-01") andalso
          valEq (scalarQuery (db, "SELECT strftime(123, '2024-01-01')"), SqliteValue.Text "123") andalso
          valEq (scalarQuery (db, "SELECT strftime('%f', '2024-01-01 00:00:00.9999')"), SqliteValue.Text "01.000") andalso
          valEq (scalarQuery (db, "SELECT strftime('%s', '1969-12-31 23:59:59.500', 'subsec')"), SqliteValue.Text "-0.500") andalso
          valEq (scalarQuery (db, "SELECT unixepoch('1969-12-31 23:59:59.9999')"), SqliteValue.Int 0))

        (* 5. JSON1 JSON5 normalization, huge ints, duplicate-key remove, path overflow/depth *)
        val deepPath = "$" ^ repeatStr (".a", 1005)
        val () = check ("JSON1 JSON5 normalization, huge ints, duplicate remove, overflow path",
          valEq (scalarQuery (db, "SELECT json_type('99999999999999999999999999999')"), SqliteValue.Text "integer") andalso
          valEq (scalarQuery (db, "SELECT json('0x10')"), SqliteValue.Text "16") andalso
          valEq (scalarQuery (db, "SELECT json('-0x10')"), SqliteValue.Text "-16") andalso
          valEq (scalarQuery (db, "SELECT json('+5')"), SqliteValue.Text "5") andalso
          valEq (scalarQuery (db, "SELECT json('.5')"), SqliteValue.Text "0.5") andalso
          valEq (scalarQuery (db, "SELECT json('5.')"), SqliteValue.Text "5.0") andalso
          valEq (scalarQuery (db, "SELECT json('Infinity')"), SqliteValue.Text "9e999") andalso
          valEq (scalarQuery (db, "SELECT json('-Infinity')"), SqliteValue.Text "-9e999") andalso
          valEq (scalarQuery (db, "SELECT json('NaN')"), SqliteValue.Text "null") andalso
          valEq (scalarQuery (db, "SELECT json_remove('{\"a\":1,\"a\":2}', '$.a')"), SqliteValue.Text "{\"a\":2}") andalso
          valEq (scalarQuery (db, "SELECT json_extract('[1]', '$[99999999999999999999999999]')"), SqliteValue.Null))
        val () = check ("JSON1 path deeper than 1000 steps rejected",
          raisesSqliteErr ("SELECT json_extract('{}', '" ^ deepPath ^ "')"))

        (* 6. LimitLength OOM amplification bombs rejected with ErrTooBig *)
        val prevLim = Sqlite.setLimit (db, Sqlite.LimitLength, 16)
        val () = check ("LimitLength blocks printf/hex/replace/json OOM bombs",
          raisesTooBig "SELECT printf('%.100000000d', 1)" andalso
          raisesTooBig "SELECT printf('%.*c', 100000000, 'a')" andalso
          raisesTooBig "SELECT printf('%*s', -9223372036854775808, 'a')" andalso
          raisesTooBig "SELECT hex('0123456789')" andalso
          raisesTooBig "SELECT replace('aaaaaaaaaa', 'a', 'bb')" andalso
          raisesTooBig "SELECT json_array('0123456789', '0123456789')" andalso
          raisesTooBig "SELECT json_extract('{\"a\":\"01234567890123456789\"}', '$.a')")
        val _ = Sqlite.setLimit (db, Sqlite.LimitLength, prevLim)
      in
        ()
      end)

  val tests =
    Test.describe "sqlite-builtins"
      [Test.it "core-scalars" testCoreScalarsSql,
       Test.it "aggregates" testAggregatesSql,
       Test.it "datetime" testDateTimeSql,
       Test.it "math" testMathSql,
       Test.it "json1" testJson1Sql,
       Test.it "audit-builtins-datetime-json1" testAuditBuiltinsDatetimeJson1]
end

structure SqliteBuiltinsMain = Main (struct val name = "sqlite-builtins" val tests = SqliteBuiltinsTest.tests end)
val () = SqliteBuiltinsMain.main ()
