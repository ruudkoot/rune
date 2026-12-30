(* libraries: test/unit ini *)
(* Variable interpolation suite: Python BasicInterpolation, ExtendedInterpolation,
   DEFAULT fallback, custom hooks, escaping, cycle detection, depth & byte caps
   (docs/plans/lib/ini.md, M9). *)
structure IniInterpSuite =
struct
  val check = Expect.that

  fun raisesCat (cat : IniPos.error_category) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle IniPos.IniError e => #category e = cat

  fun testBasicInterpolation () =
    let
      val src =
        "[DEFAULT]\n"
        ^ "prefix = /usr/local\n"
        ^ "pct = 100%%\n"
        ^ "[paths]\n"
        ^ "bin = %(prefix)s/bin\n"
        ^ "rune = %(bin)s/rune\n"
        ^ "label = %(pct)s ready\n"
      val d = Ini.parseWith IniConfig.python src
      val p = Ini.sec "paths"
      val () = check ("basic recursive chain", Ini.get (d, p, "rune") = SOME "/usr/local/bin/rune")
      val () = check ("basic %% escape", Ini.get (d, p, "label") = SOME "100% ready")
      val () = check ("escapeBasic round-trip",
        IniInterp.expand IniInterp.basicOptions (fn _ => NONE)
          {section = "s", key = "k", raw = IniInterp.escapeBasic "50% + %(a)s"} = "50% + %(a)s")
      val () = check ("basic missing key",
        raisesCat IniPos.InterpolationMissing (fn () =>
          Ini.get (Ini.parseWith IniConfig.python "[s]\na = %(nope)s\n", Ini.sec "s", "a")))
      val () = check ("basic bad syntax lone %",
        raisesCat IniPos.InterpolationSyntax (fn () =>
          Ini.get (Ini.parseWith IniConfig.python "[s]\na = 50% off\n", Ini.sec "s", "a")))
      val () = check ("basic bad syntax %d",
        raisesCat IniPos.InterpolationSyntax (fn () =>
          Ini.get (Ini.parseWith IniConfig.python "[s]\na = %(x)d\n", Ini.sec "s", "a")))
    in
      ()
    end

  fun testExtendedInterpolation () =
    let
      val cfg = IniConfig.withInterpolation IniConfig.ExtendedInterpolation IniConfig.python
      val src =
        "[DEFAULT]\n"
        ^ "env = prod\n"
        ^ "[paths]\n"
        ^ "home = /srv/app\n"
        ^ "data = ${home}/data\n"
        ^ "[service]\n"
        ^ "dir = ${paths:data}/${env}\n"
        ^ "price = $$99\n"
      val d = Ini.parseWith cfg src
      val () = check ("extended cross-section + DEFAULT",
        Ini.get (d, Ini.sec "service", "dir") = SOME "/srv/app/data/prod")
      val () = check ("extended $$ escape",
        Ini.get (d, Ini.sec "service", "price") = SOME "$99")
      val frozen = Ini.resolveWith IniInterp.extendedOptions d
      val () = check ("resolveWith freezes values",
        Ini.getRaw (frozen, Ini.sec "service", "dir") = SOME (SOME "/srv/app/data/prod"))
      val () = check ("escapeExtended round-trip",
        IniInterp.expand IniInterp.extendedOptions (fn _ => NONE)
          {section = "s", key = "k", raw = IniInterp.escapeExtended "${foo} $bar"} = "${foo} $bar")
      val () = check ("extended bad syntax unclosed",
        raisesCat IniPos.InterpolationSyntax (fn () =>
          Ini.get (Ini.parseWith cfg "[s]\na = ${oops\n", Ini.sec "s", "a")))
      val () = check ("extended bad syntax multiple colons",
        raisesCat IniPos.InterpolationSyntax (fn () =>
          Ini.get (Ini.parseWith cfg "[s]\na = ${x:y:z}\n", Ini.sec "s", "a")))
      (* Custom fallback hook *)
      val optsFb : IniInterp.options = {
        mode = IniConfig.ExtendedInterpolation,
        maxDepth = 10,
        maxExpandedBytes = 4096,
        fallback = SOME (fn (NONE, "USER") => SOME "ruud" | _ => NONE)
      }
      val () = check ("custom fallback hook",
        IniInterp.expand optsFb (fn _ => NONE) {section = "s", key = "k", raw = "/home/${USER}"} = "/home/ruud")
    in
      ()
    end

  fun testCycleDepthAndSizeGuards () =
    let
      val dSelf = Ini.parseWith IniConfig.python "[s]\na = %(a)s\n"
      val () = check ("direct cycle rejected",
        raisesCat IniPos.InterpolationCycle (fn () => Ini.get (dSelf, Ini.sec "s", "a")))
      val d3 = Ini.parseWith IniConfig.python "[s]\na = %(b)s\nb = %(c)s\nc = %(a)s\n"
      val () = check ("3-hop cycle rejected",
        raisesCat IniPos.InterpolationCycle (fn () => Ini.get (d3, Ini.sec "s", "a")))

      val cfgExt = IniConfig.withInterpolation IniConfig.ExtendedInterpolation IniConfig.python
      val dCross = Ini.parseWith cfgExt "[a]\nx = ${b:y}\n[b]\ny = ${a:x}\n"
      val () = check ("cross-section cycle rejected",
        raisesCat IniPos.InterpolationCycle (fn () => Ini.get (dCross, Ini.sec "a", "x")))

      val chain =
        "[s]\nk0 = ok\n"
        ^ String.concat (List.tabulate (15, fn i =>
            "k" ^ Int.toString (i + 1) ^ " = %(k" ^ Int.toString i ^ ")s\n"))
      val () = check ("depth > 10 rejected",
        raisesCat IniPos.Limit (fn () => Ini.get (Ini.parseWith IniConfig.python chain, Ini.sec "s", "k15")))

      val limSmall : IniConfig.limits = {
        maxInputBytes = SOME 65536, maxLineBytes = SOME 4096, maxValueBytes = SOME 4096,
        maxContinuationLines = SOME 100, maxSections = SOME 100, maxEntries = SOME 100,
        maxInterpolationDepth = SOME 25, maxExpandedBytes = SOME 1024
      }
      val cfgBomb = IniConfig.withLimits limSmall IniConfig.python
      val bomb =
        "[s]\nk0 = AAAAAAAAAAAAAAAA\n"
        ^ String.concat (List.tabulate (10, fn i =>
            "k" ^ Int.toString (i + 1) ^ " = %(k" ^ Int.toString i ^ ")s%(k" ^ Int.toString i ^ ")s\n"))
      val () = check ("exponential bomb capped by maxExpandedBytes",
        raisesCat IniPos.Limit (fn () => Ini.get (Ini.parseWith cfgBomb bomb, Ini.sec "s", "k10")))

      (* Empty-string exponential CPU bomb (0 output bytes, 4^10 = 1,048,576 expansions) *)
      val emptyBombBasic =
        "[s]\nk0 =\n"
        ^ String.concat (List.tabulate (10, fn i =>
            let val prev = "%(k" ^ Int.toString i ^ ")s"
            in "k" ^ Int.toString (i + 1) ^ " = " ^ prev ^ prev ^ prev ^ prev ^ "\n" end))
      val () = check ("empty-string BasicInterpolation CPU bomb rejected",
        raisesCat IniPos.Limit (fn () => Ini.get (Ini.parseWith IniConfig.python emptyBombBasic, Ini.sec "s", "k10")))

      val emptyBombExt =
        "[s]\nk0 =\n"
        ^ String.concat (List.tabulate (10, fn i =>
            let val prev = "${k" ^ Int.toString i ^ "}"
            in "k" ^ Int.toString (i + 1) ^ " = " ^ prev ^ prev ^ prev ^ prev ^ "\n" end))
      val () = check ("empty-string ExtendedInterpolation CPU bomb rejected",
        raisesCat IniPos.Limit (fn () => Ini.get (Ini.parseWith cfgExt emptyBombExt, Ini.sec "s", "k10")))
    in
      ()
    end

  val suite =
    Test.describe "ini/interp" [
      Test.it "basic_interpolation" testBasicInterpolation,
      Test.it "extended_interpolation" testExtendedInterpolation,
      Test.it "cycle_depth_size_guards" testCycleDepthAndSizeGuards
    ]
end

structure IniInterpMain = Main (struct val name = "ini/interp" val tests = IniInterpSuite.suite end)
val () = IniInterpMain.main ()
