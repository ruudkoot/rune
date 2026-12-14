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
  fun raisesYaml (cats : YamlPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle YamlPos.YamlError e => List.exists (fn c => #category e = c) cats

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun main () =
    let
      (* 1. Billion Laughs alias bomb (10^9 leaves from ~400 bytes) *)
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
      val b1 = raisesYaml [YamlPos.Limit] (fn () => Yaml.parse lolBomb)

      (* 2. Cyclic aliases (direct & mapping-key self-cycle) *)
      val b2a = raisesYaml [YamlPos.CyclicAlias] (fn () => Yaml.parse "&a [ *a ]\n")
      val b2b = raisesYaml [YamlPos.CyclicAlias] (fn () => Yaml.parse "&a { k: *a }\n")
      val b2c = YamlNode.hasCycles (YamlNode.parse "&a [ *a ]\n")

      (* 3. Merge-key amplification bomb *)
      val mergeBomb =
        "m0: &m0 {k0: 1, k1: 2, k2: 3, k3: 4, k4: 5}\n"
        ^ "m1: &m1 {<<: [*m0, *m0, *m0, *m0, *m0]}\n"
        ^ "m2: &m2 {<<: [*m1, *m1, *m1, *m1, *m1]}\n"
        ^ "m3: &m3 {<<: [*m2, *m2, *m2, *m2, *m2]}\n"
        ^ "m4: &m4 {<<: [*m3, *m3, *m3, *m3, *m3]}\n"
        ^ "m5: &m5 {<<: [*m4, *m4, *m4, *m4, *m4]}\n"
        ^ "m6: &m6 {<<: [*m5, *m5, *m5, *m5, *m5]}\n"
        ^ "m7: &m7 {<<: [*m6, *m6, *m6, *m6, *m6]}\n"
      val b3 = raisesYaml [YamlPos.Limit] (fn () => Yaml.parseWith YamlConfig.compat11 mergeBomb)

      (* 4. Deep flow nesting bomb *)
      val flowSeqBomb = repeatStr ("[", 5000) ^ repeatStr ("]", 5000)
      val flowMapBomb = repeatStr ("{a: ", 2000) ^ "1" ^ repeatStr ("}", 2000)
      val b4a = raisesYaml [YamlPos.Limit] (fn () => Yaml.parse flowSeqBomb)
      val b4b = raisesYaml [YamlPos.Limit] (fn () => Yaml.parse flowMapBomb)

      (* 5. Deep block indentation bomb *)
      val blockLines =
        String.concat (List.tabulate (600, fn i =>
          CharVector.tabulate (i, fn _ => #" ") ^ "a:\n")) ^ CharVector.tabulate (600, fn _ => #" ") ^ "1\n"
      val b5 = raisesYaml [YamlPos.Limit] (fn () => Yaml.parse blockLines)

      (* 6. Unclosed simple-key lookahead bomb *)
      val longKey = "[" ^ repeatStr ("a", 200000) ^ ": 1]"
      val b6 = raisesYaml [YamlPos.Syntax, YamlPos.Limit] (fn () => Yaml.parse longKey)

      (* 7. Scalar, document-count & input-byte caps *)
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
      val b7a = raisesYaml [YamlPos.Limit] (fn () => Yaml.parseWith smallCfg ("a: \"" ^ repeatStr ("x", 5000) ^ "\"\n"))
      val b7b = raisesYaml [YamlPos.Limit] (fn () => Yaml.parseAllWith smallCfg (repeatStr ("---\n1\n", 25)))
      val b7c = raisesYaml [YamlPos.Limit] (fn () =>
        Yaml.parseBytes smallCfg (Byte.stringToBytes (repeatStr ("a: 1\n", 2000))))

      val allOk = b1 andalso b2a andalso b2b andalso b2c andalso b3
                  andalso b4a andalso b4b andalso b5 andalso b6
                  andalso b7a andalso b7b andalso b7c
    in
      print ((if allOk then "PASS" else "FAIL")
             ^ " yaml-bomb-bound: b1=" ^ Bool.toString b1
             ^ " b2=" ^ Bool.toString (b2a andalso b2b andalso b2c)
             ^ " b3=" ^ Bool.toString b3
             ^ " b4=" ^ Bool.toString (b4a andalso b4b)
             ^ " b5=" ^ Bool.toString b5
             ^ " b6=" ^ Bool.toString b6
             ^ " b7=" ^ Bool.toString (b7a andalso b7b andalso b7c) ^ "\n");
      if allOk then () else OS.Process.exit OS.Process.failure
    end
end

val () = YamlBombBound.main ()
