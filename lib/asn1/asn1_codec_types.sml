(* Internal shared typed_value representation, schema type resolution helpers,
   tag computation, and labeled Value Notation for Asn1Codec. *)
structure Asn1CodecTypes =
struct
  structure P = Asn1Schema

  datatype typed_value =
      VBool of bool
    | VInt of IntInf.int
    | VEnum of {name : string option, value : IntInf.int}
    | VBitString of Asn1.bit_string
    | VOctetString of Word8Vector.vector
    | VNull
    | VOid of Asn1Oid.oid
    | VRelOid of Asn1Oid.rel_oid
    | VReal of Asn1.real_val
    | VString of string
    | VRawString of Word8Vector.vector
    | VUtcTime of Asn1Time.utc_time
    | VGeneralizedTime of Asn1Time.generalized_time
    | VDate of CivilDate.t
    | VTimeOfDay of TimeOfDay.t
    | VDateTime of DateTime.plain
    | VDuration of DateTime.duration
    | VSequence of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
    | VSet of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
    | VSequenceOf of typed_value list
    | VSetOf of typed_value list
    | VChoice of {alternative : string, value : typed_value}
    | VOpen of {resolved : typed_value option, raw : Word8Vector.vector}

  type target = {
    schema : Asn1Schema.schema,
    typeName : string
  }

  fun codecFail (cat, code, msg) =
    raise Asn1Pos.Asn1Error {
      category = cat, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun lookupRoot ({schema, typeName} : target) =
    case Asn1Schema.lookupType (schema, typeName) of
        SOME ty => ty
      | NONE => codecFail (Asn1Pos.Schema, "E_UNKNOWN_TYPE", "unknown schema type '" ^ typeName ^ "'")

  fun derefType (schema, ty) =
    let
      fun loop (P.TRef {moduleName, typeName, ...}, fuel) =
            if fuel <= 0 then codecFail (Asn1Pos.Schema, "E_TYPE_CYCLE", "cyclic type reference '" ^ typeName ^ "'")
            else
              let val q = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
              in
                case Asn1Schema.lookupType (schema, q) of
                    SOME t2 => loop (t2, fuel - 1)
                  | NONE => codecFail (Asn1Pos.Schema, "E_UNKNOWN_TYPE", "unresolved schema type '" ^ q ^ "'")
              end
        | loop (t, _) = t
    in
      loop (ty, 64)
    end

  fun stripConstraints (schema, ty) =
    case derefType (schema, ty) of
        P.TConstrained {base, ...} => stripConstraints (schema, base)
      | t => t

  (* Universal default tag for an untagged ASN.1 type (`NONE` for CHOICE/ANY/OpenType). *)
  fun baseUniversalTag ty =
    case ty of
        P.TBoolean => SOME Asn1Tag.boolTag
      | P.TInteger _ => SOME Asn1Tag.integerTag
      | P.TEnumerated _ => SOME Asn1Tag.enumeratedTag
      | P.TBitString _ => SOME Asn1Tag.bitStringTag
      | P.TOctetString => SOME Asn1Tag.octetStringTag
      | P.TNull => SOME Asn1Tag.nullTag
      | P.TOid => SOME Asn1Tag.oidTag
      | P.TRelOid => SOME Asn1Tag.relOidTag
      | P.TReal => SOME Asn1Tag.realTag
      | P.TString t => SOME t
      | P.TUtcTime => SOME Asn1Tag.utcTimeTag
      | P.TGeneralizedTime => SOME Asn1Tag.generalizedTimeTag
      | P.TTime => SOME Asn1Tag.timeTag
      | P.TDate => SOME Asn1Tag.dateTag
      | P.TTimeOfDay => SOME Asn1Tag.timeOfDayTag
      | P.TDateTime => SOME Asn1Tag.dateTimeTag
      | P.TDuration => SOME Asn1Tag.durationTag
      | P.TSequence _ => SOME Asn1Tag.sequenceTag
      | P.TSequenceOf _ => SOME Asn1Tag.sequenceTag
      | P.TSet _ => SOME Asn1Tag.setTag
      | P.TSetOf _ => SOME Asn1Tag.setTag
      | _ => NONE

  (* Set of possible outermost `(tagClass, number)` tag identities accepted by `ty`.
     Returns `NONE` if `ty` accepts ANY tag (open type / `ANY`). *)
  fun expectedTagsOf (schema, ty) : Asn1Tag.tag list option =
    let
      fun go (t, fuel) =
        if fuel <= 0 then NONE
        else
          case derefType (schema, t) of
              P.TConstrained {base, ...} => go (base, fuel - 1)
            | P.TTagged {tagClass, number, ...} =>
                SOME [{tagClass = tagClass, constructed = false, number = number}]
            | P.TChoice {alternatives, extensible} =>
                if extensible then NONE
                else
                  let
                    fun collect [] acc = SOME acc
                      | collect (a :: rest) acc =
                          (case go (#typ a, fuel - 1) of
                               NONE => NONE
                             | SOME ts => collect rest (acc @ ts))
                  in collect alternatives [] end
            | P.TAny _ => NONE
            | P.TOpenType _ => NONE
            | other =>
                (case baseUniversalTag other of
                     SOME tg => SOME [tg]
                   | NONE => NONE)
    in
      go (ty, 32)
    end

  (* Canonical sorting key tag for `SET` components and PER `SET` ordering. *)
  fun canonicalTagOf (schema, ty) : Asn1Tag.tag =
    case expectedTagsOf (schema, ty) of
        SOME (t :: ts) =>
          List.foldl (fn (x, best) =>
            case Asn1Tag.compareCanonical (x, best) of LESS => x | _ => best) t ts
      | _ => Asn1Tag.make (Asn1Tag.Private, false, 0)

  fun tagMatchesExpected (schema, ty, actualTag) =
    case expectedTagsOf (schema, ty) of
        NONE => true
      | SOME tags => List.exists (fn tg => Asn1Tag.sameIdentity (tg, actualTag)) tags

  fun effectivePermittedAlphabet (schema, ty) : int list option =
    let
      fun charsOfC c : int list option =
        case c of
            P.CSingleValue (Asn1.Utf8String strVal) => SOME (ListSort.sortUnique Int.compare (Utf8.explode strVal))
          | P.CValueRange {low = P.EpValue (Asn1.Utf8String a), lowOpen, high = P.EpValue (Asn1.Utf8String b), highOpen} =>
              (case (Utf8.explode a, Utf8.explode b) of
                   ([c1], [c2]) =>
                     let
                       val lo = if lowOpen then c1 + 1 else c1
                       val hi = if highOpen then c2 - 1 else c2
                       fun rng k acc = if k > hi then List.rev acc else rng (k + 1) (k :: acc)
                     in if lo <= hi then SOME (rng lo []) else SOME [] end
                 | _ => NONE)
          | P.CUnion cs =>
              let
                fun go [] acc = SOME (ListSort.sortUnique Int.compare acc)
                  | go (x :: xs) acc =
                      (case charsOfC x of
                           SOME ys => go xs (ys @ acc)
                         | NONE => NONE)
              in go cs [] end
          | P.CIntersection cs =>
              (case List.mapPartial charsOfC cs of
                   [] => NONE
                 | first :: rest =>
                     SOME (List.foldl (fn (ys, acc) =>
                       List.filter (fn x => List.exists (fn y => x = y) ys) acc) first rest))
          | P.CExcept (a, b) =>
              (case (charsOfC a, charsOfC b) of
                   (SOME xs, SOME ys) =>
                     SOME (List.filter (fn x => not (List.exists (fn y => x = y) ys)) xs)
                 | _ => NONE)
          | P.CExtensible _ => NONE (* X.691 s10.3.21: extensible FROM is not PER-visible *)
          | _ => NONE
      fun findFromInC c =
        case c of
            P.CFrom inner => charsOfC inner
          | P.CIntersection cs =>
              (case List.mapPartial findFromInC cs of
                   [] => NONE
                 | first :: rest =>
                     SOME (List.foldl (fn (ys, acc) =>
                       List.filter (fn x => List.exists (fn y => x = y) ys) acc) first rest))
          | P.CExtensible _ => NONE
          | _ => NONE
      fun findFrom (P.TConstrained {base, constraints}, fuel) =
            if fuel <= 0 then NONE
            else
              let
                val found = List.mapPartial findFromInC constraints
                val baseAlph = findFrom (base, fuel - 1)
                val all = case baseAlph of SOME b => b :: found | NONE => found
              in
                case all of
                    [] => NONE
                  | first :: rest =>
                      SOME (List.foldl (fn (ys, acc) =>
                        List.filter (fn x => List.exists (fn y => x = y) ys) acc) first rest)
              end
        | findFrom (P.TTagged {inner, ...}, fuel) = if fuel <= 0 then NONE else findFrom (inner, fuel - 1)
        | findFrom (P.TRef {moduleName, typeName, ...}, fuel) =
            if fuel <= 0 then NONE
            else
              let val q = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
              in case Asn1Schema.lookupType (schema, q) of SOME t2 => findFrom (t2, fuel - 1) | NONE => NONE end
        | findFrom _ = NONE
    in
      findFrom (ty, 64)
    end

  fun equalTypedList eq ([], []) = true
    | equalTypedList eq (x :: xs, y :: ys) = eq (x, y) andalso equalTypedList eq (xs, ys)
    | equalTypedList _ _ = false

  fun equal (a, b) =
    case (a, b) of
        (VBool x, VBool y) => x = y
      | (VInt x, VInt y) => x = y
      | (VEnum x, VEnum y) => #value x = #value y
      | (VBitString x, VBitString y) => #unusedBits x = #unusedBits y andalso Asn1Util.bytesEqual (#bytes x, #bytes y)
      | (VOctetString x, VOctetString y) => Asn1Util.bytesEqual (x, y)
      | (VNull, VNull) => true
      | (VOid x, VOid y) => x = y
      | (VRelOid x, VRelOid y) => x = y
      | (VReal x, VReal y) => Asn1.equal (Asn1.Real x, Asn1.Real y)
      | (VString x, VString y) => x = y
      | (VRawString x, VRawString y) => Asn1Util.bytesEqual (x, y)
      | (VUtcTime x, VUtcTime y) => Asn1Time.compareUtcTime (x, y) = EQUAL
      | (VGeneralizedTime x, VGeneralizedTime y) => Asn1Time.compareGeneralizedTime (x, y) = EQUAL
      | (VDate x, VDate y) => x = y
      | (VTimeOfDay x, VTimeOfDay y) => x = y
      | (VDateTime x, VDateTime y) => x = y
      | (VDuration x, VDuration y) => x = y
      | (VSequence x, VSequence y) =>
          equalTypedList (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso equal (v1, v2)) (#fields x, #fields y)
          andalso equalTypedList Asn1Util.bytesEqual (#unknownExtensions x, #unknownExtensions y)
      | (VSet x, VSet y) =>
          let
            val sx = ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) (#fields x)
            val sy = ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) (#fields y)
          in
            equalTypedList (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso equal (v1, v2)) (sx, sy)
            andalso equalTypedList Asn1Util.bytesEqual (#unknownExtensions x, #unknownExtensions y)
          end
      | (VSequenceOf xs, VSequenceOf ys) => equalTypedList equal (xs, ys)
      | (VSetOf xs, VSetOf ys) => equalTypedList equal (xs, ys)
      | (VChoice x, VChoice y) => #alternative x = #alternative y andalso equal (#value x, #value y)
      | (VOpen x, VOpen y) =>
          (case (#resolved x, #resolved y) of
               (SOME rx, SOME ry) => equal (rx, ry)
             | _ => Asn1Util.bytesEqual (#raw x, #raw y))
      | _ => false

  (* Convert a schema DEFAULT `Asn1.value` into `typed_value` guided by component type. *)
  fun schemaDefaultToTyped (schema, ty, v) =
    let
      val base =
        case stripConstraints (schema, ty) of
            P.TTagged {inner, ...} => stripConstraints (schema, inner)
          | t => t
      fun resolveRefName s =
        if Ascii.startsWith {prefix = "$REF:", text = s} then SOME (String.substring (s, 5, size s - 5))
        else NONE
    in
      case (base, v) of
          (P.TBoolean, Asn1.Bool b) => VBool b
        | (P.TInteger {named}, Asn1.Integer k) => VInt k
        | (P.TInteger {named}, Asn1.Utf8String s) =>
            (case resolveRefName s of
                 SOME nm =>
                   (case List.find (fn n => #name n = nm) named of
                        SOME n => VInt (#value n)
                      | NONE =>
                          (case Asn1Schema.lookupValue (schema, nm) of
                               SOME (Asn1.Integer k) => VInt k
                             | _ => VInt (IntInf.fromInt 0)))
               | NONE => VInt (IntInf.fromInt 0))
        | (P.TEnumerated {root, extensions, ...}, Asn1.Utf8String s) =>
            (case resolveRefName s of
                 SOME nm =>
                   (case List.find (fn n => #name n = nm) (root @ extensions) of
                        SOME n => VEnum {name = SOME (#name n), value = #value n}
                      | NONE => VEnum {name = SOME nm, value = IntInf.fromInt 0})
               | NONE => VEnum {name = NONE, value = IntInf.fromInt 0})
        | (P.TEnumerated _, Asn1.Integer k) => VEnum {name = NONE, value = k}
        | (P.TBitString _, Asn1.BitString bs) => VBitString bs
        | (P.TBitString _, Asn1.Sequence []) => VBitString {bytes = Word8Vector.fromList [], unusedBits = 0}
        | (P.TOctetString, Asn1.OctetString bv) => VOctetString bv
        | (P.TNull, Asn1.Null) => VNull
        | (P.TOid, Asn1.Oid o') => VOid o'
        | (P.TString _, Asn1.Utf8String s) => VString s
        | _ =>
            (case v of
                 Asn1.Bool b => VBool b
               | Asn1.Integer k => VInt k
               | Asn1.Enumerated k => VEnum {name = NONE, value = k}
               | Asn1.BitString bs => VBitString bs
               | Asn1.OctetString bv => VOctetString bv
               | Asn1.Null => VNull
               | Asn1.Oid o' => VOid o'
               | Asn1.RelOid r => VRelOid r
               | Asn1.Real r => VReal r
               | Asn1.Utf8String s => VString s
               | _ => VNull)
    end

  fun formatInt k =
    if IntInf.< (k, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ k)
    else IntInf.toString k

  fun quoteStr s =
    let
      val buf = CharBuf.new (size s + 2)
      val () = CharBuf.pushChar (buf, #"\"")
      val n = size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\"" then CharBuf.pushString (buf, "\"\"")
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in CharBuf.toString buf end

  fun typedToDoc (emit : Asn1Config.emit_config) v =
    let
      val ind = #indent emit
      fun hexStr bv = if #hexUppercase emit then Hex.encodeUpper bv else Hex.encode bv
      fun seqDocs items =
        if null items then Pretty.text "{}"
        else
          let
            fun sep [] = []
              | sep [d] = [d]
              | sep (d :: ds) = d :: Pretty.text "," :: Pretty.line :: sep ds
          in
            Pretty.group (Pretty.concat [
              Pretty.text "{",
              Pretty.nest ind (Pretty.concat (Pretty.line :: sep items)),
              Pretty.line,
              Pretty.text "}"
            ])
          end
    in
      case v of
          VBool true => Pretty.text "TRUE"
        | VBool false => Pretty.text "FALSE"
        | VInt k => Pretty.text (formatInt k)
        | VEnum {name = SOME nm, ...} => Pretty.text nm
        | VEnum {name = NONE, value} => Pretty.text (formatInt value)
        | VBitString bs =>
            let val tot = Asn1.bitLength bs
            in
              if tot <= 64 orelse #unusedBits bs <> 0 then
                let
                  val buf = CharBuf.new (tot + 3)
                  val () = CharBuf.pushChar (buf, #"'")
                  fun lp i = if i >= tot then () else (CharBuf.pushChar (buf, if Asn1.getBit (bs, i) then #"1" else #"0"); lp (i + 1))
                  val () = lp 0
                  val () = CharBuf.pushString (buf, "'B")
                in Pretty.text (CharBuf.toString buf) end
              else Pretty.text ("'" ^ hexStr (#bytes bs) ^ "'H")
            end
        | VOctetString bv => Pretty.text ("'" ^ hexStr bv ^ "'H")
        | VNull => Pretty.text "NULL"
        | VOid o' => Pretty.text (Asn1Oid.toBraceNotation o')
        | VRelOid r => Pretty.text ("{ " ^ String.concatWith " " (List.map IntInf.toString (Asn1Oid.relToArcs r)) ^ " }")
        | VReal r => Pretty.text (Asn1.pretty 80 (Asn1.Real r))
        | VString s => Pretty.text (quoteStr s)
        | VRawString bv => Pretty.text ("'" ^ hexStr bv ^ "'H")
        | VUtcTime u => Pretty.text (quoteStr (Asn1Time.formatUtcTimeBer u))
        | VGeneralizedTime g => Pretty.text (quoteStr (Asn1Time.formatGeneralizedTimeBer g))
        | VDate d => Pretty.text (quoteStr (Asn1Time.formatDate d))
        | VTimeOfDay t => Pretty.text (quoteStr (Asn1Time.formatTimeOfDay t))
        | VDateTime p => Pretty.text (quoteStr (Asn1Time.formatDateTime p))
        | VDuration d => Pretty.text (quoteStr (Asn1Time.formatDuration d))
        | VSequence {fields, ...} =>
            seqDocs (List.map (fn (k, fv) => Pretty.concat [Pretty.text (k ^ " "), typedToDoc emit fv]) fields)
        | VSet {fields, ...} =>
            seqDocs (List.map (fn (k, fv) => Pretty.concat [Pretty.text (k ^ " "), typedToDoc emit fv]) fields)
        | VSequenceOf xs => seqDocs (List.map (typedToDoc emit) xs)
        | VSetOf xs => seqDocs (List.map (typedToDoc emit) xs)
        | VChoice {alternative, value} =>
            Pretty.concat [Pretty.text (alternative ^ " : "), typedToDoc emit value]
        | VOpen {resolved = SOME rv, ...} => typedToDoc emit rv
        | VOpen {resolved = NONE, raw} => Pretty.text ("'" ^ hexStr raw ^ "'H")
    end

  fun toValueNotation emit (_ : target) v = Pretty.render (#width emit) (typedToDoc emit v)

  (* Convert untyped Value Notation into schema-guided `typed_value`. *)
  fun parseValueNotation (target as {schema, ...} : target) text =
    let
      val rootTy = lookupRoot target
      val toks = Vector.fromList (Asn1SchemaLex.lex (Asn1Config.der, text))
      val pos = ref 0
      fun cur () = Vector.sub (toks, Int.min (!pos, Vector.length toks - 1))
      fun adv () = let val t = cur () in if !pos + 1 < Vector.length toks then pos := !pos + 1 else (); t end
      fun failMsg m = codecFail (Asn1Pos.Lexical, "E_VALNOT_PARSE", m)
      fun parseFor ty =
        case stripConstraints (schema, ty) of
            P.TTagged {inner, ...} => parseFor inner
          | P.TBoolean =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KIdent "TRUE" => VBool true
                 | Asn1SchemaLex.KIdent "FALSE" => VBool false
                 | _ => failMsg "expected TRUE or FALSE")
          | P.TInteger {named} =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KInt k => VInt k
                 | Asn1SchemaLex.KIdent nm =>
                     (case List.find (fn n => #name n = nm) named of
                          SOME n => VInt (#value n)
                        | NONE => failMsg ("unknown named integer '" ^ nm ^ "'"))
                 | _ => failMsg "expected INTEGER")
          | P.TEnumerated {root, extensions, ...} =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KIdent nm =>
                     (case List.find (fn n => #name n = nm) (root @ extensions) of
                          SOME n => VEnum {name = SOME (#name n), value = #value n}
                        | NONE => failMsg ("unknown ENUMERATED identifier '" ^ nm ^ "'"))
                 | Asn1SchemaLex.KInt k => VEnum {name = NONE, value = k}
                 | _ => failMsg "expected ENUMERATED")
          | P.TBitString _ =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KBitStr bs => VBitString bs
                 | Asn1SchemaLex.KHexStr bv => VBitString {bytes = bv, unusedBits = 0}
                 | _ => failMsg "expected BIT STRING literal")
          | P.TOctetString =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KHexStr bv => VOctetString bv
                 | Asn1SchemaLex.KString s => VOctetString (Byte.stringToBytes s)
                 | _ => failMsg "expected OCTET STRING literal")
          | P.TNull =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KIdent "NULL" => VNull
                 | _ => failMsg "expected NULL")
          | P.TOid =>
              (case #kind (cur ()) of
                   Asn1SchemaLex.KLBrace =>
                     let
                       val _ = adv ()
                       fun lp acc =
                         case #kind (adv ()) of
                             Asn1SchemaLex.KRBrace => VOid (Asn1Oid.fromIntInfs (List.rev acc))
                           | Asn1SchemaLex.KInt k => lp (k :: acc)
                           | Asn1SchemaLex.KIdent _ =>
                               (case #kind (cur ()) of
                                    Asn1SchemaLex.KLParen =>
                                      let val _ = adv ()
                                          val k = case #kind (adv ()) of Asn1SchemaLex.KInt n => n | _ => failMsg "bad oid arc"
                                          val _ = adv ()
                                      in lp (k :: acc) end
                                  | _ => lp acc)
                           | _ => failMsg "malformed OID value"
                     in lp [] end
                 | Asn1SchemaLex.KString s => (ignore (adv ()); VOid (Asn1Oid.parse s))
                 | _ => failMsg "expected OBJECT IDENTIFIER")
          | P.TRelOid =>
              (case #kind (cur ()) of
                   Asn1SchemaLex.KLBrace =>
                     let
                       val _ = adv ()
                       fun lp acc =
                         case #kind (adv ()) of
                             Asn1SchemaLex.KRBrace => VRelOid (Asn1Oid.relFromIntInfs (List.rev acc))
                           | Asn1SchemaLex.KInt k => lp (k :: acc)
                           | _ => failMsg "malformed RELATIVE-OID value"
                     in lp [] end
                 | Asn1SchemaLex.KString s => (ignore (adv ()); VRelOid (Asn1Oid.parseRel s))
                 | _ => failMsg "expected RELATIVE-OID")
          | P.TReal =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KIdent "PLUS-INFINITY" => VReal Asn1.RealPosInf
                 | Asn1SchemaLex.KIdent "MINUS-INFINITY" => VReal Asn1.RealNegInf
                 | Asn1SchemaLex.KIdent "NOT-A-NUMBER" => VReal Asn1.RealNaN
                 | Asn1SchemaLex.KInt k => VReal (if k = IntInf.fromInt 0 then Asn1.RealZero else Asn1.RealBinary {mantissa = k, base = 2, exp = IntInf.fromInt 0})
                 | Asn1SchemaLex.KReal s => VReal (Asn1.RealDecimal s)
                 | _ => failMsg "expected REAL")
          | P.TString _ =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VString s
                 | Asn1SchemaLex.KHexStr bv => VRawString bv
                 | _ => failMsg "expected string literal")
          | P.TUtcTime =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VUtcTime (Asn1Time.parseUtcTime Asn1Config.ber s)
                 | _ => failMsg "expected UTCTime string")
          | P.TGeneralizedTime =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VGeneralizedTime (Asn1Time.parseGeneralizedTime Asn1Config.ber s)
                 | _ => failMsg "expected GeneralizedTime string")
          | P.TDate =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VDate (Asn1Time.parseDate s)
                 | _ => failMsg "expected DATE string")
          | P.TTimeOfDay =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VTimeOfDay (Asn1Time.parseTimeOfDay s)
                 | _ => failMsg "expected TIME-OF-DAY string")
          | P.TDateTime =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VDateTime (Asn1Time.parseDateTime s)
                 | _ => failMsg "expected DATE-TIME string")
          | P.TDuration =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VDuration (Asn1Time.parseDuration s)
                 | _ => failMsg "expected DURATION string")
          | P.TTime =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KString s => VString s
                 | _ => failMsg "expected TIME string")
          | P.TSequence {components, ...} =>
              VSequence {fields = parseNamedFields components, unknownExtensions = []}
          | P.TSet {components, ...} =>
              VSet {fields = parseNamedFields components, unknownExtensions = []}
          | P.TSequenceOf {elemType, ...} => VSequenceOf (parseElemList elemType)
          | P.TSetOf {elemType, ...} => VSetOf (parseElemList elemType)
          | P.TChoice {alternatives, ...} =>
              let
                val altName =
                  case #kind (adv ()) of
                      Asn1SchemaLex.KIdent nm => nm
                    | _ => failMsg "expected CHOICE alternative name"
                val () =
                  case #kind (adv ()) of
                      Asn1SchemaLex.KColon => ()
                    | _ => failMsg "expected ':' in CHOICE value notation"
                val alt =
                  case List.find (fn a => #name a = altName) alternatives of
                      SOME a => a
                    | NONE => failMsg ("unknown CHOICE alternative '" ^ altName ^ "'")
              in
                VChoice {alternative = altName, value = parseFor (#typ alt)}
              end
          | _ =>
              (case #kind (adv ()) of
                   Asn1SchemaLex.KHexStr bv => VOpen {resolved = NONE, raw = bv}
                 | _ => failMsg "expected open type hex literal")

      and parseNamedFields comps =
        let
          val () = case #kind (adv ()) of Asn1SchemaLex.KLBrace => () | _ => failMsg "expected '{'"
          fun lp acc =
            case #kind (cur ()) of
                Asn1SchemaLex.KRBrace => (ignore (adv ()); List.rev acc)
              | Asn1SchemaLex.KIdent nm =>
                  let
                    val _ = adv ()
                    val c =
                      case List.find (fn c => #name c = nm) comps of
                          SOME c => c
                        | NONE => failMsg ("unknown component '" ^ nm ^ "'")
                    val fv = parseFor (#typ c)
                    val () = case #kind (cur ()) of Asn1SchemaLex.KComma => ignore (adv ()) | _ => ()
                  in lp ((nm, fv) :: acc) end
              | _ => failMsg "expected field name or '}'"
        in lp [] end

      and parseElemList elemTy =
        let
          val () = case #kind (adv ()) of Asn1SchemaLex.KLBrace => () | _ => failMsg "expected '{'"
          fun lp acc =
            case #kind (cur ()) of
                Asn1SchemaLex.KRBrace => (ignore (adv ()); List.rev acc)
              | _ =>
                  let
                    val v = parseFor elemTy
                    val () = case #kind (cur ()) of Asn1SchemaLex.KComma => ignore (adv ()) | _ => ()
                  in lp (v :: acc) end
        in lp [] end
    in
      parseFor rootTy
    end
end
