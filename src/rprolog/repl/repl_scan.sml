(* Multi-line Prolog full-stop `.` completeness scanner for the rprolog REPL
   (docs/plans/language/prolog-repl.md, M3).

   Determines whether an interactive input buffer is ready to submit on Enter
   using `PlLexer` directly so comments, quoted atoms, strings, `0'.`
   character-code literals, floats (`1.5`), and balanced `()`, `[]`, `{}`
   delimiters are handled identically to the Prolog parser. *)
structure ReplScan =
struct
  structure T = PlToken

  fun isCommand (text : string) : bool =
    let
      val sub = Substring.dropl Char.isSpace (Substring.full text)
    in
      Substring.size sub >= 2
      andalso Substring.sub (sub, 0) = #":"
      andalso Char.isAlpha (Substring.sub (sub, 1))
    end

  fun isComplete (cfg : PlLexer.config, text : string) : bool =
    if CharVector.all Char.isSpace text then true
    else if isCommand text then true
    else
      let
        val src = PlSource.text {file = "<repl>", bytes = text}
        val st0 = PlLexer.init src
        fun loop (st, parens, brackets, braces, count, endedAtTop) =
          let
            val ({token, ...}, st') = PlLexer.nextToken (cfg, st)
          in
            case token of
              T.TokEof => count > 0 andalso endedAtTop
            | T.TokOpen => loop (st', parens + 1, brackets, braces, count + 1, false)
            | T.TokOpenCT => loop (st', parens + 1, brackets, braces, count + 1, false)
            | T.TokClose => loop (st', parens - 1, brackets, braces, count + 1, false)
            | T.TokOpenList => loop (st', parens, brackets + 1, braces, count + 1, false)
            | T.TokCloseList => loop (st', parens, brackets - 1, braces, count + 1, false)
            | T.TokOpenCurly => loop (st', parens, brackets, braces + 1, count + 1, false)
            | T.TokOpenCurlyCT => loop (st', parens, brackets, braces + 1, count + 1, false)
            | T.TokCloseCurly => loop (st', parens, brackets, braces - 1, count + 1, false)
            | T.TokEnd =>
                let val atTop = parens <= 0 andalso brackets <= 0 andalso braces <= 0 in
                  loop (st', parens, brackets, braces, count + 1, atTop)
                end
            | _ => loop (st', parens, brackets, braces, count + 1, false)
          end
      in
        loop (st0, 0, 0, 0, 0, false)
        handle PlSource.SyntaxError {kind, ...} =>
          if String.isPrefix "unterminated" kind then false
          else true
      end
end
