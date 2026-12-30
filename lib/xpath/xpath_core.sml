(* Shared XPath 3.1 evaluation core: axes, document-order sort, atomization,
   effective boolean value, collations, sequence types & coercion, casting,
   arithmetic, value/general comparisons, and deep-equal
   (docs/plans/lib/xml-part2.md, M6). *)

structure XPathCore =
struct
  (* ---- Helper constructors for common atomics ---- *)

  fun mkBool (b : bool) : XdmAtomic.atomic =
    {builtin = XdmAtomic.Boolean, typeName = NONE, value = XdmAtomic.ABool b}

  fun mkString (s : string) : XdmAtomic.atomic =
    {builtin = XdmAtomic.String, typeName = NONE, value = XdmAtomic.AString s}

  fun mkUntyped (s : string) : XdmAtomic.atomic =
    {builtin = XdmAtomic.UntypedAtomic, typeName = NONE, value = XdmAtomic.AUntyped s}

  fun mkAnyURI (s : string) : XdmAtomic.atomic =
    {builtin = XdmAtomic.AnyURI, typeName = NONE, value = XdmAtomic.AAnyURI s}

  fun mkInt (i : IntInf.int) : XdmAtomic.atomic =
    {builtin = XdmAtomic.Integer, typeName = NONE, value = XdmAtomic.AInteger i}

  fun mkIntFromInt (i : int) : XdmAtomic.atomic =
    mkInt (IntInf.fromInt i)

  fun mkDec (d : XdmDecimal.decimal) : XdmAtomic.atomic =
    {builtin = XdmAtomic.Decimal, typeName = NONE, value = XdmAtomic.ADecimal d}

  fun mkFloat (f : Real32.real) : XdmAtomic.atomic =
    {builtin = XdmAtomic.Float, typeName = NONE, value = XdmAtomic.AFloat f}

  fun mkDouble (r : real) : XdmAtomic.atomic =
    {builtin = XdmAtomic.Double, typeName = NONE, value = XdmAtomic.ADouble r}

  fun mkQName (q : XmlName.qname) : XdmAtomic.atomic =
    {builtin = XdmAtomic.QName, typeName = NONE, value = XdmAtomic.AQName q}

  fun seqAtomic (a : XdmAtomic.atomic) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic a)

  fun seqBool (b : bool) : Xdm.seq = seqAtomic (mkBool b)
  fun seqString (s : string) : Xdm.seq = seqAtomic (mkString s)
  fun seqInt (i : IntInf.int) : Xdm.seq = seqAtomic (mkInt i)
  fun seqDouble (r : real) : Xdm.seq = seqAtomic (mkDouble r)

  fun concatSeqs (seqs : Xdm.seq list) : Xdm.seq =
    let
      fun lp ([], acc) = Xdm.fromList (List.rev acc)
        | lp (s :: ss, acc) = lp (ss, List.revAppend (Xdm.toList s, acc))
    in
      lp (seqs, [])
    end

  (* ---- Document order sorting & deduplication ---- *)

  fun sortDocumentOrder (ns : Xdm.node list) : Xdm.node list =
    let
      fun isStrictSorted [] = true
        | isStrictSorted [_] = true
        | isStrictSorted (a :: (rest as b :: _)) =
            Xdm.compareOrder (a, b) = LESS andalso isStrictSorted rest
    in
      if isStrictSorted ns then ns else ListSort.sortUnique Xdm.compareOrder ns
    end

  (* ---- All 13 XPath axes (axis proximity order for reverse axes) ---- *)

  fun evaluateAxisEnum (ax : XPathAst.axis, n : Xdm.node) : Xdm.node list =
    case ax of
      XPathAst.AxisChild => Xdm.children n
    | XPathAst.AxisDescendant => Xdm.descendants n
    | XPathAst.AxisAttribute => Xdm.attributes n
    | XPathAst.AxisSelf => [n]
    | XPathAst.AxisDescendantOrSelf => n :: Xdm.descendants n
    | XPathAst.AxisFollowingSibling => Xdm.followingSiblings n
    | XPathAst.AxisFollowing => Xdm.following n
    | XPathAst.AxisNamespace => Xdm.namespaceNodes n
    | XPathAst.AxisParent =>
        (case Xdm.parent n of SOME p => [p] | NONE => [])
    | XPathAst.AxisAncestor => List.rev (Xdm.ancestors n)
    | XPathAst.AxisPrecedingSibling => List.rev (Xdm.precedingSiblings n)
    | XPathAst.AxisPreceding => List.rev (Xdm.preceding n)
    | XPathAst.AxisAncestorOrSelf => n :: List.rev (Xdm.ancestors n)

  fun evaluateAxis (axName : string, n : Xdm.node) : Xdm.node list =
    case XPathAst.axisFromName axName of
      SOME ax => evaluateAxisEnum (ax, n)
    | NONE => XPathAst.fail ("XPST0003", "Unknown XPath axis '" ^ axName ^ "'", NONE)

  fun principalKind (ax : XPathAst.axis) : Xdm.node_kind =
    case ax of
      XPathAst.AxisAttribute => Xdm.AttributeNode
    | XPathAst.AxisNamespace => Xdm.NamespaceNode
    | _ => Xdm.ElementNode

  (* ---- Atomization, EBV, String Value ---- *)

  fun atomizeItem (it : Xdm.item) : XdmAtomic.atomic list =
    case it of
      Xdm.Atomic a => [a]
    | Xdm.Node n => Xdm.typedValue n
    | Xdm.Array arr =>
        List.concat (List.map atomize (Xdm.arrayToList arr))
    | Xdm.Map _ =>
        XPathAst.fail ("FOTY0013", "Cannot atomize a map item", NONE)
    | Xdm.Func _ =>
        XPathAst.fail ("FOTY0013", "Cannot atomize a function item", NONE)

  and atomize (s : Xdm.seq) : XdmAtomic.atomic list =
    List.concat (List.map atomizeItem (Xdm.toList s))

  fun ebv (s : Xdm.seq) : bool =
    case Xdm.uncons s of
      NONE => false
    | SOME (Xdm.Node _, _) => true
    | SOME (first, rest) =>
        (case Xdm.uncons rest of
           SOME _ =>
             XPathAst.fail ("FORG0006", "Effective boolean value not defined for sequence of 2+ non-node items", NONE)
         | NONE =>
             (case first of
                Xdm.Atomic a =>
                  (case #value a of
                     XdmAtomic.ABool b => b
                   | XdmAtomic.AString st => size st > 0
                   | XdmAtomic.AUntyped st => size st > 0
                   | XdmAtomic.AAnyURI st => size st > 0
                   | XdmAtomic.AInteger iv => iv <> IntInf.fromInt 0
                   | XdmAtomic.ADecimal dv => XdmDecimal.compare (dv, XdmDecimal.zero) <> EQUAL
                   | XdmAtomic.AFloat fv =>
                       not (Real32.isNan fv) andalso not (Real.== (Real32.toLarge fv, 0.0))
                   | XdmAtomic.ADouble rv =>
                       not (Real.isNan rv) andalso not (Real.== (rv, 0.0))
                   | _ =>
                       XPathAst.fail ("FORG0006", "Effective boolean value not defined for xs:" ^ XdmAtomic.builtinName (#builtin a), NONE))
              | Xdm.Map _ => XPathAst.fail ("FORG0006", "Effective boolean value not defined for map", NONE)
              | Xdm.Array _ => XPathAst.fail ("FORG0006", "Effective boolean value not defined for array", NONE)
              | Xdm.Func _ => XPathAst.fail ("FORG0006", "Effective boolean value not defined for function", NONE)
              | Xdm.Node _ => true))

  fun stringValueOfItem (it : Xdm.item) : string =
    case it of
      Xdm.Node n => Xdm.stringValue n
    | Xdm.Atomic a => XdmAtomic.canonicalString a
    | Xdm.Map _ => XPathAst.fail ("FOTY0014", "String value is not defined for map", NONE)
    | Xdm.Array _ => XPathAst.fail ("FOTY0014", "String value is not defined for array", NONE)
    | Xdm.Func _ => XPathAst.fail ("FOTY0014", "String value is not defined for function", NONE)

  fun stringValueOfSeq (s : Xdm.seq) : string =
    case Xdm.toList s of
      [] => ""
    | [it] => stringValueOfItem it
    | _ => XPathAst.fail ("XPTY0004", "A sequence of more than one item is not allowed as argument to fn:string()", NONE)

  (* ---- Collations (Codepoint, HTML ASCII CI, UCA) ---- *)

  val asciiLower = Ascii.toLower

  fun isIgnorablePunct cp =
    case CodePoint.major (CodePoint.category cp) of
      CodePoint.Punctuation => true
    | CodePoint.Separator => true
    | _ => false

  fun stripMarks (cps : int list) : int list =
    List.filter (fn cp => CodePoint.major (CodePoint.category cp) <> CodePoint.Mark) cps

  fun foldLowerCps (cps : int list) : int list =
    List.map CaseFold.foldCodePoint cps

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (a :: xs, b :: ys) =
        (case Int.compare (a, b) of
           EQUAL => cmpIntList (xs, ys)
         | ord => ord)

  fun ucaCaseRank (upperFirst : bool, cp : int) : int =
    let
      val cat = CodePoint.category cp
    in
      case cat of
        CodePoint.UppercaseLetter => if upperFirst then 0 else 2
      | CodePoint.TitlecaseLetter => 1
      | CodePoint.LowercaseLetter => if upperFirst then 2 else 0
      | _ => 1
    end

  fun parseUcaParams (query : string) : {strength : string, caseFirst : string, alternate : string} =
    let
      val parts = String.tokens (fn c => c = #";" orelse c = #"&") query
      fun step (p, acc as {strength, caseFirst, alternate}) =
        let
          val eqIdx =
            let
              fun find i =
                if i >= size p then NONE
                else if String.sub (p, i) = #"=" then SOME i
                else find (i + 1)
            in find 0 end
        in
          case eqIdx of
            NONE => acc
          | SOME idx =>
              let
                val k = String.substring (p, 0, idx)
                val v = String.extract (p, idx + 1, NONE)
              in
                case k of
                  "strength" => {strength = v, caseFirst = caseFirst, alternate = alternate}
                | "caseFirst" => {strength = strength, caseFirst = v, alternate = alternate}
                | "alternate" => {strength = strength, caseFirst = caseFirst, alternate = v}
                | _ => acc
              end
        end
    in
      List.foldl step {strength = "tertiary", caseFirst = "lower", alternate = "non-ignorable"} parts
    end

  fun makeUcaComparator (query : string) : string * string -> order =
    let
      val {strength, caseFirst, alternate} = parseUcaParams query
      val shifted = (alternate = "shifted")
      val upperFirst = (caseFirst = "upper")
      fun primaryCps s =
        let
          val nfd = Normalize.nfdList (Utf8.explode s)
          val base = foldLowerCps (stripMarks nfd)
        in
          if shifted then List.filter (fn cp => not (isIgnorablePunct cp)) base else base
        end
      fun secondaryCps s =
        let
          val nfd = Normalize.nfdList (Utf8.explode s)
          val folded = foldLowerCps nfd
        in
          if shifted then List.filter (fn cp => not (isIgnorablePunct cp)) folded else folded
        end
      fun tertiaryRanks s =
        let val nfd = Normalize.nfdList (Utf8.explode s)
        in List.map (fn cp => ucaCaseRank (upperFirst, cp)) nfd end
    in
      case strength of
        "primary" => (fn (a, b) => cmpIntList (primaryCps a, primaryCps b))
      | "1" => (fn (a, b) => cmpIntList (primaryCps a, primaryCps b))
      | "secondary" =>
          (fn (a, b) =>
            case cmpIntList (primaryCps a, primaryCps b) of
              EQUAL => cmpIntList (secondaryCps a, secondaryCps b)
            | ord => ord)
      | "2" =>
          (fn (a, b) =>
            case cmpIntList (primaryCps a, primaryCps b) of
              EQUAL => cmpIntList (secondaryCps a, secondaryCps b)
            | ord => ord)
      | "tertiary" =>
          (fn (a, b) =>
            case cmpIntList (primaryCps a, primaryCps b) of
              EQUAL =>
                (case cmpIntList (secondaryCps a, secondaryCps b) of
                   EQUAL => cmpIntList (tertiaryRanks a, tertiaryRanks b)
                 | ord => ord)
            | ord => ord)
      | "3" =>
          (fn (a, b) =>
            case cmpIntList (primaryCps a, primaryCps b) of
              EQUAL =>
                (case cmpIntList (secondaryCps a, secondaryCps b) of
                   EQUAL => cmpIntList (tertiaryRanks a, tertiaryRanks b)
                 | ord => ord)
            | ord => ord)
      | "quaternary" =>
          (fn (a, b) =>
            case cmpIntList (primaryCps a, primaryCps b) of
              EQUAL =>
                (case cmpIntList (secondaryCps a, secondaryCps b) of
                   EQUAL =>
                     (case cmpIntList (tertiaryRanks a, tertiaryRanks b) of
                        EQUAL => String.compare (a, b)
                      | ord => ord)
                 | ord => ord)
            | ord => ord)
      | "identical" =>
          (fn (a, b) =>
            case cmpIntList (primaryCps a, primaryCps b) of
              EQUAL =>
                (case cmpIntList (secondaryCps a, secondaryCps b) of
                   EQUAL =>
                     (case cmpIntList (tertiaryRanks a, tertiaryRanks b) of
                        EQUAL => String.compare (a, b)
                      | ord => ord)
                 | ord => ord)
            | ord => ord)
      | _ => XPathAst.fail ("FOCH0002", "Unsupported UCA collation strength '" ^ strength ^ "'", NONE)
    end

  fun ucaKeyBytes (query : string, s : string) : Word8Vector.vector =
    let
      val {strength, caseFirst, alternate} = parseUcaParams query
      val shifted = (alternate = "shifted")
      val upperFirst = (caseFirst = "upper")
      val nfd = Normalize.nfdList (Utf8.explode s)
      val base = foldLowerCps (stripMarks nfd)
      val primary = if shifted then List.filter (fn cp => not (isIgnorablePunct cp)) base else base
      val folded = foldLowerCps nfd
      val secondary = if shifted then List.filter (fn cp => not (isIgnorablePunct cp)) folded else folded
      val tertiary = List.map (fn cp => ucaCaseRank (upperFirst, cp)) nfd
      fun pushInt32 (v : int, acc : Word8.word list) : Word8.word list =
        let
          val w = Word.fromInt v
          val b0 = Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w24), 0wxFF)))
          val b1 = Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF)))
          val b2 = Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF)))
          val b3 = Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))
        in
          b3 :: b2 :: b1 :: b0 :: acc
        end
      fun pushCps (cps, acc) =
        let val acc1 = List.foldl (fn (cp, a) => pushInt32 (cp + 1, a)) acc cps
        in 0w0 :: 0w0 :: 0w0 :: 0w0 :: acc1 end
      fun pushRanks (ranks, acc) =
        let val acc1 = List.foldl (fn (rk, a) => Word8.fromInt (rk + 1) :: a) acc ranks
        in 0w0 :: acc1 end
      fun pushRawBytes (strVal, acc) =
        let
          val bv = Byte.stringToBytes strVal
          val len = Word8Vector.length bv
          fun lp (i, a) = if i >= len then a else lp (i + 1, Word8Vector.sub (bv, i) :: a)
        in lp (0, acc) end
      val acc1 = pushCps (primary, [])
      val accFinal =
        case strength of
          "primary" => acc1
        | "1" => acc1
        | "secondary" => pushCps (secondary, acc1)
        | "2" => pushCps (secondary, acc1)
        | "tertiary" => pushRanks (tertiary, pushCps (secondary, acc1))
        | "3" => pushRanks (tertiary, pushCps (secondary, acc1))
        | "quaternary" => pushRawBytes (s, pushRanks (tertiary, pushCps (secondary, acc1)))
        | "identical" => pushRawBytes (s, pushRanks (tertiary, pushCps (secondary, acc1)))
        | _ => XPathAst.fail ("FOCH0002", "Unsupported UCA collation strength '" ^ strength ^ "'", NONE)
    in
      Word8Vector.fromList (List.rev accFinal)
    end

  fun collationKeyBytes (uri : string, s : string) : Word8Vector.vector =
    if uri = XPathAst.collationCodepoint then
      Byte.stringToBytes s
    else if uri = XPathAst.collationHtmlAscii then
      Byte.stringToBytes (asciiLower s)
    else if uri = XPathAst.collationUcaPrefix then
      ucaKeyBytes ("", s)
    else if String.isPrefix (XPathAst.collationUcaPrefix ^ "?") uri then
      ucaKeyBytes (String.extract (uri, size XPathAst.collationUcaPrefix + 1, NONE), s)
    else
      Byte.stringToBytes s

  fun compareWithCollation (uri : string) : string * string -> order =
    if uri = XPathAst.collationCodepoint then
      String.compare
    else if uri = XPathAst.collationHtmlAscii then
      (fn (a, b) => String.compare (asciiLower a, asciiLower b))
    else if uri = XPathAst.collationUcaPrefix then
      makeUcaComparator ""
    else if String.isPrefix (XPathAst.collationUcaPrefix ^ "?") uri then
      makeUcaComparator (String.extract (uri, size XPathAst.collationUcaPrefix + 1, NONE))
    else
      XPathAst.fail ("FOCH0002", "Unknown collation URI '" ^ uri ^ "'", NONE)

  fun resolveCollation (XPathContext.Dyn d, uriOpt : string option) : string * (string * string -> order) =
    let
      val uri =
        case uriOpt of
          NONE => #defaultCollation d
        | SOME u =>
            (case #staticBaseUri d of
               SOME base =>
                 (let val r = Uri.parse (Uri.Rfc3987, u)
                  in if Uri.hasScheme r then u else Uri.toString (Uri.resolve {base = base, reference = r}) end
                  handle Uri.InvalidUri _ => u)
             | NONE => u)
    in
      case List.find (fn (u, _) => u = uri) (#collations d) of
        SOME (_, cmp) => (uri, cmp)
      | NONE => (uri, compareWithCollation uri)
    end

  (* Collation-aware substring search helpers *)

  fun splitCodepoints (s : string) : (int * int * int) list =
    (* list of (cp, byteStart, byteLen) *)
    let
      val n = size s
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let val (cp, len) = Utf8.next (s, i)
          in loop (i + len, (cp, i, len) :: acc) end
    in
      loop (0, [])
    end

  fun matchBytesAt (haystack : string, offset : int, needle : string) : bool =
    let
      val nLen = size needle
      fun lp k =
        if k >= nLen then true
        else if String.sub (haystack, offset + k) = String.sub (needle, k) then lp (k + 1)
        else false
    in
      lp 0
    end

  fun collationFind (cmp : string * string -> order, uri : string, haystack : string, needle : string) : (int * int) option =
    (* Returns SOME (byteStart, byteEnd) of first match in haystack *)
    if needle = "" then SOME (0, 0)
    else if uri = XPathAst.collationCodepoint then
      let
        val hLen = size haystack
        val nLen = size needle
        fun loop i =
          if i + nLen > hLen then NONE
          else if matchBytesAt (haystack, i, needle) then SOME (i, i + nLen)
          else loop (i + 1)
      in loop 0 end
    else if uri = XPathAst.collationHtmlAscii then
      let
        val hLow = asciiLower haystack
        val nLow = asciiLower needle
        val hLen = size hLow
        val nLen = size nLow
        fun loop i =
          if i + nLen > hLen then NONE
          else if matchBytesAt (hLow, i, nLow) then SOME (i, i + nLen)
          else loop (i + 1)
      in loop 0 end
    else
      (* General collation match over UTF-8 codepoint boundaries *)
      let
        val hVec = Vector.fromList (splitCodepoints haystack)
        val hN = Vector.length hVec
        fun tryFrom i =
          if i >= hN then NONE
          else
            let
              val (_, bStart, _) = Vector.sub (hVec, i)
              fun tryEnd j =
                if j > hN then tryFrom (i + 1)
                else
                  let
                    val bEnd =
                      if j = hN then size haystack
                      else #2 (Vector.sub (hVec, j))
                    val sub = String.substring (haystack, bStart, bEnd - bStart)
                  in
                    if cmp (sub, needle) = EQUAL then SOME (bStart, bEnd)
                    else tryEnd (j + 1)
                  end
            in
              tryEnd (i + 1)
            end
      in
        tryFrom 0
      end

  fun collationStartsWith (cmp, uri, haystack, needle) =
    if needle = "" then true
    else if uri = XPathAst.collationCodepoint then String.isPrefix needle haystack
    else if uri = XPathAst.collationHtmlAscii then String.isPrefix (asciiLower needle) (asciiLower haystack)
    else
      let
        val hVec = Vector.fromList (splitCodepoints haystack)
        val hN = Vector.length hVec
        fun tryEnd j =
          if j > hN then false
          else
            let
              val bEnd = if j = hN then size haystack else #2 (Vector.sub (hVec, j))
              val sub = String.substring (haystack, 0, bEnd)
            in
              cmp (sub, needle) = EQUAL orelse tryEnd (j + 1)
            end
      in tryEnd 1 end

  fun collationEndsWith (cmp, uri, haystack, needle) =
    if needle = "" then true
    else if uri = XPathAst.collationCodepoint then String.isSuffix needle haystack
    else if uri = XPathAst.collationHtmlAscii then String.isSuffix (asciiLower needle) (asciiLower haystack)
    else
      let
        val hVec = Vector.fromList (splitCodepoints haystack)
        val hN = Vector.length hVec
        fun tryStart i =
          if i >= hN then false
          else
            let
              val bStart = #2 (Vector.sub (hVec, i))
              val sub = String.extract (haystack, bStart, NONE)
            in
              cmp (sub, needle) = EQUAL orelse tryStart (i + 1)
            end
      in tryStart 0 end

  (* ---- Numeric helpers ---- *)

  fun isNumericBuiltin bt =
    XdmAtomic.isSubtypeOf (bt, XdmAtomic.Decimal) orelse
    bt = XdmAtomic.Float orelse
    bt = XdmAtomic.Double

  fun isNumericAtomic (a : XdmAtomic.atomic) = isNumericBuiltin (#builtin a)

  fun isStringLike (a : XdmAtomic.atomic) =
    XdmAtomic.isSubtypeOf (#builtin a, XdmAtomic.String) orelse
    #builtin a = XdmAtomic.UntypedAtomic orelse
    #builtin a = XdmAtomic.AnyURI

  fun atomicToDouble (a : XdmAtomic.atomic) : real =
    case #value a of
      XdmAtomic.ADouble r => r
    | XdmAtomic.AFloat f => Real32.toLarge f
    | XdmAtomic.ADecimal d => XdmDecimal.toReal d
    | XdmAtomic.AInteger iv => Real.fromLargeInt iv
    | XdmAtomic.AUntyped s =>
        let
          val c = XdmAtomic.parseLexical (XdmAtomic.Double, s)
            handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE)
        in
          case #value c of XdmAtomic.ADouble r => r | _ => 0.0
        end
    | _ => XPathAst.fail ("XPTY0004", "Expected numeric value, got xs:" ^ XdmAtomic.builtinName (#builtin a), NONE)

  fun atomicToFloat (a : XdmAtomic.atomic) : Real32.real =
    case #value a of
      XdmAtomic.AFloat f => f
    | XdmAtomic.ADecimal d => XdmDecimal.toReal32 d
    | XdmAtomic.AInteger iv => Real32.fromLargeInt iv
    | _ => XPathAst.fail ("XPTY0004", "Cannot promote to xs:float", NONE)

  fun atomicToDecimal (a : XdmAtomic.atomic) : XdmDecimal.decimal =
    case #value a of
      XdmAtomic.ADecimal d => d
    | XdmAtomic.AInteger iv => XdmDecimal.fromIntInf iv
    | _ => XPathAst.fail ("XPTY0004", "Cannot promote to xs:decimal", NONE)

  (* ---- Casting ---- *)

  fun castQNameWithNs (nsMap : (string * string) list, defElemNs : string option, s : string) : XdmAtomic.atomic =
    let
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      val trimmed = Ascii.trimWith isWs s
    in
      case XmlName.splitQName trimmed of
        NONE => XPathAst.fail ("FORG0001", "Invalid lexical QName '" ^ trimmed ^ "'", NONE)
      | SOME (NONE, loc) =>
          mkQName {uri = defElemNs, localName = loc, prefix = NONE}
      | SOME (SOME pref, loc) =>
          (case List.find (fn (p, _) => p = pref) nsMap of
             SOME (_, u) => mkQName {uri = SOME u, localName = loc, prefix = SOME pref}
           | NONE => XPathAst.fail ("FONS0004", "No namespace binding for prefix '" ^ pref ^ "'", NONE))
    end

  fun castAtomicWith (nsMap, defElemNs, typeCheckHookOpt, a : XdmAtomic.atomic, targetQ : XmlName.qname) : XdmAtomic.atomic =
    if #uri targetQ = SOME XPathAst.xsNs then
      if #localName targetQ = "error" then
        XPathAst.fail ("FORG0001", "Cannot cast any value to xs:error", NONE)
      else if #localName targetQ = "QName" then
        (case #value a of
           XdmAtomic.AQName _ => a
         | XdmAtomic.AString s => castQNameWithNs (nsMap, defElemNs, s)
         | XdmAtomic.AUntyped s => castQNameWithNs (nsMap, defElemNs, s)
         | _ => XPathAst.fail ("XPTY0004", "Cannot cast xs:" ^ XdmAtomic.builtinName (#builtin a) ^ " to xs:QName", NONE))
      else
        case XdmAtomic.builtinFromName (#localName targetQ) of
          SOME XdmAtomic.AnyAtomicType =>
            XPathAst.fail ("XPST0080", "Cannot cast to abstract type xs:anyAtomicType", NONE)
        | SOME XdmAtomic.Notation =>
            XPathAst.fail ("XPST0080", "Cannot cast to abstract type xs:NOTATION", NONE)
        | SOME bt =>
            (XdmAtomic.castBuiltin (a, bt)
             handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
        | NONE =>
            XPathAst.fail ("XPST0051", "Unknown XML Schema type xs:" ^ #localName targetQ, NONE)
    else
      (* User-defined simple type hook *)
      case typeCheckHookOpt of
        SOME hook =>
          if hook (targetQ, a) then
            {builtin = #builtin a, typeName = SOME targetQ, value = #value a}
          else
            XPathAst.fail ("FORG0001", "Value does not satisfy user-defined type " ^ XmlName.qualifiedName targetQ, NONE)
      | NONE =>
          XPathAst.fail ("XPST0051", "Unknown atomic type '" ^ XmlName.qualifiedName targetQ ^ "'", NONE)

  (* ---- KindTest, NodeTest, SequenceType matching & coercion ---- *)

  fun matchesTypeAnnotation (actualQ : XmlName.qname, expectedQ : XmlName.qname) : bool =
    if XmlName.equalExpanded (actualQ, expectedQ) then true
    else if #uri expectedQ = SOME XPathAst.xsNs andalso (#localName expectedQ = "anyType" orelse #localName expectedQ = "anySimpleType") then true
    else if #uri actualQ = SOME XPathAst.xsNs andalso #uri expectedQ = SOME XPathAst.xsNs then
      (case (XdmAtomic.builtinFromName (#localName actualQ), XdmAtomic.builtinFromName (#localName expectedQ)) of
         (SOME b1, SOME b2) => XdmAtomic.isSubtypeOf (b1, b2)
       | _ => false)
    else false

  fun matchesKindTest (kt : XPathAst.kind_test, n : Xdm.node) : bool =
    case kt of
      XPathAst.AnyKind => true
    | XPathAst.TextKind => Xdm.nodeKind n = Xdm.TextNode
    | XPathAst.CommentKind => Xdm.nodeKind n = Xdm.CommentNode
    | XPathAst.NamespaceKind => Xdm.nodeKind n = Xdm.NamespaceNode
    | XPathAst.PIKind NONE => Xdm.nodeKind n = Xdm.PINode
    | XPathAst.PIKind (SOME tgt) =>
        Xdm.nodeKind n = Xdm.PINode andalso Xdm.piTarget n = SOME tgt
    | XPathAst.DocumentKind NONE => Xdm.nodeKind n = Xdm.DocumentNode
    | XPathAst.DocumentKind (SOME innerKt) =>
        Xdm.nodeKind n = Xdm.DocumentNode andalso
        let
          val elems = List.filter (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children n)
        in
          case elems of
            [el] => matchesKindTest (innerKt, el)
          | _ => false
        end
    | XPathAst.ElementKind {name, typeName, nillable} =>
        Xdm.nodeKind n = Xdm.ElementNode andalso
        (case name of
           NONE => true
         | SOME q =>
             (case Xdm.nodeName n of
                SOME nq => XmlName.equalExpanded (nq, q)
              | NONE => false)) andalso
        (case typeName of
           NONE => true
         | SOME tq =>
             matchesTypeAnnotation (Xdm.typeName n, tq) andalso
             (nillable orelse not (Xdm.isNilled n)))
    | XPathAst.AttributeKind {name, typeName} =>
        Xdm.nodeKind n = Xdm.AttributeNode andalso
        (case name of
           NONE => true
         | SOME q =>
             (case Xdm.nodeName n of
                SOME nq => XmlName.equalExpanded (nq, q)
              | NONE => false)) andalso
        (case typeName of
           NONE => true
         | SOME tq => matchesTypeAnnotation (Xdm.typeName n, tq))
    | XPathAst.SchemaElementKind q =>
        Xdm.nodeKind n = Xdm.ElementNode andalso
        (case Xdm.nodeName n of SOME nq => XmlName.equalExpanded (nq, q) | NONE => false)
    | XPathAst.SchemaAttributeKind q =>
        Xdm.nodeKind n = Xdm.AttributeNode andalso
        (case Xdm.nodeName n of SOME nq => XmlName.equalExpanded (nq, q) | NONE => false)

  fun matchesNodeTest (ax : XPathAst.axis, nt : XPathAst.node_test, n : Xdm.node) : bool =
    case nt of
      XPathAst.KindTest kt => matchesKindTest (kt, n)
    | XPathAst.NameTest nameT =>
        let val pk = principalKind ax
        in
          if Xdm.nodeKind n <> pk then false
          else
            case nameT of
              XPathAst.WildAny => true
            | XPathAst.WildLocal loc =>
                (case pk of
                   Xdm.NamespaceNode => Xdm.nsPrefix n = SOME loc
                 | _ =>
                     (case Xdm.nodeName n of
                        SOME q => #localName q = loc
                      | NONE => false))
            | XPathAst.WildUri uOpt =>
                (case pk of
                   Xdm.NamespaceNode => uOpt = NONE
                 | _ =>
                     (case Xdm.nodeName n of
                        SOME q => #uri q = uOpt
                      | NONE => false))
            | XPathAst.ExactQName q =>
                (case pk of
                   Xdm.NamespaceNode =>
                     #uri q = NONE andalso Xdm.nsPrefix n = SOME (#localName q)
                 | _ =>
                     (case Xdm.nodeName n of
                        SOME nq => XmlName.equalExpanded (nq, q)
                      | NONE => false))
        end

  fun matchesAtomicType (hookOpt : (XmlName.qname * XdmAtomic.atomic -> bool) option, q : XmlName.qname, a : XdmAtomic.atomic) : bool =
    if #uri q = SOME XPathAst.xsNs then
      if #localName q = "anyAtomicType" then true
      else if #localName q = "numeric" then isNumericAtomic a
      else
        case XdmAtomic.builtinFromName (#localName q) of
          SOME bt => XdmAtomic.isSubtypeOf (#builtin a, bt)
        | NONE => false
    else
      (case #typeName a of
         SOME tn => if XmlName.equalExpanded (tn, q) then true else
           (case hookOpt of SOME h => h (q, a) | NONE => false)
       | NONE =>
           (case hookOpt of SOME h => h (q, a) | NONE => false))

  fun matchItemTypeWith (hookOpt : (XmlName.qname * XdmAtomic.atomic -> bool) option) (it : XPathAst.item_type, item : Xdm.item) : bool =
    case it of
      XPathAst.ItemAny => true
    | XPathAst.ItemAtomic q =>
        (case item of
           Xdm.Atomic a => matchesAtomicType (hookOpt, q, a)
         | _ => false)
    | XPathAst.ItemKind kt =>
        (case item of
           Xdm.Node n => matchesKindTest (kt, n)
         | _ => false)
    | XPathAst.ItemFunctionAny =>
        (case item of
           Xdm.Func _ => true
         | Xdm.Map _ => true
         | Xdm.Array _ => true
         | _ => false)
    | XPathAst.ItemFunction {params, ret} =>
        (case item of
           Xdm.Func f => Xdm.funcArity f = List.length params
         | Xdm.Map m =>
             (case params of
                [(pIt, pOcc)] =>
                  let
                    val pOk =
                      case (pIt, pOcc) of
                        (_, XPathAst.OccZero) => true
                      | (XPathAst.ItemAtomic _, XPathAst.OccOne) => true
                      | _ => false
                  in
                    pOk andalso
                    matchSequenceTypeWith hookOpt (ret, Xdm.empty) andalso
                    List.all (fn (_, v) => matchSequenceTypeWith hookOpt (ret, v)) (Xdm.mapEntries m)
                  end
              | _ => false)
         | Xdm.Array arr =>
             (case params of
                [(pIt, pOcc)] =>
                  let
                    val pOk =
                      case (pIt, pOcc) of
                        (_, XPathAst.OccZero) => true
                      | (XPathAst.ItemAtomic q, XPathAst.OccOne) =>
                          #uri q = SOME XPathAst.xsNs andalso
                          (case XdmAtomic.builtinFromName (#localName q) of
                             SOME bt => XdmAtomic.isSubtypeOf (bt, XdmAtomic.Integer)
                           | NONE => false)
                      | _ => false
                  in
                    pOk andalso
                    List.all (fn v => matchSequenceTypeWith hookOpt (ret, v)) (Xdm.arrayToList arr)
                  end
              | _ => false)
         | _ => false)
    | XPathAst.ItemMapAny =>
        (case item of Xdm.Map _ => true | _ => false)
    | XPathAst.ItemMap {key, value} =>
        (case item of
           Xdm.Map m =>
             List.all (fn (k, v) =>
               matchesAtomicType (hookOpt, key, k) andalso
               matchSequenceTypeWith hookOpt (value, v))
               (Xdm.mapEntries m)
         | _ => false)
    | XPathAst.ItemArrayAny =>
        (case item of Xdm.Array _ => true | _ => false)
    | XPathAst.ItemArray elemTy =>
        (case item of
           Xdm.Array arr =>
             List.all (fn v => matchSequenceTypeWith hookOpt (elemTy, v)) (Xdm.arrayToList arr)
         | _ => false)

  and matchSequenceTypeWith (hookOpt : (XmlName.qname * XdmAtomic.atomic -> bool) option) ((it, occ) : XPathAst.sequence_type, s : Xdm.seq) : bool =
    let
      val items = Xdm.toList s
      val len = List.length items
      val cardOk =
        case occ of
          XPathAst.OccZero => len = 0
        | XPathAst.OccOne => len = 1
        | XPathAst.OccOpt => len <= 1
        | XPathAst.OccStar => true
        | XPathAst.OccPlus => len >= 1
    in
      cardOk andalso (occ = XPathAst.OccZero orelse List.all (fn x => matchItemTypeWith hookOpt (it, x)) items)
    end

  fun matchItemType (it, item) = matchItemTypeWith NONE (it, item)
  fun matchSequenceType (st, s) = matchSequenceTypeWith NONE (st, s)

  fun coerceAtomic (hookOpt, targetQ : XmlName.qname, a : XdmAtomic.atomic) : XdmAtomic.atomic =
    if matchesAtomicType (hookOpt, targetQ, a) then a
    else if #uri targetQ = SOME XPathAst.xsNs then
      let val loc = #localName targetQ
      in
        if #builtin a = XdmAtomic.UntypedAtomic then
          if loc = "numeric" then
            mkDouble (atomicToDouble a)
          else if loc = "QName" orelse loc = "NOTATION" then
            XPathAst.fail ("XPTY0117", "Cannot convert xs:untypedAtomic to namespace-sensitive type xs:" ^ loc, NONE)
          else
            castAtomicWith ([], NONE, hookOpt, a, targetQ)
        else if loc = "string" andalso #builtin a = XdmAtomic.AnyURI then
          (XdmAtomic.castBuiltin (a, XdmAtomic.String)
           handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
        else if loc = "double" andalso (isNumericAtomic a) then
          (XdmAtomic.castBuiltin (a, XdmAtomic.Double)
           handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
        else if loc = "float" andalso XdmAtomic.isSubtypeOf (#builtin a, XdmAtomic.Decimal) then
          (XdmAtomic.castBuiltin (a, XdmAtomic.Float)
           handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
        else
          XPathAst.fail ("XPTY0004", "Cannot convert xs:" ^ XdmAtomic.builtinName (#builtin a) ^ " to xs:" ^ loc, NONE)
      end
    else
      XPathAst.fail ("XPTY0004", "Value does not match required atomic type " ^ XmlName.qualifiedName targetQ, NONE)

  fun invokeFunctionItem (item : Xdm.item, args : Xdm.seq list) : Xdm.seq =
    case item of
      Xdm.Func f =>
        if Xdm.funcArity f <> List.length args then
          XPathAst.fail ("XPTY0004", "Function arity mismatch: expected " ^ Int.toString (Xdm.funcArity f) ^ ", got " ^ Int.toString (List.length args), NONE)
        else
          Xdm.callFunc (f, args)
    | Xdm.Map m =>
        (case args of
           [kSeq] =>
             (case atomize kSeq of
                [k] => Option.getOpt (Xdm.mapGet (m, k), Xdm.empty)
              | _ => XPathAst.fail ("XPTY0004", "Map lookup key must be a single atomic value", NONE))
         | _ => XPathAst.fail ("XPTY0004", "Map invocation requires exactly 1 argument", NONE))
    | Xdm.Array arr =>
        (case args of
           [iSeq] =>
             (case atomize iSeq of
                [a] =>
                  let
                    val iv =
                      case #value (coerceAtomic (NONE, {uri = SOME XPathAst.xsNs, localName = "integer", prefix = SOME "xs"}, a)) of
                        XdmAtomic.AInteger n => n
                      | _ => XPathAst.fail ("XPTY0004", "Array index must be xs:integer", NONE)
                    val idx = IntInf.toInt iv handle Overflow => ~1
                  in
                    if idx < 1 orelse idx > Xdm.arraySize arr then
                      XPathAst.fail ("FOAY0001", "Array index " ^ IntInf.toString iv ^ " out of bounds", NONE)
                    else
                      Xdm.arrayGet (arr, idx)
                  end
              | _ => XPathAst.fail ("XPTY0004", "Array index must be a single xs:integer", NONE))
         | _ => XPathAst.fail ("XPTY0004", "Array invocation requires exactly 1 argument", NONE))
    | _ => XPathAst.fail ("XPTY0004", "Item is not a function, map, or array", NONE)

  fun coerceSequenceTypeWith (hookOpt : (XmlName.qname * XdmAtomic.atomic -> bool) option) ((it, occ) : XPathAst.sequence_type, s : Xdm.seq) : Xdm.seq =
    let
      fun checkCard items =
        let val len = List.length items
        in
          case occ of
            XPathAst.OccZero =>
              if len = 0 then () else XPathAst.fail ("XPTY0004", "Expected empty-sequence()", NONE)
          | XPathAst.OccOne =>
              if len = 1 then () else XPathAst.fail ("XPTY0004", "Expected sequence of exactly 1 item, got " ^ Int.toString len, NONE)
          | XPathAst.OccOpt =>
              if len <= 1 then () else XPathAst.fail ("XPTY0004", "Expected sequence of at most 1 item, got " ^ Int.toString len, NONE)
          | XPathAst.OccStar => ()
          | XPathAst.OccPlus =>
              if len >= 1 then () else XPathAst.fail ("XPTY0004", "Expected non-empty sequence", NONE)
        end
    in
      if occ = XPathAst.OccZero then
        (checkCard (Xdm.toList s); Xdm.empty)
      else
        case it of
          XPathAst.ItemAtomic targetQ =>
            let
              val atoms = atomize s
              val coerced = List.map (fn a => Xdm.Atomic (coerceAtomic (hookOpt, targetQ, a))) atoms
            in
              checkCard coerced;
              Xdm.fromList coerced
            end
        | XPathAst.ItemFunction {params, ret} =>
            let
              val items = Xdm.toList s
              val () = checkCard items
              val expectedArity = List.length params
              fun wrap item =
                let
                  val actualArity =
                    case item of
                      Xdm.Func f => Xdm.funcArity f
                    | Xdm.Map _ => 1
                    | Xdm.Array _ => 1
                    | _ => XPathAst.fail ("XPTY0004", "Expected function item", NONE)
                  val () =
                    if actualArity <> expectedArity then
                      XPathAst.fail ("XPTY0004", "Function coercion arity mismatch", NONE)
                    else ()
                  val nameOpt =
                    case item of Xdm.Func f => Xdm.funcName f | _ => NONE
                  val wrapped =
                    Xdm.makeFunc {
                      name = nameOpt,
                      arity = expectedArity,
                      call = fn rawArgs =>
                        let
                          val cArgs = ListPair.map (fn (st, arg) => coerceSequenceTypeWith hookOpt (st, arg)) (params, rawArgs)
                          val res = invokeFunctionItem (item, cArgs)
                        in
                          coerceSequenceTypeWith hookOpt (ret, res)
                        end
                    }
                in
                  Xdm.Func wrapped
                end
            in
              Xdm.fromList (List.map wrap items)
            end
        | _ =>
            let
              val items = Xdm.toList s
              val () = checkCard items
            in
              if List.all (fn x => matchItemTypeWith hookOpt (it, x)) items then s
              else XPathAst.fail ("XPTY0004", "Sequence does not match required SequenceType", NONE)
            end
    end

  fun coerceSequenceType (st, s) = coerceSequenceTypeWith NONE (st, s)

  (* ---- Value & General Comparison ---- *)

  fun compareBytes (a : Word8Vector.vector, b : Word8Vector.vector) : order =
    let
      val la = Word8Vector.length a
      val lb = Word8Vector.length b
      val lim = Int.min (la, lb)
      fun loop i =
        if i >= lim then Int.compare (la, lb)
        else
          case Word8.compare (Word8Vector.sub (a, i), Word8Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun compareDoubles (x : real, y : real) : order option =
    if Real.isNan x orelse Real.isNan y then NONE
    else if Real.== (x, y) then SOME EQUAL
    else if Real.< (x, y) then SOME LESS
    else SOME GREATER

  fun compareFloats (x : Real32.real, y : Real32.real) : order option =
    compareDoubles (Real32.toLarge x, Real32.toLarge y)

  fun compareNumericsXPath (a : XdmAtomic.atomic, b : XdmAtomic.atomic) : order option =
    (* XPath 3.1 numeric type promotion for value/general comparisons *)
    case (#value a, #value b) of
      (XdmAtomic.AInteger i1, XdmAtomic.AInteger i2) => SOME (IntInf.compare (i1, i2))
    | (XdmAtomic.ADouble _, _) => compareDoubles (atomicToDouble a, atomicToDouble b)
    | (_, XdmAtomic.ADouble _) => compareDoubles (atomicToDouble a, atomicToDouble b)
    | (XdmAtomic.AFloat _, _) => compareFloats (atomicToFloat a, atomicToFloat b)
    | (_, XdmAtomic.AFloat _) => compareFloats (atomicToFloat a, atomicToFloat b)
    | _ => SOME (XdmDecimal.compare (atomicToDecimal a, atomicToDecimal b))

  fun evalOrderOp (opStr : string, ordOpt : order option) : bool =
    case (opStr, ordOpt) of
      ("eq", SOME EQUAL) => true
    | ("eq", _) => false
    | ("ne", SOME EQUAL) => false
    | ("ne", _) => true
    | ("lt", SOME LESS) => true
    | ("lt", _) => false
    | ("le", SOME LESS) => true
    | ("le", SOME EQUAL) => true
    | ("le", _) => false
    | ("gt", SOME GREATER) => true
    | ("gt", _) => false
    | ("ge", SOME GREATER) => true
    | ("ge", SOME EQUAL) => true
    | ("ge", _) => false
    | _ => XPathAst.fail ("XPST0003", "Unknown value comparison operator '" ^ opStr ^ "'", NONE)

  fun valueCompareAtom (cmp : string * string -> order, implicitTz : int) (opStr : string, a0 : XdmAtomic.atomic, b0 : XdmAtomic.atomic) : bool =
    let
      val isEqNe = (opStr = "eq" orelse opStr = "ne")
      (* XPath 3.1: untypedAtomic is cast to xs:string in value comparison *)
      val a = if #builtin a0 = XdmAtomic.UntypedAtomic then mkString (XdmAtomic.canonicalString a0) else a0
      val b = if #builtin b0 = XdmAtomic.UntypedAtomic then mkString (XdmAtomic.canonicalString b0) else b0
    in
      if isNumericAtomic a andalso isNumericAtomic b then
        evalOrderOp (opStr, compareNumericsXPath (a, b))
      else
        case (#value a, #value b) of
          (XdmAtomic.AString s1, XdmAtomic.AString s2) => evalOrderOp (opStr, SOME (cmp (s1, s2)))
        | (XdmAtomic.AString s1, XdmAtomic.AAnyURI s2) => evalOrderOp (opStr, SOME (cmp (s1, s2)))
        | (XdmAtomic.AAnyURI s1, XdmAtomic.AString s2) => evalOrderOp (opStr, SOME (cmp (s1, s2)))
        | (XdmAtomic.AAnyURI s1, XdmAtomic.AAnyURI s2) => evalOrderOp (opStr, SOME (cmp (s1, s2)))
        | (XdmAtomic.ABool b1, XdmAtomic.ABool b2) =>
            let val ord = if b1 = b2 then EQUAL else if not b1 then LESS else GREATER
            in evalOrderOp (opStr, SOME ord) end
        | (XdmAtomic.ADateTime d1, XdmAtomic.ADateTime d2) =>
            evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
        | (XdmAtomic.ADate d1, XdmAtomic.ADate d2) =>
            evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
        | (XdmAtomic.ATime t1, XdmAtomic.ATime t2) =>
            evalOrderOp (opStr, XdmAtomic.compareDates (t1, t2, SOME implicitTz))
        | (XdmAtomic.AGYearMonth d1, XdmAtomic.AGYearMonth d2) =>
            if isEqNe then evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
            else XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:gYearMonth", NONE)
        | (XdmAtomic.AGYear d1, XdmAtomic.AGYear d2) =>
            if isEqNe then evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
            else XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:gYear", NONE)
        | (XdmAtomic.AGMonthDay d1, XdmAtomic.AGMonthDay d2) =>
            if isEqNe then evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
            else XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:gMonthDay", NONE)
        | (XdmAtomic.AGDay d1, XdmAtomic.AGDay d2) =>
            if isEqNe then evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
            else XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:gDay", NONE)
        | (XdmAtomic.AGMonth d1, XdmAtomic.AGMonth d2) =>
            if isEqNe then evalOrderOp (opStr, XdmAtomic.compareDates (d1, d2, SOME implicitTz))
            else XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:gMonth", NONE)
        | (XdmAtomic.ADuration d1, XdmAtomic.ADuration d2) =>
            if #builtin a = XdmAtomic.YearMonthDuration andalso #builtin b = XdmAtomic.YearMonthDuration then
              evalOrderOp (opStr, SOME (IntInf.compare (#months d1, #months d2)))
            else if #builtin a = XdmAtomic.DayTimeDuration andalso #builtin b = XdmAtomic.DayTimeDuration then
              evalOrderOp (opStr, SOME (XdmDecimal.compare (#seconds d1, #seconds d2)))
            else if isEqNe then
              let val eq = (#months d1 = #months d2) andalso (XdmDecimal.compare (#seconds d1, #seconds d2) = EQUAL)
              in if opStr = "eq" then eq else not eq end
            else
              XPathAst.fail ("XPTY0004", "Ordered comparison not supported on general xs:duration", NONE)
        | (XdmAtomic.AHexBinary v1, XdmAtomic.AHexBinary v2) =>
            evalOrderOp (opStr, SOME (compareBytes (v1, v2)))
        | (XdmAtomic.ABase64Binary v1, XdmAtomic.ABase64Binary v2) =>
            evalOrderOp (opStr, SOME (compareBytes (v1, v2)))
        | (XdmAtomic.AQName q1, XdmAtomic.AQName q2) =>
            if isEqNe then
              let val eq = XmlName.equalExpanded (q1, q2)
              in if opStr = "eq" then eq else not eq end
            else
              XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:QName", NONE)
        | (XdmAtomic.ANotation q1, XdmAtomic.ANotation q2) =>
            if isEqNe then
              let val eq = XmlName.equalExpanded (q1, q2)
              in if opStr = "eq" then eq else not eq end
            else
              XPathAst.fail ("XPTY0004", "Ordered comparison not supported on xs:NOTATION", NONE)
        | _ =>
            XPathAst.fail ("XPTY0004",
              "Cannot compare xs:" ^ XdmAtomic.builtinName (#builtin a) ^
              " with xs:" ^ XdmAtomic.builtinName (#builtin b), NONE)
    end

  fun compareAtomicOrder (cmp : string * string -> order, implicitTz : int) (a0 : XdmAtomic.atomic, b0 : XdmAtomic.atomic) : order option =
    let
      val a = if #builtin a0 = XdmAtomic.UntypedAtomic then mkString (XdmAtomic.canonicalString a0) else a0
      val b = if #builtin b0 = XdmAtomic.UntypedAtomic then mkString (XdmAtomic.canonicalString b0) else b0
    in
      if isNumericAtomic a andalso isNumericAtomic b then
        compareNumericsXPath (a, b)
      else
        case (#value a, #value b) of
          (XdmAtomic.AString s1, XdmAtomic.AString s2) => SOME (cmp (s1, s2))
        | (XdmAtomic.AString s1, XdmAtomic.AAnyURI s2) => SOME (cmp (s1, s2))
        | (XdmAtomic.AAnyURI s1, XdmAtomic.AString s2) => SOME (cmp (s1, s2))
        | (XdmAtomic.AAnyURI s1, XdmAtomic.AAnyURI s2) => SOME (cmp (s1, s2))
        | (XdmAtomic.ABool b1, XdmAtomic.ABool b2) =>
            SOME (if b1 = b2 then EQUAL else if not b1 then LESS else GREATER)
        | (XdmAtomic.ADateTime d1, XdmAtomic.ADateTime d2) =>
            XdmAtomic.compareDates (d1, d2, SOME implicitTz)
        | (XdmAtomic.ADate d1, XdmAtomic.ADate d2) =>
            XdmAtomic.compareDates (d1, d2, SOME implicitTz)
        | (XdmAtomic.ATime t1, XdmAtomic.ATime t2) =>
            XdmAtomic.compareDates (t1, t2, SOME implicitTz)
        | (XdmAtomic.ADuration d1, XdmAtomic.ADuration d2) =>
            if #builtin a = XdmAtomic.YearMonthDuration andalso #builtin b = XdmAtomic.YearMonthDuration then
              SOME (IntInf.compare (#months d1, #months d2))
            else if #builtin a = XdmAtomic.DayTimeDuration andalso #builtin b = XdmAtomic.DayTimeDuration then
              SOME (XdmDecimal.compare (#seconds d1, #seconds d2))
            else
              XPathAst.fail ("XPTY0004", "Ordered comparison not supported on general xs:duration", NONE)
        | (XdmAtomic.AHexBinary v1, XdmAtomic.AHexBinary v2) =>
            SOME (compareBytes (v1, v2))
        | (XdmAtomic.ABase64Binary v1, XdmAtomic.ABase64Binary v2) =>
            SOME (compareBytes (v1, v2))
        | _ =>
            XPathAst.fail ("XPTY0004",
              "Ordered comparison not supported between xs:" ^ XdmAtomic.builtinName (#builtin a) ^
              " and xs:" ^ XdmAtomic.builtinName (#builtin b), NONE)
    end

  fun valueCompare (cmp : string * string -> order) (opStr : string, a : XdmAtomic.atomic, b : XdmAtomic.atomic) : bool =
    valueCompareAtom (cmp, 0) (opStr, a, b)

  fun genOpToValOp opStr =
    case opStr of
      "=" => "eq"
    | "!=" => "ne"
    | "<" => "lt"
    | "<=" => "le"
    | ">" => "gt"
    | ">=" => "ge"
    | _ => XPathAst.fail ("XPST0003", "Unknown general comparison operator '" ^ opStr ^ "'", NONE)

  fun castUntypedForGeneral (u : XdmAtomic.atomic, other : XdmAtomic.atomic) : XdmAtomic.atomic =
    if #builtin other = XdmAtomic.UntypedAtomic then
      mkString (XdmAtomic.canonicalString u)
    else if isNumericAtomic other then
      (XdmAtomic.castBuiltin (u, XdmAtomic.Double)
       handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))
    else if #builtin other = XdmAtomic.AnyURI then
      mkString (XdmAtomic.canonicalString u)
    else
      (XdmAtomic.castBuiltin (u, #builtin other)
       handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE))

  fun generalCompareWithTick (cmp : string * string -> order, implicitTz : int, tick : unit -> unit) (opStr : string, s1 : Xdm.seq, s2 : Xdm.seq) : bool =
    let
      val vop = genOpToValOp opStr
      val a1 = atomize s1
      val a2 = atomize s2
      fun cmpPair (x, y) =
        let
          val () = tick ()
          val (x', y') =
            case (#builtin x = XdmAtomic.UntypedAtomic, #builtin y = XdmAtomic.UntypedAtomic) of
              (true, true) => (mkString (XdmAtomic.canonicalString x), mkString (XdmAtomic.canonicalString y))
            | (true, false) => (castUntypedForGeneral (x, y), y)
            | (false, true) => (x, castUntypedForGeneral (y, x))
            | (false, false) => (x, y)
        in
          valueCompareAtom (cmp, implicitTz) (vop, x', y')
        end
    in
      List.exists (fn x => List.exists (fn y => cmpPair (x, y)) a2) a1
    end

  fun generalCompareWith (cmp : string * string -> order, implicitTz : int) (opStr : string, s1 : Xdm.seq, s2 : Xdm.seq) : bool =
    generalCompareWithTick (cmp, implicitTz, fn () => ()) (opStr, s1, s2)

  fun generalCompare (cmp : string * string -> order) (opStr : string, s1 : Xdm.seq, s2 : Xdm.seq) : bool =
    generalCompareWith (cmp, 0) (opStr, s1, s2)

  (* ---- Deep Equal (F&O 3.1 section 15.3.1) ---- *)

  fun isNanAtomic (a : XdmAtomic.atomic) : bool =
    case #value a of
      XdmAtomic.AFloat f => Real32.isNan f
    | XdmAtomic.ADouble r => Real.isNan r
    | _ => false

  fun deepEqualWith (cmp : string * string -> order, implicitTz : int) (s1 : Xdm.seq, s2 : Xdm.seq) : bool =
    let
      val l1 = Xdm.toList s1
      val l2 = Xdm.toList s2

      fun eqAtom (a, b) =
        if isNanAtomic a andalso isNanAtomic b then true
        else
          (valueCompareAtom (cmp, implicitTz) ("eq", a, b))
          handle XPathAst.XPathError _ => false

      fun eqAtomLists ([], []) = true
        | eqAtomLists (x :: xs, y :: ys) = eqAtom (x, y) andalso eqAtomLists (xs, ys)
        | eqAtomLists _ = false

      fun optQNameEq (NONE, NONE) = true
        | optQNameEq (SOME a, SOME b) = XmlName.equalExpanded (a, b)
        | optQNameEq _ = false

      fun significantChildren n =
        List.filter (fn c =>
          case Xdm.nodeKind c of
            Xdm.CommentNode => false
          | Xdm.PINode => false
          | _ => true) (Xdm.children n)

      fun eqAttrs (attrs1, attrs2) =
        List.length attrs1 = List.length attrs2 andalso
        List.all (fn a1 =>
          case List.find (fn a2 => optQNameEq (Xdm.nodeName a1, Xdm.nodeName a2)) attrs2 of
            NONE => false
          | SOME a2 => eqAtomLists (Xdm.typedValue a1, Xdm.typedValue a2)) attrs1

      fun hasSimpleAtomicType (n : Xdm.node) : bool =
        let val tn = Xdm.typeName n
        in
          #uri tn = SOME XPathAst.xsNs andalso
          isSome (XdmAtomic.builtinFromName (#localName tn))
        end

      fun eqNode (n1, n2) =
        if Xdm.nodeKind n1 <> Xdm.nodeKind n2 then false
        else
          case Xdm.nodeKind n1 of
            Xdm.DocumentNode =>
              eqNodeLists (significantChildren n1, significantChildren n2)
          | Xdm.ElementNode =>
              optQNameEq (Xdm.nodeName n1, Xdm.nodeName n2) andalso
              Xdm.isNilled n1 = Xdm.isNilled n2 andalso
              eqAttrs (Xdm.attributes n1, Xdm.attributes n2) andalso
              (if Xdm.isNilled n1 then true
               else if hasSimpleAtomicType n1 andalso hasSimpleAtomicType n2 then
                 eqAtomLists (Xdm.typedValue n1, Xdm.typedValue n2)
               else
                 eqNodeLists (significantChildren n1, significantChildren n2))
          | Xdm.AttributeNode =>
              optQNameEq (Xdm.nodeName n1, Xdm.nodeName n2) andalso
              eqAtomLists (Xdm.typedValue n1, Xdm.typedValue n2)
          | Xdm.NamespaceNode =>
              Xdm.nsPrefix n1 = Xdm.nsPrefix n2 andalso
              Xdm.nsUri n1 = Xdm.nsUri n2
          | Xdm.TextNode => cmp (Xdm.stringValue n1, Xdm.stringValue n2) = EQUAL
          | Xdm.CommentNode => cmp (Xdm.stringValue n1, Xdm.stringValue n2) = EQUAL
          | Xdm.PINode =>
              Xdm.piTarget n1 = Xdm.piTarget n2 andalso
              cmp (Xdm.stringValue n1, Xdm.stringValue n2) = EQUAL

      and eqNodeLists ([], []) = true
        | eqNodeLists (x :: xs, y :: ys) = eqNode (x, y) andalso eqNodeLists (xs, ys)
        | eqNodeLists _ = false

      and eqItem (i1, i2) =
        case (i1, i2) of
          (Xdm.Atomic a, Xdm.Atomic b) => eqAtom (a, b)
        | (Xdm.Node a, Xdm.Node b) => eqNode (a, b)
        | (Xdm.Map m1, Xdm.Map m2) =>
            Xdm.mapSize m1 = Xdm.mapSize m2 andalso
            List.all (fn (k, v1) =>
              case Xdm.mapGet (m2, k) of
                NONE => false
              | SOME v2 => deepEqualWith (cmp, implicitTz) (v1, v2)) (Xdm.mapEntries m1)
        | (Xdm.Array a1, Xdm.Array a2) =>
            Xdm.arraySize a1 = Xdm.arraySize a2 andalso
            ListPair.all (fn (v1, v2) => deepEqualWith (cmp, implicitTz) (v1, v2))
              (Xdm.arrayToList a1, Xdm.arrayToList a2)
        | (Xdm.Func _, _) =>
            XPathAst.fail ("FOTY0015", "An item in the input to fn:deep-equal() is a function item", NONE)
        | (_, Xdm.Func _) =>
            XPathAst.fail ("FOTY0015", "An item in the input to fn:deep-equal() is a function item", NONE)
        | _ => false
    in
      List.length l1 = List.length l2 andalso ListPair.all eqItem (l1, l2)
    end

  fun deepEqual (cmp : string * string -> order) (s1 : Xdm.seq, s2 : Xdm.seq) : bool =
    deepEqualWith (cmp, 0) (s1, s2)

  (* ---- Arithmetic ---- *)

  fun realToIntInfTrunc (r : real) : IntInf.int =
    if Real.isNan r orelse not (Real.isFinite r) then
      XPathAst.fail ("FOAR0002", "Floating-point idiv operand is NaN or infinite", NONE)
    else
      Real.toLargeInt IEEEReal.TO_ZERO r

  fun floatMod (a : real, b : real) : real =
    Real.rem (a, b)

  fun evalNumericArith (opKind : XPathAst.arith_op, a : XdmAtomic.atomic, b : XdmAtomic.atomic) : XdmAtomic.atomic =
    case (#value a, #value b) of
      (XdmAtomic.AInteger i1, XdmAtomic.AInteger i2) =>
        (case opKind of
           XPathAst.OpAdd => mkInt (IntInf.+ (i1, i2))
         | XPathAst.OpSub => mkInt (IntInf.- (i1, i2))
         | XPathAst.OpMul => mkInt (IntInf.* (i1, i2))
         | XPathAst.OpDiv =>
             if i2 = IntInf.fromInt 0 then XPathAst.fail ("FOAR0001", "Division by zero", NONE)
             else mkDec (XdmDecimal.divWithPrecision 18 (XdmDecimal.fromIntInf i1, XdmDecimal.fromIntInf i2))
         | XPathAst.OpIdiv =>
             if i2 = IntInf.fromInt 0 then XPathAst.fail ("FOAR0001", "Integer division by zero", NONE)
             else mkInt (IntInf.quot (i1, i2))
         | XPathAst.OpMod =>
             if i2 = IntInf.fromInt 0 then XPathAst.fail ("FOAR0001", "Modulo by zero", NONE)
             else mkInt (IntInf.rem (i1, i2)))
    | (XdmAtomic.ADouble _, _) =>
        let val x = atomicToDouble a
            val y = atomicToDouble b
        in
          case opKind of
            XPathAst.OpAdd => mkDouble (x + y)
          | XPathAst.OpSub => mkDouble (x - y)
          | XPathAst.OpMul => mkDouble (x * y)
          | XPathAst.OpDiv => mkDouble (x / y)
          | XPathAst.OpIdiv =>
              if Real.== (y, 0.0) then XPathAst.fail ("FOAR0001", "Integer division by zero", NONE)
              else mkInt (realToIntInfTrunc (x / y))
          | XPathAst.OpMod => mkDouble (floatMod (x, y))
        end
    | (_, XdmAtomic.ADouble _) =>
        let val x = atomicToDouble a
            val y = atomicToDouble b
        in
          case opKind of
            XPathAst.OpAdd => mkDouble (x + y)
          | XPathAst.OpSub => mkDouble (x - y)
          | XPathAst.OpMul => mkDouble (x * y)
          | XPathAst.OpDiv => mkDouble (x / y)
          | XPathAst.OpIdiv =>
              if Real.== (y, 0.0) then XPathAst.fail ("FOAR0001", "Integer division by zero", NONE)
              else mkInt (realToIntInfTrunc (x / y))
          | XPathAst.OpMod => mkDouble (floatMod (x, y))
        end
    | (XdmAtomic.AFloat _, _) =>
        let val x = atomicToFloat a
            val y = atomicToFloat b
        in
          case opKind of
            XPathAst.OpAdd => mkFloat (Real32.+ (x, y))
          | XPathAst.OpSub => mkFloat (Real32.- (x, y))
          | XPathAst.OpMul => mkFloat (Real32.* (x, y))
          | XPathAst.OpDiv => mkFloat (Real32./ (x, y))
          | XPathAst.OpIdiv =>
              if Real.== (Real32.toLarge y, 0.0) then XPathAst.fail ("FOAR0001", "Integer division by zero", NONE)
              else mkInt (realToIntInfTrunc (Real32.toLarge x / Real32.toLarge y))
          | XPathAst.OpMod =>
              mkFloat (Real32.fromLarge IEEEReal.TO_NEAREST (floatMod (Real32.toLarge x, Real32.toLarge y)))
        end
    | (_, XdmAtomic.AFloat _) =>
        let val x = atomicToFloat a
            val y = atomicToFloat b
        in
          case opKind of
            XPathAst.OpAdd => mkFloat (Real32.+ (x, y))
          | XPathAst.OpSub => mkFloat (Real32.- (x, y))
          | XPathAst.OpMul => mkFloat (Real32.* (x, y))
          | XPathAst.OpDiv => mkFloat (Real32./ (x, y))
          | XPathAst.OpIdiv =>
              if Real.== (Real32.toLarge y, 0.0) then XPathAst.fail ("FOAR0001", "Integer division by zero", NONE)
              else mkInt (realToIntInfTrunc (Real32.toLarge x / Real32.toLarge y))
          | XPathAst.OpMod =>
              mkFloat (Real32.fromLarge IEEEReal.TO_NEAREST (floatMod (Real32.toLarge x, Real32.toLarge y)))
        end
    | _ =>
        let val x = atomicToDecimal a
            val y = atomicToDecimal b
        in
          (case opKind of
             XPathAst.OpAdd => mkDec (XdmDecimal.add (x, y))
           | XPathAst.OpSub => mkDec (XdmDecimal.sub (x, y))
           | XPathAst.OpMul => mkDec (XdmDecimal.mul (x, y))
           | XPathAst.OpDiv => mkDec (XdmDecimal.divWithPrecision 18 (x, y))
           | XPathAst.OpIdiv => mkInt (XdmDecimal.idiv (x, y))
           | XPathAst.OpMod => mkDec (XdmDecimal.rem (x, y)))
          handle XdmDecimal.DivideByZero => XPathAst.fail ("FOAR0001", "Decimal division by zero", NONE)
               | XdmDecimal.DecimalOverflow => XPathAst.fail ("FOAR0002", "Decimal arithmetic overflow", NONE)
        end

  fun evalArith (implicitTz : int, opKind : XPathAst.arith_op, s1 : Xdm.seq, s2 : Xdm.seq) : Xdm.seq =
    let
      val a1 = atomize s1
      val a2 = atomize s2
    in
      case (a1, a2) of
        ([], _) => Xdm.empty
      | (_, []) => Xdm.empty
      | ([x0], [y0]) =>
          let
            val x = if #builtin x0 = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble x0) else x0
            val y = if #builtin y0 = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble y0) else y0
            fun wrapCast f =
              f () handle XdmAtomic.CastError {code, message} => XPathAst.fail (code, message, NONE)
          in
            if isNumericAtomic x andalso isNumericAtomic y then
              seqAtomic (evalNumericArith (opKind, x, y))
            else
              wrapCast (fn () =>
                case (opKind, #value x, #value y) of
                  (XPathAst.OpSub, XdmAtomic.ADateTime d1, XdmAtomic.ADateTime d2) =>
                    seqAtomic {builtin = XdmAtomic.DayTimeDuration, typeName = NONE,
                               value = XdmAtomic.ADuration (XdmAtomic.subDateTimes (d1, d2, SOME implicitTz))}
                | (XPathAst.OpSub, XdmAtomic.ADate d1, XdmAtomic.ADate d2) =>
                    seqAtomic {builtin = XdmAtomic.DayTimeDuration, typeName = NONE,
                               value = XdmAtomic.ADuration (XdmAtomic.subDateTimes (d1, d2, SOME implicitTz))}
                | (XPathAst.OpSub, XdmAtomic.ATime t1, XdmAtomic.ATime t2) =>
                    seqAtomic {builtin = XdmAtomic.DayTimeDuration, typeName = NONE,
                               value = XdmAtomic.ADuration (XdmAtomic.subDateTimes (t1, t2, SOME implicitTz))}
                | (XPathAst.OpAdd, XdmAtomic.ADateTime dt, XdmAtomic.ADuration dur) =>
                    if #builtin y = XdmAtomic.YearMonthDuration orelse #builtin y = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.DateTime, typeName = NONE,
                                 value = XdmAtomic.ADateTime (XdmAtomic.addDurationToDateTime (dt, dur))}
                    else XPathAst.fail ("XPTY0004", "Can only add xs:yearMonthDuration or xs:dayTimeDuration to xs:dateTime", NONE)
                | (XPathAst.OpAdd, XdmAtomic.ADuration dur, XdmAtomic.ADateTime dt) =>
                    if #builtin x = XdmAtomic.YearMonthDuration orelse #builtin x = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.DateTime, typeName = NONE,
                                 value = XdmAtomic.ADateTime (XdmAtomic.addDurationToDateTime (dt, dur))}
                    else XPathAst.fail ("XPTY0004", "Can only add xs:yearMonthDuration or xs:dayTimeDuration to xs:dateTime", NONE)
                | (XPathAst.OpSub, XdmAtomic.ADateTime dt, XdmAtomic.ADuration dur) =>
                    if #builtin y = XdmAtomic.YearMonthDuration orelse #builtin y = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.DateTime, typeName = NONE,
                                 value = XdmAtomic.ADateTime (XdmAtomic.addDurationToDateTime (dt, XdmAtomic.negDuration dur))}
                    else XPathAst.fail ("XPTY0004", "Can only subtract xs:yearMonthDuration or xs:dayTimeDuration from xs:dateTime", NONE)
                | (XPathAst.OpAdd, XdmAtomic.ADate dt, XdmAtomic.ADuration dur) =>
                    if #builtin y = XdmAtomic.YearMonthDuration orelse #builtin y = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.Date, typeName = NONE,
                                 value = XdmAtomic.ADate (XdmAtomic.addDurationToDateTime (dt, dur))}
                    else XPathAst.fail ("XPTY0004", "Can only add xs:yearMonthDuration or xs:dayTimeDuration to xs:date", NONE)
                | (XPathAst.OpAdd, XdmAtomic.ADuration dur, XdmAtomic.ADate dt) =>
                    if #builtin x = XdmAtomic.YearMonthDuration orelse #builtin x = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.Date, typeName = NONE,
                                 value = XdmAtomic.ADate (XdmAtomic.addDurationToDateTime (dt, dur))}
                    else XPathAst.fail ("XPTY0004", "Can only add xs:yearMonthDuration or xs:dayTimeDuration to xs:date", NONE)
                | (XPathAst.OpSub, XdmAtomic.ADate dt, XdmAtomic.ADuration dur) =>
                    if #builtin y = XdmAtomic.YearMonthDuration orelse #builtin y = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.Date, typeName = NONE,
                                 value = XdmAtomic.ADate (XdmAtomic.addDurationToDateTime (dt, XdmAtomic.negDuration dur))}
                    else XPathAst.fail ("XPTY0004", "Can only subtract xs:yearMonthDuration or xs:dayTimeDuration from xs:date", NONE)
                | (XPathAst.OpAdd, XdmAtomic.ATime dt, XdmAtomic.ADuration dur) =>
                    if #builtin y = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.Time, typeName = NONE,
                                 value = XdmAtomic.ATime (XdmAtomic.addDurationToDateTime (dt, dur))}
                    else XPathAst.fail ("XPTY0004", "Can only add xs:dayTimeDuration to xs:time", NONE)
                | (XPathAst.OpAdd, XdmAtomic.ADuration dur, XdmAtomic.ATime dt) =>
                    if #builtin x = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.Time, typeName = NONE,
                                 value = XdmAtomic.ATime (XdmAtomic.addDurationToDateTime (dt, dur))}
                    else XPathAst.fail ("XPTY0004", "Can only add xs:dayTimeDuration to xs:time", NONE)
                | (XPathAst.OpSub, XdmAtomic.ATime dt, XdmAtomic.ADuration dur) =>
                    if #builtin y = XdmAtomic.DayTimeDuration then
                      seqAtomic {builtin = XdmAtomic.Time, typeName = NONE,
                                 value = XdmAtomic.ATime (XdmAtomic.addDurationToDateTime (dt, XdmAtomic.negDuration dur))}
                    else XPathAst.fail ("XPTY0004", "Can only subtract xs:dayTimeDuration from xs:time", NONE)
                | (XPathAst.OpAdd, XdmAtomic.ADuration d1, XdmAtomic.ADuration d2) =>
                    if #builtin x = #builtin y andalso
                       (#builtin x = XdmAtomic.YearMonthDuration orelse #builtin x = XdmAtomic.DayTimeDuration) then
                      seqAtomic {builtin = #builtin x, typeName = NONE,
                                 value = XdmAtomic.ADuration (XdmAtomic.addDurations (d1, d2))}
                    else XPathAst.fail ("XPTY0004", "Duration addition requires matching duration subtypes", NONE)
                | (XPathAst.OpSub, XdmAtomic.ADuration d1, XdmAtomic.ADuration d2) =>
                    if #builtin x = #builtin y andalso
                       (#builtin x = XdmAtomic.YearMonthDuration orelse #builtin x = XdmAtomic.DayTimeDuration) then
                      seqAtomic {builtin = #builtin x, typeName = NONE,
                                 value = XdmAtomic.ADuration (XdmAtomic.subDurations (d1, d2))}
                    else XPathAst.fail ("XPTY0004", "Duration subtraction requires matching duration subtypes", NONE)
                | (XPathAst.OpMul, XdmAtomic.ADuration dur, _) =>
                    if isNumericAtomic y andalso
                       (#builtin x = XdmAtomic.YearMonthDuration orelse #builtin x = XdmAtomic.DayTimeDuration) then
                      seqAtomic {builtin = #builtin x, typeName = NONE,
                                 value = XdmAtomic.ADuration (XdmAtomic.mulDuration (dur, atomicToDouble y))}
                    else XPathAst.fail ("XPTY0004", "Invalid duration multiplication", NONE)
                | (XPathAst.OpMul, _, XdmAtomic.ADuration dur) =>
                    if isNumericAtomic x andalso
                       (#builtin y = XdmAtomic.YearMonthDuration orelse #builtin y = XdmAtomic.DayTimeDuration) then
                      seqAtomic {builtin = #builtin y, typeName = NONE,
                                 value = XdmAtomic.ADuration (XdmAtomic.mulDuration (dur, atomicToDouble x))}
                    else XPathAst.fail ("XPTY0004", "Invalid duration multiplication", NONE)
                | (XPathAst.OpDiv, XdmAtomic.ADuration d1, XdmAtomic.ADuration d2) =>
                    if #builtin x = XdmAtomic.YearMonthDuration andalso #builtin y = XdmAtomic.YearMonthDuration then
                      if #months d2 = IntInf.fromInt 0 then XPathAst.fail ("FOAR0001", "Division by zero duration", NONE)
                      else seqAtomic (mkDec (XdmDecimal.divWithPrecision 18 (XdmDecimal.fromIntInf (#months d1), XdmDecimal.fromIntInf (#months d2))))
                    else if #builtin x = XdmAtomic.DayTimeDuration andalso #builtin y = XdmAtomic.DayTimeDuration then
                      if XdmDecimal.compare (#seconds d2, XdmDecimal.zero) = EQUAL then
                        XPathAst.fail ("FOAR0001", "Division by zero duration", NONE)
                      else seqAtomic (mkDec (XdmDecimal.divWithPrecision 18 (#seconds d1, #seconds d2)))
                    else XPathAst.fail ("XPTY0004", "Invalid duration division", NONE)
                | (XPathAst.OpDiv, XdmAtomic.ADuration dur, _) =>
                    if isNumericAtomic y andalso
                       (#builtin x = XdmAtomic.YearMonthDuration orelse #builtin x = XdmAtomic.DayTimeDuration) then
                      seqAtomic {builtin = #builtin x, typeName = NONE,
                                 value = XdmAtomic.ADuration (XdmAtomic.divDuration (dur, atomicToDouble y))}
                    else XPathAst.fail ("XPTY0004", "Invalid duration division", NONE)
                | _ =>
                    XPathAst.fail ("XPTY0004",
                      "Unsupported arithmetic operand types xs:" ^ XdmAtomic.builtinName (#builtin x) ^
                      " and xs:" ^ XdmAtomic.builtinName (#builtin y), NONE))
          end
      | _ => XPathAst.fail ("XPTY0004", "Arithmetic operands must be singletons", NONE)
    end

  fun evalUnary (isPlus : bool, s : Xdm.seq) : Xdm.seq =
    case atomize s of
      [] => Xdm.empty
    | [x0] =>
        let
          val x = if #builtin x0 = XdmAtomic.UntypedAtomic then mkDouble (atomicToDouble x0) else x0
        in
          if not (isNumericAtomic x) then
            XPathAst.fail ("XPTY0004", "Unary +/- requires numeric operand", NONE)
          else if isPlus then
            (case #value x of
               XdmAtomic.AInteger i => seqAtomic (mkInt i)
             | XdmAtomic.ADecimal d => seqAtomic (mkDec d)
             | XdmAtomic.AFloat f => seqAtomic (mkFloat f)
             | XdmAtomic.ADouble r => seqAtomic (mkDouble r)
             | _ => seqAtomic x)
          else
            (case #value x of
               XdmAtomic.AInteger i => seqAtomic (mkInt (IntInf.~ i))
             | XdmAtomic.ADecimal d => seqAtomic (mkDec (XdmDecimal.neg d))
             | XdmAtomic.AFloat f => seqAtomic (mkFloat (Real32.~ f))
             | XdmAtomic.ADouble r => seqAtomic (mkDouble (Real.~ r))
             | _ => seqAtomic x)
        end
    | _ => XPathAst.fail ("XPTY0004", "Unary +/- operand must be singleton", NONE)

  (* ---- Node set combinations: union, intersect, except ---- *)

  fun extractNodes (s : Xdm.seq) : Xdm.node list =
    List.map (fn item =>
      case item of
        Xdm.Node n => n
      | _ => XPathAst.fail ("XPTY0004", "Expected node sequence for union/intersect/except", NONE))
      (Xdm.toList s)

  fun combineNodes (opKind : XPathAst.comb_op, s1 : Xdm.seq, s2 : Xdm.seq) : Xdm.seq =
    let
      val n1 = sortDocumentOrder (extractNodes s1)
      val n2 = sortDocumentOrder (extractNodes s2)
      fun doUnion (xs, [], acc) = List.revAppend (acc, xs)
        | doUnion ([], ys, acc) = List.revAppend (acc, ys)
        | doUnion (x :: xs, y :: ys, acc) =
            (case Xdm.compareOrder (x, y) of
               LESS => doUnion (xs, y :: ys, x :: acc)
             | GREATER => doUnion (x :: xs, ys, y :: acc)
             | EQUAL => doUnion (xs, ys, x :: acc))
      fun doIntersect ([], _, acc) = List.rev acc
        | doIntersect (_, [], acc) = List.rev acc
        | doIntersect (x :: xs, y :: ys, acc) =
            (case Xdm.compareOrder (x, y) of
               LESS => doIntersect (xs, y :: ys, acc)
             | GREATER => doIntersect (x :: xs, ys, acc)
             | EQUAL => doIntersect (xs, ys, x :: acc))
      fun doExcept (xs, [], acc) = List.revAppend (acc, xs)
        | doExcept ([], _, acc) = List.rev acc
        | doExcept (x :: xs, y :: ys, acc) =
            (case Xdm.compareOrder (x, y) of
               LESS => doExcept (xs, y :: ys, x :: acc)
             | GREATER => doExcept (x :: xs, ys, acc)
             | EQUAL => doExcept (xs, ys, acc))
      val res =
        case opKind of
          XPathAst.CombUnion => doUnion (n1, n2, [])
        | XPathAst.CombIntersect => doIntersect (n1, n2, [])
        | XPathAst.CombExcept => doExcept (n1, n2, [])
    in
      Xdm.fromList (List.map Xdm.Node res)
    end

  (* ---- Attribute Value Template (AVT) / Text Value Template (TVT) parser ---- *)

  fun parseValueTemplate (src : string) : XPathAst.template_part list =
    let
      val n = size src

      fun scanExpr (startIdx : int) : string * int =
        let
          fun loop (i : int, braceDepth : int) =
            if i >= n then
              XPathAst.fail ("XPST0003", "Unclosed '{' in value template", NONE)
            else
              let val c = String.sub (src, i)
              in
                if c = #"'" orelse c = #"\"" then
                  let
                    val q = c
                    fun skipStr j =
                      if j >= n then
                        XPathAst.fail ("XPST0003", "Unterminated string literal in value template", NONE)
                      else if String.sub (src, j) = q then
                        if j + 1 < n andalso String.sub (src, j + 1) = q then skipStr (j + 2)
                        else j + 1
                      else skipStr (j + 1)
                  in
                    loop (skipStr (i + 1), braceDepth)
                  end
                else if c = #"(" andalso i + 1 < n andalso String.sub (src, i + 1) = #":" then
                  let
                    fun skipComment (j, depth) =
                      if j >= n then
                        XPathAst.fail ("XPST0003", "Unterminated XPath comment in value template", NONE)
                      else if String.sub (src, j) = #"(" andalso j + 1 < n andalso String.sub (src, j + 1) = #":" then
                        skipComment (j + 2, depth + 1)
                      else if String.sub (src, j) = #":" andalso j + 1 < n andalso String.sub (src, j + 1) = #")" then
                        if depth = 1 then j + 2 else skipComment (j + 2, depth - 1)
                      else skipComment (j + 1, depth)
                  in
                    loop (skipComment (i + 2, 1), braceDepth)
                  end
                else if c = #"{" then
                  loop (i + 1, braceDepth + 1)
                else if c = #"}" then
                  if braceDepth = 0 then
                    (String.substring (src, startIdx, i - startIdx), i + 1)
                  else
                    loop (i + 1, braceDepth - 1)
                else
                  loop (i + 1, braceDepth)
              end
        in
          loop (startIdx, 0)
        end

      fun flushLit (litChars : char list, acc : XPathAst.template_part list) : XPathAst.template_part list =
        case litChars of
          [] => acc
        | _ => XPathAst.TemplateLit (String.implode (List.rev litChars)) :: acc

      fun loop (i : int, litChars : char list, acc : XPathAst.template_part list) : XPathAst.template_part list =
        if i >= n then
          List.rev (flushLit (litChars, acc))
        else
          let val c = String.sub (src, i)
          in
            if c = #"{" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"{" then
                loop (i + 2, #"{" :: litChars, acc)
              else
                let
                  val acc1 = flushLit (litChars, acc)
                  val (exprSrc, nextI) = scanExpr (i + 1)
                in
                  loop (nextI, [], XPathAst.TemplateExpr exprSrc :: acc1)
                end
            else if c = #"}" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"}" then
                loop (i + 2, #"}" :: litChars, acc)
              else
                XPathAst.fail ("XPST0003", "Unmatched '}' in value template", NONE)
            else
              loop (i + 1, c :: litChars, acc)
          end
    in
      loop (0, [], [])
    end
end
