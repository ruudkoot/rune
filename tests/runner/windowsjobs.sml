(* Windows staging, compilation, execution, refusals and shared oracles are
   named producer/consumer cases in the same inventory as every local way. *)
structure WindowsJobs =
struct
  open Sh
  fun failure e=case e of WindowsChecks.Failed text => text | WindowsDir.Unavailable text => text
       | VMChecks.Failed text => text | VMOracles.Failed text => text | Topology.Failed text => text | _ => General.exnMessage e
  fun protect f ()=f () handle e => (say ("FAIL Windows: " ^ failure e ^ "\n");Posix.Process.exit 0w1)
  fun command ["platform-faults"]=SOME (protect PlatformFaults.one)
    | command ["oracle-staging-faults"]=SOME (protect PlatformFaults.staging)
    | command ["windows-directory"]=SOME (protect (fn () => say (WindowsDir.directory () ^ "\n")))
    | command ["windows-prepare"]=SOME (protect WindowsChecks.prepare)
    | command ["windows-compile",id,name]=SOME (protect (WindowsChecks.compile id name))
    | command ["windows-run",family,vm,name]=SOME (protect (WindowsChecks.runCase family vm name))
    | command ["windows-count",family,vm,name]=SOME (protect (WindowsChecks.count family vm name))
    | command ["windows-image",family,vm]=SOME (protect (WindowsChecks.image family vm))
    | command ["windows-refusals",family,vm]=SOME (protect (WindowsChecks.refusals family vm))
    | command ["windows-exe",source]=SOME (protect (WindowsChecks.exeOne false source))
    | command ["windows-exe","--mixed",source]=SOME (protect (WindowsChecks.exeOne true source))
    | command ["windows-exe-headers"]=SOME (protect WindowsChecks.exeHeaders)
    | command ["windows-exe-unwind"]=SOME (protect WindowsChecks.exeUnwind)
    | command ["windows-exe-bootstrap"]=SOME (protect WindowsChecks.exeBootstrap)
    | command ["windows-limits"]=SOME (protect WindowsChecks.limits)
    | command ["windows-jit-region"]=SOME (protect WindowsChecks.jitRegion)
    | command ["windows-text-prepare"]=SOME (protect WindowsChecks.textPrepare)
    | command ["windows-text-oracle",bits]=SOME (protect (WindowsChecks.textOracle bits))
    | command ["windows-text-vm",vm]=SOME (protect (WindowsChecks.textVM vm))
    | command ["windows-text-faults"]=SOME (protect WindowsChecks.textFaults)
    | command ["vm-refusals",vm,defs,directory]=SOME (protect (fn () => VMChecks.run {vm=vm,defs=defs,directory=fromRoot directory,logs=fromRoot directory}))
    | command _=NONE
  fun tags names tree=List.foldl (fn (tag,tree) => Test.tag tag tree) tree names
  (* the targets of make a subcommand runs (Test.needs): the Windows VMs
     for windows-* *)
  fun made args =
    ["bin/rune-windows", "bin/rune-suite", "bin/rune", "bin/runevm", "bin/runevm-stack", "bin/rune.rbc", "bin/rune.stack.rbc"]
    @ (case args of
         c :: _ => if String.isPrefix "windows-" c andalso c <> "windows-text-faults" andalso c <> "windows-directory"
                   then ["bin/runevm.exe", "bin/runevm32.exe", "bin/runevm-stack.exe", "bin/runevm-stack32.exe"] else []
       | [] => [])
  fun job name args after =
    Test.needs (made args) (Test.it name {program="/bin/sh",args=["sh","-c","exec \"$RUNE_TEST_ROOT\"/bin/rune-windows " ^ String.concatWith " " (List.map quote args)],
       env=NONE,dir=SOME ".",stdin=NONE,timeout=Time.fromSeconds 1800,cap=0,cpus=1,memory=500,pools=[],exclusive=false,after=after,judge=failLines} : Run.command Test.tree)
  val faults=tags ["check","component:windows","component:runtime"]
       (Test.describe "platform" [job "faults" ["platform-faults"] [],
          job "oracle-staging" ["oracle-staging-faults"] [],
          job "windows-text-faults" ["windows-text-faults"] []])
  fun tree () =
    let val selected=env ("WINDOWS_SELECTED","0")="1"
        val names=WindowsChecks.names ()
        val families=WindowsChecks.families ()
        val compilers=List.foldl (fn (f : WindowsChecks.family,values) =>
              if List.exists (fn old : WindowsChecks.family => #compilerID old= #compilerID f) values then values else values @ [f]) [] families
        val ()=if null names then raise Fail "Windows selection has no matching language fixtures" else ()
        val compile=Test.describe "compile" (List.map (fn f : WindowsChecks.family =>
             let val active=List.filter (fn name => not (isSome (WindowsChecks.skipped name))) names
             in Test.describe (#compilerID f) (List.map (fn name => job name ["windows-compile",#compilerID f,name] ["windows/prepare"]) active) end) compilers)
        fun one (f : WindowsChecks.family) =
          Test.describe (#name f) (List.map (fn vm =>
            let val vmName=OS.Path.file vm
                fun run name=case WindowsChecks.skipped name of SOME row => Test.pending (Expectations.describe row)
                     (job name ["windows-run",#name f,vm,name] []) | NONE =>
                     job name ["windows-run",#name f,vm,name] ["windows/prepare","windows/compile/" ^ #compilerID f ^ "/" ^ name]
                val full=env ("WINDOWS_FILTER","")=""
                val oracles=if not full then [] else
                     List.map (fn name => job ("count/" ^ name) ["windows-count",#name f,vm,name]
                          ["windows/prepare","windows/compile/" ^ #compilerID f ^ "/" ^ name]) WindowsChecks.layoutCases
                     @ [job "image" ["windows-image",#name f,vm] ["windows/prepare","windows/compile/" ^ #compilerID f ^ "/rt.save_restore_cross"]]
            in Test.describe vmName (List.map run names @ [job "refusals" ["windows-refusals",#name f,vm] ["windows/prepare"]] @ oracles) end) (#vms f))
        val text=tags ["test-windows-text"] (Test.describe "text"
          (job "prepare" ["windows-text-prepare"] []
           :: List.map (fn bits => job ("native-" ^ bits) ["windows-text-oracle",bits] ["windows/text/prepare"]) ["64","32"]
           @ List.map (fn vm => job vm ["windows-text-vm",vm] ["windows/text/prepare"])
             ["runevm-stack.exe","runevm-stack32.exe","runevm.exe","runevm32.exe"]))
        (* native executables for Windows (rune --native=x86_64-windows, ir-and-optimization M20) *)
        fun exeJob name args = Test.needs ["build/x86_64-windows/librunevm.a","build/x86_64-windows/native-link.txt"] (job name args ["windows/prepare"])
        fun sources directory = List.map (fn f => directory ^ "/" ^ OS.Path.file f) (glob (fromRoot directory,".sml"))
        (* (the programs with fibers of Oracles.fiberSrcs) *)
        val fiberSources = List.filter (fn f => exists (fromRoot (OS.Path.base f ^ ".vmargs"))) (sources "tests/fibers")
        val executables=Test.describe "exe"
          (List.map (fn source => exeJob (basename source) ["windows-exe","--mixed",source]) ("examples/hello.sml" :: sources "tests/aot" @ fiberSources)
           @ List.map (fn source => exeJob (basename source) ["windows-exe",source]) (List.filter (fn f => exists (String.substring (fromRoot f,0,size (fromRoot f)-4) ^ ".expected")) (sources "tests/perf"))
           @ List.map (fn name => exeJob ("lang." ^ name) ["windows-exe","tests/lang/" ^ name ^ ".sml"]) (List.filter WindowsChecks.exeRuns names)
           @ [Test.requires ["llvm-readobj"] (exeJob "@headers" ["windows-exe-headers"]),
              exeJob "@unwind" ["windows-exe-unwind"],exeJob "@bootstrap" ["windows-exe-bootstrap"]])
        val tree=Test.describe "windows" (job "prepare" ["windows-prepare"] [] :: compile :: List.map one families
                   @ (if selected then [] else [text,executables,job "jit-region" ["windows-jit-region"] ["windows/prepare"],
                                                Test.needs ["bin/rune-topology","bin/rune-topology.exe"]
                                                                  (job "limits" ["windows-limits"] ["windows/prepare"])]))
    in Test.requires ["windows"] (tags ((if selected then ["windows-selected"] else ["test-windows","nightly","windows","vm"])
                   @ ["component:windows"]) tree) end
end
