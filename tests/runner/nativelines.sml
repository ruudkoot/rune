(* The command `native-left` of bin/rune-test: tests/native-left.txt as it
   would have to be (docs/native.md, What is left). Each program of the list
   is made native again at each level that it has a line of, in the way of the
   test that holds it to the list, and run: what has nothing left loses its
   line, and the others get the numbers that they have. A program that the
   list does not have is not looked at: the tests hold it to nothing. *)
structure NativeLines =
struct
  open Sh
  structure N = NativeLeft

  (* The program made native as its test makes it, what the compiler said in
     the file cerr of f, and run, where the test runs it: what the run said. *)
  fun made (program, level, f) =
    let
      val out = ["-o", f "prog.rbc"]
      fun compile cmd =
        N.compilingTo (cmd, f "cerr") orelse raise Fail (program ^ " at " ^ level ^ ": does not compile: " ^ N.firstOwn (f "cerr"))
      val src = "tests/" ^ program ^ ".sml"
      fun run (options, args, stdin) =
        (ignore (Oracles.exec {cmd = [fromRoot "bin/runevm", "--native"] @ options @ N.running @ [f "prog.rbc"] @ args, dir = SOME (f ""),
                               stdin = stdin, stdout = f "out", stderr = f "err", timeout = 600});
         SOME (read (f "err")))
    in
      if String.isPrefix "examples/" program then
        (compile (Tools.leftCommand (valOf (ExampleProjects.find (program ^ ".build"))) @ out); NONE)
      else if String.isPrefix "fibers/" program andalso not (Oracles.ofFibers src) then
        let val k = basename src
        in compile (Fibers.leftCommand k @ out); run (Fibers.leftTurns k, [], "") end
      else
        let val b = Oracles.base src
        in
          compile (["bin/rune", "--native"] @ Oracles.levelFlags level @ Oracles.sib (b, ".cargs") @ [src] @ out);
          run (Oracles.sib (b, ".vmargs"), Oracles.sib (b, ".args"), Oracles.stdinOf b)
        end
    end

  (* What a line has to say for what it said: a number that is another in each
     run stays +, and one that nobody asks for -. *)
  fun number (_, SOME n) N.Some = if n = 0 then N.Most n else N.Some
    | number (_, SOME n) _ = N.Most n
    | number (_, NONE) _ = N.Unasked

  (* The causes: those of the functions that the compiler left by its own
     word (NativeLeft.cause); the others stay while something is interpreted or
     compiled, since nothing says of an instruction why it was. ? is a cause
     that somebody has to find. *)
  fun causes (line : N.line, compile, ran) =
    let
      val own = ["suspension"]
      fun isOwn c = List.exists (fn d => d = c) own
      val said = List.map N.cause (N.why compile)
      val others = if ran then List.filter (fn c => not (isOwn c) andalso List.exists (fn d => d = c) N.causes) (#causes line) else []
      val all = List.filter (fn c => List.exists (fn d => d = c) said) own @ (if List.exists (fn c => c = "?") said then ["?"] else []) @ others
    in if null all then ["?"] else all end

  fun shown N.Some = "+"
    | shown N.Unasked = "-"
    | shown (N.Most n) = IntInf.toString n
  fun written ({program, levels, refused, interpreted, compiled, causes} : N.line) =
    String.concatWith "\t" [program, String.concatWith "," levels, shown refused, shown interpreted, shown compiled, String.concatWith "," causes]

  (* the lines of a program for its lines: one for each level, and then one for
     the levels that say the same *)
  fun measured (old : N.line list) : N.line list =
    let
      val program = #program (hd old)
      val dir = run ^ "/native-lines"
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      fun at (line : N.line) level : N.line option =
        let
          val said = made (program, level, f)
          val compile = read (f "cerr")
          val {refused, interpreted, compiled} = N.numbersOf {compile = compile, run = said}
          val () = if isSome refused then () else raise Fail (program ^ " at " ^ level ^ ": rune --native does not say how many functions it made")
          val () = if isSome said andalso not (isSome interpreted)
                   then raise Fail (program ^ " at " ^ level ^ ": the run does not say what it interpreted: " ^ firstLine (f "err")) else ()
          val r = number ("", refused) (#refused line) and i = number ("", interpreted) (#interpreted line)
          val c = number ("", compiled) (#compiled line)
          val ran = not (N.nothing i andalso N.nothing c)
          fun more (N.Most a, N.Most b) = a > b
            | more (N.Some, N.Most _) = true
            | more _ = false
          val () = if more (r, #refused line) orelse more (i, #interpreted line) orelse more (c, #compiled line)
                   then TextIO.output (TextIO.stdErr, "native-left: " ^ program ^ " at " ^ level ^ " has more than its line says\n") else ()
        in
          if N.nothing r andalso not ran then NONE
          else SOME {program = program, levels = [level], refused = r, interpreted = i, compiled = c, causes = causes (line, compile, ran)}
        end
      fun join (line : N.line, acc : N.line list) =
        case List.partition (fn m : N.line => (#refused m, #interpreted m, #compiled m, #causes m)
                                              = (#refused line, #interpreted line, #compiled line, #causes line)) acc of
          ([m], rest) => List.map (fn l : N.line => if #levels l = #levels m
                                                    then {program = program, levels = #levels m @ #levels line, refused = #refused m,
                                                          interpreted = #interpreted m, compiled = #compiled m, causes = #causes m} else l) acc
        | _ => acc @ [line]
    in
      List.foldl join [] (List.concat (List.map (fn l => List.mapPartial (at l) (#levels l)) old))
    end

  (* text, which is a list's, with the lines of each program that begins by
     one of prefixes, or of all where there is none, as they would have to be *)
  fun relisted (prefixes, text) =
    let
      fun wanted p = null prefixes orelse List.exists (fn q => String.isPrefix q p) prefixes
      fun go ([], _) = []
        | go (l :: rest, seen) =
            case N.line {strict = false} l of
              NONE => l :: go (rest, seen)
            | SOME line =>
                let val p = #program line
                in
                  if not (wanted p) then l :: go (rest, seen)
                  else if List.exists (fn q => q = p) seen then go (rest, seen)
                  else
                    let val old = List.filter (fn m : N.line => #program m = p) (List.mapPartial (N.line {strict = false}) (l :: rest))
                    in List.map written (measured old) @ go (rest, p :: seen) end
                end
    in String.concatWith "\n" (go (String.fields (fn c => c = #"\n") text, [])) end
  fun list prefixes = relisted (prefixes, read (fromRoot N.file))

  (* A list whose lines say too much: one of a program that has nothing left,
     which goes, at two levels; one that is not asked for, which stays with a
     cause that there is not, as the comment does; and, while the list has a
     program of tests/lang, tests/perf or tests/aot, its lines with more in
     each number that is not nought, which come down again, to no more than
     the list says and to nought nowhere. *)
  fun check () =
    let
      val known = List.filter (fn l : N.line => List.exists (fn d => String.isPrefix d (#program l)) ["lang/", "perf/", "aot/"]) (N.lines ())
      val real = case known of [] => [] | l :: _ => List.filter (fn m : N.line => #program m = #program l) known
      fun more (N.Most n) = if n = 0 then N.Most n else N.Most (n + 7)
        | more n = n
      fun high ({program, levels, refused, interpreted, compiled, causes} : N.line) =
        {program = program, levels = levels, refused = more refused, interpreted = more interpreted, compiled = more compiled, causes = causes} : N.line
      val other = "# a comment\nfibers/other\tO1\t0\t5\t0\tgone\n"
      val text = relisted ("aot/int-add-constants" :: List.map #program real,
                           "aot/int-add-constants\tO0,U1\t1\t12\t0\tmoves\n" ^ other
                           ^ String.concat (List.map (fn l => written (high l) ^ "\n") real))
      val got = if String.isPrefix other text then N.parse (String.extract (text, size other, NONE)) else raise Fail ("not what stays: " ^ text)
      fun at (k, lines) = List.find (fn l : N.line => List.exists (fn j => j = k) (#levels l)) lines
      fun lower (N.Most n, N.Most m) = n <= m andalso (n = 0) = (m = 0)
        | lower (n, m) = n = m
      fun right (a : N.line, b : N.line) =
        lower (#refused a, #refused b) andalso lower (#interpreted a, #interpreted b) andalso lower (#compiled a, #compiled b)
      val bad = List.filter (fn k => case (at (k, got), at (k, real)) of (SOME a, SOME b) => not (right (a, b)) | (NONE, NONE) => false | _ => true) N.levels
    in
      if null bad then () else say ("FAIL native-left: at " ^ String.concatWith " " bad ^ " it says\n" ^ text)
    end
    handle Fail why => say ("FAIL native-left: " ^ why ^ "\n")
         | N.Bad why => say ("FAIL native-left: what it says is no list: " ^ why ^ "\n")

  fun command ("native-left" :: args) =
        SOME (fn () =>
                let
                  val (options, prefixes) = List.partition (String.isPrefix "-") args
                in
                  case options of
                    [] => say (list prefixes)
                  | ["--write"] => let val text = list prefixes in write (fromRoot N.file, text) end
                  | _ => (TextIO.output (TextIO.stdErr, "usage: rune-test native-left [--write] [PROGRAM...]\n");
                          OS.Process.exit OS.Process.failure)
                end
                handle Fail why => (TextIO.output (TextIO.stdErr, "native-left: " ^ why ^ "\n"); OS.Process.exit OS.Process.failure)
                     | N.Bad why => (TextIO.output (TextIO.stdErr, "native-left: " ^ N.file ^ ": " ^ why ^ "\n"); OS.Process.exit OS.Process.failure))
    | command ["native-left-check"] = SOME check
    | command _ = NONE

  val tree =
    Fibers.tagged ["check", "test-register-native", "component:native", "component:build"]
      (Test.requires ["native-host"] (Test.describe "native-left" [Oracles.job ("@command", ["native-left-check"], [], 1, 1000, 900)]))
end
