(* Constant-memory streaming CmdStan-compatible CSV draws codec preserving `#`
   adaptation metadata comments, sampler diagnostics (`lp__`, `accept_stat__`,
   `stepsize__`, `treedepth__`, `n_leapfrog__`, `divergent__`, `energy__`), and
   multi-dimensional `param.1.2` parameter tensors.

   Implements: STATS_STAN_CSV *)
structure StatsStanCsv :> STATS_STAN_CSV =
struct
  type stan_csv = {
    comments : string list list,
    paramNames : string list,
    nLeapfrog : Tensor.i64 option,
    stepSizes : Tensor.f64 option,
    idata : Mcmc.inference_data
  }

  val pow10Table : real vector = Vector.fromList [
    1.0, 1.0e1, 1.0e2, 1.0e3, 1.0e4, 1.0e5, 1.0e6, 1.0e7,
    1.0e8, 1.0e9, 1.0e10, 1.0e11, 1.0e12, 1.0e13, 1.0e14, 1.0e15
  ]

  fun isBlankByte (w : Word8.word) : bool =
    w = 0wx20 orelse w = 0wx09 orelse w = 0wx0D

  fun bufReader (buf : Word8Vector.vector, limit : int) (pos : int) : (char * int) option =
    if pos >= limit then NONE
    else SOME (Byte.byteToChar (Word8Vector.sub (buf, pos)), pos + 1)

  (* Zero-allocation fast decimal parser for simple finite floats with <= 15
     mantissa digits; falls back to `Real.scan` for exponents, long literals,
     or non-finite tokens (`nan`/`inf`). *)
  fun parseRealBytes (buf : Word8Vector.vector, s : int, e : int) : real =
    if s >= e then
      StatsError.fail (StatsError.InvalidFormat, "empty numeric field in CmdStan CSV")
    else
      let
        val b0 = Word8Vector.sub (buf, s)
        val (neg, startPos) =
          if b0 = 0wx2D then (true, s + 1)
          else if b0 = 0wx2B then (false, s + 1)
          else (false, s)
        fun scanFast (i : int, mant : Int64.int, totalDigits : int, fracDigits : int, seenDot : bool) : real option =
          if i >= e then
            if totalDigits = 0 orelse totalDigits > 15 orelse fracDigits > 15 then NONE
            else
              let
                val mReal = Real.fromLargeInt (Int64.toLarge mant)
                val v = if fracDigits = 0 then mReal else mReal / Vector.sub (pow10Table, fracDigits)
              in
                SOME (if neg then ~v else v)
              end
          else
            let val b = Word8Vector.sub (buf, i)
            in
              if b >= 0wx30 andalso b <= 0wx39 then
                let val d = Int64.fromInt (Word8.toInt b - 48)
                    val td = totalDigits + 1
                in
                  if td > 15 then NONE
                  else
                    scanFast (i + 1,
                      Int64.+ (Int64.* (mant, Int64.fromInt 10), d),
                      td,
                      if seenDot then fracDigits + 1 else fracDigits,
                      seenDot)
                end
              else if b = 0wx2E andalso not seenDot then
                scanFast (i + 1, mant, totalDigits, fracDigits, true)
              else NONE
            end
      in
        case scanFast (startPos, Int64.fromInt 0, 0, 0, false) of
          SOME v => v
        | NONE =>
            (case Real.scan (bufReader (buf, e)) s of
               SOME (v, nextPos) =>
                 if nextPos <> e then
                   let
                     val tok = Byte.bytesToString (Word8VectorSlice.vector
                       (Word8VectorSlice.slice (buf, s, SOME (e - s))))
                   in
                     StatsError.fail (StatsError.InvalidFormat,
                       "malformed numeric token '" ^ tok ^ "' in CmdStan CSV")
                   end
                 else if not (Real.isFinite v) then
                   StatsError.fail (StatsError.NonFiniteInput, "non-finite draw value in CmdStan CSV")
                 else v
             | NONE =>
                 let
                   val tok = Byte.bytesToString (Word8VectorSlice.vector
                     (Word8VectorSlice.slice (buf, s, SOME (e - s))))
                 in
                   StatsError.fail (StatsError.InvalidFormat,
                     "invalid numeric token '" ^ tok ^ "' in CmdStan CSV")
                 end)
      end

  fun growRealArray (arr : RealArray.array, curLen : int, minCap : int, maxDraws : int) : RealArray.array =
    let
      val doubled =
        if RealArray.length arr > maxDraws div 2 then maxDraws
        else RealArray.length arr * 2
      val newCap = Int.min (maxDraws, Int.max (minCap, Int.max (64, doubled)))
      val next = RealArray.array (newCap, 0.0)
      fun cp i = if i >= curLen then () else (RealArray.update (next, i, RealArray.sub (arr, i)); cp (i + 1))
      val () = cp 0
    in
      next
    end

  fun trimSliceToString (buf : Word8Vector.vector, s : int, e : int) : string =
    let
      fun skipL i = if i < e andalso isBlankByte (Word8Vector.sub (buf, i)) then skipL (i + 1) else i
      fun skipR i = if i > s andalso isBlankByte (Word8Vector.sub (buf, i - 1)) then skipR (i - 1) else i
      val a = skipL s
      val b = skipR e
    in
      if b <= a then ""
      else Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (buf, a, SOME (b - a))))
    end

  (* ---- Single-Chain Streaming Reader ---- *)

  fun readSingleChain (lim : StatsError.limits, prevHeaderOpt : string vector option,
                       expectedDrawsOpt : int option, bytesRemaining : IntInf.int ref,
                       src : ByteSource.source)
      : {comments : string list, headers : string vector, nDraws : int, cols : RealVector.vector array} =
    let
      val totalSize = ByteSource.size src
      val () =
        if IntInf.> (totalSize, !bytesRemaining) then
          StatsError.fail (StatsError.LimitExceeded,
            "CmdStan CSV size " ^ IntInf.toString totalSize ^ " exceeds maxBytes limit")
        else ()
      val () = bytesRemaining := IntInf.- (!bytesRemaining, totalSize)

      val maxFeatures = #maxFeatures lim
      val maxDraws = #maxDraws lim
      val maxLineBytes = IntInf.min (#maxBytes lim, IntInf.fromInt 16777216)
      val maxRetainedComments = 4096
      val maxCommentBytes = 262144

      val commentsRev = ref ([] : string list)
      val commentCount = ref 0
      val commentBytes = ref 0

      val headersRef = ref (NONE : string vector option)
      val colBufsRef = ref (NONE : RealArray.array array option)
      val nColsRef = ref 0
      val capRef = ref 0
      val nDrawsRef = ref 0

      fun parseHeaderLine (buf : Word8Vector.vector, s : int, e : int) : unit =
        let
          fun countCols (i : int, acc : int) : int =
            if i >= e then acc
            else if Word8Vector.sub (buf, i) = 0wx2C then
              let val next = acc + 1
              in
                if next > maxFeatures then
                  StatsError.fail (StatsError.LimitExceeded,
                    "CmdStan CSV header column count exceeds maxFeatures " ^ Int.toString maxFeatures)
                else countCols (i + 1, next)
              end
            else countCols (i + 1, acc)
          val nCols = countCols (s, 1)
          val () =
            if nCols > maxFeatures then
              StatsError.fail (StatsError.LimitExceeded,
                "CmdStan CSV header column count exceeds maxFeatures " ^ Int.toString maxFeatures)
            else ()
          fun extractNames (pos : int, accRev : string list) : string list =
            let
              fun findComma i =
                if i >= e then e
                else if Word8Vector.sub (buf, i) = 0wx2C then i
                else findComma (i + 1)
              val cPos = findComma pos
              val nm = trimSliceToString (buf, pos, cPos)
              val () =
                if nm = "" then
                  StatsError.fail (StatsError.InvalidFormat, "empty column name in CmdStan CSV header")
                else ()
            in
              if cPos >= e then List.rev (nm :: accRev)
              else extractNames (cPos + 1, nm :: accRev)
            end
          val namesList = extractNames (s, [])
          fun checkUnique ([], _) = ()
            | checkUnique (nm :: rest, seen) =
                if List.exists (fn x => x = nm) seen then
                  StatsError.fail (StatsError.InvalidFormat, "duplicate column '" ^ nm ^ "' in CmdStan CSV header")
                else checkUnique (rest, nm :: seen)
          val () = checkUnique (namesList, [])
          val hdrVec = Vector.fromList namesList
          val () =
            case prevHeaderOpt of
              NONE => ()
            | SOME prev =>
                if prev = hdrVec then ()
                else StatsError.fail (StatsError.ShapeMismatch, "CmdStan CSV headers do not match across chains")
          val initCap =
            case expectedDrawsOpt of
              SOME d => Int.max (1, Int.min (maxDraws, d))
            | NONE => Int.max (16, Int.min (256, maxDraws))
          val bufs = Array.tabulate (nCols, fn _ => RealArray.array (initCap, 0.0))
        in
          headersRef := SOME hdrVec;
          colBufsRef := SOME bufs;
          nColsRef := nCols;
          capRef := initCap
        end

      fun parseDataLine (buf : Word8Vector.vector, s : int, e : int) : unit =
        let
          val row = !nDrawsRef
          val () =
            if row + 1 > maxDraws then
              StatsError.fail (StatsError.LimitExceeded,
                "CmdStan CSV draw count exceeds maxDraws " ^ Int.toString maxDraws)
            else ()
          val nCols = !nColsRef
          val bufs = Option.valOf (!colBufsRef)
          val () =
            if row >= !capRef then
              let
                val nextCap = Int.min (maxDraws, Int.max (row + 1, Int.max (64, !capRef * 2)))
                fun growAll i =
                  if i >= nCols then ()
                  else
                    (Array.update (bufs, i, growRealArray (Array.sub (bufs, i), row, row + 1, maxDraws));
                     growAll (i + 1))
              in
                growAll 0;
                capRef := nextCap
              end
            else ()

          fun scanFields (pos : int, colIdx : int) : unit =
            let
              fun findComma i =
                if i >= e then e
                else if Word8Vector.sub (buf, i) = 0wx2C then i
                else findComma (i + 1)
              val cPos = findComma pos
              val () =
                if colIdx >= nCols then
                  StatsError.fail (StatsError.InvalidFormat,
                    "CmdStan CSV data row has more columns than header (" ^ Int.toString nCols ^ ")")
                else ()
              fun skipL i = if i < cPos andalso isBlankByte (Word8Vector.sub (buf, i)) then skipL (i + 1) else i
              fun skipR i = if i > pos andalso isBlankByte (Word8Vector.sub (buf, i - 1)) then skipR (i - 1) else i
              val a = skipL pos
              val b = skipR cPos
              val v = parseRealBytes (buf, a, b)
              val () = RealArray.update (Array.sub (bufs, colIdx), row, v)
            in
              if cPos >= e then
                if colIdx + 1 <> nCols then
                  StatsError.fail (StatsError.InvalidFormat,
                    "CmdStan CSV data row has fewer columns than header (" ^ Int.toString nCols ^ ")")
                else ()
              else scanFields (cPos + 1, colIdx + 1)
            end
        in
          scanFields (s, 0);
          nDrawsRef := row + 1
        end

      fun handleLineSlice (buf : Word8Vector.vector, rawS : int, rawE : int) : unit =
        let
          val e =
            if rawE > rawS andalso Word8Vector.sub (buf, rawE - 1) = 0wx0D then rawE - 1
            else rawE
          fun skipWs i =
            if i < e andalso isBlankByte (Word8Vector.sub (buf, i)) then skipWs (i + 1)
            else i
          val p0 = skipWs rawS
        in
          if p0 >= e then ()
          else if Word8Vector.sub (buf, p0) = 0wx23 then
            let
              val cStart =
                if p0 + 1 < e andalso Word8Vector.sub (buf, p0 + 1) = 0wx20 then p0 + 2
                else p0 + 1
              val cLen = e - cStart
            in
              if !commentCount < maxRetainedComments andalso !commentBytes + cLen <= maxCommentBytes then
                let
                  val txt = Byte.bytesToString (Word8VectorSlice.vector
                    (Word8VectorSlice.slice (buf, cStart, SOME cLen)))
                in
                  commentsRev := txt :: !commentsRev;
                  commentCount := !commentCount + 1;
                  commentBytes := !commentBytes + cLen
                end
              else ()
            end
          else
            case !headersRef of
              NONE => parseHeaderLine (buf, p0, e)
            | SOME _ => parseDataLine (buf, p0, e)
        end

      val chunkSize = 32768
      val carry = ref (Word8Vector.fromList [])
      val offset = ref (IntInf.fromInt 0)

      fun readLoop () : unit =
        if IntInf.>= (!offset, totalSize) then ()
        else
          let
            val avail = IntInf.- (totalSize, !offset)
            val takeN = if IntInf.< (IntInf.fromInt chunkSize, avail) then chunkSize else IntInf.toInt avail
            val chunk = ByteSource.readAt (src, !offset, takeN)
            val clen = Word8Vector.length chunk
          in
            if clen = 0 then ()
            else
              let
                val () = offset := IntInf.+ (!offset, IntInf.fromInt clen)
                val buf =
                  if Word8Vector.length (!carry) = 0 then chunk
                  else Word8Vector.concat [!carry, chunk]
                val blen = Word8Vector.length buf
                fun scanLines (lineStart : int, pos : int) : int =
                  if pos >= blen then lineStart
                  else if Word8Vector.sub (buf, pos) = 0wx0A then
                    (handleLineSlice (buf, lineStart, pos);
                     scanLines (pos + 1, pos + 1))
                  else scanLines (lineStart, pos + 1)
                val remStart = scanLines (0, 0)
                val remLen = blen - remStart
              in
                if remLen > 0 andalso IntInf.> (IntInf.fromInt remLen, maxLineBytes) then
                  StatsError.fail (StatsError.LimitExceeded, "CmdStan CSV line exceeds maxBytes")
                else ();
                carry :=
                  (if remLen = 0 then Word8Vector.fromList []
                   else Word8VectorSlice.vector (Word8VectorSlice.slice (buf, remStart, SOME remLen)));
                readLoop ()
              end
          end

      val () = readLoop ()
      val () =
        if Word8Vector.length (!carry) > 0 then
          handleLineSlice (!carry, 0, Word8Vector.length (!carry))
        else ()

      val headers =
        case !headersRef of
          SOME h => h
        | NONE => StatsError.fail (StatsError.EmptyData, "CmdStan CSV contains no header line")
      val nDraws = !nDrawsRef
      val () =
        if nDraws <= 0 then
          StatsError.fail (StatsError.EmptyData, "CmdStan CSV contains no draw rows")
        else ()
      val () =
        case expectedDrawsOpt of
          NONE => ()
        | SOME d =>
            if nDraws <> d then
              StatsError.fail (StatsError.ShapeMismatch,
                "CmdStan CSV chain draw count (" ^ Int.toString nDraws ^ ") mismatches first chain (" ^ Int.toString d ^ ")")
            else ()
      val bufs = Option.valOf (!colBufsRef)
      val nCols = !nColsRef
      val trimmedCols = Array.tabulate (nCols, fn j =>
        let val a = Array.sub (bufs, j)
        in RealVector.tabulate (nDraws, fn i => RealArray.sub (a, i)) end)
    in
      {
        comments = List.rev (!commentsRev),
        headers = headers,
        nDraws = nDraws,
        cols = trimmedCols
      }
    end

  (* ---- Parameter Name Parsing & Grouping ---- *)

  datatype param_group =
      ScalarParam of string * int
    | ArrayParam of string * int list * (int * int list) list

  fun isAllDigits (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then n > 0
        else
          let val c = Char.ord (String.sub (s, i))
          in c >= 48 andalso c <= 57 andalso lp (i + 1) end
    in
      lp 0
    end

  fun parsePositiveInt (s : string) : int =
    (case Int.fromString s of
       SOME v =>
         if v >= 1 then v
         else StatsError.fail (StatsError.InvalidFormat, "CmdStan array index must be >= 1, got '" ^ s ^ "'")
     | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid CmdStan array index '" ^ s ^ "'"))
    handle Overflow =>
      StatsError.fail (StatsError.LimitExceeded, "CmdStan array index overflows int: '" ^ s ^ "'")

  fun splitParamCol (colName : string) : string * int list =
    case String.fields (fn c => c = #".") colName of
      [] => (colName, [])
    | [_] => (colName, [])
    | base :: idxSegs =>
        if base <> "" andalso List.all isAllDigits idxSegs then
          (base, List.map parsePositiveInt idxSegs)
        else
          (colName, [])

  fun isStanStatCol (name : string) : bool =
    name = "lp__" orelse name = "accept_stat__" orelse name = "stepsize__"
    orelse name = "treedepth__" orelse name = "n_leapfrog__"
    orelse name = "divergent__" orelse name = "energy__"

  fun findColIdx (headers : string vector, name : string) : int option =
    let
      val n = Vector.length headers
      fun lp i =
        if i >= n then NONE
        else if Vector.sub (headers, i) = name then SOME i
        else lp (i + 1)
    in
      lp 0
    end

  fun extractChainDraws (chainCols : RealVector.vector option array array, colIdx : int,
                         nChains : int, nDraws : int) : Tensor.f64 =
    let
      val arr = RealArray.array (nChains * nDraws, 0.0)
      fun fillChain c =
        if c >= nChains then ()
        else
          let
            val colOpt = Array.sub (Array.sub (chainCols, c), colIdx)
            val rv = Option.valOf colOpt
            val base = c * nDraws
            fun fillDraw d =
              if d >= nDraws then ()
              else (RealArray.update (arr, base + d, RealVector.sub (rv, d)); fillDraw (d + 1))
          in
            fillDraw 0;
            Array.update (Array.sub (chainCols, c), colIdx, NONE);
            fillChain (c + 1)
          end
      val () = fillChain 0
    in
      Tensor.fromRealVector ([nChains, nDraws], RealArray.vector arr)
    end

  fun groupAndBuild (headers : string vector, chainCols : RealVector.vector option array array,
                     nChains : int, nDraws : int, comments : string list list) : stan_csv =
    let
      val nCols = Vector.length headers
      val lpIdx = findColIdx (headers, "lp__")
      val accIdx = findColIdx (headers, "accept_stat__")
      val stepIdx = findColIdx (headers, "stepsize__")
      val tdIdx = findColIdx (headers, "treedepth__")
      val nlIdx = findColIdx (headers, "n_leapfrog__")
      val divIdx = findColIdx (headers, "divergent__")
      val enIdx = findColIdx (headers, "energy__")

      val hasAnySampleStat =
        Option.isSome lpIdx orelse Option.isSome accIdx orelse Option.isSome stepIdx
        orelse Option.isSome tdIdx orelse Option.isSome divIdx orelse Option.isSome enIdx

      fun takeStatOrZero (idxOpt : int option) : Tensor.f64 =
        case idxOpt of
          SOME idx => extractChainDraws (chainCols, idx, nChains, nDraws)
        | NONE => Tensor.zeros TensorDtype.f64 [nChains, nDraws]

      val stepSizesOpt =
        case stepIdx of
          NONE => NONE
        | SOME idx => SOME (extractChainDraws (chainCols, idx, nChains, nDraws))

      val nLeapfrogOpt =
        case nlIdx of
          NONE => NONE
        | SOME idx =>
            let
              val t = extractChainDraws (chainCols, idx, nChains, nDraws)
              val rv = Tensor.toRealVector t
              val iv = Vector.tabulate (RealVector.length rv, fn i => Int64.fromInt (Real.round (RealVector.sub (rv, i))))
            in
              SOME (Tensor.fromVector TensorDtype.i64 ([nChains, nDraws], iv))
            end

      val sampleStatsOpt =
        if not hasAnySampleStat then NONE
        else
          let
            val lp = takeStatOrZero lpIdx
            val acc = takeStatOrZero accIdx
            val en = takeStatOrZero enIdx
            val td =
              case tdIdx of
                NONE => Tensor.zeros TensorDtype.i64 [nChains, nDraws]
              | SOME idx =>
                  let
                    val t = extractChainDraws (chainCols, idx, nChains, nDraws)
                    val rv = Tensor.toRealVector t
                    val iv = Vector.tabulate (RealVector.length rv, fn i => Int64.fromInt (Real.round (RealVector.sub (rv, i))))
                  in
                    Tensor.fromVector TensorDtype.i64 ([nChains, nDraws], iv)
                  end
            val divMask =
              case divIdx of
                NONE => Tensor.full TensorDtype.bool ([nChains, nDraws], false)
              | SOME idx =>
                  let
                    val t = extractChainDraws (chainCols, idx, nChains, nDraws)
                    val rv = Tensor.toRealVector t
                    val bv = Vector.tabulate (RealVector.length rv, fn i => Real.abs (RealVector.sub (rv, i)) >= 0.5)
                  in
                    Tensor.fromVector TensorDtype.bool ([nChains, nDraws], bv)
                  end
            val step1d =
              case stepSizesOpt of
                NONE => Tensor.zeros TensorDtype.f64 [nChains]
              | SOME st =>
                  let
                    val rv = Tensor.toRealVector st
                    val lastPerChain = RealVector.tabulate (nChains, fn c => RealVector.sub (rv, c * nDraws + (nDraws - 1)))
                  in
                    Tensor.fromRealVector ([nChains], lastPerChain)
                  end
          in
            SOME {
              lp = lp,
              divergent = divMask,
              energy = en,
              treeDepth = td,
              acceptStat = acc,
              stepSize = step1d
            }
          end

      (* Group remaining parameter columns preserving order of first appearance *)
      val paramEntriesRev = ref ([] : (string * (int * int list) list) list)
      fun addParamCol (j : int) : unit =
        if j >= nCols then ()
        else
          let val nm = Vector.sub (headers, j)
          in
            if isStanStatCol nm then addParamCol (j + 1)
            else
              let
                val (base, idxs) = splitParamCol nm
                fun insert [] = [(base, [(j, idxs)])]
                  | insert ((b, xs) :: rest) =
                      if b = base then (b, (j, idxs) :: xs) :: rest
                      else (b, xs) :: insert rest
              in
                paramEntriesRev := insert (!paramEntriesRev);
                addParamCol (j + 1)
              end
          end
      val () = addParamCol 0
      val grouped = List.map (fn (b, xs) => (b, List.rev xs)) (!paramEntriesRev)

      fun buildParamTensor (base : string, cols : (int * int list) list) : string * Tensor.f64 =
        case cols of
          [(colIdx, [])] =>
            (base, extractChainDraws (chainCols, colIdx, nChains, nDraws))
        | _ =>
            let
              val rk =
                case cols of
                  (_, idxs) :: _ => List.length idxs
                | [] => 0
              val () =
                if rk = 0 orelse List.exists (fn (_, idxs) => List.length idxs <> rk) cols then
                  StatsError.fail (StatsError.InvalidFormat,
                    "inconsistent array rank for CmdStan parameter '" ^ base ^ "'")
                else ()
              val dims =
                List.tabulate (rk, fn axis =>
                  List.foldl (fn ((_, idxs), mx) => Int.max (mx, List.nth (idxs, axis))) 0 cols)
              val elemCount = List.foldl (op *) 1 dims
              val () =
                if List.length cols <> elemCount then
                  StatsError.fail (StatsError.InvalidFormat,
                    "incomplete index grid for CmdStan parameter '" ^ base ^ "'")
                else ()
              val strides =
                let
                  fun go [] = ([], 1)
                    | go (d :: ds) =
                        let val (sts, p) = go ds
                        in (p :: sts, p * d) end
                in
                  #1 (go dims)
                end
              fun flatIndex (idxs : int list) : int =
                ListPair.foldl (fn (ix, st, acc) => acc + (ix - 1) * st) 0 (idxs, strides)
              val mapArr = Array.array (elemCount, ~1)
              val () = List.app (fn (colIdx, idxs) =>
                let val f = flatIndex idxs
                in
                  if f < 0 orelse f >= elemCount then
                    StatsError.fail (StatsError.InvalidFormat, "out-of-range index for parameter '" ^ base ^ "'")
                  else if Array.sub (mapArr, f) <> ~1 then
                    StatsError.fail (StatsError.InvalidFormat, "duplicate index for parameter '" ^ base ^ "'")
                  else Array.update (mapArr, f, colIdx)
                end) cols
              val () =
                let
                  fun chk f =
                    if f >= elemCount then ()
                    else if Array.sub (mapArr, f) = ~1 then
                      StatsError.fail (StatsError.InvalidFormat, "missing element in CmdStan parameter '" ^ base ^ "'")
                    else chk (f + 1)
                in chk 0 end
              val totalElems = nChains * nDraws * elemCount
              val outArr = RealArray.array (totalElems, 0.0)
              fun copySub f =
                if f >= elemCount then ()
                else
                  let
                    val colIdx = Array.sub (mapArr, f)
                    fun copyChain c =
                      if c >= nChains then ()
                      else
                        let
                          val rv = Option.valOf (Array.sub (Array.sub (chainCols, c), colIdx))
                          val cBase = c * nDraws * elemCount + f
                          fun copyDraw d =
                            if d >= nDraws then ()
                            else
                              (RealArray.update (outArr, cBase + d * elemCount, RealVector.sub (rv, d));
                               copyDraw (d + 1))
                        in
                          copyDraw 0;
                          Array.update (Array.sub (chainCols, c), colIdx, NONE);
                          copyChain (c + 1)
                        end
                  in
                    copyChain 0;
                    copySub (f + 1)
                  end
              val () = copySub 0
            in
              (base, Tensor.fromRealVector (nChains :: nDraws :: dims, RealArray.vector outArr))
            end

      val posterior = List.map buildParamTensor grouped
      val paramNames = List.map #1 posterior
    in
      {
        comments = comments,
        paramNames = paramNames,
        nLeapfrog = nLeapfrogOpt,
        stepSizes = stepSizesOpt,
        idata = {
          nChains = nChains,
          nDraws = nDraws,
          posterior = posterior,
          logLikelihood = NONE,
          posteriorPredictive = [],
          sampleStats = sampleStatsOpt
        }
      }
    end

  fun readSources (lim : StatsError.limits) (srcs : ByteSource.source list) : stan_csv =
    let
      val nChains = List.length srcs
      val () =
        if nChains = 0 then
          StatsError.fail (StatsError.EmptyData, "readSources requires at least one source")
        else if nChains > #maxChains lim then
          StatsError.fail (StatsError.LimitExceeded,
            "CmdStan CSV chain count " ^ Int.toString nChains ^ " exceeds maxChains " ^ Int.toString (#maxChains lim))
        else ()
      val bytesRemaining = ref (#maxBytes lim)
      fun readAll ([], _, _, commentsAcc, colsAcc) = (List.rev commentsAcc, List.rev colsAcc)
        | readAll (s :: rest, prevHdrOpt, expDrawsOpt, commentsAcc, colsAcc) =
            let
              val res = readSingleChain (lim, prevHdrOpt, expDrawsOpt, bytesRemaining, s)
              val optCols = Array.tabulate (Array.length (#cols res), fn j => SOME (Array.sub (#cols res, j)))
            in
              readAll (rest, SOME (#headers res), SOME (#nDraws res),
                #comments res :: commentsAcc, (res, optCols) :: colsAcc)
            end
      val (commentsList, chainResults) = readAll (srcs, NONE, NONE, [], [])
      val firstRes = #1 (List.hd chainResults)
      val chainCols = Array.fromList (List.map #2 chainResults)
    in
      groupAndBuild (#headers firstRes, chainCols, nChains, #nDraws firstRes, commentsList)
    end

  fun readSource (lim : StatsError.limits) (src : ByteSource.source) : stan_csv =
    readSources lim [src]

  fun readFiles (lim : StatsError.limits) (paths : string list) : stan_csv =
    let
      val srcs = List.map ByteSource.fromFile paths
      val res =
        readSources lim srcs
        handle ex => (List.app ByteSource.close srcs; raise ex)
      val () = List.app ByteSource.close srcs
    in
      res
    end

  fun readFile (lim : StatsError.limits) (path : string) : stan_csv =
    readFiles lim [path]

  (* ---- Streaming Writers ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, "cannot write non-finite real to CmdStan CSV")
    else if Real.== (x, 0.0) then "0"
    else
      let val raw = Real.fmt (StringCvt.GEN (SOME 17)) x
      in String.map (fn #"~" => #"-" | c => c) raw end

  fun fmtInt64 (x : Int64.int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int64.toString x)

  fun expandParamHeaders (name : string, dims : int list) : string list =
    case dims of
      [] => [name]
    | _ =>
        let
          fun gen [] = [[]]
            | gen (d :: ds) =
                let val tails = gen ds
                in
                  List.concat (List.tabulate (d, fn i =>
                    List.map (fn t => Int.toString (i + 1) :: t) tails))
                end
        in
          List.map (fn idxs => name ^ "." ^ String.concatWith "." idxs) (gen dims)
        end

  fun writeChainInternal (comments : string list, chain : int, nLeapOpt : Tensor.i64 option,
                          stepSizesOpt : Tensor.f64 option, sink : ByteSink.sink,
                          idata : Mcmc.inference_data) : unit =
    let
      val nc = #nChains idata
      val nd = #nDraws idata
      val () =
        if nc < 1 orelse nd < 1 then
          StatsError.fail (StatsError.InvalidInput, "InferenceData must have nChains >= 1 and nDraws >= 1")
        else if chain < 0 orelse chain >= nc then
          StatsError.fail (StatsError.InvalidInput, "chain index out of range")
        else ()

      val postCols =
        List.map (fn (nm, t) =>
          let
            val ct = Tensor.contiguous t
          in
            case Tensor.shape ct of
              c :: d :: tailDims =>
                if c <> nc orelse d <> nd then
                  StatsError.fail (StatsError.ShapeMismatch, "posterior '" ^ nm ^ "' leading dims mismatch")
                else
                  let
                    val elemCount = List.foldl (op *) 1 tailDims
                    val () =
                      if elemCount <= 0 then
                        StatsError.fail (StatsError.InvalidInput, "posterior '" ^ nm ^ "' has empty trailing dimension")
                      else ()
                  in
                    (nm, tailDims, elemCount, Tensor.toRealVector ct)
                  end
            | _ => StatsError.fail (StatsError.ShapeMismatch, "posterior '" ^ nm ^ "' must have rank >= 2")
          end) (#posterior idata)

      val ssPrepared =
        case #sampleStats idata of
          NONE => NONE
        | SOME ss =>
            let
              fun chkSh (nm, t, exp) =
                if Tensor.shape t = exp then ()
                else StatsError.fail (StatsError.ShapeMismatch, "sampleStats." ^ nm ^ " shape mismatch")
              val () = chkSh ("lp", #lp ss, [nc, nd])
              val () = chkSh ("acceptStat", #acceptStat ss, [nc, nd])
              val () = chkSh ("stepSize", #stepSize ss, [nc])
              val () = chkSh ("treeDepth", #treeDepth ss, [nc, nd])
              val () = chkSh ("divergent", #divergent ss, [nc, nd])
              val () = chkSh ("energy", #energy ss, [nc, nd])
              val lp = Tensor.toRealVector (Tensor.contiguous (#lp ss))
              val acc = Tensor.toRealVector (Tensor.contiguous (#acceptStat ss))
              val st1d = Tensor.toRealVector (Tensor.contiguous (#stepSize ss))
              val td = Tensor.toVector (Tensor.contiguous (#treeDepth ss))
              val divg = Tensor.toVector (Tensor.contiguous (#divergent ss))
              val en = Tensor.toRealVector (Tensor.contiguous (#energy ss))
              val stPerDrawOpt = Option.map (fn t => (chkSh ("stepSizes", t, [nc, nd]); Tensor.toRealVector (Tensor.contiguous t))) stepSizesOpt
              val nlOpt = Option.map (fn t => (chkSh ("nLeapfrog", t, [nc, nd]); Tensor.toVector (Tensor.contiguous t))) nLeapOpt
            in
              SOME {lp = lp, acc = acc, st1d = st1d, stPerDraw = stPerDrawOpt,
                    td = td, nl = nlOpt, divg = divg, en = en}
            end

      val () = List.app (fn c => ByteSink.writeString (sink, "# " ^ c ^ "\n")) comments

      val statHeaders =
        case ssPrepared of
          NONE => []
        | SOME _ => ["lp__", "accept_stat__", "stepsize__", "treedepth__", "n_leapfrog__", "divergent__", "energy__"]
      val paramHeaders =
        List.concat (List.map (fn (nm, dims, _, _) => expandParamHeaders (nm, dims)) postCols)
      val allHeaders = statHeaders @ paramHeaders
      val () =
        if List.null allHeaders then
          StatsError.fail (StatsError.EmptyData, "InferenceData contains no columns to write")
        else ()
      val () = ByteSink.writeString (sink, String.concatWith "," allHeaders ^ "\n")

      fun writeRow d =
        if d >= nd then ()
        else
          let
            val cdIdx = chain * nd + d
            val statTokens =
              case ssPrepared of
                NONE => []
              | SOME ss =>
                  let
                    val stepV =
                      case #stPerDraw ss of
                        SOME rv => RealVector.sub (rv, cdIdx)
                      | NONE => RealVector.sub (#st1d ss, chain)
                    val nlStr =
                      case #nl ss of
                        SOME iv => fmtInt64 (Vector.sub (iv, cdIdx))
                      | NONE => "0"
                    val divStr = if Vector.sub (#divg ss, cdIdx) then "1" else "0"
                  in
                    [
                      fmtReal (RealVector.sub (#lp ss, cdIdx)),
                      fmtReal (RealVector.sub (#acc ss, cdIdx)),
                      fmtReal stepV,
                      fmtInt64 (Vector.sub (#td ss, cdIdx)),
                      nlStr,
                      divStr,
                      fmtReal (RealVector.sub (#en ss, cdIdx))
                    ]
                  end
            val paramTokensRev = ref ([] : string list)
            val () = List.app (fn (_, _, elemCount, rv) =>
              let
                val base = (chain * nd + d) * elemCount
                fun lp k =
                  if k >= elemCount then ()
                  else
                    (paramTokensRev := fmtReal (RealVector.sub (rv, base + k)) :: !paramTokensRev;
                     lp (k + 1))
              in
                lp 0
              end) postCols
            val rowTokens = statTokens @ List.rev (!paramTokensRev)
          in
            ByteSink.writeString (sink, String.concatWith "," rowTokens ^ "\n");
            writeRow (d + 1)
          end
    in
      writeRow 0
    end

  fun writeChainSink {comments : string list, chain : int} (sink : ByteSink.sink, idata : Mcmc.inference_data) : unit =
    writeChainInternal (comments, chain, NONE, NONE, sink, idata)

  fun writeSink {comments : string list} (sink : ByteSink.sink, idata : Mcmc.inference_data) : unit =
    if #nChains idata <> 1 then
      StatsError.fail (StatsError.ShapeMismatch,
        "StatsStanCsv.writeSink expects nChains = 1 (use writeChainSink or writeFiles for multi-chain)")
    else
      writeChainInternal (comments, 0, NONE, NONE, sink, idata)

  fun writeFile {comments : string list} (path : string, idata : Mcmc.inference_data) : unit =
    if #nChains idata <> 1 then
      StatsError.fail (StatsError.ShapeMismatch,
        "StatsStanCsv.writeFile expects nChains = 1 (use writeFiles for multi-chain)")
    else
      FileIo.withAtomicFile path (fn sink => writeChainInternal (comments, 0, NONE, NONE, sink, idata))

  fun writeFiles {comments : string list} (paths : string list, idata : Mcmc.inference_data) : unit =
    let
      val nc = #nChains idata
      val () =
        if List.length paths <> nc then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsStanCsv.writeFiles: path count mismatches nChains (" ^ Int.toString nc ^ ")")
        else ()
      fun go ([], _) = ()
        | go (p :: ps, c) =
            (FileIo.withAtomicFile p (fn sink => writeChainInternal (comments, c, NONE, NONE, sink, idata));
             go (ps, c + 1))
    in
      go (paths, 0)
    end

  fun writeStanCsvFile (path : string, csv : stan_csv) : unit =
    let
      val idata = #idata csv
      val () =
        if #nChains idata <> 1 then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsStanCsv.writeStanCsvFile expects nChains = 1 (use writeStanCsvFiles)")
        else ()
      val cmts = case #comments csv of c :: _ => c | [] => []
    in
      FileIo.withAtomicFile path (fn sink =>
        writeChainInternal (cmts, 0, #nLeapfrog csv, #stepSizes csv, sink, idata))
    end

  fun writeStanCsvFiles (paths : string list, csv : stan_csv) : unit =
    let
      val idata = #idata csv
      val nc = #nChains idata
      val () =
        if List.length paths <> nc then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsStanCsv.writeStanCsvFiles: path count mismatches nChains")
        else ()
      val cmtsList = #comments csv
      fun commentsFor c =
        if c < List.length cmtsList then List.nth (cmtsList, c) else []
      fun go ([], _) = ()
        | go (p :: ps, c) =
            (FileIo.withAtomicFile p (fn sink =>
               writeChainInternal (commentsFor c, c, #nLeapfrog csv, #stepSizes csv, sink, idata));
             go (ps, c + 1))
    in
      go (paths, 0)
    end
end
