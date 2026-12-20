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
  fun raisesIni (name : string) (cats : IniPos.error_category list) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn IniPos.IniError e => List.exists (fn c => #category e = c) cats | _ => false
    }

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

      (* 2. Exponential ExtendedInterpolation bomb across sections *)
      val cfgExt = IniConfig.withInterpolation IniConfig.ExtendedInterpolation cfgBasic
      val extBomb =
        "[s0]\nv = BBBBBBBBBBBBBBBB\n"
        ^ String.concat (List.tabulate (22, fn i =>
            "[s" ^ Int.toString (i + 1) ^ "]\nv = ${s" ^ Int.toString i ^ ":v}${s" ^ Int.toString i ^ ":v}\n"))

      (* 4. Deep non-cyclic chain exceeding default maxInterpolationDepth = 10 *)
      val deepChain =
        "[s]\nk0 = done\n"
        ^ String.concat (List.tabulate (20, fn i =>
            "k" ^ Int.toString (i + 1) ^ " = %(k" ^ Int.toString i ^ ")s\n"))

      (* 5. Giant line, continuation-line & value-byte flood bombs *)
      val smallLim : IniConfig.limits = {
        maxInputBytes = SOME 16384, maxLineBytes = SOME 1024, maxValueBytes = SOME 2048,
        maxContinuationLines = SOME 32, maxSections = SOME 40, maxEntries = SOME 80,
        maxInterpolationDepth = SOME 10, maxExpandedBytes = SOME 4096
      }
      val smallCfg = IniConfig.withLimits smallLim IniConfig.default
      val smallPy = IniConfig.withLimits smallLim IniConfig.python
    in
      BombHarness.runSuite {
        suite = "ini-bomb-bound",
        checks = [
          ("exp-basic-interp-bomb", fn () => raisesIni "exp-basic-interp-bomb" [IniPos.Limit] (fn () =>
            Ini.get (Ini.parseWith cfgBasic basicBomb, Ini.sec "s", "k22"))),
          ("exp-extended-interp-bomb", fn () => raisesIni "exp-extended-interp-bomb" [IniPos.Limit] (fn () =>
            Ini.get (Ini.parseWith cfgExt extBomb, Ini.sec "s22", "v"))),
          ("direct-interp-cycle", fn () => raisesIni "direct-interp-cycle" [IniPos.InterpolationCycle] (fn () =>
            Ini.get (Ini.parseWith IniConfig.python "[s]\na = %(a)s\n", Ini.sec "s", "a"))),
          ("cross-section-cycle", fn () => raisesIni "cross-section-cycle" [IniPos.InterpolationCycle] (fn () =>
            Ini.get (Ini.parseWith cfgExt "[a]\nx = ${b:y}\n[b]\ny = ${c:z}\n[c]\nz = ${a:x}\n", Ini.sec "a", "x"))),
          ("deep-interp-chain", fn () => raisesIni "deep-interp-chain" [IniPos.Limit] (fn () =>
            Ini.get (Ini.parseWith IniConfig.python deepChain, Ini.sec "s", "k20"))),
          ("giant-line-bomb", fn () => raisesIni "giant-line-bomb" [IniPos.Limit] (fn () =>
            Ini.parseWith smallCfg ("[s]\na = " ^ BombHarness.repeatStr ("x", 2000) ^ "\n"))),
          ("continuation-flood", fn () => raisesIni "continuation-flood" [IniPos.Limit] (fn () =>
            Ini.parseWith smallPy ("[s]\na = start\n" ^ BombHarness.repeatStr ("  more\n", 50)))),
          ("input-byte-flood", fn () => raisesIni "input-byte-flood" [IniPos.Limit] (fn () =>
            Ini.parseWith smallCfg (BombHarness.repeatStr ("# comment padding line 1234567890\n", 600)))),
          ("section-flood", fn () => raisesIni "section-flood" [IniPos.Limit] (fn () =>
            Ini.parseWith smallCfg (String.concat (List.tabulate (60, fn i => "[s" ^ Int.toString i ^ "]\n"))))),
          ("entry-flood", fn () => raisesIni "entry-flood" [IniPos.Limit] (fn () =>
            Ini.parseWith smallCfg ("[s]\n" ^ String.concat (List.tabulate (100, fn i => "k" ^ Int.toString i ^ " = 1\n"))))),
          ("invalid-utf8", fn () => raisesIni "invalid-utf8" [IniPos.Utf8] (fn () => Ini.parse "[s]\na = \255\254\n")),
          ("lone-utf16-surrogate", fn () => raisesIni "lone-utf16-surrogate" [IniPos.Encoding] (fn () =>
            Ini.parseBytes IniConfig.windows (Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wxD8, 0wx41, 0wx00]))),
          ("forbidden-bom", fn () => raisesIni "forbidden-bom" [IniPos.Encoding] (fn () =>
            Ini.parseBytes IniConfig.strict (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx5B, 0wx73, 0wx5D]))),
          ("unclosed-multiline-quote", fn () => raisesIni "unclosed-multiline-quote" [IniPos.Syntax] (fn () =>
            Ini.parseWith IniConfig.php "[s]\na = \"never closed\nline2\n")),
          ("oversized-header", fn () => raisesIni "oversized-header" [IniPos.Limit, IniPos.Syntax] (fn () =>
            Ini.parseWith smallCfg ("[" ^ BombHarness.repeatStr ("a", 2000) ^ "\n")))
        ]
      }
    end
end

val () = IniBombBound.main ()
