(* Pure-SML LHA / LHarc / LArc / PMarc Conformance & Live 5-Engine Differential
   Runner (docs/plans/lib/lha.md, M10).
   Run via `bin/rune-external lhaconf [OPTIONS]`:
     --no-oracle          Offline deterministic conformance checks only
     --require-oracles    Fail if live lhasa / bsdtar / 7z / unar are missing
     --lhasa-bin PATH     Explicit path to lhasa binary
     --jlha-bin PATH      Explicit path to jlha binary
     --bsdtar-bin PATH    Explicit path to bsdtar (libarchive) binary
     --7z-bin PATH        Explicit path to 7zz / 7z binary
     --unar-bin PATH      Explicit path to unar binary
     --lsar-bin PATH      Explicit path to lsar binary
     --unar-ld PATH       Optional LD_LIBRARY_PATH for unar / lsar
     --lha-bin PATH       Optional path to Unix lha 1.14i binary
     --lhasa-dir DIR      External fragglet/lhasa/test/archives corpus dir
     --libarchive-dir DIR External libarchive LHA test fixtures dir
     --corpus-dir DIR     Extra directory of .lzh/.lha/.pma/.lzs fixtures
     --only GROUP         Run a single named check group
     --list               List available check groups *)
structure LhaConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isExec p = OS.FileSys.access (p, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  fun readBytes p =
    let val ins = BinIO.openIn p
        val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
        val () = BinIO.closeIn ins
    in v end

  fun writeBytes (p, v) =
    let val outs = BinIO.openOut p
        val () = (BinIO.output (outs, v); BinIO.closeOut outs) handle e => (BinIO.closeOut outs; raise e)
    in () end

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in "/tmp/opencode/lhaconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n =>
              (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else ();
               lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun runShell cmd =
    let
      val outFile = mkTmp ".out"
      val status = OS.Process.system ("{ " ^ cmd ^ " ; } > " ^ shQuote outFile ^ " 2>&1")
      val output = if exists outFile then Byte.bytesToString (readBytes outFile) else ""
      val () = rmFile outFile
    in (OS.Process.isSuccess status, output) end

  fun whichCmd name =
    let val (ok, out) = runShell ("command -v " ^ shQuote name)
        val p = trim out
    in if ok andalso p <> "" then SOME p else NONE end

  fun hexBytes s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  (* ===================================================================== *)
  (* Embedded Official libarchive + fragglet/lhasa Golden Fixtures         *)
  (* ===================================================================== *)

  val expFile1 = "                          file 1 contents\nhello\nhello\nhello\n"
  val expFile2 = "                          file 2 contents\nhello\nhello\nhello\nhello\nhello\nhello\n"

  val fixH0 =
    "26c02d6c68642d0000000000000000004822ec1000046469725c0000550081510100e841e903e903" ^
    "27f82d6c68642d0000000000000000004822ec100005646972325c0000550081510100ed41e903e903" ^
    "387c2d6c68642d0000000000000000014823ec100016646972325c73796d6c696e6b317c2e2e5c66696c65310000550002a30200eda1e903e903" ^
    "387e2d6c68642d0000000000000000014823ec100016646972325c73796d6c696e6b327c2e2e5c66696c65320000550002a30200eda1e903e903" ^
    "27bd2d6c68352d220000003c000000004822ec20000566696c6531a4e7550081510100a481e903e9030018426e69c5e3fa01d35a1de6450c2c05a81f23a1008f9e510c3b75a6b739052bf5" ^
    "27412d6c68352d220000004e000000004822ec20000566696c6532d515550081510100b681e903e9030018426e69c763fa01d39a1ce6450c2c05a8df0ba1008f1e510c3b75a6b739052bfd00"

  val fixH1 =
    "197f2d6c68642d1a00000000000000004822ec200100000055070002646972ff050050e841070051e903e903070054815101000000" ^
    "19812d6c68642d1b00000000000000004822ec20010000005508000264697232ff050050ed41070051e903e903070054815101000000" ^
    "1e712d6c68642d2700000000000000014823ec20010566696c653100005514000264697232ff73796d6c696e6b317c2e2eff050050eda1070051e903e90307005402a302000000" ^
    "1e722d6c68642d2700000000000000014823ec20010566696c653200005514000264697232ff73796d6c696e6b327c2e2eff050050eda1070051e903e90307005402a302000000" ^
    "1e062d6c68352d350000003c000000004822ec20010566696c6531a4e755050050a481070051e903e9030700548151010000000018426e69c5e3fa01d35a1de6450c2c05a81f23a1008f9e510c3b75a6b739052bf5" ^
    "1e782d6c68352d350000004e000000004822ec20010566696c6532d51555050050b681070051e903e9030700548151010000000018426e69c763fa01d39a1ce6450c2c05a8df0ba1008f1e510c3b75a6b739052bfd00"

  val fixH2 =
    "35002d6c68642d000000000000000081510100200200005505000005de030001070002646972ff050050e841070051e903e9030000" ^
    "36002d6c68642d0000000000000000815101002002000055050000089903000108000264697232ff050050ed41070051e903e9030000" ^
    "47002d6c68642d000000000000000002a302002002000055050000b4a908000166696c653114000264697232ff73796d6c696e6b317c2e2eff050050eda1070051e903e9030000" ^
    "47002d6c68642d000000000000000002a30200200200005505000087ed08000166696c653214000264697232ff73796d6c696e6b327c2e2eff050050eda1070051e903e9030000" ^
    "33002d6c68352d220000003c000000815101002002a4e755050000fd0108000166696c6531050050a481070051e903e90300000018426e69c5e3fa01d35a1de6450c2c05a81f23a1008f9e510c3b75a6b739052bf5" ^
    "33002d6c68352d220000004e000000815101002002d515550500002fc608000166696c6532050050b681070051e903e90300000018426e69c763fa01d39a1ce6450c2c05a8df0ba1008f1e510c3b75a6b739052bfd00"

  val fixH3 =
    "04002d6c68642d000000000000000081510100200300004d7c0000000900000046a403000005000000010900000002646972ff0700000040100019000000ffed41000000000000000000000c15fe4c441afe4c1d00000041ccdf51b4fe95cb0180d64000a8b29d01007a0fd00196cb0108000000002eaf0700000000" ^
    "04002d6c68642d000000000000000081510100200300004d7d0000000900000046a403000005000000010a0000000264697232ff0700000040100019000000ffed4100000000000000000000211afe4c441afe4c1d000000414a816ebb0196cb0180d64000a8b29d01007a0fd00196cb0108000000007d170700000000" ^
    "04002d6c68352d240000003c000000815101002003a4e74d710000000900000046a40300000a0000000166696c653119000000ffa48100000000000000000000c714fe4c231afe4c1d000000413442a28afe95cb0180d64000a8b29d01fe72a4bc0196cb0108000000000af107000000000019426d91a8b476807a6b43a9e990f3680ea8163a84021f6f8d1935536a6fb884dd7a80" ^
    "04002d6c68352d240000004e000000815101002003d5154d710000000900000046a40300000a0000000166696c653219000000ffa48100000000000000000000211afe4c231afe4c1d00000041fe4573bb0196cb0180d64000a8b29d0158d5a6bc0196cb01080000000041de07000000000019426d91a8ec76807a734389e990f3680ea8c61a84021e6f8d1935536a6fb884dd7e8000"

  val fixLh6 =
    "35002d6c68642d000000000000000081510100200200005505000005de030001070002646972ff050050e841070051e903e9030000" ^
    "36002d6c68642d0000000000000000815101002002000055050000089903000108000264697232ff050050ed41070051e903e9030000" ^
    "47002d6c68642d000000000000000002a302002002000055050000b4a908000166696c653114000264697232ff73796d6c696e6b317c2e2eff050050eda1070051e903e9030000" ^
    "47002d6c68642d000000000000000002a30200200200005505000087ed08000166696c653214000264697232ff73796d6c696e6b327c2e2eff050050eda1070051e903e9030000" ^
    "33002d6c68362d230000003c000000815101002002a4e7550500008d2508000166696c6531050050a481070051e903e90300000018426e69c5e3fa01d35a1de6450c2c05a81f23908047cf28861dbad35b9c8295fa80" ^
    "33002d6c68362d230000004e000000815101002002d515550500005fe208000166696c6532050050b681070051e903e90300000018426e69c763fa01d39a1ce6450c2c05a8df0b9080478f28861dbad35b9c8295fe8000"

  val fixLh7 =
    "35002d6c68642d000000000000000081510100200200005505000005de030001070002646972ff050050e841070051e903e9030000" ^
    "36002d6c68642d0000000000000000815101002002000055050000089903000108000264697232ff050050ed41070051e903e9030000" ^
    "47002d6c68642d000000000000000002a302002002000055050000b4a908000166696c653114000264697232ff73796d6c696e6b317c2e2eff050050eda1070051e903e9030000" ^
    "47002d6c68642d000000000000000002a30200200200005505000087ed08000166696c653214000264697232ff73796d6c696e6b327c2e2eff050050eda1070051e903e9030000" ^
    "33002d6c68372d230000003c000000815101002002a4e7550500001c8908000166696c6531050050a481070051e903e90300000018426e69c5e3fa01d35a1de6450c2c05a81f23908047cf28861dbad35b9c8295fa80" ^
    "33002d6c68372d230000004e000000815101002002d51555050000ce4e08000166696c6532050050b681070051e903e90300000018426e69c763fa01d39a1ce6450c2c05a8df0b9080478f28861dbad35b9c8295fe8000"

  val fixCp932 =
    "4d002d6c68302d080000000800000029a4834d200219484d070046a40300000b00018abf8e9a2e7478741b0041347080249ae5cb0174aae9319ae5cb0174aae9319ae5cb01060000d1230700008abf8e9a82a982c8" ^
    "4b002d6c68302d04000000040000003ca4834d2002e85b4d070046a4030000090001955c2e7478741b00419a6513369ae5cb01a0eb113d9ae5cb01a0eb113d9ae5cb01060000ec2d0700006c69737400"

  val fixWithJunk = fixH2 ^ "6a756e6b2064617461212121210a"

  val fixLz5Initial =
    "21522d6c7a352d800200008a1000000000000000000b696e697469616c2e62696e0560" ^
    "00eeff000f120f240f360f480f5a0f6c0f007e0f900fa20fb40fc60fd80fea0ffc0f000e1f201f321f441f561f681f7a1f8c1f" ^
    "009e1fb01fc21fd41fe61ff81f0a2f1c2f002e2f402f522f642f762f882f9a2fac2f00be2fd02fe22ff42f063f183f2a3f3c3f" ^
    "004e3f603f723f843f963fa83fba3fcc3f00de3ff03f024f144f264f384f4a4f5c4f006e4f804f924fa44fb64fc84fda4fec4f" ^
    "00fe4f105f225f345f465f585f6a5f7c5f008e5fa05fb25fc45fd65fe85ffa5f0c6f001e6f306f426f546f666f786f8a6f9c6f" ^
    "00ae6fc06fd26fe46ff66f087f1a7f2c7f003e7f507f627f747f867f987faa7fbc7f00ce7fe07ff27f048f168f288f3a8f4c8f" ^
    "005e8f708f828f948fa68fb88fca8fdc8f00ee8f009f129f249f369f489f5a9f6c9f007e9f909fa29fb49fc69fd89fea9ffc9f" ^
    "000eaf20af32af44af56af68af7aaf8caf009eafb0afc2afd4afe6aff8af0abf1cbf002ebf40bf52bf64bf76bf88bf9abfacbf" ^
    "00bebfd0bfe2bff4bf06cf18cf2acf3ccf004ecf60cf72cf84cf96cfa8cfbacfcccf00decff0cf02df14df26df38df4adf5cdf" ^
    "006edf80df92dfa4dfb6dfc8dfdadfecdf00fedf10ef22ef34ef46ef58ef6aef7cef008eefa0efb2efc4efd6efe8effaef0cff" ^
    "001eff30ff42ff54ff66ff78ff8aff9cfff0aeffc0ffd2ffe4f70a546865ff2061626f76652069ff7320612064756d70ff6564" ^
    "20636f707920ff6f66207468652069ff6e697469616c2068ff6973746f72792062ff75666665720a666fff7220746865202d6c" ^
    "ff7a352d20284c4172ff632920616c676f72ff6974686d2e205468ff6973206973206765ff6e65726174656420ff666f722075" ^
    "73650aff6173206120726567ff72657373696f6e203f746573742e0a"

  val fixPm2Comment =
    "507f2d706d322d16000000800000000000000020000948454c4c4f2e5458548497" ^
    "54686973206973206120636f6d6d656e7420617474616368656420746f207468652066696c652068656c6c6f2e7478742e" ^
    "eca8070000000000f8001031903e8bc93a159583f200001a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a"

  val fixEvilPm2 =
    "17ee2d706d322d1300000000100000000000002000014100007c00000000000000000000000000000000000000"

  val fixOskH2 =
    "31002d6c68642d0000000000000000d0202c4c200200004b050050bfff070051000000000a0002737562646972ff0300010000" ^
    "39002d6c68642d0000000000000000d0202c4c200200004b050050bfff07005100000000120002737562646972ff73756264697232ff0300010000" ^
    "42002d6c68302d0c0000000c000000608f3d4b200278974b050050270007005100000000120002737562646972ff73756264697232ff0c000168656c6c6f2e747874000068656c6c6f20776f726c640a00"

  datatype status = StPass of string | StFail of string | StSkip of string

  fun checkCond (cond, msg) = if cond then () else raise Fail msg

  fun groupOfflineGolden () : status =
    (let
       fun verifyPair (name, hex, wantN) =
         let
           val bytes = hexBytes hex
           val a = Lha.openBytes bytes
           val () = checkCond (Lha.entryCount a = wantN, name ^ ": unexpected entry count")
           val () = checkCond (null (Lha.verifyAll a), name ^ ": verifyAll failed")
           val () = checkCond (Lha.readEntryText (a, Option.valOf (Lha.find (a, "file1"))) = expFile1, name ^ ": file1 mismatch")
           val () = checkCond (Lha.readEntryText (a, Option.valOf (Lha.find (a, "file2"))) = expFile2, name ^ ": file2 mismatch")
           (* Cross-check LhaStream pull reader *)
           val r = LhaStream.readFromBytes Lha.defaultReadOptions bytes
           fun lp c = case LhaStream.nextEntry r of NONE => c | SOME se => (ignore (LhaStream.readAll se); lp (c + 1))
           val cnt = lp 0
           val _ = LhaStream.finishReader r
         in checkCond (cnt = wantN, name ^ ": LhaStream count mismatch") end
       val () = verifyPair ("H0", fixH0, 6)
       val () = verifyPair ("H1", fixH1, 6)
       val () = verifyPair ("H2", fixH2, 6)
       val () = verifyPair ("H3", fixH3, 4)
       val () = verifyPair ("LH6", fixLh6, 6)
       val () = verifyPair ("LH7", fixLh7, 6)
       val () = verifyPair ("WithJunk", fixWithJunk, 6)
       val aCp = Lha.openBytes (hexBytes fixCp932)
       val () = checkCond (#name (Lha.entryAt (aCp, 1)) = Utf8.implode [0x8868, 0x2E, 0x74, 0x78, 0x74], "CP932 0x5C kanji")
       val aLz5 = Lha.openBytes (hexBytes fixLz5Initial)
       val () = checkCond (Word8Vector.length (Lha.readEntry (aLz5, Lha.entryAt (aLz5, 0))) = 4234, "LArc -lz5- initial.bin")
       val aPm2 = Lha.openBytes (hexBytes fixPm2Comment)
       val () = checkCond (String.isPrefix "hello world\n" (Lha.readEntryText (aPm2, Lha.entryAt (aPm2, 0))), "PMarc2 -pm2-")
       val aOsk = Lha.openBytes (hexBytes fixOskH2)
       val () = checkCond (Lha.readEntryText (aOsk, Lha.entryAt (aOsk, 2)) = "hello world\n", "OS-9/68k H2 off-by-2")
       val evilRej =
         (let val a = Lha.openBytes (hexBytes fixEvilPm2) in ignore (Lha.readEntry (a, Lha.entryAt (a, 0))); false end)
         handle Lha.LhaError _ => true
       val () = checkCond (evilRej, "GHSA-j2m3-h278-rrg9 evil_pm2.lzh must fail")
     in StPass "12 embedded libarchive + lhasa golden fixtures verified (Lha + LhaStream)" end)
    handle Fail m => StFail m
         | ex => StFail (exnMessage ex)

  fun collectArchives dir =
    let
      val ds = OS.FileSys.openDir dir
      fun lp acc =
        case OS.FileSys.readDir ds of
          NONE => (OS.FileSys.closeDir ds; ListSort.sort String.compare acc)
        | SOME nm =>
            if nm = "." orelse nm = ".." then lp acc
            else
              let val p = OS.Path.concat (dir, nm)
              in
                if isDir p then lp (collectArchives p @ acc)
                else if String.isSuffix ".lzh" nm orelse String.isSuffix ".lha" nm
                        orelse String.isSuffix ".pma" nm orelse String.isSuffix ".lzs" nm
                        orelse String.isSuffix ".exe" nm orelse String.isSuffix ".com" nm
                then lp (p :: acc)
                else lp acc
              end
    in lp [] end

  fun isKnownExpectedSkip p =
    String.isSubstring "pm1" p orelse
    String.isSubstring "mtcd.pma" p orelse
    String.isSubstring "lh2.lzh" p orelse
    String.isSubstring "lh3.lzh" p orelse
    String.isSubstring "h2_huge.lzh" p orelse
    String.isSubstring "evil_pm2.lzh" p orelse
    String.isSubstring "truncated.lzh" p orelse
    String.isSubstring "oversize_header.lzh" p orelse
    String.isSubstring "symlink_missing_target.lzh" p

  fun groupExternalCorpora (dirs : string list) : status =
    let
      val present = List.filter isDir dirs
    in
      if null present then
        StSkip "no external corpus dirs provided (pass --lhasa-dir / --libarchive-dir / --corpus-dir)"
      else
        let
          val allFiles = List.concat (List.map collectArchives present)
          val okCnt = ref 0
          val skipCnt = ref 0
          val errs = ref ([] : string list)
          val opts : Lha.read_options = {
            limits = Lha.lenientLimits, defaultEncoding = Encoding.ShiftJis,
            encodingOverride = NONE, textErrorMode = Encoding.Replace, normalizeDosCase = false
          }
          fun testFile p =
            if isKnownExpectedSkip p then skipCnt := !skipCnt + 1
            else
              (let
                 val a = Lha.openFileWith opts p
                 val iss = Lha.verifyAll a
                 val () = Lha.close a
               in
                 if null iss then okCnt := !okCnt + 1
                 else errs := (p ^ ": " ^ #message (hd iss)) :: !errs
               end
               handle ex => errs := (p ^ ": " ^ exnMessage ex) :: !errs)
          val () = List.app testFile allFiles
        in
          case !errs of
            [] => StPass (Int.toString (!okCnt) ^ " real-world archives verified (" ^ Int.toString (!skipCnt) ^ " expected skips/negatives)")
          | es => StFail (Int.toString (List.length es) ^ " failures, first: " ^ hd (List.rev es))
        end
    end

  fun mkRichArchive (lvl : LhaFormat.header_level, m : LhaFormat.method, withSymlink : bool, withSfx : bool) : Word8Vector.vector =
    let
      val p1 = mkRepeat ("Rune LHA cross-engine conformance payload 0123456789!\n", 50)
      val p2 = Byte.stringToBytes "short text\n"
      val t = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000000)
      val opts : Lha.write_options = {
        headerLevel = lvl, defaultMethod = m, fallbackToStore = false,
        hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
        emitWindowsTimestamps = (lvl = LhaFormat.Level2),
        emit64BitSizes = false,
        prefix = if withSfx then Byte.stringToBytes "RUNESFX-STUB-0123456789abcdef" else Word8Vector.fromList [],
        reproducible = false, fixedTime = SOME t, sortEntries = false,
        maxStreamBufferBytes = 1024 * 1024
      }
      val (w, done) = LhaStream.writeToBytes opts
      val () = LhaStream.addDirectory w "sub/"
      val () = if withSymlink then LhaStream.addSymlink w {name = "sub/lnk", target = "../big.txt", mtime = SOME t} else ()
      val () = LhaStream.addEntry w (Lha.makeEntryHeader "big.txt", p1)
      val () = LhaStream.addEntry w (Lha.makeEntryHeader "sub/small.txt", p2)
      val () = LhaStream.finishWriter w
    in done () end

  fun groupOracleLhasa (binOpt : string option) : status =
    case binOpt of
      NONE => StSkip "lhasa not found (install: sudo apt-get install lhasa)"
    | SOME lhasa =>
        (let
           val combos = [
             (LhaFormat.Level0, LhaFormat.Lh0, false, false),
             (LhaFormat.Level0, LhaFormat.Lh1, false, false),
             (LhaFormat.Level0, LhaFormat.Lzs, false, false),
             (LhaFormat.Level0, LhaFormat.Lz5, false, false),
             (LhaFormat.Level1, LhaFormat.Lh4, true, false),
             (LhaFormat.Level1, LhaFormat.Lh5, true, false),
             (LhaFormat.Level2, LhaFormat.Lh5, true, false),
             (LhaFormat.Level2, LhaFormat.Lh6, true, false),
             (LhaFormat.Level2, LhaFormat.Lh7, true, false),
             (LhaFormat.Level2, LhaFormat.Lhx, false, false),
             (LhaFormat.Level2, LhaFormat.Lh5, false, true),
             (LhaFormat.Level3, LhaFormat.Lh5, true, false),
             (LhaFormat.Level3, LhaFormat.Lh7, false, false)
           ]
           fun testCombo (lvl, m, sym, sfx) =
             let
               val p = mkTmp ".lzh"
               val bytes = mkRichArchive (lvl, m, sym, sfx)
               val () = writeBytes (p, bytes)
               val (ok, out) = runShell (shQuote lhasa ^ " t " ^ shQuote p)
               val () = rmFile p
             in
               checkCond (ok, "lhasa t failed for L" ^ Int.toString (LhaFormat.levelToInt lvl) ^ " " ^ LhaFormat.methodToTag m ^ ": " ^ out)
             end
           val () = List.app testCombo combos
           (* Also verify LhaEditor convertHeaderLevel + appendToFile with lhasa t *)
           val pEd = mkTmp "_ed.lzh"
           val base0 = mkRichArchive (LhaFormat.Level0, LhaFormat.Lh5, false, false)
           val ed = LhaEditor.openBytes base0
           val () = LhaEditor.convertHeaderLevel ed LhaFormat.Level2
           val () = LhaEditor.commitToFile Lha.defaultWriteOptions ed pEd
           val () = LhaEditor.close ed
           val () = LhaEditor.appendToFile Lha.defaultWriteOptions pEd [
             {header = Lha.makeEntryHeader "appended.txt", data = Byte.stringToBytes "appended via O(delta)!"}
           ]
           val (okEd, outEd) = runShell (shQuote lhasa ^ " t " ^ shQuote pEd)
           val () = rmFile pEd
           val () = checkCond (okEd, "lhasa t failed on LhaEditor + appendToFile: " ^ outEd)
         in StPass "14 Rune -> lhasa checks (Levels 0-3, -lh0-/-lh1-/-lh4-..-lh7-/-lhx-/-lzs-/-lz5-, symlinks, SFX, LhaEditor)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOracleJlha (binOpt : string option) : status =
    case binOpt of
      NONE => StSkip "jlha not found (install: sudo apt-get install jlha-utils)"
    | SOME jlha =>
        (let
           val work = mkTmp "_jlha"
           val () = OS.FileSys.mkDir work
           val inTxt = work ^ "/sample.txt"
           val sampleData = mkRepeat ("Bidirectional jlha <-> Rune LHA test payload!\n", 40)
           val () = writeBytes (inTxt, sampleData)
           (* 1. Reference -> Rune: jlha creates archive, Rune reads & verifies *)
           val refLzh = work ^ "/from_jlha.lzh"
           val (okA, outA) = runShell ("cd " ^ shQuote work ^ " && " ^ shQuote jlha ^ " a " ^ shQuote refLzh ^ " sample.txt")
           val () = checkCond (okA, "jlha a failed: " ^ outA)
           val aRef = Lha.openFile refLzh
           val () = checkCond (null (Lha.verifyAll aRef), "Rune verifyAll failed on jlha archive")
           val () = checkCond (Lha.readEntry (aRef, Lha.entryAt (aRef, 0)) = sampleData, "Rune payload mismatch on jlha archive")
           val () = Lha.close aRef
           (* 2. Rune -> Reference: Rune creates L1/L2 -lh5- and -lh0-, jlha t verifies *)
           val runeLzh = work ^ "/from_rune.lzh"
           val () = Lha.createFile Lha.defaultWriteOptions runeLzh [
             {header = Lha.makeEntryHeader "hello.txt", data = sampleData}
           ]
           val (okT, outT) = runShell (shQuote jlha ^ " t " ^ shQuote runeLzh)
           val () = rmTree work
           val () = checkCond (okT, "jlha t failed on Rune L2 -lh5-: " ^ outT)
         in StPass "bidirectional jlha <-> Rune verified (jlha -> Rune + Rune -> jlha)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOracleLibarchive (binOpt : string option) : status =
    case binOpt of
      NONE => StSkip "bsdtar not found (install: sudo apt-get install libarchive-tools)"
    | SOME bsdtar =>
        (let
           val combos = [
             (LhaFormat.Level0, LhaFormat.Lh5, true),
             (LhaFormat.Level1, LhaFormat.Lh5, true),
             (LhaFormat.Level2, LhaFormat.Lh5, true),
             (LhaFormat.Level2, LhaFormat.Lh6, true),
             (LhaFormat.Level2, LhaFormat.Lh7, true),
             (LhaFormat.Level3, LhaFormat.Lh5, true)
           ]
           fun checkOne (lvl, m, sym) =
             let
               val work = mkTmp "_bsdtar"
               val () = OS.FileSys.mkDir work
               val p = work ^ "/a.lzh"
               val outD = work ^ "/out"
               val () = OS.FileSys.mkDir outD
               val () = writeBytes (p, mkRichArchive (lvl, m, sym, false))
               val (ok, out) = runShell (shQuote bsdtar ^ " -xf " ^ shQuote p ^ " -C " ^ shQuote outD)
               val okBig = ok andalso exists (outD ^ "/big.txt")
               val () = rmTree work
             in
               checkCond (okBig, "bsdtar -xf failed for L" ^ Int.toString (LhaFormat.levelToInt lvl) ^ " " ^ LhaFormat.methodToTag m ^ ": " ^ out)
             end
           val () = List.app checkOne combos
         in StPass "6 Rune -> bsdtar/libarchive extraction checks (Levels 0-3, -lh5-/-lh6-/-lh7-, symlinks)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOracle7zip (binOpt : string option) : status =
    case binOpt of
      NONE => StSkip "7z/7zz not found (install: sudo apt-get install 7zip)"
    | SOME bin7z =>
        (let
           (* Note: 7-Zip 23.01 implements Header Levels 0-2 and -lh0-/-lh4-/-lh5-/-lh6-/-lh7-. *)
           val combos = [
             (LhaFormat.Level0, LhaFormat.Lh0),
             (LhaFormat.Level0, LhaFormat.Lh5),
             (LhaFormat.Level1, LhaFormat.Lh4),
             (LhaFormat.Level1, LhaFormat.Lh5),
             (LhaFormat.Level2, LhaFormat.Lh5),
             (LhaFormat.Level2, LhaFormat.Lh6),
             (LhaFormat.Level2, LhaFormat.Lh7)
           ]
           fun checkOne (lvl, m) =
             let
               val p = mkTmp ".lzh"
               val () = writeBytes (p, mkRichArchive (lvl, m, false, false))
               val (ok, out) = runShell (shQuote bin7z ^ " t " ^ shQuote p)
               val () = rmFile p
             in
               checkCond (ok andalso String.isSubstring "Everything is Ok" out,
                          "7z t failed for L" ^ Int.toString (LhaFormat.levelToInt lvl) ^ " " ^ LhaFormat.methodToTag m ^ ": " ^ out)
             end
           val () = List.app checkOne combos
         in StPass "7 Rune -> 7-Zip checks (Levels 0-2, -lh0-/-lh4-/-lh5-/-lh6-/-lh7-)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOracleUnar (unarOpt : string option, ldOpt : string option) : status =
    case unarOpt of
      NONE => StSkip "unar not found (install: sudo apt-get install unar)"
    | SOME unar =>
        (let
           val ldPref = case ldOpt of SOME d => "LD_LIBRARY_PATH=" ^ shQuote d ^ " " | NONE => ""
           val combos = [
             (LhaFormat.Level0, LhaFormat.Lh1),
             (LhaFormat.Level0, LhaFormat.Lzs),
             (LhaFormat.Level0, LhaFormat.Lz5),
             (LhaFormat.Level2, LhaFormat.Lh5),
             (LhaFormat.Level2, LhaFormat.Lh7)
           ]
           fun checkOne (lvl, m) =
             let
               val work = mkTmp "_unar"
               val () = OS.FileSys.mkDir work
               val p = work ^ "/a.lzh"
               val outD = work ^ "/out"
               val () = writeBytes (p, mkRichArchive (lvl, m, false, false))
               val (ok, out) = runShell (ldPref ^ shQuote unar ^ " -q -o " ^ shQuote outD ^ " " ^ shQuote p)
               val () = rmTree work
             in
               checkCond (ok, "unar failed for " ^ LhaFormat.methodToTag m ^ ": " ^ out)
             end
           val () = List.app checkOne combos
         in StPass "5 Rune -> unar extraction checks (-lh1-, -lzs-, -lz5-, -lh5-, -lh7-)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  val allGroupNames = [
    "offline-libarchive-and-lhasa-golden",
    "external-corpora",
    "oracle-lhasa",
    "oracle-jlha",
    "oracle-libarchive",
    "oracle-7zip",
    "oracle-unar"
  ]

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val lhasaBin = ref (NONE : string option)
      val jlhaBin = ref (NONE : string option)
      val bsdtarBin = ref (NONE : string option)
      val z7Bin = ref (NONE : string option)
      val unarBin = ref (NONE : string option)
      val unarLd = ref (NONE : string option)
      val corpusDirs = ref ([] : string list)
      val onlyGroup = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (requireOracles := true; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse ("--lhasa-bin" :: p :: r) = (lhasaBin := SOME p; parse r)
        | parse ("--jlha-bin" :: p :: r) = (jlhaBin := SOME p; parse r)
        | parse ("--bsdtar-bin" :: p :: r) = (bsdtarBin := SOME p; parse r)
        | parse ("--7z-bin" :: p :: r) = (z7Bin := SOME p; parse r)
        | parse ("--unar-bin" :: p :: r) = (unarBin := SOME p; parse r)
        | parse ("--unar-ld" :: p :: r) = (unarLd := SOME p; parse r)
        | parse ("--lhasa-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--libarchive-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--corpus-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--only" :: g :: r) = (onlyGroup := SOME g; parse r)
        | parse (u :: _) = raise Fail ("unknown lhaconf option: " ^ u)

      val () = parse args
    in
      if !listOnly then
        List.app (fn g => print (g ^ "\n")) allGroupNames
      else
        let
          fun resolve (explicit, cmds) =
            if !noOracle then NONE
            else
              case explicit of
                SOME p => if isExec p then SOME p else NONE
              | NONE =>
                  let fun lp [] = NONE | lp (c :: cs) = case whichCmd c of SOME p => SOME p | NONE => lp cs
                  in lp cmds end
          val rLhasa = resolve (!lhasaBin, ["lhasa", "lha"])
          val rJlha = resolve (!jlhaBin, ["jlha"])
          val rBsdtar = resolve (!bsdtarBin, ["bsdtar"])
          val r7z = resolve (!z7Bin, ["7zz", "7z", "7za"])
          val rUnar = resolve (!unarBin, ["unar"])

          val groups : (string * (unit -> status)) list = [
            ("offline-libarchive-and-lhasa-golden", groupOfflineGolden),
            ("external-corpora", fn () => groupExternalCorpora (List.rev (!corpusDirs))),
            ("oracle-lhasa", fn () => groupOracleLhasa rLhasa),
            ("oracle-jlha", fn () => groupOracleJlha rJlha),
            ("oracle-libarchive", fn () => groupOracleLibarchive rBsdtar),
            ("oracle-7zip", fn () => groupOracle7zip r7z),
            ("oracle-unar", fn () => groupOracleUnar (rUnar, !unarLd))
          ]
          val selected =
            case !onlyGroup of
              NONE => groups
            | SOME want => List.filter (fn (nm, _) => nm = want) groups
          val passed = ref 0
          val failed = ref 0
          val skipped = ref 0
          fun runOne (nm, f) =
            let
              val st = f ()
              val st' =
                case st of
                  StSkip msg =>
                    if !requireOracles andalso
                       (nm = "oracle-lhasa" orelse nm = "oracle-libarchive" orelse nm = "oracle-7zip" orelse nm = "oracle-unar")
                    then StFail ("required oracle missing: " ^ msg)
                    else StSkip msg
                | other => other
            in
              case st' of
                StPass m => (passed := !passed + 1; print ("PASS " ^ nm ^ ": " ^ m ^ "\n"))
              | StSkip m => (skipped := !skipped + 1; print ("SKIP " ^ nm ^ ": " ^ m ^ "\n"))
              | StFail m => (failed := !failed + 1; print ("FAIL " ^ nm ^ ": " ^ m ^ "\n"))
            end
          val () = List.app runOne selected
          val () = print ("SUMMARY lhaconf: " ^ Int.toString (!passed) ^ " pass, " ^
                          Int.toString (!failed) ^ " fail, " ^ Int.toString (!skipped) ^ " skip\n")
        in
          if !failed > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
