(* Streaming Harwell-Boeing and Rutherford-Boeing (`.hb` / `.rb`) sparse
   matrix reader and writer with Fortran `I`/`E`/`D`/`F` format descriptors,
   pre-allocation resource limits, pointer/index validation, finite-input
   checks, and optional dense right-hand side support.

   Implements: SPARSE_HB *)
structure SparseHb :> SPARSE_HB =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse
  structure S = SparseStorage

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

  datatype hb_value_type = HbReal | HbComplex | HbPattern | HbInteger
  datatype hb_symmetry = HbUnsymmetric | HbSymmetric | HbHermitian | HbSkew | HbRectangular

  type header = {
    title : string,
    key : string,
    valueType : hb_value_type,
    symmetry : hb_symmetry,
    rows : int,
    cols : int,
    nnz : int,
    nrhs : int
  }

  datatype fortran_kind = FInt | FFloat

  type fortran_fmt = {
    kind : fortran_kind,
    repeat : int,
    width : int
  }

  val maxLineBytes : int = 1048576
  val maxFortranWidth : int = 1024
  val maxFortranRepeat : int = 4096

  (* ---- Streaming Buffered Line Reader ---- *)

  type line_reader = {
    nextLine : unit -> string option
  }

  fun makeLineReader (lim : L.t) (src : ByteSource.source) : line_reader =
    let
      val total = ByteSource.size src
      val () =
        if IntInf.> (total, #maxFormatBytes lim) then
          E.fail (E.LimitExceeded,
            ("HB source size " ^ IntInf.toString total
             ^ " exceeds maxFormatBytes " ^ IntInf.toString (#maxFormatBytes lim)))
        else ()
      val pos = ref (IntInf.fromInt 0)
      val chunkSz = 16384
      fun nextChunk () =
        let val off = !pos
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
      val pb = PullBuf.fromChunks {nextChunk = nextChunk, maxBytes = SOME (#maxFormatBytes lim)}
      val lineLimit =
        if IntInf.< (#maxFormatBytes lim, IntInf.fromInt maxLineBytes) then
          IntInf.toInt (#maxFormatBytes lim)
        else maxLineBytes

      val curBuf = ref (Word8Vector.fromList [])
      val curPos = ref 0
      val eofReached = ref false

      fun stripCr (s : string) : string =
        let val n = String.size s
        in
          if n > 0 andalso String.sub (s, n - 1) = #"\r" then
            String.substring (s, 0, n - 1)
          else s
        end

      fun nextLine () : string option =
        if !eofReached andalso !curPos >= Word8Vector.length (!curBuf) then NONE
        else
          let
            val parts = ref ([] : Word8Vector.vector list)
            val totalLen = ref 0

            fun appendPart (v : Word8Vector.vector) : unit =
              let val l = Word8Vector.length v
              in
                if !totalLen + l > lineLimit then
                  E.fail (E.LimitExceeded,
                    ("HB line length exceeds bounded limit " ^ Int.toString lineLimit))
                else
                  (parts := v :: !parts;
                   totalLen := !totalLen + l)
              end

            fun loop () : string option =
              let
                val buf = !curBuf
                val len = Word8Vector.length buf
                val p0 = !curPos
              in
                if p0 < len then
                  let
                    fun findNl i =
                      if i >= len then NONE
                      else if Word8Vector.sub (buf, i) = 0wx0A then SOME i
                      else findNl (i + 1)
                  in
                    case findNl p0 of
                      SOME nl =>
                        let
                          val seg =
                            if nl > p0 then
                              Word8VectorSlice.vector (Word8VectorSlice.slice (buf, p0, SOME (nl - p0)))
                            else Word8Vector.fromList []
                        in
                          appendPart seg;
                          curPos := nl + 1;
                          SOME (stripCr (Byte.bytesToString (Word8Vector.concat (List.rev (!parts)))))
                        end
                    | NONE =>
                        (appendPart (Word8VectorSlice.vector (Word8VectorSlice.slice (buf, p0, NONE)));
                         curPos := len;
                         loop ())
                  end
                else
                  let
                    val chunk =
                      PullBuf.takeUpTo (pb, 16384)
                      handle PullBuf.StreamLimitExceeded {limit} =>
                        E.fail (E.LimitExceeded,
                          ("HB stream exceeded maxFormatBytes " ^ IntInf.toString limit))
                  in
                    if Word8Vector.length chunk = 0 then
                      (eofReached := true;
                       if List.null (!parts) then NONE
                       else SOME (stripCr (Byte.bytesToString (Word8Vector.concat (List.rev (!parts))))))
                    else
                      (curBuf := chunk;
                       curPos := 0;
                       loop ())
                  end
              end
          in
            loop ()
          end
    in
      {nextLine = nextLine}
    end

  (* ---- String & Fortran Format Helpers ---- *)

  fun trimRight (s : string) : string =
    let
      val n = String.size s
      fun find i =
        if i <= 0 then 0
        else if Char.isSpace (String.sub (s, i - 1)) then find (i - 1)
        else i
    in
      String.substring (s, 0, find n)
    end

  fun trimBoth (s : string) : string =
    let
      val n = String.size s
      fun findL i = if i < n andalso Char.isSpace (String.sub (s, i)) then findL (i + 1) else i
      fun findR i = if i <= 0 then 0 else if Char.isSpace (String.sub (s, i - 1)) then findR (i - 1) else i
      val l = findL 0
      val r = findR n
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

  fun parseNonNegIntInf (label : string) (tok : string) : IntInf.int =
    let
      val t = trimBoth tok
      val n = String.size t
      val () = if n = 0 then E.fail (E.InvalidFormat, ("empty HB " ^ label ^ " integer")) else ()
      val start = if String.sub (t, 0) = #"+" then 1 else 0
      val () = if start >= n then E.fail (E.InvalidFormat, ("invalid HB " ^ label ^ ": '" ^ t ^ "'")) else ()
      fun chk i =
        if i >= n then ()
        else if Char.isDigit (String.sub (t, i)) then chk (i + 1)
        else E.fail (E.InvalidFormat, ("invalid HB " ^ label ^ ": '" ^ t ^ "'"))
      val () = chk start
    in
      case IntInf.fromString (String.extract (t, start, NONE)) of
        SOME v => v
      | NONE => E.fail (E.InvalidFormat, ("invalid HB " ^ label ^ ": '" ^ t ^ "'"))
    end

  fun parseSignedIntInf (label : string) (tok : string) : IntInf.int =
    S.parseStrictSignedIntInf ("HB " ^ label) (trimBoth tok)

  fun parseRealField (tok : string) : real =
    S.parseStrictReal "HB" true true (trimBoth tok)

  fun parseInt64Field (tok : string) : Int64.int =
    let
      val v = parseSignedIntInf "entry" tok
    in
      Int64.fromLarge v
      handle Overflow =>
        E.fail (E.InvalidFormat, ("HB integer entry overflows 64-bit signed range: '" ^ trimBoth tok ^ "'"))
    end

  fun safeNegI64 (v : Int64.int) : Int64.int =
    Int64.~ v
    handle Overflow =>
      E.fail (E.LimitExceeded, "HB skew-symmetric negation overflows 64-bit signed integer")

  fun parseFortranFormat (raw : string) : fortran_fmt =
    let
      val s = String.concat (String.tokens Char.isSpace raw)
      val n = String.size s
      val () =
        if n < 3 orelse String.sub (s, 0) <> #"(" orelse String.sub (s, n - 1) <> #")" then
          E.fail (E.InvalidFormat, ("invalid Fortran format descriptor: '" ^ raw ^ "'"))
        else ()
      val inner = String.substring (s, 1, n - 2)
      (* Strip optional leading nP scale factor such as 1P, or 1P *)
      val body =
        let
          val m = String.size inner
          fun findP (i, hasDigit) =
            if i >= m then NONE
            else
              let val c = String.sub (inner, i)
              in
                if Char.isDigit c then findP (i + 1, true)
                else if (c = #"-" orelse c = #"+") andalso i = 0 then findP (i + 1, false)
                else if (c = #"P" orelse c = #"p") andalso hasDigit then
                  let
                    val j = if i + 1 < m andalso String.sub (inner, i + 1) = #"," then i + 2 else i + 1
                  in
                    SOME (String.extract (inner, j, NONE))
                  end
                else NONE
              end
        in
          case findP (0, false) of
            SOME rest => rest
          | NONE => inner
        end
      val m = String.size body
      fun scanDigits (i, acc) =
        if i < m andalso Char.isDigit (String.sub (body, i)) then
          scanDigits (i + 1, String.sub (body, i) :: acc)
        else (String.implode (List.rev acc), i)
      val (repStr, p1) = scanDigits (0, [])
      val repInf =
        if String.size repStr = 0 then IntInf.fromInt 1
        else
          case IntInf.fromString repStr of
            SOME v => v
          | NONE => E.fail (E.InvalidFormat, ("invalid repeat count in Fortran format: '" ^ raw ^ "'"))
      val () =
        if IntInf.<= (repInf, IntInf.fromInt 0) then
          E.fail (E.InvalidFormat, ("non-positive repeat count in Fortran format: '" ^ raw ^ "'"))
        else if IntInf.> (repInf, IntInf.fromInt maxFortranRepeat) then
          E.fail (E.LimitExceeded, ("Fortran format repeat count exceeds safe limit: '" ^ raw ^ "'"))
        else ()
      val () =
        if p1 >= m then E.fail (E.InvalidFormat, ("missing edit descriptor in Fortran format: '" ^ raw ^ "'"))
        else ()
      val descChar = Char.toUpper (String.sub (body, p1))
      val kind =
        case descChar of
          #"I" => FInt
        | #"E" => FFloat
        | #"D" => FFloat
        | #"F" => FFloat
        | #"G" => FFloat
        | _ => E.fail (E.InvalidFormat, ("unsupported Fortran edit descriptor in: '" ^ raw ^ "'"))
      val (wStr, p2) = scanDigits (p1 + 1, [])
      val () =
        if String.size wStr = 0 then
          E.fail (E.InvalidFormat, ("missing field width in Fortran format: '" ^ raw ^ "'"))
        else ()
      val widthInf =
        case IntInf.fromString wStr of
          SOME v => v
        | NONE => E.fail (E.InvalidFormat, ("invalid field width in Fortran format: '" ^ raw ^ "'"))
      val () =
        if IntInf.<= (widthInf, IntInf.fromInt 0) then
          E.fail (E.InvalidFormat, ("non-positive field width in Fortran format: '" ^ raw ^ "'"))
        else if IntInf.> (widthInf, IntInf.fromInt maxFortranWidth) then
          E.fail (E.LimitExceeded, ("Fortran field width exceeds safe limit: '" ^ raw ^ "'"))
        else ()
      val () =
        if p2 < m then
          if String.sub (body, p2) = #"." then
            let
              val (dStr, p3) = scanDigits (p2 + 1, [])
            in
              if String.size dStr = 0 then
                E.fail (E.InvalidFormat, ("invalid precision suffix in Fortran format: '" ^ raw ^ "'"))
              else if p3 = m then ()
              else if (descChar = #"E" orelse descChar = #"D" orelse descChar = #"G")
                      andalso Char.toUpper (String.sub (body, p3)) = #"E" then
                let
                  val (eStr, p4) = scanDigits (p3 + 1, [])
                in
                  if String.size eStr = 0 orelse p4 <> m then
                    E.fail (E.InvalidFormat, ("invalid exponent width suffix in Fortran format: '" ^ raw ^ "'"))
                  else ()
                end
              else
                E.fail (E.InvalidFormat, ("invalid precision suffix in Fortran format: '" ^ raw ^ "'"))
            end
          else
            E.fail (E.InvalidFormat, ("unexpected trailing characters in Fortran format: '" ^ raw ^ "'"))
        else ()
    in
      {kind = kind, repeat = IntInf.toInt repInf, width = IntInf.toInt widthInf}
    end

  fun parseLine5Ints (line : string) : IntInf.int list =
    let
      val toks = String.tokens Char.isSpace line
    in
      if List.length toks >= 4 andalso List.length toks <= 5 then
        List.map (parseNonNegIntInf "card count") toks
      else if String.size line >= 56 then
        let
          fun sliceField i =
            let
              val start = i * 14
              val len = Int.min (14, Int.max (0, String.size line - start))
              val sub = trimBoth (String.substring (line, start, len))
            in
              if String.size sub = 0 then IntInf.fromInt 0
              else parseNonNegIntInf "card count" sub
            end
        in
          List.tabulate (5, sliceField)
        end
      else
        E.fail (E.InvalidFormat, ("invalid HB line 2 card counts: '" ^ line ^ "'"))
    end

  fun parseParenDescriptors (line : string) : string list =
    let
      val n = String.size line
      fun skipOut (i, acc) =
        if i >= n then List.rev acc
        else if String.sub (line, i) = #"(" then scanIn (i + 1, i, 1, acc)
        else skipOut (i + 1, acc)
      and scanIn (i, start, depth, acc) =
        if i >= n then E.fail (E.InvalidFormat, ("unclosed '(' in HB format line: '" ^ line ^ "'"))
        else
          case String.sub (line, i) of
            #"(" => scanIn (i + 1, start, depth + 1, acc)
          | #")" =>
              if depth = 1 then
                skipOut (i + 1, String.substring (line, start, i - start + 1) :: acc)
              else
                scanIn (i + 1, start, depth - 1, acc)
          | _ => scanIn (i + 1, start, depth, acc)
    in
      skipOut (0, [])
    end

  (* ---- Header Parsing ---- *)

  type full_header = {
    header : header,
    ptrCrd : int,
    indCrd : int,
    valCrd : int,
    rhsCrd : int,
    ptrFmt : fortran_fmt,
    indFmt : fortran_fmt,
    valFmt : fortran_fmt option,
    rhsFmt : fortran_fmt option
  }

  fun parseHeader (lim : L.t) (lr : line_reader) : full_header =
    let
      fun reqLine msg =
        case #nextLine lr () of
          SOME l => l
        | NONE => E.fail (E.InvalidFormat, ("HB unexpected EOF: " ^ msg))

      val l1 = reqLine "missing line 1 (title/key)"
      val (title, key) =
        if String.size l1 <= 72 then (trimRight l1, "")
        else (trimRight (String.substring (l1, 0, 72)),
              trimBoth (String.extract (l1, 72, NONE)))

      val l2 = reqLine "missing line 2 (card counts)"
      val l2Counts = parseLine5Ints l2
      val (totCrdInf, ptrCrdInf, indCrdInf, valCrdInf, rhsCrdInf) =
        case l2Counts of
          [a, b, c, d, e] => (a, b, c, d, e)
        | [a, b, c, d] => (a, b, c, d, IntInf.fromInt 0)
        | _ => E.fail (E.InvalidFormat, "HB line 2 must contain 4 or 5 card counts")
      val _ = totCrdInf

      val l3 = reqLine "missing line 3 (MXTYPE and dimensions)"
      val l3Toks = String.tokens Char.isSpace l3
      val (mxtype, nrowInf, ncolInf, nnzInf) =
        case l3Toks of
          mx :: r :: c :: nz :: _ =>
            (mx,
             parseNonNegIntInf "NROW" r,
             parseNonNegIntInf "NCOL" c,
             parseNonNegIntInf "NNZERO" nz)
        | _ =>
            if String.size l3 >= 56 then
              let
                val mx = trimBoth (String.substring (l3, 0, 3))
                val r = parseNonNegIntInf "NROW" (String.substring (l3, 14, 14))
                val c = parseNonNegIntInf "NCOL" (String.substring (l3, 28, 14))
                val nz = parseNonNegIntInf "NNZERO" (String.substring (l3, 42, 14))
              in
                (mx, r, c, nz)
              end
            else E.fail (E.InvalidFormat, ("malformed HB line 3: '" ^ l3 ^ "'"))
      val () =
        if String.size mxtype <> 3 then
          E.fail (E.InvalidFormat, ("HB MXTYPE must be 3 characters, got '" ^ mxtype ^ "'"))
        else ()
      val c0 = Char.toUpper (String.sub (mxtype, 0))
      val c1 = Char.toUpper (String.sub (mxtype, 1))
      val c2 = Char.toUpper (String.sub (mxtype, 2))
      val valueType =
        case c0 of
          #"R" => HbReal
        | #"C" => HbComplex
        | #"P" => HbPattern
        | #"I" => HbInteger
        | _ => E.fail (E.InvalidFormat, ("invalid HB MXTYPE value type '" ^ String.str c0 ^ "'"))
      val symmetry =
        case c1 of
          #"U" => HbUnsymmetric
        | #"S" => HbSymmetric
        | #"H" => HbHermitian
        | #"Z" => HbSkew
        | #"R" => HbRectangular
        | _ => E.fail (E.InvalidFormat, ("invalid HB MXTYPE symmetry '" ^ String.str c1 ^ "'"))
      val () =
        case c2 of
          #"A" => ()
        | #"E" => E.fail (E.UnsupportedOperation, "HB elemental unassembled matrices ('E') are not supported")
        | _ => E.fail (E.InvalidFormat, ("invalid HB MXTYPE assembly type '" ^ String.str c2 ^ "'"))
      val () =
        if symmetry = HbHermitian andalso valueType <> HbComplex then
          E.fail (E.InvalidFormat, "HB Hermitian symmetry ('H') requires complex value type ('C')")
        else if symmetry = HbSkew andalso valueType = HbPattern then
          E.fail (E.InvalidFormat, "HB skew-symmetric ('Z') is invalid with pattern value type ('P')")
        else ()

      val () =
        if IntInf.> (nrowInf, IntInf.fromInt (#maxDim lim)) orelse IntInf.> (nrowInf, maxIntInf) then
          E.fail (E.LimitExceeded,
            ("HB NROW " ^ IntInf.toString nrowInf ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
        else if IntInf.> (ncolInf, IntInf.fromInt (#maxDim lim)) orelse IntInf.> (ncolInf, maxIntInf) then
          E.fail (E.LimitExceeded,
            ("HB NCOL " ^ IntInf.toString ncolInf ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
        else ()
      val nrows = IntInf.toInt nrowInf
      val ncols = IntInf.toInt ncolInf
      val nnz = validateNnzInf lim nnzInf
      val () =
        if (symmetry = HbUnsymmetric orelse symmetry = HbSymmetric
            orelse symmetry = HbHermitian orelse symmetry = HbSkew)
           andalso nrows <> ncols then
          E.fail (E.NotSquare,
            ("HB matrix symmetry requires square shape, got (" ^ Int.toString nrows
             ^ ", " ^ Int.toString ncols ^ ")"))
        else ()

      val l4 = reqLine "missing line 4 (Fortran format descriptors)"
      val descs = parseParenDescriptors l4
      val (ptrFmt, indFmt, valFmtOpt, rhsFmtOpt) =
        case descs of
          [pf, indf] =>
            (parseFortranFormat pf, parseFortranFormat indf, NONE, NONE)
        | [pf, indf, xf] =>
            if valueType = HbPattern andalso IntInf.> (rhsCrdInf, IntInf.fromInt 0) then
              (parseFortranFormat pf, parseFortranFormat indf, NONE, SOME (parseFortranFormat xf))
            else
              (parseFortranFormat pf, parseFortranFormat indf, SOME (parseFortranFormat xf), NONE)
        | [pf, indf, vf, rf] =>
            (parseFortranFormat pf, parseFortranFormat indf,
             SOME (parseFortranFormat vf), SOME (parseFortranFormat rf))
        | _ =>
            E.fail (E.InvalidFormat, ("HB line 4 must contain 2 to 4 Fortran formats, got '" ^ l4 ^ "'"))

      val () =
        if #kind ptrFmt <> FInt orelse #kind indFmt <> FInt then
          E.fail (E.InvalidFormat, "HB pointer and index formats must be integer ('I') descriptors")
        else ()
      val () =
        if valueType <> HbPattern andalso not (Option.isSome valFmtOpt) then
          E.fail (E.InvalidFormat, "HB numeric/integer matrix missing VALFMT on line 4")
        else ()
      val () =
        case (valueType, valFmtOpt) of
          (HbInteger, SOME vf) =>
            if #kind vf <> FInt then
              E.fail (E.InvalidFormat, "HB integer matrix requires integer ('I') VALFMT")
            else ()
        | (HbReal, SOME vf) =>
            if #kind vf <> FFloat then
              E.fail (E.InvalidFormat, "HB real matrix requires floating-point VALFMT")
            else ()
        | (HbComplex, SOME vf) =>
            if #kind vf <> FFloat then
              E.fail (E.InvalidFormat, "HB complex matrix requires floating-point VALFMT")
            else ()
        | _ => ()

      val (nrhs, rhsFmtFinal) =
        if rhsCrdInf > IntInf.fromInt 0 then
          let
            val l5 = reqLine "missing line 5 (RHS header)"
            val l5Toks = String.tokens Char.isSpace l5
            val (rhsTyp, nrhsInf) =
              case l5Toks of
                rt :: n1 :: _ => (rt, parseNonNegIntInf "NRHS" n1)
              | _ =>
                  if String.size l5 >= 28 then
                    (trimBoth (String.substring (l5, 0, 3)),
                     parseNonNegIntInf "NRHS" (String.substring (l5, 14, 14)))
                  else E.fail (E.InvalidFormat, ("malformed HB line 5: '" ^ l5 ^ "'"))
            val () =
              if String.size rhsTyp = 0 orelse Char.toUpper (String.sub (rhsTyp, 0)) <> #"F" then
                E.fail (E.UnsupportedOperation,
                  ("unsupported HB RHS type '" ^ rhsTyp ^ "' (only full dense 'F' RHS supported)"))
              else ()
            val () =
              if IntInf.> (nrhsInf, IntInf.fromInt (#maxDim lim)) orelse IntInf.> (nrhsInf, maxIntInf) then
                E.fail (E.LimitExceeded,
                  ("HB NRHS " ^ IntInf.toString nrhsInf ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
              else ()
            val rhsElems = IntInf.* (IntInf.fromInt nrows, nrhsInf)
            val rhsElemBytes = if valueType = HbComplex then 16 else 8
            val rhsBytes = IntInf.* (rhsElems, IntInf.fromInt rhsElemBytes)
            val () =
              if IntInf.> (rhsElems, IntInf.fromInt (#maxNnz lim)) orelse IntInf.> (rhsElems, maxIntInf) then
                E.fail (E.LimitExceeded, "HB RHS element count exceeds maxNnz")
              else if IntInf.> (rhsBytes, #maxDenseBytes lim) then
                E.fail (E.LimitExceeded, "HB RHS dense size exceeds maxDenseBytes")
              else ()
            val rFmt =
              case rhsFmtOpt of
                SOME f =>
                  let
                    val nrhsInt = IntInf.toInt nrhsInf
                    val () =
                      if nrhsInt > 0 then
                        if valueType = HbInteger andalso #kind f <> FInt then
                          E.fail (E.InvalidFormat, "HB integer RHS requires integer ('I') RHSFMT")
                        else if valueType <> HbInteger andalso #kind f <> FFloat then
                          E.fail (E.InvalidFormat, "HB real/complex/pattern RHS requires floating-point RHSFMT")
                        else ()
                      else ()
                  in
                    SOME f
                  end
              | NONE =>
                  if IntInf.toInt nrhsInf = 0 then NONE
                  else E.fail (E.InvalidFormat, "HB line 5 specifies NRHS > 0 without RHSFMT on line 4")
          in
            (IntInf.toInt nrhsInf, rFmt)
          end
        else (0, rhsFmtOpt)

      fun clampCrd x = if IntInf.> (x, maxIntInf) then 0 else IntInf.toInt x
    in
      {
        header = {
          title = title,
          key = key,
          valueType = valueType,
          symmetry = symmetry,
          rows = nrows,
          cols = ncols,
          nnz = nnz,
          nrhs = nrhs
        },
        ptrCrd = clampCrd ptrCrdInf,
        indCrd = clampCrd indCrdInf,
        valCrd = clampCrd valCrdInf,
        rhsCrd = clampCrd rhsCrdInf,
        ptrFmt = ptrFmt,
        indFmt = indFmt,
        valFmt = valFmtOpt,
        rhsFmt = rhsFmtFinal
      }
    end

  fun inspectSource (lim : L.t) (src : ByteSource.source) : header =
    let
      val () = L.validate lim
      val lr = makeLineReader lim src
      val fh = parseHeader lim lr
    in
      #header fh
    end

  (* ---- Fortran Section Readers ---- *)

  fun readSectionFields (lr : line_reader) (fmt : fortran_fmt) (count : int) (onField : int * string -> unit) : unit =
    if count <= 0 then ()
    else
      let
        val rep = #repeat fmt
        val w = #width fmt
        fun loop (idx : int) : unit =
          if idx >= count then ()
          else
            let
              val line =
                case #nextLine lr () of
                  SOME l => l
                | NONE =>
                    E.fail (E.InvalidFormat,
                      ("HB unexpected EOF while reading Fortran section (read "
                       ^ Int.toString idx ^ " of " ^ Int.toString count ^ " fields)"))
              val lLen = String.size line
              fun takeOnLine (j : int, curIdx : int) : int =
                if curIdx >= count orelse j >= rep then curIdx
                else
                  let
                    val start = j * w
                  in
                    if start >= lLen then
                      E.fail (E.InvalidFormat,
                        ("HB short line in Fortran section at field " ^ Int.toString curIdx))
                    else
                      let
                        val take = Int.min (w, lLen - start)
                        val fld = String.substring (line, start, take)
                      in
                        onField (curIdx, fld);
                        takeOnLine (j + 1, curIdx + 1)
                      end
                  end
              val nextIdx = takeOnLine (0, idx)
            in
              loop nextIdx
            end
      in
        loop 0
      end

  fun readSource (lim : L.t) {expandSymmetry : bool} (src : ByteSource.source)
      : {header : header, mat : DS.t, rhs : DT.t option} =
    let
      val () = L.validate lim
      val lr = makeLineReader lim src
      val fh = parseHeader lim lr
      val h = #header fh
      val nrows = #rows h
      val ncols = #cols h
      val nnz = #nnz h
      val sym = #symmetry h
      val symNeedsExpand =
        expandSymmetry andalso
        (sym = HbSymmetric orelse sym = HbHermitian orelse sym = HbSkew)
      val () =
        if symNeedsExpand then
          ignore (validateNnzInf lim (IntInf.* (IntInf.fromInt 2, IntInf.fromInt nnz)))
        else ()

      (* 1. Read COLPTR (length ncols + 1, 1-based) *)
      val cpArr = Array.array (ncols + 1, 0)
      val maxCp1 = IntInf.+ (IntInf.fromInt nnz, IntInf.fromInt 1)
      val () = readSectionFields lr (#ptrFmt fh) (ncols + 1) (fn (i, fld) =>
        let
          val v = parseSignedIntInf "COLPTR" fld
        in
          if IntInf.< (v, IntInf.fromInt 1) orelse IntInf.> (v, maxCp1) then
            E.fail (E.InvalidFormat,
              ("HB COLPTR[" ^ Int.toString i ^ "] = " ^ IntInf.toString v
               ^ " out of valid 1-based range [1, " ^ IntInf.toString maxCp1 ^ "]"))
          else
            Array.update (cpArr, i, IntInf.toInt (IntInf.- (v, IntInf.fromInt 1)))
        end)
      val () =
        if Array.sub (cpArr, 0) <> 0 then
          E.fail (E.InvalidFormat, ("HB COLPTR[0] must be 1, got " ^ Int.toString (Array.sub (cpArr, 0) + 1)))
        else if Array.sub (cpArr, ncols) <> nnz then
          E.fail (E.InvalidFormat,
            ("HB COLPTR[last] must be nnz + 1 = " ^ Int.toString (nnz + 1)
             ^ ", got " ^ Int.toString (Array.sub (cpArr, ncols) + 1)))
        else ()
      fun checkMono c =
        if c >= ncols then ()
        else if Array.sub (cpArr, c) > Array.sub (cpArr, c + 1) then
          E.fail (E.InvalidFormat, ("HB COLPTR not monotonically non-decreasing at column " ^ Int.toString c))
        else checkMono (c + 1)
      val () = checkMono 0
      val colPtrVec = Array.vector cpArr

      (* 2. Read ROWIND (length nnz, 1-based) *)
      val riArr = Array.array (nnz, 0)
      val () = readSectionFields lr (#indFmt fh) nnz (fn (i, fld) =>
        let
          val v = parseSignedIntInf "ROWIND" fld
        in
          if IntInf.< (v, IntInf.fromInt 1) orelse IntInf.> (v, IntInf.fromInt nrows) then
            E.fail (E.IndexOutOfBounds,
              ("HB ROWIND[" ^ Int.toString i ^ "] = " ^ IntInf.toString v
               ^ " out of range [1, " ^ Int.toString nrows ^ "]"))
          else
            Array.update (riArr, i, IntInf.toInt v - 1)
        end)
      val rowIdxVec = Array.vector riArr

      (* 3. Read VALUES and build CSC / expanded CSR *)
      val cscDyn : DS.t =
        case #valueType h of
          HbPattern =>
            let
              val vals = Vector.tabulate (nnz, fn _ => true)
            in
              DS.pack (M.fromCscWithLimits lim D.bool {
                rows = nrows, cols = ncols, colPtr = colPtrVec, rowIdx = rowIdxVec, values = vals
              })
            end
        | HbReal =>
            let
              val vFmt = case #valFmt fh of SOME f => f | NONE => E.fail (E.InvalidFormat, "missing VALFMT")
              val vArr = RealArray.array (nnz, 0.0)
              val () = readSectionFields lr vFmt nnz (fn (i, fld) =>
                RealArray.update (vArr, i, parseRealField fld))
              val vals = Vector.tabulate (nnz, fn i => RealArray.sub (vArr, i))
            in
              DS.pack (M.fromCscWithLimits lim D.f64 {
                rows = nrows, cols = ncols, colPtr = colPtrVec, rowIdx = rowIdxVec, values = vals
              })
            end
        | HbInteger =>
            let
              val vFmt = case #valFmt fh of SOME f => f | NONE => E.fail (E.InvalidFormat, "missing VALFMT")
              val vArr = Array.array (nnz, Int64.fromInt 0)
              val () = readSectionFields lr vFmt nnz (fn (i, fld) =>
                Array.update (vArr, i, parseInt64Field fld))
              val vals = Array.vector vArr
            in
              DS.pack (M.fromCscWithLimits lim D.i64 {
                rows = nrows, cols = ncols, colPtr = colPtrVec, rowIdx = rowIdxVec, values = vals
              })
            end
        | HbComplex =>
            let
              val vFmt = case #valFmt fh of SOME f => f | NONE => E.fail (E.InvalidFormat, "missing VALFMT")
              val vArr = RealArray.array (2 * nnz, 0.0)
              val () = readSectionFields lr vFmt (2 * nnz) (fn (i, fld) =>
                RealArray.update (vArr, i, parseRealField fld))
              val vals = Vector.tabulate (nnz, fn i =>
                {re = RealArray.sub (vArr, 2 * i), im = RealArray.sub (vArr, 2 * i + 1)})
            in
              DS.pack (M.fromCscWithLimits lim D.c128 {
                rows = nrows, cols = ncols, colPtr = colPtrVec, rowIdx = rowIdxVec, values = vals
              })
            end

      (* Validate skew/hermitian diagonal invariants and optionally expand symmetry *)
      val matDyn : DS.t =
        if sym = HbUnsymmetric orelse sym = HbRectangular then cscDyn
        else
          let
            fun expandOrCheckF64 (a : M.f64) : M.f64 =
              let
                val vals = M.valuesReal a
                val acc = ref ([] : (int * int * real) list)
                fun colLoop c =
                  if c >= ncols then ()
                  else
                    let
                      val s = Vector.sub (colPtrVec, c)
                      val e = Vector.sub (colPtrVec, c + 1)
                      fun step k =
                        if k >= e then ()
                        else
                          let
                            val r = Vector.sub (rowIdxVec, k)
                            val v = RealVector.sub (vals, k)
                            val () =
                              if r < c then
                                E.fail (E.InvalidFormat,
                                  ("HB upper-triangle entry (" ^ Int.toString (r + 1) ^ ", "
                                   ^ Int.toString (c + 1) ^ ") disallowed for symmetric/skew/hermitian matrix"))
                              else if sym = HbSkew andalso r = c andalso not (Real.== (v, 0.0)) then
                                E.fail (E.InvalidFormat, "HB skew-symmetric matrix must have zero diagonal")
                              else ()
                          in
                            if expandSymmetry then
                              (acc := (r, c, v) :: !acc;
                               if r <> c then
                                 acc := (c, r, if sym = HbSkew then ~v else v) :: !acc
                               else ())
                            else ();
                            step (k + 1)
                          end
                    in
                      step s;
                      colLoop (c + 1)
                    end
                val () = colLoop 0
              in
                if expandSymmetry then M.fromTripletsWithLimits lim D.f64 {rows = nrows, cols = ncols, entries = List.rev (!acc)}
                else a
              end

            fun expandOrCheckC128 (a : M.c128) : M.c128 =
              let
                val vals = M.values a
                val acc = ref ([] : (int * int * D.complex128) list)
                fun colLoop c =
                  if c >= ncols then ()
                  else
                    let
                      val s = Vector.sub (colPtrVec, c)
                      val e = Vector.sub (colPtrVec, c + 1)
                      fun step k =
                        if k >= e then ()
                        else
                          let
                            val r = Vector.sub (rowIdxVec, k)
                            val v as {re, im} = Vector.sub (vals, k)
                            val () =
                              if r < c then
                                E.fail (E.InvalidFormat,
                                  ("HB upper-triangle entry (" ^ Int.toString (r + 1) ^ ", "
                                   ^ Int.toString (c + 1) ^ ") disallowed for symmetric/skew/hermitian matrix"))
                              else if sym = HbSkew andalso r = c
                                 andalso (not (Real.== (re, 0.0)) orelse not (Real.== (im, 0.0))) then
                                E.fail (E.InvalidFormat, "HB skew-symmetric matrix must have zero diagonal")
                              else if sym = HbHermitian andalso r = c andalso not (Real.== (im, 0.0)) then
                                E.fail (E.InvalidFormat, "HB hermitian matrix must have real diagonal")
                              else ()
                          in
                            if expandSymmetry then
                              (acc := (r, c, v) :: !acc;
                               if r <> c then
                                 let
                                   val v' =
                                     case sym of
                                       HbSkew => {re = ~re, im = ~im}
                                     | HbHermitian => {re = re, im = ~im}
                                     | _ => v
                                 in
                                   acc := (c, r, v') :: !acc
                                 end
                               else ())
                            else ();
                            step (k + 1)
                          end
                    in
                      step s;
                      colLoop (c + 1)
                    end
                val () = colLoop 0
              in
                if expandSymmetry then M.fromTripletsWithLimits lim D.c128 {rows = nrows, cols = ncols, entries = List.rev (!acc)}
                else a
              end

            fun expandOrCheckI64 (a : M.i64) : M.i64 =
              let
                val vals = M.values a
                val acc = ref ([] : (int * int * Int64.int) list)
                fun colLoop c =
                  if c >= ncols then ()
                  else
                    let
                      val s = Vector.sub (colPtrVec, c)
                      val e = Vector.sub (colPtrVec, c + 1)
                      fun step k =
                        if k >= e then ()
                        else
                          let
                            val r = Vector.sub (rowIdxVec, k)
                            val v = Vector.sub (vals, k)
                            val () =
                              if r < c then
                                E.fail (E.InvalidFormat,
                                  ("HB upper-triangle entry (" ^ Int.toString (r + 1) ^ ", "
                                   ^ Int.toString (c + 1) ^ ") disallowed for symmetric/skew/hermitian matrix"))
                              else if sym = HbSkew andalso r = c andalso v <> Int64.fromInt 0 then
                                E.fail (E.InvalidFormat, "HB skew-symmetric matrix must have zero diagonal")
                              else ()
                          in
                            if expandSymmetry then
                              (acc := (r, c, v) :: !acc;
                               if r <> c then
                                 acc := (c, r, if sym = HbSkew then safeNegI64 v else v) :: !acc
                               else ())
                            else ();
                            step (k + 1)
                          end
                    in
                      step s;
                      colLoop (c + 1)
                    end
                val () = colLoop 0
              in
                if expandSymmetry then M.fromTripletsWithLimits lim D.i64 {rows = nrows, cols = ncols, entries = List.rev (!acc)}
                else a
              end

            fun expandBool (a : M.bool_t) : M.bool_t =
              let
                val acc = ref ([] : (int * int * bool) list)
                fun colLoop c =
                  if c >= ncols then ()
                  else
                    let
                      val s = Vector.sub (colPtrVec, c)
                      val e = Vector.sub (colPtrVec, c + 1)
                      fun step k =
                        if k >= e then ()
                        else
                          let val r = Vector.sub (rowIdxVec, k)
                          in
                            if r < c then
                              E.fail (E.InvalidFormat,
                                ("HB upper-triangle entry (" ^ Int.toString (r + 1) ^ ", "
                                 ^ Int.toString (c + 1) ^ ") disallowed for symmetric/skew/hermitian matrix"))
                            else ();
                            if expandSymmetry then
                              (acc := (r, c, true) :: !acc;
                               if r <> c then acc := (c, r, true) :: !acc else ())
                            else ();
                            step (k + 1)
                          end
                    in
                      step s;
                      colLoop (c + 1)
                    end
                val () = colLoop 0
              in
                if expandSymmetry then
                  M.fromTripletsWithLimits lim D.bool {rows = nrows, cols = ncols, entries = List.rev (!acc)}
                else a
              end
          in
            case cscDyn of
              DS.F64 a => DS.pack (expandOrCheckF64 a)
            | DS.C128 a => DS.pack (expandOrCheckC128 a)
            | DS.I64 a => DS.pack (expandOrCheckI64 a)
            | DS.Bool a => DS.pack (expandBool a)
            | _ => cscDyn
          end

      (* 4. Optional RHS *)
      val rhsOpt : DT.t option =
        if #nrhs h <= 0 then NONE
        else
          let
            val nrhs = #nrhs h
            val rFmt = case #rhsFmt fh of SOME f => f | NONE => E.fail (E.InvalidFormat, "missing RHSFMT")
            val totalElems = nrows * nrhs
            val shp = if nrhs = 1 then [nrows] else [nrows, nrhs]
          in
            case #valueType h of
              HbComplex =>
                let
                  val arr = RealArray.array (2 * totalElems, 0.0)
                  val () = readSectionFields lr rFmt (2 * totalElems) (fn (i, fld) =>
                    RealArray.update (arr, i, parseRealField fld))
                  (* HB RHS is column-major [nrows, nrhs] *)
                  val ten =
                    if nrhs = 1 then
                      let
                        val v = Vector.tabulate (nrows, fn i =>
                          {re = RealArray.sub (arr, 2 * i), im = RealArray.sub (arr, 2 * i + 1)})
                      in
                        T.fromVector D.c128 ([nrows], v)
                      end
                    else
                      let
                        val v = Vector.tabulate (totalElems, fn idx =>
                          let
                            val r = idx div nrhs
                            val c = idx mod nrhs
                            val srcIdx = c * nrows + r
                          in
                            {re = RealArray.sub (arr, 2 * srcIdx), im = RealArray.sub (arr, 2 * srcIdx + 1)}
                          end)
                      in
                        T.fromVector D.c128 (shp, v)
                      end
                in
                  SOME (DT.pack ten)
                end
            | HbInteger =>
                let
                  val arr = Array.array (totalElems, Int64.fromInt 0)
                  val () = readSectionFields lr rFmt totalElems (fn (i, fld) =>
                    Array.update (arr, i, parseInt64Field fld))
                  val v =
                    if nrhs = 1 then Array.vector arr
                    else Vector.tabulate (totalElems, fn idx =>
                      let
                        val r = idx div nrhs
                        val c = idx mod nrhs
                      in
                        Array.sub (arr, c * nrows + r)
                      end)
                in
                  SOME (DT.pack (T.fromVector D.i64 (shp, v)))
                end
            | _ =>
                let
                  val arr = RealArray.array (totalElems, 0.0)
                  val () = readSectionFields lr rFmt totalElems (fn (i, fld) =>
                    RealArray.update (arr, i, parseRealField fld))
                  val ten =
                    if nrhs = 1 then
                      T.fromRealVector ([nrows], RealArray.vector arr)
                    else
                      let
                        val v = Vector.tabulate (totalElems, fn idx =>
                          let
                            val r = idx div nrhs
                            val c = idx mod nrhs
                          in
                            RealArray.sub (arr, c * nrows + r)
                          end)
                      in
                        T.fromVector D.f64 (shp, v)
                      end
                in
                  SOME (DT.pack ten)
                end
          end
    in
      {header = h, mat = matDyn, rhs = rhsOpt}
    end

  fun readFile (lim : L.t) (opts : {expandSymmetry : bool}) (path : string)
      : {header : header, mat : DS.t, rhs : DT.t option} =
    let
      val src = ByteSource.fromFile path
    in
      (readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  (* ---- Public `writeSink` & `writeFile` ---- *)

  fun padLeft (w : int, s : string) : string =
    let val k = w - String.size s
    in if k <= 0 then s else CharVector.tabulate (k, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val k = w - String.size s
    in
      if k <= 0 then String.substring (s, 0, w)
      else s ^ CharVector.tabulate (k, fn _ => #" ")
    end

  fun fmtInt (w : int) (x : int) : string =
    let val s = String.map (fn #"~" => #"-" | c => c) (Int.toString x)
    in padLeft (w, s) end

  fun fmtInt64 (w : int) (x : Int64.int) : string =
    let val s = String.map (fn #"~" => #"-" | c => c) (Int64.toString x)
    in padLeft (w, s) end

  fun fmtReal26 (x : real) : string =
    if not (Real.isFinite x) then
      E.fail (E.NonFiniteInput, "cannot write non-finite real value in HB output")
    else
      let
        val raw = Real.fmt (StringCvt.SCI (SOME 18)) x
        val s = String.map (fn #"~" => #"-" | c => c) raw
      in
        padLeft (26, s)
      end

  fun writeLinesPerCount (sink : ByteSink.sink, perLine : int, count : int, fmtItem : int -> string) : unit =
    let
      fun loop i =
        if i >= count then ()
        else
          (ByteSink.writeString (sink, fmtItem i);
           if ((i + 1) mod perLine = 0) orelse (i + 1 = count) then
             ByteSink.writeString (sink, "\n")
           else ();
           loop (i + 1))
    in
      loop 0
    end

  fun ceilDiv (a : int, b : int) : int =
    if a <= 0 then 0 else (a + b - 1) div b

  fun writeSink {title : string, key : string, symmetry : hb_symmetry}
                (sink : ByteSink.sink, dyn : DS.t, rhsOpt : DT.t option) : unit =
    let
      val dtId = DS.dtypeId dyn
      val (nrows, ncols) = DS.shape dyn
      val isSymMode =
        symmetry = HbSymmetric orelse symmetry = HbHermitian orelse symmetry = HbSkew
      val () =
        if symmetry <> HbRectangular andalso nrows <> ncols then
          E.fail (E.NotSquare, "HB symmetry other than HbRectangular requires square matrix")
        else ()
      val (valChar, isPattern, isComplex, isInt) =
        if D.isFloat dtId then (#"R", false, false, false)
        else if D.isComplex dtId then (#"C", false, true, false)
        else if D.isBool dtId then (#"P", true, false, false)
        else if D.isInt dtId then (#"I", false, false, true)
        else E.fail (E.InvalidDtype, ("HB format does not support dtype " ^ D.idName dtId))
      val () =
        if symmetry = HbHermitian andalso not isComplex then
          E.fail (E.InvalidOption, "HB Hermitian symmetry requires complex matrix")
        else if symmetry = HbSkew andalso isPattern then
          E.fail (E.InvalidOption, "HB skew-symmetric matrix cannot use pattern dtype")
        else ()
      val symChar =
        case symmetry of
          HbUnsymmetric => #"U"
        | HbSymmetric => #"S"
        | HbHermitian => #"H"
        | HbSkew => #"Z"
        | HbRectangular => #"R"
      val mxtype = String.implode [valChar, symChar, #"A"]

      (* Prepare CSC matrix (filtering to lower triangle if symmetric/hermitian/skew) *)
      val (colPtrVec, rowIdxVec, emitValAt : int -> string, nnzOut : int, valFieldsPerItem : int) =
        if isComplex then
          let
            val a0 = M.toCsc (DS.unpackExn D.c128 (DS.cast D.C128 dyn))
            val vals0 = M.values a0
            val () = Vector.app (fn {re, im} =>
              if Real.isFinite re andalso Real.isFinite im then ()
              else E.fail (E.NonFiniteInput, "cannot write non-finite complex value in HB output")) vals0
            val () =
              case symmetry of
                HbSymmetric => if M.isSymmetric {tol = 0.0} a0 then () else E.fail (E.NotSymmetric, "matrix is not symmetric")
              | HbHermitian => if M.isHermitian {tol = 0.0} a0 then () else E.fail (E.NotHermitian, "matrix is not Hermitian")
              | HbSkew =>
                  let
                    val cp = M.colPtr a0
                    val ri = M.rowIdx a0
                    fun chkC c =
                      if c >= ncols then ()
                      else
                        let
                          val s = Vector.sub (cp, c)
                          val e = Vector.sub (cp, c + 1)
                          fun chkK k =
                            if k >= e then ()
                            else
                              let
                                val r = Vector.sub (ri, k)
                                val {re, im} = Vector.sub (vals0, k)
                              in
                                if r = c then
                                  if Real.== (re, 0.0) andalso Real.== (im, 0.0) then ()
                                  else E.fail (E.NotSymmetric, "skew-symmetric matrix has non-zero diagonal")
                                else
                                  let val {re = ret, im = imt} = M.sub (a0, c, r)
                                  in
                                    if Real.== (re + ret, 0.0) andalso Real.== (im + imt, 0.0) then ()
                                    else E.fail (E.NotSymmetric, "matrix is not skew-symmetric")
                                  end;
                                chkK (k + 1)
                              end
                        in
                          chkK s; chkC (c + 1)
                        end
                  in
                    chkC 0
                  end
              | _ => ()
            val a =
              if not isSymMode then a0
              else M.toCsc (M.tril (if symmetry = HbSkew then ~1 else 0) a0)
            val vals = M.values a
          in
            (M.colPtr a, M.rowIdx a,
             fn k => let val {re, im} = Vector.sub (vals, k) in fmtReal26 re ^ fmtReal26 im end,
             M.nnz a, 2)
          end
        else if isPattern then
          let
            val a0 = M.toCsc (DS.unpackExn D.bool dyn)
            val () =
              if symmetry = HbSymmetric andalso not (M.isStructurallySymmetric a0) then
                E.fail (E.NotSymmetric, "pattern matrix is not structurally symmetric")
              else ()
            val a = if not isSymMode then a0 else M.toCsc (M.tril 0 a0)
          in
            (M.colPtr a, M.rowIdx a, fn _ => "", M.nnz a, 0)
          end
        else if isInt then
          let
            val () =
              case dyn of
                DS.IntInf mz =>
                  let
                    val cscZ = M.toCsc mz
                    val vs = M.values cscZ
                  in
                    Vector.app (fn z =>
                      if IntInf.< (z, S.minI64Inf) orelse IntInf.> (z, S.maxI64Inf) then
                        E.fail (E.LimitExceeded, "HB integer entry overflows 64-bit signed range")
                      else ()) vs
                  end
              | DS.U64 mu =>
                  let
                    val cscU = M.toCsc mu
                    val vs = M.values cscU
                  in
                    Vector.app (fn w =>
                      if Word64.> (w, S.maxI64W64) then
                        E.fail (E.LimitExceeded, "HB integer entry overflows 64-bit signed range")
                      else ()) vs
                  end
              | _ => ()
            val a0 =
              M.toCsc (DS.unpackExn D.i64 (DS.cast D.I64 dyn))
              handle Overflow =>
                E.fail (E.LimitExceeded, "HB integer entry overflows 64-bit signed range")
            val () =
              case symmetry of
                HbSymmetric => if M.isSymmetric {tol = 0.0} a0 then () else E.fail (E.NotSymmetric, "matrix is not symmetric")
              | HbSkew =>
                  let
                    val cp = M.colPtr a0
                    val ri = M.rowIdx a0
                    val vs = M.values a0
                    fun chkC c =
                      if c >= ncols then ()
                      else
                        let
                          val s = Vector.sub (cp, c)
                          val e = Vector.sub (cp, c + 1)
                          fun chkK k =
                            if k >= e then ()
                            else
                              let val r = Vector.sub (ri, k); val v = Vector.sub (vs, k)
                              in
                                if r = c then
                                  if v = Int64.fromInt 0 then ()
                                  else E.fail (E.NotSymmetric, "skew-symmetric matrix has non-zero diagonal")
                                else if IntInf.+ (Int64.toLarge v, Int64.toLarge (M.sub (a0, c, r))) = IntInf.fromInt 0 then ()
                                else E.fail (E.NotSymmetric, "matrix is not skew-symmetric");
                                chkK (k + 1)
                              end
                        in
                          chkK s; chkC (c + 1)
                        end
                  in
                    chkC 0
                  end
              | _ => ()
            val a = if not isSymMode then a0 else M.toCsc (M.tril (if symmetry = HbSkew then ~1 else 0) a0)
            val vals = M.values a
          in
            (M.colPtr a, M.rowIdx a, fn k => fmtInt64 20 (Vector.sub (vals, k)), M.nnz a, 1)
          end
        else
          let
            val a0 = M.toCsc (DS.unpackExn D.f64 (DS.cast D.F64 dyn))
            val vals0 = M.valuesReal a0
            val () = checkFiniteRealVec vals0
            val () =
              case symmetry of
                HbSymmetric => if M.isSymmetric {tol = 0.0} a0 then () else E.fail (E.NotSymmetric, "matrix is not symmetric")
              | HbSkew =>
                  let
                    val cp = M.colPtr a0
                    val ri = M.rowIdx a0
                    fun chkC c =
                      if c >= ncols then ()
                      else
                        let
                          val s = Vector.sub (cp, c)
                          val e = Vector.sub (cp, c + 1)
                          fun chkK k =
                            if k >= e then ()
                            else
                              let val r = Vector.sub (ri, k); val v = RealVector.sub (vals0, k)
                              in
                                if r = c then
                                  if Real.== (v, 0.0) then ()
                                  else E.fail (E.NotSymmetric, "skew-symmetric matrix has non-zero diagonal")
                                else if Real.== (v + M.sub (a0, c, r), 0.0) then ()
                                else E.fail (E.NotSymmetric, "matrix is not skew-symmetric");
                                chkK (k + 1)
                              end
                        in
                          chkK s; chkC (c + 1)
                        end
                  in
                    chkC 0
                  end
              | _ => ()
            val a = if not isSymMode then a0 else M.toCsc (M.tril (if symmetry = HbSkew then ~1 else 0) a0)
            val vals = M.valuesReal a
          in
            (M.colPtr a, M.rowIdx a, fn k => fmtReal26 (RealVector.sub (vals, k)), M.nnz a, 1)
          end

      (* Prepare optional RHS *)
      val (nrhs, rhsFieldsPerLine, rhsFmtStr, writeRhsData) =
        case rhsOpt of
          NONE => (0, 3, "", fn () => ())
        | SOME rhsDyn =>
            let
              val rShp = DT.shape rhsDyn
              val ncRhs =
                case rShp of
                  [r] =>
                    if r <> nrows then E.fail (E.DimensionMismatch, "HB RHS row count mismatch")
                    else 1
                | [r, c] =>
                    if r <> nrows then E.fail (E.DimensionMismatch, "HB RHS row count mismatch")
                    else c
                | _ => E.fail (E.DimensionMismatch, "HB RHS tensor must be 1-D [rows] or 2-D [rows, nrhs]")
              val totalRhs = nrows * ncRhs
            in
              if ncRhs = 0 then (0, 3, "", fn () => ())
              else if isComplex then
                let
                  val rt = DT.unpackExn D.c128 (DT.cast D.C128 rhsDyn)
                           handle TensorError.TensorError {message, ...} => E.fail (E.InvalidDtype, message)
                  val rv = T.toVector (T.contiguous rt)
                  val () = Vector.app (fn {re, im} =>
                    if Real.isFinite re andalso Real.isFinite im then ()
                    else E.fail (E.NonFiniteInput, "cannot write non-finite complex value in HB RHS")) rv
                  fun emit () =
                    writeLinesPerCount (sink, 1, totalRhs, fn idx =>
                      let
                        val (r, c) = if ncRhs = 1 then (idx, 0) else (idx mod nrows, idx div nrows)
                        val {re, im} = Vector.sub (rv, r * ncRhs + c)
                      in
                        fmtReal26 re ^ fmtReal26 im
                      end)
                in
                  (ncRhs, 2, "(2E26.18)", emit)
                end
              else if isInt then
                let
                  val () =
                    case rhsDyn of
                      DT.IntInf tz =>
                        Vector.app (fn z =>
                          if IntInf.< (z, S.minI64Inf) orelse IntInf.> (z, S.maxI64Inf) then
                            E.fail (E.LimitExceeded, "HB RHS integer entry overflows 64-bit signed range")
                          else ()) (T.toVector (T.contiguous tz))
                    | DT.U64 tu =>
                        Vector.app (fn w =>
                          if Word64.> (w, S.maxI64W64) then
                            E.fail (E.LimitExceeded, "HB RHS integer entry overflows 64-bit signed range")
                          else ()) (T.toVector (T.contiguous tu))
                    | _ => ()
                  val rt =
                    (DT.unpackExn D.i64 (DT.cast D.I64 rhsDyn)
                     handle Overflow =>
                       E.fail (E.LimitExceeded, "HB RHS integer entry overflows 64-bit signed range"))
                    handle TensorError.TensorError {message, ...} => E.fail (E.InvalidDtype, message)
                  val rv = T.toVector (T.contiguous rt)
                  fun emit () =
                    writeLinesPerCount (sink, 4, totalRhs, fn idx =>
                      let
                        val (r, c) = if ncRhs = 1 then (idx, 0) else (idx mod nrows, idx div nrows)
                      in
                        fmtInt64 20 (Vector.sub (rv, r * ncRhs + c))
                      end)
                in
                  (ncRhs, 4, "(4I20)", emit)
                end
              else
                let
                  val rt = DT.unpackExn D.f64 (DT.cast D.F64 rhsDyn)
                           handle TensorError.TensorError {message, ...} => E.fail (E.InvalidDtype, message)
                  val rv = T.toRealVector (T.contiguous rt)
                  val () = checkFiniteRealVec rv
                  fun emit () =
                    writeLinesPerCount (sink, 3, totalRhs, fn idx =>
                      let
                        val (r, c) = if ncRhs = 1 then (idx, 0) else (idx mod nrows, idx div nrows)
                      in
                        fmtReal26 (RealVector.sub (rv, r * ncRhs + c))
                      end)
                in
                  (ncRhs, 3, "(3E26.18)", emit)
                end
            end

      val ptrCrd = ceilDiv (ncols + 1, 8)
      val indCrd = ceilDiv (nnzOut, 8)
      val (valPerLine, valFmtStr) =
        if isPattern then (1, if nrhs > 0 then "(3E26.18)" else "")
        else if isComplex then (1, "(2E26.18)")
        else if isInt then (4, "(4I20)")
        else (3, "(3E26.18)")
      val valCrd =
        if isPattern then 0
        else ceilDiv (nnzOut, valPerLine)
      val rhsCrd =
        if nrhs <= 0 then 0
        else
          let
            val nLines =
              if isComplex then ceilDiv (nrows * nrhs, 1)
              else ceilDiv (nrows * nrhs, rhsFieldsPerLine)
          in
            1 + nLines
          end
      val totCrd = ptrCrd + indCrd + valCrd + rhsCrd

      (* Line 1: Title (72) + Key (8) - sanitize newlines to prevent header corruption *)
      val cleanTitle = String.map (fn #"\n" => #" " | #"\r" => #" " | c => c) title
      val cleanKey = String.map (fn #"\n" => #" " | #"\r" => #" " | c => c) key
      val () = ByteSink.writeString (sink, padRight (72, cleanTitle) ^ padRight (8, cleanKey) ^ "\n")
      (* Line 2: 5I14 *)
      val () = ByteSink.writeString (sink,
        fmtInt 14 totCrd ^ fmtInt 14 ptrCrd ^ fmtInt 14 indCrd ^ fmtInt 14 valCrd ^ fmtInt 14 rhsCrd ^ "\n")
      (* Line 3: A3, 11X, 4I14 *)
      val () = ByteSink.writeString (sink,
        mxtype ^ "           " ^ fmtInt 14 nrows ^ fmtInt 14 ncols ^ fmtInt 14 nnzOut ^ fmtInt 14 0 ^ "\n")
      (* Line 4: 2A16, 2A20 *)
      val () = ByteSink.writeString (sink,
        padRight (16, "(8I10)") ^ padRight (16, "(8I10)") ^ padRight (20, valFmtStr) ^ padRight (20, rhsFmtStr) ^ "\n")
      (* Line 5 (optional): A3, 11X, 2I14 *)
      val () =
        if rhsCrd > 0 then
          ByteSink.writeString (sink,
            "F  " ^ "           " ^ fmtInt 14 nrhs ^ fmtInt 14 0 ^ "\n")
        else ()

      (* Body sections *)
      val () = writeLinesPerCount (sink, 8, ncols + 1, fn i => fmtInt 10 (Vector.sub (colPtrVec, i) + 1))
      val () = writeLinesPerCount (sink, 8, nnzOut, fn i => fmtInt 10 (Vector.sub (rowIdxVec, i) + 1))
      val () =
        if isPattern then ()
        else writeLinesPerCount (sink, valPerLine, nnzOut, emitValAt)
    in
      writeRhsData ()
    end

  fun writeFile (opts : {title : string, key : string, symmetry : hb_symmetry})
                (path : string, dyn : DS.t, rhsOpt : DT.t option) : unit =
    FileIo.withAtomicFile path (fn sink => writeSink opts (sink, dyn, rhsOpt))
end
