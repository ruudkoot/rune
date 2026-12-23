(* The passes of the compiler and what can be asked of each
   (docs/plans/middle-end.md, M2; docs/ir.md): every stage from one
   intermediate representation to the next is run by `stage`, which prints
   it before or after when asked (--dump-before, --dump-after), checks what
   it made (--lint), and says what it cost (--pass-stats). A pass that
   rewrites asks `spend` before each rewrite, so that --fuel can stop the
   rewriting after N of them: halving N finds the one rewrite that breaks a
   program (bin/rune-measure bisect-fuel). *)
structure Pass =
struct
  (* The optimisation level, -O0 to -O4, and the options of the passes.
     The levels are the owner's (ir-and-optimization D23, R38; docs/ir.md,
     The optimisation levels, whose first table this is): each a rule for
     the passes it adds and a budget against -O1's compile of the same
     input, its whole compile time and its code, its passes judged as a
     set by what the set gains at tier 2.

       level  what it is              a pass is there if          compile  code
       0      the fastest compile     it makes the compile        less     -
                                      faster than -O1's
       1      the baseline, the       it is cheap for a high      1        1
              default, which Rune     gain; never judged
              builds itself with      against -O0
       2      more for the run        it adds to -O2's gain       <= 4     <= 2
       3      more still              it adds to -O3's gain       <= 16    <= 4
       4      past -O3's budget, or   -                           -        -
              experimental; today -O3

     A pass or part says the level it runs from (Pipeline.parts,
     MidPipeline.parts, standardPasses), and Simplify's limits are the
     level's (MidOptions.atLevel). One that gains well on some programs and
     not enough over the set for any level says noLevel, and runs where
     --with-passes names it (R58). *)
  val level = ref 1
  val () = CompilerState.cellRoot ("Pass.level", level)
  val only : string list option ref = ref NONE     (* --passes: the optional passes to run *)
  val () = CompilerState.cellRoot ("Pass.only", only)
  (* --with-passes: passes to run beside those of the level, or of --passes *)
  val also : string list ref = ref []
  val () = CompilerState.cellRoot ("Pass.also", also)
  val dumpBefore : string list ref = ref []
  val () = CompilerState.cellRoot ("Pass.dumpBefore", dumpBefore)
  val dumpAfter : string list ref = ref []
  val () = CompilerState.cellRoot ("Pass.dumpAfter", dumpAfter)
  (* The level of lint (docs/ir.md, Levels; linting roadmap, D13): which
     checks run, each from its level up --
       off (~1), none of those level 0 adds;
       0, what is always on: the invariant of results, the functor bodies a
          unit decoded, linted at the next unit's passes;
       1, the boundaries: LambdaLint after translate, MidLint after mid and
          before lower, midcanon's renaming, LowLint after lower;
       2, every pass, and inside simplify and a unit's code read back: what
          the tests compile with (bin/rune-test sets RUNE_LINT=2);
       3, Mid's text read back after every stage of Mid, for one tier.
     --lint=N gives it (lintGiven; a bare --lint is 2, --lint=off is off),
     else RUNE_LINT (a level, off, or anything else not empty, 2), else
     lintDefault: 0 for rune, 1 for the REPL and the compiler library. *)
  val off = ~1
  val lintGiven : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Pass.lintGiven", lintGiven)
  val lintDefault = ref 0
  val () = CompilerState.cellRoot ("Pass.lintDefault", lintDefault)
  (* a level as --lint= and RUNE_LINT say it: NONE for none given *)
  fun levelOf (s : string) : int option =
    case s of
      "" => NONE
    | "off" => SOME off
    | "0" => SOME 0
    | "1" => SOME 1
    | "2" => SOME 2
    | "3" => SOME 3
    | _ => SOME 2
  fun lintLevel () : int =
    case !lintGiven of
      SOME n => n
    | NONE =>
        case Option.mapPartial levelOf (OS.Process.getEnv "RUNE_LINT") of
          SOME n => n
        | NONE => !lintDefault
  (* whether the checks of the level run *)
  fun linting' (level : int) : bool = lintLevel () >= level
  (* whether every pass is checked, as --lint did before its levels *)
  fun linting () = linting' 2
  val stats = ref false
  val () = CompilerState.cellRoot ("Pass.stats", stats)
  (* the live heap's bytes after a full collection, where the program can
     ask its runtime (Rune's own main sets it; the hosts' builds cannot):
     --pass-stats with RUNE_MEM set prints it after each unit *)
  val liveBytes : (unit -> int) ref = ref (fn () => ~1)
  val () = CompilerState.cellRoot ("Pass.liveBytes", liveBytes)
  (* the bytecode instructions the process has run, where it can ask its
     runtime (Rune's own main sets it): --pass-stats counts each check's *)
  val instructions : (unit -> int) ref = ref (fn () => ~1)
  val () = CompilerState.cellRoot ("Pass.instructions", instructions)
  (* the bytes the process has allocated, where it can ask its runtime
     (Rune's own main sets it) *)
  val allocated : (unit -> int) ref = ref (fn () => ~1)
  val () = CompilerState.cellRoot ("Pass.allocated", allocated)
  (* --pass-stats=count: each stage's line, and each check's, gives the
     instructions it ran and the bytes it allocated too, where the runtime
     counts them: what the scaling guard holds a stage to (tests/scale,
     docs/plans/performance/big-adts.md, D1) *)
  val counting = ref false
  val () = CompilerState.cellRoot ("Pass.counting", counting)
  (* the compiler's counters of names -- stamps, type names, functions,
     labels -- which no check may move (each module that keeps one says so,
     `counter`): a check that took a fresh name would make the names after
     it others than a compile without it does, and one did hide a bug it
     should have caught (docs/plans/correctness/linting.md, E3) *)
  val counters : int ref list ref = ref [Stamp.counter]
  val () = CompilerState.cellRoot ("Pass.counters", counters)
  fun counter (r : int ref) : unit = counters := r :: !counters
  fun countersNow () : int list = List.map ! (!counters)
  val fuel : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Pass.fuel", fuel)

  (* Whether the passes see the whole program (docs/plans/incremental-
     compilation.md, M2). With --units they see one unit at a time, after
     the units before it, and every top-level binding may be named by a unit
     after it (but laterNames): neither Workers nor Simplify drops a
     function of the top level it no longer names. *)
  val whole = ref true
  val () = CompilerState.cellRoot ("Pass.whole", whole)

  (* In a unit, whether a unit after it may name a global of its top level:
     NONE where nothing has said, as at the start of every program's passes
     (MidPipeline.lowOfMid), and then each may be. Expand says it, once what
     the unit's basis names is settled: one the unit defines then, but not
     its own copies of earlier units' functions, nor any that a pass after it
     makes a global -- a function Lift or Workers made, a copy of Mono's or of
     Simplify's. Those go
     where nothing uses them, in a unit too (Shake, and Workers of the
     wrappers; ir-and-optimization M9). *)
  val laterNames : (int -> bool) option ref = ref NONE
  val () = CompilerState.cellRoot ("Pass.laterNames", laterNames)

  (* the level of a pass that no level runs, past them all *)
  val noLevel = 1000

  (* Whether an optional pass runs at the level given: --passes names the
     ones to run, whatever the level; otherwise a pass runs from its level
     up; and --with-passes names others besides, `all` every one that no
     level runs. *)
  fun enabled (name : string, fromLevel : int) : bool =
    (case !only of
       SOME names => List.exists (fn n => n = name) names
     | NONE => !level >= fromLevel)
    orelse List.exists (fn n => n = name orelse n = "all" andalso fromLevel = noLevel) (!also)

  (* Whether a rewrite may be made: always, unless --fuel has run out. *)
  fun spend () : bool =
    case !fuel of
      NONE => true
    | SOME 0 => false
    | SOME n => (fuel := SOME (n - 1); true)

  fun asked (names : string list ref, name : string) =
    List.exists (fn n => n = name orelse n = "all") (!names)

  fun eprint s = TextIO.output (TextIO.stdErr, s)

  (* --pass-stats accounts for the whole compile: how deep the stages are
     nested where the compile is (a unit's stages run inside the stage that
     makes its code, with --units), and the processor time of the outermost
     ones, which `finish` shows beside the process's total *)
  val depth = ref 0
  val () = CompilerState.cellRoot ("Pass.depth", depth)
  val outer = ref Time.zeroTime
  val () = CompilerState.cellRoot ("Pass.outer", outer)
  (* what the outermost stages spent apart from their own time: counting
     the size of what they made (--pass-stats), and printing (--dump-before,
     --dump-after) and checking it (--lint) *)
  val sizes = ref Time.zeroTime
  val () = CompilerState.cellRoot ("Pass.sizes", sizes)
  val checks = ref Time.zeroTime
  val () = CompilerState.cellRoot ("Pass.checks", checks)
  (* each check, at every depth -- a unit's stages run inside unit-passes
     -- by its key (checkAt), in the order they first ran: how many times
     it ran, the processor time and the instructions it took, and what it
     counted (tally) *)
  type checkCount = {runs : int ref, time : Time.time ref, instructions : int ref, bytes : int ref,
                     tallies : (string * int ref) list ref}
  val checked : (string * checkCount) list ref = ref []
  val () = CompilerState.cellRoot ("Pass.checked", checked)
  (* the check running now, where --pass-stats counts *)
  val current : checkCount option ref = ref NONE
  val () = CompilerState.cellRoot ("Pass.current", current)
  (* n more of what the check running now counts -- LowLint's downcasts,
     the shapes it checked -- which --pass-stats gives on its line, after
     its instructions, ", N WHAT" *)
  fun tally (what : string, n : int) : unit =
    case (!stats, !current) of
      (true, SOME {tallies, ...}) =>
        (case List.find (fn (w, _) => w = what) (!tallies) of
           SOME (_, r) => r := !r + n
         | NONE => tallies := !tallies @ [(what, ref n)])
    | _ => ()

  (* the processor time the process has taken: from its start, with the
     collector's. Every stage is timed by it, so that the stages and the time
     between them add up to the total *)
  fun used () : Time.time =
    let val {usr, sys} = Timer.checkCPUTimer (Timer.totalCPUTimer ())
    in Time.+ (usr, sys) end

  fun line (name : string, size : int, t : Time.time) : unit =
    eprint ("pass " ^ name ^ ": " ^ Int.toString size ^ " nodes, " ^ Time.toString t ^ " s\n")

  (* the process's counts now, instructions and bytes allocated, where
     --pass-stats=count asks for them and the runtime keeps them *)
  fun countsNow () : (int * int) option =
    if !counting andalso !instructions () >= 0 then SOME (!instructions (), !allocated ()) else NONE
  fun countsSince (c0 : (int * int) option) : (int * int) option =
    Option.map (fn (i0, b0) => (!instructions () - i0, !allocated () - b0)) c0
  (* a stage's line, with its counts where they were taken *)
  fun lineCounted (name : string, size : int, t : Time.time, counts : (int * int) option) : unit =
    case counts of
      NONE => line (name, size, t)
    | SOME (i, b) =>
        eprint ("pass " ^ name ^ ": " ^ Int.toString size ^ " nodes, " ^ Time.toString t ^ " s, "
                ^ Int.toString i ^ " instructions, " ^ Int.toString b ^ " bytes\n")

  (* The last check that found a breach, by its key and level, for the
     driver: a breach found at level 1 is diagnosed by compiling again at 2,
     which says which pass made it (Main) *)
  val breach : (string * int) option ref = ref NONE
  val () = CompilerState.cellRoot ("Pass.breach", breach)

  (* A check of y, by its key (the stage it follows, mostly) and its level,
     run where the level of lint is the check's or above, at whatever depth:
     counted for --pass-stats under the key, and held to moving none of the
     compiler's counters, as every check is to changing nothing of the
     compile. A breach is a bug of the compiler, Error.Bug, which names the
     key, "lint after KEY"; one of a check that is always on (level 0) says
     so, and how to turn it off. *)
  fun checkAt (key : string, level : int) (check : 'b -> unit) (y : 'b) : unit =
    if not (linting' level) then ()
    else
      let
        val names = countersNow ()
        val entry =
          if !stats then
            SOME (case List.find (fn (k, _) => k = key) (!checked) of
                    SOME (_, c) => c
                  | NONE =>
                      let val c = {runs = ref 0, time = ref Time.zeroTime, instructions = ref 0, bytes = ref 0, tallies = ref []}
                      in checked := !checked @ [(key, c)]; c end)
          else NONE
        val outer = !current
        val () = current := entry
        val t0 = if !stats then used () else Time.zeroTime
        val i0 = if !stats then !instructions () else 0
        val b0 = if !stats andalso !counting then !allocated () else 0
        fun count () =
          (current := outer;
           case entry of
             SOME {runs, time, instructions = n, bytes, ...} =>
               (runs := !runs + 1;
                time := Time.+ (!time, Time.- (used (), t0));
                n := !n + (!instructions () - i0);
                if !counting then bytes := !bytes + (!allocated () - b0) else ())
           | NONE => ())
        fun found msg =
          (breach := SOME (key, level);
           raise Error.Bug ("lint after " ^ key ^ ": " ^ msg
                            ^ (if level = 0 then " (a check that is always on: a bug of the compiler, not of the program; "
                                                 ^ "--lint=2 names the pass that made it, and --lint=off turns the check off)"
                               else if level = 1 andalso lintLevel () < 2 then
                                 " (found at a boundary: --lint=2 names the pass that made it)"
                               else "")))
        val () = check y handle Error.Bug msg => (count (); found msg)
                              | e => (current := outer; raise e)
        val () = count ()
      in
        if countersNow () = names then () else found "the check moved the compiler's counters of names"
      end

  (* the checks of every pass, level 2 *)
  fun lintAt (key : string) (check : 'b -> unit) (y : 'b) : unit = checkAt (key, 2) check y

  (* Run a stage of the pipeline: `name` for the options, `show` to print
     what it made, `check` its lint (its checks, each by checkAt, at its
     level), `size` a count of what it made for
     --pass-stats. The input is printed with --dump-before by the stage
     before's `show`, which the caller passes as `showIn`. *)
  fun stage {name : string, showIn : ('a -> string) option, show : 'b -> string, check : 'b -> unit,
             size : 'b -> int}
            (f : 'a -> 'b) (x : 'a) : 'b =
    let
      (* The ordinary compile never samples a clock or accumulates timing
         values. Measuring a pass is work requested by --pass-stats. *)
      val measuring = !stats
      fun now () = if measuring then used () else Time.zeroTime
      fun since t0 = if measuring then Time.- (used (), t0) else Time.zeroTime
      val start = now ()
      val () =
        case showIn of
          SOME s => if asked (dumpBefore, name) then print ("(* before " ^ name ^ " *)\n" ^ s x ^ "\n") else ()
        | NONE => ()
      val dumped = since start
      val t0 = now ()
      val c0 = if measuring then countsNow () else NONE
      val () = if measuring then depth := !depth + 1 else ()
      fun leave () = if measuring then depth := !depth - 1 else ()
      val y = f x handle e => (leave (); raise e)
      val () = leave ()
      val t = since t0
      val counts = countsSince c0
      val counted = now ()
      val () = if measuring then lineCounted (name, size y, t, counts) else ()
      val after = now ()
      val () = if asked (dumpAfter, name) then print ("(* after " ^ name ^ " *)\n" ^ show y ^ "\n") else ()
      val () = check y
      val () =
        if measuring andalso !depth = 0
        then (outer := Time.+ (!outer, t);
              sizes := Time.+ (!sizes, Time.- (after, counted));
              checks := Time.+ (!checks, Time.+ (dumped, since after)))
        else ()
    in
      y
    end

  (* A stage that makes nothing to print or check: its size is 0. *)
  fun timed (name : string) (f : unit -> 'a) : 'a =
    stage {name = name, showIn = NONE, show = fn _ => "", check = fn _ => (), size = fn _ => 0} f ()

  (* --pass-stats, first and last: the processor time the process took before
     the compiler's own code (loading it, and its top-level declarations),
     shown as the stage `startup`; and at the end the time of the sizes it
     counted as the stage `stats`, that of --lint and the dumps as `checks`,
     then each check at every depth, `check KEY: N runs, T s` (and `, I
     instructions` where the runtime counts them, and `, B bytes` with
     --pass-stats=count), which those times hold
     already, and last the total beside the sum of the outermost stages,
     which tests/compiler holds to it *)
  (* where the process's processor time starts: 0, or below it where a host
     counts from before the process (SML/NJ's exported heap may), so that no
     stage is negative *)
  val origin = ref Time.zeroTime
  val () = CompilerState.cellRoot ("Pass.origin", origin)

  fun startup () : unit =
    if !stats then
      let
        val t = used ()
        val () = if Time.< (t, Time.zeroTime) then origin := t else ()
        val t = Time.- (t, !origin)
      in outer := Time.+ (!outer, t); lineCounted ("startup", 0, t, countsNow ()) end
    else ()

  fun finish () : unit =
    if !stats then
      let
        val () = (outer := Time.+ (!outer, !sizes); line ("stats", 0, !sizes))
        val () = if linting' 1 orelse not (List.null (!dumpBefore)) orelse not (List.null (!dumpAfter))
                 then (outer := Time.+ (!outer, !checks); line ("checks", 0, !checks))
                 else ()
        val () =
          List.app (fn (name, {runs, time, instructions = n, bytes, tallies}) =>
                      eprint ("check " ^ name ^ ": " ^ Int.toString (!runs) ^ (if !runs = 1 then " run, " else " runs, ")
                              ^ Time.toString (!time) ^ " s"
                              ^ (if !instructions () < 0 then "" else ", " ^ Int.toString (!n) ^ " instructions")
                              ^ (if !counting andalso !instructions () >= 0 then ", " ^ Int.toString (!bytes) ^ " bytes" else "")
                              ^ String.concat (List.map (fn (w, k) => ", " ^ Int.toString (!k) ^ " " ^ w) (!tallies)) ^ "\n"))
                   (!checked)
        val total = Time.- (used (), !origin)
        val share = if Time.toReal total > 0.0 then 100.0 * Time.toReal (!outer) / Time.toReal total else 100.0
      in
        eprint ("total: " ^ Time.toString total ^ " s processor time, " ^ Time.toString (!outer)
                ^ " s in the stages (" ^ Real.fmt (StringCvt.FIX (SOME 1)) share ^ "%)\n")
      end
    else ()
end
