(* Streaming 1-based FROSTT `.tns` sparse tensor reader and writer with
   pre-allocation resource limits (`maxFormatBytes`, `maxTensorRank`,
   `maxDim`, `maxNnz`) and finite-input validation.

   Implements: SPARSE_TNS *)
structure SparseTns :> SPARSE_TNS =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure S = SparseStorage
  structure ST = SparseTensor

  type header = {
    rank : int,
    shape : int list,
    nnz : int
  }

  val maxLineBytes : int = 1048576

  (* ---- Streaming Line Reader via PullBuf ---- *)

  fun sourceToPullBuf (lim : L.t) (src : ByteSource.source) : PullBuf.t =
    let
      val total = ByteSource.size src
      val () =
        if IntInf.> (total, #maxFormatBytes lim) then
          E.fail (E.LimitExceeded,
            ("TNS source size " ^ IntInf.toString total
             ^ " exceeds maxFormatBytes " ^ IntInf.toString (#maxFormatBytes lim)))
        else ()
      val pos = ref (IntInf.fromInt 0)
      val chunkSz = 16384
      fun nextChunk () =
        let
          val off = !pos
        in
          if IntInf.>= (off, total) then NONE
          else
            let
              val rem = IntInf.- (total, off)
              val take =
                if IntInf.< (rem, IntInf.fromInt chunkSz) then IntInf.toInt rem
                else chunkSz
              val v = ByteSource.readAt (src, off, take)
              val got = Word8Vector.length v
            in
              if got = 0 then NONE
              else
                (pos := IntInf.+ (off, IntInf.fromInt got);
                 SOME (Word8VectorSlice.full v))
            end
        end
    in
      PullBuf.fromChunks {nextChunk = nextChunk, maxBytes = SOME (#maxFormatBytes lim)}
    end

  fun streamLines (lim : L.t)
                  (src : ByteSource.source)
                  (onLine : Word8Vector.vector * int * int -> unit) : unit =
    let
      val pb = sourceToPullBuf lim src
      val lineLimit =
        if IntInf.< (#maxFormatBytes lim, IntInf.fromInt maxLineBytes) then
          IntInf.toInt (#maxFormatBytes lim)
        else maxLineBytes
      val carry : Word8Vector.vector list ref = ref []
      val carryLen : int ref = ref 0

      fun appendCarry (sl : Word8Vector.vector) : unit =
        let
          val slLen = Word8Vector.length sl
          val nextLen = !carryLen + slLen
        in
          if nextLen > lineLimit then
            E.fail (E.LimitExceeded,
              ("TNS line length exceeds bounded line buffer limit " ^ Int.toString lineLimit))
          else
            (carry := sl :: !carry;
             carryLen := nextLen)
        end

      fun flushCarry (buf : Word8Vector.vector, s : int, e : int) : unit =
        if !carryLen = 0 then
          onLine (buf, s, e)
        else
          let
            val tailLen = e - s
            val () =
              if !carryLen + tailLen > lineLimit then
                E.fail (E.LimitExceeded,
                  ("TNS line length exceeds bounded line buffer limit " ^ Int.toString lineLimit))
              else ()
            val tail =
              if tailLen = 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (buf, s, SOME tailLen))
            val full = Word8Vector.concat (List.rev (tail :: !carry))
          in
            carry := [];
            carryLen := 0;
            onLine (full, 0, Word8Vector.length full)
          end

      fun loop () : unit =
        let
          val chunk =
            PullBuf.takeUpTo (pb, 16384)
            handle PullBuf.StreamLimitExceeded {limit} =>
              E.fail (E.LimitExceeded,
                ("TNS stream exceeded maxFormatBytes " ^ IntInf.toString limit))
          val clen = Word8Vector.length chunk
        in
          if clen = 0 then
            if !carryLen > 0 then
              let
                val full = Word8Vector.concat (List.rev (!carry))
              in
                carry := [];
                carryLen := 0;
                onLine (full, 0, Word8Vector.length full)
              end
            else ()
          else
            let
              fun scan (lineStart : int, i : int) : int =
                if i >= clen then lineStart
                else if Word8Vector.sub (chunk, i) = 0wx0A then
                  (flushCarry (chunk, lineStart, i);
                   scan (i + 1, i + 1))
                else scan (lineStart, i + 1)
              val remStart = scan (0, 0)
              val () =
                if remStart < clen then
                  appendCarry (Word8VectorSlice.vector
                    (Word8VectorSlice.slice (chunk, remStart, NONE)))
                else ()
            in
              loop ()
            end
        end
    in
      loop ()
    end

  (* ---- Byte-Level Tokenization & Parsing ---- *)

  fun isSpaceByte (w : Word8.word) : bool =
    w = 0wx20 orelse w = 0wx09 orelse w = 0wx0D orelse w = 0wx0B orelse w = 0wx0C

  fun scanLineTokens (buf : Word8Vector.vector, s : int, e : int) : (int * int) list =
    let
      fun skipWs i =
        if i < e andalso isSpaceByte (Word8Vector.sub (buf, i)) then skipWs (i + 1)
        else i
      fun scanTokEnd i =
        if i < e then
          let val w = Word8Vector.sub (buf, i)
          in
            if isSpaceByte w orelse w = 0wx23 then i
            else scanTokEnd (i + 1)
          end
        else i
      fun loop (pos : int, acc : (int * int) list) =
        let
          val p0 = skipWs pos
        in
          if p0 >= e orelse Word8Vector.sub (buf, p0) = 0wx23 then
            List.rev acc
          else
            let
              val p1 = scanTokEnd p0
            in
              loop (p1, (p0, p1) :: acc)
            end
        end
    in
      loop (s, [])
    end

  fun sliceStr (buf : Word8Vector.vector, s : int, e : int) : string =
    Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (buf, s, SOME (e - s))))

  fun parsePositiveCoord (lim : L.t) (shapeBoundOpt : int option) (buf : Word8Vector.vector, s : int, e : int) : int =
    if s >= e then E.fail (E.InvalidFormat, "empty TNS coordinate token")
    else
      let
        val maxDimInf = IntInf.fromInt (#maxDim lim)
        val negSign = Word8Vector.sub (buf, s) = 0wx2D
        val start =
          if Word8Vector.sub (buf, s) = 0wx2B orelse negSign then s + 1
          else s
        val () =
          if start >= e then
            E.fail (E.InvalidFormat, ("invalid TNS coordinate: '" ^ sliceStr (buf, s, e) ^ "'"))
          else ()
        fun scan (i : int, acc : IntInf.int) : IntInf.int =
          if i >= e then acc
          else
            let
              val b = Word8.toInt (Word8Vector.sub (buf, i))
            in
              if b >= 48 andalso b <= 57 then
                let
                  val acc' = IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (b - 48))
                in
                  if not negSign andalso IntInf.> (acc', maxDimInf) then
                    E.fail (E.LimitExceeded,
                      ("TNS 1-based coordinate exceeds maxDim " ^ Int.toString (#maxDim lim)))
                  else scan (i + 1, acc')
                end
              else
                E.fail (E.InvalidFormat, ("invalid TNS coordinate: '" ^ sliceStr (buf, s, e) ^ "'"))
            end
        val raw = scan (start, IntInf.fromInt 0)
        val idx1 = if negSign then IntInf.~ raw else raw
      in
        if IntInf.<= (idx1, IntInf.fromInt 0) then
          E.fail (E.IndexOutOfBounds,
            ("TNS 1-based coordinate must be >= 1, got " ^ IntInf.toString idx1))
        else if IntInf.> (idx1, maxDimInf) orelse IntInf.> (idx1, S.maxIntInf) then
          E.fail (E.LimitExceeded,
            ("TNS coordinate " ^ IntInf.toString idx1 ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
        else
          let
            val idxInt = IntInf.toInt idx1
          in
            case shapeBoundOpt of
              SOME bound =>
                if idxInt > bound then
                  E.fail (E.IndexOutOfBounds,
                    ("TNS 1-based coordinate " ^ Int.toString idxInt
                     ^ " exceeds shape bound " ^ Int.toString bound))
                else idxInt
            | NONE => idxInt
          end
      end

  fun isNonFiniteToken (raw : string) : bool =
    let
      val lower = String.map Char.toLower raw
    in
      lower = "nan" orelse lower = "+nan" orelse lower = "-nan"
      orelse lower = "inf" orelse lower = "+inf" orelse lower = "-inf"
      orelse lower = "infinity" orelse lower = "+infinity" orelse lower = "-infinity"
    end

  fun parseRealStr (tok : string) : real =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, "empty TNS value token") else ()
      val sNorm =
        if String.sub (tok, 0) = #"+" then String.extract (tok, 1, NONE)
        else tok
    in
      if isNonFiniteToken tok then
        E.fail (E.NonFiniteInput, ("non-finite value in TNS input: '" ^ tok ^ "'"))
      else
        case Real.fromString sNorm of
          SOME r =>
            if Real.isFinite r then r
            else E.fail (E.NonFiniteInput, ("non-finite value in TNS input: '" ^ tok ^ "'"))
        | NONE =>
            E.fail (E.InvalidFormat, ("invalid real token in TNS input: '" ^ tok ^ "'"))
    end

  fun parseIntInfStr (tok : string) : IntInf.int =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, "empty TNS integer token") else ()
      val s0 =
        if String.sub (tok, 0) = #"+" then String.extract (tok, 1, NONE)
        else tok
      val sNorm = String.map (fn #"-" => #"~" | c => c) s0
    in
      case IntInf.scan StringCvt.DEC Substring.getc (Substring.full sNorm) of
        SOME (v, rem) =>
          if Substring.isEmpty rem then v
          else E.fail (E.InvalidFormat, ("invalid integer token in TNS input: '" ^ tok ^ "'"))
      | NONE => E.fail (E.InvalidFormat, ("invalid integer token in TNS input: '" ^ tok ^ "'"))
    end

  fun parseComplexStr (tok : string) : D.complex128 =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, "empty TNS complex token") else ()
    in
      if String.sub (tok, 0) = #"(" andalso String.sub (tok, n - 1) = #")" then
        let
          val inner = String.substring (tok, 1, n - 2)
        in
          case String.fields (fn c => c = #",") inner of
            [reStr, imStr] => {re = parseRealStr reStr, im = parseRealStr imStr}
          | _ => E.fail (E.InvalidFormat, ("invalid complex token in TNS input: '" ^ tok ^ "'"))
        end
      else
        let
          val lastC = Char.toLower (String.sub (tok, n - 1))
        in
          if lastC = #"i" orelse lastC = #"j" then
            let
              val body = String.substring (tok, 0, n - 1)
              val m = String.size body
              fun findSplit i =
                if i <= 0 then NONE
                else
                  let
                    val c = String.sub (body, i)
                    val prev = String.sub (body, i - 1)
                  in
                    if (c = #"+" orelse c = #"-")
                       andalso prev <> #"e" andalso prev <> #"E" then
                      SOME i
                    else findSplit (i - 1)
                  end
            in
              case findSplit (m - 1) of
                NONE =>
                  let
                    val im =
                      if body = "" orelse body = "+" then 1.0
                      else if body = "-" then ~1.0
                      else parseRealStr body
                  in
                    {re = 0.0, im = im}
                  end
              | SOME splitPos =>
                  let
                    val rePart = String.substring (body, 0, splitPos)
                    val imPart = String.extract (body, splitPos, NONE)
                    val im =
                      if imPart = "+" then 1.0
                      else if imPart = "-" then ~1.0
                      else parseRealStr imPart
                  in
                    {re = parseRealStr rePart, im = im}
                  end
            end
          else
            {re = parseRealStr tok, im = 0.0}
        end
    end

  fun parseRationalStr (tok : string) : Rational.t =
    case String.fields (fn c => c = #"/") tok of
      [numStr] => Rational.fromIntInf (parseIntInfStr numStr)
    | [numStr, denStr] =>
        let
          val p = parseIntInfStr numStr
          val q = parseIntInfStr denStr
        in
          if q = IntInf.fromInt 0 then
            E.fail (E.InvalidFormat, ("zero denominator in rational token: '" ^ tok ^ "'"))
          else Rational.make (p, q)
        end
    | _ => E.fail (E.InvalidFormat, ("invalid rational token in TNS input: '" ^ tok ^ "'"))

  fun parseBoolStr (tok : string) : bool =
    let
      val lower = String.map Char.toLower tok
    in
      if lower = "1" orelse lower = "true" orelse lower = "t" then true
      else if lower = "0" orelse lower = "false" orelse lower = "f" then false
      else E.fail (E.InvalidFormat, ("invalid boolean token in TNS input: '" ^ tok ^ "'"))
    end

  fun makeScalarParser (dt : 'a D.dtype) : string -> 'a =
    case D.id dt of
      D.F64 =>
        (fn tok =>
          let val r = parseRealStr tok
          in S.wrapF64Val dt r end)
    | D.F32 =>
        (fn tok =>
          let
            val r = parseRealStr tok
            val r32 = Real32.fromLarge IEEEReal.TO_NEAREST r
          in
            if not (Real.isFinite (Real32.toLarge r32)) then
              E.fail (E.NonFiniteInput, ("value overflows float32 to Inf in TNS input: '" ^ tok ^ "'"))
            else
              T.item (DT.unpackExn dt (DT.F32 (T.scalar D.f32 r32)))
          end)
    | D.F16 =>
        (fn tok =>
          let
            val r = parseRealStr tok
            val h = D.Float16.fromReal r
          in
            if not (D.Float16.isFinite h) then
              E.fail (E.NonFiniteInput, ("value overflows float16 to Inf in TNS input: '" ^ tok ^ "'"))
            else
              T.item (DT.unpackExn dt (DT.F16 (T.scalar D.f16 h)))
          end)
    | D.BF16 =>
        (fn tok =>
          let
            val r = parseRealStr tok
            val b = D.BFloat16.fromReal r
          in
            if not (D.BFloat16.isFinite b) then
              E.fail (E.NonFiniteInput, ("value overflows bfloat16 to Inf in TNS input: '" ^ tok ^ "'"))
            else
              T.item (DT.unpackExn dt (DT.BF16 (T.scalar D.bf16 b)))
          end)
    | D.C128 =>
        (fn tok => S.wrapC128Val dt (parseComplexStr tok))
    | D.C64 =>
        (fn tok =>
          let
            val {re, im} = parseComplexStr tok
            val re32 = Real32.fromLarge IEEEReal.TO_NEAREST re
            val im32 = Real32.fromLarge IEEEReal.TO_NEAREST im
          in
            if not (Real.isFinite (Real32.toLarge re32))
               orelse not (Real.isFinite (Real32.toLarge im32)) then
              E.fail (E.NonFiniteInput, ("complex value overflows complex64 in TNS input: '" ^ tok ^ "'"))
            else
              T.item (DT.unpackExn dt (DT.C64 (T.scalar D.c64 {re = re32, im = im32})))
          end)
    | D.IntInf =>
        (fn tok =>
          let val z = parseIntInfStr tok
          in T.item (DT.unpackExn dt (DT.IntInf (T.scalar D.intInf z))) end)
    | D.Rational =>
        (fn tok =>
          let val q = parseRationalStr tok
          in T.item (DT.unpackExn dt (DT.Rational (T.scalar D.rational q))) end)
    | D.Bool =>
        (fn tok =>
          let val b = parseBoolStr tok
          in T.item (DT.unpackExn dt (DT.Bool (T.scalar D.bool b))) end)
    | id =>
        if D.isInt id then
          (fn tok =>
            let
              val z = parseIntInfStr tok
              val tInf = T.scalar D.intInf z
              val casted =
                T.cast dt tInf
                handle Overflow =>
                  E.fail (E.InvalidFormat, ("integer out of range for " ^ D.name dt ^ ": '" ^ tok ^ "'"))
            in
              T.item casted
            end)
        else
          E.fail (E.InvalidDtype, ("SparseTns does not support parsing dtype " ^ D.name dt))

  (* ---- Public `inspectSource` ---- *)

  fun inspectSource (lim : L.t) (src : ByteSource.source) : header =
    let
      val rankRef = ref (~1 : int)
      val maxDimsRef = ref (Array.array (0, 0))
      val nnzRef = ref 0

      fun onLine (buf : Word8Vector.vector, s : int, e : int) : unit =
        case scanLineTokens (buf, s, e) of
          [] => ()
        | toks =>
            let
              val nToks = List.length toks
              val () =
                if nToks < 2 then
                  E.fail (E.InvalidFormat,
                    "TNS data line must contain at least 1 coordinate and 1 value")
                else ()
              val lineRank = nToks - 1
              val () =
                if lineRank > #maxTensorRank lim then
                  E.fail (E.LimitExceeded,
                    ("TNS rank " ^ Int.toString lineRank ^ " exceeds maxTensorRank "
                     ^ Int.toString (#maxTensorRank lim)))
                else ()
              val () =
                if !rankRef < 0 then
                  (rankRef := lineRank;
                   maxDimsRef := Array.array (lineRank, 0))
                else if !rankRef <> lineRank then
                  E.fail (E.InvalidFormat,
                    ("TNS inconsistent rank on line: expected " ^ Int.toString (!rankRef)
                     ^ ", got " ^ Int.toString lineRank))
                else ()
              val nextNnz = !nnzRef + 1
              val () =
                if nextNnz > #maxNnz lim then
                  E.fail (E.LimitExceeded,
                    ("TNS entry count exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
                else ()
              val maxArr = !maxDimsRef
              fun parseCoords (_, []) = ()
                | parseCoords (ax, [_]) = ()
                | parseCoords (ax, (ts, te) :: rest) =
                    let
                      val idx1 = parsePositiveCoord lim NONE (buf, ts, te)
                    in
                      if idx1 > Array.sub (maxArr, ax) then
                        Array.update (maxArr, ax, idx1)
                      else ();
                      parseCoords (ax + 1, rest)
                    end
            in
              parseCoords (0, toks);
              nnzRef := nextNnz
            end

      val () = streamLines lim src onLine
      val r = if !rankRef < 0 then 0 else !rankRef
      val sh =
        if r = 0 then []
        else List.tabulate (r, fn ax => Array.sub (!maxDimsRef, ax))
    in
      {rank = r, shape = sh, nnz = !nnzRef}
    end

  (* ---- Public `readSource` & `readFile` ---- *)

  fun growIntArray (arr : int array, curLen : int, maxCap : int) : int array =
    let
      val nextCap = Int.min (maxCap, Int.max (64, Array.length arr * 2))
      val () =
        if nextCap <= curLen then
          E.fail (E.LimitExceeded, ("TNS entry count exceeds maxNnz " ^ Int.toString maxCap))
        else ()
      val next = Array.array (nextCap, 0)
      fun cp i = if i >= curLen then () else (Array.update (next, i, Array.sub (arr, i)); cp (i + 1))
      val () = cp 0
    in
      next
    end

  fun growRealArray (arr : RealArray.array, curLen : int, maxCap : int) : RealArray.array =
    let
      val nextCap = Int.min (maxCap, Int.max (64, RealArray.length arr * 2))
      val next = RealArray.array (nextCap, 0.0)
      fun cp i = if i >= curLen then () else (RealArray.update (next, i, RealArray.sub (arr, i)); cp (i + 1))
      val () = cp 0
    in
      next
    end

  fun growGenArray (arr : 'a array, curLen : int, maxCap : int, zero : 'a) : 'a array =
    let
      val nextCap = Int.min (maxCap, Int.max (64, Array.length arr * 2))
      val next = Array.array (nextCap, zero)
      fun cp i = if i >= curLen then () else (Array.update (next, i, Array.sub (arr, i)); cp (i + 1))
      val () = cp 0
    in
      next
    end

  fun readSource (lim : L.t)
                 (dt : 'a D.dtype)
                 {shape = shapeOpt : int list option}
                 (src : ByteSource.source) : 'a ST.t =
    let
      val () =
        case shapeOpt of
          NONE => ()
        | SOME sh =>
            let
              val r = List.length sh
              val () =
                if r > #maxTensorRank lim then
                  E.fail (E.LimitExceeded,
                    ("TNS shape rank " ^ Int.toString r ^ " exceeds maxTensorRank "
                     ^ Int.toString (#maxTensorRank lim)))
                else ()
              fun chk (ax, []) = ()
                | chk (ax, d :: rest) =
                    (if d < 0 then
                       E.fail (E.DimensionMismatch, ("TNS negative shape extent at axis " ^ Int.toString ax))
                     else if d > #maxDim lim then
                       E.fail (E.LimitExceeded,
                         ("TNS shape extent " ^ Int.toString d ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
                     else ();
                     chk (ax + 1, rest))
            in
              chk (0, sh)
            end
      val parseScalar = makeScalarParser dt
      val maxNnzLim = #maxNnz lim
      val expectedRankOpt = Option.map List.length shapeOpt
      val shapeBoundVecOpt = Option.map Vector.fromList shapeOpt

      val rankRef = ref (~1 : int)
      val nnzRef = ref 0
      val capRef = ref 0
      val coordArrsRef : int array vector ref = ref (Vector.fromList [])
      val maxDimsRef : int array ref = ref (Array.array (0, 0))
      val isF64 = D.id dt = D.F64
      val f64ArrRef = ref (RealArray.array (0, 0.0))
      val genArrRef = ref (Array.array (0, D.zeroOf dt))

      fun initBuffers (r : int) : unit =
        let
          val initCap = Int.min (maxNnzLim, 256)
        in
          rankRef := r;
          capRef := initCap;
          coordArrsRef := Vector.tabulate (r, fn _ => Array.array (initCap, 0));
          maxDimsRef := Array.array (r, 0);
          if isF64 then f64ArrRef := RealArray.array (initCap, 0.0)
          else genArrRef := Array.array (initCap, D.zeroOf dt)
        end

      fun ensureCap (needed : int) : unit =
        if needed <= !capRef then ()
        else
          let
            val cur = !nnzRef
            val r = !rankRef
            val newCoordArrs = Vector.tabulate (r, fn ax =>
              growIntArray (Vector.sub (!coordArrsRef, ax), cur, maxNnzLim))
            val newCap =
              if r > 0 then Array.length (Vector.sub (newCoordArrs, 0))
              else Int.min (maxNnzLim, Int.max (64, !capRef * 2))
          in
            coordArrsRef := newCoordArrs;
            capRef := newCap;
            if isF64 then
              f64ArrRef := growRealArray (!f64ArrRef, cur, maxNnzLim)
            else
              genArrRef := growGenArray (!genArrRef, cur, maxNnzLim, D.zeroOf dt)
          end

      fun onLine (buf : Word8Vector.vector, s : int, e : int) : unit =
        case scanLineTokens (buf, s, e) of
          [] => ()
        | toks =>
            let
              val nToks = List.length toks
              val () =
                if nToks < 2 then
                  E.fail (E.InvalidFormat,
                    "TNS data line must contain at least 1 coordinate and 1 value")
                else ()
              val lineRank = nToks - 1
              val () =
                if lineRank > #maxTensorRank lim then
                  E.fail (E.LimitExceeded,
                    ("TNS rank " ^ Int.toString lineRank ^ " exceeds maxTensorRank "
                     ^ Int.toString (#maxTensorRank lim)))
                else ()
              val () =
                if !rankRef < 0 then
                  (case expectedRankOpt of
                     SOME er =>
                       if lineRank <> er then
                         E.fail (E.DimensionMismatch,
                           ("TNS file rank " ^ Int.toString lineRank
                            ^ " does not match expected shape rank " ^ Int.toString er))
                       else ()
                   | NONE => ();
                   initBuffers lineRank)
                else if !rankRef <> lineRank then
                  E.fail (E.InvalidFormat,
                    ("TNS inconsistent rank on line: expected " ^ Int.toString (!rankRef)
                     ^ ", got " ^ Int.toString lineRank))
                else ()
              val k = !nnzRef
              val () =
                if k + 1 > maxNnzLim then
                  E.fail (E.LimitExceeded,
                    ("TNS entry count exceeds maxNnz " ^ Int.toString maxNnzLim))
                else ()
              val () = ensureCap (k + 1)
              val coordArrs = !coordArrsRef
              val maxDims = !maxDimsRef
              fun parseRest (_, []) = ()
                | parseRest (_, [(vs, ve)]) =
                    let
                      val tok = sliceStr (buf, vs, ve)
                    in
                      if isF64 then
                        RealArray.update (!f64ArrRef, k, parseRealStr tok)
                      else
                        Array.update (!genArrRef, k, parseScalar tok)
                    end
                | parseRest (ax, (ts, te) :: rest) =
                    let
                      val boundOpt =
                        case shapeBoundVecOpt of
                          NONE => NONE
                        | SOME bv => SOME (Vector.sub (bv, ax))
                      val idx1 = parsePositiveCoord lim boundOpt (buf, ts, te)
                    in
                      Array.update (Vector.sub (coordArrs, ax), k, idx1 - 1);
                      if idx1 > Array.sub (maxDims, ax) then
                        Array.update (maxDims, ax, idx1)
                      else ();
                      parseRest (ax + 1, rest)
                    end
            in
              parseRest (0, toks);
              nnzRef := k + 1
            end

      val () = streamLines lim src onLine
      val n = !nnzRef
    in
      if n = 0 then
        (case shapeOpt of
           SOME sh => ST.empty dt sh
         | NONE => ST.empty dt [])
      else
        let
          val r = !rankRef
          val finalShape =
            case shapeOpt of
              SOME sh => sh
            | NONE => List.tabulate (r, fn ax => Array.sub (!maxDimsRef, ax))
          val coordArrs = !coordArrsRef
          val coordVecs = List.tabulate (r, fn ax =>
            let val a = Vector.sub (coordArrs, ax)
            in Vector.tabulate (n, fn i => Array.sub (a, i)) end)
          val vals =
            if isF64 then
              let
                val fa = !f64ArrRef
                val rv = RealVector.tabulate (n, fn i => RealArray.sub (fa, i))
                val t = DT.unpackExn dt (DT.F64 (T.fromRealVector ([n], rv)))
              in
                T.toVector t
              end
            else
              let
                val ga = !genArrRef
              in
                Vector.tabulate (n, fn i => Array.sub (ga, i))
              end
          val raw = ST.fromCoordsWithLimits lim dt {
            shape = finalShape,
            coords = coordVecs,
            values = vals
          }
        in
          ST.canonicalize raw
        end
    end

  fun readFile (lim : L.t)
               (dt : 'a D.dtype)
               (opts : {shape : int list option})
               (path : string) : 'a ST.t =
    let
      val src = ByteSource.fromFile path
    in
      (readSource lim dt opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  (* ---- Public `writeSink` & `writeFile` ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      E.fail (E.NonFiniteInput, "cannot write non-finite real value in TNS output")
    else if Real.== (x, 0.0) then "0"
    else
      String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 17)) x)

  fun fmtComplex ({re, im} : D.complex128) : string =
    if not (Real.isFinite re) orelse not (Real.isFinite im) then
      E.fail (E.NonFiniteInput, "cannot write non-finite complex value in TNS output")
    else if Real.== (im, 0.0) then fmtReal re
    else if im < 0.0 then fmtReal re ^ "-" ^ fmtReal (~im) ^ "j"
    else fmtReal re ^ "+" ^ fmtReal im ^ "j"

  fun makeScalarFormatter (dt : 'a D.dtype) : 'a -> string =
    case D.id dt of
      D.F64 =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.F64 tf => fmtReal (T.item tf)
          | _ => E.fail (E.InvalidDtype, "internal F64 mismatch"))
    | D.F32 =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.F32 tf => fmtReal (Real32.toLarge (T.item tf))
          | _ => E.fail (E.InvalidDtype, "internal F32 mismatch"))
    | D.F16 =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.F16 tf => fmtReal (D.Float16.toReal (T.item tf))
          | _ => E.fail (E.InvalidDtype, "internal F16 mismatch"))
    | D.BF16 =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.BF16 tf => fmtReal (D.BFloat16.toReal (T.item tf))
          | _ => E.fail (E.InvalidDtype, "internal BF16 mismatch"))
    | D.C128 =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.C128 tc => fmtComplex (T.item tc)
          | _ => E.fail (E.InvalidDtype, "internal C128 mismatch"))
    | D.C64 =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.C64 tc =>
              let val {re, im} = T.item tc
              in fmtComplex {re = Real32.toLarge re, im = Real32.toLarge im} end
          | _ => E.fail (E.InvalidDtype, "internal C64 mismatch"))
    | D.Bool =>
        (fn v =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [v])) of
            DT.Bool tb => if T.item tb then "1" else "0"
          | _ => "0")
    | _ =>
        (fn v => String.map (fn #"~" => #"-" | c => c) (D.formatElem dt v))

  fun writeSink (sink : ByteSink.sink, t : 'a ST.t) : unit =
    let
      val r = ST.rank t
      val n = ST.nnz t
    in
      if r = 0 then
        if n = 0 then ()
        else E.fail (E.InvalidFormat, "FROSTT .tns format requires rank >= 1 for non-empty tensors")
      else if n = 0 then ()
      else
        let
          val dt = ST.dtype t
          val fmtVal = makeScalarFormatter dt
          val coordArr = Vector.fromList (ST.coords t)
          val vals = ST.values t
          fun loop i =
            if i >= n then ()
            else
              let
                fun buildCoords (ax, acc) =
                  if ax >= r then acc
                  else
                    let
                      val cStr = Int.toString (Vector.sub (Vector.sub (coordArr, ax), i) + 1)
                    in
                      buildCoords (ax + 1, cStr :: acc)
                    end
                val parts = List.rev (fmtVal (Vector.sub (vals, i)) :: buildCoords (0, []))
                val line = String.concatWith " " parts ^ "\n"
              in
                ByteSink.writeString (sink, line);
                loop (i + 1)
              end
        in
          loop 0
        end
    end

  fun writeFile (path : string, t : 'a ST.t) : unit =
    FileIo.withAtomicFile path (fn sink => writeSink (sink, t))
end
