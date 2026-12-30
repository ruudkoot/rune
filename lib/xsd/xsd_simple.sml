(* XML Schema 1.1 Part 2 user-defined simple type validation, all twelve
   constraining facets, XSD 1.1 explicitTimezone, <xs:assertion> via XPath,
   and XSD value-space equality and partial ordering. *)
structure XsdSimple =
struct
  structure M = XsdModel
  structure A = XdmAtomic

  fun mkErr (code : string, msg : string, sp : XmlPos.span option, path : string) : M.validation_error =
    {code = code, message = msg, span = sp, path = path}

  (* ---- Whitespace normalization ---- *)

  fun applyWs (mode : M.ws_mode, s : string) : string =
    case mode of
      M.WsPreserve => s
    | M.WsReplace => M.wsReplace s
    | M.WsCollapse => M.wsCollapse s

  fun defaultWsForBuiltin (bt : A.builtin_type) : M.ws_mode =
    case bt of
      A.String => M.WsPreserve
    | A.UntypedAtomic => M.WsPreserve
    | A.NormalizedString => M.WsReplace
    | _ => M.WsCollapse

  fun effectiveWs (st : M.simple_type_def) : M.ws_mode =
    case #whiteSpace (#facets st) of
      SOME (m, _) => m
    | NONE =>
        (case #variety st of
           M.AtomicVariety bt => defaultWsForBuiltin bt
         | M.ListVariety _ => M.WsCollapse
         | M.UnionVariety _ => M.WsPreserve
         | M.AnySimpleVariety => M.WsPreserve
         | M.ErrorVariety => M.WsCollapse)

  (* ---- XSD 1.1 value-space equality and ordering ---- *)

  val refDt1 : A.date_time = {
    year = SOME (IntInf.fromInt 1696), month = SOME 9, day = SOME 1,
    hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero, tzMinutes = SOME 0
  }
  val refDt2 : A.date_time = {
    year = SOME (IntInf.fromInt 1697), month = SOME 2, day = SOME 1,
    hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero, tzMinutes = SOME 0
  }
  val refDt3 : A.date_time = {
    year = SOME (IntInf.fromInt 1903), month = SOME 3, day = SOME 1,
    hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero, tzMinutes = SOME 0
  }
  val refDt4 : A.date_time = {
    year = SOME (IntInf.fromInt 1903), month = SOME 7, day = SOME 1,
    hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero, tzMinutes = SOME 0
  }

  (* XSD 1.1 section 3.3.6.3 partial order on xs:duration using the 4 reference
     dateTimes. *)
  fun compareDurations (a : A.duration, b : A.duration) : order option =
    (let
       fun cmpAt r =
         A.compareDates (A.addDurationToDateTime (r, a), A.addDurationToDateTime (r, b), NONE)
       val c1 = cmpAt refDt1
       val c2 = cmpAt refDt2
       val c3 = cmpAt refDt3
       val c4 = cmpAt refDt4
     in
       if c1 = c2 andalso c2 = c3 andalso c3 = c4 then c1
       else NONE
     end)
    handle A.CastError _ => NONE
         | XdmDecimal.DecimalOverflow => NONE
         | Overflow => NONE

  fun primFamily (v : A.primitive_val) : int =
    case v of
      A.AUntyped _ => 0
    | A.AString _ => 1
    | A.AAnyURI _ => 2
    | A.ABool _ => 3
    | A.ADecimal _ => 4
    | A.AInteger _ => 4
    | A.AFloat _ => 5
    | A.ADouble _ => 6
    | A.ADuration _ => 7
    | A.ADateTime _ => 8
    | A.ADate _ => 9
    | A.ATime _ => 10
    | A.AGYearMonth _ => 11
    | A.AGYear _ => 12
    | A.AGMonthDay _ => 13
    | A.AGDay _ => 14
    | A.AGMonth _ => 15
    | A.AHexBinary _ => 16
    | A.ABase64Binary _ => 17
    | A.AQName _ => 18
    | A.ANotation _ => 19

  fun sameBytes (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else loop (i + 1)
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun compareBytes (a : Word8Vector.vector, b : Word8Vector.vector) : order =
    let
      val na = Word8Vector.length a
      val nb = Word8Vector.length b
      val nMin = Int.min (na, nb)
      fun loop i =
        if i >= nMin then Int.compare (na, nb)
        else
          case Word8.compare (Word8Vector.sub (a, i), Word8Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun xsdDateEqual (a : A.date_time, b : A.date_time) : bool =
    case (#tzMinutes a, #tzMinutes b) of
      (NONE, SOME _) => false
    | (SOME _, NONE) => false
    | _ => A.compareDates (a, b, NONE) = SOME EQUAL

  fun xsdDateCompareTotal (a : A.date_time, b : A.date_time) : order =
    case (#tzMinutes a, #tzMinutes b) of
      (NONE, SOME _) => LESS
    | (SOME _, NONE) => GREATER
    | _ => (case A.compareDates (a, b, NONE) of SOME ord => ord | NONE => EQUAL)

  (* Exact XSD 1.1 value-space equality for enumerations, fixed values, and
     identity constraint fields (xs:decimal 1.0 equals xs:integer 1; NaN equals
     NaN; distinct primitive spaces never equate). *)
  fun xsdValueEqual (a : A.atomic, b : A.atomic) : bool =
    let
      val va = #value a
      val vb = #value b
      val fa = primFamily va
      val fb = primFamily vb
    in
      if fa <> fb then false
      else
        case (va, vb) of
          (A.AUntyped x, A.AUntyped y) => x = y
        | (A.AString x, A.AString y) => x = y
        | (A.AAnyURI x, A.AAnyURI y) => x = y
        | (A.ABool x, A.ABool y) => x = y
        | (A.AInteger x, A.AInteger y) => x = y
        | (A.ADecimal x, A.ADecimal y) => XdmDecimal.compare (x, y) = EQUAL
        | (A.ADecimal _, A.AInteger _) => A.compareNumericExact (a, b) = SOME EQUAL
        | (A.AInteger _, A.ADecimal _) => A.compareNumericExact (a, b) = SOME EQUAL
        | (A.AFloat x, A.AFloat y) =>
            if Real32.isNan x andalso Real32.isNan y then true
            else if Real32.isNan x orelse Real32.isNan y then false
            else A.compareNumericExact (a, b) = SOME EQUAL
        | (A.ADouble x, A.ADouble y) =>
            if Real.isNan x andalso Real.isNan y then true
            else if Real.isNan x orelse Real.isNan y then false
            else A.compareNumericExact (a, b) = SOME EQUAL
        | (A.ADuration x, A.ADuration y) =>
            #months x = #months y andalso
            XdmDecimal.compare (#seconds x, #seconds y) = EQUAL
        | (A.ADateTime x, A.ADateTime y) => xsdDateEqual (x, y)
        | (A.ADate x, A.ADate y) => xsdDateEqual (x, y)
        | (A.ATime x, A.ATime y) => xsdDateEqual (x, y)
        | (A.AGYearMonth x, A.AGYearMonth y) => xsdDateEqual (x, y)
        | (A.AGYear x, A.AGYear y) => xsdDateEqual (x, y)
        | (A.AGMonthDay x, A.AGMonthDay y) => xsdDateEqual (x, y)
        | (A.AGDay x, A.AGDay y) => xsdDateEqual (x, y)
        | (A.AGMonth x, A.AGMonth y) => xsdDateEqual (x, y)
        | (A.AHexBinary x, A.AHexBinary y) => sameBytes (x, y)
        | (A.ABase64Binary x, A.ABase64Binary y) => sameBytes (x, y)
        | (A.AQName x, A.AQName y) => M.qnameEq (x, y)
        | (A.ANotation x, A.ANotation y) => M.qnameEq (x, y)
        | _ => false
    end

  fun xsdValueListEqual (xs : A.atomic list, ys : A.atomic list) : bool =
    case (xs, ys) of
      ([], []) => true
    | (x :: xr, y :: yr) => xsdValueEqual (x, y) andalso xsdValueListEqual (xr, yr)
    | _ => false

  (* Strict total order strictly consistent with xsdValueEqual (returns EQUAL
     iff xsdValueEqual is true) for O(log N) identity-constraint sets. *)
  fun xsdValueCompareTotal (a : A.atomic, b : A.atomic) : order =
    let
      val va = #value a
      val vb = #value b
      val fa = primFamily va
      val fb = primFamily vb
    in
      if fa <> fb then Int.compare (fa, fb)
      else
        case (va, vb) of
          (A.AUntyped x, A.AUntyped y) => String.compare (x, y)
        | (A.AString x, A.AString y) => String.compare (x, y)
        | (A.AAnyURI x, A.AAnyURI y) => String.compare (x, y)
        | (A.ABool x, A.ABool y) =>
            if x = y then EQUAL else if y then LESS else GREATER
        | (A.AInteger x, A.AInteger y) => IntInf.compare (x, y)
        | (A.ADecimal x, A.ADecimal y) => XdmDecimal.compare (x, y)
        | (A.ADecimal _, A.AInteger _) =>
            (case A.compareNumericExact (a, b) of SOME ord => ord | NONE => EQUAL)
        | (A.AInteger _, A.ADecimal _) =>
            (case A.compareNumericExact (a, b) of SOME ord => ord | NONE => EQUAL)
        | (A.AFloat x, A.AFloat y) =>
            (case (Real32.isNan x, Real32.isNan y) of
               (true, true) => EQUAL
             | (true, false) => LESS
             | (false, true) => GREATER
             | (false, false) =>
                 (case A.compareNumericExact (a, b) of SOME ord => ord | NONE => EQUAL))
        | (A.ADouble x, A.ADouble y) =>
            (case (Real.isNan x, Real.isNan y) of
               (true, true) => EQUAL
             | (true, false) => LESS
             | (false, true) => GREATER
             | (false, false) =>
                 (case A.compareNumericExact (a, b) of SOME ord => ord | NONE => EQUAL))
        | (A.ADuration x, A.ADuration y) =>
            (case IntInf.compare (#months x, #months y) of
               EQUAL => XdmDecimal.compare (#seconds x, #seconds y)
             | ord => ord)
        | (A.ADateTime x, A.ADateTime y) => xsdDateCompareTotal (x, y)
        | (A.ADate x, A.ADate y) => xsdDateCompareTotal (x, y)
        | (A.ATime x, A.ATime y) => xsdDateCompareTotal (x, y)
        | (A.AGYearMonth x, A.AGYearMonth y) => xsdDateCompareTotal (x, y)
        | (A.AGYear x, A.AGYear y) => xsdDateCompareTotal (x, y)
        | (A.AGMonthDay x, A.AGMonthDay y) => xsdDateCompareTotal (x, y)
        | (A.AGDay x, A.AGDay y) => xsdDateCompareTotal (x, y)
        | (A.AGMonth x, A.AGMonth y) => xsdDateCompareTotal (x, y)
        | (A.AHexBinary x, A.AHexBinary y) => compareBytes (x, y)
        | (A.ABase64Binary x, A.ABase64Binary y) => compareBytes (x, y)
        | (A.AQName x, A.AQName y) => M.qnameCmp (x, y)
        | (A.ANotation x, A.ANotation y) => M.qnameCmp (x, y)
        | _ => EQUAL
    end

  fun xsdValueListCompareTotal (xs : A.atomic list, ys : A.atomic list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | (x :: xr, y :: yr) =>
        (case xsdValueCompareTotal (x, y) of
           EQUAL => xsdValueListCompareTotal (xr, yr)
         | ord => ord)

  fun xsdValueCompare (a : A.atomic, b : A.atomic) : order option =
    case (#value a, #value b) of
      (A.ADecimal _, A.ADecimal _) => A.compareNumericExact (a, b)
    | (A.ADecimal _, A.AInteger _) => A.compareNumericExact (a, b)
    | (A.AInteger _, A.ADecimal _) => A.compareNumericExact (a, b)
    | (A.AInteger _, A.AInteger _) => A.compareNumericExact (a, b)
    | (A.AFloat _, A.AFloat _) => A.compareNumericExact (a, b)
    | (A.ADouble _, A.ADouble _) => A.compareNumericExact (a, b)
    | (A.ADuration x, A.ADuration y) => compareDurations (x, y)
    | (A.ADateTime x, A.ADateTime y) => A.compareDates (x, y, NONE)
    | (A.ADate x, A.ADate y) => A.compareDates (x, y, NONE)
    | (A.ATime x, A.ATime y) => A.compareDates (x, y, NONE)
    | (A.AGYearMonth x, A.AGYearMonth y) => A.compareDates (x, y, NONE)
    | (A.AGYear x, A.AGYear y) => A.compareDates (x, y, NONE)
    | (A.AGMonthDay x, A.AGMonthDay y) => A.compareDates (x, y, NONE)
    | (A.AGDay x, A.AGDay y) => A.compareDates (x, y, NONE)
    | (A.AGMonth x, A.AGMonth y) => A.compareDates (x, y, NONE)
    | _ => NONE

  (* ---- Lexical parsing of built-in atomics with namespace context ---- *)

  fun resolvePrefix (nsBindings : (string * string) list, pref : string) : string option =
    if pref = "xml" then SOME M.xmlNs
    else
      case List.find (fn (p, _) => p = pref) nsBindings of
        SOME (_, u) => M.normUri (SOME u)
      | NONE => NONE

  fun resolveDefaultNs (nsBindings : (string * string) list) : string option =
    case List.find (fn (p, _) => p = "") nsBindings of
      SOME (_, u) => M.normUri (SOME u)
    | NONE => NONE

  fun resolveLexicalQName (nsBindings : (string * string) list, raw : string)
      : (XmlName.qname, string) M.result =
    let val c = M.wsCollapse raw
    in
      case XmlName.splitQName c of
        NONE => M.Err ("Invalid lexical QName: '" ^ raw ^ "'")
      | SOME (NONE, loc) =>
          M.Ok {uri = resolveDefaultNs nsBindings, localName = loc, prefix = NONE}
      | SOME (SOME pref, loc) =>
          (case resolvePrefix (nsBindings, pref) of
             SOME u => M.Ok {uri = SOME u, localName = loc, prefix = SOME pref}
           | NONE => M.Err ("Unbound namespace prefix '" ^ pref ^ "' in QName '" ^ raw ^ "'"))
    end

  fun checkXsd10YearZero (dt : A.date_time) : bool =
    case #year dt of
      SOME y => IntInf.sign y = 0
    | NONE => false

  fun parseBuiltinWithNs (schema : M.schema, bt : A.builtin_type,
                          nsBindings : (string * string) list, normLex : string)
      : (A.atomic, string) M.result =
    case bt of
      A.QName =>
        (case resolveLexicalQName (nsBindings, normLex) of
           M.Ok qn => M.Ok (A.mkAtomic (A.QName, A.AQName qn))
         | M.Err msg => M.Err msg)
    | A.Notation =>
        (case resolveLexicalQName (nsBindings, normLex) of
           M.Ok qn =>
             if M.qMember (#notations schema, qn) then
               M.Ok (A.mkAtomic (A.Notation, A.ANotation qn))
             else
               M.Err ("Undeclared xs:NOTATION value: " ^ M.formatQName qn)
         | M.Err msg => M.Err msg)
    | A.AnyAtomicType =>
        M.Err "Cannot instantiate abstract type xs:anyAtomicType"
    | _ =>
        let
          val atom = A.parseLexical (bt, normLex)
        in
          if #xsd1_0 schema then
            let
              val badZero =
                case #value atom of
                  A.ADateTime dt => checkXsd10YearZero dt
                | A.ADate dt => checkXsd10YearZero dt
                | A.AGYearMonth dt => checkXsd10YearZero dt
                | A.AGYear dt => checkXsd10YearZero dt
                | _ => false
            in
              if badZero then
                M.Err ("Year 0000 is not permitted in XSD 1.0 mode: '" ^ normLex ^ "'")
              else M.Ok atom
            end
          else M.Ok atom
        end
        handle A.CastError {message, ...} => M.Err message

  (* ---- Digit counting for totalDigits and fractionDigits ---- *)

  fun decimalDigitCounts (a : A.atomic) : (int * int) option =
    let
      fun fromCanon (s : string) : int * int =
        let
          val absS =
            if size s > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+")
            then String.extract (s, 1, NONE)
            else s
          val n = size absS
          fun findDot i =
            if i >= n then NONE
            else if String.sub (absS, i) = #"." then SOME i
            else findDot (i + 1)
        in
          case findDot 0 of
            NONE =>
              let val d = if size absS = 0 then 1 else size absS
              in (d, 0) end
          | SOME dot =>
              let
                val intPart = String.substring (absS, 0, dot)
                val fracPart = String.extract (absS, dot + 1, NONE)
                val fl = size fracPart
              in
                if intPart = "0" orelse intPart = "" then
                  if fl = 0 then (1, 0) else (fl, fl)
                else (size intPart + fl, fl)
              end
        end
    in
      case #value a of
        A.ADecimal d => SOME (fromCanon (XdmDecimal.toString d))
      | A.AInteger n => SOME (fromCanon (IntInf.toString (IntInf.abs n)))
      | _ => NONE
    end

  fun tzOfAtomic (a : A.atomic) : int option option =
    case #value a of
      A.ADateTime dt => SOME (#tzMinutes dt)
    | A.ADate dt => SOME (#tzMinutes dt)
    | A.ATime dt => SOME (#tzMinutes dt)
    | A.AGYearMonth dt => SOME (#tzMinutes dt)
    | A.AGYear dt => SOME (#tzMinutes dt)
    | A.AGMonthDay dt => SOME (#tzMinutes dt)
    | A.AGDay dt => SOME (#tzMinutes dt)
    | A.AGMonth dt => SOME (#tzMinutes dt)
    | _ => NONE

  fun lengthOfAtomic (xsd1_0 : bool, a : A.atomic, normLex : string) : int option =
    case #value a of
      A.AString s => SOME (M.utf8Length s)
    | A.AUntyped s => SOME (M.utf8Length s)
    | A.AAnyURI s => SOME (M.utf8Length s)
    | A.AHexBinary bv => SOME (Word8Vector.length bv)
    | A.ABase64Binary bv => SOME (Word8Vector.length bv)
    | A.AQName _ => if xsd1_0 then SOME (M.utf8Length normLex) else NONE
    | A.ANotation _ => if xsd1_0 then SOME (M.utf8Length normLex) else NONE
    | _ => NONE

  (* ---- Pattern checking ---- *)

  fun safeIsMatch (re : Regex.regex, s : string) : bool =
    Regex.isMatch (re, s)
    handle Regex.RegexError _ => false

  fun checkPatterns (patternGroups : (string * Regex.regex) list list, normLex : string,
                     sp : XmlPos.span option, path : string) : M.validation_error list =
    let
      fun checkGroup ([], acc) = List.rev acc
        | checkGroup (grp :: rest, acc) =
            if null grp orelse List.exists (fn (_, re) => safeIsMatch (re, normLex)) grp then
              checkGroup (rest, acc)
            else
              let
                val pats = String.concatWith "' | '" (List.map #1 grp)
                val e = mkErr ("cvc-pattern-valid",
                  "Value '" ^ normLex ^ "' does not match pattern '" ^ pats ^ "'", sp, path)
              in
                checkGroup (rest, e :: acc)
              end
    in
      checkGroup (patternGroups, [])
    end

  (* ---- Length facets checking ---- *)

  fun checkLengthFacets (facets : M.facet_set, lenOpt : int option, normLex : string,
                         sp : XmlPos.span option, path : string) : M.validation_error list =
    case lenOpt of
      NONE => []
    | SOME len =>
        let
          val errs = ref ([] : M.validation_error list)
          val () =
            case #length facets of
              SOME (req, _) =>
                if len <> req then
                  errs := mkErr ("cvc-length-valid",
                    "Length " ^ Int.toString len ^ " of '" ^ normLex ^ "' does not equal required length " ^ Int.toString req,
                    sp, path) :: !errs
                else ()
            | NONE => ()
          val () =
            case #minLength facets of
              SOME (mn, _) =>
                if len < mn then
                  errs := mkErr ("cvc-minLength-valid",
                    "Length " ^ Int.toString len ^ " of '" ^ normLex ^ "' is less than minLength " ^ Int.toString mn,
                    sp, path) :: !errs
                else ()
            | NONE => ()
          val () =
            case #maxLength facets of
              SOME (mx, _) =>
                if len > mx then
                  errs := mkErr ("cvc-maxLength-valid",
                    "Length " ^ Int.toString len ^ " of '" ^ normLex ^ "' exceeds maxLength " ^ Int.toString mx,
                    sp, path) :: !errs
                else ()
            | NONE => ()
        in
          List.rev (!errs)
        end

  (* ---- Simple type <xs:assertion> evaluation ---- *)

  val valueVarQName : XmlName.qname = {uri = NONE, localName = "value", prefix = NONE}

  fun checkSimpleAssertions (typeHook : XmlName.qname * A.atomic -> bool,
                             assertions : M.xpath_spec list,
                             atomics : A.atomic list,
                             sp : XmlPos.span option,
                             path : string) : M.validation_error list =
    if null assertions then []
    else
      let
        val seqVal = Xdm.fromList (List.map Xdm.Atomic atomics)
        val baseDc =
          XPath.withLimits M.defaultXPathLimits
            (XPath.withTypeCheckHook typeHook
              (XPath.withVariable (valueVarQName, seqVal) XPath.defaultDynamic))
        fun evalOne (spec : M.xpath_spec) : M.validation_error option =
          let
            val dc =
              case #baseUri spec of
                SOME u => XPath.withStaticBaseUri u baseDc
              | NONE => baseDc
            val ok =
              XPathEval.ebv (XPath.evaluate dc (#compiled spec))
              handle XPath.XPathError _ => false
          in
            if ok then NONE
            else
              SOME (mkErr ("cvc-assertion.3.13.4.1",
                "Simple type assertion failed: " ^ #exprText spec, sp, path))
          end
      in
        List.mapPartial evalOne assertions
      end

  (* ---- Tag user-defined typeName onto atomic values ---- *)

  fun tagAtomic (typeName : XmlName.qname, a : A.atomic) : A.atomic =
    if M.normUri (#uri typeName) = SOME M.xsNs orelse M.isAnonQName typeName then a
    else {builtin = #builtin a, typeName = SOME typeName, value = #value a}

  (* ---- Core simple type validation ---- *)

  val maxAssertDepth = 16

  fun validateSimpleWithDepth
      (schema : M.schema,
       typeQ : XmlName.qname,
       rawLex : string,
       nsBindings : (string * string) list,
       sp : XmlPos.span option,
       path : string,
       assertDepth : int,
       assertStack : XmlName.qname list)
      : (A.atomic list, M.validation_error list) M.result =
    let
      fun makeTypeHook (curTypeQ : XmlName.qname) : XmlName.qname * A.atomic -> bool =
        let val nextStack = curTypeQ :: assertStack
        in
          fn (targetQ, a) =>
            if assertDepth >= maxAssertDepth orelse
               List.exists (fn v => M.qnameEq (v, targetQ)) nextStack
            then false
            else
              let
                val lex = A.canonicalString a
              in
                case validateSimpleWithDepth (schema, targetQ, lex, nsBindings, sp, path,
                                              assertDepth + 1, nextStack) of
                  M.Ok _ => true
                | M.Err _ => false
              end
        end

      fun parseForEnum (st : M.simple_type_def, entry : M.enum_entry) : A.atomic list option =
        let
          (* Parse enumeration entry under the variety's base (without re-checking
             enumSteps to avoid infinite recursion). *)
          val stripped : M.simple_type_def = {
            name = #name st,
            base = #base st,
            variety = #variety st,
            facets = {
              length = NONE,
              minLength = NONE,
              maxLength = NONE,
              whiteSpace = #whiteSpace (#facets st),
              maxInclusive = NONE,
              maxExclusive = NONE,
              minInclusive = NONE,
              minExclusive = NONE,
              totalDigits = NONE,
              fractionDigits = NONE,
              explicitTimezone = NONE,
              patternGroups = [],
              enumSteps = [],
              assertions = []
            },
            final = #final st
          }
          val enumCache = ref (M.qEmpty : unit M.qmap)
        in
          case validateDef (stripped, #lexical entry, #nsBindings entry, true, enumCache) of
            M.Ok (xs, _) => SOME xs
          | M.Err _ => NONE
        end

      and checkEnumSteps (st : M.simple_type_def, atomics : A.atomic list, normLex : string)
          : M.validation_error list =
        let
          fun stepOk (entries : M.enum_entry list) : bool =
            List.exists (fn e =>
              case parseForEnum (st, e) of
                SOME ev => xsdValueListEqual (atomics, ev)
              | NONE => false) entries
          fun loop ([], acc) = List.rev acc
            | loop (entries :: rest, acc) =
                if null entries orelse stepOk entries then loop (rest, acc)
                else
                  let
                    val allowed = String.concatWith ", " (List.map #lexical entries)
                    val err = mkErr ("cvc-enumeration-valid",
                      "Value '" ^ normLex ^ "' is not in enumeration [" ^ allowed ^ "]", sp, path)
                  in
                    loop (rest, err :: acc)
                  end
        in
          loop (#enumSteps (#facets st), [])
        end

      and checkAtomicBounds (bt : A.builtin_type, facets : M.facet_set, a : A.atomic, normLex : string)
          : M.validation_error list =
        let
          val errs = ref ([] : M.validation_error list)
          fun checkBound (optB : (string * bool) option, code : string, desc : string,
                          okPred : order -> bool) =
            case optB of
              NONE => ()
            | SOME (bLex, _) =>
                (case parseBuiltinWithNs (schema, bt, [], M.wsCollapse bLex) of
                   M.Err _ => ()
                 | M.Ok bAtom =>
                     (case xsdValueCompare (a, bAtom) of
                        SOME ord =>
                          if okPred ord then ()
                          else
                            errs := mkErr (code,
                              "Value '" ^ normLex ^ "' violates " ^ desc ^ " '" ^ bLex ^ "'",
                              sp, path) :: !errs
                      | NONE =>
                          errs := mkErr (code,
                            "Value '" ^ normLex ^ "' is incomparable with " ^ desc ^ " '" ^ bLex ^ "'",
                            sp, path) :: !errs))
          val () = checkBound (#minInclusive facets, "cvc-minInclusive-valid", "minInclusive",
                     fn ord => ord = EQUAL orelse ord = GREATER)
          val () = checkBound (#minExclusive facets, "cvc-minExclusive-valid", "minExclusive",
                     fn ord => ord = GREATER)
          val () = checkBound (#maxInclusive facets, "cvc-maxInclusive-valid", "maxInclusive",
                     fn ord => ord = EQUAL orelse ord = LESS)
          val () = checkBound (#maxExclusive facets, "cvc-maxExclusive-valid", "maxExclusive",
                     fn ord => ord = LESS)
          val () =
            case decimalDigitCounts a of
              NONE => ()
            | SOME (tot, frac) =>
                (case #totalDigits facets of
                   SOME (maxTot, _) =>
                     if tot > maxTot then
                       errs := mkErr ("cvc-totalDigits-valid",
                         "Value '" ^ normLex ^ "' has " ^ Int.toString tot ^ " total digits (max " ^ Int.toString maxTot ^ ")",
                         sp, path) :: !errs
                     else ()
                 | NONE => ();
                 case #fractionDigits facets of
                   SOME (maxFrac, _) =>
                     if frac > maxFrac then
                       errs := mkErr ("cvc-fractionDigits-valid",
                         "Value '" ^ normLex ^ "' has " ^ Int.toString frac ^ " fraction digits (max " ^ Int.toString maxFrac ^ ")",
                         sp, path) :: !errs
                     else ()
                 | NONE => ())
          val () =
            case (#explicitTimezone facets, tzOfAtomic a) of
              (SOME (M.TzRequired, _), SOME NONE) =>
                errs := mkErr ("cvc-explicitTimezone-valid",
                  "Value '" ^ normLex ^ "' requires an explicit timezone", sp, path) :: !errs
            | (SOME (M.TzProhibited, _), SOME (SOME _)) =>
                errs := mkErr ("cvc-explicitTimezone-valid",
                  "Value '" ^ normLex ^ "' must not have an explicit timezone", sp, path) :: !errs
            | _ => ()
        in
          List.rev (!errs)
        end

      and validateDef (st : M.simple_type_def, lex : string, ns : (string * string) list,
                       skipAssertions : bool, failedUnionRef : unit M.qmap ref)
          : (A.atomic list * string, M.validation_error list) M.result =
        let
          val facets = #facets st
          val ws = effectiveWs st
          val normLex = applyWs (ws, lex)
        in
          case #variety st of
            M.ErrorVariety =>
              M.Err [mkErr ("cvc-datatype-valid.1.2.1",
                "xs:error has an empty value space; value '" ^ normLex ^ "' is invalid", sp, path)]
          | M.AnySimpleVariety =>
              let
                val patErrs = checkPatterns (#patternGroups facets, normLex, sp, path)
                val a = A.mkAtomic (A.UntypedAtomic, A.AUntyped normLex)
                val enumErrs = checkEnumSteps (st, [a], normLex)
                val lenErrs = checkLengthFacets (facets, SOME (M.utf8Length normLex), normLex, sp, path)
                val allErrs = patErrs @ lenErrs @ enumErrs
              in
                if null allErrs then
                  let
                    val assertErrs =
                      if skipAssertions then []
                      else checkSimpleAssertions (makeTypeHook (#name st), #assertions facets, [a], sp, path)
                  in
                    if null assertErrs then M.Ok ([a], normLex) else M.Err assertErrs
                  end
                else M.Err allErrs
              end
          | M.AtomicVariety bt =>
              let
                val patErrs = checkPatterns (#patternGroups facets, normLex, sp, path)
              in
                case parseBuiltinWithNs (schema, bt, ns, normLex) of
                  M.Err msg =>
                    M.Err (mkErr ("cvc-datatype-valid.1.2.1",
                      "Invalid lexical value '" ^ normLex ^ "' for " ^ M.formatQName (#name st) ^ ": " ^ msg,
                      sp, path) :: patErrs)
                | M.Ok rawAtom =>
                    let
                      val atom = tagAtomic (#name st, rawAtom)
                      val lenErrs =
                        checkLengthFacets (facets, lengthOfAtomic (#xsd1_0 schema, atom, normLex), normLex, sp, path)
                      val boundErrs = checkAtomicBounds (bt, facets, atom, normLex)
                      val enumErrs = checkEnumSteps (st, [atom], normLex)
                      val preErrs = patErrs @ lenErrs @ boundErrs @ enumErrs
                    in
                      if null preErrs then
                        let
                          val assertErrs =
                            if skipAssertions then []
                            else checkSimpleAssertions (makeTypeHook (#name st), #assertions facets, [atom], sp, path)
                        in
                          if null assertErrs then M.Ok ([atom], normLex) else M.Err assertErrs
                        end
                      else M.Err preErrs
                    end
              end
          | M.ListVariety itemTypeQ =>
              let
                val collapsed = M.wsCollapse lex
                val patErrs = checkPatterns (#patternGroups facets, collapsed, sp, path)
                val tokens = M.splitTokens collapsed
                fun validateItems ([], accAtoms, accErrs) = (List.rev accAtoms, List.rev accErrs)
                  | validateItems (tok :: rest, accAtoms, accErrs) =
                      let val itemCache = ref (M.qEmpty : unit M.qmap)
                      in
                        case validateByQName (itemTypeQ, tok, ns, skipAssertions, itemCache) of
                          M.Ok (xs, _) => validateItems (rest, List.revAppend (xs, accAtoms), accErrs)
                        | M.Err es => validateItems (rest, accAtoms, List.revAppend (es, accErrs))
                      end
                val (items, itemErrs) = validateItems (tokens, [], [])
                val lenErrs = checkLengthFacets (facets, SOME (List.length tokens), collapsed, sp, path)
                val enumErrs =
                  if null itemErrs then checkEnumSteps (st, items, collapsed) else []
                val preErrs = patErrs @ itemErrs @ lenErrs @ enumErrs
              in
                if null preErrs then
                  let
                    val assertErrs =
                      if skipAssertions then []
                      else checkSimpleAssertions (makeTypeHook (#name st), #assertions facets, items, sp, path)
                  in
                    if null assertErrs then M.Ok (items, collapsed) else M.Err assertErrs
                  end
                else M.Err preErrs
              end
          | M.UnionVariety memberQs =>
              let
                fun tryMembers [] = NONE
                  | tryMembers (mq :: rest) =
                      if M.qMember (!failedUnionRef, mq) then
                        tryMembers rest
                      else
                        (case validateByQName (mq, lex, ns, skipAssertions, failedUnionRef) of
                           M.Ok res => SOME res
                         | M.Err _ =>
                             (failedUnionRef := M.qInsert (!failedUnionRef, mq, ());
                              tryMembers rest))
              in
                case tryMembers memberQs of
                  NONE =>
                    let val patErrs = checkPatterns (#patternGroups facets, normLex, sp, path)
                    in
                      M.Err (mkErr ("cvc-datatype-valid.1.2.3",
                        "Value '" ^ lex ^ "' is not valid with respect to any member type of union " ^
                        M.formatQName (#name st), sp, path) :: patErrs)
                    end
                | SOME (atoms, memberNormLex) =>
                    let
                      val patErrs = checkPatterns (#patternGroups facets, memberNormLex, sp, path)
                      val enumErrs = checkEnumSteps (st, atoms, memberNormLex)
                      val preErrs = patErrs @ enumErrs
                    in
                      if null preErrs then
                        let
                          val assertErrs =
                            if skipAssertions then []
                            else checkSimpleAssertions (makeTypeHook (#name st), #assertions facets, atoms, sp, path)
                        in
                          if null assertErrs then M.Ok (atoms, memberNormLex) else M.Err assertErrs
                        end
                      else M.Err preErrs
                    end
              end
        end

      and validateByQName (q : XmlName.qname, lex : string, ns : (string * string) list,
                           skipAssertions : bool, failedUnionRef : unit M.qmap ref)
          : (A.atomic list * string, M.validation_error list) M.result =
        case M.lookupType (schema, q) of
          SOME (M.SimpleType st) => validateDef (st, lex, ns, skipAssertions, failedUnionRef)
        | SOME (M.ComplexType _) =>
            M.Err [mkErr ("cvc-type.1",
              "Expected simple type, got complex type " ^ M.formatQName q, sp, path)]
        | NONE =>
            M.Err [mkErr ("cvc-type.1",
              "Unknown simple type " ^ M.formatQName q, sp, path)]
      val topCache = ref (M.qEmpty : unit M.qmap)
    in
      case validateByQName (typeQ, rawLex, nsBindings, false, topCache) of
        M.Ok (atoms, _) => M.Ok atoms
      | M.Err es => M.Err es
    end

  fun validateSimpleWithContext
      (schema : M.schema,
       typeQ : XmlName.qname,
       rawLex : string,
       nsBindings : (string * string) list,
       sp : XmlPos.span option,
       path : string)
      : (A.atomic list, M.validation_error list) M.result =
    validateSimpleWithDepth (schema, typeQ, rawLex, nsBindings, sp, path, 0, [])
end
