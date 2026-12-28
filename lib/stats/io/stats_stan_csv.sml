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

  (* Zero-allocation fast decimal parser for simple finite floats with <= 15
     mantissa digits; falls back to strict ASCII + `Real.scan` for exponents,
     long literals, or non-finite tokens (`nan`/`inf`). *)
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
            let
              val tok = Byte.bytesToString (Word8VectorSlice.vector
                (Word8VectorSlice.slice (buf, s, SOME (e - s))))
            in
              if isSpecialNonFinite tok then
                StatsError.fail (StatsError.NonFiniteInput, "non-finite draw value in CmdStan CSV")
              else
                case normalizeAsciiReal tok of
                  NONE =>
                    StatsError.fail (StatsError.InvalidFormat,
                      "invalid numeric token '" ^ tok ^ "' in CmdStan CSV")
                | SOME norm =>
                    (case Real.scan Substring.getc (Substring.full norm) of
                       SOME (v, rem) =>
                         if not (Substring.isEmpty rem) then
                           StatsError.fail (StatsError.InvalidFormat,
                             "malformed numeric token '" ^ tok ^ "' in CmdStan CSV")
                         else if not (Real.isFinite v) then
                           StatsError.fail (StatsError.NonFiniteInput, "non-finite draw value in CmdStan CSV")
                         else v
                     | NONE =>
                         StatsError.fail (StatsError.InvalidFormat,
                           "invalid numeric token '" ^ tok ^ "' in CmdStan CSV"))
            end
      end

  fun growRealArray (arr : RealArray.array, curLen : int, minCap : int, maxDraws : int, nCols : int) : RealArray.array =
    let
      val doubled =
        if RealArray.length arr > maxDraws div 2 then maxDraws
        else RealArray.length arr * 2
      val minGrow = Int.max (2, Int.min (64, 131072 div Int.max (1, nCols)))
      val newCap = Int.min (maxDraws, Int.max (minCap, Int.max (minGrow, doubled)))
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

  fun readSingleChain (lim : StatsLimits.t, prevHeaderOpt : string vector option,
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
      val maxDrawsEffRef = ref maxDraws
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
          val hdrArr = Array.array (nCols, "")
          fun fillNames (pos : int, idx : int) : unit =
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
              Array.update (hdrArr, idx, nm);
              if cPos >= e then ()
              else fillNames (cPos + 1, idx + 1)
            end
          val () = fillNames (s, 0)
          val hdrVec = Array.vector hdrArr
          val () =
            let
              val () = ArraySort.sortInPlace String.compare hdrArr
              fun checkAdj i =
                if i + 1 >= nCols then ()
                else
                  let
                    val a = Array.sub (hdrArr, i)
                    val b = Array.sub (hdrArr, i + 1)
                  in
                    if a = b then
                      StatsError.fail (StatsError.InvalidFormat, "duplicate column '" ^ a ^ "' in CmdStan CSV header")
                    else checkAdj (i + 1)
                  end
            in
              checkAdj 0
            end
          val () =
            case prevHeaderOpt of
              NONE => ()
            | SOME prev =>
                if prev = hdrVec then ()
                else StatsError.fail (StatsError.ShapeMismatch, "CmdStan CSV headers do not match across chains")
          val minRowBytes = IntInf.* (IntInf.fromInt nCols, IntInf.fromInt 8)
          val () =
            if IntInf.> (minRowBytes, #maxBytes lim) then
              StatsError.fail (StatsError.LimitExceeded,
                "CmdStan CSV column buffer requirement exceeds maxBytes")
            else ()
          val maxCapByBytesInf = IntInf.div (#maxBytes lim, minRowBytes)
          val maxCapByBytes = IntInf.toInt (IntInf.min (IntInf.fromInt maxDraws, maxCapByBytesInf))
          val initBudgetBytes = IntInf.min (#maxBytes lim, IntInf.fromInt 1048576)
          val capByInitBudget =
            IntInf.toInt (IntInf.min (IntInf.fromInt 256, IntInf.div (initBudgetBytes, minRowBytes)))
          val initCap =
            case expectedDrawsOpt of
              SOME d =>
                let
                  val chainBudget = IntInf.min (#maxBytes lim, IntInf.fromInt 4194304)
                  val capByChainBudget =
                    IntInf.toInt (IntInf.min (IntInf.fromInt maxDraws, IntInf.div (chainBudget, minRowBytes)))
                in
                  Int.max (1, Int.min (maxDraws, Int.min (d, Int.min (maxCapByBytes, capByChainBudget))))
                end
            | NONE => Int.max (1, Int.min (maxDraws, Int.min (256, Int.min (maxCapByBytes, capByInitBudget))))
          val bufs = Array.tabulate (nCols, fn _ => RealArray.array (initCap, 0.0))
        in
          headersRef := SOME hdrVec;
          colBufsRef := SOME bufs;
          nColsRef := nCols;
          capRef := initCap;
          maxDrawsEffRef := Int.min (maxDraws, Int.min (RealArray.maxLen, maxCapByBytes))
        end

      fun parseDataLine (buf : Word8Vector.vector, s : int, e : int) : unit =
        let
          val row = !nDrawsRef
          val effMaxDraws = !maxDrawsEffRef
          val () =
            if row + 1 > effMaxDraws then
              StatsError.fail (StatsError.LimitExceeded,
                "CmdStan CSV draw count exceeds maxDraws or maxBytes limit")
            else ()
          val nCols = !nColsRef
          val bufs = Option.valOf (!colBufsRef)
          val () =
            if row >= !capRef then
              let
                val minGrow = Int.max (2, Int.min (64, 131072 div Int.max (1, nCols)))
                val doubled =
                  if !capRef > effMaxDraws div 2 then effMaxDraws
                  else !capRef * 2
                val nextCap = Int.min (effMaxDraws, Int.max (row + 1, Int.max (minGrow, doubled)))
                fun growAll i =
                  if i >= nCols then ()
                  else
                    (Array.update (bufs, i, growRealArray (Array.sub (bufs, i), row, row + 1, effMaxDraws, nCols));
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
                val firstNl = findNewline (chunk, 0, clen)
              in
                if firstNl < 0 then
                  let
                    val nextCarryLen = IntInf.+ (IntInf.fromInt (!carryLen), IntInf.fromInt clen)
                  in
                    if IntInf.> (nextCarryLen, maxLineBytes)
                       orelse IntInf.> (nextCarryLen, IntInf.fromInt Word8Vector.maxLen) then
                      StatsError.fail (StatsError.LimitExceeded, "CmdStan CSV line exceeds maxBytes")
                    else
                      (carryRev := chunk :: !carryRev;
                       carryLen := IntInf.toInt nextCarryLen;
                       readLoop ())
                  end
                else
                  let
                    val () =
                      if !carryLen = 0 then
                        handleLineSlice (chunk, 0, firstNl)
                      else
                        let
                          val totalLineLen = IntInf.+ (IntInf.fromInt (!carryLen), IntInf.fromInt firstNl)
                          val () =
                            if IntInf.> (totalLineLen, maxLineBytes)
                               orelse IntInf.> (totalLineLen, IntInf.fromInt Word8Vector.maxLen) then
                              StatsError.fail (StatsError.LimitExceeded, "CmdStan CSV line exceeds maxBytes")
                            else ()
                          val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME firstNl))
                          val fullLine = Word8Vector.concat (List.rev (prefix :: !carryRev))
                        in
                          carryRev := [];
                          carryLen := 0;
                          handleLineSlice (fullLine, 0, Word8Vector.length fullLine)
                        end
                    fun scanRest (lineStart : int) : int =
                      if lineStart >= clen then clen
                      else
                        let val nl = findNewline (chunk, lineStart, clen)
                        in
                          if nl < 0 then lineStart
                          else (handleLineSlice (chunk, lineStart, nl); scanRest (nl + 1))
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
          in handleLineSlice (tailLine, 0, Word8Vector.length tailLine) end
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
      val () = colBufsRef := NONE
      val nCols = !nColsRef
      val emptyRealArr = RealArray.array (0, 0.0)
      val trimmedCols = Array.tabulate (nCols, fn j =>
        let
          val a = Array.sub (bufs, j)
          val () = Array.update (bufs, j, emptyRealArr)
        in
          if nDraws = RealArray.length a then RealArray.vector a
          else RealVector.tabulate (nDraws, fn i => RealArray.sub (a, i))
        end)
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

  fun splitParamCol (colName : string) : string * int list =
    let
      val n = String.size colName
      fun findDot i =
        if i >= n then ~1
        else if String.sub (colName, i) = #"." then i
        else findDot (i + 1)
      val d0 = findDot 0
    in
      if d0 <= 0 then (colName, [])
      else
        let
          val base = String.substring (colName, 0, d0)
          fun parseSegs (pos, accRev) =
            if pos >= n then SOME (List.rev accRev)
            else
              let
                fun scanDigits (i, acc, hasDigit) =
                  if i >= n orelse String.sub (colName, i) = #"." then
                    if not hasDigit then NONE
                    else SOME (acc, i)
                  else
                    let val c = Char.ord (String.sub (colName, i))
                    in
                      if c >= 48 andalso c <= 57 then
                        scanDigits (i + 1, acc * 10 + (c - 48), true)
                      else NONE
                    end
                    handle Overflow =>
                      StatsError.fail (StatsError.LimitExceeded,
                        "CmdStan array index overflows int in '" ^ colName ^ "'")
              in
                case scanDigits (pos, 0, false) of
                  NONE => NONE
                | SOME (v, nextPos) =>
                    if nextPos >= n then SOME (List.rev (v :: accRev))
                    else if nextPos + 1 >= n then NONE
                    else parseSegs (nextPos + 1, v :: accRev)
              end
        in
          case parseSegs (d0 + 1, []) of
            SOME idxs =>
              (if List.length idxs > 6 then
                 StatsError.fail (StatsError.LimitExceeded,
                   "CmdStan array rank exceeds max rank in '" ^ colName ^ "'")
               else ();
               List.app (fn ix =>
                 if ix < 1 then
                   StatsError.fail (StatsError.InvalidFormat,
                     "CmdStan array index must be >= 1 in '" ^ colName ^ "'")
                 else ()) idxs;
               (base, idxs))
          | NONE => (colName, [])
        end
    end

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

  val emptyRealVec : RealVector.vector = RealVector.fromList []

  fun checkRealAlloc (lim : StatsLimits.t, label : string, nElemsInf : IntInf.int) : int =
    let
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val bytesInf = IntInf.* (nElemsInf, IntInf.fromInt 8)
    in
      if IntInf.> (nElemsInf, maxIntInf)
         orelse IntInf.> (nElemsInf, IntInf.fromInt RealArray.maxLen)
         orelse IntInf.> (bytesInf, #maxBytes lim) then
        StatsError.fail (StatsError.LimitExceeded,
          label ^ " allocation exceeds maxBytes or array bounds")
      else IntInf.toInt nElemsInf
    end

  fun extractChainDraws (lim : StatsLimits.t, chainCols : RealVector.vector array array, colIdx : int,
                         nChains : int, nDraws : int) : Tensor.f64 =
    let
      val total = checkRealAlloc (lim, "CmdStan chain draws",
                    IntInf.* (IntInf.fromInt nChains, IntInf.fromInt nDraws))
      val arr = RealArray.array (total, 0.0)
      fun fillChain c =
        if c >= nChains then ()
        else
          let
            val rv = Array.sub (Array.sub (chainCols, c), colIdx)
            val base = c * nDraws
            fun fillDraw d =
              if d >= nDraws then ()
              else (RealArray.update (arr, base + d, RealVector.sub (rv, d)); fillDraw (d + 1))
          in
            fillDraw 0;
            Array.update (Array.sub (chainCols, c), colIdx, emptyRealVec);
            fillChain (c + 1)
          end
      val () = fillChain 0
    in
      Tensor.fromRealVector ([nChains, nDraws], RealArray.vector arr)
    end

  fun groupAndBuild (lim : StatsLimits.t, headers : string vector, chainCols : RealVector.vector array array,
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
          SOME idx => extractChainDraws (lim, chainCols, idx, nChains, nDraws)
        | NONE => Tensor.zeros TensorDtype.f64 [nChains, nDraws]

      val stepSizesOpt =
        case stepIdx of
          NONE => NONE
        | SOME idx => SOME (extractChainDraws (lim, chainCols, idx, nChains, nDraws))

      fun realToNonNegInt64 (colName : string, v : real) : Int64.int =
        if not (Real.isFinite v) then
          StatsError.fail (StatsError.NonFiniteInput,
            "non-finite value in CmdStan column '" ^ colName ^ "'")
        else if v < 0.0 orelse Real.!= (Real.realTrunc v, v) then
          StatsError.fail (StatsError.InvalidFormat,
            "CmdStan column '" ^ colName ^ "' must contain non-negative integers")
        else if v >= 9223372036854775808.0 then
          StatsError.fail (StatsError.InvalidFormat,
            "CmdStan column '" ^ colName ^ "' integer value exceeds int range")
        else
          let
            val maxIntInf =
              case Int.maxInt of
                SOME m => IntInf.fromInt m
              | NONE => IntInf.fromLarge (Int64.toLarge (Option.valOf Int64.maxInt))
            val ii = Real.toLargeInt IEEEReal.TO_ZERO v
              handle Overflow =>
                StatsError.fail (StatsError.InvalidFormat,
                  "CmdStan column '" ^ colName ^ "' integer value overflows int")
          in
            if IntInf.> (ii, maxIntInf) then
              StatsError.fail (StatsError.InvalidFormat,
                "CmdStan column '" ^ colName ^ "' integer value exceeds Int.maxInt")
            else
              Int64.fromLarge ii
              handle Overflow =>
                StatsError.fail (StatsError.InvalidFormat,
                  "CmdStan column '" ^ colName ^ "' integer value overflows int64")
          end

      val nLeapfrogOpt =
        case nlIdx of
          NONE => NONE
        | SOME idx =>
            let
              val t = extractChainDraws (lim, chainCols, idx, nChains, nDraws)
              val rv = Tensor.toRealVector t
              val iv = Vector.tabulate (RealVector.length rv, fn i => realToNonNegInt64 ("n_leapfrog__", RealVector.sub (rv, i)))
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
                    val t = extractChainDraws (lim, chainCols, idx, nChains, nDraws)
                    val rv = Tensor.toRealVector t
                    val iv = Vector.tabulate (RealVector.length rv, fn i => realToNonNegInt64 ("treedepth__", RealVector.sub (rv, i)))
                  in
                    Tensor.fromVector TensorDtype.i64 ([nChains, nDraws], iv)
                  end
            val divMask =
              case divIdx of
                NONE => Tensor.full TensorDtype.bool ([nChains, nDraws], false)
              | SOME idx =>
                  let
                    val t = extractChainDraws (lim, chainCols, idx, nChains, nDraws)
                    val rv = Tensor.toRealVector t
                    val bv = Vector.tabulate (RealVector.length rv, fn i =>
                      let val v = RealVector.sub (rv, i)
                      in
                        if Real.== (v, 0.0) then false
                        else if Real.== (v, 1.0) then true
                        else StatsError.fail (StatsError.InvalidFormat,
                          "CmdStan column 'divergent__' must be 0 or 1")
                      end)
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

      (* Group remaining parameter columns preserving order of first appearance in O(P log P) *)
      fun countParams (j, acc) =
        if j >= nCols then acc
        else if isStanStatCol (Vector.sub (headers, j)) then countParams (j + 1, acc)
        else countParams (j + 1, acc + 1)
      val nP = countParams (0, 0)
      val scalarShape = [nChains, nDraws]
      val posterior =
        if nP = 0 then []
        else
          let
            val paramArr = Array.array (nP, ("", 0, [] : int list))
            fun fillParams (j, k) =
              if j >= nCols then ()
              else
                let val nm = Vector.sub (headers, j)
                in
                  if isStanStatCol nm then fillParams (j + 1, k)
                  else
                    (Array.update (paramArr, k,
                       let val (base, idxs) = splitParamCol nm
                       in (base, j, idxs) end);
                     fillParams (j + 1, k + 1))
                end
            val () = fillParams (0, 0)
            val () =
              ArraySort.sortInPlace
                (fn ((b1, j1, _), (b2, j2, _)) =>
                   case String.compare (b1, b2) of
                     EQUAL => Int.compare (j1, j2)
                   | ord => ord)
                paramArr
            fun gatherRuns (i, groupsAcc) =
              if i >= nP then groupsAcc
              else
                let
                  val (base, firstJ, _) = Array.sub (paramArr, i)
                  fun skipRun k =
                    if k >= nP then k
                    else if #1 (Array.sub (paramArr, k)) = base then skipRun (k + 1)
                    else k
                  val nextI = skipRun (i + 1)
                in
                  gatherRuns (nextI, (firstJ, base, i, nextI - i) :: groupsAcc)
                end
            val groupArr = Array.fromList (gatherRuns (0, []))
            val () =
              ArraySort.sortInPlace
                (fn ((j1, _, _, _), (j2, _, _, _)) => Int.compare (j1, j2))
                groupArr
            fun buildGroup (_, base : string, startIdx : int, count : int) : string * Tensor.f64 =
              let
                val (_, colIdx0, idxs0) = Array.sub (paramArr, startIdx)
              in
                if count = 1 andalso List.null idxs0 then
                  let
                    val rv =
                      if nChains = 1 then
                        let
                          val c0 = Array.sub (chainCols, 0)
                          val v = Array.sub (c0, colIdx0)
                        in
                          Array.update (c0, colIdx0, emptyRealVec);
                          v
                        end
                      else
                        Tensor.toRealVector (extractChainDraws (lim, chainCols, colIdx0, nChains, nDraws))
                  in
                    (base, Tensor.fromRealVector (scalarShape, rv))
                  end
                else
                  let
                    val rk = List.length idxs0
                    val () =
                      if rk = 0 then
                        StatsError.fail (StatsError.InvalidFormat,
                          "inconsistent array rank for CmdStan parameter '" ^ base ^ "'")
                      else ()
                    val dimsArr = Array.array (rk, 0)
                    fun scanDims (k : int) : unit =
                      if k >= startIdx + count then ()
                      else
                        let
                          val (_, _, idxs) = Array.sub (paramArr, k)
                          fun upd (axis, []) =
                                if axis <> rk then
                                  StatsError.fail (StatsError.InvalidFormat,
                                    "inconsistent array rank for CmdStan parameter '" ^ base ^ "'")
                                else ()
                            | upd (axis, ix :: rest) =
                                if axis >= rk then
                                  StatsError.fail (StatsError.InvalidFormat,
                                    "inconsistent array rank for CmdStan parameter '" ^ base ^ "'")
                                else
                                  (if ix > Array.sub (dimsArr, axis) then Array.update (dimsArr, axis, ix) else ();
                                   upd (axis + 1, rest))
                        in
                          upd (0, idxs);
                          scanDims (k + 1)
                        end
                    val () = scanDims startIdx
                    val dims = Array.foldr (op ::) [] dimsArr
                    val countInf = IntInf.fromInt count
                    val elemCountInf =
                      List.foldl (fn (d, acc) =>
                        let val prod = IntInf.* (acc, IntInf.fromInt d)
                        in
                          if IntInf.> (prod, countInf) then
                            StatsError.fail (StatsError.InvalidFormat,
                              "incomplete index grid for CmdStan parameter '" ^ base ^ "'")
                          else prod
                        end) (IntInf.fromInt 1) dims
                    val () =
                      if elemCountInf <> countInf then
                        StatsError.fail (StatsError.InvalidFormat,
                          "incomplete index grid for CmdStan parameter '" ^ base ^ "'")
                      else ()
                    val elemCount = count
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
                    fun fillMap k =
                      if k >= startIdx + count then ()
                      else
                        let
                          val (_, colIdx, idxs) = Array.sub (paramArr, k)
                          val f = flatIndex idxs
                        in
                          if f < 0 orelse f >= elemCount then
                            StatsError.fail (StatsError.InvalidFormat, "out-of-range index for parameter '" ^ base ^ "'")
                          else if Array.sub (mapArr, f) <> ~1 then
                            StatsError.fail (StatsError.InvalidFormat, "duplicate index for parameter '" ^ base ^ "'")
                          else Array.update (mapArr, f, colIdx);
                          fillMap (k + 1)
                        end
                    val () = fillMap startIdx
                    val () =
                      let
                        fun chk f =
                          if f >= elemCount then ()
                          else if Array.sub (mapArr, f) = ~1 then
                            StatsError.fail (StatsError.InvalidFormat, "missing element in CmdStan parameter '" ^ base ^ "'")
                          else chk (f + 1)
                      in chk 0 end
                    val totalElems =
                      checkRealAlloc (lim, "CmdStan parameter '" ^ base ^ "'",
                        IntInf.* (IntInf.* (IntInf.fromInt nChains, IntInf.fromInt nDraws), countInf))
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
                                val rv = Array.sub (Array.sub (chainCols, c), colIdx)
                                val cBase = c * nDraws * elemCount + f
                                fun copyDraw d =
                                  if d >= nDraws then ()
                                  else
                                    (RealArray.update (outArr, cBase + d * elemCount, RealVector.sub (rv, d));
                                     copyDraw (d + 1))
                              in
                                copyDraw 0;
                                Array.update (Array.sub (chainCols, c), colIdx, emptyRealVec);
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
              end
          in
            Array.foldr (fn (g, acc) => buildGroup g :: acc) [] groupArr
          end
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

  fun readSources (lim : StatsLimits.t) (srcs : ByteSource.source list) : stan_csv =
    let
      val () = StatsLimits.validate lim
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
            in
              readAll (rest, SOME (#headers res), SOME (#nDraws res),
                #comments res :: commentsAcc, (res, #cols res) :: colsAcc)
            end
      val (commentsList, chainResults) = readAll (srcs, NONE, NONE, [], [])
      val firstRes = #1 (List.hd chainResults)
      val chainCols = Array.fromList (List.map #2 chainResults)
    in
      groupAndBuild (lim, #headers firstRes, chainCols, nChains, #nDraws firstRes, commentsList)
    end

  fun readSource (lim : StatsLimits.t) (src : ByteSource.source) : stan_csv =
    readSources lim [src]

  fun readFiles (lim : StatsLimits.t) (paths : string list) : stan_csv =
    let
      fun openAll ([], openedRev) = List.rev openedRev
        | openAll (p :: ps, openedRev) =
            let
              val s =
                ByteSource.fromFile p
                handle ex => (List.app ByteSource.close openedRev; raise ex)
            in
              openAll (ps, s :: openedRev)
            end
      val srcs = openAll (paths, [])
      val res =
        readSources lim srcs
        handle ex => (List.app ByteSource.close srcs; raise ex)
      val () = List.app ByteSource.close srcs
    in
      res
    end

  fun readFile (lim : StatsLimits.t) (path : string) : stan_csv =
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

  fun validateParamName (nm : string, hasStats : bool) : unit =
    let
      val badChar =
        CharVector.exists (fn c =>
          c = #"," orelse c = #"\n" orelse c = #"\r" orelse c = #"#" orelse Char.isSpace c) nm
    in
      if nm = "" orelse badChar then
        StatsError.fail (StatsError.InvalidInput,
          "invalid CmdStan parameter name '" ^ nm ^ "'")
      else if hasStats andalso isStanStatCol nm then
        StatsError.fail (StatsError.InvalidInput,
          "posterior parameter name '" ^ nm ^ "' collides with Stan diagnostic column")
      else ()
    end

  fun writeCommentLine (sink : ByteSink.sink, comment : string) : unit =
    let
      val lines = String.fields (fn c => c = #"\n") comment
      fun stripCr s =
        let val n = String.size s
        in if n > 0 andalso String.sub (s, n - 1) = #"\r" then String.substring (s, 0, n - 1) else s end
    in
      List.app (fn ln => ByteSink.writeString (sink, "# " ^ stripCr ln ^ "\n")) lines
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

      val hasStats = Option.isSome (#sampleStats idata)
      val seenParams = ref StringSet.empty
      val postCols =
        List.map (fn (nm, t) =>
          let
            val () = validateParamName (nm, hasStats)
            val () =
              if StringSet.member (!seenParams, nm) then
                StatsError.fail (StatsError.InvalidInput, "duplicate posterior parameter '" ^ nm ^ "'")
              else seenParams := StringSet.add (!seenParams, nm)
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

      val () = List.app (fn c => writeCommentLine (sink, c)) comments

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
        else
          let
            val _ = List.foldl (fn (h, seen) =>
              if StringSet.member (seen, h) then
                StatsError.fail (StatsError.InvalidInput, "duplicate expanded CmdStan CSV column '" ^ h ^ "'")
              else StringSet.add (seen, h)) StringSet.empty allHeaders
          in
            ()
          end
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
      fun go ([], _, _) = ()
        | go (p :: ps, cs, c) =
            let
              val (cmts, nextCs) = case cs of x :: xs => (x, xs) | [] => ([], [])
            in
              FileIo.withAtomicFile p (fn sink =>
                writeChainInternal (cmts, c, #nLeapfrog csv, #stepSizes csv, sink, idata));
              go (ps, nextCs, c + 1)
            end
    in
      go (paths, #comments csv, 0)
    end
end
