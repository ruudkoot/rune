(* Token-level Scheme syntax highlighter for the rscheme REPL
   (docs/plans/language/scheme.md, D13 and M26).

   Tokenizes interactive input with `ScmLexer` and maps `,commands`, Scheme
   special forms and keywords, numbers, strings, characters, booleans,
   comments (`;` and nested `#|...|#`), datum comments (`#;`), `$n` result
   references, paren/bracket nesting depth, and lexer errors onto Rune's
   shared `Color` palette via `ReplFront.styleOf`. *)
structure ReplHighlight =
struct
  structure L = ScmLexer
  structure S = ScmSource

  val keywordList : string list = [
    "define", "define-syntax", "define-values", "define-library",
    "define-record-type", "define-condition-type", "define-enumeration",
    "library", "export", "import", "only", "except", "prefix", "rename",
    "for", "run", "expand", "meta",
    "lambda", "case-lambda", "if", "cond", "case", "when", "unless",
    "and", "or", "let", "let*", "letrec", "letrec*", "let-values",
    "let*-values", "let-syntax", "letrec-syntax", "syntax-rules",
    "syntax-case", "syntax", "quasisyntax", "unsyntax", "unsyntax-splicing",
    "with-syntax", "identifier-syntax", "begin", "do", "set!",
    "quote", "quasiquote", "unquote", "unquote-splicing",
    "delay", "delay-force", "parameterize", "guard", "with-exception-handler",
    "dynamic-wind", "values", "call-with-values", "call/cc",
    "call-with-current-continuation", "cond-expand", "include", "include-ci",
    "include-library-declarations", "else", "=>"
  ]

  val operatorList : string list = [
    "+", "-", "*", "/", "=", "<", ">", "<=", ">=",
    "eq?", "eqv?", "equal?", "not", "cons", "car", "cdr",
    "set-car!", "set-cdr!", "apply"
  ]

  fun isKeyword (nm : string) : bool =
    List.exists (fn k => k = nm) keywordList

  fun isOperator (nm : string) : bool =
    List.exists (fn k => k = nm) operatorList

  fun isResultRef (nm : string) : bool =
    String.size nm >= 2
    andalso String.sub (nm, 0) = #"$"
    andalso CharVector.all Char.isDigit (String.extract (nm, 1, NONE))

  fun spanRange (base : int, sp : S.span, len : int) : int * int =
    let
      val a = Int.max (base, Int.min (len, base + #offset (#start sp)))
      val b = Int.max (a, Int.min (len, base + #offset (#stop sp)))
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

  fun delimRole (depth : int) : string =
    if depth < 0 then "repl.bracket.bad"
    else
      case depth mod 4 of
        0 => "syn.punct"
      | 1 => "syn.type"
      | 2 => "syn.constructor"
      | _ => "syn.module"

  (* Scan raw whitespace/comment gap `[fromOff, toOff)` for `;...` line
     comments and nested `#| ... |#` block comments. *)
  fun scanComments (text : string, fromOff : int, toOff : int,
                    acc : (int * int * Style.style) list) : (int * int * Style.style) list =
    let
      fun skipLine i =
        if i >= toOff then i
        else if String.sub (text, i) = #"\n" then i
        else skipLine (i + 1)
      fun skipBlock (i, nest) =
        if i + 1 >= toOff then toOff
        else
          let
            val c1 = String.sub (text, i)
            val c2 = String.sub (text, i + 1)
          in
            if c1 = #"|" andalso c2 = #"#" then
              if nest <= 1 then i + 2 else skipBlock (i + 2, nest - 1)
            else if c1 = #"#" andalso c2 = #"|" then
              skipBlock (i + 2, nest + 1)
            else
              skipBlock (i + 1, nest)
          end
      fun go (i, a) =
        if i >= toOff then a
        else
          let val ch = String.sub (text, i) in
            if ch = #";" then
              let val stop = skipLine (i + 1) in
                go (stop, pushSpan (i, stop, "syn.comment", a))
              end
            else if ch = #"#" andalso i + 1 < toOff andalso String.sub (text, i + 1) = #"|" then
              let val stop = skipBlock (i + 2, 1) in
                go (stop, pushSpan (i, stop, "syn.comment", a))
              end
            else go (i + 1, a)
          end
    in
      go (fromOff, acc)
    end

  fun highlightScheme (cfg : ScmDialect.config, text : string, base : int, acc0 : (int * int * Style.style) list)
                      : (int * int * Style.style) list =
    let
      val subText = if base = 0 then text else String.extract (text, base, NONE)
      val totalLen = String.size text
      val st0 = L.init (cfg, "<repl>", subText)

      fun collect (st, acc) =
        let val (tok as {kind, ...}, st') = L.nextToken st in
          case kind of
            L.TokEof => (List.rev acc, NONE)
          | _ => collect (st', tok :: acc)
        end
        handle L.LexError (sp, msg) => (List.rev acc, SOME (sp, msg))

      val (toks, errOpt) = collect (st0, [])

      fun renderToks ([], prevStop, _ : int, acc) =
            (case errOpt of
               NONE => List.rev (scanComments (text, prevStop, totalLen, acc))
             | SOME (sp, msg) =>
                 let
                   val (ea, _) = spanRange (base, sp, totalLen)
                   val acc1 = scanComments (text, prevStop, ea, acc)
                   val errRole =
                     if String.isSubstring "block comment" msg then "syn.comment"
                     else if String.isSubstring "string" msg then "syn.string"
                     else "syn.error"
                   val acc2 = pushSpan (ea, totalLen, errRole, acc1)
                 in
                   List.rev acc2
                 end)
        | renderToks ({kind, span} :: rest, prevStop, depth, acc) =
            let
              val (a, b) = spanRange (base, span, totalLen)
              val acc1 = scanComments (text, prevStop, a, acc)
              val (role, nextDepth) =
                case kind of
                  L.TokLParen => (delimRole depth, depth + 1)
                | L.TokLBrack => (delimRole depth, depth + 1)
                | L.TokVecOpen => (delimRole depth, depth + 1)
                | L.TokBytevecOpen => (delimRole depth, depth + 1)
                | L.TokRParen =>
                    let val d' = depth - 1 in
                      (delimRole d', Int.max (0, d'))
                    end
                | L.TokRBrack =>
                    let val d' = depth - 1 in
                      (delimRole d', Int.max (0, d'))
                    end
                | L.TokDot => ("syn.punct", depth)
                | L.TokQuote => ("syn.operator", depth)
                | L.TokQuasiquote => ("syn.operator", depth)
                | L.TokUnquote => ("syn.operator", depth)
                | L.TokUnquoteSplicing => ("syn.operator", depth)
                | L.TokSyntax => ("syn.operator", depth)
                | L.TokQuasisyntax => ("syn.operator", depth)
                | L.TokUnsyntax => ("syn.operator", depth)
                | L.TokUnsyntaxSplicing => ("syn.operator", depth)
                | L.TokDatumComment => ("syn.comment", depth)
                | L.TokBool _ => ("syn.constructor", depth)
                | L.TokChar _ => ("syn.string", depth)
                | L.TokString _ => ("syn.string", depth)
                | L.TokNumber _ => ("syn.number", depth)
                | L.TokLabelDef _ => ("syn.tyvar", depth)
                | L.TokLabelRef _ => ("syn.tyvar", depth)
                | L.TokIdent nm =>
                    if isKeyword nm then ("syn.keyword", depth)
                    else if isResultRef nm then ("repl.name", depth)
                    else if isOperator nm then ("syn.operator", depth)
                    else ("syn.ident", depth)
                | L.TokEof => ("syn.punct", depth)
            in
              renderToks (rest, b, nextDepth, pushSpan (a, b, role, acc1))
            end
    in
      renderToks (toks, base, 0, acc0)
    end

  fun highlightCommand (cfg : ScmDialect.config, text : string) : (int * int * Style.style) list =
    let
      val n = String.size text
      fun skipWs i = if i < n andalso Char.isSpace (String.sub (text, i)) then skipWs (i + 1) else i
      fun skipNonWs i = if i < n andalso not (Char.isSpace (String.sub (text, i))) then skipNonWs (i + 1) else i
      val cmdStart = skipWs 0
      val cmdStop = skipNonWs cmdStart
      val cmd = String.substring (text, cmdStart, cmdStop - cmdStart)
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
                else if String.isPrefix "\"" w then "syn.string"
                else if CharVector.all Char.isDigit w then "syn.number"
                else "syn.type"
            in
              scanArgs (e, pushSpan (s, e, role, acc))
            end
        end
    in
      if cmd = ",expand" orelse cmd = ",expand1" orelse cmd = ",core"
         orelse cmd = ",time" orelse cmd = ",import"
      then
        let val argStart = skipWs cmdStop in
          if argStart >= n then List.rev acc0
          else highlightScheme (cfg, text, argStart, acc0)
        end
      else
        scanArgs (cmdStop, acc0)
    end

  fun highlight (sess : ReplSession.session) (text : string) : (int * int * Style.style) list =
    if String.size text = 0 then []
    else
      let val cfg = ReplSession.dialectConfig sess in
        if ReplScan.isCommand text then highlightCommand (cfg, text)
        else highlightScheme (cfg, text, 0, [])
      end
end
