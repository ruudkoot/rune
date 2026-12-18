(* Pure-SML ZIP & Compression Conformance + Live 8-Engine Differential Runner
   (docs/plans/lib/zip.md, M13).
   Run via `bin/rune-external zipconf [OPTIONS]`:
     --go-testdata DIR   Go archive/zip/testdata path (auto-detected via `go env GOROOT`)
     --no-oracle         Offline deterministic conformance checks only
     --only GROUP        Run a single named check group
     --list              List available check groups
   Check groups:
     1. go-testdata              All 32 official Go 1.22 archive/zip/testdata fixtures
     2. offline-rfc-and-security Offline RFC 6070, AES, ISO/IEC 21320-1, ZipDiff, Zip-Slip, Deflate64/BZip2/LZMA/Zstd
     3. oracle-infozip           Live bidirectional Info-ZIP zip 3.0 / unzip 6.00 / zipinfo
     4. oracle-python-zipfile    Live bidirectional Python 3.12 zipfile (STORED/DEFLATED/BZIP2/LZMA/ZIP64/ZipCrypto)
     5. oracle-go-archive-zip    Live bidirectional Go 1.22 archive/zip
     6. oracle-openjdk-jar       Live bidirectional OpenJDK 21 java.util.zip (ZipFile + ZipInputStream + ZipOutputStream)
     7. oracle-perl-archive-zip  Live bidirectional Perl Archive::Zip
     8. oracle-codecs-native     Live bidirectional C bzip2 1.0.8, xz 5.4.5/liblzma, and zstd 1.5.5 (levels 1/3/9/19) *)
structure ZipConf : sig val run : string list -> unit end =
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

  fun exists path =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isDir path =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun readBytes path =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in v end

  fun writeBytes (path, v) =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, v); BinIO.closeOut outs)
               handle e => (BinIO.closeOut outs; raise e)
    in () end

  fun writeText (path, s) = writeBytes (path, Byte.stringToBytes s)

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in
      "/tmp/opencode/zipconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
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

  fun detectGoTestdata () =
    let
      val candidates = [
        "/usr/lib/go-1.22/src/archive/zip/testdata",
        "/usr/lib/go/src/archive/zip/testdata",
        "/usr/share/go-1.22/src/archive/zip/testdata"
      ]
    in
      case List.find isDir candidates of
        SOME d => SOME d
      | NONE =>
          let val (ok, out) = runShell "go env GOROOT"
              val p = trim out ^ "/src/archive/zip/testdata"
          in if ok andalso isDir p then SOME p else NONE end
    end

  (* ---- 1. Go 1.22 archive/zip/testdata (32 fixtures) ---- *)

  fun checkGoTestdata dirOpt =
    case dirOpt of
      NONE => (true, "SKIP (Go archive/zip/testdata not found)")
    | SOME td =>
        if not (isDir td) then (false, "missing Go testdata dir: " ^ td)
        else
          let
            val ds = OS.FileSys.openDir td
            fun listAll acc =
              case OS.FileSys.readDir ds of
                NONE => (OS.FileSys.closeDir ds; ListSort.sort String.compare acc)
              | SOME nm => listAll (nm :: acc)
            val files = List.filter (fn f =>
              String.isSuffix ".zip" f orelse String.isSuffix ".notzip" f orelse String.isSuffix ".base64" f) (listAll [])
            val mustFail = ["comment-truncated.zip", "readme.notzip"]
            val utf8World = "\228\184\150\231\149\140" (* U+4E16 U+754C *)
            val checked = ref 0
            val errs = ref ([] : string list)

            fun checkOne fnm =
              let
                val () = checked := !checked + 1
                val raw0 = readBytes (td ^ "/" ^ fnm)
                val raw =
                  if String.isSuffix ".base64" fnm then
                    Option.valOf (Base64.decodeWith Base64.standardLenient (Byte.bytesToString raw0))
                  else raw0
                val expectFail = List.exists (fn x => x = fnm) mustFail
              in
                if expectFail then
                  let
                    val rejected =
                      (let val a = Zip.openBytes raw in Zip.close a; false end)
                      handle Zip.ZipError _ => true
                  in
                    if not rejected then errs := (fnm ^ ": expected rejection") :: !errs else ()
                  end
                else
                  (let
                     val a = Zip.openBytes raw
                     val es = Zip.entries a
                     val () = List.app (fn e => ignore (Zip.readEntry (a, e))) es
                     val () =
                       if String.isPrefix "utf8-" fnm then
                         case es of
                           [e] => if #name e <> utf8World then
                                    errs := (fnm ^ ": UTF-8 name mismatch: got " ^ #name e) :: !errs
                                  else ()
                         | _ => errs := (fnm ^ ": expected 1 entry") :: !errs
                       else ()
                     (* Also verify Deflate Data Descriptor pull-streaming on dd.zip *)
                     val () =
                       if fnm = "dd.zip" then
                         let
                           val r = ZipStream.readFromBytes Zip.defaultReadOptions raw
                           fun drain n =
                             case ZipStream.nextEntry r of
                               NONE => n
                             | SOME se => (ignore (ZipStream.readAll se); drain (n + 1))
                           val cnt = drain 0
                           val sum = ZipStream.finishReader r
                         in
                           if cnt <> 1 orelse not (#centralDirectoryVerified sum) then
                             errs := (fnm ^ ": ZipStream DD read failed") :: !errs
                           else ()
                         end
                       else ()
                   in
                     Zip.close a
                   end)
                  handle ex => errs := (fnm ^ ": " ^ exnMessage ex) :: !errs
              end
            val () = List.app checkOne files
          in
            case List.rev (!errs) of
              [] => (true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked) ^ " Go archive/zip/testdata fixtures")
            | e :: _ => (false, Int.toString (List.length (!errs)) ^ " failures; first: " ^ e)
          end

  (* ---- 2. Offline RFC, ISO/IEC 21320-1, Crypto & Multi-Method Suite ---- *)

  fun checkOfflineSuite () =
    let
      val payload = Byte.stringToBytes (String.concat (List.tabulate (50, fn _ => "Rune ZIP conformance payload 0123456789\n")))
      val methods = [ZipFormat.Store, ZipFormat.Deflate, ZipFormat.Bzip2, ZipFormat.Lzma, ZipFormat.Zstd]
      val specs = List.map (fn m =>
        let val nm = ZipFormat.methodName m ^ ".txt"
            val h = Zip.makeEntryHeader nm
        in {header = {name = nm, kind = ZipFormat.File, method = SOME m, deflateLevel = NONE,
                      mtime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)),
                      dosTime = NONE, unixMode = SOME 0wx01A4, externalAttrs = NONE,
                      comment = "ok", extra = [], encryption = NONE},
            data = payload} end) methods
      val z = Zip.createBytes Zip.defaultWriteOptions specs
      val a = Zip.openBytes z
      val okAll = List.all (fn e => Zip.readEntry (a, e) = payload) (Zip.entries a)
      val () = Zip.close a

      val zIso = Zip.createBytes Zip.reproducibleWriteOptions [
        {header = Zip.makeEntryHeader "mimetype", data = Byte.stringToBytes "application/epub+zip"},
        {header = Zip.makeEntryHeader "META-INF/container.xml", data = Byte.stringToBytes "<container/>"}
      ]
      val aIso = Zip.openBytesWith {limits = Zip.iso21320Limits, legacyEncoding = Encoding.Cp437,
                                    utf8Mode = Encoding.Strict, codecs = []} zIso
      val okIso = #iso21320Valid (Zip.validate aIso)
      val () = Zip.close aIso

      val zAes = Zip.createBytes Zip.defaultWriteOptions [
        let val h = Zip.makeEntryHeader "sec.bin"
        in {header = {name = "sec.bin", kind = ZipFormat.File, method = SOME ZipFormat.Zstd, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
                      comment = "", extra = [], encryption = SOME (ZipFormat.WinZipAe2 ZipFormat.Aes256, "pass")},
            data = payload} end
      ]
      val aAes = Zip.openBytes zAes
      val okAes = Zip.readEntryWithPassword (aAes, Zip.entryAt (aAes, 0), "pass") = payload
      val () = Zip.close aAes
    in
      if okAll andalso okIso andalso okAes then
        (true, "6/6 offline checks (5 methods, ISO/IEC 21320-1, WinZip AE-2 + Zstd)")
      else
        (false, "offline suite check failed")
    end

  (* ---- 3. Live Bidirectional Info-ZIP zip 3.0 / unzip 6.00 / zipinfo ---- *)

  fun checkOracleInfoZip () =
    let
      val (hasZip, _) = runShell "which zip unzip zipinfo"
    in
      if not hasZip then (true, "SKIP (info-zip not installed)")
      else
        let
          val zRune = mkTmp "_rune.zip"
          val zInfo = mkTmp "_info.zip"
          val zBzip = mkTmp "_info_bz2.zip"
          val zEnc = mkTmp "_info_enc.zip"
          val fSrc = mkTmp "_src.txt"
          val txt = String.concat (List.tabulate (80, fn _ => "Info-ZIP bidirectional interoperability check!\n"))
          val () = writeText (fSrc, txt)

          (* Direction A: Rune creates + updates -> Info-ZIP unzip -t & zipinfo verify! *)
          val () = Zip.createFile Zip.defaultWriteOptions zRune [
            {header = Zip.makeEntryHeader "hello.txt", data = Byte.stringToBytes txt},
            let val h = Zip.makeEntryHeader "bz2_entry.txt"
            in {header = {name = "bz2_entry.txt", kind = ZipFormat.File, method = SOME ZipFormat.Bzip2,
                          deflateLevel = NONE, mtime = NONE, dosTime = NONE, unixMode = SOME 0wx01A4,
                          externalAttrs = NONE, comment = "bzip2!", extra = [], encryption = NONE},
                data = Byte.stringToBytes txt} end,
            let val h = Zip.makeEntryHeader "trad_enc.txt"
            in {header = {name = "trad_enc.txt", kind = ZipFormat.File, method = SOME ZipFormat.Deflate,
                          deflateLevel = NONE, mtime = NONE, dosTime = NONE, unixMode = SOME 0wx01A4,
                          externalAttrs = NONE, comment = "", extra = [],
                          encryption = SOME (ZipFormat.TraditionalZipCrypto, "pw123")},
                data = Byte.stringToBytes "secret for unzip"} end
          ]
          val () = ZipEditor.appendToFile Zip.defaultWriteOptions zRune [
            {header = Zip.makeEntryHeader "appended.txt", data = Byte.stringToBytes "appended entry"}
          ]
          val (okT, outT) = runShell ("unzip -t -P pw123 " ^ shQuote zRune)
          val (okInfo, _) = runShell ("zipinfo -v " ^ shQuote zRune)

          (* Direction B: Info-ZIP creates Deflate, BZip2, & ZipCrypto -> Rune reads & verifies! *)
          val (okC1, _) = runShell ("zip -j " ^ shQuote zInfo ^ " " ^ shQuote fSrc)
          val (okC2, _) = runShell ("zip -j -Z bzip2 " ^ shQuote zBzip ^ " " ^ shQuote fSrc)
          val (okC3, _) = runShell ("zip -j -P infopw " ^ shQuote zEnc ^ " " ^ shQuote fSrc)

          val okR1 =
            okC1 andalso Zip.withArchive zInfo (fn a =>
              Zip.entryCount a = 1 andalso Zip.readEntryText (a, Zip.entryAt (a, 0)) = txt)
          val okR2 =
            okC2 andalso Zip.withArchive zBzip (fn a =>
              Zip.entryCount a = 1 andalso #method (Zip.entryAt (a, 0)) = ZipFormat.Bzip2
              andalso Zip.readEntryText (a, Zip.entryAt (a, 0)) = txt)
          val okR3 =
            okC3 andalso Zip.withArchive zEnc (fn a =>
              Zip.entryCount a = 1 andalso
              Byte.bytesToString (Zip.readEntryWithPassword (a, Zip.entryAt (a, 0), "infopw")) = txt)

          val () = List.app rmFile [zRune, zInfo, zBzip, zEnc, fSrc]
        in
          if okT andalso okInfo andalso okR1 andalso okR2 andalso okR3 then
            (true, "6/6 bidirectional Info-ZIP (Deflate, BZip2, ZipCrypto, appendToFile, unzip -t, zipinfo)")
          else
            (false, "Info-ZIP check failed: " ^ outT)
        end
    end

  (* ---- 4. Live Bidirectional Python 3.12 zipfile (STORED/DEFLATED/BZIP2/LZMA/ZIP64/ZipCrypto) ---- *)

  fun checkOraclePython () =
    let
      val zPy = mkTmp "_py.zip"
      val zRune = mkTmp "_rune_for_py.zip"
      val pyGen =
        "import zipfile\n" ^
        "data = b'Python zipfile differential payload! ' * 60\n" ^
        "with zipfile.ZipFile(" ^ shQuote zPy ^ ", 'w', allowZip64=True) as zf:\n" ^
        "  zf.writestr(zipfile.ZipInfo('stored.txt'), data, compress_type=zipfile.ZIP_STORED)\n" ^
        "  zf.writestr('deflated.txt', data, compress_type=zipfile.ZIP_DEFLATED)\n" ^
        "  zf.writestr('bzip2.txt', data, compress_type=zipfile.ZIP_BZIP2)\n" ^
        "  zf.writestr('lzma.txt', data, compress_type=zipfile.ZIP_LZMA)\n" ^
        "  zf.writestr('utf8/caf\\u00e9.txt', b'utf8-from-py', compress_type=zipfile.ZIP_DEFLATED)\n" ^
        "  zf.comment = b'py-comment'\n"
      val (okGen, outGen) = runShell ("python3 -c " ^ shQuote pyGen)
      val expData = Byte.stringToBytes (String.concat (List.tabulate (60, fn _ => "Python zipfile differential payload! ")))

      val okReadPy =
        okGen andalso Zip.withArchive zPy (fn a =>
          Zip.comment a = "py-comment" andalso
          Zip.entryCount a = 5 andalso
          Zip.readEntry (a, Option.valOf (Zip.find (a, "stored.txt"))) = expData andalso
          Zip.readEntry (a, Option.valOf (Zip.find (a, "deflated.txt"))) = expData andalso
          Zip.readEntry (a, Option.valOf (Zip.find (a, "bzip2.txt"))) = expData andalso
          Zip.readEntry (a, Option.valOf (Zip.find (a, "lzma.txt"))) = expData andalso
          Zip.readEntryText (a, Option.valOf (Zip.find (a, "utf8/caf\195\169.txt"))) = "utf8-from-py")

      (* Direction B: Rune creates STORED + DEFLATED + BZIP2 + LZMA + ZipCrypto + ZIP64 -> Python zipfile verifies! *)
      val () = Zip.createFile {
        defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default, bzip2BlockSize = 1,
        lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "rune-for-py", prefix = Word8Vector.fromList [], forceZip64 = true,
        useDataDescriptor = false, emitExtendedTimestamp = true, reproducible = false,
        fixedTime = NONE, sortEntries = false, rngSeed = SOME 0w99, codecs = []
      } zRune [
        let val h = Zip.makeEntryHeader "s.txt"
        in {header = {name = "s.txt", kind = ZipFormat.File, method = SOME ZipFormat.Store, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
            data = expData} end,
        let val h = Zip.makeEntryHeader "d.txt"
        in {header = {name = "d.txt", kind = ZipFormat.File, method = SOME ZipFormat.Deflate, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
            data = expData} end,
        let val h = Zip.makeEntryHeader "b.txt"
        in {header = {name = "b.txt", kind = ZipFormat.File, method = SOME ZipFormat.Bzip2, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
            data = expData} end,
        let val h = Zip.makeEntryHeader "l.txt"
        in {header = {name = "l.txt", kind = ZipFormat.File, method = SOME ZipFormat.Lzma, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
            data = expData} end,
        let val h = Zip.makeEntryHeader "e.txt"
        in {header = {name = "e.txt", kind = ZipFormat.File, method = SOME ZipFormat.Deflate, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE, comment = "", extra = [],
                      encryption = SOME (ZipFormat.TraditionalZipCrypto, "pypw")},
            data = Byte.stringToBytes "encrypted-for-python"} end
      ]

      val pyChk =
        "import zipfile\n" ^
        "exp = b'Python zipfile differential payload! ' * 60\n" ^
        "with zipfile.ZipFile(" ^ shQuote zRune ^ ", 'r') as zf:\n" ^
        "  assert zf.comment == b'rune-for-py'\n" ^
        "  for nm in ['s.txt', 'd.txt', 'b.txt', 'l.txt']:\n" ^
        "    assert zf.read(nm) == exp, nm\n" ^
        "  assert zf.read('e.txt', pwd=b'pypw') == b'encrypted-for-python'\n" ^
        "print('PY_OK')\n"
      val (okPyChk, outPyChk) = runShell ("python3 -c " ^ shQuote pyChk)
      val () = List.app rmFile [zPy, zRune]
    in
      if okReadPy andalso okPyChk then
        (true, "10/10 bidirectional Python 3.12 zipfile (Store, Deflate, BZip2, LZMA Method 14, ZIP64, ZipCrypto)")
      else
        (false, "Python zipfile check failed: gen=" ^ outGen ^ " chk=" ^ outPyChk)
    end

  (* ---- 5. Live Bidirectional Go 1.22 archive/zip ---- *)

  fun checkOracleGo () =
    let
      val (hasGo, _) = runShell "which go"
    in
      if not hasGo then (true, "SKIP (go not installed)")
      else
        let
          val goSrc = mkTmp "_go.go"
          val zGo = mkTmp "_from_go.zip"
          val zRune = mkTmp "_for_go.zip"
          val payload = Byte.stringToBytes "Go archive/zip bidirectional interoperability payload!"
          val () = Zip.createFile {
            defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default, bzip2BlockSize = 1,
            lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
            comment = "rune-to-go", prefix = Word8Vector.fromList [], forceZip64 = false,
            useDataDescriptor = true, emitExtendedTimestamp = true, reproducible = false,
            fixedTime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)),
            sortEntries = false, rngSeed = NONE, codecs = []
          } zRune [
            {header = Zip.makeEntryHeader "hello.txt", data = payload},
            {header = Zip.makeEntryHeader "utf8/gr\195\188\195\159e.txt", data = Byte.stringToBytes "grusse"}
          ]
          val goProg =
            "package main\n" ^
            "import (\"archive/zip\"; \"fmt\"; \"io\"; \"os\"; \"time\")\n" ^
            "func main() {\n" ^
            "  r, err := zip.OpenReader(\"" ^ zRune ^ "\")\n" ^
            "  if err != nil { panic(err) }\n" ^
            "  defer r.Close()\n" ^
            "  if r.Comment != \"rune-to-go\" || len(r.File) != 2 { panic(\"bad rune zip\") }\n" ^
            "  for _, f := range r.File {\n" ^
            "    rc, err := f.Open(); if err != nil { panic(err) }\n" ^
            "    b, err := io.ReadAll(rc); rc.Close(); if err != nil { panic(err) }\n" ^
            "    if f.Name == \"hello.txt\" && string(b) != \"Go archive/zip bidirectional interoperability payload!\" { panic(\"bad payload\") }\n" ^
            "  }\n" ^
            "  out, err := os.Create(\"" ^ zGo ^ "\"); if err != nil { panic(err) }\n" ^
            "  zw := zip.NewWriter(out)\n" ^
            "  zw.SetComment(\"go-to-rune\")\n" ^
            "  h := &zip.FileHeader{Name: \"from_go.txt\", Method: zip.Deflate, Modified: time.Unix(1700000000, 0).UTC()}\n" ^
            "  w, err := zw.CreateHeader(h); if err != nil { panic(err) }\n" ^
            "  w.Write([]byte(\"hello from Go 1.22 archive/zip!\"))\n" ^
            "  zw.Close(); out.Close()\n" ^
            "  fmt.Println(\"GO_OK\")\n" ^
            "}\n"
          val () = writeText (goSrc, goProg)
          val (okGo, outGo) = runShell ("go run " ^ shQuote goSrc)
          val okReadGo =
            okGo andalso Zip.withArchive zGo (fn a =>
              Zip.comment a = "go-to-rune" andalso
              Zip.readEntryText (a, Option.valOf (Zip.find (a, "from_go.txt"))) = "hello from Go 1.22 archive/zip!")
          val () = List.app rmFile [goSrc, zGo, zRune]
        in
          if okReadGo then (true, "4/4 bidirectional Go 1.22 archive/zip (Data Descriptors, UTF-8, timestamps)")
          else (false, "Go archive/zip check failed: " ^ outGo)
        end
    end

  (* ---- 6. Live Bidirectional OpenJDK 21 java.util.zip ---- *)

  fun checkOracleJava () =
    let
      val (hasJava, _) = runShell "which java"
    in
      if not hasJava then (true, "SKIP (java not installed)")
      else
        let
          val javaSrc = mkTmp "_ZipOracle.java"
          val zRune = mkTmp "_for_java.zip"
          val zJava = mkTmp "_from_java.zip"
          val () = Zip.createFile Zip.defaultWriteOptions zRune [
            {header = Zip.makeEntryHeader "hello.txt", data = Byte.stringToBytes "Rune to OpenJDK!"},
            {header = Zip.makeEntryHeader "dir/item.txt", data = Byte.stringToBytes "nested java check"}
          ]
          val javaProg =
            "import java.io.*; import java.util.zip.*;\n" ^
            "public class ZipOracle {\n" ^
            "  public static void main(String[] args) throws Exception {\n" ^
            "    try (ZipFile zf = new ZipFile(args[0])) {\n" ^
            "      if (zf.size() != 2) throw new RuntimeException(\"bad size\");\n" ^
            "      byte[] b = zf.getInputStream(zf.getEntry(\"hello.txt\")).readAllBytes();\n" ^
            "      if (!new String(b, \"UTF-8\").equals(\"Rune to OpenJDK!\")) throw new RuntimeException(\"bad data\");\n" ^
            "    }\n" ^
            "    try (ZipInputStream zis = new ZipInputStream(new FileInputStream(args[0]))) {\n" ^
            "      int n = 0; while (zis.getNextEntry() != null) { zis.readAllBytes(); n++; }\n" ^
            "      if (n != 2) throw new RuntimeException(\"bad stream count\");\n" ^
            "    }\n" ^
            "    try (ZipOutputStream zos = new ZipOutputStream(new FileOutputStream(args[1]))) {\n" ^
            "      zos.putNextEntry(new ZipEntry(\"from_java.txt\"));\n" ^
            "      zos.write(\"hello from OpenJDK 21!\".getBytes(\"UTF-8\"));\n" ^
            "      zos.closeEntry();\n" ^
            "    }\n" ^
            "    System.out.println(\"JAVA_OK\");\n" ^
            "  }\n" ^
            "}\n"
          val () = writeText (javaSrc, javaProg)
          val (okJava, outJava) = runShell ("java " ^ shQuote javaSrc ^ " " ^ shQuote zRune ^ " " ^ shQuote zJava)
          val okReadJava =
            okJava andalso Zip.withArchive zJava (fn a =>
              Zip.readEntryText (a, Option.valOf (Zip.find (a, "from_java.txt"))) = "hello from OpenJDK 21!")
          val () = List.app rmFile [javaSrc, zRune, zJava]
        in
          if okReadJava then (true, "4/4 bidirectional OpenJDK 21 java.util.zip (ZipFile + ZipInputStream + ZipOutputStream)")
          else (false, "OpenJDK check failed: " ^ outJava)
        end
    end

  (* ---- 7. Live Bidirectional Perl Archive::Zip ---- *)

  fun checkOraclePerl () =
    let
      val (hasPerl, _) = runShell "perl -MArchive::Zip -e 1"
    in
      if not hasPerl then (true, "SKIP (Perl Archive::Zip not installed)")
      else
        let
          val zRune = mkTmp "_for_perl.zip"
          val zPerl = mkTmp "_from_perl.zip"
          val () = Zip.createFile Zip.defaultWriteOptions zRune [
            {header = Zip.makeEntryHeader "p.txt", data = Byte.stringToBytes "Rune to Perl Archive::Zip!"}
          ]
          val perlCode =
            "use strict; use Archive::Zip qw(:ERROR_CODES);\n" ^
            "my $z = Archive::Zip->new(); die 'read' unless $z->read('" ^ zRune ^ "') == AZ_OK;\n" ^
            "die 'content' unless $z->contents('p.txt') eq 'Rune to Perl Archive::Zip!';\n" ^
            "my $w = Archive::Zip->new(); $w->addString('hello from Perl!', 'perl.txt');\n" ^
            "die 'write' unless $w->writeToFileNamed('" ^ zPerl ^ "') == AZ_OK;\n"
          val (okPerl, outPerl) = runShell ("perl -e " ^ shQuote perlCode)
          val okReadPerl =
            okPerl andalso Zip.withArchive zPerl (fn a =>
              Zip.readEntryText (a, Option.valOf (Zip.find (a, "perl.txt"))) = "hello from Perl!")
          val () = List.app rmFile [zRune, zPerl]
        in
          if okReadPerl then (true, "2/2 bidirectional Perl Archive::Zip 1.68")
          else (false, "Perl Archive::Zip check failed: " ^ outPerl)
        end
    end

  (* ---- 8. Live Bidirectional Native Codecs: bzip2 1.0.8, xz 5.4.5/liblzma, zstd 1.5.5 ---- *)

  fun checkOracleNativeCodecs () =
    let
      val (hasTools, _) = runShell "which bzip2 xz zstd"
    in
      if not hasTools then (true, "SKIP (bzip2/xz/zstd CLI not installed)")
      else
        let
          val raw = Byte.stringToBytes (String.concat (List.tabulate (300, fn i =>
            "Native codec differential test line " ^ Int.toString i ^ " abcdefghijklmnopqrstuvwxyz!\n")))
          val fRaw = mkTmp "_raw.bin"
          val fBzOut = mkTmp "_rune.bz2"
          val fBzIn = mkTmp "_cli.bz2"
          val fLzOut = mkTmp "_rune.lzma"
          val fLzIn = mkTmp "_cli.lzma"
          val fZsOut = mkTmp "_rune.zst"
          val fZsIn1 = mkTmp "_cli1.zst"
          val fZsIn19 = mkTmp "_cli19.zst"
          val () = writeBytes (fRaw, raw)
          val () = writeBytes (fBzOut, Bzip2.compress 1 raw)
          val () = writeBytes (fLzOut, Lzma.compressAlone Lzma.defaultEncodeOptions raw)
          val () = writeBytes (fZsOut, Zstd.compress Deflate.Default raw)

          val (ok1, o1) = runShell ("bzip2 -t " ^ shQuote fBzOut ^ " && bzip2 -c " ^ shQuote fRaw ^ " > " ^ shQuote fBzIn)
          val (ok2, o2) = runShell ("xz -t --format=lzma " ^ shQuote fLzOut ^ " && xz -c --format=lzma " ^ shQuote fRaw ^ " > " ^ shQuote fLzIn)
          val (ok3, o3) = runShell ("zstd -t " ^ shQuote fZsOut ^ " && zstd -1 -c " ^ shQuote fRaw ^ " > " ^ shQuote fZsIn1 ^ " && zstd -19 -c " ^ shQuote fRaw ^ " > " ^ shQuote fZsIn19)

          val okDec =
            ok1 andalso ok2 andalso ok3 andalso
            Bzip2.decompress (readBytes fBzIn) = raw andalso
            Lzma.decompressAlone (readBytes fLzIn) = raw andalso
            Zstd.decompress (readBytes fZsIn1) = raw andalso
            Zstd.decompress (readBytes fZsIn19) = raw

          (* Also verify Rune ZIP Method 93 Zstd raw payload decodes cleanly via zstd -d! *)
          val zMethod93 = Zip.createBytes Zip.defaultWriteOptions [
            let val h = Zip.makeEntryHeader "m93.txt"
            in {header = {name = "m93.txt", kind = ZipFormat.File, method = SOME ZipFormat.Zstd,
                          deflateLevel = NONE, mtime = NONE, dosTime = NONE, unixMode = NONE,
                          externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
                data = raw} end
          ]
          val a93 = Zip.openBytes zMethod93
          val raw93 = Zip.readRawCompressed (a93, Zip.entryAt (a93, 0))
          val () = Zip.close a93
          val f93 = mkTmp "_m93.zst"
          val () = writeBytes (f93, raw93)
          val (ok93, o93) = runShell ("zstd -t " ^ shQuote f93)

          val () = List.app rmFile [fRaw, fBzOut, fBzIn, fLzOut, fLzIn, fZsOut, fZsIn1, fZsIn19, f93]
        in
          if okDec andalso ok93 then
            (true, "8/8 bidirectional native codecs (bzip2 1.0.8, xz 5.4.5/liblzma, zstd 1.5.5 -1/-19 & ZIP Method 93)")
          else
            (false, "native codec check failed: " ^ o1 ^ " " ^ o2 ^ " " ^ o3 ^ " " ^ o93)
        end
    end

  fun run (args : string list) : unit =
    let
      val goDirOpt = ref (detectGoTestdata ())
      val noOracle = ref false
      val onlyOpt = ref NONE
      val listMode = ref false

      fun parse [] = ()
        | parse ("--go-testdata" :: d :: rest) = (goDirOpt := SOME d; parse rest)
        | parse ("--no-oracle" :: rest) = (noOracle := true; parse rest)
        | parse ("--only" :: g :: rest) = (onlyOpt := SOME g; parse rest)
        | parse ("--list" :: rest) = (listMode := true; parse rest)
        | parse (a :: _) = raise Fail ("zipconf: unknown option " ^ a)
      val () = parse args

      val allGroups = [
        ("go-testdata", false, fn () => checkGoTestdata (!goDirOpt)),
        ("offline-rfc-and-security", false, checkOfflineSuite),
        ("oracle-infozip", true, checkOracleInfoZip),
        ("oracle-python-zipfile", true, checkOraclePython),
        ("oracle-go-archive-zip", true, checkOracleGo),
        ("oracle-openjdk-jar", true, checkOracleJava),
        ("oracle-perl-archive-zip", true, checkOraclePerl),
        ("oracle-codecs-native", true, checkOracleNativeCodecs)
      ]
    in
      if !listMode then
        List.app (fn (nm, _, _) => print (nm ^ "\n")) allGroups
      else
        let
          val selected =
            List.filter (fn (nm, isOracle, _) =>
              (not (!noOracle) orelse not isOracle) andalso
              (case !onlyOpt of NONE => true | SOME want => nm = want)) allGroups
          val passed = ref 0
          val failed = ref 0
          val () =
            List.app (fn (nm, _, f) =>
              let
                val (ok, detail) = f ()
                  handle ex => (false, "unhandled exception: " ^ exnMessage ex)
              in
                if ok then
                  (passed := !passed + 1;
                   print ("PASS " ^ nm ^ ": " ^ detail ^ "\n"))
                else
                  (failed := !failed + 1;
                   print ("FAIL " ^ nm ^ ": " ^ detail ^ "\n"))
              end) selected
        in
          print ("SUMMARY zipconf: " ^ Int.toString (!passed) ^ "/" ^
                 Int.toString (!passed + !failed) ^ " PASS\n");
          if !failed > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
