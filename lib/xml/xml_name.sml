(* XML character classes, names and QNames (docs/plans/lib/xml.md, M4/M5). *)

(* Implements: XML_NAME *)
structure XmlName :> XML_NAME =
struct
  datatype version = V1_0 | V1_1

  type qname = {
    uri : string option,
    localName : string,
    prefix : string option
  }

  val xmlNamespace = "http://www.w3.org/XML/1998/namespace"
  val xmlnsNamespace = "http://www.w3.org/2000/xmlns/"

  fun isChar (V1_0, cp) =
        cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D
        orelse (cp >= 0x20 andalso cp <= 0xD7FF)
        orelse (cp >= 0xE000 andalso cp <= 0xFFFD)
        orelse (cp >= 0x10000 andalso cp <= 0x10FFFF)
    | isChar (V1_1, cp) =
        (cp >= 0x01 andalso cp <= 0xD7FF)
        orelse (cp >= 0xE000 andalso cp <= 0xFFFD)
        orelse (cp >= 0x10000 andalso cp <= 0x10FFFF)

  fun isRestrictedChar (V1_0, _) = false
    | isRestrictedChar (V1_1, cp) =
        (cp >= 0x01 andalso cp <= 0x08)
        orelse cp = 0x0B orelse cp = 0x0C
        orelse (cp >= 0x0E andalso cp <= 0x1F)
        orelse (cp >= 0x7F andalso cp <= 0x84)
        orelse (cp >= 0x86 andalso cp <= 0x9F)

  fun isWhitespace cp =
    cp = 0x20 orelse cp = 0x09 orelse cp = 0x0D orelse cp = 0x0A

  (* ASCII fast lookup: bit 1 = NameStartChar, bit 2 = NameChar *)
  val asciiTable : Word8.word vector =
    Vector.tabulate (128, fn i =>
      let
        val isStart =
          i = 0x3A (* : *)
          orelse (i >= 0x41 andalso i <= 0x5A) (* A-Z *)
          orelse i = 0x5F (* _ *)
          orelse (i >= 0x61 andalso i <= 0x7A) (* a-z *)
        val isCont =
          isStart
          orelse i = 0x2D (* - *)
          orelse i = 0x2E (* . *)
          orelse (i >= 0x30 andalso i <= 0x39) (* 0-9 *)
      in
        if isStart then 0w3
        else if isCont then 0w2
        else 0w0
      end)

  fun isNameStartNonAscii cp =
    (cp >= 0xC0 andalso cp <= 0xD6)
    orelse (cp >= 0xD8 andalso cp <= 0xF6)
    orelse (cp >= 0xF8 andalso cp <= 0x2FF)
    orelse (cp >= 0x370 andalso cp <= 0x37D)
    orelse (cp >= 0x37F andalso cp <= 0x1FFF)
    orelse (cp >= 0x200C andalso cp <= 0x200D)
    orelse (cp >= 0x2070 andalso cp <= 0x218F)
    orelse (cp >= 0x2C00 andalso cp <= 0x2FEF)
    orelse (cp >= 0x3001 andalso cp <= 0xD7FF)
    orelse (cp >= 0xF900 andalso cp <= 0xFDCF)
    orelse (cp >= 0xFDF0 andalso cp <= 0xFFFD)
    orelse (cp >= 0x10000 andalso cp <= 0xEFFFF)

  fun isNameStartChar cp =
    if cp < 0 then false
    else if cp < 128 then Word8.andb (Vector.sub (asciiTable, cp), 0w1) <> 0w0
    else isNameStartNonAscii cp

  fun isNameChar cp =
    if cp < 0 then false
    else if cp < 128 then Word8.andb (Vector.sub (asciiTable, cp), 0w2) <> 0w0
    else
      isNameStartNonAscii cp
      orelse cp = 0xB7
      orelse (cp >= 0x0300 andalso cp <= 0x036F)
      orelse (cp >= 0x203F andalso cp <= 0x2040)

  fun isName s =
    let val n = size s
    in
      if n = 0 then false
      else
        case Utf8.decode (s, 0) of
          NONE => false
        | SOME (cp, len) =>
            if not (isNameStartChar cp) then false
            else
              let
                fun loop i =
                  if i >= n then true
                  else
                    case Utf8.decode (s, i) of
                      NONE => false
                    | SOME (c, l) => isNameChar c andalso loop (i + l)
              in
                loop len
              end
    end

  fun isNmtoken s =
    let val n = size s
    in
      if n = 0 then false
      else
        let
          fun loop i =
            if i >= n then true
            else
              case Utf8.decode (s, i) of
                NONE => false
              | SOME (c, l) => isNameChar c andalso loop (i + l)
        in
          loop 0
        end
    end

  fun isNCName s =
    let val n = size s
    in
      if n = 0 then false
      else
        case Utf8.decode (s, 0) of
          NONE => false
        | SOME (cp, len) =>
            if cp = 0x3A orelse not (isNameStartChar cp) then false
            else
              let
                fun loop i =
                  if i >= n then true
                  else
                    case Utf8.decode (s, i) of
                      NONE => false
                    | SOME (c, l) => c <> 0x3A andalso isNameChar c andalso loop (i + l)
              in
                loop len
              end
    end

  fun splitQName s =
    let
      val n = size s
      fun findColon i =
        if i >= n then NONE
        else if String.sub (s, i) = #":" then SOME i
        else findColon (i + 1)
    in
      case findColon 0 of
        NONE => if isNCName s then SOME (NONE, s) else NONE
      | SOME idx =>
          let
            val p = String.substring (s, 0, idx)
            val l = String.extract (s, idx + 1, NONE)
          in
            if isNCName p andalso isNCName l then SOME (SOME p, l) else NONE
          end
    end

  fun equalExpanded (a : qname, b : qname) =
    #uri a = #uri b andalso #localName a = #localName b

  fun compareOpt (NONE, NONE) = EQUAL
    | compareOpt (NONE, SOME _) = LESS
    | compareOpt (SOME _, NONE) = GREATER
    | compareOpt (SOME a, SOME b) = String.compare (a, b)

  fun compareExpanded (a : qname, b : qname) =
    case compareOpt (#uri a, #uri b) of
      EQUAL => String.compare (#localName a, #localName b)
    | ord => ord

  fun qualifiedName ({prefix = SOME p, localName, ...} : qname) = p ^ ":" ^ localName
    | qualifiedName ({prefix = NONE, localName, ...} : qname) = localName
end
