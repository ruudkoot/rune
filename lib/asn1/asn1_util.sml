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
    let
      val ins =
        (BinIO.openIn path)
        handle IO.Io {name, ...} =>
          err (Asn1Pos.Io, "E_IO_OPEN", "cannot open file for reading: " ^ name, Asn1Pos.emptySpan)
      val data =
        (BinIO.inputAll ins)
        handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
      val () = BinIO.closeIn ins
    in
      data
    end

  fun readAllText path =
    Byte.bytesToString (readAllBytes path)

  (* Atomic POSIX write: sibling temp file -> flush -> fsync -> rename. *)
  fun writeBytesAtomic (path, bytes) =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmp = path ^ ".asn1tmp-" ^ pid
      fun cleanup () = (OS.FileSys.remove tmp) handle _ => ()
      val () =
        let
          val outs =
            (BinIO.openOut tmp)
            handle IO.Io {name, ...} =>
              err (Asn1Pos.Io, "E_IO_WRITE", "cannot open temp file: " ^ name, Asn1Pos.emptySpan)
          val () =
            (BinIO.output (outs, bytes); BinIO.flushOut outs; BinIO.closeOut outs)
            handle ex => (BinIO.closeOut outs handle _ => (); cleanup (); raise ex)
          val () =
            let
              val fd = Posix.FileSys.openf (tmp, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
              val () = (Posix.IO.fsync fd; Posix.IO.close fd)
                       handle ex => (Posix.IO.close fd handle _ => (); raise ex)
            in () end
            handle _ => ()
          val () =
            (OS.FileSys.rename {old = tmp, new = path})
            handle ex => (cleanup (); raise ex)
        in
          ()
        end
    in
      ()
    end

  fun writeTextAtomic (path, text) = writeBytesAtomic (path, Byte.stringToBytes text)
end
