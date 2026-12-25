(* The tests of the runtime's state (docs/runtime.md, The process's state):
   that what is the process's is on a reviewed list and nothing else is
   (census: tests/runtime/state.sml, state.tsv), and that several VMs of one
   process, each on a thread, do what one alone does (copies: runevm
   --copies N, runtime/copies.h).

   A program of copies is one of examples/benchmarks that shares nothing and
   makes much: each copy's result is the expected one, its status and counts
   are the other copies', and the counts are those of one VM alone where the
   run is not too long for a second one. *)
structure VMState =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun protect f () = f () handle Failed why => say ("FAIL " ^ why ^ "\n") | WindowsDir.Unavailable why => say ("FAIL " ^ why ^ "\n")
  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  (* ---- the programs, with the size a run is asked for and its result *)
  type program = {name : string, sources : string list}
  val programs : program list =
    [{name = "pidigits", sources = []}, {name = "zebra", sources = []}, {name = "logic", sources = []},
     {name = "binary-trees", sources = ["shared/binary-tree.sml"]}]
  type run = {id : string, program : string, size : string, result : string, options : string list}
  val throughput = ["--gc-verify", "--gc", "throughput", "--nursery", "1048576", "--nursery-max", "1048576"]
  val lowPause = ["--gc-verify", "--gc", "low-pause", "--nursery", "1048576"]
  fun ways (program, whole, verified) =
    let fun run (id, (size, result), options) = {id = program ^ "-" ^ id, program = program, size = size, result = result, options = options}
    in [run ("verify-throughput", verified, throughput), run ("verify-low-pause", verified, lowPause),
        run ("jit-off", whole, ["--jit=off"]), run ("jit-all", whole, ["--jit=all"])] end
  fun pidigits (size, result) =
    let fun run (id, options) = {id = "pidigits-" ^ id, program = "pidigits", size = size, result = result, options = options}
    in [run ("gmp", ["--intinf=auto"]), run ("sml", ["--intinf=sml"])] end
  (* the fourteen that the roadmap's prototype ran (concurrent-runtime.md, E1) *)
  val long : run list =
    pidigits ("100", "1116")
    @ ways ("zebra", ("500", "1671000"), ("500", "1671000")) @ ways ("logic", ("10", "10"), ("10", "10"))
    @ ways ("binary-trees", ("18", "1048575 66759344 524287"), ("18", "1048575 66759344 524287"))
  (* and the same of a few seconds each, which collect too *)
  val short : run list =
    pidigits ("50", "552")
    @ ways ("zebra", ("10", "33420"), ("10", "33420")) @ ways ("logic", ("1", "1"), ("1", "1"))
    @ ways ("binary-trees", ("14", "65535 3123888 32767"), ("16", "262143 14592688 131071"))

  fun compiled (dir, target, name) =
    let
      val {sources, ...} = valOf (List.find (fn p : program => #name p = name) programs)
      val rbc = dir ^ "/" ^ name ^ ".rbc"
      val files = List.map (fn f => "examples/benchmarks/" ^ f)
                           (["shared/input.sml"] @ sources @ [name ^ "/benchmark.sml", "shared/main.sml"])
    in
      need (exec {cmd = [fromRoot "bin/rune", "--target=" ^ target, "-o", rbc] @ files, dir = SOME root, stdin = "",
                  stdout = dir ^ "/compile.log", stderr = dir ^ "/compile.log", timeout = 300} = 0,
            name ^ " does not compile: " ^ firstNonEmpty (dir ^ "/compile.log"));
      rbc
    end

  (* the counts of the line of a run's standard error that begins with
     `start`: "N instructions, N bytes, N objects ..." *)
  fun counted (start, err) =
    Option.map (fn l => String.extract (l, size start, NONE))
               (List.find (String.isPrefix start) (lines (String.translate (fn #"\r" => "" | c => str c) err)))

  (* n copies of a run on a VM, and then one VM alone where asked. A VM for
     Windows runs on Windows' disk. *)
  fun copies {vm, target, n, alone, long = isLong} id () =
    let
      val runs = if isLong then long else short
      val {program, size, result, options, ...} =
        case List.find (fn r : run => #id r = id) runs of SOME r => r | NONE => raise Failed ("no run " ^ id)
      val place = OS.Path.file vm ^ (if isLong then "-long/" else "/") ^ id
      val dir = run ^ "/vm-state/" ^ place
      val windows = String.isSuffix ".exe" vm
      val stage = if windows then WindowsDir.directory () ^ "/vm-state/" ^ place else dir
      val () = (rmTree dir; mkdirs dir)
      val () = if windows then (rmTree stage; mkdirs stage) else ()
      val rbc = compiled (dir, target, program)
      val () = if windows then MatrixLoad.copy (rbc, stage ^ "/" ^ OS.Path.file rbc) else ()
      val rbc = OS.Path.file rbc
      val () = write (stage ^ "/in", program ^ "\n" ^ size ^ "\n" ^ result ^ "\n")
      val program = if windows then WindowsDir.program (WindowsDir.directory ()) (fromRoot vm) else fromRoot vm
      fun go (name, args, stdin) =
        let
          val stdout = dir ^ "/" ^ name ^ ".out" and stderr = dir ^ "/" ^ name ^ ".err"
          fun start () = exec {cmd = program :: args, dir = SOME stage, stdin = stdin, stdout = stdout, stderr = stderr, timeout = 1500}
          val status = if windows then WindowsDir.reached (id ^ "/" ^ name) (stdout, stderr) start else start ()
        in need (status = 0, name ^ ": exit " ^ Int.toString status ^ ": " ^ firstNonEmpty stderr) end
      val () = go ("copies", ["--copies", Int.toString n, "--copies-in", "in", "--copies-out", "copy"] @ options @ [rbc], "")
      fun output i = read (stage ^ "/copy." ^ Int.toString i)
      fun one i = need (List.exists (fn l => l = "RESULT " ^ result) (lines (output i)),
                        "copy " ^ Int.toString i ^ " does not give RESULT " ^ result ^ ": " ^ output i)
      val () = List.app one (List.tabulate (n, fn i => i))
    in
      case counted ("runevm: " ^ Int.toString n ^ " copies alike: status 0, ", read (dir ^ "/copies.err")) of
        NONE => raise Failed ("the copies are not alike: " ^ read (dir ^ "/copies.err"))
      | SOME counts =>
          if not alone then ()
          else if windows then
            (* the copy alone: another's reads of a pipe from this side come in other parts *)
            (go ("alone", ["--copies", "1", "--copies-in", "in", "--copies-out", "alone"] @ options @ [rbc], "");
             need (read (stage ^ "/alone.0") = output 0, "a copy prints what a VM alone does not");
             case counted ("runevm: 1 copies alike: status 0, ", read (dir ^ "/alone.err")) of
               SOME one => need (one = counts, "a VM alone counts " ^ one ^ ", and a copy " ^ counts)
             | NONE => raise Failed "a VM alone gives no counts")
          else
            (go ("alone", "--count" :: options @ [rbc], stage ^ "/in");
             need (read (dir ^ "/alone.out") = output 0, "a copy prints what a VM alone does not");
             case counted ("runevm: count: ", read (dir ^ "/alone.err")) of
               SOME one => need (String.isPrefix one counts, "a VM alone counts " ^ one ^ ", and a copy " ^ counts)
             | NONE => raise Failed "a VM alone gives no counts")
    end

  (* ---- the census *)
  (* what is read, and the targets that make it where they are others *)
  val linuxFiles = ["bin/runevm", "bin/runevm-stack", "build/librunevm.a"]
  val windowsFiles = ["bin/runevm.exe", "bin/runevm-stack.exe", "bin/runevm32.exe", "bin/runevm-stack32.exe"]
  val otherFiles = ["bin/runevm32", "bin/runevm-stack32", "bin/runevm-aarch64.bin", "bin/runevm-ppc64.bin", "bin/runevm-stack-ppc64.bin"]
  val otherTargets = ["bin/runevm", "bin/runevm32", "bin/runevm-stack32", "bin/runevm-aarch64", "bin/runevm-ppc64", "bin/runevm-stack-ppc64"]
  fun census (name, system, files) () =
    let
      val dir = run ^ "/vm-state/" ^ name
      val () = (rmTree dir; mkdirs dir)
      val program = dir ^ "/state.rbc"
      fun ran (cmd, name) = exec {cmd = cmd, dir = SOME root, stdin = "", stdout = dir ^ "/" ^ name, stderr = dir ^ "/" ^ name ^ ".err", timeout = 300}
      val () = need (ran ([fromRoot "bin/rune", "--library", "binary", "--library", "unicode", "--library", "digest", "--library", "binfmt",
                           "tests/runtime/state.sml", "-o", program], "compile") = 0,
                     "tests/runtime/state.sml does not compile: " ^ firstNonEmpty (dir ^ "/compile.err"))
      fun judge (list, files, name) = ran ([fromRoot "bin/runevm", program, list, "runtime"] @ files, name)
      val status = judge ("tests/runtime/state.tsv", files, "census")
      val () = say (read (dir ^ "/census"))
      val () = need (status = 0 orelse String.isSubstring "FAIL " (read (dir ^ "/census")), "the census: " ^ firstNonEmpty (dir ^ "/census.err"))
      (* a variable that is not on the list fails, and so does a line that
         names none: the list without its last line, and with one more *)
      val text = read (fromRoot "tests/runtime/state.tsv")
      val rows = List.filter (fn l => l <> "" andalso not (String.isPrefix "#" l)) (lines text)
      fun field (l, i) = List.nth (String.fields (fn c => c = #"\t") l, i)
      val some = case List.find (fn l => field (l, 2) = system) rows of SOME l => l | NONE => raise Failed ("no line for " ^ system)
      fun planted (name, list, want) =
        (write (dir ^ "/" ^ name ^ ".tsv", String.concatWith "\n" list ^ "\n");
         need (judge (dir ^ "/" ^ name ^ ".tsv", files, name) <> 0 andalso String.isSubstring want (read (dir ^ "/" ^ name)),
               "the census does not fail for " ^ name ^ ": " ^ firstNonEmpty (dir ^ "/" ^ name)))
    in
      if status <> 0 then ()
      else
        (planted ("missing", List.filter (fn l => l <> some) rows, "has the variable " ^ field (some, 1));
         planted ("stale", rows @ ["intinf.c\tno_such_variable\t" ^ system ^ "\tatomic\tPlanted."], "has no variable no_such_variable"))
    end

  (* ---- the inventory *)
  fun ourselves (name, args, needs, seconds, memory, cpus) =
    Test.needs ("bin/rune-test" :: "bin/rune" :: needs)
      (Test.it name {program = fromRoot "bin/rune-test", args = "rune-test" :: args, env = NONE, dir = NONE, stdin = NONE,
                     timeout = Time.fromSeconds seconds, cap = 0, cpus = cpus, memory = memory, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)
  fun some ids = List.filter (fn r : run => List.exists (fn id => id = #id r) ids) short
  (* what takes more than four seconds of CPU, which the level milestone is without *)
  fun costly (r : run) = List.exists (fn id => id = #id r) ["logic-verify-throughput", "logic-verify-low-pause", "logic-jit-off"]
  fun of' (sort, vm, runs, memory) =
    List.map (fn r : run => ourselves (#id r ^ (if sort = "windows32" then "-32" else if sort = "windows-stack" then "-stack" else ""), ["vm-state-copies", sort, #id r], [vm], 3600, memory, 2)) runs
  fun tree () =
    tagged ["component:runtime"] (Test.describe "vm-state"
      [Test.tag "check" (ourselves ("census", ["vm-state-census"], linuxFiles, 900, 500, 1)),
       tagged ["nightly", "vm", "windows"] (Test.requires ["windows"] (ourselves ("census-windows", ["vm-state-census", "windows"], "bin/runevm" :: windowsFiles, 900, 500, 1))),
       tagged ["nightly", "vm", "test-portability", "portability"]
         (ourselves ("census-portability", ["vm-state-census", "portability"], otherTargets, 900, 500, 1)),
       Test.describe "copies" [Test.tag "check" (Test.describe "" (of' ("short", "bin/runevm", List.filter (not o costly) short, 400))),
                               tagged ["nightly", "campaign-only"] (Test.describe "" (of' ("short", "bin/runevm", List.filter costly short, 400)))],
       Test.tag "check" (Test.describe "copies-stack"
         (of' ("stack", "bin/runevm-stack",
               some ["pidigits-sml", "zebra-verify-throughput", "binary-trees-verify-low-pause"], 400))),
       tagged ["test-windows", "nightly", "vm", "windows", "component:windows"] (Test.requires ["windows"] (Test.describe "copies-windows"
         (of' ("windows", "bin/runevm.exe", short, 400)
          @ of' ("windows32", "bin/runevm32.exe", some ["pidigits-gmp", "zebra-verify-low-pause", "binary-trees-verify-throughput"], 400)
          @ of' ("windows-stack", "bin/runevm-stack.exe", some ["logic-verify-low-pause"], 400)))),
       tagged ["nightly", "vm"] (Test.describe "copies-long" (of' ("long", "bin/runevm", long, 1500)))])

  (* the short ones on the VM of the thread sanitizer, whose reports fail
     them (Concurrency.tsan holds these) *)
  fun tsan () =
    Test.describe "vms" (List.map (fn r : run =>
      Test.needs ["bin/rune-test", "bin/rune", "bin/runevm-tsan"]
        (Test.it (#id r) {program = "/bin/sh",
                          args = ["sh", "-c", LangChecks.tsanOptions ^ "exec \"$RUNE_TEST_ROOT\"/bin/rune-test vm-state-copies tsan " ^ #id r],
                          env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 1800, cap = 0, cpus = 2, memory = 1500,
                          pools = [], exclusive = false, after = [], judge = LangChecks.tsanJudge failLines} : Run.command Test.tree)) short)

  fun way "short" = {vm = "bin/runevm", target = "registers", n = 2, alone = true, long = false}
    | way "stack" = {vm = "bin/runevm-stack", target = "stack", n = 2, alone = true, long = false}
    | way "windows" = {vm = "bin/runevm.exe", target = "registers", n = 2, alone = true, long = false}
    | way "windows32" = {vm = "bin/runevm32.exe", target = "registers", n = 2, alone = true, long = false}
    | way "windows-stack" = {vm = "bin/runevm-stack.exe", target = "stack", n = 2, alone = true, long = false}
    | way "long" = {vm = "bin/runevm", target = "registers", n = 2, alone = false, long = true}
    | way "tsan" = {vm = "bin/runevm-tsan", target = "registers", n = 2, alone = false, long = false}
    | way sort = raise Failed ("no way " ^ sort)
  fun command ["vm-state-census"] = SOME (protect (census ("census", "linux", linuxFiles)))
    | command ["vm-state-census", "windows"] = SOME (protect (census ("census-windows", "windows", windowsFiles)))
    | command ["vm-state-census", "portability"] = SOME (protect (census ("census-portability", "linux", otherFiles)))
    | command ["vm-state-copies", sort, id] = SOME (protect (fn () => copies (way sort) id ()))
    | command _ = NONE
end
