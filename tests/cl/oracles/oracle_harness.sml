(* Differential oracle harness for rlisp (M1, M11-M28).
   Runs ANSI Common Lisp test programs on external reference implementations:
     - sbcl 2.2.9 (sbcl --noinform --non-interactive --load FILE)
     - clisp 2.49.93 (clisp -ansi -q -norc FILE)
     - ecl 21.2.1 (optional third oracle, gated by Test.requires: ecl -norc -shell FILE)

   Enforces explicit timeouts and cleans up all temporary files. *)
structure ClOracle =
struct
  datatype oracle =
      Sbcl
    | ClispAnsi
    | Ecl

  type run_result = {
    code : int,
    ok : bool,
    stdout : string,
    stderr : string
  }

  fun oracleName (o_ : oracle) : string =
    case o_ of
      Sbcl => "sbcl"
    | ClispAnsi => "clisp(-ansi)"
    | Ecl => "ecl"

  fun oracleExe (o_ : oracle) : string =
    case o_ of
      Sbcl => "sbcl"
    | ClispAnsi => "clisp"
    | Ecl => "ecl"

  fun shellQuote (s : string) : string =
    let
      fun esc #"'" = "'\\''"
        | esc c = String.str c
    in
      "'" ^ String.translate esc s ^ "'"
    end

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isWs (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if j <= i then "" else String.substring (s, i, j - i)
    end

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end
    handle IO.Io _ => ""

  fun writeFile (p : string, content : string) : unit =
    let val outs = TextIO.openOut p in
      TextIO.output (outs, content);
      TextIO.closeOut outs
    end

  fun mkTempDir (tag : string) : string =
    let
      val base = OS.FileSys.tmpName () ^ "." ^ tag
      val () = (OS.FileSys.remove base) handle OS.SysErr _ => ()
      val () = OS.FileSys.mkDir base
    in
      base
    end

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ shellQuote dir))

  fun hasExe (exe : string) : bool =
    OS.Process.isSuccess (OS.Process.system ("command -v " ^ shellQuote exe ^ " >/dev/null 2>&1"))

  fun buildCmd (o_ : oracle, file : string) : string =
    let val qf = shellQuote file in
      case o_ of
        Sbcl => "sbcl --noinform --non-interactive --load " ^ qf
      | ClispAnsi => "clisp -ansi -q -norc " ^ qf
      | Ecl => "ecl -norc -shell " ^ qf
    end

  fun runFile (o_ : oracle, file : string, workDir : string, timeoutSec : int) : run_result =
    let
      val outF = OS.Path.joinDirFile {dir = workDir, file = "oracle_stdout.txt"}
      val errF = OS.Path.joinDirFile {dir = workDir, file = "oracle_stderr.txt"}
      val cmd =
        "timeout -k 2 " ^ Int.toString timeoutSec ^ " " ^ buildCmd (o_, file)
        ^ " </dev/null >" ^ shellQuote outF ^ " 2>" ^ shellQuote errF
      val status = OS.Process.system cmd
      val ok = OS.Process.isSuccess status
      val code =
        case Posix.Process.fromStatus status of
          Posix.Process.W_EXITED => 0
        | Posix.Process.W_EXITSTATUS w => Word8.toInt w
        | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
        | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
    in
      {code = code, ok = ok, stdout = readFile outF, stderr = readFile errF}
    end

  fun runSource (o_ : oracle, src : string, timeoutSec : int) : run_result =
    let
      val dir = mkTempDir "cl_oracle"
      val file = OS.Path.joinDirFile {dir = dir, file = "prog.lisp"}
      val () = writeFile (file, src)
    in
      (runFile (o_, file, dir, timeoutSec)) before rmTree dir
    end

  fun assertAgree (label : string, results : (oracle * run_result) list) : unit =
    case results of
      [] => ()
    | (o0, r0) :: rest =>
        let
          val refOut = trim (#stdout r0)
        in
          Expect.that (label ^ ":" ^ oracleName o0 ^ " exits 0", #ok r0);
          List.app (fn (oi, ri) =>
            (Expect.that (label ^ ":" ^ oracleName oi ^ " exits 0", #ok ri);
             Expect.eq (fn s => s) (label ^ ":" ^ oracleName oi ^ " == " ^ oracleName o0,
               refOut, fn () => trim (#stdout ri))))
            rest
        end
end
