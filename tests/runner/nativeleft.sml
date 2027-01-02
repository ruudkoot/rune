(* What of a native program runs without native code (docs/native.md, What is
   left): the functions that the back end left, by RUNE_NATIVE_STATS, and, by
   --count and --jit-stats of a run with native code, the instructions that
   were interpreted and the functions that the JIT compiled. The oracles that
   make programs of the tree native and run them (aot and levels, Oracles) ask
   for both and hold them to tests/native-left.txt, which says of each program
   that has any how many and why; so do the tests native-left/*, of the
   programs of tests/fibers and of the examples' projects (Fibers, Tools). It
   may only get shorter: more than a line says fails, and so does a line that
   says something where there is nothing. *)
structure NativeLeft =
struct
  val file = "tests/native-left.txt"
  val causes = ["moves", "frame", "suspension", "apply", "fiber", "callback", "uncaught"]
  val levels = ["O0", "O1", "O2", "O3", "U0", "U1", "U2"]

  datatype count = Most of IntInf.int
                 | Some                  (* +: any number of them, another in each run, but never none *)
                 | Unasked               (* -: the program is not run *)
  type line = {program : string, levels : string list, refused : count, interpreted : count, compiled : count, causes : string list}
  exception Bad of string
  fun nothing n = n = Most (IntInf.fromInt 0) orelse n = Unasked
  (* a line of the file, NONE for a comment; where not strict, one may have a
     cause that there is not any more *)
  fun line {strict} l : line option =
    let
      fun number w =
        if w = "+" then Some else if w = "-" then Unasked
        else if w <> "" andalso CharVector.all Char.isDigit w then Most (valOf (IntInf.fromString w)) else raise Bad ("not a number, " ^ w ^ ": " ^ l)
      val commas = String.tokens (fn c => c = #",")
    in
      case String.tokens Char.isSpace l of
        [] => NONE
      | w :: rest =>
          if String.isPrefix "#" w then NONE
          else
            case rest of
              [at, refused, interpreted, compiled, why] =>
                let
                  val line = {program = w, levels = commas at, refused = number refused, interpreted = number interpreted,
                              compiled = number compiled, causes = commas why}
                  fun foreign known = List.exists (fn c => not (List.exists (fn k => k = c) known))
                in
                  if strict andalso foreign causes (#causes line) then raise Bad ("no such cause: " ^ l)
                  else if foreign levels (#levels line) then raise Bad ("no such level: " ^ l)
                  else if List.all nothing [#refused line, #interpreted line, #compiled line] then raise Bad ("nothing is left: " ^ l)
                  else SOME line
                end
            | _ => raise Bad ("not PROGRAM LEVELS REFUSED INTERPRETED COMPILED CAUSES: " ^ l)
    end
  fun parse text : line list =
    let
      val all = List.mapPartial (line {strict = true}) (String.fields (fn c => c = #"\n") text)
      fun twice ([] : line list) = ()
        | twice (l :: rest) =
            (case List.find (fn m : line => #program m = #program l andalso List.exists (fn k => List.exists (fn j => j = k) (#levels l)) (#levels m)) rest of
               SOME _ => raise Bad ("two lines of a program at a level: " ^ #program l)
             | NONE => twice rest)
    in twice all; all end
  val list = ref (NONE : line list option)
  fun lines () =
    case !list of
      SOME ls => ls
    | NONE => let val ls = parse (Sh.read (Sh.fromRoot file)) in list := SOME ls; ls end

  (* a program as the list names it: its path below tests, without .sml *)
  fun nameOf src =
    let val path = OS.Path.base src
    in if String.isPrefix "tests/" path then String.extract (path, 6, NONE) else path end

  (* ---- asking *)
  val compiling = Sh.setEnv ("RUNE_NATIVE_STATS", "2")
  val running = ["--count", "--jit-stats"]
  (* cmd, a compile to native code, asked, with what it says in the file said *)
  fun compilingTo (cmd, said) =
    Sh.execEnv (compiling o Sh.setEnv ("RUNEVM_INTINF", "sml"))
               {cmd = cmd, dir = NONE, stdin = "", stdout = said, stderr = said, timeout = 0} = 0
  (* what of a standard error is the program's, or the compiler's, without the lines that begin by one of these words,
     which were asked for here: each goes from there to its end, for the program may have left a line of its own open *)
  fun own words text =
    let
      val lines = String.fields (fn c => c = #"\n") text
      val last = List.length lines - 1
      fun one (i, l) =
        case List.find (fn w => String.isSubstring w l) words of
          SOME w => Substring.string (#1 (Substring.position w (Substring.full l)))
        | NONE => if i = last then l else l ^ "\n"
    in String.concat (ListPair.map one (List.tabulate (last + 1, fn i => i), lines)) end
  val ownJit = own ["runevm: jit: "]
  val ownRun = own ["runevm: count: ", "runevm: jit: "]
  fun firstOwn f = case Sh.lines (own ["native: "] (Sh.read f)) of l :: _ => l | [] => ""

  (* ---- what was said *)
  (* the numbers that the lines of a form give, each place with its sum over them (a program that forks has a line for each
     process), and NONE where there is no such line: "#" in a form is a number, and what follows the form in a line is left *)
  fun numbers (form, text) =
    let
      fun matches ([], _, found) = SOME (List.rev found)
        | matches ("#" :: fs, w :: ws, found) = (case IntInf.fromString w of SOME n => matches (fs, ws, n :: found) | NONE => NONE)
        | matches (f :: fs, w :: ws, found) = if f = w then matches (fs, ws, found) else NONE
        | matches (_, [], _) = NONE
      val words = String.tokens (fn c => Char.isSpace c orelse c = #",")
    in
      case List.mapPartial (fn l => matches (words form, words l, [])) (Sh.lines text) of
        [] => NONE
      | first :: rest => SOME (List.foldl (ListPair.map IntInf.+) first rest)
    end
  (* the functions left, of the compiler's word *)
  fun refused compile = case numbers ("native: # of # functions", compile) of SOME [made, all] => SOME (all - made) | _ => NONE
  fun why compile = List.mapPartial (fn l => if String.isPrefix "native: not " l then SOME (String.extract (l, 12, NONE)) else NONE) (Sh.lines compile)
  (* the cause that one of those is, ? where it is none of the list's *)
  fun cause said =
    if String.isSubstring ": out of registers" said then "moves"
    else if String.isSubstring ": a frame of more than" said then "frame"
    else if String.isSubstring ": thunk_" said then "suspension"
    else "?"
  (* the three numbers, NONE where nobody asked or nothing was said: a run
     that ends in a fatal error says nothing of what it counted *)
  fun numbersOf {compile, run} =
    let
      val interpreted = case numbers ("runevm: count: # instructions", getOpt (run, "")) of SOME [n] => SOME n | _ => NONE
      (* no line where the JIT was never to be asked *)
      val compiled = case (interpreted, numbers ("runevm: jit: # of # functions compiled", getOpt (run, ""))) of
                       (SOME _, SOME (n :: _)) => SOME n
                     | (SOME _, _) => SOME (IntInf.fromInt 0)
                     | (NONE, _) => NONE
    in {refused = refused compile, interpreted = interpreted, compiled = compiled} end

  (* What is wrong with a program at a level: compile, what rune said, and
     run, what the native run said, where there was one: of a level that is
     not run only the functions are judged. stale is whether the line is to
     have no more than there is: not where the run is another VM's than
     bin/runevm, which may be built without the libffi that a callback
     needs. *)
  fun wrong {program, level, compile, run, stale} =
    let
      val line = List.find (fn l : line => #program l = program andalso List.exists (fn k => k = level) (#levels l)) (lines ())
      fun listed f = case line of SOME l => f l | NONE => Most (IntInf.fromInt 0)
      fun gone (what, said) = if stale then SOME ("no " ^ what ^ ", and " ^ file ^ " has " ^ said ^ ": its line is to go, or to say so") else NONE
      fun judge (_, _, NONE) = NONE
        | judge (what, Most m, SOME n) =
            if n > m then SOME (IntInf.toString n ^ " " ^ what ^ ", and " ^ file ^ " has " ^ IntInf.toString m)
            else if n = 0 andalso m > 0 then gone (what, IntInf.toString m)
            else NONE
        | judge (what, Some, SOME n) = if n = 0 then gone (what, "+") else NONE
        | judge (what, Unasked, SOME n) = if n = 0 then NONE else SOME (IntInf.toString n ^ " " ^ what ^ ", and " ^ file ^ " does not say how many it may have")
      val {refused = left, interpreted, compiled} = numbersOf {compile = compile, run = run}
    in
      if not (isSome left) then SOME "rune --native does not say how many functions it made"
      else
        case List.mapPartial judge [("functions have no native code", listed #refused, left),
                                    ("instructions are interpreted in a native run", listed #interpreted, interpreted),
                                    ("functions are compiled by the JIT in a native run", listed #compiled, compiled)] of
          [] => NONE
        | bad => SOME (String.concatWith "; " (bad @ (case listed #refused of Most m => if valOf left > m then why compile else [] | _ => [])))
    end
    handle Bad why => SOME (file ^ ": " ^ why)
end
