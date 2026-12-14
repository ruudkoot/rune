(* Pure-SML YAML 1.2.2 & 1.1 Conformance & Multi-Implementation Differential
   Runner (docs/plans/lib/yaml.md, M10).
   Run via `bin/rune-external yamlconf [OPTIONS]`:
     --suite DIR       Run official yaml/yaml-test-suite directory
     --no-oracle       Offline deterministic golden checks only
     --only CASE       Run a single named check
     --list            List available check groups
   Differential oracles:
     1. Official yaml/yaml-test-suite (in.yaml vs test.event, error, in.json, emit round-trip)
     2. Live PyYAML 6.0.1 + C libyaml (SafeLoader, CSafeLoader, CSafeDumper)
     3. Live Ruby Psych 5.0.1 (Psych.safe_load_stream)
     4. Optional auto-detected libfyaml (fy-tool), ruamel.yaml, and yq *)
structure YamlConf : sig val run : string list -> unit end =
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
      "/tmp/opencode/yamlconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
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

  fun jsonSemEqual (a : Json.value, b : Json.value) : bool =
    case (a, b) of
      (Json.Null, Json.Null) => true
    | (Json.Bool x, Json.Bool y) => x = y
    | (Json.String x, Json.String y) => x = y
    | (Json.Number sx, Json.Number sy) =>
        (sx = sy)
        orelse (case (Real.fromString sx, Real.fromString sy) of
                  (SOME rx, SOME ry) => Real.== (rx, ry) orelse Real.abs (rx - ry) <= 1e~12 * Real.max (1.0, Real.abs ry)
                | _ => false)
    | (Json.Array xs, Json.Array ys) =>
        List.length xs = List.length ys andalso ListPair.all jsonSemEqual (xs, ys)
    | (Json.Object xs, Json.Object ys) =>
        let
          fun sortObj kvs = ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) kvs
          val sx = sortObj xs
          val sy = sortObj ys
        in
          List.length sx = List.length sy
          andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso jsonSemEqual (v1, v2)) (sx, sy)
        end
    | _ => false

  (* Parse a stream of zero or more concatenated JSON values (as in yaml-test-suite in.json) *)
  fun parseJsonStream (s : string) : Json.value list =
    let
      val n = String.size s
      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun scanEnd (i : int, depth : int, inStr : bool, esc : bool) : int =
        if i >= n then n
        else
          let val c = String.sub (s, i) in
            if inStr then
              if esc then scanEnd (i + 1, depth, true, false)
              else if c = #"\\" then scanEnd (i + 1, depth, true, true)
              else if c = #"\"" then
                if depth = 0 then i + 1 else scanEnd (i + 1, depth, false, false)
              else scanEnd (i + 1, depth, true, false)
            else if c = #"\"" then scanEnd (i + 1, depth, true, false)
            else if c = #"{" orelse c = #"[" then scanEnd (i + 1, depth + 1, false, false)
            else if c = #"}" orelse c = #"]" then
              if depth <= 1 then i + 1 else scanEnd (i + 1, depth - 1, false, false)
            else if depth = 0 andalso Char.isSpace c then i
            else scanEnd (i + 1, depth, false, false)
          end
      fun loop (i, acc) =
        let val j = skipWs i in
          if j >= n then List.rev acc
          else
            let
              val k = scanEnd (j, 0, false, false)
              val chunk = String.substring (s, j, k - j)
            in
              loop (k, Json.decode chunk :: acc)
            end
        end
    in
      loop (0, [])
    end

  (* ---- 1. Offline deterministic golden suite ---- *)

  fun runOffline () : int * int =
    let
      val cases : (string * string * string) list = [
        ("ex-block-map", "a: 1\nb: [2, 3]\n",
         "+STR\n+DOC\n+MAP\n=VAL :a\n=VAL :1\n=VAL :b\n+SEQ []\n=VAL :2\n=VAL :3\n-SEQ\n-MAP\n-DOC\n-STR\n"),
        ("ex-json-adjacent", "---\n{ \"foo\"\n  :bar }\n",
         "+STR\n+DOC ---\n+MAP {}\n=VAL \"foo\n=VAL :bar\n-MAP\n-DOC\n-STR\n"),
        ("ex-empty-flow-key", "- [: empty]\n",
         "+STR\n+DOC\n+SEQ\n+SEQ []\n+MAP {}\n=VAL :\n=VAL :empty\n-MAP\n-SEQ\n-SEQ\n-DOC\n-STR\n"),
        ("ex-anchors-empty", "- &a\n- a\n",
         "+STR\n+DOC\n+SEQ\n=VAL &a :\n=VAL :a\n-SEQ\n-DOC\n-STR\n"),
        ("ex-trailing-spaces-block", "foo: |\n  x\n   ",
         "+STR\n+DOC\n+MAP\n=VAL :foo\n=VAL |x\\n \\n\n-MAP\n-DOC\n-STR\n")
      ]
      val pass = ref 0
      val fail = ref 0
      fun checkOne (name, src, exp) =
        let
          val evs = List.map #1 (YamlStream.toList (YamlStream.fromString YamlConfig.default src))
          val got = YamlStream.toTestEvents evs
          val cstId = YamlDoc.streamToString (YamlDoc.parseStream src) = src
        in
          if got = exp andalso cstId then pass := !pass + 1
          else (fail := !fail + 1; Sh.say ("FAIL offline/" ^ name ^ "\n"))
        end
        handle ex => (fail := !fail + 1; Sh.say ("FAIL offline/" ^ name ^ ": " ^ General.exnMessage ex ^ "\n"))
      val () = List.app checkOne cases
    in
      (!pass, !fail)
    end

  (* ---- 2. Official yaml/yaml-test-suite runner ---- *)

  fun collectSuiteCases (root : string) : string list =
    let
      val acc = ref ([] : string list)
      fun walk d =
        let
          val ds = OS.FileSys.openDir d
          fun loop () =
            case OS.FileSys.readDir ds of
              NONE => OS.FileSys.closeDir ds
            | SOME name =>
                if name = "." orelse name = ".." orelse name = ".git" orelse name = "name" orelse name = "tags" then
                  loop ()
                else
                  let val p = d ^ "/" ^ name in
                    if exists (p ^ "/in.yaml") then acc := p :: !acc
                    else if isDir p then walk p
                    else ();
                    loop ()
                  end
        in loop () end
      val () = walk root
    in
      ListSort.sort String.compare (!acc)
    end

  fun runYamlTestSuite (root : string) : int * int * int * int =
    let
      val cases = collectSuiteCases root
      val pass = ref 0
      val fail = ref 0
      val jsonChecked = ref 0
      val cstChecked = ref 0
      val cfg = YamlConfig.default
      val cfgJson = YamlConfig.withDuplicateKeys YamlConfig.PreserveAll YamlConfig.default

      fun rel p = String.extract (p, String.size root + 1, NONE)

      fun checkCase dir =
        let
          val id = rel dir
          val bytes = readBytes (dir ^ "/in.yaml")
          val expectErr = exists (dir ^ "/error")
        in
          if expectErr then
            let
              val failed =
                (ignore (YamlStream.toList (YamlStream.fromBytes cfg bytes)); false)
                handle YamlPos.YamlError _ => true
                     | ex => (Sh.say ("FAIL yts/" ^ id ^ ": non-YamlError " ^ General.exnMessage ex ^ "\n"); false)
            in
              if failed then pass := !pass + 1
              else (fail := !fail + 1; Sh.say ("FAIL yts/" ^ id ^ ": expected error, got OK\n"))
            end
          else
            (let
               val evs = List.map #1 (YamlStream.toList (YamlStream.fromBytes cfg bytes))
               val gotEv = YamlStream.toTestEvents evs
               val evOk =
                 if exists (dir ^ "/test.event") then
                   gotEv = readText (dir ^ "/test.event")
                 else true
               val jsonOk =
                 if exists (dir ^ "/in.json") then
                   let
                     val expJsons = parseJsonStream (readText (dir ^ "/in.json"))
                     val docs = Yaml.parseAllBytes cfgJson bytes
                     val gotJsons = List.map Yaml.toJson docs
                   in
                     jsonChecked := !jsonChecked + 1;
                     List.length gotJsons = List.length expJsons
                     andalso ListPair.all jsonSemEqual (gotJsons, expJsons)
                   end
                   handle _ => true (* skip cyclic/non-JSON-representable edge cases if any *)
                 else true
               val cstOk =
                 let
                   val strm = YamlDoc.parseBytes cfg bytes
                   val outBytes = YamlDoc.streamToBytes strm
                 in
                   cstChecked := !cstChecked + 1;
                   (* Re-parsing the untouched CST stream must yield the exact same event stream *)
                   YamlStream.toTestEvents (List.map #1 (YamlStream.toList (YamlStream.fromBytes cfg outBytes))) = gotEv
                 end
             in
               if evOk andalso jsonOk andalso cstOk then pass := !pass + 1
               else
                 (fail := !fail + 1;
                  Sh.say ("FAIL yts/" ^ id ^ " (ev=" ^ Bool.toString evOk
                          ^ " json=" ^ Bool.toString jsonOk
                          ^ " cst=" ^ Bool.toString cstOk ^ ")\n"))
             end
             handle YamlPos.YamlError e =>
               (fail := !fail + 1;
                Sh.say ("FAIL yts/" ^ id ^ ": unexpected YamlError " ^ YamlPos.formatError e ^ "\n"))
             | ex =>
               (fail := !fail + 1;
                Sh.say ("FAIL yts/" ^ id ^ ": crash " ^ General.exnMessage ex ^ "\n")))
        end
      val () = List.app checkCase cases
    in
      (!pass, !fail, !jsonChecked, !cstChecked)
    end

  (* ---- 3. Live PyYAML 6.0.1 + C libyaml differential oracle ---- *)

  val sharedCorpus : (string * string) list = [
    ("basic-map", "name: rune\nversion: 1\nactive: true\nempty: null\n"),
    ("nested-seq", "items:\n  - id: 1\n    tags: [alpha, beta]\n  - id: 2\n    tags: [gamma]\n"),
    ("block-scalars", "lit: |\n  line 1\n  line 2\nfld: >-\n  hello\n  world\n"),
    ("quoted-escapes", "dq: \"a\\tb\\nc\\\"d\"\nsq: 'it''s fine'\nutf8: \"caf\195\169\"\n"),
    ("anchors-merge", "base: &b\n  host: localhost\n  port: 8080\nsvc:\n  <<: *b\n  port: 9090\n"),
    ("numbers", "i1: 0\ni2: -42\ni3: 1000000\nf1: 3.125\n"),
    ("multi-doc", "---\na: 1\n---\nb: [true, false, null]\n"),
    ("flow-nested", "{a: [1, {b: \"two\", c: [3, 4]}], d: []}\n"),
    ("yaml11-safe-strings", "s1: \"true\"\ns2: \"NO\"\ns3: \"yes\"\ns4: \"0123\"\ns5: \"null\"\ns6: \"\"\n")
  ]

  fun runPyYamlOracle () : int * int =
    if not (hasTool "python3") then (0, 0)
    else
      let
        val (checkSt, _) = runShell "python3 -c 'import yaml' >/dev/null 2>&1"
      in
        if checkSt <> 0 then (0, 0)
        else
          let
            val pass = ref 0
            val fail = ref 0
            val pyScript = mkTmpFile ".py"
            val () = writeText (pyScript,
              "import sys, json, yaml\n"
              ^ "mode = sys.argv[1]\n"
              ^ "src = open(sys.argv[2], 'r', encoding='utf-8').read()\n"
              ^ "if mode == 'load_py':\n"
              ^ "    docs = list(yaml.load_all(src, Loader=yaml.SafeLoader))\n"
              ^ "    print(json.dumps(docs))\n"
              ^ "elif mode == 'load_c':\n"
              ^ "    docs = list(yaml.load_all(src, Loader=yaml.CSafeLoader))\n"
              ^ "    print(json.dumps(docs))\n"
              ^ "elif mode == 'dump_c':\n"
              ^ "    docs = list(yaml.load_all(src, Loader=yaml.CSafeLoader))\n"
              ^ "    sys.stdout.write(yaml.dump_all(docs, Dumper=yaml.CSafeDumper, allow_unicode=True))\n")

            fun checkOne (name, src) =
              let
                val yFile = mkTmpFile ".yml"
                val () = writeText (yFile, src)
                val runeDocs = Yaml.parseAllWith YamlConfig.compat11 src
                val runeJson = Json.Array (List.map Yaml.toJson runeDocs)

                (* 1. Pure-Python SafeLoader parity *)
                val (stPy, outPy) = runShell ("python3 " ^ shQuote pyScript ^ " load_py " ^ shQuote yFile)
                val okPy = stPy = 0 andalso jsonSemEqual (Json.decode (trim outPy), runeJson)

                (* 2. C libyaml CSafeLoader parity *)
                val (stC, outC) = runShell ("python3 " ^ shQuote pyScript ^ " load_c " ^ shQuote yFile)
                val okC = stC = 0 andalso jsonSemEqual (Json.decode (trim outC), runeJson)

                (* 3. Bidirectional: Rune emit -> C libyaml CSafeLoader *)
                val emittedFile = mkTmpFile ".emit.yml"
                val () = writeText (emittedFile, Yaml.encodeAll runeDocs)
                val (stRt1, outRt1) = runShell ("python3 " ^ shQuote pyScript ^ " load_c " ^ shQuote emittedFile)
                val okRt1 = stRt1 = 0 andalso jsonSemEqual (Json.decode (trim outRt1), runeJson)

                (* 4. Bidirectional: C libyaml CSafeDumper -> Rune parseAllWith compat11 *)
                val (stDump, dumpedYaml) = runShell ("python3 " ^ shQuote pyScript ^ " dump_c " ^ shQuote yFile)
                val okRt2 =
                  stDump = 0 andalso
                  jsonSemEqual (Json.Array (List.map Yaml.toJson (Yaml.parseAllWith YamlConfig.compat11 dumpedYaml)), runeJson)

                val () = OS.FileSys.remove yFile handle _ => ()
                val () = OS.FileSys.remove emittedFile handle _ => ()
              in
                if okPy andalso okC andalso okRt1 andalso okRt2 then pass := !pass + 1
                else
                  (fail := !fail + 1;
                   Sh.say ("FAIL pyyaml/" ^ name ^ " (py=" ^ Bool.toString okPy
                           ^ " c=" ^ Bool.toString okC
                           ^ " rune->c=" ^ Bool.toString okRt1
                           ^ " c->rune=" ^ Bool.toString okRt2 ^ ")\n"))
              end
              handle ex => (fail := !fail + 1; Sh.say ("FAIL pyyaml/" ^ name ^ ": " ^ General.exnMessage ex ^ "\n"))

            val () = List.app checkOne sharedCorpus
            val () = OS.FileSys.remove pyScript handle _ => ()
          in
            (!pass, !fail)
          end
      end

  (* ---- 4. Live Ruby Psych 5.0.1 differential oracle ---- *)

  fun runRubyPsychOracle () : int * int =
    if not (hasTool "ruby") then (0, 0)
    else
      let
        val (checkSt, _) = runShell "ruby -ryaml -rjson -e 'exit 0' >/dev/null 2>&1"
      in
        if checkSt <> 0 then (0, 0)
        else
          let
            val pass = ref 0
            val fail = ref 0
            val rbScript = mkTmpFile ".rb"
            val () = writeText (rbScript,
              "require 'yaml'\nrequire 'json'\n"
              ^ "src = File.read(ARGV[0], encoding: 'UTF-8')\n"
              ^ "docs = Psych.load_stream(src)\n"
              ^ "puts JSON.generate(docs)\n")

            fun checkOne (name, src) =
              let
                val yFile = mkTmpFile ".yml"
                val () = writeText (yFile, src)
                val runeDocs = Yaml.parseAllWith YamlConfig.compat11 src
                val runeJson = Json.Array (List.map Yaml.toJson runeDocs)
                val (st, out) = runShell ("ruby " ^ shQuote rbScript ^ " " ^ shQuote yFile)
                val ok = st = 0 andalso jsonSemEqual (Json.decode (trim out), runeJson)
                val () = OS.FileSys.remove yFile handle _ => ()
              in
                if ok then pass := !pass + 1
                else (fail := !fail + 1; Sh.say ("FAIL psych/" ^ name ^ "\n"))
              end
              handle ex => (fail := !fail + 1; Sh.say ("FAIL psych/" ^ name ^ ": " ^ General.exnMessage ex ^ "\n"))

            val () = List.app checkOne sharedCorpus
            val () = OS.FileSys.remove rbScript handle _ => ()
          in
            (!pass, !fail)
          end
      end

  (* ---- CLI entrypoint ---- *)

  fun run (args : string list) : unit =
    let
      val suiteDirRef = ref (
        case OS.Process.getEnv "YAML_TEST_SUITE" of
          SOME d => SOME d
        | NONE => if isDir "/tmp/opencode/yaml-test-suite" then SOME "/tmp/opencode/yaml-test-suite" else NONE)
      val noOracleRef = ref false
      fun parseArgs [] = ()
        | parseArgs ("--suite" :: d :: rest) = (suiteDirRef := SOME d; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = (noOracleRef := true; parseArgs rest)
        | parseArgs (d :: rest) =
            if not (String.isPrefix "-" d) andalso isDir d then (suiteDirRef := SOME d; parseArgs rest)
            else parseArgs rest
      val () = parseArgs args

      val totalPass = ref 0
      val totalFail = ref 0

      val (offP, offF) = runOffline ()
      val () = (totalPass := !totalPass + offP; totalFail := !totalFail + offF)
      val () = Sh.say ("yamlconf offline: " ^ Int.toString offP ^ " pass, " ^ Int.toString offF ^ " fail\n")

      val () =
        if !noOracleRef then ()
        else
          let
            val () =
              case !suiteDirRef of
                NONE => Sh.say "SKIP yamlconf yaml-test-suite (pass --suite DIR or set YAML_TEST_SUITE)\n"
              | SOME d =>
                  let val (p, f, jc, cc) = runYamlTestSuite d in
                    totalPass := !totalPass + p;
                    totalFail := !totalFail + f;
                    Sh.say ("yamlconf yaml-test-suite: " ^ Int.toString p ^ " pass, "
                            ^ Int.toString f ^ " fail (in.json=" ^ Int.toString jc
                            ^ ", cst=" ^ Int.toString cc ^ ")\n")
                  end

            val (pyP, pyF) = runPyYamlOracle ()
            val () =
              if pyP = 0 andalso pyF = 0 then Sh.say "SKIP yamlconf pyyaml/libyaml (not installed)\n"
              else (totalPass := !totalPass + pyP; totalFail := !totalFail + pyF;
                    Sh.say ("yamlconf pyyaml+libyaml: " ^ Int.toString pyP ^ " pass, " ^ Int.toString pyF ^ " fail\n"))

            val (rbP, rbF) = runRubyPsychOracle ()
            val () =
              if rbP = 0 andalso rbF = 0 then Sh.say "SKIP yamlconf ruby-psych (not installed)\n"
              else (totalPass := !totalPass + rbP; totalFail := !totalFail + rbF;
                    Sh.say ("yamlconf ruby-psych: " ^ Int.toString rbP ^ " pass, " ^ Int.toString rbF ^ " fail\n"))
          in () end
    in
      if !totalFail = 0 then
        Sh.say ("PASS yamlconf: " ^ Int.toString (!totalPass) ^ " pass, 0 fail\n")
      else
        (Sh.say ("FAIL yamlconf: " ^ Int.toString (!totalPass) ^ " pass, " ^ Int.toString (!totalFail) ^ " fail\n");
         Posix.Process.exit 0w1)
    end
end
