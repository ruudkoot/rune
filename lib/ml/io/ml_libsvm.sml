(* Constant-memory streaming LIBSVM sparse dataset reader/writer and official
   `svm-train` `.model` text codec (`MlSvm.svc_model` and `MlSvm.svr_model`).

   Implements: ML_LIBSVM *)
structure MlLibsvm :> ML_LIBSVM =
struct
  (* ---- ASCII Formatting & Parsing Helpers ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      MlError.fail (MlError.NonFiniteInput, "cannot format non-finite real in LIBSVM output")
    else if Real.== (x, 0.0) then "0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 17)) x
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun fmtInt64 (x : Int64.int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int64.toString x)

  fun validateLimits (lim : MlError.limits) : unit =
    let
      fun chkNonNeg (name : string, v : int) : unit =
        if v < 0 then
          MlError.fail (MlError.InvalidConfig, "MlLimits." ^ name ^ " cannot be negative")
        else ()
    in
      chkNonNeg ("maxSamples", #maxSamples lim);
      chkNonNeg ("maxFeatures", #maxFeatures lim);
      chkNonNeg ("maxClasses", #maxClasses lim);
      chkNonNeg ("maxTrees", #maxTrees lim);
      chkNonNeg ("maxTreeDepth", #maxTreeDepth lim);
      chkNonNeg ("maxNodes", #maxNodes lim);
      chkNonNeg ("maxSupportVectors", #maxSupportVectors lim);
      chkNonNeg ("maxBins", #maxBins lim);
      chkNonNeg ("maxClusters", #maxClusters lim);
      chkNonNeg ("maxComponents", #maxComponents lim);
      chkNonNeg ("maxIter", #maxIter lim);
      chkNonNeg ("maxJsonDepth", #maxJsonDepth lim);
      chkNonNeg ("maxPmmlDepth", #maxPmmlDepth lim);
      if IntInf.< (#maxBytes lim, IntInf.fromInt 0) then
        MlError.fail (MlError.InvalidConfig, "MlLimits.maxBytes cannot be negative")
      else ()
    end

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun isSpecialNonFinite (s : string) : bool =
    let val sl = String.map Char.toLower s
    in
      sl = "nan" orelse sl = "+nan" orelse sl = "-nan"
      orelse sl = "inf" orelse sl = "+inf" orelse sl = "-inf"
      orelse sl = "infinity" orelse sl = "+infinity" orelse sl = "-infinity"
    end

  fun normalizeAsciiReal (t : string) : string option =
    let
      val n = String.size t
      fun scanDigits i =
        if i < n andalso isAsciiDigit (String.sub (t, i)) then scanDigits (i + 1)
        else i
    in
      if n = 0 then NONE
      else
        let
          val i0 =
            let val c = String.sub (t, 0)
            in if c = #"+" orelse c = #"-" then 1 else 0 end
          val i1 = scanDigits i0
          val nInt = i1 - i0
          val (dotPos, i2, nFrac) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigits (i1 + 1)
              in (i1, j, j - (i1 + 1)) end
            else (~1, i1, 0)
        in
          if nInt + nFrac = 0 then NONE
          else
            let
              val okExp =
                if i2 = n then true
                else
                  let val c = String.sub (t, i2)
                  in
                    if c = #"e" orelse c = #"E" then
                      let
                        val e0 =
                          if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"+" orelse String.sub (t, i2 + 1) = #"-")
                          then i2 + 2
                          else i2 + 1
                        val e1 = scanDigits e0
                      in
                        e1 > e0 andalso e1 = n
                      end
                    else false
                  end
            in
              if not okExp then NONE
              else if dotPos >= 0 andalso nFrac = 0 then
                SOME (String.substring (t, 0, dotPos + 1) ^ "0" ^ String.extract (t, dotPos + 1, NONE))
              else SOME t
            end
        end
    end

  fun isAsciiInt (t : string) : bool =
    let
      val n = String.size t
      fun allDigits i =
        if i >= n then true
        else isAsciiDigit (String.sub (t, i)) andalso allDigits (i + 1)
    in
      if n = 0 then false
      else
        let val c = String.sub (t, 0)
        in
          if c = #"+" orelse c = #"-" then n >= 2 andalso allDigits 1
          else allDigits 0
        end
    end

  fun parseRealToken (label : string, s : string) : real =
    if isSpecialNonFinite s then
      MlError.fail (MlError.NonFiniteInput, label ^ " contains non-finite value '" ^ s ^ "'")
    else
      case normalizeAsciiReal s of
        NONE => MlError.fail (MlError.InvalidFormat, "invalid real token for " ^ label ^ ": '" ^ s ^ "'")
      | SOME norm =>
          (case Real.scan Substring.getc (Substring.full norm) of
             SOME (r, rem) =>
               if not (Substring.isEmpty rem) then
                 MlError.fail (MlError.InvalidFormat, "invalid real token for " ^ label ^ ": '" ^ s ^ "'")
               else if Real.isFinite r then r
               else MlError.fail (MlError.NonFiniteInput, label ^ " contains non-finite value '" ^ s ^ "'")
           | NONE => MlError.fail (MlError.InvalidFormat, "invalid real token for " ^ label ^ ": '" ^ s ^ "'"))

  fun parseIntToken (label : string, s : string) : int =
    if not (isAsciiInt s) then
      MlError.fail (MlError.InvalidFormat, "invalid integer token for " ^ label ^ ": '" ^ s ^ "'")
    else
      (case Int.scan StringCvt.DEC Substring.getc (Substring.full s) of
         SOME (v, rem) =>
           if Substring.isEmpty rem then v
           else MlError.fail (MlError.InvalidFormat, "invalid integer token for " ^ label ^ ": '" ^ s ^ "'")
       | NONE => MlError.fail (MlError.InvalidFormat, "invalid integer token for " ^ label ^ ": '" ^ s ^ "'"))
      handle Overflow =>
        MlError.fail (MlError.LimitExceeded, "integer overflow for " ^ label ^ ": '" ^ s ^ "'")

  fun parseInt64Token (label : string, s : string) : Int64.int =
    if not (isAsciiInt s) then
      MlError.fail (MlError.InvalidFormat, "invalid int64 token for " ^ label ^ ": '" ^ s ^ "'")
    else
      (case Int64.scan StringCvt.DEC Substring.getc (Substring.full s) of
         SOME (v, rem) =>
           if Substring.isEmpty rem then v
           else MlError.fail (MlError.InvalidFormat, "invalid int64 token for " ^ label ^ ": '" ^ s ^ "'")
       | NONE => MlError.fail (MlError.InvalidFormat, "invalid int64 token for " ^ label ^ ": '" ^ s ^ "'"))
      handle Overflow =>
        MlError.fail (MlError.LimitExceeded, "int64 overflow for " ^ label ^ ": '" ^ s ^ "'")

  (* ---- Growable Primitive Buffers for Constant-Memory Streaming ---- *)

  fun nextCapacity (curCap : int, minCap : int, maxCap : int) : int =
    if minCap > maxCap then
      MlError.fail (MlError.LimitExceeded, "buffer allocation exceeds maximum array length")
    else
      let
        val doubled =
          if curCap >= maxCap div 2 then maxCap
          else Int.max (64, curCap * 2)
      in
        Int.max (minCap, doubled)
      end

  fun growIntArray (arr : int array, curLen : int, minCap : int) : int array =
    let
      val newCap = nextCapacity (Array.length arr, minCap, Array.maxLen)
      val next = Array.array (newCap, 0)
      fun cp i = if i >= curLen then () else (Array.update (next, i, Array.sub (arr, i)); cp (i + 1))
      val () = cp 0
    in
      next
    end

  fun growRealArray (arr : RealArray.array, curLen : int, minCap : int) : RealArray.array =
    let
      val newCap = nextCapacity (RealArray.length arr, minCap, RealArray.maxLen)
      val next = RealArray.array (newCap, 0.0)
      fun cp i = if i >= curLen then () else (RealArray.update (next, i, RealArray.sub (arr, i)); cp (i + 1))
      val () = cp 0
    in
      next
    end

  (* ---- Streaming LIBSVM Sparse Dataset Reader ---- *)

  fun readSparseSource (lim : MlError.limits) (src : ByteSource.source)
      : {x : SparseMat.f64, y : Tensor.f64, nFeatures : int} =
    let
      val () = validateLimits lim
      val totalBytes = ByteSource.size src
      val () =
        if IntInf.> (totalBytes, #maxBytes lim) then
          MlError.fail (MlError.LimitExceeded,
            "LIBSVM sparse source size " ^ IntInf.toString totalBytes ^ " exceeds maxBytes")
        else ()

      val rowPtrArr = ref (Array.array (128, 0))
      val colIdxArr = ref (Array.array (256, 0))
      val valArr = ref (RealArray.array (256, 0.0))
      val yArr = ref (RealArray.array (128, 0.0))
      val nRows = ref 0
      val nnz = ref 0
      val maxCol = ref 0
      val () = Array.update (!rowPtrArr, 0, 0)

      fun pushY (yv : real) : unit =
        let
          val r = !nRows
          val () =
            if r + 1 > #maxSamples lim then
              MlError.fail (MlError.LimitExceeded, "LIBSVM sample count exceeds maxSamples")
            else ()
          val () =
            if r >= RealArray.length (!yArr) then
              yArr := growRealArray (!yArr, r, r + 1)
            else ()
          val () =
            if r + 1 >= Array.length (!rowPtrArr) then
              rowPtrArr := growIntArray (!rowPtrArr, r + 1, r + 2)
            else ()
        in
          RealArray.update (!yArr, r, yv);
          nRows := r + 1
        end

      fun pushEntry (col0 : int, v : real) : unit =
        let
          val k = !nnz
          val () =
            if k >= Array.length (!colIdxArr) then
              colIdxArr := growIntArray (!colIdxArr, k, k + 1)
            else ()
          val () =
            if k >= RealArray.length (!valArr) then
              valArr := growRealArray (!valArr, k, k + 1)
            else ()
        in
          Array.update (!colIdxArr, k, col0);
          RealArray.update (!valArr, k, v);
          nnz := k + 1
        end

      fun isBlankByte (w : Word8.word) : bool =
        w = 0wx20 orelse w = 0wx09 orelse w = 0wx0D

      fun parseLineSlice (buf : Word8Vector.vector, s : int, e : int) : unit =
        let
          fun skipWs i =
            if i < e andalso isBlankByte (Word8Vector.sub (buf, i)) then skipWs (i + 1)
            else i
          val p0 = skipWs s
        in
          if p0 >= e then ()
          else
            let
              fun scanTokenEnd i =
                if i < e andalso not (isBlankByte (Word8Vector.sub (buf, i))) then scanTokenEnd (i + 1)
                else i
              val p1 = scanTokenEnd p0
              val yTok = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (buf, p0, SOME (p1 - p0))))
              val yVal = parseRealToken ("LIBSVM label", yTok)
              val () = pushY yVal
              val maxFeat = #maxFeatures lim
              val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823

              fun parsePairs (pos : int, prevIdx : int) : unit =
                let
                  val q0 = skipWs pos
                in
                  if q0 >= e then ()
                  else
                    let
                      val q1 = scanTokenEnd q0
                      fun findColon k =
                        if k >= q1 then ~1
                        else if Word8Vector.sub (buf, k) = 0wx3A then k
                        else findColon (k + 1)
                      val colPos = findColon q0
                    in
                      if colPos <= q0 orelse colPos + 1 >= q1 then
                        MlError.fail (MlError.InvalidFormat, "malformed LIBSVM feature:value token")
                      else
                        let
                          (* Parse strictly positive 1-based integer index directly from bytes *)
                          fun parseIdx (k, acc : IntInf.int) : int =
                            if k >= colPos then
                              if IntInf.<= (acc, IntInf.fromInt 0) then
                                MlError.fail (MlError.InvalidFormat, "LIBSVM feature index must be >= 1")
                              else if IntInf.> (acc, IntInf.fromInt maxFeat) then
                                MlError.fail (MlError.LimitExceeded, "LIBSVM feature index exceeds maxFeatures")
                              else if IntInf.> (acc, maxIntInf) then
                                MlError.fail (MlError.LimitExceeded, "LIBSVM feature index overflows int")
                              else IntInf.toInt acc
                            else
                              let val b = Word8.toInt (Word8Vector.sub (buf, k))
                              in
                                if b >= 48 andalso b <= 57 then
                                  let val acc' = IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (b - 48))
                                  in
                                    if IntInf.> (acc', IntInf.fromInt maxFeat) then
                                      MlError.fail (MlError.LimitExceeded, "LIBSVM feature index exceeds maxFeatures")
                                    else parseIdx (k + 1, acc')
                                  end
                                else
                                  MlError.fail (MlError.InvalidFormat, "LIBSVM feature index must be a positive integer")
                              end
                          val idx1 = parseIdx (q0, IntInf.fromInt 0)
                          val () =
                            if idx1 <= prevIdx then
                              MlError.fail (MlError.InvalidFormat,
                                "LIBSVM feature indices must be strictly ascending")
                            else ()
                          val vTok = Byte.bytesToString (Word8VectorSlice.vector
                            (Word8VectorSlice.slice (buf, colPos + 1, SOME (q1 - (colPos + 1)))))
                          val fv = parseRealToken ("LIBSVM feature value", vTok)
                        in
                          if idx1 > !maxCol then maxCol := idx1 else ();
                          pushEntry (idx1 - 1, fv);
                          parsePairs (q1, idx1)
                        end
                    end
                end
            in
              parsePairs (p1, 0);
              Array.update (!rowPtrArr, !nRows, !nnz)
            end
        end

      val chunkSize = 65536
      val carryRev = ref ([] : Word8Vector.vector list)
      val carryLen = ref 0
      val offset = ref (IntInf.fromInt 0)

      fun findNewline (v : Word8Vector.vector, start : int, len : int) : int =
        let
          fun lp i =
            if i >= len then ~1
            else if Word8Vector.sub (v, i) = 0wx0A then i
            else lp (i + 1)
        in
          lp start
        end

      fun readLoop () : unit =
        if IntInf.>= (!offset, totalBytes) then ()
        else
          let
            val avail = IntInf.- (totalBytes, !offset)
            val takeN = if IntInf.< (IntInf.fromInt chunkSize, avail) then chunkSize else IntInf.toInt avail
            val chunk = ByteSource.readAt (src, !offset, takeN)
            val clen = Word8Vector.length chunk
          in
            if clen = 0 then ()
            else
              let
                val () = offset := IntInf.+ (!offset, IntInf.fromInt clen)
                val firstNl = findNewline (chunk, 0, clen)
              in
                if firstNl < 0 then
                  let
                    val nextCarryLen = IntInf.+ (IntInf.fromInt (!carryLen), IntInf.fromInt clen)
                  in
                    if IntInf.> (nextCarryLen, #maxBytes lim) then
                      MlError.fail (MlError.LimitExceeded, "LIBSVM line exceeds maxBytes")
                    else
                      (carryRev := chunk :: !carryRev;
                       carryLen := IntInf.toInt nextCarryLen;
                       readLoop ())
                  end
                else
                  let
                    val () =
                      if !carryLen = 0 then
                        parseLineSlice (chunk, 0, firstNl)
                      else
                        let
                          val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME firstNl))
                          val fullLine = Word8Vector.concat (List.rev (prefix :: !carryRev))
                        in
                          carryRev := [];
                          carryLen := 0;
                          parseLineSlice (fullLine, 0, Word8Vector.length fullLine)
                        end
                    fun scanRest (lineStart : int) : int =
                      if lineStart >= clen then clen
                      else
                        let val nl = findNewline (chunk, lineStart, clen)
                        in
                          if nl < 0 then lineStart
                          else (parseLineSlice (chunk, lineStart, nl); scanRest (nl + 1))
                        end
                    val remStart = scanRest (firstNl + 1)
                    val remLen = clen - remStart
                  in
                    if remLen > 0 then
                      (carryRev := [Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, remStart, SOME remLen))];
                       carryLen := remLen)
                    else
                      (carryRev := [];
                       carryLen := 0);
                    readLoop ()
                  end
              end
          end

      val () = readLoop ()
      val () =
        if !carryLen > 0 then
          let val tailLine = Word8Vector.concat (List.rev (!carryRev))
          in parseLineSlice (tailLine, 0, Word8Vector.length tailLine) end
        else ()

      val rows = !nRows
      val () =
        if rows = 0 then
          MlError.fail (MlError.EmptyData, "LIBSVM sparse source contains no samples")
        else ()
      val cols = !maxCol
      val rpVec = Vector.tabulate (rows + 1, fn i => Array.sub (!rowPtrArr, i))
      val ciVec = Vector.tabulate (!nnz, fn i => Array.sub (!colIdxArr, i))
      val vVec = RealVector.tabulate (!nnz, fn i => RealArray.sub (!valArr, i))
      val yVec = RealVector.tabulate (rows, fn i => RealArray.sub (!yArr, i))
      val () =
        RealVector.app (fn v =>
          if Real.isFinite v then ()
          else MlError.fail (MlError.NonFiniteInput, "non-finite value in LIBSVM stream")) vVec
      val mat =
        SparseMat.fromCsrReal {
          rows = rows,
          cols = cols,
          rowPtr = rpVec,
          colIdx = ciVec,
          values = vVec
        }
        handle SparseError.SparseError _ =>
          MlError.fail (MlError.InvalidFormat, "invalid CSR structure from LIBSVM stream")
    in
      {x = mat, y = Tensor.fromRealVector ([rows], yVec), nFeatures = cols}
    end

  fun readSparseFile (lim : MlError.limits) (path : string)
      : {x : SparseMat.f64, y : Tensor.f64, nFeatures : int} =
    let
      val src = ByteSource.fromFile path
      val res = readSparseSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun writeSparseFile (path : string, {x : SparseMat.f64, y : Tensor.f64}) : unit =
    let
      val (n, _) = MlMatrix.validateSparse x
      val () = MlMatrix.validateTarget1d (n, y)
      val yv = Tensor.toRealVector (Tensor.contiguous y)
    in
      FileIo.withAtomicFile path (fn sink =>
        let
          fun lpRow r =
            if r >= n then ()
            else
              let
                val entries = SparseMat.rowEntries (x, r)
                val lineParts =
                  fmtReal (RealVector.sub (yv, r)) ::
                  List.map (fn (c, v) => Int.toString (c + 1) ^ ":" ^ fmtReal v) entries
              in
                ByteSink.writeString (sink, String.concatWith " " lineParts ^ "\n");
                lpRow (r + 1)
              end
        in
          lpRow 0
        end)
    end

  (* ---- LIBSVM `.model` Encoding ---- *)

  fun appendKernelLines (kernel : MlSvm.kernel, linesRev : string list ref) : unit =
    case kernel of
      MlSvm.LinearKernel =>
        linesRev := "kernel_type linear" :: !linesRev
    | MlSvm.PrecomputedKernel =>
        linesRev := "kernel_type precomputed" :: !linesRev
    | MlSvm.RbfKernel gOpt =>
        let val g = Option.getOpt (gOpt, 1.0)
        in
          linesRev := ("gamma " ^ fmtReal g) :: "kernel_type rbf" :: !linesRev
        end
    | MlSvm.PolyKernel {degree, gamma, coef0} =>
        let val g = Option.getOpt (gamma, 1.0)
        in
          linesRev := ("coef0 " ^ fmtReal coef0) ::
                      ("gamma " ^ fmtReal g) ::
                      ("degree " ^ Int.toString degree) ::
                      "kernel_type poly" :: !linesRev
        end
    | MlSvm.SigmoidKernel {gamma, coef0} =>
        let val g = Option.getOpt (gamma, 1.0)
        in
          linesRev := ("coef0 " ^ fmtReal coef0) ::
                      ("gamma " ^ fmtReal g) ::
                      "kernel_type sigmoid" :: !linesRev
        end

  fun formatSvFeatureTokens (kernel : MlSvm.kernel, svIdx : Int64.int, svRowBase : int, p : int,
                             svRv : RealVector.vector, emitZeroLast : bool) : string list =
    case kernel of
      MlSvm.PrecomputedKernel =>
        ["0:" ^ fmtInt64 (Int64.+ (svIdx, Int64.fromInt 1))]
    | _ =>
        let
          fun collect (j, accRev) =
            if j >= p then List.rev accRev
            else
              let val v = RealVector.sub (svRv, svRowBase + j)
              in
                if not (Real.== (v, 0.0)) orelse (emitZeroLast andalso j = p - 1) then
                  collect (j + 1, (Int.toString (j + 1) ^ ":" ^ fmtReal v) :: accRev)
                else collect (j + 1, accRev)
              end
        in
          collect (0, [])
        end

  fun encodeSvcModel (m : MlSvm.svc_model) : string =
    let
      val {supportIdx, supportVectors, dualCoef, intercept, classes, nSupport, kernel, probA, probB} =
        MlSvm.svcSupportVectors m
      val k = Tensor.size classes
      val totalSV = Tensor.size supportIdx
      val p = case Tensor.shape supportVectors of [_, cols] => cols | _ => 0
      val cv = Tensor.toVector classes
      val nsV = Vector.map Int64.toInt (Tensor.toVector nSupport)
      val svIdxV = Tensor.toVector supportIdx
      val svRv = Tensor.toRealVector (Tensor.contiguous supportVectors)
      val dcRv = Tensor.toRealVector (Tensor.contiguous dualCoef)
      val intRv = Tensor.toRealVector (Tensor.contiguous intercept)
      val nPairs = RealVector.length intRv

      val linesRev = ref ["svm_type c_svc"]
      val () = appendKernelLines (kernel, linesRev)
      val () = linesRev := ("nr_class " ^ Int.toString k) :: !linesRev
      val () = linesRev := ("total_sv " ^ Int.toString totalSV) :: !linesRev
      val rhoStr = String.concatWith " " (List.tabulate (nPairs, fn i => fmtReal (~(RealVector.sub (intRv, i)))))
      val () = linesRev := ("rho " ^ rhoStr) :: !linesRev

      (* For k = 2: emit label[0] = classes[1], label[1] = classes[0] so LIBSVM's f > 0 -> label[0] matches MlSvm's f > 0 -> classes[1]. *)
      val (lblStr, nrSvStr, svOrder) =
        if k = 2 then
          let
            val c0 = Vector.sub (cv, 0)
            val c1 = Vector.sub (cv, 1)
            val n0 = Vector.sub (nsV, 0)
            val n1 = Vector.sub (nsV, 1)
            val ord = List.tabulate (n1, fn i => n0 + i) @ List.tabulate (n0, fn i => i)
          in
            (fmtInt64 c1 ^ " " ^ fmtInt64 c0,
             Int.toString n1 ^ " " ^ Int.toString n0,
             ord)
          end
        else
          (String.concatWith " " (List.tabulate (k, fn i => fmtInt64 (Vector.sub (cv, i)))),
           String.concatWith " " (List.tabulate (k, fn i => Int.toString (Vector.sub (nsV, i)))),
           List.tabulate (totalSV, fn i => i))
      val () = linesRev := ("label " ^ lblStr) :: !linesRev
      val () =
        case (probA, probB) of
          (SOME pa, SOME pb) =>
            let
              val paRv = Tensor.toRealVector (Tensor.contiguous pa)
              val pbRv = Tensor.toRealVector (Tensor.contiguous pb)
              val paStr = String.concatWith " " (List.tabulate (nPairs, fn i => fmtReal (RealVector.sub (paRv, i))))
              val pbStr = String.concatWith " " (List.tabulate (nPairs, fn i => fmtReal (RealVector.sub (pbRv, i))))
            in
              linesRev := ("probA " ^ paStr) :: !linesRev;
              linesRev := ("probB " ^ pbStr) :: !linesRev
            end
        | _ => ()
      val () = linesRev := ("nr_sv " ^ nrSvStr) :: !linesRev
      val () = linesRev := "SV" :: !linesRev

      val nCoefRows = k - 1
      val () =
        let
          fun emitSv ([], _) = ()
            | emitSv (s :: rest, pos) =
                let
                  val coefToks = List.tabulate (nCoefRows, fn r => fmtReal (RealVector.sub (dcRv, r * totalSV + s)))
                  val featToks = formatSvFeatureTokens (kernel, Vector.sub (svIdxV, s), s * p, p, svRv, pos = 0)
                  val line = String.concatWith " " (coefToks @ featToks) ^ " "
                in
                  linesRev := line :: !linesRev;
                  emitSv (rest, pos + 1)
                end
        in
          emitSv (svOrder, 0)
        end
    in
      String.concatWith "\n" (List.rev (!linesRev)) ^ "\n"
    end

  fun encodeSvrModel (m : MlSvm.svr_model) : string =
    let
      val {supportIdx, supportVectors, dualCoef, intercept, kernel} = MlSvm.svrSupportVectors m
      val totalSV = Tensor.size supportIdx
      val p = case Tensor.shape supportVectors of [_, cols] => cols | _ => 0
      val svIdxV = Tensor.toVector supportIdx
      val svRv = Tensor.toRealVector (Tensor.contiguous supportVectors)
      val dcRv = Tensor.toRealVector (Tensor.contiguous dualCoef)

      val linesRev = ref ["svm_type epsilon_svr"]
      val () = appendKernelLines (kernel, linesRev)
      val () = linesRev := "nr_class 2" :: !linesRev
      val () = linesRev := ("total_sv " ^ Int.toString totalSV) :: !linesRev
      val () = linesRev := ("rho " ^ fmtReal (~intercept)) :: !linesRev
      val () = linesRev := "SV" :: !linesRev
      val () =
        let
          fun lp s =
            if s >= totalSV then ()
            else
              let
                val cTok = fmtReal (RealVector.sub (dcRv, s))
                val fToks = formatSvFeatureTokens (kernel, Vector.sub (svIdxV, s), s * p, p, svRv, s = 0)
                val line = String.concatWith " " (cTok :: fToks) ^ " "
              in
                linesRev := line :: !linesRev;
                lp (s + 1)
              end
        in lp 0 end
    in
      String.concatWith "\n" (List.rev (!linesRev)) ^ "\n"
    end

  (* ---- LIBSVM `.model` Decoding ---- *)

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") s

  fun stripCr (s : string) : string =
    let val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\r" then String.substring (s, 0, n - 1)
      else s
    end

  fun wsTokens (s : string) : string list =
    String.tokens Char.isSpace (stripCr s)

  fun parseModelHeader (lim : MlError.limits, lines : string list) =
    let
      val svmTypeOpt = ref NONE
      val kernelTypeOpt = ref NONE
      val degreeOpt = ref NONE
      val gammaOpt = ref NONE
      val coef0Opt = ref NONE
      val nrClassOpt = ref NONE
      val totalSvOpt = ref NONE
      val rhoOpt = ref NONE
      val labelOpt = ref NONE
      val probAOpt = ref NONE
      val probBOpt = ref NONE
      val nrSvOpt = ref NONE

      fun setOnce (key : string, r : 'a option ref, v : 'a) : unit =
        case !r of
          SOME _ => MlError.fail (MlError.InvalidFormat, "duplicate LIBSVM header key '" ^ key ^ "'")
        | NONE => r := SOME v

      fun loop [] = MlError.fail (MlError.InvalidFormat, "LIBSVM .model missing 'SV' header terminator")
        | loop (ln :: rest) =
            case wsTokens ln of
              [] => loop rest
            | ["SV"] => rest
            | key :: args =>
                (case (key, args) of
                   ("svm_type", [v]) => (setOnce (key, svmTypeOpt, v); loop rest)
                 | ("kernel_type", [v]) => (setOnce (key, kernelTypeOpt, v); loop rest)
                 | ("degree", [v]) => (setOnce (key, degreeOpt, parseIntToken ("degree", v)); loop rest)
                 | ("gamma", [v]) => (setOnce (key, gammaOpt, parseRealToken ("gamma", v)); loop rest)
                 | ("coef0", [v]) => (setOnce (key, coef0Opt, parseRealToken ("coef0", v)); loop rest)
                 | ("nr_class", [v]) =>
                     let val k = parseIntToken ("nr_class", v)
                     in
                       if k < 0 then MlError.fail (MlError.InvalidFormat, "negative nr_class")
                       else if k > #maxClasses lim then
                         MlError.fail (MlError.LimitExceeded, "nr_class exceeds maxClasses")
                       else (setOnce (key, nrClassOpt, k); loop rest)
                     end
                 | ("total_sv", [v]) =>
                     let val sv = parseIntToken ("total_sv", v)
                     in
                       if sv < 0 then MlError.fail (MlError.InvalidFormat, "negative total_sv")
                       else if sv > #maxSupportVectors lim then
                         MlError.fail (MlError.LimitExceeded, "total_sv exceeds maxSupportVectors")
                       else (setOnce (key, totalSvOpt, sv); loop rest)
                     end
                 | ("rho", xs) =>
                     (setOnce (key, rhoOpt, List.map (fn x => parseRealToken ("rho", x)) xs); loop rest)
                 | ("label", xs) =>
                     (setOnce (key, labelOpt, List.map (fn x => parseInt64Token ("label", x)) xs); loop rest)
                 | ("probA", xs) =>
                     (setOnce (key, probAOpt, List.map (fn x => parseRealToken ("probA", x)) xs); loop rest)
                 | ("probB", xs) =>
                     (setOnce (key, probBOpt, List.map (fn x => parseRealToken ("probB", x)) xs); loop rest)
                 | ("nr_sv", xs) =>
                     (setOnce (key, nrSvOpt, List.map (fn x => parseIntToken ("nr_sv", x)) xs); loop rest)
                 | _ => MlError.fail (MlError.InvalidFormat, "unknown or malformed LIBSVM header line '" ^ key ^ "'"))

      val svLines = loop lines
      val svmType =
        case !svmTypeOpt of
          SOME s => s
        | NONE => MlError.fail (MlError.InvalidFormat, "missing svm_type in LIBSVM .model")
      val kStr =
        case !kernelTypeOpt of
          SOME s => s
        | NONE => MlError.fail (MlError.InvalidFormat, "missing kernel_type in LIBSVM .model")
      val kernel =
        case kStr of
          "linear" => MlSvm.LinearKernel
        | "precomputed" => MlSvm.PrecomputedKernel
        | "rbf" => MlSvm.RbfKernel (!gammaOpt)
        | "poly" =>
            MlSvm.PolyKernel {
              degree = Option.getOpt (!degreeOpt, 3),
              gamma = !gammaOpt,
              coef0 = Option.getOpt (!coef0Opt, 0.0)
            }
        | "sigmoid" =>
            MlSvm.SigmoidKernel {
              gamma = !gammaOpt,
              coef0 = Option.getOpt (!coef0Opt, 0.0)
            }
        | _ => MlError.fail (MlError.InvalidFormat, "unsupported LIBSVM kernel_type '" ^ kStr ^ "'")
      val totalSV =
        case !totalSvOpt of
          SOME sv => sv
        | NONE => MlError.fail (MlError.InvalidFormat, "missing total_sv in LIBSVM .model")
    in
      {
        svmType = svmType,
        kernel = kernel,
        nrClass = !nrClassOpt,
        totalSV = totalSV,
        rho = !rhoOpt,
        labels = !labelOpt,
        probA = !probAOpt,
        probB = !probBOpt,
        nrSv = !nrSvOpt,
        svLines = svLines
      }
    end

  fun checkMatrixAllocBytes (lim : MlError.limits, label : string, rows : int, cols : int) : int =
    let
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val maxArrInf = IntInf.fromInt RealArray.maxLen
      val elems = IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols)
      val bytes = IntInf.* (elems, IntInf.fromInt 8)
    in
      if IntInf.> (elems, maxIntInf)
         orelse IntInf.> (elems, maxArrInf)
         orelse IntInf.> (bytes, #maxBytes lim) then
        MlError.fail (MlError.LimitExceeded,
          label ^ " allocation (" ^ Int.toString rows ^ " x " ^ Int.toString cols ^
          ") exceeds maxBytes or array bounds")
      else
        IntInf.toInt elems
    end

  fun parseSvLines (lim : MlError.limits, totalSV : int, nCoefCols : int,
                    isPrecomp : bool, svLines : string list)
      : {coefs : real vector, cols : (int * real) list vector, nFeatures : int, precompIdx : Int64.int vector} =
    let
      val nonEmptyLines = List.filter (fn ln => not (List.null (wsTokens ln))) svLines
      val () =
        if List.length nonEmptyLines <> totalSV then
          MlError.fail (MlError.ShapeMismatch,
            "SV line count (" ^ Int.toString (List.length nonEmptyLines) ^
            ") does not match total_sv (" ^ Int.toString totalSV ^ ")")
        else ()
      val coefLen = checkMatrixAllocBytes (lim, "SV dualCoef", totalSV, nCoefCols)
      val coefArr = Array.array (coefLen, 0.0)
      val colsArr = Array.array (totalSV, [] : (int * real) list)
      val precompArr = Array.array (totalSV, Int64.fromInt 0)
      val maxCol = ref 0

      fun parseLine (sIdx : int, ln : string) : unit =
        let
          val toks = wsTokens ln
          fun takeCoefs (c, rem) =
            if c >= nCoefCols then rem
            else
              case rem of
                [] => MlError.fail (MlError.InvalidFormat, "SV line missing dual coefficient")
              | tok :: rest =>
                  (Array.update (coefArr, sIdx * nCoefCols + c, parseRealToken ("SV coef", tok));
                   takeCoefs (c + 1, rest))
          val featToks = takeCoefs (0, toks)
          val sawPrecomp = ref false
          fun parseFeatToks ([], prevCol, accRev) =
                if isPrecomp andalso not (!sawPrecomp) then
                  MlError.fail (MlError.InvalidFormat, "precomputed SV line missing 0:<index> token")
                else
                  Array.update (colsArr, sIdx, List.rev accRev)
            | parseFeatToks (tok :: rest, prevCol, accRev) =
                (case String.fields (fn c => c = #":") tok of
                   [idxStr, valStr] =>
                     let
                       val col = parseIntToken ("SV feature index", idxStr)
                       val fv = parseRealToken ("SV feature value", valStr)
                     in
                       if isPrecomp then
                         if col = 0 then
                           if !sawPrecomp then
                             MlError.fail (MlError.InvalidFormat, "duplicate 0:<index> token in precomputed SV")
                           else if not (Real.== (Real.realRound fv, fv)) then
                             MlError.fail (MlError.InvalidFormat, "precomputed kernel index must be an integer")
                           else
                             let
                               val kIdx1 =
                                 Real.round fv
                                 handle Overflow => MlError.fail (MlError.LimitExceeded, "precomputed kernel index overflow")
                                      | Domain => MlError.fail (MlError.InvalidFormat, "invalid precomputed kernel index")
                             in
                               if kIdx1 < 1 then
                                 MlError.fail (MlError.InvalidFormat, "invalid precomputed kernel index")
                               else if kIdx1 > #maxFeatures lim then
                                 MlError.fail (MlError.LimitExceeded, "precomputed kernel index exceeds maxFeatures")
                               else
                                 (sawPrecomp := true;
                                  if kIdx1 > !maxCol then maxCol := kIdx1 else ();
                                  Array.update (precompArr, sIdx, Int64.fromInt (kIdx1 - 1));
                                  parseFeatToks (rest, prevCol, accRev))
                             end
                         else
                           MlError.fail (MlError.InvalidFormat, "unexpected feature index in precomputed SV")
                       else
                         if col <= 0 then
                           MlError.fail (MlError.InvalidFormat, "LIBSVM SV feature index must be >= 1")
                         else if col <= prevCol then
                           MlError.fail (MlError.InvalidFormat, "LIBSVM SV feature indices must be strictly ascending")
                         else if col > #maxFeatures lim then
                           MlError.fail (MlError.LimitExceeded, "LIBSVM SV feature index exceeds maxFeatures")
                         else
                           (if col > !maxCol then maxCol := col else ();
                            parseFeatToks (rest, col, (col - 1, fv) :: accRev))
                     end
                 | _ => MlError.fail (MlError.InvalidFormat, "malformed SV feature token '" ^ tok ^ "'"))
        in
          parseFeatToks (featToks, 0, [])
        end

      val () =
        let
          fun lp ([], _) = ()
            | lp (ln :: rest, i) = (parseLine (i, ln); lp (rest, i + 1))
        in lp (nonEmptyLines, 0) end
      val nFeat = Int.max (1, !maxCol)
    in
      {
        coefs = Array.vector coefArr,
        cols = Array.vector colsArr,
        nFeatures = nFeat,
        precompIdx = Array.vector precompArr
      }
    end

  fun buildSvTensor (lim : MlError.limits, totalSV : int, nFeat : int,
                     cols : (int * real) list vector) : Tensor.f64 =
    let
      val nElems = checkMatrixAllocBytes (lim, "supportVectors", totalSV, nFeat)
      val arr = RealArray.array (nElems, 0.0)
      fun lp s =
        if s >= totalSV then ()
        else
          let val base = s * nFeat
          in
            List.app (fn (c, v) => RealArray.update (arr, base + c, v)) (Vector.sub (cols, s));
            lp (s + 1)
          end
      val () = lp 0
    in
      Tensor.fromRealVector ([totalSV, nFeat], RealArray.vector arr)
    end

  fun decodeSvcModel (lim : MlError.limits) (text : string) : MlSvm.svc_model =
    let
      val () = validateLimits lim
      val () =
        if IntInf.> (IntInf.fromInt (String.size text), #maxBytes lim) then
          MlError.fail (MlError.LimitExceeded, "LIBSVM .model text exceeds maxBytes")
        else ()
      val hdr = parseModelHeader (lim, splitLines text)
      val () =
        if #svmType hdr <> "c_svc" andalso #svmType hdr <> "nu_svc" then
          MlError.fail (MlError.UnsupportedOperation,
            "decodeSvcModel requires c_svc or nu_svc, got '" ^ #svmType hdr ^ "'")
        else ()
      val k =
        case #nrClass hdr of
          SOME c =>
            if c < 2 then MlError.fail (MlError.InvalidLabel, "LIBSVM SVC model requires nr_class >= 2")
            else c
        | NONE => MlError.fail (MlError.InvalidFormat, "missing nr_class in LIBSVM SVC .model")
      val nPairsInf = IntInf.div (IntInf.* (IntInf.fromInt k, IntInf.fromInt (k - 1)), IntInf.fromInt 2)
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val nPairs =
        if IntInf.> (nPairsInf, maxIntInf)
           orelse IntInf.> (nPairsInf, IntInf.fromInt RealArray.maxLen)
           orelse IntInf.> (IntInf.* (nPairsInf, IntInf.fromInt 8), #maxBytes lim) then
          MlError.fail (MlError.LimitExceeded, "LIBSVM pairwise count exceeds maxBytes or array bounds")
        else IntInf.toInt nPairsInf
      val totalSV = #totalSV hdr
      val rhoV =
        case #rho hdr of
          SOME rs =>
            if List.length rs <> nPairs then
              MlError.fail (MlError.ShapeMismatch, "rho length does not match nr_class*(nr_class-1)/2")
            else Vector.fromList rs
        | NONE => MlError.fail (MlError.InvalidFormat, "missing rho in LIBSVM .model")
      val labelsOrig =
        case #labels hdr of
          SOME ls =>
            if List.length ls <> k then
              MlError.fail (MlError.ShapeMismatch, "label length does not match nr_class")
            else Vector.fromList ls
        | NONE => MlError.fail (MlError.InvalidFormat, "missing label in LIBSVM SVC .model")
      val nrSvOrig =
        case #nrSv hdr of
          SOME ns =>
            if List.length ns <> k then
              MlError.fail (MlError.ShapeMismatch, "nr_sv length does not match nr_class")
            else
              let
                val s = List.foldl (fn (v, acc) =>
                  if v < 0 then
                    MlError.fail (MlError.InvalidFormat, "nr_sv counts cannot be negative")
                  else if v > totalSV - acc then
                    MlError.fail (MlError.InvalidFormat, "nr_sv counts exceed total_sv")
                  else acc + v) 0 ns
              in
                if s <> totalSV then
                  MlError.fail (MlError.InvalidFormat, "nr_sv counts invalid or do not sum to total_sv")
                else Vector.fromList ns
              end
        | NONE => MlError.fail (MlError.InvalidFormat, "missing nr_sv in LIBSVM SVC .model")
      val (probAOrigOpt, probBOrigOpt) =
        case (#probA hdr, #probB hdr) of
          (NONE, NONE) => (NONE, NONE)
        | (SOME pas, SOME pbs) =>
            if List.length pas <> nPairs orelse List.length pbs <> nPairs then
              MlError.fail (MlError.ShapeMismatch, "probA/probB length mismatch")
            else (SOME (Vector.fromList pas), SOME (Vector.fromList pbs))
        | _ => MlError.fail (MlError.InvalidFormat, "probA and probB must both be present or absent")

      val isPrecomp = case #kernel hdr of MlSvm.PrecomputedKernel => true | _ => false
      val parsedSvs = parseSvLines (lim, totalSV, k - 1, isPrecomp, #svLines hdr)
      val nFeat = #nFeatures parsedSvs
      val origSvCoefs = #coefs parsedSvs

      (* Sort classes ascending; reject duplicates *)
      val sortedPairs =
        ListSort.sort (fn ((a, _), (b, _)) => Int64.compare (a, b))
          (List.tabulate (k, fn i => (Vector.sub (labelsOrig, i), i)))
      val () =
        let
          fun chkDup [] = ()
            | chkDup [_] = ()
            | chkDup ((a, _) :: (b, ib) :: rest) =
                if a = b then MlError.fail (MlError.InvalidLabel, "duplicate class label in LIBSVM .model")
                else chkDup ((b, ib) :: rest)
        in chkDup sortedPairs end
      val perm = Vector.fromList (List.map #2 sortedPairs)
      val sortedLabels = Vector.fromList (List.map #1 sortedPairs)

      (* Original class start offsets in SV table *)
      val origStartArr = Array.array (k, 0)
      val () =
        let
          fun lp (c, acc) =
            if c >= k then ()
            else (Array.update (origStartArr, c, acc); lp (c + 1, acc + Vector.sub (nrSvOrig, c)))
        in lp (0, 0) end

      (* Map each new SV position to original SV index and vice versa *)
      val newToOrigSv = Array.array (totalSV, 0)
      val newNrSv = Vector.tabulate (k, fn newC => Vector.sub (nrSvOrig, Vector.sub (perm, newC)))
      val newStartArr = Array.array (k, 0)
      val () =
        let
          val pos = ref 0
          fun lpNewC nc =
            if nc >= k then ()
            else
              let
                val oc = Vector.sub (perm, nc)
                val cnt = Vector.sub (nrSvOrig, oc)
                val oBase = Array.sub (origStartArr, oc)
                val () = Array.update (newStartArr, nc, !pos)
                fun cp i =
                  if i >= cnt then ()
                  else
                    (Array.update (newToOrigSv, !pos, oBase + i);
                     pos := !pos + 1;
                     cp (i + 1))
              in
                cp 0;
                lpNewC (nc + 1)
              end
        in lpNewC 0 end

      val reorderedCols = Vector.tabulate (totalSV, fn ns =>
        Vector.sub (#cols parsedSvs, Array.sub (newToOrigSv, ns)))
      val svTensor = buildSvTensor (lim, totalSV, nFeat, reorderedCols)
      val supportIdxTensor =
        if isPrecomp then
          Tensor.fromVector TensorDtype.i64 ([totalSV],
            Vector.tabulate (totalSV, fn ns => Vector.sub (#precompIdx parsedSvs, Array.sub (newToOrigSv, ns))))
        else
          Tensor.fromList TensorDtype.i64 ([totalSV], List.tabulate (totalSV, Int64.fromInt))

      val newDualArr = RealArray.array ((k - 1) * totalSV, 0.0)
      val newIntArr = RealArray.array (nPairs, 0.0)
      val newProbAArr = RealArray.array (nPairs, 0.0)
      val newProbBArr = RealArray.array (nPairs, 0.0)

      fun origPairIdx (a : int, b : int) : int =
        (* 0 <= a < b < k *)
        a * k - (a * (a + 1)) div 2 + (b - a - 1)

      val () =
        if k = 2 then
          let
            val p0 = Vector.sub (perm, 0)
            val flipSign = (p0 = 0) (* if sorted[0]=orig[0], orig f_{0 vs 1} = -MlSvm f_{1 vs 0} *)
            val sign = if flipSign then ~1.0 else 1.0
            val rho0 = Vector.sub (rhoV, 0)
            val () = RealArray.update (newIntArr, 0, if flipSign then rho0 else ~rho0)
            val () =
              case (probAOrigOpt, probBOrigOpt) of
                (SOME paV, SOME pbV) =>
                  let
                    val pa0 = Vector.sub (paV, 0)
                    val pb0 = Vector.sub (pbV, 0)
                  in
                    RealArray.update (newProbAArr, 0, pa0);
                    RealArray.update (newProbBArr, 0, if flipSign then ~pb0 else pb0)
                  end
              | _ => ()
            fun cpSv ns =
              if ns >= totalSV then ()
              else
                let val os = Array.sub (newToOrigSv, ns)
                in
                  RealArray.update (newDualArr, ns, sign * Vector.sub (origSvCoefs, os));
                  cpSv (ns + 1)
                end
          in
            cpSv 0
          end
        else
          let
            val piRef = ref 0
            fun lpI i =
              if i >= k then ()
              else
                let
                  val oi = Vector.sub (perm, i)
                  val sI = Array.sub (newStartArr, i)
                  val cI = Vector.sub (newNrSv, i)
                  fun lpJ j =
                    if j >= k then ()
                    else
                      let
                        val oj = Vector.sub (perm, j)
                        val sJ = Array.sub (newStartArr, j)
                        val cJ = Vector.sub (newNrSv, j)
                        val newPi = !piRef
                        val () = piRef := newPi + 1
                        val (oLo, oHi, flip) = if oi < oj then (oi, oj, false) else (oj, oi, true)
                        val oPi = origPairIdx (oLo, oHi)
                        val sign = if flip then ~1.0 else 1.0
                        val rhoVal = Vector.sub (rhoV, oPi)
                        val () = RealArray.update (newIntArr, newPi, if flip then rhoVal else ~rhoVal)
                        val () =
                          case (probAOrigOpt, probBOrigOpt) of
                            (SOME paV, SOME pbV) =>
                              let
                                val pa = Vector.sub (paV, oPi)
                                val pb = Vector.sub (pbV, oPi)
                              in
                                RealArray.update (newProbAArr, newPi, pa);
                                RealArray.update (newProbBArr, newPi, if flip then ~pb else pb)
                              end
                          | _ => ()
                        val origRowForI = if oj > oi then oj - 1 else oj
                        val origRowForJ = if oi > oj then oi - 1 else oi
                        fun cpRange (startNs, cnt, newRow, origRow) =
                          let
                            fun lp u =
                              if u >= cnt then ()
                              else
                                let
                                  val ns = startNs + u
                                  val os = Array.sub (newToOrigSv, ns)
                                  val v = Vector.sub (origSvCoefs, os * (k - 1) + origRow)
                                in
                                  RealArray.update (newDualArr, newRow * totalSV + ns, sign * v);
                                  lp (u + 1)
                                end
                          in lp 0 end
                      in
                        cpRange (sI, cI, j - 1, origRowForI);
                        cpRange (sJ, cJ, i, origRowForJ);
                        lpJ (j + 1)
                      end
                in
                  lpJ (i + 1);
                  lpI (i + 1)
                end
          in
            lpI 0
          end

      val (pAOut, pBOut) =
        case probAOrigOpt of
          NONE => (NONE, NONE)
        | SOME _ =>
            (SOME (Tensor.fromRealVector ([nPairs], RealArray.vector newProbAArr)),
             SOME (Tensor.fromRealVector ([nPairs], RealArray.vector newProbBArr)))
    in
      MlSvm.fromSvcSpec {
        supportIdx = supportIdxTensor,
        supportVectors = svTensor,
        dualCoef = Tensor.fromRealVector ([k - 1, totalSV], RealArray.vector newDualArr),
        intercept = Tensor.fromRealVector ([nPairs], RealArray.vector newIntArr),
        classes = Tensor.fromVector TensorDtype.i64 ([k], sortedLabels),
        nSupport = Tensor.fromVector TensorDtype.i64 ([k], Vector.map Int64.fromInt newNrSv),
        kernel = #kernel hdr,
        probA = pAOut,
        probB = pBOut
      }
    end

  fun decodeSvrModel (lim : MlError.limits) (text : string) : MlSvm.svr_model =
    let
      val () = validateLimits lim
      val () =
        if IntInf.> (IntInf.fromInt (String.size text), #maxBytes lim) then
          MlError.fail (MlError.LimitExceeded, "LIBSVM .model text exceeds maxBytes")
        else ()
      val hdr = parseModelHeader (lim, splitLines text)
      val () =
        if #svmType hdr <> "epsilon_svr" andalso #svmType hdr <> "nu_svr" then
          MlError.fail (MlError.UnsupportedOperation,
            "decodeSvrModel requires epsilon_svr or nu_svr, got '" ^ #svmType hdr ^ "'")
        else ()
      val totalSV = #totalSV hdr
      val rhoVal =
        case #rho hdr of
          SOME [r] => r
        | _ => MlError.fail (MlError.InvalidFormat, "LIBSVM SVR .model requires scalar rho")
      val isPrecomp = case #kernel hdr of MlSvm.PrecomputedKernel => true | _ => false
      val parsedSvs = parseSvLines (lim, totalSV, 1, isPrecomp, #svLines hdr)
      val nFeat = #nFeatures parsedSvs
      val svTensor = buildSvTensor (lim, totalSV, nFeat, #cols parsedSvs)
      val supportIdxTensor =
        if isPrecomp then
          Tensor.fromVector TensorDtype.i64 ([totalSV], #precompIdx parsedSvs)
        else
          Tensor.fromList TensorDtype.i64 ([totalSV], List.tabulate (totalSV, Int64.fromInt))
      val dualCoefTensor =
        Tensor.fromRealVector ([totalSV],
          RealVector.tabulate (totalSV, fn s => Vector.sub (#coefs parsedSvs, s)))
    in
      MlSvm.fromSvrSpec {
        supportIdx = supportIdxTensor,
        supportVectors = svTensor,
        dualCoef = dualCoefTensor,
        intercept = ~rhoVal,
        kernel = #kernel hdr
      }
    end

  fun readSvcModelFile (lim : MlError.limits) (path : string) : MlSvm.svc_model =
    let
      val () = validateLimits lim
      val text =
        FileIo.readTextBounded (#maxBytes lim, path)
        handle FileIo.FileTooLarge _ =>
          MlError.fail (MlError.LimitExceeded, "LIBSVM .model file exceeds maxBytes")
    in
      decodeSvcModel lim text
    end

  fun writeSvcModelFile (path : string, model : MlSvm.svc_model) : unit =
    FileIo.writeTextAtomic (path, encodeSvcModel model)

  fun readSvrModelFile (lim : MlError.limits) (path : string) : MlSvm.svr_model =
    let
      val () = validateLimits lim
      val text =
        FileIo.readTextBounded (#maxBytes lim, path)
        handle FileIo.FileTooLarge _ =>
          MlError.fail (MlError.LimitExceeded, "LIBSVM .model file exceeds maxBytes")
    in
      decodeSvrModel lim text
    end

  fun writeSvrModelFile (path : string, model : MlSvm.svr_model) : unit =
    FileIo.writeTextAtomic (path, encodeSvrModel model)
end
