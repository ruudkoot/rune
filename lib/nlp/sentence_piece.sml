(* Pure-SML SentencePiece `.model` protobuf codec, Unigram Viterbi & FFBS
   sampler, and SA-IS seeded Unigram EM trainer (docs/plans/lib/nlp.md, M6).

   Implements: SENTENCE_PIECE *)
structure SentencePiece :> SENTENCE_PIECE =
struct
  datatype model_type =
      Unigram
    | Bpe
    | Word
    | Char

  datatype piece_type =
      PieceNormal
    | PieceUnknown
    | PieceControl
    | PieceUserDefined
    | PieceUnused
    | PieceByte

  type piece_entry = {
    piece : string,
    score : real,
    ptype : piece_type
  }

  type trainer_spec = {
    modelType : model_type,
    vocabSize : int,
    characterCoverage : real,
    splitByWhitespace : bool,
    splitByUnicodeScript : bool,
    splitDigits : bool,
    treatWhitespaceAsSuffix : bool,
    byteFallback : bool,
    unkId : int,
    bosId : int,
    eosId : int,
    padId : int,
    unkPiece : string,
    bosPiece : string,
    eosPiece : string,
    padPiece : string,
    unkSurface : string option
  }

  type normalizer_spec = {
    name : string,
    precompiledCharsmap : Word8Vector.vector,
    addDummyPrefix : bool,
    removeExtraWhitespaces : bool,
    escapeWhitespaces : bool,
    normalizationRuleTsv : string
  }

  type compiled_charmap = {
    units : Word32.word vector,
    pool : string
  }

  structure PairKey : HASH_KEY =
  struct
    type hash_key = int * int
    val hash = Hash.pair (Hash.int, Hash.int)
    fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
  end

  structure PairTable = HashTableFn (PairKey)

  type t = {
    limits : NlpLimits.t,
    pieces : piece_entry vector,
    trainer : trainer_spec,
    normalizer : normalizer_spec,
    denormalizer : normalizer_spec option,
    charmap : compiled_charmap option,
    pieceToIdTbl : int StringTable.table,
    trie : NlpTrie.DaTrie.t,
    scores : real vector,
    unkScore : real,
    byteIds : int option vector option,
    bpeMerges : (int * int) PairTable.table option
  }

  val metaspaceStr = "\226\150\129"
  val defaultUnkSurface = " \226\129\135 "

  (* ---- Bounded protobuf wire codec ---- *)

  fun readVarint (bytes : Word8Vector.vector, off : int, endOff : int) : Word64.word * int =
    if off < 0 orelse off >= endOff then
      NlpError.fail (NlpError.Format, "truncated protobuf varint")
    else
      let
        val maxEnd = Int.min (endOff, off + 10)
        fun scan (i, count) =
          if i >= maxEnd then
            NlpError.fail (NlpError.Format, "overlong or truncated protobuf varint (> 10 bytes)")
          else
            let
              val b = Word8Vector.sub (bytes, i)
            in
              if count = 9 andalso Word8.> (b, 0wx01) then
                NlpError.fail (NlpError.Format, "protobuf varint overflows 64 bits")
              else if Word8.andb (b, 0wx80) = 0w0 then
                i + 1
              else
                scan (i + 1, count + 1)
            end
        val termEnd = scan (off, 0)
      in
        case Leb128.decodeUnsigned (bytes, off) of
          SOME (vInf, nextOff) =>
            if nextOff <> termEnd then
              NlpError.fail (NlpError.Format, "protobuf varint decode offset mismatch")
            else
              (Word64.fromLargeInt vInf, nextOff)
        | NONE =>
            NlpError.fail (NlpError.Format, "malformed protobuf varint")
      end

  fun word64ToSignedInt32 (w : Word64.word) : int =
    let
      val lo = Word64.toLargeInt (Word64.andb (w, 0wxFFFFFFFF))
      val two32 = IntInf.<< (IntInf.fromInt 1, 0w32)
      val valInf = if lo >= IntInf.<< (IntInf.fromInt 1, 0w31) then lo - two32 else lo
    in
      IntInf.toInt valInf
    end
    handle Overflow => NlpError.fail (NlpError.Format, "protobuf int32 overflows SML int")

  fun word64ToNonNegInt (name : string, cap : int, w : Word64.word) : int =
    let
      val vInf = Word64.toLargeInt w
      val capInf = IntInf.fromInt cap
    in
      if vInf > capInf then
        NlpError.fail (
          NlpError.LimitExceeded,
          name ^ " limit exceeded: " ^ IntInf.toString vInf ^ " (cap " ^ Int.toString cap ^ ")"
        )
      else
        IntInf.toInt vInf
    end

  fun readBytesSlice (limits : NlpLimits.t) (bytes : Word8Vector.vector, off : int, endOff : int)
      : int * int * int =
    let
      val (lenW, dataOff) = readVarint (bytes, off, endOff)
      val len = word64ToNonNegInt ("decompressedBytes", #maxDecompressedBytes limits, lenW)
    in
      if len < 0 orelse dataOff + len > endOff then
        NlpError.fail (NlpError.Format, "truncated length-delimited protobuf field")
      else
        (dataOff, len, dataOff + len)
    end

  fun readStringField (limits : NlpLimits.t) (bytes : Word8Vector.vector, off : int, endOff : int)
      : string * int =
    let
      val (dataOff, len, nextOff) = readBytesSlice limits (bytes, off, endOff)
      val s = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, dataOff, SOME len)))
    in
      (s, nextOff)
    end

  fun readVectorField (limits : NlpLimits.t) (bytes : Word8Vector.vector, off : int, endOff : int)
      : Word8Vector.vector * int =
    let
      val (dataOff, len, nextOff) = readBytesSlice limits (bytes, off, endOff)
    in
      (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, dataOff, SOME len)), nextOff)
    end

  fun readFloat32 (bytes : Word8Vector.vector, off : int, endOff : int) : real * int =
    if off + 4 > endOff then
      NlpError.fail (NlpError.Format, "truncated protobuf fixed32 field")
    else
      (BinaryFloat.getF32LE (bytes, off), off + 4)

  fun skipField (limits : NlpLimits.t) (wireType : int, bytes : Word8Vector.vector, off : int, endOff : int) : int =
    case wireType of
      0 => #2 (readVarint (bytes, off, endOff))
    | 1 =>
        if off + 8 > endOff then NlpError.fail (NlpError.Format, "truncated protobuf fixed64 field")
        else off + 8
    | 2 => #3 (readBytesSlice limits (bytes, off, endOff))
    | 5 =>
        if off + 4 > endOff then NlpError.fail (NlpError.Format, "truncated protobuf fixed32 field")
        else off + 4
    | _ =>
        NlpError.fail (NlpError.Format, "unsupported protobuf wire type: " ^ Int.toString wireType)

  fun readTag (bytes : Word8Vector.vector, off : int, endOff : int) : int * int * int =
    let
      val (tagW, nextOff) = readVarint (bytes, off, endOff)
      val wireType = Word64.toInt (Word64.andb (tagW, 0w7))
      val fieldNumW = Word64.>> (tagW, 0w3)
      val fieldNum =
        if Word64.> (fieldNumW, 0wx1FFFFFFF) then
          NlpError.fail (NlpError.Format, "invalid protobuf field number")
        else
          Word64.toInt fieldNumW
    in
      if fieldNum <= 0 then
        NlpError.fail (NlpError.Format, "invalid protobuf field number 0")
      else
        (fieldNum, wireType, nextOff)
    end

  fun pushTag (buf : ByteBuf.t, fieldNum : int, wireType : int) : unit =
    let
      val tag = IntInf.fromInt (fieldNum * 8 + wireType)
    in
      Leb128.pushUnsigned (buf, tag)
    end

  fun pushVarintU (buf : ByteBuf.t, n : int) : unit =
    if n >= 0 then Leb128.pushUnsigned (buf, IntInf.fromInt n)
    else
      let
        val w64 = Word64.fromLargeInt (IntInf.fromInt n)
      in
        Leb128.pushUnsigned (buf, Word64.toLargeInt w64)
      end

  fun pushBoolField (buf : ByteBuf.t, fieldNum : int, b : bool) : unit =
    (pushTag (buf, fieldNum, 0);
     ByteBuf.pushIntByte (buf, if b then 1 else 0))

  fun pushInt32Field (buf : ByteBuf.t, fieldNum : int, n : int) : unit =
    (pushTag (buf, fieldNum, 0);
     pushVarintU (buf, n))

  fun pushStringField (buf : ByteBuf.t, fieldNum : int, s : string) : unit =
    (pushTag (buf, fieldNum, 2);
     Leb128.pushUnsigned (buf, IntInf.fromInt (String.size s));
     ByteBuf.pushString (buf, s))

  fun pushBytesField (buf : ByteBuf.t, fieldNum : int, v : Word8Vector.vector) : unit =
    (pushTag (buf, fieldNum, 2);
     Leb128.pushUnsigned (buf, IntInf.fromInt (Word8Vector.length v));
     ByteBuf.pushBytes (buf, v))

  fun pushFloatField (buf : ByteBuf.t, fieldNum : int, x : real) : unit =
    (pushTag (buf, fieldNum, 5);
     ByteBuf.pushF32LE (buf, x))

  (* ---- Precompiled charmap validation & lookup ---- *)

  fun unitOffset (u : Word32.word) : Word32.word =
    let
      val base = Word32.>> (u, 0w10)
    in
      if Word32.andb (u, 0wx200) <> 0w0 then Word32.<< (base, 0w3) else base
    end

  fun validatePrecompiled (limits : NlpLimits.t) (bytes : Word8Vector.vector) : compiled_charmap option =
    let
      val total = Word8Vector.length bytes
    in
      if total = 0 then NONE
      else
        let
          val () = NlpLimits.checkCap ("decompressedBytes", #maxDecompressedBytes limits, total)
          val () =
            if total < 4 then
              NlpError.fail (NlpError.Format, "precompiled_charsmap too short")
            else ()
          val trieBlobSizeW = Binary.getU32LE (bytes, 0)
          val trieBlobSizeInf = Word32.toLargeInt trieBlobSizeW
          val () =
            if trieBlobSizeInf > IntInf.fromInt (#maxDecompressedBytes limits)
               orelse trieBlobSizeInf + IntInf.fromInt 4 > IntInf.fromInt total
            then
              NlpError.fail (NlpError.LimitExceeded, "precompiled_charsmap trie exceeds bounds")
            else ()
          val trieBlobSize = IntInf.toInt trieBlobSizeInf
          val () =
            if trieBlobSize < 4 orelse trieBlobSize mod 4 <> 0 then
              NlpError.fail (NlpError.Format, "precompiled_charsmap trie size invalid")
            else ()
          val numUnits = trieBlobSize div 4
          val units = Vector.tabulate (numUnits, fn i => Binary.getU32LE (bytes, 4 + i * 4))
          val poolLen = total - 4 - trieBlobSize
          val pool =
            CharVector.tabulate (poolLen, fn i =>
              Char.chr (Word8.toInt (Word8Vector.sub (bytes, 4 + trieBlobSize + i))))

          fun validateLeaf (nodePos : int) : unit =
            let
              val leaf = Vector.sub (units, nodePos)
            in
              if Word32.andb (leaf, 0wx80000000) = 0w0 then
                NlpError.fail (NlpError.Format, "precompiled_charsmap leaf missing value flag")
              else
                let
                  val poolOff = Word32.toInt (Word32.andb (leaf, 0wx7FFFFFFF))
                  fun findNul i =
                    if i >= poolLen then
                      NlpError.fail (NlpError.Format, "precompiled_charsmap pool string missing NUL terminator")
                    else if String.sub (pool, i) = #"\000" then ()
                    else findNul (i + 1)
                in
                  if poolOff < 0 orelse poolOff >= poolLen then
                    NlpError.fail (NlpError.Format, "precompiled_charsmap pool offset out of bounds")
                  else
                    findNul poolOff
                end
            end

          val u0 = Vector.sub (units, 0)
          val initPosW = unitOffset u0
          val () =
            if Word32.toLargeInt initPosW >= IntInf.fromInt numUnits then
              NlpError.fail (NlpError.Format, "precompiled_charsmap root offset out of bounds")
            else ()
          val initPos = Word32.toInt initPosW
          val () =
            if Word32.andb (u0, 0wx100) <> 0w0 then validateLeaf initPos else ()

          (* Iterative DFS over reachable transitions to reject any cycle or out-of-bounds pointer *)
          val state = Array.array (numUnits, 0)
          datatype dfs_frame = Enter of int | Exit of int
          fun dfs ([]) = ()
            | dfs (Exit p :: stk) =
                (Array.update (state, p, 2); dfs stk)
            | dfs (Enter nodePos :: stk) =
                let
                  val st = Array.sub (state, nodePos)
                in
                  if st = 1 then
                    NlpError.fail (NlpError.Format, "cyclic transition in precompiled_charsmap")
                  else if st = 2 then
                    dfs stk
                  else
                    let
                      val () = Array.update (state, nodePos, 1)
                      val nodePosW = Word32.fromInt nodePos
                      fun collectEdges (c, acc) =
                        if c >= 256 then acc
                        else
                          let
                            val nextPosW = Word32.xorb (nodePosW, Word32.fromInt c)
                          in
                            if Word32.toLargeInt nextPosW >= IntInf.fromInt numUnits then
                              collectEdges (c + 1, acc)
                            else
                              let
                                val nextPos = Word32.toInt nextPosW
                                val u = Vector.sub (units, nextPos)
                              in
                                if Word32.andb (u, 0wx800000FF) <> Word32.fromInt c then
                                  collectEdges (c + 1, acc)
                                else
                                  let
                                    val nextNodeW = Word32.xorb (nextPosW, unitOffset u)
                                  in
                                    if Word32.toLargeInt nextNodeW >= IntInf.fromInt numUnits then
                                      NlpError.fail (
                                        NlpError.Format,
                                        "out-of-bounds transition in precompiled_charsmap"
                                      )
                                    else
                                      let
                                        val nextNode = Word32.toInt nextNodeW
                                      in
                                        if Word32.andb (u, 0wx100) <> 0w0 then
                                          validateLeaf nextNode
                                        else ();
                                        collectEdges (c + 1, Enter nextNode :: acc)
                                      end
                                  end
                              end
                          end
                      val children = collectEdges (1, [])
                    in
                      dfs (children @ (Exit nodePos :: stk))
                    end
                end
          val () = dfs [Enter initPos]
        in
          SOME {units = units, pool = pool}
        end
    end

  fun precompiledPrefixSearch ({units, pool} : compiled_charmap, text : string, startByte : int)
      : (int * string) option =
    let
      val trieLen = Vector.length units
      val textLen = String.size text
      val poolLen = String.size pool
      fun readCString off =
        let
          fun findEnd i =
            if i >= poolLen then i
            else if String.sub (pool, i) = #"\000" then i
            else findEnd (i + 1)
          val endIdx = findEnd off
        in
          String.substring (pool, off, endIdx - off)
        end
    in
      if trieLen = 0 orelse startByte >= textLen then NONE
      else
        let
          val initPosW = unitOffset (Vector.sub (units, 0))
          fun step (i, nodePosW, best) =
            if i >= textLen then best
            else
              let
                val c = Char.ord (String.sub (text, i))
                val nextPosW = Word32.xorb (nodePosW, Word32.fromInt c)
              in
                if Word32.toLargeInt nextPosW >= IntInf.fromInt trieLen then best
                else
                  let
                    val u = Vector.sub (units, Word32.toInt nextPosW)
                  in
                    if Word32.andb (u, 0wx800000FF) <> Word32.fromInt c then best
                    else
                      let
                        val nextNodeW = Word32.xorb (nextPosW, unitOffset u)
                      in
                        if Word32.toLargeInt nextNodeW >= IntInf.fromInt trieLen then best
                        else
                          let
                            val best' =
                              if Word32.andb (u, 0wx100) <> 0w0 then
                                let
                                  val leaf = Vector.sub (units, Word32.toInt nextNodeW)
                                in
                                  if Word32.andb (leaf, 0wx80000000) <> 0w0 then
                                    let
                                      val poolOff = Word32.toInt (Word32.andb (leaf, 0wx7FFFFFFF))
                                    in
                                      SOME (i + 1, readCString poolOff)
                                    end
                                  else best
                                end
                              else best
                          in
                            step (i + 1, nextNodeW, best')
                          end
                      end
                  end
              end
        in
          if Word32.toLargeInt initPosW >= IntInf.fromInt trieLen then NONE
          else step (startByte, initPosW, NONE)
        end
    end

  (* ---- Protobuf message parsers ---- *)

  fun parsePieceEntry (limits : NlpLimits.t) (bytes : Word8Vector.vector, startOff : int, endOff : int)
      : piece_entry =
    let
      fun loop (off, piece, score, ptype) =
        if off >= endOff then {piece = piece, score = score, ptype = ptype}
        else
          let
            val (fieldNum, wireType, valOff) = readTag (bytes, off, endOff)
          in
            case (fieldNum, wireType) of
              (1, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in loop (nxt, s, score, ptype) end
            | (2, 5) =>
                let val (sc, nxt) = readFloat32 (bytes, valOff, endOff)
                in loop (nxt, piece, sc, ptype) end
            | (3, 0) =>
                let
                  val (tv, nxt) = readVarint (bytes, valOff, endOff)
                  val pt =
                    case Word64.toInt tv of
                      1 => PieceNormal
                    | 2 => PieceUnknown
                    | 3 => PieceControl
                    | 4 => PieceUserDefined
                    | 5 => PieceUnused
                    | 6 => PieceByte
                    | other =>
                        NlpError.fail (NlpError.Format, "unknown SentencePiece.Type: " ^ Int.toString other)
                in
                  loop (nxt, piece, score, pt)
                end
            | _ =>
                let val nxt = skipField limits (wireType, bytes, valOff, endOff)
                in loop (nxt, piece, score, ptype) end
          end
    in
      loop (startOff, "", 0.0, PieceNormal)
    end

  val defaultTrainerSpec : trainer_spec = {
    modelType = Unigram,
    vocabSize = 8000,
    characterCoverage = 0.9995,
    splitByWhitespace = true,
    splitByUnicodeScript = true,
    splitDigits = false,
    treatWhitespaceAsSuffix = false,
    byteFallback = false,
    unkId = 0,
    bosId = 1,
    eosId = 2,
    padId = ~1,
    unkPiece = "<unk>",
    bosPiece = "<s>",
    eosPiece = "</s>",
    padPiece = "<pad>",
    unkSurface = NONE
  }

  fun parseTrainerSpec (limits : NlpLimits.t) (bytes : Word8Vector.vector, startOff : int, endOff : int)
      : trainer_spec =
    let
      fun loop (off, st : trainer_spec) =
        if off >= endOff then st
        else
          let
            val (fieldNum, wireType, valOff) = readTag (bytes, off, endOff)
          in
            case (fieldNum, wireType) of
              (3, 0) =>
                let
                  val (mtW, nxt) = readVarint (bytes, valOff, endOff)
                  val mt =
                    case Word64.toInt mtW of
                      1 => Unigram
                    | 2 => Bpe
                    | 3 => Word
                    | 4 => Char
                    | other =>
                        NlpError.fail (NlpError.Format, "unknown TrainerSpec.ModelType: " ^ Int.toString other)
                in
                  loop (nxt, {
                    modelType = mt, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (4, 0) =>
                let
                  val (vsW, nxt) = readVarint (bytes, valOff, endOff)
                  val vs = word64ToSignedInt32 vsW
                  val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, vs)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = vs, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (10, 5) =>
                let val (cov, nxt) = readFloat32 (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = cov,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (20, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = (w <> 0w0),
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (22, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = (w <> 0w0), splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (23, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = (w <> 0w0),
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (25, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = (w <> 0w0), treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (35, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = (w <> 0w0), unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (40, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = word64ToSignedInt32 w, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (41, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = word64ToSignedInt32 w,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (42, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = word64ToSignedInt32 w, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (43, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = word64ToSignedInt32 w, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (45, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = s,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (46, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = s, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (47, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = s, padPiece = #padPiece st,
                    unkSurface = #unkSurface st
                  })
                end
            | (48, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = s,
                    unkSurface = #unkSurface st
                  })
                end
            | (49, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                    splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                    splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                    byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                    eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                    bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                    unkSurface = SOME s
                  })
                end
            | _ =>
                let val nxt = skipField limits (wireType, bytes, valOff, endOff)
                in loop (nxt, st) end
          end
    in
      loop (startOff, defaultTrainerSpec)
    end

  val defaultNormalizerSpec : normalizer_spec = {
    name = "nmt_nfkc",
    precompiledCharsmap = Word8Vector.fromList [],
    addDummyPrefix = true,
    removeExtraWhitespaces = true,
    escapeWhitespaces = true,
    normalizationRuleTsv = ""
  }

  fun parseNormalizerSpec (limits : NlpLimits.t) (bytes : Word8Vector.vector, startOff : int, endOff : int)
      : normalizer_spec =
    let
      fun loop (off, ns : normalizer_spec) =
        if off >= endOff then ns
        else
          let
            val (fieldNum, wireType, valOff) = readTag (bytes, off, endOff)
          in
            case (fieldNum, wireType) of
              (1, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    name = s, precompiledCharsmap = #precompiledCharsmap ns,
                    addDummyPrefix = #addDummyPrefix ns,
                    removeExtraWhitespaces = #removeExtraWhitespaces ns,
                    escapeWhitespaces = #escapeWhitespaces ns,
                    normalizationRuleTsv = #normalizationRuleTsv ns
                  })
                end
            | (2, 2) =>
                let val (v, nxt) = readVectorField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    name = #name ns, precompiledCharsmap = v,
                    addDummyPrefix = #addDummyPrefix ns,
                    removeExtraWhitespaces = #removeExtraWhitespaces ns,
                    escapeWhitespaces = #escapeWhitespaces ns,
                    normalizationRuleTsv = #normalizationRuleTsv ns
                  })
                end
            | (3, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                    addDummyPrefix = (w <> 0w0),
                    removeExtraWhitespaces = #removeExtraWhitespaces ns,
                    escapeWhitespaces = #escapeWhitespaces ns,
                    normalizationRuleTsv = #normalizationRuleTsv ns
                  })
                end
            | (4, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                    addDummyPrefix = #addDummyPrefix ns,
                    removeExtraWhitespaces = (w <> 0w0),
                    escapeWhitespaces = #escapeWhitespaces ns,
                    normalizationRuleTsv = #normalizationRuleTsv ns
                  })
                end
            | (5, 0) =>
                let val (w, nxt) = readVarint (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                    addDummyPrefix = #addDummyPrefix ns,
                    removeExtraWhitespaces = #removeExtraWhitespaces ns,
                    escapeWhitespaces = (w <> 0w0),
                    normalizationRuleTsv = #normalizationRuleTsv ns
                  })
                end
            | (6, 2) =>
                let val (s, nxt) = readStringField limits (bytes, valOff, endOff)
                in
                  loop (nxt, {
                    name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                    addDummyPrefix = #addDummyPrefix ns,
                    removeExtraWhitespaces = #removeExtraWhitespaces ns,
                    escapeWhitespaces = #escapeWhitespaces ns,
                    normalizationRuleTsv = s
                  })
                end
            | _ =>
                let val nxt = skipField limits (wireType, bytes, valOff, endOff)
                in loop (nxt, ns) end
          end
    in
      loop (startOff, defaultNormalizerSpec)
    end

  (* ---- Model compilation & validation ---- *)

  fun hexByteTok (b : int) : string =
    let
      fun hd n = if n < 10 then Char.chr (48 + n) else Char.chr (65 + (n - 10))
    in
      "<0x" ^ String.implode [hd (b div 16), hd (b mod 16)] ^ ">"
    end

  fun buildBpePairTable (pieces : piece_entry vector, pieceToIdTbl : int StringTable.table)
      : (int * int) PairTable.table =
    let
      val n = Vector.length pieces
      val tbl = PairTable.new (if n < 32 then 32 else n * 2)
      val () =
        Vector.appi (fn (id, e : piece_entry) =>
          if #ptype e = PieceNormal then
            let
              val s = #piece e
              val len = String.size s
              fun splits pos =
                if pos >= len then ()
                else
                  let
                    val (_, w) = Utf8.next (s, pos)
                    val endL = pos + w
                  in
                    if endL < len then
                      let
                        val left = String.substring (s, 0, endL)
                        val right = String.substring (s, endL, len - endL)
                      in
                        case (StringTable.find (pieceToIdTbl, left),
                              StringTable.find (pieceToIdTbl, right)) of
                          (SOME lid, SOME rid) =>
                            if not (PairTable.member (tbl, (lid, rid))) then
                              PairTable.insert (tbl, (lid, rid), (id, id))
                            else ()
                        | _ => ()
                      end
                    else ();
                    splits endL
                  end
            in
              splits 0
            end
          else ()) pieces
    in
      tbl
    end

  fun compileModel (limits : NlpLimits.t)
      (pieces : piece_entry vector)
      (trainer : trainer_spec)
      (normalizer : normalizer_spec)
      (denormalizer : normalizer_spec option) : t =
    let
      val n = Vector.length pieces
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, n)
      val () =
        if n = 0 then
          NlpError.fail (NlpError.Format, "SentencePiece model contains no pieces")
        else ()
      val () =
        if #unkId trainer < ~1 orelse #unkId trainer >= n then
          NlpError.fail (NlpError.Model, "SentencePiece unk_id out of bounds")
        else ()
      val () =
        if #bosId trainer >= n orelse #eosId trainer >= n orelse #padId trainer >= n then
          NlpError.fail (NlpError.Model, "SentencePiece special token id out of bounds")
        else ()
      val charmap = validatePrecompiled limits (#precompiledCharsmap normalizer)
      val pieceToIdTbl = StringTable.new (if n < 16 then 16 else n * 2)
      val triePairs = ref []
      val minScore = ref 0.0
      val hasFinite = ref false
      val () =
        Vector.appi (fn (i, e : piece_entry) =>
          let
            val p = #piece e
            val sc = #score e
          in
            if not (StringTable.member (pieceToIdTbl, p)) then
              StringTable.insert (pieceToIdTbl, p, i)
            else ();
            if p <> "" andalso (#ptype e = PieceNormal orelse #ptype e = PieceUserDefined) then
              triePairs := ((p, i) :: !triePairs)
            else ();
            if Real.isFinite sc then
              if not (!hasFinite) orelse sc < !minScore then
                (minScore := sc; hasFinite := true)
              else ()
            else ()
          end) pieces
      val scores = Vector.tabulate (n, fn i =>
        let val sc = #score (Vector.sub (pieces, i))
        in if Real.isFinite sc then sc else 0.0 end)
      val trie = NlpTrie.DaTrie.build (List.rev (!triePairs))
      val byteIds =
        if #byteFallback trainer then
          SOME (Vector.tabulate (256, fn b => StringTable.find (pieceToIdTbl, hexByteTok b)))
        else NONE
      val bpeMerges =
        case #modelType trainer of
          Bpe => SOME (buildBpePairTable (pieces, pieceToIdTbl))
        | _ => NONE
    in
      {
        limits = limits,
        pieces = pieces,
        trainer = trainer,
        normalizer = normalizer,
        denormalizer = denormalizer,
        charmap = charmap,
        pieceToIdTbl = pieceToIdTbl,
        trie = trie,
        scores = scores,
        unkScore = if !hasFinite then !minScore - 10.0 else ~20.0,
        byteIds = byteIds,
        bpeMerges = bpeMerges
      }
    end

  fun fromModelBytes (limits : NlpLimits.t) (bytes : Word8Vector.vector) : t =
    let
      val () = NlpLimits.validate limits
      val total = Word8Vector.length bytes
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes limits, total)
      val () =
        if total = 0 then
          NlpError.fail (NlpError.Format, "empty SentencePiece model bytes")
        else ()
      val piecesDyn = DynArray.new (64, {piece = "", score = 0.0, ptype = PieceNormal})
      val trainerRef = ref NONE
      val normRef = ref NONE
      val denormRef = ref NONE
      fun scan off =
        if off >= total then ()
        else
          let
            val (fieldNum, wireType, valOff) = readTag (bytes, off, total)
          in
            case (fieldNum, wireType) of
              (1, 2) =>
                let
                  val (subStart, subLen, nxt) = readBytesSlice limits (bytes, valOff, total)
                  val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, DynArray.length piecesDyn + 1)
                  val entry = parsePieceEntry limits (bytes, subStart, subStart + subLen)
                in
                  DynArray.push (piecesDyn, entry);
                  scan nxt
                end
            | (2, 2) =>
                let
                  val (subStart, subLen, nxt) = readBytesSlice limits (bytes, valOff, total)
                in
                  trainerRef := SOME (parseTrainerSpec limits (bytes, subStart, subStart + subLen));
                  scan nxt
                end
            | (3, 2) =>
                let
                  val (subStart, subLen, nxt) = readBytesSlice limits (bytes, valOff, total)
                in
                  normRef := SOME (parseNormalizerSpec limits (bytes, subStart, subStart + subLen));
                  scan nxt
                end
            | (5, 2) =>
                let
                  val (subStart, subLen, nxt) = readBytesSlice limits (bytes, valOff, total)
                in
                  denormRef := SOME (parseNormalizerSpec limits (bytes, subStart, subStart + subLen));
                  scan nxt
                end
            | _ =>
                scan (skipField limits (wireType, bytes, valOff, total))
          end
      val () = scan 0
      val pieces = DynArray.toVector piecesDyn
      val trainer = Option.getOpt (!trainerRef, defaultTrainerSpec)
      val norm = Option.getOpt (!normRef, defaultNormalizerSpec)
    in
      compileModel limits pieces trainer norm (!denormRef)
    end

  fun fromModelFile (limits : NlpLimits.t) (path : string) : t =
    let
      val () = NlpLimits.validate limits
      val bytes =
        FileIo.readBytesBounded (IntInf.fromInt (#maxInputBytes limits), path)
          handle FileIo.FileTooLarge {limit, ...} =>
            NlpError.fail (
              NlpError.LimitExceeded,
              "SentencePiece model file exceeds maxInputBytes (" ^ IntInf.toString limit ^ ")"
            )
          | IO.Io {name, ...} =>
            NlpError.fail (NlpError.Format, "unable to read SentencePiece model '" ^ name ^ "'")
    in
      fromModelBytes limits bytes
    end

  fun encodeNormalizerSpec (ns : normalizer_spec) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 64
    in
      pushStringField (buf, 1, #name ns);
      if Word8Vector.length (#precompiledCharsmap ns) > 0 then
        pushBytesField (buf, 2, #precompiledCharsmap ns)
      else ();
      pushBoolField (buf, 3, #addDummyPrefix ns);
      pushBoolField (buf, 4, #removeExtraWhitespaces ns);
      pushBoolField (buf, 5, #escapeWhitespaces ns);
      if #normalizationRuleTsv ns <> "" then
        pushStringField (buf, 6, #normalizationRuleTsv ns)
      else ();
      ByteBuf.toVector buf
    end

  fun toModelBytes (sp : t) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 4096
      val () =
        Vector.app (fn (e : piece_entry) =>
          let
            val pbuf = ByteBuf.new 32
            val ptCode =
              case #ptype e of
                PieceNormal => 1
              | PieceUnknown => 2
              | PieceControl => 3
              | PieceUserDefined => 4
              | PieceUnused => 5
              | PieceByte => 6
          in
            pushStringField (pbuf, 1, #piece e);
            pushFloatField (pbuf, 2, #score e);
            if ptCode <> 1 then pushInt32Field (pbuf, 3, ptCode) else ();
            pushBytesField (buf, 1, ByteBuf.toVector pbuf)
          end) (#pieces sp)
      val ts = #trainer sp
      val tbuf = ByteBuf.new 128
      val mtCode =
        case #modelType ts of
          Unigram => 1
        | Bpe => 2
        | Word => 3
        | Char => 4
      val () =
        (pushInt32Field (tbuf, 3, mtCode);
         pushInt32Field (tbuf, 4, #vocabSize ts);
         pushFloatField (tbuf, 10, #characterCoverage ts);
         pushBoolField (tbuf, 20, #splitByUnicodeScript ts);
         pushBoolField (tbuf, 22, #splitByWhitespace ts);
         pushBoolField (tbuf, 23, #treatWhitespaceAsSuffix ts);
         pushBoolField (tbuf, 25, #splitDigits ts);
         pushBoolField (tbuf, 35, #byteFallback ts);
         pushInt32Field (tbuf, 40, #unkId ts);
         pushInt32Field (tbuf, 41, #bosId ts);
         pushInt32Field (tbuf, 42, #eosId ts);
         pushInt32Field (tbuf, 43, #padId ts);
         pushStringField (tbuf, 45, #unkPiece ts);
         pushStringField (tbuf, 46, #bosPiece ts);
         pushStringField (tbuf, 47, #eosPiece ts);
         pushStringField (tbuf, 48, #padPiece ts);
         case #unkSurface ts of
           SOME us => pushStringField (tbuf, 49, us)
         | NONE => ())
      val () = pushBytesField (buf, 2, ByteBuf.toVector tbuf)
      val () = pushBytesField (buf, 3, encodeNormalizerSpec (#normalizer sp))
      val () =
        case #denormalizer sp of
          SOME dn => pushBytesField (buf, 5, encodeNormalizerSpec dn)
        | NONE => ()
    in
      ByteBuf.toVector buf
    end

  fun modelType (sp : t) : model_type = #modelType (#trainer sp)
  fun vocabSize (sp : t) : int = Vector.length (#pieces sp)
  fun pieceToId (sp : t, piece : string) : int option = StringTable.find (#pieceToIdTbl sp, piece)
  fun idToPiece (sp : t, id : int) : string option =
    if id >= 0 andalso id < Vector.length (#pieces sp) then
      SOME (#piece (Vector.sub (#pieces sp, id)))
    else NONE

  (* ---- Normalization ---- *)

  fun applyCharmap (cm : compiled_charmap, s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (if n < 16 then 16 else n)
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          case precompiledPrefixSearch (cm, s, i) of
            SOME (endByte, rep) => (CharBuf.pushString (buf, rep); go endByte)
          | NONE =>
              let val (_, w) = Utf8.next (s, i)
              in
                CharBuf.pushString (buf, String.substring (s, i, w));
                go (i + w)
              end
    in
      if n = 0 then s else go 0
    end

  fun collapseWhitespaces (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (if n < 16 then 16 else n)
      fun go (i, pendingSpace, started) =
        if i >= n then CharBuf.toString buf
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val isWs = cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse CodePoint.isWhiteSpace cp
          in
            if isWs then
              go (i + w, started, started)
            else
              (if pendingSpace then CharBuf.pushChar (buf, #" ") else ();
               CharBuf.pushString (buf, String.substring (s, i, w));
               go (i + w, false, true))
          end
    in
      go (0, false, false)
    end

  fun escapeSpaces (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (if n < 16 then 16 else n * 2)
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #" " then CharBuf.pushString (buf, metaspaceStr)
            else CharBuf.pushChar (buf, c);
            go (i + 1)
          end
    in
      go 0
    end

  fun normalizeText (sp : t) (s : string) : string =
    let
      val ns = #normalizer sp
      val ts = #trainer sp
      val s1 =
        case #charmap sp of
          SOME cm => applyCharmap (cm, s)
        | NONE =>
            if #name ns = "nmt_nfkc" orelse #name ns = "nfkc" orelse #name ns = "nfkc_cf" then
              let val k = Normalize.nfkc s
              in if #name ns = "nfkc_cf" then CaseFold.foldString k else k end
            else if #name ns = "nfkd" then Normalize.nfkd s
            else s
      val s2 = if #removeExtraWhitespaces ns then collapseWhitespaces s1 else s1
    in
      if s2 = "" then ""
      else
        let
          val s3 =
            if #addDummyPrefix ns then
              if #treatWhitespaceAsSuffix ts then
                if String.isSuffix " " s2 then s2 else s2 ^ " "
              else
                if String.isPrefix " " s2 then s2 else " " ^ s2
            else s2
        in
          if #escapeWhitespaces ns then escapeSpaces s3 else s3
        end
    end

  (* ---- Unigram lattice, Viterbi & FFBS / A* N-best ---- *)

  fun emitFallback (sp : t, w : string, sb : int, eb : int, acc : int list) : int list =
    case #byteIds sp of
      SOME bVec =>
        let
          fun pushB (i, a) =
            if i >= eb then a
            else
              let val b = Char.ord (String.sub (w, i))
              in
                case Vector.sub (bVec, b) of
                  SOME bid => pushB (i + 1, bid :: a)
                | NONE =>
                    let val uid = #unkId (#trainer sp)
                    in
                      if uid >= 0 then uid :: a
                      else NlpError.fail (NlpError.Vocab, "SentencePiece missing byte fallback and unk_id")
                    end
              end
        in
          pushB (sb, acc)
        end
    | NONE =>
        let val uid = #unkId (#trainer sp)
        in
          if uid >= 0 then
            case acc of
              prev :: _ => if prev = uid then acc else uid :: acc
            | [] => [uid]
          else
            NlpError.fail (NlpError.Vocab, "SentencePiece unknown scalar without unk_id")
        end

  fun viterbiIds (sp : t, w : string) : int list =
    let
      val n = String.size w
    in
      if n = 0 then []
      else
        let
          val bestScore = Array.array (n + 1, Real.negInf)
          val bestPrev = Array.array (n + 1, ~1)
          val bestTok = Array.array (n + 1, ~1)
          val () = Array.update (bestScore, 0, 0.0)
          val scores = #scores sp
          val trie = #trie sp
          val pieces = #pieces sp
          val unkScore = #unkScore sp

          fun dp pos =
            if pos >= n then ()
            else
              let
                val (_, charW) = Utf8.next (w, pos)
                val scPos = Array.sub (bestScore, pos)
              in
                if Real.isFinite scPos then
                  let
                    val matches = NlpTrie.DaTrie.commonPrefixSearch (trie, w, pos)
                    val matchedSingle = ref false
                    val () =
                      List.app (fn (bLen, tid) =>
                        if bLen > 0 then
                          let
                            val entry = Vector.sub (pieces, tid)
                            val edgeScore =
                              case #ptype entry of
                                PieceUserDefined => 0.0
                              | _ => Vector.sub (scores, tid)
                            val cand = scPos + edgeScore
                          in
                            if bLen = charW then matchedSingle := true else ();
                            if cand > Array.sub (bestScore, pos + bLen) then
                              (Array.update (bestScore, pos + bLen, cand);
                               Array.update (bestPrev, pos + bLen, pos);
                               Array.update (bestTok, pos + bLen, tid))
                            else ()
                          end
                        else ()) matches
                    val () =
                      if not (!matchedSingle) then
                        let val cand = scPos + unkScore
                        in
                          if cand > Array.sub (bestScore, pos + charW) then
                            (Array.update (bestScore, pos + charW, cand);
                             Array.update (bestPrev, pos + charW, pos);
                             Array.update (bestTok, pos + charW, ~2))
                          else ()
                        end
                      else ()
                  in
                    dp (pos + charW)
                  end
                else
                  dp (pos + charW)
              end
          val () = dp 0

          fun backtrack (pos, rawSegs) =
            if pos <= 0 then rawSegs
            else
              let
                val prev = Array.sub (bestPrev, pos)
                val tid = Array.sub (bestTok, pos)
              in
                if prev < 0 then
                  NlpError.fail (NlpError.Model, "SentencePiece Viterbi failed to reach end of input")
                else
                  backtrack (prev, (tid, prev, pos) :: rawSegs)
              end
          val segs = backtrack (n, [])
          fun expand ([], acc) = List.rev acc
            | expand ((tid, sb, eb) :: rest, acc) =
                if tid = ~2 then expand (rest, emitFallback (sp, w, sb, eb, acc))
                else expand (rest, tid :: acc)
        in
          expand (segs, [])
        end
    end

  fun logSumExp (a : real, b : real) : real =
    if not (Real.isFinite a) then b
    else if not (Real.isFinite b) then a
    else if a >= b then a + Math.ln (1.0 + Math.exp (b - a))
    else b + Math.ln (1.0 + Math.exp (a - b))

  fun sampleFullLatticeFFBS (sp : t, w : string, alpha : real, seed : Word64.word) : int list =
    let
      val n = String.size w
    in
      if n = 0 then []
      else
        let
          val alphaFwd = Array.array (n + 1, Real.negInf)
          val incoming = Array.array (n + 1, ([] : (int * int * real) list))
          val () = Array.update (alphaFwd, 0, 0.0)
          val scores = #scores sp
          val trie = #trie sp
          val pieces = #pieces sp
          val unkScore = #unkScore sp

          fun forward pos =
            if pos >= n then ()
            else
              let
                val (_, charW) = Utf8.next (w, pos)
                val aPos = Array.sub (alphaFwd, pos)
              in
                if Real.isFinite aPos then
                  let
                    val matches = NlpTrie.DaTrie.commonPrefixSearch (trie, w, pos)
                    val matchedSingle = ref false
                    val () =
                      List.app (fn (bLen, tid) =>
                        if bLen > 0 then
                          let
                            val entry = Vector.sub (pieces, tid)
                            val rawSc =
                              case #ptype entry of
                                PieceUserDefined => 0.0
                              | _ => Vector.sub (scores, tid)
                            val logW = if Real.== (alpha, 0.0) then 0.0 else alpha * rawSc
                            val dst = pos + bLen
                          in
                            if bLen = charW then matchedSingle := true else ();
                            Array.update (alphaFwd, dst, logSumExp (Array.sub (alphaFwd, dst), aPos + logW));
                            Array.update (incoming, dst, (pos, tid, logW) :: Array.sub (incoming, dst))
                          end
                        else ()) matches
                    val () =
                      if not (!matchedSingle) then
                        let
                          val logW = if Real.== (alpha, 0.0) then 0.0 else alpha * unkScore
                          val dst = pos + charW
                        in
                          Array.update (alphaFwd, dst, logSumExp (Array.sub (alphaFwd, dst), aPos + logW));
                          Array.update (incoming, dst, (pos, ~2, logW) :: Array.sub (incoming, dst))
                        end
                      else ()
                  in
                    forward (pos + charW)
                  end
                else
                  forward (pos + charW)
              end
          val () = forward 0

          val rng = ref (Random.fromSeed seed)
          fun backward (pos, rawSegs) =
            if pos <= 0 then rawSegs
            else
              let
                val edges = Array.sub (incoming, pos)
                val zPos = Array.sub (alphaFwd, pos)
              in
                case edges of
                  [] => NlpError.fail (NlpError.Model, "SentencePiece FFBS lattice unreachable")
                | [(prev, tid, _)] => backward (prev, (tid, prev, pos) :: rawSegs)
                | _ =>
                    let
                      val weights =
                        List.map (fn (prev, tid, logW) =>
                          let
                            val p = Math.exp ((Array.sub (alphaFwd, prev) + logW) - zPos)
                            val pSafe = if Real.isFinite p andalso p > 0.0 then p else 0.0
                          in
                            (prev, tid, pSafe)
                          end) edges
                      val sumW = List.foldl (fn ((_, _, wt), acc) => acc + wt) 0.0 weights
                      val (u, rng') = Random.real (!rng)
                      val () = rng := rng'
                      val target = u * sumW
                      fun pick (rem, lst) =
                        case lst of
                          [] => (0, ~1)
                        | [(p, t, _)] => (p, t)
                        | (p, t, w0) :: tl =>
                            if rem <= w0 then (p, t)
                            else pick (rem - w0, tl)
                      val (chosenPrev, chosenTid) = pick (target, weights)
                    in
                      backward (chosenPrev, (chosenTid, chosenPrev, pos) :: rawSegs)
                    end
              end
          val segs = backward (n, [])
          fun expand ([], acc) = List.rev acc
            | expand ((tid, sb, eb) :: rest, acc) =
                if tid = ~2 then expand (rest, emitFallback (sp, w, sb, eb, acc))
                else expand (rest, tid :: acc)
        in
          expand (segs, [])
        end
    end

  type astar_node = {
    f : real,
    g : real,
    pos : int,
    revSegs : (int * int * int) list
  }

  fun cmpAstar (a : astar_node, b : astar_node) : order =
    Real.compare (#f b, #f a)

  fun sampleNbestAstar (sp : t, w : string, nbestSize : int, alpha : real, seed : Word64.word)
      : int list =
    let
      val n = String.size w
    in
      if n = 0 then []
      else
        let
          val scores = #scores sp
          val trie = #trie sp
          val pieces = #pieces sp
          val unkScore = #unkScore sp

          (* Collect outgoing edges at each UTF-8 boundary *)
          val outgoing = Array.array (n + 1, ([] : (int * int * real) list))
          fun buildEdges pos =
            if pos >= n then ()
            else
              let
                val (_, charW) = Utf8.next (w, pos)
                val matches = NlpTrie.DaTrie.commonPrefixSearch (trie, w, pos)
                val matchedSingle = ref false
                val es = ref []
                val () =
                  List.app (fn (bLen, tid) =>
                    if bLen > 0 then
                      let
                        val entry = Vector.sub (pieces, tid)
                        val sc =
                          case #ptype entry of
                            PieceUserDefined => 0.0
                          | _ => Vector.sub (scores, tid)
                      in
                        if bLen = charW then matchedSingle := true else ();
                        es := ((pos + bLen, tid, sc) :: !es)
                      end
                    else ()) matches
                val () =
                  if not (!matchedSingle) then
                    es := ((pos + charW, ~2, unkScore) :: !es)
                  else ()
              in
                Array.update (outgoing, pos, !es);
                buildEdges (pos + charW)
              end
          val () = buildEdges 0

          (* Backward Viterbi heuristic h[pos] = max score from pos to n *)
          val hArr = Array.array (n + 1, Real.negInf)
          val () = Array.update (hArr, n, 0.0)
          fun computeH pos =
            if pos < 0 then ()
            else
              let
                val es = Array.sub (outgoing, pos)
                val best =
                  List.foldl (fn ((dst, _, sc), acc) =>
                    let val hDst = Array.sub (hArr, dst)
                    in if Real.isFinite hDst then Real.max (acc, sc + hDst) else acc end)
                    Real.negInf es
              in
                Array.update (hArr, pos, best);
                computeH (pos - 1)
              end
          val () = computeH (n - 1)

          val pq = PriorityQueue.new cmpAstar
          val visits = Array.array (n + 1, 0)
          val maxNbest = Int.min (nbestSize, 256)
          val h0 = Array.sub (hArr, 0)
          val () = PriorityQueue.push (pq, {f = h0, g = 0.0, pos = 0, revSegs = []})

          fun search (results : ((int * int * int) list * real) list, count : int) =
            if count >= maxNbest then List.rev results
            else
              case PriorityQueue.pop pq of
                NONE => List.rev results
              | SOME node =>
                  let
                    val p = #pos node
                    val v = Array.sub (visits, p)
                  in
                    if v >= maxNbest then
                      search (results, count)
                    else
                      (Array.update (visits, p, v + 1);
                       if p = n then
                         search ((List.rev (#revSegs node), #g node) :: results, count + 1)
                       else
                         let
                           val es = Array.sub (outgoing, p)
                           val () =
                             List.app (fn (dst, tid, sc) =>
                               let
                                 val g' = #g node + sc
                                 val h' = Array.sub (hArr, dst)
                               in
                                 if Real.isFinite h' then
                                   PriorityQueue.push (pq, {
                                     f = g' + h',
                                     g = g',
                                     pos = dst,
                                     revSegs = (tid, p, dst) :: #revSegs node
                                   })
                                 else ()
                               end) es
                         in
                           search (results, count)
                         end)
                  end

          val nbest = search ([], 0)
        in
          case nbest of
            [] => viterbiIds (sp, w)
          | [(segs, _)] =>
              let
                fun expand ([], acc) = List.rev acc
                  | expand ((tid, sb, eb) :: rest, acc) =
                      if tid = ~2 then expand (rest, emitFallback (sp, w, sb, eb, acc))
                      else expand (rest, tid :: acc)
              in
                expand (segs, [])
              end
          | (_, maxSc) :: _ =>
              let
                val weights =
                  List.map (fn (segs, sc) =>
                    let
                      val wt =
                        if Real.== (alpha, 0.0) then 1.0
                        else Math.exp (alpha * (sc - maxSc))
                      val wtSafe = if Real.isFinite wt andalso wt > 0.0 then wt else 0.0
                    in
                      (segs, wtSafe)
                    end) nbest
                val sumW = List.foldl (fn ((_, wt), acc) => acc + wt) 0.0 weights
                val (u, _) = Random.real (Random.fromSeed seed)
                val target = u * sumW
                fun pick (_, []) = #1 (hd nbest)
                  | pick (_, [(sg, _)]) = sg
                  | pick (rem, (sg, w0) :: tl) =
                      if rem <= w0 then sg else pick (rem - w0, tl)
                val chosen = pick (target, weights)
                fun expand ([], acc) = List.rev acc
                  | expand ((tid, sb, eb) :: rest, acc) =
                      if tid = ~2 then expand (rest, emitFallback (sp, w, sb, eb, acc))
                      else expand (rest, tid :: acc)
              in
                expand (chosen, [])
              end
        end
    end

  (* ---- BPE, Word, and Char SentencePiece inference ---- *)

  type bpe_cand = {
    score : real,
    pos : int,
    verL : int,
    verR : int
  }

  fun cmpBpeCand (a : bpe_cand, b : bpe_cand) : order =
    case Real.compare (#score b, #score a) of
      EQUAL => Int.compare (#pos a, #pos b)
    | ord => ord

  fun bpeIds (sp : t, w : string) : int list =
    let
      val n = String.size w
    in
      if n = 0 then []
      else
        let
          val tbl = #pieceToIdTbl sp
          val scores = #scores sp
          val merges =
            case #bpeMerges sp of
              SOME m => m
            | NONE => buildBpePairTable (#pieces sp, tbl)

          fun collectInit (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val (_, cw) = Utf8.next (w, i)
                val ch = String.substring (w, i, cw)
              in
                case StringTable.find (tbl, ch) of
                  SOME id => collectInit (i + cw, (id, i, i + cw) :: acc)
                | NONE =>
                    let val fbIds = List.rev (emitFallback (sp, w, i, i + cw, []))
                    in collectInit (i + cw, List.revAppend (List.map (fn fid => (fid, i, i + cw)) fbIds, acc)) end
              end
          val initSyms = collectInit (0, [])
          val numSyms = List.length initSyms
        in
          if numSyms = 0 then []
          else if numSyms = 1 then [#1 (hd initSyms)]
          else
            let
              val symArr = Array.array (numSyms, ~1)
              val prevArr = Array.array (numSyms, ~1)
              val nextArr = Array.array (numSyms, ~1)
              val aliveArr = Array.array (numSyms, true)
              val verArr = Array.array (numSyms, 0)
              fun fill ([], _) = ()
                | fill ((id, _, _) :: rest, i) =
                    (Array.update (symArr, i, id);
                     Array.update (prevArr, i, i - 1);
                     Array.update (nextArr, i, if i + 1 < numSyms then i + 1 else ~1);
                     fill (rest, i + 1))
              val () = fill (initSyms, 0)
              val pq = PriorityQueue.new cmpBpeCand
              fun pushPair i =
                if i < 0 then ()
                else
                  let val j = Array.sub (nextArr, i)
                  in
                    if j < 0 then ()
                    else
                      case PairTable.find (merges, (Array.sub (symArr, i), Array.sub (symArr, j))) of
                        SOME (mergedId, _) =>
                          PriorityQueue.push (pq, {
                            score = Vector.sub (scores, mergedId),
                            pos = i,
                            verL = Array.sub (verArr, i),
                            verR = Array.sub (verArr, j)
                          })
                      | NONE => ()
                  end
              fun initPairs i =
                if i >= numSyms - 1 then () else (pushPair i; initPairs (i + 1))
              val () = initPairs 0
              fun isFresh (c : bpe_cand) =
                let val i = #pos c
                in
                  Array.sub (aliveArr, i)
                  andalso Array.sub (verArr, i) = #verL c
                  andalso let val j = Array.sub (nextArr, i) in
                            j >= 0 andalso Array.sub (aliveArr, j) andalso Array.sub (verArr, j) = #verR c
                          end
                end
              fun loop () =
                case PriorityQueue.pop pq of
                  NONE => ()
                | SOME c =>
                    if not (isFresh c) then loop ()
                    else
                      let
                        val i = #pos c
                        val j = Array.sub (nextArr, i)
                      in
                        case PairTable.find (merges, (Array.sub (symArr, i), Array.sub (symArr, j))) of
                          NONE => loop ()
                        | SOME (mergedId, _) =>
                            let
                              val k = Array.sub (nextArr, j)
                              val p = Array.sub (prevArr, i)
                            in
                              Array.update (symArr, i, mergedId);
                              Array.update (verArr, i, Array.sub (verArr, i) + 1);
                              Array.update (aliveArr, j, false);
                              Array.update (verArr, j, Array.sub (verArr, j) + 1);
                              Array.update (nextArr, i, k);
                              if k >= 0 then Array.update (prevArr, k, i) else ();
                              pushPair p;
                              pushPair i;
                              loop ()
                            end
                      end
              val () = loop ()
              fun collect (i, acc) =
                if i < 0 then List.rev acc
                else collect (Array.sub (nextArr, i), Array.sub (symArr, i) :: acc)
            in
              collect (0, [])
            end
        end
    end

  fun wordIds (sp : t, w : string) : int list =
    let
      val n = String.size w
      val tbl = #pieceToIdTbl sp
      val mLen = String.size metaspaceStr
      fun splitWords (i, curStart, acc) =
        if i >= n then
          let val acc' = if n > curStart then String.substring (w, curStart, n - curStart) :: acc else acc
          in List.rev acc' end
        else if #escapeWhitespaces (#normalizer sp)
                andalso i + mLen <= n
                andalso String.substring (w, i, mLen) = metaspaceStr
        then
          let
            val acc' = if i > curStart then String.substring (w, curStart, i - curStart) :: acc else acc
          in
            splitWords (i + mLen, i, acc')
          end
        else
          let val (_, cw) = Utf8.next (w, i)
          in splitWords (i + cw, curStart, acc) end
      val ws = splitWords (0, 0, [])
    in
      List.foldr (fn (word, acc) =>
        case StringTable.find (tbl, word) of
          SOME id => id :: acc
        | NONE =>
            let val uid = #unkId (#trainer sp)
            in
              if uid >= 0 then uid :: acc
              else NlpError.fail (NlpError.Vocab, "Word model unknown token '" ^ word ^ "' without unk_id")
            end) [] ws
    end

  fun charIds (sp : t, w : string) : int list =
    let
      val n = String.size w
      val tbl = #pieceToIdTbl sp
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val (_, cw) = Utf8.next (w, i)
            val ch = String.substring (w, i, cw)
          in
            case StringTable.find (tbl, ch) of
              SOME id => go (i + cw, id :: acc)
            | NONE => go (i + cw, emitFallback (sp, w, i, i + cw, acc))
          end
    in
      go (0, [])
    end

  fun encodeIds (sp : t) (text : string) : int vector =
    let
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits sp), String.size text)
      val norm = normalizeText sp text
      val idList =
        if norm = "" then []
        else
          case #modelType (#trainer sp) of
            Unigram => viterbiIds (sp, norm)
          | Bpe => bpeIds (sp, norm)
          | Word => wordIds (sp, norm)
          | Char => charIds (sp, norm)
      val vec = Vector.fromList idList
      val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits sp), Vector.length vec)
    in
      vec
    end

  fun encodePieces (sp : t) (text : string) : string vector =
    let
      val ids = encodeIds sp text
      val pieces = #pieces sp
    in
      Vector.map (fn id => #piece (Vector.sub (pieces, id))) ids
    end

  fun encodeSample (sp : t) {nbestSize : int, alpha : real, seed : Word64.word} (text : string)
      : int vector =
    let
      val () =
        if Real.isNan alpha orelse alpha < 0.0 then
          NlpError.fail (NlpError.Format, "encodeSample alpha must be non-negative")
        else ()
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits sp), String.size text)
      val norm = normalizeText sp text
      val idList =
        if norm = "" then []
        else
          case #modelType (#trainer sp) of
            Unigram =>
              if nbestSize = 1 then viterbiIds (sp, norm)
              else if nbestSize <= 0 then sampleFullLatticeFFBS (sp, norm, alpha, seed)
              else sampleNbestAstar (sp, norm, nbestSize, alpha, seed)
          | Bpe => bpeIds (sp, norm)
          | Word => wordIds (sp, norm)
          | Char => charIds (sp, norm)
      val vec = Vector.fromList idList
      val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits sp), Vector.length vec)
    in
      vec
    end

  (* ---- Decoding ---- *)

  fun hexByteVal (c : char) : int option =
    let val o0 = Char.ord c
    in
      if o0 >= 48 andalso o0 <= 57 then SOME (o0 - 48)
      else if o0 >= 65 andalso o0 <= 70 then SOME (o0 - 55)
      else if o0 >= 97 andalso o0 <= 102 then SOME (o0 - 87)
      else NONE
    end

  fun parseByteToken (tok : string) : Word8.word option =
    if String.size tok = 6
       andalso String.isPrefix "<0x" tok
       andalso String.sub (tok, 5) = #">"
    then
      case (hexByteVal (String.sub (tok, 3)), hexByteVal (String.sub (tok, 4))) of
        (SOME hi, SOME lo) => SOME (Word8.fromInt (hi * 16 + lo))
      | _ => NONE
    else NONE

  fun replaceMetaspace (s : string) : string =
    let
      val n = String.size s
      val m = String.size metaspaceStr
      val buf = CharBuf.new (if n < 16 then 16 else n)
      fun go i =
        if i >= n then CharBuf.toString buf
        else if i + m <= n andalso String.substring (s, i, m) = metaspaceStr then
          (CharBuf.pushChar (buf, #" "); go (i + m))
        else
          (CharBuf.pushChar (buf, String.sub (s, i)); go (i + 1))
    in
      go 0
    end

  fun decodeIds (sp : t) (ids : int vector) : string =
    let
      val pieces = #pieces sp
      val nVocab = Vector.length pieces
      val nIds = Vector.length ids
      val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits sp), nIds)
      val buf = CharBuf.new (if nIds < 16 then 16 else nIds * 4)
      val byteAcc = ref ([] : Word8.word list)
      fun flushBytes () =
        case !byteAcc of
          [] => ()
        | bs =>
            let
              val v = Word8Vector.fromList (List.rev bs)
              val s = Encoding.decodeBytesWith (Encoding.Utf8, Encoding.Replace, v)
            in
              CharBuf.pushString (buf, s);
              byteAcc := []
            end
      val unkSurface = Option.getOpt (#unkSurface (#trainer sp), #unkPiece (#trainer sp))
      val () =
        Vector.app (fn id =>
          if id < 0 orelse id >= nVocab then
            NlpError.fail (NlpError.Vocab, "SentencePiece decode id out of bounds: " ^ Int.toString id)
          else
            let val e = Vector.sub (pieces, id)
            in
              case #ptype e of
                PieceControl => flushBytes ()
              | PieceUnused => flushBytes ()
              | PieceUnknown => (flushBytes (); CharBuf.pushString (buf, unkSurface))
              | PieceByte =>
                  (case parseByteToken (#piece e) of
                     SOME b => byteAcc := (b :: !byteAcc)
                   | NONE => (flushBytes (); CharBuf.pushString (buf, #piece e)))
              | _ =>
                  (flushBytes ();
                   CharBuf.pushString (buf, #piece e))
            end) ids
      val () = flushBytes ()
      val raw = CharBuf.toString buf
      val unescaped =
        if #escapeWhitespaces (#normalizer sp) then replaceMetaspace raw else raw
    in
      if #addDummyPrefix (#normalizer sp) then
        if #treatWhitespaceAsSuffix (#trainer sp) then
          if String.isSuffix " " unescaped then
            String.substring (unescaped, 0, String.size unescaped - 1)
          else unescaped
        else
          if String.isPrefix " " unescaped then
            String.extract (unescaped, 1, NONE)
          else unescaped
      else unescaped
    end

  (* ---- Bridge to Tokenizer.t ---- *)

  fun toTokenizer (sp : t) : Tokenizer.t =
    let
      val ns = #normalizer sp
      val ts = #trainer sp
      val pieces = #pieces sp

      val normParts = ref ([] : Tokenizer.normalizer list)
      val () =
        if Word8Vector.length (#precompiledCharsmap ns) > 0 then
          normParts := (Tokenizer.NormPrecompiled (#precompiledCharsmap ns) :: !normParts)
        else if #name ns = "nmt_nfkc" orelse #name ns = "nfkc" then
          normParts := (Tokenizer.NormNfkc :: !normParts)
        else if #name ns = "nfkc_cf" then
          normParts := (Tokenizer.NormLowercase :: Tokenizer.NormNfkc :: !normParts)
        else if #name ns = "nfkd" then
          normParts := (Tokenizer.NormNfkd :: !normParts)
        else ()
      val () =
        if #removeExtraWhitespaces ns then
          normParts := (
            Tokenizer.NormReplace {pattern = "\\s+", isRegex = true, content = " "}
            :: Tokenizer.NormStrip {left = true, right = true}
            :: !normParts
          )
        else ()
      val normalizerOpt =
        case List.rev (!normParts) of
          [] => NONE
        | [single] => SOME single
        | many => SOME (Tokenizer.NormSequence many)

      val preTokenizerOpt =
        if #escapeWhitespaces ns then
          SOME (Tokenizer.PreMetaspace {
            replacement = metaspaceStr,
            prependScheme = if #addDummyPrefix ns then "always" else "never",
            split = false
          })
        else if #addDummyPrefix ns then
          SOME (Tokenizer.PreMetaspace {
            replacement = " ",
            prependScheme = "always",
            split = false
          })
        else NONE

      val addedTokens = ref ([] : Tokenizer.added_token list)
      val () =
        Vector.appi (fn (id, e : piece_entry) =>
          case #ptype e of
            PieceControl =>
              addedTokens := ({
                id = id,
                content = #piece e,
                singleWord = false,
                lstrip = false,
                rstrip = false,
                normalized = false,
                special = true
              } :: !addedTokens)
          | PieceUnknown =>
              addedTokens := ({
                id = id,
                content = #piece e,
                singleWord = false,
                lstrip = false,
                rstrip = false,
                normalized = false,
                special = true
              } :: !addedTokens)
          | PieceUserDefined =>
              addedTokens := ({
                id = id,
                content = #piece e,
                singleWord = false,
                lstrip = false,
                rstrip = false,
                normalized = false,
                special = false
              } :: !addedTokens)
          | _ => ()) pieces

      val model =
        case #modelType ts of
          Unigram =>
            Tokenizer.ModelUnigram {
              vocab = Vector.map (fn e => (#piece e, #score e)) pieces,
              unkId = if #unkId ts >= 0 then SOME (#unkId ts) else NONE,
              byteFallback = #byteFallback ts
            }
        | Char =>
            Tokenizer.ModelUnigram {
              vocab = Vector.map (fn e => (#piece e, #score e)) pieces,
              unkId = if #unkId ts >= 0 then SOME (#unkId ts) else NONE,
              byteFallback = #byteFallback ts
            }
        | Word =>
            let
              val vocabList = Vector.foldri (fn (id, e, acc) => (#piece e, id) :: acc) [] pieces
            in
              Tokenizer.ModelWordLevel {
                vocab = vocabList,
                unkToken = #unkPiece ts
              }
            end
        | Bpe =>
            let
              val vocabList = Vector.foldri (fn (id, e, acc) => (#piece e, id) :: acc) [] pieces
              val sortedNormals =
                ListSort.sort (fn ((id1, sc1), (id2, sc2)) =>
                  case Real.compare (sc2, sc1) of
                    EQUAL => Int.compare (id1, id2)
                  | ord => ord)
                  (Vector.foldri (fn (id, e, acc) =>
                    if #ptype e = PieceNormal andalso String.size (#piece e) > 1 then
                      (id, #score e) :: acc
                    else acc) [] pieces)
              val merges =
                List.mapPartial (fn (id, _) =>
                  let
                    val s = #piece (Vector.sub (pieces, id))
                    val len = String.size s
                    fun findSplit pos =
                      if pos >= len then NONE
                      else
                        let val (_, cw) = Utf8.next (s, pos)
                        in
                          if pos + cw < len then
                            let
                              val l = String.substring (s, 0, pos + cw)
                              val r = String.substring (s, pos + cw, len - pos - cw)
                            in
                              if StringTable.member (#pieceToIdTbl sp, l)
                                 andalso StringTable.member (#pieceToIdTbl sp, r)
                              then SOME (l, r)
                              else findSplit (pos + cw)
                            end
                          else findSplit (pos + cw)
                        end
                  in
                    findSplit 0
                  end) sortedNormals
              val bm = BpeTokenizer.newBpe (#limits sp) {
                vocab = vocabList,
                merges = merges,
                unkToken = if #unkId ts >= 0 then SOME (#unkPiece ts) else NONE,
                continuingSubwordPrefix = NONE,
                endOfWordSuffix = NONE,
                fuseUnk = true,
                byteFallback = #byteFallback ts,
                dropout = NONE,
                ignoreMerges = false
              }
            in
              Tokenizer.ModelBpe bm
            end

      val decParts = ref ([] : Tokenizer.decoder list)
      val () =
        if #escapeWhitespaces ns then
          decParts := (Tokenizer.DecReplace {pattern = metaspaceStr, isRegex = false, content = " "} :: !decParts)
        else ()
      val () =
        if #byteFallback ts then
          decParts := (Tokenizer.DecByteFallback :: !decParts)
        else ()
      val () = decParts := (Tokenizer.DecFuse :: !decParts)
      val () =
        if #addDummyPrefix ns then
          decParts := (Tokenizer.DecStrip {content = " ", startCount = 1, stopCount = 0} :: !decParts)
        else ()
      val decoderOpt =
        case List.rev (!decParts) of
          [] => NONE
        | [single] => SOME single
        | many => SOME (Tokenizer.DecSequence many)
    in
      Tokenizer.fromParts (#limits sp) {
        normalizer = normalizerOpt,
        preTokenizer = preTokenizerOpt,
        model = model,
        postProcessor = NONE,
        decoder = decoderOpt,
        addedTokens = List.rev (!addedTokens),
        truncation = NONE,
        padding = NONE
      }
    end

  (* ---- Unigram EM Trainer (SA-IS seeded + EM + shrinking) ---- *)

  fun splitWordsOnMetaspace (s : string) : string list =
    let
      val n = String.size s
      val m = String.size metaspaceStr
      fun go (i, curStart, acc) =
        if i >= n then
          let val acc' = if n > curStart then String.substring (s, curStart, n - curStart) :: acc else acc
          in List.rev acc' end
        else if i + m <= n andalso String.substring (s, i, m) = metaspaceStr then
          let val acc' = if i > curStart then String.substring (s, curStart, i - curStart) :: acc else acc
          in go (i + m, i, acc') end
        else
          let val (_, cw) = Utf8.next (s, i)
          in go (i + cw, curStart, acc) end
    in
      go (0, 0, [])
    end

  fun utf8ScalarCount (s : string) : int =
    let
      val n = String.size s
      fun go (i, c) =
        if i >= n then c
        else let val (_, w) = Utf8.next (s, i) in go (i + w, c + 1) end
    in
      go (0, 0)
    end

  fun trainUnigram
      (opts : {
        vocabSize : int,
        seedMultiplier : int,
        shrinkingFactor : real,
        numSubIterations : int,
        characterCoverage : real,
        unkToken : string,
        specialTokens : string list
      }) (corpus : string list) : t =
    let
      val limits = NlpLimits.defaults
      val targetVocab = #vocabSize opts
      val seedMul = #seedMultiplier opts
      val shrink = #shrinkingFactor opts
      val numSubIter = #numSubIterations opts
      val coverage = #characterCoverage opts
      val unkTok = #unkToken opts

      val () =
        if targetVocab <= 0 orelse seedMul < 1 orelse numSubIter < 1 then
          NlpError.fail (NlpError.Format, "vocabSize, seedMultiplier, and numSubIterations must be positive")
        else if Real.isNan shrink orelse shrink <= 0.0 orelse shrink >= 1.0 then
          NlpError.fail (NlpError.Format, "shrinkingFactor must be in (0.0, 1.0)")
        else if Real.isNan coverage orelse coverage <= 0.0 orelse coverage > 1.0 then
          NlpError.fail (NlpError.Format, "characterCoverage must be in (0.0, 1.0]")
        else if unkTok = "" then
          NlpError.fail (NlpError.Vocab, "unkToken must be non-empty")
        else ()
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, targetVocab)

      val fixedList =
        let
          val seen = StringTable.new 16
          val () = StringTable.insert (seen, unkTok, ())
          val acc = ref [(unkTok, PieceUnknown)]
          val () =
            List.app (fn st =>
              if st <> "" andalso not (StringTable.member (seen, st)) then
                (StringTable.insert (seen, st, ());
                 acc := ((st, PieceControl) :: !acc))
              else ()) (#specialTokens opts)
        in
          List.rev (!acc)
        end
      val numFixed = List.length fixedList
      val () =
        if targetVocab < numFixed then
          NlpError.fail (NlpError.Vocab, "vocabSize smaller than fixed special tokens count")
        else ()

      (* Normalize corpus sentences and count words + characters *)
      val wordCounts = StringTable.new 256
      val wordsDyn = DynArray.new (256, "")
      val charCounts = StringTable.new 128
      val charsDyn = DynArray.new (128, "")
      val totalBytes = ref 0
      val totalChars = ref 0

      fun normSentence doc =
        let
          val k = collapseWhitespaces (Normalize.nfkc doc)
        in
          if k = "" then "" else escapeSpaces (" " ^ k)
        end

      val () =
        List.app (fn doc =>
          let
            val () = totalBytes := !totalBytes + String.size doc
            val () = NlpLimits.checkCap ("corpusBytes", #maxInputBytes limits, !totalBytes)
            val nd = normSentence doc
          in
            if nd = "" then ()
            else
              let
                val ws = splitWordsOnMetaspace nd
                val () =
                  List.app (fn w =>
                    case StringTable.find (wordCounts, w) of
                      SOME c => StringTable.insert (wordCounts, w, c + 1)
                    | NONE => (StringTable.insert (wordCounts, w, 1); DynArray.push (wordsDyn, w))) ws
                val n = String.size nd
                fun scanChars i =
                  if i >= n then ()
                  else
                    let
                      val (_, cw) = Utf8.next (nd, i)
                      val ch = String.substring (nd, i, cw)
                    in
                      totalChars := !totalChars + 1;
                      (case StringTable.find (charCounts, ch) of
                         SOME c => StringTable.insert (charCounts, ch, c + 1)
                       | NONE => (StringTable.insert (charCounts, ch, 1); DynArray.push (charsDyn, ch)));
                      scanChars (i + cw)
                    end
              in
                scanChars 0
              end
          end) corpus

      val wordPairs =
        ListSort.sort (fn ((w1, f1), (w2, f2)) =>
          case Int.compare (f2, f1) of
            EQUAL => String.compare (w1, w2)
          | ord => ord)
          (DynArray.foldr (fn (w, acc) => (w, StringTable.lookup (wordCounts, w)) :: acc) [] wordsDyn)

      (* Character coverage selection *)
      val sortedChars =
        ListSort.sort (fn ((c1, f1), (c2, f2)) =>
          case Int.compare (f2, f1) of
            EQUAL => String.compare (c1, c2)
          | ord => ord)
          (DynArray.foldr (fn (c, acc) => (c, StringTable.lookup (charCounts, c)) :: acc) [] charsDyn)

      val reqCharTarget = Real.ceil (coverage * Real.fromInt (!totalChars))
      val maxCharSlots = Int.max (0, targetVocab - numFixed)
      fun selectReqChars ([], _, _, acc) = List.rev acc
        | selectReqChars ((ch, f) :: rest, covered, count, acc) =
            if count >= maxCharSlots then List.rev acc
            else if count > 0 andalso covered >= reqCharTarget andalso ch <> metaspaceStr then
              (* Always ensure metaspace is included if space fits, otherwise stop once coverage met *)
              let
                val hasMeta = List.exists (fn (s, _) => s = metaspaceStr) rest
              in
                if hasMeta then
                  selectReqChars (rest, covered, count, acc)
                else List.rev acc
              end
            else
              selectReqChars (rest, covered + f, count + 1, (ch, f) :: acc)

      val reqChars = selectReqChars (sortedChars, 0, 0, [])
      val reqCharSet = StringTable.new 128
      val () = List.app (fn (ch, _) => StringTable.insert (reqCharSet, ch, ())) reqChars

      (* Seed candidate subwords via SA-IS SuffixArray.frequentUtf8Substrings *)
      val seedCap =
        let
          val prodInf = IntInf.* (IntInf.fromInt targetVocab, IntInf.fromInt seedMul)
          val maxV = IntInf.fromInt (#maxVocabSize limits)
        in
          IntInf.toInt (IntInf.min (prodInf, maxV))
        end

      val seedCorpusStr =
        let
          val buf = CharBuf.new 1024
          val limitBytes = 262144
          fun addWord (w, freq, rem) =
            if rem <= 0 then rem
            else
              let
                val reps = Int.min (freq, 4)
                fun loop (k, r) =
                  if k <= 0 orelse r <= 0 then r
                  else
                    (CharBuf.pushString (buf, w);
                     CharBuf.pushChar (buf, #"\n");
                     loop (k - 1, r - String.size w - 1))
              in
                loop (reps, rem)
              end
          val _ = List.foldl (fn ((w, f), rem) => addWord (w, f, rem)) limitBytes wordPairs
        in
          CharBuf.toString buf
        end

      val saCandidates =
        if String.size seedCorpusStr < 2 then []
        else
          NlpTrie.SuffixArray.frequentUtf8Substrings (seedCorpusStr, {
            minLen = 2,
            maxLen = 16,
            minFreq = 2,
            maxResults = seedCap
          })

      val candTbl = StringTable.new 256
      val candKeysDyn = DynArray.new (256, "")
      val () = List.app (fn (s, _) => StringTable.insert (candTbl, s, 0)) fixedList
      val () = List.app (fn (ch, f) =>
        if not (StringTable.member (candTbl, ch)) then
          (StringTable.insert (candTbl, ch, f); DynArray.push (candKeysDyn, ch))
        else ()) reqChars

      fun addSubCand (sub, freq) =
        if sub <> "" andalso not (CharVector.exists (fn c => c = #"\n") sub)
           andalso utf8ScalarCount sub >= 2
           andalso StringTable.size candTbl < seedCap
        then
          case StringTable.find (candTbl, sub) of
            SOME f => StringTable.insert (candTbl, sub, Int.max (f, freq))
          | NONE => (StringTable.insert (candTbl, sub, freq); DynArray.push (candKeysDyn, sub))
        else ()

      val () = List.app addSubCand saCandidates

      (* Fallback substring enumeration for tiny corpora so multi-char subwords are always available *)
      val () =
        if StringTable.size candTbl < seedCap then
          List.app (fn (w, freq) =>
            if StringTable.size candTbl >= seedCap then ()
            else
              let
                val wn = String.size w
                fun walkStarts i =
                  if i >= wn orelse StringTable.size candTbl >= seedCap then ()
                  else
                    let
                      val (_, cw0) = Utf8.next (w, i)
                      fun walkEnds (j, scCount) =
                        if j > wn orelse scCount > 8 orelse StringTable.size candTbl >= seedCap then ()
                        else
                          (if scCount >= 2 then
                             addSubCand (String.substring (w, i, j - i), freq)
                           else ();
                           if j < wn then
                             let val (_, cw) = Utf8.next (w, j)
                             in walkEnds (j + cw, scCount + 1) end
                           else ())
                    in
                      walkEnds (i + cw0, 1);
                      walkStarts (i + cw0)
                    end
              in
                walkStarts 0
              end) wordPairs
        else ()

      (* Build active normal vocabulary list *)
      val initNormals =
        let
          val candList = DynArray.toList candKeysDyn
          val totalF =
            List.foldl (fn (tok, sum) => sum + StringTable.lookup (candTbl, tok)) 0 candList
          val totalR = if totalF > 0 then Real.fromInt totalF else 1.0
          val raw =
            List.map (fn tok =>
              let
                val f = StringTable.lookup (candTbl, tok)
                val isReq = StringTable.member (reqCharSet, tok)
                val initSc = Math.ln (Real.fromInt (Int.max (1, f)) / totalR)
              in
                (tok, initSc, isReq)
              end) candList
        in
          ListSort.sort (fn ((t1, s1, _), (t2, s2, _)) =>
            case Real.compare (s2, s1) of
              EQUAL => String.compare (t1, t2)
            | ord => ord) raw
        end

      val desiredNormals = Int.max (0, targetVocab - numFixed)

      fun runEmIterations (normals : (string * real * bool) list, iters : int)
          : (string * real * bool) list * NlpTrie.DaTrie.t * real =
        let
          val m = List.length normals
          val tokArr = Array.array (m, "")
          val scArr = Array.array (m, 0.0)
          val reqArr = Array.array (m, false)
          val pairs = ref []
          val minSc = ref 0.0
          val _ =
            List.foldl (fn ((tok, sc, req), i) =>
              (Array.update (tokArr, i, tok);
               Array.update (scArr, i, sc);
               Array.update (reqArr, i, req);
               pairs := ((tok, i) :: !pairs);
               if sc < !minSc then minSc := sc else ();
               i + 1)) 0 normals
          val trie = NlpTrie.DaTrie.build (List.rev (!pairs))
          val unkSc = !minSc - 10.0

          fun oneEmStep () =
            let
              val expected = Array.array (m, 0.0)
              val () =
                List.app (fn (w, freq) =>
                  let
                    val wn = String.size w
                    val freqR = Real.fromInt freq
                    val alpha = Array.array (wn + 1, Real.negInf)
                    val beta = Array.array (wn + 1, Real.negInf)
                    val edges = Array.array (wn + 1, ([] : (int * int * real) list))
                    val () = Array.update (alpha, 0, 0.0)
                    val () = Array.update (beta, wn, 0.0)

                    fun fwd pos =
                      if pos >= wn then ()
                      else
                        let
                          val (_, cw) = Utf8.next (w, pos)
                          val aPos = Array.sub (alpha, pos)
                        in
                          if Real.isFinite aPos then
                            let
                              val ms = NlpTrie.DaTrie.commonPrefixSearch (trie, w, pos)
                              val matchedSingle = ref false
                              val es = ref []
                              val () =
                                List.app (fn (bLen, tid) =>
                                  if bLen > 0 then
                                    let
                                      val sc = Array.sub (scArr, tid)
                                      val dst = pos + bLen
                                    in
                                      if bLen = cw then matchedSingle := true else ();
                                      Array.update (alpha, dst, logSumExp (Array.sub (alpha, dst), aPos + sc));
                                      es := ((dst, tid, sc) :: !es)
                                    end
                                  else ()) ms
                              val () =
                                if not (!matchedSingle) then
                                  let val dst = pos + cw
                                  in
                                    Array.update (alpha, dst, logSumExp (Array.sub (alpha, dst), aPos + unkSc));
                                    es := ((dst, ~1, unkSc) :: !es)
                                  end
                                else ()
                            in
                              Array.update (edges, pos, !es);
                              fwd (pos + cw)
                            end
                          else fwd (pos + cw)
                        end
                    val () = fwd 0

                    fun bwd pos =
                      if pos < 0 then ()
                      else
                        let
                          val es = Array.sub (edges, pos)
                          val bPos =
                            List.foldl (fn ((dst, _, sc), acc) =>
                              let val bd = Array.sub (beta, dst)
                              in if Real.isFinite bd then logSumExp (acc, sc + bd) else acc end)
                              Real.negInf es
                        in
                          Array.update (beta, pos, bPos);
                          bwd (pos - 1)
                        end
                    val () = bwd (wn - 1)

                    val z = Array.sub (alpha, wn)
                  in
                    if Real.isFinite z then
                      let
                        fun accum pos =
                          if pos >= wn then ()
                          else
                            let
                              val aPos = Array.sub (alpha, pos)
                            in
                              if Real.isFinite aPos then
                                List.app (fn (dst, tid, sc) =>
                                  if tid >= 0 then
                                    let
                                      val bd = Array.sub (beta, dst)
                                      val contrib =
                                        if Real.isFinite bd then freqR * Math.exp (aPos + sc + bd - z)
                                        else 0.0
                                    in
                                      if Real.isFinite contrib andalso contrib > 0.0 then
                                        Array.update (expected, tid, Array.sub (expected, tid) + contrib)
                                      else ()
                                    end
                                  else ()) (Array.sub (edges, pos))
                              else ();
                              accum (pos + 1)
                            end
                      in
                        accum 0
                      end
                    else ()
                  end) wordPairs

              val totalExp =
                Array.foldl (fn (e, acc) => acc + e) 0.0 expected
              val safeTotal = if totalExp > 0.0 then totalExp else 1.0
              val floorSc = Math.ln (1.0e~9 / safeTotal)
              fun updateScores i =
                if i >= m then ()
                else
                  let
                    val e = Array.sub (expected, i)
                    val newSc = if e > 0.0 then Math.ln (e / safeTotal) else floorSc
                  in
                    Array.update (scArr, i, newSc);
                    updateScores (i + 1)
                  end
            in
              updateScores 0
            end

          fun loopIter k =
            if k <= 0 then ()
            else (oneEmStep (); loopIter (k - 1))
          val () = loopIter iters

          val minAfter =
            Array.foldl Real.min 0.0 scArr
          val updated =
            List.tabulate (m, fn i =>
              (Array.sub (tokArr, i), Array.sub (scArr, i), Array.sub (reqArr, i)))
        in
          (updated, trie, minAfter - 10.0)
        end

      fun viterbiTokenFreqs (normals : (string * real * bool) list, trie : NlpTrie.DaTrie.t, unkSc : real)
          : int array =
        let
          val m = List.length normals
          val scVec = Vector.fromList (List.map #2 normals)
          val freqArr = Array.array (m, 0)
          val () =
            List.app (fn (w, freq) =>
              let
                val wn = String.size w
                val bestSc = Array.array (wn + 1, Real.negInf)
                val bestPrev = Array.array (wn + 1, ~1)
                val bestTok = Array.array (wn + 1, ~1)
                val () = Array.update (bestSc, 0, 0.0)
                fun dp pos =
                  if pos >= wn then ()
                  else
                    let
                      val (_, cw) = Utf8.next (w, pos)
                      val sp0 = Array.sub (bestSc, pos)
                    in
                      if Real.isFinite sp0 then
                        let
                          val ms = NlpTrie.DaTrie.commonPrefixSearch (trie, w, pos)
                          val matchedSingle = ref false
                          val () =
                            List.app (fn (bLen, tid) =>
                              if bLen > 0 then
                                let val cand = sp0 + Vector.sub (scVec, tid)
                                in
                                  if bLen = cw then matchedSingle := true else ();
                                  if cand > Array.sub (bestSc, pos + bLen) then
                                    (Array.update (bestSc, pos + bLen, cand);
                                     Array.update (bestPrev, pos + bLen, pos);
                                     Array.update (bestTok, pos + bLen, tid))
                                  else ()
                                end
                              else ()) ms
                          val () =
                            if not (!matchedSingle) then
                              let val cand = sp0 + unkSc
                              in
                                if cand > Array.sub (bestSc, pos + cw) then
                                  (Array.update (bestSc, pos + cw, cand);
                                   Array.update (bestPrev, pos + cw, pos);
                                   Array.update (bestTok, pos + cw, ~2))
                                else ()
                              end
                            else ()
                        in
                          dp (pos + cw)
                        end
                      else dp (pos + cw)
                    end
                val () = dp 0
                fun bt pos =
                  if pos <= 0 then ()
                  else
                    let
                      val prev = Array.sub (bestPrev, pos)
                      val tid = Array.sub (bestTok, pos)
                    in
                      if tid >= 0 then
                        Array.update (freqArr, tid, Array.sub (freqArr, tid) + freq)
                      else ();
                      if prev >= 0 then bt prev else ()
                    end
              in
                bt wn
              end) wordPairs
        in
          freqArr
        end

      fun altScoreWithout (tok : string, selfTid : int, scVec : real vector, trie : NlpTrie.DaTrie.t, unkSc : real)
          : real =
        let
          val wn = String.size tok
          val bestSc = Array.array (wn + 1, Real.negInf)
          val () = Array.update (bestSc, 0, 0.0)
          fun dp pos =
            if pos >= wn then ()
            else
              let
                val (_, cw) = Utf8.next (tok, pos)
                val sp0 = Array.sub (bestSc, pos)
              in
                if Real.isFinite sp0 then
                  let
                    val ms = NlpTrie.DaTrie.commonPrefixSearch (trie, tok, pos)
                    val matchedSingle = ref false
                    val () =
                      List.app (fn (bLen, tid) =>
                        if bLen > 0 andalso tid <> selfTid then
                          let val cand = sp0 + Vector.sub (scVec, tid)
                          in
                            if bLen = cw then matchedSingle := true else ();
                            if cand > Array.sub (bestSc, pos + bLen) then
                              Array.update (bestSc, pos + bLen, cand)
                            else ()
                          end
                        else ()) ms
                    val () =
                      if not (!matchedSingle) then
                        let val cand = sp0 + unkSc
                        in
                          if cand > Array.sub (bestSc, pos + cw) then
                            Array.update (bestSc, pos + cw, cand)
                          else ()
                        end
                      else ()
                  in
                    dp (pos + cw)
                  end
                else dp (pos + cw)
              end
          val () = dp 0
        in
          Array.sub (bestSc, wn)
        end

      fun trainLoop (normals : (string * real * bool) list) : (string * real * bool) list =
        let
          val (updated, trie, unkSc) = runEmIterations (normals, numSubIter)
          val curNormals = List.length updated
        in
          if curNormals <= desiredNormals then updated
          else
            let
              val freqArr = viterbiTokenFreqs (updated, trie, unkSc)
              val scVec = Vector.fromList (List.map #2 updated)
              val reqList = ref ([] : (string * real * bool) list)
              val optList = ref ([] : ((string * real * bool) * real) list)
              val _ =
                List.foldl (fn (item as (tok, sc, req), tid) =>
                  (if req then
                     reqList := (item :: !reqList)
                   else
                     let
                       val f = Array.sub (freqArr, tid)
                       val loss =
                         if f <= 0 then 0.0
                         else
                           let val alt = altScoreWithout (tok, tid, scVec, trie, unkSc)
                           in Real.fromInt f * (sc - alt) end
                     in
                       optList := ((item, loss) :: !optList)
                     end;
                   tid + 1)) 0 updated
              val curTotal = curNormals + numFixed
              val nextTotal = Int.max (targetVocab, Real.floor (Real.fromInt curTotal * shrink))
              val keepTotal = Int.min (curNormals, Int.max (0, nextTotal - numFixed))
              val numReq = List.length (!reqList)
              val keepOpt = Int.max (0, keepTotal - numReq)
              val sortedOpt =
                ListSort.sort (fn (((t1, _, _), l1), ((t2, _, _), l2)) =>
                  case Real.compare (l2, l1) of
                    EQUAL => String.compare (t1, t2)
                  | ord => ord) (!optList)
              val keptOpt =
                List.map #1 (if List.length sortedOpt > keepOpt then List.take (sortedOpt, keepOpt) else sortedOpt)
              val nextNormals = List.revAppend (!reqList, keptOpt)
            in
              if List.length nextNormals >= curNormals then
                (* Force progress if shrinking rounded to same count *)
                let
                  val forceKeep = Int.max (desiredNormals, curNormals - 1)
                  val optLimit = Int.max (0, forceKeep - numReq)
                  val forcedOpt =
                    List.map #1 (if List.length sortedOpt > optLimit then List.take (sortedOpt, optLimit) else sortedOpt)
                in
                  trainLoop (List.revAppend (!reqList, forcedOpt))
                end
              else
                trainLoop nextNormals
            end
        end

      val shrunkNormals =
        if List.length initNormals <= desiredNormals then initNormals
        else trainLoop initNormals

      val (finalNormals, _, _) = runEmIterations (shrunkNormals, numSubIter)
      val sortedFinalNormals =
        ListSort.sort (fn ((t1, s1, _), (t2, s2, _)) =>
          case Real.compare (s2, s1) of
            EQUAL => String.compare (t1, t2)
          | ord => ord) finalNormals

      val pieceEntries =
        Vector.fromList (
          List.map (fn (tok, pt) => {piece = tok, score = 0.0, ptype = pt}) fixedList
          @ List.map (fn (tok, sc, _) => {piece = tok, score = sc, ptype = PieceNormal}) sortedFinalNormals
        )

      fun findSpecialId name =
        let
          fun go i =
            if i >= numFixed then ~1
            else if #piece (Vector.sub (pieceEntries, i)) = name then i
            else go (i + 1)
        in
          go 0
        end

      val bosId = findSpecialId "<s>"
      val eosId = findSpecialId "</s>"
      val padId = findSpecialId "<pad>"

      val trainer : trainer_spec = {
        modelType = Unigram,
        vocabSize = Vector.length pieceEntries,
        characterCoverage = coverage,
        splitByWhitespace = true,
        splitByUnicodeScript = true,
        splitDigits = false,
        treatWhitespaceAsSuffix = false,
        byteFallback = false,
        unkId = 0,
        bosId = bosId,
        eosId = eosId,
        padId = padId,
        unkPiece = unkTok,
        bosPiece = "<s>",
        eosPiece = "</s>",
        padPiece = "<pad>",
        unkSurface = SOME unkTok
      }
    in
      compileModel limits pieceEntries trainer defaultNormalizerSpec NONE
    end
end
