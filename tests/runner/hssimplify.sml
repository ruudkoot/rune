(* rhc's Core simplifier (tests/hs/simplify; the haskell98 roadmap's M23,
   D48, D49; docs/testing.md, rhc's Core simplifier): each program of
   tests/hs/simplify run on Core's interpreter at -O0 and at -O2, where
   the simplifier's passes run, at --lint=3 (every pass's Core checked by
   CoreLint and HsLint's target check, and read back), and compiled through
   Mid at --lint=2 and run on the VM at both levels, each printing
   NAME.expected and ending as NAME.exitcode says, 0 where there is none,
   a bottom anything else (hs/simplify/run/NAME); with NAME.stdin as its
   standard input. And at -O2 without cheap eagerness (--no-cheap-eagerness:
   D51's C, on at -O2), on the interpreter and the VM, so that a let made a
   case that raises or loops before it is demanded shows as a difference
   from that (cheap.hs's bottom probes above all).

   A program with a line `-- fuel:` is compiled at -O2 again with the
   rewrites stopped after each of several counts (--fuel=N), every lint
   holding and the program printing the same (hs/simplify/fuel/NAME); one
   with `-- budget: SIZE1 SIZE2` is a sharing budget: compiled at -O0 and
   -O2 and run on the VM with each size as its standard input, the
   instructions at the second at most 2.2 times those at the first, so
   that a thunk copied where it runs once for each element, or eta that
   moves its work under a lambda, shows as a square (hs/simplify/budget/NAME;
   at -O2 without cheap eagerness too);
   one with lines `-- dump: has NAME` or `-- dump: lacks NAME` has its Core
   at -O2 held to them, a value of that name there or not, what the
   simplifier must have made of it, which no run shows
   (hs/simplify/dump/NAME); one with `-- objects: IN1 <= IN2` holds D34's
   B, Sestoft's trees, to making nothing for a match that does not fail on
   the run: compiled with --match=sestoft at -O0 and -O2 and run with IN1
   and with IN2 as its standard input, the objects of the first run at most
   those of the second and 16 more (hs/simplify/objects/NAME); one with a
   line `-- sestoft:` is run again in the order of a match its level does
   not take by default (D34, the owner's decision of 2026-11-15: Sestoft's
   trees at -O2 and above, the Report's order below), --match=sestoft at
   -O0 and --match=report at -O2, on Core's interpreter and the VM, held to
   the same NAME.expected and NAME.exitcode, the Report's order's result,
   which the run family holds the defaults to: each order meets each level,
   and B forcing what A does not, or calling a method A does not, shows
   (hs/simplify/sestoft/NAME); one with NAME.ghc.expected is a probe of eta
   (D48): compiled at -O2 with no --eta, and with --eta=pedantic, it ends
   as NAME.expected and NAME.exitcode say, the Report's meaning, the
   pedantic rule being the default, and with --eta=ghc it prints
   NAME.ghc.expected and ends in a value, the departure from the Report the
   option is documented as, so that the probe tells the two rules apart
   (hs/simplify/eta/NAME).
   A program with a line `-- also: FLAGS` runs at -O2 with FLAGS too, on
   the interpreter and the VM, as the rest of run/NAME (M24's strictness
   under GHC's eta rule, which sees through IO to its state token). One with
   a line `-- with: PASS` is of a pass that no level runs (docs/ir.md,
   Passes that no level runs): at -O2 with --with-passes=PASS it prints and
   ends the same, and makes fewer objects and instructions than without,
   so that the pass is seen to do its work (hs/simplify/with/NAME).

   Over the run programs of tests/hs/lang (nightly, held while their rows
   are Planned): what the VM prints at -O2 it printed at -O0, and both end
   in a value or both in a bottom (hs/simplify/lang/NAME), and so with every
   pass that no level runs besides (--with-passes=all). Each run takes the
   program's .vmargs on the VM and the depth they give on the interpreter
   (HsLang.vmargsOf, HsLang.depthOf). *)
structure HsSimplifyJobs =
struct
  open Sh

  (* the rhc the jobs run, RUNE_HS_RHC for a mutant's (bin/rune-test's
     hs-mutants, or by hand) *)
  fun rhcPath () = env ("RUNE_HS_RHC", fromRoot "bin/rhc")
  val dir = "tests/hs/simplify"

  fun fail s = say ("FAIL " ^ s ^ "\n")

  fun stdinOf (p : Lang.program) = if exists (#base p ^ ".stdin") then fromRoot (#base p ^ ".stdin") else ""
  fun statusOf (p : Lang.program) =
    if exists (#base p ^ ".exitcode") then getOpt (Int.fromString (firstNonEmpty (fromRoot (#base p ^ ".exitcode"))), 0) else 0

  fun workFor (kind, name) =
    let val w = run ^ "/hs-simplify/" ^ kind ^ "/" ^ name
    in rmTree w; mkdirs w; w end

  (* the lines of the source that start with `-- KEY:`, what follows *)
  fun marked (src, key) =
    List.mapPartial (fn l => if String.isPrefix ("-- " ^ key ^ ":") l then SOME (String.extract (l, size key + 4, NONE)) else NONE)
                    (String.fields (fn c => c = #"\n") (read src))

  (* p run on Core's interpreter with flags and the depth its .vmargs
     give: stdout and status *)
  fun interpret (p : Lang.program, flags, w, tag, stdin) =
    let
      fun f x = w ^ "/" ^ x
      val c = exec {cmd = [rhcPath (), "--lint=3"] @ flags @ HsLang.depthOf p @ [fromRoot (#src p)], dir = SOME w,
                    stdin = stdin, stdout = f (tag ^ ".out"), stderr = f (tag ^ ".err"), timeout = 600}
    in (read (f (tag ^ ".out")), c) end

  (* p compiled with flags and run on the VM, with its .vmargs and
     vmFlags: stdout and status, or NONE where rhc does not compile it *)
  fun onVm (p : Lang.program, flags, vmFlags, w, tag, stdin) =
    let
      fun f x = w ^ "/" ^ x
      val cc = exec {cmd = [rhcPath (), "--lint=2"] @ flags @ [fromRoot (#src p), "-o", f (tag ^ ".rbc")], dir = SOME w,
                     stdin = "", stdout = f (tag ^ ".c.err"), stderr = f (tag ^ ".c.err"), timeout = 600}
    in
      if cc <> 0 then NONE
      else
        let val c = exec {cmd = [fromRoot "bin/runevm"] @ HsLang.vmargsOf p @ vmFlags @ [f (tag ^ ".rbc")], dir = SOME w,
                          stdin = stdin, stdout = f (tag ^ ".out"), stderr = f (tag ^ ".err"), timeout = 600}
        in SOME (read (f (tag ^ ".out")), c) end
    end

  (* what a run printed and how it ended, held to the program's own; true
     where it holds *)
  fun judge (what, p : Lang.program, w, (out, c)) =
    let
      val want = statusOf p
      val expected = read (fromRoot (#base p ^ ".expected"))
    in
      if out <> expected then (fail (what ^ ": it printed otherwise than " ^ #base p ^ ".expected (" ^ w ^ ")"); false)
      else if (c = 0) <> (want = 0) then
        (fail (what ^ ": the status is " ^ Int.toString c ^ ", where " ^ Int.toString want ^ " is wanted (" ^ w ^ ")"); false)
      else true
    end

  fun runOne (p : Lang.program) () =
    let
      val w = workFor ("run", #name p)
      val what = "hs/simplify/run/" ^ #name p
      val stdin = stdinOf p
      fun vm level =
        case onVm (p, ["-" ^ level], [], w, "vm." ^ level, stdin) of
          SOME r => judge (what ^ " (VM, -" ^ level ^ ")", p, w, r)
        | NONE => (fail (what ^ ": rhc does not compile it at -" ^ level ^ ": " ^ firstNonEmpty (w ^ "/vm." ^ level ^ ".c.err")); false)
      val nocheap = ["-O2", "--no-cheap-eagerness"]
      val oks = [judge (what ^ " (interpreter, -O0)", p, w, interpret (p, ["-O0"], w, "interp.O0", stdin)),
                 judge (what ^ " (interpreter, -O2)", p, w, interpret (p, ["-O2"], w, "interp.O2", stdin)),
                 judge (what ^ " (interpreter, -O2 --no-cheap-eagerness)", p, w, interpret (p, nocheap, w, "interp.O2n", stdin)),
                 vm "O0", vm "O2",
                 case onVm (p, nocheap, [], w, "vm.O2n", stdin) of
                   SOME r => judge (what ^ " (VM, -O2 --no-cheap-eagerness)", p, w, r)
                 | NONE => (fail (what ^ ": rhc does not compile it at -O2 --no-cheap-eagerness: " ^ firstNonEmpty (w ^ "/vm.O2n.c.err")); false)]
      (* `-- also: FLAGS`: -O2 with FLAGS too, each line a way *)
      fun also (i, line) =
        let
          val flags = "-O2" :: String.tokens Char.isSpace line
          val tag = "also" ^ Int.toString i
          val how = " (" ^ String.concatWith " " flags ^ ")"
        in
          [judge (what ^ " (interpreter" ^ how ^ ")", p, w, interpret (p, flags, w, "interp." ^ tag, stdin)),
           case onVm (p, flags, [], w, "vm." ^ tag, stdin) of
             SOME r => judge (what ^ " (VM" ^ how ^ ")", p, w, r)
           | NONE => (fail (what ^ ": rhc does not compile it" ^ how ^ ": " ^ firstNonEmpty (w ^ "/vm." ^ tag ^ ".c.err")); false)]
        end
      val alsos = List.concat (ListPair.map also (List.tabulate (length (marked (fromRoot (#src p), "also")), fn i => i),
                                                  marked (fromRoot (#src p), "also")))
    in if List.all (fn b => b) (oks @ alsos) then rmTree w else () end

  (* p in the order of a match its level does not take by default:
     Sestoft's trees at -O0, the Report's order at -O2, on the interpreter
     and the VM, held to what the run family holds the defaults to *)
  fun sestoftOne (p : Lang.program) () =
    let
      val w = workFor ("sestoft", #name p)
      val what = "hs/simplify/sestoft/" ^ #name p
      val stdin = stdinOf p
      fun other level = if level = "O0" then "--match=sestoft" else "--match=report"
      fun vm level =
        case onVm (p, ["-" ^ level, other level], [], w, "vm." ^ level, stdin) of
          SOME r => judge (what ^ " (VM, -" ^ level ^ " " ^ other level ^ ")", p, w, r)
        | NONE => (fail (what ^ ": rhc does not compile it at -" ^ level ^ " " ^ other level ^ ": "
                         ^ firstNonEmpty (w ^ "/vm." ^ level ^ ".c.err")); false)
      fun interp level =
        judge (what ^ " (interpreter, -" ^ level ^ " " ^ other level ^ ")", p, w,
               interpret (p, ["-" ^ level, other level], w, "interp." ^ level, stdin))
      val oks = [interp "O0", interp "O2", vm "O0", vm "O2"]
    in if List.all (fn b => b) oks then rmTree w else () end

  (* the counts of rewrites a program is stopped after *)
  val fuels = [0, 1, 3, 10, 40, 150, 600, 2500]

  fun fuelOne (p : Lang.program) () =
    let
      val w = workFor ("fuel", #name p)
      val what = "hs/simplify/fuel/" ^ #name p
      fun one n =
        case onVm (p, ["-O2", "--fuel=" ^ Int.toString n], [], w, "fuel" ^ Int.toString n, stdinOf p) of
          SOME r => judge (what ^ " (--fuel=" ^ Int.toString n ^ ")", p, w, r)
        | NONE => (fail (what ^ ": rhc does not compile it at --fuel=" ^ Int.toString n ^ ": "
                         ^ firstNonEmpty (w ^ "/fuel" ^ Int.toString n ^ ".c.err")); false)
    in if List.all one fuels then rmTree w else () end

  (* the instructions a run gives with stdin, from runevm --count *)
  fun countOf (rbc, w, tag, stdin) =
    let
      val _ = exec {cmd = [fromRoot "bin/runevm", "--count", rbc], dir = SOME w, stdin = stdin, stdout = w ^ "/" ^ tag ^ ".out",
                    stderr = w ^ "/" ^ tag ^ ".err", timeout = 600}
      val lines = String.fields (fn c => c = #"\n") (read (w ^ "/" ^ tag ^ ".err"))
    in
      case List.find (String.isPrefix "runevm: count: ") lines of
        SOME l => Int.fromString (String.extract (l, size "runevm: count: ", NONE))
      | NONE => NONE
    end

  (* the objects a run makes, from runevm --count's line `N instructions,
     B bytes, O objects` *)
  fun objectsOf (rbc, w, tag, stdin) =
    let
      val _ = exec {cmd = [fromRoot "bin/runevm", "--count", rbc], dir = SOME w, stdin = stdin, stdout = w ^ "/" ^ tag ^ ".out",
                    stderr = w ^ "/" ^ tag ^ ".err", timeout = 600}
      val lines = String.fields (fn c => c = #"\n") (read (w ^ "/" ^ tag ^ ".err"))
      fun ahead (a :: (b :: rest)) = if String.isPrefix "objects" b then Int.fromString a else ahead (b :: rest)
        | ahead _ = NONE
    in
      case List.find (String.isPrefix "runevm: count: ") lines of
        SOME l => ahead (String.tokens (fn c => Char.isSpace c orelse c = #",") l)
      | NONE => NONE
    end

  (* a pass that no level runs, on a program it is for: at -O2 with it, on
     the VM, NAME.expected and NAME.exitcode, and fewer objects and
     instructions than without *)
  fun withOne (p : Lang.program) () =
    let
      val w = workFor ("with", #name p)
      val what = "hs/simplify/with/" ^ #name p
      val stdin = stdinOf p
      val flags = List.map (fn s => "--with-passes=" ^ String.concat (String.tokens Char.isSpace s)) (marked (fromRoot (#src p), "with"))
      fun built (tag, flags) =
        case onVm (p, "-O2" :: flags, [], w, tag, stdin) of
          SOME r => judge (what ^ " (VM, " ^ String.concatWith " " ("-O2" :: flags) ^ ")", p, w, r)
        | NONE => (fail (what ^ ": rhc does not compile it at " ^ String.concatWith " " ("-O2" :: flags) ^ ": "
                         ^ firstNonEmpty (w ^ "/" ^ tag ^ ".c.err")); false)
      fun fewer (of', count) =
        case (count (w ^ "/without.rbc", w, "without.n", stdin), count (w ^ "/with.rbc", w, "with.n", stdin)) of
          (SOME a, SOME b) =>
            b < a orelse (fail (what ^ ": " ^ Int.toString b ^ " " ^ of' ^ " with the pass and " ^ Int.toString a ^ " without: it gained nothing"); false)
        | _ => (fail (what ^ ": no count (" ^ w ^ ")"); false)
    in
      if built ("without", []) andalso built ("with", flags)
         andalso fewer ("objects", objectsOf) andalso fewer ("instructions", countOf)
      then rmTree w
      else ()
    end

  (* a file holding the size, a program's standard input *)
  fun sizeFile (w, tag, n) = let val f = w ^ "/size." ^ tag in write (f, n ^ "\n"); f end

  fun budgetOne (p : Lang.program) () =
    let
      val w = workFor ("budget", #name p)
      val what = "hs/simplify/budget/" ^ #name p
    in
      case marked (fromRoot (#src p), "budget") of
        [line] =>
          (case String.tokens Char.isSpace line of
             [a, b] =>
               let
                 fun level l =
                   let
                     val rbc = w ^ "/" ^ l ^ ".rbc"
                     val flags = if l = "O2n" then ["-O2", "--no-cheap-eagerness"] else ["-" ^ l]
                     val cc = exec {cmd = [rhcPath (), "--lint=2"] @ flags @ [fromRoot (#src p), "-o", rbc], dir = SOME w, stdin = "",
                                    stdout = w ^ "/" ^ l ^ ".c.err", stderr = w ^ "/" ^ l ^ ".c.err", timeout = 600}
                   in
                     if cc <> 0 then (fail (what ^ ": rhc does not compile it at -" ^ l ^ ": " ^ firstNonEmpty (w ^ "/" ^ l ^ ".c.err")); false)
                     else
                       case (countOf (rbc, w, l ^ ".a", sizeFile (w, "a", a)), countOf (rbc, w, l ^ ".b", sizeFile (w, "b", b))) of
                         (SOME x, SOME y) =>
                           if 10 * y <= 22 * x then true
                           else (fail (what ^ ": at -" ^ l ^ " " ^ Int.toString y ^ " instructions at the second size, more than 2.2 times the "
                                       ^ Int.toString x ^ " at the first: a lost share"); false)
                       | _ => (fail (what ^ ": at -" ^ l ^ " no count (" ^ w ^ ")"); false)
                   end
               in if List.all level ["O0", "O2", "O2n"] then rmTree w else () end
           | _ => fail (what ^ ": its line -- budget: wants two sizes"))
      | _ => fail (what ^ ": no line -- budget: SIZE1 SIZE2")
    end

  (* a match that does not fail on the run, under Sestoft's trees, made at
     -O0 and -O2, against one that cannot fail at all: the run of the first
     input at most as many objects as that of the second and 16 more. The
     match's no-match continuation, a suspension where it is bound at the
     head of the tree, made at every call and never forced, is the excess it
     catches (D34; the Report's order pays one where a clause falls to one
     that tests again, which is that order's, so it is not held to this) *)
  fun objectsOne (p : Lang.program) () =
    let
      val w = workFor ("objects", #name p)
      val what = "hs/simplify/objects/" ^ #name p
    in
      case marked (fromRoot (#src p), "objects") of
        [line] =>
          (case String.tokens (fn c => c = #"<") line of
             [a, b] =>
               let
                 (* each input as written, its words one space apart *)
                 fun input s = String.concatWith " " (String.tokens (fn c => Char.isSpace c orelse c = #"=") s)
                 val a = input a
                 val b = input b
                 fun level l =
                   let
                     val rbc = w ^ "/" ^ l ^ ".rbc"
                     val cc = exec {cmd = [rhcPath (), "--lint=2", "-" ^ l, "--match=sestoft", fromRoot (#src p), "-o", rbc], dir = SOME w,
                                    stdin = "", stdout = w ^ "/" ^ l ^ ".c.err", stderr = w ^ "/" ^ l ^ ".c.err", timeout = 600}
                   in
                     if cc <> 0 then (fail (what ^ ": rhc does not compile it at -" ^ l ^ " --match=sestoft: " ^ firstNonEmpty (w ^ "/" ^ l ^ ".c.err")); false)
                     else
                       case (objectsOf (rbc, w, l ^ ".a", sizeFile (w, "a", a)), objectsOf (rbc, w, l ^ ".b", sizeFile (w, "b", b))) of
                         (SOME x, SOME y) =>
                           if x <= y + 16 then true
                           else (fail (what ^ ": at -" ^ l ^ " --match=sestoft " ^ Int.toString x ^ " objects on `" ^ a ^ "`, more than the "
                                       ^ Int.toString y ^ " on `" ^ b ^ "`: a match's continuation made where no run reaches it"); false)
                       | _ => (fail (what ^ ": at -" ^ l ^ " no count (" ^ w ^ ")"); false)
                   end
               in if List.all level ["O0", "O2"] then rmTree w else () end
           | _ => fail (what ^ ": its line -- objects: wants IN1 <= IN2"))
      | _ => fail (what ^ ": no line -- objects: IN1 <= IN2")
    end

  (* the Core the passes leave of p, at -O2, held to its lines `-- dump: has
     NAME` and `-- dump: lacks NAME`, each a name the Core has or has not:
     what the simplifier must have made of it, a copy at known
     dictionaries, a method selected, a literal folded, which no run shows *)
  fun dumpOne (p : Lang.program) () =
    let
      val w = workFor ("dump", #name p)
      val what = "hs/simplify/dump/" ^ #name p
      val core = w ^ "/O2.core"
      val c = exec {cmd = [rhcPath (), "-O2", "--desugar-only", "--dump-after=core-simplify-2", fromRoot (#src p)], dir = SOME w,
                    stdin = "", stdout = core, stderr = w ^ "/O2.err", timeout = 600}
      val text = read core
      (* whether the name n occurs in the text as a word: between white
         space and parentheses, as Core's text writes a name *)
      fun occurs n =
        let
          fun edge c = Char.isSpace c orelse c = #"(" orelse c = #")"
          fun from i =
            case (if i >= size text then NONE else SOME (String.extract (text, i, NONE))) of
              NONE => false
            | SOME rest =>
                let val (lead, after) = Substring.position n (Substring.full rest)
                in
                  if Substring.size after = 0 then false
                  else
                    let
                      val at = i + Substring.size lead
                      (* a function strictness split (M24) is its worker, %w:NAME, too *)
                      val ok = (at = 0 orelse edge (String.sub (text, at - 1))
                                orelse (at >= 3 andalso String.substring (text, at - 3, 3) = "%w:"))
                               andalso (at + size n >= size text orelse edge (String.sub (text, at + size n)))
                    in ok orelse from (at + 1) end
                end
        in n <> "" andalso from 0 end
      fun check line0 =
        let val line = Substring.string (Substring.dropl Char.isSpace (Substring.full line0))
        in
        case (String.isPrefix "has " line, String.isPrefix "lacks " line) of
          (true, _) => let val t = String.extract (line, 4, NONE)
                       in if occurs t then true else (fail (what ^ ": the Core at -O2 has no " ^ t ^ " (" ^ core ^ ")"); false) end
        | (_, true) => let val t = String.extract (line, 6, NONE)
                       in if occurs t then (fail (what ^ ": the Core at -O2 still has " ^ t ^ " (" ^ core ^ ")"); false) else true end
        | _ => (fail (what ^ ": a line -- dump: that is neither has nor lacks: " ^ line); false)
        end
    in
      if c <> 0 then fail (what ^ ": rhc does not desugar and simplify it: " ^ firstNonEmpty (w ^ "/O2.err"))
      else if List.all check (marked (fromRoot (#src p), "dump")) then rmTree w
      else ()
    end

  (* an eta probe at -O2: with no --eta, on the VM and on Core's
     interpreter, and with --eta=pedantic, what NAME.expected and
     NAME.exitcode say; with --eta=ghc, NAME.ghc.expected and a value *)
  fun etaOne (p : Lang.program) () =
    let
      val w = workFor ("eta", #name p)
      val what = "hs/simplify/eta/" ^ #name p
      val stdin = stdinOf p
      fun compiled (flags, tag) =
        case onVm (p, "-O2" :: flags, [], w, tag, stdin) of
          SOME r => SOME r
        | NONE => (fail (what ^ ": rhc does not compile it at " ^ String.concatWith " " ("-O2" :: flags) ^ ": "
                         ^ firstNonEmpty (w ^ "/" ^ tag ^ ".c.err")); NONE)
      fun asReport (flags, tag, how) =
        case compiled (flags, tag) of
          SOME r => judge (what ^ " (" ^ how ^ ")", p, w, r)
        | NONE => false
      val ghc =
        case compiled (["--eta=ghc"], "ghc") of
          SOME (out, c) =>
            if out <> read (fromRoot (#base p ^ ".ghc.expected")) then
              (fail (what ^ ": with --eta=ghc it printed otherwise than " ^ #base p ^ ".ghc.expected, the departure the option is documented as ("
                     ^ w ^ ")"); false)
            else if c <> 0 then
              (fail (what ^ ": with --eta=ghc the status is " ^ Int.toString c ^ ", where a value is wanted (" ^ w ^ ")"); false)
            else true
        | NONE => false
      val oks = [asReport ([], "default", "VM, -O2, no --eta"),
                 judge (what ^ " (interpreter, -O2, no --eta)", p, w, interpret (p, ["-O2"], w, "interp.default", stdin)),
                 asReport (["--eta=pedantic"], "pedantic", "VM, -O2 --eta=pedantic"),
                 ghc]
    in if List.all (fn b => b) oks then rmTree w else () end

  (* a run program of tests/hs/lang at -O0 and -O2 on the VM: the same
     output, and both a value or both a bottom; and so at -O2 with every
     pass that no level runs. Each way's binary is prog.rbc in a directory of
     its own, the runner's name (ruling 33), so that getProgName answers the
     same every way *)
  fun langOne (p : Lang.program) () =
    let
      val w = workFor ("lang", #name p)
      val what = "hs/simplify/lang/" ^ #name p
      fun ends c = if c = 0 then "a value" else "a bottom"
      val () = List.app (fn d => mkdirs (w ^ "/" ^ d)) ["O0", "O2", "with"]
      fun ran (d, flags) =
        case onVm (p, flags, [], w, d ^ "/prog", stdinOf p) of
          NONE => (fail (what ^ ": rhc does not compile it at " ^ String.concatWith " " flags ^ ": " ^ firstNonEmpty (w ^ "/" ^ d ^ "/prog.c.err"));
                   NONE)
        | r => r
      (* the second way's run against the first's *)
      fun alike ((a, da, SOME (x, cx)), (b, db, SOME (y, cy))) =
            if x <> y then
              (fail (what ^ ": " ^ b ^ " prints otherwise than " ^ a ^ " (" ^ w ^ "/" ^ da ^ "/prog.out, " ^ db ^ "/prog.out)"); false)
            else if (cx = 0) <> (cy = 0) then (fail (what ^ ": " ^ a ^ " ends in " ^ ends cx ^ ", " ^ b ^ " in " ^ ends cy); false)
            else true
        | alike _ = false
      val o0 = ("-O0", "O0", ran ("O0", ["-O0"]))
      val o2 = ("-O2", "O2", ran ("O2", ["-O2"]))
      val all = ("-O2 --with-passes=all", "with", ran ("with", ["-O2", "--with-passes=all"]))
    in if alike (o0, o2) andalso alike (o2, all) then rmTree w else () end

  fun programs () = Lang.programsOf (dir, [".hs"], ["Main.hs"])
  fun langPrograms () = Lang.programsOf ("tests/hs/lang", [".hs", ".lhs"], ["Main.hs", "Main.lhs"])

  fun find (ps, name) = List.find (fn (p : Lang.program) => #name p = name) ps

  fun command args =
    case args of
      ["hs-simplify", kind, name] =>
        SOME (fn () =>
          case (kind, find (if kind = "lang" then langPrograms () else programs (), name)) of
            ("run", SOME p) => runOne p ()
          | ("fuel", SOME p) => fuelOne p ()
          | ("budget", SOME p) => budgetOne p ()
          | ("dump", SOME p) => dumpOne p ()
          | ("objects", SOME p) => objectsOne p ()
          | ("with", SOME p) => withOne p ()
          | ("sestoft", SOME p) => sestoftOne p ()
          | ("eta", SOME p) => etaOne p ()
          | ("lang", SOME p) => langOne p ()
          | _ => fail ("hs-simplify: no program " ^ name ^ " for " ^ kind))
    | _ => NONE

  val components = ["component:rhc"]

  fun job (kind, name) = Test.needs ["bin/rhc"] (Oracles.job (name, ["hs-simplify", kind, name], [], 1, 600, 1800))

  fun tree () =
    let
      val own = programs ()
      fun marking key = List.filter (fn (p : Lang.program) => not (null (marked (fromRoot (#src p), key)))) own
      val probes = List.filter (fn (p : Lang.program) => exists (#base p ^ ".ghc.expected")) own
      fun family (kind, ps) = Test.tag "check" (Test.describe kind (List.map (fn (p : Lang.program) => job (kind, #name p)) ps))
      val lang =
        Test.tag "nightly"
          (Test.describe "lang"
             (List.map (fn (p : Lang.program) =>
                          let val t = job ("lang", #name p)
                          in case HsConformance.pending p of SOME why => Test.pending why t | NONE => t end)
                       (langPrograms ())))
    in
      List.foldl (fn (c, t) => Test.tag c t)
        (Test.tag "hs" (Test.describe "hs/simplify"
           [family ("run", own), family ("fuel", marking "fuel"), family ("budget", marking "budget"),
            family ("dump", marking "dump"), family ("objects", marking "objects"), family ("with", marking "with"),
            family ("sestoft", marking "sestoft"), family ("eta", probes), lang]))
        components
    end
end
