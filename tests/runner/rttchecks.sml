(* The tests of rtt (docs/rtt.md; docs/plans/language/rtt.md), beside the
   suites of its libraries (tests/lib/language/{cic,lean,rocq,box}, which
   tests/runner/tools.sml lists with the tag test-rtt):
     - rtt/driver: the commands and their options, the report, the exit codes.
     - rtt/limits: a check that passes a limit is *out of resources*.
     - rtt/check-alone: `rtt check` names nothing of Box, of an eraser or of
       the compiler (the roadmap's D1), and what it does name is listed.
     - rtt/check-alone-faults: planted ones, each refused. *)
structure RttChecks =
struct
  structure S = Sh

  val heapLimit = "536870912"

  fun need (ok, why) = if ok then () else raise Fail why

  (* `name`'s checks, a failure being the text of a Fail. *)
  fun test name body =
    (body (); S.say ("PASS " ^ name ^ "\n"))
    handle Fail why => S.say ("FAIL " ^ name ^ ": " ^ why ^ "\n")

  (* A directory of this run's own, empty. *)
  fun directory name =
    let val dir = S.run ^ "/rtt/" ^ name
    in S.rmTree dir; S.mkdirs dir; dir
    end

  (* A program run to its end: its status, its output and its errors. *)
  fun run dir cmd =
    let
      val out = dir ^ "/out"
      val err = dir ^ "/err"
      val status = S.exec {cmd = cmd, dir = NONE, stdin = "", stdout = out, stderr = err, timeout = 100}
    in
      {status = status, out = S.read out, err = S.read err}
    end

  (* ---- The driver ---- *)

  fun driver () =
    let
      val dir = directory "driver"
      val export = dir ^ "/a.ndjson"
      val () = S.write (export, "{\"meta\":{\"format\":{\"version\":\"3.2.0\"}}}\n")
      val vo = dir ^ "/a.vo"
      (* 90301 = 1 * 65536 + 96 * 256 + 189 *)
      val () = S.write (vo, "Coq!\000\001\096\189 and the rest")
      val oldVo = dir ^ "/old.vo"
      val () = S.write (oldVo, "Coq!\000\001\096\188 and the rest")
      val shortVo = dir ^ "/short.vo"
      val () = S.write (shortVo, "Coq!\000\001")
      val ast = dir ^ "/a.ast"
      val () = S.write (ast, "(Untyped () None)\n")
      val other = dir ^ "/a.txt"
      val () = S.write (other, "neither\n")

      fun rtt args = run dir ("bin/rtt" :: args)
      fun shown args = "rtt " ^ String.concatWith " " args
      (* The status, the first line of the output and a part of the rest. *)
      fun says (args, code, first, part) =
        let
          val {status, out, err} = rtt args
          val got = case S.lines out of l :: _ => l | [] => ""
        in
          need (status = code, shown args ^ ": status " ^ Int.toString status ^ " and not " ^ Int.toString code
                               ^ " (" ^ err ^ ")");
          need (got = first, shown args ^ ": the first line is " ^ got ^ " and not " ^ first);
          need (String.isSubstring part out, shown args ^ ": the output lacks: " ^ part);
          need (err = "", shown args ^ ": errors: " ^ err)
        end
      (* No verdict: status 4, nothing on the output, the reason on the errors. *)
      fun refuses (args, why) =
        let val {status, out, err} = rtt args
        in
          need (status = 4, shown args ^ ": status " ^ Int.toString status ^ " and not 4");
          need (out = "", shown args ^ ": it printed: " ^ out);
          need (String.isPrefix ("rtt: " ^ why) err, shown args ^ ": errors: " ^ err)
        end
    in
      says (["--help"], 0, "usage: rtt check [OPTION...] FILE", "4 when there is none");
      says (["check", "--help"], 0, "usage: rtt check [OPTION...] FILE", "");
      let val {status, out, ...} = rtt ["--version"]
      in
        need (status = 0 andalso String.isPrefix "rtt " out, "rtt --version: " ^ out);
        need (String.isSubstring "\nLean 4.38.0-rc1, export formats 3.1.0 and 3.2.0\nRocq 9.3.1, .vo files of version 90301\n" out,
              "rtt --version does not print the pins: " ^ out)
      end;
      says (["check", export], 2, "declined", "  rules       Lean 4.38.0-rc1\n");
      says (["check", vo], 2, "declined", "  rules       Rocq 9.3.1\n");
      says (["check", "--memory", "64", vo, "--time", "10"], 2, "declined", "  rules       Rocq 9.3.1\n");
      let val {status, out, err} = rtt ["check", "--json", vo]
      in
        need (status = 2 andalso err = "" andalso length (S.lines out) = 1
              andalso String.isPrefix "{\"verdict\":\"declined\",\"exitCode\":2," out,
              "rtt check --json: " ^ out)
      end;
      says (["check", oldVo], 2, "declined",
            "  because     the file was written by Rocq 9.3.0 (90300), and rtt reads those of Rocq 9.3.1 (90301) alone\n");
      says (["check", shortVo], 2, "declined",
            "  because     the file does not say which version of Rocq wrote it, "
            ^ "and rtt reads those of Rocq 9.3.1 (90301) alone\n");
      says (["compile", export], 2, "declined", "Lean");
      says (["compile", vo, "-o", dir ^ "/a.rbc"], 2, "declined", "Rocq");
      says (["compile", ast], 2, "declined", "Peregrine");
      need (not (S.exists (dir ^ "/a.rbc")), "rtt compile wrote a program");
      refuses ([], "no command is given");
      refuses (["prove", export], "there is no command prove");
      refuses (["check"], "check: no file is given");
      refuses (["check", export, vo], "check: one file at a time");
      refuses (["check", "--fast", export], "check: there is no option --fast");
      app (fn args => refuses ("check" :: args, "check: --memory needs a number of MiB, 1 to 1073741824"))
          [["--memory"], [export, "--memory"], ["--memory", export], ["--memory", "0", export],
           ["--memory", "~1", export], ["--memory", "1073741825", export], ["--memory", "", export],
           ["--memory", "99999999999999999999", export]];
      refuses (["check", export, "--time", "1.5"], "check: --time needs a number of seconds, 1 to 1073741824");
      refuses (["compile", export, "-o"], "compile: -o needs a file");
      refuses (["check", dir ^ "/none"], dir ^ "/none: No such file or directory");
      refuses (["check", other], other ^ " is neither");
      refuses (["check", ast], ast ^ " is neither");
      refuses (["compile", other], other ^ " is no export")
    end

  (* An output that cannot be written is no verdict either. *)
  fun outputLost () =
    let val {status, ...} = run (directory "output-lost") ["/bin/sh", "-c", "bin/rtt --version > /dev/full"]
    in need (not (S.exists "/dev/full") orelse status = 4, "status " ^ Int.toString status ^ " and not 4")
    end

  (* ---- The limits (D11) ----

     A program of its own: `rtt check` as it is, on a kernel of
     tests/rtt/limits that takes without end what the file asks it to. *)

  fun limits () =
    let
      val dir = directory "limits"
      fun copy from f = S.write (dir ^ "/" ^ f, S.read (from ^ "/" ^ f))
      val () = app (copy "src/rtt") ["check.build", "check_rocq.sml", "check.sml", "options.sml"]
      val () = app (copy "tests/rtt/limits") ["limits.build", "check_lean.sml", "main.sml"]
      val program = dir ^ "/limits.rbc"
      val {status, err, ...} = run dir ["bin/rune", "--build", dir ^ "/limits.build", "-o", program]
      val () = need (status = 0, "the program does not compile: " ^ err)
      val file = dir ^ "/a.ndjson"
      (* its own limits are well above those that the check is given *)
      fun check (takes, options) =
        (S.write (file, "{\"meta\":{\"format\":{\"version\":\"3.2.0\"}}}\n" ^ takes ^ "\n");
         run dir (["bin/runevm", "--heap-limit", heapLimit, "--stack-size", "16777216", program, "check", file] @ options))
      fun ends (takes, options, why) =
        let
          fun one (takes, because, rest) =
            let val {status, out, err} = check (takes, options)
            in
              need (status = 3 andalso err = "" andalso
                    out = "out of resources\n" ^ rest ("  because     " ^ because ^ why ^ "\n"),
                    takes ^ ": status " ^ Int.toString status ^ ", " ^ out ^ err)
            end
        in
          (* within a declaration, which the kernel reports, and outside of one, which it does not *)
          one (takes, "Nat.add: ", fn because =>
                 "  files       none\n  rules       Lean 4.38.0-rc1\n" ^ because
                 ^ "  checked     3 declarations\n  unchecked   the rest\n");
          one ("outside: " ^ takes, "", fn because =>
                 "  files       " ^ file ^ "\n  rules       Lean 4.38.0-rc1\n" ^ because
                 ^ "  unchecked   whatever was left when the check ended\n")
        end
      fun noAnswer takes =
        let val {status, out, err} = check (takes, [])
        in need (status = 4 andalso out = "" andalso err <> "", takes ^ ": status " ^ Int.toString status ^ ", " ^ out ^ err)
        end
    in
      let val {status, out, ...} = check ("a little", ["--memory", "64", "--time", "60"])
      in need (status = 2 andalso String.isPrefix "declined\n" out, "within its limits: " ^ out)
      end;
      ends ("memory", ["--memory", "16"], "the limit on memory, 16 MiB, was reached");
      ends ("time", ["--time", "1"], "the limit on time, 1 s, was reached");
      ends ("stack", [], "the limit on the stack was reached");
      ends ("identities", [], "there are more than 50000 values or terms");
      ends ("terms", [], "the store of terms is full");
      ends ("size", [], "something was too large to make");
      let val {status, out, ...} = check ("stack", ["--json"])
      in
        need (status = 3 andalso String.isPrefix "{\"verdict\":\"out of resources\",\"exitCode\":3," out
              andalso String.isSubstring "\"reasons\":[{\"declaration\":\"Nat.add\",\"why\":\"the limit on the stack was reached\"}]" out,
              "--json: " ^ out)
      end;
      app noAnswer ["fault", "outside: fault", "accept", "outside: accept"]
    end

  (* ---- Checking stands alone (D1) ----

     The checking command has a build file of its own, src/rtt/check.build.
     The compiler says what a compile of it alone would load, from the names
     that its files use and that those files use in turn, as it does for every
     compile (rune --basis-deps); the plan says which files are the program's
     own (rune --plan). *)

  (* The libraries that checking may name. This is the trusted base, so a line
     more here is a decision: what is it, and why does a kernel need it? *)
  val allowed = ["basis", "collections", "language/cic", "language/lean", "language/rocq"]

  (* The folders of those that compiling has in them, and checking has not. *)
  val compiling = ["erase", "runtime"]

  (* What is wrong with a file that is loaded, if anything is. A file of the
     Basis Library has no folder in the compiler's list; every other one of a
     library is `.../lib/LIBRARY/...`. *)
  fun wrongFile file =
    let
      val arcs = String.fields (fn c => c = #"/") file
      fun afterLib arcs = case arcs of "lib" :: rest => rest | _ :: rest => afterLib rest | [] => []
      val inLib = afterLib arcs
      fun under lib =
        let val l = String.fields (fn c => c = #"/") lib
        in List.length inLib > List.length l andalso List.take (inLib, List.length l) = l
        end
    in
      if List.length arcs = 1 then NONE
      else if not (List.exists under allowed) then SOME (file ^ " is of no library that checking may name")
      else if List.exists (fn a => List.exists (fn c => c = a) compiling) inLib
      then SOME (file ^ " belongs to compiling")
      else NONE
    end

  (* What is wrong with a unit of the program itself. *)
  fun wrongUnit home unit =
    if String.isPrefix (home ^ "/") (OS.Path.mkCanonical unit) then NONE
    else SOME (unit ^ " is a unit of " ^ home ^ "/check.build from outside " ^ home)

  (* The program's own units. Those of a library, all it has whether they are
     loaded or not, are named LIBRARY:FILE. *)
  fun unitsOf plan =
    List.mapPartial (fn l =>
                       case String.tokens Char.isSpace l of
                         "unit" :: name :: path :: _ => if Char.contains name #":" then NONE else SOME path
                       | _ => NONE)
                    (S.lines plan)

  fun rune (dir, args) =
    let val {status, out, err} = run dir ("bin/rune" :: args)
    in
      need (status = 0, "rune " ^ String.concatWith " " args ^ ": " ^ err);
      out
    end

  (* What is wrong with the checking command whose build file is in `home`. *)
  fun wrongs dir home =
    let
      val build = home ^ "/check.build"
      val _ = rune (dir, ["--typecheck-only", "--build", build])
    in
      List.mapPartial wrongFile (S.lines (rune (dir, ["--basis-deps", "--build", build])))
      @ List.mapPartial (wrongUnit home) (unitsOf (rune (dir, ["--plan", build])))
    end

  fun checkAlone () =
    let
      val dir = directory "check-alone"
      val loaded = S.lines (rune (dir, ["--basis-deps", "--build", "src/rtt/check.build"]))
      fun loads file = List.exists (String.isSuffix file) loaded
      (* a list that lost the libraries would find nothing wrong *)
      val () = need (loads "lib/language/cic/verdict.sml" andalso loads "lib/language/lean/lean_export.sml"
                     andalso loads "lib/language/rocq/rocq_vo.sml",
                     "rune --basis-deps no longer lists what the checking command loads")
      val wrong = wrongs dir "src/rtt"
      val () = need (null wrong, String.concatWith "; " wrong)
      (* and rtt is made of that same build file *)
      val plan = S.read "rtt.plan"
      val ours = unitsOf (rune (dir, ["--plan", "src/rtt/check.build"]))
      fun checking u = String.isPrefix "src/rtt/check" u
    in
      need (String.isSubstring "input src/rtt/check.build " plan, "rtt.build does not use src/rtt/check.build");
      need (List.filter checking (unitsOf plan) = ours, "rtt.build has a unit of checking that check.build has not")
    end

  fun checkAloneFaults () =
    let
      val dir = directory "check-alone-faults"
      val home = dir ^ "/rtt"
      val files = ["check.build", "check_lean.sml", "check_rocq.sml", "check.sml"]
      fun plant changes =
        (S.rmTree home; S.mkdirs home;
         app (fn f =>
                let
                  val text = S.read ("src/rtt/" ^ f)
                  val text = case List.find (fn (g, _) => g = f) changes of
                      SOME (_, change) => change text
                    | NONE => text
                in S.write (home ^ "/" ^ f, text)
                end) files)
      val namesBox = ("check_lean.sml", fn t => t ^ "\nval _ = PeregrineAst.recognise\n")
      fun libraries more = ("check.build", fn t =>
        let val (before', rest) = Substring.position "libraries " (Substring.full t)
        in Substring.string before' ^ "libraries " ^ more ^ " " ^ Substring.string (Substring.triml 10 rest)
        end)
      fun refused (what, wrong) =
        need (List.exists (String.isSubstring what) wrong, "nobody refused " ^ what)

      val () = plant []
      val () = need (null (wrongs dir home), "a copy without a fault is refused")
      val () = need (length (unitsOf (rune (dir, ["--plan", home ^ "/check.build"]))) = 3,
                     "rune --plan no longer lists the program's own units")
      val () = plant [libraries "language/box", namesBox]
      val () = refused ("lib/language/box/peregrine_ast.sml", wrongs dir home)
      (* without the library the name is unknown, and nothing hides that *)
      val () = plant [namesBox]
      val hidden = (ignore (wrongs dir home); true) handle Fail _ => false
      val () = need (not hidden, "a name of Box without its library passed")
      val () = plant [("check.build", fn t => t ^ "files ../outside.sml end\n")]
      val () = S.write (dir ^ "/outside.sml", "structure Outside = struct end\n")
      val () = refused ("outside.sml", wrongs dir home)
    in
      refused ("belongs to compiling", List.mapPartial wrongFile ["bin/../lib/language/lean/erase/erase.sml"]);
      refused ("no library", List.mapPartial wrongFile ["bin/../lib/compiler/core/mid.sml"]);
      refused ("no library", List.mapPartial wrongFile ["bin/../lib/language/leaner/x.sml"])
    end

  (* ---- The jobs ---- *)

  fun command args =
    case args of
      ["rtt-driver"] => SOME (fn () => (test "rtt/driver" driver; test "rtt/driver: output lost" outputLost))
    | ["rtt-limits"] => SOME (fn () => test "rtt/limits" limits)
    | ["rtt-check-alone"] => SOME (fn () => test "rtt/check-alone" checkAlone)
    | ["rtt-check-alone-faults"] => SOME (fn () => test "rtt/check-alone-faults" checkAloneFaults)
    | _ => NONE

  fun job (name, needs) =
    Test.needs needs (Test.it name
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test rtt-" ^ name],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 120, cap = 0, cpus = 1,
       memory = 300, pools = [], exclusive = false, after = [], judge = S.failLines})

  fun tree () : Run.command Test.tree =
    Test.tag "check" (Test.tag "test-rtt" (Test.tag "component:rtt"
      (Test.describe "rtt"
         [job ("driver", ["bin/rtt", "bin/runevm"]),
          job ("limits", ["bin/rune", "bin/runevm"]),
          job ("check-alone", ["bin/rune", "bin/runevm"]),
          job ("check-alone-faults", ["bin/rune", "bin/runevm"])])))
end
