(* Final Make recipe audit: C fixtures remain independent subjects, while
   SML schedules them, bounds execution and checks every verdict. *)
structure BuildChecks =
struct
  open Sh
  fun tagged tags tree=List.foldl (fn (tag,tree) => Test.tag tag tree) tree tags
  (* the targets of make a subcommand runs (Test.needs) *)
  fun made args = ["bin/rune","bin/runevm"] @ (case args of ["build-migrate"] => ["bin/rune-migrate"] | _ => [])
  fun job name args after=Test.needs (made args) (Test.it name
    {program="/bin/sh",args=["sh","-c","exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map quote args)],
     env=NONE,dir=SOME ".",stdin=NONE,timeout=Time.fromSeconds 1800,cap=0,cpus=1,memory=1000,
     pools=[],exclusive=false,after=after,judge=failLines} : Run.command Test.tree)
  fun executable name program args=Test.needs [program] (Test.it name
    {program=fromRoot program,args=program::args,env=NONE,dir=SOME ".",stdin=NONE,
     timeout=Time.fromSeconds 300,cap=0,cpus=1,memory=500,pools=[],exclusive=false,after=[],judge=failLines} : Run.command Test.tree)
  val portableFiles=["runtime/register/jit/emit.c","runtime/register/jit/masm.c","runtime/register/jit/masm.h","runtime/register/jit/divplan.h",
       "runtime/register/jit/compile.c","runtime/register/jit/compile.h","runtime/register/jit/dump.c","runtime/register/jit.c"]
  fun encoderFree text =
    let fun word c=Char.isAlphaNum c orelse c = #"_"
        fun starts prefix i=i<=size text-size prefix andalso String.substring (text,i,size prefix)=prefix
        fun loop i=if i=size text then true else
          if (i=0 orelse not (word (String.sub (text,i-1)))) andalso
             List.exists (fn prefix => starts prefix i) ["x64_","a64_","X64","A64"]
          then false else loop (i+1)
    in loop 0 end
  fun asmCheck ()=List.app (fn file => if exists file andalso encoderFree (read file) then () else
      say ("FAIL JIT encoder independence: " ^ file ^ " names an encoder or is missing\n")) portableFiles
  fun asmFaults ()=List.app (fn (text,expected) => if encoderFree text=expected then () else
      say ("FAIL JIT encoder guard vector: " ^ String.toString text ^ "\n"))
      [("asm_emit",true),("prefix_x64_safe",true),("x64_bad",false),(" a64_bad",false),
       ("X64",false),("A64Assembler",false),("aX64",true),("/* X64 */",false)]
  fun directory ()=let val out=run ^ "/register-jit" in mkdirs out;out end
  fun execute label args seconds =
    let val out=directory ()
    in Children.exec {addressSpace=NONE,cpuTime=NONE,fileSize=SOME (16*1024*1024),core=SOME 0} (fn e => e)
        {cmd=args,dir=SOME root,stdin="",stdout=out ^ "/" ^ label ^ ".out",stderr=out ^ "/" ^ label ^ ".err",timeout=seconds} end
  fun compile ()=if execute "compile" [fromRoot "bin/rune",fromRoot "tests/lang/rt.deeprec_stack.sml","-o",directory () ^ "/deeprec.rbc"] 600=0
       then () else say "FAIL JIT deep recursion: compilation failed\n"
  val modes=[("all",["--jit=all"]),("tiered",["--jit=baseline","--jit-calls=1","--jit-work=1","--jit-stress=3"]),
             ("callret",["--jit=all","--jit-returns=call"])]
  fun deep name =
    let val flags=case List.find (fn (label,_) => label=name) modes of SOME (_,flags) => flags | NONE => raise Fail "unknown JIT recursion mode"
        (* POSIX sh provides only the OS stack-limit operation; arguments,
           cases, deadlines and exact output checks are owned by SML. *)
        val status=execute name (["/bin/sh","-c","ulimit -s 1024 && exec \"$@\"","jit-stack",fromRoot "bin/runevm"] @ flags @ [directory () ^ "/deeprec.rbc"]) 300
    in if status=0 andalso same (directory () ^ "/" ^ name ^ ".out","tests/lang/rt.deeprec_stack.expected") then ()
       else say ("FAIL JIT deep recursion: " ^ name ^ " differs or exits unsuccessfully\n") end
  fun compilerLayout () =
    let
      val dir = run ^ "/compiler-layout"
      val () = mkdirs (dir ^ "/nested")
      val () = write (dir ^ "/root.build", "(* outer (* nested *) comment *)\nuse nested/part.build\nfiles second.sml end\nuse nested/part.build\n")
      val () = write (dir ^ "/nested/part.build", "files first.sml end\n")
      val () = write (dir ^ "/nested/first.sml", "structure First = struct end\n")
      val () = write (dir ^ "/second.sml", "structure Second = struct end\n")
      fun invoke name args =
        let val output = dir ^ "/" ^ name ^ ".out"
            val errors = dir ^ "/" ^ name ^ ".err"
            val status = exec {cmd = args, dir = SOME root, stdin = "", stdout = output, stderr = errors, timeout = 60}
        in (status, read output, read errors) end
      (* what a host reads: the build's plan, by scripts/plan-files.sh *)
      fun hostList (label, build, flags) =
        let val (status, text, errors) = invoke (label ^ "-plan") ([fromRoot (env ("RUNE", "bin/rune"))] @ flags @ ["--plan", build])
            val () = if status = 0 then () else raise Fail ("compiler layout: no plan of " ^ build ^ ": " ^ errors)
            val () = write (dir ^ "/" ^ label ^ ".plan", text)
        in invoke label ["sh", fromRoot "scripts/plan-files.sh", dir ^ "/" ^ label ^ ".plan"] end
      val (status, listed, _) = hostList ("bootstrap", dir ^ "/root.build", [])
      val expected = [dir ^ "/nested/first.sml", dir ^ "/second.sml"]
      val () = if status = 0 andalso lines listed = expected then () else say "FAIL compiler layout: bootstrap use/order differs\n"
      val (status, compiled, _) = invoke "compiler" [fromRoot (env ("RUNE", "bin/rune")), "--build-list", dir ^ "/root.build"]
      val () = if status = 0 andalso lines compiled = expected then () else say "FAIL compiler layout: compiler build-list differs\n"
      (* functors marked to be inlined across units (docs/build.md): no file
         to either list, and the manifest's # inline: line *)
      val () = write (dir ^ "/inline.build", "inline functor Make Other end\nuse nested/part.build\nfiles second.sml end\n")
      val (status, listed, _) = hostList ("inline-bootstrap", dir ^ "/inline.build", [])
      val () = if status = 0 andalso lines listed = expected then () else say "FAIL compiler layout: bootstrap list with inline functor differs\n"
      val (status, compiled, _) = invoke "inline-compiler" [fromRoot (env ("RUNE", "bin/rune")), "--build-list", dir ^ "/inline.build"]
      val () = if status = 0 andalso lines compiled = expected then () else say "FAIL compiler layout: build-list with inline functor differs\n"
      val () = write (dir ^ "/library.build", "inline functor Make Other end\nannotate \"demand\" in use nested/part.build end\n")
      val (status, index, _) = invoke "library" [fromRoot (env ("RUNE", "bin/rune")), "--basis-index", dir]
      val () = if status = 0 andalso String.isSubstring "nested/first.sml | demand" index then ()
               else say "FAIL compiler layout: library index did not follow annotated use\n"
      val () = if String.isSubstring "\n# inline: Make Other\n" index then ()
               else say "FAIL compiler layout: library index did not carry the inline functors\n"
      val () = write (dir ^ "/cycle.build", "use cycle.build\n")
      val (status, _, errors) = invoke "cycle" [fromRoot (env ("RUNE", "bin/rune")), "--plan", dir ^ "/cycle.build"]
      val ()=if status <> 0 andalso String.isSubstring "uses itself" errors then () else say "FAIL compiler layout: cyclic use was accepted\n"
      (* a library's final files come last in a host's list, as in --build-list *)
      val fixtures = dir ^ "/lib"
      val () = (rmTree fixtures; mkdirs (fixtures ^ "/fx"))
      val () = Posix.FileSys.symlink {old = fromRoot "lib/basis", new = fixtures ^ "/basis"}
      val () = write (fixtures ^ "/fx/library.build", "annotate \"final\" in last.sml end\nfirst.sml\n")
      val () = write (fixtures ^ "/fx/last.sml", "val () = print \"last\\n\"\n")
      val () = write (fixtures ^ "/fx/first.sml", "structure Fx = struct val x = 1 end\n")
      val () = write (dir ^ "/finals.build", "libraries fx end\nfiles second.sml end\n")
      val (status, listed, _) = hostList ("finals", dir ^ "/finals.build", ["--lib", fixtures])
      val (_, compiled, _) = invoke "finals-compiler" [fromRoot (env ("RUNE", "bin/rune")), "--lib", fixtures, "--build-list", dir ^ "/finals.build"]
      val () = if status = 0 andalso listed = compiled andalso
                  List.map OS.Path.file (lines listed) = ["first.sml", "second.sml", "last.sml"] then ()
               else say ("FAIL compiler layout: a host's list puts a library's final file elsewhere: " ^ listed ^ "\n")
      (* and what a host cannot read it refuses: a build file, a word a plan of
         version 1 does not have, a path that is escaped *)
      fun refused (label, text, why) =
        let val () = write (dir ^ "/" ^ label ^ ".plan", text)
            val (status, listed, errors) = invoke label ["sh", fromRoot "scripts/plan-files.sh", dir ^ "/" ^ label ^ ".plan"]
        in if status <> 0 andalso listed = "" andalso String.isSubstring why errors then ()
           else say ("FAIL compiler layout: a host read " ^ label ^ ": " ^ listed ^ errors ^ "\n") end
      val () = refused ("not-a-plan", read (dir ^ "/root.build"), "not a plan of version 1")
      val () = refused ("unknown-word", "rune-plan 1\nbasis demand\nprogram\n  unit a.sml a.sml ascii\n  edge a.sml b.sml\nend\n", "has no edge")
      val () = refused ("escaped", "rune-plan 1\nbasis demand\nprogram\n  unit a%20b.sml a%20b.sml ascii\nend\n", "a path a host cannot read")
      (* a step's output a host reads as a file; a file a preprocessor makes
         what is compiled of, it cannot compile, and refuses *)
      val () = write (dir ^ "/stepped.plan", "rune-plan 2\nbasis demand\ngenerate /bin/sh .\n  argument t.sh\n  reads t.sh\n"
                                             ^ "  writes a.sml\nend\nprogram\n  unit a.sml a.sml ascii\nend\n")
      val (status, listed, errors) = invoke "stepped" ["sh", fromRoot "scripts/plan-files.sh", dir ^ "/stepped.plan"]
      val () = if status = 0 andalso listed = "a.sml\n" then ()
               else say ("FAIL compiler layout: a host did not read a plan of version 2: " ^ listed ^ errors ^ "\n")
      val () = refused ("preprocessed", "rune-plan 2\nbasis demand\npreprocessor p /bin/sh .\nend\nprogram\n"
                                        ^ "  unit a.sml a.sml ascii preprocess=p\nend\n", "a file a host cannot compile")
      val ()=write (dir ^ "/annotated.build","annotate \"unicode\" \"allowPrim\" in use nested/annotated.build end\n")
      val ()=write (dir ^ "/nested/annotated.build","files ../unicode.sml end\n")
      val ()=write (dir ^ "/unicode.sml","val p=_prim \"print\" : string -> unit\nval \206\187=42\nval ()=p \"annotations inherited\\n\"\n")
      val (status,_,errors)=invoke "annotated-use" [fromRoot (env ("RUNE","bin/rune")),"--no-prelude",
        "--build",dir ^ "/annotated.build","-o",dir ^ "/annotated.rbc"]
      val ()=if status=0 then () else raise Fail ("build annotations lost through use: " ^ errors)
      val (status,output,errors)=invoke "annotated-program" [fromRoot "bin/runevm",dir ^ "/annotated.rbc"]
      val ()=if status=0 andalso output="annotations inherited\n" andalso errors="" then ()
        else raise Fail "annotated build program differs"
      val view=dir ^ "/native-view"
      val ()=List.app mkdirs [view ^ "/scripts",view ^ "/build",view ^ "/lib/MLB"]
      val ()=write (view ^ "/scripts/mlkit-build-root.sh",read "scripts/mlkit-build-root.sh")
      val ()=write (view ^ "/build/config.sml","structure Config = struct val identity=\"first\" end\n")
      val ()=write (view ^ "/lib/example.sml","structure Example = struct val answer=42 end\n")
      val ()=write (view ^ "/lib/MLB/protected","original cache\n")
      val ()=write (view ^ "/build/probe-mlkit.mlb","$(SML_LIB)/basis/basis.mlb\nconfig.sml\n../lib/example.sml\n")
      fun mirror label =
        let val (status,output,errors)=invoke label ["sh",view ^ "/scripts/mlkit-build-root.sh","build/probe-mlkit.mlb"]
        in if status=0 andalso output="build/mlkit-root/build/probe-mlkit.mlb\n" then () else raise Fail ("MLKit source view: " ^ errors) end
      val ()=mirror "mirror-first"
      val private=view ^ "/build/mlkit-root"
      val ()=mkdirs (private ^ "/lib/MLB")
      val ()=write (private ^ "/lib/MLB/cached","compiled with first configuration\n")
      val ()=write (view ^ "/lib/example.sml","structure Example = struct val answer=43 end\n")
      val ()=mirror "mirror-source-edit"
      val ()=if exists (private ^ "/lib/MLB/cached") andalso
        same (private ^ "/lib/example.sml",view ^ "/lib/example.sml") then () else raise Fail "MLKit view lost unchanged-configuration reuse"
      val ()=write (view ^ "/build/config.sml","structure Config = struct val identity=\"second\" end\n")
      val ()=mirror "mirror-configuration-edit"
    in if not (exists (private ^ "/lib/MLB/cached")) andalso
        read (view ^ "/lib/MLB/protected")="original cache\n" andalso
        same (private ^ "/build/config.sml",view ^ "/build/config.sml")
       then () else raise Fail "MLKit view reused stale configuration or changed original caches" end
  fun libraryExports () =
    let
      val dir = run ^ "/library-exports"
      val lib = dir ^ "/lib with spaces"
      val scoped = lib ^ "/scoped"
      val () = (rmTree dir; mkdirs scoped)
      val () = Posix.FileSys.symlink {old = fromRoot "lib/basis", new = lib ^ "/basis"}
      val fixture = "tests/lib/exports"
      val () = List.app (fn file => write (scoped ^ "/" ^ file, read (fixture ^ "/" ^ file)))
                       (entries fixture)
      fun need (ok,message) = if ok then () else raise Fail ("library exports: " ^ message)
      fun invoke label args =
        let val log = dir ^ "/" ^ label ^ ".log"
            val status = exec {cmd = [fromRoot (env ("RUNE","bin/rune")),"--lib",lib] @ args,
                              dir = SOME root, stdin = "", stdout = log, stderr = log, timeout = 120}
        in (status,read log) end
      fun compile label flags source =
        invoke label (flags @ ["--library","scoped",source,"-o",dir ^ "/" ^ label ^ ".rbc"])
      fun result label =
        let val output = dir ^ "/" ^ label ^ ".out"
            val status = exec {cmd = [fromRoot "bin/runevm",dir ^ "/" ^ label ^ ".rbc"],
                              dir = SOME root, stdin = "", stdout = output, stderr = output, timeout = 30}
        in need (status=0 andalso read output="87\n",label ^ " has wrong output") end
      val (status,log) = invoke "index" ["--basis-index",scoped]
      val () = need (status=0,"cannot index scoped library: " ^ log)
      val () = need (String.isSubstring "structure:Api signature:API functor:Make type:exposed" log,"missing export metadata")
      val (status,log) = invoke "check" ["--library","scoped","--basis-check"]
      val () = need (status=0,"scoped manifest check: " ^ log)
      (* --typecheck-only keeps what a library's boundary exports; the
         program's file is its own, since a build that names a file of a
         library with a header is refused (docs/build.md, Reaching in) *)
      val program = dir ^ "/program.build"
      val () = write (dir ^ "/use.sml", read (fixture ^ "/use.sml"))
      val () = write (program,"libraries scoped end\nuse.sml\n")
      val (status,log) = invoke "typecheck-library" ["--no-cache","--typecheck-only","--build",program]
      val () = need (status=0,"--typecheck-only lost a library's exports: " ^ log)
      val modes = [("whole",["--no-cache"]),("units",["--units","--no-cache"]),
                   ("whole-units",["--units","--whole","--no-cache"])]
      fun mode (label,flags) =
        let val (status,log) = compile label flags (fixture ^ "/use.sml")
            val () = need (status=0,label ^ " does not compile: " ^ log)
            val () = result label
            fun rejected (file,reason) =
              let val (status,log) = compile (label ^ "-" ^ basename file) flags (fixture ^ "/" ^ file)
              in need (status<>0 andalso String.isSubstring reason log,label ^ " accepted " ^ file ^ ": " ^ log) end
        in List.app rejected [("private-use.sml","Hidden.value"),("private-signature.sml","unbound signature: PRIVATE"),
                              ("private-type.sml","unbound type constructor: private"),
                              ("generative-reject.sml","type constructor mismatch")] end
      val () = List.app mode modes
      val cache = ["--units","--cache-dir",dir ^ "/cache"]
      val (status,log) = compile "cold" cache (fixture ^ "/use.sml")
      val () = need (status=0,"cold cache: " ^ log)
      val (status,log) = compile "warm" ("--verify-cache" :: cache) (fixture ^ "/use.sml")
      val () = need (status=0 andalso same (dir ^ "/cold.rbc",dir ^ "/warm.rbc"),"verified cache differs: " ^ log)
      val () = result "warm"
      val () = write (dir ^ "/type-only.sml","val x : exposed = 3\n")
      val (status,log) = invoke "type-deps" ["--library","scoped","--basis-deps",dir ^ "/type-only.sml"]
      val () = need (status=0 andalso String.isSubstring "/type.sml" log andalso
                     not (String.isSubstring "/public.sml" log) andalso not (String.isSubstring "/functor.sml" log),
                     "selection ignored public demand boundaries")
      (* an export no source declares: refused by the index, which every
         reader asks, so by --basis-check as by --basis-index *)
      val build = read (scoped ^ "/library.build")
      val () = write (scoped ^ "/library.build","exports (structure Missing)\nuse entries.build\n")
      val (status,log) = invoke "missing-export" ["--library","scoped","--basis-check"]
      val () = need (status<>0 andalso String.isSubstring "exports structure Missing" log,"undeclared export accepted by --basis-check")
      val (status,log) = invoke "bad-index" ["--basis-index",scoped]
      val () = need (status<>0 andalso String.isSubstring "exports structure Missing" log,"undeclared export accepted by --basis-index")
      val () = write (scoped ^ "/library.build",build)
      val consumer = lib ^ "/consumer"
      val () = mkdirs consumer
      (* a library with no header keeps a boundary in the older form, a block (D15) *)
      val () = write (consumer ^ "/library.build","libraries scoped end\nlibrary (structure Consumer) = consumer.sml end\n")
      val () = write (consumer ^ "/consumer.sml","structure Consumer = struct val value = Api.value end\n")
      val (status,log) = invoke "consumer-index" ["--basis-index",consumer]
      val () = need (status=0,"consumer index: " ^ log)
      val () = write (dir ^ "/consumer-use.sml","val value = Consumer.value\n")
      fun consumerMode (label,flags) =
        let val (status,log) = invoke (label ^ "-consumer") (flags @ ["--library","consumer",dir ^ "/consumer-use.sml","-o",dir ^ "/" ^ label ^ "-consumer.rbc"])
        in need (status=0,"public dependency cannot be used: " ^ log) end
      val () = List.app consumerMode modes
      val () = write (consumer ^ "/consumer.sml","structure Consumer = struct val public = Api.value val private = Hidden.value end\n")
      (* a library that uses what a boundary it is written on hides fails at
         its own index, and not only at its client's compile (E28): every
         compile asks for that index, and fails as it does *)
      val (status,log) = invoke "private-consumer-index" ["--basis-index",consumer]
      val () = need (status<>0 andalso String.isSubstring "uses Hidden, which the boundary of" log,
                     "the index did not notice a name a boundary hides: " ^ log)
      fun privateConsumer (label,flags) =
        let val (status,log) = invoke (label ^ "-private-consumer")
              (flags @ ["--library","consumer",dir ^ "/consumer-use.sml","-o",dir ^ "/rejected.rbc"])
        in need (status<>0 andalso String.isSubstring "uses Hidden, which the boundary of" log,"private dependency leaked into another library") end
    in List.app privateConsumer modes end
  (* The plan of every build file of the tree (D5): printed, read back and
     printed again, the same bytes, and its unit lines the files --build-list
     gives, which an awk reads with no Rune *)
  fun planRoundTrip () =
    let
      val dir = run ^ "/plan-round-trip"
      val () = (rmTree dir; mkdirs dir)
      val skipped = ["out", ".rune", "cache", "node_modules", ".git"]
      fun builds base =
        List.concat (List.map (fn name =>
          let val path = if base = "." then name else base ^ "/" ^ name
          in if List.exists (fn s => s = name) skipped orelse OS.FileSys.isLink (fromRoot path) then []
             else if isDir (fromRoot path) then builds path
             else if String.isSuffix ".build" name then [path] else []
          end) (entries (fromRoot base)))
      (* but two libraries written on each other, which no plan has: the
         fixture of that refusal *)
      val all = List.filter (fn f => String.isSuffix ".build" f) (entries root)
                @ List.filter (fn f => not (List.exists (fn c => f = "tests/lib/" ^ c ^ "/library.build") ["cycle1", "cycle2"]))
                              (List.concat (List.map builds ["lib", "src", "tools", "tests", "examples", "ffi"]))
      fun invoke label args =
        let val output = dir ^ "/" ^ label ^ ".out"
            val errors = dir ^ "/" ^ label ^ ".err"
            val status = exec {cmd = fromRoot (env ("RUNE", "bin/rune")) :: args, dir = SOME root, stdin = "",
                               stdout = output, stderr = errors, timeout = 120}
        in (status, read output, read errors) end
      fun unitPaths text =
        List.mapPartial (fn line => case String.tokens Char.isSpace line of "unit" :: _ :: path :: _ => SOME path | _ => NONE) (lines text)
      val sorted = sort
      val failed = ref 0
      fun one (build, i) =
        let
          val label = Int.toString i
          (* a variable at the start of a path is from the build given *)
          val up = String.concatWith "/" (List.map (fn _ => "..") (List.tl (String.fields (fn c => c = #"/") build)))
          val up = if up = "" then "." else up
          val vars = ["--path", "SDL_GENERATED=" ^ up ^ "/lib/ffi/sdl/generated/native",
                      "--path", "WIN32_GENERATED=" ^ up ^ "/lib/ffi/win32/generated/64"]
                     (* the fixture libraries of rune --library, a library root
                        of their own (tests/runner/tools.sml, lib.toy) *)
                     @ (if String.isPrefix "tests/lib/" build then ["--lib", "tests/lib"] else [])
          val (status, text, errors) = invoke label (["--no-warnings", "--plan"] @ vars @ [build])
          val stored = dir ^ "/" ^ label ^ ".plan"
          val () = write (stored, text)
          val (again, reprinted, _) = invoke (label ^ "-again") ["--plan", stored]
          val (listed, list, _) = invoke (label ^ "-list") (["--no-warnings"] @ vars @ ["--build-list", build])
          fun fail why = (failed := !failed + 1; say ("FAIL plan " ^ build ^ ": " ^ why ^ "\n"))
        in
          if status <> 0 then fail ("not planned: " ^ errors)
          else if again <> 0 orelse reprinted <> text then fail "its text does not read back as it is"
          else if listed <> 0 orelse sorted (lines list) <> sorted (unitPaths text) then fail "its units are not the files --build-list gives"
          else ()
        end
      val () = ListPair.app one (all, List.tabulate (length all, fn i => i))
    in
      if !failed = 0 then say ("plan-round-trip: OK (" ^ Int.toString (length all) ^ " build files)\n") else ()
    end

  (* The plans the other SML systems read their lists from (docs/building.md,
     How a host gets its list; the build-system roadmap's M11): each plan
     committed at the top is what the compiler prints of its build, byte for
     byte, so that a plan edited by hand, or one a build file has changed
     since, is caught; and what a host reads of it is what --build-list
     gives. *)
  fun plans () =
    let
      val dir = run ^ "/plans"
      val () = (rmTree dir; mkdirs dir)
      val rune = fromRoot (env ("RUNE", "bin/rune"))
      fun invoke label args =
        let val output = dir ^ "/" ^ label ^ ".out"
            val errors = dir ^ "/" ^ label ^ ".err"
            val status = exec {cmd = args, dir = SOME root, stdin = "", stdout = output, stderr = errors, timeout = 120}
        in (status, read output, read errors) end
      val committed = sort (List.filter (String.isSuffix ".plan") (entries root))
      val () = List.app (fn p => if List.exists (fn c => c = p) committed then () else say ("FAIL plans: no " ^ p ^ "\n"))
                 ["rune.plan", "runedoc.plan", "runeisa.plan", "runeffi.plan"]
      (* what is wrong with TEXT as the plan of BUILD *)
      fun wrong (label, build, text) =
        let val (status, printed, errors) = invoke label [rune, "--plan", build]
        in if status <> 0 then SOME ("no plan of " ^ build ^ ": " ^ errors)
           else if printed <> text then SOME ("not what rune --plan " ^ build ^ " prints; `make plans` prints it again")
           else NONE end
      fun one plan =
        let
          val build = String.substring (plan, 0, size plan - size ".plan") ^ ".build"
          val () = case wrong (plan, build, read (fromRoot plan)) of
                     NONE => () | SOME why => say ("FAIL plans: " ^ plan ^ ": " ^ why ^ "\n")
          val (hosted, listed, errors) = invoke (plan ^ "-host") ["sh", fromRoot "scripts/plan-files.sh", plan]
          val (status, compiled, _) = invoke (plan ^ "-list") [rune, "--build-list", build]
        in
          if hosted = 0 andalso status = 0 andalso listed = compiled then ()
          else say ("FAIL plans: what a host reads of " ^ plan ^ " is not what rune --build-list " ^ build ^ " gives " ^ errors ^ "\n")
        end
      val () = List.app one committed
      (* the check catches a hand edit: a unit taken out of rune.plan *)
      val text = read (fromRoot "rune.plan")
      val edited = String.concatWith "\n" (List.filter (fn l => not (String.isSubstring "/pickle.sml " l)) (String.fields (fn c => c = #"\n") text))
    in
      if edited <> text andalso isSome (wrong ("hand-edit", "rune.build", edited)) then
        say ("plans: " ^ Int.toString (length committed) ^ " plans as the compiler prints them\n")
      else say "FAIL plans: a hand edit of rune.plan was not caught\n"
    end

  (* The compiler's identity (docs/building.md, How a host gets its list; the
     build-system roadmap's D14 and M11), in a tree of the test's own in which
     rune.build reaches lib/unicode, lib/json and lib/digest through
     `libraries`, as E12 had it. An edit of lib/unicode gives another identity,
     and compiler B, so edited, takes none of compiler A's entries: it prints
     234 for U+00E9, as it does with no cache, where with the identity of the
     awk's list, which lost the libraries, it took A's and printed 233. Two
     makes with no edit give one identity, though the closure holds the file
     that holds it; and a plan that a build file has changed since is refused.
     A second compiler, on a toy, has its own identity, over its own closure:
     an edit of its own source changes its identity and not rune's, and it
     takes none of its old self's entries. *)
  fun identity () =
    let
      val dir = run ^ "/identity"
      val tree = dir ^ "/tree"
      val () = (rmTree dir; List.app (fn d => mkdirs (tree ^ "/" ^ d)) ["lib/unicode", "lib/compiler", "lib/native", "runtime", "toy"])
      fun need (true, _) = () | need (false, message) = raise Fail ("identity: " ^ message)
      (* what the test is about: said, and the test goes on *)
      val failed = ref 0
      fun check (true, _) = () | check (false, message) = (failed := !failed + 1; say ("FAIL identity: " ^ message ^ "\n"))
      fun link path = Posix.FileSys.symlink {old = fromRoot path, new = tree ^ "/" ^ path}
      (* the tree's own: its build files, lib/unicode/utf8.sml, which it
         edits, lib/compiler/config.sml, which gen-version.sh writes, and
         lib/compiler/library.build, whose header names the toy a friend too,
         since a second compiler's build reaches into the compiler's library
         as rune.build does (docs/build.md, Reaching in), and lib/native's
         for the same reason; the rest is the checkout's, its scripts among
         them *)
      val () = List.app link ["scripts", "src", "lib/basis", "lib/collections", "lib/json", "lib/digest", "lib/binary"]
      val () = List.app (fn (d, own) => List.app (fn f => if List.exists (fn o' => o' = f) own then () else link (d ^ "/" ^ f))
                                                 (entries (fromRoot d)))
                 [("lib/unicode", ["utf8.sml"]), ("lib/compiler", ["config.sml", "library.build"]), ("lib/native", ["library.build"])]
      val utf8 = read (fromRoot "lib/unicode/utf8.sml")
      val () = write (tree ^ "/lib/unicode/utf8.sml", utf8)
      val compilerBuild = read (fromRoot "lib/compiler/library.build")
      val () = need (String.isSubstring "\nfriends\n" compilerBuild, "lib/compiler/library.build names its friends on no line of their own")
      val (before', after') = Substring.position "\nfriends\n" (Substring.full compilerBuild)
      val () = write (tree ^ "/lib/compiler/library.build",
                      Substring.string before' ^ "\nfriends\n  ../../toy.build\n"
                      ^ Substring.string (Substring.triml (size "\nfriends\n") after'))
      val nativeBuild = read (fromRoot "lib/native/library.build")
      val friend = "\nfriends ../../rune.build "
      val (before', after') = Substring.position friend (Substring.full nativeBuild)
      val () = need (Substring.size after' > 0, "lib/native/library.build names its friends otherwise than " ^ friend)
      val () = write (tree ^ "/lib/native/library.build",
                      Substring.string before' ^ friend ^ "../../toy.build "
                      ^ Substring.string (Substring.triml (size friend) after'))
      val written = String.fields (fn c => c = #"\n") (read (fromRoot "rune.build"))
      val through =
        if List.exists (String.isPrefix "libraries ") written then written
        else "libraries unicode json digest binary end" ::
             List.filter (fn l => not (List.exists (fn p => String.isPrefix p l) ["  lib/unicode/", "  lib/json/", "  lib/digest/", "  lib/binary/"])) written
      val () = write (tree ^ "/rune.build", String.concatWith "\n" through)
      val () = need (List.exists (fn l => l = "build/config.sml") through, "rune.build names build/config.sml on no line of its own")
      val () = write (tree ^ "/toy.build", String.concatWith "\n"
                        (List.concat (List.map (fn l => if l = "build/config.sml" then ["toy/config.sml", "toy/toy.sml"] else [l]) through)))
      val toy = "structure Toy = struct val name = \"toy\" end\n"
      val () = write (tree ^ "/toy/toy.sml", toy)
      fun invoke (label, cmd) =
        let val output = dir ^ "/" ^ label ^ ".out"
            val errors = dir ^ "/" ^ label ^ ".err"
            val status = execEnv (setEnv ("GIT_CEILING_DIRECTORIES", dir))
                           {cmd = cmd, dir = SOME tree, stdin = "", stdout = output, stderr = errors, timeout = 900}
        in (status, read output, read errors) end
      fun rune (label, args) = invoke (label, [fromRoot (env ("RUNE", "bin/rune")), "--lib", tree ^ "/lib"] @ args)
      fun planned name =
        let val (status, text, errors) = rune (name ^ "-plan", ["--plan", name ^ ".build"])
        in need (status = 0, "no plan of " ^ name ^ ".build: " ^ errors); write (tree ^ "/" ^ name ^ ".plan", text) end
      fun generate (label, args) =
        let val (status, _, errors) = invoke (label, ["sh", "scripts/gen-version.sh"] @ args)
        in need (status = 0, "gen-version.sh " ^ String.concatWith " " args ^ ": " ^ errors) end
      fun identityIn file =
        case List.find (String.isPrefix "  val identity = ") (lines (read (tree ^ "/" ^ file))) of
          SOME line => line | NONE => raise Fail ("identity: none in " ^ file)
      fun compiler (name, build) =
        let val (status, _, errors) = rune (name, ["--units", "--cache-dir", dir ^ "/building", "--build", build, "-o", dir ^ "/" ^ name ^ ".rbc"])
        in need (status = 0, "compiler " ^ name ^ " is not built: " ^ errors) end
      val program = dir ^ "/p.sml"
      val () = write (program, "val () = print (Int.toString (WideChar.ord #\"\195\169\") ^ \"\\n\")\n")
      (* what compiler NAME's program prints, compiled in units, with the
         cache CACHE or none *)
      fun prints (name, cache) =
        let
          val label = name ^ "-" ^ (case cache of SOME c => OS.Path.file c | NONE => "cold")
          val (status, _, errors) =
            invoke (label, [fromRoot "bin/runevm", dir ^ "/" ^ name ^ ".rbc", "--lib", tree ^ "/lib", "--unicode", "--units"]
                           @ (case cache of SOME c => ["--cache-dir", c, "--explain-rebuild"] | NONE => ["--no-cache"])
                           @ [program, "-o", dir ^ "/" ^ label ^ ".rbc"])
          val () = need (status = 0, label ^ ": " ^ errors)
          val (_, output, _) = invoke (label ^ "-run", [fromRoot "bin/runevm", dir ^ "/" ^ label ^ ".rbc"])
        in output end
      (* Utf8.decode, last, giving U+00EA for U+00E9 *)
      val decode = "  val decode = fn a => case decode a of SOME (233, k) => SOME (234, k) | r => r\n"

      (* E12 *)
      val () = planned "rune"
      val () = need (String.isSubstring "\nlibrary unicode lib/unicode\n" (read (tree ^ "/rune.plan")),
                     "rune.build does not reach lib/unicode through libraries")
      fun configs () = (read (tree ^ "/build/config.sml"), read (tree ^ "/lib/compiler/config.sml"))
      val () = generate ("make-1", [])
      val first = configs ()
      val () = generate ("make-2", [])
      val () = check (configs () = first, "two makes with no edit gave two identities")
      val a = identityIn "build/config.sml"
      val () = compiler ("A", "rune.build")
      val body = Substring.string (Substring.dropr Char.isSpace (Substring.full utf8))
      val () = need (String.isSuffix "\nend" body, "lib/unicode/utf8.sml does not end with its structure's end")
      val () = write (tree ^ "/lib/unicode/utf8.sml", String.substring (body, 0, size body - 3) ^ decode ^ "end\n")
      val () = generate ("make-B", [])
      val () = check (identityIn "build/config.sml" <> a, "an edit of lib/unicode, reached through libraries, left the identity as it was")
      val () = compiler ("B", "rune.build")
      val shared = SOME (dir ^ "/cache")
      val () = need (prints ("A", shared) = "233\n", "compiler A does not print 233")
      val () = need (prints ("B", NONE) = "234\n", "compiler B with no cache does not print 234")
      val () = check (prints ("B", shared) = "234\n", "compiler B took compiler A's entry: it prints 233, what A compiled, where it prints 234 with no cache")

      (* a plan that a build file has changed since is refused, and nothing is written *)
      val kept = configs ()
      val runeBuild = read (tree ^ "/rune.build")
      val () = write (tree ^ "/rune.build", runeBuild ^ "\n(* an edit *)\n")
      val (status, _, errors) = invoke ("stale", ["sh", "scripts/gen-version.sh"])
      val () = check (status <> 0 andalso String.isSubstring "rune.plan is stale" errors andalso String.isSubstring "make plans" errors,
                      "a stale plan was not refused: " ^ errors)
      val () = check (configs () = kept, "the identity of a stale plan was written")
      val () = write (tree ^ "/rune.build", runeBuild)

      (* a second compiler: Rune's driver with a source of its own,
         toy/toy.sml, whose Config gen-version.sh --config writes *)
      val () = write (tree ^ "/lib/unicode/utf8.sml", utf8)
      val () = generate ("make-toy-A", [])
      val () = check (identityIn "build/config.sml" = a, "lib/unicode as it was does not give the identity it gave")
      val () = planned "toy"
      val config = ["--config", "toy.plan", "toy/config.sml"]
      val () = generate ("toy-1", config)
      val t = identityIn "toy/config.sml"
      val () = generate ("toy-2", config)
      val () = check (identityIn "toy/config.sml" = t, "two makes of the toy with no edit gave two identities")
      val () = check (t <> a, "the toy has rune's identity")
      val () = compiler ("toyA", "toy.build")
      val () = write (tree ^ "/toy/toy.sml", toy ^ "structure Utf8 = struct open Utf8\n" ^ decode ^ "end\n")
      val () = generate ("toy-B", config)
      val () = generate ("make-toy-B", [])
      val () = check (identityIn "toy/config.sml" <> t, "an edit of the toy's own source left its identity as it was")
      val () = check (identityIn "build/config.sml" = a, "an edit of the toy's own source changed rune's identity")
      val () = compiler ("toyB", "toy.build")
      val toys = SOME (dir ^ "/toy-cache")
      val () = need (prints ("toyA", toys) = "233\n", "toy A does not print 233")
      val () = need (prints ("toyB", NONE) = "234\n", "toy B with no cache does not print 234")
      val () = check (prints ("toyB", toys) = "234\n", "toy B took toy A's entry: it prints 233, what A compiled, where it prints 234 with no cache")
    in if !failed = 0 then say "identity: the closure's, one per compiler\n" else () end

  fun compilerApi () =
    let
      val dir=run ^ "/compiler-api"
      val ()=(rmTree dir;mkdirs dir)
      val foreign=dir ^ "/foreign"
      val ()=mkdirs (foreign ^ "/basis")
      val ()=List.app (fn name =>
        if name="library.build" orelse String.isSuffix ".sml" name then
          write (foreign ^ "/basis/" ^ name,read ("lib/basis/" ^ name) ^
            (if name="runeexit.sml" then "\n(* different source, same exported interface *)\n" else "")) else ())
        (entries "lib/basis")
      fun need (true,_) = () | need (false,message) = raise Fail ("compiler API: " ^ message)
      fun invoke label args =
        let val output=dir ^ "/" ^ label ^ ".out"
            val errors=dir ^ "/" ^ label ^ ".err"
            val status=exec {cmd=args,dir=SOME root,stdin="",stdout=output,stderr=errors,timeout=600}
        in (status,read output,read errors) end
      fun compile (label,flags,source) =
        let val (status,_,errors)=invoke (label ^ "-compile")
          ([fromRoot (env ("RUNE","bin/rune")),"--library","compiler"] @ flags @ [source,"-o",dir ^ "/" ^ label ^ ".rbc"])
        in need (status=0,"compilation failed: " ^ errors) end
      val ()=compile ("execute",["--units","--emit-units",dir ^ "/host-units"],"tests/compiler/api-execution.sml")
      val hostUnit=case List.find (String.isSuffix "-runeexit.rbu") (entries (dir ^ "/host-units")) of
        SOME file => dir ^ "/host-units/" ^ file | NONE => raise Fail "compiler API: host unit fixture missing"
      val (status,_,errors)=invoke "frozen"
        [fromRoot (env ("RUNE","bin/rune")),"--library","compiler","--units","--cache-dir",dir ^ "/cache",
         "--explain-rebuild","tests/compiler/api-execution.sml","-o",dir ^ "/frozen.rbc"]
      val ()=need (status=0 andalso not (List.exists
        (String.isPrefix "rune: compiled lib/compiler/") (lines errors)),
        "frozen compiler units were rebuilt: " ^ errors)
      val expected="before explicit run\n2\n3\nPASS compiler API execution\ncompiled finalizer\nhost finalizer\n"
      fun runMode (name,flags) =
        let val (status,output,errors)=invoke name ([fromRoot "bin/runevm"] @ flags @ [dir ^ "/execute.rbc",dir,foreign,hostUnit])
        in need (status=0 andalso output=expected andalso errors="",name ^ " execution differs: " ^ output ^ errors) end
      val ()=List.app runMode [("interpreter",["--jit=off"]),("jit",["--jit=all"])]
      val (status,output,errors)=invoke "program" [fromRoot "bin/runevm",dir ^ "/program.rbc"]
      val ()=need (status=0 andalso output="compiled finalizer\n" andalso errors="","written program/finalizer order differs: " ^ output ^ errors)
      val ()=compile ("whole",[],"tests/compiler/api-whole.sml")
      val (status,output,errors)=invoke "whole" [fromRoot "bin/runevm",dir ^ "/whole.rbc"]
      val ()=need (status=0 andalso output="PASS whole host execution refusal\n" andalso errors="","whole-host guard differs")
      val (status,_,errors)=invoke "cli-unit"
        [fromRoot (env ("RUNE","bin/rune")),"--units","--no-prelude","--no-cache","--emit-units",dir ^ "/cli-units",
         "tests/compiler/api-cli-source.sml","-o",dir ^ "/cli.rbc"]
      val ()=need (status=0,"CLI unit producer failed: " ^ errors)
      val input=dir ^ "/cli-units/0000-api-cli-source.rbu"
      val ()=need (exists input andalso not (exists (dir ^ "/cli-units/0000-api-cli-source.rbs")),"CLI compatibility fixture is not a plain unit")
      val ()=compile ("import",[],"tests/compiler/api-import.sml")
      val (status,output,errors)=invoke "import"
        [fromRoot "bin/runevm",dir ^ "/import.rbc",input,dir ^ "/imported.rbc"]
      val ()=need (status=0 andalso output="PASS CLI unit import\n" andalso errors="","CLI unit import failed: " ^ output ^ errors)
      val (status,output,errors)=invoke "imported" [fromRoot "bin/runevm",dir ^ "/imported.rbc"]
      val ()=need (status=0 andalso output="42 imported\n" andalso errors="","imported program differs: " ^ output ^ errors)
      (* selection by uses, through the API: a library that fails where a
         selection takes it (tests/compiler/api-selection.sml) *)
      val selection=dir ^ "/selection"
      val ()=mkdirs (selection ^ "/m")
      val ()=write (selection ^ "/m/library.build","annotate \"demand\" in e.sml end\n")
      val ()=write (selection ^ "/m/e.sml","structure E = struct val v = 1 + \"not an int\" end\n")
      val ()=Posix.FileSys.symlink {old=fromRoot "lib/basis",new=selection ^ "/basis"}
      val (status,_,errors)=invoke "selection-index"
        [fromRoot (env ("RUNE","bin/rune")),"--lib",selection,"--no-warnings","--basis-index",selection ^ "/m"]
      val ()=need (status=0,"selection fixture: " ^ errors)
      val ()=compile ("selection",[],"tests/compiler/api-selection.sml")
      val (status,output,errors)=invoke "selection" [fromRoot "bin/runevm",dir ^ "/selection.rbc",selection]
      val ()=need (status=0 andalso output="PASS API selection\n" andalso errors="","API selection differs: " ^ output ^ errors)
      val private=dir ^ "/private.sml"
      val ()=write (private,"val private=Ast.decToString\n")
      val (status,_,errors)=invoke "private"
        [fromRoot (env ("RUNE","bin/rune")),"--library","compiler",private,"-o",dir ^ "/private.rbc"]
    in need (status<>0 andalso String.isSubstring "Ast.decToString" errors,"private compiler namespace leaked") end
  (* The migrator (tools/migrate; docs/build.md, Migrating a tree; the
     build-system roadmap's D15): on a tree of its own, a dry run writes
     nothing; a run writes each library with no header a header -- what its
     clients use, the signature that ascribes (D8), and what it reached
     through another library -- names a library a program listed whole, and
     names what a program reached through a library that now has a header;
     what it writes compiles and prints what it printed; a second run
     changes nothing; a client that comes to use a hidden name is given it,
     where the migrator wrote the header, as a branch's merge needs (D15's
     trap), and not where a person did; and a kept build that would need a
     library named, a part of a library listed and a header a person wrote
     are reported and left. *)
  fun migrate ()=
    let
      val dir=run ^ "/migrate"
      val ()=(rmTree dir;mkdirs (dir ^ "/lib");mkdirs (dir ^ "/p"))
      val ()=Posix.FileSys.symlink {old=fromRoot "lib/basis",new=dir ^ "/lib/basis"}
      fun need (ok,message)=if ok then () else raise Fail ("migrate: " ^ message)
      fun put (path,text)=(mkdirs (OS.Path.dir (dir ^ "/" ^ path));write (dir ^ "/" ^ path,text))
      fun get path=read (dir ^ "/" ^ path)
      val count=ref 0
      fun invoke args=
        let val () = count := !count+1
            val log=dir ^ "/log-" ^ Int.toString (!count)
            val status=execEnv (fn e => "RUNE_CACHE=" :: List.filter (fn s => not (String.isPrefix "RUNE_CACHE=" s)) e)
                         {cmd=args,dir=SOME dir,stdin="",stdout=log,stderr=log,timeout=600}
        in (status,read log) end
      val files=["lib/low/library.build","lib/low/low_sig.sml","lib/low/low.sml","lib/low/private.sml",
                 "lib/mid/library.build","lib/mid/mid.sml","lib/top/library.build","lib/top/top.sml",
                 "lib/hand/library.build","lib/hand/hand.sml","lib/kept/library.build","lib/kept/kept.sml",
                 "p/program.build","p/main.sml","p/whole.build","p/whole.sml","p/part.build","p/kept.build","p/kept.sml"]
      val ()=put ("files",String.concatWith "\n" files ^ "\n")
      val ()=put ("keep","lib/kept/library.build\np/kept.build\n")
      val ()=put ("lib/low/library.build","(* the lowest *)\nannotate \"demand\" in low_sig.sml low.sml private.sml end\n")
      val ()=put ("lib/low/low_sig.sml","signature LOW = sig val v : int end\n")
      val ()=put ("lib/low/low.sml","structure Low :> LOW = struct val v = 1 end\n")
      val ()=put ("lib/low/private.sml","structure LowPrivate = struct val w = 40 end\n")
      val ()=put ("lib/mid/library.build","libraries low end\nannotate \"demand\" in mid.sml end\n")
      val ()=put ("lib/mid/mid.sml","structure Mid = struct val v = Low.v + 1 end\n")
      val ()=put ("lib/top/library.build","libraries mid end\nannotate \"demand\" in top.sml end\n")
      val ()=put ("lib/top/top.sml","structure Top = struct val v = Mid.v + Low.v end\n")
      val hand="exports (structure Hand)\nannotate \"demand\" in hand.sml end\n"
      val ()=put ("lib/hand/library.build",hand)
      val ()=put ("lib/hand/hand.sml","structure HandPrivate = struct val v = 3 end\nstructure Hand = struct val v = HandPrivate.v end\n")
      val ()=put ("lib/kept/library.build","libraries top end\nannotate \"demand\" in kept.sml end\n")
      val ()=put ("lib/kept/kept.sml","structure Kept = struct val v = Top.v end\n")
      val ()=put ("p/program.build","libraries top hand end\nmain.sml\n")
      val ()=put ("p/main.sml","val () = print (Int.toString (Top.v + Mid.v + Hand.v) ^ \"\\n\")\n")
      val ()=put ("p/whole.build","files\n  ../lib/low/low_sig.sml\n  ../lib/low/low.sml\n  ../lib/low/private.sml\nend\nwhole.sml\n")
      val ()=put ("p/whole.sml","val () = print (Int.toString (Low.v + LowPrivate.w) ^ \"\\n\")\n")
      val ()=put ("p/part.build","../lib/low/low_sig.sml\nwhole.sml\n")
      val ()=put ("p/kept.build","libraries kept end\nkept.sml\n")
      val ()=put ("p/kept.sml","val () = print (Int.toString (Kept.v + Mid.v) ^ \"\\n\")\n")
      val migrator=[fromRoot "bin/rune-migrate","--lib","lib","--keep","keep"]
      fun prints (label,build,expected)=
        let val (status,log)=invoke [fromRoot (env ("RUNE","bin/rune")),"--lib","lib","--no-cache","--build",build,"-o",label ^ ".rbc"]
            val () = need (status=0,build ^ " does not compile: " ^ log)
            val (status,output)=invoke [fromRoot "bin/runevm",label ^ ".rbc"]
        in need (status=0 andalso output=expected,build ^ " prints " ^ output) end
      val () = prints ("before","p/program.build","8\n")
      val () = prints ("whole-before","p/whole.build","41\n")
      val texts=List.map get files
      (* a dry run reports and writes nothing *)
      val (status,log)=invoke (migrator @ ["files"])
      val ()=need (status=0 andalso List.map get files=texts,"a dry run wrote: " ^ log)
      val ()=need (String.isSubstring "changed: 5 (not written)" log,"a dry run's count: " ^ log)
      (* a run *)
      val (status,log)=invoke (migrator @ ["--write","--report","report","files"])
      val ()=need (status=0,"the run failed: " ^ log)
      fun has (path,text)=need (String.isSubstring text (get path),path ^ " lacks " ^ text ^ ": " ^ get path)
      fun hasNot (path,text)=need (not (String.isSubstring text (get path)),path ^ " has " ^ text ^ ": " ^ get path)
      val ()=has ("lib/low/library.build","(* the lowest *)\n(* exports: what the library's clients use")
      val ()=has ("lib/low/library.build","exports (structure Low, structure LowPrivate, signature LOW)\nannotate")
      val ()=has ("lib/mid/library.build","requires low end\n")
      val ()=has ("lib/mid/library.build","exports (structure Mid)\n")
      val ()=hasNot ("lib/mid/library.build","libraries")
      val ()=has ("lib/top/library.build","requires mid low end\n")
      val ()=need (get "lib/hand/library.build"=hand,"a header a person wrote changed")
      val ()=need (get "lib/kept/library.build"=List.nth (texts,10),"a kept library changed")
      val ()=has ("p/program.build","libraries top hand mid end\n")
      val ()=has ("p/whole.build","libraries low end\nwhole.sml\n")
      val ()=hasNot ("p/whole.build","files")
      val ()=need (get "p/part.build"=List.nth (texts,16),"a part of a library listed changed")
      val ()=need (get "p/kept.build"=List.nth (texts,17),"a kept build changed")
      val report=get "report"
      val ()=List.app (fn text => need (String.isSubstring text report,"the report lacks " ^ text ^ ": " ^ report))
        ["judgement: part of a library listed: 1\n  p/part.build: lib/low (1 of 3 files)",
         "blocked: a kept build would need a library named: 1\n  p/kept.build: mid",
         "left: a header a person wrote: 1\n  hand","left: kept: 1\n  kept"]
      (* what it wrote compiles, and prints what it printed *)
      val () = prints ("after","p/program.build","8\n")
      val () = prints ("whole-after","p/whole.build","41\n")
      val (status,log)=invoke [fromRoot (env ("RUNE","bin/rune")),"--lib","lib","--basis-index","lib/low"]
      val () = need (status=0,"the index refuses what it wrote: " ^ log)
      (* a second run changes nothing *)
      val texts=List.map get files
      val (status,log)=invoke (migrator @ ["--write","files"])
      val ()=need (status=0 andalso List.map get files=texts andalso String.isSubstring "changed: 0" log,"a second run changed: " ^ log)
      (* a client that comes to use a hidden name: the header the migrator
         wrote shows it, and the one a person wrote does not; a client in
         another tree (--clients) counts as one of this tree *)
      val ()=put ("lib/low/low.sml","structure Low :> LOW = struct val v = 1 end\nstructure LowNew = struct val u = 2 end\n")
      val ()=put ("other/p/uses.sml","val x = LowNew.u + HandPrivate.v\n")
      val (status,log)=invoke (migrator @ ["--write","--clients","other","files"])
      val ()=need (status=0,"the run with a client tree failed: " ^ log)
      val ()=has ("lib/low/library.build","exports (structure Low, structure LowNew, structure LowPrivate, signature LOW)\n")
      val ()=need (get "lib/hand/library.build"=hand,"a header a person wrote grew")
      val (status,log)=invoke (migrator @ ["--write","--clients","other","files"])
    in need (status=0 andalso String.isSubstring "changed: 0" log,"a run after the client changed: " ^ log) end
  (* A VM reads its environment whole (testing-time's defect 31): the POSIX
     layer copied environ into 8192 bytes and dropped the rest without a
     word, so that a runner under make, whose environment is past that,
     started its tests without the variables at its end. A child given
     20 KiB and a marker after them sees both in Posix.ProcEnv.environ, and
     so does the child it starts with Children.exec, as the runner starts
     every test. The child is the VM itself, not bin/rune-test, whose shell
     would order the environment as it likes. *)
  val environBig="RUNE_ENVIRON_BIG=" ^ CharVector.tabulate (20480,fn _ => #"x")
  val environMarker="RUNE_ENVIRON_MARKER=past-the-big-one"
  val environLimits={addressSpace=NONE,cpuTime=SOME 60,fileSize=SOME (1024*1024),core=SOME 0}
  fun environChild ()=
    let val e=Posix.ProcEnv.environ ()
        fun has v=List.exists (fn s => s=v) e
        val ()=if has environBig then () else say "FAIL environ: Posix.ProcEnv.environ lacks the 20 KiB variable or cuts it\n"
        val ()=if has environMarker then () else say "FAIL environ: Posix.ProcEnv.environ lacks the marker after the 20 KiB variable\n"
        val status=Children.exec environLimits (fn e => e)
          {cmd=["/bin/sh","-c","test \"$RUNE_ENVIRON_MARKER\" = past-the-big-one && test ${#RUNE_ENVIRON_BIG} -eq 20480"],
           dir=NONE,stdin="",stdout="",stderr="",timeout=60}
    in if status=0 then () else say "FAIL environ: the child Children.exec started lacks the marker or the 20 KiB variable\n" end
  fun environ ()=
    let val out=run ^ "/low-level/environ"
        val ()=mkdirs out
        val log=out ^ "/child.out"
        val status=Children.exec environLimits (fn e => e @ [environBig,environMarker])
          {cmd=[fromRoot "bin/runevm",fromRoot "bin/rune-test.rbc","build-environ-child"],
           dir=NONE,stdin="",stdout=log,stderr=log,timeout=120}
    in say (read log);
       if status=0 then () else say ("FAIL environ: the child exited with " ^ Int.toString status ^ "\n")
    end

  local
    val hygieneSkipDirs = [".cm", ".git", "MLB", "cache", "out", ".rune", "node_modules"]

    fun inList (x : string, xs : string list) = List.exists (fn y => y = x) xs

    fun hygieneWalk (baseRel, keepFile) =
      let
        fun go dirRel =
          let
            val full = fromRoot dirRel
            val names = sort (entries full)
            fun one name =
              if name = "." orelse name = ".." then []
              else
                let
                  val rel = if dirRel = "." then name else dirRel ^ "/" ^ name
                  val p = fromRoot rel
                in
                  if (OS.FileSys.isLink p handle OS.SysErr _ => false) then []
                  else if isDir p then
                    if inList (name, hygieneSkipDirs) then [] else go rel
                  else if keepFile name then [rel]
                  else []
                end
          in
            List.concat (List.map one names)
          end
      in
        if isDir (fromRoot baseRel) then go baseRel else []
      end

    fun isSmlOrSig name = String.isSuffix ".sml" name orelse String.isSuffix ".sig" name

    fun isGeneratedFfiBuild path =
      String.isPrefix "lib/ffi/sdl/generated/" path
      orelse String.isPrefix "lib/ffi/win32/generated/" path

    (* Linear-time index-based SML lexer ignoring comments, strings, and char literals. *)
    fun hygieneSmlLex (text : string) : (string * int) list =
      let
        val n = size text
        fun at i = String.sub (text, i)
        fun pair (i, a, b) = i + 1 < n andalso at i = a andalso at (i + 1) = b
        fun isIdent c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'"
        fun isPunct c =
          c = #"(" orelse c = #")" orelse c = #"[" orelse c = #"]"
          orelse c = #"{" orelse c = #"}" orelse c = #"," orelse c = #";"
          orelse c = #"."
        fun isOp c = Char.contains "!%&$#+-/:<=>?@\\~`^|*" c
        fun skipComment (i, depth, line) =
          if i >= n then (n, line)
          else if pair (i, #"(", #"*") then skipComment (i + 2, depth + 1, line)
          else if pair (i, #"*", #")") then
            if depth = 1 then (i + 2, line) else skipComment (i + 2, depth - 1, line)
          else skipComment (i + 1, depth, if at i = #"\n" then line + 1 else line)
        fun skipString (i, line) =
          if i >= n then (n, line)
          else if at i = #"\\" then
            if i + 1 >= n then (n, line)
            else if Char.isSpace (at (i + 1)) then
              let
                fun gap (j, l) =
                  if j >= n then (n, l)
                  else if Char.isSpace (at j) then gap (j + 1, if at j = #"\n" then l + 1 else l)
                  else if at j = #"\\" then skipString (j + 1, l)
                  else skipString (j, l)
              in
                gap (i + 1, line)
              end
            else skipString (i + 2, if at (i + 1) = #"\n" then line + 1 else line)
          else if at i = #"\"" then (i + 1, line)
          else skipString (i + 1, if at i = #"\n" then line + 1 else line)
        fun scanIdent (i) = if i < n andalso isIdent (at i) then scanIdent (i + 1) else i
        fun scanOp (i) = if i < n andalso isOp (at i) then scanOp (i + 1) else i
        fun loop (i, line, acc) =
          if i >= n then List.rev acc
          else
            let val c = at i in
              if Char.isSpace c then
                loop (i + 1, if c = #"\n" then line + 1 else line, acc)
              else if pair (i, #"(", #"*") then
                let val (j, l) = skipComment (i + 2, 1, line) in loop (j, l, acc) end
              else if c = #"#" andalso i + 1 < n andalso at (i + 1) = #"\"" then
                let val (j, l) = skipString (i + 2, line) in loop (j, l, acc) end
              else if c = #"\"" then
                let val (j, l) = skipString (i + 1, line) in loop (j, l, acc) end
              else if isIdent c then
                let val j = scanIdent (i + 1)
                in loop (j, line, (String.substring (text, i, j - i), line) :: acc) end
              else if isPunct c then
                loop (i + 1, line, (String.str c, line) :: acc)
              else if isOp c then
                let val j = scanOp (i + 1)
                in loop (j, line, (String.substring (text, i, j - i), line) :: acc) end
              else
                loop (i + 1, line, (String.str c, line) :: acc)
            end
      in
        loop (0, 1, [])
      end

    fun stripBuildComments (text : string) : string =
      let
        val n = size text
        val buf = CharBuf.new (Int.max (64, n))
        fun at i = String.sub (text, i)
        fun pair (i, a, b) = i + 1 < n andalso at i = a andalso at (i + 1) = b
        fun loop (i, depth) =
          if i >= n then CharBuf.toString buf
          else if depth > 0 then
            if pair (i, #"(", #"*") then loop (i + 2, depth + 1)
            else if pair (i, #"*", #")") then loop (i + 2, depth - 1)
            else loop (i + 1, depth)
          else if pair (i, #"(", #"*") then (CharBuf.pushChar (buf, #" "); loop (i + 2, 1))
          else (CharBuf.pushChar (buf, at i); loop (i + 1, 0))
      in
        loop (0, 0)
      end

    fun lexBuild (text : string) : string list =
      let
        val s = stripBuildComments text
        val n = size s
        fun at i = String.sub (s, i)
        fun isDelim c = Char.isSpace c orelse c = #"(" orelse c = #")" orelse c = #"," orelse c = #"\""
        fun scanQuoted (i) =
          if i >= n then i
          else if at i = #"\"" then i + 1
          else scanQuoted (i + 1)
        fun scanWord (i) =
          if i < n andalso not (isDelim (at i)) then scanWord (i + 1) else i
        fun loop (i, acc) =
          if i >= n then List.rev acc
          else
            let val c = at i in
              if Char.isSpace c then loop (i + 1, acc)
              else if c = #"(" orelse c = #")" orelse c = #"," then loop (i + 1, String.str c :: acc)
              else if c = #"\"" then
                let val j = scanQuoted (i + 1)
                    val inner = if j > i + 1 andalso at (j - 1) = #"\"" then String.substring (s, i + 1, j - i - 2)
                                else String.substring (s, i + 1, j - i - 1)
                in loop (j, inner :: acc) end
              else
                let val j = scanWord (i + 1)
                in loop (j, String.substring (s, i, j - i) :: acc) end
            end
      in
        loop (0, [])
      end

    fun joinRel (dir, rel) =
      OS.Path.mkCanonical (if dir = "" orelse dir = "." then rel else dir ^ "/" ^ rel)

    type build_info = {
      reqs : string list,
      emptyReq : bool,
      hasExports : bool,
      exports : (string * string) list,
      files : string list
    }

    fun parseBuildFile (buildPath : string) : build_info =
      let
        fun parseOne (path, seen, accReqs, accEmpty, accHasExp, accExps, accFiles) =
          let val norm = OS.Path.mkCanonical path in
            if inList (norm, seen) orelse not (exists (fromRoot norm)) then
              (seen, accReqs, accEmpty, accHasExp, accExps, accFiles)
            else
              let
                val dir = OS.Path.dir norm
                val toks = lexBuild (read (fromRoot norm))
                fun skipUntil (stop, []) = []
                  | skipUntil (stop, t :: ts) = if t = stop then ts else skipUntil (stop, ts)
                fun skipParens ("(" :: ts) =
                      let
                        fun go (1, ")" :: rest) = rest
                          | go (d, "(" :: rest) = go (d + 1, rest)
                          | go (d, ")" :: rest) = go (d - 1, rest)
                          | go (d, _ :: rest) = go (d, rest)
                          | go (_, []) = []
                      in
                        go (1, ts)
                      end
                  | skipParens ts = ts
                fun readReqs ("end" :: ts, acc) = (List.rev acc, ts)
                  | readReqs (t :: ts, acc) = readReqs (ts, t :: acc)
                  | readReqs ([], acc) = (List.rev acc, [])
                fun readExports (")" :: ts, acc) = (List.rev acc, ts)
                  | readExports (k :: s :: ts, acc) =
                      if inList (k, ["structure", "signature", "functor", "type", "fixity"]) then
                        readExports (ts, (k, s) :: acc)
                      else
                        readExports (s :: ts, acc)
                  | readExports (_ :: ts, acc) = readExports (ts, acc)
                  | readExports ([], acc) = (List.rev acc, [])
                fun walk ([], st) = st
                  | walk (t :: ts, (s, r, emp, hexp, exps, fls)) =
                      if t = "requires" orelse t = "libraries" then
                        let
                          val isEmpty = t = "requires" andalso (case ts of "end" :: _ => true | _ => false)
                          val (got, rest) = readReqs (ts, [])
                        in
                          walk (rest, (s, r @ got, emp orelse isEmpty, hexp, exps, fls))
                        end
                      else if t = "exports" then
                        (case ts of
                           "(" :: rest =>
                             let val (got, after) = readExports (rest, [])
                             in walk (after, (s, r, emp, true, exps @ got, fls)) end
                         | _ => walk (ts, (s, r, emp, hexp, exps, fls)))
                      else if t = "view" then
                        let val rest = case ts of _ :: r2 => skipParens r2 | [] => []
                        in walk (rest, (s, r, emp, hexp, exps, fls)) end
                      else if t = "library" then
                        walk (skipParens ts, (s, r, emp, hexp, exps, fls))
                      else if t = "friends" orelse t = "inline" then
                        walk (skipUntil ("end", ts), (s, r, emp, hexp, exps, fls))
                      else if t = "annotate" then
                        walk (skipUntil ("in", ts), (s, r, emp, hexp, exps, fls))
                      else if t = "use" then
                        (case ts of
                           sub :: rest =>
                             let val st' = parseOne (joinRel (dir, sub), s, r, emp, hexp, exps, fls)
                             in walk (rest, st') end
                         | [] => walk ([], (s, r, emp, hexp, exps, fls)))
                      else if t = "files" orelse t = "end" orelse t = "=" then
                        walk (ts, (s, r, emp, hexp, exps, fls))
                      else
                        let val fls' = if isSmlOrSig t then joinRel (dir, t) :: fls else fls
                        in walk (ts, (s, r, emp, hexp, exps, fls')) end
              in
                walk (toks, (norm :: seen, accReqs, accEmpty, accHasExp, accExps, accFiles))
              end
          end
        val (_, reqs, emptyReq, hasExports, exports, files) = parseOne (buildPath, [], [], false, false, [], [])
      in
        {reqs = reqs, emptyReq = emptyReq, hasExports = hasExports, exports = exports, files = List.rev files}
      end

    fun libNameFromBuild path =
      let
        val withoutPrefix = String.extract (path, size "lib/", NONE)
        val suffixLen = size "/library.build"
      in
        String.substring (withoutPrefix, 0, size withoutPrefix - suffixLen)
      end

    fun collectAllBuilds () =
      let
        val paths = hygieneWalk ("lib", fn name => name = "library.build")
      in
        List.map (fn p => (p, libNameFromBuild p, parseBuildFile p)) paths
      end

    fun isUpperStart s = size s > 0 andalso Char.isUpper (String.sub (s, 0))

    fun collectModuleRefs (files : string list) : StringSet.set =
      let
        fun addIfUpper (s, set) = if isUpperStart s then StringSet.add (set, s) else set
        fun scanOpen ([], set) = ([], set)
          | scanOpen (tok :: rest, set) =
              if isUpperStart tok then
                let
                  val set' = StringSet.add (set, tok)
                  fun dotted ("." :: next :: tail, s) =
                        if isUpperStart next then dotted (tail, StringSet.add (s, next))
                        else (next :: tail, s)
                    | dotted (tail, s) = (tail, s)
                  val (after, set'') = dotted (rest, set')
                in
                  scanOpen (after, set'')
                end
              else
                (tok :: rest, set)
        fun scan (toks, set) =
          let
            fun scanToks ([], s) = s
              | scanToks ("open" :: r, s) =
                  let val (r', s') = scanOpen (r, s) in scanToks (r', s') end
              | scanToks ("include" :: r, s) =
                  let val (r', s') = scanOpen (r, s) in scanToks (r', s') end
              | scanToks (tok :: "." :: r, s) = scanToks (r, addIfUpper (tok, s))
              | scanToks (":" :: tok :: r, s) = scanToks (tok :: r, addIfUpper (tok, s))
              | scanToks (":>" :: tok :: r, s) = scanToks (tok :: r, addIfUpper (tok, s))
              | scanToks ("=" :: tok :: r, s) = scanToks (tok :: r, addIfUpper (tok, s))
              | scanToks (tok :: "(" :: r, s) = scanToks ("(" :: r, addIfUpper (tok, s))
              | scanToks (_ :: r, s) = scanToks (r, s)
          in
            scanToks (List.map #1 toks, set)
          end
      in
        List.foldl (fn (f, acc) =>
          if exists (fromRoot f) then scan (hygieneSmlLex (read (fromRoot f)), acc) else acc)
          StringSet.empty files
      end

    val canonicalAreas = [
      "The Basis Library",
      "Data structures, binary, and I/O",
      "Concurrency",
      "Testing",
      "Text and terminals",
      "Data formats",
      "XML and Web",
      "Networking and protocols",
      "Cryptography and digests",
      "Compression and archives",
      "Audio and MIDI",
      "Graphics",
      "Geospatial and GIS",
      "Databases",
      "Mathematics",
      "Numerical computing and statistics",
      "Time and finance",
      "Logic and solvers",
      "Machine learning and NLP",
      "Science and engineering",
      "Compiler and languages",
      "Foreign interfaces"
    ]

    fun extractAreaComment (text : string) : string option =
      let
        fun findIn [] = NONE
          | findIn (line :: rest) =
              if String.isSubstring "\"" line then findIn rest
              else
                let val (_, post) = Substring.position "Area:" (Substring.full line) in
                  if Substring.isEmpty post then findIn rest
                  else
                    let
                      val raw = Substring.string (Substring.triml (size "Area:") post)
                      val trimmed = trim raw
                      val clean =
                        if String.isSuffix "-->" trimmed then
                          trim (String.substring (trimmed, 0, size trimmed - 3))
                        else if String.isSuffix "*)" trimmed then
                          trim (String.substring (trimmed, 0, size trimmed - 2))
                        else trimmed
                    in
                      SOME clean
                    end
                end
      in
        findIn (lines text)
      end

    val hexDigits = "0123456789ABCDEF"
    fun hexByte b =
      String.implode [String.sub (hexDigits, b div 16), String.sub (hexDigits, b mod 16)]

    fun firstNonAscii (path : string) : (int * int * int) option =
      let
        val inp = BinIO.openIn (fromRoot path)
        val vec = BinIO.inputAll inp handle e => (BinIO.closeIn inp handle _ => (); raise e)
        val () = BinIO.closeIn inp
        val len = Word8Vector.length vec
        fun loop (i, line) =
          if i >= len then NONE
          else
            let val b = Word8.toInt (Word8Vector.sub (vec, i)) in
              if b >= 128 then SOME (b, line, i)
              else loop (i + 1, if b = 10 then line + 1 else line)
            end
      in
        loop (0, 1)
      end
      handle IO.Io _ => NONE

    fun isBigWordLit (tok : string) : bool =
      if String.isPrefix "0wx" tok andalso size tok > 3 then
        let
          val raw = String.extract (tok, 3, NONE)
          fun isHex c = (c >= #"0" andalso c <= #"9") orelse (c >= #"a" andalso c <= #"f") orelse (c >= #"A" andalso c <= #"F")
        in
          if not (CharVector.all isHex raw) then false
          else
            let val digs = Substring.string (Substring.dropl (fn c => c = #"0") (Substring.full raw)) in
              size digs > 8 orelse (size digs = 8 andalso String.sub (digs, 0) >= #"8")
            end
        end
      else if String.isPrefix "0w" tok andalso size tok > 2 then
        let val raw = String.extract (tok, 2, NONE) in
          if not (CharVector.all Char.isDigit raw) then false
          else
            let val digs = Substring.string (Substring.dropl (fn c => c = #"0") (Substring.full raw)) in
              size digs > 10 orelse (size digs = 10 andalso digs >= "2147483648")
            end
        end
      else false
  in
    (* Guard 1: module-position dead-requires check across all lib/**/library.build. *)
    fun hygieneDeadRequires () =
      let
        val builds = collectAllBuilds ()
        val byName = List.foldl (fn ((_, name, info), m) => StringMap.insert (m, name, info)) StringMap.empty builds
        val errors = ref 0
        fun fail msg = (errors := !errors + 1; say ("FAIL hygiene-dead-requires: " ^ msg ^ "\n"))
        fun checkOne (path, name, info : build_info) =
          if null (#reqs info) then ()
          else
            let val refs = collectModuleRefs (#files info) in
              List.app (fn req =>
                if req = "basis" then ()
                else
                  case StringMap.find (byName, req) of
                    NONE => fail (path ^ " requires unknown library " ^ req)
                  | SOME depInfo =>
                      let
                        val modExports = List.filter (fn (k, _) =>
                          k = "structure" orelse k = "signature" orelse k = "functor") (#exports depInfo)
                        val used = List.exists (fn (_, sym) => StringSet.member (refs, sym)) modExports
                      in
                        if used then ()
                        else fail (path ^ " requires " ^ req ^ " with no module-position reference")
                      end) (#reqs info)
            end
        val () = List.app checkOne builds
      in
        if !errors = 0 then
          say ("hygiene-dead-requires: OK (" ^ Int.toString (length builds) ^ " libraries checked)\n")
        else ()
      end

    (* Guard 2: 0 non-ASCII bytes (>= 128) across .sml and .sig under lib/, src/, tools/, tests/runner/. *)
    fun hygieneAscii () =
      let
        val files = List.concat (List.map (fn d => hygieneWalk (d, isSmlOrSig)) ["lib", "src", "tools", "tests/runner"])
        val errors = ref 0
        fun one path =
          case firstNonAscii path of
            NONE => ()
          | SOME (b, line, off) =>
              (errors := !errors + 1;
               say ("FAIL hygiene-ascii: " ^ path ^ ":" ^ Int.toString line ^ " (offset "
                    ^ Int.toString off ^ ") has non-ASCII byte 0x" ^ hexByte b ^ "\n"))
        val () = List.app one files
      in
        if !errors = 0 then
          say ("hygiene-ascii: OK (" ^ Int.toString (length files) ^ " files pure ASCII)\n")
        else ()
      end

    (* No constant of a type that the library makes, in the library: Rune reads
       one there by the library's own _overload, and another compiler, which
       has none of those, refuses it, and with the file all that uses it (as
       BinIO, Unix, Windows and WideTextIO were lost on Poly/ML on 2026-12-31).
       So a copy of the library without those lines has to be accepted, with
       every structure named that the hosts are given. Word64 and SysWord keep theirs: they are the
       host's own there (tests/basis/host/rune-prim.sml). *)
    fun hygieneBasisConstants () =
      let
        val dir = run ^ "/basis-constants"
        val copy = dir ^ "/lib/basis"
        val () = (rmTree dir; mkdirs copy)
        fun overloads line =
          case String.tokens Char.isSpace line of
            "_overload" :: _ :: name :: _ => name <> "Word64" andalso name <> "SysWord"
          | _ => false
        fun copied edit f =
          write (copy ^ "/" ^ f, String.concat (List.map (fn l => edit l ^ "\n")
            (List.filter (not o overloads) (lines (read (fromRoot ("lib/basis/" ^ f)))))))
        val () = List.app (copied (fn l => l))
                   (List.filter (fn f => String.isSuffix ".sml" f orelse String.isSuffix ".build" f) (entries (fromRoot "lib/basis")))
        fun rune (label, args) =
          let val file = dir ^ "/" ^ label
              val status = exec {cmd = fromRoot "bin/runevm" :: fromRoot "bin/rune.rbc" :: args, dir = SOME root, stdin = "",
                                 stdout = file ^ ".out", stderr = file ^ ".err", timeout = 120}
          in (status, read (file ^ ".out"), read (file ^ ".err")) end
        val (_, index, _) = rune ("index", ["--lib", dir ^ "/lib", "--no-cache", "--basis-index", copy])
        (* what is no structure: a signature, which has no small letter, a type,
           which begins with one, and a functor *)
        fun structure' n =
          (n = "IO" orelse n = "OS" orelse Char.isUpper (String.sub (n, 0)) andalso CharVector.exists Char.isLower n)
          andalso not (String.isSuffix "Fn" n)
          andalso not (List.exists (fn f => f = n) ["PrimIO", "StreamIO", "ImperativeIO"])
        val named = List.concat (List.mapPartial (fn l =>
                      case String.fields (fn c => c = #"|") l of
                        [_, _, host, provides, _] =>   (* `no': the hosts are not given the file *)
                          if String.tokens Char.isSpace host = ["no"] then NONE
                          else SOME (List.filter structure' (String.tokens Char.isSpace provides))
                      | _ => NONE) (lines index))
        val () = write (dir ^ "/all.sml", String.concat (List.map (fn n => "structure X = " ^ n ^ "\n") named))
        (* --allow-prim: some of the structures are the library's own *)
        fun judged label = rune (label, ["--lib", dir ^ "/lib", "--no-cache", "--no-warnings", "--allow-prim", "--typecheck-only", dir ^ "/all.sml"])
        val (status, _, _) = judged "library"
        val () = if length named < 100 then say ("FAIL hygiene-basis-constants: only " ^ Int.toString (length named) ^ " structures are known\n")
                 else if status <> 0 then say ("FAIL hygiene-basis-constants: another compiler refuses a constant: " ^ firstNonEmpty (dir ^ "/library.err") ^ "\n")
                 else ()
        (* and one that is put there is seen *)
        val () = copied (fn l => if String.isPrefix "  fun input1 strm" l then "  fun input1 strm = Imperative.input1With (0w0, strm)" else l) "binio.sml"
        val (status', _, why') = judged "planted"
      in
        if status' = 0 orelse not (String.isSubstring "binio.sml" why') then say "FAIL hygiene-basis-constants: a constant of Word8 in BinIO is not seen\n"
        else if status = 0 then say ("hygiene-basis-constants: OK (" ^ Int.toString (length named) ^ " structures)\n") else ()
      end

    (* Guard 3: 0 untyped default-Word.word literals >= 0x80000000. *)
    fun hygieneWord31 () =
      let
        val files = List.concat (List.map (fn d => hygieneWalk (d, isSmlOrSig)) ["lib", "src", "tools", "tests/runner"])
        val wideToks = [
          "Word32", "Word64", "LargeWord", "SysWord",
          "Random", "ByteBuf", "Binary", "Crc32", "Crc32Ogg", "Crc32Bzip2",
          "Fnv1a32", "Fnv1a64", "Xxh32", "Xxh64", "A4", "A6", "Midi2",
          "SqliteFormat", "Unsigned", "mixCombine64", "mix32", "state4"
        ]
        val errors = ref 0
        fun fail (path, line, tok, why) =
          (errors := !errors + 1;
           say ("FAIL hygiene-word31: " ^ path ^ ":" ^ Int.toString line ^ ": " ^ tok ^ " (" ^ why ^ ")\n"))
        fun collectWideTypes (toks : (string * int) vector) : StringSet.set =
          let
            val n = Vector.length toks
            fun tokAt i = #1 (Vector.sub (toks, i))
            val rhsStops = [
              "val", "fun", "type", "eqtype", "datatype", "abstype", "exception",
              "structure", "signature", "functor", "open", "include", "sharing",
              "local", "in", "end", "and", ";", "where"
            ]
            fun skipTyParams i =
              if i >= n then i
              else if tokAt i = "(" then
                let
                  fun go (j, d) =
                    if j >= n then j
                    else if tokAt j = "(" then go (j + 1, d + 1)
                    else if tokAt j = ")" then if d <= 1 then j + 1 else go (j + 1, d - 1)
                    else go (j + 1, d)
                in
                  go (i + 1, 0)
                end
              else if String.isPrefix "'" (tokAt i) then skipTyParams (i + 1)
              else i
            fun readRhs (i, d, acc) =
              if i >= n then (List.rev acc, i)
              else
                let val t = tokAt i in
                  if d = 0 andalso inList (t, rhsStops) then (List.rev acc, i)
                  else if t = "(" orelse t = "{" orelse t = "[" then readRhs (i + 1, d + 1, t :: acc)
                  else if t = ")" orelse t = "}" orelse t = "]" then
                    let val d' = if d > 0 then d - 1 else 0 in readRhs (i + 1, d', t :: acc) end
                  else readRhs (i + 1, d, t :: acc)
                end
            fun scan (i, inType, acc) =
              if i >= n then List.rev acc
              else
                let
                  val t = tokAt i
                  val isTypeDecl =
                    (t = "type" andalso (i = 0 orelse (tokAt (i - 1) <> "sharing" andalso tokAt (i - 1) <> ":")))
                    orelse (t = "and" andalso inType)
                in
                  if isTypeDecl then
                    let
                      val j = skipTyParams (i + 1)
                    in
                      if j + 1 < n andalso tokAt j = "=" then
                        scan (j + 1, false, acc)
                      else if j + 1 < n andalso tokAt (j + 1) = "=" then
                        let
                          val tyName = tokAt j
                          val (rhs, nextI) = readRhs (j + 2, 0, [])
                          val nextInType = nextI < n andalso tokAt nextI = "and"
                        in
                          scan (nextI, nextInType, (tyName, rhs) :: acc)
                        end
                      else
                        scan (i + 1, false, acc)
                    end
                  else
                    scan (i + 1, false, acc)
                end
            val bindings = scan (0, false, [])
            val seed = List.foldl (fn (s, set) => StringSet.add (set, s))
                         StringSet.empty ["Word32", "Word64", "LargeWord", "SysWord"]
            fun closure set =
              let
                val (set', changed) =
                  List.foldl (fn ((name, rhs), (s, ch)) =>
                    if not (StringSet.member (s, name))
                       andalso List.exists (fn tok => StringSet.member (s, tok)) rhs
                    then (StringSet.add (s, name), true)
                    else (s, ch)) (set, false) bindings
              in
                if changed then closure set' else set'
              end
          in
            closure seed
          end
        fun checkFile path =
          let
            val text = read (fromRoot path)
            val quick = String.isSubstring "0w" text
          in
            if not quick then ()
            else
              let
                val toks = Vector.fromList (hygieneSmlLex text)
                val n = Vector.length toks
                fun tokAt i = #1 (Vector.sub (toks, i))
                fun lineAt i = #2 (Vector.sub (toks, i))
                val fileWide =
                  let
                    fun go i =
                      if i + 1 >= n then false
                      else if tokAt i = "open" andalso inList (tokAt (i + 1), ["Word32", "Word64", "LargeWord", "SysWord"]) then true
                      else if inList (tokAt i, ["structure", "functor"]) andalso inList (tokAt (i + 1), ["Word32", "Word64", "LargeWord", "SysWord"]) then true
                      else go (i + 1)
                  in
                    go 0
                  end
                val fileWideTypes = collectWideTypes toks
                val depths =
                  let
                    fun go (i, d, acc) =
                      if i >= n then Vector.fromList (List.rev acc)
                      else
                        let val t = tokAt i in
                          if inList (t, ["let", "local", "struct", "sig"]) then go (i + 1, d + 1, d :: acc)
                          else if t = "end" then
                            let val d' = if d > 0 then d - 1 else 0 in go (i + 1, d', d' :: acc) end
                          else go (i + 1, d, d :: acc)
                        end
                  in
                    go (0, 0, [])
                  end
                fun directDefaultWordOp k =
                  let
                    val lo = Int.max (0, k - 6)
                    fun go i =
                      if i + 2 >= k then false
                      else if tokAt i = "Word" andalso tokAt (i + 1) = "." andalso
                              not (inList (tokAt (i + 2), ["fromLarge", "toLarge", "toLargeX", "fromLargeWord", "toLargeWord"])) then true
                      else go (i + 1)
                  in
                    go lo
                  end
                fun hasWideInDecl k =
                  let
                    val dk = Vector.sub (depths, k)
                    val stops = ["fun", "struct", "sig", "signature", "functor", "structure"]
                    fun findLo i =
                      if i <= 0 then 0
                      else
                        let val t = tokAt i and di = Vector.sub (depths, i) in
                          if (inList (t, stops) andalso di <= dk) orelse (t = "val" andalso di <= 1) then i
                          else findLo (i - 1)
                        end
                    fun findHi i =
                      if i >= n then n
                      else
                        let val t = tokAt i and di = Vector.sub (depths, i) in
                          if (inList (t, stops) andalso di <= dk) orelse (t = "val" andalso di <= 1) then i
                          else findHi (i + 1)
                        end
                    val lo = findLo k
                    val hi = findHi (k + 1)
                    fun scan i =
                      if i >= hi then false
                      else
                        let
                          val t = tokAt i
                          val isWideTypeTok =
                            StringSet.member (fileWideTypes, t)
                            andalso (i = 0 orelse (tokAt (i - 1) <> "val" andalso tokAt (i - 1) <> "fun"))
                        in
                          if inList (t, wideToks) orelse isWideTypeTok then true
                          else scan (i + 1)
                        end
                  in
                    scan lo
                  end
                fun checkTok k =
                  if k >= n then ()
                  else
                    let val t = tokAt k in
                      if not (isBigWordLit t) then checkTok (k + 1)
                      else
                        let
                          val annotWord = k + 2 < n andalso tokAt (k + 1) = ":" andalso tokAt (k + 2) = "word"
                          val annotWordDot = k + 4 < n andalso tokAt (k + 1) = ":" andalso tokAt (k + 2) = "Word"
                                             andalso tokAt (k + 3) = "." andalso tokAt (k + 4) = "word"
                        in
                          if annotWord orelse annotWordDot then
                            fail (path, lineAt k, t, "annotated default Word.word")
                          else if directDefaultWordOp k then
                            fail (path, lineAt k, t, "direct Word.* operation")
                          else if fileWide orelse hasWideInDecl k then
                            ()
                          else
                            fail (path, lineAt k, t, "untyped default-Word literal >= 0x80000000");
                          checkTok (k + 1)
                        end
                    end
              in
                checkTok 0
              end
          end
        val () = List.app checkFile files
      in
        if !errors = 0 then
          say ("hygiene-word31: OK (" ^ Int.toString (length files) ^ " files checked)\n")
        else ()
      end

    fun extractMakefileVar (mkLines : string list, varName : string) : string list =
      let
        val prefix1 = varName ^ " :="
        val prefix2 = varName ^ " ="
        fun stripComment s =
          let val (pre, _) = Substring.position "#" (Substring.full s)
          in Substring.string pre end
        fun collect ([], _, acc) = acc
          | collect (line :: rest, false, acc) =
              let
                val rhsOpt =
                  if String.isPrefix prefix1 line then SOME (String.extract (line, size prefix1, NONE))
                  else if String.isPrefix prefix2 line then SOME (String.extract (line, size prefix2, NONE))
                  else NONE
              in
                case rhsOpt of
                  NONE => collect (rest, false, acc)
                | SOME rhs =>
                    let
                      val tr = trim (stripComment rhs)
                      val cont = String.isSuffix "\\" tr
                      val clean = if cont then String.substring (tr, 0, size tr - 1) else tr
                    in
                      collect (rest, cont, acc @ String.tokens Char.isSpace clean)
                    end
              end
          | collect (line :: rest, true, acc) =
              let
                val tr = trim (stripComment line)
                val cont = String.isSuffix "\\" tr
                val clean = if cont then String.substring (tr, 0, size tr - 1) else tr
              in
                collect (rest, cont, acc @ String.tokens Char.isSpace clean)
              end
      in
        collect (mkLines, false, [])
      end

    fun findDuplicates (xs : string list) : string list =
      let
        val (_, dups) =
          List.foldl (fn (x, (seen, dup)) =>
            if StringSet.member (seen, x) then (seen, StringSet.add (dup, x))
            else (StringSet.add (seen, x), dup))
            (StringSet.empty, StringSet.empty) xs
      in
        StringSet.toList dups
      end

    fun toSet (xs : string list) : StringSet.set = StringSet.fromList xs

    (* Guard 4: tools/builder/package-runtime.sml == BUILDER_LIB_SRCS (Makefile) == tools/builder/native.mlb. *)
    fun hygieneBuilderParity () =
      let
        val pkgText = read (fromRoot "tools/builder/package-runtime.sml")
        val (_, pkgPost) = Substring.position "val librarySources" (Substring.full pkgText)
        val (_, pkgArr) = Substring.position "[" pkgPost
        val (pkgBody, _) = Substring.position "]" pkgArr
        val pkgList =
          List.filter (fn t => String.isPrefix "lib/" t)
            (lexBuild (Substring.string (Substring.triml 1 pkgBody)))

        val mkLines = String.fields (fn c => c = #"\n") (read (fromRoot "Makefile"))
        val mkList = extractMakefileVar (mkLines, "BUILDER_LIB_SRCS")

        val mlbList =
          List.mapPartial (fn line =>
            let val t = trim line in
              if String.isPrefix "../../lib/" t then SOME (String.extract (t, size "../../", NONE)) else NONE
            end) (lines (read (fromRoot "tools/builder/native.mlb")))

        fun firstDiff ([], [], _) = NONE
          | firstDiff (x :: _, [], i) = SOME ("index " ^ Int.toString i ^ ": " ^ x ^ " vs (end)")
          | firstDiff ([], y :: _, i) = SOME ("index " ^ Int.toString i ^ ": (end) vs " ^ y)
          | firstDiff (x :: xs, y :: ys, i) =
              if x = y then firstDiff (xs, ys, i + 1)
              else SOME ("index " ^ Int.toString i ^ ": " ^ x ^ " vs " ^ y)

        val errors = ref 0
        fun fail msg = (errors := !errors + 1; say ("FAIL hygiene-builder-parity: " ^ msg ^ "\n"))
        val () = if null pkgList then fail "empty librarySources in tools/builder/package-runtime.sml" else ()
        val () = if null mkList then fail "empty BUILDER_LIB_SRCS in Makefile" else ()
        val () = if null mlbList then fail "empty lib list in tools/builder/native.mlb" else ()
        val () =
          case firstDiff (pkgList, mkList, 0) of
            NONE => ()
          | SOME d => fail ("package-runtime.sml vs Makefile BUILDER_LIB_SRCS differ at " ^ d)
        val () =
          case firstDiff (pkgList, mlbList, 0) of
            NONE => ()
          | SOME d => fail ("package-runtime.sml vs tools/builder/native.mlb differ at " ^ d)
      in
        if !errors = 0 then
          say ("hygiene-builder-parity: OK (" ^ Int.toString (length pkgList) ^ " files in exact 1:1 parity)\n")
        else ()
      end

    (* Guard 5: 0 unsealed/legacy/stray library.build, 0 cross-lib collisions, canonical Area: enforcement. *)
    fun hygieneLibraryHygiene () =
      let
        val errors = ref 0
        fun fail msg = (errors := !errors + 1; say ("FAIL hygiene-library-hygiene: " ^ msg ^ "\n"))
        val () = List.app (fn legacy =>
          if exists (fromRoot legacy) then fail ("legacy/stray build file exists: " ^ legacy) else ())
          ["lib/language/lisp/library/library.build", "lib/language/scheme/library/scm_library.build"]

        val builds = collectAllBuilds ()
        val reexportPairs = [
          ("logic", "logic/rewrite")
        ]
        fun isAllowedReexport (a, b) =
          List.exists (fn (x, y) => (x = a andalso y = b) orelse (x = b andalso y = a)) reexportPairs
        val symbolOwners = ref StringMap.empty
        fun checkBuild (path, name, info : build_info) =
          let
            val () = if #emptyReq info then fail (path ^ " has empty requires end") else ()
            val () =
              if name <> "basis" andalso (not (#hasExports info) orelse null (#exports info)) then
                fail (path ^ " lacks exports (...) boundary")
              else ()
          in
            if isGeneratedFfiBuild path then ()
            else
              let
                val readmePath = "lib/" ^ name ^ "/README.md"
                val () =
                  if not (exists (fromRoot readmePath)) then
                    fail ("missing " ^ readmePath ^ " for " ^ path)
                  else
                    case extractAreaComment (read (fromRoot readmePath)) of
                      NONE => fail (readmePath ^ " lacks Area: header")
                    | SOME area =>
                        if inList (area, canonicalAreas) then ()
                        else fail (readmePath ^ " has non-canonical Area: \"" ^ area ^ "\"")
              in
                List.app (fn (kind, sym) =>
                  let val key = kind ^ ":" ^ sym in
                    case StringMap.find (!symbolOwners, key) of
                      NONE => symbolOwners := StringMap.insert (!symbolOwners, key, name)
                    | SOME prev =>
                        if isAllowedReexport (prev, name) then ()
                        else fail ("cross-library export collision on " ^ kind ^ " " ^ sym ^ ": " ^ prev ^ " and " ^ name)
                  end) (#exports info)
              end
          end
        val () = List.app checkBuild builds

        (* Enforce canonical areas in docs/lib/README.md *)
        val docPath = "docs/lib/README.md"
        val () =
          if not (exists (fromRoot docPath)) then fail ("missing " ^ docPath)
          else
            let
              val headings =
                List.mapPartial (fn l =>
                  if String.isPrefix "## " l then SOME (trim (String.extract (l, 3, NONE))) else NONE)
                  (lines (read (fromRoot docPath)))
              val () = List.app (fn h =>
                if inList (h, canonicalAreas) then ()
                else fail (docPath ^ " has non-canonical area heading \"## " ^ h ^ "\"")) headings
              val () =
                if length headings <> length canonicalAreas then
                  fail (docPath ^ " has " ^ Int.toString (length headings) ^ " area headings (expected "
                        ^ Int.toString (length canonicalAreas) ^ ")")
                else ()
            in () end

        (* Enforce canonical areas in non-basis library source Area: headers *)
        val libSources = hygieneWalk ("lib", isSmlOrSig)
        val () = List.app (fn path =>
          if String.isPrefix "lib/basis/" path orelse isGeneratedFfiBuild path then ()
          else
            case extractAreaComment (read (fromRoot path)) of
              NONE => ()
            | SOME area =>
                if inList (area, canonicalAreas) then ()
                else fail (path ^ " has non-canonical Area: \"" ^ area ^ "\"")) libSources
      in
        if !errors = 0 then
          say ("hygiene-library-hygiene: OK (" ^ Int.toString (length builds) ^ " libraries, "
               ^ Int.toString (length canonicalAreas) ^ " canonical areas)\n")
        else ()
      end

    (* Guard 6: 0 hardcoded personal or temporary host paths in lib/, src/, tools/, tests/runner/. *)
    fun hygieneNoHostPaths () =
      let
        fun isSmlSigOrBuild name = isSmlOrSig name orelse String.isSuffix ".build" name
        val files = List.concat (List.map (fn d => hygieneWalk (d, isSmlSigOrBuild)) ["lib", "src", "tools", "tests/runner"])
        val hostNeedles = ["/" ^ "home/", "/" ^ "Users/", "/" ^ "tmp/" ^ "opencode/"]
        val errors = ref 0
        fun fail (path, lineNo, needle) =
          (errors := !errors + 1;
           say ("FAIL hygiene-no-host-paths: " ^ path ^ ":" ^ Int.toString lineNo
                ^ ": contains hardcoded path prefix \"" ^ needle ^ "\"\n"))
        fun checkOne path =
          let val text = read (fromRoot path) in
            if List.exists (fn needle => String.isSubstring needle text) hostNeedles then
              let
                fun scanLines (_, []) = ()
                  | scanLines (n, line :: rest) =
                      (List.app (fn needle =>
                         if String.isSubstring needle line then fail (path, n, needle) else ())
                         hostNeedles;
                       scanLines (n + 1, rest))
              in
                scanLines (1, String.fields (fn c => c = #"\n") text)
              end
            else ()
          end
        val () = List.app checkOne files
      in
        if !errors = 0 then
          say ("hygiene-no-host-paths: OK (" ^ Int.toString (length files) ^ " files checked)\n")
        else ()
      end

    (* Guard 7: exact 1:1 parity across EXTERNAL_SRCS (conf.sml files), ExternalMain.main arms, and CONF_TARGETS. *)
    fun hygieneExternalDispatch () =
      let
        val errors = ref 0
        fun fail msg = (errors := !errors + 1; say ("FAIL hygiene-external-dispatch: " ^ msg ^ "\n"))
        val mkLines = String.fields (fn c => c = #"\n") (read (fromRoot "Makefile"))
        val confTargetAliases = [
          ("xincludeconf", "xinclude"),
          ("xsdconf", "xsdtests"),
          ("qt3conf", "qt3"),
          ("xqutsconf", "xquts"),
          ("xqfttsconf", "xqftts"),
          ("xslt30conf", "xslt30"),
          ("xproc30conf", "xproc30"),
          ("html5libconf", "html5lib")
        ]
        fun aliasTarget base =
          case List.find (fn (k, _) => k = base) confTargetAliases of
            SOME (_, target) => target
          | NONE => base

        val extSrcs = extractMakefileVar (mkLines, "EXTERNAL_SRCS")
        val extConfTargets =
          List.mapPartial (fn p =>
            if String.isSuffix "conf.sml" p then
              let val base = OS.Path.base (OS.Path.file p) in SOME (aliasTarget base) end
            else NONE) extSrcs

        val confTargets = extractMakefileVar (mkLines, "CONF_TARGETS")

        val extMainText = read (fromRoot "tests/runner/external-main.sml")
        val (_, mainStart) = Substring.position "fun main " (Substring.full extMainText)
        val (mainBody, _) = Substring.position "| main (suite" mainStart
        val mainToks = lexBuild (Substring.string mainBody)
        fun extractArms ([], acc) = List.rev acc
          | extractArms ("main" :: "(" :: cmd :: "::" :: rest, acc) =
              if cmd = "mlton-made" then extractArms (rest, acc)
              else extractArms (rest, cmd :: acc)
          | extractArms (_ :: rest, acc) = extractArms (rest, acc)
        val mainArms = extractArms (mainToks, [])

        val () = if null extConfTargets then fail "no *conf.sml entries found in Makefile EXTERNAL_SRCS" else ()
        val () = if null confTargets then fail "empty CONF_TARGETS in Makefile" else ()
        val () = if null mainArms then fail "no dispatch arms found in ExternalMain.main" else ()

        val () = List.app (fn d => fail ("duplicate *conf.sml target in EXTERNAL_SRCS: " ^ d)) (findDuplicates extConfTargets)
        val () = List.app (fn d => fail ("duplicate target in CONF_TARGETS: " ^ d)) (findDuplicates confTargets)
        val () = List.app (fn d => fail ("duplicate dispatch arm in ExternalMain.main: " ^ d)) (findDuplicates mainArms)

        val extSet = toSet extConfTargets
        val confSet = toSet confTargets
        val armSet = toSet mainArms

        fun checkPair (lhsName, lhsSet, rhsName, rhsSet) =
          StringSet.app (fn item =>
            if StringSet.member (rhsSet, item) then ()
            else fail ("in " ^ lhsName ^ " but missing from " ^ rhsName ^ ": " ^ item)) lhsSet

        val () = checkPair ("EXTERNAL_SRCS", extSet, "CONF_TARGETS", confSet)
        val () = checkPair ("CONF_TARGETS", confSet, "EXTERNAL_SRCS", extSet)
        val () = checkPair ("EXTERNAL_SRCS", extSet, "ExternalMain.main", armSet)
        val () = checkPair ("ExternalMain.main", armSet, "EXTERNAL_SRCS", extSet)
        val () = checkPair ("CONF_TARGETS", confSet, "ExternalMain.main", armSet)
        val () = checkPair ("ExternalMain.main", armSet, "CONF_TARGETS", confSet)
      in
        if !errors = 0 then
          say ("hygiene-external-dispatch: OK (" ^ Int.toString (length confTargets) ^ " suites in exact 1:1 parity)\n")
        else ()
      end

    (* Guard 8: nested lib/<parent>/<sublib>/README.md Area: matches parent Area: (modulo explicit allowlist). *)
    fun hygieneAreaColocation () =
      let
        val errors = ref 0
        fun fail msg = (errors := !errors + 1; say ("FAIL hygiene-area-colocation: " ^ msg ^ "\n"))
        val allowlist = [
          ("midi/net", "Networking and protocols"),
          ("rdf/sqlite", "Databases"),
          ("dot/viz", "Graphics"),
          ("graphio/viz", "Graphics"),
          ("sparse/exact", "Mathematics")
        ]
        fun isAllowlisted (lib, area) =
          List.exists (fn (aLib, aArea) => aLib = lib andalso aArea = area) allowlist

        val builds =
          List.filter (fn (path, _, _) => not (isGeneratedFfiBuild path)) (collectAllBuilds ())
        val areaByLib =
          List.foldl (fn ((_, name, _), m) =>
            let val readme = "lib/" ^ name ^ "/README.md" in
              if exists (fromRoot readme) then
                case extractAreaComment (read (fromRoot readme)) of
                  SOME area => StringMap.insert (m, name, area)
                | NONE => m
              else m
            end) StringMap.empty builds

        fun findAncestorArea name =
          let
            fun go cur =
              let val p = OS.Path.dir cur in
                if p = "" orelse p = "." then NONE
                else
                  case StringMap.find (areaByLib, p) of
                    SOME ancArea => SOME (p, ancArea)
                  | NONE => go p
              end
          in
            go name
          end

        val nestedCount = ref 0
        val () = List.app (fn (_, name, _) =>
          if not (String.isSubstring "/" name) then ()
          else
            let val () = nestedCount := !nestedCount + 1 in
              case StringMap.find (areaByLib, name) of
                NONE => fail ("missing Area: in lib/" ^ name ^ "/README.md")
              | SOME childArea =>
                  (case findAncestorArea name of
                     NONE => ()
                   | SOME (anc, ancArea) =>
                       if childArea = ancArea orelse isAllowlisted (name, childArea) then ()
                       else fail ("lib/" ^ name ^ "/README.md has Area: \"" ^ childArea
                                  ^ "\" but ancestor lib/" ^ anc ^ "/README.md has Area: \"" ^ ancArea ^ "\""))
            end) builds

        (* For unparented multi-segment namespaces (ffi, language, math, test),
           verify siblings share the same Area:. *)
        val sharedNamespaces = ["ffi", "language", "math", "test"]
        val () = List.app (fn ns =>
          let
            val prefix = ns ^ "/"
            val members =
              List.mapPartial (fn (_, name, _) =>
                if String.isPrefix prefix name then
                  (case StringMap.find (areaByLib, name) of
                     SOME area => if isAllowlisted (name, area) then NONE else SOME (name, area)
                   | NONE => NONE)
                else NONE) builds
          in
            case members of
              [] => ()
            | (firstLib, firstArea) :: rest =>
                List.app (fn (lib, area) =>
                  if area = firstArea then ()
                  else fail ("lib/" ^ lib ^ "/README.md has Area: \"" ^ area
                             ^ "\" differing from sibling lib/" ^ firstLib ^ "/README.md Area: \"" ^ firstArea ^ "\""))
                  rest
          end) sharedNamespaces
      in
        if !errors = 0 then
          say ("hygiene-area-colocation: OK (" ^ Int.toString (!nestedCount) ^ " nested libraries checked)\n")
        else ()
      end

    (* Guard 9: exact 1:1 parity across lib/**/library.build, DOCS_OVERVIEW, REPL_LIBS, tools.sml replLibs, components.tsv. *)
    fun hygieneLibRegistries () =
      let
        val errors = ref 0
        fun fail msg = (errors := !errors + 1; say ("FAIL hygiene-lib-registries: " ^ msg ^ "\n"))

        val diskLibs =
          List.map (fn (_, name, _) => name)
            (List.filter (fn (path, _, _) => not (isGeneratedFfiBuild path)) (collectAllBuilds ()))
        val mkLines = String.fields (fn c => c = #"\n") (read (fromRoot "Makefile"))

        val docsToks = extractMakefileVar (mkLines, "DOCS_OVERVIEW")
        fun extractDocsLibs ([], acc) = List.rev acc
          | extractDocsLibs ("--library-page" :: lib :: rest, acc) = extractDocsLibs (rest, lib :: acc)
          | extractDocsLibs (_ :: rest, acc) = extractDocsLibs (rest, acc)
        val docsLibs = extractDocsLibs (docsToks, [])

        val mkReplLibs = extractMakefileVar (mkLines, "REPL_LIBS")

        val toolsText = read (fromRoot "tests/runner/tools.sml")
        val (_, toolsPost) = Substring.position "val replLibs" (Substring.full toolsText)
        val (_, toolsArr) = Substring.position "[" toolsPost
        val (toolsBody, _) = Substring.position "]" toolsArr
        val toolsReplLibs =
          List.filter (fn t => t <> "," andalso t <> "")
            (lexBuild (Substring.string (Substring.triml 1 toolsBody)))

        val nonReplLibs = [
          "basis", "compiler",
          "test/property", "test/property/basis", "test/unit", "test/runner",
          "sdl", "ffi/win32/mock", "ffi/win32/model", "ffi/win32/native", "ffi/win32/sdldriver"
        ]

        val compLines = String.fields (fn c => c = #"\n") (read (fromRoot "tests/runner/components.tsv"))
        val compLibPrefixes =
          List.mapPartial (fn raw =>
            let val s = trim raw in
              if s = "" orelse String.isPrefix "#" s then NONE
              else
                case String.fields (fn c => c = #"\t") s of
                  [pat, _] =>
                    if String.isPrefix "lib/" pat andalso String.isSuffix "/*" pat then
                      SOME (String.substring (pat, 4, size pat - 6))
                    else NONE
                | _ => NONE
            end) compLines

        val () = List.app (fn d => fail ("duplicate library.build name on disk: " ^ d)) (findDuplicates diskLibs)
        val () = List.app (fn d => fail ("duplicate --library-page in Makefile DOCS_OVERVIEW: " ^ d)) (findDuplicates docsLibs)
        val () = List.app (fn d => fail ("duplicate entry in Makefile REPL_LIBS: " ^ d)) (findDuplicates mkReplLibs)
        val () = List.app (fn d => fail ("duplicate entry in tests/runner/tools.sml replLibs: " ^ d)) (findDuplicates toolsReplLibs)
        val () = List.app (fn d => fail ("duplicate lib/<name>/* entry in tests/runner/components.tsv: " ^ d)) (findDuplicates compLibPrefixes)

        val diskSet = toSet diskLibs
        val docsSet = toSet docsLibs
        val mkReplSet = toSet mkReplLibs
        val toolsReplSet = toSet toolsReplLibs
        val nonReplSet = toSet nonReplLibs
        val compSet = toSet compLibPrefixes

        fun checkSetEq (lhsName, lhsSet, rhsName, rhsSet) =
          (StringSet.app (fn item =>
             if StringSet.member (rhsSet, item) then ()
             else fail ("in " ^ lhsName ^ " but missing from " ^ rhsName ^ ": " ^ item)) lhsSet;
           StringSet.app (fn item =>
             if StringSet.member (lhsSet, item) then ()
             else fail ("in " ^ rhsName ^ " but missing from " ^ lhsName ^ ": " ^ item)) rhsSet)

        (* 1. Disk libraries == DOCS_OVERVIEW *)
        val () = checkSetEq ("lib/**/library.build", diskSet, "Makefile DOCS_OVERVIEW", docsSet)

        (* 2. Makefile REPL_LIBS == tools.sml replLibs *)
        val () = checkSetEq ("Makefile REPL_LIBS", mkReplSet, "tools.sml replLibs", toolsReplSet)

        (* 3. REPL_LIBS disjoint from nonReplLibs, and REPL_LIBS U nonReplLibs == diskLibs *)
        val () = StringSet.app (fn item =>
          if StringSet.member (mkReplSet, item) then
            fail ("non-REPL library listed in Makefile REPL_LIBS: " ^ item)
          else ()) nonReplSet
        val () = checkSetEq ("lib/**/library.build", diskSet,
                             "REPL_LIBS + nonReplLibs", StringSet.union (mkReplSet, nonReplSet))

        (* 4. components.tsv coverage for all disk libraries (and no stale lib entries) *)
        val () = StringSet.app (fn lib =>
          let
            val covered =
              StringSet.member (compSet, lib)
              orelse (String.isPrefix "ffi/" lib andalso StringSet.member (compSet, "ffi"))
              orelse (lib = "test/property/basis" andalso StringSet.member (compSet, "test/property"))
          in
            if covered then ()
            else fail ("lib/" ^ lib ^ "/library.build lacks coverage in tests/runner/components.tsv")
          end) diskSet
        val () = StringSet.app (fn prefix =>
          let
            val valid =
              StringSet.member (diskSet, prefix)
              orelse (prefix = "ffi" andalso List.exists (String.isPrefix "ffi/") diskLibs)
          in
            if valid then ()
            else fail ("stale lib/" ^ prefix ^ "/* entry in tests/runner/components.tsv")
          end) compSet
      in
        if !errors = 0 then
          say ("hygiene-lib-registries: OK (" ^ Int.toString (length diskLibs)
               ^ " libraries in parity across DOCS_OVERVIEW, REPL_LIBS, tools.sml, components.tsv)\n")
        else ()
      end

    (* Guard 10: 0 occurrences of non-standard External equivalents tag in lib/** .sml/.sig files. *)
    fun hygieneEquivalentsTag () =
      let
        val files = hygieneWalk ("lib", isSmlOrSig)
        val needle = "External " ^ "equivalents:"
        val errors = ref 0
        fun fail (path, lineNo) =
          (errors := !errors + 1;
           say ("FAIL hygiene-equivalents-tag: " ^ path ^ ":" ^ Int.toString lineNo
                ^ ": uses non-standard \"" ^ needle ^ "\" (use \"Equivalents:\")\n"))
        fun checkOne path =
          let val text = read (fromRoot path) in
            if String.isSubstring needle text then
              let
                fun scanLines (_, []) = ()
                  | scanLines (n, line :: rest) =
                      (if String.isSubstring needle line then fail (path, n) else ();
                       scanLines (n + 1, rest))
              in
                scanLines (1, String.fields (fn c => c = #"\n") text)
              end
            else ()
          end
        val () = List.app checkOne files
      in
        if !errors = 0 then
          say ("hygiene-equivalents-tag: OK (" ^ Int.toString (length files) ^ " files checked)\n")
        else ()
      end
  end

  (* the tools of the Makefile: each bin/NAME.rbc its text has a rule for *)
  fun makefileTools () =
    let
      fun targets line =
        let val (head,rest)=Substring.splitl (fn c => c <> #":") (Substring.full line)
        in if String.isPrefix "bin/" line andalso not (Substring.isEmpty rest)
           then List.filter (String.isSuffix ".rbc") (String.tokens Char.isSpace (Substring.string head)) else [] end
      fun add (t,ts)=if List.exists (fn u => u=t) ts then ts else t :: ts
    in List.rev (List.foldl add [] (List.concat (List.map targets (lines (read (fromRoot "Makefile")))))) end
  (* a tool compiled as its rule in the Makefile says, into the run's
     directory and at RUNE_LINT=2, whatever made the tree's own: the line of
     the recipe that writes it (make -n, bin/rune.rbc taken as new, so that
     every tool's is printed), with another -o *)
  fun toolLint target =
    let
      val name=OS.Path.base (OS.Path.file target)
      val out=run ^ "/tools/" ^ name
      val ()=(rmTree out;mkdirs out)
      fun failed why=say ("FAIL tools/" ^ name ^ ": " ^ why ^ "\n")
      val flag=" -o " ^ target
      fun joined (l :: m :: rest)=if String.isSuffix "\\" l then joined (String.substring (l,0,size l-1) ^ m :: rest) else l :: joined (m :: rest)
        | joined ls=ls
      fun redirected line=
        let val (before',found)=Substring.position flag (Substring.full line)
            val after'=if Substring.isEmpty found then found else Substring.triml (size flag) found
        in if Substring.isEmpty found orelse not (Substring.isEmpty after' orelse Char.isSpace (Substring.sub (after',0))) then NONE
           else SOME (Substring.string before' ^ " -o " ^ quote (out ^ "/" ^ name ^ ".rbc") ^ Substring.string after') end
      val asked=exec {cmd=[env ("MAKE","make"),"-n","--no-print-directory","-W","bin/rune.rbc",target],dir=SOME root,stdin="",
                      stdout=out ^ "/recipe",stderr=out ^ "/recipe.err",timeout=120}
    in
      if asked<>0 then failed ("make -n " ^ target ^ ": " ^ firstNonEmpty (out ^ "/recipe.err"))
      else case List.mapPartial redirected (joined (lines (read (out ^ "/recipe")))) of
        [compile] =>
          let
            val status=execEnv (setEnv ("RUNE_LINT","2"))
              {cmd=["/bin/sh","-c",compile],dir=SOME root,stdin="",stdout=out ^ "/out",stderr=out ^ "/err",timeout=1500}
            val said=lines (read (out ^ "/err"))
            val error=case List.find (String.isSubstring "error") said of SOME l => l | NONE => firstNonEmpty (out ^ "/err")
          in if status=0 then () else failed ("does not compile at RUNE_LINT=2: " ^ error ^ "\n  RUNE_LINT=2 " ^ compile) end
      | found => failed (Int.toString (length found) ^ " lines of its recipe write it with -o, not one: make -n -W bin/rune.rbc " ^ target)
    end
  (* tools/NAME, a test of each tool of the Makefile, of the level campaign
     and not the milestone's: what compiles a tool a test names is make's to
     say, with the lints or without. Not the compiler, whose rule has it lint
     itself, and which is there before anything else is made. Where the Makefile's text shows no tool
     at all, tools/@none says so and fails *)
  fun tools () =
    tagged ["nightly","campaign-only","component:build","component:compiler"]
      (Test.describe "tools" (case List.filter (fn t => t <> "bin/rune.rbc") (makefileTools ()) of
          [] => [job "@none" ["build-tool-none"] []]
        | all => List.map (fn t => job (OS.Path.base (OS.Path.file t)) ["build-tool-lint",t] []) all))
  fun command ["build-asm-check"]=SOME asmCheck
    | command ["build-tool-lint",target]=SOME (fn () => toolLint target)
    | command ["build-tool-none"]=SOME (fn () => say "FAIL tools: no rule of a bin/NAME.rbc in the Makefile's text (BuildChecks.makefileTools)\n")
    | command ["build-asm-faults"]=SOME asmFaults
    | command ["build-jit-compile"]=SOME compile
    | command ["build-jit-deep",name]=SOME (fn () => deep name)
    | command ["build-compiler-layout"]=SOME compilerLayout
    | command ["build-library-exports"]=SOME libraryExports
    | command ["build-library-model"]=SOME LibraryModel.run'
    | command ["build-namespaces"]=SOME Namespaces.run'
    | command ["build-virtual-libraries"]=SOME VirtualLibraries.run'
    (* its random edits alone, RUNE_VIRTUAL_EDITS of them from RUNE_VIRTUAL_EDITS_SEED *)
    | command ["build-virtual-edits"]=SOME (fn () => (VirtualLibraries.tree (); VirtualLibraries.edits ()))
    | command ["build-plan-round-trip"]=SOME planRoundTrip
    | command ["build-plans"]=SOME plans
    | command ["build-identity"]=SOME identity
    | command ["build-compiler-api"]=SOME compilerApi
    | command ["build-migrate"]=SOME migrate
    | command ["build-environ"]=SOME environ
    | command ["build-environ-child"]=SOME environChild
    | command ["build-hygiene-dead-requires"]=SOME hygieneDeadRequires
    | command ["build-hygiene-ascii"]=SOME hygieneAscii
    | command ["build-hygiene-basis-constants"]=SOME hygieneBasisConstants
    | command ["build-hygiene-word31"]=SOME hygieneWord31
    | command ["build-hygiene-builder-parity"]=SOME hygieneBuilderParity
    | command ["build-hygiene-library-hygiene"]=SOME hygieneLibraryHygiene
    | command ["build-hygiene-no-host-paths"]=SOME hygieneNoHostPaths
    | command ["build-hygiene-external-dispatch"]=SOME hygieneExternalDispatch
    | command ["build-hygiene-area-colocation"]=SOME hygieneAreaColocation
    | command ["build-hygiene-lib-registries"]=SOME hygieneLibRegistries
    | command ["build-hygiene-equivalents-tag"]=SOME hygieneEquivalentsTag
    | command _=NONE
  val vm=Test.needs ["bin/rune-windows","bin/runevm-stack"] (Test.it "vm-refusals"
    {program="/bin/sh",args=["sh","-c","exec \"$RUNE_TEST_ROOT\"/bin/rune-windows vm --vm \"${RUNEVM:-bin/runevm-stack}\" --out \"$RUNE_TEST_RUN/low-level/vm\""],
     env=NONE,dir=SOME ".",stdin=NONE,timeout=Time.fromSeconds 900,cap=0,cpus=1,memory=500,pools=[],exclusive=false,after=[],judge=failLines} : Run.command Test.tree)
  val tree=Test.describe "low-level"
    [tagged ["check","test-build","component:compiler","component:build"]
       (job "compiler-layout" ["build-compiler-layout"] []),
     tagged ["check","test-build","test-lib","component:compiler"]
       (job "library-exports" ["build-library-exports"] []),
     tagged ["check","test-build","test-lib","component:compiler"]
       (job "library-model" ["build-library-model"] []),
     tagged ["check","test-build","test-lib","component:compiler","component:basis"]
       (job "namespaces" ["build-namespaces"] []),
     tagged ["check","test-build","test-lib","component:compiler"]
       (job "virtual-libraries" ["build-virtual-libraries"] []),
     tagged ["check","test-build","component:compiler","component:build"]
       (job "plan-round-trip" ["build-plan-round-trip"] []),
     tagged ["check","quick","test-build","component:build","component:compiler"]
       (job "plans" ["build-plans"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-dead-requires" ["build-hygiene-dead-requires"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-ascii" ["build-hygiene-ascii"] []),
     tagged ["check","quick","test-build","component:build","component:basis"]
       (job "hygiene-basis-constants" ["build-hygiene-basis-constants"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-word31" ["build-hygiene-word31"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-builder-parity" ["build-hygiene-builder-parity"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-library-hygiene" ["build-hygiene-library-hygiene"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-no-host-paths" ["build-hygiene-no-host-paths"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-external-dispatch" ["build-hygiene-external-dispatch"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-area-colocation" ["build-hygiene-area-colocation"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-lib-registries" ["build-hygiene-lib-registries"] []),
     tagged ["check","quick","test-build","test-lib","component:build","component:compiler"]
       (job "hygiene-equivalents-tag" ["build-hygiene-equivalents-tag"] []),
     tagged ["check","test-build","test-incremental","component:build","component:compiler"]
       (job "identity" ["build-identity"] []),
     tagged ["check","test-build","component:build","component:compiler"]
       (job "migrate" ["build-migrate"] []),
     tagged ["check","test-compiler-api","test-lib","component:compiler"]
       (job "compiler-api" ["build-compiler-api"] []),
     tagged ["check","test","test-low-level","component:runtime"]
       (Test.describe "basic" [vm,executable "heap" "build/heap_test" [],executable "cells" "build/cells_test" [],job "environ" ["build-environ"] []]),
     tagged ["check","layout","test-heap","test-heap-hooks","component:runtime/gc"]
       (Test.describe "heap-hooks" (List.map (fn (name,binary) => executable name binary [])
          [("default","build/heap_test"),("gc-bits","build/heap_test-gcbits"),("cards","build/heap_test-cards")])),
     tagged ["check","test-register-jit","test-register-jit-steps","component:runtime/jit"]
       (Test.describe "jit"
         [job "encoder-independence" ["build-asm-check"] [],
          tagged ["quick"] (job "encoder-faults" ["build-asm-faults"] []),
          executable "executable-memory" "bin/runevm" ["--jit-check"],
          executable "x64" "build/register/x64_test" [],
          executable "x64-allocation-failures" "build/register/x64_fail_test" [],
          executable "a64" "build/register/a64_test" [],
          executable "a64-allocation-failures" "build/register/a64_fail_test" [],
          executable "masm" "build/register/masm_test" [],executable "divconst" "build/register/divconst_test" [],
          job "compile-deeprec" ["build-jit-compile"] [],
          Test.describe "deeprec" (List.map (fn (name,_) => job name ["build-jit-deep",name] ["low-level/jit/compile-deeprec"]) modes)])]
end
