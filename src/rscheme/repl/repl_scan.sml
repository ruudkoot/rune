(* Multi-line balanced S-expression completeness scanner for the rscheme REPL
   (docs/plans/language/scheme.md, M26).

   Determines whether an interactive input buffer is ready to submit on Enter
   using `ScmLexer` directly so strings, `;` line comments, nested `#|...|#`
   block comments, `#;` datum comments, `|...|` escaped symbols, `(...)` and
   R6RS `[...]` brackets, `#(...)`, `#u8(`/`#vu8(`, and prefix abbreviations
   are handled identically to the Scheme reader. *)
structure ReplScan =
struct
  structure L = ScmLexer

  fun splitCommand (text : string) : (string * string) option =
    let
      val sub = Substring.dropl Char.isSpace (Substring.full text)
      val sz = Substring.size sub
    in
      if sz >= 2 andalso Substring.sub (sub, 0) = #"," andalso Char.isAlpha (Substring.sub (sub, 1)) then
        let
          val (cmdSub, restSub) = Substring.splitl (fn c => not (Char.isSpace c)) sub
          val argSub = Substring.dropl Char.isSpace restSub
        in
          SOME (Substring.string cmdSub, Substring.string argSub)
        end
      else NONE
    end

  fun isCommand (text : string) : bool =
    Option.isSome (splitCommand text)

  fun isIncompleteLexMsg (msg : string) : bool =
    String.isPrefix "unterminated" msg
    orelse String.isPrefix "incomplete" msg
    orelse String.isPrefix "unexpected # at end" msg

  fun isSchemeComplete (cfg : ScmDialect.config, text : string) : bool =
    if CharVector.all Char.isSpace text then true
    else
      let
        val st0 = L.init (cfg, "<repl>", text)
        fun loop (st, depth, pendingPrefix) =
          let
            val ({kind, ...}, st') = L.nextToken st
          in
            case kind of
              L.TokEof => depth <= 0 andalso not pendingPrefix
            | L.TokLParen => loop (st', depth + 1, false)
            | L.TokLBrack => loop (st', depth + 1, false)
            | L.TokVecOpen => loop (st', depth + 1, false)
            | L.TokBytevecOpen => loop (st', depth + 1, false)
            | L.TokRParen =>
                if depth - 1 < 0 then true
                else loop (st', depth - 1, false)
            | L.TokRBrack =>
                if depth - 1 < 0 then true
                else loop (st', depth - 1, false)
            | L.TokQuote => loop (st', depth, true)
            | L.TokQuasiquote => loop (st', depth, true)
            | L.TokUnquote => loop (st', depth, true)
            | L.TokUnquoteSplicing => loop (st', depth, true)
            | L.TokSyntax => loop (st', depth, true)
            | L.TokQuasisyntax => loop (st', depth, true)
            | L.TokUnsyntax => loop (st', depth, true)
            | L.TokUnsyntaxSplicing => loop (st', depth, true)
            | L.TokDatumComment => loop (st', depth, true)
            | L.TokLabelDef _ => loop (st', depth, true)
            | L.TokDot => loop (st', depth, true)
            | _ => loop (st', depth, false)
          end
      in
        loop (st0, 0, false)
        handle L.LexError (_, msg) =>
          if isIncompleteLexMsg msg then false
          else true
      end

  fun isComplete (cfg : ScmDialect.config, text : string) : bool =
    if CharVector.all Char.isSpace text then true
    else
      case splitCommand text of
        SOME (cmd, rest) =>
          if cmd = ",expand" orelse cmd = ",expand1" orelse cmd = ",core"
             orelse cmd = ",time" orelse cmd = ",import"
          then
            if CharVector.all Char.isSpace rest then true
            else isSchemeComplete (cfg, rest)
          else true
      | NONE => isSchemeComplete (cfg, text)
end
