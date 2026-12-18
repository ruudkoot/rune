(* Internal shared utilities for lib/asn1: minimal two's-complement IntInf
   codecs, X.690 length codecs, byte-vector comparisons, and atomic POSIX I/O. *)
structure Asn1Util =
struct
  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val b256 = IntInf.fromInt 256

  fun err (cat, code, msg, span) =
    raise Asn1Pos.Asn1Error {
      category = cat,
      code = code,
      message = msg,
      span = span,
      context = NONE
    }

  fun errAt (cat, code, msg, off) =
    err (cat, code, msg, Asn1Pos.byteSpan (NONE, off, 1))

  (* Minimal signed two's-complement encoding per ITU-T X.690 section 8.3.2. *)
  fun encodeIntInfTwos n =
    if n = zero then Word8Vector.fromList [0wx00]
    else if IntInf.> (n, zero) then
      let
        fun loop k acc =
          if k = zero then
            (case acc of
                 w :: _ => if Word8.andb (w, 0wx80) <> 0wx00 then 0wx00 :: acc else acc
               | [] => [0wx00])
          else
            let val (q, r) = IntInf.quotRem (k, b256)
            in loop q (Word8.fromInt (IntInf.toInt r) :: acc) end
      in
        Word8Vector.fromList (loop n [])
      end
    else
      let
        (* For negative n, compute bytes of ~n - 1, invert each byte, ensure MSB is 1. *)
        val inv = IntInf.- (IntInf.~ n, one)
        fun loop k acc =
          if k = zero then
            (case acc of
                 w :: _ => if Word8.andb (w, 0wx80) = 0wx00 then 0wxFF :: acc else acc
               | [] => [0wxFF])
          else
            let
              val (q, r) = IntInf.quotRem (k, b256)
              val b = Word8.xorb (Word8.fromInt (IntInf.toInt r), 0wxFF)
            in
              loop q (b :: acc)
            end
      in
        Word8Vector.fromList (loop inv [])
      end

  (* Minimal unsigned big-endian encoding of non-negative IntInf. *)
  fun encodeIntInfUnsigned n =
    if IntInf.< (n, zero) then
      errAt (Asn1Pos.Content, "E_NEG_UNSIGNED", "negative integer in unsigned encoding", 0)
    else if n = zero then Word8Vector.fromList [0wx00]
    else
      let
        fun loop k acc =
          if k = zero then Word8Vector.fromList acc
          else
            let val (q, r) = IntInf.quotRem (k, b256)
            in loop q (Word8.fromInt (IntInf.toInt r) :: acc) end
      in
        loop n []
      end

  (* Strict X.690 section 8.3.2 minimal two's-complement decoder. *)
  fun decodeIntInfTwos (bytes, span) =
    let
      val n = Word8Vector.length bytes
      val () = if n = 0 then err (Asn1Pos.Content, "E_INT_EMPTY", "empty INTEGER content octets", span) else ()
      val b0 = Word8Vector.sub (bytes, 0)
      val () =
        if n >= 2 then
          let val b1 = Word8Vector.sub (bytes, 1)
          in
            if b0 = 0wx00 andalso Word8.andb (b1, 0wx80) = 0wx00 then
              err (Asn1Pos.Content, "E_INT_NONMIN", "non-minimal INTEGER with redundant leading 0x00", span)
            else if b0 = 0wxFF andalso Word8.andb (b1, 0wx80) <> 0wx00 then
              err (Asn1Pos.Content, "E_INT_NONMIN", "non-minimal INTEGER with redundant leading 0xFF", span)
            else ()
          end
        else ()
      val neg = Word8.andb (b0, 0wx80) <> 0wx00
      val init =
        if neg then IntInf.fromInt (Word8.toInt b0 - 256)
        else IntInf.fromInt (Word8.toInt b0)
      fun loop i acc =
        if i >= n then acc
        else
          let val b = IntInf.fromInt (Word8.toInt (Word8Vector.sub (bytes, i)))
          in loop (i + 1) (IntInf.+ (IntInf.* (acc, b256), b)) end
    in
      loop 1 init
    end

  (* Non-strict signed two's-complement decoder (for OER/PER fixed widths). *)
  fun decodeIntInfTwosRaw bytes =
    let
      val n = Word8Vector.length bytes
      val b0 = Word8Vector.sub (bytes, 0)
      val neg = Word8.andb (b0, 0wx80) <> 0wx00
      val init =
        if neg then IntInf.fromInt (Word8.toInt b0 - 256)
        else IntInf.fromInt (Word8.toInt b0)
      fun loop i acc =
        if i >= n then acc
        else loop (i + 1) (IntInf.+ (IntInf.* (acc, b256), IntInf.fromInt (Word8.toInt (Word8Vector.sub (bytes, i)))))
    in
      if n = 0 then zero else loop 1 init
    end

  fun decodeIntInfUnsigned bytes =
    let
      val n = Word8Vector.length bytes
      fun loop i acc =
        if i >= n then acc
        else loop (i + 1) (IntInf.+ (IntInf.* (acc, b256), IntInf.fromInt (Word8.toInt (Word8Vector.sub (bytes, i)))))
    in
      loop 0 zero
    end

  (* Minimal definite X.690 length encoding (always canonical DER/CER/BER). *)
  fun pushDefiniteLength (buf, len) =
    if len < 0 then errAt (Asn1Pos.Length, "E_LEN_NEG", "negative length", 0)
    else if len < 128 then ByteBuf.pushIntByte (buf, len)
    else
      let
        fun split k acc =
          if k = 0 then acc
          else split (k div 256) (Word8.fromInt (k mod 256) :: acc)
        val octets = split len []
        val count = length octets
      in
        ByteBuf.pushByte (buf, Word8.orb (0wx80, Word8.fromInt count));
        List.app (fn w => ByteBuf.pushByte (buf, w)) octets
      end

  fun encodeDefiniteLength len =
    let val buf = ByteBuf.new 8
    in pushDefiniteLength (buf, len); ByteBuf.toVector buf end

  fun compareBytes (a, b) =
    let
      val na = Word8Vector.length a
      val nb = Word8Vector.length b
      val lim = Int.min (na, nb)
      fun loop i =
        if i >= lim then Int.compare (na, nb)
        else
          let
            val wa = Word8Vector.sub (a, i)
            val wb = Word8Vector.sub (b, i)
          in
            if wa < wb then LESS
            else if wa > wb then GREATER
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun bytesEqual (a, b) = compareBytes (a, b) = EQUAL

  fun sliceBytes (v, off, len) =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  fun concatBytes vs = Word8Vector.concat vs

  fun readAllBytes path =
    (FileIo.readBytes path)
    handle IO.Io {name, ...} =>
      err (Asn1Pos.Io, "E_IO_OPEN", "cannot read file: " ^ name, Asn1Pos.emptySpan)

  fun readAllText path =
    (FileIo.readText path)
    handle IO.Io {name, ...} =>
      err (Asn1Pos.Io, "E_IO_OPEN", "cannot read file: " ^ name, Asn1Pos.emptySpan)

  fun writeBytesAtomic (path, bytes) =
    (FileIo.writeBytesAtomic (path, bytes))
    handle IO.Io {name, ...} =>
      err (Asn1Pos.Io, "E_IO_WRITE", "cannot write file atomically: " ^ name, Asn1Pos.emptySpan)

  fun writeTextAtomic (path, text) =
    (FileIo.writeTextAtomic (path, text))
    handle IO.Io {name, ...} =>
      err (Asn1Pos.Io, "E_IO_WRITE", "cannot write file atomically: " ^ name, Asn1Pos.emptySpan)

  (* ---- PEM Helpers Backed by lib/binary Pem ---- *)

  fun pemValidateLabel (lbl : string, ln : int) : unit =
    let
      val _ =
        (Pem.encode {label = lbl, headers = [], bytes = Word8Vector.fromList []})
        handle Pem.PemError {message, ...} =>
          let val p : Asn1Pos.pos = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = ln, column = 1}
          in
            err (Asn1Pos.Pem, "E_PEM_LABEL", message, {source = NONE, startPos = p, endPos = p})
          end
    in
      ()
    end

  fun pemParseBegin (line : string) : string option =
    if String.isPrefix "-----BEGIN " line andalso String.isSuffix "-----" line andalso size line > 16 then
      SOME (String.substring (line, 11, size line - 16))
    else NONE

  fun pemParseEnd (line : string) : string option =
    if String.isPrefix "-----END " line andalso String.isSuffix "-----" line andalso size line > 14 then
      SOME (String.substring (line, 9, size line - 14))
    else NONE

  fun pemParseHeaderLine (line : string) : (string * string) option =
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

  fun splitLinesForPem (s : string) : string list =
    let
      val n = size s
      fun lp i start acc =
        if i >= n then List.rev (if start <= n then String.substring (s, start, n - start) :: acc else acc)
        else if String.sub (s, i) = #"\n" then
          let val endI = if i > start andalso String.sub (s, i - 1) = #"\r" then i - 1 else i
          in lp (i + 1) (i + 1) (String.substring (s, start, endI - start) :: acc) end
        else lp (i + 1) start acc
    in
      lp 0 0 []
    end

  fun validatePemStrictLines (srcOpt : string option, text : string) : unit =
    let
      fun pemFail (code, msg, ln) =
        let val p : Asn1Pos.pos = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = ln, column = 1}
        in err (Asn1Pos.Pem, code, msg, {source = srcOpt, startPos = p, endPos = p}) end
      fun chkBody [] = ()
        | chkBody [last] =
            if size last > 64 then
              pemFail ("E_PEM_LINE_WIDTH", "strict RFC 7468 Base64 line exceeds 64 chars", 1)
            else ()
        | chkBody (l :: ls) =
            if size l <> 64 then
              pemFail ("E_PEM_LINE_WIDTH", "strict RFC 7468 non-final Base64 line must be 64 chars", 1)
            else chkBody ls
      fun scanOut ([], _) = ()
        | scanOut (line :: rest, ln) =
            case pemParseBegin line of
                NONE => scanOut (rest, ln + 1)
              | SOME _ => scanIn (rest, ln + 1, [], false)
      and scanIn ([], ln, _, _) =
            pemFail ("E_PEM_UNCLOSED", "unterminated PEM block", ln)
        | scanIn (line :: rest, ln, b64Rev, seenBody) =
            case pemParseEnd line of
                SOME _ => (chkBody (List.rev b64Rev); scanOut (rest, ln + 1))
              | NONE =>
                  if line = "" then
                    if seenBody then
                      pemFail ("E_PEM_BLANK", "blank line inside strict RFC 7468 PEM body", ln)
                    else scanIn (rest, ln + 1, b64Rev, seenBody)
                  else if not seenBody andalso String.isSubstring ":" line then
                    pemFail ("E_PEM_HEADER", "RFC 7468 strict PEM forbids legacy encapsulation headers", ln)
                  else scanIn (rest, ln + 1, line :: b64Rev, true)
    in
      scanOut (splitLinesForPem text, 1)
    end

  fun pemParseAll (cfg : Asn1Config.config, text : string) : Pem.block list =
    let
      val srcOpt = Asn1Config.sourceNameOf cfg
      val () =
        if Asn1Config.pemModeOf cfg = Asn1Config.PemStrict then
          validatePemStrictLines (srcOpt, text)
        else ()
      val blocks =
        (Pem.decodeAll text)
        handle Pem.PemError {offset, message} =>
          err (Asn1Pos.Pem, "E_PEM", message, Asn1Pos.byteSpan (srcOpt, offset, 0))
      val () =
        case #maxPemBlocks (Asn1Config.limitsOf cfg) of
            SOME lim =>
              if length blocks > lim then
                err (Asn1Pos.Limit, "E_MAX_PEM_BLOCKS", "PEM block count exceeds maxPemBlocks", Asn1Pos.emptySpan)
              else ()
          | NONE => ()
    in
      blocks
    end

  fun pemParseOne (cfg : Asn1Config.config, text : string) : Pem.block =
    case pemParseAll (cfg, text) of
        [blk] => blk
      | [] => err (Asn1Pos.Pem, "E_PEM_NONE", "no PEM block found in input", Asn1Pos.emptySpan)
      | _ => err (Asn1Pos.Pem, "E_PEM_MULTI", "expected single PEM block, found multiple", Asn1Pos.emptySpan)

  fun pemEncodeBlock (emit : Asn1Config.emit_config, blk : Pem.block) : string =
    (Pem.encodeWith {lineWidth = #pemLineWidth emit, crlf = #lineEnding emit = "\r\n"} blk)
    handle Pem.PemError {offset, message} =>
      err (Asn1Pos.Pem, "E_PEM_ENCODE", message, Asn1Pos.byteSpan (NONE, offset, 0))

  fun pemEncodeAll (emit : Asn1Config.emit_config, blks : Pem.block list) : string =
    String.concat (List.map (fn b => pemEncodeBlock (emit, b)) blks)
end
