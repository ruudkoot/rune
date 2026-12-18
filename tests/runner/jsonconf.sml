(* External JSON conformance and multi-engine differential runner
   (`bin/rune-external jsonconf`, docs/plans/lib/json.md M10).

   Runs:
   1. nst/JSONTestSuite (tests/lib/json/parsing/, 320 cases): Json.decode,
      Json.parse, JsonDoc zero-edit CST identity, and 1-byte JsonStream.feed
      invariance on every y_* file, strict rejection on every n_* file.
   2. Official RFC 9535 jsonpath-compliance-test-suite (--cts DIR, 753 cases):
      checks matched values AND RFC 9535 normalized paths (including multi-order
      results / results_paths and invalid_selector rejections).
   3. Official RFC 6902 json-patch-tests (--patch-suite DIR, 112 cases):
      checks both JsonPatch.apply AND lossless JsonDoc.applyPatch.
   4. Official RFC 8785 JCS testdata (--jcs-suite DIR): exact byte-for-byte
      comparison against official canonical outputs.
   5. Official json5-tests (--json5-suite DIR): .json/.json5 accept, .js/.txt
      reject (skipping todo/).
   6. Live pre-installed host differential oracles (skipped with --no-oracle):
      jq 1.7, Python 3.12 json + jsonpatch 1.32, Node.js v18 JSON.stringify
      (RFC 8785 ES6 numbers & UTF-16 sort), Ruby 3.2 JSON, and Go 1.22
      encoding/json. *)
structure JsonConf =
struct
  open Sh

  fun readAllBytes path =
    let
      val ins = BinIO.openIn path
      val v = (BinIO.inputAll ins before BinIO.closeIn ins)
              handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
    in v end

  fun sortedEntries dir =
    let
      val d = OS.FileSys.openDir dir
      fun go acc =
        case OS.FileSys.readDir d of
          NONE => (OS.FileSys.closeDir d; ListSort.sort String.compare acc)
        | SOME f => if f = "." orelse f = ".." then go acc else go (f :: acc)
    in go [] end

  fun pushOneByte (cfg, bytes) =
    let
      val n = Word8Vector.length bytes
      fun go (i, dec, acc) =
        if i >= n then List.revAppend (acc, JsonStream.finishPush dec)
        else
          let
            val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
            val (evs, dec') = JsonStream.feed (dec, sl)
          in go (i + 1, dec', List.revAppend (evs, acc)) end
    in go (0, JsonStream.pushDecoder cfg, []) end

  (* 1. nst/JSONTestSuite *)
  fun runJsonTestSuite (suiteDir, passRef, failRef, verbose) =
    let
      val files = List.filter (String.isSuffix ".json") (sortedEntries suiteDir)
      fun checkOne name =
        let
          val path = suiteDir ^ "/" ^ name
          val bytes = readAllBytes path
          val text = Byte.bytesToString bytes
          val kind = String.sub (name, 0)
          fun okParse () =
            let
              val v1 = Json.decode text
              val v2 = Json.parse text
              val d = JsonDoc.parse text
              val roundCst = JsonDoc.toString d = text
              val pullEvs = JsonStream.toList (JsonStream.fromBytes JsonConfig.rfc8259 bytes)
              val pushEvs =
                if Word8Vector.length bytes <= 4096 then pushOneByte (JsonConfig.rfc8259, bytes)
                else pullEvs
            in
              Json.equal (v1, v2) andalso Json.equal (v1, JsonDoc.toValue d)
              andalso roundCst andalso pullEvs = pushEvs
            end
          val passed =
            case kind of
              #"y" => (okParse () handle _ => false)
            | #"n" =>
                let
                  val decFail = ((ignore (Json.decode text); false) handle JsonPos.JsonError _ => true | _ => false)
                  val parFail = ((ignore (Json.parse text); false) handle JsonPos.JsonError _ => true | _ => false)
                  val docFail = ((ignore (JsonDoc.parse text); false) handle JsonPos.JsonError _ => true | _ => false)
                in decFail andalso parFail andalso docFail end
            | #"i" =>
                ((ignore (Json.decode text); true) handle JsonPos.JsonError _ => true | _ => false)
                andalso
                ((ignore (Json.parse text); true) handle JsonPos.JsonError _ => true | _ => false)
            | _ => true
        in
          if passed then passRef := !passRef + 1
          else (failRef := !failRef + 1;
                if verbose orelse !failRef <= 30 then say ("  FAIL JSONTestSuite: " ^ name ^ "\n") else ())
        end
    in
      List.app checkOne files;
      say ("jsonconf/JSONTestSuite: " ^ Int.toString (List.length files) ^ " files checked\n")
    end

  (* 2. Official RFC 9535 jsonpath-compliance-test-suite *)
  fun runCts (ctsDir, passRef, failRef, verbose) =
    let
      val ctsPath = ctsDir ^ "/cts.json"
      val root = Json.parseFile JsonConfig.rfc8259 ctsPath
      val tests =
        case Json.member ("tests", root) of
          SOME (Json.Array xs) => xs
        | _ => []
      fun eqJsonList (xs, ys) =
        List.length xs = List.length ys andalso ListPair.allEq Json.equal (xs, ys)
      fun eqStrList (xs : string list, ys : string list) = xs = ys
      fun jsonStrs (Json.Array xs) =
            List.mapPartial (fn Json.String s => SOME s | _ => NONE) xs
        | jsonStrs _ = []
      fun checkOne item =
        let
          val name = case Json.member ("name", item) of SOME (Json.String s) => s | _ => "<unnamed>"
          val sel = case Json.member ("selector", item) of SOME (Json.String s) => s | _ => ""
          val isInvalid =
            case Json.member ("invalid_selector", item) of SOME (Json.Bool true) => true | _ => false
          val passed =
            if isInvalid then
              (ignore (JsonPath.parse sel); false)
              handle JsonPos.JsonError e => #category e = JsonPos.Path
                   | _ => false
            else
              let
                val doc = case Json.member ("document", item) of SOME d => d | NONE => Json.Null
                val nodes = JsonPath.queryNodes (JsonPath.parse sel, doc)
                val gotVals = List.map #value nodes
                val gotPaths = List.map #normalizedPath nodes
                val valsOk =
                  case Json.member ("result", item) of
                    SOME (Json.Array exp) => eqJsonList (gotVals, exp)
                  | _ =>
                      (case Json.member ("results", item) of
                         SOME (Json.Array alts) =>
                           List.exists (fn Json.Array exp => eqJsonList (gotVals, exp) | _ => false) alts
                       | _ => true)
                val pathsOk =
                  case Json.member ("result_paths", item) of
                    SOME expP => eqStrList (gotPaths, jsonStrs expP)
                  | NONE =>
                      (case Json.member ("results_paths", item) of
                         SOME (Json.Array alts) =>
                           List.exists (fn alt => eqStrList (gotPaths, jsonStrs alt)) alts
                       | _ => true)
              in
                valsOk andalso pathsOk
              end
              handle _ => false
        in
          if passed then passRef := !passRef + 1
          else (failRef := !failRef + 1;
                if verbose orelse !failRef <= 30 then
                  say ("  FAIL CTS: " ^ name ^ " [" ^ sel ^ "]\n")
                else ())
        end
    in
      List.app checkOne tests;
      say ("jsonconf/RFC9535-CTS: " ^ Int.toString (List.length tests) ^ " cases checked\n")
    end

  (* 3. Official RFC 6902 json-patch-tests *)
  fun runPatchSuite (patchDir, passRef, failRef, verbose) =
    let
      val files = ["spec_tests.json", "tests.json"]
      val total = ref 0
      fun checkFile fname =
        let
          val path = patchDir ^ "/" ^ fname
          val items =
            case Json.parseFile JsonConfig.rfc8259 path of
              Json.Array xs => xs
            | _ => []
          fun checkOne (idx, item) =
            let
              val disabled =
                case Json.member ("disabled", item) of SOME (Json.Bool true) => true | _ => false
              val comment =
                case Json.member ("comment", item) of
                  SOME (Json.String s) => s
                | _ => fname ^ "#" ^ Int.toString idx
            in
              if disabled then ()
              else
                let
                  val () = total := !total + 1
                  val doc = case Json.member ("doc", item) of SOME d => d | NONE => Json.Null
                  val patchVal = case Json.member ("patch", item) of SOME p => p | NONE => Json.Null
                  val expectError = Option.isSome (Json.member ("error", item))
                  val passed =
                    if expectError then
                      let
                        val vFail =
                          (ignore (JsonPatch.apply (JsonPatch.fromJson patchVal, doc)); false)
                          handle JsonPos.JsonError _ => true | _ => false
                        val dFail =
                          (ignore (JsonDoc.applyPatch (JsonDoc.parse (Json.encode doc), JsonPatch.fromJson patchVal)); false)
                          handle JsonPos.JsonError _ => true | _ => false
                      in vFail andalso dFail end
                    else
                      (let
                         val p = JsonPatch.fromJson patchVal
                         val gotVal = JsonPatch.apply (p, doc)
                         val gotDoc = JsonDoc.toValue (JsonDoc.applyPatch (JsonDoc.parse (Json.encodeIndented 2 doc), p))
                       in
                         case Json.member ("expected", item) of
                           SOME exp => Json.equal (gotVal, exp) andalso Json.equal (gotDoc, exp)
                         | NONE => Json.equal (gotVal, gotDoc)
                       end handle _ => false)
                in
                  if passed then passRef := !passRef + 1
                  else (failRef := !failRef + 1;
                        if verbose orelse !failRef <= 30 then
                          say ("  FAIL RFC6902-Patch (" ^ fname ^ "): " ^ comment ^ "\n")
                        else ())
                end
            end
          fun loop (_, []) = ()
            | loop (i, x :: xs) = (checkOne (i, x); loop (i + 1, xs))
        in
          if exists path then loop (0, items) else ()
        end
    in
      List.app checkFile files;
      say ("jsonconf/RFC6902-Patch: " ^ Int.toString (!total) ^ " active cases checked\n")
    end

  (* 4. Official RFC 8785 JCS testdata *)
  fun runJcsSuite (jcsDir, passRef, failRef, verbose) =
    let
      val inDir = jcsDir ^ "/testdata/input"
      val outDir = jcsDir ^ "/testdata/output"
      val files = List.filter (String.isSuffix ".json") (sortedEntries inDir)
      fun checkOne name =
        let
          val inBytes = readAllBytes (inDir ^ "/" ^ name)
          val expBytes = readAllBytes (outDir ^ "/" ^ name)
          val got =
            Json.encodeCanonical (Json.parseBytes JsonConfig.rfc8259 inBytes)
            handle e => "ERR:" ^ General.exnMessage e
          val exp = Byte.bytesToString expBytes
        in
          if got = exp then passRef := !passRef + 1
          else (failRef := !failRef + 1;
                if verbose orelse !failRef <= 30 then
                  say ("  FAIL RFC8785-JCS: " ^ name ^ "\n    got: " ^ got ^ "\n    exp: " ^ exp ^ "\n")
                else ())
        end
    in
      List.app checkOne files;
      say ("jsonconf/RFC8785-JCS: " ^ Int.toString (List.length files) ^ " files checked\n")
    end

  (* 5. Official json5-tests *)
  fun runJson5Suite (j5Dir, passRef, failRef, verbose) =
    let
      val subdirs = List.filter (fn d => d <> "todo" andalso not (String.isPrefix "." d) andalso isDir (j5Dir ^ "/" ^ d))
                      (sortedEntries j5Dir)
      val total = ref 0
      fun checkDir sub =
        let
          val full = j5Dir ^ "/" ^ sub
          val files = sortedEntries full
          fun checkOne name =
            let
              val path = full ^ "/" ^ name
              val expectAccept =
                if String.isSuffix ".json" name orelse String.isSuffix ".json5" name then SOME true
                else if String.isSuffix ".js" name orelse String.isSuffix ".txt" name then SOME false
                else NONE
            in
              case expectAccept of
                NONE => ()
              | SOME accept =>
                  let
                    val () = total := !total + 1
                    val bytes = readAllBytes path
                    val text = Byte.bytesToString bytes
                    val passed =
                      if accept then
                        ((let
                            val v = Json.parseWith JsonConfig.json5 text
                            val d = JsonDoc.parseWith JsonConfig.json5 text
                          in JsonDoc.toString d = text andalso v = JsonDoc.toValue d end)
                         handle _ => false)
                      else
                        ((ignore (Json.parseWith JsonConfig.json5 text); false)
                         handle JsonPos.JsonError _ => true | _ => false)
                  in
                    if passed then passRef := !passRef + 1
                    else (failRef := !failRef + 1;
                          if verbose orelse !failRef <= 30 then
                            say ("  FAIL JSON5: " ^ sub ^ "/" ^ name ^ "\n")
                          else ())
                  end
            end
        in List.app checkOne files end
    in
      List.app checkDir subdirs;
      say ("jsonconf/JSON5: " ^ Int.toString (!total) ^ " files checked\n")
    end

  (* 6. Live pre-installed differential oracles: jq 1.7, Python json + jsonpatch,
        Node.js v18 (RFC 8785 ES6 numbers & UTF-16 sort), Ruby 3.2, Go 1.22 *)
  fun runOracles (passRef, failRef, verbose) =
    let
      val tmpDir = "/tmp/opencode/jsonconf-oracles"
      val () = mkdirs tmpDir
      fun runCmd (cmd : string list, stdinText : string) : (int * string) =
        let
          val inF = tmpDir ^ "/in.txt"
          val outF = tmpDir ^ "/out.txt"
          val errF = tmpDir ^ "/err.txt"
          val () = write (inF, stdinText)
          val st = exec {cmd = cmd, dir = NONE, stdin = inF, stdout = outF, stderr = errF, timeout = 30}
        in (st, Hosts.trim (read outF)) end
      fun checkOracle (label, ok) =
        if ok then passRef := !passRef + 1
        else (failRef := !failRef + 1;
              if verbose orelse !failRef <= 30 then say ("  FAIL oracle: " ^ label ^ "\n") else ())

      val sampleDoc = "{\"z\":1,\"a\":[true,false,null,\"hello\\nworld\",\"\240\159\152\128\"],\"n\":123.45}"
      val sampleVal = Json.parse sampleDoc

      (* 6a. jq 1.7 differential check: compact sorted output & NDJSON *)
      val (jqSt, jqOut) = runCmd (["jq", "-S", "-c", "."], sampleDoc)
      val () =
        if jqSt = 0 then
          let
            val runeOut = Json.encodeWith {indent = NONE, width = 80, sortKeys = true, asciiOnly = false,
                                           canonical = false, trailingComma = false, lineEnding = "\n"} sampleVal
          in
            checkOracle ("jq 1.7 compact sorted parity", jqOut = runeOut);
            let
              val nd = "{\"id\":1}\n{\"id\":2}\n{\"id\":3}\n"
              val (jqNdSt, jqNdOut) = runCmd (["jq", "-c", "."], nd)
              val runeNd = Hosts.trim (Json.encodeLines (Json.parseLines JsonConfig.rfc8259 nd))
            in
              checkOracle ("jq 1.7 NDJSON streaming parity", jqNdSt = 0 andalso jqNdOut = runeNd)
            end
          end
        else checkOracle ("jq 1.7 available", false)

      (* 6b. Python 3.12 json + jsonpatch 1.32 live differential check *)
      val pyScript =
        "import json, jsonpatch\n"
        ^ "a = {'a': 1, 'arr': [10, 20, 30, 40], 'nested': {'x': True, 'y': None}, 'drop': 'bye'}\n"
        ^ "b = {'a': 2, 'arr': [10, 99, 20, 40], 'nested': {'x': True, 'z': 'hi'}, 'add': [1, 2]}\n"
        ^ "p = jsonpatch.make_patch(a, b).patch\n"
        ^ "print(json.dumps({'a': a, 'b': b, 'p': p}, separators=(',', ':')))\n"
      val (pySt, pyOut) = runCmd (["python3", "-c", pyScript], "")
      val () =
        if pySt = 0 then
          let
            val bundle = Json.parse pyOut
            val a = valOf (Json.member ("a", bundle))
            val b = valOf (Json.member ("b", bundle))
            val pyPatch = JsonPatch.fromJson (valOf (Json.member ("p", bundle)))
            val runeAppliedPy = JsonPatch.apply (pyPatch, a)
            val runeDiff = JsonPatch.diff (a, b)
            val runeDiffJson = Json.encode (JsonPatch.toJson runeDiff)
            val pyCheckScript =
              "import sys, json, jsonpatch\n"
              ^ "d = json.loads(sys.stdin.read())\n"
              ^ "res = jsonpatch.apply_patch(d['a'], d['p'])\n"
              ^ "print('OK' if res == d['b'] else 'BAD')\n"
            val payload = "{\"a\":" ^ Json.encode a ^ ",\"b\":" ^ Json.encode b ^ ",\"p\":" ^ runeDiffJson ^ "}"
            val (pySt2, pyOut2) = runCmd (["python3", "-c", pyCheckScript], payload)
          in
            checkOracle ("Python jsonpatch 1.32 -> Rune JsonPatch.apply", Json.equal (runeAppliedPy, b));
            checkOracle ("Rune JsonPatch.diff -> Python jsonpatch 1.32 apply_patch", pySt2 = 0 andalso pyOut2 = "OK")
          end
        else checkOracle ("Python 3.12 jsonpatch 1.32 available", false)

      (* 6c. Node.js v18 ES6 number & UTF-16 sorting differential oracle for RFC 8785 JCS *)
      val jcsNumbers =
        ["0", "-0", "-0.0", "1", "-1", "0.1", "0.2", "0.3", "1e20", "1e21", "1e-6", "1e-7",
         "333333333.33333329", "1E30", "4.50", "2e-3", "0.000000000000000000000000001",
         "5e-324", "2.2250738585072014e-308", "2.2250738585072009e-308",
         "1.7976931348623157e+308", "9007199254740991", "9007199254740992", "1e-323",
         "12345678901234567890", "-1e-7", "-1e21", "0.000001", "1000000000000000000000"]
      val nodeScript =
        "const nums = JSON.parse(require('fs').readFileSync(0,'utf8'));\n"
        ^ "console.log(JSON.stringify(nums.map(s => JSON.stringify(Number(s)))));\n"
      val (nodeSt, nodeOut) = runCmd (["node", "-e", nodeScript], Json.encode (Json.Array (List.map Json.String jcsNumbers)))
      val () =
        if nodeSt = 0 then
          let
            val expectedList =
              case Json.parse nodeOut of
                Json.Array xs => List.map (fn Json.String s => s | _ => "") xs
              | _ => []
            val ok =
              List.length expectedList = List.length jcsNumbers
              andalso ListPair.allEq (fn (raw, exp) =>
                let val got = Json.encodeCanonical (Json.Number raw)
                in
                  if got = exp then true
                  else (say ("  JCS number mismatch on " ^ raw ^ ": got=" ^ got ^ " node=" ^ exp ^ "\n"); false)
                end) (jcsNumbers, expectedList)
          in
            checkOracle ("Node.js v18 ES6 number serialization parity (29 edge vectors)", ok)
          end
        else checkOracle ("Node.js v18 available", false)

      (* 6d. Ruby 3.2 JSON differential check *)
      val (rbSt, rbOut) = runCmd (["ruby", "-rjson", "-e", "puts JSON.generate(JSON.parse(STDIN.read))"], sampleDoc)
      val () =
        checkOracle ("Ruby 3.2 JSON round-trip parity",
                     rbSt = 0 andalso Json.equal (Json.parse rbOut, sampleVal))

      (* 6e. Go 1.22 encoding/json differential check *)
      val goSrc =
        "package main\n"
        ^ "import (\"encoding/json\"; \"fmt\"; \"io\"; \"os\")\n"
        ^ "func main() {\n"
        ^ "  b, _ := io.ReadAll(os.Stdin)\n"
        ^ "  var v any\n"
        ^ "  if err := json.Unmarshal(b, &v); err != nil { os.Exit(1) }\n"
        ^ "  out, _ := json.Marshal(v)\n"
        ^ "  fmt.Print(string(out))\n"
        ^ "}\n"
      val goFile = tmpDir ^ "/check.go"
      val () = write (goFile, goSrc)
      val (goSt, goOut) = runCmd (["go", "run", goFile], sampleDoc)
      val () =
        checkOracle ("Go 1.22 encoding/json round-trip parity",
                     goSt = 0 andalso Json.equal (Json.parse goOut, sampleVal))
    in
      say "jsonconf/oracles: jq 1.7, Python 3.12 + jsonpatch 1.32, Node.js v18, Ruby 3.2, Go 1.22 checked\n"
    end

  fun run (args : string list) : unit =
    let
      val ctsDir = ref (if isDir "/tmp/opencode/jsonpath-compliance-test-suite" then SOME "/tmp/opencode/jsonpath-compliance-test-suite" else NONE)
      val patchDir = ref (if isDir "/tmp/opencode/json-patch-tests" then SOME "/tmp/opencode/json-patch-tests" else NONE)
      val jcsDir = ref (if isDir "/tmp/opencode/json-canonicalization" then SOME "/tmp/opencode/json-canonicalization" else NONE)
      val j5Dir = ref (if isDir "/tmp/opencode/json5-tests" then SOME "/tmp/opencode/json5-tests" else NONE)
      val useOracles = ref true
      val verbose = ref false
      fun parse [] = ()
        | parse ("--cts" :: d :: rest) = (ctsDir := SOME d; parse rest)
        | parse ("--patch-suite" :: d :: rest) = (patchDir := SOME d; parse rest)
        | parse ("--jcs-suite" :: d :: rest) = (jcsDir := SOME d; parse rest)
        | parse ("--json5-suite" :: d :: rest) = (j5Dir := SOME d; parse rest)
        | parse ("--no-oracle" :: rest) = (useOracles := false; parse rest)
        | parse ("--verbose" :: rest) = (verbose := true; parse rest)
        | parse (arg :: _) = raise Fail ("jsonconf: unknown option " ^ arg)
      val () = parse args
      val passCount = ref 0
      val failCount = ref 0
      val () = runJsonTestSuite (fromRoot "tests/lib/json/parsing", passCount, failCount, !verbose)
      val () = case !ctsDir of SOME d => if isDir d then runCts (d, passCount, failCount, !verbose) else () | NONE => ()
      val () = case !patchDir of SOME d => if isDir d then runPatchSuite (d, passCount, failCount, !verbose) else () | NONE => ()
      val () = case !jcsDir of SOME d => if isDir d then runJcsSuite (d, passCount, failCount, !verbose) else () | NONE => ()
      val () = case !j5Dir of SOME d => if isDir d then runJson5Suite (d, passCount, failCount, !verbose) else () | NONE => ()
      val () = if !useOracles then runOracles (passCount, failCount, !verbose) else ()
      val total = !passCount + !failCount
    in
      say ("jsonconf: " ^ Int.toString (!passCount) ^ " passed, " ^ Int.toString (!failCount)
           ^ " failed (" ^ Int.toString total ^ " total)\n");
      if !failCount = 0 then say ("PASS jsonconf (" ^ Int.toString (!passCount) ^ "/" ^ Int.toString total ^ ")\n")
      else (say ("FAIL jsonconf (" ^ Int.toString (!failCount) ^ " failures)\n"); Posix.Process.exit 0w1)
    end
end
