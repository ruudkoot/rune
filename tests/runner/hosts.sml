(* The native SML hosts used by the library suites and the matrix. Commands
   are arguments, never shell text. Each build has its own directory;
   MLKit caches beside its sources, so its builds copy them there first
   (build). Every child has a memory limit and a process group. *)
structure Hosts =
struct
  open Sh

  type host = {name : string, program : string, library : string}
  type result = {built : bool, status : int, output : string, messages : string,
                 again : (string * string) list -> int * string}
  val names = ["mlton", "smlnj-legacy", "smlnj32", "smlnj-dev", "polyml", "mlkit"]
  val home = env ("RUNE_HOSTS", env ("HOME", "") ^ "/.local/rune-hosts")
  val settings =
    [("mlton", "MLTON", "mlton/bin/mlton"),
     ("smlnj-legacy", "SMLNJ", "smlnj-legacy/bin/sml"),
     ("smlnj32", "SMLNJ32", "smlnj32/bin/sml"),
     ("smlnj-dev", "SMLNJ_DEV", "smlnj-dev/bin/sml"),
     ("polyml", "POLY", "polyml/bin/poly"),
     ("mlkit", "MLKIT", "mlkit/bin/mlkit")]
  fun get name =
    case List.find (fn (n, _, _) => n = name) settings of
      SOME (_, variable, path) =>
        {name = name, program = fromRoot (env (variable, home ^ "/" ^ path)),
         library = fromRoot (env ("MLKIT_LIB", home ^ "/mlkit/lib/mlkit"))} : host
    | NONE => raise Fail ("unknown host: " ^ name)

  (* the arguments that make a host say its version, on its first line
     (MatrixModel.version reads the number from it) *)
  fun versionArgs name =
    if name = "mlton" then [] else if name = "polyml" then ["-v"] else if name = "mlkit" then ["--version"] else ["@SMLversion"]
  (* what a host says its version is, the first line, in a directory of a
     test's; "" where it says nothing *)
  fun versionLine ({name, program, ...} : host) dir =
    let
      val () = mkdirs dir
      val out = dir ^ "/version.out"
      val _ = exec {cmd = program :: versionArgs name, dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 30}
    in case String.fields (fn c => c = #"\n") (read out) of l :: _ => l | [] => "" end

  val capabilities = List.map
    (fn n => {name = "host:" ^ n, probe = "test -x " ^ quote (#program (get n)), hint = "run: make hosts HOSTS=" ^ n}) names

  val trim = Sh.trim
  type source = {path : string, host : bool, provides : string list, requires : string list}
  (* A library's index, as the compiler derives it from the library's build
     file and prints it (rune --basis-index; LibraryIndex), a line a file:
     its path, whether the other SML systems have it, what it provides and
     what it requires *)
  fun manifest library =
    let
      val dir = "lib/" ^ library
      fun one l =
        if String.isPrefix "#" l orelse trim l = "" then NONE
        else case List.map trim (String.fields (fn c => c = #"|") l) of
          f :: _ :: h :: p :: r :: _ =>
            SOME {path = dir ^ "/" ^ f, host = h = "yes" orelse h = "only", provides = String.tokens Char.isSpace p,
                  requires = String.tokens Char.isSpace r}
        | _ => raise Fail ("the index of " ^ dir ^ ": malformed line: " ^ l)
      val out = run ^ "/index/" ^ String.translate (fn #"/" => "-" | c => String.str c) library ^ "."
                ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val () = mkdirs (OS.Path.dir out)
      val status = exec {cmd = [fromRoot "bin/rune", "--no-warnings", "--basis-index", fromRoot dir], dir = NONE, stdin = "",
                         stdout = out, stderr = out ^ ".err", timeout = 0}
      val () = if status = 0 then () else raise Fail ("the index of " ^ dir ^ ": " ^ read (out ^ ".err"))
    in List.mapPartial one (lines (read out)) end
  fun portable library = List.map #path (List.filter #host (manifest library))
  (* The FFI model's libraries on the hosts, each after the libraries its
     library.build requires (json: collections, unicode and pretty;
     language/c: collections). The hosts have no library.build, so every
     source list of the model names them in this order *)
  val ffiModel = ["collections", "unicode", "pretty", "binary", "source", "io", "json", "language/c", "ffi/model"]

  fun cleanEnv changes e =
    List.foldl (fn ((k, v), e) => setEnv (k, v) e) (unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e) changes

  (* Build, run, and (for laws) run again with changed property settings.
     A session's exit status is checked apart from its diagnostics: SML/NJ
     can report a static error and exit successfully. *)
  fun build {host = {name = host, program, library} : host, name, sources, dir, runDir, timeout, memory} =
    let
      val () = mkdirs dir
      val dir = OS.FileSys.fullPath dir
      fun f ext = dir ^ "/" ^ name ^ ext
      val sources = List.map fromRoot sources
      (* Poly/ML reserves more virtual space than its heap: a 2 GiB
         address-space cap prevents even an empty session from starting.
         Bound its heap explicitly and leave room for that reservation. *)
      val addressMB = if host = "polyml" then Int.max (4096, memory * 2) else memory
      val limits = {addressSpace = SOME (addressMB * 1024 * 1024), cpuTime = NONE, fileSize = SOME (64 * 1024 * 1024), core = SOME 0}
      val serial = ref 0
      fun execute at (args, stdin, changes, log) =
        let val status = execLimited limits (cleanEnv changes)
              {cmd = args, dir = SOME at, stdin = stdin, stdout = log, stderr = log, timeout = timeout}
        in (status, read log) end
      fun run args stdin changes =
        (serial := !serial + 1;
         execute runDir (args, stdin, changes, f (".run-" ^ Int.toString (!serial))))
      fun session () =
        if host = "polyml" then
          let val () = write (f ".use", String.concat (List.map (fn p => "use \"" ^ String.toString p ^ "\";\n") sources)
                                      ^ "OS.Process.exit OS.Process.success;\n")
          in fn changes => run [program, "-q", "--maxheap", Int.toString memory] (f ".use") changes end
        else
          let val exit = dir ^ "/exit.sml"
              val () = write (exit, "val () = OS.Process.exit OS.Process.success\n")
          in fn changes => run ([program] @ sources @ [exit]) "" changes end
    in
      if host = "mlton" orelse host = "mlkit" then
        let
          (* MLKit writes beside its inputs. Each library subject owns an
             immutable input view, separate from native compiler/tool
             builds and from other subjects' elaboration contexts. *)
          val sources = if host<>"mlkit" then sources else
            let val inputs=dir ^ "/inputs"
                val ()=(rmTree inputs;mkdirs inputs)
            in List.map (fn (i,source) =>
                 let val target=inputs ^ "/" ^ Int.toString i ^ "-" ^ OS.Path.file source
                     val input=BinIO.openIn source
                     val text=(Byte.bytesToString (BinIO.inputAll input) before BinIO.closeIn input)
                       handle e => (BinIO.closeIn input handle _ => ();raise e)
                 in write (target,text);target end)
                 (ListPair.zip (List.tabulate (length sources,fn i => i),sources)) end
          val () = write (f ".mlb", "$(SML_LIB)/basis/basis.mlb\n" ^ String.concat (List.map (fn p => "\"" ^ String.toString p ^ "\"\n") sources))
          val changes = if host = "mlkit" then [("SML_LIB", library)] else []
          val (code, msgs) = execute dir ([program, if host = "mlton" then "-output" else "-o", name, name ^ ".mlb"], "", changes, f ".err")
          fun again changes = run [f ""] "" changes
          val (status, output) = if code = 0 then again [] else (code, "")
        in {built = code = 0, status = status, output = output, messages = msgs, again = again} end
      else
        let
          val again = session ()
          val (status, output) = again []
          val built =
            if host = "polyml" then
              not (List.exists (fn s => String.isSubstring s output) ["Error-", "Exception-", "Static Errors", ": error:"])
            else
              not (List.exists (fn l => String.isPrefix "Error:" l
                                        orelse String.isSubstring " Error:" l
                                        orelse String.isSubstring "uncaught exception" l)
                               (String.fields (fn c => c = #"\n") output))
        in {built = built, status = status, output = output, messages = output, again = again} end
    end

  (* Session chatter removed exactly as run-hosts.sh removed it. *)
  fun libraryOutput host text =
    let
      val prefixes =
        if String.isPrefix "smlnj" host then
          ["[", "Standard ML", "val ", "- ", "structure ", "signature ", "type ", "datatype ", "exception ", "fun "]
        else if host = "polyml" then ["val ", "structure ", "signature ", "type ", "datatype ", "exception ", "fun ", "> "]
        else []
      val raw = if text = "" then [] else String.fields (fn c => c = #"\n") text
      val raw = if String.isSuffix "\n" text then List.take (raw, length raw - 1) else raw
    in String.concat (List.map (fn l => l ^ "\n")
         (List.filter (fn l => not (List.exists (fn p => String.isPrefix p l) prefixes)) raw)) end
end
