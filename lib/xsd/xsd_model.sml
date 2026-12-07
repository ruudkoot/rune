(* Internal schema component model, QName maps, built-in type hierarchy,
   wildcard algebra, and Counting Automaton data types for lib/xsd. *)
structure XsdModel =
struct
  val xsNs : string = XdmAtomic.xsNamespace
  val xsiNs : string = "http://www.w3.org/2001/XMLSchema-instance"
  val xmlNs : string = XmlName.xmlNamespace
  val vcNs : string = "http://www.w3.org/2007/XMLSchema-versioning"
  val anonNs : string = "urn:rune:xsd:anonymous"

  datatype ('a, 'b) result =
      Ok of 'a
    | Err of 'b

  datatype validity =
      Valid
    | Invalid
    | NotKnown

  datatype validation_mode =
      Strict
    | Lax

  type validation_error = {
    code : string,
    message : string,
    span : XmlPos.span option,
    path : string
  }

  type validation_result = {
    valid : bool,
    validity : validity,
    psvi : Xdm.node,
    errors : validation_error list
  }

  exception SchemaError of {
    code : string,
    message : string,
    span : XmlPos.span option
  }

  fun schemaFail (code : string, msg : string, sp : XmlPos.span option) : 'a =
    raise SchemaError {code = code, message = msg, span = sp}

  type config = {
    resolver : (Uri.t -> Xml.document option) option,
    xsd1_0 : bool,
    maxCounterStates : int option
  }

  val defaultConfig : config = {
    resolver = NONE,
    xsd1_0 = false,
    maxCounterStates = SOME 4096
  }

  (* ---- Expanded QName utilities ---- *)

  fun normUri (NONE : string option) : string option = NONE
    | normUri (SOME "") = NONE
    | normUri (SOME u) = SOME u

  fun normQName ({uri, localName, prefix} : XmlName.qname) : XmlName.qname =
    {uri = normUri uri, localName = localName, prefix = prefix}

  fun xsQName (localName : string) : XmlName.qname =
    {uri = SOME xsNs, localName = localName, prefix = SOME "xs"}

  fun xsiQName (localName : string) : XmlName.qname =
    {uri = SOME xsiNs, localName = localName, prefix = SOME "xsi"}

  fun anonQName (id : int) : XmlName.qname =
    {uri = SOME anonNs, localName = "anon#" ^ Int.toString id, prefix = NONE}

  fun isAnonQName (q : XmlName.qname) : bool =
    normUri (#uri q) = SOME anonNs

  fun qnameEq (a : XmlName.qname, b : XmlName.qname) : bool =
    normUri (#uri a) = normUri (#uri b) andalso #localName a = #localName b

  fun compareUriOpt (NONE, NONE) = EQUAL
    | compareUriOpt (NONE, SOME _) = LESS
    | compareUriOpt (SOME _, NONE) = GREATER
    | compareUriOpt (SOME a, SOME b) = String.compare (a, b)

  fun qnameCmp (a : XmlName.qname, b : XmlName.qname) : order =
    case compareUriOpt (normUri (#uri a), normUri (#uri b)) of
      EQUAL => String.compare (#localName a, #localName b)
    | ord => ord

  fun formatQName (q : XmlName.qname) : string =
    case normUri (#uri q) of
      NONE => #localName q
    | SOME u =>
        if u = xsNs then "xs:" ^ #localName q
        else if u = xsiNs then "xsi:" ^ #localName q
        else "{" ^ u ^ "}" ^ #localName q

  (* ---- Balanced AVL map keyed by expanded XmlName.qname ---- *)

  datatype 'v qmap =
      QE
    | QN of int * XmlName.qname * 'v * 'v qmap * 'v qmap

  val qEmpty : 'v qmap = QE

  fun qHeight QE = 0
    | qHeight (QN (h, _, _, _, _)) = h

  fun qMk (k, v, l, r) =
    let
      val hl = qHeight l
      val hr = qHeight r
      val h = (if hl > hr then hl else hr) + 1
    in
      QN (h, k, v, l, r)
    end

  fun qRotL (QN (_, k, v, l, QN (_, rk, rv, rl, rr))) =
        qMk (rk, rv, qMk (k, v, l, rl), rr)
    | qRotL t = t

  fun qRotR (QN (_, k, v, QN (_, lk, lv, ll, lr), r)) =
        qMk (lk, lv, ll, qMk (k, v, lr, r))
    | qRotR t = t

  fun qBalance (k, v, l, r) =
    let val bf = qHeight l - qHeight r
    in
      if bf > 1 then
        case l of
          QN (_, _, _, ll, lr) =>
            if qHeight ll >= qHeight lr then qRotR (qMk (k, v, l, r))
            else qRotR (qMk (k, v, qRotL l, r))
        | QE => qMk (k, v, l, r)
      else if bf < ~1 then
        case r of
          QN (_, _, _, rl, rr) =>
            if qHeight rr >= qHeight rl then qRotL (qMk (k, v, l, r))
            else qRotL (qMk (k, v, l, qRotR r))
        | QE => qMk (k, v, l, r)
      else qMk (k, v, l, r)
    end

  fun qInsert (m : 'v qmap, k : XmlName.qname, v : 'v) : 'v qmap =
    case m of
      QE => QN (1, normQName k, v, QE, QE)
    | QN (h, mk, mv, l, r) =>
        (case qnameCmp (k, mk) of
           LESS => qBalance (mk, mv, qInsert (l, k, v), r)
         | GREATER => qBalance (mk, mv, l, qInsert (r, k, v))
         | EQUAL => QN (h, normQName k, v, l, r))

  fun qFind (m : 'v qmap, k : XmlName.qname) : 'v option =
    case m of
      QE => NONE
    | QN (_, mk, mv, l, r) =>
        (case qnameCmp (k, mk) of
           LESS => qFind (l, k)
         | GREATER => qFind (r, k)
         | EQUAL => SOME mv)

  fun qMember (m : 'v qmap, k : XmlName.qname) : bool =
    case qFind (m, k) of SOME _ => true | NONE => false

  fun qFold (f : XmlName.qname * 'v * 'a -> 'a) (init : 'a) (m : 'v qmap) : 'a =
    case m of
      QE => init
    | QN (_, k, v, l, r) =>
        let
          val a1 = qFold f init l
          val a2 = f (k, v, a1)
        in
          qFold f a2 r
        end

  fun qToList (m : 'v qmap) : (XmlName.qname * 'v) list =
    List.rev (qFold (fn (k, v, acc) => (k, v) :: acc) [] m)

  fun qMerge (base : 'v qmap, extra : 'v qmap) : 'v qmap =
    qFold (fn (k, v, acc) => qInsert (acc, k, v)) base extra

  (* ---- String and XML whitespace utilities ---- *)

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun trimXml (s : string) : string =
    let
      val n = size s
      fun lo i = if i < n andalso isXmlSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isXmlSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun wsReplace (s : string) : string =
    CharVector.map (fn c => if isXmlSpace c then #" " else c) s

  fun wsCollapse (s : string) : string =
    let
      val n = size s
      fun loop (i, inSpace, started, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if isXmlSpace c then
              loop (i + 1, started, started, acc)
            else if inSpace then
              loop (i + 1, false, true, c :: #" " :: acc)
            else
              loop (i + 1, false, true, c :: acc)
          end
    in
      loop (0, false, false, [])
    end

  fun splitTokens (s : string) : string list =
    String.tokens isXmlSpace s

  (* Count Unicode scalar values in a valid UTF-8 string. *)
  fun utf8Length (s : string) : int =
    let
      val n = size s
      fun loop (i, cnt) =
        if i >= n then cnt
        else
          let val b = Char.ord (String.sub (s, i))
          in
            (* Continuation bytes have top two bits 10 (0x80..0xBF). *)
            if b >= 128 andalso b < 192 then loop (i + 1, cnt)
            else loop (i + 1, cnt + 1)
          end
    in
      loop (0, 0)
    end

  (* ---- Core XSD 1.1 component types ---- *)

  datatype max_occurs =
      Unbounded
    | Bounded of int

  type occurs = {min : int, max : max_occurs}

  datatype process_contents =
      PCStrict
    | PCLax
    | PCSkip

  datatype ns_constraint =
      NsAny
    | NsNot of string option list
    | NsEnum of string option list

  type wildcard = {
    ns : ns_constraint,
    disallowedNames : XmlName.qname list,
    disallowDefined : bool,
    disallowDefinedSibling : bool,
    processContents : process_contents,
    definedSiblings : XmlName.qname list
  }

  type deriv_set = {
    extension : bool,
    restriction : bool,
    substitution : bool,
    list : bool,
    union : bool
  }

  val emptyDerivSet : deriv_set = {
    extension = false,
    restriction = false,
    substitution = false,
    list = false,
    union = false
  }

  val allDerivSet : deriv_set = {
    extension = true,
    restriction = true,
    substitution = true,
    list = true,
    union = true
  }

  datatype value_constraint =
      VCNone
    | VCDefault of string
    | VCFixed of string

  datatype ws_mode =
      WsPreserve
    | WsReplace
    | WsCollapse

  datatype tz_mode =
      TzOptional
    | TzRequired
    | TzProhibited

  datatype attr_use_kind =
      UseOptional
    | UseRequired
    | UseProhibited

  datatype open_content_mode =
      OCNone
    | OCInterleave of wildcard
    | OCSuffix of wildcard

  type xpath_spec = {
    exprText : string,
    compiled : XPath.compiled_expr,
    xpathDefaultNs : string option,
    nsBindings : (string * string) list,
    baseUri : Uri.t option
  }

  type enum_entry = {
    lexical : string,
    nsBindings : (string * string) list
  }

  type facet_set = {
    length : (int * bool) option,
    minLength : (int * bool) option,
    maxLength : (int * bool) option,
    whiteSpace : (ws_mode * bool) option,
    maxInclusive : (string * bool) option,
    maxExclusive : (string * bool) option,
    minInclusive : (string * bool) option,
    minExclusive : (string * bool) option,
    totalDigits : (int * bool) option,
    fractionDigits : (int * bool) option,
    explicitTimezone : (tz_mode * bool) option,
    (* Each inner list is one restriction step's OR'd patterns; outer list is AND'd. *)
    patternGroups : (string * Regex.regex) list list,
    (* Each step's enumeration restricts value space; outer list is AND'd. *)
    enumSteps : enum_entry list list,
    assertions : xpath_spec list
  }

  val emptyFacets : facet_set = {
    length = NONE,
    minLength = NONE,
    maxLength = NONE,
    whiteSpace = NONE,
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
  }

  datatype simple_variety =
      AtomicVariety of XdmAtomic.builtin_type
    | ListVariety of XmlName.qname
    | UnionVariety of XmlName.qname list
    | AnySimpleVariety
    | ErrorVariety

  type simple_type_def = {
    name : XmlName.qname,
    base : XmlName.qname option,
    variety : simple_variety,
    facets : facet_set,
    final : deriv_set
  }

  datatype ic_kind =
      ICUnique
    | ICKey
    | ICKeyRef of XmlName.qname

  type identity_constraint = {
    name : XmlName.qname,
    kind : ic_kind,
    selector : xpath_spec,
    fields : xpath_spec list
  }

  type type_alternative = {
    test : xpath_spec option,
    typeName : XmlName.qname
  }

  type elem_decl = {
    name : XmlName.qname,
    typeName : XmlName.qname,
    valueConstraint : value_constraint,
    nillable : bool,
    abstract : bool,
    substHeads : XmlName.qname list,
    block : deriv_set,
    final : deriv_set,
    alternatives : type_alternative list,
    identityConstraints : identity_constraint list,
    isGlobal : bool
  }

  type attr_decl = {
    name : XmlName.qname,
    typeName : XmlName.qname,
    valueConstraint : value_constraint,
    inheritable : bool
  }

  type attr_use = {
    decl : attr_decl,
    use : attr_use_kind,
    valueConstraint : value_constraint,
    inheritable : bool
  }

  datatype particle_term =
      PEmpty
    | PElement of elem_decl
    | PWildcard of wildcard
    | PSequence of particle list
    | PChoice of particle list
    | PAll of particle list

  and particle = Particle of {
    term : particle_term,
    min : int,
    max : max_occurs
  }

  (* ---- Counting Automaton compiled structures ---- *)

  datatype counter_guard =
      Gte of int * int   (* counter c >= k *)
    | Lt of int * int    (* counter c < m *)

  datatype counter_update =
      SetOne of int
    | Inc of int
    | Reset of int

  type ca_edge = {
    target : int,
    guards : counter_guard list,
    updates : counter_update list
  }

  datatype ca_pos_kind =
      PosElem of {decl : elem_decl, matches : elem_decl list}
    | PosWild of wildcard

  type regular_ca = {
    positions : ca_pos_kind vector,
    numCounters : int,
    counterCaps : int vector,
    startNullable : bool,
    startEdges : ca_edge list,
    edges : ca_edge list vector,
    finalGuards : counter_guard list list vector,
    openContent : open_content_mode
  }

  type all_item = {
    posKind : ca_pos_kind,
    min : int,
    max : max_occurs
  }

  type all_ca = {
    allMin : int,
    items : all_item vector,
    openContent : open_content_mode
  }

  datatype compiled_cm =
      CMEmpty of open_content_mode
    | CMRegular of regular_ca
    | CMAll of all_ca

  datatype deriv_method =
      DerivRestriction
    | DerivExtension

  datatype content_kind =
      EmptyContent
    | SimpleContent of XmlName.qname
    | ElementOnlyContent of {
        particle : particle,
        openContent : open_content_mode,
        automaton : compiled_cm option
      }
    | MixedContent of {
        particle : particle,
        openContent : open_content_mode,
        automaton : compiled_cm option
      }

  type complex_type_def = {
    name : XmlName.qname,
    base : XmlName.qname option,
    derivMethod : deriv_method,
    abstract : bool,
    mixed : bool,
    block : deriv_set,
    final : deriv_set,
    content : content_kind,
    attributes : attr_use list,
    anyAttribute : wildcard option,
    assertions : xpath_spec list
  }

  datatype type_def =
      SimpleType of simple_type_def
    | ComplexType of complex_type_def

  type schema = {
    xsd1_0 : bool,
    maxCounterStates : int option,
    types : type_def qmap,
    elements : elem_decl qmap,
    attributes : attr_decl qmap,
    notations : XmlName.qname qmap,
    substMembers : XmlName.qname list qmap,
    identityConstraints : identity_constraint qmap
  }

  (* ---- Wildcard matching & overlap algebra ---- *)

  fun nsMatches (nc : ns_constraint, u : string option) : bool =
    let val nu = normUri u
    in
      case nc of
        NsAny => true
      | NsNot bad => not (List.exists (fn b => normUri b = nu) bad)
      | NsEnum good => List.exists (fn g => normUri g = nu) good
    end

  fun wildcardMatches (isGlobalDefined : XmlName.qname -> bool)
                      (w : wildcard)
                      (q : XmlName.qname) : bool =
    nsMatches (#ns w, #uri q) andalso
    not (List.exists (fn d => qnameEq (d, q)) (#disallowedNames w)) andalso
    not (#disallowDefined w andalso isGlobalDefined q) andalso
    not (#disallowDefinedSibling w andalso
         List.exists (fn d => qnameEq (d, q)) (#definedSiblings w))

  fun nsConstraintsIntersect (a : ns_constraint, b : ns_constraint) : bool =
    case (a, b) of
      (NsAny, NsEnum []) => false
    | (NsEnum [], NsAny) => false
    | (NsAny, _) => true
    | (_, NsAny) => true
    | (NsNot _, NsNot _) => true
    | (NsEnum xs, NsNot bad) =>
        List.exists (fn x => not (List.exists (fn d => normUri d = normUri x) bad)) xs
    | (NsNot bad, NsEnum xs) =>
        List.exists (fn x => not (List.exists (fn d => normUri d = normUri x) bad)) xs
    | (NsEnum xs, NsEnum ys) =>
        List.exists (fn x => List.exists (fn y => normUri x = normUri y) ys) xs

  fun wildcardsOverlap (w1 : wildcard, w2 : wildcard) : bool =
    nsConstraintsIntersect (#ns w1, #ns w2)

  fun unionWildcards (w1 : wildcard, w2 : wildcard) : wildcard =
    let
      fun unionNs (NsAny, _) = NsAny
        | unionNs (_, NsAny) = NsAny
        | unionNs (NsEnum xs, NsEnum ys) =
            NsEnum (xs @ List.filter (fn y => not (List.exists (fn x => normUri x = normUri y) xs)) ys)
        | unionNs (NsNot b1, NsNot b2) =
            NsNot (List.filter (fn x => List.exists (fn y => normUri x = normUri y) b2) b1)
        | unionNs (NsNot bad, NsEnum good) =
            NsNot (List.filter (fn b => not (List.exists (fn g => normUri g = normUri b) good)) bad)
        | unionNs (NsEnum good, NsNot bad) =
            NsNot (List.filter (fn b => not (List.exists (fn g => normUri g = normUri b) good)) bad)
      val dis =
        List.filter (fn d => List.exists (fn e => qnameEq (d, e)) (#disallowedNames w2))
          (#disallowedNames w1)
    in
      {
        ns = unionNs (#ns w1, #ns w2),
        disallowedNames = dis,
        disallowDefined = #disallowDefined w1 andalso #disallowDefined w2,
        disallowDefinedSibling = #disallowDefinedSibling w1 andalso #disallowDefinedSibling w2,
        processContents = #processContents w1,
        definedSiblings = #definedSiblings w1
      }
    end

  fun intersectWildcards (w1 : wildcard, w2 : wildcard) : wildcard =
    let
      fun interNs (NsAny, x) = x
        | interNs (x, NsAny) = x
        | interNs (NsEnum xs, NsEnum ys) =
            NsEnum (List.filter (fn x => List.exists (fn y => normUri x = normUri y) ys) xs)
        | interNs (NsEnum xs, NsNot bad) =
            NsEnum (List.filter (fn x => not (List.exists (fn b => normUri b = normUri x) bad)) xs)
        | interNs (NsNot bad, NsEnum xs) =
            NsEnum (List.filter (fn x => not (List.exists (fn b => normUri b = normUri x) bad)) xs)
        | interNs (NsNot b1, NsNot b2) =
            NsNot (b1 @ List.filter (fn y => not (List.exists (fn x => normUri x = normUri y) b1)) b2)
      val dis =
        #disallowedNames w1 @
        List.filter (fn d => not (List.exists (fn e => qnameEq (d, e)) (#disallowedNames w1)))
          (#disallowedNames w2)
    in
      {
        ns = interNs (#ns w1, #ns w2),
        disallowedNames = dis,
        disallowDefined = #disallowDefined w1 orelse #disallowDefined w2,
        disallowDefinedSibling = #disallowDefinedSibling w1 orelse #disallowDefinedSibling w2,
        processContents = #processContents w1,
        definedSiblings = #definedSiblings w1 @ #definedSiblings w2
      }
    end

  (* ---- Built-in XSD 1.1 types ---- *)

  val anyTypeQName = xsQName "anyType"
  val anySimpleTypeQName = xsQName "anySimpleType"
  val anyAtomicTypeQName = xsQName "anyAtomicType"
  val untypedQName = xsQName "untyped"
  val untypedAtomicQName = xsQName "untypedAtomic"
  val errorTypeQName = xsQName "error"

  fun isBuiltinListName (loc : string) : XmlName.qname option =
    case loc of
      "NMTOKENS" => SOME (xsQName "NMTOKEN")
    | "IDREFS" => SOME (xsQName "IDREF")
    | "ENTITIES" => SOME (xsQName "ENTITY")
    | _ => NONE

  fun isBuiltinTypeQName (xsd1_0 : bool, q : XmlName.qname) : bool =
    if normUri (#uri q) <> SOME xsNs then false
    else
      let val loc = #localName q
      in
        if loc = "anyType" orelse loc = "anySimpleType"
           orelse loc = "NMTOKENS" orelse loc = "IDREFS" orelse loc = "ENTITIES"
           orelse loc = "untyped" orelse loc = "untypedAtomic"
        then true
        else if loc = "error" orelse loc = "dateTimeStamp"
                orelse loc = "yearMonthDuration" orelse loc = "dayTimeDuration"
                orelse loc = "anyAtomicType"
        then not xsd1_0
        else isSome (XdmAtomic.builtinFromName loc)
      end

  fun builtinTypeDef (xsd1_0 : bool, q : XmlName.qname) : type_def option =
    if normUri (#uri q) <> SOME xsNs then NONE
    else
      let val loc = #localName q
      in
        if loc = "anyType" orelse loc = "untyped" then
          let
            val wc : wildcard = {
              ns = NsAny,
              disallowedNames = [],
              disallowDefined = false,
              disallowDefinedSibling = false,
              processContents = PCLax,
              definedSiblings = []
            }
            val p = Particle {term = PWildcard wc, min = 0, max = Unbounded}
          in
            SOME (ComplexType {
              name = q,
              base = NONE,
              derivMethod = DerivRestriction,
              abstract = false,
              mixed = true,
              block = emptyDerivSet,
              final = emptyDerivSet,
              content = MixedContent {
                particle = p,
                openContent = OCNone,
                automaton = SOME (CMEmpty (OCInterleave wc))
              },
              attributes = [],
              anyAttribute = SOME wc,
              assertions = []
            })
          end
        else if loc = "anySimpleType" then
          SOME (SimpleType {
            name = anySimpleTypeQName,
            base = SOME anyTypeQName,
            variety = AnySimpleVariety,
            facets = emptyFacets,
            final = emptyDerivSet
          })
        else if loc = "error" then
          if xsd1_0 then NONE
          else
            SOME (SimpleType {
              name = errorTypeQName,
              base = SOME anySimpleTypeQName,
              variety = ErrorVariety,
              facets = emptyFacets,
              final = emptyDerivSet
            })
        else
          case isBuiltinListName loc of
            SOME itemQ =>
              SOME (SimpleType {
                name = q,
                base = SOME anySimpleTypeQName,
                variety = ListVariety itemQ,
                facets = {
                  length = NONE,
                  minLength = SOME (1, false),
                  maxLength = NONE,
                  whiteSpace = SOME (WsCollapse, true),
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
                final = emptyDerivSet
              })
          | NONE =>
              if xsd1_0 andalso (loc = "dateTimeStamp" orelse loc = "yearMonthDuration"
                                 orelse loc = "dayTimeDuration" orelse loc = "anyAtomicType")
              then NONE
              else
                case XdmAtomic.builtinFromName loc of
                  SOME bt =>
                    let
                      val ws =
                        case bt of
                          XdmAtomic.String => SOME (WsPreserve, false)
                        | XdmAtomic.UntypedAtomic => SOME (WsPreserve, false)
                        | XdmAtomic.NormalizedString => SOME (WsReplace, false)
                        | _ => SOME (WsCollapse, true)
                      val tz =
                        if bt = XdmAtomic.DateTimeStamp then SOME (TzRequired, true)
                        else NONE
                    in
                      SOME (SimpleType {
                        name = q,
                        base = SOME anySimpleTypeQName,
                        variety = AtomicVariety bt,
                        facets = {
                          length = NONE,
                          minLength = NONE,
                          maxLength = NONE,
                          whiteSpace = ws,
                          maxInclusive = NONE,
                          maxExclusive = NONE,
                          minInclusive = NONE,
                          minExclusive = NONE,
                          totalDigits = NONE,
                          fractionDigits = NONE,
                          explicitTimezone = tz,
                          patternGroups = [],
                          enumSteps = [],
                          assertions = []
                        },
                        final = emptyDerivSet
                      })
                    end
                | NONE => NONE
      end

  fun lookupType (s : schema, q : XmlName.qname) : type_def option =
    case qFind (#types s, q) of
      SOME td => SOME td
    | NONE => builtinTypeDef (#xsd1_0 s, q)

  fun lookupGlobalElem (s : schema, q : XmlName.qname) : elem_decl option =
    qFind (#elements s, q)

  fun lookupGlobalAttr (s : schema, q : XmlName.qname) : attr_decl option =
    qFind (#attributes s, q)

  (* ---- Type hierarchy query ---- *)

  fun builtinSubtype (sub : XmlName.qname, sup : XmlName.qname) : bool =
    if qnameEq (sub, sup) then true
    else if qnameEq (sup, anyTypeQName) then true
    else if qnameEq (sub, errorTypeQName) then true
    else if qnameEq (sup, anySimpleTypeQName) then
      not (qnameEq (sub, anyTypeQName) orelse qnameEq (sub, untypedQName))
    else
      case (normUri (#uri sub), normUri (#uri sup)) of
        (SOME u1, SOME u2) =>
          if u1 = xsNs andalso u2 = xsNs then
            (case (XdmAtomic.builtinFromName (#localName sub),
                   XdmAtomic.builtinFromName (#localName sup)) of
               (SOME b1, SOME b2) => XdmAtomic.isSubtypeOf (b1, b2)
             | _ => false)
          else false
      | _ => false

  fun isSubtype (s : schema, sub : XmlName.qname, sup : XmlName.qname) : bool =
    let
      fun walk (cur : XmlName.qname, visited : XmlName.qname list) : bool =
        if qnameEq (cur, sup) then true
        else if qnameEq (sup, anyTypeQName) then true
        else if List.exists (fn v => qnameEq (v, cur)) visited then false
        else if builtinSubtype (cur, sup) then true
        else
          case qFind (#types s, cur) of
            NONE => false
          | SOME (SimpleType st) =>
              if qnameEq (sup, anySimpleTypeQName) then true
              else
                (case #base st of
                   SOME b => walk (b, cur :: visited)
                 | NONE =>
                     (case #variety st of
                        AtomicVariety bt =>
                          walk (xsQName (XdmAtomic.builtinName bt), cur :: visited)
                      | _ => false))
          | SOME (ComplexType ct) =>
              (case #base ct of
                 SOME b => walk (b, cur :: visited)
               | NONE => false)
    in
      walk (sub, [])
    end

  (* Check whether deriving sub from sup uses any blocked derivation method. *)
  fun isDerivationBlocked (s : schema, sub : XmlName.qname, sup : XmlName.qname,
                           block : deriv_set) : bool =
    let
      fun walk (cur : XmlName.qname, visited : XmlName.qname list) : bool =
        if qnameEq (cur, sup) then false
        else if List.exists (fn v => qnameEq (v, cur)) visited then true
        else
          case qFind (#types s, cur) of
            NONE =>
              (* Built-in atomic restriction step *)
              if builtinSubtype (cur, sup) then #restriction block
              else true
          | SOME (SimpleType st) =>
              if #restriction block then true
              else
                (case #base st of
                   SOME b => walk (b, cur :: visited)
                 | NONE =>
                     (case #variety st of
                        AtomicVariety bt =>
                          walk (xsQName (XdmAtomic.builtinName bt), cur :: visited)
                      | _ => not (qnameEq (sup, anySimpleTypeQName) orelse qnameEq (sup, anyTypeQName))))
          | SOME (ComplexType ct) =>
              let
                val stepBlocked =
                  case #derivMethod ct of
                    DerivExtension => #extension block
                  | DerivRestriction => #restriction block
              in
                if stepBlocked then true
                else
                  case #base ct of
                    SOME b => walk (b, cur :: visited)
                  | NONE => not (qnameEq (sup, anyTypeQName))
              end
    in
      walk (sub, [])
    end

  fun isIdType (s : schema, q : XmlName.qname) : bool =
    isSubtype (s, q, xsQName "ID")

  fun isIdrefType (s : schema, q : XmlName.qname) : bool =
    isSubtype (s, q, xsQName "IDREF") orelse isSubtype (s, q, xsQName "IDREFS")
end
