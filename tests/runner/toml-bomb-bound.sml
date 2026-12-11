(* M11 capped-heap bomb-resistance proof: verifies all 6 adversarial TOML bomb
   classes are cleanly rejected with TomlPos.TomlError inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. deep-array-nesting: 5,000 nested '[' arrays
     2. deep-inline-table-nesting: 2,000 nested '{a = ' inline tables
     3. giant-dotted-key: 5,000-segment dotted key chain
     4. huge-number-dos: 20,000-digit integer & giant float literal
     5. key-table-array-floods: maxKeys, maxTables, maxArrayItems, maxStringBytes, maxInputBytes
     6. malformed-utf8-and-control-chars: invalid UTF-8, lone surrogates, bare CR, NUL/DEL *)
structure TomlBombBound =
struct
  fun raisesToml (cats : TomlPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle TomlPos.TomlError e => List.exists (fn c => #category e = c) cats

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun main () =
    let
      (* 1. Deep array nesting bomb *)
      val arrBomb = "a = " ^ repeatStr ("[", 5000) ^ repeatStr ("]", 5000) ^ "\n"
      val b1 = raisesToml [TomlPos.Limit] (fn () => Toml.parse arrBomb)

      (* 2. Deep inline-table nesting bomb *)
      val tblBomb = "a = " ^ repeatStr ("{k = ", 2000) ^ "1" ^ repeatStr ("}", 2000) ^ "\n"
      val b2 = raisesToml [TomlPos.Limit] (fn () => Toml.parse tblBomb)

      (* 3. Giant dotted-key chain *)
      val dotBomb = repeatStr ("a.", 5000) ^ "z = 1\n"
      val b3 = raisesToml [TomlPos.Limit] (fn () => Toml.parse dotBomb)

      (* 4. Giant integer & float literal DoS *)
      val bigIntBomb = "n = " ^ repeatStr ("9", 20000) ^ "\n"
      val bigFltBomb = "f = 1." ^ repeatStr ("0", 20000) ^ "e999999999\n"
      val b4a = raisesToml [TomlPos.Limit] (fn () => Toml.parse bigIntBomb)
      val b4b = raisesToml [TomlPos.Limit] (fn () => Toml.parse bigFltBomb)

      (* 5. Key, table, array-item, string-byte & input-byte floods *)
      val smallLim : TomlConfig.limits = {
        maxDepth = SOME 32,
        maxKeySegments = SOME 32,
        maxKeys = SOME 100,
        maxTables = SOME 30,
        maxArrayItems = SOME 100,
        maxStringBytes = SOME 4096,
        maxNumberDigits = SOME 128,
        maxInputBytes = SOME 8192
      }
      val smallCfg = TomlConfig.withLimits smallLim TomlConfig.default
      val keyFlood = String.concat (List.tabulate (150, fn i => "k" ^ Int.toString i ^ " = 1\n"))
      val tblFlood = String.concat (List.tabulate (50, fn i => "[t" ^ Int.toString i ^ "]\n"))
      val arrFlood = "xs = [" ^ String.concatWith "," (List.tabulate (150, fn _ => "1")) ^ "]\n"
      val strFlood = "s = \"" ^ repeatStr ("x", 5000) ^ "\"\n"
      val inFlood = repeatStr ("# comment padding line 1234567890\n", 300)
      val b5a = raisesToml [TomlPos.Limit] (fn () => Toml.parseWith smallCfg keyFlood)
      val b5b = raisesToml [TomlPos.Limit] (fn () => Toml.parseWith smallCfg tblFlood)
      val b5c = raisesToml [TomlPos.Limit] (fn () => Toml.parseWith smallCfg arrFlood)
      val b5d = raisesToml [TomlPos.Limit] (fn () => Toml.parseWith smallCfg strFlood)
      val b5e = raisesToml [TomlPos.Limit] (fn () => Toml.parseWith smallCfg inFlood)

      (* 6. Malformed UTF-8, lone surrogates, bare CR & control chars *)
      val b6a = raisesToml [TomlPos.Utf8] (fn () => Toml.parse "a = \"\255\254\"\n")
      val b6b = raisesToml [TomlPos.Lexical] (fn () => Toml.parse "a = \"\\uD800\"\n")
      val b6c = raisesToml [TomlPos.ControlChar] (fn () => Toml.parse "a = 1\rb = 2\n")
      val b6d = raisesToml [TomlPos.ControlChar] (fn () => Toml.parse "# \000bad\n")

      val checks = [
        ("deep-array-nesting", b1),
        ("deep-inline-table-nesting", b2),
        ("giant-dotted-key", b3),
        ("huge-int-dos", b4a),
        ("huge-float-dos", b4b),
        ("key-flood", b5a),
        ("table-flood", b5b),
        ("array-item-flood", b5c),
        ("string-byte-flood", b5d),
        ("input-byte-flood", b5e),
        ("invalid-utf8", b6a),
        ("lone-surrogate", b6b),
        ("bare-cr", b6c),
        ("control-char", b6d)
      ]
      val failed = List.filter (fn (_, ok) => not ok) checks
    in
      if List.null failed then
        print ("PASS toml-bomb-bound: all " ^ Int.toString (List.length checks) ^ " bomb checks rejected under 16 MiB heap\n")
      else
        (print ("FAIL toml-bomb-bound: failed=" ^ String.concatWith "," (List.map #1 failed) ^ "\n");
         OS.Process.exit OS.Process.failure)
    end
end

val () = TomlBombBound.main ()
