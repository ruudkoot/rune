(* libraries: test/unit sqlite *)
(* Unit tests for lib/sqlite M2: SqliteValue and SqliteFormat. *)
structure SqliteFormatTest =
struct
  val check = Expect.that

  fun raisesFormat (label : string, f : unit -> 'a) : unit =
    let
      val raised =
        (ignore (f ()); false)
        handle SqliteFormat.FormatError _ => true
    in
      check (label, raised)
    end

  fun hexNibble c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex char: " ^ String.str c)

  fun vecFromHex (h : string) : Word8Vector.vector =
    let
      val n = String.size h
      val () = if n mod 2 = 0 then () else raise Fail ("odd hex length: " ^ h)
    in
      Word8Vector.tabulate (n div 2, fn i =>
        Word8.fromInt (hexNibble (String.sub (h, 2 * i)) * 16 + hexNibble (String.sub (h, 2 * i + 1))))
    end

  fun testValuesAndPredicates () =
    let
      val nan = 0.0 / 0.0
      val vNan = SqliteValue.Real nan
    in
      check ("storageClass",
        SqliteValue.storageClass SqliteValue.Null = SqliteValue.NullClass
        andalso SqliteValue.storageClass (SqliteValue.Int 42) = SqliteValue.IntClass
        andalso SqliteValue.storageClass (SqliteValue.Real 1.5) = SqliteValue.RealClass
        andalso SqliteValue.storageClass (SqliteValue.Text "a") = SqliteValue.TextClass
        andalso SqliteValue.storageClass (SqliteValue.Blob (vecFromHex "00")) = SqliteValue.BlobClass
        andalso SqliteValue.storageClass vNan = SqliteValue.NullClass);
      check ("typeName",
        SqliteValue.typeName SqliteValue.Null = "null"
        andalso SqliteValue.typeName vNan = "null"
        andalso SqliteValue.typeName (SqliteValue.Int 0) = "integer"
        andalso SqliteValue.typeName (SqliteValue.Real 0.0) = "real"
        andalso SqliteValue.typeName (SqliteValue.Text "") = "text"
        andalso SqliteValue.typeName (SqliteValue.Blob (vecFromHex "")) = "blob");
      check ("isNull",
        SqliteValue.isNull SqliteValue.Null
        andalso SqliteValue.isNull vNan
        andalso not (SqliteValue.isNull (SqliteValue.Int 0)));
      check ("isTruthy",
        not (SqliteValue.isTruthy SqliteValue.Null)
        andalso not (SqliteValue.isTruthy vNan)
        andalso not (SqliteValue.isTruthy (SqliteValue.Int 0))
        andalso SqliteValue.isTruthy (SqliteValue.Int 1)
        andalso SqliteValue.isTruthy (SqliteValue.Int ~7)
        andalso not (SqliteValue.isTruthy (SqliteValue.Real 0.0))
        andalso not (SqliteValue.isTruthy (SqliteValue.Real ~0.0))
        andalso SqliteValue.isTruthy (SqliteValue.Real 0.5)
        andalso not (SqliteValue.isTruthy (SqliteValue.Text "0"))
        andalso not (SqliteValue.isTruthy (SqliteValue.Text "0.0"))
        andalso not (SqliteValue.isTruthy (SqliteValue.Text "abc"))
        andalso SqliteValue.isTruthy (SqliteValue.Text "0.5")
        andalso SqliteValue.isTruthy (SqliteValue.Text "1abc")
        andalso SqliteValue.isTruthy (SqliteValue.Blob (vecFromHex "31")))
    end

  fun testCollations () =
    (check ("binaryCollation",
       SqliteValue.binaryCollation ("a", "b") = LESS
       andalso SqliteValue.binaryCollation ("A", "a") = LESS
       andalso SqliteValue.binaryCollation ("abc", "abc") = EQUAL
       andalso SqliteValue.binaryCollation ("abcd", "abc") = GREATER);
     check ("nocaseCollation",
       SqliteValue.nocaseCollation ("Abc", "abc") = EQUAL
       andalso SqliteValue.nocaseCollation ("XYZ", "xya") = GREATER
       andalso SqliteValue.nocaseCollation ("\195\169", "\195\137") = GREATER);
     check ("rtrimCollation",
       SqliteValue.rtrimCollation ("hi  ", "hi") = EQUAL
       andalso SqliteValue.rtrimCollation ("hi", "hi    ") = EQUAL
       andalso SqliteValue.rtrimCollation ("hi\t", "hi") = GREATER
       andalso SqliteValue.rtrimCollation (" a ", " a") = EQUAL))

  fun testOrdering () =
    let
      val nan = 0.0 / 0.0
      val pow2_53_int = 9007199254740992 : Int64.int
      val pow2_53_p1 = 9007199254740993 : Int64.int
      val pow2_53_real = 9007199254740992.0
      val maxI64 = Option.valOf Int64.maxInt
      val minI64 = Option.valOf Int64.minInt
      val pow2_63 = 9223372036854775808.0
      val negPow2_63 = ~9223372036854775808.0
      val belowPow2_63_int = 9223372036854774784 : Int64.int
      val belowPow2_63_p1 = 9223372036854774785 : Int64.int
      val belowPow2_63_m1 = 9223372036854774783 : Int64.int
      val belowPow2_63_real = 9223372036854774784.0
      val ordered =
        [SqliteValue.Null,
         SqliteValue.Real Real.negInf,
         SqliteValue.Real (~9223372036854777856.0),
         SqliteValue.Int minI64,
         SqliteValue.Real ~1.5,
         SqliteValue.Int ~1,
         SqliteValue.Real ~0.5,
         SqliteValue.Int 0,
         SqliteValue.Real 0.5,
         SqliteValue.Int 1,
         SqliteValue.Int pow2_53_int,
         SqliteValue.Int pow2_53_p1,
         SqliteValue.Int belowPow2_63_m1,
         SqliteValue.Int belowPow2_63_int,
         SqliteValue.Int belowPow2_63_p1,
         SqliteValue.Int maxI64,
         SqliteValue.Real pow2_63,
         SqliteValue.Real Real.posInf,
         SqliteValue.Text "",
         SqliteValue.Text "A",
         SqliteValue.Text "a",
         SqliteValue.Blob (vecFromHex ""),
         SqliteValue.Blob (vecFromHex "00"),
         SqliteValue.Blob (vecFromHex "ff")]
      fun checkTransitive [] = true
        | checkTransitive (x :: xs) =
            SqliteValue.compare (x, x) = EQUAL
            andalso List.all (fn y =>
              SqliteValue.compare (x, y) = LESS
              andalso SqliteValue.compare (y, x) = GREATER) xs
            andalso checkTransitive xs
    in
      check ("NaN equals Null in order",
        SqliteValue.compare (SqliteValue.Real nan, SqliteValue.Null) = EQUAL);
      check ("zeros equal",
        SqliteValue.compare (SqliteValue.Real ~0.0, SqliteValue.Real 0.0) = EQUAL
        andalso SqliteValue.compare (SqliteValue.Real ~0.0, SqliteValue.Int 0) = EQUAL
        andalso SqliteValue.compare (SqliteValue.Int 0, SqliteValue.Real 0.0) = EQUAL);
      check ("exact 2^53 boundary",
        SqliteValue.compare (SqliteValue.Real pow2_53_real, SqliteValue.Int pow2_53_int) = EQUAL
        andalso SqliteValue.compare (SqliteValue.Real pow2_53_real, SqliteValue.Int pow2_53_p1) = LESS
        andalso SqliteValue.compare (SqliteValue.Int pow2_53_p1, SqliteValue.Real pow2_53_real) = GREATER);
      check ("exact Int64 max/min vs 2^63",
        SqliteValue.compare (SqliteValue.Int maxI64, SqliteValue.Real pow2_63) = LESS
        andalso SqliteValue.compare (SqliteValue.Real pow2_63, SqliteValue.Int maxI64) = GREATER
        andalso SqliteValue.compare (SqliteValue.Int minI64, SqliteValue.Real negPow2_63) = EQUAL
        andalso SqliteValue.compare (SqliteValue.Real negPow2_63, SqliteValue.Int minI64) = EQUAL
        andalso SqliteValue.compare (SqliteValue.Int belowPow2_63_int, SqliteValue.Real belowPow2_63_real) = EQUAL
        andalso SqliteValue.compare (SqliteValue.Int belowPow2_63_p1, SqliteValue.Real belowPow2_63_real) = GREATER
        andalso SqliteValue.compare (SqliteValue.Int belowPow2_63_m1, SqliteValue.Real belowPow2_63_real) = LESS);
      check ("equalWith nocase",
        SqliteValue.equalWith SqliteValue.nocaseCollation
          (SqliteValue.Text "AbC", SqliteValue.Text "abc"));
      check ("strict weak ordering across all 5 classes", checkTransitive ordered)
    end

  fun testAffinitiesAndCasts () =
    let
      val maxI64 = Option.valOf Int64.maxInt
      val minI64 = Option.valOf Int64.minInt
    in
    (check ("affinityFromTypeName",
       SqliteValue.affinityFromTypeName "INTEGER" = SqliteValue.AffinityInteger
       andalso SqliteValue.affinityFromTypeName "bigint" = SqliteValue.AffinityInteger
       andalso SqliteValue.affinityFromTypeName "VARCHAR(64)" = SqliteValue.AffinityText
       andalso SqliteValue.affinityFromTypeName "clob" = SqliteValue.AffinityText
       andalso SqliteValue.affinityFromTypeName "" = SqliteValue.AffinityBlob
       andalso SqliteValue.affinityFromTypeName "BLOB" = SqliteValue.AffinityBlob
       andalso SqliteValue.affinityFromTypeName "DOUBLE PRECISION" = SqliteValue.AffinityReal
       andalso SqliteValue.affinityFromTypeName "float" = SqliteValue.AffinityReal
       andalso SqliteValue.affinityFromTypeName "DECIMAL(10,2)" = SqliteValue.AffinityNumeric
       andalso SqliteValue.affinityFromTypeName "BOOLEAN" = SqliteValue.AffinityNumeric);
     check ("applyAffinity",
       SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text " 42 "), SqliteValue.Int 42) = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Real 42.0)) = SqliteValue.IntClass
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text "1e2")) = SqliteValue.IntClass
       andalso SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text "1e2"), SqliteValue.Int 100) = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "9223372036854775808")) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "-9223372036854775809")) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text "-9223372036854775809")) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Real ~9223372036854775808.0)) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Real ~9223372036854774784.0)) = SqliteValue.IntClass
       andalso SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "-9223372036854775808"), SqliteValue.Int minI64) = EQUAL
       andalso SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text (CharVector.tabulate (5000, fn i => if i < 4998 then #"0" else if i = 4998 then #"4" else #"2"))), SqliteValue.Int 42) = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text (CharVector.tabulate (5000, fn _ => #"9")))) = SqliteValue.RealClass
       andalso SqliteValue.toInt64 (SqliteValue.Text (CharVector.tabulate (5000, fn _ => #"9"))) = maxI64
       andalso SqliteValue.toInt64 (SqliteValue.Text ("-" ^ CharVector.tabulate (5000, fn _ => #"9"))) = minI64
       andalso SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "42abc"), SqliteValue.Text "42abc") = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityReal, SqliteValue.Int 7)) = SqliteValue.RealClass
       andalso SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityText, SqliteValue.Int 99), SqliteValue.Text "99") = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.applyAffinity (SqliteValue.AffinityText, SqliteValue.Blob (vecFromHex "31"))) = SqliteValue.BlobClass);
     check ("casts",
       SqliteValue.toInt64 (SqliteValue.Text "123abc") = (123 : Int64.int)
       andalso SqliteValue.toInt64 (SqliteValue.Text "  -45.6e1") = (~45 : Int64.int)
       andalso SqliteValue.toInt64 (SqliteValue.Text "99999999999999999999") = maxI64
       andalso SqliteValue.toInt64 (SqliteValue.Text "-99999999999999999999") = minI64
       andalso SqliteValue.toInt64 (SqliteValue.Real 1e100) = maxI64
       andalso SqliteValue.toInt64 (SqliteValue.Real ~1e100) = minI64
       andalso SqliteValue.toInt64 (SqliteValue.Blob (vecFromHex "3132")) = (12 : Int64.int)
       andalso Real.== (SqliteValue.toReal (SqliteValue.Text "  12.5xyz"), 12.5)
       andalso Real.== (SqliteValue.toReal (SqliteValue.Text "inf"), 0.0)
       andalso SqliteValue.toText (SqliteValue.Int ~99) = "-99"
       andalso SqliteValue.toText (SqliteValue.Real 1.0) = "1.0"
       andalso SqliteValue.toText (SqliteValue.Real ~0.0) = "0.0"
       andalso Word8Vector.length (SqliteValue.toBlob (SqliteValue.Text "hi")) = 2);
     check ("sqlQuote",
       SqliteValue.sqlQuote SqliteValue.Null = "NULL"
       andalso SqliteValue.sqlQuote (SqliteValue.Int ~42) = "-42"
       andalso SqliteValue.sqlQuote (SqliteValue.Real 1.5) = "1.5"
       andalso SqliteValue.sqlQuote (SqliteValue.Real Real.posInf) = "Inf"
       andalso SqliteValue.sqlQuote (SqliteValue.Real Real.negInf) = "-Inf"
       andalso SqliteValue.sqlQuote (SqliteValue.Text "a'b") = "'a''b'"
       andalso SqliteValue.sqlQuote (SqliteValue.Blob (vecFromHex "01ab")) = "X'01AB'"))
    end

  fun testArithmeticAndBitwise () =
    let
      val maxI64 = Option.valOf Int64.maxInt
      val minI64 = Option.valOf Int64.minInt
    in
    (check ("add/sub/mul overflow promotion",
       SqliteValue.storageClass (SqliteValue.add (SqliteValue.Int maxI64, SqliteValue.Int 1)) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.sub (SqliteValue.Int minI64, SqliteValue.Int 1)) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.mul (SqliteValue.Int maxI64, SqliteValue.Int 2)) = SqliteValue.RealClass
       andalso SqliteValue.storageClass (SqliteValue.negate (SqliteValue.Int minI64)) = SqliteValue.RealClass
       andalso SqliteValue.compare (SqliteValue.negate (SqliteValue.Int minI64), SqliteValue.Real 9223372036854775808.0) = EQUAL);
     check ("divide/modulo",
       SqliteValue.isNull (SqliteValue.divide (SqliteValue.Int 1, SqliteValue.Int 0))
       andalso SqliteValue.isNull (SqliteValue.divide (SqliteValue.Real 1.0, SqliteValue.Real 0.0))
       andalso SqliteValue.isNull (SqliteValue.modulo (SqliteValue.Int 1, SqliteValue.Int 0))
       andalso SqliteValue.compare (SqliteValue.divide (SqliteValue.Int ~7, SqliteValue.Int 2), SqliteValue.Int ~3) = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.divide (SqliteValue.Int minI64, SqliteValue.Int ~1)) = SqliteValue.RealClass
       andalso SqliteValue.compare (SqliteValue.modulo (SqliteValue.Int ~7, SqliteValue.Int 3), SqliteValue.Int ~1) = EQUAL
       andalso SqliteValue.storageClass (SqliteValue.modulo (SqliteValue.Real 7.5, SqliteValue.Real 2.0)) = SqliteValue.RealClass
       andalso SqliteValue.compare (SqliteValue.modulo (SqliteValue.Real 7.5, SqliteValue.Real 2.0), SqliteValue.Real 1.0) = EQUAL);
     check ("bitwise",
       SqliteValue.compare (SqliteValue.bitAnd (SqliteValue.Int 6, SqliteValue.Int 3), SqliteValue.Int 2) = EQUAL
       andalso SqliteValue.compare (SqliteValue.bitOr (SqliteValue.Int 4, SqliteValue.Int 2), SqliteValue.Int 6) = EQUAL
       andalso SqliteValue.compare (SqliteValue.bitNot (SqliteValue.Int 0), SqliteValue.Int ~1) = EQUAL
       andalso SqliteValue.compare (SqliteValue.shiftLeft (SqliteValue.Int 1, SqliteValue.Int 63), SqliteValue.Int minI64) = EQUAL
       andalso SqliteValue.compare (SqliteValue.shiftLeft (SqliteValue.Int 1, SqliteValue.Int 64), SqliteValue.Int 0) = EQUAL
       andalso SqliteValue.compare (SqliteValue.shiftLeft (SqliteValue.Int ~4, SqliteValue.Int ~1), SqliteValue.Int ~2) = EQUAL
       andalso SqliteValue.compare (SqliteValue.shiftRight (SqliteValue.Int ~16, SqliteValue.Int 2), SqliteValue.Int ~4) = EQUAL
       andalso SqliteValue.compare (SqliteValue.shiftRight (SqliteValue.Int ~16, SqliteValue.Int 64), SqliteValue.Int ~1) = EQUAL
       andalso SqliteValue.compare (SqliteValue.shiftRight (SqliteValue.Int 16, SqliteValue.Int ~2), SqliteValue.Int 64) = EQUAL
       andalso SqliteValue.isNull (SqliteValue.bitAnd (SqliteValue.Null, SqliteValue.Int 1))))
    end

  fun testDbHeader () =
    let
      val h4k = SqliteFormat.defaultHeader {pageSize = 4096, encoding = SqliteValue.Utf8}
      val b4k = SqliteFormat.encodeDbHeader h4k
      val d4k = SqliteFormat.decodeDbHeader b4k
      val h64k = SqliteFormat.defaultHeader {pageSize = 65536, encoding = SqliteValue.Utf16Be}
      val b64k = SqliteFormat.encodeDbHeader h64k
      val d64k = SqliteFormat.decodeDbHeader b64k
      val badMagic = Word8Vector.tabulate (100, fn i => if i = 0 then 0wx58 else Word8Vector.sub (b4k, i))
      val badPs = Word8Vector.tabulate (100, fn i => if i = 16 then 0wx00 else if i = 17 then 0wx03 else Word8Vector.sub (b4k, i))
      val badFrac = Word8Vector.tabulate (100, fn i => if i = 21 then 0wx33 else Word8Vector.sub (b4k, i))
      val badVer = Word8Vector.tabulate (100, fn i => if i = 19 then 0wx03 else Word8Vector.sub (b4k, i))
    in
      check ("dbHeader 4096 round-trip",
        Word8Vector.length b4k = 100
        andalso #pageSize d4k = 4096
        andalso #schemaFormat d4k = 0w4
        andalso #textEncoding d4k = SqliteValue.Utf8
        andalso #sqliteVersionNumber d4k = 0w3045001);
      check ("dbHeader 65536 encodes as 1",
        Word8Vector.sub (b64k, 16) = 0w0
        andalso Word8Vector.sub (b64k, 17) = 0w1
        andalso #pageSize d64k = 65536
        andalso #textEncoding d64k = SqliteValue.Utf16Be);
      raisesFormat ("bad page size 1000", fn () => SqliteFormat.defaultHeader {pageSize = 1000, encoding = SqliteValue.Utf8});
      raisesFormat ("bad magic", fn () => SqliteFormat.decodeDbHeader badMagic);
      raisesFormat ("bad page size in bytes", fn () => SqliteFormat.decodeDbHeader badPs);
      raisesFormat ("bad payload fraction", fn () => SqliteFormat.decodeDbHeader badFrac);
      raisesFormat ("bad read version", fn () => SqliteFormat.decodeDbHeader badVer);
      raisesFormat ("truncated header", fn () => SqliteFormat.decodeDbHeader (vecFromHex "001122"))
    end

  fun testVarints () =
    let
      val cases : (Word64.word * int) list =
        [(0w0, 1),
         (0w1, 1),
         (0w127, 1),
         (0w128, 2),
         (0w16383, 2),
         (0w16384, 3),
         (0wx00FFFFFFFFFFFFFF, 8),
         (0wx0100000000000000, 9),
         (0wx7FFFFFFFFFFFFFFF, 9),
         (0wx8000000000000000, 9),
         (0wxFFFFFFFFFFFFFFFF, 9)]
      val allOk = List.all (fn (w, expectedLen) =>
        let
          val enc = SqliteFormat.encodeVarint w
          val (dec, nextOff) = SqliteFormat.decodeVarint (enc, 0)
        in
          Word8Vector.length enc = expectedLen
          andalso nextOff = expectedLen
          andalso dec = w
        end) cases
    in
      check ("varint 1..9 byte round-trips", allOk);
      raisesFormat ("truncated varint", fn () => SqliteFormat.decodeVarint (vecFromHex "80", 0));
      raisesFormat ("truncated 9-byte varint", fn () => SqliteFormat.decodeVarint (vecFromHex "8080808080808080", 0))
    end

  fun testRecords () =
    let
      val maxI64 = Option.valOf Int64.maxInt
      val minI64 = Option.valOf Int64.minInt
      val longText = CharVector.tabulate (300, fn i => Char.chr (65 + (i mod 26)))
      val row =
        [SqliteValue.Null,
         SqliteValue.Int 0,
         SqliteValue.Int 1,
         SqliteValue.Int ~1,
         SqliteValue.Int 127,
         SqliteValue.Int ~128,
         SqliteValue.Int 32767,
         SqliteValue.Int ~32768,
         SqliteValue.Int 8388607,
         SqliteValue.Int ~8388608,
         SqliteValue.Int 2147483647,
         SqliteValue.Int ~2147483648,
         SqliteValue.Int 140737488355327,
         SqliteValue.Int ~140737488355328,
         SqliteValue.Int maxI64,
         SqliteValue.Int minI64,
         SqliteValue.Real 3.141592653589793,
         SqliteValue.Text "caf\195\169",
         SqliteValue.Text longText,
         SqliteValue.Blob (vecFromHex "deadbeef")]
      fun roundTrip enc =
        let
          val encBytes = SqliteFormat.encodeRecord (enc, row)
          val decRow = SqliteFormat.decodeRecord (enc, encBytes)
        in
          ListPair.allEq (fn (a, b) => SqliteValue.compare (a, b) = EQUAL) (row, decRow)
        end
      val emptyEnc = SqliteFormat.encodeRecord (SqliteValue.Utf8, [])
      val emptyDec = SqliteFormat.decodeRecord (SqliteValue.Utf8, emptyEnc)
    in
      check ("record round-trip Utf8", roundTrip SqliteValue.Utf8);
      check ("record round-trip Utf16Le", roundTrip SqliteValue.Utf16Le);
      check ("record round-trip Utf16Be", roundTrip SqliteValue.Utf16Be);
      check ("empty record round-trip", List.null emptyDec);
      raisesFormat ("reserved serial type 10", fn () => SqliteFormat.decodeRecord (SqliteValue.Utf8, vecFromHex "020a"))
    end

  fun testPageJournalWalShm () =
    let
      val leafHdr : SqliteFormat.btree_page_header =
        {kind = SqliteFormat.LeafTable,
         firstFreeblock = 0,
         cellCount = 3,
         cellContentStart = 65536,
         fragmentedFreeBytes = 2,
         rightMostChild = NONE}
      val intHdr : SqliteFormat.btree_page_header =
        {kind = SqliteFormat.InteriorIndex,
         firstFreeblock = 120,
         cellCount = 12,
         cellContentStart = 3500,
         fragmentedFreeBytes = 0,
         rightMostChild = SOME 0w42}
      val leafBytes = SqliteFormat.encodePageHeader leafHdr
      val intBytes = SqliteFormat.encodePageHeader intHdr
      val leafDec = SqliteFormat.decodePageHeader (leafBytes, 0)
      val intDec = SqliteFormat.decodePageHeader (intBytes, 0)

      (* Golden C SQLite 3.45.1 WAL header + frame0 + SHM hdr1 from real fixture *)
      val cWalHdrBytes = vecFromHex "377f0682002de2180000100000000000b6bb82e6cd35e6b5bb69bec92937cc3b"
      val cWalHdrOpt = SqliteFormat.decodeWalHeader cWalHdrBytes
      val cShmHdrBytes = vecFromHex "18e22d000000000002000000010000100300000002000000319a29b05fe578f8b6bb82e6cd35e6b5dedc66c5551eb377"
      val cShmHdrOpt = SqliteFormat.decodeWalIndexHeader (cShmHdrBytes, 0)

      val jHdr : SqliteFormat.journal_header =
        {pageCount = 5,
         nonce = 0wx1fc45d57,
         initialDbPages = 0w2,
         sectorSize = 0w512,
         pageSize = 0w4096}
      val jBytes = SqliteFormat.encodeJournalHeader jHdr
      val zeroPage = Word8Vector.tabulate (4096, fn _ => 0w0)
      val ckZero = SqliteFormat.pageChecksum (zeroPage, 0wx1fc45d57)

      val wfHdr : SqliteFormat.wal_frame_header =
        {pageNo = 0w1,
         dbSizeAfterCommit = 0w2,
         salt1 = 0wxb6bb82e6,
         salt2 = 0wxcd35e6b5,
         checksum1 = 0wx313950c6,
         checksum2 = 0wx50c6e683}
      val wfBytes = SqliteFormat.encodeWalFrameHeader wfHdr
      val wfDec = SqliteFormat.decodeWalFrameHeader (wfBytes, 0)

      val wih : SqliteFormat.wal_index_header =
        {version = 0w3007000,
         isInit = true,
         bigEndCksum = false,
         pageSize = 65536,
         mxFrame = 0w7,
         nPage = 0w3,
         frameCksum1 = 0wx11223344,
         frameCksum2 = 0wx55667788,
         salt1 = 0wxAABBCCDD,
         salt2 = 0wx12345678,
         cksum1 = 0w0,
         cksum2 = 0w0}
      val wihBytes = SqliteFormat.encodeWalIndexHeader wih
      val wihDec = SqliteFormat.decodeWalIndexHeader (wihBytes, 0)
      val emptyWih : SqliteFormat.wal_index_header =
        {version = 0w3007000,
         isInit = true,
         bigEndCksum = false,
         pageSize = 0,
         mxFrame = 0w0,
         nPage = 0w0,
         frameCksum1 = 0w0,
         frameCksum2 = 0w0,
         salt1 = 0w0,
         salt2 = 0w0,
         cksum1 = 0w0,
         cksum2 = 0w0}
      val emptyWihBytes = SqliteFormat.encodeWalIndexHeader emptyWih
      val emptyWihDec = SqliteFormat.decodeWalIndexHeader (emptyWihBytes, 0)
    in
      check ("pageHeader leaf 65536->0 round-trip",
        Word8Vector.length leafBytes = 8
        andalso #kind leafDec = SqliteFormat.LeafTable
        andalso #cellCount leafDec = 3
        andalso #cellContentStart leafDec = 65536
        andalso #rightMostChild leafDec = NONE);
      raisesFormat ("encodePageHeader rejects cellCount > 65535", fn () =>
        SqliteFormat.encodePageHeader
          {kind = SqliteFormat.LeafTable, firstFreeblock = 0, cellCount = 70000,
           cellContentStart = 4096, fragmentedFreeBytes = 0, rightMostChild = NONE});
      check ("walIndexHeader empty init round-trip",
        case emptyWihDec of
          NONE => false
        | SOME d => #isInit d andalso #pageSize d = 0 andalso #mxFrame d = 0w0);
      check ("pageHeader interior round-trip",
        Word8Vector.length intBytes = 12
        andalso #kind intDec = SqliteFormat.InteriorIndex
        andalso #cellContentStart intDec = 3500
        andalso #rightMostChild intDec = SOME 0w42);
      check ("journalHeader round-trip",
        case SqliteFormat.decodeJournalHeader jBytes of
          NONE => false
        | SOME h => #pageCount h = 5 andalso #nonce h = 0wx1fc45d57 andalso #pageSize h = 0w4096);
      check ("pageChecksum zero page keeps nonce", ckZero = 0wx1fc45d57);
      check ("walFrameHeader round-trip",
        Word8Vector.length wfBytes = 24
        andalso #pageNo wfDec = 0w1
        andalso #dbSizeAfterCommit wfDec = 0w2
        andalso #checksum1 wfDec = 0wx313950c6
        andalso #checksum2 wfDec = 0wx50c6e683);
      check ("C SQLite WAL header golden check",
        case cWalHdrOpt of
          NONE => false
        | SOME wh =>
            #magic wh = SqliteFormat.walMagicLe
            andalso #formatVersion wh = 0w3007000
            andalso #pageSize wh = 0w4096
            andalso #salt1 wh = 0wxb6bb82e6
            andalso #salt2 wh = 0wxcd35e6b5
            andalso SqliteFormat.encodeWalHeader wh = cWalHdrBytes);
      check ("C SQLite SHM wal-index header golden check",
        case cShmHdrOpt of
          NONE => false
        | SOME sh =>
            #version sh = 0w3007000
            andalso #isInit sh
            andalso not (#bigEndCksum sh)
            andalso #pageSize sh = 4096
            andalso #mxFrame sh = 0w3
            andalso #nPage sh = 0w2
            andalso #salt1 sh = 0wxb6bb82e6
            andalso #salt2 sh = 0wxcd35e6b5);
      check ("walIndexHeader 65536 round-trip",
        case wihDec of
          NONE => false
        | SOME d => #pageSize d = 65536 andalso #mxFrame d = 0w7 andalso #salt1 d = 0wxAABBCCDD)
    end

  val tests =
    Test.describe "sqlite-format"
      [Test.it "values-and-predicates" testValuesAndPredicates,
       Test.it "collations" testCollations,
       Test.it "total-ordering" testOrdering,
       Test.it "affinities-and-casts" testAffinitiesAndCasts,
       Test.it "arithmetic-and-bitwise" testArithmeticAndBitwise,
       Test.it "db-header" testDbHeader,
       Test.it "varints" testVarints,
       Test.it "records" testRecords,
       Test.it "page-journal-wal-shm" testPageJournalWalShm]
end

structure SqliteFormatMain = Main (struct val name = "sqlite-format" val tests = SqliteFormatTest.tests end)
val () = SqliteFormatMain.main ()
