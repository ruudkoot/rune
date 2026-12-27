(* Standalone Rune-only example: Multi-panel NLP & Speech VizFigure Gallery.
   Combines NlpVizParse (dependency arcs), NlpVizText (NER/subword strips and
   BPE merge dendrogram), and NlpVizSpeech (synchronized waveform + VAD +
   log-Mel spectrogram + YIN F0 + word/phoneme alignment tiers), rendering
   both SVG (lib/svg) and PNG (lib/png) into a self-cleaning temp directory. *)
structure NlpVizGalleryExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("nlp_viz_gallery failed: " ^ msg)

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun buildAnnotatedDoc () : NlpDoc.t =
    let
      val conllu =
        "# text = Ada Lovelace wrote code in London.\n" ^
        "1\tAda\tAda\tPROPN\tNNP\t_\t3\tnsubj\t_\t_\n" ^
        "2\tLovelace\tLovelace\tPROPN\tNNP\t_\t1\tflat\t_\t_\n" ^
        "3\twrote\twrite\tVERB\tVBD\tTense=Past\t0\troot\t_\t_\n" ^
        "4\tcode\tcode\tNOUN\tNN\tNumber=Sing\t3\tobj\t_\t_\n" ^
        "5\tin\tin\tADP\tIN\t_\t6\tcase\t_\t_\n" ^
        "6\tLondon\tLondon\tPROPN\tNNP\t_\t3\tobl\t_\tSpaceAfter=No\n" ^
        "7\t.\t.\tPUNCT\t.\t_\t3\tpunct\t_\t_\n\n"
      val sent = List.hd (NlpCorpus.parseConlluString NlpLimits.defaults conllu)
      val baseDoc = NlpCorpus.conlluToDoc sent
      val toks = NlpDoc.tokens baseDoc
      val perSpan = {
        startByte = #startByte (#span (Vector.sub (toks, 0))),
        endByte = #endByte (#span (Vector.sub (toks, 1)))
      }
      val locSpan = #span (Vector.sub (toks, 5))
      val ents = Vector.fromList [
        {label = "PER", startToken = 0, endToken = 2, span = perSpan, score = 0.99},
        {label = "LOC", startToken = 5, endToken = 6, span = locSpan, score = 0.98}
      ]
    in
      NlpDoc.withEntities ents baseDoc
    end

  fun buildSubwordEncoding () : Tokenizer.encoding =
    let
      val wp = BpeTokenizer.fromBertVocabString NlpLimits.defaults
        "[UNK]\n[CLS]\n[SEP]\nun\n##happi\n##ness\nplay\n##ing\n"
      val tok = Tokenizer.fromParts NlpLimits.defaults {
        normalizer = SOME Tokenizer.NormLowercase,
        preTokenizer = SOME Tokenizer.PreBert,
        model = Tokenizer.ModelWordPiece wp,
        postProcessor = SOME (Tokenizer.PostBert {sep = ("[SEP]", 2), cls = ("[CLS]", 1)}),
        decoder = SOME (Tokenizer.DecWordPiece {prefix = "##", cleanup = true}),
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
    in
      Tokenizer.encode (tok, Tokenizer.defaultEncodeOptions) "Unhappiness playing"
    end

  fun buildBpeModel () : BpeTokenizer.bpe_model =
    BpeTokenizer.newBpe NlpLimits.defaults {
      vocab = [
        ("u", 0), ("n", 1), ("p", 2), ("l", 3), ("a", 4), ("y", 5),
        ("un", 6), ("pl", 7), ("ay", 8), ("play", 9), ("unplay", 10), ("<unk>", 11)
      ],
      merges = [("u", "n"), ("p", "l"), ("a", "y"), ("pl", "ay"), ("un", "play")],
      unkToken = SOME "<unk>",
      continuingSubwordPrefix = NONE,
      endOfWordSuffix = NONE,
      fuseUnk = false,
      byteFallback = false,
      dropout = NONE,
      ignoreMerges = false
    }

  fun buildSpeechInput () : {
    audio : Audio.t,
    transcript : SpeechTranscript.t option,
    phonemes : NlpVizSpeech.phoneme_span list
  } =
    let
      val sr = 16000
      val nFrames = 12800 (* 0.8 s *)
      val twoPi = 2.0 * Math.pi
      val audio = Audio.tabulate {
        frames = nFrames, sampleRate = sr, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (i, _) =>
        let
          val t = Real.fromInt i / Real.fromInt sr
          val env =
            if t >= 0.05 andalso t <= 0.35 then Math.sin (Math.pi * (t - 0.05) / 0.30)
            else if t >= 0.42 andalso t <= 0.74 then Math.sin (Math.pi * (t - 0.42) / 0.32)
            else 0.0
          val f0 = 150.0 + 30.0 * Math.sin (twoPi * t / 0.45)
        in
          env * (0.45 * Math.sin (twoPi * f0 * t)
                 + 0.28 * Math.sin (twoPi * 3.0 * f0 * t)
                 + 0.14 * Math.sin (twoPi * 6.0 * f0 * t))
        end)
      val tr = SpeechTranscript.fromSegments {
        language = SOME "en",
        segments = [
          {id = 0, startSec = 0.05, endSec = 0.35, text = "see",
           speaker = NONE, confidence = SOME 0.96,
           words = [{word = "see", startSec = 0.05, endSec = 0.35, confidence = SOME 0.96}]},
          {id = 1, startSec = 0.42, endSec = 0.74, text = "rune",
           speaker = NONE, confidence = SOME 0.94,
           words = [{word = "rune", startSec = 0.42, endSec = 0.74, confidence = SOME 0.94}]}
        ]
      }
      val phonemes : NlpVizSpeech.phoneme_span list = [
        {label = "s", startSec = 0.05, endSec = 0.14},
        {label = "i", startSec = 0.14, endSec = 0.35},
        {label = "r", startSec = 0.42, endSec = 0.51},
        {label = "u", startSec = 0.51, endSec = 0.64},
        {label = "n", startSec = 0.64, endSec = 0.74}
      ]
    in
      {audio = audio, transcript = SOME tr, phonemes = phonemes}
    end

  fun main () : unit =
    let
      val () = print "nlp/nlp_viz_gallery:\n"
      val book = FontBook.default ()
      val theme = NlpVizTheme.colorblindSafe
      val doc = buildAnnotatedDoc ()
      val enc = buildSubwordEncoding ()
      val bpe = buildBpeModel ()
      val speechIn = buildSpeechInput ()

      (* 1. Render individual linguistic & speech scenes *)
      val depSc = NlpVizParse.depArcsToDraw {
        book = book, theme = theme, widthPt = SOME 480.0,
        showPos = true, showMorph = true, showLemma = true, compact = false,
        title = SOME "Dependency Parse Arcs", sentenceIndex = 0
      } doc

      val nerSc = NlpVizText.entitiesToDraw {
        book = book, theme = theme, maxWidthPt = 480.0,
        fontSizePt = 10.0, showPos = true, showEntityLabels = true,
        title = SOME "NER & UPOS Highlight Strip"
      } doc

      val swSc = NlpVizText.subwordsToDraw {
        book = book, theme = theme, maxWidthPt = 240.0,
        fontSizePt = 9.5, showIds = true, showOffsets = true,
        title = SOME "WordPiece Subword Strip"
      } enc

      val bpeSc = NlpVizText.bpeWordMergeTreeToDraw {
        book = book, theme = theme, widthPt = SOME 240.0,
        title = SOME "BPE Merge Tree (\"unplay\")"
      } bpe "unplay"

      val spCfg0 = NlpVizSpeech.defaultSpeechConfig book
      val spSc = NlpVizSpeech.speechToDraw {
        book = book, theme = theme, widthPt = 480.0,
        title = SOME "Synchronized Waveform, VAD, Log-Mel + F0 & Alignment Tiers",
        showWaveform = true, showSpectrogram = true, showF0 = true, showVad = true,
        nFft = 512, hopLength = 160, nMels = 40,
        fminHz = 50.0, fmaxHz = 8000.0,
        melScale = SpeechFeature.Slaney,
        pitchRangeHz = (60.0, 320.0),
        vadOptions = #vadOptions spCfg0
      } speechIn

      (* 2. Compose multi-panel VizFigure *)
      val midRow = VizFigure.row 12.0 [
        VizFigure.single (NlpVizParse.toPanel swSc),
        VizFigure.single (NlpVizParse.toPanel bpeSc)
      ]
      val galleryFig =
        VizFigure.withTheme (#base theme)
          (VizFigure.withTitle "Rune NLP & Speech Visualization Gallery"
            (VizFigure.col 12.0 [
              VizFigure.single (NlpVizParse.toPanel depSc),
              VizFigure.single (NlpVizParse.toPanel nerSc),
              midRow,
              VizFigure.single (NlpVizParse.toPanel spSc)
            ]))
      val compiled = VizFigure.compile book galleryFig
      val gallerySc = #scene compiled
      val () = need (Vector.length (#panels compiled) = 5, "Expected 5 panels in gallery")

      (* 3. Render SVG & PNG to self-cleaning temp directory and validate *)
      val svgDoc = SvgDraw.fromDraw gallerySc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc, "Gallery SVG failed Svg2 validation")
      val img = NlpVizParse.toImage {dpi = 72.0, supersample = 1} gallerySc
      val (svgBytes, pngW, pngH, pngFileSize) =
        withTempDir (fn dir =>
          let
            val svgPath = OS.Path.concat (dir, "nlp_viz_gallery.svg")
            val pngPath = OS.Path.concat (dir, "nlp_viz_gallery.png")
            val () = Svg.writeFile Svg.defaultWriteConfig (svgPath, svgDoc)
            val () = Png.writeFile pngPath img
            val svgParsed = Svg.parseFile Svg.defaultParseConfig svgPath
            val hdr = Png.inspectHeaderFile pngPath
            val sz = Position.toInt (OS.FileSys.fileSize pngPath)
            val _ = svgParsed
          in
            (String.size (Svg.toString svgDoc), #width hdr, #height hdr, sz)
          end)
      val () = need (pngW = Image.width img andalso pngH = Image.height img andalso pngW > 200,
                     "PNG dimensions mismatch")
      val () = need (svgBytes > 1000 andalso pngFileSize > 1000, "Rendered artifacts unexpectedly small")
    in
      print ("  Gallery: panels=" ^ Int.toString (Vector.length (#panels compiled))
             ^ ", svgBytes=" ^ Int.toString svgBytes
             ^ ", png=" ^ Int.toString pngW ^ "x" ^ Int.toString pngH
             ^ " (" ^ Int.toString pngFileSize ^ " bytes)\n");
      print "PASS nlp/nlp_viz_gallery\n"
    end
end

val () = NlpVizGalleryExample.main ()
