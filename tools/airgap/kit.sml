(* The air-gap kit's tool (docs/testing.md, The air-gap kit), which the Makefile compiles into
   build/airgap/kit.rbc and runs on bin/runevm:

     kit make --out DIR --version V --vm RUNEVM --vm-stack RUNEVM-STACK --compiler RUNE.RBC --lib LIBDIR
              --rbc BIG.RBC --stack-rbc BIG-STACK.RBC [--native BIG-NATIVE] [--runtime DIR] [--glibc-max 2.34]
              [--source DIR]
     kit test KIT.tar.gz EXPECTED WORKDIR
     kit check-line 'RUNE-BIG ... #cc'

   `make` lays out what `make dist` puts in the Linux archive for x86-64 (runtime/x86_64/runevm,
   lib/rune/rune.rbc, the Basis Library's sources, and DIR's two files that rune --native links an executable
   with, lib/rune/runtime; docs/building.md, Distribution), with what the cases need
   beside it: the stack VM, the case program for each bytecode and as a native executable (rune --native), its source,
   run.sh and README.md from --source (tools/airgap), and the manifest KIT; it writes DIR/rune-big-V.tar.gz. It
   refuses a binary that asks for a GLIBC_ symbol version above --glibc-max, or a runtime whose executables
   would (RHEL 9's 2.34, where the kit runs;
   runtime/sys/glibc_floor.h keeps the VMs there) and names the symbols.
   `test` is make test-airgap-kit: the kit unpacked into WORKDIR and run at 1/1024 of its sizes believing 4 GiB
   free, its summary line, without the version and the check characters, held to the first line of EXPECTED that
   is not a comment.
   `check-line` says whether a retyped summary line's two check characters match the rest of it: each byte before
   " #" times its place, from 1, summed mod 1296, as two base-36 digits, as run.sh computes them. *)
structure AirgapKit =
struct
  exception Refused of string

  fun say s = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)
  fun complain s = (TextIO.output (TextIO.stdErr, s); TextIO.flushOut TextIO.stdErr)

  (* ---- files ---- *)
  fun exists f = OS.FileSys.access (f, []) handle OS.SysErr _ => false
  fun isDir f = OS.FileSys.isDir f handle OS.SysErr _ => false
  val readText = FileIo.readText
  fun readBytes f = Byte.bytesToString (FileIo.readBytes f)
  val writeText = FileIo.writeText
  fun writeBytes (f, bytes) = FileIo.writeBytes (f, Byte.stringToBytes bytes)
  fun lines s = String.fields (fn c => c = #"\n") s
  fun entries dir =
    let
      val d = OS.FileSys.openDir dir
      fun go acc = case OS.FileSys.readDir d of NONE => acc | SOME n => go (n :: acc)
    in go [] before OS.FileSys.closeDir d end
  val mkdirs = FileIo.mkdirs
  val rmTree = FileIo.removeTree
  fun chmod (f, mode) = Posix.FileSys.chmod (f, Posix.FileSys.S.fromWord mode)
  fun copyFile (src, dst) = FileIo.writeBytes (dst, FileIo.readBytes src)
  fun ignoredDir n = String.isPrefix "." n orelse n = "MLB" orelse n = "__pycache__" orelse n = "node_modules"
  fun copyTree (src, dst) =
    if isDir src then
      (mkdirs dst; List.app (fn n => if ignoredDir n then () else copyTree (src ^ "/" ^ n, dst ^ "/" ^ n)) (entries src))
    else copyFile (src, dst)
  (* every file under dir, as "./a/b" from it, in byte order *)
  fun files dir =
    let
      fun go (rel, abs) =
        if isDir abs then List.concat (List.map (fn n => go (rel ^ "/" ^ n, abs ^ "/" ^ n)) (entries abs))
        else [rel]
    in ListSort.sort String.compare (go (".", dir)) end

  (* ---- commands of the system ---- *)
  fun quote w =
    if w <> "" andalso CharVector.all (fn c => Char.isAlphaNum c orelse Char.contains "/._-=+:,@%" c) w then w
    else "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) w ^ "'"
  fun run words = OS.Process.isSuccess (OS.Process.system (String.concatWith " " (List.map quote words)))
  (* what a command writes on its standard output, kept in the file out *)
  fun capture out words =
    if OS.Process.isSuccess (OS.Process.system (String.concatWith " " (List.map quote words) ^ " > " ^ quote out))
    then readText out
    else raise Refused (String.concatWith " " words ^ " failed")

  (* ---- the check characters of a summary line ---- *)
  fun check body =
    let
      val (t, _) = CharVector.foldl (fn (c, (t, k)) => ((t + k * Char.ord c) mod 1296, k + 1)) (0, 1) body
      val digits = "0123456789abcdefghijklmnopqrstuvwxyz"
    in String.implode [String.sub (digits, t div 36), String.sub (digits, t mod 36)] end
  (* the line's text before " #", and the two characters after it *)
  fun split line =
    if size line >= 4 andalso String.substring (line, size line - 4, 2) = " #"
    then SOME (String.substring (line, 0, size line - 4), String.extract (line, size line - 2, NONE))
    else NONE

  (* ---- glibc versions ---- *)
  fun version v = List.map (fn p => getOpt (Int.fromString p, 0)) (String.fields (fn c => c = #".") v)
  fun above (v, max) =
    let
      fun go ([], []) = false
        | go ([], _) = false
        | go (_ :: _, []) = true
        | go (a :: x, b :: y) = a > b orelse (a = b andalso go (x, y))
    in go (version v, version max) end
  (* the GLIBC_ version of each symbol a binary asks for, as objdump -T prints them *)
  fun glibcSymbols tmp bin =
    List.mapPartial (fn l =>
      let val ws = String.tokens Char.isSpace l
          val tagged = List.find (fn w => String.isSubstring "GLIBC_" w) ws
      in
        case (tagged, rev ws) of
          (SOME w, sym :: _) =>
            let val w = String.translate (fn #"(" => "" | #")" => "" | c => str c) w
            in case String.fields (fn c => c = #"_") w of
                 [_, v] => SOME (v, sym)
               | _ => NONE
            end
        | _ => NONE
      end) (lines (capture tmp ["objdump", "-T", bin]))
  (* and of each that an executable linked with a runtime asks for: "func NAME SONAME VERSION" in its table *)
  fun tableSymbols table =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of
                               [_, sym, _, v] => if String.isPrefix "GLIBC_" v then SOME (String.extract (v, 6, NONE), sym) else NONE
                             | _ => NONE) (lines (readText table))
  fun needed tmp bin =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of ["NEEDED", lib] => SOME lib | _ => NONE)
      (lines (capture tmp ["objdump", "-p", bin]))

  (* ---- the options of make ---- *)
  fun option args name =
    let fun go (k :: v :: rest) = if k = name then SOME v else go rest
          | go _ = NONE
    in go args end
  fun required args name = case option args name of SOME v => v | NONE => raise Refused (name ^ " is needed")

  fun make args =
    let
      val known = ["--out", "--version", "--vm", "--vm-stack", "--compiler", "--lib", "--rbc", "--stack-rbc",
                   "--native", "--runtime", "--glibc-max", "--source"]
      fun checkOptions (k :: _ :: rest) =
            if List.exists (fn n => n = k) known then checkOptions rest else raise Refused ("unknown option " ^ k)
        | checkOptions [k] = raise Refused (k ^ " needs a value")
        | checkOptions [] = ()
      val () = checkOptions args
      val out = required args "--out" and kitVersion = required args "--version"
      val vm = required args "--vm" and vmStack = required args "--vm-stack"
      val compiler = required args "--compiler" and lib = required args "--lib"
      val rbc = required args "--rbc" and stackRbc = required args "--stack-rbc"
      val native = option args "--native"
      val runtimeFiles = case option args "--runtime" of
                           SOME dir => List.map (fn n => (dir ^ "/" ^ n, "rune/lib/rune/runtime/" ^ n)) ["librunevm.a", "native-link.txt"]
                         | NONE => []
      val glibcMax = getOpt (option args "--glibc-max", "2.34")
      val source = getOpt (option args "--source", "tools/airgap")
      val () = List.app (fn f => if exists f then () else raise Refused (f ^ " is missing"))
                 ([vm, vmStack, compiler, rbc, stackRbc, source ^ "/run.sh", source ^ "/README.md", source ^ "/big.sml"]
                  @ (case native of SOME n => [n] | NONE => []) @ List.map #1 runtimeFiles)
      val () = if isDir (lib ^ "/basis") then () else raise Refused (lib ^ "/basis is missing")
      val name = "rune-big-" ^ kitVersion
      val () = mkdirs out
      val stage = out ^ "/.stage-" ^ name
      val () = rmTree stage
      (* the stage goes, whether the kit is made or refused *)
      val tarball =
        (let
          val k = stage ^ "/" ^ name
          val tmp = stage ^ "/objdump.out"
          val () = List.app mkdirs [k ^ "/rune/runtime/x86_64", k ^ "/rune/lib/rune", k ^ "/progs", k ^ "/src"]
          fun put (src, dst, mode) = (copyFile (src, k ^ "/" ^ dst); case mode of SOME m => chmod (k ^ "/" ^ dst, m) | NONE => ())
          val () = put (vm, "rune/runtime/x86_64/runevm", SOME 0w493)
          val () = put (vmStack, "rune/runtime/x86_64/runevm-stack", SOME 0w493)
          val () = put (compiler, "rune/lib/rune/rune.rbc", NONE)
          val () = List.app (fn (src, dst) => (mkdirs (OS.Path.dir (k ^ "/" ^ dst)); put (src, dst, NONE))) runtimeFiles
          val () = copyTree (lib ^ "/basis", k ^ "/rune/lib/basis")
          val () = put (rbc, "progs/big.rbc", NONE)
          val () = put (stackRbc, "progs/big-stack.rbc", NONE)
          val () = case native of SOME n => put (n, "progs/big-native", SOME 0w493) | NONE => ()
          val () = put (source ^ "/big.sml", "src/big.sml", NONE)
          val () = put (source ^ "/run.sh", "run.sh", SOME 0w493)
          val () = put (source ^ "/README.md", "README.md", NONE)
          val bins = ["rune/runtime/x86_64/runevm", "rune/runtime/x86_64/runevm-stack"]
                     @ (case native of SOME _ => ["progs/big-native"] | NONE => [])
          (* every binary against the glibc of the machine the kit goes to *)
          val versions = List.map (fn b => (b, glibcSymbols tmp (k ^ "/" ^ b))) bins
                         @ List.mapPartial (fn (_, f) => if String.isSuffix "native-link.txt" f then SOME (f, tableSymbols (k ^ "/" ^ f)) else NONE)
                             runtimeFiles
          val over = List.concat (List.map (fn (b, vs) =>
                       List.mapPartial (fn (v, sym) => if above (v, glibcMax) then SOME ("  " ^ b ^ ": " ^ sym ^ "@GLIBC_" ^ v) else NONE) vs)
                       versions)
          val () = if null over then ()
                   else raise Refused ("these symbols need a glibc newer than " ^ glibcMax
                                       ^ " (runtime/sys/glibc_floor.h; --glibc-max V):\n" ^ String.concatWith "\n" over)
          val needs = List.foldl (fn ((v, _), m) => if above (v, m) then v else m) "0"
                        (List.concat (List.map #2 versions))
          val vmVersion = case lines (capture tmp [k ^ "/rune/runtime/x86_64/runevm", "--version"]) of l :: _ => l | [] => ""
          val machine = case List.find (fn (n, _) => n = "machine") (Posix.ProcEnv.uname ()) of SOME (_, m) => m | NONE => "?"
          val made = Date.fmt "%Y-%m-%dT%H:%M:%SZ" (Date.fromTimeUniv (Time.now ()))
          val () = OS.FileSys.remove tmp
          val manifest =
            ["commit " ^ kitVersion, "made " ^ made ^ " on " ^ machine, "version " ^ vmVersion,
             "glibc-max " ^ glibcMax, "glibc-needs " ^ needs]
            @ List.map (fn b => "needs " ^ b ^ ": " ^ String.concatWith " " (needed (stage ^ "/needed.out") (k ^ "/" ^ b))) bins
            @ List.map (fn f => "sha256 " ^ Hex.encode (Sha256.digestString (readBytes (k ^ "/" ^ String.extract (f, 2, NONE)))) ^ "  " ^ f)
                (files k)
          val () = if exists (stage ^ "/needed.out") then OS.FileSys.remove (stage ^ "/needed.out") else ()
          val () = writeText (k ^ "/KIT", String.concatWith "\n" manifest ^ "\n")
          val tarball = out ^ "/" ^ name ^ ".tar.gz"
          val () = if run ["tar", "-C", stage, "-czf", tarball, name] then () else raise Refused ("tar of " ^ tarball ^ " failed")
         in tarball end)
        handle e => (rmTree stage handle _ => (); raise e)
      val () = rmTree stage
    in say (tarball ^ "\n"); OS.Process.success end

  fun firstExpected text =
    case List.filter (fn l => l <> "" andalso not (String.isPrefix "#" l) andalso not (CharVector.all Char.isSpace l))
           (lines text) of
      l :: _ => l
    | [] => raise Refused "the expectation has no line"

  fun test (kit, expected, work) =
    let
      val uname = Posix.ProcEnv.uname ()
      fun field n = case List.find (fn (m, _) => m = n) uname of SOME (_, v) => v | NONE => "?"
    in
      if field "sysname" <> "Linux" orelse field "machine" <> "x86_64" then
        (say ("test-airgap-kit: the kit is for Linux on x86-64, and this is " ^ field "sysname" ^ " on "
              ^ field "machine" ^ ": nothing to do\n");
         OS.Process.success)
      else
        let
          val avail =
            case List.find (String.isPrefix "MemAvailable:") (lines (readText "/proc/meminfo")) of
              SOME l => (case String.tokens Char.isSpace l of [_, n, _] => getOpt (Int.fromString n, 0) | _ => 0)
            | NONE => 0
          val () = if avail >= 4718592 then ()
                   else raise Refused ("needs 4.5 GiB of MemAvailable for --mem-gb 4, and has "
                                       ^ Int.toString (avail div 1024) ^ " MiB")
          val want = firstExpected (readText expected)
          val () = mkdirs work
          val work = OS.FileSys.fullPath work
          val () = List.app (fn n => if String.isPrefix "rune-big-" n orelse n = "run" orelse n = "screen.txt"
                                     then rmTree (work ^ "/" ^ n) else ()) (entries work)
          val () = if run ["tar", "-C", work, "-xzf", kit] then () else raise Refused ("cannot unpack " ^ kit)
          val dir = case List.filter (String.isPrefix "rune-big-") (entries work) of
                      [d] => work ^ "/" ^ d
                    | _ => raise Refused ("no kit in " ^ work)
          val screen = work ^ "/screen.txt"
          val _ = OS.Process.system ("cd " ^ quote dir ^ " && { ulimit -v 6000000 2>/dev/null; sh run.sh --scale 1024 --mem-gb 4 --work "
                                     ^ quote (work ^ "/run") ^ "; } > " ^ quote screen ^ " 2>&1")
          val shown = List.filter (fn l => l <> "") (lines (readText screen))
          val line = case rev shown of l :: _ => l | [] => ""
          val (body, given) =
            case (String.isPrefix "RUNE-BIG " line, split line) of
              (true, SOME bc) => bc
            | _ => raise Refused ("run.sh ended without its summary line: " ^ screen)
          val () = if check body = given then ()
                   else raise Refused ("the line's check characters are wrong: " ^ line)
          (* the line without "RUNE-BIG VERSION " *)
          val got = case String.fields (fn c => c = #" ") body of
                      _ :: _ :: rest => String.concatWith " " rest
                    | _ => body
        in
          if got = want then (say ("test-airgap-kit: " ^ line ^ "\n"); OS.Process.success)
          else
            (complain ("test-airgap-kit: the summary is not the expected one (" ^ expected ^ ")\n"
                       ^ "  expected: " ^ want ^ "\n  got:      " ^ got ^ "\n  the cases that did not pass:\n"
                       ^ String.concat (List.map (fn l => "    " ^ l ^ "\n")
                                          (List.filter (fn l => String.isPrefix "FAIL " l orelse String.isPrefix "SKIP " l) shown))
                       ^ "  every case's command, status and output: " ^ work ^ "/run/run.log\n");
             OS.Process.failure)
        end
    end

  fun checkLine line =
    case split line of
      NONE => (complain ("check-line: no \" #cc\" at the end of: " ^ line ^ "\n"); OS.Process.failure)
    | SOME (body, given) =>
        if check body = given then (say ("check ok: " ^ given ^ "\n"); OS.Process.success)
        else (say ("check differs: the line has " ^ given ^ ", its text gives " ^ check body ^ " (a slip in copying?)\n");
              OS.Process.failure)

  fun main args =
    (case args of
       "make" :: rest => make rest
     | ["test", kit, expected, work] => test (kit, expected, work)
     | ["check-line", line] => checkLine line
     | _ => (complain "usage: kit make OPTIONS | kit test KIT.tar.gz EXPECTED WORKDIR | kit check-line LINE\n";
             OS.Process.failure))
    handle Refused why => (complain ((case args of "test" :: _ => "test-airgap-kit: " | "make" :: _ => "make-kit: " | _ => "kit: ") ^ why ^ "\n");
                           OS.Process.failure)
end

val () = OS.Process.exit (AirgapKit.main (CommandLine.arguments ()))
