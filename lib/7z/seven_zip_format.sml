(* 7z wire-format types, SignatureHeader (32 B), REAL_UINT64 codec, all 20+
   official 7z method IDs, general Folder Coder DAG (incl. 4-stream BCJ2),
   StreamsInfo / FilesInfo property trees, UTF-16LE names, and POSIX mode /
   symlink attributes (docs/plans/lib/7zip.md, M5).

   Implements: SEVEN_ZIP_FORMAT *)
structure SevenZipFormat :> SEVEN_ZIP_FORMAT =
struct
  val signatureMagic : Word8Vector.vector =
    Word8Vector.fromList [0wx37, 0wx7A, 0wxBC, 0wxAF, 0wx27, 0wx1C]

  type signature_header = {
    majorVersion : int,
    minorVersion : int,
    startHeaderCrc : Word32.word,
    nextHeaderOffset : IntInf.int,
    nextHeaderSize : IntInf.int,
    nextHeaderCrc : Word32.word
  }

  datatype method_id =
      Copy
    | Delta
    | Lzma
    | Lzma2
    | Ppmd
    | BcjX86
    | Bcj2
    | BcjPpc
    | BcjIa64
    | BcjArm
    | BcjArmThumb
    | BcjSparc
    | BcjArm64
    | BcjRiscV
    | Swap2
    | Swap4
    | Deflate
    | Deflate64
    | Bzip2
    | Zstd
    | Aes256Sha256
    | CustomMethod of Word8Vector.vector

  type coder = {
    method : method_id,
    numInStreams : int,
    numOutStreams : int,
    properties : Word8Vector.vector
  }

  type bind_pair = {
    inIndex : int,
    outIndex : int
  }

  type folder = {
    coders : coder list,
    bindPairs : bind_pair list,
    packedStreamIndices : int list,
    unpackSizes : IntInf.int list,
    unpackCrc : Word32.word option
  }

  datatype entry_kind = File | Directory | Symlink | AntiItem

  type raw_file_info = {
    name : string,
    kind : entry_kind,
    hasStream : bool,
    size : IntInf.int,
    crc32 : Word32.word option,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option,
    startPos : IntInf.int option
  }

  type raw_property = {
    id : Word8.word,
    data : Word8Vector.vector
  }

  type streams_info = {
    packPos : IntInf.int,
    packSizes : IntInf.int list,
    packCrcs : Word32.word option list,
    folders : folder list,
    numUnpackStreamsPerFolder : int list,
    subStreamSizes : IntInf.int list,
    subStreamCrcs : Word32.word option list
  }

  datatype next_header =
      PlainHeader of {
        archiveProperties : raw_property list,
        additionalStreams : streams_info option,
        mainStreams : streams_info option,
        files : raw_file_info list,
        unknownFileProperties : raw_property list
      }
    | EncodedHeader of streams_info

  (* ---- Method ID Codecs ---- *)

  fun bvec xs = Word8Vector.fromList (List.map Word8.fromInt xs)

  fun methodToBytes m =
    case m of
      Copy => bvec [0x00]
    | Delta => bvec [0x03]
    | Lzma => bvec [0x03, 0x01, 0x01]
    | Lzma2 => bvec [0x21]
    | Ppmd => bvec [0x03, 0x04, 0x01]
    | BcjX86 => bvec [0x03, 0x03, 0x01, 0x03]
    | Bcj2 => bvec [0x03, 0x03, 0x01, 0x1B]
    | BcjPpc => bvec [0x03, 0x03, 0x02, 0x05]
    | BcjIa64 => bvec [0x03, 0x03, 0x04, 0x01]
    | BcjArm => bvec [0x03, 0x03, 0x05, 0x01]
    | BcjArmThumb => bvec [0x03, 0x03, 0x07, 0x01]
    | BcjSparc => bvec [0x03, 0x03, 0x08, 0x05]
    | BcjArm64 => bvec [0x0A]
    | BcjRiscV => bvec [0x0B]
    | Swap2 => bvec [0x02, 0x03, 0x02]
    | Swap4 => bvec [0x02, 0x03, 0x04]
    | Deflate => bvec [0x04, 0x01, 0x08]
    | Deflate64 => bvec [0x04, 0x01, 0x09]
    | Bzip2 => bvec [0x04, 0x02, 0x02]
    | Zstd => bvec [0x04, 0xF7, 0x11, 0x01]
    | Aes256Sha256 => bvec [0x06, 0xF1, 0x07, 0x01]
    | CustomMethod v => v

  fun methodFromBytes (v : Word8Vector.vector) : method_id =
    let
      val bs = List.tabulate (Word8Vector.length v, fn i => Word8.toInt (Word8Vector.sub (v, i)))
    in
      case bs of
        [0x00] => Copy
      | [0x03] => Delta
      | [0x03, 0x01, 0x01] => Lzma
      | [0x21] => Lzma2
      | [0x03, 0x04, 0x01] => Ppmd
      | [0x03, 0x03, 0x01, 0x03] => BcjX86
      | [0x03, 0x03, 0x01, 0x1B] => Bcj2
      | [0x03, 0x03, 0x02, 0x05] => BcjPpc
      | [0x03, 0x03, 0x04, 0x01] => BcjIa64
      | [0x03, 0x03, 0x05, 0x01] => BcjArm
      | [0x03, 0x03, 0x07, 0x01] => BcjArmThumb
      | [0x03, 0x03, 0x08, 0x05] => BcjSparc
      | [0x0A] => BcjArm64
      | [0x0B] => BcjRiscV
      | [0x02, 0x03, 0x02] => Swap2
      | [0x02, 0x03, 0x04] => Swap4
      | [0x04, 0x01, 0x08] => Deflate
      | [0x04, 0x01, 0x09] => Deflate64
      | [0x04, 0x02, 0x02] => Bzip2
      | [0x04, 0xF7, 0x11, 0x01] => Zstd
      | [0x06, 0xF1, 0x07, 0x01] => Aes256Sha256
      | _ => CustomMethod v
    end

  fun methodName m =
    case m of
      Copy => "Copy" | Delta => "Delta" | Lzma => "LZMA" | Lzma2 => "LZMA2"
    | Ppmd => "PPMd" | BcjX86 => "BCJ" | Bcj2 => "BCJ2" | BcjPpc => "PPC"
    | BcjIa64 => "IA64" | BcjArm => "ARM" | BcjArmThumb => "ARMT" | BcjSparc => "SPARC"
    | BcjArm64 => "ARM64" | BcjRiscV => "RISCV" | Swap2 => "Swap2" | Swap4 => "Swap4"
    | Deflate => "Deflate" | Deflate64 => "Deflate64" | Bzip2 => "BZip2"
    | Zstd => "Zstd" | Aes256Sha256 => "7zAES"
    | CustomMethod v => "Method(" ^ Hex.encode v ^ ")"

  (* ---- REAL_UINT64 Codec ---- *)

  val maxU64Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)

  fun encodeRealU64 (n : IntInf.int) : Word8Vector.vector =
    if IntInf.< (n, 0) orelse IntInf.> (n, maxU64Inf) then
      raise Fail "7z REAL_UINT64 out of uint64 range"
    else
      let
        val buf = ByteBuf.new 9
        fun tryK k =
          if k >= 8 then
            (ByteBuf.pushIntByte (buf, 0xFF);
             ByteBuf.pushU64LE (buf, n))
          else
            let val lim = IntInf.<< (IntInf.fromInt 1, Word.fromInt (7 * (k + 1)))
            in
              if IntInf.< (n, lim) then
                let
                  val prefixMask = (0xFF * Word.toInt (Word.<< (0w1, Word.fromInt (8 - k)))) mod 256
                  val topBits = IntInf.toInt (IntInf.~>> (n, Word.fromInt (8 * k)))
                  val () = ByteBuf.pushIntByte (buf, prefixMask + topBits)
                  fun emitLow i =
                    if i >= k then ()
                    else
                      let val b = IntInf.toInt (IntInf.andb (IntInf.~>> (n, Word.fromInt (8 * i)), IntInf.fromInt 255))
                      in ByteBuf.pushIntByte (buf, b); emitLow (i + 1) end
                in emitLow 0 end
              else tryK (k + 1)
            end
        val () = tryK 0
      in ByteBuf.toVector buf end

  fun decodeRealU64 (v : Word8Vector.vector, off : int) : IntInf.int * int =
    let val len = Word8Vector.length v
    in
      if off < 0 orelse off >= len then raise Fail "truncated 7z REAL_UINT64"
      else
        let
          val b0 = Word8.toInt (Word8Vector.sub (v, off))
          fun countOnes (mask, k) =
            if mask = 0 orelse (b0 div mask) mod 2 = 0 then k
            else countOnes (mask div 2, k + 1)
          val k = countOnes (128, 0)
        in
          if k > len - off - 1 then raise Fail "truncated 7z REAL_UINT64 payload"
          else if k = 0 then (IntInf.fromInt b0, off + 1)
          else if k = 8 then (Binary.getU64LE (v, off + 1), off + 9)
          else
            let
              val topMask = Word.toInt (Word.<< (0w1, Word.fromInt (7 - k))) - 1
              val topVal = IntInf.<< (IntInf.fromInt (b0 mod (topMask + 1)), Word.fromInt (8 * k))
              fun readLow (i, acc) =
                if i >= k then acc
                else
                  let val bi = IntInf.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1 + i)))
                  in readLow (i + 1, IntInf.orb (acc, IntInf.<< (bi, Word.fromInt (8 * i)))) end
            in (readLow (0, topVal), off + 1 + k) end
        end
    end

  (* ---- 32-byte SignatureHeader ---- *)

  fun encodeSignatureHeader {nextHeaderOffset, nextHeaderSize, nextHeaderCrc} : Word8Vector.vector =
    if IntInf.< (nextHeaderOffset, 0) orelse IntInf.> (nextHeaderOffset, maxU64Inf)
       orelse IntInf.< (nextHeaderSize, 0) orelse IntInf.> (nextHeaderSize, maxU64Inf) then
      raise Fail "7z SignatureHeader offset/size out of uint64 range"
    else
      let
        val startHdr = ByteBuf.new 20
        val () = ByteBuf.pushU64LE (startHdr, nextHeaderOffset)
        val () = ByteBuf.pushU64LE (startHdr, nextHeaderSize)
        val () = ByteBuf.pushU32LE (startHdr, nextHeaderCrc)
        val startBytes = ByteBuf.toVector startHdr
        val startCrc = Crc32.compute startBytes
        val out = ByteBuf.new 32
      in
        ByteBuf.pushBytes (out, signatureMagic);
        ByteBuf.pushIntByte (out, 0); (* major 0 *)
        ByteBuf.pushIntByte (out, 4); (* minor 4 *)
        ByteBuf.pushU32LE (out, startCrc);
        ByteBuf.pushBytes (out, startBytes);
        ByteBuf.toVector out
      end

  fun decodeSignatureHeader (v : Word8Vector.vector) : signature_header =
    if Word8Vector.length v < 32 then raise Fail "truncated 7z SignatureHeader (< 32 bytes)"
    else if Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 6)) <> signatureMagic then
      raise Fail "invalid 7z signature magic"
    else
      let
        val maj = Word8.toInt (Word8Vector.sub (v, 6))
        val min = Word8.toInt (Word8Vector.sub (v, 7))
        val () = if maj <> 0 then raise Fail ("unsupported 7z major version " ^ Int.toString maj) else ()
        val wantStartCrc = Binary.getU32LE (v, 8)
        val gotStartCrc = Crc32.computeSlice (Word8VectorSlice.slice (v, 12, SOME 20))
        val () = if gotStartCrc <> wantStartCrc then raise Fail "7z StartHeader CRC-32 mismatch" else ()
      in
        {majorVersion = maj,
         minorVersion = min,
         startHeaderCrc = wantStartCrc,
         nextHeaderOffset = Binary.getU64LE (v, 12),
         nextHeaderSize = Binary.getU64LE (v, 20),
         nextHeaderCrc = Binary.getU32LE (v, 28)}
      end

  (* ---- POSIX Mode Helpers ---- *)

  fun extractPosixMode (w : Word32.word) : Word32.word option =
    if Word32.andb (w, 0wx8000) <> 0w0 then
      SOME (Word32.andb (Word32.>> (w, 0w16), 0wxFFFF))
    else NONE

  fun packWinAndPosixAttrs {winAttrs : Word32.word, posixMode : Word32.word option} : Word32.word =
    case posixMode of
      NONE => Word32.andb (winAttrs, 0wx7FFF)
    | SOME pm =>
        Word32.orb (Word32.orb (Word32.andb (winAttrs, 0wx7FFF), 0wx8000),
                    Word32.<< (Word32.andb (pm, 0wxFFFF), 0w16))

  (* ---- Folder Coder DAG Validation ---- *)

  fun validateFolderDag {folder : folder, maxCoders : int} : {finalOutIndex : int, order : int list} =
    let
      val coders = Vector.fromList (#coders folder)
      val nCoders = Vector.length coders
      val () =
        if maxCoders <= 0 then raise Fail "7z maxCodersPerFolder must be positive"
        else if nCoders <= 0 then raise Fail "7z folder has 0 coders"
        else if nCoders > maxCoders then raise Fail "7z folder exceeds maxCodersPerFolder"
        else ()
      val inStart = Array.array (nCoders, 0)
      val outStart = Array.array (nCoders, 0)
      fun sumStreams (i, ti, to) =
        if i >= nCoders then (ti, to)
        else
          let val c = Vector.sub (coders, i)
          in
            if #numInStreams c <= 0 orelse #numOutStreams c <= 0 then
              raise Fail "7z coder has non-positive stream count"
            else if ti + #numInStreams c > 32 orelse to + #numOutStreams c > 32 then
              raise Fail "7z folder exceeds maximum 32 streams"
            else
              (Array.update (inStart, i, ti);
               Array.update (outStart, i, to);
               sumStreams (i + 1, ti + #numInStreams c, to + #numOutStreams c))
          end
      val (totalIn, totalOut) = sumStreams (0, 0, 0)
      val () =
        if List.length (#unpackSizes folder) <> totalOut then
          raise Fail "7z folder unpackSizes count disagrees with totalOutStreams"
        else if List.exists (fn sz => IntInf.< (sz, 0)) (#unpackSizes folder) then
          raise Fail "7z folder has negative unpackSize"
        else ()
      val () =
        if List.length (#bindPairs folder) <> totalOut - 1 then
          raise Fail "7z folder bindPairs count must equal totalOutStreams - 1"
        else ()

      val inOwner = Array.array (totalIn, 0)
      val outOwner = Array.array (totalOut, 0)
      val () =
        let
          fun fillOwner cIdx =
            if cIdx >= nCoders then ()
            else
              let
                val c = Vector.sub (coders, cIdx)
                val is0 = Array.sub (inStart, cIdx)
                val os0 = Array.sub (outStart, cIdx)
                fun fi k = if k >= #numInStreams c then () else (Array.update (inOwner, is0 + k, cIdx); fi (k + 1))
                fun fo k = if k >= #numOutStreams c then () else (Array.update (outOwner, os0 + k, cIdx); fo (k + 1))
              in fi 0; fo 0; fillOwner (cIdx + 1) end
        in fillOwner 0 end

      val inBound = Array.array (totalIn, false)
      val outBound = Array.array (totalOut, false)
      val inDeg = Array.array (nCoders, 0)
      val adj = Array.array (nCoders, [] : int list)

      val () = List.app (fn {inIndex, outIndex} : bind_pair =>
        if inIndex < 0 orelse inIndex >= totalIn orelse outIndex < 0 orelse outIndex >= totalOut then
          raise Fail "7z bind pair index out of bounds"
        else if Array.sub (inBound, inIndex) orelse Array.sub (outBound, outIndex) then
          raise Fail "7z duplicate bind pair stream binding"
        else
          let
            val srcC = Array.sub (outOwner, outIndex)
            val dstC = Array.sub (inOwner, inIndex)
          in
            Array.update (inBound, inIndex, true);
            Array.update (outBound, outIndex, true);
            Array.update (adj, srcC, dstC :: Array.sub (adj, srcC));
            Array.update (inDeg, dstC, Array.sub (inDeg, dstC) + 1)
          end) (#bindPairs folder)

      val numPacked = totalIn - (totalOut - 1)
      val () =
        if numPacked <= 0 orelse List.length (#packedStreamIndices folder) <> numPacked then
          raise Fail "7z invalid packedStreamIndices count"
        else ()
      val packedSeen = Array.array (totalIn, false)
      val () = List.app (fn pi =>
        if pi < 0 orelse pi >= totalIn then raise Fail "7z packedStreamIndex out of bounds"
        else if Array.sub (inBound, pi) orelse Array.sub (packedSeen, pi) then
          raise Fail "7z packedStreamIndex conflicts with bind pair or duplicate"
        else Array.update (packedSeen, pi, true)) (#packedStreamIndices folder)

      val finalOut =
        let
          fun findUnbound (i, found) =
            if i >= totalOut then found
            else if not (Array.sub (outBound, i)) then
              case found of NONE => findUnbound (i + 1, SOME i) | SOME _ => raise Fail "7z multiple unbound outputs"
            else findUnbound (i + 1, found)
        in
          case findUnbound (0, NONE) of
            SOME oIdx => oIdx
          | NONE => raise Fail "7z folder has no unbound output stream"
        end

      (* Kahn topological sort to reject cyclic Coder DAGs *)
      val q = ref ([] : int list)
      val () =
        let fun lp i = if i < 0 then () else (if Array.sub (inDeg, i) = 0 then q := i :: !q else (); lp (i - 1))
        in lp (nCoders - 1) end
      fun kahn acc =
        case !q of
          [] => List.rev acc
        | u :: rest =>
            (q := rest;
             List.app (fn v =>
               let val d = Array.sub (inDeg, v) - 1
               in Array.update (inDeg, v, d); if d = 0 then q := v :: !q else () end) (Array.sub (adj, u));
             kahn (u :: acc))
      val order = kahn []
      val () = if List.length order <> nCoders then raise Fail "7z cyclic Coder DAG detected" else ()
    in
      {finalOutIndex = finalOut, order = order}
    end

  fun folderFinalUnpackSize (f : folder) : IntInf.int =
    let
      val {finalOutIndex, ...} = validateFolderDag {folder = f, maxCoders = 64}
    in
      List.nth (#unpackSizes f, finalOutIndex)
    end

  (* ---- NextHeader Wire Decoder ---- *)

  fun decodeNextHeader {rawBytes : Word8Vector.vector, maxEntries : int option, maxCodersPerFolder : int} : next_header =
    let
      val len = Word8Vector.length rawBytes
      val posR = ref 0

      fun remBytes () : int = len - !posR

      fun readU8 () : int =
        if !posR >= len then raise Fail "truncated 7z header"
        else let val b = Word8.toInt (Word8Vector.sub (rawBytes, !posR)) in posR := !posR + 1; b end

      fun readU32 () : Word32.word =
        if remBytes () < 4 then raise Fail "truncated 7z u32"
        else let val w = Binary.getU32LE (rawBytes, !posR) in posR := !posR + 4; w end

      fun readBytes n : Word8Vector.vector =
        if n < 0 orelse n > remBytes () then raise Fail "truncated 7z byte slice"
        else
          let val v = Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, !posR, SOME n))
          in posR := !posR + n; v end

      fun readNum () : IntInf.int =
        let val (n, nxt) = decodeRealU64 (rawBytes, !posR)
        in posR := nxt; n end

      fun readSmallInt (label : string, cap : int) : int =
        let val n = readNum ()
        in
          if IntInf.> (n, IntInf.fromInt cap) then raise Fail ("7z " ^ label ^ " exceeds limit")
          else IntInf.toInt n
        end

      fun readBitVector (count : int) : bool vector =
        if count < 0 then raise Fail "negative 7z bit vector count"
        else
          let
            val nBytes = (count + 7) div 8
            val bytes = readBytes nBytes
          in
            Vector.tabulate (count, fn i =>
              let val b = Word8.toInt (Word8Vector.sub (bytes, i div 8))
                  val shift = 7 - (i mod 8)
              in Word.andb (Word.>> (Word.fromInt b, Word.fromInt shift), 0w1) <> 0w0 end)
          end

      fun readDigests (count : int) : Word32.word option list =
        if count < 0 then raise Fail "negative 7z digest count"
        else if readU8 () <> 0 then
          if count > remBytes () div 4 then raise Fail "truncated 7z digests"
          else List.tabulate (count, fn _ => SOME (readU32 ()))
        else
          let
            val defined = readBitVector count
            val need = Vector.foldl (fn (b, a) => if b then a + 1 else a) 0 defined
          in
            if need > remBytes () div 4 then raise Fail "truncated 7z digests"
            else List.tabulate (count, fn i => if Vector.sub (defined, i) then SOME (readU32 ()) else NONE)
          end

      fun prependNones (0, acc) = acc
        | prependNones (k, acc) = prependNones (k - 1, NONE :: acc)

      fun parseStreamsInfo (isEncodedHdr : bool) : streams_info =
        let
          val packPosR = ref (IntInf.fromInt 0)
          val packSizesR = ref ([] : IntInf.int list)
          val packCrcsR = ref ([] : Word32.word option list)
          val foldersR = ref ([] : folder list)
          val numSubR = ref ([] : int list)
          val subSizesR = ref ([] : IntInf.int list)
          val subCrcsR = ref ([] : Word32.word option list)
          val seenPack = ref false
          val seenUnpack = ref false
          val seenSub = ref false

          fun parsePackInfo () =
            let
              val () = if !seenPack then raise Fail "duplicate 7z PackInfo" else seenPack := true
              val () = packPosR := readNum ()
              val numPack = readSmallInt ("numPackStreams", 1048576)
              val () =
                if numPack > remBytes () then raise Fail "truncated 7z PackInfo (numPackStreams exceeds remaining bytes)"
                else ()
              val seenSizes = ref false
              val seenCrcs = ref false
              fun lp () =
                case readU8 () of
                  0x00 => ()
                | 0x09 =>
                    (if !seenSizes then raise Fail "duplicate 7z PackInfo kSize" else seenSizes := true;
                     if numPack > remBytes () then raise Fail "truncated 7z PackInfo sizes" else ();
                     packSizesR := List.tabulate (numPack, fn _ => readNum ());
                     lp ())
                | 0x0A =>
                    (if !seenCrcs then raise Fail "duplicate 7z PackInfo kCRC" else seenCrcs := true;
                     packCrcsR := readDigests numPack;
                     lp ())
                | id => raise Fail ("unexpected property in 7z PackInfo: " ^ Int.toString id)
              val () = lp ()
              val () =
                if numPack > 0 andalso not (!seenSizes) then
                  raise Fail "missing 7z PackInfo kSize"
                else ()
            in () end

          fun parseOneFolder () : folder =
            let
              val numCoders = readSmallInt ("numCoders", maxCodersPerFolder)
              val () = if numCoders <= 0 then raise Fail "7z folder with 0 coders" else ()
              fun rdCoders (0, acc, ti, to) = (List.rev acc, ti, to)
                | rdCoders (k, acc, ti, to) =
                    let
                      val flags = readU8 ()
                      val () = if flags >= 64 then raise Fail "7z coder reserved/alternative bit set" else ()
                      val idSz = flags mod 16
                      val () = if idSz = 0 then raise Fail "7z coder has empty method ID" else ()
                      val isComplex = (flags div 16) mod 2 = 1
                      val hasAttrs = (flags div 32) mod 2 = 1
                      val mBytes = readBytes idSz
                      val (ni, no) =
                        if isComplex then (readSmallInt ("coderInStreams", 32), readSmallInt ("coderOutStreams", 32))
                        else (1, 1)
                      val () = if ni <= 0 orelse no <= 0 then raise Fail "7z coder has non-positive stream count" else ()
                      val props = if hasAttrs then readBytes (readSmallInt ("coderPropsSize", 65536)) else Word8Vector.fromList []
                      val () = if ti + ni > 32 orelse to + no > 32 then raise Fail "7z folder stream count > 32" else ()
                      val c : coder = {method = methodFromBytes mBytes, numInStreams = ni, numOutStreams = no, properties = props}
                    in rdCoders (k - 1, c :: acc, ti + ni, to + no) end
              val (coders, totalIn, totalOut) = rdCoders (numCoders, [], 0, 0)
              val numBind = totalOut - 1
              val bindPairs = List.tabulate (numBind, fn _ =>
                {inIndex = readSmallInt ("bindIn", totalIn - 1), outIndex = readSmallInt ("bindOut", totalOut - 1)})
              val numPacked = totalIn - numBind
              val () = if numPacked <= 0 then raise Fail "7z folder numPackedStreams <= 0" else ()
              val packedIdx =
                if numPacked = 1 then
                  let
                    val bound = Array.array (totalIn, false)
                    val () = List.app (fn {inIndex, ...} : bind_pair => if inIndex < totalIn then Array.update (bound, inIndex, true) else ()) bindPairs
                    fun findUnbound i = if i >= totalIn then 0 else if not (Array.sub (bound, i)) then i else findUnbound (i + 1)
                  in [findUnbound 0] end
                else
                  (if numPacked > remBytes () then raise Fail "truncated 7z folder packedStreamIndices" else ();
                   List.tabulate (numPacked, fn _ => readSmallInt ("packedStreamIndex", totalIn - 1)))
            in
              {coders = coders, bindPairs = bindPairs, packedStreamIndices = packedIdx,
               unpackSizes = [], unpackCrc = NONE}
            end

          fun parseUnpackInfo () =
            let
              val () = if !seenUnpack then raise Fail "duplicate 7z UnpackInfo" else seenUnpack := true
              val rawFolders = ref ([] : folder list)
              val seenFolders = ref false
              val seenUnpackSizes = ref false
              val seenCrcs = ref false
              fun lp () =
                case readU8 () of
                  0x00 => ()
                | 0x0B =>
                    let
                      val () = if !seenFolders then raise Fail "duplicate 7z kFolder in UnpackInfo" else seenFolders := true
                      val nf = readSmallInt ("numFolders", 1048576)
                      val ext = readU8 ()
                      val () = if ext <> 0 then raise Fail "unsupported external folder definitions in 7z UnpackInfo" else ()
                      val () = if nf > remBytes () div 2 then raise Fail "truncated 7z UnpackInfo folders" else ()
                    in rawFolders := List.tabulate (nf, fn _ => parseOneFolder ()); lp () end
                | 0x0C =>
                    (if not (!seenFolders) then raise Fail "7z kCodersUnpackSize before kFolder"
                     else if !seenUnpackSizes then raise Fail "duplicate 7z kCodersUnpackSize"
                     else seenUnpackSizes := true;
                     rawFolders := List.map (fn f : folder =>
                       let
                         val totOut = List.foldl (fn (c : coder, a) => a + #numOutStreams c) 0 (#coders f)
                         val () = if totOut > remBytes () then raise Fail "truncated 7z kCodersUnpackSize" else ()
                         val sizes = List.tabulate (totOut, fn _ => readNum ())
                         val f' = {coders = #coders f, bindPairs = #bindPairs f,
                                   packedStreamIndices = #packedStreamIndices f,
                                   unpackSizes = sizes, unpackCrc = #unpackCrc f}
                         val _ = validateFolderDag {folder = f', maxCoders = maxCodersPerFolder}
                       in f' end) (!rawFolders);
                     lp ())
                | 0x0A =>
                    (if not (!seenFolders) then raise Fail "7z UnpackInfo kCRC before kFolder"
                     else if !seenCrcs then raise Fail "duplicate 7z UnpackInfo kCRC"
                     else seenCrcs := true;
                     let val crcs = readDigests (List.length (!rawFolders))
                     in
                       rawFolders := ListPair.map (fn (f : folder, cOpt) =>
                         {coders = #coders f, bindPairs = #bindPairs f,
                          packedStreamIndices = #packedStreamIndices f,
                          unpackSizes = #unpackSizes f, unpackCrc = cOpt}) (!rawFolders, crcs);
                       lp ()
                     end)
                | id => raise Fail ("unexpected property in 7z UnpackInfo: " ^ Int.toString id)
              val () = lp ()
              val () =
                if not (null (!rawFolders)) andalso not (!seenUnpackSizes) then
                  raise Fail "missing 7z kCodersUnpackSize in UnpackInfo"
                else ()
            in foldersR := !rawFolders end

          fun parseSubStreamsInfo () =
            let
              val () = if !seenSub then raise Fail "duplicate 7z SubStreamsInfo" else seenSub := true
              val fs = !foldersR
              val nf = List.length fs
              val subCap =
                if isEncodedHdr then 1048576
                else case maxEntries of SOME m => Int.max (1, m) | NONE => 1048576
              val countsR = ref (List.tabulate (nf, fn _ => 1))
              val seenCounts = ref false
              val explicitSizesR = ref (NONE : IntInf.int list option)
              val explicitCrcsR = ref (NONE : Word32.word option list option)
              fun lp () =
                case readU8 () of
                  0x00 => ()
                | 0x0D =>
                    (if !seenCounts orelse Option.isSome (!explicitSizesR) orelse Option.isSome (!explicitCrcsR) then
                       raise Fail "misplaced or duplicate 7z SubStreamsInfo kNumUnPackStream"
                     else seenCounts := true;
                     let
                       fun readCounts (0, _, _, acc) = List.rev acc
                         | readCounts (k, totSub, extraNeed, acc) =
                             let
                               val c = readSmallInt ("numUnpackStreams", subCap)
                               val totSub' = totSub + c
                               val extra' = extraNeed + (if c > 1 then c - 1 else 0)
                             in
                               if totSub' > subCap then raise Fail "7z numUnpackStreams exceeds limit"
                               else if extra' > remBytes () then raise Fail "truncated 7z SubStreamsInfo"
                               else readCounts (k - 1, totSub', extra', c :: acc)
                             end
                     in countsR := readCounts (nf, 0, 0, []); lp () end)
                | 0x09 =>
                    (if Option.isSome (!explicitSizesR) then raise Fail "duplicate 7z SubStreamsInfo kSize" else ();
                     let
                       fun readFolderSizes ([], [], acc) = List.rev acc
                         | readFolderSizes (f :: fr, cnt :: cr, acc) =
                             if cnt = 0 then readFolderSizes (fr, cr, acc)
                             else
                               let
                                 val totSz = folderFinalUnpackSize f
                                 fun rd (1, rem, a) =
                                       if IntInf.< (rem, 0) then raise Fail "7z SubStreamsInfo size sum exceeds folder unpack size"
                                       else (rem :: a)
                                   | rd (k, rem, a) =
                                       let val s = readNum ()
                                       in
                                         if IntInf.< (rem, s) then raise Fail "7z SubStreamsInfo size sum exceeds folder unpack size"
                                         else rd (k - 1, IntInf.- (rem, s), s :: a)
                                       end
                               in readFolderSizes (fr, cr, rd (cnt, totSz, acc)) end
                         | readFolderSizes _ = raise Fail "7z SubStreamsInfo folder count mismatch"
                     in explicitSizesR := SOME (readFolderSizes (fs, !countsR, [])); lp () end)
                | 0x0A =>
                    (if Option.isSome (!explicitCrcsR) then raise Fail "duplicate 7z SubStreamsInfo kCRC" else ();
                     let
                       fun countNeed ([], [], acc) = acc
                         | countNeed (f :: fr, cnt :: cr, acc) =
                             if cnt = 1 andalso Option.isSome (#unpackCrc f) then countNeed (fr, cr, acc)
                             else countNeed (fr, cr, acc + cnt)
                         | countNeed _ = 0
                       val numDig = countNeed (fs, !countsR, 0)
                       val digs = readDigests numDig
                       fun expand ([], [], _, res) = List.rev res
                         | expand (f :: fr, cnt :: cr, dList, res) =
                             if cnt = 1 andalso Option.isSome (#unpackCrc f) then
                               expand (fr, cr, dList, #unpackCrc f :: res)
                             else
                               let
                                 fun take (0, ds, r) = (ds, r)
                                   | take (k, d :: ds, r) = take (k - 1, ds, d :: r)
                                   | take (_, [], r) = ([], r)
                                 val (dRest, res') = take (cnt, dList, res)
                               in expand (fr, cr, dRest, res') end
                         | expand _ = List.rev []
                     in explicitCrcsR := SOME (expand (fs, !countsR, digs, [])); lp () end)
                | id => raise Fail ("unexpected property in 7z SubStreamsInfo: " ^ Int.toString id)
              val () = lp ()
              val counts = !countsR
              val () = numSubR := counts
              val () =
                subSizesR :=
                  (case !explicitSizesR of
                     SOME ss => ss
                   | NONE =>
                       let
                         fun defaults ([], [], acc) = List.rev acc
                           | defaults (f :: fr, cnt :: cr, acc) =
                               if cnt = 0 then defaults (fr, cr, acc)
                               else if cnt = 1 then defaults (fr, cr, folderFinalUnpackSize f :: acc)
                               else raise Fail "7z missing SubStreamsInfo sizes for multi-stream folder"
                           | defaults _ = List.rev []
                       in defaults (fs, counts, []) end)
              val () =
                subCrcsR :=
                  (case !explicitCrcsR of
                     SOME cs => cs
                   | NONE =>
                       let
                         fun defC ([], [], acc) = List.rev acc
                           | defC (f :: fr, cnt :: cr, acc) =
                               if cnt = 0 then defC (fr, cr, acc)
                               else if cnt = 1 then defC (fr, cr, #unpackCrc f :: acc)
                               else defC (fr, cr, prependNones (cnt, acc))
                           | defC _ = List.rev []
                       in defC (fs, counts, []) end)
            in () end

          fun topLoop () =
            case readU8 () of
              0x00 => ()
            | 0x06 => (parsePackInfo (); topLoop ())
            | 0x07 => (parseUnpackInfo (); topLoop ())
            | 0x08 => (parseSubStreamsInfo (); topLoop ())
            | id => raise Fail ("unexpected property in 7z StreamsInfo: " ^ Int.toString id)
          val () = topLoop ()
          val fs = !foldersR
          val () =
            if null (!numSubR) andalso not (null fs) then
              (numSubR := List.tabulate (List.length fs, fn _ => 1);
               subSizesR := List.map folderFinalUnpackSize fs;
               subCrcsR := List.map #unpackCrc fs)
            else ()
        in
          {packPos = !packPosR, packSizes = !packSizesR, packCrcs = !packCrcsR,
           folders = fs, numUnpackStreamsPerFolder = !numSubR,
           subStreamSizes = !subSizesR, subStreamCrcs = !subCrcsR}
        end

      fun parseFilesInfo (mainStreamsOpt : streams_info option) : raw_file_info list * raw_property list =
        let
          val cap = case maxEntries of SOME m => m | NONE => 1048576
          val numFiles = readSmallInt ("numFiles", cap)
          val numSub =
            case mainStreamsOpt of
              SOME ms => List.length (#subStreamSizes ms)
            | NONE => 0
          (* Any file without a backing substream requires a bit in kEmptyStream;
             reject crafted headers claiming huge numFiles without enough bytes
             BEFORE allocating any arrays. *)
          val () =
            if numFiles > numSub andalso (numFiles + 7) div 8 > remBytes () then
              raise Fail "truncated 7z FilesInfo (numFiles exceeds available metadata)"
            else ()
          val emptyStream = ref (NONE : bool vector option)
          val emptyFileRaw = ref (NONE : Word8Vector.vector option)
          val antiRaw = ref (NONE : Word8Vector.vector option)
          val namesArrOpt = ref (NONE : string array option)
          val ctimesArrOpt = ref (NONE : DateTime.instant option array option)
          val atimesArrOpt = ref (NONE : DateTime.instant option array option)
          val mtimesArrOpt = ref (NONE : DateTime.instant option array option)
          val winAttrsArrOpt = ref (NONE : Word32.word option array option)
          val startPosArrOpt = ref (NONE : IntInf.int option array option)
          val unkProps = ref ([] : raw_property list)

          fun parseUtf16Names (payload : Word8Vector.vector) =
            let
              val pLen = Word8Vector.length payload
              val () = if pLen < 1 then raise Fail "truncated 7z kName property" else ()
              val ext = Word8.toInt (Word8Vector.sub (payload, 0))
              val () = if ext <> 0 then raise Fail "unsupported external kName stream" else ()
              val () = if numFiles > (pLen - 1) div 2 then raise Fail "truncated 7z kName property" else ()
              val dst = Array.array (numFiles, "")
              fun decodeNext (i, off) =
                if i >= numFiles then
                  if off <> pLen then raise Fail "trailing bytes in 7z kName property"
                  else ()
                else
                  let
                    fun findNul p =
                      if p + 1 >= pLen then raise Fail "unterminated UTF-16LE filename in 7z kName"
                      else if Word8Vector.sub (payload, p) = 0w0 andalso Word8Vector.sub (payload, p + 1) = 0w0 then p
                      else findNul (p + 2)
                    val nulOff = findNul off
                    val sl = Word8VectorSlice.slice (payload, off, SOME (nulOff - off))
                    val nameStr =
                      Encoding.decodeBytesWith (Encoding.Utf16LE, Encoding.Strict, Word8VectorSlice.vector sl)
                      handle Encoding.EncodingError _ =>
                        Encoding.decodeBytesWith (Encoding.Utf16LE, Encoding.Replace, Word8VectorSlice.vector sl)
                  in
                    Array.update (dst, i, nameStr);
                    decodeNext (i + 1, nulOff + 2)
                  end
            in
              decodeNext (0, 1);
              namesArrOpt := SOME dst
            end

          fun parseDefinedAndExternal (payload : Word8Vector.vector, elemBytes : int, label : string)
              : bool vector * int =
            let
              val pLen = Word8Vector.length payload
              val pR = ref 0
              fun pU8 () =
                if !pR >= pLen then raise Fail ("truncated 7z " ^ label ^ " prop")
                else let val b = Word8.toInt (Word8Vector.sub (payload, !pR)) in pR := !pR + 1; b end
              val allDef = pU8 () <> 0
              val defined =
                if allDef then Vector.tabulate (numFiles, fn _ => true)
                else
                  let
                    val nb = (numFiles + 7) div 8
                    val () = if nb > pLen - !pR then raise Fail ("truncated 7z " ^ label ^ " bitmask") else ()
                    val base = !pR
                    val () = pR := base + nb
                  in
                    Vector.tabulate (numFiles, fn i =>
                      let val b = Word8.toInt (Word8Vector.sub (payload, base + i div 8))
                      in Word.andb (Word.>> (Word.fromInt b, Word.fromInt (7 - (i mod 8))), 0w1) <> 0w0 end)
                  end
              val ext = pU8 ()
              val () = if ext <> 0 then raise Fail ("unsupported external 7z " ^ label ^ " stream") else ()
              val need = Vector.foldl (fn (b, a) => if b then a + 1 else a) 0 defined
              val () = if need > (pLen - !pR) div elemBytes then raise Fail ("truncated 7z " ^ label ^ " values") else ()
            in (defined, !pR) end

          fun parseTimes (payload : Word8Vector.vector, dstOpt : DateTime.instant option array option ref) =
            let
              val (defined, startOff) = parseDefinedAndExternal (payload, 8, "time")
              val dst = Array.array (numFiles, NONE : DateTime.instant option)
              fun rd (i, off) =
                if i >= numFiles then ()
                else if Vector.sub (defined, i) then
                  (Array.update (dst, i, SOME (ArchiveTime.ntfsTicksToInstant (Binary.getU64LE (payload, off))));
                   rd (i + 1, off + 8))
                else rd (i + 1, off)
            in rd (0, startOff); dstOpt := SOME dst end

          fun parseU64Prop (payload : Word8Vector.vector, dstOpt : IntInf.int option array option ref) =
            let
              val (defined, startOff) = parseDefinedAndExternal (payload, 8, "startPos")
              val dst = Array.array (numFiles, NONE : IntInf.int option)
              fun rd (i, off) =
                if i >= numFiles then ()
                else if Vector.sub (defined, i) then
                  (Array.update (dst, i, SOME (Binary.getU64LE (payload, off)));
                   rd (i + 1, off + 8))
                else rd (i + 1, off)
            in rd (0, startOff); dstOpt := SOME dst end

          fun parseU32Prop (payload : Word8Vector.vector, dstOpt : Word32.word option array option ref) =
            let
              val (defined, startOff) = parseDefinedAndExternal (payload, 4, "winAttrs")
              val dst = Array.array (numFiles, NONE : Word32.word option)
              fun rd (i, off) =
                if i >= numFiles then ()
                else if Vector.sub (defined, i) then
                  (Array.update (dst, i, SOME (Binary.getU32LE (payload, off)));
                   rd (i + 1, off + 4))
                else rd (i + 1, off)
            in rd (0, startOff); dstOpt := SOME dst end

          fun parseBitMaskProp (payload : Word8Vector.vector, count : int) : bool vector =
            let val nb = (count + 7) div 8
            in
              if Word8Vector.length payload < nb then raise Fail "truncated 7z bitmask property"
              else Vector.tabulate (count, fn i =>
                let val b = Word8.toInt (Word8Vector.sub (payload, i div 8))
                in Word.andb (Word.>> (Word.fromInt b, Word.fromInt (7 - (i mod 8))), 0w1) <> 0w0 end)
            end

          fun propLoop () =
            case readU8 () of
              0x00 => ()
            | propId =>
                let
                  val pSz = readSmallInt ("filePropertySize", remBytes ())
                  val payload = readBytes pSz
                in
                  (case propId of
                     0x0E => emptyStream := SOME (parseBitMaskProp (payload, numFiles))
                   | 0x0F => emptyFileRaw := SOME payload
                   | 0x10 => antiRaw := SOME payload
                   | 0x11 => parseUtf16Names payload
                   | 0x12 => parseTimes (payload, ctimesArrOpt)
                   | 0x13 => parseTimes (payload, atimesArrOpt)
                   | 0x14 => parseTimes (payload, mtimesArrOpt)
                   | 0x15 => parseU32Prop (payload, winAttrsArrOpt)
                   | 0x18 => parseU64Prop (payload, startPosArrOpt)
                   | 0x19 => () (* kDummy padding *)
                   | _ => unkProps := {id = Word8.fromInt propId, data = payload} :: !unkProps);
                  propLoop ()
                end
          val () = propLoop ()

          val emptyCount =
            case !emptyStream of
              NONE => 0
            | SOME v => Vector.foldl (fn (b, a) => if b then a + 1 else a) 0 v
          val emptyFile = Option.map (fn p => parseBitMaskProp (p, emptyCount)) (!emptyFileRaw)
          val antiFlags = Option.map (fn p => parseBitMaskProp (p, emptyCount)) (!antiRaw)

          val subSizesVec =
            case mainStreamsOpt of
              SOME ms => Vector.fromList (#subStreamSizes ms)
            | NONE => Vector.fromList []
          val subCrcsVec =
            case mainStreamsOpt of
              SOME ms => Vector.fromList (#subStreamCrcs ms)
            | NONE => Vector.fromList []

          fun getOptArr (arrOpt, i) =
            case arrOpt of NONE => NONE | SOME a => Array.sub (a, i)

          val streamIdx = ref 0
          val emptyIdx = ref 0
          fun buildFile i : raw_file_info =
            let
              val isEmptySt =
                case !emptyStream of
                  NONE => false
                | SOME v => Vector.sub (v, i)
              val nm = case !namesArrOpt of NONE => "" | SOME a => Array.sub (a, i)
              val wa = getOptArr (!winAttrsArrOpt, i)
              val pm = Option.mapPartial extractPosixMode wa
              val isSymMode = case pm of SOME m => Word32.andb (m, 0wxF000) = 0wxA000 | NONE => false
            in
              if isEmptySt then
                let
                  val ei = !emptyIdx
                  val () = emptyIdx := ei + 1
                  val isEf = case emptyFile of SOME v => ei < Vector.length v andalso Vector.sub (v, ei) | NONE => false
                  val isAnti = case antiFlags of SOME v => ei < Vector.length v andalso Vector.sub (v, ei) | NONE => false
                  val k = if isAnti then AntiItem else if isEf then (if isSymMode then Symlink else File) else Directory
                in
                  {name = nm, kind = k, hasStream = false,
                   size = IntInf.fromInt 0, crc32 = NONE,
                   ctime = getOptArr (!ctimesArrOpt, i),
                   atime = getOptArr (!atimesArrOpt, i),
                   mtime = getOptArr (!mtimesArrOpt, i),
                   winAttrs = wa, posixMode = pm,
                   startPos = getOptArr (!startPosArrOpt, i)}
                end
              else
                let
                  val si = !streamIdx
                  val () = streamIdx := si + 1
                  val () = if si >= Vector.length subSizesVec then raise Fail "7z more non-empty files than substreams" else ()
                  val sz = Vector.sub (subSizesVec, si)
                  val crc = if si < Vector.length subCrcsVec then Vector.sub (subCrcsVec, si) else NONE
                  val k = if isSymMode then Symlink else File
                in
                  {name = nm, kind = k, hasStream = true,
                   size = sz, crc32 = crc,
                   ctime = getOptArr (!ctimesArrOpt, i),
                   atime = getOptArr (!atimesArrOpt, i),
                   mtime = getOptArr (!mtimesArrOpt, i),
                   winAttrs = wa, posixMode = pm,
                   startPos = getOptArr (!startPosArrOpt, i)}
                end
            end
          val files = List.tabulate (numFiles, buildFile)
        in (files, List.rev (!unkProps)) end
    in
      if len = 0 then
        PlainHeader {archiveProperties = [], additionalStreams = NONE, mainStreams = NONE, files = [], unknownFileProperties = []}
      else
        case readU8 () of
          0x17 => EncodedHeader (parseStreamsInfo true)
        | 0x01 =>
            let
              val archProps = ref ([] : raw_property list)
              val addStreams = ref (NONE : streams_info option)
              val mainStreams = ref (NONE : streams_info option)
              val filesR = ref ([] : raw_file_info list)
              val unkFileProps = ref ([] : raw_property list)
              val seenArch = ref false
              val seenAdd = ref false
              val seenMain = ref false
              val seenFiles = ref false
              fun parseArchProps () =
                case readU8 () of
                  0x00 => ()
                | pid =>
                    let val sz = readSmallInt ("archPropSize", remBytes ())
                        val d = readBytes sz
                    in archProps := {id = Word8.fromInt pid, data = d} :: !archProps; parseArchProps () end
              fun hdrLoop () =
                case readU8 () of
                  0x00 => ()
                | 0x02 =>
                    (if !seenArch then raise Fail "duplicate 7z kArchiveProperties" else seenArch := true;
                     parseArchProps (); hdrLoop ())
                | 0x03 =>
                    (if !seenAdd then raise Fail "duplicate 7z kAdditionalStreamsInfo" else seenAdd := true;
                     addStreams := SOME (parseStreamsInfo false); hdrLoop ())
                | 0x04 =>
                    (if !seenMain then raise Fail "duplicate 7z kMainStreamsInfo" else seenMain := true;
                     mainStreams := SOME (parseStreamsInfo false); hdrLoop ())
                | 0x05 =>
                    (if !seenFiles then raise Fail "duplicate 7z kFilesInfo" else seenFiles := true;
                     let val (fs, up) = parseFilesInfo (!mainStreams)
                     in filesR := fs; unkFileProps := up; hdrLoop () end)
                | id => raise Fail ("unexpected top-level 7z Header property: " ^ Int.toString id)
              val () = hdrLoop ()
            in
              PlainHeader {
                archiveProperties = List.rev (!archProps),
                additionalStreams = !addStreams,
                mainStreams = !mainStreams,
                files = !filesR,
                unknownFileProperties = !unkFileProps
              }
            end
        | id => raise Fail ("expected 7z kHeader (0x01) or kEncodedHeader (0x17), got " ^ Int.toString id)
    end

  (* ---- NextHeader Wire Encoder ---- *)

  fun pushRealU64 (b : ByteBuf.t, n : IntInf.int) = ByteBuf.pushBytes (b, encodeRealU64 n)

  fun pushBitVector (b : ByteBuf.t, bs : bool list) =
    let
      val v = Vector.fromList bs
      val n = Vector.length v
      val nb = (n + 7) div 8
      fun emitByte bi =
        if bi >= nb then ()
        else
          let
            fun accBits (k, acc) =
              if k >= 8 then acc
              else
                let val idx = bi * 8 + k
                    val bit = if idx < n andalso Vector.sub (v, idx) then Word.toInt (Word.<< (0w1, Word.fromInt (7 - k))) else 0
                in accBits (k + 1, acc + bit) end
          in ByteBuf.pushIntByte (b, accBits (0, 0)); emitByte (bi + 1) end
    in emitByte 0 end

  fun pushAllOrBits (b : ByteBuf.t, bs : bool list) =
    if List.all (fn x => x) bs then ByteBuf.pushIntByte (b, 1)
    else (ByteBuf.pushIntByte (b, 0); pushBitVector (b, bs))

  fun pushDigests (b : ByteBuf.t, crcs : Word32.word option list) =
    if List.exists Option.isSome crcs then
      (ByteBuf.pushIntByte (b, 0x0A);
       pushAllOrBits (b, List.map Option.isSome crcs);
       List.app (fn SOME c => ByteBuf.pushU32LE (b, c) | NONE => ()) crcs)
    else ()

  fun encodeStreamsInfo (b : ByteBuf.t, si : streams_info) =
    let
      (* PackInfo *)
      val () =
        if not (null (#packSizes si)) then
          (ByteBuf.pushIntByte (b, 0x06);
           pushRealU64 (b, #packPos si);
           pushRealU64 (b, IntInf.fromInt (List.length (#packSizes si)));
           ByteBuf.pushIntByte (b, 0x09);
           List.app (fn sz => pushRealU64 (b, sz)) (#packSizes si);
           pushDigests (b, #packCrcs si);
           ByteBuf.pushIntByte (b, 0x00))
        else ()
      (* UnpackInfo *)
      val fs = #folders si
      val () =
        if not (null fs) then
          (ByteBuf.pushIntByte (b, 0x07);
           ByteBuf.pushIntByte (b, 0x0B);
           pushRealU64 (b, IntInf.fromInt (List.length fs));
           ByteBuf.pushIntByte (b, 0); (* external = 0 *)
           List.app (fn f : folder =>
             let
               val () = pushRealU64 (b, IntInf.fromInt (List.length (#coders f)))
               val () = List.app (fn c : coder =>
                 let
                   val mBytes = methodToBytes (#method c)
                   val isComplex = #numInStreams c <> 1 orelse #numOutStreams c <> 1
                   val hasAttrs = Word8Vector.length (#properties c) > 0
                   val flags = Word8Vector.length mBytes + (if isComplex then 0x10 else 0) + (if hasAttrs then 0x20 else 0)
                 in
                   ByteBuf.pushIntByte (b, flags);
                   ByteBuf.pushBytes (b, mBytes);
                   if isComplex then
                     (pushRealU64 (b, IntInf.fromInt (#numInStreams c));
                      pushRealU64 (b, IntInf.fromInt (#numOutStreams c)))
                   else ();
                   if hasAttrs then
                     (pushRealU64 (b, IntInf.fromInt (Word8Vector.length (#properties c)));
                      ByteBuf.pushBytes (b, #properties c))
                   else ()
                 end) (#coders f)
               val () = List.app (fn {inIndex, outIndex} : bind_pair =>
                 (pushRealU64 (b, IntInf.fromInt inIndex);
                  pushRealU64 (b, IntInf.fromInt outIndex))) (#bindPairs f)
               val () =
                 if List.length (#packedStreamIndices f) > 1 then
                   List.app (fn pi => pushRealU64 (b, IntInf.fromInt pi)) (#packedStreamIndices f)
                 else ()
             in () end) fs;
           ByteBuf.pushIntByte (b, 0x0C);
           List.app (fn f : folder => List.app (fn sz => pushRealU64 (b, sz)) (#unpackSizes f)) fs;
           pushDigests (b, List.map #unpackCrc fs);
           ByteBuf.pushIntByte (b, 0x00))
        else ()
      (* SubStreamsInfo *)
      val counts = #numUnpackStreamsPerFolder si
      val needMulti = List.exists (fn c => c <> 1) counts
      val needSubCrcs =
        let
          fun anyNeed ([], [], _) = false
            | anyNeed (f :: fr, cnt :: cr, cs) =
                if cnt = 1 andalso Option.isSome (#unpackCrc f) then
                  anyNeed (fr, cr, case cs of _ :: r => r | [] => [])
                else
                  let
                    fun take (0, xs, acc) = (xs, acc)
                      | take (k, x :: xs, acc) = take (k - 1, xs, acc orelse Option.isSome x)
                      | take (_, [], acc) = ([], acc)
                    val (restCs, hit) = take (cnt, cs, false)
                  in hit orelse anyNeed (fr, cr, restCs) end
            | anyNeed _ = false
        in anyNeed (fs, counts, #subStreamCrcs si) end
      val () =
        if not (null fs) then
          let
            (* Emit SubStreamsInfo whenever there are multiple streams per folder, sub-CRCs, or main stream folders *)
            val emitMulti = needMulti
          in
            if emitMulti orelse needSubCrcs then
              (ByteBuf.pushIntByte (b, 0x08);
               if emitMulti then
                 (ByteBuf.pushIntByte (b, 0x0D);
                  List.app (fn c => pushRealU64 (b, IntInf.fromInt c)) counts;
                  ByteBuf.pushIntByte (b, 0x09);
                  let
                    fun emitSubSizes ([], _) = ()
                      | emitSubSizes (cnt :: cr, ss) =
                          let
                            fun emitK (k, xs) =
                              if k <= 1 then (case xs of _ :: r => r | [] => [])
                              else
                                case xs of
                                  x :: r => (pushRealU64 (b, x); emitK (k - 1, r))
                                | [] => []
                            val rest = if cnt = 0 then ss else emitK (cnt, ss)
                          in emitSubSizes (cr, rest) end
                  in emitSubSizes (counts, #subStreamSizes si) end)
               else ();
               if needSubCrcs then
                 let
                   fun collect ([], [], _, acc) = List.rev acc
                     | collect (f :: fr, cnt :: cr, cs, acc) =
                         if cnt = 1 andalso Option.isSome (#unpackCrc f) then
                           collect (fr, cr, case cs of _ :: r => r | [] => [], acc)
                         else
                           let
                             fun take (0, xs, a) = (xs, a)
                               | take (k, x :: xs, a) = take (k - 1, xs, x :: a)
                               | take (_, [], a) = ([], a)
                             val (restCs, acc') = take (cnt, cs, acc)
                           in collect (fr, cr, restCs, acc') end
                     | collect _ = List.rev []
                 in pushDigests (b, collect (fs, counts, #subStreamCrcs si, [])) end
               else ();
               ByteBuf.pushIntByte (b, 0x00))
            else ()
          end
        else ()
    in ByteBuf.pushIntByte (b, 0x00) end

  fun pushPropBlock (b : ByteBuf.t, id : int, payload : Word8Vector.vector) =
    (ByteBuf.pushIntByte (b, id);
     pushRealU64 (b, IntInf.fromInt (Word8Vector.length payload));
     ByteBuf.pushBytes (b, payload))

  fun encodeFilesInfo (b : ByteBuf.t, files : raw_file_info list, unkProps : raw_property list) =
    let
      val () = ByteBuf.pushIntByte (b, 0x05)
      val () = pushRealU64 (b, IntInf.fromInt (List.length files))
      val emptyFlags = List.map (fn f : raw_file_info => not (#hasStream f)) files
      val emptyFilesList = List.filter (fn f : raw_file_info => not (#hasStream f)) files
      val () =
        if not (null emptyFilesList) then
          let
            val pEmpty = ByteBuf.new 16
            val () = pushBitVector (pEmpty, emptyFlags)
            val () = pushPropBlock (b, 0x0E, ByteBuf.toVector pEmpty)
            val efFlags = List.map (fn f : raw_file_info => #kind f = File orelse #kind f = Symlink) emptyFilesList
            val () =
              if List.exists (fn x => x) efFlags then
                let val p = ByteBuf.new 16 in pushBitVector (p, efFlags); pushPropBlock (b, 0x0F, ByteBuf.toVector p) end
              else ()
            val antiFlags = List.map (fn f : raw_file_info => #kind f = AntiItem) emptyFilesList
            val () =
              if List.exists (fn x => x) antiFlags then
                let val p = ByteBuf.new 16 in pushBitVector (p, antiFlags); pushPropBlock (b, 0x10, ByteBuf.toVector p) end
              else ()
          in () end
        else ()

      (* kName (UTF-16LE NUL-terminated) *)
      val () =
        if not (null files) then
          let
            fun hasNul s =
              let val n = String.size s
                  fun lp i = if i >= n then false else if String.sub (s, i) = #"\000" then true else lp (i + 1)
              in lp 0 end
            val p = ByteBuf.new 128
            val () = ByteBuf.pushIntByte (p, 0) (* external = 0 *)
            val () = List.app (fn f : raw_file_info =>
              let
                val () = if hasNul (#name f) then raise Fail "7z filename contains embedded NUL byte" else ()
                val u16 = Encoding.encodeString (Encoding.Utf16LE, #name f)
              in ByteBuf.pushBytes (p, u16); ByteBuf.pushU16LE (p, 0) end) files
          in pushPropBlock (b, 0x11, ByteBuf.toVector p) end
        else ()

      fun emitTimeProp (id : int, getOpt : raw_file_info -> DateTime.instant option) =
        let val vals = List.map getOpt files
        in
          if List.exists Option.isSome vals then
            let
              val p = ByteBuf.new 64
              val () = pushAllOrBits (p, List.map Option.isSome vals)
              val () = ByteBuf.pushIntByte (p, 0) (* external = 0 *)
              val () = List.app (fn SOME t => ByteBuf.pushU64LE (p, ArchiveTime.instantToNtfsTicks t) | NONE => ()) vals
            in pushPropBlock (b, id, ByteBuf.toVector p) end
          else ()
        end

      val () = emitTimeProp (0x12, #ctime)
      val () = emitTimeProp (0x13, #atime)
      val () = emitTimeProp (0x14, #mtime)

      val hasAnyWinAttr =
        List.exists (fn f : raw_file_info => Option.isSome (#winAttrs f) orelse Option.isSome (#posixMode f)) files
      val () =
        if hasAnyWinAttr then
          let
            val p = ByteBuf.new 64
            val () = ByteBuf.pushIntByte (p, 1) (* AllAreDefined = 1, matching official 7-Zip & libarchive *)
            val () = ByteBuf.pushIntByte (p, 0) (* external = 0 *)
            val () = List.app (fn f : raw_file_info =>
              let
                val defW : Word32.word =
                  case #kind f of Directory => 0wx10 | AntiItem => 0w0 | _ => 0wx20
                val w =
                  case (#winAttrs f, #posixMode f) of
                    (NONE, NONE) => defW
                  | (SOME w0, NONE) => w0
                  | (wOpt, SOME pm) => packWinAndPosixAttrs {winAttrs = Option.getOpt (wOpt, defW), posixMode = SOME pm}
              in ByteBuf.pushU32LE (p, w) end) files
          in pushPropBlock (b, 0x15, ByteBuf.toVector p) end
        else ()
      val hasAnyStartPos = List.exists (fn f : raw_file_info => Option.isSome (#startPos f)) files
      val () =
        if hasAnyStartPos then
          let
            val vals = List.map #startPos files
            val p = ByteBuf.new 64
            val () = pushAllOrBits (p, List.map Option.isSome vals)
            val () = ByteBuf.pushIntByte (p, 0) (* external = 0 *)
            val () = List.app (fn SOME sp =>
              if IntInf.< (sp, 0) orelse IntInf.> (sp, maxU64Inf) then
                raise Fail "7z kStartPos out of uint64 range"
              else ByteBuf.pushU64LE (p, sp)
            | NONE => ()) vals
          in pushPropBlock (b, 0x18, ByteBuf.toVector p) end
        else ()
      val () = List.app (fn {id, data} : raw_property => pushPropBlock (b, Word8.toInt id, data)) unkProps
    in ByteBuf.pushIntByte (b, 0x00) end

  fun encodeNextHeader (nh : next_header) : Word8Vector.vector =
    let val b = ByteBuf.new 256
    in
      case nh of
        EncodedHeader si =>
          (ByteBuf.pushIntByte (b, 0x17);
           encodeStreamsInfo (b, si);
           ByteBuf.toVector b)
      | PlainHeader {archiveProperties, additionalStreams, mainStreams, files, unknownFileProperties} =>
          (ByteBuf.pushIntByte (b, 0x01);
           if not (null archiveProperties) then
             (ByteBuf.pushIntByte (b, 0x02);
              List.app (fn {id, data} => pushPropBlock (b, Word8.toInt id, data)) archiveProperties;
              ByteBuf.pushIntByte (b, 0x00))
           else ();
           case additionalStreams of
             SOME si => (ByteBuf.pushIntByte (b, 0x03); encodeStreamsInfo (b, si))
           | NONE => ();
           case mainStreams of
             SOME si => (ByteBuf.pushIntByte (b, 0x04); encodeStreamsInfo (b, si))
           | NONE => ();
           if not (null files) orelse not (null unknownFileProperties) then
             encodeFilesInfo (b, files, unknownFileProperties)
           else ();
           ByteBuf.pushIntByte (b, 0x00);
           ByteBuf.toVector b)
    end
end
