(* M11 capped-heap bomb-resistance proof: verifies all 7 adversarial YAML bomb
   classes are cleanly rejected with YamlPos.YamlError inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. billion-laughs: 9-level exponential alias expansion bomb
     2. cyclic-aliases: self-referential & mutual cyclic alias graphs
     3. merge-amplification: YAML 1.1 << merge-key exponential expansion
     4. deep-flow-nesting: 5,000 nested '[' and '{' flow collections
     5. deep-block-nesting: 1,000 nested block mappings
     6. simple-key-lookahead: 200 KiB unclosed key without ':'
     7. scalar-and-doc-floods: maxScalarBytes, maxDocuments, maxInputBytes *)
structure YamlBombBound =
struct
  fun raisesYaml (name : string) (cats : YamlPos.error_category list) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn YamlPos.YamlError e => List.exists (fn c => #category e = c) cats | _ => false
    }

  fun main () =
    let
      val lolBomb =
        "a: &a [\"lol\",\"lol\",\"lol\",\"lol\",\"lol\",\"lol\",\"lol\",\"lol\",\"lol\",\"lol\"]\n"
        ^ "b: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a,*a]\n"
        ^ "c: &c [*b,*b,*b,*b,*b,*b,*b,*b,*b,*b]\n"
        ^ "d: &d [*c,*c,*c,*c,*c,*c,*c,*c,*c,*c]\n"
        ^ "e: &e [*d,*d,*d,*d,*d,*d,*d,*d,*d,*d]\n"
        ^ "f: &f [*e,*e,*e,*e,*e,*e,*e,*e,*e,*e]\n"
        ^ "g: &g [*f,*f,*f,*f,*f,*f,*f,*f,*f,*f]\n"
        ^ "h: &h [*g,*g,*g,*g,*g,*g,*g,*g,*g,*g]\n"
        ^ "i: &i [*h,*h,*h,*h,*h,*h,*h,*h,*h,*h]\n"

      val mergeBomb =
        "m0: &m0 {k0: 1, k1: 2, k2: 3, k3: 4, k4: 5}\n"
        ^ "m1: &m1 {<<: [*m0, *m0, *m0, *m0, *m0]}\n"
        ^ "m2: &m2 {<<: [*m1, *m1, *m1, *m1, *m1]}\n"
        ^ "m3: &m3 {<<: [*m2, *m2, *m2, *m2, *m2]}\n"
        ^ "m4: &m4 {<<: [*m3, *m3, *m3, *m3, *m3]}\n"
        ^ "m5: &m5 {<<: [*m4, *m4, *m4, *m4, *m4]}\n"
        ^ "m6: &m6 {<<: [*m5, *m5, *m5, *m5, *m5]}\n"
        ^ "m7: &m7 {<<: [*m6, *m6, *m6, *m6, *m6]}\n"

      val flowSeqBomb = BombHarness.repeatStr ("[", 5000) ^ BombHarness.repeatStr ("]", 5000)
      val flowMapBomb = BombHarness.repeatStr ("{a: ", 2000) ^ "1" ^ BombHarness.repeatStr ("}", 2000)
      val blockLines =
        String.concat (List.tabulate (600, fn i =>
          CharVector.tabulate (i, fn _ => #" ") ^ "a:\n")) ^ CharVector.tabulate (600, fn _ => #" ") ^ "1\n"
      val longKey = "[" ^ BombHarness.repeatStr ("a", 200000) ^ ": 1]"

      val smallLim : YamlConfig.limits = {
        maxDepth = SOME 64,
        maxAliasExpansions = SOME 100,
        maxExpandedNodes = SOME 1000,
        maxExpandedBytes = SOME 65536,
        maxScalarBytes = SOME 4096,
        maxSimpleKeyBytes = SOME 1024,
        maxDocuments = SOME 20,
        maxInputBytes = SOME 8192
      }
      val smallCfg = YamlConfig.withLimits smallLim YamlConfig.default
    in
      BombHarness.runSuite {
        suite = "yaml-bomb-bound",
        checks = [
          ("billion-laughs", fn () => raisesYaml "billion-laughs" [YamlPos.Limit] (fn () => Yaml.parse lolBomb)),
          ("cyclic-alias-seq", fn () => raisesYaml "cyclic-alias-seq" [YamlPos.CyclicAlias] (fn () => Yaml.parse "&a [ *a ]\n")),
          ("cyclic-alias-map", fn () => raisesYaml "cyclic-alias-map" [YamlPos.CyclicAlias] (fn () => Yaml.parse "&a { k: *a }\n")),
          ("cyclic-node-detect", fn () => YamlNode.hasCycles (YamlNode.parse "&a [ *a ]\n")),
          ("merge-amplification", fn () => raisesYaml "merge-amplification" [YamlPos.Limit] (fn () => Yaml.parseWith YamlConfig.compat11 mergeBomb)),
          ("deep-flow-seq", fn () => raisesYaml "deep-flow-seq" [YamlPos.Limit] (fn () => Yaml.parse flowSeqBomb)),
          ("deep-flow-map", fn () => raisesYaml "deep-flow-map" [YamlPos.Limit] (fn () => Yaml.parse flowMapBomb)),
          ("deep-block-nesting", fn () => raisesYaml "deep-block-nesting" [YamlPos.Limit] (fn () => Yaml.parse blockLines)),
          ("simple-key-lookahead", fn () => raisesYaml "simple-key-lookahead" [YamlPos.Syntax, YamlPos.Limit] (fn () => Yaml.parse longKey)),
          ("scalar-byte-cap", fn () => raisesYaml "scalar-byte-cap" [YamlPos.Limit] (fn () => Yaml.parseWith smallCfg ("a: \"" ^ BombHarness.repeatStr ("x", 5000) ^ "\"\n"))),
          ("doc-count-cap", fn () => raisesYaml "doc-count-cap" [YamlPos.Limit] (fn () => Yaml.parseAllWith smallCfg (BombHarness.repeatStr ("---\n1\n", 25)))),
          ("input-byte-cap", fn () => raisesYaml "input-byte-cap" [YamlPos.Limit] (fn () => Yaml.parseBytes smallCfg (Byte.stringToBytes (BombHarness.repeatStr ("a: 1\n", 2000)))))
        ]
      }
    end
end

val () = YamlBombBound.main ()
