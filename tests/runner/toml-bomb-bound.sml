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
  fun raisesToml (name : string) (cats : TomlPos.error_category list) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn TomlPos.TomlError e => List.exists (fn c => #category e = c) cats | _ => false
    }

  fun main () =
    let
      val arrBomb = "a = " ^ BombHarness.repeatStr ("[", 5000) ^ BombHarness.repeatStr ("]", 5000) ^ "\n"
      val tblBomb = "a = " ^ BombHarness.repeatStr ("{k = ", 2000) ^ "1" ^ BombHarness.repeatStr ("}", 2000) ^ "\n"
      val dotBomb = BombHarness.repeatStr ("a.", 5000) ^ "z = 1\n"
      val bigIntBomb = "n = " ^ BombHarness.repeatStr ("9", 20000) ^ "\n"
      val bigFltBomb = "f = 1." ^ BombHarness.repeatStr ("0", 20000) ^ "e999999999\n"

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
      val strFlood = "s = \"" ^ BombHarness.repeatStr ("x", 5000) ^ "\"\n"
      val inFlood = BombHarness.repeatStr ("# comment padding line 1234567890\n", 300)
    in
      BombHarness.runSuite {
        suite = "toml-bomb-bound",
        checks = [
          ("deep-array-nesting", fn () => raisesToml "deep-array-nesting" [TomlPos.Limit] (fn () => Toml.parse arrBomb)),
          ("deep-inline-table-nesting", fn () => raisesToml "deep-inline-table-nesting" [TomlPos.Limit] (fn () => Toml.parse tblBomb)),
          ("giant-dotted-key", fn () => raisesToml "giant-dotted-key" [TomlPos.Limit] (fn () => Toml.parse dotBomb)),
          ("huge-int-dos", fn () => raisesToml "huge-int-dos" [TomlPos.Limit] (fn () => Toml.parse bigIntBomb)),
          ("huge-float-dos", fn () => raisesToml "huge-float-dos" [TomlPos.Limit] (fn () => Toml.parse bigFltBomb)),
          ("key-flood", fn () => raisesToml "key-flood" [TomlPos.Limit] (fn () => Toml.parseWith smallCfg keyFlood)),
          ("table-flood", fn () => raisesToml "table-flood" [TomlPos.Limit] (fn () => Toml.parseWith smallCfg tblFlood)),
          ("array-item-flood", fn () => raisesToml "array-item-flood" [TomlPos.Limit] (fn () => Toml.parseWith smallCfg arrFlood)),
          ("string-byte-flood", fn () => raisesToml "string-byte-flood" [TomlPos.Limit] (fn () => Toml.parseWith smallCfg strFlood)),
          ("input-byte-flood", fn () => raisesToml "input-byte-flood" [TomlPos.Limit] (fn () => Toml.parseWith smallCfg inFlood)),
          ("invalid-utf8", fn () => raisesToml "invalid-utf8" [TomlPos.Utf8] (fn () => Toml.parse "a = \"\255\254\"\n")),
          ("lone-surrogate", fn () => raisesToml "lone-surrogate" [TomlPos.Lexical] (fn () => Toml.parse "a = \"\\uD800\"\n")),
          ("bare-cr", fn () => raisesToml "bare-cr" [TomlPos.ControlChar] (fn () => Toml.parse "a = 1\rb = 2\n")),
          ("control-char", fn () => raisesToml "control-char" [TomlPos.ControlChar] (fn () => Toml.parse "# \000bad\n"))
        ]
      }
    end
end

val () = TomlBombBound.main ()
