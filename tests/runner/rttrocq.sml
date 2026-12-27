(* What rtt reads of Rocq's compiled files, held against what OCaml reads of
   them (docs/testing.md, rtt's tests; tests/rtt/rocq/README.md). Two programs
   print the same of a file, a line for each declaration with a hash of each of
   its parts: tests/rtt/rocq/vodump.ml, which reads it with OCaml's Marshal and
   Rocq's own types, and vodump.sml, which reads it with language/rocq.
     - rtt/rocq-small: vodump.sml on the small files of the repository, whose
       lines from vodump.ml are kept beside them.
     - rtt/rocq-corelib and rtt/rocq-stdlib: both on the files of the corpus
       `rocq` (tools/corpora/README.md), vodump.ml compiled by the OCaml that
       is in it. What a build of other people's code made runs in the corpora's
       sandbox and nowhere else, here too. *)
structure RttRocq =
struct
  structure S = Sh
  open RttChecks

  val sources = "tests/rtt/rocq/"

  (* 1.5 GB, of which the largest file of Stdlib needs a third *)
  val heap = "1500000000"

  (* A command run to its end whose status must be 0, its output in a file. *)
  fun must dir (what, cmd, out) =
    let
      val err = dir ^ "/err"
      val status = S.exec {cmd = cmd, dir = NONE, stdin = "", stdout = out, stderr = err, timeout = 3000}
    in
      need (status = 0, what ^ ": status " ^ Int.toString status ^ ": " ^ S.read err)
    end

  (* vodump.sml, compiled. *)
  fun ours dir =
    let val program = dir ^ "/vodump.rbc"
    in
      must dir ("bin/rune",
                ["bin/rune", "--library", "language/rocq", "--library", "language/cic", "--library", "collections",
                 "-o", program, sources ^ "vodump.sml"], dir ^ "/log");
      fn (files, out) => must dir ("vodump.sml", ["bin/runevm", "--heap-limit", heap, program] @ files, out)
    end

  (* A command in the corpora's sandbox: it sees the machine's /usr, the corpus
     as /sets/rocq, where it was built, and `dir` as /work, and no network. *)
  fun boxed (dir, corpus) cmd =
    CorporaSandbox.base
    @ ["--ro-bind", corpus, "/sets/rocq", "--bind", dir, "/work", "--tmpfs", "/tmp", "--chdir", "/work", "--clearenv",
       "--setenv", "PATH", "/usr/bin:/bin", "--setenv", "OCAMLLIB", "/sets/rocq/lib/ocaml"]
    @ cmd

  (* vodump.ml, compiled in this directory with the OCaml of the corpus against
     Rocq's kernel, whose libraries are named in the order they are linked in.
     The files are named by their paths in the corpus. *)
  fun theirs (dir, corpus) =
    let
      val () = S.write (dir ^ "/vodump.ml", S.read (sources ^ "vodump.ml"))
      val boxed = boxed (dir, corpus)
      fun rocq x = ["-I", "/sets/rocq/lib/rocq-runtime/" ^ x]
    in
      must dir ("ocamlopt",
                boxed (["/sets/rocq/bin/ocamlopt.opt", "-w", "-a", "-I", "+threads", "-I", "/sets/rocq/lib/zarith"]
                       @ List.concat (map rocq ["perf", "boot", "clib", "config", "lib", "vm", "kernel"])
                       @ map (fn x => x ^ ".cmxa")
                             ["unix", "str", "threads", "dynlink", "zarith", "config", "clib", "boot", "coqperf",
                              "lib", "coqrun", "kernel"]
                       @ ["-o", "vodump", "vodump.ml"]), dir ^ "/log");
      fn (files, out) => must dir ("vodump.ml", boxed ("./vodump" :: map (fn f => "/sets/rocq/" ^ f) files), out)
    end

  (* The first line in which two texts differ. *)
  fun same (what, theirs, ours) =
    let
      fun go (a :: l, b :: m) = if a = b then go (l, m) else SOME (a, b)
        | go ([], []) = NONE
        | go (a :: _, []) = SOME (a, "nothing")
        | go ([], b :: _) = SOME ("nothing", b)
    in
      case go (S.lines theirs, S.lines ours) of
        NONE => ()
      | SOME (a, b) => raise Fail (what ^ ": OCaml reads\n  " ^ a ^ "\nand rtt\n  " ^ b)
    end

  fun small () =
    let
      val dir = directory "rocq-small"
      val home = sources ^ "small/"
      val files = map (fn f => home ^ f ^ ".vo") ["Kernel", "Machine", "That", "This"]
    in
      ours dir (files, dir ^ "/ours");
      same ("the small files", S.read (home ^ "expected.txt"), S.read (dir ^ "/ours"))
    end

  (* The .vo files of the corpus below `part`, by name, each by its path in the
     corpus. *)
  fun below (set, part) =
    List.concat (map (fn f =>
                        let val f = part ^ "/" ^ f
                        in
                          if S.isDir (set ^ "/" ^ f) then below (set, f)
                          else if String.isSuffix ".vo" f then [f] else []
                        end)
                     (S.entries (set ^ "/" ^ part)))

  (* At most `n` files at a time, so that a difference is found near its file
     and no program holds more than those. *)
  fun chunks n files =
    if length files <= n then [files] else List.take (files, n) :: chunks n (List.drop (files, n))

  (* `least` is how many files there are at least: a corpus that lost its files
     would show no difference. *)
  fun corpus (name, part, least) set () =
    let
      val dir = directory name
      val files = below (set, "lib/coq/" ^ part)
      val () = need (length files >= least, "no more than " ^ Int.toString (length files) ^ " .vo in " ^ part)
      val ours = ours dir
      val theirs = theirs (dir, set)
    in
      app (fn files =>
             (theirs (files, dir ^ "/theirs");
              ours (map (fn f => set ^ "/" ^ f) files, dir ^ "/ours");
              same (hd files ^ " and " ^ Int.toString (length files - 1) ^ " after it",
                    S.read (dir ^ "/theirs"), S.read (dir ^ "/ours"))))
          (chunks 40 files);
      S.say (Int.toString (length files) ^ " files\n")
    end

  (* ---- The jobs ---- *)

  fun command args =
    case args of
      ["rtt-rocq-small"] => SOME (fn () => test "rtt/rocq-small" small)
    | ["rtt-rocq-corelib", set] =>
        SOME (fn () => test "rtt/rocq-corelib" (corpus ("rocq-corelib", "theories", 60) set))
    | ["rtt-rocq-stdlib", set] =>
        SOME (fn () => test "rtt/rocq-stdlib" (corpus ("rocq-stdlib", "user-contrib", 600) set))
    | _ => NONE

  fun job (name, args, seconds, memory) =
    Test.needs ["bin/rune", "bin/runevm"] (Test.it name
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test rtt-" ^ name ^ args],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = 1,
       memory = memory, pools = [], exclusive = false, after = [], judge = S.failLines})

  fun tagged tags t = foldl (fn (x, t) => Test.tag x t) t tags

  (* Those of the corpus are skipped on a machine without it. *)
  fun tree () : Run.command Test.tree =
    let
      fun corpus t = Corpora.requires "rocq" (Test.requires ["bwrap"] t)
      fun set () = " " ^ S.quote (Corpora.file ("rocq", ""))
    in
      tagged ["test-rtt", "component:rtt"]
        (Test.describe "rtt"
           [Test.tag "check" (job ("rocq-small", "", 120, 600)),
            tagged ["nightly", "campaign-only"] (corpus (job ("rocq-corelib", set (), 900, 1600))),
            Test.tag "measure" (corpus (job ("rocq-stdlib", set (), 3000, 1600)))])
    end
end
