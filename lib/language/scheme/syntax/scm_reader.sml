(* Implements: SCM_READER *)
structure ScmReader :> SCM_READER =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure L = ScmLexer
  structure Da = ScmDatum

  exception ReadError of S.span * string

  fun formatError (sp : S.span, msg : string) : string =
    S.formatSpan sp ^ ": read error: " ^ msg

  (* ---- Exact & Clinger (1990) numeric conversion ---- *)

  fun asciiLower (c : char) : char =
    let val n = Char.ord c in
      if n >= 65 andalso n <= 90 then Char.chr (n + 32) else c
    end

  fun asciiLowerStr (s : string) : string =
    String.map asciiLower s

  fun digitValRadix (r : int, c : char) : int option =
    let val n = Char.ord c in
      if n >= 48 andalso n <= 57 then
        let val d = n - 48 in if d < r then SOME d else NONE end
      else if r = 16 andalso n >= 65 andalso n <= 70 then SOME (n - 55)
      else if r = 16 andalso n >= 97 andalso n <= 102 then SOME (n - 87)
      else NONE
    end

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z10 = IntInf.fromInt 10

  fun powIntInf (base : IntInf.int, exp : int) : IntInf.int =
    if exp <= 0 then z1
    else
      let
        fun loop (b, e, acc) =
          if e = 0 then acc
          else if e mod 2 = 1 then loop (IntInf.* (b, b), e div 2, IntInf.* (acc, b))
          else loop (IntInf.* (b, b), e div 2, acc)
      in
        loop (base, exp, z1)
      end

  fun parseIntDigits (r : int, ds : int list) : IntInf.int =
    let
      val radix = case r of 2 => StringCvt.BIN | 8 => StringCvt.OCT | 16 => StringCvt.HEX | _ => StringCvt.DEC
      fun next [] = NONE
        | next (d :: rest) = SOME (String.sub ("0123456789abcdef", d), rest)
    in
      case IntInf.scan radix next ds of SOME (n, _) => n | NONE => z0
    end

  fun stripLeadingZeros (0 :: rest) = stripLeadingZeros rest
    | stripLeadingZeros xs = xs

  fun stripTrailingZerosWithExp (ds : int list, exp : int) : int list * int =
    let
      fun drop ([], e) = ([], e)
        | drop (0 :: rest, e) = drop (rest, e + 1)
        | drop (xs, e) = (xs, e)
      val (revKept, newExp) = drop (List.rev ds, exp)
    in
      (List.rev revKept, newExp)
    end

  fun decimalToReal (isNeg : bool, digits0 : int list, exp0 : int) : real =
    let
      val digits1 = stripLeadingZeros digits0
      val (digits, exp10) = stripTrailingZerosWithExp (digits1, exp0)
    in
      case digits of
        [] => if isNeg then Real.~ 0.0 else 0.0
      | _ =>
          let
            val dlen = List.length digits
            val approxLog10 = dlen + exp10
          in
            if approxLog10 > 315 then
              if isNeg then Real.negInf else Real.posInf
            else if approxLog10 < ~330 then
              if isNeg then Real.~ 0.0 else 0.0
            else
              let
                val (keptDigits, finalExp) =
                  if dlen <= 800 then (digits, exp10)
                  else
                    let
                      val head800 = List.take (digits, 800)
                      val tailRest = List.drop (digits, 800)
                      val hasNonZero = List.exists (fn d => d <> 0) tailRest
                    in
                      if hasNonZero then
                        (head800 @ [1], exp10 + (dlen - 801))
                      else
                        (head800, exp10 + (dlen - 800))
                    end
                val m = parseIntDigits (10, keptDigits)
                val sm = if isNeg then IntInf.~ m else m
                val rat =
                  if finalExp >= 0 then
                    Rational.fromIntInf (IntInf.* (sm, powIntInf (z10, finalExp)))
                  else
                    Rational.make (sm, powIntInf (z10, ~finalExp))
                val r = Rational.toReal rat
              in
                if Real.== (r, 0.0) andalso isNeg then Real.~ 0.0 else r
              end
          end
    end

  fun realLitToReal (Da.LitInexact r) = r
    | realLitToReal (Da.LitExact (Da.ExInt n)) = Rational.toReal (Rational.fromIntInf n)
    | realLitToReal (Da.LitExact (Da.ExRat (p, q))) = Rational.toReal (Rational.make (p, q))

  fun makeExactRat (p : IntInf.int, q : IntInf.int) : Da.real_lit =
    let val rat = Rational.make (p, q) in
      if Rational.isInt rat then Da.LitExact (Da.ExInt (Rational.num rat))
      else Da.LitExact (Da.ExRat (Rational.num rat, Rational.den rat))
    end

  fun makePosNan () : real =
    Real.copySign (Real.posInf - Real.posInf, 1.0)

  fun makeNegNan () : real =
    Real.copySign (Real.posInf - Real.posInf, ~1.0)

  datatype num_res = NumOk of Da.num_lit | NumErr of string

  fun parseNumberDetail (std : D.std, s : string) : num_res =
    let
      val n = String.size s
      val allowHash = not (std = D.R6rs orelse std = D.R7rsSmall)
      val allowInfnan = D.supportsInfnan std
      val allowWidth = (std = D.R6rs)

      fun charAt i = String.sub (s, i)

      datatype 'a res = Ok of 'a | Err of string

      fun parsePrefix (i, radixOpt, exactOpt, count) =
        if count < 2 andalso i + 1 < n andalso charAt i = #"#" then
          let val c = asciiLower (charAt (i + 1)) in
            if c = #"e" orelse c = #"i" then
              case exactOpt of
                NONE => parsePrefix (i + 2, radixOpt, SOME (c = #"e"), count + 1)
              | SOME _ => Err "duplicate exactness prefix"
            else if c = #"b" then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 2, exactOpt, count + 1) | SOME _ => Err "duplicate radix prefix"
            else if c = #"o" then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 8, exactOpt, count + 1) | SOME _ => Err "duplicate radix prefix"
            else if c = #"d" then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 10, exactOpt, count + 1) | SOME _ => Err "duplicate radix prefix"
            else if c = #"x" then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 16, exactOpt, count + 1) | SOME _ => Err "duplicate radix prefix"
            else Err ("invalid number prefix #" ^ String.str c)
          end
        else Ok (i, Option.getOpt (radixOpt, 10), exactOpt)

      fun scanDigitsList (r, i, acc) =
        if i < n then
          case digitValRadix (r, charAt i) of
            SOME d => scanDigitsList (r, i + 1, d :: acc)
          | NONE => (List.rev acc, i)
        else (List.rev acc, i)

      fun scanHashZeros (i, acc, count) =
        if allowHash andalso i < n andalso charAt i = #"#" then
          scanHashZeros (i + 1, 0 :: acc, count + 1)
        else (acc, count, i)

      fun skipWidth i =
        if allowWidth andalso i < n andalso charAt i = #"|" then
          let val (ds, j) = scanDigitsList (10, i + 1, []) in
            if null ds then Err "empty mantissa width"
            else Ok j
          end
        else Ok i

      fun parseExpSuffix i =
        if i < n andalso
           (let val c = asciiLower (charAt i) in
              c = #"e" orelse c = #"s" orelse c = #"f" orelse c = #"d" orelse c = #"l"
            end)
        then
          let
            val (negExp, j) =
              if i + 1 < n andalso charAt (i + 1) = #"+" then (false, i + 2)
              else if i + 1 < n andalso charAt (i + 1) = #"-" then (true, i + 2)
              else (false, i + 1)
            val (ds, k) = scanDigitsList (10, j, [])
          in
            if null ds then Err "missing digits in exponent"
            else
              let
                val v = parseIntDigits (10, ds)
                val maxExp = IntInf.fromInt 10000000
                val ev =
                  if IntInf.> (v, maxExp) then 10000000
                  else IntInf.toInt v
              in
                Ok (SOME (if negExp then ~ev else ev), k)
              end
          end
        else Ok (NONE, i)

      fun parseInfnanAt (i, exactOpt) =
        if not allowInfnan then NONE
        else if i + 6 <= n then
          let val sub = asciiLowerStr (String.substring (s, i, 6)) in
            if sub = "+inf.0" orelse sub = "-inf.0" orelse sub = "+nan.0" orelse sub = "-nan.0" then
              if exactOpt = SOME true then
                SOME (Err "cannot convert non-finite number to exact", i + 6)
              else if sub = "+inf.0" then SOME (Ok (Da.LitInexact Real.posInf), i + 6)
              else if sub = "-inf.0" then SOME (Ok (Da.LitInexact Real.negInf), i + 6)
              else if sub = "+nan.0" then SOME (Ok (Da.LitInexact (makePosNan ())), i + 6)
              else SOME (Ok (Da.LitInexact (makeNegNan ())), i + 6)
            else NONE
          end
        else NONE

      fun convertDecimal (isNeg, digits, exp10, exactOpt) =
        case exactOpt of
          SOME true =>
            let
              val (stripped, adjExp) = stripTrailingZerosWithExp (stripLeadingZeros digits, exp10)
            in
              case stripped of
                [] => Ok (Da.LitExact (Da.ExInt z0))
              | _ =>
                  if adjExp > 100000 orelse adjExp < ~100000 then
                    Err "exact decimal exponent out of range"
                  else
                    let
                      val m = parseIntDigits (10, stripped)
                      val sm = if isNeg then IntInf.~ m else m
                    in
                      if adjExp >= 0 then
                        Ok (Da.LitExact (Da.ExInt (IntInf.* (sm, powIntInf (z10, adjExp)))))
                      else
                        Ok (makeExactRat (sm, powIntInf (z10, ~adjExp)))
                    end
            end
        | _ => Ok (Da.LitInexact (decimalToReal (isNeg, digits, exp10)))

      fun parseURealAt (r, isNeg, i, exactOpt) =
        if i >= n then Err "unexpected end of number"
        else if charAt i = #"." then
          if r <> 10 then Err "decimal point only allowed in base 10"
          else
            let val (fds, j) = scanDigitsList (10, i + 1, []) in
              if null fds then Err "decimal point requires digits"
              else
                let val (fdsWithHash, _, k) = scanHashZeros (j, List.rev fds, 0)
                    val allFrac = List.rev fdsWithHash
                in
                  case parseExpSuffix k of
                    Err e => Err e
                  | Ok (expOpt, m) =>
                      (case skipWidth m of
                         Err e => Err e
                       | Ok endPos =>
                           let val exp10 = Option.getOpt (expOpt, 0) - List.length allFrac in
                             case convertDecimal (isNeg, allFrac, exp10, exactOpt) of
                               Err e => Err e
                             | Ok rl => Ok (rl, endPos)
                           end)
                end
            end
        else
          let val (ids0, j) = scanDigitsList (r, i, []) in
            if null ids0 then Err "expected digits in number"
            else
              let val (idsWithHash, hashCnt, k) = scanHashZeros (j, List.rev ids0, 0)
                  val ids = List.rev idsWithHash
                  val hadHash = hashCnt > 0
              in
                if k < n andalso charAt k = #"/" then
                  let
                    val (dds0, d1) = scanDigitsList (r, k + 1, [])
                  in
                    if null dds0 then Err "missing denominator digits"
                    else
                      let
                        val (ddsWithHash, dHashCnt, endPos) = scanHashZeros (d1, List.rev dds0, 0)
                        val dds = List.rev ddsWithHash
                        val numVal = parseIntDigits (r, ids)
                        val sNum = if isNeg then IntInf.~ numVal else numVal
                        val denVal = parseIntDigits (r, dds)
                      in
                        if IntInf.compare (denVal, z0) = EQUAL then
                          Err "division by zero in rational literal"
                        else if (hadHash orelse dHashCnt > 0) andalso exactOpt <> SOME true then
                          let val rv = Rational.toReal (Rational.make (sNum, denVal)) in
                            Ok (Da.LitInexact (if Real.== (rv, 0.0) andalso isNeg then Real.~ 0.0 else rv), endPos)
                          end
                        else if exactOpt = SOME false then
                          let val rv = Rational.toReal (Rational.make (sNum, denVal)) in
                            Ok (Da.LitInexact (if Real.== (rv, 0.0) andalso isNeg then Real.~ 0.0 else rv), endPos)
                          end
                        else
                          Ok (makeExactRat (sNum, denVal), endPos)
                      end
                  end
                else if k < n andalso charAt k = #"." then
                  if r <> 10 then Err "decimal point only allowed in base 10"
                  else
                    let
                      val (fds0, d1) = if hadHash then ([], k + 1) else scanDigitsList (10, k + 1, [])
                      val (fdsWithHash, _, h1) = scanHashZeros (d1, List.rev fds0, 0)
                      val fds = List.rev fdsWithHash
                    in
                      case parseExpSuffix h1 of
                        Err e => Err e
                      | Ok (expOpt, m) =>
                          (case skipWidth m of
                             Err e => Err e
                           | Ok endPos =>
                               let val exp10 = Option.getOpt (expOpt, 0) - List.length fds in
                                 case convertDecimal (isNeg, ids @ fds, exp10, exactOpt) of
                                   Err e => Err e
                                 | Ok rl => Ok (rl, endPos)
                               end)
                    end
                else if k < n andalso
                        (let val c = asciiLower (charAt k) in
                           c = #"e" orelse c = #"s" orelse c = #"f" orelse c = #"d" orelse c = #"l"
                         end)
                then
                  if r <> 10 then Err "exponent suffix only allowed in base 10"
                  else
                    (case parseExpSuffix k of
                       Err e => Err e
                     | Ok (expOpt, m) =>
                         (case skipWidth m of
                            Err e => Err e
                          | Ok endPos =>
                              let val exp10 = Option.getOpt (expOpt, 0) in
                                case convertDecimal (isNeg, ids, exp10, exactOpt) of
                                  Err e => Err e
                                | Ok rl => Ok (rl, endPos)
                              end))
                else if allowWidth andalso k < n andalso charAt k = #"|" then
                  if r <> 10 then Err "mantissa width only allowed in base 10"
                  else
                    (case skipWidth k of
                       Err e => Err e
                     | Ok endPos =>
                         case convertDecimal (isNeg, ids, 0, exactOpt) of
                           Err e => Err e
                         | Ok rl => Ok (rl, endPos))
                else
                  let
                    val iv = parseIntDigits (r, ids)
                    val sv = if isNeg then IntInf.~ iv else iv
                  in
                    if exactOpt = SOME false orelse (hadHash andalso exactOpt <> SOME true) then
                      let val rv = Rational.toReal (Rational.fromIntInf sv) in
                        Ok (Da.LitInexact (if Real.== (rv, 0.0) andalso isNeg then Real.~ 0.0 else rv), k)
                      end
                    else
                      Ok (Da.LitExact (Da.ExInt sv), k)
                  end
              end
          end

      fun parseRealAt (r, i, exactOpt) =
        case parseInfnanAt (i, exactOpt) of
          SOME (Err e, _) => Err e
        | SOME (Ok rl, j) => Ok (rl, true, j)
        | NONE =>
            let
              val (hasSign, isNeg, j) =
                if i < n andalso charAt i = #"+" then (true, false, i + 1)
                else if i < n andalso charAt i = #"-" then (true, true, i + 1)
                else (false, false, i)
            in
              case parseURealAt (r, isNeg, j, exactOpt) of
                Ok (rl, k) => Ok (rl, hasSign, k)
              | Err e => Err e
            end

      fun isExactZero (Da.LitExact (Da.ExInt v)) = IntInf.compare (v, z0) = EQUAL
        | isExactZero _ = false

      fun finishComplex (re : Da.real_lit, im : Da.real_lit) : Da.num_lit =
        if isExactZero im then Da.LitReal re
        else Da.LitComp (re, im)

      fun zeroReal exactOpt =
        if exactOpt = SOME false then Da.LitInexact 0.0 else Da.LitExact (Da.ExInt z0)

      fun unitIm (isNeg, exactOpt) =
        let val v = if isNeg then IntInf.fromInt ~1 else z1 in
          if exactOpt = SOME false then Da.LitInexact (if isNeg then ~1.0 else 1.0)
          else Da.LitExact (Da.ExInt v)
        end
    in
      case parsePrefix (0, NONE, NONE, 0) of
        Err e => NumErr e
      | Ok (start, r, exactOpt) =>
          if start >= n then NumErr "empty number"
          else if start + 2 = n andalso (charAt start = #"+" orelse charAt start = #"-") andalso
                  asciiLower (charAt (start + 1)) = #"i" then
            NumOk (finishComplex (zeroReal exactOpt, unitIm (charAt start = #"-", exactOpt)))
          else
            case parseRealAt (r, start, exactOpt) of
              Err e => NumErr e
            | Ok (re, hasSign, j) =>
                if j = n then
                  NumOk (Da.LitReal re)
                else if asciiLower (charAt j) = #"i" andalso j + 1 = n then
                  if hasSign then NumOk (finishComplex (zeroReal exactOpt, re))
                  else NumErr "imaginary number must start with + or -"
                else if charAt j = #"@" then
                  (case parseRealAt (r, j + 1, exactOpt) of
                     Err e => NumErr e
                   | Ok (theta, _, k) =>
                       if k <> n then NumErr "trailing characters in polar complex number"
                       else if isExactZero re andalso Real.isFinite (realLitToReal theta) then
                         NumOk (Da.LitReal (zeroReal exactOpt))
                       else if isExactZero theta andalso Real.isFinite (realLitToReal re) then
                         NumOk (Da.LitReal (if exactOpt = SOME false then Da.LitInexact (realLitToReal re) else re))
                       else
                         let
                           val z = Complex.polar (realLitToReal re, realLitToReal theta)
                         in
                           if exactOpt = SOME true then
                             case (Rational.fromRealExact (#re z), Rational.fromRealExact (#im z)) of
                               (SOME rx, SOME ix) =>
                                 NumOk (finishComplex
                                          (makeExactRat (Rational.num rx, Rational.den rx),
                                           makeExactRat (Rational.num ix, Rational.den ix)))
                             | _ => NumErr "cannot convert non-finite polar number to exact"
                           else
                             NumOk (Da.LitComp (Da.LitInexact (#re z), Da.LitInexact (#im z)))
                         end)
                else if (charAt j = #"+" orelse charAt j = #"-") andalso
                        asciiLower (charAt (n - 1)) = #"i" then
                  if j + 2 = n then
                    NumOk (finishComplex (re, unitIm (charAt j = #"-", exactOpt)))
                  else
                    case parseInfnanAt (j, exactOpt) of
                      SOME (Err e, _) => NumErr e
                    | SOME (Ok im, k) =>
                        if k = n - 1 then NumOk (finishComplex (re, im))
                        else NumErr "invalid complex imaginary part"
                    | NONE =>
                        (case parseURealAt (r, charAt j = #"-", j + 1, exactOpt) of
                           Err e => NumErr e
                         | Ok (im, k) =>
                             if k = n - 1 then NumOk (finishComplex (re, im))
                             else NumErr "invalid complex imaginary part")
                else NumErr "invalid number syntax"
    end

  fun parseNumber (std : D.std, s : string) : Da.num_lit option =
    if not (L.isValidNumber (std, s)) then NONE
    else
      case parseNumberDetail (std, s) of
        NumOk v => SOME v
      | NumErr _ => NONE

  (* ---- Stream and datum parsing ---- *)

  type stream = {
    cfg : D.config,
    lex : L.state
  }

  fun openString (cfg : D.config, file : string, src : string) : stream =
    {cfg = cfg, lex = L.init (cfg, file, src)}

  fun openInStream (cfg : D.config, file : string, ins : TextIO.instream) : stream =
    openString (cfg, file, TextIO.inputAll ins)

  type label_info = {open_ : bool}

  type reader_ctx = {
    cfg : D.config,
    labels : label_info IntMap.map,
    unwrapped : IntSet.set
  }

  fun lexNext (lex : L.state) : L.token * L.state =
    L.nextToken lex
    handle L.LexError (sp, msg) => raise ReadError (sp, msg)

  fun nextTokSkipping (cfg : D.config, labels : label_info IntMap.map, lex : L.state) : L.token * L.state =
    let
      val (tok, lex1) = lexNext lex
    in
      case #kind tok of
        L.TokDatumComment =>
          let
            val (_, lex2, _) = readExpr ({cfg = cfg, labels = labels, unwrapped = IntSet.empty}, lex1, #span tok)
          in
            nextTokSkipping (cfg, labels, lex2)
          end
      | _ => (tok, lex1)
    end

  and readExpr (ctx : reader_ctx, lex : L.state, commentAnchor : S.span)
    : Da.spanned * L.state * label_info IntMap.map =
    let
      val (tok, lex1) = nextTokSkipping (#cfg ctx, #labels ctx, lex)
    in
      readAfterTok (ctx, tok, lex1, commentAnchor)
    end

  and readAfterTok (ctx : reader_ctx, tok : L.token, lex1 : L.state, commentAnchor : S.span)
    : Da.spanned * L.state * label_info IntMap.map =
    let
      val sp = #span tok
      val std = #std (#cfg ctx)

      fun sym (name : string, s : S.span) : Da.spanned =
        Da.Spanned (Da.SSym name, s)

      fun readAbbrev (kw : string) =
        let
          val subCtx = {cfg = #cfg ctx, labels = #labels ctx, unwrapped = IntSet.empty}
          val (body, lex2, labels2) = readExpr (subCtx, lex1, sp)
          val fullSp = S.join (sp, Da.spanOf body)
          val tail = Da.Spanned (Da.SPair (body, Da.Spanned (Da.SNull, fullSp)), fullSp)
          val pair = Da.Spanned (Da.SPair (sym (kw, sp), tail), fullSp)
        in
          (pair, lex2, labels2)
        end
    in
      case #kind tok of
        L.TokEof => raise ReadError (sp, "unexpected end of input")
      | L.TokRParen => raise ReadError (sp, "unexpected closing parenthesis )")
      | L.TokRBrack => raise ReadError (sp, "unexpected closing bracket ]")
      | L.TokDot => raise ReadError (sp, "unexpected dot .")
      | L.TokBool b => (Da.Spanned (Da.SBool b, sp), lex1, #labels ctx)
      | L.TokChar c => (Da.Spanned (Da.SChar c, sp), lex1, #labels ctx)
      | L.TokString s => (Da.Spanned (Da.SStr s, sp), lex1, #labels ctx)
      | L.TokIdent s => (Da.Spanned (Da.SSym s, sp), lex1, #labels ctx)
      | L.TokNumber raw =>
          (case parseNumberDetail (std, raw) of
             NumOk num => (Da.Spanned (Da.SNum num, sp), lex1, #labels ctx)
           | NumErr msg => raise ReadError (sp, msg))
      | L.TokQuote => readAbbrev "quote"
      | L.TokQuasiquote => readAbbrev "quasiquote"
      | L.TokUnquote => readAbbrev "unquote"
      | L.TokUnquoteSplicing => readAbbrev "unquote-splicing"
      | L.TokSyntax => readAbbrev "syntax"
      | L.TokQuasisyntax => readAbbrev "quasisyntax"
      | L.TokUnsyntax => readAbbrev "unsyntax"
      | L.TokUnsyntaxSplicing => readAbbrev "unsyntax-splicing"
      | L.TokLParen => readList (ctx, lex1, sp, false)
      | L.TokLBrack => readList (ctx, lex1, sp, true)
      | L.TokVecOpen => readVector (ctx, lex1, sp)
      | L.TokBytevecOpen => readBytevec (ctx, lex1, sp)
      | L.TokLabelDef id =>
          if IntMap.member (#labels ctx, id) then
            raise ReadError (sp, "duplicate datum label #" ^ Int.toString id ^ "=")
          else
            let
              val labels1 = IntMap.insert (#labels ctx, id, {open_ = true})
              val unwr1 = IntSet.add (#unwrapped ctx, id)
              val subCtx = {cfg = #cfg ctx, labels = labels1, unwrapped = unwr1}
              val (body, lex2, labels2) = readExpr (subCtx, lex1, sp)
              val labels3 = IntMap.insert (labels2, id, {open_ = false})
              val fullSp = S.join (sp, Da.spanOf body)
            in
              (Da.Spanned (Da.SLabelDef (id, body), fullSp), lex2, labels3)
            end
      | L.TokLabelRef id =>
          if not (IntMap.member (#labels ctx, id)) then
            raise ReadError (sp, "undefined or forward datum label #" ^ Int.toString id ^ "#")
          else if IntSet.member (#unwrapped ctx, id) then
            raise ReadError (sp, "self-referential datum label #" ^ Int.toString id ^ "#")
          else
            (Da.Spanned (Da.SLabelRef id, sp), lex1, #labels ctx)
      | L.TokDatumComment =>
          (* Already consumed by nextTokSkipping, unreachable *)
          raise ReadError (commentAnchor, "internal reader error")
    end

  and readList (ctx : reader_ctx, lex : L.state, openSp : S.span, isBrack : bool)
    : Da.spanned * L.state * label_info IntMap.map =
    let
      val closeName = if isBrack then "]" else ")"
      fun isMatchingClose L.TokRBrack = isBrack
        | isMatchingClose L.TokRParen = not isBrack
        | isMatchingClose _ = false
      fun isWrongClose L.TokRBrack = not isBrack
        | isWrongClose L.TokRParen = isBrack
        | isWrongClose _ = false

      fun loop (lexCur, labelsCur, acc) =
        let
          val (tok, lex1) = nextTokSkipping (#cfg ctx, labelsCur, lexCur)
          val sp = #span tok
        in
          if isMatchingClose (#kind tok) then
            let
              val fullSp = S.join (openSp, sp)
              val listNode =
                List.foldl
                  (fn (elem, tail) =>
                    let val csp = S.join (Da.spanOf elem, Da.spanOf tail) in
                      Da.Spanned (Da.SPair (elem, tail), csp)
                    end)
                  (Da.Spanned (Da.SNull, fullSp))
                  acc
            in
              (Da.Spanned (Da.nodeOf listNode, fullSp), lex1, labelsCur)
            end
          else if isWrongClose (#kind tok) then
            raise ReadError (sp, "mismatched closing delimiter, expected " ^ closeName)
          else
            case #kind tok of
              L.TokEof => raise ReadError (openSp, "unterminated list, expected " ^ closeName)
            | L.TokDot =>
                if null acc then
                  raise ReadError (sp, "unexpected dot at start of list")
                else
                  let
                    val tailCtx = {cfg = #cfg ctx, labels = labelsCur, unwrapped = IntSet.empty}
                    val (tail, lex2, labels2) = readExpr (tailCtx, lex1, sp)
                    val (closeTok, lex3) = nextTokSkipping (#cfg ctx, labels2, lex2)
                  in
                    if isMatchingClose (#kind closeTok) then
                      let
                        val fullSp = S.join (openSp, #span closeTok)
                        val improper =
                          List.foldl
                            (fn (elem, tl) =>
                              let val csp = S.join (Da.spanOf elem, Da.spanOf tl) in
                                Da.Spanned (Da.SPair (elem, tl), csp)
                              end)
                            tail
                            acc
                      in
                        (Da.Spanned (Da.nodeOf improper, fullSp), lex3, labels2)
                      end
                    else if isWrongClose (#kind closeTok) then
                      raise ReadError (#span closeTok, "mismatched closing delimiter, expected " ^ closeName)
                    else
                      raise ReadError (#span closeTok, "expected " ^ closeName ^ " after dotted tail")
                  end
            | _ =>
                let
                  val elemCtx = {cfg = #cfg ctx, labels = labelsCur, unwrapped = IntSet.empty}
                  val (elem, lex2, labels2) = readAfterTok (elemCtx, tok, lex1, openSp)
                in
                  loop (lex2, labels2, elem :: acc)
                end
        end
    in
      loop (lex, #labels ctx, [])
    end

  and readVector (ctx : reader_ctx, lex : L.state, openSp : S.span)
    : Da.spanned * L.state * label_info IntMap.map =
    let
      fun loop (lexCur, labelsCur, acc) =
        let
          val (tok, lex1) = nextTokSkipping (#cfg ctx, labelsCur, lexCur)
          val sp = #span tok
        in
          case #kind tok of
            L.TokRParen =>
              let val fullSp = S.join (openSp, sp) in
                (Da.Spanned (Da.SVec (Vector.fromList (List.rev acc)), fullSp), lex1, labelsCur)
              end
          | L.TokRBrack => raise ReadError (sp, "mismatched ] closing vector #(")
          | L.TokEof => raise ReadError (openSp, "unterminated vector #(")
          | L.TokDot => raise ReadError (sp, "unexpected dot inside vector")
          | _ =>
              let
                val elemCtx = {cfg = #cfg ctx, labels = labelsCur, unwrapped = IntSet.empty}
                val (elem, lex2, labels2) = readAfterTok (elemCtx, tok, lex1, openSp)
              in
                loop (lex2, labels2, elem :: acc)
              end
        end
    in
      loop (lex, #labels ctx, [])
    end

  and readBytevec (ctx : reader_ctx, lex : L.state, openSp : S.span)
    : Da.spanned * L.state * label_info IntMap.map =
    let
      val defs : Da.datum IntMap.map ref = ref IntMap.empty

      fun extractByte (sp : S.span, d : Da.datum) : Word8.word =
        case d of
          Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt v))) =>
            if IntInf.>= (v, z0) andalso IntInf.<= (v, IntInf.fromInt 255) then
              Word8.fromInt (IntInf.toInt v)
            else
              raise ReadError (sp, "bytevector element out of 0..255 range")
        | Da.DLabelDef (id, body) =>
            (defs := IntMap.insert (!defs, id, body); extractByte (sp, body))
        | Da.DLabelRef id =>
            (case IntMap.find (!defs, id) of
               SOME body => extractByte (sp, body)
             | NONE => raise ReadError (sp, "bytevector element must be an exact byte 0..255"))
        | _ => raise ReadError (sp, "bytevector element must be an exact integer in 0..255")

      fun loop (lexCur, labelsCur, acc) =
        let
          val (tok, lex1) = nextTokSkipping (#cfg ctx, labelsCur, lexCur)
          val sp = #span tok
        in
          case #kind tok of
            L.TokRParen =>
              let val fullSp = S.join (openSp, sp) in
                (Da.Spanned (Da.SBytevec (Word8Vector.fromList (List.rev acc)), fullSp), lex1, labelsCur)
              end
          | L.TokRBrack => raise ReadError (sp, "mismatched ] closing bytevector")
          | L.TokEof => raise ReadError (openSp, "unterminated bytevector")
          | L.TokDot => raise ReadError (sp, "unexpected dot inside bytevector")
          | _ =>
              let
                val elemCtx = {cfg = #cfg ctx, labels = labelsCur, unwrapped = IntSet.empty}
                val (elem, lex2, labels2) = readAfterTok (elemCtx, tok, lex1, openSp)
                val b = extractByte (Da.spanOf elem, Da.toDatum elem)
              in
                loop (lex2, labels2, b :: acc)
              end
        end
    in
      loop (lex, #labels ctx, [])
    end

  fun readOneSpanned (strm : stream) : Da.spanned option * stream =
    let
      val ctx = {cfg = #cfg strm, labels = IntMap.empty, unwrapped = IntSet.empty}
      val (tok, lex1) = nextTokSkipping (#cfg strm, IntMap.empty, #lex strm)
    in
      case #kind tok of
        L.TokEof => (NONE, {cfg = #cfg strm, lex = lex1})
      | _ =>
          let
            val (spanned, lex2, _) = readAfterTok (ctx, tok, lex1, #span tok)
          in
            (SOME spanned, {cfg = #cfg strm, lex = lex2})
          end
    end

  fun readOne (strm : stream) : (Da.datum * S.span) option * stream =
    case readOneSpanned strm of
      (NONE, strm') => (NONE, strm')
    | (SOME spn, strm') => (SOME (Da.toDatum spn, Da.spanOf spn), strm')

  fun readSpanned (cfg : D.config, file : string, src : string) : Da.spanned list =
    let
      fun loop (strm, acc) =
        case readOneSpanned strm of
          (NONE, _) => List.rev acc
        | (SOME d, strm') => loop (strm', d :: acc)
    in
      loop (openString (cfg, file, src), [])
    end

  fun readDatum (cfg : D.config, file : string, src : string) : (Da.datum * S.span) list =
    List.map (fn spn => (Da.toDatum spn, Da.spanOf spn)) (readSpanned (cfg, file, src))
end
