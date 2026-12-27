(* Streaming NIST Matrix Market (`.mtx`) reader and writer with O(1) header
   inspection, pre-allocation resource limits (`maxFormatBytes`, `maxDim`,
   `maxNnz`, `maxDenseBytes`), symmetry validation, and explicit zero
   preservation.

   Implements: SPARSE_MTX *)
structure SparseMtx :> SPARSE_MTX =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun validateNnzInf (lim : L.t) (n : IntInf.int) : int =
    if IntInf.< (n, IntInf.fromInt 0) then
      E.fail (E.InvalidFormat, ("negative nnz: " ^ IntInf.toString n))
    else if IntInf.> (n, IntInf.fromInt (#maxNnz lim)) orelse IntInf.> (n, maxIntInf) then
      E.fail (E.LimitExceeded,
        ("nnz " ^ IntInf.toString n ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
    else
      IntInf.toInt n

  fun checkFiniteRealVec (rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
        else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in matrix")
    in
      loop 0
    end

  datatype mtx_format = Coordinate | Array
  datatype mtx_field = RealField | ComplexField | IntegerField | PatternField
  datatype mtx_symmetry = General | Symmetric | SkewSymmetric | Hermitian

  type header = {
    format : mtx_format,
    field : mtx_field,
    symmetry : mtx_symmetry,
    rows : int,
    cols : int,
    nnz : int,
    comments : string list
  }

  val maxLineBytes : int = 1048576
  val maxStoredComments : int = 4096

  exception StopStream

  (* ---- Streaming Line Reader via PullBuf ---- *)

  fun sourceToPullBuf (lim : L.t) (src : ByteSource.source) : PullBuf.t =
    let
      val total = ByteSource.size src
      val () =
        if IntInf.> (total, #maxFormatBytes lim) then
          E.fail (E.LimitExceeded,
            ("MTX source size " ^ IntInf.toString total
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
                  (onLine : Word8Vector.vector * int * int -> bool) : unit =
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
              ("MTX line length exceeds bounded line buffer limit " ^ Int.toString lineLimit))
          else
            (carry := sl :: !carry;
             carryLen := nextLen)
        end

      fun flushCarry (buf : Word8Vector.vector, s : int, e : int) : unit =
        if !carryLen = 0 then
          if onLine (buf, s, e) then () else raise StopStream
        else
          let
            val tailLen = e - s
            val () =
              if !carryLen + tailLen > lineLimit then
                E.fail (E.LimitExceeded,
                  ("MTX line length exceeds bounded line buffer limit " ^ Int.toString lineLimit))
              else ()
            val tail =
              if tailLen = 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (buf, s, SOME tailLen))
            val full = Word8Vector.concat (List.rev (tail :: !carry))
          in
            carry := [];
            carryLen := 0;
            if onLine (full, 0, Word8Vector.length full) then () else raise StopStream
          end

      fun loop () : unit =
        let
          val chunk =
            PullBuf.takeUpTo (pb, 16384)
            handle PullBuf.StreamLimitExceeded {limit} =>
              E.fail (E.LimitExceeded,
                ("MTX stream exceeded maxFormatBytes " ^ IntInf.toString limit))
          val clen = Word8Vector.length chunk
        in
          if clen = 0 then
            if !carryLen > 0 then
              let
                val full = Word8Vector.concat (List.rev (!carry))
              in
                carry := [];
                carryLen := 0;
                ignore (onLine (full, 0, Word8Vector.length full))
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
      loop () handle StopStream => ()
    end

  (* ---- Byte-Level Tokenization & Scalar Parsing ---- *)

  fun isSpaceByte (w : Word8.word) : bool =
    w = 0wx20 orelse w = 0wx09 orelse w = 0wx0D orelse w = 0wx0B orelse w = 0wx0C

  fun sliceStr (buf : Word8Vector.vector, s : int, e : int) : string =
    Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (buf, s, SOME (e - s))))

  fun scanTokens (buf : Word8Vector.vector, s : int, e : int) : (int * int) list =
    let
      fun skipWs i =
        if i < e andalso isSpaceByte (Word8Vector.sub (buf, i)) then skipWs (i + 1)
        else i
      fun scanEnd i =
        if i < e andalso not (isSpaceByte (Word8Vector.sub (buf, i))) then scanEnd (i + 1)
        else i
      fun loop (pos, acc) =
        let val p0 = skipWs pos
        in
          if p0 >= e then List.rev acc
          else
            let val p1 = scanEnd p0
            in loop (p1, (p0, p1) :: acc) end
        end
    in
      loop (s, [])
    end

  fun isBlankLine (buf : Word8Vector.vector, s : int, e : int) : bool =
    let
      fun go i =
        if i >= e then true
        else if isSpaceByte (Word8Vector.sub (buf, i)) then go (i + 1)
        else false
    in
      go s
    end

  fun parseNonNegIntInf (label : string) (tok : string) : IntInf.int =
    let
      val n = String.size tok
      val () =
        if n = 0 then E.fail (E.InvalidFormat, ("empty MTX " ^ label ^ " token"))
        else ()
      val start = if String.sub (tok, 0) = #"+" then 1 else 0
      val () =
        if start >= n then E.fail (E.InvalidFormat, ("invalid MTX " ^ label ^ ": '" ^ tok ^ "'"))
        else ()
      fun chk i =
        if i >= n then ()
        else if Char.isDigit (String.sub (tok, i)) then chk (i + 1)
        else E.fail (E.InvalidFormat, ("invalid MTX " ^ label ^ ": '" ^ tok ^ "'"))
      val () = chk start
    in
      case IntInf.fromString (String.extract (tok, start, NONE)) of
        SOME v => v
      | NONE => E.fail (E.InvalidFormat, ("invalid MTX " ^ label ^ ": '" ^ tok ^ "'"))
    end

  fun parseDimInt (lim : L.t) (label : string) (tok : string) : int =
    let
      val v = parseNonNegIntInf label tok
    in
      if IntInf.> (v, IntInf.fromInt (#maxDim lim)) orelse IntInf.> (v, maxIntInf) then
        E.fail (E.LimitExceeded,
          ("MTX " ^ label ^ " " ^ IntInf.toString v ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
      else
        IntInf.toInt v
    end

  fun parseNnzInt (lim : L.t) (tok : string) : int =
    let
      val v = parseNonNegIntInf "nnz" tok
    in
      validateNnzInf lim v
    end

  fun parseCoord1Based (bound : int) (label : string) (buf : Word8Vector.vector, s : int, e : int) : int =
    if s >= e then E.fail (E.InvalidFormat, ("empty MTX " ^ label ^ " index"))
    else
      let
        val negSign = Word8Vector.sub (buf, s) = 0wx2D
        val start =
          if Word8Vector.sub (buf, s) = 0wx2B orelse negSign then s + 1
          else s
        val () =
          if start >= e then
            E.fail (E.InvalidFormat, ("invalid MTX " ^ label ^ " index: '" ^ sliceStr (buf, s, e) ^ "'"))
          else ()
        val maxBInf = IntInf.fromInt bound
        fun scan (i, acc) =
          if i >= e then acc
          else
            let val b = Word8.toInt (Word8Vector.sub (buf, i))
            in
              if b >= 48 andalso b <= 57 then
                let val acc' = IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (b - 48))
                in
                  if not negSign andalso IntInf.> (acc', maxBInf) then
                    E.fail (E.IndexOutOfBounds,
                      ("MTX " ^ label ^ " index exceeds dimension " ^ Int.toString bound))
                  else scan (i + 1, acc')
                end
              else
                E.fail (E.InvalidFormat, ("invalid MTX " ^ label ^ " index: '" ^ sliceStr (buf, s, e) ^ "'"))
            end
        val raw = scan (start, IntInf.fromInt 0)
        val idx = if negSign then IntInf.~ raw else raw
      in
        if IntInf.<= (idx, IntInf.fromInt 0) orelse IntInf.> (idx, maxBInf) then
          E.fail (E.IndexOutOfBounds,
            ("MTX 1-based " ^ label ^ " index " ^ IntInf.toString idx
             ^ " out of range [1, " ^ Int.toString bound ^ "]"))
        else
          IntInf.toInt idx - 1
      end

  fun isNonFiniteToken (raw : string) : bool =
    let val lower = String.map Char.toLower raw
    in
      lower = "nan" orelse lower = "+nan" orelse lower = "-nan"
      orelse lower = "inf" orelse lower = "+inf" orelse lower = "-inf"
      orelse lower = "infinity" orelse lower = "+infinity" orelse lower = "-infinity"
    end

  fun parseRealStr (tok : string) : real =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, "empty MTX real token") else ()
      val sNorm =
        if String.sub (tok, 0) = #"+" then String.extract (tok, 1, NONE)
        else tok
    in
      if isNonFiniteToken tok then
        E.fail (E.NonFiniteInput, ("non-finite value in MTX input: '" ^ tok ^ "'"))
      else
        case Real.fromString sNorm of
          SOME r =>
            if Real.isFinite r then r
            else E.fail (E.NonFiniteInput, ("non-finite value in MTX input: '" ^ tok ^ "'"))
        | NONE =>
            E.fail (E.InvalidFormat, ("invalid real token in MTX input: '" ^ tok ^ "'"))
    end

  fun parseInt64Str (tok : string) : Int64.int =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, "empty MTX integer token") else ()
      val s0 =
        if String.sub (tok, 0) = #"+" then String.extract (tok, 1, NONE)
        else tok
      val sNorm = String.map (fn #"-" => #"~" | c => c) s0
    in
      case IntInf.scan StringCvt.DEC Substring.getc (Substring.full sNorm) of
        SOME (v, rem) =>
          if Substring.isEmpty rem then
            (Int64.fromLarge v
             handle Overflow =>
               E.fail (E.InvalidFormat, ("MTX integer overflows 64-bit signed range: '" ^ tok ^ "'")))
          else E.fail (E.InvalidFormat, ("invalid integer token in MTX input: '" ^ tok ^ "'"))
      | NONE => E.fail (E.InvalidFormat, ("invalid integer token in MTX input: '" ^ tok ^ "'"))
    end

  (* ---- Banner & Header Parsing ---- *)

  fun parseBanner (line : string) : mtx_format * mtx_field * mtx_symmetry =
    let
      val trimmed =
        if String.size line > 0 andalso String.sub (line, String.size line - 1) = #"\r" then
          String.substring (line, 0, String.size line - 1)
        else line
      val toks = String.tokens Char.isSpace trimmed
    in
      case toks of
        [magic, obj, fmtStr, fldStr, symStr] =>
          let
            val mLo = String.map Char.toLower magic
            val oLo = String.map Char.toLower obj
            val fLo = String.map Char.toLower fmtStr
            val vLo = String.map Char.toLower fldStr
            val sLo = String.map Char.toLower symStr
            val () =
              if mLo <> "%%matrixmarket" orelse oLo <> "matrix" then
                E.fail (E.InvalidFormat, ("invalid Matrix Market banner: '" ^ trimmed ^ "'"))
              else ()
            val fmt =
              case fLo of
                "coordinate" => Coordinate
              | "array" => Array
              | _ => E.fail (E.InvalidFormat, ("unknown Matrix Market format: '" ^ fmtStr ^ "'"))
            val fld =
              case vLo of
                "real" => RealField
              | "complex" => ComplexField
              | "integer" => IntegerField
              | "pattern" => PatternField
              | _ => E.fail (E.InvalidFormat, ("unknown Matrix Market field: '" ^ fldStr ^ "'"))
            val sym =
              case sLo of
                "general" => General
              | "symmetric" => Symmetric
              | "skew-symmetric" => SkewSymmetric
              | "hermitian" => Hermitian
              | _ => E.fail (E.InvalidFormat, ("unknown Matrix Market symmetry: '" ^ symStr ^ "'"))
            val () =
              case (fmt, fld) of
                (Array, PatternField) =>
                  E.fail (E.InvalidFormat, "Matrix Market pattern field is only valid with coordinate format")
              | _ => ()
            val () =
              case (sym, fld) of
                (Hermitian, ComplexField) => ()
              | (Hermitian, _) =>
                  E.fail (E.InvalidFormat, "Matrix Market hermitian symmetry requires complex field")
              | (SkewSymmetric, PatternField) =>
                  E.fail (E.InvalidFormat, "Matrix Market skew-symmetric is invalid with pattern field")
              | _ => ()
          in
            (fmt, fld, sym)
          end
      | _ => E.fail (E.InvalidFormat, ("invalid Matrix Market banner: '" ^ trimmed ^ "'"))
    end

  fun parseHeaderPhase (lim : L.t)
                       (buf : Word8Vector.vector, s : int, e : int,
                        bannerOpt : (mtx_format * mtx_field * mtx_symmetry) option ref,
                        commentsRev : string list ref,
                        commentCount : int ref,
                        hdrOpt : header option ref) : bool =
    case !bannerOpt of
      NONE =>
        if isBlankLine (buf, s, e) then
          E.fail (E.InvalidFormat, "Matrix Market file must begin with %%MatrixMarket banner")
        else
          let
            val line = sliceStr (buf, s, e)
            val b = parseBanner line
          in
            bannerOpt := SOME b;
            true
          end
    | SOME (fmt, fld, sym) =>
        if isBlankLine (buf, s, e) then true
        else
          let
            (* Skip leading whitespace? Comments start with '%' *)
            val firstNonWs =
              let
                fun find i =
                  if i >= e then e
                  else if isSpaceByte (Word8Vector.sub (buf, i)) then find (i + 1)
                  else i
              in
                find s
              end
          in
            if firstNonWs < e andalso Word8Vector.sub (buf, firstNonWs) = 0wx25 then
              let
                val cText =
                  let
                    val bodyStart =
                      if firstNonWs + 1 < e andalso Word8Vector.sub (buf, firstNonWs + 1) = 0wx20 then
                        firstNonWs + 2
                      else firstNonWs + 1
                    val raw = sliceStr (buf, bodyStart, e)
                  in
                    if String.size raw > 0 andalso String.sub (raw, String.size raw - 1) = #"\r" then
                      String.substring (raw, 0, String.size raw - 1)
                    else raw
                  end
              in
                if !commentCount < maxStoredComments then
                  (commentsRev := cText :: !commentsRev;
                   commentCount := !commentCount + 1)
                else ();
                true
              end
            else
              let
                val toks = scanTokens (buf, s, e)
                val (nrows, ncols, nnz) =
                  case (fmt, toks) of
                    (Coordinate, [(r0, r1), (c0, c1), (n0, n1)]) =>
                      let
                        val nr = parseDimInt lim "rows" (sliceStr (buf, r0, r1))
                        val nc = parseDimInt lim "cols" (sliceStr (buf, c0, c1))
                        val nz = parseNnzInt lim (sliceStr (buf, n0, n1))
                      in
                        (nr, nc, nz)
                      end
                  | (Array, [(r0, r1), (c0, c1)]) =>
                      let
                        val nr = parseDimInt lim "rows" (sliceStr (buf, r0, r1))
                        val nc = parseDimInt lim "cols" (sliceStr (buf, c0, c1))
                        val prod = IntInf.* (IntInf.fromInt nr, IntInf.fromInt nc)
                        val elemBytes =
                          case fld of
                            ComplexField => 16
                          | _ => 8
                        val denseBytes = IntInf.* (prod, IntInf.fromInt elemBytes)
                        val () =
                          if IntInf.> (prod, IntInf.fromInt (#maxNnz lim)) orelse IntInf.> (prod, maxIntInf) then
                            E.fail (E.LimitExceeded,
                              ("MTX array entry count " ^ IntInf.toString prod
                               ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
                          else if IntInf.> (prod, #maxDenseBytes lim) orelse IntInf.> (denseBytes, #maxDenseBytes lim) then
                            E.fail (E.LimitExceeded,
                              ("MTX array byte footprint exceeds maxDenseBytes "
                               ^ IntInf.toString (#maxDenseBytes lim)))
                          else ()
                        val expectedEntries =
                          case sym of
                            General => prod
                          | Symmetric => IntInf.div (IntInf.* (IntInf.fromInt nr, IntInf.fromInt (nr + 1)), IntInf.fromInt 2)
                          | Hermitian => IntInf.div (IntInf.* (IntInf.fromInt nr, IntInf.fromInt (nr + 1)), IntInf.fromInt 2)
                          | SkewSymmetric =>
                              if nr = 0 then IntInf.fromInt 0
                              else IntInf.div (IntInf.* (IntInf.fromInt nr, IntInf.fromInt (nr - 1)), IntInf.fromInt 2)
                      in
                        (nr, nc, IntInf.toInt expectedEntries)
                      end
                  | _ =>
                      E.fail (E.InvalidFormat, "invalid Matrix Market size line")
                val () =
                  if sym <> General andalso nrows <> ncols then
                    E.fail (E.NotSquare,
                      ("Matrix Market " ^
                       (case sym of Symmetric => "symmetric" | SkewSymmetric => "skew-symmetric" | Hermitian => "hermitian" | General => "general")
                       ^ " matrix must be square, got (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols ^ ")"))
                  else ()
              in
                hdrOpt := SOME {
                  format = fmt,
                  field = fld,
                  symmetry = sym,
                  rows = nrows,
                  cols = ncols,
                  nnz = nnz,
                  comments = List.rev (!commentsRev)
                };
                false
              end
          end

  (* ---- Public `inspectSource` ---- *)

  fun inspectSource (lim : L.t) (src : ByteSource.source) : header =
    let
      val bannerOpt = ref NONE
      val commentsRev = ref []
      val commentCount = ref 0
      val hdrOpt = ref NONE
      val () = streamLines lim src (fn (buf, s, e) =>
        parseHeaderPhase lim (buf, s, e, bannerOpt, commentsRev, commentCount, hdrOpt))
    in
      case !hdrOpt of
        SOME h => h
      | NONE => E.fail (E.InvalidFormat, "Matrix Market input ended before size header")
    end

  (* ---- Public `readSource` & `readFile` ---- *)

  fun readSource (lim : L.t) {expandSymmetry : bool} (src : ByteSource.source) : header * DS.t =
    let
      val bannerOpt = ref NONE
      val commentsRev = ref []
      val commentCount = ref 0
      val hdrOpt : header option ref = ref NONE

      (* Buffers initialized after size header is parsed *)
      val allocDone = ref false
      val maxCapRef = ref 0
      val rArrRef = ref (Array.array (0, 0))
      val cArrRef = ref (Array.array (0, 0))
      val f64ArrRef = ref (RealArray.array (0, 0.0))
      val c128ArrRef = ref (RealArray.array (0, 0.0))
      val i64ArrRef = ref (Array.array (0, Int64.fromInt 0))
      val boolArrRef = ref (Array.array (0, true))

      val entriesRead = ref 0
      val storedCount = ref 0

      (* Array format iteration cursor (col, row) *)
      val arrR = ref 0
      val arrC = ref 0

      fun initStorage (h : header) : unit =
        let
          val symExpand = expandSymmetry andalso (#symmetry h <> General)
          val maxEntriesInf =
            if symExpand then IntInf.* (IntInf.fromInt 2, IntInf.fromInt (#nnz h))
            else IntInf.fromInt (#nnz h)
          val maxEntries = validateNnzInf lim maxEntriesInf
        in
          maxCapRef := maxEntries;
          rArrRef := Array.array (maxEntries, 0);
          cArrRef := Array.array (maxEntries, 0);
          (case #field h of
             RealField => f64ArrRef := RealArray.array (maxEntries, 0.0)
           | ComplexField => c128ArrRef := RealArray.array (2 * maxEntries, 0.0)
           | IntegerField => i64ArrRef := Array.array (maxEntries, Int64.fromInt 0)
           | PatternField => boolArrRef := Array.array (maxEntries, true));
          if #format h = Array then
            (arrC := 0;
             arrR := (if #symmetry h = SkewSymmetric then 1 else 0))
          else ();
          allocDone := true
        end

      fun emitF64 (r : int, c : int, v : real) : unit =
        let val p = !storedCount
        in
          Array.update (!rArrRef, p, r);
          Array.update (!cArrRef, p, c);
          RealArray.update (!f64ArrRef, p, v);
          storedCount := p + 1
        end

      fun emitC128 (r : int, c : int, re : real, im : real) : unit =
        let val p = !storedCount
        in
          Array.update (!rArrRef, p, r);
          Array.update (!cArrRef, p, c);
          RealArray.update (!c128ArrRef, 2 * p, re);
          RealArray.update (!c128ArrRef, 2 * p + 1, im);
          storedCount := p + 1
        end

      fun emitI64 (r : int, c : int, v : Int64.int) : unit =
        let val p = !storedCount
        in
          Array.update (!rArrRef, p, r);
          Array.update (!cArrRef, p, c);
          Array.update (!i64ArrRef, p, v);
          storedCount := p + 1
        end

      fun emitBool (r : int, c : int) : unit =
        let val p = !storedCount
        in
          Array.update (!rArrRef, p, r);
          Array.update (!cArrRef, p, c);
          Array.update (!boolArrRef, p, true);
          storedCount := p + 1
        end

      fun advanceArrayCursor (h : header) : int * int =
        let
          val r = !arrR
          val c = !arrC
          val nr = #rows h
          val nc = #cols h
          val nextR = r + 1
        in
          if nextR < nr then arrR := nextR
          else
            let val nextC = c + 1
            in
              arrC := nextC;
              arrR :=
                (case #symmetry h of
                   General => 0
                 | Symmetric => nextC
                 | Hermitian => nextC
                 | SkewSymmetric => nextC + 1)
            end;
          ignore nc;
          (r, c)
        end

      fun onDataLine (h : header, buf : Word8Vector.vector, s : int, e : int) : bool =
        if isBlankLine (buf, s, e) then true
        else
          let
            val firstNonWs =
              let
                fun f i =
                  if i >= e then e
                  else if isSpaceByte (Word8Vector.sub (buf, i)) then f (i + 1)
                  else i
              in f s end
          in
            if firstNonWs < e andalso Word8Vector.sub (buf, firstNonWs) = 0wx25 then true
            else
              let
                val idx = !entriesRead
                val () =
                  if idx >= #nnz h then
                    E.fail (E.InvalidFormat,
                      ("Matrix Market input contains more entries than header nnz " ^ Int.toString (#nnz h)))
                  else ()
                val toks = scanTokens (buf, s, e)
                val sym = #symmetry h
              in
                (case #format h of
                   Coordinate =>
                     let
                       val (r, c, restToks) =
                         case toks of
                           (r0, r1) :: (c0, c1) :: rest =>
                             (parseCoord1Based (#rows h) "row" (buf, r0, r1),
                              parseCoord1Based (#cols h) "col" (buf, c0, c1),
                              rest)
                         | _ => E.fail (E.InvalidFormat, "malformed Matrix Market coordinate line")
                       val () =
                         if sym <> General andalso r < c then
                           E.fail (E.InvalidFormat,
                             ("Matrix Market upper-triangle entry (" ^ Int.toString (r + 1) ^ ", "
                              ^ Int.toString (c + 1) ^ ") disallowed for symmetric/skew/hermitian matrix"))
                         else ()
                     in
                       case (#field h, restToks) of
                         (PatternField, []) =>
                           (emitBool (r, c);
                            if expandSymmetry andalso sym <> General andalso r <> c then
                              emitBool (c, r)
                            else ())
                       | (RealField, [(v0, v1)]) =>
                           let
                             val v = parseRealStr (sliceStr (buf, v0, v1))
                             val () =
                               if sym = SkewSymmetric andalso r = c andalso not (Real.== (v, 0.0)) then
                                 E.fail (E.InvalidFormat, "skew-symmetric Matrix Market matrix must have zero diagonal")
                               else ()
                           in
                             emitF64 (r, c, v);
                             if expandSymmetry andalso sym <> General andalso r <> c then
                               emitF64 (c, r, if sym = SkewSymmetric then ~v else v)
                             else ()
                           end
                       | (IntegerField, [(v0, v1)]) =>
                           let
                             val v = parseInt64Str (sliceStr (buf, v0, v1))
                             val () =
                               if sym = SkewSymmetric andalso r = c andalso v <> Int64.fromInt 0 then
                                 E.fail (E.InvalidFormat, "skew-symmetric Matrix Market matrix must have zero diagonal")
                               else ()
                           in
                             emitI64 (r, c, v);
                             if expandSymmetry andalso sym <> General andalso r <> c then
                               emitI64 (c, r, if sym = SkewSymmetric then Int64.~ v else v)
                             else ()
                           end
                       | (ComplexField, [(re0, re1), (im0, im1)]) =>
                           let
                             val re = parseRealStr (sliceStr (buf, re0, re1))
                             val im = parseRealStr (sliceStr (buf, im0, im1))
                             val () =
                               if sym = SkewSymmetric andalso r = c
                                  andalso (not (Real.== (re, 0.0)) orelse not (Real.== (im, 0.0))) then
                                 E.fail (E.InvalidFormat, "skew-symmetric Matrix Market matrix must have zero diagonal")
                               else if sym = Hermitian andalso r = c andalso not (Real.== (im, 0.0)) then
                                 E.fail (E.InvalidFormat, "hermitian Matrix Market matrix must have real diagonal")
                               else ()
                           in
                             emitC128 (r, c, re, im);
                             if expandSymmetry andalso sym <> General andalso r <> c then
                               let
                                 val (re', im') =
                                   case sym of
                                     SkewSymmetric => (~re, ~im)
                                   | Hermitian => (re, ~im)
                                   | _ => (re, im)
                               in
                                 emitC128 (c, r, re', im')
                               end
                             else ()
                           end
                       | _ => E.fail (E.InvalidFormat, "wrong number of tokens on Matrix Market coordinate line")
                     end
                 | Array =>
                     let
                       val (r, c) = advanceArrayCursor h
                     in
                       case (#field h, toks) of
                         (RealField, [(v0, v1)]) =>
                           let
                             val v = parseRealStr (sliceStr (buf, v0, v1))
                           in
                             emitF64 (r, c, v);
                             if expandSymmetry andalso sym <> General andalso r <> c then
                               emitF64 (c, r, if sym = SkewSymmetric then ~v else v)
                             else ()
                           end
                       | (IntegerField, [(v0, v1)]) =>
                           let
                             val v = parseInt64Str (sliceStr (buf, v0, v1))
                           in
                             emitI64 (r, c, v);
                             if expandSymmetry andalso sym <> General andalso r <> c then
                               emitI64 (c, r, if sym = SkewSymmetric then Int64.~ v else v)
                             else ()
                           end
                       | (ComplexField, [(re0, re1), (im0, im1)]) =>
                           let
                             val re = parseRealStr (sliceStr (buf, re0, re1))
                             val im = parseRealStr (sliceStr (buf, im0, im1))
                             val () =
                               if sym = Hermitian andalso r = c andalso not (Real.== (im, 0.0)) then
                                 E.fail (E.InvalidFormat, "hermitian Matrix Market matrix must have real diagonal")
                               else ()
                           in
                             emitC128 (r, c, re, im);
                             if expandSymmetry andalso sym <> General andalso r <> c then
                               let
                                 val (re', im') =
                                   case sym of
                                     SkewSymmetric => (~re, ~im)
                                   | Hermitian => (re, ~im)
                                   | _ => (re, im)
                               in
                                 emitC128 (c, r, re', im')
                               end
                             else ()
                           end
                       | _ => E.fail (E.InvalidFormat, "wrong number of tokens on Matrix Market array line")
                     end);
                entriesRead := idx + 1;
                true
              end
          end

      val () = streamLines lim src (fn (buf, s, e) =>
        case !hdrOpt of
          NONE =>
            let
              val _ = parseHeaderPhase lim (buf, s, e, bannerOpt, commentsRev, commentCount, hdrOpt)
            in
              (case !hdrOpt of
                 SOME h => initStorage h
               | NONE => ());
              true
            end
        | SOME h => onDataLine (h, buf, s, e))
    in
      case !hdrOpt of
        NONE => E.fail (E.InvalidFormat, "Matrix Market input ended before size header")
      | SOME h =>
          let
            val () =
              if !entriesRead <> #nnz h then
                E.fail (E.InvalidFormat,
                  ("Matrix Market truncated input: expected " ^ Int.toString (#nnz h)
                   ^ " entries, got " ^ Int.toString (!entriesRead)))
              else ()
            val nOut = !storedCount
            val rVec = Vector.tabulate (nOut, fn i => Array.sub (!rArrRef, i))
            val cVec = Vector.tabulate (nOut, fn i => Array.sub (!cArrRef, i))
            val dyn =
              case #field h of
                RealField =>
                  let
                    val vVec = Vector.tabulate (nOut, fn i => RealArray.sub (!f64ArrRef, i))
                    val coo = M.fromCooWithLimits lim D.f64 {
                      rows = #rows h, cols = #cols h, rowIdx = rVec, colIdx = cVec, values = vVec
                    }
                  in
                    DS.pack (M.toCsr coo)
                  end
              | ComplexField =>
                  let
                    val vVec = Vector.tabulate (nOut, fn i =>
                      {re = RealArray.sub (!c128ArrRef, 2 * i),
                       im = RealArray.sub (!c128ArrRef, 2 * i + 1)})
                    val coo = M.fromCooWithLimits lim D.c128 {
                      rows = #rows h, cols = #cols h, rowIdx = rVec, colIdx = cVec, values = vVec
                    }
                  in
                    DS.pack (M.toCsr coo)
                  end
              | IntegerField =>
                  let
                    val vVec = Vector.tabulate (nOut, fn i => Array.sub (!i64ArrRef, i))
                    val coo = M.fromCooWithLimits lim D.i64 {
                      rows = #rows h, cols = #cols h, rowIdx = rVec, colIdx = cVec, values = vVec
                    }
                  in
                    DS.pack (M.toCsr coo)
                  end
              | PatternField =>
                  let
                    val vVec = Vector.tabulate (nOut, fn i => Array.sub (!boolArrRef, i))
                    val coo = M.fromCooWithLimits lim D.bool {
                      rows = #rows h, cols = #cols h, rowIdx = rVec, colIdx = cVec, values = vVec
                    }
                  in
                    DS.pack (M.toCsr coo)
                  end
          in
            (h, dyn)
          end
    end

  fun readFile (lim : L.t) (opts : {expandSymmetry : bool}) (path : string) : header * DS.t =
    let
      val src = ByteSource.fromFile path
    in
      (readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  (* ---- Public `writeSink` & `writeFile` ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      E.fail (E.NonFiniteInput, "cannot write non-finite real value in Matrix Market output")
    else if Real.== (x, 0.0) then "0"
    else String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 17)) x)

  fun fmtComplex ({re, im} : D.complex128) : string =
    fmtReal re ^ " " ^ fmtReal im

  fun writeBannerAndComments (sink : ByteSink.sink, fldStr : string, sym : mtx_symmetry, comments : string list) : unit =
    let
      val symStr =
        case sym of
          General => "general"
        | Symmetric => "symmetric"
        | SkewSymmetric => "skew-symmetric"
        | Hermitian => "hermitian"
      val () = ByteSink.writeString (sink, "%%MatrixMarket matrix coordinate " ^ fldStr ^ " " ^ symStr ^ "\n")
      fun writeComment c =
        let
          val lines = String.fields (fn ch => ch = #"\n") c
        in
          List.app (fn ln =>
            let
              val clean = String.map (fn #"\r" => #" " | ch => ch) ln
            in
              ByteSink.writeString (sink, "% " ^ clean ^ "\n")
            end) lines
        end
    in
      List.app writeComment comments
    end

  fun checkSkewF64 (a : M.f64) : unit =
    let
      val n = M.rows a
      fun loopR r =
        if r >= n then ()
        else
          let
            val entries = M.rowEntries (a, r)
          in
            List.app (fn (c, v) =>
              if r = c then
                if Real.== (v, 0.0) then ()
                else E.fail (E.NotSymmetric, "skew-symmetric matrix has non-zero diagonal entry")
              else
                let val vt = M.sub (a, c, r)
                in
                  if Real.== (v + vt, 0.0) then ()
                  else E.fail (E.NotSymmetric, "matrix is not skew-symmetric")
                end) entries;
            loopR (r + 1)
          end
    in
      loopR 0
    end

  fun checkSkewC128 (a : M.c128) : unit =
    let
      val n = M.rows a
      fun loopR r =
        if r >= n then ()
        else
          let
            val entries = M.rowEntries (a, r)
          in
            List.app (fn (c, {re, im}) =>
              if r = c then
                if Real.== (re, 0.0) andalso Real.== (im, 0.0) then ()
                else E.fail (E.NotSymmetric, "skew-symmetric matrix has non-zero diagonal entry")
              else
                let val {re = ret, im = imt} = M.sub (a, c, r)
                in
                  if Real.== (re + ret, 0.0) andalso Real.== (im + imt, 0.0) then ()
                  else E.fail (E.NotSymmetric, "matrix is not skew-symmetric")
                end) entries;
            loopR (r + 1)
          end
    in
      loopR 0
    end

  fun checkSkewI64 (a : M.i64) : unit =
    let
      val n = M.rows a
      fun loopR r =
        if r >= n then ()
        else
          let
            val entries = M.rowEntries (a, r)
          in
            List.app (fn (c, v) =>
              if r = c then
                if v = Int64.fromInt 0 then ()
                else E.fail (E.NotSymmetric, "skew-symmetric matrix has non-zero diagonal entry")
              else
                let val vt = M.sub (a, c, r)
                in
                  if Int64.+ (v, vt) = Int64.fromInt 0 then ()
                  else E.fail (E.NotSymmetric, "matrix is not skew-symmetric")
                end) entries;
            loopR (r + 1)
          end
    in
      loopR 0
    end

  fun writeSink {symmetry : mtx_symmetry, comments : string list} (sink : ByteSink.sink, dyn : DS.t) : unit =
    let
      val dtId = DS.dtypeId dyn
      val (nrows, ncols) = DS.shape dyn
      val () =
        if symmetry <> General andalso nrows <> ncols then
          E.fail (E.NotSquare, "Matrix Market symmetric/skew-symmetric/hermitian output requires square matrix")
        else ()
    in
      if D.isFloat dtId then
        let
          val () =
            if symmetry = Hermitian then
              E.fail (E.InvalidOption, "Matrix Market hermitian symmetry requires complex field")
            else ()
          val a = M.toCsr (DS.unpackExn D.f64 (DS.cast D.F64 dyn))
          val () = checkFiniteRealVec (M.valuesReal a)
          val () =
            case symmetry of
              General => ()
            | Symmetric =>
                if M.isSymmetric {tol = 0.0} a then ()
                else E.fail (E.NotSymmetric, "matrix is not symmetric")
            | SkewSymmetric => checkSkewF64 a
            | Hermitian => ()
          val rp = M.rowPtr a
          val ci = M.colIdx a
          val rv = M.valuesReal a
          val countOut =
            if symmetry = General then Vector.length ci
            else
              let
                fun cnt (r, acc) =
                  if r >= nrows then acc
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun step (k, cAcc) =
                        if k >= e then cAcc
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if (if symmetry = SkewSymmetric then r > c else r >= c) then
                              step (k + 1, cAcc + 1)
                            else step (k + 1, cAcc)
                          end
                    in
                      cnt (r + 1, step (s, acc))
                    end
              in
                cnt (0, 0)
              end
          val () = writeBannerAndComments (sink, "real", symmetry, comments)
          val () = ByteSink.writeString (sink,
            Int.toString nrows ^ " " ^ Int.toString ncols ^ " " ^ Int.toString countOut ^ "\n")
          fun emitR r =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun step k =
                  if k >= e then ()
                  else
                    let
                      val c = Vector.sub (ci, k)
                      val keep =
                        case symmetry of
                          General => true
                        | SkewSymmetric => r > c
                        | _ => r >= c
                    in
                      if keep then
                        ByteSink.writeString (sink,
                          Int.toString (r + 1) ^ " " ^ Int.toString (c + 1) ^ " "
                          ^ fmtReal (RealVector.sub (rv, k)) ^ "\n")
                      else ();
                      step (k + 1)
                    end
              in
                step s;
                emitR (r + 1)
              end
        in
          emitR 0
        end
      else if D.isComplex dtId then
        let
          val a = M.toCsr (DS.unpackExn D.c128 (DS.cast D.C128 dyn))
          val vals = M.values a
          val () = Vector.app (fn {re, im} =>
            if Real.isFinite re andalso Real.isFinite im then ()
            else E.fail (E.NonFiniteInput, "cannot write non-finite complex value in Matrix Market output")) vals
          val () =
            case symmetry of
              General => ()
            | Symmetric =>
                if M.isSymmetric {tol = 0.0} a then ()
                else E.fail (E.NotSymmetric, "matrix is not symmetric")
            | Hermitian =>
                if M.isHermitian {tol = 0.0} a then ()
                else E.fail (E.NotHermitian, "matrix is not Hermitian")
            | SkewSymmetric => checkSkewC128 a
          val rp = M.rowPtr a
          val ci = M.colIdx a
          val countOut =
            if symmetry = General then Vector.length ci
            else
              let
                fun cnt (r, acc) =
                  if r >= nrows then acc
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun step (k, cAcc) =
                        if k >= e then cAcc
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if (if symmetry = SkewSymmetric then r > c else r >= c) then
                              step (k + 1, cAcc + 1)
                            else step (k + 1, cAcc)
                          end
                    in
                      cnt (r + 1, step (s, acc))
                    end
              in
                cnt (0, 0)
              end
          val () = writeBannerAndComments (sink, "complex", symmetry, comments)
          val () = ByteSink.writeString (sink,
            Int.toString nrows ^ " " ^ Int.toString ncols ^ " " ^ Int.toString countOut ^ "\n")
          fun emitR r =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun step k =
                  if k >= e then ()
                  else
                    let
                      val c = Vector.sub (ci, k)
                      val keep =
                        case symmetry of
                          General => true
                        | SkewSymmetric => r > c
                        | _ => r >= c
                    in
                      if keep then
                        ByteSink.writeString (sink,
                          Int.toString (r + 1) ^ " " ^ Int.toString (c + 1) ^ " "
                          ^ fmtComplex (Vector.sub (vals, k)) ^ "\n")
                      else ();
                      step (k + 1)
                    end
              in
                step s;
                emitR (r + 1)
              end
        in
          emitR 0
        end
      else if D.isBool dtId then
        let
          val () =
            if symmetry = Hermitian orelse symmetry = SkewSymmetric then
              E.fail (E.InvalidOption, "Matrix Market pattern field supports only general or symmetric")
            else ()
          val a = M.toCsr (DS.unpackExn D.bool dyn)
          val rp = M.rowPtr a
          val ci = M.colIdx a
          val () =
            if symmetry = Symmetric andalso not (M.isStructurallySymmetric a) then
              E.fail (E.NotSymmetric, "pattern matrix is not structurally symmetric")
            else ()
          val countOut =
            if symmetry = General then Vector.length ci
            else
              let
                fun cnt (r, acc) =
                  if r >= nrows then acc
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun step (k, cAcc) =
                        if k >= e then cAcc
                        else
                          let val c = Vector.sub (ci, k)
                          in if r >= c then step (k + 1, cAcc + 1) else step (k + 1, cAcc) end
                    in
                      cnt (r + 1, step (s, acc))
                    end
              in
                cnt (0, 0)
              end
          val () = writeBannerAndComments (sink, "pattern", symmetry, comments)
          val () = ByteSink.writeString (sink,
            Int.toString nrows ^ " " ^ Int.toString ncols ^ " " ^ Int.toString countOut ^ "\n")
          fun emitR r =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun step k =
                  if k >= e then ()
                  else
                    let val c = Vector.sub (ci, k)
                    in
                      if symmetry = General orelse r >= c then
                        ByteSink.writeString (sink,
                          Int.toString (r + 1) ^ " " ^ Int.toString (c + 1) ^ "\n")
                      else ();
                      step (k + 1)
                    end
              in
                step s;
                emitR (r + 1)
              end
        in
          emitR 0
        end
      else if D.isInt dtId then
        let
          val () =
            if symmetry = Hermitian then
              E.fail (E.InvalidOption, "Matrix Market hermitian symmetry requires complex field")
            else ()
          val a =
            M.toCsr (DS.unpackExn D.i64 (DS.cast D.I64 dyn))
            handle Overflow =>
              E.fail (E.LimitExceeded, "Matrix Market integer entry overflows 64-bit signed range")
          val () =
            case symmetry of
              General => ()
            | Symmetric =>
                if M.isSymmetric {tol = 0.0} a then ()
                else E.fail (E.NotSymmetric, "matrix is not symmetric")
            | SkewSymmetric => checkSkewI64 a
            | Hermitian => ()
          val rp = M.rowPtr a
          val ci = M.colIdx a
          val vals = M.values a
          val countOut =
            if symmetry = General then Vector.length ci
            else
              let
                fun cnt (r, acc) =
                  if r >= nrows then acc
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun step (k, cAcc) =
                        if k >= e then cAcc
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if (if symmetry = SkewSymmetric then r > c else r >= c) then
                              step (k + 1, cAcc + 1)
                            else step (k + 1, cAcc)
                          end
                    in
                      cnt (r + 1, step (s, acc))
                    end
              in
                cnt (0, 0)
              end
          val () = writeBannerAndComments (sink, "integer", symmetry, comments)
          val () = ByteSink.writeString (sink,
            Int.toString nrows ^ " " ^ Int.toString ncols ^ " " ^ Int.toString countOut ^ "\n")
          fun emitR r =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun step k =
                  if k >= e then ()
                  else
                    let
                      val c = Vector.sub (ci, k)
                      val keep =
                        case symmetry of
                          General => true
                        | SkewSymmetric => r > c
                        | _ => r >= c
                    in
                      if keep then
                        let
                          val vStr = String.map (fn #"~" => #"-" | ch => ch) (Int64.toString (Vector.sub (vals, k)))
                        in
                          ByteSink.writeString (sink,
                            Int.toString (r + 1) ^ " " ^ Int.toString (c + 1) ^ " " ^ vStr ^ "\n")
                        end
                      else ();
                      step (k + 1)
                    end
              in
                step s;
                emitR (r + 1)
              end
        in
          emitR 0
        end
      else
        E.fail (E.InvalidDtype, ("Matrix Market format does not support dtype " ^ D.idName dtId))
    end

  fun writeFile (opts : {symmetry : mtx_symmetry, comments : string list}) (path : string, dyn : DS.t) : unit =
    FileIo.withAtomicFile path (fn sink => writeSink opts (sink, dyn))
end
