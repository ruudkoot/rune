(* libraries: test/runner test/unit test/property *)
(* What lib/test/runner's scheduler promises (docs/plans/unit-testing.md,
   D12 and Testing the tester), on random runs of up to a dozen jobs with
   edges, pools, exclusive jobs and jobs too big for the machine: that a
   job starts after the jobs it waits for, that what runs fits the machine,
   that two jobs of one pool never overlap, that an exclusive job runs
   alone, that the makespan lies between the lower bounds and list
   scheduling's upper bound, and that a job that failed last time starts
   first; and that an exclusive job holds back no other (testing-time M2,
   defect 6). Then the history, read back as it was written, and what a
   run cost, from its events read back as the report wrote them. *)
structure RunnerProps =
struct
  type job = Scheduler.job

  val pools = Vector.fromList [[], [], [], ["a"], ["b"], ["a", "b"]]

  (* a job that may wait for jobs before it, so that the jobs have no cycle *)
  fun jobGen i =
    Gen.bind (Gen.intRange (1, 20)) (fn cost =>
    Gen.bind (Gen.intRange (1, 6)) (fn cpus =>
    Gen.bind (Gen.intRange (0, 60)) (fn memory =>
    Gen.bind (Gen.elements pools) (fn pools =>
    Gen.bind (Gen.frequency [(9, Gen.return false), (1, Gen.return true)]) (fn exclusive =>
    Gen.bind (Gen.frequency [(5, Gen.return false), (1, Gen.return true)]) (fn failedLast =>
    Gen.map (fn deps => {cost = real cost, cpus = cpus, memory = memory, pools = pools, exclusive = exclusive,
                         failedLast = failedLast, deps = deps})
            (if i = 0 then Gen.return []
             else Gen.map (List.filter (fn d => d < i)) (Gen.listOf (Gen.intRange (0, 2)) (Gen.intRange (0, i - 1))))))))))

  val jobsGen =
    Gen.bind (Gen.intRange (1, 12)) (fn n =>
      let fun go i = if i = n then Gen.return [] else Gen.map2 (op ::) (jobGen i, go (i + 1))
      in Gen.map Vector.fromList (go 0) end)

  val machineGen = Gen.pair (Gen.intRange (1, 8), Gen.intRange (40, 200))

  fun showJob ({cost, cpus, memory, pools, exclusive, failedLast, deps} : job) =
    "{cost " ^ Real.toString cost ^ ", cpus " ^ Int.toString cpus ^ ", memory " ^ Int.toString memory
    ^ ", pools [" ^ String.concatWith "," pools ^ "]" ^ (if exclusive then ", exclusive" else "")
    ^ (if failedLast then ", failed" else "") ^ ", deps [" ^ String.concatWith "," (List.map Int.toString deps) ^ "]}"
  fun showRun (jobs, (cpus, memory)) =
    "machine " ^ Int.toString cpus ^ " cpus " ^ Int.toString memory ^ " MB: "
    ^ String.concatWith " " (Vector.foldr (fn (j, acc) => showJob j :: acc) [] jobs)

  val runGen = (Gen.pair (jobsGen, machineGen), showRun)

  fun simulated (jobs, (cpus, memory)) = Scheduler.simulate (Scheduler.plan jobs, {cpus = cpus, memory = memory})

  (* the jobs that run at time t: started at or before it and not yet ended *)
  fun runningAt (jobs : job vector, starts, t) =
    List.filter (fn i => Vector.sub (starts, i) <= t andalso t < Vector.sub (starts, i) + #cost (Vector.sub (jobs, i)))
                (List.tabulate (Vector.length jobs, fn i => i))

  (* every time something starts: what runs then is what runs at its widest *)
  fun everyStart (jobs, starts, p) =
    Vector.foldl (fn (t, ok) => ok andalso p (runningAt (jobs, starts, t))) true starts

  fun sum f l = List.foldl (fn (x, s) => s + f x) 0 l
  fun ids jobs = List.tabulate (Vector.length jobs, fn i => i)

  fun afterItsDeps (jobs, m) =
    let val (starts, _) = simulated (jobs, m)
    in Vector.foldli (fn (i, j : job, ok) =>
                        ok andalso List.all (fn d => Vector.sub (starts, i) >= Vector.sub (starts, d) + #cost (Vector.sub (jobs, d)))
                                            (#deps j))
                     true jobs
    end

  fun fitsTheMachine (jobs : job vector, m as (cpus, memory)) =
    let val (starts, _) = simulated (jobs, m)
    in everyStart (jobs, starts, fn rs =>
                     length rs <= 1
                     orelse (sum (fn i => #cpus (Vector.sub (jobs, i))) rs <= cpus
                             andalso sum (fn i => #memory (Vector.sub (jobs, i))) rs <= memory))
    end

  fun poolsExclude (jobs : job vector, m) =
    let
      val (starts, _) = simulated (jobs, m)
      fun clash rs =
        List.exists (fn q => length (List.filter (fn i => List.exists (fn x => x = q) (#pools (Vector.sub (jobs, i)))) rs) > 1)
                    ["a", "b"]
    in everyStart (jobs, starts, not o clash) end

  fun exclusiveAlone (jobs : job vector, m) =
    let val (starts, _) = simulated (jobs, m)
    in everyStart (jobs, starts, fn rs => length rs <= 1 orelse not (List.exists (fn i => #exclusive (Vector.sub (jobs, i))) rs))
    end

  (* the longest chain of costs, and the work spread over every CPU *)
  fun lowerBound (jobs : job vector, (cpus, _)) =
    let
      val memo = Array.array (Vector.length jobs, 0.0)
      val () = Vector.appi (fn (i, j : job) =>
                              Array.update (memo, i, #cost j + List.foldl (fn (d, b) => Real.max (b, Array.sub (memo, d))) 0.0 (#deps j)))
                           jobs
      val chain = Array.foldl Real.max 0.0 memo
      val work = Vector.foldl (fn (j : job, s) => s + #cost j * real (Int.min (#cpus j, cpus))) 0.0 jobs
    in Real.max (chain, work / real cpus) end

  fun withinBounds (jobs : job vector, m) =
    let val (_, makespan) = simulated (jobs, m)
    in makespan >= lowerBound (jobs, m) - 1.0e~9 andalso makespan <= Vector.foldl (fn (j : job, s) => s + #cost j) 0.0 jobs + 1.0e~9
    end

  (* jobs of one CPU each with no edges, pools or exclusion: Graham's bound
     for list scheduling, the work over the CPUs and the longest job *)
  fun graham (costs, cpus) =
    let
      val jobs = Vector.fromList (List.map (fn c => {cost = real c, cpus = 1, memory = 0, pools = [], exclusive = false,
                                                       failedLast = false, deps = []}) costs)
      val (_, makespan) = Scheduler.simulate (Scheduler.plan jobs, {cpus = cpus, memory = 100})
      val total = real (List.foldl op+ 0 costs)
      val longest = real (List.foldl Int.max 0 costs)
    in makespan <= total / real cpus + longest + 1.0e~9 end

  (* a job that failed last time, waits for nothing and fits, starts at 0 *)
  fun failedFirst (jobs : job vector, m as (cpus, memory)) =
    let
      val (starts, _) = simulated (jobs, m)
      val candidates = List.filter (fn i => let val j = Vector.sub (jobs, i)
                                            in #failedLast j andalso null (#deps j) andalso not (#exclusive j)
                                               andalso #cpus j <= cpus andalso #memory j <= memory andalso null (#pools j) end)
                                   (ids jobs)
    in
      (* the first such job by number, since two of them may not both fit *)
      case candidates of [] => true | i :: _ => Real.== (Vector.sub (starts, i), 0.0) orelse
        (* or every CPU or megabyte went to jobs that failed too *)
        List.exists (fn k => k <> i andalso #failedLast (Vector.sub (jobs, k))) (runningAt (jobs, starts, 0.0))
    end

  (* a job's priority is its cost and the most of its dependents', with the
     bonus of a job that failed last time taken off *)
  fun criticalPath (jobs : job vector, _) =
    let
      val p = Scheduler.plan jobs
      fun level i = Scheduler.priority (p, i) - (if #failedLast (Vector.sub (jobs, i)) then 1.0e12 else 0.0)
      fun dependents i = List.filter (fn k => List.exists (fn d => d = i) (#deps (Vector.sub (jobs, k)))) (ids jobs)
    in
      List.all (fn i => Real.abs (level i - (#cost (Vector.sub (jobs, i))
                                             + List.foldl (fn (k, b) => Real.max (b, level k)) 0.0 (dependents i))) < 1.0e~3)
               (ids jobs)
    end

  fun prop f = fn () => Prop.forAllGen runGen (fn r => Prop.holds (f r))

  fun historyRoundTrip entries =
    let
      val file = OS.FileSys.tmpName ()
      val h = List.foldl (fn ((p, w, ok), h) => TestHistory.record (h, {path = p, wall = real w / 8.0, passed = ok})) TestHistory.empty entries
      val () = TestHistory.write (file, h)
      val back = TestHistory.read file
      val () = OS.FileSys.remove file
      fun same (a : TestHistory.entry, b : TestHistory.entry) =
        #path a = #path b andalso #passed a = #passed b andalso #flips a = #flips b andalso #verdicts a = #verdicts b
        andalso ListPair.allEq (fn (x, y) => Real.abs (x - y) < 0.001) (#walls a, #walls b)
    in ListPair.allEq same (TestHistory.entries h, TestHistory.entries back) end

  val pathGen = Gen.map (fn k => "suite/" ^ Int.toString k) (Gen.intRange (0, 5))
  val showEntries = Show.list (Show.triple (Show.string, Show.int, Show.bool))

  (* the expectations: one file of each meaning *)
  val sample =
    Expectations.parse ("e.txt",
      "# a comment, and an empty line\n\n"
      ^ "native* | rt.interrupt_self | UNSUPPORTED | native code does not poll\n"
      ^ "smlnj* | Word64.toInt::overflow | HOST-BUG | the host's bug\n"
      ^ "* | flaky.test | HOST-FLAKY | it races\n"
      ^ "* | new.test | QUARANTINE | until 2026-11-01: being fixed\n"
      ^ "mlkit | gone.test | HOST-BUG | a test that passes now\n")
  fun at n = List.nth (sample, n)
  fun judged (way, path, label, passed, today) =
    Expectations.judge (sample, {way = way, path = path, label = label, passed = passed, today = today})
  fun expectationTests () =
    [Test.it "Expectations.parse/the-lines" (fn () =>
       (Expect.that ("five lines", length sample = 5);
        Expect.that ("the label", #label (at 1) = SOME "overflow" andalso #path (at 1) = "Word64.toInt");
        Expect.that ("the reason", #reason (at 3) = "until 2026-11-01: being fixed");
        Expect.that ("a line of every way",
                     case Expectations.parse ("e", "MATH.atan2/law-1@* | FAILS | the reals\n") of
                       [l] => #way l = "*" andalso #path l = "MATH.atan2/law-1@*" andalso #category l = "FAILS"
                     | _ => false))),
     Test.it "Expectations.parse/refuses" (fn () =>
       (Expect.raises ("no category", fn Expectations.Parse _ => true | _ => false,
                       fn () => Expectations.parse ("e", "* | a | NOPE | why\n"));
        Expect.raises ("too few fields", fn Expectations.Parse _ => true | _ => false,
                       fn () => Expectations.parse ("e", "* | a\n"));
        Expect.raises ("a quarantine without its date", fn Expectations.Parse _ => true | _ => false,
                       fn () => Expectations.parse ("e", "* | a | QUARANTINE | soon\n")))),
     Test.it "Expectations.glob/whole" (fn () =>
       (Expect.that ("a star", Expectations.glob ("native*", "native-cycles"));
        Expect.that ("the whole", not (Expectations.glob ("native", "native-cycles")));
        Expect.that ("a question mark", Expectations.glob ("rt.?", "rt.a") andalso not (Expectations.glob ("rt.?", "rt.ab")));
        Expect.that ("a class", Expectations.glob ("*[Ss]tring.x", "WideString.x") andalso not (Expectations.glob ("[Ss]x", "tx")));
        Expect.that ("a range and a negation", Expectations.glob ("v[0-9]", "v7") andalso Expectations.glob ("[!o]x", "ax")
                                                andalso not (Expectations.glob ("[!o]x", "ox")));
        Expect.that ("a hyphen at the end", Expectations.glob ("[+-]1", "-1") andalso Expectations.glob ("[+-]1", "+1"));
        Expect.that ("stars between", Expectations.glob ("a*b*c", "axxbyyc") andalso not (Expectations.glob ("a*b*c", "axxbyy"))))),
     Test.it "Expectations.skipped/skip" (fn () =>
       (Expect.that ("skipped where it says", isSome (Expectations.skipped (sample, {way = "native", path = "rt.interrupt_self"})));
        Expect.that ("run elsewhere", not (isSome (Expectations.skipped (sample, {way = "test", path = "rt.interrupt_self"})))))),
     Test.it "Expectations.judge/strict" (fn () =>
       (Expect.that ("its failure expected",
                     case judged ("smlnj32", "Word64.toInt", SOME "overflow", false, "2026-10-12") of
                       Expectations.Expected _ => true | _ => false);
        Expect.that ("its pass unexpected, and failing",
                     case judged ("smlnj32", "Word64.toInt", SOME "overflow", true, "2026-10-12") of
                       oc as Expectations.Unexpected _ => Expectations.failing oc | _ => false);
        Expect.that ("another label is not its",
                     judged ("smlnj32", "Word64.toInt", SOME "other", false, "2026-10-12") = Expectations.Fail))),
     Test.it "Expectations.judge/lenient" (fn () =>
       Expect.that ("either way, and failing nothing",
                    List.all (fn passed => case judged ("polyml", "flaky.test", NONE, passed, "2026-10-12") of
                                             oc as Expectations.Flaky _ => not (Expectations.failing oc) | _ => false)
                             [true, false])),
     Test.it "Expectations.judge/quarantine" (fn () =>
       (Expect.that ("its failure fails nothing before the date",
                     case judged ("rune", "new.test", NONE, false, "2026-11-01") of
                       oc as Expectations.Quarantined _ => not (Expectations.failing oc) | _ => false);
        Expect.that ("and fails after it",
                     case judged ("rune", "new.test", NONE, false, "2026-11-02") of
                       oc as Expectations.Expired _ => Expectations.failing oc | _ => false))),
     Test.it "Scheduler.retry/again" (fn () =>
       let
         val p = Scheduler.plan (Vector.fromList [{cost = 1.0, cpus = 1, memory = 0, pools = [], exclusive = false,
                                                   failedLast = false, deps = []}])
         val s = Scheduler.start p
         val first = Scheduler.admit (s, {cpus = 1, memory = 10})
         val () = Scheduler.retry (s, 0)
         val again = Scheduler.admit (s, {cpus = 1, memory = 10})
       in
         Expect.that ("started, put back, and started again", first = [0] andalso again = [0]);
         Expect.that ("not finished until it ends", not (Scheduler.finished s) andalso null (Scheduler.ended (s, 0, true))
                                                    andalso Scheduler.finished s)
       end),
     (* an exclusive job that is not first by rank waits for the machine to
        drain and holds back no other: the small jobs behind it start beside
        the long one (before testing-time M2 they waited for it to end) *)
     Test.it "Scheduler.admit/an-exclusive-job-holds-back-none" (fn () =>
       let
         fun job (cost, exclusive) = {cost = cost, cpus = 1, memory = 0, pools = [], exclusive = exclusive,
                                      failedLast = false, deps = []}
         val small = List.tabulate (20, fn k => k + 2)
         (* a long job, the exclusive one, then twenty small ones *)
         val p = Scheduler.plan (Vector.fromList (job (100.0, false) :: job (50.0, true)
                                                  :: List.map (fn _ => job (1.0, false)) small))
         val first = Scheduler.admit (Scheduler.start p, {cpus = 4, memory = 100})
         val (starts, makespan) = Scheduler.simulate (p, {cpus = 4, memory = 100})
         (* and an exclusive job that is first starts first, alone *)
         val q = Scheduler.plan (Vector.fromList (job (50.0, true) :: List.map (fn _ => job (1.0, false)) small))
         val (startsQ, _) = Scheduler.simulate (q, {cpus = 4, memory = 100})
       in
         Expect.that ("the long job and three small ones start at once", first = [0, 2, 3, 4]);
         Expect.that ("every small job starts before the long one ends",
                      List.all (fn i => Vector.sub (starts, i) < 100.0) small);
         Expect.that ("the exclusive job starts when the machine has drained", Real.== (Vector.sub (starts, 1), 100.0));
         Expect.that ("and the run ends with it", Real.== (makespan, 150.0));
         Expect.that ("first, it starts first", Real.== (Vector.sub (startsQ, 0), 0.0)
                                                 andalso List.all (fn i => Vector.sub (startsQ, i - 1) >= 50.0) small)
       end),
     Test.it "Requirements.missing/probes" (fn () =>
       let val cs = [{name = "yes", probe = "true", hint = "h1"}, {name = "no", probe = "false", hint = "h2"}]
       in
         Expect.that ("a probe that fails, and a capability without one",
                      Requirements.missing (cs, ["yes", "no", "unknown"]) = [("no", "h2"), ("unknown", "no probe says what it is")]);
         Expect.that ("probed once, and remembered", Requirements.present (cs, "yes") andalso not (Requirements.present (cs, "no")))
       end),
     Test.it "Expectations.stale/each" (fn () =>
       let
         val st = Expectations.stale (sample, {ways = ["mlkit", "native"], paths = ["rt.interrupt_self", "flaky.test"],
                                               used = [], today = "2026-12-01"})
       in
         Expect.that ("the strict line that matched no failure in a way that ran", List.exists (fn l => #path l = "gone.test") st);
         Expect.that ("not a strict line of a way that did not run", not (List.exists (fn l => #path l = "Word64.toInt") st));
         Expect.that ("not a skip that names a test", not (List.exists (fn l => #path l = "rt.interrupt_self") st));
         Expect.that ("the quarantine past its date", List.exists (fn l => #path l = "new.test") st);
         Expect.that ("never a lenient line", not (List.exists (fn l => #path l = "flaky.test") st));
         Expect.that ("a used strict line is not stale",
                      not (List.exists (fn l => #path l = "gone.test")
                             (Expectations.stale (sample, {ways = ["mlkit"], paths = [], used = [at 4], today = "2026-10-12"}))))
       end)]

  fun retention () =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base; OS.FileSys.mkDir base)
      fun join p = OS.Path.concat (base,p)
      fun touch p = TextIO.closeOut (TextIO.openOut p)
      fun entries dir =
        let val stream = OS.FileSys.openDir dir
            fun read kept = case OS.FileSys.readDir stream of NONE => kept | SOME n => read (n::kept)
        in read [] before OS.FileSys.closeDir stream end
      fun clean path = if OS.FileSys.isDir path then
        (List.app (fn n => clean (OS.Path.concat (path,n))) (entries path); OS.FileSys.rmDir path)
        else OS.FileSys.remove path
      fun work () =
        let
          val out = join "runs"
          val () = OS.FileSys.mkDir out
          fun directory name = let val path=OS.Path.concat (out,name)
                               in OS.FileSys.mkDir path; path end
          (* The oldest run is still active while more than five newer runs
             finish. Reports may already exist while a run is closing them. *)
          val active = directory "19990101-000000-1"
          val () = List.app (fn n => touch (OS.Path.concat (active,n)))
            ["running","sentinel","summary.md","junit.xml"]
          val unfinished = directory "19990101-000000-2"
          val () = touch (OS.Path.concat (unfinished,"running"))
          fun completed i =
            let val dir=directory ("20000101-000000-" ^ Int.toString i)
            in List.app (fn n => touch (OS.Path.concat (dir,n))) ["summary.md","junit.xml"] end
          val () = List.app completed [1,2,3,4,5,6]
          val tests = List.map (fn {path,meta,leaf} => (path,meta,leaf))
            (Test.leaves (Test.it "retention/probe" (Run.shell ("exit 0",1))))
          val ok = Run.run {tests=tests,root=OS.FileSys.getDir (),out=out,
            history=join "history",cpus=1,memory=100,keep=false,
            reader=Report.Log,capabilities=[],strict=fn _ => true,quarantine=[],about=[],
            make={command="make",forced=[],build=false}}
        in
          Expect.that ("run completed",ok);
          Expect.that ("active output survives",OS.FileSys.access (OS.Path.concat (active,"sentinel"),[]));
          Expect.that ("interrupted output survives",OS.FileSys.access (unfinished,[]));
          Expect.that ("old completed output is removed",not (OS.FileSys.access (OS.Path.concat (out,"20000101-000000-1"),[])));
          Expect.that ("five completed runs and two unfinished runs remain",length (entries out)=7)
        end
    in (work () before clean base) handle error => (clean base; raise error) end

  (* An old run that a test left read-only goes, and one that cannot go (a
     tree deeper than a path may be long, PATH_MAX) stays, said, and the run
     goes on and prunes the others. *)
  fun pruning () =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base; OS.FileSys.mkDir base)
      val here = OS.FileSys.getDir ()
      fun join p = OS.Path.concat (base,p)
      fun touch p = TextIO.closeOut (TextIO.openOut p)
      fun mode (p,fs) = Posix.FileSys.chmod (p,Posix.FileSys.S.flags fs)
      fun entries dir =
        let val stream = OS.FileSys.openDir dir
            fun read kept = case OS.FileSys.readDir stream of NONE => kept | SOME n => read (n::kept)
        in read [] before OS.FileSys.closeDir stream end
      (* the tree goes as the shell removes it, which a long path does not stop *)
      fun clean () = ignore (OS.Process.system ("chmod -R u+rwx '" ^ base ^ "' && rm -rf '" ^ base ^ "'"))
      fun work () =
        let
          val out = join "runs"
          val () = OS.FileSys.mkDir out
          fun completed i =
            let val dir = OS.Path.concat (out,"20000101-000000-" ^ Int.toString i)
            in OS.FileSys.mkDir dir; List.app (fn n => touch (OS.Path.concat (dir,n))) ["summary.md","junit.xml"]; dir end
          (* the oldest: a staged tree, a directory of mode 0 in one of 0500, in a run of 0500 *)
          val readOnly = completed 1
          val stage = OS.Path.concat (readOnly,"stage")
          val () = (OS.FileSys.mkDir stage; OS.FileSys.mkDir (OS.Path.concat (stage,"lib"));
                    touch (OS.Path.concat (stage,"lib/file"));
                    mode (OS.Path.concat (stage,"lib"),[]);
                    List.app (fn d => mode (d,[Posix.FileSys.S.irusr,Posix.FileSys.S.ixusr])) [stage,readOnly])
          (* the next, pruned first: 25 directories of 200 characters, 5025 in all *)
          val deep = completed 2
          val name = CharVector.tabulate (200,fn _ => #"d")
          val () = (OS.FileSys.chDir deep;
                    List.app (fn _ => (OS.FileSys.mkDir name; OS.FileSys.chDir name)) (List.tabulate (25,fn i => i));
                    touch "file"; OS.FileSys.chDir here)
                   handle e => (OS.FileSys.chDir here; raise e)
          val () = List.app (ignore o completed) [3,4,5,6]
          val tests = List.map (fn {path,meta,leaf} => (path,meta,leaf))
            (Test.leaves (Test.it "pruning/probe" (Run.shell ("exit 0",1))))
          val ok = Run.run {tests=tests,root=here,out=out,
            history=join "history",cpus=1,memory=100,keep=false,
            reader=Report.Log,capabilities=[],strict=fn _ => true,quarantine=[],about=[],
            make={command="make",forced=[],build=false}}
        in
          Expect.that ("run completed",ok);
          Expect.that ("the read-only run is removed",not (OS.FileSys.access (readOnly,[])));
          Expect.that ("the run that cannot be removed stays",OS.FileSys.access (deep,[]));
          Expect.that ("four completed runs, the one that stays and this one",length (entries out)=6)
        end
    in (work () before clean ()) handle error => (clean (); raise error) end

  (* ---- what a run cost *)
  fun temporary f =
    let val file = OS.FileSys.tmpName ()
    in (f file before OS.FileSys.remove file) handle e => ((OS.FileSys.remove file handle OS.SysErr _ => ()); raise e) end

  fun test (path, cpu, tags, after) : Costs.test =
    {path = path, verdict = "PASS", wall = cpu, cpu = cpu, suite = Costs.suite {path = path, tags = getOpt (tags, [])},
     tags = tags, after = after}

  fun costTests () =
    [(* what the report writes, the costs read back: the new keys, and an
        event of a run before them, whose tags the inventory gives *)
     Test.it "Costs.read/what-the-report-writes" (fn () =>
       temporary (fn file =>
         let
           val r = Report.start {reader = Report.Log, events = file, total = 2, about = []}
           val () = Report.test (r, {path = "hs/x \"y\"\n", suite = "hs", tags = ["check", "way:a,b", "slow:it must"],
                                     verdict = "PASS", reason = "", wall = Time.fromReal 2.5, user = Time.fromReal 1.25,
                                     system = Time.fromReal 0.5, peakResident = 7, outputBytes = 0, kept = [],
                                     command = "", rerun = ""})
           val s = TextIO.openAppend file
           val () = TextIO.output (s, "{\"path\":\"lang/stack/old\",\"verdict\":\"PASS\",\"reason\":\"\",\"wall\":3.000,"
                                      ^ "\"user\":2.000,\"system\":1.000,\"peakResidentKB\":0,\"outputBytes\":0,\"kept\":[]}\n"
                                      ^ "not an event\n")
           val () = TextIO.closeOut s
           fun inventory "lang/stack/old" = SOME {tags = ["check", "suite:lang/stack"], after = ["hs/x \"y\"\n"]}
             | inventory _ = NONE
           val {tests, inventoried} = Costs.read {events = file, inventory = inventory}
         in
           case tests of
             [a, b] =>
               (Expect.that ("the path, the suite and the tags", #path a = "hs/x \"y\"\n" andalso #suite a = "hs"
                                                                andalso #tags a = SOME ["check", "way:a,b", "slow:it must"]);
                Expect.that ("the CPU is user and system", Real.abs (#cpu a - 1.75) < 0.001
                                                            andalso Real.abs (#wall a - 2.5) < 0.001);
                Expect.that ("an old event's tags, suite and edges from the inventory",
                             #tags b = SOME ["check", "suite:lang/stack"] andalso #suite b = "lang/stack"
                             andalso #after b = ["hs/x \"y\"\n"] andalso inventoried = 1))
           | _ => Expect.fail ("two events, not " ^ Int.toString (length tests))
         end)),
     Test.it "Costs.bySuite/the-sums" (fn () =>
       let
         val ts = [test ("a/1", 1.0, SOME ["check"], []), test ("b/1", 4.0, SOME ["check", "quick"], []),
                   test ("a/2", 2.0, SOME [], []), test ("c/1", 0.5, NONE, [])]
         fun named rows = List.map (fn {name, tests, cpu, ...} : Costs.total => (name, tests, Real.round (cpu * 10.0))) rows
       in
         Expect.that ("per suite, the most first", named (Costs.bySuite ts) = [("b", 1, 40), ("a", 2, 30), ("c", 1, 5)]);
         Expect.that ("per tag, none and unknown apart",
                      named (Costs.byTag ts) = [("check", 2, 50), ("quick", 1, 40), ("(none)", 1, 20), ("(unknown)", 1, 5)])
       end),
     Test.it "Costs.byComponent/each-of-its-components" (fn () =>
       let
         val ts = [test ("a/1", 1.0, SOME ["check", "component:rhc"], []),
                   test ("b/1", 4.0, SOME ["component:lang", "component:rhc", "component:lang"], []),
                   test ("a/2", 2.0, SOME ["check"], []), test ("c/1", 0.5, NONE, [])]
         fun named rows = List.map (fn {name, tests, cpu, ...} : Costs.total => (name, tests, Real.round (cpu * 10.0))) rows
       in
         Expect.that ("a test under each, once; none and unknown apart",
                      named (Costs.byComponent ts) = [("rhc", 2, 50), ("lang", 1, 40), ("(none)", 1, 20), ("(unknown)", 1, 5)]);
         Expect.that ("no component among the tags", named (Costs.byTag ts) = [("(none)", 1, 40), ("check", 2, 30), ("(unknown)", 1, 5)])
       end),
     Test.it "Costs.criticalPath/the-longest-chain" (fn () =>
       let
         (* a 1 -> b 5 -> d 1 (7) beats c 5.5 -> d 1, and e waits for one not run *)
         val ts = [test ("a", 1.0, SOME [], []), test ("b", 5.0, SOME [], ["a"]), test ("c", 5.5, SOME [], []),
                   test ("d", 1.0, SOME [], ["b", "c"]), test ("e", 2.0, SOME [], ["gone"])]
         val {wall, tests} = Costs.criticalPath ts
       in
         Expect.that ("its tests, the first first", tests = ["a", "b", "d"]);
         Expect.that ("its wall", Real.abs (wall - 7.0) < 0.001);
         Expect.that ("none of no tests", null (#tests (Costs.criticalPath [])))
       end),
     Test.it "Costs.breach/the-limits" (fn () =>
       let
         fun b (cpu, tags) = Costs.breach (test ("t", cpu, tags, []))
       in
         Expect.that ("300 s outside the nightly", b (300.0, SOME ["milestone"]) = SOME Costs.Night
                                                   andalso b (400.0, SOME ["quick"]) = SOME Costs.Night);
         Expect.that ("at night and in a campaign it may", b (900.0, SOME ["nightly"]) = NONE
                                                           andalso b (900.0, SOME ["check", "campaign"]) = NONE);
         Expect.that ("60 s in milestone, with a reason or not", b (60.0, SOME ["milestone", "slow:why"]) = SOME Costs.Most);
         Expect.that ("5 s in quick", b (5.0, SOME ["milestone", "quick"]) = SOME Costs.Quick
                                     andalso b (4.9, SOME ["milestone", "quick"]) = NONE
                                     andalso b (5.0, SOME ["milestone"]) = NONE);
         Expect.that ("quick before an unexplained milestone", b (30.0, SOME ["milestone", "quick"]) = SOME Costs.Quick
                                                               andalso b (60.0, SOME ["milestone", "quick"]) = SOME Costs.Most);
         Expect.that ("10 s in milestone says why", b (10.0, SOME ["milestone"]) = SOME Costs.Unexplained
                                                    andalso b (59.0, SOME ["milestone", "slow:why"]) = NONE);
         Expect.that ("below the limits", b (9.9, SOME ["milestone"]) = NONE andalso b (9.9, NONE) = NONE);
         Expect.that ("levels unknown", b (10.0, NONE) = SOME Costs.Unknown)
       end),
     Test.it "Costs.find/the-last-run-that-ended" (fn () =>
       let
         val out = OS.FileSys.tmpName ()
         val () = (OS.FileSys.remove out; OS.FileSys.mkDir out)
         fun touch p = TextIO.closeOut (TextIO.openOut p)
         fun run (name, files) = (OS.FileSys.mkDir (out ^ "/" ^ name); List.app (fn f => touch (out ^ "/" ^ name ^ "/" ^ f)) files)
         val () = run ("20261130-211053-1", ["events.jsonl", "summary.md"])
         val () = run ("20261201-000000-2", ["events.jsonl", "summary.md"])
         val () = run ("20261202-000000-3", ["events.jsonl", "running"])
         fun clean () =
           (List.app (fn (n, fs) => (List.app (fn f => OS.FileSys.remove (out ^ "/" ^ n ^ "/" ^ f)) fs;
                                     OS.FileSys.rmDir (out ^ "/" ^ n)))
                     [("20261130-211053-1", ["events.jsonl", "summary.md"]), ("20261201-000000-2", ["events.jsonl", "summary.md"]),
                      ("20261202-000000-3", ["events.jsonl", "running"])];
            OS.FileSys.rmDir out)
         fun check () =
           (Expect.that ("the last that ended", Costs.find {out = out, run = NONE} = out ^ "/20261201-000000-2/events.jsonl");
            Expect.that ("one by its name", Costs.find {out = out, run = SOME "20261130-211053-1"}
                                            = out ^ "/20261130-211053-1/events.jsonl");
            Expect.raises ("none", fn Fail _ => true | _ => false, fn () => Costs.find {out = out, run = SOME "nothing"}))
       in (check (); clean ()) handle e => (clean (); raise e) end)]

  (* ---- the components and their map *)
  fun componentTests () =
    let
      val m = Components.parse ("# the build\nMakefile\tbuild\nlib/*\tlib\nlib/json/*\tjson\nlib/js?n/x\tother\n"
                                ^ "\nsrc/*\tsrc\nsrc/*.sml\tsml\nrune.build\tcompiler\nold/*\tgone\n")
      fun bad text = Expect.raises (text, fn Fail _ => true | _ => false, fn () => Components.parse text)
    in
      [Test.it "Components.owners/the-longest-fixed-part" (fn () =>
         (Expect.that ("the names, sorted", Components.names m = ["build", "compiler", "gone", "json", "lib", "other", "sml", "src"]);
          Expect.that ("the deeper glob", Components.owners (m, "lib/json/a.sml") = ["json"]);
          Expect.that ("the shallower", Components.owners (m, "lib/xml/a.sml") = ["lib"]);
          Expect.that ("a path alone", Components.owners (m, "Makefile") = ["build"] andalso null (Components.owners (m, "Makefile2")));
          Expect.that ("* takes slashes", Components.owners (m, "lib/json/a/b/c") = ["json"]);
          Expect.that ("two of one length", Components.owners (m, "src/a.sml") = ["sml", "src"]
                                            orelse Components.owners (m, "src/a.sml") = ["src", "sml"]);
          Expect.that ("a longer fixed part than ?", Components.owners (m, "lib/json/x") = ["json"]))),
       Test.it "Components.check/unmapped-ambiguous-unused" (fn () =>
         let val {unmapped, ambiguous, unused} = Components.check (m, ["Makefile", "lib/json/a", "lib/xml/a", "src/a.sml", "src/b.c", "README", "rune.build"])
         in
           Expect.that ("the path no line matches", unmapped = ["README"]);
           Expect.that ("the path two lines match", List.map #1 ambiguous = ["src/a.sml"]);
           Expect.that ("the lines no path matches", unused = ["lib/js?n/x", "old/*"])
         end),
       Test.it "Components.parse/its-faults" (fn () =>
         (bad "lib/*\n"; bad "lib/*\tjson\textra\n"; bad "lib/*\t\n"; bad "lib/*\tjs on\n";
          Expect.that ("a carriage return dropped", Components.names (Components.parse "a\tb\r\n") = ["b"]))),
       Test.it "Components.touched/users-and-the-unmapped" (fn () =>
         let
           val users = Components.users (m, [("rune.build", "src/a.c"), ("Makefile", "lib/json/a.sml"), ("old/x.build", "src/a.c")])
           val t = Components.touched {map = m, changed = ["lib/json/a.sml", "src/a.c", "README"], users = users}
         in
           Expect.that ("the users of a path the plans list", users "src/a.c" = ["gone", "compiler"]
                                                              orelse users "src/a.c" = ["compiler", "gone"]);
           Expect.that ("the components and their users, once each",
                        List.all (fn c => List.exists (fn c' => c' = c) (#components t)) ["json", "compiler", "build", "src", "gone"]
                        andalso length (#components t) = 5);
           Expect.that ("the unmapped", #unmapped t = ["README"])
         end),
       Test.it "Components.ofTags/in-order-once" (fn () =>
         Expect.that ("components only, the first of each",
                      Components.ofTags ["check", "component:rhc", "way:x", "component:lang", "component:rhc"] = ["rhc", "lang"]))]
    end

  (* the levels of a small tree: a program in E3's order, two that rotate,
     a test slow and one of a fault, a test of the nightly, a measure and a
     host's *)
  fun levelTests () =
    let
      fun kind path =
        case String.fields (fn c => c = #"/") path of
          ["lang", "register", _] => Levels.Always
        | ["lang", "test", p] => Levels.Way p
        | ["levels", p] => if String.isPrefix "@" p then Levels.Small else Levels.Check p
        | _ => Levels.Small
      val rules = {kind = kind, host = fn {requires, ...} => List.exists (fn r => r = "mlton") requires} : Levels.rules
      (* a test's leaf is the paths it waits for *)
      fun t (name, tags) = List.foldl (fn (g, tree) => Test.tag g tree) (Test.it name ([] : string list)) tags
      val tree =
        Test.describe ""
          [t ("levels/@setup", ["check"]), t ("lang/register/a", ["check"]), t ("lang/test/a", ["check"]),
           Test.tag "check" (Test.it "levels/a" ["levels/@setup"]),
           t ("lang/test/b", ["check"]), t ("levels/b", ["check"]), t ("lang/test/c", ["check"]), t ("levels/c", ["check"]),
           t ("small/fast", ["check", "quick"]), t ("small/slow", ["check"]), t ("small/fault", ["check"]),
           t ("night/x", ["nightly"]), t ("m/x", ["measure"]), Test.requires ["mlton"] (t ("host/x", ["check"]))]
      val text = "budget\t30\nthreshold\t5\nsuite\tlang\t1\t1.0\t5\t5.0\nsuite\tsmall\t1\t1.0\t3\t23.0\n"
                 ^ "slow\tsmall/slow\t20\nslow\tlevels/@setup\t1\nfault\tsmall/fault\t2\tG1\norder\ta\t10\n"
                 ^ "rotate\tb\t10\nrotate\tc\t10\n"
      val record = Levels.parse text
      fun level (seed, name) =
        List.mapPartial (fn {path, meta, ...} => if List.exists (fn x => x = name) (#tags meta) then SOME path else NONE)
                        (Levels.tag {rules = rules, record = record, seed = seed, after = fn x => x} (Test.leaves tree))
      fun report (record, seed) =
        Levels.report {rules = rules, record = record, seed = seed, after = fn x => x,
                       tests = Levels.tag {rules = rules, record = record, seed = seed, after = fn x => x} (Test.leaves tree)}
      fun has (xs, x) = List.exists (fn y => y = x) xs
    in
      [Test.it "Levels.tag/campaign-and-milestone" (fn () =>
         (Expect.that ("the campaign: check and nightly, no measure, no host",
                       level (0, "campaign") = ["levels/@setup", "lang/register/a", "lang/test/a", "levels/a", "lang/test/b",
                                                "levels/b", "lang/test/c", "levels/c", "small/fast", "small/slow", "small/fault",
                                                "night/x"]);
          Expect.that ("the milestone: the base, the fault, the order's program, a window of one and what they wait for",
                       level (0, "milestone") = ["levels/@setup", "lang/register/a", "lang/test/a", "levels/a", "lang/test/b",
                                                 "levels/b", "small/fast", "small/fault"]))),
       Test.it "Levels.tag/the-window-moves-with-the-seed" (fn () =>
         (Expect.that ("seed 1 takes c", has (level (1, "milestone"), "levels/c") andalso not (has (level (1, "milestone"), "levels/b")));
          Expect.that ("seed 2 takes b again", has (level (2, "milestone"), "levels/b")))),
       Test.it "Levels.report/the-budget-and-stale-lines" (fn () =>
         (Expect.that ("within", #ok (report (record, 0)));
          Expect.that ("over", not (#ok (report (Levels.parse (text ^ "budget\t3\n"), 0))));
          Expect.that ("a line of a test gone",
                       let val {ok, text} = report (Levels.parse (text ^ "fault\tgone/x\t1\tG2\n"), 0)
                       in not ok andalso String.isSubstring "FAIL stale: fault gone/x" text end))),
       Test.it "Levels.tag/the-hosts-flaky" (fn () =>
         let
           val tagged = Levels.tag {rules = rules, record = record, seed = 0, after = fn x => x} (Test.leaves tree)
           fun flaky p = List.exists (fn {path, meta, ...} => path = p andalso has (#tags meta, "flaky")) tagged
         in
           Expect.that ("a host's test runs once more", flaky "host/x");
           Expect.that ("Rune's own never", not (flaky "lang/register/a") andalso not (flaky "night/x"))
         end),
       Test.it "Levels.tag/quick-and-what-it-waits-for" (fn () =>
         let
           val small = Test.describe "" [t ("compile/a", ["check"]), Test.tag "quick" (Test.tag "check" (Test.it "lang/test/a" ["compile/a"])),
                                         t ("compile/b", ["check"])]
           val quick = List.mapPartial (fn {path, meta, ...} => if has (#tags meta, "quick") then SOME path else NONE)
                                       (Levels.tag {rules = rules, record = record, seed = 0, after = fn x => x} (Test.leaves small))
         in
           Expect.that ("a test of quick and the compile it waits for, which a run of quick runs, not another",
                        quick = ["compile/a", "lang/test/a"])
         end),
       Test.it "Levels.cost/the-file's" (fn () =>
         let val cost = Levels.cost {rules = rules, record = record, after = fn x => x} (Test.leaves tree)
         in
           Expect.that ("a slow line's", Real.== (cost "small/slow", 20.0));
           Expect.that ("a fault's", Real.== (cost "small/fault", 2.0));
           Expect.that ("its suite's mean in the base", Real.== (cost "small/fast", 1.0));
           Expect.that ("the mean of all suites for a suite with no line", Real.== (cost "night/x", 3.5));
           Expect.that ("no test's", Real.== (cost "gone/x", 0.0))
         end),
       Test.it "Levels.parse/its-faults" (fn () =>
         (Expect.raises ("a word it does not know", fn Fail _ => true | _ => false, fn () => Levels.parse "budgte\t3\n");
          Expect.raises ("a number that is not", fn Fail _ => true | _ => false, fn () => Levels.parse "budget\tlots\n"))),
       Test.it "Levels.write/anew" (fn () =>
         let
           fun cpu "small/slow" = SOME 7.0
             | cpu "small/fast" = SOME 1.0
             | cpu "levels/a" = SOME 9.0
             | cpu "lang/test/a" = SOME 1.0
             | cpu "levels/c" = SOME 3.0
             | cpu "night/x" = SOME 12.0
             | cpu _ = NONE
           val {text = written, dropped} =
             Levels.write {rules = rules, record = Levels.parse (text ^ "fault\tgone/x\t1\tG2\n"), after = fn x => x,
                           tests = Test.leaves tree,
                           cpu = cpu, source = "a test"}
           val lines = String.tokens (fn c => c = #"\n") written
         in
           Expect.that ("the line of a test gone dropped", dropped = ["fault gone/x (G2)"]);
           Expect.that ("the slow test kept by the threshold", has (lines, "slow\tsmall/slow\t7.0"));
           Expect.that ("a program's CPU its tests'", has (lines, "order\ta\t10.0"));
           Expect.that ("a program unmeasured keeps its CPU", has (lines, "rotate\tb\t10.0"));
           Expect.that ("its budget and threshold", has (lines, "budget\t30.0") andalso has (lines, "threshold\t5.0"));
           Expect.that ("it reads back", Real.== (Levels.budget (Levels.parse written), 30.0));
           Expect.that ("a heavy test of the nightly has its own line", has (lines, "cpu\tnight/x\t12.0"));
           Expect.that ("and is predicted by it",
                        Real.== (Levels.cost {rules = rules, record = Levels.parse written, after = fn x => x} (Test.leaves tree)
                                             "night/x", 12.0));
           Expect.that ("a test that waits for a slow one is slow",
                        let
                          val tree = Test.describe "" [t ("small/slow", ["check"]), Test.tag "check" (Test.it "small/agg" ["small/slow"]),
                                                       t ("small/fast", ["check"])]
                          fun cpu "small/slow" = SOME 7.0 | cpu _ = SOME 1.0
                          val lines = String.tokens (fn c => c = #"\n")
                                        (#text (Levels.write {rules = rules, record = Levels.parse "threshold\t5\n", after = fn x => x,
                                                              tests = Test.leaves tree, cpu = cpu, source = "a test"}))
                        in
                          has (lines, "slow\tsmall/slow\t7.0") andalso has (lines, "slow\tsmall/agg\t1.0")
                          andalso not (List.exists (fn l => String.isPrefix "slow\tsmall/fast" l) lines)
                        end)
         end)]
    end

  (* ---- the shards of a run *)
  fun shardTests () =
    let
      (* a test's leaf is the paths it waits for *)
      fun t (name, after) = Test.it name (after : string list)
      val tree =
        Test.describe ""
          [t ("a", []), t ("b", ["a"]), t ("c", ["b"]), t ("d", ["e"]), t ("e", []), Test.tag "always" (t ("f", [])),
           t ("g", []), t ("h", []), t ("i", []), t ("j", [])]
      fun cost p = case p of "d" => 2.0 | "e" => 2.0 | "g" => 5.0 | "f" => 100.0 | _ => 1.0
      val tests = Test.leaves tree
      fun paths shard = List.map #path shard
      val shards = Shards.split {count = 3, cost = cost, after = fn x => x} tests
      fun load shard = List.foldl (fn (p, c) => if p = "f" then c else c + cost p) 0.0 (paths shard)
    in
      [Test.it "Shards.split/units-balanced" (fn () =>
         (Expect.that ("three shards, each in the order given",
                       List.map paths shards = [["f", "g"], ["d", "e", "f", "i"], ["a", "b", "c", "f", "h", "j"]]);
          Expect.that ("as costly each", List.all (fn s => Real.== (load s, 5.0)) shards);
          Expect.that ("the same again", List.map paths (Shards.split {count = 3, cost = cost, after = fn x => x} tests)
                                         = List.map paths shards);
          Expect.that ("one shard is all", List.map paths (Shards.split {count = 1, cost = cost, after = fn x => x} tests)
                                           = [List.map #path tests]))),
       Test.it "Shards.split/a-partition" (fn () =>
         let
           (* 200 tests, each waiting for the one 7 before it when its
              number is a multiple of 5, at costs that differ *)
           val many = List.tabulate (200, fn i => t ("t" ^ Int.toString i,
                                                      if i mod 5 = 0 andalso i >= 7 then ["t" ^ Int.toString (i - 7)] else []))
           val tests = Test.leaves (Test.describe "" many)
           fun cost p = real (1 + (valOf (Int.fromString (String.extract (p, 1, NONE))) * 37) mod 11)
           val shards = Shards.split {count = 8, cost = cost, after = fn x => x} tests
           val all = List.concat (List.map paths shards)
           val loads = List.map (fn s => List.foldl (fn (p, c) => c + cost p) 0.0 (paths s)) shards
           val mean = List.foldl op+ 0.0 loads / 8.0
           fun shardOf p = List.filter (fn s => List.exists (fn q => q = p) (paths s)) shards
         in
           Expect.that ("each test once", length all = 200 andalso
                                         List.all (fn {path, ...} => length (shardOf path) = 1) tests);
           Expect.that ("with what it waits for",
                        List.all (fn {path, leaf, ...} => List.all (fn d => shardOf d = shardOf path) leaf) tests);
           Expect.that ("within 10 % of the mean", List.all (fn l => l <= 1.1 * mean) loads)
         end),
       Test.it "Shards.split/no-known-cost" (fn () =>
         let
           (* 30 tests of no known cost spread over 3 shards *)
           val tests = Test.leaves (Test.describe "" (List.tabulate (30, fn i => t ("u" ^ Int.toString i, []))))
         in
           Expect.that ("ten each", List.map length (Shards.split {count = 3, cost = fn _ => 0.0, after = fn x => x} tests)
                                    = [10, 10, 10])
         end),
       Test.it "Shards.parse/its-faults" (fn () =>
         List.app (fn text => Expect.raises (text, fn Fail _ => true | _ => false, fn () => Shards.parse text))
                  ["0/3", "4/3", "a/b", "1/2/3", "1-2", "", "+1/2"])]
    end

  (* a flaky test runs once more, and a quarantine holds until its date *)
  fun retryTests () =
    [Test.it "Run.run/flaky-and-quarantine" (fn () =>
       let
         val base = OS.FileSys.tmpName ()
         val () = (OS.FileSys.remove base; OS.FileSys.mkDir base)
         fun join p = OS.Path.concat (base, p)
         val marker = join "tried"
         val tree =
           Test.describe "q"
             [Test.tag "flaky" (Test.it "flaky" (Run.shell ("if [ -e " ^ marker ^ " ]; then exit 0; else : > " ^ marker
                                                            ^ "; exit 1; fi", 30))),
              Test.it "known" (Run.shell ("exit 1", 30))]
         (* the inner run's report, whose lines FAIL would be this
            test's, goes to /dev/null *)
         fun quietly f =
           let
             val () = TextIO.flushOut TextIO.stdOut
             val saved = Posix.IO.dup Posix.FileSys.stdout
             val null = Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])
             val () = (Posix.IO.dup2 {old = null, new = Posix.FileSys.stdout}; Posix.IO.close null)
             fun restore () =
               (TextIO.flushOut TextIO.stdOut; Posix.IO.dup2 {old = saved, new = Posix.FileSys.stdout}; Posix.IO.close saved)
           in (f () before restore ()) handle e => (restore (); raise e) end
         fun run (name, until) =
           let
             val out = join name
             val () = OS.FileSys.mkDir out
             val () = OS.FileSys.remove marker handle OS.SysErr _ => ()
             val q = Expectations.parse ("quarantine", "rune-test | q/known | QUARANTINE | until " ^ until ^ ": known\n")
             val ok = quietly (fn () =>
                        Run.run {tests = List.map (fn {path, meta, leaf} => (path, meta, leaf)) (Test.leaves tree),
                                 root = OS.FileSys.getDir (), out = out, history = join "history", cpus = 1, memory = 100,
                                 keep = false, reader = Report.Log, capabilities = [], strict = fn _ => true, quarantine = q,
                                 about = [], make = {command = "make", forced = [], build = false}})
             val {tests, ...} = Costs.read {events = Costs.find {out = out, run = NONE}, inventory = fn _ => NONE}
           in (ok, List.map (fn x : Costs.test => (#path x, #verdict x)) tests) end
         fun clean path =
           if OS.FileSys.isDir path then
             let
               val stream = OS.FileSys.openDir path
               fun read kept = case OS.FileSys.readDir stream of NONE => kept | SOME n => read (n :: kept)
               val names = read [] before OS.FileSys.closeDir stream
             in List.app (fn n => clean (OS.Path.concat (path, n))) names; OS.FileSys.rmDir path end
           else OS.FileSys.remove path
         fun work () =
           let
             val (ok, verdicts) = run ("before", "2999-12-31")
             val (late, lateVerdicts) = run ("after", "2000-01-01")
             fun verdict (vs, p) = Option.map #2 (List.find (fn (q, _) => q = p) vs)
           in
             Expect.that ("a run with a flaky and a quarantined failure passes", ok);
             Expect.that ("the flaky test is FLAKY", verdict (verdicts, "q/flaky") = SOME "FLAKY");
             Expect.that ("the known failure is QUARANTINED", verdict (verdicts, "q/known") = SOME "QUARANTINED");
             Expect.that ("past its date it fails again",
                          not late andalso verdict (lateVerdicts, "q/known") = SOME "FAIL"
                          andalso verdict (lateVerdicts, "q/flaky") = SOME "FLAKY")
           end
       in (work () before clean base) handle e => (clean base handle _ => (); raise e) end)]

  fun auditRegressionTests () =
    [Test.it "Scheduler.plan/negative-nan-dups-zero-cpu-and-deep-chain" (fn () =>
       let
         val nan = 0.0 / 0.0
         val inf = 1.0 / 0.0
         fun mkJob (c, cpus, ds) =
           {cost = c, cpus = cpus, memory = 0, pools = [], exclusive = false, failedLast = false, deps = ds}
         (* negative / NaN / inf costs must not falsely trigger cycle error; duplicate deps must work *)
         val p1 = Scheduler.plan (Vector.fromList [mkJob (~3.0, 1, []), mkJob (nan, 1, [0, 0]), mkJob (inf, 0, [1])])
         val (_, mk1) = Scheduler.simulate (p1, {cpus = 1, memory = 100})
         (* 0-CPU job starts alongside a full-CPU job *)
         val pZero = Scheduler.plan (Vector.fromList [mkJob (10.0, 2, []), mkJob (5.0, 0, [])])
         val firstZero = Scheduler.admit (Scheduler.start pZero, {cpus = 2, memory = 100})
         (* self-loop raises Fail *)
         val selfLoopFails =
           (ignore (Scheduler.plan (Vector.fromList [mkJob (1.0, 1, [0])])); false)
           handle Fail _ => true
         (* 2500-deep chain: stack-safe plan, simulate, and iterative cancel *)
         val deepN = 2500
         val deepJobs = Vector.tabulate (deepN, fn i => mkJob (1.0, 1, if i = 0 then [] else [i - 1]))
         val pDeep = Scheduler.plan deepJobs
         val sDeep = Scheduler.start pDeep
         val started0 = Scheduler.admit (sDeep, {cpus = 4, memory = 100})
         val cancelled = Scheduler.ended (sDeep, 0, false)
       in
         Expect.that ("sanitized negative/NaN/inf costs simulate to 0.0", Real.== (mk1, 0.0));
         Expect.that ("0-CPU job admitted when CPUs are full", firstZero = [0, 1]);
         Expect.that ("self-loop rejected", selfLoopFails);
         Expect.that ("2500-deep chain priority and iterative cancel",
                      Real.== (Scheduler.priority (pDeep, 0), 2500.0)
                      andalso started0 = [0]
                      andalso length cancelled = deepN - 1
                      andalso Scheduler.finished sDeep)
       end),
     Test.it "Shards.split/invalid-count-and-nonfinite-cost" (fn () =>
       let
         val tests = Test.leaves (Test.describe "" [Test.it "a" ([] : string list), Test.it "b" []])
         val nan = 0.0 / 0.0
         val parts = Shards.split {count = 2, cost = fn p => if p = "a" then nan else 1.0 / 0.0, after = fn x => x} tests
       in
         Expect.raises ("count = 0 rejected", fn Fail _ => true | _ => false,
                        fn () => Shards.split {count = 0, cost = fn _ => 1.0, after = fn x => x} tests);
         Expect.raises ("count < 0 rejected", fn Fail _ => true | _ => false,
                        fn () => Shards.split {count = ~2, cost = fn _ => 1.0, after = fn x => x} tests);
         Expect.that ("non-finite costs shard cleanly", List.map length parts = [1, 1])
       end),
     Test.it "TestHistory.read/no-trailing-nl-crlf-and-nan" (fn () =>
       temporary (fn file =>
         let
           val s = TextIO.openOut file
           val () = TextIO.output (s, "a/crlf\t1.500\t1\t2\t1,0\r\nb/nonl\t2.250\t0\t1\t0,1")
           val () = TextIO.closeOut s
           val h = TestHistory.read file
           val h2 = TestHistory.record (h, {path = "c/nan", wall = 0.0 / 0.0, passed = true})
         in
           case TestHistory.entries h of
             [a, b] =>
               (Expect.that ("CRLF line parsed", #path a = "a/crlf" andalso #verdicts a = [true, false]);
                Expect.that ("last line without trailing newline preserves last verdict",
                             #path b = "b/nonl" andalso #verdicts b = [false, true]);
                Expect.that ("NaN wall sanitized to 0.0",
                             case TestHistory.cost (h2, "c/nan") of SOME w => Real.== (w, 0.0) | NONE => false))
           | _ => Expect.fail "expected 2 history entries"
         end)),
     Test.it "Expectations.parse/date-validation-and-crlf" (fn () =>
       let
         fun bad line = Expect.raises (line, fn Expectations.Parse _ => true | _ => false,
                                       fn () => Expectations.parse ("e", line))
         val okLeap = Expectations.parse ("e", "* | a | QUARANTINE | until 2028-02-29: leap day\r\n")
       in
         bad "* | a | QUARANTINE | until ----------: dashes\n";
         bad "* | a | QUARANTINE | until 2026-99-99: bad month\n";
         bad "* | a | QUARANTINE | until 2026-02-29: non-leap year\n";
         bad "* | a | QUARANTINE | until 2026-12-319: trailing digit\n";
         bad "* | a:: | FLAKY | empty label\n";
         Expect.that ("valid leap-day quarantine with CRLF parses", length okLeap = 1)
       end),
     Test.it "Requirements.present/no-cache-poisoning" (fn () =>
       let
         val missingFirst = Requirements.present ([], "audit_dyn_cap")
         val presentSecond = Requirements.present ([{name = "audit_dyn_cap", probe = "true", hint = "h"}], "audit_dyn_cap")
         val diffProbe = Requirements.present ([{name = "audit_dyn_cap", probe = "false", hint = "h"}], "audit_dyn_cap")
       in
         Expect.that ("absent cap does not poison cache for later probe",
                      not missingFirst andalso presentSecond andalso not diffProbe)
       end),
     Test.it "Components.owners/no-exponential-glob-backtracking" (fn () =>
       let
         val m = Components.parse "*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*b\tcomp\n"
         val res = Components.owners (m, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
       in
         Expect.that ("pathological multi-star glob finishes fast with no match", null res)
       end),
     Test.it "Costs.criticalPath/deep-chain-and-negative-wall" (fn () =>
       let
         val n = 2500
         val chain = List.tabulate (n, fn i =>
           test ("c/" ^ Int.toString i, 1.0, SOME [], if i = 0 then [] else ["c/" ^ Int.toString (i - 1)]))
         val {wall, tests = path} = Costs.criticalPath chain
         val neg = Costs.criticalPath [test ("n0", ~5.0, SOME [], []), test ("n1", 2.0, SOME [], ["n0"])]
       in
         Expect.that ("2500-deep criticalPath is stack-safe and exact",
                      Real.abs (wall - 2500.0) < 0.001 andalso length path = n);
         Expect.that ("negative wall does not trigger cycle bug",
                      Real.abs (#wall neg - 2.0) < 0.001)
       end),
     Test.it "Levels/minint-seed-crlf-and-deep-chain" (fn () =>
       let
         val recCrlf = Levels.parse "budget\t50\r\nthreshold\t5\r\nrotate\tp1\t10\r\nrotate\tp2\t10\r\n"
         val rules = {kind = fn p => if String.isPrefix "way/" p then Levels.Way (String.extract (p, 4, NONE)) else Levels.Small,
                      host = fn _ => false} : Levels.rules
         val ts = Test.leaves (Test.describe "" [
           Test.tag "check" (Test.it "way/p1" ([] : string list)),
           Test.tag "check" (Test.it "way/p2" [])
         ])
         val minSeed = Option.getOpt (Int.minInt, ~1073741824)
         val taggedMin = Levels.tag {rules = rules, record = recCrlf, seed = minSeed, after = fn x => x} ts
         (* 2000-deep quick dependency chain *)
         val deep = List.tabulate (2000, fn i =>
           let val base = Test.it ("d/" ^ Int.toString i) (if i = 0 then [] else ["d/" ^ Int.toString (i - 1)])
           in if i = 1999 then Test.tag "quick" (Test.tag "check" base) else Test.tag "check" base end)
         val taggedDeep = Levels.tag {rules = rules, record = recCrlf, seed = 0, after = fn x => x}
                                     (Test.leaves (Test.describe "" deep))
         val quickCount = length (List.filter (fn {meta, ...} => List.exists (fn t => t = "quick") (#tags meta)) taggedDeep)
       in
         Expect.that ("Int.minInt seed does not overflow", length taggedMin = 2);
         Expect.that ("2000-deep quick closure is stack-safe", quickCount = 2000);
         Expect.raises ("negative budget rejected", fn Fail _ => true | _ => false,
                        fn () => Levels.parse "budget\t~5\n");
         Expect.raises ("NaN budget rejected", fn Fail _ => true | _ => false,
                        fn () => Levels.parse "budget\tnan\n")
       end),
     Test.it "Run.tail/bounds-and-makeFirst-empty" (fn () =>
       temporary (fn file =>
         let
           val s = TextIO.openOut file
           val () = TextIO.output (s, "l1\nl2\nl3\nl4\nl5")
           val () = TextIO.closeOut s
           val madeEmpty = Run.makeFirst {make = {command = "make", forced = [], build = true},
                                          root = OS.FileSys.getDir (), cpus = 1, targets = []}
         in
           Expect.that ("tail(0) and tail(~5) return empty string",
                        Run.tail (0, file) = "" andalso Run.tail (~5, file) = "");
           Expect.that ("tail(3) returns last 3 lines", Run.tail (3, file) = "l3\nl4\nl5");
           Expect.that ("makeFirst with no stale targets returns false", not madeEmpty)
         end)),
     Test.it "Report/json-xml-escaping-and-zero-cpus" (fn () =>
       let
         val dir = OS.FileSys.tmpName ()
         val () = (OS.FileSys.remove dir; OS.FileSys.mkDir dir)
         val evFile = OS.Path.concat (dir, "events.jsonl")
         fun quietly f =
           let
             val () = TextIO.flushOut TextIO.stdOut
             val saved = Posix.IO.dup Posix.FileSys.stdout
             val null = Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])
             val () = (Posix.IO.dup2 {old = null, new = Posix.FileSys.stdout}; Posix.IO.close null)
             fun restore () =
               (TextIO.flushOut TextIO.stdOut; Posix.IO.dup2 {old = saved, new = Posix.FileSys.stdout}; Posix.IO.close saved)
           in (f () before restore ()) handle e => (restore (); raise e) end
         fun clean () =
           (List.app (fn f => OS.FileSys.remove (OS.Path.concat (dir, f)) handle OS.SysErr _ => ())
                     ["events.jsonl", "summary.md", "junit.xml"];
            OS.FileSys.rmDir dir handle OS.SysErr _ => ())
         fun work () =
           let
             val r = quietly (fn () => Report.start {reader = Report.Log, events = evFile, total = 1, about = []})
             val badStr = "a<b&c>'\"|\r\255"
             val () = quietly (fn () =>
               Report.test (r, {path = "s/t", suite = "s", tags = ["check"], verdict = "FAIL", reason = badStr,
                                wall = Time.fromMilliseconds 10, user = Time.zeroTime, system = Time.zeroTime,
                                peakResident = 0, outputBytes = 0, kept = [], command = "", rerun = ""}))
             val ok = quietly (fn () => Report.finish (r, {cpus = 0, freed = 0, keptBytes = 0}))
             val {tests = evs, ...} = Costs.read {events = evFile, inventory = fn _ => NONE}
             val jXml =
               let val s = TextIO.openIn (OS.Path.concat (dir, "junit.xml"))
               in TextIO.inputAll s before TextIO.closeIn s end
             val sumMd =
               let val s = TextIO.openIn (OS.Path.concat (dir, "summary.md"))
               in TextIO.inputAll s before TextIO.closeIn s end
           in
             Expect.that ("failed test makes finish false", not ok);
             Expect.that ("event with non-UTF-8 byte decodes cleanly as valid JSONL", length evs = 1);
             Expect.that ("JUnit XML escapes &, <, >, ', \"",
                          String.isSubstring "&lt;" jXml andalso String.isSubstring "&amp;" jXml
                          andalso String.isSubstring "&apos;" jXml);
             Expect.that ("cpus=0 does not emit inf or nan in summary",
                          not (String.isSubstring "inf" sumMd) andalso not (String.isSubstring "nan" sumMd))
           end
       in (work () before clean ()) handle e => (clean (); raise e) end)]

  val tests =
    Test.describe "runner/props"
      (expectationTests () @ costTests () @ componentTests () @ levelTests () @ shardTests () @ retryTests () @ auditRegressionTests () @
      [Test.it "Run.run/preserves-concurrent-output" retention,
       Test.it "Run.run/prunes-read-only-and-goes-on" pruning,
       Test.property "Scheduler.simulate/after-its-dependencies" (prop afterItsDeps),
       Test.property "Scheduler.simulate/fits-the-machine" (prop fitsTheMachine),
       Test.property "Scheduler.simulate/pools-exclude" (prop poolsExclude),
       Test.property "Scheduler.simulate/exclusive-alone" (prop exclusiveAlone),
       Test.property "Scheduler.simulate/within-bounds" (prop withinBounds),
       Test.property "Scheduler.simulate/failed-first" (prop failedFirst),
       Test.property "Scheduler.priority/the-critical-path" (prop criticalPath),
       Test.property "Scheduler.simulate/graham" (fn () =>
         Prop.forAllGen (Gen.pair (Gen.list (Gen.intRange (1, 30)), Gen.intRange (1, 8)),
                         Show.pair (Show.list Show.int, Show.int))
                        (Prop.holds o graham)),
       Test.it "Scheduler.plan/a-cycle" (fn () =>
         Expect.raises ("a cycle", fn Fail _ => true | _ => false, fn () =>
           Scheduler.plan (Vector.fromList [{cost = 1.0, cpus = 1, memory = 0, pools = [], exclusive = false, failedLast = false, deps = [1]},
                                            {cost = 1.0, cpus = 1, memory = 0, pools = [], exclusive = false, failedLast = false, deps = [0]}]))),
       Test.it "Scheduler.priority/critical-path" (fn () =>
         let
           fun job (c, ds) = {cost = c, cpus = 1, memory = 0, pools = [], exclusive = false, failedLast = false, deps = ds}
           val p = Scheduler.plan (Vector.fromList [job (1.0, []), job (5.0, [0]), job (2.0, [])])
         in
           Expect.that ("the chain of 1 and 5", Real.== (Scheduler.priority (p, 0), 6.0));
           Expect.that ("alone", Real.== (Scheduler.priority (p, 2), 2.0))
         end),
       Test.it "TestHistory.record/many-in-order" (fn () =>
         (* 5000 paths in order, which a tree that is not balanced makes a list *)
         let
           val paths = List.tabulate (5000, fn i => "t/" ^ StringCvt.padLeft #"0" 5 (Int.toString i))
           val h = List.foldl (fn (p, h) => TestHistory.record (h, {path = p, wall = 1.0, passed = p <> "t/02500"})) TestHistory.empty paths
         in
           Expect.that ("every one found", List.all (fn p => isSome (TestHistory.cost (h, p))) paths);
           Expect.that ("the failed one", TestHistory.failedLast (h, "t/02500") andalso not (TestHistory.failedLast (h, "t/02501")));
           Expect.that ("in order", List.map #path (TestHistory.entries h) = paths)
         end),
       Test.it "TestHistory.shaky/a-flip-older-than-five-runs-is-not-added" (fn () =>
         let
           fun runs verdicts = List.foldl (fn (ok, h) => TestHistory.record (h, {path = "t", wall = 1.0, passed = ok})) TestHistory.empty verdicts
           fun shaky verdicts = List.exists TestHistory.shaky (TestHistory.entries (runs verdicts))
           fun flips verdicts = List.foldl (fn (e, _) => #flips e) 0 (TestHistory.entries (runs verdicts))
         in
           Expect.that ("a failure, then five passes: not added, its flip still counted",
                        not (shaky [false, true, true, true, true, true]) andalso flips [false, true, true, true, true, true] = 1);
           Expect.that ("a failure, then four passes: added", shaky [false, true, true, true, true]);
           Expect.that ("failed last: added", shaky [true, true, true, true, true, true, false]);
           Expect.that ("never changed: not added", not (shaky [true, true, true]))
         end),
       Test.it "TestHistory.read/a-file-of-before-the-verdicts" (fn () =>
         let
           val file = OS.FileSys.tmpName ()
           val s = TextIO.openOut file
           val () = TextIO.output (s, "a/old\t1.000,2.000\t1\t3\nb/old\t1.000\t0\t1\n")
           val () = TextIO.closeOut s
           val es = TestHistory.entries (TestHistory.read file)
           val () = OS.FileSys.remove file
         in
           Expect.that ("both read", List.map #path es = ["a/old", "b/old"]);
           Expect.that ("the last verdict alone", List.map #verdicts es = [[true], [false]] andalso List.map #flips es = [3, 1]);
           Expect.that ("a pass of old flips is not added, a failure is", List.map TestHistory.shaky es = [false, true])
         end),
       Test.property "TestHistory.write/read-back" (fn () =>
         Prop.forAllGen (Gen.list (Gen.triple (pathGen, Gen.intRange (0, 4000), Gen.bool)), showEntries)
                        (Prop.holds o historyRoundTrip))])
end

structure RunnerPropsMain = Main (struct val name = "runner/props" val tests = RunnerProps.tests end)
val () = RunnerPropsMain.main ()
