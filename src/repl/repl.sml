(* The REPL (docs/repl.md; the incremental roadmap's M4 and D12): it reads
   top-level declarations, compiles each with the resident compiler
   (ReplSession), runs it and echoes what it declared, as the Definition's
   Chapter 8 has it:

   * a declaration that does not elaborate is reported, and the session is
     as it was before it;
   * one whose running raises an exception that nothing handles is
     reported too: what it did is done, and it binds nothing;
   * one that completes extends the session, `exp ;` binding `it`.

   A declaration is a unit of its own (docs/units.md), linked into the
   running program by Runtime.link. `use` (Compiler.use) does the same for
   the declarations of a file, and may be called from one of them.

   The user's interrupt is SML90.Interrupt (Runtime.catchInterrupt; D11).
   The REPL's own work -- parsing, compiling, echoing -- runs with the mask
   on, so that an interrupt waits for what the user asked to run, and a
   declaration's running and the wait for a line with it off: an
   interrupt ends the declaration, which is reported and binds nothing, or
   what has been typed of one.

   What of the REPL's work is not the running is done with the session taken
   (ReplSession.alone), so that several fibers may use files at once, each
   declaration compiled whole (docs/repl.md, Several fibers). *)
structure ReplLoop =
struct
  fun err s =
    (TextIO.flushOut TextIO.stdOut; RuneReplFront.freshLine (); TextIO.output (TextIO.stdErr, s); TextIO.flushOut TextIO.stdErr)

  (* What each fiber has of its own: how many of its uses of a file are under
     way, one inside another, and how many runs of declarations, more than one
     inside a declaration's that uses a file; the frames the last exception
     that left the code the REPL ran for it went through, innermost first
     (:bt); and whether a pause was made for it that its text's end is to
     withdraw (pauseHook) *)
  type own = {uses : int ref, runs : int ref, trace : Runtime.frame list ref, pausing : bool ref}
  val ownKey : own Fiber.key = Fiber.key ()
  fun own () : own =
    case Fiber.getLocal ownKey of
      SOME o' => o'
    | NONE =>
        let val o' = {uses = ref 0, runs = ref 0, trace = ref [], pausing = ref false}
        in Fiber.setLocal (ownKey, o'); o' end

  (* an error at a place, as the diagnostics show it (Diagnostic, with the
     excerpt where stderr is a terminal); only kept where Error is silent
     (the engine) *)
  fun report (sp : Source.span, msg : string) =
    if !Error.silent then (Error.errors := !Error.errors + 1; Error.note ("error", sp, msg))
    else err (!Error.show ("error", sp, msg) ^ "\n")

  (* what an entry's declarations declared that is not a value, and an
     exception nothing handled: printed, or taken by the engine *)
  val declaredHook : (string list -> unit) ref = ref (fn _ => ())
  val uncaughtHook : (exn -> unit) option ref = ref NONE

  (* An exception that nothing handled, as the REPL says so *)
  fun uncaught e =
    case !uncaughtHook of SOME h => h e | NONE =>
    case e of
      SML90.Interrupt => err (RuneReplFront.paint "repl.interrupt" "Interrupt" ^ "\n")
    | IO.Io {name, function, cause} =>
        (* what failed, on what and why, as Poly/ML shows the fields *)
        err (RuneReplFront.paint "repl.exception" "uncaught exception" ^ " Io: " ^ function ^ " " ^ name ^ ": "
             ^ (case cause of OS.SysErr (m, _) => m | c => General.exnMessage c) ^ "\n")
    | _ => err (RuneReplFront.paint "repl.exception" "uncaught exception" ^ " " ^ General.exnMessage e ^ "\n")

  (* where an uncaught exception was raised, on a terminal: the innermost
     frame of the trace, :bt the rest *)
  fun whereRaised (e : exn) =
    if not (!RuneReplFront.editing) then ()
    else
      let val trace = !(#trace (own ()))
      in
        case List.find (fn {file, ...} : Runtime.frame => file <> "") trace of
          SOME {function, file, line, column} =>
            err (RuneReplFront.paint "repl.ui" ((case e of SML90.Interrupt => "  interrupted in " | _ => "  raised in ")
                                            ^ function ^ " at "
                                            ^ ReplSession.alone (fn () => Source.shownPlace (file, line, column))
                                            ^ (if List.length trace > 1 then " (:bt for the rest)" else ""))
                 ^ "\n")
        | NONE => ()
      end

  (* f () with the interrupt's mask on, and as it was after, which raises
     an interrupt that waited where the mask was off *)
  val masked : (unit -> 'a) -> 'a = RuneReplFront.masked

  (* f () with the mask off, where it is on, and on again after: an
     interrupt that waited is raised as it goes *)
  val unmasked : (unit -> 'a) -> 'a = RuneReplFront.unmasked


  (* the entries of the session, the newest first, and whether each went
     well (:history, :save); the file used last (:edit); the commands and
     :reload, which ReplCommands puts here (src/main/repl-main.sml) *)
  val entries : (string * bool) list ref = ref []
  val lastUsed : string option ref = ref NONE
  val commandHook : (string -> bool) ref = ref (fn _ => (err "rune-repl: no commands\n"; false))
  (* the engine's loop (ReplProtocol.start), put here at start too *)
  val engineHook : (string -> unit) ref = ref (fn _ => err "rune-repl: no engine\n")
  val reloadHook : (string -> unit) ref = ref (fn _ => err "rune-repl: no :reload\n")

  (* :time: what an entry took, compiling apart from running *)
  val timing = ref false
  val compiling = ref Time.zeroTime
  val running = ref Time.zeroTime
  fun timed (r : Time.time ref) (f : unit -> 'a) : 'a =
    let val t0 = Time.now ()
    in (f () before r := Time.+ (!r, Time.- (Time.now (), t0)))
       handle e => (r := Time.+ (!r, Time.- (Time.now (), t0)); raise e)
    end

  (* run (), the code the REPL compiled, inside a handler of the REPL's own
     whose raises record the frames they leave (RuneRuntime.raiseTraced): what
     escapes run is traced, and what run handles itself costs nothing more *)
  fun runUser (run : unit -> unit) : unit =
    let val trace = #trace (own ())
    in trace := []; RuneRuntime.raiseTraced (run, fn frames => trace := frames) end

  (* where Ctrl-C pauses the program (ReplDebug.pauseAhead): `!pauseHook
     true` makes the interrupt that waited for a run, while the REPL
     compiled it, a pause at the first line of the user's code that runs
     from there, true where it did; `!pauseHook false`, at the end of an
     entry, withdraws one that no line of it made *)
  val pauseHook : (bool -> bool) ref = ref (fn _ => false)

  (* runUser run with the mask off, and on again after: an interrupt that
     waited for it is the run's, raised as the mask goes, or a pause at its
     first line where Ctrl-C pauses the program (pauseHook) *)
  fun runUnmasked (run : unit -> unit) : unit =
    let
      val {runs, pausing, ...} = own ()
      val () = ignore (Runtime.maskInterrupt false)
               handle SML90.Interrupt => if !pauseHook true then pausing := true else raise SML90.Interrupt
      fun after () = (ignore (Runtime.maskInterrupt true); runs := !runs - 1)
    in
      runs := !runs + 1;
      (runUser run before after ()) handle e => (after (); raise e)
    end
    handle e => (ignore (Runtime.maskInterrupt true); raise e)

  (* What a text is to the parser: declarations, more to read, or an error *)
  datatype parsed = Decs of Ast.dec list * Fixity.env | More | Wrong of Source.span * string

  (* The declarations of a text, if it ends with a `;` that ends one, and
     the name of its source (ReplSession.source), which is gone where there
     is more to read; the text is path's from its line `line` on, read in
     mode. With the session taken (ReplSession.alone), as all that follows on
     a parse: the fixity it leaves, the report of what is wrong. *)
  fun parseAt (mode : Source.mode, path : string, text : string, line : int) : parsed * string =
    let
      val file = ReplSession.source (mode, path, text, line)
      val parsed = parseSource file
    in
      case parsed of More => ReplSession.sourceGone (#name file) | _ => Source.registerPath file;
      (parsed, #name file)
    end
  and parseSource (file : Source.file) : parsed =
      (let
         val toks = Lexer.tokenize file
         val n = Vector.length toks
         val eof = #2 (Vector.sub (toks, n - 1))
         val ends = n >= 2 andalso #1 (Vector.sub (toks, n - 2)) = Token.SEMI
       in
         if n <= 1 then More
         else
           (let val (decs, fx) = Parser.parseTokensWith (toks, !ReplSession.fixity)
            in if ends then Decs (decs, fx) else More end)
           handle Error.CompileError (sp, msg) => if sp = eof then More else Wrong (sp, msg)
       end)
      handle Error.CompileError (sp, msg) =>
        (* a comment, or a string's gap, the text has not finished yet; a
           string that a line ends in cannot be finished, and is reported at
           once (D12) *)
        if String.isSubstring "unterminated" msg andalso not (String.isSubstring "string literal" msg) then More
        else Wrong (sp, msg)
  (* What a text that is typed is, asked before it is entered: read as what
     is typed is, UTF-8 under --unicode (ReplSession.typedMode) *)
  fun parse (text : string) : parsed =
    ReplSession.alone (fn () => ReplQuery.withSource text parseSource)

  (* the same, to be run: the session has the fixity that the declarations
     leave, and what is wrong is reported *)
  fun entered (parsed : parsed, source : string) : parsed * string =
    (case parsed of
       Decs (_, fx) => ReplSession.fixity := fx
     | Wrong e => report e
     | More => ();
     (parsed, source))

  (* run (decs, name, text, cached, stopping): each declaration of the text
     whose source is name (parseAt) compiled and run in turn; false at the first that fails,
     where stopping says so. cached is SOME (stem, n, names) where the text
     is a file's, or a part of one (compileReader): stem names the text, n
     is the place of the first declaration in it and names what parsing it
     looked up; its units are then the text's, through the cache
     (ReplSession.compile). Masked but for the running, which may be inside
     another declaration's (a nested use). A pause asked for while the
     declarations compiled waits for a line of the user's until the text's
     end, where it is not inside another declaration's run (pauseHook). *)
  fun run (decs : Ast.dec list, name : string, text : string, cached : (string * int * string list) option,
           stopping : bool) : bool =
    let
      val {runs, pausing, ...} = own ()
      fun groups () = runGroups (topdecs decs, name, text, cached, stopping)
      fun ended () = if !pausing andalso !runs = 0 then (pausing := false; ignore (!pauseHook false)) else ()
    in
      (groups () before ended ()) handle e => (ended (); raise e)
    end

  (* The declarations as units: a top-level declaration each -- those to a
     `;` or the end -- where flexible records, overloading or the free type
     variables are settled there, as Poly/ML compiles and runs a topdec at
     once (--flex-records, --overloading, --free-tyvars; docs/repl.md);
     else each declaration. Under --free-tyvars=later and later-monotype
     the end of the input is the end of what is elaborated together: a
     variable is not kept open for the inputs after it, which would need
     its binding by a later input undone where that input fails, and a
     unit's basis that holds a variable *)
  and topdecs (decs : Ast.dec list) : Ast.dec list list =
    case (!Elaborate.flexRecords, !Elaborate.overloading, !Elaborate.freeTyvars) of
      (Elaborate.FlexTopdec, _, _) => groupTopdecs decs
    | (Elaborate.FlexTopdecMono, _, _) => groupTopdecs decs
    | (_, Elaborate.OverTopdec, _) => groupTopdecs decs
    | (_, _, Elaborate.FreeDummy) => List.map (fn d => [d]) decs
    | _ => groupTopdecs decs
  and groupTopdecs decs =
    let
      fun go ([], [], acc) = List.rev acc
        | go ([], cur, acc) = List.rev (List.rev cur :: acc)
        | go (d :: rest, cur, acc) =
            if Parser.endsTopdec (Ast.spanOfDec d) then go (rest, [], List.rev (d :: cur) :: acc)
            else go (rest, d :: cur, acc)
    in go (decs, [], []) end

  (* whether a declaration bound more than the `it` of an expression *)
  and bindsNames (delta : Env.env) : bool =
    not (StringMap.isEmpty (Env.tys delta) andalso StringMap.isEmpty (Env.strs delta)
         andalso List.all (fn (n, _) => n = "it") (ReplSession.bound delta))

  and runGroups (groups : Ast.dec list list, name : string, text : string,
                 cached : (string * int * string list) option, stopping : bool) : bool =
    case groups of
      [] => true
    | d :: rest =>
        let
          fun compiled () =
            ((* what was written before reaches the file before what the
                compile reports *)
             TextIO.flushOut TextIO.stdOut;
             (* what the lexer has to say of the text, with the first *)
             Lexer.report name;
             (* an error is the declaration's, or the compiler's own *)
             SOME (timed compiling (fn () => ReplSession.compile (d, name, text, cached)), !ReplSession.restarts)
             handle Error.CompileError (sp, msg) => (report (sp, msg); NONE)
                  | ReplSession.Reported => NONE
                  | Error.Bug msg => (err ("rune-repl: " ^ msg ^ "\n"); NONE)
                  | Fail msg => (err ("rune-repl: " ^ msg ^ "\n"); NONE))
          (* what the declaration bound made the session's, once it has run *)
          fun bound {run = _, delta, declared, bind} =
            (ReplSession.env := Env.plus (!ReplSession.env, delta);
             bind ();
             (* where its names were bound, for :info and :edit *)
             (case d of
                first :: _ =>
                  let val sp = Ast.spanOfDec first
                  in ReplSession.noteDefined (delta, Source.pathOf (#file sp),
                                              case Source.findFile (#file sp) of
                                                SOME f => #1 (Source.lineCol (f, #start sp))
                                              | NONE => 0)
                  end
              | [] => ());
             (* what is not a value, in feedback normal and verbose *)
             if !RuneCompiler.printDepth > 0 andalso not (!ReplSession.quiet)
                andalso (!RuneCompiler.feedback = "normal" orelse !RuneCompiler.feedback = "verbose")
             then (case !uncaughtHook of
                     SOME _ => !declaredHook declared
                   | NONE => (RuneReplFront.freshLine ();
                              List.app (fn s => print (ReplHighlight.paint (!ReplSession.env, s, ReplHighlight.code) ^ "\n"))
                                       declared))
             else ())
          fun one () =
            case ReplSession.alone compiled of
              NONE => false
            | SOME (made as {run, delta, ...}, restarts) =>
                (* run, with the session free: what it raises is the
                   program's, and use passes it on *)
                ((RuneReplFront.running (); timed running (fn () => runUnmasked run); RuneReplFront.freshLine ();
                  ReplSession.alone (fn () =>
                    if restarts = !ReplSession.restarts then bound made
                    else if bindsNames delta then
                      raise Fail "the session went back to its start or mark while this declaration ran, and has none of its names"
                    else ());
                  true)
                 handle e => if stopping then raise e else (uncaught e; whereRaised e; false))
          val ok = masked one
        in
          if ok orelse not stopping
          then runGroups (rest, name, text, Option.map (fn (s, n, ns) => (s, n + 1, ns)) cached, stopping) andalso ok
          else false
        end

  (* Compiler.use: the declarations of a file, the first that does not
     compile ending it, the exception of one that raises going on *)
  (* ---- the files of the session (docs/plans/repl.md, D19 and M9) ----
     Each file used from the top -- at the prompt, by a command, the init
     file, the command line, a fiber that was not using one itself; not by
     another file, which its user uses again -- in the order they were last
     used, with its text and its time then. *)
  type used = {file : string, text : string, time : Time.time}
  val usedFiles : used list ref = ref []

  fun modTime (file : string) : Time.time = OS.FileSys.modTime file handle OS.SysErr _ => Time.zeroTime

  (* while files are used again by :reload, each keeps its place *)
  val reloading = ref false

  fun noteUsed (file : string, text : string) : unit =
    let val u = {file = file, text = text, time = modTime file}
    in
      if !reloading andalso List.exists (fn {file = f, ...} : used => f = file) (!usedFiles)
      then usedFiles := List.map (fn v => if #file v = file then u else v) (!usedFiles)
      else usedFiles := List.filter (fn {file = f, ...} : used => f <> file) (!usedFiles) @ [u]
    end

  fun use (file : string) : unit =
    let
      val () = lastUsed := SOME file
      (* a file that cannot be read raises IO.Io, as Poly/ML's use does *)
      val text = #text (Source.readFile (!ReplSession.mode, file))
      val {uses, ...} = own ()
      (* parsed, what the parse looked up recorded: each declaration's
         usages have it (ReplSession.compile) *)
      fun parsed () =
        (if !uses = 0 then noteUsed (file, text) else ();
         Usage.record (fn () => entered (parseAt (!ReplSession.mode, file, text ^ "\n;", 1))))
      val ((first, source), names) = ReplSession.alone parsed
      (* compiled, the file's lines are what the session keeps of it *)
      fun done () = (uses := !uses - 1; ReplSession.alone (fn () => ReplSession.sourceDone source))
      val () = uses := !uses + 1
    in
      (case first of
         Decs (decs, _) =>
           if run (decs, source, text ^ "\n;", SOME (ReplSession.stem file, 0, names), true) then ()
           else raise Fail ("use: " ^ file ^ " has errors")
       | More => raise Fail ("use: " ^ file ^ " ends in the middle of a declaration")
       | Wrong _ => raise Fail ("use: " ^ file ^ " has errors"))
      handle e => (done (); raise e);
      done ()
    end

  (* Compiler.compileIn mode {read, file, line}, and Compiler.compile, which
     is it in the mode "ascii": the characters read up to a `;` that ends a
     declaration at the top level, or to the end of read, parsed as the
     text of file from line on, read in the mode named (Source.modeNamed);
     the function that runs its declarations as use does, raising Fail
     where one does not compile. A syntax error is reported, and raises
     Fail, at once.

     A part of a file that is there goes through the cache as use's
     declarations do, its units named by the file and the line it begins
     at, and keyed by its text (ReplSession.compile). Once its declarations
     are compiled, the session keeps the file's lines and not the text. *)
  fun compileReader (mode : string) {read : unit -> char option, file : string, line : int} : unit -> unit =
    let
      val mode = case Source.modeNamed mode of
                   SOME m => m
                 | NONE => raise Fail ("Compiler.compileIn: the mode is ascii, unicode, unicode=utf8 or unicode=latin1, not "
                                       ^ mode)
      fun failed () = raise Fail ("Static errors in " ^ file)
      fun static msg = (err (msg ^ "\n"); failed ())
      val isFile = (OS.FileSys.access (file, [OS.FileSys.A_READ]) andalso not (OS.FileSys.isDir file))
                   handle OS.SysErr _ => false
      (* the declarations may be run again, and are then compiled again:
         where each topdec ends is kept with them *)
      fun run' (decs, text, names, source) =
        let
          val endings = Parser.endings source
          fun kept () = ReplSession.alone (fn () => ReplSession.sourceDone source)
        in
          fn () =>
            let
              val cached = if isFile then SOME (ReplSession.stem file ^ ":" ^ Int.toString line, 0, names) else NONE
              val () = ReplSession.alone (fn () => Parser.setEndings (source, endings))
              val ok = run (decs, source, text, cached, true) handle e => (kept (); raise e)
            in kept (); if ok then () else failed () end
        end
      (* with the session taken, and free again while read is asked for more *)
      fun parsed text = ReplSession.alone (fn () => Usage.record (fn () => entered (parseAt (mode, file, text, line))))
      (* what read gives is the file's bytes: a Latin-1 file's made UTF-8,
         as Source.readFile makes them *)
      fun textOf acc =
        let val t = String.implode (List.rev acc)
        in if mode = Source.Unicode Source.Latin1 then Source.latin1ToUtf8 t else t end
      (* where a `;` may end a declaration at the top level (ReplScan): only
         there is the text parsed, since a structure has a `;` after most of
         its declarations, and parsing the text at each of them made reading
         one quadratic. Where the scanner is wrong the parse decides. *)
      val scan = ReplScan.new ()
      fun gather (acc : char list) =
        case read () of
          NONE =>
            let val text = textOf acc
            in
              if CharVector.all Char.isSpace text then (fn () => ())
              else
                case parsed (text ^ "\n;") of
                  ((Decs (decs, _), source), names) => run' (decs, text ^ "\n;", names, source)
                | ((More, _), _) => static (file ^ ": the text ends in the middle of a declaration")
                | ((Wrong _, _), _) => failed ()
            end
        | SOME #";" =>
            let
              val () = ReplScan.char (scan, #";")
              val acc = #";" :: acc
            in
              if not (ReplScan.complete scan) then gather acc
              else
                let val text = textOf acc
                in
                  case parsed text of
                    ((Decs (decs, _), source), names) => run' (decs, text, names, source)
                  | ((More, _), _) => gather acc
                  | ((Wrong _, _), _) => failed ()
                end
            end
        | SOME c => (ReplScan.char (scan, c); gather (c :: acc))
    in gather [] end

  (* true where the text was taken -- run, or reported wrong -- and the next
     prompt is the first; whether what it ran all went well beside *)
  (* ---- :reload, :reload! and :mark (D19) ---- *)

  (* what the REPL says, or the engine takes *)
  val sayHook : (string -> unit) option ref = ref NONE
  fun say (s : string) =
    case !sayHook of
      SOME h => h s
    | NONE => (RuneReplFront.freshLine (); TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)
  fun ui (s : string) = say (RuneReplFront.paint "repl.ui" s ^ "\n")

  fun hasChanged ({file, text, ...} : used) = (#text (Source.readFile (!ReplSession.mode, file)) <> text) handle IO.Io _ => true

  (* the names a text names: its identifiers, and the first part of each
     long one; NONE where it does not lex *)
  fun namesIn (text : string) : string list option = ReplSession.alone (fn () =>
    SOME (Vector.foldr (fn ((Token.ID n, _), acc) => n :: acc
                         | ((Token.LONGID (p :: _, _), _), acc) => p :: acc
                         | ((Token.LONGID ([], n), _), acc) => n :: acc
                         | (_, acc) => acc)
                       [] (Lexer.tokenize (Source.fromStringIn (!ReplSession.mode, "<reload>", text))))
    handle Error.CompileError _ => NONE)

  (* the session's names a file bound at the top *)
  fun boundBy (file : string) : string list =
    StringMap.foldli (fn (k, (f, _), acc) => if f = file then String.extract (k, 2, NONE) :: acc else acc)
                     [] (!ReplSession.defined)

  (* The files to use again: from the first that changed, each that changed
     and each that names what a file used again before it binds, which its
     code holds the old of (the dependency rule of incremental M8, by names) *)
  fun toReload (files : used list) : used list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (u :: rest, names, acc) =
            let
              val again = hasChanged u
                          orelse (case namesIn (#text u) of
                                    SOME ns => List.exists (fn n => List.exists (fn m => m = n) names) ns
                                  | NONE => true)
            in if again then go (rest, boundBy (#file u) @ names, u :: acc) else go (rest, names, acc) end
      fun from [] = []
        | from (u :: rest) = if hasChanged u then go (u :: rest, [], []) else from rest
    in from files end

  (* the values made at the prompt whose types a reload replaced: ghosts,
     which print ?.t and match no value of the new type *)
  fun ghosts () : string list =
    StringMap.foldri
      (fn (k, (f, _), acc) =>
         if String.isPrefix "v " k andalso String.isPrefix "stdIn" f then
           let val n = String.extract (k, 2, NONE)
           in
             case StringMap.find (Env.vals (!ReplSession.env), n) of
               SOME (Env.Val {scheme, ...}) =>
                 let val t = ReplShow.typeIn (!ReplSession.env) scheme
                 in if String.isSubstring "?." t then (n ^ " : " ^ t) :: acc else acc end
             | _ => acc
           end
         else acc)
      [] (!ReplSession.defined)

  fun sorted (names : string list) : string list = ListSort.sort String.compare names

  (* :reload: the files to use again, used again in their places, through
     the cache, so that a declaration that did not change is linked and not
     compiled; what they shadow said before, and the ghosts after *)
  (* the times of the files used whose text is the same taken again: a file
     whose time changed and whose text did not is not a change, at the next
     prompt either (:set watch on) *)
  fun retime () : unit = ReplSession.alone (fn () =>
    usedFiles := List.map (fn u as {file, text, ...} : used =>
                             if hasChanged u then u else {file = file, text = text, time = modTime file})
                          (!usedFiles))

  fun reload () : unit =
    case toReload (!usedFiles) of
      [] => (retime (); ui "nothing used has changed")
    | again =>
        let val shadowed = sorted (List.concat (List.map (fn {file, ...} => boundBy file) again))
        in
          ui ("using again " ^ String.concatWith ", " (List.map #file again)
              ^ (if List.null shadowed then "" else "; shadowing " ^ String.concatWith " " shadowed));
          reloading := true;
          List.app (fn {file, ...} => use file handle e => uncaught e) again;
          reloading := false;
          retime ();
          case ghosts () of
            [] => ()
          | gs => (ui "made at the prompt, of a type the reload replaced:";
                   List.app (fn g => say ("  " ^ g ^ "\n")) gs)
        end
        handle e => (reloading := false; raise e)

  (* the session to come back to: its start, or a :mark *)
  type mark = {start : UnitBasis.start, env : Env.env, fixity : Fixity.env, defined : (string * int) StringMap.map,
               files : used list, atStart : bool}
  val marked : mark option ref = ref NONE

  fun mark (atStart : bool) : unit = ReplSession.alone (fn () =>
    (ReplSession.markLibraries ();
     marked := SOME {start = UnitBasis.begin (!ReplSession.env, !ReplSession.fixity), env = !ReplSession.env,
                     fixity = !ReplSession.fixity, defined = !ReplSession.defined, files = !usedFiles, atStart = atStart}))

  (* :reload!: the session as it was at the mark, and the files used since
     used again, as DrScheme's Run does *)
  fun restart () : unit =
    case !marked of
      NONE => raise Fail "there is no mark to come back to"
    | SOME {start, env, fixity, defined, files, atStart} =>
        let
          fun back () =
            let val replay = List.filter (fn u => not (List.exists (fn v => #file v = #file u) files)) (!usedFiles)
            in
              UnitBasis.undo start;
              ReplSession.restarts := !ReplSession.restarts + 1;
              ReplSession.restoreMarkedLibraries ();
              ReplSession.env := env;
              ReplSession.fixity := fixity;
              ReplSession.defined := defined;
              usedFiles := files;
              ReplHighlight.reset ();
              replay
            end
          val replay = ReplSession.alone back
        in
          ui ("back to the " ^ (if atStart then "start" else "mark")
              ^ (if List.null replay then "" else "; using " ^ String.concatWith ", " (List.map #file replay)));
          List.app (fn {file, ...} => use file handle e => uncaught e) replay
        end

  (* :set watch on: at each prompt, a file used whose time changed reloads,
     where its text did too; where none did, the times are taken, quietly *)
  val watching = ref false
  fun watch () : unit =
    if !watching andalso List.exists (fn {file, time, ...} : used => modTime file <> time) (!usedFiles)
    then ((case toReload (!usedFiles) of [] => retime () | _ => reload ()) handle e => uncaught e)
    else ()

  (* an entry's source: stdIn in the basic mode, whose transcripts have
     always said so, and stdIn#k for the k-th entry on a terminal, so that a
     trace tells entries apart *)
  val entryCount = ref 0
  (* the engine numbers its entries too, whose traces a front shows *)
  val numbered = ref false
  fun entryName () =
    if !RuneReplFront.editing orelse !numbered then "stdIn#" ^ Int.toString (!entryCount + 1) else "stdIn"

  (* what :time says of an entry *)
  fun ms (t : Time.time) = ReplUtil.fmtDurationMs (Time.toMilliseconds t)
  fun report' (cpu : Timer.cpu_timer, s0 : Runtime.stats, w0 : Time.time) =
    let
      val s1 = Runtime.stats ()
      val {usr, sys} = Timer.checkCPUTimer cpu
      val kb = (#bytes s1 - #bytes s0) div 1024
    in
      err (RuneReplFront.paint "repl.timing"
             ("  " ^ ms (Time.- (Time.now (), w0)) ^ " in all: compiling " ^ ms (!compiling) ^ ", running " ^ ms (!running)
              ^ "; " ^ ms (Time.+ (usr, sys)) ^ " of CPU; " ^ Int.toString kb ^ " KB allocated, "
              ^ Int.toString (#collections s1 - #collections s0) ^ " collections") ^ "\n")
    end

  (* an expression entered at a stop of the debugger, evaluated in the
     frame looked at, its variables in scope (ReplDebug): SOME of whether
     it went well, or NONE where the entry is run as any other *)
  val evalHook : (string * string * Ast.dec list -> bool option) ref = ref (fn _ => NONE)

  (* the name of the next entry's source, where a front gives one (the
     Jupyter kernel's debugger names a cell by its file) *)
  val nextName : string option ref = ref NONE

  fun step (text : string, last : bool) : bool * bool =
    if CharVector.all Char.isSpace text then (true, true)
    else if RuneReplFront.isCommand text then (true, !commandHook text)
    else
      let
        val path = case !nextName of SOME n => (nextName := NONE; n) | NONE => entryName ()
        val () = (compiling := Time.zeroTime; running := Time.zeroTime)
        val w0 = Time.now ()
        val cpu = Timer.startCPUTimer ()
        val s0 = Runtime.stats ()
        val (parsed, source) =
          ReplSession.alone (fn () => entered (parseAt (ReplSession.typedMode (), path, text, 1)))
        val result =
          case parsed of
            Decs (decs, _) =>
              (true, case !evalHook (source, text, decs) of SOME ok => ok | NONE => run (decs, source, text, NONE, false))
          | More => (last, false)
          | Wrong _ => (true, false)
        (* an entry with a number keeps its text, which the debugger shows *)
        val () = ReplSession.alone (fn () =>
                   if path = "stdIn" then ReplSession.sourceDone source else Parser.setEndings (source, NONE))
      in
        if #1 result then
          (entryCount := !entryCount + 1;
           entries := (text, #2 result) :: !entries;
           if !timing then report' (cpu, s0, w0) else ())
        else ();
        result
      end

  (* The basic mode's loop: a prompt, lines until a declaration ends, the
     declarations run; on to the end of the input. The lines are scanned as
     they come (ReplScan), and parsed only where one may end a declaration,
     so that what is pasted costs time in proportion to its length. *)
  fun basicLoop () : unit = basicLoopUntil (fn () => false)
  (* and until done () says so after an entry or a command: the debugger's
     prompt at a stop (ReplDebug) *)
  and basicLoopUntil (done : unit -> bool) : unit =
    let
      fun again () = if done () then () else read ([], ReplScan.new (), !RuneCompiler.prompt1)
      and read (lines : string list, scan : ReplScan.t, prompt : string) =
        ((if null lines then watch () else ());
         print prompt; TextIO.flushOut TextIO.stdOut;
         (* the wait with the mask off: an interrupt drops what has been
            typed of the declaration *)
         case SOME (unmasked (fn () => TextIO.inputLine TextIO.stdIn)) handle SML90.Interrupt => NONE of
           NONE => (print "\n"; uncaught SML90.Interrupt; read ([], ReplScan.new (), !RuneCompiler.prompt1))
         | SOME NONE => if null lines then print "\n" else ignore (step (String.concat (List.rev lines) ^ "\n;", true))
         | SOME (SOME line) =>
             if null lines andalso RuneReplFront.isCommand line then
               (ignore (!commandHook line); again ())
             else
             let
               val () = ReplScan.string (scan, line)
               val lines = line :: lines
             in
               if ReplScan.complete scan andalso #1 (step (String.concat (List.rev lines), false))
               then again ()
               else read (lines, scan, !RuneCompiler.prompt2)
             end)
    in
      read ([], ReplScan.new (), !RuneCompiler.prompt1)
    end

  (* whether the parser takes a text as whole: what the editor asks at
     Enter, once the scanner says it may be *)
  fun isWhole (text : string) : bool =
    case parse text of More => false | _ => true

  (* The loop on the editor (RuneReplFront): an entry at a time, run with the
     terminal held quiet; ended at Ctrl-D on an empty entry *)
  fun editorLoop () : unit = editorLoopUntil (fn () => false)
  and editorLoopUntil (done : unit -> bool) : unit =
    (watch ();
    case unmasked (fn () => RuneReplFront.readEntry (!ReplSession.env, isWhole)) handle SML90.Interrupt => RuneReplFront.Interrupted of
      RuneReplFront.EndOfInput => ()
    | RuneReplFront.Interrupted => editorLoopUntil done
    | RuneReplFront.Entry text =>
        (if CharVector.all Char.isSpace text then ()
         else
           let
             val (_, ok) = step (text, true)
           in
             ReplComplete.noteUses text;
             ReplHighlight.reset ();
             RuneReplFront.ended ok
           end;
         if done () then () else editorLoopUntil done))

  fun loop () : unit = if !RuneReplFront.editing then editorLoop () else basicLoop ()

  (* The loop at a stop of the debugger (ReplDebug): its prompt, the
     terminal as at the prompt, and the interrupt masked but for what runs,
     until done () or the end of the input *)
  fun nested (prompt : string, done : unit -> bool) : unit =
    let
      val (p1, p2) = (!RuneCompiler.prompt1, !RuneCompiler.prompt2)
      val held = !RuneReplFront.holding
      (* no file reloads while the program is stopped in one *)
      val watched = !watching
      fun restore () =
        (RuneCompiler.prompt1 := p1; RuneCompiler.prompt2 := p2; watching := watched;
         if held then RuneReplFront.hold () else ())
    in
      watching := false;
      RuneCompiler.prompt1 := prompt;
      RuneCompiler.prompt2 := String.implode (List.map (fn _ => #" ") (String.explode prompt));
      RuneReplFront.release ();
      (masked (fn () => if !RuneReplFront.editing then editorLoopUntil done else basicLoopUntil done) before restore ())
      handle e => (restore (); raise e)
    end

  (* The printers of the Basis's exceptions with an argument, as a
     declaration of the session registers its own (ReplShow.echoes) *)
  val basisExceptions =
    "local\n\
    \  fun s d x = RuneShow.string d x\n\
    \  fun sysErr d e = case e of NONE => RuneShow.con0 \"NONE\" \n\
    \                           | SOME c => RuneShow.con1 d (\"SOME\", fn _ => RuneShow.con0 (OS.errorName c))\n\
    \in\n\
    \  val () = RuneShow.addExn (fn d => fn e =>\n\
    \    case e of\n\
    \      Fail m => SOME (RuneShow.con1 d (\"Fail\", fn d => s d m))\n\
    \    | IO.Io {name, function, cause} =>\n\
    \        SOME (RuneShow.con1 d (\"Io\", fn d => RuneShow.record d\n\
    \                [(\"cause\", fn d => RuneShow.exn d cause), (\"function\", fn d => s d function), (\"name\", fn d => s d name)]))\n\
    \    | OS.SysErr (m, c) => SOME (RuneShow.con1 d (\"SysErr\", fn d => RuneShow.tuple d [fn d => s d m, fn d => sysErr d c]))\n\
    \    | _ => NONE)\n\
    \end;"

  (* The lines of a file *)
  fun linesOf (file : string) : string list =
    let val ins = TextIO.openIn file
    in List.filter (fn s => s <> "") (String.fields (fn c => c = #"\n") (TextIO.inputAll ins)) before TextIO.closeIn ins end

  (* The compiler's settings for what the session compiles, before the
     REPL's own arguments (rune-repl.load.rbc LIST OPTION... [--make-image
     IMAGE]): --no-inline-functors and --lint (--lint=LEVEL). They are the
     image's: they hold for every session started from the image. The
     functors and functions the Basis Library's build file marks to be
     inlined are, but with --no-inline-functors. *)
  fun configure (args : string list, lib : string) : string list =
    let
      val noInline = ref false
      fun go (a :: rest) =
            if a = "--no-inline-functors" then
              (noInline := true; ReplSession.inlineEnabled := false;
               Elaborate.inlineFunctors := StringMap.empty; Elaborate.inlineValues := StringMap.empty; go rest)
            (* every pass's output checked, as rune --lint checks it (the
               globals of the units before a declaration typed for the lint
               by UnitBasis.startSession, as in a build in units); the
               REPL's own level is 1, the boundaries *)
            else if a = "--lint" then (Pass.lintGiven := SOME 2; go rest)
            else if String.isPrefix "--lint=" a andalso
                    List.exists (fn l => l = String.extract (a, 7, NONE)) ["off", "0", "1", "2", "3"]
            then (Pass.lintGiven := Pass.levelOf (String.extract (a, 7, NONE)); go rest)
            else a :: rest
        | go [] = []
      val rest = go args
    in
      if not (!noInline) then
        (Elaborate.inlineFunctors :=
           List.foldl (fn (n, m) => StringMap.insert (m, n, ())) (!Elaborate.inlineFunctors)
                      (LibraryIndex.inlineFunctors {root = lib, dir = OS.Path.concat (lib, "basis")});
         Elaborate.inlineValues :=
           List.foldl (fn (n, m) => StringMap.insert (m, n, ())) (!Elaborate.inlineValues)
                      (LibraryIndex.inlineValues {root = lib, dir = OS.Path.concat (lib, "basis")}))
      else ();
      rest
    end

  (* main (list :: files): list names the REPL program's unit files, which
     its loader loaded it from (src/repl/load.sml), each by its name in the
     list's directory; the file `sources` beside it names the source of
     each, as the build did; the library is two directories up, as
     rune-repl is laid out (Makefile, bin/rune-repl). The files after the
     list are used before the loop. *)
  fun main (args : string list) : unit =
    let
      val (list, rest) = case args of l :: r => (l, r) | [] => raise ReplSession.Failed "no list of units"
      val dir = OS.Path.dir list
      val units = List.map (fn u => OS.Path.joinDirFile {dir = dir, file = OS.Path.file u}) (linesOf list)
      val sources = linesOf (OS.Path.joinDirFile {dir = dir, file = "sources"})
      val lib = OS.Path.concat (dir, "../../lib")
      (* the compiler's settings of the image, before its arguments *)
      val rest = configure (rest, lib)
      (* the options and files given: the init file, the files used, then
         the loop, or the text of -e and the end *)
      fun session args =
        let
          val options as {init, files, exprs, engine, libraries, libDir, ...} =
            RuneReplFront.parseArgs args
            handle RuneReplFront.Usage msg => (err ("rune-repl: " ^ msg ^ "\n" ^ RuneReplFront.usage); OS.Process.exit OS.Process.failure)
          val () = RuneReplFront.start options
          val () = ReplSession.mode := #mode options
          val () = Option.app ReplSession.setLibDir libDir
          val () =
            List.app (fn name =>
                        (ignore (ReplSession.loadLibrary name)
                         handle Error.CompileError (sp, msg) => (report (sp, msg); OS.Process.exit OS.Process.failure)
                              | ReplSession.Reported => OS.Process.exit OS.Process.failure
                              | Fail msg => (err ("rune-repl: " ^ msg ^ "\n"); OS.Process.exit OS.Process.failure)))
                     libraries
          (* the files of the REPL's program are the library's: the
             debugger's steps stop only in the session's *)
          val () = RuneRuntime.debugUser ()
          (* where :reload! comes back to, before the init file and the files *)
          val () = mark true
          val () = if init then Option.app (fn f => use f handle e => uncaught e) (RuneReplFront.initFile ()) else ()
          (* `--unicode latin1` uses latin1, since --unicode takes its
             encoding only after an = *)
          fun hint f = if (f = "utf8" orelse f = "latin1") andalso not (OS.FileSys.access (f, []) handle OS.SysErr _ => false)
                       then err ("rune-repl: cannot read " ^ f ^ " (did you mean --unicode=" ^ f ^ "?)\n")
                       else ()
          (* a file of the command line that does not compile, or
             raises, ends the session with a failure status, after -e's
             text or at the end of the input, so that a script that
             loads one can tell (big-adts, defect 7) *)
          val filesOk = List.foldl (fn (f, ok) => (use f; ok) handle e => (hint f; uncaught e; false)) true files
        in
          case (engine, exprs) of
            (SOME how, _) => !engineHook how
          | (NONE, []) => (loop (); if filesOk then () else OS.Process.exit OS.Process.failure)
          | (NONE, _) =>
              let
                fun whole t = if ReplScan.complete (ReplScan.ofText t) then t else t ^ "\n;"
                val ok = List.foldl (fn (t, ok) => #2 (step (whole t, true)) andalso ok) true exprs
              in
                OS.Process.exit (if ok andalso filesOk then OS.Process.success else OS.Process.failure)
              end
        end
    in
      (* the interrupt caught and masked from the start: one during the
         start waits for the first prompt *)
      ignore (Runtime.catchInterrupt ());
      ignore (Runtime.maskInterrupt true);
      ReplSession.start {units = units, sources = sources, lib = lib};
      RuneCompiler.useHook := use;
      RuneCompiler.compileHook := compileReader;
      (* the top level's own: use, and the printers of the Basis's
         exceptions that have an argument (RuneShow.addExn), before the
         image is saved *)
      ReplSession.quiet := true;
      List.app (fn text =>
                  case parseAt (ReplSession.typedMode (), "<repl>", text, 1) of
                    (Decs (decs, _), source) =>
                      (ignore (ReplSession.asOwn (fn () => run (decs, source, text, NONE, true))); ReplSession.sourceDone source)
                  | _ => ())
               ["val use = Compiler.use;", basisExceptions];
      ReplSession.quiet := false;
      (* the Basis's documentation, for :doc, in the image *)
      ReplDoc.load (OS.Path.concat (lib, "../docs/lib/basis/members.json"));
      (* --make-image IMAGE: the REPL as it is now, written to IMAGE; the
         world that writes it stops, and one started from it (runevm
         --restore IMAGE FILE...) goes on here with its own arguments
         (docs/repl.md, How it is built) *)
      case rest of
        ["--make-image", image] =>
          (ignore (Runtime.share ());
           case Runtime.save image of
             Runtime.Saved => ()
           | Runtime.Restored => session (CommandLine.arguments ()))
      | files => session files
    end
    handle ReplSession.Failed msg => (err ("rune-repl: " ^ msg ^ "\n"); OS.Process.exit OS.Process.failure)
end
