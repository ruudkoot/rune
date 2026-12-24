(* Structured `lib/pretty` layout formatters and string summaries for FFT
   plans, resource limits, backend descriptors, NTT moduli, window metrics,
   wavelet families and packet trees, streaming state, and spectral peak
   tables.

   Implements: FFT_PRETTY *)
structure FftPretty :> FFT_PRETTY =
struct
  type print_options = {
    precision : int,
    maxRows : int,
    lineWidth : int,
    unicode : bool
  }

  type window_metrics = {
    name : string,
    length : int,
    coherentGain : real,
    enbw : real,
    processingGainDb : real,
    scallopingLossDb : real,
    cola : bool option,
    nola : bool option
  }

  type spectral_peak = {
    bin : int,
    frequency : real,
    magnitude : real,
    powerDb : real
  }

  val defaultOptions : print_options = {
    precision = 4,
    maxRows = 20,
    lineWidth = 80,
    unicode = false
  }

  fun render (width : int) (doc : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, width)) doc

  fun renderWith (opts : print_options) (doc : unit Pretty.doc) : string =
    render (#lineWidth opts) doc

  (* ---- Numeric & Text Formatting Helpers ---- *)

  fun fmtRealFixed (prec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (15, prec))
        val ax = Real.abs x
        val eff = if ax < 0.5e~14 then 0.0 else x
        val raw =
          if Real.== (eff, 0.0) then
            if p = 0 then "0" else "0." ^ CharVector.tabulate (p, fn _ => #"0")
          else if ax >= 1.0e8 orelse (ax > 0.0 andalso ax < 1.0e~4) then
            Real.fmt (StringCvt.SCI (SOME p)) eff
          else
            Real.fmt (StringCvt.FIX (SOME p)) eff
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun fmtRealGen (prec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (1, Int.min (15, prec + 2))
        val ax = Real.abs x
        val eff = if ax < 0.5e~14 then 0.0 else x
        val raw =
          if Real.== (eff, 0.0) then "0"
          else Real.fmt (StringCvt.GEN (SOME p)) eff
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun fmtComplex (opts : print_options) ({re, im} : Complex.t) : string =
    let
      val p = #precision opts
      val rStr = fmtRealGen p re
      val sign = if Real.< (im, 0.0) andalso not (Real.isNan im) then "-" else "+"
      val iStr = fmtRealGen p (Real.abs im)
    in
      rStr ^ sign ^ iStr ^ "i"
    end

  fun fmtBytes (bytes : IntInf.int) : string =
    let
      val kb = IntInf.fromInt 1024
      val mb = IntInf.* (kb, kb)
      val gb = IntInf.* (mb, kb)
    in
      if IntInf.< (bytes, kb) then
        IntInf.toString bytes ^ " B"
      else if IntInf.< (bytes, mb) then
        fmtRealFixed 2 (Real.fromLargeInt bytes / 1024.0) ^ " KiB"
      else if IntInf.< (bytes, gb) then
        fmtRealFixed 2 (Real.fromLargeInt bytes / 1048576.0) ^ " MiB"
      else
        fmtRealFixed 2 (Real.fromLargeInt bytes / 1073741824.0) ^ " GiB"
    end

  fun fmtIntInfComma (x : IntInf.int) : string =
    IntInf.toString x

  fun padLeft (w : int, s : string) : string =
    let val k = w - String.size s
    in if k <= 0 then s else CharVector.tabulate (k, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val k = w - String.size s
    in if k <= 0 then s else s ^ CharVector.tabulate (k, fn _ => #" ") end

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  (* ---- Enumeration Label Helpers ---- *)

  fun algorithmToString (alg : FftPlan.algorithm) : string =
    case alg of
      FftPlan.SplitRadix => "SplitRadix"
    | FftPlan.MixedRadix => "MixedRadix"
    | FftPlan.Rader => "Rader"
    | FftPlan.Bluestein => "Bluestein"

  fun normToString (n : FftPlan.norm) : string =
    case n of
      FftPlan.Backward => "Backward"
    | FftPlan.Ortho => "Ortho"
    | FftPlan.Forward => "Forward"
    | FftPlan.Unnormalized => "Unnormalized"

  fun windowKindToString (kind : SpectralWindow.window_kind) : string =
    case kind of
      SpectralWindow.Boxcar => "Boxcar"
    | SpectralWindow.Triangular => "Triangular"
    | SpectralWindow.Bartlett => "Bartlett"
    | SpectralWindow.Hann => "Hann"
    | SpectralWindow.Hamming => "Hamming"
    | SpectralWindow.Blackman => "Blackman"
    | SpectralWindow.BlackmanHarris => "BlackmanHarris"
    | SpectralWindow.Nuttall => "Nuttall"
    | SpectralWindow.FlatTop => "FlatTop"
    | SpectralWindow.BartlettHann => "BartlettHann"
    | SpectralWindow.Bohman => "Bohman"
    | SpectralWindow.Parzen => "Parzen"
    | SpectralWindow.Cosine => "Cosine"
    | SpectralWindow.Tukey a => "Tukey(" ^ fmtRealGen 4 a ^ ")"
    | SpectralWindow.Kaiser b => "Kaiser(" ^ fmtRealGen 4 b ^ ")"
    | SpectralWindow.Gaussian s => "Gaussian(" ^ fmtRealGen 4 s ^ ")"
    | SpectralWindow.GeneralGaussian {p, sigma} =>
        "GeneralGaussian(p=" ^ fmtRealGen 3 p ^ ",sigma=" ^ fmtRealGen 3 sigma ^ ")"
    | SpectralWindow.GeneralHamming a => "GeneralHamming(" ^ fmtRealGen 4 a ^ ")"
    | SpectralWindow.GeneralCosine cs =>
        "GeneralCosine([" ^ String.concatWith "," (List.map (fmtRealGen 3) cs) ^ "])"
    | SpectralWindow.DolphChebyshev at => "DolphChebyshev(" ^ fmtRealGen 4 at ^ ")"
    | SpectralWindow.Lanczos => "Lanczos"
    | SpectralWindow.Exponential {center, tau} =>
        "Exponential(center="
        ^ (case center of NONE => "none" | SOME c => fmtRealGen 3 c)
        ^ ",tau=" ^ fmtRealGen 3 tau ^ ")"
    | SpectralWindow.Taylor {nbar, sll, norm} =>
        "Taylor(nbar=" ^ Int.toString nbar ^ ",sll=" ^ fmtRealGen 3 sll
        ^ ",norm=" ^ Bool.toString norm ^ ")"
    | SpectralWindow.PlancksTaper eps => "PlancksTaper(" ^ fmtRealGen 4 eps ^ ")"
    | SpectralWindow.Sine => "Sine"
    | SpectralWindow.Kbd b => "Kbd(" ^ fmtRealGen 4 b ^ ")"
    | SpectralWindow.Vorbis => "Vorbis"
    | SpectralWindow.Custom t =>
        "Custom(shape=[" ^ String.concatWith "," (List.map Int.toString (Tensor.shape t)) ^ "])"

  fun symmetryToString (sym : SpectralWindow.symmetry) : string =
    case sym of
      SpectralWindow.Periodic => "Periodic"
    | SpectralWindow.Symmetric => "Symmetric"

  fun waveletFamilyToString (fam : Wavelet.family) : string =
    case fam of
      Wavelet.Haar => "haar"
    | Wavelet.Db p => "db" ^ Int.toString p
    | Wavelet.Sym p => "sym" ^ Int.toString p
    | Wavelet.Coif p => "coif" ^ Int.toString p
    | Wavelet.Bior (nr, nd) => "bior" ^ Int.toString nr ^ "." ^ Int.toString nd
    | Wavelet.Rbio (nr, nd) => "rbio" ^ Int.toString nr ^ "." ^ Int.toString nd
    | Wavelet.Dmey => "dmey"
    | Wavelet.CustomBank {name, ...} => "custom:" ^ name

  fun borderModeToString (m : Wavelet.border_mode) : string =
    case m of
      Wavelet.Zero => "Zero"
    | Wavelet.Constant => "Constant"
    | Wavelet.Symmetric => "Symmetric"
    | Wavelet.Reflect => "Reflect"
    | Wavelet.Periodic => "Periodic"
    | Wavelet.Periodization => "Periodization"
    | Wavelet.Smooth => "Smooth"

  (* ---- FFT Plans, Errors, Limits & Backends ---- *)

  fun formatFactors (opts : print_options) (fs : int list) : string =
    let
      val mulSym = if #unicode opts then " \195\151 " else " * "
    in
      case fs of
        [] => "1"
      | _ => String.concatWith mulSym (List.map Int.toString fs)
    end

  fun docPlanInfoCore (kindTag : string) (opts : print_options) (info : FftPlan.plan_info) : unit Pretty.doc =
    let
      val lenStr = "n=" ^ Int.toString (#length info)
      val algStr = "alg=" ^ algorithmToString (#algorithm info)
      val facStr = "factors=[" ^ formatFactors opts (#factors info) ^ "]"
      val memStr = "mem=" ^ fmtBytes (IntInf.fromInt (#estimatedBytes info))
    in
      Pretty.group (Pretty.concat [
        Pretty.text (kindTag ^ "("),
        Pretty.align (Pretty.concat [
          Pretty.text lenStr, Pretty.text ",", Pretty.line,
          Pretty.text algStr, Pretty.text ",", Pretty.line,
          Pretty.text facStr, Pretty.text ",", Pretty.line,
          Pretty.text memStr
        ]),
        Pretty.text ")"
      ])
    end

  fun docPlanInfo (opts : print_options) (info : FftPlan.plan_info) : unit Pretty.doc =
    docPlanInfoCore "FftPlanInfo" opts info

  fun formatPlanInfo (info : FftPlan.plan_info) : string =
    renderWith defaultOptions (docPlanInfo defaultOptions info)

  fun docC128Plan (opts : print_options) (pl : FftPlan.c128_plan) : unit Pretty.doc =
    docPlanInfoCore "C128Plan" opts (FftPlan.c128Info pl)

  fun formatC128Plan (pl : FftPlan.c128_plan) : string =
    renderWith defaultOptions (docC128Plan defaultOptions pl)

  fun docRfftPlan (opts : print_options) (pl : FftPlan.rfft_plan) : unit Pretty.doc =
    docPlanInfoCore "RfftPlan" opts (FftPlan.rfftInfo pl)

  fun formatRfftPlan (pl : FftPlan.rfft_plan) : string =
    renderWith defaultOptions (docRfftPlan defaultOptions pl)

  fun docErrorCode (c : FftError.error_code) : unit Pretty.doc =
    Pretty.text (FftError.codeToString c)

  fun formatErrorCode (c : FftError.error_code) : string =
    FftError.codeToString c

  fun docLimits (_ : print_options) (lim : FftError.limits) : unit Pretty.doc =
    Pretty.group (Pretty.concat [
      Pretty.text "FftLimits(",
      Pretty.align (Pretty.concat [
        Pretty.text ("maxElements=" ^ fmtIntInfComma (#maxElements lim) ^ ","), Pretty.line,
        Pretty.text ("maxPlanBytes=" ^ fmtBytes (#maxPlanBytes lim) ^ ","), Pretty.line,
        Pretty.text ("maxRank=" ^ Int.toString (#maxRank lim) ^ ","), Pretty.line,
        Pretty.text ("maxNufftGrid=" ^ fmtIntInfComma (#maxNufftGrid lim) ^ ","), Pretty.line,
        Pretty.text ("maxSegments=" ^ Int.toString (#maxSegments lim) ^ ","), Pretty.line,
        Pretty.text ("maxWaveletLevel=" ^ Int.toString (#maxWaveletLevel lim))
      ]),
      Pretty.text ")"
    ])

  fun formatLimits (lim : FftError.limits) : string =
    renderWith defaultOptions (docLimits defaultOptions lim)

  fun docBackend (_ : print_options) (b : FftBackend.backend) : unit Pretty.doc =
    let
      fun addHook (label, opt, acc) =
        case opt of SOME _ => label :: acc | NONE => acc
      val hooks =
        List.rev (
          addHook ("dstF64", #dstF64 b,
          addHook ("dctF64", #dctF64 b,
          addHook ("irfftF32", #irfftF32 b,
          addHook ("rfftF32", #rfftF32 b,
          addHook ("fftC64", #fftC64 b,
          addHook ("irfftF64", #irfftF64 b,
          addHook ("rfftF64", #rfftF64 b,
          addHook ("fftC128", #fftC128 b, []))))))))
        )
      val hookStr =
        case hooks of
          [] => "none (pure-sml kernels)"
        | _ => "[" ^ String.concatWith ", " hooks ^ "]"
    in
      Pretty.group (Pretty.concat [
        Pretty.text "FftBackend(",
        Pretty.align (Pretty.concat [
          Pretty.text ("name=\"" ^ #name b ^ "\","), Pretty.line,
          Pretty.text ("minSize=" ^ Int.toString (#minSize b) ^ ","), Pretty.line,
          Pretty.text ("hooks=" ^ hookStr)
        ]),
        Pretty.text ")"
      ])
    end

  fun formatBackend (b : FftBackend.backend) : string =
    renderWith defaultOptions (docBackend defaultOptions b)

  (* ---- Harmonic, NUFFT & NTT Summaries ---- *)

  fun docCztPlan (opts : print_options) (pl : Harmonic.czt_plan) : unit Pretty.doc =
    let
      val info = Harmonic.cztPlanInfo pl
    in
      Pretty.group (Pretty.concat [
        Pretty.text "CztPlan(",
        Pretty.align (Pretty.concat [
          Pretty.text ("n=" ^ Int.toString (#n info) ^ ","), Pretty.line,
          Pretty.text ("m=" ^ Int.toString (#m info) ^ ","), Pretty.line,
          Pretty.text ("fftLen=" ^ Int.toString (#fftLen info) ^ ","), Pretty.line,
          Pretty.text ("a=" ^ fmtComplex opts (#a info) ^ ","), Pretty.line,
          Pretty.text ("w=" ^ fmtComplex opts (#w info))
        ]),
        Pretty.text ")"
      ])
    end

  fun formatCztPlan (pl : Harmonic.czt_plan) : string =
    renderWith defaultOptions (docCztPlan defaultOptions pl)

  fun docNufftPlan1d (_ : print_options) (_ : Nufft.plan1d) : unit Pretty.doc =
    Pretty.text "NufftPlan1D(<precomputed>)"

  fun formatNufftPlan1d (pl : Nufft.plan1d) : string =
    renderWith defaultOptions (docNufftPlan1d defaultOptions pl)

  fun docNufftPlan2d (_ : print_options) (_ : Nufft.plan2d) : unit Pretty.doc =
    Pretty.text "NufftPlan2D(<precomputed>)"

  fun formatNufftPlan2d (pl : Nufft.plan2d) : string =
    renderWith defaultOptions (docNufftPlan2d defaultOptions pl)

  fun docNufftPlan3d (_ : print_options) (_ : Nufft.plan3d) : unit Pretty.doc =
    Pretty.text "NufftPlan3D(<precomputed>)"

  fun formatNufftPlan3d (pl : Nufft.plan3d) : string =
    renderWith defaultOptions (docNufftPlan3d defaultOptions pl)

  val two62I : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w62)

  fun docNttModulus (_ : print_options) (m : Ntt.modulus) : unit Pretty.doc =
    let
      val p = Ntt.modulusPrime m
      val g = Ntt.primitiveRoot m
      val bits = IntInf.log2 p + 1
      val tier = if IntInf.< (p, two62I) then "Word64" else "IntInf"
    in
      Pretty.group (Pretty.concat [
        Pretty.text "NttModulus(",
        Pretty.align (Pretty.concat [
          Pretty.text ("p=" ^ IntInf.toString p ^ ","), Pretty.line,
          Pretty.text ("root=" ^ IntInf.toString g ^ ","), Pretty.line,
          Pretty.text ("bits=" ^ Int.toString bits ^ ","), Pretty.line,
          Pretty.text ("arith=" ^ tier)
        ]),
        Pretty.text ")"
      ])
    end

  fun formatNttModulus (m : Ntt.modulus) : string =
    renderWith defaultOptions (docNttModulus defaultOptions m)

  (* ---- Spectral Window Metrics ---- *)

  fun windowMetricsFromTensor {name : string, window : Tensor.f64, noverlap : int option} : window_metrics =
    let
      val cg = SpectralWindow.coherentGain window
      val eb = SpectralWindow.enbw window
      val pg = SpectralWindow.processingGain window
      val sl = SpectralWindow.scallopingLoss window
      val n = Tensor.size window
      val (colaOpt, nolaOpt) =
        case noverlap of
          NONE => (NONE, NONE)
        | SOME ov =>
            (SOME (SpectralWindow.checkCola {window = window, nperseg = n, noverlap = ov, tol = 1.0e~10}),
             SOME (SpectralWindow.checkNola {window = window, nperseg = n, noverlap = ov, tol = 1.0e~10}))
    in
      {
        name = name,
        length = n,
        coherentGain = cg,
        enbw = eb,
        processingGainDb = pg,
        scallopingLossDb = sl,
        cola = colaOpt,
        nola = nolaOpt
      }
    end

  fun computeWindowMetrics {kind : SpectralWindow.window_kind, n : int,
                            sym : SpectralWindow.symmetry, noverlap : int option} : window_metrics =
    let
      val w = SpectralWindow.window (kind, n, sym)
      val lbl = windowKindToString kind ^ " (" ^ symmetryToString sym ^ ")"
    in
      windowMetricsFromTensor {name = lbl, window = w, noverlap = noverlap}
    end

  fun docWindowMetrics (opts : print_options) (m : window_metrics) : unit Pretty.doc =
    let
      val p = #precision opts
      val baseFields = [
        Pretty.text ("name=\"" ^ #name m ^ "\","), Pretty.line,
        Pretty.text ("len=" ^ Int.toString (#length m) ^ ","), Pretty.line,
        Pretty.text ("CG=" ^ fmtRealFixed p (#coherentGain m) ^ ","), Pretty.line,
        Pretty.text ("ENBW=" ^ fmtRealFixed p (#enbw m) ^ " bins,"), Pretty.line,
        Pretty.text ("PG=" ^ fmtRealFixed p (#processingGainDb m) ^ " dB,"), Pretty.line,
        Pretty.text ("SL=" ^ fmtRealFixed p (#scallopingLossDb m) ^ " dB")
      ]
      val colaFields =
        case #cola m of
          NONE => []
        | SOME b => [Pretty.text ",", Pretty.line, Pretty.text ("COLA=" ^ Bool.toString b)]
      val nolaFields =
        case #nola m of
          NONE => []
        | SOME b => [Pretty.text ",", Pretty.line, Pretty.text ("NOLA=" ^ Bool.toString b)]
    in
      Pretty.group (Pretty.concat [
        Pretty.text "WindowMetrics(",
        Pretty.align (Pretty.concat (baseFields @ colaFields @ nolaFields)),
        Pretty.text ")"
      ])
    end

  fun formatWindowMetrics (m : window_metrics) : string =
    renderWith defaultOptions (docWindowMetrics defaultOptions m)

  fun docWindowSummary (opts : print_options)
                       (cfg : {kind : SpectralWindow.window_kind, n : int, sym : SpectralWindow.symmetry})
                       : unit Pretty.doc =
    docWindowMetrics opts (computeWindowMetrics {
      kind = #kind cfg,
      n = #n cfg,
      sym = #sym cfg,
      noverlap = NONE
    })

  fun formatWindowSummary (cfg : {kind : SpectralWindow.window_kind, n : int, sym : SpectralWindow.symmetry}) : string =
    renderWith defaultOptions (docWindowSummary defaultOptions cfg)

  fun renderTable (opts : print_options)
                  (headers : string list)
                  (rightAlign : bool list)
                  (rows : string list list) : unit Pretty.doc =
    let
      val maxR = Int.max (1, #maxRows opts)
      val total = List.length rows
      val shownRows = if total > maxR then List.take (rows, maxR) else rows
      val nCols = List.length headers
      val initWidths = List.map String.size headers
      fun updateWidths (row, widths) =
        ListPair.map (fn (cell, w) => Int.max (w, String.size cell)) (row, widths)
      val colWidths = List.foldl updateWidths initWidths shownRows
      val sep = if #unicode opts then "  " else "  "
      fun fmtRow (aligns, row) =
        let
          fun go ([], [], [], acc) = String.concatWith sep (List.rev acc)
            | go (c :: cs, w :: ws, r :: rs, acc) =
                let val padded = if r then padLeft (w, c) else padRight (w, c)
                in go (cs, ws, rs, padded :: acc) end
            | go _ = ""
        in
          go (row, colWidths, aligns, [])
        end
      val hdrLine = fmtRow (List.tabulate (nCols, fn _ => false), headers)
      val dashCh = if #unicode opts then "\226\148\128" else "-"
      val ruleLine =
        String.concatWith sep (List.map (fn w =>
          String.concat (List.tabulate (w, fn _ => dashCh))) colWidths)
      val bodyLines = List.map (fn r => fmtRow (rightAlign, r)) shownRows
      val truncLine =
        if total > maxR then
          ["... (" ^ Int.toString (total - maxR) ^ " more row"
           ^ (if total - maxR = 1 then "" else "s") ^ ")"]
        else []
      val allDocs = List.map Pretty.text (hdrLine :: ruleLine :: bodyLines @ truncLine)
    in
      joinLines allDocs
    end

  fun docWindowComparison (opts : print_options) (rows : window_metrics list) : unit Pretty.doc =
    if List.null rows then
      Pretty.text "WindowComparison(empty)"
    else
      let
        val p = #precision opts
        val hasOverlap = List.exists (fn m => isSome (#cola m) orelse isSome (#nola m)) rows
        val headers =
          ["Window", "Len", "CG", "ENBW", "PG (dB)", "SL (dB)"]
          @ (if hasOverlap then ["COLA", "NOLA"] else [])
        val rightAlign =
          [false, true, true, true, true, true]
          @ (if hasOverlap then [false, false] else [])
        fun fmtOptBool NONE = "-"
          | fmtOptBool (SOME true) = "yes"
          | fmtOptBool (SOME false) = "no"
        fun rowCells (m : window_metrics) =
          [
            #name m,
            Int.toString (#length m),
            fmtRealFixed p (#coherentGain m),
            fmtRealFixed p (#enbw m),
            fmtRealFixed p (#processingGainDb m),
            fmtRealFixed p (#scallopingLossDb m)
          ] @ (if hasOverlap then [fmtOptBool (#cola m), fmtOptBool (#nola m)] else [])
      in
        renderTable opts headers rightAlign (List.map rowCells rows)
      end

  fun formatWindowComparison (rows : window_metrics list) : string =
    renderWith defaultOptions (docWindowComparison defaultOptions rows)

  (* ---- Wavelet Families & Packet Trees ---- *)

  fun docWaveletFamily (_ : print_options) (fam : Wavelet.family) : unit Pretty.doc =
    let
      val name = waveletFamilyToString fam
      val tapsOpt = SOME (Wavelet.filterLength fam) handle FftError.FftError _ => NONE
    in
      case tapsOpt of
        SOME taps =>
          Pretty.text ("WaveletFamily(" ^ name ^ ", taps=" ^ Int.toString taps ^ ")")
      | NONE =>
          Pretty.text ("WaveletFamily(" ^ name ^ ", invalid)")
    end

  fun formatWaveletFamily (fam : Wavelet.family) : string =
    renderWith defaultOptions (docWaveletFamily defaultOptions fam)

  fun docWpTree (opts : print_options) (tree : Wavelet.wp_tree) : unit Pretty.doc =
    let
      val maxLvl = Wavelet.wpLevel tree
      val rootLen = Tensor.size (Wavelet.wpNode tree "")
      val leafPaths = Wavelet.wpPaths tree maxLvl
      val nLeaves = List.length leafPaths
      val maxR = Int.max (1, #maxRows opts)
      val shownLevels = Int.min (maxLvl + 1, maxR)
      fun levelDoc lvl =
        let
          val ps = Wavelet.wpPaths tree lvl
          val count = List.length ps
          val nodeLen =
            case ps of
              [] => 0
            | p :: _ => Tensor.size (Wavelet.wpNode tree p)
          val previewLimit = 4
          val shownPaths =
            if count <= previewLimit then ps
            else List.take (ps, previewLimit)
          val previewStr =
            if lvl = 0 then "\"\""
            else
              let val joined = String.concatWith ", " shownPaths
              in if count > previewLimit then joined ^ ", ..." else joined end
        in
          Pretty.text (
            "  L" ^ Int.toString lvl ^ ": "
            ^ Int.toString count ^ " node" ^ (if count = 1 then "" else "s")
            ^ " (len=" ^ Int.toString nodeLen ^ ") [" ^ previewStr ^ "]")
        end
      val hdr =
        Pretty.text (
          "WaveletPacketTree(depth=" ^ Int.toString maxLvl
          ^ ", rootLen=" ^ Int.toString rootLen
          ^ ", leaves=" ^ Int.toString nLeaves ^ ")")
      val lvlDocs = List.tabulate (shownLevels, levelDoc)
      val truncDoc =
        if maxLvl + 1 > shownLevels then
          [Pretty.text ("  ... (" ^ Int.toString (maxLvl + 1 - shownLevels) ^ " more levels)")]
        else []
    in
      joinLines (hdr :: (lvlDocs @ truncDoc))
    end

  fun formatWpTree (tree : Wavelet.wp_tree) : string =
    renderWith defaultOptions (docWpTree defaultOptions tree)

  (* ---- Streaming Convolution & STFT State ---- *)

  fun docPartitionedConv (_ : print_options) (_ : FftConv.PartitionedConv.state) : unit Pretty.doc =
    Pretty.text "PartitionedConv.state(<streaming FDL convolver>)"

  fun formatPartitionedConv (st : FftConv.PartitionedConv.state) : string =
    renderWith defaultOptions (docPartitionedConv defaultOptions st)

  fun docStftAnalyzer (_ : print_options) (_ : Stft.StftStream.analyzer) : unit Pretty.doc =
    Pretty.text "StftStream.analyzer(<streaming STFT analyzer>)"

  fun formatStftAnalyzer (st : Stft.StftStream.analyzer) : string =
    renderWith defaultOptions (docStftAnalyzer defaultOptions st)

  fun docStftSynthesizer (_ : print_options) (_ : Stft.StftStream.synthesizer) : unit Pretty.doc =
    Pretty.text "StftStream.synthesizer(<streaming ISTFT synthesizer>)"

  fun formatStftSynthesizer (st : Stft.StftStream.synthesizer) : string =
    renderWith defaultOptions (docStftSynthesizer defaultOptions st)

  (* ---- Spectral Peak Tables ---- *)

  fun checkFinite1d (ctx : string, label : string, t : Tensor.f64) : RealVector.vector =
    if Tensor.rank t <> 1 then
      FftError.fail (FftError.InvalidShape, ctx,
        label ^ " must be a 1-D tensor, got rank " ^ Int.toString (Tensor.rank t))
    else
      let
        val v = Tensor.toRealVector t
        val n = RealVector.length v
        fun lp i =
          if i >= n then ()
          else if Real.isFinite (RealVector.sub (v, i)) then lp (i + 1)
          else FftError.fail (FftError.NonFiniteInput, ctx,
                 label ^ " contains non-finite value at index " ^ Int.toString i)
      in
        lp 0;
        v
      end

  fun mergeSortPeaks ([] : spectral_peak list) : spectral_peak list = []
    | mergeSortPeaks [x] = [x]
    | mergeSortPeaks xs =
        let
          val mid = List.length xs div 2
          val left = mergeSortPeaks (List.take (xs, mid))
          val right = mergeSortPeaks (List.drop (xs, mid))
          fun cmp (a : spectral_peak, b : spectral_peak) =
            if Real.> (#magnitude a, #magnitude b) then true
            else if Real.< (#magnitude a, #magnitude b) then false
            else #bin a <= #bin b
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs', y :: ys') =
                if cmp (x, y) then x :: merge (xs', y :: ys')
                else y :: merge (x :: xs', ys')
        in
          merge (left, right)
        end

  val ln10 : real = Math.ln 10.0

  fun extractPeaks {freqs : Tensor.f64, spectrum : Tensor.f64, isPower : bool,
                    maxPeaks : int, minDb : real option} : spectral_peak list =
    let
      val ctx = "FftPretty.extractPeaks"
      val fv = checkFinite1d (ctx, "freqs", freqs)
      val sv = checkFinite1d (ctx, "spectrum", spectrum)
      val n = RealVector.length fv
      val () =
        if RealVector.length sv <> n then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "freqs length (" ^ Int.toString n ^ ") and spectrum length ("
            ^ Int.toString (RealVector.length sv) ^ ") must match")
        else if maxPeaks < 0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "maxPeaks must be non-negative, got " ^ Int.toString maxPeaks)
        else ()
      val () =
        case minDb of
          NONE => ()
        | SOME d =>
            if not (Real.isFinite d) then
              FftError.fail (FftError.InvalidArgument, ctx, "minDb must be finite")
            else ()
    in
      if n = 0 orelse maxPeaks = 0 then []
      else
        let
          fun magAt i =
            let val v = RealVector.sub (sv, i)
            in
              if isPower then
                if v < 0.0 then
                  FftError.fail (FftError.InvalidArgument, ctx,
                    "power spectrum cannot be negative at index " ^ Int.toString i)
                else Math.sqrt v
              else Real.abs v
            end
          fun dbFromMag m =
            let val p = m * m
            in
              if p <= 1.0e~300 then ~3000.0
              else 10.0 * (Math.ln p / ln10)
            end
          fun isPeak i =
            if n = 1 then true
            else if i = 0 then Real.> (magAt 0, magAt 1)
            else if i = n - 1 then Real.> (magAt (n - 1), magAt (n - 2))
            else
              let val m = magAt i
              in Real.> (m, magAt (i - 1)) andalso Real.>= (m, magAt (i + 1)) end
          fun collect (i, acc) =
            if i >= n then List.rev acc
            else if isPeak i then
              let
                val m = magAt i
                val db = dbFromMag m
                val keep =
                  case minDb of
                    NONE => true
                  | SOME thr => Real.>= (db, thr)
              in
                if keep then
                  collect (i + 1, {
                    bin = i,
                    frequency = RealVector.sub (fv, i),
                    magnitude = m,
                    powerDb = db
                  } :: acc)
                else collect (i + 1, acc)
              end
            else collect (i + 1, acc)
          val sorted = mergeSortPeaks (collect (0, []))
        in
          if List.length sorted > maxPeaks then List.take (sorted, maxPeaks)
          else sorted
        end
    end

  fun docPeakTable (opts : print_options) (peaks : spectral_peak list) : unit Pretty.doc =
    if List.null peaks then
      Pretty.text "SpectralPeaks(none)"
    else
      let
        val p = #precision opts
        val headers = ["Rank", "Bin", "Frequency", "Magnitude", "Power (dB)"]
        val rightAlign = [true, true, true, true, true]
        fun buildRows (_, [], acc) = List.rev acc
          | buildRows (rk, (pk : spectral_peak) :: rest, acc) =
              let
                val row = [
                  Int.toString rk,
                  Int.toString (#bin pk),
                  fmtRealFixed p (#frequency pk),
                  fmtRealGen p (#magnitude pk),
                  fmtRealFixed p (#powerDb pk)
                ]
              in
                buildRows (rk + 1, rest, row :: acc)
              end
      in
        renderTable opts headers rightAlign (buildRows (1, peaks, []))
      end

  fun formatPeakTable (peaks : spectral_peak list) : string =
    renderWith defaultOptions (docPeakTable defaultOptions peaks)

  fun docSpectrumPeaks (opts : print_options) cfg : unit Pretty.doc =
    docPeakTable opts (extractPeaks cfg)

  fun formatSpectrumPeaks cfg : string =
    renderWith defaultOptions (docSpectrumPeaks defaultOptions cfg)
end
