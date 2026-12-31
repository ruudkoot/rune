(* Build/install scenarios use the same inventory and supervisor as every
   other suite. Producer dependencies make fixture/cache ordering explicit. *)
structure ScenarioJobs =
struct
  open Sh
  fun context suite = Scenarios.create suite (env ("SCENARIO_RUNE", "bin/rune"))
  fun fail message = (say ("FAIL scenario: " ^ message ^ "\n"); Posix.Process.exit 0w1)
  fun protect f () = f () handle Scenarios.Failed message => fail message
    | InstallChecks.Failed message => fail message | DistChecks.Failed message => fail message
    | ArchiveCheck.Invalid message => fail message | BinaryFixtures.Invalid message => fail message
    | e => fail (General.exnMessage e)
  fun command ["scenario-prepare", "deps"] = SOME (protect (Scenarios.depsPrepare (context "deps")))
    | command ["scenario-prepare", "buildfile"] = SOME (protect (Scenarios.buildPrepare (context "buildfile")))
    | command ["scenario-prepare", "units"] = SOME (protect (Scenarios.unitsPrepare (context "units")))
    | command ["scenario-deps", name] = SOME (protect (Scenarios.deps (context "deps") name))
    | command ["scenario-buildfile", name] = SOME (protect (Scenarios.build (context "buildfile") name))
    | command ["scenario-dynamic", name] = SOME (protect (Scenarios.dynamic (context ("dynamic/" ^ name)) name))
    | command ["scenario-unit-build", name, build, target] = SOME (protect (Scenarios.unitBuild (context "units") name build target))
    | command ["scenario-unit-load", name, target] = SOME (protect (Scenarios.unitLoad (context "units") name target))
    | command ["scenario-unit-warm", name, target] = SOME (protect (Scenarios.unitWarm (context "units") name target))
    | command ["scenario-unit-loader", target, name] = SOME (protect (Scenarios.loader (context "units") target name))
    | command ["scenario-install", "stale"] = SOME (protect InstallChecks.stale)
    | command ["scenario-install", name] = SOME (protect (InstallChecks.installed name))
    | command ["scenario-dist-prepare"] = SOME (protect DistChecks.setup)
    | command ["scenario-dist-archives"] = SOME (protect DistChecks.archives)
    | command ["scenario-dist-ffi"] = SOME (protect DistChecks.ffiArchives)
    | command ["scenario-dist-rhc"] = SOME (protect DistChecks.rhcArchives)
    | command ["scenario-dist-rscheme"] = SOME (protect DistChecks.rschemeArchives)
    | command ["scenario-dist-rlisp"] = SOME (protect DistChecks.rlispArchives)
    | command ["scenario-dist-metadata"] = SOME (protect DistChecks.rejectedMetadata)
    | command ["scenario-dist-installer"] = SOME (protect DistChecks.installer)
    | command ["scenario-dist-frozen"] = SOME (protect DistChecks.frozen)
    | command ["scenario-dist-native"] = SOME (protect DistChecks.native)
    | command ["scenario-dist-windows-native"] = SOME (protect DistChecks.windowsNative)
    | command ["scenario-dist-binaries"] = SOME (protect DistChecks.binaryHeaders)
    | command ["scenario-dist-windows"] = SOME (protect DistChecks.windows)
    | command ["scenario-vscode-stage"] = SOME (protect VSCodeChecks.stage)
    | command ["scenario-vscode-archive",file] = SOME (protect(fn()=>VSCodeChecks.archive file))
    | command ["scenario-archive-faults"] = SOME (protect ArchiveCheck.faults)
    | command _ = NONE
  fun tagged tags tree = List.foldl (fn (tag, tree) => Test.tag tag tree) tree tags
  (* a scenario that cannot run here says SKIP, with why *)
  fun skipping (result, files) =
    case failLines (result, files) of
      SOME failure => SOME failure
    | NONE => if String.isPrefix "SKIP " (read (#stdout files)) then SOME ("SKIP", firstNonEmpty (#stdout files)) else NONE
  (* the targets of make a scenario runs (Test.needs): the distribution's
     programs for dist and vscode, and the frozen Basis for the one that
     ships it; for install the build tool's bytecode,
     which scripts/install.sh runs and packs where it lies in bin/, the REPL,
     its debug adapter and its kernel, which it installs where they are built
     and the installed tree runs, and a host's build of the compiler, which a
     host's install installs *)
  fun made args =
    ["bin/rune-scenarios", "bin/rune", "bin/runevm", "bin/runevm-stack", "bin/rune-build", "bin/rune.rbc"]
    @ (case args of
         c :: rest =>
           if c = "scenario-dist-native" then ["build/librunevm.a", "build/native-link.txt"]
           else if c = "scenario-dist-windows-native"
           then ["bin/runevm.exe", "build/x86_64-windows/librunevm.a", "build/x86_64-windows/native-link.txt"]
           else if String.isPrefix "scenario-dist" c
           then ["bin/rhc", "bin/rscheme", "bin/rlisp", "bin/rprolog", "bin/rune-repl", "bin/runeffi", "bin/runedoc"]
                @ (if c = "scenario-dist-frozen" then ["lib/cache/indexes"] else [])
           else if String.isPrefix "scenario-vscode" c then ["bin/runelsp.rbc", "bin/dist/runevm"]
           else if c = "scenario-install"
           then "bin/rune-build.rbc"
                :: (case rest of
                      [h] => if h = "stale" then []
                             else ["bin/rune-repl", "bin/rune-dap", "bin/rune-kernel"] @ (if h = "rbc" then [] else ["bin/rune-" ^ h])
                    | _ => [])
           else []
       | [] => [])
  fun job name args after pools = Test.needs (made args) (Test.it name {program = "/bin/sh",
    args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-scenarios " ^ String.concatWith " " (List.map quote args)],
    env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 3600, cap = 0, cpus = 1,
    memory = 1000, pools = pools, exclusive = false, after = after, judge = skipping} : Run.command Test.tree)
  fun group name tag components nodes = tagged (["check", tag, "scenarios-" ^ name, "component:build"] @ List.map (fn c => "component:" ^ c) components)
                                           (Test.describe name nodes)
  fun tree () =
    let val deps = group "deps" "test-deps" []
          (job "prepare" ["scenario-prepare", "deps"] [] [] :: List.map
            (fn name => job name ["scenario-deps", name] ["scenarios/deps/prepare"] []) Scenarios.depsCases)
        val builds = group "buildfile" "test-build" []
          (job "prepare" ["scenario-prepare", "buildfile"] [] [] :: List.map
            (fn name => job name ["scenario-buildfile", name] (["scenarios/buildfile/prepare"]
                    @ (if name = "missing-variable" then ["scenarios/buildfile/path-variable"] else [])) []) Scenarios.buildCases)
        val dynamic = group "dynamic" "test-dynamic" ["compiler"]
          (List.map (fn name => job name ["scenario-dynamic", name] [] []) Scenarios.dynamicCases)
        fun cold name build target = name ^ "/" ^ build ^ "/" ^ target
        fun warm name target = name ^ "/warm/" ^ target
        fun unit name build target =
          let val path = cold name build target
              val expected = fromRoot ("tests/units/" ^ name ^ "/" ^
                 (if build = "whole" andalso exists (fromRoot ("tests/units/" ^ name ^ "/whole.expected")) then "whole.expected" else "expected"))
              val valid = String.isSubstring "compile: 0\n" (read expected)
          in job path ["scenario-unit-build", name, build, target] ["scenarios/units/prepare"] ["unit-scenario-cache"]
             :: (if build <> "units" orelse not valid then [] else
                  [job (name ^ "/loaded/" ^ target) ["scenario-unit-load", name, target] ["scenarios/units/" ^ path] [],
                   job (warm name target) ["scenario-unit-warm", name, target] ["scenarios/units/" ^ path] ["unit-scenario-cache"]]) end
        fun loader target name =
          let val other = if target = "stack" then "registers" else "stack"
              val after = ["scenarios/units/" ^ cold "twice" "units" target]
                 @ (if name = "other-compile" then ["scenarios/units/" ^ cold "across" "units" target] else [])
                 @ (if name = "other-set" then ["scenarios/units/" ^ cold "twice" "units" other] else [])
                 @ (if name = "restored" then ["scenarios/units/loader/" ^ target ^ "/saved"] else [])
          in job ("loader/" ^ target ^ "/" ^ name) ["scenario-unit-loader", target, name] after [] end
        val units = group "units" "check-units" []
          (job "prepare" ["scenario-prepare", "units"] [] []
            :: List.concat (List.map (fn name => List.concat (List.map (fn build =>
                   List.concat (List.map (unit name build) Scenarios.targets)) ["whole", "units"])) (Scenarios.unitNames ()))
            @ List.concat (List.map (fn target => List.map (loader target) Scenarios.loaderCases) Scenarios.targets))
        val installHosts = String.tokens (fn c => c = #",") (env ("SCENARIO_INSTALL_HOSTS", "rbc,mlton,smlnj-legacy"))
        fun installOf name = Test.requires (["native-host"] @ (if name = "rbc" then [] else [name]))
                               (job name ["scenario-install", name] [] [])
        (* Rune's install in check; a host's build installed, in the host's
           suite, nightly (as Lang.hostTags) *)
        val install = group "install" "test-install" ["dist"]
          (List.map installOf (List.filter (fn n => n = "rbc") installHosts)
           @ [job "stale" ["scenario-install", "stale"] [] []])
        val hostInstalls = tagged (["test-install", "scenarios-install", "component:build", "component:dist"])
          (Test.describe "install"
            (List.map (fn name => tagged ["nightly", "host:" ^ name] (installOf name)) (List.filter (fn n => n <> "rbc") installHosts)))
        val dist = Test.requires ["gzip", "unzip", "tar"]
          (tagged ["test-dist", "scenarios-dist", "component:build", "component:dist"] (Test.describe "dist"
          [tagged ["check"] (Test.describe ""
          [job "prepare" ["scenario-dist-prepare"] [] [],
           job "archives" ["scenario-dist-archives"] ["scenarios/dist/prepare"] [],
           job "ffi" ["scenario-dist-ffi"] ["scenarios/dist/prepare"] [],
           (* rhc's too: it packs bin/rhc.rbc and bin/rhc.layer, and the
              installed rhc compiles and runs a program of Haskell 98, so a
              change of rhc's selects it (--component rhc, --changed) *)
           tagged ["component:rhc"] (job "rhc" ["scenario-dist-rhc"] ["scenarios/dist/prepare"] []),
           job "rscheme" ["scenario-dist-rscheme"] ["scenarios/dist/prepare"] [],
           job "rlisp" ["scenario-dist-rlisp"] ["scenarios/dist/prepare"] [],
           job "metadata" ["scenario-dist-metadata"] ["scenarios/dist/prepare"] [],
           job "installer" ["scenario-dist-installer"] ["scenarios/dist/archives"] [],
           job "frozen" ["scenario-dist-frozen"] ["scenarios/dist/prepare"] [],
           Test.requires ["native-host"] (job "native" ["scenario-dist-native"] ["scenarios/dist/prepare"] []),
           job "binaries" ["scenario-dist-binaries"] ["scenarios/dist/prepare"] [],
           job "faults" ["scenario-archive-faults"] [] []]),
           tagged ["test-windows", "nightly", "windows", "vm"]
             (Test.requires ["windows-installer"]
               (job "windows" ["scenario-dist-windows"] ["scenarios/dist/archives", "scenarios/dist/rhc", "scenarios/dist/rscheme", "scenarios/dist/rlisp"] [])),
           tagged ["test-windows", "nightly", "windows", "vm"]
             (Test.requires ["windows-installer"] (job "windows-native" ["scenario-dist-windows-native"] ["scenarios/dist/prepare"] []))]))
        val vscode=tagged ["check","test-vscode","component:build","component:lsp","component:dist"]
          (Test.describe "vscode"
            [job "staging" ["scenario-vscode-stage"] [] [],
             Test.needs ["bin/rune-build"] (Test.it "versions" {program=fromRoot "bin/rune-build",args=["rune-build","package-lsp","--self-test"],env=NONE,dir=SOME ".",
               stdin=NONE,timeout=Time.fromSeconds 30,cap=0,cpus=1,memory=128,pools=[],exclusive=false,after=[],judge=failLines}),
             Test.requires ["vscode-node"] (Test.it "client" {program="/bin/sh",args=["sh","-c","exec node \"$RUNE_TEST_ROOT\"/editors/vscode/test/client.test.cjs"],
               env=NONE,dir=SOME ".",stdin=NONE,timeout=Time.fromSeconds 30,cap=0,cpus=1,memory=256,
               pools=[],exclusive=false,after=[],judge=failLines})])
    in Test.describe "scenarios" [deps, builds, dynamic, units, install, hostInstalls, dist, vscode] end
  val capabilities =
    [{name = "vscode-node", probe = "node -e 'require(\"node:test\")'", hint = "install Node.js 18 or later for the VS Code client tests"},
     {name = "gzip", probe = "command -v gzip", hint = "install gzip for distribution decoding"},
     {name = "unzip", probe = "command -v unzip", hint = "install unzip for distribution decoding"},
     {name = "tar", probe = "command -v tar", hint = "install tar for distribution extraction"},
     {name = "windows-installer", probe = "command -v cmd.exe && bin/rune-test windows-directory",
      hint = "Windows interop and a staging directory from RUNE_WINDOWS_DIR"}]
end
