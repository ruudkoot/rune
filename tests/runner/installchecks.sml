(* Staged installation is a subject under test. No command here changes the
   user's installation: every prefix is below this run's private stage. *)
structure InstallChecks =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun entriesStrict directory =
    let val stream = OS.FileSys.openDir directory
        fun loop names = case OS.FileSys.readDir stream of NONE => sort names | SOME name => loop (name :: names)
    in (loop [] before OS.FileSys.closeDir stream) handle e => (OS.FileSys.closeDir stream; raise e) end
  fun files directory = List.concat (List.map (fn name =>
       let val path = directory ^ "/" ^ name
       in if isDir path andalso not (OS.FileSys.isLink path) then files path else [path] end)
         (if exists directory then entriesStrict directory else []))
  fun ignoredDir name = String.isPrefix "." name orelse name = "MLB" orelse name = "__pycache__" orelse name = "node_modules"
  fun sourceFiles directory = List.concat (List.map (fn name =>
       if ignoredDir name then [] else
         let val path = directory ^ "/" ^ name
         in if isDir path andalso not (OS.FileSys.isLink path) then sourceFiles path else [path] end)
         (if exists directory then entriesStrict directory else []))
  fun openTree path =
    if not (exists path) then () else if isDir path andalso not (OS.FileSys.isLink path) then
      (Posix.FileSys.chmod (path, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr]);
       List.app (fn name => openTree (path ^ "/" ^ name)) (entries path)) else ()
  fun execute dir label working input args =
    let val output = dir ^ "/" ^ label ^ ".out"
        val errors = dir ^ "/" ^ label ^ ".err"
        val status = Children.exec {addressSpace = NONE, cpuTime = SOME 1800,
                                    fileSize = SOME (1024 * 1024 * 1024), core = SOME 0}
           (unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"])
           {cmd = args, dir = SOME working, stdin = input, stdout = output, stderr = errors, timeout = 1800}
    in {status = status, output = read output, errors = read errors} : Scenarios.result end
  fun installed name () =
    let val dir = run ^ "/install-checks/" ^ name
        val () = openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val stage = dir ^ "/stage"
        val prefix = stage ^ "/opt/rune"
        val bin = prefix ^ "/bin"
        val lib = prefix ^ "/lib/rune"
        val work = dir ^ "/work"
        val () = mkdirs work
        val () = write (work ^ "/hello.sml", "val () = print \"hello\\n\"\n")
        val () = write (work ^ "/property.sml", "val _ = Int8Arb.arb\nval () = print \"property\\n\"\n")
        val host = if name = "rbc" then [] else ["--host", name]
        fun install uninstall = execute dir (if uninstall then "uninstall" else "install") root ""
             (["sh", "scripts/install.sh", "--destdir", stage, "--prefix", "/opt/rune"] @ host @ (if uninstall then ["--uninstall"] else []))
        val () = Scenarios.success (install false)
        (* each library of the tree, by its library.build: every build file
           and source under it, and its README, installed as they are; and
           the Basis Library among them, which install.sh never does without *)
        val builds = List.filter (fn path => OS.Path.file path = "library.build") (sourceFiles (fromRoot "lib"))
        val () = need (List.exists (fn path => path = fromRoot "lib/basis/library.build") builds, "the tree has no Basis Library build")
        fun library path =
          let val library = String.extract (OS.Path.dir path, size (fromRoot "lib") + 1, NONE)
              val source = fromRoot ("lib/" ^ library)
              val names = List.mapPartial (fn file => if String.isSuffix ".sml" file orelse String.isSuffix ".build" file
                                                      then SOME (String.extract (file, size source + 1, NONE)) else NONE)
                                          (sourceFiles source)
              val names = names @ (if exists (source ^ "/README.md") then ["README.md"] else [])
          in List.app (fn name => need (same (source ^ "/" ^ name, lib ^ "/" ^ library ^ "/" ^ name),
                                    "installed library differs: " ^ library ^ "/" ^ name)) names end
        val () = List.app library builds
        val () = need (not (List.exists (fn path =>
          String.isSubstring "/.cm/" path orelse String.isSubstring "/.rune/" path orelse String.isSubstring "/.rhc/" path
          orelse String.isSubstring "/.rprolog/" path orelse String.isSubstring "/.rscheme/" path
          orelse String.isSubstring "/.rlisp/" path
          orelse String.isSubstring "/MLB/" path orelse String.isSubstring "/__pycache__/" path) (files (prefix ^ "/lib"))),
          "installed libraries contain build or cache artifacts")
        val versionLine = valOf (List.find (String.isPrefix "#define RUNE_VERSION ") (lines (read (fromRoot "runtime/version.h"))))
        val version = List.nth (String.fields (fn c => c = #"\"") versionLine, 1)
        val () = List.app (fn name => need (String.isSubstring ("\"" ^ name ^ " " ^ version ^ "\"")
                      (firstLine (prefix ^ "/share/man/man1/" ^ name ^ ".1")), "installed manual has no matching version: " ^ name))
                      ["rune", "runevm", "runedoc"]
        val () = List.app (fn name => let val text = read (bin ^ "/" ^ name)
                 in if String.isPrefix "#!" text then need (not (String.isSubstring root text), "installed wrapper names source tree: " ^ name) else () end)
                       (entries bin)
        fun command label input args = execute dir label work input args
        fun compile label flags source target =
          let val () = rmTree (work ^ "/" ^ target)
              val result = command label "" ([bin ^ "/rune"] @ flags @ [source, "-o", target])
          in Scenarios.success result; Scenarios.bytecode (work ^ "/" ^ target) end
        val () = compile "compile-register" [] "hello.sml" "hello.rbc"
        val () = Scenarios.output (command "rune" "" [bin ^ "/runevm", "hello.rbc"]) "hello\n"
        val () = compile "compile-units" ["--units"] "hello.sml" "units.rbc"
        val () = Scenarios.output (command "units" "" [bin ^ "/runevm", "units.rbc"]) "hello\n"
        val () = compile "compile-stack" ["--target=stack"] "hello.sml" "stack.rbc"
        val () = Scenarios.output (command "stack" "" [bin ^ "/runevm-stack", "stack.rbc"]) "hello\n"
        val () = compile "compile-library" ["--library", "test/property/basis", "--library", "test/property"] "property.sml" "property.rbc"
        val () = Scenarios.output (command "library" "" [bin ^ "/runevm", "property.rbc"]) "property\n"
        (* an executable by the compiler alone, from the runtime installed
           with it, where one is built (make native-runtime: Linux on x86-64):
           a path with no C compiler, assembler or linker on it *)
        val () =
          if not (exists (fromRoot "build/librunevm.a")) then ()
          else
            let
              val tools = work ^ "/tools"
              val () = mkdirs tools
              val () = List.app (fn t => case List.find (fn d => exists (d ^ "/" ^ t)) ["/bin", "/usr/bin"] of
                                           SOME d => Posix.FileSys.symlink {old = d ^ "/" ^ t, new = tools ^ "/" ^ t}
                                         | NONE => ()) ["sh", "dirname"]
              fun alone label args = command label "" (["env", "PATH=" ^ tools] @ args)
            in
              Scenarios.success (alone "compile-executable" [bin ^ "/rune", "--native", "hello.sml", "-o", "hello-executable"]);
              Scenarios.output (alone "executable" [work ^ "/hello-executable"]) "hello\n"
            end
        (* json is written on collections, unicode, pretty, source and io: as `make docs`, name where their pages are *)
        val () = Scenarios.success (command "runedoc" "" ([bin ^ "/runedoc", "--library", "json"]
                   @ List.concat (List.map (fn l => ["--library-docs", l, "../" ^ l]) ["collections", "unicode", "pretty", "source", "io"])
                   @ ["--out", "doc"]))
        val () = Scenarios.bytecode (work ^ "/doc/README.md")
        val input = work ^ "/repl.input"
        val () = write (input, "val x = 1 + 41;\n")
        fun repl label args =
          let val result = command label input args
              val () = Scenarios.success result
              val values = List.filter (String.isSubstring "val x") (lines (#output result))
          in need (values = ["- val x = 42 : int"], "installed REPL output differs: " ^ label) end
        val () = repl "repl" [bin ^ "/rune-repl"]
        val () = repl "rune-i" [bin ^ "/rune", "-i"]
        val dap = "{\"seq\":1,\"type\":\"request\",\"command\":\"initialize\",\"arguments\":{\"adapterID\":\"rune\"}}"
        val input = work ^ "/dap.input"
        val () = write (input, "Content-Length: " ^ Int.toString (size dap) ^ "\r\n\r\n" ^ dap)
        val response = command "dap" input [bin ^ "/rune-repl", "--dap"]
        val () = Scenarios.success response
        val () = need (String.isSubstring "\"success\":true" (#output response), "installed debug adapter did not initialize")
        val () = Scenarios.success (command "kernel" "" [bin ^ "/rune-kernel", "--install", "--prefix", work ^ "/jupyter"])
        val spec = work ^ "/jupyter/share/jupyter/kernels/rune/kernel.json"
        val () = need (exists spec, "installed kernel did not write its specification")
        fun paths (Json.String path) = if String.isPrefix "/" path then [path] else []
          | paths (Json.Array values) = List.concat (List.map paths values)
          | paths (Json.Object fields) = List.concat (List.map (paths o #2) fields)
          | paths _ = []
        val locations = paths (Json.decode (read spec))
        val () = need (length locations = 4, "kernel specification must name four installed resources")
        val () = List.app (fn path => need (String.isPrefix (stage ^ "/") (OS.Path.mkCanonical path) andalso exists path,
                                    "kernel names a missing or external resource: " ^ path)) locations
        val () = need (exists (bin ^ "/rscheme") andalso exists (prefix ^ "/lib/rscheme/rscheme.rbc")
                       andalso isDir (prefix ^ "/lib/rscheme/rscheme.layer"),
                       "installed rscheme launcher, bytecode, or snapshot layer is missing")
        val () = Scenarios.output (command "rscheme-r7rs" ""
                   [bin ^ "/rscheme", "--language=r7rs-small", "--no-store", "-e", "(import (scheme base)) (+ 20 22)"]) "42\n"
        val () = Scenarios.output (command "rscheme-r6rs" ""
                   [bin ^ "/rscheme", "--language=r6rs", "--no-store", "-e", "#!r6rs (import (rnrs base) (rnrs io simple)) (write (+ 40 2)) (newline)"]) "42\n"
        val () = Scenarios.output (command "rscheme-srfi" ""
                   [bin ^ "/rscheme", "--language=r7rs-small", "--ext=srfi", "--no-store", "-e", "(import (scheme base) (srfi 1)) (fold + 0 (iota 5))"]) "10\n"
        val () = write (work ^ "/hello.scm", "(import (scheme base) (scheme write))\n(write (+ 20 22))\n(newline)\n")
        val scmCompiled = command "rscheme-compile" ""
          [bin ^ "/rscheme", "--language=r7rs-small", "--show-units", "--store", dir ^ "/rscheme-store", "hello.scm", "-o", "hello-scm.rbc"]
        val () = Scenarios.success scmCompiled
        val () = Scenarios.bytecode (work ^ "/hello-scm.rbc")
        val () = need (String.isSubstring "cached" (#errors scmCompiled) orelse String.isSubstring "cached" (#output scmCompiled),
                       "installed rscheme did not take R7RS library units from rscheme.layer")
        val () = Scenarios.output (command "rscheme-run" "" [bin ^ "/runevm", "hello-scm.rbc"]) "42\n"
        val () = need (exists (bin ^ "/rlisp") andalso exists (prefix ^ "/lib/rlisp/rlisp.rbc")
                       andalso isDir (prefix ^ "/lib/rlisp/rlisp.support.layer")
                       andalso isDir (prefix ^ "/lib/rlisp/rlisp.eval.layer")
                       andalso isDir (prefix ^ "/lib/rlisp/rlisp.stdlib.layer")
                       andalso isDir (prefix ^ "/lib/rlisp/rlisp.layer"),
                       "installed rlisp launcher, bytecode, or layers are missing")
        val () = Scenarios.output (command "rlisp-eval" "" [bin ^ "/rlisp", "--no-store", "-e", "(+ 20 22)"]) "42\n"
        val () = Scenarios.output (command "rlisp-ext" ""
          [bin ^ "/rlisp", "--ext=mop", "--no-store", "-e", "(class-name (find-class 'standard-class))"]) "STANDARD-CLASS\n"
        val () = write (work ^ "/hello-cl.lisp", "(format t \"~D~%\" (+ 20 22))\n")
        val () = Scenarios.success (command "rlisp-compile" ""
          [bin ^ "/rlisp", "--show-units", "--store", dir ^ "/rlisp-own-store", "hello-cl.lisp", "-o", "hello-cl.rbc"])
        val () = Scenarios.bytecode (work ^ "/hello-cl.rbc")
        val () = Scenarios.output (command "rlisp-run" "" [bin ^ "/runevm", "hello-cl.rbc"]) "42\n"
        val () = Scenarios.success (install true)
        val () = need (null (files stage), "uninstall left staged files")
    in say ("PASS install/" ^ name ^ "\n") end

  (* An install from a tree whose build tool is of before a change of the
     primitives: bin/rune-build.rbc with another fingerprint of the instruction
     set (docs/bytecode.md). The script and package-runtime each say what to
     build, and write nothing where the install was to go. The tree is one of
     links to this one, with a bin/ of its own. *)
  fun stale () =
    let val dir = run ^ "/install-checks/stale"
        val () = openTree dir
        val () = rmTree dir
        val tree = dir ^ "/tree"
        fun link name = Posix.FileSys.symlink {old = fromRoot name, new = tree ^ "/" ^ name}
        val () = List.app (fn d => mkdirs (tree ^ "/" ^ d)) ["bin", "scripts", "tests/out"]
        val () = List.app link ["Makefile", "build", "ffi", "lib", "runtime", "share", "src", "tools", "scripts/install.sh",
                                "bin/rune.rbc", "bin/runevm", "bin/runevm-stack"]
        val tool = read (fromRoot "bin/rune-build.rbc")
        val () = write (tree ^ "/bin/rune-build.rbc",
                        CharVector.mapi (fn (i, c) => if i = 8 then chr (255 - ord c) else c) tool)
        fun refused label args =
          let val result = execute dir label root "" args
              val told = #errors result ^ #output result
          in need (#status result <> 0, label ^ ": a build tool of another instruction set was taken");
             List.app (fn text => need (String.isSubstring text told, label ^ ": no `" ^ text ^ "` in: " ^ told))
               ["bin/rune-build.rbc does not run on", "bytecode of another instruction set", "make bin/rune-build.rbc"];
             need (not (exists (dir ^ "/stage")), label ^ ": something was written") end
        val () = refused "install" ["sh", tree ^ "/scripts/install.sh", "--destdir", dir ^ "/stage", "--prefix", "/opt/rune"]
        val () = refused "package-runtime"
          ["env", "RUNE_BUILD_ROOT=" ^ tree, fromRoot "bin/runevm", fromRoot "bin/rune-build.rbc",
           "package-runtime", "--out", dir ^ "/stage/rebuild"]
    in say "PASS install/stale\n" end
end
