(* The stages from Mid on, and nothing of a front end: the optional passes
   on Mid as a list a client makes, Lower, the target of --target. A front
   end calls lowOfMid with its list (docs/ir.md, What a front end gives
   Mid); Pipeline is Rune's, which adds the stages before Mid and the
   expansion of functors. The list is a seam, not a proof that a front end
   needs nothing else: the passes still read Pass's settings and
   Target.intBits, and a list in another order is a compiler no test has
   seen. *)
structure MidPipeline =
struct
  (* What Lower made of results in globals, checked after every lower, at
     level 0, always on (LowLint.results; docs/ir.md, Levels): its facts, by
     a function's global, which a known call in Low names by its id *)
  fun resultsFacts () : LowLint.results =
    let
      val globals = IntMap.foldli (fn (g, fid, m) => IntMap.insert (m, fid, g)) IntMap.empty (!Lower.globalFids)
    in
      {global = fn f => IntMap.find (globals, f), fields = fn g => IntMap.find (!Lower.slotFuns, g),
       slots = fn n => getOpt (IntMap.find (!Lower.slotGlobals, n), []), needed = Lower.needed,
       sum = fn g => Option.map Lower.sumsOf (IntMap.find (!Lower.sumFuns, g)),
       area = !Lower.areaOn, places = Lower.placesOf}
    end
  fun lowered (low : Low.program) : Low.program =
    (Pass.checkAt ("results", 0) (LowLint.results (resultsFacts ())) low; low)

  (* Mid's text read back after a stage that makes Mid, at level 3, after
     every stage (docs/ir.md, Levels) *)
  fun roundTrip (key : string) (p : Mid.program) : unit = Pass.checkAt (key ^ "-roundtrip", 3) MidText.roundTrip p

  (* The stage that makes Mid, from a front end's IR or from its text:
     MidLint at the boundary, level 1, with the value restriction
     (MidLint.checkHandedOver), and Mid's text read back -- from level 1
     with --mid-roundtrip, and at level 3 *)
  fun midStage (showIn : ('a -> string) option) (f : 'a -> Mid.program) : 'a -> Mid.program =
    Pass.stage {name = "mid", showIn = showIn, show = MidText.show,
                check = fn p => (Pass.checkAt ("mid", 1) MidLint.checkHandedOver p;
                                 Pass.checkAt ("mid-roundtrip", if !CompilerSettings.midRoundTrip then 1 else 3) MidText.roundTrip p),
                size = Mid.size}
               (fn x => Fault.mid ("mid", f x))

  (* The functor bodies a unit's basis decoded (UnitBasis; Expand.imported),
     linted at the next unit's passes, at level 0, always on: when they are
     read, the datatypes they name are not yet entered (E9). A whole
     program's passes take what they were given *)
  fun functorBodies () : unit =
    let val bodies = !MidLint.pendingBodies
    in
      MidLint.pendingBodies := [];
      if !Pass.whole orelse null bodies then ()
      else Pass.checkAt ("functor-body", 0) (List.app (fn f => MidLint.check [Mid.Funs [f]])) (List.rev bodies)
    end

  (* what the passes are told of the target --target names *)
  fun targetInfo () : Target.t = if !CompilerSettings.target = "registers" then Regs.info else Stack.info

  (* An optional pass on Mid (docs/ir.md): its name for the options, the
     level it runs from, what else must hold where it runs, and the pass.
     Each is linted at level 2 and read back at level 3 as a stage of Mid;
     the program after those of handedOver is still what the front ends
     hand over, held to the value restriction (MidLint.checkHandedOver) *)
  val handedOver = ["expand"]
  type midPass = {name : string, from : int, gate : unit -> bool, run : Mid.program -> Mid.program}
  fun pass (name : string, run : Mid.program -> Mid.program) : midPass =
    {name = name, from = 1, gate = fn () => true, run = run}
  (* the program's top level is all there is (Pass.whole): Shake goes by it *)
  fun wholeOnly (name : string, run : Mid.program -> Mid.program) : midPass =
    {name = name, from = 1, gate = fn () => !Pass.whole, run = run}

  (* What a level gives a whole program alone, by the names --passes and
     the levels go by (loopify by its setting's, --loopify), each with the
     level it runs from: what a program built in units (--units) goes
     without, whose code is another program's than the level's (docs/units.md,
     What a build in units goes without; ir-and-optimization M9). Each
     asks whether anything else names a function of the top level -- called
     once, a loop called from one place, one whose calls all take its results
     in globals or its tuple taken apart --, which a unit cannot know of a
     unit after it. A program made of its units' Mid (--units --whole) is a
     whole one. shake is not among them: in a unit it takes what the unit
     made for itself (Pass.laterNames). *)
  val wholePasses : (string * int) list = [("results", 1), ("reworkers", 2)]
  (* whether one of that name may run on what is being compiled *)
  fun here (name : string) : bool = !Pass.whole orelse not (List.exists (fn (n, _) => n = name) wholePasses)
  fun droppedInUnits (level : int) : string list =
    List.mapPartial (fn (n, from) => if level >= from then SOME n else NONE) wholePasses

  (* What a stage from Mid on does inside it, by the names --passes and the
     levels go by, with the level each runs from: no stages of their own
     (docs/ir.md, The pipeline). The levels are the owner's of 2026-12-20
     (ir-and-optimization D23, R38): `equality` from -O1, where tier 2 ran
     life 34.8% and boyer 13.8% fewer instructions with it; `once`
     (inline-once) and `results` from -O1 again, since 2026-12-23 (R62):
     M2 moved them to -O2, where each cost a compile of the compiler more
     than it saved its run (E4), and with every pass since, MLton's
     programs ran 3.5% fewer instructions at tier 2 with the two in the
     geometric mean, and tests/perf's 4.4% (docs/ir.md, The optimisation
     levels, with what they cost); `fspec`
     (specialisation for the functions of the top level given a function
     that does not call itself) from -O1, where MLton's programs ran 0.8%
     fewer instructions at tier 2 with it in the geometric mean (md5-s
     21.2%, tensor 4.9%) for 0.1% more of their compile, and the compiler
     compiled itself 1.1% dearer into 3.1% more code (M3); `cse`,
     Simplify's sharing of what a step before made, and `gvn`, the value
     numbering on Low, a stage of its own after lower, from -O1 (D10, M4),
     where MLton's programs ran 1.4% fewer instructions at tier 2 with each
     for 0.3% and 0.4% more of their compile, and the compiler compiled
     itself 4% cheaper with the two, which leave `registers` less to do;
     and `concat`, Simplify's joining of a chain of ^, from -O1 (D19, M6),
     where the compiler ran 0.5% fewer instructions at tier 2 with it for
     none of its compile. `hoist`, a stage on Low after gvn, no level runs
     (M5, R58; purposes) *)
  val parts : (string * string * int) list =
    [("simplify", "inline", 1), ("simplify", "specialise", 1), ("simplify", "equality", 1), ("simplify", "once", 1),
     ("simplify", "fspec", 1), ("simplify", "cse", 1), ("simplify", "concat", 1),
     ("lower", "results", 1), ("lower", "gvn", 1),
     ("lower", "hoist", Pass.noLevel)]
  fun partEnabled (name : string) : bool =
    case List.find (fn (_, n, _) => n = name) parts of
      SOME (_, _, from) => Pass.enabled (name, from) andalso here name
    | NONE => Error.bug ("no part " ^ name)
  (* What programs each pass or part that no level runs (Pass.noLevel) is
     for, by its name, which --help and docs/ir.md give: one that gains well
     on those, and not enough over a level's set of programs, or for what it
     costs them, to be a level's own (R58). --with-passes=P runs one beside
     the level's. A front end with passes of its own keeps a list of its
     own too, which it gives to unleveled *)
  val purposes : (string * string) list =
    [("hoist", "a loop reads the fields of a record that it never changes\n\
               \once before it: for programs whose time goes to loops\n\
               \over arrays and matrices kept in records, which run 3\n\
               \to 9% fewer instructions with it; any other gains\n\
               \nothing, and may lose up to 1%")]
  (* what Simplify and Lower are told to do besides: the parts the levels
     and --passes enable, and the settings of the optional optimisations
     (MidOptions, lib/compiler/settings.sml), which this reads for them so
     that no pass reads a global of a front end's *)
  fun simplifyOptions () : Simplify.options =
    {inline = partEnabled "inline", specialise = partEnabled "specialise", equality = partEnabled "equality",
     once = partEnabled "once", fspec = partEnabled "fspec", cse = partEnabled "cse",
     concat = partEnabled "concat",
     loopify = if here "loopify" then #loopify (!MidOptions.current) else MidOptions.Off, limits = MidOptions.limits (!Pass.level),
     maxArgs = #maxArgs (targetInfo ())}
  fun monoOptions () : Mono.options = {budget = #copyBudget (MidOptions.limits (!Pass.level))}
  (* results' values go through the VM's return area on the register
     target (Results.areaOn; mid-proposals M6); a setting of MidOptions for
     Lower would come in here *)
  fun lowerOptions () : {results : bool, area : bool} =
    {results = partEnabled "results", area = !CompilerSettings.target = "registers"}

  (* whether shake runs after simplify: where that has inlined, and what may
     name a function of the program is known *)
  fun sweeping () : bool =
    (!Pass.whole orelse isSome (!Pass.laterNames)) andalso Pass.enabled ("simplify", 1) andalso partEnabled "inline"

  (* The passes on Mid that any front end may run, in order, each where it
     is enabled (Pass.enabled, --passes). A client makes its own list with
     the functions below; nothing else names a pass. Shake runs again for
     what the inliner left of the functions it put in place, and there in a
     unit too, for those no unit after it can name (Pass.laterNames): right
     after simplify, whose dead functions the passes after it would work on
     (of 520,893 nodes it leaves of the compiler at -O1, 174,961: Shake.sweep
     made the compiler's compile of itself, from a list of files, 2.0%
     cheaper at -O1 and 7.7% at -O2, for the same code but for what the
     passes after it make of a function's uses, now that its dead ones are
     gone), and at the end, for what those leave. *)
  val standardPasses : midPass list =
    (* from -O0: what nothing reaches costs Lower and the target more than
       finding it (ir-and-optimization, E4: tests/perf's programs compiled
       24.4% dearer at -O0 without it than at -O1) *)
    [{name = "shake", from = 0, gate = fn () => !Pass.whole, run = Shake.program},
     pass ("lift", fn m => Lift.program (targetInfo ()) m),
     (* copies of polymorphic functions at the closed types they test
        equality at or are given functions at, for Simplify
        (ir-and-optimization M3, D13 B): from -O1, where MLton's programs
        ran 3.0% fewer instructions at tier 2 with them in the geometric
        mean (life 50.8%, zebra 39.4%, model-elimination 11.7%) for 0.6%
        more of their compile, and the compiler compiled itself 4.0%
        dearer. E8's eqho: copies for equality alone gained 0.4% less of
        MLton's for 3.0% less of the compiler's compile, copies of every
        polymorphic function 0.2% less, losing count-graphs 13.3%, for
        10.2% more *)
     pass ("mono", fn m => Mono.program (monoOptions ()) m),
     pass ("workers", fn m => Workers.program (targetInfo ()) m),
     pass ("simplify", fn m => Simplify.program (simplifyOptions ()) m),
     {name = "shake", from = 1, run = Shake.sweep, gate = sweeping},
     (* again for the local functions the inliner exposed, made and called
        in one body, which would otherwise be closures called through
        (ir-and-optimization M1, D15 A: boyer's get_rec, 83.5% of its
        unknown calls) *)
     {name = "lift", from = 1, run = fn m => Lift.program (targetInfo ()) m,
      gate = fn () => Pass.enabled ("simplify", 1) andalso partEnabled "inline"},
     (* a global whose value the inliner and Lift made a function of the
        top level is that function where it is used: its calls known, for
        resimplify (M3, D2 A). From -O2: at -O1, where nothing simplifies
        after it, MLton's programs ran 0.01% fewer instructions at tier 2
        with it in the geometric mean, for 0.1% more of their compile; at
        -O2 0.2% (tyan 7.8%) for 0.3% *)
     {name = "valfun", from = 2, run = Mono.valfun, gate = fn () => true},
     (* Workers again, on what Simplify's specialisation made, with the
        tuples loops carry flattened too (ir-and-optimization M8, D16 B:
        flat), from -O2, for whole programs. A body may make again a tuple
        it was given, which allocates: Simplify's summaries of what the
        functions do, which may say that it does not, are forgotten first.
        After valfun, whose known calls it takes the tuples from: MLton's
        md5 allocates 2% of what it did with reworkers first, and runs 16%
        fewer instructions of the VM's *)
     {name = "reworkers", from = 2, run = fn m => (Effects.clear (); Workers.again (targetInfo ()) m), gate = fn () => here "reworkers"},
     (* Simplify again, for what mono's copies, fspec's and valfun's known
        calls left it, from -O2 (M3): at -O1 it ran MLton's programs 1.4%
        fewer instructions at tier 2 in the geometric mean for 1.5% more of
        their compile, and made the compiler's compile of itself 6.8% dearer
        for none of its run; judged again as a part of -O1's set (R47, M2),
        it gained 15 of 48 programs by over 1% and lost knuth-bendix alone
        (1.0%), and still cost the compiler 6.4% of its compile and 0.36% of
        its run, MLton's programs 1.5% of their compile for 1.2% of their
        run: not cheap for its gain. Once: to a fixpoint, the six programs it
        serves most compiled 4.5% dearer for 0.1% fewer instructions, and
        M3's passes made the compiler's compile of itself 24.2% dearer where
        with one run they made it 12.1% *)
     {name = "resimplify", from = 2, run = fn m => Simplify.program (simplifyOptions ()) m, gate = fn () => true},
     pass ("refs", Refs.program),
     (* D15 C: calls of n arguments, which every engine tests the arity of (Uncurry) *)
     {name = "uncurry", from = 1, run = Uncurry.program, gate = fn () => true},
     {name = "shake", from = 1, run = Shake.program, gate = sweeping}]
  fun passNames (ps : midPass list) : string list = List.map #name ps
  (* every pass of that name gone; the others keep their order *)
  fun removePass (name : string) (ps : midPass list) : midPass list = List.filter (fn p => #name p <> name) ps
  (* p, before or after the first pass of that name *)
  fun insertBefore (name : string, p : midPass) (ps : midPass list) : midPass list =
    let
      fun go [] = Error.bug ("no pass " ^ name)
        | go (q :: rest) = if #name q = name then p :: q :: rest else q :: go rest
    in go ps end
  fun insertAfter (name : string, p : midPass) (ps : midPass list) : midPass list =
    let
      fun go [] = Error.bug ("no pass " ^ name)
        | go (q :: rest) = if #name q = name then q :: p :: rest else q :: go rest
    in go ps end
  (* p in place of every pass of that name *)
  fun replacePass (name : string, p : midPass) (ps : midPass list) : midPass list =
    List.map (fn q => if #name q = name then p else q) ps

  fun distinct (names : string list) : string list =
    List.foldl (fn (n, ns) => if List.exists (fn m => m = n) ns then ns else ns @ [n]) [] names
  (* of passes and parts, each a name and its level, those no level runs,
     with what each is for *)
  fun unleveled (purposes : (string * string) list) (levels : (string * int) list) : (string * string) list =
    List.map (fn name => case List.find (fn (n, _) => n = name) purposes of
                           SOME p => p
                         | NONE => Error.bug ("no level runs " ^ name ^ ", and nothing says what it is for"))
             (distinct (List.mapPartial (fn (n, from) => if from = Pass.noLevel then SOME n else NONE) levels))
  (* those of a list of passes on Mid, and of the stages after it *)
  fun byRequest (ps : midPass list) : (string * string) list =
    unleveled purposes (List.map (fn p => (#name p, #from p)) ps @ List.map (fn (_, n, from) => (n, from)) parts)
  (* the lines of a usage text on --with-passes, the text of each from
     column indent: the option's, and those of ps, what byRequest gives, a
     purpose of several lines where its text breaks them *)
  fun withPassesHelp (indent : int, ps : (string * string) list) : string =
    let
      fun line (head, text) =
        (if size head > indent - 2 then head ^ "\n" ^ StringCvt.padRight #" " indent "" else StringCvt.padRight #" " indent head)
        ^ text ^ "\n"
      fun pass (name, purpose) =
        String.concat (List.map (fn l => line ("", "  " ^ l)) (String.fields (fn c => c = #"\n") (name ^ ": " ^ purpose)))
    in
      line ("  --with-passes=P,...", "run these optional passes beside the level's (all: every")
      ^ line ("", "one that no level runs" ^ (if null ps then ", of which there is none)" else "):"))
      ^ String.concat (List.map pass ps)
    end
  (* The stages from Mid to the target's code, with ps the passes on Mid,
     by the names Pass.stage gives them *)
  fun stageNames (ps : midPass list) : string list =
    ["mid", "midcanon"] @ distinct (passNames ps) @ ["lower", "gvn", "hoist", "vmfuncs", "stack", "registers"]

  (* Mid to Low: the optional passes of the list, and Lower. Shake runs on a
     whole program only (Pass.whole), which is renumbered canonically first,
     as one made of its units' Mid is (MidCanon) *)
  fun lowOfMid (passes : midPass list) (mid : Mid.program) : Low.program =
    let
      (* no summary of a program before this one's (Effects): Simplify
         makes them of this one *)
      val () = Effects.clear ()
      (* nor what the units after an earlier unit may name of it *)
      val () = Pass.laterNames := NONE
      val mid =
        if !Pass.whole
        then Pass.stage {name = "midcanon", showIn = SOME MidText.show, show = MidText.show,
                         check = fn p => (Pass.checkAt ("midcanon", 1) (MidCanon.checkRenaming mid) p; roundTrip "midcanon" p),
                         size = Mid.size}
                        (fn m => Fault.mid ("midcanon", MidCanon.program m)) mid
        else mid
      (* the optional passes on Mid (docs/ir.md), each linted at level 2;
         whether one ran, so that the boundary before lower is linted at
         level 1 *)
      val passed = ref false
      fun optional ({name, from, gate, run} : midPass, m) =
        if Pass.enabled (name, from) andalso gate () then
          (passed := true;
           Pass.stage {name = name, showIn = SOME MidText.show, show = MidText.show,
                       check = fn p => (Pass.lintAt name (if List.exists (fn n => n = name) handedOver then MidLint.checkHandedOver
                                                          else MidLint.check) p;
                                        roundTrip name p), size = Mid.size}
                      (fn m => Fault.mid (name, run m)) m)
        else m
      val () = functorBodies ()
      val mid = List.foldl optional mid passes
      (* what Lower is given, at the boundary, where no pass's lint saw it
         (level 1 alone: every pass's lint at 2 did) *)
      val () = if !passed andalso Pass.lintLevel () = 1 then Pass.checkAt ("prelower", 1) MidLint.check mid else ()
      val low =
        Pass.stage {name = "lower", showIn = SOME MidText.show, show = Low.show,
                    check = fn p => (Pass.checkAt ("lower", 1) LowLint.check p; LowShapes.stage p), size = Low.size}
                   (fn m => lowered (Fault.low ("lower", Lower.program (lowerOptions ()) m))) mid
      (* a pass on Low, a stage of its own: the value numbering (Gvn), from
         -O1, and the reads moved out of loops (Hoist), on request. What
         they remove, rename and move keeps what results in globals keep,
         which is checked again from level 1 *)
      fun onLow (name, f) low =
        if partEnabled name then
          Pass.stage {name = name, showIn = SOME Low.show, show = Low.show,
                      check = fn p => (Pass.checkAt (name, 1) LowLint.check p;
                                       Pass.checkAt ("results", 1) (fn q => LowLint.results (resultsFacts ()) q) p;
                                       LowShapes.stage p),
                      size = Low.size}
                     (fn l => Fault.low (name, f l)) low
        else low
    in
      onLow ("hoist", Hoist.program) (onLow ("gvn", Gvn.program) low)
      (* what the stages after do not read goes (docs/ir.md, What a compile
         keeps); a unit's summaries stay until those of its exports are
         taken (Pipeline.unitOf) *)
      before (LowShapes.forget (); if !Pass.whole then Effects.clear () else ())
    end

  (* The check of a program's stack code (the linting roadmap's D11 and
     M10): the loader's checks and RbcCheck, on the code as its file has
     it. They are src/isa's, built with the driver (rune.build,
     src/driver/stackcheck.sml, which sets this) and not with the compiler
     library, whose files are its own; elsewhere it checks nothing. A
     refusal is Error.Bug. *)
  val stackCheck : (Code.program -> unit) ref = ref (fn _ => ())
  val () = CompilerState.cellRoot ("MidPipeline.stackCheck", stackCheck)
  (* it, from level 2 of the lint (the roadmap's D12), as a check of
     Pass.checkAt, which --pass-stats counts as "rbccheck"; RUNE_RBCCHECK=1
     runs it at every level, to measure it, and 0 at none *)
  fun checkStack (p : Code.program) : unit =
    case OS.Process.getEnv "RUNE_RBCCHECK" of
      SOME "0" => ()
    | SOME "" => Pass.checkAt ("rbccheck", 2) (!stackCheck) p
    | SOME _ => Pass.checkAt ("rbccheck", Pass.off) (!stackCheck) p
    | NONE => Pass.checkAt ("rbccheck", 2) (!stackCheck) p

  (* The native back end (lib/native/backend, the ir-and-optimization
     roadmap's M13): where --native asks (CompilerSettings.native), the
     Low and the register code of a whole program made into an image of
     native code, which nativeWrite writes beside the program's file once
     that is written. They are the back end's, built with the driver
     (rune.build, lib/native/backend/native.sml, which sets them) and not
     with the compiler library; elsewhere they do nothing. A program linked
     of units comes to the hook from MidNative, with the Low of the units
     compiled in this process alone. *)
  val nativeHook : (Low.program * Code.program -> unit) ref = ref (fn _ => ())
  val () = CompilerState.cellRoot ("MidPipeline.nativeHook", nativeHook)
  val nativeWrite : (string -> unit) ref = ref (fn _ => ())
  val () = CompilerState.cellRoot ("MidPipeline.nativeWrite", nativeWrite)

  (* Low to the code of the target --target names *)
  fun targetStage (low : Low.program) : Code.program =
    if !CompilerSettings.target = "registers" then
      (* the code checked (RegVerify) as the stage's check, from level 1 or
         where RUNE_REGVERIFY says; corrupted first where
         RUNE_REGVERIFY_INJECT says, for the check's tests *)
      let
        fun registers low =
          let
            val () = Code.noting := RegVerify.reads ()
            val code = Pass.stage {name = "registers", showIn = SOME Low.show, show = Code.dump, check = RegVerify.stage,
                                   size = Code.size}
                                  (RegVerify.inject o Regs.program) low
          in if !Code.noting then (Code.noting := false; Code.unnoted code) else code end
      in
        (* a unit's code is never native: only a whole program's, which
           --units --whole makes of the units' Mid at the end. Low is kept
           through the stage for the back end alone: elsewhere nothing
           reads it after, and Regs lets go of each function's once it has
           made its code *)
        if !CompilerSettings.native andalso !Pass.whole then
          let
            (* with the functions that the VM would else add to the program
               as it loads it, for which there would be no native code *)
            val low = low @ Pass.stage {name = "vmfuncs", showIn = NONE, show = Low.show,
                                        check = Pass.checkAt ("vmfuncs", 1) LowLint.check, size = Low.size} VmFuncs.program low
            val code = registers low
          in !nativeHook (low, code); code end
        else registers low
      end
    else
      (* a whole program's, as the stage's check; a unit's is checked in
         the program it is linked into (Main.linkUnits) *)
      Pass.stage {name = "stack", showIn = SOME Low.show, show = Code.dump,
                  check = fn p => if !Pass.whole then checkStack p else (), size = Code.size}
                 Stack.program low

  (* A unit's Low made into its code, with what the linker needs of it.
     What it defines is read of its Low before the target's stage, so that
     nothing keeps its Low through that stage (targetStage) *)
  fun sessionCode (low : Low.program) : Link.sessionCode =
    let
      val defines = Link.defines low
      val code = targetStage low
    in
      {code = code, globals = IntMap.toList (!Code.globals), defines = defines,
       imports = List.map (fn (s, i) => (i, s)) (IntMap.toList (!Lower.imported)),
       exports = IntMap.toList (!Lower.globalFids)}
    end

  (* the fingerprint of the bytecode --target names *)
  fun fingerprint () : int = if !CompilerSettings.target = "registers" then RegCodes.fingerprint else Opcodes.fingerprint

  (* The lint level recorded on compiled bytecode entries: at most 2, and
     downgraded to 0 when `RegVerify` is inactive (`B21`). *)
  fun codeLintLevel () : int =
    let val l = Int.min (Pass.lintLevel (), 2)
    in if l >= 1 andalso not (isSome (RegVerify.level ())) then 0 else l end

  (* Shared back-end store configuration settings (including `Pass.fuel` for
     `B19`, ISA fingerprint, target, optimization level, passes, integer
     width, cast checks, and `MidOptions`). *)
  fun codeSettings () : (string * string) list =
    [("unitfile", Int.toString UnitFile.version),
     ("isa", Int.toString (fingerprint ())),
     ("target", !CompilerSettings.target),
     ("level", Int.toString (!Pass.level)),
     ("fuel", case !Pass.fuel of NONE => "-" | SOME n => Int.toString n),
     ("passes", case !Pass.only of NONE => "-" | SOME ps => String.concatWith "," ps),
     ("intbits", Int.toString (!Target.intBits))]
    @ (if null (!Pass.also) then [] else [("with-passes", String.concatWith "," (!Pass.also))])
    @ (if !Lower.checkCasts then [("check-casts", "1")] else [])
    @ MidOptions.settings ()
end
