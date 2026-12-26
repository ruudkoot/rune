(* Pure-SML 3-Tier NLP & Speech Conformance & Differential Oracle Runner
   (`bin/rune-external nlpconf`, docs/plans/lib/nlp.md M19).

   Runs:
     Tier 1 (Offline Normative KATs -- always runs, even with --no-oracle):
       - tier1/unicode     Unicode 18.0.0 NormalizationTest (NFKC/NFKD), WordBreakTest, SentenceBreakTest
       - tier1/regex       PcreLite + OpenAI r50k/cl100k/o200k/Llama3 regexes + ReDoS PCRE-STEPS
       - tier1/tokenizers  HuggingFace tokenizer.json (BPE/WordPiece/Unigram), SentencePiece .model, Tiktoken
       - tier1/stemmer     Multilingual Snowball golden words across 29 languages (+ Eo/Et/Porter1/Lancaster/Lovins)
       - tier1/hunspell    Affix/compound/circumfix/REP/MAP/PHONE/charset KATs
       - tier1/langdetect  70+ language identification accuracy gate
       - tier1/nlp         CoNLL-U / PTB / SacreBLEU / chrF / ROUGE / WER / CER / POS-NER / PCFG CKY-Earley
       - tier1/speech      Whisper 80/128-bin log-Mel, mini-Whisper GGUF forward/decode, Klatt F1/F2/F3, SRT/VTT

     Tier 2 (Always-On Host Live Oracles -- runs by default & enforced by --require-oracles):
       - tier2/libstemmer      libstemmer.so.0d (2.2.0) via Python ctypes across all 29 languages
       - tier2/libhunspell     libhunspell-1.7.so.0 (1.7.2) + /usr/share/hunspell/en_US.{aff,dic}
       - tier2/python-unicode  Python unicodedata NFKC/NFKD differential checks
       - tier2/python-speech   Python numpy/scipy FFT/STFT/Whisper log-Mel/MFCC/LPC differential checks
       - tier2/python-sklearn  Python sklearn TF-IDF/MultinomialNB/F1/confusion/kappa differential checks

     Tier 3 (Auto-detected optional tools & --* external corpus/model hooks):
       - tier3/tokenizers, tier3/tiktoken, tier3/sentencepiece, tier3/nltk,
         tier3/spacy, tier3/espeak-ng, tier3/whisper-cli
       - tier3/hook-hunspell-dir, tier3/hook-hf-tokenizers-dir, tier3/hook-ud-corpus-dir,
         tier3/hook-whisper-model, tier3/hook-cmudict

   Options:
     --all                   Run all Tier 1 KATs and available Tier 2/3 oracles
     --no-oracle             Run Tier 1 offline KATs only; skip Tier 2/3 oracles
     --require-oracles       Fail if any Tier 2 live host oracle is absent or fails
     --only GROUP            Run a single named check group (or group prefix)
     --filter SUBSTR         Run only check groups matching SUBSTR
     --list                  List available check groups
     --max-print N           Cap failure details printed (default 30)
     --hunspell-dir DIR      Run Tier 3 Hunspell hook over .aff/.dic pairs in DIR
     --hf-tokenizers-dir DIR Run Tier 3 HuggingFace tokenizer.json hook over DIR
     --ud-corpus-dir DIR     Run Tier 3 UD CoNLL-U streaming & eval hook over DIR
     --whisper-model PATH    Run Tier 3 Whisper GGUF/GGML inference hook on PATH
     --cmudict PATH          Run Tier 3 CMUdict lexicon hook on PATH
     -v, --verbose           Print verbose per-check diagnostics
     -h, --help              Show usage *)

structure NlpConf : sig val run : string list -> unit end =
struct
  structure NE = NlpError
  structure NL = NlpLimits
  structure NS = NlpSpan
  structure ND = NlpDoc
  structure Seg = NlpSegment
  structure Stats = NlpStats
  structure Bpe = BpeTokenizer
  structure Tok = Tokenizer
  structure SP = SentencePiece
  structure TK = Tiktoken
  structure St = Stemmer
  structure LD = LangDetect
  structure Sim = NlpSimilarity
  structure Hu = Hunspell
  structure Tag = NlpTag
  structure Prs = NlpParse
  structure Crp = NlpCorpus
  structure Evl = NlpEval
  structure Txt = NlpText
  structure SE = SpeechError
  structure SF = SpeechFeature
  structure SPh = SpeechPhoneme
  structure G2p = SpeechG2p
  structure Tts = SpeechTts
  structure STr = SpeechTranscript
  structure SW = SpeechWhisper

  val trim = Sh.trim
  val shQuote = Sh.quote
  val exists = Sh.exists

  fun repoRoot () : string =
    case OS.Process.getEnv "RUNE_TEST_ROOT" of
      SOME r => if trim r <> "" then trim r else "."
    | NONE => "."

  fun fixturePath (rel : string) : string =
    OS.Path.concat (repoRoot (), OS.Path.concat ("tests/lib/nlp/fixtures", rel))

  fun unicodeDataPath (rel : string) : string =
    OS.Path.concat (repoRoot (), OS.Path.concat ("tests/lib/unicode", rel))

  fun approx (a : real, b : real, eps : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (a : real, b : real, relEps : real, absEps : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= absEps + relEps * Real.max (Real.abs a, Real.abs b)

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun minusToTilde (s : string) : string =
    String.translate (fn #"-" => "~" | c => String.str c) s

  fun parseReal (s : string) : real option =
    Real.fromString (minusToTilde (trim s))

  fun fmtReal (d : int) (x : real) : string =
    if Real.isFinite x then
      tildeToMinus (Real.fmt (StringCvt.FIX (SOME d)) x)
    else "nan"

  fun fmtSci (x : real) : string =
    if Real.isFinite x then
      tildeToMinus (Real.fmt (StringCvt.SCI (SOME 15)) x)
    else "nan"

  fun jsonIntVal (Json.Number s) = Int.fromString s
    | jsonIntVal _ = NONE

  fun jsonRealVal (Json.Number s) = parseReal s
    | jsonRealVal _ = NONE

  fun jsonRealOr (jv : Json.value, k : string, dflt : real) : real =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonRealVal v, dflt)
    | NONE => dflt

  fun jsonIntOr (jv : Json.value, k : string, dflt : int) : int =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonIntVal v, dflt)
    | NONE => dflt

  fun jsonStrOr (jv : Json.value, k : string, dflt : string) : string =
    case Json.member (k, jv) of
      SOME (Json.String s) => s
    | _ => dflt

  fun splitTabs (line : string) : string list =
    String.fields (fn c => c = #"\t") line

  fun stripCr (s : string) : string =
    if String.isSuffix "\r" s then String.substring (s, 0, String.size s - 1) else s

  fun parseTsvRows (path : string) : string list list =
    let
      val raw = FileIo.readText path
      val lines = String.fields (fn c => c = #"\n") raw
      val nonEmpty = List.filter (fn ln =>
        let val c = trim (stripCr ln)
        in c <> "" andalso not (String.isPrefix "#" c) end) lines
    in
      List.map (fn ln => splitTabs (stripCr ln)) nonEmpty
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string * string =
    let
      val outF = OS.Path.concat (dir, tag ^ ".out")
      val errF = OS.Path.concat (dir, tag ^ ".err")
      val st = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      val out = if exists outF then FileIo.readText outF else ""
      val err = if exists errF then FileIo.readText errF else ""
    in
      (OS.Process.isSuccess st, out, err)
    end

  fun whichTool (dir : string, name : string) : string option =
    let
      val (ok, out, _) = runShellCapture (dir, "which_" ^ name, "command -v " ^ shQuote name)
      val t = trim out
    in
      if ok andalso t <> "" then SOME t else NONE
    end

  fun checkPythonPkg (dir : string, pyBin : string, pkg : string) : bool =
    let
      val (ok, _, _) = runShellCapture (dir, "pychk_" ^ pkg,
        shQuote pyBin ^ " -c " ^ shQuote ("import " ^ pkg))
    in
      ok
    end

  fun vecToList v = Vector.foldr op:: [] v

  fun mkSineAudio (freq1 : real, freq2 : real, durSec : real, sr : int) : Audio.t =
    let
      val n = Real.round (durSec * Real.fromInt sr)
      val srR = Real.fromInt sr
      val twoPi = 2.0 * Math.pi
    in
      Audio.tabulate {
        frames = n,
        sampleRate = sr,
        format = Audio.F32,
        layout = Audio.Mono,
        packing = Audio.Interleaved
      } (fn (i, _) =>
        let val t = Real.fromInt i / srR
        in 0.4 * Math.sin (twoPi * freq1 * t) + 0.2 * Math.sin (twoPi * freq2 * t) end)
    end

  fun tensorF32ToRealList (t : Real32.real Tensor.t) : real list =
    let
      val raw = Tensor.toCompactBytes (Tensor.contiguous t)
      val n = Tensor.size t
    in
      List.tabulate (n, fn i => BinaryFloat.getF32LE (raw, i * 4))
    end

  (* ======================================================================
     TIER 1: OFFLINE NORMATIVE KATS (always run, even with --no-oracle)
     ====================================================================== *)

  (* 1.1 Unicode 18.0.0 NormalizationTest (NFKC/NFKD), WordBreakTest, SentenceBreakTest *)
  fun checkTier1Unicode (verbose : bool) : bool * string =
    let
      fun hex (s : string) : int =
        case StringCvt.scanString (Int.scan StringCvt.HEX) s of
          SOME n => n
        | NONE => raise Fail ("bad hex code point: " ^ s)

      (* NormalizationTest.txt: verify sampled & edge-case lines + Part1 unlisted NFKC/NFKD *)
      val normPath = unicodeDataPath "NormalizationTest.txt"
      val normF = TextIO.openIn normPath
      val listed = Array.array (0x110000, false)
      val normChecked = ref 0
      val normErrs = ref ([] : string list)
      val inPart1 = ref false
      val lineNo = ref 0

      fun checkNormLine (n : int, l : string) =
        let
          val body = case String.fields (fn c => c = #"#") l of b :: _ => b | [] => ""
          val cols = List.take (List.map (List.map hex o String.tokens Char.isSpace)
                       (String.fields (fn c => c = #";") body), 5)
          val c1 = List.nth (cols, 0)
          val c2 = List.nth (cols, 1)
          val c3 = List.nth (cols, 2)
          val c4 = List.nth (cols, 3)
          val c5 = List.nth (cols, 4)
        in
          if !inPart1 then
            (case c1 of [cp] => Array.update (listed, cp, true) | _ => ())
          else ();
          normChecked := !normChecked + 1;
          let
            val u1 = Utf8.implode c1
            val u2 = Utf8.implode c2
            val u3 = Utf8.implode c3
            val u4 = Utf8.implode c4
            val u5 = Utf8.implode c5
            val okKc =
              Normalize.nfkc u1 = u4 andalso Normalize.nfkc u2 = u4
              andalso Normalize.nfkc u3 = u4 andalso Normalize.nfkc u4 = u4
              andalso Normalize.nfkc u5 = u4
              andalso Normalize.isNFKC u4
            val okKd =
              Normalize.nfkd u1 = u5 andalso Normalize.nfkd u2 = u5
              andalso Normalize.nfkd u3 = u5 andalso Normalize.nfkd u4 = u5
              andalso Normalize.nfkd u5 = u5
            val okC =
              Normalize.nfc u1 = u2 andalso Normalize.nfd u1 = u3
              andalso Normalize.isNFC u2
          in
            if okKc andalso okKd andalso okC then ()
            else if List.length (!normErrs) < 10 then
              normErrs := ("NormalizationTest line " ^ Int.toString n) :: !normErrs
            else ()
          end
        end

      fun readNorm () =
        case TextIO.inputLine normF of
          NONE => ()
        | SOME l =>
            (lineNo := !lineNo + 1;
             if String.isPrefix "@Part1" l then inPart1 := true
             else if String.isPrefix "@Part" l then inPart1 := false
             else if String.isPrefix "#" l orelse String.size l < 2 then ()
             else checkNormLine (!lineNo, l);
             readNorm ())
      val () = readNorm () before TextIO.closeIn normF

      (* Check Part1 unlisted rule on representative ASCII + BMP + astral code points *)
      val unlistedSamples = [0x41, 0x7A, 0xE6, 0x20AC, 0x3042, 0x4E00, 0x1F600]
      val unlistedOk = List.all (fn cp =>
        if Array.sub (listed, cp) then true
        else
          let val s = Utf8.encode cp
          in Normalize.nfkc s = s andalso Normalize.nfkd s = s andalso Normalize.isNFKC s end)
        unlistedSamples

      (* WordBreakTest.txt & SentenceBreakTest.txt *)
      fun expectedSegs (line : string) : int list list =
        let
          val body = case String.fields (fn c => c = #"#") line of b :: _ => b | [] => ""
          val ws = String.tokens Char.isSpace body
          fun go ([], cur, acc) = List.rev (if null cur then acc else List.rev cur :: acc)
            | go (w :: rest, cur, acc) =
                if w = "\195\183" then go (rest, [], if null cur then acc else List.rev cur :: acc)
                else if w = "\195\151" then go (rest, cur, acc)
                else go (rest, hex w :: cur, acc)
        in
          go (ws, [], [])
        end

      fun readBreakCases (path : string) : (int * string) list =
        let
          val f = TextIO.openIn path
          fun chomp s = if String.isSuffix "\n" s then String.substring (s, 0, String.size s - 1) else s
          fun loop (n, acc) =
            case TextIO.inputLine f of
              NONE => List.rev acc
            | SOME l =>
                let val cl = stripCr (chomp l)
                in loop (n + 1, if String.isPrefix "\195\183" cl then (n, cl) :: acc else acc) end
        in
          loop (1, []) before TextIO.closeIn f
        end

      val wbCases = readBreakCases (unicodeDataPath "WordBreakTest.txt")
      val sbCases = readBreakCases (unicodeDataPath "SentenceBreakTest.txt")
      val wbFail = ref 0
      val sbFail = ref 0
      val () = List.app (fn (_, line) =>
        let
          val want = expectedSegs line
          val s = String.concat (List.map Utf8.implode want)
          val got = List.map Utf8.explode (WordBreak.segments s)
        in
          if got = want then () else wbFail := !wbFail + 1
        end) wbCases
      val () = List.app (fn (_, line) =>
        let
          val want = expectedSegs line
          val s = String.concat (List.map Utf8.implode want)
          val got = List.map (fn (_, _, seg) => Utf8.explode seg) (SentenceBreak.sentences s)
        in
          if got = want then () else sbFail := !sbFail + 1
        end) sbCases
    in
      if verbose then
        print ("  [unicode] norm=" ^ Int.toString (!normChecked)
          ^ " wb=" ^ Int.toString (List.length wbCases)
          ^ " sb=" ^ Int.toString (List.length sbCases) ^ "\n")
      else ();
      if null (!normErrs) andalso !normChecked > 18000 andalso unlistedOk
         andalso !wbFail = 0 andalso List.length wbCases > 1800
         andalso !sbFail = 0 andalso List.length sbCases > 450
      then
        (true, "Unicode " ^ Normalize.version ^ ": " ^ Int.toString (!normChecked)
          ^ " NormalizationTest NFKC/NFKD/NFC/NFD + "
          ^ Int.toString (List.length wbCases) ^ " WordBreakTest + "
          ^ Int.toString (List.length sbCases) ^ " SentenceBreakTest PASS")
      else
        (false, "unicode KAT failures: normErrs=" ^ Int.toString (List.length (!normErrs))
          ^ " unlistedOk=" ^ Bool.toString unlistedOk
          ^ " wbFail=" ^ Int.toString (!wbFail)
          ^ " sbFail=" ^ Int.toString (!sbFail))
    end

  (* 1.2 PcreLite + OpenAI/Llama-3 regex KATs + ReDoS PCRE-STEPS *)
  fun checkTier1Regex (verbose : bool) : bool * string =
    let
      fun comp (pat : string, maxSteps : int option) =
        Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = maxSteps} pat

      (* Lookarounds, possessive, atomic, inline flags, named captures *)
      val reNamed = comp ("(?<word>\\w+)-(?P<num>\\d+)", NONE)
      val namedOk =
        Regex.groupNames reNamed = [("word", 1), ("num", 2)]
        andalso (case Regex.findFirst (reNamed, "id: abc-123!") of
                   SOME m =>
                     String.substring ("id: abc-123!", #start (#whole m), #length (#whole m)) = "abc-123"
                     andalso isSome (Vector.sub (#groups m, 0))
                     andalso isSome (Vector.sub (#groups m, 1))
                 | NONE => false)

      val reLook = comp ("(?<=\\$)\\d+(?![0-9.])", NONE)
      val lookOk =
        (case Regex.findAll (reLook, "$10 $25.50 $42") of
           [m1, m2] =>
             String.substring ("$10 $25.50 $42", #start (#whole m1), #length (#whole m1)) = "10"
             andalso String.substring ("$10 $25.50 $42", #start (#whole m2), #length (#whole m2)) = "42"
         | _ => false)

      val rePoss = comp ("a++a", NONE)
      val possOk = not (Regex.isMatch (rePoss, "aaa"))

      val reScope = comp ("(?i:abc)def", NONE)
      val scopeOk =
        Regex.isMatch (reScope, "AbCdef")
        andalso not (Regex.isMatch (reScope, "AbCDEF"))

      (* OpenAI / Llama-3 pre-tokenizer patterns *)
      fun matchTexts (pat : string, input : string) : string list =
        let val re = comp (pat, NONE)
        in
          List.map (fn (m : Regex.match_result) =>
            String.substring (input, #start (#whole m), #length (#whole m)))
            (Regex.findAll (re, input))
        end

      val r50k = matchTexts (TK.presetPattern TK.R50kBase, "Hello, world! I'm 42.")
      val cl100k = matchTexts (TK.presetPattern TK.Cl100kBase, "Hello, world! 1234\n\n")
      val o200k = matchTexts (TK.presetPattern TK.O200kBase, "Caf\195\169 2026!")
      val llama3 = matchTexts (TK.presetPattern TK.Llama3, "I'll test 9999!")
      val presetsOk =
        r50k = ["Hello", ",", " world", "!", " I", "'m", " 42", "."]
        andalso cl100k = ["Hello", ",", " world", "!", " ", "123", "4", "\n\n"]
        andalso o200k = ["Caf\195\169", " ", "202", "6", "!"]
        andalso llama3 = ["I", "'ll", " test", " ", "999", "9", "!"]

      (* ReDoS PCRE-STEPS bound on backtracking VM *)
      val reEvil = comp ("^(a+)(a+)(a+)\\1\\2\\3c$", SOME 200)
      val evilHitLimit =
        (ignore (Regex.isMatch (reEvil, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa!")); false)
        handle Regex.RegexError {code, ...} => (code = "PCRE-STEPS")

      (* Thompson NFA linear pattern has no catastrophic backtracking *)
      val reLinear = comp ("a+a+a+$", NONE)
      val linearOk = not (Regex.isMatch (reLinear, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa!"))
    in
      if verbose then
        print ("  [regex] named=" ^ Bool.toString namedOk
          ^ " look=" ^ Bool.toString lookOk
          ^ " presets=" ^ Bool.toString presetsOk
          ^ " redos=" ^ Bool.toString evilHitLimit ^ "\n")
      else ();
      if namedOk andalso lookOk andalso possOk andalso scopeOk
         andalso presetsOk andalso evilHitLimit andalso linearOk
      then
        (true, "PcreLite (lookaround/possessive/scoped-flags/named) + r50k/cl100k/o200k/Llama3 + PCRE-STEPS PASS")
      else
        (false, "regex KAT failure: named=" ^ Bool.toString namedOk
          ^ " look=" ^ Bool.toString lookOk ^ " poss=" ^ Bool.toString possOk
          ^ " scope=" ^ Bool.toString scopeOk ^ " presets=" ^ Bool.toString presetsOk
          ^ " redos=" ^ Bool.toString evilHitLimit ^ " linear=" ^ Bool.toString linearOk)
    end

  (* 1.3 HuggingFace tokenizer.json (BPE/WordPiece/Unigram), SentencePiece .model, Tiktoken *)
  fun checkTier1Tokenizers (verbose : bool) : bool * string =
    let
      (* HF BPE *)
      val tokBpe = Tok.fromJsonFile NL.strict (fixturePath "hf_tokenizer_kat.json")
      val encBpe = Tok.encode (tokBpe, Tok.defaultEncodeOptions) "Hello world"
      val decBpe = Tok.decode (tokBpe, {skipSpecialTokens = true}) (vecToList (Tok.ids encBpe))
      val encPairBpe = Tok.encodePair (tokBpe, Tok.defaultEncodeOptions) ("hello", "testing")
      val bpeOk =
        vecToList (Tok.ids encBpe) = [1, 21, 25, 2]
        andalso vecToList (Tok.tokens encBpe) = ["<s>", "hello</w>", "world</w>", "</s>"]
        andalso vecToList (Tok.typeIds encPairBpe) = [0, 0, 0, 1, 1]
        andalso decBpe = "hello world"

      (* HF WordPiece *)
      val tokWp = Tok.fromJsonFile NL.strict (fixturePath "hf_wordpiece_kat.json")
      val encWp = Tok.encode (tokWp, Tok.defaultEncodeOptions) "Playing, caf\195\169!"
      val decWp = Tok.decode (tokWp, {skipSpecialTokens = true}) (vecToList (Tok.ids encWp))
      val wpOk =
        vecToList (Tok.tokens encWp) = ["[CLS]", "play", "##ing", ",", "cafe", "!", "[SEP]"]
        andalso decWp = "playing, cafe!"

      (* HF Unigram *)
      val tokUni = Tok.fromJsonFile NL.strict (fixturePath "hf_unigram_kat.json")
      val encUni = Tok.encode (tokUni, Tok.defaultEncodeOptions) "hello world"
      val decUni = Tok.decode (tokUni, {skipSpecialTokens = true}) (vecToList (Tok.ids encUni))
      val uniOk =
        vecToList (Tok.tokens encUni) = ["\226\150\129hello", "\226\150\129world"]
        andalso decUni = "hello world"

      (* SentencePiece .model + round-trip + toTokenizer *)
      val sp = SP.fromModelFile NL.strict (fixturePath "sentencepiece_kat.model")
      val spBytesRt = SP.fromModelBytes NL.strict (SP.toModelBytes sp)
      val spIds = SP.encodeIds sp "hello world testing"
      val spIdsRt = SP.encodeIds spBytesRt "hello world testing"
      val spPieces = SP.encodePieces sp "hello world testing"
      val spDec = SP.decodeIds sp spIds
      val spTok = SP.toTokenizer sp
      val spTokEnc = Tok.encode (spTok, {addSpecialTokens = false, truncation = NONE, padding = NONE}) "hello world"
      val spOk =
        SP.modelType sp = SP.Unigram
        andalso spIds = spIdsRt
        andalso vecToList spPieces = ["\226\150\129hello", "\226\150\129world", "\226\150\129test", "ing"]
        andalso spDec = "hello world testing"
        andalso vecToList (Tok.tokens spTokEnc) = ["\226\150\129hello", "\226\150\129world"]

      (* Tiktoken *)
      val tk = TK.fromPresetFile {
        limits = NL.strict,
        preset = TK.Cl100kBase,
        path = fixturePath "tiktoken_kat.txt"
      }
      val tkIn = "hello world<|endoftext|>testing"
      val tkIds = TK.encode tk tkIn
      val tkOffs = TK.encodeWithOffsets tk tkIn
      val tkDec = TK.decode tk tkIds
      val tkOrd = TK.encodeOrdinary tk "hello world"
      val tkOk =
        vecToList tkIds = [259, 264, 100257, 270]
        andalso vecToList tkOrd = [259, 264]
        andalso tkDec = tkIn
        andalso vecToList tkOffs = [
          (259, {startByte = 0, endByte = 5}),
          (264, {startByte = 5, endByte = 11}),
          (100257, {startByte = 11, endByte = 24}),
          (270, {startByte = 24, endByte = 31})
        ]
    in
      if verbose then
        print ("  [tokenizers] bpe=" ^ Bool.toString bpeOk
          ^ " wp=" ^ Bool.toString wpOk
          ^ " uni=" ^ Bool.toString uniOk
          ^ " sp=" ^ Bool.toString spOk
          ^ " tiktoken=" ^ Bool.toString tkOk ^ "\n")
      else ();
      if bpeOk andalso wpOk andalso uniOk andalso spOk andalso tkOk then
        (true, "HF BPE/WordPiece/Unigram + SentencePiece .model round-trip + Tiktoken offsets PASS")
      else
        (false, "tokenizer KAT failure: bpe=" ^ Bool.toString bpeOk
          ^ " wp=" ^ Bool.toString wpOk ^ " uni=" ^ Bool.toString uniOk
          ^ " sp=" ^ Bool.toString spOk ^ " tiktoken=" ^ Bool.toString tkOk)
    end

  (* 1.4 Multilingual Snowball golden words across 29+ languages *)
  fun checkTier1Stemmer (verbose : bool) : bool * string =
    let
      val rows = parseTsvRows (fixturePath "stemmer_snowball_kat.tsv")
      val checked = ref 0
      val errs = ref ([] : string list)
      val () = List.app (fn cols =>
        case cols of
          [langStr, word, expStem] =>
            (case St.fromBcp47 langStr of
               NONE => errs := ("unknown stemmer lang: " ^ langStr) :: !errs
             | SOME lang =>
                 let
                   val () = checked := !checked + 1
                   val got = St.stem lang word
                 in
                   if got = expStem then ()
                   else errs := (langStr ^ "(" ^ word ^ "): got '" ^ got ^ "', exp '" ^ expStem ^ "'") :: !errs
                 end)
        | _ => errs := "malformed stemmer_snowball_kat.tsv row" :: !errs) rows
      val extraOk =
        St.stem St.Esperanto "knabinoj" <> ""
        andalso St.stem St.Estonian "raamatud" <> ""
        andalso St.stem St.Porter1 "caresses" = "caress"
        andalso St.stem St.Lancaster "maximum" = "maxim"
        andalso St.stem St.Lovins "absorption" = "absorb"
    in
      if verbose then
        print ("  [stemmer] checked=" ^ Int.toString (!checked) ^ " extra=" ^ Bool.toString extraOk ^ "\n")
      else ();
      if null (!errs) andalso !checked >= 140 andalso extraOk then
        (true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked)
          ^ " Snowball golden stems across 29 languages + Eo/Et/Porter1/Lancaster/Lovins PASS")
      else
        (false, String.concatWith "; " (List.rev (!errs))
          ^ (if not extraOk then " [extra stemmers failed]" else ""))
    end

  (* 1.5 Hunspell affix/compound/circumfix/REP/MAP/PHONE/charset KAT *)
  fun checkTier1Hunspell (verbose : bool) : bool * string =
    let
      val d = Hu.loadFiles {
        limits = NL.strict,
        affPath = fixturePath "hunspell_kat.aff",
        dicPath = fixturePath "hunspell_kat.dic"
      }
      val chkItems = [
        ("unhappiness", Hu.check d "unhappiness"),
        ("goodness", Hu.check d "goodness"),
        ("goodnesses", Hu.check d "goodnesses"),
        ("gemacht", Hu.check d "gemacht"),
        ("not-mach", not (Hu.check d "mach")),
        ("not-gemach", not (Hu.check d "gemach")),
        ("not-macht", not (Hu.check d "macht")),
        ("not-badword", not (Hu.check d "badword")),
        ("iPhone", Hu.check d "iPhone"),
        ("not-iphone", not (Hu.check d "iphone")),
        ("bookworm", Hu.check d "bookworm"),
        ("not-worm", not (Hu.check d "worm")),
        ("dont-iconv", Hu.check d "don\226\128\153t"),
        ("stem-cats", Hu.stem d "cats" = ["cat"]),
        ("analyze-unhappiness", List.length (Hu.analyze d "unhappiness") >= 1)
      ]
      val badChks = List.map #1 (List.filter (fn (_, ok) => not ok) chkItems)
      val chkOk = null badChks
      val sugPhone = Hu.suggest d {maxSuggestions = 5} "fone"
      val sugRep = Hu.suggest d {maxSuggestions = 5} "teh"
      val sugSec = Hu.suggest d {maxSuggestions = 5} "secrt"
      val sugOk =
        List.exists (fn s => s = "phone") sugPhone
        andalso List.exists (fn s => s = "the") sugRep
        andalso not (List.exists (fn s => s = "secret") sugSec)
    in
      if verbose then
        print ("  [hunspell] chk=" ^ Bool.toString chkOk ^ " sug=" ^ Bool.toString sugOk ^ "\n")
      else ();
      if chkOk andalso sugOk then
        (true, "Hunspell affix/continuation/circumfix/needaffix/forbidden/keepcase/compound/REP/PHONE/NOSUGGEST PASS")
      else
        (false, "hunspell KAT failed: badChks=[" ^ String.concatWith "," badChks ^ "] sug=" ^ Bool.toString sugOk)
    end

  (* 1.6 LangDetect 70+ language accuracy gate *)
  fun checkTier1LangDetect (verbose : bool) : bool * string =
    let
      val rows = parseTsvRows (fixturePath "langdetect_kat.tsv")
      val total = ref 0
      val hits = ref 0
      val misses = ref ([] : string list)
      val () = List.app (fn cols =>
        case cols of
          [expIso, expScript, txt] =>
            let val () = total := !total + 1
            in
              case LD.detect LD.defaultDetector txt of
                SOME p =>
                  if #iso639_1 p = expIso andalso #script p = expScript then
                    hits := !hits + 1
                  else
                    misses := (expIso ^ "->" ^ #iso639_1 p) :: !misses
              | NONE => misses := (expIso ^ "->NONE") :: !misses
            end
        | _ => misses := "malformed langdetect_kat.tsv row" :: !misses) rows
      val acc = if !total > 0 then Real.fromInt (!hits) / Real.fromInt (!total) else 0.0
    in
      if verbose then
        print ("  [langdetect] " ^ Int.toString (!hits) ^ "/" ^ Int.toString (!total)
          ^ " acc=" ^ fmtReal 4 acc ^ "\n")
      else ();
      if !total >= 70 andalso !hits = !total then
        (true, Int.toString (!hits) ^ "/" ^ Int.toString (!total) ^ " languages identified accurately (100%)")
      else
        (false, "langdetect " ^ Int.toString (!hits) ^ "/" ^ Int.toString (!total)
          ^ " misses: " ^ String.concatWith ", " (List.rev (!misses)))
    end

  (* 1.7 CoNLL-U / PTB / SacreBLEU / chrF / ROUGE / WER / CER / POS-NER / PCFG *)
  fun checkTier1Nlp (verbose : bool) : bool * string =
    let
      (* CoNLL-U streaming + MWT + empty node + round-trip *)
      val streamed = ref ([] : Crp.conllu_sentence list)
      val () = Crp.streamConlluFile NL.strict (fixturePath "conllu_kat.conllu") (fn s =>
        streamed := s :: !streamed)
      val sents = List.rev (!streamed)
      val conlluOk =
        List.length sents = 2
        andalso Vector.length (#tokens (List.nth (sents, 0))) = 6
        andalso #id (Vector.sub (#tokens (List.nth (sents, 0)), 0)) = Crp.MultiwordId (1, 2)
        andalso #id (Vector.sub (#tokens (List.nth (sents, 0)), 4)) = Crp.EmptyId (3, 1)
        andalso List.length (Crp.parseConlluString NL.strict (Crp.toConlluString sents)) = 2
        andalso Vector.length (ND.tokens (Crp.conlluToDoc (List.nth (sents, 0)))) = 4

      (* PTB + PCFG CKY & Earley *)
      val ptbTrees = Crp.parsePtbCorpus NL.strict (FileIo.readText (fixturePath "ptb_kat.txt"))
      val g = Prs.inducePcfg ptbTrees
      val t0 = hd ptbTrees
      val ckyRes = Prs.parseCky NL.strict g (Prs.treeYield t0)
      val earRes = Prs.parseEarley NL.strict g (Prs.treeYield t0)
      val parseOk =
        List.length ptbTrees = 3
        andalso (case (ckyRes, earRes) of
                   (SOME (tc, pc), SOME (te, pe)) => tc = t0 andalso te = t0 andalso approx (pc, pe, 1e~9)
                 | _ => false)

      (* SacreBLEU, chrF, ROUGE, WER, CER *)
      val bleu = Evl.corpusBleu Evl.defaultBleuOptions [
        (["the", "cat", "sat", "on", "the", "mat"], [["the", "cat", "is", "on", "the", "mat"]])
      ]
      val chrfScore = Evl.chrf Evl.defaultChrfOptions [("the cat sat", ["the cat sat"])]
      val rL = Evl.rouge Evl.RougeL {hyp = ["a", "b", "c", "d"], refs = [["a", "c", "d"]]}
      val w = Evl.wer {ref = ["the", "cat", "sat"], hyp = ["the", "dog", "sat"]}
      val c = Evl.cer {ref = "kitten", hyp = "sitting"}
      val evalOk =
        #score bleu > 0.35 andalso #score bleu < 0.75
        andalso chrfScore > 0.99
        andalso approx (#f1 rL, 6.0 / 7.0, 1e~9)
        andalso approx (#rate w, 1.0 / 3.0, 1e~9)
        andalso approx (#rate c, 3.0 / 6.0, 1e~9)

      (* POS/NER sequence labeling *)
      val tagCorpus = [
        (Vector.fromList ["Alice", "visited", "Paris"], Vector.fromList ["B-PER", "O", "B-LOC"]),
        (Vector.fromList ["Bob", "lives", "here"], Vector.fromList ["B-PER", "O", "O"])
      ]
      val perc = Tag.trainPerceptron {epochs = 5, seed = 0w42} tagCorpus
      val crf = Tag.trainCrf {l2 = 0.1, maxIter = 20} tagCorpus
      val predP = Tag.tagPerceptron perc (Vector.fromList ["Alice", "visited", "Paris"])
      val predC = Tag.tagCrf crf (Vector.fromList ["Alice", "visited", "Paris"])
      val spans = Tag.decodeEntities Tag.BIO predC
      val tagOk =
        Vector.sub (predP, 0) = "B-PER"
        andalso Vector.sub (predC, 0) = "B-PER"
        andalso Vector.sub (predC, 2) = "B-LOC"
        andalso spans = [
          {label = "PER", startToken = 0, endToken = 1},
          {label = "LOC", startToken = 2, endToken = 3}
        ]
    in
      if verbose then
        print ("  [nlp] conllu=" ^ Bool.toString conlluOk
          ^ " parse=" ^ Bool.toString parseOk
          ^ " eval=" ^ Bool.toString evalOk
          ^ " tag=" ^ Bool.toString tagOk ^ "\n")
      else ();
      if conlluOk andalso parseOk andalso evalOk andalso tagOk then
        (true, "CoNLL-U v2 + PTB/PCFG CKY & Earley + SacreBLEU/chrF/ROUGE/WER/CER + Perceptron/CRF NER PASS")
      else
        (false, "nlp KAT failed: conllu=" ^ Bool.toString conlluOk
          ^ " parse=" ^ Bool.toString parseOk
          ^ " eval=" ^ Bool.toString evalOk ^ " tag=" ^ Bool.toString tagOk)
    end

  (* 1.8 Speech: Whisper 80/128 log-Mel, mini-Whisper GGUF, Klatt formants, SRT/VTT *)
  fun checkTier1Speech (verbose : bool) : bool * string =
    let
      val lmJson = Json.decode (FileIo.readText (fixturePath "speech_logmel_kat.json"))
      val sr = jsonIntOr (lmJson, "sampleRate", 16000)
      val frames = jsonIntOr (lmJson, "frames", 8000)
      val audio = mkSineAudio (440.0, 880.0, Real.fromInt frames / Real.fromInt sr, sr)

      fun checkMel (key : string, nMels : int) : bool =
        let
          val melT = SF.whisperLogMel {nMels = nMels} audio
          val vals = tensorF32ToRealList melT
          val cols = 3000
          val obj = Option.valOf (Json.member (key, lmJson))
          val mn = List.foldl Real.min 1.0e30 vals
          val mx = List.foldl Real.max ~1.0e30 vals
          val mean = List.foldl op+ 0.0 vals / Real.fromInt (List.length vals)
          val vec = Vector.fromList vals
          val ptsOk =
            case Json.member ("samples", obj) of
              SOME (Json.Array items) =>
                List.all (fn item =>
                  let
                    val m = jsonIntOr (item, "m", 0)
                    val t = jsonIntOr (item, "t", 0)
                    val v = jsonRealOr (item, "v", 0.0)
                  in
                    approx (Vector.sub (vec, m * cols + t), v, 1.0e~4)
                  end) items
            | _ => false
        in
          Tensor.shape melT = [nMels, cols]
          andalso approx (mn, jsonRealOr (obj, "min", 0.0), 1.0e~4)
          andalso approx (mx, jsonRealOr (obj, "max", 0.0), 1.0e~4)
          andalso approx (mean, jsonRealOr (obj, "mean", 0.0), 1.0e~4)
          andalso ptsOk
        end

      val mel80Ok = checkMel ("mel80", 80)
      val mel128Ok = checkMel ("mel128", 128)

      (* Synthetic mini-Whisper GGUF v3 forward/decode *)
      val wm = SW.loadGgufFile (fixturePath "mini_whisper_kat.gguf")
      val wLang = SW.detectLanguage wm audio
      val wTr = SW.transcribe wm SW.defaultOptions audio
      val wSegs = STr.segments wTr
      val whisperOk =
        #language wLang = "en"
        andalso STr.fullText wTr = "hello world"
        andalso List.length wSegs = 2

      (* Klatt vowel F1/F2/F3 formant peaks *)
      val voice : Tts.voice_params = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = 0.65,
        pitchRange = 0.3, breathiness = 0.01, roughness = 0.0
      }
      fun steadyFrame (a : Audio.t, winLen : int) : real vector =
        let
          val n = Audio.frameCount a
          val st = Int.max (1, (n - winLen) div 2)
        in
          Vector.tabulate (winLen, fn i =>
            Audio.getSampleF64 (a, st + i, 0) - 0.95 * Audio.getSampleF64 (a, st + i - 1, 0))
        end
      fun hasFmt (fmts : {freqHz : real, bandwidthHz : real} list, lo : real, hi : real) : real option =
        Option.map #freqHz (List.find (fn f => #freqHz f >= lo andalso #freqHz f <= hi) fmts)
      val fmtI = SF.formants {sampleRate = 16000, order = 12}
        (steadyFrame (Tts.synthesizeKlattPhonemes voice (SPh.parseIpa "i"), 640))
      val fmtA = SF.formants {sampleRate = 16000, order = 12}
        (steadyFrame (Tts.synthesizeKlattPhonemes voice (SPh.parseIpa "\201\145"), 640))
      val fmtU = SF.formants {sampleRate = 16000, order = 12}
        (steadyFrame (Tts.synthesizeKlattPhonemes voice (SPh.parseIpa "u"), 640))
      val f2I = hasFmt (fmtI, 1850.0, 2650.0)
      val f2A = hasFmt (fmtA, 920.0, 1380.0)
      val f2U = hasFmt (fmtU, 650.0, 1150.0)
      val klattOk =
        isSome (hasFmt (fmtI, 180.0, 420.0))
        andalso isSome (hasFmt (fmtI, 2650.0, 3300.0))
        andalso isSome (hasFmt (fmtA, 580.0, 920.0))
        andalso isSome (hasFmt (fmtU, 200.0, 450.0))
        andalso (case (f2I, f2A, f2U) of (SOME xI, SOME xA, SOME xU) => xI > xA andalso xA > xU | _ => false)

      (* SRT / WebVTT round-trip *)
      val srtTr = STr.fromSrtFile (fixturePath "subtitles_kat.srt")
      val vttTr = STr.fromVttFile (fixturePath "subtitles_kat.vtt")
      val srtRt = STr.fromSrtString (STr.toSrtString srtTr)
      val vttRt = STr.fromVttString (STr.toVttString vttTr)
      val subOk =
        STr.fullText srtRt = "Hello world Pure SML speech"
        andalso STr.fullText vttRt = "Hello world Pure SML speech"
        andalso STr.language vttRt = SOME "en"
        andalso #speaker (hd (STr.segments vttRt)) = SOME "Alice"
    in
      if verbose then
        print ("  [speech] mel80=" ^ Bool.toString mel80Ok
          ^ " mel128=" ^ Bool.toString mel128Ok
          ^ " whisper=" ^ Bool.toString whisperOk
          ^ " klatt=" ^ Bool.toString klattOk
          ^ " sub=" ^ Bool.toString subOk ^ "\n")
      else ();
      if mel80Ok andalso mel128Ok andalso whisperOk andalso klattOk andalso subOk then
        (true, "Whisper 80/128 log-Mel + mini-Whisper GGUF + Klatt F1/F2/F3 + SRT/VTT round-trip PASS")
      else
        (false, "speech KAT failed: mel80=" ^ Bool.toString mel80Ok
          ^ " mel128=" ^ Bool.toString mel128Ok
          ^ " whisper=" ^ Bool.toString whisperOk
          ^ " klatt=" ^ Bool.toString klattOk
          ^ " sub=" ^ Bool.toString subOk)
    end

  (* ======================================================================
     TIER 2: ALWAYS-ON HOST LIVE ORACLES
     ====================================================================== *)

  val libstemmerPath = "/usr/lib/x86_64-linux-gnu/libstemmer.so.0d"
  val libhunspellPath = "/usr/lib/x86_64-linux-gnu/libhunspell-1.7.so.0"
  val hunspellEnAff = "/usr/share/hunspell/en_US.aff"
  val hunspellEnDic = "/usr/share/hunspell/en_US.dic"

  (* 2.1 libstemmer0d (2.2.0) across all 29 Snowball languages *)
  fun oracleLibstemmer (dir : string, pyBin : string, verbose : bool) : bool * string =
    if not (exists libstemmerPath) then
      (false, "missing host library: " ^ libstemmerPath)
    else
      let
        val katRows = parseTsvRows (fixturePath "stemmer_snowball_kat.tsv")
        val inPath = OS.Path.concat (dir, "stemmer_in.tsv")
        val inLines = List.map (fn cols => String.concatWith "\t" (List.take (cols, 2))) katRows
        val () = FileIo.writeText (inPath, String.concatWith "\n" inLines ^ "\n")
        val pyScript = String.concat [
          "import ctypes, sys\n",
          "lib = ctypes.CDLL(sys.argv[1])\n",
          "lib.sb_stemmer_new.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n",
          "lib.sb_stemmer_new.restype = ctypes.c_void_p\n",
          "lib.sb_stemmer_delete.argtypes = [ctypes.c_void_p]\n",
          "lib.sb_stemmer_stem.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]\n",
          "lib.sb_stemmer_stem.restype = ctypes.POINTER(ctypes.c_ubyte)\n",
          "lib.sb_stemmer_length.argtypes = [ctypes.c_void_p]\n",
          "lib.sb_stemmer_length.restype = ctypes.c_int\n",
          "cache = {}\n",
          "for line in open(sys.argv[2], encoding='utf-8'):\n",
          "  lang, word = line.rstrip('\\n').split('\\t')\n",
          "  if lang not in cache:\n",
          "    cache[lang] = lib.sb_stemmer_new(lang.encode('ascii'), b'UTF_8')\n",
          "  st = cache[lang]\n",
          "  wb = word.encode('utf-8')\n",
          "  p = lib.sb_stemmer_stem(st, wb, len(wb))\n",
          "  n = lib.sb_stemmer_length(st)\n",
          "  print(lang + '\\t' + word + '\\t' + bytes(p[:n]).decode('utf-8'))\n",
          "for st in cache.values(): lib.sb_stemmer_delete(st)\n"
        ]
        val pyPath = OS.Path.concat (dir, "run_stemmer.py")
        val () = FileIo.writeText (pyPath, pyScript)
        val (ok, out, err) = runShellCapture (dir, "libstemmer",
          shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote libstemmerPath ^ " " ^ shQuote inPath)
      in
        if not ok then (false, "libstemmer ctypes failed: " ^ trim err)
        else
          let
            val outLines = List.filter (fn s => trim s <> "") (String.fields (fn c => c = #"\n") out)
            val checked = ref 0
            val errs = ref ([] : string list)
            val () = List.app (fn ln =>
              case splitTabs (stripCr ln) of
                [langStr, word, oracleStem] =>
                  (case St.fromBcp47 langStr of
                     SOME lang =>
                       let
                         val () = checked := !checked + 1
                         val runeStem = St.stem lang word
                       in
                         if runeStem = oracleStem then ()
                         else errs := (langStr ^ "(" ^ word ^ "): rune=" ^ runeStem ^ " oracle=" ^ oracleStem) :: !errs
                       end
                   | NONE => errs := ("unknown lang: " ^ langStr) :: !errs)
              | _ => errs := "bad oracle line" :: !errs) outLines
          in
            if verbose then print ("  [tier2/libstemmer] compared=" ^ Int.toString (!checked) ^ "\n") else ();
            if null (!errs) andalso !checked >= 140 then
              (true, "live libstemmer0d (2.2.0) matches Rune word-for-word on "
                ^ Int.toString (!checked) ^ " words across 29 languages")
            else
              (false, String.concatWith "; " (List.rev (!errs)))
          end
      end

  (* 2.2 libhunspell-1.7-0 (1.7.2) + /usr/share/hunspell/en_US.{aff,dic} *)
  fun oracleLibhunspell (dir : string, pyBin : string, verbose : bool) : bool * string =
    if not (exists libhunspellPath andalso exists hunspellEnAff andalso exists hunspellEnDic) then
      (false, "missing libhunspell or en_US.{aff,dic}")
    else
      let
        val testWords = [
          "hello", "running", "cats", "unhappiness", "replaying",
          "xyzzyq", "teh", "recieve", "21st", "12th"
        ]
        val pyScript = String.concat [
          "import ctypes, json, sys\n",
          "h = ctypes.CDLL(sys.argv[1])\n",
          "h.Hunspell_create.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n",
          "h.Hunspell_create.restype = ctypes.c_void_p\n",
          "h.Hunspell_destroy.argtypes = [ctypes.c_void_p]\n",
          "h.Hunspell_spell.argtypes = [ctypes.c_void_p, ctypes.c_char_p]\n",
          "h.Hunspell_spell.restype = ctypes.c_int\n",
          "h.Hunspell_suggest.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.POINTER(ctypes.c_char_p)), ctypes.c_char_p]\n",
          "h.Hunspell_suggest.restype = ctypes.c_int\n",
          "h.Hunspell_stem.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.POINTER(ctypes.c_char_p)), ctypes.c_char_p]\n",
          "h.Hunspell_stem.restype = ctypes.c_int\n",
          "h.Hunspell_free_list.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.POINTER(ctypes.c_char_p)), ctypes.c_int]\n",
          "hs = h.Hunspell_create(sys.argv[2].encode('utf-8'), sys.argv[3].encode('utf-8'))\n",
          "out = {}\n",
          "for w in sys.argv[4:]:\n",
          "  wb = w.encode('utf-8')\n",
          "  sp = bool(h.Hunspell_spell(hs, wb))\n",
          "  sl = ctypes.POINTER(ctypes.c_char_p)()\n",
          "  ns = h.Hunspell_stem(hs, ctypes.byref(sl), wb)\n",
          "  stems = [sl[i].decode('utf-8', 'replace') for i in range(ns)]\n",
          "  h.Hunspell_free_list(hs, ctypes.byref(sl), ns)\n",
          "  sgl = ctypes.POINTER(ctypes.c_char_p)()\n",
          "  ng = h.Hunspell_suggest(hs, ctypes.byref(sgl), wb)\n",
          "  sugs = [sgl[i].decode('utf-8', 'replace') for i in range(ng)]\n",
          "  h.Hunspell_free_list(hs, ctypes.byref(sgl), ng)\n",
          "  out[w] = {'spell': sp, 'stems': stems, 'sugs': sugs[:8]}\n",
          "h.Hunspell_destroy(hs)\n",
          "print(json.dumps(out))\n"
        ]
        val pyPath = OS.Path.concat (dir, "run_hunspell.py")
        val () = FileIo.writeText (pyPath, pyScript)
        val cmd = String.concatWith " "
          ([shQuote pyBin, shQuote pyPath, shQuote libhunspellPath,
            shQuote hunspellEnAff, shQuote hunspellEnDic] @ List.map shQuote testWords)
        val (ok, out, err) = runShellCapture (dir, "libhunspell", cmd)
      in
        if not ok then (false, "libhunspell ctypes failed: " ^ trim err)
        else
          let
            val jv = Json.decode (trim out)
            val dict = Hu.loadFiles {
              limits = NL.defaults,
              affPath = hunspellEnAff,
              dicPath = hunspellEnDic
            }
            val errs = ref ([] : string list)
            fun jsonBoolOr (obj, k) =
              case Json.member (k, obj) of SOME (Json.Bool b) => b | _ => false
            fun jsonStrList (obj, k) =
              case Json.member (k, obj) of
                SOME (Json.Array xs) => List.mapPartial (fn Json.String s => SOME s | _ => NONE) xs
              | _ => []
            val () = List.app (fn w =>
              let
                val obj = Option.valOf (Json.member (w, jv))
                val oSpell = jsonBoolOr (obj, "spell")
                val oStems = jsonStrList (obj, "stems")
                val oSugs = jsonStrList (obj, "sugs")
                val rSpell = Hu.check dict w
                val rStems = Hu.stem dict w
                val rSugs = Hu.suggest dict {maxSuggestions = 8} w
              in
                if rSpell <> oSpell then
                  errs := ("check(" ^ w ^ "): rune=" ^ Bool.toString rSpell
                    ^ " oracle=" ^ Bool.toString oSpell) :: !errs
                else ();
                if oSpell andalso not (null oStems) then
                  if List.exists (fn s => List.exists (fn rs => rs = s) rStems) oStems then ()
                  else errs := ("stem(" ^ w ^ ") missing overlap") :: !errs
                else ();
                if not oSpell andalso not (null oSugs) then
                  let val top1 = hd oSugs
                  in
                    if List.exists (fn s => s = top1) rSugs then ()
                    else errs := ("suggest(" ^ w ^ ") missing top oracle suggestion '" ^ top1 ^ "'") :: !errs
                  end
                else ()
              end) testWords
          in
            if verbose then print ("  [tier2/libhunspell] checked=" ^ Int.toString (List.length testWords) ^ "\n") else ();
            if null (!errs) then
              (true, "live libhunspell-1.7-0 + en_US.{aff,dic} check/stem/suggest parity on "
                ^ Int.toString (List.length testWords) ^ " words PASS")
            else
              (false, String.concatWith "; " (List.rev (!errs)))
          end
      end

  (* 2.3 Python unicodedata NFKC/NFKD differential check *)
  fun oraclePyUnicode (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      val inputs = [
        "caf\195\169",
        "e\204\129\239\172\129",
        "\226\132\171",
        "\239\188\161\239\188\162\239\188\163",
        "\226\145\160\194\178\194\189",
        "\237\149\156\234\184\128",
        "\224\164\149\224\164\188",
        "\239\183\186"
      ]
      val inPath = OS.Path.concat (dir, "unicode_in.txt")
      val () = FileIo.writeText (inPath, String.concatWith "\n" inputs ^ "\n")
      val pyScript = String.concat [
        "import json, sys, unicodedata\n",
        "rows = []\n",
        "for ln in open(sys.argv[1], encoding='utf-8'):\n",
        "  s = ln.rstrip('\\n')\n",
        "  rows.append({'nfkc': unicodedata.normalize('NFKC', s), 'nfkd': unicodedata.normalize('NFKD', s)})\n",
        "print(json.dumps(rows))\n"
      ]
      val pyPath = OS.Path.concat (dir, "run_unicode.py")
      val () = FileIo.writeText (pyPath, pyScript)
      val (ok, out, err) = runShellCapture (dir, "py_unicode",
        shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote inPath)
    in
      if not ok then (false, "python unicodedata failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val arr = case jv of Json.Array xs => xs | _ => []
          val errs = ref ([] : string list)
          val () = ListPair.app (fn (inp, obj) =>
            let
              val expKc = jsonStrOr (obj, "nfkc", "")
              val expKd = jsonStrOr (obj, "nfkd", "")
              val gotKc = Normalize.nfkc inp
              val gotKd = Normalize.nfkd inp
            in
              if gotKc = expKc andalso gotKd = expKd then ()
              else errs := ("mismatch for input") :: !errs
            end) (inputs, arr)
        in
          if verbose then print ("  [tier2/python-unicode] checked=" ^ Int.toString (List.length inputs) ^ "\n") else ();
          if List.length arr = List.length inputs andalso null (!errs) then
            (true, "live python3 unicodedata NFKC/NFKD parity on " ^ Int.toString (List.length inputs) ^ " vectors PASS")
          else
            (false, "python unicodedata mismatch")
        end
    end

  (* 2.4 Python numpy/scipy FFT/STFT/Whisper log-Mel/MFCC/LPC differential check *)
  fun oraclePySpeech (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      val audio = mkSineAudio (330.0, 770.0, 0.25, 16000)
      val samples = List.tabulate (Audio.frameCount audio, fn i => Audio.getSampleF64 (audio, i, 0))
      val fftIn = List.tabulate (13, fn i =>
        {re = Math.cos (0.3 * Real.fromInt i), im = Math.sin (0.2 * Real.fromInt i)})
      val fftOut = Vector.foldr op:: [] (Tensor.toVector (Fft.fft (Tensor.fromList TensorDtype.c128 ([13], fftIn))))
      val rfftOut = Vector.foldr op:: [] (Tensor.toVector (Fft.rfft (Tensor.fromList TensorDtype.f64 ([16], List.take (samples, 16)))))
      val stftOut = Vector.foldr op:: [] (Tensor.toVector (SF.stft {
        nFft = 256, hopLength = 64, winLength = 256, window = SF.Hann, center = true
      } audio))
      val mel80 = tensorF32ToRealList (SF.whisperLogMel {nMels = 80} audio)
      val mfccT = SF.mfcc {
        nMels = 40, nMfcc = 13, nFft = 256, hopLength = 128,
        scale = SF.Slaney, lifter = 0.0, deltas = false, cmvn = false
      } audio
      val mfccVals = Tensor.toList mfccT
      val lpcFrame = Vector.tabulate (64, fn i => List.nth (samples, i))
      val {coeffs = lpcCoeffs, gain = lpcGain} = SF.lpc {order = 6} lpcFrame

      val dataPath = OS.Path.concat (dir, "speech_oracle.json")
      fun cListToStr xs = String.concatWith " " (List.map (fn {re, im} => fmtSci re ^ " " ^ fmtSci im) xs)
      fun rListToStr xs = String.concatWith " " (List.map fmtSci xs)
      val () = FileIo.writeText (dataPath, String.concat [
        "samples|", rListToStr samples, "\n",
        "fft_in|", cListToStr fftIn, "\n",
        "fft_out|", cListToStr fftOut, "\n",
        "rfft_out|", cListToStr rfftOut, "\n",
        "stft_out|", cListToStr stftOut, "\n",
        "mel80_probe|", fmtSci (List.nth (mel80, 5 * 3000 + 7)), " ",
          fmtSci (List.nth (mel80, 25 * 3000 + 15)), " ",
          fmtSci (List.nth (mel80, 79 * 3000 + 2999)), "\n",
        "mfcc|", rListToStr mfccVals, "\n",
        "lpc|", rListToStr (vecToList lpcCoeffs), " ", fmtSci lpcGain, "\n"
      ])

      val pyScript = String.concat [
        "import math, sys, numpy as np\n",
        "from scipy.linalg import solve_toeplitz\n",
        "from scipy.fft import dct\n",
        "d = {}\n",
        "for ln in open(sys.argv[1]):\n",
        "  k, v = ln.strip().split('|')\n",
        "  d[k] = [float(x) for x in v.split()]\n",
        "samples = np.array(d['samples'], dtype=np.float64)\n",
        "def to_c(arr):\n",
        "  a = np.array(arr, dtype=np.float64)\n",
        "  return a[0::2] + 1j * a[1::2]\n",
        "assert np.allclose(to_c(d['fft_out']), np.fft.fft(to_c(d['fft_in'])), rtol=1e-10, atol=1e-10)\n",
        "assert np.allclose(to_c(d['rfft_out']), np.fft.rfft(samples[:16]), rtol=1e-10, atol=1e-10)\n",
        "win256 = 0.5 * (1.0 - np.cos(2.0 * np.pi * np.arange(256) / 256))\n",
        "pad256 = np.pad(samples, (128, 128), mode='reflect')\n",
        "fr256 = np.lib.stride_tricks.sliding_window_view(pad256, 256)[::64]\n",
        "stft_ref = np.fft.rfft(fr256 * win256, axis=1).T\n",
        "assert np.allclose(to_c(d['stft_out']).reshape(stft_ref.shape), stft_ref, rtol=1e-9, atol=1e-9)\n",
        "def slaney_fb(sr, n_fft, n_mels, fmin, fmax):\n",
        "  f_sp = 200.0 / 3.0; min_lh = 1000.0; min_lm = min_lh / f_sp; ls = math.log(6.4) / 27.0\n",
        "  h2m = lambda f: min_lm + math.log(f / min_lh) / ls if f >= min_lh else f / f_sp\n",
        "  m2h = lambda m: min_lh * math.exp(ls * (m - min_lm)) if m >= min_lm else f_sp * m\n",
        "  nb = n_fft // 2 + 1; freqs = np.linspace(0, sr / 2.0, nb)\n",
        "  hzs = np.array([m2h(float(m)) for m in np.linspace(h2m(fmin), h2m(fmax), n_mels + 2)])\n",
        "  fb = np.zeros((n_mels, nb))\n",
        "  for i in range(n_mels):\n",
        "    lo, mid, hi = hzs[i], hzs[i+1], hzs[i+2]\n",
        "    fb[i] = np.maximum(0.0, np.minimum((freqs - lo)/(mid - lo), (hi - freqs)/(hi - mid))) * (2.0/(hi - lo))\n",
        "  return fb\n",
        "pa = np.zeros(480000); pa[:len(samples)] = samples\n",
        "pw = np.pad(pa, (200, 200), mode='reflect')\n",
        "w400 = 0.5 * (1.0 - np.cos(2.0 * np.pi * np.arange(400) / 400))\n",
        "sp400 = np.fft.rfft(np.lib.stride_tricks.sliding_window_view(pw, 400)[::160][:3000] * w400, axis=1)\n",
        "ms = np.maximum(slaney_fb(16000, 400, 80, 0.0, 8000.0) @ (sp400.real**2 + sp400.imag**2).T, 1e-10)\n",
        "ls_m = np.log10(ms); ls_m = ((np.maximum(ls_m, ls_m.max() - 8.0) + 4.0) / 4.0).astype(np.float32)\n",
        "assert np.allclose(d['mel80_probe'], [float(ls_m[5,7]), float(ls_m[25,15]), float(ls_m[79,2999])], rtol=1e-4, atol=1e-4)\n",
        "fr_m = np.lib.stride_tricks.sliding_window_view(pad256, 256)[::128]\n",
        "sp_m = np.fft.rfft(fr_m * win256, axis=1)\n",
        "fb40 = slaney_fb(16000, 256, 40, 0.0, 8000.0)\n",
        "lm40 = np.log(np.maximum(fb40 @ (sp_m.real**2 + sp_m.imag**2).T, 1e-10))\n",
        "mfcc_ref = dct(lm40, type=2, axis=0, norm='ortho')[:13]\n",
        "assert np.allclose(np.array(d['mfcc']).reshape(mfcc_ref.shape), mfcc_ref, rtol=1e-8, atol=1e-8)\n",
        "x = samples[:64]\n",
        "r = np.array([np.dot(x[:64-k], x[k:]) for k in range(7)])\n",
        "a = solve_toeplitz(r[:6], -r[1:])\n",
        "g = math.sqrt(max(0.0, r[0] + np.dot(a, r[1:])))\n",
        "assert np.allclose(d['lpc'], list(a) + [g], rtol=1e-8, atol=1e-8)\n",
        "print('PY_SPEECH_OK')\n"
      ]
      val pyPath = OS.Path.concat (dir, "run_speech.py")
      val () = FileIo.writeText (pyPath, pyScript)
      val (ok, out, err) = runShellCapture (dir, "py_speech",
        shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
    in
      if verbose then print ("  [tier2/python-speech] ok=" ^ Bool.toString ok ^ "\n") else ();
      if ok andalso trim out = "PY_SPEECH_OK" then
        (true, "live numpy/scipy FFT/RFFT/STFT/Whisper log-Mel/MFCC/Levinson-Durbin LPC parity PASS")
      else
        (false, "python-speech oracle failed: " ^ trim (err ^ " " ^ out))
    end

  (* 2.5 Python sklearn TF-IDF, MultinomialNB, F1/confusion/kappa differential check *)
  fun oraclePySklearn (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      val trainDocs = [
        (["apple", "banana", "sweet", "fruit"], "fruit"),
        (["orange", "banana", "fresh", "sweet"], "fruit"),
        (["carrot", "spinach", "green", "fresh"], "veg"),
        (["broccoli", "green", "carrot", "leaf"], "veg")
      ]
      val tokDocs = List.map #1 trainDocs
      val (_, csr) = Stats.fitTransformTfidf Stats.defaultTfidfOptions tokDocs
      val denseTfidf = List.concat (List.map vecToList (vecToList (Stats.csrToDense csr)))
      val nb = Txt.trainNaiveBayes Txt.defaultNbOptions trainDocs
      val nbPred = Txt.predictNaiveBayes nb ["banana", "sweet", "fresh"]
      val goldLbls = ["a", "a", "b", "c", "b", "c", "a"]
      val predLbls = ["a", "b", "b", "c", "b", "a", "a"]
      val rep = Evl.classificationMetrics {gold = goldLbls, pred = predLbls}

      val pFruit = case List.find (fn (l, _) => l = "fruit") (#probs nbPred) of SOME (_, p) => p | NONE => 0.0
      val pVeg = case List.find (fn (l, _) => l = "veg") (#probs nbPred) of SOME (_, p) => p | NONE => 0.0

      val dataPath = OS.Path.concat (dir, "sklearn_in.json")
      val jsonIn = String.concat [
        "{\"tfidf\":[", String.concatWith "," (List.map fmtSci denseTfidf), "],",
        "\"nb_probs\":[", fmtSci pFruit, ",", fmtSci pVeg, "],",
        "\"acc\":", fmtSci (#accuracy rep), ",",
        "\"macro_f1\":", fmtSci (#macroF1 rep), ",",
        "\"micro_f1\":", fmtSci (#microF1 rep), ",",
        "\"kappa\":", fmtSci (#kappa rep), "}"
      ]
      val () = FileIo.writeText (dataPath, jsonIn)

      val pyScript = String.concat [
        "import json, sys, numpy as np\n",
        "from sklearn.feature_extraction.text import TfidfVectorizer\n",
        "from sklearn.naive_bayes import MultinomialNB\n",
        "from sklearn.preprocessing import LabelEncoder\n",
        "from sklearn.metrics import accuracy_score, f1_score, cohen_kappa_score\n",
        "from sklearn.feature_extraction.text import CountVectorizer\n",
        "d = json.load(open(sys.argv[1]))\n",
        "docs = ['apple banana sweet fruit', 'orange banana fresh sweet', 'carrot spinach green fresh', 'broccoli green carrot leaf']\n",
        "lbls = ['fruit', 'fruit', 'veg', 'veg']\n",
        "tv = TfidfVectorizer(lowercase=False, smooth_idf=True, norm='l2')\n",
        "X_tfidf = tv.fit_transform(docs).toarray()\n",
        "assert np.allclose(np.array(d['tfidf']).reshape(X_tfidf.shape), X_tfidf, rtol=1e-9, atol=1e-9)\n",
        "cv = CountVectorizer(lowercase=False)\n",
        "X_cnt = cv.fit_transform(docs)\n",
        "nb = MultinomialNB(alpha=1.0, fit_prior=True)\n",
        "nb.fit(X_cnt, lbls)\n",
        "probs = nb.predict_proba(cv.transform(['banana sweet fresh']))[0]\n",
        "assert np.allclose(d['nb_probs'], probs, rtol=1e-9, atol=1e-9)\n",
        "gold = ['a', 'a', 'b', 'c', 'b', 'c', 'a']\n",
        "pred = ['a', 'b', 'b', 'c', 'b', 'a', 'a']\n",
        "assert abs(d['acc'] - accuracy_score(gold, pred)) < 1e-9\n",
        "assert abs(d['macro_f1'] - f1_score(gold, pred, average='macro')) < 1e-9\n",
        "assert abs(d['micro_f1'] - f1_score(gold, pred, average='micro')) < 1e-9\n",
        "assert abs(d['kappa'] - cohen_kappa_score(gold, pred)) < 1e-9\n",
        "print('PY_SKLEARN_OK')\n"
      ]
      val pyPath = OS.Path.concat (dir, "run_sklearn.py")
      val () = FileIo.writeText (pyPath, pyScript)
      val (ok, out, err) = runShellCapture (dir, "py_sklearn",
        shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
    in
      if verbose then print ("  [tier2/python-sklearn] ok=" ^ Bool.toString ok ^ "\n") else ();
      if ok andalso trim out = "PY_SKLEARN_OK" then
        (true, "live sklearn TfidfVectorizer / MultinomialNB / accuracy / macro-micro F1 / kappa parity PASS")
      else
        (false, "python-sklearn oracle failed: " ^ trim (err ^ " " ^ out))
    end

  (* ======================================================================
     TIER 3: OPTIONAL AUTO-DETECTED TOOLS & EXTERNAL CORPUS/MODEL HOOKS
     ====================================================================== *)

  fun oracleOptionalTokenizers (dir : string, pyBin : string) : bool * string =
    let
      val hfPath = fixturePath "hf_tokenizer_kat.json"
      val py = "import sys; from tokenizers import Tokenizer; t = Tokenizer.from_file(sys.argv[1]); print(' '.join(map(str, t.encode('Hello world').ids)))"
      val (ok, out, err) = runShellCapture (dir, "opt_tok",
        shQuote pyBin ^ " -c " ^ shQuote py ^ " " ^ shQuote hfPath)
    in
      if not ok then (false, "tokenizers failed: " ^ trim err)
      else if trim out = "1 21 25 2" then (true, "live HF tokenizers matches IDs [1, 21, 25, 2]")
      else (false, "HF tokenizers mismatch: " ^ trim out)
    end

  fun oracleOptionalTiktoken (dir : string, pyBin : string) : bool * string =
    let
      val py = "import tiktoken, re; enc = tiktoken.get_encoding('cl100k_base'); print('ok')"
      val (ok, out, err) = runShellCapture (dir, "opt_tk", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if ok andalso trim out = "ok" then (true, "live tiktoken detected & verified")
      else (false, "tiktoken failed: " ^ trim err)
    end

  fun oracleOptionalSentencePiece (dir : string, pyBin : string) : bool * string =
    let
      val spPath = fixturePath "sentencepiece_kat.model"
      val py = "import sys, sentencepiece as spm; sp = spm.SentencePieceProcessor(model_file=sys.argv[1]); print(' '.join(sp.encode('hello world testing', out_type=str)))"
      val (ok, out, err) = runShellCapture (dir, "opt_sp",
        shQuote pyBin ^ " -c " ^ shQuote py ^ " " ^ shQuote spPath)
    in
      if ok then (true, "live sentencepiece decoded: " ^ trim out)
      else (false, "sentencepiece failed: " ^ trim err)
    end

  fun oracleOptionalNltk (dir : string, pyBin : string) : bool * string =
    let
      val py = "from nltk.stem.porter import PorterStemmer; print(PorterStemmer().stem('caresses'))"
      val (ok, out, err) = runShellCapture (dir, "opt_nltk", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if ok andalso trim out = St.stem St.Porter1 "caresses" then (true, "live nltk PorterStemmer parity PASS")
      else (false, "nltk failed: " ^ trim err)
    end

  fun oracleOptionalSpacy (dir : string, pyBin : string) : bool * string =
    let
      val py = "import spacy; nlp = spacy.blank('en'); print([t.text for t in nlp('Hello, world!')])"
      val (ok, out, err) = runShellCapture (dir, "opt_spacy", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if ok then (true, "live spacy blank tokenizer: " ^ trim out)
      else (false, "spacy failed: " ^ trim err)
    end

  fun oracleOptionalEspeak (dir : string, bin : string) : bool * string =
    let
      val (ok, out, err) = runShellCapture (dir, "opt_espeak",
        shQuote bin ^ " -q --ipa " ^ shQuote "hello")
    in
      if ok andalso trim out <> "" then (true, "live espeak-ng IPA: " ^ trim out)
      else (false, "espeak-ng failed: " ^ trim err)
    end

  fun oracleOptionalWhisperCli (dir : string, bin : string) : bool * string =
    let
      val (ok, out, err) = runShellCapture (dir, "opt_wcli", shQuote bin ^ " --help")
    in
      if ok orelse trim out <> "" then (true, "live whisper-cli available")
      else (false, "whisper-cli failed: " ^ trim err)
    end

  (* Tier 3 external hooks *)
  fun hookHunspellDir (dirPath : string) : bool * string =
    if not (Sh.isDir dirPath) then (false, "not a directory: " ^ dirPath)
    else
      let
        val affs = ConfHarness.walkFiles {root = dirPath, exts = [".aff"]}
        val loaded = ref 0
        val errs = ref ([] : string list)
        val () = List.app (fn affP =>
          let
            val base = String.substring (affP, 0, String.size affP - 4)
            val dicP = base ^ ".dic"
          in
            if exists dicP then
              let
                val d = Hu.loadFiles {limits = NL.defaults, affPath = affP, dicPath = dicP}
                val _ = Hu.check d "test"
              in
                loaded := !loaded + 1
              end
              handle ex => errs := (affP ^ ": " ^ NE.exnToString ex) :: !errs
            else ()
          end) affs
      in
        if null (!errs) andalso !loaded > 0 then
          (true, "loaded & checked " ^ Int.toString (!loaded) ^ " Hunspell dictionary pairs in " ^ dirPath)
        else if !loaded = 0 then (false, "no .aff/.dic pairs found in " ^ dirPath)
        else (false, String.concatWith "; " (List.rev (!errs)))
      end

  fun hookHfTokenizersDir (dirPath : string) : bool * string =
    if not (Sh.isDir dirPath) then (false, "not a directory: " ^ dirPath)
    else
      let
        val allJson = ConfHarness.walkFiles {root = dirPath, exts = [".json"]}
        val files = List.filter (fn p =>
          let val f = OS.Path.file p
          in
            f = "tokenizer.json"
            orelse (String.isSubstring "tokenizer" f andalso f <> "tokenizer_config.json")
            orelse f = "hf_wordpiece_kat.json"
            orelse f = "hf_unigram_kat.json"
          end) allJson
        val loaded = ref 0
        val errs = ref ([] : string list)
        val () = List.app (fn p =>
          let
            val t = Tok.fromJsonFile NL.defaults p
            val enc = Tok.encode (t, Tok.defaultEncodeOptions) "Hello world!"
            val _ = Tok.decode (t, {skipSpecialTokens = true}) (vecToList (Tok.ids enc))
          in
            loaded := !loaded + 1
          end
          handle ex => errs := (p ^ ": " ^ NE.exnToString ex) :: !errs) files
      in
        if null (!errs) andalso !loaded > 0 then
          (true, "loaded & round-tripped " ^ Int.toString (!loaded) ^ " HF tokenizers in " ^ dirPath)
        else if !loaded = 0 then (false, "no tokenizer.json files found in " ^ dirPath)
        else (false, String.concatWith "; " (List.rev (!errs)))
      end

  fun hookUdCorpusDir (dirPath : string) : bool * string =
    if not (Sh.isDir dirPath) then (false, "not a directory: " ^ dirPath)
    else
      let
        val files = ConfHarness.walkFiles {root = dirPath, exts = [".conllu"]}
        val sentCnt = ref 0
        val errs = ref ([] : string list)
        val () = List.app (fn p =>
          (Crp.streamConlluFile NL.defaults p (fn s =>
            (sentCnt := !sentCnt + 1;
             ignore (Crp.conlluToDoc s))))
          handle ex => errs := (p ^ ": " ^ NE.exnToString ex) :: !errs) files
      in
        if null (!errs) andalso !sentCnt > 0 then
          (true, "streamed " ^ Int.toString (!sentCnt) ^ " CoNLL-U sentences across "
            ^ Int.toString (List.length files) ^ " files")
        else if List.null files then (false, "no .conllu files found in " ^ dirPath)
        else (false, String.concatWith "; " (List.rev (!errs)))
      end

  fun hookWhisperModel (modelPath : string) : bool * string =
    if not (exists modelPath) then (false, "missing whisper model: " ^ modelPath)
    else
      let
        val m = SW.loadGgufFile modelPath
        val audio = mkSineAudio (440.0, 880.0, 0.5, 16000)
        val tr = SW.transcribe m SW.defaultOptions audio
      in
        (true, "loaded Whisper model (" ^ Int.toString (SW.modelVocabSize m)
          ^ " vocab), decoded " ^ Int.toString (List.length (STr.segments tr)) ^ " segments")
      end

  fun hookCmudict (cmuPath : string) : bool * string =
    if not (exists cmuPath) then (false, "missing cmudict: " ^ cmuPath)
    else
      let
        val lex = G2p.loadCmudict cmuPath
        val ok =
          isSome (G2p.lookupLexicon lex "cat")
          andalso isSome (G2p.lookupLexicon lex "knight")
      in
        if ok then (true, "loaded CMUdict from " ^ cmuPath ^ " and verified lookups")
        else (false, "CMUdict missing expected entries")
      end

  (* ======================================================================
     CLI DISPATCH & GROUP REGISTRY
     ====================================================================== *)

  val allGroups : string list = [
    "tier1/unicode",
    "tier1/regex",
    "tier1/tokenizers",
    "tier1/stemmer",
    "tier1/hunspell",
    "tier1/langdetect",
    "tier1/nlp",
    "tier1/speech",
    "tier2/libstemmer",
    "tier2/libhunspell",
    "tier2/python-unicode",
    "tier2/python-speech",
    "tier2/python-sklearn",
    "tier3/tokenizers",
    "tier3/tiktoken",
    "tier3/sentencepiece",
    "tier3/nltk",
    "tier3/spacy",
    "tier3/espeak-ng",
    "tier3/whisper-cli",
    "tier3/hook-hunspell-dir",
    "tier3/hook-hf-tokenizers-dir",
    "tier3/hook-ud-corpus-dir",
    "tier3/hook-whisper-model",
    "tier3/hook-cmudict"
  ]

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external nlpconf [OPTIONS]\n",
      "  --all                   Run all Tier 1 KATs and available Tier 2/3 oracles\n",
      "  --no-oracle             Run Tier 1 offline KATs only; skip Tier 2/3 oracles\n",
      "  --require-oracles       Fail if any Tier 2 live host oracle is absent or fails\n",
      "  --only GROUP            Run only the named group (or group prefix)\n",
      "  --filter SUBSTR         Run only check groups matching SUBSTR\n",
      "  --list                  List available check groups\n",
      "  --max-print N           Cap failure details printed (default 30)\n",
      "  --hunspell-dir DIR      Run Tier 3 Hunspell hook over .aff/.dic pairs in DIR\n",
      "  --hf-tokenizers-dir DIR Run Tier 3 HF tokenizer.json hook over DIR\n",
      "  --ud-corpus-dir DIR     Run Tier 3 UD CoNLL-U hook over DIR\n",
      "  --whisper-model PATH    Run Tier 3 Whisper GGUF/GGML hook on PATH\n",
      "  --cmudict PATH          Run Tier 3 CMUdict lexicon hook on PATH\n",
      "  -v, --verbose           Print verbose per-check diagnostics\n",
      "  -h, --help              Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val helpRef = ref false
      val allRef = ref false
      val hunspellDirRef = ref (NONE : string option)
      val hfTokDirRef = ref (NONE : string option)
      val udDirRef = ref (NONE : string option)
      val whisperPathRef = ref (NONE : string option)
      val cmuPathRef = ref (NONE : string option)
      val badArgRef = ref (NONE : string option)

      fun splitEq (prefix : string, arg : string) : string option =
        if String.isPrefix prefix arg then
          SOME (String.extract (arg, String.size prefix, NONE))
        else NONE

      fun parseArgs [] = ()
        | parseArgs ("--help" :: _) = helpRef := true
        | parseArgs ("-h" :: _) = helpRef := true
        | parseArgs ("--all" :: r) = (allRef := true; parseArgs r)
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--hunspell-dir" :: p :: r) = (hunspellDirRef := SOME p; parseArgs r)
        | parseArgs ("--hf-tokenizers-dir" :: p :: r) = (hfTokDirRef := SOME p; parseArgs r)
        | parseArgs ("--ud-corpus-dir" :: p :: r) = (udDirRef := SOME p; parseArgs r)
        | parseArgs ("--whisper-model" :: p :: r) = (whisperPathRef := SOME p; parseArgs r)
        | parseArgs ("--cmudict" :: p :: r) = (cmuPathRef := SOME p; parseArgs r)
        | parseArgs (a :: r) =
            (case splitEq ("--only=", a) of
               SOME g => (onlyRef := SOME g; parseArgs r)
             | NONE =>
                 (case splitEq ("--hunspell-dir=", a) of
                    SOME p => (hunspellDirRef := SOME p; parseArgs r)
                  | NONE =>
                      (case splitEq ("--hf-tokenizers-dir=", a) of
                         SOME p => (hfTokDirRef := SOME p; parseArgs r)
                       | NONE =>
                           (case splitEq ("--ud-corpus-dir=", a) of
                              SOME p => (udDirRef := SOME p; parseArgs r)
                            | NONE =>
                                (case splitEq ("--whisper-model=", a) of
                                   SOME p => (whisperPathRef := SOME p; parseArgs r)
                                 | NONE =>
                                     (case splitEq ("--cmudict=", a) of
                                        SOME p => (cmuPathRef := SOME p; parseArgs r)
                                      | NONE => badArgRef := SOME a))))))
      val () = parseArgs (#rest opts)
    in
      case !badArgRef of
        SOME bad =>
          (print ("Unknown or incomplete option: " ^ bad ^ "\n");
           printUsage ();
           OS.Process.exit OS.Process.failure)
      | NONE =>
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
      else
        ConfHarness.withTempDir "nlpconf" (fn dir =>
          let
            val maxPrint =
              if List.exists (fn a => a = "--max-print" orelse String.isPrefix "--max-print=" a) args
              then #maxPrint opts
              else 30
            val tally = ConfHarness.newTally {suite = "nlpconf", maxPrint = maxPrint}
            val reqSkips = ref 0
            val verbose = #verbose opts

            fun wantGroup (name : string) : bool =
              let
                val onlyOk =
                  case !onlyRef of
                    NONE => true
                  | SOME g => g = name orelse String.isPrefix (g ^ "/") name
              in
                onlyOk andalso ConfHarness.matchesFilter (opts, name)
              end

            fun exnMsg (NE.Error info) = NE.format info
              | exnMsg (SE.Error info) = SE.format info
              | exnMsg ex = General.exnMessage ex

            fun runTier1 (name : string, f : bool -> bool * string) =
              if not (wantGroup name) then ()
              else
                let
                  val (ok, msg) = (f verbose handle ex => (false, "exception: " ^ exnMsg ex))
                in
                  if ok then
                    (ConfHarness.recordPass (tally, name);
                     print ("PASS nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                  else
                    (ConfHarness.recordFail (tally, name, msg);
                     print ("FAIL nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                end

            val pyBinOpt = if !noOracle then NONE else whichTool (dir, "python3")

            fun runTier2 (name : string, reqPkgs : string list,
                          runner : string * string * bool -> bool * string) =
              if not (wantGroup name) then ()
              else if !noOracle then
                (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                 print ("SKIP nlpconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
              else
                case pyBinOpt of
                  NONE =>
                    if !reqOracles then
                      (reqSkips := !reqSkips + 1;
                       ConfHarness.recordFail (tally, name, "required oracle absent: python3");
                       print ("FAIL nlpconf [" ^ name ^ "]: required oracle absent: python3\n"))
                    else
                      (ConfHarness.recordSkip (tally, name, "python3 absent");
                       print ("SKIP nlpconf [" ^ name ^ "]: python3 absent\n"))
                | SOME pyBin =>
                    let
                      val missing = List.filter (fn p => not (checkPythonPkg (dir, pyBin, p))) reqPkgs
                    in
                      if not (null missing) then
                        let val mStr = String.concatWith ", " missing
                        in
                          if !reqOracles then
                            (reqSkips := !reqSkips + 1;
                             ConfHarness.recordFail (tally, name, "required python3 pkg absent: " ^ mStr);
                             print ("FAIL nlpconf [" ^ name ^ "]: required python3 pkg absent: " ^ mStr ^ "\n"))
                          else
                            (ConfHarness.recordSkip (tally, name, "python3 pkg absent: " ^ mStr);
                             print ("SKIP nlpconf [" ^ name ^ "]: python3 pkg absent: " ^ mStr ^ "\n"))
                        end
                      else
                        let
                          val (ok, msg) = (runner (dir, pyBin, verbose) handle ex => (false, "exception: " ^ exnMsg ex))
                        in
                          if ok then
                            (ConfHarness.recordPass (tally, name);
                             print ("PASS nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                          else
                            (ConfHarness.recordFail (tally, name, msg);
                             print ("FAIL nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                        end
                    end

            fun runTier3Py (name : string, pkg : string, runner : string * string -> bool * string) =
              if not (wantGroup name) then ()
              else if !noOracle then
                (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                 print ("SKIP nlpconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
              else
                let val explicit = (!onlyRef = SOME name)
                in
                  case pyBinOpt of
                    NONE =>
                      if explicit then
                        (ConfHarness.recordFail (tally, name, "requested optional tool absent: python3/" ^ pkg);
                         print ("FAIL nlpconf [" ^ name ^ "]: requested optional tool absent: python3/" ^ pkg ^ "\n"))
                      else
                        (ConfHarness.recordSkip (tally, name, "[optional oracle absent: python3/" ^ pkg ^ "]");
                         print ("SKIP nlpconf [" ^ name ^ "]: [optional oracle absent: python3/" ^ pkg ^ "]\n"))
                  | SOME pyBin =>
                      if not (checkPythonPkg (dir, pyBin, pkg)) then
                        if explicit then
                          (ConfHarness.recordFail (tally, name, "requested optional package absent: " ^ pkg);
                           print ("FAIL nlpconf [" ^ name ^ "]: requested optional package absent: " ^ pkg ^ "\n"))
                        else
                          (ConfHarness.recordSkip (tally, name, "[optional oracle absent: python3/" ^ pkg ^ "]");
                           print ("SKIP nlpconf [" ^ name ^ "]: [optional oracle absent: python3/" ^ pkg ^ "]\n"))
                      else
                        let
                          val (ok, msg) = (runner (dir, pyBin) handle ex => (false, "exception: " ^ exnMsg ex))
                        in
                          if ok then
                            (ConfHarness.recordPass (tally, name);
                             print ("PASS nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                          else
                            (ConfHarness.recordFail (tally, name, msg);
                             print ("FAIL nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                        end
                end

            fun runTier3Cli (name : string, tool : string, runner : string * string -> bool * string) =
              if not (wantGroup name) then ()
              else if !noOracle then
                (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                 print ("SKIP nlpconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
              else
                let val explicit = (!onlyRef = SOME name)
                in
                  case whichTool (dir, tool) of
                    NONE =>
                      if explicit then
                        (ConfHarness.recordFail (tally, name, "requested optional CLI absent: " ^ tool);
                         print ("FAIL nlpconf [" ^ name ^ "]: requested optional CLI absent: " ^ tool ^ "\n"))
                      else
                        (ConfHarness.recordSkip (tally, name, "[optional oracle absent: " ^ tool ^ "]");
                         print ("SKIP nlpconf [" ^ name ^ "]: [optional oracle absent: " ^ tool ^ "]\n"))
                  | SOME binPath =>
                      let
                        val (ok, msg) = (runner (dir, binPath) handle ex => (false, "exception: " ^ exnMsg ex))
                      in
                        if ok then
                          (ConfHarness.recordPass (tally, name);
                           print ("PASS nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                        else
                          (ConfHarness.recordFail (tally, name, msg);
                           print ("FAIL nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                      end
                end

            fun runHook (name : string, flagName : string, argOpt : string option, runner : string -> bool * string) =
              if not (wantGroup name) then ()
              else
                case argOpt of
                  NONE =>
                    if !onlyRef = SOME name then
                      (ConfHarness.recordFail (tally, name, "hook requested via --only without " ^ flagName);
                       print ("FAIL nlpconf [" ^ name ^ "]: hook requested without " ^ flagName ^ "\n"))
                    else
                      (ConfHarness.recordSkip (tally, name, "[" ^ flagName ^ " not supplied]");
                       print ("SKIP nlpconf [" ^ name ^ "]: [" ^ flagName ^ " not supplied]\n"))
                | SOME p =>
                    let
                      val (ok, msg) = (runner p handle ex => (false, "exception: " ^ exnMsg ex))
                    in
                      if ok then
                        (ConfHarness.recordPass (tally, name);
                         print ("PASS nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                      else
                        (ConfHarness.recordFail (tally, name, msg);
                         print ("FAIL nlpconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                    end

            (* Tier 1 *)
            val () = runTier1 ("tier1/unicode", checkTier1Unicode)
            val () = runTier1 ("tier1/regex", checkTier1Regex)
            val () = runTier1 ("tier1/tokenizers", checkTier1Tokenizers)
            val () = runTier1 ("tier1/stemmer", checkTier1Stemmer)
            val () = runTier1 ("tier1/hunspell", checkTier1Hunspell)
            val () = runTier1 ("tier1/langdetect", checkTier1LangDetect)
            val () = runTier1 ("tier1/nlp", checkTier1Nlp)
            val () = runTier1 ("tier1/speech", checkTier1Speech)

            (* Tier 2 *)
            val () = runTier2 ("tier2/libstemmer", [], oracleLibstemmer)
            val () = runTier2 ("tier2/libhunspell", [], oracleLibhunspell)
            val () = runTier2 ("tier2/python-unicode", [], oraclePyUnicode)
            val () = runTier2 ("tier2/python-speech", ["numpy", "scipy"], oraclePySpeech)
            val () = runTier2 ("tier2/python-sklearn", ["numpy", "sklearn"], oraclePySklearn)

            (* Tier 3 optional tools *)
            val () = runTier3Py ("tier3/tokenizers", "tokenizers", oracleOptionalTokenizers)
            val () = runTier3Py ("tier3/tiktoken", "tiktoken", oracleOptionalTiktoken)
            val () = runTier3Py ("tier3/sentencepiece", "sentencepiece", oracleOptionalSentencePiece)
            val () = runTier3Py ("tier3/nltk", "nltk", oracleOptionalNltk)
            val () = runTier3Py ("tier3/spacy", "spacy", oracleOptionalSpacy)
            val () = runTier3Cli ("tier3/espeak-ng", "espeak-ng", oracleOptionalEspeak)
            val () = runTier3Cli ("tier3/whisper-cli", "whisper-cli", oracleOptionalWhisperCli)

            (* Tier 3 configurable hooks *)
            val () = runHook ("tier3/hook-hunspell-dir", "--hunspell-dir", !hunspellDirRef, hookHunspellDir)
            val () = runHook ("tier3/hook-hf-tokenizers-dir", "--hf-tokenizers-dir", !hfTokDirRef, hookHfTokenizersDir)
            val () = runHook ("tier3/hook-ud-corpus-dir", "--ud-corpus-dir", !udDirRef, hookUdCorpusDir)
            val () = runHook ("tier3/hook-whisper-model", "--whisper-model", !whisperPathRef, hookWhisperModel)
            val () = runHook ("tier3/hook-cmudict", "--cmudict", !cmuPathRef, hookCmudict)

            val st = ConfHarness.finish tally
          in
            if OS.Process.isSuccess st andalso !reqSkips = 0 then ()
            else OS.Process.exit OS.Process.failure
          end)
    end
end
