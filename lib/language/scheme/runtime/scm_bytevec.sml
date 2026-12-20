(* Implements: SCM_BYTEVEC *)
structure ScmBytevec :> SCM_BYTEVEC =
struct
  structure V = ScmVal

  datatype endian = EndianBig | EndianLittle

  datatype 'a bv_res =
      BvOk of 'a
    | BvErr of string

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z256 = IntInf.fromInt 256

  fun nativeEndianness () : endian = EndianLittle

  fun checkRead (V.Bytevec (arr, _), idx : int, width : int, who : string) : Word8Array.array bv_res =
        if idx < 0 orelse width < 0 orelse idx > Word8Array.length arr - width then
          BvErr (who ^ ": index out of range")
        else BvOk arr
    | checkRead (_, _, _, who) = BvErr (who ^ ": expected bytevector")

  fun checkWrite (V.Bytevec (arr, true), idx : int, width : int, who : string) : Word8Array.array bv_res =
        if idx < 0 orelse width < 0 orelse idx > Word8Array.length arr - width then
          BvErr (who ^ ": index out of range")
        else BvOk arr
    | checkWrite (V.Bytevec (_, false), _, _, who) =
        BvErr (who ^ ": cannot mutate immutable bytevector")
    | checkWrite (_, _, _, who) = BvErr (who ^ ": expected mutable bytevector")

  fun makeBytevector (k : int, fillVal : int) : V.scm_val bv_res =
    if k < 0 then BvErr "make-bytevector: negative length"
    else if fillVal < ~128 orelse fillVal > 255 then
      BvErr "make-bytevector: fill byte out of range -128..255"
    else
      let val b = Word8.fromInt (if fillVal < 0 then fillVal + 256 else fillVal) in
        BvOk (V.Bytevec (Word8Array.array (k, b), true))
      end

  fun length (V.Bytevec (arr, _)) = BvOk (Word8Array.length arr)
    | length _ = BvErr "bytevector-length: expected bytevector"

  fun equal (V.Bytevec (a, _), V.Bytevec (b, _)) =
        let
          val n = Word8Array.length a
          fun loop i =
            if i >= n then true
            else Word8Array.sub (a, i) = Word8Array.sub (b, i) andalso loop (i + 1)
        in
          BvOk (n = Word8Array.length b andalso loop 0)
        end
    | equal _ = BvErr "bytevector=?: expected bytevectors"

  fun fill (bv, fillVal : int, start : int, stop : int) : unit bv_res =
    if fillVal < ~128 orelse fillVal > 255 then
      BvErr "bytevector-fill!: fill byte out of range"
    else
      case checkWrite (bv, start, stop - start, "bytevector-fill!") of
        BvErr m => BvErr m
      | BvOk arr =>
          if stop < start then BvErr "bytevector-fill!: invalid range"
          else
            let
              val b = Word8.fromInt (if fillVal < 0 then fillVal + 256 else fillVal)
              fun loop i = if i >= stop then () else (Word8Array.update (arr, i, b); loop (i + 1))
            in
              loop start;
              BvOk ()
            end

  fun copy (bv, start : int, stop : int) : V.scm_val bv_res =
    if stop < start then BvErr "bytevector-copy: invalid range"
    else
      case checkRead (bv, start, stop - start, "bytevector-copy") of
        BvErr m => BvErr m
      | BvOk arr =>
          let
            val n = stop - start
            val out = Word8Array.array (n, 0w0)
            fun loop i = if i >= n then () else (Word8Array.update (out, i, Word8Array.sub (arr, start + i)); loop (i + 1))
          in
            loop 0;
            BvOk (V.Bytevec (out, true))
          end

  fun copyRange (src, sStart : int, dst, dStart : int, count : int) : unit bv_res =
    case (checkRead (src, sStart, count, "bytevector-copy!"),
          checkWrite (dst, dStart, count, "bytevector-copy!")) of
      (BvErr m, _) => BvErr m
    | (_, BvErr m) => BvErr m
    | (BvOk sArr, BvOk dArr) =>
        if sStart <= dStart then
          let
            fun loop i =
              if i < 0 then ()
              else (Word8Array.update (dArr, dStart + i, Word8Array.sub (sArr, sStart + i)); loop (i - 1))
          in
            loop (count - 1);
            BvOk ()
          end
        else
          let
            fun loop i =
              if i >= count then ()
              else (Word8Array.update (dArr, dStart + i, Word8Array.sub (sArr, sStart + i)); loop (i + 1))
          in
            loop 0;
            BvOk ()
          end

  (* ---- u8 / s8 ---- *)

  fun u8Ref (bv, idx) =
    case checkRead (bv, idx, 1, "bytevector-u8-ref") of
      BvErr m => BvErr m
    | BvOk arr => BvOk (Word8.toInt (Word8Array.sub (arr, idx)))

  fun s8Ref (bv, idx) =
    case u8Ref (bv, idx) of
      BvErr m => BvErr m
    | BvOk b => BvOk (if b >= 128 then b - 256 else b)

  fun u8Set (bv, idx, v : int) =
    if v < 0 orelse v > 255 then BvErr "bytevector-u8-set!: octet out of range 0..255"
    else
      case checkWrite (bv, idx, 1, "bytevector-u8-set!") of
        BvErr m => BvErr m
      | BvOk arr => (Word8Array.update (arr, idx, Word8.fromInt v); BvOk ())

  fun s8Set (bv, idx, v : int) =
    if v < ~128 orelse v > 127 then BvErr "bytevector-s8-set!: octet out of range -128..127"
    else
      case checkWrite (bv, idx, 1, "bytevector-s8-set!") of
        BvErr m => BvErr m
      | BvOk arr => (Word8Array.update (arr, idx, Word8.fromInt (if v < 0 then v + 256 else v)); BvOk ())

  (* ---- Arbitrary-width uint/sint and fixed widths ---- *)

  fun pow256 (k : int) : IntInf.int =
    let
      fun loop (0, acc) = acc
        | loop (n, acc) = loop (n - 1, IntInf.* (acc, z256))
    in
      loop (k, z1)
    end

  fun readUintRaw (arr : Word8Array.array, idx : int, e : endian, size : int) : IntInf.int =
    case e of
      EndianBig =>
        let
          fun loop (i, acc) =
            if i >= size then acc
            else
              let val b = IntInf.fromInt (Word8.toInt (Word8Array.sub (arr, idx + i))) in
                loop (i + 1, IntInf.+ (IntInf.* (acc, z256), b))
              end
        in
          loop (0, z0)
        end
    | EndianLittle =>
        let
          fun loop (i, acc) =
            if i < 0 then acc
            else
              let val b = IntInf.fromInt (Word8.toInt (Word8Array.sub (arr, idx + i))) in
                loop (i - 1, IntInf.+ (IntInf.* (acc, z256), b))
              end
        in
          loop (size - 1, z0)
        end

  fun writeUintRaw (arr : Word8Array.array, idx : int, v : IntInf.int, e : endian, size : int) : unit =
    case e of
      EndianBig =>
        let
          fun loop (i, cur) =
            if i < 0 then ()
            else
              let val (q, r) = IntInf.divMod (cur, z256) in
                Word8Array.update (arr, idx + i, Word8.fromInt (IntInf.toInt r));
                loop (i - 1, q)
              end
        in
          loop (size - 1, v)
        end
    | EndianLittle =>
        let
          fun loop (i, cur) =
            if i >= size then ()
            else
              let val (q, r) = IntInf.divMod (cur, z256) in
                Word8Array.update (arr, idx + i, Word8.fromInt (IntInf.toInt r));
                loop (i + 1, q)
              end
        in
          loop (0, v)
        end

  fun uintRef (bv, idx, e, size) =
    if size <= 0 then BvErr "bytevector-uint-ref: size must be positive"
    else
      case checkRead (bv, idx, size, "bytevector-uint-ref") of
        BvErr m => BvErr m
      | BvOk arr => BvOk (readUintRaw (arr, idx, e, size))

  fun sintRef (bv, idx, e, size) =
    if size <= 0 then BvErr "bytevector-sint-ref: size must be positive"
    else
      case checkRead (bv, idx, size, "bytevector-sint-ref") of
        BvErr m => BvErr m
      | BvOk arr =>
          let
            val u = readUintRaw (arr, idx, e, size)
            val top = pow256 size
            val half = IntInf.quot (top, IntInf.fromInt 2)
          in
            BvOk (if IntInf.>= (u, half) then IntInf.- (u, top) else u)
          end

  fun uintSet (bv, idx, v, e, size) =
    if size <= 0 then BvErr "bytevector-uint-set!: size must be positive"
    else
      let val limit = pow256 size in
        if IntInf.< (v, z0) orelse IntInf.>= (v, limit) then
          BvErr "bytevector-uint-set!: integer out of unsigned range"
        else
          case checkWrite (bv, idx, size, "bytevector-uint-set!") of
            BvErr m => BvErr m
          | BvOk arr => (writeUintRaw (arr, idx, v, e, size); BvOk ())
      end

  fun sintSet (bv, idx, v, e, size) =
    if size <= 0 then BvErr "bytevector-sint-set!: size must be positive"
    else
      let
        val top = pow256 size
        val half = IntInf.quot (top, IntInf.fromInt 2)
      in
        if IntInf.< (v, IntInf.~ half) orelse IntInf.>= (v, half) then
          BvErr "bytevector-sint-set!: integer out of signed range"
        else
          case checkWrite (bv, idx, size, "bytevector-sint-set!") of
            BvErr m => BvErr m
          | BvOk arr =>
              let val u = if IntInf.< (v, z0) then IntInf.+ (v, top) else v in
                writeUintRaw (arr, idx, u, e, size);
                BvOk ()
              end
      end

  fun u16Ref (bv, idx, e) =
    case uintRef (bv, idx, e, 2) of BvOk z => BvOk (IntInf.toInt z) | BvErr m => BvErr m
  fun s16Ref (bv, idx, e) =
    case sintRef (bv, idx, e, 2) of BvOk z => BvOk (IntInf.toInt z) | BvErr m => BvErr m
  fun u16Set (bv, idx, v, e) = uintSet (bv, idx, IntInf.fromInt v, e, 2)
  fun s16Set (bv, idx, v, e) = sintSet (bv, idx, IntInf.fromInt v, e, 2)

  fun u32Ref (bv, idx, e) = uintRef (bv, idx, e, 4)
  fun s32Ref (bv, idx, e) = sintRef (bv, idx, e, 4)
  fun u32Set (bv, idx, v, e) = uintSet (bv, idx, v, e, 4)
  fun s32Set (bv, idx, v, e) = sintSet (bv, idx, v, e, 4)

  fun u64Ref (bv, idx, e) = uintRef (bv, idx, e, 8)
  fun s64Ref (bv, idx, e) = sintRef (bv, idx, e, 8)
  fun u64Set (bv, idx, v, e) = uintSet (bv, idx, v, e, 8)
  fun s64Set (bv, idx, v, e) = sintSet (bv, idx, v, e, 8)

  (* ---- IEEE single & double ---- *)

  fun toBinOrder EndianBig = Binary.BigEndian
    | toBinOrder EndianLittle = Binary.LittleEndian

  fun ieeeSingleRef (bv, idx, e) =
    case checkRead (bv, idx, 4, "bytevector-ieee-single-ref") of
      BvErr m => BvErr m
    | BvOk arr => BvOk (BinaryFloat.getF32Arr (toBinOrder e) (arr, idx))

  fun ieeeSingleSet (bv, idx, r, e) =
    case checkWrite (bv, idx, 4, "bytevector-ieee-single-set!") of
      BvErr m => BvErr m
    | BvOk arr =>
        (case e of
           EndianBig => BinaryFloat.setF32BE (arr, idx, r)
         | EndianLittle => BinaryFloat.setF32LE (arr, idx, r);
         BvOk ())

  fun ieeeDoubleRef (bv, idx, e) =
    case checkRead (bv, idx, 8, "bytevector-ieee-double-ref") of
      BvErr m => BvErr m
    | BvOk arr => BvOk (BinaryFloat.getF64Arr (toBinOrder e) (arr, idx))

  fun ieeeDoubleSet (bv, idx, r, e) =
    case checkWrite (bv, idx, 8, "bytevector-ieee-double-set!") of
      BvErr m => BvErr m
    | BvOk arr =>
        (case e of
           EndianBig => BinaryFloat.setF64BE (arr, idx, r)
         | EndianLittle => BinaryFloat.setF64LE (arr, idx, r);
         BvOk ())

  (* ---- UTF-8 / UTF-16 / UTF-32 conversions ---- *)

  fun stringToUtf8 (arr : int array) : V.scm_val =
    let
      val s = V.strToUtf8 arr
      val bytes = Byte.stringToBytes s
      val out = Word8Array.array (Word8Vector.length bytes, 0w0)
    in
      Word8Array.copyVec {src = bytes, dst = out, di = 0};
      V.Bytevec (out, true)
    end

  fun utf8ToString (bv, start : int, stop : int) : V.scm_val bv_res =
    if stop < start then BvErr "utf8->string: invalid range"
    else
      case checkRead (bv, start, stop - start, "utf8->string") of
        BvErr m => BvErr m
      | BvOk arr =>
          let
            val n = stop - start
            val bytes = Word8Vector.tabulate (n, fn i => Word8Array.sub (arr, start + i))
            val codes = Utf8.explode (Byte.bytesToString bytes)
          in
            BvOk (V.Str (Array.fromList codes, true))
          end

  fun stringToUtf16 (arr : int array, e : endian) : V.scm_val =
    let
      val outRev : Word8.word list ref = ref []
      fun push16 u =
        let
          val hi = Word8.fromInt ((u div 256) mod 256)
          val lo = Word8.fromInt (u mod 256)
        in
          case e of
            EndianBig => outRev := lo :: hi :: !outRev
          | EndianLittle => outRev := hi :: lo :: !outRev
        end
      val () =
        Array.app (fn cp =>
          if cp < 0x10000 then push16 cp
          else
            let
              val v = cp - 0x10000
            in
              push16 (0xD800 + (v div 1024));
              push16 (0xDC00 + (v mod 1024))
            end) arr
      val bytes = List.rev (!outRev)
      val out = Word8Array.array (List.length bytes, 0w0)
      fun fill (_, []) = ()
        | fill (i, b :: rest) = (Word8Array.update (out, i, b); fill (i + 1, rest))
    in
      fill (0, bytes);
      V.Bytevec (out, true)
    end

  fun utf16ToString (bv, eOpt : endian option, mandatory : bool) : V.scm_val bv_res =
    case bv of
      V.Bytevec (arr, _) =>
        let
          val n = Word8Array.length arr
          val (effEnd, startIdx) =
            if mandatory then
              (Option.getOpt (eOpt, EndianBig), 0)
            else if n >= 2 then
              let
                val b0 = Word8.toInt (Word8Array.sub (arr, 0))
                val b1 = Word8.toInt (Word8Array.sub (arr, 1))
              in
                if b0 = 0xFE andalso b1 = 0xFF then (EndianBig, 2)
                else if b0 = 0xFF andalso b1 = 0xFE then (EndianLittle, 2)
                else (Option.getOpt (eOpt, EndianBig), 0)
              end
            else (Option.getOpt (eOpt, EndianBig), 0)
          fun readU16 i = Binary.getU16Arr (toBinOrder effEnd) (arr, i)
          fun loop (i, acc) =
            if i >= n then List.rev acc
            else if i + 1 >= n then List.rev (0xFFFD :: acc)
            else
              let val u = readU16 i in
                if u >= 0xD800 andalso u <= 0xDBFF then
                  if i + 3 < n then
                    let val u2 = readU16 (i + 2) in
                      if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
                        loop (i + 4, (0x10000 + (u - 0xD800) * 1024 + (u2 - 0xDC00)) :: acc)
                      else
                        loop (i + 2, 0xFFFD :: acc)
                    end
                  else
                    loop (i + 2, 0xFFFD :: acc)
                else if u >= 0xDC00 andalso u <= 0xDFFF then
                  loop (i + 2, 0xFFFD :: acc)
                else
                  loop (i + 2, u :: acc)
              end
        in
          BvOk (V.Str (Array.fromList (loop (startIdx, [])), true))
        end
    | _ => BvErr "utf16->string: expected bytevector"

  fun stringToUtf32 (arr : int array, e : endian) : V.scm_val =
    let
      val n = Array.length arr
      val out = Word8Array.array (n * 4, 0w0)
      fun writeCp (i, cp) =
        let
          val b0 = Word8.fromInt ((cp div 16777216) mod 256)
          val b1 = Word8.fromInt ((cp div 65536) mod 256)
          val b2 = Word8.fromInt ((cp div 256) mod 256)
          val b3 = Word8.fromInt (cp mod 256)
          val off = i * 4
        in
          case e of
            EndianBig =>
              (Word8Array.update (out, off, b0);
               Word8Array.update (out, off + 1, b1);
               Word8Array.update (out, off + 2, b2);
               Word8Array.update (out, off + 3, b3))
          | EndianLittle =>
              (Word8Array.update (out, off, b3);
               Word8Array.update (out, off + 1, b2);
               Word8Array.update (out, off + 2, b1);
               Word8Array.update (out, off + 3, b0))
        end
    in
      Array.appi writeCp arr;
      V.Bytevec (out, true)
    end

  fun utf32ToString (bv, eOpt : endian option, mandatory : bool) : V.scm_val bv_res =
    case bv of
      V.Bytevec (arr, _) =>
        let
          val n = Word8Array.length arr
          val (effEnd, startIdx) =
            if mandatory then
              (Option.getOpt (eOpt, EndianBig), 0)
            else if n >= 4 then
              let
                val b0 = Word8.toInt (Word8Array.sub (arr, 0))
                val b1 = Word8.toInt (Word8Array.sub (arr, 1))
                val b2 = Word8.toInt (Word8Array.sub (arr, 2))
                val b3 = Word8.toInt (Word8Array.sub (arr, 3))
              in
                if b0 = 0 andalso b1 = 0 andalso b2 = 0xFE andalso b3 = 0xFF then (EndianBig, 4)
                else if b0 = 0xFF andalso b1 = 0xFE andalso b2 = 0 andalso b3 = 0 then (EndianLittle, 4)
                else (Option.getOpt (eOpt, EndianBig), 0)
              end
            else (Option.getOpt (eOpt, EndianBig), 0)
          val binOrd = toBinOrder effEnd
          fun readScalar i =
            let val w = Binary.getU32Arr binOrd (arr, i) in
              if Word32.<= (w, 0wx10FFFF) then
                let val cp = Word32.toInt w in
                  if Utf8.isScalar cp then cp else 0xFFFD
                end
              else 0xFFFD
            end
          fun loop (i, acc) =
            if i >= n then List.rev acc
            else if i + 3 >= n then List.rev (0xFFFD :: acc)
            else loop (i + 4, readScalar i :: acc)
        in
          BvOk (V.Str (Array.fromList (loop (startIdx, [])), true))
        end
    | _ => BvErr "utf32->string: expected bytevector"

  (* ---- Bytevector <-> integer list conversions ---- *)

  fun bytevectorToUintList (bv, e, size) =
    if size <= 0 then BvErr "bytevector->uint-list: size must be positive"
    else
      case bv of
        V.Bytevec (arr, _) =>
          let
            val n = Word8Array.length arr
          in
            if n mod size <> 0 then
              BvErr "bytevector->uint-list: bytevector length not a multiple of size"
            else
              let
                fun loop (i, acc) =
                  if i >= n then List.rev acc
                  else loop (i + size, V.intInfToVal (readUintRaw (arr, i, e, size)) :: acc)
              in
                BvOk (V.smlToList (loop (0, [])))
              end
          end
      | _ => BvErr "bytevector->uint-list: expected bytevector"

  fun bytevectorToSintList (bv, e, size) =
    if size <= 0 then BvErr "bytevector->sint-list: size must be positive"
    else
      case bv of
        V.Bytevec (arr, _) =>
          let
            val n = Word8Array.length arr
          in
            if n mod size <> 0 then
              BvErr "bytevector->sint-list: bytevector length not a multiple of size"
            else
              let
                val top = pow256 size
                val half = IntInf.quot (top, IntInf.fromInt 2)
                fun loop (i, acc) =
                  if i >= n then List.rev acc
                  else
                    let
                      val u = readUintRaw (arr, i, e, size)
                      val s = if IntInf.>= (u, half) then IntInf.- (u, top) else u
                    in
                      loop (i + size, V.intInfToVal s :: acc)
                    end
              in
                BvOk (V.smlToList (loop (0, [])))
              end
          end
      | _ => BvErr "bytevector->sint-list: expected bytevector"

  fun uintListToBytevector (xs : IntInf.int list, e, size) =
    if size <= 0 then BvErr "uint-list->bytevector: size must be positive"
    else
      let
        val n = List.length xs
        val bv = V.Bytevec (Word8Array.array (n * size, 0w0), true)
        fun loop (_, []) = BvOk bv
          | loop (i, z :: rest) =
              case uintSet (bv, i, z, e, size) of
                BvOk () => loop (i + size, rest)
              | BvErr m => BvErr m
      in
        loop (0, xs)
      end

  fun sintListToBytevector (xs : IntInf.int list, e, size) =
    if size <= 0 then BvErr "sint-list->bytevector: size must be positive"
    else
      let
        val n = List.length xs
        val bv = V.Bytevec (Word8Array.array (n * size, 0w0), true)
        fun loop (_, []) = BvOk bv
          | loop (i, z :: rest) =
              case sintSet (bv, i, z, e, size) of
                BvOk () => loop (i + size, rest)
              | BvErr m => BvErr m
      in
        loop (0, xs)
      end
end
