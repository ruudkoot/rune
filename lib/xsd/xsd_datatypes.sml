(* Standalone W3C XML Schema 1.0 / 1.1 Part 2 datatype library for RELAX NG
   and standalone lexical validation over XsdModel, XsdSimple, and XdmAtomic
   (docs/plans/lib/relaxng.md, M1).

   Implements: XSD_DATATYPES *)
structure XsdDatatypes :> XSD_DATATYPES =
struct
  structure M = XsdModel
  structure S = XsdSimple
  structure A = XdmAtomic

  val datatypesUri = "http://www.w3.org/2001/XMLSchema-datatypes"

  datatype id_kind =
      IdNone
    | IdType
    | IdRefType
    | IdRefsType

  type datatype_context = {
    namespaces : (string option * string) list,
    unparsedEntities : string list,
    notations : string list
  }

  val emptyContext : datatype_context = {
    namespaces = [],
    unparsedEntities = [],
    notations = []
  }

  datatype xsd_type =
      TAtomic of A.builtin_type
    | TList of A.builtin_type (* NMTOKENS -> Nmtoken, IDREFS -> IdRef, ENTITIES -> Entity *)

  fun resolveType (name : string) : xsd_type option =
    case name of
      "NMTOKENS" => SOME (TList A.Nmtoken)
    | "IDREFS" => SOME (TList A.IdRef)
    | "ENTITIES" => SOME (TList A.Entity)
    | "anyAtomicType" => NONE
    | "untypedAtomic" => NONE
    | "anySimpleType" => NONE
    | _ =>
        (case A.builtinFromName name of
           SOME bt => SOME (TAtomic bt)
         | NONE => NONE)

  fun isKnownType (name : string) : bool =
    isSome (resolveType name)

  fun idKindOf (name : string) : id_kind =
    case name of
      "ID" => IdType
    | "IDREF" => IdRefType
    | "IDREFS" => IdRefsType
    | _ => IdNone

  fun isContextDependent (name : string) : bool =
    name = "QName" orelse name = "NOTATION" orelse name = "ENTITY" orelse name = "ENTITIES"

  (* ---- Facet applicability per W3C XSD Part 2 & OASIS RELAX NG Guidelines ---- *)

  fun supportsLength (t : xsd_type) : bool =
    case t of
      TList _ => true
    | TAtomic bt =>
        A.isSubtypeOf (bt, A.String)
        orelse bt = A.HexBinary
        orelse bt = A.Base64Binary
        orelse bt = A.AnyURI
        orelse bt = A.QName
        orelse bt = A.Notation

  fun supportsOrder (t : xsd_type) : bool =
    case t of
      TList _ => false
    | TAtomic bt =>
        A.isSubtypeOf (bt, A.Decimal)
        orelse bt = A.Float
        orelse bt = A.Double
        orelse A.isSubtypeOf (bt, A.Duration)
        orelse bt = A.DateTime
        orelse bt = A.DateTimeStamp
        orelse bt = A.Date
        orelse bt = A.Time
        orelse bt = A.GYearMonth
        orelse bt = A.GYear
        orelse bt = A.GMonthDay
        orelse bt = A.GDay
        orelse bt = A.GMonth

  fun supportsDigits (t : xsd_type) : bool =
    case t of
      TList _ => false
    | TAtomic bt => A.isSubtypeOf (bt, A.Decimal)

  fun supportsTimezone (t : xsd_type) : bool =
    case t of
      TList _ => false
    | TAtomic bt =>
        bt = A.DateTime orelse bt = A.DateTimeStamp orelse bt = A.Date orelse bt = A.Time
        orelse bt = A.GYearMonth orelse bt = A.GYear orelse bt = A.GMonthDay
        orelse bt = A.GDay orelse bt = A.GMonth

  fun parseNonNegIntInf (s : string) : IntInf.int option =
    let
      val c = M.wsCollapse s
      val n = size c
      fun allDigits i =
        i >= n orelse (Char.isDigit (String.sub (c, i)) andalso allDigits (i + 1))
    in
      if n = 0 orelse not (allDigits 0) then NONE
      else IntInf.fromString c
    end

  fun nsBindingsOf (ctx : datatype_context) : (string * string) list =
    List.map (fn (NONE, u) => ("", u) | (SOME p, u) => (p, u)) (#namespaces ctx)

  fun checkXsd10YearZero (dt : A.date_time) : bool =
    case #year dt of
      SOME y => IntInf.sign y = 0
    | NONE => false

  fun wsForAtomic (bt : A.builtin_type) : M.ws_mode =
    case bt of
      A.String => M.WsPreserve
    | A.NormalizedString => M.WsReplace
    | _ => M.WsCollapse

  fun applyWs (M.WsPreserve, s) = s
    | applyWs (M.WsReplace, s) = M.wsReplace s
    | applyWs (M.WsCollapse, s) = M.wsCollapse s

  fun parseAtomic (xsd1_0 : bool, bt : A.builtin_type, ctx : datatype_context, normLex : string)
      : (A.atomic, string) Xsd.result =
    case bt of
      A.QName =>
        (case S.resolveLexicalQName (nsBindingsOf ctx, normLex) of
           M.Ok qn => Xsd.Ok (A.mkAtomic (A.QName, A.AQName qn))
         | M.Err msg => Xsd.Err msg)
    | A.Notation =>
        (* Per OASIS RELAX NG XSD Guidelines, xs:NOTATION validates lexical QName with declared prefix. *)
        (case S.resolveLexicalQName (nsBindingsOf ctx, normLex) of
           M.Ok qn => Xsd.Ok (A.mkAtomic (A.Notation, A.ANotation qn))
         | M.Err msg => Xsd.Err msg)
    | A.Entity =>
        (let
           val a = A.parseLexical (A.Entity, normLex)
         in
           if List.exists (fn e => e = normLex) (#unparsedEntities ctx) then
             Xsd.Ok a
           else
             Xsd.Err ("xs:ENTITY value '" ^ normLex ^ "' is not declared in DTD as an unparsed entity")
         end
         handle A.CastError {message, ...} => Xsd.Err message)
    | _ =>
        (let
           val a = A.parseLexical (bt, normLex)
         in
           if xsd1_0 then
             let
               val badZero =
                 case #value a of
                   A.ADateTime dt => checkXsd10YearZero dt
                 | A.ADate dt => checkXsd10YearZero dt
                 | A.AGYearMonth dt => checkXsd10YearZero dt
                 | A.AGYear dt => checkXsd10YearZero dt
                 | _ => false
             in
               if badZero then Xsd.Err ("Year 0000 is not permitted in XSD 1.0: '" ^ normLex ^ "'")
               else Xsd.Ok a
             end
           else Xsd.Ok a
         end
         handle A.CastError {message, ...} => Xsd.Err message)

  fun checkSingleParam (xsd1_0 : bool, t : xsd_type, typeName : string)
                       (pname : string, pval : string) : (unit, string) Xsd.result =
    case pname of
      "whiteSpace" =>
        Xsd.Err ("\"whiteSpace\" facet is not allowed as a parameter for XSD datatype '" ^ typeName ^ "'")
    | "enumeration" =>
        Xsd.Err ("\"enumeration\" facet is not allowed as a parameter for XSD datatype '" ^ typeName ^ "'")
    | "pattern" =>
        ((ignore (Regex.compile {dialect = Regex.Xsd1_1, flags = Regex.defaultFlags, maxSteps = NONE} pval); Xsd.Ok ())
         handle Regex.RegexError {message, ...} =>
           Xsd.Err ("Invalid XSD pattern '" ^ pval ^ "': " ^ message))
    | "length" =>
        if not (supportsLength t) then
          Xsd.Err ("Parameter 'length' is not applicable to XSD datatype '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             SOME _ => Xsd.Ok ()
           | NONE => Xsd.Err ("Parameter 'length' requires a non-negative integer, got '" ^ pval ^ "'"))
    | "minLength" =>
        if not (supportsLength t) then
          Xsd.Err ("Parameter 'minLength' is not applicable to XSD datatype '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             SOME _ => Xsd.Ok ()
           | NONE => Xsd.Err ("Parameter 'minLength' requires a non-negative integer, got '" ^ pval ^ "'"))
    | "maxLength" =>
        if not (supportsLength t) then
          Xsd.Err ("Parameter 'maxLength' is not applicable to XSD datatype '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             SOME _ => Xsd.Ok ()
           | NONE => Xsd.Err ("Parameter 'maxLength' requires a non-negative integer, got '" ^ pval ^ "'"))
    | "minInclusive" => checkBoundParam (xsd1_0, t, typeName, pname, pval)
    | "maxInclusive" => checkBoundParam (xsd1_0, t, typeName, pname, pval)
    | "minExclusive" => checkBoundParam (xsd1_0, t, typeName, pname, pval)
    | "maxExclusive" => checkBoundParam (xsd1_0, t, typeName, pname, pval)
    | "totalDigits" =>
        if not (supportsDigits t) then
          Xsd.Err ("Parameter 'totalDigits' is only applicable to decimal-derived datatypes, not '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             SOME n =>
               if IntInf.sign n > 0 then Xsd.Ok ()
               else Xsd.Err ("Parameter 'totalDigits' must be positive, got '" ^ pval ^ "'")
           | NONE => Xsd.Err ("Parameter 'totalDigits' requires a positive integer, got '" ^ pval ^ "'"))
    | "fractionDigits" =>
        if not (supportsDigits t) then
          Xsd.Err ("Parameter 'fractionDigits' is only applicable to decimal-derived datatypes, not '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             SOME n =>
               (case t of
                  TAtomic bt =>
                    if A.isSubtypeOf (bt, A.Integer) andalso IntInf.sign n <> 0 then
                      Xsd.Err ("Parameter 'fractionDigits' must be 0 for integer-derived datatype '" ^ typeName ^ "'")
                    else Xsd.Ok ()
                | TList _ => Xsd.Ok ())
           | NONE => Xsd.Err ("Parameter 'fractionDigits' requires a non-negative integer, got '" ^ pval ^ "'"))
    | "explicitTimezone" =>
        if xsd1_0 orelse not (supportsTimezone t) then
          Xsd.Err ("Parameter 'explicitTimezone' is not applicable to '" ^ typeName ^ "'")
        else
          let val c = M.wsCollapse pval
          in
            if c = "required" orelse c = "prohibited" orelse c = "optional" then Xsd.Ok ()
            else Xsd.Err ("Invalid 'explicitTimezone' value '" ^ pval ^ "'")
          end
    | other =>
        Xsd.Err ("Unknown XSD datatype parameter '" ^ other ^ "'")

  and checkBoundParam (xsd1_0 : bool, t : xsd_type, typeName : string, pname : string, pval : string)
      : (unit, string) Xsd.result =
    if not (supportsOrder t) then
      Xsd.Err ("Parameter '" ^ pname ^ "' can only be applied to ordered datatypes, not '" ^ typeName ^ "'")
    else
      case t of
        TAtomic bt =>
          (case parseAtomic (xsd1_0, bt, emptyContext, M.wsCollapse pval) of
             Xsd.Ok a =>
               let
                 val isNan =
                   case #value a of
                     A.AFloat f => Real32.isNan f
                   | A.ADouble d => Real.isNan d
                   | _ => false
               in
                 if isNan then Xsd.Err ("NaN is not a valid value for '" ^ pname ^ "'")
                 else Xsd.Ok ()
               end
           | Xsd.Err msg => Xsd.Err ("Invalid value '" ^ pval ^ "' for '" ^ pname ^ "': " ^ msg))
      | TList _ => Xsd.Err ("Parameter '" ^ pname ^ "' is not applicable to list datatype '" ^ typeName ^ "'")

  fun checkParams {xsd1_0 : bool, typeName : string, params : (string * string) list}
      : (unit, string) Xsd.result =
    case resolveType typeName of
      NONE => Xsd.Err ("Unknown XSD datatype '" ^ typeName ^ "'")
    | SOME t =>
        let
          fun loop [] = Xsd.Ok ()
            | loop (p :: rest) =
                (case checkSingleParam (xsd1_0, t, typeName) p of
                   Xsd.Ok () => loop rest
                 | err => err)
        in
          loop params
        end

  fun checkParamAgainstValue
      (xsd1_0 : bool, t : xsd_type, typeName : string, normLex : string,
       atomOpt : A.atomic option, lenOpt : int option)
      (pname : string, pval : string) : (unit, string) Xsd.result =
    case pname of
      "pattern" =>
        (let val re = Regex.compile {dialect = Regex.Xsd1_1, flags = Regex.defaultFlags, maxSteps = NONE} pval
         in
           if Regex.isMatch (re, normLex) then Xsd.Ok ()
           else Xsd.Err ("Value '" ^ normLex ^ "' does not match pattern '" ^ pval ^ "'")
         end
         handle Regex.RegexError {message, ...} => Xsd.Err message)
    | "length" =>
        if not (supportsLength t) then
          Xsd.Err ("Parameter 'length' is not applicable to XSD datatype '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             NONE => Xsd.Err ("Parameter 'length' requires a non-negative integer, got '" ^ pval ^ "'")
           | SOME req =>
               (case lenOpt of
                  SOME len =>
                    if IntInf.fromInt len = req then Xsd.Ok ()
                    else Xsd.Err ("Length " ^ Int.toString len ^ " does not equal required length " ^ IntInf.toString req)
                | NONE => Xsd.Ok ()))
    | "minLength" =>
        if not (supportsLength t) then
          Xsd.Err ("Parameter 'minLength' is not applicable to XSD datatype '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             NONE => Xsd.Err ("Parameter 'minLength' requires a non-negative integer, got '" ^ pval ^ "'")
           | SOME mn =>
               (case lenOpt of
                  SOME len =>
                    if IntInf.>= (IntInf.fromInt len, mn) then Xsd.Ok ()
                    else Xsd.Err ("Length " ^ Int.toString len ^ " is less than minLength " ^ IntInf.toString mn)
                | NONE => Xsd.Ok ()))
    | "maxLength" =>
        if not (supportsLength t) then
          Xsd.Err ("Parameter 'maxLength' is not applicable to XSD datatype '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             NONE => Xsd.Err ("Parameter 'maxLength' requires a non-negative integer, got '" ^ pval ^ "'")
           | SOME mx =>
               (case lenOpt of
                  SOME len =>
                    if IntInf.<= (IntInf.fromInt len, mx) then Xsd.Ok ()
                    else Xsd.Err ("Length " ^ Int.toString len ^ " exceeds maxLength " ^ IntInf.toString mx)
                | NONE => Xsd.Ok ()))
    | "minInclusive" => checkBoundVal (xsd1_0, t, typeName, atomOpt, normLex, pval, "minInclusive", fn ord => ord = EQUAL orelse ord = GREATER)
    | "minExclusive" => checkBoundVal (xsd1_0, t, typeName, atomOpt, normLex, pval, "minExclusive", fn ord => ord = GREATER)
    | "maxInclusive" => checkBoundVal (xsd1_0, t, typeName, atomOpt, normLex, pval, "maxInclusive", fn ord => ord = EQUAL orelse ord = LESS)
    | "maxExclusive" => checkBoundVal (xsd1_0, t, typeName, atomOpt, normLex, pval, "maxExclusive", fn ord => ord = LESS)
    | "totalDigits" =>
        if not (supportsDigits t) then
          Xsd.Err ("Parameter 'totalDigits' is only applicable to decimal-derived datatypes, not '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             NONE => Xsd.Err ("Parameter 'totalDigits' requires a positive integer, got '" ^ pval ^ "'")
           | SOME maxTot =>
               if IntInf.sign maxTot <= 0 then
                 Xsd.Err ("Parameter 'totalDigits' must be positive, got '" ^ pval ^ "'")
               else
                 (case atomOpt of
                    SOME a =>
                      (case S.decimalDigitCounts a of
                         SOME (tot, _) =>
                           if IntInf.<= (IntInf.fromInt tot, maxTot) then Xsd.Ok ()
                           else Xsd.Err ("Value '" ^ normLex ^ "' has " ^ Int.toString tot ^ " total digits (max " ^ IntInf.toString maxTot ^ ")")
                       | NONE => Xsd.Ok ())
                  | NONE => Xsd.Ok ()))
    | "fractionDigits" =>
        if not (supportsDigits t) then
          Xsd.Err ("Parameter 'fractionDigits' is only applicable to decimal-derived datatypes, not '" ^ typeName ^ "'")
        else
          (case parseNonNegIntInf pval of
             NONE => Xsd.Err ("Parameter 'fractionDigits' requires a non-negative integer, got '" ^ pval ^ "'")
           | SOME maxFrac =>
               let
                 val badIntFrac =
                   case t of
                     TAtomic bt => A.isSubtypeOf (bt, A.Integer) andalso IntInf.sign maxFrac <> 0
                   | TList _ => false
               in
                 if badIntFrac then
                   Xsd.Err ("Parameter 'fractionDigits' must be 0 for integer-derived datatype '" ^ typeName ^ "'")
                 else
                   case atomOpt of
                     SOME a =>
                       (case S.decimalDigitCounts a of
                          SOME (_, frac) =>
                            if IntInf.<= (IntInf.fromInt frac, maxFrac) then Xsd.Ok ()
                            else Xsd.Err ("Value '" ^ normLex ^ "' has " ^ Int.toString frac ^ " fraction digits (max " ^ IntInf.toString maxFrac ^ ")")
                        | NONE => Xsd.Ok ())
                   | NONE => Xsd.Ok ()
               end)
    | "explicitTimezone" =>
        if xsd1_0 orelse not (supportsTimezone t) then
          Xsd.Err ("Parameter 'explicitTimezone' is not applicable to '" ^ typeName ^ "'")
        else
          let val c = M.wsCollapse pval
          in
            if c <> "required" andalso c <> "prohibited" andalso c <> "optional" then
              Xsd.Err ("Invalid 'explicitTimezone' value '" ^ pval ^ "'")
            else
              case atomOpt of
                SOME a =>
                  (case (c, S.tzOfAtomic a) of
                     ("required", SOME NONE) => Xsd.Err ("Value '" ^ normLex ^ "' requires an explicit timezone")
                   | ("prohibited", SOME (SOME _)) => Xsd.Err ("Value '" ^ normLex ^ "' must not have an explicit timezone")
                   | _ => Xsd.Ok ())
              | NONE => Xsd.Ok ()
          end
    | other => Xsd.Err ("Unknown XSD datatype parameter '" ^ other ^ "'")

  and checkBoundVal (xsd1_0, t, typeName, atomOpt, normLex, pval, desc, okPred) : (unit, string) Xsd.result =
    if not (supportsOrder t) then
      Xsd.Err ("Parameter '" ^ desc ^ "' can only be applied to ordered datatypes, not '" ^ typeName ^ "'")
    else
      case (t, atomOpt) of
        (TAtomic bt, SOME a) =>
          (case parseAtomic (xsd1_0, bt, emptyContext, M.wsCollapse pval) of
             Xsd.Err msg => Xsd.Err msg
           | Xsd.Ok bAtom =>
               (case S.xsdValueCompare (a, bAtom) of
                  SOME ord =>
                    if okPred ord then Xsd.Ok ()
                    else Xsd.Err ("Value '" ^ normLex ^ "' violates " ^ desc ^ " '" ^ pval ^ "'")
                | NONE => Xsd.Err ("Value '" ^ normLex ^ "' is incomparable with " ^ desc ^ " '" ^ pval ^ "'")))
      | _ => Xsd.Ok ()

  fun validate {xsd1_0 : bool, typeName : string, params : (string * string) list, context : datatype_context}
               (lexical : string) : (unit, string) Xsd.result =
    case resolveType typeName of
      NONE => Xsd.Err ("Unknown XSD datatype '" ^ typeName ^ "'")
    | SOME (t as TAtomic bt) =>
        let
          val normLex = applyWs (wsForAtomic bt, lexical)
        in
          case parseAtomic (xsd1_0, bt, context, normLex) of
            Xsd.Err msg => Xsd.Err msg
          | Xsd.Ok atom =>
              let
                val lenOpt = S.lengthOfAtomic (xsd1_0, atom, normLex)
                fun checkAll [] = Xsd.Ok ()
                  | checkAll (p :: rest) =
                      (case checkParamAgainstValue (xsd1_0, t, typeName, normLex, SOME atom, lenOpt) p of
                         Xsd.Ok () => checkAll rest
                       | err => err)
              in
                checkAll params
              end
        end
    | SOME (t as TList itemBt) =>
        let
          val collapsed = M.wsCollapse lexical
          val toks = M.splitTokens collapsed
        in
          if null toks then
            Xsd.Err ("XSD list datatype '" ^ typeName ^ "' requires at least one item")
          else
            let
              fun parseItems [] = Xsd.Ok ()
                | parseItems (tok :: rest) =
                    (case parseAtomic (xsd1_0, itemBt, context, tok) of
                       Xsd.Ok _ => parseItems rest
                     | Xsd.Err msg => Xsd.Err msg)
            in
              case parseItems toks of
                Xsd.Err msg => Xsd.Err msg
              | Xsd.Ok () =>
                  let
                    val lenOpt = SOME (List.length toks)
                    fun checkAll [] = Xsd.Ok ()
                      | checkAll (p :: rest) =
                          (case checkParamAgainstValue (xsd1_0, t, typeName, collapsed, NONE, lenOpt) p of
                             Xsd.Ok () => checkAll rest
                           | err => err)
                  in
                    checkAll params
                  end
            end
        end

  fun valueEqual {xsd1_0 : bool, typeName : string,
                  context1 : datatype_context, value1 : string,
                  context2 : datatype_context, value2 : string} : bool =
    case resolveType typeName of
      NONE => false
    | SOME (TAtomic bt) =>
        let
          val ws = wsForAtomic bt
          val n1 = applyWs (ws, value1)
          val n2 = applyWs (ws, value2)
        in
          case (parseAtomic (xsd1_0, bt, context1, n1), parseAtomic (xsd1_0, bt, context2, n2)) of
            (Xsd.Ok a1, Xsd.Ok a2) => S.xsdValueEqual (a1, a2)
          | _ => false
        end
    | SOME (TList itemBt) =>
        let
          val t1 = M.splitTokens (M.wsCollapse value1)
          val t2 = M.splitTokens (M.wsCollapse value2)
          fun parseList (ctx, toks) =
            let
              fun loop ([], acc) = SOME (List.rev acc)
                | loop (tok :: rest, acc) =
                    (case parseAtomic (xsd1_0, itemBt, ctx, tok) of
                       Xsd.Ok a => loop (rest, a :: acc)
                     | Xsd.Err _ => NONE)
            in
              if null toks then NONE else loop (toks, [])
            end
        in
          case (parseList (context1, t1), parseList (context2, t2)) of
            (SOME xs, SOME ys) => S.xsdValueListEqual (xs, ys)
          | _ => false
        end
end
