(* libraries: test/unit collections unicode binary regex json nlp nlp/tokenizers nlp/morph *)
(* M18a scale benchmark suite for lib/nlp:
   1. 10,000+ tokens BpeTokenizer, Tiktoken, and Tokenizer encode
   2. 50,000-char SA-IS SuffixArray + DaTrie (20,000 lookups) + AhoCorasick searchAll
   3. 10,000 Snowball Stemmer calls + 10,000 LangDetect.detect calls
   4. 10,000 CoNLL-U sentences O(1) stream parse (streamConlluLines)
   5. CKY / Earley constituency parsing + ArcStandard/ArcEager dependency parsing

   Default invocation (no --bench argument) runs fast (< 2s) smoke assertions
   under Test.describe "nlp/bench" + Main so `bin/rune-test` stays fast.
   Passing `--bench` runs full -O2 scale workloads suitable for `bin/runevm --count`. *)
structure NlpBench =
struct
  val check = Expect.that
  structure L = NlpLimits
  structure T = NlpTrie
  structure B = BpeTokenizer
  structure TK = Tiktoken
  structure HF = Tokenizer
  structure St = Stemmer
  structure LD = LangDetect
  structure C = NlpCorpus
  structure P = NlpParse
  structure D = NlpDoc

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun mbPerSec (bytes : int, ms : real) : real =
    if ms > 0.001 then (Real.fromInt bytes / 1048576.0) / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "NLP M18a Scale Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (22, "Scale") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (24, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (25, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (24, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Deterministic data & model builders ---- *)

  fun base64EncodeBytes (bs : Word8Vector.vector) : string =
    let
      val alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
      fun ch i = String.sub (alpha, i)
      val n = Word8Vector.length bs
      val buf = CharBuf.new (((n + 2) div 3) * 4)
      fun bAt i = Word8.toInt (Word8Vector.sub (bs, i))
      fun loop i =
        if i >= n then ()
        else
          let
            val b0 = bAt i
            val has1 = i + 1 < n
            val has2 = i + 2 < n
            val b1 = if has1 then bAt (i + 1) else 0
            val b2 = if has2 then bAt (i + 2) else 0
            val c0 = b0 div 4
            val c1 = ((b0 mod 4) * 16) + (b1 div 16)
            val c2 = ((b1 mod 16) * 4) + (b2 div 64)
            val c3 = b2 mod 64
          in
            CharBuf.pushChar (buf, ch c0);
            CharBuf.pushChar (buf, ch c1);
            CharBuf.pushChar (buf, if has1 then ch c2 else #"=");
            CharBuf.pushChar (buf, if has2 then ch c3 else #"=");
            loop (i + 3)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun buildByteLevelBpeModel () : B.bpe_model =
    let
      val base = Vector.foldr (fn ((_, tok), acc) => tok :: acc) [] (B.bytesToUnicode ())
      val merges = [
        ("t", "h"), ("th", "e"), ("i", "n"), ("in", "g"),
        ("a", "n"), ("an", "d"), ("r", "e"), ("e", "r"),
        ("o", "n"), ("t", "i"), ("ti", "on"), ("\196\160", "the"),
        ("\196\160", "and"), ("\196\160", "a"), ("\196\160", "in")
      ]
      val extra = [
        "th", "the", "in", "ing", "an", "and", "re", "er",
        "on", "ti", "tion", "\196\160the", "\196\160and", "\196\160a", "\196\160in"
      ]
      val allToks = base @ extra
      fun indexList (_, []) = []
        | indexList (i, x :: xs) = (x, i) :: indexList (i + 1, xs)
    in
      B.newBpe L.defaults {
        vocab = indexList (0, allToks),
        merges = merges,
        unkToken = NONE,
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
    end

  fun buildTiktokenModel () : TK.t =
    let
      val extras = [
        "th", "the", " the", "in", "ing", "an", "and", " and",
        "qu", "ick", " quick", "br", "own", " brown", "fox", " fox",
        "ju", "mp", "jumps", " over", " la", "zy", " dog", "\195\169"
      ]
      val buf = CharBuf.new 4096
      fun addByte b =
        (CharBuf.pushString (buf, base64EncodeBytes (Word8Vector.fromList [Word8.fromInt b]));
         CharBuf.pushChar (buf, #" ");
         CharBuf.pushString (buf, Int.toString b);
         CharBuf.pushChar (buf, #"\n"))
      fun loopB b = if b >= 256 then () else (addByte b; loopB (b + 1))
      fun loopE ([], _) = ()
        | loopE (s :: ss, r) =
            (CharBuf.pushString (buf, base64EncodeBytes (Byte.stringToBytes s));
             CharBuf.pushChar (buf, #" ");
             CharBuf.pushString (buf, Int.toString r);
             CharBuf.pushChar (buf, #"\n");
             loopE (ss, r + 1))
    in
      loopB 0;
      loopE (extras, 256);
      TK.fromRankString {
        limits = L.defaults,
        pattern = TK.presetPattern TK.Cl100kBase,
        specialTokens = [("<|endoftext|>", 100257)]
      } (CharBuf.toString buf)
    end

  fun repeatChunks (n : int, chunks : string vector) : string =
    let
      val m = Vector.length chunks
      val buf = CharBuf.new (n * 48)
      fun loop i =
        if i >= n then ()
        else (CharBuf.pushString (buf, Vector.sub (chunks, i mod m)); loop (i + 1))
    in
      loop 0;
      CharBuf.toString buf
    end

  fun makeTextCorpus (repeats : int) : string =
    repeatChunks (repeats, Vector.fromList [
      "The quick brown fox jumps over the lazy dog near the river bank. ",
      "Natural language processing tokenizes subwords and parses trees efficiently! ",
      "R\195\169sum\195\169s and na\195\175ve algorithms run reliably in pure SML. "
    ])

  fun make50kString (nBytes : int) : string =
    let
      val base = "abracadabra_banana_mississippi_standard_ml_rune_nlp_2026_"
      val blen = String.size base
      val buf = CharBuf.new nBytes
      fun loop rem =
        if rem <= 0 then ()
        else if rem >= blen then (CharBuf.pushString (buf, base); loop (rem - blen))
        else CharBuf.pushString (buf, String.substring (base, 0, rem))
    in
      loop nBytes;
      CharBuf.toString buf
    end

  fun makeTrieKeys (n : int) : (string * int) list =
    List.tabulate (n, fn i =>
      ("kw_" ^ Int.toString (i mod 37) ^ "_" ^ Int.toString i, i))

  fun makeConlluPuller (nSents : int) : unit -> string option =
    let
      val sentLines = Vector.fromList [
        "# sent_id = bench",
        "1\tThe\tthe\tDET\tDT\tDefinite=Def\t2\tdet\t_\t_",
        "2\tquick\tquick\tADJ\tJJ\tDegree=Pos\t3\tamod\t_\t_",
        "3\tfox\tfox\tNOUN\tNN\tNumber=Sing\t4\tnsubj\t_\t_",
        "4\tjumps\tjump\tVERB\tVBZ\tMood=Ind\t0\troot\t_\t_",
        "5\tover\tover\tADP\tIN\t_\t6\tcase\t_\t_",
        "6\tdogs\tdog\tNOUN\tNNS\tNumber=Plur\t4\tobl\t_\tSpaceAfter=No",
        "7\t.\t.\tPUNCT\t.\t_\t4\tpunct\t_\t_",
        ""
      ]
      val m = Vector.length sentLines
      val sentIdx = ref 0
      val lineIdx = ref 0
    in
      fn () =>
        if !sentIdx >= nSents then NONE
        else
          let
            val l = Vector.sub (sentLines, !lineIdx)
            val nxt = !lineIdx + 1
          in
            if nxt >= m then (lineIdx := 0; sentIdx := !sentIdx + 1)
            else lineIdx := nxt;
            SOME l
          end
    end

  fun makeDepTrainDocs () : D.t list =
    let
      fun mkDoc (words : (string * string * int * string) list) : D.t =
        let
          val buf = CharBuf.new 64
          fun build ([], _, acc) = List.rev acc
            | build ((w, upos, head, deprel) :: rest, idx, acc) =
                let
                  val () = if idx > 1 then CharBuf.pushChar (buf, #" ") else ()
                  val s0 = CharBuf.length buf
                  val () = CharBuf.pushString (buf, w)
                  val s1 = CharBuf.length buf
                  val tok : D.token = {
                    id = idx, form = w, span = NlpSpan.byteSpan (s0, s1),
                    lemma = NONE, upos = SOME upos, xpos = NONE, feats = [],
                    head = SOME head, deprel = SOME deprel,
                    spaceAfter = not (List.null rest)
                  }
                in
                  build (rest, idx + 1, tok :: acc)
                end
          val toks = Vector.fromList (build (words, 1, []))
          val txt = CharBuf.toString buf
          val sent : D.sentence = {
            startToken = 0, endToken = Vector.length toks,
            span = NlpSpan.byteSpan (0, String.size txt)
          }
        in
          D.fromTokens {text = txt, tokens = toks, sentences = Vector.fromList [sent]}
        end
    in
      [
        mkDoc [("The", "DET", 3, "det"), ("big", "ADJ", 3, "amod"),
               ("dog", "NOUN", 4, "nsubj"), ("chased", "VERB", 0, "root"),
               ("the", "DET", 7, "det"), ("small", "ADJ", 7, "amod"),
               ("cat", "NOUN", 4, "obj"), (".", "PUNCT", 4, "punct")],
        mkDoc [("A", "DET", 3, "det"), ("fast", "ADJ", 3, "amod"),
               ("fox", "NOUN", 4, "nsubj"), ("jumps", "VERB", 0, "root"),
               ("over", "ADP", 7, "case"), ("a", "DET", 7, "det"),
               ("fence", "NOUN", 4, "obl"), (".", "PUNCT", 4, "punct")],
        mkDoc [("Alice", "PROPN", 2, "nsubj"), ("saw", "VERB", 0, "root"),
               ("Bob", "PROPN", 2, "obj"), ("in", "ADP", 5, "case"),
               ("Paris", "PROPN", 2, "obl"), ("yesterday", "ADV", 2, "advmod"),
               (".", "PUNCT", 2, "punct")]
      ]
    end

  fun makePcfgAndSent () : P.pcfg * (string * string) vector =
    let
      val g = P.pcfgFromRules {
        start = "S",
        rules = [
          {lhs = "S", rhs = ["NP", "VP"], prob = 0.8},
          {lhs = "S", rhs = ["NP", "VP", "PUNCT"], prob = 0.2},
          {lhs = "NP", rhs = ["DT", "NN"], prob = 0.5},
          {lhs = "NP", rhs = ["DT", "JJ", "NN"], prob = 0.5},
          {lhs = "VP", rhs = ["VB", "NP"], prob = 0.6},
          {lhs = "VP", rhs = ["VB", "PP"], prob = 0.4},
          {lhs = "PP", rhs = ["IN", "NP"], prob = 1.0}
        ]
      }
      val sent = Vector.fromList [
        ("DT", "the"), ("JJ", "quick"), ("NN", "fox"),
        ("VB", "saw"),
        ("IN", "near"), ("DT", "the"), ("JJ", "old"), ("NN", "oak")
      ]
    in
      (g, sent)
    end

  (* ---- Fast smoke unit test (< 2s) ---- *)

  fun testSmoke () : unit =
    let
      (* 1. BPE / Tiktoken / Tokenizer *)
      val bpe = buildByteLevelBpeModel ()
      val tk = buildTiktokenModel ()
      val hf = HF.fromParts L.defaults {
        normalizer = NONE,
        preTokenizer = SOME (HF.PreByteLevel {addPrefixSpace = false, trimOffsets = false, useRegex = true}),
        model = HF.ModelBpe bpe,
        postProcessor = NONE,
        decoder = SOME HF.DecByteLevel,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val sample = makeTextCorpus 3
      val bpeIds = B.encodeBpe bpe (B.byteLevelEncode sample)
      val tkIds = TK.encode tk sample
      val hfEnc = HF.encode (hf, HF.defaultEncodeOptions) sample

      (* 2. SuffixArray + DaTrie + AhoCorasick *)
      val sa = T.SuffixArray.fromString (make50kString 500)
      val triePairs = makeTrieKeys 50
      val da = T.DaTrie.build triePairs
      val ac = T.AhoCorasick.build (List.map #1 (List.take (triePairs, 20)))
      val acHits = T.AhoCorasick.searchAll (ac, "kw_0_0 and kw_5_5 in text")

      (* 3. Stemmer + LangDetect *)
      val stems = St.stemWords St.English ["running", "generously", "databases", "computational"]
      val ldHit = LD.detect LD.defaultDetector "The quick brown fox jumps over the lazy dog."

      (* 4. CoNLL-U streaming *)
      val conlluCnt = ref 0
      val () = C.streamConlluLines L.defaults (makeConlluPuller 20) (fn _ => conlluCnt := !conlluCnt + 1)

      (* 5. CKY / Earley + Dep parser *)
      val (g, sent) = makePcfgAndSent ()
      val ckyHit = P.parseCky L.defaults g sent
      val earHit = P.parseEarley L.defaults g sent
      val docs = makeDepTrainDocs ()
      val depModel = P.trainDepParser {system = P.ArcStandard, epochs = 3, seed = 0w1} docs
      val parsedDoc = P.parseDep depModel (hd docs)
    in
      check ("Subword tokenizers smoke (BPE, Tiktoken, Tokenizer)",
        not (List.null bpeIds) andalso Vector.length tkIds > 0 andalso HF.encodingLength hfEnc > 0);
      check ("NlpTrie smoke (SuffixArray, DaTrie, AhoCorasick)",
        T.SuffixArray.length sa = 500
        andalso T.DaTrie.lookup (da, "kw_0_0") = SOME 0
        andalso List.length acHits = 2);
      check ("Stemmer & LangDetect smoke",
        List.length stems = 4 andalso Option.map #iso639_1 ldHit = SOME "en");
      check ("CoNLL-U streaming smoke",
        !conlluCnt = 20);
      check ("CKY, Earley & ArcStandard dep parsing smoke",
        Option.isSome ckyHit andalso Option.isSome earHit
        andalso Vector.length (D.tokens parsedDoc) = 8)
    end

  val tests =
    Test.describe "nlp/bench"
      [Test.it "scale-smoke" testSmoke]

  (* ---- Full -O2 scale benchmarks (--bench) ---- *)

  fun benchSubwordTokenizers () : real =
    let
      val bpe = buildByteLevelBpeModel ()
      val tk = buildTiktokenModel ()
      val hf = HF.fromParts L.defaults {
        normalizer = NONE,
        preTokenizer = SOME (HF.PreByteLevel {addPrefixSpace = false, trimOffsets = false, useRegex = true}),
        model = HF.ModelBpe bpe,
        postProcessor = NONE,
        decoder = SOME HF.DecByteLevel,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val text = makeTextCorpus 1000 (* ~73 KB, > 12,000 tokens *)
      val blText = B.byteLevelEncode text
      val nBytes = String.size text

      val (bpeIds, bpeMs) = timeMs (fn () => B.encodeBpe bpe blText)
      val nBpe = List.length bpeIds
      val (tkIds, tkMs) = timeMs (fn () => TK.encode tk text)
      val nTk = Vector.length tkIds
      val (hfEnc, hfMs) = timeMs (fn () => HF.encode (hf, HF.defaultEncodeOptions) text)
      val nHf = HF.encodingLength hfEnc
    in
      printMdRow ("BpeTokenizer.encodeBpe", Int.toString nBpe ^ " tokens", bpeMs,
                  fmt 0 (ratePerSec (Real.fromInt nBpe, bpeMs)) ^ " tok/s ("
                  ^ fmt 2 (mbPerSec (nBytes, bpeMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString nBytes);
      printMdRow ("Tiktoken.encode (Cl100kBase regex)", Int.toString nTk ^ " tokens", tkMs,
                  fmt 0 (ratePerSec (Real.fromInt nTk, tkMs)) ^ " tok/s ("
                  ^ fmt 2 (mbPerSec (nBytes, tkMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString nBytes);
      printMdRow ("Tokenizer.encode (HF ByteLevel BPE)", Int.toString nHf ^ " tokens", hfMs,
                  fmt 0 (ratePerSec (Real.fromInt nHf, hfMs)) ^ " tok/s ("
                  ^ fmt 2 (mbPerSec (nBytes, hfMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString nBytes);
      bpeMs + tkMs + hfMs
    end

  fun benchTriesAndSuffixArray () : real =
    let
      val text50k = make50kString 50000
      val (sa, saMs) = timeMs (fn () => T.SuffixArray.fromString text50k)

      val nKeys = 2000
      val nLookups = 20000
      val pairs = makeTrieKeys nKeys
      val (da, daBuildMs) = timeMs (fn () => T.DaTrie.build pairs)
      val queries = Vector.tabulate (nLookups, fn i =>
        let val k = (i * 131) mod (nKeys + 500)
        in "kw_" ^ Int.toString (k mod 37) ^ "_" ^ Int.toString k end)
      val (daHits, daQueryMs) = timeMs (fn () =>
        Vector.foldl (fn (q, acc) =>
          case T.DaTrie.lookup (da, q) of SOME _ => acc + 1 | NONE => acc) 0 queries)

      val acPats = [
        "abracadabra", "banana", "mississippi", "standard", "rune", "nlp",
        "cada", "nana", "siss", "2026", "ml_rune", "bra_ban", "ppi_sta"
      ]
      val ac = T.AhoCorasick.build acPats
      val (acHits, acMs) = timeMs (fn () =>
        List.length (T.AhoCorasick.searchAll (ac, text50k)))
    in
      printMdRow ("NlpTrie.SuffixArray.fromString (SA-IS)", "50,000 chars", saMs,
                  fmt 2 (mbPerSec (50000, saMs)) ^ " MB/s",
                  "len=" ^ Int.toString (T.SuffixArray.length sa));
      printMdRow ("NlpTrie.DaTrie.lookup (2k keys)", "20,000 lookups", daQueryMs,
                  fmt 0 (ratePerSec (Real.fromInt nLookups, daQueryMs)) ^ " q/s",
                  "build=" ^ fmt 1 daBuildMs ^ "ms, hits=" ^ Int.toString daHits);
      printMdRow ("NlpTrie.AhoCorasick.searchAll (13 pats)", "50,000 chars", acMs,
                  fmt 2 (mbPerSec (50000, acMs)) ^ " MB/s",
                  "hits=" ^ Int.toString acHits);
      saMs + daBuildMs + daQueryMs + acMs
    end

  fun benchStemmerAndLangDetect () : real =
    let
      val nCalls = 10000
      val stemInputs = Vector.fromList [
        (St.English, "generously"),
        (St.English, "computational"),
        (St.French, "continuations"),
        (St.German, "freundlichkeit"),
        (St.Spanish, "correspondientes")
      ]
      val mStem = Vector.length stemInputs
      val (stemSum, stemMs) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nCalls then acc
            else
              let
                val (lang, w) = Vector.sub (stemInputs, i mod mStem)
                val s = St.stem lang w
              in
                loop (i + 1, acc + String.size s)
              end
        in
          loop (0, 0)
        end)

      (* Trigger lazy profile build before timing per-call throughput *)
      val det = LD.defaultDetector
      val _ = LD.detect det "warm up detector index"
      val ldInputs = Vector.fromList [
        "The quick brown fox jumps over the lazy dog.",
        "Les \195\169tudiants pr\195\169parent leurs examens aujourd'hui.",
        "Die Verarbeitung nat\195\188rlicher Sprache funktioniert gut.",
        "El aprendizaje autom\195\161tico procesa textos r\195\161pidamente."
      ]
      val mLd = Vector.length ldInputs
      val (ldHits, ldMs) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nCalls then acc
            else
              let
                val s = Vector.sub (ldInputs, i mod mLd)
                val hit = case LD.detect det s of SOME _ => 1 | NONE => 0
              in
                loop (i + 1, acc + hit)
              end
        in
          loop (0, 0)
        end)
    in
      printMdRow ("Stemmer.stem (4 Snowball langs)", "10,000 calls", stemMs,
                  fmt 0 (ratePerSec (Real.fromInt nCalls, stemMs)) ^ " words/s",
                  "chars=" ^ Int.toString stemSum);
      printMdRow ("LangDetect.detect (77-lang index)", "10,000 calls", ldMs,
                  fmt 0 (ratePerSec (Real.fromInt nCalls, ldMs)) ^ " docs/s",
                  "hits=" ^ Int.toString ldHits);
      stemMs + ldMs
    end

  fun benchConlluStream () : real =
    let
      val nSents = 10000
      val puller = makeConlluPuller nSents
      val tokTotal = ref 0
      val (sentTotal, ms) = timeMs (fn () =>
        let
          val cnt = ref 0
          val () = C.streamConlluLines L.defaults puller (fn s =>
            (cnt := !cnt + 1;
             tokTotal := !tokTotal + Vector.length (#tokens s)))
        in
          !cnt
        end)
    in
      printMdRow ("NlpCorpus.streamConlluLines", Int.toString nSents ^ " sentences", ms,
                  fmt 0 (ratePerSec (Real.fromInt sentTotal, ms)) ^ " sents/s ("
                  ^ fmt 0 (ratePerSec (Real.fromInt (!tokTotal), ms)) ^ " tok/s)",
                  "tokens=" ^ Int.toString (!tokTotal));
      ms
    end

  fun benchParsing () : real =
    let
      val (g, sent) = makePcfgAndSent ()
      val nCky = 300
      val (ckyHits, ckyMs) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nCky then acc
            else
              case P.parseCky L.defaults g sent of
                SOME _ => loop (i + 1, acc + 1)
              | NONE => loop (i + 1, acc)
        in
          loop (0, 0)
        end)
      val (earHits, earMs) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nCky then acc
            else
              case P.parseEarley L.defaults g sent of
                SOME _ => loop (i + 1, acc + 1)
              | NONE => loop (i + 1, acc)
        in
          loop (0, 0)
        end)

      val docs = makeDepTrainDocs ()
      val (depModel, trainMs) = timeMs (fn () =>
        P.trainDepParser {system = P.ArcStandard, epochs = 8, seed = 0w42} docs)
      val baseDoc = hd docs
      val nDep = 500
      val (depToks, depMs) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nDep then acc
            else
              let val res = P.parseDep depModel baseDoc
              in loop (i + 1, acc + Vector.length (D.tokens res)) end
        in
          loop (0, 0)
        end)
    in
      printMdRow ("NlpParse.parseCky (8-tok PCFG)", Int.toString nCky ^ " parses", ckyMs,
                  fmt 0 (ratePerSec (Real.fromInt nCky, ckyMs)) ^ " parses/s",
                  "ok=" ^ Int.toString ckyHits);
      printMdRow ("NlpParse.parseEarley (8-tok PCFG)", Int.toString nCky ^ " parses", earMs,
                  fmt 0 (ratePerSec (Real.fromInt nCky, earMs)) ^ " parses/s",
                  "ok=" ^ Int.toString earHits);
      printMdRow ("NlpParse.parseDep (ArcStandard)", Int.toString nDep ^ " docs", depMs,
                  fmt 0 (ratePerSec (Real.fromInt nDep, depMs)) ^ " docs/s ("
                  ^ fmt 0 (ratePerSec (Real.fromInt depToks, depMs)) ^ " tok/s)",
                  "train=" ^ fmt 1 trainMs ^ "ms");
      ckyMs + earMs + trainMs + depMs
    end

  fun runBench (_ : string list) : unit =
    let
      val () = printMdHeader ()
      val t1 = benchSubwordTokenizers ()
      val t2 = benchTriesAndSuffixArray ()
      val t3 = benchStemmerAndLangDetect ()
      val t4 = benchConlluStream ()
      val t5 = benchParsing ()
      val total = t1 + t2 + t3 + t4 + t5
    in
      printMdRow ("TOTAL", "NLP M18a suite", total, "-", "all 5 workload groups complete")
    end
end

structure NlpBenchMain =
  Main (struct val name = "nlp/bench" val tests = NlpBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then NlpBench.runBench args
    else NlpBenchMain.main ()
  end
