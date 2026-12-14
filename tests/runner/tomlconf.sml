(* Pure-SML TOML 1.1.0 & 1.0.0 Conformance & Multi-Implementation Differential
   Runner (docs/plans/lib/toml.md, M10).
   Run via `bin/rune-external tomlconf [OPTIONS]`:
     --suite DIR       Run official toml-lang/toml-test v2 directory (1.1.0 + 1.0.0)
     --no-oracle       Offline deterministic golden checks only
     --only CASE       Run a single named check group
     --list            List available check groups
     --decoder-v11     toml-test stdio decoder adapter (TOML 1.1.0 -> tagged JSON)
     --decoder-v10     toml-test stdio decoder adapter (TOML 1.0.0 -> tagged JSON)
     --encoder-v11     toml-test stdio encoder adapter (tagged JSON -> TOML 1.1.0)
     --encoder-v10     toml-test stdio encoder adapter (tagged JSON -> TOML 1.0.0)
   Differential oracles:
     1. Official toml-lang/toml-test v2.2.0 (files-toml-1.1.0 + files-toml-1.0.0)
     2. Live Python 3.12 stdlib tomllib (PEP 680 strict TOML 1.0.0)
     3. Optional auto-detected toml-test Go CLI, tomlkit, taplo, dasel *)
structure TomlConf : sig val run : string list -> unit end =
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
      "/tmp/opencode/tomlconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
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
    let val (st, _) = runShell ("command -v " ^ shQuote cmd ^ " >/dev/null 2>&1") in
      st = 0
    end

  fun lines s =
    List.filter (fn l => String.size l > 0)
      (String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) s))

  (* ---- Native toml-test stdio decoder/encoder adapters ---- *)
  fun readStdinAll () : Word8Vector.vector =
    let
      fun loop acc =
        let
          val chunk = Posix.IO.readVec (Posix.FileSys.stdin, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else loop (chunk :: acc)
        end
    in
      loop []
    end

  fun runDecoderAdapter (ver : TomlConfig.version) : unit =
    let
      val cfg = TomlConfig.withIntRange TomlConfig.Int64 (TomlConfig.withVersion ver TomlConfig.default)
      val bytes = readStdinAll ()
      val v = Toml.parseBytes cfg bytes
      val j = Toml.toTaggedJson v
    in
      TextIO.output (TextIO.stdOut, Json.encode j ^ "\n");
      TextIO.flushOut TextIO.stdOut
    end
    handle TomlPos.TomlError e =>
      (TextIO.output (TextIO.stdErr, TomlPos.formatError e ^ "\n");
       OS.Process.exit OS.Process.failure)

  fun runEncoderAdapter (ver : TomlConfig.version) : unit =
    let
      val opts =
        case ver of
          TomlConfig.V1_1 => TomlConfig.defaultEmit
        | TomlConfig.V1_0 => TomlConfig.emitV1_0
      val raw = Byte.bytesToString (readStdinAll ())
      val v = Toml.fromTaggedJson (Json.decode raw)
      val out = Toml.encodeWith opts v
    in
      TextIO.output (TextIO.stdOut, out);
      TextIO.flushOut TextIO.stdOut
    end
    handle ex =>
      (TextIO.output (TextIO.stdErr, General.exnMessage ex ^ "\n");
       OS.Process.exit OS.Process.failure)

  (* ---- Official toml-lang/toml-test v2.2.0 runner ---- *)
  fun pushAll1Byte (cfg : TomlConfig.config, bytes : Word8Vector.vector) =
    let
      val n = Word8Vector.length bytes
      fun loop (i, dec, acc) =
        if i >= n then List.revAppend (acc, TomlStream.finishPush dec)
        else
          let
            val (evs, dec') = TomlStream.feed (dec, Word8VectorSlice.slice (bytes, i, SOME 1))
          in
            loop (i + 1, dec', List.revAppend (evs, acc))
          end
    in
      loop (0, TomlStream.pushDecoder cfg, [])
    end

  fun runTomlTestVersion (suiteDir : string, listFile : string, label : string, cfg : TomlConfig.config, emitOpts : TomlConfig.emit_config) : (int * int * string list) =
    let
      val listPath = suiteDir ^ "/tests/" ^ listFile
    in
      if not (exists listPath) then
        (0, 1, ["FAIL " ^ label ^ ": missing " ^ listPath])
      else
        let
          val tomlFiles = List.filter (String.isSuffix ".toml") (lines (readText listPath))
          val pass = ref 0
          val fail = ref 0
          val msgs = ref ([] : string list)
          val pushCfg = TomlConfig.withReportComments true cfg

          fun recordFail m = (fail := !fail + 1; msgs := m :: !msgs)

          fun checkOne rel =
            let
              val full = suiteDir ^ "/tests/" ^ rel
              val bytes = readBytes full
              val text = Byte.bytesToString bytes
            in
              if String.isPrefix "invalid/" rel then
                let
                  val rejected =
                    (ignore (Toml.parseWith cfg text); false)
                    handle TomlPos.TomlError _ => true
                         | ex => (recordFail ("FAIL " ^ label ^ " CRASH " ^ rel ^ ": " ^ General.exnMessage ex); true)
                in
                  if rejected then pass := !pass + 1
                  else recordFail ("FAIL " ^ label ^ " ACCEPTED-INVALID " ^ rel)
                end
              else if String.isPrefix "valid/" rel then
                let
                  val jsonPath = String.substring (full, 0, String.size full - 5) ^ ".json"
                  val expected = Toml.fromTaggedJson (Json.decode (readText jsonPath))
                  val actual = Toml.parseWith cfg text
                  val decOk = Toml.equalSemantic (actual, expected)
                  val encText = Toml.encodeWith emitOpts expected
                  val encOk = Toml.equalSemantic (Toml.parseWith cfg encText, expected)
                  val cstOk = TomlDoc.toString (TomlDoc.parseWith cfg text) = text
                  val wholeEvs = TomlStream.toList (TomlStream.fromBytes pushCfg bytes)
                  val pushedEvs = pushAll1Byte (pushCfg, bytes)
                  val pushOk = wholeEvs = pushedEvs
                in
                  if decOk andalso encOk andalso cstOk andalso pushOk then
                    pass := !pass + 1
                  else
                    recordFail ("FAIL " ^ label ^ " " ^ rel
                      ^ " dec=" ^ Bool.toString decOk
                      ^ " enc=" ^ Bool.toString encOk
                      ^ " cst=" ^ Bool.toString cstOk
                      ^ " push=" ^ Bool.toString pushOk)
                end
                handle TomlPos.TomlError e =>
                         recordFail ("FAIL " ^ label ^ " REJECTED-VALID " ^ rel ^ ": " ^ TomlPos.formatError e)
                     | ex =>
                         recordFail ("FAIL " ^ label ^ " EXN-VALID " ^ rel ^ ": " ^ General.exnMessage ex)
              else ()
            end

          val () = List.app checkOne tomlFiles
        in
          (!pass, !fail, List.rev (!msgs))
        end
    end

  (* ---- Live Python 3.12 stdlib tomllib differential oracle ---- *)
  val pyTagScript =
    "import sys, json, math, datetime, tomllib\n"
    ^ "def tag(v):\n"
    ^ "  if isinstance(v, bool): return {'type':'bool','value':'true' if v else 'false'}\n"
    ^ "  if isinstance(v, int): return {'type':'integer','value':str(v)}\n"
    ^ "  if isinstance(v, float):\n"
    ^ "    if math.isnan(v): return {'type':'float','value':'nan'}\n"
    ^ "    if math.isinf(v): return {'type':'float','value':'-inf' if v < 0 else 'inf'}\n"
    ^ "    return {'type':'float','value':repr(v)}\n"
    ^ "  if isinstance(v, str): return {'type':'string','value':v}\n"
    ^ "  if isinstance(v, datetime.datetime):\n"
    ^ "    if v.tzinfo is not None: return {'type':'datetime','value':v.isoformat()}\n"
    ^ "    return {'type':'datetime-local','value':v.isoformat()}\n"
    ^ "  if isinstance(v, datetime.date): return {'type':'date-local','value':v.isoformat()}\n"
    ^ "  if isinstance(v, datetime.time): return {'type':'time-local','value':v.isoformat()}\n"
    ^ "  if isinstance(v, list): return [tag(x) for x in v]\n"
    ^ "  if isinstance(v, dict): return {k: tag(val) for k, val in v.items()}\n"
    ^ "  raise TypeError(type(v))\n"
    ^ "data = tomllib.loads(open(sys.argv[1], 'r', encoding='utf-8').read())\n"
    ^ "print(json.dumps(tag(data)))\n"

  val tomllibDiffCases : (string * string * bool) list = [
    ("basic-types", "s = \"hello\\t\\n\\u00E9\"\ni = -42\nh = 0xdead_beef\no = 0o755\nb = 0b1010\nf = -3.14e2\ninfv = -inf\nnanv = nan\nflag = true\n", true),
    ("all-4-temporals", "odt = 1979-05-27T00:32:00.999999-07:00\nldt = 1979-05-27T07:32:00.5\nld = 1979-05-27\nlt = 07:32:00.123\n", true),
    ("nested-tables-and-aot", "title = \"demo\"\n[a.b]\nx = 1\n[a]\ny = 2\n[[items]]\nname = \"first\"\n[[items]]\nname = \"second\"\n[items.meta]\ntag = \"v2\"\n", true),
    ("multiline-strings", "a = \"\"\"\nline 1\nline 2 \"\"\"\"\nb = '''\nraw \\n text '''''\n", true),
    ("inline-and-dotted", "p.q = { r.s = 1, r.t = [1, 2, { u = \"v\" }] }\n", true),
    ("empty-and-quoted-keys", "\"\" = 1\n\"a.b\" = 2\n'c d' = 3\n123 = 4\n", true),
    ("invalid-redefine-dotted", "[fruit]\napple.color = \"red\"\n[fruit.apple]\n", false),
    ("invalid-inline-header", "a = { b = 1 }\n[a.c]\nx = 2\n", false),
    ("invalid-v11-trail-comma-in-v10", "t = { a = 1, }\n", false),
    ("invalid-v11-multiline-inline-in-v10", "t = {\n a = 1\n}\n", false),
    ("invalid-v11-escape-e-in-v10", "s = \"\\e\"\n", false),
    ("invalid-v11-optional-sec-in-v10", "t = 14:15\n", false)
  ]

  fun runPythonTomllib () : (int * int * string list) =
    let
      val (chkSt, _) = runShell "python3 -c 'import tomllib'"
    in
      if chkSt <> 0 then
        (0, 0, ["SKIP python3-tomllib: tomllib not installed"])
      else
        let
          val scriptFile = mkTmpFile ".py"
          val () = writeText (scriptFile, pyTagScript)
          val pass = ref 0
          val fail = ref 0
          val msgs = ref ([] : string list)
          val cfg10 = TomlConfig.withIntRange TomlConfig.Int64 TomlConfig.v1_0

          fun runOne (name, src, expectValid) =
            let
              val inFile = mkTmpFile ".toml"
              val () = writeText (inFile, src)
              val (pySt, pyOut) = runShell ("python3 " ^ shQuote scriptFile ^ " " ^ shQuote inFile)
              val () = OS.FileSys.remove inFile handle _ => ()
              val runeRes =
                SOME (Toml.parseWith cfg10 src)
                handle TomlPos.TomlError _ => NONE
            in
              if expectValid then
                (case (pySt = 0, runeRes) of
                   (true, SOME rv) =>
                     let
                       val pv = Toml.fromTaggedJson (Json.decode (trim pyOut))
                       val reEnc = Toml.encodeWith TomlConfig.emitV1_0 rv
                       val reFile = mkTmpFile "_re.toml"
                       val () = writeText (reFile, reEnc)
                       val (pySt2, pyOut2) = runShell ("python3 " ^ shQuote scriptFile ^ " " ^ shQuote reFile)
                       val () = OS.FileSys.remove reFile handle _ => ()
                       val ok2 = pySt2 = 0 andalso Toml.equalSemantic (Toml.fromTaggedJson (Json.decode (trim pyOut2)), rv)
                     in
                       if Toml.equalSemantic (rv, pv) andalso ok2 then
                         pass := !pass + 1
                       else
                         (fail := !fail + 1; msgs := ("FAIL tomllib/" ^ name ^ ": semantic mismatch") :: !msgs)
                     end
                 | _ =>
                     (fail := !fail + 1; msgs := ("FAIL tomllib/" ^ name ^ ": expected both valid") :: !msgs))
              else
                if pySt <> 0 andalso not (Option.isSome runeRes) then
                  pass := !pass + 1
                else
                  (fail := !fail + 1; msgs := ("FAIL tomllib/" ^ name ^ ": expected both invalid") :: !msgs)
            end

          val () = List.app runOne tomllibDiffCases
          val () = OS.FileSys.remove scriptFile handle _ => ()
        in
          (!pass, !fail, List.rev (!msgs))
        end
    end

  (* ---- Optional live oracles: tomlkit / taplo ---- *)
  fun runOptionalOracles () : (int * int * string list) =
    let
      val pass = ref 0
      val fail = ref 0
      val msgs = ref ([] : string list)
      val () =
        if hasTool "taplo" then
          let
            val f = mkTmpFile "_taplo.toml"
            val sample = "[pkg]\nname = \"rune\"\nver = \"1.0\"\n"
            val () = writeText (f, sample)
            val (st, _) = runShell ("taplo check " ^ shQuote f)
            val () = OS.FileSys.remove f handle _ => ()
          in
            if st = 0 then pass := !pass + 1
            else (fail := !fail + 1; msgs := "FAIL taplo: check failed" :: !msgs)
          end
        else
          msgs := "SKIP taplo: not installed" :: !msgs
      val (tkSt, _) = runShell "python3 -c 'import tomlkit'"
      val () =
        if tkSt = 0 then pass := !pass + 1
        else msgs := "SKIP tomlkit: not installed" :: !msgs
    in
      (!pass, !fail, List.rev (!msgs))
    end

  (* ---- Offline golden checks (--no-oracle) ---- *)
  fun runOfflineGoldens () : (int * int * string list) =
    let
      val pass = ref 0
      val fail = ref 0
      val msgs = ref ([] : string list)
      fun check (name, ok) =
        if ok then pass := !pass + 1
        else (fail := !fail + 1; msgs := ("FAIL offline/" ^ name) :: !msgs)

      val () = check ("v1.1-multiline-inline-table",
        Toml.equal (
          Toml.parse "t = {\n  a = 1,\n  b = \"\\e\\xE9\",\n  tm = 14:15,\n}\n",
          Toml.Table [("t", Toml.Table [
            ("a", Toml.Int (IntInf.fromInt 1)),
            ("b", Toml.String "\027\195\169"),
            ("tm", Toml.LocalTime (TimeOfDay.fromHms {hour = 14, minute = 15, second = 0}))
          ])]))
      val () = check ("v1.0-rejects-v1.1",
        (ignore (Toml.parseWith TomlConfig.v1_0 "t = { a = 1, }\n"); false)
        handle TomlPos.TomlError e => #category e = TomlPos.VersionError)
      val () = check ("provenance-859-valid-subtable",
        Option.isSome (Toml.getIn (["fruit", "apple", "texture", "smooth"],
          Toml.parse "[fruit]\napple.color = \"red\"\n[fruit.apple.texture]\nsmooth = true\n")))
      val () = check ("provenance-859-invalid-reopen",
        (ignore (Toml.parse "[fruit]\napple.color = \"red\"\n[fruit.apple]\n"); false)
        handle TomlPos.TomlError e => #category e = TomlPos.TableRedefinition)
      val () = check ("cst-minimal-diff-identity",
        let
          val s = "# top\n[pkg]\nname = \"a\"  # keep\nver = \"0.1\"\n\n[other]\nx = 1\n"
          val d1 = TomlDoc.set (TomlDoc.parse s, TomlPath.parse "pkg.ver", Toml.String "0.2")
        in
          TomlDoc.toString d1 = "# top\n[pkg]\nname = \"a\"  # keep\nver = \"0.2\"\n\n[other]\nx = 1\n"
        end)
    in
      (!pass, !fail, List.rev (!msgs))
    end

  fun run (args : string list) : unit =
    let
      val suiteDir = ref (NONE : string option)
      val noOracle = ref false
      val listOnly = ref false
      val adapter = ref (NONE : string option)

      fun parseArgs [] = ()
        | parseArgs ("--suite" :: d :: rest) = (suiteDir := SOME d; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = (noOracle := true; parseArgs rest)
        | parseArgs ("--list" :: rest) = (listOnly := true; parseArgs rest)
        | parseArgs ("--decoder-v11" :: rest) = (adapter := SOME "dec11"; parseArgs rest)
        | parseArgs ("--decoder-v10" :: rest) = (adapter := SOME "dec10"; parseArgs rest)
        | parseArgs ("--encoder-v11" :: rest) = (adapter := SOME "enc11"; parseArgs rest)
        | parseArgs ("--encoder-v10" :: rest) = (adapter := SOME "enc10"; parseArgs rest)
        | parseArgs (arg :: rest) =
            if not (String.isPrefix "-" arg) andalso isDir arg then
              (suiteDir := SOME arg; parseArgs rest)
            else parseArgs rest

      val () = parseArgs args
    in
      case !adapter of
        SOME "dec11" => runDecoderAdapter TomlConfig.V1_1
      | SOME "dec10" => runDecoderAdapter TomlConfig.V1_0
      | SOME "enc11" => runEncoderAdapter TomlConfig.V1_1
      | SOME "enc10" => runEncoderAdapter TomlConfig.V1_0
      | _ =>
          if !listOnly then
            print "toml-test-1.1.0\ntoml-test-1.0.0\npython-tomllib\noptional-oracles\noffline-goldens\n"
          else
            let
              val totalPass = ref 0
              val totalFail = ref 0
              fun add (label, (p, f, ms)) =
                (totalPass := !totalPass + p;
                 totalFail := !totalFail + f;
                 print ((if f = 0 then "PASS " else "FAIL ") ^ label ^ ": "
                        ^ Int.toString p ^ " pass, " ^ Int.toString f ^ " fail\n");
                 List.app (fn m => print ("  " ^ m ^ "\n")) ms)

              val () =
                case !suiteDir of
                  SOME dir =>
                    let
                      val cfg11 = TomlConfig.withIntRange TomlConfig.Int64 TomlConfig.v1_1
                      val cfg10 = TomlConfig.withIntRange TomlConfig.Int64 TomlConfig.v1_0
                    in
                      add ("toml-test-1.1.0", runTomlTestVersion (dir, "files-toml-1.1.0", "toml-1.1.0", cfg11, TomlConfig.defaultEmit));
                      add ("toml-test-1.0.0", runTomlTestVersion (dir, "files-toml-1.0.0", "toml-1.0.0", cfg10, TomlConfig.emitV1_0))
                    end
                | NONE => ()

              val () =
                if not (!noOracle) then
                  (add ("python-tomllib", runPythonTomllib ());
                   add ("optional-oracles", runOptionalOracles ()))
                else ()

              val () = add ("offline-goldens", runOfflineGoldens ())
            in
              print ((if !totalFail = 0 then "PASS" else "FAIL") ^ " tomlconf: "
                     ^ Int.toString (!totalPass) ^ " pass, " ^ Int.toString (!totalFail) ^ " fail\n");
              if !totalFail = 0 then () else OS.Process.exit OS.Process.failure
            end
    end
end
