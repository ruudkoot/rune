(* libraries: test/unit binary encoding io gis gis/io *)
(* Unit tests for Dbf (dBase III/IV/V, .cpg/LDID codepages, .dbt memos, streaming,
   and pre-allocation bounds) (docs/plans/lib/gis.md, M9). *)
structure GisDbfTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun isLimitOrFormat (E.GisError {code = E.LimitExceeded, ...}) = true
    | isLimitOrFormat (E.GisError {code = E.FormatError, ...}) = true
    | isLimitOrFormat _ = false

  fun testAllFieldTypesAndMemo () =
    let
      val fields = Vector.fromList [
        Dbf.makeField ("NAME", Dbf.CharField, 24, 0),
        Dbf.makeField ("POP", Dbf.NumericField, 12, 0),
        Dbf.makeField ("SCORE", Dbf.FloatField, 10, 3),
        Dbf.makeField ("ACTIVE", Dbf.LogicalField, 1, 0),
        Dbf.makeField ("BIRTH", Dbf.DateField, 8, 0),
        Dbf.makeField ("NOTE", Dbf.MemoField, 10, 0)
      ]
      val rows = [
        {deleted = false, values = Vector.fromList [
          Dbf.DbfString "Z\195\188rich",
          Dbf.DbfInt (IntInf.fromInt 421878),
          Dbf.DbfFloat 98.5,
          Dbf.DbfBool true,
          Dbf.DbfDate {year = 2026, month = 12, day = 21},
          Dbf.DbfMemo "Memo entry one"
        ]},
        {deleted = true, values = Vector.fromList [
          Dbf.DbfString "Deleted",
          Dbf.DbfNull,
          Dbf.DbfNull,
          Dbf.DbfNull,
          Dbf.DbfNull,
          Dbf.DbfNull
        ]},
        {deleted = false, values = Vector.fromList [
          Dbf.DbfString "Tokyo",
          Dbf.DbfInt (IntInf.fromInt 14000000),
          Dbf.DbfFloat 12.25,
          Dbf.DbfBool false,
          Dbf.DbfDate {year = 1999, month = 1, day = 5},
          Dbf.DbfMemo "Memo entry two"
        ]}
      ]
      val (dbfSink, finDbf) = ByteSink.toBytes ()
      val (dbtSink, finDbt) = ByteSink.toBytes ()
      val wopts : Dbf.write_options = {
        encoding = Encoding.Utf8,
        version = 0x03,
        lastUpdate = SOME {year = 2026, month = 12, day = 21},
        memoSink = SOME dbtSink
      }
      val _ = Dbf.writeToSink wopts dbfSink (fields, rows)
      val dbfBytes = finDbf ()
      val dbtBytes = finDbt ()
      val roptsNoDel : Dbf.read_options = {
        limits = L.defaults,
        cpg = SOME "UTF-8",
        defaultEncoding = Encoding.Windows1252,
        includeDeleted = false,
        memo = SOME (ByteSource.fromBytes dbtBytes)
      }
      val roptsWithDel : Dbf.read_options = {
        limits = L.defaults,
        cpg = SOME "UTF-8",
        defaultEncoding = Encoding.Windows1252,
        includeDeleted = true,
        memo = SOME (ByteSource.fromBytes dbtBytes)
      }
      val tbl = Dbf.decodeWith roptsNoDel dbfBytes
      val tblAll = Dbf.decodeWith roptsWithDel dbfBytes
    in
      check ("skip deleted yields 2 active rows", Vector.length (#rows tbl) = 2);
      check ("includeDeleted yields all 3 rows", Vector.length (#rows tblAll) = 3);
      check ("UTF-8 Zurich decoded",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tbl, 0)), 0), Dbf.DbfString "Z\195\188rich"));
      check ("Numeric int decoded",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tbl, 0)), 1), Dbf.DbfInt (IntInf.fromInt 421878)));
      check ("Float decoded",
        case Vector.sub (#values (Vector.sub (#rows tbl, 0)), 2) of
          Dbf.DbfFloat r => Real.abs (r - 98.5) < 1.0e~6
        | _ => false);
      check ("Logical true decoded",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tbl, 0)), 3), Dbf.DbfBool true));
      check ("Date decoded",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tbl, 0)), 4), Dbf.DbfDate {year = 2026, month = 12, day = 21}));
      check ("Memo .dbt decoded",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tbl, 0)), 5), Dbf.DbfMemo "Memo entry one"));
      check ("Row 2 memo .dbt decoded",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tbl, 1)), 5), Dbf.DbfMemo "Memo entry two"))
    end

  fun testCodepagesAndStreaming () =
    let
      val fields = Vector.fromList [Dbf.makeField ("CITY", Dbf.CharField, 20, 0)]
      val rows = [
        {deleted = false, values = Vector.fromList [Dbf.DbfString "Caf\195\169"]},
        {deleted = false, values = Vector.fromList [Dbf.DbfString "M\195\188nchen"]}
      ]
      val w1252 : Dbf.write_options = {
        encoding = Encoding.Windows1252, version = 0x03, lastUpdate = NONE, memoSink = NONE
      }
      val bytes1252 = Dbf.encodeWith w1252 (fields, rows)
      (* Decode using LDID alone (cpg = NONE) *)
      val tblLdid = Dbf.decode bytes1252
      (* Shift_JIS test *)
      val wSjis : Dbf.write_options = {
        encoding = Encoding.ShiftJis, version = 0x03, lastUpdate = NONE, memoSink = NONE
      }
      val rowsSjis = [{deleted = false, values = Vector.fromList [Dbf.DbfString "\230\157\177\228\186\172"]}]
      val bytesSjis = Dbf.encodeWith wSjis (fields, rowsSjis)
      val tblSjis = Dbf.decode bytesSjis

      (* Streaming reader + random access readRowAt *)
      val r = Dbf.openReader Dbf.defaultReadOptions (ByteSource.fromBytes bytes1252)
      val row1 = Dbf.readRowAt (r, 1)
      val cnt = Dbf.foldRows Dbf.defaultReadOptions (ByteSource.fromBytes bytes1252) (fn (_, n) => n + 1) 0
      val _ = Dbf.closeReader r
    in
      check ("Windows-1252 LDID auto-detected", #encoding (#header tblLdid) = Encoding.Windows1252);
      check ("Windows-1252 Cafe roundtrip",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tblLdid, 0)), 0), Dbf.DbfString "Caf\195\169"));
      check ("Shift_JIS LDID auto-detected", #encoding (#header tblSjis) = Encoding.ShiftJis);
      check ("Shift_JIS Tokyo roundtrip",
        Dbf.equalValue (Vector.sub (#values (Vector.sub (#rows tblSjis, 0)), 0), Dbf.DbfString "\230\157\177\228\186\172"));
      check ("readRowAt index 1 returns Munchen",
        Dbf.equalValue (Vector.sub (#values row1, 0), Dbf.DbfString "M\195\188nchen"));
      check ("foldRows counts 2 rows", cnt = 2);
      check ("parseCodepage handles aliases",
        Dbf.parseCodepage "CP936" = SOME Encoding.Gbk
        andalso Dbf.parseCodepage "ISO-8859-15" = SOME Encoding.Iso8859_15
        andalso Dbf.parseCodepage "utf8" = SOME Encoding.Utf8)
    end

  fun testSecurityBombs () =
    let
      (* Craft valid 65-byte DBF header claiming 1,000,000,000 records *)
      val b = ByteBuf.new 65
      val _ = (
        ByteBuf.pushIntByte (b, 0x03);
        ByteBuf.pushIntByte (b, 126); ByteBuf.pushIntByte (b, 1); ByteBuf.pushIntByte (b, 1);
        ByteBuf.pushU32LE (b, 0w1000000000);
        ByteBuf.pushU16LE (b, 65);
        ByteBuf.pushU16LE (b, 11);
        ByteBuf.pushZeros (b, 20);
        ByteBuf.pushString (b, "A"); ByteBuf.pushZeros (b, 10);
        ByteBuf.pushString (b, "C");
        ByteBuf.pushZeros (b, 4);
        ByteBuf.pushIntByte (b, 10);
        ByteBuf.pushZeros (b, 15);
        ByteBuf.pushByte (b, 0wx0D)
      )
      val bogusBytes = ByteBuf.toVector b
    in
      raises ("rejects 1e9 recordCount bomb before allocation", isLimitOrFormat, fn () =>
        ignore (Dbf.decode bogusBytes));
      raises ("rejects truncated DBF", isCode E.FormatError, fn () =>
        ignore (Dbf.decode (Word8Vector.fromList [0wx03, 0wx00, 0wx01])))
    end

  val tests =
    Test.describe "gis/io/dbf"
      [Test.it "all-field-types-and-memo" testAllFieldTypesAndMemo,
       Test.it "codepages-and-streaming" testCodepagesAndStreaming,
       Test.it "security-bombs" testSecurityBombs]
end

structure GisDbfMain = Main (struct val name = "gis/io/dbf" val tests = GisDbfTests.tests end)
val () = GisDbfMain.main ()
