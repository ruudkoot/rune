(* W3C XPath and XQuery Functions and Operators 3.1 built-in catalog:
   fn:, math:, map:, array:, and xs: constructor functions
   (docs/plans/lib/xml-part2.md, M6). *)

structure XPathFo =
struct
  open XPathCore

  (* ---- Argument extraction helpers ---- *)

  fun reqContextItem (XPathContext.Dyn d, fnName : string) : Xdm.item =
    case #contextItem d of
      SOME it => it
    | NONE => XPathAst.fail ("XPDY0002", "Context item is absent in " ^ fnName, NONE)

  fun reqContextNode (ctx, fnName : string) : Xdm.node =
    case reqContextItem (ctx, fnName) of
      Xdm.Node n => n
    | _ => XPathAst.fail ("XPTY0004", "Context item is not a node in " ^ fnName, NONE)

  fun optNodeArg (ctx, args : Xdm.seq list, fnName : string) : Xdm.node option =
    case args of
      [] => SOME (reqContextNode (ctx, fnName))
    | [s] =>
        (case Xdm.toList s of
           [] => NONE
         | [Xdm.Node n] => SOME n
         | _ => XPathAst.fail ("XPTY0004", "Expected optional node argument in " ^ fnName, NONE))
    | _ => XPathAst.fail ("XPST0017", "Wrong number of arguments to " ^ fnName, NONE)

  fun reqSingleAtomic (s : Xdm.seq, fnName : string) : XdmAtomic.atomic =
    case atomize s of
      [a] => a
    | _ => XPathAst.fail ("XPTY0004", "Expected single atomic value in " ^ fnName, NONE)

  fun optSingleAtomic (s : Xdm.seq, fnName : string) : XdmAtomic.atomic option =
    case atomize s of
      [] => NONE
    | [a] => SOME a
    | _ => XPathAst.fail ("XPTY0004", "Expected optional atomic value in " ^ fnName, NONE)

  fun optStringArg (s : Xdm.seq, fnName : string) : string =
    case optSingleAtomic (s, fnName) of
      NONE => ""
    | SOME a =>
        if isStringLike a then XdmAtomic.canonicalString a
        else XPathAst.fail ("XPTY0004", "Expected xs:string in " ^ fnName, NONE)

  fun reqStringArg (s : Xdm.seq, fnName : string) : string =
    let val a = reqSingleAtomic (s, fnName)
    in
      if isStringLike a then XdmAtomic.canonicalString a
      else XPathAst.fail ("XPTY0004", "Expected xs:string in " ^ fnName, NONE)
    end

  fun optStringOpt (s : Xdm.seq, fnName : string) : string option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a =>
        if isStringLike a then SOME (XdmAtomic.canonicalString a)
        else XPathAst.fail ("XPTY0004", "Expected xs:string? in " ^ fnName, NONE)

  fun reqIntInf (s : Xdm.seq, fnName : string) : IntInf.int =
    let val a = reqSingleAtomic (s, fnName)
    in
      case #value a of
        XdmAtomic.AInteger iv => iv
      | XdmAtomic.AUntyped str =>
          ((case #value (XdmAtomic.parseLexical (XdmAtomic.Integer, str)) of
              XdmAtomic.AInteger iv => iv
            | _ => XPathAst.fail ("FORG0001", "Invalid integer in " ^ fnName, NONE))
           handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
      | _ => XPathAst.fail ("XPTY0004", "Expected xs:integer in " ^ fnName, NONE)
    end

  fun optDouble (s : Xdm.seq, fnName : string) : real option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a => SOME (atomicToDouble a)

  fun reqDouble (s : Xdm.seq, fnName : string) : real =
    atomicToDouble (reqSingleAtomic (s, fnName))

  fun reqMap (s : Xdm.seq, fnName : string) : Xdm.xdm_map =
    case Xdm.toList s of
      [Xdm.Map m] => m
    | _ => XPathAst.fail ("XPTY0004", "Expected map(*) in " ^ fnName, NONE)

  fun reqArray (s : Xdm.seq, fnName : string) : Xdm.xdm_array =
    case Xdm.toList s of
      [Xdm.Array arr] => arr
    | _ => XPathAst.fail ("XPTY0004", "Expected array(*) in " ^ fnName, NONE)

  fun reqFuncItem (s : Xdm.seq, fnName : string) : Xdm.item =
    case Xdm.toList s of
      [it as Xdm.Func _] => it
    | [it as Xdm.Map _] => it
    | [it as Xdm.Array _] => it
    | _ => XPathAst.fail ("XPTY0004", "Expected function item in " ^ fnName, NONE)

  fun reqFuncItemArity (s : Xdm.seq, expectedArity : int, fnName : string) : Xdm.item =
    let
      val it = reqFuncItem (s, fnName)
      val actualArity =
        case it of
          Xdm.Func f => Xdm.funcArity f
        | Xdm.Map _ => 1
        | Xdm.Array _ => 1
        | _ => ~1
    in
      if actualArity <> expectedArity then
        XPathAst.fail ("XPTY0004", "Function arity mismatch in " ^ fnName ^ ": expected " ^ Int.toString expectedArity ^ ", got " ^ Int.toString actualArity, NONE)
      else it
    end

  fun reqBool (s : Xdm.seq, fnName : string) : bool =
    let val a = reqSingleAtomic (s, fnName)
    in
      case #value a of
        XdmAtomic.ABool b => b
      | XdmAtomic.AUntyped str =>
          ((case #value (XdmAtomic.parseLexical (XdmAtomic.Boolean, str)) of
              XdmAtomic.ABool b => b
            | _ => XPathAst.fail ("FORG0001", "Invalid xs:boolean in " ^ fnName, NONE))
           handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
      | _ => XPathAst.fail ("XPTY0004", "Expected xs:boolean in " ^ fnName, NONE)
    end

  fun reqQName (s : Xdm.seq, fnName : string) : XmlName.qname =
    case #value (reqSingleAtomic (s, fnName)) of
      XdmAtomic.AQName q => q
    | _ => XPathAst.fail ("XPTY0004", "Expected xs:QName in " ^ fnName, NONE)

  fun optDateTime (s : Xdm.seq, fnName : string) : XdmAtomic.date_time option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a =>
        (case #value a of
           XdmAtomic.ADateTime dt => SOME dt
         | XdmAtomic.AUntyped str =>
             ((case #value (XdmAtomic.parseLexical (XdmAtomic.DateTime, str)) of
                 XdmAtomic.ADateTime dt => SOME dt
               | _ => XPathAst.fail ("FORG0001", "Invalid xs:dateTime in " ^ fnName, NONE))
              handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
         | _ => XPathAst.fail ("XPTY0004", "Expected xs:dateTime in " ^ fnName, NONE))

  fun optDate (s : Xdm.seq, fnName : string) : XdmAtomic.date_time option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a =>
        (case #value a of
           XdmAtomic.ADate dt => SOME dt
         | XdmAtomic.AUntyped str =>
             ((case #value (XdmAtomic.parseLexical (XdmAtomic.Date, str)) of
                 XdmAtomic.ADate dt => SOME dt
               | _ => XPathAst.fail ("FORG0001", "Invalid xs:date in " ^ fnName, NONE))
              handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
         | _ => XPathAst.fail ("XPTY0004", "Expected xs:date in " ^ fnName, NONE))

  fun optTime (s : Xdm.seq, fnName : string) : XdmAtomic.date_time option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a =>
        (case #value a of
           XdmAtomic.ATime dt => SOME dt
         | XdmAtomic.AUntyped str =>
             ((case #value (XdmAtomic.parseLexical (XdmAtomic.Time, str)) of
                 XdmAtomic.ATime dt => SOME dt
               | _ => XPathAst.fail ("FORG0001", "Invalid xs:time in " ^ fnName, NONE))
              handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
         | _ => XPathAst.fail ("XPTY0004", "Expected xs:time in " ^ fnName, NONE))

  fun optDuration (s : Xdm.seq, fnName : string) : XdmAtomic.duration option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a =>
        (case #value a of
           XdmAtomic.ADuration dur => SOME dur
         | XdmAtomic.AUntyped str =>
             ((case #value (XdmAtomic.parseLexical (XdmAtomic.Duration, str)) of
                 XdmAtomic.ADuration dur => SOME dur
               | _ => XPathAst.fail ("FORG0001", "Invalid xs:duration in " ^ fnName, NONE))
              handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
         | _ => XPathAst.fail ("XPTY0004", "Expected xs:duration in " ^ fnName, NONE))

  fun optDayTimeDuration (s : Xdm.seq, fnName : string) : XdmAtomic.duration option =
    case optSingleAtomic (s, fnName) of
      NONE => NONE
    | SOME a =>
        if #builtin a = XdmAtomic.DayTimeDuration then
          (case #value a of
             XdmAtomic.ADuration dur => SOME dur
           | _ => XPathAst.fail ("XPTY0004", "Expected xs:dayTimeDuration in " ^ fnName, NONE))
        else if #builtin a = XdmAtomic.UntypedAtomic then
          ((case #value (XdmAtomic.parseLexical (XdmAtomic.DayTimeDuration, XdmAtomic.canonicalString a)) of
              XdmAtomic.ADuration dur => SOME dur
            | _ => XPathAst.fail ("FORG0001", "Invalid xs:dayTimeDuration in " ^ fnName, NONE))
           handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
        else
          XPathAst.fail ("XPTY0004", "Expected xs:dayTimeDuration in " ^ fnName, NONE)

  (* ---- Numeric rounding & formatting ---- *)

  fun roundDouble (r : real, prec : int, halfToEven : bool) : real =
    if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then r
    else if prec > 350 orelse (prec >= 0 andalso Real.>= (Real.abs r, 4503599627370496.0)) then r
    else if prec < ~350 then (if Real.signBit r then Real.~ 0.0 else 0.0)
    else
      case XdmDecimal.fromReal r of
        NONE => r
      | SOME d =>
          let
            val d' =
              (if halfToEven then XdmDecimal.roundHalfToEven (d, prec) else XdmDecimal.round (d, prec))
              handle XdmDecimal.DecimalOverflow => XPathAst.fail ("FOAR0002", "Decimal rounding overflow", NONE)
            val r' = XdmDecimal.toReal d'
          in
            if Real.== (r', 0.0) andalso Real.signBit r then Real.~ 0.0 else r'
          end

  fun fnRound (halfToEven : bool, args : Xdm.seq list) : Xdm.seq =
    let
      val (vSeq, precInf) =
        case args of
          [v] => (v, IntInf.fromInt 0)
        | [v, p] => (v, reqIntInf (p, "fn:round"))
        | _ => XPathAst.fail ("XPST0017", "Wrong arity for fn:round", NONE)
      val clampMax = IntInf.fromInt 1000000
      val clampMin = IntInf.fromInt (~1000000)
      val prec =
        if IntInf.> (precInf, clampMax) then 1000000
        else if IntInf.< (precInf, clampMin) then ~1000000
        else IntInf.toInt precInf
    in
      case optSingleAtomic (vSeq, "fn:round") of
        NONE => Xdm.empty
      | SOME a0 =>
          let val a = if #builtin a0 = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble a0) else a0
          in
            (case #value a of
               XdmAtomic.AInteger iv =>
                 if prec >= 0 then seqAtomic (mkInt iv)
                 else
                   let
                     val d = XdmDecimal.fromIntInf iv
                     val d' = if halfToEven then XdmDecimal.roundHalfToEven (d, prec) else XdmDecimal.round (d, prec)
                   in seqAtomic (mkInt (XdmDecimal.toIntInfTrunc d')) end
             | XdmAtomic.ADecimal d =>
                 seqAtomic (mkDec (if halfToEven then XdmDecimal.roundHalfToEven (d, prec) else XdmDecimal.round (d, prec)))
             | XdmAtomic.ADouble r =>
                 seqAtomic (mkDouble (roundDouble (r, prec, halfToEven)))
             | XdmAtomic.AFloat f =>
                 let val r' = roundDouble (Real32.toLarge f, prec, halfToEven)
                 in seqAtomic (mkFloat (Real32.fromLarge IEEEReal.TO_NEAREST r')) end
             | _ => XPathAst.fail ("XPTY0004", "fn:round requires numeric argument", NONE))
            handle XdmDecimal.DecimalOverflow => XPathAst.fail ("FOAR0002", "Decimal rounding overflow", NONE)
          end
    end

  fun fnFloorCeil (isCeil : bool, s : Xdm.seq) : Xdm.seq =
    case optSingleAtomic (s, if isCeil then "fn:ceiling" else "fn:floor") of
      NONE => Xdm.empty
    | SOME a0 =>
        let val a = if #builtin a0 = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble a0) else a0
        in
          case #value a of
            XdmAtomic.AInteger iv => seqAtomic (mkInt iv)
          | XdmAtomic.ADecimal d =>
              seqAtomic (mkDec (XdmDecimal.fromIntInf (if isCeil then XdmDecimal.ceiling d else XdmDecimal.floor d)))
          | XdmAtomic.ADouble r =>
              let
                val r' =
                  if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then r
                  else
                    let val res = if isCeil then Real.realCeil r else Real.realFloor r
                    in if Real.== (res, 0.0) andalso Real.signBit r then Real.~ 0.0 else res end
              in seqAtomic (mkDouble r') end
          | XdmAtomic.AFloat f =>
              let
                val r = Real32.toLarge f
                val r' =
                  if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then r
                  else
                    let val res = if isCeil then Real.realCeil r else Real.realFloor r
                    in if Real.== (res, 0.0) andalso Real.signBit r then Real.~ 0.0 else res end
              in seqAtomic (mkFloat (Real32.fromLarge IEEEReal.TO_NEAREST r')) end
          | _ => XPathAst.fail ("XPTY0004", "Numeric argument required", NONE)
        end

  fun fnAbs (s : Xdm.seq) : Xdm.seq =
    case optSingleAtomic (s, "fn:abs") of
      NONE => Xdm.empty
    | SOME a0 =>
        let val a = if #builtin a0 = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble a0) else a0
        in
          case #value a of
            XdmAtomic.AInteger iv => seqAtomic (mkInt (IntInf.abs iv))
          | XdmAtomic.ADecimal d => seqAtomic (mkDec (XdmDecimal.abs d))
          | XdmAtomic.ADouble r => seqAtomic (mkDouble (Real.abs r))
          | XdmAtomic.AFloat f => seqAtomic (mkFloat (Real32.abs f))
          | _ => XPathAst.fail ("XPTY0004", "fn:abs requires numeric argument", NONE)
        end

  fun fnNumber (ctx, args : Xdm.seq list) : Xdm.seq =
    let
      val nanVal = Real.posInf - Real.posInf
      val argSeq =
        case args of
          [] => Xdm.singleton (reqContextItem (ctx, "fn:number"))
        | [s] => s
        | _ => XPathAst.fail ("XPST0017", "Wrong arity for fn:number", NONE)
    in
      case optSingleAtomic (argSeq, "fn:number") of
        NONE => seqDouble nanVal
      | SOME a =>
          let
            val d =
              case #value a of
                XdmAtomic.ADouble r => r
              | XdmAtomic.AFloat f => Real32.toLarge f
              | XdmAtomic.ADecimal dv => XdmDecimal.toReal dv
              | XdmAtomic.AInteger iv => Real.fromLargeInt iv
              | XdmAtomic.ABool true => 1.0
              | XdmAtomic.ABool false => 0.0
              | XdmAtomic.AString s =>
                  ((case #value (XdmAtomic.parseLexical (XdmAtomic.Double, s)) of
                      XdmAtomic.ADouble r => r
                    | _ => nanVal)
                   handle XdmAtomic.CastError _ => nanVal)
              | XdmAtomic.AUntyped s =>
                  ((case #value (XdmAtomic.parseLexical (XdmAtomic.Double, s)) of
                      XdmAtomic.ADouble r => r
                    | _ => nanVal)
                   handle XdmAtomic.CastError _ => nanVal)
              | _ => nanVal
          in
            seqDouble d
          end
    end

  fun formatNumber (numOpt : XdmAtomic.atomic option, picture : string) : string =
    let
      val (posPic, negPicOpt) =
        let
          fun findSemi i =
            if i >= size picture then NONE
            else if String.sub (picture, i) = #";" then SOME i
            else findSemi (i + 1)
        in
          case findSemi 0 of
            NONE => (picture, NONE)
          | SOME idx =>
              let val p2 = String.extract (picture, idx + 1, NONE)
              in
                if CharVector.exists (fn c => c = #";") p2 then
                  XPathAst.fail ("FODF1310", "Picture string may contain at most one ';'", NONE)
                else (String.substring (picture, 0, idx), SOME p2)
              end
        end

      fun isActive c = c = #"0" orelse c = #"#" orelse c = #"." orelse c = #","
      fun parseSubpic (sub : string) =
        let
          val n = size sub
          fun findFirstActive i =
            if i >= n then n
            else if isActive (String.sub (sub, i)) then i
            else findFirstActive (i + 1)
          fun findLastActive i =
            if i < 0 then ~1
            else if isActive (String.sub (sub, i)) then i
            else findLastActive (i - 1)
          val a0 = findFirstActive 0
          val a1 = findLastActive (n - 1)
          val () =
            if a0 > a1 then
              XPathAst.fail ("FODF1310", "Invalid number picture string: no digit placeholder", NONE)
            else ()
          val pref = String.substring (sub, 0, a0)
          val body = String.substring (sub, a0, a1 - a0 + 1)
          val suff = String.extract (sub, a1 + 1, NONE)
          val () =
            if CharVector.exists (fn c => not (isActive c)) body then
              XPathAst.fail ("FODF1310", "Invalid number picture string: passive character inside active part", NONE)
            else ()
          val hasPct = CharVector.exists (fn c => c = #"%") pref orelse CharVector.exists (fn c => c = #"%") suff
          val hasPerMille = String.isSubstring "\226\128\176" pref orelse String.isSubstring "\226\128\176" suff
          val () =
            if hasPct andalso hasPerMille then
              XPathAst.fail ("FODF1310", "Picture string cannot contain both '%' and per-mille", NONE)
            else ()
          val dotPos =
            let
              fun fd i =
                if i >= size body then NONE
                else if String.sub (body, i) = #"." then SOME i
                else fd (i + 1)
            in fd 0 end
          val (intPart, fracPart) =
            case dotPos of
              NONE => (body, "")
            | SOME di =>
                let val fp = String.extract (body, di + 1, NONE)
                in
                  if CharVector.exists (fn c => c = #".") fp then
                    XPathAst.fail ("FODF1310", "Picture string may contain at most one decimal separator", NONE)
                  else (String.substring (body, 0, di), fp)
                end
          val () =
            let
              fun checkInt (i, seenZero, prevComma) =
                if i >= size intPart then
                  if prevComma then XPathAst.fail ("FODF1310", "Grouping separator cannot end integer part", NONE)
                  else ()
                else
                  let val c = String.sub (intPart, i)
                  in
                    if c = #"," then
                      if i = 0 orelse prevComma then
                        XPathAst.fail ("FODF1310", "Invalid grouping separator in number picture", NONE)
                      else checkInt (i + 1, seenZero, true)
                    else if c = #"#" then
                      if seenZero then
                        XPathAst.fail ("FODF1310", "Optional digit '#' cannot follow mandatory digit '0' in integer part", NONE)
                      else checkInt (i + 1, false, false)
                    else checkInt (i + 1, true, false)
                  end
              fun checkFrac (i, seenOpt) =
                if i >= size fracPart then ()
                else
                  let val c = String.sub (fracPart, i)
                  in
                    if c = #"0" then
                      if seenOpt then
                        XPathAst.fail ("FODF1310", "Mandatory digit '0' cannot follow optional digit '#' in fractional part", NONE)
                      else checkFrac (i + 1, false)
                    else if c = #"#" then checkFrac (i + 1, true)
                    else checkFrac (i + 1, seenOpt)
                  end
              val hasAnyDigit =
                CharVector.exists (fn c => c = #"0" orelse c = #"#") intPart orelse
                CharVector.exists (fn c => c = #"0" orelse c = #"#") fracPart
            in
              if not hasAnyDigit then
                XPathAst.fail ("FODF1310", "Invalid number picture string: no digit placeholder", NONE)
              else ();
              checkInt (0, false, false);
              checkFrac (0, false)
            end
          (* Grouping interval: distance from last ',' in intPart to end of intPart *)
          val groupInterval =
            let
              fun findLastComma i =
                if i < 0 then NONE
                else if String.sub (intPart, i) = #"," then SOME i
                else findLastComma (i - 1)
            in
              case findLastComma (size intPart - 1) of
                NONE => 0
              | SOME ci =>
                  let
                    val tail = String.extract (intPart, ci + 1, NONE)
                    val digits = List.length (List.filter (fn c => c = #"0" orelse c = #"#") (String.explode tail))
                  in digits end
            end
          val minIntDigits =
            let val c = List.length (List.filter (fn ch => ch = #"0") (String.explode intPart))
            in if c = 0 andalso fracPart = "" then 1 else c end
          val minFracDigits = List.length (List.filter (fn ch => ch = #"0") (String.explode fracPart))
          val maxFracDigits = List.length (List.filter (fn ch => ch = #"0" orelse ch = #"#") (String.explode fracPart))
        in
          {pref = pref, suff = suff, hasPct = hasPct, hasPerMille = hasPerMille,
           groupInterval = groupInterval, minInt = minIntDigits,
           minFrac = minFracDigits, maxFrac = maxFracDigits}
        end

      val posSp = parseSubpic posPic
      val negSpOpt = Option.map parseSubpic negPicOpt

      fun formatInf (isNeg : bool) : string =
        case (isNeg, negSpOpt) of
          (true, SOME nsp) => #pref nsp ^ "Infinity" ^ #suff nsp
        | (true, NONE) => "-" ^ #pref posSp ^ "Infinity" ^ #suff posSp
        | (false, _) => #pref posSp ^ "Infinity" ^ #suff posSp

      fun insertGrouping (digits : string, interval : int) : string =
        if interval <= 0 orelse size digits <= interval then digits
        else
          let
            val n = size digits
            fun loop (i, acc) =
              if i <= 0 then String.concat acc
              else
                let val start = Int.max (0, i - interval)
                    val chunk = String.substring (digits, start, i - start)
                in
                  if start > 0 then loop (start, "," :: chunk :: acc)
                  else loop (0, chunk :: acc)
                end
          in loop (n, []) end

      fun formatFinite (dec : XdmDecimal.decimal, isNeg : bool) : string =
        let
          val sp =
            case (isNeg, negSpOpt) of
              (true, SOME nsp) => nsp
            | _ => posSp
          val pref =
            if isNeg andalso not (isSome negSpOpt) then "-" ^ #pref sp
            else #pref sp
          val absD = XdmDecimal.abs dec
          val scaled =
            (if #hasPct sp then XdmDecimal.mul (absD, XdmDecimal.fromInt 100)
             else if #hasPerMille sp then XdmDecimal.mul (absD, XdmDecimal.fromInt 1000)
             else absD)
            handle XdmDecimal.DecimalOverflow => XPathAst.fail ("FOAR0002", "Number formatting overflow", NONE)
          val rounded =
            XdmDecimal.roundHalfToEven (scaled, #maxFrac sp)
            handle XdmDecimal.DecimalOverflow => XPathAst.fail ("FOAR0002", "Number formatting overflow", NONE)
          val rawStr = XdmDecimal.toString rounded
          val (iStr0, fStr0) =
            let
              fun fd i =
                if i >= size rawStr then NONE
                else if String.sub (rawStr, i) = #"." then SOME i
                else fd (i + 1)
            in
              case fd 0 of
                NONE => (rawStr, "")
              | SOME di => (String.substring (rawStr, 0, di), String.extract (rawStr, di + 1, NONE))
            end
          val iStr1 =
            if iStr0 = "0" andalso #minInt sp = 0 andalso fStr0 <> "" then ""
            else if size iStr0 < #minInt sp then
              String.implode (List.tabulate (#minInt sp - size iStr0, fn _ => #"0")) ^ iStr0
            else iStr0
          val iGrouped = insertGrouping (iStr1, #groupInterval sp)
          val fStr1 =
            if size fStr0 < #minFrac sp then
              fStr0 ^ String.implode (List.tabulate (#minFrac sp - size fStr0, fn _ => #"0"))
            else fStr0
          val body = if fStr1 = "" then iGrouped else iGrouped ^ "." ^ fStr1
        in
          pref ^ body ^ #suff sp
        end
    in
      case numOpt of
        NONE => "NaN"
      | SOME a =>
          (case #value a of
             XdmAtomic.AInteger iv =>
               formatFinite (XdmDecimal.fromIntInf iv, IntInf.sign iv < 0)
           | XdmAtomic.ADecimal dv =>
               formatFinite (dv, XdmDecimal.compare (dv, XdmDecimal.zero) = LESS)
           | XdmAtomic.AFloat f =>
               let val r = Real32.toLarge f
               in
                 if Real.isNan r then "NaN"
                 else if not (Real.isFinite r) then formatInf (Real.signBit r)
                 else
                   case XdmDecimal.fromReal r of
                     SOME dv => formatFinite (dv, Real.signBit r)
                   | NONE => "NaN"
               end
           | XdmAtomic.ADouble r =>
               if Real.isNan r then "NaN"
               else if not (Real.isFinite r) then formatInf (Real.signBit r)
               else
                 (case XdmDecimal.fromReal r of
                    SOME dv => formatFinite (dv, Real.signBit r)
                  | NONE => "NaN")
           | XdmAtomic.AUntyped _ =>
               let val r = atomicToDouble a
               in
                 if Real.isNan r then "NaN"
                 else if not (Real.isFinite r) then formatInf (Real.signBit r)
                 else
                   case XdmDecimal.fromReal r of
                     SOME dv => formatFinite (dv, Real.signBit r)
                   | NONE => "NaN"
               end
           | _ => XPathAst.fail ("XPTY0004", "fn:format-number requires numeric first argument", NONE))
    end

  fun toRoman (n : int, upper : bool) : string =
    let
      val table =
        [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"),
         (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
         (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
      fun loop (0, _, acc) = String.concat (List.rev acc)
        | loop (k, [], acc) = String.concat (List.rev acc)
        | loop (k, (v, sym) :: rest, acc) =
            if k >= v then loop (k - v, (v, sym) :: rest, sym :: acc)
            else loop (k, rest, acc)
      val s = loop (n, table, [])
    in
      if upper then s else asciiLower s
    end

  fun toAlpha (n : int, base : int) : string =
    let
      fun loop (k, acc) =
        if k <= 0 then String.implode acc
        else
          let val k1 = k - 1
          in loop (k1 div 26, Char.chr (base + (k1 mod 26)) :: acc) end
    in loop (n, []) end

  fun formatInteger (iv : IntInf.int, pic : string) : string =
    let
      val isNeg = IntInf.sign iv < 0
      val absIv = IntInf.abs iv
      val signStr = if isNeg then "-" else ""
    in
      if pic = "I" orelse pic = "i" then
        let val n = IntInf.toInt absIv handle Overflow => 0
        in if n >= 1 andalso n <= 3999 then signStr ^ toRoman (n, pic = "I") else IntInf.toString iv end
      else if pic = "A" orelse pic = "a" then
        let val n = IntInf.toInt absIv handle Overflow => 0
        in if n >= 1 then signStr ^ toAlpha (n, if pic = "A" then 65 else 97) else IntInf.toString iv end
      else
        let
          val minWidth = List.length (List.filter (fn c => c >= #"0" andalso c <= #"9") (String.explode pic))
          val s = IntInf.toString absIv
          val padded =
            if size s < minWidth then
              String.implode (List.tabulate (minWidth - size s, fn _ => #"0")) ^ s
            else s
        in
          signStr ^ padded
        end
    end

  (* ---- Random Number Generator (F&O 3.1 section 4.6.1) ---- *)

  fun makeRngMap (g0 : Random.gen) : Xdm.xdm_map =
    let
      val (num, gNext) = Random.real g0
      val (gNextCopy, gPerm) = Random.split gNext
      fun permuteSeq (s : Xdm.seq) : Xdm.seq =
        let
          val arr = Array.fromList (Xdm.toList s)
          val n = Array.length arr
          fun shuffle (i, g) =
            if i <= 1 then ()
            else
              let
                val (j, g') = Random.int (0, i - 1) g
                val tmp = Array.sub (arr, i - 1)
              in
                Array.update (arr, i - 1, Array.sub (arr, j));
                Array.update (arr, j, tmp);
                shuffle (i - 1, g')
              end
          val () = shuffle (n, gPerm)
        in
          Xdm.fromList (Array.foldr (op ::) [] arr)
        end
      val nextFn =
        Xdm.makeFunc {
          name = NONE,
          arity = 0,
          call = fn [] => Xdm.singleton (Xdm.Map (makeRngMap gNextCopy))
                  | _ => XPathAst.fail ("XPTY0004", "RNG next() takes 0 arguments", NONE)
        }
      val permFn =
        Xdm.makeFunc {
          name = NONE,
          arity = 1,
          call = fn [s] => permuteSeq s
                  | _ => XPathAst.fail ("XPTY0004", "RNG permute() takes 1 argument", NONE)
        }
      val m0 = Xdm.mapEmpty
      val m1 = Xdm.mapPut (m0, mkString "number", seqDouble num)
      val m2 = Xdm.mapPut (m1, mkString "next", Xdm.singleton (Xdm.Func nextFn))
      val m3 = Xdm.mapPut (m2, mkString "permute", Xdm.singleton (Xdm.Func permFn))
    in
      m3
    end

  (* ---- String & URI & Regex functions ---- *)

  val normalizeSpace = XdmAtomic.wsCollapse

  val upperCaseUnicode = CaseFold.toUpperString

  val lowerCaseUnicode = CaseFold.toLowerString

  val encodeForUri = Uri.encodeForUri

  fun iriToUri (s : string) : string =
    let
      fun keepChar c =
        let val o' = Char.ord c
        in
          o' >= 0x21 andalso o' <= 0x7E andalso
          c <> #"<" andalso c <> #">" andalso c <> #"\"" andalso
          c <> #"{" andalso c <> #"}" andalso c <> #"|" andalso
          c <> #"\\" andalso c <> #"^" andalso c <> #"`"
        end
    in
      Uri.percentEncode keepChar s
    end

  val escapeHtmlUri = Uri.escapeHtmlUri

  fun parseRegexFlags (flagStr : string) : Regex.flags =
    let
      fun step (c, {dotAll, multiLine, caseInsensitive, ignoreWhitespace, literal}) =
        case c of
          #"s" => {dotAll = true, multiLine = multiLine, caseInsensitive = caseInsensitive, ignoreWhitespace = ignoreWhitespace, literal = literal}
        | #"m" => {dotAll = dotAll, multiLine = true, caseInsensitive = caseInsensitive, ignoreWhitespace = ignoreWhitespace, literal = literal}
        | #"i" => {dotAll = dotAll, multiLine = multiLine, caseInsensitive = true, ignoreWhitespace = ignoreWhitespace, literal = literal}
        | #"x" => {dotAll = dotAll, multiLine = multiLine, caseInsensitive = caseInsensitive, ignoreWhitespace = true, literal = literal}
        | #"q" => {dotAll = dotAll, multiLine = multiLine, caseInsensitive = caseInsensitive, ignoreWhitespace = ignoreWhitespace, literal = true}
        | _ => XPathAst.fail ("FORX0001", "Invalid regular expression flag '" ^ str c ^ "'", NONE)
    in
      List.foldl step Regex.defaultFlags (String.explode flagStr)
    end

  fun compileXPathRegex (XPathContext.Dyn d, pattern : string, flagStr : string) : Regex.regex =
    let val fl = parseRegexFlags flagStr
    in
      Regex.compile {dialect = Regex.XPath3_1, flags = fl, maxSteps = #maxRegexSteps (#limits d)} pattern
      handle Regex.RegexError {code, message, ...} => XPathAst.fail (code, message, NONE)
    end

  fun buildAnalyzeStringFromMatches (input : string, matches : Regex.match_result list) : Xdm.node =
    let
      fun fnQ loc = {uri = SOME XPathAst.fnNs, localName = loc, prefix = NONE}
      fun mkElem (loc, attrs, chs) =
        Xdm.makeElement {
          name = fnQ loc,
          attributes = attrs,
          namespaces = [(NONE, XPathAst.fnNs)],
          children = chs,
          baseUri = NONE
        }
      fun mkNonMatch (st, en) =
        let val sub = String.substring (input, st, en - st)
        in mkElem ("non-match", [], if sub = "" then [] else [Xdm.makeText sub]) end

      fun buildGroupChildren (isRoot : bool, lo : int, hi : int, gs : (int * int * int) list) : Xdm.node list * (int * int * int) list =
        let
          fun loop (cur, rem, acc) =
            case rem of
              [] =>
                let val acc' = if hi > cur then Xdm.makeText (String.substring (input, cur, hi - cur)) :: acc else acc
                in (List.rev acc', []) end
            | (nr, gStart, gEnd) :: rest =>
                if gEnd > hi orelse gStart < cur orelse
                   ((not isRoot) andalso gStart = hi andalso gStart > lo) then
                  let val acc' = if hi > cur then Xdm.makeText (String.substring (input, cur, hi - cur)) :: acc else acc
                  in (List.rev acc', rem) end
                else
                  let
                    val acc1 =
                      if gStart > cur then Xdm.makeText (String.substring (input, cur, gStart - cur)) :: acc
                      else acc
                    val (innerChildren, afterRest) = buildGroupChildren (false, gStart, gEnd, rest)
                    val nrAttr = Xdm.makeAttribute {name = {uri = NONE, localName = "nr", prefix = NONE}, value = Int.toString nr}
                    val gEl = mkElem ("group", [nrAttr], innerChildren)
                  in
                    loop (gEnd, afterRest, gEl :: acc1)
                  end
        in
          loop (lo, gs, [])
        end

      fun buildMatchNode ({whole, groups} : Regex.match_result) : Xdm.node =
        let
          val mStart = #start whole
          val mEnd = mStart + #length whole
          val ng = Vector.length groups
          fun collectGroups (i, acc) =
            if i >= ng then List.rev acc
            else
              case Vector.sub (groups, i) of
                NONE => collectGroups (i + 1, acc)
              | SOME {start, length} => collectGroups (i + 1, (i + 1, start, start + length) :: acc)
          val activeGroups = collectGroups (0, [])
          val (chs, _) = buildGroupChildren (true, mStart, mEnd, activeGroups)
        in
          mkElem ("match", [], chs)
        end

      val total = size input
      fun walk ([], prev, acc) =
            let val acc' = if prev < total then mkNonMatch (prev, total) :: acc else acc
            in List.rev acc' end
        | walk ((m as {whole, ...}) :: ms, prev, acc) =
            let
              val st = #start whole
              val en = st + #length whole
              val acc1 = if st > prev then mkNonMatch (prev, st) :: acc else acc
            in
              walk (ms, en, buildMatchNode m :: acc1)
            end
      val parts = if total = 0 then [] else walk (matches, 0, [])
    in
      mkElem ("analyze-string-result", [], parts)
    end

  (* ---- Date/Time/Duration helpers ---- *)

  fun mkDayTimeDur (secs : XdmDecimal.decimal) : XdmAtomic.atomic =
    {builtin = XdmAtomic.DayTimeDuration, typeName = NONE,
     value = XdmAtomic.ADuration {months = IntInf.fromInt 0, seconds = secs}}

  fun tzDurationOf (dt : XdmAtomic.date_time) : Xdm.seq =
    case #tzMinutes dt of
      NONE => Xdm.empty
    | SOME m => seqAtomic (mkDayTimeDur (XdmDecimal.fromInt (m * 60)))

  fun checkTzDuration (dur : XdmAtomic.duration) : int =
    if #months dur <> IntInf.fromInt 0 then
      XPathAst.fail ("FODT0003", "Timezone duration must not have year/month components", NONE)
    else
      let
        val secs = #seconds dur
        val secInt = XdmDecimal.toIntInfTrunc secs
        val remFrac = XdmDecimal.sub (secs, XdmDecimal.fromIntInf secInt)
      in
        if XdmDecimal.compare (remFrac, XdmDecimal.zero) <> EQUAL orelse
           IntInf.rem (secInt, IntInf.fromInt 60) <> IntInf.fromInt 0 then
          XPathAst.fail ("FODT0003", "Timezone must be an integral number of minutes", NONE)
        else
          let val mins = IntInf.toInt (IntInf.quot (secInt, IntInf.fromInt 60))
                         handle Overflow => 9999
          in
            if mins < ~840 orelse mins > 840 then
              XPathAst.fail ("FODT0003", "Timezone offset out of [-14:00, +14:00] range", NONE)
            else mins
          end
      end

  fun adjustTz (dt : XdmAtomic.date_time, targetTzOpt : int option, isTimeOnly : bool) : XdmAtomic.date_time =
    case (#tzMinutes dt, targetTzOpt) of
      (_, NONE) =>
        {year = #year dt, month = #month dt, day = #day dt,
         hour = #hour dt, minute = #minute dt, second = #second dt, tzMinutes = NONE}
    | (NONE, SOME tz) =>
        {year = #year dt, month = #month dt, day = #day dt,
         hour = #hour dt, minute = #minute dt, second = #second dt, tzMinutes = SOME tz}
    | (SOME oldTz, SOME newTz) =>
        let
          val diffMins = newTz - oldTz
          val baseDt =
            if isTimeOnly then
              {year = SOME (IntInf.fromInt 1972), month = SOME 12, day = SOME 31,
               hour = #hour dt, minute = #minute dt, second = #second dt, tzMinutes = SOME newTz}
            else if not (isSome (#hour dt)) then
              {year = #year dt, month = #month dt, day = #day dt,
               hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero, tzMinutes = SOME newTz}
            else
              {year = #year dt, month = #month dt, day = #day dt,
               hour = #hour dt, minute = #minute dt, second = #second dt, tzMinutes = SOME newTz}
          val shifted =
            XdmAtomic.addDurationToDateTime (baseDt, {months = IntInf.fromInt 0, seconds = XdmDecimal.fromInt (diffMins * 60)})
            handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE)
        in
          if isTimeOnly then
            {year = NONE, month = NONE, day = NONE,
             hour = #hour shifted, minute = #minute shifted, second = #second shifted, tzMinutes = SOME newTz}
          else if not (isSome (#hour dt)) then
            {year = #year shifted, month = #month shifted, day = #day shifted,
             hour = NONE, minute = NONE, second = NONE, tzMinutes = SOME newTz}
          else shifted
        end

  val monthNames = Vector.fromList
    ["January", "February", "March", "April", "May", "June",
     "July", "August", "September", "October", "November", "December"]

  val dayNames = Vector.fromList
    ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

  fun weekdayOf (y : IntInf.int, m : int, d : int) : int =
    (* Sakamoto's algorithm, 0 = Sunday .. 6 = Saturday *)
    let
      val t = Vector.fromList [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
      val y' = if m < 3 then IntInf.- (y, IntInf.fromInt 1) else y
      val yi = IntInf.toInt (IntInf.mod (y', IntInf.fromInt 400))
      val res = (yi + yi div 4 - yi div 100 + yi div 400 + Vector.sub (t, m - 1) + d) mod 7
    in
      if res < 0 then res + 7 else res
    end

  fun padInt (n : int, w : int) : string =
    let val s = Int.toString (Int.abs n)
        val pad = if size s < w then String.implode (List.tabulate (w - size s, fn _ => #"0")) ^ s else s
    in if n < 0 then "-" ^ pad else pad end

  fun padIntInf (n : IntInf.int, w : int) : string =
    let val s = IntInf.toString (IntInf.abs n)
        val pad = if size s < w then String.implode (List.tabulate (w - size s, fn _ => #"0")) ^ s else s
    in if IntInf.sign n < 0 then "-" ^ pad else pad end

  fun formatDateTimePic (dt : XdmAtomic.date_time, pic : string, allowDate : bool, allowTime : bool) : string =
    let
      val n = size pic
      fun formatTz (tzOpt : int option, zStyle : bool) : string =
        case tzOpt of
          NONE => ""
        | SOME 0 => if zStyle then "GMT" else "Z"
        | SOME m =>
            let val sign = if m < 0 then "-" else "+"
                val am = Int.abs m
                val hh = padInt (am div 60, 2)
                val mm = padInt (am mod 60, 2)
            in (if zStyle then "GMT" else "") ^ sign ^ hh ^ ":" ^ mm end

      fun formatMarker (spec : string) : string =
        let
          val s = normalizeSpace spec
          val () = if size s = 0 then XPathAst.fail ("FOFD1340", "Empty format specifier '[]'", NONE) else ()
          val comp = String.sub (s, 0)
          val pres = String.extract (s, 1, NONE)
          val minW =
            let val d = List.length (List.filter (fn c => c >= #"0" andalso c <= #"9") (String.explode pres))
            in if d = 0 then 1 else d end
        in
          case comp of
            #"Y" =>
              if not allowDate then XPathAst.fail ("FOFD1350", "Year component not available", NONE)
              else
                let val y = Option.getOpt (#year dt, IntInf.fromInt 0)
                    val s0 = padIntInf (y, minW)
                in if minW = 2 andalso size s0 > 2 then String.extract (s0, size s0 - 2, NONE) else s0 end
          | #"M" =>
              if not allowDate then XPathAst.fail ("FOFD1350", "Month component not available", NONE)
              else
                let val m = Option.getOpt (#month dt, 1)
                in
                  if String.isPrefix "N" pres orelse String.isPrefix "n" pres then
                    let val nm = Vector.sub (monthNames, m - 1)
                    in if pres = "N" then upperCaseUnicode nm
                       else if pres = "n" then lowerCaseUnicode nm
                       else nm end
                  else padInt (m, minW)
                end
          | #"D" =>
              if not allowDate then XPathAst.fail ("FOFD1350", "Day component not available", NONE)
              else padInt (Option.getOpt (#day dt, 1), minW)
          | #"F" =>
              if not allowDate then XPathAst.fail ("FOFD1350", "Day-of-week component not available", NONE)
              else
                let val wd = weekdayOf (Option.getOpt (#year dt, IntInf.fromInt 1970), Option.getOpt (#month dt, 1), Option.getOpt (#day dt, 1))
                    val nm = Vector.sub (dayNames, wd)
                in if pres = "N" then upperCaseUnicode nm
                   else if pres = "n" then lowerCaseUnicode nm
                   else nm end
          | #"H" =>
              if not allowTime then XPathAst.fail ("FOFD1350", "Hour component not available", NONE)
              else padInt (Option.getOpt (#hour dt, 0), minW)
          | #"h" =>
              if not allowTime then XPathAst.fail ("FOFD1350", "Hour component not available", NONE)
              else
                let val h = Option.getOpt (#hour dt, 0) mod 12
                in padInt (if h = 0 then 12 else h, minW) end
          | #"P" =>
              if not allowTime then XPathAst.fail ("FOFD1350", "AM/PM component not available", NONE)
              else
                let val pm = Option.getOpt (#hour dt, 0) >= 12
                    val raw = if pm then "pm" else "am"
                in if pres = "N" then upperCaseUnicode raw else raw end
          | #"m" =>
              if not allowTime then XPathAst.fail ("FOFD1350", "Minute component not available", NONE)
              else padInt (Option.getOpt (#minute dt, 0), minW)
          | #"s" =>
              if not allowTime then XPathAst.fail ("FOFD1350", "Second component not available", NONE)
              else
                let val sec = Option.getOpt (#second dt, XdmDecimal.zero)
                in padIntInf (XdmDecimal.toIntInfTrunc sec, minW) end
          | #"f" =>
              if not allowTime then XPathAst.fail ("FOFD1350", "Fractional seconds not available", NONE)
              else
                let
                  val sec = Option.getOpt (#second dt, XdmDecimal.zero)
                  val sStr = XdmDecimal.toString sec
                  val frac =
                    let
                      fun fd i =
                        if i >= size sStr then ""
                        else if String.sub (sStr, i) = #"." then String.extract (sStr, i + 1, NONE)
                        else fd (i + 1)
                    in fd 0 end
                in
                  if size frac < minW then
                    frac ^ String.implode (List.tabulate (minW - size frac, fn _ => #"0"))
                  else if minW > 0 andalso size frac > minW then
                    String.substring (frac, 0, minW)
                  else frac
                end
          | #"Z" => formatTz (#tzMinutes dt, false)
          | #"z" => formatTz (#tzMinutes dt, true)
          | _ => XPathAst.fail ("FOFD1340", "Unsupported date/time picture component '" ^ str comp ^ "'", NONE)
        end

      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (pic, i)
          in
            if c = #"[" then
              if i + 1 < n andalso String.sub (pic, i + 1) = #"[" then
                loop (i + 2, "[" :: acc)
              else
                let
                  fun findClose j =
                    if j >= n then XPathAst.fail ("FOFD1340", "Unclosed '[' in date/time picture", NONE)
                    else if String.sub (pic, j) = #"]" then j
                    else findClose (j + 1)
                  val j = findClose (i + 1)
                  val piece = formatMarker (String.substring (pic, i + 1, j - i - 1))
                in loop (j + 1, piece :: acc) end
            else if c = #"]" then
              if i + 1 < n andalso String.sub (pic, i + 1) = #"]" then
                loop (i + 2, "]" :: acc)
              else XPathAst.fail ("FOFD1340", "Unmatched ']' in date/time picture", NONE)
            else loop (i + 1, str c :: acc)
          end
    in
      loop (0, [])
    end

  fun parseStrictUInt (s : string) : int option =
    let
      val n = size s
      val maxVal = Option.getOpt (Int.maxInt, 1073741823)
      fun lp (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if c >= #"0" andalso c <= #"9" then
              let val d = Char.ord c - Char.ord #"0"
              in
                if acc > (maxVal - d) div 10 then NONE
                else lp (i + 1, acc * 10 + d)
              end
            else NONE
          end
    in
      if n = 0 then NONE else lp (0, 0)
    end

  fun parseIetfDate (raw : string) : XdmAtomic.atomic =
    let
      fun bad msg = XPathAst.fail ("FORG0010", "Invalid IETF date '" ^ raw ^ "': " ^ msg, NONE)
      val s0 = normalizeSpace raw
      (* Strip optional trailing parenthesized timezone comment like "(EST)" *)
      val s =
        let
          val len = size s0
        in
          if len >= 2 andalso String.sub (s0, len - 1) = #")" then
            let
              fun findOpen i =
                if i < 0 then NONE
                else if String.sub (s0, i) = #"(" then SOME i
                else findOpen (i - 1)
            in
              case findOpen (len - 2) of
                SOME idx => normalizeSpace (String.substring (s0, 0, idx))
              | NONE => s0
            end
          else s0
        end
      fun monthNum m =
        case asciiLower m of
          "jan" => SOME 1 | "feb" => SOME 2 | "mar" => SOME 3 | "apr" => SOME 4
        | "may" => SOME 5 | "jun" => SOME 6 | "jul" => SOME 7 | "aug" => SOME 8
        | "sep" => SOME 9 | "oct" => SOME 10 | "nov" => SOME 11 | "dec" => SOME 12
        | _ => NONE
      fun isDayName w =
        case asciiLower w of
          "mon" => true | "tue" => true | "wed" => true | "thu" => true
        | "fri" => true | "sat" => true | "sun" => true
        | "monday" => true | "tuesday" => true | "wednesday" => true | "thursday" => true
        | "friday" => true | "saturday" => true | "sunday" => true
        | _ => false
      fun parseStrictSec ss =
        if size ss = 0 then NONE
        else
          let
            val n = size ss
            fun valid i hasDot =
              if i >= n then true
              else
                let val c = String.sub (ss, i)
                in
                  if c >= #"0" andalso c <= #"9" then valid (i + 1) hasDot
                  else if c = #"." andalso not hasDot andalso i > 0 andalso i + 1 < n then valid (i + 1) true
                  else false
                end
          in
            if valid 0 false then
              (XdmDecimal.fromString ss handle XdmDecimal.DecimalOverflow => NONE)
            else NONE
          end
      fun parseTimeStr t =
        let val ps = String.fields (fn c => c = #":") t
        in
          case ps of
            [hs, ms] => (parseStrictUInt hs, parseStrictUInt ms, SOME XdmDecimal.zero)
          | [hs, ms, ss] => (parseStrictUInt hs, parseStrictUInt ms, parseStrictSec ss)
          | _ => (NONE, NONE, NONE)
        end
      fun parseTzStr tz =
        case asciiLower tz of
          "gmt" => SOME 0 | "ut" => SOME 0 | "utc" => SOME 0 | "z" => SOME 0
        | "est" => SOME ~300 | "edt" => SOME ~240
        | "cst" => SOME ~360 | "cdt" => SOME ~300
        | "mst" => SOME ~420 | "mdt" => SOME ~360
        | "pst" => SOME ~480 | "pdt" => SOME ~420
        | _ =>
            let
              val offsetStr =
                if String.isPrefix "gmt" (asciiLower tz) orelse String.isPrefix "utc" (asciiLower tz) then
                  String.extract (tz, 3, NONE)
                else if String.isPrefix "ut" (asciiLower tz) then
                  String.extract (tz, 2, NONE)
                else tz
            in
              if size offsetStr >= 5 andalso (String.sub (offsetStr, 0) = #"+" orelse String.sub (offsetStr, 0) = #"-") then
                let
                  val sign = if String.sub (offsetStr, 0) = #"-" then ~1 else 1
                  val rest = String.extract (offsetStr, 1, NONE)
                  val (hStr, mStr) =
                    if size rest = 4 then (String.substring (rest, 0, 2), String.substring (rest, 2, 2))
                    else if size rest = 5 andalso String.sub (rest, 2) = #":" then
                      (String.substring (rest, 0, 2), String.substring (rest, 3, 2))
                    else ("", "")
                in
                  case (parseStrictUInt hStr, parseStrictUInt mStr) of
                    (SOME h, SOME m) =>
                      if h <= 14 andalso m <= 59 andalso h * 60 + m <= 840 then
                        SOME (sign * (h * 60 + m))
                      else NONE
                  | _ => NONE
                end
              else NONE
            end
      fun parseYearStr yStr =
        case parseStrictUInt yStr of
          SOME y =>
            if size yStr = 2 then SOME (1900 + y)
            else if size yStr = 4 then SOME y
            else NONE
        | NONE => NONE
      (* Re-tokenize preserving '-' in timezone offsets like -0500 *)
      val parts0 = String.tokens (fn c => c = #" " orelse c = #",") s
      val parts1 =
        case parts0 of
          w :: rest => if isDayName w then rest else parts0
        | [] => bad "empty"
      fun expandHyphenDate xs =
        case xs of
          tok :: rest =>
            if CharVector.exists (fn c => c = #"-") tok andalso
               String.sub (tok, 0) <> #"-" andalso String.sub (tok, 0) <> #"+" then
              String.tokens (fn c => c = #"-") tok @ rest
            else xs
        | [] => []
      val parts = expandHyphenDate parts1
      val (day, mon, year, tStr, tzOpt) =
        case parts of
          [p1, p2, p3, p4] =>
            (case (parseStrictUInt p1, monthNum p2, parseYearStr p3) of
               (SOME d, SOME m, SOME y) => (d, m, y, p4, SOME 0)
             | _ =>
                 (* asctime: Mon Dec 7 10:30:00 2026 *)
                 (case (monthNum p1, parseStrictUInt p2, parseYearStr p4) of
                    (SOME m, SOME d, SOME y) => (d, m, y, p3, SOME 0)
                  | _ => bad "bad date fields"))
        | [dStr, mStr, yStr, tStr, tzStr] =>
            (case (parseStrictUInt dStr, monthNum mStr, parseYearStr yStr, parseTzStr tzStr) of
               (SOME d, SOME m, SOME y, SOME tz) => (d, m, y, tStr, SOME tz)
             | _ => bad "bad date/tz fields")
        | _ => bad "unrecognized format"
    in
      case parseTimeStr tStr of
        (SOME h, SOME mi, SOME sec) =>
          let
            val iso =
              padInt (year, 4) ^ "-" ^ padInt (mon, 2) ^ "-" ^ padInt (day, 2) ^ "T" ^
              padInt (h, 2) ^ ":" ^ padInt (mi, 2) ^ ":" ^
              (let val ss = XdmDecimal.toString sec
               in if size ss = 1 orelse (size ss >= 2 andalso String.sub (ss, 1) = #".") then "0" ^ ss else ss end) ^
              (case tzOpt of
                 NONE => ""
               | SOME 0 => "Z"
               | SOME tz =>
                   (if tz < 0 then "-" else "+") ^ padInt (Int.abs tz div 60, 2) ^ ":" ^ padInt (Int.abs tz mod 60, 2))
          in
            XdmAtomic.parseLexical (XdmAtomic.DateTime, iso)
            handle XdmAtomic.CastError {message, ...} => bad message
          end
      | _ => bad "invalid time"
    end

  (* ---- Node helpers: path, lang, id, innermost, outermost ---- *)

  fun nodePath (n : Xdm.node) : string =
    let
      fun eqNameStr (q : XmlName.qname) : string =
        "Q{" ^ Option.getOpt (#uri q, "") ^ "}" ^ #localName q
      fun siblingIndex (target : Xdm.node, pred : Xdm.node -> bool) : int =
        case Xdm.parent target of
          NONE => 1
        | SOME p =>
            let
              val sibs = List.filter pred (Xdm.children p)
              fun idx ([], _) = 1
                | idx (x :: xs, k) = if Xdm.sameNode (x, target) then k else idx (xs, k + 1)
            in idx (sibs, 1) end
      fun stepOf node =
        case Xdm.nodeKind node of
          Xdm.DocumentNode => ""
        | Xdm.ElementNode =>
            let
              val q = valOf (Xdm.nodeName node)
              val idx = siblingIndex (node, fn c =>
                Xdm.nodeKind c = Xdm.ElementNode andalso
                (case Xdm.nodeName c of SOME cq => XmlName.equalExpanded (cq, q) | NONE => false))
            in "/" ^ eqNameStr q ^ "[" ^ Int.toString idx ^ "]" end
        | Xdm.AttributeNode =>
            let val q = valOf (Xdm.nodeName node)
            in
              case #uri q of
                NONE => "/@" ^ #localName q
              | SOME _ => "/@" ^ eqNameStr q
            end
        | Xdm.NamespaceNode =>
            (case Xdm.nsPrefix node of
               SOME pref => "/namespace::" ^ pref
             | NONE => "/namespace::*[not(local-name())]")
        | Xdm.TextNode =>
            let val idx = siblingIndex (node, fn c => Xdm.nodeKind c = Xdm.TextNode)
            in "/text()[" ^ Int.toString idx ^ "]" end
        | Xdm.CommentNode =>
            let val idx = siblingIndex (node, fn c => Xdm.nodeKind c = Xdm.CommentNode)
            in "/comment()[" ^ Int.toString idx ^ "]" end
        | Xdm.PINode =>
            let
              val tgt = valOf (Xdm.piTarget node)
              val idx = siblingIndex (node, fn c => Xdm.nodeKind c = Xdm.PINode andalso Xdm.piTarget c = SOME tgt)
            in "/processing-instruction(" ^ tgt ^ ")[" ^ Int.toString idx ^ "]" end
      val chain = Xdm.ancestors n @ [n]
    in
      case chain of
        [] => ""
      | [rootN] =>
          if Xdm.nodeKind rootN = Xdm.DocumentNode then "/"
          else "Q{" ^ XPathAst.fnNs ^ "}root()"
      | rootN :: rest =>
          let
            val prefix =
              if Xdm.nodeKind rootN = Xdm.DocumentNode then ""
              else "Q{" ^ XPathAst.fnNs ^ "}root()"
          in
            prefix ^ String.concat (List.map stepOf rest)
          end
    end

  fun fnLang (testLang : string, n : Xdm.node) : bool =
    let
      val target = asciiLower testLang
      fun findXmlLang node =
        let
          val selfLang =
            if Xdm.nodeKind node = Xdm.ElementNode then
              case List.find (fn a =>
                case Xdm.nodeName a of
                  SOME {uri = SOME u, localName = "lang", ...} => u = XmlName.xmlNamespace
                | _ => false) (Xdm.attributes node) of
                SOME a => SOME (asciiLower (Xdm.stringValue a))
              | NONE => NONE
            else NONE
        in
          case selfLang of
            SOME l => SOME l
          | NONE =>
              (case Xdm.parent node of
                 SOME p => findXmlLang p
               | NONE => NONE)
        end
    in
      case findXmlLang n of
        NONE => false
      | SOME l => l = target orelse String.isPrefix (target ^ "-") l
    end

  fun fnIdLookup (wantElem : bool, idTokens : string list, docRoot : Xdm.node) : Xdm.node list =
    let
      val rootN = Xdm.root docRoot
      val () =
        if Xdm.nodeKind rootN <> Xdm.DocumentNode then
          XPathAst.fail ("FODC0001", "Root of target node in fn:id() must be a document node", NONE)
        else ()
    in
      if null idTokens then []
      else
        let
          val tokTbl : unit StringTable.table = StringTable.new (Int.max (8, List.length idTokens))
          val () = List.app (fn t => StringTable.insert (tokTbl, t, ())) idTokens
          val allNodes = rootN :: Xdm.descendants rootN
          fun hasToken tok = StringTable.member (tokTbl, tok)
          fun isIdAttr a =
            Xdm.isId a orelse
            (case Xdm.nodeName a of
               SOME {uri = SOME u, localName = "id", ...} => u = XmlName.xmlNamespace
             | _ => false)
          fun checkElem el =
            if Xdm.nodeKind el <> Xdm.ElementNode then []
            else
              let
                val byAttr =
                  if List.exists (fn a => isIdAttr a andalso hasToken (normalizeSpace (Xdm.stringValue a))) (Xdm.attributes el) then
                    [el]
                  else []
                val bySelf =
                  if Xdm.isId el andalso hasToken (normalizeSpace (Xdm.stringValue el)) then
                    if wantElem then [el]
                    else (case Xdm.parent el of SOME p => [p] | NONE => [])
                  else []
              in byAttr @ bySelf end
        in
          sortDocumentOrder (List.concat (List.map checkElem allNodes))
        end
    end

  fun fnIdrefLookup (idTokens : string list, docRoot : Xdm.node) : Xdm.node list =
    let
      val rootN = Xdm.root docRoot
      val () =
        if Xdm.nodeKind rootN <> Xdm.DocumentNode then
          XPathAst.fail ("FODC0001", "Root of target node in fn:idref() must be a document node", NONE)
        else ()
    in
      if null idTokens then []
      else
        let
          val tokTbl : unit StringTable.table = StringTable.new (Int.max (8, List.length idTokens))
          val () = List.app (fn t => StringTable.insert (tokTbl, t, ())) idTokens
          val allNodes = rootN :: Xdm.descendants rootN
          fun hasAny tokStr =
            let val ws = String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") tokStr
            in List.exists (fn w => StringTable.member (tokTbl, w)) ws end
          val hits =
            List.concat (List.map (fn n =>
              if Xdm.nodeKind n = Xdm.ElementNode then
                let
                  val attrHits =
                    List.filter (fn a => Xdm.isIdrefs a andalso hasAny (Xdm.stringValue a)) (Xdm.attributes n)
                  val elemHit = if Xdm.isIdrefs n andalso hasAny (Xdm.stringValue n) then [n] else []
                in elemHit @ attrHits end
              else []) allNodes)
        in
          sortDocumentOrder hits
        end
    end

  fun isStrictAncestor (a : Xdm.node, b : Xdm.node) : bool =
    if Xdm.treeId a <> Xdm.treeId b then false
    else
      let
        fun walk pOpt =
          case pOpt of
            NONE => false
          | SOME p =>
              if Xdm.sameNode (a, p) then true
              else walk (Xdm.parent p)
      in
        walk (Xdm.parent b)
      end

  fun fnOutermost (nodes : Xdm.node list) : Xdm.node list =
    let
      val sorted = sortDocumentOrder nodes
      fun loop ([], acc) = List.rev acc
        | loop (n :: rest, []) = loop (rest, [n])
        | loop (n :: rest, acc as prev :: _) =
            if isStrictAncestor (prev, n) then loop (rest, acc)
            else loop (rest, n :: acc)
    in
      loop (sorted, [])
    end

  fun fnInnermost (nodes : Xdm.node list) : Xdm.node list =
    let
      val sorted = sortDocumentOrder nodes
      fun loop ([], acc) = List.rev acc
        | loop ([n], acc) = List.rev (n :: acc)
        | loop (a :: (rest as b :: _), acc) =
            if isStrictAncestor (a, b) then loop (rest, acc)
            else loop (rest, a :: acc)
    in
      loop (sorted, [])
    end

  (* ---- JSON functions (F&O 3.1 section 17.5) ---- *)

  fun jsonNumToDouble (s : string) : real =
    case #value (XdmAtomic.parseLexical (XdmAtomic.Double, s)) of
      XdmAtomic.ADouble r => r
    | _ => 0.0

  fun isValidJsonNumberStr (s : string) : bool =
    let
      val n = size s
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigs i = if i < n andalso isDig (String.sub (s, i)) then scanDigs (i + 1) else i
      val i0 = if n > 0 andalso String.sub (s, 0) = #"-" then 1 else 0
    in
      if i0 >= n then false
      else
        let
          val c0 = String.sub (s, i0)
          val i1 =
            if c0 = #"0" then i0 + 1
            else if c0 >= #"1" andalso c0 <= #"9" then scanDigs (i0 + 1)
            else ~1
        in
          if i1 < 0 then false
          else
            let
              val i2 =
                if i1 < n andalso String.sub (s, i1) = #"." then
                  let val j = scanDigs (i1 + 1)
                  in if j > i1 + 1 then j else ~1 end
                else i1
            in
              if i2 < 0 then false
              else if i2 = n then true
              else if String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E" then
                let
                  val i3 =
                    if i2 + 1 < n andalso (String.sub (s, i2 + 1) = #"+" orelse String.sub (s, i2 + 1) = #"-")
                    then i2 + 2 else i2 + 1
                  val i4 = scanDigs i3
                in i4 > i3 andalso i4 = n end
              else false
            end
        end
    end

  fun parseJsonOptions (allowRetain : bool, defaultDups : string, optsOpt : Xdm.xdm_map option) : {duplicates : string, escape : bool} =
    case optsOpt of
      NONE => {duplicates = defaultDups, escape = false}
    | SOME m =>
        let
          val dups =
            case Xdm.mapGet (m, mkString "duplicates") of
              NONE => defaultDups
            | SOME s => reqStringArg (s, "parse-json options")
          val esc =
            case Xdm.mapGet (m, mkString "escape") of
              NONE => false
            | SOME s => reqBool (s, "parse-json options")
          val validDup =
            dups = "use-first" orelse dups = "use-last" orelse dups = "reject" orelse
            (allowRetain andalso dups = "retain")
          val () =
            if validDup then ()
            else XPathAst.fail ("FOJS0005", "Invalid JSON duplicates option '" ^ dups ^ "'", NONE)
        in
          {duplicates = dups, escape = esc}
        end

  fun jsonValToXdm (dups : string, v : Json.value) : Xdm.seq =
    case v of
      Json.Null => Xdm.empty
    | Json.Bool b => seqBool b
    | Json.Number numStr => seqDouble (jsonNumToDouble numStr)
    | Json.String s => seqString s
    | Json.Array elems =>
        Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map (fn e => jsonValToXdm (dups, e)) elems)))
    | Json.Object members =>
        let
          fun addMember ((k, mv), accMap) =
            let val keyA = mkString k
                val valSeq = jsonValToXdm (dups, mv)
            in
              if Xdm.mapContains (accMap, keyA) then
                case dups of
                  "reject" => XPathAst.fail ("FOJS0003", "Duplicate JSON object key '" ^ k ^ "'", NONE)
                | "use-first" => accMap
                | "use-last" => Xdm.mapPut (accMap, keyA, valSeq)
                | "retain" => Xdm.mapPut (accMap, keyA, valSeq)
                | _ => accMap
              else
                Xdm.mapPut (accMap, keyA, valSeq)
            end
        in
          Xdm.singleton (Xdm.Map (List.foldl addMember Xdm.mapEmpty members))
        end

  fun jsonValToXmlNode (dups : string, keyOpt : string option, v : Json.value) : Xdm.node =
    let
      fun fnQ loc = {uri = SOME XPathAst.fnNs, localName = loc, prefix = NONE}
      val keyAttrs =
        case keyOpt of
          NONE => []
        | SOME k => [Xdm.makeAttribute {name = {uri = NONE, localName = "key", prefix = NONE}, value = k}]
      fun mkEl (loc, chs) =
        Xdm.makeElement {
          name = fnQ loc,
          attributes = keyAttrs,
          namespaces = [(NONE, XPathAst.fnNs)],
          children = chs,
          baseUri = NONE
        }
    in
      case v of
        Json.Null => mkEl ("null", [])
      | Json.Bool b => mkEl ("boolean", [Xdm.makeText (if b then "true" else "false")])
      | Json.Number s => mkEl ("number", [Xdm.makeText s])
      | Json.String s => mkEl ("string", if s = "" then [] else [Xdm.makeText s])
      | Json.Array elems =>
          mkEl ("array", List.map (fn e => jsonValToXmlNode (dups, NONE, e)) elems)
      | Json.Object members =>
          let
            val kept =
              if dups = "retain" then members
              else if dups = "use-last" then
                let
                  val seen = StringTable.new 16
                  fun walkRev ([], acc) = acc
                    | walkRev ((k, mv) :: rest, acc) =
                        if StringTable.member (seen, k) then walkRev (rest, acc)
                        else (StringTable.insert (seen, k, ()); walkRev (rest, (k, mv) :: acc))
                in walkRev (List.rev members, []) end
              else
                let
                  val seen = StringTable.new 16
                  fun walk ([], acc) = List.rev acc
                    | walk ((k, mv) :: rest, acc) =
                        if StringTable.member (seen, k) then
                          if dups = "reject" then
                            XPathAst.fail ("FOJS0003", "Duplicate JSON key '" ^ k ^ "'", NONE)
                          else walk (rest, acc)
                        else
                          (StringTable.insert (seen, k, ()); walk (rest, (k, mv) :: acc))
                in walk (members, []) end
          in
            mkEl ("map", List.map (fn (k, mv) => jsonValToXmlNode (dups, SOME k, mv)) kept)
          end
    end

  fun xmlNodeToJsonVal (n : Xdm.node) : Json.value =
    let
      val el =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            (case List.filter (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children n) of
               [e] => e
             | _ => XPathAst.fail ("FOJS0006", "xml-to-json document must have a single root element", NONE))
        | Xdm.ElementNode => n
        | _ => XPathAst.fail ("FOJS0006", "xml-to-json expects an element or document node", NONE)
      val q =
        case Xdm.nodeName el of
          SOME qn => qn
        | NONE => XPathAst.fail ("FOJS0006", "Unnamed element in xml-to-json", NONE)
      val () =
        if #uri q <> SOME XPathAst.fnNs then
          XPathAst.fail ("FOJS0006", "xml-to-json elements must be in namespace " ^ XPathAst.fnNs, NONE)
        else ()
      fun elemChildren e = List.filter (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children e)
      fun keyAttrOf e =
        case List.find (fn a =>
          case Xdm.nodeName a of
            SOME {uri = NONE, localName = "key", ...} => true
          | _ => false) (Xdm.attributes e) of
          SOME a => Xdm.stringValue a
        | NONE => XPathAst.fail ("FOJS0006", "Map child element missing 'key' attribute in xml-to-json", NONE)
    in
      case #localName q of
        "null" => Json.Null
      | "boolean" =>
          let val s = normalizeSpace (Xdm.stringValue el)
          in
            if s = "true" orelse s = "1" then Json.Bool true
            else if s = "false" orelse s = "0" then Json.Bool false
            else XPathAst.fail ("FOJS0006", "Invalid boolean value '" ^ s ^ "' in xml-to-json", NONE)
          end
      | "number" =>
          let val s = normalizeSpace (Xdm.stringValue el)
          in
            let val r = jsonNumToDouble s
                        handle XdmAtomic.CastError _ => XPathAst.fail ("FOJS0006", "Invalid number '" ^ s ^ "' in xml-to-json", NONE)
            in
              if Real.isFinite r then
                Json.Number (if isValidJsonNumberStr s then s else XdmAtomic.canonicalString (mkDouble r))
              else XPathAst.fail ("FOJS0006", "Non-finite number in xml-to-json", NONE)
            end
          end
      | "string" => Json.String (Xdm.stringValue el)
      | "array" => Json.Array (List.map xmlNodeToJsonVal (elemChildren el))
      | "map" =>
          let
            val chs = elemChildren el
            val seen = StringTable.new 16
            fun build ([], acc) = List.rev acc
              | build (c :: cs, acc) =
                  let val k = keyAttrOf c
                  in
                    if StringTable.member (seen, k) then
                      XPathAst.fail ("FOJS0006", "Duplicate key '" ^ k ^ "' in xml-to-json map", NONE)
                    else
                      (StringTable.insert (seen, k, ());
                       build (cs, (k, xmlNodeToJsonVal c) :: acc))
                  end
          in
            Json.Object (build (chs, []))
          end
      | other => XPathAst.fail ("FOJS0006", "Unexpected element '" ^ other ^ "' in xml-to-json", NONE)
    end

  (* ---- Serialization parameter mapping (fn:serialize) ---- *)

  fun applySerParam (kv : string * string, p : XdmSerialize.params) : XdmSerialize.params =
    XdmSerialize.applyParam (kv, p)
    handle XdmSerialize.SerializationError {code, message} =>
      XPathAst.fail (code, message, NONE)

  fun formatQNameSeq (s : Xdm.seq) : string =
    let
      fun fmt a =
        case #value a of
          XdmAtomic.AQName {uri = SOME u, localName, ...} => "Q{" ^ u ^ "}" ^ localName
        | XdmAtomic.AQName {uri = NONE, localName, ...} => localName
        | _ => XdmAtomic.canonicalString a
    in
      String.concatWith " " (List.map fmt (atomize s))
    end

  fun parseCharMapFromXdm (cm : Xdm.xdm_map) : (int * string) list =
    List.mapPartial (fn (kA, vS) =>
      let val ks = XdmAtomic.canonicalString kA
      in
        case Utf8.decode (ks, 0) of
          SOME (cp, _) => SOME (cp, String.concatWith " " (List.map XdmAtomic.canonicalString (atomize vS)))
        | NONE => NONE
      end) (Xdm.mapEntries cm)

  fun paramsFromMap (m : Xdm.xdm_map) : XdmSerialize.params =
    List.foldl (fn ((kA, vSeq), p) =>
      let
        val k =
          case #value kA of
            XdmAtomic.AQName q => #localName q
          | _ => XdmAtomic.canonicalString kA
      in
        if k = "use-character-maps" then
          (case Xdm.head vSeq of
             SOME (Xdm.Map cm) => XdmSerialize.withCharacterMap (parseCharMapFromXdm cm) p
           | _ => p)
        else if Xdm.isEmpty vSeq then
          p
        else if k = "cdata-section-elements" orelse k = "suppress-indentation" then
          applySerParam ((k, formatQNameSeq vSeq), p)
        else
          let
            val v =
              case optSingleAtomic (vSeq, "fn:serialize") of
                SOME a => XdmAtomic.canonicalString a
              | NONE => ""
          in
            applySerParam ((k, v), p)
          end
      end) XdmSerialize.default (Xdm.mapEntries m)

  fun paramsFromElement (n : Xdm.node) : XdmSerialize.params =
    let
      fun attrVal (el, name) =
        case List.find (fn a =>
          case Xdm.nodeName a of SOME {uri = NONE, localName, ...} => localName = name | _ => false)
          (Xdm.attributes el) of
          SOME a => SOME (Xdm.stringValue a)
        | NONE => NONE
      fun step (c, p) =
        if Xdm.nodeKind c <> Xdm.ElementNode then p
        else
          case (Xdm.nodeName c, attrVal (c, "value")) of
            (SOME {localName, ...}, SOME v) => applySerParam ((localName, v), p)
          | _ => p
    in
      List.foldl step XdmSerialize.default (Xdm.children n)
    end

  (* ---- Stable sort helper for fn:sort and array:sort ---- *)

  fun compareKeySeq (cmp : string * string -> order, implicitTz : int) (ks1 : XdmAtomic.atomic list, ks2 : XdmAtomic.atomic list) : order =
    case (ks1, ks2) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (a :: xs, b :: ys) =>
        let
          val ord =
            if isNanAtomic a andalso isNanAtomic b then EQUAL
            else if isNanAtomic a then LESS
            else if isNanAtomic b then GREATER
            else Option.getOpt (compareAtomicOrder (cmp, implicitTz) (a, b), EQUAL)
        in
          case ord of
            EQUAL => compareKeySeq (cmp, implicitTz) (xs, ys)
          | other => other
        end

  fun stableMergeSort cmpFn xs = ListSort.sort cmpFn xs

  (* ---- Resolve URI helper ---- *)

  fun resolveUriHelper (XPathContext.Dyn d, relStr : string, baseOpt : string option) : Uri.t =
    let
      val relUri = Uri.parse (Uri.Rfc3987, relStr)
        handle Uri.InvalidUri (_, msg) => XPathAst.fail ("FORG0002", "Invalid relative URI '" ^ relStr ^ "': " ^ msg, NONE)
    in
      if Uri.hasScheme relUri then relUri
      else
        let
          val baseUri =
            case baseOpt of
              SOME bStr =>
                (Uri.parse (Uri.Rfc3987, bStr)
                 handle Uri.InvalidUri (_, msg) => XPathAst.fail ("FORG0002", "Invalid base URI '" ^ bStr ^ "': " ^ msg, NONE))
            | NONE =>
                (case #staticBaseUri d of
                   SOME u => u
                 | NONE => XPathAst.fail ("FONS0005", "Static base URI is undefined", NONE))
        in
          Uri.resolve {base = baseUri, reference = relUri}
          handle Uri.InvalidUri (_, msg) => XPathAst.fail ("FORG0002", "Cannot resolve URI: " ^ msg, NONE)
        end
    end

  (* ---- math: namespace ---- *)

  fun callMath (localName : string, args : Xdm.seq list) : Xdm.seq option =
    let
      val nan = Real.posInf - Real.posInf
      fun unaryMath f =
        case args of
          [s] =>
            (case optDouble (s, "math:" ^ localName) of
               NONE => SOME Xdm.empty
             | SOME r => SOME (seqDouble (f r)))
        | _ => NONE
    in
      case (localName, args) of
        ("pi", []) => SOME (seqDouble Math.pi)
      | ("exp", [_]) => unaryMath (fn r =>
          if Real.isNan r then nan
          else if Real.== (r, Real.posInf) then Real.posInf
          else if Real.== (r, Real.negInf) then 0.0
          else Math.exp r)
      | ("exp10", [_]) => unaryMath (fn r =>
          if Real.isNan r then nan
          else if Real.== (r, Real.posInf) then Real.posInf
          else if Real.== (r, Real.negInf) then 0.0
          else Math.pow (10.0, r))
      | ("log", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse Real.< (r, 0.0) then nan
          else if Real.== (r, 0.0) then Real.negInf
          else if Real.== (r, Real.posInf) then Real.posInf
          else Math.ln r)
      | ("log10", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse Real.< (r, 0.0) then nan
          else if Real.== (r, 0.0) then Real.negInf
          else if Real.== (r, Real.posInf) then Real.posInf
          else Math.log10 r)
      | ("sqrt", [_]) => unaryMath (fn r =>
          if Real.isNan r then nan
          else if Real.== (r, 0.0) then r (* preserves -0.0 *)
          else if Real.< (r, 0.0) then nan
          else if Real.== (r, Real.posInf) then Real.posInf
          else Math.sqrt r)
      | ("sin", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse not (Real.isFinite r) then nan
          else if Real.== (r, 0.0) then r
          else Math.sin r)
      | ("cos", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse not (Real.isFinite r) then nan
          else Math.cos r)
      | ("tan", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse not (Real.isFinite r) then nan
          else if Real.== (r, 0.0) then r
          else Math.tan r)
      | ("asin", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse Real.< (r, ~1.0) orelse Real.> (r, 1.0) then nan
          else if Real.== (r, 0.0) then r
          else Math.asin r)
      | ("acos", [_]) => unaryMath (fn r =>
          if Real.isNan r orelse Real.< (r, ~1.0) orelse Real.> (r, 1.0) then nan
          else Math.acos r)
      | ("atan", [_]) => unaryMath (fn r =>
          if Real.isNan r then nan
          else if Real.== (r, 0.0) then r
          else Math.atan r)
      | ("atan2", [sy, sx]) =>
          let val y = reqDouble (sy, "math:atan2")
              val x = reqDouble (sx, "math:atan2")
          in SOME (seqDouble (Math.atan2 (y, x))) end
      | ("pow", [sx, sy]) =>
          (case optDouble (sx, "math:pow") of
             NONE => SOME Xdm.empty
           | SOME x =>
               let
                 val y = reqDouble (sy, "math:pow")
                 val res =
                   if Real.== (y, 0.0) then 1.0
                   else if Real.== (x, 1.0) then 1.0
                   else if Real.isNan x orelse Real.isNan y then nan
                   else if Real.== (x, ~1.0) andalso not (Real.isFinite y) then 1.0
                   else Math.pow (x, y)
               in SOME (seqDouble res) end)
      | _ => NONE
    end

  (* ---- map: namespace ---- *)

  fun mapFindRec (ctx : XPathContext.dyn, item : Xdm.item, key : XdmAtomic.atomic, acc : Xdm.seq list) : Xdm.seq list =
    (XPathContext.tickStep (ctx, NONE);
     case item of
       Xdm.Map m =>
         let
           val acc1 =
             case Xdm.mapGet (m, key) of
               SOME v => v :: acc
             | NONE => acc
         in
           List.foldl (fn ((_, v), a) =>
             List.foldl (fn (it, a') => mapFindRec (ctx, it, key, a')) a (Xdm.toList v))
             acc1 (Xdm.mapEntries m)
         end
     | Xdm.Array arr =>
         List.foldl (fn (v, a) =>
           List.foldl (fn (it, a') => mapFindRec (ctx, it, key, a')) a (Xdm.toList v))
           acc (Xdm.arrayToList arr)
     | _ => acc)

  fun callMap (ctx : XPathContext.dyn, localName : string, args : Xdm.seq list) : Xdm.seq option =
    case (localName, args) of
      ("size", [ms]) =>
        SOME (seqInt (IntInf.fromInt (Xdm.mapSize (reqMap (ms, "map:size")))))
    | ("keys", [ms]) =>
        let val m = reqMap (ms, "map:keys")
        in SOME (Xdm.fromList (List.map Xdm.Atomic (Xdm.mapKeys m))) end
    | ("contains", [ms, ks]) =>
        let val m = reqMap (ms, "map:contains")
            val k = reqSingleAtomic (ks, "map:contains")
        in SOME (seqBool (Xdm.mapContains (m, k))) end
    | ("get", [ms, ks]) =>
        let val m = reqMap (ms, "map:get")
            val k = reqSingleAtomic (ks, "map:get")
        in SOME (Option.getOpt (Xdm.mapGet (m, k), Xdm.empty)) end
    | ("put", [ms, ks, vs]) =>
        let val m = reqMap (ms, "map:put")
            val k = reqSingleAtomic (ks, "map:put")
        in SOME (Xdm.singleton (Xdm.Map (Xdm.mapPut (m, k, vs)))) end
    | ("entry", [ks, vs]) =>
        let val k = reqSingleAtomic (ks, "map:entry")
        in SOME (Xdm.singleton (Xdm.Map (Xdm.mapPut (Xdm.mapEmpty, k, vs)))) end
    | ("remove", [ms, ks]) =>
        let val m = reqMap (ms, "map:remove")
            val keys = atomize ks
        in SOME (Xdm.singleton (Xdm.Map (List.foldl (fn (k, acc) => Xdm.mapRemove (acc, k)) m keys))) end
    | ("find", [inp, ks]) =>
        let val k = reqSingleAtomic (ks, "map:find")
            val hits = List.rev (List.foldl (fn (it, a) => mapFindRec (ctx, it, k, a)) [] (Xdm.toList inp))
        in SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList hits))) end
    | ("for-each", [ms, fs]) =>
        let val m = reqMap (ms, "map:for-each")
            val f = reqFuncItemArity (fs, 2, "map:for-each")
            val pieces = List.map (fn (k, v) => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [seqAtomic k, v]))) (Xdm.mapEntries m)
        in SOME (concatSeqs pieces) end
    | ("merge", [mapsSeq]) =>
        callMap (ctx, "merge", [mapsSeq, Xdm.singleton (Xdm.Map Xdm.mapEmpty)])
    | ("merge", [mapsSeq, optsSeq]) =>
        let
          val opts = reqMap (optsSeq, "map:merge")
          val dupPolicy =
            case Xdm.mapGet (opts, mkString "duplicates") of
              NONE => "use-first"
            | SOME s => reqStringArg (s, "map:merge")
          val () =
            if dupPolicy = "use-first" orelse dupPolicy = "use-last" orelse
               dupPolicy = "use-any" orelse dupPolicy = "combine" orelse dupPolicy = "reject" then ()
            else XPathAst.fail ("FOJS0005", "Invalid map:merge duplicates option '" ^ dupPolicy ^ "'", NONE)
          fun mergeOne (it, acc) =
            case it of
              Xdm.Map m =>
                List.foldl (fn ((k, v), cur) =>
                  case Xdm.mapGet (cur, k) of
                    NONE => Xdm.mapPut (cur, k, v)
                  | SOME existing =>
                      (case dupPolicy of
                         "use-first" => cur
                       | "use-any" => cur
                       | "use-last" => Xdm.mapPut (cur, k, v)
                       | "combine" => Xdm.mapPut (cur, k, Xdm.append (existing, v))
                       | "reject" => XPathAst.fail ("FOJS0003", "Duplicate key in map:merge", NONE)
                       | _ => cur))
                  acc (Xdm.mapEntries m)
            | _ => XPathAst.fail ("XPTY0004", "map:merge expects sequence of maps", NONE)
        in
          SOME (Xdm.singleton (Xdm.Map (List.foldl mergeOne Xdm.mapEmpty (Xdm.toList mapsSeq))))
        end
    | _ => NONE

  (* ---- array: namespace ---- *)

  fun arrayFlattenSeq (ctx : XPathContext.dyn, s : Xdm.seq) : Xdm.item list =
    let
      fun walkSeq (sq, acc) =
        List.foldl (fn (it, a) =>
          (XPathContext.tickStep (ctx, NONE);
           case it of
             Xdm.Array arr => List.foldl (fn (m, a') => walkSeq (m, a')) a (Xdm.arrayToList arr)
           | other => other :: a)) acc (Xdm.toList sq)
    in
      List.rev (walkSeq (s, []))
    end

  fun reqArrayBound (iv : IntInf.int, maxAllowed : int, fnName : string) : int =
    if IntInf.< (iv, IntInf.fromInt 1) orelse IntInf.> (iv, IntInf.fromInt maxAllowed) then
      XPathAst.fail ("FOAY0001", fnName ^ " index " ^ IntInf.toString iv ^ " out of bounds", NONE)
    else IntInf.toInt iv

  fun callArray (ctx as XPathContext.Dyn d, localName : string, args : Xdm.seq list) : Xdm.seq option =
    case (localName, args) of
      ("size", [as']) =>
        SOME (seqInt (IntInf.fromInt (Xdm.arraySize (reqArray (as', "array:size")))))
    | ("get", [as', ps]) =>
        let val arr = reqArray (as', "array:get")
            val pos = reqArrayBound (reqIntInf (ps, "array:get"), Xdm.arraySize arr, "array:get")
        in SOME (Xdm.arrayGet (arr, pos)) end
    | ("put", [as', ps, vs]) =>
        let val arr = reqArray (as', "array:put")
            val pos = reqArrayBound (reqIntInf (ps, "array:put"), Xdm.arraySize arr, "array:put")
        in SOME (Xdm.singleton (Xdm.Array (Xdm.arrayPut (arr, pos, vs)))) end
    | ("append", [as', vs]) =>
        let val arr = reqArray (as', "array:append")
        in SOME (Xdm.singleton (Xdm.Array (Xdm.arrayAppend (arr, vs)))) end
    | ("subarray", [as', startS]) =>
        let val arr = reqArray (as', "array:subarray")
            val sz = Xdm.arraySize arr
            val st = reqArrayBound (reqIntInf (startS, "array:subarray"), sz + 1, "array:subarray")
        in SOME (Xdm.singleton (Xdm.Array (Xdm.arraySubarray (arr, st, sz - st + 1)))) end
    | ("subarray", [as', startS, lenS]) =>
        let val arr = reqArray (as', "array:subarray")
            val stInf = reqIntInf (startS, "array:subarray")
            val lnInf = reqIntInf (lenS, "array:subarray")
            val sz = Xdm.arraySize arr
        in
          if IntInf.< (lnInf, IntInf.fromInt 0) then
            XPathAst.fail ("FOAY0002", "array:subarray length cannot be negative", NONE)
          else
            let
              val st = reqArrayBound (stInf, sz + 1, "array:subarray")
              val maxLen = sz - (st - 1)
            in
              if IntInf.> (lnInf, IntInf.fromInt maxLen) then
                XPathAst.fail ("FOAY0001", "array:subarray bounds out of range", NONE)
              else
                SOME (Xdm.singleton (Xdm.Array (Xdm.arraySubarray (arr, st, IntInf.toInt lnInf))))
            end
        end
    | ("remove", [as', posSeq]) =>
        let
          val arr = reqArray (as', "array:remove")
          val sz = Xdm.arraySize arr
          fun atomToPos a =
            case #value a of
              XdmAtomic.AInteger iv => reqArrayBound (iv, sz, "array:remove")
            | XdmAtomic.AUntyped str =>
                ((case #value (XdmAtomic.parseLexical (XdmAtomic.Integer, str)) of
                    XdmAtomic.AInteger iv => reqArrayBound (iv, sz, "array:remove")
                  | _ => XPathAst.fail ("FORG0001", "Invalid integer in array:remove", NONE))
                 handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
            | _ => XPathAst.fail ("XPTY0004", "array:remove expects xs:integer*", NONE)
          val sortedPos = ListSort.sortUnique Int.compare (List.map atomToPos (atomize posSeq))
          val members = Xdm.arrayToList arr
          fun keep ([], _, _, acc) = List.rev acc
            | keep (x :: xs, idx, [], acc) = keep (xs, idx + 1, [], x :: acc)
            | keep (x :: xs, idx, p :: ps, acc) =
                if idx = p then keep (xs, idx + 1, ps, acc)
                else keep (xs, idx + 1, p :: ps, x :: acc)
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (keep (members, 1, sortedPos, [])))))
        end
    | ("insert-before", [as', posS, memberS]) =>
        let
          val arr = reqArray (as', "array:insert-before")
          val sz = Xdm.arraySize arr
          val pos = reqArrayBound (reqIntInf (posS, "array:insert-before"), sz + 1, "array:insert-before")
          val xs = Xdm.arrayToList arr
          val pre = List.take (xs, pos - 1)
          val post = List.drop (xs, pos - 1)
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (pre @ (memberS :: post)))))
        end
    | ("head", [as']) =>
        let val arr = reqArray (as', "array:head")
        in
          if Xdm.arraySize arr = 0 then XPathAst.fail ("FOAY0001", "array:head on empty array", NONE)
          else SOME (Xdm.arrayGet (arr, 1))
        end
    | ("tail", [as']) =>
        let val arr = reqArray (as', "array:tail")
            val sz = Xdm.arraySize arr
        in
          if sz = 0 then XPathAst.fail ("FOAY0001", "array:tail on empty array", NONE)
          else SOME (Xdm.singleton (Xdm.Array (Xdm.arraySubarray (arr, 2, sz - 1))))
        end
    | ("reverse", [as']) =>
        let val arr = reqArray (as', "array:reverse")
        in SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.rev (Xdm.arrayToList arr))))) end
    | ("join", [arrsSeq]) =>
        let
          val lists =
            List.map (fn it =>
              case it of
                Xdm.Array a =>
                  (XPathContext.tickWork (ctx, Xdm.arraySize a, NONE); Xdm.arrayToList a)
              | _ => XPathAst.fail ("XPTY0004", "array:join expects array(*)*", NONE))
              (Xdm.toList arrsSeq)
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.concat lists))))
        end
    | ("for-each", [as', fs]) =>
        let val arr = reqArray (as', "array:for-each")
            val f = reqFuncItemArity (fs, 1, "array:for-each")
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList
            (List.map (fn m => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [m]))) (Xdm.arrayToList arr)))))
        end
    | ("filter", [as', fs]) =>
        let val arr = reqArray (as', "array:filter")
            val f = reqFuncItemArity (fs, 1, "array:filter")
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList
            (List.filter (fn m => (XPathContext.tickStep (ctx, NONE); reqBool (invokeFunctionItem (f, [m]), "array:filter"))) (Xdm.arrayToList arr)))))
        end
    | ("fold-left", [as', zero, fs]) =>
        let val arr = reqArray (as', "array:fold-left")
            val f = reqFuncItemArity (fs, 2, "array:fold-left")
        in
          SOME (List.foldl (fn (m, acc) => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [acc, m]))) zero (Xdm.arrayToList arr))
        end
    | ("fold-right", [as', zero, fs]) =>
        let val arr = reqArray (as', "array:fold-right")
            val f = reqFuncItemArity (fs, 2, "array:fold-right")
        in
          SOME (List.foldl (fn (m, acc) => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [m, acc]))) zero (List.rev (Xdm.arrayToList arr)))
        end
    | ("for-each-pair", [a1s, a2s, fs]) =>
        let val a1 = Xdm.arrayToList (reqArray (a1s, "array:for-each-pair"))
            val a2 = Xdm.arrayToList (reqArray (a2s, "array:for-each-pair"))
            val f = reqFuncItemArity (fs, 2, "array:for-each-pair")
            fun zipApply (x :: xs, y :: ys, acc) =
                  (XPathContext.tickStep (ctx, NONE);
                   zipApply (xs, ys, invokeFunctionItem (f, [x, y]) :: acc))
              | zipApply (_, _, acc) = List.rev acc
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (zipApply (a1, a2, [])))))
        end
    | ("sort", [as']) =>
        callArray (ctx, "sort", [as', Xdm.empty])
    | ("sort", [as', collS]) =>
        let
          val arr = reqArray (as', "array:sort")
          val (_, cmp) = resolveCollation (ctx, optStringOpt (collS, "array:sort"))
          val keyed = List.map (fn m => (atomize m, m)) (Xdm.arrayToList arr)
          val sorted = stableMergeSort (fn ((k1, _), (k2, _)) => compareKeySeq (cmp, #implicitTz d) (k1, k2)) keyed
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map #2 sorted))))
        end
    | ("sort", [as', collS, keyFnS]) =>
        let
          val arr = reqArray (as', "array:sort")
          val (_, cmp) = resolveCollation (ctx, optStringOpt (collS, "array:sort"))
          val kf = reqFuncItemArity (keyFnS, 1, "array:sort")
          val keyed = List.map (fn m => (XPathContext.tickStep (ctx, NONE); (atomize (invokeFunctionItem (kf, [m])), m))) (Xdm.arrayToList arr)
          val sorted = stableMergeSort (fn ((k1, _), (k2, _)) => compareKeySeq (cmp, #implicitTz d) (k1, k2)) keyed
        in
          SOME (Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map #2 sorted))))
        end
    | ("flatten", [s]) =>
        SOME (Xdm.fromList (arrayFlattenSeq (ctx, s)))
    | _ => NONE

  (* ---- xs: constructor functions ---- *)

  fun callXs (XPathContext.Dyn d, localName : string, args : Xdm.seq list) : Xdm.seq option =
    case args of
      [s] =>
        let
          val isValidTarget =
            localName = "error" orelse
            (case XdmAtomic.builtinFromName localName of
               SOME XdmAtomic.AnyAtomicType => false
             | SOME XdmAtomic.Notation => false
             | SOME _ => true
             | NONE => false)
        in
          if not isValidTarget then NONE
          else
            case optSingleAtomic (s, "xs:" ^ localName) of
              NONE => SOME Xdm.empty
            | SOME a =>
                let
                  val q = {uri = SOME XPathAst.xsNs, localName = localName, prefix = SOME "xs"}
                  val res = castAtomicWith (#namespaces d, #defaultElementNs d, #typeCheckHook d, a, q)
                in
                  SOME (seqAtomic res)
                end
        end
    | _ => NONE

  (* ---- Main fn: dispatch + lookupBuiltin ---- *)

  fun callFn (ctx as XPathContext.Dyn d, localName : string, args : Xdm.seq list) : Xdm.seq option =
    let
      val tz = #implicitTz d
      fun getColl optSeq =
        case optSeq of
          NONE => resolveCollation (ctx, NONE)
        | SOME s => resolveCollation (ctx, optStringOpt (s, "fn:" ^ localName))

      fun getCurDt () =
        case #currentDateTime d of
          SOME dt => dt
        | NONE => XPathContext.nowDateTime ()

      fun minMax (isMax : bool, seqArg : Xdm.seq, collOpt : Xdm.seq option) : Xdm.seq =
        let
          val (_, cmp) = getColl collOpt
          val atoms0 = atomize seqArg
        in
          case atoms0 of
            [] => Xdm.empty
          | _ =>
              let
                val atoms =
                  List.map (fn a =>
                    if #builtin a = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble a)
                    else a) atoms0
                val hasNan = List.exists isNanAtomic atoms
              in
                if hasNan then
                  if not (List.all isNumericAtomic atoms) then
                    XPathAst.fail ("FORG0006", "Cannot mix numeric NaN with non-numeric items in fn:" ^ localName, NONE)
                  else if List.exists (fn a => #builtin a = XdmAtomic.Double) atoms then
                    seqDouble (Real.posInf - Real.posInf)
                  else
                    seqAtomic (mkFloat (Real32.fromLarge IEEEReal.TO_NEAREST (Real.posInf - Real.posInf)))
                else
                  let
                    val opStr = if isMax then "gt" else "lt"
                    (* Promote numerics to common type among arguments *)
                    val hasDbl = List.exists (fn a => #builtin a = XdmAtomic.Double) atoms
                    val hasFlt = List.exists (fn a => #builtin a = XdmAtomic.Float) atoms
                    val hasStr = List.exists (fn a => XdmAtomic.isSubtypeOf (#builtin a, XdmAtomic.String)) atoms
                    fun promote a =
                      if isNumericAtomic a then
                        if hasDbl then mkDouble (atomicToDouble a)
                        else if hasFlt then mkFloat (atomicToFloat a)
                        else a
                      else if hasStr andalso #builtin a = XdmAtomic.AnyURI then
                        mkString (XdmAtomic.canonicalString a)
                      else a
                    val promoted = List.map promote atoms
                    val first = List.hd promoted
                    val rest = List.tl promoted
                    (* Validate singletons support ordered comparison *)
                    val () = ignore (compareAtomicOrder (cmp, tz) (first, first))
                    val best =
                      List.foldl (fn (x, acc) =>
                        if valueCompareAtom (cmp, tz) (opStr, x, acc) then x else acc)
                        first rest
                  in
                    seqAtomic best
                  end
              end
        end

      fun fnSum (seqArg : Xdm.seq, zeroOpt : Xdm.seq option) : Xdm.seq =
        let
          val atoms0 = atomize seqArg
          val zeroVal = Option.getOpt (zeroOpt, seqInt (IntInf.fromInt 0))
        in
          case atoms0 of
            [] => zeroVal
          | a :: rest =>
              let
                fun conv x = if #builtin x = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble x) else x
                val acc0 = conv a
                val () =
                  if isNumericAtomic acc0 orelse
                     #builtin acc0 = XdmAtomic.YearMonthDuration orelse
                     #builtin acc0 = XdmAtomic.DayTimeDuration then ()
                  else XPathAst.fail ("FORG0006", "Invalid argument type xs:" ^ XdmAtomic.builtinName (#builtin acc0) ^ " in fn:sum", NONE)
                fun step (x, acc) =
                  let val r = evalArith (tz, XPathAst.OpAdd, seqAtomic acc, seqAtomic (conv x))
                  in reqSingleAtomic (r, "fn:sum") end
              in
                seqAtomic (List.foldl step acc0 rest)
              end
        end

      fun fnAvg (seqArg : Xdm.seq) : Xdm.seq =
        let val atoms = atomize seqArg
        in
          case atoms of
            [] => Xdm.empty
          | _ =>
              let
                val total = fnSum (seqArg, NONE)
                val cnt = seqInt (IntInf.fromInt (List.length atoms))
              in
                evalArith (tz, XPathAst.OpDiv, total, cnt)
              end
        end

      fun sliceBounds (n : int, st : real, endR : real) : int * int =
        let
          val lo =
            if Real.<= (st, 1.0) then 1
            else if Real.> (st, Real.fromInt n) then n + 1
            else Real.trunc st
          val hi =
            if Real.<= (endR, 1.0) then 0
            else if Real.> (endR, Real.fromInt n) then n
            else Real.trunc endR
        in (lo, hi) end

      fun fnSubstring (sArg, startArg, lenOpt) =
        let
          val strVal = optStringArg (sArg, "fn:substring")
          val stRaw = reqDouble (startArg, "fn:substring")
          val lRawOpt = Option.map (fn ls => reqDouble (ls, "fn:substring")) lenOpt
        in
          if Real.isNan stRaw orelse Real.== (stRaw, Real.posInf) then seqString ""
          else
            let
              val st = roundDouble (stRaw, 0, false)
              val endR =
                case lRawOpt of
                  NONE => Real.posInf
                | SOME lRaw =>
                    if Real.isNan lRaw then Real.posInf - Real.posInf
                    else st + roundDouble (lRaw, 0, false)
            in
              if Real.isNan endR then seqString ""
              else
                let
                  val cps = Vector.fromList (Utf8.explode strVal)
                  val n = Vector.length cps
                  val (lo, hi) = sliceBounds (n, st, endR)
                  fun loop (i, acc) =
                    if i > hi then Utf8.implode (List.rev acc)
                    else
                      let val p = Real.fromInt i
                      in
                        if Real.>= (p, st) andalso Real.< (p, endR) then
                          loop (i + 1, Vector.sub (cps, i - 1) :: acc)
                        else loop (i + 1, acc)
                      end
                in
                  if lo > hi then seqString "" else seqString (loop (lo, []))
                end
            end
        end

      fun fnSubsequence (seqArg, startArg, lenOpt) =
        let
          val stRaw = reqDouble (startArg, "fn:subsequence")
          val lRawOpt = Option.map (fn ls => reqDouble (ls, "fn:subsequence")) lenOpt
        in
          if Real.isNan stRaw orelse Real.== (stRaw, Real.posInf) then Xdm.empty
          else
            let
              val st = roundDouble (stRaw, 0, false)
              val endR =
                case lRawOpt of
                  NONE => Real.posInf
                | SOME lRaw =>
                    if Real.isNan lRaw then Real.posInf - Real.posInf
                    else st + roundDouble (lRaw, 0, false)
            in
              if Real.isNan endR then Xdm.empty
              else
                let
                  val items = Vector.fromList (Xdm.toList seqArg)
                  val n = Vector.length items
                  val (lo, hi) = sliceBounds (n, st, endR)
                  fun loop (i, acc) =
                    if i > hi then Xdm.fromList (List.rev acc)
                    else
                      let val p = Real.fromInt i
                      in
                        if Real.>= (p, st) andalso Real.< (p, endR) then
                          loop (i + 1, Vector.sub (items, i - 1) :: acc)
                        else loop (i + 1, acc)
                      end
                in
                  if lo > hi then Xdm.empty else loop (lo, [])
                end
            end
        end

      fun splitTextLines (txt : string) : string list =
        let
          val n = size txt
          fun loop (i, start, acc) =
            if i >= n then
              let val tail = if start < n then String.substring (txt, start, n - start) :: acc else acc
              in List.rev tail end
            else
              let val c = String.sub (txt, i)
              in
                if c = #"\r" then
                  let val nextI = if i + 1 < n andalso String.sub (txt, i + 1) = #"\n" then i + 2 else i + 1
                  in loop (nextI, nextI, String.substring (txt, start, i - start) :: acc) end
                else if c = #"\n" then
                  loop (i + 1, i + 1, String.substring (txt, start, i - start) :: acc)
                else loop (i + 1, start, acc)
              end
        in
          loop (0, 0, [])
        end

      fun loadTextHelper (uriSeq, encOptSeq, fnName) =
        case optStringOpt (uriSeq, fnName) of
          NONE => NONE
        | SOME uStr =>
            let
              val encOpt =
                case encOptSeq of
                  NONE => NONE
                | SOME es =>
                    (case optStringOpt (es, fnName) of
                       NONE => NONE
                     | SOME encName =>
                         (case Encoding.fromName encName of
                            SOME sc => SOME sc
                          | NONE => XPathAst.fail ("FOUT1190", "Unsupported encoding '" ^ encName ^ "'", NONE)))
              val uri = resolveUriHelper (ctx, uStr, NONE)
            in
              (#loadText (#resolver d)) (uri, encOpt)
            end
    in
      case (localName, args) of
        (* ---- Accessors ---- *)
        ("node-name", []) =>
          (case Xdm.nodeName (reqContextNode (ctx, "fn:node-name")) of
             SOME q => SOME (seqAtomic (mkQName q))
           | NONE => SOME Xdm.empty)
      | ("node-name", [s]) =>
          (case optNodeArg (ctx, [s], "fn:node-name") of
             NONE => SOME Xdm.empty
           | SOME n => (case Xdm.nodeName n of SOME q => SOME (seqAtomic (mkQName q)) | NONE => SOME Xdm.empty))
      | ("nilled", []) =>
          let val n = reqContextNode (ctx, "fn:nilled")
          in SOME (if Xdm.nodeKind n = Xdm.ElementNode then seqBool (Xdm.isNilled n) else Xdm.empty) end
      | ("nilled", [s]) =>
          (case optNodeArg (ctx, [s], "fn:nilled") of
             NONE => SOME Xdm.empty
           | SOME n => SOME (if Xdm.nodeKind n = Xdm.ElementNode then seqBool (Xdm.isNilled n) else Xdm.empty))
      | ("string", []) =>
          SOME (seqString (stringValueOfItem (reqContextItem (ctx, "fn:string"))))
      | ("string", [s]) =>
          SOME (seqString (stringValueOfSeq s))
      | ("data", []) =>
          SOME (Xdm.fromList (List.map Xdm.Atomic (atomizeItem (reqContextItem (ctx, "fn:data")))))
      | ("data", [s]) =>
          SOME (Xdm.fromList (List.map Xdm.Atomic (atomize s)))
      | ("base-uri", []) =>
          (case Xdm.baseUri (reqContextNode (ctx, "fn:base-uri")) of
             SOME u => SOME (seqAtomic (mkAnyURI (Uri.toString u)))
           | NONE => SOME Xdm.empty)
      | ("base-uri", [s]) =>
          (case optNodeArg (ctx, [s], "fn:base-uri") of
             NONE => SOME Xdm.empty
           | SOME n => (case Xdm.baseUri n of SOME u => SOME (seqAtomic (mkAnyURI (Uri.toString u))) | NONE => SOME Xdm.empty))
      | ("document-uri", []) =>
          (case Xdm.documentUri (reqContextNode (ctx, "fn:document-uri")) of
             SOME u => SOME (seqAtomic (mkAnyURI (Uri.toString u)))
           | NONE => SOME Xdm.empty)
      | ("document-uri", [s]) =>
          (case optNodeArg (ctx, [s], "fn:document-uri") of
             NONE => SOME Xdm.empty
           | SOME n => (case Xdm.documentUri n of SOME u => SOME (seqAtomic (mkAnyURI (Uri.toString u))) | NONE => SOME Xdm.empty))

        (* ---- Errors & Diagnostics ---- *)
      | ("error", []) => XPathAst.fail ("FOER0000", "Unidentified error raised by fn:error()", NONE)
      | ("error", [codeS]) =>
          let val q = case optSingleAtomic (codeS, "fn:error") of
                        NONE => XPathAst.errorQName "FOER0000"
                      | SOME a => (case #value a of XdmAtomic.AQName qn => qn | _ => XPathAst.fail ("XPTY0004", "fn:error code must be xs:QName?", NONE))
          in XPathAst.failQ (q, "Error raised by fn:error()", NONE) end
      | ("error", [codeS, descS]) =>
          let val q = case optSingleAtomic (codeS, "fn:error") of
                        NONE => XPathAst.errorQName "FOER0000"
                      | SOME a => (case #value a of XdmAtomic.AQName qn => qn | _ => XPathAst.fail ("XPTY0004", "fn:error code must be xs:QName?", NONE))
              val msg = reqStringArg (descS, "fn:error")
          in XPathAst.failQ (q, msg, NONE) end
      | ("error", [codeS, descS, _]) =>
          callFn (ctx, "error", [codeS, descS])
      | ("trace", [v]) => SOME v
      | ("trace", [v, _]) => SOME v

        (* ---- Numeric ---- *)
      | ("abs", [s]) => SOME (fnAbs s)
      | ("ceiling", [s]) => SOME (fnFloorCeil (true, s))
      | ("floor", [s]) => SOME (fnFloorCeil (false, s))
      | ("round", [_]) => SOME (fnRound (false, args))
      | ("round", [_, _]) => SOME (fnRound (false, args))
      | ("round-half-to-even", [_]) => SOME (fnRound (true, args))
      | ("round-half-to-even", [_, _]) => SOME (fnRound (true, args))
      | ("number", []) => SOME (fnNumber (ctx, []))
      | ("number", [s]) => SOME (fnNumber (ctx, [s]))
      | ("format-number", [v, p]) =>
          SOME (seqString (formatNumber (optSingleAtomic (v, "fn:format-number"), reqStringArg (p, "fn:format-number"))))
      | ("format-number", [v, p, _]) =>
          SOME (seqString (formatNumber (optSingleAtomic (v, "fn:format-number"), reqStringArg (p, "fn:format-number"))))
      | ("format-integer", [v, p]) =>
          (case optSingleAtomic (v, "fn:format-integer") of
             NONE => SOME (seqString "")
           | SOME _ => SOME (seqString (formatInteger (reqIntInf (v, "fn:format-integer"), reqStringArg (p, "fn:format-integer")))))
      | ("format-integer", [v, p, _]) =>
          callFn (ctx, "format-integer", [v, p])
      | ("random-number-generator", []) =>
          SOME (Xdm.singleton (Xdm.Map (makeRngMap (Random.fromEntropy ()))))
      | ("random-number-generator", [seedS]) =>
          let
            val gen =
              case optSingleAtomic (seedS, "fn:random-number-generator") of
                NONE => Random.fromEntropy ()
              | SOME a => Random.fromSeed (Random.hashString (XdmAtomic.canonicalString a))
          in SOME (Xdm.singleton (Xdm.Map (makeRngMap gen))) end

        (* ---- Strings ---- *)
      | ("codepoints-to-string", [s]) =>
          let
            val atoms = atomize s
            val () = XPathContext.tickWork (ctx, List.length atoms, NONE)
            fun toCp a =
              let
                val iv =
                  case #value a of
                    XdmAtomic.AInteger n => n
                  | XdmAtomic.AUntyped str =>
                      ((case #value (XdmAtomic.parseLexical (XdmAtomic.Integer, str)) of
                          XdmAtomic.AInteger n => n
                        | _ => XPathAst.fail ("FORG0001", "Invalid integer in fn:codepoints-to-string", NONE))
                       handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
                  | _ => XPathAst.fail ("XPTY0004", "codepoints-to-string expects xs:integer*", NONE)
                val cp = IntInf.toInt iv handle Overflow => ~1
              in
                if XmlName.isChar (XmlName.V1_0, cp) then cp
                else XPathAst.fail ("FOCH0001", "Invalid XML code point " ^ IntInf.toString iv, NONE)
              end
            val cps = List.map toCp atoms
          in SOME (seqString (Utf8.implode cps)) end
      | ("string-to-codepoints", [s]) =>
          let val strVal = optStringArg (s, "fn:string-to-codepoints")
          in SOME (Xdm.fromList (List.map (fn cp => Xdm.Atomic (mkIntFromInt cp)) (Utf8.explode strVal))) end
      | ("compare", [s1, s2]) =>
          callFn (ctx, "compare", [s1, s2, Xdm.empty])
      | ("compare", [s1, s2, collS]) =>
          (case (optStringOpt (s1, "fn:compare"), optStringOpt (s2, "fn:compare")) of
             (NONE, _) => SOME Xdm.empty
           | (_, NONE) => SOME Xdm.empty
           | (SOME a, SOME b) =>
               let val (_, cmp) = getColl (SOME collS)
                   val n = case cmp (a, b) of LESS => ~1 | EQUAL => 0 | GREATER => 1
               in SOME (seqInt (IntInf.fromInt n)) end)
      | ("codepoint-equal", [s1, s2]) =>
          (case (optStringOpt (s1, "fn:codepoint-equal"), optStringOpt (s2, "fn:codepoint-equal")) of
             (NONE, _) => SOME Xdm.empty
           | (_, NONE) => SOME Xdm.empty
           | (SOME a, SOME b) => SOME (seqBool (a = b)))
      | ("collation-key", [s]) =>
          callFn (ctx, "collation-key", [s, Xdm.empty])
      | ("collation-key", [s, collS]) =>
          let
            val strVal = reqStringArg (s, "fn:collation-key")
            val (uri, _) = getColl (SOME collS)
            val bytes = collationKeyBytes (uri, strVal)
          in
            SOME (seqAtomic {builtin = XdmAtomic.Base64Binary, typeName = NONE, value = XdmAtomic.ABase64Binary bytes})
          end
      | ("concat", _) =>
          if List.length args < 2 then NONE
          else
            let
              val parts = List.map (fn s =>
                case optSingleAtomic (s, "fn:concat") of
                  NONE => ""
                | SOME a => XdmAtomic.canonicalString a) args
              val totalBytes = List.foldl (fn (p, acc) => IntInf.+ (acc, IntInf.fromInt (size p))) (IntInf.fromInt 0) parts
              val () = XPathContext.tickWorkInf (ctx, totalBytes, NONE)
            in SOME (seqString (String.concat parts)) end
      | ("string-join", [ss]) =>
          callFn (ctx, "string-join", [ss, seqString ""])
      | ("string-join", [ss, sepS]) =>
          let
            val sep = reqStringArg (sepS, "fn:string-join")
            val parts = List.map XdmAtomic.canonicalString (atomize ss)
            val cnt = List.length parts
            val totalBytes =
              let
                val sumParts = List.foldl (fn (p, acc) => IntInf.+ (acc, IntInf.fromInt (size p))) (IntInf.fromInt 0) parts
                val sumSeps =
                  if cnt <= 1 then IntInf.fromInt 0
                  else IntInf.* (IntInf.fromInt (cnt - 1), IntInf.fromInt (size sep))
              in IntInf.+ (sumParts, sumSeps) end
            val () = XPathContext.tickWorkInf (ctx, totalBytes, NONE)
          in SOME (seqString (String.concatWith sep parts)) end
      | ("substring", [s, st]) => SOME (fnSubstring (s, st, NONE))
      | ("substring", [s, st, ln]) => SOME (fnSubstring (s, st, SOME ln))
      | ("string-length", []) =>
          SOME (seqInt (IntInf.fromInt (Utf8.size (stringValueOfItem (reqContextItem (ctx, "fn:string-length"))))))
      | ("string-length", [s]) =>
          SOME (seqInt (IntInf.fromInt (Utf8.size (optStringArg (s, "fn:string-length")))))
      | ("normalize-space", []) =>
          SOME (seqString (normalizeSpace (stringValueOfItem (reqContextItem (ctx, "fn:normalize-space")))))
      | ("normalize-space", [s]) =>
          SOME (seqString (normalizeSpace (optStringArg (s, "fn:normalize-space"))))
      | ("normalize-unicode", [s]) =>
          callFn (ctx, "normalize-unicode", [s, seqString "NFC"])
      | ("normalize-unicode", [s, formS]) =>
          let
            val strVal = optStringArg (s, "fn:normalize-unicode")
            val form = upperCaseUnicode (normalizeSpace (reqStringArg (formS, "fn:normalize-unicode")))
          in
            case form of
              "" => SOME (seqString strVal)
            | "NFC" => SOME (seqString (Normalize.nfc strVal))
            | "NFD" => SOME (seqString (Normalize.nfd strVal))
            | "NFKC" => SOME (seqString (Normalize.nfkc strVal))
            | "NFKD" => SOME (seqString (Normalize.nfkd strVal))
            | "FULLY-NORMALIZED" =>
                let val nfcStr = Normalize.nfc strVal
                in
                  case Utf8.explode nfcStr of
                    cp :: _ =>
                      if Normalize.combiningClass cp <> 0 then SOME (seqString (" " ^ nfcStr))
                      else SOME (seqString nfcStr)
                  | [] => SOME (seqString "")
                end
            | _ => XPathAst.fail ("FOCH0003", "Unsupported normalization form '" ^ form ^ "'", NONE)
          end
      | ("upper-case", [s]) =>
          SOME (seqString (upperCaseUnicode (optStringArg (s, "fn:upper-case"))))
      | ("lower-case", [s]) =>
          SOME (seqString (lowerCaseUnicode (optStringArg (s, "fn:lower-case"))))
      | ("translate", [argS, mapS, transS]) =>
          let
            val src = Utf8.explode (optStringArg (argS, "fn:translate"))
            val mapCps = Utf8.explode (reqStringArg (mapS, "fn:translate"))
            val tVec = Vector.fromList (Utf8.explode (reqStringArg (transS, "fn:translate")))
            val tLen = Vector.length tVec
            val tbl : int option IntTable.table = IntTable.new (Int.max (16, List.length mapCps))
            fun buildTbl ([], _) = ()
              | buildTbl (cp :: rest, idx) =
                  (if not (IntTable.member (tbl, cp)) then
                     IntTable.insert (tbl, cp, if idx < tLen then SOME (Vector.sub (tVec, idx)) else NONE)
                   else ();
                   buildTbl (rest, idx + 1))
            val () = buildTbl (mapCps, 0)
            fun tr (cp, acc) =
              case IntTable.find (tbl, cp) of
                NONE => cp :: acc
              | SOME NONE => acc
              | SOME (SOME replCp) => replCp :: acc
          in
            SOME (seqString (Utf8.implode (List.rev (List.foldl tr [] src))))
          end
      | ("contains", [s1, s2]) => callFn (ctx, "contains", [s1, s2, Xdm.empty])
      | ("contains", [s1, s2, collS]) =>
          let val (uri, cmp) = getColl (SOME collS)
              val a = optStringArg (s1, "fn:contains")
              val b = optStringArg (s2, "fn:contains")
          in SOME (seqBool (isSome (collationFind (cmp, uri, a, b)))) end
      | ("starts-with", [s1, s2]) => callFn (ctx, "starts-with", [s1, s2, Xdm.empty])
      | ("starts-with", [s1, s2, collS]) =>
          let val (uri, cmp) = getColl (SOME collS)
              val a = optStringArg (s1, "fn:starts-with")
              val b = optStringArg (s2, "fn:starts-with")
          in SOME (seqBool (collationStartsWith (cmp, uri, a, b))) end
      | ("ends-with", [s1, s2]) => callFn (ctx, "ends-with", [s1, s2, Xdm.empty])
      | ("ends-with", [s1, s2, collS]) =>
          let val (uri, cmp) = getColl (SOME collS)
              val a = optStringArg (s1, "fn:ends-with")
              val b = optStringArg (s2, "fn:ends-with")
          in SOME (seqBool (collationEndsWith (cmp, uri, a, b))) end
      | ("substring-before", [s1, s2]) => callFn (ctx, "substring-before", [s1, s2, Xdm.empty])
      | ("substring-before", [s1, s2, collS]) =>
          let val (uri, cmp) = getColl (SOME collS)
              val a = optStringArg (s1, "fn:substring-before")
              val b = optStringArg (s2, "fn:substring-before")
          in
            if b = "" then SOME (seqString "")
            else
              case collationFind (cmp, uri, a, b) of
                NONE => SOME (seqString "")
              | SOME (st, _) => SOME (seqString (String.substring (a, 0, st)))
          end
      | ("substring-after", [s1, s2]) => callFn (ctx, "substring-after", [s1, s2, Xdm.empty])
      | ("substring-after", [s1, s2, collS]) =>
          let val (uri, cmp) = getColl (SOME collS)
              val a = optStringArg (s1, "fn:substring-after")
              val b = optStringArg (s2, "fn:substring-after")
          in
            if b = "" then SOME (seqString a)
            else
              case collationFind (cmp, uri, a, b) of
                NONE => SOME (seqString "")
              | SOME (_, en) => SOME (seqString (String.extract (a, en, NONE)))
          end
      | ("contains-token", [inp, tokS]) => callFn (ctx, "contains-token", [inp, tokS, Xdm.empty])
      | ("contains-token", [inp, tokS, collS]) =>
          let
            val (_, cmp) = getColl (SOME collS)
            fun isXmlWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
            val target = Ascii.trimWith isXmlWs (reqStringArg (tokS, "fn:contains-token"))
            fun splitWs s = String.tokens isXmlWs s
          in
            if target = "" then SOME (seqBool false)
            else
              let
                val strs =
                  List.map (fn a =>
                    if isStringLike a then XdmAtomic.canonicalString a
                    else XPathAst.fail ("XPTY0004", "fn:contains-token expects xs:string* as first argument", NONE))
                    (atomize inp)
                val found = List.exists (fn s => List.exists (fn t => cmp (t, target) = EQUAL) (splitWs s)) strs
              in SOME (seqBool found) end
          end
      | ("matches", [inp, pat]) => callFn (ctx, "matches", [inp, pat, seqString ""])
      | ("matches", [inp, pat, fl]) =>
          let
            val s = optStringArg (inp, "fn:matches")
            val re = compileXPathRegex (ctx, reqStringArg (pat, "fn:matches"), reqStringArg (fl, "fn:matches"))
          in
            SOME (seqBool (Regex.isMatch (re, s)
              handle Regex.RegexError {code, message, ...} => XPathAst.fail (code, message, NONE)))
          end
      | ("replace", [inp, pat, rep]) => callFn (ctx, "replace", [inp, pat, rep, seqString ""])
      | ("replace", [inp, pat, rep, fl]) =>
          let
            val s = optStringArg (inp, "fn:replace")
            val re = compileXPathRegex (ctx, reqStringArg (pat, "fn:replace"), reqStringArg (fl, "fn:replace"))
            val rStr = reqStringArg (rep, "fn:replace")
            val () =
              if Regex.matchesZeroLength re then
                XPathAst.fail ("FORX0003", "Regular expression matches the zero-length string", NONE)
              else ()
            val () =
              case #maxSteps (#limits d) of
                NONE => ()
              | SOME _ =>
                  let
                    val ms =
                      Regex.findAll (re, s)
                      handle Regex.RegexError {code, message, ...} => XPathAst.fail (code, message, NONE)
                    val rLen = size rStr
                    fun countDollars (i, c) =
                      if i >= rLen then c
                      else countDollars (i + 1, if String.sub (rStr, i) = #"$" then c + 1 else c)
                    val nDollars = countDollars (0, 0)
                    val estBytes =
                      List.foldl (fn (m, acc) =>
                        let
                          val mLen = IntInf.fromInt (#length (#whole m))
                          val expLen = IntInf.+ (IntInf.fromInt rLen, IntInf.* (IntInf.fromInt nDollars, mLen))
                        in IntInf.+ (acc, expLen) end)
                        (IntInf.fromInt (size s)) ms
                  in
                    XPathContext.tickWorkInf (ctx, estBytes, NONE)
                  end
          in
            SOME (seqString (Regex.replace (re, s, rStr)
              handle Regex.RegexError {code, message, ...} => XPathAst.fail (code, message, NONE)))
          end
      | ("tokenize", [inp]) =>
          let val norm = normalizeSpace (optStringArg (inp, "fn:tokenize"))
          in
            if norm = "" then SOME Xdm.empty
            else
              let
                val parts = String.tokens (fn c => c = #" ") norm
                val () = XPathContext.tickWork (ctx, List.length parts, NONE)
              in SOME (Xdm.fromList (List.map (fn p => Xdm.Atomic (mkString p)) parts)) end
          end
      | ("tokenize", [inp, pat]) => callFn (ctx, "tokenize", [inp, pat, seqString ""])
      | ("tokenize", [inp, pat, fl]) =>
          let
            val s = optStringArg (inp, "fn:tokenize")
            val re = compileXPathRegex (ctx, reqStringArg (pat, "fn:tokenize"), reqStringArg (fl, "fn:tokenize"))
            val parts =
              Regex.tokenize (re, s)
              handle Regex.RegexError {code, message, ...} => XPathAst.fail (code, message, NONE)
            val () = XPathContext.tickWork (ctx, List.length parts, NONE)
          in
            SOME (Xdm.fromList (List.map (fn p => Xdm.Atomic (mkString p)) parts))
          end
      | ("analyze-string", [inp, pat]) => callFn (ctx, "analyze-string", [inp, pat, seqString ""])
      | ("analyze-string", [inp, pat, fl]) =>
          let
            val s = optStringArg (inp, "fn:analyze-string")
            val re = compileXPathRegex (ctx, reqStringArg (pat, "fn:analyze-string"), reqStringArg (fl, "fn:analyze-string"))
            val () =
              if Regex.matchesZeroLength re then
                XPathAst.fail ("FORX0003", "Regular expression matches the zero-length string", NONE)
              else ()
            val matches =
              Regex.findAll (re, s)
              handle Regex.RegexError {code, message, ...} => XPathAst.fail (code, message, NONE)
            val () = XPathContext.tickWork (ctx, List.length matches, NONE)
          in
            SOME (Xdm.singleton (Xdm.Node (buildAnalyzeStringFromMatches (s, matches))))
          end
      | ("encode-for-uri", [s]) => SOME (seqString (encodeForUri (optStringArg (s, "fn:encode-for-uri"))))
      | ("iri-to-uri", [s]) => SOME (seqString (iriToUri (optStringArg (s, "fn:iri-to-uri"))))
      | ("escape-html-uri", [s]) => SOME (seqString (escapeHtmlUri (optStringArg (s, "fn:escape-html-uri"))))

        (* ---- Booleans ---- *)
      | ("true", []) => SOME (seqBool true)
      | ("false", []) => SOME (seqBool false)
      | ("not", [s]) => SOME (seqBool (not (ebv s)))
      | ("boolean", [s]) => SOME (seqBool (ebv s))

        (* ---- Dates, Times, Durations ---- *)
      | ("dateTime", [ds, ts]) =>
          (case (optDate (ds, "fn:dateTime"), optTime (ts, "fn:dateTime")) of
             (NONE, _) => SOME Xdm.empty
           | (_, NONE) => SOME Xdm.empty
           | (SOME dt, SOME tm) =>
               let
                 val tzOpt =
                   case (#tzMinutes dt, #tzMinutes tm) of
                     (NONE, t2) => t2
                   | (t1, NONE) => t1
                   | (SOME t1, SOME t2) =>
                       if t1 = t2 then SOME t1
                       else XPathAst.fail ("FORG0008", "Arguments to fn:dateTime have different timezones", NONE)
                 val combined : XdmAtomic.date_time = {
                   year = #year dt, month = #month dt, day = #day dt,
                   hour = #hour tm, minute = #minute tm, second = #second tm,
                   tzMinutes = tzOpt
                 }
               in
                 SOME (seqAtomic {builtin = XdmAtomic.DateTime, typeName = NONE, value = XdmAtomic.ADateTime combined})
               end)
      | ("years-from-duration", [s]) =>
          (case optDuration (s, "fn:years-from-duration") of
             NONE => SOME Xdm.empty
           | SOME dur => SOME (seqInt (IntInf.quot (#months dur, IntInf.fromInt 12))))
      | ("months-from-duration", [s]) =>
          (case optDuration (s, "fn:months-from-duration") of
             NONE => SOME Xdm.empty
           | SOME dur => SOME (seqInt (IntInf.rem (#months dur, IntInf.fromInt 12))))
      | ("days-from-duration", [s]) =>
          (case optDuration (s, "fn:days-from-duration") of
             NONE => SOME Xdm.empty
           | SOME dur =>
               let val totalSec = XdmDecimal.toIntInfTrunc (#seconds dur)
               in SOME (seqInt (IntInf.quot (totalSec, IntInf.fromInt 86400))) end)
      | ("hours-from-duration", [s]) =>
          (case optDuration (s, "fn:hours-from-duration") of
             NONE => SOME Xdm.empty
           | SOME dur =>
               let val rem = IntInf.rem (XdmDecimal.toIntInfTrunc (#seconds dur), IntInf.fromInt 86400)
               in SOME (seqInt (IntInf.quot (rem, IntInf.fromInt 3600))) end)
      | ("minutes-from-duration", [s]) =>
          (case optDuration (s, "fn:minutes-from-duration") of
             NONE => SOME Xdm.empty
           | SOME dur =>
               let val rem = IntInf.rem (XdmDecimal.toIntInfTrunc (#seconds dur), IntInf.fromInt 3600)
               in SOME (seqInt (IntInf.quot (rem, IntInf.fromInt 60))) end)
      | ("seconds-from-duration", [s]) =>
          (case optDuration (s, "fn:seconds-from-duration") of
             NONE => SOME Xdm.empty
           | SOME dur =>
               let val wholeMins = IntInf.quot (XdmDecimal.toIntInfTrunc (#seconds dur), IntInf.fromInt 60)
                   val remSecs = XdmDecimal.sub (#seconds dur, XdmDecimal.fromIntInf (IntInf.* (wholeMins, IntInf.fromInt 60)))
               in SOME (seqAtomic (mkDec remSecs)) end)
      | ("year-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:year-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (valOf (#year dt))))
      | ("month-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:month-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#month dt)))))
      | ("day-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:day-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#day dt)))))
      | ("hours-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:hours-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#hour dt)))))
      | ("minutes-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:minutes-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#minute dt)))))
      | ("seconds-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:seconds-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqAtomic (mkDec (valOf (#second dt)))))
      | ("timezone-from-dateTime", [s]) =>
          (case optDateTime (s, "fn:timezone-from-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (tzDurationOf dt))
      | ("year-from-date", [s]) =>
          (case optDate (s, "fn:year-from-date") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (valOf (#year dt))))
      | ("month-from-date", [s]) =>
          (case optDate (s, "fn:month-from-date") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#month dt)))))
      | ("day-from-date", [s]) =>
          (case optDate (s, "fn:day-from-date") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#day dt)))))
      | ("timezone-from-date", [s]) =>
          (case optDate (s, "fn:timezone-from-date") of NONE => SOME Xdm.empty | SOME dt => SOME (tzDurationOf dt))
      | ("hours-from-time", [s]) =>
          (case optTime (s, "fn:hours-from-time") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#hour dt)))))
      | ("minutes-from-time", [s]) =>
          (case optTime (s, "fn:minutes-from-time") of NONE => SOME Xdm.empty | SOME dt => SOME (seqInt (IntInf.fromInt (valOf (#minute dt)))))
      | ("seconds-from-time", [s]) =>
          (case optTime (s, "fn:seconds-from-time") of NONE => SOME Xdm.empty | SOME dt => SOME (seqAtomic (mkDec (valOf (#second dt)))))
      | ("timezone-from-time", [s]) =>
          (case optTime (s, "fn:timezone-from-time") of NONE => SOME Xdm.empty | SOME dt => SOME (tzDurationOf dt))
      | ("adjust-dateTime-to-timezone", [s]) =>
          (case optDateTime (s, "fn:adjust-dateTime-to-timezone") of
             NONE => SOME Xdm.empty
           | SOME dt => SOME (seqAtomic {builtin = XdmAtomic.DateTime, typeName = NONE, value = XdmAtomic.ADateTime (adjustTz (dt, SOME tz, false))}))
      | ("adjust-dateTime-to-timezone", [s, tzS]) =>
          (case optDateTime (s, "fn:adjust-dateTime-to-timezone") of
             NONE => SOME Xdm.empty
           | SOME dt =>
               let val targetTz = Option.map checkTzDuration (optDayTimeDuration (tzS, "fn:adjust-dateTime-to-timezone"))
               in SOME (seqAtomic {builtin = XdmAtomic.DateTime, typeName = NONE, value = XdmAtomic.ADateTime (adjustTz (dt, targetTz, false))}) end)
      | ("adjust-date-to-timezone", [s]) =>
          (case optDate (s, "fn:adjust-date-to-timezone") of
             NONE => SOME Xdm.empty
           | SOME dt => SOME (seqAtomic {builtin = XdmAtomic.Date, typeName = NONE, value = XdmAtomic.ADate (adjustTz (dt, SOME tz, false))}))
      | ("adjust-date-to-timezone", [s, tzS]) =>
          (case optDate (s, "fn:adjust-date-to-timezone") of
             NONE => SOME Xdm.empty
           | SOME dt =>
               let val targetTz = Option.map checkTzDuration (optDayTimeDuration (tzS, "fn:adjust-date-to-timezone"))
               in SOME (seqAtomic {builtin = XdmAtomic.Date, typeName = NONE, value = XdmAtomic.ADate (adjustTz (dt, targetTz, false))}) end)
      | ("adjust-time-to-timezone", [s]) =>
          (case optTime (s, "fn:adjust-time-to-timezone") of
             NONE => SOME Xdm.empty
           | SOME dt => SOME (seqAtomic {builtin = XdmAtomic.Time, typeName = NONE, value = XdmAtomic.ATime (adjustTz (dt, SOME tz, true))}))
      | ("adjust-time-to-timezone", [s, tzS]) =>
          (case optTime (s, "fn:adjust-time-to-timezone") of
             NONE => SOME Xdm.empty
           | SOME dt =>
               let val targetTz = Option.map checkTzDuration (optDayTimeDuration (tzS, "fn:adjust-time-to-timezone"))
               in SOME (seqAtomic {builtin = XdmAtomic.Time, typeName = NONE, value = XdmAtomic.ATime (adjustTz (dt, targetTz, true))}) end)
      | ("format-dateTime", [v, p]) =>
          (case optDateTime (v, "fn:format-dateTime") of NONE => SOME Xdm.empty | SOME dt => SOME (seqString (formatDateTimePic (dt, reqStringArg (p, "fn:format-dateTime"), true, true))))
      | ("format-dateTime", [v, p, _, _, _]) => callFn (ctx, "format-dateTime", [v, p])
      | ("format-date", [v, p]) =>
          (case optDate (v, "fn:format-date") of NONE => SOME Xdm.empty | SOME dt => SOME (seqString (formatDateTimePic (dt, reqStringArg (p, "fn:format-date"), true, false))))
      | ("format-date", [v, p, _, _, _]) => callFn (ctx, "format-date", [v, p])
      | ("format-time", [v, p]) =>
          (case optTime (v, "fn:format-time") of NONE => SOME Xdm.empty | SOME dt => SOME (seqString (formatDateTimePic (dt, reqStringArg (p, "fn:format-time"), false, true))))
      | ("format-time", [v, p, _, _, _]) => callFn (ctx, "format-time", [v, p])
      | ("parse-ietf-date", [s]) =>
          (case optStringOpt (s, "fn:parse-ietf-date") of
             NONE => SOME Xdm.empty
           | SOME raw => SOME (seqAtomic (parseIetfDate raw)))

        (* ---- QNames ---- *)
      | ("QName", [uriS, qnameS]) =>
          let
            val uriOpt =
              case optStringOpt (uriS, "fn:QName") of
                NONE => NONE
              | SOME "" => NONE
              | SOME u => SOME u
            val qStr = reqStringArg (qnameS, "fn:QName")
          in
            case XmlName.splitQName qStr of
              NONE => XPathAst.fail ("FOCA0002", "Invalid lexical QName '" ^ qStr ^ "'", NONE)
            | SOME (NONE, loc) => SOME (seqAtomic (mkQName {uri = uriOpt, localName = loc, prefix = NONE}))
            | SOME (SOME pref, loc) =>
                if not (isSome uriOpt) then
                  XPathAst.fail ("FOCA0002", "Prefixed QName '" ^ qStr ^ "' requires non-empty namespace URI", NONE)
                else SOME (seqAtomic (mkQName {uri = uriOpt, localName = loc, prefix = SOME pref}))
          end
      | ("resolve-QName", [qS, elemS]) =>
          (case optStringOpt (qS, "fn:resolve-QName") of
             NONE => SOME Xdm.empty
           | SOME qStr =>
               let
                 val el =
                   case Xdm.toList elemS of
                     [Xdm.Node n] =>
                       if Xdm.nodeKind n = Xdm.ElementNode then n
                       else XPathAst.fail ("XPTY0004", "Second argument to fn:resolve-QName must be an element", NONE)
                   | _ => XPathAst.fail ("XPTY0004", "Second argument to fn:resolve-QName must be an element", NONE)
                 val nsList = Xdm.namespaces el
               in
                 case XmlName.splitQName (normalizeSpace qStr) of
                   NONE => XPathAst.fail ("FOCA0002", "Invalid QName '" ^ qStr ^ "'", NONE)
                 | SOME (NONE, loc) =>
                     let val defUri = case List.find (fn (p, _) => not (isSome p)) nsList of SOME (_, u) => SOME u | NONE => NONE
                     in SOME (seqAtomic (mkQName {uri = defUri, localName = loc, prefix = NONE})) end
                 | SOME (SOME pref, loc) =>
                     (case List.find (fn (p, _) => p = SOME pref) nsList of
                        SOME (_, u) => SOME (seqAtomic (mkQName {uri = SOME u, localName = loc, prefix = SOME pref}))
                      | NONE => XPathAst.fail ("FONS0004", "No namespace binding for prefix '" ^ pref ^ "' on element", NONE))
               end)
      | ("prefix-from-QName", [s]) =>
          (case optSingleAtomic (s, "fn:prefix-from-QName") of
             NONE => SOME Xdm.empty
           | SOME a =>
               (case #value a of
                  XdmAtomic.AQName q =>
                    (case #prefix q of
                       SOME p => SOME (seqAtomic {builtin = XdmAtomic.NCName, typeName = NONE, value = XdmAtomic.AString p})
                     | NONE => SOME Xdm.empty)
                | _ => XPathAst.fail ("XPTY0004", "Expected xs:QName", NONE)))
      | ("local-name-from-QName", [s]) =>
          (case optSingleAtomic (s, "fn:local-name-from-QName") of
             NONE => SOME Xdm.empty
           | SOME a =>
               (case #value a of
                  XdmAtomic.AQName q => SOME (seqAtomic {builtin = XdmAtomic.NCName, typeName = NONE, value = XdmAtomic.AString (#localName q)})
                | _ => XPathAst.fail ("XPTY0004", "Expected xs:QName", NONE)))
      | ("namespace-uri-from-QName", [s]) =>
          (case optSingleAtomic (s, "fn:namespace-uri-from-QName") of
             NONE => SOME Xdm.empty
           | SOME a =>
               (case #value a of
                  XdmAtomic.AQName q => SOME (seqAtomic (mkAnyURI (Option.getOpt (#uri q, ""))))
                | _ => XPathAst.fail ("XPTY0004", "Expected xs:QName", NONE)))
      | ("namespace-uri-for-prefix", [prefS, elemS]) =>
          let
            val prefOpt =
              case optStringOpt (prefS, "fn:namespace-uri-for-prefix") of
                NONE => NONE
              | SOME "" => NONE
              | SOME p => SOME p
            val el =
              case Xdm.toList elemS of
                [Xdm.Node n] => if Xdm.nodeKind n = Xdm.ElementNode then n else XPathAst.fail ("XPTY0004", "Expected element", NONE)
              | _ => XPathAst.fail ("XPTY0004", "Expected element", NONE)
          in
            case List.find (fn (p, _) => p = prefOpt) (Xdm.namespaces el) of
              SOME (_, u) => SOME (seqAtomic (mkAnyURI u))
            | NONE => SOME Xdm.empty
          end
      | ("in-scope-prefixes", [elemS]) =>
          let
            val el =
              case Xdm.toList elemS of
                [Xdm.Node n] => if Xdm.nodeKind n = Xdm.ElementNode then n else XPathAst.fail ("XPTY0004", "Expected element", NONE)
              | _ => XPathAst.fail ("XPTY0004", "Expected element", NONE)
            val prefs = List.map (fn (pOpt, _) => Xdm.Atomic (mkString (Option.getOpt (pOpt, "")))) (Xdm.namespaces el)
          in SOME (Xdm.fromList prefs) end

        (* ---- Nodes ---- *)
      | ("name", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:name") of
               NONE => SOME (seqString "")
             | SOME n => SOME (seqString (case Xdm.nodeName n of SOME q => XmlName.qualifiedName q | NONE => "")))
      | ("local-name", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:local-name") of
               NONE => SOME (seqString "")
             | SOME n => SOME (seqString (case Xdm.nodeName n of SOME q => #localName q | NONE => "")))
      | ("namespace-uri", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:namespace-uri") of
               NONE => SOME (seqAtomic (mkAnyURI ""))
             | SOME n => SOME (seqAtomic (mkAnyURI (case Xdm.nodeName n of SOME q => Option.getOpt (#uri q, "") | NONE => ""))))
      | ("lang", [langS]) =>
          SOME (seqBool (fnLang (optStringArg (langS, "fn:lang"), reqContextNode (ctx, "fn:lang"))))
      | ("lang", [langS, nodeS]) =>
          (case optNodeArg (ctx, [nodeS], "fn:lang") of
             NONE => XPathAst.fail ("XPTY0004", "Second argument to fn:lang must be a node", NONE)
           | SOME n => SOME (seqBool (fnLang (optStringArg (langS, "fn:lang"), n))))
      | ("root", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:root") of
               NONE => SOME Xdm.empty
             | SOME n => SOME (Xdm.singleton (Xdm.Node (Xdm.root n))))
      | ("path", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:path") of
               NONE => SOME Xdm.empty
             | SOME n => SOME (seqString (nodePath n)))
      | ("has-children", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:has-children") of
               NONE => SOME (seqBool false)
             | SOME n => SOME (seqBool (not (null (Xdm.children n)))))
      | ("innermost", [s]) =>
          SOME (Xdm.fromList (List.map Xdm.Node (fnInnermost (extractNodes s))))
      | ("outermost", [s]) =>
          SOME (Xdm.fromList (List.map Xdm.Node (fnOutermost (extractNodes s))))
      | ("id", [idS]) =>
          let
            val n = reqContextNode (ctx, "fn:id")
            val toks = List.concat (List.map (fn a =>
              if isStringLike a then String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (XdmAtomic.canonicalString a)
              else XPathAst.fail ("XPTY0004", "fn:id expects xs:string*", NONE)) (atomize idS))
          in SOME (Xdm.fromList (List.map Xdm.Node (fnIdLookup (false, toks, n)))) end
      | ("id", [idS, nodeS]) =>
          let
            val n = case optNodeArg (ctx, [nodeS], "fn:id") of SOME nd => nd | NONE => XPathAst.fail ("XPTY0004", "Expected node", NONE)
            val toks = List.concat (List.map (fn a =>
              if isStringLike a then String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (XdmAtomic.canonicalString a)
              else XPathAst.fail ("XPTY0004", "fn:id expects xs:string*", NONE)) (atomize idS))
          in SOME (Xdm.fromList (List.map Xdm.Node (fnIdLookup (false, toks, n)))) end
      | ("element-with-id", [idS]) =>
          let
            val n = reqContextNode (ctx, "fn:element-with-id")
            val toks = List.concat (List.map (fn a =>
              if isStringLike a then String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (XdmAtomic.canonicalString a)
              else XPathAst.fail ("XPTY0004", "fn:element-with-id expects xs:string*", NONE)) (atomize idS))
          in SOME (Xdm.fromList (List.map Xdm.Node (fnIdLookup (true, toks, n)))) end
      | ("element-with-id", [idS, nodeS]) =>
          let
            val n = case optNodeArg (ctx, [nodeS], "fn:element-with-id") of SOME nd => nd | NONE => XPathAst.fail ("XPTY0004", "Expected node", NONE)
            val toks = List.concat (List.map (fn a =>
              if isStringLike a then String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (XdmAtomic.canonicalString a)
              else XPathAst.fail ("XPTY0004", "fn:element-with-id expects xs:string*", NONE)) (atomize idS))
          in SOME (Xdm.fromList (List.map Xdm.Node (fnIdLookup (true, toks, n)))) end
      | ("idref", [idS]) =>
          let
            val n = reqContextNode (ctx, "fn:idref")
            val toks = List.concat (List.map (fn a =>
              if isStringLike a then String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (XdmAtomic.canonicalString a)
              else XPathAst.fail ("XPTY0004", "fn:idref expects xs:string*", NONE)) (atomize idS))
          in SOME (Xdm.fromList (List.map Xdm.Node (fnIdrefLookup (toks, n)))) end
      | ("idref", [idS, nodeS]) =>
          let
            val n = case optNodeArg (ctx, [nodeS], "fn:idref") of SOME nd => nd | NONE => XPathAst.fail ("XPTY0004", "Expected node", NONE)
            val toks = List.concat (List.map (fn a =>
              if isStringLike a then String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (XdmAtomic.canonicalString a)
              else XPathAst.fail ("XPTY0004", "fn:idref expects xs:string*", NONE)) (atomize idS))
          in SOME (Xdm.fromList (List.map Xdm.Node (fnIdrefLookup (toks, n)))) end
      | ("generate-id", _) =>
          if List.length args > 1 then NONE
          else
            (case optNodeArg (ctx, args, "fn:generate-id") of
               NONE => SOME (seqString "")
             | SOME n =>
                 let
                   val tid = Xdm.treeId n
                   val tidStr = if tid < 0 then "m" ^ Int.toString (Int.abs tid) else Int.toString tid
                   val rootN = Xdm.root n
                   val all = rootN :: Xdm.descendants rootN
                   fun findTarget (target, [], _) = 0
                     | findTarget (target, x :: xs, k) =
                         if Xdm.sameNode (x, target) then k
                         else findTarget (target, xs, k + 1)
                   val idStr =
                     case Xdm.nodeKind n of
                       Xdm.AttributeNode =>
                         (case Xdm.parent n of
                            NONE => "d" ^ tidStr ^ "a0"
                          | SOME p =>
                              "d" ^ tidStr ^ "e" ^ Int.toString (findTarget (p, all, 1)) ^
                              "a" ^ Int.toString (findTarget (n, Xdm.attributes p, 1)))
                     | Xdm.NamespaceNode =>
                         (case Xdm.parent n of
                            NONE => "d" ^ tidStr ^ "s0"
                          | SOME p =>
                              "d" ^ tidStr ^ "e" ^ Int.toString (findTarget (p, all, 1)) ^
                              "s" ^ Int.toString (findTarget (n, Xdm.namespaceNodes p, 1)))
                     | _ =>
                         "d" ^ tidStr ^ "n" ^ Int.toString (findTarget (n, all, 1))
                 in
                   SOME (seqString idStr)
                 end)

        (* ---- Sequences & Aggregates ---- *)
      | ("empty", [s]) => SOME (seqBool (Xdm.isEmpty s))
      | ("exists", [s]) => SOME (seqBool (not (Xdm.isEmpty s)))
      | ("head", [s]) =>
          (case Xdm.head s of SOME it => SOME (Xdm.singleton it) | NONE => SOME Xdm.empty)
      | ("tail", [s]) =>
          (case Xdm.uncons s of SOME (_, tl) => SOME tl | NONE => SOME Xdm.empty)
      | ("insert-before", [target, posS, inserts]) =>
          let
            val xs = Xdm.toList target
            val posInf = reqIntInf (posS, "fn:insert-before")
            val ins = Xdm.toList inserts
            val len = List.length xs
            val idx =
              if IntInf.<= (posInf, IntInf.fromInt 1) then 0
              else if IntInf.> (posInf, IntInf.fromInt len) then len
              else IntInf.toInt posInf - 1
          in
            SOME (Xdm.fromList (List.take (xs, idx) @ ins @ List.drop (xs, idx)))
          end
      | ("remove", [target, posS]) =>
          let
            val xs = Xdm.toList target
            val posInf = reqIntInf (posS, "fn:remove")
            val len = List.length xs
          in
            if IntInf.< (posInf, IntInf.fromInt 1) orelse IntInf.> (posInf, IntInf.fromInt len) then SOME target
            else
              let val pos = IntInf.toInt posInf
              in SOME (Xdm.fromList (List.take (xs, pos - 1) @ List.drop (xs, pos))) end
          end
      | ("reverse", [s]) => SOME (Xdm.fromList (List.rev (Xdm.toList s)))
      | ("subsequence", [s, st]) => SOME (fnSubsequence (s, st, NONE))
      | ("subsequence", [s, st, ln]) => SOME (fnSubsequence (s, st, SOME ln))
      | ("unordered", [s]) => SOME s
      | ("zero-or-one", [s]) =>
          let val xs = Xdm.toList s
          in if List.length xs <= 1 then SOME s else XPathAst.fail ("FORG0003", "fn:zero-or-one called with sequence of >1 items", NONE) end
      | ("one-or-more", [s]) =>
          if Xdm.isEmpty s then XPathAst.fail ("FORG0004", "fn:one-or-more called with empty sequence", NONE)
          else SOME s
      | ("exactly-one", [s]) =>
          let val xs = Xdm.toList s
          in if List.length xs = 1 then SOME s else XPathAst.fail ("FORG0005", "fn:exactly-one called with sequence of length " ^ Int.toString (List.length xs), NONE) end
      | ("distinct-values", [s]) => callFn (ctx, "distinct-values", [s, Xdm.empty])
      | ("distinct-values", [s, collS]) =>
          let
            val (collUri, cmp) = getColl (SOME collS)
            val atoms = atomize s
            val fastStr = (collUri = XPathAst.collationCodepoint orelse collUri = XPathAst.collationHtmlAscii)
            val seenStrs : unit StringTable.table = StringTable.new 16
            val seenInts : unit IntTable.table = IntTable.new 16
            val seenNan = ref false
            val hasNonIntNum = ref false
            fun eqDistinct (a, b) =
              (XPathContext.tickStep (ctx, NONE);
               (valueCompareAtom (cmp, tz) ("eq", a, b)) handle XPathAst.XPathError _ => false)
            fun loop ([], _, _, acc) = List.rev acc
              | loop (x :: xs, numAcc, otherAcc, acc) =
                  (XPathContext.tickStep (ctx, NONE);
                   if isNanAtomic x then
                     if !seenNan then loop (xs, numAcc, otherAcc, acc)
                     else (seenNan := true; loop (xs, numAcc, otherAcc, x :: acc))
                   else if fastStr andalso isStringLike x then
                     let
                       val rawK = XdmAtomic.canonicalString x
                       val k = if collUri = XPathAst.collationHtmlAscii then asciiLower rawK else rawK
                     in
                       if StringTable.member (seenStrs, k) then loop (xs, numAcc, otherAcc, acc)
                       else (StringTable.insert (seenStrs, k, ()); loop (xs, numAcc, otherAcc, x :: acc))
                     end
                   else if isNumericAtomic x then
                     case (#value x, !hasNonIntNum) of
                       (XdmAtomic.AInteger iv, false) =>
                         (case (SOME (IntInf.toInt iv) handle Overflow => NONE) of
                            SOME nInt =>
                              if IntTable.member (seenInts, nInt) then loop (xs, numAcc, otherAcc, acc)
                              else (IntTable.insert (seenInts, nInt, ()); loop (xs, x :: numAcc, otherAcc, x :: acc))
                          | NONE =>
                              (hasNonIntNum := true;
                               if List.exists (fn y => eqDistinct (x, y)) numAcc then loop (xs, numAcc, otherAcc, acc)
                               else loop (xs, x :: numAcc, otherAcc, x :: acc)))
                     | _ =>
                         (hasNonIntNum := true;
                          if List.exists (fn y => eqDistinct (x, y)) numAcc then loop (xs, numAcc, otherAcc, acc)
                          else loop (xs, x :: numAcc, otherAcc, x :: acc))
                   else
                     if List.exists (fn y => eqDistinct (x, y)) otherAcc then loop (xs, numAcc, otherAcc, acc)
                     else loop (xs, numAcc, x :: otherAcc, x :: acc))
          in
            SOME (Xdm.fromList (List.map Xdm.Atomic (loop (atoms, [], [], []))))
          end
      | ("index-of", [s, srch]) => callFn (ctx, "index-of", [s, srch, Xdm.empty])
      | ("index-of", [s, srch, collS]) =>
          let
            val (_, cmp) = getColl (SOME collS)
            val target = reqSingleAtomic (srch, "fn:index-of")
            val atoms = atomize s
            fun loop ([], _, acc) = List.rev acc
              | loop (x :: xs, idx, acc) =
                  let
                    val () = XPathContext.tickStep (ctx, NONE)
                    val hit = (valueCompareAtom (cmp, tz) ("eq", x, target)) handle XPathAst.XPathError _ => false
                  in loop (xs, idx + 1, if hit then Xdm.Atomic (mkIntFromInt idx) :: acc else acc) end
          in
            SOME (Xdm.fromList (loop (atoms, 1, [])))
          end
      | ("deep-equal", [s1, s2]) => callFn (ctx, "deep-equal", [s1, s2, Xdm.empty])
      | ("deep-equal", [s1, s2, collS]) =>
          let val (_, cmp) = getColl (SOME collS)
          in SOME (seqBool (deepEqualWith (cmp, tz) (s1, s2))) end
      | ("count", [s]) => SOME (seqInt (IntInf.fromInt (Xdm.count s)))
      | ("sum", [s]) => SOME (fnSum (s, NONE))
      | ("sum", [s, z]) => SOME (fnSum (s, SOME z))
      | ("avg", [s]) => SOME (fnAvg s)
      | ("min", [s]) => SOME (minMax (false, s, NONE))
      | ("min", [s, collS]) => SOME (minMax (false, s, SOME collS))
      | ("max", [s]) => SOME (minMax (true, s, NONE))
      | ("max", [s, collS]) => SOME (minMax (true, s, SOME collS))

        (* ---- URI / Documents / Parsing / Serialization / Transform ---- *)
      | ("resolve-uri", [relS]) =>
          (case optStringOpt (relS, "fn:resolve-uri") of
             NONE => SOME Xdm.empty
           | SOME rStr => SOME (seqAtomic (mkAnyURI (Uri.toString (resolveUriHelper (ctx, rStr, NONE))))))
      | ("resolve-uri", [relS, baseS]) =>
          (case optStringOpt (relS, "fn:resolve-uri") of
             NONE => SOME Xdm.empty
           | SOME rStr => SOME (seqAtomic (mkAnyURI (Uri.toString (resolveUriHelper (ctx, rStr, SOME (reqStringArg (baseS, "fn:resolve-uri"))))))))
      | ("doc", [uriS]) =>
          (case optStringOpt (uriS, "fn:doc") of
             NONE => SOME Xdm.empty
           | SOME uStr =>
               let val uri = resolveUriHelper (ctx, uStr, NONE)
               in
                 case (#loadDoc (#resolver d)) uri of
                   SOME nd => SOME (Xdm.singleton (Xdm.Node nd))
                 | NONE => XPathAst.fail ("FODC0002", "Document not available: " ^ Uri.toString uri, NONE)
               end)
      | ("doc-available", [uriS]) =>
          (case optStringOpt (uriS, "fn:doc-available") of
             NONE => SOME (seqBool false)
           | SOME uStr =>
               let
                 val ok =
                   (let val uri = resolveUriHelper (ctx, uStr, NONE)
                    in isSome ((#loadDoc (#resolver d)) uri) end)
                   handle XPathAst.XPathError _ => false
               in SOME (seqBool ok) end)
      | ("collection", []) =>
          (case (#loadCollection (#resolver d)) NONE of
             SOME seq => SOME seq
           | NONE => XPathAst.fail ("FODC0002", "Default collection not available", NONE))
      | ("collection", [uriS]) =>
          let
            val uriOpt = Option.map (fn uStr => resolveUriHelper (ctx, uStr, NONE)) (optStringOpt (uriS, "fn:collection"))
          in
            case (#loadCollection (#resolver d)) uriOpt of
              SOME seq => SOME seq
            | NONE => XPathAst.fail ("FODC0002", "Collection not available", NONE)
          end
      | ("uri-collection", []) =>
          (case (#loadCollection (#resolver d)) NONE of
             SOME seq => SOME seq
           | NONE => XPathAst.fail ("FODC0002", "Default URI collection not available", NONE))
      | ("uri-collection", [uriS]) => callFn (ctx, "collection", [uriS])
      | ("unparsed-text", [uriS]) =>
          (case optStringOpt (uriS, "fn:unparsed-text") of
             NONE => SOME Xdm.empty
           | SOME _ =>
               (case loadTextHelper (uriS, NONE, "fn:unparsed-text") of
                  SOME txt => SOME (seqString txt)
                | NONE => XPathAst.fail ("FOUT1170", "Unparsed text resource not available", NONE)))
      | ("unparsed-text", [uriS, encS]) =>
          (case optStringOpt (uriS, "fn:unparsed-text") of
             NONE => SOME Xdm.empty
           | SOME _ =>
               (case loadTextHelper (uriS, SOME encS, "fn:unparsed-text") of
                  SOME txt => SOME (seqString txt)
                | NONE => XPathAst.fail ("FOUT1170", "Unparsed text resource not available", NONE)))
      | ("unparsed-text-lines", [uriS]) =>
          (case optStringOpt (uriS, "fn:unparsed-text-lines") of
             NONE => SOME Xdm.empty
           | SOME _ =>
               (case loadTextHelper (uriS, NONE, "fn:unparsed-text-lines") of
                  NONE => XPathAst.fail ("FOUT1170", "Unparsed text resource not available", NONE)
                | SOME "" => SOME Xdm.empty
                | SOME txt =>
                    SOME (Xdm.fromList (List.map (fn l => Xdm.Atomic (mkString l)) (splitTextLines txt)))))
      | ("unparsed-text-lines", [uriS, encS]) =>
          (case optStringOpt (uriS, "fn:unparsed-text-lines") of
             NONE => SOME Xdm.empty
           | SOME _ =>
               (case loadTextHelper (uriS, SOME encS, "fn:unparsed-text-lines") of
                  NONE => XPathAst.fail ("FOUT1170", "Unparsed text resource not available", NONE)
                | SOME "" => SOME Xdm.empty
                | SOME txt =>
                    SOME (Xdm.fromList (List.map (fn l => Xdm.Atomic (mkString l)) (splitTextLines txt)))))
      | ("unparsed-text-available", [uriS]) =>
          let val ok = (isSome (loadTextHelper (uriS, NONE, "fn:unparsed-text-available"))) handle XPathAst.XPathError _ => false
          in SOME (seqBool ok) end
      | ("unparsed-text-available", [uriS, encS]) =>
          let val ok = (isSome (loadTextHelper (uriS, SOME encS, "fn:unparsed-text-available"))) handle XPathAst.XPathError _ => false
          in SOME (seqBool ok) end
      | ("available-environment-variables", []) => SOME Xdm.empty
      | ("environment-variable", [_]) => SOME Xdm.empty
      | ("parse-xml", [s]) =>
          (case optStringOpt (s, "fn:parse-xml") of
             NONE => SOME Xdm.empty
           | SOME xmlStr =>
               let
                 val doc = Xml.parse xmlStr
                   handle XmlPos.XmlError {message, ...} => XPathAst.fail ("FODC0006", "XML parse error: " ^ message, NONE)
               in SOME (Xdm.singleton (Xdm.Node (Xdm.fromDocument doc))) end)
      | ("parse-xml-fragment", [s]) =>
          (case optStringOpt (s, "fn:parse-xml-fragment") of
             NONE => SOME Xdm.empty
           | SOME fragStr =>
               let
                 val nodes = Xml.parseFragment XmlConfig.default fragStr
                   handle XmlPos.XmlError {message, ...} => XPathAst.fail ("FODC0006", "XML fragment parse error: " ^ message, NONE)
                 fun convNode (Xml.Element e) =
                       let
                         val attrs = List.map (fn a => Xdm.makeAttribute {name = #name a, value = #value a}) (#attributes e)
                         val nss = List.map (fn ns => (#prefix ns, #uri ns)) (#namespaces e)
                       in
                         Xdm.makeElement {name = #name e, attributes = attrs, namespaces = nss, children = List.map convNode (#children e), baseUri = NONE}
                       end
                   | convNode (Xml.Text t) = Xdm.makeText t
                   | convNode (Xml.Comment c) = Xdm.makeComment c
                   | convNode (Xml.PI {target, data}) = Xdm.makePI {target = target, data = data}
                   | convNode (Xml.UnexpandedEntity _) = Xdm.makeText ""
                 val docNode = Xdm.makeDocument {baseUri = NONE, children = List.map convNode nodes}
               in SOME (Xdm.singleton (Xdm.Node docNode)) end)
      | ("serialize", [s]) =>
          SOME (seqString (XdmSerialize.serializeString XdmSerialize.default s
            handle XdmSerialize.SerializationError {code, message} => XPathAst.fail (code, message, NONE)))
      | ("serialize", [s, pSeq]) =>
          let
            val params =
              case Xdm.toList pSeq of
                [] => XdmSerialize.default
              | [Xdm.Map m] => paramsFromMap m
              | [Xdm.Node n] => paramsFromElement n
              | _ => XPathAst.fail ("XPTY0004", "fn:serialize params must be a map(*) or serialization-parameters element", NONE)
          in
            SOME (seqString (XdmSerialize.serializeString params s
              handle XdmSerialize.SerializationError {code, message} => XPathAst.fail (code, message, NONE)))
          end
      | ("transform", [optsS]) =>
          let val opts = reqMap (optsS, "fn:transform")
          in
            case #transformHook d of
              SOME h => SOME (Xdm.singleton (Xdm.Map (h opts)))
            | NONE => XPathAst.fail ("FOXT0004", "fn:transform is disabled (no transform hook registered)", NONE)
          end

        (* ---- JSON ---- *)
      | ("parse-json", [s]) => callFn (ctx, "parse-json", [s, Xdm.singleton (Xdm.Map Xdm.mapEmpty)])
      | ("parse-json", [s, optsS]) =>
          (case optStringOpt (s, "fn:parse-json") of
             NONE => SOME Xdm.empty
           | SOME raw =>
               let
                 val {duplicates, ...} = parseJsonOptions (false, "use-first", SOME (reqMap (optsS, "fn:parse-json")))
                 val jv = Json.decode raw
                   handle JsonPos.JsonError e => XPathAst.fail ("FOJS0001", "JSON syntax error: " ^ #message e, NONE)
               in SOME (jsonValToXdm (duplicates, jv)) end)
      | ("json-doc", [u]) => callFn (ctx, "json-doc", [u, Xdm.singleton (Xdm.Map Xdm.mapEmpty)])
      | ("json-doc", [u, optsS]) =>
          (case optStringOpt (u, "fn:json-doc") of
             NONE => SOME Xdm.empty
           | SOME _ =>
               (case loadTextHelper (u, NONE, "fn:json-doc") of
                  SOME txt => callFn (ctx, "parse-json", [seqString txt, optsS])
                | NONE => XPathAst.fail ("FOUT1170", "JSON document not available", NONE)))
      | ("json-to-xml", [s]) => callFn (ctx, "json-to-xml", [s, Xdm.singleton (Xdm.Map Xdm.mapEmpty)])
      | ("json-to-xml", [s, optsS]) =>
          (case optStringOpt (s, "fn:json-to-xml") of
             NONE => SOME Xdm.empty
           | SOME raw =>
               let
                 val {duplicates, ...} = parseJsonOptions (true, "retain", SOME (reqMap (optsS, "fn:json-to-xml")))
                 val jv = Json.decode raw
                   handle JsonPos.JsonError e => XPathAst.fail ("FOJS0001", "JSON syntax error: " ^ #message e, NONE)
                 val rootEl = jsonValToXmlNode (duplicates, NONE, jv)
                 val doc = Xdm.makeDocument {baseUri = NONE, children = [rootEl]}
               in SOME (Xdm.singleton (Xdm.Node doc)) end)
      | ("xml-to-json", [nSeq]) => callFn (ctx, "xml-to-json", [nSeq, Xdm.singleton (Xdm.Map Xdm.mapEmpty)])
      | ("xml-to-json", [nSeq, optsS]) =>
          (case optNodeArg (ctx, [nSeq], "fn:xml-to-json") of
             NONE => SOME Xdm.empty
           | SOME nd =>
               let
                 val opts = reqMap (optsS, "fn:xml-to-json")
                 val indent =
                   case Xdm.mapGet (opts, mkString "indent") of
                     NONE => false
                   | SOME b => reqBool (b, "fn:xml-to-json")
                 val jv = xmlNodeToJsonVal nd
                 val out = if indent then Json.encodeIndented 2 jv else Json.encode jv
               in SOME (seqString out) end)

        (* ---- Higher-Order Functions ---- *)
      | ("function-lookup", [qS, arS]) =>
          let
            val q = reqQName (qS, "fn:function-lookup")
            val arInf = reqIntInf (arS, "fn:function-lookup")
            val arityOpt =
              if IntInf.< (arInf, IntInf.fromInt 0) then NONE
              else (SOME (IntInf.toInt arInf) handle Overflow => NONE)
          in
            case arityOpt of
              NONE => SOME Xdm.empty
            | SOME arity =>
                (case XPathContext.lookupCustomFunc (ctx, q, arity) of
                   SOME f =>
                     SOME (Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                       name = SOME q,
                       arity = arity,
                       call = fn callArgs =>
                         XPathContext.withCallDepthGuard (ctx, NONE, fn c' => f (c', callArgs))
                     })))
                 | NONE =>
                     (case lookupBuiltin (q, arity) of
                        SOME bf =>
                          SOME (Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                            name = SOME q,
                            arity = arity,
                            call = fn callArgs => bf (ctx, callArgs)
                          })))
                      | NONE => SOME Xdm.empty))
          end
      | ("function-name", [fs]) =>
          (case reqFuncItem (fs, "fn:function-name") of
             Xdm.Func f =>
               (case Xdm.funcName f of SOME q => SOME (seqAtomic (mkQName q)) | NONE => SOME Xdm.empty)
           | _ => SOME Xdm.empty)
      | ("function-arity", [fs]) =>
          (case reqFuncItem (fs, "fn:function-arity") of
             Xdm.Func f => SOME (seqInt (IntInf.fromInt (Xdm.funcArity f)))
           | Xdm.Map _ => SOME (seqInt (IntInf.fromInt 1))
           | Xdm.Array _ => SOME (seqInt (IntInf.fromInt 1))
           | _ => XPathAst.fail ("XPTY0004", "Expected function item", NONE))
      | ("for-each", [s, fs]) =>
          let val f = reqFuncItemArity (fs, 1, "fn:for-each")
              val pieces = List.map (fn it => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [Xdm.singleton it]))) (Xdm.toList s)
          in SOME (concatSeqs pieces) end
      | ("filter", [s, fs]) =>
          let val f = reqFuncItemArity (fs, 1, "fn:filter")
              val kept = List.filter (fn it => (XPathContext.tickStep (ctx, NONE); reqBool (invokeFunctionItem (f, [Xdm.singleton it]), "fn:filter"))) (Xdm.toList s)
          in SOME (Xdm.fromList kept) end
      | ("fold-left", [s, zero, fs]) =>
          let val f = reqFuncItemArity (fs, 2, "fn:fold-left")
          in SOME (List.foldl (fn (it, acc) => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [acc, Xdm.singleton it]))) zero (Xdm.toList s)) end
      | ("fold-right", [s, zero, fs]) =>
          let val f = reqFuncItemArity (fs, 2, "fn:fold-right")
          in SOME (List.foldl (fn (it, acc) => (XPathContext.tickStep (ctx, NONE); invokeFunctionItem (f, [Xdm.singleton it, acc]))) zero (List.rev (Xdm.toList s))) end
      | ("for-each-pair", [s1, s2, fs]) =>
          let val f = reqFuncItemArity (fs, 2, "fn:for-each-pair")
              fun zipApply (x :: xs, y :: ys, acc) =
                    (XPathContext.tickStep (ctx, NONE);
                     zipApply (xs, ys, invokeFunctionItem (f, [Xdm.singleton x, Xdm.singleton y]) :: acc))
                | zipApply (_, _, acc) = List.rev acc
          in SOME (concatSeqs (zipApply (Xdm.toList s1, Xdm.toList s2, []))) end
      | ("sort", [s]) => callFn (ctx, "sort", [s, Xdm.empty])
      | ("sort", [s, collS]) =>
          let
            val (_, cmp) = getColl (SOME collS)
            val keyed = List.map (fn it => (atomizeItem it, it)) (Xdm.toList s)
            val sorted = stableMergeSort (fn ((k1, _), (k2, _)) => compareKeySeq (cmp, tz) (k1, k2)) keyed
          in SOME (Xdm.fromList (List.map #2 sorted)) end
      | ("sort", [s, collS, kfS]) =>
          let
            val (_, cmp) = getColl (SOME collS)
            val kf = reqFuncItemArity (kfS, 1, "fn:sort")
            val keyed = List.map (fn it => (XPathContext.tickStep (ctx, NONE); (atomize (invokeFunctionItem (kf, [Xdm.singleton it])), it))) (Xdm.toList s)
            val sorted = stableMergeSort (fn ((k1, _), (k2, _)) => compareKeySeq (cmp, tz) (k1, k2)) keyed
          in SOME (Xdm.fromList (List.map #2 sorted)) end
      | ("apply", [fs, arrS]) =>
          let
            val f = reqFuncItem (fs, "fn:apply")
            val arr = reqArray (arrS, "fn:apply")
            val expectedArity =
              case f of Xdm.Func fi => Xdm.funcArity fi | _ => 1
          in
            if Xdm.arraySize arr <> expectedArity then
              XPathAst.fail ("FOAP0001", "fn:apply array size (" ^ Int.toString (Xdm.arraySize arr) ^ ") does not match function arity (" ^ Int.toString expectedArity ^ ")", NONE)
            else
              SOME (invokeFunctionItem (f, Xdm.arrayToList arr))
          end

        (* ---- Context functions ---- *)
      | ("position", []) =>
          let val _ = reqContextItem (ctx, "fn:position")
          in SOME (seqInt (IntInf.fromInt (#contextPos d))) end
      | ("last", []) =>
          let val _ = reqContextItem (ctx, "fn:last")
          in SOME (seqInt (IntInf.fromInt (#contextSize d))) end
      | ("current-dateTime", []) =>
          let val dt = getCurDt ()
          in SOME (seqAtomic {builtin = XdmAtomic.DateTimeStamp, typeName = NONE, value = XdmAtomic.ADateTime dt}) end
      | ("current-date", []) =>
          let val dt = getCurDt ()
              val dateOnly = {year = #year dt, month = #month dt, day = #day dt, hour = NONE, minute = NONE, second = NONE, tzMinutes = #tzMinutes dt}
          in SOME (seqAtomic {builtin = XdmAtomic.Date, typeName = NONE, value = XdmAtomic.ADate dateOnly}) end
      | ("current-time", []) =>
          let val dt = getCurDt ()
              val timeOnly = {year = NONE, month = NONE, day = NONE, hour = #hour dt, minute = #minute dt, second = #second dt, tzMinutes = #tzMinutes dt}
          in SOME (seqAtomic {builtin = XdmAtomic.Time, typeName = NONE, value = XdmAtomic.ATime timeOnly}) end
      | ("implicit-timezone", []) =>
          SOME (seqAtomic (mkDayTimeDur (XdmDecimal.fromInt (tz * 60))))
      | ("default-collation", []) => SOME (seqString (#defaultCollation d))
      | ("static-base-uri", []) =>
          (case #staticBaseUri d of
             SOME u => SOME (seqAtomic (mkAnyURI (Uri.toString u)))
           | NONE => SOME Xdm.empty)
      | ("default-language", []) =>
          SOME (seqAtomic {builtin = XdmAtomic.Language, typeName = NONE, value = XdmAtomic.AString "en"})
      | _ => NONE
    end

  and callBuiltin (ctx : XPathContext.dyn, q : XmlName.qname, args : Xdm.seq list) : Xdm.seq option =
    case #uri q of
      SOME u =>
        if u = XPathAst.fnNs then callFn (ctx, #localName q, args)
        else if u = XPathAst.mathNs then callMath (#localName q, args)
        else if u = XPathAst.mapNs then callMap (ctx, #localName q, args)
        else if u = XPathAst.arrayNs then callArray (ctx, #localName q, args)
        else if u = XPathAst.xsNs then callXs (ctx, #localName q, args)
        else NONE
    | NONE => NONE

  and builtinArityExists (q : XmlName.qname, arity : int) : bool =
    if arity < 0 then false
    else
      case #uri q of
        SOME u =>
          let val loc = #localName q
          in
            if u = XPathAst.fnNs then
              case (loc, arity) of
                ("concat", a) => a >= 2
              | ("node-name", 0) => true | ("node-name", 1) => true
              | ("nilled", 0) => true | ("nilled", 1) => true
              | ("string", 0) => true | ("string", 1) => true
              | ("data", 0) => true | ("data", 1) => true
              | ("base-uri", 0) => true | ("base-uri", 1) => true
              | ("document-uri", 0) => true | ("document-uri", 1) => true
              | ("error", 0) => true | ("error", 1) => true | ("error", 2) => true | ("error", 3) => true
              | ("trace", 1) => true | ("trace", 2) => true
              | ("abs", 1) => true | ("ceiling", 1) => true | ("floor", 1) => true
              | ("round", 1) => true | ("round", 2) => true
              | ("round-half-to-even", 1) => true | ("round-half-to-even", 2) => true
              | ("number", 0) => true | ("number", 1) => true
              | ("format-number", 2) => true | ("format-number", 3) => true
              | ("format-integer", 2) => true | ("format-integer", 3) => true
              | ("random-number-generator", 0) => true | ("random-number-generator", 1) => true
              | ("codepoints-to-string", 1) => true | ("string-to-codepoints", 1) => true
              | ("compare", 2) => true | ("compare", 3) => true
              | ("codepoint-equal", 2) => true
              | ("collation-key", 1) => true | ("collation-key", 2) => true
              | ("string-join", 1) => true | ("string-join", 2) => true
              | ("substring", 2) => true | ("substring", 3) => true
              | ("string-length", 0) => true | ("string-length", 1) => true
              | ("normalize-space", 0) => true | ("normalize-space", 1) => true
              | ("normalize-unicode", 1) => true | ("normalize-unicode", 2) => true
              | ("upper-case", 1) => true | ("lower-case", 1) => true
              | ("translate", 3) => true
              | ("contains", 2) => true | ("contains", 3) => true
              | ("starts-with", 2) => true | ("starts-with", 3) => true
              | ("ends-with", 2) => true | ("ends-with", 3) => true
              | ("substring-before", 2) => true | ("substring-before", 3) => true
              | ("substring-after", 2) => true | ("substring-after", 3) => true
              | ("contains-token", 2) => true | ("contains-token", 3) => true
              | ("matches", 2) => true | ("matches", 3) => true
              | ("replace", 3) => true | ("replace", 4) => true
              | ("tokenize", 1) => true | ("tokenize", 2) => true | ("tokenize", 3) => true
              | ("analyze-string", 2) => true | ("analyze-string", 3) => true
              | ("encode-for-uri", 1) => true | ("iri-to-uri", 1) => true | ("escape-html-uri", 1) => true
              | ("true", 0) => true | ("false", 0) => true | ("not", 1) => true | ("boolean", 1) => true
              | ("dateTime", 2) => true
              | ("years-from-duration", 1) => true | ("months-from-duration", 1) => true
              | ("days-from-duration", 1) => true | ("hours-from-duration", 1) => true
              | ("minutes-from-duration", 1) => true | ("seconds-from-duration", 1) => true
              | ("year-from-dateTime", 1) => true | ("month-from-dateTime", 1) => true
              | ("day-from-dateTime", 1) => true | ("hours-from-dateTime", 1) => true
              | ("minutes-from-dateTime", 1) => true | ("seconds-from-dateTime", 1) => true
              | ("timezone-from-dateTime", 1) => true
              | ("year-from-date", 1) => true | ("month-from-date", 1) => true
              | ("day-from-date", 1) => true | ("timezone-from-date", 1) => true
              | ("hours-from-time", 1) => true | ("minutes-from-time", 1) => true
              | ("seconds-from-time", 1) => true | ("timezone-from-time", 1) => true
              | ("adjust-dateTime-to-timezone", 1) => true | ("adjust-dateTime-to-timezone", 2) => true
              | ("adjust-date-to-timezone", 1) => true | ("adjust-date-to-timezone", 2) => true
              | ("adjust-time-to-timezone", 1) => true | ("adjust-time-to-timezone", 2) => true
              | ("format-dateTime", 2) => true | ("format-dateTime", 5) => true
              | ("format-date", 2) => true | ("format-date", 5) => true
              | ("format-time", 2) => true | ("format-time", 5) => true
              | ("parse-ietf-date", 1) => true
              | ("QName", 2) => true | ("resolve-QName", 2) => true
              | ("prefix-from-QName", 1) => true | ("local-name-from-QName", 1) => true
              | ("namespace-uri-from-QName", 1) => true | ("namespace-uri-for-prefix", 2) => true
              | ("in-scope-prefixes", 1) => true
              | ("name", 0) => true | ("name", 1) => true
              | ("local-name", 0) => true | ("local-name", 1) => true
              | ("namespace-uri", 0) => true | ("namespace-uri", 1) => true
              | ("lang", 1) => true | ("lang", 2) => true
              | ("root", 0) => true | ("root", 1) => true
              | ("path", 0) => true | ("path", 1) => true
              | ("has-children", 0) => true | ("has-children", 1) => true
              | ("innermost", 1) => true | ("outermost", 1) => true
              | ("id", 1) => true | ("id", 2) => true
              | ("element-with-id", 1) => true | ("element-with-id", 2) => true
              | ("idref", 1) => true | ("idref", 2) => true
              | ("generate-id", 0) => true | ("generate-id", 1) => true
              | ("empty", 1) => true | ("exists", 1) => true | ("head", 1) => true | ("tail", 1) => true
              | ("insert-before", 3) => true | ("remove", 2) => true | ("reverse", 1) => true
              | ("subsequence", 2) => true | ("subsequence", 3) => true | ("unordered", 1) => true
              | ("zero-or-one", 1) => true | ("one-or-more", 1) => true | ("exactly-one", 1) => true
              | ("distinct-values", 1) => true | ("distinct-values", 2) => true
              | ("index-of", 2) => true | ("index-of", 3) => true
              | ("deep-equal", 2) => true | ("deep-equal", 3) => true
              | ("count", 1) => true | ("avg", 1) => true
              | ("max", 1) => true | ("max", 2) => true
              | ("min", 1) => true | ("min", 2) => true
              | ("sum", 1) => true | ("sum", 2) => true
              | ("resolve-uri", 1) => true | ("resolve-uri", 2) => true
              | ("doc", 1) => true | ("doc-available", 1) => true
              | ("collection", 0) => true | ("collection", 1) => true
              | ("uri-collection", 0) => true | ("uri-collection", 1) => true
              | ("unparsed-text", 1) => true | ("unparsed-text", 2) => true
              | ("unparsed-text-lines", 1) => true | ("unparsed-text-lines", 2) => true
              | ("unparsed-text-available", 1) => true | ("unparsed-text-available", 2) => true
              | ("available-environment-variables", 0) => true | ("environment-variable", 1) => true
              | ("parse-xml", 1) => true | ("parse-xml-fragment", 1) => true
              | ("serialize", 1) => true | ("serialize", 2) => true
              | ("transform", 1) => true
              | ("parse-json", 1) => true | ("parse-json", 2) => true
              | ("json-doc", 1) => true | ("json-doc", 2) => true
              | ("json-to-xml", 1) => true | ("json-to-xml", 2) => true
              | ("xml-to-json", 1) => true | ("xml-to-json", 2) => true
              | ("function-lookup", 2) => true | ("function-name", 1) => true | ("function-arity", 1) => true
              | ("for-each", 2) => true | ("filter", 2) => true
              | ("fold-left", 3) => true | ("fold-right", 3) => true
              | ("for-each-pair", 3) => true
              | ("sort", 1) => true | ("sort", 2) => true | ("sort", 3) => true
              | ("apply", 2) => true
              | ("position", 0) => true | ("last", 0) => true
              | ("current-dateTime", 0) => true | ("current-date", 0) => true | ("current-time", 0) => true
              | ("implicit-timezone", 0) => true | ("default-collation", 0) => true
              | ("static-base-uri", 0) => true | ("default-language", 0) => true
              | _ => false
            else if u = XPathAst.mathNs then
              case (loc, arity) of
                ("pi", 0) => true
              | ("exp", 1) => true | ("exp10", 1) => true | ("log", 1) => true | ("log10", 1) => true
              | ("pow", 2) => true | ("sqrt", 1) => true
              | ("sin", 1) => true | ("cos", 1) => true | ("tan", 1) => true
              | ("asin", 1) => true | ("acos", 1) => true | ("atan", 1) => true | ("atan2", 2) => true
              | _ => false
            else if u = XPathAst.mapNs then
              case (loc, arity) of
                ("merge", 1) => true | ("merge", 2) => true
              | ("size", 1) => true | ("keys", 1) => true | ("contains", 2) => true
              | ("get", 2) => true | ("find", 2) => true | ("put", 3) => true
              | ("entry", 2) => true | ("remove", 2) => true | ("for-each", 2) => true
              | _ => false
            else if u = XPathAst.arrayNs then
              case (loc, arity) of
                ("size", 1) => true | ("get", 2) => true | ("put", 3) => true | ("append", 2) => true
              | ("subarray", 2) => true | ("subarray", 3) => true
              | ("remove", 2) => true | ("insert-before", 3) => true
              | ("head", 1) => true | ("tail", 1) => true | ("reverse", 1) => true | ("join", 1) => true
              | ("for-each", 2) => true | ("filter", 2) => true
              | ("fold-left", 3) => true | ("fold-right", 3) => true | ("for-each-pair", 3) => true
              | ("sort", 1) => true | ("sort", 2) => true | ("sort", 3) => true
              | ("flatten", 1) => true
              | _ => false
            else if u = XPathAst.xsNs then
              arity = 1 andalso
              (loc = "error" orelse
               (case XdmAtomic.builtinFromName loc of
                  SOME XdmAtomic.AnyAtomicType => false
                | SOME XdmAtomic.Notation => false
                | SOME _ => true
                | NONE => false))
            else false
          end
      | NONE => false

  and lookupBuiltin (q : XmlName.qname, arity : int) : (XPathContext.dyn * Xdm.seq list -> Xdm.seq) option =
    if builtinArityExists (q, arity) then
      SOME (fn (ctx, args) =>
        case callBuiltin (ctx, q, args) of
          SOME res => res
        | NONE => XPathAst.fail ("XPST0017", "Unknown function " ^ XmlName.qualifiedName q ^ "#" ^ Int.toString arity, NONE))
    else NONE
end
