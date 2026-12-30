(* Internal ITU-T X.680-X.683 ASN.1 module parser and shared AST definitions. *)
structure Asn1SchemaParse =
struct
  structure L = Asn1SchemaLex

  datatype default_tags =
      ExplicitTags
    | ImplicitTags
    | AutomaticTags

  datatype endpoint =
      EpMin
    | EpMax
    | EpValue of Asn1.value

  datatype constraint =
      CSingleValue of Asn1.value
    | CValueRange of {low : endpoint, lowOpen : bool, high : endpoint, highOpen : bool}
    | CSize of constraint
    | CFrom of constraint
    | CContainedSubtype of string
    | CPattern of string
    | CInnerType of (string * component_presence * constraint option) list
    | CTable of {objectSet : string, relation : string list}
    | CUnion of constraint list
    | CIntersection of constraint list
    | CExcept of constraint * constraint
    | CExtensible of {root : constraint, extension : constraint option}

  and component_presence = Present | Absent | OptionalPresence

  type named_num = {name : string, value : IntInf.int}

  type 't component_data = {
    name : string,
    typ : 't,
    optional : bool,
    defaultVal : Asn1.value option,
    extensionGroup : int option
  }

  type 't choice_alt_data = {
    name : string,
    typ : 't,
    extensionGroup : int option
  }

  datatype asn_type =
      TBoolean
    | TInteger of {named : named_num list}
    | TEnumerated of {root : named_num list, extensible : bool, extensions : named_num list}
    | TBitString of {named : named_num list}
    | TOctetString
    | TNull
    | TOid
    | TRelOid
    | TReal
    | TString of Asn1Tag.tag
    | TUtcTime
    | TGeneralizedTime
    | TTime
    | TDate
    | TTimeOfDay
    | TDateTime
    | TDuration
    | TAny of {definedBy : string option}
    | TOpenType of {className : string, fieldName : string}
    | TSequence of {components : asn_type component_data list, extensible : bool}
    | TSet of {components : asn_type component_data list, extensible : bool}
    | TSequenceOf of {elemName : string option, elemType : asn_type}
    | TSetOf of {elemName : string option, elemType : asn_type}
    | TChoice of {alternatives : asn_type choice_alt_data list, extensible : bool}
    | TTagged of {tagClass : Asn1Tag.tag_class, number : IntInf.int, mode : Asn1Tag.tag_mode option, inner : asn_type}
    | TConstrained of {base : asn_type, constraints : constraint list}
    | TRef of {moduleName : string option, typeName : string, actualParams : asn_type list}
    | TSelection of {fieldName : string, choiceType : asn_type}

  type component = asn_type component_data
  type choice_alt = asn_type choice_alt_data

  datatype class_field =
      TypeField of {name : string, optional : bool, defaultType : asn_type option}
    | FixedTypeValueField of {name : string, typ : asn_type, unique : bool, optional : bool}
    | VariableTypeValueField of {name : string, typeField : string, optional : bool}
    | ObjectSetField of {name : string, className : string, optional : bool}

  datatype assignment =
      TypeAssign of {name : string, params : string list, typ : asn_type, span : Asn1Pos.span}
    | ValueAssign of {name : string, typ : asn_type, value : Asn1.value, span : Asn1Pos.span}
    | ClassAssign of {name : string, fields : class_field list, span : Asn1Pos.span}
    | ObjectAssign of {name : string, className : string, bindings : (string * object_entry) list, span : Asn1Pos.span}
    | ObjectSetAssign of {name : string, className : string, objects : string list, extensible : bool, span : Asn1Pos.span}

  and object_entry =
      ObjType of asn_type
    | ObjValue of Asn1.value

  type import_group = {
    symbols : string list,
    fromModule : string,
    fromOid : Asn1Oid.oid option
  }

  type module_ast = {
    name : string,
    oid : Asn1Oid.oid option,
    defaultTags : default_tags,
    extensibilityImplied : bool,
    exports : string list option,
    imports : import_group list,
    assignments : assignment list,
    span : Asn1Pos.span
  }

  type parser = {
    cfg : Asn1Config.config,
    toks : L.token vector,
    pos : int ref,
    depth : int ref
  }

  fun curTok (p : parser) =
    let val i = !(#pos p)
    in
      if i < Vector.length (#toks p) then Vector.sub (#toks p, i)
      else Vector.sub (#toks p, Vector.length (#toks p) - 1)
    end

  fun peekAt (p : parser, delta) =
    let val i = !(#pos p) + delta
    in
      if i >= 0 andalso i < Vector.length (#toks p) then Vector.sub (#toks p, i)
      else Vector.sub (#toks p, Vector.length (#toks p) - 1)
    end

  fun advance (p : parser) =
    let val t = curTok p
    in
      if !(#pos p) + 1 < Vector.length (#toks p) then #pos p := !(#pos p) + 1 else ();
      t
    end

  fun prevTok (p : parser) =
    let val i = !(#pos p) - 1
    in
      if i >= 0 andalso i < Vector.length (#toks p) then Vector.sub (#toks p, i)
      else curTok p
    end

  fun tokSpan (p : parser, t : L.token) : Asn1Pos.span = {
    source = Asn1Config.sourceNameOf (#cfg p),
    startPos = {byteOffset = IntInf.fromInt (#startOff t), bitOffset = 0, line = #line t, column = #col t},
    endPos = {byteOffset = IntInf.fromInt (#endOff t), bitOffset = 0, line = #line t, column = #col t + (#endOff t - #startOff t)}
  }

  fun spanBetween (p : parser, t1 : L.token, t2 : L.token) : Asn1Pos.span = {
    source = Asn1Config.sourceNameOf (#cfg p),
    startPos = {byteOffset = IntInf.fromInt (#startOff t1), bitOffset = 0, line = #line t1, column = #col t1},
    endPos = {byteOffset = IntInf.fromInt (#endOff t2), bitOffset = 0, line = #line t2, column = #col t2}
  }

  fun parseFail (p : parser, msg) =
    let val t = curTok p
    in
      raise Asn1Pos.Asn1Error {
        category = Asn1Pos.Schema, code = "E_SCHEMA_PARSE", message = msg,
        span = tokSpan (p, t), context = NONE
      }
    end

  fun enterDepth (p : parser) =
    let
      val d = !(#depth p) + 1
      val () = #depth p := d
    in
      case #maxDepth (Asn1Config.limitsOf (#cfg p)) of
          SOME lim =>
            if d > lim then
              raise Asn1Pos.Asn1Error {
                category = Asn1Pos.Limit, code = "E_MAX_DEPTH",
                message = "ASN.1 schema nesting exceeds maxDepth",
                span = tokSpan (p, curTok p), context = NONE
              }
            else ()
        | NONE => ()
    end

  fun leaveDepth (p : parser) = #depth p := Int.max (0, !(#depth p) - 1)

  fun isKw (p, kw) =
    case #kind (curTok p) of
        L.KIdent s => s = kw
      | _ => false

  fun eatKw (p, kw) =
    if isKw (p, kw) then (ignore (advance p); true) else false

  fun expectKw (p, kw) =
    if eatKw (p, kw) then ()
    else parseFail (p, "expected keyword '" ^ kw ^ "'")

  fun isKind (p, k) =
    case (#kind (curTok p), k) of
        (L.KAssign, L.KAssign) => true
      | (L.KEllipsis, L.KEllipsis) => true
      | (L.KRange, L.KRange) => true
      | (L.KExtOpen, L.KExtOpen) => true
      | (L.KExtClose, L.KExtClose) => true
      | (L.KLBrace, L.KLBrace) => true
      | (L.KRBrace, L.KRBrace) => true
      | (L.KLParen, L.KLParen) => true
      | (L.KRParen, L.KRParen) => true
      | (L.KLBrack, L.KLBrack) => true
      | (L.KRBrack, L.KRBrack) => true
      | (L.KComma, L.KComma) => true
      | (L.KSemi, L.KSemi) => true
      | (L.KColon, L.KColon) => true
      | (L.KDot, L.KDot) => true
      | (L.KBar, L.KBar) => true
      | (L.KCaret, L.KCaret) => true
      | (L.KBang, L.KBang) => true
      | (L.KAt, L.KAt) => true
      | (L.KLt, L.KLt) => true
      | (L.KGt, L.KGt) => true
      | (L.KEof, L.KEof) => true
      | _ => false

  fun eatKind (p, k) = if isKind (p, k) then (ignore (advance p); true) else false

  fun expectKind (p, k, desc) =
    if eatKind (p, k) then ()
    else parseFail (p, "expected " ^ desc)

  fun expectIdent p =
    case #kind (curTok p) of
        L.KIdent s => (ignore (advance p); s)
      | _ => parseFail (p, "expected identifier")

  fun isUpperStart s = size s > 0 andalso let val c = String.sub (s, 0) in c >= #"A" andalso c <= #"Z" end
  fun isLowerStart s = size s > 0 andalso let val c = String.sub (s, 0) in c >= #"a" andalso c <= #"z" end

  fun wellKnownRootArc name =
    case name of
        "itu-t" => SOME (IntInf.fromInt 0)
      | "ccitt" => SOME (IntInf.fromInt 0)
      | "iso" => SOME (IntInf.fromInt 1)
      | "joint-iso-itu-t" => SOME (IntInf.fromInt 2)
      | "joint-iso-ccitt" => SOME (IntInf.fromInt 2)
      | _ => NONE

  (* Skip balanced `{ ... }` or `( ... )` when ignoring complex `WITH SYNTAX` or `CONSTRAINED BY`. *)
  fun skipBalanced (p, openK, closeK) =
    let
      fun loop depth =
        if isKind (p, L.KEof) then parseFail (p, "unterminated delimited block")
        else if eatKind (p, openK) then loop (depth + 1)
        else if eatKind (p, closeK) then
          if depth <= 1 then () else loop (depth - 1)
        else (ignore (advance p); loop depth)
    in
      expectKind (p, openK, "opening delimiter");
      loop 1
    end

  (* Parse OID value `{ iso(1) member-body(2) 840 ... }` if all arcs are numeric/named;
     returns `SOME oid` when concrete, or `NONE` if it uses value references like `{ id-pkix 1 }`. *)
  fun parseOidBraceOpt p =
    let
      val () = expectKind (p, L.KLBrace, "'{'")
      fun loop acc allConcrete =
        if eatKind (p, L.KRBrace) then
          if allConcrete andalso length acc >= 2 then
            ((SOME (Asn1Oid.fromIntInfs (List.rev acc))) handle Asn1Pos.Asn1Error _ => NONE)
          else NONE
        else if isKind (p, L.KEof) then parseFail (p, "unterminated OID '{'")
        else
          case #kind (curTok p) of
              L.KInt k => (ignore (advance p); loop (k :: acc) allConcrete)
            | L.KIdent nm =>
                (ignore (advance p);
                 if eatKind (p, L.KLParen) then
                   let
                     val numOpt =
                       case #kind (curTok p) of
                           L.KInt k => (ignore (advance p); SOME k)
                         | L.KIdent _ => (ignore (advance p); NONE)
                         | _ => parseFail (p, "expected integer inside OID arc '(...)'")
                     val () = expectKind (p, L.KRParen, "')'")
                   in
                     case numOpt of
                         SOME k => loop (k :: acc) allConcrete
                       | NONE => loop acc false
                   end
                 else
                   case (null acc, wellKnownRootArc nm) of
                       (true, SOME k) => loop (k :: acc) allConcrete
                     | _ => loop acc false)
            | _ => (ignore (advance p); loop acc false)
    in
      loop [] true
    end

  (* Parse a generic ASN.1 value inside schema (value assignment, DEFAULT, constraint endpoint). *)
  fun parseValue p : Asn1.value =
    let
      val () = enterDepth p
      val res =
        case #kind (curTok p) of
            L.KIdent "TRUE" => (ignore (advance p); Asn1.Bool true)
          | L.KIdent "FALSE" => (ignore (advance p); Asn1.Bool false)
          | L.KIdent "NULL" => (ignore (advance p); Asn1.Null)
          | L.KIdent "PLUS-INFINITY" => (ignore (advance p); Asn1.Real Asn1.RealPosInf)
          | L.KIdent "MINUS-INFINITY" => (ignore (advance p); Asn1.Real Asn1.RealNegInf)
          | L.KIdent "NOT-A-NUMBER" => (ignore (advance p); Asn1.Real Asn1.RealNaN)
          | L.KInt k => (ignore (advance p); Asn1.Integer k)
          | L.KReal s => (ignore (advance p); Asn1.Real (Asn1.RealDecimal s))
          | L.KString s => (ignore (advance p); Asn1.Utf8String s)
          | L.KBitStr bs => (ignore (advance p); Asn1.BitString bs)
          | L.KHexStr bv => (ignore (advance p); Asn1.OctetString bv)
          | L.KLBrace => parseBraceValue p
          | L.KIdent nm =>
              (ignore (advance p);
               if eatKind (p, L.KColon) then
                 (* Choice value `alt : inner` *)
                 parseValue p
               else if eatKind (p, L.KDot) then
                 let val sym = expectIdent p
                 in Asn1.Utf8String ("$REF:" ^ nm ^ "." ^ sym) end
               else
                 (* Symbolic value reference / enum / named int identifier *)
                 Asn1.Utf8String ("$REF:" ^ nm))
          | _ => parseFail (p, "expected ASN.1 value")
      val () = leaveDepth p
    in res end

  and parseBraceValue p =
    let
      val savedPos = !(#pos p)
      val oidOpt =
        let
          val () = expectKind (p, L.KLBrace, "'{'")
          fun scanOid acc hasComma =
            if eatKind (p, L.KRBrace) then
              if not hasComma andalso length acc >= 2 then
                ((SOME (Asn1.Oid (Asn1Oid.fromIntInfs (List.rev acc))))
                 handle Asn1Pos.Asn1Error _ => NONE)
              else NONE
            else if isKind (p, L.KComma) orelse isKind (p, L.KEof) then NONE
            else
              case #kind (curTok p) of
                  L.KInt k => (ignore (advance p); scanOid (k :: acc) hasComma)
                | L.KIdent nm =>
                    (ignore (advance p);
                     if eatKind (p, L.KLParen) then
                       (case #kind (curTok p) of
                            L.KInt k =>
                              (ignore (advance p);
                               if eatKind (p, L.KRParen) then scanOid (k :: acc) hasComma
                               else NONE)
                          | _ => NONE)
                     else
                       case (null acc, wellKnownRootArc nm) of
                           (true, SOME k) => scanOid (k :: acc) hasComma
                         | _ => NONE)
                | _ => NONE
        in scanOid [] false end
    in
      case oidOpt of
          SOME v => v
        | NONE =>
            let
              val () = #pos p := savedPos
              val () = expectKind (p, L.KLBrace, "'{'")
            in
              if eatKind (p, L.KRBrace) then Asn1.Sequence []
              else
                let
                  (* Could be `{ id-pkix 1 }`, `{ a 1, b 2 }`, or `{ bit0, bit2 }` *)
                  fun loop acc =
                    let
                      val elem =
                        case (#kind (curTok p), #kind (peekAt (p, 1))) of
                            (L.KIdent nm, L.KLParen) =>
                              (ignore (advance p); ignore (advance p);
                               let val v = parseValue p
                                   val () = expectKind (p, L.KRParen, "')'")
                               in v end)
                          | (L.KIdent nm, nextK) =>
                              (case nextK of
                                   L.KComma => (ignore (advance p); Asn1.Utf8String ("$REF:" ^ nm))
                                 | L.KBar => (ignore (advance p); Asn1.Utf8String ("$REF:" ^ nm))
                                 | L.KRBrace => (ignore (advance p); Asn1.Utf8String ("$REF:" ^ nm))
                                 | L.KColon => (ignore (advance p); ignore (advance p); parseValue p)
                                 | L.KInt _ =>
                                     (* Could be `{ field 5, ... }` or `{ baseOid 1 2 }` *)
                                     (ignore (advance p);
                                      let val v = parseValue p
                                      in
                                        if isKind (p, L.KComma) orelse isKind (p, L.KRBrace) then v
                                        else Asn1.Sequence [Asn1.Utf8String ("$REF:" ^ nm), v]
                                      end)
                                 | _ => (ignore (advance p); parseValue p))
                          | _ => parseValue p
                    in
                      if eatKind (p, L.KComma) orelse eatKind (p, L.KBar) orelse eatKind (p, L.KRange) orelse eatKind (p, L.KEllipsis) then
                        if eatKind (p, L.KRBrace) then Asn1.Sequence (List.rev (elem :: acc))
                        else loop (elem :: acc)
                      else if eatKind (p, L.KRBrace) then Asn1.Sequence (List.rev (elem :: acc))
                      else loop (elem :: acc)
                    end
                in
                  loop []
                end
            end
    end

  fun parseNamedNumbers p : named_num list * bool * named_num list =
    let
      val () = expectKind (p, L.KLBrace, "'{'")
      fun loop (rootRev, ext, extRev) =
        if eatKind (p, L.KRBrace) then (List.rev rootRev, ext, List.rev extRev)
        else if eatKind (p, L.KEllipsis) then
          let
            val () = if eatKind (p, L.KBang) then ignore (parseValue p) else ()
            val _ = eatKind (p, L.KComma)
          in loop (rootRev, true, extRev) end
        else
          let
            val nm = expectIdent p
            val v =
              if eatKind (p, L.KLParen) then
                let
                  val k =
                    case #kind (curTok p) of
                        L.KInt n => (ignore (advance p); n)
                      | L.KIdent _ => (ignore (advance p); IntInf.fromInt 0)
                      | _ => parseFail (p, "expected integer in named number")
                  val () = expectKind (p, L.KRParen, "')'")
                in k end
              else
                (* Unnumbered ENUMERATED identifier gets sequential index *)
                let
                  val prevList = if ext then extRev else rootRev
                  val nextIdx =
                    case prevList of
                        [] => if ext andalso not (null rootRev) then
                                IntInf.+ (#value (hd rootRev), IntInf.fromInt 1)
                              else IntInf.fromInt 0
                      | ({value, ...} :: _) => IntInf.+ (value, IntInf.fromInt 1)
                in nextIdx end
            val item : named_num = {name = nm, value = v}
            val _ = eatKind (p, L.KComma)
          in
            if ext then loop (rootRev, true, item :: extRev)
            else loop (item :: rootRev, false, extRev)
          end
    in
      loop ([], false, [])
    end

  (* ---- Subtype Constraints (ITU-T X.680 sections 49-51 & X.682) ---- *)

  fun parseConstraintList p : constraint list =
    let
      fun loop acc =
        if isKind (p, L.KLParen) then
          let
            val () = ignore (advance p)
            val c = parseConstraint p
            val () = expectKind (p, L.KRParen, "')'")
          in loop (c :: acc) end
        else List.rev acc
    in
      loop []
    end

  and parseConstraint p : constraint =
    let
      val () = enterDepth p
      val root = parseUnionConstraint p
      val res =
        if eatKind (p, L.KComma) then
          if eatKind (p, L.KEllipsis) then
            let
              val () = if eatKind (p, L.KBang) then ignore (parseValue p) else ()
              val extOpt =
                if eatKind (p, L.KComma) then SOME (parseUnionConstraint p)
                else NONE
            in CExtensible {root = root, extension = extOpt} end
          else root
        else root
      val () = if eatKind (p, L.KBang) then ignore (parseValue p) else ()
      val () = leaveDepth p
    in res end

  and parseUnionConstraint p =
    let
      val first = parseInterConstraint p
      fun loop acc =
        if eatKind (p, L.KBar) orelse eatKw (p, "UNION") then
          loop (parseInterConstraint p :: acc)
        else
          case acc of
              [single] => single
            | _ => CUnion (List.rev acc)
    in
      loop [first]
    end

  and parseInterConstraint p =
    let
      val first = parseExceptConstraint p
      fun loop acc =
        if eatKind (p, L.KCaret) orelse eatKw (p, "INTERSECTION") then
          loop (parseExceptConstraint p :: acc)
        else
          case acc of
              [single] => single
            | _ => CIntersection (List.rev acc)
    in
      loop [first]
    end

  and parseExceptConstraint p =
    let
      val base = parseAtomConstraint p
    in
      if eatKw (p, "EXCEPT") then CExcept (base, parseAtomConstraint p)
      else base
    end

  and parseEndpoint p =
    if eatKw (p, "MIN") then EpMin
    else if eatKw (p, "MAX") then EpMax
    else EpValue (parseValue p)

  and parseAtomConstraint p : constraint =
    if eatKind (p, L.KLParen) then
      let
        val c = parseConstraint p
        val () = expectKind (p, L.KRParen, "')'")
      in c end
    else if eatKw (p, "SIZE") then
      let
        val () = expectKind (p, L.KLParen, "'(' after SIZE")
        val inner = parseConstraint p
        val () = expectKind (p, L.KRParen, "')' after SIZE")
      in CSize inner end
    else if eatKw (p, "FROM") then
      let
        val () = expectKind (p, L.KLParen, "'(' after FROM")
        val inner = parseConstraint p
        val () = expectKind (p, L.KRParen, "')' after FROM")
      in CFrom inner end
    else if eatKw (p, "INCLUDES") then
      CContainedSubtype (expectIdent p)
    else if eatKw (p, "PATTERN") then
      (case #kind (curTok p) of
           L.KString s => (ignore (advance p); CPattern s)
         | L.KIdent s => (ignore (advance p); CPattern ("$REF:" ^ s))
         | _ => parseFail (p, "expected string pattern after PATTERN"))
    else if eatKw (p, "WITH") then
      if eatKw (p, "COMPONENT") then
        let
          val () = expectKind (p, L.KLParen, "'(' after WITH COMPONENT")
          val c = parseConstraint p
          val () = expectKind (p, L.KRParen, "')'")
        in CInnerType [("*", Present, SOME c)] end
      else if eatKw (p, "COMPONENTS") then
        let
          val () = expectKind (p, L.KLBrace, "'{' after WITH COMPONENTS")
          val _ = eatKind (p, L.KEllipsis)
          val _ = eatKind (p, L.KComma)
          fun loop acc =
            if eatKind (p, L.KRBrace) then CInnerType (List.rev acc)
            else
              let
                val fnm = expectIdent p
                val subC =
                  if isKind (p, L.KLParen) then
                    (ignore (advance p);
                     let val c = parseConstraint p
                         val () = expectKind (p, L.KRParen, "')'")
                     in SOME c end)
                  else NONE
                val pres =
                  if eatKw (p, "PRESENT") then Present
                  else if eatKw (p, "ABSENT") then Absent
                  else if eatKw (p, "OPTIONAL") then OptionalPresence
                  else OptionalPresence
                val _ = eatKind (p, L.KComma)
              in loop ((fnm, pres, subC) :: acc) end
        in loop [] end
      else parseFail (p, "expected COMPONENT or COMPONENTS after WITH")
    else if eatKw (p, "CONTAINING") then
      let
        val _ = parseType p
        val () =
          if eatKw (p, "ENCODED") then (expectKw (p, "BY"); ignore (parseValue p))
          else ()
      in CContainedSubtype "CONTAINING" end
    else if eatKw (p, "CONSTRAINED") then
      (expectKw (p, "BY"); skipBalanced (p, L.KLBrace, L.KRBrace); CContainedSubtype "CONSTRAINED-BY")
    else if eatKw (p, "ALL") then
      (expectKw (p, "EXCEPT"); CExcept (CValueRange {low = EpMin, lowOpen = false, high = EpMax, highOpen = false}, parseAtomConstraint p))
    else if isKind (p, L.KLBrace) andalso
            (case #kind (peekAt (p, 1)) of L.KIdent _ => true | _ => false) then
      (* Table constraint `({ObjectSet})` or `({ObjectSet}{@field1, @field2})` *)
      let
        val () = ignore (advance p)
        val objSet = expectIdent p
        val () = if eatKind (p, L.KDot) then ignore (expectIdent p) else ()
        val () = expectKind (p, L.KRBrace, "'}' in table constraint")
        val rels =
          if eatKind (p, L.KLBrace) then
            let
              fun scanRel acc =
                if eatKind (p, L.KRBrace) then List.rev acc
                else
                  let
                    val _ = eatKind (p, L.KAt)
                    val _ = eatKind (p, L.KDot)
                    val f = expectIdent p
                    val _ = eatKind (p, L.KComma)
                  in scanRel (f :: acc) end
            in scanRel [] end
          else []
      in
        CTable {objectSet = objSet, relation = rels}
      end
    else
      (* Value or range: `low [<] .. [<] high` *)
      let
        val low = parseEndpoint p
        val lowOpen = eatKind (p, L.KLt)
      in
        if eatKind (p, L.KRange) then
          let
            val highOpen = eatKind (p, L.KLt)
            val high = parseEndpoint p
          in
            CValueRange {low = low, lowOpen = lowOpen, high = high, highOpen = highOpen}
          end
        else
          case low of
              EpValue v => CSingleValue v
            | _ => CValueRange {low = low, lowOpen = false, high = low, highOpen = false}
      end

  (* ---- Types ---- *)

  and parseType p : asn_type =
    let
      val () = enterDepth p
      val base = parseBaseType p
      val cs = parseConstraintList p
      val res = if null cs then base else TConstrained {base = base, constraints = cs}
      val () = leaveDepth p
    in res end

  and parseBaseType p : asn_type =
    if isKind (p, L.KLBrack) then
      (* Tagged type `[CLASS n] [EXPLICIT|IMPLICIT] Type` *)
      let
        val () = ignore (advance p)
        val cls =
          if eatKw (p, "UNIVERSAL") then Asn1Tag.Universal
          else if eatKw (p, "APPLICATION") then Asn1Tag.Application
          else if eatKw (p, "PRIVATE") then Asn1Tag.Private
          else Asn1Tag.Context
        val num =
          case #kind (curTok p) of
              L.KInt n =>
                if IntInf.< (n, IntInf.fromInt 0) then parseFail (p, "tag number must be non-negative")
                else (ignore (advance p); n)
            | L.KIdent _ => (ignore (advance p); IntInf.fromInt 0)
            | _ => parseFail (p, "expected tag number inside '[...]'")
        val () = expectKind (p, L.KRBrack, "']'")
        val mode =
          if eatKw (p, "EXPLICIT") then SOME Asn1Tag.Explicit
          else if eatKw (p, "IMPLICIT") then SOME Asn1Tag.Implicit
          else NONE
        val inner = parseType p
      in
        TTagged {tagClass = cls, number = num, mode = mode, inner = inner}
      end
    else if eatKw (p, "BOOLEAN") then TBoolean
    else if eatKw (p, "INTEGER") then
      if isKind (p, L.KLBrace) then
        let val (named, _, _) = parseNamedNumbers p
        in TInteger {named = named} end
      else TInteger {named = []}
    else if eatKw (p, "ENUMERATED") then
      let val (root, ext, exts) = parseNamedNumbers p
      in TEnumerated {root = root, extensible = ext, extensions = exts} end
    else if eatKw (p, "BIT") then
      (expectKw (p, "STRING");
       if isKind (p, L.KLBrace) then
         let val (named, _, _) = parseNamedNumbers p
         in TBitString {named = named} end
       else TBitString {named = []})
    else if eatKw (p, "OCTET") then (expectKw (p, "STRING"); TOctetString)
    else if eatKw (p, "NULL") then TNull
    else if eatKw (p, "OBJECT") then
      if eatKw (p, "IDENTIFIER") then TOid
      else parseFail (p, "expected IDENTIFIER after OBJECT")
    else if eatKw (p, "RELATIVE-OID") then TRelOid
    else if eatKw (p, "REAL") then TReal
    else if eatKw (p, "UTF8String") then TString Asn1Tag.utf8StringTag
    else if eatKw (p, "NumericString") then TString Asn1Tag.numericStringTag
    else if eatKw (p, "PrintableString") then TString Asn1Tag.printableStringTag
    else if eatKw (p, "TeletexString") orelse eatKw (p, "T61String") then TString Asn1Tag.teletexStringTag
    else if eatKw (p, "VideotexString") then TString Asn1Tag.videotexStringTag
    else if eatKw (p, "IA5String") then TString Asn1Tag.ia5StringTag
    else if eatKw (p, "GraphicString") then TString Asn1Tag.graphicStringTag
    else if eatKw (p, "VisibleString") orelse eatKw (p, "ISO646String") then TString Asn1Tag.visibleStringTag
    else if eatKw (p, "GeneralString") then TString Asn1Tag.generalStringTag
    else if eatKw (p, "UniversalString") then TString Asn1Tag.universalStringTag
    else if eatKw (p, "BMPString") then TString Asn1Tag.bmpStringTag
    else if eatKw (p, "ObjectDescriptor") then TString Asn1Tag.objectDescriptorTag
    else if eatKw (p, "UTCTime") then TUtcTime
    else if eatKw (p, "GeneralizedTime") then TGeneralizedTime
    else if eatKw (p, "TIME") then TTime
    else if eatKw (p, "DATE") then TDate
    else if eatKw (p, "TIME-OF-DAY") then TTimeOfDay
    else if eatKw (p, "DATE-TIME") then TDateTime
    else if eatKw (p, "DURATION") then TDuration
    else if eatKw (p, "EXTERNAL") then TString Asn1Tag.externalTag
    else if eatKw (p, "ANY") then
      if eatKw (p, "DEFINED") then
        (expectKw (p, "BY"); TAny {definedBy = SOME (expectIdent p)})
      else TAny {definedBy = NONE}
    else if eatKw (p, "SEQUENCE") then parseSeqOrSet (p, true)
    else if eatKw (p, "SET") then parseSeqOrSet (p, false)
    else if eatKw (p, "CHOICE") then parseChoice p
    else
      case #kind (curTok p) of
          L.KIdent nm =>
            (ignore (advance p);
             if eatKind (p, L.KLt) then
               (* Selection type `fieldName < ChoiceType` *)
               TSelection {fieldName = nm, choiceType = parseType p}
             else if eatKind (p, L.KDot) then
               (case #kind (curTok p) of
                    L.KClassField fld =>
                      (ignore (advance p); TOpenType {className = nm, fieldName = fld})
                  | L.KIdent tnm =>
                      (ignore (advance p);
                       let val actuals = parseActualParams p
                       in TRef {moduleName = SOME nm, typeName = tnm, actualParams = actuals} end)
                  | _ => parseFail (p, "expected type or &Field after '.'"))
             else
               let val actuals = parseActualParams p
               in TRef {moduleName = NONE, typeName = nm, actualParams = actuals} end)
        | _ => parseFail (p, "expected ASN.1 type")

  and parseActualParams p =
    if eatKind (p, L.KLBrace) then
      let
        fun loop acc =
          if eatKind (p, L.KRBrace) then List.rev acc
          else
            let
              (* Actual parameter may be a type, object-set `{...}`, or value. *)
              val t =
                case #kind (curTok p) of
                    L.KLBrace => (skipBalanced (p, L.KLBrace, L.KRBrace); TNull)
                  | L.KIdent s =>
                      if isUpperStart s then parseType p
                      else (ignore (parseValue p); TNull)
                  | L.KLBrack => parseType p
                  | _ => (ignore (parseValue p); TNull)
              val _ = eatKind (p, L.KComma)
            in loop (t :: acc) end
      in loop [] end
    else []

  and parseSeqOrSet (p, isSeq) =
    let
      (* Check for `SEQUENCE SIZE (...) OF` or `SEQUENCE (SIZE (...)) OF` or `SEQUENCE OF` *)
      val preConstraints =
        if eatKw (p, "SIZE") then
          let
            val () = expectKind (p, L.KLParen, "'(' after SIZE")
            val c = parseConstraint p
            val () = expectKind (p, L.KRParen, "')'")
          in [CSize c] end
        else if isKind (p, L.KLParen) then parseConstraintList p
        else []
    in
      if eatKw (p, "OF") then
        let
          (* Optional element identifier `SEQUENCE OF item ItemType` *)
          val elemName =
            case (#kind (curTok p), #kind (peekAt (p, 1))) of
                (L.KIdent s, L.KIdent _) => if isLowerStart s then (ignore (advance p); SOME s) else NONE
              | (L.KIdent s, L.KLBrack) => if isLowerStart s then (ignore (advance p); SOME s) else NONE
              | _ => NONE
          val elemTy = parseType p
          val base = if isSeq then TSequenceOf {elemName = elemName, elemType = elemTy}
                     else TSetOf {elemName = elemName, elemType = elemTy}
        in
          if null preConstraints then base
          else TConstrained {base = base, constraints = preConstraints}
        end
      else
        let
          val () = expectKind (p, L.KLBrace, "'{' in SEQUENCE/SET")
          val (comps, ext) = parseComponentList p
          val base = if isSeq then TSequence {components = comps, extensible = ext}
                     else TSet {components = comps, extensible = ext}
        in
          if null preConstraints then base
          else TConstrained {base = base, constraints = preConstraints}
        end
    end

  and parseComponentList p : component list * bool =
    let
      fun loop (accRev, ext, inExt, extGrp) =
        if eatKind (p, L.KRBrace) then (List.rev accRev, ext)
        else if eatKind (p, L.KEllipsis) then
          let
            val () = if eatKind (p, L.KBang) then ignore (parseValue p) else ()
            val _ = eatKind (p, L.KComma)
            (* First `...` opens extensions; second `...` closes extensions (root list 2). *)
            val inExt' = not ext
          in loop (accRev, true, inExt', if ext then extGrp else 0) end
        else if eatKind (p, L.KExtOpen) then
          (* Extension addition group `[[ [version:] comp, ... ]]` *)
          let
            val () =
              case (#kind (curTok p), #kind (peekAt (p, 1))) of
                  (L.KInt _, L.KColon) => (ignore (advance p); ignore (advance p))
                | _ => ()
            val grpId = extGrp + 1
            fun readGroup gAcc =
              if eatKind (p, L.KExtClose) then gAcc
              else
                let
                  val c = parseOneComponent (p, SOME grpId)
                  val _ = eatKind (p, L.KComma)
                in readGroup (c :: gAcc) end
            val accRev' = readGroup accRev
            val _ = eatKind (p, L.KComma)
          in loop (accRev', true, true, grpId) end
        else
          let
            val (c, extGrp') =
              if inExt then (parseOneComponent (p, SOME (extGrp + 1)), extGrp + 1)
              else (parseOneComponent (p, NONE), extGrp)
            val _ = eatKind (p, L.KComma)
          in loop (c :: accRev, ext, inExt, extGrp') end
    in
      loop ([], false, false, 0)
    end

  and parseOneComponent (p, grpOpt) : component =
    if eatKw (p, "COMPONENTS") then
      (expectKw (p, "OF");
       let val ty = parseType p
       in {name = "$COMPONENTS_OF", typ = ty, optional = false, defaultVal = NONE, extensionGroup = grpOpt} end)
    else
      let
        (* Support legacy X.208 unnamed components (`SET { INTEGER, BOOLEAN }`) as well as named ones *)
        val (nm, ty) =
          case #kind (curTok p) of
              L.KIdent s =>
                if isLowerStart s then (ignore (advance p); (s, parseType p))
                else ("_unnamed", parseType p)
            | _ => ("_unnamed", parseType p)
        val (optFlag, defVal) =
          if eatKw (p, "OPTIONAL") then (true, NONE)
          else if eatKw (p, "DEFAULT") then (true, SOME (parseValue p))
          else (false, NONE)
      in
        {name = nm, typ = ty, optional = optFlag, defaultVal = defVal, extensionGroup = grpOpt}
      end

  and parseChoice p =
    let
      val () = expectKind (p, L.KLBrace, "'{' in CHOICE")
      fun parseAlt () =
        case #kind (curTok p) of
            L.KIdent s => if isLowerStart s then (ignore (advance p); (s, parseType p))
                          else ("_unnamed", parseType p)
          | _ => ("_unnamed", parseType p)
      fun loop (accRev, ext, inExt, extGrp) =
        if eatKind (p, L.KRBrace) then TChoice {alternatives = List.rev accRev, extensible = ext}
        else if eatKind (p, L.KEllipsis) then
          let
            val () = if eatKind (p, L.KBang) then ignore (parseValue p) else ()
            val _ = eatKind (p, L.KComma)
            val inExt' = not ext
          in loop (accRev, true, inExt', if ext then extGrp else 0) end
        else if eatKind (p, L.KExtOpen) then
          let
            val () =
              case (#kind (curTok p), #kind (peekAt (p, 1))) of
                  (L.KInt _, L.KColon) => (ignore (advance p); ignore (advance p))
                | _ => ()
            val grpId = extGrp + 1
            fun readG gAcc =
              if eatKind (p, L.KExtClose) then gAcc
              else
                let
                  val (nm, ty) = parseAlt ()
                  val _ = eatKind (p, L.KComma)
                in readG ({name = nm, typ = ty, extensionGroup = SOME grpId} :: gAcc) end
            val accRev' = readG accRev
            val _ = eatKind (p, L.KComma)
          in loop (accRev', true, true, grpId) end
        else
          let
            val (nm, ty) = parseAlt ()
            val (grp, extGrp') = if inExt then (SOME (extGrp + 1), extGrp + 1) else (NONE, extGrp)
            val _ = eatKind (p, L.KComma)
          in loop ({name = nm, typ = ty, extensionGroup = grp} :: accRev, ext, inExt, extGrp') end
    in
      loop ([], false, false, 0)
    end

  (* ---- X.681 CLASS, Object & ObjectSet ---- *)

  and parseClassDef (p, name, startTok) =
    let
      val () = expectKind (p, L.KLBrace, "'{' after CLASS")
      fun loop acc =
        if eatKind (p, L.KRBrace) then List.rev acc
        else
          let
            val fld =
              case #kind (curTok p) of
                  L.KClassField fnm => (ignore (advance p); fnm)
                | _ => parseFail (p, "expected &field in CLASS")
            val isUpperField = size fld >= 2 andalso
                               let val c = String.sub (fld, 1) in c >= #"A" andalso c <= #"Z" end
            val cf =
              if isUpperField then
                if isKind (p, L.KComma) orelse isKind (p, L.KRBrace) orelse isKw (p, "OPTIONAL") orelse isKw (p, "DEFAULT") then
                  let
                    val opt = eatKw (p, "OPTIONAL")
                    val defTy = if eatKw (p, "DEFAULT") then SOME (parseType p) else NONE
                  in TypeField {name = fld, optional = opt orelse isSome defTy, defaultType = defTy} end
                else
                  (case #kind (curTok p) of
                       L.KClassField tf =>
                         (ignore (advance p);
                          let val opt = eatKw (p, "OPTIONAL")
                              val () = if eatKw (p, "DEFAULT") then ignore (parseValue p) else ()
                          in VariableTypeValueField {name = fld, typeField = tf, optional = opt} end)
                     | _ =>
                         let
                           val ty = parseType p
                           val opt = eatKw (p, "OPTIONAL")
                           val () = if eatKw (p, "DEFAULT") then ignore (parseValue p) else ()
                         in FixedTypeValueField {name = fld, typ = ty, unique = false, optional = opt} end)
              else
                (case #kind (curTok p) of
                     L.KClassField tf =>
                       (ignore (advance p);
                        let
                          val opt = eatKw (p, "OPTIONAL")
                          val () = if eatKw (p, "DEFAULT") then ignore (parseValue p) else ()
                        in VariableTypeValueField {name = fld, typeField = tf, optional = opt} end)
                   | _ =>
                       let
                         val ty = parseType p
                         val uniq = eatKw (p, "UNIQUE")
                         val opt = eatKw (p, "OPTIONAL")
                         val () = if eatKw (p, "DEFAULT") then ignore (parseValue p) else ()
                       in FixedTypeValueField {name = fld, typ = ty, unique = uniq, optional = opt} end)
            val _ = eatKind (p, L.KComma)
          in loop (cf :: acc) end
      val fields = loop []
      val () =
        if eatKw (p, "WITH") then
          (expectKw (p, "SYNTAX"); skipBalanced (p, L.KLBrace, L.KRBrace))
        else ()
    in
      ClassAssign {name = name, fields = fields, span = spanBetween (p, startTok, prevTok p)}
    end

  and parseFormalParams p =
    if eatKind (p, L.KLBrace) then
      let
        fun loop acc =
          if eatKind (p, L.KRBrace) then List.rev acc
          else
            let
              (* Parameter may be `Governor : Dummy` or just `Dummy` *)
              val s1 = expectIdent p
              val nm =
                if eatKind (p, L.KColon) then expectIdent p
                else if isKind (p, L.KIdent "") then s1
                else s1
              val _ = eatKind (p, L.KComma)
            in loop (nm :: acc) end
      in loop [] end
    else []

  and parseAssignment p : assignment =
    let
      val startTok = curTok p
      val nm = expectIdent p
      val params = if isKind (p, L.KLBrace) then parseFormalParams p else []
    in
      if eatKind (p, L.KAssign) then
        if eatKw (p, "CLASS") then parseClassDef (p, nm, startTok)
        else
          let val ty = parseType p
          in TypeAssign {name = nm, params = params, typ = ty, span = spanBetween (p, startTok, prevTok p)} end
      else
        (* Either `valName Type ::= value`, `obj CLASS ::= { ... }`, or `ObjSet CLASS ::= { o1 | o2 }` *)
        let
          val saved = !(#pos p)
          val savedDepth = !(#depth p)
          val isObjOrSet =
            case (#kind (curTok p), #kind (peekAt (p, 1)), #kind (peekAt (p, 2))) of
                (L.KIdent cls, L.KAssign, L.KLBrace) =>
                  if isUpperStart cls andalso cls <> "SEQUENCE" andalso cls <> "SET"
                     andalso cls <> "OBJECT" andalso cls <> "INTEGER" andalso cls <> "BIT"
                     andalso cls <> "ENUMERATED" andalso cls <> "CHOICE"
                  then SOME cls else NONE
              | _ => NONE
          fun parseObjAssign cls =
            let
              val () = (ignore (advance p); ignore (advance p); ignore (advance p))
              fun loop acc =
                if eatKind (p, L.KRBrace) then
                  ObjectAssign {name = nm, className = cls, bindings = List.rev acc,
                                span = spanBetween (p, startTok, prevTok p)}
                else if isKind (p, L.KEof) then
                  parseFail (p, "unterminated information object '{' for '" ^ nm ^ "'")
                else
                  case #kind (curTok p) of
                      L.KClassField fnm =>
                        (ignore (advance p);
                         let
                           val isUpperF = size fnm >= 2 andalso
                                          let val c = String.sub (fnm, 1) in c >= #"A" andalso c <= #"Z" end
                           val entry =
                             if isKind (p, L.KLBrace) then ObjValue (parseValue p)
                             else if isUpperF then ObjType (parseType p)
                             else ObjValue (parseValue p)
                           val _ = eatKind (p, L.KComma)
                         in loop ((fnm, entry) :: acc) end)
                    | _ =>
                        (* WITH SYNTAX custom syntax object: skip tokens until '}' *)
                        (if isKind (p, L.KLBrace) then skipBalanced (p, L.KLBrace, L.KRBrace)
                         else ignore (advance p);
                         loop acc)
            in loop [] end
          fun parseValAssign () =
            let
              val () = #pos p := saved
              val ty = parseType p
              val () = expectKind (p, L.KAssign, "'::=' in value assignment")
              val v = parseValue p
            in
              ValueAssign {name = nm, typ = ty, value = v, span = spanBetween (p, startTok, prevTok p)}
            end
        in
          case isObjOrSet of
              SOME cls =>
                if isUpperStart nm then
                  (* ObjectSetAssign `SetName CLASS ::= { obj1 | obj2, ... }` *)
                  let
                    val () = (ignore (advance p); ignore (advance p); ignore (advance p))
                    fun loop (objs, ext) =
                      if eatKind (p, L.KRBrace) then
                        ObjectSetAssign {name = nm, className = cls, objects = List.rev objs,
                                         extensible = ext, span = spanBetween (p, startTok, prevTok p)}
                      else if isKind (p, L.KEof) then
                        parseFail (p, "unterminated object set '{' for '" ^ nm ^ "'")
                      else if eatKind (p, L.KEllipsis) then
                        (ignore (eatKind (p, L.KBar)); ignore (eatKind (p, L.KComma)); loop (objs, true))
                      else if isKind (p, L.KLBrace) then
                        (skipBalanced (p, L.KLBrace, L.KRBrace);
                         ignore (eatKind (p, L.KBar) orelse eatKind (p, L.KComma));
                         loop ("$INLINE_OBJ" :: objs, ext))
                      else
                        let
                          val onm = expectIdent p
                          val _ = eatKind (p, L.KBar) orelse eatKind (p, L.KComma)
                        in loop (onm :: objs, ext) end
                  in loop ([], false) end
                else
                  (* Lowercase `nm TypeOrClass ::= { ... }`:
                     if `{ &field ... }` it is unambiguously an X.681 ObjectAssign;
                     otherwise try ValueAssign first so `myVal MySeq ::= { a 1 }` parses as ValueAssign,
                     falling back to WITH-SYNTAX ObjectAssign if value parsing fails. *)
                  (case #kind (peekAt (p, 3)) of
                       L.KClassField _ => parseObjAssign cls
                     | _ =>
                         (parseValAssign ())
                         handle Asn1Pos.Asn1Error _ =>
                           (#pos p := saved; #depth p := savedDepth; parseObjAssign cls))
            | NONE => parseValAssign ()
        end
    end

  fun parseModule p : module_ast =
    let
      val startTok = curTok p
      val modName = expectIdent p
      val modOid = if isKind (p, L.KLBrace) then parseOidBraceOpt p else NONE
      val () = expectKw (p, "DEFINITIONS")
      val defaultTags =
        if eatKw (p, "EXPLICIT") then (expectKw (p, "TAGS"); ExplicitTags)
        else if eatKw (p, "IMPLICIT") then (expectKw (p, "TAGS"); ImplicitTags)
        else if eatKw (p, "AUTOMATIC") then (expectKw (p, "TAGS"); AutomaticTags)
        else ExplicitTags
      val extImplied =
        if eatKw (p, "EXTENSIBILITY") then (expectKw (p, "IMPLIED"); true)
        else false
      val () = expectKind (p, L.KAssign, "'::=' after DEFINITIONS")
      val () = expectKw (p, "BEGIN")
      val exports =
        if eatKw (p, "EXPORTS") then
          if eatKw (p, "ALL") then (expectKind (p, L.KSemi, "';'"); NONE)
          else if eatKind (p, L.KSemi) then SOME []
          else
            let
              fun loop acc =
                let
                  val sym = expectIdent p
                  val () = if eatKind (p, L.KLBrace) then expectKind (p, L.KRBrace, "'}'") else ()
                in
                  if eatKind (p, L.KComma) then loop (sym :: acc)
                  else (expectKind (p, L.KSemi, "';' after EXPORTS"); SOME (List.rev (sym :: acc)))
                end
            in loop [] end
        else NONE
      val imports =
        if eatKw (p, "IMPORTS") then
          let
            fun readGroups acc =
              if eatKind (p, L.KSemi) then List.rev acc
              else
                let
                  fun readSyms syms =
                    let
                      val sym = expectIdent p
                      val () = if eatKind (p, L.KLBrace) then expectKind (p, L.KRBrace, "'}'") else ()
                    in
                      if eatKind (p, L.KComma) then readSyms (sym :: syms)
                      else List.rev (sym :: syms)
                    end
                  val syms = readSyms []
                  val () = expectKw (p, "FROM")
                  val fromMod = expectIdent p
                  val fromOid = if isKind (p, L.KLBrace) then parseOidBraceOpt p else NONE
                in
                  readGroups ({symbols = syms, fromModule = fromMod, fromOid = fromOid} :: acc)
                end
          in readGroups [] end
        else []
      fun readAssigns acc =
        if eatKw (p, "END") then List.rev acc
        else if isKind (p, L.KEof) then parseFail (p, "unterminated module '" ^ modName ^ "' (missing END)")
        else readAssigns (parseAssignment p :: acc)
      val assigns = readAssigns []
    in
      {name = modName, oid = modOid, defaultTags = defaultTags,
       extensibilityImplied = extImplied, exports = exports,
       imports = imports, assignments = assigns,
       span = spanBetween (p, startTok, prevTok p)}
    end

  fun parseModules (cfg, text) =
    let
      val toks = Vector.fromList (L.lex (cfg, text))
      val p : parser = {cfg = cfg, toks = toks, pos = ref 0, depth = ref 0}
      fun loop acc =
        if isKind (p, L.KEof) then List.rev acc
        else loop (parseModule p :: acc)
      val mods = loop []
    in
      if null mods then parseFail (p, "no ASN.1 module definitions found")
      else mods
    end
end
