(* Timing runs are explicit, exclusive selections and never tagged check. *)
structure MeasurementJobs =
struct
  open Sh
  fun command name args exclusive =
    Test.needs ["bin/rune-measure", "bin/rune", "bin/runevm", "bin/rune-stack", "bin/runevm-stack"] (Test.it name {program=fromRoot "bin/rune-measure",args=fromRoot "bin/rune-measure"::args,
       env=NONE,dir=SOME ".",stdin=NONE,timeout=Time.fromSeconds 3600,cap=0,cpus=1,memory=1500,pools=[],exclusive=exclusive,after=[],judge=failLines} : Run.command Test.tree)
  val tree=Test.describe "measurement"
    [Test.tag "measurement-runs" (command "benchmark-fresh" ["benchmarks","time","--profile","smoke","--filter","=tak","--configs","rune","--samples","2"] true),
     Test.tag "measurement-runs" (command "benchmark-repeated" ["benchmarks","time","--profile","smoke","--filter","=tak","--configs","rune","--samples","2","--mode","repeated","--repetitions","3"] true),
     Test.tag "measurement-runs" (command "ceiling" ["ceiling","--programs","life-large","--copies","1,2","--rounds","1"] true),
     Test.tag "check" (Test.tag "quick" (Test.tag "component:perf" (command "mmu-oracles" ["mmu","--self-test"] false))),
     (* the standing gate (docs/performance.md): what it makes of planted faults, and this tree against itself *)
     Test.tag "check" (Test.tag "quick" (Test.tag "component:perf" (command "standing-gate-verdicts" ["standing-gate","--self-test"] false))),
     Test.tag "check" (Test.tag "component:perf" (command "standing-gate" ["standing-gate",".","--runs","0","--filter","=tak","--engines","interpreter,tier1,tier2"] false)),
     (* the compiler as native code making its own: in no more machine instructions than the tree of the record took *)
     Test.tag "nightly" (Test.tag "component:perf" (Test.tag "component:native" (Test.requires ["perf"] (Test.needs ["build/librunevm.a", "build/native-link.txt"]
       (command "native-compile" ["standing-gate","tests/perf/gate/native.tsv","--set","native","--engines","native","--runs","1","--budget","0","--moves","all"] false))))),
     Test.tag "check" (Test.tag "component:perf" (command "operations" ["operations","--runs","0","--engines","interpreter,tier2"] false))]
end
