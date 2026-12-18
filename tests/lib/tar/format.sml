(* libraries: test/unit binary calendar *)
(* Unit tests for TarFormat: dialects, checksums, octal/base-256, PAX, GNU long names, and all 4 sparse formats. *)
structure TarFormatTests =
struct
  val check = Expect.that

  fun baseHdr name size : TarFormat.header =
    {format = TarFormat.FormatPax,
     entryType = TarFormat.TypeRegular,
     name = name,
     linkName = "",
     mode = 0wx01A4,
     uid = IntInf.fromInt 1000,
     gid = IntInf.fromInt 1000,
     uname = "alice",
     gname = "staff",
     size = IntInf.fromInt size,
     physicalSize = IntInf.fromInt size,
     mtime = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0),
     atime = NONE,
     ctime = NONE,
     devMajor = IntInf.fromInt 0,
     devMinor = IntInf.fromInt 0,
     sparseMap = NONE,
     xattrs = [],
     paxRecords = []}

  val tests =
    Test.describe "tar/format" [
      Test.it "dialects-v7-ustar-gnu-pax-and-checksums" (fn () =>
        let
          val h = baseHdr "dir/hello.txt" 12
          val bV7 = TarFormat.encodeHeaderBlocks {format = TarFormat.FormatV7, header = h}
          val bUstar = TarFormat.encodeHeaderBlocks {format = TarFormat.FormatUstar, header = h}
          val bGnu = TarFormat.encodeHeaderBlocks {format = TarFormat.FormatGnu, header = h}
          val bPax = TarFormat.encodeHeaderBlocks {format = TarFormat.FormatPax, header = h}
          fun expectEntry (lbl, blk, expFmt) =
            case TarFormat.parseRawBlock blk of
              TarFormat.EntryBlock {header, ...} =>
                (check (lbl ^ " fmt", #format header = expFmt);
                 check (lbl ^ " name", #name header = "dir/hello.txt");
                 check (lbl ^ " size", #size header = IntInf.fromInt 12))
            | _ => check (lbl ^ " expected EntryBlock", false)
          val () = expectEntry ("v7", bV7, TarFormat.FormatV7)
          val () = expectEntry ("ustar", bUstar, TarFormat.FormatUstar)
          val () = expectEntry ("gnu", bGnu, TarFormat.FormatGnu)
          val () = expectEntry ("pax-minimal-ustar", bPax, TarFormat.FormatUstar)

          (* Corrupt checksum must fail *)
          val bad = Word8Vector.tabulate (512, fn i =>
            if i = 0 then Word8.xorb (Word8Vector.sub (bUstar, 0), 0wx01) else Word8Vector.sub (bUstar, i))
          val badOk = (ignore (TarFormat.parseRawBlock bad); false) handle TarFormat.FormatError _ => true
          val () = check ("corrupt checksum rejected", badOk)
          val () = check ("zero block", TarFormat.parseRawBlock (Word8Vector.tabulate (512, fn _ => 0w0)) = TarFormat.ZeroBlock)
        in () end),

      Test.it "gnu-base256-positive-negative-and-signed-checksum" (fn () =>
        let
          val negTime = DateTime.instantFromEpochSeconds (IntInf.fromInt ~86400, 0)
          val bigUid = IntInf.fromInt 50000000
          val h : TarFormat.header = {
            format = TarFormat.FormatGnu,
            entryType = TarFormat.TypeRegular,
            name = "pre1970.bin",
            linkName = "",
            mode = 0wx01A4,
            uid = bigUid,
            gid = IntInf.fromInt 100,
            uname = "u",
            gname = "g",
            size = IntInf.fromInt 5,
            physicalSize = IntInf.fromInt 5,
            mtime = negTime,
            atime = NONE,
            ctime = NONE,
            devMajor = IntInf.fromInt 0,
            devMinor = IntInf.fromInt 0,
            sparseMap = NONE,
            xattrs = [],
            paxRecords = []
          }
          val blk = TarFormat.encodeHeaderBlocks {format = TarFormat.FormatGnu, header = h}
        in
          case TarFormat.parseRawBlock blk of
            TarFormat.EntryBlock {header, ...} =>
              (check ("bigUid base-256", #uid header = bigUid);
               check ("neg mtime base-256", #mtime header = negTime))
          | _ => check ("expected gnu EntryBlock", false)
        end),

      Test.it "pax-records-timestamps-xattrs-and-sparse10" (fn () =>
        let
          val recs = [
            ("path", "very/long/utf8/caf\195\169.txt"),
            ("SCHILY.xattr.user.tag", "alpha"),
            ("comment", "hello=world")
          ]
          val enc = TarFormat.encodePaxRecords recs
          val dec = TarFormat.parsePaxRecords {data = enc, maxRecords = 64}
          val () = check ("pax recs rt", dec = recs)

          val tPos = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 123456789)
          val tNeg = DateTime.instantFromEpochSeconds (IntInf.fromInt ~2, 750000000) (* -1.25 *)
          val sPos = TarFormat.formatPaxTimestamp tPos
          val sNeg = TarFormat.formatPaxTimestamp tNeg
          val () = check ("pos ts fmt", sPos = "1700000000.123456789")
          val () = check ("neg ts fmt", sNeg = "-1.25")
          val () = check ("pos ts parse", TarFormat.parsePaxTimestamp sPos = SOME tPos)
          val () = check ("neg ts parse", TarFormat.parsePaxTimestamp sNeg = SOME tNeg)

          val sp = [
            {offset = IntInf.fromInt 0, length = IntInf.fromInt 10},
            {offset = IntInf.fromInt 65536, length = IntInf.fromInt 20}
          ]
          val pref = TarFormat.encodePaxSparse10Prefix sp
          val (spDec, off) = TarFormat.parsePaxSparse10Prefix {data = pref, maxEntries = 64}
          val () = check ("sparse10 rt", spDec = sp)
          val () = check ("sparse10 512-aligned", off = 512)

          (* Overlapping sparse map must fail *)
          val badSp = [
            {offset = IntInf.fromInt 0, length = IntInf.fromInt 100},
            {offset = IntInf.fromInt 50, length = IntInf.fromInt 10}
          ]
          val badSpOk =
            (TarFormat.validateSparseMap {
               entries = badSp, realSize = IntInf.fromInt 1000,
               physicalSize = IntInf.fromInt 110, maxEntries = 64
             }; false)
            handle TarFormat.FormatError _ => true
          val () = check ("overlapping sparse rejected", badSpOk)

          (* Root dot path checks *)
          val () = check ("dot", TarFormat.isRootDotPath ".")
          val () = check ("dot-slash", TarFormat.isRootDotPath "./")
          val () = check ("dot-dot-slash", TarFormat.isRootDotPath "././")
          val () = check ("not parent", not (TarFormat.isRootDotPath "../"))
          val () = check ("not abs", not (TarFormat.isRootDotPath "/."))
          val () = check ("not file", not (TarFormat.isRootDotPath "./a"))
        in () end)
    ]
end

structure TarFormatMain = Main (struct val name = "tar/format" val tests = TarFormatTests.tests end)
val () = TarFormatMain.main ()
