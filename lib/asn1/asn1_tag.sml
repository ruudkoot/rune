(* Implements: ASN1_TAG *)
structure Asn1Tag :> ASN1_TAG =
struct
  datatype tag_class =
      Universal
    | Application
    | Context
    | Private

  datatype tag_mode = Explicit | Implicit

  type tag = {
    tagClass : tag_class,
    constructed : bool,
    number : IntInf.int
  }

  fun tagFail (code, msg, off) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Tag,
      code = code,
      message = msg,
      span = Asn1Pos.byteSpan (NONE, off, 1),
      context = NONE
    }

  fun makeInf (cls, constructed, n) : tag =
    if IntInf.< (n, IntInf.fromInt 0) then
      tagFail ("E_NEG_TAG", "ASN.1 tag number must be non-negative", 0)
    else
      {tagClass = cls, constructed = constructed, number = n}

  fun make (cls, constructed, n) = makeInf (cls, constructed, IntInf.fromInt n)
  fun context (c, n) = make (Context, c, n)
  fun application (c, n) = make (Application, c, n)
  fun privateTag (c, n) = make (Private, c, n)

  fun univ (c, n) : tag = {tagClass = Universal, constructed = c, number = IntInf.fromInt n}

  val boolTag = univ (false, 1)
  val integerTag = univ (false, 2)
  val bitStringTag = univ (false, 3)
  val octetStringTag = univ (false, 4)
  val nullTag = univ (false, 5)
  val oidTag = univ (false, 6)
  val objectDescriptorTag = univ (false, 7)
  val externalTag = univ (true, 8)
  val realTag = univ (false, 9)
  val enumeratedTag = univ (false, 10)
  val embeddedPdvTag = univ (true, 11)
  val utf8StringTag = univ (false, 12)
  val relOidTag = univ (false, 13)
  val timeTag = univ (false, 14)
  val sequenceTag = univ (true, 16)
  val setTag = univ (true, 17)
  val numericStringTag = univ (false, 18)
  val printableStringTag = univ (false, 19)
  val teletexStringTag = univ (false, 20)
  val videotexStringTag = univ (false, 21)
  val ia5StringTag = univ (false, 22)
  val utcTimeTag = univ (false, 23)
  val generalizedTimeTag = univ (false, 24)
  val graphicStringTag = univ (false, 25)
  val visibleStringTag = univ (false, 26)
  val generalStringTag = univ (false, 27)
  val universalStringTag = univ (false, 28)
  val characterStringTag = univ (true, 29)
  val bmpStringTag = univ (false, 30)
  val dateTag = univ (false, 31)
  val timeOfDayTag = univ (false, 32)
  val dateTimeTag = univ (false, 33)
  val durationTag = univ (false, 34)

  fun classRank Universal = 0
    | classRank Application = 1
    | classRank Context = 2
    | classRank Private = 3

  fun sameIdentity (a : tag, b : tag) =
    #tagClass a = #tagClass b andalso #number a = #number b

  fun equal (a : tag, b : tag) =
    #tagClass a = #tagClass b
    andalso #constructed a = #constructed b
    andalso #number a = #number b

  fun compareCanonical (a : tag, b : tag) =
    case Int.compare (classRank (#tagClass a), classRank (#tagClass b)) of
        EQUAL => IntInf.compare (#number a, #number b)
      | ord => ord

  val zero = IntInf.fromInt 0
  val thirtyOne = IntInf.fromInt 31
  val base128 = IntInf.fromInt 128

  fun encodeTag (t : tag) =
    let
      val () = if IntInf.< (#number t, zero) then
                 tagFail ("E_NEG_TAG", "negative tag number", 0)
               else ()
      val clsBits = Word8.<< (Word8.fromInt (classRank (#tagClass t)), 0w6)
      val conBit = if #constructed t then 0wx20 else 0wx00
      val prefix = Word8.orb (clsBits, conBit)
    in
      if IntInf.< (#number t, thirtyOne) then
        Word8Vector.fromList [Word8.orb (prefix, Word8.fromInt (IntInf.toInt (#number t)))]
      else
        let
          fun split k acc =
            let
              val (q, r) = IntInf.quotRem (k, base128)
              val w = Word8.fromInt (IntInf.toInt r)
              val acc' = if null acc then [w] else Word8.orb (0wx80, w) :: acc
            in
              if q = zero then acc' else split q acc'
            end
          val lead = Word8.orb (prefix, 0wx1F)
        in
          Word8Vector.fromList (lead :: split (#number t) [])
        end
    end

  fun decodeClass b =
    case Word8.toInt (Word8.>> (b, 0w6)) of
        0 => Universal
      | 1 => Application
      | 2 => Context
      | _ => Private

  fun decodeTag (bytes, offset) =
    let
      val n = Word8Vector.length bytes
    in
      if offset < 0 orelse offset >= n then
        tagFail ("E_TAG_EOF", "unexpected end of input while reading tag", offset)
      else
        let
          val b0 = Word8Vector.sub (bytes, offset)
          val cls = decodeClass b0
          val constructed = Word8.andb (b0, 0wx20) <> 0wx00
          val low = Word8.toInt (Word8.andb (b0, 0wx1F))
        in
          if low < 31 then
            ({tagClass = cls, constructed = constructed, number = IntInf.fromInt low}, offset + 1)
          else
            let
              fun loop i acc count =
                if i >= n then
                  tagFail ("E_TAG_TRUNC", "truncated high-tag-number encoding", offset)
                else if count > 16 then
                  tagFail ("E_TAG_HUGE", "high-tag-number exceeds 16 octets", i)
                else
                  let
                    val b = Word8Vector.sub (bytes, i)
                    val v = Word8.toInt (Word8.andb (b, 0wx7F))
                    val more = Word8.andb (b, 0wx80) <> 0wx00
                    val () =
                      if count = 0 andalso b = 0wx80 then
                        tagFail ("E_TAG_NONMIN", "non-minimal high-tag-number with leading 0x80", i)
                      else ()
                    val acc' = IntInf.+ (IntInf.* (acc, base128), IntInf.fromInt v)
                  in
                    if more then loop (i + 1) acc' (count + 1)
                    else if IntInf.< (acc', thirtyOne) then
                      tagFail ("E_TAG_NONMIN", "tag number < 31 encoded in long form", offset)
                    else
                      ({tagClass = cls, constructed = constructed, number = acc'}, i + 1)
                  end
            in
              loop (offset + 1) zero 0
            end
        end
    end

  fun univName n =
    case n of
        1 => SOME "BOOLEAN"
      | 2 => SOME "INTEGER"
      | 3 => SOME "BIT STRING"
      | 4 => SOME "OCTET STRING"
      | 5 => SOME "NULL"
      | 6 => SOME "OBJECT IDENTIFIER"
      | 7 => SOME "ObjectDescriptor"
      | 8 => SOME "EXTERNAL"
      | 9 => SOME "REAL"
      | 10 => SOME "ENUMERATED"
      | 11 => SOME "EMBEDDED PDV"
      | 12 => SOME "UTF8String"
      | 13 => SOME "RELATIVE-OID"
      | 14 => SOME "TIME"
      | 16 => SOME "SEQUENCE"
      | 17 => SOME "SET"
      | 18 => SOME "NumericString"
      | 19 => SOME "PrintableString"
      | 20 => SOME "TeletexString"
      | 21 => SOME "VideotexString"
      | 22 => SOME "IA5String"
      | 23 => SOME "UTCTime"
      | 24 => SOME "GeneralizedTime"
      | 25 => SOME "GraphicString"
      | 26 => SOME "VisibleString"
      | 27 => SOME "GeneralString"
      | 28 => SOME "UniversalString"
      | 29 => SOME "CHARACTER STRING"
      | 30 => SOME "BMPString"
      | 31 => SOME "DATE"
      | 32 => SOME "TIME-OF-DAY"
      | 33 => SOME "DATE-TIME"
      | 34 => SOME "DURATION"
      | _ => NONE

  fun toString (t : tag) =
    let
      val numStr = IntInf.toString (#number t)
      val cSuffix = if #constructed t then " CONSTRUCTED" else ""
    in
      case #tagClass t of
          Universal =>
            let
              val nm =
                if IntInf.<= (#number t, IntInf.fromInt 34) then
                  (case univName (IntInf.toInt (#number t)) of
                       SOME s => " (" ^ s ^ ")"
                     | NONE => "")
                else ""
            in
              "UNIVERSAL " ^ numStr ^ nm
            end
        | Application => "[APPLICATION " ^ numStr ^ "]" ^ cSuffix
        | Context => "[" ^ numStr ^ "]" ^ cSuffix
        | Private => "[PRIVATE " ^ numStr ^ "]" ^ cSuffix
    end
end
