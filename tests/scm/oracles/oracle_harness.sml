(* Differential oracle harness for rscheme (M3, M13, M17, M23, M25).
   Runs Scheme test programs on external reference implementations:
     - chezscheme 9.5.8 (R6RS --program + R5RS -q --script)
     - plt-r5rs (Racket 8.10 strict R5RS)
     - plt-r6rs (Racket 8.10 strict explicit-phasing R6RS)
     - guile 3.0.9 (R5RS, --r6rs, --r7rs)
     - chibi-scheme 0.9.1 (optional strict R7RS-small, gated by Test.requires)

   Enforces explicit timeouts and cleans up all temporary files. *)
structure ScmOracle =
struct
  datatype oracle =
      ChezR5rs
    | ChezR6rs
    | PltR5rs
    | PltR6rs
    | GuileR5rs
    | GuileR6rs
    | GuileR7rs
    | ChibiR7rs

  type run_result = {
    code : int,
    ok : bool,
    stdout : string,
    stderr : string
  }

  fun oracleName (o_ : oracle) : string =
    case o_ of
      ChezR5rs => "chezscheme(r5rs)"
    | ChezR6rs => "chezscheme(r6rs)"
    | PltR5rs => "plt-r5rs"
    | PltR6rs => "plt-r6rs"
    | GuileR5rs => "guile(r5rs)"
    | GuileR6rs => "guile(r6rs)"
    | GuileR7rs => "guile(r7rs)"
    | ChibiR7rs => "chibi-scheme(r7rs)"

  fun oracleExe (o_ : oracle) : string =
    case o_ of
      ChezR5rs => "chezscheme"
    | ChezR6rs => "chezscheme"
    | PltR5rs => "plt-r5rs"
    | PltR6rs => "plt-r6rs"
    | GuileR5rs => "guile"
    | GuileR6rs => "guile"
    | GuileR7rs => "guile"
    | ChibiR7rs => "chibi-scheme"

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
        ChezR5rs => "chezscheme -q --script " ^ qf
      | ChezR6rs => "chezscheme --program " ^ qf
      | PltR5rs => "plt-r5rs " ^ qf
      | PltR6rs => "plt-r6rs " ^ qf
      | GuileR5rs => "guile --no-auto-compile -q " ^ qf
      | GuileR6rs => "guile --no-auto-compile -q --r6rs " ^ qf
      | GuileR7rs => "guile --no-auto-compile -q --r7rs " ^ qf
      | ChibiR7rs => "chibi-scheme " ^ qf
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
      val dir = mkTempDir "scm_oracle"
      val file = OS.Path.joinDirFile {dir = dir, file = "prog.scm"}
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
