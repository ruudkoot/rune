(* Windows language fixtures use Lang's existing judges. Staging and process
   adapters are Windows-specific; expectations, counts and images are shared. *)
structure WindowsChecks =
struct
  open Sh
  exception Failed of string
  type family={name:string,compiler:string,compilerID:string,native:string,vms:string list,defs:string,options:string list}
  val defaults=
    [{name="stack",compiler="bin/rune-stack",compilerID="stack",native="bin/runevm-stack",
      vms=["bin/runevm-stack.exe","bin/runevm-stack32.exe"],defs="runtime/stack/opcodes.def",options=[]},
     {name="register",compiler="bin/rune",compilerID="register",native="bin/runevm",
      vms=["bin/runevm.exe","bin/runevm32.exe"],defs="runtime/register/regs.def",options=["--jit=all"]},
     {name="register-jit",compiler="bin/rune",compilerID="register",native="bin/runevm",
      vms=["bin/runevm.exe"],defs="runtime/register/regs.def",options=["--jit=all","--jit-tier=2"]}] : family list
  fun families ()=if env ("WINDOWS_SELECTED","0")<>"1" then defaults else
       [{name="selected",compiler=env ("WINDOWS_RUNE","bin/rune-stack"),compilerID="selected",
         native=env ("WINDOWS_NATIVE","bin/runevm-stack"),vms=String.fields (fn ch => ch = #"\n") (env ("WINDOWS_VMS","bin/runevm-stack.exe\nbin/runevm-stack32.exe")),
         defs=env ("WINDOWS_DEF","runtime/stack/opcodes.def"),options=[]}]
  fun family name=case List.find (fn f : family => #name f=name) (families ()) of SOME f => f | NONE => raise Failed ("unknown Windows family " ^ name)
  fun need (ok,why)=if ok then () else raise Failed why
  fun prepare () =
    let val directory=WindowsDir.directory () ^ "/sml-" ^ OS.Path.file run
        val ()=mkdirs (run ^ "/windows")
        val vms=List.foldl (fn (f : family,values) => List.foldl (fn (vm,values) =>
                    if List.exists (fn old => old=vm) values then values else vm :: values) values (#vms f)) [] (families ())
        fun probe vm =
          let val program=fromRoot vm
              val ()=need (OS.FileSys.access (program,[OS.FileSys.A_EXEC]),"Windows VM is missing: " ^ program)
              val status=Children.exec Subprocess.unlimited (fn e => e)
                   {cmd=[program,"--version"],dir=SOME directory,stdin="",stdout=run ^ "/windows/probe.out",stderr=run ^ "/windows/probe.err",timeout=30}
          in need (status=0,"Windows VM cannot start: " ^ program) end
        val ()=mkdirs directory
        val ()=List.app probe vms
    in write (run ^ "/windows/directory",directory ^ "\n");mkdirs directory end
  fun directory ()=let val path=Hosts.trim (read (run ^ "/windows/directory"))
                   in need (path<>"","Windows staging producer did not complete");path end
  fun skipped name=List.find (fn row : Expectations.line => List.exists (fn kind => kind= #category row) ["HOST-ABSENT","XC1-NA","XC2-NA","UNTESTED","UNSUPPORTED"] andalso Expectations.glob (#path row,name))
                              (Expectations.read (fromRoot "tests/windows-skip.txt"))
  fun names ()=List.filter (fn name => String.isSubstring (env ("WINDOWS_FILTER","")) name) (List.map basename (glob (fromRoot "tests/lang",".sml")))
  fun rbc compiler name=run ^ "/windows-rbc/" ^ compiler ^ "/" ^ name ^ ".rbc"
  fun logs name=run ^ "/windows/" ^ name
  fun bits result : Supervisor.result={outcome=Supervisor.Exited result,wall=Time.zeroTime,user=Time.zeroTime,system=Time.zeroTime,
                  peakResident=0,outputBytes=0,leaked=false}
  fun wanted judge status stdout stderr=case judge (bits status,{stdout=stdout,stderr=stderr}) of NONE => () | SOME (_,why) => raise Failed why
  fun environment values =
    let val existing=String.fields (fn ch => ch = #":") (env ("WSLENV",""))
        fun present name=List.exists (fn entry => hd (String.fields (fn ch => ch = #"/") entry)=name) existing
        val required=List.filter (not o present) ["TZ","RUNEVM_INTINF","RUNEVM_JIT","RUNEVM_OPTIONS","RUNEVM_NAME"]
        val wslenv=String.concatWith ":" (required @ List.filter (fn field => field<>"") existing)
    in setEnv ("TZ","NST3:30NDT,M3.2.0,M11.1.0") (setEnv ("WSLENV",wslenv) (unsetEnv ["FORCE_COLOR","CLICOLOR_FORCE"] values)) end
  fun executeIn values name working input args =
    let val dir=logs name
        val ()=mkdirs dir
        val status=WindowsDir.reached name (dir ^ "/stdout",dir ^ "/stderr") (fn () =>
          Children.exec {addressSpace=NONE,cpuTime=NONE,fileSize=SOME (64*1024*1024),core=SOME 0} (environment o values)
           {cmd=args,dir=SOME working,stdin=input,stdout=dir ^ "/stdout",stderr=dir ^ "/stderr",timeout=900})
    in (status,dir) end
  fun execute name = executeIn (fn e => e) name
  fun wanted' (status,dir)=need (status=0,OS.Path.file dir ^ ": exit " ^ Int.toString status ^ ": " ^ firstNonEmpty (dir ^ "/stderr"))
  fun compile id name () =
    let val f=valOf (List.find (fn f : family => #compilerID f=id) (families ()))
        val output=rbc id name
        val ()=(mkdirs (OS.Path.dir output);rmTree output)
        val (status,dir)=execute ("compile/" ^ id ^ "/" ^ name) root ""
              (fromRoot (#compiler f) :: words (fromRoot ("tests/lang/" ^ name ^ ".cargs"))
                       @ ["tests/lang/" ^ name ^ ".sml","-o",output])
    in wanted (LangChecks.compileJudge (false,"tests/lang/" ^ name)) status (dir ^ "/stdout") (dir ^ "/stderr");
       need (exists output,"Windows compiler produced no bytecode") end
  fun runCase familyName vm name () =
    let val f=family familyName
        val vm=WindowsDir.program (directory ()) (fromRoot vm)
        val directory=directory () ^ "/" ^ familyName ^ "/" ^ OS.Path.file vm ^ "/" ^ name
        val ()=(rmTree directory;mkdirs (directory ^ "/tests/out"))
        val ()=MatrixLoad.copy (rbc (#compilerID f) name,directory ^ "/" ^ name ^ ".rbc")
        val base=fromRoot ("tests/lang/" ^ name)
        val input=if exists (base ^ ".stdin") then base ^ ".stdin" else ""
        val (status,dir)=execute (familyName ^ "/" ^ OS.Path.file vm ^ "/" ^ name) directory input
              (vm :: #options f @ words (base ^ ".vmargs") @ [name ^ ".rbc"] @ words (base ^ ".args"))
        val image=directory ^ "/tests/out/" ^ name ^ ".img"
        val ()=if not (exists (base ^ ".restore")) orelse not (exists image) then () else
          let val restored=dir ^ "/restore"
              val ()=mkdirs restored
              val status=WindowsDir.reached (name ^ ", restored") (dir ^ "/restored",dir ^ "/restored.err") (fn () =>
                Children.exec {addressSpace=NONE,cpuTime=NONE,fileSize=SOME (64*1024*1024),core=SOME 0} environment
                  {cmd=vm :: #options f @ words (base ^ ".restorevmargs") @ ["--restore","tests/out/" ^ name ^ ".img"]
                       @ (if exists (base ^ ".restoreargs") then "--" :: words (base ^ ".restoreargs") else []),
                   dir=SOME directory,stdin="",stdout=dir ^ "/restored",stderr=dir ^ "/restored.err",timeout=900})
              val ()=write (dir ^ "/restored.code",Int.toString status ^ "\n")
          in mkdirs (dir ^ "/tests/out");MatrixLoad.copy (image,dir ^ "/tests/out/" ^ name ^ ".img") end
    in wanted (LangChecks.runJudge (false,"tests/lang/" ^ name)) status (dir ^ "/stdout") (dir ^ "/stderr") end
  val layoutCases=["rt.gc_stress","rt.deeprec_stack","rt.closure_capture","rt.equality_structural"]
  fun endpoint f vm suffix scope : VMOracles.endpoint =
    {name=OS.Path.file vm ^ suffix,program=WindowsDir.program (directory ()) (fromRoot vm),directory=directory () ^ "/oracle/" ^ #name (f : family) ^ "/" ^ scope ^ "/" ^ OS.Path.file vm ^ suffix,
     windows=String.isSuffix ".exe" vm,options= #options f,environment=environment}
  fun count familyName vm name () =
    let val f=family familyName
        val scope="count/" ^ OS.Path.file vm ^ "/" ^ name
        val endpoints=[endpoint f (#native f) "-native" scope,endpoint f vm "-windows" scope]
        val options=words (fromRoot ("tests/lang/" ^ name ^ ".vmargs"))
    in VMOracles.count (logs ("count/" ^ familyName ^ "/" ^ OS.Path.file vm ^ "/" ^ name)) (rbc (#compilerID f) name) options endpoints end
  fun image familyName vm () =
    let val f=family familyName
    in VMOracles.images (logs ("image/" ^ familyName ^ "/" ^ OS.Path.file vm)) (rbc (#compilerID f) "rt.save_restore_cross")
                "tests/out/rt.save_restore_cross.img" [endpoint f (#native f) "-native-image" ("image/" ^ OS.Path.file vm),
                  endpoint f vm "-windows-image" ("image/" ^ OS.Path.file vm)] end
  fun refusals familyName vm () =
    let val f=family familyName
    in VMChecks.run {vm=WindowsDir.program (directory ()) (fromRoot vm),defs= #defs f,directory=directory () ^ "/refusals/" ^ familyName ^ "/" ^ OS.Path.file vm,
                     logs=logs ("refusals/" ^ familyName ^ "/" ^ OS.Path.file vm)} end
  (* ---- native executables for Windows (rune --native=x86_64-windows -o
     PROG.exe; ir-and-optimization M20) ----
     What the oracle exe (oracles.sml) holds of those for Linux: such a
     program prints, exits and errs as its bytecode does on the register VM
     here, traces included, its options from RUNEVM_OPTIONS and its name from
     RUNEVM_NAME; mixed, again with every other function left out of its
     native code and compiled at tier 2 before it starts, the second time
     with the bytecode it carries checked. *)
  fun exeLogs name=logs ("exe/" ^ name)
  fun exeMake name env args =
    let val (status,dir)=executeIn env ("exe/" ^ name) root "" (fromRoot "bin/rune" :: args)
    in need (status=0,"rune: " ^ firstNonEmpty (dir ^ "/stderr")) end
  fun runs path=Posix.FileSys.chmod (path,Posix.FileSys.S.flags [Posix.FileSys.S.irwxu]) handle OS.SysErr _ => ()
  fun exeStage name =
    let val stage=directory () ^ "/exe/" ^ name in rmTree stage;mkdirs (stage ^ "/tests/out");stage end
  (* The language's programs that native code runs there: not one that
     writes an image of its run, which it refuses -- a fork is one on
     Windows -- nor one that prints the count of instructions, which it does
     not keep (Oracles.nativeRuns). *)
  fun exeRuns name =
    let val base=fromRoot ("tests/lang/" ^ name)
    in not (exists (base ^ ".restore")) andalso not (List.exists (fn word => word="--emulate-fork") (words (base ^ ".vmargs")))
       andalso name<>"basis.runtime" andalso not (String.isSubstring "fork" (read (base ^ ".sml"))) andalso not (isSome (skipped name)) end
  fun exeOne mixed source () =
    let val name=basename source
        val base=fromRoot (String.substring (source,0,size source-4))
        val built=exeLogs name
        val ()=(rmTree built;mkdirs built)
        val ()=exeMake (name ^ "/rbc") (fn e => e) (words (base ^ ".cargs") @ [source,"-o",built ^ "/prog.rbc"])
        val input=if exists (base ^ ".stdin") then base ^ ".stdin" else ""
        val here=exeStage (name ^ "/vm")
        val ()=MatrixLoad.copy (built ^ "/prog.rbc",here ^ "/prog.rbc")
        val (wanted,vm)=executeIn (unsetEnv ["RUNEVM_OPTIONS","RUNEVM_NAME","RUNEVM_JIT"]) ("exe/" ^ name ^ "/vm") here input
              (fromRoot "bin/runevm" :: words (base ^ ".vmargs") @ ["prog.rbc"] @ words (base ^ ".args"))
        fun way (label,half,options) =
          let val ()=exeMake (name ^ "/" ^ label ^ "-made") half
                       (["--native=x86_64-windows"] @ words (base ^ ".cargs") @ [source,"-o",built ^ "/prog.exe"])
              val stage=exeStage (name ^ "/" ^ label)
              val ()=MatrixLoad.copy (built ^ "/prog.exe",stage ^ "/prog.exe")
              val ()=runs (stage ^ "/prog.exe")
              val (status,dir)=executeIn (setEnv ("RUNEVM_OPTIONS",String.concatWith " " (words (base ^ ".vmargs") @ options))
                                          o setEnv ("RUNEVM_NAME","prog.rbc") o unsetEnv ["RUNEVM_JIT"])
                    ("exe/" ^ name ^ "/" ^ label) stage input (stage ^ "/prog.exe" :: words (base ^ ".args"))
              fun as' what = need (same (vm ^ "/" ^ what,dir ^ "/" ^ what),
                                   label ^ ": " ^ what ^ " differs: " ^ difference (vm ^ "/" ^ what,dir ^ "/" ^ what))
          in as' "stdout";
             need (status=wanted,label ^ ": exits " ^ Int.toString status ^ ", not " ^ Int.toString wanted ^ ": " ^ firstNonEmpty (dir ^ "/stderr"));
             as' "stderr";
             OS.FileSys.remove (stage ^ "/prog.exe") handle OS.SysErr _ => () end
        val ()=if exists (base ^ ".expected") then need (same (base ^ ".expected",vm ^ "/stdout"),"the VM prints other than " ^ base ^ ".expected") else ()
    in way ("exe",unsetEnv ["RUNE_NATIVE_ONLY"],[]);
       if mixed then List.app (fn (half,checked) => way (half,setEnv ("RUNE_NATIVE_ONLY",half),["--jit=all","--jit-tier=2"] @ checked))
                              [("odd",[]),("even",["--check-bytecode"])] else () end

  (* Its headers by llvm-readobj, which says nothing on the standard error;
     what the loader is asked for, and no section writable and executable. *)
  fun exeHeaders () =
    let val built=exeLogs "@headers"
        val ()=(rmTree built;mkdirs built)
        val ()=exeMake "@headers/made" (fn e => e) ["--native=x86_64-windows","examples/hello.sml","-o",built ^ "/hello.exe"]
        val (status,dir)=execute "exe/@headers/readobj" root ""
              ["llvm-readobj","--file-header","--sections","--symbols","--coff-imports","--coff-basereloc","--coff-tls-directory","--unwind",built ^ "/hello.exe"]
        val ()=need (status=0 andalso read (dir ^ "/stderr")="","llvm-readobj: " ^ firstNonEmpty (dir ^ "/stderr"))
        val said=lines (read (dir ^ "/stdout"))
        fun want word=need (List.exists (String.isSubstring word) said,"the executable has no " ^ word)
        (* a section's flags are in its characteristics, one a line *)
        fun writable ([],_)=() | writable (line :: rest,seen) =
              if String.isSubstring "Section {" line then writable (rest,false)
              else if String.isSubstring "IMAGE_SCN_MEM_EXECUTE" line then writable (rest,true)
              else if seen andalso String.isSubstring "IMAGE_SCN_MEM_WRITE" line then raise Failed "a section writable and executable"
              else writable (rest,seen)
    in List.app want ["IMAGE_DLL_CHARACTERISTICS_DYNAMIC_BASE","IMAGE_DLL_CHARACTERISTICS_HIGH_ENTROPY_VA","IMAGE_DLL_CHARACTERISTICS_NX_COMPAT",
                      "IMAGE_SUBSYSTEM_WINDOWS_CUI","Name: msvcrt.dll","Name: KERNEL32.dll","rune_program"];
       need (not (List.exists (fn line => String.isSubstring "Name: lib" line andalso String.isSubstring ".dll" line) said),"a DLL of the toolchain's");
       writable (said,false) end

  (* The stack as Windows' unwinder walks it (tests/windows/unwind.c) from
     a function of the runtime that SML code calls: the SML function whose
     code it was called from, once for native code and once for the JIT's,
     then the C that entered it, down to the start code, whatever of .pdata
     and .xdata says how. *)
  fun hex text=case StringCvt.scanString (Int.scan StringCvt.HEX) text of SOME n => n | NONE => raise Failed ("not a number: " ^ text)
  fun exeUnwind () =
    let val built=exeLogs "@unwind"
        val ()=(rmTree built;mkdirs built)
        val cc=env ("WINCC","x86_64-w64-mingw32-gcc")
        fun tool name=(if String.isSuffix "gcc" cc then String.substring (cc,0,size cc-3) else "") ^ name
        val ()=wanted' (execute "exe/@unwind/build" root ""
              [cc,"-std=c17","-O2","-Wall","-Wextra","-Werror","-o",built ^ "/unwind.exe","tests/windows/unwind.c","-ldbghelp"])
        fun walk (label,half,options,inner) =
          let val exe=built ^ "/" ^ label ^ ".exe"
              val ()=exeMake ("@unwind/" ^ label ^ "-made") half ["--native=x86_64-windows","tests/aot/unwind.sml","-o",exe]
              val stage=exeStage ("@unwind/" ^ label)
              val ()=List.app (fn (from,to) => MatrixLoad.copy (from,stage ^ "/" ^ to)) [(exe,"prog.exe"),(built ^ "/unwind.exe","unwind.exe")]
              val ()=runs (stage ^ "/unwind.exe")
              fun said (what,cmd)=let val (status,dir)=execute ("exe/@unwind/" ^ label ^ "-" ^ what) root "" (cmd @ [exe])
                                  in wanted' (status,dir);List.map (String.tokens Char.isSpace) (lines (read (dir ^ "/stdout"))) end
              (* addresses as the image is linked, from its base, 0x140000000 *)
              val base=hex "140000000"
              val code=List.mapPartial (fn [at,kind,name] => if kind="T" orelse kind="t" then SOME (hex at-base,name) else NONE | _ => NONE)
                                       (said ("symbols",[tool "nm"]))
              val at=case List.find (fn (_,name) => name="p_file_write") code of SOME (at,_) => at | NONE => raise Failed "no p_file_write"
              val (jit,jitEnd)=case List.find (fn _ :: ".jit" :: _ => true | _ => false) (said ("sections",[tool "objdump","-h"])) of
                        SOME (_ :: _ :: size :: from :: _) => (hex from-base,hex from-base+hex size) | _ => raise Failed "no .jit"
              val (status,dir)=executeIn (setEnv ("RUNEVM_OPTIONS",options)) ("exe/@unwind/" ^ label) stage ""
                    [stage ^ "/unwind.exe",Int.fmt StringCvt.HEX at,"1","prog.exe"]
              val ()=need (status=0,label ^ ": " ^ firstNonEmpty (dir ^ "/stderr"))
              (* the last symbol at or before an address *)
              fun named line = case StringCvt.scanString (Int.scan StringCvt.HEX) line of
                    NONE => line
                  | SOME a => if a>=jit andalso a<jitEnd then "(jit)"
                       else #1 (List.foldl (fn ((b,name),(found,best)) => if b<=a andalso b>=best then (name,b) else (found,best)) ("?",0) code)
              val frames=List.map named (lines (read (dir ^ "/stdout")))
              val ()=write (dir ^ "/frames",String.concatWith "\n" frames ^ "\n")
              fun after (name : string) names = case names of [] => NONE | n :: rest => if n=name then SOME rest else after name rest
          in need (case frames of "p_file_write" :: next :: _ => inner next | _ => false,label ^ ": the caller of p_file_write is not SML code: " ^ String.concatWith " " frames);
             need (isSome (Option.mapPartial (after "main") (after "jit_run" frames)),label ^ ": the walk does not go on to jit_run and main: " ^ String.concatWith " " frames) end
    in walk ("native",fn e => e,"",String.isSubstring "#");
       walk ("jit",setEnv ("RUNE_NATIVE_ONLY","1-1"),"--jit=all --jit-tier=2",fn n => n="(jit)") end

  (* What a program may use of the machine (Runtime.processors; sys_win.c,
     sys_topology), as both VMs and bin/rune-topology.exe say it, and how many
     workers it has with --workers=processors: free, under
     an affinity mask of the first four hardware threads, and in a job that
     has a quarter of the machine's time (tests/windows/limits.c). And the
     machine is grouped there as it is here, where Linux has the threads
     Windows has. And with --bind each worker is held to the CPU sets of one
     group, no two to the same, and no other thread is (tests/windows/bind.sml,
     limits.exe held:4). *)
  fun limits () =
    let val built=logs "limits"
        val ()=(rmTree built;mkdirs built)
        val ()=wanted' (execute "limits/build" root ""
              [env ("WINCC","x86_64-w64-mingw32-gcc"),"-std=c17","-O2","-Wall","-Wextra","-Werror","-o",built ^ "/limits.exe","tests/windows/limits.c"])
        val ()=write (built ^ "/ask.sml","val () = print (Int.toString (Runtime.processors ()) ^ \"\\n\")\n")
        val ()=write (built ^ "/workers.sml","val () = print (Int.toString (Fiber.workers ()) ^ \"\\n\")\n")
        val ()=List.app (fn name => wanted' (execute ("limits/compile-" ^ name) root "" [fromRoot "bin/rune",built ^ "/" ^ name ^ ".sml","-o",built ^ "/" ^ name ^ ".rbc"])) ["ask","workers"]
        val ()=wanted' (execute "limits/compile-bind" root "" [fromRoot "bin/rune",fromRoot "tests/windows/bind.sml","-o",built ^ "/bind.rbc"])
        val stage=directory () ^ "/limits"
        val ()=(rmTree stage;mkdirs stage)
        val vms=["runevm.exe","runevm32.exe"]
        val ()=List.app (fn path => let val copy=stage ^ "/" ^ OS.Path.file path in MatrixLoad.copy (path,copy);runs copy end)
              ([built ^ "/limits.exe",built ^ "/ask.rbc",built ^ "/workers.rbc",built ^ "/bind.rbc",fromRoot "bin/rune-topology.exe"] @ List.map (fn vm => fromRoot ("bin/" ^ vm)) vms)
        val count=ref 0
        fun said (limit,program,args) =
          let val ()=count := !count+1
              val (status,dir)=execute ("limits/run-" ^ Int.toString (!count)) stage ""
                    (if limit="" then stage ^ "/" ^ program :: args else [stage ^ "/limits.exe",limit,program] @ args)
          in wanted' (status,dir);List.map (String.concatWith " " o String.tokens Char.isSpace) (lines (read (dir ^ "/stdout"))) end
        fun sets limit=said (limit,"rune-topology.exe",["--sets"])
        val free=Topology.machine (sets "")
        val threads=List.foldl (fn ((a,b),n) => n+b-a+1) 0 (Topology.set (#threads free))
        fun holds (limit,wanted) =
          let val (n,cores)=Topology.answers (sets limit)
              fun says program option (name,n)=need (said (limit,name,option @ [program])=[Int.toString n],limit ^ ": " ^ name ^ " does not say " ^ Int.toString n ^ ", " ^ program)
              val vm=says "ask.rbc"
              fun workers option n=says "workers.rbc" ("--workers=processors" :: option) ("runevm.exe",Int.min (n,256))
          in need (n=wanted,limit ^ ": " ^ Int.toString n ^ " processors, not " ^ Int.toString wanted);
             List.app (fn name => (vm [] (name,n);vm ["--processors=cores"] (name,cores))) vms;
             workers [] n;workers ["--processors=cores"] cores end
        fun size s=List.foldl (fn ((a,b),n) => n+b-a+1) 0 (Topology.set s)
        (* each of four workers' threads is held to the sets of one group, no two to one group where there are as
           many, and no other thread is held *)
        fun bound (kind,groups) =
          let val out=said ("held:4","runevm.exe",["--workers=4","--bind=" ^ kind,"bind.rbc"])
              fun ids line=case String.tokens Char.isSpace line of ["held",sets] => SOME (String.tokens (fn c => c = #",") sets) | _ => NONE
              fun distinct (x :: xs)=not (List.exists (fn y => y=x) xs) andalso distinct xs
                | distinct []=true
              val held=List.mapPartial ids out
              val apart=distinct (List.concat held)
          in need (length held=4 andalso List.all (fn l => List.exists (fn g => size g=length l) groups) held andalso (apart orelse length groups<4),
                   "--bind=" ^ kind ^ ": " ^ String.concatWith "; " out) end
        fun kinds k=List.concat (List.mapPartial (fn (l,s) => if l=k then SOME s else NONE) (#kinds free))
        val linux=Topology.machine (Topology.setsOf [])
    in holds ("",threads);
       bound ("pu",List.tabulate (threads,Int.toString));
       bound ("core",kinds "core");
       let val (status,dir)=execute "limits/bind-refused" stage "" [stage ^ "/runevm.exe","--workers=2","--bind=drawer","bind.rbc"]
       in need (status=2 andalso String.isSubstring "--bind=drawer: this machine is not divided so" (read (dir ^ "/stderr")),"--bind=drawer is not refused") end;
       holds ("mask:F",Int.min (4,threads));
       holds ("rate:2500",(threads+3) div 4);
       if #threads linux<> #threads free then say ("Linux has the threads " ^ #threads linux ^ " of Windows' " ^ #threads free ^ "\n") else
       (* (Windows names no die where it is the package) *)
       case Topology.differences (linux,free) of [] => ()
        | kinds => raise Failed ("Windows and Linux group the machine otherwise: " ^ String.concatWith " " kinds) end

  (* the memory of the JIT's code there (sys_code_twice; the same of the VM
     here is jit/@region): a program prints the same with that memory mapped
     twice, whose pages' protection then never changes, mapped once and
     refused, and --jit-stats says which it was; the 32-bit VM, which has no
     JIT, takes no part *)
  fun jitRegion () =
    let val program="tests/lang/basis.intinf_immediate"
        val built=logs "jit-region"
        val ()=(rmTree built;mkdirs built)
        val ()=wanted' (execute "jit-region/compile" root "" [fromRoot "bin/rune",program ^ ".sml","-o",built ^ "/prog.rbc"])
        val stage=directory () ^ "/jit-region"
        val ()=(rmTree stage;mkdirs stage)
        val ()=MatrixLoad.copy (built ^ "/prog.rbc",stage ^ "/prog.rbc")
        val vm=WindowsDir.program (directory ()) (fromRoot "bin/runevm.exe")
        fun way (name,options,said) =
          let val (status,dir)=execute ("jit-region/" ^ name) stage "" ([vm,"--jit-stats","--jit=all"] @ options @ ["prog.rbc"])
          in wanted' (status,dir);
             need (same (dir ^ "/stdout",fromRoot (program ^ ".expected")),name ^ ": does not print " ^ program ^ ".expected");
             List.app (fn text => need (String.isSubstring text (read (dir ^ "/stderr")),name ^ ": --jit-stats does not say " ^ text)) said end
        val (status,dir)=execute "jit-region/check" stage "" [vm,"--jit-check"]
    in wanted' (status,dir);
       need (String.tokens Char.isSpace (read (dir ^ "/stdout"))=["jit-check:","ok"],"--jit-check says " ^ firstNonEmpty (dir ^ "/stdout"));
       way ("twice",[],["the code's memory is mapped twice","; 0 changes of a page's protection"]);
       way ("once",["--jit-region=once"],["the code's memory is mapped once"]);
       way ("none",["--jit-region=none"],["no memory for code"]) end

  (* what the build of the compiler reads: rune.plan's files, the build
     files themselves and the basis library *)
  fun exeBootstrapInputs () =
    let fun path line=case String.tokens Char.isSpace line of
              "unit" :: _ :: p :: _ => SOME p | "input" :: p :: _ => SOME p | _ => NONE
        val listed=List.filter (fn p => exists (fromRoot p)) (List.mapPartial path (lines (read (fromRoot "rune.plan"))))
    in "rune.build" :: "build/config.sml" :: "lib/basis" :: List.filter (fn p => not (String.isPrefix "lib/basis/" p)) listed end
  (* the compiler as an executable for Windows compiles itself there, from
     a copy of its sources and the library on Windows' disk, to the bytes of
     bin/rune.rbc; and makes there, with the runtime and no tool, an
     executable of Windows, which is what --native alone makes on it *)
  fun exeBootstrap () =
    let val built=exeLogs "@bootstrap"
        val ()=(rmTree built;mkdirs built)
        val ()=exeMake "@bootstrap/made" (fn e => e) ["--native=x86_64-windows","--build","rune.build","--whole","--no-cache","-o",built ^ "/rune.exe"]
        val stage=exeStage "@bootstrap"
        val ()=wanted' (execute "exe/@bootstrap/copy" root "" (["cp","-r","--parents"] @ exeBootstrapInputs () @ [stage]))
        val ()=(mkdirs (stage ^ "/bin");MatrixLoad.copy (built ^ "/rune.exe",stage ^ "/bin/rune.exe");runs (stage ^ "/bin/rune.exe"))
        val ()=wanted' (executeIn (setEnv ("RUNEVM_OPTIONS","--heap-size 67108864")) "exe/@bootstrap/run" stage ""
              [stage ^ "/bin/rune.exe","--lib","bin/../lib","--build","rune.build","--whole","--no-cache","-o","rune.rbc"])
        val ()=need (same (fromRoot "bin/rune.rbc",stage ^ "/rune.rbc"),"the compiler on Windows makes other bytes than bin/rune.rbc")
        val ()=wanted' (execute "exe/@bootstrap/runtime" root ""
              ["cp","--parents","build/x86_64-windows/librunevm.a","build/x86_64-windows/native-link.txt","examples/hello.sml",stage])
        val ()=wanted' (execute "exe/@bootstrap/native" stage ""
              [stage ^ "/bin/rune.exe","--lib","bin/../lib","--native","examples/hello.sml","-o","hello.exe"])
        val ()=runs (stage ^ "/hello.exe")
        val (status,dir)=execute "exe/@bootstrap/hello" stage "" [stage ^ "/hello.exe"]
    in wanted' (status,dir);
       need (read (dir ^ "/stdout")="Hello, world!\n","an executable made on Windows prints " ^ firstNonEmpty (dir ^ "/stdout"));
       rmTree stage end

  (* The wide-API C helper remains an independent oracle. SML owns its
     build/staging, VM matrix, deadlines and verdicts. *)
  val textOutput=run ^ "/windows-text"
  fun textAccepted status output required =
    status=0 andalso not (List.exists (String.isPrefix "FAIL ") (lines output))
    andalso List.all (fn name => List.exists (fn line => Hosts.trim line="PASS windows.text/" ^ name) (lines output)) required
  fun textExecute name working args required =
    let val (status,dir)=execute ("text/" ^ name) working "" args
        val output=read (dir ^ "/stdout")
    in need (textAccepted status output required,
             "Windows text " ^ name ^ ": exit " ^ Int.toString status ^ "\n" ^ output ^ read (dir ^ "/stderr")) end
  fun textPrepare () =
    let val ()=mkdirs textOutput
        fun helper bits = textExecute ("build-" ^ bits) root
          [env (if bits="64" then "WINCC" else "WINCC32",
                if bits="64" then "x86_64-w64-mingw32-gcc" else "i686-w64-mingw32-gcc"),
           "-std=c17","-O2","-Wall","-Wextra","-Werror","-D__USE_MINGW_ANSI_STDIO=1","-municode","-Iruntime",
           "-o",textOutput ^ "/interop" ^ bits ^ ".exe","tests/windows/interop.c","runtime/topology.c","runtime/sys/sysfs.c",
           "-lws2_32","-ladvapi32","-lshell32","-luser32","-lpsapi","-liphlpapi"] []
        fun probe target = textExecute ("compile-" ^ target) root
          [fromRoot (env ("RUNE","bin/rune")),"--target=" ^ target,"tests/windows/probe.sml",
           "-o",textOutput ^ "/probe-" ^ target ^ ".rbc"] []
    in List.app helper ["64","32"];List.app probe ["stack","registers"] end
  fun textStage name bits =
    let val stage=WindowsDir.directory () ^ "/text-sml-" ^ OS.Path.file run ^ "/" ^ name
        val ()=(rmTree stage;mkdirs stage)
        val ()=MatrixLoad.copy (textOutput ^ "/interop" ^ bits ^ ".exe",stage ^ "/interop.exe")
    in stage end
  fun textOracle bits () =
    let val stage=textStage ("oracle" ^ bits) bits
    in textExecute ("oracle" ^ bits) stage [stage ^ "/interop.exe"]
         ["utf16-to-utf8","reject-malformed-and-cesu8","environment-over-64k",
          "root-rmdir","registry-cleanup","spawn-explicit-wide-env","unicode-program-remove"] end
  fun textVM vm () =
    let val stack=String.isPrefix "runevm-stack" vm
        val target=if stack then "stack" else "registers"
        val compiler=if stack then "rune.stack.rbc" else "rune.rbc"
        val bits=if String.isSuffix "32.exe" vm then "32" else "64"
        val stage=textStage vm bits
        val ()=List.app (fn (source,name) => MatrixLoad.copy (source,stage ^ "/" ^ name))
          [(fromRoot ("bin/" ^ vm),"vm-\206\187.exe"),(textOutput ^ "/probe-" ^ target ^ ".rbc","probe.rbc"),
           (fromRoot ("bin/" ^ compiler),"compiler.rbc")]
        fun available name = List.exists (fn dir => OS.FileSys.access
            (OS.Path.concat (if dir="" then "." else dir,name),[OS.FileSys.A_EXEC]) handle OS.SysErr _ => false)
            (String.fields (fn ch => ch = #":") (env ("PATH","")))
        val converter=if available "wslpath" then SOME "wslpath" else if available "cygpath" then SOME "cygpath" else NONE
        val lib=case converter of NONE => fromRoot "lib" | SOME tool =>
          Hosts.trim (WindowsDir.command ("text-lib-" ^ vm) root "" [tool,"-w",fromRoot "lib"])
        val ()=textExecute (vm ^ "/probe") stage [stage ^ "/interop.exe","--vm","./vm-\206\187.exe","probe.rbc"]
          ["vm-wide-arguments","vm-wide-environment","vm-fork-status","vm-current-directory"]
    in textExecute (vm ^ "/compile") stage
         [stage ^ "/interop.exe","--compile","./vm-\206\187.exe","compiler.rbc",lib,target]
         ["native-source","windows-compiler-unicode-source","native-compile","windows-compiler-result"] end
  fun textFaults () =
    let val ok="PASS windows.text/probe\n"
        fun reject (name,status,output)=need (not (textAccepted status output ["probe"]),"text verdict accepted " ^ name)
    in need (textAccepted 0 ok ["probe"],"text verdict rejected success");
       List.app reject [("empty output",0,""),("wrong label",0,"PASS windows.text/other\n"),
         ("nonzero after PASS",7,ok),("FAIL after PASS",0,ok ^ "FAIL windows.text/later\n"),
         ("timeout",124,ok)] end
end
