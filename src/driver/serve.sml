(* The compiler as a service (the incremental roadmap's M12; a prototype):
   `rune --serve [OPTION...]` reads requests on standard input and writes
   their answers on standard output, one JSON-RPC 2.0 message per line, as
   the IDE's service transport is (docs/plans/ide.md); what it logs goes to
   standard error. A request names the files of a program in order and the
   text of one of them as an editor has it, which is compiled in place of
   the file's:

     initialize   {}                                -> {name, version, methods}
     diagnostics  {files, path, text}               -> {diagnostics: [{severity,
                                                        path, start, stop, line,
                                                        column, message}]}
     hover        {files, path, text, offset}       -> {name, type, start, stop}
                                                       or null
     shutdown     {}                                -> null, and the service ends

   A request that is not answered so gets an error: -32700 where the line is
   no JSON, -32600 where it names no method, -32601 for a method that is not
   there, -32602 for parameters that are not as above, and -32603 where the
   compile ended with nothing to say of a file, as where it cannot be read or
   the options are wrong; standard error says why.

   Offsets are bytes of the text. Each request is answered by a child,
   forked for it: it compiles the program in units through the cache with
   the options the service was started with, as far as types (the Basis
   from the frozen cache, the program's units from the project's), answers
   and ends, so that nothing of one request is left for the next. *)
structure Serve =
struct
  (* ---- JSON ---- *)

  datatype json = Null | Bool of bool | Num of string | Str of string | Arr of json list | Obj of (string * json) list

  exception Bad of string

  fun parse (s : string) : json =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun skip i = if i < n andalso isWs (String.sub (s, i)) then skip (i + 1) else i
      fun hex4 i =
        if i + 4 > n then raise Bad "a \\u escape"
        else
          case (Ascii.hexVal (String.sub (s, i)), Ascii.hexVal (String.sub (s, i + 1)),
                Ascii.hexVal (String.sub (s, i + 2)), Ascii.hexVal (String.sub (s, i + 3))) of
            (SOME a, SOME b, SOME c, SOME d) => ((a * 16 + b) * 16 + c) * 16 + d
          | _ => raise Bad "a \\u escape"
      (* \u escapes from i: a code point, one of beyond 16 bits as a pair of
         surrogates, and where the next escape begins. A surrogate that is
         not one of a pair names no character, and has no UTF-8 that the
         compiler could be given (RFC 8259, Section 8.2). *)
      fun escape i =
        let
          val c = hex4 i
          fun lone () = raise Bad "a lone surrogate in a \\u escape"
        in
          if c >= 0xD800 andalso c < 0xDC00 then
            if i + 5 < n andalso String.sub (s, i + 4) = #"\\" andalso String.sub (s, i + 5) = #"u" then
              let val d = hex4 (i + 6)
              in
                if d >= 0xDC00 andalso d < 0xE000 then (0x10000 + (c - 0xD800) * 1024 + (d - 0xDC00), i + 10)
                else lone ()
              end
            else lone ()
          else if c >= 0xDC00 andalso c < 0xE000 then lone ()
          else (c, i + 4)
        end
      fun str (i, acc) =
        if i >= n then raise Bad "a string that does not end"
        else
          case String.sub (s, i) of
            #"\"" => (String.concat (List.rev acc), i + 1)
          | #"\\" =>
              if i + 1 >= n then raise Bad "a string that does not end"
              else
                (case String.sub (s, i + 1) of
                   #"\"" => str (i + 2, "\"" :: acc)
                 | #"\\" => str (i + 2, "\\" :: acc)
                 | #"/" => str (i + 2, "/" :: acc)
                 | #"b" => str (i + 2, "\b" :: acc)
                 | #"f" => str (i + 2, "\f" :: acc)
                 | #"n" => str (i + 2, "\n" :: acc)
                 | #"r" => str (i + 2, "\r" :: acc)
                 | #"t" => str (i + 2, "\t" :: acc)
                 | #"u" => let val (c, j) = escape (i + 2) in str (j, Utf8.encode c :: acc) end
                 | _ => raise Bad "an escape in a string")
          | c =>
              if Char.ord c < 32 then raise Bad "an unescaped control character in a string"
              else str (i + 1, String.str c :: acc)
      fun scanDigits j =
        if j < n andalso Ascii.isDigit (String.sub (s, j)) then scanDigits (j + 1) else j
      fun scanNumber i =
        let
          val j = if i < n andalso String.sub (s, i) = #"-" then i + 1 else i
          val j =
            if j >= n then raise Bad "a value"
            else if String.sub (s, j) = #"0" then j + 1
            else if Ascii.isDigit (String.sub (s, j)) then scanDigits (j + 1)
            else raise Bad "a number"
          val j =
            if j < n andalso String.sub (s, j) = #"." then
              let val k = scanDigits (j + 1)
              in if k = j + 1 then raise Bad "a fraction" else k end
            else j
          val j =
            if j < n andalso (String.sub (s, j) = #"e" orelse String.sub (s, j) = #"E") then
              let
                val k = if j + 1 < n andalso (String.sub (s, j + 1) = #"+" orelse String.sub (s, j + 1) = #"-")
                        then j + 2 else j + 1
                val m = scanDigits k
              in if m = k then raise Bad "an exponent" else m end
            else j
        in
          (Num (String.substring (s, i, j - i)), j)
        end
      fun expectWord (i, word, result) =
        let val wlen = String.size word
        in
          if i + wlen <= n andalso String.substring (s, i, wlen) = word
          then (result, i + wlen)
          else raise Bad word
        end
      fun value i =
        let val i = skip i
        in
          if i >= n then raise Bad "a value"
          else
            case String.sub (s, i) of
              #"{" =>
                let
                  val i = skip (i + 1)
                  fun fields (i, acc) =
                    let
                      val i = skip i
                      val (k, i) =
                        if i < n andalso String.sub (s, i) = #"\"" then str (i + 1, [])
                        else raise Bad "a key"
                      val i = skip i
                      val i = if i < n andalso String.sub (s, i) = #":" then i + 1 else raise Bad "a colon"
                      val (v, i) = value i
                      val acc = (k, v) :: acc
                      val i = skip i
                    in
                      if i >= n then raise Bad "a closing brace"
                      else case String.sub (s, i) of
                             #"," => fields (i + 1, acc)
                           | #"}" => (Obj (List.rev acc), i + 1)
                           | _ => raise Bad "a comma or closing brace"
                    end
                in
                  if i < n andalso String.sub (s, i) = #"}" then (Obj [], i + 1)
                  else fields (i, [])
                end
            | #"[" =>
                let
                  val i = skip (i + 1)
                  fun items (i, acc) =
                    let
                      val (v, i) = value i
                      val acc = v :: acc
                      val i = skip i
                    in
                      if i >= n then raise Bad "a closing bracket"
                      else case String.sub (s, i) of
                             #"," => items (i + 1, acc)
                           | #"]" => (Arr (List.rev acc), i + 1)
                           | _ => raise Bad "a comma or closing bracket"
                    end
                in
                  if i < n andalso String.sub (s, i) = #"]" then (Arr [], i + 1)
                  else items (i, [])
                end
            | #"\"" => let val (v, i) = str (i + 1, []) in (Str v, i) end
            | #"t" => expectWord (i, "true", Bool true)
            | #"f" => expectWord (i, "false", Bool false)
            | #"n" => expectWord (i, "null", Null)
            | _ => scanNumber i
        end
      val (v, j) = value 0
      val j = skip j
    in
      if j = n then v else raise Bad "trailing characters"
    end

  fun toEmit (j : json) : JsonEmit.t option =
    case j of
      Null => SOME JsonEmit.Null
    | Bool b => SOME (JsonEmit.Bool b)
    | Num s =>
        ((case Int.fromString s of
            SOME n => if JsonEmit.formatInt n = s then SOME (JsonEmit.Int n) else NONE
          | NONE => NONE)
         handle Overflow => NONE)
    | Str s => SOME (JsonEmit.Str s)
    | Arr js =>
        let
          fun go ([], acc) = SOME (JsonEmit.Arr (List.rev acc))
            | go (x :: xs, acc) =
                case toEmit x of
                  SOME y => go (xs, y :: acc)
                | NONE => NONE
        in go (js, []) end
    | Obj fs =>
        let
          fun go ([], acc) = SOME (JsonEmit.Obj (List.rev acc))
            | go ((k, x) :: xs, acc) =
                case toEmit x of
                  SOME y => go (xs, (k, y) :: acc)
                | NONE => NONE
        in go (fs, []) end

  fun show (j : json) : string =
    case toEmit j of
      SOME e => JsonEmit.encode e
    | NONE =>
        (case j of
           Null => JsonEmit.encode JsonEmit.Null
         | Bool b => JsonEmit.encode (JsonEmit.Bool b)
         | Num s => s
         | Str s => JsonEmit.encode (JsonEmit.Str s)
         | Arr js => "[" ^ String.concatWith "," (List.map show js) ^ "]"
         | Obj fs => "{" ^ String.concatWith "," (List.map (fn (k, v) => JsonEmit.escape k ^ ":" ^ show v) fs) ^ "}")

  fun field (Obj fs, k) = (case List.find (fn (k', _) => k' = k) fs of SOME (_, v) => v | NONE => Null)
    | field _ = Null
  fun int n = Num (JsonEmit.formatInt n)

  (* ---- the answers ---- *)

  (* the program compiled as far as types, its file `path` the text given *)
  fun check (options : string list, params : json) : unit =
    let
      (* no option, which a name beginning with - would be read as *)
      fun name (Str s) = if s = "" orelse String.isPrefix "-" s then raise Bad ("no file " ^ s) else s
        | name _ = raise Bad "a file's name that is no string"
      val files = case field (params, "files") of Arr (js as _ :: _) => List.map name js | _ => raise Bad "a request wants files"
      val () = case (field (params, "path"), field (params, "text")) of
                 (Str p, Str t) => Source.overlays := StringMap.insert (!Source.overlays, p, t)
               | _ => ()
      val () = Error.keep := true
      val () = Main.keepSyntax := true
      val status = Main.main ("rune", options @ ["--units", "--typecheck-only"] @ files)
    in
      if OS.Process.isSuccess status orelse List.exists (fn (severity, _, _) => severity = "error") (!Error.kept) then ()
      else raise Fail "nothing was said of a file; standard error has why"
    end

  fun position (sp : Source.span) =
    case Source.lineColOf sp of SOME (_, l, c) => [("line", int l), ("column", int c)] | NONE => []

  fun diagnostics () : json =
    Obj [("diagnostics",
          Arr (List.rev (List.map (fn (severity, sp : Source.span, msg) =>
                                     Obj ([("severity", Str severity), ("path", Str (Source.pathOf (#file sp))), ("start", int (#start sp)),
                                           ("stop", int (#stop sp))] @ position sp @ [("message", Str msg)]))
                                  (!Error.kept))))]

  (* the innermost variable of the declarations of the file whose span
     holds the offset, with its type: what hover answers, and what the REPL's
     engine answers typeAt with (src/repl/engine.sml) *)
  fun variableAt (syntax : (string * Ast.dec list) list, path : string, offset : int)
      : (string * Types.ty * Source.span) option =
    let
      val best : (string * Types.ty * Source.span) option ref = ref NONE
      fun consider (name, ty, sp : Source.span) =
        if #file sp = path andalso #start sp <= offset andalso offset < #stop sp then
          case !best of
            SOME (_, _, b) => if #stop sp - #start sp < #stop b - #start b then best := SOME (name, ty, sp) else ()
          | NONE => best := SOME (name, ty, sp)
        else ()
      fun tyOf v = case v of
                     Ast.VLocal (_, t) => t | Ast.VGlobal (_, t) => t | Ast.VCon (_, t) => t | Ast.VExn (_, t) => t
                   | Ast.VBuiltin (_, t) => t | Ast.VConVal (_, t) => t | Ast.VExnVal (_, t) => t
      fun exp e =
        case e of
          Ast.EVar ((p, x), ref (SOME v), sp, _) => consider (String.concatWith "." (p @ [x]), tyOf v, sp)
        | Ast.ERecord (fs, _, _) => List.app (exp o #2) fs
        | Ast.ETuple (es, _, _) => List.app exp es
        | Ast.EList (es, _, _, _) => List.app exp es
        | Ast.ESeq (es, _, _) => List.app exp es
        | Ast.ELet (ds, e, _, _) => (List.app dec ds; exp e)
        | Ast.EApp (a, b, _, _) => (exp a; exp b)
        | Ast.ETyped (e, _, _, _) => exp e
        | Ast.EAndalso (a, b, _, _) => (exp a; exp b)
        | Ast.EOrelse (a, b, _, _) => (exp a; exp b)
        | Ast.EHandle (e, ms, _, _) => (exp e; List.app (exp o #2) ms)
        | Ast.ERaise (e, _, _) => exp e
        | Ast.EIf (a, b, c, _, _) => (exp a; exp b; exp c)
        | Ast.EWhile (a, b, _, _) => (exp a; exp b)
        | Ast.ECase (e, ms, _, _) => (exp e; List.app (exp o #2) ms)
        | Ast.EFn (ms, _, _, _) => List.app (exp o #2) ms
        | _ => ()
      and dec d =
        case d of
          Ast.DVal (_, bs, _, _) => List.app (exp o #2) bs
        | Ast.DValRec (_, plain, recs, _, _) => List.app (exp o #2) (plain @ recs)
        | Ast.DFun (_, fs, _, _) => List.app (fn (f : Ast.fundef) => List.app (exp o #body) (#clauses f)) fs
        | Ast.DAbstype (_, _, ds, _, _) => List.app dec ds
        | Ast.DLocal (a, b, _, _) => (List.app dec a; List.app dec b)
        | Ast.DStructure (bs, _, _) => List.app (strexp o #strexp) bs
        | Ast.DFunctor (bs, _, _) => List.app (strexp o #body) bs
        | _ => ()
      and strexp s =
        case s of
          Ast.StrStruct (ds, _, _) => List.app dec ds
        | Ast.StrAscribe (s, _, _, _, _) => strexp s
        | Ast.StrLet (ds, s, _, _) => (List.app dec ds; strexp s)
        | Ast.StrApp (_, s, _, _) => strexp s
        | Ast.StrExport (_, _, s, _, _, _) => strexp s
        | _ => ()
      val () = List.app (fn (n, ds) => if n = path then List.app dec ds else ()) syntax
    in
      !best
    end

  (* the innermost variable of the file whose span holds the offset *)
  fun hover (path : string, offset : int) : json =
    case variableAt (!Main.keptSyntax, path, offset) of
      SOME (name, ty, sp) => Obj [("name", Str name), ("type", Str (Types.toString ty)),
                                  ("start", int (#start sp)), ("stop", int (#stop sp))]
    | NONE => Null

  fun answer (options : string list, method : string, params : json) : json =
    case method of
      "initialize" => Obj [("name", Str "rune"), ("version", Str Config.version),
                           ("methods", Arr (List.map Str ["diagnostics", "hover", "shutdown"]))]
    | "diagnostics" => (check (options, params); diagnostics ())
    | "hover" =>
        (case (field (params, "path"), field (params, "offset")) of
           (Str p, Num off) =>
             if not (CharVector.all Char.isDigit off) then raise Bad "an offset"
             else
               (check (options, params);
                (* past the end of any text there is nothing *)
                case (Int.fromString off handle Overflow => NONE) of SOME n => hover (p, n) | NONE => Null)
         | _ => raise Bad "hover wants a path and an offset")
    | m => raise Bad ("no method " ^ m)

  fun reply (id : json, result : json) = print (show (Obj [("jsonrpc", Str "2.0"), ("id", id), ("result", result)]) ^ "\n")
  fun failure (id : json, code : int, msg : string) =
    print (show (Obj [("jsonrpc", Str "2.0"), ("id", id), ("error", Obj [("code", int code), ("message", Str msg)])]) ^ "\n")

  (* a request answered by a child of its own *)
  fun request (options : string list, line : string) : bool =
    case SOME (parse line) handle Bad why => (failure (Null, ~32700, "not JSON: " ^ why); NONE) of
      NONE => true
    | SOME msg =>
    let
      val id = field (msg, "id")
      val method = case field (msg, "method") of Str m => m | _ => ""
    in
      if method = "" then (failure (id, ~32600, "no method"); true)
      else if method = "shutdown" then (reply (id, Null); false)
      else if not (List.exists (fn m => m = method) ["initialize", "diagnostics", "hover"])
      then (failure (id, ~32601, "no method " ^ method); true)
      else
        (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr;
         case SOME (Posix.Process.fork ()) handle OS.SysErr (why, _) => (failure (id, ~32603, "no process to compile in: " ^ why); NONE) of
           NONE => ()
         | SOME NONE =>
             (reply (id, answer (options, method, field (msg, "params")))
              handle Bad why => failure (id, ~32602, why)
                   | e => failure (id, ~32603, "the compiler failed: " ^ exnMessage e);
              TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr;
              Posix.Process.exit 0w0)
         | SOME (SOME pid) =>
             (case Posix.Process.waitpid (Posix.Process.W_CHILD pid, []) of
                (_, Posix.Process.W_EXITED) => ()
              | _ => failure (id, ~32603, "the compiler ended without an answer"));
         true)
    end

  fun serve (options : string list) : OS.Process.status =
    let
      fun loop () =
        case TextIO.inputLine TextIO.stdIn of
          NONE => OS.Process.success
        | SOME l =>
            let val l = String.translate (fn #"\r" => "" | #"\n" => "" | c => String.str c) l
            in if String.size l = 0 then loop () else if request (options, l) then (TextIO.flushOut TextIO.stdOut; loop ())
               else OS.Process.success
            end
    in loop () end

  (* the entry point: --serve, first but for the library's place, which the
     wrapper gives before what it is given, else the compiler *)
  fun main (name : string, args : string list) : OS.Process.status =
    case args of
      "--serve" :: options => serve options
    | "--lib" :: dir :: "--serve" :: options => serve ("--lib" :: dir :: options)
    | _ => Main.main (name, args)
end
