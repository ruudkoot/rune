(* The programs of tests/lang and tests/errors on the runner
   (docs/plans/unit-testing.md, M4; docs/testing.md, The three oracles):
   what tests/run-tests.sh did, in every way make check ran it, with each
   program compiled once by each compiler.

   A program of tests/lang is compiled by a compiler (`compile/COMPILER/NAME`)
   and run in each way that compiler serves (`lang/WAY/NAME`): a VM and its
   options. The run's standard output must be the `.expected` sibling, and
   the other siblings fix the rest, as run-tests.sh's header says: `.cargs`,
   `.args`, `.vmargs`, `.stdin`, `.exitcode`, `.stderr`, `.stderr-head`,
   `.cwarn`, and `.restore` with `.restoreargs` and `.restorevmargs`. A
   program of tests/errors must fail to compile, with the `.expected` text
   in the first line of what the compiler says (`errors/COMPILER/NAME`).
   Each program is also checked with --typecheck-only, which must judge it
   as the compile does (`lang/typecheck/NAME`, `errors/typecheck/NAME`),
   but where its `.typecheck-error` (tests/lang) or `.typecheck-ok`
   (tests/errors) says otherwise: the corners where the check types a
   functor application by the Definition and the compile does not yet
   (docs/language.md, *Functors*; LangChecks.typecheckJudge).

   Each run has a directory of its own, with `tests/out` in it for the
   images and files the programs write at fixed paths, and `tests/lang`
   for the one they read, so that the ways run at once. The stack
   compiler's bytecode goes to tests/out/NAME.rbc, where test-opt and
   test-native read it (`compile/stack-done` waits for all of it); the
   others' to the run's directory. The six host compilers make the stack
   compiler's bytes (make check-cross holds them to it): a run of their
   bytecode that is those bytes is the stack way's run, and passes with it.

   Each way carries the tag of the make target it came from, so that
   `bin/rune-test run --tier test-gc` is what make test-gc ran.

   All of that is one suite, `rune`, of the record `suite`: where its
   programs are and what their files end with, its compilers, its ways,
   the command that checks types, its tags. rhc's programs are another
   (tests/runner/hslang.sml; docs/testing.md, *rhc's tests* there): a
   program of theirs may also be a directory with a main module in it, and
   their suite has a third directory, of programs that are only checked
   (`accept/NAME`). `tree` makes a suite's jobs. *)
structure Lang =
struct
  fun env (name, default) = case OS.Process.getEnv name of SOME v => if v = "" then default else v | NONE => default
  fun exists f = OS.FileSys.access (f, []) handle OS.SysErr _ => false
  fun read f = (let val s = TextIO.openIn f in TextIO.inputAll s before TextIO.closeIn s end) handle IO.Io _ => ""
  fun write (f, text) = let val s = TextIO.openOut f in TextIO.output (s, text); TextIO.closeOut s end
  (* with --accept, a golden file that differs is written, by one way only *)
  fun accept (writes, file, text) =
    if writes andalso !Run.accept then (write (file, text); SOME ("ACCEPTED", "wrote " ^ file)) else NONE
  fun firstLine s = case String.fields (fn c => c = #"\n") s of l :: _ => l | [] => ""
  (* the first line, with its end, as head -1 gives it *)
  fun headLine s = case CharVector.findi (fn (_, c) => c = #"\n") s of
                     SOME (i, _) => String.substring (s, 0, i + 1)
                   | NONE => s

  (* where two texts first differ, for a failure *)
  fun firstDifference (expected, actual) =
    let
      fun go (n, e :: es, a :: as') = if e = a then go (n + 1, es, as') else SOME (n, e, a)
        | go (n, e :: _, []) = SOME (n, e, "(nothing)")
        | go (n, [], a :: _) = SOME (n, "(nothing)", a)
        | go (_, [], []) = NONE
      fun lines s = String.fields (fn c => c = #"\n") s
    in
      case go (1, lines expected, lines actual) of
        SOME (n, e, a) => "\nfirst at line " ^ Int.toString n ^ ":\n  expected: " ^ e ^ "\n  actual:   " ^ a
      | NONE => ""
    end

  (* a program: its name, the file its compiler is given, and the path its
     siblings are named from (`.expected`, `.cargs`, ...): `tests/lang/NAME`
     for the file `tests/lang/NAME.sml`, and for a directory `NAME` with a
     main module in it, `NAME.expected` beside the directory *)
  type program = {name : string, src : string, base : string}

  (* the programs of a directory, by name: each file that ends with one of
     `suffixes`, and each directory with one of the files `mains` in it,
     the first that is there *)
  fun programsOf (dir, suffixes, mains) : program list =
    let
      val d = OS.FileSys.openDir dir
      fun one f =
        case List.find (fn s => String.isSuffix s f) suffixes of
          SOME s => let val n = String.substring (f, 0, size f - size s)
                    in SOME {name = n, src = dir ^ "/" ^ f, base = dir ^ "/" ^ n} end
        | NONE =>
            case List.find (fn m => exists (dir ^ "/" ^ f ^ "/" ^ m)) mains of
              SOME m => SOME {name = f, src = dir ^ "/" ^ f ^ "/" ^ m, base = dir ^ "/" ^ f}
            | NONE => NONE
      fun go acc = case OS.FileSys.readDir d of
                     NONE => acc
                   | SOME f => go (case one f of SOME p => p :: acc | NONE => acc)
      val found = go [] before OS.FileSys.closeDir d
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys : program list) =
            if #name y < #name x then y :: merge (x :: xs, ys) else x :: merge (xs, y :: ys)
      fun split (x :: y :: rest) = let val (a, b) = split rest in (x :: a, y :: b) end
        | split xs = (xs, [])
      fun sort [] = []
        | sort [x] = [x]
        | sort xs = let val (a, b) = split xs in merge (sort a, sort b) end
    in sort found end
    handle OS.SysErr _ => []

  (* the programs of a directory of Rune's, by name *)
  fun programs dir = List.map #name (programsOf (dir, [".sml"], []))


  (* ---- compilers and ways *)
  val stackCompiler = "stack"
  (* a compiler: its name, the command that compiles, from the root, and
     the tag of its programs of tests/errors *)
  val hosts = ["mlton", "smlnj-legacy", "smlnj32", "smlnj-dev", "polyml", "mlkit"]
  val selectedCompiler=env ("RUNE_SUITE_COMPILER","")
  val compilers =
    [(stackCompiler, "bin/rune-stack", "test"), ("register", "bin/rune", "test-register")]
    @ List.map (fn h => (h, "bin/rune-" ^ h ^ " --target=stack", "test-all")) hosts
    @ (if selectedCompiler="" then [] else [("suite","\"$RUNE_SUITE_COMPILER\"","suite-selected")])

  (* a way: its name, its compiler, its VM with the options before the
     program's, the tag of the make target it comes from, and the file of
     its expectations, if it has one (native code's tests/opt-skip.txt, the
     other machines' tests/portability-skip.txt) *)
  type way = {name : string, compiler : string, vm : string, tag : string, skip : string option}

  val gcStress = env ("GC_STRESS", "101")
  val small = " --gc-verify --heap-size 65536 --nursery 8192 --nursery-max 0"
  fun way (name, compiler, vm, tag) = {name = name, compiler = compiler, vm = vm, tag = tag, skip = NONE} : way
  (* as the Makefile's NATIVE_HOST: this machine runs native code (the
     native ways need bin/runevm-native, which a run makes) *)
  val native = case OS.Process.getEnv "NATIVE_HOST" of
                 SOME v => v = "yes"
               | NONE => let val u = Posix.ProcEnv.uname ()
                             fun f k = case List.find (fn (k', _) => k' = k) u of SOME (_, v) => v | NONE => ""
                         in f "sysname" = "Linux" andalso f "machine" = "x86_64" end
  val ways =
    [way ("test", stackCompiler, env ("RUNEVM", "bin/runevm-stack"), "test"),
     way ("register-gcbits", "register", "bin/runevm-gcbits", "test-heap"),
     way ("register-gcbits-stress", "register", "bin/runevm-gcbits --jit=all --gc-stress " ^ gcStress, "test-heap"),
     way ("register-cards", "register", "bin/runevm-cards", "test-heap"),
     way ("register-verify", "register", "bin/runevm" ^ small, "test-heap"),
     (* the length escape at 2 MiB (Makefile, bin/runevm-escape; the lifting-limits roadmap's M6): every engine
        and collector, an object of 2^21 elements or bytes or more taking the escape (rt.size_escape) *)
     way ("register-escape", "register", "bin/runevm-escape", "test-heap"),
     way ("register-escape-interp", "register", "bin/runevm-escape --jit=off", "test-heap"),
     way ("register-escape-jit", "register", "bin/runevm-escape --jit=all --jit-tier=2 --deopt-stress=97", "test-heap"),
     {name = "register-escape-nursery0", compiler = "register", vm = "bin/runevm-escape --nursery 0", tag = "test-heap",
      skip = SOME "tests/escape-skip.txt"},
     way ("register-escape-low-pause", "register", "bin/runevm-escape --gc low-pause" ^ small, "test-heap"),
     way ("register-escape-mark", "register", "bin/runevm-escape --old-space mark", "test-heap"),
     way ("register-escape-segfit", "register", "bin/runevm-escape --old-space segfit", "test-heap"),
     way ("register-escape-compact", "register", "bin/runevm-escape --gc throughput --gc-compact" ^ small, "test-heap"),
     way ("stack-escape", stackCompiler, "bin/runevm-stack-escape", "test-heap"),
     way ("register-gc-throughput", "register", "bin/runevm --gc throughput" ^ small, "test-gc"),
     way ("register-gc-low-pause", "register", "bin/runevm --gc low-pause" ^ small, "test-gc"),
     way ("gc-throughput", stackCompiler, "bin/runevm-stack --gc throughput" ^ small, "test-gc"),
     way ("gc-low-pause", stackCompiler, "bin/runevm-stack --gc low-pause" ^ small, "test-gc"),
     way ("register-gc-low-pause-stress", "register",
          "bin/runevm --gc low-pause --jit=all --nursery 4096 --nursery-max 0 --gc-stress " ^ gcStress, "test-gc"),
     way ("register-gc-low-pause-cycles", "register",
          "bin/runevm --gc low-pause --gc-verify --nursery 65536 --gc-stress " ^ gcStress ^ " --gc-stress-cycles", "test-gc"),
     way ("gc-low-pause-cycles", stackCompiler,
          "bin/runevm-stack --gc low-pause --gc-verify --nursery 65536 --gc-stress " ^ gcStress ^ " --gc-stress-cycles", "test-gc"),
     way ("register-gc-throughput-compact", "register", "bin/runevm --gc throughput --gc-compact" ^ small, "test-gc"),
     way ("register-gc-low-pause-compact", "register", "bin/runevm --gc low-pause --gc-compact" ^ small, "test-gc"),
     way ("register", "register", "bin/runevm", "test-register"),
     way ("register-jit", "register", "bin/runevm --jit=all", "test-register-jit"),
     way ("register-opt", "register", "bin/runevm --jit=all --jit-tier=2", "test-register-jit"),
     (* returning by ret (docs/plans/native-frames.md, M7) *)
     way ("register-callret", "register", "bin/runevm --jit=all --jit-tier=2 --jit-returns=call", "test-register-jit")]
    @ List.map (fn h => way ("host-" ^ h, h, "bin/runevm-stack", "test-all")) hosts
    @ (if native then
         [{name = "native", compiler = stackCompiler, vm = "bin/runevm-native", tag = "test-native", skip = SOME "tests/opt-skip.txt"},
          {name = "native-cycles", compiler = stackCompiler,
           vm = "bin/runevm-native --gc low-pause --nursery 4096 --gc-stress " ^ gcStress ^ " --gc-stress-cycles",
           tag = "test-native", skip = SOME "tests/opt-skip.txt"}]
       else [])
    @ [way ("stress-stack", stackCompiler, "bin/runevm-stack --nursery 0 --gc-stress " ^ gcStress, "test-stress"),
       way ("stress-register", "register", "bin/runevm --nursery 0 --gc-stress " ^ gcStress, "test-stress"),
       way ("stress-jit", "register", "bin/runevm --jit=all --nursery 4096 --nursery-max 0 --gc-stress " ^ gcStress, "test-stress"),
       way ("stress-opt", "register", "bin/runevm --jit=all --jit-tier=2 --nursery 4096 --nursery-max 0 --gc-stress " ^ gcStress, "test-stress"),
       way ("stress-jit-cycles", "register", "bin/runevm --gc low-pause --jit=all --nursery 4096 --gc-stress " ^ gcStress ^ " --gc-stress-cycles", "test-stress"),
       way ("stress-opt-cycles", "register", "bin/runevm --gc low-pause --jit=all --jit-tier=2 --nursery 4096 --gc-stress " ^ gcStress ^ " --gc-stress-cycles", "test-stress"),
       way ("register-asan", "register", "bin/runevm-asan", "test-register-asan"),
       way ("register-asan-jit", "register", "bin/runevm-asan --jit=all", "test-register-asan"),
       way ("register-asan-opt", "register", "bin/runevm-asan --jit=all --jit-tier=2", "test-register-asan"),
       way ("register-asan-deopt", "register", "bin/runevm-asan --jit=all --jit-tier=2 --deopt-stress=1", "test-register-asan")]
    @ (if native then
         [{name = "native-stress", compiler = stackCompiler, vm = "bin/runevm-native --gc-stress " ^ gcStress,
           tag = "test-native-stress", skip = SOME "tests/opt-skip.txt"},
          {name = "native-asan", compiler = stackCompiler, vm = "bin/runevm-native",
           tag = "test-native-asan", skip = SOME "tests/opt-skip.txt"}]
       else [])
    (* the VMs of other machines (make test-portability), which are not
       make check's: a 32-bit x86, a big-endian PowerPC and an aarch64 under
       qemu, each also with a cycle of incremental marking always under way *)
    @ List.concat (List.map (fn (name, compiler, vm) =>
                               let val cycles = " --gc low-pause --gc-stress " ^ gcStress ^ " --gc-stress-cycles"
                               in
                                 {name = "port-" ^ name, compiler = compiler, vm = vm, tag = "test-portability",
                                  skip = SOME "tests/portability-skip.txt"}
                                 :: (if String.isSuffix "aarch64" vm then []
                                     else [{name = "port-" ^ name ^ "-cycles", compiler = compiler, vm = vm ^ cycles,
                                            tag = "test-portability", skip = SOME "tests/portability-skip.txt"}])
                               end)
                            [("stack32", stackCompiler, "bin/runevm-stack32"), ("stack-ppc64", stackCompiler, "bin/runevm-stack-ppc64"),
                             ("32", "register", "bin/runevm32"), ("ppc64", "register", "bin/runevm-ppc64"),
                             ("aarch64", "register", "bin/runevm-aarch64")])
    @ (if selectedCompiler="" then [] else
         [{name="suite",compiler="suite",vm="",tag="suite-selected",
           skip=case OS.Process.getEnv "RUNE_SUITE_SKIP" of SOME path => if path="" then NONE else SOME path | NONE => NONE}])



  (* ---- suites *)
  (* a compiler: its name, the command that compiles, from the root, and
     the tag of its refused programs *)
  type compiler = string * string * string

  (* a suite of programs (the header): where they are, who compiles and
     runs them, and the tags of their jobs.
     - `group`: the group its jobs are in; "" for Rune's, whose are
       `compile/...`, `errors/...` and `lang/...`;
     - `lang`, `errors`, `accept`: the directory of the programs compiled
       and run, of those refused, and of those only checked, if it has one;
     - `suffixes`, `mains`: what a program's file ends with, and the main
       modules a directory may have to be a program (`programsOf`);
     - `compilers`, `errorCompilers`: who compiles the programs, and who
       the refused ones;
     - `out`: where a compiler's bytecode goes, as the shell names it;
       `binary`: a program's file there, by its name (NAME.rbc for Rune's;
       NAME/prog.rbc for rhc's, whose getProgName is the file's base name);
       `scratch`: where, under the run's directory, the other files go;
     - `writer`, `writerWay`: the compiler and the way whose output
       --accept writes;
     - `typecheck`: the command that checks a program without compiling it;
     - `stackDone`: whether `compile/stack-done` waits for the stack
       compiler's bytecode, which test-opt and test-native read;
     - `components`, the components each part tests (`compile/C`,
       `errors/C`, `lang/WAY`, `typecheck`, `accept`), the tags of each
       part (of a compiler's compiles, by its name), what a compiler and a
       way need, and which programs bin/rune-suite selects;
     - `pending`: why a program's jobs are listed and not run, if they are
       (rhc's, while the rows they test are Planned: tests/runner/hsconformance.sml);
     - `requires`: the capabilities a program's job of a kind (`compile/C`,
       `lang/WAY`, ...) runs only with, which a run without them skips
       (rhc's runs of a permission refusal, NAME.err.perm: unprivileged) *)
  type suite =
    {group : string, lang : string, errors : string, accept : string option,
     suffixes : string list, mains : string list, compilers : compiler list, errorCompilers : compiler list,
     ways : way list,
     out : string -> string, binary : string -> string, scratch : string, writer : string, writerWay : string,
     typecheck : string option, stackDone : bool, components : string -> string list,
     compileTags : string -> string list, errorTags : compiler -> string list, typecheckTags : string list,
     wayTags : way -> string list,
     needs : string -> Run.command Test.tree -> Run.command Test.tree,
     wayNeeds : way -> Run.command Test.tree -> Run.command Test.tree,
     selected : string -> string -> bool, pending : program -> string option,
     requires : string -> program -> string list,
     programTags : string -> program -> string list}

  (* a job's path in a suite's group *)
  fun path (s : suite) p = if #group s = "" then p else #group s ^ "/" ^ p

  (* ---- the commands *)
  val tz = "TZ='NST3:30NDT,M3.2.0,M11.1.0'; export TZ; "
  fun rbcDir compiler =
    if compiler = stackCompiler then "\"$RUNE_TEST_ROOT\"/tests/out" else "\"$RUNE_TEST_RUN\"/c/" ^ compiler
  fun rbc (s : suite) (compiler, name) = #out s compiler ^ "/" ^ #binary s name
  (* the directory rbc's file is in, which a compile makes *)
  fun rbcIn (s : suite) (compiler, name) =
    case OS.Path.dir (#binary s name) of "" => #out s compiler | d => #out s compiler ^ "/" ^ d
  (* a sibling's words, as $(cat FILE) gives them, or nothing *)
  fun words file =
    if exists file then " $(cat \"$RUNE_TEST_ROOT\"/" ^ file ^ ")" else ""

  fun shell (script, dir, timeout, memory, after, judge) =
    {program = "/bin/sh", args = ["sh", "-c", script], env = NONE, dir = dir, stdin = NONE,
     timeout = Time.fromSeconds timeout, cap = 0, cpus = 1, memory = memory, pools = [], exclusive = false,
     after = after, judge = judge} : Run.command

  (* whether a compiler's output is what --accept writes *)
  fun writes (s : suite) compiler =
    compiler = #writer s orelse (compiler="suite" andalso env ("RUNE_SUITE_UPDATE","0")="1")

  val compileJudge = LangChecks.compileJudge

  fun compile (s : suite) (compiler, command) (p : program) =
    Test.it (#name p)
      (shell (tz ^ "mkdir -p " ^ rbcIn s (compiler, #name p) ^ " && exec " ^ command ^ words (#base p ^ ".cargs")
              ^ " " ^ #src p ^ " -o " ^ rbc s (compiler, #name p),
              SOME ".", 600, 300, [], compileJudge (writes s compiler, #base p)))

  val errorJudge = LangChecks.errorJudge

  fun error (s : suite) (compiler, command) (p : program) =
    let val dir = "\"$RUNE_TEST_RUN\"/" ^ #scratch s ^ "e/" ^ compiler
    in
      Test.it (#name p)
        (shell (tz ^ "mkdir -p " ^ dir ^ " && exec " ^ command ^ words (#base p ^ ".cargs")
                ^ " " ^ #src p ^ " -o " ^ dir ^ "/" ^ #name p ^ ".rbc",
                SOME ".", 600, 300, [], errorJudge (writes s compiler, #base p)))
    end

  (* a program checked by the suite's command with its .cargs (for Rune's,
     bin/rune --typecheck-only: `lang/typecheck/NAME`,
     `errors/typecheck/NAME`; LangChecks.typecheckJudge), judged as one the
     compile `accepts` or not *)
  fun typecheck (command, accepts) (p : program) =
    Test.needs (case String.tokens Char.isSpace command of c :: _ => if String.isPrefix "bin/" c then [c] else [] | [] => [])
      (Test.it (#name p)
        (shell (tz ^ "exec " ^ command ^ words (#base p ^ ".cargs") ^ " " ^ #src p,
                SOME ".", 600, 300, [], LangChecks.typecheckJudge (accepts, #base p))))

  (* the expected exit status of a program *)
  val expectedCode = LangChecks.expectedCode
  val runJudge = LangChecks.runJudge

  fun run (s : suite) (w : way) (p : program) =
    let
      val name = #name p
      val base = #base p
      val vm = if #name w="suite" then "\"$RUNE_SUITE_VM\"" else "\"$RUNE_TEST_ROOT\"/" ^ #vm w
      val program = rbc s (#compiler w, name)
      val runIt = vm ^ " --checked" ^ words (base ^ ".vmargs") ^ " " ^ program ^ words (base ^ ".args")
      val restore =
        if exists (base ^ ".restore") then
          "; code=$?; if [ -f tests/out/" ^ name ^ ".img ]; then " ^ vm ^ words (base ^ ".restorevmargs")
          ^ " --restore tests/out/" ^ name ^ ".img"
          ^ (if exists (base ^ ".restoreargs") then " --" ^ words (base ^ ".restoreargs") else "")
          ^ " < /dev/null > restored 2> restored.err; echo $? > restored.code; fi; exit $code"
        else ""
      val asanEnv = if #name w = "native-asan" then
        "RUNEOPT_RUNTIME=\"$RUNE_TEST_ROOT/build/asan\"; RUNEOPT_CC=\"$RUNE_TEST_ROOT/build/asan/cc\"; "
        ^ "RUNEOPT_CACHE=\"$RUNE_TEST_RUN/native-asan-cache\"; export RUNEOPT_RUNTIME RUNEOPT_CC RUNEOPT_CACHE; " else ""
      (* tests/out for what it writes at fixed paths, and the suite's
         directory for what it reads *)
      val parent = OS.Path.dir (#lang s)
      val start = tz ^ asanEnv ^ "mkdir -p tests/out" ^ (if parent = "tests" then "" else " " ^ parent)
                  ^ " && ln -sfn \"$RUNE_TEST_ROOT\"/" ^ #lang s ^ " " ^ #lang s ^ " && "
      val isHost = List.exists (fn h => h = #compiler w) hosts
      (* the host compilers' bytes that are the stack compiler's: the stack
         way's run, which this one waits for *)
      val same =
        if isHost then "if cmp -s " ^ program ^ " " ^ rbc s (stackCompiler, name) ^ "; then : > same; exit 0; fi; " else ""
      val script = start ^ same ^ (if restore = "" then "exec " ^ runIt else runIt ^ restore)
      val stdin = if exists (base ^ ".stdin") then SOME (base ^ ".stdin") else NONE
      val after = path s ("compile/" ^ #compiler w ^ "/" ^ name)
                  :: (if isHost then [path s ("compile/" ^ stackCompiler ^ "/" ^ name), path s ("lang/test/" ^ name)] else [])
                  @ (if #tag w = "test-register-asan" then ["native/prepare/asan"]
                     else if #tag w = "test-native-asan" then ["native/prepare/native-asan"] else [])
    in
      Test.it name
        ({program = "/bin/sh", args = ["sh", "-c", script], env = NONE, dir = NONE, stdin = stdin,
          timeout = Time.fromSeconds 900, cap = 0, cpus = 1, memory = if isSome (#skip w) then 300 else 100, pools = [],
          exclusive = false, after = after,
          judge = runJudge (#name w = #writerWay s orelse (#name w="suite" andalso env ("RUNE_SUITE_UPDATE","0")="1"), base)}
         : Run.command)
    end

  (* ---- the tree *)
  fun selectedName kind name = if selectedCompiler="" then true else
       let val one=env ("RUNE_SUITE_ONE","")
           val category=env ("RUNE_SUITE_KIND","")
       in String.isSubstring (env ("RUNE_SUITE_FILTER","")) name
            andalso (one="" orelse (one=name andalso (category="" orelse category=kind))) end
  val langPrograms = List.filter (selectedName "lang") (programs "tests/lang")
  val errorPrograms = List.filter (selectedName "errors") (programs "tests/errors")
  (* the programs native code does not run (docs/testing.md, Expectations) *)
  val optSkip = Expectations.read "tests/opt-skip.txt"
  val portabilitySkip = Expectations.read "tests/portability-skip.txt"
  fun expectationsOf file = if file = "tests/opt-skip.txt" then optSkip else if file="tests/portability-skip.txt" then portabilitySkip else Expectations.read file
  fun selectedSkip name = case OS.Process.getEnv "RUNE_SUITE_SKIP" of NONE => NONE | SOME file =>
        List.find (fn row : Expectations.line => List.exists (fn kind => kind= #category row)
                      ["HOST-ABSENT","XC1-NA","XC2-NA","UNTESTED","UNSUPPORTED"] andalso Expectations.glob (#path row,name)) (Expectations.read file)

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
  (* the components a part of Rune's suite tests besides its programs':
     the compiler's compiles and checks, another host's, and a way's VM,
     collector, JIT or native back end (docs/testing.md, Components) *)
  fun wayComponent way =
    let
      fun starts ps = List.exists (fn p => String.isPrefix p way) ps
      fun one ws = List.exists (fn w => w = way) ws
    in
      if starts ["host-"] then "hosts"
      else if one ["typecheck"] then "compiler"
      else if starts ["native"] then "opt-native"
      else if starts ["port-stack"] then "runtime/stack"
      else if starts ["port-"] then "runtime/register"
      else if starts ["gc-", "register-gc", "register-cards"]
              orelse one ["register-escape-compact", "register-escape-low-pause", "register-escape-mark",
                          "register-escape-nursery0", "register-escape-segfit"] then "runtime/gc"
      else if starts ["register-jit", "register-opt", "register-escape-jit", "stress-jit", "stress-opt",
                      "register-asan-jit", "register-asan-opt", "register-asan-deopt"] then "runtime/jit"
      else if starts ["register", "stress-register"] then "runtime/register"
      else "runtime/stack"
    end
  fun runeComponents kind =
    "lang" ::
    (case String.fields (fn c => c = #"/") kind of
       ["lang", way] => [wayComponent way]
     | [_, c] => [if List.exists (fn h => h = c) hosts then "hosts" else "compiler"]
     | _ => ["compiler"])
  (* a host's suite (D6 of docs/plans/testing/testing-time.md; docs/testing.md,
     Hosts): its compiles, refusals and way of tests/lang and tests/errors,
     tagged host:HOST and nightly, not check, so that make check and the
     levels milestone and campaign need no compiler but Rune's; make
     check-hosts runs them *)
  fun isHost c = List.exists (fn h => h = c) hosts
  fun hostTags h = ["nightly", "host:" ^ h]
  fun tier c = if isHost c then hostTags c else ["check"]
  (* a compiler's programs need it built, and a host's compiler the host *)
  fun compilerTarget compiler =
    if compiler = stackCompiler then SOME "bin/rune-stack"
    else if compiler = "register" then SOME "bin/rune"
    else if List.exists (fn h => h = compiler) hosts then SOME ("bin/rune-" ^ compiler)
    else NONE
  fun needs compiler t =
    let val t = case compilerTarget compiler of SOME c => Test.needs [c] t | NONE => t
    in if isHost compiler then Test.requires [compiler] t else t end
  fun extraTags tag = (if tag = "test-heap" then ["layout"] else [])
                      @ (if tag = "test-portability" then ["portability", "vm", "nightly"]
                         else if tag = "test-stress" orelse tag = "test-register-asan" then ["vm", "nightly"]
                         else if tag = "test-native-stress" orelse tag = "test-native-asan" then ["nightly"] else [])
  (* a way of another machine is not make check's, and one under qemu needs qemu *)
  fun portable (w : way) = #tag w = "test-portability"
  (* the ways that verify the heap at every collection or collect every
     101 allocations, and the programs that allocate hundreds of MB on
     purpose: such a program runs in those ways nightly, and in make check in
     the others (tests/lang/gc-nightly.txt; the testing-time roadmap's E6) *)
  val gcWays = ["register-verify", "register-escape-low-pause", "register-escape-compact", "register-gc-throughput",
                "register-gc-low-pause", "gc-throughput", "gc-low-pause", "register-gc-low-pause-stress",
                "register-gc-low-pause-cycles", "gc-low-pause-cycles", "register-gc-throughput-compact",
                "register-gc-low-pause-compact"]
  val gcNightly =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of n :: _ => if String.isPrefix "#" n then NONE else SOME n | [] => NONE)
      (String.fields (fn c => c = #"\n") (let val i = TextIO.openIn "tests/lang/gc-nightly.txt" in TextIO.inputAll i before TextIO.closeIn i end
                                         handle IO.Io _ => ""))
  fun isGcWay (w : way) = List.exists (fn n => n = #name w) gcWays
  fun wayTags (w : way) =
    (if List.exists (fn tag => tag = #tag w)
        ["test-portability", "test-stress", "test-register-asan", "test-native-stress", "test-native-asan"]
        orelse isGcWay w
     then [] else tier (#compiler w)) @ [#tag w] @ extraTags (#tag w)
  (* a program's own tier in a way of gcWays: nightly where it is listed
     (and the campaign's, the level above make check's, for the testing-time
     roadmap's M4) *)
  fun gcTier kind (p : program) =
    if List.exists (fn n => kind = "lang/" ^ n) gcWays
    then (if List.exists (fn n => n = #name p) gcNightly then ["nightly", "campaign-only"] else ["check"])
    else []
  fun wayNeeds (w : way) t =
    let
      (* its VM, the first word of its command, made where it is the tree's;
         native code's ways run what runeopt makes, over the runtime of
         build/asan for the sanitizer's *)
      val vm = case String.tokens Char.isSpace (#vm w) of v :: _ => v | [] => ""
      val made = (if String.isPrefix "bin/" vm then [vm] else [])
                 @ (if String.isPrefix "native" (#name w) then ["bin/runeopt", "bin/runeopt-templates"] else [])
                 @ (if #name w = "native-asan" then ["build/asan/librune.a"] else [])
      val t = Test.needs made t
    in
      if portable w andalso (String.isSubstring "ppc64" (#vm w) orelse String.isSubstring "aarch64" (#vm w))
      then Test.requires ["qemu"] t else t
    end
  (* the tags of a compiler's programs of tests/errors *)
  fun errorTags (c, _, tag) =
    tier c @ [tag]
    @ (if c = stackCompiler then ["test-stress", "test-native-stress", "test-native-asan", "nightly", "vm"]
       else if c = "register" then ["test-stress", "test-register-asan", "nightly", "vm"] else [])
    @ extraTags tag @ (if tag = "test" then ["quick"] else [])

  (* the tier quick (docs/testing.md, The tier quick): the stack way's run
     of each program but these, over quick's 5 s of CPU a test
     (rt.size_escape, 9.1 s in make quick of 2026-12-12) *)
  val notQuick = ["rt.size_escape"]
  fun programTiers kind (p : program) =
    gcTier kind p
    @ (if kind = "lang/test" andalso not (List.exists (fn n => n = #name p) notQuick) then ["quick"] else [])

  (* the jobs of a suite: `compile/COMPILER/NAME`, `errors/COMPILER/NAME`,
     `lang/WAY/NAME`, with `errors/typecheck/NAME` and `lang/typecheck/NAME`
     where it has a command that checks types, and `accept/NAME` where it
     has programs that are only checked *)
  fun tree (s : suite) =
    let
      fun programsIn (dir, kind) =
        List.filter (fn p => #selected s kind (#name p)) (programsOf (dir, #suffixes s, #mains s))
      val langPrograms = programsIn (#lang s, "lang")
      val errorPrograms = programsIn (#errors s, "errors")
      fun componentTags kind = List.map (fn c => "component:" ^ c) (#components s kind)
      fun held p t = case #pending s p of SOME why => Test.pending why t | NONE => t
      (* a program's job of a kind (compile/C, errors/C, errors/typecheck,
         lang/WAY, lang/typecheck, accept), with the program's own tags: a
         suite whose groups carry no tier gives each program its own *)
      fun job kind p t =
        tagged (#programTags s kind p) (held p (case #requires s kind p of [] => t | cs => Test.requires cs t))
      (* the programs checked with the suite's command; not for a compiler
         of bin/rune-suite's *)
      fun typecheckTests accepts programs =
        case #typecheck s of
          SOME command =>
            if selectedCompiler <> "" then []
            else [tagged (#typecheckTags s @ componentTags "typecheck")
                    (Test.describe "typecheck"
                       (List.map (fn p => job (if accepts then "lang/typecheck" else "errors/typecheck") p (typecheck (command, accepts) p))
                                 programs))]
        | NONE => []
      val accepted =
        case (#accept s, #typecheck s) of
          (SOME dir, SOME command) =>
            [tagged (#typecheckTags s @ componentTags "accept")
               (Test.describe "accept" (List.map (fn p => job "accept" p (typecheck (command, true) p)) (programsIn (dir, "accept"))))]
        | _ => []
    in
      Test.describe (#group s)
        ([Test.describe "compile"
            (List.map (fn (c, command, _) =>
                         #needs s c (tagged (#compileTags s c @ componentTags ("compile/" ^ c)) (Test.describe c (List.map (fn p => job ("compile/" ^ c) p (compile s (c, command) p)) langPrograms))))
                      (#compilers s)
             @ (if #stackDone s then
                  [tagged (#compileTags s stackCompiler @ componentTags "compile")
                     (Test.it "stack-done"
                        (shell ("true", SOME ".", 60, 10, List.map (fn p => path s ("compile/" ^ stackCompiler ^ "/" ^ #name p)) langPrograms,
                                Run.exitZero)))]
                else [])),
          Test.describe "errors"
            (List.map (fn (c as (name, command, _)) =>
                         #needs s name (tagged (#errorTags s c @ componentTags ("errors/" ^ name))
                           (Test.describe name (List.map (fn p => job ("errors/" ^ name) p (if name<>"suite" then error s (name,command) p else
                                                             case selectedSkip (#name p) of
                                                               SOME row => Test.pending (Expectations.describe row) (error s (name,command) p)
                                                             | NONE => error s (name,command) p)) errorPrograms))))
                      (#errorCompilers s)
             @ typecheckTests false errorPrograms),
          Test.describe "lang"
            (List.map (fn w => #wayNeeds s w (#needs s (#compiler w) (tagged (#wayTags s w @ componentTags ("lang/" ^ #name w))
                                 (Test.describe (#name w)
                                    (List.map (fn p => job ("lang/" ^ #name w) p (
                                                 case (if #name w="suite" then selectedSkip (#name p) else Option.mapPartial (fn f => Expectations.skipped (expectationsOf f, {way = #name w, path = #name p})) (#skip w)) of
                                                   SOME l => Test.pending (#category l ^ ": " ^ #reason l) (run s w p)
                                                 | NONE => run s w p))
                                              langPrograms)))))
                      (#ways s)
             @ typecheckTests true langPrograms)]
         @ accepted)
    end

  (* Rune's programs: tests/lang and tests/errors *)
  val rune : suite =
    {group = "", lang = "tests/lang", errors = "tests/errors", accept = NONE,
     suffixes = [".sml"], mains = [], compilers = compilers, errorCompilers = compilers, ways = ways,
     out = rbcDir, binary = fn name => name ^ ".rbc", scratch = "", writer = stackCompiler, writerWay = "test",
     typecheck = SOME "bin/rune --typecheck-only", stackDone = true, components = runeComponents,
     compileTags = tier, errorTags = errorTags, typecheckTags = ["check", "test"],
     wayTags = wayTags, needs = needs, wayNeeds = wayNeeds, selected = selectedName, pending = fn _ => NONE,
     requires = fn _ => fn _ => [], programTags = programTiers}

  fun tests () = tree rune
end
