(* Internal schema-driven ITU-T X.690 (DER, BER, CER) decoder and encoder. *)
structure Asn1CodecX690 =
struct
  structure P = Asn1Schema
  structure T = Asn1CodecTypes

  fun fail (cat, code, msg) = T.codecFail (cat, code, msg)
  fun isDer cfg = Asn1Config.ruleOf cfg = Asn1Config.Der
  fun isCer cfg = Asn1Config.ruleOf cfg = Asn1Config.Cer

  fun tagOfTlv (Asn1.TlvPrimitive {tag, ...}) = tag
    | tagOfTlv (Asn1.TlvConstructed {tag, ...}) = tag

  fun replaceOuterTag (tlv, newClass, newNum) =
    case tlv of
        Asn1.TlvPrimitive {bytes, ...} =>
          Asn1.TlvPrimitive {tag = {tagClass = newClass, constructed = false, number = newNum}, bytes = bytes}
      | Asn1.TlvConstructed {children, ...} =>
          Asn1.TlvConstructed {tag = {tagClass = newClass, constructed = true, number = newNum}, children = children}

  (* Extract X.681 table constraint `(objectSet, relationField)` from a constrained type if present. *)
  fun findTableConstraint (schema, ty) =
    case T.derefType (schema, ty) of
        P.TConstrained {base, constraints} =>
          let
            val found = List.mapPartial (fn P.CTable {objectSet, relation} => SOME (objectSet, relation)
                                          | _ => NONE) constraints
          in
            case found of
                x :: _ => SOME x
              | [] => findTableConstraint (schema, base)
          end
      | P.TTagged {inner, ...} => findTableConstraint (schema, inner)
      | _ => NONE

  fun typedToAsn1Key tv =
    case tv of
        T.VOid o' => SOME (Asn1.Oid o')
      | T.VInt k => SOME (Asn1.Integer k)
      | T.VString s => SOME (Asn1.Utf8String s)
      | _ => NONE

  (* ---- Schema-Guided X.690 Decode ---- *)

  fun decodeTlv (cfg, schema, ty, tlv, siblingFields, parentTblOpt) : T.typed_value =
    let
      val ty0 = T.derefType (schema, ty)
      val tblOpt =
        case findTableConstraint (schema, ty0) of
            SOME x => SOME x
          | NONE => parentTblOpt
    in
      case ty0 of
          P.TConstrained {base, ...} => decodeTlv (cfg, schema, base, tlv, siblingFields, tblOpt)
        | P.TTagged {tagClass, number, mode, inner} =>
            let
              val actualTag = tagOfTlv tlv
              val expected = {tagClass = tagClass, constructed = #constructed actualTag, number = number}
              val () =
                if not (Asn1Tag.sameIdentity (actualTag, expected)) then
                  fail (Asn1Pos.Tag, "E_X690_TAG",
                        "expected tag " ^ Asn1Tag.toString expected ^ ", got " ^ Asn1Tag.toString actualTag)
                else ()
            in
              case mode of
                  SOME Asn1Tag.Implicit =>
                    let
                      val innerBase = T.stripConstraints (schema, inner)
                      val innerTag =
                        case T.baseUniversalTag innerBase of
                            SOME tg => tg
                          | NONE =>
                              (case innerBase of
                                   P.TTagged {tagClass = ic, number = inum, ...} =>
                                     {tagClass = ic, constructed = #constructed actualTag, number = inum}
                                 | _ => actualTag)
                      val restored = replaceOuterTag (tlv, #tagClass innerTag, #number innerTag)
                    in
                      decodeTlv (cfg, schema, inner, restored, siblingFields, tblOpt)
                    end
                | _ =>
                    (* EXPLICIT tag: must be constructed with exactly 1 child TLV *)
                    (case tlv of
                         Asn1.TlvConstructed {children = [child], ...} =>
                           decodeTlv (cfg, schema, inner, child, siblingFields, tblOpt)
                       | Asn1.TlvConstructed _ =>
                           fail (Asn1Pos.Content, "E_EXPLICIT_CHILDREN",
                                 "EXPLICIT tagged value must contain exactly 1 inner TLV")
                       | Asn1.TlvPrimitive _ =>
                           fail (Asn1Pos.Tag, "E_EXPLICIT_PRIM",
                                 "EXPLICIT tagged value must be constructed"))
            end
        | P.TBoolean =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Bool b => T.VBool b
               | _ => fail (Asn1Pos.Tag, "E_X690_BOOL", "expected BOOLEAN"))
        | P.TInteger _ =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Integer k => T.VInt k
               | _ => fail (Asn1Pos.Tag, "E_X690_INT", "expected INTEGER"))
        | P.TEnumerated {root, extensible, extensions} =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Enumerated k =>
                   (case List.find (fn n => #value n = k) (root @ extensions) of
                        SOME n => T.VEnum {name = SOME (#name n), value = k}
                      | NONE =>
                          if extensible then T.VEnum {name = NONE, value = k}
                          else fail (Asn1Pos.Constraint, "E_X690_ENUM_VAL",
                                     "ENUMERATED value " ^ IntInf.toString k ^ " not in non-extensible schema"))
               | _ => fail (Asn1Pos.Tag, "E_X690_ENUM", "expected ENUMERATED"))
        | P.TBitString {named} =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.BitString bs =>
                   let
                     val () =
                       if (isDer cfg orelse isCer cfg) andalso not (null named) then
                         let val bl = Asn1.bitLength bs
                         in
                           if bl > 0 andalso not (Asn1.getBit (bs, bl - 1)) then
                             fail (Asn1Pos.Canonical, "E_DER_NAMEDBITS_TRAILZERO",
                                   "DER/CER NamedBitList BIT STRING must strip trailing zero bits")
                           else ()
                         end
                       else ()
                   in T.VBitString bs end
               | _ => fail (Asn1Pos.Tag, "E_X690_BITSTR", "expected BIT STRING"))
        | P.TOctetString =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.OctetString bv => T.VOctetString bv
               | _ => fail (Asn1Pos.Tag, "E_X690_OCTSTR", "expected OCTET STRING"))
        | P.TNull =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Null => T.VNull
               | _ => fail (Asn1Pos.Tag, "E_X690_NULL", "expected NULL"))
        | P.TOid =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Oid o' => T.VOid o'
               | _ => fail (Asn1Pos.Tag, "E_X690_OID", "expected OBJECT IDENTIFIER"))
        | P.TRelOid =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.RelOid r => T.VRelOid r
               | _ => fail (Asn1Pos.Tag, "E_X690_RELOID", "expected RELATIVE-OID"))
        | P.TReal =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Real r => T.VReal r
               | _ => fail (Asn1Pos.Tag, "E_X690_REAL", "expected REAL"))
        | P.TString expectedTag =>
            let
              val () =
                if not (Asn1Tag.sameIdentity (tagOfTlv tlv, expectedTag)) then
                  fail (Asn1Pos.Tag, "E_X690_STR_TAG", "string tag mismatch")
                else ()
            in
              case Asn1.fromTlv cfg tlv of
                  Asn1.Utf8String s => T.VString s
                | Asn1.NumericString s => T.VString s
                | Asn1.PrintableString s => T.VString s
                | Asn1.IA5String s => T.VString s
                | Asn1.VisibleString s => T.VString s
                | Asn1.UniversalString s => T.VString s
                | Asn1.BmpString s => T.VString s
                | Asn1.ObjectDescriptor s => T.VString s
                | Asn1.TeletexString bv => T.VRawString bv
                | Asn1.VideotexString bv => T.VRawString bv
                | Asn1.GraphicString bv => T.VRawString bv
                | Asn1.GeneralString bv => T.VRawString bv
                | _ => fail (Asn1Pos.Tag, "E_X690_STR", "expected ASN.1 string")
            end
        | P.TUtcTime =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.UtcTime u => T.VUtcTime u
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected UTCTime"))
        | P.TGeneralizedTime =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.GeneralizedTime g => T.VGeneralizedTime g
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected GeneralizedTime"))
        | P.TTime =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Time s => T.VString s
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected TIME"))
        | P.TDate =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Date d => T.VDate d
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected DATE"))
        | P.TTimeOfDay =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.TimeOfDay t => T.VTimeOfDay t
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected TIME-OF-DAY"))
        | P.TDateTime =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.DateTime p => T.VDateTime p
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected DATE-TIME"))
        | P.TDuration =>
            (case Asn1.fromTlv cfg tlv of
                 Asn1.Duration d => T.VDuration d
               | _ => fail (Asn1Pos.Tag, "E_X690_TIME", "expected DURATION"))
        | P.TAny _ => decodeOpen (cfg, schema, tblOpt, tlv, siblingFields)
        | P.TOpenType _ => decodeOpen (cfg, schema, tblOpt, tlv, siblingFields)
        | P.TSequenceOf {elemType, ...} =>
            (case tlv of
                 Asn1.TlvConstructed {tag, children} =>
                   if Asn1Tag.sameIdentity (tag, Asn1Tag.sequenceTag) then
                     T.VSequenceOf (List.map (fn ch => decodeTlv (cfg, schema, elemType, ch, [], NONE)) children)
                   else fail (Asn1Pos.Tag, "E_X690_SEQOF", "expected SEQUENCE OF tag")
               | _ => fail (Asn1Pos.Tag, "E_X690_SEQOF", "SEQUENCE OF must be constructed"))
        | P.TSetOf {elemType, ...} =>
            (case tlv of
                 Asn1.TlvConstructed {tag, children} =>
                   if Asn1Tag.sameIdentity (tag, Asn1Tag.setTag) then
                     let
                       val () =
                         if isDer cfg then
                           let
                             fun chk ([], _) = ()
                               | chk ([_], _) = ()
                               | chk (a :: (rest as b :: _), prevOpt) =
                                   let
                                     val ea = case prevOpt of SOME e => e | NONE => Asn1.encodeTlvDer a
                                     val eb = Asn1.encodeTlvDer b
                                   in
                                     case Asn1Util.compareBytes (ea, eb) of
                                         GREATER => fail (Asn1Pos.Canonical, "E_DER_SETOF_ORDER",
                                                          "DER SET OF elements out of canonical byte order")
                                       | _ => chk (rest, SOME eb)
                                   end
                           in chk (children, NONE) end
                         else ()
                     in
                       T.VSetOf (List.map (fn ch => decodeTlv (cfg, schema, elemType, ch, [], NONE)) children)
                     end
                   else fail (Asn1Pos.Tag, "E_X690_SETOF", "expected SET OF tag")
               | _ => fail (Asn1Pos.Tag, "E_X690_SETOF", "SET OF must be constructed"))
        | P.TSequence {components, extensible} =>
            (case tlv of
                 Asn1.TlvConstructed {tag, children} =>
                   if not (Asn1Tag.sameIdentity (tag, Asn1Tag.sequenceTag)) then
                     fail (Asn1Pos.Tag, "E_X690_SEQ", "expected SEQUENCE tag")
                   else
                     let
                       fun walk ([], remTlvs, accFieldsRev) =
                             if null remTlvs then (List.rev accFieldsRev, [])
                             else if extensible then
                               (List.rev accFieldsRev, List.map (Asn1.encodeTlvWith cfg) remTlvs)
                             else
                               fail (Asn1Pos.Content, "E_X690_EXTRA",
                                     "unexpected trailing elements in non-extensible SEQUENCE")
                         | walk (c :: cs, remTlvs, accFieldsRev) =
                             let val isExtComp = isSome (#extensionGroup c)
                             in
                               case remTlvs of
                                   [] =>
                                     (case #defaultVal c of
                                          SOME dv =>
                                            walk (cs, [], (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: accFieldsRev)
                                        | NONE =>
                                            if #optional c orelse isExtComp then walk (cs, [], accFieldsRev)
                                            else fail (Asn1Pos.Content, "E_X690_MISSING",
                                                       "missing required SEQUENCE component '" ^ #name c ^ "'"))
                                 | t :: ts =>
                                     if T.tagMatchesExpected (schema, #typ c, tagOfTlv t) then
                                       let
                                         val fv = decodeTlv (cfg, schema, #typ c, t, accFieldsRev, NONE)
                                         val () =
                                           if isDer cfg orelse isCer cfg then
                                             case #defaultVal c of
                                                 SOME dv =>
                                                   let val defTv = T.schemaDefaultToTyped (schema, #typ c, dv)
                                                   in
                                                     if T.equal (fv, defTv) then
                                                       fail (Asn1Pos.Canonical, "E_DER_DEFAULT_PRESENT",
                                                             "DER/CER forbids explicitly encoding DEFAULT value for '" ^ #name c ^ "'")
                                                     else ()
                                                   end
                                               | NONE => ()
                                           else ()
                                       in
                                         walk (cs, ts, (#name c, fv) :: accFieldsRev)
                                       end
                                     else
                                       (case #defaultVal c of
                                            SOME dv =>
                                              walk (cs, remTlvs, (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: accFieldsRev)
                                          | NONE =>
                                              if #optional c orelse isExtComp then walk (cs, remTlvs, accFieldsRev)
                                              else fail (Asn1Pos.Tag, "E_X690_COMP_TAG",
                                                         "missing or mismatched tag for SEQUENCE component '" ^ #name c ^ "'"))
                             end
                       val (flds, exts) = walk (components, children, [])
                     in
                       T.VSequence {fields = flds, unknownExtensions = exts}
                     end
               | _ => fail (Asn1Pos.Tag, "E_X690_SEQ", "SEQUENCE must be constructed"))
        | P.TSet {components, extensible} =>
            (case tlv of
                 Asn1.TlvConstructed {tag, children} =>
                   if not (Asn1Tag.sameIdentity (tag, Asn1Tag.setTag)) then
                     fail (Asn1Pos.Tag, "E_X690_SET", "expected SET tag")
                   else
                     let
                       val () =
                         if isDer cfg orelse isCer cfg then
                           let
                             fun chkOrder [] = ()
                               | chkOrder [_] = ()
                               | chkOrder (a :: (rest as b :: _)) =
                                   case Asn1Tag.compareCanonical (tagOfTlv a, tagOfTlv b) of
                                       GREATER => fail (Asn1Pos.Canonical, "E_DER_SET_ORDER",
                                                        "DER/CER SET components not in canonical tag order")
                                     | EQUAL => fail (Asn1Pos.Content, "E_SET_DUP_TAG",
                                                      "duplicate component tag in SET")
                                     | LESS => chkOrder rest
                           in chkOrder children end
                         else ()
                       fun matchAll ([], fldsRev, extsRev) = (List.rev fldsRev, List.rev extsRev)
                         | matchAll (t :: ts, fldsRev, extsRev) =
                             (case List.find (fn c => T.tagMatchesExpected (schema, #typ c, tagOfTlv t)) components of
                                  SOME c =>
                                    if List.exists (fn (nm, _) => nm = #name c) fldsRev then
                                      fail (Asn1Pos.Content, "E_SET_DUP_COMP",
                                            "duplicate SET component '" ^ #name c ^ "'")
                                    else
                                      let
                                        val fv = decodeTlv (cfg, schema, #typ c, t, fldsRev, NONE)
                                        val () =
                                          if isDer cfg orelse isCer cfg then
                                            case #defaultVal c of
                                                SOME dv =>
                                                  if T.equal (fv, T.schemaDefaultToTyped (schema, #typ c, dv)) then
                                                    fail (Asn1Pos.Canonical, "E_DER_DEFAULT_PRESENT",
                                                          "DER/CER forbids explicitly encoding DEFAULT value for SET component '" ^ #name c ^ "'")
                                                  else ()
                                              | NONE => ()
                                          else ()
                                      in matchAll (ts, (#name c, fv) :: fldsRev, extsRev) end
                                | NONE =>
                                    if extensible then matchAll (ts, fldsRev, Asn1.encodeTlvWith cfg t :: extsRev)
                                    else fail (Asn1Pos.Tag, "E_X690_SET_EXTRA", "unexpected component tag in SET"))
                       val (decodedFlds, exts) = matchAll (children, [], [])
                       (* Verify required fields present and inject DEFAULTs *)
                       val finalFlds =
                         List.foldr (fn (c, acc) =>
                           case List.find (fn (nm, _) => nm = #name c) decodedFlds of
                               SOME kv => kv :: acc
                             | NONE =>
                                 (case #defaultVal c of
                                      SOME dv => (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                                    | NONE =>
                                        if #optional c orelse isSome (#extensionGroup c) then acc
                                        else fail (Asn1Pos.Content, "E_X690_SET_MISSING",
                                                   "missing required SET component '" ^ #name c ^ "'")))
                           [] components
                     in
                       T.VSet {fields = finalFlds, unknownExtensions = exts}
                     end
               | _ => fail (Asn1Pos.Tag, "E_X690_SET", "SET must be constructed"))
        | P.TChoice {alternatives, ...} =>
            let
              val actualTag = tagOfTlv tlv
            in
              case List.find (fn a => T.tagMatchesExpected (schema, #typ a, actualTag)) alternatives of
                  SOME a => T.VChoice {alternative = #name a, value = decodeTlv (cfg, schema, #typ a, tlv, siblingFields, tblOpt)}
                | NONE => fail (Asn1Pos.Tag, "E_X690_CHOICE",
                                "tag " ^ Asn1Tag.toString actualTag ^ " matches no CHOICE alternative")
            end
        | _ => fail (Asn1Pos.Schema, "E_X690_UNSUPPORTED", "unsupported schema type in X.690 decoder")
    end

  and decodeOpen (cfg, schema, tblOpt, tlv, siblingFields) =
    let
      val raw = Asn1.encodeTlvWith cfg tlv
      val resolvedOpt =
        case tblOpt of
            SOME (objSet, relField :: _) =>
              (case List.find (fn (nm, _) => nm = relField) siblingFields of
                   SOME (_, keyTv) =>
                     (case typedToAsn1Key keyTv of
                          SOME keyAsn =>
                            (case Asn1Schema.resolveOpenType (schema, objSet, keyAsn) of
                                 SOME openTy => SOME (decodeTlv (cfg, schema, openTy, tlv, [], NONE))
                               | NONE => NONE)
                        | NONE => NONE)
                 | NONE => NONE)
          | _ => NONE
    in
      T.VOpen {resolved = resolvedOpt, raw = raw}
    end

  (* ---- Schema-Guided X.690 Encode ---- *)

  fun stripTrailingZeroBits (bs as {bytes, unusedBits} : Asn1.bit_string) =
    let
      val tot = Asn1.bitLength bs
      fun lastOne i =
        if i < 0 then 0
        else if Asn1.getBit (bs, i) then i + 1
        else lastOne (i - 1)
      val keep = lastOne (tot - 1)
      val nBytes = (keep + 7) div 8
      val unused = if keep = 0 then 0 else nBytes * 8 - keep
      val arr = Word8Array.array (nBytes, 0wx00)
      fun fill i =
        if i >= keep then ()
        else
          (if Asn1.getBit (bs, i) then
             let
               val bi = i div 8
               val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
             in Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask)) end
           else ();
           fill (i + 1))
      val () = fill 0
    in
      {bytes = Word8Array.vector arr, unusedBits = unused}
    end

  fun encodeToTlv (cfg, schema, ty, v) : Asn1.tlv =
    let
      val ty0 = T.derefType (schema, ty)
    in
      case ty0 of
          P.TConstrained {base, ...} => encodeToTlv (cfg, schema, base, v)
        | P.TTagged {tagClass, number, mode, inner} =>
            let val innerTlv = encodeToTlv (cfg, schema, inner, v)
            in
              case mode of
                  SOME Asn1Tag.Implicit => replaceOuterTag (innerTlv, tagClass, number)
                | _ =>
                    Asn1.TlvConstructed {
                      tag = {tagClass = tagClass, constructed = true, number = number},
                      children = [innerTlv]
                    }
            end
        | P.TBoolean =>
            (case v of T.VBool b => Asn1.toTlv cfg (Asn1.Bool b)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VBool"))
        | P.TInteger _ =>
            (case v of T.VInt k => Asn1.toTlv cfg (Asn1.Integer k)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VInt"))
        | P.TEnumerated _ =>
            (case v of T.VEnum {value, ...} => Asn1.toTlv cfg (Asn1.Enumerated value)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VEnum"))
        | P.TBitString {named} =>
            (case v of
                 T.VBitString bs =>
                   let val bs' = if (isDer cfg orelse isCer cfg) andalso not (null named)
                                 then stripTrailingZeroBits bs else bs
                   in Asn1.toTlv cfg (Asn1.BitString bs') end
               | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VBitString"))
        | P.TOctetString =>
            (case v of T.VOctetString bv => Asn1.toTlv cfg (Asn1.OctetString bv)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VOctetString"))
        | P.TNull =>
            (case v of T.VNull => Asn1.toTlv cfg Asn1.Null
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VNull"))
        | P.TOid =>
            (case v of T.VOid o' => Asn1.toTlv cfg (Asn1.Oid o')
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VOid"))
        | P.TRelOid =>
            (case v of T.VRelOid r => Asn1.toTlv cfg (Asn1.RelOid r)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VRelOid"))
        | P.TReal =>
            (case v of T.VReal r => Asn1.toTlv cfg (Asn1.Real r)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VReal"))
        | P.TString tg =>
            let val num = IntInf.toInt (#number tg)
            in
              case (num, v) of
                  (12, T.VString s) => Asn1.toTlv cfg (Asn1.Utf8String s)
                | (18, T.VString s) => Asn1.toTlv cfg (Asn1.NumericString s)
                | (19, T.VString s) => Asn1.toTlv cfg (Asn1.PrintableString s)
                | (22, T.VString s) => Asn1.toTlv cfg (Asn1.IA5String s)
                | (26, T.VString s) => Asn1.toTlv cfg (Asn1.VisibleString s)
                | (28, T.VString s) => Asn1.toTlv cfg (Asn1.UniversalString s)
                | (30, T.VString s) => Asn1.toTlv cfg (Asn1.BmpString s)
                | (7, T.VString s) => Asn1.toTlv cfg (Asn1.ObjectDescriptor s)
                | (20, T.VRawString bv) => Asn1.toTlv cfg (Asn1.TeletexString bv)
                | (20, T.VString s) => Asn1.toTlv cfg (Asn1.TeletexString (Byte.stringToBytes s))
                | (21, T.VRawString bv) => Asn1.toTlv cfg (Asn1.VideotexString bv)
                | (25, T.VRawString bv) => Asn1.toTlv cfg (Asn1.GraphicString bv)
                | (27, T.VRawString bv) => Asn1.toTlv cfg (Asn1.GeneralString bv)
                | (_, T.VString s) => Asn1.TlvPrimitive {tag = tg, bytes = Byte.stringToBytes s}
                | (_, T.VRawString bv) => Asn1.TlvPrimitive {tag = tg, bytes = bv}
                | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected string typed_value")
            end
        | P.TUtcTime =>
            (case v of T.VUtcTime u => Asn1.toTlv cfg (Asn1.UtcTime u)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VUtcTime"))
        | P.TGeneralizedTime =>
            (case v of T.VGeneralizedTime g => Asn1.toTlv cfg (Asn1.GeneralizedTime g)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VGeneralizedTime"))
        | P.TTime =>
            (case v of T.VString s => Asn1.toTlv cfg (Asn1.Time s)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VString for TIME"))
        | P.TDate =>
            (case v of T.VDate d => Asn1.toTlv cfg (Asn1.Date d)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VDate"))
        | P.TTimeOfDay =>
            (case v of T.VTimeOfDay t => Asn1.toTlv cfg (Asn1.TimeOfDay t)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VTimeOfDay"))
        | P.TDateTime =>
            (case v of T.VDateTime p => Asn1.toTlv cfg (Asn1.DateTime p)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VDateTime"))
        | P.TDuration =>
            (case v of T.VDuration d => Asn1.toTlv cfg (Asn1.Duration d)
                     | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VDuration"))
        | P.TAny _ => encodeOpen (cfg, v)
        | P.TOpenType _ => encodeOpen (cfg, v)
        | P.TSequenceOf {elemType, ...} =>
            (case v of
                 T.VSequenceOf xs =>
                   Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag,
                                        children = List.map (fn x => encodeToTlv (cfg, schema, elemType, x)) xs}
               | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VSequenceOf"))
        | P.TSetOf {elemType, ...} =>
            (case v of
                 T.VSetOf xs =>
                   let
                     val tlvs = List.map (fn x => encodeToTlv (cfg, schema, elemType, x)) xs
                     val ordered =
                       if isDer cfg orelse isCer cfg then
                         let
                           val pairs = List.map (fn t => (t, Asn1.encodeTlvDer t)) tlvs
                         in List.map #1 (ListSort.sort (fn ((_, a), (_, b)) => Asn1Util.compareBytes (a, b)) pairs) end
                       else tlvs
                   in Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = ordered} end
               | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VSetOf"))
        | P.TSequence {components, ...} =>
            (case v of
                 T.VSequence {fields, unknownExtensions} =>
                   let
                     fun encComp (c : P.component) =
                       case List.find (fn (nm, _) => nm = #name c) fields of
                           NONE =>
                             if #optional c orelse isSome (#defaultVal c) orelse isSome (#extensionGroup c) then []
                             else fail (Asn1Pos.Serialization, "E_X690_MISSING", "missing required field '" ^ #name c ^ "'")
                         | SOME (_, fv) =>
                             let
                               val omit =
                                 if isDer cfg orelse isCer cfg then
                                   case #defaultVal c of
                                       SOME dv => T.equal (fv, T.schemaDefaultToTyped (schema, #typ c, dv))
                                     | NONE => false
                                 else false
                             in
                               if omit then [] else [encodeToTlv (cfg, schema, #typ c, fv)]
                             end
                     val body = List.concat (List.map encComp components)
                     val exts = List.map (Asn1.parseTlvWith cfg) unknownExtensions
                   in
                     Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = body @ exts}
                   end
               | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VSequence"))
        | P.TSet {components, ...} =>
            (case v of
                 T.VSet {fields, unknownExtensions} =>
                   let
                     fun encComp (c : P.component) =
                       case List.find (fn (nm, _) => nm = #name c) fields of
                           NONE =>
                             if #optional c orelse isSome (#defaultVal c) orelse isSome (#extensionGroup c) then []
                             else fail (Asn1Pos.Serialization, "E_X690_MISSING", "missing required SET field '" ^ #name c ^ "'")
                         | SOME (_, fv) =>
                             let
                               val omit =
                                 if isDer cfg orelse isCer cfg then
                                   case #defaultVal c of
                                       SOME dv => T.equal (fv, T.schemaDefaultToTyped (schema, #typ c, dv))
                                     | NONE => false
                                 else false
                             in
                               if omit then [] else [encodeToTlv (cfg, schema, #typ c, fv)]
                             end
                     val rawChildren = List.concat (List.map encComp components)
                                       @ List.map (Asn1.parseTlvWith cfg) unknownExtensions
                     val ordered =
                       if isDer cfg orelse isCer cfg then
                         ListSort.sort (fn (a, b) => Asn1Tag.compareCanonical (tagOfTlv a, tagOfTlv b)) rawChildren
                       else rawChildren
                   in
                     Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = ordered}
                   end
               | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VSet"))
        | P.TChoice {alternatives, ...} =>
            (case v of
                 T.VChoice {alternative, value} =>
                   (case List.find (fn a => #name a = alternative) alternatives of
                        SOME a => encodeToTlv (cfg, schema, #typ a, value)
                      | NONE => fail (Asn1Pos.Serialization, "E_X690_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
               | _ => fail (Asn1Pos.Serialization, "E_X690_ENC", "expected VChoice"))
        | _ => fail (Asn1Pos.Serialization, "E_X690_UNSUPPORTED", "unsupported schema type in X.690 encoder")
    end

  and encodeOpen (cfg, v) =
    case v of
        T.VOpen {raw, ...} => Asn1.parseTlvWith cfg raw
      | _ => fail (Asn1Pos.Serialization, "E_X690_OPEN", "expected VOpen for ANY/open type")

  fun decode (cfg, target as {schema, ...} : T.target, bytes) =
    let
      val rootTy = T.lookupRoot target
      val tlv = Asn1.parseTlvWith cfg bytes
    in
      decodeTlv (cfg, schema, rootTy, tlv, [], NONE)
    end

  fun encode (cfg, target as {schema, ...} : T.target, v) =
    let
      val rootTy = T.lookupRoot target
      val tlv = encodeToTlv (cfg, schema, rootTy, v)
    in
      Asn1.encodeTlvWith cfg tlv
    end
end
