(* The REPL's engine (docs/plans/repl.md, D20 and M10): the session as
   operations that answer with data rather than print, for a front in
   another process -- an editor, the Jupyter kernel, a debug adapter -- that
   drives it through docs/repl-protocol.md (src/repl/protocol.sml). The
   terminal front calls the same session in-process.

   An evaluation's answer is its declarations' values, each laid out and
   with a handle, what else they declared, the diagnostics in rune-ide's
   schema (Diagnostic.item), and the exception that ended it, with the
   frames it left. What the program writes stays on its own standard output
   and error, which the front drains. A handle names a value's document, so
   that a front opens it a level at a time (`children`); the table of them
   holds what it names until the front releases it. *)
signature ENGINE =
sig
  (* a value bound: its name, type, the line the REPL says of it as text
     and as HTML, and its handle *)
  type binding = {name : string, ty : string, shown : string, line : string, html : string, id : int}
  (* css: the palette's rules of the roles the bindings' HTML uses *)
  type outcome = {ok : bool, bindings : binding list, declared : string list, messages : string list,
                  diagnostics : Json.value list,
                  exn : {name : string, message : string, trace : Runtime.frame list} option, css : string}

  datatype completeness = Complete | Incomplete of int | Invalid

  (* the width values are laid out at *)
  val width : int ref

  val eval : string -> outcome
  (* the same, its source named so (where NONE, stdIn#k) *)
  val evalAs : string * string option -> outcome
  val use : string -> outcome
  val reload : bool -> outcome
  val isComplete : string -> completeness
  val complete : string * int -> {start : int, candidates : string list}
  val inspect : string -> {info : string option, doc : string option}
  val typeAt : string * int -> {name : string, ty : string, start : int, stop : int} option
  val check : string -> Json.value list
  val children : int -> {label : string, shown : string, id : int, more : bool} list
  val release : int list -> unit
  (* a document laid out at the width, and held for a handle (the
     debugger's variables) *)
  val shown : RuneCompiler.pretty -> string
  val hold : RuneCompiler.pretty -> int
  (* whether a document has parts to open (children) *)
  val more : RuneCompiler.pretty -> bool
end

structure ReplEngine : ENGINE =
struct
  type binding = {name : string, ty : string, shown : string, line : string, html : string, id : int}
  type outcome = {ok : bool, bindings : binding list, declared : string list, messages : string list,
                  diagnostics : Json.value list,
                  exn : {name : string, message : string, trace : Runtime.frame list} option, css : string}

  datatype completeness = Complete | Incomplete of int | Invalid

  val width = ref 80

  (* ---- the handles: documents by number, held until released ---- *)

  val handles : RuneCompiler.pretty IntMap.map ref = ref IntMap.empty
  val next = ref 1

  fun hold (p : RuneCompiler.pretty) : int =
    let val h = !next in next := h + 1; handles := IntMap.insert (!handles, h, p); h end

  fun release (hs : int list) : unit =
    List.app (fn h => if IntMap.member (!handles, h) then handles := IntMap.remove (!handles, h) else ()) hs

  fun shown (p : RuneCompiler.pretty) : string = Pretty.render (!width) (RuneReplFront.toDoc p)

  (* the parts of a document a front opens it into: a block's items but
     its breaks and its punctuation; a field of a record by its label; a
     part in a role -- a number, a string, a constructor alone -- has none *)
  fun parts (p : RuneCompiler.pretty) : (string * RuneCompiler.pretty) list =
    let
      val punctuation = ["[", "]", "(", ")", "{", "}", ",", "#[", "fromList[", "..."]
      fun isLeaf q =
        case q of
          RuneCompiler.PrettyBlock (_, _, [RuneCompiler.ContextProperty ("role", _)], _) => true
        | RuneCompiler.PrettyString _ => true
        | RuneCompiler.PrettyStringWithWidth _ => true
        | _ => false
      fun label (k, q) =
        case q of
          RuneCompiler.PrettyBlock (_, _, [], RuneCompiler.PrettyString l :: RuneCompiler.PrettyBreak _ :: rest) =>
            if String.isSuffix " =" l then (String.substring (l, 0, String.size l - 2),
                                            case rest of [v] => v | _ => RuneCompiler.PrettyBlock (0, false, [], rest))
            else (Int.toString k, q)
        | _ => (Int.toString k, q)
    in
      case p of
        RuneCompiler.PrettyBlock (_, _, [RuneCompiler.ContextProperty ("role", _)], _) => []
      | RuneCompiler.PrettyBlock (_, _, _, items) =>
          let
            val kept = List.filter (fn RuneCompiler.PrettyBreak _ => false
                                     | RuneCompiler.PrettyLineBreak => false
                                     | RuneCompiler.PrettyString s => not (List.exists (fn x => x = s) punctuation)
                                     | q => not (isLeaf q andalso List.exists (fn x => x = RuneShow.flat q) punctuation))
                                   items
          in #2 (List.foldl (fn (q, (k, acc)) => (k + 1, acc @ [label (k, q)])) (1, []) kept) end
      | _ => []
    end

  fun more (p : RuneCompiler.pretty) : bool = not (List.null (parts p))

  fun children (h : int) : {label : string, shown : string, id : int, more : bool} list =
    case IntMap.find (!handles, h) of
      NONE => raise Fail ("no value has the handle " ^ Int.toString h)
    | SOME p => List.map (fn (l, q) => {label = l, shown = shown q, id = hold q, more = not (List.null (parts q))})
                         (parts p)

  (* ---- what the loop prints, taken ---- *)

  fun diagnosticJson (level, sp, msg) : Json.value =
    let
      val {severity, message, path, startByte, endByte, range, rendered} =
        Diagnostic.itemRecord (level, sp, msg)
      val rangeJson =
        case range of
          NONE => Json.Null
        | SOME {startLineNumber, startColumn, endLineNumber, endColumn} =>
            Json.Object [("startLineNumber", Json.int startLineNumber),
                         ("startColumn", Json.int startColumn),
                         ("endLineNumber", Json.int endLineNumber),
                         ("endColumn", Json.int endColumn)]
    in
      Json.Object [("severity", Json.String severity), ("message", Json.String message),
                   ("path", Json.String path), ("startByte", Json.int startByte),
                   ("endByte", Json.int endByte), ("range", rangeJson),
                   ("rendered", Json.String rendered)]
    end

  fun diagnostics () : Json.value list =
    List.map diagnosticJson (List.rev (!Error.kept))

  (* f () with the REPL's output taken as data, and its ok; inside another
     (an evaluation at a stop of the debugger, within the one that ran the
     program) as well, which has what it took kept for it *)
  fun capture (f : unit -> bool) : outcome =
    let
      val bindings = ref []
      val declared = ref []
      val messages = ref []
      val raised = ref NONE
      val echo = !RuneCompiler.echoHook
      val (declaredWas, uncaughtWas, sayWas) = (!ReplLoop.declaredHook, !ReplLoop.uncaughtHook, !ReplLoop.sayHook)
      val (silentWas, keepWas, keptWas) = (!Error.silent, !Error.keep, !Error.kept)
      val roles = ref []
      fun bound (n, p, t) =
        let
          val d = RuneReplFront.echoDoc (n, p, t)
          val (h, used) = RuneReplFront.html d
        in
          roles := used @ !roles;
          bindings := {name = n, ty = t, shown = shown p, line = Pretty.render (!width) d, html = h, id = hold p}
                      :: !bindings
        end
      val () = RuneCompiler.echoHook := bound
      val () = ReplLoop.declaredHook := (fn ds => declared := !declared @ ds)
      val () = ReplLoop.uncaughtHook :=
                 SOME (fn e => raised := SOME {name = General.exnName e, message = General.exnMessage e,
                                               trace = !(#trace (ReplLoop.own ()))})
      val () = ReplLoop.sayHook := SOME (fn s => messages := s :: !messages)
      val () = (Error.silent := true; Error.keep := true; Error.kept := [])
      fun restore () =
        (RuneCompiler.echoHook := echo; ReplLoop.declaredHook := declaredWas; ReplLoop.uncaughtHook := uncaughtWas;
         ReplLoop.sayHook := sayWas; Error.silent := silentWas; Error.keep := keepWas; Error.kept := keptWas)
      val ok = (f () handle e => (ReplLoop.uncaught e; false)) handle e => (restore (); raise e)
      val diags = diagnostics ()
    in
      restore ();
      {ok = ok andalso not (isSome (!raised)) andalso List.null diags, bindings = List.rev (!bindings),
       declared = !declared, messages = List.rev (!messages), diagnostics = diags, exn = !raised,
       css = if List.null (!roles) then "" else Color.cssOf (!roles)}
    end

  (* a text that does not end its last declaration with a `;` ends it, as a
     notebook's cell or -e's text is written *)
  fun evalAs (text : string, name : string option) : outcome =
    let val whole = if ReplScan.complete (ReplScan.ofText (text ^ "\n")) then text else text ^ "\n;"
    in capture (fn () => (ReplLoop.nextName := name; #2 (ReplLoop.step (whole, true)))) end
  fun eval (text : string) : outcome = evalAs (text, NONE)

  fun use (file : string) : outcome = capture (fn () => (ReplLoop.use file; true))

  fun reload (force : bool) : outcome = capture (fn () => ((if force then ReplLoop.restart () else ReplLoop.reload ()); true))

  fun isComplete (text : string) : completeness =
    let val scan = ReplScan.ofText (text ^ "\n")
    in
      if CharVector.all Char.isSpace text then Complete
      else if not (ReplScan.complete scan) then Incomplete (ReplScan.depth scan)
      else case ReplLoop.parse text of
             ReplLoop.Decs _ => Complete
           | ReplLoop.More => Incomplete (ReplScan.depth scan)
           | ReplLoop.Wrong _ => Invalid
    end

  fun complete (text : string, offset : int) = ReplComplete.complete (!ReplSession.env) (text, offset)

  fun inspect (name : string) : {info : string option, doc : string option} =
    {info = SOME (ReplCommands.info name) handle Fail _ => NONE,
     doc = SOME (ReplDoc.doc (!ReplSession.env, name)) handle Fail _ => NONE}

  fun typeAt (text : string, offset : int) = ReplSession.alone (fn () =>
    Option.map (fn (name, t, {start, stop, ...} : Source.span) =>
                  {name = name, ty = ReplShow.typeIn (!ReplSession.env) t, start = start, stop = stop})
               (ReplQuery.withSource text (fn file =>
                  Serve.variableAt ([(#name file, ReplQuery.elaborated file)], #name file, offset)))
    handle Error.CompileError _ => NONE | ReplSession.Reported => NONE)

  (* its errors kept apart from those of an evaluation around it, at a stop
     of the debugger *)
  fun check (text : string) : Json.value list = ReplSession.alone (fn () =>
    let
      val was = (!Error.silent, !Error.keep, !Error.kept)
      fun restore () = (Error.silent := #1 was; Error.keep := #2 was; Error.kept := #3 was)
    in
      (Error.silent := true; Error.keep := true; Error.kept := [];
       ReplQuery.withSource text (fn file =>
         (ignore (ReplQuery.elaborated file) handle Error.CompileError (sp, msg) => Error.note ("error", sp, msg)
                                                  | ReplSession.Reported => ();
          diagnostics ()))
       before restore ())
      handle e => (restore (); raise e)
    end)
end
