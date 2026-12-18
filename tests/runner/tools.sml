(* The tools' suites on the runner (docs/plans/unit-testing.md, M10): what
   tests/ir/run-ir-tests.sh, tests/doc/run-doc-tests.sh,
   tests/lib/run-lib-tests.sh, tests/flexrec/run.sh, bin/rune-scenarios units,
   tests/compiler/run-tests.py, tests/runtime/run-limits.py and
   tests/runtime/run-gc-log.py did, a job for each case where the cases are
   apart, each a command of bin/rune-test that prints a line FAIL for what
   it finds. `--accept` (RUNE_TEST_ACCEPT) writes the expected files of the
   IR's dumps and of the documentation's tests, as their --update did.

   tests/deps, tests/dynamic, tests/buildfile and tests/install are
   scenarios whose steps build on one another, written in the shell with
   their sources: each is a job that runs its script. *)
structure Tools =
struct
  open Sh

  val accepting = env ("RUNE_TEST_ACCEPT", "") = "1"
  fun fail s = say ("FAIL " ^ s ^ "\n")
  fun contains (f, text) = String.isSubstring text (read f)
  fun hasLine (f, prefix) = List.exists (fn l => String.isPrefix prefix l) (lines (read f))
  (* the PASS and FAIL check of the suites: a line PASS and no line FAIL *)
  fun passes f = hasLine (f, "PASS") andalso not (hasLine (f, "FAIL"))
  fun noFail f = not (hasLine (f, "FAIL"))
  fun first ext l = case lines (read l) of x :: _ => x | [] => ""

  (* ---- tests/ir *)
  (* A program of Mid's text that runs (the haskell98 roadmap's M5): read
     alone, or after another file of tests/ir (`after FILE`), at each level
     to each bytecode, linted at level 3, and run on its VM -- the register
     bytecode interpreted and at tier 2 of the JIT -- each run printing and
     exiting as NAME.expected says: what it prints, then `status N`. *)
  fun irRun (n : string, src : string, how : string, f : string -> string) : unit =
    let
      val prior = case String.tokens Char.isSpace how of
                     ["alone"] => SOME []
                   | ["after", file] => SOME ["tests/ir/" ^ file]
                   | _ => NONE
      val expected = read ("tests/ir/" ^ n ^ ".expected")
      fun one (level, target, runs) =
        let
          val rbc = f ("." ^ level ^ "." ^ target ^ ".rbc")
          val code = exec {cmd = ["bin/rune", "--lint=3", "-" ^ level, "--target=" ^ target, "--read-mid", f ".full.mid", "-o", rbc],
                           dir = NONE, stdin = "", stdout = f ".compile", stderr = f ".compile", timeout = 300}
          fun run (vm, flags, way) =
            let
              val o' = f ("." ^ level ^ "." ^ target ^ "." ^ way)
              val status = exec {cmd = [vm] @ flags @ [rbc], dir = NONE, stdin = "", stdout = o' ^ ".out", stderr = o' ^ ".err",
                                 timeout = 120}
            in
              if read (o' ^ ".out") ^ "status " ^ Int.toString status ^ "\n" = expected then ()
              else fail ("ir." ^ n ^ ": at -" ^ level ^ " on " ^ target ^ " (" ^ way ^ ") printed " ^ firstLine (o' ^ ".out")
                         ^ ", status " ^ Int.toString status ^ ": " ^ firstLine (o' ^ ".err"))
            end
        in
          if code <> 0 then fail ("ir." ^ n ^ ": -" ^ level ^ " to " ^ target ^ " did not compile: " ^ firstLine (f ".compile"))
          else List.app run runs
        end
    in
      case prior of
        NONE => fail ("ir." ^ n ^ ": run: names neither alone nor after FILE")
      | SOME files =>
          (write (f ".full.mid", String.concat (List.map read (files @ [src])));
           List.app (fn level =>
                       (one (level, "registers", [("bin/runevm", ["--jit=off"], "interpreted"),
                                                  ("bin/runevm", ["--jit=all", "--jit-tier=2"], "tier2")]);
                        one (level, "stack", [("bin/runevm-stack", [], "stack")])))
                    ["O0", "O1", "O2"])
    end

  fun irOne src =
    let
      (* the name, without .sml or .mid *)
      val n = let val f = OS.Path.file src in if String.isSuffix ".mid" f then String.substring (f, 0, size f - 4) else basename src end
      val out = run ^ "/ir"
      val () = mkdirs out
      fun f ext = out ^ "/" ^ n ^ ext
      val line1 = case String.fields (fn c => c = #"\n") (read src) of l :: _ => l | [] => ""
      fun marker m = if String.isPrefix ("(* " ^ m ^ ": ") line1 andalso String.isSuffix " *)" line1
                     then SOME (String.substring (line1, size m + 5, size line1 - size m - 8)) else NONE
      (* a program of Mid's text made into bytecode too, as one in SML: without
         -o, --read-mid checks it and runs no pass after mid *)
      val input = if String.isSuffix ".mid" src then ["--read-mid", src, "-o", f ".rbc"] else ["--no-prelude", "-o", f ".rbc", src]
      (* at level 3, every stage's Mid read back: the tier of make check
         that lints deepest (docs/ir.md, Levels) *)
      fun rune flags = exec {cmd = ["bin/rune-stack", "--lint=3"] @ flags @ input, dir = NONE, stdin = "",
                             stdout = f ".out", stderr = f ".err", timeout = 0}
      val expected = "tests/ir/" ^ n ^ ".expected"
    in
      case (marker "fail", marker "dump") of
        (SOME msg, _) =>
          if rune [] = 0 then fail ("ir." ^ n ^ ": accepted, where it should stop with: " ^ msg)
          else if contains (f ".err", msg) then ()
          else fail ("ir." ^ n ^ ": stopped with: " ^ firstLine (f ".err"))
      | (NONE, SOME dump) =>
          if rune (String.tokens Char.isSpace dump) <> 0 then fail ("ir." ^ n ^ ": rune failed: " ^ firstLine (f ".err"))
          else if same (f ".out", expected) then ()
          else if accepting then (write (expected, read (f ".out")); say ("ACCEPTED " ^ expected ^ "\n"))
          else fail ("ir." ^ n ^ ": the dump differs from " ^ expected ^ ": " ^ difference (expected, f ".out"))
      | _ =>
          case marker "run" of
            SOME how => if String.isSuffix ".mid" src then irRun (n, src, how, f)
                        else fail ("ir." ^ n ^ ": run: only a program of Mid's text runs")
          | NONE => fail ("ir." ^ n ^ ": its first line names no dump")
    end

  (* ---- tests/doc *)
  fun sameDoc (what, got, want) =
    if same (got, want) then ()
    else if accepting then write (want, read got)
    else fail ("doc: " ^ what ^ " (diff " ^ want ^ " " ^ got ^ "): " ^ difference (want, got))

  (* where run-doc-tests.sh wrote, since a site's links to its sources are
     relative to where it is *)
  val docOut = "tests/out/doc"

  fun docOne n =
    let
      val out = docOut
      val () = mkdirs out
      val src = "tests/doc/" ^ n ^ ".sml"
      fun t ext = "tests/doc/" ^ n ^ ext
      fun o' ext = out ^ "/" ^ n ^ ext
      (* the options of runedoc beside --page and --dump-ir: NAME.args *)
      val extra = words (t ".args")
      (* the diagnostics: compared when expected, else there must be none *)
      fun diag (got, want) =
        if exists want then sameDoc (OS.Path.file want, got, want)
        else if size (read got) > 0 then fail ("doc: " ^ n ^ " printed diagnostics and has no " ^ OS.Path.file want ^ ": " ^ firstLine got)
        else ()
    in
      if exists (t ".ir") orelse exists (t ".diag") then
        (ignore (exec {cmd = ["bin/runedoc"] @ extra @ ["--dump-ir", src], dir = NONE, stdin = "", stdout = o' ".ir", stderr = o' ".diag", timeout = 0});
         if exists (t ".ir") then sameDoc (n ^ ".ir", o' ".ir", t ".ir") else ();
         diag (o' ".diag", t ".diag"))
      else ();
      if exists (t ".md") then
        (ignore (exec {cmd = ["bin/runedoc"] @ extra @ ["--page", src], dir = NONE, stdin = "", stdout = o' ".md", stderr = o' ".md.diag", timeout = 0});
         sameDoc (n ^ ".md", o' ".md", t ".md");
         diag (o' ".md.diag", t ".md.diag"))
      else ()
    end

  fun docLib n =
    let
      val out = docOut
      val () = mkdirs out
      val lib = "tests/doc/" ^ n ^ ".lib"
      fun t ext = "tests/doc/" ^ n ^ ".lib" ^ ext
      fun o' ext = out ^ "/" ^ n ^ ext
      val site = out ^ "/" ^ n ^ ".site"
      val suite = (if isDir (lib ^ "/tests") then ["--tests", lib ^ "/tests"] else [])
                  @ (if exists (lib ^ "/ANNOTATIONS") then ["--annotations", lib ^ "/ANNOTATIONS"] else [])
                  @ (if exists (lib ^ "/LAW-SKIPS") then ["--law-skips", lib ^ "/LAW-SKIPS"] else [])
      val where' = (if exists (lib ^ "/ABSOLUTE-LIBRARY") then ["--lib", "tests/doc", "--library", OS.FileSys.fullPath lib]
                    else if exists (lib ^ "/ON-BASIS") then ["--lib", "lib", "--library", "./tests/doc/" ^ n ^ ".lib"]
                    else ["--lib", "tests/doc", "--library", n ^ ".lib"])
                   @ (if exists (lib ^ "/BASIS-DOCS") then "--basis-docs" :: words (lib ^ "/BASIS-DOCS") else [])
      val () = rmTree site
      val _ = exec {cmd = ["bin/runedoc"] @ where' @ suite @ ["--out", site, "--title", n], dir = NONE, stdin = "", stdout = "",
                    stderr = o' ".lib.diag", timeout = 0}
      (* find . -type f | sort, in the C locale *)
      fun tree dir = List.concat (List.map (fn e => let val p = dir ^ "/" ^ e
                                                    in if isDir p then List.map (fn x => e ^ "/" ^ x) (tree p) else [e] end)
                                           (entries dir))
      val () = write (o' ".lib.files", String.concat (List.map (fn p => "./" ^ p ^ "\n") (sort (if isDir site then tree site else []))))
      val () = sameDoc (n ^ ".lib.diag", o' ".lib.diag", t ".diag")
      val () = sameDoc (n ^ ".lib.files", o' ".lib.files", t ".files")
      val () = if not (exists (lib ^ "/ABSOLUTE-LIBRARY")) then () else
        let val file=OS.FileSys.fullPath (OS.Path.concat (lib,Hosts.trim (read (lib ^ "/ABSOLUTE-LIBRARY"))))
            val windows=OS.Path.validVolume {isAbs=true,vol="C:"}
            val path=if windows then String.map (fn #"\\" => #"/" | c => c) file else file
            val hex="0123456789ABCDEF"
            fun quote c=if Char.ord c<128 andalso (Char.isAlphaNum c orelse Char.contains "-._~/:" c) then str c else
              "%" ^ str (String.sub (hex,Char.ord c div 16)) ^ str (String.sub (hex,Char.ord c mod 16))
            val target=if windows then "file:" ^ (if String.isPrefix "//" path then "" else "///") ^ String.translate quote path else path
            val pages=List.map read (glob (site ^ "/sig", ".md"))
        in if List.exists (String.isSubstring ("](" ^ target ^ ")")) pages then ()
           else fail "doc: absolute library source link does not name its original file" end
      fun optional (ext, text) = if exists (t ext) then (write (o' (".lib" ^ ext), text ()); sameDoc (n ^ ".lib" ^ ext, o' (".lib" ^ ext), t ext)) else ()
      val () = optional (".notes", fn () => read (site ^ "/notes.tsv"))
      val () = optional (".members", fn () => read (site ^ "/members.json"))
      val () = optional (".md", fn () => String.concat (List.map read (glob (site ^ "/sig", ".md"))))
      val () = optional (".types", fn () => read (site ^ "/types.md"))
      val () = optional (".structures", fn () => read (site ^ "/structures.md"))
      val () = optional (".claims", fn () => read (site ^ "/claims.tsv"))
      fun programs (ext, flag) =
        if exists (t ext) then
          let val d = out ^ "/" ^ n ^ ext
          in
            rmTree d;
            ignore (exec {cmd = ["bin/runedoc"] @ where' @ [flag, d], dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 0});
            write (o' (".lib" ^ ext), String.concat (List.map read (glob (d, ".sml"))));
            sameDoc (n ^ ".lib" ^ ext, o' (".lib" ^ ext), t ext)
          end
        else ()
      val () = programs (".examples", "--examples")
      val () = programs (".laws", "--laws")
    in
      if isDir (lib ^ "/tests") then
        (ignore (exec {cmd = ["bin/runedoc", "--tests", lib ^ "/tests", "--labels"], dir = NONE, stdin = "", stdout = o' ".lib.labels",
                       stderr = o' ".lib.labels", timeout = 0});
         ignore (exec {cmd = ["bin/runedoc", "--lib", "tests/doc", "--library", n ^ ".lib", "--tests", lib ^ "/tests", "--check-coverage"],
                       dir = NONE, stdin = "", stdout = o' ".lib.cover", stderr = o' ".lib.cover", timeout = 0});
         sameDoc (n ^ ".lib.labels", o' ".lib.labels", t ".labels");
         sameDoc (n ^ ".lib.cover", o' ".lib.cover", t ".cover"))
      else ()
    end

  (* The overview of several libraries, docs/lib/README.md and docs/lib/index/*.md,
     including cross-library merging, modules/aliases/nested structures/functors/symbols,
     stale index pruning without touching sibling library dirs, and automatic
     2-character range splitting when a letter exceeds the 150 KB page limit. *)
  fun docOverview () =
    let
      val out = docOut ^ "/overview"
      val err = docOut ^ "/overview.err"
      val args = ["bin/runedoc", "--lib", "tests/doc/overview", "--overview", out,
                  "--library-page", "red", "red",
                  "--library-page", "blue", "blue"]
      val () = rmTree out
      val () = mkdirs out
      val code = exec {cmd = args, dir = NONE, stdin = "", stdout = "", stderr = err, timeout = 0}
      val () =
        if code <> 0 orelse size (read err) > 0 then
          fail ("doc: overview: runedoc failed: " ^ firstLine err)
        else ()
      val () = sameDoc ("overview.md", out ^ "/README.md", "tests/doc/overview.md")
      val indexFiles = sort (entries (out ^ "/index"))
      val () =
        if indexFiles = ["b.md", "g.md", "r.md", "x.md", "y.md"] then ()
        else fail ("doc: overview: unexpected index files: " ^ String.concatWith ", " indexFiles)
      val () =
        if contains (out ^ "/index/x.md", "- `x` (val): [BLUE](../blue/sig/BLUE.md#val-x) (`blue`), [RED](../red/sig/RED.md#val-x) (`red`)") then ()
        else fail ("doc: overview: index/x.md missing merged cross-library entry")
      val () =
        if contains (out ^ "/index/b.md", "- `BLUE` (sig): [`blue`](../blue/sig/BLUE.md)") then ()
        else fail ("doc: overview: index/b.md missing signature module entry")
      val code2 = exec {cmd = args @ ["--check"], dir = NONE, stdin = "", stdout = "", stderr = err, timeout = 0}
      val () =
        if code2 <> 0 orelse size (read err) > 0 then
          fail ("doc: overview: --check failed: " ^ firstLine err)
        else ()
      (* Stale cleanup inside index/ leaves sibling library directories untouched. *)
      val () = mkdirs (out ^ "/red")
      val () = write (out ^ "/red/keep.md", "keep\n")
      val () = write (out ^ "/index/stale.md", "stale\n")
      val codeStale = exec {cmd = args @ ["--check"], dir = NONE, stdin = "", stdout = "", stderr = err, timeout = 0}
      val () =
        if codeStale <> 0 andalso contains (err, "stale.md is no longer generated") then ()
        else fail ("doc: overview: --check did not reject stale index file")
      val codeClean = exec {cmd = args, dir = NONE, stdin = "", stdout = "", stderr = err, timeout = 0}
      val () =
        if codeClean = 0 andalso not (exists (out ^ "/index/stale.md")) andalso exists (out ^ "/red/keep.md") then ()
        else fail ("doc: overview: stale index pruning failed or touched sibling dir")
      (* Modules (signatures, nested structures, aliases, functors), collisions,
         inline substructure members, constructors, and symbolic identifiers. *)
      val richRoot = docOut ^ "/overview-rich-lib"
      val richOut = docOut ^ "/overview-rich-out"
      val richErr = docOut ^ "/overview-rich.err"
      val () = (rmTree richRoot; rmTree richOut; mkdirs (richRoot ^ "/alpha"); mkdirs (richRoot ^ "/beta"))
      val () = write (richRoot ^ "/alpha/README.md", "# Alpha\n\n<!-- Area: Core -->\n\nAlpha library.\n")
      val () = write (richRoot ^ "/alpha/library.build", "alpha.sml\n")
      val () = write (richRoot ^ "/alpha/alpha.sml",
        "(* Shared sig in alpha. *)\n"
        ^ "signature SHARED =\n"
        ^ "sig\n"
        ^ "  (* A tree. *)\n"
        ^ "  datatype t = Leaf | Node of t * t\n"
        ^ "  (* Nested substructure. *)\n"
        ^ "  structure Sub : sig\n"
        ^ "    (* `item x` returns `x`. *)\n"
        ^ "    val item : int -> int\n"
        ^ "  end\n"
        ^ "  (* `a ++ b` combines `a` and `b`. *)\n"
        ^ "  val ++ : int * int -> int\n"
        ^ "end\n"
        ^ "(* Shared impl in alpha.\n\n   Implements: SHARED *)\n"
        ^ "structure Shared =\n"
        ^ "struct\n"
        ^ "  datatype t = Leaf | Node of t * t\n"
        ^ "  structure Sub = struct fun item x = x end\n"
        ^ "  fun ++ (a, b) = a + b\n"
        ^ "end\n"
        ^ "(* Outer structure.\n\n   Implements: SHARED *)\n"
        ^ "structure Outer =\n"
        ^ "struct\n"
        ^ "  datatype t = Leaf | Node of t * t\n"
        ^ "  structure Sub = struct fun item x = x end\n"
        ^ "  fun ++ (a, b) = a + b\n"
        ^ "end\n"
        ^ "(* Alias for Outer. *)\n"
        ^ "structure Alias = Outer\n"
        ^ "(* A functor. *)\n"
        ^ "functor MakeFn (S : SHARED) = struct open S end\n")
      val () = write (richRoot ^ "/beta/README.md", "# Beta\n\n<!-- Area: Core -->\n\nBeta library.\n")
      val () = write (richRoot ^ "/beta/library.build", "beta.sml\n")
      val () = write (richRoot ^ "/beta/beta.sml",
        "(* Shared sig in beta. *)\n"
        ^ "signature SHARED =\n"
        ^ "sig\n"
        ^ "  (* A value. *)\n"
        ^ "  val v : int\n"
        ^ "end\n"
        ^ "(* Shared impl in beta.\n\n   Implements: SHARED *)\n"
        ^ "structure Shared = struct val v = 1 end\n")
      val richArgs = ["bin/runedoc", "--lib", richRoot, "--overview", richOut,
                      "--library-page", "alpha", "alpha-docs",
                      "--library-page", "beta"]
      val richCode = exec {cmd = richArgs, dir = NONE, stdin = "", stdout = "", stderr = richErr, timeout = 0}
      val () =
        if richCode = 0 andalso size (read richErr) = 0 then ()
        else fail ("doc: overview-rich: runedoc failed: " ^ firstLine richErr)
      val () =
        if contains (richOut ^ "/index/s.md", "- `SHARED` (sig): [`alpha`](../alpha-docs/sig/SHARED.md), [`beta`](../beta/sig/SHARED.md)")
           andalso contains (richOut ^ "/index/s.md", "- `Shared` (str): [`alpha`](../alpha-docs/str/Shared.md), [`beta`](../beta/str/Shared.md)")
           andalso contains (richOut ^ "/index/a.md", "- `Alias` (str): [`alpha`](../alpha-docs/str/Outer.md)")
           andalso contains (richOut ^ "/index/o.md", "- `Outer.Sub` (str): [`alpha`](../alpha-docs/str/Outer.Sub.md)")
           andalso contains (richOut ^ "/index/i.md", "- `Sub.item` (val): [SHARED](../alpha-docs/sig/SHARED.md#val-sub.item) (`alpha`)")
           andalso contains (richOut ^ "/index/l.md", "- `Leaf` (con): [SHARED](../alpha-docs/sig/SHARED.md#con-leaf) (`alpha`)")
           andalso contains (richOut ^ "/index/m.md", "- `MakeFn` (fun): [`alpha`](../alpha-docs/fun/MakeFn.md)")
           andalso contains (richOut ^ "/index/symbols.md", "- `++` (val): [SHARED](../alpha-docs/sig/SHARED.md#val-op-plus-plus) (`alpha`)")
        then ()
        else fail ("doc: overview-rich: generated global index entries did not match expected format/bucketing")
      (* Automatic 2-character range splitting when a letter exceeds 150 KB. *)
      val splitRoot = docOut ^ "/overview-split-lib"
      val splitOut = docOut ^ "/overview-split-out"
      val splitErr = docOut ^ "/overview-split.err"
      val () = (rmTree splitRoot; rmTree splitOut; mkdirs (splitRoot ^ "/big"))
      val () = write (splitRoot ^ "/big/README.md", "# Big\n\n<!-- Area: Core -->\n\nBig library for split test.\n")
      val () = write (splitRoot ^ "/big/library.build", "big.sml\n")
      val bigVals =
        let
          val letters = List.tabulate (26, fn i => String.str (Char.chr (Char.ord #"a" + i)))
          fun forLetter ch =
            String.concat (List.tabulate (90, fn i =>
              "  (* Value. *)\n  val s" ^ ch ^ "VeryLongIdentifierName_" ^ Int.toString i ^ " : int\n"))
        in
          "(* Big signature. *)\nsignature BIG_INDEX_TEST =\nsig\n"
          ^ "  (* Single-char value. *)\n  val s : int\n"
          ^ "  (* Underscore second char. *)\n  val s_zero : int\n"
          ^ String.concat (List.map forLetter letters)
          ^ "end\n"
        end
      val () = write (splitRoot ^ "/big/big.sml", bigVals)
      val splitArgs = ["bin/runedoc", "--lib", splitRoot, "--overview", splitOut, "--library-page", "big"]
      val splitCode = exec {cmd = splitArgs, dir = NONE, stdin = "", stdout = "", stderr = splitErr, timeout = 0}
      val () =
        if splitCode = 0 andalso size (read splitErr) = 0 then ()
        else fail ("doc: overview-split: runedoc failed: " ^ firstLine splitErr)
      val splitPages = sort (entries (splitOut ^ "/index"))
      val sPages = List.filter (fn f => String.isPrefix "s" f andalso f <> "symbols.md") splitPages
      val () =
        if length sPages >= 2 andalso not (exists (splitOut ^ "/index/s.md")) then ()
        else fail ("doc: overview-split: expected 's' to split into >=2 range pages, got: " ^ String.concatWith ", " sPages)
      val () =
        List.app (fn f =>
                    let val sz = size (read (splitOut ^ "/index/" ^ f))
                    in if sz <= 150000 then ()
                       else fail ("doc: overview-split: " ^ f ^ " exceeded 150000 bytes (" ^ Int.toString sz ^ ")") end)
                 splitPages
      val firstS = splitOut ^ "/index/" ^ hd sPages
      val lastS = splitOut ^ "/index/" ^ List.last sPages
      val () =
        if contains (firstS, "- `s` (val):") andalso contains (firstS, "- `s_zero` (val):")
           andalso contains (firstS, "- `saVeryLongIdentifierName_0` (val):")
           andalso contains (lastS, "- `szVeryLongIdentifierName_89` (val):")
           andalso contains (splitOut ^ "/README.md", "(index/" ^ hd sPages ^ ")")
           andalso contains (splitOut ^ "/README.md", "(index/" ^ List.last sPages ^ ")")
        then ()
        else fail ("doc: overview-split: split pages missing expected boundary entries or README links")
      val splitCheck = exec {cmd = splitArgs @ ["--check"], dir = NONE, stdin = "", stdout = "", stderr = splitErr, timeout = 0}
    in
      if splitCheck <> 0 orelse size (read splitErr) > 0 then
        fail ("doc: overview-split: --check failed: " ^ firstLine splitErr)
      else ()
    end

  (* The figures of a site (runedoc --render, docs/doc-comments.md): made
     from tests/doc/figures.lib, checked, kept when their manifest says they
     are made already, refused when a figure, its source or the site has
     changed, pruned when it is no longer made, and refused by the static
     safety verifier when unsafe *)
  fun docFiguresLifecycle () =
    let
      exception Bad of string
      val work = run ^ "/doc/figures-lifecycle"
      val () = (rmTree work; mkdirs work)
      val runedoc = env ("RUNEDOC", "bin/runedoc")
      val step = ref 0
      fun need (ok, why) = if ok then () else raise Bad why
      (* a program's status and the files of its output and its errors *)
      fun tool (program, args) =
        let val () = step := !step + 1
            val base = work ^ "/" ^ Int.toString (!step)
            val status = exec {cmd = program :: args, dir = NONE, stdin = "", stdout = base ^ ".out", stderr = base ^ ".err",
                               timeout = 300}
        in (status, base ^ ".err") end
      fun doc args = tool (runedoc, ["--lib", "lib"] @ args)
      fun succeeds (what, (status, err)) = need (status = 0, what ^ " failed: " ^ firstNonEmpty err)
      fun refused (what, (status, err), says) =
        (need (status <> 0, "--check accepted " ^ what);
         need (String.isSubstring says (read err), what ^ ": expected " ^ says ^ ", got: " ^ read err))
      fun copy (from, to) = succeeds ("cp -R " ^ from, tool ("cp", ["-R", from, to]))
      (* sed 's/FROM/TO/': the first FROM of each line *)
      fun substitute (from, to) text =
        String.concatWith "\n" (List.map (fn l =>
          let val (pre, post) = Substring.position from (Substring.full l)
          in if Substring.isEmpty post then l
             else Substring.string pre ^ to ^ Substring.string (Substring.triml (size from) post) end)
          (String.fields (fn c => c = #"\n") text))
      fun site (library, out) = ["--library", library, "--out", out, "--title", "figures"]
      val figures = "./tests/doc/figures.lib"
      val out = work ^ "/site"
      val svgs = ["FIGURES_DOC-overview-overview.svg", "FIGURES_DOC-val-makebox.svg", "str-FiguresDoc.svg"]
      fun nonEmpty f = exists f andalso size (read f) > 0
      fun check () =
        let
          (* 1. --render on tests/doc/figures.lib *)
          val () = succeeds ("--render", doc (site (figures, out) @ ["--render"]))
          val () = List.app (fn f => need (nonEmpty (out ^ "/" ^ f), "missing or empty " ^ f))
                            ("artifacts.tsv" :: List.map (fn s => "fig/" ^ s) svgs)
          val () = need (String.isSubstring "id\tkind\tpage\tanchor\tsource_hash\tpath\tcontent_hash\tbytes"
                                            (firstLine (out ^ "/artifacts.tsv")), "bad artifacts.tsv header")
          fun shows (page, text, what) = need (String.isSubstring text (read (out ^ "/" ^ page)), "missing " ^ what ^ " in " ^ page)
          val () = shows ("sig/FIGURES_DOC.md", "![Minimal empty canvas with explicit FontBook.default () and white background.]"
                                                ^ "(../fig/FIGURES_DOC-overview-overview.svg)", "overview image")
          val () = shows ("sig/FIGURES_DOC.md", "![Deterministic seeded rectangle figure.](../fig/FIGURES_DOC-val-makebox.svg)",
                          "val-makebox image")
          val () = shows ("sig/FIGURES_DOC.md", "<details><summary>Code</summary>", "<details>")
          val () = shows ("str/FiguresDoc.md", "![Structure-level figure using makeBox.](../fig/str-FiguresDoc.svg)",
                          "str-FiguresDoc image")
          val () = copy (out ^ "/fig", work ^ "/fig.orig")
          val () = copy (out ^ "/artifacts.tsv", work ^ "/artifacts.tsv.orig")
          fun unchanged what =
            (List.app (fn f => need (same (work ^ "/fig.orig/" ^ f, out ^ "/fig/" ^ f), f ^ " changed " ^ what)) svgs;
             need (same (work ^ "/artifacts.tsv.orig", out ^ "/artifacts.tsv"), "artifacts.tsv changed " ^ what))
          (* 2. --check passes with --artifacts-dir and without *)
          val () = succeeds ("--check --artifacts-dir", doc (site (figures, out) @ ["--artifacts-dir", out, "--check"]))
          val () = succeeds ("--check", doc (site (figures, out) @ ["--check"]))
          (* 3. a run with the manifest of what is made runs neither rune nor runevm *)
          val manifest = ["--existing-manifest", out ^ "/artifacts.tsv"]
          val () = succeeds ("--render --existing-manifest",
                             doc (site (figures, out) @ ["--render"] @ manifest @ ["--rune", "/nonexistent/rune", "--runevm", "/nonexistent/runevm"]))
          val () = unchanged "after a cached run"
          (* 4. --artifacts-program writes nothing when every figure is made *)
          val program = work ^ "/prog/render.sml"
          val () = succeeds ("--artifacts-program", doc (["--library", figures, "--artifacts-program", program] @ manifest))
          val () = need (not (exists program) andalso not (exists (work ^ "/prog/render.build")),
                         "--artifacts-program emitted files despite matching --existing-manifest")
          (* 5. a figure changed in its size, or in its bytes alone, is refused; --render restores it *)
          val str = out ^ "/fig/str-FiguresDoc.svg"
          val () = write (str, "<svg/>")
          val () = refused ("a size-tampered SVG", doc (site (figures, out) @ ["--check"]), "byte count mismatch")
          val () = write (str, substitute ("data-rune-background=\"true\"", "data-rune-background=\"TRUE\"")
                                          (read (work ^ "/fig.orig/str-FiguresDoc.svg")))
          val () = refused ("a content_hash-tampered SVG", doc (site (figures, out) @ ["--check"]), "content_hash mismatch")
          val () = succeeds ("--render --existing-manifest", doc (site (figures, out) @ ["--render"] @ manifest))
          val () = unchanged "after the restore"
          (* 6. an edit of a figure's source comment is refused *)
          val edited = work ^ "/lib_edit"
          val () = copy ("tests/doc/figures.lib", edited)
          val () = succeeds ("--render of a copy", doc (site (edited, work ^ "/site_edit") @ ["--render"]))
          val () = succeeds ("--check of a copy", doc (site (edited, work ^ "/site_edit") @ ["--check"]))
          val () = write (edited ^ "/figures.sml", substitute ("widthPt = 40.0", "widthPt = 44.0") (read (edited ^ "/figures.sml")))
          val () = refused ("an edited figure source comment", doc (site (edited, work ^ "/site_edit") @ ["--check"]), "source_hash")
          (* 7. a figure left over is refused, and pruned on a write; with no figure left, a write removes
             artifacts.tsv and fig/ *)
          val orphan = work ^ "/site_orphan"
          val () = copy (out, orphan)
          val () = write (orphan ^ "/fig/stale.svg",
                          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\" viewBox=\"0 0 10 10\"/>\n")
          val () = refused ("orphan fig/stale.svg", doc (site (figures, orphan) @ ["--check"]), "fig/stale.svg is no longer generated")
          val () = succeeds ("--render over an orphan", doc (site (figures, orphan) @ ["--render"]))
          val () = need (not (exists (orphan ^ "/fig/stale.svg")), "DocSite.write did not prune orphan fig/stale.svg")
          val nofig = work ^ "/lib_nofig"
          val () = copy ("tests/doc/figures.lib", nofig)
          val () = write (nofig ^ "/figures.sml", String.concat
            ["(* A small library with no figures left.\n\n   Area: Graphics *)\nsignature FIGURES_DOC =\nsig\n",
             "  (* Box dimensions in points. *)\n  type box = {w : real, h : real}\n\n",
             "  (* `makeBox (w, h)` creates a box of dimensions `(w, h)`. *)\n  val makeBox : real * real -> box\nend\n\n",
             "(* Implementation of `FIGURES_DOC`.\n\n   Implements: FIGURES_DOC *)\nstructure FiguresDoc : FIGURES_DOC =\nstruct\n",
             "  type box = {w : real, h : real}\n  fun makeBox (w, h) = {w = w, h = h}\nend\n"])
          val () = refused ("leftover artifacts.tsv/fig after all figures removed", doc (site (nofig, orphan) @ ["--check"]),
                            "is no longer generated")
          val () = succeeds ("a write with no figures", doc (site (nofig, orphan)))
          val () = need (not (exists (orphan ^ "/artifacts.tsv")) andalso not (exists (orphan ^ "/fig")),
                         "DocSite.write left artifacts.tsv or empty fig/ directory behind")
          (* 8. the static safety verifier refuses every unsafe, oversized or invalid SVG, given a manifest that
             matches it (tests/doc/render/manifest.sml) *)
          val manifestProgram = work ^ "/manifest.rbc"
          val () = succeeds ("tests/doc/render/manifest.sml",
                             tool (env ("RUNE", "bin/rune"), ["tests/doc/render/manifest.sml", "-o", manifestProgram]))
          fun unsafe (name, says, svg) =
            let val d = work ^ "/unsafe_" ^ name
                val () = copy (out, d)
                val () = write (d ^ "/fig/str-FiguresDoc.svg", svg)
                val () = succeeds ("the manifest of " ^ name,
                                   tool (env ("RUNEVM", "bin/runevm"), [manifestProgram, d ^ "/fig/str-FiguresDoc.svg",
                                                                        work ^ "/artifacts.tsv.orig", d ^ "/artifacts.tsv"]))
            in refused ("the unsafe SVG " ^ name, doc (site (figures, d) @ ["--check"]), says) end
          val svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" "
          val box = " viewBox=\"0 0 60 40\""
          val white = "<rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"#ffffff\" data-rune-background=\"true\"/>"
        in
          List.app unsafe
            [("oversized", "exceeds maxSvgBytes",
              svg ^ "width=\"60\" height=\"40\"" ^ box ^ ">" ^ white ^ "<!-- " ^ CharVector.tabulate (132000, fn _ => #"a") ^ " --></svg>"),
             ("over_4096pt", "<= 4096.0",
              svg ^ "width=\"5000\" height=\"40\" viewBox=\"0 0 5000 40\"><rect x=\"0\" y=\"0\" width=\"5000\" height=\"40\" "
              ^ "fill=\"#ffffff\" data-rune-background=\"true\"/></svg>"),
             ("script", "<script>", svg ^ "width=\"60\" height=\"40\"" ^ box ^ ">" ^ white ^ "<script>alert(1)</script></svg>"),
             ("onload", "onload=", svg ^ "width=\"60\" height=\"40\"" ^ box ^ " onload=\"alert(1)\">" ^ white ^ "</svg>"),
             ("foreignObject", "<foreignObject>",
              svg ^ "width=\"60\" height=\"40\"" ^ box ^ ">" ^ white ^ "<foreignObject width=\"10\" height=\"10\"/></svg>"),
             ("https_uri", "forbidden URI",
              svg ^ "width=\"60\" height=\"40\"" ^ box ^ ">" ^ white ^ "<image width=\"10\" height=\"10\" href=\"https://example.com/x.png\"/></svg>"),
             ("missing_viewBox", "viewBox", svg ^ "width=\"60\" height=\"40\">" ^ white ^ "</svg>"),
             ("transparent_bg", "background",
              svg ^ "width=\"60\" height=\"40\"" ^ box ^ "><rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"none\" "
              ^ "data-rune-background=\"true\"/></svg>"),
             ("no_bg", "background", svg ^ "width=\"60\" height=\"40\"" ^ box ^ "><path d=\"M0 0L10 10\" stroke=\"#000\"/></svg>")]
        end
    in
      (check (); rmTree work) handle Bad why => fail ("doc: figures-lifecycle: " ^ why ^ " (see " ^ work ^ ")")
    end

  (* ---- tests/lib *)
  val libOut = run ^ "/lib"

  (* compile FILE with the libraries, and run it from the root: the check on
     its output, or a FAIL line *)
  (* ARGS are the program's: a suite's `--filter EXPR` *)
  fun libProgramWith (n, flags, src, args) =
    let
      val () = mkdirs libOut
      fun f ext = libOut ^ "/" ^ n ^ ext
      val () = mkdirs (OS.Path.dir (f ".rbc"))
    in
      if exec {cmd = ["bin/rune"] @ flags @ [src, "-o", f ".rbc"], dir = NONE, stdin = "", stdout = f ".cerr", stderr = f ".cerr",
               timeout = 0} <> 0
      then (fail ("lib." ^ n ^ ": does not compile: " ^ firstLine (f ".cerr")); NONE)
      else (ignore (exec {cmd = ["bin/runevm", f ".rbc"] @ args, dir = NONE, stdin = "", stdout = f ".out", stderr = f ".out",
                          timeout = 0});
            SOME (f ".out"))
    end

  fun libProgram (n, flags, src) = libProgramWith (n, flags, src, [])

  fun libCheckWith (kind, n, flags, src, args) =
    case libProgramWith (n, flags, src, args) of
      NONE => ()
    | SOME out =>
        let
          fun field (prefix, expected) =
            case List.find (fn l => String.isPrefix prefix l) (lines (read out)) of
              SOME l => (case String.tokens Char.isSpace l of _ :: x :: _ => x = String.concat (String.tokens Char.isSpace (read expected))
                                                           | _ => false)
            | NONE => false
          val ok =
            case kind of
              "passes" => passes out
            | "nofail" => noFail out
            | "fingerprint" => noFail out andalso field ("fingerprint", "tests/lib/property/fingerprint.expected")
            | "frozen" => noFail out andalso field ("frozen", "tests/lib/property/frozen.expected")
            | "mutants" => noFail out andalso not (hasLine (out, "SURVIVED"))
            | _ => false
        in if ok then () else fail ("lib." ^ n ^ ": " ^ kind ^ " (see " ^ out ^ ")") end

  fun libCheck (kind, n, flags, src) = libCheckWith (kind, n, flags, src, [])

  (* toy and toy2, libraries of a library root of their own: their use, a
     program listed by hand, --basis-deps, --basis-check, _prim, a library
     written on itself, and runedoc on a library written on another *)
  fun libToy () =
    let
      val out = libOut ^ "/toy"
      val root' = out ^ "/root"
      val () = (rmTree out; mkdirs root')
      val () = Posix.FileSys.symlink {old = root ^ "/lib/basis", new = root' ^ "/basis"}
      val () = List.app (fn x => Posix.FileSys.symlink {old = root ^ "/tests/lib/" ^ x, new = root' ^ "/" ^ x})
                        ["toy", "toy2", "prim", "cycle1", "cycle2"]
      fun rune (args, log) = exec {cmd = ["bin/rune", "--lib", root'] @ args, dir = NONE, stdin = "", stdout = log, stderr = log,
                                   timeout = 0}
      fun use n lib =
        if rune (["--library", lib, "tests/lib/" ^ n ^ ".sml", "-o", out ^ "/" ^ n ^ ".rbc"], out ^ "/" ^ n ^ ".cerr") = 0
           andalso exec {cmd = ["bin/runevm", out ^ "/" ^ n ^ ".rbc"], dir = NONE, stdin = "", stdout = out ^ "/" ^ n ^ ".out",
                         stderr = out ^ "/" ^ n ^ ".out", timeout = 0} = 0
           andalso same (out ^ "/" ^ n ^ ".out", "tests/lib/" ^ n ^ ".expected")
        then () else fail ("lib." ^ n ^ ": its output is not tests/lib/" ^ n ^ ".expected")
      val () = use "use-toy" "toy"
      val () = use "use-toy2" "toy2"
      val () = if rune ([root' ^ "/toy/toy.sml", "tests/lib/use-toy.sml", "-o", out ^ "/use-toy-listed.rbc"], out ^ "/listed.cerr") = 0
                  andalso same (out ^ "/use-toy-listed.rbc", out ^ "/use-toy.rbc") then ()
               else fail "lib.listed: a library's files listed by hand do not make the same bytecode"
      val _ = rune (["--library", "toy2", "--basis-deps", "tests/lib/use-toy2.sml"], out ^ "/deps.txt")
      val deps = lines (read (out ^ "/deps.txt"))
      fun at suffix = List.filter (fn (_, l) => String.isSuffix suffix l) (ListPair.zip (List.tabulate (length deps, fn i => i), deps))
      val () = case (at "toy/toy.sml", at "toy2/toy2.sml") of
                 ([(i, _)], [(j, _)]) =>
                   if i < j andalso not (List.exists (fn l => String.isSubstring "extra.sml" l) deps) then ()
                   else fail "lib.deps: --basis-deps lists the files out of order, or one it should not"
               | _ => fail "lib.deps: --basis-deps does not list each library's file once"
      val () = if rune (["--library", "toy", "--library", "toy2", "--basis-check"], out ^ "/check.txt") = 0 then ()
               else fail "lib.toy: --basis-check"
      val () = if rune (["--library", "prim", "tests/lib/use-prim.sml", "-o", out ^ "/use-prim.rbc"], out ^ "/prim.cerr") <> 0
                  andalso contains (out ^ "/prim.cerr", "_prim is only allowed") then ()
               else fail "lib.prim: a library may use _prim"
      val () = if rune (["--library", "cycle1", "tests/lib/use-toy.sml", "-o", out ^ "/cycle.rbc"], out ^ "/cycle.cerr") <> 0
                  andalso contains (out ^ "/cycle.cerr", "is written on itself") then ()
               else fail "lib.cycle: a library written on itself is no error"
    in
      if exec {cmd = ["bin/runedoc", "--lib", root', "--library", "toy2", "--out", out ^ "/toy2.site", "--title", "toy2"], dir = NONE,
               stdin = "", stdout = out ^ "/runedoc.log", stderr = out ^ "/runedoc.log", timeout = 0} = 0 then ()
      else fail "lib.runedoc: runedoc does not document a library written on another"
    end

  (* lib/random's known answers: tests/lib/random/reference.c's *)
  fun libRandomKat () =
    let
      val () = mkdirs libOut
      fun f x = libOut ^ "/" ^ x
    in
      if exec {cmd = [env ("CC", "cc"), "-O2", "-o", f "random-reference", "tests/lib/random/reference.c"], dir = NONE, stdin = "",
               stdout = f "random-cc.log", stderr = f "random-cc.log", timeout = 0} <> 0
         orelse exec {cmd = [f "random-reference"], dir = NONE, stdin = "", stdout = f "random-kat.expected", stderr = "", timeout = 0} <> 0
      then fail "lib.random-kat: the reference does not build or run"
      else
        case libProgram ("random-kat", ["--library", "random"], "tests/lib/random/kat.sml") of
          NONE => ()
        | SOME out => if same (out, f "random-kat.expected") then () else fail "lib.random-kat: the known answers differ"
    end

  fun libBasisCheck lib =
    let val log = libOut ^ "/" ^ String.translate (fn #"/" => "-" | c => str c) lib ^ "-check.txt"
    in
      mkdirs libOut;
      if exec {cmd = ["bin/rune", "--library", lib, "--basis-check"], dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 0} = 0
      then () else fail ("lib." ^ lib ^ ": --basis-check (see " ^ log ^ ")")
    end

  (* the examples of a library's documentation: each signature's program
     must print PASS and no FAIL; with GUARDED, a library may have none *)
  (* with SOME (k, n), the k-th of n parts: the files whose place in the
     list is k modulo n, in a directory of its own *)
  fun libExamplesPart (lib, guarded, part, others) =
    let
      val tag = String.translate (fn #"/" => "-" | c => str c) lib
      val ex = libOut ^ "/" ^ tag ^ "-examples" ^ (case part of SOME (k, n) => "-" ^ Int.toString k ^ "of" ^ Int.toString n | NONE => "")
      val () = (rmTree ex; mkdirs ex)
      fun ours fs = case part of
                      NONE => fs
                    | SOME (k, n) => List.mapPartial (fn (i, f) => if i mod n = k mod n then SOME f else NONE)
                                                     (ListPair.zip (List.tabulate (length fs, fn i => i + 1), fs))
    in
      if exec {cmd = ["bin/runedoc", "--lib", "lib", "--library", lib, "--examples", ex], dir = NONE, stdin = "",
               stdout = ex ^ "/runedoc.log", stderr = ex ^ "/runedoc.log", timeout = 0} <> 0
      then fail ("lib." ^ lib ^ ": runedoc --examples failed: " ^ firstLine (ex ^ "/runedoc.log"))
      else
        case ours (glob (ex, ".sml")) of
          [] => if guarded then () else fail ("lib." ^ lib ^ ": its documentation has no examples")
        | fs =>
            List.app (fn src =>
                        let val p = String.substring (src, 0, size src - 4)
                        in
                          if exec {cmd = ["bin/rune", "--library", lib] @ List.concat (List.map (fn l => ["--library", l]) others)
                                         @ [src, "-o", p ^ ".rbc"], dir = NONE, stdin = "", stdout = p ^ ".cerr",
                                   stderr = p ^ ".cerr", timeout = 0} = 0
                             andalso (ignore (exec {cmd = ["bin/runevm", p ^ ".rbc"], dir = NONE, stdin = "", stdout = p ^ ".out",
                                                    stderr = p ^ ".out", timeout = 0}); passes (p ^ ".out"))
                          then ()
                          else fail ("lib." ^ lib ^ ": the examples of " ^ basename src ^ " (see " ^ p ^ ".out)")
                        end)
                     fs
    end
  fun libExamples (lib, guarded, others) = libExamplesPart (lib, guarded, NONE, others)

  (* Check.laws, and RUNE_PROPERTY_ONLY *)
  fun libLaws () =
    case libProgram ("property-laws", ["--library", "test/property/basis", "--library", "test/property"], "tests/lib/property/laws.sml") of
      NONE => ()
    | SOME out =>
        let
          val ls = lines (read out)
          val only = libOut ^ "/property-laws-only.out"
          val () = ignore (exec {cmd = ["/bin/sh", "-c", "RUNE_PROPERTY_ONLY=TEST.nth/law-1@List exec bin/runevm " ^ libOut ^ "/property-laws.rbc"],
                                 dir = NONE, stdin = "", stdout = only, stderr = only, timeout = 0})
        in
          if length (List.filter (fn l => String.isPrefix "LAW " l) ls) = 2 andalso hasLine (out, "laws: 2 pass, 0 fail")
             andalso hasLine (only, "laws: 1 pass, 0 fail") andalso hasLine (only, "PASS TEST.nth")
          then () else fail "lib.property-laws: Check.laws"
        end

  (* a test of a library of docs/plans/repl.md, run from the root *)
  (* a library's suite, or with PART only the tests that `--filter PART` selects (a part
     that needs no other system, of a suite that does: hostLibSuites) *)
  fun libSuitePart (lib, src, part) =
    let
      val first = case String.fields (fn c => c = #"\n") (read src) of l :: _ => l | [] => ""
      val extras = if String.isPrefix "(* libraries: " first andalso String.isSuffix " *)" first
                   then List.concat (List.map (fn l => ["--library", l])
                                              (String.tokens Char.isSpace (String.substring (first, 14, size first - 17))))
                   else []
      val flags = ["--library", lib] @ extras
    in
      case part of
        NONE => libCheck ("passes", lib ^ "-" ^ basename src, flags, src)
      | SOME p => libCheckWith ("passes", lib ^ "-" ^ basename src ^ "-" ^ p, flags, src, ["--filter", p])
    end

  fun libSuite (lib, src) = libSuitePart (lib, src, NONE)

  (* the tests of lib/net that set the network up, in a user and network
     namespace of their own, so that they need no privilege
     (docs/plans/lib/net.md, M11, M12 and F6): tests/lib/net/netns/netns.sml
     -- ICMP by a raw socket (no ping_group_range), then by a datagram socket
     of ICMP (the range set); a hundred addresses of one name (a bind mount
     over /etc/hosts); multicast on the loopback interface -- and netem.sml,
     tc netem on the loopback interface: delay (IPv4 100 ms each way, IPv6
     all lost), then loss (IPv4 5 ms and 30 %) *)
  fun libNetNamespace () =
    let
      val dir = libOut ^ "/net-netns"
      val log = libOut ^ "/net-netns.txt"
      val () = mkdirs dir
      fun compile t =
        exec {cmd = [fromRoot "bin/rune", "--library", "test/unit", "--library", "net/addr", "--library", "net",
                     fromRoot ("tests/lib/net/netns/" ^ t ^ ".sml"), "-o", dir ^ "/" ^ t ^ ".rbc"],
              dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 0} = 0
      val hosts = dir ^ "/hosts"
      val () = write (hosts, "127.0.0.1 localhost\n::1 localhost\n"
                             ^ String.concat (List.tabulate (100, fn k =>
                                 let val i = k + 1
                                 in "10.9." ^ Int.toString (i div 250) ^ "." ^ Int.toString (i mod 250 + 1) ^ " many.test\n" end)))
      val vm = fromRoot "bin/runevm"
      (* the namespace's own script: every step must succeed *)
      val () = write (dir ^ "/inside.sh", String.concat (List.map (fn l => l ^ "\n")
        ["set -eu",
         "ip link set lo up",
         "ip link set lo multicast on",
         "ip route add 224.0.0.0/4 dev lo",
         "mount --bind " ^ quote hosts ^ " /etc/hosts",
         "RUNE_NETNS_PING=raw " ^ quote vm ^ " " ^ quote (dir ^ "/netns.rbc"),
         "echo '0 0' > /proc/sys/net/ipv4/ping_group_range",
         "RUNE_NETNS_PING=dgram " ^ quote vm ^ " " ^ quote (dir ^ "/netns.rbc") ^ " --filter 'net/netns/icmp'",
         "tc qdisc add dev lo root handle 1: prio",
         "tc qdisc add dev lo parent 1:1 handle 10: netem delay 100ms",
         "tc qdisc add dev lo parent 1:2 handle 20: netem loss 100%",
         "tc filter add dev lo parent 1: protocol ip prio 1 u32 match u32 0 0 flowid 1:1",
         "tc filter add dev lo parent 1: protocol ipv6 prio 2 u32 match u32 0 0 flowid 1:2",
         quote vm ^ " " ^ quote (dir ^ "/netem.rbc") ^ " --filter 'net/netem/delay/*'",
         "tc qdisc change dev lo parent 1:1 handle 10: netem delay 5ms loss 30%",
         quote vm ^ " " ^ quote (dir ^ "/netem.rbc") ^ " --filter 'net/netem/loss/*'"]))
    in
      if not (compile "netns" andalso compile "netem")
      then fail ("lib.net: the namespace's tests did not compile (see " ^ log ^ ")")
      else if exec {cmd = ["unshare", "-rnm", "sh", dir ^ "/inside.sh"], dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 0} = 0
              andalso not (List.exists (String.isPrefix "FAIL") (lines (read log)))
              andalso List.length (List.filter (String.isPrefix "SUMMARY") (lines (read log))) = 4
      then () else fail ("lib.net: the namespace's tests (see " ^ log ^ ")")
    end

  (* E1 of docs/plans/lib/net.md: a send or a receive of ready data, by
     NetSys and by the Basis's Socket on it, is one system call
     (tests/perf/net_echo.sml, whose budget holds its instructions and
     allocation): strace counts them, and no fcntl or poll among them *)
  fun libNetSyscalls () =
    let
      val dir = libOut ^ "/net-syscalls"
      val rbc = dir ^ "/net_echo.rbc"
      val counts = dir ^ "/strace.txt"
      val log = dir ^ "/log.txt"
      val trips = 1000
      val () = mkdirs dir
      fun calls name =
        case List.find (fn l => List.exists (fn w => w = name) (String.tokens Char.isSpace l)) (lines (read counts)) of
          (* % time, seconds, usecs/call, calls, [errors,] syscall *)
          SOME l => (case String.tokens Char.isSpace l of
                       _ :: _ :: _ :: n :: _ => getOpt (Int.fromString n, ~1)
                     | _ => ~1)
        | NONE => 0
    in
      if exec {cmd = [fromRoot "bin/rune", fromRoot "tests/perf/net_echo.sml", "-o", rbc], dir = NONE, stdin = "",
               stdout = log, stderr = log, timeout = 0} <> 0
      then fail ("lib.net: net_echo did not compile (see " ^ log ^ ")")
      else if exec {cmd = ["strace", "-f", "-c", "-o", counts, "-e", "trace=sendto,recvfrom,sendmsg,recvmsg,fcntl,poll,ppoll,epoll_wait",
                           fromRoot "bin/runevm", rbc, Int.toString trips], dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 0} <> 0
      then fail ("lib.net: net_echo under strace (see " ^ log ^ ")")
      else if calls "sendto" = 4 * trips andalso calls "recvfrom" = 4 * trips
              andalso List.all (fn c => calls c = 0) ["sendmsg", "recvmsg", "fcntl", "poll", "ppoll", "epoll_wait"]
      then ()
      else fail ("lib.net: a send or a receive is not one system call (see " ^ counts ^ ")")
    end

  (* M8's gate: a simulation is the same run, event for event, at -O0 and
     -O2, on the stack VM, the register VM and its JIT's second tier *)
  fun libNetSimDeterminism () =
    let
      val dir = libOut ^ "/net-sim-determinism"
      val () = mkdirs dir
      val log = dir ^ "/log.txt"
      val libs = ["--library", "net/addr", "--library", "net", "--library", "net/sim", "--library", "random"]
      val build = ["--build", fromRoot "examples/net/simulated_network.build"]
      fun compile (name, extra) =
        exec {cmd = [fromRoot "bin/rune"] @ libs @ extra @ build @ ["-o", dir ^ "/" ^ name ^ ".rbc"],
              dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 0} = 0
      fun run (name, vm, args) =
        let val out = dir ^ "/" ^ name ^ ".out"
        in if exec {cmd = [fromRoot vm] @ args @ [dir ^ "/" ^ name ^ ".rbc"], dir = NONE, stdin = "", stdout = out,
                    stderr = out, timeout = 0} = 0 then SOME (read out) else NONE end
    in
      if not (List.all compile [("O0", ["-O0"]), ("O2", ["-O2"]), ("stack", ["--target=stack"])])
      then fail ("lib.net/sim: the simulation did not compile (see " ^ log ^ ")")
      else
        case List.map run [("O0", "bin/runevm", []), ("O2", "bin/runevm", []), ("O2", "bin/runevm", ["--jit=all", "--jit-tier=2"]),
                           ("stack", "bin/runevm-stack", [])] of
          (first as SOME text) :: rest =>
            if String.isSubstring "the trace:" text andalso List.all (fn r => r = first) rest then ()
            else fail ("lib.net/sim: the runs differ (see " ^ dir ^ ")")
        | _ => fail ("lib.net/sim: a run failed (see " ^ dir ^ ")")
    end

  fun libInterop lib =
    let val log = libOut ^ "/" ^ lib ^ "-interop.txt"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune-protocol-check", "interop", lib, fromRoot "bin/rune", fromRoot "bin/runevm", libOut ^ "/" ^ lib ^ "-interop"], dir = NONE,
               stdin = "", stdout = log, stderr = log, timeout = 0} = 0
      then () else fail ("lib." ^ lib ^ ": the interop (see " ^ log ^ ")")
    end

  fun libXmlStreamBound () =
    let
      val rbc = libOut ^ "/xml-stream-bound.rbc"
      val cerr = libOut ^ "/xml-stream-bound.cerr"
      val out = libOut ^ "/xml-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2", "--library", "xml", fromRoot "tests/runner/xml-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.xml: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.xml: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libXsltStreamBound () =
    let
      val rbc = libOut ^ "/xslt-stream-bound.rbc"
      val cerr = libOut ^ "/xslt-stream-bound.cerr"
      val out = libOut ^ "/xslt-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2", "--library", "xml", "--library", "xdm", "--library", "xpath", "--library", "xsd", "--library", "xslt", fromRoot "tests/runner/xslt-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.xslt: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.xslt: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libHtmlStreamBound () =
    let
      val rbc = libOut ^ "/html-stream-bound.rbc"
      val cerr = libOut ^ "/html-stream-bound.cerr"
      val out = libOut ^ "/html-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2", "--library", "html", fromRoot "tests/runner/html-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.html: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.html: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libHtmlBombBound () =
    let
      val rbc = libOut ^ "/html-bomb-bound.rbc"
      val cerr = libOut ^ "/html-bomb-bound.cerr"
      val out = libOut ^ "/html-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2", "--library", "html", fromRoot "tests/runner/html-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.html: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.html: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun runHtml5libConf () =
    let
      val out = libOut ^ "/html5lib.out"
      val err = libOut ^ "/html5lib.err"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune-external", "html5lib"],
               dir = NONE, stdin = "", stdout = out, stderr = err, timeout = 0} <> 0
      then fail ("html5lib: conformance run failed: " ^ firstLine (if exists out andalso read out <> "" then out else err))
      else if exists out then say (read out)
      else ()
    end

  fun libImageBombBound () =
    let
      val rbc = libOut ^ "/image-bomb-bound.rbc"
      val cerr = libOut ^ "/image-bomb-bound.cerr"
      val out = libOut ^ "/image-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2", "--library", "icc", "--library", "exif", "--library", "image", "--library", "png", "--library", "jpeg", fromRoot "tests/runner/image-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.image: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.image: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libPdfBombBound () =
    let
      val rbc = libOut ^ "/pdf-bomb-bound.rbc"
      val cerr = libOut ^ "/pdf-bomb-bound.cerr"
      val out = libOut ^ "/pdf-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "unicode", "--library", "encoding", "--library", "digest",
                      "--library", "compress", "--library", "pretty", "--library", "xml",
                      "--library", "color", "--library", "geom2d",
                      "--library", "icc", "--library", "exif", "--library", "image",
                      "--library", "png", "--library", "jpeg",
                      "--library", "tiff", "--library", "opentype", "--library", "pdf",
                      fromRoot "tests/runner/pdf-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.pdf: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.pdf: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libPlotBombBound () =
    let
      val rbc = libOut ^ "/plot-bomb-bound.rbc"
      val cerr = libOut ^ "/plot-bomb-bound.cerr"
      val out = libOut ^ "/plot-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "unicode", "--library", "color",
                      "--library", "geom2d", "--library", "geom3d", "--library", "math",
                      "--library", "opentype", "--library", "image",
                      "--library", "font", "--library", "draw",
                      "--library", "svg", "--library", "svg/draw", "--library", "pdf", "--library", "pdf/draw", "--library", "plot",
                      fromRoot "tests/runner/plot-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.plot: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.plot: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libCalendarBombBound () =
    let
      val rbc = libOut ^ "/calendar-bomb-bound.rbc"
      val cerr = libOut ^ "/calendar-bomb-bound.cerr"
      val out = libOut ^ "/calendar-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "rational", "--library", "calendar",
                      fromRoot "tests/runner/calendar-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.calendar: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.calendar: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libBinaryBombBound () =
    let
      val rbc = libOut ^ "/binary-bomb-bound.rbc"
      val cerr = libOut ^ "/binary-bomb-bound.cerr"
      val out = libOut ^ "/binary-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "collections", "--library", "binary",
                      fromRoot "tests/runner/binary-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.binary: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.binary: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libIoBombBound () =
    let
      val rbc = libOut ^ "/io-bomb-bound.rbc"
      val cerr = libOut ^ "/io-bomb-bound.cerr"
      val out = libOut ^ "/io-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "io",
                      fromRoot "tests/runner/io-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.io: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.io: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libFinanceBombBound () =
    let
      val rbc = libOut ^ "/finance-bomb-bound.rbc"
      val cerr = libOut ^ "/finance-bomb-bound.cerr"
      val out = libOut ^ "/finance-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "random", "--library", "binary", "--library", "digest",
                      "--library", "calendar", "--library", "math", "--library", "finance",
                      fromRoot "tests/runner/finance-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.finance: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.finance: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libLogicBombBound () =
    let
      val rbc = libOut ^ "/logic-bomb-bound.rbc"
      val cerr = libOut ^ "/logic-bomb-bound.cerr"
      val out = libOut ^ "/logic-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "collections", "--library", "unicode", "--library", "pretty",
                      "--library", "random", "--library", "binary", "--library", "digest",
                      "--library", "rational", "--library", "bdd", "--library", "logic",
                      fromRoot "tests/runner/logic-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.logic: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.logic: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libSqliteBombBound () =
    let
      val rbc = libOut ^ "/sqlite-bomb-bound.rbc"
      val cerr = libOut ^ "/sqlite-bomb-bound.cerr"
      val out = libOut ^ "/sqlite-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "sqlite",
                      fromRoot "tests/runner/sqlite-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.sqlite: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.sqlite: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libRelationBombBound () =
    let
      val rbc = libOut ^ "/relation-bomb-bound.rbc"
      val cerr = libOut ^ "/relation-bomb-bound.cerr"
      val out = libOut ^ "/relation-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "collections", "--library", "sqlite",
                      "--library", "csv", "--library", "relation",
                      fromRoot "tests/runner/relation-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.relation: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.relation: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libCubeBombBound () =
    let
      val rbc = libOut ^ "/cube-bomb-bound.rbc"
      val cerr = libOut ^ "/cube-bomb-bound.cerr"
      val out = libOut ^ "/cube-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "collections", "--library", "unicode", "--library", "pretty",
                      "--library", "digest", "--library", "json", "--library", "xml",
                      "--library", "calendar", "--library", "math", "--library", "rational",
                      "--library", "sqlite", "--library", "csv", "--library", "relation",
                      "--library", "cube",
                      fromRoot "tests/runner/cube-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.cube: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.cube: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libRealinfBombBound () =
    let
      val rbc = libOut ^ "/realinf-bomb-bound.rbc"
      val cerr = libOut ^ "/realinf-bomb-bound.cerr"
      val out = libOut ^ "/realinf-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "rational", "--library", "realinf",
                      fromRoot "tests/runner/realinf-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.realinf: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.realinf: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libYamlBombBound () =
    let
      val rbc = libOut ^ "/yaml-bomb-bound.rbc"
      val cerr = libOut ^ "/yaml-bomb-bound.cerr"
      val out = libOut ^ "/yaml-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "yaml",
                      fromRoot "tests/runner/yaml-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.yaml: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.yaml: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libYamlStreamBound () =
    let
      val rbc = libOut ^ "/yaml-stream-bound.rbc"
      val cerr = libOut ^ "/yaml-stream-bound.cerr"
      val out = libOut ^ "/yaml-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "yaml",
                      fromRoot "tests/runner/yaml-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.yaml: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.yaml: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libTomlBombBound () =
    let
      val rbc = libOut ^ "/toml-bomb-bound.rbc"
      val cerr = libOut ^ "/toml-bomb-bound.cerr"
      val out = libOut ^ "/toml-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "toml",
                      fromRoot "tests/runner/toml-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.toml: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.toml: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libTomlStreamBound () =
    let
      val rbc = libOut ^ "/toml-stream-bound.rbc"
      val cerr = libOut ^ "/toml-stream-bound.cerr"
      val out = libOut ^ "/toml-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "toml",
                      fromRoot "tests/runner/toml-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.toml: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.toml: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libMdBombBound () =
    let
      val rbc = libOut ^ "/md-bomb-bound.rbc"
      val cerr = libOut ^ "/md-bomb-bound.cerr"
      val out = libOut ^ "/md-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "yaml", "--library", "toml", "--library", "markdown", "--library", "markdown/frontmatter",
                      fromRoot "tests/runner/md-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.markdown: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.markdown: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libMdStreamBound () =
    let
      val rbc = libOut ^ "/md-stream-bound.rbc"
      val cerr = libOut ^ "/md-stream-bound.cerr"
      val out = libOut ^ "/md-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "markdown",
                      fromRoot "tests/runner/md-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.markdown: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.markdown: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libJsonBombBound () =
    let
      val rbc = libOut ^ "/json-bomb-bound.rbc"
      val cerr = libOut ^ "/json-bomb-bound.cerr"
      val out = libOut ^ "/json-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "json", "--library", "json/path",
                      fromRoot "tests/runner/json-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.json: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.json: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libJsonStreamBound () =
    let
      val rbc = libOut ^ "/json-stream-bound.rbc"
      val cerr = libOut ^ "/json-stream-bound.cerr"
      val out = libOut ^ "/json-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "json",
                      fromRoot "tests/runner/json-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.json: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.json: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libAsn1BombBound () =
    let
      val rbc = libOut ^ "/asn1-bomb-bound.rbc"
      val cerr = libOut ^ "/asn1-bomb-bound.cerr"
      val out = libOut ^ "/asn1-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "asn1",
                      fromRoot "tests/runner/asn1-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.asn1: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.asn1: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libAsn1StreamBound () =
    let
      val rbc = libOut ^ "/asn1-stream-bound.rbc"
      val cerr = libOut ^ "/asn1-stream-bound.cerr"
      val out = libOut ^ "/asn1-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "asn1",
                      fromRoot "tests/runner/asn1-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.asn1: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.asn1: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libIniBombBound () =
    let
      val rbc = libOut ^ "/ini-bomb-bound.rbc"
      val cerr = libOut ^ "/ini-bomb-bound.cerr"
      val out = libOut ^ "/ini-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "ini",
                      fromRoot "tests/runner/ini-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.ini: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.ini: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libIniStreamBound () =
    let
      val rbc = libOut ^ "/ini-stream-bound.rbc"
      val cerr = libOut ^ "/ini-stream-bound.cerr"
      val out = libOut ^ "/ini-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "ini",
                      fromRoot "tests/runner/ini-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.ini: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.ini: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libSgmlBombBound () =
    let
      val rbc = libOut ^ "/sgml-bomb-bound.rbc"
      val cerr = libOut ^ "/sgml-bomb-bound.cerr"
      val out = libOut ^ "/sgml-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "sgml",
                      fromRoot "tests/runner/sgml-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.sgml: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.sgml: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libSgmlStreamBound () =
    let
      val rbc = libOut ^ "/sgml-stream-bound.rbc"
      val cerr = libOut ^ "/sgml-stream-bound.cerr"
      val out = libOut ^ "/sgml-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "sgml",
                      fromRoot "tests/runner/sgml-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.sgml: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.sgml: bounded-memory streaming check failed: " ^ firstLine out)
    end

  fun libIdnaBombBound () =
    let
      val rbc = libOut ^ "/idna-bomb-bound.rbc"
      val cerr = libOut ^ "/idna-bomb-bound.cerr"
      val out = libOut ^ "/idna-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "unicode", "--library", "idna",
                      fromRoot "tests/runner/idna-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.idna: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.idna: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libZipBombBound () =
    let
      val rbc = libOut ^ "/zip-bomb-bound.rbc"
      val cerr = libOut ^ "/zip-bomb-bound.cerr"
      val out = libOut ^ "/zip-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "checksum", "--library", "encoding",
                      "--library", "compress", "--library", "archive", "--library", "zip",
                      fromRoot "tests/runner/zip-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.zip: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.zip: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libArjBombBound () =
    let
      val rbc = libOut ^ "/arj-bomb-bound.rbc"
      val cerr = libOut ^ "/arj-bomb-bound.cerr"
      val out = libOut ^ "/arj-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "checksum", "--library", "io", "--library", "encoding",
                      "--library", "compress", "--library", "archive", "--library", "arj",
                      fromRoot "tests/runner/arj-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.arj: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.arj: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libLhaBombBound () =
    let
      val rbc = libOut ^ "/lha-bomb-bound.rbc"
      val cerr = libOut ^ "/lha-bomb-bound.cerr"
      val out = libOut ^ "/lha-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "encoding",
                      "--library", "compress", "--library", "archive", "--library", "lha",
                      fromRoot "tests/runner/lha-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.lha: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.lha: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun lib7zBombBound () =
    let
      val rbc = libOut ^ "/7z-bomb-bound.rbc"
      val cerr = libOut ^ "/7z-bomb-bound.cerr"
      val out = libOut ^ "/7z-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "checksum", "--library", "encoding",
                      "--library", "compress", "--library", "archive", "--library", "crypto", "--library", "7z",
                      fromRoot "tests/runner/7z-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.7z: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.7z: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libTarBombBound () =
    let
      val rbc = libOut ^ "/tar-bomb-bound.rbc"
      val cerr = libOut ^ "/tar-bomb-bound.cerr"
      val out = libOut ^ "/tar-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "checksum", "--library", "calendar",
                      "--library", "compress", "--library", "archive", "--library", "tar",
                      fromRoot "tests/runner/tar-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.tar: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.tar: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libOoxmlBombBound () =
    let
      val rbc = libOut ^ "/ooxml-bomb-bound.rbc"
      val cerr = libOut ^ "/ooxml-bomb-bound.cerr"
      val out = libOut ^ "/ooxml-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "xml", "--library", "calendar",
                      "--library", "zip", "--library", "opc", "--library", "ooxml",
                      fromRoot "tests/runner/ooxml-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.ooxml: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.ooxml: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libRelaxNgStreamBound () =
    let
      val rbc = libOut ^ "/relaxng-stream-bound.rbc"
      val cerr = libOut ^ "/relaxng-stream-bound.cerr"
      val out = libOut ^ "/relaxng-stream-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "xml", "--library", "relaxng",
                      fromRoot "tests/runner/relaxng-stream-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.relaxng: stream-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc, "32"],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.relaxng: bounded-memory streaming/bomb check failed: " ^ firstLine out)
    end

  fun libOdfBombBound () =
    let
      val rbc = libOut ^ "/odf-bomb-bound.rbc"
      val cerr = libOut ^ "/odf-bomb-bound.cerr"
      val out = libOut ^ "/odf-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "xml", "--library", "zip", "--library", "xmldsig", "--library", "odf/package", "--library", "odf",
                      fromRoot "tests/runner/odf-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.odf: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.odf: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libPkiBombBound () =
    let
      val rbc = libOut ^ "/pki-bomb-bound.rbc"
      val cerr = libOut ^ "/pki-bomb-bound.cerr"
      val out = libOut ^ "/pki-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "calendar", "--library", "asn1",
                      "--library", "crypto", "--library", "pki",
                      fromRoot "tests/runner/pki-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.pki: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.pki: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libTlsBombBound () =
    let
      val rbc = libOut ^ "/tls-bomb-bound.rbc"
      val cerr = libOut ^ "/tls-bomb-bound.cerr"
      val out = libOut ^ "/tls-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "digest", "--library", "calendar",
                      "--library", "crypto", "--library", "pki", "--library", "net/addr",
                      "--library", "net", "--library", "tls",
                      fromRoot "tests/runner/tls-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.tls: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.tls: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libQuicBombBound () =
    let
      val rbc = libOut ^ "/quic-bomb-bound.rbc"
      val cerr = libOut ^ "/quic-bomb-bound.cerr"
      val out = libOut ^ "/quic-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "digest", "--library", "calendar", "--library", "pretty",
                      "--library", "crypto", "--library", "pki", "--library", "net/addr",
                      "--library", "net", "--library", "tls", "--library", "quic",
                      fromRoot "tests/runner/quic-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.quic: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.quic: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libHttpBombBound () =
    let
      val rbc = libOut ^ "/http-bomb-bound.rbc"
      val cerr = libOut ^ "/http-bomb-bound.cerr"
      val out = libOut ^ "/http-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "encoding", "--library", "idna", "--library", "uri",
                      "--library", "digest", "--library", "calendar", "--library", "pretty",
                      "--library", "json", "--library", "compress", "--library", "crypto",
                      "--library", "pki", "--library", "net/addr", "--library", "net",
                      "--library", "tls", "--library", "quic", "--library", "http",
                      fromRoot "tests/runner/http-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.http: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.http: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libMathmlBombBound () =
    let
      val rbc = libOut ^ "/mathml-bomb-bound.rbc"
      val cerr = libOut ^ "/mathml-bomb-bound.cerr"
      val out = libOut ^ "/mathml-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "encoding", "--library", "uri", "--library", "entities",
                      "--library", "pretty", "--library", "xml", "--library", "relaxng",
                      "--library", "color", "--library", "geom2d", "--library", "css",
                      "--library", "opentype", "--library", "image", "--library", "font",
                      "--library", "draw", "--library", "svg", "--library", "rational",
                      "--library", "math", "--library", "realinf", "--library", "logic",
                      "--library", "mathml",
                      fromRoot "tests/runner/mathml-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.mathml: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.mathml: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libRdfBombBound () =
    let
      val rbc = libOut ^ "/rdf-bomb-bound.rbc"
      val cerr = libOut ^ "/rdf-bomb-bound.cerr"
      val out = libOut ^ "/rdf-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "encoding", "--library", "uri", "--library", "entities",
                      "--library", "pretty", "--library", "xml", "--library", "xdm",
                      "--library", "xsd", "--library", "regex", "--library", "json",
                      "--library", "digest", "--library", "random", "--library", "calendar",
                      "--library", "rdf",
                      fromRoot "tests/runner/rdf-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.rdf: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.rdf: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libMidiBombBound () =
    let
      val rbc = libOut ^ "/midi-bomb-bound.rbc"
      val cerr = libOut ^ "/midi-bomb-bound.cerr"
      val out = libOut ^ "/midi-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "encoding", "--library", "pretty", "--library", "json",
                      "--library", "xml", "--library", "rational", "--library", "midi",
                      fromRoot "tests/runner/midi-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.midi: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.midi: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libWavBombBound () =
    let
      val rbc = libOut ^ "/wav-bomb-bound.rbc"
      val cerr = libOut ^ "/wav-bomb-bound.cerr"
      val out = libOut ^ "/wav-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "encoding", "--library", "random", "--library", "rational",
                      "--library", "riff", "--library", "audio", "--library", "wav",
                      fromRoot "tests/runner/wav-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.wav: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.wav: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libFlacBombBound () =
    let
      val rbc = libOut ^ "/flac-bomb-bound.rbc"
      val cerr = libOut ^ "/flac-bomb-bound.cerr"
      val out = libOut ^ "/flac-bomb-bound.out"
    in
      mkdirs libOut;
      if exec {cmd = [fromRoot "bin/rune", "-O2",
                      "--library", "binary", "--library", "collections", "--library", "unicode",
                      "--library", "encoding", "--library", "digest", "--library", "compress",
                      "--library", "random", "--library", "rational", "--library", "ogg",
                      "--library", "audio", "--library", "flac",
                      fromRoot "tests/runner/flac-bomb-bound.sml", "-o", rbc],
               dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
      then fail ("lib.flac: bomb-bound failed to compile: " ^ firstLine cerr)
      else if exec {cmd = [fromRoot "bin/runevm", "--heap-size", "16777216", "--heap-limit", "16777216", rbc],
                    dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
              andalso String.isPrefix "PASS " (firstLine out)
      then ()
      else fail ("lib.flac: bounded-memory bomb check failed: " ^ firstLine out)
    end

  fun libRuneOnlyExample build =
    case ExampleProjects.find build of
      NONE => fail ("lib.examples: unknown example project " ^ build)
    | SOME project =>
        let
          val slug = String.translate (fn #"/" => "-" | c => str c) (ExampleProjects.name build)
          val rbc = libOut ^ "/" ^ slug ^ ".rbc"
          val cerr = libOut ^ "/" ^ slug ^ ".cerr"
          val out = libOut ^ "/" ^ slug ^ ".out"
        in
          mkdirs libOut;
          if exec {cmd = [fromRoot "bin/rune"] @ ExampleProjects.arguments project @ ["-o", rbc],
                   dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 0} <> 0
          then fail ("lib.examples: " ^ build ^ " failed to compile: " ^ firstLine cerr)
          else if read cerr <> ""
          then fail ("lib.examples: " ^ build ^ " compiled with warnings: " ^ firstLine cerr)
          else if exec {cmd = [fromRoot "bin/runevm", rbc],
                        dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 0} = 0
          then ()
          else fail ("lib.examples: " ^ build ^ " failed to run: " ^ firstLine out)
        end

  (* ---- tests/flexrec *)
  val flexModes =
    [("binding", [0, 0, 0, 0, 0]), ("declaration", [1, 0, 0, 0, 0]), ("topdec-monomorphic", [1, 1, 1, 2, 0]),
     ("topdec", [1, 1, 1, 1, 0]), ("program", [1, 1, 1, 1, 1])]
  val flexPrograms = ["same_let", "next_dec", "in_structure", "two_types", "after_semicolon"]

  fun flexrecOne (mode, p, how) =
    let
      val out = run ^ "/flexrec"
      val () = mkdirs out
      val want = case List.find (fn (m, _) => m = mode) flexModes of
                   SOME (_, ws) => (case List.find (fn (q, _) => q = p) (ListPair.zip (flexPrograms, ws)) of
                                      SOME (_, w) => w | NONE => ~1)
                 | NONE => ~1
      (* the bytecode of each build its own: two jobs may run at once *)
      val rbc = out ^ "/" ^ p ^ "." ^ mode ^ "." ^ how ^ ".rbc"
      val err = out ^ "/" ^ p ^ "." ^ mode ^ "." ^ how ^ ".err"
      val code = exec {cmd = ["bin/rune", "--flex-records=" ^ mode] @ (if how = "units" then ["--units", "--no-cache"] else [])
                             @ ["tests/flexrec/" ^ p ^ ".sml", "-o", rbc], dir = NONE, stdin = "", stdout = err, stderr = err, timeout = 0}
      val name = "flexrec." ^ mode ^ "." ^ p ^ " (" ^ how ^ ")"
    in
      case want of
        1 =>
          if code <> 0 then fail (name ^ ": refused: " ^ firstLine err)
          else
            let
              val printed = rbc ^ ".out"
              val _ = exec {cmd = ["bin/runevm", rbc], dir = NONE, stdin = "", stdout = printed, stderr = "", timeout = 0}
              val got = String.concatWith "\n" (lines (read printed))
            in if got = (if p = "two_types" then "1two" else "1") then () else fail (name ^ ": printed " ^ got) end
      | w =>
          let val reason = if w = 2 then "type mismatch" else "unresolved flexible record"
          in if code <> 0 andalso contains (err, reason) then () else fail (name ^ ": not refused with " ^ reason) end
    end

  fun flexrecRepl p =
    let
      val out = run ^ "/flexrec"
      val () = mkdirs out
      val f = out ^ "/" ^ p ^ ".repl"
      val () = write (out ^ "/" ^ p ^ ".in", "use \"tests/flexrec/" ^ p ^ ".sml\";\n")
      val _ = exec {cmd = ["/bin/sh", "-c", "RUNE_CACHE= exec bin/rune-repl --no-init"], dir = NONE, stdin = out ^ "/" ^ p ^ ".in",
                    stdout = f, stderr = f, timeout = 120}
      val ls = lines (read f)
      val ok =
        if p = "after_semicolon" then contains (f, "unresolved flexible record")
        else List.exists (fn l => String.isSuffix "1" l orelse String.isSuffix "1two" l) ls
             andalso not (List.exists (fn l => String.isSubstring "error" l) ls)
    in if ok then () else fail ("flexrec.repl." ^ p) end

  (* ---- tests/overloading: E13's programs (docs/plans/correctness/linting.md)
     under every mode of --overloading and --free-tyvars, each held to what
     the implementation the mode follows did with it: compiled and run
     printing a line (Prints), the same with the warning of a new type
     (Warns), or refused for a free type variable (Free) or for a type
     mismatch (Mismatch) *)
  datatype outcome = Prints of string | Warns of string | Free | Mismatch
  val overloadPrograms = ["o_structure", "o_local", "o_next_dec", "o_after_semicolon", "o_let_fun", "o_let_val",
                          "o_same_val", "o_abstype", "o_functor_body", "o_across_functor"]
  val overloadModes =
    let val (a, r) = (Prints "4", Mismatch)
    in
      [("binding", [r, r, r, r, r, r, a, r, r, r]),          (* HaMLet *)
       ("declaration", [r, r, r, r, a, a, a, a, r, r]),      (* SML/NJ, MLKit *)
       ("toplevel", [a, a, r, r, a, a, a, a, r, r]),         (* Moscow ML *)
       ("topdec", [a, a, a, r, a, a, a, a, r, a])]           (* MLton, Poly/ML *)
    end
  val freePrograms = ["f_ref_alone", "f_ref_next_dec", "f_ref_after_semicolon", "f_ref_in_structure", "f_append_alone",
                      "f_functor_result", "f_functor_two"]
  val freeModes =
    let val (f, m) = (Free, Mismatch)
    in
      [("refuse", [f, Prints "1", f, Prints "1", f, f, f]),                                   (* HaMLet *)
       ("monotype", [Warns "ok", Prints "1", m, Prints "1", Warns "0", m, m]),                 (* Poly/ML *)
       ("dummy", [Warns "ok", m, m, m, Warns "0", m, m]),                                      (* SML/NJ *)
       ("later", [f, Prints "1", Prints "1", Prints "1", f, Prints "1", m]),                    (* MLKit, Moscow ML *)
       ("later-monotype", [Warns "ok", Prints "1", Prints "1", Prints "1", Warns "0", Prints "1", m])]  (* MLton *)
    end

  fun overloadingOne (option, mode, p, how) =
    let
      val out = run ^ "/overloading"
      val () = mkdirs out
      val (programs, modes) = if option = "overloading" then (overloadPrograms, overloadModes) else (freePrograms, freeModes)
      val want = case List.find (fn (m, _) => m = mode) modes of
                   SOME (_, ws) => Option.map #2 (List.find (fn (q, _) => q = p) (ListPair.zip (programs, ws)))
                 | NONE => NONE
      val rbc = out ^ "/" ^ p ^ "." ^ mode ^ "." ^ how ^ ".rbc"
      val err = out ^ "/" ^ p ^ "." ^ mode ^ "." ^ how ^ ".err"
      val code = exec {cmd = ["bin/rune", "--" ^ option ^ "=" ^ mode] @ (if how = "units" then ["--units", "--no-cache"] else [])
                             @ ["tests/overloading/" ^ p ^ ".sml", "-o", rbc], dir = NONE, stdin = "", stdout = err, stderr = err,
                       timeout = 0}
      val name = option ^ "." ^ mode ^ "." ^ p ^ " (" ^ how ^ ")"
      fun runs (line, warned) =
        if code <> 0 then fail (name ^ ": refused: " ^ firstLine err)
        else if warned <> contains (err, "it is made a new type") then
          fail (name ^ (if warned then ": no warning of a new type" else ": a warning: " ^ firstLine err))
        else
          let
            val printed = rbc ^ ".out"
            val _ = exec {cmd = ["bin/runevm", rbc], dir = NONE, stdin = "", stdout = printed, stderr = "", timeout = 0}
            val got = String.concatWith "\n" (lines (read printed))
          in if got = line then () else fail (name ^ ": printed " ^ got) end
      fun refused reasons =
        if code <> 0 andalso List.exists (fn r => contains (err, r)) reasons then ()
        else fail (name ^ ": not refused with " ^ String.concatWith " or " reasons ^ ": " ^ firstLine err)
    in
      case want of
        SOME (Prints line) => runs (line, false)
      | SOME (Warns line) => runs (line, true)
      | SOME Free => refused ["cannot be generalised", "nothing after it determines"]
      | SOME Mismatch => refused ["type mismatch"]
      | NONE => fail (name ^ ": no such mode or program")
    end

  (* the REPL: a topdec compiled at once (--overloading=topdec), and the end
     of each input the end of what --free-tyvars=later waits for *)
  fun overloadingRepl (option, mode, p) =
    let
      val out = run ^ "/overloading"
      val () = mkdirs out
      val f = out ^ "/" ^ p ^ "." ^ mode ^ ".repl"
      val () = write (out ^ "/" ^ p ^ ".in", "use \"tests/overloading/" ^ p ^ ".sml\";\n")
      val _ = exec {cmd = ["/bin/sh", "-c", "RUNE_CACHE= exec bin/rune-repl --no-init --" ^ option ^ "=" ^ mode], dir = NONE,
                    stdin = out ^ "/" ^ p ^ ".in", stdout = f, stderr = f, timeout = 120}
      val ls = lines (read f)
      fun printed s = List.exists (fn l => String.isSuffix s l) ls andalso not (List.exists (fn l => String.isSubstring "error" l) ls)
      val ok =
        case (option, mode, p) of
          ("overloading", "topdec", "o_next_dec") => printed "4"
        | ("free-tyvars", "later", "f_ref_next_dec") => printed "1"
        (* refused at the end of the input: the inputs after it do not determine it *)
        | ("free-tyvars", "later", "f_ref_after_semicolon") => contains (f, "nothing after it determines")
        | ("free-tyvars", "monotype", "f_ref_alone") => contains (f, "it is made a new type") andalso contains (f, "?.X1 list ref")
        | _ => false
    in if ok then () else fail ("overloading.repl." ^ option ^ "." ^ mode ^ "." ^ p) end

  (* the cache: each mode is a configuration of its own, so that a unit
     compiled under one is not taken under another *)
  fun overloadingCache () =
    let
      val out = run ^ "/overloading/cache"
      val () = (rmTree out; mkdirs out)
      fun compile (option, p) =
        exec {cmd = ["bin/rune", "--units", "--cache-dir", out ^ "/cache", option, "tests/overloading/" ^ p ^ ".sml",
                     "-o", out ^ "/" ^ p ^ ".rbc"], dir = NONE, stdin = "", stdout = out ^ "/err", stderr = out ^ "/err", timeout = 0}
      fun check (what, ok) = if ok then () else fail ("overloading.cache: " ^ what ^ ": " ^ firstLine (out ^ "/err"))
    in
      check ("topdec accepts", compile ("--overloading=topdec", "o_next_dec") = 0);
      check ("toplevel refuses after it", compile ("--overloading=toplevel", "o_next_dec") <> 0);
      check ("later accepts", compile ("--free-tyvars=later", "f_ref_after_semicolon") = 0);
      check ("refuse refuses after it", compile ("--free-tyvars=refuse", "f_ref_after_semicolon") <> 0)
    end

  (* ---- tests/compiler: the compiler's output and its budgets *)
  fun compilerProtection rune =
    let
      val dir = run ^ "/compiler/" ^ String.translate (fn #"/" => "_" | c => str c) rune
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun r (args, limit) =
        exec {cmd = ["/bin/sh", "-c", (case limit of SOME n => "ulimit -f " ^ Int.toString n ^ "; " | NONE => "")
                                       ^ "ulimit -c 0; exec \"$0\" \"$@\"", fromRoot rune] @ args,
              dir = SOME dir, stdin = "", stdout = f "out", stderr = f "err", timeout = 60}
      fun check (what, ok) = if ok then () else fail ("compiler." ^ what)
      val () = check ("clock contract: compiled",
                      r (["--target=registers", fromRoot "tests/compiler/pass-clock-prefix.sml",
                          fromRoot "lib/compiler/util/pass.sml",
                          fromRoot "tests/compiler/pass-clock.sml", "-o", "pass-clock.rbc"], NONE) = 0)
      val () = check ("clock contract: executed",
                      exec {cmd = [fromRoot "bin/runevm", "pass-clock.rbc"], dir = SOME dir,
                            stdin = "", stdout = f "clock.out", stderr = f "clock.err", timeout = 60} = 0
                      andalso read (f "clock.out") = "pass clock contract: ok\n")
      val () = write (f "input.sml", "val _ = print \"42\\n\"\n")
      val () = write (f "second.sml", "val answer = 42\n")
      val input = read (f "input.sml") and second = read (f "second.sml")
      fun refusedSame dest =
        r (["-o", dest, "input.sml", "second.sml"], NONE) <> 0 andalso contains (f "err", "output must differ")
        andalso read (f "input.sml") = input andalso read (f "second.sml") = second
      val () = check ("overlap", List.all refusedSame ["input.sml", dir ^ "/./input.sml", "second.sml"])
      val () = Posix.FileSys.symlink {old = f "input.sml", new = f "alias.sml"}
      val () = Posix.FileSys.link {old = f "input.sml", new = f "hard.sml"}
      val () = check ("aliases", List.all (fn a => r (["-o", a, "input.sml"], NONE) <> 0 andalso contains (f "err", "output must differ")
                                                   andalso read (f "input.sml") = input) ["alias.sml", "hard.sml"])
      (* atomic output: a file the size limit stops, or a compile that fails,
         leaves the old file *)
      val () = OS.FileSys.remove (f "alias.sml")
      val () = OS.FileSys.remove (f "hard.sml")
      val () = write (f "output.rbc", "previous bytecode")
      val () = write (f "input.sml", "val _ = print \"" ^ CharVector.tabulate (8192, fn _ => #"x") ^ "\"")
      val () = check ("atomic: limited", r (["-o", "output.rbc", "input.sml"], SOME 1) <> 0 andalso read (f "output.rbc") = "previous bytecode")
      val () = check ("atomic: written", r (["-o", "output.rbc", "input.sml"], NONE) = 0 andalso String.isPrefix "RUNE" (read (f "output.rbc")))
      val written = read (f "output.rbc")
      val () = write (f "input.sml", "val x = missingName")
      val () = check ("atomic: failed", r (["-o", "output.rbc", "input.sml"], NONE) <> 0 andalso read (f "output.rbc") = written)
      val () = check ("budgets: arguments",
                      List.all (fn flag => List.all (fn bad => r ([flag ^ "=" ^ bad, "input.sml"], NONE) <> 0
                                                               andalso contains (f "err", "requires a positive integer"))
                                                    ["", "0", "-1", "+1", "1x", "1.5", "999999999999999999999999"])
                               ["--type-work", "--match-work"])
      val () = write (f "input.sml", "val f = fn true => 1 | false => 2")
      fun tc flag = r (["--no-prelude", "--typecheck-only", flag, "input.sml"], NONE)
      val () = check ("budgets: match", tc "--match-work=1" <> 0 andalso contains (f "err", "match analysis exceeds 1 steps")
                                        andalso tc "--match-work=1000" = 0)
      val () = check ("budgets: type", tc "--type-work=1" <> 0 andalso contains (f "err", "type inference exceeds 1 steps")
                                       andalso tc "--type-work=10000" = 0)
      (* f applied n times: MLton's regression exponential, a type of 2^n
         nodes as a tree *)
      fun applied n = "fun f x = x\nfun g y = " ^ String.concat (List.tabulate (n, fn _ => "f ")) ^ "y\nval _ = g 3\n"
      (* types shared while inferred and, hash-consed, once translated: at
         32 applications some 300 steps of inference and 6400 of
         translation *)
      val () = write (f "input.sml", applied 32)
      val () =
        check ("budgets: shared types",
               r (["--no-prelude", "--typecheck-only", "--type-work=1000", "input.sml"], NONE) = 0
               andalso r (["--no-prelude", "--type-work=20000", "-o", "output.rbc", "input.sml"], NONE) = 0)
      (* the translation has a budget of its own, a step for each node of
         each type it converts, and of a big type each shared node once: at
         128 applications some 1200 steps of inference and 32000 of
         translation *)
      val () = write (f "input.sml", applied 128)
      val () =
        check ("budgets: translation",
               r (["--no-prelude", "--type-work=4000", "-o", "output.rbc", "input.sml"], NONE) <> 0
               andalso contains (f "err", "type translation exceeds 4000 steps")
               andalso r (["--no-prelude", "--type-work=100000", "-o", "output.rbc", "input.sml"], NONE) = 0)
      (* --functor-budget (D13; functors-units M8): functors nested 6 deep,
         each body applying the one below twice, which static interpretation
         would copy 127 times; the expansion copies them all within the
         default budget, and within a small one no more Mid nodes for the
         top-level application than the budget, leaving the rest calls, and
         none at 0 (--pass-stats=expand) *)
      val () =
        write (f "input.sml",
               String.concatWith "\n"
                 (["signature ARG = sig type t val x : t val f : t -> t end",
                   "functor F0 (X : ARG) = struct val a = X.f X.x type t = X.t val x = X.x val f = X.f end"]
                  @ List.tabulate (6, fn i =>
                      "functor F" ^ Int.toString (i + 1) ^ " (X : ARG) = struct structure N1 = F" ^ Int.toString i
                      ^ " (X) structure N2 = F" ^ Int.toString i ^ " (X) val a = X.f X.x type t = X.t val x = X.x val f = X.f end")
                  @ ["structure R = F6 (struct type t = int val x = 1 fun f (y : int) = y end)\n"]))
      (* the expand line's numbers: expanded, left calls, past the budget,
         the most nodes copied for a top-level application *)
      fun expansion budget =
        if r (["--no-prelude", "--pass-stats=expand"] @ (case budget of SOME n => ["--functor-budget=" ^ Int.toString n] | NONE => [])
              @ ["-o", "output.rbc", "input.sml"], NONE) <> 0 then NONE
        else
          case List.find (String.isPrefix "expand: ") (lines (read (f "err"))) of
            NONE => NONE
          | SOME l =>
              case List.mapPartial Int.fromString (String.tokens (fn c => Char.isSpace c orelse c = #"(" orelse c = #",") l) of
                [expanded, left, past, _, most] => SOME (expanded, left, past, most)
              | _ => NONE
      val () = check ("budgets: functors, the default copies all",
                      case expansion NONE of SOME (127, 0, 0, _) => true | _ => false)
      val () = check ("budgets: functors, a small budget bounds the copies",
                      case expansion (SOME 500) of
                        SOME (expanded, left, past, most) => expanded > 0 andalso left > 0 andalso past > 0 andalso most <= 500
                      | NONE => false)
      val () = check ("budgets: functors, none at 0",
                      case expansion (SOME 0) of SOME (0, left, _, 0) => left > 0 | _ => false)
      (* --pass-stats=elab: a line for each top-level declaration, its time by
         context and operation adding up to its total, and its counters, which
         do not depend on the machine (docs/ir.md, The elaborator's counters) *)
      val () = write (f "input.sml", "signature A = sig type t val x : t end\n"
                                     ^ "signature B = sig structure P : A structure Q : A sharing P = Q\n"
                                     ^ "  type u sharing type u = P.t end where type u = int\n"
                                     ^ "functor F (X : A) = struct val y = X.x datatype d = D of X.t end\n"
                                     ^ "functor G (Y : A) = struct structure S = F (Y) val z = S.y end\n"
                                     ^ "structure M = struct type t = int val x = 3 end\n"
                                     ^ "structure N = G (M)\n"
                                     ^ "val v = N.z + 1\n")
      val () = check ("pass-stats=elab: compiled",
                      r (["--no-prelude", "--typecheck-only", "--pass-stats=elab", "input.sml"], NONE) = 0)
      val elab = List.map (String.tokens Char.isSpace) (List.filter (String.isPrefix "elab ") (lines (read (f "err"))))
      fun fieldsOf l = List.mapPartial (fn w => case String.fields (fn c => c = #"=") w of [k, v] => SOME (k, v) | _ => NONE)
                                       (if length l > 4 then List.drop (l, 4) else [])
      (* input.sml's declarations, each by its first line and with the
         counters of its last *)
      val mine = List.mapPartial (fn _ :: at :: kind :: name :: _ =>
                                       if String.isPrefix "input.sml:" at then SOME (kind ^ " " ^ name) else NONE
                                   | _ => NONE) elab
      val names = List.foldl (fn (n, ns) => if List.exists (fn x => x = n) ns then ns else ns @ [n]) [] mine
      fun countersIn elab name =
        case List.filter (fn _ :: at :: kind :: n :: _ => String.isPrefix "input.sml:" at andalso kind ^ " " ^ n = name
                           | _ => false) elab of
          [] => []
        | ls => fieldsOf (List.last ls)
      fun getIn elab name k = Option.map #2 (List.find (fn (k', _) => k' = k) (countersIn elab name))
      fun get name k = getIn elab name k
      fun number v = getOpt (IntInf.fromString v, ~1)
      fun adds l =
        let
          val fs = fieldsOf l
          val cells = List.foldl (fn ((k, v), s) =>
                                     case String.fields (fn c => c = #".") k of
                                       context :: _ :: _ =>
                                         if List.exists (fn c => c = context) ["top", "fundecl", "appcode", "appcheck"]
                                         then s + number v else s
                                     | _ => s) 0 fs
        in
          case List.find (fn (k, _) => k = "total") fs of SOME (_, t) => number t = cells | NONE => false
        end
      val () = check ("pass-stats=elab: the declarations",
                      names = ["signature A", "signature B", "functor F", "functor G", "structure M", "structure N", "core -"])
      val () = check ("pass-stats=elab: the deferred line last",
                      case List.rev elab of (_ :: a :: b :: c :: _) :: _ => [a, b, c] = ["-", "deferred", "-"] | _ => false)
      val () = check ("pass-stats=elab: the times add up", List.all adds elab)
      val () = check ("pass-stats=elab: signature B",
                      List.map (get "signature B") ["share.types", "share.structures", "where", "inst"]
                      = [SOME "2", SOME "1", SOME "1", SOME "2"])
      val () = check ("pass-stats=elab: functor G",
                      List.map (get "functor G") ["fundecl", "app.check", "app.code", "match"] = [SOME "1", SOME "1", NONE, SOME "1"])
      (* N's application of G is typed by G's signature, and no copy of G's
         body applies F again: checked only, and compiled, where the
         application makes code, a call of G's function (docs/ir.md,
         Functors compiled once) *)
      val () = check ("pass-stats=elab: structure N",
                      List.map (get "structure N") ["app.code", "app.depth", "app.check"] = [NONE, SOME "1", SOME "1"])
      val () = check ("pass-stats=elab: compiled",
                      r (["--no-prelude", "--pass-stats=elab", "-o", "output.rbc", "input.sml"], NONE) = 0)
      val compiled = List.map (String.tokens Char.isSpace) (List.filter (String.isPrefix "elab ") (lines (read (f "err"))))
      val () = check ("pass-stats=elab: structure N compiled",
                      List.map (getIn compiled "structure N") ["app.code", "app.depth", "app.check"] = [SOME "1", SOME "1", NONE])
      val () = check ("pass-stats=elab: another kind refused",
                      r (["--no-prelude", "--typecheck-only", "--pass-stats=types", "input.sml"], NONE) <> 0
                      andalso contains (f "err", "--pass-stats= requires elab"))
      (* no check changes what the compiler makes, a unit's basis among it:
         --mid-roundtrip read Mid back with stamps from the elaborator's
         counter, which a unit's basis then counted (linting roadmap, M1) *)
      val () = write (f "a.sml", "datatype shape = Circle of int | Square of int * int\n"
                                 ^ "fun area (Circle r) = 3 * r * r | area (Square (w, h)) = w * h\n"
                                 ^ "val shapes = [Circle 2, Square (3, 4)]\n")
      val () = write (f "b.sml", "structure S = struct datatype t = A | B of shape fun f A = 0 | f (B s) = area s end\n"
                                 ^ "fun sum [] = 0 | sum (s :: ss) = area s + sum ss\n"
                                 ^ "val total = sum shapes + S.f (S.B (Circle 1))\n")
      fun emitted (d, flags) =
        (rmTree (f d);
         r (["--units", "--no-prelude", "--no-cache", "--emit-units", d] @ flags @ ["-o", d ^ ".rbc", "a.sml", "b.sml"], NONE) = 0)
      fun unitFiles d = sort (List.filter (fn x => x <> "units") (if isDir (f d) then entries (f d) else []))
      val () = check ("lint: the same units, bases and all",
                      emitted ("plain", []) andalso emitted ("roundtrip", ["--lint", "--mid-roundtrip"])
                      andalso unitFiles "plain" = ["0000-a.rbi", "0000-a.rbu", "0001-b.rbi", "0001-b.rbu", "sources"]
                      andalso unitFiles "plain" = unitFiles "roundtrip"
                      andalso List.all (fn x => same (f ("plain/" ^ x), f ("roundtrip/" ^ x))) (unitFiles "plain")
                      andalso same (f "plain.rbc", f "roundtrip.rbc"))
      (* --pass-stats counts each check at every depth, a line `check KEY: N
         runs, T s` (and its instructions on Rune's own build), the stages of
         a unit, and their checks, running inside unit-passes *)
      fun checkLine l =
        case String.tokens (fn c => c = #" " orelse c = #":" orelse c = #",") l of
          "check" :: key :: runs :: _ => Option.map (fn n => (key, n)) (Int.fromString runs)
        | _ => NONE
      val () = check ("pass-stats: the checks at every depth",
                      r (["--units", "--no-prelude", "--no-cache", "--lint", "--mid-roundtrip", "--pass-stats", "-o", "checks.rbc",
                          "a.sml", "b.sml"], NONE) = 0
                      andalso
                      let val checked = List.mapPartial checkLine (lines (read (f "err")))
                      in List.all (fn k => List.exists (fn (k', n) => k' = k andalso n = 2) checked)
                                  ["translate", "mid", "mid-roundtrip", "lower", "results"]
                      end)
      (* --pass-stats accounts for the whole compile (docs/plans/performance.md, M1):
         a line `pass NAME: N nodes, T s` per stage, then
         `total: T s processor time, S s in the stages (P%)`, the process's
         processor time from its start and the sum of the outermost stages.
         The stages must add up to the total, to within the rounding of the
         lines and a share of the total that the host's clock needs, and the
         process must have taken no more than the total, but for what the VM
         does after the last line (it exits). A piece of the compile that no
         stage times shows here. The share is 2%, and 15% on SML/NJ's
         builds, whose processor time counts the collector's twice (its
         Timer.checkCPUTimer adds the collector's time to a user time that
         holds it already): a total may be more than what the process took,
         and a minor collection in the driver's code, between two stages, is
         a gap -- on SML/NJ 110.99.9 1 to 5% of this compile on a quiet
         machine and up to 10% at a load of 30 to 40, under 1% with an
         allocation area of 4 MB. A gap cannot be more than the time counted
         twice, the collector's, 14 to 17% of SML/NJ's total here; the other
         hosts, which compile the same code, hold every stage to 2%. A share,
         not a fixed margin: a loaded machine makes the compile longer. *)
      fun children () = let val {cutime, cstime, ...} = Posix.ProcEnv.times () in Time.toReal (Time.+ (cutime, cstime)) end
      fun split sep s =
        let val (a, b) = Substring.position sep (Substring.full s)
        in if Substring.isEmpty b then NONE else SOME (Substring.string a, Substring.string (Substring.triml (size sep) b)) end
      fun stage l =
        case split ": " l of
          SOME (name, rest) =>
            (case split ", " rest of
               SOME (nodes, secs) =>
                 if String.isPrefix "pass " name andalso String.isSuffix " nodes" nodes andalso String.isSuffix " s" secs
                    andalso not (String.isSubstring ", " secs)
                 then Option.map (fn t => (String.extract (name, 5, NONE), t)) (Real.fromString (String.substring (secs, 0, size secs - 2)))
                 else NONE
             | NONE => NONE)
        | NONE => NONE
      val start = children ()
      val code = r (["--target=stack", "--pass-stats", "-o", "sigs.rbc", fromRoot "tests/perf/compile-sigs.sml"], NONE)
      val process = children () - start
      val ls = lines (read (f "err"))
      val stages = List.mapPartial stage (if null ls then [] else List.take (ls, length ls - 1))
      val checks = List.filter (String.isPrefix "check ") ls
      val names = List.map #1 stages
      val added = List.foldl (fn ((_, t), s) => s + t) 0.0 stages
      val n = real (length stages)
      val (total, inside) =
        case (if null ls then [] else String.tokens Char.isSpace (List.last ls)) of
          "total:" :: t :: "s" :: "processor" :: "time," :: i :: _ => (Real.fromString t, Real.fromString i)
        | _ => (NONE, NONE)
    in
      check ("pass-stats: compiled", code = 0);
      check ("pass-stats: a stage or a check per line", length stages + length checks = length ls - 1);
      check ("pass-stats: the stages",
             List.all (fn w => List.exists (fn x => x = w) names)
                      ["startup", "lex", "select", "parse", "elaborate", "translate", "mid", "midcanon", "lower", "stack", "emit",
                       "stats"]);
      check ("pass-stats: no stage below zero", List.all (fn (_, t) => t >= 0.0) stages);
      case (total, inside) of
        (SOME total, SOME inside) =>
          (check ("pass-stats: the stages add up to the line", Real.abs (added - inside) <= 0.0005 * n + 0.001);
           check ("pass-stats: the stages add up to the compile",
                  total - added <= 0.001 * n + (if String.isSubstring "smlnj" rune then 0.15 else 0.02) * total);
           check ("pass-stats: the process took no more than the total", process <= 1.10 * total + 0.05))
      | _ => check ("pass-stats: the last line is the total", false)
    end

  (* ---- tests/compiler: AstLint's rules, each refused where the datum it
     checks is corrupted (RUNE_ASTLINT_FAULT, the linting roadmap's M12):
     tests/compiler/astlint-faults.sml compiles at --lint=2, and with each
     fault stops with its rule's message *)
  val astlintFaults =
    [("instance", "[41 instance] constructor B at"), ("wildcard", "[41 instance] constructor B's argument"),
     ("raise", "[13 match] a clause of g"), ("nil", "[35 instance] [] at"), ("constant", "[E constant]"),
     ("select", "[38 record] #1 of"), ("flex", "[38 record] a flexible record left open"),
     ("binder", "[13 match] a clause of f: exn expected"), ("scope", "[4.6 scope]"), ("generalise", "[15 Clos]"),
     ("equality", "[4.9 equality] datatype t"), ("result", "[result] f: its scheme"), ("enrich", "[5.5 enrichment] v: int in the structure"),
     ("identity", "[5.5 identity] value v: another variable"), ("match", "[5.6 match] type u must admit equality"),
     ("signature", "[79 val] value v:"), ("sharing", "[78 sharing] type"), ("fresh", "[65 instance] type p: its name is not new"),
     ("apply", "[5.5 enrichment] type u is not in the structure"), ("functor", "[86 functor] functor F: a type its body made")]
  fun astlintFaultTests () =
    let
      val dir = run ^ "/compiler/astlint"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun compile fault =
        exec {cmd = ["/bin/sh", "-c", "RUNE_LINT=2 RUNE_ASTLINT_FAULT=" ^ fault
                                     ^ " exec bin/rune --no-prelude --typecheck-only tests/compiler/astlint-faults.sml"],
              dir = NONE, stdin = "", stdout = f (fault ^ ".err"), stderr = f (fault ^ ".err"), timeout = 300}
    in
      if compile "" = 0 then () else fail ("astlint-faults: the program is refused: " ^ firstLine (f ".err"));
      List.app (fn (fault, msg) =>
                  if compile fault = 0 then fail ("astlint-faults: " ^ fault ^ ": compiled")
                  else if contains (f (fault ^ ".err"), "lint after astlint") andalso contains (f (fault ^ ".err"), msg) then ()
                  else fail ("astlint-faults: " ^ fault ^ ": not refused with " ^ msg ^ ": " ^ firstLine (f (fault ^ ".err"))))
               astlintFaults
    end

  (* ---- tests/compiler: the rules of a check that no program the compiler
     makes breaks, each refused on IR made by hand (lint-tests.build) *)
  fun lintRules () =
    let
      val dir = run ^ "/compiler/lint-rules"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
    in
      if exec {cmd = ["bin/rune", "--build", "tests/compiler/lint-tests.build", "-o", f "lint-tests.rbc"], dir = NONE, stdin = "",
               stdout = f "cerr", stderr = f "cerr", timeout = 600} <> 0
      then fail ("compiler.lint-rules: does not compile: " ^ firstLine (f "cerr"))
      else
        let
          val code = exec {cmd = ["bin/runevm", f "lint-tests.rbc"], dir = NONE, stdin = "", stdout = f "out", stderr = f "err",
                           timeout = 120}
          val ls = lines (read (f "out"))
        in
          List.app (fn l => if String.isPrefix "FAIL " l then say (l ^ "\n") else ()) ls;
          if code = 0 andalso List.length (List.filter (String.isPrefix "PASS ") ls) >= 175 then ()
          else fail ("compiler.lint-rules: exit " ^ Int.toString code ^ ", " ^ Int.toString (List.length ls) ^ " lines: "
                     ^ firstLine (f "err"))
        end
    end

  (* ---- the names --passes, --dump-before and --dump-after give: one that
     no optional pass or stage has is refused, with the names there are
     (the haskell98 roadmap's M4: it was accepted, and ran no optional pass
     or printed nothing), and the others are taken, none at all among them *)
  fun passNames () =
    let
      val dir = run ^ "/compiler/pass-names"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun rune (n, flags) =
        exec {cmd = ["bin/rune", "--no-prelude"] @ flags @ ["-o", f (n ^ ".rbc"), "tests/ir/mid.sml"], dir = NONE, stdin = "",
              stdout = f (n ^ ".out"), stderr = f (n ^ ".err"), timeout = 300}
      val optional = "expand, shake, lift, workers, simplify, refs, uncurry, trees, inline, specialise, equality, results"
      val stages = "lex, select, parse, elaborate, translate, mid, midcanon, expand, shake, lift, workers, simplify, refs, "
                   ^ "uncurry, lower, stack, registers, emit, all"
      val refused =
        [("passes", ["--passes=shake,nosuchpass"], "rune: --passes=P,... requires an optional pass of " ^ optional ^ ", not nosuchpass"),
         ("passes-stage", ["--passes=lower"], "rune: --passes=P,... requires an optional pass of " ^ optional ^ ", not lower"),
         ("dump-after", ["--dump-after=nosuchpass"], "rune: --dump-after=P requires a stage of " ^ stages ^ ", not nosuchpass"),
         ("dump-before", ["--dump-before=nosuchpass"], "rune: --dump-before=P requires a stage of " ^ stages ^ ", not nosuchpass")]
      val taken = [("none", ["--passes="]), ("some", ["--passes=shake,simplify,inline"]), ("dump", ["--dump-after=simplify"]),
                   ("uncurry", ["--passes=uncurry", "--dump-after=uncurry"]),
                   ("all", ["--dump-before=all", "--dump-after=all"])]
    in
      List.app (fn (n, flags, msg) =>
                  if rune (n, flags) = 0 then fail ("compiler.pass-names: " ^ n ^ ": accepted")
                  else if firstLine (f (n ^ ".err")) = msg then ()
                  else fail ("compiler.pass-names: " ^ n ^ ": refused with " ^ firstLine (f (n ^ ".err")) ^ ", not " ^ msg))
               refused;
      List.app (fn (n, flags) =>
                  if rune (n, flags) = 0 then ()
                  else fail ("compiler.pass-names: " ^ n ^ ": refused: " ^ firstLine (f (n ^ ".err"))))
               taken;
      if contains (f "dump.out", "(* after simplify *)") then () else fail "compiler.pass-names: --dump-after=simplify printed no dump";
      if contains (f "uncurry.out", "(* after uncurry *)") then () else fail "compiler.pass-names: --dump-after=uncurry printed no dump"
    end

  (* ---- a client of the compiler from Mid on (the haskell98 roadmap's M4):
     built from the layer alone (lib/compiler/mid.build), where a name of
     the elaborator does not compile; Mid's text through its list of passes,
     each edit of it, linted at level 3, to the same bytes as through Rune's
     list (Pipeline); and an edit that is real: without workers and refs the
     program allocates a tuple at each of its 3,628,800 steps, 304 bytes
     against 87,091,544 at E11 *)
  fun midClient () =
    let
      val dir = run ^ "/compiler/mid-client"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun build b =
        exec {cmd = ["bin/rune", "--build", "tests/compiler/" ^ b ^ ".build", "-o", f (b ^ ".rbc")], dir = NONE, stdin = "",
              stdout = f (b ^ ".cerr"), stderr = f (b ^ ".cerr"), timeout = 600}
      val lists =
        [("none", "shake lift workers simplify refs uncurry shake", []), ("remove", "shake lift simplify uncurry shake", []),
         ("insert", "shake lift client workers simplify refs uncurry shake", ["client saw 2 functions"]),
         ("replace", "shake lift workers simplify refs uncurry shake", [])]
      fun client (b, e) =
        exec {cmd = ["/usr/bin/env", "RUNE_LINT=3", "bin/runevm", f (b ^ ".rbc"), e, f (b ^ "-" ^ e ^ ".rbc")], dir = NONE,
              stdin = "", stdout = f (b ^ "-" ^ e ^ ".out"), stderr = f (b ^ "-" ^ e ^ ".err"), timeout = 300}
      fun runs (b, e) =
        exec {cmd = ["bin/runevm", "--count", f (b ^ "-" ^ e ^ ".rbc")], dir = NONE, stdin = "",
              stdout = f (b ^ "-" ^ e ^ ".run"), stderr = f (b ^ "-" ^ e ^ ".count"), timeout = 300} = 0
        andalso read (f (b ^ "-" ^ e ^ ".run")) = "6584096534401"
      (* the bytes the program allocated, from runevm --count *)
      fun allocated (b, e) =
        case List.find (String.isPrefix "runevm: count: ") (lines (read (f (b ^ "-" ^ e ^ ".count")))) of
          SOME l => (case String.tokens Char.isSpace l of
                       [_, _, _, _, bytes, _, _, _] => Int.fromString bytes
                     | _ => NONE)
        | NONE => NONE
      fun one (e, list, more) =
        if client ("mid-client", e) <> 0 then fail ("compiler.mid-client: " ^ e ^ ": " ^ firstLine (f ("mid-client-" ^ e ^ ".err")))
        else if client ("pipeline-client", e) <> 0
        then fail ("compiler.mid-client: " ^ e ^ " on Pipeline: " ^ firstLine (f ("pipeline-client-" ^ e ^ ".err")))
        else
          (if lines (read (f ("mid-client-" ^ e ^ ".out"))) = list :: more then ()
           else fail ("compiler.mid-client: " ^ e ^ ": printed " ^ firstLine (f ("mid-client-" ^ e ^ ".out")) ^ ", not " ^ list);
           if lines (read (f ("pipeline-client-" ^ e ^ ".out"))) = ("expand " ^ list) :: more then ()
           else fail ("compiler.mid-client: " ^ e ^ " on Pipeline: printed " ^ firstLine (f ("pipeline-client-" ^ e ^ ".out")));
           if same (f ("mid-client-" ^ e ^ ".rbc"), f ("pipeline-client-" ^ e ^ ".rbc")) then ()
           else fail ("compiler.mid-client: " ^ e ^ ": other bytes than on Pipeline");
           if runs ("mid-client", e) then () else fail ("compiler.mid-client: " ^ e ^ ": its program printed "
                                                        ^ firstLine (f ("mid-client-" ^ e ^ ".run"))))
    in
      if build "mid-client" <> 0 then fail ("compiler.mid-client: does not compile: " ^ firstLine (f "mid-client.cerr"))
      else if build "pipeline-client" <> 0
      then fail ("compiler.mid-client: pipeline-client does not compile: " ^ firstLine (f "pipeline-client.cerr"))
      else
        (List.app one lists;
         case (allocated ("mid-client", "none"), allocated ("mid-client", "remove")) of
           (SOME a, SOME b) => if a < 1000 andalso b > 80000000 then ()
                               else fail ("compiler.mid-client: allocated " ^ Int.toString a ^ " bytes, and without workers and refs "
                                          ^ Int.toString b)
         | _ => fail "compiler.mid-client: no count");
      if build "mid-client-elab" = 0 then fail "compiler.mid-client: a name of the elaborator compiles on the layer"
      else if contains (f "mid-client-elab.cerr", "unbound variable or constructor: Elaborate.freshStamp") then ()
      else fail ("compiler.mid-client: the elaborator's name refused with " ^ firstLine (f "mid-client-elab.cerr"))
    end

  (* ---- a program's Mid, the Basis Library's with it, printed as text
     (--dump-after=mid) and read back (--read-mid): at each level, linted at
     level 2, it is made into code that prints what the program does (the
     haskell98 roadmap's M5). A functor's function is known by its label,
     which the text carries: without it, the read back failed a lint at -O1
     (the roadmap's E1). *)
  fun midReadback () =
    let
      val dir = run ^ "/compiler/mid-readback"
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      val dumped = exec {cmd = ["bin/rune", "--dump-after=mid", "-o", f "sml.rbc", "tests/compiler/mid-readback.sml"], dir = NONE,
                         stdin = "", stdout = f "program.mid", stderr = f "dump.err", timeout = 600}
      fun runs (rbc, out) =
        exec {cmd = ["bin/runevm", rbc], dir = NONE, stdin = "", stdout = f out, stderr = f (out ^ ".err"), timeout = 120} = 0
      fun one level =
        if exec {cmd = ["bin/rune", "--lint=2", "-" ^ level, "--read-mid", f "program.mid", "-o", f (level ^ ".rbc")], dir = NONE,
                 stdin = "", stdout = f (level ^ ".err"), stderr = f (level ^ ".err"), timeout = 600} <> 0
        then fail ("compiler.mid-readback: -" ^ level ^ ": " ^ firstLine (f (level ^ ".err")))
        else if runs (f (level ^ ".rbc"), level ^ ".out") andalso same (f (level ^ ".out"), f "sml.out") then ()
        else fail ("compiler.mid-readback: -" ^ level ^ " printed " ^ firstLine (f (level ^ ".out")))
    in
      if dumped <> 0 then fail ("compiler.mid-readback: the program's Mid: " ^ firstLine (f "dump.err"))
      else if not (runs (f "sml.rbc", "sml.out")) then fail ("compiler.mid-readback: the program: " ^ firstLine (f "sml.out.err"))
      else List.app one ["O0", "O1", "O2"]
    end

  (* ---- the lints' negative tests (docs/testing.md; the linting roadmap,
     M4): a fault made in a program after a stage (RUNE_FAULT,
     lib/compiler/backend/fault.sml), which the check of that stage refuses
     with its message, at level 2, where every pass is checked. Each rule
     of LambdaLint (after translate), MidLint (after mid and each pass),
     the renaming (after midcanon), LowLint and LowShapes (after lower) that a fault
     reaches; the others, and the results', are compiler/lint-rules', and
     RegVerify's register/@regverify-*. E10's faults are among them. *)
  val faultPrograms =
    [("faults", (["-O2"], "tests/compiler/faults.sml")),
     ("dynamic", (["--units", "-O2"], "tests/compiler/faults-dynamic.sml"))]
  (* the stage and kind, the program, what the refusal says *)
  val faults : (string * string * string) list =
    let
      fun at (stage, prog) = List.map (fn (kind, msg) => (stage ^ ":" ^ kind, prog, msg))
      val notInScope = "variable v999999937 is not in scope"
      val payload = "an exception's payload has type"
      val word = "which is no instance of its description"
      val range = "out of the range of int"
      val unset = "which a way of it that returns does not set"
      (* a type variable no binder binds (Mid is System F: M5) *)
      val poly = ("poly", "which no binder around it binds")
      val rebind = ("rebind", "again, where it is in scope")
    in
      at ("translate", "faults")
        [("scope", notInScope), ("twice", "is bound twice"), ("jump", "arguments"),
         ("jump-out", "that is not in tail position of its scope"), ("con", "has no constructor"),
         ("select", "of a tuple of"), ("const-type", "a constant 1 of type string"), ("const-kind", "a constant 0w"),
         ("const-range", range), ("mkexn", payload), ("prim-name", word),
         ("functor-cast", "a functor_cast from string to int, neither any"), ("open-cast", "neither unit nor flat"),
         ("inst", "a use at exn of what has type"),
         ("letrec", "binds what is no function"), ("global", "has no type")]
      @ at ("translate", "dynamic") [("dynamic-cast", "a dynamic_cast from string to int, neither any")]
      @ at ("mid", "faults")
          [("scope", notInScope), ("twice", "is bound twice"), ("jump", "arguments"),
           ("jump-out", "join point j999999937 is not in scope"), ("type", "where string is wanted"),
           poly, rebind, ("tyargs", "abstracts over"), ("select", "of a tuple of"),
           ("con", "has no constructor"), ("mkexn", payload), ("prim-name", word), ("const-kind", "a constant 0w"),
           ("const-range", range), ("do-drop", "is not defined"), ("do-unset", unset),
           ("functor-cast", "neither any"), ("open-cast", "neither unit nor flat")]
      @ at ("mid", "dynamic") [("dynamic-cast", "a dynamic_cast from string to int, neither any")]
      @ at ("midcanon", "faults")
          [("scope", "renamed to"), ("twice", "is the new name of"), ("jump", "a list of another length"),
           ("type", "renamed two ways"), ("select", "a field changed"), ("con", "a tag changed"),
           ("mkexn", "an atom of another kind"), ("prim-name", "a primitive changed"), ("const-kind", "a constant changed"),
           ("do-unset", "a right-hand side of another kind"), ("functor-cast", "renamed two ways")]
      @ at ("expand", "faults")
          [("scope", notInScope), ("mkexn-copy", payload), ("functor-cast", "neither any"),
           ("open-cast", "neither unit nor flat"), poly, ("do-unset", unset)]
      @ at ("expand", "dynamic") [("dynamic-cast", "a dynamic_cast from string to int, neither any")]
      @ at ("shake", "faults") [("scope", notInScope), poly]
      @ at ("lift", "faults") [("scope", notInScope), ("mkexn-copy", payload), ("nary", "used as a value")]
      @ at ("workers", "faults") [("nary", "used as a value"), ("tyargs", "abstracts over")]
      @ at ("simplify", "faults")
          [("scope", notInScope), ("type", "where string is wanted"), ("jump", "arguments"), ("mkexn", payload),
           ("mkexn-copy", payload), ("const-kind", "a constant 0w"), ("const-range", range), ("nary", "used as a value"),
           poly, rebind, ("tyargs", "abstracts over"), ("do-unset", unset),
           ("select", "of a tuple of"), ("con", "has no constructor"), ("prim-name", word)]
      @ at ("refs", "faults") [("scope", notInScope), ("type", "where string is wanted")]
      @ at ("lower", "faults")
          [("twice", "is defined twice"), ("undef", "is used where it is not defined on every way"), ("jump", "arguments"),
           ("nojump", "a jump to no block b999999937"), ("pop", "a pop with no handler"),
           ("push", "a return with a handler pushed"), ("callk", "parameters given"), ("closure", "values, given"),
           ("env", "env 7 of a function that captures"), ("rep", "is ptr where what makes it is int"),
           ("select", "which is a tuple of")]
    end
  (* the check that refuses a fault where it is not the stage's own: a
     Select past its tuple's arity is LowShapes', after lower (M6) *)
  val faultChecks = [("lower:select", "shapes")]
  fun faultOne spec =
    case (List.find (fn (s, _, _) => s = spec) faults) of
      NONE => fail ("faults." ^ spec ^ ": no such fault")
    | SOME (_, prog, msg) =>
        let
          val (flags, src) = valOf (Option.map #2 (List.find (fn (p, _) => p = prog) faultPrograms))
          val out = run ^ "/faults"
          val () = mkdirs out
          val name = String.map (fn #":" => #"." | c => c) spec
          val err = out ^ "/" ^ name ^ ".err"
          val status = execEnv (setEnv ("RUNE_FAULT", spec))
                               {cmd = ["bin/rune", "--lint=2"] @ flags @ [src, "-o", out ^ "/" ^ name ^ ".rbc"], dir = NONE,
                                stdin = "", stdout = err, stderr = err, timeout = 0}
          val text = read err
          val stage = case List.find (fn (s, _) => s = spec) faultChecks of
                        SOME (_, check) => check
                      | NONE => hd (String.fields (fn c => c = #":") spec)
          val placed = List.exists (fn l => String.isPrefix ("fault " ^ spec ^ ": ") l andalso not (String.isSuffix "no place found" l))
                                   (lines text)
          val refusal = case List.filter (String.isSubstring "error") (lines text) of l :: _ => l | [] => firstNonEmpty err
        in
          if not placed then fail ("faults." ^ spec ^ ": no place to corrupt in " ^ src)
          else if status = 0 then fail ("faults." ^ spec ^ ": not refused")
          else if String.isSubstring ("lint after " ^ stage ^ ": internal compiler error: ") text andalso String.isSubstring msg text then ()
          else fail ("faults." ^ spec ^ ": refused otherwise: " ^ refusal)
        end

  (* ---- tests/runtime: limits saved with an image and stricter on restore.
     The equality budget is a cap a run may give (--equality-work; none by
     default): an image keeps the cap it was saved with, a restore takes the
     smaller of that and its own, and an image saved with none has none, so
     that = of a shared value of 2^22 - 1 pairs as a tree, four times the
     million that was once the default, answers. An image of format 16,
     which wrote a million where no cap was given, is refused with a message
     saying so. --stack-size is kept the same way, 0 for the default.
     --count is not kept: a restore prints the counts where it is given it. *)
  fun limits (rune, vm) =
    let
      val dir = run ^ "/limits/" ^ String.translate (fn #"/" => "_" | c => str c) vm
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun vmRun args = exec {cmd = [vm] @ args, dir = SOME dir, stdin = "", stdout = f "out", stderr = f "err", timeout = 60}
      fun compile src = (write (f "limits.sml", src);
                         exec {cmd = [fromRoot rune, "-o", f "limits.rbc", f "limits.sml"], dir = SOME dir, stdin = "",
                               stdout = f "cerr", stderr = f "cerr", timeout = 60} = 0)
      fun check (what, ok) = if ok then () else fail ("limits." ^ what ^ ": " ^ firstLine (f "err"))
      val img = f "limits.img"
      (* a value shared n deep, Node (t, t): 2^(n+1) - 1 steps for = *)
      fun shared n = String.concatWith "\n"
        ["datatype tree = Leaf | Node of tree * tree",
         "fun make 0 = Leaf | make n = let val t = make (n - 1) in Node (t, t) end",
         "val left = make " ^ Int.toString n,
         "val right = make " ^ Int.toString n,
         "val phase = Runtime.save \"" ^ img ^ "\"",
         "val () = case phase of Runtime.Saved => print \"saved\\n\"",
         "                    | Runtime.Restored => print (Bool.toString (left = right) ^ \"\\n\")", ""]
      fun stopped () = String.isPrefix "runevm: equality work limit exceeded\n" (read (f "err"))
      fun saved args = vmRun (args @ [f "limits.rbc"]) = 0 andalso read (f "out") = "saved\n"
    in
      if not (compile (shared 4)) then fail ("limits: does not compile: " ^ firstLine (f "cerr"))
      else
        List.app (fn (budget, status) =>
                    (check ("save at " ^ Int.toString budget, saved ["--equality-work", Int.toString budget]);
                     let val code = vmRun ["--restore", img]
                     in
                       if status = 2 then check ("restore at " ^ Int.toString budget, code = 2 andalso stopped ())
                       else (check ("restore at " ^ Int.toString budget, code = 0 andalso read (f "out") = "true\n");
                             check ("restore, stricter", vmRun ["--equality-work", "1", "--restore", img] = 2 andalso stopped ()))
                     end))
                 [(10, 2), (1000, 0)];
      if not (compile (shared 21)) then fail ("limits: the shared value of 2^22 steps does not compile: " ^ firstLine (f "cerr"))
      else
        (check ("save with no cap", saved []);
         check ("restore with no cap", vmRun ["--restore", img] = 0 andalso read (f "out") = "true\n");
         check ("restore with a cap of its own", vmRun ["--equality-work", "100", "--restore", img] = 2 andalso stopped ());
         let
           (* the image as format 16 wrote it, but for its magic *)
           val bytes = read img
           val old = f "format16.img"
           val () = if String.isPrefix "runevm image 17 isa " bytes
                    then write (old, "runevm image 16" ^ String.extract (bytes, size "runevm image 17", NONE)) else ()
         in
           check ("an image of format 17", String.isPrefix "runevm image 17 isa " bytes);
           check ("format 16 refused", vmRun ["--restore", old] = 2
                                       andalso contains (f "err", "an image of format 16, which this runevm (format 17) does not read"))
         end);
      if not (compile (String.concatWith "\n"
                         ["val phase = Runtime.save \"" ^ img ^ "\"",
                          "val xs = List.tabulate (100, fn i => i)",
                          "val () = Runtime.collect ()",
                          "val () = print ((if #heapSize (Runtime.stats ()) <= 65536 then \"limited:\" else \"unlimited:\")",
                          "                ^ Int.toString (List.length xs) ^ \"\\n\")", ""]))
      then fail ("limits: the second program does not compile: " ^ firstLine (f "cerr"))
      else
        (check ("heap limit kept", vmRun ["--heap-limit", "65536", "--heap-fill", "1", f "limits.rbc"] = 0
                                   andalso read (f "out") = "limited:100\n");
         check ("heap limit restored", vmRun ["--restore", img] = 0 andalso read (f "out") = "limited:100\n");
         check ("heap limit stricter", vmRun ["--heap-limit", "4096", "--restore", img] = 2 andalso contains (f "err", "heap limit exceeded"));
         (* --count is the command line's, with --restore as without
            (big-adts, defect 6: it was the image's) *)
         check ("count on restore", vmRun ["--count", "--restore", img] = 0 andalso contains (f "err", "runevm: count: "));
         check ("saved with a count", vmRun ["--count", "--heap-limit", "65536", "--heap-fill", "1", f "limits.rbc"] = 0);
         check ("no count on restore unasked", vmRun ["--restore", img] = 0 andalso not (contains (f "err", "runevm: count: "))));
      (* --stack-size as the heap limit (format 17): a recursion 100,000 deep, which 1 MiB of stack does not hold and
         64 MiB does, after a restore; native programs take --stack-size as runevm does (M3) *)
      if not (compile (String.concatWith "\n"
                              ["fun deep 0 = 0 | deep n = 1 + deep (n - 1)",
                               "val phase = Runtime.save \"" ^ img ^ "\"",
                               "val () = case phase of Runtime.Saved => print \"saved\\n\"",
                               "                    | Runtime.Restored => print (Int.toString (deep 100000) ^ \"\\n\")", ""]))
      then fail ("limits: the recursion does not compile: " ^ firstLine (f "cerr"))
      else
        let
          fun ran args = vmRun args = 0 andalso read (f "out") = "100000\n"
          fun overflowed args = vmRun args = 2 andalso contains (f "err", "stack overflow")
          val small = "1048576" and large = "67108864"
        in
          check ("save with a small stack", saved ["--stack-size", small]);
          check ("small stack kept", overflowed ["--restore", img]);
          check ("small stack kept against a larger flag", overflowed ["--stack-size", large, "--restore", img]);
          check ("save with a large stack", saved ["--stack-size", large]);
          check ("large stack restored", ran ["--restore", img]);
          check ("large stack, a smaller flag", overflowed ["--stack-size", small, "--restore", img]);
          check ("save with the default stack", saved []);
          check ("default stack restored", ran ["--restore", img]);
          check ("default stack, a smaller flag", overflowed ["--stack-size", small, "--restore", img])
        end
    end

  (* ---- tests/runtime: = at the sizes tests/lang cannot take in all its
     ways (docs/plans/lifting-limits.md, M1): a value nested 10^6 deep
     through first fields, past the 65,536 pending comparisons the walk once
     refused; lists of 10^7 elements, 20,000,001 steps, past the walk's
     first 2^20 into union-find, equal and unequal at the last; and a value
     whose tail is itself, which a suspension, an unsafe cast and a
     collection make, on which union-find ends. Each is run by vm in each of
     the modes: the register VM's are the JIT oracle's (Oracles.jitModes),
     every one of which must print what it should and count as the others
     do. *)
  fun equality (rune, vm, modes) =
    let
      val dir = run ^ "/equality/" ^ String.translate (fn #"/" => "_" | c => str c) vm
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      val programs =
        [("deep", [], "true false\n",
          ["datatype t = Leaf | Leaf' | Node of t * unit",
           "fun make (0, acc) = acc | make (n, acc) = make (n - 1, Node (acc, ()))",
           "val left = make (1000000, Leaf)",
           "val () = print (Bool.toString (left = make (1000000, Leaf)) ^ \" \" ^ Bool.toString (left = make (1000000, Leaf')) ^ \"\\n\")"]),
         ("list", [], "true false\n",
          ["(* [1, ..., n - 1, last] *)",
           "fun upTo (0, acc) = acc | upTo (k, acc) = upTo (k - 1, k :: acc)",
           "fun check last = upTo (9999999, [10000000]) = upTo (9999999, [last])",
           "val () = print (Bool.toString (check 10000000) ^ \" \" ^ Bool.toString (check 10000001) ^ \"\\n\")"]),
         ("cyclic", ["--allow-prim"], "a's tail is a: true\na = b: true\na = c: false\n",
          ["structure Susp =",
           "struct",
           "  type 'a susp = 'a _prim \"susp\"",
           "  val make = _prim \"thunk_make\" : (unit -> 'a) -> 'a susp",
           "  val force = _prim \"thunk_force\" : 'a susp -> 'a",
           "  val blackhole = _prim \"thunk_blackhole\" : unit -> unit",
           "  val update = _prim \"thunk_self_update\" : 'a -> unit",
           "  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)",
           "end",
           "datatype stream = Cons of int * stream | Nil",
           "(* Cons (k, s) where s is the suspension of it, which the collection makes Cons (k, itself): the",
           "   suspension read as a stream through the cell's cast, since the lint refuses a cast of one *)",
           "fun knot k =",
           "  let",
           "    val cell = ref (Susp.delay (fn () => Nil))",
           "    val view : stream ref = RuneDynamic.cast cell",
           "    val s = Susp.delay (fn () => Cons (k, !view))",
           "    val () = cell := s",
           "  in Susp.force s end",
           "val a = knot 1",
           "val b = knot 1",
           "val c = knot 2",
           "val () = Runtime.collect ()",
           "val same = _prim \"ptr_eq\" : stream * stream -> bool",
           "fun tl (Cons (_, t)) = t | tl Nil = Nil",
           "val () = print (\"a's tail is a: \" ^ Bool.toString (same (tl a, a)) ^ \"\\n\")",
           "val () = print (\"a = b: \" ^ Bool.toString (a = b) ^ \"\\n\")",
           "val () = print (\"a = c: \" ^ Bool.toString (a = c) ^ \"\\n\")"])]
      fun one (name, flags, expected, src) =
        let
          val () = write (f (name ^ ".sml"), String.concatWith "\n" src ^ "\n")
          val compiled = exec {cmd = [fromRoot rune, "-O1"] @ flags @ ["-o", f (name ^ ".rbc"), f (name ^ ".sml")], dir = SOME dir,
                               stdin = "", stdout = f "cerr", stderr = f "cerr", timeout = 120} = 0
          fun runIn (mode, args) =
            let
              val out = f (name ^ "." ^ mode)
              val status = exec {cmd = [vm, "--count", "--heap-limit", "4000000000"] @ args @ [f (name ^ ".rbc")], dir = SOME dir,
                                 stdin = "", stdout = out ^ ".out", stderr = out ^ ".err", timeout = 300}
            in
              if status = 0 andalso read (out ^ ".out") = expected then SOME (countOf (out ^ ".err"))
              else (fail ("equality." ^ name ^ " (" ^ mode ^ "): status " ^ Int.toString status ^ ", printed "
                          ^ firstLine (out ^ ".out") ^ ": " ^ firstLine (out ^ ".err"));
                    NONE)
            end
          val counts = if compiled then List.map (fn (mode, args, _) => (mode, runIn (mode, args))) modes
                       else (fail ("equality." ^ name ^ ": does not compile: " ^ firstLine (f "cerr")); [])
        in
          case List.mapPartial (fn (mode, SOME c) => SOME (mode, c) | _ => NONE) counts of
            (first, c) :: rest =>
              List.app (fn (mode, c') => if c' = c then ()
                                         else fail ("equality." ^ name ^ ": counts " ^ c' ^ " (" ^ mode ^ ") against " ^ c ^ " (" ^ first ^ ")"))
                       rest
          | [] => ()
        end
    in
      List.app one programs
    end

  (* ---- tests/runtime: constructor tags past 65,535 (docs/ir.md, Tags by
     name; docs/plans/performance/big-adts.md, D10). A datatype of 65,600
     constructors, ten of them with an argument, numbers those first, by
     their names (Z0 to Z9, the last by name), then the nullary ones, by
     theirs, to 65,599: what makes, matches and compares them names tags the
     loaders take to 2^30 - 1 in CON0 and JUMPIFNOTTAG, and to 65,535
     elsewhere. Its run in each of the modes prints what it should and
     counts as the others do, and its image, saved and restored, holds the
     same; so does a program of Mid's text that names the last of 65,600
     nullary constructors (tests/ir's programs refuse a tag past what the
     loaders take where Mid's text is read: one past 65,535 there is a
     datatype of as many constructors). A datatype of 65,537 constructors
     with an argument is refused once, and its constructors are bound all
     the same, so that no use of one errs again. *)
  fun tags (rune, vm, modes) =
    let
      val dir = run ^ "/tags/" ^ String.translate (fn #"/" => "_" | c => str c) vm
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun padded i = StringCvt.padLeft #"0" 5 (Int.toString i)
      val img = f "tags.img"
      val program =
        ["datatype t = " ^ String.concatWith " | " (List.tabulate (65590, fn i => "C" ^ padded i)
                                                   @ List.tabulate (10, fn i => "Z" ^ Int.toString i ^ " of int")),
         "fun name (Z3 n) = \"Z3 \" ^ Int.toString n | name C65589 = \"C65589\" | name C65530 = \"C65530\"",
         "  | name C00000 = \"C00000\" | name _ = \"other\"",
         "val live = null (CommandLine.arguments ())",
         "val x = if live then C65589 else C00000",
         "val y = if live then Z3 7 else C00001",
         "fun line () = name x ^ \" \" ^ name y ^ \" \" ^ name C65530 ^ \" \" ^ Bool.toString (x = C65589) ^ \" \"",
         "              ^ Bool.toString (y = Z3 7) ^ \"\\n\"",
         "val () = print (line ())",
         "val phase = Runtime.save \"" ^ img ^ "\"",
         "val () = case phase of Runtime.Saved => () | Runtime.Restored => print (\"restored \" ^ line ())"]
      val expected = "C65589 Z3 7 C65530 true true\n"
      fun compile (name, flags, src) =
        (write (f (name ^ ".sml"), String.concatWith "\n" src ^ "\n");
         exec {cmd = [fromRoot rune, "-O1"] @ flags @ ["-o", f (name ^ ".rbc"), f (name ^ ".sml")], dir = SOME dir,
               stdin = "", stdout = f (name ^ ".cerr"), stderr = f (name ^ ".cerr"), timeout = 300})
      fun runIn (mode, args) =
        let
          val out = f ("tags." ^ mode)
          val status = exec {cmd = [vm, "--count"] @ args @ [f "tags.rbc"], dir = SOME dir, stdin = "", stdout = out ^ ".out",
                             stderr = out ^ ".err", timeout = 300}
        in
          if status = 0 andalso read (out ^ ".out") = expected then SOME (mode, countOf (out ^ ".err"))
          else (fail ("tags (" ^ mode ^ "): status " ^ Int.toString status ^ ", printed " ^ firstLine (out ^ ".out") ^ ": "
                      ^ firstLine (out ^ ".err"));
                NONE)
        end
      fun restored () =
        let
          val status = exec {cmd = [vm, "--restore", img], dir = SOME dir, stdin = "", stdout = f "restore.out",
                             stderr = f "restore.err", timeout = 300}
        in
          if status = 0 andalso read (f "restore.out") = "restored " ^ expected then ()
          else fail ("tags: restored, status " ^ Int.toString status ^ ", printed " ^ firstLine (f "restore.out") ^ ": "
                     ^ firstLine (f "restore.err"))
        end
      val refused = "datatype t has 65537 constructors with an argument: at most 65536 can be told apart"
      (* g5 calls itself, so that no pass folds the constructor it makes
         into the test of g1 *)
      val midProgram =
        String.concat ["(datatype big ()", String.concat (List.tabulate (65600, fn i => " (" ^ Int.toString i ^ " \"C" ^ Int.toString i ^ "\")")),
                       ")\n(funs\n  (fn g5 ((v1 : int)) : big\n    (let (v2 : bool) (prim int_lt v1 1 : (int * int) -> bool)\n",
                       "    (if v2\n      (return (con0 65599 : big))\n",
                       "      (let (v3 : int) (prim int_sub v1 1 : (int * int) -> int)\n      (return (app g5 v3)))))))\n",
                       "(val g1 : unit\n  (let (v4 : big) (app g5 3)\n  (case v4\n",
                       "    (65599 (return (prim print \"C65599\\n\" : string -> unit)))\n",
                       "    (else (return (prim print \"other\\n\" : string -> unit))))))\n"]
      fun midRuns () =
        let
          val () = write (f "tags.mid", midProgram)
          fun runIn (mode, args) =
            let val out = f ("mid." ^ mode)
            in
              if exec {cmd = [vm] @ args @ [f "mid.rbc"], dir = SOME dir, stdin = "", stdout = out ^ ".out", stderr = out ^ ".err",
                       timeout = 300} = 0
                 andalso read (out ^ ".out") = "C65599\n"
              then ()
              else fail ("tags: Mid's text (" ^ mode ^ ") printed " ^ firstLine (out ^ ".out") ^ ": " ^ firstLine (out ^ ".err"))
            end
        in
          if exec {cmd = [fromRoot rune, "--lint=3", "--read-mid", f "tags.mid", "-o", f "mid.rbc"], dir = SOME dir, stdin = "",
                   stdout = f "mid.cerr", stderr = f "mid.cerr", timeout = 300} <> 0
          then fail ("tags: Mid's text does not compile: " ^ firstLine (f "mid.cerr"))
          else List.app (fn (mode, args, _) => runIn (mode, args)) modes
        end
    in
      if compile ("tags", [], program) <> 0 then fail ("tags: does not compile: " ^ firstLine (f "tags.cerr"))
      else
        (case List.mapPartial runIn (List.map (fn (mode, args, _) => (mode, args)) modes) of
           (first, c) :: rest =>
             List.app (fn (mode, c') => if c' = c then () else fail ("tags: counts " ^ c' ^ " (" ^ mode ^ ") against " ^ c ^ " (" ^ first ^ ")"))
                      rest
         | [] => ();
         restored ());
      (case (compile ("refused", ["--typecheck-only"],
                      ["datatype t = " ^ String.concatWith " | " (List.tabulate (65537, fn i => "A" ^ padded i ^ " of int")),
                       "val v = A00001 5",
                       "fun f (A00002 k) = k | f _ = 0",
                       "val () = print (Int.toString (f v) ^ \"\\n\")"]),
             lines (read (f "refused.cerr"))) of
         (0, _) => fail "tags: a datatype of 65,537 constructors with an argument was taken"
       | (_, [l]) => if String.isSubstring refused l then () else fail ("tags: refused otherwise: " ^ l)
       | (_, ls) => fail ("tags: refused with " ^ Int.toString (List.length ls) ^ " lines, not one: " ^ String.concatWith " / " ls));
      midRuns ()
    end

  (* ---- tests/runtime: --heap-stack, what of the stack the heap's sizing
     counts as live data (docs/runtime.md, The heap): taken, refused where
     it names no way, and on a recursion 100,000 deep that makes lists live a
     while, fewer full collections counting the stack's roots than nothing,
     and fewer still counting all of it, the output the same *)
  fun heapStack (rune, vm) =
    let
      val dir = run ^ "/heap-stack/" ^ String.translate (fn #"/" => "_" | c => str c) vm
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun vmRun (args, n) = exec {cmd = [vm] @ args, dir = SOME dir, stdin = "", stdout = f (n ^ ".out"), stderr = f (n ^ ".err"), timeout = 120}
      fun fulls n =
        case List.find (String.isSubstring " full collections") (lines (read (f (n ^ ".err")))) of
          SOME l => (case String.tokens (fn c => c = #" ") (Substring.string (#1 (Substring.position " full collections" (Substring.full l)))) of
                       [] => NONE | ws => Int.fromString (List.last ws))
        | NONE => NONE
      val src = String.concatWith "\n"
        ["fun upto (i, n) = let fun go (k, acc) = if k < i then acc else go (k - 1, k :: acc) in go (n, []) end",
         "fun churn (0, kept, acc) = acc",
         "  | churn (k, kept, acc) =",
         "      let val l = upto (k, k + 50000)",
         "          val kept' = l :: (case kept of a :: _ => [a] | [] => [])",
         "      in churn (k - 1, kept', (acc + List.length l) mod 1000003) end",
         "fun deep 0 = churn (40, [], 0)",
         "  | deep n = n mod 7 + deep (n - 1)",
         "val () = print (Int.toString (deep 100000) ^ \"\\n\")", ""]
      val () = write (f "deep.sml", src)
      fun check (what, ok) = if ok then () else fail ("heap-stack " ^ vm ^ ": " ^ what)
    in
      if exec {cmd = [fromRoot rune, "-o", f "deep.rbc", f "deep.sml"], dir = SOME dir, stdin = "",
               stdout = f "cerr", stderr = f "cerr", timeout = 120} <> 0
      then fail ("heap-stack: does not compile: " ^ firstLine (f "cerr"))
      else
        let val runs = List.map (fn m => (m, vmRun (["--heap-stack", m, "--stats", f "deep.rbc"], m))) ["off", "roots", "all"]
            val bad = vmRun (["--heap-stack", "some", f "deep.rbc"], "bad")
        in
          List.app (fn (m, code) => check (m ^ " runs", code = 0 andalso read (f (m ^ ".out")) = "300034\n")) runs;
          check ("a way that is none refused", bad = 2 andalso contains (f "bad.err", "--heap-stack takes off, roots or all"));
          case (fulls "off", fulls "roots", fulls "all") of
            (SOME off, SOME roots, SOME all) =>
              (check ("roots no more full collections than off: " ^ Int.toString roots ^ " against " ^ Int.toString off, roots <= off);
               check ("all fewer full collections than off: " ^ Int.toString all ^ " against " ^ Int.toString off, all < off))
          | _ => check ("--stats gives the full collections", false)
        end
    end

  (* ---- tests/runtime: Size where the system refuses the memory, and from
     a whole-file read too long for a string (docs/runtime.md, What a
     program may have; the lifting-limits roadmap's M3). A string of
     String.maxSize bytes, whose mapping is far more than 900 MB, asked for
     five times under an address-space limit of 900 MB, is refused each
     time, and the program carries on; a sparse file of 2^32 + 10 bytes read
     whole under a heap limit of 4 MiB raises Size before a byte of it is
     read (a string of it is no longer past String.maxSize, M6, but past
     what the heap may hold), where the read's length once wrapped to 32
     bits and gave 10 bytes. A native program is run once
     unlimited first, so that its translation is not made under the limit. *)
  fun sizes (rune, vm) =
    let
      val dir = run ^ "/sizes/" ^ String.translate (fn #"/" => "_" | c => str c) vm
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun compile (name, flags, src) =
        (write (f (name ^ ".sml"), src);
         exec {cmd = [fromRoot rune] @ flags @ ["-o", f (name ^ ".rbc"), f (name ^ ".sml")], dir = SOME dir, stdin = "",
               stdout = f "cerr", stderr = f "cerr", timeout = 120} = 0)
      fun vmRun (limits, args) =
        execLimited limits (fn e => e) {cmd = [vm] @ args, dir = NONE, stdin = "", stdout = f "out", stderr = f "err", timeout = 120}
      val limited = {addressSpace = SOME (900 * 1024 * 1024), cpuTime = SOME 120, fileSize = NONE, core = SOME 0}
      fun check (what, ok) = if ok then () else fail ("sizes " ^ vm ^ ": " ^ what ^ ": " ^ firstLine (f "err"))
      val mapping = String.concatWith "\n"
        ["fun try k = (ignore (CharVector.tabulate (String.maxSize, fn _ => #\"a\")); \"made\") handle Size => \"Size \" ^ Int.toString k",
         "val kept = List.tabulate (1000, fn i => i)",
         "val results = List.tabulate (if CommandLine.arguments () = [] then 0 else 5, try)",
         "val after = Array.foldl op+ 0 (Array.array (250000, 1))",
         "val () = print (String.concatWith \",\" results ^ \" \" ^ Int.toString after ^ \" \" ^ Int.toString (List.foldl op+ 0 kept) ^ \"\\n\")", ""]
      val whole = String.concatWith "\n"
        ["val fileOpen = _prim \"file_open\" : string * int -> int option",
         "val readAll = _prim \"file_read_all\" : int -> string",
         "val () = case fileOpen (hd (CommandLine.arguments ()), 0) of",
         "    NONE => print \"no file\\n\"",
         "  | SOME h => print ((Int.toString (size (readAll h)) handle Size => \"Size\") ^ \"\\n\")", ""]
      (* /dev/zero tells no length (its end is 0), so a reader's readVec reads
         it into a buffer grown as the bytes come: as many as asked, Size
         where they cannot be held (under the 4 MiB limit), and then again *)
      val zero = String.concatWith "\n"
        ["val f = BinIO.openIn \"/dev/zero\"",
         "fun try readVec n = Int.toString (Word8Vector.length (readVec n)) handle Size => \"Size\"",
         "val () = case BinIO.StreamIO.getReader (BinIO.getInstream f) of",
         "    (BinPrimIO.RD {readVec = SOME readVec, ...}, _) =>",
         "      print (String.concatWith \" \" (map (try readVec) [100000, 6000000, 300000]) ^ \"\\n\")",
         "  | _ => print \"no readVec\\n\"", ""]
    in
      if not (compile ("mapping", [], mapping)) then fail ("sizes: does not compile: " ^ firstLine (f "cerr"))
      else if not (compile ("whole", ["--allow-prim"], whole)) then fail ("sizes: the second does not compile: " ^ firstLine (f "cerr"))
      else if not (compile ("zero", [], zero)) then fail ("sizes: the third does not compile: " ^ firstLine (f "cerr"))
      else
        (check ("unlimited, no request", vmRun (Subprocess.unlimited, [f "mapping.rbc"]) = 0
                                         andalso read (f "out") = " 250000 499500\n");
         check ("a mapping refused", vmRun (limited, [f "mapping.rbc", "ask"]) = 0
                                     andalso read (f "out") = "Size 0,Size 1,Size 2,Size 3,Size 4 250000 499500\n");
         check ("a device read as it comes", vmRun (Subprocess.unlimited, ["--heap-limit", "4194304", f "zero.rbc"]) = 0
                                             andalso read (f "out") = "100000 Size 300000\n");
         if exec {cmd = ["truncate", "-s", "4294967306", f "sparse"], dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 60} <> 0
         then fail "sizes: cannot make a sparse file of 4294967306 bytes"
         else (check ("a whole read past the heap", vmRun (Subprocess.unlimited, ["--heap-limit", "4194304", f "whole.rbc", f "sparse"]) = 0
                                                    andalso read (f "out") = "Size\n");
               OS.FileSys.remove (f "sparse")))
    end

  (* ---- tests/runtime: the collector's log, a line for each collection *)
  val gcColumns = String.tokens Char.isSpace
    "seq kind vmgc bytes objects instrs boxes box_bytes used_before copied copied_objs promoted slots live_slots frames other_roots cards_dirty cards_scanned remembered live_after heap_size pause_ns cpu_ns rss_bytes t_ns cards_young fields_scanned"

  fun gcLog (rune, vm) =
    let
      val dir = run ^ "/gc-log/" ^ String.translate (fn #"/" => "_" | c => str c) vm
      val () = (rmTree dir; mkdirs dir)
      fun f x = dir ^ "/" ^ x
      fun vmRun (args, n) = exec {cmd = [vm] @ args, dir = NONE, stdin = "", stdout = f (n ^ ".out"), stderr = f (n ^ ".err"), timeout = 120}
      exception Bad of string
      fun need (ok, what) = if ok then () else raise Bad what
      fun ints s = List.mapPartial Int.fromString (String.tokens (fn c => not (Char.isDigit c)) s)
      (* the numbers after a text in a file, as the test's regular expressions find them *)
      fun after (file, text) =
        case List.find (fn l => String.isSubstring text l) (lines (read file)) of
          SOME l => ints (Substring.string (Substring.triml (size text) (#2 (Substring.position text (Substring.full l)))))
        | NONE => raise Bad ("no line with " ^ text ^ " in " ^ file)
      fun count file = case after (file, "runevm: count: ") of i :: b :: ob :: _ => (i, b, ob) | _ => raise Bad "no count"
      (* runevm: N collections, anywhere *)
      fun collections file =
        let
          fun scan s =
            if Substring.isEmpty s then NONE
            else
              let val (_, rest) = Substring.position "runevm: " s
              in
                if Substring.isEmpty rest then NONE
                else
                  let
                    val rest = Substring.triml (size "runevm: ") rest
                    val (digits, tail) = Substring.splitl Char.isDigit rest
                  in
                    if not (Substring.isEmpty digits) andalso Substring.isPrefix " collections" tail
                    then Int.fromString (Substring.string digits) else scan rest
                  end
              end
        in
          case scan (Substring.full (read file)) of
            SOME n => n
          | NONE => raise Bad ("no count of collections in " ^ file)
        end
      fun rows ls = List.map (String.tokens Char.isSpace) (List.filter (fn l => not (String.isPrefix "#" l)) (List.drop (ls, 2)))
      fun col (row, name) =
        let fun go (c :: cs, x :: xs) = if c = name then x else go (cs, xs) | go _ = raise Bad ("no " ^ name)
        in go (gcColumns, row) end
      fun num (row, name) = case Int.fromString (col (row, name)) of SOME n => n | NONE => raise Bad (name ^ " is no number")
      val src = String.concatWith "\n"
        ["fun build 0 acc = acc | build n acc = build (n - 1) (n :: acc)",
         "fun loop 0 keep = keep",
         "  | loop k keep = loop (k - 1) (List.length (build 2000 []) :: build 20 keep)",
         "val kept = loop 300 []",
         "val () = print (Int.toString (List.foldl op+ 0 kept) ^ \"\\n\")", ""]
      val () = write (f "gclog.sml", src)
      fun check () =
        let
          val () = need (exec {cmd = [rune, "-o", f "gclog.rbc", f "gclog.sml"], dir = NONE, stdin = "", stdout = f "cerr",
                               stderr = f "cerr", timeout = 60} = 0, "does not compile: " ^ firstLine (f "cerr"))
          val () = need (vmRun (["--count", "--nursery", "0", "--heap-size", "65536", f "gclog.rbc"], "plain") = 0
                         andalso vmRun (["--count", "--stats", "--nursery", "0", "--heap-size", "65536", "--gc-log", f "gclog.log",
                                         f "gclog.rbc"], "logged") = 0, "a run failed: " ^ firstLine (f "logged.err"))
          val () = need (same (f "plain.out", f "logged.out"), "the log changed the output")
          val c = count (f "plain.err")
          val () = need (count (f "logged.err") = c, "the log changed --count")
          val n = collections (f "logged.err")
          val ls = String.fields (fn ch => ch = #"\n") (read (f "gclog.log"))
          val ls = case rev ls of "" :: rest => rev rest | _ => ls
          val () = need (hd ls = "# rune-gc-log 1 nursery=0 heap=65536 fill=50 limit=0", "the log's first line: " ^ hd ls)
          val () = need (String.tokens Char.isSpace (List.nth (ls, 1)) = "#" :: gcColumns, "the log's columns")
          val rs = rows ls
          val () = need (length rs = n andalso n > 1, "the rows are not the collections")
          fun each (_, [], _) = ()
            | each (seq, r :: rest, prev) =
                (need (length r = length gcColumns andalso col (r, "kind") = "full", "a row: " ^ String.concatWith " " r);
                 need (num (r, "seq") = seq, "a row's seq");
                 need (num (r, "copied") = num (r, "live_after") andalso num (r, "live_after") <= num (r, "heap_size"), "copied, live_after, heap_size");
                 need (num (r, "live_slots") <= num (r, "slots") andalso num (r, "pause_ns") >= 0, "slots, pause_ns");
                 need (List.all (fn k => num (r, k) = 0) ["promoted", "cards_dirty", "cards_scanned", "remembered"], "a full pass promoted");
                 case prev of
                   SOME p => need (List.all (fn k => num (r, k) >= num (p, k)) ["vmgc", "bytes", "objects", "instrs", "t_ns"], "a row went back")
                 | NONE => ();
                 each (seq + 1, rest, SOME r))
          val () = each (1, rs, NONE)
          val () = need (num (hd rs, "vmgc") = 1, "the first row's vmgc")
          val () = need (num (List.last rs, "vmgc") < length rs, "no collection grew the heap in two passes")
          val endLine = List.nth (ls, length ls - 2)
          val () = need (String.isPrefix "# end bytes " endLine, "the end line: " ^ endLine)
          val () = case ints endLine of
                     b :: ob :: i :: _ :: _ :: cs :: _ => need ((i, b, ob) = c andalso cs = n, "the end line's counts")
                   | _ => raise Bad "the end line"
          val () = need (String.isPrefix "# wall_ns " (List.last ls), "the last line")
          (* with a nursery *)
          val () = need (vmRun (["--count", "--stats", "--nursery", "16384", "--nursery-max", "0", "--heap-size", "65536", "--gc-log",
                                 f "nursery.log", f "gclog.rbc"], "nursery") = 0, "the nursery's run failed")
          val () = need (same (f "plain.out", f "nursery.out"), "the nursery changed the output")
          val () = need (count (f "nursery.err") = c, "the nursery changed --count")
          val n2 = collections (f "nursery.err")
          val (minors, fulls, promoted) =
            case after (f "nursery.err", "runevm: nursery 16384 bytes: ") of m :: fu :: p :: _ => (m, fu, p) | _ => raise Bad "no nursery line"
          val ls2 = String.fields (fn ch => ch = #"\n") (read (f "nursery.log"))
          val ls2 = case rev ls2 of "" :: rest => rev rest | _ => ls2
          val () = need (hd ls2 = "# rune-gc-log 1 nursery=16384 heap=65536 fill=50 limit=0", "the nursery log's first line")
          val rs2 = rows ls2
          val () = need (length rs2 = n2 andalso n2 = minors + fulls andalso minors > 1 andalso fulls > 1, "minor and full passes")
          val () = need (List.foldl (fn (r, s) => s + num (r, "promoted")) 0 rs2 = promoted andalso promoted > 0, "promoted")
          val () = List.app (fn (seq, r) =>
                               (need (num (r, "seq") = seq, "a nursery row's seq");
                                if col (r, "kind") = "minor" then
                                  (need (num (r, "copied") = num (r, "promoted") andalso num (r, "promoted") <= num (r, "used_before"), "a minor pass's copy");
                                   need (num (r, "cards_dirty") <= num (r, "cards_scanned") andalso num (r, "cards_young") <= num (r, "cards_dirty"), "cards"))
                                else need (col (r, "kind") = "full" andalso num (r, "promoted") = 0 andalso num (r, "copied") <= num (r, "live_after"),
                                           "a full pass in the nursery's log")))
                            (ListPair.zip (List.tabulate (length rs2, fn i => i + 1), rs2))
        in
          need (vmRun (["--gc-log", dir, f "gclog.rbc"], "refused") = 2 andalso contains (f "refused.err", "--gc-log")
                andalso read (f "refused.out") = "", "an unwritable log is not refused")
        end
    in
      check () handle Bad m => fail ("gc-log " ^ vm ^ ": " ^ m)
    end

  (* ---- the palette: compile the test with the palette it measures *)
  fun contrast planted =
    let
      val dir = run ^ (if planted then "/colour/fault" else "/colour/contrast")
      val () = mkdirs dir
      val log = dir ^ "/compile.err"
      val fault = dir ^ "/fault.sml"
      val () = if planted then write (fault,
        "structure Color = struct\n  open Color\n"
        ^ "  val table = map (fn (\"error\", _, d, l) => (\"error\", \"30\", d, l) | row => row) table\nend\n") else ()
      val sources = ["lib/compiler/util/jsonemit.sml", "lib/compiler/util/color.sml"] @ (if planted then [fault] else [])
                    @ ["tests/color/contrast.sml"]
    in
      if exec {cmd = ["bin/rune", "--library", "unicode"] @ sources @ ["-o", dir ^ "/contrast.rbc"],
               dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 120} <> 0
      then fail ("colour: does not compile: " ^ firstLine log)
      else
        let val status = exec {cmd = ["bin/runevm", dir ^ "/contrast.rbc"], dir = NONE, stdin = "", stdout = dir ^ "/output",
                               stderr = dir ^ "/error", timeout = 120}
        in
          if planted then
            if status = 1 andalso String.isSubstring "FAIL auto" (read (dir ^ "/output")) then ()
            else fail "colour: black text on a black background did not fail its contrast check"
          else if status = 0 then ()
          else fail ("colour: " ^ read (dir ^ "/output") ^ read (dir ^ "/error"))
        end
    end

  (* The foundational build-file generator is called by separate makes.
     They must be able to publish identical files at once. Each round
     starts eight generators before waiting for any of them. *)
  fun generators script =
    let
      val dir = run ^ "/generators"
      val () = (rmTree dir; mkdirs (dir ^ "/scripts"))
      val programs = [("rune", "polyml-build.sml"),
                      ("runeopt", "runeopt-polyml-build.sml"), ("runeisa", "runeisa-polyml-build.sml"),
                      ("runeffi", "runeffi-polyml-build.sml")]
      val () = List.app (fn n => write (dir ^ "/" ^ n, read (fromRoot n))) (List.map (fn (name, _) => name ^ ".plan") programs)
      val () = write (dir ^ "/scripts/plan-files.sh", read (fromRoot "scripts/plan-files.sh"))
      val script = fromRoot script
      val log = dir ^ "/reference.log"
      val reference = exec {cmd = ["/bin/sh", script, dir], dir = SOME dir, stdin = "", stdout = log, stderr = log, timeout = 60}
      val wanted = sort (List.concat (List.map (fn (name, polyml) =>
        [name ^ ".mlb", name ^ ".cm", polyml, name ^ "-mlkit.mlb"]) programs))
      val actual = sort (entries (dir ^ "/build"))
      val expected = List.map (fn n => (n, read (dir ^ "/build/" ^ n))) wanted
      val null = Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
      fun number fd = SysWord.toInt (Posix.FileSys.fdToWord fd)
      fun round r =
        let
          fun start i =
            let
              val log = dir ^ "/" ^ Int.toString r ^ "-" ^ Int.toString i ^ ".log"
              val out = Posix.FileSys.creat (log, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr])
              val pid = Subprocess.spawn {program = "/bin/sh", args = ["sh", script, dir], env = NONE, search = false,
                (* Keep writers in the job's group so the supervisor can
                   stop every writer if this regression times out. *)
                dir = SOME dir, stdin = SOME (number null), stdout = SOME (number out), stderr = SOME (number out), group = false,
                limits = {addressSpace = SOME (64 * 1024 * 1024), cpuTime = SOME 30, fileSize = SOME (1024 * 1024), core = SOME 0}}
              val () = Posix.IO.close out
            in (pid, log) end
          val children = List.tabulate (8, start)
          val () = List.app (fn (pid, log) =>
            case #status (Subprocess.wait (SOME pid)) of
              Posix.Process.W_EXITED => ()
            | _ => fail ("build generators: concurrent invocation failed: " ^ firstLine log)) children
        in
          List.app (fn (n, text) => if exists (dir ^ "/build/" ^ n) andalso read (dir ^ "/build/" ^ n) = text then ()
                    else fail ("build generators: changed " ^ n)) expected
        end
    in
      if reference <> 0 then fail ("build generators: reference generation: " ^ firstLine log)
      else if actual <> wanted orelse List.exists (fn (_, text) => text = "") expected then
        fail "build generators: incomplete program/host output matrix"
      else List.app round [1, 2, 3, 4];
      Posix.IO.close null
    end

  (* ---- the tree *)
  (* the targets of make that a subcommand runs (Test.needs): those its
     arguments name, and those its code names *)
  fun made args =
    let
      val named = List.filter (String.isPrefix "bin/") args
      val code =
        case args of
          ["ir-one", src] => if String.isSuffix ".mid" src then ["bin/rune-stack", "bin/rune", "bin/runevm", "bin/runevm-stack"]
                             else ["bin/rune-stack"]
        | "doc-one" :: _ => ["bin/runedoc"]
        | "doc-lib" :: _ => ["bin/runedoc"]
        | ["doc-overview"] => ["bin/runedoc"]
        | ["doc-figures-lifecycle"] => ["bin/runedoc"]
        | ["lib-toy"] => ["bin/rune", "bin/runevm", "bin/runedoc"]
        | "lib-examples" :: _ => ["bin/rune", "bin/runevm", "bin/runedoc"]
        | "lib-examples-part" :: _ => ["bin/rune", "bin/runevm", "bin/runedoc"]
        | ["lib-interop", _] => ["bin/rune", "bin/runevm", "bin/rune-protocol-check"]
        | ["flexrec-repl", _] => ["bin/rune-repl"]
        | ["overloading-repl", _, _, _] => ["bin/rune-repl"]
        | ["equality", "stack"] => ["bin/rune-stack", "bin/runevm-stack"]
        | ["tags", "stack"] => ["bin/rune-stack", "bin/runevm-stack"]
        | ["tags", "native"] => ["bin/rune-stack", "bin/runevm-native"]
        | ["compiler", _] => ["bin/runevm"]
        | ["lib-net-sim-determinism"] => ["bin/rune", "bin/runevm", "bin/runevm-stack"]
        | ["build-generators"] => []
        | ["build-generators", _] => []
        | _ => ["bin/rune", "bin/runevm"]
    in
      code @ List.filter (fn t => not (List.exists (fn c => c = t) code)) named
    end

  fun job (path, args, after, memory, timeout) =
    Test.needs (made args) (Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map quote args)],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds timeout, cap = 0, cpus = 1, memory = memory,
       pools = [], exclusive = false, after = after, judge = failLines} : Run.command Test.tree)

  fun command args =
    case args of
      ["ir-one", src] => SOME (fn () => irOne src)
    | ["doc-one", n] => SOME (fn () => docOne n)
    | ["doc-lib", n] => SOME (fn () => docLib n)
    | ["doc-overview"] => SOME docOverview
    | ["doc-figures-lifecycle"] => SOME docFiguresLifecycle
    | ["lib-toy"] => SOME libToy
    | ["lib-random-kat"] => SOME libRandomKat
    (* its libraries, one argument: a library and those whose names it uses
       that the first requires, which a header does not show (docs/build.md,
       A library's header) *)
    | ["lib-check", kind, n, libs, src] =>
        SOME (fn () => libCheck (kind, n, List.concat (List.map (fn l => ["--library", l]) (String.tokens Char.isSpace libs)), src))
    (* the Win32 contract against the mock, which needs no SDL: the only
       compile of Win32ContractFn that make check has *)
    | ["lib-win32-contract"] =>
        SOME (fn () => libCheck ("passes", "ffi-win32-mock-contract",
                                 ["--library", "ffi/win32/common", "--library", "ffi/win32/mock", "--library", "test/unit", "tests/ffi/win32/contract.sml"],
                                 "tests/ffi/win32/mock-contract-main.sml"))
    | ["lib-basis-check", lib] => SOME (fn () => libBasisCheck lib)
    | "lib-examples" :: lib :: guarded :: others => SOME (fn () => libExamples (lib, guarded = "guarded", others))
    | "lib-examples-part" :: lib :: guarded :: k :: n :: others =>
        (case (Int.fromString k, Int.fromString n) of
           (SOME k, SOME n) => if n > 0 then SOME (fn () => libExamplesPart (lib, guarded = "guarded", SOME (k, n), others)) else NONE
         | _ => NONE)
    | ["lib-laws"] => SOME libLaws
    | ["lib-suite", lib, src] => SOME (fn () => libSuite (lib, src))
    | ["lib-suite-part", lib, src, part] => SOME (fn () => libSuitePart (lib, src, SOME part))
    | ["lib-interop", lib] => SOME (fn () => libInterop lib)
    | ["lib-net-netns"] => SOME libNetNamespace
    | ["lib-net-syscalls"] => SOME libNetSyscalls
    | ["lib-net-sim-determinism"] => SOME libNetSimDeterminism
    | ["lib-xml-stream-bound"] => SOME libXmlStreamBound
    | ["lib-xslt-stream-bound"] => SOME libXsltStreamBound
    | ["lib-html-stream-bound"] => SOME libHtmlStreamBound
    | ["lib-html-bomb-bound"] => SOME libHtmlBombBound
    | ["html5lib"] => SOME runHtml5libConf
    | ["lib-image-bomb-bound"] => SOME libImageBombBound
    | ["lib-pdf-bomb-bound"] => SOME libPdfBombBound
    | ["lib-plot-bomb-bound"] => SOME libPlotBombBound
    | ["lib-calendar-bomb-bound"] => SOME libCalendarBombBound
    | ["lib-binary-bomb-bound"] => SOME libBinaryBombBound
    | ["lib-io-bomb-bound"] => SOME libIoBombBound
    | ["lib-finance-bomb-bound"] => SOME libFinanceBombBound
    | ["lib-logic-bomb-bound"] => SOME libLogicBombBound
    | ["lib-sqlite-bomb-bound"] => SOME libSqliteBombBound
    | ["lib-relation-bomb-bound"] => SOME libRelationBombBound
    | ["lib-cube-bomb-bound"] => SOME libCubeBombBound
    | ["lib-realinf-bomb-bound"] => SOME libRealinfBombBound
    | ["lib-yaml-bomb-bound"] => SOME libYamlBombBound
    | ["lib-yaml-stream-bound"] => SOME libYamlStreamBound
    | ["lib-toml-bomb-bound"] => SOME libTomlBombBound
    | ["lib-toml-stream-bound"] => SOME libTomlStreamBound
    | ["lib-md-bomb-bound"] => SOME libMdBombBound
    | ["lib-md-stream-bound"] => SOME libMdStreamBound
    | ["lib-json-bomb-bound"] => SOME libJsonBombBound
    | ["lib-json-stream-bound"] => SOME libJsonStreamBound
    | ["lib-asn1-bomb-bound"] => SOME libAsn1BombBound
    | ["lib-asn1-stream-bound"] => SOME libAsn1StreamBound
    | ["lib-ini-bomb-bound"] => SOME libIniBombBound
    | ["lib-ini-stream-bound"] => SOME libIniStreamBound
    | ["lib-sgml-bomb-bound"] => SOME libSgmlBombBound
    | ["lib-sgml-stream-bound"] => SOME libSgmlStreamBound
    | ["lib-idna-bomb-bound"] => SOME libIdnaBombBound
    | ["lib-zip-bomb-bound"] => SOME libZipBombBound
    | ["lib-arj-bomb-bound"] => SOME libArjBombBound
    | ["lib-lha-bomb-bound"] => SOME libLhaBombBound
    | ["lib-7z-bomb-bound"] => SOME lib7zBombBound
    | ["lib-tar-bomb-bound"] => SOME libTarBombBound
    | ["lib-ooxml-bomb-bound"] => SOME libOoxmlBombBound
    | ["lib-relaxng-stream-bound"] => SOME libRelaxNgStreamBound
    | ["lib-odf-bomb-bound"] => SOME libOdfBombBound
    | ["lib-pki-bomb-bound"] => SOME libPkiBombBound
    | ["lib-tls-bomb-bound"] => SOME libTlsBombBound
    | ["lib-quic-bomb-bound"] => SOME libQuicBombBound
    | ["lib-http-bomb-bound"] => SOME libHttpBombBound
    | ["lib-mathml-bomb-bound"] => SOME libMathmlBombBound
    | ["lib-rdf-bomb-bound"] => SOME libRdfBombBound
    | ["lib-midi-bomb-bound"] => SOME libMidiBombBound
    | ["lib-wav-bomb-bound"] => SOME libWavBombBound
    | ["lib-flac-bomb-bound"] => SOME libFlacBombBound
    | ["lib-rune-only-example", build] => SOME (fn () => libRuneOnlyExample build)
    | ["flexrec-one", mode, p, how] => SOME (fn () => flexrecOne (mode, p, how))
    | ["flexrec-repl", p] => SOME (fn () => flexrecRepl p)
    | ["overloading-one", option, mode, p, how] => SOME (fn () => overloadingOne (option, mode, p, how))
    | ["overloading-repl", option, mode, p] => SOME (fn () => overloadingRepl (option, mode, p))
    | ["overloading-cache"] => SOME overloadingCache
    | ["compiler", rune] => SOME (fn () => compilerProtection rune)
    | ["compiler-lint-rules"] => SOME lintRules
    | ["compiler-pass-names"] => SOME passNames
    | ["compiler-mid-client"] => SOME midClient
    | ["compiler-mid-readback"] => SOME midReadback
    | ["fault-one", spec] => SOME (fn () => faultOne spec)
    | ["compiler-astlint-faults"] => SOME astlintFaultTests
    | ["limits", rune, vm] => SOME (fn () => limits (rune, vm))
    | ["equality", "stack"] => SOME (fn () => equality ("bin/rune-stack", "bin/runevm-stack", [("stack", [], "")]))
    | ["equality", "register"] => SOME (fn () => equality ("bin/rune", "bin/runevm", Oracles.jitModes))
    | ["tags", "stack"] => SOME (fn () => tags ("bin/rune-stack", "bin/runevm-stack", [("stack", [], "")]))
    | ["tags", "register"] => SOME (fn () => tags ("bin/rune", "bin/runevm", Oracles.jitModes))
    | ["tags", "native"] => SOME (fn () => tags ("bin/rune-stack", "bin/runevm-native", [("native", [], "")]))
    | ["gc-log", rune, vm] => SOME (fn () => gcLog (rune, vm))
    | ["heap-stack", rune, vm] => SOME (fn () => heapStack (rune, vm))
    | ["sizes", rune, vm] => SOME (fn () => sizes (rune, vm))
    | ["colour-contrast"] => SOME (fn () => contrast false)
    | ["colour-contrast-fault"] => SOME (fn () => contrast true)
    | ["build-generators"] => SOME (fn () => generators "scripts/gen-build-files.sh")
    | ["build-generators", script] => SOME (fn () => generators script)
    | _ => NONE

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  (* the libraries whose documentation's examples took a minute of CPU or
     more under make check's load (60 to 95 s, 2026-12-12), in N parts that
     run at once, part K the examples of the files K, K + N, K + 2N, ... in
     order, so that no test of make check takes over a minute (the
     testing-time roadmap's D10): the examples are whole programs with the
     library and those it uses, 2 to 45 s each to compile and run under that
     load. In two parts, sgml's, svg's and pdf's heaviest files fell in one,
     61 to 68 s *)
  val examplesParts = [("svg", 3), ("pdf", 4), ("sgml", 3), ("finance", 2), ("font", 2)]

  (* what of the libraries it requires a library's examples use, which a
     header does not show a client: the client names them (docs/build.md, A
     library's header) *)
  fun exampleLibraries lib =
    case lib of
      "terminal" => ["collections", "unicode"]
    | "json" => ["collections", "unicode", "pretty", "source", "io"]
    | "jsonrpc" => ["json"]
    | "dap" => ["jsonrpc", "json"]
    | "lsp" => ["jsonrpc", "json", "unicode", "uri"]
    | "xml" => ["collections", "unicode", "encoding", "uri", "entities", "pretty", "source", "io", "css"]
    | "xlink" => ["uri", "xml"]
    | "xinclude" => ["unicode", "encoding", "uri", "xml"]
    | "xdm" => ["collections", "binary", "unicode", "encoding", "uri", "entities", "json", "xml"]
    | "xpath" => ["collections", "unicode", "regex", "random", "uri", "encoding", "json", "xml", "xdm"]
    | "xsd" => ["collections", "unicode", "regex", "uri", "xml", "xdm", "xpath"]
    | "relaxng" => ["collections", "binary", "unicode", "uri", "pretty", "xml", "xdm", "xsd"]
    | "xquery" => ["collections", "unicode", "uri", "xml", "xdm", "xpath", "xsd"]
    | "xslt" => ["collections", "unicode", "regex", "uri", "json", "xml", "xdm", "xpath", "xsd"]
    | "xproc" => ["collections", "unicode", "regex", "binary", "digest", "encoding", "uri", "json", "xml", "xinclude", "xdm", "xpath", "xsd", "relaxng", "xquery", "xslt"]
    | "color" => ["unicode", "collections"]
    | "geom3d" => ["geom2d"]
    | "math" => ["collections"]
    | "css" => ["collections", "unicode", "pretty", "color", "source", "io"]
    | "svg" => ["collections", "unicode", "uri", "pretty", "compress", "xml", "xlink", "color", "geom2d", "css"]
    | "icc" => ["binary", "collections", "digest", "color", "encoding"]
    | "image" => ["binary", "collections", "color", "icc"]
    | "png" => ["binary", "checksum", "compress", "icc", "exif", "image", "io"]
    | "jpeg" => ["binary", "icc", "exif", "image", "io"]
    | "tiff" => ["binary", "collections", "compress", "icc", "exif", "image", "io", "jpeg"]
    | "opentype" => ["binary", "collections", "encoding", "unicode", "geom2d"]
    | "font" => ["unicode", "collections", "binary", "checksum", "color", "geom2d", "opentype", "image"]
    | "draw" => ["collections", "color", "geom2d", "geom3d", "opentype", "font", "image"]
    | "pdf" => ["binary", "collections", "unicode", "encoding", "digest", "compress", "xml", "color", "geom2d", "icc", "image", "jpeg", "tiff", "opentype", "pretty", "io"]
    | "calendar" => ["unicode", "rational", "binary", "collections"]
    | "plot" => ["collections", "random", "color", "geom2d", "geom3d", "math", "font", "image", "draw", "calendar"]
    | "finance" => ["unicode", "random", "binary", "digest", "checksum", "collections", "math", "calendar"]
    | "logic" => ["collections", "binary", "unicode", "pretty", "digest", "rational", "bdd"]
    | "jupyter" => ["zmtp", "json", "binary", "digest"]
    | "bdd" => ["collections"]
    | "fd" => ["collections"]
    | "simplex" => ["collections", "rational"]
    | "language/prolog" => ["collections", "binary", "unicode", "digest", "rational", "bdd", "simplex", "fd"]
    | "language/scheme" => ["collections", "binary", "unicode", "digest", "rational", "math", "random"]
    | "language/lisp" => ["collections", "binary", "unicode", "digest", "rational", "math", "random", "bdd"]
    | "language/c" => ["collections"]
    | "language/cpp" => ["language/c"]
    | "language/haskell" => ["unicode", "language/cpp"]
    | "ffi/model" => ["collections", "json", "language/c"]
    | "ffi/marshal" => ["unicode", "binary"]
    | "ffi/runtime" => ["ffi/marshal"]
    | "ffi/win32/model" => ["unicode", "ffi/win32/common"]
    | "ffi/win32/mock" => ["ffi/win32/common", "ffi/win32/model"]
    | "sdl" => ["ffi/marshal", "ffi/runtime"]
    | "ffi/win32/sdldriver" => ["ffi/marshal", "ffi/win32/common", "sdl"]
    | "ffi/win32/native" => ["ffi/marshal", "ffi/runtime", "ffi/win32/common"]
    | "zmtp" => ["binary", "net/addr", "net"]
    | "io" => ["binary"]
    | "encoding" => ["unicode"]
    | "pretty" => ["unicode"]
    | "compress" => ["binary", "collections", "digest", "checksum"]
    | "exif" => ["binary", "collections"]
    | "markdown" => ["collections", "pretty", "unicode", "entities", "source", "io"]
    | "regex" => ["collections", "unicode"]
    | "sqlite" => ["collections", "binary", "unicode", "encoding", "json", "calendar", "random", "pretty", "regex"]
    | "csv" => ["collections"]
    | "relation" => ["collections", "pretty", "random", "json", "calendar", "rational", "sqlite", "csv"]
    | "cube" => ["collections", "unicode", "pretty", "checksum", "json", "xml", "calendar", "math", "rational", "sqlite", "csv", "relation"]
    | "realinf" => ["rational", "collections"]
    | "yaml" => ["collections", "binary", "unicode", "encoding", "json", "pretty", "calendar", "source", "io"]
    | "toml" => ["collections", "unicode", "json", "pretty", "calendar", "source", "io"]
    | "ini" => ["collections", "unicode", "encoding", "pretty", "json", "source", "io"]
    | "asn1" => ["source", "io", "binary", "collections", "unicode", "encoding", "pretty", "calendar"]
    | "sgml" => ["collections", "unicode", "encoding", "uri", "entities", "pretty", "source", "io", "xml"]
    | "idna" => ["unicode"]
    | "uri" => ["unicode", "idna", "net/addr"]
    | "crypto" => ["binary", "digest"]
    | "pki" => ["binary", "collections", "unicode", "encoding", "uri", "idna", "digest", "calendar", "pretty", "asn1", "crypto", "net/addr"]
    | "tls" => ["binary", "unicode", "digest", "calendar", "pretty", "crypto", "pki", "net/addr", "net"]
    | "quic" => ["binary", "digest", "crypto", "net/addr", "net", "tls"]
    | "http" => ["binary", "unicode", "encoding", "uri", "digest", "calendar", "json", "compress", "crypto", "net/addr", "net", "tls", "quic"]
    | "archive" => ["collections", "unicode", "calendar", "pretty"]
    | "zip" => ["binary", "collections", "unicode", "encoding", "digest", "random", "checksum", "calendar", "compress", "pretty", "io", "archive", "crypto"]
    | "arj" => ["binary", "collections", "unicode", "encoding", "calendar", "checksum", "compress", "pretty", "io", "archive"]
    | "lha" => ["binary", "collections", "unicode", "encoding", "calendar", "checksum", "compress", "pretty", "io", "archive"]
    | "7z" => ["binary", "collections", "unicode", "encoding", "digest", "random", "calendar", "checksum", "compress", "pretty", "io", "archive", "crypto"]
    | "tar" => ["binary", "collections", "unicode", "calendar", "compress", "pretty", "io", "archive"]
    | "xmldsig" => ["binary", "unicode", "uri", "digest", "calendar", "xml", "crypto", "pki"]
    | "formula" => ["collections", "unicode", "calendar", "math"]
    | "opc" => ["binary", "collections", "unicode", "encoding", "uri", "digest", "random", "calendar", "pretty", "io", "crypto", "zip", "xml", "xmldsig"]
    | "ooxml" => ["collections", "unicode", "encoding", "calendar", "pretty", "xml", "xsd", "color", "geom2d", "image", "font", "zip", "opc", "mathml", "formula"]
    | "json/path" => ["collections", "unicode", "regex", "json"]
    | "asn1/xer" => ["binary", "collections", "unicode", "xml", "asn1"]
    | "asn1/jer" => ["binary", "unicode", "json", "asn1"]
    | "markdown/frontmatter" => ["unicode", "json", "yaml", "toml", "markdown"]
    | "svg/draw" => ["binary", "collections", "unicode", "checksum", "color", "geom2d", "css", "opentype", "image", "png", "font", "draw", "svg"]
    | "pdf/draw" => ["collections", "digest", "compress", "color", "geom2d", "opentype", "image", "font", "draw", "pdf"]
    | "pdf/xmp" => ["unicode", "xml", "rdf", "pdf"]
    | "odf/package" => ["binary", "collections", "unicode", "encoding", "digest", "calendar", "compress", "pretty", "xml", "color", "io", "crypto", "zip", "xmldsig", "rdf"]
    | "odf" => ["collections", "unicode", "calendar", "pretty", "xml", "svg", "color", "geom2d", "geom3d", "image", "font", "zip", "xmldsig", "relaxng", "mathml", "formula", "odf/package"]
    | "mathml" => ["binary", "collections", "unicode", "entities", "pretty", "xml", "relaxng", "color", "geom2d", "css", "opentype", "image", "font", "draw", "svg", "svg/draw", "rational", "math", "realinf"]
    | "rdf" => ["binary", "collections", "unicode", "uri", "pretty", "xml", "xdm", "xsd", "regex", "json", "digest", "random", "calendar"]
    | "rdf/http" => ["collections", "unicode", "uri", "json", "http", "rdf"]
    | "rdf/sqlite" => ["sqlite", "rdf"]
    | "riff" => ["binary", "unicode", "encoding"]
    | "ogg" => ["binary", "unicode", "checksum"]
    | "midi" => ["binary", "collections", "unicode", "encoding", "pretty", "json", "xml", "rational", "riff"]
    | "midi/net" => ["binary", "net/addr", "net", "midi"]
    | "audio" => ["binary", "random", "rational", "math"]
    | "wav" => ["binary", "riff", "audio"]
    | "flac" => ["binary", "unicode", "digest", "checksum", "ogg", "audio"]
    | "net" => ["net/addr"]
    | "net/sim" => ["net/addr", "net", "random"]
    | "html" => ["collections", "unicode", "encoding", "entities", "pretty", "xml", "uri", "css", "source", "io"]
    | "test/property" => ["random"]
    | "test/property/basis" => ["random", "test/property"]
    | "test/unit" => ["collections", "test/property"]
    | "test/runner" => ["collections", "json", "test/unit", "terminal"]
    | _ => []
  (* the libraries' tests that took over a minute of CPU under make check's
     load (2026-12-12) and are not in parts: nightly, and the campaign's
     (the testing-time roadmap's D10): three example projects, whole
     programs of 10 to 13 MB of bytecode and their runs, 40 to 340 s by the
     load; the bounded streaming of XSLT, a compile at -O2 of five libraries
     and a run in 16 MB, 97 s; the figures of GFM, 71 s; and SQLite's R-tree
     and its bombs in 16 MB, 67 and 62 s *)
  val libNightly = ["examples/realinf/cas_numerical_engine", "examples/realinf/special_functions_and_complex_plane",
                    "examples/sqlite/query_plan_and_storage_viz", "xslt/@stream-bound", "markdown/gfm_figures",
                    "sqlite/rtree", "sqlite/@bomb-bound", "relation/@bomb-bound", "cube/@bomb-bound"]
  (* each library's one smoke test in the tier quick, tests/lib/quick.txt
     (docs/testing.md, The tier quick): a path under lib, the first word
     of a line *)
  val libQuick =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of n :: _ => if String.isPrefix "#" n then NONE else SOME n | [] => NONE)
      (lines (read (fromRoot "tests/lib/quick.txt")))
    handle _ => []
  fun libTiers ts =
    let fun named ns t = List.exists (fn {path, ...} => List.exists (fn n => n = path) ns) (Test.leaves t)
    in List.map (fn t => tagged ("check" :: (if named libQuick t then ["quick"] else [])) t) (List.filter (not o named libNightly) ts)
       @ List.map (tagged ["nightly", "campaign-only"]) (List.filter (named libNightly) ts) end
  fun examplesJobs lib =
    case List.find (fn (l, _) => l = lib) examplesParts of
      NONE => job (lib ^ "/@examples", ["lib-examples", lib, "guarded"] @ exampleLibraries lib, [], 300, 600)
    | SOME (_, n) =>
        Test.describe (lib ^ "/@examples")
          (List.tabulate (n, fn i => let val k = Int.toString (i + 1) and m = Int.toString n
                                     in job (k ^ "of" ^ m, ["lib-examples-part", lib, "guarded", k, m] @ exampleLibraries lib, [], 300, 600) end))
  val replLibs = ["collections", "binary", "source", "checksum", "io", "unicode", "encoding", "idna", "uri", "entities", "json", "json/path", "yaml", "toml", "ini", "asn1", "asn1/xer", "asn1/jer", "sgml", "terminal", "digest", "crypto", "pki", "tls", "quic", "http", "jsonrpc", "dap", "pretty", "markdown", "markdown/frontmatter", "xml", "regex", "xlink", "xinclude", "xdm", "xpath", "xsd", "relaxng", "xquery", "xslt", "xproc", "compress", "archive", "zip", "arj", "lha", "7z", "tar", "xmldsig", "formula", "opc", "ooxml", "odf/package", "odf", "mathml", "rdf", "rdf/http", "rdf/sqlite", "riff", "ogg", "midi", "midi/net", "audio", "wav", "flac", "color", "geom2d", "geom3d", "math", "css", "icc", "exif", "image", "png", "jpeg", "tiff", "opentype", "font", "draw", "svg", "svg/draw", "pdf", "pdf/draw", "pdf/xmp", "calendar", "plot", "finance", "logic", "sqlite", "csv", "relation", "cube", "zmtp", "jupyter", "lsp", "rational", "realinf", "bdd", "simplex", "fd", "language/c", "language/cpp", "language/haskell", "language/prolog", "language/scheme", "language/lisp", "ffi/model", "ffi/marshal", "ffi/runtime", "ffi/win32/common", "net/addr", "net", "net/sim", "html"]
  val native = Lang.native

  (* the libraries' suites that compare with programs of other systems, which
     CI's check does not have: host suites (nightly, host:NAME, D6; the
     capabilities are tests/runner/main.sml's). PART, when given, is a part
     of the suite that needs none of them, which stays in check under that
     name (lib-suite-part: the suite's --filter PART) *)
  val hostLibSuites =
    [{suite = "image/diff_oracles", hosts = ["pillow", "lcms2"], part = SOME "color-lib-parity"},
     {suite = "jpeg/diff_oracles", hosts = ["pillow", "imagemagick"], part = NONE},
     {suite = "plot/diff_matplotlib", hosts = ["matplotlib"], part = NONE},
     (* the machine's fonts, read by Rune and by fontTools and FreeType *)
     {suite = "opentype/diff_oracles", hosts = ["fonttools"], part = NONE},
     {suite = "svg/diff_oracles", hosts = ["batik", "librsvg", "xmllint"], part = NONE}]
  fun isHostLibSuite name = List.exists (fn {suite, ...} => suite = name) hostLibSuites
  fun libOfSuite suite = OS.Path.dir suite

  (* the component of the library in lib/LIB (tests/runner/components.tsv) *)
  fun libComponent lib =
    if String.isPrefix "test/runner" lib then "runner"
    else if String.isPrefix "test/" lib then "test"
    else if String.isPrefix "ffi/" lib orelse lib = "language/c" then "ffi"
    else if lib = "language/haskell" orelse lib = "language/cpp" then "rhc"
    else if lib = "language/prolog" then "rprolog"
    else if lib = "language/scheme" then "rscheme"
    else if lib = "language/lisp" then "rlisp"
    else lib

  val tree =
    Test.describe ""
      [tagged ["check", "component:compiler"]
         (Test.resources {cpus = 2, memory = 256} (job ("compiler/build-generators", ["build-generators"], [], 256, 120))),
       tagged ["test-external", "html5lib"]
         (Components.tag ["html"] (job ("html5lib", ["html5lib"], [], 1000, 1800))),
       tagged ["check", "test-diagnostics", "component:compiler"]
         (Test.describe "colour" [job ("contrast", ["colour-contrast"], [], 300, 300),
                                  job ("planted-fault", ["colour-contrast-fault"], [], 300, 300)]),
       tagged ["check", "test-ir", "component:compiler"]
         (Test.describe "ir" (List.map (fn s => job (basename s, ["ir-one", s], [], 300, 600))
                                       (glob ("tests/ir", ".sml") @ glob ("tests/ir", ".mid")))),
       tagged ["check", "test-doc", "docs", "component:doc"]
         (Test.describe "doc"
            (List.map (Test.tag "quick")
               (job ("overview", ["doc-overview"], [], 300, 600)
                :: List.map (fn s => job (basename s, ["doc-one", basename s], [], 300, 600)) (glob ("tests/doc", ".sml"))
                @ List.map (fn d => let val n = String.substring (d, 0, size d - 4)
                                    in job (d, ["doc-lib", n], [], 300, 600) end)
                           (List.filter (fn d => String.isSuffix ".lib" d andalso isDir ("tests/doc/" ^ d)) (sort (entries "tests/doc"))))
             (* a figure's whole life, every figure rebuilt: 210 s of CPU,
                not quick's (docs/testing.md, The tier quick) *)
             @ [job ("figures-lifecycle", ["doc-figures-lifecycle"], [], 500, 600)])),
       tagged ["test-lib"]
         (Test.describe "lib"
            (libTiers
            ([Components.tag ["test"] (job ("toy", ["lib-toy"], [], 300, 600)),
              Components.tag ["random"] (Test.requires ["cc"] (job ("random-kat", ["lib-random-kat"], [], 300, 600))),
              Components.tag ["random"] (job ("random-props", ["lib-check", "nofail", "random-props", "test/unit random", "tests/lib/random/props.sml"], [], 300, 600)),
              Components.tag ["random"] (job ("random-check", ["lib-basis-check", "random"], [], 300, 600)),
              Components.tag ["random"] (job ("random-examples", ["lib-examples", "random", "unguarded"], [], 300, 600)),
              Components.tag ["test"] (job ("property-core", ["lib-check", "fingerprint", "property-core", "test/property/basis test/property random", "tests/lib/property/core.sml"], [], 300, 600)),
              Components.tag ["test"] (job ("property-shrink", ["lib-check", "passes", "property-shrink", "test/property/basis test/property", "tests/lib/property/shrink.sml"], [], 300, 600)),
              Components.tag ["test"] (job ("property-instances", ["lib-check", "frozen", "property-instances", "test/property/basis test/property random", "tests/lib/property/instances.sml"], [], 300, 600)),
              Components.tag ["test"] (job ("property-mutants", ["lib-check", "mutants", "property-mutants", "test/property/basis test/property", "tests/lib/property/mutants.sml"], [], 300, 600)),
              Components.tag ["test"] (job ("property-laws", ["lib-laws"], [], 300, 600)),
              Components.tag ["test"] (job ("unit-core", ["lib-check", "passes", "unit-core", "test/unit test/property", "tests/lib/unit/core.sml"], [], 300, 600)),
              Components.tag ["runner"] (job ("runner-props", ["lib-check", "passes", "runner-props", "test/runner test/property test/unit", "tests/lib/runner/props.sml"], [], 300, 600))]
             @ [Components.tag ["compiler"] (job ("compiler/api", ["lib-suite", "compiler", "tests/lib/compiler/api.sml"], [], 500, 600)),
                Components.tag ["compiler"] (job ("compiler/@check", ["lib-basis-check", "compiler"], [], 500, 600)),
                Components.tag ["ffi"] (job ("ffi/win32/mock/contract", ["lib-win32-contract"], [], 500, 600)),
                Components.tag ["compiler"] (job ("compiler/@examples", ["lib-examples", "compiler", "guarded"], [], 500, 600))]
             @ List.concat (List.map (fn lib => let val t = String.translate (fn #"/" => "-" | c => str c) lib
                                                in List.map (Components.tag [libComponent lib])
                                                     [job (t ^ "-check", ["lib-basis-check", lib], [], 300, 600),
                                                      job (t ^ "-examples", ["lib-examples", lib, "guarded"], [], 300, 600)] end)
                                     ["test/property", "test/property/basis", "test/unit", "test/runner"])
             @ List.concat (List.map (fn lib => List.map (Components.tag [libComponent lib]) (
                                        List.map (fn s => job (lib ^ "/" ^ basename s, ["lib-suite", lib, s], [], 500, 600))
                                                 (List.filter (fn s => not (isHostLibSuite (lib ^ "/" ^ basename s)))
                                                              (glob ("tests/lib/" ^ lib, ".sml")))
                                        @ List.mapPartial (fn {suite, part = SOME p, ...} =>
                                                                if libOfSuite suite = lib
                                                                then SOME (job (lib ^ "/" ^ p, ["lib-suite-part", lib, "tests/lib/" ^ suite ^ ".sml", p],
                                                                                [], 500, 600))
                                                                else NONE
                                                            | _ => NONE) hostLibSuites
                                        @ (if lib="zmtp" orelse lib="jupyter" orelse lib="net"
                                           then [Test.requires ["python3"] (job (lib ^ "/@interop", ["lib-interop", lib], [], 500, 600))]
                                           else [])
                                        @ (if lib="xml"
                                           then [job ("xml/@stream-bound", ["lib-xml-stream-bound"], [], 300, 600)]
                                           else if lib="xslt"
                                           then [job ("xslt/@stream-bound", ["lib-xslt-stream-bound"], [], 300, 600)]
                                           else if lib="html"
                                           then [job ("html/@bomb-bound", ["lib-html-bomb-bound"], [], 300, 600),
                                                 job ("html/@stream-bound", ["lib-html-stream-bound"], [], 300, 600)]
                                           else if lib="image"
                                           then [job ("image/@bomb-bound", ["lib-image-bomb-bound"], [], 300, 600)]
                                           else if lib="pdf"
                                           then [job ("pdf/@bomb-bound", ["lib-pdf-bomb-bound"], [], 300, 600)]
                                           else if lib="calendar"
                                           then [job ("calendar/@bomb-bound", ["lib-calendar-bomb-bound"], [], 300, 600)]
                                           else if lib="plot"
                                           then [job ("plot/@bomb-bound", ["lib-plot-bomb-bound"], [], 300, 600)]
                                           else if lib="finance"
                                           then [job ("finance/@bomb-bound", ["lib-finance-bomb-bound"], [], 300, 600)]
                                           else if lib="binary"
                                           then [job ("binary/@bomb-bound", ["lib-binary-bomb-bound"], [], 300, 600)]
                                           else if lib="io"
                                           then [job ("io/@bomb-bound", ["lib-io-bomb-bound"], [], 300, 600)]
                                           else if lib="logic"
                                           then [job ("logic/@bomb-bound", ["lib-logic-bomb-bound"], [], 300, 600)]
                                           else if lib="sqlite"
                                           then [job ("sqlite/@bomb-bound", ["lib-sqlite-bomb-bound"], [], 300, 600)]
                                           else if lib="relation"
                                           then [job ("relation/@bomb-bound", ["lib-relation-bomb-bound"], [], 300, 600)]
                                           else if lib="cube"
                                           then [job ("cube/@bomb-bound", ["lib-cube-bomb-bound"], [], 300, 600)]
                                           else if lib="realinf"
                                           then [job ("realinf/@bomb-bound", ["lib-realinf-bomb-bound"], [], 300, 600)]
                                           else if lib="yaml"
                                           then [job ("yaml/@bomb-bound", ["lib-yaml-bomb-bound"], [], 300, 600),
                                                 job ("yaml/@stream-bound", ["lib-yaml-stream-bound"], [], 300, 600)]
                                           else if lib="toml"
                                           then [job ("toml/@bomb-bound", ["lib-toml-bomb-bound"], [], 300, 600),
                                                 job ("toml/@stream-bound", ["lib-toml-stream-bound"], [], 300, 600)]
                                           else if lib="markdown"
                                           then [job ("markdown/@bomb-bound", ["lib-md-bomb-bound"], [], 300, 600),
                                                 job ("markdown/@stream-bound", ["lib-md-stream-bound"], [], 300, 600)]
                                           else if lib="json"
                                           then [job ("json/@bomb-bound", ["lib-json-bomb-bound"], [], 300, 600),
                                                 job ("json/@stream-bound", ["lib-json-stream-bound"], [], 300, 600)]
                                           else if lib="asn1"
                                           then [job ("asn1/@bomb-bound", ["lib-asn1-bomb-bound"], [], 300, 600),
                                                 job ("asn1/@stream-bound", ["lib-asn1-stream-bound"], [], 300, 600)]
                                           else if lib="ini"
                                           then [job ("ini/@bomb-bound", ["lib-ini-bomb-bound"], [], 300, 600),
                                                 job ("ini/@stream-bound", ["lib-ini-stream-bound"], [], 300, 600)]
                                           else if lib="sgml"
                                           then [job ("sgml/@bomb-bound", ["lib-sgml-bomb-bound"], [], 300, 600),
                                                 job ("sgml/@stream-bound", ["lib-sgml-stream-bound"], [], 300, 600)]
                                           else if lib="idna"
                                           then [job ("idna/@bomb-bound", ["lib-idna-bomb-bound"], [], 300, 600)]
                                           else if lib="zip"
                                           then [job ("zip/@bomb-bound", ["lib-zip-bomb-bound"], [], 300, 600)]
                                           else if lib="arj"
                                           then [job ("arj/@bomb-bound", ["lib-arj-bomb-bound"], [], 300, 600)]
                                           else if lib="lha"
                                           then [job ("lha/@bomb-bound", ["lib-lha-bomb-bound"], [], 300, 600)]
                                           else if lib="7z"
                                           then [job ("7z/@bomb-bound", ["lib-7z-bomb-bound"], [], 300, 600)]
                                           else if lib="tar"
                                           then [job ("tar/@bomb-bound", ["lib-tar-bomb-bound"], [], 300, 600)]
                                           else if lib="ooxml"
                                           then [job ("ooxml/@bomb-bound", ["lib-ooxml-bomb-bound"], [], 300, 600)]
                                           else if lib="relaxng"
                                           then [job ("relaxng/@stream-bound", ["lib-relaxng-stream-bound"], [], 300, 600)]
                                           else if lib="odf"
                                           then [job ("odf/@bomb-bound", ["lib-odf-bomb-bound"], [], 300, 600)]
                                           else if lib="pki"
                                           then [job ("pki/@bomb-bound", ["lib-pki-bomb-bound"], [], 300, 600)]
                                           else if lib="tls"
                                           then [job ("tls/@bomb-bound", ["lib-tls-bomb-bound"], [], 300, 600)]
                                           else if lib="quic"
                                           then [job ("quic/@bomb-bound", ["lib-quic-bomb-bound"], [], 300, 600)]
                                           else if lib="http"
                                           then [job ("http/@bomb-bound", ["lib-http-bomb-bound"], [], 300, 600)]
                                           else if lib="mathml"
                                           then [job ("mathml/@bomb-bound", ["lib-mathml-bomb-bound"], [], 300, 600)]
                                           else if lib="rdf"
                                           then [job ("rdf/@bomb-bound", ["lib-rdf-bomb-bound"], [], 300, 600)]
                                           else if lib="midi"
                                           then [job ("midi/@bomb-bound", ["lib-midi-bomb-bound"], [], 300, 600)]
                                           else if lib="wav"
                                           then [job ("wav/@bomb-bound", ["lib-wav-bomb-bound"], [], 300, 600)]
                                           else if lib="flac"
                                           then [job ("flac/@bomb-bound", ["lib-flac-bomb-bound"], [], 300, 600)]
                                           else if lib="net/sim"
                                           then [job ("net/sim/@determinism", ["lib-net-sim-determinism"], [], 500, 600)]
                                           else [])
                                        @ [job (lib ^ "/@check", ["lib-basis-check", lib], [], 300, 600),
                                           examplesJobs lib]))
                                     replLibs)
             @ List.map (fn p : ExampleProjects.project =>
                           Components.tag (List.map libComponent (#libraries p))
                             (job (ExampleProjects.name (#build p),
                                   ["lib-rune-only-example", #build p], [], 500, 600)))
                        (List.filter (fn p => #gate p = ExampleProjects.RuneOnly) ExampleProjects.projects)))),
       tagged ["nightly", "test-lib"]
         (Test.describe "lib"
            (List.map (fn {suite, hosts, ...} =>
                         Components.tag [libComponent (libOfSuite suite)]
                           (Test.requires hosts
                              (tagged (List.map (fn h => "host:" ^ h) hosts)
                                 (job (suite, ["lib-suite", libOfSuite suite, "tests/lib/" ^ suite ^ ".sml"], [], 500, 600)))))
                      hostLibSuites)),
       (* not in the levels but nightly: a machine may forbid user namespaces *)
       tagged ["library", "nightly", "component:net"]
         (Test.describe "lib-net"
            [Test.requires ["netns"] (job ("netns", ["lib-net-netns"], [], 500, 900)),
             Test.requires ["strace"] (job ("syscalls", ["lib-net-syscalls"], [], 300, 600))]),
       tagged ["check", "test-incremental", "component:compiler"]
         (Test.describe "flexrec"
            (List.concat (List.map (fn (mode, _) =>
                                      List.concat (List.map (fn p => List.map (fn how => job (mode ^ "." ^ p ^ "." ^ how,
                                                                                              ["flexrec-one", mode, p, how], [], 300, 600))
                                                                                ["whole", "units"])
                                                            flexPrograms))
                                   flexModes)
             @ List.map (fn p => job ("repl." ^ p, ["flexrec-repl", p], [], 500, 600)) ["next_dec", "two_types", "after_semicolon"])),
       tagged ["check", "test-incremental", "component:compiler"]
         (Test.describe "overloading"
            (List.concat (List.map (fn (option, programs, modes) =>
                                      List.concat (List.map (fn (mode, _) =>
                                        List.concat (List.map (fn p =>
                                          List.map (fn how => job (option ^ "." ^ mode ^ "." ^ p ^ "." ^ how,
                                                                   ["overloading-one", option, mode, p, how], [], 300, 600))
                                                   ["whole", "units"]) programs)) modes))
                                   [("overloading", overloadPrograms, overloadModes), ("free-tyvars", freePrograms, freeModes)])
             @ List.map (fn (option, mode, p) => job ("repl." ^ option ^ "." ^ mode ^ "." ^ p, ["overloading-repl", option, mode, p],
                                                       [], 500, 600))
                        [("overloading", "topdec", "o_next_dec"), ("free-tyvars", "later", "f_ref_next_dec"),
                         ("free-tyvars", "later", "f_ref_after_semicolon"), ("free-tyvars", "monotype", "f_ref_alone")]
             @ [job ("cache", ["overloading-cache"], [], 500, 600)])),
       tagged ["check", "test-ir", "component:compiler"]
         (Test.describe "faults" (List.map (fn (spec, _, _) => job (spec, ["fault-one", spec], [], 600, 600)) faults)),
       tagged ["check", "component:compiler"]
         (Test.describe "compiler"
            (tagged ["test"] (job ("stack", ["compiler", "bin/rune-stack"], [], 300, 600))
             :: tagged ["test"] (job ("lint-rules", ["compiler-lint-rules"], [], 800, 900))
             :: tagged ["test"] (job ("pass-names", ["compiler-pass-names"], [], 500, 600))
             :: tagged ["test"] (job ("mid-client", ["compiler-mid-client"], [], 800, 900))
             :: tagged ["test"] (job ("mid-readback", ["compiler-mid-readback"], [], 1500, 900))
             :: [tagged ["test"] (job ("astlint-faults", ["compiler-astlint-faults"], [], 500, 600))])),
       (* each host's build of the compiler, in its host suite (Lang.hostTags) *)
       tagged ["component:compiler"]
         (Test.describe "compiler"
            (List.map (fn h => Test.requires [h] (tagged ("test-all" :: Lang.hostTags h) (job (h, ["compiler", "bin/rune-" ^ h], [], 500, 600))))
                      Lang.hosts)),
       tagged ["check", "component:runtime"]
         (Test.describe "limits"
            ([tagged ["test"] (job ("stack", ["limits", "bin/rune-stack", "bin/runevm-stack"], [], 300, 600)),
              tagged ["test-register"] (job ("register", ["limits", "bin/rune", "bin/runevm"], [], 300, 600))]
             @ (if native then [tagged ["test-native"] (job ("native", ["limits", "bin/rune-stack", "bin/runevm-native"], [], 500, 600))]
                else []))),
       tagged ["check", "component:compiler", "component:runtime"]
         (Test.describe "equality"
            [tagged ["test"] (job ("stack", ["equality", "stack"], [], 1200, 900)),
             tagged ["test-register-jit"] (job ("register", ["equality", "register"], [], 1200, 1800))]),
       tagged ["check", "component:runtime"]
         (Test.describe "tags"
            ([tagged ["test"] (job ("stack", ["tags", "stack"], [], 1200, 900)),
              tagged ["test-register-jit"] (job ("register", ["tags", "register"], [], 1200, 1800))]
             @ (if native then [tagged ["test-native"] (job ("native", ["tags", "native"], [], 1200, 900))] else []))),
       tagged ["check", "component:runtime/stack"]
         (Test.describe "heap-stack"
            ([tagged ["test"] (job ("stack", ["heap-stack", "bin/rune-stack", "bin/runevm-stack"], [], 300, 600)),
              tagged ["test-register"] (job ("register", ["heap-stack", "bin/rune", "bin/runevm"], [], 300, 600))]
             @ (if native then [tagged ["test-native"] (job ("native", ["heap-stack", "bin/rune-stack", "bin/runevm-native"], [], 500, 600))]
                else []))),
       tagged ["check", "component:runtime"]
         (Test.describe "sizes"
            ([tagged ["test"] (job ("stack", ["sizes", "bin/rune-stack", "bin/runevm-stack"], [], 300, 600)),
              tagged ["test-register"] (job ("register", ["sizes", "bin/rune", "bin/runevm"], [], 300, 600))]
             @ (if native then [tagged ["test-native"] (job ("native", ["sizes", "bin/rune-stack", "bin/runevm-native"], [], 500, 600))]
                else []))),
       tagged ["check", "component:runtime/gc"]
         (Test.describe "gc-log"
            ([tagged ["test"] (job ("stack", ["gc-log", "bin/rune-stack", "bin/runevm-stack"], [], 300, 600)),
              tagged ["test-register"] (job ("register", ["gc-log", "bin/rune", "bin/runevm"], [], 300, 600))]
             @ (if native then [tagged ["test-native"] (job ("native", ["gc-log", "bin/rune-stack", "bin/runevm-native"], [], 500, 600))]
                else [])))]
end
