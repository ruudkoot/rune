(* libraries: test/unit collections yaml *)
(* M12 performance benchmark suite for lib/yaml (docs/plans/lib/yaml.md).

   Default invocation (no --bench argument) runs a fast (< 1s) verification
   under Test.describe "yaml/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs full -O2 workloads suitable for `bin/runevm --count`
   and prints a Markdown-ready results table. *)
structure YamlBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then "inf"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val r = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in (r, ms) end

  fun mbPerSec (bytes : int, ms : real) : real =
    if ms > 0.001 then (Real.fromInt bytes / 1048576.0) / (ms / 1000.0) else 0.0

  fun makeMultiDocYaml (nDocs : int) : string =
    let
      val one =
        "---\nid: item-001\nname: \"Rune YAML Record\"\nactive: true\nscore: 98.5\ntags: [ml, yaml, fast]\n"
      val cb = CharBuf.new (nDocs * String.size one)
      fun loop 0 = CharBuf.contents cb
        | loop k = (CharBuf.pushString (cb, one); loop (k - 1))
    in loop nDocs end

  fun makeLargeCommentedConfig (nEntries : int) : string =
    let
      val cb = CharBuf.new (nEntries * 48)
      val () = CharBuf.pushString (cb, "# Global configuration header\n")
      fun loop i =
        if i >= nEntries then CharBuf.contents cb
        else
          (CharBuf.pushString (cb, "# Section comment " ^ Int.toString i ^ "\n");
           CharBuf.pushString (cb, "service_" ^ Int.toString i ^ ": \"v1.0." ^ Int.toString i ^ "\"  # pinned\n");
           loop (i + 1))
    in loop 0 end

  fun runBench () : unit =
    let
      val () = print "lib/yaml M12 Benchmark Suite\n\n"
      val () = print "| Workload | Size | Elapsed (ms) | Throughput | Result |\n"
      val () = print "|---|---:|---:|---:|---|\n"

      (* 1. Streaming parse: 1 MiB multi-doc YAML *)
      val streamSrc = makeMultiDocYaml 12000
      val streamBytes = String.size streamSrc
      val (evCount, msStream) = timeMs (fn () =>
        YamlStream.fold (fn (_, _, n) => n + 1) 0 (YamlStream.fromString (YamlConfig.withLimits YamlConfig.unlimited YamlConfig.default) streamSrc))
      val () = print ("| `YamlStream.fold` (12k docs) | " ^ Int.toString streamBytes ^ " B | "
                      ^ fmt 1 msStream ^ " | " ^ fmt 2 (mbPerSec (streamBytes, msStream)) ^ " MiB/s | "
                      ^ Int.toString evCount ^ " events |\n")

      (* 2. Full ADT parse + encode on 2,000-entry mapping *)
      val cfgSrc = makeLargeCommentedConfig 2000
      val cfgBytes = String.size cfgSrc
      val (parsedVal, msParse) = timeMs (fn () => Yaml.parse cfgSrc)
      val (encodedStr, msEnc) = timeMs (fn () => Yaml.encode parsedVal)
      val () = print ("| `Yaml.parse` (2k entries, 4k lines) | " ^ Int.toString cfgBytes ^ " B | "
                      ^ fmt 1 msParse ^ " | " ^ fmt 2 (mbPerSec (cfgBytes, msParse)) ^ " MiB/s | "
                      ^ Int.toString (List.length (Yaml.keys parsedVal)) ^ " keys |\n")
      val () = print ("| `Yaml.encode` (2k entries) | " ^ Int.toString (String.size encodedStr) ^ " B | "
                      ^ fmt 1 msEnc ^ " | " ^ fmt 2 (mbPerSec (String.size encodedStr, msEnc)) ^ " MiB/s | ok |\n")

      (* 3. Surgical 1-key YamlDoc update on 4,000-line commented config *)
      val doc0 = YamlDoc.parse cfgSrc
      val targetPath = YamlPath.parseDot ".service_1000"
      val ((outStr, stats), msPatch) = timeMs (fn () =>
        let
          val strm0 = YamlDoc.parseStream cfgSrc
          val strm1 = YamlDoc.mapDocumentAt (strm0, 0, fn d =>
            YamlDoc.set (d, targetPath, Yaml.String "v2.0.0"))
        in
          (YamlDoc.streamToString strm1, YamlDoc.diffStats strm1)
        end)
      val _ = doc0
      val (_, msEditOnly) = timeMs (fn () =>
        YamlDoc.toString (YamlDoc.set (doc0, targetPath, Yaml.String "v2.0.0")))
      val pct = if #totalBytes stats > 0 then (Real.fromInt (#preservedBytes stats) * 100.0) / Real.fromInt (#totalBytes stats) else 0.0
      val () = print ("| `YamlDoc` parse+patch+emit (4k lines) | " ^ Int.toString (String.size outStr) ^ " B | "
                      ^ fmt 1 msPatch ^ " | " ^ fmt 2 (mbPerSec (String.size outStr, msPatch)) ^ " MiB/s | "
                      ^ fmt 1 pct ^ "% bytes preserved |\n")
      val () = print ("| `YamlDoc.set` + `toString` (pre-parsed) | " ^ Int.toString (String.size outStr) ^ " B | "
                      ^ fmt 1 msEditOnly ^ " | " ^ fmt 2 (mbPerSec (String.size outStr, msEditOnly)) ^ " MiB/s | "
                      ^ Int.toString (#rewrittenNodes stats) ^ " node rewritten |\n")
    in
      ()
    end

  val tests = Test.describe "yaml/bench" [
    Test.it "smoke streaming, ADT, encode, and surgical CST update" (fn () =>
      let
        val streamSrc = makeMultiDocYaml 50
        val evCount = YamlStream.fold (fn (_, _, n) => n + 1) 0 (YamlStream.fromString YamlConfig.default streamSrc)
        val cfgSrc = makeLargeCommentedConfig 100
        val v = Yaml.parse cfgSrc
        val enc = Yaml.encode v
        val strm0 = YamlDoc.parseStream cfgSrc
        val strm1 = YamlDoc.mapDocumentAt (strm0, 0, fn d =>
          YamlDoc.set (d, YamlPath.parseDot ".service_50", Yaml.String "v2.0.0"))
        val stats = YamlDoc.diffStats strm1
      in
        check ("50 docs streamed", evCount > 500);
        check ("100 keys parsed & re-encoded", Yaml.equal (Yaml.parse enc, v));
        check (">= 95% bytes preserved on 1-key edit",
          #preservedBytes stats * 100 >= #totalBytes stats * 95)
      end)
  ]
end

structure YamlBenchMain = Main (struct val name = "yaml/bench" val tests = YamlBench.tests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then
    YamlBench.runBench ()
  else
    YamlBenchMain.main ()
