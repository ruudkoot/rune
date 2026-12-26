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

  (* A program run to its end: its status, its output and its errors. One that
     compiles takes seconds, and minutes on a machine with much else to do. *)
  fun run dir cmd =
    let
      val out = dir ^ "/out"
      val err = dir ^ "/err"
      val status = S.exec {cmd = cmd, dir = NONE, stdin = "", stdout = out, stderr = err, timeout = 300}
      val () = need (status <> 124, String.concatWith " " cmd ^ ": not done in 300 s")
    in
      {status = status, out = S.read out, err = S.read err}
    end

  (* ---- The driver ---- *)

  (* An export: an axiom A, a theorem t and a definition d. *)
  fun exportOf format =
    ["{\"meta\":{\"exporter\":{\"name\":\"lean4export\",\"version\":\"" ^ format ^ "\"},\"format\":{\"version\":\"" ^ format
     ^ "\"},\"lean\":{\"githash\":\"h\",\"version\":\"4.38.0-rc1\"}}}",
     "{\"in\":1,\"str\":{\"pre\":0,\"str\":\"A\"}}",
     "{\"in\":2,\"str\":{\"pre\":0,\"str\":\"t\"}}",
     "{\"in\":3,\"str\":{\"pre\":0,\"str\":\"d\"}}",
     "{\"il\":1,\"succ\":0}",
     "{\"ie\":0,\"sort\":1}",
     "{\"bvar\":0,\"ie\":1}",
     "{\"axiom\":{\"isUnsafe\":false,\"levelParams\":[],\"name\":1,\"type\":0}}",
     "{\"ie\":2,\"lam\":{\"binderInfo\":\"default\",\"body\":1,\"name\":1,\"type\":0}}",
     "{\"app\":{\"arg\":0,\"fn\":2},\"ie\":3}",
     "{\"ie\":4,\"natVal\":\"4294967296\"}",
     "{\"thm\":{\"all\":[2],\"levelParams\":[],\"name\":2,\"type\":0,\"value\":3}}",
     "{\"def\":{\"all\":[3],\"hints\":\"abbrev\",\"levelParams\":[],\"name\":3,\"safety\":\"safe\",\"type\":0,\"value\":2}}"]

  fun linesOf ls = String.concat (map (fn l => l ^ "\n") ls)

  (* What it holds, worked out by hand. The terms 0 to 4 are written out as
     trees of 1, 1, 3, 5 and 1 nodes. In use are 0 and 1 at A, all five at t,
     and 0 and 2 at d; and 0, 1 and 2 are under a type or under d's value. *)
  val census =
    ["names 4", "levels 2", "expressions 5", "declarations 3", "axioms 1", "definitions 1", "theorems 1",
     "opaques 0", "quotients 0", "inductive-blocks 0", "mutual-blocks 0", "nested-blocks 0", "constructors 0",
     "recursors 0", "rules 0", "var-expressions 1", "sort-expressions 1", "const-expressions 0",
     "app-expressions 1", "lam-expressions 1", "pi-expressions 0", "let-expressions 0", "proj-expressions 0",
     "nat-expressions 1", "str-expressions 0", "bytes-expressions 0", "expressions-before-theorems 3",
     "expressions-needed-later 3", "most-in-use 5 2", "most-new 3 t", "tree-size 1.100E1",
     "largest-tree 5.000E0 t", "deepest-binders 1 t", "largest-variable 0", "largest-level 2",
     "largest-natural-bits 33", "naturals-from-32-bits 1", "declarations-with-new-below-2^0 1",
     "declarations-with-new-below-2^2 2"]

  (* `Definition kind := Prop.` and nothing else: `Prop` and its type. *)
  val censusOfThat =
    ["libraries 1", "assumptions 0", "definitions 1", "opaque-constants 0", "primitives 0", "inductive-blocks 0",
     "mutual-blocks 0", "coinductive-blocks 0", "template-blocks 0", "types 0", "constructors 0",
     "primitive-records 0", "polymorphic-declarations 0", "without-guard-check 0", "without-positivity-check 0",
     "without-universe-check 0", "modules 0", "functors 0", "module-types 0", "levels 0", "level-constraints 0",
     "qualities 0", "proofs 0", "missing-proofs 0", "terms 2", "rel-terms 0", "var-terms 0", "meta-terms 0",
     "evar-terms 0", "sort-terms 2", "cast-terms 0", "prod-terms 0", "lambda-terms 0", "letin-terms 0",
     "app-terms 0", "const-terms 0", "ind-terms 0", "construct-terms 0", "case-terms 0", "fix-terms 0",
     "cofix-terms 0", "proj-terms 0", "int-terms 0", "float-terms 0", "string-terms 0", "array-terms 0"]

  fun driver () =
    let
      val dir = directory "driver"
      val export = dir ^ "/a.ndjson"
      val () = S.write (export, linesOf (exportOf "3.2.0"))
      val wrong = dir ^ "/wrong.ndjson"
      val () = S.write (wrong, linesOf (exportOf "3.2.0" @ ["{\"ie\":4,\"sort\":0}"]))
      val cut = dir ^ "/cut.ndjson"
      val () = S.write (cut, let val t = linesOf (exportOf "3.2.0") in String.substring (t, 0, size t - 9) end)
      val large = dir ^ "/large.ndjson"
      val forty = CharVector.tabulate (40000, fn _ => #"x")
      val newer = dir ^ "/newer.ndjson"
      val () = S.write (newer, linesOf (exportOf "4.0.0"))
      val vo = dir ^ "/a.vo"
      (* 90301 = 1 * 65536 + 96 * 256 + 189, and no list of segments at the end *)
      val () = S.write (vo, "Coq!\000\001\096\189\000\000\000\000\000\000\000\016\000\000\000\000")
      val small = "tests/rtt/rocq/small"
      val that = small ^ "/That.vo"
      val this = small ^ "/This.vo"
      val roots = ["-Q", small, "Small"]
      val alone = ", and this reads those of Rocq 9.3.1 (90301) alone\n"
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
      app (fn check =>
             (says (check @ [wrong], 1, "rejected",
                    "  because     line 14: expression 4 is given where 5 is due\n");
              says (check @ [cut], 1, "rejected", "  because     line 13, column ");
              says (check @ [newer], 2, "declined", "  because     line 1: the format is 4.0.0, and ")))
          [["check"], ["check", "--read-only"]];
      says (["check", "--read-only", export], 2, "declined",
            "  because     nothing is checked with --read-only\n  unchecked   every declaration\n" ^ linesOf census);
      app (fn check =>
             (says (check @ [vo], 1, "rejected", "  because     " ^ vo ^ ": it has no segment summary\n");
              says (check @ [that], 2, "declined", "  files       " ^ that ^ "\n  rules       Rocq 9.3.1\n");
              says (check @ roots @ [this], 2, "declined",
                    "  files       " ^ that ^ "\n              " ^ this ^ "\n  rules       Rocq 9.3.1\n");
              says (check @ ["-R", small, "Other", this], 2, "declined",
                    "  because     the library Small.That, which Small.This requires, is in none of the directories");
              says (check @ [small ^ "/Rules.vo"], 2, "declined", "a symbol of rewrite rules, in turn\n");
              says (check @ [oldVo], 2, "declined",
                    ": it was written by Rocq 9.3.0 (90300)" ^ alone);
              says (check @ [shortVo], 2, "declined",
                    ": it does not say which version of Rocq wrote it" ^ alone)))
          [["check"], ["check", "--read-only"]];
      says (["check", "--read-only", that], 2, "declined",
            "  because     nothing is checked with --read-only\n  unchecked   every declaration\n"
            ^ linesOf censusOfThat);
      (* 12 MB of strings, each in a line of its own and alive to the end *)
      S.write (large, linesOf (List.take (exportOf "3.2.0", 1)
                               @ List.tabulate (300, fn i => "{\"ie\":" ^ Int.toString i ^ ",\"strVal\":\"" ^ forty ^ "\"}")));
      app (fn check =>
             says (check @ ["--memory", "2", large], 3, "out of resources",
                   "  because     the limit on memory, 2 MiB, was reached\n  unchecked   every declaration\n"))
          [["check"], ["check", "--read-only"]];
      refuses (["check", "--json", "--read-only", export], "check: --read-only prints for people alone");
      says (["check", "--memory", "64", that, "--time", "10"], 2, "declined", "  rules       Rocq 9.3.1\n");
      let val {status, out, err} = rtt ["check", "--json", that]
      in
        need (status = 2 andalso err = "" andalso length (S.lines out) = 1
              andalso String.isPrefix "{\"verdict\":\"declined\",\"exitCode\":2," out,
              "rtt check --json: " ^ out)
      end;
      says (["compile", export], 2, "declined", "Lean");
      says (["compile", vo, "-o", dir ^ "/a.rbc"], 2, "declined", "Rocq");
      says (["compile", ast], 2, "declined", "Peregrine");
      need (not (S.exists (dir ^ "/a.rbc")), "rtt compile wrote a program");
      refuses ([], "no command is given");
      refuses (["prove", export], "there is no command prove");
      refuses (["check"], "check: no file is given");
      refuses (["check", export, vo], "check: one file at a time");
      refuses (["check", that, "-Q", small], "check: -Q needs a directory and the name of its libraries");
      refuses ("check" :: roots @ [export], export ^ " is an export of Lean, which requires no library");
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
  val allowed =
    ["basis", "collections", "language/cic", "language/lean", "language/rocq",
      (* JsonLines, which reads the lines of an export, and what it knows UTF-8 by *)
      "json", "unicode",
      (* the values that a .vo is made of, and the digests of its segments *)
      "ocamlmarshal", "digest"]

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
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 600, cap = 0, cpus = 1,
       memory = 300, pools = [], exclusive = false, after = [], judge = S.failLines})

  fun tree () : Run.command Test.tree =
    Test.tag "check" (Test.tag "test-rtt" (Test.tag "component:rtt"
      (Test.describe "rtt"
         [job ("driver", ["bin/rtt", "bin/runevm"]),
          job ("limits", ["bin/rune", "bin/runevm"]),
          job ("check-alone", ["bin/rune", "bin/runevm"]),
          job ("check-alone-faults", ["bin/rune", "bin/runevm"])])))
end
