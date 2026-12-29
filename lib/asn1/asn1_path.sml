(* Implements: ASN1_PATH *)
structure Asn1Path :> ASN1_PATH =
struct
  datatype segment =
      Index of int
    | Field of string
    | ByTag of Asn1Tag.tag
    | PemIndex of int
    | Wildcard
    | Recursive

  type path = segment list

  fun pathFail msg =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Path, code = "E_PATH", message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  val root : path = []
  fun fromSegments segs = segs
  fun segments p = p
  fun index (p, i) = p @ [Index i]
  fun field (p, nm) = p @ [Field nm]
  fun byTag (p, tg) = p @ [ByTag tg]

  fun isConcrete p =
    not (List.exists (fn Wildcard => true | Recursive => true | _ => false) p)

  fun parseNonNegIntInf s =
    let
      val t = Ascii.trim s
      val n = size t
      val ten = IntInf.fromInt 10
      val zero = IntInf.fromInt 0
    in
      if n = 0 then NONE
      else
        let
          fun lp i acc =
            if i >= n then SOME acc
            else
              let val c = String.sub (t, i)
              in
                if Ascii.isDigit c then
                  lp (i + 1) (IntInf.+ (IntInf.* (acc, ten), IntInf.fromInt (ord c - ord #"0")))
                else NONE
              end
        in lp 0 zero end
    end
  fun parseSignedInt s =
    let
      val t = Ascii.trim s
      val n = size t
      val ten = IntInf.fromInt 10
      val zero = IntInf.fromInt 0
    in
      if n = 0 then NONE
      else
        let
          val (neg, s0) = if String.sub (t, 0) = #"-" then (true, 1) else (false, 0)
        in
          if s0 >= n then NONE
          else
            let
              fun lp i acc =
                if i >= n then
                  let val signed = if neg then IntInf.~ acc else acc
                  in (SOME (IntInf.toInt signed)) handle Overflow => NONE end
                else
                  let val c = String.sub (t, i)
                  in
                    if Ascii.isDigit c then
                      lp (i + 1) (IntInf.+ (IntInf.* (acc, ten), IntInf.fromInt (ord c - ord #"0")))
                    else NONE
                  end
            in lp s0 zero end
        end
    end

  fun parseSeg s =
    let val t = Ascii.trim s
    in
      if t = "" then pathFail "empty path segment"
      else if t = "*" then Wildcard
      else if t = ".." then Recursive
      else if Ascii.startsWith {prefix = "#pem[", text = t} andalso Ascii.endsWith {suffix = "]", text = t} then
        let val inner = String.substring (t, 5, size t - 6)
        in
          case parseSignedInt inner of
              SOME k => if k >= 0 then PemIndex k else pathFail "negative #pem index"
            | NONE => pathFail ("invalid #pem index '" ^ inner ^ "'")
        end
      else if String.sub (t, 0) = #"[" andalso String.sub (t, size t - 1) = #"]" then
        let val inner = String.substring (t, 1, size t - 2)
        in
          case parseSignedInt inner of
              SOME k => Index k
            | NONE => pathFail ("invalid index segment '" ^ t ^ "'")
        end
      else if String.sub (t, 0) = #"@" andalso Ascii.endsWith {suffix = ")", text = t} then
        let
          fun findLP i =
            if i >= size t then NONE
            else if String.sub (t, i) = #"(" then SOME i
            else findLP (i + 1)
        in
          case findLP 1 of
              NONE => pathFail ("malformed tag segment '" ^ t ^ "'")
            | SOME lp =>
                let
                  val clsStr = String.substring (t, 1, lp - 1)
                  val numStr = String.substring (t, lp + 1, size t - lp - 2)
                  val cls =
                    case clsStr of
                        "univ" => Asn1Tag.Universal
                      | "app" => Asn1Tag.Application
                      | "ctx" => Asn1Tag.Context
                      | "priv" => Asn1Tag.Private
                      | _ => pathFail ("unknown tag class '@" ^ clsStr ^ "'")
                in
                  case parseNonNegIntInf numStr of
                      SOME k => ByTag (Asn1Tag.makeInf (cls, false, k))
                    | NONE => pathFail ("invalid tag number '" ^ numStr ^ "'")
                end
        end
      else Field t
    end

  fun parse s =
    let
      val t = Ascii.trim s
    in
      if t = "" orelse t = "/" then []
      else
        let
          val body = if String.sub (t, 0) = #"/" then String.substring (t, 1, size t - 1) else t
          val parts = String.fields (fn c => c = #"/") body
        in
          List.map parseSeg parts
        end
    end

  fun segToString seg =
    case seg of
        Index i => "[" ^ String.translate (fn #"~" => "-" | c => str c) (Int.toString i) ^ "]"
      | Field s => s
      | PemIndex i => "#pem[" ^ Int.toString i ^ "]"
      | Wildcard => "*"
      | Recursive => ".."
      | ByTag tg =>
          let
            val cls =
              case #tagClass tg of
                  Asn1Tag.Universal => "univ"
                | Asn1Tag.Application => "app"
                | Asn1Tag.Context => "ctx"
                | Asn1Tag.Private => "priv"
          in "@" ^ cls ^ "(" ^ IntInf.toString (#number tg) ^ ")" end

  fun toString [] = ""
    | toString segs = String.concatWith "/" (List.map segToString segs)

  fun tagOfTlv (Asn1.TlvPrimitive {tag, ...}) = tag
    | tagOfTlv (Asn1.TlvConstructed {tag, ...}) = tag

  fun childrenOf (Asn1.TlvConstructed {children, ...}) = children
    | childrenOf (Asn1.TlvPrimitive _) = []

  fun nthRel (xs, i) =
    let
      val n = length xs
      val idx = if i < 0 then n + i else i
    in
      if idx < 0 orelse idx >= n then NONE else SOME (List.nth (xs, idx))
    end

  fun getTlv (p, rootTlv) =
    let
      fun step ([], cur) = SOME cur
        | step (Index i :: rest, cur) =
            (case nthRel (childrenOf cur, i) of
                 SOME ch => step (rest, ch)
               | NONE => NONE)
        | step (ByTag tg :: rest, cur) =
            (case List.find (fn ch => Asn1Tag.sameIdentity (tagOfTlv ch, tg)) (childrenOf cur) of
                 SOME ch => step (rest, ch)
               | NONE => NONE)
        | step (PemIndex 0 :: rest, cur) = step (rest, cur)
        | step (PemIndex _ :: _, _) = NONE
        | step _ = NONE
    in
      step (p, rootTlv)
    end

  fun descendants t =
    t :: List.concat (List.map descendants (childrenOf t))

  fun getAllTlv (p, rootTlv) =
    let
      fun step ([], nodes) = nodes
        | step (Index i :: rest, nodes) =
            step (rest, List.mapPartial (fn nd => nthRel (childrenOf nd, i)) nodes)
        | step (ByTag tg :: rest, nodes) =
            step (rest, List.concat (List.map (fn nd =>
              List.filter (fn ch => Asn1Tag.sameIdentity (tagOfTlv ch, tg)) (childrenOf nd)) nodes))
        | step (Wildcard :: rest, nodes) =
            step (rest, List.concat (List.map childrenOf nodes))
        | step (Recursive :: rest, nodes) =
            step (rest, List.concat (List.map descendants nodes))
        | step (PemIndex 0 :: rest, nodes) = step (rest, nodes)
        | step _ = []
    in
      step (p, [rootTlv])
    end

  fun existsTlv (p, t) = not (null (getAllTlv (p, t)))

  (* ---- Schema-Resolved Typed Value Navigation (supports Field) ---- *)

  fun typedChildren v =
    case v of
        Asn1Codec.VSequence {fields, ...} => List.map #2 fields
      | Asn1Codec.VSet {fields, ...} => List.map #2 fields
      | Asn1Codec.VSequenceOf xs => xs
      | Asn1Codec.VSetOf xs => xs
      | Asn1Codec.VChoice {value, ...} => [value]
      | Asn1Codec.VOpen {resolved = SOME inner, ...} => [inner]
      | _ => []

  fun typedField (v, name) =
    case v of
        Asn1Codec.VSequence {fields, ...} => Option.map #2 (List.find (fn (k, _) => k = name) fields)
      | Asn1Codec.VSet {fields, ...} => Option.map #2 (List.find (fn (k, _) => k = name) fields)
      | Asn1Codec.VChoice {alternative, value} =>
          if alternative = name then SOME value else NONE
      | Asn1Codec.VOpen {resolved = SOME inner, ...} => typedField (inner, name)
      | _ => NONE

  fun getTyped (p, rootVal) =
    let
      fun step ([], cur) = SOME cur
        | step (Field name :: rest, cur) =
            (case typedField (cur, name) of
                 SOME nxt => step (rest, nxt)
               | NONE => NONE)
        | step (Index i :: rest, cur) =
            (case nthRel (typedChildren cur, i) of
                 SOME ch => step (rest, ch)
               | NONE => NONE)
        | step (PemIndex 0 :: rest, cur) = step (rest, cur)
        | step _ = NONE
    in
      step (p, rootVal)
    end

  fun descendantsTyped v =
    v :: List.concat (List.map descendantsTyped (typedChildren v))

  fun getAllTyped (p, rootVal) =
    let
      fun step ([], vals) = vals
        | step (Field name :: rest, vals) =
            step (rest, List.mapPartial (fn v => typedField (v, name)) vals)
        | step (Index i :: rest, vals) =
            step (rest, List.mapPartial (fn v => nthRel (typedChildren v, i)) vals)
        | step (Wildcard :: rest, vals) =
            step (rest, List.concat (List.map typedChildren vals))
        | step (Recursive :: rest, vals) =
            step (rest, List.concat (List.map descendantsTyped vals))
        | step (PemIndex 0 :: rest, vals) = step (rest, vals)
        | step _ = []
    in
      step (p, [rootVal])
    end

  fun existsTyped (p, v) = not (null (getAllTyped (p, v)))

  (* ---- Schema-Guided TLV Navigation (supports Field over raw TLVs) ---- *)

  fun unwrapSchemaNode (schema, ty, nd) =
    let
      fun go (t, cur, fuel) =
        if fuel <= 0 then (t, cur)
        else
          case Asn1CodecTypes.stripConstraints (schema, t) of
              Asn1Schema.TTagged {mode = SOME Asn1Tag.Implicit, inner, ...} =>
                go (inner, cur, fuel - 1)
            | Asn1Schema.TTagged {inner, ...} =>
                (case cur of
                     Asn1.TlvConstructed {children = [c], ...} => go (inner, c, fuel - 1)
                   | _ => (t, cur))
            | base => (base, cur)
    in
      go (ty, nd, 32)
    end

  fun alignSeqChildren (schema, components : Asn1Schema.component list, children : Asn1.tlv list)
      : (Asn1.tlv * string * Asn1Schema.asn_type) list =
    let
      fun walk (_, [], acc) = List.rev acc
        | walk ([], nd :: nds, acc) =
            walk ([], nds, (nd, "", Asn1Schema.TAny {definedBy = NONE}) :: acc)
        | walk (c :: cs, nd :: nds, acc) =
            if #name c = "$COMPONENTS_OF" then
              (case Asn1CodecTypes.stripConstraints (schema, #typ c) of
                   Asn1Schema.TSequence {components = sub, ...} => walk (sub @ cs, nd :: nds, acc)
                 | Asn1Schema.TSet {components = sub, ...} => walk (sub @ cs, nd :: nds, acc)
                 | _ => walk (cs, nd :: nds, acc))
            else if Asn1CodecTypes.tagMatchesExpected (schema, #typ c, tagOfTlv nd) then
              walk (cs, nds, (nd, #name c, #typ c) :: acc)
            else if #optional c orelse isSome (#defaultVal c) orelse isSome (#extensionGroup c) then
              walk (cs, nd :: nds, acc)
            else
              walk (cs, nds, (nd, #name c, #typ c) :: acc)
    in
      walk (components, children, [])
    end

  fun matchSeqField (schema, components : Asn1Schema.component list, children : Asn1.tlv list, targetName : string) =
    case List.find (fn (_, nm, _) => nm = targetName) (alignSeqChildren (schema, components, children)) of
        SOME (nd, _, ty) => SOME (nd, ty)
      | NONE => NONE

  fun matchSetField (schema, components : Asn1Schema.component list, children : Asn1.tlv list, targetName : string) =
    case List.find (fn c => #name c = targetName) components of
        NONE => NONE
      | SOME c =>
          (case List.find (fn nd => Asn1CodecTypes.tagMatchesExpected (schema, #typ c, tagOfTlv nd)) children of
               SOME nd => SOME (nd, #typ c)
             | NONE => NONE)

  fun stepSchemaField (schema, ty, nd, name) =
    let
      val (base, curNd) = unwrapSchemaNode (schema, ty, nd)
    in
      case base of
          Asn1Schema.TSequence {components, ...} =>
            matchSeqField (schema, components, childrenOf curNd, name)
        | Asn1Schema.TSet {components, ...} =>
            matchSetField (schema, components, childrenOf curNd, name)
        | Asn1Schema.TChoice {alternatives, ...} =>
            (case List.find (fn a => #name a = name) alternatives of
                 SOME a =>
                   if Asn1CodecTypes.tagMatchesExpected (schema, #typ a, tagOfTlv curNd) then
                     SOME (curNd, #typ a)
                   else NONE
               | NONE => NONE)
        | _ => NONE
    end

  fun childPairsOf (schema, ty, nd) =
    let
      val (base, curNd) = unwrapSchemaNode (schema, ty, nd)
      val chs = childrenOf curNd
    in
      case base of
          Asn1Schema.TSequenceOf {elemType, ...} => List.map (fn ch => (ch, elemType)) chs
        | Asn1Schema.TSetOf {elemType, ...} => List.map (fn ch => (ch, elemType)) chs
        | Asn1Schema.TSequence {components, ...} =>
            List.map (fn (ch, _, chTy) => (ch, chTy)) (alignSeqChildren (schema, components, chs))
        | Asn1Schema.TSet {components, ...} =>
            List.map (fn ch =>
              let
                val chTy =
                  case List.find (fn c => Asn1CodecTypes.tagMatchesExpected (schema, #typ c, tagOfTlv ch)) components of
                      SOME c => #typ c
                    | NONE => Asn1Schema.TAny {definedBy = NONE}
              in (ch, chTy) end) chs
        | _ => List.map (fn ch => (ch, Asn1Schema.TAny {definedBy = NONE})) chs
    end

  fun childPairAt (schema, ty, nd, i) =
    nthRel (childPairsOf (schema, ty, nd), i)

  fun getTlvWithTarget (p, target as {schema, ...} : Asn1Codec.target, rootTlv) =
    let
      val rootTy = Asn1CodecTypes.lookupRoot target
      fun step ([], nd, _) = SOME nd
        | step (Field name :: rest, nd, ty) =
            (case stepSchemaField (schema, ty, nd, name) of
                 SOME (nd', ty') => step (rest, nd', ty')
               | NONE => NONE)
        | step (Index i :: rest, nd, ty) =
            (case childPairAt (schema, ty, nd, i) of
                 SOME (ch, chTy) => step (rest, ch, chTy)
               | NONE => NONE)
        | step (ByTag tg :: rest, nd, ty) =
            (case List.find (fn (ch, _) => Asn1Tag.sameIdentity (tagOfTlv ch, tg)) (childPairsOf (schema, ty, nd)) of
                 SOME (ch, chTy) => step (rest, ch, chTy)
               | NONE => NONE)
        | step (PemIndex 0 :: rest, nd, ty) = step (rest, nd, ty)
        | step _ = NONE
    in
      step (p, rootTlv, rootTy)
    end

  fun descendantsPairs (schema, nd, ty) =
    (nd, ty) :: List.concat (List.map (fn (ch, chTy) => descendantsPairs (schema, ch, chTy)) (childPairsOf (schema, ty, nd)))

  fun getAllTlvWithTarget (p, target as {schema, ...} : Asn1Codec.target, rootTlv) =
    let
      val rootTy = Asn1CodecTypes.lookupRoot target
      fun step ([], pairs) = List.map #1 pairs
        | step (Field name :: rest, pairs) =
            step (rest, List.mapPartial (fn (nd, ty) => stepSchemaField (schema, ty, nd, name)) pairs)
        | step (Index i :: rest, pairs) =
            step (rest, List.mapPartial (fn (nd, ty) => childPairAt (schema, ty, nd, i)) pairs)
        | step (ByTag tg :: rest, pairs) =
            step (rest, List.concat (List.map (fn (nd, ty) =>
              List.filter (fn (ch, _) => Asn1Tag.sameIdentity (tagOfTlv ch, tg)) (childPairsOf (schema, ty, nd))) pairs))
        | step (Wildcard :: rest, pairs) =
            step (rest, List.concat (List.map (fn (nd, ty) => childPairsOf (schema, ty, nd)) pairs))
        | step (Recursive :: rest, pairs) =
            step (rest, List.concat (List.map (fn (nd, ty) => descendantsPairs (schema, nd, ty)) pairs))
        | step (PemIndex 0 :: rest, pairs) = step (rest, pairs)
        | step _ = []
    in
      step (p, [(rootTlv, rootTy)])
    end

  fun existsTlvWithTarget (p, target, t) = not (null (getAllTlvWithTarget (p, target, t)))

  fun segEqual (Index a, Index b) = a = b
    | segEqual (Field a, Field b) = a = b
    | segEqual (ByTag a, ByTag b) = Asn1Tag.sameIdentity (a, b)
    | segEqual (PemIndex a, PemIndex b) = a = b
    | segEqual (Wildcard, Wildcard) = true
    | segEqual (Recursive, Recursive) = true
    | segEqual _ = false

  fun equal ([], []) = true
    | equal (a :: xs, b :: ys) = segEqual (a, b) andalso equal (xs, ys)
    | equal _ = false
end
