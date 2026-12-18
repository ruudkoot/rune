(* Pure-SML ARJ Conformance & Live Multi-Engine Differential Runner
   (docs/plans/lib/arj.md, M12).
   Run via `bin/rune-external arjconf [OPTIONS]`:
     --no-oracle          Offline deterministic conformance checks only
     --require-oracles    Fail if live arj / 7z / unar oracles are missing
     --arj-bin PATH       Explicit path to open-source arj binary
     --7z-bin PATH        Explicit path to 7zz / 7z binary
     --unar-bin PATH      Explicit path to unar binary
     --unar-ld PATH       Optional LD_LIBRARY_PATH for unar / lsar
     --commons-dir DIR    External Apache Commons Compress resources dir
     --deark-dir DIR      External Deark ARJ test corpus dir
     --corpus-dir DIR     Extra directory of .arj fixtures
     --only GROUP         Run a single named check group
     --list               List available check groups *)
structure ArjConf : sig val run : string list -> unit end =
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
    in
      "/tmp/opencode/arjconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
    end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun runShell cmd =
    let
      val outFile = mkTmp ".out"
      val status = OS.Process.system ("{ " ^ cmd ^ " ; } > " ^ shQuote outFile ^ " 2>&1")
      val output = if exists outFile then Byte.bytesToString (readBytes outFile) else ""
      val () = rmFile outFile
    in
      (OS.Process.isSuccess status, output)
    end

  fun whichCmd name =
    let val (ok, out) = runShell ("command -v " ^ shQuote name)
        val p = trim out
    in if ok andalso p <> "" then SOME p else NONE end

  fun decodeB64 s = Option.valOf (Base64.decodeWith Base64.standardLenient s)

  (* Embedded genuine Apache Commons Compress + open-source ARJ 3.10.22 golden fixtures *)
  val blaArjB64 =
    "YOorACILAQsQAAIAAHkHQwB5B0MAAAAAAAAAAAAAAAAAAAAAAABibGEuYXJqAAC8v0BTAABg6jkA" ^
    "LgsBCxAAAABavkY5HgAAAB4AAADu0ZsbAAAgAAAAAAAAANRwB0PUcAdDAAAAAHRlc3QxLnhtbAAA" ^
    "dftZBQAAPD94bWwgdmVyc2lvbj0iMS4wIj8+CjxlbXB0eS8+YOo5AC4LAQsQAAAAWr5GOR8AAAAf" ^
    "AAAAPVJ+dQAAIAAAAAAAAADUcAdD1HAHQwAAAAB0ZXN0Mi54bWwAAJgYMWcAADw/eG1sIHZlcnNp" ^
    "b249IjEuMCI/Pgo8ZW1wdHkvPgpg6gAA"

  val blaUnixArjB64 =
    "YOowACILAQIQAAIEaMVaUmjFWlIAAAAAAAAAAAAAAAAAAAAAAABibGEudW5peC5hcmoAANONOLMA" ^
    "AGDqOQAuCwECEAAAaDyI6kgeAAAAHgAAAO7RmxsAALQRAAAAAAAAL8VaUgTFWlIAAAAAdGVzdDEu" ^
    "eG1sAAC1FQ7WAAA8P3htbCB2ZXJzaW9uPSIxLjAiPz4KPGVtcHR5Lz5g6jkALgsBAhAAAGg8iOpI" ^
    "HwAAAB8AAAA9Un51AAC0EQAAAAAAAC/FWlIExVpSAAAAAHRlc3QyLnhtbAAAWPZmtAAAPD94bWwg" ^
    "dmVyc2lvbj0iMS4wIj8+CjxlbXB0eS8+CmDqAAA="

  val arjM0B64 =
    "YOoqACILAQIQAAJYaXsda2l7HWsAAAAAAAAAAAAAAAAAAAAAAABtMC5hcmoAAIsYO5EAAGDqOgAu" ^
    "CwECEAAAaWB7HWtJAAAASQAAAHsb0MIAAKQRAAAAAAAAYHsda2B7HWsAAAAAc2FtcGxlLnR4dAAA" ^
    "ngdsWwAASGVsbG8gQVJKIHdvcmxkISBIZWxsbyBBUkogd29ybGQhIDAxMjM0NTY3ODkgcmVwZWF0" ^
    "ZWQgcmVwZWF0ZWQgcmVwZWF0ZWQhCmDqAAA="

  val arjM4B64 =
    "YOoqACILAQIQAAJYaXsda2l7HWsAAAAAAAAAAAAAAAAAAAAAAABtNC5hcmoAAJg8dGUAAGDqOgAu" ^
    "CwECEAQAaWB7HWswAAAASQAAAHsb0MIAAKQRAAAAAAAAYHsda2B7HWsAAAAAc2FtcGxlLnR4dAAA" ^
    "XOdqDAAAJBlNhsN4gIJSJQgO5vORsMghEHgBAYDEZDMaDUbDccDkQHIynAymE6GUyeECBCCgYOo3" ^
    "AC4LAQIQBABpYHsda28BAAB4aQAAJob2WAAApBEAAAAAAABgex1rYHsdawAAAABiaWcudHh0AAAU" ^
    "pQHWAAAqGgyiA4nU0mM1iAxHI3nc3CAzG88CA1HU2nA5iA3nYynIQHSA8bDCejyIDIbzOLgV//hZ" ^
    "//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ" ^
    "//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ" ^
    "//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ" ^
    "//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ" ^
    "//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ" ^
    "//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ//hZ+KCwYOoAAA=="

  val arjGarbleB64 =
    "YOouACILAQIRAAIAaXsda2l7HWsAAAAAAAAAAAAAAAABAAAAAABnYXJibGUuYXJqAADi2RZTAABg" ^
    "6joALgsBAhEBAGlgex1rNwAAAEkAAAB7G9DCAACkEQAAAAAAAGB7HWtgex1rAAAAAHNhbXBsZS50" ^
    "eHQAAFb9CfcAANzmhq1/9Vq1DMR0OLWZ71biS2T1NCPaPNcG5uvOzq5lTbU0wz1b0OVIMli2Kohr" ^
    "nsBR+Ig+qxxg6gAA"

  val arjChapB64 =
    "YOosACILAQIQAAJdc3sda3N7HWsAAAAAAAAAAAAAAAAAAgAAAABjaGFwLmFyagAACMqjBAAAYOo6" ^
    "AC4LAQIQAQBzYHsdazcAAABJAAAAexvQwgAApBEBAQAAAABgex1rYHsdawAAAABzYW1wbGUudHh0" ^
    "AACNDXEUAAAAKEp2sSiGe8AfuuVpVyONLJa4O/j4FOELyCowABNyq4Fu+h7hlRw+hu+EeOZTpUMc" ^
    "nzRT8HbAYOopAB4LAQIAAQVzc3sdawAAAAAAAAAAAAAAAAAAAAABATw8PDAwMT4+PgAAQGum6wAA" ^
    "YOo3AC4LAQIQAQBzYHsda5sAAAB4aQAAJob2WAAApBECAgAAAABgex1rYHsdawAAAABiaWcudHh0" ^
    "AABgJWMRAAAAlVCQoFiP+x2gH+VaEWSpKqH11cDTi0ZtUHjgAAnjjfGtcrtItpPrvHSfcZ17eNon" ^
    "zfSN/zuvL78jnOFnBYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsW" ^
    "LFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWf7GDqKQAeCwEC" ^
    "AAEFc3N7HWsAAAAAAAAAAAAAAAAAAAAAAgI8PDwwMDI+Pj4AANCnZqcAAGDqAAA="

  val sampleText = "Hello ARJ world! Hello ARJ world! 0123456789 repeated repeated repeated!\n"
  val bigText = String.concat (List.tabulate (600, fn _ => "The quick brown fox jumps over the lazy dog.\n"))

  (* ---- Group 1: Embedded Apache Commons Compress & Reference Wire Corpus ---- *)

  fun checkOfflineGolden () =
    let
      val checks = ref 0
      val errs = ref ([] : string list)
      fun assertOk (name, cond) =
        (checks := !checks + 1;
         if cond then () else errs := name :: !errs)

      (* 1. bla.arj & bla.unix.arj *)
      val bla = decodeB64 blaArjB64
      val blaUnix = decodeB64 blaUnixArjB64
      val a1 = Arj.openBytes bla
      val () = assertOk ("bla.arj test1.xml",
        Byte.bytesToString (Arj.readEntry (a1, Arj.entryAt (a1, 0))) = "<?xml version=\"1.0\"?>\n<empty/>")
      val () = assertOk ("bla.arj test2.xml",
        Byte.bytesToString (Arj.readEntry (a1, Arj.entryAt (a1, 1))) = "<?xml version=\"1.0\"?>\n<empty/>\n")
      val () = Arj.close a1

      val a2 = Arj.openBytes blaUnix
      val () = assertOk ("bla.unix.arj test1.xml & mode 0664",
        Byte.bytesToString (Arj.readEntry (a2, Arj.entryAt (a2, 0))) = "<?xml version=\"1.0\"?>\n<empty/>"
        andalso (case #unixMode (Arj.entryAt (a2, 0)) of SOME m => Word32.andb (m, 0wx0FFF) = 0wx01B4 | NONE => false))
      val () = Arj.close a2

      (* 2. Genuine arj 3.10.22 m0 / m4 / garble / chap fixtures *)
      val am0 = Arj.openBytes (decodeB64 arjM0B64)
      val () = assertOk ("arj 3.10.22 m0.arj", Byte.bytesToString (Arj.readEntry (am0, Arj.entryAt (am0, 0))) = sampleText)
      val () = Arj.close am0

      val am4 = Arj.openBytes (decodeB64 arjM4B64)
      val () = assertOk ("arj 3.10.22 m4.arj sample+big",
        Byte.bytesToString (Arj.readEntry (am4, Arj.entryAt (am4, 0))) = sampleText andalso
        Byte.bytesToString (Arj.readEntry (am4, Arj.entryAt (am4, 1))) = bigText)
      val () = Arj.close am4

      val ag = Arj.openBytes (decodeB64 arjGarbleB64)
      val () = assertOk ("arj 3.10.22 garble.arj",
        Byte.bytesToString (Arj.readEntryWithPassword (ag, Arj.entryAt (ag, 0), "secret")) = sampleText)
      val () = Arj.close ag

      val ac = Arj.openBytes (decodeB64 arjChapB64)
      val () = assertOk ("arj 3.10.22 chap.arj 2 chapters",
        Arj.chapterCount ac = 2 andalso
        Byte.bytesToString (Arj.readEntry (ac, Arj.entryAt (ac, 0))) = sampleText andalso
        Byte.bytesToString (Arj.readEntry (ac, Arj.entryAt (ac, 1))) = bigText)
      val () = Arj.close ac

      (* 3. GOST-40 / GOST-256 / GOST-256-Long KATs *)
      val plain = Byte.stringToBytes "Hello ARJ GOST test 0123456789!"
      val () = assertOk ("GOST-40 KAT",
        Hex.encodeString (Byte.bytesToString (ArjCrypto.encryptBytes {mode = ArjFormat.Gost40, password = "secret", passwordModifier = 0wxA5, rawMtime = 0wx58210000} plain))
        = "c4f95e9011321732da4e4916aaa3789481765790083c6523554756589aff92")
      val () = assertOk ("GOST-256 KAT",
        Hex.encodeString (Byte.bytesToString (ArjCrypto.encryptBytes {mode = ArjFormat.Gost256, password = "secret", passwordModifier = 0wxA5, rawMtime = 0wx58210000} plain))
        = "588503db27c8b0c9dc90566370a483f32a76aa283dce8604ede578618de637")
      val () = assertOk ("GOST-256-Long KAT",
        Hex.encodeString (Byte.bytesToString (ArjCrypto.encryptBytes {mode = ArjFormat.Gost256Long, password = "0123456789abcdefghijklmnopqrstuvwxyzABCD", passwordModifier = 0wxA5, rawMtime = 0wx58210000} plain))
        = "41ab7db75f7321cd0e7712abe68ccd3a3dd96c951a564ab165d30bdd6e8689")

      (* 4. All 17 Apache Commons Compress truncation boundaries *)
      val cuts = [0, 2, 3, 4, 5, 0x26, 0x2F, 0x30, 0x33, 0x34, 0x35, 0x37, 0x38, 0x39, 0x67, 0x72, 0x95]
      val allTruncRejected =
        List.all (fn c =>
          (let val a = Arj.openBytes (Word8VectorSlice.vector (Word8VectorSlice.slice (bla, 0, SOME c)))
           in List.app (fn e => ignore (Arj.readEntry (a, e))) (Arj.entries a); Arj.close a; false end)
          handle Arj.ArjError _ => true) cuts
      val () = assertOk ("17 Commons Compress truncation boundaries", allTruncRejected)

      (* 5. ARJ-PROTECT 2-sector damage repair *)
      val base = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "big.txt", data = Byte.stringToBytes bigText}]
      val prot = ArjProtect.attachBytes {archiveBytes = base, factor = 1}
      val arr = Word8Array.tabulate (Word8Vector.length prot, fn i => Word8Vector.sub (prot, i))
      val () = Word8Array.update (arr, 40, Word8.xorb (Word8Array.sub (arr, 40), 0wxFF))
      val (rep, r) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = Word8Array.vector arr, externalXrj = NONE}
      val () = assertOk ("ARJ-PROTECT offline repair", #repaired r andalso Arj.entryCount (Arj.openBytes rep) = 1)
    in
      if null (!errs) then
        (true, Int.toString (!checks) ^ "/" ^ Int.toString (!checks) ^ " offline checks (Commons Compress bla/bla.unix + 17 truncations, arj 3.10.22 m0/m4/garble/chap, GOST-40/256/256L, ARJ-PROTECT)")
      else
        (false, "failed: " ^ String.concatWith ", " (List.rev (!errs)))
    end

  (* ---- Group 2: External Public Corpora ---- *)

  fun checkExternalCorpora dirs =
    let
      val existing = List.filter isDir dirs
    in
      if null existing then (true, "SKIP (no external --commons-dir / --deark-dir / --corpus-dir supplied)")
      else
        let
          val count = ref 0
          val errs = ref ([] : string list)
          fun scanDir d =
            let
              val ds = OS.FileSys.openDir d
              fun lp () =
                case OS.FileSys.readDir ds of
                  NONE => OS.FileSys.closeDir ds
                | SOME nm =>
                    (if String.isSuffix ".arj" nm orelse String.isSuffix ".ARJ" nm then
                       (count := !count + 1;
                        let val a = Arj.openFile (d ^ "/" ^ nm)
                        in
                          List.app (fn e => if #garbled (#flags e) then () else ignore (Arj.readEntry (a, e))) (Arj.entries a);
                          Arj.close a
                        end
                        handle Arj.ArjError {message, ...} => errs := (nm ^ ": " ^ message) :: !errs)
                     else ();
                     lp ())
            in lp () end
          val () = List.app scanDir existing
        in
          if null (!errs) then (true, Int.toString (!count) ^ " external .arj fixtures verified")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end
    end

  (* ---- Group 3: Live Bidirectional Open-Source arj 3.10.22 ---- *)

  fun checkOracleArj (arjBinOpt, requireOracles) =
    case arjBinOpt of
      NONE =>
        if requireOracles then (false, "missing required oracle: arj (install via `sudo apt-get install arj`)")
        else (true, "SKIP (arj not installed; install via `sudo apt-get install arj` or pass --arj-bin)")
    | SOME arjBin =>
        let
          val dir = mkTmp "_arj"
          val () = OS.FileSys.mkDir dir
          val samplePath = dir ^ "/sample.txt"
          val bigPath = dir ^ "/big.txt"
          val randPath = dir ^ "/rand20k.bin"
          val () = writeBytes (samplePath, Byte.stringToBytes sampleText)
          val () = writeBytes (bigPath, Byte.stringToBytes bigText)
          val rand20k = Word8Vector.tabulate (20000, fn i => Word8.fromInt (((i * 1103515 + 12345) div 16) mod 256))
          val () = writeBytes (randPath, rand20k)
          val checks = ref 0
          val errs = ref ([] : string list)
          fun checkCond (nm, ok, detail) =
            (checks := !checks + 1;
             if ok then () else errs := (nm ^ ": " ^ detail) :: !errs)

          (* Ref -> Rune: Methods 0..4, Garble, Chapters, Multi-volume, ARJ-PROTECT *)
          fun testRefMethod m =
            let
              val p = dir ^ "/ref_m" ^ Int.toString m ^ ".arj"
              val (ok, out) = runShell ("cd " ^ shQuote dir ^ " && " ^ shQuote arjBin ^ " a -y -m" ^ Int.toString m ^ " " ^ shQuote p ^ " sample.txt big.txt")
            in
              if not ok then checkCond ("ref->rune m" ^ Int.toString m, false, out)
              else
                let val a = Arj.openFile p
                    val g0 = Byte.bytesToString (Arj.readEntry (a, Option.valOf (Arj.find (a, "sample.txt"))))
                    val g1 = Byte.bytesToString (Arj.readEntry (a, Option.valOf (Arj.find (a, "big.txt"))))
                    val () = Arj.close a
                in checkCond ("ref->rune m" ^ Int.toString m, g0 = sampleText andalso g1 = bigText, "content mismatch") end
            end
          val () = List.app testRefMethod [0, 1, 2, 3, 4]

          (* Ref -> Rune Garble *)
          val refGarb = dir ^ "/ref_garb.arj"
          val (okG, outG) = runShell ("cd " ^ shQuote dir ^ " && " ^ shQuote arjBin ^ " a -y -m1 -gsecret " ^ shQuote refGarb ^ " sample.txt")
          val () =
            if not okG then checkCond ("ref->rune garble", false, outG)
            else
              let val a = Arj.openFile refGarb
                  val g = Byte.bytesToString (Arj.readEntryWithPassword (a, Arj.entryAt (a, 0), "secret"))
                  val () = Arj.close a
              in checkCond ("ref->rune garble", g = sampleText, "garble mismatch") end

          (* Ref -> Rune Multi-volume *)
          val refMv = dir ^ "/ref_mv.arj"
          val (okMv, outMv) = runShell ("cd " ^ shQuote dir ^ " && " ^ shQuote arjBin ^ " a -y -m0 -v10000 " ^ shQuote refMv ^ " rand20k.bin")
          val () =
            if not okMv then checkCond ("ref->rune multivol", false, outMv)
            else
              let val paths = Arj.discoverVolumePaths refMv
                  val a = Arj.openVolumeFiles Arj.defaultReadOptions paths
                  val g = Arj.readEntry (a, Arj.entryAt (a, 0))
                  val () = Arj.close a
              in checkCond ("ref->rune multivol", List.length paths >= 2 andalso g = rand20k, "multivol mismatch") end

          (* Ref -> Rune ARJ-PROTECT repair *)
          val refProt = dir ^ "/ref_prot.arj"
          val (okP, outP) = runShell ("cd " ^ shQuote dir ^ " && " ^ shQuote arjBin ^ " a -y -m1 -hk1 " ^ shQuote refProt ^ " sample.txt big.txt")
          val () =
            if not okP then checkCond ("ref->rune ARJ-PROTECT", false, outP)
            else
              let
                val raw = readBytes refProt
                val inf = Option.valOf (ArjProtect.inspectBytes raw)
                val baseLen = IntInf.toInt (#signatureOffset inf)
                val arr = Word8Array.tabulate (Word8Vector.length raw, fn i => Word8Vector.sub (raw, i))
                val () = Word8Array.update (arr, 90, Word8.xorb (Word8Array.sub (arr, 90), 0wxFF))
                val (rep, r) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = Word8Array.vector arr, externalXrj = NONE}
              in
                checkCond ("ref->rune ARJ-PROTECT repair",
                  #repaired r andalso Word8VectorSlice.vector (Word8VectorSlice.slice (rep, 0, SOME baseLen)) =
                                      Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME baseLen)),
                  "repair mismatch")
              end

          (* Rune -> Ref: Methods 0..4, Garble, ArjEditor + appendToFile, ARJ-PROTECT 2-sector repair via `arj q` *)
          fun testRuneMethod (tag, m) =
            let
              val p = dir ^ "/rune_" ^ tag ^ ".arj"
              val specs = [
                {header = {name = "sample.txt", fileType = ArjFormat.Binary, method = SOME m, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, data = Byte.stringToBytes sampleText},
                {header = {name = "sub/big.txt", fileType = ArjFormat.Binary, method = SOME m, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, data = Byte.stringToBytes bigText}
              ]
              val () = Arj.createFile Arj.defaultWriteOptions p specs
              val (ok, out) = runShell (shQuote arjBin ^ " t -y " ^ shQuote p)
            in
              checkCond ("rune->ref " ^ tag, ok, out)
            end
          val () = List.app testRuneMethod [
            ("m0", ArjFormat.Store), ("m1", ArjFormat.CompressedMost),
            ("m2", ArjFormat.Compressed), ("m3", ArjFormat.CompressedFaster),
            ("m4", ArjFormat.CompressedFastest)
          ]

          (* Rune -> Ref appendToFile & surgical edit *)
          val edPath = dir ^ "/rune_edit.arj"
          val () = Arj.createFile Arj.defaultWriteOptions edPath [{header = Arj.makeEntryHeader "a.txt", data = Byte.stringToBytes sampleText}]
          val () = ArjEditor.appendToFile Arj.defaultWriteOptions edPath [{header = Arj.makeEntryHeader "b.txt", data = Byte.stringToBytes bigText}]
          val (okEd, outEd) = runShell (shQuote arjBin ^ " t -y " ^ shQuote edPath)
          val () = checkCond ("rune->ref appendToFile", okEd, outEd)

          (* Rune -> Ref ARJ-PROTECT repaired by `arj q` *)
          val rProt = dir ^ "/rune_prot.arj"
          val pOpts : Arj.write_options = {
            archiveName = "rune_prot.arj", comment = "", defaultMethod = ArjFormat.CompressedMost,
            fallbackToStore = true, hostOs = ArjFormat.Unix, encoding = Encoding.Cp437, ansiCodepage = false,
            emitR9Timestamps = false, prefix = Word8Vector.fromList [], reproducible = false, fixedTime = NONE,
            sortEntries = false, encryption = NONE, passwordModifier = NONE,
            protectionFactor = SOME 2, maxStreamBufferBytes = 1048576
          }
          val () = Arj.createFile pOpts rProt [{header = Arj.makeEntryHeader "rand20k.bin", data = rand20k}]
          val rawP = readBytes rProt
          val dmgArr = Word8Array.tabulate (Word8Vector.length rawP, fn i => Word8Vector.sub (rawP, i))
          val () = Word8Array.update (dmgArr, 400, Word8.xorb (Word8Array.sub (dmgArr, 400), 0wxFF))
          val () = Word8Array.update (dmgArr, 4496, Word8.xorb (Word8Array.sub (dmgArr, 4496), 0wxAA))
          val dmgP = dir ^ "/rune_prot_dmg.arj"
          val () = writeBytes (dmgP, Word8Array.vector dmgArr)
          val (okQ, outQ) = runShell ("cd " ^ shQuote dir ^ " && " ^ shQuote arjBin ^ " q -y " ^ shQuote dmgP ^ " && " ^ shQuote arjBin ^ " t -y arjfixed.arj")
          val () = checkCond ("rune->ref arj q 2-sector repair", okQ, outQ)

          val _ = runShell ("rm -rf " ^ shQuote dir)
        in
          if null (!errs) then
            (true, Int.toString (!checks) ^ "/" ^ Int.toString (!checks) ^ " bidirectional arj 3.10.22 (m0..m4, garble, multivol, appendToFile, bidirectional 2-sector ARJ-PROTECT)")
          else
            (false, String.concatWith "; " (List.rev (!errs)))
        end

  (* ---- Group 4: Live 7-Zip (7zz/7z) Cross-Verification ---- *)

  fun checkOracle7zip (z7BinOpt, requireOracles) =
    case z7BinOpt of
      NONE =>
        if requireOracles then (false, "missing required oracle: 7zz/7z (install via `sudo apt-get install 7zip`)")
        else (true, "SKIP (7zz/7z not installed; install via `sudo apt-get install 7zip` or pass --7z-bin)")
    | SOME z7Bin =>
        let
          val dir = mkTmp "_7z"
          val () = OS.FileSys.mkDir dir
          val checks = ref 0
          val errs = ref ([] : string list)
          fun testM (tag, m) =
            let
              val p = dir ^ "/r_" ^ tag ^ ".arj"
              val () = Arj.createFile Arj.defaultWriteOptions p [
                {header = {name = "sample.txt", fileType = ArjFormat.Binary, method = SOME m, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, data = Byte.stringToBytes sampleText},
                {header = {name = "big.txt", fileType = ArjFormat.Binary, method = SOME m, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, data = Byte.stringToBytes bigText}
              ]
              val (ok, out) = runShell (shQuote z7Bin ^ " t " ^ shQuote p)
            in
              checks := !checks + 1;
              if ok andalso String.isSubstring "Everything is Ok" out then ()
              else errs := ("7z " ^ tag ^ ": " ^ out) :: !errs
            end
          val () = List.app testM [("m0", ArjFormat.Store), ("m1", ArjFormat.CompressedMost),
                                   ("m2", ArjFormat.Compressed), ("m3", ArjFormat.CompressedFaster),
                                   ("m4", ArjFormat.CompressedFastest)]
          val _ = runShell ("rm -rf " ^ shQuote dir)
        in
          if null (!errs) then (true, Int.toString (!checks) ^ "/" ^ Int.toString (!checks) ^ " 7-Zip cross-verification (Methods 0..4)")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end

  (* ---- Group 5: Live The Unarchiver / XADMaster (unar) Cross-Verification ---- *)

  fun checkOracleUnar (unarBinOpt, unarLdOpt, requireOracles) =
    case unarBinOpt of
      NONE =>
        if requireOracles then (false, "missing required oracle: unar (install via `sudo apt-get install unar`)")
        else (true, "SKIP (unar not installed; install via `sudo apt-get install unar` or pass --unar-bin)")
    | SOME unarBin =>
        let
          val dir = mkTmp "_unar"
          val () = OS.FileSys.mkDir dir
          val ldPrefix = case unarLdOpt of NONE => "" | SOME ld => "LD_LIBRARY_PATH=" ^ shQuote ld ^ " "
          val checks = ref 0
          val errs = ref ([] : string list)
          fun testOne (tag, opts, pwFlag, specs) =
            let
              val p = dir ^ "/" ^ tag ^ ".arj"
              val outD = dir ^ "/out_" ^ tag
              val () = Arj.createFile opts p specs
              val (ok, out) = runShell (ldPrefix ^ shQuote unarBin ^ " -q -D -f " ^ pwFlag ^ " -o " ^ shQuote outD ^ " " ^ shQuote p)
              val gotOk = ok andalso exists (outD ^ "/sample.txt") andalso Byte.bytesToString (readBytes (outD ^ "/sample.txt")) = sampleText
            in
              checks := !checks + 1;
              if gotOk then () else errs := ("unar " ^ tag ^ ": " ^ out) :: !errs
            end
          val specM1 = [{header = {name = "sample.txt", fileType = ArjFormat.Binary, method = SOME ArjFormat.CompressedMost, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, data = Byte.stringToBytes sampleText}]
          val specM4 = [{header = {name = "sample.txt", fileType = ArjFormat.Binary, method = SOME ArjFormat.CompressedFastest, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, data = Byte.stringToBytes sampleText}]
          val garbOpts : Arj.write_options = {
            archiveName = "g.arj", comment = "", defaultMethod = ArjFormat.CompressedMost,
            fallbackToStore = true, hostOs = ArjFormat.Unix, encoding = Encoding.Cp437, ansiCodepage = false,
            emitR9Timestamps = false, prefix = Word8Vector.fromList [], reproducible = false, fixedTime = NONE,
            sortEntries = false, encryption = SOME (ArjFormat.StandardGarble, "secret"), passwordModifier = SOME 0wx42,
            protectionFactor = NONE, maxStreamBufferBytes = 1048576
          }
          val () = testOne ("m1", Arj.defaultWriteOptions, "", specM1)
          val () = testOne ("m4", Arj.defaultWriteOptions, "", specM4)
          val () = testOne ("garble", garbOpts, "-p secret", specM1)
          val _ = runShell ("rm -rf " ^ shQuote dir)
        in
          if null (!errs) then (true, Int.toString (!checks) ^ "/" ^ Int.toString (!checks) ^ " unar/XADMaster cross-verification (Method 1, Method 4, Standard Garble)")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end

  (* ---- Group 6: Optional Classic unarj 2.65 ---- *)

  fun checkOracleUnarj unarjBinOpt =
    case unarjBinOpt of
      NONE => (true, "SKIP (unarj not installed)")
    | SOME bin =>
        let
          val dir = mkTmp "_unarj"
          val () = OS.FileSys.mkDir dir
          val p = dir ^ "/classic.arj"
          val () = Arj.createFile Arj.defaultWriteOptions p [{header = Arj.makeEntryHeader "sample.txt", data = Byte.stringToBytes sampleText}]
          val (ok, out) = runShell ("cd " ^ shQuote dir ^ " && " ^ shQuote bin ^ " t " ^ shQuote p)
          val _ = runShell ("rm -rf " ^ shQuote dir)
        in
          if ok then (true, "1/1 unarj verified Rune archive")
          else (false, "unarj failed: " ^ out)
        end

  fun run args =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val only = ref (NONE : string option)
      val listOnly = ref false
      val arjBin = ref (whichCmd "arj")
      val z7Bin = ref (case whichCmd "7zz" of SOME p => SOME p | NONE => whichCmd "7z")
      val unarBin = ref (whichCmd "unar")
      val unarLd = ref (NONE : string option)
      val unarjBin = ref (whichCmd "unarj")
      val corpusDirs = ref ([] : string list)

      fun parse [] = ()
        | parse ("--no-oracle" :: rest) = (noOracle := true; parse rest)
        | parse ("--require-oracles" :: rest) = (requireOracles := true; parse rest)
        | parse ("--only" :: g :: rest) = (only := SOME g; parse rest)
        | parse ("--list" :: rest) = (listOnly := true; parse rest)
        | parse ("--arj-bin" :: p :: rest) = (arjBin := (if isExec p then SOME p else NONE); parse rest)
        | parse ("--7z-bin" :: p :: rest) = (z7Bin := (if isExec p then SOME p else NONE); parse rest)
        | parse ("--unar-bin" :: p :: rest) = (unarBin := (if isExec p then SOME p else NONE); parse rest)
        | parse ("--unar-ld" :: p :: rest) = (unarLd := SOME p; parse rest)
        | parse ("--commons-dir" :: d :: rest) = (corpusDirs := d :: !corpusDirs; parse rest)
        | parse ("--deark-dir" :: d :: rest) = (corpusDirs := d :: !corpusDirs; parse rest)
        | parse ("--corpus-dir" :: d :: rest) = (corpusDirs := d :: !corpusDirs; parse rest)
        | parse (a :: _) = raise Fail ("arjconf: unknown argument " ^ a)
      val () = parse args

      val allGroups : (string * bool * (unit -> bool * string)) list = [
        ("offline-commons-and-golden", true, checkOfflineGolden),
        ("external-corpora", true, fn () => checkExternalCorpora (List.rev (!corpusDirs))),
        ("oracle-arj", false, fn () => checkOracleArj (!arjBin, !requireOracles)),
        ("oracle-7zip", false, fn () => checkOracle7zip (!z7Bin, !requireOracles)),
        ("oracle-unar", false, fn () => checkOracleUnar (!unarBin, !unarLd, !requireOracles)),
        ("oracle-unarj", false, fn () => checkOracleUnarj (!unarjBin))
      ]
    in
      if !listOnly then
        List.app (fn (nm, _, _) => print (nm ^ "\n")) allGroups
      else
        let
          val selected =
            List.filter (fn (nm, offline, _) =>
              (not (!noOracle) orelse offline) andalso
              (case !only of NONE => true | SOME want => want = nm)) allGroups
          val passCnt = ref 0
          val totalCnt = List.length selected
          val () =
            List.app (fn (nm, _, runFn) =>
              let val (ok, msg) = runFn ()
              in
                if ok then (passCnt := !passCnt + 1; print ("PASS " ^ nm ^ ": " ^ msg ^ "\n"))
                else print ("FAIL " ^ nm ^ ": " ^ msg ^ "\n")
              end) selected
        in
          print ("SUMMARY arjconf: " ^ Int.toString (!passCnt) ^ "/" ^ Int.toString totalCnt ^ " PASS\n");
          if !passCnt <> totalCnt then OS.Process.exit OS.Process.failure else ()
        end
    end
end
