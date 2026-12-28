(* Bidirectional columnar DataFrame bridges between lib/bio genomic formats
   and Rune's lib/relation (Rel.t). *)

(* Implements: BIO_REL *)
structure BioRel :> BIO_REL =
struct
  (* ---- Shared Typed Column Witnesses ---- *)

  val colChrom : string RelCol.col = RelCol.string "chrom"
  val colStart : Int64.int RelCol.col = RelCol.int64 "start"
  val colStop : Int64.int RelCol.col = RelCol.int64 "stop"
  val colStrand : string RelCol.col = RelCol.string "strand"
  val colPos : Int64.int RelCol.col = RelCol.int64 "pos"
  val colRef : string RelCol.col = RelCol.string "ref"
  val colAlt : string RelCol.col = RelCol.string "alt"
  val colQual : real RelCol.col = RelCol.real "qual"
  val colName : string RelCol.col = RelCol.string "name"
  val colScore : real RelCol.col = RelCol.real "score"

  (* ---- Error Wrapping & Formatting Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Rel.ColumnNotFound msg => failBio (BioError.Format, "REL_COLUMN_NOT_FOUND", msg)
    | Rel.LengthMismatch msg => failBio (BioError.Format, "REL_LENGTH_MISMATCH", msg)
    | Rel.KeyConflict msg => failBio (BioError.Format, "REL_KEY_CONFLICT", msg)
    | Rel.NaNKey msg => failBio (BioError.Format, "REL_NAN_KEY", msg)
    | Rel.SchemaError msg => failBio (BioError.Format, "REL_SCHEMA_ERROR", msg)
    | Rel.ExecError msg => failBio (BioError.Format, "REL_EXEC_ERROR", msg)
    | RelCol.TypeMismatch msg => failBio (BioError.Format, "REL_TYPE_MISMATCH", msg)
    | RelCol.NullValue msg => failBio (BioError.Format, "REL_NULL_VALUE", msg)
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioRel")
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioRel")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "vector size limit exceeded in BioRel")
    | _ => raise exn

  fun strandStr (st : BioCoord.strand) : string =
    String.str (BioCoord.strandToChar st)

  fun formatAltAllele (BioVcf.AltBases s) = s
    | formatAltAllele (BioVcf.AltSymbolic s) = s
    | formatAltAllele (BioVcf.AltBreakend s) = s
    | formatAltAllele (BioVcf.AltSpanningDel) = "*"
    | formatAltAllele (BioVcf.AltNonRef) = "<NON_REF>"

  fun formatKind (BioVcf.KindRef) = "REF"
    | formatKind (BioVcf.KindSnv) = "SNV"
    | formatKind (BioVcf.KindMnv) = "MNV"
    | formatKind (BioVcf.KindIndel) = "INDEL"
    | formatKind (BioVcf.KindSymbolic) = "SYMBOLIC"
    | formatKind (BioVcf.KindBreakend) = "BREAKEND"
    | formatKind (BioVcf.KindMixed) = "MIXED"

  (* ---- Format -> Rel.t Conversions ---- *)

  fun bedToRel (recs : BioBed.record list) : Rel.t =
    let
      val n = Int.max (1, List.length recs)
      val chroms = DynArray.new (n, "")
      val starts = DynArray.new (n, Int64.fromInt 0)
      val stops = DynArray.new (n, Int64.fromInt 0)
      val strands = DynArray.new (n, ".")
      val names = DynArray.new (n, NONE : string option)
      val scores = DynArray.new (n, NONE : real option)
      val () = List.app (fn (r : BioBed.record) =>
        let
          val reg = #region r
          val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
        in
          DynArray.push (chroms, BioCoord.regionChrom reg);
          DynArray.push (starts, start);
          DynArray.push (stops, stop);
          DynArray.push (strands, strandStr (BioCoord.regionStrand reg));
          DynArray.push (names, #name r);
          DynArray.push (scores, #score r)
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colStart (DynArray.toVector starts),
        RelCol.fromVector colStop (DynArray.toVector stops),
        RelCol.fromVector colStrand (DynArray.toVector strands),
        RelCol.fromOptVector colName (DynArray.toVector names),
        RelCol.fromOptVector colScore (DynArray.toVector scores)
      ]
    end
    handle exn => wrapExn exn

  fun bedGraphToRel (recs : BioBed.bedgraph_record list) : Rel.t =
    let
      val colVal = RelCol.real "value"
      val n = Int.max (1, List.length recs)
      val chroms = DynArray.new (n, "")
      val starts = DynArray.new (n, Int64.fromInt 0)
      val stops = DynArray.new (n, Int64.fromInt 0)
      val vals = DynArray.new (n, 0.0)
      val () = List.app (fn (r : BioBed.bedgraph_record) =>
        let
          val reg = #region r
          val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
        in
          DynArray.push (chroms, BioCoord.regionChrom reg);
          DynArray.push (starts, start);
          DynArray.push (stops, stop);
          DynArray.push (vals, #value r)
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colStart (DynArray.toVector starts),
        RelCol.fromVector colStop (DynArray.toVector stops),
        RelCol.fromVector colVal (DynArray.toVector vals)
      ]
    end
    handle exn => wrapExn exn

  fun gffToRel (recs : BioGff.record list) : Rel.t =
    let
      val colSource = RelCol.string "source"
      val colFeatureType = RelCol.string "feature_type"
      val colPhase = RelCol.int "phase"
      val colId = RelCol.string "id"
      val colParent = RelCol.string "parent"
      val n = Int.max (1, List.length recs)
      val chroms = DynArray.new (n, "")
      val starts = DynArray.new (n, Int64.fromInt 0)
      val stops = DynArray.new (n, Int64.fromInt 0)
      val strands = DynArray.new (n, ".")
      val sources = DynArray.new (n, "")
      val ftypes = DynArray.new (n, "")
      val scores = DynArray.new (n, NONE : real option)
      val phases = DynArray.new (n, NONE : int option)
      val ids = DynArray.new (n, NONE : string option)
      val parents = DynArray.new (n, NONE : string option)
      val () = List.app (fn (r : BioGff.record) =>
        let
          val reg = #region r
          val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
          val idOpt = BioGff.attrFirst (r, "ID")
          val parentOpt =
            case BioGff.attrValues (r, "Parent") of
              [] => NONE
            | ps => SOME (String.concatWith "," ps)
        in
          DynArray.push (chroms, BioCoord.regionChrom reg);
          DynArray.push (starts, start);
          DynArray.push (stops, stop);
          DynArray.push (strands, strandStr (BioCoord.regionStrand reg));
          DynArray.push (sources, #source r);
          DynArray.push (ftypes, #featureType r);
          DynArray.push (scores, #score r);
          DynArray.push (phases, #phase r);
          DynArray.push (ids, idOpt);
          DynArray.push (parents, parentOpt)
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colStart (DynArray.toVector starts),
        RelCol.fromVector colStop (DynArray.toVector stops),
        RelCol.fromVector colStrand (DynArray.toVector strands),
        RelCol.fromVector colSource (DynArray.toVector sources),
        RelCol.fromVector colFeatureType (DynArray.toVector ftypes),
        RelCol.fromOptVector colScore (DynArray.toVector scores),
        RelCol.fromOptVector colPhase (DynArray.toVector phases),
        RelCol.fromOptVector colId (DynArray.toVector ids),
        RelCol.fromOptVector colParent (DynArray.toVector parents)
      ]
    end
    handle exn => wrapExn exn

  fun vcfToRel (recs : BioVcf.record list) : Rel.t =
    let
      val colId = RelCol.string "id"
      val colFilter = RelCol.string "filter"
      val colKind = RelCol.string "kind"
      val n = Int.max (1, List.length recs)
      val chroms = DynArray.new (n, "")
      val poss = DynArray.new (n, Int64.fromInt 0)
      val ids = DynArray.new (n, NONE : string option)
      val refs = DynArray.new (n, "")
      val alts = DynArray.new (n, "")
      val quals = DynArray.new (n, NONE : real option)
      val filters = DynArray.new (n, "")
      val kinds = DynArray.new (n, "")
      val () = List.app (fn (r : BioVcf.record) =>
        let
          val idOpt =
            case #ids r of
              [] => NONE
            | xs => SOME (String.concatWith ";" xs)
          val altStr =
            case #altAlleles r of
              [] => "."
            | xs => String.concatWith "," (List.map formatAltAllele xs)
          val fltStr =
            case #filters r of
              [] => "."
            | xs => String.concatWith ";" xs
        in
          DynArray.push (chroms, #chrom r);
          DynArray.push (poss, BioCoord.posToZero (#pos r));
          DynArray.push (ids, idOpt);
          DynArray.push (refs, #refAllele r);
          DynArray.push (alts, altStr);
          DynArray.push (quals, #qual r);
          DynArray.push (filters, fltStr);
          DynArray.push (kinds, formatKind (BioVcf.classify r))
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colPos (DynArray.toVector poss),
        RelCol.fromOptVector colId (DynArray.toVector ids),
        RelCol.fromVector colRef (DynArray.toVector refs),
        RelCol.fromVector colAlt (DynArray.toVector alts),
        RelCol.fromOptVector colQual (DynArray.toVector quals),
        RelCol.fromVector colFilter (DynArray.toVector filters),
        RelCol.fromVector colKind (DynArray.toVector kinds)
      ]
    end
    handle exn => wrapExn exn

  fun vcfGenotypesToRel (hdr : BioVcf.header, recs : BioVcf.record list) : Rel.t =
    let
      val colSample = RelCol.string "sample"
      val colGt = RelCol.string "gt"
      val colDosage = RelCol.int "dosage"
      val hdrSamples = #samples hdr
      val nHdrSamples = Vector.length hdrSamples
      val estInf =
        IntInf.* (IntInf.fromInt (List.length recs), IntInf.fromInt (Int.max (1, nHdrSamples)))
      val cap = Int.max (1, IntInf.toInt (IntInf.min (estInf, IntInf.fromInt 65536)))
      val chroms = DynArray.new (cap, "")
      val poss = DynArray.new (cap, Int64.fromInt 0)
      val samples = DynArray.new (cap, "")
      val gts = DynArray.new (cap, NONE : string option)
      val dosages = DynArray.new (cap, NONE : int option)

      fun computeDosage (gt : BioVcf.genotype) : int option =
        if List.null gt then NONE
        else
          let
            fun go ([], acc) = SOME acc
              | go ((g : BioVcf.gt_allele) :: rest, acc) =
                  case #allele g of
                    NONE => NONE
                  | SOME a => go (rest, if a > 0 then acc + 1 else acc)
          in
            go (gt, 0)
          end

      val () = List.app (fn (r : BioVcf.record) =>
        let
          val nSamp = Vector.length (#samples r)
          val p0 = BioCoord.posToZero (#pos r)
          fun loopS i =
            if i >= nSamp then ()
            else
              let
                val sName =
                  if i < nHdrSamples then Vector.sub (hdrSamples, i)
                  else "sample_" ^ Int.toString i
                val (gtOpt, dosOpt) =
                  case BioVcf.findSampleFormat (r, i, "GT") of
                    SOME (BioVcf.ValGenotype gt) =>
                      (SOME (BioVcf.formatGenotype gt), computeDosage gt)
                  | _ => (NONE, NONE)
              in
                DynArray.push (chroms, #chrom r);
                DynArray.push (poss, p0);
                DynArray.push (samples, sName);
                DynArray.push (gts, gtOpt);
                DynArray.push (dosages, dosOpt);
                loopS (i + 1)
              end
        in
          loopS 0
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colPos (DynArray.toVector poss),
        RelCol.fromVector colSample (DynArray.toVector samples),
        RelCol.fromOptVector colGt (DynArray.toVector gts),
        RelCol.fromOptVector colDosage (DynArray.toVector dosages)
      ]
    end
    handle exn => wrapExn exn

  fun samToRel (hdr : BioSam.header, recs : BioSam.record list) : Rel.t =
    let
      val colQname = RelCol.string "qname"
      val colFlag = RelCol.int "flag"
      val colMapq = RelCol.int "mapq"
      val colCigar = RelCol.string "cigar"
      val colTlen = RelCol.int64 "tlen"
      val refSeqs = #refSeqs hdr
      val nRefs = Vector.length refSeqs
      val n = Int.max (1, List.length recs)
      val qnames = DynArray.new (n, "")
      val flags = DynArray.new (n, 0)
      val chroms = DynArray.new (n, NONE : string option)
      val starts = DynArray.new (n, NONE : Int64.int option)
      val stops = DynArray.new (n, NONE : Int64.int option)
      val strands = DynArray.new (n, ".")
      val mapqs = DynArray.new (n, NONE : int option)
      val cigars = DynArray.new (n, "*")
      val tlens = DynArray.new (n, Int64.fromInt 0)

      val () = List.app (fn (r : BioSam.record) =>
        let
          val chromOpt =
            case #refId r of
              SOME rid =>
                if rid >= 0 andalso rid < nRefs then SOME (#name (Vector.sub (refSeqs, rid)))
                else NONE
            | NONE => NONE
          val (startOpt, stopOpt) =
            case #pos r of
              SOME p =>
                let
                  val p0 = BioCoord.posToZero p
                  val rlen = BioSam.cigarRefLength (#cigar r)
                in
                  (SOME p0, SOME (Int64.+ (p0, rlen)))
                end
            | NONE => (NONE, NONE)
          val stStr =
            if BioSam.isMapped r then
              if BioSam.isReverse r then "-" else "+"
            else "."
        in
          DynArray.push (qnames, #qname r);
          DynArray.push (flags, Word16.toInt (#flag r));
          DynArray.push (chroms, chromOpt);
          DynArray.push (starts, startOpt);
          DynArray.push (stops, stopOpt);
          DynArray.push (strands, stStr);
          DynArray.push (mapqs, #mapq r);
          DynArray.push (cigars, BioSam.formatCigar (#cigar r));
          DynArray.push (tlens, #tlen r)
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colQname (DynArray.toVector qnames),
        RelCol.fromVector colFlag (DynArray.toVector flags),
        RelCol.fromOptVector colChrom (DynArray.toVector chroms),
        RelCol.fromOptVector colStart (DynArray.toVector starts),
        RelCol.fromOptVector colStop (DynArray.toVector stops),
        RelCol.fromVector colStrand (DynArray.toVector strands),
        RelCol.fromOptVector colMapq (DynArray.toVector mapqs),
        RelCol.fromVector colCigar (DynArray.toVector cigars),
        RelCol.fromVector colTlen (DynArray.toVector tlens)
      ]
    end
    handle exn => wrapExn exn

  fun pafToRel (recs : BioPaf.record list) : Rel.t =
    let
      val colQuery = RelCol.string "query"
      val colQstart = RelCol.int64 "qstart"
      val colQstop = RelCol.int64 "qstop"
      val colTarget = RelCol.string "target"
      val colTstart = RelCol.int64 "tstart"
      val colTstop = RelCol.int64 "tstop"
      val colMatches = RelCol.int64 "matches"
      val colBlockLen = RelCol.int64 "block_len"
      val colMapq = RelCol.int "mapq"
      val colIdentity = RelCol.real "identity"
      val n = Int.max (1, List.length recs)
      val queries = DynArray.new (n, "")
      val qstarts = DynArray.new (n, Int64.fromInt 0)
      val qstops = DynArray.new (n, Int64.fromInt 0)
      val strands = DynArray.new (n, ".")
      val targets = DynArray.new (n, "")
      val tstarts = DynArray.new (n, Int64.fromInt 0)
      val tstops = DynArray.new (n, Int64.fromInt 0)
      val matches = DynArray.new (n, Int64.fromInt 0)
      val blockLens = DynArray.new (n, Int64.fromInt 0)
      val mapqs = DynArray.new (n, 0)
      val idents = DynArray.new (n, 0.0)
      val () = List.app (fn (r : BioPaf.record) =>
        let
          val qs = BioCoord.toZeroHalfOpen (#querySpan r)
          val ts = BioCoord.toZeroHalfOpen (#targetSpan r)
        in
          DynArray.push (queries, #queryName r);
          DynArray.push (qstarts, #start qs);
          DynArray.push (qstops, #stop qs);
          DynArray.push (strands, strandStr (#strand r));
          DynArray.push (targets, #targetName r);
          DynArray.push (tstarts, #start ts);
          DynArray.push (tstops, #stop ts);
          DynArray.push (matches, #residueMatches r);
          DynArray.push (blockLens, #alignBlockLen r);
          DynArray.push (mapqs, #mapq r);
          DynArray.push (idents, BioPaf.blastIdentity r)
        end) recs
    in
      Rel.fromColumns [
        RelCol.fromVector colQuery (DynArray.toVector queries),
        RelCol.fromVector colQstart (DynArray.toVector qstarts),
        RelCol.fromVector colQstop (DynArray.toVector qstops),
        RelCol.fromVector colStrand (DynArray.toVector strands),
        RelCol.fromVector colTarget (DynArray.toVector targets),
        RelCol.fromVector colTstart (DynArray.toVector tstarts),
        RelCol.fromVector colTstop (DynArray.toVector tstops),
        RelCol.fromVector colMatches (DynArray.toVector matches),
        RelCol.fromVector colBlockLen (DynArray.toVector blockLens),
        RelCol.fromVector colMapq (DynArray.toVector mapqs),
        RelCol.fromVector colIdentity (DynArray.toVector idents)
      ]
    end
    handle exn => wrapExn exn

  fun pileupToRel (cols : BioPileup.column list) : Rel.t =
    let
      val colRefBase = RelCol.string "ref_base"
      val colDepth = RelCol.int "depth"
      val n = Int.max (1, List.length cols)
      val chroms = DynArray.new (n, "")
      val poss = DynArray.new (n, Int64.fromInt 0)
      val refBases = DynArray.new (n, NONE : string option)
      val depths = DynArray.new (n, 0)
      val () = List.app (fn (c : BioPileup.column) =>
        (DynArray.push (chroms, #chrom c);
         DynArray.push (poss, BioCoord.posToZero (#pos c));
         DynArray.push (refBases, Option.map String.str (#refBase c));
         DynArray.push (depths, #depth c))) cols
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colPos (DynArray.toVector poss),
        RelCol.fromOptVector colRefBase (DynArray.toVector refBases),
        RelCol.fromVector colDepth (DynArray.toVector depths)
      ]
    end
    handle exn => wrapExn exn

  fun popGenDiversityToRel (stats : BioPopGen.diversity_stats list) : Rel.t =
    let
      val colSites = RelCol.int "sites"
      val colPi = RelCol.real "pi"
      val colPiPerSite = RelCol.real "pi_per_site"
      val colTheta = RelCol.real "watterson_theta"
      val colTajD = RelCol.real "tajimas_d"
      val n = Int.max (1, List.length stats)
      val chroms = DynArray.new (n, "")
      val starts = DynArray.new (n, Int64.fromInt 0)
      val stops = DynArray.new (n, Int64.fromInt 0)
      val sites = DynArray.new (n, 0)
      val pis = DynArray.new (n, 0.0)
      val piPerSites = DynArray.new (n, 0.0)
      val thetas = DynArray.new (n, 0.0)
      val tajDs = DynArray.new (n, NONE : real option)
      val () = List.app (fn (st : BioPopGen.diversity_stats) =>
        let
          val reg = #region st
          val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
        in
          DynArray.push (chroms, BioCoord.regionChrom reg);
          DynArray.push (starts, start);
          DynArray.push (stops, stop);
          DynArray.push (sites, #segregatingSites st);
          DynArray.push (pis, #pi st);
          DynArray.push (piPerSites, #piPerSite st);
          DynArray.push (thetas, #wattersonTheta st);
          DynArray.push (tajDs, #tajimasD st)
        end) stats
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colStart (DynArray.toVector starts),
        RelCol.fromVector colStop (DynArray.toVector stops),
        RelCol.fromVector colSites (DynArray.toVector sites),
        RelCol.fromVector colPi (DynArray.toVector pis),
        RelCol.fromVector colPiPerSite (DynArray.toVector piPerSites),
        RelCol.fromVector colTheta (DynArray.toVector thetas),
        RelCol.fromOptVector colTajD (DynArray.toVector tajDs)
      ]
    end
    handle exn => wrapExn exn

  fun gwasHitsToRel (hits : BioPopGen.gwas_hit list) : Rel.t =
    let
      val colId = RelCol.string "id"
      val colBeta = RelCol.real "beta"
      val colSe = RelCol.real "se"
      val colStat = RelCol.real "stat"
      val colP = RelCol.real "p_value"
      val colNegLogP = RelCol.real "neg_log10_p"
      val colMaf = RelCol.real "maf"
      val colNSamp = RelCol.int "n_samples"
      val n = Int.max (1, List.length hits)
      val chroms = DynArray.new (n, "")
      val poss = DynArray.new (n, Int64.fromInt 0)
      val ids = DynArray.new (n, NONE : string option)
      val betas = DynArray.new (n, 0.0)
      val ses = DynArray.new (n, 0.0)
      val stats = DynArray.new (n, 0.0)
      val ps = DynArray.new (n, 0.0)
      val negLogPs = DynArray.new (n, 0.0)
      val mafs = DynArray.new (n, 0.0)
      val nSamps = DynArray.new (n, 0)
      val () = List.app (fn (h : BioPopGen.gwas_hit) =>
        (DynArray.push (chroms, #chrom h);
         DynArray.push (poss, BioCoord.posToZero (#pos h));
         DynArray.push (ids, #id h);
         DynArray.push (betas, #beta h);
         DynArray.push (ses, #se h);
         DynArray.push (stats, #stat h);
         DynArray.push (ps, #pValue h);
         DynArray.push (negLogPs, #negLog10P h);
         DynArray.push (mafs, #maf h);
         DynArray.push (nSamps, #nSamples h))) hits
    in
      Rel.fromColumns [
        RelCol.fromVector colChrom (DynArray.toVector chroms),
        RelCol.fromVector colPos (DynArray.toVector poss),
        RelCol.fromOptVector colId (DynArray.toVector ids),
        RelCol.fromVector colBeta (DynArray.toVector betas),
        RelCol.fromVector colSe (DynArray.toVector ses),
        RelCol.fromVector colStat (DynArray.toVector stats),
        RelCol.fromVector colP (DynArray.toVector ps),
        RelCol.fromVector colNegLogP (DynArray.toVector negLogPs),
        RelCol.fromVector colMaf (DynArray.toVector mafs),
        RelCol.fromVector colNSamp (DynArray.toVector nSamps)
      ]
    end
    handle exn => wrapExn exn

  (* ---- Rel.t -> Format Projections ---- *)

  fun parseStrandStr (s : string) : BioCoord.strand =
    if String.size s <> 1 then
      failBio (BioError.Coordinate, "INVALID_STRAND",
               "expected '+', '-', or '.', got '" ^ s ^ "'")
    else
      BioCoord.strandFromChar (String.sub (s, 0))

  fun getInt64Col (r : Rel.t, c : Int64.int RelCol.col) : Int64.int vector =
    let val nm = RelCol.name c in
      if not (Rel.hasCol (r, nm)) then
        failBio (BioError.Format, "MISSING_COLUMN", "relation missing required column '" ^ nm ^ "'")
      else
        case Rel.colKind (r, nm) of
          RelCol.KInt64 => Rel.getCol c r
        | RelCol.KInt =>
            Vector.map Int64.fromInt (Rel.getCol (RelCol.int nm) r)
        | k =>
            failBio (BioError.Format, "INVALID_COLUMN_TYPE",
                     "column '" ^ nm ^ "' must be Int64 or Int, got " ^ RelCol.kindToString k)
    end

  fun relToIntervals (rel : Rel.t) : BioCoord.region list =
    let
      val r = Rel.materialize rel
      val n = Rel.nrows r
      val chroms = Rel.getCol colChrom r
      val starts = getInt64Col (r, colStart)
      val stops = getInt64Col (r, colStop)
      val strandOptVec =
        if Rel.hasCol (r, "strand") then SOME (Rel.getColOpt colStrand r)
        else NONE
      fun loop (i : int, acc : BioCoord.region list) =
        if i < 0 then acc
        else
          let
            val chrom = Vector.sub (chroms, i)
            val start = Vector.sub (starts, i)
            val stop = Vector.sub (stops, i)
            val sp = BioCoord.fromZeroHalfOpen {start = start, stop = stop}
            val strand =
              case strandOptVec of
                NONE => BioCoord.Unstranded
              | SOME vec =>
                  (case Vector.sub (vec, i) of
                     NONE => BioCoord.Unstranded
                   | SOME s => parseStrandStr s)
            val reg = BioCoord.makeRegion {chrom = chrom, span = sp, strand = strand}
          in
            loop (i - 1, reg :: acc)
          end
    in
      loop (n - 1, [])
    end
    handle exn => wrapExn exn

  fun getRealOptCol (r : Rel.t, c : real RelCol.col) : real option vector =
    let
      val nm = RelCol.name c
      fun checkFiniteOpt (NONE) = NONE
        | checkFiniteOpt (SOME v) =
            if Real.isFinite v then SOME v
            else failBio (BioError.Format, "NON_FINITE_SCORE",
                          "column '" ^ nm ^ "' contains non-finite real value")
    in
      case Rel.colKind (r, nm) of
        RelCol.KReal => Vector.map checkFiniteOpt (Rel.getColOpt c r)
      | RelCol.KInt =>
          Vector.map (Option.map Real.fromInt) (Rel.getColOpt (RelCol.int nm) r)
      | RelCol.KInt64 =>
          Vector.map (Option.map (fn x => Real.fromLargeInt (Int64.toLarge x)))
                     (Rel.getColOpt (RelCol.int64 nm) r)
      | k =>
          failBio (BioError.Format, "INVALID_COLUMN_TYPE",
                   "column '" ^ nm ^ "' must be Real, Int, or Int64, got " ^ RelCol.kindToString k)
    end

  fun relToBed (rel : Rel.t) : BioBed.record list =
    let
      val r = Rel.materialize rel
      val n = Rel.nrows r
      val chroms = Rel.getCol colChrom r
      val starts = getInt64Col (r, colStart)
      val stops = getInt64Col (r, colStop)
      val strandOptVec =
        if Rel.hasCol (r, "strand") then SOME (Rel.getColOpt colStrand r)
        else NONE
      val nameOptVec =
        if Rel.hasCol (r, "name") then SOME (Rel.getColOpt colName r)
        else NONE
      val scoreOptVec =
        if Rel.hasCol (r, "score") then SOME (getRealOptCol (r, colScore))
        else NONE
      fun loop (i : int, acc : BioBed.record list) =
        if i < 0 then acc
        else
          let
            val chrom = Vector.sub (chroms, i)
            val start = Vector.sub (starts, i)
            val stop = Vector.sub (stops, i)
            val sp = BioCoord.fromZeroHalfOpen {start = start, stop = stop}
            val strand =
              case strandOptVec of
                NONE => BioCoord.Unstranded
              | SOME vec =>
                  (case Vector.sub (vec, i) of
                     NONE => BioCoord.Unstranded
                   | SOME s => parseStrandStr s)
            val reg = BioCoord.makeRegion {chrom = chrom, span = sp, strand = strand}
            val nameOpt =
              case nameOptVec of
                NONE => NONE
              | SOME vec => Vector.sub (vec, i)
            val scoreOpt =
              case scoreOptVec of
                NONE => NONE
              | SOME vec => Vector.sub (vec, i)
            val bedRec : BioBed.record = {
              region = reg,
              name = nameOpt,
              score = scoreOpt,
              thickSpan = NONE,
              itemRgb = NONE,
              blocks = NONE,
              extraFields = []
            }
          in
            loop (i - 1, bedRec :: acc)
          end
    in
      loop (n - 1, [])
    end
    handle exn => wrapExn exn
end
