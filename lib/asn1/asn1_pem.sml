(* Internal RFC 7468 PEM parser and encoder built on lib/binary Base64. *)
structure Asn1Pem =
struct
  type pem_block = {
    label : string,
    headers : (string * string) list,
    bytes : Word8Vector.vector
  }

  fun fail (cat, code, msg, lineNo) =
    let val p = {byteOffset = 0, bitOffset = 0, line = lineNo, column = 1}
    in
      raise Asn1Pos.Asn1Error {
        category = cat, code = code, message = msg,
        span = {source = NONE, startPos = p, endPos = p}, context = NONE
      }
    end

  (* RFC 7468 section 3 labelchar = %x21-2C / %x2E-7E (no '-', no control);
     spaces/hyphens allowed only between non-space/non-hyphen characters. *)
  fun validateLabel (lbl, lineNo) =
    let
      val n = size lbl
      val () =
        if n = 0 then fail (Asn1Pos.Pem, "E_PEM_LABEL", "empty PEM label", lineNo)
        else if String.sub (lbl, 0) = #" " orelse String.sub (lbl, n - 1) = #" "
                orelse String.sub (lbl, 0) = #"-" orelse String.sub (lbl, n - 1) = #"-"
        then fail (Asn1Pos.Pem, "E_PEM_LABEL", "PEM label cannot start or end with space or '-'", lineNo)
        else ()
      fun loop i prevSep =
        if i >= n then ()
        else
          let
            val c = String.sub (lbl, i)
            val k = ord c
          in
            if k < 0x20 orelse k > 0x7E then
              fail (Asn1Pos.Pem, "E_PEM_LABEL", "non-printable character in PEM label", lineNo)
            else if c = #" " orelse c = #"-" then
              if prevSep then
                fail (Asn1Pos.Pem, "E_PEM_LABEL", "consecutive space/hyphen in PEM label", lineNo)
              else loop (i + 1) true
            else loop (i + 1) false
          end
    in
      loop 0 false
    end

  fun splitLines text =
    let
      val n = size text
      fun loop i start acc =
        if i >= n then
          if start <= n then List.rev (String.substring (text, start, n - start) :: acc)
          else List.rev acc
        else if String.sub (text, i) = #"\n" then
          let
            val endI = if i > start andalso String.sub (text, i - 1) = #"\r" then i - 1 else i
          in
            loop (i + 1) (i + 1) (String.substring (text, start, endI - start) :: acc)
          end
        else loop (i + 1) start acc
    in
      loop 0 0 []
    end

  fun parseBegin line =
    if Ascii.startsWith {prefix = "-----BEGIN ", text = line}
       andalso Ascii.endsWith {suffix = "-----", text = line}
       andalso size line > 16
    then SOME (String.substring (line, 11, size line - 16))
    else NONE

  fun parseEnd line =
    if Ascii.startsWith {prefix = "-----END ", text = line}
       andalso Ascii.endsWith {suffix = "-----", text = line}
       andalso size line > 14
    then SOME (String.substring (line, 9, size line - 14))
    else NONE

  fun parseHeaderLine line =
    let
      val n = size line
      fun findColon i =
        if i >= n then NONE
        else if String.sub (line, i) = #":" then SOME i
        else findColon (i + 1)
    in
      case findColon 0 of
          NONE => NONE
        | SOME c =>
            if c = 0 then NONE
            else SOME (Ascii.trim (String.substring (line, 0, c)),
                       Ascii.trim (String.substring (line, c + 1, n - c - 1)))
    end

  fun parseAll (cfg, text) =
    let
      val strict = Asn1Config.pemMode cfg = Asn1Config.PemStrict
      val maxBlocks = #maxPemBlocks (Asn1Config.limits cfg)
      val lines = splitLines text
      fun checkMax cnt lineNo =
        case maxBlocks of
            SOME lim =>
              if cnt > lim then
                fail (Asn1Pos.Limit, "E_MAX_PEM_BLOCKS", "PEM block count exceeds maxPemBlocks", lineNo)
              else ()
          | NONE => ()
      fun scanOutside ([], _, blocksRev) = List.rev blocksRev
        | scanOutside (line :: rest, ln, blocksRev) =
            let val t = if strict then line else Ascii.trim line
            in
              case parseBegin t of
                  NONE => scanOutside (rest, ln + 1, blocksRev)
                | SOME lbl =>
                    let
                      val () = validateLabel (lbl, ln)
                      val () = checkMax (length blocksRev + 1) ln
                    in
                      scanInside (rest, ln + 1, lbl, ln, [], [], false, blocksRev)
                    end
            end
      and scanInside ([], _, lbl, beginLn, _, _, _, _) =
            fail (Asn1Pos.Pem, "E_PEM_UNCLOSED", "missing -----END " ^ lbl ^ "-----", beginLn)
        | scanInside (line :: rest, ln, lbl, beginLn, hdrsRev, b64LinesRev, seenBody, blocksRev) =
            let val t = if strict then line else Ascii.trim line
            in
              case parseEnd t of
                  SOME endLbl =>
                    if endLbl <> lbl then
                      fail (Asn1Pos.Pem, "E_PEM_MISMATCH",
                            "PEM END label '" ^ endLbl ^ "' does not match BEGIN '" ^ lbl ^ "'", ln)
                    else
                      let
                        val bodyLines = List.rev b64LinesRev
                        val () =
                          if strict then
                            let
                              fun chk [] = ()
                                | chk [last] =
                                    if size last > 64 then
                                      fail (Asn1Pos.Pem, "E_PEM_LINE_WIDTH",
                                            "strict RFC 7468 Base64 line exceeds 64 chars", ln)
                                    else ()
                                | chk (l :: ls) =
                                    if size l <> 64 then
                                      fail (Asn1Pos.Pem, "E_PEM_LINE_WIDTH",
                                            "strict RFC 7468 non-final Base64 line must be 64 chars", ln)
                                    else chk ls
                            in chk bodyLines end
                          else ()
                        val joined = String.concat bodyLines
                        val opts = if strict then Base64.standardStrict else Base64.standardLenient
                        val decoded =
                          case Base64.decodeWith opts joined of
                              SOME bv => bv
                            | NONE => fail (Asn1Pos.Pem, "E_PEM_B64",
                                            "invalid Base64 in PEM block '" ^ lbl ^ "'", beginLn)
                        val blk : pem_block = {
                          label = lbl,
                          headers = List.rev hdrsRev,
                          bytes = decoded
                        }
                      in
                        scanOutside (rest, ln + 1, blk :: blocksRev)
                      end
                | NONE =>
                    if t = "" then
                      if strict andalso seenBody then
                        fail (Asn1Pos.Pem, "E_PEM_BLANK", "blank line inside strict RFC 7468 PEM body", ln)
                      else scanInside (rest, ln + 1, lbl, beginLn, hdrsRev, b64LinesRev, seenBody, blocksRev)
                    else if not seenBody andalso not strict andalso String.isSubstring ":" t then
                      (case parseHeaderLine t of
                           SOME kv => scanInside (rest, ln + 1, lbl, beginLn, kv :: hdrsRev, b64LinesRev, false, blocksRev)
                         | NONE => scanInside (rest, ln + 1, lbl, beginLn, hdrsRev, t :: b64LinesRev, true, blocksRev))
                    else if not seenBody andalso strict andalso String.isSubstring ":" t then
                      fail (Asn1Pos.Pem, "E_PEM_HEADER",
                            "RFC 7468 strict PEM forbids legacy encapsulation headers", ln)
                    else
                      scanInside (rest, ln + 1, lbl, beginLn, hdrsRev, t :: b64LinesRev, true, blocksRev)
            end
      val res = scanOutside (lines, 1, [])
    in
      res
    end

  fun parseOne (cfg, text) =
    case parseAll (cfg, text) of
        [blk] => blk
      | [] => fail (Asn1Pos.Pem, "E_PEM_NONE", "no PEM block found in input", 1)
      | _ => fail (Asn1Pos.Pem, "E_PEM_MULTI", "expected single PEM block, found multiple", 1)

  fun encodeBlock (emit : Asn1Config.emit_config, {label, headers, bytes} : pem_block) =
    let
      val () = validateLabel (label, 1)
      val eol = #lineEnding emit
      val width = Int.max (4, #pemLineWidth emit)
      val b64 = Base64.encode bytes
      val n = size b64
      val buf = CharBuf.new (n + 128)
      val () = CharBuf.pushString (buf, "-----BEGIN " ^ label ^ "-----" ^ eol)
      val () =
        if null headers then ()
        else
          (List.app (fn (k, v) => CharBuf.pushString (buf, k ^ ": " ^ v ^ eol)) headers;
           CharBuf.pushString (buf, eol))
      fun wrap i =
        if i >= n then ()
        else
          let val take = Int.min (width, n - i)
          in
            CharBuf.pushString (buf, String.substring (b64, i, take));
            CharBuf.pushString (buf, eol);
            wrap (i + take)
          end
      val () = wrap 0
      val () = CharBuf.pushString (buf, "-----END " ^ label ^ "-----" ^ eol)
    in
      CharBuf.contents buf
    end

  fun encodeAll (emit, blocks) =
    String.concat (List.map (fn b => encodeBlock (emit, b)) blocks)
end
