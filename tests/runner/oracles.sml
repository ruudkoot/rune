(* The differential checks as oracles (docs/plans/unit-testing.md, M9;
   docs/testing.md, The three oracles): "counts equal" and "bytes equal",
   compared across ways, levels, builds and hosts. Each was a script of
   scripts/ that ran a check on every program N at a time and then a few
   checks of its own; each program is now a job of the runner, which runs
   a command of bin/rune-test (`bin/rune-test levels-one PROGRAM`, ...) that
   prints a line FAIL for what it finds, and each check of its own a job.

   - levels: every program of tests/lang and tests/perf compiled to both
     bytecodes at -O0 and -O2, whole and of its units' Mid, and to the
     register bytecode at -O3 and in units linked by Link, with the lint, must print,
     err and exit the same, the register bytecode's at tier 2 of the JIT
     too, and the register bytecode's at -O2 and in units must be the same
     bytes as at level 0, its unit files and their bases too
     (check-levels.sh);
   - with-passes: every such program at -O2 with every pass that no level
     runs (--with-passes=all), with the lint, must print, err and exit as
     at -O2, interpreted and at tier 2 (the level campaign's alone);
   - register: compiled to both bytecodes, runevm-stack and runtime/register
     must allocate the same; the compiler on runtime/register must make the
     bytes it makes on runevm-stack; the primitives must print the same; and
     the dead registers must go at every tier (check-register.sh);
   - jit: every program, interpreted and under seven modes of the JIT, must
     print, count and err the same, as must every instruction, the fatal
     errors and the compiler compiling itself; and every instruction must
     occur in some program; a run that did not start, or a program that
     prints nothing where it is expected to print, fails, and so does a
     probe that does not print what it should (check-jit.sh);
   - units: whole, of units at -O0, -O1 and -O2, through the cache, from
     it, relinked and loaded, the same bytes and the same runs, each
     compiled with the program's .cargs after the level (check-units.sh);
   - positions: every instruction's position names a line that exists
     (check-positions.sh), and a function begins where it is declared;
   - cross: every program, the compiler and runedoc compiled by every
     host's build to the same bytes, and native code and executables by
     those that must build Rune (check-cross.sh): the host suite cross,
     nightly;
   - reproducible: the compiler built in units and whole, without the
     cache, through it cold and warm, by one process and with -j, and from
     a copy of its sources, the same bytes (check-reproducible.sh);
   - bootstrap: the compiler compiled by itself, the bytes of bin/rune.rbc
     and bin/rune.stack.rbc (make bootstrap).

   A program of tests/lang runs in a directory of its own, with tests/out
   and tests/lang in it, so that two checks that run one program at once do
   not write one image. *)
structure Oracles =
struct
  open Sh

  (* Count comparisons use one arithmetic backend across every engine.
     tests/intinf checks GMP and forced SML separately. *)
  fun exec args = execEnv (setEnv ("RUNEVM_INTINF", "sml")) args

  val langPerf = glob ("tests/lang", ".sml") @ glob ("tests/perf", ".sml")
  fun base src = String.substring (src, 0, size src - 4)
  fun name src = if String.isPrefix "examples/" src then ExampleProjects.name src else basename src
  (* run-tests.sh's siblings: the words of .cargs, .args, .vmargs, and the
     file of .stdin *)
  fun sib (b, ext) = words (b ^ ext)
  fun stdinOf b = if exists (b ^ ".stdin") then fromRoot (b ^ ".stdin") else ""
  fun sourceArguments source=case ExampleProjects.find source of
      SOME project=>ExampleProjects.arguments project
    | NONE=>
      let val first=case String.fields(fn c=>c= #"\n")(read source) of line::_=>line | []=>""
          val libraries=if String.isPrefix "(* libraries: " first andalso String.isSuffix " *)" first then
            List.concat(List.map(fn library=>["--library",library])
              (String.tokens Char.isSpace(String.substring(first,14,size first-17)))) else []
      in libraries @ sib(base source,".cargs") @ [source] end
  (* the files of a tool's build, as its committed plan lists them
     (scripts/plan-files.sh): the libraries' it names, then its own, the
     entry point last *)
  fun toolSrcs tool =
    let val f = OS.FileSys.tmpName ()
    in
      ignore (exec {cmd = ["/bin/sh", "scripts/plan-files.sh", tool ^ ".plan"], dir = NONE, stdin = "", stdout = f, stderr = "",
                    timeout = 0});
      lines (read f) before OS.FileSys.remove f
    end
  fun bootSrcs () = toolSrcs "rune"
  (* the VM of the JIT's checks: bin/runevm, or another (portability's) *)
  fun jitVm () = env ("JIT_VM", "bin/runevm")
  (* the directory of the JIT's checks on a VM: jit for bin/runevm, and one
     of each other's name, so that two VMs' checks run at once *)
  fun jitDir () = run ^ (if jitVm () = "bin/runevm" then "/jit" else "/jit-" ^ OS.Path.file (jitVm ()))

  (* ---- levels *)
  (* each target: its compiler, its checks, its builds, those compiled again
     at level 0 to compare the bytes, its VM, and the ways each build is
     run. The stack bytecode's builds check Mid's text against itself too;
     the register bytecode's, the default, are built at -O3 (its larger
     limits, ir-and-optimization M2) and in units linked by Link as well,
     and at -O2 and in units compared with the compile at level 0 (what
     more costs: linting roadmap, M1 and M3). The register bytecode's
     builds but the one linked from units (whose code is no whole
     program's) come with native code (`--native`, lib/native: the
     ir-and-optimization roadmap's M14), which the way native runs, but
     for a program that writes an image, which a run with native code
     refuses (aotOne), or that prints what it reads of the count of
     instructions, which native code does not keep (D31 B: Runtime.stats's
     instructions are the interpreted ones). The compiler by its absolute
     path, as bin/rune-stack runs bin/rune: the library's files are named
     so in positions, which traces print *)
  fun imageless src =
    let val b = base src
    in not (exists (b ^ ".restore")) andalso not (List.exists (fn w => w = "--emulate-fork") (sib (b, ".vmargs"))) end
  val countReaders = ["basis.runtime"]
  fun nativeRuns src = imageless src andalso not (List.exists (fn n => n = name src) countReaders)
  val levelTargets =
    [("stack", "bin/rune-stack", ["--lint", "--mid-roundtrip"], ["O0", "O2", "U0", "U2"], [], "bin/runevm-stack",
      [("run", ["--checked"])]),
     ("registers", fromRoot "bin/rune", ["--lint"], ["O0", "O2", "O3", "U0", "U2", "UL"], ["O2", "UL"], "bin/runevm",
      [("run", ["--checked"]), ("tier2", ["--jit=all", "--jit-tier=2", "--checked"]), ("native", ["--native", "--checked"])])]
  (* the options of a level: whole, or whole of its units' Mid *)
  fun levelFlags k =
    case k of
      "O1" => []
    | "U0" => ["--units", "--whole", "--no-cache", "-O0"]
    | "U1" => ["--units", "--whole", "--no-cache"]
    | "U2" => ["--units", "--whole", "--no-cache", "-O2"]
    | _ => ["-" ^ k]
  (* the builds with native code, and the ways that run it *)
  fun nativeBuild (t, k) = t = "registers" andalso k <> "UL"
  fun nativeWay w = w = "native"
  (* with withRuns false, the compiles and their comparisons alone, under
     a label of their own (NAME@compiles), so that the two run at once *)
  fun levelsOne (src, withRuns) =
    let
      val b = base src and n = name src
      val label = if withRuns then n else n ^ "@compiles"
      val out = run ^ "/levels"
      val () = mkdirs out
      val cargs = sib (b, ".cargs")
      fun file (t, k, ext) = out ^ "/" ^ label ^ "." ^ t ^ "." ^ k ^ ext
      (* whole at -O0, -O2 and -O3, whole of its units' Mid, and in units
         linked by Link (UL), whose unit files, bases too, are kept to
         compare *)
      fun flags (t, k, lint) =
        if k <> "UL" then levelFlags k
        else ["--units", "-O1", "--cache-dir", file (t, k, if lint then ".cache" else ".plain.cache"),
              "--emit-units", file (t, k, if lint then ".units" else ".plain.units")]
      fun clear (t, k) =
        List.app (fn ext => rmTree (file (t, k, ext))) [".cache", ".plain.cache", ".units", ".plain.units"]
      fun native (t, k) = if nativeBuild (t, k) then ["--native"] else []
      (* the unit files a build in units wrote, but the list of their paths *)
      fun unitFiles d = sort (List.filter (fn f => f <> "units") (if isDir d then entries d else []))
      fun sameUnits (a, c) =
        let val fs = unitFiles a
        in fs = unitFiles c andalso List.all (fn f => same (a ^ "/" ^ f, c ^ "/" ^ f)) fs end
      (* each build with the target's checks, and where it says so again
         at level 0 (RUNE_LINT empty), which must be the same bytes: no check
         changes what the compiler makes *)
      fun compile (t, rune, checks, compares) [] = true
        | compile (t, rune, checks, compares) (k :: rest) =
            let
              val compared = List.exists (fn c => c = k) compares
              val () = clear (t, k)
              val linted =
                execEnv (NativeLeft.compiling o setEnv ("RUNEVM_INTINF", "sml"))
                     {cmd = [rune] @ flags (t, k, true) @ native (t, k) @ cargs @ checks @ [src, "-o", file (t, k, ".rbc")],
                      dir = NONE, stdin = "", stdout = "", stderr = file (t, k, ".cerr"), timeout = 0} = 0
              val plain =
                linted andalso
                (not compared orelse
                 execEnv (setEnv ("RUNE_LINT", "") o setEnv ("RUNEVM_INTINF", "sml"))
                         {cmd = [rune] @ flags (t, k, false) @ native (t, k) @ cargs @ [src, "-o", file (t, k, ".plain.rbc")],
                          dir = NONE, stdin = "", stdout = "", stderr = file (t, k, ".plain.cerr"), timeout = 0} = 0)
              val what = t ^ " " ^ String.concatWith " " (List.filter (fn w => not (String.isPrefix out w))
                                                                      (flags (t, k, true) @ native (t, k) @ cargs))
              val ok =
                if not linted then (say ("FAIL levels." ^ n ^ ": " ^ what ^ ": " ^ NativeLeft.firstOwn (file (t, k, ".cerr")) ^ "\n"); false)
                else if not plain then
                  (say ("FAIL levels." ^ n ^ ": " ^ what ^ ", without the lint: " ^ firstLine (file (t, k, ".plain.cerr")) ^ "\n"); false)
                else if compared andalso not (same (file (t, k, ".rbc"), file (t, k, ".plain.rbc"))) then
                  (say ("FAIL levels." ^ n ^ ": " ^ what ^ ": the lint changes the bytes\n"); false)
                else if nativeBuild (t, k) andalso not (exists (file (t, k, ".nat"))) then
                  (say ("FAIL levels." ^ n ^ ": " ^ what ^ ": no native code\n"); false)
                else if compared andalso nativeBuild (t, k) andalso not (same (file (t, k, ".nat"), file (t, k, ".plain.nat"))) then
                  (say ("FAIL levels." ^ n ^ ": " ^ what ^ ": the lint changes the native code\n"); false)
                else if compared andalso k = "UL" andalso not (sameUnits (file (t, k, ".units"), file (t, k, ".plain.units"))) then
                  (say ("FAIL levels." ^ n ^ ": " ^ what ^ ": the lint changes a unit's file or its basis\n"); false)
                else true
            in
              clear (t, k);
              List.app (fn ext => OS.FileSys.remove (file (t, k, ext)) handle OS.SysErr _ => ()) [".plain.rbc", ".plain.nat"];
              ok andalso compile (t, rune, checks, compares) rest
            end
    in
      if not (List.all (fn (t, rune, checks, builds, compares, _, _) => compile (t, rune, checks, compares) builds) levelTargets)
         orelse not withRuns
      then ()
      else
        let
          val dir = run ^ "/levels-run/" ^ n
          val () = scratch dir
          (* every build of each target run each of its ways, each compared
             with the stack's at -O0; but a build the same bytes as one
             before it of its target, whole of its units' Mid as whole most
             often, which would run as that one did *)
          fun earlier (k, x :: xs) = if x = k then [] else x :: earlier (k, xs)
            | earlier (_, []) = []
          fun distinct (t, builds, k) =
            not (List.exists (fn k' => same (file (t, k', ".rbc"), file (t, k, ".rbc"))
                                       andalso (nativeBuild (t, k') = nativeBuild (t, k))
                                       andalso (not (nativeBuild (t, k)) orelse same (file (t, k', ".nat"), file (t, k, ".nat"))))
                             (earlier (k, builds)))
          (* the way native, where the build has native code and the program writes no image *)
          fun runsIn (t, k, w) = not (nativeWay w) orelse (nativeBuild (t, k) andalso nativeRuns src)
          val runs =
            List.concat (List.map (fn (t, _, _, builds, _, vm, ways) =>
                                     List.concat (List.map (fn k => if distinct (t, builds, k)
                                                                    then List.mapPartial (fn (w, vmflags) =>
                                                                                            if runsIn (t, k, w) then SOME (t, k, w, vm, vmflags)
                                                                                            else NONE) ways
                                                                    else [])
                                                           builds))
                                  levelTargets)
          fun ran (t, k, w) = t ^ "." ^ k ^ "." ^ w
          (* a native run is asked what it did without native code too, which is no word of the program's *)
          fun asked w = if nativeWay w then NativeLeft.running else []
          val () = List.app (fn (t, k, w, vm, vmflags) =>
                               let fun part ext = file (t, k, "." ^ w ^ ext)
                               in
                                 write (part ".code",
                                        Int.toString (exec {cmd = [vm] @ vmflags @ asked w @ sib (b, ".vmargs") @ [file (t, k, ".rbc")] @ sib (b, ".args"),
                                                            dir = SOME dir, stdin = stdinOf b, stdout = part ".out",
                                                            stderr = part ".err", timeout = 0}) ^ "\n");
                                 if nativeWay w then (write (part ".said", read (part ".err")); write (part ".err", NativeLeft.ownRun (read (part ".err")))) else ()
                               end)
                            runs
          (* what of each native build runs without native code, held to the list of it *)
          fun left (t, k) =
            case NativeLeft.wrong {program = NativeLeft.nameOf src, level = k, compile = read (file (t, k, ".cerr")), stale = true,
                                   run = if List.exists (fn (t', k', w, _, _) => t' = t andalso k' = k andalso nativeWay w) runs
                                         then SOME (read (file (t, k, ".native.said"))) else NONE} of
              NONE => ()
            | SOME why => say ("FAIL levels." ^ n ^ ": " ^ t ^ " " ^ k ^ ": " ^ why ^ "\n")
          fun check [] = ()
            | check ((t, k, w, _, _) :: rest) =
                case List.find (fn part => not (same (file ("stack", "O0", ".run" ^ part), file (t, k, "." ^ w ^ part))))
                               [".out", ".err", ".code"] of
                  NONE => check rest
                | SOME part =>
                    say ("FAIL levels." ^ n ^ ": stack.O0.run and " ^ ran (t, k, w) ^ " differ (" ^ String.extract (part, 1, NONE) ^ ": "
                         ^ difference (file ("stack", "O0", ".run" ^ part), file (t, k, "." ^ w ^ part)) ^ ")\n")
        in
          check (List.tl runs);
          List.app (fn (t, _, _, builds, _, _, _) => List.app (fn k => if nativeBuild (t, k) then left (t, k) else ()) builds) levelTargets
        end
    end

  (* ---- with-passes *)
  (* The passes that no level runs (Pass.noLevel, MidPipeline.purposes), which
     no other test of a program runs: a program compiled at -O2 with all of
     them (--with-passes=all) and the lint at level 2, held to what -O2's
     build prints and exits with, interpreted and at tier 2, under --checked.
     Where the two are the same bytes, no pass found anything to do, and
     nothing is run; nor is anything compiled where rune has no such pass,
     which its usage says. *)
  fun withPassesOne src =
    let
      val b = base src and n = name src
      val out = run ^ "/with-passes"
      val () = mkdirs out
      fun file (k, ext) = out ^ "/" ^ n ^ "." ^ k ^ ext
      val _ = exec {cmd = [fromRoot "bin/rune", "--help"], dir = NONE, stdin = "", stdout = file ("help", ".out"), stderr = "", timeout = 60}
      fun compile (k, flags, lint) =
        execEnv (setEnv ("RUNE_LINT", lint) o setEnv ("RUNEVM_INTINF", "sml"))
                {cmd = [fromRoot "bin/rune", "-O2"] @ flags @ sib (b, ".cargs") @ [src, "-o", file (k, ".rbc")], dir = NONE, stdin = "",
                 stdout = "", stderr = file (k, ".cerr"), timeout = 0} = 0
        orelse (say ("FAIL with-passes." ^ n ^ ": " ^ String.concatWith " " ("-O2" :: flags) ^ ": " ^ firstLine (file (k, ".cerr")) ^ "\n"); false)
    in
      if String.isSubstring "one that no level runs, of which there is none" (read (file ("help", ".out"))) then ()
      else if not (compile ("level", [], "") andalso compile ("all", ["--with-passes=all"], "2"))
              orelse same (file ("level", ".rbc"), file ("all", ".rbc"))
      then ()
      else
        let
          val dir = run ^ "/with-passes-run/" ^ n
          val () = scratch dir
          fun ran (k, w, flags) =
            write (file (k, "." ^ w ^ ".code"),
                   Int.toString (exec {cmd = ["bin/runevm"] @ flags @ ["--checked"] @ sib (b, ".vmargs") @ [file (k, ".rbc")] @ sib (b, ".args"),
                                       dir = SOME dir, stdin = stdinOf b, stdout = file (k, "." ^ w ^ ".out"),
                                       stderr = file (k, "." ^ w ^ ".err"), timeout = 0}) ^ "\n")
          val () = ran ("level", "run", ["--jit=off"])
        in
          List.app (fn (w, flags) =>
                      (ran ("all", w, flags);
                       case List.find (fn part => not (same (file ("level", ".run" ^ part), file ("all", "." ^ w ^ part)))) [".out", ".err", ".code"] of
                         NONE => ()
                       | SOME part =>
                           say ("FAIL with-passes." ^ n ^ ": -O2 and -O2 --with-passes=all (" ^ String.concatWith " " flags ^ ") differ ("
                                ^ String.extract (part, 1, NONE) ^ ": "
                                ^ difference (file ("level", ".run" ^ part), file ("all", "." ^ w ^ part)) ^ ")\n")))
                   [("run", ["--jit=off"]), ("tier2", ["--jit=all", "--jit-tier=2"])]
        end
    end

  (* ---- register *)
  fun registerOne src =
    let
      val b = base src and n = name src
      (* the two directories' names have one length: CommandLine.name
         allocates as long a string *)
      val sides = [("stack", "--target=stack", "bin/runevm-stack"), ("regvm", "--target=registers", "bin/runevm")]
      fun file (side, ext) = run ^ "/register/" ^ side ^ "/" ^ n ^ ext
      fun compile [] = true
        | compile ((side, target, _) :: rest) =
            (mkdirs (run ^ "/register/" ^ side);
             if exec {cmd = ["bin/rune", target] @ sib (b, ".cargs") @ [src, "-o", file (side, ".rbc")], dir = NONE,
                      stdin = "", stdout = "", stderr = file (side, ".cerr"), timeout = 0} = 0
             then compile rest
             else (say ("FAIL new." ^ n ^ ": " ^ side ^ ": " ^ firstLine (file (side, ".cerr")) ^ "\n"); false))
    in
      if not (compile sides) then ()
      else
        let
          val dir = run ^ "/register-run/" ^ n
          val () = scratch dir
          fun alloc (side, _, vm) =
            (ignore (exec {cmd = [vm, "--count"] @ sib (b, ".vmargs") @ [file (side, ".rbc")] @ sib (b, ".args"),
                           dir = SOME dir, stdin = stdinOf b, stdout = "", stderr = file (side, ".err"), timeout = 0});
             (* the allocation: what the count says after its instructions, on
                a line for each process of a program that forks *)
             String.concatWith ";"
               (List.map (fn l => Substring.string (Substring.dropl (fn c => c <> #",") (Substring.full l)))
                  (lines (countOf (file (side, ".err"))))))
          val a = alloc (List.nth (sides, 0)) and b' = alloc (List.nth (sides, 1))
        in
          if a = b' then ()
          else say ("FAIL new." ^ n ^ ": runevm-stack and runtime/register allocate differently (" ^ a ^ " / " ^ b' ^ ")\n")
        end
    end

  (* the compiler on runtime/register makes the bytes it makes on runevm-stack *)
  fun registerBootstrap () =
    let
      val out = run ^ "/register"
      val () = mkdirs out
    in
      if exec {cmd = ["bin/rune", "--target=registers", "-o", out ^ "/rune.new.rbc"] @ bootSrcs (), dir = NONE, stdin = "",
               stdout = out ^ "/boot.err", stderr = out ^ "/boot.err", timeout = 0} <> 0
      then say ("FAIL new.bootstrap: rune --target=registers: " ^ firstLine (out ^ "/boot.err") ^ "\n")
      else if exec {cmd = ["bin/runevm-stack", "--heap-size", "67108864", "bin/rune.stack.rbc", "--lib", "lib", "-o",
                           out ^ "/by-stack.rbc"] @ bootSrcs (), dir = NONE, stdin = "", stdout = out ^ "/boot.err",
                    stderr = out ^ "/boot.err", timeout = 0} <> 0
              orelse exec {cmd = ["bin/runevm", "--heap-size", "67108864", out ^ "/rune.new.rbc", "--lib", "lib", "-o",
                                  out ^ "/by-new.rbc"] @ bootSrcs (), dir = NONE, stdin = "", stdout = out ^ "/boot.err",
                           stderr = out ^ "/boot.err", timeout = 0} <> 0
      then say ("FAIL new.bootstrap: the compiler did not compile itself: " ^ firstLine (out ^ "/boot.err") ^ "\n")
      else if same (out ^ "/by-stack.rbc", out ^ "/by-new.rbc") then ()
      else say "FAIL new.bootstrap: the compiler makes other bytes on runtime/register than on runevm-stack\n"
    end

  (* the primitives print the same on both *)
  fun registerPrims () =
    let
      val out = run ^ "/register"
      val () = mkdirs out
      fun c (target, rbc) = exec {cmd = ["bin/rune", target] @ sib ("tests/opt/prims", ".cargs") @ ["tests/opt/prims.sml", "-o", rbc], dir = NONE, stdin = "",
                                  stdout = out ^ "/prims.cerr", stderr = out ^ "/prims.cerr", timeout = 0} = 0
    in
      if not (c ("--target=stack", out ^ "/prims.rbc") andalso c ("--target=registers", out ^ "/prims.new.rbc"))
      then say ("FAIL new.prims: does not compile: " ^ firstLine (out ^ "/prims.cerr") ^ "\n")
      else
        (ignore (exec {cmd = ["bin/runevm-stack", out ^ "/prims.rbc"], dir = NONE, stdin = "", stdout = out ^ "/prims.stack.out",
                       stderr = out ^ "/prims.stack.out", timeout = 0});
         ignore (exec {cmd = ["bin/runevm", out ^ "/prims.new.rbc"], dir = NONE, stdin = "", stdout = out ^ "/prims.new.out",
                       stderr = out ^ "/prims.new.out", timeout = 0});
         if same (out ^ "/prims.stack.out", out ^ "/prims.new.out") then ()
         else say ("FAIL new.prims: the primitives print differently: "
                   ^ difference (out ^ "/prims.stack.out", out ^ "/prims.new.out") ^ "\n"))
    end

  (* a waiting frame's dead registers go, at every tier, and in a world that
     Runtime.restore put in the place of the first *)
  fun registerDeadRoots () =
    let
      val out = run ^ "/register"
      val () = mkdirs out
      fun check name =
        let val source = "tests/register/" ^ name
            fun fails why = say ("FAIL new." ^ name ^ ": " ^ why ^ "\n")
        in
          if exec {cmd = ["bin/rune", "--target=registers", source ^ ".sml", "-o", out ^ "/" ^ name ^ ".rbc"],
                   dir = NONE, stdin = "", stdout = out ^ "/" ^ name ^ ".cerr", stderr = out ^ "/" ^ name ^ ".cerr", timeout = 0} <> 0
          then fails ("does not compile: " ^ firstLine (out ^ "/" ^ name ^ ".cerr"))
          else
            List.app (fn mode =>
                        let val f = out ^ "/" ^ name ^ "." ^ mode ^ ".out"
                        in
                          ignore (exec {cmd = ["bin/runevm", "--jit=" ^ mode, out ^ "/" ^ name ^ ".rbc"], dir = NONE, stdin = "",
                                        stdout = f, stderr = f, timeout = 0});
                          if same (f, source ^ ".expected") then ()
                          else fails ("--jit=" ^ mode ^ ": " ^ difference (source ^ ".expected", f))
                        end)
                     ["off", "baseline", "opt", "all"]
        end
    in
      check "dead-roots";
      check "restored-roots"
    end

  (* the check of the register code (RegVerify; docs/plans/correctness/linting.md,
     M8) on tests/register/regverify.sml: clean as it is, and each of the
     twenty corruptions its switch makes (RUNE_REGVERIFY_INJECT) refused
     with a message of its own, which the VM's loader lets through all but
     the first of (docs/plans/correctness/vm-verifier.md). Two are of
     suspensions, and made in a program that has them. And a program with a
     tag past 16 bits, clean (tag) *)
  val regverifyKinds =
    [("rep-write", "CON0 writes con0 into register"),
     ("rep-read", "argument 0 of int_add: register"),
     ("unset", "which is not set on every way here"),
     ("stale", "is read for v"),
     ("noresult", "RESULT is due after CALLK"),
     ("arity", "arguments, whose arity is"),
     ("catch", "a handler's block that does not begin with CATCH"),
     ("switch", "where a test says"),
     ("branch", "where a test says not"),
     ("env", "of a function whose closures capture"),
     ("pop", "is reached with"),
     ("image", "the image primitive posix_fork in PRIM"),
     ("image@1", "the image primitive time_sleep in PRIM"),
     ("closure", ", of arity 2"),
     ("claim", "BLACKHOLE after "),
     ("retn", "RETN register 0: register"),
     ("retn-one", "values, not from 2 to 16"),
     ("resultx", "RESULTX of place 16"),
     ("resultx-late", "where no CALLK's RESULT comes just before"),
     ("force", "which is not set on every way here")]
  fun regverifyOne kind =
    let
      val out = run ^ "/regverify"
      val () = mkdirs out
      val err = out ^ "/" ^ kind ^ ".err"
      val clean = kind = "clean" orelse kind = "tag"
      val inject = if clean then (fn e => e) else setEnv ("RUNE_REGVERIFY_INJECT", kind)
      val status = execEnv (inject o setEnv ("RUNE_REGVERIFY", "1"))
                           {cmd = (if kind = "tag" then ["bin/rune", "-O0", "--lint=0", "--read-mid", "tests/register/regverify-tag.mid"]
                                   else if kind = "claim" orelse kind = "force" then ["bin/rune", "--allow-prim", "tests/fibers/thunkorder.sml"]
                                   else ["bin/rune", "--allow-prim", "tests/register/regverify.sml"]) @ ["-o", out ^ "/" ^ kind ^ ".rbc"], dir = NONE,
                            stdin = "", stdout = err, stderr = err, timeout = 0}
      val text = read err
    in
      if clean then (if status = 0 then () else say ("FAIL regverify." ^ kind ^ ": does not compile: " ^ firstLine err ^ "\n"))
      else
        case List.find (fn (k, _) => k = kind) regverifyKinds of
          NONE => say ("FAIL regverify." ^ kind ^ ": no such corruption\n")
        | SOME (_, why) =>
            if String.isSubstring "no place found" text then say ("FAIL regverify." ^ kind ^ ": no place to corrupt\n")
            else if status = 0 then say ("FAIL regverify." ^ kind ^ ": not refused\n")
            else if String.isSubstring "regverify" text andalso String.isSubstring why text then ()
            else say ("FAIL regverify." ^ kind ^ ": refused for another reason: " ^ firstNonEmpty err ^ "\n")
    end

  (* tier 2 tests CALL's function index, trusted register or not: a call of
     what is no closure stops there and goes nowhere. Since D15's C (the
     haskell98 roadmap, item 24) a call of one argument sends an index the
     test refuses to the general path, reg_apply, which tests the kind as the
     interpreter does, so a tuple stops with "expected closure in call"; a
     closure whose index is out of range, there or in a call of more, with
     "bad function index". A jump through the index unchecked would leave the
     table of calls, with neither message *)
  fun callIndex () =
    let
      val out = run ^ "/regverify"
      val () = mkdirs out
      val rbc = out ^ "/call-index.rbc"
      val log = out ^ "/call-index.out"
      val status = execEnv (fn e => e)
                           {cmd = ["bin/rune", "--allow-prim", "-O0", "tests/register/call-index.sml", "-o", rbc], dir = NONE,
                            stdin = "", stdout = log, stderr = log, timeout = 0}
    in
      if status <> 0 then say ("FAIL call-index: does not compile: " ^ firstLine log ^ "\n")
      else
        let val status = execEnv (fn e => e)
                                 {cmd = ["bin/runevm", "--jit=all", "--jit-tier=2", rbc], dir = NONE,
                                  stdin = "", stdout = log, stderr = log, timeout = 60}
            val text = read log
        in if status <> 0 andalso (String.isSubstring "expected closure in call" text
                                    orelse String.isSubstring "bad function index" text) then ()
           else say ("FAIL call-index: status " ^ Int.toString status ^ ": " ^ firstLine log ^ "\n")
        end
    end

  (* the check of the stack code (StackCheck: the loader's checks and
     RbcCheck, at level 2; docs/plans/correctness/linting.md,
     M10) on tests/opt/rbccheck.sml with the lint, whole and linked from
     units: clean as it is, and each corruption its switch makes
     (RUNE_RBCCHECK_INJECT) refused with a message of its own *)
  val rbccheckKinds =
    [("underflow", ("underflow", [], "the stack underflows at")),
     ("height", ("height", [], "the stack or the handlers differ on the paths into")),
     ("handler", ("handler", [], "POPHANDLER without a handler of the function")),
     ("jump-out", ("jump-out", [], "a jump leaves its function")),
     ("ret-handler", ("ret-handler", [], "a handler of the function is still installed")),
     ("local", ("local", [], "the loader refuses the stack code: bad operand for LOCAL")),
     ("link", ("jump-out", ["--units", "--no-cache"], "a jump leaves its function"))]
  fun rbccheckOne kind =
    let
      val out = run ^ "/rbccheck"
      val () = mkdirs out
      val err = out ^ "/" ^ kind ^ ".err"
      val (inject, flags, why) =
        case List.find (fn (k, _) => k = kind) rbccheckKinds of
          SOME (_, (k, flags, why)) => (setEnv ("RUNE_RBCCHECK_INJECT", k), flags, SOME why)
        | NONE => (fn e => e, if kind = "clean-units" then ["--units", "--no-cache"] else [], NONE)
      val status = execEnv (inject o setEnv ("RUNE_LINT", "2"))
                           {cmd = ["bin/rune", "--target=stack"] @ flags @ ["tests/opt/rbccheck.sml", "-o", out ^ "/" ^ kind ^ ".rbc"],
                            dir = NONE, stdin = "", stdout = err, stderr = err, timeout = 0}
      val text = read err
    in
      case why of
        NONE =>
          if kind <> "clean" andalso kind <> "clean-units" then say ("FAIL rbccheck." ^ kind ^ ": no such corruption\n")
          else if status = 0 then () else say ("FAIL rbccheck." ^ kind ^ ": does not compile: " ^ firstNonEmpty err ^ "\n")
      | SOME why =>
          if String.isSubstring "no place found" text then say ("FAIL rbccheck." ^ kind ^ ": no place to corrupt\n")
          else if status = 0 then say ("FAIL rbccheck." ^ kind ^ ": not refused\n")
          else if String.isSubstring "lint after rbccheck" text andalso String.isSubstring why text then ()
          else say ("FAIL rbccheck." ^ kind ^ ": refused for another reason: " ^ firstNonEmpty err ^ "\n")
    end

  (* what the compiler's reader of the stack bytecode (Rbc) and its check
     (RbcCheck) refuse of a file, each with its message, and the VM's loader
     with the reader's where it is the loader that refuses: files written by
     hand here, read by tests/opt/rbcread.sml, which is built of the two *)
  fun rbcRefusals () =
    let
      val zero = BytecodeFixture.u32 0
      val one = BytecodeFixture.u32 1
      val two = BytecodeFixture.u32 2
      val huge = BytecodeFixture.le 4 4294967295
      (* no files, lines, inlined frames nor representations *)
      val nodebug = String.concat (List.tabulate (7, fn _ => zero))
      fun bytes ns = String.implode (List.map Char.chr ns)
      fun header () = BytecodeFixture.header "runtime/stack/opcodes.def"
      fun single code = header () ^ zero ^ zero ^ one
                        ^ zero ^ one ^ BytecodeFixture.text "f" ^ BytecodeFixture.u32 (size code) ^ code ^ nodebug
      fun loader (name, why, data) = (name, true, why, data)
      fun check (name, why, data) = (name, false, why, data)
    in
      [loader ("empty", "not a Rune bytecode file", ""),
       loader ("version1", "unsupported bytecode version", "RUNE" ^ one),
       loader ("string", "bad string constant", header () ^ one ^ bytes [3, 240, 255, 255, 255]),
       loader ("name", "bad function name", header () ^ zero ^ zero ^ one ^ zero ^ one ^ huge),
       loader ("code", "truncated code", header () ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ huge),
       loader ("opcode", "invalid opcode 200 at 0", header () ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ one ^ bytes [200] ^ nodebug),
       loader ("local", "bad operand for LOCAL at 0", header () ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ BytecodeFixture.u32 5
              ^ bytes [5] ^ one ^ nodebug),
       loader ("linepc", "line table out of range", header () ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ one ^ bytes [0]
              ^ one ^ BytecodeFixture.text "a" ^ one ^ BytecodeFixture.u32 5 ^ bytes [9, 0, 2, 2, 0]),
       loader ("callk", "bad operand for CALLK at 1", single (bytes [3, 36] ^ zero ^ two ^ bytes [21])),
       loader ("arity-one", "bad operand for ARITY at 1", single (bytes [3, 45] ^ one ^ bytes [21])),
       loader ("calln", "bad operand for CALLN at 2", single (bytes [3, 3, 46] ^ two ^ bytes [21])),
       loader ("switch", "bad SWITCH table at 1", single (bytes [3, 37] ^ one ^ bytes [3, 3, 3, 3, 3, 3, 21])),
       (* its table ends where the next function begins *)
       loader ("switch-out", "bad SWITCH table at 1", header () ^ zero ^ zero ^ two ^ zero ^ one ^ BytecodeFixture.text "f"
              ^ BytecodeFixture.u32 11 ^ one ^ BytecodeFixture.text "g" ^ BytecodeFixture.u32 13
              ^ bytes [3, 37] ^ one ^ bytes [22] ^ zero ^ bytes [3, 21] ^ nodebug),
       loader ("meta", "bad representations section", header () ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ two ^ bytes [3, 21]
              ^ String.concat (List.tabulate (6, fn _ => zero)) ^ two),
       loader ("meta-stack", "a representations section in stack bytecode", header () ^ zero ^ zero ^ one ^ zero ^ one ^ zero
              ^ two ^ bytes [3, 21] ^ String.concat (List.tabulate (6, fn _ => zero))
              ^ one ^ one ^ one ^ bytes [0] ^ zero ^ zero),
       loader ("units-cut", "bad table of units", single (bytes [3, 21]) ^ one),
       loader ("units-export", "bad table of units", single (bytes [3, 21]) ^ one ^ BytecodeFixture.text "u" ^ one ^ zero ^ zero ^ one),
       loader ("units-more", "bad table of units", single (bytes [3, 21]) ^ zero ^ zero),
       check ("runs-off", "the code runs off the end of f", single (bytes [8])),
       check ("underflow", "the stack underflows at 0 in f", single (bytes [11, 21])),
       check ("join", "the stack or the handlers differ on the paths into 11", single (bytes [4] ^ one ^ bytes [23]
              ^ BytecodeFixture.u32 11 ^ bytes [3, 3, 21])),
       check ("handler-ret", "a handler of the function is still installed at 6 in f", single (bytes [25]
              ^ BytecodeFixture.u32 7 ^ bytes [3, 21, 21])),
       check ("pophandler", "POPHANDLER without a handler of the function at 0 in f", single (bytes [26, 3, 21])),
       check ("arity", "ARITY not after a CLOSURE (at 1)", single (bytes [3, 45] ^ BytecodeFixture.le 4 2 ^ bytes [21])),
       check ("immediate", "an operand at 0 is out of range", single (bytes [2] ^ BytecodeFixture.le 4 1073741824 ^ bytes [21])),
       check ("leave", "a jump leaves its function at 0 in f", header () ^ zero ^ zero ^ two ^ zero ^ one ^ BytecodeFixture.text "f"
              ^ BytecodeFixture.u32 5 ^ one ^ BytecodeFixture.text "g" ^ BytecodeFixture.u32 7
              ^ bytes [22] ^ BytecodeFixture.u32 5 ^ bytes [3, 21] ^ nodebug),
       check ("empty-function", "function f has no code", header () ^ zero ^ zero ^ two ^ zero ^ one ^ BytecodeFixture.text "f"
              ^ zero ^ one ^ BytecodeFixture.text "g" ^ two ^ bytes [3, 21] ^ nodebug)]
    end
  fun rbcRefusalsAll () =
    let
      val out = run ^ "/rbc-refusals"
      val () = (rmTree out; mkdirs out)
      fun f x = out ^ "/" ^ x
      val sources = ["build/config.sml", "lib/compiler/util/scon.sml", "lib/compiler/util/stamp_table.sml", "lib/compiler/state_sig.sml",
                     "lib/compiler/state.sml", "src/isa/isa.sml", "src/isa/stack.sml", "src/isa/prims.sml",
                     "lib/compiler/backend/opcodes.sml", "lib/compiler/backend/prims.sml", "src/isa/rbc.sml", "src/isa/rbccheck.sml",
                     "tests/opt/rbcread.sml"]
      fun go (way, cmd) = exec {cmd = cmd, dir = NONE, stdin = "", stdout = f (way ^ ".out"), stderr = f (way ^ ".err"), timeout = 60}
      fun one (name, isLoaders, why, data) =
        let
          val file = f (name ^ ".rbc")
          val () = write (file, data)
          val status = go (name ^ ".read", ["bin/runevm", f "rbcread.rbc", file])
        in
          if status = 1 andalso String.isPrefix why (read (f (name ^ ".read.out"))) then ()
          else say ("FAIL rbc-refusals " ^ name ^ ": the reader exits " ^ Int.toString status ^ ": " ^ firstNonEmpty (f (name ^ ".read.out")) ^ "\n");
          if not isLoaders then ()
          else if go (name ^ ".vm", ["bin/runevm-stack", file]) <> 0
                  andalso String.isSubstring why (read (f (name ^ ".vm.err"))) then ()
          else say ("FAIL rbc-refusals " ^ name ^ ": runevm-stack says otherwise: " ^ firstNonEmpty (f (name ^ ".vm.err")) ^ "\n")
        end
    in
      if go ("compile", ["bin/rune", "--library", "collections"] @ sources @ ["-o", f "rbcread.rbc"]) <> 0
      then say ("FAIL rbc-refusals: tests/opt/rbcread.sml does not compile: " ^ firstNonEmpty (f "compile.err") ^ "\n")
      else
        (List.app one (rbcRefusals ());
         (* and one it accepts, which runs every instruction *)
         write (f "every-opcode.rbc", BytecodeFixture.assemble {opdefs = "runtime/stack/opcodes.def", primdefs = "runtime/prims.def",
                                                                listing = "tests/opt/every-opcode.rasm"});
         if go ("every-opcode", ["bin/runevm", f "rbcread.rbc", f "every-opcode.rbc"]) = 0 then ()
         else say ("FAIL rbc-refusals every-opcode: refused: " ^ firstNonEmpty (f "every-opcode.out") ^ "\n"))
    end

  (* every instruction of the stack bytecode, HALT and JUMPIF among them,
     which the compiler never writes: tests/opt/every-opcode.rasm, which
     must name each, assembled and run by runevm-stack, prints what
     every-opcode.expected says *)
  fun stackEveryOpcode () =
    let
      val out = run ^ "/stack-every-opcode"
      val () = mkdirs out
      fun f x = out ^ "/" ^ x
      val listing = "tests/opt/every-opcode.rasm"
      val used = List.mapPartial (fn line => case String.tokens Char.isSpace (BytecodeFixture.withoutComment line) of
                                               op' :: _ => SOME op' | [] => NONE) (lines (read listing))
      val missing = List.filter (fn op' => not (List.exists (fn name => name = op') used))
                      (List.map hd (BytecodeFixture.definitions "runtime/stack/opcodes.def"))
      val () = write (f "every-opcode.rbc", BytecodeFixture.assemble {opdefs = "runtime/stack/opcodes.def",
                                                                      primdefs = "runtime/prims.def", listing = listing})
      fun run' (way, flags) =
        let val status = exec {cmd = ["bin/runevm-stack"] @ flags @ [f "every-opcode.rbc"], dir = NONE, stdin = "",
                               stdout = f (way ^ ".out"), stderr = f (way ^ ".err"), timeout = 60}
        in
          if status = 0 andalso same ("tests/opt/every-opcode.expected", f (way ^ ".out")) then ()
          else say ("FAIL stack-every-opcode " ^ way ^ ": exits " ^ Int.toString status ^ ": "
                    ^ difference ("tests/opt/every-opcode.expected", f (way ^ ".out")) ^ " " ^ firstLine (f (way ^ ".err")) ^ "\n")
        end
    in
      if null missing then () else say ("FAIL stack-every-opcode: the listing does not name " ^ String.concatWith " " missing ^ "\n");
      List.app run' [("plain", []), ("checked", ["--checked"]), ("stress", ["--nursery", "0", "--gc-stress", "1"])]
    end

  (* ---- jit *)
  (* What stress invalidates is not taken back: the region of the code, 64 MB,
     only fills, and once it is full nothing more is compiled. The programs of
     tests/lang and tests/perf end before that -- of those that run longest
     rt.tailcall_loop fills the most, 46 MB (--jit-stats) --, but the compiler
     compiling a program does not, and would be tested for its beginning
     alone: jit/@boot-* has no such mode. *)
  val jitModes =
    [("off", ["--jit=off"], ""), ("all", ["--jit=all"], "--jit=all"),
     ("odd", ["--jit=all", "--jit-only=odd"], "every other function compiled"),
     ("stress", ["--jit=baseline", "--jit-calls=1", "--jit-work=1", "--jit-stress=5"], "tiering up and invalidating (--jit-stress)"),
     ("opt", ["--jit=all", "--jit-tier=2"], "every function at tier 2 (--jit-tier=2)"),
     ("optodd", ["--jit=all", "--jit-only=odd", "--jit-tier=2"], "every other function at tier 2"),
     ("deopt", ["--jit=all", "--jit-tier=2", "--deopt-stress=1"],
      "leaving for the interpreter after every instruction (--deopt-stress=1)"),
     ("profile", ["--jit=all", "--jit-tier=2", "--jit-profile"], "tier 2 counting its calls and branches (--jit-profile)")]

  fun jitName src = String.translate (fn #"/" => "_" | c => str c) (base src)

  (* a program compiled by a compiler, its siblings named from b: Rune's
     by bin/rune, and another language's by its own (rhc's, whose program
     may be a directory: tests/runner/hslang.sml) *)
  (* counts: whether the modes' instruction counts are held to each other
     too, which a program whose path depends on its run (the clock) cannot
     be: its output alone is compared then *)
  fun jitOneOf counts (compiler, b, src) =
    let
      val n = String.translate (fn #"/" => "_" | c => str c) b
      val dir = jitDir () ^ "/" ^ n
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
    in
      if exec {cmd = [compiler] @ sib (b, ".cargs") @ [src, "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "",
               stderr = f "cerr", timeout = 0} <> 0
      then say ("FAIL jit." ^ n ^ ": " ^ firstNonEmpty (f "cerr") ^ "\n")
      else
        let
          val _ = exec {cmd = [jitVm (), "--disasm", f "prog.rbc"], dir = NONE, stdin = "", stdout = f "disasm", stderr = "",
                        timeout = 0}
          val () =
            List.app (fn (mode, jit, _) =>
                        let
                          val code = exec {cmd = [jitVm (), "--count"] @ jit @ sib (b, ".vmargs") @ ["prog.rbc"] @ sib (b, ".args"),
                                           dir = SOME dir, stdin = stdinOf b, stdout = f ("stdout." ^ mode),
                                           stderr = f ("stderr." ^ mode), timeout = 600}
                        in
                          append (f ("stderr." ^ mode), "exit " ^ Int.toString code ^ "\n");
                          write (f ("count." ^ mode), countOf (f ("stderr." ^ mode)))
                        end)
                     jitModes
          (* nothing ran is no pass: a run that could not start, or nothing
             printed by a run that ends well where the program has an
             expected output (but one whose output is the restored image's,
             .restore; a program that writes files where it runs here stops,
             the same in every mode) *)
          fun exited (mode, k) = List.exists (fn l => l = "exit " ^ k) (lines (read (f ("stderr." ^ mode))))
          (* a mode's standard error, but for --count's line where counts
             are not compared *)
          fun errs mode =
            if counts then f ("stderr." ^ mode)
            else (write (f ("errs." ^ mode),
                         String.concat (List.map (fn l => l ^ "\n")
                                          (List.filter (not o String.isPrefix "runevm: count:") (lines (read (f ("stderr." ^ mode)))))));
                  f ("errs." ^ mode))
          val unstarted = List.find (fn (mode, _, _) => exited (mode, "126") orelse exited (mode, "127")) jitModes
          val silent = size (read (b ^ ".expected")) > 0 andalso not (exists (b ^ ".restore"))
                       andalso size (read (f "stdout.off")) = 0 andalso exited ("off", "0")
        in
          case unstarted of
            SOME (mode, _, _) =>
              say ("FAIL jit." ^ n ^ ": the VM did not run with --jit=" ^ mode ^ ": " ^ firstLine (f ("stderr." ^ mode)) ^ "\n")
          | NONE =>
              if silent then say ("FAIL jit." ^ n ^ ": prints nothing interpreted, where " ^ b ^ ".expected is not empty\n")
              else
                List.app (fn (mode, _, what) =>
                            if mode = "off" then ()
                            else if not (same (f "stdout.off", f ("stdout." ^ mode))) then
                              say ("FAIL jit." ^ n ^ ": prints differently with " ^ what ^ ": " ^ difference (f "stdout.off", f ("stdout." ^ mode)) ^ "\n")
                            else if counts andalso not (same (f "count.off", f ("count." ^ mode))) then
                              say ("FAIL jit." ^ n ^ ": counts " ^ read (f "count.off") ^ " interpreted, " ^ read (f ("count." ^ mode))
                                   ^ " with " ^ what ^ "\n")
                            else if not (same (errs "off", errs mode)) then
                              say ("FAIL jit." ^ n ^ ": standard error differs with " ^ what ^ ": "
                                   ^ difference (errs "off", errs mode) ^ "\n")
                            else ())
                         jitModes
        end
    end
  val jitOneWith = jitOneOf true
  fun jitOne src = jitOneWith ("bin/rune", base src, src)

  (* ---- aot: the code `rune --native` makes of a program (lib/native,
     ir-and-optimization M13), run by `runevm --native`, prints what the
     register bytecode alone prints on runevm, exits as it does, and errs
     as it does, traces included: a native frame's pc is one of the
     bytecode's at the same position (lib/native/backend/emit.sml); a
     program with an .expected prints that. It allocates what the bytecode
     does too, the same bytes and objects (--count, whose instructions
     native code does not count), and runs without native code no more of
     itself than tests/native-left.txt says (NativeLeft). tests/aot has the paths E13
     found wanting and those the milestone asks for: a million tail calls
     through the general path of a call in constant stack (tail.vmargs), an
     interrupt raised at a poll of native code, handlers past the array's
     first room, the primitives native code does in line (M14). Not a
     program that writes an image (a .restore beside it, or the emulated
     fork), which a run with native code refuses (EBUSY: runtime/image.c),
     nor one that prints the count of instructions (nativeRuns).
     tests/aot's at every level and in units (whole of their Mid), each
     build's runs compared; the others at the default level, whose other
     levels the oracle levels runs natively. For AArch64 (M21, the suites
     aot-aarch64 and exe-aarch64) the native run is under qemu, as is the
     executable's below, but where this machine is such a one (CI's,
     .github/workflows/aarch64.yml), and held to what this machine's VM
     prints *)
  type nativeFor = {suite : string, option : string, vm : string, by : string list}
  val forHere : nativeFor = {suite = "", option = "--native", vm = "bin/runevm", by = []}
  val onA64 = List.exists (fn x => x = ("machine", "aarch64")) (Posix.ProcEnv.uname ())
  val forA64 : nativeFor =
    if onA64 then {suite = "-aarch64", option = "--native=aarch64-linux", vm = "bin/runevm", by = []}
    else {suite = "-aarch64", option = "--native=aarch64-linux", vm = "bin/runevm-aarch64",
          by = ["qemu-aarch64", "-L", Sh.env ("A64ROOT", "/usr/aarch64-linux-gnu")]}
  val aotSrcs = glob ("tests/aot", ".sml")
  (* and programs with fibers, whose turns end by a slice: those of
     tests/fibers whose .vmargs says which (windowsjobs.sml has them so too) *)
  val fiberSrcs = List.filter (fn f => exists (fromRoot (OS.Path.base f ^ ".vmargs"))) (glob ("tests/fibers", ".sml"))
  fun ofFibers src = List.exists (fn s => s = src) fiberSrcs
  val aotLevels = List.map (fn k => (k, levelFlags k)) ["O1", "O0", "O2", "O3", "U1"]
  fun aotOne ({suite, option, vm = nativeVm, ...} : nativeFor, src, levels) =
    let
      val b = base src and n0 = name src
      val dir = run ^ "/aot" ^ suite ^ "/" ^ n0
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      (* standard error with --count's line less its instructions, which has
         what the program allocated; of a program whose interrupt native
         code raises at an allocation's limit, so before the object that
         the bytecode makes before its next poll, no more than that there
         is a line, nor of one with fibers, whose turns a slice ends
         elsewhere in native code; nor where the native run is another VM's than bin/runevm
         (AArch64's under qemu, which may be built without the libffi that
         this machine's has: a program that asks takes another path) *)
      fun allocated file =
        List.map (fn l => if ofFibers src andalso String.isPrefix "runevm: " l then ""
                          else if not (String.isPrefix "runevm: count: " l) then l
                          else if n0 = "interrupt" orelse nativeVm <> "bin/runevm" then ""
                          else Substring.string (#2 (Substring.position " instructions" (Substring.full l))))
                 (lines (read (f file)))
      fun level (k, flags) =
        let
          val n = if k = "O1" then n0 else n0 ^ "@" ^ k
          val () = OS.FileSys.remove (f "prog.nat") handle OS.SysErr _ => ()
        in
          if execEnv (NativeLeft.compiling o setEnv ("RUNEVM_INTINF", "sml"))
                     {cmd = ["bin/rune", option] @ flags @ sib (b, ".cargs") @ [src, "-o", f "prog.rbc"], dir = NONE, stdin = "",
                      stdout = "", stderr = f "cerr", timeout = 0} <> 0
          then say ("FAIL aot." ^ n ^ ": rune --native: " ^ NativeLeft.firstOwn (f "cerr") ^ "\n")
          else if not (exists (f "prog.nat")) then say ("FAIL aot." ^ n ^ ": rune --native wrote no prog.nat\n")
          else
            let
              fun go (way, vm, opts) =
                exec {cmd = [vm] @ opts @ sib (b, ".vmargs") @ ["prog.rbc"] @ sib (b, ".args"), dir = SOME dir,
                      stdin = stdinOf b, stdout = f ("stdout." ^ way), stderr = f ("stderr." ^ way), timeout = 600}
              val vm = go ("vm", "bin/runevm", ["--count"])
              val nat = go ("native", nativeVm, "--native" :: NativeLeft.running)
              val () = write (f "said", read (f "stderr.native"))
              val () = write (f "stderr.native", NativeLeft.ownJit (read (f "stderr.native")))
            in
              if nat = 126 orelse nat = 127 then say ("FAIL aot." ^ n ^ ": " ^ nativeVm ^ " --native did not run\n")
              else if exists (b ^ ".expected") andalso read (b ^ ".expected") <> read (f "stdout.native") then
                say ("FAIL aot." ^ n ^ ": prints other than " ^ b ^ ".expected: " ^ difference (b ^ ".expected", f "stdout.native") ^ "\n")
              else if not (same (f "stdout.vm", f "stdout.native")) then
                say ("FAIL aot." ^ n ^ ": prints differently: " ^ difference (f "stdout.vm", f "stdout.native") ^ "\n")
              else if vm <> nat then
                say ("FAIL aot." ^ n ^ ": exits " ^ Int.toString nat ^ ", not " ^ Int.toString vm ^ ": "
                     ^ firstNonEmpty (f "stderr.native") ^ "\n")
              else if allocated "stderr.vm" <> allocated "stderr.native" then
                say ("FAIL aot." ^ n ^ ": standard error, or what is allocated, differs: " ^ difference (f "stderr.vm", f "stderr.native") ^ "\n")
              else
                case NativeLeft.wrong {program = NativeLeft.nameOf src, level = k, compile = read (f "cerr"), run = SOME (read (f "said")),
                                       stale = nativeVm = "bin/runevm"} of
                  NONE => ()
                | SOME why => say ("FAIL aot." ^ n ^ ": " ^ why ^ "\n")
            end
        end
    in List.app level levels end

  (* Of a program whose calls go through the functions that the VM adds to one
     as it loads it -- a call's general path's and the one a fiber begins in --
     a native run interprets no instruction and the JIT compiles no
     function: the compiler puts them into the program, whose native code they
     are (VmFuncs). Each prints what it is to, and a trace has of them
     what it has under runevm. *)
  val wholeSrcs =
    List.map (fn n => "tests/lang/" ^ n ^ ".sml")
             ["dec.fun_alias-more-arguments", "rt.closure_apply-paths", "rt.closure_apply-stack-end", "rt.trace_applied"]
    @ ["tests/fibers/arities.sml", "tests/fibers/born.sml"]
  fun aotWhole src =
    let
      val b = base src and n = name src
      val dir = run ^ "/aot/@whole/" ^ n
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL aot.@whole." ^ n ^ ": " ^ why ^ "\n")
      fun go (way, options) =
        exec {cmd = ["bin/runevm"] @ options @ sib (b, ".vmargs") @ [f "prog.rbc"] @ sib (b, ".args"), dir = NONE, stdin = stdinOf b,
              stdout = f (way ^ ".out"), stderr = f (way ^ ".err"), timeout = 600}
      fun program l = not (List.exists (fn p => String.isPrefix p l) ["runevm: count:", "runevm: jit:"])
      fun says what = List.exists (String.isPrefix ("runevm: " ^ what)) (lines (read (f "native.err")))
    in
      if exec {cmd = ["bin/rune", "--native"] @ sib (b, ".cargs") @ [src, "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "",
               stderr = f "cerr", timeout = 0} <> 0
      then fail ("rune --native: " ^ firstNonEmpty (f "cerr"))
      else
        let val vm = go ("vm", []) and nat = go ("native", ["--native", "--count", "--jit-stats"])
        in
          if nat <> vm then fail ("exits " ^ Int.toString nat ^ ", not " ^ Int.toString vm ^ ": " ^ firstNonEmpty (f "native.err"))
          else if not (same (b ^ ".expected", f "native.out")) then fail (difference (b ^ ".expected", f "native.out"))
          else if List.filter program (lines (read (f "native.err"))) <> lines (read (f "vm.err")) then
            fail ("standard error differs: " ^ difference (f "vm.err", f "native.err"))
          else if not (says "count: 0 instructions") then
            fail ("interprets some: " ^ String.concatWith "; " (List.filter (not o program) (lines (read (f "native.err")))))
          else if not (says "jit: 0 of ") then fail "the JIT compiles some"
          else ()
        end
    end

  (* native code for Windows (--native=x86_64-windows; ir-and-optimization
     M20), as far as it goes with neither its runtime nor Windows: of each
     program of tests/aot the code is made and checked (the runner's lint
     level) and its object with it, before the runtime is asked for, which is
     in no such directory; and an image of it is refused by the VM here,
     whose calls into C are others. A front end's --native=TARGET
     (BackendCli) is rune's: rprolog's image for Windows is refused so too.
     Run, it is the runner's windows/exe (tests/runner/windowschecks.sml) *)
  fun aotWindows () =
    let
      val dir = run ^ "/aot/@windows"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL aot.@windows: " ^ why ^ "\n")
      fun make (args, err) = exec {cmd = ["bin/rune", "--native=x86_64-windows"] @ args, dir = NONE, stdin = "", stdout = "", stderr = f err, timeout = 0}
      fun object src =
        let val n = name src
        in
          if make (["--runtime", f "none"] @ sib (base src, ".cargs") @ [src, "-o", f "prog.exe"], n ^ ".err") = 0 then fail (n ^ ": an executable without a runtime")
          else if not (String.isSubstring "no runtime for native executables in" (read (f (n ^ ".err")))) then fail (n ^ ": " ^ firstNonEmpty (f (n ^ ".err")))
          else if exists (f "prog.exe") then fail (n ^ ": no runtime, and a file left") else ()
        end
    in
      List.app object aotSrcs;
      List.app (fn (n, compiler, args) =>
          if exec {cmd = [compiler, "--native=x86_64-windows"] @ args @ ["-o", f (n ^ ".rbc")], dir = NONE, stdin = "", stdout = "",
                   stderr = f (n ^ ".err"), timeout = 0} <> 0
          then fail (n ^ ": " ^ firstNonEmpty (f (n ^ ".err")))
          else if exec {cmd = ["bin/runevm", "--native", n ^ ".rbc"], dir = SOME dir, stdin = "", stdout = f (n ^ ".out"),
                        stderr = f (n ^ ".said"), timeout = 60} <> 2
                  orelse not (String.isSubstring "made for Windows" (read (f (n ^ ".said"))))
          then fail (n ^ ": an image for Windows is not refused: " ^ firstNonEmpty (f (n ^ ".said"))) else ())
        [("hello", "bin/rune", ["examples/hello.sml"]), ("hello-pl", "bin/rprolog", ["examples/hello.pl", "-g", "main"])]
    end

  (* The escape of a length (runtime/value.h, LEN_ESCAPE) in native code: a
     compiler whose back end is of the VM where an object of 2^21 elements
     has it (bin/runevm-escape) -- this one with the files that `make
     templates` writes made for that VM -- compiles the test of the escape,
     which does on that VM what it does on every other. No other test has
     native code meet an escape, which is of 4 GB. *)
  fun nativeEscape () =
    let
      val dir = run ^ "/native-escape"
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL native-escape: " ^ why ^ "\n")
      val made = List.map (fn (options, file) => (options, "lib/native/" ^ file, f file))
                   [([], "native_sequences.sml"), (["--aarch64"], "native_sequences_a64.sml"), (["--signature"], "native_sequences_sig.sml"),
                    (["--layout"], "native_layout.sml")]
      fun step (what, cmd, out) =
        exec {cmd = cmd, dir = NONE, stdin = "", stdout = out, stderr = f "err", timeout = 900} = 0
        orelse (fail (what ^ ": " ^ firstNonEmpty (f "err")); false)
      fun source file = case List.find (fn (_, was, _) => was = file) made of SOME (_, _, is) => is | NONE => file
      val test = "tests/lang/rt.size_escape"
    in
      if List.all (fn (options, _, is) => step ("the templates", ["bin/runenative-templates-escape"] @ options, is)) made
         andalso step ("the compiler", ["bin/rune", "-o", f "rune.rbc"] @ List.map source (bootSrcs ()), f "out")
         andalso step ("its compile", ["bin/runevm", f "rune.rbc", "--lib", "lib", "--no-cache", "-O2", "--native", test ^ ".sml", "-o", f "prog.rbc"], f "out")
         andalso step ("its program", ["bin/runevm-escape", "--native", f "prog.rbc"], f "stdout")
         andalso not (same (test ^ ".expected", f "stdout"))
      then fail (difference (test ^ ".expected", f "stdout")) else ()
    end

  (* ---- exe: a native executable (`rune --native -o PROG`: lib/native's
     NativeObject linked by lib/link against build/librunevm.a,
     ir-and-optimization M15) prints what the register bytecode prints on
     runevm, exits as it does and errs as it does, traces included: the
     VM's options of a .vmargs from RUNEVM_OPTIONS, and the name the
     messages and CommandLine.name give from RUNEVM_NAME, the .rbc's. Not a
     program that writes an image nor one that prints the count, as aot.
     Mixed, it does so again with every other function left out of its
     native code and compiled at tier 2 before it starts, whose code and the
     native code then call each other, from the region of the JIT in the
     executable's bss; and with those compiled at tier 1, and interpreted
     (but not another machine's, whose runs are emulated). The bytecode it carries, which the runtime trusts, is
     checked in one of its runs (--check-bytecode): the last of these, or
     else a run more, which another machine's emulated runs go without *)
  fun exePath dir = dir ^ "/prog"
  fun exeBuildFor option (src, dir, envf) =
    let fun f x = dir ^ "/" ^ x
    in
      if execEnv (setEnv ("RUNEVM_INTINF", "sml") o envf) {cmd = ["bin/rune", option] @ sib (base src, ".cargs") @ [src, "-o", exePath dir], dir = NONE,
                       stdin = "", stdout = "", stderr = f "cerr.native", timeout = 0} <> 0
      then SOME ("rune --native: " ^ firstNonEmpty (f "cerr.native"))
      else if exists (f "prog.nat") then SOME "rune --native -o prog wrote an image, not an executable"
      else if not (OS.FileSys.access (exePath dir, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false)
      then SOME "rune --native -o prog wrote no executable"
      else NONE
    end
  val exeBuild = exeBuildFor "--native"
  fun exeRun (b, dir, way, cmd, envf) =
    execEnv (setEnv ("RUNEVM_INTINF", "sml") o envf)
            {cmd = cmd, dir = SOME dir, stdin = stdinOf b, stdout = dir ^ "/stdout." ^ way, stderr = dir ^ "/stderr." ^ way,
             timeout = 600}
  (* what prints the sign of a NaN that an operation makes, which is the
     machine's (0.0 / 0.0 is negative on x86-64, not on AArch64), held to the VM of the
     executable's machine *)
  val ofItsMachine = ["prims"]
  fun exeOne ({suite, option, vm = itsVm, by} : nativeFor, src, mixed) =
    let
      val b = base src and n = name src
      val dir = run ^ "/exe" ^ suite ^ "/" ^ n
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe." ^ n ^ ": " ^ why ^ "\n")
    in
      if exec {cmd = ["bin/rune"] @ sib (b, ".cargs") @ [src, "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "",
               stderr = f "cerr", timeout = 0} <> 0
      then fail ("rune: " ^ firstNonEmpty (f "cerr"))
      else
        let
          val vm = exeRun (b, dir, "vm", [if List.exists (fn m => m = n) ofItsMachine then itsVm else "bin/runevm"] @ sib (b, ".vmargs") @ ["prog.rbc"] @ sib (b, ".args"), fn e => e)
          fun runs (w, options) =
            let
              val out = f ("stdout." ^ w) and err = f ("stderr." ^ w)
              val nat = exeRun (b, dir, w, by @ [exePath dir] @ sib (b, ".args"),
                                setEnv ("RUNEVM_OPTIONS", String.concatWith " " (sib (b, ".vmargs") @ options))
                                o setEnv ("RUNEVM_NAME", "prog.rbc") o unsetEnv ["RUNEVM_JIT", "RUNEVM_JIT_TIER"])
            in
              if nat = 126 orelse nat = 127 then fail (w ^ ": the executable did not run")
              else if exists (b ^ ".expected") andalso read (b ^ ".expected") <> read out then
                fail (w ^ ": prints other than " ^ b ^ ".expected: " ^ difference (b ^ ".expected", out))
              else if not (same (f "stdout.vm", out)) then fail (w ^ ": prints differently: " ^ difference (f "stdout.vm", out))
              else if vm <> nat then fail (w ^ ": exits " ^ Int.toString nat ^ ", not " ^ Int.toString vm ^ ": " ^ firstNonEmpty err)
              else if not (same (f "stderr.vm", err)) then
                fail (w ^ ": standard error differs: " ^ difference (f "stderr.vm", err))
              else ()
            end
          fun way (w, envf, options) =
            case exeBuildFor option (src, dir, envf) of
              SOME why => fail (w ^ ": " ^ why)
            | NONE => runs (w, options)
          val checked = ["--check-bytecode"]
          fun half (w, options) =
            (way (w, setEnv ("RUNE_NATIVE_ONLY", w), ["--jit=all", "--jit-tier=2"] @ options);
             if not (List.null by) then ()
             else
               (runs (w ^ "-tier1", ["--jit=all", "--jit-tier=1"]);
                runs (w ^ "-interpreted", ["--jit-calls=1000000000", "--jit-work=1000000000"])))
        in
          way ("exe", unsetEnv ["RUNE_NATIVE_ONLY"], []);
          if mixed then (half ("odd", []); half ("even", checked))
          else if List.null by then runs ("checked", checked)
          else ()
        end
    end

  (* the front ends' executables for AArch64: a program of Prolog, Scheme
     and Lisp prints what its bytecode does here. Its functions come after
     those of the language's runtime, the 2,048th of the program and on,
     whose places in the VM's table of calls are past what an instruction
     has an offset for: none may be left out for want of a form of one
     (`encode`, among the reasons RUNE_NATIVE_STATS gives) *)
  fun exeFrontEnds () =
    let
      val {suite, option, by, ...} = forA64
      val dir = run ^ "/exe" ^ suite ^ "/@front-ends"
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      fun one (n, compiler, args) =
        let
          fun fail why = say ("FAIL exe.@front-ends: " ^ n ^ ": " ^ why ^ "\n")
          fun made (options, out, err) =
            execEnv (setEnv ("RUNE_NATIVE_STATS", "1"))
                    {cmd = [compiler] @ options @ args @ ["-o", f out], dir = NONE, stdin = "", stdout = "", stderr = f err, timeout = 0} = 0
          fun ran (way, cmd) = exec {cmd = cmd, dir = SOME dir, stdin = "", stdout = f (n ^ "." ^ way), stderr = f (n ^ ".err"), timeout = 120}
        in
          if not (made ([], n ^ ".rbc", n ^ ".err")) then fail (firstNonEmpty (f (n ^ ".err")))
          else if not (made ([option], n, n ^ ".stats")) then fail (firstNonEmpty (f (n ^ ".stats")))
          else if not (String.isSubstring "native: " (read (f (n ^ ".stats")))) then fail "no word of the functions made"
          else if String.isSubstring " encode\n" (read (f (n ^ ".stats"))) then
            fail ("functions left to the interpreter: " ^ String.concatWith ";" (lines (read (f (n ^ ".stats")))))
          else if ran ("vm", ["bin/runevm", n ^ ".rbc"]) <> 0 orelse ran ("native", by @ [f n]) <> 0 then fail (firstNonEmpty (f (n ^ ".err")))
          else if not (same (f (n ^ ".vm"), f (n ^ ".native"))) then fail (difference (f (n ^ ".vm"), f (n ^ ".native")))
          else ()
        end
    in
      List.app one [("prolog", "bin/rprolog", ["examples/hello.pl", "-g", "main"]), ("scheme", "bin/rscheme", ["examples/hello.scm"]),
                    ("lisp", "bin/rlisp", ["examples/hello.lisp"])]
    end

  (* the end of what a front end compiles: a program that writes a word and
     asks for a status, or for none, ends with that and has its word written,
     whichever way it is linked and whatever runs it. The unit that ends a
     program is linked last: behind a base image, which is held to the link of
     all the units (--verify-store), and where there is none (docs/units.md,
     Linking) *)
  fun frontEndEnds compiler =
    let
      val dir = run ^ "/ends/" ^ compiler
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL ends/" ^ compiler ^ ": " ^ why ^ "\n")
      (* its file's suffix, what it writes, its options and its text *)
      fun program NONE =
            (case compiler of
               "rscheme" => (".scm", "word", [], "(import (scheme base) (scheme write)) (display \"word\")\n")
             | "rlisp" => (".lisp", "word", [], "(princ \"word\")\n")
             | _ => (".pl", "wordtrue.\n", ["-g", "main"], "main :- write(word).\n"))   (* with the goal's answer *)
        | program (SOME n) =
            (case compiler of
               "rscheme" => (".scm", "word", [], "(import (scheme base) (scheme write) (scheme process-context)) (display \"word\") (exit " ^ n ^ ")\n")
             | "rlisp" => (".lisp", "word", ["--ext=os"], "(princ \"word\") (rlisp-ext:exit " ^ n ^ ")\n")
             | _ => (".pl", "word", ["-g", "main"], "main :- write(word), halt(" ^ n ^ ").\n"))
      fun one (way, options, engines) ending =
        let
          val (suffix, word, own, text) = program ending
          val what = way ^ "-" ^ getOpt (ending, "end")
          val src = f (what ^ suffix) and out = f (what ^ ".rbc") and err = f (what ^ ".err")
          fun ran engine =
            let
              val code = exec {cmd = engine @ [out], dir = NONE, stdin = "", stdout = f (what ^ ".out"), stderr = err, timeout = 120}
              val said = read (f (what ^ ".out"))
            in
              if Int.toString code = getOpt (ending, "0") andalso said = word andalso read err = "" then ()
              else fail (String.concatWith " " (what :: engine) ^ ": exits " ^ Int.toString code ^ " and writes \"" ^ String.toString said ^ "\": "
                         ^ firstNonEmpty err)
            end
        in
          write (src, text);
          (* the least of the lints: the libraries compiled before had no more, and more would compile them anew *)
          if exec {cmd = ["bin/" ^ compiler, "--lint=0"] @ own @ options @ [src, "-o", out], dir = NONE, stdin = "", stdout = "", stderr = err, timeout = 0} <> 0
          then fail (what ^ ": " ^ firstNonEmpty err)
          else List.app ran engines
        end
      fun each (way, endings) = List.app (one way) endings
    in
      each (("base", [], [["bin/runevm"], ["bin/runevm", "--jit=off"], ["bin/runevm", "--jit=all", "--jit-tier=2"]]), [NONE, SOME "0", SOME "1", SOME "3"]);
      each (("stack", ["--target=stack"], [["bin/runevm-stack"]]), [NONE, SOME "3"]);
      each (("units", ["--no-stdlib"], [["bin/runevm"]]), [NONE, SOME "3"]);
      each (("O2", ["-O2"], [["bin/runevm"]]), [NONE, SOME "3"]);
      each (("native", ["--native"], [["bin/runevm", "--native"]]), [NONE, SOME "3"]);
      each (("verified", ["--verify-store", "--store", f "store"], [["bin/runevm"]]), [NONE])
    end

  (* images and an executable: one the VM wrote is
     carried on by the executable of its program, in native code where the
     program's allows it, and by that of another program, which has no code
     for it, as the VM carries it on; one of its own run is refused, EBUSY
     (runtime/image.c), and none is written *)
  fun exeImages () =
    let
      val dir = run ^ "/exe/@images"
      val () = (rmTree dir; scratch dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@images: " ^ why ^ "\n")
      val image = "tests/out/rt.save_first.img"
      fun go (way, cmd, options) =
        execEnv (setEnv ("RUNEVM_OPTIONS", options))
                {cmd = cmd, dir = SOME dir, stdin = "", stdout = f (way ^ ".out"), stderr = f (way ^ ".err"), timeout = 120}
      fun compiled (src, out) =
        exec {cmd = ["bin/rune"] @ (if String.isSuffix ".rbc" out then [] else ["--native"]) @ [src, "-o", f out], dir = NONE,
              stdin = "", stdout = "", stderr = f "cerr", timeout = 0} = 0
      fun restored (way, cmd, options) =
        let val code = go (way, cmd, options)
        in
          if code <> 0 then fail (way ^ ": exits " ^ Int.toString code ^ ": " ^ firstNonEmpty (f (way ^ ".err")))
          else if not (same ("tests/lang/rt.save_first.restore", f (way ^ ".out"))) then
            fail (way ^ ": " ^ difference ("tests/lang/rt.save_first.restore", f (way ^ ".out")))
          else if read (f (way ^ ".err")) <> "" then fail (way ^ ": says " ^ firstNonEmpty (f (way ^ ".err")))
          else ()
        end
    in
      if not (compiled ("tests/lang/rt.save_first.sml", "first.rbc") andalso compiled ("tests/lang/rt.save_first.sml", "first")
              andalso compiled ("tests/opt/foreign.sml", "foreign")) then fail ("rune: " ^ firstNonEmpty (f "cerr"))
      else if go ("save-exe", [f "first"], "") = 0 orelse exists (f image) then fail "an executable's run was saved"
      else if not (String.isPrefix "runevm: uncaught exception SysErr" (read (f "save-exe.err"))) then
        fail ("an image refused: " ^ firstNonEmpty (f "save-exe.err"))
      else if go ("save-vm", [fromRoot "bin/runevm", "first.rbc"], "") <> 0 orelse not (exists (f image)) then
        fail ("the VM wrote no image: " ^ firstNonEmpty (f "save-vm.err"))
      else
        (restored ("restored", [f "first"], "--restore " ^ image);
         restored ("foreign", [f "foreign"], ""))
    end

  (* the executable alone: hello made, its headers read by readelf and
     llvm-readobj with neither a warning nor an error, the libraries it
     needs the system's alone (no librune, nothing of the checkout), the
     hardening the distributions' compilers give (runtime/register/README.md,
     Native executables; M16) and no word in the read-only parts for the
     loader to write, and run copied into an empty directory, with nothing
     beside it to load *)
  fun exeAlone () =
    let
      val dir = run ^ "/exe/@alone"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@alone: " ^ why ^ "\n")
      fun tool (name, cmd) =
        let val code = exec {cmd = cmd @ [exePath dir], dir = NONE, stdin = "", stdout = f (name ^ ".out"),
                             stderr = f (name ^ ".err"), timeout = 120}
        in
          (* both write their warnings and errors to the standard error *)
          if code <> 0 then fail (name ^ " exits " ^ Int.toString code ^ ": " ^ firstNonEmpty (f (name ^ ".err")))
          else if read (f (name ^ ".err")) <> "" then fail (name ^ " says: " ^ firstNonEmpty (f (name ^ ".err")))
          else ()
        end
      val alone = dir ^ "/alone"
    in
      case exeBuild ("examples/hello.sml", dir, fn e => e) of
        SOME why => fail why
      | NONE =>
          (tool ("readelf", ["readelf", "-a", "-W"]);
           tool ("llvm-readobj", ["llvm-readobj", "--all"]);
           List.app (fn l => if String.isSubstring "(NEEDED)" l andalso
                                (String.isSubstring "rune" l orelse String.isSubstring "/" l)
                             then fail ("needs " ^ l) else ())
                    (lines (read (f "readelf.out")));
           let
             val ls = lines (read (f "readelf.out"))
             (* a line with these words, spaces apart *)
             fun has ws = List.exists (fn l => let val ts = String.tokens Char.isSpace l
                                               in List.all (fn w => List.exists (fn t => t = w) ts) ws end) ls
             fun want (what, ws) = if has ws then () else fail ("is not " ^ what ^ " (" ^ String.concatWith " " ws ^ ")")
           in
             want ("position-independent", ["Type:", "DYN", "(Position-Independent", "Executable"]);
             want ("bound at load", ["(FLAGS)", "BIND_NOW"]);
             want ("marked so", ["(FLAGS_1)", "NOW", "PIE"]);
             want ("read-only once relocated", ["GNU_RELRO", "R"]);
             want ("without an executable stack", ["GNU_STACK", "RW"]);
             (* where every member of the runtime's archive says so: a static GMP's assembly does not *)
             if exec {cmd = ["readelf", "-n", "-W", "build/librunevm.a"], dir = NONE, stdin = "", stdout = f "archive.out",
                      stderr = f "archive.err", timeout = 120} <> 0 then fail "readelf of build/librunevm.a"
             else
               let
                 val all = lines (read (f "archive.out"))
                 fun count p = List.length (List.filter p all)
               in
                 if count (String.isPrefix "File: ") = count (String.isSubstring "SHSTK") then
                   want ("marked for the shadow stack", ["x86", "feature:", "SHSTK"])
                 else ()
               end;
             want ("given the search table of its frames", ["GNU_EH_FRAME"]);
             want ("given a build-id", ["NT_GNU_BUILD_ID"]);
             if has ["LOAD", "RWE"] orelse has ["(TEXTREL)"] then fail "has a segment writable and executable, or text relocations" else ();
             if List.exists (String.isSubstring "R_X86_64_COPY") ls then fail "copies a library's data" else ()
           end;
           mkdirs alone;
           ignore (exec {cmd = ["cp", exePath dir, alone ^ "/hello"], dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 60});
           let
             val code = execEnv (unsetEnv ["LD_LIBRARY_PATH", "RUNEVM_OPTIONS", "RUNEVM_NAME"])
                          {cmd = [alone ^ "/hello"], dir = SOME alone, stdin = "", stdout = f "stdout", stderr = f "stderr",
                           timeout = 60}
           in
             if code <> 0 then fail ("hello alone exits " ^ Int.toString code ^ ": " ^ firstNonEmpty (f "stderr"))
             else if read (f "stdout") <> "Hello, world!\n" then fail ("hello alone prints " ^ firstNonEmpty (f "stdout"))
             else if entries alone <> ["hello"] then fail "hello alone wrote beside itself"
             else ()
           end)
    end

  (* the link made in the compiler: rune --native -o PROG with no
     assembler, linker or C compiler to be had -- a PATH of a directory that
     holds sh and dirname, which the wrapper of bin/rune runs, and as, ld,
     cc, gcc, clang, collect2 and ld.bfd that mark that they ran and fail --
     makes the executable, which runs *)
  fun exeToolless () =
    let
      val dir = run ^ "/exe/@toolless"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@toolless: " ^ why ^ "\n")
      val bin = f "path"
      val () = mkdirs bin
      val marker = f "ran"
      val fake = "#!/bin/sh\necho \"$0\" >> " ^ quote marker ^ "\nexit 1\n"
      val () = List.app (fn t => (write (bin ^ "/" ^ t, fake);
                                  Posix.FileSys.chmod (bin ^ "/" ^ t, Posix.FileSys.S.flags [Posix.FileSys.S.irwxu])))
                        ["as", "ld", "cc", "gcc", "clang", "collect2", "ld.bfd", "ld.gold", "ld.lld", "c99", "x86_64-linux-gnu-gcc"]
      fun link t = case List.find (fn d => exists (d ^ "/" ^ t)) ["/bin", "/usr/bin"] of
                     SOME d => Posix.FileSys.symlink {old = d ^ "/" ^ t, new = bin ^ "/" ^ t}
                   | NONE => ()
      val () = List.app link ["sh", "dirname"]
      val code = execEnv (setEnv ("PATH", bin) o setEnv ("RUNEVM_INTINF", "sml"))
                   {cmd = [fromRoot "bin/rune", "--native", "examples/hello.sml", "-o", exePath dir], dir = NONE, stdin = "",
                    stdout = "", stderr = f "cerr.native", timeout = 0}
    in
      if code <> 0 then fail ("rune --native: " ^ firstNonEmpty (f "cerr.native"))
      else if exists marker then fail ("ran " ^ firstNonEmpty marker)
      else if exec {cmd = [exePath dir], dir = SOME dir, stdin = "", stdout = f "stdout", stderr = f "stderr", timeout = 60} <> 0
      then fail ("the executable fails: " ^ firstNonEmpty (f "stderr"))
      else if read (f "stdout") = "" then fail "the executable prints nothing"
      else ()
    end

  (* units loaded into an executable (Runtime.load, docs/units.md): the
     program tests/units/load.sml, in native code, links and runs the units
     of tests/units/across as it does on the VM *)
  fun exeLoad () =
    let
      val dir = run ^ "/exe/@load"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@load: " ^ why ^ "\n")
      fun make args = exec {cmd = ["bin/rune"] @ args, dir = NONE, stdin = "", stdout = "", stderr = f "cerr", timeout = 0} = 0
      val sources = List.map (fn s => "tests/units/across/" ^ s) (words "tests/units/across/files")
      fun go (way, cmd) = exec {cmd = cmd @ List.map fromRoot (lines (read (f "files/units"))), dir = SOME dir, stdin = "",
                                stdout = f (way ^ ".out"), stderr = f (way ^ ".err"), timeout = 120}
    in
      if not (make (["--units", "--cache-dir", f "cache", "--emit-units", f "files"] @ sources @ ["-o", f "across.rbc"])
              andalso make ["tests/units/load.sml", "-o", f "load.rbc"]
              andalso make ["--native", "tests/units/load.sml", "-o", f "load"]) then fail ("rune: " ^ firstNonEmpty (f "cerr"))
      else
        let val vm = go ("vm", [fromRoot "bin/runevm", f "load.rbc"]) val exe = go ("exe", [f "load"])
        in
          (* (the units end with an exception nothing handles, exit 1) *)
          if read (f "vm.out") = "" then fail ("the VM loads nothing: " ^ firstNonEmpty (f "vm.err"))
          else if exe <> vm then fail ("exits " ^ Int.toString exe ^ ": " ^ firstNonEmpty (f "exe.err"))
          else if not (same (f "vm.out", f "exe.out")) then fail ("prints differently: " ^ difference (f "vm.out", f "exe.out"))
          else if not (same (f "vm.err", f "exe.err")) then fail ("standard error differs: " ^ difference (f "vm.err", f "exe.err"))
          else ()
        end
    end

  (* The bytecode an executable carries, which the runtime trusts
     (load_program_mem, runtime/vm.h), and a file's, which it checks: what
     it reads of trusted code alone is what the check finds of the
     compiler's own (tests/lang's programs are held so by the way native of
     their suite, and an executable of each by exeOne). Of hello damaged in
     the executable, an operand of a function whose native code runs is
     not seen but by --check-bytecode, and what is no instruction is
     refused by both; and a unit damaged so is refused by an executable
     that loads it as by the VM, for units are never trusted. *)
  fun exeBytecode () =
    let
      val dir = run ^ "/exe/@bytecode"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@bytecode: " ^ why ^ "\n")
      fun make args = exec {cmd = ["bin/rune"] @ args, dir = NONE, stdin = "", stdout = "", stderr = f "cerr", timeout = 0} = 0
      fun go (way, options, cmd) =
        execEnv (setEnv ("RUNEVM_OPTIONS", options))
                {cmd = cmd, dir = SOME dir, stdin = "", stdout = f (way ^ ".out"), stderr = f (way ^ ".err"), timeout = 120}
      fun refused (way, options, cmd, why) =
        let val code = go (way, options, cmd)
        in
          if code = 0 then fail (way ^ ": not refused")
          else if not (String.isSubstring why (read (f (way ^ ".err")))) then
            fail (way ^ ": says " ^ firstNonEmpty (f (way ^ ".err")) ^ ", not " ^ why)
          else ()
        end
      fun runs (way, options, cmd, output) =
        let val code = go (way, options, cmd)
        in
          if code <> 0 orelse read (f (way ^ ".err")) <> "" then
            fail (way ^ ": exits " ^ Int.toString code ^ ": " ^ firstNonEmpty (f (way ^ ".err")))
          else if read (f (way ^ ".out")) <> output then fail (way ^ ": prints " ^ firstNonEmpty (f (way ^ ".out")))
          else ()
        end
      val sources = List.map (fn s => "tests/units/across/" ^ s) (words "tests/units/across/files")
      (* a copy of the executable with the bytes at an offset of its bytecode others *)
      fun damaged (name, at, new) =
        let
          val exe = read (f "hello") and rbc = read (f "hello.rbc")
          val (before', found) = Substring.position rbc (Substring.full exe)
        in
          if Substring.isEmpty found then (fail "the executable does not carry its bytecode as it is"; f "hello")
          else
            (write (f name, BytecodeFixture.patched (exe, Substring.size before' + at, new));
             Posix.FileSys.chmod (f name, Posix.FileSys.S.flags [Posix.FileSys.S.irwxu]);
             f name)
        end
      val check = "--check-bytecode"
      val vm = fromRoot "bin/runevm"
    in
      if go ("compiler", "", [vm, check, fromRoot "bin/rune.rbc", "--version"]) <> 0 then
        fail ("the compiler's bytecode: " ^ firstNonEmpty (f "compiler.err"))
      else if not (make ["examples/hello.sml", "-o", f "hello.rbc"] andalso make ["--native", "examples/hello.sml", "-o", f "hello"]
                   andalso make ["--native", "tests/units/load.sml", "-o", f "load"]
                   andalso make (["--units", "--no-cache", "--emit-units", f "files"] @ sources @ ["-o", f "across.rbc"]))
      then fail ("rune: " ^ firstNonEmpty (f "cerr"))
      else
        let
          val hello = "Hello, world!\n"
          val code = BytecodeFixture.codeAt (read (f "hello.rbc"))
          (* the first constant read into a register, by its disassembly: PC CONST REGISTER CONSTANT *)
          val _ = go ("disasm", "", [vm, "--disasm", "hello.rbc"])
          val const = List.find (fn ws => case ws of _ :: "CONST" :: _ => true | _ => false)
                                (List.map (String.tokens Char.isSpace) (lines (read (f "disasm.out"))))
          val pc = case const of SOME (n :: _) => valOf (Int.fromString n) | _ => (fail "hello reads no constant"; 0)
          val operand = damaged ("operand", code + pc + 1, BytecodeFixture.u32 1000000)
          val opcode = damaged ("opcode", code + pc, "\255")
          val unit = hd (lines (read (f "files/units")))
          val unit = if String.isPrefix "/" unit then unit else fromRoot unit
          val () = let val data = read unit
                   in write (f "damaged.rbu", BytecodeFixture.patched (data, BytecodeFixture.codeAt data, "\255")) end
        in
          runs ("hello", "", [f "hello"], hello);
          runs ("hello-checked", check, [f "hello"], hello);
          runs ("operand", "", [operand], hello);
          refused ("operand-checked", check, [operand], "bad operand for CONST at " ^ Int.toString pc);
          refused ("opcode", "", [opcode], "damaged bytecode at " ^ Int.toString pc);
          refused ("opcode-checked", check, [opcode], "invalid opcode 255 at " ^ Int.toString pc);
          refused ("unit", "", [f "load", f "damaged.rbu"], "Runtime.link: invalid opcode 255")
        end
    end

  (* --runtime: the runtime of another directory, a copy, makes the same
     executable, and names no file elsewhere but the dynamic loader, which
     an executable needs where it runs; where there is none, rune says so
     and leaves no file *)
  fun exeRuntime () =
    let
      val dir = run ^ "/exe/@runtime"
      val () = (rmTree dir; mkdirs (dir ^ "/copy"))
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@runtime: " ^ why ^ "\n")
      fun make (from, out) =
        exec {cmd = ["bin/rune", "--native"] @ from @ ["examples/hello.sml", "-o", f out], dir = NONE, stdin = "", stdout = "",
              stderr = f (out ^ ".err"), timeout = 0}
      fun copy x = exec {cmd = ["cp", "build/" ^ x, f "copy"], dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 60} = 0
    in
      if not (copy "librunevm.a" andalso copy "native-link.txt") then fail "no runtime to copy"
      else if List.exists (fn l => String.isSubstring "/" l andalso not (String.isPrefix "#" l)
                                   andalso l <> "interp /lib64/ld-linux-x86-64.so.2")
                          (lines (read (f "copy/native-link.txt")))
      then fail "the runtime's table names a file"
      else if make ([], "here") <> 0 then fail ("rune --native: " ^ firstNonEmpty (f "here.err"))
      else if make (["--runtime", f "copy"], "there") <> 0 then fail ("--runtime of a copy: " ^ firstNonEmpty (f "there.err"))
      else if not (same (f "here", f "there")) then fail "--runtime of a copy makes another executable"
      else if make (["--runtime", f "none"], "nowhere") = 0 then fail "--runtime of no directory made an executable"
      else if not (String.isSubstring "no runtime for native executables" (read (f "nowhere.err"))) then
        fail ("--runtime of no directory: " ^ firstNonEmpty (f "nowhere.err"))
      else if exists (f "nowhere") then fail "--runtime of no directory left a file"
      else ()
    end

  (* the compiler as a native executable compiles itself to the bytes the
     bytecode's build makes (bin/rune.rbc, make bootstrap) *)
  fun exeBootstrap ({suite, option, by, ...} : nativeFor) =
    let
      val dir = run ^ "/exe" ^ suite ^ "/@bootstrap"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL exe.@bootstrap: " ^ why ^ "\n")
    in
      if exec {cmd = ["bin/rune", option, "--build", "rune.build", "--whole", "--no-cache", "-o", f "rune"], dir = NONE,
               stdin = "", stdout = f "cerr.native", stderr = f "cerr.native", timeout = 0} <> 0
      then fail ("rune --native: " ^ firstNonEmpty (f "cerr.native"))
      else if execEnv (setEnv ("RUNEVM_OPTIONS", "--heap-size 67108864") o setEnv ("RUNEVM_INTINF", "sml") o setEnv ("RUNE_CACHE", ""))
                      {cmd = by @ [f "rune", "--lib", "bin/../lib", "--build", "rune.build", "--whole", "--no-cache", "-o", f "rune.rbc"],
                       dir = NONE, stdin = "", stdout = f "boot.err", stderr = f "boot.err", timeout = 0} <> 0
      then fail ("the native compiler did not compile itself: " ^ firstNonEmpty (f "boot.err"))
      else if same ("bin/rune.rbc", f "rune.rbc") then ()
      else fail "the native compiler makes other bytes than bin/rune.rbc"
    end

  (* the probe: one program, run as each of the others is, interpreted and
     at tier 2, prints what it is expected to, and the VM is one that can be
     run, so that runs that compare equal because nothing ran pass nothing
     (until performance M6 check-jit.sh took an absolute VM as relative, and
     its runs started nothing and compared equal) *)
  fun jitProbe () =
    let
      val probe = "tests/lang/basis.bool_ops"
      val dir = jitDir () ^ "/@probe"
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      val runnable = OS.FileSys.access (fromRoot (jitVm ()), [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false
    in
      if not runnable then say ("FAIL jit.@probe: " ^ jitVm () ^ " is no VM that can be run\n")
      else if exec {cmd = ["bin/rune", probe ^ ".sml", "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "",
                    stderr = f "cerr", timeout = 0} <> 0
      then say ("FAIL jit.@probe: " ^ probe ^ ".sml does not compile: " ^ firstNonEmpty (f "cerr") ^ "\n")
      else
        List.app (fn (mode, jit) =>
                    (ignore (exec {cmd = [jitVm ()] @ jit @ ["prog.rbc"], dir = SOME dir, stdin = "", stdout = f ("stdout." ^ mode),
                                   stderr = f ("stderr." ^ mode), timeout = 600});
                     if same (f ("stdout." ^ mode), probe ^ ".expected") then ()
                     else say ("FAIL jit.@probe: " ^ probe ^ ".sml does not print " ^ probe ^ ".expected with "
                               ^ String.concatWith " " jit ^ " under " ^ jitVm () ^ ": " ^ firstLine (f ("stderr." ^ mode)) ^ "\n")))
                 [("off", ["--jit=off"]), ("opt", ["--jit=all", "--jit-tier=2"])];
      (* what is no range of functions to its last character is refused *)
      List.app (fn only =>
                  if exec {cmd = [jitVm (), "--jit-only=" ^ only, "prog.rbc"], dir = SOME dir, stdin = "", stdout = f "stdout.only",
                           stderr = f "stderr.only", timeout = 60} = 2
                     andalso String.isSubstring "LO-HI, odd or even" (read (f "stderr.only")) then ()
                  else say ("FAIL jit.@probe: --jit-only=" ^ only ^ " is not refused\n"))
               ["1-2foo", "2-1", "1"]
    end

  (* the stress of invalidation invalidates: invalidated.sml, whose functions
     are all compiled at their first call, as the mode stress of jitModes has
     them, loses code while frames below return into it and handlers were
     made by it, by what --jit-stats says, and prints what it is to; and at
     tier 2, the heap and the frames checked at each collection (until the
     concurrent runtime's M6 that mode invalidated nothing in any program of
     tests/lang or tests/perf, and compared equal) *)
  fun jitStress () =
    let
      val program = "tests/register/invalidated"
      val dir = jitDir () ^ "/@stress"
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL jit.@stress: " ^ why ^ "\n")
      val (_, stress, _) = valOf (List.find (fn (mode, _, _) => mode = "stress") jitModes)
      (* the numbers of the line `code invalidated N times, for which S stacks, F frames and H handlers were walked` *)
      fun walked l =
        if String.isPrefix "runevm: jit: code invalidated " l then SOME (List.mapPartial Int.fromString (String.tokens Char.isSpace l))
        else NONE
      fun way (name, options) =
        (ignore (exec {cmd = [jitVm (), "--jit-stats"] @ options @ ["prog.rbc"], dir = SOME dir, stdin = "",
                       stdout = f ("stdout." ^ name), stderr = f ("stderr." ^ name), timeout = 600});
         if not (same (f ("stdout." ^ name), program ^ ".expected")) then
           fail (name ^ ": does not print " ^ program ^ ".expected: " ^ firstLine (f ("stderr." ^ name)))
         else
           case List.mapPartial walked (lines (read (f ("stderr." ^ name)))) of
             [[times, stacks, frames, handlers]] =>
               if times < 1000 then fail (name ^ ": code was invalidated only " ^ Int.toString times ^ " times")
               else if stacks <> times then
                 fail (name ^ ": " ^ Int.toString stacks ^ " stacks walked for " ^ Int.toString times ^ " invalidations, where there is one")
               else if frames <= times orelse handlers <= times then fail (name ^ ": too few frames or handlers were walked")
               else ()
           | _ => fail (name ^ ": --jit-stats says nothing of invalidations"))
    in
      if exec {cmd = ["bin/rune", program ^ ".sml", "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "", stderr = f "cerr",
               timeout = 0} <> 0
      then fail (program ^ ".sml does not compile: " ^ firstNonEmpty (f "cerr"))
      else List.app way [("stress", stress),
                         ("opt", ["--jit-calls=1", "--jit-work=1", "--jit-stress=5", "--gc-verify", "--nursery", "65536"])]
    end

  (* several workers' suspensions are done with in compiled code, and that from
     the program's first instruction, though it spawns nothing (runtime/runtime.c,
     view_make): captured.sml, whose suspensions captured a list and are
     of the old space when they are forced, with a nursery as small as this, takes none under evaluation in C and
     updates none there, by what --jit-stats says, but where the log has no room
     for what one captured, which is so once in 256 pointers. A program for which
     C did it all would print the same. *)
  fun jitSuspensions () =
    let
      val program = "tests/thunks/captured"
      val dir = jitDir () ^ "/@suspensions"
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL jit.@suspensions: " ^ why ^ "\n")
      (* the numbers of the line `N times code took a suspension under evaluation or updated it, C of them in C` *)
      fun counts l =
        if String.isPrefix "runevm: jit: " l andalso String.isSubstring " times code took a suspension " l
        then SOME (List.mapPartial Int.fromString (String.tokens Char.isSpace l))
        else NONE
      fun way (name, options) =
        (ignore (exec {cmd = [jitVm (), "--jit-stats", "--workers=2"] @ options @ ["prog.rbc", "200", "3"], dir = SOME dir, stdin = "",
                       stdout = f ("stdout." ^ name), stderr = f ("stderr." ^ name), timeout = 600});
         if read (f ("stdout." ^ name)) <> "captured 310500\n" then
           fail (name ^ ": prints " ^ firstLine (f ("stdout." ^ name)) ^ ": " ^ firstLine (f ("stderr." ^ name)))
         else
           case List.mapPartial counts (lines (read (f ("stderr." ^ name)))) of
             [[all, inC]] =>
               if all <> 1200 then fail (name ^ ": code took or updated suspensions " ^ Int.toString all ^ " times, not twice for each of 600")
               else if inC > 12 then fail (name ^ ": " ^ Int.toString inC ^ " of " ^ Int.toString all ^ " times in C")
               else ()
           | _ => fail (name ^ ": --jit-stats says nothing of suspensions"))
    in
      if exec {cmd = ["bin/rune", "--allow-prim", program ^ ".sml", "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "",
               stderr = f "cerr", timeout = 0} <> 0
      then fail (program ^ ".sml does not compile: " ^ firstNonEmpty (f "cerr"))
      else List.app (fn (name, tier) => way (name, ["--jit=all", tier, "--heap-size", "65536", "--nursery", "16384"]))
                    [("tier1", "--jit-tier=1"), ("tier2", "--jit-tier=2")]
    end

  (* the memory of the code (README.md, The region): code-memory.sml, which
     forks and goes on compiling on both sides of the fork, prints the same
     however that memory is made, and --jit-stats says how it was: mapped
     twice, with no page's protection changed since; once, with a change
     before each write and after it; or not at all, with nothing compiled.
     --jit-region makes what a system leaves that refuses the first, or
     every executable page. *)
  fun jitRegion () =
    let
      val program = "tests/register/code-memory"
      val dir = jitDir () ^ "/@region"
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      fun fail why = say ("FAIL jit.@region: " ^ why ^ "\n")
      fun way (name, options, said, compiles) =
        let
          val status = exec {cmd = [jitVm (), "--jit-stats"] @ options @ ["prog.rbc"], dir = SOME dir, stdin = "",
                             stdout = f ("stdout." ^ name), stderr = f ("stderr." ^ name), timeout = 600}
          val stats = read (f ("stderr." ^ name))
        in
          if status <> 0 then fail (name ^ ": exits with " ^ Int.toString status ^ ": " ^ firstLine (f ("stderr." ^ name)))
          else if not (same (f ("stdout." ^ name), program ^ ".expected")) then
            fail (name ^ ": does not print " ^ program ^ ".expected: " ^ difference (program ^ ".expected", f ("stdout." ^ name)))
          else if not (List.all (fn s => String.isSubstring s stats) said) then
            fail (name ^ ": --jit-stats does not say " ^ String.concatWith " ... " said)
          else if compiles = String.isSubstring "jit: 0 of " stats then
            fail (name ^ (if compiles then ": nothing was compiled" else ": something was compiled"))
          else ()
        end
      val twice = ["the code's memory is mapped twice", "; 0 changes of a page's protection"]
    in
      if exec {cmd = ["bin/rune", program ^ ".sml", "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "", stderr = f "cerr",
               timeout = 0} <> 0
      then fail (program ^ ".sml does not compile: " ^ firstNonEmpty (f "cerr"))
      else
        List.app way
          [("default", [], twice, true),
           ("baseline", ["--jit=baseline", "--jit-calls=1", "--jit-work=1"], twice, true),
           ("opt", ["--jit=all", "--jit-tier=2"], twice, true),
           ("once", ["--jit-region=once"], ["the code's memory is mapped once"], true),
           ("none", ["--jit-region=none"], ["no memory for code"], false)]
    end

  (* A register program in the independent fixture assembler's text. *)
  fun assemble (rasm, rbc) =
    ((write (rbc, BytecodeFixture.assemble {opdefs = "runtime/register/regs.def", primdefs = "runtime/prims.def", listing = rasm}); true)
     handle BytecodeFixture.Bad message => (say ("FAIL assembler: " ^ message ^ "\n"); false))

  fun jitEveryOpcode () =
    let
      val dir = jitDir () ^ "/every-opcode"
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      val modes = List.filter (fn (m, _, _) => List.exists (fn x => x = m) ["off", "all", "odd", "stress", "opt", "deopt"]) jitModes
    in
      if not (assemble ("tests/register/every-opcode.rasm", f "prog.rbc")) then say "FAIL jit.every-opcode: does not assemble\n"
      else
        (ignore (exec {cmd = [jitVm (), "--disasm", f "prog.rbc"], dir = NONE, stdin = "", stdout = f "disasm", stderr = "",
                       timeout = 0});
         List.app (fn (mode, jit, _) =>
                     append (f ("stderr." ^ mode),
                             "exit " ^ Int.toString (exec {cmd = [jitVm (), "--count"] @ jit @ [f "prog.rbc"], dir = NONE,
                                                           stdin = "", stdout = f ("stdout." ^ mode),
                                                           stderr = f ("stderr." ^ mode), timeout = 0}) ^ "\n"))
                  modes;
         case List.find (fn (mode, _, _) => mode <> "off" andalso not (same (f "stdout.off", f ("stdout." ^ mode))
                                                                      andalso same (f "stderr.off", f ("stderr." ^ mode)))) modes of
           SOME (mode, _, _) => say ("FAIL jit.every-opcode: differs with " ^ mode ^ "\n")
         | NONE => if List.exists (fn l => String.isPrefix "exit 0" l) (lines (read (f "stderr.off"))) then ()
                   else say "FAIL jit.every-opcode: does not exit with 0\n")
    end

  fun jitFatal which =
    let
      val dir = jitDir () ^ "/fatal-" ^ which
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      val modes = [("off", ["--jit=off"]), ("all", ["--jit=all"]), ("opt", ["--jit=all", "--jit-tier=2"])]
    in
      if not (assemble ("tests/register/fatal-" ^ which ^ ".rasm", f "prog.rbc")) then say ("FAIL jit.fatal-" ^ which ^ ": does not assemble\n")
      else
        (List.app (fn (mode, jit) =>
                     append (f ("stderr." ^ mode),
                             "exit " ^ Int.toString (exec {cmd = [jitVm (), "--checked"] @ jit @ [f "prog.rbc"], dir = NONE,
                                                           stdin = "", stdout = f ("stdout." ^ mode),
                                                           stderr = f ("stderr." ^ mode), timeout = 0}) ^ "\n"))
                  modes;
         if not (String.isSubstring "fatal error at pc" (read (f "stderr.off"))) then
           say ("FAIL jit.fatal-" ^ which ^ ": the interpreter does not stop with a fatal error\n")
         else ();
         List.app (fn (mode, _) =>
                     if mode = "off" orelse (same (f "stdout.off", f ("stdout." ^ mode)) andalso same (f "stderr.off", f ("stderr." ^ mode)))
                     then ()
                     else say ("FAIL jit.fatal-" ^ which ^ ": differs with " ^ mode ^ ": " ^ difference (f "stderr.off", f ("stderr." ^ mode)) ^ "\n"))
                  modes)
    end

  (* a program of tests/register in every mode, with a collection at every
     allocation too: what it does interpreted and, where that is written
     down, what is expected. A register program that no compiler makes, but
     that the VM takes (made-*.rasm), or one of SML *)
  fun jitWays name =
    let
      val dir = jitDir () ^ "/@" ^ name
      val () = mkdirs dir
      fun f x = dir ^ "/" ^ x
      val program = "tests/register/" ^ name
      fun fail why = say ("FAIL jit.@" ^ name ^ ": " ^ why ^ "\n")
      val modes = List.concat (List.map (fn (mode, jit) => [(mode, jit), (mode ^ "-gc", jit @ ["--gc-stress", "1"])])
                    [("off", ["--jit=off"]), ("all", ["--jit=all"]), ("opt", ["--jit=all", "--jit-tier=2"]),
                     ("deopt", ["--jit=all", "--jit-tier=2", "--deopt-stress=1"]),
                     ("deopt4", ["--jit=all", "--jit-tier=2", "--deopt-stress=4"])])
      fun one (mode, jit) =
        append (f ("stdout." ^ mode),
                "exit " ^ Int.toString (exec {cmd = [jitVm ()] @ jit @ [f "prog.rbc"], dir = NONE, stdin = "", stdout = f ("stdout." ^ mode),
                                              stderr = f ("stderr." ^ mode), timeout = 60}) ^ "\n")
      fun held (what, wanted) (mode, _) =
        if same (wanted, f ("stdout." ^ mode)) then ()
        else fail (mode ^ " differs from " ^ what ^ ": " ^ difference (wanted, f ("stdout." ^ mode)) ^ " " ^ firstLine (f ("stderr." ^ mode)))
      val made = if exists (program ^ ".rasm") then assemble (program ^ ".rasm", f "prog.rbc")
                 else exec {cmd = ["bin/rune", program ^ ".sml", "-o", f "prog.rbc"], dir = NONE, stdin = "", stdout = "", stderr = f "cerr",
                            timeout = 0} = 0
    in
      if not made then fail "there is no program of it"
      else
        (List.app one modes;
         if exists (program ^ ".expected") then List.app (held ("what is expected", program ^ ".expected")) modes
         else List.app (held ("the interpreter", f "stdout.off")) modes)
    end

  (* every instruction of the register set occurs in some program, so that
     every emitter runs: the disassemblies of this run's jit-one jobs and of
     every-opcode's *)
  fun jitEveryInstruction () =
    let
      val ops = List.mapPartial (fn l => if String.isPrefix "#" l then NONE
                                         else case String.tokens Char.isSpace l of x :: _ => SOME x | [] => NONE)
                                (lines (read "runtime/register/regs.def"))
      (* the instruction of a line `  N  OP ...` *)
      fun opOf l =
        let
          val s = Substring.dropl (fn c => c = #" ") (Substring.full l)
          val s = Substring.dropl Char.isDigit s
        in
          if Substring.isPrefix "  " s
          then SOME (Substring.string (Substring.takel (fn c => Char.isAlphaNum c orelse c = #"_") (Substring.triml 2 s)))
          else NONE
        end
      val seen = List.concat (List.map (fn d => List.mapPartial opOf (lines (read (jitDir () ^ "/" ^ d ^ "/disasm"))))
                                       (entries (jitDir ())))
      val missing = List.filter (fn x => not (List.exists (fn y => y = x) seen)) ops
    in
      if null missing then ()
      else say ("FAIL jit.every-instruction: no program of tests/lang or tests/perf has " ^ String.concatWith " " missing ^ "\n")
    end

  (* the compiler as register bytecode compiling itself in a mode: each in a
     directory of a name of one length, with the same arguments, since
     they reach its counts, and with no store (RUNE_CACHE empty): the
     checkout's .rune holds the records of the libraries' indexes, which one
     mode writes and another, running beside it, reads, so that a mode's
     count turned on when it ran (the nightly of 2026-11-07, the slow
     interpreter under qemu 10 instructions off). The two that go back to the
     interpreter most have the code's memory mapped once (JitRegion), so that
     a program of this size runs that way too; and memory mapped twice is
     shared, for which qemu runs every program as one of several threads,
     each operand that the interpreter reads by a call: of the two that take
     longest a third more, and a quarter *)
  val bootModes =
    [("1", "off", ["--jit=off"]), ("2", "all", ["--jit=all"]),
     ("3", "odd", ["--jit=all", "--jit-only=odd", "--jit-region=once"]),
     ("4", "baseline", ["--jit=baseline"]), ("5", "opt", ["--jit=all", "--jit-tier=2"]),
     ("6", "deopt", ["--jit=all", "--jit-tier=2", "--deopt-stress=7", "--jit-region=once"])]

  fun jitBootCompile () =
    let val out = jitDir () ^ "-boot"
    in
      mkdirs out;
      if exec {cmd = ["bin/rune", "-o", out ^ "/rune.rbc"] @ bootSrcs (), dir = NONE, stdin = "", stdout = out ^ "/cerr",
               stderr = out ^ "/cerr", timeout = 0} = 0 then ()
      else say ("FAIL jit.bootstrap: does not compile: " ^ firstLine (out ^ "/cerr") ^ "\n")
    end

  fun jitBootMode mode =
    case List.find (fn (_, m, _) => m = mode) bootModes of
      NONE => say ("FAIL jit.bootstrap: no mode " ^ mode ^ "\n")
    | SOME (d, _, jit) =>
        let
          val dir = jitDir () ^ "-boot/" ^ d
          val () = mkdirs dir
          val code = execEnv (setEnv ("RUNE_CACHE", "") o setEnv ("RUNEVM_INTINF", "sml"))
                       {cmd = [jitVm (), "--count"] @ jit @ ["--heap-size", "67108864", jitDir () ^ "-boot/rune.rbc", "--lib",
                                                             root ^ "/lib", "-o", "compiled.rbc"] @ List.map fromRoot (bootSrcs ()),
                        dir = SOME dir, stdin = "", stdout = "", stderr = dir ^ "/stderr", timeout = 0}
        in append (dir ^ "/stderr", "exit " ^ Int.toString code ^ "\n") end

  (* each mode's bytes and counts against a reference's: the interpreter's
     (off), or where make check runs only some modes, the first of them *)
  fun jitBootCompare (reference, modes) =
    let
      fun f (d, x) = jitDir () ^ "-boot/" ^ d ^ "/" ^ x
      fun dir mode = case List.find (fn (_, m, _) => m = mode) bootModes of SOME (d, _, _) => SOME d | NONE => NONE
      val against = if reference = "off" then "" else " (against " ^ reference ^ ")"
    in
      case dir reference of
        NONE => say ("FAIL jit.bootstrap: no mode " ^ reference ^ "\n")
      | SOME r =>
          List.app (fn mode =>
                      case dir mode of
                        NONE => say ("FAIL jit.bootstrap: no mode " ^ mode ^ "\n")
                      | SOME d =>
                          if not (same (f (r, "compiled.rbc"), f (d, "compiled.rbc"))) then
                            say ("FAIL jit.bootstrap: the compiler makes other bytes with --jit=" ^ mode ^ against ^ "\n")
                          else if not (same (f (r, "stderr"), f (d, "stderr"))) then
                            say ("FAIL jit.bootstrap: counts or errs differently with " ^ mode ^ against ^ ": "
                                 ^ difference (f (r, "stderr"), f (d, "stderr")) ^ "\n")
                          else ())
                   modes
    end

  (* ---- units *)
  (* the programs whose units are not loaded: their traces and images name
     the program, and loading has no arguments *)
  val noLoad = ["tests/lang/rt.trace_frames", "tests/lang/rt.trace_inlined", "tests/lang/rt.save_restore_cross",
                "tests/lang/mod.functor.functions_trace"]

  fun unitsSetup (variant, rune) =
    let val out = run ^ "/" ^ variant
    in
      rmTree (out ^ "/cache"); mkdirs out;
      if exec {cmd = [rune, "tests/units/load.sml", "-o", out ^ "/load.rbc"], dir = NONE, stdin = "", stdout = out ^ "/load.cerr",
               stderr = out ^ "/load.cerr", timeout = 0} = 0 then ()
      else say "FAIL units: tests/units/load.sml does not compile\n"
    end

  (* with withRuns false, the compiles and their comparisons alone, under
     a label of their own (NAME@compiles), so that the two run at once *)
  fun unitsOne (variant, rune, vm, src, withRuns) =
    let
      val b = base src and n = name src
      val label = if withRuns then n else n ^ "@compiles"
      val out = run ^ "/" ^ variant
      fun f x = out ^ "/" ^ label ^ "." ^ x
      (* its .cargs for the compiler, after the level, as levels gives them *)
      val cargs = sib (b, ".cargs")
      fun c (k, flags) = exec {cmd = [rune] @ flags @ cargs @ ["--lint", src, "-o", f (k ^ ".rbc")], dir = NONE, stdin = "",
                               stdout = "", stderr = f (k ^ ".cerr"), timeout = 0} = 0
      fun failed (flags, k) = (say ("FAIL units." ^ n ^ ": " ^ String.concatWith " " flags ^ ": " ^ firstLine (f (k ^ ".cerr")) ^ "\n"); false)
      val cache = out ^ "/cache"
      val builds =
        [("units.O0", ["--units", "-O0", "--no-cache"]),
         ("units.O1", ["--units", "-O1", "--no-cache", "--emit-units", out ^ "/" ^ label ^ ".files"]),
         ("units.O2", ["--units", "-O2", "--cache-dir", cache]),
         ("cached.O1", ["--units", "-O1", "--cache-dir", cache, "--explain-rebuild"]),
         ("warm.O1", ["--units", "-O1", "--cache-dir", cache, "--explain-rebuild"])]
      fun all [] = true
        | all ((k, flags) :: rest) =
            ((if k = "units.O1" then rmTree (out ^ "/" ^ label ^ ".files") else ()); if c (k, flags) then all rest else failed (flags, k))
      fun compiledAgain k = List.exists (fn l => String.isPrefix "rune: compiled" l) (lines (read (f (k ^ ".cerr"))))
      fun runs () =
        let
          val dir = run ^ "/" ^ variant ^ "-run/" ^ n
          val () = scratch dir
          fun go k = write (f (k ^ ".code"),
                            Int.toString (exec {cmd = [vm, "--checked"] @ sib (b, ".vmargs") @ [f (k ^ ".rbc")] @ sib (b, ".args"),
                                                dir = SOME dir, stdin = stdinOf b, stdout = f (k ^ ".out"), stderr = f (k ^ ".err"),
                                                timeout = 0}) ^ "\n")
        in List.app go ["whole", "units.O0", "units.O1", "units.O2"]; dir end
    in
      (* a program that does not compile whole is tests/errors' *)
      if not (c ("whole", [])) then ()
      else if not (all builds) then ()
      else if not (same (f "units.O1.rbc", f "cached.O1.rbc")) then say ("FAIL units." ^ n ^ ": built through the cache, it differs\n")
      else if not (same (f "units.O1.rbc", f "warm.O1.rbc")) then say ("FAIL units." ^ n ^ ": built from the cache, it differs\n")
      else if compiledAgain "warm.O1" then say ("FAIL units." ^ n ^ ": built from the cache, it compiled a unit again\n")
      else if not (c ("mid.cold", ["--units", "--whole", "--cache-dir", cache, "--explain-rebuild"])) then
        ignore (failed (["--units", "--whole"], "mid.cold"))
      else if not (same (f "whole.rbc", f "mid.cold.rbc")) then say ("FAIL units." ^ n ^ ": whole of its units' Mid, it differs\n")
      else if not (c ("mid.warm", ["--units", "--whole", "--cache-dir", cache, "--explain-rebuild"])) then
        ignore (failed (["--units", "--whole"], "mid.warm"))
      else if compiledAgain "mid.warm" then say ("FAIL units." ^ n ^ ": whole from the cache, it compiled a unit again\n")
      else if exec {cmd = [rune, "-o", f "relinked.rbc"] @ words (out ^ "/" ^ label ^ ".files/units"), dir = NONE, stdin = "",
                    stdout = "", stderr = f "relinked.cerr", timeout = 0} <> 0 then
        say ("FAIL units." ^ n ^ ": its unit files do not link: " ^ firstLine (f "relinked.cerr") ^ "\n")
      else if not (same (f "relinked.rbc", f "units.O1.rbc")) then say ("FAIL units." ^ n ^ ": its unit files linked, it differs\n")
      else if not withRuns then ()
      else
        let
          val dir = runs ()
          val bad = List.find (fn (k, p) => not (same (f ("whole" ^ p), f (k ^ p))))
                              (List.concat (List.map (fn k => List.map (fn p => (k, p)) [".out", ".err", ".code"])
                                                     ["units.O0", "units.O1", "units.O2"]))
        in
          case bad of
            SOME (k, p) => say ("FAIL units." ^ n ^ ": whole and " ^ k ^ " differ (" ^ String.extract (p, 1, NONE) ^ ": "
                                ^ difference (f ("whole" ^ p), f (k ^ p)) ^ ")\n")
          | NONE =>
              if List.exists (fn x => x = b) noLoad orelse exists (b ^ ".args") orelse exists (b ^ ".vmargs") then ()
              else
                (write (f "loaded.code",
                        Int.toString (exec {cmd = [vm, "--checked", out ^ "/load.rbc"] @ words (out ^ "/" ^ label ^ ".files/units"),
                                            dir = SOME dir, stdin = stdinOf b, stdout = f "loaded.out", stderr = f "loaded.err",
                                            timeout = 0}) ^ "\n");
                 if same (f "loaded.out", f "units.O1.out") andalso same (f "loaded.code", f "units.O1.code") then ()
                 else say ("FAIL units." ^ n ^ ": its units loaded differ: " ^ difference (f "units.O1.out", f "loaded.out") ^ "\n"))
        end
    end

  (* ---- positions *)
  fun positionsOne src =
    let
      val n = name src
      val out = run ^ "/positions"
      val () = mkdirs (OS.Path.dir(out ^ "/" ^ n ^ ".rbc"))
    in
      (* a program that does not compile is tests/errors' *)
      if exec {cmd = ["bin/rune-stack", "--lib", "lib"] @ sourceArguments src @ ["-o", out ^ "/" ^ n ^ ".rbc"], dir = NONE,
               stdin = "", stdout = out ^ "/" ^ n ^ ".log", stderr = out ^ "/" ^ n ^ ".log", timeout = 0} <> 0 then
        (case ExampleProjects.find src of NONE=>() | SOME _=>say("FAIL " ^ n ^ ": example project did not compile\n"))
      else
        let
          val dis = out ^ "/" ^ n ^ ".disasm"
          val disassembled = exec {cmd = ["bin/runevm-stack", "--disasm", out ^ "/" ^ n ^ ".rbc"], dir = NONE, stdin = "", stdout = dis,
                                   stderr = "", timeout = 0}
          val ()=if disassembled=0 andalso size(read dis)>0 then () else say("FAIL " ^ n ^ ": no disassembly for position checks\n")
          (* the position of a line `...\t; FILE:LINE:COL` *)
          fun pos l =
            case List.rev (String.fields (fn c => c = #"\t") l) of
              last :: _ :: _ => if String.isPrefix "; " last then SOME (String.extract (last, 2, NONE)) else NONE
            | _ => NONE
          val ps = List.mapPartial (fn p => case String.fields (fn c => c = #":") p of
                                              file :: line :: _ => SOME (file, getOpt (Int.fromString line, 0))
                                            | _ => NONE)
                                   (List.mapPartial pos (lines (read dis)))
          val files = List.foldl (fn ((file, _), acc) => if List.exists (fn x => x = file) acc then acc else acc @ [file]) [] ps
        in
          List.app (fn file =>
                      let
                        val ls = List.map #2 (List.filter (fn (x, _) => x = file) ps)
                        val top = List.foldl Int.max 0 ls
                      in
                        if not (exists file) orelse isDir file then say ("FAIL " ^ n ^ ": a position names " ^ file ^ ", which is not a file\n")
                        else if List.exists (fn x => x < 1) ls then say ("FAIL " ^ n ^ ": a position in " ^ file ^ " is before its first line\n")
                        else if top > length (String.fields (fn c => c = #"\n") (read file)) - 1 then
                          say ("FAIL " ^ n ^ ": " ^ file ^ " has no line " ^ Int.toString top ^ "\n")
                        else ()
                      end)
                   files
        end
    end

  (* Where functions begin: in tests/compiler/places.sml, each on a line of
     its own, every copy of one that the passes make -- those of each pass
     alone with what shows it, for both targets -- begins on that line, and
     none of the library's functions on a line of the program. With each
     list of passes, how many functions of a name it makes at least. *)
  fun positionsFunctions () =
    let
      val src = "tests/compiler/places.sml"
      val out = run ^ "/positions"
      val () = mkdirs out
      val text = Vector.fromList (String.fields (fn c => c = #"\n") (read src))
      fun declares name l =
        if name = "fn" then String.isSubstring "fn (" l
        else List.exists (fn word => String.isSubstring (word ^ " " ^ name ^ " ") l) ["fun", "functor"]
      fun one (way, flags, wanted) (rune, vm) =
        let
          val f = out ^ "/places-" ^ way ^ "-" ^ OS.Path.file vm
          fun failed what = say ("FAIL places (" ^ String.concatWith " " (rune :: flags) ^ "): " ^ what ^ "\n")
          fun sh (cmd, stdout) = exec {cmd = cmd, dir = NONE, stdin = "", stdout = stdout, stderr = f ^ ".err", timeout = 300} = 0
          (* each function's name and the line its first instruction is of, where it is the program's *)
          fun begins (l, (name, found)) =
            if String.isPrefix "function " l then
              case String.tokens (fn c => c = #" ") l of
                _ :: _ :: rest => (SOME (String.concatWith " " (List.take (rest, List.length rest - 2))), found)
              | _ => (NONE, found)
            else
              case name of
                SOME name =>
                  (NONE, (name, case String.fields (fn c => c = #":") l of
                                  [file, line, _] => if String.isSuffix src file then Int.fromString line else NONE
                                | _ => NONE) :: found)
              | NONE => (NONE, found)
        in
          if not (sh ([rune] @ flags @ [src, "-o", f ^ ".rbc"], f ^ ".log") andalso sh ([vm, "--disasm", f ^ ".rbc"], f ^ ".disasm"))
          then failed (firstLine (f ^ ".err"))
          else
            let
              val functions =
                List.mapPartial (fn (name, line) =>
                                   if String.isPrefix "<" name then NONE   (* the top level, the runtime's *)
                                   else SOME (List.last (String.tokens (fn c => c = #" " orelse c = #".") name), line))
                                (#2 (List.foldl begins (NONE, []) (lines (read (f ^ ".disasm")))))
            in
              List.app (fn (name, line) =>
                          case (name <> "fn" andalso Vector.exists (declares name) text, line) of
                            (true, NONE) => failed (name ^ " begins on no line of the program")
                          | (false, NONE) => ()
                          | (_, SOME k) => if declares name (Vector.sub (text, k - 1)) then ()
                                           else failed (name ^ " begins on line " ^ Int.toString k)) functions;
              List.app (fn (name, n) =>
                          let val got = List.length (List.filter (fn (x, _) => x = name) functions)
                          in if got >= n then () else failed (Int.toString got ^ " functions " ^ name ^ ", not " ^ Int.toString n) end)
                       wanted
            end
        end
    in
      List.app (fn way => List.app (one way) [("bin/rune", "bin/runevm"), ("bin/rune-stack", "bin/runevm-stack")])
        [("O0", ["-O0"], [("fold", 3)]),
         ("workers", ["--passes=shake,workers"], [("fold", 1), ("pair", 1), ("twice", 2)]),
         ("lift", ["--passes=shake,lift,workers"], [("inner", 1), ("outer", 1)]),
         ("mono", ["--passes=shake,mono,workers"], [("fold", 3), ("same", 3)]),
         ("expand", ["--passes=expand,workers"], [("twice", 4)]),
         ("refs", ["--passes=shake,lift,workers,simplify,refs"], [("count", 2)]),
         ("specialise", ["--passes=shake,workers,simplify,specialise"], [("fold", 3)]),
         ("fspec", ["--passes=shake,lift,workers,simplify,inline,specialise,fspec,once"], [("fold", 2)]),
         ("O1", ["-O1"], [("fold", 1)]), ("O2", ["-O2"], [("fold", 1)])]
    end

  (* ---- cross: every host's build makes the same bytes, of the hosts that
     must build Rune (docs/building.md) *)
  val hostBuilds = ["mlton", "polyml"]
  fun builds tool = hostBuilds @ (if exists ("bin/" ^ tool ^ "-boot") then ["boot"] else [])

  (* A host's build that may fail a check now and then, where the fault is
     the host's and Rune's sources are not changed for one host
     (docs/building.md): tests/cross/deviations.txt, in the form of
     tests/lib/deviations.txt -- HOST | CHECK | HOST-FLAKY | reason, HOST a
     build of hostBuilds (or boot) and CHECK the name of a check of
     cross/*, each a glob. A build with a line may fail the check, which
     then says so on a line that is not a FAIL; where it succeeds its bytes
     are compared as any build's. *)
  val crossDeviationsFile = "tests/cross/deviations.txt"
  fun crossFlaky (ls : Expectations.line list, c, n) =
    List.find (fn l => #category l = "HOST-FLAKY") (List.filter (fn l => isSome (Expectations.find ([l], {way = c, path = n, label = NONE}))) ls)

  (* What a check says of its builds' results: each build, whether it
     compiled, and whether its bytes are the reference's -- the mlton
     build's, or the first build's that compiled where mlton's did not --
     with the deviations; the lines it prints, FAIL ones for what fails.
     mayFail: a program that every build refuses is refused alike, by the
     reference's message (refusedAlike) *)
  fun crossVerdict {n, results : (string * bool) list, sameBytes : string -> bool, refusedAlike : string -> bool,
                    why : string -> string, mayFail, deviations} : string list =
    let
      val failed = List.filter (not o #2) results
      fun tolerated (c, _) = isSome (crossFlaky (deviations, c, n))
      val (flaky, hard) = List.partition tolerated failed
      fun flakyLine (c, _) =
        case crossFlaky (deviations, c, n) of
          SOME l => "HOST-FLAKY " ^ n ^ ": rune-" ^ c ^ " failed (" ^ why c ^ "), which " ^ #file l ^ ":"
                    ^ Int.toString (#number l) ^ " tolerates"
        | NONE => ""
    in
      if mayFail andalso not (null failed) andalso length failed = length results then
        List.mapPartial (fn (c, _) => if refusedAlike c then NONE
                                      else SOME ("FAIL " ^ n ^ ": the mlton and " ^ c ^ " builds reject the program differently"))
                        hard
      else if not (null hard) then List.map (fn (c, _) => "FAIL " ^ n ^ ": rune-" ^ c ^ " failed: " ^ why c) hard @ List.map flakyLine flaky
      else
        List.map flakyLine flaky
        @ List.mapPartial (fn (c, ok) => if ok andalso not (sameBytes c)
                                         then SOME ("FAIL " ^ n ^ ": bytecode differs between the mlton and " ^ c ^ " builds") else NONE)
                          results
    end

  (* check NAME ARGS: compiled by every build; when MAY_FAIL, a program that
     every build refuses is refused alike *)
  fun crossCheck (n, target, args, mayFail) =
    let
      val out = run ^ "/cross"
      val () = mkdirs (OS.Path.dir(out ^ "/" ^ n ^ ".rbc"))
      fun f (c, ext) = out ^ "/" ^ n ^ "." ^ c ^ ext
      (* a compile in units (a build file's) but by smlnj32, whose Word64 is
         wrong and so its hash (Pickle.hash, D11 of
         docs/plans/functors-units.md): a program that keeps its units'
         identities carries them, which smlnj32 works out otherwise, as
         rune-units below *)
      val inUnits = List.exists (fn a => a = "--build" orelse a = "--units") args
      val results = List.map (fn c => (c, exec {cmd = ["bin/rune-" ^ c] @ target @ args @ ["-o", f (c, ".rbc")], dir = NONE,
                                                stdin = "", stdout = "", stderr = f (c, ".err"), timeout = 0} = 0))
                             (List.filter (fn c => not inUnits orelse c <> "smlnj32") (builds "rune"))
      (* the reference: mlton's, or the first build's that compiled *)
      val reference = case List.find (fn (c, ok) => ok andalso c = "mlton") results of
                        SOME (c, _) => c
                      | NONE => (case List.find #2 results of SOME (c, _) => c | NONE => "mlton")
      fun why c = case firstLine (f (c, ".err")) of "" => "it says nothing (is bin/rune-" ^ c ^ " there?)" | l => l
      val said = crossVerdict {n = n, results = results, sameBytes = fn c => same (f (reference, ".rbc"), f (c, ".rbc")),
                               refusedAlike = fn c => same (f ("mlton", ".err"), f (c, ".err")), why = why, mayFail = mayFail,
                               deviations = Expectations.read crossDeviationsFile}
    in
      List.app (fn l => say (l ^ "\n")) said
    end

  (* The checks of cross/* by name, and the deviations' lines that name no
     build or no check, or are of another category: what is wrong with the
     file, which fails `expectations/cross-deviations` *)
  fun crossCheckNames () =
    ["rune", "rune-stack", "rune-units", "runedoc", "runedoc-stack", "basis-all",
     "virtual-table-list", "virtual-table-tree", "virtual-table-dynamic", "virtual-table-plugin", "virtual-libraries"]
    @ List.map name (glob ("tests/lang", ".sml") @ ExampleProjects.programs ())
    @ List.map (fn t => "basis-" ^ t) (List.filter (fn t => t <> "harness" andalso t <> "finish") (List.map basename (glob ("tests/basis", ".sml"))))
  fun crossDeviationErrors (ls : Expectations.line list, hosts : string list, checks : string list) : string list =
    List.mapPartial (fn l =>
                       if #category l <> "HOST-FLAKY" then SOME (Expectations.describe l ^ ": only HOST-FLAKY is a deviation of check-cross")
                       else if not (List.exists (fn h => Expectations.glob (#way l, h)) hosts) then
                         SOME (Expectations.describe l ^ ": no build " ^ #way l ^ " (" ^ String.concatWith ", " hosts ^ ")")
                       else if not (List.exists (fn c => Expectations.glob (#path l, c)) checks) then
                         SOME (Expectations.describe l ^ ": no check " ^ #path l ^ " of cross/*")
                       else if isSome (#label l) then SOME (Expectations.describe l ^ ": a check of cross/* has no labels")
                       else NONE)
                    ls

  fun crossOne x =
    case x of
      "rune" => crossCheck ("rune", [], toolSrcs "rune", false)
    | "runedoc" => crossCheck ("runedoc", [], toolSrcs "runedoc", false)
    | "rune-stack" => crossCheck ("rune-stack", ["--target=stack"], toolSrcs "rune", false)
    | "runedoc-stack" => crossCheck ("runedoc-stack", ["--target=stack"], toolSrcs "runedoc", false)
    | "basis-all" => crossCheck ("basis-all", [], ["--basis", "all", "examples/hello.sml"], false)
    (* a virtual functor's program and a dynamic one's, built in units, and
       the module the second loads: each keeps its units' identities and the
       fingerprint of the functor's ABI (the build-system roadmap's M21, D22),
       which every build works out alike but smlnj32, whose Word64 is wrong,
       and so its hash (Pickle.hash, D11 of docs/plans/functors-units.md):
       crossCheck leaves it out of a compile in units, and the module's
       comparison does too *)
    | "virtual-table" =>
        let
          val dir = "examples/virtual/table"
          val () = List.app (fn b => crossCheck ("virtual-table-" ^ b, [], ["--build", dir ^ "/" ^ b ^ ".build", "--no-cache"], false))
                            ["list", "tree", "dynamic"]
          val out = run ^ "/cross"
          fun units c = out ^ "/virtual-table-plugin." ^ c
          fun module c =
            (rmTree (units c);
             if exec {cmd = ["bin/rune-" ^ c, "--build", dir ^ "/plugin.build", "--no-cache", "--emit-units", units c,
                             "-o", units c ^ ".rbc"], dir = NONE, stdin = "", stdout = "", stderr = units c ^ ".err", timeout = 0} <> 0
             then NONE
             else case List.rev (List.filter (String.isSuffix "-tree.rbu") (lines (read (units c ^ "/units")))) of
                    f :: _ => SOME f      (* as the compile, from the root, was given it *)
                  | [] => NONE)
          val made = List.map (fn c => (c, module c)) (List.filter (fn c => c <> "smlnj32") (builds "rune"))
        in
          case List.find (fn (c, _) => c = "mlton") made of
            SOME (_, SOME reference) =>
              List.app (fn (c, SOME f) => if same (reference, f) then ()
                                          else say ("FAIL virtual-table-plugin: the module's unit differs between the mlton and "
                                                    ^ c ^ " builds\n")
                         | (c, NONE) => say ("FAIL virtual-table-plugin: rune-" ^ c ^ " did not emit the module: "
                                             ^ firstLine (units c ^ ".err") ^ "\n"))
                       made
          | _ => say ("FAIL virtual-table-plugin: rune-mlton did not emit the module: " ^ firstLine (units "mlton" ^ ".err") ^ "\n")
        end
    (* the same program from its libraries, the virtual library and an
       implementation (the build-system roadmap's M22): each build indexes
       them, plans the program and compiles it, in one copy, one after
       another, and every build gives the same indexes, plan and bytes;
       smlnj32 the same indexes and plan alone, since the program, built
       in units, carries its units' identities and the functor's
       fingerprint, which smlnj32's hash, its own, gives other values
       (Pickle.hash, D11 of docs/plans/functors-units.md; crossCheck) *)
    | "virtual-libraries" =>
        let
          val out = run ^ "/cross"
          val copy = out ^ "/virtual-libraries"
          fun copyFrom path =
            let val from = fromRoot ("examples/virtual/table/" ^ path)
            in if isDir from then (mkdirs (copy ^ "/" ^ path); List.app (fn e => copyFrom (path ^ "/" ^ e)) (entries from))
               else if String.isPrefix "." (OS.Path.file path) then ()
               else write (copy ^ "/" ^ path, read from)
            end
          val () = (rmTree copy; mkdirs copy; List.app copyFrom (entries (fromRoot "examples/virtual/table")))
          val libraries = ["table", "table-list", "table-tree"]
          fun one c =
            let
              val err = out ^ "/virtual-libraries." ^ c ^ ".err"
              val rbc = out ^ "/virtual-libraries." ^ c ^ ".rbc"
              val plan = out ^ "/virtual-libraries." ^ c ^ ".plan"
              fun runs (cmd, stdout) = exec {cmd = cmd, dir = NONE, stdin = "", stdout = stdout, stderr = err, timeout = 0} = 0
              fun index l = out ^ "/virtual-libraries." ^ c ^ "." ^ l ^ ".index"
              val made =
                List.all (fn l => runs (["bin/rune-" ^ c, "--basis-index", copy ^ "/libraries/" ^ l], index l)) libraries
                andalso runs (["bin/rune-" ^ c, "--no-warnings", "--plan", copy ^ "/list-libraries.build"], plan)
                andalso runs (["bin/rune-" ^ c, "--build", copy ^ "/list-libraries.build", "--no-cache", "-o", rbc], "")
            in
              (c, if made then SOME (String.concat (List.map (read o index) libraries),
                                     read plan, read rbc)
                  else NONE)
            end
          val made = List.map one (builds "rune")
        in
          case List.find (fn (c, _) => c = "mlton") made of
            SOME (_, SOME (manifests, plan, bytes)) =>
              List.app (fn (c, SOME (m, p, b)) =>
                             if m <> manifests then say ("FAIL virtual-libraries: the indexes differ between the mlton and " ^ c ^ " builds\n")
                             else if p <> plan then say ("FAIL virtual-libraries: the plan differs between the mlton and " ^ c ^ " builds\n")
                             else if b <> bytes andalso c <> "smlnj32" then say ("FAIL virtual-libraries: the program differs between the mlton and " ^ c ^ " builds\n")
                             else ()
                         | (c, NONE) => say ("FAIL virtual-libraries: rune-" ^ c ^ " did not build it: "
                                             ^ firstLine (out ^ "/virtual-libraries." ^ c ^ ".err") ^ "\n"))
                       made
          | _ => say ("FAIL virtual-libraries: rune-mlton did not build it: " ^ firstLine (out ^ "/virtual-libraries.mlton.err") ^ "\n")
        end
    | "rune-units" =>
        let
          val out = run ^ "/cross"
          val cache = out ^ "/units-cache"
          val () = (mkdirs out; rmTree cache)
          val srcs = toolSrcs "rune"
          fun f c = out ^ "/rune-units." ^ c ^ ".rbc"
          val ok = exec {cmd = ["bin/rune-mlton", "--units", "--no-cache"] @ srcs @ ["-o", f "nocache"], dir = NONE, stdin = "",
                         stdout = "", stderr = "", timeout = 0} = 0
          (* one after another, through one cache; but smlnj32, whose Word64
             is wrong, and so its hash (Pickle.hash, D11 of
             docs/plans/functors-units.md): the compiler built in units keeps
             its units' identities, which smlnj32 works out otherwise, with a
             probe of its own that keeps its entries apart. Its whole
             programs are compared above *)
          val bad = List.mapPartial (fn c => if exec {cmd = ["bin/rune-" ^ c, "--units", "--cache-dir", cache] @ srcs @ ["-o", f c],
                                                      dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 0} <> 0 then SOME c
                                             else if same (f "nocache", f c) then NONE else SOME (c ^ "(differs)"))
                                    (List.filter (fn c => c <> "smlnj32") (builds "rune"))
        in
          if ok andalso null bad then ()
          else say ("FAIL rune-units: through one cache: " ^ String.concatWith " " ((if ok then [] else ["nocache"]) @ bad) ^ "\n")
        end
    | _ =>
        if String.isPrefix "basis:" x then
          let
            val t = String.extract (x, 6, NONE)
            val uses = List.concat (List.map (fn l => if String.isPrefix "(* uses: " l andalso String.isSuffix " *)" l
                                                      then String.tokens Char.isSpace (String.substring (l, 9, size l - 12)) else [])
                                             (lines (read ("tests/basis/" ^ t ^ ".sml"))))
          in
            crossCheck ("basis-" ^ t, [], ["tests/basis/harness.sml"] @ List.map (fn u => "tests/basis/" ^ u) uses
                                          @ ["tests/basis/" ^ t ^ ".sml", "tests/basis/finish.sml"], true)
          end
        else crossCheck (name x, [], sourceArguments x, false)

  (* the native code and the executables of rune --native are the same
     bytes from the builds that must build Rune (MLton's and Poly/ML's;
     docs/building.md) as from bin/rune: programs, tests/aot's among them,
     and the compiler *)
  val nativeBuilds = ["mlton", "polyml"]
  fun nativeCross () =
    let
      val out = run ^ "/native-cross"
      val () = (rmTree out; mkdirs out)
      fun f (n, c, ext) = out ^ "/" ^ n ^ "." ^ c ^ ext
      fun make (n, args, c, ext) =
        exec {cmd = [if c = "rune" then "bin/rune" else "bin/rune-" ^ c, "--native"] @ args @ ["-o", f (n, c, ext)], dir = NONE,
              stdin = "", stdout = f (n, c, ".log"), stderr = f (n, c, ".log"), timeout = 0} = 0
      fun one (n, args) =
        if not (make (n, args, "rune", ".rbc") andalso make (n, args, "rune", ".exe"))
        then say ("FAIL native-cross " ^ n ^ ": bin/rune failed: " ^ firstLine (f (n, "rune", ".log")) ^ "\n")
        else
          List.app (fn c =>
            if not (make (n, args, c, ".rbc") andalso make (n, args, c, ".exe"))
            then say ("FAIL native-cross " ^ n ^ ": bin/rune-" ^ c ^ " failed: " ^ firstLine (f (n, c, ".log")) ^ "\n")
            else
              List.app (fn (what, ext) =>
                          if same (f (n, "rune", ext), f (n, c, ext)) then ()
                          else say ("FAIL native-cross " ^ n ^ ": bin/rune-" ^ c ^ " makes another " ^ what ^ "\n"))
                       [("bytecode", ".rbc"), ("image", ".nat"), ("executable", ".exe")]) nativeBuilds
    in
      List.app (fn src => one (basename src, sib (base src, ".cargs") @ [src]))
               (["examples/hello.sml", "examples/nqueens.sml", "tests/opt/prims.sml"] @ aotSrcs);
      one ("compiler", ["--build", "rune.build", "--whole", "--no-cache"])
    end

  (* ---- reproducible: the compiler's builds, the same bytes *)
  fun reproCounts () =
    let
      val out = run ^ "/reproducible-counts"
      val () = (rmTree out; mkdirs out)
      fun f name = out ^ "/" ^ name
      fun compile flags =
        let
          (* Output existence is part of the initial filesystem state:
             every invocation performs the same input-alias checks. *)
          val () = write (f "output.rbc", "previous output")
          val status = exec {cmd = ["bin/runevm", "--heap-size", "67108864", "--count", "bin/rune.rbc",
                                    "--no-prelude", "tests/compiler/determinism.sml", "-o", f "output.rbc"] @ flags,
                             dir = NONE, stdin = "", stdout = f "stdout", stderr = f "stderr", timeout = 120}
          val counts = countOf (f "stderr")
        in
          if status <> 0 orelse counts = "" then
            (say ("FAIL reproducible counts: compile failed or did not count: " ^ read (f "stderr") ^ "\n"); NONE)
          else SOME (counts, read (f "output.rbc"))
        end
      fun check (name, flags, cold) =
        let
          fun one () = (if cold then rmTree (f "cache") else (); compile flags)
          val first = one ()
          val second = one ()
          val third = one ()
        in
          if isSome first andalso first = second andalso second = third then ()
          else say ("FAIL reproducible counts: " ^ name ^ " changed its instructions, allocations, or bytecode\n")
        end
      val cached = ["--units", "--cache-dir", f "cache"]
    in
      check ("whole", [], false);
      check ("units without cache", ["--units", "--no-cache"], false);
      check ("cold cache", cached, true);
      check ("warm cache", cached, false)
    end

  (* Seeded changes to collection and tiering boundaries, outside the
     compiler's semantics. The commands are kept for individual replay. *)
  fun compilerStress (seedText, runsText) =
    case (Int.fromString seedText, Int.fromString runsText) of
      (SOME seed, SOME runs) =>
        if seed < 0 orelse seed > 1073741823 orelse runs < 1 orelse runs > 10000 then
          say "FAIL compiler-stress: seed must be 0..1073741823 and runs 1..10000\n"
        else
          let
            val out = run ^ "/compiler-stress-" ^ Int.toString seed
            val () = (rmTree out; mkdirs out)
            fun f name = out ^ "/" ^ name
            val random = ref (Word32.fromInt seed)
            fun draw bound =
              (random := Word32.+ (Word32.* (!random, 0w1664525), 0w1013904223);
               Word32.toInt (Word32.mod (!random, Word32.fromInt bound)))
            fun compile (name, options) =
              let
                val () = write (f "output.rbc", "previous output")
                val cmd = ["bin/runevm", "--heap-size", "67108864", "--count"] @ options
                          @ ["bin/rune.rbc", "--lib", "lib", "--target=stack", "-O0",
                             "tests/lang/mod.functor.functions_trace.sml", "-o", f "output.rbc"]
                (* A direct replay needs the runner's arithmetic and lint
                   settings and the same pre-existing output file too. *)
                val replay = ["env", "RUNEVM_INTINF=sml", "RUNE_LINT=" ^ env ("RUNE_LINT", "")] @ cmd
                val () = write (f (name ^ ".command"),
                  "cd " ^ quote root ^ " || exit 1\n"
                  ^ "printf '%s' 'previous output' > " ^ quote (f "output.rbc") ^ " || exit 1\n"
                  ^ "exec " ^ String.concatWith " " (List.map quote replay) ^ "\n")
                val status = exec {cmd = cmd, dir = NONE, stdin = "", stdout = f (name ^ ".out"),
                                   stderr = f (name ^ ".err"), timeout = 120}
                val counts = countOf (f (name ^ ".err"))
              in
                if status = 0 andalso counts <> "" then SOME (counts, read (f "output.rbc"))
                else (say ("FAIL compiler-stress: " ^ name ^ ": " ^ read (f (name ^ ".err")) ^ "\n"); NONE)
              end
            val reference = compile ("reference", [])
            fun one i =
              let
                val nursery = 786432 + 8 * draw 65537
                val threshold = 1 + draw 1000
                val options = ["--nursery", Int.toString nursery, "--nursery-max", Int.toString nursery,
                               "--jit-calls=" ^ Int.toString threshold, "--jit-work=" ^ Int.toString threshold]
                              @ (if i mod 8 = 0 then ["--gc-verify"] else [])
                val name = "case-" ^ Int.toString i
              in
                if isSome reference andalso compile (name, options) = reference then ()
                else say ("FAIL compiler-stress: seed " ^ seedText ^ ", " ^ name ^
                          " changed output or VM counts; replay " ^ f (name ^ ".command") ^ "\n")
              end
          in List.app one (List.tabulate (runs, fn i => i)) end
    | _ => say "FAIL compiler-stress: expected integer seed and run count\n"

  val reproBuilds =
    (* name, directory (the copy or the tree), flags, the builds before it *)
    [("units-nocache", false, ["--no-cache"], []),
     ("units-cold", false, ["--cache-dir", "c1"], []),
     ("units-warm", false, ["--cache-dir", "c1"], ["units-cold"]),
     ("units-cold-j", false, ["--cache-dir", "c2", "-j", "J"], []),
     ("units-warm-j", false, ["--cache-dir", "c2", "-j", "J"], ["units-cold-j"]),
     ("units-copy", true, ["--cache-dir", "c3", "-j", "J"], ["copy"]),
     ("whole-nocache", false, ["--no-cache", "--whole"], []),
     ("whole-cold", false, ["--cache-dir", "c4", "--whole"], []),
     ("whole-warm", false, ["--cache-dir", "c4", "--whole"], ["whole-cold"]),
     ("whole-warm-j", false, ["--cache-dir", "c2", "--whole", "-j", "J"], ["units-warm-j"]),
     ("whole-copy", true, ["--cache-dir", "c3", "--whole"], ["units-copy"])]

  fun reproCopy () =
    let
      val out = run ^ "/reproducible"
      val copy = out ^ "/copy"
      val () = (rmTree copy; mkdirs copy)
      val () = Posix.FileSys.symlink {old = root ^ "/bin", new = copy ^ "/bin"}
      val list = out ^ "/build-list"
      val _ = exec {cmd = ["bin/rune", "--build-list", "rune.build"], dir = NONE, stdin = "", stdout = list, stderr = "", timeout = 0}
    in
      List.app (fn p => (mkdirs (OS.Path.dir (copy ^ "/" ^ p)); write (copy ^ "/" ^ p, read p)))
        (["rune.build", "rune.workspace", "lib/compiler/internal.build", "lib/compiler/frontend.build", "lib/compiler/mid.build",
          "lib/compiler/util.build", "lib/native/backend/backend.build"] @ lines (read list))
    end

  fun reproBuild nm =
    case List.find (fn (n, _, _, _) => n = nm) reproBuilds of
      NONE => say ("FAIL reproducible: no build " ^ nm ^ "\n")
    | SOME (_, inCopy, flags, _) =>
        let
          val out = run ^ "/reproducible"
          val () = mkdirs out
          val j = env ("RUNE_TEST_CPUS", "8")
          val flags = List.map (fn "J" => j | x => if String.isPrefix "c" x andalso size x = 2 then out ^ "/" ^ x else x) flags
          val args = ["--build", "rune.build"] @ flags @ ["-o", out ^ "/" ^ nm ^ ".rbc"]
          (* the compiler is bin/rune by that name in the copy too, in the
             directory of the sources: the library's paths it writes come
             from the name *)
          val code = exec {cmd = if inCopy then ["/bin/sh", "-c", "cd " ^ quote (out ^ "/copy") ^ " && exec bin/rune \"$@\"", "sh"] @ args
                                 else "bin/rune" :: args,
                           dir = NONE, stdin = "", stdout = out ^ "/" ^ nm ^ ".out", stderr = out ^ "/" ^ nm ^ ".out", timeout = 0}
        in
          if code = 0 then () else say ("FAIL reproducible: " ^ nm ^ " failed: " ^ firstLine (out ^ "/" ^ nm ^ ".out") ^ "\n")
        end

  fun reproCompare () =
    let
      fun f n = run ^ "/reproducible/" ^ n ^ ".rbc"
      fun group (first, members) =
        List.app (fn n => if same (f first, f n) then ()
                          else say ("FAIL reproducible: the " ^ hd (String.fields (fn c => c = #"-") first) ^ " build " ^ n
                                    ^ " differs from " ^ first ^ "\n"))
                 members
    in
      group ("units-nocache", ["units-cold", "units-warm", "units-cold-j", "units-warm-j", "units-copy"]);
      group ("whole-nocache", ["whole-cold", "whole-warm", "whole-warm-j", "whole-copy"]);
      if exists "bin/rune.rbc" andalso not (same (f "whole-nocache", "bin/rune.rbc")) then
        say "FAIL reproducible: the whole build differs from bin/rune.rbc\n"
      else ()
    end

  (* ---- bootstrap: the compiler compiled by itself *)
  fun bootstrapOne target =
    let
      val out = run ^ "/bootstrap"
      val () = mkdirs out
      val (flags, made, reference) =
        if target = "stack" then (["--target=stack"], out ^ "/rune.stage2.stack.rbc", "bin/rune.stack.rbc")
        else ([], out ^ "/rune.stage2.rbc", "bin/rune.rbc")
    in
      if exec {cmd = ["bin/rune-boot"] @ flags @ ["--build", "rune.build", "--whole", "--no-cache", "-o", made],
               dir = NONE, stdin = "", stdout = out ^ "/" ^ target ^ ".err",
               stderr = out ^ "/" ^ target ^ ".err", timeout = 0} <> 0
      then say ("FAIL bootstrap: the compiler did not compile itself: " ^ firstLine (out ^ "/" ^ target ^ ".err") ^ "\n")
      else if same (reference, made) then ()
      else say ("FAIL bootstrap: " ^ reference ^ " does not reproduce itself\n")
    end

  (* Former Make test recipes: private outputs, finite commands, ordinary
     producer edges and the same independently reviewed expected bytes. *)
  fun unitsBootstrap () =
    let val out=run ^ "/bootstrap/units"
        val ()=mkdirs out
        val stage1=out ^ "/rune.units.rbc"
        val stage2=out ^ "/rune.stage2.units.rbc"
        fun command label args=exec {cmd=args,dir=NONE,stdin="",stdout=out ^ "/" ^ label ^ ".out",
                                    stderr=out ^ "/" ^ label ^ ".err",timeout=1800}
    in if command "stage1" ["bin/rune-boot","--units","--build","rune.build","-o",stage1]<>0
       then say "FAIL units bootstrap: stage 1 failed\n"
       else if command "stage2" ["bin/runevm","--heap-size",env ("RUNE_HEAP","67108864"),stage1,
                                 "--lib","bin/../lib","--build","rune.build","--whole","--no-cache","-o",stage2]<>0
       then say "FAIL units bootstrap: stage 2 failed\n"
       else if same ("bin/rune.rbc",stage2) then ()
       else say "FAIL units bootstrap: compiler bytecode differs\n" end
  (* the programs of make test-int64, each compiled at --int-bits=64: a
     word past 63 bits in a home, the division by a constant
     (functors-units M1) of tests/lang, on 64-bit dividends, and an int and
     a word past 63 bits, boxes, at a SWITCHINT and a SWITCHWORD (big-adts
     F3), and an IntInf.int past 63 bits and division by the least int *)
  val int64Programs = [("box-home", "tests/register/int64-box-home.sml", "tests/register/int64-box-home.expected"),
                       ("div-constant", "tests/lang/rt.div_constant.sml", "tests/register/int64-div-constant.expected"),
                       ("switch", "tests/register/int64-switch.sml", "tests/register/int64-switch.expected"),
                       ("edges", "tests/register/int64-edges.sml", "tests/register/int64-edges.expected")]
  fun int64Compile () =
    let val out=run ^ "/int64" val ()=mkdirs out
    in List.app (fn (name, src, _) =>
         if exec {cmd=["bin/rune","--int-bits=64",src,"-o",out ^ "/" ^ name ^ ".rbc"],
                  dir=NONE,stdin="",stdout=out ^ "/" ^ name ^ ".compile.out",stderr=out ^ "/" ^ name ^ ".compile.err",timeout=600}=0
         then () else say ("FAIL int64 " ^ name ^ ": compilation failed\n")) int64Programs end
  fun int64Home vm mode =
    let val out=run ^ "/int64"
    in List.app (fn (name, _, expected) =>
         let val file=out ^ "/" ^ name ^ "." ^ vm ^ "." ^ mode ^ ".out"
             val status=exec {cmd=["bin/" ^ vm,"--jit=" ^ mode,out ^ "/" ^ name ^ ".rbc"],dir=NONE,stdin="",
                              stdout=file,stderr=file,timeout=120}
         in if status=0 andalso same (file,expected) then ()
            else say ("FAIL int64 " ^ name ^ ": " ^ vm ^ "/" ^ mode ^ " differs or exits unsuccessfully\n") end) int64Programs end

  (* the VMs whose loop is a switch, as a C compiler without computed goto
     makes it (bin/runevm-switch and bin/runevm-stack-switch, in no other
     test): programs that handle what a primitive raises, that a poll
     interrupts and, on the register VM, whose fibers end their turns at
     polls, after each of which the loop goes on by a `continue`, in every
     loop of the register VM but the debugger's *)
  fun loopSwitch vm =
    let
      val dir = run ^ "/loop-switch-" ^ vm
      val () = mkdirs dir
      val lang = [("tests/lang/exp.handle_rules", 0), ("tests/lang/rt.overflow_checked", 0), ("tests/lang/rt.interrupt_self", 1)]
      val (compiler, program, programs, ways) =
        if vm = "stack" then ("bin/rune-stack", "bin/runevm-stack-switch", lang, [[]])
        else ("bin/rune", "bin/runevm-switch", ("tests/fibers/spins", 0) :: lang,
              [["--jit=off"], ["--jit=opt"], ["--jit=off", "--slice=7"], ["--jit=off", "--workers=2"]])
      fun one (source, wanted) =
        let
          val rbc = dir ^ "/" ^ OS.Path.file source ^ ".rbc"
          val out = dir ^ "/out"
          fun ran (way, status) =
            if status = wanted andalso same (source ^ ".expected", out) then ()
            else say ("FAIL loop-switch " ^ vm ^ ": " ^ source ^ " " ^ String.concatWith " " way ^ " exits " ^ Int.toString status ^ ": "
                      ^ difference (source ^ ".expected", out) ^ " " ^ firstLine (dir ^ "/err") ^ "\n")
        in
          if exec {cmd = [compiler, "--allow-prim", source ^ ".sml", "-o", rbc], dir = NONE, stdin = "", stdout = out, stderr = dir ^ "/err", timeout = 600} <> 0
          then say ("FAIL loop-switch " ^ vm ^ ": " ^ source ^ " does not compile: " ^ firstLine (dir ^ "/err") ^ "\n")
          else List.app (fn way => ran (way, exec {cmd = [program] @ way @ [rbc], dir = NONE, stdin = "", stdout = out,
                                                   stderr = dir ^ "/err", timeout = 60})) ways
        end
    in
      List.app one programs
    end

  (* the deviations' rules on planted lines (the runner's own check,
     runner/cross-deviations): a build's failure that no line names fails;
     a flaky build that fails is told, not failed, and every other build is
     still compared; a flaky build that compiles is compared as any; and a
     line that names no build or no check, or of another category, is an
     error *)
  fun crossDeviationChecks () =
    let
      val planted = Expectations.parse ("planted", "smlnj32 | basis-word | HOST-FLAKY | planted\n")
      (* (names alone: builds that nothing here makes) *)
      val builds = ["mlton", "smlnj-legacy", "smlnj32", "polyml"]
      fun verdict (n, results, sameBytes, refusedAlike, mayFail) =
        crossVerdict {n = n, results = results, sameBytes = sameBytes, refusedAlike = refusedAlike, why = fn _ => "planted",
                      mayFail = mayFail, deviations = planted}
      fun fails ls = List.exists (String.isPrefix "FAIL ") ls
      fun told ls = List.exists (String.isPrefix "HOST-FLAKY ") ls
      fun check (what, ok) = say ((if ok then "PASS" else "FAIL") ^ " cross deviations: " ^ what ^ "\n")
      fun all f = List.map (fn c => (c, f c)) builds
      val yes = fn _ => true
    in
      check ("a flaky build that fails is told, not failed",
             let val v = verdict ("basis-word", all (fn c => c <> "smlnj32"), yes, yes, false) in not (fails v) andalso told v end);
      check ("a failure that no line names fails", fails (verdict ("basis-word", all (fn c => c <> "polyml"), yes, yes, false)));
      check ("a flaky build's failure beside another's fails",
             fails (verdict ("basis-word", all (fn c => c <> "polyml" andalso c <> "smlnj32"), yes, yes, false)));
      check ("another check's failure of the flaky build fails",
             fails (verdict ("basis-int", all (fn c => c <> "smlnj32"), yes, yes, false)));
      check ("a flaky build that compiles other bytes fails",
             fails (verdict ("basis-word", all yes, fn c => c <> "smlnj32", yes, false)));
      check ("another build's other bytes fail beside a flaky failure",
             fails (verdict ("basis-word", all (fn c => c <> "smlnj32"), fn c => c <> "polyml", yes, false)));
      check ("a flaky build that compiles the same passes", null (verdict ("basis-word", all yes, yes, yes, false)));
      check ("a program every build refuses alike passes", null (verdict ("basis-word", all (fn _ => false), yes, yes, true)));
      check ("a program refused otherwise by one build fails",
             fails (verdict ("basis-word", all (fn _ => false), yes, fn c => c <> "polyml", true)));
      check ("lines that name no build, no check, a label or another category are errors",
             length (crossDeviationErrors
                       (Expectations.parse ("planted", "nohost | basis-word | HOST-FLAKY | x\nsmlnj32 | nocheck | HOST-FLAKY | x\n"
                                                       ^ "smlnj32 | basis-word | HOST-BUG | x\nsmlnj32 | basis-word::l | HOST-FLAKY | x\n"
                                                       ^ "smlnj* | basis-w* | HOST-FLAKY | x\n"),
                        builds @ ["boot"], ["basis-word", "rune"])) = 4)
    end

  (* tests/cross/deviations.txt parses, and names builds and checks that
     exist (expectations/cross-deviations) *)
  fun crossDeviations () =
    List.app (fn e => say ("FAIL " ^ e ^ "\n"))
             (crossDeviationErrors (Expectations.read crossDeviationsFile, hostBuilds @ ["boot"], crossCheckNames ()))
    handle Expectations.Parse m => say ("FAIL " ^ m ^ "\n")

  (* the commands of bin/rune-test that are these checks *)
  fun command args =
    case args of
      ["levels-one", src] => SOME (fn () => levelsOne (src, true))
    | ["with-passes-one", src] => SOME (fn () => withPassesOne src)
    | ["levels-one", "--compiles", src] => SOME (fn () => levelsOne (src, false))
    | ["units-bootstrap"] => SOME unitsBootstrap
    | ["int64-compile"] => SOME int64Compile
    | ["int64-home",vm,mode] => SOME (fn () => int64Home vm mode)
    | ["loop-switch", vm] => SOME (fn () => loopSwitch vm)
    | ["register-one", src] => SOME (fn () => registerOne src)
    | ["register-bootstrap"] => SOME registerBootstrap
    | ["register-prims"] => SOME registerPrims
    | ["register-dead-roots"] => SOME registerDeadRoots
    | ["regverify-one", kind] => SOME (fn () => regverifyOne kind)
    | ["call-index"] => SOME callIndex
    | ["rbccheck-one", kind] => SOME (fn () => rbccheckOne kind)
    | ["jit-one", src] => SOME (fn () => jitOne src)
    | ["jit-one-with", compiler, b, src] => SOME (fn () => jitOneWith (compiler, b, src))
    | ["jit-one-output", compiler, b, src] => SOME (fn () => jitOneOf false (compiler, b, src))
    | ["jit-probe"] => SOME jitProbe
    | ["jit-region"] => SOME jitRegion
    | ["jit-stress"] => SOME jitStress
    | ["jit-suspensions"] => SOME jitSuspensions
    | ["aot-one", src] => SOME (fn () => aotOne (forHere, src, [("O1", [])]))
    | ["aot-one", "--levels", src] => SOME (fn () => aotOne (forHere, src, aotLevels))
    | ["aot-one", "--aarch64", src] => SOME (fn () => aotOne (forA64, src, [("O1", [])]))
    | ["aot-one", "--aarch64", "--levels", src] => SOME (fn () => aotOne (forA64, src, aotLevels))
    | ["aot-windows"] => SOME aotWindows
    | ["aot-whole", src] => SOME (fn () => aotWhole src)
    | ["exe-one", src] => SOME (fn () => exeOne (forHere, src, false))
    | ["exe-one", "--mixed", src] => SOME (fn () => exeOne (forHere, src, true))
    | ["exe-one", "--aarch64", src] => SOME (fn () => exeOne (forA64, src, false))
    | ["exe-one", "--aarch64", "--mixed", src] => SOME (fn () => exeOne (forA64, src, true))
    | ["exe-front-ends", "--aarch64"] => SOME exeFrontEnds
    | ["front-end-ends", compiler] => SOME (fn () => frontEndEnds compiler)
    | ["exe-images"] => SOME exeImages
    | ["exe-load"] => SOME exeLoad
    | ["exe-runtime"] => SOME exeRuntime
    | ["exe-bytecode"] => SOME exeBytecode
    | ["exe-alone"] => SOME exeAlone
    | ["exe-toolless"] => SOME exeToolless
    | ["exe-bootstrap"] => SOME (fn () => exeBootstrap forHere)
    | ["exe-bootstrap", "--aarch64"] => SOME (fn () => exeBootstrap forA64)
    | ["jit-every-opcode"] => SOME jitEveryOpcode
    | ["native-escape"] => SOME nativeEscape
    | ["jit-fatal", which] => SOME (fn () => jitFatal which)
    | ["jit-ways", name] => SOME (fn () => jitWays name)
    | ["jit-every-instruction"] => SOME jitEveryInstruction
    | ["jit-boot-compile"] => SOME jitBootCompile
    | ["jit-boot", mode] => SOME (fn () => jitBootMode mode)
    | ["jit-boot-compare"] => SOME (fn () => jitBootCompare ("off", List.map #2 (List.tl bootModes)))
    | "jit-boot-compare" :: reference :: modes => SOME (fn () => jitBootCompare (reference, modes))
    | ["units-setup", variant, rune] => SOME (fn () => unitsSetup (variant, rune))
    | ["units-one", variant, rune, vm, src] => SOME (fn () => unitsOne (variant, rune, vm, src, true))
    | ["units-one", "--compiles", variant, rune, vm, src] => SOME (fn () => unitsOne (variant, rune, vm, src, false))
    | ["positions-one", src] => SOME (fn () => positionsOne src)
    | ["positions-functions"] => SOME positionsFunctions
    | ["cross-one", x] => SOME (fn () => crossOne x)
    | ["cross-deviation-checks"] => SOME crossDeviationChecks
    | ["cross-deviations"] => SOME crossDeviations
    | ["example-project-inventory"] => SOME ExampleProjects.audit
    | ["native-cross"] => SOME nativeCross
    | ["rbc-refusals"] => SOME rbcRefusalsAll
    | ["stack-every-opcode"] => SOME stackEveryOpcode
    | ["repro-copy"] => SOME reproCopy
    | ["repro-counts"] => SOME reproCounts
    | ["compiler-stress", "--seed", seed, "--runs", runs] => SOME (fn () => compilerStress (seed, runs))
    | ["repro-build", n] => SOME (fn () => reproBuild n)
    | ["repro-compare"] => SOME reproCompare
    | ["bootstrap", target] => SOME (fn () => bootstrapOne target)
    | _ => NONE

  (* ---- the tree *)
  (* the targets of make a subcommand runs (Test.needs): those its
     arguments name, and those its code runs *)
  fun made args =
    let
      val stack = ["bin/rune-stack", "bin/runevm-stack"]
      fun starts ps c = List.exists (fn p => String.isPrefix p c) ps
      val code =
        case args of
          ["cross-one", _] => List.map (fn h => "bin/rune-" ^ h) hostBuilds
        | ["native-cross"] => List.map (fn h => "bin/rune-" ^ h) nativeBuilds @ ["build/librunevm.a", "build/native-link.txt"]
        | ["aot-windows"] => ["bin/rprolog"]
        | ["rbc-refusals"] => ["bin/runevm-stack"]
        | ["stack-every-opcode"] => ["bin/runevm-stack"]
        | ["register-bootstrap"] => "bin/rune.stack.rbc" :: stack
        | ["thunks-one", _] => ["bin/runevm-gcbits", "bin/runevm-census"] @ stack
        | ["fibers-one", _] => ["bin/runevm-gcbits", "bin/runevm-census"] @ stack
        | ["exe-bootstrap"] => ["bin/rune.rbc", "build/librunevm.a", "build/native-link.txt"]
        | ["exe-bootstrap", _] => ["bin/rune.rbc", "build/aarch64-linux/librunevm.a", "build/aarch64-linux/native-link.txt"]
        | ["exe-front-ends", _] => ["bin/rprolog", "bin/rscheme", "bin/rlisp", "build/aarch64-linux/librunevm.a", "build/aarch64-linux/native-link.txt"]
        | ["front-end-ends", compiler] => ["bin/" ^ compiler, "bin/runevm-stack"]
        | "aot-one" :: "--aarch64" :: _ => [#vm forA64]
        | "exe-one" :: "--aarch64" :: _ => [#vm forA64, "build/aarch64-linux/librunevm.a", "build/aarch64-linux/native-link.txt"]
        | c :: _ => if starts ["exe"] c then ["build/librunevm.a", "build/native-link.txt"]
                    else if starts ["levels", "positions", "register", "jit", "rbccheck", "regverify", "units", "call-index"] c then stack
                    else if starts ["bootstrap", "units-bootstrap", "repro", "compiler-stress"] c
                    then ["bin/rune-boot", "bin/rune.rbc", "bin/rune.stack.rbc"] @ stack
                    else []
        | [] => []
      val named = List.filter (fn a => String.isPrefix "bin/" a andalso not (List.exists (fn c => c = a) code)) args
    in ["bin/rune", "bin/runevm"] @ List.filter (fn c => c <> "bin/rune" andalso c <> "bin/runevm") (code @ named) end

  fun jobIn (prefix, path, args, after, cpus, memory, timeout) =
    Test.needs (made args) (Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", prefix ^ "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map quote args)],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds timeout, cap = 0, cpus = cpus, memory = memory,
       pools = [], exclusive = false, after = after, judge = failLines} : Run.command Test.tree)
  fun job (path, args, after, cpus, memory, timeout) = jobIn ("", path, args, after, cpus, memory, timeout)

  (* the JIT's checks on a VM, under NAME: every program in every mode, every
     opcode, the fatal errors, every instruction and the bootstrap. With
     SOME modes, the tier check has the bootstrap in those modes alone, each
     held to the first (@boot-compare-jit), and the tier nightly in every
     mode, each held to the interpreter (@boot-compare), which needs the
     rest: the compiler compiling itself is 30 to 40 s of CPU in a mode of
     the JIT and 100 to 130 s interpreted, in odd and in deopt (the
     testing-time roadmap's E6); with NONE, the bootstrap in every mode
     where the tree is run. Under qemu a mode takes up to 37 minutes of CPU,
     deopt the most, and has two hours for them *)
  fun jitTreeOf (vm, nm, checked) =
    let
      val prefix = if vm = "bin/runevm" then "" else "JIT_VM=" ^ vm ^ " "
      fun j (path, args, after, memory, timeout) = jobIn (prefix, path, args, after, 1, memory, timeout)
      fun tier tag t = case checked of NONE => t | SOME _ => Test.tag tag t
      fun modeTier m = case checked of
                         NONE => (fn t => t)
                       | SOME ms => if List.exists (fn x => x = m) ms then Test.tag "check"
                                    else (Test.tag "campaign-only" o Test.tag "nightly")
    in
      Test.describe nm
        (List.map (tier "check")
           (List.map (fn src => j (jitName src, ["jit-one", src], [], 600, 3600)) (langPerf @ ["tests/opt/prims.sml"])
            @ [j ("@probe", ["jit-probe"], [], 200, 600), j ("@stress", ["jit-stress"], [], 200, 600), j ("@region", ["jit-region"], [], 200, 600),
               j ("@every-opcode", ["jit-every-opcode"], [], 500, 600)]
            (* (other machines' VMs have one worker) *)
            @ (if prefix = "" then [j ("@suspensions", ["jit-suspensions"], [], 200, 600)] else [])
            @ List.map (fn w => j ("@fatal-" ^ w, ["jit-fatal", w], [], 200, 600)) ["call", "decon", "global"]
            @ List.map (fn p => j ("@" ^ p, ["jit-ways", p], [], 200, 600)) ["made-force", "made-exp", "left-boxing"]
            @ [j ("@every-instruction", ["jit-every-instruction"],
                  (nm ^ "/@every-opcode") :: List.map (fn s => nm ^ "/" ^ jitName s) (langPerf @ ["tests/opt/prims.sml"]), 200, 600),
               j ("@boot-compile", ["jit-boot-compile"], [], 1500, 3600)])
         @ List.map (fn (_, m, _) => modeTier m (j ("@boot-" ^ m, ["jit-boot", m], [nm ^ "/@boot-compile"], 1500,
                                                   if prefix = "" then 3600 else 7200))) bootModes
         @ [tier "campaign-only" (tier "nightly"
              (j ("@boot-compare", ["jit-boot-compare"], List.map (fn (_, m, _) => nm ^ "/@boot-" ^ m) bootModes, 100, 600)))]
         @ (case checked of
              SOME (ms as _ :: _ :: _) =>
                [Test.tag "check" (j ("@boot-compare-jit", "jit-boot-compare" :: ms, List.map (fn m => nm ^ "/@boot-" ^ m) ms, 100, 600))]
            | _ => []))
    end
  fun jitTree (vm, nm) = jitTreeOf (vm, nm, NONE)

  fun perProgram (cmd, srcs, after, name) = List.map (fn src => job (name src, [cmd, src], after, 1, 600, 3600)) srcs

  val positionsSrcs = glob ("tests/lang", ".sml") @ ExampleProjects.programs()
  val basisTests = List.filter (fn t => t <> "harness" andalso t <> "finish") (List.map basename (glob ("tests/basis", ".sml")))
  val crossSrcs = positionsSrcs @ List.map (fn t => "basis:" ^ t) basisTests

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  (* a command of bin/rune-functor-gen, which exits 0 when it passed; its
     output in the job's directory *)
  fun functorGen (path, args, out, timeout) =
    Test.needs ["bin/rune-functor-gen", "bin/rune", "bin/runevm", "bin/rune-stack", "bin/runevm-stack"] (Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", "exec bin/rune-functor-gen " ^ String.concatWith " " (List.map quote args) ^ " --out \"$RUNE_TEST_RUN/" ^ out ^ "\""],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds timeout, cap = 0, cpus = 1, memory = 1500,
       pools = [], exclusive = false, after = [], judge = Run.exitZero} : Run.command Test.tree)

  (* the programs whose runs make their differential checks too heavy for
     make check (tests/lang/levels-nightly.txt; the testing-time roadmap's
     D10): lines SUITE NAME, SUITE levels, units or units-stack, where make
     check has the compiles and their comparisons (NAME@compiles) and the
     nightly tier the whole (NAME) *)
  val heavy =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of
                               s :: n :: _ => if String.isPrefix "#" s then NONE else SOME (s, n)
                             | _ => NONE)
                    (lines (read (fromRoot "tests/lang/levels-nightly.txt")))
    handle _ => []
  fun nightlyOnly t = Test.tag "campaign-only" (Test.tag "nightly" t)
  (* a program's job of a suite, whole, and its compiles alone *)
  fun leveled (suite, n, whole, compiles) =
    if List.exists (fn (s, m) => s = suite andalso m = n) heavy then [nightlyOnly whole, Test.tag "check" compiles]
    else [Test.tag "check" whole]

  val tree =
    Test.describe ""
      [tagged ["check-levels", "component:compiler"]
         (Test.describe "levels"
            (List.concat (List.map (fn src => leveled ("levels", name src, job (name src, ["levels-one", src], [], 1, 600, 3600),
                                                       job (name src ^ "@compiles", ["levels-one", "--compiles", src], [], 1, 600, 3600)))
                                   langPerf))),
       tagged ["check-levels", "nightly", "campaign-only", "component:compiler"]
         (Test.describe "with-passes" (perProgram ("with-passes-one", langPerf, [], name))),
       tagged ["check", "test-register", "component:runtime/register"]
         (Test.describe "register"
            (perProgram ("register-one", langPerf, [], name)
             @ [job ("@bootstrap", ["register-bootstrap"], [], 1, 1500, 3600),
                job ("@prims", ["register-prims"], [], 1, 500, 600),
                job ("@dead-roots", ["register-dead-roots"], [], 1, 500, 600),
                job ("@call-index", ["call-index"], [], 1, 500, 600)]
             @ List.map (fn k => job ("@regverify-" ^ k, ["regverify-one", k], [], 1, 500, 600))
                        ("clean" :: "tag" :: List.map #1 regverifyKinds))),
       tagged ["test-register-jit", "component:runtime/jit"]
         (jitTreeOf ("bin/runevm", "jit", SOME ["all", "baseline", "opt"])),
       (* native code made ahead of time: tests/aot at every level, tests/perf at the default one (the oracle levels
          runs it natively at the others), tests/lang in the campaign (the way native of tests/lang runs it in the milestone) *)
       tagged ["test-register", "test-register-native", "component:runtime/register", "component:runtime/jit", "component:compiler"]
         (let
            (* in the time zone the language's tests are run in (Lang.tz), for those whose .expected reads it *)
            fun aot (srcs, name, levels) =
              List.map (fn src => jobIn (Lang.tz, name src, ["aot-one"] @ levels @ [src], [], 1, 600, 3600)) srcs
          in
            Test.describe "aot"
              (List.map (Test.tag "check") (aot (aotSrcs @ ["tests/register/dead-roots.sml"], name, ["--levels"])
                                            @ aot (fiberSrcs, fn src => "fibers." ^ name src, ["--levels"])
                                            @ aot (glob ("tests/perf", ".sml"), name, [])
                                            @ [job ("@windows", ["aot-windows"], [], 1, 600, 3600)]
                                            @ List.map (fn src => job ("@whole." ^ name src, ["aot-whole", src], [], 1, 600, 3600)) wholeSrcs)
               @ List.map (Test.tag "campaign-only" o Test.tag "nightly")
                          (Test.needs ["bin/rune", "bin/runevm", "bin/runevm-escape", "bin/runenative-templates-escape"]
                             (job ("@escape", ["native-escape"], [], 1, 1500, 3600))
                           :: aot (List.filter nativeRuns (glob ("tests/lang", ".sml")), fn src => "lang." ^ name src, [])))
          end),
       (* native executables (M15): for Linux on x86-64, tests/aot (mixed with tier 2 too), tests/perf, the
          examples and the primitives' program; the executable alone, made with no toolchain
          on the path, given images and units, and the compiler as one compiling itself; and in the campaign
          tests/lang *)
       tagged ["test-register", "test-register-native", "component:runtime/register", "component:runtime/jit", "component:compiler"]
         (Test.requires ["native-host"]
           (let
              fun exeWay ways (srcs, name) =
                List.map (fn src => jobIn (Lang.tz, name src, ["exe-one"] @ ways @ [src], [], 1, 1000, 3600)) srcs
              val exe = exeWay []
            in
              Test.describe "exe"
                (List.map (Test.tag "check")
                   (exeWay ["--mixed"] (List.filter nativeRuns aotSrcs, fn src => "aot." ^ name src)
                    @ exeWay ["--mixed"] (fiberSrcs, fn src => "fibers." ^ name src)
                    @ exe (glob ("tests/perf", ".sml"), name)
                    @ exe (["examples/hello.sml", "examples/fib.sml", "examples/nqueens.sml", "tests/opt/prims.sml"],
                           fn src => "example." ^ basename src)
                    @ [Test.requires ["readelf", "llvm-readobj"] (job ("@alone", ["exe-alone"], [], 1, 1000, 600)),
                       job ("@toolless", ["exe-toolless"], [], 1, 1000, 600), job ("@images", ["exe-images"], [], 1, 1000, 600),
                       job ("@load", ["exe-load"], [], 1, 1000, 600), job ("@runtime", ["exe-runtime"], [], 1, 1000, 600),
                       job ("@bytecode", ["exe-bytecode"], [], 1, 1000, 600),
                       job ("@bootstrap", ["exe-bootstrap"], [], 1, 3000, 3600)])
                 @ List.map (Test.tag "campaign-only" o Test.tag "nightly")
                            (exe (List.filter nativeRuns (glob ("tests/lang", ".sml")), fn src => "lang." ^ name src)))
            end)),
       (* the same for AArch64 (M21), under qemu or on such a machine: images of tests/aot at every level and of
          tests/perf, executables of both and of the examples, as images tests/lang, and the compiler as one compiling
          itself; the campaign's, as the other machines' tests are *)
       Test.requires (if onA64 then [] else ["qemu"])
         (tagged ["nightly", "test-portability", "portability", "component:runtime/jit", "component:compiler"]
           (let
              fun one (way, options) (srcs, name) =
                List.map (fn src => jobIn (Lang.tz, name src, [way, "--aarch64"] @ options @ [src], [], 1, 1000, 3600)) srcs
              val natively = List.filter nativeRuns
            in
              Test.describe ""
                [Test.describe "aot-aarch64"
                   (one ("aot-one", ["--levels"]) (aotSrcs, name)
                    @ one ("aot-one", ["--levels"]) (fiberSrcs, fn src => "fibers." ^ name src) @ one ("aot-one", []) (glob ("tests/perf", ".sml"), name)
                    @ one ("aot-one", []) (natively (glob ("tests/lang", ".sml")), fn src => "lang." ^ name src)),
                 Test.describe "exe-aarch64"
                   (one ("exe-one", ["--mixed"]) (natively aotSrcs, fn src => "aot." ^ name src)
                    @ one ("exe-one", ["--mixed"]) (fiberSrcs, fn src => "fibers." ^ name src)
                    @ one ("exe-one", []) (glob ("tests/perf", ".sml"), name)
                    @ one ("exe-one", []) (["examples/hello.sml", "examples/fib.sml", "examples/nqueens.sml", "tests/opt/prims.sml"],
                                           fn src => "example." ^ basename src)
                    @ [job ("@front-ends", ["exe-front-ends", "--aarch64"], [], 1, 1000, 3600),
                       job ("@bootstrap", ["exe-bootstrap", "--aarch64"], [], 1, 3000, 14400)])]
            end)),
       (* the end of what the front ends compile *)
       tagged ["check"]
         (Test.describe "ends"
            (List.map (fn c => Test.tag ("component:" ^ c) (job (c, ["front-end-ends", c], [], 1, 1000, 1800)))
                      ["rscheme", "rlisp", "rprolog"])),
       (* the stack bytecode's own checks: the compiler's of the code it makes, and the VM's of every instruction *)
       tagged ["check", "component:runtime/stack", "component:compiler"]
         (Test.describe "stack"
            ([job ("@rbc-refusals", ["rbc-refusals"], [], 1, 500, 600),
              job ("@every-opcode", ["stack-every-opcode"], [], 1, 500, 600)]
             @ List.map (fn k => job ("@rbccheck-" ^ k, ["rbccheck-one", k], [], 1, 500, 600))
                      (["clean", "clean-units"] @ List.map #1 rbccheckKinds))),
       tagged ["check-units", "component:compiler"]
         (Test.describe ""
            (List.map (fn (variant, rune, vm) =>
                         Test.describe variant
                           (Test.tag "check" (job ("@setup", ["units-setup", variant, rune], [], 1, 500, 600))
                            :: List.concat (List.map (fn src =>
                                 leveled (variant, name src,
                                          job (name src, ["units-one", variant, rune, vm, src], [variant ^ "/@setup"], 1, 600, 3600),
                                          job (name src ^ "@compiles", ["units-one", "--compiles", variant, rune, vm, src], [variant ^ "/@setup"],
                                               1, 600, 3600)))
                                 langPerf)))
                      [("units", "bin/rune", "bin/runevm"), ("units-stack", "bin/rune-stack", "bin/runevm-stack")])),
       tagged ["check-positions", "component:compiler"]
         (Test.describe "positions" (nightlyOnly (job ("@functions", ["positions-functions"], [], 1, 300, 600))
                                     :: List.map (Test.tag "check") (perProgram ("positions-one", positionsSrcs, [], name)))),
       (* the three builds compared, which need both hosts: a suite of its
          own, host:cross, nightly where they are built and at a
          campaign's close (make check-hosts; D6 of
          docs/plans/testing/testing-time.md) *)
       Test.requires hostBuilds (tagged ["nightly", "host:cross", "check-cross", "component:hosts"]
         (Test.describe "cross"
            (job ("@examples", ["example-project-inventory"], [], 1, 100, 60) ::
             List.map (fn x => job (x, ["cross-one", x], [], 1, 1500, 3600))
                      ["rune", "rune-stack", "rune-units", "runedoc", "runedoc-stack", "basis-all",
                       "virtual-table", "virtual-libraries"]
             @ List.map (fn x => job (if String.isPrefix "basis:" x then "basis-" ^ String.extract (x, 6, NONE) else name x,
                                       ["cross-one", x], [], 1, 1000, 3600))
                        crossSrcs
             @ (if Lang.native then [job ("@native", ["native-cross"], [], 1, 2000, 3600)] else [])))),
       tagged ["check", "quick", "component:hosts"]
         (Test.describe "runner" [job ("cross-deviations", ["cross-deviation-checks"], [], 1, 256, 120)]),
       tagged ["check", "component:hosts", "component:lang"]
         (Test.describe "expectations" [job ("cross-deviations", ["cross-deviations"], [], 1, 256, 120)]),
       tagged ["check", "check-reproducible", "component:compiler"]
         (Test.describe "reproducible"
            ([job ("copy", ["repro-copy"], [], 1, 100, 600),
              job ("counts", ["repro-counts"], [], 1, 300, 600)]
             @ List.map (fn (n, _, flags, earlier) =>
                            job (n, ["repro-build", n], List.map (fn b => "reproducible/" ^ b) earlier,
                                 if List.exists (fn x => x = "J") flags then 4 else 1, 1500, 3600))
                         reproBuilds
             @ [job ("@compare", ["repro-compare"], List.map (fn (n, _, _, _) => "reproducible/" ^ n) reproBuilds, 1, 100, 600)])),
       tagged ["check", "check-units", "check-units-bootstrap", "component:compiler"]
         (Test.describe "bootstrap" [job ("units", ["units-bootstrap"], [], 1, 1500, 3600)]),
       (* generated programs of functors, compiled with functors as functions
          and as copies, whole and in units, from a fixed seed; and the
          programs of the failures it found (docs/testing.md, Generated
          functor programs) *)
       tagged ["check-units", "component:compiler"]
         (Test.describe "functors"
            [(* four programs of the seed in make check, and the sixteen
                (175 s of CPU, the testing-time roadmap's E6) nightly *)
             Test.tag "check"
               (functorGen ("@generated-short", ["check", "--seed", "1", "--count", "4", "--shrinks", "100", "--known", "tests/functors/known.txt"],
                            "functors-short", 3600)),
             Test.tag "campaign-only" (Test.tag "nightly"
               (functorGen ("@generated", ["check", "--seed", "1", "--count", "16", "--shrinks", "100", "--known", "tests/functors/known.txt"],
                            "functors", 3600))),
             Test.tag "check"
               (functorGen ("@regressions", ["regressions", "--known", "tests/functors/known.txt", "tests/functors"], "functors-regressions",
                            1800))]),
       tagged ["nightly", "component:runtime/register"]
         (Test.describe "loop-switch"
           [Test.needs ["bin/rune", "bin/runevm-switch"] (job ("register", ["loop-switch", "register"], [], 1, 300, 900)),
            Test.needs ["bin/rune-stack", "bin/runevm-stack-switch"] (job ("stack", ["loop-switch", "stack"], [], 1, 300, 900))]),
       (* (runevm-rawhomes is a VM for measurements, in no level) *)
       tagged ["test-int64", "component:runtime/register"]
         (Test.describe "int64"
           (Test.tag "nightly" (job ("compile", ["int64-compile"], [], 1, 600, 900)) ::
            List.concat (List.map (fn (vm, level) => List.map (fn mode =>
              level (Test.needs ["bin/" ^ vm] (job (vm ^ "/" ^ mode,["int64-home",vm,mode],["int64/compile"],1,300,180))))
              ["off","baseline","opt","all"]) [("runevm-int64", Test.tag "nightly"), ("runevm-rawhomes", fn t => t)]))),
       tagged ["check", "bootstrap", "component:compiler"]
         (Test.describe "bootstrap" [job ("register", ["bootstrap", "register"], [], 1, 1500, 3600),
                                      job ("stack", ["bootstrap", "stack"], [], 1, 1500, 3600)])]
end
