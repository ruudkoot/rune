(* Constant-memory O(1) streaming FITS 4.0 reader and writer over
   `ByteSource.source` and `ByteSink.sink`, supporting huge multi-GB images,
   tile-compressed `ZIMAGE` streams, and multi-million-row `BINTABLE` catalogs
   within a fixed heap budget.

   Implements: FITS_STREAM *)
structure FitsStream :> FITS_STREAM =
struct
  val blockBytes = 2880
  val cardBytes = 80
  val cardsPerBlock = 36

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun intInfFitsInt (n : IntInf.int) : bool =
    let
      val loOk = case Int.minInt of NONE => true | SOME m => IntInf.<= (Int.toLarge m, n)
      val hiOk = case Int.maxInt of NONE => true | SOME m => IntInf.<= (n, Int.toLarge m)
    in
      loOk andalso hiOk
    end

  fun trimSpaces s =
    Ascii.trimWith (fn c => c = #" ") s

  fun padSpaces n =
    if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")

  fun padRightSpaces (w, s) =
    let val n = String.size s in if n >= w then s else s ^ padSpaces (w - n) end

  fun padLeftSpaces (w, s) =
    let val n = String.size s in if n >= w then s else padSpaces (w - n) ^ s end

  fun smlNumToFits s =
    String.map (fn #"~" => #"-" | #"e" => #"E" | c => c) s

  fun parseFitsIntInf s =
    let
      val t = trimSpaces s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if start >= n then NONE
          else
            let
              fun loop (i, acc : IntInf.int) =
                if i >= n then SOME (if neg then IntInf.~ acc else acc)
                else
                  let
                    val c = String.sub (t, i)
                  in
                    if c >= #"0" andalso c <= #"9" then
                      loop (i + 1, IntInf.+ (IntInf.* (acc, 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
                    else NONE
                  end
            in
              loop (start, 0)
            end
        end
    end

  fun parseFitsReal s =
    let
      val t = trimSpaces s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          fun isDig c = c >= #"0" andalso c <= #"9"
          fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
          val (neg, i0) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i1 = scanDigs i0
          val intDigs = i1 - i0
          val (hasDot, i2, fracDigs) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigs (i1 + 1) in (true, j, j - (i1 + 1)) end
            else (false, i1, 0)
        in
          if intDigs = 0 andalso fracDigs = 0 then NONE
          else
            let
              val intPart = if intDigs = 0 then "0" else String.substring (t, i0, intDigs)
              val fracPart =
                if hasDot then
                  if fracDigs = 0 then ".0" else "." ^ String.substring (t, i1 + 1, fracDigs)
                else ""
              val expOpt =
                if i2 = n then SOME ""
                else
                  let val ec = String.sub (t, i2) in
                    if ec = #"e" orelse ec = #"E" orelse ec = #"d" orelse ec = #"D" then
                      let
                        val (eNeg, e0) =
                          if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"-" then (true, i2 + 2)
                          else if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"+" then (false, i2 + 2)
                          else (false, i2 + 1)
                        val e1 = scanDigs e0
                      in
                        if e1 > e0 andalso e1 = n then
                          SOME ("e" ^ (if eNeg then "~" else "") ^ String.substring (t, e0, e1 - e0))
                        else NONE
                      end
                    else NONE
                  end
            in
              case expOpt of
                NONE => NONE
              | SOME expPart =>
                  let
                    val sml = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
                  in
                    case Real.fromString sml of
                      SOME r => if Real.isFinite r then SOME r else NONE
                    | NONE => NONE
                  end
            end
        end
    end

  (* ---- Streaming Reader ---- *)

  type reader = {
    origSrc : ByteSource.source,
    readSrc : ByteSource.source,
    ownReadSrc : bool,
    opts : Fits.read_options,
    summaries : Fits.hdu_summary vector,
    closed : bool ref
  }

  fun resolveStreamSource (opts : Fits.read_options) (src : ByteSource.source) : ByteSource.source * bool =
    let
      val ctx = "FitsStream.openReader"
      val lim = #limits opts
      val () = AstroLimits.validate lim
      val sz = ByteSource.size src
    in
      if not (#autoGunzip opts) orelse sz < IntInf.fromInt 2 then (src, false)
      else
        let
          val magic = ByteSource.readExact (src, 0, 2)
        in
          if Word8Vector.sub (magic, 0) = 0wx1F andalso Word8Vector.sub (magic, 1) = 0wx8B then
            let
              val maxFile = #maxFileBytes lim
              val maxFileInt =
                if intInfFitsInt maxFile then IntInf.toInt maxFile
                else valOf Int.maxInt
              val buf = ByteBuf.newBounded {initial = 4096, maxBytes = maxFileInt}
              val inf = Gzip.newInflater {maxOutput = SOME maxFile}
              val chunkMax : IntInf.int = 65536
              fun pump (pos : IntInf.int) =
                if pos >= sz then ()
                else
                  let
                    val rem = IntInf.- (sz, pos)
                    val take = IntInf.toInt (if rem < chunkMax then rem else chunkMax)
                    val chunk = ByteSource.readExact (src, pos, take)
                    val {consumed, ...} =
                      Gzip.inflateInto (inf, Word8VectorSlice.full chunk, fn outSl =>
                        ByteBuf.pushSlice (buf, outSl))
                  in
                    if consumed = 0 andalso take > 0 then ()
                    else pump (IntInf.+ (pos, IntInf.fromInt consumed))
                  end
            in
              (pump 0;
               Gzip.finishInflate inf;
               (ByteSource.fromBytes (ByteBuf.toVector buf), true))
              handle Deflate.CompressError {code, message, ...} =>
                if code = "OUTPUT-LIMIT" then
                  fail (AstroError.LimitExceeded, ctx, "gzipped FITS exceeds limits.maxFileBytes")
                else
                  fail (AstroError.FormatError, ctx, "invalid gzip FITS stream: " ^ message)
                   | ByteBuf.CapacityExceeded =>
                fail (AstroError.LimitExceeded, ctx, "gzipped FITS exceeds limits.maxFileBytes")
            end
          else
            (src, false)
        end
    end

  fun openReader (opts : Fits.read_options) (src : ByteSource.source) : reader =
    let
      val (readSrc, ownReadSrc) = resolveStreamSource opts src
      val noGunzipOpts : Fits.read_options = {
        limits = #limits opts,
        strict = #strict opts,
        verifyChecksums = #verifyChecksums opts,
        autoGunzip = false,
        decompressTiles = #decompressTiles opts
      }
      val summaries = Fits.inspectSource noGunzipOpts readSrc
    in
      {
        origSrc = src,
        readSrc = readSrc,
        ownReadSrc = ownReadSrc,
        opts = opts,
        summaries = summaries,
        closed = ref false
      }
    end

  fun checkOpenReader (ctx : string, r : reader) : unit =
    if !(#closed r) then fail (AstroError.IoError, ctx, "streaming reader is closed") else ()

  fun hduCount (r : reader) : int = Vector.length (#summaries r)

  fun hduSummary (r : reader, idx : int) : Fits.hdu_summary =
    if idx < 0 orelse idx >= Vector.length (#summaries r) then
      fail (AstroError.OutOfRange, "FitsStream.hduSummary", "HDU index out of range")
    else
      Vector.sub (#summaries r, idx)

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else (
      #closed r := true;
      if #ownReadSrc r then ByteSource.close (#readSrc r) else ();
      ByteSource.close (#origSrc r)
    )

  (* ---- Shared Table/ZIMAGE Header Helpers ---- *)

  fun requireInt (ctx : string, hdr : Fits.header, key : string) : int =
    case Fits.getInt (hdr, key) of
      SOME n => n
    | NONE => fail (AstroError.FormatError, ctx, "missing or invalid integer keyword " ^ key)

  fun requireIntInf (ctx : string, hdr : Fits.header, key : string) : IntInf.int =
    case Fits.getCard (hdr, key) of
      SOME (Fits.ValInt n, _) => n
    | _ => fail (AstroError.FormatError, ctx, "missing or invalid integer keyword " ^ key)

  fun scalingFromHeader (hdr : Fits.header) : FitsArray.scaling =
    let
      val ctx = "FitsStream.scalingFromHeader"
      val bscale = getOpt (Fits.getReal (hdr, "BSCALE"), 1.0)
      val bzero = getOpt (Fits.getReal (hdr, "BZERO"), 0.0)
      val () =
        if not (Real.isFinite bscale) orelse not (Real.isFinite bzero) then
          fail (AstroError.FormatError, ctx, "non-finite BSCALE or BZERO in FITS header")
        else ()
    in
      {
        bscale = bscale,
        bzero = bzero,
        blank = Fits.getInt64 (hdr, "BLANK")
      }
    end

  fun binElemByteSize (ct : FitsTable.col_type) : int =
    case ct of
      FitsTable.ColLogical => 1
    | FitsTable.ColBit => 1
    | FitsTable.ColByte => 1
    | FitsTable.ColInt16 => 2
    | FitsTable.ColInt32 => 4
    | FitsTable.ColInt64 => 8
    | FitsTable.ColAscii => 1
    | FitsTable.ColFloat32 => 4
    | FitsTable.ColFloat64 => 8
    | FitsTable.ColComplex32 => 8
    | FitsTable.ColComplex64 => 16

  fun binFieldByteSizeInf (ct : FitsTable.col_type, rep : FitsTable.repeat) : IntInf.int =
    case rep of
      FitsTable.Fixed r =>
        if ct = FitsTable.ColBit then IntInf.div (IntInf.+ (IntInf.fromInt r, 7), 8)
        else IntInf.* (IntInf.fromInt r, IntInf.fromInt (binElemByteSize ct))
    | FitsTable.VarArray32 _ => 8
    | FitsTable.VarArray64 _ => 16

  fun binFieldByteSize (ct : FitsTable.col_type, rep : FitsTable.repeat) : int =
    IntInf.toInt (binFieldByteSizeInf (ct, rep))

  fun parseTdim (ctx : string, s : string) : int list =
    let
      val t = trimSpaces s
      val n = String.size t
    in
      if n < 3 orelse String.sub (t, 0) <> #"(" orelse String.sub (t, n - 1) <> #")" then
        fail (AstroError.FormatError, ctx, "invalid TDIM format: " ^ t)
      else
        let
          val inner = String.substring (t, 1, n - 2)
        in
          List.map (fn p =>
            case parseFitsIntInf p of
              SOME d =>
                if d <= 0 orelse not (intInfFitsInt d) then
                  fail (AstroError.FormatError, ctx, "invalid TDIM dimension")
                else IntInf.toInt d
            | NONE => fail (AstroError.FormatError, ctx, "non-integer TDIM dimension"))
            (String.fields (fn c => c = #",") inner)
        end
    end

  fun readBinTableMeta (ctx : string, lim : AstroLimits.t, hdr : Fits.header) =
    let
      val rowBytesInf = requireIntInf (ctx, hdr, "NAXIS1")
      val () =
        if rowBytesInf < 0 then
          fail (AstroError.FormatError, ctx, "negative NAXIS1")
        else if not (intInfFitsInt rowBytesInf) then
          fail (AstroError.LimitExceeded, ctx, "NAXIS1 overflows Int.int")
        else ()
      val rowBytes = IntInf.toInt rowBytesInf
      val nrowsInf = requireIntInf (ctx, hdr, "NAXIS2")
      val () =
        if nrowsInf < 0 then
          fail (AstroError.FormatError, ctx, "negative NAXIS2")
        else if not (intInfFitsInt nrowsInf) then
          fail (AstroError.LimitExceeded, ctx, "NAXIS2 overflows Int.int")
        else ()
      val nrows = IntInf.toInt nrowsInf
      val tfields = requireInt (ctx, hdr, "TFIELDS")
      val () =
        if tfields < 0 then fail (AstroError.FormatError, ctx, "negative TFIELDS")
        else if tfields > #maxTableCols lim then
          fail (AstroError.LimitExceeded, ctx, "TFIELDS exceeds limits.maxTableCols")
        else ()
      val pcount =
        case Fits.getCard (hdr, "PCOUNT") of
          NONE => 0
        | SOME (Fits.ValInt n, _) => n
        | _ => fail (AstroError.FormatError, ctx, "invalid PCOUNT")
      val mainBytes = IntInf.* (rowBytesInf, nrowsInf)
      val theap =
        case Fits.getCard (hdr, "THEAP") of
          NONE => mainBytes
        | SOME (Fits.ValInt n, _) => n
        | _ => fail (AstroError.FormatError, ctx, "invalid THEAP")
      val () =
        if theap < mainBytes then fail (AstroError.FormatError, ctx, "THEAP precedes main table end")
        else ()
      val gap = IntInf.- (theap, mainBytes)
      val () =
        if gap > pcount then fail (AstroError.FormatError, ctx, "THEAP exceeds PCOUNT")
        else ()
      val heapBytes = IntInf.- (pcount, gap)
      fun buildSpecs (k, acc, offAccInf : IntInf.int) =
        if k > tfields then (List.rev acc, offAccInf)
        else
          let
            val ks = Int.toString k
            val tformStr =
              case Fits.getString (hdr, "TFORM" ^ ks) of
                SOME s => s
              | NONE => fail (AstroError.FormatError, ctx, "missing TFORM" ^ ks)
            val (ct, rep) = FitsTable.parseTform tformStr
            val fszInf = binFieldByteSizeInf (ct, rep)
            val sp : FitsTable.column_spec = {
              name = getOpt (Fits.getString (hdr, "TTYPE" ^ ks), "COL" ^ ks),
              colType = ct,
              repeat = rep,
              tdim = Option.map (fn s => parseTdim (ctx, s)) (Fits.getString (hdr, "TDIM" ^ ks)),
              unit = Fits.getString (hdr, "TUNIT" ^ ks),
              tscale = Fits.getReal (hdr, "TSCAL" ^ ks),
              tzero = Fits.getReal (hdr, "TZERO" ^ ks),
              tnull = Fits.getInt64 (hdr, "TNULL" ^ ks),
              tdisp = Fits.getString (hdr, "TDISP" ^ ks),
              comment = NONE
            }
            val offInt =
              if offAccInf <= rowBytesInf then IntInf.toInt offAccInf
              else fail (AstroError.FormatError, ctx, "BINTABLE TFORM sizes exceed NAXIS1")
          in
            buildSpecs (k + 1, (sp, offInt) :: acc, IntInf.+ (offAccInf, fszInf))
          end
      val (colSpecsWithOff, expectedRowBytesInf) = buildSpecs (1, [], 0)
      val () =
        if expectedRowBytesInf <> rowBytesInf then
          fail (AstroError.FormatError, ctx, "BINTABLE NAXIS1 mismatch")
        else ()
    in
      {
        rowBytes = rowBytes,
        nrows = nrows,
        theap = theap,
        heapBytes = heapBytes,
        cols = colSpecsWithOff
      }
    end

  fun decodeBinCellSlice (ct : FitsTable.col_type, count : int, bytes : Word8Vector.vector, off : int) : FitsTable.cell =
    case ct of
      FitsTable.ColLogical =>
        if count = 1 andalso Word8Vector.sub (bytes, off) = 0w0 then FitsTable.NullCell
        else FitsTable.LogicalCell (Vector.tabulate (count, fn k =>
          Word8Vector.sub (bytes, off + k) = Word8.fromInt (Char.ord #"T")))
    | FitsTable.ColBit =>
        FitsTable.BitCell (Vector.tabulate (count, fn k =>
          let
            val b = Word8.toInt (Word8Vector.sub (bytes, off + k div 8))
            val mask = Int.fromLarge (IntInf.<< (1, Word.fromInt (7 - (k mod 8))))
          in
            (b div mask) mod 2 = 1
          end))
    | FitsTable.ColByte =>
        FitsTable.ByteCell (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME count)))
    | FitsTable.ColInt16 =>
        FitsTable.Int16Cell (Vector.tabulate (count, fn k => Binary.getI16BE (bytes, off + k * 2)))
    | FitsTable.ColInt32 =>
        FitsTable.Int32Cell (Vector.tabulate (count, fn k => Binary.getI32BE (bytes, off + k * 4)))
    | FitsTable.ColInt64 =>
        FitsTable.Int64Cell (Vector.tabulate (count, fn k => Int64.fromLarge (Binary.getI64BE (bytes, off + k * 8))))
    | FitsTable.ColAscii =>
        FitsTable.AsciiCell (Byte.unpackStringVec (Word8VectorSlice.slice (bytes, off, SOME count)))
    | FitsTable.ColFloat32 =>
        FitsTable.Float32Cell (Vector.tabulate (count, fn k => BinaryFloat.getF32BE (bytes, off + k * 4)))
    | FitsTable.ColFloat64 =>
        FitsTable.Float64Cell (Vector.tabulate (count, fn k => BinaryFloat.getF64BE (bytes, off + k * 8)))
    | FitsTable.ColComplex32 =>
        FitsTable.Complex32Cell (Vector.tabulate (count, fn k =>
          Complex.rect (BinaryFloat.getF32BE (bytes, off + k * 8), BinaryFloat.getF32BE (bytes, off + k * 8 + 4))))
    | FitsTable.ColComplex64 =>
        FitsTable.Complex64Cell (Vector.tabulate (count, fn k =>
          Complex.rect (BinaryFloat.getF64BE (bytes, off + k * 16), BinaryFloat.getF64BE (bytes, off + k * 16 + 8))))

  fun readVlaSlice (ctx : string, lim : AstroLimits.t, src : ByteSource.source, heapBase : IntInf.int, heapSize : IntInf.int, ct : FitsTable.col_type, countInf : IntInf.int, offInf : IntInf.int) : FitsTable.cell =
    if countInf = 0 then decodeBinCellSlice (ct, 0, Word8Vector.fromList [], 0)
    else if countInf < 0 orelse offInf < 0 then
      fail (AstroError.FormatError, ctx, "negative VLA descriptor")
    else
      let
        val byteLenInf =
          if ct = FitsTable.ColBit then IntInf.div (IntInf.+ (countInf, 7), 8)
          else IntInf.* (countInf, IntInf.fromInt (binElemByteSize ct))
      in
        if IntInf.+ (offInf, byteLenInf) > heapSize then
          fail (AstroError.FormatError, ctx, "VLA descriptor exceeds heap bounds")
        else if byteLenInf > #maxHeapBytes lim then
          fail (AstroError.LimitExceeded, ctx, "VLA cell exceeds limits.maxHeapBytes")
        else if not (intInfFitsInt countInf) orelse not (intInfFitsInt byteLenInf) then
          fail (AstroError.LimitExceeded, ctx, "VLA cell overflows Int.int")
        else
          let
            val raw = ByteSource.readExact (src, IntInf.+ (heapBase, offInf), IntInf.toInt byteLenInf)
          in
            decodeBinCellSlice (ct, IntInf.toInt countInf, raw, 0)
          end
      end

  (* ---- Streaming Image Rows (2D IMAGE & 2D ZIMAGE) ---- *)

  fun compressionFromHeader (ctx : string, hdr : Fits.header, zbp : FitsArray.bitpix) : FitsTile.compression =
    let
      val zcmp = Ascii.toUpper (trimSpaces (getOpt (Fits.getString (hdr, "ZCMPTYPE"), "GZIP_1")))
      fun findParam (k, target) =
        if k > 64 then NONE
        else
          case Fits.getString (hdr, "ZNAME" ^ Int.toString k) of
            NONE => NONE
          | SOME nm =>
              if Ascii.toUpper (trimSpaces nm) = target then
                Fits.getCard (hdr, "ZVAL" ^ Int.toString k)
              else findParam (k + 1, target)
      fun pInt (nm, def) =
        case findParam (1, nm) of
          SOME (Fits.ValInt n, _) =>
            if intInfFitsInt n then IntInf.toInt n
            else fail (AstroError.FormatError, ctx, "ZVAL parameter " ^ nm ^ " overflows Int.int")
        | SOME (Fits.ValReal r, _) =>
            if Real.isFinite r andalso Real.abs r <= 2147483647.0 then Real.round r
            else fail (AstroError.FormatError, ctx, "ZVAL parameter " ^ nm ^ " out of integer range")
        | _ => def
      fun pReal (nm, def) =
        case findParam (1, nm) of
          SOME (Fits.ValReal r, _) => r
        | SOME (Fits.ValInt n, _) => Real.fromLargeInt n
        | _ => def
      fun pBool (nm, def) =
        case findParam (1, nm) of
          SOME (Fits.ValLogical b, _) => b
        | SOME (Fits.ValInt n, _) => n <> 0
        | _ => def
    in
      if zcmp = "NOCOMPRESS" then FitsTile.NoCompress
      else if zcmp = "GZIP_1" then FitsTile.Gzip1
      else if zcmp = "GZIP_2" then FitsTile.Gzip2
      else if zcmp = "RICE_1" then
        let
          val defBp = case zbp of FitsArray.U8 => 1 | FitsArray.I16 => 2 | _ => 4
        in
          FitsTile.Rice1 {blockSize = pInt ("BLOCKSIZE", 32), bytePix = pInt ("BYTEPIX", defBp)}
        end
      else if zcmp = "PLIO_1" then FitsTile.Plio1
      else if zcmp = "HCOMPRESS_1" then
        FitsTile.Hcompress1 {scale = pReal ("SCALE", 0.0), smooth = pBool ("SMOOTH", false)}
      else fail (AstroError.UnsupportedFeature, ctx, "unsupported ZCMPTYPE: " ^ zcmp)
    end

  fun quantizeFromHeader (ctx : string, hdr : Fits.header) : FitsTile.quantize =
    let
      val zq = Ascii.toUpper (trimSpaces (getOpt (Fits.getString (hdr, "ZQUANTIZ"), "NONE")))
      val seed = getOpt (Fits.getInt (hdr, "ZDITHER0"), 1)
      val qLevel = getOpt (Fits.getReal (hdr, "ZQUANT"), 4.0)
    in
      if zq = "NONE" orelse zq = "" then FitsTile.QNone
      else if zq = "SUBTRACTIVE_DITHER_1" then FitsTile.QSubDither1 {qLevel = qLevel, seed = seed}
      else if zq = "SUBTRACTIVE_DITHER_2" then FitsTile.QSubDither2 {qLevel = qLevel, seed = seed}
      else fail (AstroError.UnsupportedFeature, ctx, "unsupported ZQUANTIZ: " ^ zq)
    end

  fun streamImageRows {reader, hduIndex, chunkRows} (f : int * FitsArray.t -> unit) : unit =
    let
      val ctx = "FitsStream.streamImageRows"
      val () = checkOpenReader (ctx, reader)
      val () =
        if chunkRows <= 0 then fail (AstroError.InvalidArgument, ctx, "chunkRows must be > 0")
        else ()
      val s = hduSummary (reader, hduIndex)
      val hdr = #header s
      val lim = #limits (#opts reader)
      val src = #readSrc reader
    in
      case #kind s of
        Fits.Primary => streamPlainImage (ctx, lim, src, s, hdr, chunkRows, f)
      | Fits.ImageExt => streamPlainImage (ctx, lim, src, s, hdr, chunkRows, f)
      | Fits.CompressedImageExt => streamZimage (ctx, lim, src, s, hdr, chunkRows, f)
      | _ => fail (AstroError.InvalidArgument, ctx, "HDU is not an IMAGE or ZIMAGE")
    end

  and streamPlainImage (ctx, lim : AstroLimits.t, src, s : Fits.hdu_summary, hdr, chunkRows, f) =
    let
      val naxis = requireInt (ctx, hdr, "NAXIS")
    in
      if naxis = 0 then ()
      else if naxis <> 2 then
        fail (AstroError.InvalidArgument, ctx, "streamImageRows requires a 2D IMAGE")
      else
        let
          val bpInt = requireInt (ctx, hdr, "BITPIX")
          val bp =
            case FitsArray.bitpixFromInt bpInt of
              SOME b => b
            | NONE => fail (AstroError.UnsupportedFeature, ctx, "unsupported BITPIX")
          val widthInf = requireIntInf (ctx, hdr, "NAXIS1")
          val heightInf = requireIntInf (ctx, hdr, "NAXIS2")
          val sc = scalingFromHeader hdr
          val elemBytes = FitsArray.bytesPerElement bp
          val () =
            if widthInf < 0 orelse heightInf < 0 then
              fail (AstroError.FormatError, ctx, "negative image dimension")
            else ()
        in
          if widthInf = 0 orelse heightInf = 0 then ()
          else
            let
              val () =
                if not (intInfFitsInt widthInf) orelse not (intInfFitsInt heightInf) then
                  fail (AstroError.LimitExceeded, ctx, "image dimensions overflow Int.int")
                else ()
              val width = IntInf.toInt widthInf
              val height = IntInf.toInt heightInf
              val effChunkRows = Int.min (chunkRows, height)
              val rowBytesInf = IntInf.* (widthInf, IntInf.fromInt elemBytes)
              val chunkElemsInf = IntInf.* (widthInf, IntInf.fromInt effChunkRows)
              val chunkBytesInf = IntInf.* (chunkElemsInf, IntInf.fromInt elemBytes)
              val () =
                if chunkElemsInf > #maxElements lim then
                  fail (AstroError.LimitExceeded, ctx, "chunk element count exceeds limits.maxElements")
                else if chunkBytesInf > #maxFileBytes lim then
                  fail (AstroError.LimitExceeded, ctx, "chunk byte size exceeds limits.maxFileBytes")
                else if chunkBytesInf > IntInf.fromInt Word8Vector.maxLen then
                  fail (AstroError.LimitExceeded, ctx, "chunk byte size exceeds Word8Vector.maxLen")
                else ()
              fun loop row =
                if row >= height then ()
                else
                  let
                    val rowsHere = Int.min (chunkRows, height - row)
                    val readBytes = IntInf.toInt (IntInf.* (IntInf.fromInt rowsHere, rowBytesInf))
                    val off = IntInf.+ (#dataOffset s, IntInf.* (IntInf.fromInt row, rowBytesInf))
                    val rawBe =
                      if readBytes = 0 then Word8Vector.fromList []
                      else ByteSource.readExact (src, off, readBytes)
                    val arr = FitsArray.fromBigEndianBytes lim {
                      bitpix = bp,
                      shape = [width, rowsHere],
                      scaling = sc,
                      bytes = rawBe
                    }
                  in
                    f (row, arr);
                    loop (row + rowsHere)
                  end
            in
              loop 0
            end
        end
    end

  and streamZimage (ctx, lim : AstroLimits.t, src, s : Fits.hdu_summary, hdr, chunkRows, f) =
    let
      val znaxis = requireInt (ctx, hdr, "ZNAXIS")
    in
      if znaxis = 0 then ()
      else if znaxis <> 2 then
        fail (AstroError.InvalidArgument, ctx, "streamImageRows requires a 2D ZIMAGE")
      else
        let
          val zbp =
            case FitsArray.bitpixFromInt (requireInt (ctx, hdr, "ZBITPIX")) of
              SOME b => b
            | NONE => fail (AstroError.UnsupportedFeature, ctx, "unsupported ZBITPIX")
          val widthInf = requireIntInf (ctx, hdr, "ZNAXIS1")
          val heightInf = requireIntInf (ctx, hdr, "ZNAXIS2")
          val sc = scalingFromHeader hdr
          val elemBytes = FitsArray.bytesPerElement zbp
          val () =
            if widthInf < 0 orelse heightInf < 0 then
              fail (AstroError.FormatError, ctx, "negative ZIMAGE dimension")
            else ()
        in
          if widthInf = 0 orelse heightInf = 0 then ()
          else
            let
              val () =
                if not (intInfFitsInt widthInf) orelse not (intInfFitsInt heightInf) then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE dimensions overflow Int.int")
                else ()
              val width = IntInf.toInt widthInf
              val height = IntInf.toInt heightInf
              val tWReqInf =
                case Fits.getCard (hdr, "ZTILE1") of
                  NONE => widthInf
                | SOME (Fits.ValInt n, _) => n
                | _ => fail (AstroError.FormatError, ctx, "invalid ZTILE1")
              val tHReqInf =
                case Fits.getCard (hdr, "ZTILE2") of
                  NONE => 1
                | SOME (Fits.ValInt n, _) => n
                | _ => fail (AstroError.FormatError, ctx, "invalid ZTILE2")
              val () =
                if tWReqInf <= 0 orelse tHReqInf <= 0 then
                  fail (AstroError.FormatError, ctx, "ZTILE dimensions must be > 0")
                else ()
              val tWInf = if tWReqInf < widthInf then tWReqInf else widthInf
              val tHInf = if tHReqInf < heightInf then tHReqInf else heightInf
              val tileElemsInf = IntInf.* (tWInf, tHInf)
              val tileBytesInf = IntInf.* (tileElemsInf, IntInf.fromInt elemBytes)
              val () =
                if tileElemsInf > #maxElements lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile element count exceeds limits.maxElements")
                else if tileBytesInf > IntInf.fromInt (#maxTileBytes lim) then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile size exceeds limits.maxTileBytes")
                else if tileBytesInf > #maxFileBytes lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile byte size exceeds limits.maxFileBytes")
                else ()
              val tW = IntInf.toInt tWInf
              val tH = IntInf.toInt tHInf
              val comp = compressionFromHeader (ctx, hdr, zbp)
              val quant = quantizeFromHeader (ctx, hdr)
              val bt = readBinTableMeta (ctx, lim, hdr)
              val ntilesXInf = IntInf.div (IntInf.+ (widthInf, IntInf.- (tWInf, 1)), tWInf)
              val ntilesYInf = IntInf.div (IntInf.+ (heightInf, IntInf.- (tHInf, 1)), tHInf)
              val totalTilesInf = IntInf.* (ntilesXInf, ntilesYInf)
              val () =
                if IntInf.fromInt (#nrows bt) <> totalTilesInf then
                  fail (AstroError.FormatError, ctx, "ZIMAGE row count mismatch")
                else if not (intInfFitsInt ntilesXInf) orelse not (intInfFitsInt ntilesYInf) then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile grid overflows Int.int")
                else ()
              val ntilesX = IntInf.toInt ntilesXInf
              val ntilesY = IntInf.toInt ntilesYInf
              val rowBytes = #rowBytes bt
              val effChunkRows = Int.min (chunkRows, height)
              val effChunkRowsInf = IntInf.fromInt effChunkRows
              val accElemsInf = IntInf.* (widthInf, effChunkRowsInf)
              val accBytesInf = IntInf.* (accElemsInf, IntInf.fromInt elemBytes)
              val stripElemsInf = IntInf.* (widthInf, tHInf)
              val stripBytesInf = IntInf.* (stripElemsInf, IntInf.fromInt elemBytes)
              val mainChunkBytesInf = IntInf.* (ntilesXInf, IntInf.fromInt rowBytes)
              val () =
                if accElemsInf > #maxElements lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE chunk element count exceeds limits.maxElements")
                else if accBytesInf > #maxFileBytes lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE chunk byte size exceeds limits.maxFileBytes")
                else if accBytesInf > IntInf.fromInt Word8Array.maxLen then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE chunk byte size exceeds Word8Array.maxLen")
                else if stripElemsInf > #maxElements lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE strip element count exceeds limits.maxElements")
                else if stripBytesInf > #maxFileBytes lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE strip byte size exceeds limits.maxFileBytes")
                else if stripBytesInf > IntInf.fromInt Word8Array.maxLen then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE strip byte size exceeds Word8Array.maxLen")
                else if ntilesXInf > IntInf.fromInt (#maxTableRows lim) then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile row count exceeds limits.maxTableRows")
                else if mainChunkBytesInf > #maxFileBytes lim then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile-row table chunk exceeds limits.maxFileBytes")
                else if mainChunkBytesInf > IntInf.fromInt Word8Vector.maxLen then
                  fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile-row table chunk exceeds Word8Vector.maxLen")
                else ()
              val heapBase = IntInf.+ (#dataOffset s, #theap bt)
              val heapSize = #heapBytes bt
              fun findCol target =
                List.find (fn (sp : FitsTable.column_spec, _) =>
                  Ascii.toUpper (trimSpaces (#name sp)) = target) (#cols bt)
              val compCol = findCol "COMPRESSED_DATA"
              val uncompCol = findCol "UNCOMPRESSED_DATA"
              val gzipCol = findCol "GZIP_COMPRESSED_DATA"
              val zscaleCol = findCol "ZSCALE"
              val zzeroCol = findCol "ZZERO"
              val zblankCol = findCol "ZBLANK"
              val hdrZscale = Fits.getReal (hdr, "ZSCALE")
              val hdrZzero = Fits.getReal (hdr, "ZZERO")
              val hdrZblank =
                case Fits.getCard (hdr, "ZBLANK") of
                  NONE => NONE
                | SOME (Fits.ValInt n, _) =>
                    SOME (Int32.fromLarge n
                          handle Overflow => fail (AstroError.FormatError, ctx, "ZBLANK header value out of 32-bit signed range"))
                | SOME _ => fail (AstroError.FormatError, ctx, "ZBLANK header value must be an integer")

              fun readColCell (colOpt, mainBuf, rowLocal) : FitsTable.cell option =
                case colOpt of
                  NONE => NONE
                | SOME (sp : FitsTable.column_spec, colOff) =>
                    let
                      val off = rowLocal * rowBytes + colOff
                      val ct = #colType sp
                    in
                      SOME (case #repeat sp of
                        FitsTable.Fixed cnt => decodeBinCellSlice (ct, cnt, mainBuf, off)
                      | FitsTable.VarArray32 _ =>
                          let
                            val cnt = Int32.toLarge (Binary.getI32BE (mainBuf, off))
                            val hOff = Int32.toLarge (Binary.getI32BE (mainBuf, off + 4))
                          in
                            readVlaSlice (ctx, lim, src, heapBase, heapSize, ct, cnt, hOff)
                          end
                      | FitsTable.VarArray64 _ =>
                          let
                            val cnt = Binary.getI64BE (mainBuf, off)
                            val hOff = Binary.getI64BE (mainBuf, off + 8)
                          in
                            readVlaSlice (ctx, lim, src, heapBase, heapSize, ct, cnt, hOff)
                          end)
                    end

              fun cellToRaw cOpt =
                case cOpt of
                  NONE => NONE
                | SOME (FitsTable.ByteCell v) => SOME v
                | SOME FitsTable.NullCell => SOME (Word8Vector.fromList [])
                | SOME (FitsTable.Int16Cell v) =>
                    let
                      val n = Vector.length v
                      val a = Word8Array.array (n * 2, 0w0)
                      fun lp i = if i >= n then () else (Binary.setI16BE (a, i * 2, Vector.sub (v, i)); lp (i + 1))
                    in lp 0; SOME (Word8Array.vector a) end
                | SOME (FitsTable.Int32Cell v) =>
                    let
                      val n = Vector.length v
                      val a = Word8Array.array (n * 4, 0w0)
                      fun lp i = if i >= n then () else (Binary.setI32BE (a, i * 4, Vector.sub (v, i)); lp (i + 1))
                    in lp 0; SOME (Word8Array.vector a) end
                | _ => fail (AstroError.FormatError, ctx, "unexpected cell type in ZIMAGE compressed data column")

              fun cellToReal cOpt =
                case cOpt of
                  SOME (FitsTable.Float64Cell v) => if Vector.length v > 0 then SOME (Vector.sub (v, 0)) else NONE
                | SOME (FitsTable.Float32Cell v) => if Vector.length v > 0 then SOME (Vector.sub (v, 0)) else NONE
                | _ => NONE

              fun cellToBlank cOpt =
                case cOpt of
                  SOME (FitsTable.Int32Cell v) => if Vector.length v > 0 then SOME (Vector.sub (v, 0)) else NONE
                | SOME (FitsTable.Int16Cell v) => if Vector.length v > 0 then SOME (Int32.fromInt (Vector.sub (v, 0))) else NONE
                | SOME (FitsTable.Int64Cell v) =>
                    if Vector.length v > 0 then
                      SOME (Int32.fromLarge (Int64.toLarge (Vector.sub (v, 0)))
                            handle Overflow => fail (AstroError.FormatError, ctx, "ZBLANK column value out of 32-bit signed range"))
                    else NONE
                | _ => NONE

              val rowSizeBytes = width * elemBytes
              (* Accumulator buffer for emitting exact effChunkRows strips *)
              val accBuf = Word8Array.array (effChunkRows * rowSizeBytes, 0w0)
              val accStartRowRef = ref 0
              val accFilledRef = ref 0

              fun flushAcc () =
                let
                  val n = !accFilledRef
                in
                  if n <= 0 then ()
                  else
                    let
                      val sliceVec =
                        Word8Vector.tabulate (n * rowSizeBytes, fn i => Word8Array.sub (accBuf, i))
                      val arr = FitsArray.fromNativeBytes {
                        bitpix = zbp,
                        shape = [width, n],
                        scaling = sc,
                        bytes = sliceVec
                      }
                    in
                      f (!accStartRowRef, arr);
                      accStartRowRef := !accStartRowRef + n;
                      accFilledRef := 0
                    end
                end

              fun pushRowBytes (srcVec : Word8Vector.vector, srcOff : int) =
                let
                  val filled = !accFilledRef
                  val dstOff = filled * rowSizeBytes
                  fun cp k =
                    if k >= rowSizeBytes then ()
                    else (
                      Word8Array.update (accBuf, dstOff + k, Word8Vector.sub (srcVec, srcOff + k));
                      cp (k + 1)
                    )
                in
                  cp 0;
                  accFilledRef := filled + 1;
                  if !accFilledRef = effChunkRows then flushAcc () else ()
                end

              fun tileRowLoop ty =
                if ty >= ntilesY then flushAcc ()
                else
                  let
                    val stripH = Int.min (tH, height - ty * tH)
                    val firstTile = ty * ntilesX
                    val mainOff = IntInf.+ (#dataOffset s, IntInf.* (IntInf.fromInt firstTile, IntInf.fromInt rowBytes))
                    val mainChunk = ByteSource.readExact (src, mainOff, ntilesX * rowBytes)
                    val stripArr = Word8Array.array (width * stripH * elemBytes, 0w0)
                    fun txLoop tx =
                      if tx >= ntilesX then ()
                      else
                        let
                          val ti = firstTile + tx
                          val x0 = tx * tW
                          val tileW = Int.min (tW, width - x0)
                          val cVec = cellToRaw (readColCell (compCol, mainChunk, tx))
                          val uVec = cellToRaw (readColCell (uncompCol, mainChunk, tx))
                          val gVec = cellToRaw (readColCell (gzipCol, mainChunk, tx))
                          val zs = case cellToReal (readColCell (zscaleCol, mainChunk, tx)) of SOME r => SOME r | NONE => hdrZscale
                          val zz = case cellToReal (readColCell (zzeroCol, mainChunk, tx)) of SOME r => SOME r | NONE => hdrZzero
                          val zb = case cellToBlank (readColCell (zblankCol, mainChunk, tx)) of SOME b => SOME b | NONE => hdrZblank
                          val tileLe = FitsTile.decodeTile lim {
                            compression = comp,
                            quantize = quant,
                            tileIndex = ti,
                            zbitpix = zbp,
                            tileDims = [tileW, stripH],
                            compressed = cVec,
                            uncompressed = uVec,
                            gzipCompressed = gVec,
                            zscale = zs,
                            zzero = zz,
                            zblank = zb
                          }
                          val tRowBytes = tileW * elemBytes
                          fun rCp r =
                            if r >= stripH then ()
                            else
                              let
                                val sBase = r * tRowBytes
                                val dBase = r * rowSizeBytes + x0 * elemBytes
                                fun bCp b =
                                  if b >= tRowBytes then ()
                                  else (
                                    Word8Array.update (stripArr, dBase + b, Word8Vector.sub (tileLe, sBase + b));
                                    bCp (b + 1)
                                  )
                              in
                                bCp 0;
                                rCp (r + 1)
                              end
                        in
                          rCp 0;
                          txLoop (tx + 1)
                        end
                    val () = txLoop 0
                    val stripVec = Word8Array.vector stripArr
                    fun emitStripRow r =
                      if r >= stripH then ()
                      else (pushRowBytes (stripVec, r * rowSizeBytes); emitStripRow (r + 1))
                  in
                    emitStripRow 0;
                    tileRowLoop (ty + 1)
                  end
            in
              tileRowLoop 0
            end
        end
    end

  (* ---- Streaming Table Rows (TABLE & BINTABLE) ---- *)

  fun streamTableRows {reader, hduIndex, chunkRows} (f : int * FitsTable.t -> unit) : unit =
    let
      val ctx = "FitsStream.streamTableRows"
      val () = checkOpenReader (ctx, reader)
      val () =
        if chunkRows <= 0 then fail (AstroError.InvalidArgument, ctx, "chunkRows must be > 0")
        else ()
      val s = hduSummary (reader, hduIndex)
      val hdr = #header s
      val lim = #limits (#opts reader)
      val src = #readSrc reader
    in
      case #kind s of
        Fits.BinTableExt => streamBinTable (ctx, lim, src, s, hdr, chunkRows, f)
      | Fits.CompressedImageExt => streamBinTable (ctx, lim, src, s, hdr, chunkRows, f)
      | Fits.CompressedTableExt => streamBinTable (ctx, lim, src, s, hdr, chunkRows, f)
      | Fits.AsciiTableExt => streamAsciiTable (ctx, lim, src, s, hdr, chunkRows, f)
      | _ => fail (AstroError.InvalidArgument, ctx, "HDU is not a TABLE or BINTABLE")
    end

  and streamBinTable (ctx, lim : AstroLimits.t, src, s : Fits.hdu_summary, hdr, chunkRows, f) =
    let
      val bt = readBinTableMeta (ctx, lim, hdr)
      val nrows = #nrows bt
      val rowBytes = #rowBytes bt
      val heapBase = IntInf.+ (#dataOffset s, #theap bt)
      val heapSize = #heapBytes bt
      val effChunkRows = Int.min (chunkRows, nrows)
      val chunkBytesInf = IntInf.* (IntInf.fromInt effChunkRows, IntInf.fromInt rowBytes)
      val () =
        if effChunkRows > #maxTableRows lim then
          fail (AstroError.LimitExceeded, ctx, "chunkRows exceeds limits.maxTableRows")
        else if chunkBytesInf > #maxFileBytes lim then
          fail (AstroError.LimitExceeded, ctx, "BINTABLE chunk exceeds limits.maxFileBytes")
        else if chunkBytesInf > IntInf.fromInt Word8Vector.maxLen then
          fail (AstroError.LimitExceeded, ctx, "BINTABLE chunk exceeds Word8Vector.maxLen")
        else ()
      fun loop startRow =
        if startRow >= nrows then ()
        else
          let
            val rowsHere = Int.min (chunkRows, nrows - startRow)
            val mainOff = IntInf.+ (#dataOffset s, IntInf.* (IntInf.fromInt startRow, IntInf.fromInt rowBytes))
            val mainBytes = rowsHere * rowBytes
            val mainBuf =
              if mainBytes = 0 then Word8Vector.fromList []
              else ByteSource.readExact (src, mainOff, mainBytes)
            val vlaBudgetRef : IntInf.int ref = ref 0
            fun readBudgetedVla (ct, cnt, hOff) =
              let
                val () =
                  if cnt > 0 then
                    let
                      val costInf =
                        if ct = FitsTable.ColBit then cnt
                        else IntInf.* (cnt, IntInf.fromInt (binElemByteSize ct))
                      val next = IntInf.+ (!vlaBudgetRef, costInf)
                    in
                      if cnt > #maxElements lim then
                        fail (AstroError.LimitExceeded, ctx, "VLA cell element count exceeds limits.maxElements")
                      else if next > #maxHeapBytes lim orelse next > #maxFileBytes lim then
                        fail (AstroError.LimitExceeded, ctx, "materialized VLA chunk data exceeds limits")
                      else
                        vlaBudgetRef := next
                    end
                  else ()
              in
                readVlaSlice (ctx, lim, src, heapBase, heapSize, ct, cnt, hOff)
              end
            val cols =
              List.map (fn (sp : FitsTable.column_spec, colOff) =>
                let
                  val ct = #colType sp
                  val rep = #repeat sp
                  val cells =
                    Vector.tabulate (rowsHere, fn r =>
                      let
                        val off = r * rowBytes + colOff
                      in
                        case rep of
                          FitsTable.Fixed cnt => decodeBinCellSlice (ct, cnt, mainBuf, off)
                        | FitsTable.VarArray32 _ =>
                            let
                              val cnt = Int32.toLarge (Binary.getI32BE (mainBuf, off))
                              val hOff = Int32.toLarge (Binary.getI32BE (mainBuf, off + 4))
                            in
                              readBudgetedVla (ct, cnt, hOff)
                            end
                        | FitsTable.VarArray64 _ =>
                            let
                              val cnt = Binary.getI64BE (mainBuf, off)
                              val hOff = Binary.getI64BE (mainBuf, off + 8)
                            in
                              readBudgetedVla (ct, cnt, hOff)
                            end
                      end)
                in
                  {spec = sp, cells = cells}
                end) (#cols bt)
            val tblChunk = FitsTable.fromColumns cols
          in
            f (startRow, tblChunk);
            loop (startRow + rowsHere)
          end
    in
      if nrows = 0 then () else loop 0
    end

  and streamAsciiTable (ctx, lim : AstroLimits.t, src, s : Fits.hdu_summary, hdr, chunkRows, f) =
    let
      val rowBytes = requireInt (ctx, hdr, "NAXIS1")
      val nrowsInf = requireIntInf (ctx, hdr, "NAXIS2")
      val () =
        if rowBytes < 0 orelse nrowsInf < 0 then
          fail (AstroError.FormatError, ctx, "negative TABLE dimension")
        else if not (intInfFitsInt nrowsInf) then
          fail (AstroError.LimitExceeded, ctx, "NAXIS2 overflows Int.int")
        else ()
      val nrows = IntInf.toInt nrowsInf
      val effChunkRows = Int.min (chunkRows, nrows)
      val chunkBytesInf = IntInf.* (IntInf.fromInt effChunkRows, IntInf.fromInt rowBytes)
      val tfields = requireInt (ctx, hdr, "TFIELDS")
      val () =
        if tfields < 0 then fail (AstroError.FormatError, ctx, "negative TFIELDS")
        else if tfields > #maxTableCols lim then fail (AstroError.LimitExceeded, ctx, "TFIELDS exceeds limits.maxTableCols")
        else if effChunkRows > #maxTableRows lim then fail (AstroError.LimitExceeded, ctx, "chunkRows exceeds limits.maxTableRows")
        else if chunkBytesInf > #maxFileBytes lim then fail (AstroError.LimitExceeded, ctx, "TABLE chunk exceeds limits.maxFileBytes")
        else if chunkBytesInf > IntInf.fromInt Word8Vector.maxLen then fail (AstroError.LimitExceeded, ctx, "TABLE chunk exceeds Word8Vector.maxLen")
        else ()
      fun parseTformAscii text =
        let
          val t = Ascii.toUpper (trimSpaces text)
          val () =
            if String.size t < 2 then fail (AstroError.FormatError, ctx, "invalid ASCII TABLE TFORM: " ^ text)
            else ()
          val code = String.sub (t, 0)
          val (wStr, decStrOpt) =
            case String.fields (fn c => c = #".") (String.extract (t, 1, NONE)) of
              [w] => (w, NONE)
            | [w, d] => (w, SOME d)
            | _ => fail (AstroError.FormatError, ctx, "invalid ASCII TABLE TFORM: " ^ text)
          val w =
            case parseFitsIntInf wStr of
              SOME iv =>
                if iv <= 0 orelse not (intInfFitsInt iv) then
                  fail (AstroError.FormatError, ctx, "invalid width in ASCII TABLE TFORM: " ^ text)
                else IntInf.toInt iv
            | NONE => fail (AstroError.FormatError, ctx, "invalid width in ASCII TABLE TFORM: " ^ text)
          val () =
            case decStrOpt of
              NONE => ()
            | SOME d =>
                if code = #"A" orelse code = #"I" then
                  fail (AstroError.FormatError, ctx, "decimal precision not allowed in ASCII TABLE TFORM: " ^ text)
                else
                  (case parseFitsIntInf d of
                     SOME dv =>
                       if dv < 0 then
                         fail (AstroError.FormatError, ctx, "negative precision in ASCII TABLE TFORM: " ^ text)
                       else ()
                   | NONE => fail (AstroError.FormatError, ctx, "invalid precision in ASCII TABLE TFORM: " ^ text))
          val ct =
            case code of
              #"A" => FitsTable.ColAscii
            | #"I" => if w > 10 then FitsTable.ColInt64 else FitsTable.ColInt32
            | #"F" => FitsTable.ColFloat64
            | #"E" => FitsTable.ColFloat64
            | #"D" => FitsTable.ColFloat64
            | _ => fail (AstroError.UnsupportedFeature, ctx, "unsupported ASCII TABLE TFORM: " ^ text)
        in
          (ct, w)
        end
      val colInfos =
        List.tabulate (tfields, fn idx =>
          let
            val ks = Int.toString (idx + 1)
            val tf =
              case Fits.getString (hdr, "TFORM" ^ ks) of
                SOME v => v
              | NONE => fail (AstroError.FormatError, ctx, "missing TFORM" ^ ks)
            val tbcolInf = requireIntInf (ctx, hdr, "TBCOL" ^ ks)
            val (ct, w) = parseTformAscii tf
            val () =
              if tbcolInf < 1 orelse IntInf.+ (IntInf.- (tbcolInf, 1), IntInf.fromInt w) > IntInf.fromInt rowBytes then
                fail (AstroError.FormatError, ctx, "TBCOL" ^ ks ^ " + width exceeds NAXIS1")
              else ()
            val tbcol = IntInf.toInt tbcolInf
            val tnullOpt = Fits.getString (hdr, "TNULL" ^ ks)
            val tnullInt =
              case (ct, tnullOpt) of
                (FitsTable.ColInt32, SOME s) =>
                  (case parseFitsIntInf s of
                     SOME iv => (SOME (Int64.fromLarge iv) handle Overflow => NONE)
                   | NONE => NONE)
              | (FitsTable.ColInt64, SOME s) =>
                  (case parseFitsIntInf s of
                     SOME iv => (SOME (Int64.fromLarge iv) handle Overflow => NONE)
                   | NONE => NONE)
              | _ => NONE
            val sp : FitsTable.column_spec = {
              name = getOpt (Fits.getString (hdr, "TTYPE" ^ ks), "COL" ^ ks),
              colType = ct,
              repeat = FitsTable.Fixed (if ct = FitsTable.ColAscii then w else 1),
              tdim = NONE,
              unit = Fits.getString (hdr, "TUNIT" ^ ks),
              tscale = Fits.getReal (hdr, "TSCAL" ^ ks),
              tzero = Fits.getReal (hdr, "TZERO" ^ ks),
              tnull = tnullInt,
              tdisp = Fits.getString (hdr, "TDISP" ^ ks),
              comment = NONE
            }
          in
            (sp, tbcol - 1, w, tnullOpt)
          end)
      fun loop startRow =
        if startRow >= nrows then ()
        else
          let
            val rowsHere = Int.min (chunkRows, nrows - startRow)
            val mainOff = IntInf.+ (#dataOffset s, IntInf.* (IntInf.fromInt startRow, IntInf.fromInt rowBytes))
            val raw =
              if rowsHere * rowBytes = 0 then Word8Vector.fromList []
              else ByteSource.readExact (src, mainOff, rowsHere * rowBytes)
            val cols =
              List.map (fn (sp : FitsTable.column_spec, colOff, width, tnullOpt) =>
                let
                  val ct = #colType sp
                  val tnullTrim = Option.map trimSpaces tnullOpt
                  val cells =
                    Vector.tabulate (rowsHere, fn r =>
                      let
                        val fieldRaw = Byte.unpackStringVec (Word8VectorSlice.slice (raw, r * rowBytes + colOff, SOME width))
                        val fieldTrim = trimSpaces fieldRaw
                        val isNull = case tnullTrim of SOME tn => fieldTrim = tn | NONE => false
                      in
                        if ct = FitsTable.ColAscii then
                          if isNull then FitsTable.NullCell else FitsTable.AsciiCell fieldRaw
                        else if isNull orelse fieldTrim = "" then FitsTable.NullCell
                        else
                          case ct of
                            FitsTable.ColInt32 =>
                              (case parseFitsIntInf fieldTrim of
                                 SOME iv =>
                                   let
                                     val v32 = Int32.fromLarge iv
                                       handle Overflow =>
                                         fail (AstroError.FormatError, ctx, "int32 overflow in ASCII TABLE: " ^ fieldTrim)
                                   in
                                     FitsTable.Int32Cell (Vector.fromList [v32])
                                   end
                               | NONE => fail (AstroError.FormatError, ctx, "invalid integer in ASCII TABLE: " ^ fieldTrim))
                          | FitsTable.ColInt64 =>
                              (case parseFitsIntInf fieldTrim of
                                 SOME iv =>
                                   let
                                     val v64 = Int64.fromLarge iv
                                       handle Overflow =>
                                         fail (AstroError.FormatError, ctx, "int64 overflow in ASCII TABLE: " ^ fieldTrim)
                                   in
                                     FitsTable.Int64Cell (Vector.fromList [v64])
                                   end
                               | NONE => fail (AstroError.FormatError, ctx, "invalid integer in ASCII TABLE: " ^ fieldTrim))
                          | _ =>
                              (case parseFitsReal fieldTrim of
                                 SOME rv => FitsTable.Float64Cell (Vector.fromList [rv])
                               | NONE => fail (AstroError.FormatError, ctx, "invalid real in ASCII TABLE: " ^ fieldTrim))
                      end)
                in
                  {spec = sp, cells = cells}
                end) colInfos
          in
            f (startRow, FitsTable.fromColumns cols);
            loop (startRow + rowsHere)
          end
    in
      if nrows = 0 then () else loop 0
    end

  (* ---- Streaming Writer ---- *)

  type writer = {
    sink : ByteSink.sink,
    opts : Fits.write_options,
    deflater : Gzip.deflater option,
    active : bool ref,
    closed : bool ref
  }

  type image_stream = {
    writer : writer,
    headerStartPos : IntInf.int,
    headerArr : Word8Array.array,
    datasumCardOff : int option,
    checksumCardOff : int option,
    bitpix : FitsArray.bitpix,
    shape : int list,
    scaling : FitsArray.scaling,
    expectedElems : IntInf.int,
    elemsWritten : IntInf.int ref,
    bytesWritten : IntInf.int ref,
    datasumAcc : Word32.word ref,
    datasumRemBuf : Word8Array.array,
    datasumRemLen : int ref,
    finished : bool ref
  }

  type table_stream = {
    writer : writer,
    headerStartPos : IntInf.int,
    headerArr : Word8Array.array,
    naxis2CardOff : int,
    pcountCardOff : int,
    datasumCardOff : int option,
    checksumCardOff : int option,
    schema : FitsTable.column_spec list,
    rowBytes : int,
    expectedRows : int option,
    rowsWritten : int ref,
    heapBuf : ByteBuf.t,
    datasumAcc : Word32.word ref,
    datasumRemBuf : Word8Array.array,
    datasumRemLen : int ref,
    finished : bool ref
  }

  fun sum1c (a : Word32.word, b : Word32.word) : Word32.word =
    let val s = Word32.+ (a, b) in if Word32.< (s, a) then Word32.+ (s, 0w1) else s end

  fun addDatasumChunk (accRef : Word32.word ref, remBuf : Word8Array.array, remLenRef : int ref, v : Word8Vector.vector) : unit =
    let
      val n = Word8Vector.length v
      val remLen = !remLenRef
      fun fillPending (i, r) =
        if r = 4 then (
          accRef := sum1c (!accRef, Binary.getU32BEArr (remBuf, 0));
          remLenRef := 0;
          i
        ) else if i >= n then (
          remLenRef := r;
          i
        ) else (
          Word8Array.update (remBuf, r, Word8Vector.sub (v, i));
          fillPending (i + 1, r + 1)
        )
      val startPos =
        if remLen > 0 then fillPending (0, remLen)
        else 0
      fun loop (i, acc : Word32.word) =
        if i + 4 <= n then loop (i + 4, sum1c (acc, Binary.getU32BE (v, i)))
        else (acc, i)
      val (acc', tailPos) = loop (startPos, !accRef)
      val () = accRef := acc'
      val tailCount = n - tailPos
    in
      if tailCount > 0 then (
        let
          fun cp k =
            if k >= tailCount then ()
            else (
              Word8Array.update (remBuf, k, Word8Vector.sub (v, tailPos + k));
              cp (k + 1)
            )
        in
          cp 0;
          remLenRef := tailCount
        end
      ) else ()
    end

  fun flushDatasumTail (accRef : Word32.word ref, remBuf : Word8Array.array, remLenRef : int ref) : unit =
    let
      val r = !remLenRef
    in
      if r > 0 then (
        let
          fun zeroFill k =
            if k >= 4 then ()
            else (Word8Array.update (remBuf, k, 0w0); zeroFill (k + 1))
        in
          zeroFill r;
          accRef := sum1c (!accRef, Binary.getU32BEArr (remBuf, 0));
          remLenRef := 0
        end
      ) else ()
    end

  fun addDatasumArr (v : Word8Array.array) : Word32.word =
    let
      val n = Word8Array.length v
      fun loop (i, acc : Word32.word) =
        if i + 4 <= n then loop (i + 4, sum1c (acc, Binary.getU32BEArr (v, i)))
        else acc
    in
      loop (0, 0w0)
    end

  fun writerCanSeek (w : writer) : bool =
    not (#gzipOutput (#opts w)) andalso ByteSink.isSeekable (#sink w)

  fun writeRawToWriter (w : writer, v : Word8Vector.vector) : unit =
    if Word8Vector.length v = 0 then ()
    else
      case #deflater w of
        NONE => ByteSink.writeBytes (#sink w, v)
      | SOME def =>
          let
            val c = Gzip.deflateChunk (def, Word8VectorSlice.full v)
          in
            if Word8Vector.length c > 0 then ByteSink.writeBytes (#sink w, c) else ()
          end

  fun openWriter (opts : Fits.write_options) (sink : ByteSink.sink) : writer =
    let
      val defOpt =
        if #gzipOutput opts then SOME (Gzip.newDeflater Deflate.Default)
        else NONE
    in
      {
        sink = sink,
        opts = opts,
        deflater = defOpt,
        active = ref false,
        closed = ref false
      }
    end

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else (
      #closed w := true;
      (case #deflater w of
         NONE => ()
       | SOME def =>
           let
             val tail = Gzip.finishDeflate def
           in
             if Word8Vector.length tail > 0 then ByteSink.writeBytes (#sink w, tail) else ()
           end);
      ByteSink.close (#sink w)
    )

  fun writePrimaryEmpty (w : writer, hdr : Fits.header) : unit =
    let
      val ctx = "FitsStream.writePrimaryEmpty"
      val () =
        if !(#closed w) then fail (AstroError.IoError, ctx, "writer is closed")
        else if !(#active w) then fail (AstroError.InvalidArgument, ctx, "an active HDU stream is open")
        else ()
      val hdu = Fits.primaryHdu (hdr, NONE)
      val raw = Fits.writeBytes {writeChecksums = #writeChecksums (#opts w), gzipOutput = false} (Vector.fromList [hdu])
    in
      writeRawToWriter (w, raw)
    end

  fun findCardOffset (hdrBytes : Word8Vector.vector, key8 : string) : int option =
    let
      val n = Word8Vector.length hdrBytes
      fun loop off =
        if off + cardBytes > n then NONE
        else
          let
            val k = Byte.unpackStringVec (Word8VectorSlice.slice (hdrBytes, off, SOME 8))
          in
            if k = key8 then SOME off
            else loop (off + cardBytes)
          end
    in
      loop 0
    end

  fun patchStringInHeader (arr : Word8Array.array, sink : ByteSink.sink, hdrStartPos : IntInf.int, cardOff : int, strStart : int, value : string) : unit =
    let
      val n = String.size value
      fun cp i =
        if i >= n then ()
        else (
          Word8Array.update (arr, cardOff + strStart + i, Word8.fromInt (Char.ord (String.sub (value, i))));
          cp (i + 1)
        )
      val () = cp 0
      val sliceVec = Word8Vector.tabulate (n, fn i => Word8Array.sub (arr, cardOff + strStart + i))
    in
      ByteSink.patchAt (sink, IntInf.+ (hdrStartPos, IntInf.fromInt (cardOff + strStart)), Word8VectorSlice.full sliceVec)
    end

  fun formatFixed20Int (n : IntInf.int) : string =
    padLeftSpaces (20, smlNumToFits (IntInf.toString n))

  fun serializeFixedHeader (hdr : Fits.header) : Word8Vector.vector =
    let
      (* Use Fits.writeBytes on a dummy empty primary/image? We already have Fits.writeBytes!
         Better: construct a Primary/Image/BinTable with Fits and serialize its header by reading
         the header blocks, OR serialize via writeBytes on empty payload! *)
      val dummyDoc = Vector.fromList [{kind = Fits.Primary, header = hdr, data = Fits.NoData}]
    in
      Fits.writeBytes {writeChecksums = false, gzipOutput = false} dummyDoc
    end

  fun beginImage {writer, isPrimary, extname, header, bitpix, shape, scaling} : image_stream =
    let
      val ctx = "FitsStream.beginImage"
      val () =
        if !(#closed writer) then fail (AstroError.IoError, ctx, "writer is closed")
        else if !(#active writer) then fail (AstroError.InvalidArgument, ctx, "another HDU stream is active")
        else if #writeChecksums (#opts writer) andalso not (writerCanSeek writer) then
          fail (AstroError.InvalidArgument, ctx, "writeChecksums requires a seekable non-gzip sink")
        else ()
      val bpInt = FitsArray.bitpixToInt bitpix
      val expectedElems =
        case shape of
          [] => (0 : IntInf.int)
        | _ => List.foldl (fn (d, acc) =>
            if d < 0 then fail (AstroError.InvalidArgument, ctx, "negative axis dimension")
            else IntInf.* (acc, IntInf.fromInt d)) 1 shape
      val structuralSet =
        ["SIMPLE", "XTENSION", "BITPIX", "NAXIS", "EXTEND", "PCOUNT", "GCOUNT",
         "BSCALE", "BZERO", "BLANK", "CHECKSUM", "DATASUM"]
        @ (case extname of SOME _ => ["EXTNAME"] | NONE => [])
      val userCards = List.filter (fn c =>
        case c of
          Fits.KeyCard {keyword, ...} =>
            let
              val k = Ascii.toUpper (trimSpaces keyword)
              val isNaxisN =
                Ascii.startsWith {prefix = "NAXIS", text = k}
                andalso String.size k > 5
                andalso CharVector.all Ascii.isDigit (String.extract (k, 5, NONE))
            in
              not isNaxisN andalso not (List.exists (fn s => s = k) structuralSet)
            end
        | _ => true) (Fits.headerCards header)
      val naxisCards =
        ListPair.map (fn (k, d) =>
          Fits.KeyCard {keyword = "NAXIS" ^ Int.toString k, value = Fits.ValInt (IntInf.fromInt d), comment = NONE})
          (List.tabulate (List.length shape, fn i => i + 1), shape)
      val leadCards =
        (if isPrimary then
           [Fits.KeyCard {keyword = "SIMPLE", value = Fits.ValLogical true, comment = NONE}]
         else
           [Fits.KeyCard {keyword = "XTENSION", value = Fits.ValString "IMAGE", comment = NONE}])
        @ [Fits.KeyCard {keyword = "BITPIX", value = Fits.ValInt (IntInf.fromInt bpInt), comment = NONE},
           Fits.KeyCard {keyword = "NAXIS", value = Fits.ValInt (IntInf.fromInt (List.length shape)), comment = NONE}]
        @ naxisCards
        @ (if isPrimary then
             [Fits.KeyCard {keyword = "EXTEND", value = Fits.ValLogical true, comment = NONE}]
           else
             [Fits.KeyCard {keyword = "PCOUNT", value = Fits.ValInt 0, comment = NONE},
              Fits.KeyCard {keyword = "GCOUNT", value = Fits.ValInt 1, comment = NONE}])
        @ (case extname of
             SOME nm => [Fits.KeyCard {keyword = "EXTNAME", value = Fits.ValString nm, comment = NONE}]
           | NONE => [])
        @ (if Real.!= (#bscale scaling, 1.0) then
             [Fits.KeyCard {keyword = "BSCALE", value = Fits.ValReal (#bscale scaling), comment = NONE}]
           else [])
        @ (if Real.!= (#bzero scaling, 0.0) then
             [Fits.KeyCard {keyword = "BZERO", value = Fits.ValReal (#bzero scaling), comment = NONE}]
           else [])
        @ (case #blank scaling of
             SOME b => [Fits.KeyCard {keyword = "BLANK", value = Fits.ValInt (Int64.toLarge b), comment = NONE}]
           | NONE => [])
      val h8 = Fits.headerFromCards (leadCards @ userCards)
      val h9 =
        if #writeChecksums (#opts writer) then
          Fits.setCard (Fits.setCard (h8, "DATASUM", Fits.ValString "         0", NONE),
                        "CHECKSUM", Fits.ValString "0000000000000000", NONE)
        else
          Fits.removeCard (Fits.removeCard (h8, "CHECKSUM"), "DATASUM")
      val hdrVec = serializeFixedHeader h9
      val hdrArr = Word8Array.tabulate (Word8Vector.length hdrVec, fn i => Word8Vector.sub (hdrVec, i))
      val hdrPos = ByteSink.position (#sink writer)
      val dsOff = if #writeChecksums (#opts writer) then findCardOffset (hdrVec, "DATASUM ") else NONE
      val csOff = if #writeChecksums (#opts writer) then findCardOffset (hdrVec, "CHECKSUM") else NONE
    in
      #active writer := true;
      writeRawToWriter (writer, hdrVec);
      {
        writer = writer,
        headerStartPos = hdrPos,
        headerArr = hdrArr,
        datasumCardOff = dsOff,
        checksumCardOff = csOff,
        bitpix = bitpix,
        shape = shape,
        scaling = scaling,
        expectedElems = expectedElems,
        elemsWritten = ref 0,
        bytesWritten = ref 0,
        datasumAcc = ref 0w0,
        datasumRemBuf = Word8Array.array (4, 0w0),
        datasumRemLen = ref 0,
        finished = ref false
      }
    end

  fun writeImageChunk (s : image_stream, arr : FitsArray.t) : unit =
    let
      val ctx = "FitsStream.writeImageChunk"
      val () =
        if !(#finished s) then fail (AstroError.InvalidArgument, ctx, "image stream already finished")
        else if !(#closed (#writer s)) then fail (AstroError.IoError, ctx, "writer is closed")
        else if FitsArray.bitpixOf arr <> #bitpix s then
          fail (AstroError.InvalidArgument, ctx, "chunk BITPIX does not match stream BITPIX")
        else ()
      val chunkShp = FitsArray.shape arr
      val fullShp = #shape s
      val () =
        case (fullShp, chunkShp) of
          ([], []) => ()
        | (w :: _, cw :: _) =>
            if w <> cw then fail (AstroError.InvalidArgument, ctx, "chunk inner axis does not match image width")
            else ()
        | _ => fail (AstroError.InvalidArgument, ctx, "chunk rank mismatch")
      val nElems = IntInf.fromInt (FitsArray.length arr)
      val nextElems = IntInf.+ (!(#elemsWritten s), nElems)
      val () =
        if nextElems > #expectedElems s then
          fail (AstroError.InvalidArgument, ctx, "chunk exceeds declared image shape")
        else ()
      val be = FitsArray.toBigEndianBytes arr
    in
      #elemsWritten s := nextElems;
      #bytesWritten s := IntInf.+ (!(#bytesWritten s), IntInf.fromInt (Word8Vector.length be));
      addDatasumChunk (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s, be);
      writeRawToWriter (#writer s, be)
    end

  fun finishImage (s : image_stream) : unit =
    let
      val ctx = "FitsStream.finishImage"
      val () =
        if !(#finished s) then fail (AstroError.InvalidArgument, ctx, "image stream already finished")
        else if !(#elemsWritten s) <> #expectedElems s then
          fail (AstroError.InvalidArgument, ctx, "written pixel count does not match declared shape")
        else ()
      val bw = !(#bytesWritten s)
      val rem = IntInf.toInt (IntInf.mod (bw, IntInf.fromInt blockBytes))
      val padLen = if bw = 0 orelse rem = 0 then 0 else blockBytes - rem
      val () =
        if padLen > 0 then
          let
            val padVec = Word8Vector.tabulate (padLen, fn _ => 0w0)
          in
            addDatasumChunk (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s, padVec);
            writeRawToWriter (#writer s, padVec)
          end
        else ()
      val () = flushDatasumTail (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s)
      val w = #writer s
      val () =
        if #writeChecksums (#opts w) andalso writerCanSeek w then
          let
            val dsum = !(#datasumAcc s)
            val dStr = padLeftSpaces (10, Word32.fmt StringCvt.DEC dsum)
            val () =
              case #datasumCardOff s of
                SOME off => patchStringInHeader (#headerArr s, #sink w, #headerStartPos s, off, 11, dStr)
              | NONE => ()
            val hsum = addDatasumArr (#headerArr s)
            val cStr = Fits.encodeChecksum (Word32.notb (sum1c (hsum, dsum)))
          in
            case #checksumCardOff s of
              SOME off => patchStringInHeader (#headerArr s, #sink w, #headerStartPos s, off, 11, cStr)
            | NONE => ()
          end
        else ()
    in
      #finished s := true;
      #active w := false
    end

  fun beginBinTable {writer, extname, header, schema, expectedRows} : table_stream =
    let
      val ctx = "FitsStream.beginBinTable"
      val () =
        if !(#closed writer) then fail (AstroError.IoError, ctx, "writer is closed")
        else if !(#active writer) then fail (AstroError.InvalidArgument, ctx, "another HDU stream is active")
        else ()
      val seekable = writerCanSeek writer
      val () =
        if #writeChecksums (#opts writer) andalso not seekable then
          fail (AstroError.InvalidArgument, ctx, "writeChecksums requires a seekable non-gzip sink")
        else if not (Option.isSome expectedRows) andalso not seekable then
          fail (AstroError.InvalidArgument, ctx, "expectedRows = NONE requires a seekable non-gzip sink")
        else ()
      val rowBytesInf = List.foldl (fn (sp : FitsTable.column_spec, acc) =>
        IntInf.+ (acc, binFieldByteSizeInf (#colType sp, #repeat sp))) 0 schema
      val () =
        if not (intInfFitsInt rowBytesInf) then
          fail (AstroError.LimitExceeded, ctx, "BINTABLE row byte size overflows Int.int")
        else ()
      val rowBytes = IntInf.toInt rowBytesInf
      val initRows = getOpt (expectedRows, 0)
      val () =
        if initRows < 0 then fail (AstroError.InvalidArgument, ctx, "expectedRows must be >= 0") else ()
      val emptyTbl = FitsTable.empty schema
      val baseHdu = Fits.binTableHdu (extname, header, emptyTbl)
      val h0 = Fits.setCard (#header baseHdu, "NAXIS1", Fits.ValInt (IntInf.fromInt rowBytes), NONE)
      val h1 = Fits.setCard (h0, "NAXIS2", Fits.ValInt (IntInf.fromInt initRows), NONE)
      val h2 = Fits.setCard (h1, "PCOUNT", Fits.ValInt 0, NONE)
      val h3 =
        if #writeChecksums (#opts writer) then
          Fits.setCard (
            Fits.setCard (h2, "DATASUM", Fits.ValString "         0", SOME "Data unit checksum"),
            "CHECKSUM", Fits.ValString "0000000000000000", SOME "HDU checksum")
        else
          Fits.removeCard (Fits.removeCard (h2, "CHECKSUM"), "DATASUM")
      val hdrVec = serializeFixedHeader h3
      val hdrArr = Word8Array.tabulate (Word8Vector.length hdrVec, fn i => Word8Vector.sub (hdrVec, i))
      val hdrPos = ByteSink.position (#sink writer)
      val n2Off =
        case findCardOffset (hdrVec, "NAXIS2  ") of
          SOME o0 => o0
        | NONE => fail (AstroError.FormatError, ctx, "internal error: missing NAXIS2 card")
      val pcOff =
        case findCardOffset (hdrVec, "PCOUNT  ") of
          SOME o0 => o0
        | NONE => fail (AstroError.FormatError, ctx, "internal error: missing PCOUNT card")
      val dsOff = if #writeChecksums (#opts writer) then findCardOffset (hdrVec, "DATASUM ") else NONE
      val csOff = if #writeChecksums (#opts writer) then findCardOffset (hdrVec, "CHECKSUM") else NONE
    in
      #active writer := true;
      writeRawToWriter (writer, hdrVec);
      {
        writer = writer,
        headerStartPos = hdrPos,
        headerArr = hdrArr,
        naxis2CardOff = n2Off,
        pcountCardOff = pcOff,
        datasumCardOff = dsOff,
        checksumCardOff = csOff,
        schema = schema,
        rowBytes = rowBytes,
        expectedRows = expectedRows,
        rowsWritten = ref 0,
        heapBuf = ByteBuf.newBounded {initial = 64, maxBytes = IntInf.toInt (#maxHeapBytes AstroLimits.default)},
        datasumAcc = ref 0w0,
        datasumRemBuf = Word8Array.array (4, 0w0),
        datasumRemLen = ref 0,
        finished = ref false
      }
    end

  fun encodeBinCellBytes (ctx : string, ct : FitsTable.col_type, tnullOpt : Int64.int option, count : int, c : FitsTable.cell) : Word8Vector.vector =
    let
      fun checkLen actual =
        if actual = count then ()
        else fail (AstroError.InvalidArgument, ctx,
                   "table chunk cell length (" ^ Int.toString actual ^ ") does not match column repeat (" ^ Int.toString count ^ ")")
    in
    case (ct, c) of
      (FitsTable.ColLogical, FitsTable.NullCell) => Word8Vector.tabulate (count, fn _ => 0w0)
    | (FitsTable.ColLogical, FitsTable.LogicalCell v) =>
        (checkLen (Vector.length v);
         Word8Vector.tabulate (count, fn k =>
           if Vector.sub (v, k) then Word8.fromInt (Char.ord #"T")
           else Word8.fromInt (Char.ord #"F")))
    | (FitsTable.ColBit, FitsTable.BitCell v) =>
        let
          val () = checkLen (Vector.length v)
          val nbytes = (count + 7) div 8
          val arr = Word8Array.array (nbytes, 0w0)
          fun setBit k =
            if k >= count then ()
            else (
              if Vector.sub (v, k) then
                let
                  val bi = k div 8
                  val cur = Word8.toInt (Word8Array.sub (arr, bi))
                  val mask = Int.fromLarge (IntInf.<< (1, Word.fromInt (7 - (k mod 8))))
                in
                  Word8Array.update (arr, bi, Word8.fromInt (cur + mask))
                end
              else ();
              setBit (k + 1)
            )
        in
          setBit 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColByte, FitsTable.ByteCell v) =>
        (checkLen (Word8Vector.length v); v)
    | (FitsTable.ColInt16, FitsTable.Int16Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 2, 0w0)
          fun loop k = if k >= count then () else (Binary.setI16BE (arr, k * 2, Vector.sub (v, k)); loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (FitsTable.ColInt32, FitsTable.Int32Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 4, 0w0)
          fun loop k = if k >= count then () else (Binary.setI32BE (arr, k * 4, Vector.sub (v, k)); loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (FitsTable.ColInt64, FitsTable.Int64Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 8, 0w0)
          fun loop k = if k >= count then () else (Binary.setI64BE (arr, k * 8, Int64.toLarge (Vector.sub (v, k))); loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (FitsTable.ColAscii, FitsTable.AsciiCell s) =>
        let val slen = String.size s in
          Word8Vector.tabulate (count, fn k => if k < slen then Word8.fromInt (Char.ord (String.sub (s, k))) else 0w32)
        end
    | (FitsTable.ColFloat32, FitsTable.Float32Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 4, 0w0)
          fun loop k = if k >= count then () else (BinaryFloat.setF32BE (arr, k * 4, Vector.sub (v, k)); loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (FitsTable.ColFloat64, FitsTable.Float64Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 8, 0w0)
          fun loop k = if k >= count then () else (BinaryFloat.setF64BE (arr, k * 8, Vector.sub (v, k)); loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (FitsTable.ColComplex32, FitsTable.Complex32Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 8, 0w0)
          fun loop k =
            if k >= count then ()
            else (BinaryFloat.setF32BE (arr, k * 8, #re (Vector.sub (v, k)));
                  BinaryFloat.setF32BE (arr, k * 8 + 4, #im (Vector.sub (v, k)));
                  loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (FitsTable.ColComplex64, FitsTable.Complex64Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 16, 0w0)
          fun loop k =
            if k >= count then ()
            else (BinaryFloat.setF64BE (arr, k * 16, #re (Vector.sub (v, k)));
                  BinaryFloat.setF64BE (arr, k * 16 + 8, #im (Vector.sub (v, k)));
                  loop (k + 1))
        in loop 0; Word8Array.vector arr end
    | (_, FitsTable.NullCell) =>
        let
          val nanV = 0.0 / 0.0
        in
          case ct of
            FitsTable.ColFloat32 =>
              let
                val arr = Word8Array.array (count * 4, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF32BE (arr, k * 4, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColFloat64 =>
              let
                val arr = Word8Array.array (count * 8, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF64BE (arr, k * 8, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColComplex32 =>
              let
                val arr = Word8Array.array (count * 8, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF32BE (arr, k * 8, nanV); BinaryFloat.setF32BE (arr, k * 8 + 4, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColComplex64 =>
              let
                val arr = Word8Array.array (count * 16, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF64BE (arr, k * 16, nanV); BinaryFloat.setF64BE (arr, k * 16 + 8, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColByte =>
              let val b = case tnullOpt of SOME tn => Word8.fromLargeInt (Int64.toLarge tn) | NONE => 0w0
              in Word8Vector.tabulate (count, fn _ => b) end
          | FitsTable.ColInt16 =>
              let
                val v = case tnullOpt of SOME tn => (Int64.toInt tn handle Overflow => 0) | NONE => 0
                val arr = Word8Array.array (count * 2, 0w0)
                fun lp k = if k >= count then () else (Binary.setI16BE (arr, k * 2, v); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColInt32 =>
              let
                val v = case tnullOpt of SOME tn => (Int32.fromLarge (Int64.toLarge tn) handle Overflow => 0) | NONE => 0
                val arr = Word8Array.array (count * 4, 0w0)
                fun lp k = if k >= count then () else (Binary.setI32BE (arr, k * 4, v); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColInt64 =>
              let
                val v = case tnullOpt of SOME tn => Int64.toLarge tn | NONE => 0
                val arr = Word8Array.array (count * 8, 0w0)
                fun lp k = if k >= count then () else (Binary.setI64BE (arr, k * 8, v); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | _ =>
              let val nbytes = if ct = FitsTable.ColBit then (count + 7) div 8 else count * binElemByteSize ct in
                Word8Vector.tabulate (nbytes, fn _ => 0w0)
              end
        end
    | _ => fail (AstroError.InvalidArgument, ctx, "table chunk cell type mismatch")
    end

  fun cellElementCount (c : FitsTable.cell) : int =
    case c of
      FitsTable.NullCell => 0
    | FitsTable.LogicalCell v => Vector.length v
    | FitsTable.BitCell v => Vector.length v
    | FitsTable.ByteCell v => Word8Vector.length v
    | FitsTable.Int16Cell v => Vector.length v
    | FitsTable.Int32Cell v => Vector.length v
    | FitsTable.Int64Cell v => Vector.length v
    | FitsTable.AsciiCell s => String.size s
    | FitsTable.Float32Cell v => Vector.length v
    | FitsTable.Float64Cell v => Vector.length v
    | FitsTable.Complex32Cell v => Vector.length v
    | FitsTable.Complex64Cell v => Vector.length v

  fun writeTableChunk (s : table_stream, tbl : FitsTable.t) : unit =
    let
      val ctx = "FitsStream.writeTableChunk"
      val () =
        if !(#finished s) then fail (AstroError.InvalidArgument, ctx, "table stream already finished")
        else if !(#closed (#writer s)) then fail (AstroError.IoError, ctx, "writer is closed")
        else ()
      val chunkSchema = FitsTable.schema tbl
      val () =
        if List.length chunkSchema <> List.length (#schema s) then
          fail (AstroError.InvalidArgument, ctx, "table chunk column count mismatch")
        else
          ListPair.app (fn (sp1 : FitsTable.column_spec, sp2 : FitsTable.column_spec) =>
            if #colType sp1 <> #colType sp2 orelse #repeat sp1 <> #repeat sp2 then
              fail (AstroError.InvalidArgument, ctx, "table chunk column schema mismatch")
            else ()) (#schema s, chunkSchema)
      val nrows = FitsTable.nrows tbl
      val nextRows = !(#rowsWritten s) + nrows
      val () =
        case #expectedRows s of
          SOME exp =>
            if nextRows > exp then fail (AstroError.InvalidArgument, ctx, "table chunk exceeds expectedRows")
            else ()
        | NONE => ()
      val rowBytes = #rowBytes s
      val mainBytesInf = IntInf.* (IntInf.fromInt nrows, IntInf.fromInt rowBytes)
      val () =
        if mainBytesInf > IntInf.fromInt Word8Array.maxLen then
          fail (AstroError.LimitExceeded, ctx, "table chunk byte size exceeds Word8Array.maxLen")
        else ()
      val mainArr = Word8Array.array (IntInf.toInt mainBytesInf, 0w0)
      val heapBuf = #heapBuf s
      fun colLoop ([], _, _) = ()
        | colLoop ((sp : FitsTable.column_spec) :: sps, (csp : FitsTable.column_spec) :: csps, colOff) =
            let
              val colVec = FitsTable.getColumn (tbl, #name csp)
              val ct = #colType sp
              val rep = #repeat sp
              fun rLoop r =
                if r >= nrows then ()
                else
                  let
                    val dstOff = r * rowBytes + colOff
                    val cell = Vector.sub (colVec, r)
                  in
                    (case rep of
                       FitsTable.Fixed cnt =>
                         let val b = encodeBinCellBytes (ctx, ct, #tnull sp, cnt, cell) in
                           Word8Array.copyVec {src = b, dst = mainArr, di = dstOff}
                         end
                     | FitsTable.VarArray32 _ =>
                         let
                           val cnt = cellElementCount cell
                           val hOff = ByteBuf.length heapBuf
                           val b = encodeBinCellBytes (ctx, ct, #tnull sp, cnt, cell)
                         in
                           (ByteBuf.pushBytes (heapBuf, b)
                            handle ByteBuf.CapacityExceeded =>
                              fail (AstroError.LimitExceeded, ctx, "VLA heap exceeds limits.maxHeapBytes"));
                           Binary.setI32BE (mainArr, dstOff, Int32.fromInt cnt);
                           Binary.setI32BE (mainArr, dstOff + 4, Int32.fromInt hOff)
                         end
                     | FitsTable.VarArray64 _ =>
                         let
                           val cnt = cellElementCount cell
                           val hOff = ByteBuf.length heapBuf
                           val b = encodeBinCellBytes (ctx, ct, #tnull sp, cnt, cell)
                         in
                           (ByteBuf.pushBytes (heapBuf, b)
                            handle ByteBuf.CapacityExceeded =>
                              fail (AstroError.LimitExceeded, ctx, "VLA heap exceeds limits.maxHeapBytes"));
                           Binary.setI64BE (mainArr, dstOff, IntInf.fromInt cnt);
                           Binary.setI64BE (mainArr, dstOff + 8, IntInf.fromInt hOff)
                         end);
                    rLoop (r + 1)
                  end
            in
              rLoop 0;
              colLoop (sps, csps, colOff + binFieldByteSize (ct, rep))
            end
        | colLoop _ = ()
    in
      if nrows > 0 then (
        colLoop (#schema s, chunkSchema, 0);
        let
          val mainVec = Word8Array.vector mainArr
        in
          #rowsWritten s := nextRows;
          addDatasumChunk (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s, mainVec);
          writeRawToWriter (#writer s, mainVec)
        end
      ) else ()
    end

  fun finishBinTable (s : table_stream) : unit =
    let
      val ctx = "FitsStream.finishBinTable"
      val () =
        if !(#finished s) then fail (AstroError.InvalidArgument, ctx, "table stream already finished")
        else ()
      val rw = !(#rowsWritten s)
      val () =
        case #expectedRows s of
          SOME exp =>
            if rw <> exp then fail (AstroError.InvalidArgument, ctx, "written row count does not match expectedRows")
            else ()
        | NONE => ()
      val heapVec = ByteBuf.toVector (#heapBuf s)
      val heapLen = Word8Vector.length heapVec
      val w = #writer s
      val seekable = writerCanSeek w
      val () =
        if heapLen > 0 andalso not seekable then
          fail (AstroError.InvalidArgument, ctx, "VLA PCOUNT > 0 requires a seekable non-gzip sink")
        else ()
      val () =
        if heapLen > 0 then (
          addDatasumChunk (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s, heapVec);
          writeRawToWriter (w, heapVec)
        ) else ()
      val totalDataBytes =
        IntInf.+ (IntInf.* (IntInf.fromInt rw, IntInf.fromInt (#rowBytes s)), IntInf.fromInt heapLen)
      val rem = IntInf.toInt (IntInf.mod (totalDataBytes, IntInf.fromInt blockBytes))
      val padLen = if totalDataBytes = 0 orelse rem = 0 then 0 else blockBytes - rem
      val () =
        if padLen > 0 then
          let
            val padVec = Word8Vector.tabulate (padLen, fn _ => 0w0)
          in
            addDatasumChunk (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s, padVec);
            writeRawToWriter (w, padVec)
          end
        else ()
      val () = flushDatasumTail (#datasumAcc s, #datasumRemBuf s, #datasumRemLen s)
      val () =
        if seekable then (
          patchStringInHeader (#headerArr s, #sink w, #headerStartPos s, #naxis2CardOff s, 10, formatFixed20Int (IntInf.fromInt rw));
          patchStringInHeader (#headerArr s, #sink w, #headerStartPos s, #pcountCardOff s, 10, formatFixed20Int (IntInf.fromInt heapLen));
          if #writeChecksums (#opts w) then
            let
              val dsum = !(#datasumAcc s)
              val dStr = padLeftSpaces (10, Word32.fmt StringCvt.DEC dsum)
              val () =
                case #datasumCardOff s of
                  SOME off => patchStringInHeader (#headerArr s, #sink w, #headerStartPos s, off, 11, dStr)
                | NONE => ()
              val hsum = addDatasumArr (#headerArr s)
              val cStr = Fits.encodeChecksum (Word32.notb (sum1c (hsum, dsum)))
            in
              case #checksumCardOff s of
                SOME off => patchStringInHeader (#headerArr s, #sink w, #headerStartPos s, off, 11, cStr)
              | NONE => ()
            end
          else ()
        ) else ()
    in
      #finished s := true;
      #active w := false
    end
end
