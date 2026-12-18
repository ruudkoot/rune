(* What a compiler makes of the tree's programs, for a change that must not
   move it (docs/plans/performance/big-adts.md, Testing: the byte-identical
   gates; docs/testing.md, The scaling guard). Run with the compiler of the
   parent commit and with the changed one, in the same tree, and compare the
   two files with cmp: the bytecode, the exit status and the diagnostics of
   every compile, and the unit files of every compile in units, the same.

     bin/rune-test gate COMPILER.rbc OUT [whole|ir|units|boot]...

   COMPILER.rbc runs on bin/runevm with --lib lib, RUNE_CACHE empty and no
   RUNE_LINT; copy the two compilers to directories of the same name's
   length first, since a count of a path's characters reaches what is
   hashed. The parts, all by default:
     whole   tests/lang, tests/errors (with their .cargs), the Basis
             Library suite's programs as tests/runner/basis.sml composes
             them, and tests/functors, units, flexrec, overloading,
             compiler, thunks and perf, each compiled whole
     ir      tests/ir as make test-ir compiles it: the stack target,
             --lint=3, its first line's dump flags; its output too
     units   the programs of tests/lang that declare a datatype, and
             tests/units and tests/functors, in units (--units --no-cache
             --emit-units), every unit file
     boot    the bootstrap's files (rune.plan), whole at lint 0 and 2, and
             in units
   OUT gets, for each compile, `=== LABEL`, its standard error, `exit N`
   and the SHA-256 of each file it made, with the provenance a unit's code
   carries (lib/compiler/backend/link.sml: a hash of the compiler's
   identity, Config.identity, and of the source) left out, since two
   compilers' identities differ. *)
structure Gate =
struct
  open Sh

  (* the provenance of a unit's code, \001RuneSource:HASH:, without its hash *)
  fun unprovenanced (text : string) : string =
    let
      val marker = "\001RuneSource:"
      fun go (s, acc) =
        let val (pre, rest) = Substring.position marker s
        in
          if Substring.isEmpty rest then String.concat (List.rev (Substring.string pre :: acc))
          else
            let
              val after = Substring.triml (size marker) rest
              val tail = Substring.dropl Char.isHexDigit after
            in
              if Substring.size tail > 0 andalso Substring.sub (tail, 0) = #":"
              then go (Substring.triml 1 tail, marker ^ ":" :: Substring.string pre :: acc)
              else go (after, marker :: Substring.string pre :: acc)
            end
        end
    in go (Substring.full text, []) end

  fun digest (file : string) : string =
    let val s = BinIO.openIn file
        val bytes = Byte.bytesToString (BinIO.inputAll s) before BinIO.closeIn s
    in Hex.encodeString (Sha256.digest (unprovenanced bytes)) end

  fun words (file : string) : string list = if exists file then String.tokens Char.isSpace (read file) else []
  fun cargs (p : string) : string list = words (String.substring (p, 0, size p - 4) ^ ".cargs")
  fun firstLine' (file : string) : string = case String.fields (fn c => c = #"\n") (read file) of l :: _ => l | [] => ""
  (* the text of a first line `(* KEY: TEXT *)`, or none *)
  fun marked (key : string, line : string) : string option =
    let val head = "(* " ^ key ^ ": "
    in
      if String.isPrefix head line andalso String.isSuffix " *)" line
      then SOME (String.substring (line, size head, size line - size head - 3)) else NONE
    end

  fun main (rbc : string, outFile : string, parts : string list) : unit =
    let
      val here = OS.FileSys.getDir ()
      fun absolute p = OS.Path.mkAbsolute {path = p, relativeTo = here}
      val rbc = absolute rbc
      val outFile = absolute outFile
      val tmp = run ^ "/gate"
      val () = (rmTree tmp; mkdirs tmp)
      val o' = tmp ^ "/o.rbc" and u = tmp ^ "/u" and out = tmp ^ "/out" and err = tmp ^ "/err"
      val acc : string list ref = ref []
      fun put s = acc := s :: !acc
      val envf = setEnv ("RUNE_CACHE", "") o unsetEnv ["RUNE_LINT"]
      val count = ref 0 and succeeded = ref 0
      fun compile (label : string, limit : int, args : string list) =
        let
          val () = (rmTree o'; rmTree u; mkdirs u)
          val status = execEnv envf {cmd = [fromRoot "bin/runevm", "--heap-limit", "6000000000", rbc, "--lib", "lib"] @ args,
                                     dir = SOME root, stdin = "", stdout = out, stderr = err, timeout = limit}
          val units = List.filter (fn n => n <> "units") (sort (entries u))
        in
          count := !count + 1;
          if status = 0 then succeeded := !succeeded + 1 else ();
          put ("=== " ^ label ^ "\n");
          put (read err);
          put ("exit " ^ Int.toString status ^ "\n");
          if exists o' andalso OS.FileSys.fileSize o' > 0 then put ("sha " ^ digest o' ^ "\n") else ();
          List.app (fn n => put (digest (u ^ "/" ^ n) ^ "  ./" ^ n ^ "\n")) units;
          if exists (u ^ "/units") then
            put ("units: " ^ String.concatWith " " (List.map (fn l => if String.isPrefix (u ^ "/") l
                                                                    then String.extract (l, size u + 1, NONE) else l)
                                                             (lines (read (u ^ "/units")))) ^ "\n")
          else ()
        end
      fun files (dir, suffix) = List.map (fn p => String.extract (p, size root + 1, NONE)) (glob (fromRoot dir, suffix))
      fun part "whole" =
            (List.app (fn p => compile (p, 300, cargs p @ ["-o", o', p])) (files ("tests/lang", ".sml") @ files ("tests/errors", ".sml"));
             List.app (fn p =>
                         if List.exists (fn n => OS.Path.file p = n) ["harness.sml", "finish.sml"] then ()
                         else
                           let val uses = List.concat (List.mapPartial (fn l => Option.map (String.tokens Char.isSpace)
                                                                                           (marked ("uses", l)))
                                                                       (lines (read (fromRoot p))))
                           in compile (p, 300, ["-o", o', "tests/basis/harness.sml"] @ List.map (fn f => "tests/basis/" ^ f) uses
                                               @ [p, "tests/basis/finish.sml"]) end)
                      (files ("tests/basis", ".sml"));
             List.app (fn d => List.app (fn p => compile (p, 300, cargs p @ ["-o", o', p])) (files ("tests/" ^ d, ".sml")))
                      ["functors", "units", "flexrec", "overloading", "compiler", "thunks", "perf"])
        | part "ir" =
            List.app (fn p =>
                        let
                          val dump = case marked ("dump", firstLine' (fromRoot p)) of
                                       SOME d => String.tokens Char.isSpace d | NONE => []
                          val input = if String.isSuffix ".mid" p then ["--read-mid", p] else ["--no-prelude", p]
                        in
                          compile (p, 300, ["--target=stack", "--lint=3"] @ dump @ ["-o", o'] @ input);
                          put ("--- stdout\n" ^ read out)
                        end)
                     (files ("tests/ir", ".mid") @ files ("tests/ir", ".sml"))
        | part "units" =
            List.app (fn p => compile ("units " ^ p, 300, cargs p @ ["--units", "--no-cache", "--emit-units", u, "-o", o', p]))
                     (List.filter (fn p => String.isSubstring "datatype" (read (fromRoot p))) (files ("tests/lang", ".sml"))
                      @ files ("tests/units", ".sml") @ files ("tests/functors", ".sml"))
        | part "boot" =
            let
              val plan = tmp ^ "/plan"
              val status = exec {cmd = ["sh", "scripts/plan-files.sh", "rune.plan"], dir = SOME root, stdin = "",
                                 stdout = plan, stderr = plan ^ ".err", timeout = 60}
              val () = if status = 0 then () else raise Fail ("gate: plan-files: " ^ firstLine (plan ^ ".err"))
              val src = String.tokens Char.isSpace (read plan)
            in
              compile ("boot lint 0", 1800, ["--target=registers", "--lint=0", "-o", o'] @ src);
              compile ("boot lint 2", 1800, ["--target=registers", "--lint=2", "-o", o'] @ src);
              compile ("boot units", 1800, ["--target=registers", "--units", "--no-cache", "--emit-units", u, "-o", o'] @ src)
            end
        | part p = raise Fail ("gate: no part " ^ p ^ "; the parts are whole, ir, units and boot")
      val () = List.app part (if null parts then ["whole", "ir", "units", "boot"] else parts)
    in
      write (outFile, String.concat (List.rev (!acc)));
      say ("gate: " ^ Int.toString (!count) ^ " compiles, " ^ Int.toString (!succeeded) ^ " exit 0, into " ^ outFile ^ "\n")
    end

  fun command args =
    case args of
      "gate" :: rbc :: outFile :: parts => SOME (fn () => main (rbc, outFile, parts))
    | ["gate"] => SOME (fn () => say "usage: bin/rune-test gate COMPILER.rbc OUT [whole|ir|units|boot]...\n")
    | _ => NONE
end
