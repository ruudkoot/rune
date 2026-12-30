(* Incremental UTF-8-safe streaming token decoder for `lib/nlp/tokenizers`
   (docs/plans/lib/lib-refactor4.md, D8 & M8).

   Implements: TOKENIZER_STREAM *)
structure TokenizerStream :> TOKENIZER_STREAM =
struct
  datatype utf8_status = Utf8Complete | Utf8Incomplete | Utf8Invalid

  type stream = {
    tok : Tokenizer.t,
    skipSpecialTokens : bool,
    utf8Dec : Encoding.decoder,
    pendingBf : (int * Word8.word) list,
    prevIds : int list,
    prevStr : string,
    safeAnchorIds : int list,
    safeAnchorStr : string
  }

  fun freshUtf8 () : Encoding.decoder =
    Encoding.decoderWith (Encoding.Utf8, Encoding.Replace)

  fun newStream {skipSpecialTokens : bool} (tok : Tokenizer.t) : stream =
    {
      tok = tok,
      skipSpecialTokens = skipSpecialTokens,
      utf8Dec = freshUtf8 (),
      pendingBf = [],
      prevIds = [],
      prevStr = "",
      safeAnchorIds = [],
      safeAnchorStr = ""
    }

  fun classifyUtf8Bytes (bs : Word8.word list) : utf8_status =
    let
      fun isCont b = b >= 0wx80 andalso b <= 0wxBF
    in
      case bs of
        [] => Utf8Invalid
      | [b0] =>
          if b0 < 0wx80 then Utf8Complete
          else if b0 >= 0wxC2 andalso b0 <= 0wxF4 then Utf8Incomplete
          else Utf8Invalid
      | [b0, b1] =>
          if b0 >= 0wxC2 andalso b0 <= 0wxDF then
            if isCont b1 then Utf8Complete else Utf8Invalid
          else if b0 = 0wxE0 then
            if b1 >= 0wxA0 andalso b1 <= 0wxBF then Utf8Incomplete else Utf8Invalid
          else if b0 = 0wxED then
            if b1 >= 0wx80 andalso b1 <= 0wx9F then Utf8Incomplete else Utf8Invalid
          else if (b0 >= 0wxE1 andalso b0 <= 0wxEC) orelse (b0 >= 0wxEE andalso b0 <= 0wxEF) then
            if isCont b1 then Utf8Incomplete else Utf8Invalid
          else if b0 = 0wxF0 then
            if b1 >= 0wx90 andalso b1 <= 0wxBF then Utf8Incomplete else Utf8Invalid
          else if b0 >= 0wxF1 andalso b0 <= 0wxF3 then
            if isCont b1 then Utf8Incomplete else Utf8Invalid
          else if b0 = 0wxF4 then
            if b1 >= 0wx80 andalso b1 <= 0wx8F then Utf8Incomplete else Utf8Invalid
          else Utf8Invalid
      | [b0, b1, b2] =>
          if b0 = 0wxE0 then
            if b1 >= 0wxA0 andalso b1 <= 0wxBF andalso isCont b2 then Utf8Complete else Utf8Invalid
          else if b0 = 0wxED then
            if b1 >= 0wx80 andalso b1 <= 0wx9F andalso isCont b2 then Utf8Complete else Utf8Invalid
          else if (b0 >= 0wxE1 andalso b0 <= 0wxEC) orelse (b0 >= 0wxEE andalso b0 <= 0wxEF) then
            if isCont b1 andalso isCont b2 then Utf8Complete else Utf8Invalid
          else if b0 = 0wxF0 then
            if b1 >= 0wx90 andalso b1 <= 0wxBF andalso isCont b2 then Utf8Incomplete else Utf8Invalid
          else if b0 >= 0wxF1 andalso b0 <= 0wxF3 then
            if isCont b1 andalso isCont b2 then Utf8Incomplete else Utf8Invalid
          else if b0 = 0wxF4 then
            if b1 >= 0wx80 andalso b1 <= 0wx8F andalso isCont b2 then Utf8Incomplete else Utf8Invalid
          else Utf8Invalid
      | [b0, b1, b2, b3] =>
          if b0 = 0wxF0 then
            if b1 >= 0wx90 andalso b1 <= 0wxBF andalso isCont b2 andalso isCont b3 then Utf8Complete else Utf8Invalid
          else if b0 >= 0wxF1 andalso b0 <= 0wxF3 then
            if isCont b1 andalso isCont b2 andalso isCont b3 then Utf8Complete else Utf8Invalid
          else if b0 = 0wxF4 then
            if b1 >= 0wx80 andalso b1 <= 0wx8F andalso isCont b2 andalso isCont b3 then Utf8Complete else Utf8Invalid
          else Utf8Invalid
      | _ => Utf8Invalid
    end

  fun decodeStepRaw (tok : Tokenizer.t, skip : bool, prevIds : int list, prevStr : string, ids : int list) : string =
    let
      val opts = {skipSpecialTokens = skip}
    in
      case prevIds of
        [] => Tokenizer.decode (tok, opts) ids
      | _ =>
          let
            val full = Tokenizer.decode (tok, opts) (prevIds @ ids)
          in
            if String.isPrefix prevStr full then
              String.extract (full, String.size prevStr, NONE)
            else
              Tokenizer.decode (tok, opts) ids
          end
    end

  fun flushBfList (st : stream, bfItems : (int * Word8.word) list, isComplete : bool) : string * stream =
    case bfItems of
      [] => ("", st)
    | _ =>
        let
          val ids = List.map #1 bfItems
          val tok = #tok st
          val skip = #skipSpecialTokens st
          val raw = decodeStepRaw (tok, skip, #prevIds st, #prevStr st, ids)
          val (chunk, utf8Dec') =
            Encoding.decodeChunk (#utf8Dec st, Word8VectorSlice.full (Byte.stringToBytes raw))
          val idsStr = Tokenizer.decode (tok, {skipSpecialTokens = skip}) ids
          val (saIds, saStr) =
            if isComplete then (ids, idsStr)
            else (#safeAnchorIds st, #safeAnchorStr st)
          val st' : stream = {
            tok = tok,
            skipSpecialTokens = skip,
            utf8Dec = utf8Dec',
            pendingBf = [],
            prevIds = ids,
            prevStr = idsStr,
            safeAnchorIds = saIds,
            safeAnchorStr = saStr
          }
        in
          (chunk, st')
        end

  fun flushPendingBf (st : stream) : string * stream =
    flushBfList (st, #pendingBf st, false)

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
                val curPending = #pendingBf st
                val cand = curPending @ [(tokenId, b)]
              in
                case classifyUtf8Bytes (List.map #2 cand) of
                  Utf8Incomplete =>
                    ("", {
                      tok = tok,
                      skipSpecialTokens = skip,
                      utf8Dec = #utf8Dec st,
                      pendingBf = cand,
                      prevIds = #prevIds st,
                      prevStr = #prevStr st,
                      safeAnchorIds = #safeAnchorIds st,
                      safeAnchorStr = #safeAnchorStr st
                    })
                | Utf8Complete =>
                    flushBfList (st, cand, true)
                | Utf8Invalid =>
                    let
                      val (preChunk, stAfterPre) = flushPendingBf st
                    in
                      case classifyUtf8Bytes [b] of
                        Utf8Incomplete =>
                          (preChunk, {
                            tok = tok,
                            skipSpecialTokens = skip,
                            utf8Dec = #utf8Dec stAfterPre,
                            pendingBf = [(tokenId, b)],
                            prevIds = #prevIds stAfterPre,
                            prevStr = #prevStr stAfterPre,
                            safeAnchorIds = #safeAnchorIds stAfterPre,
                            safeAnchorStr = #safeAnchorStr stAfterPre
                          })
                      | Utf8Complete =>
                          let val (c2, st2) = flushBfList (stAfterPre, [(tokenId, b)], true)
                          in (preChunk ^ c2, st2) end
                      | Utf8Invalid =>
                          let val (c2, st2) = flushBfList (stAfterPre, [(tokenId, b)], false)
                          in (preChunk ^ c2, st2) end
                    end
              end
          | NONE =>
              let
                val (bfChunk, stAfterBf) = flushPendingBf st
                val (preFlush, utf8Cleared) =
                  if isSpecialKept then
                    (Encoding.finishDecode (#utf8Dec stAfterBf), freshUtf8 ())
                  else
                    ("", #utf8Dec stAfterBf)
                val raw = decodeStepRaw (tok, skip, #prevIds stAfterBf, #prevStr stAfterBf, [tokenId])
                val (chunk, utf8Dec') =
                  if isSpecialKept then (raw, utf8Cleared)
                  else Encoding.decodeChunk (utf8Cleared, Word8VectorSlice.full (Byte.stringToBytes raw))
                val st' : stream = {
                  tok = tok,
                  skipSpecialTokens = skip,
                  utf8Dec = utf8Dec',
                  pendingBf = [],
                  prevIds = [tokenId],
                  prevStr = singleNoSkip,
                  safeAnchorIds = [tokenId],
                  safeAnchorStr = singleNoSkip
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
      val hadTruncatedBf = not (List.null (#pendingBf st))
      val (bfChunk, stAfterBf) = flushPendingBf st
      val tail = Encoding.finishDecode (#utf8Dec stAfterBf)
      val (nextPrevIds, nextPrevStr) =
        if hadTruncatedBf then (#safeAnchorIds stAfterBf, #safeAnchorStr stAfterBf)
        else (#prevIds stAfterBf, #prevStr stAfterBf)
      val st' : stream = {
        tok = #tok stAfterBf,
        skipSpecialTokens = #skipSpecialTokens stAfterBf,
        utf8Dec = freshUtf8 (),
        pendingBf = [],
        prevIds = nextPrevIds,
        prevStr = nextPrevStr,
        safeAnchorIds = #safeAnchorIds stAfterBf,
        safeAnchorStr = #safeAnchorStr stAfterBf
      }
    in
      (bfChunk ^ tail, st')
    end
end
