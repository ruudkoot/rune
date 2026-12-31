(* Acceptance coordination stays in SML. C compilers and native processes
   are independent subjects, bounded by Children and the outer runner. *)
structure FfiChecks =
struct
  open Sh
  exception Failed of string
  fun need (ok, message) = if ok then () else raise Failed message
  fun field name value = case Json.member (name, value) of SOME v => v
    | NONE => raise Failed ("missing manifest member " ^ name)
  fun string (Json.String s) = s | string _ = raise Failed "expected string"
  fun array (Json.Array xs) = xs | array _ = raise Failed "expected array"
  fun json path = Json.decode (read (fromRoot path))
  fun source base manifest =
    let val files = array (field "files" manifest)
        fun one v =
          let val path = string (field "path" v)
              val () = need (not (OS.Path.isAbsolute path) andalso
                not (List.exists (fn s => s = "..") (String.fields (fn c => c = #"/") path)), "unsafe source path")
              val file = base ^ "/" ^ path
              val () = need (exists file, "missing original source " ^ path)
          in need (Hex.encode (Sha256.digestString (read file)) = string (field "sha256" v),
                   "original source hash differs: " ^ path) end
    in List.app one files; say ("PASS ffi/sources: " ^ Int.toString (length files) ^ " original files\n") end
  fun inventories () =
    let fun one (kind, count) =
          let val entries = array (field "entries" (json ("ffi/" ^ kind ^ "/inventory.json")))
              val names = List.map (string o field "foreign") entries
              fun unique [] = true | unique (x :: xs) = not (List.exists (fn y => x = y) xs) andalso unique xs
              val () = need (length names = count andalso unique names, "incomplete or duplicate " ^ kind ^ " inventory")
              val () = List.app (fn v =>
                (ignore (string (field "public" v)); ignore (field "source" v);
                 need (not (null (array (field "unresolved" v))) orelse string (field "implementation" v) = "complete",
                       "unreviewed policy lost its blocker"))) entries
          in say ("PASS ffi/inventory: " ^ kind ^ " " ^ Int.toString count ^ " declarations\n") end
        val requirements = array (field "requirements" (json "ffi/requirements.json"))
        val ids = List.map (string o field "id") requirements
        fun unique [] = true | unique (x :: xs) = not (List.exists (fn y => x = y) xs) andalso unique xs
        val () = need (unique ids, "duplicate requirement owner")
        val () = List.app (fn r => need (not (null (array (field "milestones" r))) andalso
          not (null (array (field "acceptanceOwners" r))), "requirement has no delivery/test owner")) requirements
        val () = List.app (fn n => need (List.exists (fn r => List.exists
          (fn m => string m = "M" ^ Int.toString n) (array (field "milestones" r))) requirements,
          "milestone has no requirement owner")) (List.tabulate (11, fn n => n))
        val sdl = array (field "entries" (json "ffi/sdl/inventory.json"))
        val () = need (not (List.exists (fn entry => string (field "foreign" entry) = "SDL_RunApp") sdl),
          "deferred SDL application-entry integration was selected")
    in one ("sdl", 53); one ("win32", 38);
       say ("PASS ffi/requirements: " ^ Int.toString (length ids) ^ " delivery/test owners\n") end
  val directory = run ^ "/ffi/" ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
  val commandNumber = ref 0
  fun execute name args =
    let val () = mkdirs directory
        val n = !commandNumber val () = commandNumber := n + 1
        val prefix = directory ^ "/" ^ name ^ "-" ^ Int.toString n
        val output = prefix ^ ".out"
        val errors = prefix ^ ".err"
        val () = write(prefix ^ ".command.json", Json.encode(Json.Array(List.map Json.String args)) ^ "\n")
        val start = Runtime.clock ()
        val status = Children.exec Subprocess.unlimited (fn e => e)
          {cmd = args, dir = SOME root, stdin = "", stdout = output, stderr = errors, timeout = 600}
    in (status, read output, read errors, Time.toString (Time.- (Runtime.clock (), start))) end
  fun command name args =
    let val (status, output, errors, seconds) = execute name args
        val () = need (status = 0, name ^ " exited " ^ Int.toString status ^ ": " ^ errors ^ output)
    in say ("PASS ffi/" ^ name ^ " (" ^ seconds ^ "s)\n"); output end
  (* A program that ends as at an uncaught exception escaping a callback,
     having printed nothing (tests/ffi/escape.sml). *)
  fun escapes name args =
    let val (status, output, errors, seconds) = execute name args
        val () = need (status = 1 andalso output = "" andalso
          String.isSubstring "in a foreign callback" errors,
          name ^ " exited " ^ Int.toString status ^ ", not 1 at an escaping exception: " ^ errors ^ output)
    in say ("PASS ffi/" ^ name ^ " (" ^ seconds ^ "s)\n") end
  (* A program that a fatal error stops at an address in the null page,
     having printed nothing (tests/ffi/address-null.mid). *)
  fun nullPage name args =
    let val (status, output, errors, seconds) = execute name args
        val () = need (status = 2 andalso output = "" andalso
          String.isSubstring "is in the null page" errors,
          name ^ " exited " ^ Int.toString status ^ ", not 2 at the null page: " ^ errors ^ output)
    in say ("PASS ffi/" ^ name ^ " (" ^ seconds ^ "s)\n") end
  fun compiler name = String.tokens Char.isSpace (env (name, if name = "CC" then "cc" else
    if name = "WINCC" then "x86_64-w64-mingw32-gcc" else "i686-w64-mingw32-gcc"))
  val flags = ["-std=c17", "-Wall", "-Wextra", "-Werror", "-pedantic", "-Itests/ffi"]
  fun layout profile output =
    let val actual = Json.decode (hd (lines (String.translate (fn #"\r" => "" | c => str c) output)))
        val target = json ("ffi/targets/" ^ profile ^ ".json")
        val widths = field "widths" target
        val expected = [("byteOrder", field "byteOrder" target), ("charSigned", field "charSigned" target)]
          @ List.map (fn n => (n, field n widths)) ["char", "short", "int", "long", "longLong", "pointer", "size", "wchar"]
          @ [("doubleAlign", field "double" (field "alignments" target)),
             ("pairSize", Json.int 16), ("pairAlign", Json.int 8), ("pairFraction", Json.int 8)]
    in List.app (fn (n, v) => need (field n actual = v, profile ^ " ABI mismatch: " ^ n)) expected;
       say ("PASS ffi/layout: " ^ profile ^ "\n") end
  fun contracts () =
    let val output = directory ^ "/contracts.rbc"
        val compiler = env ("RUNE", "bin/rune")
        fun one target vm =
          (ignore (command ("compile-" ^ target) [compiler, "--target=" ^ target,
                    "--build", "tests/ffi/contracts.build", "-o", output]);
           need (command ("contracts-" ^ target) [vm, output] =
             "PASS ffi/contracts: creation, paint cleanup, messages, timers, objects, destruction\n", "contract trace differs"))
    in one "registers" "bin/runevm"; one "stack" "bin/runevm-stack" end
  fun native withLibffi =
    let val executable = directory ^ "/oracle"
        val () = ignore (command "compile-c" (compiler "CC" @ flags @
          ["tests/ffi/fixture.c", "tests/ffi/variadic.c", "tests/ffi/oracle.c", "-o", executable]))
        val () = layout "linux-x86_64" (command "oracle-c" [executable])
        val () = if not withLibffi then () else
          let val ffiFlags = String.tokens Char.isSpace (command "pkg-config" ["pkg-config", "--cflags", "--libs", "libffi"])
              val () = ignore (command "compile-libffi" (compiler "CC" @ flags @
                ["-DRUNEFFI_TEST_LIBFFI", "tests/ffi/fixture.c", "tests/ffi/variadic.c", "tests/ffi/oracle.c", "-o", executable ^ "-ffi"] @ ffiFlags))
          in layout "linux-x86_64" (command "oracle-libffi" [executable ^ "-ffi"]) end
    in () end
  fun windows bits =
    let val cc = compiler (if bits = "64" then "WINCC" else "WINCC32")
        val executable = directory ^ "/oracle" ^ bits ^ ".exe"
        val gui = directory ^ "/gui" ^ bits ^ ".exe"
        val () = ignore (command ("compile-win" ^ bits) (cc @ flags @
          ["tests/ffi/fixture.c", "tests/ffi/variadic.c", "tests/ffi/oracle.c", "-o", executable]))
        val () = ignore (command ("compile-gui" ^ bits) (cc @ flags @
          ["tests/ffi/win32_oracle.c", "-luser32", "-lgdi32", "-o", gui]))
        val () = layout (if bits = "64" then "windows-x86_64" else "windows-x86")
          (command ("oracle-win" ^ bits) [executable])
    in ignore (command ("oracle-gui" ^ bits) [gui]) end
  fun runtime mode =
    let val ()=need(List.exists(fn value=>value=mode)["native","asan","tsan","windows32","windows64"],"unknown runtime mode")
        val compilerRune = env ("RUNE", "bin/rune")
        val library = directory ^ "/subject.so"
        val bytecode = directory ^ "/calls"
        fun compileAs label options source output = ignore(command ("compile-" ^ label ^ "-" ^ OS.Path.file source)
          ([compilerRune] @ options @ (if List.exists(fn uses=>source=uses)["tests/ffi/memory.sml","tests/ffi/owner.sml","tests/ffi/text.sml"] then ["--library","ffi/marshal","--library","ffi/runtime"] else []) @
           (if source="tests/ffi/escape.sml" orelse source="tests/ffi/callback-fibers.sml" orelse source="tests/ffi/blocking.sml" then ["--allow-prim"] else []) @
           (if String.isSuffix ".mid" source then ["--read-mid"] else []) @ [source,"-o",output]))
        fun compile target = compileAs target ["--target=" ^ target]
        (* an executable of the same (rune --native), run with collections as the VMs' runs are *)
        fun native label source output = compileAs ("native-" ^ label) ["--native"] source output
        fun nativeRunWith more executable arguments = ["env","RUNEVM_OPTIONS=--gc-stress 7 --gc-verify" ^ more,executable] @ arguments
        val nativeRun = nativeRunWith ""
        (* of the fixtures that are the fibers' (below) *)
        val nativeFibersRun = nativeRunWith " --slice=0"
        fun calls vm options output subject =
          need(String.isSubstring "PASS foreign calls:" (command (OS.Path.file vm ^ "-calls")
            (vm :: options @ [output,subject])),"foreign call fixture did not finish")
        fun callbacks vm options output subject =
          need(String.isSubstring "PASS foreign callbacks:" (command (OS.Path.file vm ^ "-callbacks")
            (vm :: options @ [output,subject])),"foreign callback fixture did not finish")
        (* callback-fibers.sml, and blocking.sml beside it. many: whether the
           VM runs more than one fiber; they switch only where they say so, as
           the fixtures want it *)
        fun blockingOf output = output ^ "-blocking.rbc"
        fun compileFibers target output =
          (compile target "tests/ffi/callback-fibers.sml" output;compile target "tests/ffi/blocking.sml" (blockingOf output))
        fun fibers many vm options output subject =
          let val fibers=if many then "many" else "one fiber"
              fun run name output line=need(String.isSubstring (line ^ fibers) (command (OS.Path.file vm ^ name)
                (vm :: options @ (if many then ["--slice=0"] else []) @ [output,subject])),name ^ ": the fixture did not finish")
          in run "-fibers" output "PASS fibers in callbacks: ";
             run "-blocking" (blockingOf output) "PASS blocking calls: ";
             (* the program's end does not wait for a call that is under way,
                and leaves the VM to the process's (vm_exit): what --gc-verify
                made for itself is then found by the leak checker *)
             ignore(command (OS.Path.file vm ^ "-blocking-left")
               (vm :: List.filter (fn option=>option<>"--gc-verify") options @ (if many then ["--slice=0"] else [])
                @ [blockingOf output,subject,"leaves"])) end
        fun memory vm options output subject =
          need(String.isSubstring "PASS native memory marshalling:" (command (OS.Path.file vm ^ "-memory")
            (vm :: options @ [output,subject])),"native memory fixture did not finish")
        fun owner vm options output subject =
          need(String.isSubstring "PASS explicit native owners:" (command (OS.Path.file vm ^ "-owner")
            (vm :: options @ [output,subject])),"native owner fixture did not finish")
        fun addresses vm options output subject =
          need(String.isSubstring "PASS raw addresses:" (command (OS.Path.file vm ^ "-addresses")
            (vm :: options @ [output,subject])),"raw address fixture did not finish")
        (* what tests/ffi/stdio.sml and rf_cb_say print, in the order they print it *)
        val stdioOutput =
          let fun said 0 = ["C before 0","callback 0 by print","callback 0 by a stream","C after"]
                | said n = let val s=Int.toString n
                           in ["C before " ^ s,"callback " ^ s ^ " by print"] @ said(n-1) @ ["callback " ^ s ^ " by a stream","C after"] end
          in String.concat(List.map(fn line=>line ^ "\n")(["program before the library","program before C"] @ said 0 @
               ["program between two calls"] @ said 2 @ [String.implode(List.tabulate(9999,fn _=> #"x"))] @ said 0 @
               ["error after C","program before the error","error after the program"] @ said 0 @ ["program at the end"])) end
        fun stdio name args =
          let val output=command name args
          in need(output=stdioOutput,"C's output and the program's are out of order: " ^ output) end
        fun lifecycle vm output =
          let val image=output ^ ".image"
          in need(String.isSubstring "saved closed state" (command "save-closed" [vm,output,library,image]),"save fixture");
             need(String.isSubstring "restored closed state" (command "restore-closed" [vm,"--restore",image]),"restore fixture") end
        fun staleImage vm output subject image =
          (need(String.isSubstring "PASS stale foreign image: saved" (command "save-stale" [vm,output,subject,image]),"stale image producer");
           need(String.isSubstring "PASS stale foreign image: restored" (command "restore-stale" [vm,"--restore",image]),"stale image consumer"))
        val disabled = directory ^ "/disabled-c"
        val () = ignore(command "compile-disabled-c" (compiler "CC" @ flags @ ["-Iruntime",
          "tests/runtime/foreign_disabled.c","runtime/foreign.c","-o",disabled]))
        val () = ignore(command "disabled-c" [disabled])
    in if not(RuneForeign.available()) then
         let val output=bytecode ^ "-disabled.rbc"
             val ()=compile "registers" "tests/ffi/disabled.sml" output
         in ignore(command "disabled-sml" ["bin/runevm",output]) end
       else if mode="windows32" orelse mode="windows64" then
         let val bits=if mode="windows32" then "32" else "64"
             val cc=compiler(if bits="32" then "WINCC32" else "WINCC")
             val dll=directory ^ "/subject" ^ bits ^ ".dll"
             val ()=ignore(command "compile-dll" (cc @ flags @ ["-shared","-Wl,--kill-at","tests/ffi/fixture.c","tests/ffi/variadic.c","tests/ffi/ownership.c","tests/ffi/callback-fixture.c","tests/ffi/namespace.c","-o",dll]))
             fun winpath path=String.translate (fn #"\r" => "" | #"\n" => "" | c => str c) (command "windows-path" ["wslpath","-w",fromRoot path])
             val subject=winpath dll
             fun one(target,vm)=
               let val output=bytecode ^ target ^ ".rbc"
                   val ()=compile target "tests/ffi/calls.sml" output
                   val bufferOutput=bytecode ^ target ^ "-memory.rbc"
                   val ()=compile target "tests/ffi/memory.sml" bufferOutput
                   val ownerOutput=bytecode ^ target ^ "-owner.rbc"
                   val ()=compile target "tests/ffi/owner.sml" ownerOutput
                   val callbackOutput=bytecode ^ target ^ "-callbacks.rbc"
                   val ()=compile target "tests/ffi/callbacks.sml" callbackOutput
                   val fiberOutput=bytecode ^ target ^ "-fibers.rbc"
                   val ()=compileFibers target fiberOutput
                   val escapeOutput=bytecode ^ target ^ "-escape.rbc"
                   val ()=compile target "tests/ffi/escape.sml" escapeOutput
                   val ()=escapes ("windows-escape-" ^ target) [vm,winpath escapeOutput,subject]
                   val stdioProgram=bytecode ^ target ^ "-stdio.rbc"
                   val ()=compile target "tests/ffi/stdio.sml" stdioProgram
                   val ()=stdio ("windows-stdio-" ^ target) [vm,winpath stdioProgram,subject]
                   val addressOutput=bytecode ^ target ^ "-address.rbc"
                   val ()=compile target "tests/ffi/address.mid" addressOutput
                   val nullOutput=bytecode ^ target ^ "-address-null.rbc"
                   val ()=compile target "tests/ffi/address-null.mid" nullOutput
                   val ()=nullPage ("windows-address-null-" ^ target) [vm,winpath nullOutput]
                   val staleOutput=bytecode ^ target ^ "-stale.rbc"
                   val ()=compile target "tests/ffi/stale-image.sml" staleOutput
                   val ()=staleImage vm (winpath staleOutput) subject (winpath(staleOutput ^ ".image"))
                   val factsOutput=bytecode ^ target ^ "-abi-facts.rbc"
                   val ()=compile target "tests/lang/basis.runeforeign_abi-facts.sml" factsOutput
                   val ()=need(String.isSubstring "PASS native C ABI facts"(command "windows-abi-facts"[vm,winpath factsOutput]),"Windows C ABI facts")
                   fun exercise options=
                     let val options=options @ ["--gc-stress","7","--gc-verify"]
                     in owner vm options (winpath ownerOutput) subject;
                        callbacks vm options (winpath callbackOutput) subject;
                        fibers (target="registers" andalso bits="64") vm options (winpath fiberOutput) subject;
                        calls vm options (winpath output) subject;
                        memory vm options (winpath bufferOutput) subject;
                        addresses vm options (winpath addressOutput) subject end
               in exercise [];
                  if target="registers" andalso bits="64" then
                    List.app exercise [["--jit=baseline","--jit-calls=1"],["--jit=opt","--jit-calls=1"]]
                  else () end
         in one("stack",if bits="32" then "bin/runevm-stack32.exe" else "bin/runevm-stack.exe");
            one("registers",if bits="32" then "bin/runevm32.exe" else "bin/runevm.exe") end
       else
         let val ()=ignore(command "compile-subject" (compiler "CC" @ flags @ ["-shared","-fPIC","tests/ffi/fixture.c","tests/ffi/variadic.c","tests/ffi/ownership.c","tests/ffi/callback-fixture.c","tests/ffi/namespace.c","-pthread","-o",library]))
             val ffiFlags=String.tokens Char.isSpace(command "runtime-pkg-config" ["pkg-config","--cflags","--libs","libffi"])
             val unit=directory ^ "/unit"
             val sanitize=if mode="asan" then ["-fsanitize=address,undefined","-fno-omit-frame-pointer"]
                          else if mode="tsan" then ["-fsanitize=thread","-fno-omit-frame-pointer","-g"] else []
             (* ThreadSanitizer is clang's (Makefile, vm-tsan); a program with a report exits with 66 *)
             val cc=if mode="tsan" then String.tokens Char.isSpace (env ("TSAN_CC","clang")) else compiler "CC"
             val ()=ignore(command "compile-runtime-unit" (cc @ flags @ sanitize @
               ["-DRUNE_FFI=1","-Iruntime","tests/runtime/foreign_test.c","runtime/foreign.c","runtime/sys/sys_posix.c","runtime/sys/threads_posix.c",
                "-Wl,--wrap=calloc","-Wl,--wrap=realloc","-o",unit,"-ldl","-lm"] @ ffiFlags))
             val ()=ignore(command "runtime-unit" [unit,library])
             val disposal=directory ^ "/disposal-unit"
             val ()=ignore(command "compile-disposal-unit" (cc @ flags @ sanitize @
               ["-DRUNE_FFI=1","-Iruntime","tests/runtime/foreign_dispose_test.c","runtime/foreign.c","runtime/sys/sys_posix.c","runtime/sys/threads_posix.c",
                "-Wl,--wrap=calloc","-Wl,--wrap=realloc","-o",disposal,"-ldl","-lm"] @ ffiFlags))
             val ()=ignore(command "disposal-unit" [disposal,library])
             val callbackUnit=directory ^ "/callback-unit"
             val ()=ignore(command "compile-callback-unit" (cc @ flags @ sanitize @
               ["-DRUNE_FFI=1","-Iruntime","tests/runtime/foreign_callback_test.c","runtime/foreign.c","runtime/sys/sys_posix.c","runtime/sys/threads_posix.c",
                "-Wl,--wrap=calloc","-pthread","-o",callbackUnit,"-ldl","-lm"] @ ffiFlags))
             val ()=ignore(command "callback-unit" [callbackUnit,library])
             val shutdownLibrary=directory ^ "/shutdown-provider.so"
             val ()=ignore(command "compile-shutdown-provider" (cc @ flags @ sanitize @
               ["-shared","-fPIC","tests/runtime/foreign_shutdown_fixture.c","-o",shutdownLibrary]))
             val shutdownUnit=directory ^ "/shutdown-unit"
             val ()=ignore(command "compile-shutdown-unit" (cc @ flags @ sanitize @
               ["-DRUNE_FFI=1","-Iruntime","tests/runtime/foreign_shutdown_test.c","runtime/foreign.c","runtime/sys/sys_posix.c","runtime/sys/threads_posix.c",
                "-pthread","-o",shutdownUnit,"-ldl","-lm"] @ ffiFlags))
             val ()=ignore(command "shutdown-unit" [shutdownUnit,shutdownLibrary])
             fun one(target,vm,options)=
               let val output=bytecode ^ target ^ ".rbc"
                   val ()=compile target "tests/ffi/calls.sml" output
                   val ()=calls vm (options @ ["--gc-stress","7","--gc-verify"]) output library
                   val bufferOutput=bytecode ^ target ^ "-memory.rbc"
                   val ()=compile target "tests/ffi/memory.sml" bufferOutput
                   val ()=memory vm (options @ ["--gc-stress","7","--gc-verify"]) bufferOutput library
                   val ownerOutput=bytecode ^ target ^ "-owner.rbc"
                   val ()=compile target "tests/ffi/owner.sml" ownerOutput
                   val ()=owner vm (options @ ["--gc-stress","7","--gc-verify"]) ownerOutput library
                   val callbackOutput=bytecode ^ target ^ "-callbacks.rbc"
                   val ()=compile target "tests/ffi/callbacks.sml" callbackOutput
                   val ()=callbacks vm (options @ ["--gc-stress","7","--gc-verify"]) callbackOutput library
                   val fiberOutput=bytecode ^ target ^ "-fibers.rbc"
                   val ()=compileFibers target fiberOutput
                   val ()=List.app(fn stress=>fibers (target="registers") vm (options @ stress @ ["--gc-verify"]) fiberOutput library)
                     [["--gc-stress","7"],["--gc","low-pause","--gc-stress","3","--gc-stress-cycles"]]
                   val escapeOutput=bytecode ^ target ^ "-escape.rbc"
                   val ()=compile target "tests/ffi/escape.sml" escapeOutput
                   val ()=escapes ("escape-" ^ target) ([vm] @ options @ [escapeOutput,library])
                   val stdioProgram=bytecode ^ target ^ "-stdio.rbc"
                   val ()=compile target "tests/ffi/stdio.sml" stdioProgram
                   val ()=stdio ("stdio-" ^ target) ([vm] @ options @ [stdioProgram,library])
                   val addressOutput=bytecode ^ target ^ "-address.rbc"
                   val ()=compile target "tests/ffi/address.mid" addressOutput
                   val ()=addresses vm (options @ ["--gc-stress","7","--gc-verify"]) addressOutput library
                   val nullOutput=bytecode ^ target ^ "-address-null.rbc"
                   val ()=compile target "tests/ffi/address-null.mid" nullOutput
                   val ()=nullPage ("address-null-" ^ target) ([vm] @ options @ [nullOutput])
                   val life=bytecode ^ target ^ "-life.rbc"
               in if mode="asan" orelse mode="tsan" then () else
                    (compile target "tests/ffi/lifecycle.sml" life;lifecycle vm life;
                     compile target "tests/ffi/stale-image.sml" (bytecode ^ target ^ "-stale.rbc");
                     staleImage vm (bytecode ^ target ^ "-stale.rbc") library (bytecode ^ target ^ "-stale.image");
                     compile target "tests/ffi/shutdown-exit.sml" (bytecode ^ target ^ "-shutdown.rbc");
                     ignore(command ("shutdown-exit-" ^ target) [vm,bytecode ^ target ^ "-shutdown.rbc",shutdownLibrary])) end
         in if mode="tsan" then
              (one("registers","bin/runevm-tsan",["--jit=off"]);one("registers","bin/runevm-tsan",["--jit=all","--jit-tier=2"]))
            else if mode="asan" then
              (one("stack","bin/runevm-stack-asan",[]);one("registers","bin/runevm-asan",["--jit=all","--jit-tier=2"]))
            else (one("stack","bin/runevm-stack",[]);
                  one("registers","bin/runevm",[]);
                  List.app(fn options=>calls "bin/runevm" (options @ ["--gc-stress","7","--gc-verify"])
                    (bytecode ^ "registers.rbc") library) [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  List.app(fn options=>memory "bin/runevm" (options @ ["--gc-stress","7","--gc-verify"])
                    (bytecode ^ "registers-memory.rbc") library) [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  let val text=bytecode ^ "-text.rbc"
                      val ()=compile "registers" "tests/ffi/text.sml" text
                      fun counted n=
                        let val (status,_,errors,_)=execute ("text-" ^ Int.toString n) ["bin/runevm","--count",text,Int.toString n]
                            val (_,after)=Substring.position "count: " (Substring.full errors)
                        in case (status,Int.scan StringCvt.DEC Substring.getc(Substring.triml 7 after)) of
                            (0,SOME(count,_))=>count | _=>raise Failed("no count of a foreign text: " ^ errors) end
                  in need(counted 65536-counted 1024<65536-1024,"a foreign text costs an instruction a byte and more") end;
                  List.app(fn options=>owner "bin/runevm" (options @ ["--gc-stress","7","--gc-verify"])
                    (bytecode ^ "registers-owner.rbc") library) [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  List.app(fn options=>callbacks "bin/runevm" (options @ ["--gc-stress","7","--gc-verify"])
                    (bytecode ^ "registers-callbacks.rbc") library) [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  List.app(fn options=>fibers true "bin/runevm" (options @ ["--gc-stress","7","--gc-verify"])
                    (bytecode ^ "registers-fibers.rbc") library) [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  List.app(fn options=>escapes "escape-jit" (["bin/runevm"] @ options @ [bytecode ^ "registers-escape.rbc",library]))
                    [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  stdio "stdio-jit" ["bin/runevm","--jit=all","--jit-tier=2",bytecode ^ "registers-stdio.rbc",library];
                  List.app(fn options=>addresses "bin/runevm" (options @ ["--gc-stress","7","--gc-verify"])
                    (bytecode ^ "registers-address.rbc") library) [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  List.app(fn options=>nullPage "address-null-jit" (["bin/runevm"] @ options @ [bytecode ^ "registers-address-null.rbc"]))
                    [["--jit=all"],["--jit=all","--jit-tier=2"]];
                  ignore(command "shutdown-exit-jit" ["bin/runevm","--jit=all","--jit-tier=2",bytecode ^ "registers-shutdown.rbc",shutdownLibrary]);
                  if not (exists (fromRoot "build/librunevm.a")) then ()   (* native code is for Linux on x86-64 *)
                  else (
                  native "address" "tests/ffi/address.mid" (bytecode ^ "-native-address");
                  need(String.isSubstring "PASS raw addresses:" (command "native-address" (nativeRun (bytecode ^ "-native-address") [library])),"native raw address fixture");
                  native "address-null" "tests/ffi/address-null.mid" (bytecode ^ "-native-address-null");
                  nullPage "native-address-null" [bytecode ^ "-native-address-null"];
                  native "shutdown" "tests/ffi/shutdown-exit.sml" (bytecode ^ "-native-shutdown");
                  ignore(command "native-shutdown" [bytecode ^ "-native-shutdown",shutdownLibrary]);
                  native "stale" "tests/ffi/stale-image.sml" (bytecode ^ "-native-stale");
                  (* native code writes no image: the VM's, carried on by the executable of its program *)
                  need(String.isSubstring "PASS stale foreign image: restored" (command "native-stale"
                    ["env","RUNEVM_OPTIONS=--restore " ^ bytecode ^ "registers-stale.image",bytecode ^ "-native-stale"]),"native stale image consumer");
                  native "escape" "tests/ffi/escape.sml" (bytecode ^ "-native-escape");
                  escapes "native-escape" [bytecode ^ "-native-escape",library];
                  native "stdio" "tests/ffi/stdio.sml" (bytecode ^ "-native-stdio");
                  stdio "native-stdio" [bytecode ^ "-native-stdio",library];
                  native "callbacks" "tests/ffi/callbacks.sml" (bytecode ^ "-native-callbacks");
                  need(String.isSubstring "PASS foreign callbacks:" (command "native-callbacks" (nativeRun (bytecode ^ "-native-callbacks") [library])),"native callback fixture");
                  native "fibers" "tests/ffi/callback-fibers.sml" (bytecode ^ "-native-fibers");
                  need(String.isSubstring "PASS fibers in callbacks: many" (command "native-fibers" (nativeFibersRun (bytecode ^ "-native-fibers") [library])),"native fibers in callbacks fixture");
                  native "blocking" "tests/ffi/blocking.sml" (bytecode ^ "-native-blocking");
                  need(String.isSubstring "PASS blocking calls: many" (command "native-blocking" (nativeFibersRun (bytecode ^ "-native-blocking") [library])),"native blocking calls fixture");
                  native "calls" "tests/ffi/calls.sml" (bytecode ^ "-native");
                  need(String.isSubstring "PASS foreign calls:" (command "native-calls" (nativeRun (bytecode ^ "-native") [library])),"native fixture");
                  native "memory" "tests/ffi/memory.sml" (bytecode ^ "-native-memory");
                  need(String.isSubstring "PASS native memory marshalling:" (command "native-memory" (nativeRun (bytecode ^ "-native-memory") [library])),"native memory fixture");
                  native "owner" "tests/ffi/owner.sml" (bytecode ^ "-native-owner");
                  need(String.isSubstring "PASS explicit native owners:" (command "native-owner" (nativeRun (bytecode ^ "-native-owner") [library])),"native owner fixture")))
         end
    end
  fun main ["sources"] = (source (fromRoot "ffi/sdl/upstream") (json "ffi/sdl/source.json"); inventories ())
    | main ["contracts"] = contracts ()
    | main ["native"] = native false
    | main ["libffi"] = native true
    | main ["windows", bits] = (need (bits = "32" orelse bits = "64", "expected 32 or 64"); windows bits)
    | main ["runtime",mode] = runtime mode
    | main ["sdk"] = source (env ("RUNEFFI_WINDOWS_SDK", "")) (json "ffi/win32/source.json")
    | main _ = raise Failed "expected sources, contracts, native, libffi, windows 32|64, or sdk"
end
val () = FfiChecks.main (CommandLine.arguments ()) handle e =>
  (TextIO.output (TextIO.stdErr, "FAIL ffi: " ^ (case e of FfiChecks.Failed s => s | _ => General.exnMessage e) ^ "\n");
   OS.Process.exit OS.Process.failure)
