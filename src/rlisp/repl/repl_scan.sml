(* Common Lisp lexical and balanced-form scanner for the rlisp REPL
   (docs/plans/language/lisp.md, M29).

   Provides `,command` splitting, readtable-aware multi-line form completeness
   via `ClReader`, and CL-aware token scanning (`(...)`, `;`, `#|...|#`,
   `"..."`, `|...|`, `\`, `#(...)`, `#P"..."`, `#\...`, `#n=`/`#n#`) for syntax
   highlighting and matching-delimiter detection. *)
structure ReplScan =
struct
  structure R = ClReader

  datatype tok_kind =
      TokLParen
    | TokRParen
    | TokVecOpen
    | TokArrayOpen
    | TokBitVec
    | TokComment
    | TokString
    | TokPathname
    | TokChar
    | TokQuote
    | TokBackquote
    | TokUnquote
    | TokUnquoteSplicing
    | TokUnquoteNsplicing
    | TokDispatch
    | TokLabelDef
    | TokLabelRef
    | TokKeyword
    | TokNumber
    | TokSymbol of string
    | TokDot

  type token = {
    kind : tok_kind,
    start : int,
    stop : int,
    depth : int
  }

  fun splitCommand (text : string) : (string * string) option =
    let
      val sub = Substring.dropl Char.isSpace (Substring.full text)
      val sz = Substring.size sub
    in
      if sz >= 2 andalso Substring.sub (sub, 0) = #","
         andalso (Char.isAlpha (Substring.sub (sub, 1))
                  orelse Char.isDigit (Substring.sub (sub, 1)))
      then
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

  fun commandTakesForm (cmd : string) : bool =
    let val lc = String.map Char.toLower cmd in
      lc = ",macroexpand" orelse lc = ",macroexpand1" orelse lc = ",me" orelse lc = ",me1"
      orelse lc = ",expand" orelse lc = ",expand1" orelse lc = ",core"
      orelse lc = ",time" orelse lc = ",step" orelse lc = ",eval"
      orelse lc = ",describe" orelse lc = ",inspect" orelse lc = ",disassemble"
    end

  fun isComplete (cfg : R.config, text : string) : bool =
    if CharVector.all Char.isSpace text then true
    else
      case splitCommand text of
        SOME (cmd, rest) =>
          if commandTakesForm cmd then
            if CharVector.all Char.isSpace rest then true
            else R.isComplete (cfg, rest)
          else true
      | NONE => R.isComplete (cfg, text)

  fun isTerminatingMacro (c : char) : bool =
    c = #"(" orelse c = #")" orelse c = #"\"" orelse c = #";"
    orelse c = #"'" orelse c = #"`" orelse c = #","

  fun isDelim (c : char) : bool =
    Char.isSpace c orelse isTerminatingMacro c

  fun isDigitInBase (c : char, base : int) : bool =
    let
      val d =
        if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - 48)
        else if c >= #"A" andalso c <= #"Z" then SOME (Char.ord c - 55)
        else if c >= #"a" andalso c <= #"z" then SOME (Char.ord c - 87)
        else NONE
    in
      case d of
        SOME v => v < base
      | NONE => false
    end

  fun isDigits (s : string, a : int, b : int) : bool =
    b > a andalso
    let
      fun loop i = if i >= b then true else Char.isDigit (String.sub (s, i)) andalso loop (i + 1)
    in
      loop a
    end

  fun isExpMarker (c : char) : bool =
    let val lc = Char.toLower c in
      lc = #"e" orelse lc = #"s" orelse lc = #"f" orelse lc = #"d" orelse lc = #"l"
    end

  fun looksLikeNumber (s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else
        let
          val i0 =
            let val c0 = String.sub (s, 0) in
              if c0 = #"+" orelse c0 = #"-" then 1 else 0
            end
        in
          if i0 >= n then false
          else if String.sub (s, n - 1) = #"." then
            isDigits (s, i0, n - 1)
          else if isDigits (s, i0, n) then
            true
          else
            let
              fun findChar (ch, i) =
                if i >= n then NONE
                else if String.sub (s, i) = ch then SOME i
                else findChar (ch, i + 1)
            in
              case findChar (#"/", i0) of
                SOME sl => isDigits (s, i0, sl) andalso isDigits (s, sl + 1, n)
              | NONE =>
                  let
                    fun findExp i =
                      if i >= n then NONE
                      else if isExpMarker (String.sub (s, i)) then SOME i
                      else findExp (i + 1)
                    fun validFloatMantissa (a, b) =
                      if b <= a then false
                      else
                        case findChar (#".", a) of
                          NONE => isDigits (s, a, b)
                        | SOME dot =>
                            (dot > a orelse dot + 1 < b)
                            andalso (dot = a orelse isDigits (s, a, dot))
                            andalso (dot + 1 = b orelse isDigits (s, dot + 1, b))
                    fun validExp (a, b) =
                      if a >= b then false
                      else
                        let
                          val c = String.sub (s, a)
                          val j = if c = #"+" orelse c = #"-" then a + 1 else a
                        in
                          isDigits (s, j, b)
                        end
                  in
                    case findExp i0 of
                      SOME ei => validFloatMantissa (i0, ei) andalso validExp (ei + 1, n)
                    | NONE =>
                        case findChar (#".", i0) of
                          SOME dot =>
                            dot < n - 1
                            andalso (dot = i0 orelse isDigits (s, i0, dot))
                            andalso isDigits (s, dot + 1, n)
                        | NONE => false
                  end
            end
        end
    end

  fun scanTokensFrom (text : string, startOffset : int) : token list * (int * string) option =
    let
      val n = String.size text

      fun skipLine i =
        if i >= n then n
        else if String.sub (text, i) = #"\n" then i
        else skipLine (i + 1)

      fun skipBlockComment (i, nest) =
        if i + 1 >= n then (n, false)
        else
          let
            val c1 = String.sub (text, i)
            val c2 = String.sub (text, i + 1)
          in
            if c1 = #"|" andalso c2 = #"#" then
              if nest <= 1 then (i + 2, true)
              else skipBlockComment (i + 2, nest - 1)
            else if c1 = #"#" andalso c2 = #"|" then
              skipBlockComment (i + 2, nest + 1)
            else
              skipBlockComment (i + 1, nest)
          end

      fun scanString i =
        if i >= n then (n, false)
        else
          let val c = String.sub (text, i) in
            if c = #"\\" then
              if i + 1 < n then scanString (i + 2) else (n, false)
            else if c = #"\"" then (i + 1, true)
            else scanString (i + 1)
          end

      fun scanAtom (i, hadEscape, accCps) =
        if i >= n then (i, hadEscape, String.implode (List.rev accCps), true)
        else
          let val c = String.sub (text, i) in
            if isDelim c then (i, hadEscape, String.implode (List.rev accCps), true)
            else if c = #"\\" then
              if i + 1 < n then
                scanAtom (i + 2, true, String.sub (text, i + 1) :: accCps)
              else
                (n, true, String.implode (List.rev accCps), false)
            else if c = #"|" then
              let
                fun scanPipe (j, ps) =
                  if j >= n then (n, ps, false)
                  else
                    let val pc = String.sub (text, j) in
                      if pc = #"\\" then
                        if j + 1 < n then scanPipe (j + 2, String.sub (text, j + 1) :: ps)
                        else (n, ps, false)
                      else if pc = #"|" then (j + 1, ps, true)
                      else scanPipe (j + 1, pc :: ps)
                    end
                val (j', ps', ok) = scanPipe (i + 1, accCps)
              in
                if ok then scanAtom (j', true, ps')
                else (j', true, String.implode (List.rev ps'), false)
              end
            else
              scanAtom (i + 1, hadEscape, c :: accCps)
          end

      fun scanDigits (i) =
        if i < n andalso Char.isDigit (String.sub (text, i)) then scanDigits (i + 1)
        else i

      fun go (i, depth, acc, errOpt) =
        if i >= n then (List.rev acc, errOpt)
        else
          let val c = String.sub (text, i) in
            if Char.isSpace c then
              go (i + 1, depth, acc, errOpt)
            else if c = #";" then
              let val stop = skipLine (i + 1) in
                go (stop, depth, {kind = TokComment, start = i, stop = stop, depth = depth} :: acc, errOpt)
              end
            else if c = #"(" then
              go (i + 1, depth + 1, {kind = TokLParen, start = i, stop = i + 1, depth = depth} :: acc, errOpt)
            else if c = #")" then
              let val d' = depth - 1 in
                go (i + 1, Int.max (0, d'), {kind = TokRParen, start = i, stop = i + 1, depth = d'} :: acc, errOpt)
              end
            else if c = #"\"" then
              let
                val (stop, ok) = scanString (i + 1)
                val tok = {kind = TokString, start = i, stop = stop, depth = depth}
                val nextErr = if ok then errOpt else SOME (i, "unterminated string literal")
              in
                go (stop, depth, tok :: acc, nextErr)
              end
            else if c = #"'" then
              go (i + 1, depth, {kind = TokQuote, start = i, stop = i + 1, depth = depth} :: acc, errOpt)
            else if c = #"`" then
              go (i + 1, depth, {kind = TokBackquote, start = i, stop = i + 1, depth = depth} :: acc, errOpt)
            else if c = #"," then
              if i + 1 < n andalso String.sub (text, i + 1) = #"@" then
                go (i + 2, depth, {kind = TokUnquoteSplicing, start = i, stop = i + 2, depth = depth} :: acc, errOpt)
              else if i + 1 < n andalso String.sub (text, i + 1) = #"." then
                go (i + 2, depth, {kind = TokUnquoteNsplicing, start = i, stop = i + 2, depth = depth} :: acc, errOpt)
              else
                go (i + 1, depth, {kind = TokUnquote, start = i, stop = i + 1, depth = depth} :: acc, errOpt)
            else if c = #"#" then
              if i + 1 >= n then
                go (n, depth, {kind = TokDispatch, start = i, stop = n, depth = depth} :: acc,
                    SOME (i, "unexpected # at end of input"))
              else
                let
                  val j0 = scanDigits (i + 1)
                  val hasArg = j0 > i + 1
                in
                  if j0 >= n then
                    go (n, depth, {kind = TokDispatch, start = i, stop = n, depth = depth} :: acc,
                        SOME (i, "incomplete # dispatch macro"))
                  else
                    let
                      val subCh = String.sub (text, j0)
                      val upSub = Char.toUpper subCh
                    in
                      if not hasArg andalso subCh = #"|" then
                        let
                          val (stop, ok) = skipBlockComment (j0 + 1, 1)
                          val tok = {kind = TokComment, start = i, stop = stop, depth = depth}
                          val nextErr = if ok then errOpt else SOME (i, "unterminated block comment")
                        in
                          go (stop, depth, tok :: acc, nextErr)
                        end
                      else if subCh = #"(" then
                        go (j0 + 1, depth + 1,
                            {kind = TokVecOpen, start = i, stop = j0 + 1, depth = depth} :: acc, errOpt)
                      else if not hasArg andalso subCh = #"\\" then
                        if j0 + 1 >= n then
                          go (n, depth, {kind = TokChar, start = i, stop = n, depth = depth} :: acc,
                              SOME (i, "incomplete character literal"))
                        else
                          let
                            val firstCh = String.sub (text, j0 + 1)
                            fun scanCharName k =
                              if k >= n then k
                              else
                                let val ck = String.sub (text, k) in
                                  if isDelim ck orelse ck = #"\\" orelse ck = #"|" then k
                                  else scanCharName (k + 1)
                                end
                            val stop =
                              if isDelim firstCh then j0 + 2
                              else scanCharName (j0 + 2)
                          in
                            go (stop, depth, {kind = TokChar, start = i, stop = stop, depth = depth} :: acc, errOpt)
                          end
                      else if not hasArg andalso subCh = #"*" then
                        let
                          fun scanBits k =
                            if k < n andalso (String.sub (text, k) = #"0" orelse String.sub (text, k) = #"1")
                            then scanBits (k + 1)
                            else k
                          val stop = scanBits (j0 + 1)
                        in
                          go (stop, depth, {kind = TokBitVec, start = i, stop = stop, depth = depth} :: acc, errOpt)
                        end
                      else if not hasArg andalso upSub = #"P" andalso j0 + 1 < n andalso String.sub (text, j0 + 1) = #"\"" then
                        let
                          val (stop, ok) = scanString (j0 + 2)
                          val tok = {kind = TokPathname, start = i, stop = stop, depth = depth}
                          val nextErr = if ok then errOpt else SOME (i, "unterminated pathname literal")
                        in
                          go (stop, depth, tok :: acc, nextErr)
                        end
                      else if upSub = #"A" andalso j0 + 1 < n andalso String.sub (text, j0 + 1) = #"(" then
                        go (j0 + 2, depth + 1,
                            {kind = TokArrayOpen, start = i, stop = j0 + 2, depth = depth} :: acc, errOpt)
                      else if hasArg andalso subCh = #"=" then
                        go (j0 + 1, depth, {kind = TokLabelDef, start = i, stop = j0 + 1, depth = depth} :: acc, errOpt)
                      else if hasArg andalso subCh = #"#" then
                        go (j0 + 1, depth, {kind = TokLabelRef, start = i, stop = j0 + 1, depth = depth} :: acc, errOpt)
                      else if upSub = #"B" orelse upSub = #"O" orelse upSub = #"X" orelse upSub = #"R" then
                        let
                          val (stop, _, _, ok) = scanAtom (j0 + 1, false, [])
                          val nextErr = if ok then errOpt else SOME (i, "unterminated escape in numeric literal")
                        in
                          go (stop, depth, {kind = TokNumber, start = i, stop = stop, depth = depth} :: acc, nextErr)
                        end
                      else if subCh = #"'" orelse subCh = #":" orelse subCh = #"."
                              orelse subCh = #"+" orelse subCh = #"-"
                              orelse upSub = #"C" orelse upSub = #"S" orelse upSub = #"P" then
                        go (j0 + 1, depth, {kind = TokDispatch, start = i, stop = j0 + 1, depth = depth} :: acc, errOpt)
                      else
                        go (j0 + 1, depth, {kind = TokDispatch, start = i, stop = j0 + 1, depth = depth} :: acc, errOpt)
                    end
                end
            else
              let
                val (stop, hadEscape, atomText, ok) = scanAtom (i, false, [])
                val kind =
                  if not hadEscape andalso atomText = "." then TokDot
                  else if not hadEscape andalso looksLikeNumber atomText then TokNumber
                  else if String.size atomText >= 1 andalso String.sub (text, i) = #":" then TokKeyword
                  else TokSymbol atomText
                val nextErr = if ok then errOpt else SOME (i, "unterminated escape in symbol")
              in
                go (stop, depth, {kind = kind, start = i, stop = stop, depth = depth} :: acc, nextErr)
              end
          end
    in
      go (startOffset, 0, [], NONE)
    end

  fun tokenize (text : string) : token list * (int * string) option =
    scanTokensFrom (text, 0)

  fun matchingParen (text : string, cursor : int) : (int * int) option =
    let
      val (toks, _) = tokenize text
      fun isOpen k =
        case k of
          TokLParen => true
        | TokVecOpen => true
        | TokArrayOpen => true
        | _ => false
      fun openPos tok =
        case #kind tok of
          TokLParen => #start tok
        | _ => #stop tok - 1
      fun buildPairs ([], _, pairs) = pairs
        | buildPairs (t :: rest, stack, pairs) =
            if isOpen (#kind t) then
              buildPairs (rest, openPos t :: stack, pairs)
            else if #kind t = TokRParen then
              (case stack of
                 opOff :: sRest => buildPairs (rest, sRest, (opOff, #start t) :: pairs)
               | [] => buildPairs (rest, [], pairs))
            else
              buildPairs (rest, stack, pairs)
      val pairs = buildPairs (toks, [], [])
      fun matchesCursor (opOff, clOff) =
        cursor = opOff orelse cursor = opOff + 1 orelse cursor = clOff orelse cursor = clOff + 1
    in
      List.find matchesCursor pairs
    end
end
