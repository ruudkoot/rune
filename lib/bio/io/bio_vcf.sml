(* Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model,
   streaming reader/writer (plain, GZIP, and BGZF), Tabix region queries,
   variant classification, and Tan et al. (2015) parsimonious left-normalization. *)

(* Implements: BIO_VCF *)
structure BioVcf :> BIO_VCF =
struct
  (* ---- Header Types ---- *)

  datatype field_number = datatype BioPopGen.field_number
  datatype field_type = datatype BioPopGen.field_type

  type field_meta = BioPopGen.field_meta
  type simple_meta = BioPopGen.simple_meta
  type contig_meta = BioPopGen.contig_meta
  type header = BioPopGen.vcf_header

  (* ---- Variant, Allele, Genotype & Typed INFO/FORMAT Values ---- *)

  datatype alt_allele = datatype BioPopGen.alt_allele

  datatype variant_kind =
      KindRef
    | KindSnv
    | KindMnv
    | KindIndel
    | KindSymbolic
    | KindBreakend
    | KindMixed

  type gt_allele = BioPopGen.gt_allele
  type genotype = BioPopGen.genotype

  datatype field_value = datatype BioPopGen.field_value

  type record = BioPopGen.variant_record

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type header_maps = {
    infoTypes : field_type StringMap.map,
    formatTypes : field_type StringMap.map
  }

  type reader = {
    cfg : read_config,
    auto : BioBgzf.auto_reader,
    hdr : header,
    maps : header_maps,
    lineNo : int ref,
    closed : bool ref
  }

  type writer = {
    hdr : header,
    sink : ByteSink.sink,
    closed : bool ref
  }

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  (* ---- Error Wrapping Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, lineOpt : int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = NONE
    }

  fun wrapExn (lineOpt : int option) (exn : exn) : 'a =
    case exn of
      BioError.BioError {kind, code, message, source, line, offset} =>
        (case (line, lineOpt) of
           (NONE, SOME ln) =>
             BioError.fail {kind = kind, code = code, message = message,
                            source = source, line = SOME ln, offset = offset}
         | _ => raise exn)
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          BioError.fail {kind = kind, code = code, message = message,
                         source = NONE, line = lineOpt, offset = SOME (IntInf.fromInt byteOffset)}
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", lineOpt)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line exceeds maxLineBytes", lineOpt)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", lineOpt)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, lineOpt)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in VCF", lineOpt)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in VCF", lineOpt)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", lineOpt)
    | _ => raise exn

  (* ---- Small String & Numeric Utilities ---- *)

  fun splitChar (sep : char, s : string) : string list =
    let
      val n = String.size s
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = sep then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun allDigits (s : string, start : int) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else Ascii.isDigit (String.sub (s, i)) andalso go (i + 1)
    in
      start < n andalso go start
    end

  fun parseIntField (s : string, label : string, lineOpt : int option) : int =
    let
      val n = String.size s
      val (neg, start) =
        if n > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+") then
          (String.sub (s, 0) = #"-", 1)
        else (false, 0)
    in
      if not (allDigits (s, start)) then
        failBio (BioError.Format, "INVALID_VCF_INT",
                 "invalid integer for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
      else
        let
          val magStr = String.extract (s, start, NONE)
          val v =
            if neg then
              case Int.fromString ("~" ^ magStr) of
                SOME x => x
              | NONE => failBio (BioError.Format, "INVALID_VCF_INT",
                                 "invalid integer for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
            else
              case Int.fromString magStr of
                SOME x => x
              | NONE => failBio (BioError.Format, "INVALID_VCF_INT",
                                 "invalid integer for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
        in
          v
        end
        handle Overflow =>
          failBio (BioError.Coordinate, "VCF_INT_OVERFLOW",
                   "integer overflow for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
    end

  fun parseInt64Field (s : string, label : string, lineOpt : int option) : Int64.int =
    let
      val n = String.size s
      val (neg, start) =
        if n > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+") then
          (String.sub (s, 0) = #"-", 1)
        else (false, 0)
    in
      if not (allDigits (s, start)) then
        failBio (BioError.Format, "INVALID_VCF_INT64",
                 "invalid 64-bit integer for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
      else
        let
          val magStr = String.extract (s, start, NONE)
          val fullStr = if neg then "~" ^ magStr else magStr
        in
          case Int64.fromString fullStr of
            SOME x => x
          | NONE => failBio (BioError.Format, "INVALID_VCF_INT64",
                             "invalid 64-bit integer for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
        end
        handle Overflow =>
          failBio (BioError.Coordinate, "VCF_INT64_OVERFLOW",
                   "64-bit integer overflow for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
    end

  fun parseRealField (s : string, label : string, lineOpt : int option) : real =
    let
      val lower = Ascii.toLower s
    in
      if lower = "nan" then 0.0 / 0.0
      else if lower = "inf" orelse lower = "+inf"
              orelse lower = "infinity" orelse lower = "+infinity" then 1.0 / 0.0
      else if lower = "-inf" orelse lower = "-infinity" then ~1.0 / 0.0
      else
        let
          val n = String.size s
          fun badFloat () =
            failBio (BioError.Format, "INVALID_VCF_FLOAT",
                     "invalid float for " ^ label ^ ": '" ^ s ^ "'", lineOpt)
          val () =
            if n = 0 then
              failBio (BioError.Format, "INVALID_VCF_FLOAT",
                       "empty float for " ^ label, lineOpt)
            else ()
          val (neg, i1) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun scanDigits i =
            if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanDigits (i + 1)
            else i
          val i2 = scanDigits i1
          val hasInt = i2 > i1
          val hasDot = i2 < n andalso String.sub (s, i2) = #"."
          val i3 = if hasDot then scanDigits (i2 + 1) else i2
          val hasFrac = hasDot andalso i3 > i2 + 1
          val () = if not (hasInt orelse hasFrac) then badFloat () else ()
          val hasExp =
            i3 < n andalso (String.sub (s, i3) = #"e" orelse String.sub (s, i3) = #"E")
          val (expNeg, expDigStart, i4) =
            if hasExp then
              let
                val e1 = i3 + 1
                val (en, e2) =
                  if e1 < n andalso String.sub (s, e1) = #"-" then (true, e1 + 1)
                  else if e1 < n andalso String.sub (s, e1) = #"+" then (false, e1 + 1)
                  else (false, e1)
                val e3 = scanDigits e2
                val () = if e3 = e2 then badFloat () else ()
              in
                (en, e2, e3)
              end
            else
              (false, i3, i3)
          val () = if i4 <> n then badFloat () else ()
          val cb = CharBuf.new (n + 3)
          val () = if neg then CharBuf.pushChar (cb, #"~") else ()
          val () =
            if hasInt then CharBuf.pushString (cb, String.substring (s, i1, i2 - i1))
            else CharBuf.pushChar (cb, #"0")
          val () =
            if hasDot then
              (CharBuf.pushChar (cb, #".");
               if hasFrac then CharBuf.pushString (cb, String.substring (s, i2 + 1, i3 - (i2 + 1)))
               else CharBuf.pushChar (cb, #"0"))
            else ()
          val () =
            if hasExp then
              (CharBuf.pushChar (cb, #"e");
               if expNeg then CharBuf.pushChar (cb, #"~") else ();
               CharBuf.pushString (cb, String.substring (s, expDigStart, n - expDigStart)))
            else ()
          val norm = CharBuf.toString cb
        in
          case Real.fromString norm of
            SOME x => x
          | NONE => badFloat ()
        end
    end

  fun formatInt (n : int) : string =
    if n < 0 then
      let
        val s = Int.toString n
      in
        if String.size s > 0 andalso String.sub (s, 0) = #"~" then
          "-" ^ String.extract (s, 1, NONE)
        else s
      end
    else Int.toString n

  fun formatReal (r : real) : string =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then
      if r < 0.0 then "-inf" else "inf"
    else
      let
        val raw = Real.toString r
        val n = String.size raw
        val cb = CharBuf.new n
        fun go i =
          if i >= n then CharBuf.toString cb
          else
            let val c = String.sub (raw, i) in
              CharBuf.pushChar (cb, if c = #"~" then #"-" else c);
              go (i + 1)
            end
      in
        go 0
      end

  (* ---- Record Lookup & Helpers ---- *)

  fun findAssoc ([], _ : string) = NONE
    | findAssoc ((k, v) :: rest, target) =
        if k = target then SOME v else findAssoc (rest, target)

  fun findInfo (item : record, key : string) : field_value option =
    findAssoc (#info item, key)

  fun findSampleFormat (item : record, sampleIdx : int, key : string) : field_value option =
    if sampleIdx < 0 orelse sampleIdx >= Vector.length (#samples item) then NONE
    else findAssoc (Vector.sub (#samples item, sampleIdx), key)

  fun recordRegion (item : record) : BioCoord.region =
    let
      val start = BioCoord.posToZero (#pos item)
      val refStop = Int64.+ (start, Int64.fromInt (String.size (#refAllele item)))
      val stop =
        case findInfo (item, "END") of
          SOME (ValInts (SOME endOne :: _)) =>
            let
              val end64 = Int64.fromInt endOne
            in
              if Int64.< (end64, start) then
                failBio (BioError.Coordinate, "INVALID_VCF_END",
                         "INFO/END (" ^ Int.toString endOne ^ ") precedes POS (" ^
                         Int64.toString (BioCoord.posToOne (#pos item)) ^ ")", NONE)
              else end64
            end
        | _ => refStop
      val span = BioCoord.fromZeroHalfOpen {start = start, stop = stop}
    in
      BioCoord.makeRegion {
        chrom = #chrom item,
        span = span,
        strand = BioCoord.Unstranded
      }
    end

  fun classifyAllele (refAllele : string, alt : alt_allele) : variant_kind =
    case alt of
      AltSymbolic _ => KindSymbolic
    | AltBreakend _ => KindBreakend
    | AltSpanningDel => KindIndel
    | AltNonRef => KindRef
    | AltBases bases =>
        let
          val rLen = String.size refAllele
          val aLen = String.size bases
        in
          if rLen <> aLen then KindIndel
          else if Ascii.eqIgnoreCase (refAllele, bases) then KindRef
          else if rLen = 1 then KindSnv
          else KindMnv
        end

  fun classify (item : record) : variant_kind =
    let
      val refA = #refAllele item
      val concreteAlts =
        List.filter (fn a => case a of AltNonRef => false | _ => true) (#altAlleles item)
    in
      case concreteAlts of
        [] => KindRef
      | first :: rest =>
          let
            val k0 = classifyAllele (refA, first)
            fun sameKind [] = k0
              | sameKind (a :: xs) =
                  if classifyAllele (refA, a) = k0 then sameKind xs
                  else KindMixed
          in
            sameKind rest
          end
    end

  (* ---- Genotype Parser & Formatter ---- *)

  fun parseGenotype (s : string) : genotype =
    let
      val n = String.size s
      val () =
        if n = 0 then
          failBio (BioError.Format, "EMPTY_GENOTYPE", "empty genotype string", NONE)
        else ()
      fun parseAlleleTok (tok : string) : int option =
        if tok = "." then NONE
        else if not (allDigits (tok, 0)) then
          failBio (BioError.Format, "INVALID_GENOTYPE",
                   "invalid allele index '" ^ tok ^ "' in genotype '" ^ s ^ "'", NONE)
        else
          (case Int.fromString tok of
             SOME idx =>
               if idx < 0 then
                 failBio (BioError.Format, "INVALID_GENOTYPE",
                          "negative allele index in genotype '" ^ s ^ "'", NONE)
               else SOME idx
           | NONE =>
               failBio (BioError.Format, "INVALID_GENOTYPE",
                        "invalid allele index in genotype '" ^ s ^ "'", NONE))
          handle Overflow =>
            failBio (BioError.Format, "INVALID_GENOTYPE",
                     "allele index overflow in genotype '" ^ s ^ "'", NONE)
      fun scan (tokStart : int, i : int, nextPhased : bool, acc : genotype) : genotype =
        if i >= n then
          let
            val tok = String.substring (s, tokStart, n - tokStart)
          in
            if tok = "" then
              failBio (BioError.Format, "INVALID_GENOTYPE",
                       "trailing separator in genotype '" ^ s ^ "'", NONE)
            else
              List.rev ({allele = parseAlleleTok tok, phased = nextPhased} :: acc)
          end
        else
          let val c = String.sub (s, i) in
            if c = #"/" orelse c = #"|" then
              let
                val tok = String.substring (s, tokStart, i - tokStart)
              in
                if tok = "" then
                  failBio (BioError.Format, "INVALID_GENOTYPE",
                           "empty allele before separator in genotype '" ^ s ^ "'", NONE)
                else
                  scan (i + 1, i + 1, c = #"|",
                        {allele = parseAlleleTok tok, phased = nextPhased} :: acc)
              end
            else
              scan (tokStart, i + 1, nextPhased, acc)
          end
    in
      scan (0, 0, false, [])
    end

  fun formatGenotype (gt : genotype) : string =
    let
      fun fmtAllele NONE = "."
        | fmtAllele (SOME i) = formatInt i
    in
      case gt of
        [] => "."
      | a0 :: rest =>
          let
            val cb = CharBuf.new 16
          in
            CharBuf.pushString (cb, fmtAllele (#allele a0));
            List.app (fn a =>
              (CharBuf.pushChar (cb, if #phased a then #"|" else #"/");
               CharBuf.pushString (cb, fmtAllele (#allele a)))) rest;
            CharBuf.toString cb
          end
    end

  (* ---- Tan, Abecasis & Kang (2015) Parsimonious Left-Normalization ---- *)

  fun normalize (fasta : BioFasta.indexed, item : record) : record =
    let
      val pos0 = BioCoord.posToZero (#pos item)
      val refStr = #refAllele item
      val refLen = String.size refStr
      val () =
        if refLen = 0 then
          failBio (BioError.Format, "EMPTY_REF_ALLELE", "REF allele must not be empty", NONE)
        else ()
      val refSpan = BioCoord.fromZeroHalfOpen {
        start = pos0,
        stop = Int64.+ (pos0, Int64.fromInt refLen)
      }
      val refReg = BioCoord.makeRegion {
        chrom = #chrom item,
        span = refSpan,
        strand = BioCoord.Unstranded
      }
      val fastaRef =
        BioSeq.toString (BioFasta.fetch (fasta, refReg))
        handle exn => wrapExn NONE exn
      val () =
        if not (Ascii.eqIgnoreCase (fastaRef, refStr)) then
          failBio (BioError.ReferenceMismatch, "REFERENCE_MISMATCH",
                   "VCF REF allele '" ^ refStr ^ "' disagrees with reference '" ^ fastaRef ^
                   "' at " ^ #chrom item ^ ":" ^ Int64.toString (BioCoord.posToOne (#pos item)),
                   NONE)
        else ()
      fun allConcrete ([], acc) = SOME (List.rev acc)
        | allConcrete (AltBases b :: rest, acc) =
            if b = "" then NONE else allConcrete (rest, b :: acc)
        | allConcrete (_ :: _, _) = NONE
    in
      case allConcrete (#altAlleles item, []) of
        NONE => item
      | SOME [] => item
      | SOME alts =>
          let
            val zero64 = Int64.fromInt 0
            val one64 = Int64.fromInt 1
            fun lastCharUpper (s : string) : char =
              Ascii.toUpperChar (String.sub (s, String.size s - 1))
            fun firstCharUpper (s : string) : char =
              Ascii.toUpperChar (String.sub (s, 0))
            fun dropLast (s : string) : string =
              String.substring (s, 0, String.size s - 1)
            fun dropFirst (s : string) : string =
              String.extract (s, 1, NONE)
            fun allSameLast (xs : string list) : bool =
              case xs of
                [] => false
              | x :: rest =>
                  let val c = lastCharUpper x in
                    List.all (fn y => lastCharUpper y = c) rest
                  end
            fun allSameFirst (xs : string list) : bool =
              case xs of
                [] => false
              | x :: rest =>
                  let val c = firstCharUpper x in
                    List.all (fn y => firstCharUpper y = c) rest
                  end
            fun allIdentical (xs : string list) : bool =
              case xs of
                [] => true
              | x :: rest => List.all (fn y => Ascii.eqIgnoreCase (x, y)) rest
            fun fetchPrevBase (p : Int64.int) : string =
              let
                val prevP = Int64.- (p, one64)
                val sp = BioCoord.fromZeroHalfOpen {start = prevP, stop = p}
                val reg = BioCoord.makeRegion {
                  chrom = #chrom item,
                  span = sp,
                  strand = BioCoord.Unstranded
                }
              in
                BioSeq.toString (BioFasta.fetch (fasta, reg))
                handle exn => wrapExn NONE exn
              end
            fun rightLoop (curPos : Int64.int, alleles : string list) : Int64.int * string list =
              if not (allSameLast alleles) then (curPos, alleles)
              else if List.exists (fn a => String.size a = 1) alleles then
                if Int64.<= (curPos, zero64) then (curPos, alleles)
                else if allIdentical alleles then (curPos, alleles)
                else
                  let
                    val base = fetchPrevBase curPos
                    val extended = List.map (fn a => base ^ a) alleles
                    val trimmed = List.map dropLast extended
                  in
                    rightLoop (Int64.- (curPos, one64), trimmed)
                  end
              else
                rightLoop (curPos, List.map dropLast alleles)
            fun leftLoop (curPos : Int64.int, alleles : string list) : Int64.int * string list =
              if List.all (fn a => String.size a >= 2) alleles andalso allSameFirst alleles then
                leftLoop (Int64.+ (curPos, one64), List.map dropFirst alleles)
              else
                (curPos, alleles)
            val (p1, a1) = rightLoop (pos0, refStr :: alts)
            val (p2, a2) = leftLoop (p1, a1)
          in
            case a2 of
              newRef :: newAlts =>
                {chrom = #chrom item,
                 pos = BioCoord.posFromZero p2,
                 ids = #ids item,
                 refAllele = newRef,
                 altAlleles = List.map AltBases newAlts,
                 qual = #qual item,
                 filters = #filters item,
                 info = #info item,
                 formatKeys = #formatKeys item,
                 samples = #samples item}
            | [] => item
          end
    end

  (* ---- Header Parsing & Formatting ---- *)

  fun parseStructuredAttrs (raw : string, lineOpt : int option) : (string * string) list =
    let
      val n = String.size raw
      val () =
        if n < 2 orelse String.sub (raw, 0) <> #"<" orelse String.sub (raw, n - 1) <> #">" then
          failBio (BioError.Format, "INVALID_META_STRUCT",
                   "structured VCF meta value must be enclosed in '<...>': '" ^ raw ^ "'", lineOpt)
        else ()
      val inner = String.substring (raw, 1, n - 2)
      val m = String.size inner
      fun parseKey (i : int, cb : CharBuf.t) : string * int =
        if i >= m then
          failBio (BioError.Format, "INVALID_META_KEY",
                   "expected '=' after key in structured VCF meta line", lineOpt)
        else
          let val c = String.sub (inner, i) in
            if c = #"=" then
              let val k = Ascii.trim (CharBuf.toString cb) in
                if k = "" then
                  failBio (BioError.Format, "EMPTY_META_KEY",
                           "empty key in structured VCF meta line", lineOpt)
                else (k, i + 1)
              end
            else if c = #"," then
              failBio (BioError.Format, "INVALID_META_KEY",
                       "unexpected ',' before '=' in structured VCF meta line", lineOpt)
            else
              (CharBuf.pushChar (cb, c); parseKey (i + 1, cb))
          end
      fun parseQuotedVal (i : int, cb : CharBuf.t) : string * int =
        if i >= m then
          failBio (BioError.Format, "UNTERMINATED_META_QUOTE",
                   "unterminated quoted string in VCF meta line", lineOpt)
        else
          let val c = String.sub (inner, i) in
            if c = #"\\" then
              if i + 1 >= m then
                failBio (BioError.Format, "UNTERMINATED_META_ESCAPE",
                         "trailing backslash in VCF meta line", lineOpt)
              else
                let val nextC = String.sub (inner, i + 1) in
                  CharBuf.pushChar (cb, nextC);
                  parseQuotedVal (i + 2, cb)
                end
            else if c = #"\"" then
              let val nextI = i + 1 in
                if nextI < m andalso String.sub (inner, nextI) <> #"," then
                  failBio (BioError.Format, "TRAILING_META_CHARS",
                           "expected ',' after closing quote in VCF meta line", lineOpt)
                else
                  (CharBuf.toString cb, if nextI < m then nextI + 1 else nextI)
              end
            else
              (CharBuf.pushChar (cb, c); parseQuotedVal (i + 1, cb))
          end
      fun parseUnquotedVal (i : int, cb : CharBuf.t) : string * int =
        if i >= m then (CharBuf.toString cb, i)
        else
          let val c = String.sub (inner, i) in
            if c = #"," then (CharBuf.toString cb, i + 1)
            else (CharBuf.pushChar (cb, c); parseUnquotedVal (i + 1, cb))
          end
      fun loop (i : int, acc : (string * string) list) : (string * string) list =
        if i >= m then List.rev acc
        else
          let
            val (k, valStart) = parseKey (i, CharBuf.new 16)
            val (v, nextI) =
              if valStart < m andalso String.sub (inner, valStart) = #"\"" then
                parseQuotedVal (valStart + 1, CharBuf.new 32)
              else
                parseUnquotedVal (valStart, CharBuf.new 32)
          in
            loop (nextI, (k, v) :: acc)
          end
    in
      if m = 0 then [] else loop (0, [])
    end

  fun parseFieldNumber (s : string, lineOpt : int option) : field_number =
    if s = "A" then NumAllele
    else if s = "R" then NumRefAllele
    else if s = "G" then NumGenotype
    else if s = "." then NumUnknown
    else
      let val n = parseIntField (s, "Number", lineOpt) in
        if n < 0 then
          failBio (BioError.Format, "INVALID_FIELD_NUMBER",
                   "negative VCF Number=" ^ s, lineOpt)
        else NumFixed n
      end

  fun parseFieldType (s : string, lineOpt : int option) : field_type =
    case s of
      "Integer" => TypeInteger
    | "Float" => TypeFloat
    | "Flag" => TypeFlag
    | "Character" => TypeCharacter
    | "String" => TypeString
    | _ =>
        failBio (BioError.Format, "INVALID_FIELD_TYPE",
                 "unsupported VCF Type=" ^ s, lineOpt)

  fun takeAttr (key : string, attrs : (string * string) list)
      : string option * (string * string) list =
    let
      fun go ([], acc) = (NONE, List.rev acc)
        | go ((k, v) :: rest, acc) =
            if k = key then (SOME v, List.rev acc @ rest)
            else go (rest, (k, v) :: acc)
    in
      go (attrs, [])
    end

  fun parseFieldMeta (kindName : string, mode : BioError.parse_mode, rawVal : string, lineOpt : int option) : field_meta =
    let
      val attrs0 = parseStructuredAttrs (rawVal, lineOpt)
      val (idOpt, attrs1) = takeAttr ("ID", attrs0)
      val (numOpt, attrs2) = takeAttr ("Number", attrs1)
      val (typOpt, attrs3) = takeAttr ("Type", attrs2)
      val (descOpt, extra) = takeAttr ("Description", attrs3)
      val id =
        case idOpt of
          SOME s =>
            if s = "" then failBio (BioError.Format, "EMPTY_META_ID", kindName ^ " has empty ID", lineOpt)
            else s
        | NONE => failBio (BioError.Format, "MISSING_META_ID", kindName ^ " missing ID", lineOpt)
      val number =
        case numOpt of
          SOME s => parseFieldNumber (s, lineOpt)
        | NONE => failBio (BioError.Format, "MISSING_META_NUMBER", kindName ^ " missing Number", lineOpt)
      val fieldType =
        case typOpt of
          SOME s => parseFieldType (s, lineOpt)
        | NONE => failBio (BioError.Format, "MISSING_META_TYPE", kindName ^ " missing Type", lineOpt)
      val () =
        if mode = BioError.Strict andalso fieldType = TypeFlag then
          if kindName = "FORMAT" then
            failBio (BioError.Format, "INVALID_FORMAT_FLAG",
                     "VCF FORMAT field '" ^ id ^ "' cannot have Type=Flag", lineOpt)
          else if number <> NumFixed 0 then
            failBio (BioError.Format, "INVALID_FLAG_NUMBER",
                     "VCF INFO Flag field '" ^ id ^ "' must have Number=0", lineOpt)
          else ()
        else ()
      val description = case descOpt of SOME d => d | NONE => ""
    in
      {id = id,
       number = number,
       fieldType = fieldType,
       description = description,
       extra = extra}
    end

  fun parseSimpleMeta (kindName : string, mode : BioError.parse_mode, rawVal : string, lineOpt : int option)
      : simple_meta =
    let
      val attrs0 = parseStructuredAttrs (rawVal, lineOpt)
      val (idOpt, attrs1) = takeAttr ("ID", attrs0)
      val (descOpt, extra) = takeAttr ("Description", attrs1)
      val id =
        case idOpt of
          SOME s =>
            if s = "" then failBio (BioError.Format, "EMPTY_META_ID", kindName ^ " has empty ID", lineOpt)
            else s
        | NONE => failBio (BioError.Format, "MISSING_META_ID", kindName ^ " missing ID", lineOpt)
      val description =
        case descOpt of
          SOME d => d
        | NONE =>
            case mode of
              BioError.Lenient => ""
            | BioError.Strict =>
                failBio (BioError.Format, "MISSING_META_DESC", kindName ^ " missing Description", lineOpt)
    in
      {id = id, description = description, extra = extra}
    end

  fun parseContigMeta (rawVal : string, lineOpt : int option) : contig_meta =
    let
      val attrs0 = parseStructuredAttrs (rawVal, lineOpt)
      val (idOpt, attrs1) = takeAttr ("ID", attrs0)
      val (lenOpt, extra) = takeAttr ("length", attrs1)
      val id =
        case idOpt of
          SOME s =>
            if s = "" then failBio (BioError.Format, "EMPTY_CONTIG_ID", "contig has empty ID", lineOpt)
            else s
        | NONE => failBio (BioError.Format, "MISSING_CONTIG_ID", "contig missing ID", lineOpt)
      val length =
        case lenOpt of
          NONE => NONE
        | SOME s =>
            let val lenVal = parseInt64Field (s, "contig.length", lineOpt) in
              if Int64.< (lenVal, Int64.fromInt 0) then
                failBio (BioError.Coordinate, "NEGATIVE_CONTIG_LEN",
                         "contig length must be >= 0, got " ^ s, lineOpt)
              else SOME lenVal
            end
    in
      {id = id, length = length, extra = extra}
    end

  fun parseChromHeaderLine (line : string, lineOpt : int option) : string vector =
    let
      val cols = splitChar (#"\t", line)
    in
      case cols of
        "#CHROM" :: "POS" :: "ID" :: "REF" :: "ALT" :: "QUAL" :: "FILTER" :: "INFO" :: rest =>
          (case rest of
             [] => Vector.fromList []
           | "FORMAT" :: sampleNames =>
               (if List.exists (fn s => s = "") sampleNames then
                  failBio (BioError.Format, "EMPTY_SAMPLE_NAME",
                           "empty sample name in #CHROM header", lineOpt)
                else ();
                Vector.fromList sampleNames)
           | _ =>
               failBio (BioError.Format, "MISSING_FORMAT_COLUMN",
                        "column 9 of #CHROM header must be FORMAT when samples are present", lineOpt))
      | _ =>
          failBio (BioError.Format, "INVALID_CHROM_HEADER",
                   "invalid #CHROM header columns", lineOpt)
    end

  type header_acc = {
    fileFormat : string option,
    contigs : contig_meta list,
    filters : simple_meta list,
    infos : field_meta list,
    formats : field_meta list,
    alts : simple_meta list,
    otherMeta : (string * string) list,
    samples : string vector option,
    headerBytes : IntInf.int
  }

  val emptyHeaderAcc : header_acc = {
    fileFormat = NONE,
    contigs = [],
    filters = [],
    infos = [],
    formats = [],
    alts = [],
    otherMeta = [],
    samples = NONE,
    headerBytes = IntInf.fromInt 0
  }

  fun checkHeaderBytes (lim : BioLimits.limits, bytes : IntInf.int, lineOpt : int option) : unit =
    case #maxHeaderBytes lim of
      NONE => ()
    | SOME cap =>
        if IntInf.> (bytes, cap) then
          failBio (BioError.LimitExceeded, "HEADER_LIMIT_EXCEEDED",
                   "VCF header size (" ^ IntInf.toString bytes ^
                   ") exceeds maxHeaderBytes (" ^ IntInf.toString cap ^ ")", lineOpt)
        else ()

  fun splitKeyValFirstEq (s : string) : (string * string) option =
    let
      val n = String.size s
      fun find i =
        if i >= n then NONE
        else if String.sub (s, i) = #"=" then
          SOME (String.substring (s, 0, i), String.extract (s, i + 1, NONE))
        else find (i + 1)
    in
      find 0
    end

  fun stepHeaderLine (cfg : read_config, line : string, lineNo : int, acc : header_acc)
      : header_acc * bool =
    let
      val lineLen = String.size line
      val () =
        case #maxLineBytes (#limits cfg) of
          NONE => ()
        | SOME cap =>
            if lineLen > cap then
              failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                       "VCF header line exceeds maxLineBytes", SOME lineNo)
            else ()
      val newBytes = IntInf.+ (#headerBytes acc, IntInf.fromInt (lineLen + 1))
      val () = checkHeaderBytes (#limits cfg, newBytes, SOME lineNo)
      val accB = {
        fileFormat = #fileFormat acc,
        contigs = #contigs acc,
        filters = #filters acc,
        infos = #infos acc,
        formats = #formats acc,
        alts = #alts acc,
        otherMeta = #otherMeta acc,
        samples = #samples acc,
        headerBytes = newBytes
      }
    in
      if line = "" then
        case #mode cfg of
          BioError.Lenient => (accB, false)
        | BioError.Strict =>
            failBio (BioError.Format, "EMPTY_HEADER_LINE",
                     "unexpected empty line in VCF header", SOME lineNo)
      else if Ascii.startsWith {prefix = "##", text = line} then
        let
          val body = String.extract (line, 2, NONE)
        in
          case splitKeyValFirstEq body of
            NONE =>
              (case #mode cfg of
                 BioError.Lenient =>
                   ({fileFormat = #fileFormat accB,
                     contigs = #contigs accB,
                     filters = #filters accB,
                     infos = #infos accB,
                     formats = #formats accB,
                     alts = #alts accB,
                     otherMeta = (body, "") :: #otherMeta accB,
                     samples = #samples accB,
                     headerBytes = #headerBytes accB}, false)
               | BioError.Strict =>
                   failBio (BioError.Format, "INVALID_META_LINE",
                            "VCF meta line missing '=': '" ^ line ^ "'", SOME lineNo))
          | SOME (key, value) =>
              if key = "fileformat" then
                let
                  val () =
                    if #mode cfg = BioError.Strict andalso not (Ascii.startsWith {prefix = "VCFv4.", text = value}) then
                      failBio (BioError.Unsupported, "UNSUPPORTED_VCF_VERSION",
                               "unsupported VCF fileformat '" ^ value ^ "'", SOME lineNo)
                    else ()
                in
                  ({fileFormat = SOME value,
                    contigs = #contigs accB,
                    filters = #filters accB,
                    infos = #infos accB,
                    formats = #formats accB,
                    alts = #alts accB,
                    otherMeta = #otherMeta accB,
                    samples = #samples accB,
                    headerBytes = #headerBytes accB}, false)
                end
              else if key = "contig" then
                let val cm = parseContigMeta (value, SOME lineNo) in
                  ({fileFormat = #fileFormat accB,
                    contigs = cm :: #contigs accB,
                    filters = #filters accB,
                    infos = #infos accB,
                    formats = #formats accB,
                    alts = #alts accB,
                    otherMeta = #otherMeta accB,
                    samples = #samples accB,
                    headerBytes = #headerBytes accB}, false)
                end
              else if key = "FILTER" then
                let val fm = parseSimpleMeta ("FILTER", #mode cfg, value, SOME lineNo) in
                  ({fileFormat = #fileFormat accB,
                    contigs = #contigs accB,
                    filters = fm :: #filters accB,
                    infos = #infos accB,
                    formats = #formats accB,
                    alts = #alts accB,
                    otherMeta = #otherMeta accB,
                    samples = #samples accB,
                    headerBytes = #headerBytes accB}, false)
                end
              else if key = "INFO" then
                let val im = parseFieldMeta ("INFO", #mode cfg, value, SOME lineNo) in
                  ({fileFormat = #fileFormat accB,
                    contigs = #contigs accB,
                    filters = #filters accB,
                    infos = im :: #infos accB,
                    formats = #formats accB,
                    alts = #alts accB,
                    otherMeta = #otherMeta accB,
                    samples = #samples accB,
                    headerBytes = #headerBytes accB}, false)
                end
              else if key = "FORMAT" then
                let val fm = parseFieldMeta ("FORMAT", #mode cfg, value, SOME lineNo) in
                  ({fileFormat = #fileFormat accB,
                    contigs = #contigs accB,
                    filters = #filters accB,
                    infos = #infos accB,
                    formats = fm :: #formats accB,
                    alts = #alts accB,
                    otherMeta = #otherMeta accB,
                    samples = #samples accB,
                    headerBytes = #headerBytes accB}, false)
                end
              else if key = "ALT" then
                let val am = parseSimpleMeta ("ALT", #mode cfg, value, SOME lineNo) in
                  ({fileFormat = #fileFormat accB,
                    contigs = #contigs accB,
                    filters = #filters accB,
                    infos = #infos accB,
                    formats = #formats accB,
                    alts = am :: #alts accB,
                    otherMeta = #otherMeta accB,
                    samples = #samples accB,
                    headerBytes = #headerBytes accB}, false)
                end
              else
                ({fileFormat = #fileFormat accB,
                  contigs = #contigs accB,
                  filters = #filters accB,
                  infos = #infos accB,
                  formats = #formats accB,
                  alts = #alts accB,
                  otherMeta = (key, value) :: #otherMeta accB,
                  samples = #samples accB,
                  headerBytes = #headerBytes accB}, false)
        end
      else if Ascii.startsWith {prefix = "#CHROM", text = line} then
        let
          val samples = parseChromHeaderLine (line, SOME lineNo)
        in
          ({fileFormat = #fileFormat accB,
            contigs = #contigs accB,
            filters = #filters accB,
            infos = #infos accB,
            formats = #formats accB,
            alts = #alts accB,
            otherMeta = #otherMeta accB,
            samples = SOME samples,
            headerBytes = #headerBytes accB}, true)
        end
      else
        failBio (BioError.Format, "MISSING_CHROM_HEADER",
                 "expected '##' meta line or '#CHROM' header line, got '" ^ line ^ "'", SOME lineNo)
    end

  fun finalizeHeader (cfg : read_config, acc : header_acc, lineOpt : int option) : header =
    let
      val ff =
        case #fileFormat acc of
          SOME s => s
        | NONE =>
            case #mode cfg of
              BioError.Lenient => "VCFv4.2"
            | BioError.Strict =>
                failBio (BioError.Format, "MISSING_FILEFORMAT",
                         "VCF header missing mandatory ##fileformat line", lineOpt)
      val samples =
        case #samples acc of
          SOME s => s
        | NONE =>
            failBio (BioError.Format, "MISSING_CHROM_HEADER",
                     "VCF header missing mandatory #CHROM line", lineOpt)
    in
      {fileFormat = ff,
       contigs = Vector.fromList (List.rev (#contigs acc)),
       filters = List.rev (#filters acc),
       infos = List.rev (#infos acc),
       formats = List.rev (#formats acc),
       alts = List.rev (#alts acc),
       otherMeta = List.rev (#otherMeta acc),
       samples = samples}
    end

  fun splitLinesForHeader (text : string) : string list =
    let
      val n = String.size text
      fun stripCr (s : string) : string =
        let val m = String.size s in
          if m > 0 andalso String.sub (s, m - 1) = #"\r" then
            String.substring (s, 0, m - 1)
          else s
        end
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          if start = n then List.rev acc
          else List.rev (stripCr (String.substring (text, start, n - start)) :: acc)
        else if String.sub (text, i) = #"\n" then
          loop (i + 1, i + 1, stripCr (String.substring (text, start, i - start)) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun parseHeader (cfg : read_config) (text : string) : header =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesForHeader text
      fun loop ([], lineNo, acc) = finalizeHeader (cfg, acc, SOME lineNo)
        | loop (l :: ls, lineNo, acc) =
            let val (acc', done) = stepHeaderLine (cfg, l, lineNo, acc) in
              if done then finalizeHeader (cfg, acc', SOME lineNo)
              else loop (ls, lineNo + 1, acc')
            end
    in
      loop (lines, 1, emptyHeaderAcc)
    end

  fun quoteString (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new (n + 4)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if c = #"\"" orelse c = #"\\" then
              (CharBuf.pushChar (cb, #"\\"); CharBuf.pushChar (cb, c))
            else
              CharBuf.pushChar (cb, c);
            loop (i + 1)
          end
    in
      CharBuf.pushChar (cb, #"\"");
      loop 0;
      CharBuf.pushChar (cb, #"\"");
      CharBuf.toString cb
    end

  fun needsQuoting (v : string) : bool =
    let
      val n = String.size v
      fun check i =
        if i >= n then false
        else
          let val c = String.sub (v, i) in
            c = #"," orelse c = #"\"" orelse c = #"\\" orelse c = #"<"
            orelse c = #">" orelse c = #"=" orelse Ascii.isSpace c
            orelse check (i + 1)
          end
    in
      n = 0 orelse check 0
    end

  fun formatAttrValue (v : string) : string =
    if needsQuoting v then quoteString v else v

  fun formatExtra (extra : (string * string) list) : string =
    case extra of
      [] => ""
    | _ =>
        "," ^ String.concatWith "," (List.map (fn (k, v) => k ^ "=" ^ formatAttrValue v) extra)

  fun formatFieldNumber NumAllele = "A"
    | formatFieldNumber NumRefAllele = "R"
    | formatFieldNumber NumGenotype = "G"
    | formatFieldNumber NumUnknown = "."
    | formatFieldNumber (NumFixed n) = formatInt n

  fun formatFieldType TypeInteger = "Integer"
    | formatFieldType TypeFloat = "Float"
    | formatFieldType TypeFlag = "Flag"
    | formatFieldType TypeCharacter = "Character"
    | formatFieldType TypeString = "String"

  fun formatHeader (hdr : header) : string =
    let
      val cb = CharBuf.new 512
      val ff = if #fileFormat hdr = "" then "VCFv4.3" else #fileFormat hdr
      val () = CharBuf.pushString (cb, "##fileformat=" ^ ff ^ "\n")
      val () = List.app (fn (f : simple_meta) =>
        CharBuf.pushString (cb,
          "##FILTER=<ID=" ^ #id f ^
          ",Description=" ^ quoteString (#description f) ^
          formatExtra (#extra f) ^ ">\n")) (#filters hdr)
      val () = List.app (fn (m : field_meta) =>
        CharBuf.pushString (cb,
          "##INFO=<ID=" ^ #id m ^
          ",Number=" ^ formatFieldNumber (#number m) ^
          ",Type=" ^ formatFieldType (#fieldType m) ^
          ",Description=" ^ quoteString (#description m) ^
          formatExtra (#extra m) ^ ">\n")) (#infos hdr)
      val () = List.app (fn (m : field_meta) =>
        CharBuf.pushString (cb,
          "##FORMAT=<ID=" ^ #id m ^
          ",Number=" ^ formatFieldNumber (#number m) ^
          ",Type=" ^ formatFieldType (#fieldType m) ^
          ",Description=" ^ quoteString (#description m) ^
          formatExtra (#extra m) ^ ">\n")) (#formats hdr)
      val () = List.app (fn (a : simple_meta) =>
        CharBuf.pushString (cb,
          "##ALT=<ID=" ^ #id a ^
          ",Description=" ^ quoteString (#description a) ^
          formatExtra (#extra a) ^ ">\n")) (#alts hdr)
      val () = Vector.app (fn (c : contig_meta) =>
        let
          val lenPart =
            case #length c of
              SOME l => ",length=" ^ Int64.toString l
            | NONE => ""
        in
          CharBuf.pushString (cb,
            "##contig=<ID=" ^ #id c ^ lenPart ^ formatExtra (#extra c) ^ ">\n")
        end) (#contigs hdr)
      val () = List.app (fn (k, v) =>
        CharBuf.pushString (cb, "##" ^ k ^ "=" ^ v ^ "\n")) (#otherMeta hdr)
      val () = CharBuf.pushString (cb, "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO")
      val nSamples = Vector.length (#samples hdr)
      val () =
        if nSamples > 0 then
          (CharBuf.pushString (cb, "\tFORMAT");
           Vector.app (fn s => CharBuf.pushString (cb, "\t" ^ s)) (#samples hdr))
        else ()
      val () = CharBuf.pushChar (cb, #"\n")
    in
      CharBuf.toString cb
    end

  fun buildHeaderMaps (hdr : header) : header_maps =
    let
      val infoTypes0 = StringMap.insert (StringMap.empty, "END", TypeInteger)
      val infoTypes =
        List.foldl (fn (m : field_meta, acc) => StringMap.insert (acc, #id m, #fieldType m))
                   infoTypes0 (#infos hdr)
      val formatTypes =
        List.foldl (fn (m : field_meta, acc) => StringMap.insert (acc, #id m, #fieldType m))
                   StringMap.empty (#formats hdr)
    in
      {infoTypes = infoTypes, formatTypes = formatTypes}
    end

  (* ---- Record Parsing & Formatting ---- *)

  fun hasBracket (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then false
        else
          let val c = String.sub (s, i) in
            c = #"[" orelse c = #"]" orelse go (i + 1)
          end
    in
      go 0
    end

  fun parseAltAllele (tok : string, lineOpt : int option) : alt_allele =
    let
      val n = String.size tok
    in
      if n = 0 then
        failBio (BioError.Format, "EMPTY_ALT_ALLELE", "empty ALT allele", lineOpt)
      else if tok = "*" then AltSpanningDel
      else if tok = "<NON_REF>" orelse tok = "<*>" then AltNonRef
      else if n >= 3 andalso String.sub (tok, 0) = #"<" andalso String.sub (tok, n - 1) = #">" then
        AltSymbolic tok
      else if hasBracket tok orelse (n >= 2 andalso (String.sub (tok, 0) = #"." orelse String.sub (tok, n - 1) = #".")) then
        AltBreakend tok
      else
        AltBases tok
    end

  fun formatAltAllele (alt : alt_allele) : string =
    case alt of
      AltBases s => s
    | AltSymbolic s =>
        let val n = String.size s in
          if n >= 2 andalso String.sub (s, 0) = #"<" andalso String.sub (s, n - 1) = #">" then s
          else "<" ^ s ^ ">"
        end
    | AltBreakend s => s
    | AltSpanningDel => "*"
    | AltNonRef => "<NON_REF>"

  fun parseTypedValueList (ft : field_type, valStr : string, key : string, lineOpt : int option)
      : field_value =
    let
      val parts = splitChar (#",", valStr)
    in
      case ft of
        TypeFlag =>
          if valStr = "" orelse valStr = "1" orelse Ascii.eqIgnoreCase (valStr, "true") then ValFlag
          else failBio (BioError.Format, "INVALID_FLAG_VALUE",
                        "Flag field '" ^ key ^ "' must not have value '" ^ valStr ^ "'", lineOpt)
      | TypeInteger =>
          ValInts (List.map (fn p =>
            if p = "." then NONE else SOME (parseIntField (p, key, lineOpt))) parts)
      | TypeFloat =>
          ValFloats (List.map (fn p =>
            if p = "." then NONE else SOME (parseRealField (p, key, lineOpt))) parts)
      | TypeCharacter =>
          ValChars (List.map (fn p =>
            if p = "." then NONE
            else if String.size p = 1 then SOME (String.sub (p, 0))
            else failBio (BioError.Format, "INVALID_CHAR_VALUE",
                          "Character field '" ^ key ^ "' expected 1-char value, got '" ^ p ^ "'",
                          lineOpt)) parts)
      | TypeString =>
          ValStrings (List.map (fn p => if p = "." then NONE else SOME p) parts)
    end

  fun parseInfoField (cfg : read_config, maps : header_maps, infoStr : string, lineOpt : int option)
      : (string * field_value) list =
    if infoStr = "." then []
    else
      let
        val items = splitChar (#";", infoStr)
        fun parseOne (entry : string) : string * field_value =
          case splitKeyValFirstEq entry of
            NONE =>
              (if entry = "" then
                 failBio (BioError.Format, "EMPTY_INFO_KEY", "empty key in VCF INFO", lineOpt)
               else ();
               case StringMap.find (#infoTypes maps, entry) of
                 SOME TypeFlag => (entry, ValFlag)
               | NONE => (entry, ValFlag)
               | SOME _ =>
                   case #mode cfg of
                     BioError.Lenient => (entry, ValFlag)
                   | BioError.Strict =>
                       failBio (BioError.Format, "MISSING_INFO_VALUE",
                                "non-Flag INFO key '" ^ entry ^ "' missing '='", lineOpt))
          | SOME (k, v) =>
              let
                val ft =
                  case StringMap.find (#infoTypes maps, k) of
                    SOME t => t
                  | NONE => TypeString
              in
                (k, parseTypedValueList (ft, v, k, lineOpt))
              end
      in
        List.map parseOne items
      end

  fun parseSampleFields (cfg : read_config, maps : header_maps, formatKeys : string list,
                         sampleStr : string, lineOpt : int option) : (string * field_value) list =
    let
      val vals = splitChar (#":", sampleStr)
      fun pairUp ([], _) = []
        | pairUp (_, []) = []
        | pairUp (k :: ks, v :: vs) =
            let
              val fv =
                if k = "GT" then
                  (ValGenotype (parseGenotype v)
                   handle exn => wrapExn lineOpt exn)
                else
                  let
                    val ft =
                      case StringMap.find (#formatTypes maps, k) of
                        SOME t => t
                      | NONE => TypeString
                  in
                    parseTypedValueList (ft, v, k, lineOpt)
                  end
            in
              (k, fv) :: pairUp (ks, vs)
            end
    in
      if #mode cfg = BioError.Strict andalso List.length vals > List.length formatKeys then
        failBio (BioError.Format, "EXTRA_SAMPLE_FIELDS",
                 "sample column has more ':'-separated values than FORMAT keys", lineOpt)
      else
        pairUp (formatKeys, vals)
    end

  fun checkValidRefBases (mode : BioError.parse_mode, refStr : string, lineOpt : int option) : unit =
    let
      val n = String.size refStr
      val () =
        if n = 0 orelse refStr = "." then
          failBio (BioError.Format, "INVALID_VCF_REF", "VCF REF allele must be non-empty bases", lineOpt)
        else ()
      fun okChar c =
        case mode of
          BioError.Strict =>
            c = #"A" orelse c = #"C" orelse c = #"G" orelse c = #"T" orelse c = #"N" orelse
            c = #"a" orelse c = #"c" orelse c = #"g" orelse c = #"t" orelse c = #"n"
        | BioError.Lenient =>
            Ascii.isAlpha c
      fun go i =
        if i >= n then ()
        else if okChar (String.sub (refStr, i)) then go (i + 1)
        else
          failBio (BioError.Alphabet, "INVALID_VCF_REF_BASE",
                   "invalid base '" ^ Char.toString (String.sub (refStr, i)) ^
                   "' in VCF REF allele '" ^ refStr ^ "'", lineOpt)
    in
      go 0
    end

  fun parseRecordLine (cfg : read_config, hdr : header, maps : header_maps,
                       line : string, lineNo : int) : record =
    let
      val () =
        case #maxRecordBytes (#limits cfg) of
          NONE => ()
        | SOME cap =>
            if IntInf.> (IntInf.fromInt (String.size line), cap) then
              failBio (BioError.LimitExceeded, "RECORD_LIMIT_EXCEEDED",
                       "VCF record line exceeds maxRecordBytes", SOME lineNo)
            else ()
      val cols = splitChar (#"\t", line)
      val nSamples = Vector.length (#samples hdr)
    in
      case cols of
        chrom :: posStr :: idStr :: refStr :: altStr :: qualStr :: filterStr :: infoStr :: rest =>
          let
            val () =
              if chrom = "" orelse chrom = "." then
                failBio (BioError.Format, "INVALID_VCF_CHROM",
                         "invalid VCF CHROM '" ^ chrom ^ "'", SOME lineNo)
              else ()
            val pos1 = parseInt64Field (posStr, "POS", SOME lineNo)
            val pos = BioCoord.posFromOne pos1
            val ids = if idStr = "." then [] else splitChar (#";", idStr)
            val () = checkValidRefBases (#mode cfg, refStr, SOME lineNo)
            val altAlleles =
              if altStr = "." then []
              else List.map (fn a => parseAltAllele (a, SOME lineNo)) (splitChar (#",", altStr))
            val qual =
              if qualStr = "." then NONE
              else SOME (parseRealField (qualStr, "QUAL", SOME lineNo))
            val filters = if filterStr = "." then [] else splitChar (#";", filterStr)
            val info = parseInfoField (cfg, maps, infoStr, SOME lineNo)
            val (formatKeys, samples) =
              case rest of
                [] =>
                  if nSamples > 0 andalso #mode cfg = BioError.Strict then
                    failBio (BioError.Format, "MISSING_SAMPLE_COLUMNS",
                             "VCF record missing FORMAT and sample columns", SOME lineNo)
                  else
                    ([], Vector.tabulate (nSamples, fn _ => []))
              | fmtStr :: sampleCols =>
                  let
                    val () =
                      if List.length sampleCols <> nSamples then
                        failBio (BioError.Format, "SAMPLE_COUNT_MISMATCH",
                                 "VCF record has " ^ Int.toString (List.length sampleCols) ^
                                 " sample columns, header declares " ^ Int.toString nSamples,
                                 SOME lineNo)
                      else ()
                    val fks = if fmtStr = "." then [] else splitChar (#":", fmtStr)
                    val sVec = Vector.fromList (List.map (fn sc =>
                      parseSampleFields (cfg, maps, fks, sc, SOME lineNo)) sampleCols)
                  in
                    (fks, sVec)
                  end
          in
            {chrom = chrom,
             pos = pos,
             ids = ids,
             refAllele = refStr,
             altAlleles = altAlleles,
             qual = qual,
             filters = filters,
             info = info,
             formatKeys = formatKeys,
             samples = samples}
          end
      | _ =>
          failBio (BioError.Format, "INVALID_VCF_COLUMNS",
                   "VCF record requires at least 8 tab-separated columns", SOME lineNo)
    end

  fun formatFieldValue (fv : field_value) : string =
    case fv of
      ValFlag => ""
    | ValInts [] => "."
    | ValInts xs => String.concatWith "," (List.map (fn NONE => "." | SOME n => formatInt n) xs)
    | ValFloats [] => "."
    | ValFloats xs => String.concatWith "," (List.map (fn NONE => "." | SOME r => formatReal r) xs)
    | ValChars [] => "."
    | ValChars xs => String.concatWith "," (List.map (fn NONE => "." | SOME c => String.str c) xs)
    | ValStrings [] => "."
    | ValStrings xs => String.concatWith "," (List.map (fn NONE => "." | SOME s => s) xs)
    | ValGenotype gt => formatGenotype gt

  fun formatRecordLine (hdr : header, item : record) : string =
    let
      val cb = CharBuf.new 128
      val () = CharBuf.pushString (cb, #chrom item)
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb, Int64.toString (BioCoord.posToOne (#pos item)))
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb, case #ids item of [] => "." | xs => String.concatWith ";" xs)
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb, #refAllele item)
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb,
        case #altAlleles item of
          [] => "."
        | xs => String.concatWith "," (List.map formatAltAllele xs))
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb, case #qual item of NONE => "." | SOME q => formatReal q)
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb, case #filters item of [] => "." | xs => String.concatWith ";" xs)
      val () = CharBuf.pushChar (cb, #"\t")
      val () = CharBuf.pushString (cb,
        case #info item of
          [] => "."
        | xs => String.concatWith ";" (List.map (fn (k, v) =>
            case v of
              ValFlag => k
            | _ => k ^ "=" ^ formatFieldValue v) xs))
      val hdrSamples = Vector.length (#samples hdr)
      val recSamples = Vector.length (#samples item)
      val nSamples = if hdrSamples > 0 then hdrSamples else recSamples
    in
      if nSamples > 0 then
        let
          val fks = #formatKeys item
          val () = CharBuf.pushChar (cb, #"\t")
          val () = CharBuf.pushString (cb,
            case fks of [] => "." | xs => String.concatWith ":" xs)
          fun pushSample i =
            if i >= nSamples then ()
            else
              let
                val sList =
                  if i < recSamples then Vector.sub (#samples item, i) else []
                val sStr =
                  case fks of
                    [] => "."
                  | _ =>
                      String.concatWith ":" (List.map (fn k =>
                        case findAssoc (sList, k) of
                          NONE => "."
                        | SOME v => formatFieldValue v) fks)
              in
                CharBuf.pushChar (cb, #"\t");
                CharBuf.pushString (cb, sStr);
                pushSample (i + 1)
              end
        in
          pushSample 0
        end
      else ();
      CharBuf.pushChar (cb, #"\n");
      CharBuf.toString cb
    end

  (* ---- Streaming Reader & Writer ---- *)

  fun readHeaderFromAuto (cfg : read_config, auto : BioBgzf.auto_reader) : header * int =
    let
      fun loop (lineNo : int, acc : header_acc) : header * int =
        case BioBgzf.autoReadLine auto of
          NONE => (finalizeHeader (cfg, acc, SOME lineNo), lineNo)
        | SOME line =>
            let
              val ln = lineNo + 1
              val (acc', done) = stepHeaderLine (cfg, line, ln, acc)
            in
              if done then (finalizeHeader (cfg, acc', SOME ln), ln)
              else loop (ln, acc')
            end
    in
      loop (0, emptyHeaderAcc)
    end

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val auto = BioBgzf.openAutoReader (#limits cfg) src
      val (hdr, lineNo) =
        readHeaderFromAuto (cfg, auto)
        handle exn => (BioBgzf.autoClose auto handle _ => (); raise exn)
    in
      {cfg = cfg,
       auto = auto,
       hdr = hdr,
       maps = buildHeaderMaps hdr,
       lineNo = ref lineNo,
       closed = ref false}
    end
    handle exn => wrapExn NONE exn

  fun headerOf (r : reader) : header = #hdr r

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "VCF reader is closed", NONE)
    else
      let
        fun loop () =
          case BioBgzf.autoReadLine (#auto r) of
            NONE => NONE
          | SOME line =>
              let
                val ln = !(#lineNo r) + 1
                val () = #lineNo r := ln
              in
                if line = "" then
                  case #mode (#cfg r) of
                    BioError.Lenient => loop ()
                  | BioError.Strict =>
                      failBio (BioError.Format, "EMPTY_VCF_LINE",
                               "unexpected empty line in VCF body", SOME ln)
                else if String.sub (line, 0) = #"#" then
                  case #mode (#cfg r) of
                    BioError.Lenient => loop ()
                  | BioError.Strict =>
                      failBio (BioError.Format, "UNEXPECTED_HEADER_LINE",
                               "unexpected '#' line in VCF body", SOME ln)
                else
                  SOME (parseRecordLine (#cfg r, #hdr r, #maps r, line, ln))
              end
      in
        loop ()
      end
      handle exn => wrapExn (SOME (!(#lineNo r))) exn

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.autoClose (#auto r))
      handle exn => wrapExn NONE exn

  fun openWriter (hdr : header, sink : ByteSink.sink) : writer =
    let
      val () = ByteSink.writeString (sink, formatHeader hdr)
    in
      {hdr = hdr, sink = sink, closed = ref false}
    end
    handle exn => wrapExn NONE exn

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "VCF writer is closed", NONE)
    else
      (ByteSink.writeString (#sink w, formatRecordLine (#hdr w, item))
       handle exn => wrapExn NONE exn)

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       ByteSink.flush (#sink w);
       ByteSink.close (#sink w))
      handle exn => wrapExn NONE exn

  (* ---- Tabix Query ---- *)

  fun readHeaderFromBgzf (cfg : read_config, bgzf : BioBgzf.reader) : header =
    let
      fun loop (lineNo : int, acc : header_acc) : header =
        case BioBgzf.readLine bgzf of
          NONE => finalizeHeader (cfg, acc, SOME lineNo)
        | SOME line =>
            let
              val ln = lineNo + 1
              val (acc', done) = stepHeaderLine (cfg, line, ln, acc)
            in
              if done then finalizeHeader (cfg, acc', SOME ln)
              else loop (ln, acc')
            end
    in
      loop (0, emptyHeaderAcc)
    end

  fun queryTabix (cfg : read_config)
                 {source : ByteSource.source, index : BioIndex.tbi, region : BioCoord.region}
      : record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val chrom = BioCoord.regionChrom region
      val span = BioCoord.regionSpan region
      val chunks = BioIndex.queryTbi (index, chrom, span)
    in
      if null chunks then []
      else
        let
          val bgzf = BioBgzf.openReader (#limits cfg) source
          fun run () =
            let
              val hdr = readHeaderFromBgzf (cfg, bgzf)
              val maps = buildHeaderMaps hdr
              val metaChar = #metaChar index
              val acc = ref ([] : record list)
              val lastVoff = ref (NONE : BioBgzf.voffset option)
              val {start = qStart, stop = qStop} = BioCoord.toZeroHalfOpen span
              val lineNo = ref 0
              fun readChunk ({start, stop} : BioIndex.chunk) : bool =
                let
                  val () = BioBgzf.seekVoffset (bgzf, start)
                  fun loop () : bool =
                    let
                      val cur = BioBgzf.currentVoffset bgzf
                    in
                      if BioBgzf.compareVoffset (cur, stop) <> LESS then true
                      else
                        case BioBgzf.readLine bgzf of
                          NONE => false
                        | SOME line =>
                            let
                              val ln = !lineNo + 1
                              val () = lineNo := ln
                              val alreadySeen =
                                case !lastVoff of
                                  NONE => false
                                | SOME prev => BioBgzf.compareVoffset (cur, prev) <> GREATER
                            in
                              if not alreadySeen then lastVoff := SOME cur else ();
                              if line = "" orelse String.sub (line, 0) = metaChar
                                 orelse String.sub (line, 0) = #"#" then
                                loop ()
                              else
                                let
                                  val recItem = parseRecordLine (cfg, hdr, maps, line, ln)
                                  val p0 = BioCoord.posToZero (#pos recItem)
                                in
                                  if #chrom recItem = chrom
                                     andalso (Int64.> (p0, qStop)
                                              orelse (Int64.< (qStart, qStop) andalso p0 = qStop)) then
                                    false
                                  else
                                    (if not alreadySeen
                                        andalso BioCoord.regionOverlaps {strandAware = false} (recordRegion recItem, region) then
                                       acc := recItem :: !acc
                                     else ();
                                     loop ())
                                end
                            end
                    end
                in
                  loop ()
                end
              fun runChunks [] = ()
                | runChunks (c :: cs) = if readChunk c then runChunks cs else ()
            in
              runChunks chunks;
              List.rev (!acc)
            end
          val res =
            run ()
            handle exn => (BioBgzf.closeReader bgzf handle _ => (); raise exn)
          val () = BioBgzf.closeReader bgzf
        in
          res
        end
    end
    handle exn => wrapExn NONE exn
end
