(* Portable deterministic S-expression reader, writer, pretty-printer, and IR
   text codec primitives.

   Implements: SEXPR *)
structure Sexpr :> SEXPR =
struct
  datatype t =
      Atom of string
    | Str of string
    | List of t list

  datatype spanned =
      SAtom of SourcePos.span * string
    | SStr of SourcePos.span * string
    | SList of SourcePos.span * spanned list

  type config = {
    lineComment : char option,
    blockComment : (string * string) option,
    allowBrackets : bool,
    maxDepth : int,
    maxNodes : int,
    maxStringBytes : int
  }

  exception ParseError of SourcePos.span * string

  val defaultConfig : config = {
    lineComment = SOME #";",
    blockComment = NONE,
    allowBrackets = false,
    maxDepth = 1024,
    maxNodes = 1000000,
    maxStringBytes = 16777216
  }

  (* ---- Scalar text encoders & decoders ---- *)

  fun hexDigit (n : int) : char =
    if n < 10 then Char.chr (48 + n) else Char.chr (87 + n)

  fun pushEscapedString (buf : CharBuf.t, s : string) : unit =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let
            val ch = String.sub (s, i)
            val code = Char.ord ch
          in
            (case ch of
               #"\"" => CharBuf.pushString (buf, "\\\"")
             | #"\\" => CharBuf.pushString (buf, "\\\\")
             | #"\n" => CharBuf.pushString (buf, "\\n")
             | #"\r" => CharBuf.pushString (buf, "\\r")
             | #"\t" => CharBuf.pushString (buf, "\\t")
             | _ =>
                 if code < 32 orelse code = 127 then (
                   CharBuf.pushString (buf, "\\x");
                   CharBuf.pushChar (buf, hexDigit (code div 16));
                   CharBuf.pushChar (buf, hexDigit (code mod 16));
                   CharBuf.pushChar (buf, #";")
                 ) else
                   CharBuf.pushChar (buf, ch));
            loop (i + 1)
          end
    in
      CharBuf.pushChar (buf, #"\"");
      loop 0;
      CharBuf.pushChar (buf, #"\"")
    end

  fun pushIntInf (buf : CharBuf.t, z : IntInf.int) : unit =
    if IntInf.< (z, IntInf.fromInt 0) then (
      CharBuf.pushChar (buf, #"-");
      CharBuf.pushString (buf, IntInf.toString (IntInf.~ z))
    ) else
      CharBuf.pushString (buf, IntInf.toString z)

  fun pushInt (buf : CharBuf.t, n : int) : unit =
    if n < 0 then (
      CharBuf.pushChar (buf, #"-");
      CharBuf.pushString (buf, IntInf.toString (IntInf.~ (IntInf.fromInt n)))
    ) else
      CharBuf.pushString (buf, Int.toString n)

  fun pushReal (buf : CharBuf.t, r : real) : unit =
    if Real.isNan r then
      CharBuf.pushString (buf, "+nan.0")
    else if not (Real.isFinite r) then
      CharBuf.pushString (buf, if Real.signBit r then "-inf.0" else "+inf.0")
    else if Real.== (r, 0.0) then
      CharBuf.pushString (buf, if Real.signBit r then "-0.0" else "0.0")
    else
      let
        val txt = Real.fmt StringCvt.EXACT r
        val mapped = String.map (fn #"~" => #"-" | c => c) txt
      in
        CharBuf.pushString (buf, mapped)
      end

  fun decodeReal (s : string) : real option =
    case s of
      "+inf.0" => SOME Real.posInf
    | "-inf.0" => SOME Real.negInf
    | "+nan.0" => SOME (Real.posInf - Real.posInf)
    | "-0.0" => SOME (Real.copySign (0.0, ~1.0))
    | "0.0" => SOME 0.0
    | _ =>
        let
          val n = String.size s
        in
          if n = 0 then NONE
          else if Char.isSpace (String.sub (s, 0)) then NONE
          else if CharVector.exists (fn c => c = #"~") s then NONE
          else
            let
              val startIdx =
                let val c0 = String.sub (s, 0)
                in if c0 = #"+" orelse c0 = #"-" then 1 else 0 end
            in
              if startIdx >= n then NONE
              else
                let
                  val firstDigit = String.sub (s, startIdx)
                in
                  if not (Char.isDigit firstDigit orelse firstDigit = #".") then NONE
                  else
                    let
                      val s' = String.map (fn #"-" => #"~" | c => c) s
                    in
                      case Real.scan Substring.getc (Substring.full s') of
                        SOME (r, rest) =>
                          if Substring.isEmpty rest then
                            if Real.== (r, 0.0) andalso String.sub (s, 0) = #"-" then
                              SOME (Real.copySign (0.0, ~1.0))
                            else SOME r
                          else NONE
                      | NONE => NONE
                    end
                end
            end
        end

  (* ---- Formatters ---- *)

  fun pushSexpr (buf : CharBuf.t, root : t) : unit =
    let
      fun emit (x : t, stack : t list list) : unit =
        case x of
          Atom s => (CharBuf.pushString (buf, s); next stack)
        | Str s => (pushEscapedString (buf, s); next stack)
        | List [] => (CharBuf.pushString (buf, "()"); next stack)
        | List (y :: ys) => (
            CharBuf.pushChar (buf, #"(");
            emit (y, ys :: stack)
          )
      and next (stack : t list list) : unit =
        case stack of
          [] => ()
        | [] :: rest => (CharBuf.pushChar (buf, #")"); next rest)
        | (y :: ys) :: rest => (CharBuf.pushChar (buf, #" "); emit (y, ys :: rest))
    in
      emit (root, [])
    end

  fun toString (x : t) : string =
    let
      val buf = CharBuf.new 64
    in
      pushSexpr (buf, x);
      CharBuf.toString buf
    end

  fun toPretty (root : t) : unit Pretty.doc =
    let
      fun down (x : t, stack : (t list * unit Pretty.doc list) list) : unit Pretty.doc =
        case x of
          Atom s => up (Pretty.text s, stack)
        | Str s =>
            let
              val buf = CharBuf.new (String.size s + 2)
            in
              pushEscapedString (buf, s);
              up (Pretty.text (CharBuf.toString buf), stack)
            end
        | List [] => up (Pretty.text "()", stack)
        | List (y :: ys) => down (y, (ys, []) :: stack)
      and up (d : unit Pretty.doc, stack : (t list * unit Pretty.doc list) list) : unit Pretty.doc =
        case stack of
          [] => d
        | ([], accRev) :: rest =>
            let
              val doc =
                Pretty.sequence {opening = "(", closing = ")", separator = ""}
                  (List.rev (d :: accRev))
            in
              up (doc, rest)
            end
        | (y :: ys, accRev) :: rest =>
            down (y, (ys, d :: accRev) :: rest)
    in
      down (root, [])
    end

  (* ---- Span-preserving & bounded iterative parser ---- *)

  fun stripSpans (root : spanned) : t =
    let
      fun down (x : spanned, stack : (spanned list * t list) list) : t =
        case x of
          SAtom (_, s) => up (Atom s, stack)
        | SStr (_, s) => up (Str s, stack)
        | SList (_, []) => up (List [], stack)
        | SList (_, y :: ys) => down (y, (ys, []) :: stack)
      and up (v : t, stack : (spanned list * t list) list) : t =
        case stack of
          [] => v
        | ([], accRev) :: rest => up (List (List.rev (v :: accRev)), rest)
        | (y :: ys, accRev) :: rest => down (y, (ys, v :: accRev) :: rest)
    in
      down (root, [])
    end

  datatype frame =
      Frame of {
        closeChar : char,
        startIdx : int,
        startLine : int,
        startLineStart : int,
        startPos : SourcePos.pos,
        elemsRev : spanned list
      }

  fun parseCore (cfg : config) (source : string option) (src : string)
                (keepSpans : bool) (singleForm : bool) : spanned list =
    let
      val len = String.size src
      val lineComment = #lineComment cfg
      val blockComment =
        case #blockComment cfg of
          SOME (opn, cls) =>
            if String.size opn > 0 andalso String.size cls > 0 then SOME (opn, cls)
            else NONE
        | NONE => NONE
      val allowBrackets = #allowBrackets cfg
      val maxDepth = #maxDepth cfg
      val maxNodes = #maxNodes cfg
      val maxStringBytes = #maxStringBytes cfg

      (* Monotonic column cache so UTF-8 column computation is O(N) total across
         `parseSpannedWith` and zero-cost on happy-path unspanned parses. *)
      val cacheLineStart = ref 0
      val cacheIdx = ref 0
      val cacheCol = ref 1

      fun countScalars (fromIdx : int, toIdx : int, acc : int) : int =
        if fromIdx >= toIdx then acc
        else if Char.ord (String.sub (src, fromIdx)) < 128 then
          countScalars (fromIdx + 1, toIdx, acc + 1)
        else
          let
            val (_, w) = Utf8.next (src, fromIdx)
            val next = fromIdx + w
          in
            if next >= toIdx then acc + 1
            else countScalars (next, toIdx, acc + 1)
          end

      fun makePos (ln : int, lStart : int, idx : int) : SourcePos.pos =
        let
          val col =
            if lStart = !cacheLineStart andalso idx >= !cacheIdx then
              let
                val c = !cacheCol + countScalars (!cacheIdx, idx, 0)
              in
                cacheIdx := idx;
                cacheCol := c;
                c
              end
            else
              let
                val c = 1 + countScalars (lStart, idx, 0)
              in
                cacheLineStart := lStart;
                cacheIdx := idx;
                cacheCol := c;
                c
              end
        in
          {byteOffset = IntInf.fromInt idx, bitOffset = 0, line = ln, column = col}
        end

      fun makeSpan (ln1, ls1, i1, ln2, ls2, i2) : SourcePos.span =
        {source = source,
         startPos = makePos (ln1, ls1, i1),
         endPos = makePos (ln2, ls2, i2)}

      fun failAt (ln1, ls1, i1, ln2, ls2, i2, msg : string) : 'a =
        raise ParseError (makeSpan (ln1, ls1, i1, ln2, ls2, i2), msg)

      fun failHere (ln, ls, i, msg : string) : 'a =
        failAt (ln, ls, i, ln, ls, i, msg)

      fun isPrefixAt (i : int, pat : string) : bool =
        let
          val plen = String.size pat
          fun loop k =
            if k >= plen then true
            else if String.sub (src, i + k) <> String.sub (pat, k) then false
            else loop (k + 1)
        in
          i + plen <= len andalso loop 0
        end

      fun advanceNewline (i : int, ln : int, ls : int) : int * int * int =
        let
          val c = String.sub (src, i)
        in
          if c = #"\n" then (i + 1, ln + 1, i + 1)
          else if c = #"\r" then
            if i + 1 < len andalso String.sub (src, i + 1) = #"\n" then
              (i + 2, ln + 1, i + 2)
            else
              (i + 1, ln + 1, i + 1)
          else
            (i + 1, ln, ls)
        end

      fun skipLineComment (i : int, ln : int, ls : int) : int * int * int =
        if i >= len then (i, ln, ls)
        else
          let
            val c = String.sub (src, i)
          in
            if c = #"\n" orelse c = #"\r" then advanceNewline (i, ln, ls)
            else skipLineComment (i + 1, ln, ls)
          end

      fun advanceSpanBytes (i : int, ln : int, ls : int, stop : int) : int * int * int =
        if i >= stop then (i, ln, ls)
        else
          let
            val c = String.sub (src, i)
          in
            if c = #"\n" then advanceSpanBytes (i + 1, ln + 1, i + 1, stop)
            else if c = #"\r" then
              if i + 1 < stop andalso String.sub (src, i + 1) = #"\n" then
                advanceSpanBytes (i + 2, ln + 1, i + 2, stop)
              else
                advanceSpanBytes (i + 1, ln + 1, i + 1, stop)
            else
              advanceSpanBytes (i + 1, ln, ls, stop)
          end

      fun skipBlockComment (openLn : int, openLs : int, openIdx : int,
                            opn : string, cls : string,
                            i : int, ln : int, ls : int, depth : int) : int * int * int =
        if i >= len then
          failAt (openLn, openLs, openIdx, ln, ls, len, "unterminated block comment")
        else if isPrefixAt (i, cls) then
          let
            val (i', ln', ls') = advanceSpanBytes (i, ln, ls, i + String.size cls)
          in
            if depth <= 1 then (i', ln', ls')
            else skipBlockComment (openLn, openLs, openIdx, opn, cls, i', ln', ls', depth - 1)
          end
        else if opn <> cls andalso isPrefixAt (i, opn) then
          let
            val (i', ln', ls') = advanceSpanBytes (i, ln, ls, i + String.size opn)
          in
            skipBlockComment (openLn, openLs, openIdx, opn, cls, i', ln', ls', depth + 1)
          end
        else
          let
            val (i', ln', ls') = advanceNewline (i, ln, ls)
          in
            skipBlockComment (openLn, openLs, openIdx, opn, cls, i', ln', ls', depth)
          end

      fun skipWs (i : int, ln : int, ls : int) : int * int * int =
        if i >= len then (i, ln, ls)
        else
          let
            val c = String.sub (src, i)
          in
            if c = #"\n" orelse c = #"\r" then
              let val (i', ln', ls') = advanceNewline (i, ln, ls)
              in skipWs (i', ln', ls') end
            else if Char.isSpace c then
              skipWs (i + 1, ln, ls)
            else
              case blockComment of
                SOME (opn, cls) =>
                  if isPrefixAt (i, opn) then
                    let
                      val (i1, ln1, ls1) = advanceSpanBytes (i, ln, ls, i + String.size opn)
                      val (i', ln', ls') =
                        skipBlockComment (ln, ls, i, opn, cls, i1, ln1, ls1, 1)
                    in
                      skipWs (i', ln', ls')
                    end
                  else
                    (case lineComment of
                       SOME lc =>
                         if c = lc then
                           let val (i', ln', ls') = skipLineComment (i + 1, ln, ls)
                           in skipWs (i', ln', ls') end
                         else (i, ln, ls)
                     | NONE => (i, ln, ls))
              | NONE =>
                  (case lineComment of
                     SOME lc =>
                       if c = lc then
                         let val (i', ln', ls') = skipLineComment (i + 1, ln, ls)
                         in skipWs (i', ln', ls') end
                       else (i, ln, ls)
                   | NONE => (i, ln, ls))
          end

      fun hexVal (ln : int, ls : int, pos : int, c : char) : int =
        if c >= #"0" andalso c <= #"9" then Char.ord c - 48
        else if c >= #"a" andalso c <= #"f" then Char.ord c - 87
        else if c >= #"A" andalso c <= #"F" then Char.ord c - 55
        else failHere (ln, ls, pos, "invalid hex escape digit")

      fun readString (startLn : int, startLs : int, startIdx : int,
                      i0 : int, ln0 : int, ls0 : int) : string * int * int * int =
        let
          val _ =
            if maxStringBytes < 0 then
              failHere (startLn, startLs, startIdx, "string exceeds maxStringBytes limit")
            else ()
          val buf = CharBuf.newBounded {initial = Int.min (64, maxStringBytes), maxLen = maxStringBytes}
          fun pushC (ln, ls, pos, c : char) : unit =
            CharBuf.pushChar (buf, c)
            handle CharBuf.CapacityExceeded =>
              failAt (startLn, startLs, startIdx, ln, ls, pos, "string exceeds maxStringBytes limit")
          fun loop (i : int, ln : int, ls : int) : string * int * int * int =
            if i >= len then
              failAt (startLn, startLs, startIdx, ln, ls, len, "unterminated string literal")
            else
              let
                val c = String.sub (src, i)
              in
                if c = #"\"" then
                  (CharBuf.toString buf, i + 1, ln, ls)
                else if c = #"\\" then
                  if i + 1 >= len then
                    failHere (ln, ls, i, "unterminated string escape")
                  else
                    let
                      val e = String.sub (src, i + 1)
                    in
                      case e of
                        #"\"" => (pushC (ln, ls, i, #"\""); loop (i + 2, ln, ls))
                      | #"\\" => (pushC (ln, ls, i, #"\\"); loop (i + 2, ln, ls))
                      | #"n" => (pushC (ln, ls, i, #"\n"); loop (i + 2, ln, ls))
                      | #"r" => (pushC (ln, ls, i, #"\r"); loop (i + 2, ln, ls))
                      | #"t" => (pushC (ln, ls, i, #"\t"); loop (i + 2, ln, ls))
                      | #"x" =>
                          let
                            fun readHex (j : int, acc : int, digits : int) : int * int =
                              if j >= len then
                                failHere (ln, ls, i, "unterminated \\x escape")
                              else
                                let
                                  val hc = String.sub (src, j)
                                in
                                  if hc = #";" then
                                    if digits = 0 then failHere (ln, ls, i, "empty \\x escape")
                                    else (acc, j + 1)
                                  else
                                    let
                                      val d = hexVal (ln, ls, j, hc)
                                      val nextAcc = acc * 16 + d
                                    in
                                      if nextAcc > 255 then
                                        failHere (ln, ls, j, "\\x escape out of byte range")
                                      else
                                        readHex (j + 1, nextAcc, digits + 1)
                                    end
                                end
                            val (b, nextIdx) = readHex (i + 2, 0, 0)
                          in
                            pushC (ln, ls, i, Char.chr b);
                            loop (nextIdx, ln, ls)
                          end
                      | _ => failHere (ln, ls, i, "unknown string escape")
                    end
                else if c = #"\n" orelse c = #"\r" then
                  let
                    val (i', ln', ls') = advanceNewline (i, ln, ls)
                  in
                    pushC (ln, ls, i, c);
                    if i' = i + 2 then pushC (ln, ls, i + 1, #"\n") else ();
                    loop (i', ln', ls')
                  end
                else
                  (pushC (ln, ls, i, c); loop (i + 1, ln, ls))
              end
        in
          loop (i0, ln0, ls0)
        end

      fun isAtomStop (i : int) : bool =
        if i >= len then true
        else
          let
            val c = String.sub (src, i)
          in
            Char.isSpace c
            orelse c = #"(" orelse c = #")" orelse c = #"\""
            orelse (allowBrackets andalso (c = #"[" orelse c = #"]"))
            orelse (case lineComment of SOME lc => c = lc | NONE => false)
            orelse (case blockComment of SOME (opn, _) => isPrefixAt (i, opn) | NONE => false)
          end

      fun readAtomEnd (i : int) : int =
        if isAtomStop i then i else readAtomEnd (i + 1)

      val nodeCount = ref 0
      fun countNode (ln, ls, i) : unit =
        let
          val next = !nodeCount + 1
        in
          if next > maxNodes then
            failHere (ln, ls, i, "maximum node count exceeded")
          else
            nodeCount := next
        end

      fun mkAtom (ln1, ls1, i1, i2, s) : spanned =
        SAtom (if keepSpans then makeSpan (ln1, ls1, i1, ln1, ls1, i2) else SourcePos.emptySpan, s)

      fun mkStr (ln1, ls1, i1, ln2, ls2, i2, s) : spanned =
        SStr (if keepSpans then makeSpan (ln1, ls1, i1, ln2, ls2, i2) else SourcePos.emptySpan, s)

      fun mkList (startPos : SourcePos.pos, ln2 : int, ls2 : int, i2 : int, xs : spanned list) : spanned =
        SList (if keepSpans then
                 {source = source, startPos = startPos, endPos = makePos (ln2, ls2, i2)}
               else SourcePos.emptySpan,
               xs)

      fun parseLoop (i0 : int, ln0 : int, ls0 : int,
                     depth : int, stack : frame list,
                     topAcc : spanned list) : spanned list =
        let
          val (i, ln, ls) = skipWs (i0, ln0, ls0)
        in
          if i >= len then
            case stack of
              [] => List.rev topAcc
            | Frame {startIdx, startLine, startLineStart, ...} :: _ =>
                failAt (startLine, startLineStart, startIdx, ln, ls, len, "unterminated list")
          else if singleForm andalso List.null stack andalso not (List.null topAcc) then
            failHere (ln, ls, i, "trailing tokens after top-level form")
          else
            let
              val c = String.sub (src, i)
            in
              if c = #")" orelse (allowBrackets andalso c = #"]") then
                case stack of
                  [] => failHere (ln, ls, i, "unexpected closing delimiter")
                | Frame {closeChar, startPos, elemsRev, ...} :: restStack =>
                    if c <> closeChar then
                      failHere (ln, ls, i, "mismatched closing delimiter")
                    else
                      let
                        val iNext = i + 1
                        val node = mkList (startPos, ln, ls, iNext, List.rev elemsRev)
                      in
                        case restStack of
                          [] => parseLoop (iNext, ln, ls, 0, [], node :: topAcc)
                        | Frame f :: tail =>
                            let
                              val f' = Frame {
                                closeChar = #closeChar f,
                                startIdx = #startIdx f,
                                startLine = #startLine f,
                                startLineStart = #startLineStart f,
                                startPos = #startPos f,
                                elemsRev = node :: #elemsRev f
                              }
                            in
                              parseLoop (iNext, ln, ls, depth - 1, f' :: tail, topAcc)
                            end
                      end
              else if c = #"(" orelse (allowBrackets andalso c = #"[") then
                let
                  val _ =
                    if depth >= maxDepth then
                      failHere (ln, ls, i, "maximum nesting depth exceeded")
                    else ()
                  val _ = countNode (ln, ls, i)
                  val closeChar = if c = #"(" then #")" else #"]"
                  val startPos = if keepSpans then makePos (ln, ls, i) else SourcePos.start
                  val fr = Frame {
                    closeChar = closeChar,
                    startIdx = i,
                    startLine = ln,
                    startLineStart = ls,
                    startPos = startPos,
                    elemsRev = []
                  }
                in
                  parseLoop (i + 1, ln, ls, depth + 1, fr :: stack, topAcc)
                end
              else
                let
                  val _ =
                    if depth > maxDepth then
                      failHere (ln, ls, i, "maximum nesting depth exceeded")
                    else ()
                  val _ = countNode (ln, ls, i)
                  val (node, iNext, lnNext, lsNext) =
                    if c = #"\"" then
                      let
                        val (s, iEnd, lnEnd, lsEnd) = readString (ln, ls, i, i + 1, ln, ls)
                      in
                        (mkStr (ln, ls, i, lnEnd, lsEnd, iEnd, s), iEnd, lnEnd, lsEnd)
                      end
                    else
                      let
                        val iEnd = readAtomEnd (i + 1)
                        val s = String.substring (src, i, iEnd - i)
                      in
                        (mkAtom (ln, ls, i, iEnd, s), iEnd, ln, ls)
                      end
                in
                  case stack of
                    [] => parseLoop (iNext, lnNext, lsNext, 0, [], node :: topAcc)
                  | Frame f :: tail =>
                      let
                        val f' = Frame {
                          closeChar = #closeChar f,
                          startIdx = #startIdx f,
                          startLine = #startLine f,
                          startLineStart = #startLineStart f,
                          startPos = #startPos f,
                          elemsRev = node :: #elemsRev f
                        }
                      in
                        parseLoop (iNext, lnNext, lsNext, depth, f' :: tail, topAcc)
                      end
                end
            end
        end
    in
      parseLoop (0, 1, 0, 0, [], [])
    end

  fun parseSpannedWith (cfg : config) (source : string option) (src : string) : spanned =
    case parseCore cfg source src true true of
      [sx] => sx
    | _ => raise ParseError ({source = source, startPos = SourcePos.start, endPos = SourcePos.start},
                             "unexpected end of input")

  fun parseWith (cfg : config) (src : string) : t =
    case parseCore cfg NONE src false true of
      [sx] => stripSpans sx
    | _ => raise ParseError (SourcePos.emptySpan, "unexpected end of input")

  fun parse (src : string) : t = parseWith defaultConfig src

  fun parseAllWith (cfg : config) (src : string) : t list =
    List.map stripSpans (parseCore cfg NONE src false false)

  fun parseAll (src : string) : t list = parseAllWith defaultConfig src
end
