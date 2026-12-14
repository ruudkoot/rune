(* Implements: PL_PRINT *)
structure PlPrint :> PL_PRINT =
struct
  structure A = PlAst

  type options = {
    quoted : bool,
    ignoreOps : bool,
    numbervars : bool,
    maxDepth : int option,
    opTable : PlOp.table
  }

  val defaultOptions : options = {
    quoted = false,
    ignoreOps = false,
    numbervars = false,
    maxDepth = NONE,
    opTable = PlOp.iso
  }

  val quotedOptions : options = {
    quoted = true,
    ignoreOps = false,
    numbervars = false,
    maxDepth = NONE,
    opTable = PlOp.iso
  }

  val canonicalOptions : options = {
    quoted = true,
    ignoreOps = true,
    numbervars = false,
    maxDepth = NONE,
    opTable = PlOp.iso
  }

  fun isGraphicByte b =
    b = 35 orelse b = 36 orelse b = 38 orelse b = 42 orelse b = 43
    orelse b = 45 orelse b = 46 orelse b = 47 orelse b = 58 orelse b = 60
    orelse b = 61 orelse b = 62 orelse b = 63 orelse b = 64 orelse b = 92
    orelse b = 94 orelse b = 126

  fun isAsciiLower b = b >= 97 andalso b <= 122
  fun isAsciiUpper b = b >= 65 andalso b <= 90
  fun isDigit b = b >= 48 andalso b <= 57
  fun isAsciiAlnum b = isAsciiLower b orelse isAsciiUpper b orelse isDigit b orelse b = 95

  fun needsQuoting name =
    let val n = String.size name in
      if n = 0 then true
      else if name = "[]" orelse name = "{}" orelse name = "!" orelse name = ";" then false
      else if name = "." then true
      else
        let val b0 = Char.ord (String.sub (name, 0)) in
          if isAsciiLower b0 then
            let
              fun allAlnum i =
                if i >= n then true
                else isAsciiAlnum (Char.ord (String.sub (name, i))) andalso allAlnum (i + 1)
            in
              not (allAlnum 1)
            end
          else if isGraphicByte b0 then
            if String.isPrefix "/*" name then true
            else
              let
                fun allGraphic i =
                  if i >= n then true
                  else isGraphicByte (Char.ord (String.sub (name, i))) andalso allGraphic (i + 1)
              in
                not (allGraphic 1)
              end
          else true
        end
    end

  fun escapeCodePoint (quoteCp, cp) =
    if cp = quoteCp then "\\" ^ Utf8.encode quoteCp
    else if cp = 92 then "\\\\"
    else if cp = 7 then "\\a"
    else if cp = 8 then "\\b"
    else if cp = 12 then "\\f"
    else if cp = 10 then "\\n"
    else if cp = 13 then "\\r"
    else if cp = 9 then "\\t"
    else if cp = 11 then "\\v"
    else if cp < 32 orelse cp = 127 then
      "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
    else if cp < 128 then
      String.str (Char.chr cp)
    else
      case CodePoint.category cp of
        CodePoint.Control => "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
      | CodePoint.Surrogate => "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
      | CodePoint.Unassigned => "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
      | CodePoint.Format => "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
      | CodePoint.LineSeparator => "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
      | CodePoint.ParagraphSeparator => "\\x" ^ Int.fmt StringCvt.HEX cp ^ "\\"
      | _ => Utf8.encode cp

  fun quoteWith (quoteCp, s) =
    let
      val q = Utf8.encode quoteCp
      val parts = List.map (fn cp => escapeCodePoint (quoteCp, cp)) (Utf8.explode s)
    in
      String.concat (q :: parts @ [q])
    end

  fun quoteAtom s = quoteWith (39, s)
  fun quoteString s = quoteWith (34, s)

  fun showAtom quoted name =
    if quoted andalso needsQuoting name then quoteAtom name
    else name

  fun showIntInf z =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun zeros n =
    if n <= 0 then ""
    else String.implode (List.tabulate (n, fn _ => #"0"))

  fun digitsToString ds =
    String.implode (List.map (fn d => Char.chr (48 + d)) ds)

  fun showFloat r =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then (if Real.signBit r then "-inf" else "inf")
    else
      let
        val {class, sign, digits, exp} = Real.toDecimal r
        val signStr = if sign then "-" else ""
      in
        case class of
          IEEEReal.ZERO => signStr ^ "0.0"
        | _ =>
            (case digits of
               [] => signStr ^ "0.0"
             | d0 :: rest =>
                 let val len = List.length digits in
                   if exp >= 1 andalso exp <= 15 then
                     if len <= exp then
                       signStr ^ digitsToString digits ^ zeros (exp - len) ^ ".0"
                     else
                       let
                         val intPart = List.take (digits, exp)
                         val fracPart = List.drop (digits, exp)
                       in
                         signStr ^ digitsToString intPart ^ "." ^ digitsToString fracPart
                       end
                   else if exp >= ~3 andalso exp <= 0 then
                     signStr ^ "0." ^ zeros (~exp) ^ digitsToString digits
                   else
                     let
                       val e = exp - 1
                       val eStr = if e < 0 then "-" ^ Int.toString (~e) else Int.toString e
                       val fracStr = if List.null rest then "0" else digitsToString rest
                     in
                       signStr ^ String.str (Char.chr (48 + d0)) ^ "." ^ fracStr ^ "e" ^ eStr
                     end
                 end)
      end

  fun isNonNegNumTerm t =
    case t of
      A.Int (z, _) => IntInf.>= (z, IntInf.fromInt 0)
    | A.Float (r, _) => not (Real.signBit r)
    | A.Rat ((p, _), _) => IntInf.>= (p, IntInf.fromInt 0)
    | _ => false

  fun isSignedIntKey s =
    let val n = String.size s in
      if n = 0 then false
      else
        let
          val start = if String.sub (s, 0) = #"-" then 1 else 0
          fun allD i =
            if i >= n then true
            else isDigit (Char.ord (String.sub (s, i))) andalso allD (i + 1)
        in
          start < n andalso allD start
        end
    end

  fun numbervarName n =
    let
      val twentySix = IntInf.fromInt 26
      val letterIdx = IntInf.toInt (IntInf.mod (n, twentySix))
      val suffix = IntInf.div (n, twentySix)
      val letter = String.str (Char.chr (65 + letterIdx))
    in
      if suffix = IntInf.fromInt 0 then letter
      else letter ^ IntInf.toString suffix
    end

  fun startsWithDigit s =
    String.size s > 0 andalso isDigit (Char.ord (String.sub (s, 0)))

  fun startsWithGraphic s =
    String.size s > 0 andalso isGraphicByte (Char.ord (String.sub (s, 0)))

  fun endsWithGraphic s =
    let val n = String.size s in
      n > 0 andalso isGraphicByte (Char.ord (String.sub (s, n - 1)))
    end

  fun rightOpenAtPrio (opts : options, t : A.term, targetPrio : int) : bool =
    if #ignoreOps opts then false
    else
      case t of
        A.Compound (f, [arg], _) =>
          if f = "{}" then false
          else if f = "-" andalso isNonNegNumTerm arg then false
          else
            (case PlOp.lookupPrefix (#opTable opts, f) of
               SOME (p, PlOp.FY) => p = targetPrio
             | _ => false)
      | A.Compound (f, [_, _], _) =>
          if f = "." then false
          else
            (case PlOp.lookupInfix (#opTable opts, f) of
               SOME (p, PlOp.XFY) => p = targetPrio
             | _ => false)
      | _ => false

  fun showTerm (opts : options) (term : A.term) : string =
    let
      val quoted = #quoted opts
      val ignoreOps = #ignoreOps opts
      val numbervars = #numbervars opts
      val opTable = #opTable opts

      fun decDepth NONE = NONE
        | decDepth (SOME d) = SOME (d - 1)

      fun depthExhausted (SOME d) = d <= 0
        | depthExhausted NONE = false

      fun showCanonicalCompound (f, args, depthOpt) =
        let
          val nextD = decDepth depthOpt
          val sep = if ignoreOps then "," else ", "
          val dispF = if f = "$dict_dot" andalso List.length args = 2 then "." else f
          val fStr = showAtom quoted dispF
          val argsStr = String.concatWith sep (List.map (fn a => showAt (999, true, nextD, a)) args)
        in
          fStr ^ "(" ^ argsStr ^ ")"
        end

      and showList (elems, tailOpt, depthOpt) =
        let
          fun go ([], NONE, _) = "]"
            | go ([], SOME tl, d) =
                if depthExhausted d then "|...]"
                else "|" ^ showAt (999, true, d, tl) ^ "]"
            | go (x :: xs, tl, d) =
                if depthExhausted d then
                  "..." ^ (case tl of NONE => "]" | SOME _ => "]")
                else
                  let
                    val xStr = showAt (999, true, decDepth d, x)
                    val nextD = decDepth d
                  in
                    case xs of
                      [] => xStr ^ go ([], tl, nextD)
                    | _ =>
                        if depthExhausted nextD then xStr ^ ", ...]"
                        else xStr ^ ", " ^ go (xs, tl, nextD)
                  end
        in
          "[" ^ go (elems, tailOpt, depthOpt)
        end

      and showAt (ctxPrio, inArg, depthOpt, t) =
        case t of
          A.Var (x, _) => x
        | A.Anon _ => "_"
        | A.Int (z, _) => showIntInf z
        | A.Float (r, _) => showFloat r
        | A.Rat ((p, q), _) => showIntInf p ^ "r" ^ showIntInf q
        | A.String (s, _) => quoteString s
        | A.Atom (name, _) =>
            let val s = showAtom quoted name in
              if not ignoreOps andalso not inArg andalso ctxPrio < 1201
                 andalso PlOp.isOperator (opTable, name)
              then "(" ^ s ^ ")"
              else s
            end
        | A.Dict (tag, kvs, _) =>
            if depthExhausted depthOpt then "..."
            else
              let
                val nextD = decDepth depthOpt
                val tagStr =
                  case tag of
                    A.Atom (name, _) => showAtom quoted name
                  | A.Var (x, _) => x
                  | A.Anon _ => "_"
                  | _ => showAt (0, false, nextD, tag)
                val sep = if ignoreOps then "," else ", "
                fun showPair (k, v) =
                  let
                    val kStr = if isSignedIntKey k then k else showAtom quoted k
                    val vStr = showAt (999, true, nextD, v)
                    val preColon = if endsWithGraphic kStr then " :" else ":"
                    val postColon = if startsWithGraphic vStr then " " else ""
                  in
                    kStr ^ preColon ^ postColon ^ vStr
                  end
              in
                tagStr ^ "{" ^ String.concatWith sep (List.map showPair kvs) ^ "}"
              end
        | A.Compound (f, args, _) =>
            if numbervars andalso f = "$VAR" then
              (case args of
                 [A.Int (n, _)] =>
                   if IntInf.>= (n, IntInf.fromInt 0) then numbervarName n
                   else showCompound (ctxPrio, depthOpt, f, args, t)
               | _ => showCompound (ctxPrio, depthOpt, f, args, t))
            else
              showCompound (ctxPrio, depthOpt, f, args, t)

      and showCompound (ctxPrio, depthOpt, f, args, whole) =
        if depthExhausted depthOpt then "..."
        else if ignoreOps then showCanonicalCompound (f, args, depthOpt)
        else
          let val nextD = decDepth depthOpt in
            case args of
              [inner] =>
                if f = "{}" then
                  "{" ^ showAt (1201, false, nextD, inner) ^ "}"
                else if f = "-" andalso isNonNegNumTerm inner then
                  "-(" ^ showAt (999, true, nextD, inner) ^ ")"
                else
                  (case PlOp.lookupPrefix (opTable, f) of
                     SOME (p, fix) =>
                       let
                         val argMax = case fix of PlOp.FX => p - 1 | _ => p
                         val opStr = showAtom quoted f
                         val rawArgStr = showAt (argMax, false, nextD, inner)
                         val argStr =
                           if f = "-" andalso startsWithDigit rawArgStr then
                             "(" ^ rawArgStr ^ ")"
                           else rawArgStr
                         val body = opStr ^ " " ^ argStr
                       in
                         if p > ctxPrio then "(" ^ body ^ ")" else body
                       end
                   | NONE =>
                       (case PlOp.lookupPostfix (opTable, f) of
                          SOME (p, fix) =>
                            let
                              val rawMax = case fix of PlOp.XF => p - 1 | _ => p
                              val argMax =
                                if fix = PlOp.YF andalso rightOpenAtPrio (opts, inner, p)
                                then p - 1
                                else rawMax
                              val argStr = showAt (argMax, false, nextD, inner)
                              val opStr = showAtom quoted f
                              val body = argStr ^ " " ^ opStr
                            in
                              if p > ctxPrio then "(" ^ body ^ ")" else body
                            end
                        | NONE => showCanonicalCompound (f, args, depthOpt)))
            | [lhs, rhs] =>
                if f = "." then
                  (case A.asList whole of
                     SOME (elems, tailOpt) => showList (elems, tailOpt, depthOpt)
                   | NONE => showCanonicalCompound (f, args, depthOpt))
                else
                  (case PlOp.lookupInfix (opTable, f) of
                     SOME (p, fix) =>
                       let
                         val (rawLhsMax, rhsMax) =
                           case fix of
                             PlOp.XFX => (p - 1, p - 1)
                           | PlOp.XFY => (p - 1, p)
                           | PlOp.YFX => (p, p - 1)
                           | _ => (p - 1, p - 1)
                         val lhsMax =
                           if fix = PlOp.YFX andalso rightOpenAtPrio (opts, lhs, p)
                           then p - 1
                           else rawLhsMax
                         val lStr = showAt (lhsMax, false, nextD, lhs)
                         val rStr = showAt (rhsMax, false, nextD, rhs)
                         val body =
                           if f = "," then lStr ^ ", " ^ rStr
                           else if f = "|" then lStr ^ " | " ^ rStr
                           else lStr ^ " " ^ showAtom quoted f ^ " " ^ rStr
                       in
                         if p > ctxPrio then "(" ^ body ^ ")" else body
                       end
                   | NONE => showCanonicalCompound (f, args, depthOpt))
            | _ => showCanonicalCompound (f, args, depthOpt)
          end
    in
      showAt (1201, false, #maxDepth opts, term)
    end

  fun showCanonical term = showTerm canonicalOptions term

  fun terminateTerm s =
    if endsWithGraphic s then s ^ " ." else s ^ "."

  fun showItem (opts : options) (item : A.program_item) : string =
    case item of
      A.Directive (goal, sp) =>
        terminateTerm (showTerm opts (A.Compound (":-", [goal], sp)))
    | A.Clause (t, _) =>
        terminateTerm (showTerm opts t)

  fun showAst term =
    case term of
      A.Var (x, _) => "Var(" ^ x ^ ")"
    | A.Anon _ => "Anon"
    | A.Atom (a, _) => "Atom(" ^ quoteAtom a ^ ")"
    | A.Int (z, _) => "Int(" ^ showIntInf z ^ ")"
    | A.Float (r, _) => "Float(" ^ showFloat r ^ ")"
    | A.Rat ((p, q), _) => "Rat(" ^ showIntInf p ^ "r" ^ showIntInf q ^ ")"
    | A.String (s, _) => "String(" ^ quoteString s ^ ")"
    | A.Compound (f, args, _) =>
        "Compound(" ^ quoteAtom f ^ ", ["
        ^ String.concatWith ", " (List.map showAst args) ^ "])"
    | A.Dict (tag, kvs, _) =>
        "Dict(" ^ showAst tag ^ ", ["
        ^ String.concatWith ", "
            (List.map (fn (k, v) => quoteAtom k ^ ": " ^ showAst v) kvs)
        ^ "])"

  fun showItemAst item =
    case item of
      A.Directive (goal, _) => "Directive(" ^ showAst goal ^ ")"
    | A.Clause (t, _) => "Clause(" ^ showAst t ^ ")"
end
