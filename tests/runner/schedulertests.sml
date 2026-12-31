(* The scheduler's queues and its idle protocol (runtime/scheduler.c;
   docs/runtime.md, The scheduler's queues), with no VM: the C test
   tests/runtime/scheduler_test.c in its builds, and GenMC on the file as it
   stands (tests/concurrency/genmc), and on runtime/parking.h. They are of the tiers of tests for
   workers (Concurrency.tiers). *)
structure SchedulerTests =
struct
  open Sh
  val need = Models.need

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  (* a part of the test; its FAIL lines fail it *)
  fun run (name, program, args, cpus) =
    Test.needs [program]
      (Test.it name {program = fromRoot program, args = fromRoot program :: args, env = NONE, dir = NONE, stdin = NONE,
                     timeout = Time.fromSeconds 600, cap = 0, cpus = cpus, memory = 100, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)
  val counts = ["2", "4", "8", "16"]
  val seeds = ["1", "2", "3"]

  (* ---- GenMC *)
  val genmcDir = "tests/concurrency/genmc/"
  val scenariosFile = genmcDir ^ "scenarios.tsv"
  fun harness name = genmcDir ^ name ^ "_harness.c"
  type scenario = {harness : string, scenario : string, room : string, model : string, executions : string}
  fun scenarios () : scenario list =
    List.map (fn [harness, n, room, model, executions, _] => {harness = harness, scenario = n, room = room, model = model, executions = executions}
               | _ => raise Models.Failed scenariosFile)
      (Models.rows (scenariosFile, ["harness", "scenario", "room", "model", "executions", "what"]))
  (* the harness of a program's name without its .c, and those of its scenarios that `wanted` names, or all where it names none *)
  fun harnessOf program = List.find (fn h => program = OS.Path.base (harness h)) ["scheduler", "parking", "together"]
  fun chosen (name, wanted) =
    let val mine = List.filter (fn s : scenario => #harness s = name andalso (null wanted orelse List.exists (fn w => w = #scenario s) wanted)) (scenarios ())
    in need (not (null mine), "no such scenario of " ^ name ^ " in " ^ scenariosFile); mine end

  (* the runtime of the directory `runtime` under one scenario: NONE and the
     executions, or what GenMC finds *)
  fun genmc (runtime, dir, {harness = name, scenario = n, room, model, ...} : scenario) =
    let
      val scenario = name ^ " " ^ n
      val out = dir ^ "/" ^ name ^ "-" ^ n ^ "-" ^ model ^ ".out"
      fun asked more =
        let
          val code = exec {cmd = [env ("GENMC", "genmc"), "--" ^ model, "--check-liveness", "--unroll=6", "--disable-estimation"] @ more
                                 @ ["--", "-I" ^ runtime, "-DSCENARIO=" ^ n, "-DMODEL_" ^ model] @ (if room = "-" then [] else ["-DSCHED_ROOM=" ^ room]) @ [fromRoot (harness name)],
                           dir = SOME dir, stdin = "", stdout = out, stderr = out, timeout = 600}
        in (code, lines (read out)) end
      (* Where two writes to one place are in no order it may stop without a
         verdict, for its quicker way to go through the executions wants them
         in one. Then it is asked once more, without that way *)
      val (code, said) =
        case asked [] of
          r as (_, said) => if List.exists (String.isPrefix "This warning is treated as an error due to in-place revisiting") said then asked ["--disable-ipr"] else r
      fun after s = List.mapPartial (fn l => if String.isPrefix s l then SOME (String.extract (l, size s, NONE)) else NONE) said
    in
      if code = 0 andalso List.exists (fn l => String.isPrefix "No errors were detected" l) said then
        (NONE, case after "Number of complete executions explored: " of n :: _ => n | [] => "?")
      else case after "Error: " of
             why :: _ => (SOME (scenario ^ " under " ^ model ^ ": " ^ why), "-")
           | [] => raise Models.Failed (scenario ^ " under " ^ model ^ ": GenMC gives no verdict, exit " ^ Int.toString code ^ "; see " ^ out)
    end

  fun genmcAll wanted =
    let
      val dir = Sh.run ^ "/concurrency/genmc"
      val () = (rmTree dir; mkdirs dir)
      val mine = case wanted of [] => scenarios () | name :: some => chosen (name, some)
      fun one (s : scenario) =
        case genmc (fromRoot "runtime", dir, s) of
          (SOME why, _) => say ("FAIL " ^ why ^ "\n")
        | (NONE, n) =>
            if n = #executions s then ()
            else say ("FAIL " ^ #harness s ^ " " ^ #scenario s ^ " under " ^ #model s ^ ": " ^ n ^ " executions, not " ^ #executions s ^ "\n")
    in List.app one mine; say (Int.toString (length mine) ^ " scenarios\n") end

  (* the runtime with a fault: the first of the scenarios `wanted` of a
     harness, of both models, that finds something *)
  fun genmcFinds (runtime, dir, name, wanted) =
    let
      fun first [] = NONE
        | first (s :: rest) = case #1 (genmc (runtime, dir, s)) of NONE => first rest | why => why
    in first (chosen (name, wanted)) end

  val capabilities =
    [{name = "genmc", probe = "command -v \"${GENMC:-genmc}\"",
      hint = "build GenMC 0.20.0 (github.com/MPI-SWS/genmc) with an LLVM of versions 15 to 20, or name it in GENMC"}]

  (* ---- the tests, by tier *)
  val queues =
    [Test.describe "exactly-once"
       (run ("order", "build/scheduler_test", ["order"], 1) :: run ("deque", "build/scheduler_test", ["queues"], 2)
        :: List.map (fn n => run (n, "build/scheduler_test", ["once", n], 2)) counts),
     Test.requires ["genmc"]
       (Test.needs ["bin/rune-test"]
          (Test.it "genmc" {program = fromRoot "bin/rune-test", args = ["rune-test", "concurrency-genmc"], env = NONE, dir = NONE, stdin = NONE,
                            timeout = Time.fromSeconds 1800, cap = 0, cpus = 1, memory = 600, pools = [], exclusive = false, after = [],
                            judge = failLines} : Run.command Test.tree))]
  val directed = run ("park", "build/scheduler_test", ["park"], 1)
  val knob = Test.describe "scheduler" (List.map (fn n => run (n, "build/scheduler_test", ["knob", n], 2)) seeds)
  val tsan =
    Test.describe "scheduler" (List.map (fn (name, args) =>
      Test.needs ["build/scheduler_test-tsan"]
        (Test.it name {program = "/bin/sh",
                       args = ["sh", "-c", LangChecks.tsanOptions ^ "exec \"$RUNE_TEST_ROOT\"/build/scheduler_test-tsan " ^ args],
                       env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 1200, cap = 0, cpus = 2, memory = 600,
                       pools = [], exclusive = false, after = [], judge = LangChecks.tsanJudge failLines} : Run.command Test.tree))
      ([("park", "park"), ("deque", "queues"), ("knob", "knob 1")] @ List.map (fn n => (n, "once " ^ n)) counts))
  (* its other builds: a 32-bit x86, whose indexes end sooner, and Windows *)
  val builds =
    Test.describe "scheduler"
      [tagged ["vm", "nightly", "portability", "test-portability"] (Test.describe "portability" [run ("32", "build/scheduler_test-32", [], 2)]),
       tagged ["vm", "nightly", "windows", "test-windows", "component:windows"]
         (Test.requires ["windows"] (Test.describe "windows" [run ("64", "build/scheduler_test.exe", [], 2)]))]
end
