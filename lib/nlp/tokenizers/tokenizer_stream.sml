(* Incremental UTF-8-safe streaming token decoder for `lib/nlp/tokenizers`
   (docs/plans/lib/lib-refactor4.md, D8 & M8).

   Implements: TOKENIZER_STREAM *)
structure TokenizerStream :> TOKENIZER_STREAM =
struct
  type stream = {
    tok : Tokenizer.t,
    skipSpecialTokens : bool,
    utf8Dec : Encoding.decoder,
    bfProbeDec : Encoding.decoder,
    pendingBfIdsRev : int list,
    anchorId : int option,
    anchorStr : string,
    prevId : int option,
    prevStr : string
  }

  fun freshUtf8 () : Encoding.decoder =
    Encoding.decoderWith (Encoding.Utf8, Encoding.Replace)

  fun newStream {skipSpecialTokens : bool} (tok : Tokenizer.t) : stream =
    {
      tok = tok,
      skipSpecialTokens = skipSpecialTokens,
      utf8Dec = freshUtf8 (),
      bfProbeDec = freshUtf8 (),
      pendingBfIdsRev = [],
      anchorId = NONE,
      anchorStr = "",
      prevId = NONE,
      prevStr = ""
    }

  fun decodeStepRaw (tok : Tokenizer.t, skip : bool, anchorId : int option, anchorStr : string,
                     prevId : int option, prevStr : string, ids : int list) : string =
    let
      val opts = {skipSpecialTokens = skip}
    in
      case prevId of
        SOME pid =>
          if prevStr <> "" then
            let
              val full = Tokenizer.decode (tok, opts) (pid :: ids)
            in
              if String.isPrefix prevStr full then
                String.extract (full, String.size prevStr, NONE)
              else
                Tokenizer.decode (tok, opts) ids
            end
          else
            (case anchorId of
               SOME aid =>
                 if anchorStr <> "" then
                   let
                     val full = Tokenizer.decode (tok, opts) (aid :: ids)
                   in
                     if String.isPrefix anchorStr full then
                       String.extract (full, String.size anchorStr, NONE)
                     else
                       Tokenizer.decode (tok, opts) ids
                   end
                 else
                   Tokenizer.decode (tok, opts) ids
             | NONE => Tokenizer.decode (tok, opts) ids)
      | NONE => Tokenizer.decode (tok, opts) ids
    end

  fun flushPendingBf (st : stream) : string * stream =
    case #pendingBfIdsRev st of
      [] => ("", st)
    | revIds =>
        let
          val ids = List.rev revIds
          val tok = #tok st
          val raw = decodeStepRaw (tok, #skipSpecialTokens st, #anchorId st, #anchorStr st,
                                   #prevId st, #prevStr st, ids)
          val (chunk, utf8Dec') =
            Encoding.decodeChunk (#utf8Dec st, Word8VectorSlice.full (Byte.stringToBytes raw))
          val lastId = List.hd revIds
          val lastStr = Tokenizer.decode (tok, {skipSpecialTokens = #skipSpecialTokens st}) [lastId]
          val (anchorId', anchorStr') =
            case #anchorId st of
              SOME _ => (#anchorId st, #anchorStr st)
            | NONE => if raw <> "" then (SOME lastId, lastStr) else (NONE, "")
          val st' : stream = {
            tok = tok,
            skipSpecialTokens = #skipSpecialTokens st,
            utf8Dec = utf8Dec',
            bfProbeDec = freshUtf8 (),
            pendingBfIdsRev = [],
            anchorId = anchorId',
            anchorStr = anchorStr',
            prevId = SOME lastId,
            prevStr = lastStr
          }
        in
          (chunk, st')
        end

  fun feedToken (st : stream, tokenId : int) : string * stream =
    let
      val tok = #tok st
      val tokStr =
        case Tokenizer.idToToken (tok, tokenId) of
          SOME s => s
        | NONE => NlpError.fail (NlpError.Vocab, "unknown token id " ^ Int.toString tokenId)
      val skip = #skipSpecialTokens st
      val singleNoSkip = Tokenizer.decode (tok, {skipSpecialTokens = false}) [tokenId]
      val singleSkip =
        if skip then Tokenizer.decode (tok, {skipSpecialTokens = true}) [tokenId]
        else singleNoSkip
      val isSpecialSkipped = skip andalso singleSkip = "" andalso singleNoSkip <> ""
    in
      if isSpecialSkipped then
        ("", st)
      else
        let
          val isSpecialKept =
            (not skip) andalso singleNoSkip <> ""
            andalso Tokenizer.decode (tok, {skipSpecialTokens = true}) [tokenId] = ""
          val isByteFallbackTok =
            case TokenizerUtil.parseByteFallbackToken tokStr of
              SOME b =>
                if singleNoSkip = "\239\191\189" then SOME b else NONE
            | NONE => NONE
        in
          case isByteFallbackTok of
            SOME b =>
              let
                val (probeOut, probeDec') =
                  Encoding.decodeChunk (#bfProbeDec st, Word8VectorSlice.full (Word8Vector.fromList [b]))
                val stWithByte : stream = {
                  tok = tok,
                  skipSpecialTokens = skip,
                  utf8Dec = #utf8Dec st,
                  bfProbeDec = probeDec',
                  pendingBfIdsRev = tokenId :: #pendingBfIdsRev st,
                  anchorId = #anchorId st,
                  anchorStr = #anchorStr st,
                  prevId = #prevId st,
                  prevStr = #prevStr st
                }
              in
                if probeOut <> "" then
                  flushPendingBf stWithByte
                else
                  ("", stWithByte)
              end
          | NONE =>
              let
                val (bfChunk, stAfterBf) = flushPendingBf st
                val (preFlush, utf8Cleared) =
                  if isSpecialKept then
                    (Encoding.finishDecode (#utf8Dec stAfterBf), freshUtf8 ())
                  else
                    ("", #utf8Dec stAfterBf)
                val raw = decodeStepRaw (tok, skip, #anchorId stAfterBf, #anchorStr stAfterBf,
                                         #prevId stAfterBf, #prevStr stAfterBf, [tokenId])
                val (chunk, utf8Dec') =
                  if isSpecialKept then (raw, utf8Cleared)
                  else Encoding.decodeChunk (utf8Cleared, Word8VectorSlice.full (Byte.stringToBytes raw))
                val (anchorId', anchorStr') =
                  case #anchorId stAfterBf of
                    SOME _ => (#anchorId stAfterBf, #anchorStr stAfterBf)
                  | NONE => if singleNoSkip <> "" then (SOME tokenId, singleNoSkip) else (NONE, "")
                val st' : stream = {
                  tok = tok,
                  skipSpecialTokens = skip,
                  utf8Dec = utf8Dec',
                  bfProbeDec = freshUtf8 (),
                  pendingBfIdsRev = [],
                  anchorId = anchorId',
                  anchorStr = anchorStr',
                  prevId = SOME tokenId,
                  prevStr = singleNoSkip
                }
              in
                (bfChunk ^ preFlush ^ chunk, st')
              end
        end
    end

  fun feedTokens (st : stream, tokenIds : int list) : string * stream =
    let
      val cb = CharBuf.new (Int.max (16, List.length tokenIds * 4))
      fun loop ([], cur) = (CharBuf.toString cb, cur)
        | loop (tid :: rest, cur) =
            let
              val (piece, cur') = feedToken (cur, tid)
            in
              if piece <> "" then CharBuf.pushString (cb, piece) else ();
              loop (rest, cur')
            end
    in
      loop (tokenIds, st)
    end

  fun flushStream (st : stream) : string * stream =
    let
      val (bfChunk, stAfterBf) = flushPendingBf st
      val tail = Encoding.finishDecode (#utf8Dec stAfterBf)
      val st' : stream = {
        tok = #tok stAfterBf,
        skipSpecialTokens = #skipSpecialTokens stAfterBf,
        utf8Dec = freshUtf8 (),
        bfProbeDec = freshUtf8 (),
        pendingBfIdsRev = [],
        anchorId = #anchorId stAfterBf,
        anchorStr = #anchorStr stAfterBf,
        prevId = #prevId stAfterBf,
        prevStr = #prevStr stAfterBf
      }
    in
      (bfChunk ^ tail, st')
    end
end
