(* XSLT 3.0 section 19 Static Posture & Sweep Streamability Analyzer
   (docs/plans/lib/xml-part2.md, M11, D12).

   Enforces posture (Grounded, Striding, Crawling, Climbing, Roaming) and
   sweep (Motionless, Consuming, FreeRanging) laws across streamable modes,
   <xsl:stream> / <xsl:source-document streamable="yes">, <xsl:fork>, and
   <xsl:accumulator streamable="yes">, raising XTSE3430 on non-streamable
   constructs. *)

structure XsltStreamability =
struct
  open XsltAst

  datatype posture =
      Grounded
    | Striding
    | Crawling
    | Climbing
    | Roaming

  datatype sweep =
      Motionless
    | Consuming
    | FreeRanging

  type ps = posture * sweep

  fun postureToString Grounded = "grounded"
    | postureToString Striding = "striding"
    | postureToString Crawling = "crawling"
    | postureToString Climbing = "climbing"
    | postureToString Roaming = "roaming"

  fun sweepToString Motionless = "motionless"
    | sweepToString Consuming = "consuming"
    | sweepToString FreeRanging = "free-ranging"

  (* Sequential / multi-operand sweep combination: at most ONE consuming operand! *)
  fun seqSweep (Motionless, s) = s
    | seqSweep (s, Motionless) = s
    | seqSweep _ = FreeRanging

  (* Mutually-exclusive branch sweep LUB (if/choose branches, or path descent). *)
  fun lubSweep (FreeRanging, _) = FreeRanging
    | lubSweep (_, FreeRanging) = FreeRanging
    | lubSweep (Consuming, _) = Consuming
    | lubSweep (_, Consuming) = Consuming
    | lubSweep (Motionless, Motionless) = Motionless

  fun lubPosture (Grounded, p) = p
    | lubPosture (p, Grounded) = p
    | lubPosture (Roaming, _) = Roaming
    | lubPosture (_, Roaming) = Roaming
    | lubPosture (Striding, Striding) = Striding
    | lubPosture (Crawling, Crawling) = Crawling
    | lubPosture (Striding, Crawling) = Crawling
    | lubPosture (Crawling, Striding) = Crawling
    | lubPosture (Climbing, Climbing) = Climbing
    | lubPosture _ = Roaming

  fun isStreamable (p : posture, s : sweep) : bool =
    p <> Roaming andalso s <> FreeRanging

  fun combineSeqPS ((p1, s1) : ps, (p2, s2) : ps) : ps =
    let
      val s = seqSweep (s1, s2)
      val p = if s = FreeRanging then Roaming else lubPosture (p1, p2)
    in
      (p, s)
    end

  fun combineBranchPS ((p1, s1) : ps, (p2, s2) : ps) : ps =
    let
      val s = lubSweep (s1, s2)
      val p = if s = FreeRanging then Roaming else lubPosture (p1, p2)
    in
      (p, s)
    end

  (* Absorbing usage (e.g. string(.), xs:integer(.), copy-of(.), sum(x), count(x)):
     turns Striding/Crawling into (Grounded, Consuming), keeps Grounded as-is,
     and rejects Climbing/Roaming. *)
  fun absorb (p : posture, s : sweep) : ps =
    case (p, s) of
      (_, FreeRanging) => (Roaming, FreeRanging)
    | (Roaming, _) => (Roaming, FreeRanging)
    | (Climbing, _) => (Roaming, FreeRanging)
    | (Grounded, _) => (Grounded, s)
    | (Striding, _) => (Grounded, Consuming)
    | (Crawling, _) => (Grounded, Consuming)

  (* Inspection usage (e.g. name(.), local-name(.), namespace-uri(.), @attr):
     motionless on Striding/Climbing/Grounded, consuming on Crawling if already consuming. *)
  fun inspect (p : posture, s : sweep) : ps =
    case (p, s) of
      (_, FreeRanging) => (Roaming, FreeRanging)
    | (Roaming, _) => (Roaming, FreeRanging)
    | _ => (Grounded, s)

  fun failStream (msg : string) : 'a =
    fail ("XTSE3430", "Streamability violation: " ^ msg, NONE)

  (* ---- Lightweight XPath 3.1 Tokenizer for Streamability Analysis ---- *)

  datatype xtok =
      XWord of string
    | XNum
    | XStr
    | XVar of string
    | XLParen | XRParen
    | XLBrack | XRBrack
    | XLBrace | XRBrace
    | XComma | XColonColon | XColonEq | XColon
    | XSlash | XSlashSlash
    | XDot | XDotDot | XAt | XStar | XBar | XBarBar | XBang | XQuestion | XArrow
    | XOp of string
    | XEof

  fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun isNameStart c =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z") orelse c = #"_" orelse ord c >= 128

  fun isNameCont c =
    isNameStart c orelse (c >= #"0" andalso c <= #"9") orelse c = #"-" orelse c = #"."

  fun tokenizeXPath (src : string) : xtok vector =
    let
      val n = size src
      fun skipWs i =
        if i >= n then i
        else
          let val c = String.sub (src, i)
          in
            if isSpace c then skipWs (i + 1)
            else if c = #"(" andalso i + 1 < n andalso String.sub (src, i + 1) = #":" then
              let
                fun skipC (j, d) =
                  if j >= n then j
                  else if String.sub (src, j) = #"(" andalso j + 1 < n andalso String.sub (src, j + 1) = #":" then skipC (j + 2, d + 1)
                  else if String.sub (src, j) = #":" andalso j + 1 < n andalso String.sub (src, j + 1) = #")" then
                    if d = 1 then j + 2 else skipC (j + 2, d - 1)
                  else skipC (j + 1, d)
              in skipWs (skipC (i + 2, 1)) end
            else i
          end

      fun scanName i =
        let
          fun loop j =
            if j < n andalso (isNameCont (String.sub (src, j)) orelse
                              (String.sub (src, j) = #":" andalso
                               not (j + 1 < n andalso (String.sub (src, j + 1) = #":" orelse String.sub (src, j + 1) = #"=")) andalso
                               j + 1 < n andalso (isNameStart (String.sub (src, j + 1)) orelse String.sub (src, j + 1) = #"*")))
            then loop (j + 1)
            else j
          val stop = loop i
        in
          (String.substring (src, i, stop - i), stop)
        end

      fun scanStr (i, q) =
        let
          fun loop j =
            if j >= n then j
            else if String.sub (src, j) = q then
              if j + 1 < n andalso String.sub (src, j + 1) = q then loop (j + 2) else j + 1
            else loop (j + 1)
        in loop (i + 1) end

      fun scanNum i =
        let
          fun loop j =
            if j < n andalso ((String.sub (src, j) >= #"0" andalso String.sub (src, j) <= #"9") orelse
                              String.sub (src, j) = #".") then loop (j + 1)
            else j
          val j1 = loop i
          val j2 =
            if j1 < n andalso (String.sub (src, j1) = #"e" orelse String.sub (src, j1) = #"E") then
              let val jS = if j1 + 1 < n andalso (String.sub (src, j1 + 1) = #"+" orelse String.sub (src, j1 + 1) = #"-") then j1 + 2 else j1 + 1
              in loop jS end
            else j1
        in j2 end

      fun loop (i, acc) =
        let val i = skipWs i
        in
          if i >= n then Vector.fromList (List.rev (XEof :: acc))
          else
            let val c = String.sub (src, i)
            in
              if c = #"'" orelse c = #"\"" then loop (scanStr (i, c), XStr :: acc)
              else if c >= #"0" andalso c <= #"9" then loop (scanNum i, XNum :: acc)
              else if c = #"$" then
                let val (nm, j) = scanName (i + 1)
                in loop (j, XVar nm :: acc) end
              else if c = #"(" then loop (i + 1, XLParen :: acc)
              else if c = #")" then loop (i + 1, XRParen :: acc)
              else if c = #"[" then loop (i + 1, XLBrack :: acc)
              else if c = #"]" then loop (i + 1, XRBrack :: acc)
              else if c = #"{" then loop (i + 1, XLBrace :: acc)
              else if c = #"}" then loop (i + 1, XRBrace :: acc)
              else if c = #"," then loop (i + 1, XComma :: acc)
              else if c = #"@" then loop (i + 1, XAt :: acc)
              else if c = #"*" then
                if i + 1 < n andalso String.sub (src, i + 1) = #":" then
                  let val (nm, j) = scanName (i + 2)
                  in loop (j, XWord ("*:" ^ nm) :: acc) end
                else loop (i + 1, XStar :: acc)
              else if c = #"?" then loop (i + 1, XQuestion :: acc)
              else if c = #"/" then
                if i + 1 < n andalso String.sub (src, i + 1) = #"/" then loop (i + 2, XSlashSlash :: acc)
                else loop (i + 1, XSlash :: acc)
              else if c = #"." then
                if i + 1 < n andalso String.sub (src, i + 1) = #"." then loop (i + 2, XDotDot :: acc)
                else if i + 1 < n andalso String.sub (src, i + 1) >= #"0" andalso String.sub (src, i + 1) <= #"9" then
                  loop (scanNum i, XNum :: acc)
                else loop (i + 1, XDot :: acc)
              else if c = #":" then
                if i + 1 < n andalso String.sub (src, i + 1) = #":" then loop (i + 2, XColonColon :: acc)
                else if i + 1 < n andalso String.sub (src, i + 1) = #"=" then loop (i + 2, XColonEq :: acc)
                else loop (i + 1, XColon :: acc)
              else if c = #"|" then
                if i + 1 < n andalso String.sub (src, i + 1) = #"|" then loop (i + 2, XBarBar :: acc)
                else loop (i + 1, XBar :: acc)
              else if c = #"=" then
                if i + 1 < n andalso String.sub (src, i + 1) = #">" then loop (i + 2, XArrow :: acc)
                else loop (i + 1, XOp "=" :: acc)
              else if c = #"!" then
                if i + 1 < n andalso String.sub (src, i + 1) = #"=" then loop (i + 2, XOp "!=" :: acc)
                else loop (i + 1, XBang :: acc)
              else if c = #"<" then
                if i + 1 < n andalso (String.sub (src, i + 1) = #"=" orelse String.sub (src, i + 1) = #"<") then
                  loop (i + 2, XOp (String.substring (src, i, 2)) :: acc)
                else loop (i + 1, XOp "<" :: acc)
              else if c = #">" then
                if i + 1 < n andalso (String.sub (src, i + 1) = #"=" orelse String.sub (src, i + 1) = #">") then
                  loop (i + 2, XOp (String.substring (src, i, 2)) :: acc)
                else loop (i + 1, XOp ">" :: acc)
              else if c = #"+" orelse c = #"-" then loop (i + 1, XOp (str c) :: acc)
              else if c = #"Q" andalso i + 1 < n andalso String.sub (src, i + 1) = #"{" then
                let
                  fun findC j = if j >= n then j else if String.sub (src, j) = #"}" then j + 1 else findC (j + 1)
                  val afterB = findC (i + 2)
                  val (loc, j) = if afterB < n andalso String.sub (src, afterB) = #"*" then ("*", afterB + 1) else scanName afterB
                in loop (j, XWord ("Q{}" ^ loc) :: acc) end
              else if isNameStart c then
                let val (nm, j) = scanName i
                in loop (j, XWord nm :: acc) end
              else loop (i + 1, acc)
            end
        end
    in
      loop (0, [])
    end

  fun localOfName (s : string) : string =
    let
      val parts = String.fields (fn c => c = #":") s
    in
      case List.rev parts of
        loc :: _ => loc
      | [] => s
    end

  fun isInspectionFn (loc : string) : bool =
    loc = "name" orelse loc = "local-name" orelse loc = "namespace-uri" orelse
    loc = "node-name" orelse loc = "nilled" orelse loc = "base-uri" orelse
    loc = "document-uri" orelse loc = "generate-id" orelse loc = "position" orelse
    loc = "true" orelse loc = "false" orelse loc = "current-dateTime" orelse
    loc = "current-date" orelse loc = "current-time" orelse loc = "system-property" orelse
    loc = "accumulator-before" orelse loc = "accumulator-after" orelse
    loc = "current-output-uri" orelse loc = "regex-group" orelse
    loc = "function-available" orelse loc = "element-available" orelse loc = "type-available"

  fun isAbsorbingCopyFn (loc : string) : bool =
    loc = "copy-of" orelse loc = "snapshot"

  fun isForwardAxis (ax : string) : bool =
    ax = "child" orelse ax = "descendant" orelse ax = "descendant-or-self"

  fun isUpwardAxis (ax : string) : bool =
    ax = "parent" orelse ax = "ancestor" orelse ax = "ancestor-or-self"

  fun isForbiddenStreamAxis (ax : string) : bool =
    ax = "preceding-sibling" orelse ax = "following-sibling" orelse
    ax = "preceding" orelse ax = "following"

  fun isAttrOrNsAxis (ax : string) : bool =
    ax = "attribute" orelse ax = "namespace"

  fun isKindTestWord (w : string) : bool =
    w = "node" orelse w = "text" orelse w = "comment" orelse w = "processing-instruction" orelse
    w = "element" orelse w = "attribute" orelse w = "document-node" orelse
    w = "namespace-node" orelse w = "schema-element" orelse w = "schema-attribute"

  (* ---- Recursive-Descent XPath Posture & Sweep Analyzer ---- *)

  (* env maps variable names (local or lexical) -> posture (Grounded or streamed). *)
  type var_env = (string * posture) list

  fun lookupVarPosture (venv : var_env, nm : string) : posture =
    case List.find (fn (k, _) => k = nm orelse localOfName k = localOfName nm) venv of
      SOME (_, p) => p
    | NONE => Grounded (* global/external params and variables are grounded *)

  val maxStreamDepth = 256

  fun analyzeXPathAt (atDocRoot : bool, ctxP : posture, venv : var_env, src : string) : ps =
    let
      val toks = tokenizeXPath src
      val tLen = Vector.length toks

      fun peek k = if k < tLen then Vector.sub (toks, k) else XEof

      fun checkDepth d =
        if d > maxStreamDepth then failStream "expression nesting depth limit exceeded"
        else ()

      fun stepPosture (baseP : posture, baseS : sweep, axis : string) : ps =
        if baseS = FreeRanging orelse baseP = Roaming then (Roaming, FreeRanging)
        else if baseP = Grounded then (Grounded, baseS)
        else if axis = "self" then (baseP, baseS)
        else if isForbiddenStreamAxis axis then (Roaming, FreeRanging)
        else if isUpwardAxis axis then
          (case baseP of
             Striding => (Climbing, baseS)
           | Climbing => (Climbing, baseS)
           | Crawling => (Climbing, baseS)
           | _ => (Roaming, FreeRanging))
        else if isAttrOrNsAxis axis then
          (case baseP of
             Striding => (Grounded, baseS)
           | Climbing => (Grounded, baseS)
           | Crawling => (Grounded, lubSweep (baseS, Consuming))
           | _ => (Roaming, FreeRanging))
        else if axis = "descendant" orelse axis = "descendant-or-self" then
          (case baseP of
             Striding => (Crawling, lubSweep (baseS, Consuming))
           | Crawling => (Crawling, lubSweep (baseS, Consuming))
           | Climbing => (Roaming, FreeRanging)
           | _ => (Roaming, FreeRanging))
        else
          (* child axis *)
          (case baseP of
             Striding => (Striding, lubSweep (baseS, Consuming))
           | Crawling => (Crawling, lubSweep (baseS, Consuming))
           | Climbing => (Roaming, FreeRanging)
           | _ => (Roaming, FreeRanging))

      fun parseExpr (d : int, curP : posture, ve : var_env, k : int) : ps * int =
        let
          val () = checkDepth d
          val (ps1, k1) = parseSingle (d + 1, curP, ve, k)
          fun loop (accPS, kCur) =
            case peek kCur of
              XComma =>
                let val (ps2, k2) = parseSingle (d + 1, curP, ve, kCur + 1)
                in loop (combineSeqPS (accPS, ps2), k2) end
            | _ => (accPS, kCur)
        in
          loop (ps1, k1)
        end

      and parseSingle (d : int, curP : posture, ve : var_env, k : int) : ps * int =
        let val () = checkDepth d
        in
        case peek k of
          XWord "if" =>
            if peek (k + 1) = XLParen then
              let
                val (cPS, k1) = parseExpr (d + 1, curP, ve, k + 2)
                val k2 = if peek k1 = XRParen then k1 + 1 else k1
                val k3 = if peek k2 = XWord "then" then k2 + 1 else k2
                val (tPS, k4) = parseSingle (d + 1, curP, ve, k3)
                val k5 = if peek k4 = XWord "else" then k4 + 1 else k4
                val (ePS, k6) = parseSingle (d + 1, curP, ve, k5)
                val (_, cs) = absorb cPS
                val (bp, bs) = combineBranchPS (tPS, ePS)
                val finalS = seqSweep (cs, bs)
                val finalP = if finalS = FreeRanging then Roaming else bp
              in
                ((finalP, finalS), k6)
              end
            else parseOr (d + 1, curP, ve, k)

        | XWord "let" =>
            (case peek (k + 1) of
               XVar _ =>
                 let
                   fun parseBinds (kB, accS, veAcc) =
                     case peek kB of
                       XVar vnm =>
                         let
                           val kEq = if peek (kB + 1) = XColonEq then kB + 2 else kB + 1
                           val ((vp, vs), kAfter) = parseSingle (d + 1, curP, veAcc, kEq)
                           val s' = seqSweep (accS, vs)
                           val ve' = (vnm, vp) :: veAcc
                         in
                           case peek kAfter of
                             XComma => parseBinds (kAfter + 1, s', ve')
                           | XWord "return" => (s', ve', kAfter + 1)
                           | _ => (s', ve', kAfter)
                         end
                     | _ => (accS, veAcc, kB)
                   val (bindS, ve1, kBody) = parseBinds (k + 1, Motionless, ve)
                   val ((bp, bs), kEnd) = parseSingle (d + 1, curP, ve1, kBody)
                   val totalS = seqSweep (bindS, bs)
                   val totalP = if totalS = FreeRanging then Roaming else bp
                 in
                   ((totalP, totalS), kEnd)
                 end
             | _ => parseOr (d + 1, curP, ve, k))

        | XWord "for" =>
            (case peek (k + 1) of
               XVar vnm =>
                 let
                   val kIn = if peek (k + 2) = XWord "in" then k + 3 else k + 2
                   val ((dp, ds), kAfter) = parseSingle (d + 1, curP, ve, kIn)
                   val kRet = if peek kAfter = XWord "return" then kAfter + 1 else kAfter
                   val ((bp, bs), kEnd) = parseSingle (d + 1, curP, (vnm, dp) :: ve, kRet)
                   val totalS =
                     if dp = Grounded then seqSweep (ds, bs)
                     else if bs = FreeRanging orelse bp = Roaming then FreeRanging
                     else lubSweep (ds, bs)
                   val totalP = if totalS = FreeRanging then Roaming else bp
                 in
                   ((totalP, totalS), kEnd)
                 end
             | _ => parseOr (d + 1, curP, ve, k))

        | XWord "some" => parseQuant (d + 1, curP, ve, k)
        | XWord "every" => parseQuant (d + 1, curP, ve, k)
        | _ => parseOr (d + 1, curP, ve, k)
        end

      and parseQuant (d, curP, ve, k) =
        case peek (k + 1) of
          XVar vnm =>
            let
              val kIn = if peek (k + 2) = XWord "in" then k + 3 else k + 2
              val ((dp, ds), kAfter) = parseSingle (d + 1, curP, ve, kIn)
              val kSat = if peek kAfter = XWord "satisfies" then kAfter + 1 else kAfter
              val ((bp, bs), kEnd) = parseSingle (d + 1, curP, (vnm, dp) :: ve, kSat)
              val (_, bsAbs) = absorb (bp, bs)
              val totalS = if dp = Grounded then seqSweep (ds, bsAbs) else lubSweep (ds, bsAbs)
              val totalP = if totalS = FreeRanging then Roaming else Grounded
            in
              ((totalP, totalS), kEnd)
            end
        | _ => parseOr (d + 1, curP, ve, k)

      and parseOr (d, curP, ve, k) =
        let
          val (ps1, k1) = parseAnd (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XWord "or" =>
                let val (ps2, k2) = parseAnd (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and parseAnd (d, curP, ve, k) =
        let
          val (ps1, k1) = parseCompare (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XWord "and" =>
                let val (ps2, k2) = parseCompare (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and isCompareTok t =
        case t of
          XOp "=" => true | XOp "!=" => true | XOp "<" => true | XOp "<=" => true
        | XOp ">" => true | XOp ">=" => true | XOp "<<" => true | XOp ">>" => true
        | XWord "eq" => true | XWord "ne" => true | XWord "lt" => true
        | XWord "le" => true | XWord "gt" => true | XWord "ge" => true
        | XWord "is" => true
        | _ => false

      and parseCompare (d, curP, ve, k) =
        let
          val (ps1, k1) = parseConcat (d, curP, ve, k)
        in
          if isCompareTok (peek k1) then
            let
              val opTok = peek k1
              val (ps2, k2) = parseConcat (d, curP, ve, k1 + 1)
              val r =
                if opTok = XWord "is" orelse opTok = XOp "<<" orelse opTok = XOp ">>" then
                  combineSeqPS (inspect ps1, inspect ps2)
                else
                  combineSeqPS (absorb ps1, absorb ps2)
            in (r, k2) end
          else (ps1, k1)
        end

      and parseConcat (d, curP, ve, k) =
        let
          val (ps1, k1) = parseRange (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XBarBar =>
                let val (ps2, k2) = parseRange (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and parseRange (d, curP, ve, k) =
        let
          val (ps1, k1) = parseAdd (d, curP, ve, k)
        in
          case peek k1 of
            XWord "to" =>
              let val (ps2, k2) = parseAdd (d, curP, ve, k1 + 1)
              in (combineSeqPS (absorb ps1, absorb ps2), k2) end
          | _ => (ps1, k1)
        end

      and parseAdd (d, curP, ve, k) =
        let
          val (ps1, k1) = parseMul (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XOp "+" =>
                let val (ps2, k2) = parseMul (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | XOp "-" =>
                let val (ps2, k2) = parseMul (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and parseMul (d, curP, ve, k) =
        let
          val (ps1, k1) = parseUnion (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XStar =>
                let val (ps2, k2) = parseUnion (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | XWord "div" =>
                let val (ps2, k2) = parseUnion (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | XWord "idiv" =>
                let val (ps2, k2) = parseUnion (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | XWord "mod" =>
                let val (ps2, k2) = parseUnion (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (absorb acc, absorb ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and parseUnion (d, curP, ve, k) =
        let
          val (ps1, k1) = parseIntersect (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XBar =>
                let val (ps2, k2) = parseIntersect (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (acc, ps2), k2) end
            | XWord "union" =>
                let val (ps2, k2) = parseIntersect (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (acc, ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and parseIntersect (d, curP, ve, k) =
        let
          val (ps1, k1) = parseInstanceOf (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XWord "intersect" =>
                let val (ps2, k2) = parseInstanceOf (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (acc, ps2), k2) end
            | XWord "except" =>
                let val (ps2, k2) = parseInstanceOf (d, curP, ve, kCur + 1)
                in loop (combineSeqPS (acc, ps2), k2) end
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and skipTypeTokens k =
        let
          fun skipBalanced (j, d) =
            if j >= tLen then j
            else
              case peek j of
                XLParen => skipBalanced (j + 1, d + 1)
              | XRParen => if d <= 1 then j + 1 else skipBalanced (j + 1, d - 1)
              | _ => skipBalanced (j + 1, d)
          val k1 =
            case peek k of
              XWord _ =>
                if peek (k + 1) = XLParen then skipBalanced (k + 2, 1)
                else k + 1
            | _ => k + 1
          val k2 =
            case peek k1 of
              XQuestion => k1 + 1
            | XStar => k1 + 1
            | XOp "+" => k1 + 1
            | _ => k1
        in k2 end

      and parseInstanceOf (d, curP, ve, k) =
        let
          val (ps1, k1) = parseArrow (d, curP, ve, k)
        in
          case (peek k1, peek (k1 + 1)) of
            (XWord "instance", XWord "of") =>
              (inspect ps1, skipTypeTokens (k1 + 2))
          | (XWord "cast", XWord "as") =>
              (absorb ps1, skipTypeTokens (k1 + 2))
          | (XWord "castable", XWord "as") =>
              (absorb ps1, skipTypeTokens (k1 + 2))
          | (XWord "treat", XWord "as") =>
              (ps1, skipTypeTokens (k1 + 2))
          | _ => (ps1, k1)
        end

      and parseArrow (d, curP, ve, k) =
        let
          val (ps1, k1) = parseSimpleMap (d, curP, ve, k)
          fun loop (acc, kCur) =
            case peek kCur of
              XArrow =>
                (case peek (kCur + 1) of
                   XWord fnNm =>
                     if peek (kCur + 2) = XLParen then
                       let val (extraArgs, kAfter) = parseArgList (d + 1, curP, ve, kCur + 3)
                       in loop (applyFunction (curP, fnNm, acc :: extraArgs), kAfter) end
                     else (acc, kCur + 2)
                 | _ => (acc, kCur + 1))
            | _ => (acc, kCur)
        in loop (ps1, k1) end

      and parseSimpleMap (d, curP, ve, k) =
        let
          val (ps1, k1) = parseUnary (d, curP, ve, k)
          fun loop ((p1, s1), kCur) =
            case peek kCur of
              XBang =>
                let
                  val ((p2, s2), k2) = parseUnary (d + 1, p1, ve, kCur + 1)
                  val s =
                    if p1 = Grounded then
                      if s2 <> Motionless then FreeRanging else s1
                    else if s1 = FreeRanging orelse s2 = FreeRanging then FreeRanging
                    else if p1 = Crawling andalso s2 = Consuming then FreeRanging
                    else lubSweep (s1, s2)
                  val p = if s = FreeRanging then Roaming else p2
                in loop ((p, s), k2) end
            | _ => ((p1, s1), kCur)
        in loop (ps1, k1) end

      and parseUnary (d, curP, ve, k) =
        let val () = checkDepth d
        in
          case peek k of
            XOp "+" => let val (ps, k1) = parseUnary (d + 1, curP, ve, k + 1) in (absorb ps, k1) end
          | XOp "-" => let val (ps, k1) = parseUnary (d + 1, curP, ve, k + 1) in (absorb ps, k1) end
          | _ => parsePath (d, curP, ve, k)
        end

      and canStartRelativeStep tok =
        case tok of
          XWord w =>
            w <> "and" andalso w <> "or" andalso w <> "div" andalso w <> "idiv" andalso w <> "mod" andalso
            w <> "to" andalso w <> "union" andalso w <> "intersect" andalso w <> "except" andalso
            w <> "then" andalso w <> "else" andalso w <> "return" andalso w <> "satisfies" andalso
            w <> "eq" andalso w <> "ne" andalso w <> "lt" andalso w <> "le" andalso w <> "gt" andalso w <> "ge" andalso
            w <> "is" andalso w <> "instance" andalso w <> "cast" andalso w <> "castable" andalso w <> "treat"
        | XAt => true
        | XStar => true
        | XDot => true
        | XDotDot => true
        | XLParen => true
        | XVar _ => true
        | XNum => true
        | XStr => true
        | _ => false

      and parsePath (d, curP, ve, k) =
        let
          val rootBaseP =
            if curP = Grounded then Grounded
            else if atDocRoot then curP
            else Climbing
          val (initPS, kAfterInit) =
            case peek k of
              XSlash =>
                if canStartRelativeStep (peek (k + 1)) then
                  parseStep (d + 1, rootBaseP, Motionless, false, ve, k + 1)
                else ((rootBaseP, Motionless), k + 1)
            | XSlashSlash =>
                parseStep (d + 1, rootBaseP, Motionless, true, ve, k + 1)
            | _ => parseStep (d + 1, curP, Motionless, false, ve, k)

          fun loop ((p, s), kCur) =
            case peek kCur of
              XSlash =>
                let val (ps2, k2) = parseStep (d + 1, p, s, false, ve, kCur + 1)
                in loop (ps2, k2) end
            | XSlashSlash =>
                let val (ps2, k2) = parseStep (d + 1, p, s, true, ve, kCur + 1)
                in loop (ps2, k2) end
            | _ => ((p, s), kCur)
        in
          loop (initPS, kAfterInit)
        end

      and parsePredicates (d : int, basePS as (baseP, baseS) : ps, ve : var_env, k : int) : ps * int =
        case peek k of
          XLBrack =>
            let
              val ((pp, ps), k1) = parseExpr (d + 1, if baseP = Grounded then Grounded else Striding, ve, k + 1)
              val k2 = if peek k1 = XRBrack then k1 + 1 else k1
              val nextPS =
                if baseP = Grounded then (Grounded, baseS)
                else if pp = Roaming orelse ps <> Motionless then (Roaming, FreeRanging)
                else (baseP, baseS)
            in
              parsePredicates (d, nextPS, ve, k2)
            end
        | XQuestion =>
            (* Postfix lookup ?key *)
            let
              val (kNext, extraS) =
                case peek (k + 1) of
                  XLParen =>
                    let val ((_, es), kEnd) = parseExpr (d + 1, curP_fallback baseP, ve, k + 2)
                    in (if peek kEnd = XRParen then kEnd + 1 else kEnd, es) end
                | _ => (k + 2, Motionless)
              val s' = seqSweep (baseS, extraS)
              val p' = if s' = FreeRanging then Roaming else Grounded
            in
              parsePredicates (d, (p', s'), ve, kNext)
            end
        | _ => (basePS, k)

      and curP_fallback p = p

      and parseArgList (d, curP, ve, k) : ps list * int =
        case peek k of
          XRParen => ([], k + 1)
        | _ =>
            let
              fun loop (kCur, acc) =
                let
                  val (argPS, k1) = parseSingle (d + 1, curP, ve, kCur)
                in
                  case peek k1 of
                    XComma => loop (k1 + 1, argPS :: acc)
                  | XRParen => (List.rev (argPS :: acc), k1 + 1)
                  | _ => (List.rev (argPS :: acc), k1)
                end
            in
              loop (k, [])
            end

      and applyFunction (callCtxP : posture, fnNm : string, argPSs : ps list) : ps =
        let
          val loc = localOfName fnNm
        in
          if loc = "last" then
            (* fn:last() on streamed focus is roaming/free-ranging *)
            if callCtxP = Grounded then (Grounded, Motionless) else (Roaming, FreeRanging)
          else if loc = "current" then
            (* XSLT 3.0 section 19.8.8.7: fn:current() has outer context posture *)
            (ctxP, Motionless)
          else if loc = "accumulator-before" orelse loc = "accumulator-after" then
            (Grounded, Motionless)
          else if isAbsorbingCopyFn loc then
            (case argPSs of
               [] => absorb (callCtxP, Motionless)
             | [a] => absorb a
             | _ => (Roaming, FreeRanging))
          else if isInspectionFn loc then
            (case argPSs of
               [] => (Grounded, Motionless)
             | _ =>
                 List.foldl (fn (a, acc) => combineSeqPS (acc, inspect a)) (Grounded, Motionless) argPSs)
          else if loc = "exists" orelse loc = "empty" orelse loc = "boolean" orelse loc = "not" then
            (case argPSs of
               [a] =>
                 let val (p, s) = a
                 in
                   if p = Roaming orelse s = FreeRanging then (Roaming, FreeRanging)
                   else (Grounded, s)
                 end
             | _ => (Grounded, Motionless))
          else if loc = "head" orelse loc = "tail" orelse loc = "outermost" orelse loc = "innermost" then
            (case argPSs of
               [a] => a
             | _ => (Grounded, Motionless))
          else if loc = "string" orelse loc = "data" orelse loc = "number" then
            (case argPSs of
               [] => absorb (callCtxP, Motionless)
             | [a] => absorb a
             | _ => (Roaming, FreeRanging))
          else if loc = "count" orelse loc = "sum" orelse loc = "avg" orelse loc = "min" orelse loc = "max" then
            (case argPSs of
               [] => (Grounded, Motionless)
             | a :: rest =>
                 List.foldl (fn (x, acc) => combineSeqPS (acc, absorb x)) (absorb a) rest)
          else
            (* General XPath / F&O function: absorbs every argument; two consuming args => FreeRanging *)
            List.foldl (fn (a, acc) => combineSeqPS (acc, absorb a)) (Grounded, Motionless) argPSs
        end

      and skipBalancedParen k =
        let
          fun go (j, d) =
            if j >= tLen then j
            else
              case peek j of
                XLParen => go (j + 1, d + 1)
              | XRParen => if d <= 1 then j + 1 else go (j + 1, d - 1)
              | _ => go (j + 1, d)
        in go (k, 1) end

      and parseStep (d : int, baseP : posture, baseS : sweep, isDesc : bool, ve : var_env, k : int) : ps * int =
        let
          val () = checkDepth d
          val effBase = if isDesc then stepPosture (baseP, baseS, "descendant-or-self") else (baseP, baseS)
          val (bp, bs) = effBase
          val (stepPS, kAfter) =
            case peek k of
              XNum => ((Grounded, bs), k + 1)
            | XStr => ((Grounded, bs), k + 1)
            | XVar vnm =>
                let val vp = lookupVarPosture (ve, vnm)
                in ((vp, bs), k + 1) end
            | XDot => ((bp, bs), k + 1)
            | XDotDot => (stepPosture (bp, bs, "parent"), k + 1)
            | XAt =>
                let
                  val k1 = case peek (k + 1) of XStar => k + 2 | XWord _ => k + 2 | _ => k + 1
                in (stepPosture (bp, bs, "attribute"), k1) end
            | XStar => (stepPosture (bp, bs, "child"), k + 1)
            | XLParen =>
                if peek (k + 1) = XRParen then ((Grounded, bs), k + 2)
                else
                  let
                    val (innerPS, k1) = parseExpr (d + 1, bp, ve, k + 1)
                    val k2 = if peek k1 = XRParen then k1 + 1 else k1
                  in (innerPS, k2) end
            | XWord "map" =>
                if peek (k + 1) = XLBrace then
                  let
                    fun skipBr (j, d) =
                      if j >= tLen then j
                      else case peek j of XLBrace => skipBr (j + 1, d + 1) | XRBrace => if d <= 1 then j + 1 else skipBr (j + 1, d - 1) | _ => skipBr (j + 1, d)
                  in ((Grounded, bs), skipBr (k + 2, 1)) end
                else (stepPosture (bp, bs, "child"), k + 1)
            | XWord "array" =>
                if peek (k + 1) = XLBrace then
                  let
                    val (innerPS, k1) = parseExpr (d + 1, bp, ve, k + 2)
                    val k2 = if peek k1 = XRBrace then k1 + 1 else k1
                  in (absorb innerPS, k2) end
                else (stepPosture (bp, bs, "child"), k + 1)
            | XWord w =>
                if peek (k + 1) = XColonColon then
                  let
                    val kTest =
                      case peek (k + 2) of
                        XWord nt =>
                          if isKindTestWord nt andalso peek (k + 3) = XLParen then skipBalancedParen (k + 4)
                          else k + 3
                      | XStar => k + 3
                      | _ => k + 3
                  in (stepPosture (bp, bs, w), kTest) end
                else if peek (k + 1) = XLParen then
                  if isKindTestWord w then
                    let
                      val ax =
                        if w = "attribute" orelse w = "schema-attribute" then "attribute"
                        else if w = "namespace-node" then "namespace"
                        else "child"
                    in (stepPosture (bp, bs, ax), skipBalancedParen (k + 2)) end
                  else
                    let
                      val (args, k1) = parseArgList (d + 1, bp, ve, k + 2)
                      val (fp, fs) = applyFunction (bp, w, args)
                      val combS = if bs = Motionless then fs else lubSweep (bs, fs)
                    in ((if combS = FreeRanging then Roaming else fp, combS), k1) end
                else
                  (stepPosture (bp, bs, "child"), k + 1)
            | XLBrack =>
                (* Array constructor [a, b, ...] *)
                let
                  fun loopArr (j, acc) =
                    case peek j of
                      XRBrack => (acc, j + 1)
                    | XEof => (acc, j)
                    | _ =>
                        let val (ePS, j1) = parseSingle (d + 1, bp, ve, j)
                            val acc1 = combineSeqPS (acc, absorb ePS)
                        in
                          case peek j1 of
                            XComma => loopArr (j1 + 1, acc1)
                          | XRBrack => (acc1, j1 + 1)
                          | _ => (acc1, j1)
                        end
                in loopArr (k + 1, (Grounded, bs)) end
            | _ => ((Grounded, bs), k + 1)
        in
          parsePredicates (d, stepPS, ve, kAfter)
        end

      val (res, _) = parseExpr (0, ctxP, venv, 0)
    in
      res
    end

  fun analyzeXPath (ctxP : posture, venv : var_env, src : string) : ps =
    analyzeXPathAt (true, ctxP, venv, src)

  fun analyzeAvtAt (atDocRoot : bool, ctxP : posture, ve : var_env, a : avt) : ps =
    List.foldl (fn (part, acc) =>
      case part of
        AvtLit _ => acc
      | AvtExpr xp => combineSeqPS (acc, absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)))
    ) (Grounded, Motionless) a

  fun analyzeOptAvtAt (atDocRoot : bool, ctxP : posture, ve : var_env, opt : avt option) : ps =
    case opt of
      NONE => (Grounded, Motionless)
    | SOME a => analyzeAvtAt (atDocRoot, ctxP, ve, a)

  (* ---- Pattern Streamability (must be motionless) ---- *)

  fun patternMatchesOnlyLeaf (pat : pattern) : bool =
    case pat of
      PatPath {steps, ...} =>
        (case List.rev steps of
           (_, PatStep {axis = PatAttribute, ...}) :: _ => true
         | (_, PatStep {axis = PatNamespace, ...}) :: _ => true
         | (_, PatStep {test = PatKindTest XPathEval.TextKind, ...}) :: _ => true
         | (_, PatStep {test = PatKindTest XPathEval.CommentKind, ...}) :: _ => true
         | (_, PatStep {test = PatKindTest (XPathEval.PIKind _), ...}) :: _ => true
         | _ => false)
    | PatUnion ps => not (null ps) andalso List.all patternMatchesOnlyLeaf ps
    | _ => false

  fun patternMatchesDocRoot (pat : pattern) : bool =
    case pat of
      PatPath {root = PatRootDoc, steps = []} => true
    | PatPath {root = PatRelative, steps = [(false, PatStep {test = PatKindTest (XPathEval.DocumentKind _), ...})]} => true
    | PatUnion ps => not (null ps) andalso List.all patternMatchesDocRoot ps
    | _ => false

  fun checkPatternMotionless (pat : pattern, whereStr : string) : unit =
    let
      fun checkPreds preds =
        List.app (fn xp =>
          let val (p, s) = analyzeXPathAt (false, Striding, [], #src xp)
          in
            if p = Roaming orelse s <> Motionless then
              failStream ("non-motionless predicate [" ^ #src xp ^ "] in " ^ whereStr)
            else ()
          end) preds
      fun walk p =
        case p of
          PatPredicate {preds} => checkPreds preds
        | PatUnion ps => List.app walk ps
        | PatIntersect (a, b) => (walk a; walk b)
        | PatExcept (a, b) => (walk a; walk b)
        | PatGroup {inner, preds} => (walk inner; checkPreds preds)
        | PatPath {root, steps} =>
            (case root of
               PatFuncId _ => failStream ("id() pattern is not motionless in " ^ whereStr)
             | PatFuncKey _ => failStream ("key() pattern is not motionless in " ^ whereStr)
             | PatVarRoot _ => failStream ("variable-rooted pattern is not motionless in " ^ whereStr)
             | PatSubRoot sub => walk sub
             | _ => ();
             List.app (fn (_, PatStep {preds, ...}) => checkPreds preds) steps)
    in
      walk pat
    end

  (* ---- Instruction & Sequence Constructor Streamability ---- *)

  fun analyzeSeqCtorAt (atDocRoot : bool, ctxP : posture, ve : var_env, instrs : instr list) : ps =
    let
      fun loop ([], _, acc) = acc
        | loop (IVar {name, select, body, ...} :: rest, veCur, acc) =
            let
              val (vp, vs) =
                case select of
                  SOME xp => analyzeXPathAt (atDocRoot, ctxP, veCur, #src xp)
                | NONE =>
                    let val (bp, bs) = analyzeSeqCtorAt (atDocRoot, ctxP, veCur, body)
                    in (if bs = FreeRanging orelse bp = Roaming then Roaming else Grounded, bs) end
              val acc1 = combineSeqPS (acc, (Grounded, vs))
              val veNext = (#localName name, vp) :: veCur
            in
              loop (rest, veNext, acc1)
            end
        | loop (i :: rest, veCur, acc) =
            let val psI = analyzeInstrAt (atDocRoot, ctxP, veCur, i)
            in loop (rest, veCur, combineSeqPS (acc, psI)) end
    in
      loop (instrs, ve, (Grounded, Motionless))
    end

  and analyzeWithParamsAt (atDocRoot : bool, ctxP : posture, ve : var_env, wps : with_param list) : ps =
    List.foldl (fn (wp, acc) =>
      let
        val ps =
          case #select wp of
            SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)
          | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, #body wp)
      in combineSeqPS (acc, (Grounded, #2 ps)) end
    ) (Grounded, Motionless) wps

  and analyzeInstrAt (atDocRoot : bool, ctxP : posture, ve : var_env, instr : instr) : ps =
    case instr of
      ISpanned (inner, _) => analyzeInstrAt (atDocRoot, ctxP, ve, inner)
    | IText _ => (Grounded, Motionless)
    | ITvt a => analyzeAvtAt (atDocRoot, ctxP, ve, a)
    | IValueOf {select, body, separator, ...} =>
        let
          val sepPS = analyzeOptAvtAt (atDocRoot, ctxP, ve, separator)
          val valPS =
            case select of
              SOME xp => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp))
            | NONE =>
                let val (bp, bs) = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
                in (if bp = Roaming orelse bs = FreeRanging then Roaming else Grounded, bs) end
        in
          combineSeqPS (sepPS, valPS)
        end
    | ISequence {select, body} =>
        (case select of
           SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)
         | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body))
    | ILiteralElem {attrs, body, ...} =>
        let
          val aPS =
            List.foldl (fn ((_, avt), acc) => combineSeqPS (acc, analyzeAvtAt (atDocRoot, ctxP, ve, avt))) (Grounded, Motionless) attrs
          val bPS = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
          val (_, s) = combineSeqPS (aPS, bPS)
        in
          if s = FreeRanging orelse #1 bPS = Roaming then (Roaming, FreeRanging)
          else (Grounded, s)
        end
    | IElement {name, namespace, body, ...} =>
        let
          val nPS = combineSeqPS (analyzeAvtAt (atDocRoot, ctxP, ve, name), analyzeOptAvtAt (atDocRoot, ctxP, ve, namespace))
          val bPS = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
          val (_, s) = combineSeqPS (nPS, bPS)
        in
          if s = FreeRanging orelse #1 bPS = Roaming then (Roaming, FreeRanging)
          else (Grounded, s)
        end
    | IAttribute {name, namespace, select, body, separator, ...} =>
        let
          val hPS = combineSeqPS (analyzeAvtAt (atDocRoot, ctxP, ve, name),
                      combineSeqPS (analyzeOptAvtAt (atDocRoot, ctxP, ve, namespace), analyzeOptAvtAt (atDocRoot, ctxP, ve, separator)))
          val vPS =
            case select of
              SOME xp => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp))
            | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in combineSeqPS (hPS, vPS) end
    | INamespace {name, select, body} =>
        let
          val nPS = analyzeAvtAt (atDocRoot, ctxP, ve, name)
          val vPS = case select of SOME xp => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in combineSeqPS (nPS, vPS) end
    | IComment {select, body} =>
        (case select of SOME xp => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body))
    | IPI {name, select, body} =>
        let
          val nPS = analyzeAvtAt (atDocRoot, ctxP, ve, name)
          val vPS = case select of SOME xp => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in combineSeqPS (nPS, vPS) end
    | IDocument {body, ...} =>
        let val (bp, bs) = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in if bp = Roaming orelse bs = FreeRanging then (Roaming, FreeRanging) else (Grounded, bs) end
    | ICopy {select, body, ...} =>
        let
          val sPS = case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => (ctxP, Motionless)
          val bPS = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
          val (_, combS) = combineSeqPS ((Grounded, #2 sPS), bPS)
        in
          if #1 sPS = Roaming orelse #1 bPS = Roaming orelse combS = FreeRanging then (Roaming, FreeRanging)
          else (Grounded, combS)
        end
    | ICopyOf {select, ...} =>
        absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src select))
    | IApplyTemplates {select, sorts, params, ...} =>
        let
          val () =
            if not (null sorts) andalso ctxP <> Grounded then
              failStream ("xsl:apply-templates with xsl:sort on streamed nodes is not streamable")
            else ()
          val pPS = analyzeWithParamsAt (atDocRoot, ctxP, ve, params)
          val sPS =
            case select of
              NONE => if ctxP = Grounded then (Grounded, Motionless) else (Grounded, Consuming)
            | SOME xp =>
                let val (sp, ss) = analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)
                in
                  if sp = Roaming orelse ss = FreeRanging then (Roaming, FreeRanging)
                  else if sp = Grounded then (Grounded, ss)
                  else (Grounded, lubSweep (ss, Consuming))
                end
        in
          combineSeqPS (pPS, sPS)
        end
    | ICallTemplate {params, ...} => analyzeWithParamsAt (atDocRoot, ctxP, ve, params)
    | INextMatch {params} => analyzeWithParamsAt (atDocRoot, ctxP, ve, params)
    | IApplyImports {params} => analyzeWithParamsAt (atDocRoot, ctxP, ve, params)
    | IForEach {select, sorts, body} =>
        let
          val (sp, ss) = analyzeXPathAt (atDocRoot, ctxP, ve, #src select)
          val () =
            if not (null sorts) andalso sp <> Grounded then
              failStream ("xsl:for-each with xsl:sort over streamed sequence is not streamable")
            else ()
        in
          if sp = Roaming orelse ss = FreeRanging then (Roaming, FreeRanging)
          else if sp = Grounded then
            let val (bp, bs) = analyzeSeqCtorAt (false, Grounded, ve, body)
            in if bp = Roaming orelse bs = FreeRanging then (Roaming, FreeRanging) else (bp, ss) end
          else if sp = Crawling then
            let val (bp, bs) = analyzeSeqCtorAt (false, Striding, ve, body)
            in
              if bp = Roaming orelse bs = FreeRanging then (Roaming, FreeRanging)
              else if bs = Consuming then (Roaming, FreeRanging)
              else (Grounded, Consuming)
            end
          else
            let val (bp, bs) = analyzeSeqCtorAt (false, Striding, ve, body)
            in
              if bp = Roaming orelse bs = FreeRanging then (Roaming, FreeRanging)
              else (Grounded, lubSweep (ss, Consuming))
            end
        end
    | IIterate {select, params, body, onCompletion} =>
        let
          val (sp, ss) = analyzeXPathAt (atDocRoot, ctxP, ve, #src select)
          val veIter = List.foldl (fn (p, acc) => (#localName (#name p), Grounded) :: acc) ve params
          val ocPS =
            case onCompletion of
              NONE => (Grounded, Motionless)
            | SOME (SOME e, _) => analyzeXPathAt (false, Grounded, veIter, #src e)
            | SOME (NONE, b) => analyzeSeqCtorAt (false, Grounded, veIter, b)
        in
          if sp = Roaming orelse ss = FreeRanging orelse not (isStreamable ocPS) then (Roaming, FreeRanging)
          else if sp = Grounded then
            let val (bp, bs) = analyzeSeqCtorAt (false, Grounded, veIter, body)
            in if isStreamable (bp, bs) then (Grounded, ss) else (Roaming, FreeRanging) end
          else
            let val (bp, bs) = analyzeSeqCtorAt (false, Striding, veIter, body)
            in
              if bp = Roaming orelse bs = FreeRanging then (Roaming, FreeRanging)
              else (Grounded, Consuming)
            end
        end
    | INextIteration {params} => analyzeWithParamsAt (atDocRoot, ctxP, ve, params)
    | IBreak {select, body} =>
        (case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body))
    | IForEachGroup {select, kind, body, ...} =>
        let
          val (sp, ss) = analyzeXPathAt (atDocRoot, ctxP, ve, #src select)
        in
          if sp = Grounded then (Grounded, ss)
          else
            case kind of
              GroupBy _ => (Roaming, FreeRanging) (* group-by requires unbounded buffering *)
            | _ =>
                let val (bp, bs) = analyzeSeqCtorAt (false, Grounded, ve, body)
                in if sp = Roaming orelse ss = FreeRanging orelse not (isStreamable (bp, bs)) then (Roaming, FreeRanging) else (Grounded, Consuming) end
        end
    | IMerge _ => (Grounded, Consuming)
    | IIf {test, body} =>
        let
          val tPS = absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src test))
          val bPS = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in combineSeqPS (tPS, bPS) end
    | IChoose {whens, otherwise} =>
        let
          val testS =
            List.foldl (fn ((t, _), acc) => seqSweep (acc, #2 (absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src t))))) Motionless whens
          val branchPSs =
            List.map (fn (_, b) => analyzeSeqCtorAt (atDocRoot, ctxP, ve, b)) whens @
            (case otherwise of SOME ob => [analyzeSeqCtorAt (atDocRoot, ctxP, ve, ob)] | NONE => [(Grounded, Motionless)])
          val (bp, bs) =
            List.foldl (fn (ps, acc) => combineBranchPS (acc, ps)) (Grounded, Motionless) branchPSs
          val totalS = seqSweep (testS, bs)
        in
          (if totalS = FreeRanging then Roaming else bp, totalS)
        end
    | IWherePopulated body => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
    | IOnEmpty {select, body} =>
        (case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body))
    | IOnNonEmpty {select, body} =>
        (case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body))
    | ITry {select, body, catches, ...} =>
        let
          val mainPS = case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
          val catchPS =
            List.foldl (fn (c, acc) =>
              let val cp = case #select c of SOME xp => analyzeXPathAt (false, Grounded, ve, #src xp) | NONE => analyzeSeqCtorAt (false, Grounded, ve, #body c)
              in combineBranchPS (acc, cp) end
            ) mainPS catches
        in catchPS end
    | IVar _ => (Grounded, Motionless)
    | IMap body => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
    | IMapEntry {key, select, body} =>
        let
          val kPS = absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src key))
          val vPS = case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in combineSeqPS (kPS, vPS) end
    | INumber _ =>
        if ctxP = Grounded then (Grounded, Motionless) else (Roaming, FreeRanging)
    | IAnalyzeString {select, regex, flags, matching, nonMatching} =>
        let
          val sPS = combineSeqPS (absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src select)),
                      combineSeqPS (analyzeAvtAt (atDocRoot, ctxP, ve, regex), analyzeOptAvtAt (atDocRoot, ctxP, ve, flags)))
          val mPS = case matching of SOME b => analyzeSeqCtorAt (false, Grounded, ve, b) | NONE => (Grounded, Motionless)
          val nmPS = case nonMatching of SOME b => analyzeSeqCtorAt (false, Grounded, ve, b) | NONE => (Grounded, Motionless)
        in combineSeqPS (sPS, combineBranchPS (mPS, nmPS)) end
    | IEvaluate {xpath, ...} => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xpath))
    | IResultDocument {href, format, body, ...} =>
        let
          val hPS = combineSeqPS (analyzeOptAvtAt (atDocRoot, ctxP, ve, href), analyzeOptAvtAt (atDocRoot, ctxP, ve, format))
          val bPS = analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in combineSeqPS (hPS, bPS) end
    | IMessage {select, body, ...} =>
        (case select of SOME xp => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src xp)) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body))
    | IPerformSort {select, body, ...} =>
        let val inner = case select of SOME xp => analyzeXPathAt (atDocRoot, ctxP, ve, #src xp) | NONE => analyzeSeqCtorAt (atDocRoot, ctxP, ve, body)
        in if #1 inner = Grounded then inner else (Roaming, FreeRanging) end
    | IAssert {test, ...} => absorb (analyzeXPathAt (atDocRoot, ctxP, ve, #src test))
    | IFork branches =>
        (* Each branch of xsl:fork is analyzed independently under ctxP;
           every branch must individually be streamable, and the fork as a whole
           is (Grounded, Consuming). *)
        let
          val () =
            List.app (fn b =>
              let val (bp, bs) = analyzeSeqCtorAt (atDocRoot, ctxP, ve, b)
              in
                if not (isStreamable (bp, bs)) then
                  failStream ("non-streamable branch inside xsl:fork (posture=" ^
                              postureToString bp ^ ", sweep=" ^ sweepToString bs ^ ")")
                else ()
              end
            ) branches
        in
          (Grounded, Consuming)
        end
    | ISourceDocument {href, streamable, body, ...} =>
        let
          val hPS = analyzeAvtAt (atDocRoot, ctxP, ve, href)
          val () =
            if streamable then
              let val (bp, bs) = analyzeSeqCtorAt (true, Striding, ve, body)
              in
                if not (isStreamable (bp, bs)) then
                  failStream ("non-streamable body in xsl:stream / xsl:source-document (posture=" ^
                              postureToString bp ^ ", sweep=" ^ sweepToString bs ^ ")")
                else ()
              end
            else ()
        in
          hPS
        end

  fun analyzeSeqCtor (ctxP : posture, ve : var_env, instrs : instr list) : ps =
    analyzeSeqCtorAt (false, ctxP, ve, instrs)

  fun analyzeInstr (ctxP : posture, ve : var_env, instr : instr) : ps =
    analyzeInstrAt (false, ctxP, ve, instr)

  (* ---- Stylesheet-Wide Static Streamability Verification ---- *)

  fun walkForStreamConstructs (instrs : instr list) : unit =
    List.app (fn instr =>
      case instr of
        ISpanned (inner, _) => walkForStreamConstructs [inner]
      | ISourceDocument {streamable, body, ...} =>
          (if streamable then
             let val (bp, bs) = analyzeSeqCtorAt (true, Striding, [], body)
             in
               if not (isStreamable (bp, bs)) then
                 failStream ("non-streamable body in xsl:stream / xsl:source-document (posture=" ^
                             postureToString bp ^ ", sweep=" ^ sweepToString bs ^ ")")
               else ()
             end
           else ();
           walkForStreamConstructs body)
      | IFork branches => List.app walkForStreamConstructs branches
      | ILiteralElem {body, ...} => walkForStreamConstructs body
      | IElement {body, ...} => walkForStreamConstructs body
      | IDocument {body, ...} => walkForStreamConstructs body
      | ICopy {body, ...} => walkForStreamConstructs body
      | IForEach {body, ...} => walkForStreamConstructs body
      | IForEachGroup {body, ...} => walkForStreamConstructs body
      | IIterate {body, onCompletion, ...} =>
          (walkForStreamConstructs body;
           case onCompletion of SOME (_, b) => walkForStreamConstructs b | NONE => ())
      | IIf {body, ...} => walkForStreamConstructs body
      | IChoose {whens, otherwise} =>
          (List.app (fn (_, b) => walkForStreamConstructs b) whens;
           case otherwise of SOME ob => walkForStreamConstructs ob | NONE => ())
      | IWherePopulated body => walkForStreamConstructs body
      | ITry {body, catches, ...} =>
          (walkForStreamConstructs body;
           List.app (fn c => walkForStreamConstructs (#body c)) catches)
      | IResultDocument {body, ...} => walkForStreamConstructs body
      | IVar {body, ...} => walkForStreamConstructs body
      | _ => ()
    ) instrs

  fun checkStylesheet (ss : compiled_package) : unit =
    let
      (* 1. Check all streamable modes and every template belonging to them *)
      val streamModes = List.filter (fn m => #streamable m) (#modes ss)

      val () =
        List.app (fn md =>
          let
            val mName = #name md
            val tpls =
              List.filter (fn TemplateDecl t =>
                List.exists (fn tm =>
                  XmlName.equalExpanded (tm, mName) orelse XmlName.equalExpanded (tm, modeAll)
                ) (#modes t)
              ) (#templates ss)
          in
            List.app (fn TemplateDecl t =>
              let
                val (isLeaf, isDocRoot) =
                  case #matchPat t of
                    SOME pat =>
                      (checkPatternMotionless (pat, "streamable template");
                       (patternMatchesOnlyLeaf pat, patternMatchesDocRoot pat))
                  | NONE => (false, false)
                val ctxP = if isLeaf then Grounded else Striding
                val ve0 = List.map (fn p => (#localName (#name p), Grounded)) (#params t)
                val (bp, bs) = analyzeSeqCtorAt (isDocRoot, ctxP, ve0, #body t)
              in
                if not (isStreamable (bp, bs)) then
                  failStream ("template in streamable mode '" ^ XmlName.qualifiedName mName ^
                              "' is not streamable (posture=" ^ postureToString bp ^
                              ", sweep=" ^ sweepToString bs ^ ")")
                else ()
              end
            ) tpls
          end
        ) streamModes

      (* 2. Check all streamable accumulators *)
      val () =
        List.app (fn acc =>
          if #streamable acc then
            let
              val (ip, isw) = analyzeXPathAt (false, Grounded, [], #src (#initialValue acc))
              val () =
                if not (isStreamable (ip, isw)) then
                  failStream ("non-motionless initial-value in streamable accumulator '" ^
                              XmlName.qualifiedName (#name acc) ^ "'")
                else ()
            in
              List.app (fn r =>
                let
                  val () = checkPatternMotionless (#matchPat r, "streamable accumulator '" ^ XmlName.qualifiedName (#name acc) ^ "'")
                  val isLeaf = patternMatchesOnlyLeaf (#matchPat r)
                  val isDocRoot = patternMatchesDocRoot (#matchPat r)
                  val ruleCtxP = if isLeaf then Grounded else Striding
                  val veR = [("value", Grounded)]
                  val (rp, rs) =
                    case #select r of
                      SOME xp => analyzeXPathAt (isDocRoot, ruleCtxP, veR, #src xp)
                    | NONE => analyzeSeqCtorAt (isDocRoot, ruleCtxP, veR, #body r)
                in
                  if rp = Roaming orelse rs <> Motionless then
                    failStream ("non-motionless rule in streamable accumulator '" ^
                                XmlName.qualifiedName (#name acc) ^ "' (posture=" ^
                                postureToString rp ^ ", sweep=" ^ sweepToString rs ^ ")")
                  else ()
                end
              ) (#rules acc)
            end
          else ()
        ) (#accumulators ss)

      (* 3. Walk all templates & functions for <xsl:stream> / <xsl:source-document streamable="yes"> *)
      val () = List.app (fn TemplateDecl t => walkForStreamConstructs (#body t)) (#templates ss)
      val () = List.app (fn TemplateDecl t => walkForStreamConstructs (#body t)) (#namedTemplates ss)
      val () = List.app (fn FunctionDecl f => walkForStreamConstructs (#body f)) (#functions ss)
    in
      ()
    end
end
