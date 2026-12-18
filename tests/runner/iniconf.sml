(* Pure-SML Multi-Dialect INI Conformance & Five-Engine Differential Runner
   (docs/plans/lib/ini.md, M10).
   Run via `bin/rune-external iniconf [OPTIONS]`:
     --inih DIR          benhoyt/inih checkout (tests/*.ini)
     --go-ini DIR        go-ini/ini checkout (testdata/*.ini)
     --editorconfig DIR  editorconfig/editorconfig-core-test checkout
     --configupdater DIR pyscaffold/configupdater checkout
     --no-oracle         Offline deterministic conformance & golden checks only
     --only CASE         Run a single named check group
     --list              List available check groups
   Live host oracles (pre-installed):
     1. Python 3.12 stdlib configparser (Basic & Extended interpolation)
     2. Git 2.43 git config (--list --null, --get-all, --type, surgical edit)
     3. GLib 2.80 GKeyFile (via Python gi: Desktop Entry, lists, locale fallback)
     4. PHP 8.3 parse_ini_string (INI_SCANNER_NORMAL / TYPED, arrays, quotes)
     5. Python iniconfig (pytest INI parser) *)
structure IniConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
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

  fun readText path = Byte.bytesToString (readBytes path)

  fun writeText (path, content) =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle e => (TextIO.closeOut outs; raise e)
    in () end

  fun mkTmpFile suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in
      "/tmp/opencode/iniconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
    end

  fun runShell (cmd : string) : int * string =
    let
      val outFile = mkTmpFile ".out"
      val status = Sh.exec {
        cmd = ["/bin/sh", "-c", cmd],
        dir = NONE,
        stdin = "",
        stdout = outFile,
        stderr = outFile,
        timeout = 60
      }
      val output = if exists outFile then readText outFile else ""
      val () = OS.FileSys.remove outFile handle _ => ()
    in
      (status, output)
    end

  fun hasTool cmd =
    let val (st, _) = runShell ("command -v " ^ shQuote cmd ^ " >/dev/null 2>&1")
    in st = 0 end

  fun oneBytePushEq (cfg : IniConfig.config, bytes : Word8Vector.vector) : bool =
    let
      val whole = IniStream.toList (IniStream.fromBytes cfg bytes)
      val n = Word8Vector.length bytes
      fun loop (i, dec, accRev) =
        if i >= n then List.revAppend (accRev, IniStream.finishPush dec)
        else
          let
            val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
            val (evs, dec1) = IniStream.feed (dec, sl)
          in
            loop (i + 1, dec1, List.revAppend (evs, accRev))
          end
      val pushed = loop (0, IniStream.pushDecoder cfg, [])
    in
      whole = pushed
    end

  fun raisesIni (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle IniPos.IniError _ => true

  (* ---- Accumulator for pass/fail/skip ---- *)
  type tally = {passed : int ref, failed : int ref, skipped : int ref}

  fun newTally () : tally = {passed = ref 0, failed = ref 0, skipped = ref 0}

  fun record (t : tally, label : string, ok : bool, detail : string) =
    if ok then #passed t := !(#passed t) + 1
    else
      (#failed t := !(#failed t) + 1;
       print ("FAIL " ^ label ^ ": " ^ detail ^ "\n"))

  fun recordSkip (t : tally, label : string, reason : string) =
    (#skipped t := !(#skipped t) + 1;
     ignore (label, reason))

  (* ---- 1. Embedded offline upstream conformance vectors ---- *)
  fun runOfflineVectors (t : tally) =
    let
      (* CPython test_configparser.py vectors *)
      val pySrc =
        "[DEFAULT]\n"
        ^ "base = /var/lib\n"
        ^ "tag = v1\n"
        ^ "[App]\n"
        ^ "DataDir: %(base)s/rune\n"
        ^ "Multi = line1\n"
        ^ "  # comment inside multiline\n"
        ^ "  line2\n"
        ^ "\n"
        ^ "  line4\n"
      val pyDoc = Ini.parseWith IniConfig.python pySrc
      val () = record (t, "offline.cpython.basic_and_multiline",
        Ini.get (pyDoc, Ini.sec "App", "datadir") = SOME "/var/lib/rune"
        andalso Ini.get (pyDoc, Ini.sec "App", "multi") = SOME "line1\nline2\n\nline4"
        andalso IniDoc.toString (IniDoc.parseWith IniConfig.python pySrc) = pySrc
        andalso oneBytePushEq (IniConfig.python, Byte.stringToBytes pySrc),
        "CPython configparser vector mismatch")

      val pyExtCfg = IniConfig.withInterpolation IniConfig.ExtendedInterpolation IniConfig.python
      val pyExtSrc = "[paths]\nroot = /srv\nbin = ${root}/bin\n[svc]\ncmd = ${paths:bin}/rune\n"
      val pyExtDoc = Ini.parseWith pyExtCfg pyExtSrc
      val () = record (t, "offline.cpython.extended_interp",
        Ini.get (pyExtDoc, Ini.sec "svc", "cmd") = SOME "/srv/bin/rune"
        andalso IniDoc.toString (IniDoc.parseWith pyExtCfg pyExtSrc) = pyExtSrc,
        "CPython ExtendedInterpolation vector mismatch")

      (* Git t1300-config.sh vectors *)
      val gitSrc =
        "[core]\n"
        ^ "\tbare = no\n"
        ^ "\tflag\n"
        ^ "\tbuf = 64k\n"
        ^ "\tcont = ab\\\n"
        ^ "cd\n"
        ^ "\tquoted = \"a\\tb\\nc\\\"d\\\\e\" ; comment\n"
        ^ "[remote \"My\\\"Origin]1\"]\n"
        ^ "\tfetch = +a:b\n"
        ^ "\tfetch = +c:d\n"
        ^ "[Branch.Main]\n"
        ^ "\tremote = origin\n"
      val gitDoc = Ini.parseWith IniConfig.git gitSrc
      val () = record (t, "offline.git.t1300_syntax",
        Ini.getBool (gitDoc, Ini.sec "CORE", "bare") = SOME false
        andalso Ini.getBool (gitDoc, Ini.sec "core", "flag") = SOME true
        andalso Ini.getGitInt (gitDoc, Ini.sec "core", "buf") = SOME (IntInf.fromInt 65536)
        andalso Ini.get (gitDoc, Ini.sec "core", "cont") = SOME "abcd"
        andalso Ini.get (gitDoc, Ini.sec "core", "quoted") = SOME "a\tb\nc\"d\\e"
        andalso Ini.getAll (gitDoc, Ini.subsec ("remote", "My\"Origin]1"), "fetch") = ["+a:b", "+c:d"]
        andalso Ini.get (gitDoc, Ini.subsec ("branch", "main"), "remote") = SOME "origin"
        andalso IniDoc.toString (IniDoc.parseWith IniConfig.git gitSrc) = gitSrc
        andalso oneBytePushEq (IniConfig.git, Byte.stringToBytes gitSrc),
        "Git t1300 vector mismatch")

      (* GLib / Freedesktop keyfile.c vectors *)
      val fdSrc =
        "# Freedesktop test\n"
        ^ "[Desktop Entry]\n"
        ^ "Type=Application\n"
        ^ "Name=Base\n"
        ^ "Name[fr]=French\n"
        ^ "Name[fr_CA]=French CA\n"
        ^ "Name[fr_CA@euro]=French CA Euro\n"
        ^ "Exec=\\s/usr/bin/rune\\t--gui\\\\ok\n"
        ^ "Categories=Development;IDE\\;SML;Utility;\n"
      val fdDoc = Ini.parseWith IniConfig.freedesktop fdSrc
      val de = Ini.sec "Desktop Entry"
      val () = record (t, "offline.glib.keyfile",
        Ini.get (fdDoc, de, "Exec") = SOME " /usr/bin/rune\t--gui\\ok"
        andalso Ini.getList #";" (fdDoc, de, "Categories") = SOME ["Development", "IDE;SML", "Utility"]
        andalso Ini.getLocalized (fdDoc, de, "Name", "fr_CA.UTF-8@euro") = SOME "French CA Euro"
        andalso Ini.getLocalized (fdDoc, de, "Name", "fr_CA.UTF-8") = SOME "French CA"
        andalso Ini.getLocalized (fdDoc, de, "Name", "fr_BE.UTF-8") = SOME "French"
        andalso Ini.getLocalized (fdDoc, de, "Name", "de_DE.UTF-8") = SOME "Base"
        andalso IniDoc.toString (IniDoc.parseWith IniConfig.freedesktop fdSrc) = fdSrc
        andalso oneBytePushEq (IniConfig.freedesktop, Byte.stringToBytes fdSrc),
        "GLib keyfile vector mismatch")

      (* systemd test-conf-parser.c vectors *)
      val sdSrc =
        "[Unit]\n"
        ^ "Description=One \\\n"
        ^ "# skip comment\n"
        ^ "; skip semi\n"
        ^ "Two\n"
        ^ "[Service]\n"
        ^ "ExecStart=/bin/old\n"
        ^ "ExecStart=\n"
        ^ "ExecStart=/bin/new1\n"
        ^ "ExecStart=/bin/new2\n"
      val sdDoc = Ini.parseWith IniConfig.systemd sdSrc
      val () = record (t, "offline.systemd.conf_parser",
        Ini.get (sdDoc, Ini.sec "Unit", "Description") = SOME "One Two"
        andalso Ini.getAll (sdDoc, Ini.sec "Service", "ExecStart") = ["/bin/new1", "/bin/new2"]
        andalso IniDoc.toString (IniDoc.parseWith IniConfig.systemd sdSrc) = sdSrc
        andalso oneBytePushEq (IniConfig.systemd, Byte.stringToBytes sdSrc),
        "systemd conf-parser vector mismatch")

      (* EditorConfig glob & BOM vector *)
      val ecSrc = "\239\187\191root = true\n[[a-z]*.{sml,mlb}]\nindent_size = 2\n"
      val ecDoc = Ini.parseWith IniConfig.editorconfig ecSrc
      val () = record (t, "offline.editorconfig.glob_and_bom",
        Ini.getBool (ecDoc, Ini.Root, "root") = SOME true
        andalso Ini.getInt (ecDoc, Ini.sec "[a-z]*.{sml,mlb}", "indent_size") = SOME 2
        andalso IniDoc.toBytes (IniDoc.parseBytes IniConfig.editorconfig (Byte.stringToBytes ecSrc)) = Byte.stringToBytes ecSrc,
        "EditorConfig vector mismatch")
    in
      ()
    end

  (* ---- 2. External corpus: benhoyt/inih ---- *)
  fun runInihCorpus (t : tally, dir : string) =
    let
      val testsDir = dir ^ "/tests"
    in
      if not (isDir testsDir) then recordSkip (t, "corpus.inih", "not found at " ^ testsDir)
      else
        let
          (* inih default config: = and : delimiters, ; and # comments, inline ; after space, root allowed, multi-line indent *)
          val inihCfg =
            IniConfig.withDelimiters [#"=", #":"]
              (IniConfig.withInlineCommentPrefixes [#";"]
                (IniConfig.withInlineCommentMode IniConfig.InlineAfterSpace
                  (IniConfig.withMultilineMode (IniConfig.IndentContinuation {allowEmptyLines = false})
                    (IniConfig.withAllowRootKeys true
                      (IniConfig.withAllowBom true IniConfig.default)))))
          val inihSingleCfg = IniConfig.withMultilineMode IniConfig.NoMultiline inihCfg

          (* normal.ini *)
          val normalBytes = readBytes (testsDir ^ "/normal.ini")
          val dNorm = Ini.parseBytes inihSingleCfg normalBytes
          val () = record (t, "inih.normal.ini",
            Ini.get (dNorm, Ini.sec "section1", "one") = SOME "This is a test"
            andalso Ini.get (dNorm, Ini.sec "section1", "two") = SOME "1234"
            andalso Ini.get (dNorm, Ini.sec "section 2", "happy") = SOME "4"
            andalso Ini.get (dNorm, Ini.sec "section 2", "sad") = SOME ""
            andalso Ini.get (dNorm, Ini.sec "comment_test", "test1") = SOME "1;2;3"
            andalso Ini.get (dNorm, Ini.sec "comment_test", "test2") = SOME "2;3;4;this won't be a comment, needs whitespace before ';'"
            andalso Ini.get (dNorm, Ini.sec "comment_test", "test;3") = SOME "345"
            andalso Ini.get (dNorm, Ini.sec "comment_test", "test4") = SOME "4#5#6"
            andalso Ini.get (dNorm, Ini.sec "comment_test", "test7") = SOME ""
            andalso Ini.get (dNorm, Ini.sec "comment_test", "test8") = SOME "; not a comment, needs whitespace before ';'"
            andalso Ini.get (dNorm, Ini.sec "colon_tests", "Content-Type") = SOME "text/html"
            andalso Ini.get (dNorm, Ini.sec "colon_tests", "funny1") = SOME "with = equals"
            andalso Ini.get (dNorm, Ini.sec "colon_tests", "funny2") = SOME "with : colons"
            andalso IniDoc.toBytes (IniDoc.parseBytes inihSingleCfg normalBytes) = normalBytes
            andalso oneBytePushEq (inihSingleCfg, normalBytes),
            "inih normal.ini mismatch")

          (* bom.ini *)
          val bomBytes = readBytes (testsDir ^ "/bom.ini")
          val dBom = Ini.parseBytes inihSingleCfg bomBytes
          val () = record (t, "inih.bom.ini",
            Ini.get (dBom, Ini.sec "bom_section", "bom_name") = SOME "bom_value"
            andalso Ini.get (dBom, Ini.sec "bom_section", "key\226\128\156") = SOME "value\226\128\156"
            andalso IniDoc.toBytes (IniDoc.parseBytes inihSingleCfg bomBytes) = bomBytes
            andalso oneBytePushEq (inihSingleCfg, bomBytes),
            "inih bom.ini mismatch")

          (* multi_line.ini *)
          val mlBytes = readBytes (testsDir ^ "/multi_line.ini")
          val dMl = Ini.parseBytes inihCfg mlBytes
          val () = record (t, "inih.multi_line.ini",
            Ini.get (dMl, Ini.sec "section1", "multi") = SOME "this is a\nmulti-line value"
            andalso Ini.get (dMl, Ini.sec "section2", "multi") = SOME "a\nb\nc"
            andalso Ini.get (dMl, Ini.sec "section3", "multi") = SOME "the quick\nbrown fox"
            andalso Ini.get (dMl, Ini.sec "section3", "name") = SOME "bob smith"
            andalso Ini.get (dMl, Ini.sec "section3", "foo") = SOME "bar\nHi World"
            andalso IniDoc.toBytes (IniDoc.parseBytes inihCfg mlBytes) = mlBytes
            andalso oneBytePushEq (inihCfg, mlBytes),
            "inih multi_line.ini mismatch")

          (* duplicate_sections.ini, long_line.ini, long_section.ini *)
          val () = List.app (fn fname =>
            let
              val bs = readBytes (testsDir ^ "/" ^ fname)
              val _ = Ini.parseBytes inihSingleCfg bs
              val cstOk = IniDoc.toBytes (IniDoc.parseBytes inihSingleCfg bs) = bs
              val pushOk = oneBytePushEq (inihSingleCfg, bs)
            in
              record (t, "inih." ^ fname, cstOk andalso pushOk, "CST or push invariance failed")
            end) ["duplicate_sections.ini", "long_line.ini", "long_section.ini"]

          (* no_value.ini *)
          val nvCfg = IniConfig.withValuelessPolicy IniConfig.ValuelessAsNone inihSingleCfg
          val nvBytes = readBytes (testsDir ^ "/no_value.ini")
          val _ = Ini.parseBytes nvCfg nvBytes
          val () = record (t, "inih.no_value.ini",
            IniDoc.toBytes (IniDoc.parseBytes nvCfg nvBytes) = nvBytes
            andalso oneBytePushEq (nvCfg, nvBytes),
            "inih no_value.ini failed")

          (* Invalid files: bad_section.ini, bad_comment.ini *)
          val () = record (t, "inih.bad_section.ini.rejected",
            raisesIni (fn () => Ini.parseBytes inihSingleCfg (readBytes (testsDir ^ "/bad_section.ini"))),
            "bad_section.ini was not rejected")
          val () = record (t, "inih.bad_comment.ini.rejected",
            raisesIni (fn () => Ini.parseBytes inihSingleCfg (readBytes (testsDir ^ "/bad_comment.ini"))),
            "bad_comment.ini was not rejected")
        in
          ()
        end
    end

  (* ---- 3. External corpus: go-ini/ini ---- *)
  fun runGoIniCorpus (t : tally, dir : string) =
    let
      val td = dir ^ "/testdata"
    in
      if not (isDir td) then recordSkip (t, "corpus.go-ini", "not found at " ^ td)
      else
        let
          val goCfg =
            IniConfig.withDelimiters [#"=", #":"]
              (IniConfig.withAllowBom true
                (IniConfig.withAllowRootKeys true IniConfig.default))
          val () = List.app (fn fname =>
            let
              val p = td ^ "/" ^ fname
            in
              if not (exists p) then ()
              else
                let
                  val bs = readBytes p
                  val _ = Ini.parseBytes goCfg bs
                  val cstOk = IniDoc.toBytes (IniDoc.parseBytes goCfg bs) = bs
                  val pushOk = oneBytePushEq (goCfg, bs)
                in
                  record (t, "go-ini." ^ fname, cstOk andalso pushOk, "parse/CST/push failed")
                end
            end) ["UTF-8-BOM.ini", "UTF-16-BE-BOM.ini", "UTF-16-LE-BOM.ini", "minimal.ini"]
          val goMlCfg = IniConfig.withMultilineMode (IniConfig.IndentContinuation {allowEmptyLines = true}) goCfg
          val () = List.app (fn fname =>
            let
              val p = td ^ "/" ^ fname
            in
              if not (exists p) then ()
              else
                let
                  val bs = readBytes p
                  val _ = Ini.parseBytes goMlCfg bs
                  val cstOk = IniDoc.toBytes (IniDoc.parseBytes goMlCfg bs) = bs
                in
                  record (t, "go-ini." ^ fname, cstOk, "multiline parse/CST failed")
                end
            end) ["multiline.ini", "multiline_eof.ini"]
        in
          ()
        end
    end

  (* ---- 4. External corpus: editorconfig-core-test/parser ---- *)
  fun runEditorConfigCorpus (t : tally, dir : string) =
    let
      val pd = dir ^ "/parser"
    in
      if not (isDir pd) then recordSkip (t, "corpus.editorconfig", "not found at " ^ pd)
      else
        let
          val files = [
            "basic.in", "bom.in", "comments.in", "comments_and_newlines.in",
            "comments_only.in", "crlf.in", "empty.in", "empty_values.in",
            "leading_slash.in", "limits.in", "newlines_only.in", "whitespace.in"
          ]
        in
          List.app (fn fname =>
            let
              val p = pd ^ "/" ^ fname
            in
              if not (exists p) then ()
              else
                let
                  val bs = readBytes p
                  val _ = Ini.parseBytes IniConfig.editorconfig bs
                  val cstOk = IniDoc.toBytes (IniDoc.parseBytes IniConfig.editorconfig bs) = bs
                  val pushOk = oneBytePushEq (IniConfig.editorconfig, bs)
                in
                  record (t, "editorconfig." ^ fname, cstOk andalso pushOk, "parse/CST/push failed")
                end
            end) files
        end
    end

  (* ---- 5. External corpus: pyscaffold/configupdater ---- *)
  fun runConfigUpdaterCorpus (t : tally, dir : string) =
    let
      val cfgFile = dir ^ "/tests/test_setup.cfg"
    in
      if not (exists cfgFile) then recordSkip (t, "corpus.configupdater", "not found at " ^ cfgFile)
      else
        let
          val bs = readBytes cfgFile
          val d0 = IniDoc.parseBytes IniConfig.python bs
          val idOk = IniDoc.toBytes d0 = bs
          val pushOk = oneBytePushEq (IniConfig.python, bs)
          val d1 = IniDoc.set (d0, Ini.sec "metadata", "license", "apache2")
          val st = IniDoc.diffStats d1
          val pctOk = #rewrittenNodes st = 1 andalso #preservedBytes st * 100 >= #totalBytes st * 95
          val valOk = IniDoc.get (d1, IniPath.parse "metadata.license") = SOME "apache2"
                      andalso IniDoc.get (d1, IniPath.parse "options.package_dir") = SOME "\n=src"
        in
          record (t, "configupdater.test_setup.cfg",
            idOk andalso pushOk andalso pctOk andalso valOk,
            "ConfigUpdater test_setup.cfg identity or surgical update mismatch")
        end
    end

  (* ---- 6. Five Pre-Installed Live Host Oracles ---- *)

  fun runOraclePythonConfigParser (t : tally, configUpdaterDir : string) =
    if not (hasTool "python3") then recordSkip (t, "oracle.python.configparser", "python3 missing")
    else
      let
        val sampleBasic =
          "[DEFAULT]\nbase = /opt\nmode : fast\n\n[App]\nbin = %(base)s/bin\nnotes = alpha\n  # skip\n  beta\n\n  delta\n"
        val pyBasicFile = mkTmpFile "_py_basic.ini"
        val () = writeText (pyBasicFile, sampleBasic)
        val (st1, out1) = runShell (
          "python3 -c " ^ shQuote (
            "import configparser, json, sys; cp = configparser.ConfigParser(); "
            ^ "cp.read(sys.argv[1], encoding='utf-8'); "
            ^ "print(json.dumps({s: {k: cp[s][k] for k in cp[s]} for s in cp.sections()}, sort_keys=True))"
          ) ^ " " ^ shQuote pyBasicFile)
        val () = OS.FileSys.remove pyBasicFile handle _ => ()
        val runeBasic = Ini.parseWith IniConfig.python sampleBasic
        val okBasic =
          st1 = 0
          andalso (let
                     val j = Json.decode (trim out1)
                     val appObj = valOf (Json.member ("App", j))
                   in
                     Json.member ("bin", appObj) = SOME (Json.String (valOf (Ini.get (runeBasic, Ini.sec "App", "bin"))))
                     andalso Json.member ("mode", appObj) = SOME (Json.String (valOf (Ini.get (runeBasic, Ini.sec "App", "mode"))))
                     andalso Json.member ("notes", appObj) = SOME (Json.String (valOf (Ini.get (runeBasic, Ini.sec "App", "notes"))))
                   end handle _ => false)
        val () = record (t, "oracle.python3.configparser.basic", okBasic, "output=" ^ out1)

        val sampleExt =
          "[paths]\nhome = /srv\ndata = ${home}/data\n[svc]\nlog = ${paths:data}/log\nprice = $$50\n"
        val pyExtFile = mkTmpFile "_py_ext.ini"
        val () = writeText (pyExtFile, sampleExt)
        val (st2, out2) = runShell (
          "python3 -c " ^ shQuote (
            "import configparser, json, sys; cp = configparser.ConfigParser(interpolation=configparser.ExtendedInterpolation()); "
            ^ "cp.read(sys.argv[1], encoding='utf-8'); "
            ^ "print(json.dumps({s: {k: cp[s][k] for k in cp[s]} for s in cp.sections()}, sort_keys=True))"
          ) ^ " " ^ shQuote pyExtFile)
        val () = OS.FileSys.remove pyExtFile handle _ => ()
        val extCfg = IniConfig.withInterpolation IniConfig.ExtendedInterpolation IniConfig.python
        val runeExt = Ini.parseWith extCfg sampleExt
        val okExt =
          st2 = 0
          andalso (let
                     val j = Json.decode (trim out2)
                     val svcObj = valOf (Json.member ("svc", j))
                   in
                     Json.member ("log", svcObj) = SOME (Json.String (valOf (Ini.get (runeExt, Ini.sec "svc", "log"))))
                     andalso Json.member ("price", svcObj) = SOME (Json.String (valOf (Ini.get (runeExt, Ini.sec "svc", "price"))))
                   end handle _ => false)
        val () = record (t, "oracle.python3.configparser.extended", okExt, "output=" ^ out2)

        (* Also cross-check ConfigUpdater test_setup.cfg live against CPython 3.12 configparser if present *)
        val setupPath = configUpdaterDir ^ "/tests/test_setup.cfg"
        val () =
          if exists setupPath then
            let
              val (st3, out3) = runShell (
                "python3 -c " ^ shQuote (
                  "import configparser, json, sys; cp = configparser.ConfigParser(); "
                  ^ "cp.read(sys.argv[1], encoding='utf-8'); "
                  ^ "print(json.dumps({s: {k: cp[s][k] for k in cp[s]} for s in cp.sections()}, sort_keys=True))"
                ) ^ " " ^ shQuote setupPath)
              val rDoc = Ini.parseFile IniConfig.python setupPath
              val okSetup =
                st3 = 0
                andalso (let
                           val j = Json.decode (trim out3)
                           val metaObj = valOf (Json.member ("metadata", j))
                           val optObj = valOf (Json.member ("options", j))
                         in
                           Json.member ("name", metaObj) = SOME (Json.String (valOf (Ini.get (rDoc, Ini.sec "metadata", "name"))))
                           andalso Json.member ("classifiers", metaObj) = SOME (Json.String (valOf (Ini.get (rDoc, Ini.sec "metadata", "classifiers"))))
                           andalso Json.member ("package_dir", optObj) = SOME (Json.String (valOf (Ini.get (rDoc, Ini.sec "options", "package_dir"))))
                         end handle _ => false)
            in
              record (t, "oracle.python3.configparser.test_setup_cfg", okSetup, "mismatch vs CPython on test_setup.cfg")
            end
          else ()
      in
        ()
      end

  fun runOracleGitConfig (t : tally) =
    if not (hasTool "git") then recordSkip (t, "oracle.git.config", "git missing")
    else
      let
        val gitSrc =
          "[core]\n"
          ^ "\tbare = false\n"
          ^ "\tautocrlf\n"
          ^ "\tpackedGitLimit = 256m\n"
          ^ "\tcont = foo\\\n"
          ^ "bar\n"
          ^ "\tmixed = a\"b # keep\"c # drop\n"
          ^ "[remote \"Origin\"]\n"
          ^ "\turl = https://example.com/a.git\n"
          ^ "\tfetch = +refs/heads/*:refs/remotes/origin/*\n"
          ^ "\tfetch = +refs/tags/*:refs/tags/*\n"
          ^ "[remote \"Sub\\\"B]C\"]\n"
          ^ "\turl = ssh://git@host/repo.git\n"
          ^ "[Branch.Main]\n"
          ^ "\tmerge = refs/heads/main\n"
        val f = mkTmpFile "_git.conf"
        val () = writeText (f, gitSrc)
        val (st1, out1) = runShell (
          "python3 -c " ^ shQuote (
            "import subprocess, json, sys; "
            ^ "raw = subprocess.check_output(['git', 'config', '--file', sys.argv[1], '--list', '--null']); "
            ^ "items = [x.decode('utf-8') for x in raw.split(b'\\x00') if x]; "
            ^ "lim = subprocess.check_output(['git', 'config', '--file', sys.argv[1], '--type=int', 'core.packedgitlimit']).decode().strip(); "
            ^ "ac = subprocess.check_output(['git', 'config', '--file', sys.argv[1], '--type=bool', 'core.autocrlf']).decode().strip(); "
            ^ "print(json.dumps({'items': items, 'lim': lim, 'ac': ac}))"
          ) ^ " " ^ shQuote f)
        val rDoc = Ini.parseWith IniConfig.git gitSrc
        val okGit =
          st1 = 0
          andalso (let
                     val j = Json.decode (trim out1)
                     val limOk = Json.member ("lim", j) = SOME (Json.String (IntInf.toString (valOf (Ini.getGitInt (rDoc, Ini.sec "core", "packedgitlimit")))))
                     val acOk = Json.member ("ac", j) = SOME (Json.String (if valOf (Ini.getBool (rDoc, Ini.sec "core", "autocrlf")) then "true" else "false"))
                     val items = case Json.member ("items", j) of SOME (Json.Array xs) => xs | _ => []
                     fun hasPair (k, v) = List.exists (fn Json.String s => s = k ^ "\n" ^ v | _ => false) items
                   in
                     limOk andalso acOk
                     andalso hasPair ("core.cont", valOf (Ini.get (rDoc, Ini.sec "core", "cont")))
                     andalso hasPair ("core.mixed", valOf (Ini.get (rDoc, Ini.sec "core", "mixed")))
                     andalso hasPair ("remote.Origin.url", valOf (Ini.get (rDoc, Ini.subsec ("remote", "Origin"), "url")))
                     andalso hasPair ("remote.Sub\"B]C.url", valOf (Ini.get (rDoc, Ini.subsec ("remote", "Sub\"B]C"), "url")))
                     andalso hasPair ("branch.main.merge", valOf (Ini.get (rDoc, Ini.subsec ("branch", "main"), "merge")))
                   end handle _ => false)
        val () = record (t, "oracle.git.config.parse_and_types", okGit, "output=" ^ out1)

        (* Live surgical edit oracle: edit with IniDoc AND verify git reads the exact updated value + untouched comments! *)
        val edited = IniDoc.set (IniDoc.parseWith IniConfig.git gitSrc, Ini.subsec ("remote", "Origin"), "url", "https://rune.dev/new.git")
        val f2 = mkTmpFile "_git_edited.conf"
        val () = IniDoc.writeFile f2 edited
        val (st2, out2) = runShell ("git config --file " ^ shQuote f2 ^ " --get remote.Origin.url")
        val () = OS.FileSys.remove f handle _ => ()
        val () = OS.FileSys.remove f2 handle _ => ()
        val () = record (t, "oracle.git.config.surgical_edit",
          st2 = 0 andalso trim out2 = "https://rune.dev/new.git"
          andalso String.isSubstring "# drop\n" (IniDoc.toString edited),
          "git edit verification failed: " ^ out2)
      in
        ()
      end

  fun runOracleGLibKeyFile (t : tally) =
    let
      val (probeSt, _) = runShell "python3 -c 'import gi; gi.require_version(\"GLib\", \"2.0\"); from gi.repository import GLib' >/dev/null 2>&1"
    in
      if probeSt <> 0 then recordSkip (t, "oracle.glib.keyfile", "GLib GI bindings absent")
      else
        let
          val src =
            "# Freedesktop Desktop Entry\n"
            ^ "[Desktop Entry]\n"
            ^ "Type=Application\n"
            ^ "Name=Rune\n"
            ^ "Name[sr]=Serb\n"
            ^ "Name[sr@latin]=SerbLat\n"
            ^ "Name[sr_RS]=SerbRS\n"
            ^ "Name[sr_RS@latin]=SerbRSLat\n"
            ^ "Comment=\\sLead\\nLine2\\tTab\\\\Back\n"
            ^ "MimeType=text/plain;text/x-sml\\;v2;application/x-rune;\n"
          val f = mkTmpFile "_glib.desktop"
          val () = writeText (f, src)
          val (st, out) = runShell (
            "python3 -c " ^ shQuote (
              "import gi, json, sys; gi.require_version('GLib', '2.0'); from gi.repository import GLib; "
              ^ "data = open(sys.argv[1], 'rb').read(); "
              ^ "kf = GLib.KeyFile.new(); "
              ^ "kf.load_from_data(data.decode('utf-8'), len(data), GLib.KeyFileFlags.KEEP_COMMENTS | GLib.KeyFileFlags.KEEP_TRANSLATIONS); "
              ^ "print(json.dumps({"
              ^ "'comment': kf.get_string('Desktop Entry', 'Comment'), "
              ^ "'mime': kf.get_string_list('Desktop Entry', 'MimeType'), "
              ^ "'loc1': kf.get_locale_string('Desktop Entry', 'Name', 'sr_RS.UTF-8@latin'), "
              ^ "'loc2': kf.get_locale_string('Desktop Entry', 'Name', 'sr_RS.UTF-8'), "
              ^ "'loc3': kf.get_locale_string('Desktop Entry', 'Name', 'sr_BA.UTF-8@latin'), "
              ^ "'loc4': kf.get_locale_string('Desktop Entry', 'Name', 'sr_ME.UTF-8'), "
              ^ "'loc5': kf.get_locale_string('Desktop Entry', 'Name', 'ja_JP.UTF-8')"
              ^ "}))"
            ) ^ " " ^ shQuote f)
          val () = OS.FileSys.remove f handle _ => ()
          val rDoc = Ini.parseWith IniConfig.freedesktop src
          val de = Ini.sec "Desktop Entry"
          val ok =
            st = 0
            andalso (let
                       val j = Json.decode (trim out)
                       val cOk = Json.member ("comment", j) = SOME (Json.String (valOf (Ini.get (rDoc, de, "Comment"))))
                       val mOk = Json.member ("mime", j) = SOME (Json.Array (List.map Json.String (valOf (Ini.getList #";" (rDoc, de, "MimeType")))))
                       val l1 = Json.member ("loc1", j) = SOME (Json.String (valOf (Ini.getLocalized (rDoc, de, "Name", "sr_RS.UTF-8@latin"))))
                       val l2 = Json.member ("loc2", j) = SOME (Json.String (valOf (Ini.getLocalized (rDoc, de, "Name", "sr_RS.UTF-8"))))
                       val l3 = Json.member ("loc3", j) = SOME (Json.String (valOf (Ini.getLocalized (rDoc, de, "Name", "sr_BA.UTF-8@latin"))))
                       val l4 = Json.member ("loc4", j) = SOME (Json.String (valOf (Ini.getLocalized (rDoc, de, "Name", "sr_ME.UTF-8"))))
                       val l5 = Json.member ("loc5", j) = SOME (Json.String (valOf (Ini.getLocalized (rDoc, de, "Name", "ja_JP.UTF-8"))))
                     in
                       cOk andalso mOk andalso l1 andalso l2 andalso l3 andalso l4 andalso l5
                     end handle _ => false)
        in
          record (t, "oracle.glib.keyfile.differential", ok, "output=" ^ out)
        end
    end

  fun runOraclePhp (t : tally) =
    if not (hasTool "php") then recordSkip (t, "oracle.php.parse_ini", "php missing")
    else
      let
        val src =
          "; php.ini test\n"
          ^ "[s]\n"
          ^ "msg = \"line1\nline2\" ; inline\n"
          ^ "flag = Off\n"
          ^ "port = 8080\n"
          ^ "arr[] = x\n"
          ^ "arr[] = y\n"
          ^ "map[k] = v\n"
        val f = mkTmpFile "_php.ini"
        val () = writeText (f, src)
        val (st, out) = runShell (
          "php -r " ^ shQuote (
            "$a = parse_ini_file($argv[1], true, INI_SCANNER_TYPED); echo json_encode($a);"
          ) ^ " -- " ^ shQuote f)
        val () = OS.FileSys.remove f handle _ => ()
        val rDoc = Ini.parseWith IniConfig.php src
        val s = Ini.sec "s"
        val ok =
          st = 0
          andalso (let
                     val j = Json.decode (trim out)
                     val sObj = valOf (Json.member ("s", j))
                     val msgOk = Json.member ("msg", sObj) = SOME (Json.String (valOf (Ini.get (rDoc, s, "msg"))))
                     val flagOk = Json.member ("flag", sObj) = SOME (Json.Bool (valOf (Ini.getBool (rDoc, s, "flag"))))
                     val portOk = Json.member ("port", sObj) = SOME (Json.Number (Int.toString (valOf (Ini.getInt (rDoc, s, "port")))))
                     val arrVals = List.mapPartial (fn e => if #key e = "arr" andalso #arrayKey e = SOME IniStream.ArrayPush then #value e else NONE) (Ini.entries (rDoc, s))
                     val arrOk = Json.member ("arr", sObj) = SOME (Json.Array (List.map Json.String arrVals))
                     val mapVal = List.find (fn e => #key e = "map" andalso #arrayKey e = SOME (IniStream.ArrayAssoc "k")) (Ini.entries (rDoc, s))
                     val mapOk =
                       case (Json.member ("map", sObj), mapVal) of
                         (SOME mObj, SOME e) => Json.member ("k", mObj) = SOME (Json.String (valOf (#value e)))
                       | _ => false
                   in
                     msgOk andalso flagOk andalso portOk andalso arrOk andalso mapOk
                   end handle _ => false)
      in
        record (t, "oracle.php.parse_ini_typed", ok, "output=" ^ out)
      end

  fun runOraclePythonIniconfig (t : tally) =
    let
      val (probeSt, _) = runShell "python3 -c 'import iniconfig' >/dev/null 2>&1"
    in
      if probeSt <> 0 then recordSkip (t, "oracle.python.iniconfig", "iniconfig missing")
      else
        let
          val src = "[pytest]\naddopts = -q\n  -ra\nminversion = 7.0\n"
          val f = mkTmpFile "_pytest.ini"
          val () = writeText (f, src)
          val (st, out) = runShell (
            "python3 -c " ^ shQuote (
              "import iniconfig, json, sys; c = iniconfig.IniConfig(sys.argv[1]); "
              ^ "print(json.dumps({s: dict(c[s].items()) for s in c.sections}))"
            ) ^ " " ^ shQuote f)
          val () = OS.FileSys.remove f handle _ => ()
          val cfg = IniConfig.withInterpolation IniConfig.NoInterpolation IniConfig.python
          val rDoc = Ini.parseWith cfg src
          val ps = Ini.sec "pytest"
          val ok =
            st = 0
            andalso (let
                       val j = Json.decode (trim out)
                       val pObj = valOf (Json.member ("pytest", j))
                     in
                       Json.member ("addopts", pObj) = SOME (Json.String (valOf (Ini.get (rDoc, ps, "addopts"))))
                       andalso Json.member ("minversion", pObj) = SOME (Json.String (valOf (Ini.get (rDoc, ps, "minversion"))))
                     end handle _ => false)
        in
          record (t, "oracle.python.iniconfig", ok, "output=" ^ out)
        end
    end

  val allGroups = [
    "offline", "inih", "go-ini", "editorconfig", "configupdater",
    "oracle-python", "oracle-git", "oracle-glib", "oracle-php", "oracle-iniconfig"
  ]

  fun run (args : string list) : unit =
    let
      val inihDir = ref "/tmp/opencode/inih"
      val goIniDir = ref "/tmp/opencode/go-ini"
      val ecDir = ref "/tmp/opencode/editorconfig-core-test"
      val cuDir = ref "/tmp/opencode/configupdater"
      val noOracle = ref false
      val only = ref (NONE : string option)
      val listMode = ref false

      fun parseArgs [] = ()
        | parseArgs ("--inih" :: d :: rest) = (inihDir := d; parseArgs rest)
        | parseArgs ("--go-ini" :: d :: rest) = (goIniDir := d; parseArgs rest)
        | parseArgs ("--editorconfig" :: d :: rest) = (ecDir := d; parseArgs rest)
        | parseArgs ("--configupdater" :: d :: rest) = (cuDir := d; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = (noOracle := true; parseArgs rest)
        | parseArgs ("--only" :: c :: rest) = (only := SOME c; parseArgs rest)
        | parseArgs ("--list" :: rest) = (listMode := true; parseArgs rest)
        | parseArgs (_ :: rest) = parseArgs rest

      val () = parseArgs args
    in
      if !listMode then
        List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val t = newTally ()
          fun want name =
            case !only of
              NONE => true
            | SOME target => target = name
          val () = if want "offline" then runOfflineVectors t else ()
          val () = if want "inih" then runInihCorpus (t, !inihDir) else ()
          val () = if want "go-ini" then runGoIniCorpus (t, !goIniDir) else ()
          val () = if want "editorconfig" then runEditorConfigCorpus (t, !ecDir) else ()
          val () = if want "configupdater" then runConfigUpdaterCorpus (t, !cuDir) else ()
          val () =
            if not (!noOracle) then
              (if want "oracle-python" then runOraclePythonConfigParser (t, !cuDir) else ();
               if want "oracle-git" then runOracleGitConfig t else ();
               if want "oracle-glib" then runOracleGLibKeyFile t else ();
               if want "oracle-php" then runOraclePhp t else ();
               if want "oracle-iniconfig" then runOraclePythonIniconfig t else ())
            else ()
          val p = !(#passed t)
          val f = !(#failed t)
          val total = p + f
        in
          if f = 0 then
            print ("PASS iniconf: " ^ Int.toString p ^ "/" ^ Int.toString total ^ " passed (0 failed)\n")
          else
            (print ("FAIL iniconf: " ^ Int.toString p ^ "/" ^ Int.toString total ^ " passed (" ^ Int.toString f ^ " failed)\n");
             OS.Process.exit OS.Process.failure)
        end
    end
end
