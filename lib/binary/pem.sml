(* RFC 7468 Privacy-Enhanced Mail (PEM) textual encapsulation codec
   (relocated out of `lib/asn1` into zero-dependency `lib/binary`).

   Implements: PEM *)
structure Pem :> PEM =
struct
  type block = {
    label : string,
    headers : (string * string) list,
    bytes : Word8Vector.vector
  }

  type encode_options = {
    lineWidth : int,
    crlf : bool
  }

  exception PemError of {offset : int, message : string}

  val defaultOptions : encode_options = {
    lineWidth = 64,
    crlf = false
  }

  fun fail (offset : int, message : string) : 'a =
    raise PemError {offset = offset, message = message}

  fun isAsciiWs (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i < n andalso isAsciiWs (String.sub (s, i)) then left (i + 1) else i
      fun right j =
        if j > 0 andalso isAsciiWs (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if i >= j then "" else String.substring (s, i, j - i)
    end

  fun validateLabel (lbl : string, off : int) : unit =
    let
      val n = String.size lbl
      val () =
        if n = 0 then fail (off, "empty PEM label")
        else if String.sub (lbl, 0) = #" " orelse String.sub (lbl, n - 1) = #" "
                orelse String.sub (lbl, 0) = #"-" orelse String.sub (lbl, n - 1) = #"-"
        then fail (off, "PEM label cannot start or end with space or '-'")
        else ()
      fun loop i prevSep =
        if i >= n then ()
        else
          let
            val c = String.sub (lbl, i)
            val k = Char.ord c
          in
            if k < 0x20 orelse k > 0x7E then
              fail (off, "non-printable character in PEM label")
            else if c = #" " orelse c = #"-" then
              if prevSep then fail (off, "consecutive space/hyphen in PEM label")
              else loop (i + 1) true
            else loop (i + 1) false
          end
    in
      loop 0 false
    end

  fun isValidHeaderName (name : string) : bool =
    let
      val n = String.size name
      fun loop i =
        if i >= n then true
        else
          let
            val c = String.sub (name, i)
            val k = Char.ord c
          in
            if k < 0x21 orelse k > 0x7E orelse c = #":" then false
            else loop (i + 1)
          end
    in
      n > 0 andalso loop 0
    end

  fun isValidHeaderValue (v : string) : bool =
    let
      val n = String.size v
      fun loop i =
        if i >= n then true
        else
          let
            val c = String.sub (v, i)
            val k = Char.ord c
          in
            if (k >= 0x20 andalso k <= 0x7E) orelse c = #"\t" then loop (i + 1)
            else false
          end
    in
      loop 0
    end

  fun validateHeader (k : string, v : string, off : int) : unit =
    if not (isValidHeaderName k) then
      fail (off, "invalid PEM header name '" ^ k ^ "'")
    else if not (isValidHeaderValue v) then
      fail (off, "invalid character in PEM header value for '" ^ k ^ "'")
    else ()

  fun splitLinesWithOffsets (text : string) : (string * int) list =
    let
      val n = String.size text
      fun loop i start acc =
        if i >= n then
          if start < n then List.rev ((String.substring (text, start, n - start), start) :: acc)
          else List.rev acc
        else
          let val c = String.sub (text, i)
          in
            if c = #"\n" then
              loop (i + 1) (i + 1) ((String.substring (text, start, i - start), start) :: acc)
            else if c = #"\r" then
              let
                val next = if i + 1 < n andalso String.sub (text, i + 1) = #"\n" then i + 2 else i + 1
              in
                loop next next ((String.substring (text, start, i - start), start) :: acc)
              end
            else loop (i + 1) start acc
          end
    in
      loop 0 0 []
    end

  fun parseBegin (line : string) : string option =
    if String.isPrefix "-----BEGIN " line
       andalso String.isSuffix "-----" line
       andalso String.size line > 16
    then SOME (String.substring (line, 11, String.size line - 16))
    else NONE

  fun parseEnd (line : string) : string option =
    if String.isPrefix "-----END " line
       andalso String.isSuffix "-----" line
       andalso String.size line > 14
    then SOME (String.substring (line, 9, String.size line - 14))
    else NONE

  fun parseHeaderLine (line : string) : (string * string) option =
    let
      val n = String.size line
      fun findColon i =
        if i >= n then NONE
        else if String.sub (line, i) = #":" then SOME i
        else findColon (i + 1)
    in
      case findColon 0 of
        NONE => NONE
      | SOME c =>
          let
            val k = trimAscii (String.substring (line, 0, c))
            val v = trimAscii (String.substring (line, c + 1, n - c - 1))
          in
            if isValidHeaderName k andalso isValidHeaderValue v then SOME (k, v)
            else NONE
          end
    end

  fun decodeScan (text : string, firstOnly : bool) : block list =
    let
      val lines = splitLinesWithOffsets text

      fun scanOutside ([], blocksRev) = List.rev blocksRev
        | scanOutside ((line, off) :: rest, blocksRev) =
            let
              val t = trimAscii line
            in
              case parseBegin t of
                NONE => scanOutside (rest, blocksRev)
              | SOME lbl =>
                  (validateLabel (lbl, off);
                   scanInside (rest, lbl, off, [], [], false, blocksRev))
            end

      and scanInside ([], lbl, beginOff, _, _, _, _) =
            fail (beginOff, "missing -----END " ^ lbl ^ "-----")
        | scanInside ((line, off) :: rest, lbl, beginOff, hdrsRev, b64LinesRev, seenBody, blocksRev) =
            let
              val t = trimAscii line
            in
              case parseEnd t of
                SOME endLbl =>
                  if endLbl <> lbl then
                    fail (off, "PEM END label '" ^ endLbl ^ "' does not match BEGIN '" ^ lbl ^ "'")
                  else
                    let
                      val joined = String.concat (List.rev b64LinesRev)
                      val decoded =
                        case Base64.decodeWith Base64.standardStrict joined of
                          SOME bv => bv
                        | NONE => fail (beginOff, "invalid Base64 in PEM block '" ^ lbl ^ "'")
                      val blk : block = {
                        label = lbl,
                        headers = List.rev hdrsRev,
                        bytes = decoded
                      }
                    in
                      if firstOnly then [blk]
                      else scanOutside (rest, blk :: blocksRev)
                    end
              | NONE =>
                  if t = "" then
                    scanInside (rest, lbl, beginOff, hdrsRev, b64LinesRev, true, blocksRev)
                  else if not seenBody andalso String.isSubstring ":" t then
                    (case parseHeaderLine t of
                       SOME kv => scanInside (rest, lbl, beginOff, kv :: hdrsRev, b64LinesRev, false, blocksRev)
                     | NONE => scanInside (rest, lbl, beginOff, hdrsRev, t :: b64LinesRev, true, blocksRev))
                  else
                    scanInside (rest, lbl, beginOff, hdrsRev, t :: b64LinesRev, true, blocksRev)
            end
    in
      scanOutside (lines, [])
    end

  fun decodeAll (s : string) : block list = decodeScan (s, false)

  fun decode (s : string) : block =
    case decodeScan (s, true) of
      blk :: _ => blk
    | [] => fail (0, "no PEM block found in input")

  fun encodeWith ({lineWidth, crlf} : encode_options)
                 ({label, headers, bytes} : block) : string =
    let
      val () = validateLabel (label, 0)
      val () = List.app (fn (k, v) => validateHeader (k, v, 0)) headers
      val eol = if crlf then "\r\n" else "\n"
      val width = Int.max (4, lineWidth)
      val b64 = Base64.encode bytes
      val n = String.size b64
      val hdrAcc =
        if null headers then []
        else
          eol :: List.rev (List.map (fn (k, v) => k ^ ": " ^ v ^ eol) headers)
      fun wrap (i, acc) =
        if i >= n then acc
        else
          let
            val take = Int.min (width, n - i)
            val chunk = String.substring (b64, i, take) ^ eol
          in
            wrap (i + take, chunk :: acc)
          end
      val acc0 = "-----BEGIN " ^ label ^ "-----" ^ eol :: nil
      val acc1 = hdrAcc @ acc0
      val acc2 = wrap (0, acc1)
      val acc3 = ("-----END " ^ label ^ "-----" ^ eol) :: acc2
    in
      String.concat (List.rev acc3)
    end

  fun encode (blk : block) : string = encodeWith defaultOptions blk

  fun encodeAll (blks : block list) : string =
    String.concat (List.map encode blks)
end
