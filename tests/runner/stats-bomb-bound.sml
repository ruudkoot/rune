(* Capped-heap bomb-resistance and bounded-memory streaming proof for
   `lib/stats` and `lib/stats/io` inside a strict 16 MiB VM heap cap
   (`--heap-size 16777216 --heap-limit 16777216`):
     1. Formula expansion & nesting bombs -> LimitExceeded / InvalidFormula
     2. .rstat header / JSON depth / SafeTensors shape-lie bombs -> LimitExceeded
     3. ArviZ JSON / .npz depth, count, size, & NaN/Inf bombs -> LimitExceeded / InvalidFormat / NonFiniteInput
     4. CmdStan CSV streaming bombs via virtual ByteSource (100,000 cols, >maxDraws, >maxChains, >maxBytes, NaN/Inf, truncated)
     5. Exact Fisher r x c and permutation state cap (maxExactStates) -> LimitExceeded pre-allocation
     6. NonFiniteInput fast-fail across Regression, Glm, Gam, MixedEffects, Survival, TimeSeries.fitGarch, Mcmc/BayesModel
        + StateSpace.kalmanFilter handles legitimate NaN missing observations safely
     7. Bounded-memory streaming inside 16 MiB heap:
        4 chains x 2,000 draws x 22 columns via virtual ByteSource -> StatsStanCsv.readSources / readSource -> McmcDiag.summarize *)
structure StatsBombBound =
struct
  structure E = StatsError
  structure D = TensorDtype
  structure T = Tensor

  val lim = StatsLimits.default

  fun expectStats (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun withExactStateCap (base : StatsLimits.t, cap : int) : StatsLimits.t = {
    maxSamples = #maxSamples base,
    maxFeatures = #maxFeatures base,
    maxGroups = #maxGroups base,
    maxChains = #maxChains base,
    maxDraws = #maxDraws base,
    maxTreeDepth = #maxTreeDepth base,
    maxFormulaDepth = #maxFormulaDepth base,
    maxFormulaTerms = #maxFormulaTerms base,
    maxLag = #maxLag base,
    maxOrder = #maxOrder base,
    maxIter = #maxIter base,
    maxExactStates = cap,
    maxBytes = #maxBytes base,
    maxJsonDepth = #maxJsonDepth base
  }

  fun withFormulaTermsLimit (base : StatsLimits.t, mt : int) : StatsLimits.t = {
    maxSamples = #maxSamples base,
    maxFeatures = #maxFeatures base,
    maxGroups = #maxGroups base,
    maxChains = #maxChains base,
    maxDraws = #maxDraws base,
    maxTreeDepth = #maxTreeDepth base,
    maxFormulaDepth = #maxFormulaDepth base,
    maxFormulaTerms = mt,
    maxLag = #maxLag base,
    maxOrder = #maxOrder base,
    maxIter = #maxIter base,
    maxExactStates = #maxExactStates base,
    maxBytes = #maxBytes base,
    maxJsonDepth = #maxJsonDepth base
  }

  fun withFeaturesLimit (base : StatsLimits.t, mf : int) : StatsLimits.t = {
    maxSamples = #maxSamples base,
    maxFeatures = mf,
    maxGroups = #maxGroups base,
    maxChains = #maxChains base,
    maxDraws = #maxDraws base,
    maxTreeDepth = #maxTreeDepth base,
    maxFormulaDepth = #maxFormulaDepth base,
    maxFormulaTerms = #maxFormulaTerms base,
    maxLag = #maxLag base,
    maxOrder = #maxOrder base,
    maxIter = #maxIter base,
    maxExactStates = #maxExactStates base,
    maxBytes = #maxBytes base,
    maxJsonDepth = #maxJsonDepth base
  }

  fun withDrawsLimit (base : StatsLimits.t, md : int) : StatsLimits.t = {
    maxSamples = #maxSamples base,
    maxFeatures = #maxFeatures base,
    maxGroups = #maxGroups base,
    maxChains = #maxChains base,
    maxDraws = md,
    maxTreeDepth = #maxTreeDepth base,
    maxFormulaDepth = #maxFormulaDepth base,
    maxFormulaTerms = #maxFormulaTerms base,
    maxLag = #maxLag base,
    maxOrder = #maxOrder base,
    maxIter = #maxIter base,
    maxExactStates = #maxExactStates base,
    maxBytes = #maxBytes base,
    maxJsonDepth = #maxJsonDepth base
  }

  fun withBytesLimit (base : StatsLimits.t, mb : IntInf.int) : StatsLimits.t = {
    maxSamples = #maxSamples base,
    maxFeatures = #maxFeatures base,
    maxGroups = #maxGroups base,
    maxChains = #maxChains base,
    maxDraws = #maxDraws base,
    maxTreeDepth = #maxTreeDepth base,
    maxFormulaDepth = #maxFormulaDepth base,
    maxFormulaTerms = #maxFormulaTerms base,
    maxLag = #maxLag base,
    maxOrder = #maxOrder base,
    maxIter = #maxIter base,
    maxExactStates = #maxExactStates base,
    maxBytes = mb,
    maxJsonDepth = #maxJsonDepth base
  }

  fun putU32LE (arr : Word8Array.array, off : int, v : int) : unit =
    let val w = Word.fromInt v
    in
      Word8Array.update (arr, off, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))));
      Word8Array.update (arr, off + 1, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      Word8Array.update (arr, off + 2, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))));
      Word8Array.update (arr, off + 3, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w24), 0wxFF))))
    end

  fun putU64LE (arr : Word8Array.array, off : int, v : IntInf.int) : unit =
    let
      val b256 = IntInf.fromInt 256
      fun lp (i, rem) =
        if i >= 8 then ()
        else
          (Word8Array.update (arr, off + i, Word8.fromInt (IntInf.toInt (IntInf.mod (rem, b256))));
           lp (i + 1, IntInf.div (rem, b256)))
    in
      lp (0, v)
    end

  fun mkRstatRaw (metaStr : string, weightsBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val metaBytes = Byte.stringToBytes metaStr
      val hdr = Word8Array.array (24, 0w0)
      val () =
        (Word8Array.update (hdr, 0, Word8.fromInt (Char.ord #"R"));
         Word8Array.update (hdr, 1, Word8.fromInt (Char.ord #"S"));
         Word8Array.update (hdr, 2, Word8.fromInt (Char.ord #"T"));
         Word8Array.update (hdr, 3, Word8.fromInt (Char.ord #"1"));
         putU32LE (hdr, 4, 1);
         putU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes));
         putU64LE (hdr, 16, IntInf.fromInt (Word8Vector.length weightsBytes)))
    in
      Word8Vector.concat [Word8Array.vector hdr, metaBytes, weightsBytes]
    end

  (* 1. Formula expansion & nesting bombs *)
  fun bomb1FormulaBombs () : bool =
    let
      val powBombDefault = "y ~ (a + b + c + d + e + f + g + h + i + j + k + l)^8"
      val powBomb10 = "y ~ (a + b + c + d + e + f + g + h + i + j)^8"
      val crossBomb = "y ~ (a+b+c+d+e)*(f+g+h+i+j)*(k+l+m+n+o)*(p+q+r+s+t)"
      val deepParens = "y ~ " ^ BombHarness.repeatStr ("(", 100) ^ "x" ^ BombHarness.repeatStr (")", 100)
      val deepIdent = "y ~ I(" ^ BombHarness.repeatStr ("(", 100) ^ "x + 1" ^ BombHarness.repeatStr (")", 100) ^ ")"
    in
      expectStats ("formula-pow12-expansion-bomb", [E.LimitExceeded, E.InvalidFormula],
        fn () => StatsFormula.parseWithLimits lim powBombDefault)
      andalso expectStats ("formula-pow10-expansion-bomb", [E.LimitExceeded, E.InvalidFormula],
        fn () => StatsFormula.parseWithLimits (withFormulaTermsLimit (lim, 500)) powBomb10)
      andalso expectStats ("formula-cross-expansion-bomb", [E.LimitExceeded, E.InvalidFormula],
        fn () => StatsFormula.parseWithLimits lim crossBomb)
      andalso expectStats ("formula-deep-parens-bomb", [E.LimitExceeded, E.InvalidFormula],
        fn () => StatsFormula.parseWithLimits lim deepParens)
      andalso expectStats ("formula-deep-ident-bomb", [E.LimitExceeded, E.InvalidFormula],
        fn () => StatsFormula.parseWithLimits lim deepIdent)
    end

  (* 2. .rstat header, JSON nesting, and SafeTensors shape-lie bombs *)
  fun bomb2RstatBombs () : bool =
    let
      val drawsBomb = mkRstatRaw (
        "{\"format\":\"rstat\",\"model_type\":\"InferenceData\",\"params\":{\"n_chains\":2,\"n_draws\":1000000000},\"version\":1}",
        Word8Vector.fromList [])
      val chainsBomb = mkRstatRaw (
        "{\"format\":\"rstat\",\"model_type\":\"InferenceData\",\"params\":{\"n_chains\":100000,\"n_draws\":4},\"version\":1}",
        Word8Vector.fromList [])
      val featBomb = mkRstatRaw (
        "{\"format\":\"rstat\",\"model_type\":\"Ols\",\"params\":{\"n_samples\":10,\"n_features\":1000000000},\"version\":1}",
        Word8Vector.fromList [])
      val openArr = BombHarness.repeatStr ("[", 600)
      val closeArr = BombHarness.repeatStr ("]", 600)
      val deepRstat = mkRstatRaw (
        "{\"format\":\"rstat\",\"model_type\":\"Ols\",\"params\":{\"n_samples\":1,\"n_features\":1,\"bomb\":" ^
        openArr ^ "0" ^ closeArr ^ "},\"version\":1}",
        Word8Vector.fromList [])

      (* Streaming .rstat lying SafeTensors header without payload *)
      val stLieJson = "{\"params\":{\"dtype\":\"F64\",\"shape\":[50000000],\"data_offsets\":[0,400000000]}}"
      val stLieJsonBytes = Byte.stringToBytes stLieJson
      val stLieBuf = Word8Array.array (8 + Word8Vector.length stLieJsonBytes, 0w0)
      val () = putU64LE (stLieBuf, 0, IntInf.fromInt (Word8Vector.length stLieJsonBytes))
      val () = Word8Array.copyVec {src = stLieJsonBytes, dst = stLieBuf, di = 8}
      val stLiePrefix = Word8Array.vector stLieBuf
      val metaStr = "{\"format\":\"rstat\",\"model_type\":\"Ols\",\"params\":{\"n_samples\":10,\"n_features\":2},\"version\":1}"
      val metaBytes = Byte.stringToBytes metaStr
      val wLen = IntInf.+ (IntInf.fromInt (Word8Vector.length stLiePrefix), IntInf.fromInt 400000000)
      val rstatPrefix =
        let
          val hdr = Word8Array.array (24, 0w0)
          val () =
            (Word8Array.update (hdr, 0, Word8.fromInt (Char.ord #"R"));
             Word8Array.update (hdr, 1, Word8.fromInt (Char.ord #"S"));
             Word8Array.update (hdr, 2, Word8.fromInt (Char.ord #"T"));
             Word8Array.update (hdr, 3, Word8.fromInt (Char.ord #"1"));
             putU32LE (hdr, 4, 1);
             putU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes));
             putU64LE (hdr, 16, wLen))
        in
          Word8Vector.concat [Word8Array.vector hdr, metaBytes, stLiePrefix]
        end
      val pLen = Word8Vector.length rstatPrefix
      val totLen = IntInf.+ (IntInf.fromInt 24, IntInf.+ (IntInf.fromInt (Word8Vector.length metaBytes), wLen))
      val lieSrc = ByteSource.fromReader {
        size = totLen,
        readAt = fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
            raise Fail "inspectSource read beyond header!"
          else
            let
              val start = IntInf.toInt off
              val avail = Int.max (0, Int.min (len, pLen - start))
            in
              if avail <= 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (rstatPrefix, start, SOME avail))
            end,
        close = fn () => ()
      }
      val okLie =
        expectStats ("rstat-inspectSource-shape-lie", [E.LimitExceeded],
          fn () => StatsPersist.inspectSource lim lieSrc)
        andalso expectStats ("rstat-readSource-shape-lie", [E.LimitExceeded],
          fn () => StatsPersist.readSource lim lieSrc)
      val () = ByteSource.close lieSrc
    in
      expectStats ("rstat-ndraws-1e9-inspect", [E.LimitExceeded], fn () => StatsPersist.inspectHeader lim drawsBomb)
      andalso expectStats ("rstat-ndraws-1e9-decode", [E.LimitExceeded], fn () => StatsPersist.decode lim drawsBomb)
      andalso expectStats ("rstat-nchains-1e5-inspect", [E.LimitExceeded], fn () => StatsPersist.inspectHeader lim chainsBomb)
      andalso expectStats ("rstat-nfeatures-1e9-inspect", [E.LimitExceeded], fn () => StatsPersist.inspectHeader lim featBomb)
      andalso expectStats ("rstat-json-depth-600-inspect", [E.LimitExceeded], fn () => StatsPersist.inspectHeader lim deepRstat)
      andalso expectStats ("rstat-json-depth-600-decode", [E.LimitExceeded], fn () => StatsPersist.decode lim deepRstat)
      andalso okLie
    end

  (* 3. ArviZ JSON and .npz bombs *)
  fun bomb3ArvizBombs () : bool =
    let
      val openArr = BombHarness.repeatStr ("[", 600)
      val closeArr = BombHarness.repeatStr ("]", 600)
      val deepJson = "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":" ^
        openArr ^ "1.0" ^ closeArr ^ "}}}}"
      val nanJson = "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,NaN]]}}}}"
      val infJson = "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,1e500]]}}}}"
      val raggedJson = "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,2.0],[3.0]]}}}}"
      val badZipArchive = Byte.stringToBytes "PK\003\004CORRUPT"
      val npzChainBombJson = "{\"format\":\"arviz-npz\",\"version\":1,\"n_chains\":100000,\"n_draws\":4}"
      val emptyNpz = TensorNpz.encode {compress = false} []
    in
      expectStats ("arviz-json-depth-600", [E.LimitExceeded],
        fn () => StatsArvizJson.decode lim deepJson)
      andalso expectStats ("arviz-json-nan-draw", [E.InvalidFormat, E.NonFiniteInput],
        fn () => StatsArvizJson.decode lim nanJson)
      andalso expectStats ("arviz-json-inf-draw", [E.NonFiniteInput, E.InvalidFormat],
        fn () => StatsArvizJson.decode lim infJson)
      andalso expectStats ("arviz-json-ragged-shape", [E.ShapeMismatch, E.InvalidFormat],
        fn () => StatsArvizJson.decode lim raggedJson)
      andalso expectStats ("arviz-npz-nchains-1e5", [E.LimitExceeded],
        fn () => StatsArvizJson.decodeNpz lim {json = npzChainBombJson, npz = emptyNpz})
      andalso expectStats ("arviz-archive-corrupt-zip", [E.InvalidFormat],
        fn () => StatsArvizJson.decodeArchive lim badZipArchive)
    end

  (* 4. CmdStan CSV streaming bombs via virtual ByteSource *)
  fun mkVirtualCsvSource (header : string, rowStr : string, nRows : int, maxReadEnd : IntInf.int option) : ByteSource.source =
    let
      val hdrBytes = Byte.stringToBytes header
      val rowBytes = Byte.stringToBytes rowStr
      val hLen = Word8Vector.length hdrBytes
      val rLen = Word8Vector.length rowBytes
      val totalBytes = IntInf.+ (IntInf.fromInt hLen, IntInf.* (IntInf.fromInt nRows, IntInf.fromInt rLen))
    in
      ByteSource.fromReader {
        size = totalBytes,
        readAt = fn (off, len) =>
          let
            val () =
              case maxReadEnd of
                SOME cap =>
                  if IntInf.> (IntInf.+ (off, IntInf.fromInt len), cap) then
                    raise Fail "CmdStan CSV reader buffered beyond streaming bound!"
                  else ()
              | NONE => ()
          in
            if IntInf.>= (off, totalBytes) then Word8Vector.fromList []
            else
              let
                val rem = IntInf.- (totalBytes, off)
                val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
                val hLenInf = IntInf.fromInt hLen
                val rLenInf = IntInf.fromInt rLen
              in
                Word8Vector.tabulate (takeN, fn i =>
                  let val pos = IntInf.+ (off, IntInf.fromInt i)
                  in
                    if IntInf.< (pos, hLenInf) then
                      Word8Vector.sub (hdrBytes, IntInf.toInt pos)
                    else
                      let
                        val bodyPos = IntInf.- (pos, hLenInf)
                        val colOff = IntInf.toInt (IntInf.mod (bodyPos, rLenInf))
                      in
                        Word8Vector.sub (rowBytes, colOff)
                      end
                  end)
              end
          end,
        close = fn () => ()
      }
    end

  (* Virtual source for a wide header line generated on the fly *)
  fun mkWideHeaderCsvSource (tokStr : string, nCols : int) : ByteSource.source =
    let
      val tok = Byte.stringToBytes tokStr
      val tLen = Word8Vector.length tok
      val totalBytes = IntInf.fromInt (nCols * tLen)
    in
      ByteSource.fromReader {
        size = totalBytes,
        readAt = fn (off, len) =>
          if IntInf.> (off, IntInf.fromInt (8 * 1024 * 1024)) then
            raise Fail "wide CSV header read too far!"
          else if IntInf.>= (off, totalBytes) then Word8Vector.fromList []
          else
            let
              val rem = IntInf.- (totalBytes, off)
              val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
              val start = IntInf.toInt off
            in
              Word8Vector.tabulate (takeN, fn i =>
                let val pos = start + i
                in
                  if pos = nCols * tLen - 1 then Word8.fromInt (Char.ord #"\n")
                  else Word8Vector.sub (tok, pos mod tLen)
                end)
            end,
        close = fn () => ()
      }
    end

  (* Virtual source for `nCols` unique `p.000001..p.<nCols>` (9 bytes/col) + 1 draw row (4 bytes/col) *)
  fun mkWideArrayCsvSource (nCols : int) : ByteSource.source =
    let
      val hdrBytes = IntInf.* (IntInf.fromInt nCols, IntInf.fromInt 9)
      val rowBytes = IntInf.* (IntInf.fromInt nCols, IntInf.fromInt 4)
      val totalBytes = IntInf.+ (hdrBytes, rowBytes)
      val d0 = Char.ord #"0"
      fun hdrByteAt (col : int, k : int) : Word8.word =
        case k of
          0 => Word8.fromInt (Char.ord #"p")
        | 1 => Word8.fromInt (Char.ord #".")
        | 8 => Word8.fromInt (Char.ord (if col = nCols - 1 then #"\n" else #","))
        | _ =>
            let
              val v = col + 1
              val pow =
                case k of
                  2 => 100000
                | 3 => 10000
                | 4 => 1000
                | 5 => 100
                | 6 => 10
                | _ => 1
            in
              Word8.fromInt (d0 + ((v div pow) mod 10))
            end
    in
      ByteSource.fromReader {
        size = totalBytes,
        readAt = fn (off, len) =>
          if IntInf.>= (off, totalBytes) then Word8Vector.fromList []
          else
            let
              val rem = IntInf.- (totalBytes, off)
              val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
            in
              Word8Vector.tabulate (takeN, fn i =>
                let val pos = IntInf.+ (off, IntInf.fromInt i)
                in
                  if IntInf.< (pos, hdrBytes) then
                    let val p = IntInf.toInt pos
                    in hdrByteAt (p div 9, p mod 9) end
                  else
                    let
                      val bp = IntInf.toInt (IntInf.- (pos, hdrBytes))
                      val col = bp div 4
                      val k = bp mod 4
                    in
                      case k of
                        0 => Word8.fromInt (Char.ord #"1")
                      | 1 => Word8.fromInt (Char.ord #".")
                      | 2 => Word8.fromInt (Char.ord #"5")
                      | _ => Word8.fromInt (Char.ord (if col = nCols - 1 then #"\n" else #","))
                    end
                end)
            end,
        close = fn () => ()
      }
    end

  (* Virtual source for `nCols` unique base-26 columns (5 bytes/col) + 1 draw row (2 bytes/col) *)
  fun mkWideScalarCsvSource (nCols : int) : ByteSource.source =
    let
      val hdrBytes = IntInf.* (IntInf.fromInt nCols, IntInf.fromInt 5)
      val rowBytes = IntInf.* (IntInf.fromInt nCols, IntInf.fromInt 2)
      val totalBytes = IntInf.+ (hdrBytes, rowBytes)
      val a0 = Char.ord #"a"
      fun hdrByteAt (col : int, k : int) : Word8.word =
        case k of
          4 => Word8.fromInt (Char.ord (if col = nCols - 1 then #"\n" else #","))
        | _ =>
            let
              val pow = case k of 0 => 17576 | 1 => 676 | 2 => 26 | _ => 1
            in
              Word8.fromInt (a0 + ((col div pow) mod 26))
            end
    in
      ByteSource.fromReader {
        size = totalBytes,
        readAt = fn (off, len) =>
          if IntInf.>= (off, totalBytes) then Word8Vector.fromList []
          else
            let
              val rem = IntInf.- (totalBytes, off)
              val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
            in
              Word8Vector.tabulate (takeN, fn i =>
                let val pos = IntInf.+ (off, IntInf.fromInt i)
                in
                  if IntInf.< (pos, hdrBytes) then
                    let val p = IntInf.toInt pos
                    in hdrByteAt (p div 5, p mod 5) end
                  else
                    let
                      val bp = IntInf.toInt (IntInf.- (pos, hdrBytes))
                      val col = bp div 2
                      val k = bp mod 2
                    in
                      if k = 0 then Word8.fromInt (Char.ord #"1")
                      else Word8.fromInt (Char.ord (if col = nCols - 1 then #"\n" else #","))
                    end
                end)
            end,
        close = fn () => ()
      }
    end

  fun bomb4StanCsvBombs () : bool =
    let
      val size1G = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt (1024 * 1024))
      val zeroCap = SOME (IntInf.fromInt 0)
      val streamCap = SOME (IntInf.fromInt 262144)

      val sWide100k = mkWideHeaderCsvSource ("c00001,", 100000)
      val okWide100k = expectStats ("stancsv-100k-cols", [E.LimitExceeded],
        fn () => StatsStanCsv.readSource (withFeaturesLimit (lim, 4096)) sWide100k)
      val () = ByteSource.close sWide100k

      val sOk100k = mkWideArrayCsvSource 100000
      val csvOk100k = StatsStanCsv.readSource lim sOk100k
      val () = ByteSource.close sOk100k
      val okRead100k =
        #nChains (#idata csvOk100k) = 1
        andalso #nDraws (#idata csvOk100k) = 1
        andalso (case #posterior (#idata csvOk100k) of
                   [("p", t)] => T.shape t = [1, 1, 100000]
                 | _ => false)

      val sWide300k = mkWideScalarCsvSource 300000
      val okWide300k = expectStats ("stancsv-300k-cols-maxBytes-prealloc", [E.LimitExceeded],
        fn () => StatsStanCsv.readSource (withBytesLimit (lim, IntInf.fromInt 2200000)) sWide300k)
      val () = ByteSource.close sWide300k

      val sWide1M = mkWideHeaderCsvSource ("x,", 1050000)
      val okWide1M = expectStats ("stancsv-1.05M-cols-default-limit", [E.LimitExceeded],
        fn () => StatsStanCsv.readSource lim sWide1M)
      val () = ByteSource.close sWide1M

      val sBig = ByteSource.fromReader {
        size = size1G,
        readAt = fn _ => raise Fail "exceeded maxBytes without early check!",
        close = fn () => ()
      }
      val okBig = expectStats ("stancsv-1gb-maxBytes", [E.LimitExceeded],
        fn () => StatsStanCsv.readSource lim sBig)
      val () = ByteSource.close sBig

      val sManyDraws = mkVirtualCsvSource ("mu\n", "1.0\n", 100000, streamCap)
      val okDraws = expectStats ("stancsv-maxDraws", [E.LimitExceeded],
        fn () => StatsStanCsv.readSource (withDrawsLimit (lim, 500)) sManyDraws)
      val () = ByteSource.close sManyDraws

      val chainSrcs = List.tabulate (65, fn _ => ByteSource.fromBytes (Byte.stringToBytes "mu\n1.0\n"))
      val okChains = expectStats ("stancsv-65-chains-gt-64", [E.LimitExceeded],
        fn () => StatsStanCsv.readSources lim chainSrcs)
      val () = List.app ByteSource.close chainSrcs

      val sNan = mkVirtualCsvSource ("mu,sigma\n", "1.0,NaN\n", 1, streamCap)
      val okNan = expectStats ("stancsv-nan-draw", [E.NonFiniteInput],
        fn () => StatsStanCsv.readSource lim sNan)
      val () = ByteSource.close sNan

      val sInf = mkVirtualCsvSource ("mu,sigma\n", "1.0,inf\n", 1, streamCap)
      val okInf = expectStats ("stancsv-inf-draw", [E.NonFiniteInput],
        fn () => StatsStanCsv.readSource lim sInf)
      val () = ByteSource.close sInf

      val sTrunc = mkVirtualCsvSource ("mu,sigma,tau\n", "1.0,2.0\n", 1, streamCap)
      val okTrunc = expectStats ("stancsv-truncated-row", [E.InvalidFormat],
        fn () => StatsStanCsv.readSource lim sTrunc)
      val () = ByteSource.close sTrunc
      val _ = zeroCap
    in
      okWide100k andalso okRead100k andalso okWide300k andalso okWide1M andalso okBig andalso okDraws andalso okChains andalso okNan andalso okInf andalso okTrunc
    end

  (* 5. Exact Fisher r x c, permutation state cap, and factorial ANOVA budget caps *)
  fun bomb5CombinatorialStateCaps () : bool =
    let
      val bigRxCTable = Vector.fromList [
        Vector.fromList [50, 50, 50, 50],
        Vector.fromList [50, 50, 50, 50],
        Vector.fromList [50, 50, 50, 50],
        Vector.fromList [50, 50, 50, 50]
      ]
      val hugeRxCTable = Vector.fromList [
        Vector.fromList [25000000, 25000000, 25000000, 25000000],
        Vector.fromList [25000000, 25000000, 25000000, 25000000],
        Vector.fromList [25000000, 25000000, 25000000, 25000000],
        Vector.fromList [25000000, 25000000, 25000000, 25000000]
      ]
      val smallRxCTable = Vector.fromList [
        Vector.fromList [10, 10, 10],
        Vector.fromList [10, 10, 10],
        Vector.fromList [10, 10, 10]
      ]
      val xs20 = RealVector.tabulate (20, fn i => Real.fromInt i)
      val ys20 = RealVector.tabulate (20, fn i => Real.fromInt (i + 1))
      fun diffMeans (a, b) =
        let
          fun mean v = RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v)
        in
          mean a - mean b
        end
      val yFact = Vector.tabulate (10, fn i => Real.fromInt (i + 1))
      val factors10 = Vector.tabulate (10, fn fi =>
        Vector.tabulate (10, fn i => (i + fi) mod 5))
    in
      expectStats ("fisher-rxc-4x4-default-maxExactStates", [E.LimitExceeded],
        fn () => HypothesisTest.fisherExactRxCWithLimits lim {exactOnly = true, seed = 0w1} bigRxCTable)
      andalso expectStats ("fisher-rxc-4x4-400M-total-prealloc", [E.LimitExceeded],
        fn () => HypothesisTest.fisherExactRxCWithLimits lim {exactOnly = true, seed = 0w1} hugeRxCTable)
      andalso expectStats ("fisher-rxc-3x3-tight-maxExactStates", [E.LimitExceeded],
        fn () => HypothesisTest.fisherExactRxCWithLimits (withExactStateCap (lim, 50)) {exactOnly = true, seed = 0w1} smallRxCTable)
      andalso expectStats ("permutation-20-20-maxExactStates", [E.LimitExceeded],
        fn () => Resample.permutationTestWithLimits lim
                   {exactOnly = true, nResamples = 1000, alternative = HypothesisTest.TwoSided, seed = 0w1}
                   diffMeans (xs20, ys20))
      andalso expectStats ("anovaFactorial-maxFeatures-prealloc", [E.LimitExceeded],
        fn () => HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeIII} {y = yFact, factors = factors10})
    end

  (* 6. NonFiniteInput fast-fail across 7 estimators + Kalman filter NaN safety *)
  fun bomb6NonFiniteAndKalmanNaN () : bool =
    let
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val xClean = T.fromList D.f64 ([8, 2], [
        1.0, 0.5,  1.0, 1.0,  1.0, 1.5,  1.0, 2.0,
        1.0, 2.5,  1.0, 3.0,  1.0, 3.5,  1.0, 4.0
      ])
      val xNan = T.fromList D.f64 ([8, 2], [
        1.0, 0.5,  1.0, nanVal,  1.0, 1.5,  1.0, 2.0,
        1.0, 2.5,  1.0, 3.0,     1.0, 3.5,  1.0, 4.0
      ])
      val xInf = T.fromList D.f64 ([8, 2], [
        1.0, 0.5,  1.0, infVal,  1.0, 1.5,  1.0, 2.0,
        1.0, 2.5,  1.0, 3.0,     1.0, 3.5,  1.0, 4.0
      ])
      val yClean = T.fromList D.f64 ([8], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
      val yNan = T.fromList D.f64 ([8], [1.0, nanVal, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
      val yInf = T.fromList D.f64 ([8], [1.0, infVal, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])

      val grp8 = T.fromList D.i64 ([8], List.map Int64.fromInt [0, 0, 1, 1, 2, 2, 3, 3])
      val ev8 = T.fromList D.i64 ([8], List.map Int64.fromInt [1, 1, 0, 1, 1, 0, 1, 1])

      val gx = T.fromList D.f64 ([8], [0.0, 0.14, 0.28, 0.42, 0.57, 0.71, 0.85, 1.0])
      val gxNan = T.fromList D.f64 ([8], [0.0, nanVal, 0.28, 0.42, 0.57, 0.71, 0.85, 1.0])

      val ts60 = T.fromRealVector ([60], RealVector.tabulate (60, fn i =>
        if i = 15 then nanVal else 0.01 * Real.fromInt ((i mod 7) - 3)))
      val ts60Inf = T.fromRealVector ([60], RealVector.tabulate (60, fn i =>
        if i = 15 then infVal else 0.01 * Real.fromInt ((i mod 7) - 3)))

      val bmClean = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (T.scalar D.f64 0.0),
            sigma = Autograd.const (T.scalar D.f64 1.0)
          } (p "mu"),
        pointwiseLogLik = NONE,
        generated = NONE
      }

      (* StateSpace.kalmanFilter handles legitimate NaN missing observations safely *)
      val ssm = {
        Z = StateSpace.TimeInvariant (T.ones D.f64 [1, 1]),
        T = StateSpace.TimeInvariant (T.ones D.f64 [1, 1]),
        R = StateSpace.TimeInvariant (T.ones D.f64 [1, 1]),
        Q = StateSpace.TimeInvariant (T.full D.f64 ([1, 1], 0.5)),
        H = StateSpace.TimeInvariant (T.full D.f64 ([1, 1], 0.5)),
        d = NONE, c = NONE,
        a1 = T.zeros D.f64 [1],
        P1 = T.ones D.f64 [1, 1],
        diffuse = false
      }
      val yMissing = T.fromRealVector ([5, 1], RealVector.fromList [1.0, nanVal, 2.5, nanVal, 4.0])
      val kf = StateSpace.kalmanFilter ssm yMissing
      val ySsmInf = T.fromRealVector ([3, 1], RealVector.fromList [1.0, infVal, 2.0])
      val kalmanOk =
        Real.isFinite (#logLik kf)
        andalso T.shape (#filteredStates kf) = [5, 1]
        andalso T.get (#obsMask kf, [0, 0])
        andalso not (T.get (#obsMask kf, [1, 0]))
        andalso not (T.get (#obsMask kf, [3, 0]))
    in
      expectStats ("ols-nan-x", [E.NonFiniteInput], fn () =>
        Regression.fitOls {x = xNan, y = yClean, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05})
      andalso expectStats ("ols-inf-y", [E.NonFiniteInput], fn () =>
        Regression.fitOls {x = xClean, y = yInf, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05})
      andalso expectStats ("glm-nan-x", [E.NonFiniteInput], fn () =>
        Glm.fit {family = Glm.FamGaussian, link = Glm.LinkCanonical, x = xNan, y = yClean, trials = NONE, weights = NONE, offset = NONE, xInflate = NONE, featureNames = NONE, covType = Regression.CovClassical, maxIter = 20, tol = 1.0e~6, alpha = 0.05})
      andalso expectStats ("glm-inf-y", [E.NonFiniteInput], fn () =>
        Glm.fit {family = Glm.FamGaussian, link = Glm.LinkCanonical, x = xClean, y = yInf, trials = NONE, weights = NONE, offset = NONE, xInflate = NONE, featureNames = NONE, covType = Regression.CovClassical, maxIter = 20, tol = 1.0e~6, alpha = 0.05})
      andalso expectStats ("gam-nan-smooth", [E.NonFiniteInput], fn () =>
        Gam.fitGam {family = Glm.FamGaussian, link = Glm.LinkCanonical, y = yClean, xParametric = NONE, parametricNames = NONE, smooths = [Gam.Cubic {name = "s(x)", x = gxNan, k = 4}], weights = NONE, offset = NONE, criterion = Gam.CritReml, fixedLambda = NONE, maxIter = 20, tol = 1.0e~6, alpha = 0.05})
      andalso expectStats ("gam-inf-y", [E.NonFiniteInput], fn () =>
        Gam.fitGam {family = Glm.FamGaussian, link = Glm.LinkCanonical, y = yInf, xParametric = NONE, parametricNames = NONE, smooths = [Gam.Cubic {name = "s(x)", x = gx, k = 4}], weights = NONE, offset = NONE, criterion = Gam.CritReml, fixedLambda = NONE, maxIter = 20, tol = 1.0e~6, alpha = 0.05})
      andalso expectStats ("lmer-nan-x", [E.NonFiniteInput], fn () =>
        MixedEffects.fitLmer {reml = true, x = xNan, y = yClean, random = [MixedEffects.RandomIntercept {name = "g", group = grp8}], weights = NONE, offset = NONE, featureNames = NONE, maxIter = 50, tol = 1.0e~6, alpha = 0.05})
      andalso expectStats ("lmer-inf-y", [E.NonFiniteInput], fn () =>
        MixedEffects.fitLmer {reml = true, x = xClean, y = yInf, random = [MixedEffects.RandomIntercept {name = "g", group = grp8}], weights = NONE, offset = NONE, featureNames = NONE, maxIter = 50, tol = 1.0e~6, alpha = 0.05})
      andalso expectStats ("cox-nan-x", [E.NonFiniteInput], fn () =>
        Survival.fitCoxPh {time = yClean, event = ev8, x = xNan, startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE, robust = false, tieMethod = Survival.TieEfron, ridge = 0.0, featureNames = NONE, alpha = 0.05, maxIter = 20, tol = 1.0e~6})
      andalso expectStats ("cox-inf-time", [E.NonFiniteInput], fn () =>
        Survival.fitCoxPh {time = yInf, event = ev8, x = xClean, startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE, robust = false, tieMethod = Survival.TieEfron, ridge = 0.0, featureNames = NONE, alpha = 0.05, maxIter = 20, tol = 1.0e~6})
      andalso expectStats ("garch-nan-y", [E.NonFiniteInput], fn () =>
        TimeSeries.fitGarch {model = TimeSeries.Garch, dist = TimeSeries.InnovNormal, p = 1, q = 1, meanOrder = 0, includeMean = true} ts60)
      andalso expectStats ("garch-inf-y", [E.NonFiniteInput], fn () =>
        TimeSeries.fitGarch {model = TimeSeries.Garch, dist = TimeSeries.InnovNormal, p = 1, q = 1, meanOrder = 0, includeMean = true} ts60Inf)
      andalso expectStats ("bayesGlm-nan-x", [E.NonFiniteInput], fn () =>
        BayesModel.bayesGlm {family = Glm.FamGaussian, link = Glm.LinkCanonical, x = xNan, y = yClean, priorScale = 2.5, featureNames = NONE})
      andalso expectStats ("bayes-eval-nan-u", [E.NonFiniteInput], fn () =>
        BayesModel.evalUnconstrained bmClean (T.fromList D.f64 ([1], [nanVal])))
      andalso expectStats ("bayes-eval-inf-u", [E.NonFiniteInput], fn () =>
        BayesModel.evalUnconstrained bmClean (T.fromList D.f64 ([1], [infVal])))
      andalso expectStats ("kalman-inf-y-rejected", [E.NonFiniteInput], fn () =>
        StateSpace.kalmanFilter ssm ySsmInf)
      andalso kalmanOk
    end

  (* 7. Bounded-memory streaming inside strict 16 MiB heap:
        4 chains x 2,000 draws x 22 columns via virtual ByteSource
        -> StatsStanCsv.readSources / readSource -> McmcDiag.summarize *)
  fun bomb7Bounded16MibStanCsvStreaming () : bool =
    let
      val nChains = 4
      val nDraws = 2000
      val headerLine =
        "# model = hierarchical_16mib_proof\n" ^
        "lp__,accept_stat__,stepsize__,treedepth__,n_leapfrog__,divergent__,energy__," ^
        "mu,sigma,tau,theta.1,theta.2,theta.3,theta.4,theta.5,theta.6,theta.7,theta.8,theta.9,theta.10,theta.11,theta.12\n"
      (* Two alternating finite draw rows per chain (22 columns each) *)
      fun makeChainSource (c : int) : ByteSource.source =
        let
          val s = Real.toString (0.1 * Real.fromInt c)
          val rowA =
            "-12.50,0.92,0.125,3,7,0,14.20," ^
            "1.10,0.85,0.42,0.11,0.22,0.33,0.44,0.55,0.66,0.77,0.88,0.99,1.01,1.12,1.23\n"
          val rowB =
            "-12.10,0.88,0.125,3,7,0,13.90," ^
            "1.30,0.95,0.48,0.15,0.25,0.35,0.45,0.55,0.65,0.75,0.85,0.95,1.05,1.15,1.25\n"
          val rowC =
            "-12.30,0.90,0.125,3,7,0,14.05," ^
            "1.20,0.90,0.45,0.13,0.23,0.33,0.43,0.53,0.63,0.73,0.83,0.93,1.03,1.13,1.23\n"
          val hdrB = Byte.stringToBytes (headerLine ^ "# chain = " ^ s ^ "\n")
          (* Pad all 3 rows to identical byte length via trailing space? No, keep exact equal length! *)
          val rAB = Byte.stringToBytes rowA
          val rBB = Byte.stringToBytes rowB
          val rCB = Byte.stringToBytes rowC
          val () =
            if Word8Vector.length rAB <> Word8Vector.length rBB
               orelse Word8Vector.length rAB <> Word8Vector.length rCB then
              raise Fail "row templates must have identical length"
            else ()
          val hLen = Word8Vector.length hdrB
          val rLen = Word8Vector.length rAB
          val totalBytes = IntInf.+ (IntInf.fromInt hLen, IntInf.* (IntInf.fromInt nDraws, IntInf.fromInt rLen))
        in
          ByteSource.fromReader {
            size = totalBytes,
            readAt = fn (off, len) =>
              if IntInf.>= (off, totalBytes) then Word8Vector.fromList []
              else
                let
                  val rem = IntInf.- (totalBytes, off)
                  val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
                  val hLenInf = IntInf.fromInt hLen
                  val rLenInf = IntInf.fromInt rLen
                in
                  Word8Vector.tabulate (takeN, fn i =>
                    let val pos = IntInf.+ (off, IntInf.fromInt i)
                    in
                      if IntInf.< (pos, hLenInf) then
                        Word8Vector.sub (hdrB, IntInf.toInt pos)
                      else
                        let
                          val bodyPos = IntInf.- (pos, hLenInf)
                          val rowIdx = IntInf.toInt (IntInf.div (bodyPos, rLenInf))
                          val colOff = IntInf.toInt (IntInf.mod (bodyPos, rLenInf))
                          val pick = (rowIdx + c) mod 3
                        in
                          if pick = 0 then Word8Vector.sub (rAB, colOff)
                          else if pick = 1 then Word8Vector.sub (rBB, colOff)
                          else Word8Vector.sub (rCB, colOff)
                        end
                    end)
                end,
            close = fn () => ()
          }
        end

      (* Test single-chain readSource first *)
      val sSingle = makeChainSource 0
      val singleCsv = StatsStanCsv.readSource lim sSingle
      val () = ByteSource.close sSingle
      val singleSummary = McmcDiag.summarize {hdiProb = 0.90} (#idata singleCsv)

      (* Test 4-chain readSources (4 x 2,000 x 22 = 176,000 cells) + McmcDiag.summarize inside 16 MiB heap *)
      val srcs = List.tabulate (nChains, makeChainSource)
      val multiCsv = StatsStanCsv.readSources lim srcs
      val () = List.app ByteSource.close srcs
      val idata = #idata multiCsv
      val summary = McmcDiag.summarize {hdiProb = 0.90} idata
      val thetaOpt = List.find (fn (nm, _) => nm = "theta") (#posterior idata)
      val thetaShapeOk =
        case thetaOpt of
          SOME (_, t) => T.shape t = [nChains, nDraws, 12]
        | NONE => false
      val diagOk =
        Vector.length summary = 15
        andalso Vector.all (fn r : McmcDiag.param_summary =>
          Real.isFinite (#mean r) andalso Real.isFinite (#rHat r) andalso Real.isFinite (#essBulk r)) summary
    in
      #nChains (#idata singleCsv) = 1
      andalso #nDraws (#idata singleCsv) = nDraws
      andalso Vector.length singleSummary = 15
      andalso #nChains idata = nChains
      andalso #nDraws idata = nDraws
      andalso thetaShapeOk
      andalso diagOk
    end

  (* 8. Mcmc.sampleEnsemble nWalkers > maxChains pre-allocation rejection *)
  fun bomb8EnsembleWalkerCap () : bool =
    let
      val bm = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (T.scalar D.f64 0.0),
            sigma = Autograd.const (T.scalar D.f64 1.0)
          } (p "mu"),
        pointwiseLogLik = NONE,
        generated = NONE
      }
    in
      expectStats ("mcmc-ensemble-65-walkers-gt-maxChains", [E.LimitExceeded],
        fn () => Mcmc.sampleEnsemble {
          nWalkers = 65, nWarmup = 10, nDraws = 10, stretchA = 2.0, seed = 0w1
        } bm)
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "stats-bomb-bound",
      checks = [
        ("formula-expansion-and-nesting-bombs", bomb1FormulaBombs),
        ("rstat-header-depth-and-shape-lie-bombs", bomb2RstatBombs),
        ("arviz-json-and-npz-bombs", bomb3ArvizBombs),
        ("cmdstan-csv-streaming-bombs", bomb4StanCsvBombs),
        ("fisher-rxc-and-permutation-state-caps", bomb5CombinatorialStateCaps),
        ("nonfinite-fast-fail-and-kalman-nan", bomb6NonFiniteAndKalmanNaN),
        ("streaming-16mib-4x2000x22-stancsv-diag", bomb7Bounded16MibStanCsvStreaming),
        ("mcmc-ensemble-walker-cap", bomb8EnsembleWalkerCap)
      ]
    }
end

val () = StatsBombBound.main ()
