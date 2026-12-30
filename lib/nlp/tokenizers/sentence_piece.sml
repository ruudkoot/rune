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

  type compiled_charmap = TokenizerUtil.precompiled_charmap

  structure PairKey =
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

  (* ---- Protobuf wire helpers over lib/protobuf (ProtoWire) ---- *)

  fun toProtoLimits (limits : NlpLimits.t) : ProtoWire.limits = {
    maxBytes = IntInf.fromInt (Int.max (#maxInputBytes limits, #maxDecompressedBytes limits)),
    maxDepth = 16,
    maxFieldBytes = IntInf.fromInt (#maxDecompressedBytes limits),
    maxRepeated = Int.max (1, #maxVocabSize limits),
    allowGroups = false
  }

  fun wrapProto (f : unit -> 'a) : 'a =
    f ()
    handle ProtoWire.Error {code = ProtoWire.LimitExceeded, message} =>
             NlpError.fail (NlpError.LimitExceeded, message)
         | ProtoWire.Error {message, ...} =>
             NlpError.fail (NlpError.Format, message)

  fun readIntInfAsInt (c : ProtoWire.cursor) : int * ProtoWire.cursor =
    let
      val (v, nxt) = ProtoWire.readVarint c
      val i = IntInf.toInt v handle Overflow => NlpError.fail (NlpError.Format, "protobuf varint overflows SML int")
    in
      (i, nxt)
    end

  fun pushBoolField (buf : ByteBuf.t, fieldNum : int, b : bool) : unit =
    ProtoWire.pushFieldBool (buf, IntInf.fromInt fieldNum, b)

  fun pushInt32Field (buf : ByteBuf.t, fieldNum : int, n : int) : unit =
    let
      val u =
        if n >= 0 then IntInf.fromInt n
        else Word64.toLargeInt (Word64.fromLargeInt (IntInf.fromInt n))
    in
      ProtoWire.pushFieldVarint (buf, IntInf.fromInt fieldNum, u)
    end

  fun pushStringField (buf : ByteBuf.t, fieldNum : int, s : string) : unit =
    ProtoWire.pushFieldString (buf, IntInf.fromInt fieldNum, s)

  fun pushBytesField (buf : ByteBuf.t, fieldNum : int, v : Word8Vector.vector) : unit =
    ProtoWire.pushFieldBytes (buf, IntInf.fromInt fieldNum, v)

  fun pushFloatField (buf : ByteBuf.t, fieldNum : int, x : real) : unit =
    ProtoWire.pushFieldFloat32 (buf, IntInf.fromInt fieldNum, x)

  (* ---- Protobuf message parsers ---- *)

  fun parsePieceEntry (pwLim : ProtoWire.limits) (sl : Word8VectorSlice.slice) : piece_entry =
    let
      fun loop (c, piece, score, ptype) =
        case ProtoWire.readTag pwLim c of
          NONE => {piece = piece, score = score, ptype = ptype}
        | SOME (fieldNum, wireType, valC) =>
            (case (IntInf.toInt fieldNum handle Overflow => ~1, wireType) of
               (1, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
                 in loop (nxt, s, score, ptype) end
             | (2, ProtoWire.Fixed32) =>
                 let val (sc, nxt) = ProtoWire.readFloat32 valC
                 in loop (nxt, piece, sc, ptype) end
             | (3, ProtoWire.Varint) =>
                 let
                   val (tv, nxt) = readIntInfAsInt valC
                   val pt =
                     case tv of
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
                 let val nxt = ProtoWire.skipField (pwLim, 0, wireType, valC)
                 in loop (nxt, piece, score, ptype) end)
    in
      loop (ProtoWire.fromSlice pwLim sl, "", 0.0, PieceNormal)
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

  fun parseTrainerSpec (limits : NlpLimits.t, pwLim : ProtoWire.limits) (sl : Word8VectorSlice.slice)
      : trainer_spec =
    let
      fun loop (c, st : trainer_spec) =
        case ProtoWire.readTag pwLim c of
          NONE => st
        | SOME (fieldNum, wireType, valC) =>
            (case (IntInf.toInt fieldNum handle Overflow => ~1, wireType) of
               (3, ProtoWire.Varint) =>
                 let
                   val (mtCode, nxt) = readIntInfAsInt valC
                   val mt =
                     case mtCode of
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
             | (4, ProtoWire.Varint) =>
                 let
                   val (vs32, nxt) = ProtoWire.readSigned32 valC
                   val vs = Int32.toInt vs32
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
             | (10, ProtoWire.Fixed32) =>
                 let val (cov, nxt) = ProtoWire.readFloat32 valC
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
             | (20, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = b,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (22, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = b, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (23, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = b,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (25, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = b, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (35, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = b, unkId = #unkId st, bosId = #bosId st,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (40, ProtoWire.Varint) =>
                 let val (v32, nxt) = ProtoWire.readSigned32 valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = Int32.toInt v32, bosId = #bosId st,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (41, ProtoWire.Varint) =>
                 let val (v32, nxt) = ProtoWire.readSigned32 valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = Int32.toInt v32,
                     eosId = #eosId st, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (42, ProtoWire.Varint) =>
                 let val (v32, nxt) = ProtoWire.readSigned32 valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                     eosId = Int32.toInt v32, padId = #padId st, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (43, ProtoWire.Varint) =>
                 let val (v32, nxt) = ProtoWire.readSigned32 valC
                 in
                   loop (nxt, {
                     modelType = #modelType st, vocabSize = #vocabSize st, characterCoverage = #characterCoverage st,
                     splitByWhitespace = #splitByWhitespace st, splitByUnicodeScript = #splitByUnicodeScript st,
                     splitDigits = #splitDigits st, treatWhitespaceAsSuffix = #treatWhitespaceAsSuffix st,
                     byteFallback = #byteFallback st, unkId = #unkId st, bosId = #bosId st,
                     eosId = #eosId st, padId = Int32.toInt v32, unkPiece = #unkPiece st,
                     bosPiece = #bosPiece st, eosPiece = #eosPiece st, padPiece = #padPiece st,
                     unkSurface = #unkSurface st
                   })
                 end
             | (45, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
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
             | (46, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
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
             | (47, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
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
             | (48, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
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
             | (49, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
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
                 let val nxt = ProtoWire.skipField (pwLim, 0, wireType, valC)
                 in loop (nxt, st) end)
    in
      loop (ProtoWire.fromSlice pwLim sl, defaultTrainerSpec)
    end

  val defaultNormalizerSpec : normalizer_spec = {
    name = "nmt_nfkc",
    precompiledCharsmap = Word8Vector.fromList [],
    addDummyPrefix = true,
    removeExtraWhitespaces = true,
    escapeWhitespaces = true,
    normalizationRuleTsv = ""
  }

  fun parseNormalizerSpec (pwLim : ProtoWire.limits) (sl : Word8VectorSlice.slice)
      : normalizer_spec =
    let
      fun loop (c, ns : normalizer_spec) =
        case ProtoWire.readTag pwLim c of
          NONE => ns
        | SOME (fieldNum, wireType, valC) =>
            (case (IntInf.toInt fieldNum handle Overflow => ~1, wireType) of
               (1, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
                 in
                   loop (nxt, {
                     name = s, precompiledCharsmap = #precompiledCharsmap ns,
                     addDummyPrefix = #addDummyPrefix ns,
                     removeExtraWhitespaces = #removeExtraWhitespaces ns,
                     escapeWhitespaces = #escapeWhitespaces ns,
                     normalizationRuleTsv = #normalizationRuleTsv ns
                   })
                 end
             | (2, ProtoWire.Bytes) =>
                 let val (vSl, nxt) = ProtoWire.readBytesSlice pwLim valC
                 in
                   loop (nxt, {
                     name = #name ns, precompiledCharsmap = Word8VectorSlice.vector vSl,
                     addDummyPrefix = #addDummyPrefix ns,
                     removeExtraWhitespaces = #removeExtraWhitespaces ns,
                     escapeWhitespaces = #escapeWhitespaces ns,
                     normalizationRuleTsv = #normalizationRuleTsv ns
                   })
                 end
             | (3, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                     addDummyPrefix = b,
                     removeExtraWhitespaces = #removeExtraWhitespaces ns,
                     escapeWhitespaces = #escapeWhitespaces ns,
                     normalizationRuleTsv = #normalizationRuleTsv ns
                   })
                 end
             | (4, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                     addDummyPrefix = #addDummyPrefix ns,
                     removeExtraWhitespaces = b,
                     escapeWhitespaces = #escapeWhitespaces ns,
                     normalizationRuleTsv = #normalizationRuleTsv ns
                   })
                 end
             | (5, ProtoWire.Varint) =>
                 let val (b, nxt) = ProtoWire.readBool valC
                 in
                   loop (nxt, {
                     name = #name ns, precompiledCharsmap = #precompiledCharsmap ns,
                     addDummyPrefix = #addDummyPrefix ns,
                     removeExtraWhitespaces = #removeExtraWhitespaces ns,
                     escapeWhitespaces = b,
                     normalizationRuleTsv = #normalizationRuleTsv ns
                   })
                 end
             | (6, ProtoWire.Bytes) =>
                 let val (s, nxt) = ProtoWire.readString pwLim valC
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
                 let val nxt = ProtoWire.skipField (pwLim, 0, wireType, valC)
                 in loop (nxt, ns) end)
    in
      loop (ProtoWire.fromSlice pwLim sl, defaultNormalizerSpec)
    end

  (* ---- Model compilation & validation ---- *)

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
        if #bosId trainer < ~1 orelse #bosId trainer >= n
           orelse #eosId trainer < ~1 orelse #eosId trainer >= n
           orelse #padId trainer < ~1 orelse #padId trainer >= n
        then
          NlpError.fail (NlpError.Model, "SentencePiece special token id out of bounds")
        else ()
      val charmap = TokenizerUtil.validatePrecompiledOpt limits (#precompiledCharsmap normalizer)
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
            if not (Real.isFinite sc) then
              NlpError.fail (NlpError.Format, "SentencePiece piece has non-finite score")
            else ();
            if not (StringTable.member (pieceToIdTbl, p)) then
              StringTable.insert (pieceToIdTbl, p, i)
            else ();
            if p <> "" andalso (#ptype e = PieceNormal orelse #ptype e = PieceUserDefined) then
              triePairs := ((p, i) :: !triePairs)
            else ();
            if not (!hasFinite) orelse sc < !minScore then
              (minScore := sc; hasFinite := true)
            else ()
          end) pieces
      val scores = Vector.map #score pieces
      val trie = NlpTrie.DaTrie.build (List.rev (!triePairs))
      val byteIds =
        if #byteFallback trainer then
          SOME (Vector.tabulate (256, fn b => StringTable.find (pieceToIdTbl, TokenizerUtil.hexByteTok b)))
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
      val pwLim = toProtoLimits limits
      val piecesDyn = DynArray.new (64, {piece = "", score = 0.0, ptype = PieceNormal})
      val trainerRef = ref NONE
      val normRef = ref NONE
      val denormRef = ref NONE
      fun scan c =
        case ProtoWire.readTag pwLim c of
          NONE => ()
        | SOME (fieldNum, wireType, valC) =>
            (case (IntInf.toInt fieldNum handle Overflow => ~1, wireType) of
               (1, ProtoWire.Bytes) =>
                 let
                   val (sl, nxt) = ProtoWire.readBytesSlice pwLim valC
                   val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, DynArray.length piecesDyn + 1)
                   val entry = parsePieceEntry pwLim sl
                 in
                   DynArray.push (piecesDyn, entry);
                   scan nxt
                 end
             | (2, ProtoWire.Bytes) =>
                 let
                   val (sl, nxt) = ProtoWire.readBytesSlice pwLim valC
                 in
                   trainerRef := SOME (parseTrainerSpec (limits, pwLim) sl);
                   scan nxt
                 end
             | (3, ProtoWire.Bytes) =>
                 let
                   val (sl, nxt) = ProtoWire.readBytesSlice pwLim valC
                 in
                   normRef := SOME (parseNormalizerSpec pwLim sl);
                   scan nxt
                 end
             | (5, ProtoWire.Bytes) =>
                 let
                   val (sl, nxt) = ProtoWire.readBytesSlice pwLim valC
                 in
                   denormRef := SOME (parseNormalizerSpec pwLim sl);
                   scan nxt
                 end
             | _ =>
                 scan (ProtoWire.skipField (pwLim, 0, wireType, valC)))
      val () = wrapProto (fn () => scan (ProtoWire.fromVector pwLim bytes))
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

  fun applyCharmap (maxOut : int, cm : compiled_charmap, s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (if n < 16 then 16 else Int.min (n, maxOut))
      fun go (i, outLen) =
        if i >= n then CharBuf.toString buf
        else
          case TokenizerUtil.precompiledPrefixSearch (cm, s, i) of
            SOME (endByte, rep) =>
              let
                val nextLen = outLen + String.size rep
                val () = NlpLimits.checkCap ("decompressedBytes", maxOut, nextLen)
              in
                CharBuf.pushString (buf, rep);
                go (endByte, nextLen)
              end
          | NONE =>
              let
                val (_, w) = Utf8.next (s, i)
                val nextLen = outLen + w
                val () = NlpLimits.checkCap ("decompressedBytes", maxOut, nextLen)
              in
                CharBuf.pushString (buf, String.substring (s, i, w));
                go (i + w, nextLen)
              end
    in
      if n = 0 then s else go (0, 0)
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
          SOME cm => applyCharmap (#maxDecompressedBytes (#limits sp), cm, s)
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
    let
      fun pushUnk () =
        let val uid = #unkId (#trainer sp)
        in
          if uid >= 0 then
            case acc of
              prev :: _ => if prev = uid then acc else uid :: acc
            | [] => [uid]
          else
            NlpError.fail (NlpError.Vocab, "SentencePiece unknown scalar without unk_id")
        end
    in
      case #byteIds sp of
        SOME bVec =>
          let
            fun tryBytes (i, a) =
              if i >= eb then SOME a
              else
                let val b = Char.ord (String.sub (w, i))
                in
                  case Vector.sub (bVec, b) of
                    SOME bid => tryBytes (i + 1, bid :: a)
                  | NONE => NONE
                end
          in
            case tryBytes (sb, acc) of
              SOME a' => a'
            | NONE => pushUnk ()
          end
      | NONE => pushUnk ()
    end

  fun viterbiIds (sp : t, w : string) : int list =
    let
      val scores = #scores sp
      val pieces = #pieces sp
      val segs =
        TokenizerUtil.unigramViterbi {
          trie = #trie sp,
          edgeScore = fn tid =>
            let val entry = Vector.sub (pieces, tid)
            in
              SOME (case #ptype entry of
                      PieceUserDefined => 0.0
                    | _ => Vector.sub (scores, tid))
            end,
          unkScore = #unkScore sp,
          text = w,
          errMsg = "SentencePiece Viterbi failed to reach end of input"
        }
      fun expand ([], acc) = List.rev acc
        | expand ((tid, sb, eb) :: rest, acc) =
            if tid = ~2 then expand (rest, emitFallback (sp, w, sb, eb, acc))
            else expand (rest, tid :: acc)
    in
      expand (segs, [])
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
          val overflowed = ref false

          fun addEdge (pos, dst, tid, rawSc) =
            let
              val aPos = Array.sub (alphaFwd, pos)
              val logW = if Real.== (alpha, 0.0) then 0.0 else alpha * rawSc
              val cand = aPos + logW
            in
              if Real.isFinite logW andalso Real.isFinite cand then
                (Array.update (alphaFwd, dst, logSumExp (Array.sub (alphaFwd, dst), cand));
                 Array.update (incoming, dst, (pos, tid, logW) :: Array.sub (incoming, dst)))
              else
                overflowed := true
            end

          fun forward pos =
            if pos >= n orelse !overflowed then ()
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
                        if bLen > 0 andalso not (!overflowed) then
                          let
                            val entry = Vector.sub (pieces, tid)
                            val rawSc =
                              case #ptype entry of
                                PieceUserDefined => 0.0
                              | _ => Vector.sub (scores, tid)
                          in
                            if bLen = charW then matchedSingle := true else ();
                            addEdge (pos, pos + bLen, tid, rawSc)
                          end
                        else ()) matches
                    val () =
                      if not (!matchedSingle) andalso not (!overflowed) then
                        addEdge (pos, pos + charW, ~2, unkScore)
                      else ()
                  in
                    forward (pos + charW)
                  end
                else
                  forward (pos + charW)
              end
          val () = forward 0
        in
          if !overflowed orelse not (Real.isFinite (Array.sub (alphaFwd, n))) then
            viterbiIds (sp, w)
          else
            let
              val rng = ref (Random.fromSeed seed)
              fun bestEdge ((p0, t0, lw0) :: rest) =
                    let
                      fun go ([], bp, bt, _) = (bp, bt)
                        | go ((p, t, lw) :: tl, bp, bt, bestSc) =
                            let val sc = Array.sub (alphaFwd, p) + lw
                            in if sc > bestSc then go (tl, p, t, sc) else go (tl, bp, bt, bestSc) end
                    in
                      go (rest, p0, t0, Array.sub (alphaFwd, p0) + lw0)
                    end
                | bestEdge [] = (0, ~1)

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
                          val (chosenPrev, chosenTid) =
                            if not (Real.isFinite sumW) orelse sumW <= 0.0 then
                              bestEdge edges
                            else
                              let
                                val (u, rng') = Random.real (!rng)
                                val () = rng := rng'
                                val target = u * sumW
                                fun pick (rem, lst) =
                                  case lst of
                                    [] => bestEdge edges
                                  | [(p, t, _)] => (p, t)
                                  | (p, t, w0) :: tl =>
                                      if rem <= w0 then (p, t)
                                      else pick (rem - w0, tl)
                              in
                                pick (target, weights)
                              end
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
          val maxPops = 200000
          val h0 = Array.sub (hArr, 0)
          val () =
            if Real.isFinite h0 then
              PriorityQueue.push (pq, {f = h0, g = 0.0, pos = 0, revSegs = []})
            else ()

          fun search (results : ((int * int * int) list * real) list, count : int, pops : int) =
            if count >= maxNbest orelse pops >= maxPops then List.rev results
            else
              case PriorityQueue.pop pq of
                NONE => List.rev results
              | SOME node =>
                  let
                    val p = #pos node
                    val v = Array.sub (visits, p)
                  in
                    if v >= maxNbest then
                      search (results, count, pops + 1)
                    else
                      (Array.update (visits, p, v + 1);
                       if p = n then
                         search ((List.rev (#revSegs node), #g node) :: results, count + 1, pops + 1)
                       else
                         let
                           val es = Array.sub (outgoing, p)
                           val () =
                             List.app (fn (dst, tid, sc) =>
                               if Array.sub (visits, dst) < maxNbest then
                                 let
                                   val g' = #g node + sc
                                   val h' = Array.sub (hArr, dst)
                                   val f' = g' + h'
                                 in
                                   if Real.isFinite h' andalso Real.isFinite f' then
                                     PriorityQueue.push (pq, {
                                       f = f',
                                       g = g',
                                       pos = dst,
                                       revSegs = (tid, p, dst) :: #revSegs node
                                     })
                                   else ()
                                 end
                               else ()) es
                         in
                           search (results, count, pops + 1)
                         end)
                  end

          val nbest = search ([], 0, 0)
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
          | (bestSegs, maxSc) :: _ =>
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
                val chosen =
                  if not (Real.isFinite sumW) orelse sumW <= 0.0 then bestSegs
                  else
                    let
                      val (u, _) = Random.real (Random.fromSeed seed)
                      val target = u * sumW
                      fun pick (_, []) = bestSegs
                        | pick (_, [(sg, _)]) = sg
                        | pick (rem, (sg, w0) :: tl) =
                            if rem <= w0 then sg else pick (rem - w0, tl)
                    in
                      pick (target, weights)
                    end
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
                  SOME id => collectInit (i + cw, {sym = id, startByte = i, endByte = i + cw} :: acc)
                | NONE =>
                    let val fbIds = List.rev (emitFallback (sp, w, i, i + cw, []))
                    in
                      collectInit (
                        i + cw,
                        List.revAppend (List.map (fn fid => {sym = fid, startByte = i, endByte = i + cw}) fbIds, acc)
                      )
                    end
              end
          val initSyms = collectInit (0, [])
          val merged =
            TokenizerUtil.bpeMerge {
              init = initSyms,
              pairScore = fn {leftSym, rightSym, ...} =>
                (case PairTable.find (merges, (leftSym, rightSym)) of
                   SOME (mergedId, _) => SOME (Vector.sub (scores, mergedId), mergedId)
                 | NONE => NONE),
              cmpScore = fn (a, b) => Real.compare (b, a),
              dropout = NONE
            }
        in
          List.map #sym merged
        end
    end

  fun wordIds (sp : t, w : string) : int list =
    let
      val n = String.size w
      val tbl = #pieceToIdTbl sp
      val mLen = String.size metaspaceStr
      val ws =
        if #escapeWhitespaces (#normalizer sp) then
          let
            fun splitMeta (i, curStart, acc) =
              if i >= n then
                let val acc' = if n > curStart then String.substring (w, curStart, n - curStart) :: acc else acc
                in List.rev acc' end
              else if i + mLen <= n andalso String.substring (w, i, mLen) = metaspaceStr then
                let val acc' = if i > curStart then String.substring (w, curStart, i - curStart) :: acc else acc
                in splitMeta (i + mLen, i, acc') end
              else
                let val (_, cw) = Utf8.next (w, i)
                in splitMeta (i + cw, curStart, acc) end
          in
            splitMeta (0, 0, [])
          end
        else
          let
            fun splitSpace (i, startOpt, acc) =
              if i >= n then
                case startOpt of
                  NONE => List.rev acc
                | SOME st => List.rev (String.substring (w, st, n - st) :: acc)
              else
                let
                  val (cp, cw) = Utf8.next (w, i)
                in
                  if cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse CodePoint.isWhiteSpace cp then
                    case startOpt of
                      NONE => splitSpace (i + cw, NONE, acc)
                    | SOME st => splitSpace (i + cw, NONE, String.substring (w, st, i - st) :: acc)
                  else
                    case startOpt of
                      NONE => splitSpace (i + cw, SOME i, acc)
                    | SOME st => splitSpace (i + cw, SOME st, acc)
                end
          in
            splitSpace (0, NONE, [])
          end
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
        if not (Real.isFinite alpha) orelse alpha < 0.0 then
          NlpError.fail (NlpError.Format, "encodeSample alpha must be finite and non-negative")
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
      val maxOut = #maxDecompressedBytes (#limits sp)
      val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits sp), nIds)
      val buf = CharBuf.new (if nIds < 16 then 16 else Int.min (maxOut, nIds * 4))
      val outBytes = ref 0
      fun pushChecked s =
        let
          val next = !outBytes + String.size s
          val () = NlpLimits.checkCap ("decompressedBytes", maxOut, next)
        in
          outBytes := next;
          CharBuf.pushString (buf, s)
        end
      val byteAcc = ref ([] : Word8.word list)
      fun flushBytes () =
        case !byteAcc of
          [] => ()
        | bs =>
            let
              val v = Word8Vector.fromList (List.rev bs)
              val s = Encoding.decodeBytesWith (Encoding.Utf8, Encoding.Replace, v)
            in
              pushChecked s;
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
              | PieceUnknown => (flushBytes (); pushChecked unkSurface)
              | PieceByte =>
                  (case TokenizerUtil.parseByteFallbackToken (#piece e) of
                     SOME b => byteAcc := (b :: !byteAcc)
                   | NONE => (flushBytes (); pushChecked (#piece e)))
              | _ =>
                  (flushBytes ();
                   pushChecked (#piece e))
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
              val scoresVec = #scores sp
              val sortedNormals =
                ListSort.sort (fn ((id1, sc1), (id2, sc2)) =>
                  case Real.compare (sc2, sc1) of
                    EQUAL => Int.compare (id1, id2)
                  | ord => ord)
                  (Vector.foldri (fn (id, e, acc) =>
                    if #ptype e = PieceNormal andalso String.size (#piece e) > 1 then
                      (id, Vector.sub (scoresVec, id)) :: acc
                    else acc) [] pieces)
              val maxMerges = #maxMerges (#limits sp)
              val mergesRev = ref ([] : (string * string) list)
              val mergeCount = ref 0
              val () =
                List.app (fn (id, _) =>
                  let
                    val s = #piece (Vector.sub (pieces, id))
                    val len = String.size s
                    fun collectSplits pos =
                      if pos >= len orelse !mergeCount >= maxMerges then ()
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
                              then
                                (mergesRev := ((l, r) :: !mergesRev);
                                 mergeCount := !mergeCount + 1)
                              else ();
                              collectSplits (pos + cw)
                            end
                          else ()
                        end
                  in
                    collectSplits 0
                  end) sortedNormals
              val merges = List.rev (!mergesRev)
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
          decParts := (
            if #treatWhitespaceAsSuffix ts then
              Tokenizer.DecStrip {content = " ", startCount = 0, stopCount = 1} :: !decParts
            else
              Tokenizer.DecStrip {content = " ", startCount = 1, stopCount = 0} :: !decParts
          )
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
      val metaEntryOpt = List.find (fn (s, _) => s = metaspaceStr) sortedChars
      fun selectReqChars ([], _, _, seenMeta, acc) =
            (case (seenMeta, metaEntryOpt) of
               (false, SOME me) =>
                 if List.length acc < maxCharSlots then List.rev (me :: acc)
                 else List.rev acc
             | _ => List.rev acc)
        | selectReqChars ((ch, f) :: rest, covered, count, seenMeta, acc) =
            if count >= maxCharSlots then List.rev acc
            else if count > 0 andalso covered >= reqCharTarget then
              (case (seenMeta, metaEntryOpt) of
                 (false, SOME me) => List.rev (me :: acc)
               | _ => List.rev acc)
            else
              selectReqChars (rest, covered + f, count + 1, seenMeta orelse ch = metaspaceStr, (ch, f) :: acc)

      val reqChars = selectReqChars (sortedChars, 0, 0, false, [])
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
                val segs =
                  TokenizerUtil.unigramViterbi {
                    trie = trie,
                    edgeScore = fn tid => SOME (Vector.sub (scVec, tid)),
                    unkScore = unkSc,
                    text = w,
                    errMsg = "SentencePiece training Viterbi failed"
                  }
              in
                List.app (fn (tid, _, _) =>
                  if tid >= 0 then
                    Array.update (freqArr, tid, Array.sub (freqArr, tid) + freq)
                  else ()) segs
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
                           in if Real.isFinite alt then Real.fromInt f * (sc - alt) else 0.0 end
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
