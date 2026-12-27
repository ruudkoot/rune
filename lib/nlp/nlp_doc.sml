(* Immutable document container for text, tokens, sentences, entities, and metadata
   (docs/plans/lib/nlp.md, M3).

   Implements: NLP_DOC *)
structure NlpDoc :> NLP_DOC =
struct
  type token = {
    id : int,
    form : string,
    span : NlpSpan.byte_span,
    lemma : string option,
    upos : string option,
    xpos : string option,
    feats : (string * string) list,
    head : int option,
    deprel : string option,
    spaceAfter : bool
  }

  type entity = {
    label : string,
    startToken : int,
    endToken : int,
    span : NlpSpan.byte_span,
    score : real
  }

  type sentence = {
    startToken : int,
    endToken : int,
    span : NlpSpan.byte_span
  }

  type t = {
    raw : string,
    toks : token vector,
    sents : sentence vector,
    ents : entity vector,
    lang : string option,
    meta : string StringMap.map
  }

  fun checkByteSpan (textLen : int, what : string, sp : NlpSpan.byte_span) : unit =
    if #startByte sp < 0 orelse #endByte sp < #startByte sp orelse #endByte sp > textLen then
      NlpError.fail (
        NlpError.Format,
        what ^ " span [" ^ Int.toString (#startByte sp) ^ ", "
        ^ Int.toString (#endByte sp) ^ ") exceeds text length " ^ Int.toString textLen
      )
    else ()

  fun checkTokenRange (tokLen : int, what : string, lo : int, hi : int) : unit =
    if lo < 0 orelse hi < lo orelse hi > tokLen then
      NlpError.fail (
        NlpError.Format,
        what ^ " token range [" ^ Int.toString lo ^ ", " ^ Int.toString hi
        ^ ") exceeds token count " ^ Int.toString tokLen
      )
    else ()

  fun empty (s : string) : t = {
    raw = s,
    toks = Vector.fromList [],
    sents = Vector.fromList [],
    ents = Vector.fromList [],
    lang = NONE,
    meta = StringMap.empty
  }

  fun fromTokens {text : string, tokens : token vector, sentences : sentence vector} : t =
    let
      val textLen = String.size text
      val tokLen = Vector.length tokens
    in
      Vector.app (fn tok => checkByteSpan (textLen, "token", #span tok)) tokens;
      Vector.app
        (fn s =>
          (checkTokenRange (tokLen, "sentence", #startToken s, #endToken s);
           checkByteSpan (textLen, "sentence", #span s)))
        sentences;
      {
        raw = text,
        toks = tokens,
        sents = sentences,
        ents = Vector.fromList [],
        lang = NONE,
        meta = StringMap.empty
      }
    end

  fun text (d : t) : string = #raw d
  fun tokens (d : t) : token vector = #toks d
  fun sentences (d : t) : sentence vector = #sents d
  fun entities (d : t) : entity vector = #ents d
  fun language (d : t) : string option = #lang d
  fun props (d : t) : (string * string) list = StringMap.toList (#meta d)
  fun prop (d : t, k : string) : string option = StringMap.find (#meta d, k)

  fun withTokens (toks : token vector) (d : t) : t =
    let
      val textLen = String.size (#raw d)
      val tokLen = Vector.length toks
    in
      Vector.app (fn tok => checkByteSpan (textLen, "token", #span tok)) toks;
      Vector.app
        (fn s => checkTokenRange (tokLen, "sentence", #startToken s, #endToken s))
        (#sents d);
      Vector.app
        (fn e => checkTokenRange (tokLen, "entity", #startToken e, #endToken e))
        (#ents d);
      {
        raw = #raw d,
        toks = toks,
        sents = #sents d,
        ents = #ents d,
        lang = #lang d,
        meta = #meta d
      }
    end

  fun withSentences (sents : sentence vector) (d : t) : t =
    let
      val textLen = String.size (#raw d)
      val tokLen = Vector.length (#toks d)
    in
      Vector.app
        (fn s =>
          (checkTokenRange (tokLen, "sentence", #startToken s, #endToken s);
           checkByteSpan (textLen, "sentence", #span s)))
        sents;
      {
        raw = #raw d,
        toks = #toks d,
        sents = sents,
        ents = #ents d,
        lang = #lang d,
        meta = #meta d
      }
    end

  fun withEntities (ents : entity vector) (d : t) : t =
    let
      val textLen = String.size (#raw d)
      val tokLen = Vector.length (#toks d)
    in
      Vector.app
        (fn e =>
          (checkTokenRange (tokLen, "entity", #startToken e, #endToken e);
           checkByteSpan (textLen, "entity", #span e)))
        ents;
      {
        raw = #raw d,
        toks = #toks d,
        sents = #sents d,
        ents = ents,
        lang = #lang d,
        meta = #meta d
      }
    end

  fun withLanguage (lang : string) (d : t) : t = {
    raw = #raw d,
    toks = #toks d,
    sents = #sents d,
    ents = #ents d,
    lang = SOME lang,
    meta = #meta d
  }

  fun withProp (k : string, v : string) (d : t) : t = {
    raw = #raw d,
    toks = #toks d,
    sents = #sents d,
    ents = #ents d,
    lang = #lang d,
    meta = StringMap.insert (#meta d, k, v)
  }

  fun sentenceTokens (d : t, sentIdx : int) : token vector =
    let
      val sents = #sents d
      val toks = #toks d
    in
      if sentIdx < 0 orelse sentIdx >= Vector.length sents then raise Subscript
      else
        let
          val s = Vector.sub (sents, sentIdx)
          val lo = #startToken s
          val hi = #endToken s
          val n = Vector.length toks
        in
          if lo < 0 orelse hi < lo orelse hi > n then raise Subscript
          else Vector.tabulate (hi - lo, fn i => Vector.sub (toks, lo + i))
        end
    end
end
