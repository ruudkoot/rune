(* Streaming alignment pileup engine over coordinate-sorted BioSam, BioBam,
   and BioCram streams: per-locus base/quality/strand/indel columns, depth
   histograms, consensus calling, and diploid Phred-scaled genotype likelihoods
   (GL/PL) bridging directly to BioVcf. *)

(* Implements: BIO_PILEUP *)
structure BioPileup :> BIO_PILEUP =
struct
  (* ---- Shared Alignment Data Model Types ---- *)

  datatype sort_order =
      SortUnknown
    | SortUnsorted
    | SortQueryname
    | SortCoordinate

  type ref_seq = {
    name : string,
    length : Int64.int,
    md5 : string option,
    uri : string option,
    extra : (string * string) list
  }

  type read_group = {
    id : string,
    tags : (string * string) list
  }

  type program = {
    id : string,
    tags : (string * string) list
  }

  type sam_header = {
    version : string,
    sortOrder : sort_order,
    groupOrder : string option,
    refSeqs : ref_seq vector,
    readGroups : read_group list,
    programs : program list,
    comments : string list
  }

  datatype aux_array =
      ArrI8 of int vector
    | ArrU8 of Word8Vector.vector
    | ArrI16 of int vector
    | ArrU16 of int vector
    | ArrI32 of Int32.int vector
    | ArrU32 of Word32.word vector
    | ArrF32 of real vector

  datatype aux_value =
      AuxChar of char
    | AuxInt of Int64.int
    | AuxFloat of real
    | AuxString of string
    | AuxHex of Word8Vector.vector
    | AuxArray of aux_array

  type aux_tag = string * aux_value

  type sam_record = {
    qname : string,
    flag : Word16.word,
    refId : int option,
    pos : BioCoord.pos option,
    mapq : int option,
    cigar : BioAlign.cigar_op list,
    mateRefId : int option,
    matePos : BioCoord.pos option,
    tlen : Int64.int,
    seq : BioSeq.seq option,
    qual : BioSeq.qual option,
    aux : aux_tag list
  }

  type ref_source = {
    contigLength : string -> Int64.int option,
    fetch : BioCoord.region -> BioSeq.seq
  }

  (* ---- Types ---- *)

  type base_call = {
    base : char option,
    qual : int,
    mapq : int,
    strand : BioCoord.strand,
    isReadStart : bool,
    isReadEnd : bool,
    indelAfter : string option
  }

  type column = {
    refId : int,
    chrom : string,
    pos : BioCoord.pos,
    refBase : char option,
    depth : int,
    calls : base_call vector
  }

  type config = {
    minMapq : int,
    minBaseQual : int,
    excludeFlags : Word16.word,
    maxDepth : int,
    skipZeroDepth : bool,
    reference : ref_source option
  }

  type locus_call = {
    chrom : string,
    pos : BioCoord.pos,
    refBase : char,
    altBases : char list,
    depth : int,
    consensusBase : char,
    phredLikelihoods : int list,
    qualPhred : real
  }

  type depth_summary = {
    region : BioCoord.region,
    coveredBases : Int64.int,
    totalBases : Int64.int,
    meanDepth : real,
    medianDepth : real,
    maxDepth : int,
    fractionAtLeast : (int * real) list
  }

  type active_read = {
    ops : BioAlign.cigar_op list,
    opOffset : int,
    qpos : int,
    nextRefPos : Int64.int,
    emittedAny : bool,
    mapq : int,
    strand : BioCoord.strand,
    seq : BioSeq.seq option,
    qualBytes : Word8Vector.vector option
  }

  type ref_cache = {
    chrom : string,
    start : Int64.int,
    seq : BioSeq.seq
  }

  type engine = {
    cfg : config,
    header : sam_header,
    nextRecord : unit -> sam_record option,
    refCache : ref_cache option ref,
    lookahead : (int * Int64.int * sam_record) option ref,
    lastOrder : (int * Int64.int) option ref,
    seenUnplaced : bool ref,
    eof : bool ref,
    started : bool ref,
    curRefId : int ref,
    curPos : Int64.int ref,
    active : active_read list ref,
    peekedCol : column option ref
  }

  (* ---- Error Helpers ---- *)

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
    | Overflow => failBio (BioError.Coordinate, "COORD_OVERFLOW", "integer overflow in pileup")
    | Subscript => failBio (BioError.Format, "PILEUP_BOUNDS", "index out of bounds in pileup")
    | Size => failBio (BioError.LimitExceeded, "SIZE_LIMIT", "allocation size exceeded in pileup")
    | _ => failBio (BioError.Format, "PILEUP_ERROR", exnMessage exn)

  (* ---- Constants & Config ---- *)

  val zero64 : Int64.int = Int64.fromInt 0
  val one64 : Int64.int = Int64.fromInt 1
  val refChunkLen64 : Int64.int = Int64.fromInt 4096

  val flagUnmapped  : Word16.word = 0wx0004
  val flagReverse   : Word16.word = 0wx0010
  val flagSecondary : Word16.word = 0wx0100
  val flagQcFail    : Word16.word = 0wx0200
  val flagDuplicate : Word16.word = 0wx0400

  fun hasFlag (flags : Word16.word, bit : Word16.word) : bool =
    Word16.andb (flags, bit) = bit

  fun isMapped (item : sam_record) : bool =
    not (hasFlag (#flag item, flagUnmapped))
    andalso Option.isSome (#refId item)
    andalso Option.isSome (#pos item)

  fun isReverse (item : sam_record) : bool =
    hasFlag (#flag item, flagReverse)

  fun findRefId (hdr : sam_header, name : string) : int option =
    let
      val refs = #refSeqs hdr
      val n = Vector.length refs
      fun go i =
        if i >= n then NONE
        else if #name (Vector.sub (refs, i)) = name then SOME i
        else go (i + 1)
    in
      go 0
    end

  fun cigarRefLength (ops : BioAlign.cigar_op list) : Int64.int =
    let
      fun addOp (cigarOp : BioAlign.cigar_op, acc : Int64.int) : Int64.int =
        let
          val n =
            case cigarOp of
              BioAlign.Match k => Int64.fromInt k
            | BioAlign.Del k => Int64.fromInt k
            | BioAlign.RefSkip k => Int64.fromInt k
            | BioAlign.SeqMatch k => Int64.fromInt k
            | BioAlign.SeqDiff k => Int64.fromInt k
            | _ => Int64.fromInt 0
        in
          Int64.+ (acc, n)
        end
    in
      List.foldl addOp zero64 ops
    end

  fun cigarQueryLength (ops : BioAlign.cigar_op list) : int =
    let
      fun addOp (cigarOp : BioAlign.cigar_op, acc : Int64.int) : Int64.int =
        let
          val n =
            case cigarOp of
              BioAlign.Match k => Int64.fromInt k
            | BioAlign.Ins k => Int64.fromInt k
            | BioAlign.SoftClip k => Int64.fromInt k
            | BioAlign.SeqMatch k => Int64.fromInt k
            | BioAlign.SeqDiff k => Int64.fromInt k
            | _ => Int64.fromInt 0
        in
          Int64.+ (acc, n)
        end
    in
      Int64.toInt (List.foldl addOp zero64 ops)
    end

  val defaultConfig : config = {
    minMapq = 0,
    minBaseQual = 13,
    excludeFlags = Word16.orb (flagUnmapped,
                     Word16.orb (flagSecondary,
                       Word16.orb (flagQcFail, flagDuplicate))),
    maxDepth = 8000,
    skipZeroDepth = true,
    reference = NONE
  }

  fun validateConfig (cfg : config) : unit =
    if #minMapq cfg < 0 then
      failBio (BioError.InvalidArgument, "INVALID_MIN_MAPQ", "minMapq must be >= 0")
    else if #minBaseQual cfg < 0 then
      failBio (BioError.InvalidArgument, "INVALID_MIN_BASE_QUAL", "minBaseQual must be >= 0")
    else if #maxDepth cfg < 0 then
      failBio (BioError.InvalidArgument, "INVALID_MAX_DEPTH", "maxDepth must be >= 0")
    else ()

  (* ---- Reference Caching ---- *)

  fun fetchRefRange (eng : engine, chrom : string, start0 : Int64.int, len : int) : string option =
    case #reference (#cfg eng) of
      NONE => NONE
    | SOME refSrc =>
        if len <= 0 then SOME ""
        else
          (case #contigLength refSrc chrom of
             NONE => NONE
           | SOME contigLen =>
               if Int64.< (start0, zero64) orelse Int64.>= (start0, contigLen) then NONE
               else
                 let
                   val avail64 = Int64.- (contigLen, start0)
                   val take64 = Int64.min (Int64.fromInt len, avail64)
                   val take = Int64.toInt take64
                 in
                   if take <= 0 then NONE
                   else
                     let
                       val cached =
                         case !(#refCache eng) of
                           SOME rc =>
                             if #chrom rc = chrom andalso
                                Int64.>= (start0, #start rc) andalso
                                Int64.<= (Int64.+ (start0, take64),
                                          Int64.+ (#start rc, Int64.fromInt (BioSeq.length (#seq rc))))
                             then SOME rc
                             else NONE
                         | NONE => NONE
                       val rc =
                         case cached of
                           SOME c => c
                         | NONE =>
                             let
                               val fetchStop = Int64.min (contigLen,
                                 Int64.max (Int64.+ (start0, take64), Int64.+ (start0, refChunkLen64)))
                               val reg = BioCoord.makeRegion {
                                 chrom = chrom,
                                 span = BioCoord.fromZeroHalfOpen {start = start0, stop = fetchStop},
                                 strand = BioCoord.Unstranded
                               }
                               val s = #fetch refSrc reg
                             in
                               let val c = {chrom = chrom, start = start0, seq = s}
                               in
                                 #refCache eng := SOME c;
                                 c
                               end
                             end
                       val off = Int64.toInt (Int64.- (start0, #start rc))
                       val sub = BioSeq.slice (#seq rc, off, take)
                     in
                       SOME (Ascii.toUpper (BioSeq.toString sub))
                     end
                 end)

  fun fetchRefBase (eng : engine, chrom : string, pos0 : Int64.int) : char option =
    case fetchRefRange (eng, chrom, pos0, 1) of
      NONE => NONE
    | SOME s => if String.size s = 1 then SOME (String.sub (s, 0)) else NONE

  (* ---- CIGAR Cursor Helpers ---- *)

  fun normalizeCursor (ops : BioAlign.cigar_op list, opOffset : int, qpos : int, nextRefPos : Int64.int)
      : BioAlign.cigar_op list * int * int * Int64.int =
    case ops of
      [] => ([], 0, qpos, nextRefPos)
    | cigarOp :: rest =>
        (case cigarOp of
           BioAlign.HardClip _ => normalizeCursor (rest, 0, qpos, nextRefPos)
         | BioAlign.Pad _ => normalizeCursor (rest, 0, qpos, nextRefPos)
         | BioAlign.SoftClip n => normalizeCursor (rest, 0, qpos + n, nextRefPos)
         | BioAlign.Ins n => normalizeCursor (rest, 0, qpos + n, nextRefPos)
         | BioAlign.RefSkip n => normalizeCursor (rest, 0, qpos, Int64.+ (nextRefPos, Int64.fromInt n))
         | BioAlign.Match n =>
             if opOffset >= n then normalizeCursor (rest, 0, qpos, nextRefPos)
             else (ops, opOffset, qpos, nextRefPos)
         | BioAlign.SeqMatch n =>
             if opOffset >= n then normalizeCursor (rest, 0, qpos, nextRefPos)
             else (ops, opOffset, qpos, nextRefPos)
         | BioAlign.SeqDiff n =>
             if opOffset >= n then normalizeCursor (rest, 0, qpos, nextRefPos)
             else (ops, opOffset, qpos, nextRefPos)
         | BioAlign.Del n =>
             if opOffset >= n then normalizeCursor (rest, 0, qpos, nextRefPos)
             else (ops, opOffset, qpos, nextRefPos))

  val maxIndelLookahead : int = 1048576

  fun cigarOpLen (cigarOp : BioAlign.cigar_op) : int =
    case cigarOp of
      BioAlign.Match k => k
    | BioAlign.Ins k => k
    | BioAlign.Del k => k
    | BioAlign.RefSkip k => k
    | BioAlign.SoftClip k => k
    | BioAlign.HardClip k => k
    | BioAlign.Pad k => k
    | BioAlign.SeqMatch k => k
    | BioAlign.SeqDiff k => k

  fun validateCigarOps (qname : string, ops : BioAlign.cigar_op list) : unit =
    List.app (fn cigarOp =>
      if cigarOpLen cigarOp <= 0 then
        failBio (BioError.Format, "INVALID_CIGAR_OP",
                 "CIGAR operation length must be > 0 for " ^ qname)
      else ()) ops

  fun lookaheadIndel (eng : engine, chrom : string, ops : BioAlign.cigar_op list,
                      seqOpt : BioSeq.seq option, qpos : int, refPosAfter : Int64.int) : string option =
    case ops of
      [] => NONE
    | BioAlign.Pad _ :: rest => lookaheadIndel (eng, chrom, rest, seqOpt, qpos, refPosAfter)
    | BioAlign.Ins k :: _ =>
        let
          val () =
            if k > maxIndelLookahead then
              failBio (BioError.LimitExceeded, "INDEL_LIMIT_EXCEEDED",
                       "insertion length " ^ Int.toString k ^ " exceeds lookahead limit (" ^
                       Int.toString maxIndelLookahead ^ ")")
            else ()
          val insStr =
            case seqOpt of
              NONE => CharVector.tabulate (k, fn _ => #"N")
            | SOME s => BioSeq.toString (BioSeq.slice (s, qpos, k))
        in
          SOME ("+" ^ insStr)
        end
    | BioAlign.Del k :: _ =>
        let
          val () =
            if k > maxIndelLookahead then
              failBio (BioError.LimitExceeded, "INDEL_LIMIT_EXCEEDED",
                       "deletion length " ^ Int.toString k ^ " exceeds lookahead limit (" ^
                       Int.toString maxIndelLookahead ^ ")")
            else ()
          val delStr =
            case fetchRefRange (eng, chrom, refPosAfter, k) of
              SOME s =>
                if String.size s = k then s
                else s ^ CharVector.tabulate (k - String.size s, fn _ => #"N")
            | NONE => CharVector.tabulate (k, fn _ => #"N")
        in
          SOME ("-" ^ delStr)
        end
    | _ => NONE

  fun validateRecordForPileup (header : sam_header, item : sam_record) : unit =
    let
      val () = validateCigarOps (#qname item, #cigar item)
      val qlen = cigarQueryLength (#cigar item)
      val () =
        case #seq item of
          NONE => ()
        | SOME s =>
            if BioSeq.length s <> qlen then
              failBio (BioError.Format, "CIGAR_SEQ_MISMATCH",
                       "SAM record SEQ length does not match CIGAR query length for " ^ #qname item)
            else ()
      val () =
        case (#seq item, #qual item) of
          (SOME s, SOME q) =>
            if BioSeq.qualLength q <> BioSeq.length s then
              failBio (BioError.Format, "SEQ_QUAL_MISMATCH",
                       "SAM record QUAL length does not match SEQ length for " ^ #qname item)
            else ()
        | (NONE, SOME q) =>
            if qlen > 0 andalso BioSeq.qualLength q <> qlen then
              failBio (BioError.Format, "CIGAR_QUAL_MISMATCH",
                       "SAM record QUAL length does not match CIGAR query length for " ^ #qname item)
            else ()
        | _ => ()
      val _ = Vector.length (#refSeqs header)
    in
      ()
    end

  fun makeActiveRead (item : sam_record, pos0 : Int64.int) : active_read option =
    if Int64.<= (cigarRefLength (#cigar item), zero64) then NONE
    else
      let
        val (ops', off', qpos', refPos') = normalizeCursor (#cigar item, 0, 0, pos0)
      in
        case ops' of
          [] => NONE
        | _ =>
            let
              val mq = case #mapq item of SOME m => m | NONE => 0
              val st = if isReverse item then BioCoord.Minus else BioCoord.Plus
              val qb = Option.map BioSeq.qualToPhred (#qual item)
            in
              SOME {
                ops = ops',
                opOffset = off',
                qpos = qpos',
                nextRefPos = refPos',
                emittedAny = false,
                mapq = mq,
                strand = st,
                seq = #seq item,
                qualBytes = qb
              }
            end
      end

  (* ---- Reading & Coordinate Sort Enforcement ---- *)

  fun pullNextPassing (eng : engine) : (int * Int64.int * sam_record) option =
    if !(#eof eng) then NONE
    else
      let
        val nRefs = Vector.length (#refSeqs (#header eng))
        val cfg = #cfg eng
        fun loop () =
          case #nextRecord eng () of
            NONE => (#eof eng := true; NONE)
          | SOME item =>
              (case (#refId item, #pos item) of
                 (NONE, _) =>
                   if not (hasFlag (#flag item, flagUnmapped)) then
                     failBio (BioError.Format, "MAPPED_WITHOUT_REFID",
                              "mapped SAM record missing refId for " ^ #qname item)
                   else
                     (#seenUnplaced eng := true;
                      loop ())
               | (SOME _, NONE) =>
                   if not (hasFlag (#flag item, flagUnmapped)) then
                     failBio (BioError.Format, "MAPPED_WITHOUT_POS",
                              "mapped SAM record missing pos for " ^ #qname item)
                   else
                     (#seenUnplaced eng := true;
                      loop ())
               | (SOME rid, SOME p) =>
                   let
                     val () =
                       if rid < 0 orelse rid >= nRefs then
                         failBio (BioError.Format, "INVALID_REFID",
                                  "SAM record refId out of header range: " ^ Int.toString rid)
                       else ()
                     val () =
                       if !(#seenUnplaced eng) then
                         failBio (BioError.Format, "UNSORTED_RECORDS",
                                  "coordinate-placed record encountered after unplaced unmapped record")
                       else ()
                     val p0 = BioCoord.posToZero p
                     val () =
                       case !(#lastOrder eng) of
                         NONE => ()
                       | SOME (lrid, lp) =>
                           if rid < lrid orelse (rid = lrid andalso Int64.< (p0, lp)) then
                             failBio (BioError.Format, "OUT_OF_ORDER",
                                      "input records are not coordinate-sorted at " ^ #qname item)
                           else ()
                     val () = #lastOrder eng := SOME (rid, p0)
                     val mq = case #mapq item of SOME m => m | NONE => 0
                     val passes =
                       isMapped item
                       andalso Word16.andb (#flag item, #excludeFlags cfg) = 0w0
                       andalso mq >= #minMapq cfg
                   in
                     if not passes then loop ()
                     else
                       (validateRecordForPileup (#header eng, item);
                        if Int64.<= (cigarRefLength (#cigar item), zero64) then loop ()
                        else SOME (rid, p0, item))
                   end)
      in
        loop ()
      end

  fun peekNextPassing (eng : engine) : (int * Int64.int * sam_record) option =
    case !(#lookahead eng) of
      SOME x => SOME x
    | NONE =>
        (case pullNextPassing eng of
           NONE => NONE
         | SOME x => (#lookahead eng := SOME x; SOME x))

  fun consumeLookahead (eng : engine) : unit =
    #lookahead eng := NONE

  fun admitReadsAtCurrentPos (eng : engine) : unit =
    let
      val ridCur = !(#curRefId eng)
      val posCur = !(#curPos eng)
      val maxD = #maxDepth (#cfg eng)
      val activeCount = ref (List.length (!(#active eng)))
      val added = ref ([] : active_read list)
      fun loop () =
        case peekNextPassing eng of
          NONE => ()
        | SOME (rid, p0, item) =>
            if rid = ridCur andalso p0 = posCur then
              (consumeLookahead eng;
               if !activeCount < maxD then
                 (case makeActiveRead (item, p0) of
                    SOME ar => (added := ar :: !added; activeCount := !activeCount + 1)
                  | NONE => ())
               else ();
               loop ())
            else ()
    in
      loop ();
      if null (!added) then ()
      else #active eng := !(#active eng) @ List.rev (!added)
    end

  fun stepActiveRead (eng : engine, chrom : string, pos0 : Int64.int, ar : active_read,
                      callsAcc : base_call list, nextActiveAcc : active_read list)
      : base_call list * active_read list =
    if Int64.> (#nextRefPos ar, pos0) then
      (callsAcc, ar :: nextActiveAcc)
    else
      case #ops ar of
        [] => (callsAcc, nextActiveAcc)
      | cigarOp :: rest =>
          let
            val off = #opOffset ar
            val qpos = #qpos ar
            val (baseOpt, qualVal, len, qpos') =
              case cigarOp of
                BioAlign.Match n =>
                  let
                    val b = case #seq ar of SOME s => BioSeq.sub (s, qpos) | NONE => #"N"
                    val q = case #qualBytes ar of
                              SOME qb => Word8.toInt (Word8Vector.sub (qb, qpos))
                            | NONE => 30
                  in
                    (SOME b, q, n, qpos + 1)
                  end
              | BioAlign.SeqMatch n =>
                  let
                    val b = case #seq ar of SOME s => BioSeq.sub (s, qpos) | NONE => #"N"
                    val q = case #qualBytes ar of
                              SOME qb => Word8.toInt (Word8Vector.sub (qb, qpos))
                            | NONE => 30
                  in
                    (SOME b, q, n, qpos + 1)
                  end
              | BioAlign.SeqDiff n =>
                  let
                    val b = case #seq ar of SOME s => BioSeq.sub (s, qpos) | NONE => #"N"
                    val q = case #qualBytes ar of
                              SOME qb => Word8.toInt (Word8Vector.sub (qb, qpos))
                            | NONE => 30
                  in
                    (SOME b, q, n, qpos + 1)
                  end
              | BioAlign.Del n =>
                  let
                    val q = case #qualBytes ar of
                              SOME qb =>
                                let val ql = Word8Vector.length qb
                                in
                                  if ql = 0 then 30
                                  else Word8.toInt (Word8Vector.sub (qb, Int.min (qpos, ql - 1)))
                                end
                            | NONE => 30
                  in
                    (NONE, q, n, qpos)
                  end
              | _ =>
                  failBio (BioError.Format, "INVALID_CURSOR_OP",
                           "unexpected CIGAR operation in pileup cursor")
            val off' = off + 1
            val refPosAfter = Int64.+ (pos0, one64)
            val (indelOpt, opsAfter, offAfter) =
              if off' < len then (NONE, #ops ar, off')
              else
                (lookaheadIndel (eng, chrom, rest, #seq ar, qpos', refPosAfter),
                 rest, 0)
            val (opsNext, offNext, qposNext, refPosNext) =
              normalizeCursor (opsAfter, offAfter, qpos', refPosAfter)
            val isStart = not (#emittedAny ar)
            val isEnd = null opsNext
            val minBQ = #minBaseQual (#cfg eng)
            val callsAcc' =
              if qualVal >= minBQ then
                {
                  base = baseOpt,
                  qual = qualVal,
                  mapq = #mapq ar,
                  strand = #strand ar,
                  isReadStart = isStart,
                  isReadEnd = isEnd,
                  indelAfter = indelOpt
                } :: callsAcc
              else callsAcc
            val nextActiveAcc' =
              if isEnd then nextActiveAcc
              else
                {
                  ops = opsNext,
                  opOffset = offNext,
                  qpos = qposNext,
                  nextRefPos = refPosNext,
                  emittedAny = true,
                  mapq = #mapq ar,
                  strand = #strand ar,
                  seq = #seq ar,
                  qualBytes = #qualBytes ar
                } :: nextActiveAcc
          in
            (callsAcc', nextActiveAcc')
          end

  fun minActiveNextPos (active : active_read list) : Int64.int option =
    case active of
      [] => NONE
    | ar :: rest =>
        SOME (List.foldl (fn (x, best) => Int64.min (#nextRefPos x, best)) (#nextRefPos ar) rest)

  fun nextColumnRaw (eng : engine) : column option =
    let
      val skipZero = #skipZeroDepth (#cfg eng)
      fun loop () : column option =
        let
          val hasWork =
            case !(#active eng) of
              _ :: _ => true
            | [] =>
                (case peekNextPassing eng of
                   NONE => false
                 | SOME (rid, p0, _) =>
                     (if not (!(#started eng)) orelse skipZero orelse rid <> !(#curRefId eng) then
                        (#started eng := true;
                         #curRefId eng := rid;
                         #curPos eng := p0)
                      else ();
                      true))
        in
          if not hasWork then NONE
          else
            let
              val () = admitReadsAtCurrentPos eng
              val rid = !(#curRefId eng)
              val pos0 = !(#curPos eng)
              val chrom = #name (Vector.sub (#refSeqs (#header eng), rid))
              fun stepAll ([], callsAcc, nextAcc) = (List.rev callsAcc, List.rev nextAcc)
                | stepAll (ar :: rest, callsAcc, nextAcc) =
                    let
                      val (cAcc', nAcc') = stepActiveRead (eng, chrom, pos0, ar, callsAcc, nextAcc)
                    in
                      stepAll (rest, cAcc', nAcc')
                    end
              val (callsList, nextActive) = stepAll (!(#active eng), [], [])
              val () = #active eng := nextActive
              val () =
                case nextActive of
                  [] =>
                    (case peekNextPassing eng of
                       NONE => ()
                     | SOME (nrid, np0, _) =>
                         if not skipZero andalso nrid = rid then
                           #curPos eng := Int64.+ (pos0, one64)
                         else
                           (#curRefId eng := nrid;
                            #curPos eng := np0))
                | _ =>
                    if skipZero then
                      let
                        val nextActiveMin =
                          case minActiveNextPos nextActive of
                            SOME p => p
                          | NONE => Int64.+ (pos0, one64)
                        val nextReadPos =
                          case peekNextPassing eng of
                            SOME (nrid, np0, _) =>
                              if nrid = rid then Int64.min (nextActiveMin, np0)
                              else nextActiveMin
                          | NONE => nextActiveMin
                      in
                        #curPos eng := Int64.max (Int64.+ (pos0, one64), nextReadPos)
                      end
                    else
                      #curPos eng := Int64.+ (pos0, one64)
              val depth = List.length callsList
            in
              if skipZero andalso depth = 0 then loop ()
              else
                let
                  val refB = fetchRefBase (eng, chrom, pos0)
                  val col = {
                    refId = rid,
                    chrom = chrom,
                    pos = BioCoord.posFromZero pos0,
                    refBase = refB,
                    depth = depth,
                    calls = Vector.fromList callsList
                  }
                in
                  SOME col
                end
            end
        end
    in
      loop ()
    end

  (* ---- Public Streaming API ---- *)

  fun openEngine (cfg : config) {header : sam_header, nextRecord : unit -> sam_record option} : engine =
    let
      val () = validateConfig cfg
    in
      {
        cfg = cfg,
        header = header,
        nextRecord = nextRecord,
        refCache = ref NONE,
        lookahead = ref NONE,
        lastOrder = ref NONE,
        seenUnplaced = ref false,
        eof = ref false,
        started = ref false,
        curRefId = ref 0,
        curPos = ref zero64,
        active = ref [],
        peekedCol = ref NONE
      }
    end
    handle exn => wrapExn exn

  fun nextColumn (eng : engine) : column option =
    (case !(#peekedCol eng) of
       SOME col => (#peekedCol eng := NONE; SOME col)
     | NONE => nextColumnRaw eng)
    handle exn => wrapExn exn

  (* ---- Diploid Genotype Likelihoods & Consensus ---- *)

  fun baseIndex (c : char) : int option =
    case Ascii.toUpperChar c of
      #"A" => SOME 0
    | #"C" => SOME 1
    | #"G" => SOME 2
    | #"T" => SOME 3
    | _ => NONE

  fun indexToBase (i : int) : char =
    case i of
      0 => #"A"
    | 1 => #"C"
    | 2 => #"G"
    | _ => #"T"

  fun iupacConsensus (a : int, b : int) : char =
    if a = b then indexToBase a
    else
      let
        val lo = Int.min (a, b)
        val hi = Int.max (a, b)
      in
        case (lo, hi) of
          (0, 1) => #"M"
        | (0, 2) => #"R"
        | (0, 3) => #"W"
        | (1, 2) => #"S"
        | (1, 3) => #"Y"
        | (2, 3) => #"K"
        | _ => #"N"
      end

  fun logSumExpArr (arr : real array, n : int) : real =
    let
      fun findMax (i : int, best : real) : real =
        if i >= n then best
        else findMax (i + 1, Real.max (best, Array.sub (arr, i)))
      val m = findMax (1, Array.sub (arr, 0))
    in
      if not (Real.isFinite m) then m
      else
        let
          fun sumExp (i : int, acc : real) : real =
            if i >= n then acc
            else sumExp (i + 1, acc + Math.exp (Array.sub (arr, i) - m))
        in
          m + Math.ln (sumExp (0, 0.0))
        end
    end

  fun geno10Index (a : int, b : int) : int =
    let
      val lo = Int.min (a, b)
      val hi = Int.max (a, b)
    in
      case lo of
        0 => hi
      | 1 => 3 + hi
      | 2 => 5 + hi
      | _ => 9
    end

  val geno10Pairs : (int * int) vector = Vector.fromList [
    (0, 0), (0, 1), (0, 2), (0, 3),
    (1, 1), (1, 2), (1, 3),
    (2, 2), (2, 3),
    (3, 3)
  ]

  val ln10 : real = Math.ln 10.0

  fun callLocus {priorHet : real} (col : column) : locus_call =
    let
      val () =
        if not (Real.isFinite priorHet) orelse priorHet <= 0.0 orelse priorHet >= 1.0 then
          failBio (BioError.InvalidArgument, "INVALID_PRIOR_HET",
                   "priorHet must be finite and in (0, 1)")
        else ()
      val counts = Array.array (4, 0)
      val ll = Array.array (10, 0.0)
      val calls = #calls col
      val nCalls = Vector.length calls
      fun accumCall i =
        if i >= nCalls then ()
        else
          let
            val bc = Vector.sub (calls, i)
          in
            (case #base bc of
               NONE => ()
             | SOME ch =>
                 (case baseIndex ch of
                    NONE => ()
                  | SOME b =>
                      let
                        val () = Array.update (counts, b, Array.sub (counts, b) + 1)
                        val qClamped = Int.max (2, Int.min (93, #qual bc))
                        val eps = Real.min (0.749, BioSeq.phredToErrorProb qClamped)
                        val lpMatch = Math.ln (1.0 - eps)
                        val lpHet = Math.ln (0.5 - eps / 3.0)
                        val lpMismatch = Math.ln (eps / 3.0)
                        fun addGeno g =
                          if g >= 10 then ()
                          else
                            let
                              val (a1, a2) = Vector.sub (geno10Pairs, g)
                              val delta =
                                if a1 = a2 then
                                  if b = a1 then lpMatch else lpMismatch
                                else
                                  if b = a1 orelse b = a2 then lpHet else lpMismatch
                            in
                              Array.update (ll, g, Array.sub (ll, g) + delta);
                              addGeno (g + 1)
                            end
                      in
                        addGeno 0
                      end));
            accumCall (i + 1)
          end
      val () = accumCall 0
      val (refBaseChar, refIdxOpt) =
        case #refBase col of
          SOME rc =>
            let val uc = Ascii.toUpperChar rc in
              case baseIndex uc of
                SOME idx => (uc, SOME idx)
              | NONE =>
                  let
                    fun bestIdx (i, bIdx, bCnt) =
                      if i >= 4 then (bIdx, bCnt)
                      else
                        let val c = Array.sub (counts, i)
                        in if c > bCnt then bestIdx (i + 1, i, c) else bestIdx (i + 1, bIdx, bCnt) end
                    val (bIdx, bCnt) = bestIdx (0, 0, 0)
                  in
                    if bCnt > 0 then (indexToBase bIdx, SOME bIdx) else (#"N", NONE)
                  end
            end
        | NONE =>
            let
              fun bestIdx (i, bIdx, bCnt) =
                if i >= 4 then (bIdx, bCnt)
                else
                  let val c = Array.sub (counts, i)
                  in if c > bCnt then bestIdx (i + 1, i, c) else bestIdx (i + 1, bIdx, bCnt) end
              val (bIdx, bCnt) = bestIdx (0, 0, 0)
            in
              if bCnt > 0 then (indexToBase bIdx, SOME bIdx) else (#"N", NONE)
            end
      val priors = Array.array (10, 0.0)
      val () =
        case refIdxOpt of
          NONE =>
            let
              val wHom = (1.0 - priorHet) / 4.0
              val wHet = priorHet / 6.0
              fun fill g =
                if g >= 10 then ()
                else
                  let val (a, b) = Vector.sub (geno10Pairs, g)
                  in
                    Array.update (priors, g, Math.ln (if a = b then wHom else wHet));
                    fill (g + 1)
                  end
            in
              fill 0
            end
        | SOME rIdx =>
            let
              val wRefHom = 1.0 - priorHet
              val wAltHom = 0.5 * priorHet / 3.0
              val wHet = priorHet / 6.0
              val totalW = wRefHom + 3.0 * wAltHom + 6.0 * wHet
              fun fill g =
                if g >= 10 then ()
                else
                  let
                    val (a, b) = Vector.sub (geno10Pairs, g)
                    val w =
                      if a = b then (if a = rIdx then wRefHom else wAltHom)
                      else wHet
                  in
                    Array.update (priors, g, Math.ln (w / totalW));
                    fill (g + 1)
                  end
            in
              fill 0
            end
      val logPost = Array.tabulate (10, fn g => Array.sub (priors, g) + Array.sub (ll, g))
      val logZ = logSumExpArr (logPost, 10)
      val bestG =
        let
          fun findBest (g, bg, bv) =
            if g >= 10 then bg
            else
              let val v = Array.sub (logPost, g)
              in if v > bv then findBest (g + 1, g, v) else findBest (g + 1, bg, bv) end
        in
          findBest (1, 0, Array.sub (logPost, 0))
        end
      val totalConcrete = Array.sub (counts, 0) + Array.sub (counts, 1) +
                          Array.sub (counts, 2) + Array.sub (counts, 3)
      val consensusBase =
        if totalConcrete = 0 then refBaseChar
        else
          let val (a, b) = Vector.sub (geno10Pairs, bestG)
          in iupacConsensus (a, b) end
      val qualPhred =
        if totalConcrete = 0 then 0.0
        else
          case refIdxOpt of
            NONE => 0.0
          | SOME rIdx =>
              let
                val refG = geno10Index (rIdx, rIdx)
                val diff = Array.sub (logPost, refG) - logZ
              in
                if diff >= 0.0 then 0.0
                else Real.max (0.0, ~10.0 * diff / ln10)
              end
      val altBases =
        case refIdxOpt of
          NONE => []
        | SOME rIdx =>
            let
              val obsAlts =
                List.filter (fn i => i <> rIdx andalso Array.sub (counts, i) > 0) [0, 1, 2, 3]
              val sortedAlts =
                VectorSort.sort (fn (i, j) =>
                  case Int.compare (Array.sub (counts, j), Array.sub (counts, i)) of
                    EQUAL => Int.compare (i, j)
                  | ord => ord) (Vector.fromList obsAlts)
            in
              List.tabulate (Vector.length sortedAlts, fn k => indexToBase (Vector.sub (sortedAlts, k)))
            end
      val phredLikelihoods =
        case refIdxOpt of
          NONE => [0]
        | SOME rIdx =>
            let
              val alleleIdxs = rIdx :: List.map (fn c => Option.valOf (baseIndex c)) altBases
              val m = List.length alleleIdxs
              val alleleVec = Vector.fromList alleleIdxs
              fun collectPairs (b, acc) =
                if b >= m then List.rev acc
                else
                  let
                    fun inner (a, acc2) =
                      if a > b then acc2
                      else
                        let
                          val ia = Vector.sub (alleleVec, a)
                          val ib = Vector.sub (alleleVec, b)
                          val g = geno10Index (ia, ib)
                        in
                          inner (a + 1, Array.sub (ll, g) :: acc2)
                        end
                  in
                    collectPairs (b + 1, inner (0, acc))
                  end
              val rawLls = collectPairs (0, [])
              val maxLl = List.foldl Real.max (hd rawLls) (tl rawLls)
            in
              List.map (fn v =>
                let val ph = Real.round (~10.0 * (v - maxLl) / ln10)
                in if ph < 0 then 0 else ph end) rawLls
            end
    in
      {
        chrom = #chrom col,
        pos = #pos col,
        refBase = refBaseChar,
        altBases = altBases,
        depth = #depth col,
        consensusBase = consensusBase,
        phredLikelihoods = phredLikelihoods,
        qualPhred = qualPhred
      }
    end
    handle exn => wrapExn exn

  (* ---- Bridge to BioPopGen.variant_record ---- *)

  fun locusCallToVcf (hdr : BioPopGen.vcf_header, sampleName : string, call : locus_call) : BioPopGen.variant_record =
    let
      val pls = #phredLikelihoods call
      val m = List.length (#altBases call)
      val expectedLen = ((m + 1) * (m + 2)) div 2
      val () =
        if List.length pls <> expectedLen then
          failBio (BioError.InvalidArgument, "INVALID_PL_LENGTH",
                   "phredLikelihoods length does not match allele count")
        else ()
      val (bestA, bestB, secondPl) =
        let
          fun walk (b, a, bestPl, bestPair, secPlOpt, rest) =
            case rest of
              [] => (#1 bestPair, #2 bestPair, bestPl, secPlOpt)
            | pl :: tl =>
                let
                  val (bestPl', bestPair', secPlOpt') =
                    if pl < bestPl then (pl, (a, b), SOME bestPl)
                    else
                      let
                        val sec' =
                          case secPlOpt of
                            NONE => SOME pl
                          | SOME s => SOME (Int.min (s, pl))
                      in
                        (bestPl, bestPair, sec')
                      end
                  val (a', b') = if a < b then (a + 1, b) else (0, b + 1)
                in
                  walk (b', a', bestPl', bestPair', secPlOpt', tl)
                end
          val firstPl = case pls of p :: _ => p | [] => 0
        in
          case pls of
            [] => (0, 0, 99)
          | _ :: tl =>
              let val (ba, bb, bp, spOpt) = walk (1, 0, firstPl, (0, 0), NONE, tl) in
                case spOpt of
                  NONE => (ba, bb, 99)
                | SOME sp => (ba, bb, Int.min (99, Int.max (0, sp - bp)))
              end
        end
      val gt = [
        {allele = SOME bestA, phased = false},
        {allele = SOME bestB, phased = false}
      ]
      val sampleFields = [
        ("GT", BioPopGen.ValGenotype gt),
        ("DP", BioPopGen.ValInts [SOME (#depth call)]),
        ("GQ", BioPopGen.ValInts [SOME secondPl]),
        ("PL", BioPopGen.ValInts (List.map SOME pls))
      ]
      val hdrSamples = #samples hdr
      val nHdr = Vector.length hdrSamples
      val samplesVec =
        if nHdr = 0 then
          if sampleName = "" then Vector.fromList []
          else Vector.fromList [sampleFields]
        else
          let
            fun findSample i =
              if i >= nHdr then NONE
              else if Vector.sub (hdrSamples, i) = sampleName then SOME i
              else findSample (i + 1)
          in
            case findSample 0 of
              NONE =>
                failBio (BioError.InvalidArgument, "UNKNOWN_VCF_SAMPLE",
                         "sample '" ^ sampleName ^ "' not present in VCF header")
            | SOME targetIdx =>
                Vector.tabulate (nHdr, fn i => if i = targetIdx then sampleFields else [])
          end
    in
      {
        chrom = #chrom call,
        pos = #pos call,
        ids = [],
        refAllele = Char.toString (#refBase call),
        altAlleles = List.map (fn c => BioPopGen.AltBases (Char.toString c)) (#altBases call),
        qual = SOME (#qualPhred call),
        filters = ["PASS"],
        info = [("DP", BioPopGen.ValInts [SOME (#depth call)])],
        formatKeys = ["GT", "DP", "GQ", "PL"],
        samples = samplesVec
      }
    end
    handle exn => wrapExn exn

  (* ---- Bounded-Memory Depth Summary ---- *)

  fun summarizeDepth {thresholds : int list} (eng : engine, region : BioCoord.region) : depth_summary =
    let
      val chrom = BioCoord.regionChrom region
      val span = BioCoord.regionSpan region
      val {start = regStart, stop = regStop} = BioCoord.toZeroHalfOpen span
      val totalBases = BioCoord.regionLength region
      val zeroInf = IntInf.fromInt 0
      val oneInf = IntInf.fromInt 1
    in
      case findRefId (#header eng, chrom) of
        NONE =>
          {
            region = region,
            coveredBases = zero64,
            totalBases = totalBases,
            meanDepth = 0.0,
            medianDepth = 0.0,
            maxDepth = 0,
            fractionAtLeast = List.map (fn t => (t, 0.0)) thresholds
          }
      | SOME targetRid =>
          let
            val arrCap = 65536
            val histArr = Array.array (arrCap, zeroInf)
            val overflowMap = ref (IntMap.empty : IntInf.int IntMap.map)
            val seenBases = ref zeroInf
            val coveredBases = ref zeroInf
            val sumDepth = ref zeroInf
            val maxD = ref 0
            fun addCount (d : int, c : IntInf.int) : unit =
              if d < arrCap then
                Array.update (histArr, d, IntInf.+ (Array.sub (histArr, d), c))
              else
                let
                  val prev = case IntMap.find (!overflowMap, d) of SOME v => v | NONE => zeroInf
                in
                  overflowMap := IntMap.insert (!overflowMap, d, IntInf.+ (prev, c))
                end
            fun loop () =
              case nextColumn eng of
                NONE => ()
              | SOME col =>
                  let
                    val rid = #refId col
                    val p0 = BioCoord.posToZero (#pos col)
                  in
                    if rid < targetRid orelse (rid = targetRid andalso Int64.< (p0, regStart)) then
                      loop ()
                    else if rid > targetRid orelse Int64.>= (p0, regStop) then
                      #peekedCol eng := SOME col
                    else
                      let
                        val d = #depth col
                      in
                        seenBases := IntInf.+ (!seenBases, oneInf);
                        sumDepth := IntInf.+ (!sumDepth, IntInf.fromInt d);
                        if d >= 1 then coveredBases := IntInf.+ (!coveredBases, oneInf) else ();
                        if d > !maxD then maxD := d else ();
                        addCount (d, oneInf);
                        loop ()
                      end
                  end
            val () = loop ()
            val totalInf = Int64.toLarge totalBases
            val missingInf = IntInf.max (zeroInf, IntInf.- (totalInf, !seenBases))
            val () = if IntInf.> (missingInf, zeroInf) then addCount (0, missingInf) else ()
            val meanDepth =
              if IntInf.<= (totalInf, zeroInf) then 0.0
              else Real.fromLargeInt (!sumDepth) / Real.fromLargeInt totalInf
            val sortedOverflow = IntMap.toList (!overflowMap)
            fun kthDepth (k : IntInf.int) : int =
              let
                fun scanArr (d : int, acc : IntInf.int) : int =
                  if d >= arrCap then scanOverflow (sortedOverflow, acc)
                  else
                    let val c = Array.sub (histArr, d)
                    in
                      if IntInf.<= (c, zeroInf) then scanArr (d + 1, acc)
                      else
                        let val acc' = IntInf.+ (acc, c)
                        in if IntInf.> (acc', k) then d else scanArr (d + 1, acc') end
                    end
                and scanOverflow (xs, acc) =
                  case xs of
                    [] => !maxD
                  | (d, c) :: rest =>
                      let val acc' = IntInf.+ (acc, c)
                      in if IntInf.> (acc', k) then d else scanOverflow (rest, acc') end
              in
                scanArr (0, zeroInf)
              end
            val medianDepth =
              if IntInf.<= (totalInf, zeroInf) then 0.0
              else
                let
                  val twoInf = IntInf.fromInt 2
                  val half = IntInf.div (totalInf, twoInf)
                in
                  if IntInf.mod (totalInf, twoInf) = oneInf then
                    Real.fromInt (kthDepth half)
                  else
                    let
                      val d1 = kthDepth (IntInf.- (half, oneInf))
                      val d2 = kthDepth half
                    in
                      0.5 * (Real.fromInt d1 + Real.fromInt d2)
                    end
                end
            fun countAtLeast (t : int) : IntInf.int =
              if t <= 0 then totalInf
              else
                let
                  val arrAcc =
                    let
                      fun sumArr (d : int, acc : IntInf.int) : IntInf.int =
                        if d >= arrCap then acc
                        else sumArr (d + 1, IntInf.+ (acc, Array.sub (histArr, d)))
                    in
                      if t < arrCap then sumArr (t, zeroInf) else zeroInf
                    end
                in
                  List.foldl (fn ((d, c), acc) =>
                    if d >= t then IntInf.+ (acc, c) else acc) arrAcc sortedOverflow
                end
            val fracList =
              List.map (fn t =>
                let
                  val f =
                    if IntInf.<= (totalInf, zeroInf) then 0.0
                    else Real.fromLargeInt (countAtLeast t) / Real.fromLargeInt totalInf
                in
                  (t, f)
                end) thresholds
          in
            {
              region = region,
              coveredBases = Int64.fromLarge (!coveredBases),
              totalBases = totalBases,
              meanDepth = meanDepth,
              medianDepth = medianDepth,
              maxDepth = !maxD,
              fractionAtLeast = fracList
            }
          end
    end
    handle exn => wrapExn exn
end
