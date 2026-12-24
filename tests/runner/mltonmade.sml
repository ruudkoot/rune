(* MLton's compiler made by Rune and put to work (docs/testing.md, MLton
   made by Rune): its 606 files compiled as one program at a level, and the
   compiler that comes out type-checks one small program and compiles
   another with MLton's Basis Library to assembly. It found a call that
   dropped an argument in a compiler every other test had passed
   (ir-and-optimization M22).

   What MLton asks of an installation it is given here: its Basis Library
   from its own sources, and the description of a target that MLton's
   runtime writes when it is built (tests/external/mlton-made/target, of
   amd64-linux), so that no MLton, C compiler or GMP is needed. It stops at
   the assembly (-stop g).

   What is expected of it is not Rune's word alone. one.basis is, byte for
   byte, what the same sources (5fe943391) print when MLton 20241230 has
   compiled them; of hello.generated the masked digests are that MLton's
   too (2026-12-23), with the same target and arguments:
     mlton-compile LIB -mlb-path-var 'SML_LIB $(LIB_MLTON_DIR)/sml'
       -stop g -output hello hello.sml
   and `rune-external mlton-made --digest DIR` on its output. The exact
   digests are Rune's: the two outputs have the same size and differ in the
   numbers of 25 of the 40 types of objects, which are one permutation of
   MLton's (as an index i, or as a header 2i+1), and in MLtonMain's magic
   number. MLton numbers its types in the order of a hash table, and
   String.hash wraps in Word, 32 bits there and 63 here. *)
structure MLtonMade =
struct
  open Sh
  exception Failed of string
  exception Usage
  (* a failure names the stage it is of *)
  fun fail stage why = raise Failed (stage ^ ": " ^ why)
  val given = fromRoot "tests/external/mlton-made"
  (* MLton's sources, as bin/rune-build setup-mlton prepares them *)
  fun sources () = fromRoot (env ("MLTON_SOURCES", "corpus/mlton/mlton"))
  val prepared = "mlton/mlton-rune.txt"
  (* the most the compile's heap may be, in bytes: the lints keep a program
     beside the one they check, and in 6 GB collect without end *)
  fun heapLimit lint = if lint = "" then "6442450944" else "10737418240"

  (* A generated file's lines but for what a checkout's state changes: the
     first, which names the version, and MLtonMain's magic number, which is
     made of its hash *)
  fun settled text =
    let
      val (_, rest) = Substring.splitl (fn c => c <> #"\n") (Substring.full text)
      fun line l =
        if not (String.isPrefix "MLtonMain (" l) then l
        else case String.fields (fn c => c = #",") l of a :: _ :: more => String.concatWith "," (a :: " MAGIC" :: more) | _ => l
    in List.map line (String.fields (fn c => c = #"\n") (Substring.string rest)) end
  (* a line with each number in it, decimal or 0x..., as an N *)
  fun masked l =
    let
      fun go (#"0" :: #"x" :: cs, acc) = go (drop Char.isHexDigit cs, #"N" :: acc)
        | go (c :: cs, acc) = if Char.isDigit c then go (drop Char.isDigit cs, #"N" :: acc) else go (cs, c :: acc)
        | go ([], acc) = String.implode (List.rev acc)
      and drop f (c :: cs) = if f c then drop f cs else c :: cs
        | drop _ [] = []
    in go (String.explode l, []) end
  (* what hello.generated holds of the generated files in a directory: the
     name, the size, the digest, and the digest of the masked lines, sorted *)
  fun digests dir =
    let
      fun digest f =
        let val ls = settled (read (dir ^ "/" ^ f))
        in String.concatWith " " [f, Int.toString (List.foldl (fn (l, n) => size l + 1 + n) 0 ls),
             "exact", CachePlant.contentHash (String.concatWith "\n" ls),
             "masked", CachePlant.contentHash (String.concatWith "\n" (sort (List.map masked ls)))] ^ "\n" end
      fun generated f = String.isPrefix "hello." f andalso (String.isSuffix ".s" f orelse String.isSuffix ".c" f)
    in String.concat (List.map digest (sort (List.filter generated (entries dir)))) end

  fun check {rune, level, lint, out} =
    let
      val dir = sources ()
      val () = if exists (dir ^ "/" ^ prepared) then ()
               else fail "the sources" ("no " ^ dir ^ "/" ^ prepared ^ " (bin/rune-build setup-mlton DIR, then MLTON_SOURCES=DIR)")
      val () = (rmTree out; mkdirs (out ^ "/lib/sml"); mkdirs (out ^ "/lib/targets/self/sml"))
      val vm = fromRoot "bin/runevm"
      val made = out ^ "/mlton.rbc"
      (* a command's status, its streams in files of out named after it.
         bin/rune-test sets RUNE_LINT for every test; here --lint alone says
         what is linted, for what it costs *)
      fun exec name dir timeout cmd =
        Children.exec {addressSpace = NONE, cpuTime = SOME timeout, fileSize = SOME (1024 * 1024 * 1024), core = SOME 0}
          (setEnv ("RUNE_CACHE", "") o unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE", "RUNE_LINT"])
          {cmd = cmd, dir = SOME dir, stdin = "", stdout = out ^ "/" ^ name ^ ".out", stderr = out ^ "/" ^ name ^ ".err", timeout = timeout}
      (* the first line of a command's error, or how it ended *)
      fun said (name, status) =
        case lines (read (out ^ "/" ^ name ^ ".err")) of
          l :: _ => l
        | [] => if status = 124 then "it took too long" else "status " ^ Int.toString status
      (* the files by the names their list gives them, from its directory,
         so that the bytecode does not depend on where the sources are *)
      val compiled = exec "compile" (dir ^ "/mlton") 7200
                       ([vm, "--heap-size", "67108864", "--heap-limit", heapLimit lint, rune, "--lib", fromRoot "lib", "--no-warnings", level]
                        @ (if lint = "" then [] else ["--lint=" ^ lint]) @ words (dir ^ "/" ^ prepared) @ ["-o", made])
      val () = if compiled = 0 then ()
               else let val l = said ("compile", compiled)
                    in fail (if String.isSubstring "lint after" l then "the lint" else "the compile")
                            ("Rune does not make MLton at " ^ level ^ ": " ^ l) end
      val () = Posix.FileSys.symlink {old = dir ^ "/basis-library", new = out ^ "/lib/sml/basis"}
      val () = List.app (fn f => write (out ^ "/lib/targets/self/" ^ f, read (given ^ "/target/" ^ f))) ["arch", "os", "constants"]
      val () = write (out ^ "/lib/targets/self/sml/c-types.sml", read (given ^ "/target/c-types.sml"))
      val () = List.app (fn f => write (out ^ "/" ^ f, read (given ^ "/" ^ f))) ["one.sml", "one.mlb", "hello.sml"]
      fun mlton stage name args =
        let val status = exec name out 1800 ([vm, "--heap-limit", "4294967296", made, out ^ "/lib", "-mlb-path-var", "SML_LIB $(LIB_MLTON_DIR)/sml"] @ args)
        in if status = 0 then () else fail stage ("the MLton made at " ^ level ^ " dies on " ^ name ^ ".sml: " ^ said (name, status)) end
      fun expect stage file what =
        if same (out ^ "/" ^ file, given ^ "/" ^ file) then ()
        else fail stage ("the MLton made at " ^ level ^ " " ^ what ^ ": " ^ difference (given ^ "/" ^ file, out ^ "/" ^ file))
      (* one file without a Basis Library: what MLton says its basis is *)
      val () = mlton "the start" "one" ["-stop", "tc", "-show-basis", "one.basis", "one.mlb"]
      val () = expect "the basis" "one.basis" "finds another basis of one.sml"
      (* and one with it, through every pass of MLton's to its assembly *)
      val () = mlton "the run" "hello" ["-stop", "g", "-output", "hello", "hello.sml"]
      val () = write (out ^ "/hello.generated", digests out)
      val () = expect "the digest" "hello.generated" "generates other code for hello.sml"
    in say ("PASS MLton made at " ^ level ^ (if lint = "" then "" else ", linted at " ^ lint) ^ "\n") end
    handle Failed why => (say ("FAIL " ^ why ^ "\n"); Posix.Process.exit 0w1)

  (* bin/rune-external mlton-made [--rune FILE.rbc] [--lint N] [--out DIR] LEVEL
     bin/rune-external mlton-made --digest DIR *)
  fun main ["--digest", d] = say (digests (fromRoot d))
    | main args =
        let
          fun go ("--rune" :: f :: rest, {rune, level, lint, out}) = go (rest, {rune = fromRoot f, level = level, lint = lint, out = out})
            | go ("--lint" :: n :: rest, {rune, level, lint, out}) = go (rest, {rune = rune, level = level, lint = n, out = out})
            | go ("--out" :: d :: rest, {rune, level, lint, out}) = go (rest, {rune = rune, level = level, lint = lint, out = fromRoot d})
            | go ([l], {rune, level, lint, out}) = if String.isPrefix "-O" l then {rune = rune, level = l, lint = lint, out = out} else raise Usage
            | go _ = raise Usage
        in check (go (args, {rune = fromRoot "bin/rune.rbc", level = "-O1", lint = "", out = Sh.run ^ "/mlton-made"})) end
        handle Usage => (say "usage: rune-external mlton-made [--rune FILE.rbc] [--lint N] [--out DIR] -O1|-O2, or --digest DIR\n";
                         Posix.Process.exit 0w2)
end
