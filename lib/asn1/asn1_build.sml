(* Implements: ASN1_BUILD *)
structure Asn1Build :> ASN1_BUILD =
struct
  val sp = Asn1Pos.emptySpan

  fun bool b = Asn1.Bool b
  fun int n = Asn1.Integer (IntInf.fromInt n)
  fun intInf n = Asn1.Integer n
  fun enumerated n = Asn1.Enumerated (IntInf.fromInt n)
  val null = Asn1.Null
  fun octetString bv = Asn1.OctetString bv
  fun octetStringFromAscii s = Asn1.OctetString (Byte.stringToBytes s)
  fun real x = Asn1.Real (Asn1.realFromIeee x)
  fun oid arcs = Asn1.Oid (Asn1Oid.fromInts arcs)
  fun oidFromString s = Asn1.Oid (Asn1Oid.parse s)
  fun relOid arcs = Asn1.RelOid (Asn1Oid.relFromIntInfs (List.map IntInf.fromInt arcs))

  fun bitString (bytes, unusedBits) =
    let
      val n = Word8Vector.length bytes
      val () =
        if unusedBits < 0 orelse unusedBits > 7 then
          Asn1Util.err (Asn1Pos.Content, "E_BITSTR_UNUSED", "unusedBits must be 0..7", sp)
        else if n = 0 andalso unusedBits <> 0 then
          Asn1Util.err (Asn1Pos.Content, "E_BITSTR_UNUSED", "empty BIT STRING must have 0 unusedBits", sp)
        else if n > 0 andalso unusedBits > 0 then
          let
            val mask = Word8.- (Word8.<< (0wx01, Word.fromInt unusedBits), 0wx01)
            val last = Word8Vector.sub (bytes, n - 1)
          in
            if Word8.andb (last, mask) <> 0wx00 then
              Asn1Util.err (Asn1Pos.Canonical, "E_BITSTR_PAD", "trailing unused bits must be zero", sp)
            else ()
          end
        else ()
    in
      Asn1.BitString {bytes = bytes, unusedBits = unusedBits}
    end

  fun bitStringFromBools bits =
    let
      val nb = length bits
      val nBytes = (nb + 7) div 8
      val unused = if nb = 0 then 0 else nBytes * 8 - nb
      val arr = Word8Array.array (nBytes, 0wx00)
      fun fill _ [] = ()
        | fill i (b :: rest) =
            (if b then
               let
                 val bi = i div 8
                 val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
               in
                 Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask))
               end
             else ();
             fill (i + 1) rest)
      val () = fill 0 bits
    in
      Asn1.BitString {bytes = Word8Array.vector arr, unusedBits = unused}
    end

  fun namedBits bits =
    let
      fun stripRev [] = []
        | stripRev (false :: rest) = stripRev rest
        | stripRev xs = List.rev xs
    in
      bitStringFromBools (stripRev (List.rev bits))
    end

  fun utf8String s = Asn1.Utf8String (Asn1Strings.validateUtf8 (s, sp))
  fun printableString s = Asn1.PrintableString (Asn1Strings.validatePrintable (s, sp))
  fun numericString s = Asn1.NumericString (Asn1Strings.validateNumeric (s, sp))
  fun ia5String s = Asn1.IA5String (Asn1Strings.validateIA5 (s, sp))
  fun visibleString s = Asn1.VisibleString (Asn1Strings.validateVisible (s, sp))
  fun bmpString s = (ignore (Asn1Strings.encodeBmp (s, sp)); Asn1.BmpString s)
  fun universalString s = (ignore (Asn1Strings.encodeUniversal (s, sp)); Asn1.UniversalString s)

  fun utcTime inst = Asn1.UtcTime (Asn1Time.utcTimeFromInstant inst)
  fun generalizedTime inst = Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst)
  fun date d = Asn1.Date d
  fun timeOfDay t = Asn1.TimeOfDay t
  fun dateTime p = Asn1.DateTime p
  fun duration d = Asn1.Duration d

  fun sequence vs = Asn1.Sequence vs
  fun set vs = Asn1.Set vs

  fun setOfDer vs =
    let
      val pairs = List.map (fn v => (v, Asn1.encodeDer v)) vs
      val sorted = ListSort.sort (fn ((_, a), (_, b)) => Asn1Util.compareBytes (a, b)) pairs
    in
      Asn1.Set (List.map #1 sorted)
    end

  fun explicit (cls, num, v) =
    Asn1.Tagged {tag = Asn1Tag.make (cls, true, num), explicit = true, inner = v}

  fun implicit (cls, num, v) =
    let
      val isCon =
        case v of
            Asn1.Sequence _ => true
          | Asn1.Set _ => true
          | Asn1.Tagged {explicit = true, ...} => true
          | Asn1.Tagged {tag, ...} => #constructed tag
          | Asn1.RawTlv (Asn1.TlvConstructed _) => true
          | _ => false
    in
      Asn1.Tagged {tag = Asn1Tag.make (cls, isCon, num), explicit = false, inner = v}
    end

  fun contextExplicit (num, v) = explicit (Asn1Tag.Context, num, v)
  fun contextImplicit (num, v) = implicit (Asn1Tag.Context, num, v)

  fun opt (SOME v) = [v]
    | opt NONE = []

  fun pem {label, der} =
    (Asn1Util.pemValidateLabel (label, 1);
     {label = label, headers = [], bytes = der})
end
