(* libraries: test/unit toml *)
(* -O2 --count benchmarks for lib/toml (docs/plans/lib/toml.md, M12):
   stream fold, Toml.parse, Toml.encode, and TomlDoc 1-key surgical update vs full rewrite. *)
structure TomlBenchTest =
struct
  val check = Expect.that

  fun makeManifest (nSections : int) : string =
    let
      fun oneSec i =
        let val s = Int.toString i in
          "# Section " ^ s ^ "\n"
          ^ "[service_" ^ s ^ "]\n"
          ^ "host = \"svc-" ^ s ^ ".internal\"\n"
          ^ "port = " ^ Int.toString (8000 + i) ^ "  # listen port\n"
          ^ "enabled = true\n"
          ^ "tags = [\"prod\", \"tier-" ^ s ^ "\"]\n\n"
        end
    in
      String.concat (List.tabulate (nSections, oneSec))
    end

  val tests = [
    Test.it "bench 1: TomlStream.fold over 1000-section manifest" (fn () =>
      let
        val src = makeManifest 1000
        val count =
          TomlStream.fold (fn (_, _, acc) => acc + 1) 0 (TomlStream.fromString TomlConfig.default src)
      in
        check ("event count > 10000", count > 10000)
      end),

    Test.it "bench 2: Toml.parse and Toml.encode over 400-section manifest" (fn () =>
      let
        val src = makeManifest 400
        val v = Toml.parse src
        val out = Toml.encode v
      in
        check ("encoded non-empty", String.size out > 10000);
        check ("round-trip spot check",
          case Toml.getIn (["service_200", "port"], Toml.parse out) of
            SOME (Toml.Int n) => n = IntInf.fromInt 8200
          | _ => false)
      end),

    Test.it "bench 3: TomlDoc 1-key surgical update on 500-section commented manifest" (fn () =>
      let
        val src = makeManifest 500
        val d0 = TomlDoc.parse src
        val d1 = TomlDoc.set (d0, TomlPath.parse "service_250.port", Toml.Int (IntInf.fromInt 9999))
        val out = TomlDoc.toString d1
        val stats = TomlDoc.diffStats d1
      in
        check ("patched port", String.isSubstring "port = 9999  # listen port\n" out);
        check ("preserved > 99% of bytes", #preservedBytes stats * 100 >= #totalBytes stats * 99);
        check ("rewrittenItems = 1", #rewrittenItems stats = 1)
      end)
  ]

  val suite = Test.describe "toml/bench" tests
end

structure TomlBenchMain = Main (struct val name = "toml/bench" val tests = TomlBenchTest.suite end)
val () = TomlBenchMain.main ()
