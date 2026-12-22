(* The native suites' assertions, with one command per independently rerunnable
   case. This module does not discover or schedule tests: Native owns the tree. *)
structure NativeChecks =
struct
  open Sh
  exception Check of string
  fun require (ok, message) = if ok then () else raise Check message
  val base = if env ("RUNE_TEST_RUN", "") = "" then root ^ "/tests/out/native" else run ^ "/native"
  val opt = env ("RUNEOPT", "bin/runeopt")
  (* Rune's build of runeopt, as every native test's (D6 of
     docs/plans/testing/testing-time.md): its output is MLton's build's byte
     for byte, which the host suite cross compares *)
  fun nativeOpt () = opt
  val rune = env ("RUNE_TEST_STACK_COMPILER", "bin/rune-stack")
  val vm = env ("RUNE_TEST_STACK_VM", "bin/runevm-stack")
  fun safe s = String.translate (fn #"/" => "_" | c => str c) s
  fun directory name = let val dir = base ^ "/" ^ safe name in mkdirs dir; dir end
  (* The compiler's generated assembly exceeds 64 MiB. Keep the temporary
     file bound separate from the supervisor's small diagnostic output. *)
  val limits = {addressSpace = NONE, cpuTime = SOME 600, fileSize = SOME (1024 * 1024 * 1024), core = SOME 0}
  fun execute envf dir name command input =
    Children.exec limits (envf o unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE", "DEBUGINFOD_URLS"])
      {cmd = command, dir = SOME root, stdin = input, stdout = dir ^ "/" ^ name ^ ".out",
       stderr = dir ^ "/" ^ name ^ ".err", timeout = 600}
  fun call dir name command = execute (fn e => e) dir name command ""
  fun sameFiles (label, a, b) = require (same (a, b), label ^ ": " ^ difference (a, b))
  val zero = BytecodeFixture.u32 0
  val one = BytecodeFixture.u32 1
  val two = BytecodeFixture.u32 2
  val huge = BytecodeFixture.le 4 4294967295
  val nodebug = String.concat (List.tabulate (6, fn _ => zero))
  fun bytes ns = String.implode (List.map Char.chr ns)
  fun single code = BytecodeFixture.header "runtime/stack/opcodes.def" ^ zero ^ zero ^ one
                    ^ zero ^ one ^ BytecodeFixture.text "f" ^ BytecodeFixture.u32 (size code) ^ code ^ nodebug
  fun refusals () =
    let val header = BytecodeFixture.header "runtime/stack/opcodes.def"
    in
      [("empty", "not a Rune bytecode file", ""),
       ("version1", "unsupported bytecode version", "RUNE" ^ one),
       ("string", "bad string constant", header ^ one ^ bytes [3, 240, 255, 255, 255]),
       ("name", "bad function name", header ^ zero ^ zero ^ one ^ zero ^ one ^ huge),
       ("code", "truncated code", header ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ huge),
       ("opcode", "invalid opcode 200 at 0", header ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ one ^ bytes [200] ^ nodebug),
       ("local", "bad operand for LOCAL at 0", header ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ BytecodeFixture.u32 5
                   ^ bytes [5] ^ one ^ nodebug),
       ("linepc", "line table out of range", header ^ zero ^ zero ^ one ^ zero ^ one ^ zero ^ one ^ bytes [0]
                    ^ one ^ BytecodeFixture.text "a" ^ one ^ BytecodeFixture.u32 5 ^ bytes [9, 0, 2, 2, 0]),
       ("runs-off", "the code runs off the end of f", single (bytes [8])),
       ("underflow", "the stack underflows at 0 in f", single (bytes [11, 21])),
       ("join", "the stack or the handlers differ on the paths into 11", single (bytes [4] ^ one ^ bytes [23]
                    ^ BytecodeFixture.u32 11 ^ bytes [3, 3, 21])),
       ("handler-ret", "a handler of the function is still installed at 6 in f", single (bytes [25]
                    ^ BytecodeFixture.u32 7 ^ bytes [3, 21, 21])),
       ("pophandler", "POPHANDLER without a handler of the function at 0 in f", single (bytes [26, 3, 21])),
       ("arity", "ARITY not after a CLOSURE (at 1)", single (bytes [3, 45] ^ BytecodeFixture.le 4 2 ^ bytes [21])),
       ("immediate", "an operand at 0 is out of range", single (bytes [2] ^ BytecodeFixture.le 4 1073741824 ^ bytes [21])),
       ("leave", "a jump leaves its function at 0 in f", header ^ zero ^ zero ^ two ^ zero ^ one ^ BytecodeFixture.text "f"
                   ^ BytecodeFixture.u32 5 ^ one ^ BytecodeFixture.text "g" ^ BytecodeFixture.u32 7
                   ^ bytes [22] ^ BytecodeFixture.u32 5 ^ bytes [3, 21] ^ nodebug),
       ("empty-function", "function f has no code", header ^ zero ^ zero ^ two ^ zero ^ one ^ BytecodeFixture.text "f"
                   ^ zero ^ one ^ BytecodeFixture.text "g" ^ two ^ bytes [3, 21] ^ nodebug)]
    end
  fun refuse name =
    case List.find (fn (label, _, _) => name = label) (refusals ()) of
      NONE => raise Check ("unknown refusal " ^ name)
    | SOME (_, message, data) =>
        let val dir = directory ("refuse-" ^ name)
            val file = dir ^ "/input.rbc"
            val () = write (file, data)
            val status = call dir "check" [opt, "--check", file]
        in require (status = 1 andalso String.isSubstring message (firstLine (dir ^ "/check.err")),
                    "refuse " ^ name ^ ": status " ^ Int.toString status ^ ", " ^ firstLine (dir ^ "/check.err")) end
  fun disasm rbc =
    let
      val dir = directory ("disasm-" ^ rbc)
      val () = require (call dir "check" [opt, "--check", rbc] = 0, "check " ^ rbc ^ ": " ^ firstLine (dir ^ "/check.err"))
      val () = require (call dir "opt" [opt, "--disasm", rbc] = 0, "disasm " ^ rbc ^ ": runeopt failed")
      val () = require (call dir "vm" [vm, "--disasm", rbc] = 0, "disasm " ^ rbc ^ ": VM failed")
      val () = write (dir ^ "/normalized", String.concatWith "\n"
        (List.map BytecodeFixture.normalizeReal (String.fields (fn c => c = #"\n") (read (dir ^ "/opt.out")))))
      (* The legacy VM disassembly combined stdout and stderr. Refuse an
         unexpected extra diagnostic rather than silently dropping it. *)
      val () = require (read (dir ^ "/vm.err") = "", "VM disassembly printed a diagnostic")
    in sameFiles ("disasm " ^ rbc, dir ^ "/normalized", dir ^ "/vm.out") end
  (* The program as tests/lang runs it, under the VM's options of its
     .vmargs (which runevm-native takes as runevm-stack does), so that a
     test whose limit (--heap-limit, --stack-size) ends it is run with that
     limit here too: the same counts, statuses and outputs from the VM and
     the native program, where the program is meant to run. *)
  fun counts rbc =
    let
      val dir = directory ("counts-" ^ rbc)
      val name = OS.Path.base (OS.Path.file rbc)
      val args = words ("tests/lang/" ^ name ^ ".args")
      val vmargs = words ("tests/lang/" ^ name ^ ".vmargs")
      val input = if exists ("tests/lang/" ^ name ^ ".stdin") then fromRoot ("tests/lang/" ^ name ^ ".stdin") else ""
      val () = scratch dir
      val cwd = if String.isPrefix "tests/out/matrix/" rbc then OS.Path.dir (fromRoot rbc) else dir
      (* The VM-shaped native entrypoint is a shell adapter. Normalize both
         environments through the same adapter, including PWD and export
         order: environ() allocates its strings and the program may stop
         walking them as soon as it finds PATH. *)
      (* and 16 GiB of address space, as the supervisor gives a job that is
         no sanitizer's (lib/test/runner/supervisor.sml), where this job is
         run by hand: a program that grows without end stops there *)
      val bounded = {addressSpace = SOME (16 * 1024 * 1024 * 1024), cpuTime = #cpuTime limits,
                     fileSize = #fileSize limits, core = #core limits}
      fun runOne (name, program) = Children.exec bounded
        (setEnv ("PWD", cwd) o unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"])
        {cmd = ["/bin/sh", "-c", "exec \"$@\"", "native-counts", program, "--count"] @ vmargs @ [fromRoot rbc] @ args,
         dir = SOME cwd, stdin = input,
         stdout = dir ^ "/" ^ name ^ ".out", stderr = dir ^ "/" ^ name ^ ".err", timeout = 900}
      val vcode = runOne ("vm", fromRoot vm)
      val ncode = runOne ("native", fromRoot "bin/runevm-native")
      val () = require (vcode = ncode, "counts " ^ rbc ^ ": exit statuses differ")
      val () = sameFiles ("counts " ^ rbc ^ " stdout", dir ^ "/vm.out", dir ^ "/native.out")
    in sameFiles ("counts " ^ rbc ^ " stderr", dir ^ "/vm.err", dir ^ "/native.err") end
  fun parity dir rbc =
    let
      val exe = dir ^ "/program"
      val () = require (call dir "translate" [opt, rbc, "-o", exe] = 0, "translation failed: " ^ firstLine (dir ^ "/translate.err"))
      val vcode = call dir "vm" [vm, "--count", rbc]
      val ncode = execute (setEnv ("RUNEVM_OPTIONS", "--count")) dir "native" [exe] ""
      val () = require (vcode = ncode, "native execution status differs from the stack VM")
      val () = sameFiles ("native stdout", dir ^ "/vm.out", dir ^ "/native.out")
    in sameFiles ("native stderr/counts", dir ^ "/vm.err", dir ^ "/native.err") end
  fun example src =
    let val dir = directory ("run-" ^ src)
        val rbc = dir ^ "/program.rbc"
        val () = require (call dir "compile" [rune, src, "-o", rbc] = 0, "cannot compile " ^ src)
    in parity dir rbc end
  fun opcodes () =
    let val dir = directory "every-opcode"
        val listing = "tests/opt/every-opcode.rasm"
        val used = List.mapPartial (fn line => case String.tokens Char.isSpace (BytecodeFixture.withoutComment line) of
                                                op' :: _ => SOME op' | [] => NONE) (lines (read listing))
        val missing = List.filter (fn op' => not (List.exists (fn name => name = op') used))
                        (List.map hd (BytecodeFixture.definitions "runtime/stack/opcodes.def"))
        val () = require (null missing, "every-opcode does not name " ^ String.concatWith " " missing)
        val rbc = dir ^ "/every-opcode.rbc"
        val () = write (rbc, BytecodeFixture.assemble {opdefs = "runtime/stack/opcodes.def", primdefs = "runtime/prims.def", listing = listing})
    in parity dir rbc end
  fun primitives () =
    let val dir = directory "primitives"
        val rbc = dir ^ "/prims.rbc"
        val () = require (call dir "compile" ([rune] @ words "tests/opt/prims.cargs" @ ["tests/opt/prims.sml", "-o", rbc]) = 0,
                          "cannot compile primitives")
        val () = require (call dir "disasm" [opt, "--disasm", rbc] = 0, "cannot disassemble primitives")
        val () = require (call dir "inlined" [opt, "--inlined"] = 0, "cannot list inlined primitives")
        val used = List.mapPartial (fn line => case String.tokens Char.isSpace line of
                              _ :: "PRIM" :: index :: _ => SOME index | _ => NONE) (lines (read (dir ^ "/disasm.out")))
        val defs = ListPair.zip (List.map hd (BytecodeFixture.definitions "runtime/prims.def"),
                                List.tabulate (length (BytecodeFixture.definitions "runtime/prims.def"), Int.toString))
        val missing = List.filter (fn name => case List.find (fn (n, _) => n = name) defs of
                              SOME (_, i) => not (List.exists (fn n => n = i) used) | NONE => true)
                        (String.tokens Char.isSpace (read (dir ^ "/inlined.out")))
        val () = require (null missing, "prims.sml does not exercise " ^ String.concatWith " " missing)
    in parity dir rbc end
  fun bootstrap () =
    let val dir = directory "bootstrap"
        val exe = dir ^ "/rune"
        val () = require (call dir "translate" [nativeOpt (), "bin/rune.stack.rbc", "-o", exe, "--options",
                            "--heap-size " ^ env ("RUNE_HEAP", "67108864")] = 0, "native compiler translation failed")
        val args = [exe, "--target=stack", "--lib", "bin/../lib", "--build", "rune.build", "--whole", "--no-cache",
                    "-o", dir ^ "/stage2.rbc"]
        val () = require (call dir "stage2" args = 0, "compiler as native code failed")
    in sameFiles ("native compiler bootstrap", "bin/rune.stack.rbc", dir ^ "/stage2.rbc") end
  fun images () =
    let
      val dir = directory "images"
      val () = scratch dir
      val image = dir ^ "/tests/out/rt.save_first.img"
      val first = dir ^ "/first.rbc"
      val exe = dir ^ "/first"
      fun remove () = OS.FileSys.remove image handle OS.SysErr _ => ()
      fun inside envf label command = Children.exec limits envf
        {cmd = command, dir = SOME dir, stdin = "", stdout = dir ^ "/" ^ label ^ ".out",
         stderr = dir ^ "/" ^ label ^ ".err", timeout = 600}
      val () = require (call dir "compile-first" [rune, "tests/lang/rt.save_first.sml", "-o", first] = 0, "cannot compile image producer")
      val () = require (call dir "translate-first" [opt, first, "-o", exe] = 0, "cannot translate image producer")
      val () = remove ()
      val () = require (inside (fn e => e) "save-vm" [fromRoot vm, first] = 0 andalso exists image, "VM produced no image")
      val () = require (call dir "translate-image" [opt, "--from-image", image, "-o", dir ^ "/from-image"] = 0, "cannot translate restored image")
      val () = require (inside (setEnv ("RUNEVM_OPTIONS", "--restore " ^ image)) "vm-to-native" [dir ^ "/from-image"] = 0,
                        "native image restoration failed")
      val () = sameFiles ("VM to native image", "tests/lang/rt.save_first.restore", dir ^ "/vm-to-native.out")
      val () = require (read (dir ^ "/vm-to-native.err") = "", "native restore printed stderr")
      val () = remove ()
      val () = require (inside (fn e => e) "save-native" [exe] = 0 andalso exists image, "native producer wrote no image")
      val () = require (inside (fn e => e) "native-to-vm" [fromRoot vm, "--restore", image] = 0, "VM image restoration failed")
      val () = sameFiles ("native to VM image", "tests/lang/rt.save_first.restore", dir ^ "/native-to-vm.out")
      val () = require (read (dir ^ "/native-to-vm.err") = "", "VM restore printed stderr")
      val foreign = dir ^ "/foreign.rbc"
      val () = require (call dir "compile-foreign" [rune, "tests/opt/foreign.sml", "-o", foreign] = 0, "cannot compile foreign image consumer")
      val () = require (call dir "translate-foreign" [opt, foreign, "-o", dir ^ "/foreign"] = 0, "cannot translate foreign image consumer")
      val () = require (inside (fn e => e) "foreign" [dir ^ "/foreign"] = 0, "foreign image consumer failed")
    in require (read (dir ^ "/foreign.out") = "refused: noexec\n" andalso read (dir ^ "/foreign.err") = "",
                "an image of another program was not refused") end
  fun collapse xs =
    let fun go ([], acc) = List.rev acc
          | go (x :: rest, acc) = case acc of y :: _ => if x = y then go (rest, acc) else go (rest, x :: acc)
                                          | [] => go (rest, [x])
    in go (xs, []) end
  fun tool name =
    List.find (fn path => OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false)
      (List.map (fn dir => OS.Path.concat (if dir = "" then "." else dir, name)) (String.fields (fn c => c = #":") (env ("PATH", ""))))
  fun dwarfTool () =
    case tool "llvm-dwarfdump" of SOME path => SOME path
    | NONE =>
        let val versions = List.mapPartial (fn name => if String.isPrefix "llvm-dwarfdump-" name
                              then Option.map (fn n => (n, "/usr/bin/" ^ name)) (Int.fromString (String.extract (name, 15, NONE))) else NONE)
                                           (entries "/usr/bin")
        in case versions of [] => NONE | first :: rest => SOME (#2 (List.foldl (fn (x, best) => if #1 x > #1 best then x else best) first rest)) end
  fun after marker s = Substring.string (Substring.triml (size marker) (#2 (Substring.position marker (Substring.full s))))
  fun quoted s =
    let val rest = after "\"" s
    in Substring.string (#1 (Substring.position "\"" (Substring.full rest))) end
  (* Scope line rows by the generated Rune functions, independently of their
     reported source names/lines. Linked static libraries retain their DWARF;
     a wrong Rune filename must remain visible rather than be filtered out. *)
  fun runeAddresses functions text =
    let fun hex value = StringCvt.scanString (IntInf.scan StringCvt.HEX) value
        val expected = sort functions
        val names = Vector.fromList expected
        fun wanted name =
          let fun search (low, high) = if low >= high then false else
                let val middle = low + (high - low) div 2
                    val value = Vector.sub (names, middle)
                in if name < value then search (low, middle)
                   else if name > value then search (middle + 1, high) else true end
          in search (0, Vector.length names) end
        fun row line = case String.tokens Char.isSpace line of
            address :: size :: kind :: symbol :: _ =>
              (case List.rev (String.fields (fn c => c = #"#") symbol) of
                 index :: _ => if (kind = "t" orelse kind = "T") andalso wanted index then
                   (case (hex address, hex size) of (SOME first, SOME count) =>
                     (require (count > 0, "Rune function has no symbol size"); SOME (index, first, first + count))
                    | _ => raise Check "invalid Rune function symbol address") else NONE
               | [] => NONE)
          | _ => NONE
        val rows = List.mapPartial row (lines text)
        val () = require (not (null functions) andalso sort (List.map (fn (index, _, _) => index) rows) = expected,
                          "missing or duplicated Rune function symbol ranges")
        val ranges = Vector.fromList (List.map (fn (_, first, last) => (first, last)) rows)
        fun contains address =
          let fun search (low, high) = if low >= high then false else
                let val middle = low + (high - low) div 2
                    val (first, last) = Vector.sub (ranges, middle)
                in if address < first then search (low, middle)
                   else if address >= last then search (middle + 1, high) else true end
          in search (0, Vector.length ranges) end
    in fn address => case hex address of SOME value => contains value | NONE => false end
  fun readelfLines rune text = collapse (List.mapPartial (fn line => case String.tokens Char.isSpace line of
      _ :: number :: address :: _ =>
        if CharVector.all Char.isDigit number andalso String.isPrefix "0x" address andalso rune address
        then SOME number else NONE
    | _ => NONE) (lines text))
  fun dwarfLines rune text =
    let val directories = ref [] : (string * string) list ref
        val files = ref [] : (string * string) list ref
        val index = ref ""
        fun lookup key values = case List.find (fn (k, _) => k = key) values of SOME (_, v) => v | NONE => ""
        fun subscript s = trim (Substring.string (#1 (Substring.position "]" (Substring.full (after "[" s)))))
        fun line s =
          if String.isPrefix "debug_line[" (trim s) then (directories := []; files := []; index := ""; NONE)
          else if String.isPrefix "include_directories[" s then (directories := (subscript s, quoted s) :: !directories; NONE)
          else if String.isPrefix "file_names[" s then (index := subscript s; NONE)
          else if String.isPrefix "name: \"" (trim s) then (files := (!index, quoted s) :: !files; NONE)
          else if String.isPrefix "dir_index: " (trim s) then
            let val n = trim (after "dir_index: " s)
                val directory = lookup n (!directories)
                val file = lookup (!index) (!files)
                val () = if directory = "" orelse OS.Path.isAbsolute file then () else
                  files := (!index, directory ^ "/" ^ file) :: !files
            in NONE end
          else if String.isPrefix "0x" s andalso not (String.isSubstring "end_sequence" s) then
            (case String.tokens Char.isSpace s of address :: line :: col :: file :: _ =>
                 if rune address then SOME (lookup file (!files) ^ ":" ^ line ^ ":" ^ col) else NONE
                                               | _ => NONE)
          else NONE
    in collapse (List.mapPartial line (lines text)) end
  fun cached dir rbc =
    let val cache = fromRoot (env ("RUNEOPT_CACHE", "tests/out/opt-cache"))
        val () = mkdirs cache
        val exe = cache ^ "/" ^ NativeVM.checksum rbc
        val exists = NativeVM.executable exe
        val tmp = if exists then "" else NativeVM.temporary (exe ^ ".debug")
        val () = if exists then () else
          (require (call dir "translate" [nativeOpt (), rbc, "-o", tmp] = 0 andalso NativeVM.executable tmp,
                    "native debug translation produced no executable");
           OS.FileSys.rename {old = tmp, new = exe})
    in exe end
  fun debug dwarfOnly rbc =
    let val dir = directory ((if dwarfOnly then "dwarf-" else "debug-") ^ rbc)
        val exe = cached dir rbc
        val () = require (call dir "disasm" [nativeOpt (), "--disasm", rbc] = 0, "debug disassembly failed")
        val disassembly = lines (read (dir ^ "/disasm.out"))
        val expected = collapse (List.mapPartial (fn line =>
          if String.isSubstring "\t; " line then
            (case String.tokens Char.isSpace line of _ :: "POP" :: _ => NONE | _ => SOME (after "\t; " line))
          else NONE) disassembly)
        fun save (name, ls) = write (dir ^ "/" ^ name, String.concat (List.map (fn l => l ^ "\n") ls))
        val () = save ("rbc-lines", expected)
        val functions = List.mapPartial (fn line => case String.tokens Char.isSpace line of
          "function" :: index :: _ => SOME index | _ => NONE) disassembly
        val () = require (call dir "nm" ["nm", "--numeric-sort", "--print-size", exe] = 0, "nm failed")
        val rune = runeAddresses functions (read (dir ^ "/nm.out"))
        val () = if not dwarfOnly then () else case dwarfTool () of NONE => raise Check "llvm-dwarfdump is unavailable" | SOME dwarf =>
          (require (call dir "dwarf" [dwarf, "--debug-line", exe] = 0, "llvm-dwarfdump failed");
           save ("dwarf-lines", dwarfLines rune (read (dir ^ "/dwarf.out")));
           sameFiles ("DWARF line table", dir ^ "/rbc-lines", dir ^ "/dwarf-lines"))
    in if dwarfOnly then () else let
        fun noColumn s = String.concatWith ":" (List.take (String.fields (fn c => c = #":") s,
                                                         length (String.fields (fn c => c = #":") s) - 1))
        fun lineno s = List.last (String.fields (fn c => c = #":") (noColumn s))
        val () = save ("rbc-lineno", collapse (List.map lineno expected))
        val () = require (call dir "readelf" ["readelf", "--debug-dump=decodedline", exe] = 0, "readelf failed")
        val () = save ("readelf-lineno", readelfLines rune (read (dir ^ "/readelf.out")))
        val () = sameFiles ("readelf line table", dir ^ "/rbc-lineno", dir ^ "/readelf-lineno")
        fun firsts ([], _, _, acc) = List.rev acc
          | firsts (line :: rest, function, want, acc) =
              if String.isPrefix "function " line then firsts (rest, List.nth (String.tokens Char.isSpace line, 1), true, acc)
              else firsts (rest, function, false,
                     if want andalso String.isSubstring "\t; " line then (function, noColumn (after "\t; " line)) :: acc else acc)
        val first = firsts (disassembly, "", false, [])
        val syms = List.mapPartial (fn line => case String.tokens Char.isSpace line of
               address :: _ :: _ :: name :: _ => (case List.rev (String.fields (fn c => c = #"#") name) of
                 n :: _ => if CharVector.all Char.isDigit n then SOME (n, address) else NONE | [] => NONE)
             | _ => NONE) (lines (read (dir ^ "/nm.out")))
        val joined = List.mapPartial (fn (n, position) => Option.map (fn (_, address) => (position, address))
                                      (List.find (fn (i, _) => i = n) syms)) first
        val () = save ("addresses", List.map (fn (_, address) => "0x" ^ address) joined)
        val () = require (execute (fn e => e) dir "addr2line" ["addr2line", "-e", exe] (dir ^ "/addresses") = 0, "addr2line failed")
        val actual = List.map (fn line => if String.isSubstring " (discriminator " line
                       then Substring.string (#1 (Substring.position " (discriminator " (Substring.full line))) else line)
                       (lines (read (dir ^ "/addr2line.out")))
        val () = require (length actual = length joined, "addr2line returned the wrong number of locations")
    in List.app (fn ((position, _), got) => require (got = position orelse got = root ^ "/" ^ position,
                                   "addr2line: expected " ^ position ^ ", got " ^ got)) (ListPair.zip (joined, actual)) end end
  fun debuggers debugger rbc =
    let
      val dir = directory ("debugger-" ^ debugger ^ "-" ^ rbc)
      val exe = cached dir rbc
      val () = require (call dir "lines" [nativeOpt (), "--lines", rbc] = 0, "cannot read line table for debugger")
      val source = OS.Path.base (OS.Path.file rbc) ^ ".sml"
      fun position line = case String.tokens Char.isSpace line of
        _ :: location :: _ =>
          let val fields = String.fields (fn c => c = #":") location
          in case fields of file :: lineno :: _ => if OS.Path.file file = source then SOME (file, lineno) else NONE | _ => NONE end
      | _ => NONE
      val candidates = List.mapPartial position (lines (read (dir ^ "/lines.out")))
      val (file, line) = case List.rev candidates of p :: _ => p | [] => raise Check "no own-source debugger position"
      val basename = OS.Path.file file
    in if debugger = "gdb" then case tool "gdb" of NONE => raise Check "gdb is unavailable"
        | SOME gdb =>
            (require (call dir "gdb" [gdb, "-batch", "-ex", "break " ^ basename ^ ":" ^ line, "-ex", "run",
                                      "-ex", "info line *$pc", exe] = 0, "gdb failed");
             require (String.isSubstring ("Line " ^ line ^ " of \"") (read (dir ^ "/gdb.out"))
                      andalso String.isSubstring basename (read (dir ^ "/gdb.out")), "gdb did not stop at the source line"))
       else case tool "lldb" of NONE => raise Check "lldb is unavailable"
       | SOME lldb =>
           (require (call dir "lldb" [lldb, "-b", "-o", "breakpoint set -f " ^ basename ^ " -l " ^ line, "-o", "run", exe] = 0,
                     "lldb failed");
            require (String.isSubstring "stop reason = breakpoint" (read (dir ^ "/lldb.out"))
                     andalso String.isSubstring (basename ^ ":" ^ line) (read (dir ^ "/lldb.out")), "lldb did not stop at the source line")) end
  fun debuggerExample debugger () =
    let val dir = directory ("debugger-fixture-" ^ debugger)
        val rbc = dir ^ "/nqueens.rbc"
        val () = require (call dir "compile" [rune, "examples/nqueens.sml", "-o", rbc] = 0, "cannot compile debugger fixture")
    in debuggers debugger rbc end
  fun debugExample dwarf () =
    let val dir = directory (if dwarf then "dwarf-nqueens" else "debug-nqueens")
        val rbc = dir ^ "/nqueens.rbc"
        val () = require (call dir "compile" [rune, "examples/nqueens.sml", "-o", rbc] = 0, "cannot compile debug fixture")
    in debug dwarf rbc end

  (* ---- the native executables of the compiler's own back end (rune
     --native -o PROG; docs/plans/performance/ir-and-optimization.md, M17):
     what they say of their source and of their frames, as the checks above
     hold what runeopt makes to it, read by the same tools *)

  (* the number at the head of s, in decimal or in hexadecimal *)
  fun numberAt s = case StringCvt.scanString (Int.scan StringCvt.DEC) s of SOME n => n | NONE => raise Check ("no number in " ^ s)
  fun hexAt s = case StringCvt.scanString (IntInf.scan StringCvt.HEX) s of SOME n => n | NONE => raise Check ("no address in " ^ s)
  (* the back end's own account of the code (--dump-after=native): its
     functions, by index, with name, size and place in the code, and its
     landings, the function, the offset in it and the bytecode's pc whose
     line a trace names there *)
  fun nativeDump text =
    let
      fun line (l, (functions, landings)) =
        if String.isPrefix "function " l then
          let
            val id = numberAt (after "function " l)
            (* "function 12 (go): 752 bytes at 15344, ...": the last "): ", a name may have one *)
            fun find k = if k < 0 then raise Check ("a function of the dump not understood: " ^ l)
                         else if String.isPrefix "): " (String.extract (l, k, NONE)) then k else find (k - 1)
            val stop = find (size l - 3)
            val from = size "function " + size (Int.toString id) + 2
            val rest = String.extract (l, stop + 3, NONE)
          in ((id, String.substring (l, from, stop - from), numberAt rest, numberAt (after " bytes at " rest)) :: functions, landings) end
        else if String.isPrefix "  landing +" l then
          (case functions of
             (id, _, _, _) :: _ => (functions, (id, numberAt (after "  landing +" l), numberAt (after ": pc " l)) :: landings)
           | [] => raise Check "a landing of no function")
        else (functions, landings)
      val (functions, landings) = List.foldl line ([], []) (lines text)
    in (List.rev functions, List.rev landings) end
  (* the greatest key not past k of a vector sorted by its keys, and what it has *)
  fun floorOf (v, k : 'k, less : 'k * 'k -> bool) =
    let fun search (low, high) = if low >= high then low
                                 else let val m = (low + high) div 2 in if less (k, #1 (Vector.sub (v, m))) then search (low, m) else search (m + 1, high) end
    in case search (0, Vector.length v) of 0 => NONE | n => SOME (Vector.sub (v, n - 1)) end
  (* the rows of the tables of lines, by address: llvm-dwarfdump's with file, line and column, readelf's with the line *)
  fun dwarfRows text =
    let
      val files = ref ([] : (string * string) list)
      val index = ref ""
      (* a file's name by its number, the last asked for kept: rows of one come in runs *)
      val last = ref ("", "?")
      fun fileOf k =
        if k = #1 (!last) then #2 (!last)
        else let val name = case List.find (fn (n, _) => n = k) (!files) of SOME (_, name) => name | NONE => "?"
             in last := (k, name); name end
      fun line s =
        if String.isPrefix "file_names[" s then
          (index := trim (Substring.string (#1 (Substring.position "]" (Substring.full (after "[" s))))); NONE)
        else if String.isPrefix "name: \"" (trim s) then (files := (!index, quoted s) :: !files; last := ("", "?"); NONE)
        else if String.isPrefix "0x" s then
          (case String.tokens Char.isSpace s of
             address :: line :: col :: file :: _ =>
               if String.isSubstring "end_sequence" s then NONE
               else SOME (hexAt address, (fileOf file, line, col))
           | _ => NONE)
        else NONE
    in List.mapPartial line (lines text) end
  fun decodedRows text =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of
        _ :: number :: address :: _ => if CharVector.all Char.isDigit number andalso String.isPrefix "0x" address
                                       then SOME (hexAt address, number) else NONE
      | _ => NONE) (lines text)

  datatype machine = Here | AArch64   (* the executable's: AArch64's read by its binutils *)
  fun exeDebug (machine, src) =
    let
      val dir = directory ((case machine of Here => "exe-debug-" | AArch64 => "exe-debug-aarch64-") ^ src)
      val (native, binutils) = case machine of Here => ("--native", "") | AArch64 => ("--native=aarch64-linux", "aarch64-linux-gnu-")
      val exe = dir ^ "/program" and rbc = dir ^ "/program.rbc"
      (* the compiler itself, by its build file, or a program *)
      val args = if src = "rune.build" then ["--build", src, "--whole", "--no-cache"] else words (OS.Path.base src ^ ".cargs") @ [src]
      fun tool (name, command) = require (call dir name command = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"))
      val () = tool ("native", ["bin/rune", native, "--dump-after=native"] @ args @ ["-o", exe])
      val () = tool ("bytecode", ["bin/rune"] @ args @ ["-o", rbc])
      val () = tool ("disasm", ["bin/runevm", "--disasm", rbc])
      val (functions, landings) = nativeDump (read (dir ^ "/native.out"))
      val () = require (not (null functions), "the dump of the native code has no function")
      (* the bytecode's place of each pc: "\t; FILE:LINE:COLUMN", an inlined function's frames after it *)
      val places = Vector.fromList (List.mapPartial (fn l =>
        if String.isPrefix " " l andalso String.isSubstring "\t; " l then
          Option.map (fn pc => (pc, hd (String.tokens Char.isSpace (after "\t; " l) @ [""]))) (StringCvt.scanString (Int.scan StringCvt.DEC) l)
        else NONE) (lines (read (dir ^ "/disasm.out"))))

      (* .symtab: a symbol for each function, its name and index, at its place and of its size *)
      val () = tool ("nm", [binutils ^ "nm", "--numeric-sort", "--print-size", exe])
      val symbols = Vector.fromList (List.mapPartial (fn l => case String.tokens Char.isSpace l of
          address :: size :: kind :: rest => if kind = "t" then SOME (String.concatWith " " rest, (hexAt address, hexAt size)) else NONE
        | _ => NONE) (lines (read (dir ^ "/nm.out"))))
      val byName = Vector.fromList (sortBy (fn ((a, _), (b, _)) => a < b) (Vector.foldr op:: [] symbols))
      fun symbolName (id, name) = String.translate (fn c => if Char.isSpace c then "_" else str c) name ^ "#" ^ Int.toString id
      fun symbolOf (id, name) =
        let val wanted = symbolName (id, name)
        in case floorOf (byName, wanted, fn (a, b) => a < b) of
             SOME (n, at) => if n = wanted then at else raise Check ("no symbol " ^ wanted)
           | NONE => raise Check ("no symbol " ^ wanted)
        end
      val base = case functions of (id, name, _, start) :: _ => #1 (symbolOf (id, name)) - IntInf.fromInt start | [] => 0
      val () = List.app (fn (id, name, size, start) =>
                           let val (address, n) = symbolOf (id, name)
                           in require (address = base + IntInf.fromInt start andalso n = IntInf.fromInt size,
                                       "the symbol of function " ^ Int.toString id ^ " (" ^ name ^ ") is not at its code") end) functions
      val starts = Vector.fromList (List.map (fn (id, _, size, start) => (id, (start, size))) functions)
      val entries = Vector.fromList (List.mapPartial (fn l =>
        if not (String.isPrefix "function " l) then NONE
        else SOME (numberAt (after "function " l), if String.isSubstring ", register entry +" l then numberAt (after ", register entry +" l) else 0))
        (lines (read (dir ^ "/native.out"))))
      fun entryOf id = case floorOf (entries, id, op <) of SOME (_, k) => k | NONE => 0
      fun addressOf (id, offset) = case floorOf (starts, id, op <) of
                                     SOME (_, (start, _)) => base + IntInf.fromInt (start + offset) | NONE => base
      val stop = List.foldl (fn ((_, _, size, start), m) => IntInf.max (m, base + IntInf.fromInt (start + size))) base functions

      (* the tables of lines: one reading by two tools, of places of the
         bytecode, but the few whose bytecode was folded away *)
      val () = tool ("dwarf", [valOf (dwarfTool ()), "--debug-line", exe])
      val () = tool ("readelf", ["readelf", "--debug-dump=decodedline", exe])
      fun ours rows = List.filter (fn (a, _) => a >= base andalso a < stop) rows
      val rows = ours (dwarfRows (read (dir ^ "/dwarf.out")))
      val () = require (not (null rows), "no line of the program's in .debug_line")
      val () = require (List.map (fn (a, (_, l, _)) => (a, l)) rows = ours (decodedRows (read (dir ^ "/readelf.out"))),
                        "readelf and llvm-dwarfdump read different lines")
      fun placeOf (file, line, col) = String.concatWith ":" [file, line, col]
      val known = Vector.fromList (List.map (fn p => (p, ())) (sort (collapse (Vector.foldr (fn ((_, p), ps) => p :: ps) [] places))))
      fun isKnown p = case floorOf (known, p, op <) of SOME (q, ()) => p = q | NONE => false
      val foreign = List.filter (fn (_, p as (_, l, _)) => l <> "0" andalso not (isKnown (placeOf p))) rows
      val () = require (100 * List.length foreign <= List.length rows,
                        Int.toString (List.length foreign) ^ " of " ^ Int.toString (List.length rows) ^ " lines are none of the bytecode's: "
                        ^ (case foreign of (_, p) :: _ => placeOf p | [] => ""))

      (* each landing, which a frame waits at, has the place its trace names,
         the instruction's before its pc; code of no position has none *)
      val byAddress = Vector.fromList rows
      fun placeAt address = case floorOf (byAddress, address, IntInf.<) of SOME (_, p as (_, l, _)) => if l = "0" then NONE else SOME p | NONE => NONE
      val () = List.app (fn (id, offset, pc) =>
                 case (placeAt (addressOf (id, offset)), floorOf (places, pc - 1, op <)) of
                   (SOME p, SOME (_, want)) =>
                     require (placeOf p = want, "function " ^ Int.toString id ^ " +" ^ Int.toString offset ^ " (pc " ^ Int.toString pc
                                                ^ ") is of " ^ placeOf p ^ ", the bytecode's of " ^ want)
                 | (SOME p, NONE) => raise Check ("a landing of " ^ placeOf p ^ " where the bytecode has no line")
                 | (NONE, _) => ()) landings

      (* addr2line names the function and the line of the place in each
         function that every call passes, where its first line begins, and
         of each landing *)
      val asked = List.map (fn (id, _, _, _) => (id, entryOf id)) functions @ List.map (fn (id, offset, _) => (id, offset)) landings
      val () = write (dir ^ "/addresses", String.concat (List.map (fn a => "0x" ^ IntInf.fmt StringCvt.HEX (addressOf a) ^ "\n") asked))
      val () = require (execute (fn e => e) dir "addr2line" [binutils ^ "addr2line", "-f", "-e", exe] (dir ^ "/addresses") = 0, "addr2line failed")
      fun pairs (a :: b :: rest) = (a, b) :: pairs rest | pairs _ = []
      val answers = pairs (lines (read (dir ^ "/addr2line.out")))
      val names = Vector.fromList (List.map (fn (id, name, _, _) => (id, symbolName (id, name))) functions)
      val () = require (List.length answers = List.length asked, "addr2line returned the wrong number of locations")
      val () = ListPair.app (fn ((id, offset), (name, location)) =>
                 let
                   val location = Substring.string (#1 (Substring.position " (discriminator" (Substring.full location)))
                   val want = case floorOf (names, id, op <) of SOME (_, n) => n | NONE => "?"
                 in
                   require (name = want, "addr2line names " ^ name ^ " where " ^ want ^ " is");
                   case placeAt (addressOf (id, offset)) of
                     SOME (file, line, _) =>
                       require (location = file ^ ":" ^ line orelse location = root ^ "/" ^ file ^ ":" ^ line,
                                "addr2line: expected " ^ file ^ ":" ^ line ^ ", got " ^ location)
                   | NONE => ()
                 end) (asked, answers)

      (* the DWARF is sound, and .eh_frame has the frame of every function,
         whole: an entry from where every call passes, as .debug_info has
         it, and one of what comes before *)
      val () = tool ("verify", [valOf (dwarfTool ()), "--verify", exe])
      val () = require (String.isSubstring "No errors." (read (dir ^ "/verify.out")) andalso read (dir ^ "/verify.err") = "",
                        "llvm-dwarfdump --verify: " ^ firstNonEmpty (dir ^ "/verify.err"))
      val () = tool ("frames", [valOf (dwarfTool ()), "--eh-frame", exe])
      val ranges = Vector.fromList (sortBy (fn ((a, _), (b, _)) => IntInf.< (a, b)) (List.mapPartial (fn l =>
        if String.isSubstring " FDE cie=" l then
          let val r = after "pc=" l in SOME (hexAt r, hexAt (after "..." r)) end
        else NONE) (lines (read (dir ^ "/frames.out")))))
    in
      List.app (fn (id, name, size, _) =>
                  let
                    val from = addressOf (id, entryOf id)
                    val whole = case floorOf (ranges, from, IntInf.<) of SOME (a, b) => a = from andalso b >= addressOf (id, size) | NONE => false
                    val preamble = case floorOf (ranges, addressOf (id, 0), IntInf.<) of SOME (_, b) => b >= from | NONE => false
                  in require (whole andalso preamble, ".eh_frame has no entry of function " ^ Int.toString id ^ " (" ^ name ^ ")") end) functions
    end

  (* gdb and lldb on an executable: they stop at a source line, in the
     function of that line, and in the runtime's C that SML code calls, and
     show the C frames that entered it from both; and gdb finds main from
     every instruction of a function that moves the machine stack's pointer
     (tests/aot/unwind.sml, each of its allocations a collection), and from
     the stub that its syncs call *)
  fun exeDebugger debugger () =
    let
      val dir = directory ("exe-debugger-" ^ debugger)
      fun make (src, exe) = require (call dir "compile" ["bin/rune", "--native", src, "-o", exe] = 0, "cannot compile " ^ src)
      val exe = dir ^ "/nqueens" and stack = dir ^ "/unwind"
      val () = make ("examples/nqueens.sml", exe)
      val path = case tool debugger of SOME path => path | NONE => raise Check (debugger ^ " is unavailable")
      fun inOrder (text, wanted, what) =
        ignore (List.foldl (fn (w, rest) =>
                              let val (_, found) = Substring.position w rest
                              in if Substring.isEmpty found then raise Check (debugger ^ " shows no " ^ w ^ " " ^ what) else found end)
                           (Substring.full text) wanted)
    in
      if debugger = "gdb" then
        let
          val () = require (call dir "gdb" [path, "-nx", "-batch", "-ex", "break nqueens.sml:5", "-ex", "run", "-ex", "info line *$pc",
                                            "-ex", "bt", "-ex", "delete", "-ex", "break p_print", "-ex", "continue", "-ex", "bt", exe] = 0, "gdb failed")
          (* a breakpoint on a function's name, and on its first line, reached by a call from native code *)
          fun named (exe, name) =
            let val () = require (call dir "nm" ["nm", exe] = 0, "nm failed")
            in case List.find (String.isPrefix (name ^ "#")) (List.map (List.last o String.tokens Char.isSpace) (lines (read (dir ^ "/nm.out")))) of
                 SOME s => s
               | NONE => raise Check ("no function " ^ name)
            end
          val () = require (call dir "names" [path, "-nx", "-batch", "-ex", "break " ^ named (exe, "foldl"), "-ex", "run", "-ex", "delete",
                                              "-ex", "break nqueens.sml:4", "-ex", "continue", exe] = 0, "gdb failed on the names")
          val () = inOrder (read (dir ^ "/names.out"), ["Breakpoint 1, foldl#", "Breakpoint 2, go#", " () at examples/nqueens.sml:4"],
                            "at a function's name and first line")
          val out = read (dir ^ "/gdb.out")
          val () = inOrder (out, ["Line 5 of \"examples/nqueens.sml\"", "#0", "go#", " () at examples/nqueens.sml:5", "in jit_run ", "in vm_loop ", "in main "],
                            "where SML code stops")
          val () = inOrder (out, ["Breakpoint 2", "#0", "p_print ", "#1", "in <toplevel>#0 () at examples/nqueens.sml:19", "in jit_run ", "in main "],
                            "where the runtime's C stops")
          (* and from the C that the JIT's region calls, the top level's return *)
          val () = require (call dir "region" [path, "-nx", "-batch", "-ex", "break jit_h_return", "-ex", "run", "-ex", "bt", exe] = 0,
                            "gdb failed on the region")
          val () = inOrder (read (dir ^ "/region.out"), ["Breakpoint 1", "#0", "jit_h_return ", "in jit_run ", "in main "], "from the JIT's region")
          val () = make ("tests/aot/unwind.sml", stack)
          val steps = 600
          val () = write (dir ^ "/steps.gdb", String.concatWith "\n"
            (["set pagination off", "set confirm off", "break " ^ named (stack, "loop"), "run", "delete", "set $n = 0", "while $n < " ^ Int.toString steps, "nexti", "bt -1",
              "set $n = $n + 1", "end", "break rune_native_sync", "continue", "set $n = 0", "while $n < 5", "stepi", "bt", "set $n = $n + 1", "end"]) ^ "\n")
          val () = require (execute (setEnv ("RUNEVM_OPTIONS", "--gc-stress 1")) dir "steps" [path, "-nx", "-batch", "-x", dir ^ "/steps.gdb", stack] "" = 0,
                            "gdb failed on the steps")
          val frames = List.filter (String.isPrefix "#") (lines (read (dir ^ "/steps.out")))
          val outer = List.filter (String.isSubstring " in main ") frames
          val stubs = List.filter (fn l => String.isPrefix "#0" l andalso String.isSubstring "rune_native_sync" l) frames
          val callers = List.filter (fn l => String.isPrefix "#1" l andalso String.isSubstring " in loop#" l) frames
        in
          require (List.length outer = steps + 5, "gdb finds main from " ^ Int.toString (List.length outer) ^ " of " ^ Int.toString (steps + 5) ^ " places");
          require (List.length stubs = 5 andalso List.length callers = 5, "gdb does not find the caller of the stub")
        end
      else
        let
          val () = require (call dir "lldb" [path, "-b", "-o", "breakpoint set -f nqueens.sml -l 5", "-o", "run", "-o", "bt", "-o", "breakpoint delete 1",
                                             "-o", "breakpoint set -n p_print", "-o", "continue", "-o", "bt", exe] = 0, "lldb failed")
          val out = read (dir ^ "/lldb.out")
        in
          inOrder (out, ["stop reason = breakpoint 1", "(lldb) bt", "frame #0", "`go#", " at nqueens.sml:5", "`jit_run", "`vm_loop", "`main"], "where SML code stops");
          inOrder (out, ["stop reason = breakpoint 2", "(lldb) bt", "frame #0", "`p_print", "frame #1", "`<toplevel>#0 at nqueens.sml:19", "`jit_run", "`main"],
                   "where the runtime's C stops")
        end
    end

  fun templates () =
    let val dir = directory "templates"
        val () = require (call dir "generate" ["bin/runeopt-templates"] = 0, "cannot generate native layout templates")
        val () = sameFiles ("native layout templates", "src/opt/x64_layout.sml", dir ^ "/generate.out")
        (* lib/native's sequences, their signature and its layout (M13 of the ir-and-optimization roadmap) *)
        fun one (name, args, file) =
          (require (call dir name ("bin/runenative-templates" :: args) = 0, "cannot generate " ^ file);
           sameFiles ("native back end's " ^ name, file, dir ^ "/" ^ name ^ ".out"))
    in one ("sequences", [], "lib/native/native_sequences.sml");
       one ("sequences-a64", ["--aarch64"], "lib/native/native_sequences_a64.sml");
       one ("signature", ["--signature"], "lib/native/native_sequences_sig.sml");
       one ("layout", ["--layout"], "lib/native/native_layout.sml")
    end
  fun protect name f () = f () handle Check message => say ("FAIL native " ^ name ^ ": " ^ message ^ "\n")
                                    | BytecodeFixture.Bad message => say ("FAIL native " ^ name ^ ": " ^ message ^ "\n")
  fun command ["native-refuse", name] = SOME (protect name (fn () => refuse name))
    | command ["native-checksum", file] = SOME (fn () => say (NativeVM.checksum file ^ "\n"))
    | command ["native-disasm", rbc] = SOME (protect rbc (fn () => disasm rbc))
    | command ["native-counts", rbc] = SOME (protect rbc (fn () => counts rbc))
    | command ["native-debug", rbc] = SOME (protect rbc (fn () => debug false rbc))
    | command ["native-dwarf", rbc] = SOME (protect rbc (fn () => debug true rbc))
    | command ["native-debug-example"] = SOME (protect "debug-nqueens" (debugExample false))
    | command ["native-dwarf-example"] = SOME (protect "dwarf-nqueens" (debugExample true))
    | command ["native-example", src] = SOME (protect src (fn () => example src))
    | command ["native-opcodes"] = SOME (protect "opcodes" opcodes)
    | command ["native-primitives"] = SOME (protect "primitives" primitives)
    | command ["native-bootstrap"] = SOME (protect "bootstrap" bootstrap)
    | command ["native-images"] = SOME (protect "images" images)
    | command ["native-debugger", debugger, rbc] = SOME (protect rbc (fn () => debuggers debugger rbc))
    | command ["native-debugger", debugger] = SOME (protect debugger (debuggerExample debugger))
    | command ["native-exe-debug", src] = SOME (protect src (fn () => exeDebug (Here, src)))
    | command ["native-exe-debug", "--aarch64", src] = SOME (protect src (fn () => exeDebug (AArch64, src)))
    | command ["native-exe-debugger", debugger] = SOME (protect debugger (exeDebugger debugger))
    | command ["native-templates"] = SOME (protect "templates" templates)
    | command ["native-assemble", opdefs, primdefs, listing, out] =
        SOME (fn () => write (out, BytecodeFixture.assemble {opdefs = opdefs, primdefs = primdefs, listing = listing}))
    | command _ = NONE
end
