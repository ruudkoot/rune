(* Token-level Prolog syntax highlighter for the rprolog REPL
   (docs/plans/language/prolog-repl.md, M6).

   Tokenizes interactive input with `PlLexer` and maps `:commands`, Prolog
   control constructs, variables, anonymous variables, `$Var` top-level
   bindings, module prefixes, numbers, strings/quoted atoms, comments, and
   lexer errors onto Rune's shared `Color` palette via `ReplFront.styleOf`. *)
structure ReplHighlight =
struct
  structure T = PlToken

  val keywordAtoms : string list = [
    ":-", "-->", "?-", "!", ";", "->", "*->", "\\+",
    "is", "mod", "rem", "div", "rdiv", "xor", "in", "ins", "as",
    "true", "false", "fail", "repeat", "call", "once", "catch", "throw",
    "reset", "shift", "tnot",
    "module", "use_module", "reexport", "dynamic", "multifile",
    "discontiguous", "meta_predicate", "initialization", "table",
    "chr_constraint", "chr_type", "chr_option", "public", "volatile"
  ]

  fun isKeyword (nm : string) : bool =
    List.exists (fn k => k = nm) keywordAtoms

  fun spanRange (sp : PlSource.span, len : int) : int * int =
    let
      val a = Int.max (0, Int.min (len, #start sp))
      val b = Int.max (a, Int.min (len, #stop sp))
    in
      (a, b)
    end

  fun pushSpan (a : int, b : int, role : string, acc : (int * int * Style.style) list)
               : (int * int * Style.style) list =
    if b <= a then acc
    else
      let val st = ReplFront.styleOf role in
        if st = Style.plain then acc
        else (a, b, st) :: acc
      end

  (* Scan raw whitespace/comment gap `[fromOff, toOff)` for `%...` line comments
     and `/* ... */` block comments. *)
  fun scanComments (text : string, fromOff : int, toOff : int,
                    acc : (int * int * Style.style) list) : (int * int * Style.style) list =
    let
      fun skipLine i =
        if i >= toOff then i
        else if String.sub (text, i) = #"\n" then i
        else skipLine (i + 1)
      fun skipBlock i =
        if i + 1 >= toOff then toOff
        else if String.sub (text, i) = #"*" andalso String.sub (text, i + 1) = #"/" then i + 2
        else skipBlock (i + 1)
      fun go (i, a) =
        if i >= toOff then a
        else
          let val ch = String.sub (text, i) in
            if ch = #"%" then
              let val stop = skipLine (i + 1) in
                go (stop, pushSpan (i, stop, "syn.comment", a))
              end
            else if ch = #"/" andalso i + 1 < toOff andalso String.sub (text, i + 1) = #"*" then
              let val stop = skipBlock (i + 2) in
                go (stop, pushSpan (i, stop, "syn.comment", a))
              end
            else go (i + 1, a)
          end
    in
      go (fromOff, acc)
    end

  fun highlightCommand (text : string) : (int * int * Style.style) list =
    let
      val n = String.size text
      fun skipWs i = if i < n andalso Char.isSpace (String.sub (text, i)) then skipWs (i + 1) else i
      fun skipNonWs i = if i < n andalso not (Char.isSpace (String.sub (text, i))) then skipNonWs (i + 1) else i
      val cmdStart = skipWs 0
      val cmdStop = skipNonWs cmdStart
      val acc0 = pushSpan (cmdStart, cmdStop, "syn.keyword", [])
      fun scanArgs (i, acc) =
        let val s = skipWs i in
          if s >= n then List.rev acc
          else
            let
              val e = skipNonWs s
              val w = String.substring (text, s, e - s)
              val role =
                if String.isPrefix "+" w orelse String.isPrefix "-" w then "syn.operator"
                else if CharVector.all Char.isDigit w then "syn.number"
                else "syn.type"
            in
              scanArgs (e, pushSpan (s, e, role, acc))
            end
        end
    in
      scanArgs (cmdStop, acc0)
    end

  fun highlight (sess : ReplSession.session) (text : string) : (int * int * Style.style) list =
    let
      val n = String.size text
    in
      if n = 0 then []
      else if ReplScan.isCommand text then highlightCommand text
      else
        let
          val pst = ReplSession.parserState sess
          val cfg = #lexer pst
          val ops = #ops pst
          val src = PlSource.text {file = "<repl>", bytes = text}
          val st0 = PlLexer.init src

          (* Collect tokens up to EOF or first SyntaxError. *)
          fun collect (st, acc) =
            let val (loc as {token, ...}, st') = PlLexer.nextToken (cfg, st) in
              case token of
                T.TokEof => (List.rev acc, NONE)
              | _ => collect (st', loc :: acc)
            end
            handle PlSource.SyntaxError {span, kind, ...} =>
              (List.rev acc, SOME (span, kind))

          val (toks, errOpt) = collect (st0, [])

          fun renderToks ([], prevStop, acc) =
                (case errOpt of
                   NONE => List.rev (scanComments (text, prevStop, n, acc))
                 | SOME (sp, kind) =>
                     let
                       val (ea, _) = spanRange (sp, n)
                       val acc1 = scanComments (text, prevStop, ea, acc)
                       val errRole =
                         if kind = "unterminated_comment" then "syn.comment"
                         else "syn.error"
                       val acc2 = pushSpan (ea, n, errRole, acc1)
                     in
                       List.rev acc2
                     end)
            | renderToks ({token, span} :: rest, prevStop, acc) =
                let
                  val (a, b) = spanRange (span, n)
                  val acc1 = scanComments (text, prevStop, a, acc)
                in
                  case (token, rest) of
                    (* Top-level `$Var` binding reference *)
                    (T.TokAtom ("$", false), {token = T.TokVar _, span = sp2} :: more) =>
                      let val (a2, b2) = spanRange (sp2, n) in
                        if a2 = b then
                          renderToks (more, b2, pushSpan (a, b2, "syn.constructor", acc1))
                        else
                          renderToks (rest, b, pushSpan (a, b, "syn.operator", acc1))
                      end
                    (* Module prefix `Mod:` *)
                  | (T.TokAtom (nm, false), {token = T.TokAtom (":", false), ...} :: _) =>
                      let val role = if isKeyword nm then "syn.keyword" else "syn.module" in
                        renderToks (rest, b, pushSpan (a, b, role, acc1))
                      end
                  | _ =>
                      let
                        val role =
                          case token of
                            T.TokVar "_" => "repl.hint"
                          | T.TokVar nm =>
                              if String.isPrefix "_" nm then "syn.tyvar" else "syn.type"
                          | T.TokInt _ => "syn.number"
                          | T.TokFloat _ => "syn.number"
                          | T.TokRat _ => "syn.number"
                          | T.TokString _ => "syn.string"
                          | T.TokDoubleQuoted _ => "syn.string"
                          | T.TokBackQuoted _ => "syn.string"
                          | T.TokAtom (_, true) => "syn.string"
                          | T.TokAtom (nm, false) =>
                              if isKeyword nm then "syn.keyword"
                              else if PlOp.isOperator (ops, nm) then "syn.operator"
                              else "syn.ident"
                          | T.TokEnd => "syn.keyword"
                          | T.TokComma => "syn.punct"
                          | T.TokBar => "syn.punct"
                          | T.TokOpen => "syn.punct"
                          | T.TokOpenCT => "syn.punct"
                          | T.TokClose => "syn.punct"
                          | T.TokOpenList => "syn.punct"
                          | T.TokCloseList => "syn.punct"
                          | T.TokOpenCurly => "syn.punct"
                          | T.TokOpenCurlyCT => "syn.punct"
                          | T.TokCloseCurly => "syn.punct"
                          | T.TokEof => "syn.punct"
                      in
                        renderToks (rest, b, pushSpan (a, b, role, acc1))
                      end
                end
        in
          renderToks (toks, 0, [])
        end
    end
end
