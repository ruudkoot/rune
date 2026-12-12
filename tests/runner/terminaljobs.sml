(* Terminal scenarios are ordinary inventory cases; capability is the
   runtime PTY, independent of tmux or a Python installation. *)
structure TerminalJobs =
struct
  open Sh
  fun tags names tree=List.foldl (fn (name,tree) => Test.tag name tree) tree names
  (* the targets of make a subcommand runs (Test.needs): the Windows VM and
     launcher for windows-* *)
  fun made args =
    ["bin/rune-terminal", "bin/rune", "bin/runevm", "bin/rune-repl.img"]
    @ (case args of c :: _ => if String.isPrefix "windows-" c then ["bin/runevm.exe", "bin/rune-repl.cmd"] else [] | [] => [])
  fun job name args after =Test.needs (made args) (Test.it name
      {program="/bin/sh",args=["sh","-c","exec \"$RUNE_TEST_ROOT\"/bin/rune-terminal " ^ String.concatWith " " (List.map quote args)],
       env=NONE,dir=SOME ".",stdin=NONE,timeout=Time.fromSeconds 300,cap=0,cpus=1,memory=1000,pools=[],exclusive=false,after=after,judge=failLines} : Run.command Test.tree)
  val files=glob (fromRoot "tests/terminal",".script")
  val scripts=List.map (fn file => OS.Path.base (OS.Path.file file)) files
  val raw=List.map (fn file => OS.Path.base (OS.Path.file file)) (glob (fromRoot "tests/terminal",".pty"))
  val windows=List.map (fn file => OS.Path.base (OS.Path.file file)) (List.filter (fn file => firstLine file="# windows") files)
  val covers=["covers:tests/terminal/*","covers:tests/runner/terminal*.sml","covers:tests/runner/displayfixture.sml","covers:lib/terminal/*","covers:lib/test/runner/report*.sml","covers:lib/basis/pty*.sml"]
  val base=Test.requires ["pty"] (tags (["check","test-terminal"] @ covers)
      (Test.describe "terminal" (job "prepare" ["prepare"] [] ::
          List.map (fn name => job name ["one",name] ["terminal/prepare"]) scripts @
          List.map (fn name => job name ["raw-one",name] ["terminal/prepare"]) raw @
          [job "runner-display" ["display"] ["terminal/prepare"],
           Test.requires ["cc"] (job "races" ["races"] ["terminal/prepare"]),
           Test.requires ["cc"] (job "faults" ["faults"] ["terminal/prepare"])])))
  val windowsTree=Test.requires ["windows"] (tags (["test-windows","nightly","windows","vm"] @ covers)
      (Test.describe "terminal" (job "windows-prepare" ["windows-prepare"] ["terminal/prepare"] ::
           List.map (fn bits => Test.describe ("windows-" ^ bits)
             (List.map (fn name => job name ["windows-one",bits,name] ["terminal/windows-prepare"]) windows @
                  [job "rune-repl.cmd" ["windows-cmd",bits] ["terminal/windows-prepare"]])) ["64","32"])))
  val tree=Test.describe "" [base,windowsTree]
  (* a PTY opened and resized by the runner's VM, as bin/rune-terminal
     probe does: a capability of the machine and of bin/runevm, which make
     builds first *)
  fun probe () =
    let val windows=List.exists (fn (key,value) => key="sysname" andalso value="Windows") (Posix.ProcEnv.uname ())
        val shell=if windows then valOf (OS.Process.getEnv "COMSPEC") else "/bin/sh"
        val args=if windows then [shell,"/d","/c","exit 0"] else [shell,"-c","exit 0"]
        val s=Pty.spawn {program=shell,args=args,env=NONE,dir=NONE,columns=80,rows=24}
        val ()=Pty.resize (s,{columns=81,rows=25})
        val status=Subprocess.wait (SOME (Pty.process s))
        val ()=Pty.close s
    in if #status status=Posix.Process.W_EXITED then say "PTY available\n"
       else (say "PTY capability child failed\n";Posix.Process.exit 0w1) end
  fun command ["pty-probe"]=SOME probe
    | command _=NONE
  val capabilities=[{name="pty",probe="bin/rune-test pty-probe",hint="build a VM with POSIX PTY support or Windows ConPTY"}]
end
