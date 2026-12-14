(* M11 capped-heap bomb-resistance proof: verifies all 8 adversarial INI bomb
   classes are cleanly rejected with IniPos.IniError inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. exponential BasicInterpolation bomb (Billion Laughs for INI)
     2. exponential ExtendedInterpolation bomb across sections
     3. direct & indirect interpolation cycles
     4. deep non-cyclic interpolation chain exceeding maxInterpolationDepth
     5. giant line / giant continuation / value-byte flood bombs
     6. section & entry count flood bombs
     7. malformed UTF-8, lone UTF-16 surrogates & forbidden BOM attacks
     8. unclosed multi-line quoted string & oversized header DoS *)
structure IniBombBound =
struct
  fun raisesIni (cats : IniPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle IniPos.IniError e => List.exists (fn c => #category e = c) cats

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun main () =
    let
      (* 1. Exponential BasicInterpolation bomb: 16 * 2^22 = 64 MiB from ~400 bytes *)
      val limInterp : IniConfig.limits = {
        maxInputBytes = SOME 65536, maxLineBytes = SOME 4096, maxValueBytes = SOME 4096,
        maxContinuationLines = SOME 100, maxSections = SOME 100, maxEntries = SOME 200,
        maxInterpolationDepth = SOME 30, maxExpandedBytes = SOME 4096
      }
      val cfgBasic = IniConfig.withLimits limInterp IniConfig.python
      val basicBomb =
        "[s]\nk0 = AAAAAAAAAAAAAAAA\n"
        ^ String.concat (List.tabulate (22, fn i =>
            "k" ^ Int.toString (i + 1) ^ " = %(k" ^ Int.toString i ^ ")s%(k" ^ Int.toString i ^ ")s\n"))
      val b1 = raisesIni [IniPos.Limit] (fn () =>
        Ini.get (Ini.parseWith cfgBasic basicBomb, Ini.sec "s", "k22"))

      (* 2. Exponential ExtendedInterpolation bomb across sections *)
      val cfgExt = IniConfig.withInterpolation IniConfig.ExtendedInterpolation cfgBasic
      val extBomb =
        "[s0]\nv = BBBBBBBBBBBBBBBB\n"
        ^ String.concat (List.tabulate (22, fn i =>
            "[s" ^ Int.toString (i + 1) ^ "]\nv = ${s" ^ Int.toString i ^ ":v}${s" ^ Int.toString i ^ ":v}\n"))
      val b2 = raisesIni [IniPos.Limit] (fn () =>
        Ini.get (Ini.parseWith cfgExt extBomb, Ini.sec "s22", "v"))

      (* 3. Direct & 4-hop interpolation cycles *)
      val b3a = raisesIni [IniPos.InterpolationCycle] (fn () =>
        Ini.get (Ini.parseWith IniConfig.python "[s]\na = %(a)s\n", Ini.sec "s", "a"))
      val b3b = raisesIni [IniPos.InterpolationCycle] (fn () =>
        Ini.get (Ini.parseWith cfgExt "[a]\nx = ${b:y}\n[b]\ny = ${c:z}\n[c]\nz = ${a:x}\n", Ini.sec "a", "x"))

      (* 4. Deep non-cyclic chain exceeding default maxInterpolationDepth = 10 *)
      val deepChain =
        "[s]\nk0 = done\n"
        ^ String.concat (List.tabulate (20, fn i =>
            "k" ^ Int.toString (i + 1) ^ " = %(k" ^ Int.toString i ^ ")s\n"))
      val b4 = raisesIni [IniPos.Limit] (fn () =>
        Ini.get (Ini.parseWith IniConfig.python deepChain, Ini.sec "s", "k20"))

      (* 5. Giant line, continuation-line & value-byte flood bombs *)
      val smallLim : IniConfig.limits = {
        maxInputBytes = SOME 16384, maxLineBytes = SOME 1024, maxValueBytes = SOME 2048,
        maxContinuationLines = SOME 32, maxSections = SOME 40, maxEntries = SOME 80,
        maxInterpolationDepth = SOME 10, maxExpandedBytes = SOME 4096
      }
      val smallCfg = IniConfig.withLimits smallLim IniConfig.default
      val smallPy = IniConfig.withLimits smallLim IniConfig.python
      val b5a = raisesIni [IniPos.Limit] (fn () =>
        Ini.parseWith smallCfg ("[s]\na = " ^ repeatStr ("x", 2000) ^ "\n"))
      val b5b = raisesIni [IniPos.Limit] (fn () =>
        Ini.parseWith smallPy ("[s]\na = start\n" ^ repeatStr ("  more\n", 50)))
      val b5c = raisesIni [IniPos.Limit] (fn () =>
        Ini.parseWith smallCfg (repeatStr ("# comment padding line 1234567890\n", 600)))

      (* 6. Section & entry count floods *)
      val b6a = raisesIni [IniPos.Limit] (fn () =>
        Ini.parseWith smallCfg (String.concat (List.tabulate (60, fn i => "[s" ^ Int.toString i ^ "]\n"))))
      val b6b = raisesIni [IniPos.Limit] (fn () =>
        Ini.parseWith smallCfg ("[s]\n" ^ String.concat (List.tabulate (100, fn i => "k" ^ Int.toString i ^ " = 1\n"))))

      (* 7. Malformed UTF-8, lone UTF-16LE surrogate & forbidden BOM *)
      val b7a = raisesIni [IniPos.Utf8] (fn () => Ini.parse "[s]\na = \255\254\n")
      val b7b = raisesIni [IniPos.Encoding] (fn () =>
        Ini.parseBytes IniConfig.windows (Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wxD8, 0wx41, 0wx00]))
      val b7c = raisesIni [IniPos.Encoding] (fn () =>
        Ini.parseBytes IniConfig.strict (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx5B, 0wx73, 0wx5D]))

      (* 8. Unclosed multi-line quoted string & oversized unclosed header *)
      val b8a = raisesIni [IniPos.Syntax] (fn () =>
        Ini.parseWith IniConfig.php "[s]\na = \"never closed\nline2\n")
      val b8b = raisesIni [IniPos.Limit, IniPos.Syntax] (fn () =>
        Ini.parseWith smallCfg ("[" ^ repeatStr ("a", 2000) ^ "\n"))

      val checks = [
        ("exp-basic-interp-bomb", b1),
        ("exp-extended-interp-bomb", b2),
        ("direct-interp-cycle", b3a),
        ("cross-section-cycle", b3b),
        ("deep-interp-chain", b4),
        ("giant-line-bomb", b5a),
        ("continuation-flood", b5b),
        ("input-byte-flood", b5c),
        ("section-flood", b6a),
        ("entry-flood", b6b),
        ("invalid-utf8", b7a),
        ("lone-utf16-surrogate", b7b),
        ("forbidden-bom", b7c),
        ("unclosed-multiline-quote", b8a),
        ("oversized-header", b8b)
      ]
      val failed = List.filter (fn (_, ok) => not ok) checks
    in
      if List.null failed then
        print ("PASS ini-bomb-bound: all " ^ Int.toString (List.length checks) ^ " bomb checks rejected under 16 MiB heap\n")
      else
        (print ("FAIL ini-bomb-bound: failed=" ^ String.concatWith "," (List.map #1 failed) ^ "\n");
         OS.Process.exit OS.Process.failure)
    end
end

val () = IniBombBound.main ()
