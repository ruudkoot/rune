(* Pure-SML pairwise and progressive multiple sequence alignment engine:
   standard substitution matrices, Myers bit-parallel edit distance, exact DP
   (NW/SW/SemiGlobal/Overlap with linear, affine, and dual-affine gaps),
   Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment (WFA),
   Karlin-Altschul statistics, and progressive MSA with iterative refinement. *)

(* Implements: BIO_ALIGN *)
structure BioAlign :> BIO_ALIGN =
struct
  type subst_matrix = {
    alphabet : BioSeq.alphabet option,
    scores : int Array.array,
    defaultScore : int
  }

  datatype align_mode =
      Global
    | Local
    | SemiGlobal
    | Overlap

  datatype gap_model =
      LinearGap of int
    | AffineGap of {openCost : int, extendCost : int}
    | DualAffineGap of {
        open1 : int, extend1 : int,
        open2 : int, extend2 : int
      }

  datatype strategy =
      ExactDp
    | Hirschberg
    | Banded of {bandwidth : int}
    | XDrop of {drop : int}
    | Wavefront

  datatype myers_mode =
      MyersGlobal
    | MyersInfix
    | MyersPrefix

  type align_config = {
    mode : align_mode,
    matrix : subst_matrix,
    gaps : gap_model,
    strategy : strategy,
    limits : BioLimits.limits
  }

  datatype cigar_op =
      Match of int
    | Ins of int
    | Del of int
    | RefSkip of int
    | SoftClip of int
    | HardClip of int
    | Pad of int
    | SeqMatch of int
    | SeqDiff of int

  type alignment = {
    score : int,
    queryStart : int,
    queryStop : int,
    targetStart : int,
    targetStop : int,
    cigar : cigar_op list,
    matches : int,
    mismatches : int,
    gaps : int
  }

  type myers_result = {
    editDistance : int,
    targetStart : int,
    targetStop : int,
    cigar : cigar_op list option
  }

  type karlin_altschul = {
    lambda : real,
    k : real,
    bitScore : real,
    eValue : real
  }

  val negInf : int = ~500000000

  fun subInf (x : int, d : int) : int =
    if x <= negInf then negInf else x - d

  fun addInf (x : int, y : int) : int =
    if x <= negInf orelse y <= negInf then negInf else x + y

  structure WfaStateKey =
  struct
    type hash_key = int * int * int
    fun hash (s, i, j) = Hash.triple (Hash.int, Hash.int, Hash.int) (s, i, j)
    fun same (a : int * int * int, b : int * int * int) = a = b
  end
  structure WfaVisited = HashTableFn (WfaStateKey)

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
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioAlign")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds maximum vector/array size")
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioAlign")
    | CharBuf.CapacityExceeded => failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded")
    | _ => failBio (BioError.InvalidArgument, "INTERNAL_ERROR", "unexpected error in BioAlign")

  (* ---- Substitution Matrices ---- *)

  fun normCharFor (alphaOpt : BioSeq.alphabet option, c : char) : char =
    case alphaOpt of
      SOME BioSeq.Custom => c
    | _ => Ascii.toUpperChar c

  fun substScore (m : subst_matrix, a : char, b : char) : int =
    let
      val ca = Char.ord (normCharFor (#alphabet m, a))
      val cb = Char.ord (normCharFor (#alphabet m, b))
    in
      if ca >= 0 andalso ca < 128 andalso cb >= 0 andalso cb < 128 then
        Array.sub (#scores m, ca * 128 + cb)
      else
        #defaultScore m
    end

  fun customMatrix {alphabet : BioSeq.alphabet, scores : (char * char * int) list, defaultScore : int} : subst_matrix =
    let
      val arr = Array.array (128 * 128, defaultScore)
      val alphaOpt = SOME alphabet
      val () =
        List.app (fn (a, b, s) =>
          let
            val ca = Char.ord (normCharFor (alphaOpt, a))
            val cb = Char.ord (normCharFor (alphaOpt, b))
          in
            if ca >= 0 andalso ca < 128 andalso cb >= 0 andalso cb < 128 then
              Array.update (arr, ca * 128 + cb, s)
            else ()
          end) scores
    in
      {alphabet = alphaOpt, scores = arr, defaultScore = defaultScore}
    end

  fun dnaSimple {match : int, mismatch : int} : subst_matrix =
    let
      val arr = Array.array (128 * 128, mismatch)
      val bases = [#"A", #"C", #"G", #"T", #"U"]
      fun setPair (a, b, v) =
        Array.update (arr, Char.ord a * 128 + Char.ord b, v)
      val () = List.app (fn b => setPair (b, b, match)) bases
      val () = setPair (#"T", #"U", match)
      val () = setPair (#"U", #"T", match)
    in
      {alphabet = SOME BioSeq.Dna, scores = arr, defaultScore = mismatch}
    end

  fun buildMatrix (alphaOpt : BioSeq.alphabet option, alphabetChars : string, rows : int list list, defaultScore : int) : subst_matrix =
    let
      val arr = Array.array (128 * 128, defaultScore)
      val n = String.size alphabetChars
      fun fillRow (i : int, []) = ()
        | fillRow (i, row :: rest) =
            let
              val ci = Char.ord (String.sub (alphabetChars, i))
              fun fillCol (j : int, []) = ()
                | fillCol (j, v :: vs) =
                    let val cj = Char.ord (String.sub (alphabetChars, j)) in
                      Array.update (arr, ci * 128 + cj, v);
                      fillCol (j + 1, vs)
                    end
            in
              fillCol (0, row);
              fillRow (i + 1, rest)
            end
      val () = fillRow (0, rows)
      val () =
        case alphaOpt of
          SOME BioSeq.Dna =>
            if CharVector.exists (fn c => c = #"T") alphabetChars
               andalso not (CharVector.exists (fn c => c = #"U") alphabetChars) then
              let
                val tOrd = Char.ord #"T"
                val uOrd = Char.ord #"U"
                fun copyU i =
                  if i >= 128 then ()
                  else
                    (Array.update (arr, uOrd * 128 + i, Array.sub (arr, tOrd * 128 + i));
                     Array.update (arr, i * 128 + uOrd, Array.sub (arr, i * 128 + tOrd));
                     copyU (i + 1))
              in
                copyU 0;
                Array.update (arr, uOrd * 128 + uOrd, Array.sub (arr, tOrd * 128 + tOrd))
              end
            else ()
        | _ => ()
    in
      {alphabet = alphaOpt, scores = arr, defaultScore = defaultScore}
    end

  val ednafull : subst_matrix =
    buildMatrix (SOME BioSeq.Dna, "ATGCSWRYKMBVHDN", [
      [ 5, ~4, ~4, ~4, ~4,  1,  1, ~4, ~4,  1, ~4, ~1, ~1, ~1, ~2],
      [~4,  5, ~4, ~4, ~4,  1, ~4,  1,  1, ~4, ~1, ~4, ~1, ~1, ~2],
      [~4, ~4,  5, ~4,  1, ~4,  1, ~4,  1, ~4, ~1, ~1, ~4, ~1, ~2],
      [~4, ~4, ~4,  5,  1, ~4, ~4,  1, ~4,  1, ~1, ~1, ~1, ~4, ~2],
      [~4, ~4,  1,  1, ~1, ~4, ~2, ~2, ~2, ~2, ~1, ~1, ~3, ~3, ~1],
      [ 1,  1, ~4, ~4, ~4, ~1, ~2, ~2, ~2, ~2, ~3, ~3, ~1, ~1, ~1],
      [ 1, ~4,  1, ~4, ~2, ~2, ~1, ~4, ~2, ~2, ~3, ~1, ~3, ~1, ~1],
      [~4,  1, ~4,  1, ~2, ~2, ~4, ~1, ~2, ~2, ~1, ~3, ~1, ~3, ~1],
      [~4,  1,  1, ~4, ~2, ~2, ~2, ~2, ~1, ~4, ~1, ~3, ~3, ~1, ~1],
      [ 1, ~4, ~4,  1, ~2, ~2, ~2, ~2, ~4, ~1, ~3, ~1, ~1, ~3, ~1],
      [~4, ~1, ~1, ~1, ~1, ~3, ~3, ~1, ~1, ~3, ~1, ~2, ~2, ~2, ~1],
      [~1, ~4, ~1, ~1, ~1, ~3, ~1, ~3, ~3, ~1, ~2, ~1, ~2, ~2, ~1],
      [~1, ~1, ~4, ~1, ~3, ~1, ~3, ~1, ~3, ~1, ~2, ~2, ~1, ~2, ~1],
      [~1, ~1, ~1, ~4, ~3, ~1, ~1, ~3, ~1, ~3, ~2, ~2, ~2, ~1, ~1],
      [~2, ~2, ~2, ~2, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1]
    ], ~4)

  val hoxd70 : subst_matrix =
    buildMatrix (SOME BioSeq.Dna, "ACGT", [
      [  91, ~114,  ~31, ~123],
      [~114,  100, ~125,  ~31],
      [ ~31, ~125,  100, ~114],
      [~123,  ~31, ~114,   91]
    ], ~125)

  val protAlphaStr = "ARNDCQEGHILKMFPSTWYVBZX*"

  val blosum45 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 5, ~2, ~1, ~2, ~1, ~1, ~1,  0, ~2, ~1, ~1, ~1, ~1, ~2, ~1,  1,  0, ~2, ~2,  0, ~1, ~1,  0, ~5],
      [~2,  7,  0, ~1, ~3,  1,  0, ~2,  0, ~3, ~2,  3, ~1, ~2, ~2, ~1, ~1, ~2, ~1, ~2, ~1,  0, ~1, ~5],
      [~1,  0,  6,  2, ~2,  0,  0,  0,  1, ~2, ~3,  0, ~2, ~2, ~2,  1,  0, ~4, ~2, ~3,  4,  0, ~1, ~5],
      [~2, ~1,  2,  7, ~3,  0,  2, ~1,  0, ~4, ~3,  0, ~3, ~4, ~1,  0, ~1, ~4, ~2, ~3,  5,  1, ~1, ~5],
      [~1, ~3, ~2, ~3, 12, ~3, ~3, ~3, ~3, ~3, ~2, ~3, ~2, ~2, ~4, ~1, ~1, ~5, ~3, ~1, ~2, ~3, ~2, ~5],
      [~1,  1,  0,  0, ~3,  6,  2, ~2,  1, ~2, ~2,  1,  0, ~4, ~1,  0, ~1, ~2, ~1, ~3,  0,  4, ~1, ~5],
      [~1,  0,  0,  2, ~3,  2,  6, ~2,  0, ~3, ~2,  1, ~2, ~3,  0,  0, ~1, ~3, ~2, ~3,  1,  4, ~1, ~5],
      [ 0, ~2,  0, ~1, ~3, ~2, ~2,  7, ~2, ~4, ~3, ~2, ~2, ~3, ~2,  0, ~2, ~2, ~3, ~3, ~1, ~2, ~1, ~5],
      [~2,  0,  1,  0, ~3,  1,  0, ~2, 10, ~3, ~2, ~1,  0, ~2, ~2, ~1, ~2, ~3,  2, ~3,  0,  0, ~1, ~5],
      [~1, ~3, ~2, ~4, ~3, ~2, ~3, ~4, ~3,  5,  2, ~3,  2,  0, ~2, ~2, ~1, ~2,  0,  3, ~3, ~3, ~1, ~5],
      [~1, ~2, ~3, ~3, ~2, ~2, ~2, ~3, ~2,  2,  5, ~3,  2,  1, ~3, ~3, ~1, ~2,  0,  1, ~3, ~2, ~1, ~5],
      [~1,  3,  0,  0, ~3,  1,  1, ~2, ~1, ~3, ~3,  5, ~1, ~3, ~1, ~1, ~1, ~2, ~1, ~2,  0,  1, ~1, ~5],
      [~1, ~1, ~2, ~3, ~2,  0, ~2, ~2,  0,  2,  2, ~1,  6,  0, ~2, ~2, ~1, ~2,  0,  1, ~2, ~1, ~1, ~5],
      [~2, ~2, ~2, ~4, ~2, ~4, ~3, ~3, ~2,  0,  1, ~3,  0,  8, ~3, ~2, ~1,  1,  3,  0, ~3, ~3, ~1, ~5],
      [~1, ~2, ~2, ~1, ~4, ~1,  0, ~2, ~2, ~2, ~3, ~1, ~2, ~3,  9, ~1, ~1, ~3, ~3, ~3, ~2, ~1, ~1, ~5],
      [ 1, ~1,  1,  0, ~1,  0,  0,  0, ~1, ~2, ~3, ~1, ~2, ~2, ~1,  4,  2, ~4, ~2, ~1,  0,  0,  0, ~5],
      [ 0, ~1,  0, ~1, ~1, ~1, ~1, ~2, ~2, ~1, ~1, ~1, ~1, ~1, ~1,  2,  5, ~3, ~1,  0,  0, ~1,  0, ~5],
      [~2, ~2, ~4, ~4, ~5, ~2, ~3, ~2, ~3, ~2, ~2, ~2, ~2,  1, ~3, ~4, ~3, 15,  3, ~3, ~4, ~2, ~2, ~5],
      [~2, ~1, ~2, ~2, ~3, ~1, ~2, ~3,  2,  0,  0, ~1,  0,  3, ~3, ~2, ~1,  3,  8, ~1, ~2, ~2, ~1, ~5],
      [ 0, ~2, ~3, ~3, ~1, ~3, ~3, ~3, ~3,  3,  1, ~2,  1,  0, ~3, ~1,  0, ~3, ~1,  5, ~3, ~3, ~1, ~5],
      [~1, ~1,  4,  5, ~2,  0,  1, ~1,  0, ~3, ~3,  0, ~2, ~3, ~2,  0,  0, ~4, ~2, ~3,  4,  2, ~1, ~5],
      [~1,  0,  0,  1, ~3,  4,  4, ~2,  0, ~3, ~2,  1, ~1, ~3, ~1,  0, ~1, ~2, ~2, ~3,  2,  4, ~1, ~5],
      [ 0, ~1, ~1, ~1, ~2, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1,  0,  0, ~2, ~1, ~1, ~1, ~1, ~1, ~5],
      [~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5,  1]
    ], ~5)

  val blosum50 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 5, ~2, ~1, ~2, ~1, ~1, ~1,  0, ~2, ~1, ~2, ~1, ~1, ~3, ~1,  1,  0, ~3, ~2,  0, ~2, ~1, ~1, ~5],
      [~2,  7, ~1, ~2, ~4,  1,  0, ~3,  0, ~4, ~3,  3, ~2, ~3, ~3, ~1, ~1, ~3, ~1, ~3, ~1,  0, ~1, ~5],
      [~1, ~1,  7,  2, ~2,  0,  0,  0,  1, ~3, ~4,  0, ~2, ~4, ~2,  1,  0, ~4, ~2, ~3,  4,  0, ~1, ~5],
      [~2, ~2,  2,  8, ~4,  0,  2, ~1, ~1, ~4, ~4, ~1, ~4, ~5, ~1,  0, ~1, ~5, ~3, ~4,  5,  1, ~1, ~5],
      [~1, ~4, ~2, ~4, 13, ~3, ~3, ~3, ~3, ~2, ~2, ~3, ~2, ~2, ~4, ~1, ~1, ~5, ~3, ~1, ~3, ~3, ~2, ~5],
      [~1,  1,  0,  0, ~3,  7,  2, ~2,  1, ~3, ~2,  2,  0, ~4, ~1,  0, ~1, ~1, ~1, ~3,  0,  4, ~1, ~5],
      [~1,  0,  0,  2, ~3,  2,  6, ~3,  0, ~4, ~3,  1, ~2, ~3, ~1, ~1, ~1, ~3, ~2, ~3,  1,  5, ~1, ~5],
      [ 0, ~3,  0, ~1, ~3, ~2, ~3,  8, ~2, ~4, ~4, ~2, ~3, ~4, ~2,  0, ~2, ~3, ~3, ~4, ~1, ~2, ~2, ~5],
      [~2,  0,  1, ~1, ~3,  1,  0, ~2, 10, ~4, ~3,  0, ~1, ~1, ~2, ~1, ~2, ~3,  2, ~4,  0,  0, ~1, ~5],
      [~1, ~4, ~3, ~4, ~2, ~3, ~4, ~4, ~4,  5,  2, ~3,  2,  0, ~3, ~3, ~1, ~3, ~1,  4, ~4, ~3, ~1, ~5],
      [~2, ~3, ~4, ~4, ~2, ~2, ~3, ~4, ~3,  2,  5, ~3,  3,  1, ~4, ~3, ~1, ~2, ~1,  1, ~4, ~3, ~1, ~5],
      [~1,  3,  0, ~1, ~3,  2,  1, ~2,  0, ~3, ~3,  6, ~2, ~4, ~1,  0, ~1, ~3, ~2, ~3,  0,  1, ~1, ~5],
      [~1, ~2, ~2, ~4, ~2,  0, ~2, ~3, ~1,  2,  3, ~2,  7,  0, ~3, ~2, ~1, ~1,  0,  1, ~3, ~1, ~1, ~5],
      [~3, ~3, ~4, ~5, ~2, ~4, ~3, ~4, ~1,  0,  1, ~4,  0,  8, ~4, ~3, ~2,  1,  4, ~1, ~4, ~4, ~2, ~5],
      [~1, ~3, ~2, ~1, ~4, ~1, ~1, ~2, ~2, ~3, ~4, ~1, ~3, ~4, 10, ~1, ~1, ~4, ~3, ~3, ~2, ~1, ~2, ~5],
      [ 1, ~1,  1,  0, ~1,  0, ~1,  0, ~1, ~3, ~3,  0, ~2, ~3, ~1,  5,  2, ~4, ~2, ~2,  0,  0, ~1, ~5],
      [ 0, ~1,  0, ~1, ~1, ~1, ~1, ~2, ~2, ~1, ~1, ~1, ~1, ~2, ~1,  2,  5, ~3, ~2,  0,  0, ~1,  0, ~5],
      [~3, ~3, ~4, ~5, ~5, ~1, ~3, ~3, ~3, ~3, ~2, ~3, ~1,  1, ~4, ~4, ~3, 15,  2, ~3, ~5, ~2, ~3, ~5],
      [~2, ~1, ~2, ~3, ~3, ~1, ~2, ~3,  2, ~1, ~1, ~2,  0,  4, ~3, ~2, ~2,  2,  8, ~1, ~3, ~2, ~1, ~5],
      [ 0, ~3, ~3, ~4, ~1, ~3, ~3, ~4, ~4,  4,  1, ~3,  1, ~1, ~3, ~2,  0, ~3, ~1,  5, ~4, ~3, ~1, ~5],
      [~2, ~1,  4,  5, ~3,  0,  1, ~1,  0, ~4, ~4,  0, ~3, ~4, ~2,  0,  0, ~5, ~3, ~4,  5,  2, ~1, ~5],
      [~1,  0,  0,  1, ~3,  4,  5, ~2,  0, ~3, ~3,  1, ~1, ~4, ~1,  0, ~1, ~2, ~2, ~3,  2,  5, ~1, ~5],
      [~1, ~1, ~1, ~1, ~2, ~1, ~1, ~2, ~1, ~1, ~1, ~1, ~1, ~2, ~2, ~1,  0, ~3, ~1, ~1, ~1, ~1, ~1, ~5],
      [~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5, ~5,  1]
    ], ~5)

  val blosum62 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 4, ~1, ~2, ~2,  0, ~1, ~1,  0, ~2, ~1, ~1, ~1, ~1, ~2, ~1,  1,  0, ~3, ~2,  0, ~2, ~1,  0, ~4],
      [~1,  5,  0, ~2, ~3,  1,  0, ~2,  0, ~3, ~2,  2, ~1, ~3, ~2, ~1, ~1, ~3, ~2, ~3, ~1,  0, ~1, ~4],
      [~2,  0,  6,  1, ~3,  0,  0,  0,  1, ~3, ~3,  0, ~2, ~3, ~2,  1,  0, ~4, ~2, ~3,  3,  0, ~1, ~4],
      [~2, ~2,  1,  6, ~3,  0,  2, ~1, ~1, ~3, ~4, ~1, ~3, ~3, ~1,  0, ~1, ~4, ~3, ~3,  4,  1, ~1, ~4],
      [ 0, ~3, ~3, ~3,  9, ~3, ~4, ~3, ~3, ~1, ~1, ~3, ~1, ~2, ~3, ~1, ~1, ~2, ~2, ~1, ~3, ~3, ~2, ~4],
      [~1,  1,  0,  0, ~3,  5,  2, ~2,  0, ~3, ~2,  1,  0, ~3, ~1,  0, ~1, ~2, ~1, ~2,  0,  3, ~1, ~4],
      [~1,  0,  0,  2, ~4,  2,  5, ~2,  0, ~3, ~3,  1, ~2, ~3, ~1,  0, ~1, ~3, ~2, ~2,  1,  4, ~1, ~4],
      [ 0, ~2,  0, ~1, ~3, ~2, ~2,  6, ~2, ~4, ~4, ~2, ~3, ~3, ~2,  0, ~2, ~2, ~3, ~3, ~1, ~2, ~1, ~4],
      [~2,  0,  1, ~1, ~3,  0,  0, ~2,  8, ~3, ~3, ~1, ~2, ~1, ~2, ~1, ~2, ~2,  2, ~3,  0,  0, ~1, ~4],
      [~1, ~3, ~3, ~3, ~1, ~3, ~3, ~4, ~3,  4,  2, ~3,  1,  0, ~3, ~2, ~1, ~3, ~1,  3, ~3, ~3, ~1, ~4],
      [~1, ~2, ~3, ~4, ~1, ~2, ~3, ~4, ~3,  2,  4, ~2,  2,  0, ~3, ~2, ~1, ~2, ~1,  1, ~4, ~3, ~1, ~4],
      [~1,  2,  0, ~1, ~3,  1,  1, ~2, ~1, ~3, ~2,  5, ~1, ~3, ~1,  0, ~1, ~3, ~2, ~2,  0,  1, ~1, ~4],
      [~1, ~1, ~2, ~3, ~1,  0, ~2, ~3, ~2,  1,  2, ~1,  5,  0, ~2, ~1, ~1, ~1, ~1,  1, ~3, ~1, ~1, ~4],
      [~2, ~3, ~3, ~3, ~2, ~3, ~3, ~3, ~1,  0,  0, ~3,  0,  6, ~4, ~2, ~2,  1,  3, ~1, ~3, ~3, ~1, ~4],
      [~1, ~2, ~2, ~1, ~3, ~1, ~1, ~2, ~2, ~3, ~3, ~1, ~2, ~4,  7, ~1, ~1, ~4, ~3, ~2, ~2, ~1, ~2, ~4],
      [ 1, ~1,  1,  0, ~1,  0,  0,  0, ~1, ~2, ~2,  0, ~1, ~2, ~1,  4,  1, ~3, ~2, ~2,  0,  0,  0, ~4],
      [ 0, ~1,  0, ~1, ~1, ~1, ~1, ~2, ~2, ~1, ~1, ~1, ~1, ~2, ~1,  1,  5, ~2, ~2,  0, ~1, ~1,  0, ~4],
      [~3, ~3, ~4, ~4, ~2, ~2, ~3, ~2, ~2, ~3, ~2, ~3, ~1,  1, ~4, ~3, ~2, 11,  2, ~3, ~4, ~3, ~2, ~4],
      [~2, ~2, ~2, ~3, ~2, ~1, ~2, ~3,  2, ~1, ~1, ~2, ~1,  3, ~3, ~2, ~2,  2,  7, ~1, ~3, ~2, ~1, ~4],
      [ 0, ~3, ~3, ~3, ~1, ~2, ~2, ~3, ~3,  3,  1, ~2,  1, ~1, ~2, ~2,  0, ~3, ~1,  4, ~3, ~2, ~1, ~4],
      [~2, ~1,  3,  4, ~3,  0,  1, ~1,  0, ~3, ~4,  0, ~3, ~3, ~2,  0, ~1, ~4, ~3, ~3,  4,  1, ~1, ~4],
      [~1,  0,  0,  1, ~3,  3,  4, ~2,  0, ~3, ~3,  1, ~1, ~3, ~1,  0, ~1, ~3, ~2, ~2,  1,  4, ~1, ~4],
      [ 0, ~1, ~1, ~1, ~2, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~2,  0,  0, ~2, ~1, ~1, ~1, ~1, ~1, ~4],
      [~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4, ~4,  1]
    ], ~4)

  val blosum80 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 7, ~3, ~3, ~3, ~1, ~2, ~2,  0, ~3, ~3, ~3, ~1, ~2, ~4, ~1,  2,  0, ~5, ~4, ~1, ~3, ~2, ~1, ~8],
      [~3,  9, ~1, ~3, ~6,  1, ~1, ~4,  0, ~5, ~4,  3, ~3, ~5, ~3, ~2, ~2, ~5, ~4, ~4, ~2,  0, ~2, ~8],
      [~3, ~1,  9,  2, ~5,  0, ~1, ~1,  1, ~6, ~6,  0, ~4, ~6, ~4,  1,  0, ~7, ~4, ~5,  5, ~1, ~2, ~8],
      [~3, ~3,  2, 10, ~7, ~1,  2, ~3, ~2, ~7, ~7, ~2, ~6, ~6, ~3, ~1, ~2, ~8, ~6, ~6,  6,  1, ~3, ~8],
      [~1, ~6, ~5, ~7, 13, ~5, ~7, ~6, ~7, ~2, ~3, ~6, ~3, ~4, ~6, ~2, ~2, ~5, ~5, ~2, ~6, ~7, ~4, ~8],
      [~2,  1,  0, ~1, ~5,  9,  3, ~4,  1, ~5, ~4,  2, ~1, ~5, ~3, ~1, ~1, ~4, ~3, ~4, ~1,  5, ~2, ~8],
      [~2, ~1, ~1,  2, ~7,  3,  8, ~4,  0, ~6, ~6,  1, ~4, ~6, ~2, ~1, ~2, ~6, ~5, ~4,  1,  6, ~2, ~8],
      [ 0, ~4, ~1, ~3, ~6, ~4, ~4,  9, ~4, ~7, ~7, ~3, ~5, ~6, ~5, ~1, ~3, ~6, ~6, ~6, ~2, ~4, ~3, ~8],
      [~3,  0,  1, ~2, ~7,  1,  0, ~4, 12, ~6, ~5, ~1, ~4, ~2, ~4, ~2, ~3, ~4,  3, ~5, ~1,  0, ~2, ~8],
      [~3, ~5, ~6, ~7, ~2, ~5, ~6, ~7, ~6,  7,  2, ~5,  2, ~1, ~5, ~4, ~2, ~5, ~3,  4, ~6, ~6, ~2, ~8],
      [~3, ~4, ~6, ~7, ~3, ~4, ~6, ~7, ~5,  2,  6, ~4,  3,  0, ~5, ~4, ~3, ~4, ~2,  1, ~7, ~5, ~2, ~8],
      [~1,  3,  0, ~2, ~6,  2,  1, ~3, ~1, ~5, ~4,  8, ~3, ~5, ~2, ~1, ~1, ~6, ~4, ~4, ~1,  1, ~2, ~8],
      [~2, ~3, ~4, ~6, ~3, ~1, ~4, ~5, ~4,  2,  3, ~3,  9,  0, ~4, ~3, ~1, ~3, ~3,  1, ~5, ~3, ~2, ~8],
      [~4, ~5, ~6, ~6, ~4, ~5, ~6, ~6, ~2, ~1,  0, ~5,  0, 10, ~6, ~4, ~4,  0,  4, ~2, ~6, ~6, ~3, ~8],
      [~1, ~3, ~4, ~3, ~6, ~3, ~2, ~5, ~4, ~5, ~5, ~2, ~4, ~6, 12, ~2, ~3, ~7, ~6, ~4, ~4, ~2, ~3, ~8],
      [ 2, ~2,  1, ~1, ~2, ~1, ~1, ~1, ~2, ~4, ~4, ~1, ~3, ~4, ~2,  7,  2, ~6, ~3, ~3,  0, ~1, ~1, ~8],
      [ 0, ~2,  0, ~2, ~2, ~1, ~2, ~3, ~3, ~2, ~3, ~1, ~1, ~4, ~3,  2,  8, ~5, ~3,  0, ~1, ~2, ~1, ~8],
      [~5, ~5, ~7, ~8, ~5, ~4, ~6, ~6, ~4, ~5, ~4, ~6, ~3,  0, ~7, ~6, ~5, 16,  3, ~5, ~8, ~5, ~5, ~8],
      [~4, ~4, ~4, ~6, ~5, ~3, ~5, ~6,  3, ~3, ~2, ~4, ~3,  4, ~6, ~3, ~3,  3, 11, ~3, ~5, ~4, ~3, ~8],
      [~1, ~4, ~5, ~6, ~2, ~4, ~4, ~6, ~5,  4,  1, ~4,  1, ~2, ~4, ~3,  0, ~5, ~3,  7, ~6, ~4, ~2, ~8],
      [~3, ~2,  5,  6, ~6, ~1,  1, ~2, ~1, ~6, ~7, ~1, ~5, ~6, ~4,  0, ~1, ~8, ~5, ~6,  6,  0, ~3, ~8],
      [~2,  0, ~1,  1, ~7,  5,  6, ~4,  0, ~6, ~5,  1, ~3, ~6, ~2, ~1, ~2, ~5, ~4, ~4,  0,  6, ~1, ~8],
      [~1, ~2, ~2, ~3, ~4, ~2, ~2, ~3, ~2, ~2, ~2, ~2, ~2, ~3, ~3, ~1, ~1, ~5, ~3, ~2, ~3, ~1, ~2, ~8],
      [~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8,  1]
    ], ~8)

  val blosum90 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 5, ~2, ~2, ~3, ~1, ~1, ~1,  0, ~2, ~2, ~2, ~1, ~2, ~3, ~1,  1,  0, ~4, ~3, ~1, ~2, ~1, ~1, ~6],
      [~2,  6, ~1, ~3, ~5,  1, ~1, ~3,  0, ~4, ~3,  2, ~2, ~4, ~3, ~1, ~2, ~4, ~3, ~3, ~2,  0, ~2, ~6],
      [~2, ~1,  7,  1, ~4,  0, ~1, ~1,  0, ~4, ~4,  0, ~3, ~4, ~3,  0,  0, ~5, ~3, ~4,  4, ~1, ~2, ~6],
      [~3, ~3,  1,  7, ~5, ~1,  1, ~2, ~2, ~5, ~5, ~1, ~4, ~5, ~3, ~1, ~2, ~6, ~4, ~5,  4,  0, ~2, ~6],
      [~1, ~5, ~4, ~5,  9, ~4, ~6, ~4, ~5, ~2, ~2, ~4, ~2, ~3, ~4, ~2, ~2, ~4, ~4, ~2, ~4, ~5, ~3, ~6],
      [~1,  1,  0, ~1, ~4,  7,  2, ~3,  1, ~4, ~3,  1,  0, ~4, ~2, ~1, ~1, ~3, ~3, ~3, ~1,  4, ~1, ~6],
      [~1, ~1, ~1,  1, ~6,  2,  6, ~3, ~1, ~4, ~4,  0, ~3, ~5, ~2, ~1, ~1, ~5, ~4, ~3,  0,  4, ~2, ~6],
      [ 0, ~3, ~1, ~2, ~4, ~3, ~3,  6, ~3, ~5, ~5, ~2, ~4, ~5, ~3, ~1, ~3, ~4, ~5, ~5, ~2, ~3, ~2, ~6],
      [~2,  0,  0, ~2, ~5,  1, ~1, ~3,  8, ~4, ~4, ~1, ~3, ~2, ~3, ~2, ~2, ~3,  1, ~4, ~1,  0, ~2, ~6],
      [~2, ~4, ~4, ~5, ~2, ~4, ~4, ~5, ~4,  5,  1, ~4,  1, ~1, ~4, ~3, ~1, ~4, ~2,  3, ~5, ~4, ~2, ~6],
      [~2, ~3, ~4, ~5, ~2, ~3, ~4, ~5, ~4,  1,  5, ~3,  2,  0, ~4, ~3, ~2, ~3, ~2,  0, ~5, ~4, ~2, ~6],
      [~1,  2,  0, ~1, ~4,  1,  0, ~2, ~1, ~4, ~3,  6, ~2, ~4, ~2, ~1, ~1, ~5, ~3, ~3, ~1,  1, ~1, ~6],
      [~2, ~2, ~3, ~4, ~2,  0, ~3, ~4, ~3,  1,  2, ~2,  7, ~1, ~3, ~2, ~1, ~2, ~2,  0, ~4, ~2, ~1, ~6],
      [~3, ~4, ~4, ~5, ~3, ~4, ~5, ~5, ~2, ~1,  0, ~4, ~1,  7, ~4, ~3, ~3,  0,  3, ~2, ~4, ~4, ~2, ~6],
      [~1, ~3, ~3, ~3, ~4, ~2, ~2, ~3, ~3, ~4, ~4, ~2, ~3, ~4,  8, ~2, ~2, ~5, ~4, ~3, ~3, ~2, ~2, ~6],
      [ 1, ~1,  0, ~1, ~2, ~1, ~1, ~1, ~2, ~3, ~3, ~1, ~2, ~3, ~2,  5,  1, ~4, ~3, ~2,  0, ~1, ~1, ~6],
      [ 0, ~2,  0, ~2, ~2, ~1, ~1, ~3, ~2, ~1, ~2, ~1, ~1, ~3, ~2,  1,  6, ~4, ~2, ~1, ~1, ~1, ~1, ~6],
      [~4, ~4, ~5, ~6, ~4, ~3, ~5, ~4, ~3, ~4, ~3, ~5, ~2,  0, ~5, ~4, ~4, 11,  2, ~3, ~6, ~4, ~3, ~6],
      [~3, ~3, ~3, ~4, ~4, ~3, ~4, ~5,  1, ~2, ~2, ~3, ~2,  3, ~4, ~3, ~2,  2,  8, ~3, ~4, ~3, ~2, ~6],
      [~1, ~3, ~4, ~5, ~2, ~3, ~3, ~5, ~4,  3,  0, ~3,  0, ~2, ~3, ~2, ~1, ~3, ~3,  5, ~4, ~3, ~2, ~6],
      [~2, ~2,  4,  4, ~4, ~1,  0, ~2, ~1, ~5, ~5, ~1, ~4, ~4, ~3,  0, ~1, ~6, ~4, ~4,  4,  0, ~2, ~6],
      [~1,  0, ~1,  0, ~5,  4,  4, ~3,  0, ~4, ~4,  1, ~2, ~4, ~2, ~1, ~1, ~4, ~3, ~3,  0,  4, ~1, ~6],
      [~1, ~2, ~2, ~2, ~3, ~1, ~2, ~2, ~2, ~2, ~2, ~1, ~1, ~2, ~2, ~1, ~1, ~3, ~2, ~2, ~2, ~1, ~2, ~6],
      [~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6, ~6,  1]
    ], ~6)

  val pam30 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [  6,  ~7, ~4,  ~3,  ~6,  ~4,  ~2,  ~2, ~7,  ~5,  ~6,  ~7,  ~5,  ~8,  ~2,  0,  ~1, ~13,  ~8,  ~2,  ~3,  ~3,  ~3, ~17],
      [ ~7,   8, ~6, ~10,  ~8,  ~2,  ~9,  ~9, ~2,  ~5,  ~8,   0,  ~4,  ~9,  ~4, ~3,  ~6,  ~2, ~10,  ~8,  ~7,  ~4,  ~6, ~17],
      [ ~4,  ~6,  8,   2, ~11,  ~3,  ~2,  ~3,  0,  ~5,  ~7,  ~1,  ~9,  ~9,  ~6,  0,  ~2,  ~8,  ~4,  ~8,   6,  ~3,  ~3, ~17],
      [ ~3, ~10,  2,   8, ~14,  ~2,   2,  ~3, ~4,  ~7, ~12,  ~4, ~11, ~15,  ~8, ~4,  ~5, ~15, ~11,  ~8,   6,   1,  ~5, ~17],
      [ ~6,  ~8, ~11, ~14, 10, ~14, ~14,  ~9, ~7,  ~6, ~15, ~14, ~13, ~13,  ~8, ~3,  ~8, ~15,  ~4,  ~6, ~12, ~14,  ~9, ~17],
      [ ~4,  ~2, ~3,  ~2, ~14,   8,   1,  ~7,  1,  ~8,  ~5,  ~3,  ~4, ~13,  ~3, ~5,  ~5, ~13, ~12,  ~7,  ~3,   6,  ~5, ~17],
      [ ~2,  ~9, ~2,   2, ~14,   1,   8,  ~4, ~5,  ~5,  ~9,  ~4,  ~7, ~14,  ~5, ~4,  ~6, ~17,  ~8,  ~6,   1,   6,  ~5, ~17],
      [ ~2,  ~9, ~3,  ~3,  ~9,  ~7,  ~4,   6, ~9, ~11, ~10,  ~7,  ~8,  ~9,  ~6, ~2,  ~6, ~15, ~14,  ~5,  ~3,  ~5,  ~5, ~17],
      [ ~7,  ~2,  0,  ~4,  ~7,   1,  ~5,  ~9,  9,  ~9,  ~6,  ~6, ~10,  ~6,  ~4, ~6,  ~7,  ~7,  ~3,  ~6,  ~1,  ~1,  ~5, ~17],
      [ ~5,  ~5, ~5,  ~7,  ~6,  ~8,  ~5, ~11, ~9,   8,  ~1,  ~6,  ~1,  ~2,  ~8, ~7,  ~2, ~14,  ~6,   2,  ~6,  ~6,  ~5, ~17],
      [ ~6,  ~8, ~7, ~12, ~15,  ~5,  ~9, ~10, ~6,  ~1,   7,  ~8,   1,  ~3,  ~7, ~8,  ~7,  ~6,  ~7,  ~2,  ~9,  ~7,  ~6, ~17],
      [ ~7,   0, ~1,  ~4, ~14,  ~3,  ~4,  ~7, ~6,  ~6,  ~8,   7,  ~2, ~14,  ~6, ~4,  ~3, ~12,  ~9,  ~9,  ~2,  ~4,  ~5, ~17],
      [ ~5,  ~4, ~9, ~11, ~13,  ~4,  ~7,  ~8, ~10, ~1,   1,  ~2,  11,  ~4,  ~8, ~5,  ~4, ~13, ~11,  ~1, ~10,  ~5,  ~5, ~17],
      [ ~8,  ~9, ~9, ~15, ~13, ~13, ~14,  ~9, ~6,  ~2,  ~3, ~14,  ~4,   9, ~10, ~6,  ~9,  ~4,   2,  ~8, ~10, ~13,  ~8, ~17],
      [ ~2,  ~4, ~6,  ~8,  ~8,  ~3,  ~5,  ~6, ~4,  ~8,  ~7,  ~6,  ~8, ~10,   8, ~2,  ~4, ~14, ~13,  ~6,  ~7,  ~4,  ~5, ~17],
      [  0,  ~3,  0,  ~4,  ~3,  ~5,  ~4,  ~2, ~6,  ~7,  ~8,  ~4,  ~5,  ~6,  ~2,  6,   0,  ~5,  ~7,  ~6,  ~1,  ~5,  ~3, ~17],
      [ ~1,  ~6, ~2,  ~5,  ~8,  ~5,  ~6,  ~6, ~7,  ~2,  ~7,  ~3,  ~4,  ~9,  ~4,  0,   7, ~13,  ~6,  ~3,  ~3,  ~6,  ~4, ~17],
      [~13,  ~2, ~8, ~15, ~15, ~13, ~17, ~15, ~7, ~14,  ~6, ~12, ~13,  ~4, ~14, ~5, ~13,  13,  ~5, ~15, ~10, ~14, ~11, ~17],
      [ ~8, ~10, ~4, ~11,  ~4, ~12,  ~8, ~14, ~3,  ~6,  ~7,  ~9, ~11,   2, ~13, ~7,  ~6,  ~5,  10,  ~7,  ~6,  ~9,  ~7, ~17],
      [ ~2,  ~8, ~8,  ~8,  ~6,  ~7,  ~6,  ~5, ~6,   2,  ~2,  ~9,  ~1,  ~8,  ~6, ~6,  ~3, ~15,  ~7,   7,  ~8,  ~6,  ~5, ~17],
      [ ~3,  ~7,  6,   6, ~12,  ~3,   1,  ~3, ~1,  ~6,  ~9,  ~2, ~10, ~10,  ~7, ~1,  ~3, ~10,  ~6,  ~8,   6,   0,  ~5, ~17],
      [ ~3,  ~4, ~3,   1, ~14,   6,   6,  ~5, ~1,  ~6,  ~7,  ~4,  ~5, ~13,  ~4, ~5,  ~6, ~14,  ~9,  ~6,   0,   6,  ~5, ~17],
      [ ~3,  ~6, ~3,  ~5,  ~9,  ~5,  ~5,  ~5, ~5,  ~5,  ~6,  ~5,  ~5,  ~8,  ~5, ~3,  ~4, ~11,  ~7,  ~5,  ~5,  ~5,  ~5, ~17],
      [~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17, ~17,   1]
    ], ~17)

  val pam70 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [  5, ~4, ~2,  ~1, ~4, ~2, ~1,  0, ~4, ~2, ~4, ~4, ~3,  ~6,  0,  1,  1,  ~9, ~5, ~1, ~1, ~1, ~2, ~11],
      [ ~4,  8, ~3,  ~6, ~5,  0, ~5, ~6,  0, ~3, ~6,  2, ~2,  ~7, ~2, ~1, ~4,   0, ~7, ~5, ~4, ~2, ~3, ~11],
      [ ~2, ~3,  6,   3, ~7, ~1,  0, ~1,  1, ~3, ~5,  0, ~5,  ~6, ~3,  1,  0,  ~6, ~3, ~5,  5, ~1, ~2, ~11],
      [ ~1, ~6,  3,   6, ~9,  0,  3, ~1, ~1, ~5, ~8, ~2, ~7, ~10, ~4, ~1, ~2, ~10, ~7, ~5,  5,  2, ~3, ~11],
      [ ~4, ~5, ~7,  ~9,  9, ~9, ~9, ~6, ~5, ~4, ~10, ~9, ~9, ~8, ~5, ~1, ~5, ~11, ~2, ~4, ~8, ~9, ~6, ~11],
      [ ~2,  0, ~1,   0, ~9,  7,  2, ~4,  2, ~5, ~3, ~1, ~2,  ~9, ~1, ~3, ~3,  ~8, ~8, ~4, ~1,  5, ~2, ~11],
      [ ~1, ~5,  0,   3, ~9,  2,  6, ~2, ~2, ~4, ~6, ~2, ~4,  ~9, ~3, ~2, ~3, ~11, ~6, ~4,  2,  5, ~3, ~11],
      [  0, ~6, ~1,  ~1, ~6, ~4, ~2,  6, ~6, ~6, ~7, ~5, ~6,  ~7, ~3,  0, ~3, ~10, ~9, ~3, ~1, ~3, ~3, ~11],
      [ ~4,  0,  1,  ~1, ~5,  2, ~2, ~6,  8, ~6, ~4, ~3, ~6,  ~4, ~2, ~3, ~4,  ~5, ~1, ~4,  0,  1, ~3, ~11],
      [ ~2, ~3, ~3,  ~5, ~4, ~5, ~4, ~6, ~6,  7,  1, ~4,  1,   0, ~5, ~4, ~1,  ~9, ~4,  3, ~4, ~4, ~3, ~11],
      [ ~4, ~6, ~5,  ~8, ~10, ~3, ~6, ~7, ~4, 1,  6, ~5,  2,  ~1, ~5, ~6, ~4,  ~4, ~4,  0, ~6, ~4, ~4, ~11],
      [ ~4,  2,  0,  ~2, ~9, ~1, ~2, ~5, ~3, ~4, ~5,  6,  0,  ~9, ~4, ~2, ~1,  ~7, ~7, ~6, ~1, ~2, ~3, ~11],
      [ ~3, ~2, ~5,  ~7, ~9, ~2, ~4, ~6, ~6,  1,  2,  0, 10,  ~2, ~5, ~3, ~2,  ~8, ~7,  0, ~6, ~3, ~3, ~11],
      [ ~6, ~7, ~6, ~10, ~8, ~9, ~9, ~7, ~4,  0, ~1, ~9, ~2,   8, ~7, ~4, ~6,  ~2,  4, ~5, ~7, ~9, ~5, ~11],
      [  0, ~2, ~3,  ~4, ~5, ~1, ~3, ~3, ~2, ~5, ~5, ~4, ~5,  ~7,  7,  0, ~2,  ~9, ~9, ~3, ~4, ~2, ~3, ~11],
      [  1, ~1,  1,  ~1, ~1, ~3, ~2,  0, ~3, ~4, ~6, ~2, ~3,  ~4,  0,  5,  2,  ~3, ~5, ~3,  0, ~2, ~1, ~11],
      [  1, ~4,  0,  ~2, ~5, ~3, ~3, ~3, ~4, ~1, ~4, ~1, ~2,  ~6, ~2,  2,  6,  ~8, ~4, ~1, ~1, ~3, ~2, ~11],
      [ ~9,  0, ~6, ~10, ~11, ~8, ~11, ~10, ~5, ~9, ~4, ~7, ~8, ~2, ~9, ~3, ~8,  13, ~3, ~10, ~7, ~10, ~7, ~11],
      [ ~5, ~7, ~3,  ~7, ~2, ~8, ~6, ~9, ~1, ~4, ~4, ~7, ~7,   4, ~9, ~5, ~4,  ~3,  9, ~5, ~4, ~7, ~5, ~11],
      [ ~1, ~5, ~5,  ~5, ~4, ~4, ~4, ~3, ~4,  3,  0, ~6,  0,  ~5, ~3, ~3, ~1, ~10, ~5,  6, ~5, ~4, ~2, ~11],
      [ ~1, ~4,  5,   5, ~8, ~1,  2, ~1,  0, ~4, ~6, ~1, ~6,  ~7, ~4,  0, ~1,  ~7, ~4, ~5,  5,  1, ~2, ~11],
      [ ~1, ~2, ~1,   2, ~9,  5,  5, ~3,  1, ~4, ~4, ~2, ~3,  ~9, ~2, ~2, ~3, ~10, ~7, ~4,  1,  5, ~3, ~11],
      [ ~2, ~3, ~2,  ~3, ~6, ~2, ~3, ~3, ~3, ~3, ~4, ~3, ~3,  ~5, ~3, ~1, ~2,  ~7, ~5, ~2, ~2, ~3, ~3, ~11],
      [~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, ~11, 1]
    ], ~11)

  val pam120 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 3, ~3, ~1,  0, ~3, ~1,  0,  1, ~3, ~1, ~3, ~2, ~2, ~4,  1,  1,  1, ~7, ~4,  0,  0, ~1, ~1, ~8],
      [~3,  6, ~1, ~3, ~4,  1, ~3, ~4,  1, ~2, ~4,  2, ~1, ~5, ~1, ~1, ~2,  1, ~5, ~3, ~2, ~1, ~2, ~8],
      [~1, ~1,  4,  2, ~5,  0,  1,  0,  2, ~2, ~4,  1, ~3, ~4, ~2,  1,  0, ~4, ~2, ~3,  3,  0, ~1, ~8],
      [ 0, ~3,  2,  5, ~7,  1,  3,  0,  0, ~3, ~5, ~1, ~4, ~7, ~3,  0, ~1, ~8, ~5, ~3,  4,  3, ~2, ~8],
      [~3, ~4, ~5, ~7,  9, ~7, ~7, ~4, ~4, ~3, ~7, ~7, ~6, ~6, ~4,  0, ~3, ~8, ~1, ~3, ~6, ~7, ~4, ~8],
      [~1,  1,  0,  1, ~7,  6,  2, ~3,  3, ~3, ~2,  0, ~1, ~6,  0, ~2, ~2, ~6, ~5, ~3,  0,  4, ~1, ~8],
      [ 0, ~3,  1,  3, ~7,  2,  5, ~1, ~1, ~3, ~4, ~1, ~3, ~7, ~2, ~1, ~2, ~8, ~5, ~3,  2,  4, ~1, ~8],
      [ 1, ~4,  0,  0, ~4, ~3, ~1,  5, ~4, ~4, ~5, ~3, ~4, ~5, ~2,  1, ~1, ~8, ~6, ~2,  0, ~2, ~2, ~8],
      [~3,  1,  2,  0, ~4,  3, ~1, ~4,  7, ~4, ~3, ~2, ~4, ~3, ~1, ~2, ~3, ~5, ~1, ~3,  1,  1, ~2, ~8],
      [~1, ~2, ~2, ~3, ~3, ~3, ~3, ~4, ~4,  6,  1, ~3,  1,  0, ~3, ~2,  0, ~6, ~2,  3, ~3, ~3, ~1, ~8],
      [~3, ~4, ~4, ~5, ~7, ~2, ~4, ~5, ~3,  1,  5, ~4,  3,  1, ~3, ~4, ~3, ~3, ~2,  1, ~4, ~3, ~2, ~8],
      [~2,  2,  1, ~1, ~7,  0, ~1, ~3, ~2, ~3, ~4,  5,  0, ~7, ~2, ~1, ~1, ~5, ~5, ~4,  0, ~1, ~2, ~8],
      [~2, ~1, ~3, ~4, ~6, ~1, ~3, ~4, ~4,  1,  3,  0,  8, ~1, ~3, ~2, ~1, ~6, ~4,  1, ~3, ~2, ~2, ~8],
      [~4, ~5, ~4, ~7, ~6, ~6, ~7, ~5, ~3,  0,  1, ~7, ~1,  8, ~5, ~3, ~4, ~1,  4, ~3, ~5, ~6, ~3, ~8],
      [ 1, ~1, ~2, ~3, ~4,  0, ~2, ~2, ~1, ~3, ~3, ~2, ~3, ~5,  6,  1, ~1, ~7, ~6, ~2, ~2, ~1, ~2, ~8],
      [ 1, ~1,  1,  0,  0, ~2, ~1,  1, ~2, ~2, ~4, ~1, ~2, ~3,  1,  3,  2, ~2, ~3, ~2,  0, ~1, ~1, ~8],
      [ 1, ~2,  0, ~1, ~3, ~2, ~2, ~1, ~3,  0, ~3, ~1, ~1, ~4, ~1,  2,  4, ~6, ~3,  0,  0, ~2, ~1, ~8],
      [~7,  1, ~4, ~8, ~8, ~6, ~8, ~8, ~5, ~6, ~3, ~5, ~6, ~1, ~7, ~2, ~6, 12, ~2, ~8, ~6, ~7, ~5, ~8],
      [~4, ~5, ~2, ~5, ~1, ~5, ~5, ~6, ~1, ~2, ~2, ~5, ~4,  4, ~6, ~3, ~3, ~2,  8, ~3, ~3, ~5, ~3, ~8],
      [ 0, ~3, ~3, ~3, ~3, ~3, ~3, ~2, ~3,  3,  1, ~4,  1, ~3, ~2, ~2,  0, ~8, ~3,  5, ~3, ~3, ~1, ~8],
      [ 0, ~2,  3,  4, ~6,  0,  2,  0,  1, ~3, ~4,  0, ~3, ~5, ~2,  0,  0, ~6, ~3, ~3,  3,  2, ~1, ~8],
      [~1, ~1,  0,  3, ~7,  4,  4, ~2,  1, ~3, ~3, ~1, ~2, ~6, ~1, ~1, ~2, ~7, ~5, ~3,  2,  4, ~1, ~8],
      [~1, ~2, ~1, ~2, ~4, ~1, ~1, ~2, ~2, ~1, ~2, ~2, ~2, ~3, ~2, ~1, ~1, ~5, ~3, ~1, ~1, ~1, ~2, ~8],
      [~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8,  1]
    ], ~8)

  val pam250 : subst_matrix =
    buildMatrix (SOME BioSeq.Protein, protAlphaStr, [
      [ 2, ~2,  0,  0, ~2,  0,  0,  1, ~1, ~1, ~2, ~1, ~1, ~3,  1,  1,  1, ~6, ~3,  0,  0,  0,  0, ~8],
      [~2,  6,  0, ~1, ~4,  1, ~1, ~3,  2, ~2, ~3,  3,  0, ~4,  0,  0, ~1,  2, ~4, ~2, ~1,  0, ~1, ~8],
      [ 0,  0,  2,  2, ~4,  1,  1,  0,  2, ~2, ~3,  1, ~2, ~3,  0,  1,  0, ~4, ~2, ~2,  2,  1,  0, ~8],
      [ 0, ~1,  2,  4, ~5,  2,  3,  1,  1, ~2, ~4,  0, ~3, ~6, ~1,  0,  0, ~7, ~4, ~2,  3,  3, ~1, ~8],
      [~2, ~4, ~4, ~5, 12, ~5, ~5, ~3, ~3, ~2, ~6, ~5, ~5, ~4, ~3,  0, ~2, ~8,  0, ~2, ~4, ~5, ~3, ~8],
      [ 0,  1,  1,  2, ~5,  4,  2, ~1,  3, ~2, ~2,  1, ~1, ~5,  0, ~1, ~1, ~5, ~4, ~2,  1,  3, ~1, ~8],
      [ 0, ~1,  1,  3, ~5,  2,  4,  0,  1, ~2, ~3,  0, ~2, ~5, ~1,  0,  0, ~7, ~4, ~2,  3,  3, ~1, ~8],
      [ 1, ~3,  0,  1, ~3, ~1,  0,  5, ~2, ~3, ~4, ~2, ~3, ~5,  0,  1,  0, ~7, ~5, ~1,  0,  0, ~1, ~8],
      [~1,  2,  2,  1, ~3,  3,  1, ~2,  6, ~2, ~2,  0, ~2, ~2,  0, ~1, ~1, ~3,  0, ~2,  1,  2, ~1, ~8],
      [~1, ~2, ~2, ~2, ~2, ~2, ~2, ~3, ~2,  5,  2, ~2,  2,  1, ~2, ~1,  0, ~5, ~1,  4, ~2, ~2, ~1, ~8],
      [~2, ~3, ~3, ~4, ~6, ~2, ~3, ~4, ~2,  2,  6, ~3,  4,  2, ~3, ~3, ~2, ~2, ~1,  2, ~3, ~3, ~1, ~8],
      [~1,  3,  1,  0, ~5,  1,  0, ~2,  0, ~2, ~3,  5,  0, ~5, ~1,  0,  0, ~3, ~4, ~2,  1,  0, ~1, ~8],
      [~1,  0, ~2, ~3, ~5, ~1, ~2, ~3, ~2,  2,  4,  0,  6,  0, ~2, ~2, ~1, ~4, ~2,  2, ~2, ~2, ~1, ~8],
      [~3, ~4, ~3, ~6, ~4, ~5, ~5, ~5, ~2,  1,  2, ~5,  0,  9, ~5, ~3, ~3,  0,  7, ~1, ~4, ~5, ~2, ~8],
      [ 1,  0,  0, ~1, ~3,  0, ~1,  0,  0, ~2, ~3, ~1, ~2, ~5,  6,  1,  0, ~6, ~5, ~1, ~1,  0, ~1, ~8],
      [ 1,  0,  1,  0,  0, ~1,  0,  1, ~1, ~1, ~3,  0, ~2, ~3,  1,  2,  1, ~2, ~3, ~1,  0,  0,  0, ~8],
      [ 1, ~1,  0,  0, ~2, ~1,  0,  0, ~1,  0, ~2,  0, ~1, ~3,  0,  1,  3, ~5, ~3,  0,  0, ~1,  0, ~8],
      [~6,  2, ~4, ~7, ~8, ~5, ~7, ~7, ~3, ~5, ~2, ~3, ~4,  0, ~6, ~2, ~5, 17,  0, ~6, ~5, ~6, ~4, ~8],
      [~3, ~4, ~2, ~4,  0, ~4, ~4, ~5,  0, ~1, ~1, ~4, ~2,  7, ~5, ~3, ~3,  0, 10, ~2, ~3, ~4, ~2, ~8],
      [ 0, ~2, ~2, ~2, ~2, ~2, ~2, ~1, ~2,  4,  2, ~2,  2, ~1, ~1, ~1,  0, ~6, ~2,  4, ~2, ~2, ~1, ~8],
      [ 0, ~1,  2,  3, ~4,  1,  3,  0,  1, ~2, ~3,  1, ~2, ~4, ~1,  0,  0, ~5, ~3, ~2,  3,  2, ~1, ~8],
      [ 0,  0,  1,  3, ~5,  3,  3,  0,  2, ~2, ~3,  0, ~2, ~5,  0,  0, ~1, ~6, ~4, ~2,  2,  3, ~1, ~8],
      [ 0, ~1,  0, ~1, ~3, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~2, ~1,  0,  0, ~4, ~2, ~1, ~1, ~1, ~1, ~8],
      [~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8, ~8,  1]
    ], ~8)

  (* ---- CIGAR Utilities ---- *)

  fun mergeCigar (ops : cigar_op list) : cigar_op list =
    let
      fun push (op1 : cigar_op, []) = [op1]
        | push (op1, prev :: rest) =
            case (prev, op1) of
              (Match a, Match b) => Match (a + b) :: rest
            | (Ins a, Ins b) => Ins (a + b) :: rest
            | (Del a, Del b) => Del (a + b) :: rest
            | (RefSkip a, RefSkip b) => RefSkip (a + b) :: rest
            | (SoftClip a, SoftClip b) => SoftClip (a + b) :: rest
            | (HardClip a, HardClip b) => HardClip (a + b) :: rest
            | (Pad a, Pad b) => Pad (a + b) :: rest
            | (SeqMatch a, SeqMatch b) => SeqMatch (a + b) :: rest
            | (SeqDiff a, SeqDiff b) => SeqDiff (a + b) :: rest
            | _ => op1 :: prev :: rest
      fun filterZero [] = []
        | filterZero (x :: xs) =
            let
              val len =
                case x of
                  Match k => k | Ins k => k | Del k => k
                | RefSkip k => k | SoftClip k => k | HardClip k => k
                | Pad k => k | SeqMatch k => k | SeqDiff k => k
            in
              if len <= 0 then filterZero xs else x :: filterZero xs
            end
    in
      List.rev (List.foldl push [] (filterZero ops))
    end

  fun summarizeCigar (query : BioSeq.seq, target : BioSeq.seq, qStart : int, tStart : int, cigar : cigar_op list)
      : {matches : int, mismatches : int, gaps : int} =
    let
      fun step ([], _, _, m, x, g) = {matches = m, mismatches = x, gaps = g}
        | step (op1 :: rest, qi, tj, m, x, g) =
            case op1 of
              SeqMatch k => step (rest, qi + k, tj + k, m + k, x, g)
            | SeqDiff k => step (rest, qi + k, tj + k, m, x + k, g)
            | Match k =>
                let
                  fun countM (off, mm, xx) =
                    if off >= k then (mm, xx)
                    else if BioSeq.sub (query, qi + off) = BioSeq.sub (target, tj + off) then
                      countM (off + 1, mm + 1, xx)
                    else
                      countM (off + 1, mm, xx + 1)
                  val (mm, xx) = countM (0, 0, 0)
                in
                  step (rest, qi + k, tj + k, m + mm, x + xx, g)
                end
            | Ins k => step (rest, qi + k, tj, m, x, g + k)
            | Del k => step (rest, qi, tj + k, m, x, g + k)
            | RefSkip k => step (rest, qi, tj + k, m, x, g + k)
            | SoftClip k => step (rest, qi + k, tj, m, x, g)
            | HardClip _ => step (rest, qi, tj, m, x, g)
            | Pad _ => step (rest, qi, tj, m, x, g)
    in
      step (cigar, qStart, tStart, 0, 0, 0)
    end

  (* ---- Myers Bit-Parallel Edit Distance ---- *)

  fun myersBuildPeq (qGet : int -> char, qLen : int) : Word64Array.array Array.array * Word64Array.array =
    let
      val nWords = (qLen + 63) div 64
      val zero64 = 0w0 : Word64.word
      val one64 = 0w1 : Word64.word
      val zeroArr = Word64Array.array (nWords, zero64)
      val peq = Array.array (128, zeroArr)
      val allocated = Array.array (128, false)
      fun fill i =
        if i >= qLen then ()
        else
          let
            val code = Char.ord (qGet i)
          in
            if code >= 0 andalso code < 128 then
              let
                val arr =
                  if Array.sub (allocated, code) then Array.sub (peq, code)
                  else
                    let val a = Word64Array.array (nWords, zero64) in
                      Array.update (peq, code, a);
                      Array.update (allocated, code, true);
                      a
                    end
                val w = i div 64
                val b = i mod 64
                val cur = Word64Array.sub (arr, w)
              in
                Word64Array.update (arr, w, Word64.orb (cur, Word64.<< (one64, Word.fromInt b)))
              end
            else ();
            fill (i + 1)
          end
    in
      fill 0;
      (peq, zeroArr)
    end

  fun myersStepCol (peq : Word64Array.array Array.array, zeroArr : Word64Array.array,
                    vp : Word64Array.array, vn : Word64Array.array,
                    nWords : int, lastWord : int, lastMask : Word64.word,
                    carryPhInit : Word64.word, tChar : char, scoreRef : int ref) : unit =
    let
      val zero64 = 0w0 : Word64.word
      val one64 = 0w1 : Word64.word
      val code = Char.ord tChar
      val eqArr = if code >= 0 andalso code < 128 then Array.sub (peq, code) else zeroArr
      fun loop (b : int, carryAdd : Word64.word, carryPh : Word64.word, carryMh : Word64.word) : unit =
        if b >= nWords then ()
        else
          let
            val eq = Word64Array.sub (eqArr, b)
            val vpv = Word64Array.sub (vp, b)
            val vnv = Word64Array.sub (vn, b)
            val xv = Word64.orb (eq, vnv)
            val t1 = Word64.andb (eq, vpv)
            val s1 = Word64.+ (t1, vpv)
            val c1 = if Word64.< (s1, vpv) then one64 else zero64
            val s2 = Word64.+ (s1, carryAdd)
            val c2 = if Word64.< (s2, carryAdd) then one64 else zero64
            val nextCarryAdd = Word64.orb (c1, c2)
            val xh = Word64.orb (Word64.xorb (s2, vpv), eq)
            val ph = Word64.orb (vnv, Word64.notb (Word64.orb (xh, vpv)))
            val mh = Word64.andb (vpv, xh)
            val () =
              if b = lastWord then
                if Word64.andb (ph, lastMask) <> zero64 then scoreRef := !scoreRef + 1
                else if Word64.andb (mh, lastMask) <> zero64 then scoreRef := !scoreRef - 1
                else ()
              else ()
            val nextCarryPh = Word64.>> (ph, 0w63)
            val nextCarryMh = Word64.>> (mh, 0w63)
            val phS = Word64.orb (Word64.<< (ph, 0w1), carryPh)
            val mhS = Word64.orb (Word64.<< (mh, 0w1), carryMh)
            val () = Word64Array.update (vp, b, Word64.orb (mhS, Word64.notb (Word64.orb (xv, phS))))
            val () = Word64Array.update (vn, b, Word64.andb (phS, xv))
          in
            loop (b + 1, nextCarryAdd, nextCarryPh, nextCarryMh)
          end
    in
      loop (0, zero64, carryPhInit, zero64)
    end

  fun myersGlobalRow (qGet : int -> char, qLen : int, tGet : int -> char, tLen : int) : int Array.array =
    let
      val scores = Array.array (tLen + 1, qLen)
    in
      if qLen = 0 then
        let
          fun fill0 j = if j > tLen then () else (Array.update (scores, j, j); fill0 (j + 1))
        in
          fill0 0; scores
        end
      else
        let
          val nWords = (qLen + 63) div 64
          val lastWord = nWords - 1
          val one64 = 0w1 : Word64.word
          val zero64 = 0w0 : Word64.word
          val allOnes = 0wxFFFFFFFFFFFFFFFF : Word64.word
          val lastMask = Word64.<< (one64, Word.fromInt ((qLen - 1) mod 64))
          val (peq, zeroArr) = myersBuildPeq (qGet, qLen)
          val vp = Word64Array.array (nWords, allOnes)
          val vn = Word64Array.array (nWords, zero64)
          val scoreRef = ref qLen
          fun loop j =
            if j >= tLen then ()
            else
              (myersStepCol (peq, zeroArr, vp, vn, nWords, lastWord, lastMask, one64, tGet j, scoreRef);
               Array.update (scores, j + 1, !scoreRef);
               loop (j + 1))
        in
          loop 0;
          scores
        end
    end

  fun myersReconstructCigar (query : BioSeq.seq, target : BioSeq.seq, qStart : int, qLen : int, tStart : int, tLen : int)
      : cigar_op list =
    let
      fun recAlign (qs : int, ql : int, ts : int, tl : int) : cigar_op list =
        if ql = 0 then
          if tl = 0 then [] else [Del tl]
        else if tl = 0 then
          [Ins ql]
        else if ql = 1 then
          let
            val qc = BioSeq.sub (query, qs)
            fun findMatch j =
              if j >= tl then NONE
              else if BioSeq.sub (target, ts + j) = qc then SOME j
              else findMatch (j + 1)
          in
            case findMatch 0 of
              SOME j =>
                (if j > 0 then [Del j] else []) @
                [SeqMatch 1] @
                (if tl - 1 - j > 0 then [Del (tl - 1 - j)] else [])
            | NONE =>
                [SeqDiff 1] @
                (if tl > 1 then [Del (tl - 1)] else [])
          end
        else if tl = 1 then
          let
            val tc = BioSeq.sub (target, ts)
            fun findMatch i =
              if i >= ql then NONE
              else if BioSeq.sub (query, qs + i) = tc then SOME i
              else findMatch (i + 1)
          in
            case findMatch 0 of
              SOME i =>
                (if i > 0 then [Ins i] else []) @
                [SeqMatch 1] @
                (if ql - 1 - i > 0 then [Ins (ql - 1 - i)] else [])
            | NONE =>
                [SeqDiff 1] @
                (if ql > 1 then [Ins (ql - 1)] else [])
          end
        else
          let
            val mid = ql div 2
            val fwd = myersGlobalRow (fn i => BioSeq.sub (query, qs + i), mid,
                                      fn j => BioSeq.sub (target, ts + j), tl)
            val rev = myersGlobalRow (fn i => BioSeq.sub (query, qs + ql - 1 - i), ql - mid,
                                      fn j => BioSeq.sub (target, ts + tl - 1 - j), tl)
            fun findBest (k : int, bestK : int, bestSum : int) : int =
              if k > tl then bestK
              else
                let val s = Array.sub (fwd, k) + Array.sub (rev, tl - k) in
                  if s < bestSum then findBest (k + 1, k, s)
                  else findBest (k + 1, bestK, bestSum)
                end
            val kSplit = findBest (0, 0, Array.sub (fwd, 0) + Array.sub (rev, tl))
            val leftOps = recAlign (qs, mid, ts, kSplit)
            val rightOps = recAlign (qs + mid, ql - mid, ts + kSplit, tl - kSplit)
          in
            leftOps @ rightOps
          end
    in
      mergeCigar (recAlign (qStart, qLen, tStart, tLen))
    end

  fun myersEditDistance {mode : myers_mode, maxDistance : int option, findCigar : bool}
                        (query : BioSeq.seq, target : BioSeq.seq) : myers_result option =
    (let
       val qLen = BioSeq.length query
       val tLen = BioSeq.length target
       val badLimit =
         case maxDistance of
           SOME d => d < 0
         | NONE => false
     in
       if badLimit then NONE
       else if qLen = 0 then
         let
           val dist = case mode of MyersGlobal => tLen | MyersInfix => 0 | MyersPrefix => 0
           val tStop = case mode of MyersGlobal => tLen | MyersInfix => 0 | MyersPrefix => 0
           val ok = case maxDistance of SOME d => dist <= d | NONE => true
         in
           if not ok then NONE
           else
             let
               val cig =
                 if not findCigar then NONE
                 else SOME (if tStop = 0 then [] else [Del tStop])
             in
               SOME {editDistance = dist, targetStart = 0, targetStop = tStop, cigar = cig}
             end
         end
       else if tLen = 0 then
         let
           val dist = qLen
           val ok = case maxDistance of SOME d => dist <= d | NONE => true
         in
           if not ok then NONE
           else
             let val cig = if findCigar then SOME [Ins qLen] else NONE in
               SOME {editDistance = dist, targetStart = 0, targetStop = 0, cigar = cig}
             end
         end
       else
         let
           val nWords = (qLen + 63) div 64
           val lastWord = nWords - 1
           val one64 = 0w1 : Word64.word
           val zero64 = 0w0 : Word64.word
           val allOnes = 0wxFFFFFFFFFFFFFFFF : Word64.word
           val lastMask = Word64.<< (one64, Word.fromInt ((qLen - 1) mod 64))
           val (peq, zeroArr) = myersBuildPeq (fn i => BioSeq.sub (query, i), qLen)
           val vp = Word64Array.array (nWords, allOnes)
           val vn = Word64Array.array (nWords, zero64)
           val scoreRef = ref qLen
           val bestScore = ref qLen
           val bestStop = ref 0
           val carryInit = if mode = MyersInfix then zero64 else one64

           fun scan j =
             if j >= tLen then true
             else
               let
                 val () = myersStepCol (peq, zeroArr, vp, vn, nWords, lastWord, lastMask,
                                        carryInit, BioSeq.sub (target, j), scoreRef)
                 val sc = !scoreRef
                 val () =
                   case mode of
                     MyersGlobal => ()
                   | _ => if sc < !bestScore then (bestScore := sc; bestStop := j + 1) else ()
                 val abortEarly =
                   case (mode, maxDistance) of
                     (MyersGlobal, SOME maxD) => sc - (tLen - 1 - j) > maxD
                   | _ => false
               in
                 if abortEarly then false
                 else scan (j + 1)
               end
           val completed = scan 0
         in
           if not completed then NONE
           else
             let
               val (dist, tStop) =
                 case mode of
                   MyersGlobal => (!scoreRef, tLen)
                 | _ => (!bestScore, !bestStop)
               val withinLimit =
                 case maxDistance of
                   SOME maxD => dist <= maxD
                 | NONE => true
             in
               if not withinLimit then NONE
               else
                 let
                   val tStart =
                     case mode of
                       MyersGlobal => 0
                     | MyersPrefix => 0
                     | MyersInfix =>
                         let
                           val (rPeq, rZero) = myersBuildPeq (fn i => BioSeq.sub (query, qLen - 1 - i), qLen)
                           val rVp = Word64Array.array (nWords, allOnes)
                           val rVn = Word64Array.array (nWords, zero64)
                           val rScore = ref qLen
                           fun revScan (j : int) : int =
                             if j < 0 then 0
                             else
                               let
                                 val () = myersStepCol (rPeq, rZero, rVp, rVn, nWords, lastWord, lastMask,
                                                        one64, BioSeq.sub (target, j), rScore)
                               in
                                 if !rScore <= dist then j
                                 else revScan (j - 1)
                               end
                         in
                           revScan (tStop - 1)
                         end
                   val cig =
                     if not findCigar then NONE
                     else if dist = 0 andalso mode <> MyersGlobal then SOME [SeqMatch qLen]
                     else SOME (myersReconstructCigar (query, target, 0, qLen, tStart, tStop - tStart))
                 in
                   SOME {
                     editDistance = dist,
                     targetStart = tStart,
                     targetStop = tStop,
                     cigar = cig
                   }
                 end
             end
         end
     end)
    handle exn => wrapExn exn

  (* ---- Dense DP Cell Budget & Gap Validation ---- *)

  fun checkCellBudget (limits : BioLimits.limits, cellsInf : IntInf.int) : unit =
    let
      val () =
        case #maxAlignmentCells limits of
          SOME cap =>
            if IntInf.> (cellsInf, cap) then
              failBio (BioError.LimitExceeded, "ALIGNMENT_CELLS_EXCEEDED",
                       "alignment DP cells " ^ IntInf.toString cellsInf ^
                       " exceeds maxAlignmentCells " ^ IntInf.toString cap)
            else ()
        | NONE => ()
      val maxArr = IntInf.fromInt Word8Array.maxLen
    in
      if IntInf.> (cellsInf, maxArr) then
        failBio (BioError.LimitExceeded, "ALIGNMENT_ARRAY_LIMIT",
                 "alignment DP table size exceeds Word8Array.maxLen")
      else ()
    end

  fun validateGapModel (gaps : gap_model) : unit =
    case gaps of
      LinearGap ext =>
        if ext <= 0 then
          failBio (BioError.InvalidArgument, "INVALID_GAP_PENALTY", "LinearGap extend penalty must be > 0")
        else ()
    | AffineGap {openCost, extendCost} =>
        if openCost < 0 orelse extendCost <= 0 then
          failBio (BioError.InvalidArgument, "INVALID_GAP_PENALTY", "AffineGap requires openCost >= 0 and extendCost > 0")
        else ()
    | DualAffineGap {open1, extend1, open2, extend2} =>
        if open1 < 0 orelse open2 < 0 orelse extend1 <= 0 orelse extend2 <= 0 then
          failBio (BioError.InvalidArgument, "INVALID_GAP_PENALTY", "DualAffineGap requires open >= 0 and extend > 0")
        else ()

  fun buildResult (query : BioSeq.seq, target : BioSeq.seq,
                   score : int, qStart : int, qStop : int, tStart : int, tStop : int,
                   cigar : cigar_op list) : alignment =
    let
      val merged = mergeCigar cigar
      val {matches, mismatches, gaps} = summarizeCigar (query, target, qStart, tStart, merged)
    in
      {
        score = score,
        queryStart = qStart,
        queryStop = qStop,
        targetStart = tStart,
        targetStop = tStop,
        cigar = merged,
        matches = matches,
        mismatches = mismatches,
        gaps = gaps
      }
    end

  fun opForPair (query : BioSeq.seq, target : BioSeq.seq, qi : int, tj : int) : cigar_op =
    if BioSeq.sub (query, qi) = BioSeq.sub (target, tj) then SeqMatch 1
    else SeqDiff 1

  (* ---- ExactDp: LinearGap ---- *)

  fun exactDpLinear (mode : align_mode, mat : subst_matrix, ext : int,
                     limits : BioLimits.limits, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt m, IntInf.fromInt n))
      val stride = n + 1
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt (m + 1), IntInf.fromInt stride))
      val dirs = Word8Array.array ((m + 1) * stride, 0w0)
      val prevH = Array.array (stride, 0)
      val currH = Array.array (stride, 0)

      val bestScore = ref (if mode = Local then 0 else negInf)
      val bestI = ref 0
      val bestJ = ref 0

      (* dir codes: 0 = stop, 1 = diag, 2 = up (Ins), 3 = left (Del) *)
      val () =
        let
          fun initJ j =
            if j > n then ()
            else
              let
                val (v, d) =
                  case mode of
                    Global => (~(j * ext), if j = 0 then 0w0 else 0w3)
                  | _ => (0, 0w0)
              in
                Array.update (prevH, j, v);
                Word8Array.update (dirs, j, d);
                initJ (j + 1)
              end
        in
          initJ 0
        end

      val () =
        if mode = SemiGlobal andalso m = 0 then (bestScore := 0; bestI := 0; bestJ := 0)
        else if mode = Overlap andalso (m = 0 orelse n = 0) then (bestScore := 0; bestI := 0; bestJ := 0)
        else ()

      fun runRows (i : int, prev : int Array.array, curr : int Array.array) =
        if i > m then
          let
            val (endSc, endI, endJ) =
              case mode of
                Global => (Array.sub (prev, n), m, n)
              | Local => (!bestScore, !bestI, !bestJ)
              | SemiGlobal =>
                  let
                    fun findMaxJ (j, bSc, bJ) =
                      if j > n then (bSc, m, bJ)
                      else
                        let val v = Array.sub (prev, j) in
                          if v > bSc then findMaxJ (j + 1, v, j) else findMaxJ (j + 1, bSc, bJ)
                        end
                  in
                    findMaxJ (0, negInf, 0)
                  end
              | Overlap =>
                  let
                    fun findMaxJ (j, bSc, bI, bJ) =
                      if j > n then (bSc, bI, bJ)
                      else
                        let val v = Array.sub (prev, j) in
                          if v > bSc then findMaxJ (j + 1, v, m, j) else findMaxJ (j + 1, bSc, bI, bJ)
                        end
                  in
                    findMaxJ (0, !bestScore, !bestI, !bestJ)
                  end
            fun trace (ri : int, rj : int, acc : cigar_op list) : int * int * cigar_op list =
              let val d = Word8Array.sub (dirs, ri * stride + rj) in
                if d = 0w0 then (ri, rj, acc)
                else if d = 0w1 then
                  trace (ri - 1, rj - 1, opForPair (query, target, ri - 1, rj - 1) :: acc)
                else if d = 0w2 then
                  trace (ri - 1, rj, Ins 1 :: acc)
                else
                  trace (ri, rj - 1, Del 1 :: acc)
              end
            val (qStart, tStart, ops) = trace (endI, endJ, [])
          in
            buildResult (query, target, endSc, qStart, endI, tStart, endJ, ops)
          end
        else
          let
            val qi = BioSeq.sub (query, i - 1)
            val rowOff = i * stride
            val (v0, d0) =
              case mode of
                Global => (~(i * ext), 0w2)
              | SemiGlobal => (~(i * ext), 0w2)
              | _ => (0, 0w0)
            val () = Array.update (curr, 0, v0)
            val () = Word8Array.update (dirs, rowOff, d0)
            val () =
              if mode = Overlap andalso n = 0 andalso v0 > !bestScore then
                (bestScore := v0; bestI := i; bestJ := 0)
              else ()
            fun runCols j =
              if j > n then ()
              else
                let
                  val tj = BioSeq.sub (target, j - 1)
                  val diag = Array.sub (prev, j - 1) + substScore (mat, qi, tj)
                  val up = Array.sub (prev, j) - ext
                  val left = Array.sub (curr, j - 1) - ext
                  val (best, dir) =
                    if diag >= up andalso diag >= left then (diag, 0w1)
                    else if up >= left then (up, 0w2)
                    else (left, 0w3)
                  val (finalV, finalD) =
                    if mode = Local andalso best <= 0 then (0, 0w0)
                    else (best, dir)
                in
                  Array.update (curr, j, finalV);
                  Word8Array.update (dirs, rowOff + j, finalD);
                  (case mode of
                     Local =>
                       if finalV > !bestScore then (bestScore := finalV; bestI := i; bestJ := j) else ()
                   | Overlap =>
                       if j = n andalso finalV > !bestScore then (bestScore := finalV; bestI := i; bestJ := j) else ()
                   | _ => ());
                  runCols (j + 1)
                end
          in
            runCols 1;
            runRows (i + 1, curr, prev)
          end
    in
      runRows (1, prevH, currH)
    end

  (* ---- ExactDp: AffineGap (Gotoh 3-matrix) ---- *)

  fun exactDpAffine (mode : align_mode, mat : subst_matrix, openCost : int, extendCost : int,
                     limits : BioLimits.limits, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt m, IntInf.fromInt n))
      val stride = n + 1
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt (m + 1), IntInf.fromInt stride))
      val dirs = Word8Array.array ((m + 1) * stride, 0w0)
      (* H choice in bits 0..1: 0=M, 1=E(Del), 2=F(Ins), 3=stop
         bit 2 (0w4): E extended E[i,j-1]
         bit 3 (0w8): F extended F[i-1,j] *)
      val prevH = Array.array (stride, 0)
      val currH = Array.array (stride, 0)
      val prevE = Array.array (stride, negInf)
      val currE = Array.array (stride, negInf)
      val prevF = Array.array (stride, negInf)
      val currF = Array.array (stride, negInf)

      val bestScore = ref (if mode = Local then 0 else negInf)
      val bestI = ref 0
      val bestJ = ref 0
      val oe = openCost + extendCost

      val () =
        let
          fun initJ j =
            if j > n then ()
            else
              let
                val (h0, e0, d0) =
                  if j = 0 then (0, negInf, 0w3)
                  else
                    case mode of
                      Global =>
                        let val g = ~(openCost + j * extendCost)
                            val extBit = if j > 1 then 0w4 else 0w0
                        in (g, g, Word8.orb (0w1, extBit)) end
                    | _ => (0, negInf, 0w3)
              in
                Array.update (prevH, j, h0);
                Array.update (prevE, j, e0);
                Array.update (prevF, j, negInf);
                Word8Array.update (dirs, j, d0);
                initJ (j + 1)
              end
        in
          initJ 0
        end

      fun runRows (i : int, pH : int Array.array, cH : int Array.array,
                   pE : int Array.array, cE : int Array.array,
                   pF : int Array.array, cF : int Array.array) =
        if i > m then
          let
            val (endSc, endI, endJ) =
              case mode of
                Global => (Array.sub (pH, n), m, n)
              | Local => (!bestScore, !bestI, !bestJ)
              | SemiGlobal =>
                  let
                    fun findMaxJ (j, bSc, bJ) =
                      if j > n then (bSc, m, bJ)
                      else
                        let val v = Array.sub (pH, j) in
                          if v > bSc then findMaxJ (j + 1, v, j) else findMaxJ (j + 1, bSc, bJ)
                        end
                  in
                    findMaxJ (0, negInf, 0)
                  end
              | Overlap =>
                  let
                    fun findMaxJ (j, bSc, bI, bJ) =
                      if j > n then (bSc, bI, bJ)
                      else
                        let val v = Array.sub (pH, j) in
                          if v > bSc then findMaxJ (j + 1, v, m, j) else findMaxJ (j + 1, bSc, bI, bJ)
                        end
                  in
                    findMaxJ (0, !bestScore, !bestI, !bestJ)
                  end
            (* state: 0 = H, 1 = E (Del), 2 = F (Ins) *)
            fun trace (ri : int, rj : int, st : int, acc : cigar_op list) : int * int * cigar_op list =
              let
                val b = Word8Array.sub (dirs, ri * stride + rj)
                val hChoice = Word8.andb (b, 0w3)
              in
                if st = 0 then
                  if hChoice = 0w3 orelse (ri = 0 andalso rj = 0) then (ri, rj, acc)
                  else if hChoice = 0w0 then
                    trace (ri - 1, rj - 1, 0, opForPair (query, target, ri - 1, rj - 1) :: acc)
                  else if hChoice = 0w1 then
                    trace (ri, rj, 1, acc)
                  else
                    trace (ri, rj, 2, acc)
                else if st = 1 then
                  if rj = 0 then (ri, rj, acc)
                  else
                    let val nextSt = if Word8.andb (b, 0w4) <> 0w0 then 1 else 0 in
                      trace (ri, rj - 1, nextSt, Del 1 :: acc)
                    end
                else
                  if ri = 0 then (ri, rj, acc)
                  else
                    let val nextSt = if Word8.andb (b, 0w8) <> 0w0 then 2 else 0 in
                      trace (ri - 1, rj, nextSt, Ins 1 :: acc)
                    end
              end
            val (qStart, tStart, ops) = trace (endI, endJ, 0, [])
          in
            buildResult (query, target, endSc, qStart, endI, tStart, endJ, ops)
          end
        else
          let
            val qi = BioSeq.sub (query, i - 1)
            val rowOff = i * stride
            val (h0, f0, d0) =
              case mode of
                Global =>
                  let val g = ~(openCost + i * extendCost)
                      val extBit = if i > 1 then 0w8 else 0w0
                  in (g, g, Word8.orb (0w2, extBit)) end
              | SemiGlobal =>
                  let val g = ~(openCost + i * extendCost)
                      val extBit = if i > 1 then 0w8 else 0w0
                  in (g, g, Word8.orb (0w2, extBit)) end
              | _ => (0, negInf, 0w3)
            val () = Array.update (cH, 0, h0)
            val () = Array.update (cE, 0, negInf)
            val () = Array.update (cF, 0, f0)
            val () = Word8Array.update (dirs, rowOff, d0)
            val () =
              if mode = Overlap andalso n = 0 andalso h0 > !bestScore then
                (bestScore := h0; bestI := i; bestJ := 0)
              else ()
            fun runCols j =
              if j > n then ()
              else
                let
                  val tj = BioSeq.sub (target, j - 1)
                  val eOpen = subInf (Array.sub (cH, j - 1), oe)
                  val eExt = subInf (Array.sub (cE, j - 1), extendCost)
                  val (eVal, eBit) = if eExt >= eOpen then (eExt, 0w4) else (eOpen, 0w0)

                  val fOpen = subInf (Array.sub (pH, j), oe)
                  val fExt = subInf (Array.sub (pF, j), extendCost)
                  val (fVal, fBit) = if fExt >= fOpen then (fExt, 0w8) else (fOpen, 0w0)

                  val mVal = addInf (Array.sub (pH, j - 1), substScore (mat, qi, tj))
                  val (hBest, hChoice) =
                    if mVal >= eVal andalso mVal >= fVal then (mVal, 0w0)
                    else if eVal >= fVal then (eVal, 0w1)
                    else (fVal, 0w2)
                  val (finalH, finalChoice) =
                    if mode = Local andalso hBest <= 0 then (0, 0w3)
                    else (hBest, hChoice)
                  val flags = Word8.orb (finalChoice, Word8.orb (eBit, fBit))
                in
                  Array.update (cH, j, finalH);
                  Array.update (cE, j, eVal);
                  Array.update (cF, j, fVal);
                  Word8Array.update (dirs, rowOff + j, flags);
                  (case mode of
                     Local =>
                       if finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                   | Overlap =>
                       if j = n andalso finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                   | _ => ());
                  runCols (j + 1)
                end
          in
            runCols 1;
            runRows (i + 1, cH, pH, cE, pE, cF, pF)
          end
    in
      runRows (1, prevH, currH, prevE, currE, prevF, currF)
    end

  (* ---- ExactDp: DualAffineGap (KSW2 5-matrix 2-piece concave gap) ---- *)

  fun exactDpDualAffine (mode : align_mode, mat : subst_matrix,
                         open1 : int, extend1 : int, open2 : int, extend2 : int,
                         limits : BioLimits.limits, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt m, IntInf.fromInt n))
      val stride = n + 1
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt (m + 1), IntInf.fromInt stride))
      val dirs = Word8Array.array ((m + 1) * stride, 0w0)
      (* bits 0..2: H choice (0=M, 1=E1, 2=F1, 3=E2, 4=F2, 5=stop)
         bit 3 (0w8):  E1 extended E1[i,j-1]
         bit 4 (0w16): F1 extended F1[i-1,j]
         bit 5 (0w32): E2 extended E2[i,j-1]
         bit 6 (0w64): F2 extended F2[i-1,j] *)
      val prevH  = Array.array (stride, 0)
      val currH  = Array.array (stride, 0)
      val prevE1 = Array.array (stride, negInf)
      val currE1 = Array.array (stride, negInf)
      val prevF1 = Array.array (stride, negInf)
      val currF1 = Array.array (stride, negInf)
      val prevE2 = Array.array (stride, negInf)
      val currE2 = Array.array (stride, negInf)
      val prevF2 = Array.array (stride, negInf)
      val currF2 = Array.array (stride, negInf)

      val bestScore = ref (if mode = Local then 0 else negInf)
      val bestI = ref 0
      val bestJ = ref 0
      val oe1 = open1 + extend1
      val oe2 = open2 + extend2

      val () =
        let
          fun initJ j =
            if j > n then ()
            else
              let
                val (h0, e1v, e2v, d0) =
                  if j = 0 then (0, negInf, negInf, 0w5)
                  else
                    case mode of
                      Global =>
                        let
                          val c1 = ~(open1 + j * extend1)
                          val c2 = ~(open2 + j * extend2)
                          val extBits = if j > 1 then Word8.orb (0w8, 0w32) else 0w0
                        in
                          if c1 >= c2 then (c1, c1, c2, Word8.orb (0w1, extBits))
                          else (c2, c1, c2, Word8.orb (0w3, extBits))
                        end
                    | _ => (0, negInf, negInf, 0w5)
              in
                Array.update (prevH, j, h0);
                Array.update (prevE1, j, e1v);
                Array.update (prevE2, j, e2v);
                Array.update (prevF1, j, negInf);
                Array.update (prevF2, j, negInf);
                Word8Array.update (dirs, j, d0);
                initJ (j + 1)
              end
        in
          initJ 0
        end

      fun runRows (i : int, pH : int Array.array, cH : int Array.array,
                   pE1 : int Array.array, cE1 : int Array.array,
                   pF1 : int Array.array, cF1 : int Array.array,
                   pE2 : int Array.array, cE2 : int Array.array,
                   pF2 : int Array.array, cF2 : int Array.array) =
        if i > m then
          let
            val (endSc, endI, endJ) =
              case mode of
                Global => (Array.sub (pH, n), m, n)
              | Local => (!bestScore, !bestI, !bestJ)
              | SemiGlobal =>
                  let
                    fun findMaxJ (j, bSc, bJ) =
                      if j > n then (bSc, m, bJ)
                      else
                        let val v = Array.sub (pH, j) in
                          if v > bSc then findMaxJ (j + 1, v, j) else findMaxJ (j + 1, bSc, bJ)
                        end
                  in
                    findMaxJ (0, negInf, 0)
                  end
              | Overlap =>
                  let
                    fun findMaxJ (j, bSc, bI, bJ) =
                      if j > n then (bSc, bI, bJ)
                      else
                        let val v = Array.sub (pH, j) in
                          if v > bSc then findMaxJ (j + 1, v, m, j) else findMaxJ (j + 1, bSc, bI, bJ)
                        end
                  in
                    findMaxJ (0, !bestScore, !bestI, !bestJ)
                  end
            (* st: 0=H, 1=E1, 2=F1, 3=E2, 4=F2 *)
            fun trace (ri : int, rj : int, st : int, acc : cigar_op list) : int * int * cigar_op list =
              let
                val b = Word8Array.sub (dirs, ri * stride + rj)
                val hc = Word8.andb (b, 0w7)
              in
                if st = 0 then
                  if hc = 0w5 orelse (ri = 0 andalso rj = 0) then (ri, rj, acc)
                  else if hc = 0w0 then
                    trace (ri - 1, rj - 1, 0, opForPair (query, target, ri - 1, rj - 1) :: acc)
                  else if hc = 0w1 then trace (ri, rj, 1, acc)
                  else if hc = 0w2 then trace (ri, rj, 2, acc)
                  else if hc = 0w3 then trace (ri, rj, 3, acc)
                  else trace (ri, rj, 4, acc)
                else if st = 1 then
                  if rj = 0 then (ri, rj, acc)
                  else
                    let val nextSt = if Word8.andb (b, 0w8) <> 0w0 then 1 else 0 in
                      trace (ri, rj - 1, nextSt, Del 1 :: acc)
                    end
                else if st = 2 then
                  if ri = 0 then (ri, rj, acc)
                  else
                    let val nextSt = if Word8.andb (b, 0w16) <> 0w0 then 2 else 0 in
                      trace (ri - 1, rj, nextSt, Ins 1 :: acc)
                    end
                else if st = 3 then
                  if rj = 0 then (ri, rj, acc)
                  else
                    let val nextSt = if Word8.andb (b, 0w32) <> 0w0 then 3 else 0 in
                      trace (ri, rj - 1, nextSt, Del 1 :: acc)
                    end
                else
                  if ri = 0 then (ri, rj, acc)
                  else
                    let val nextSt = if Word8.andb (b, 0w64) <> 0w0 then 4 else 0 in
                      trace (ri - 1, rj, nextSt, Ins 1 :: acc)
                    end
              end
            val (qStart, tStart, ops) = trace (endI, endJ, 0, [])
          in
            buildResult (query, target, endSc, qStart, endI, tStart, endJ, ops)
          end
        else
          let
            val qi = BioSeq.sub (query, i - 1)
            val rowOff = i * stride
            val (h0, f1v, f2v, d0) =
              case mode of
                Global =>
                  let
                    val c1 = ~(open1 + i * extend1)
                    val c2 = ~(open2 + i * extend2)
                    val extBits = if i > 1 then Word8.orb (0w16, 0w64) else 0w0
                  in
                    if c1 >= c2 then (c1, c1, c2, Word8.orb (0w2, extBits))
                    else (c2, c1, c2, Word8.orb (0w4, extBits))
                  end
              | SemiGlobal =>
                  let
                    val c1 = ~(open1 + i * extend1)
                    val c2 = ~(open2 + i * extend2)
                    val extBits = if i > 1 then Word8.orb (0w16, 0w64) else 0w0
                  in
                    if c1 >= c2 then (c1, c1, c2, Word8.orb (0w2, extBits))
                    else (c2, c1, c2, Word8.orb (0w4, extBits))
                  end
              | _ => (0, negInf, negInf, 0w5)
            val () = Array.update (cH, 0, h0)
            val () = Array.update (cE1, 0, negInf)
            val () = Array.update (cE2, 0, negInf)
            val () = Array.update (cF1, 0, f1v)
            val () = Array.update (cF2, 0, f2v)
            val () = Word8Array.update (dirs, rowOff, d0)
            val () =
              if mode = Overlap andalso n = 0 andalso h0 > !bestScore then
                (bestScore := h0; bestI := i; bestJ := 0)
              else ()
            fun runCols j =
              if j > n then ()
              else
                let
                  val tj = BioSeq.sub (target, j - 1)
                  val e1o = subInf (Array.sub (cH, j - 1), oe1)
                  val e1e = subInf (Array.sub (cE1, j - 1), extend1)
                  val (e1Val, e1Bit) = if e1e >= e1o then (e1e, 0w8) else (e1o, 0w0)

                  val e2o = subInf (Array.sub (cH, j - 1), oe2)
                  val e2e = subInf (Array.sub (cE2, j - 1), extend2)
                  val (e2Val, e2Bit) = if e2e >= e2o then (e2e, 0w32) else (e2o, 0w0)

                  val f1o = subInf (Array.sub (pH, j), oe1)
                  val f1e = subInf (Array.sub (pF1, j), extend1)
                  val (f1Val, f1Bit) = if f1e >= f1o then (f1e, 0w16) else (f1o, 0w0)

                  val f2o = subInf (Array.sub (pH, j), oe2)
                  val f2e = subInf (Array.sub (pF2, j), extend2)
                  val (f2Val, f2Bit) = if f2e >= f2o then (f2e, 0w64) else (f2o, 0w0)

                  val mVal = addInf (Array.sub (pH, j - 1), substScore (mat, qi, tj))
                  val (b1, c1) = if mVal >= e1Val then (mVal, 0w0) else (e1Val, 0w1)
                  val (b2, c2) = if f1Val > b1 then (f1Val, 0w2) else (b1, c1)
                  val (b3, c3) = if e2Val > b2 then (e2Val, 0w3) else (b2, c2)
                  val (hBest, hChoice) = if f2Val > b3 then (f2Val, 0w4) else (b3, c3)
                  val (finalH, finalChoice) =
                    if mode = Local andalso hBest <= 0 then (0, 0w5)
                    else (hBest, hChoice)
                  val flags = Word8.orb (finalChoice,
                                Word8.orb (Word8.orb (e1Bit, f1Bit),
                                           Word8.orb (e2Bit, f2Bit)))
                in
                  Array.update (cH, j, finalH);
                  Array.update (cE1, j, e1Val);
                  Array.update (cF1, j, f1Val);
                  Array.update (cE2, j, e2Val);
                  Array.update (cF2, j, f2Val);
                  Word8Array.update (dirs, rowOff + j, flags);
                  (case mode of
                     Local =>
                       if finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                   | Overlap =>
                       if j = n andalso finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                   | _ => ());
                  runCols (j + 1)
                end
          in
            runCols 1;
            runRows (i + 1, cH, pH, cE1, pE1, cF1, pF1, cE2, pE2, cF2, pF2)
          end
    in
      runRows (1, prevH, currH, prevE1, currE1, prevF1, currF1, prevE2, currE2, prevF2, currF2)
    end

  (* ---- Hirschberg Linear-Space Global Traceback (LinearGap & AffineGap) ---- *)

  datatype boundary_state = BFree | BOpenGap

  fun hirschbergLinear (mat : subst_matrix, ext : int, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target

      fun dpRowLinear (qs : int, ql : int, ts : int, tl : int, rev : bool) : int Array.array =
        let
          val prev = Array.tabulate (tl + 1, fn j => ~(j * ext))
          val curr = Array.array (tl + 1, 0)
          fun rowLoop (i : int, p : int Array.array, c : int Array.array) =
            if i > ql then p
            else
              let
                val qi = BioSeq.sub (query, if rev then qs + ql - i else qs + i - 1)
                val () = Array.update (c, 0, ~(i * ext))
                fun colLoop j =
                  if j > tl then ()
                  else
                    let
                      val tj = BioSeq.sub (target, if rev then ts + tl - j else ts + j - 1)
                      val d = Array.sub (p, j - 1) + substScore (mat, qi, tj)
                      val u = Array.sub (p, j) - ext
                      val l = Array.sub (c, j - 1) - ext
                      val best = Int.max (d, Int.max (u, l))
                    in
                      Array.update (c, j, best);
                      colLoop (j + 1)
                    end
              in
                colLoop 1;
                rowLoop (i + 1, c, p)
              end
        in
          rowLoop (1, prev, curr)
        end

      fun dpColLinear (qs : int, ql : int, ts : int, tl : int, rev : bool) : int Array.array =
        let
          val prev = Array.tabulate (ql + 1, fn i => ~(i * ext))
          val curr = Array.array (ql + 1, 0)
          fun colLoop (j : int, p : int Array.array, c : int Array.array) =
            if j > tl then p
            else
              let
                val tj = BioSeq.sub (target, if rev then ts + tl - j else ts + j - 1)
                val () = Array.update (c, 0, ~(j * ext))
                fun rowLoop i =
                  if i > ql then ()
                  else
                    let
                      val qi = BioSeq.sub (query, if rev then qs + ql - i else qs + i - 1)
                      val d = Array.sub (p, i - 1) + substScore (mat, qi, tj)
                      val l = Array.sub (p, i) - ext
                      val u = Array.sub (c, i - 1) - ext
                      val best = Int.max (d, Int.max (l, u))
                    in
                      Array.update (c, i, best);
                      rowLoop (i + 1)
                    end
              in
                rowLoop 1;
                colLoop (j + 1, c, p)
              end
        in
          colLoop (1, prev, curr)
        end

      fun recSolve (qs : int, ql : int, ts : int, tl : int) : cigar_op list =
        if ql = 0 then
          if tl = 0 then [] else [Del tl]
        else if tl = 0 then
          [Ins ql]
        else if ql = 1 then
          let
            val qc = BioSeq.sub (query, qs)
            fun bestPos (j : int, bJ : int, bDiff : int) =
              if j >= tl then (bJ, bDiff)
              else
                let val d = substScore (mat, qc, BioSeq.sub (target, ts + j)) + 2 * ext in
                  if d > bDiff then bestPos (j + 1, j, d) else bestPos (j + 1, bJ, bDiff)
                end
            val (bj, bd) = bestPos (0, 0, ~1)
          in
            if bd > 0 then
              (if bj > 0 then [Del bj] else []) @
              [opForPair (query, target, qs, ts + bj)] @
              (if tl - 1 - bj > 0 then [Del (tl - 1 - bj)] else [])
            else
              [Ins 1, Del tl]
          end
        else if tl = 1 then
          let
            val tc = BioSeq.sub (target, ts)
            fun bestPos (i : int, bI : int, bDiff : int) =
              if i >= ql then (bI, bDiff)
              else
                let val d = substScore (mat, BioSeq.sub (query, qs + i), tc) + 2 * ext in
                  if d > bDiff then bestPos (i + 1, i, d) else bestPos (i + 1, bI, bDiff)
                end
            val (bi, bd) = bestPos (0, 0, ~1)
          in
            if bd > 0 then
              (if bi > 0 then [Ins bi] else []) @
              [opForPair (query, target, qs + bi, ts)] @
              (if ql - 1 - bi > 0 then [Ins (ql - 1 - bi)] else [])
            else
              [Del 1, Ins ql]
          end
        else if ql >= tl then
          let
            val qMid = ql div 2
            val fwd = dpRowLinear (qs, qMid, ts, tl, false)
            val rev = dpRowLinear (qs + qMid, ql - qMid, ts, tl, true)
            fun pickK (k : int, bK : int, bSum : int) =
              if k > tl then bK
              else
                let val s = Array.sub (fwd, k) + Array.sub (rev, tl - k) in
                  if s > bSum then pickK (k + 1, k, s) else pickK (k + 1, bK, bSum)
                end
            val kBest = pickK (1, 0, Array.sub (fwd, 0) + Array.sub (rev, tl))
          in
            recSolve (qs, qMid, ts, kBest) @
            recSolve (qs + qMid, ql - qMid, ts + kBest, tl - kBest)
          end
        else
          let
            val tMid = tl div 2
            val fwd = dpColLinear (qs, ql, ts, tMid, false)
            val rev = dpColLinear (qs, ql, ts + tMid, tl - tMid, true)
            fun pickK (k : int, bK : int, bSum : int) =
              if k > ql then bK
              else
                let val s = Array.sub (fwd, k) + Array.sub (rev, ql - k) in
                  if s > bSum then pickK (k + 1, k, s) else pickK (k + 1, bK, bSum)
                end
            val kBest = pickK (1, 0, Array.sub (fwd, 0) + Array.sub (rev, ql))
          in
            recSolve (qs, kBest, ts, tMid) @
            recSolve (qs + kBest, ql - kBest, ts + tMid, tl - tMid)
          end

      (* Compute exact score in O(min(m, n)) space too *)
      val score =
        if m >= n then Array.sub (dpRowLinear (0, m, 0, n, false), n)
        else Array.sub (dpColLinear (0, m, 0, n, false), m)
      val ops = recSolve (0, m, 0, n)
    in
      buildResult (query, target, score, 0, m, 0, n, ops)
    end

  fun hirschbergAffine (mat : subst_matrix, openCost : int, extendCost : int,
                        query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target
      val oe = openCost + extendCost

      (* Forward/reverse Gotoh row DP across (qs..qs+ql, ts..ts+tl).
         insOpen = BOpenGap forces entry at (0,0) in F(Ins);
         delOpen = BOpenGap forces entry at (0,0) in E(Del). *)
      fun dpRowAffine (qs : int, ql : int, ts : int, tl : int, rev : bool,
                       insOpen : boundary_state, delOpen : boundary_state)
          : int Array.array * int Array.array =
        let
          val pH = Array.array (tl + 1, negInf)
          val pE = Array.array (tl + 1, negInf)
          val pF = Array.array (tl + 1, negInf)
          val cH = Array.array (tl + 1, negInf)
          val cE = Array.array (tl + 1, negInf)
          val cF = Array.array (tl + 1, negInf)
          val () =
            case (insOpen, delOpen) of
              (BOpenGap, _) =>
                (* Entering in F(Ins): F[0,0] = 0 so row 1 col 0 pays only extendCost; H[0,0] = negInf *)
                Array.update (pF, 0, 0)
            | (BFree, BOpenGap) =>
                (* Entering in E(Del): E[0,0] = 0 so row 0 cols 1..tl pay only j * extendCost; H[0,0] = negInf *)
                let
                  fun initJ j =
                    if j > tl then ()
                    else
                      let val g = ~(j * extendCost) in
                        Array.update (pH, j, g);
                        Array.update (pE, j, g);
                        initJ (j + 1)
                      end
                in
                  Array.update (pE, 0, 0);
                  initJ 1
                end
            | (BFree, BFree) =>
                let
                  fun initJ j =
                    if j > tl then ()
                    else
                      let val g = if j = 0 then 0 else ~(openCost + j * extendCost) in
                        Array.update (pH, j, g);
                        Array.update (pE, j, if j = 0 then negInf else g);
                        initJ (j + 1)
                      end
                in
                  initJ 0
                end
          fun rowLoop (i : int, prevH : int Array.array, currH : int Array.array,
                       prevE : int Array.array, currE : int Array.array,
                       prevF : int Array.array, currF : int Array.array) =
            if i > ql then (prevH, prevF)
            else
              let
                val qi = BioSeq.sub (query, if rev then qs + ql - i else qs + i - 1)
                val f0 = Int.max (subInf (Array.sub (prevH, 0), oe),
                                  subInf (Array.sub (prevF, 0), extendCost))
                val () = Array.update (currH, 0, f0)
                val () = Array.update (currE, 0, negInf)
                val () = Array.update (currF, 0, f0)
                fun colLoop j =
                  if j > tl then ()
                  else
                    let
                      val tj = BioSeq.sub (target, if rev then ts + tl - j else ts + j - 1)
                      val ev = Int.max (subInf (Array.sub (currH, j - 1), oe),
                                        subInf (Array.sub (currE, j - 1), extendCost))
                      val fv = Int.max (subInf (Array.sub (prevH, j), oe),
                                        subInf (Array.sub (prevF, j), extendCost))
                      val mv = addInf (Array.sub (prevH, j - 1), substScore (mat, qi, tj))
                      val hv = Int.max (mv, Int.max (ev, fv))
                    in
                      Array.update (currH, j, hv);
                      Array.update (currE, j, ev);
                      Array.update (currF, j, fv);
                      colLoop (j + 1)
                    end
              in
                colLoop 1;
                rowLoop (i + 1, currH, prevH, currE, prevE, currF, prevF)
              end
        in
          rowLoop (1, pH, cH, pE, cE, pF, cF)
        end

      fun dpColAffine (qs : int, ql : int, ts : int, tl : int, rev : bool,
                       insOpen : boundary_state, delOpen : boundary_state)
          : int Array.array * int Array.array =
        let
          val pH = Array.array (ql + 1, negInf)
          val pD = Array.array (ql + 1, negInf)
          val pI = Array.array (ql + 1, negInf)
          val cH = Array.array (ql + 1, negInf)
          val cD = Array.array (ql + 1, negInf)
          val cI = Array.array (ql + 1, negInf)
          val () =
            case (insOpen, delOpen) of
              (_, BOpenGap) =>
                (* Entering in D(Del): D[0,0] = 0 so col 1 row 0 pays only extendCost; H[0,0] = negInf *)
                Array.update (pD, 0, 0)
            | (BOpenGap, BFree) =>
                (* Entering in I(Ins): I[0,0] = 0 so col 0 rows 1..ql pay only i * extendCost; H[0,0] = negInf *)
                let
                  fun initI i =
                    if i > ql then ()
                    else
                      let val g = ~(i * extendCost) in
                        Array.update (pH, i, g);
                        Array.update (pI, i, g);
                        initI (i + 1)
                      end
                in
                  Array.update (pI, 0, 0);
                  initI 1
                end
            | (BFree, BFree) =>
                let
                  fun initI i =
                    if i > ql then ()
                    else
                      let val g = if i = 0 then 0 else ~(openCost + i * extendCost) in
                        Array.update (pH, i, g);
                        Array.update (pI, i, if i = 0 then negInf else g);
                        initI (i + 1)
                      end
                in
                  initI 0
                end
          fun colLoop (j : int, prevH : int Array.array, currH : int Array.array,
                       prevD : int Array.array, currD : int Array.array,
                       prevI : int Array.array, currI : int Array.array) =
            if j > tl then (prevH, prevD)
            else
              let
                val tj = BioSeq.sub (target, if rev then ts + tl - j else ts + j - 1)
                val d0 = Int.max (subInf (Array.sub (prevH, 0), oe),
                                  subInf (Array.sub (prevD, 0), extendCost))
                val () = Array.update (currH, 0, d0)
                val () = Array.update (currI, 0, negInf)
                val () = Array.update (currD, 0, d0)
                fun rowLoop i =
                  if i > ql then ()
                  else
                    let
                      val qi = BioSeq.sub (query, if rev then qs + ql - i else qs + i - 1)
                      val iv = Int.max (subInf (Array.sub (currH, i - 1), oe),
                                        subInf (Array.sub (currI, i - 1), extendCost))
                      val dv = Int.max (subInf (Array.sub (prevH, i), oe),
                                        subInf (Array.sub (prevD, i), extendCost))
                      val mv = addInf (Array.sub (prevH, i - 1), substScore (mat, qi, tj))
                      val hv = Int.max (mv, Int.max (iv, dv))
                    in
                      Array.update (currH, i, hv);
                      Array.update (currI, i, iv);
                      Array.update (currD, i, dv);
                      rowLoop (i + 1)
                    end
              in
                rowLoop 1;
                colLoop (j + 1, currH, prevH, currD, prevD, currI, prevI)
              end
        in
          colLoop (1, pH, cH, pD, cD, pI, cI)
        end

      (* Small exact Gotoh DP respecting boundary open states when ql <= 2 orelse tl <= 2 *)
      fun smallGotoh (qs : int, ql : int, ts : int, tl : int,
                      topIsIns : boundary_state, botIsIns : boundary_state,
                      leftIsDel : boundary_state, rightIsDel : boundary_state) : cigar_op list =
        let
          val stride = tl + 1
          val hArr = Array.array ((ql + 1) * stride, negInf)
          val eArr = Array.array ((ql + 1) * stride, negInf)
          val fArr = Array.array ((ql + 1) * stride, negInf)
          val dArr = Word8Array.array ((ql + 1) * stride, 0w0)
          fun idx (i, j) = i * stride + j
          val () =
            if topIsIns = BOpenGap then
              Array.update (fArr, 0, 0)
            else if leftIsDel = BOpenGap then
              Array.update (eArr, 0, 0)
            else
              Array.update (hArr, 0, 0)
          val () =
            let
              fun initJ j =
                if j > tl then ()
                else
                  let
                    val eOpen = subInf (Array.sub (hArr, idx (0, j - 1)), oe)
                    val eExt = subInf (Array.sub (eArr, idx (0, j - 1)), extendCost)
                    val (ev, eb) = if eExt >= eOpen then (eExt, 0w4) else (eOpen, 0w0)
                  in
                    Array.update (eArr, idx (0, j), ev);
                    Array.update (hArr, idx (0, j), ev);
                    Word8Array.update (dArr, idx (0, j), Word8.orb (0w1, eb));
                    initJ (j + 1)
                  end
              fun initI i =
                if i > ql then ()
                else
                  let
                    val fOpen = subInf (Array.sub (hArr, idx (i - 1, 0)), oe)
                    val fExt = subInf (Array.sub (fArr, idx (i - 1, 0)), extendCost)
                    val (fv, fb) = if fExt >= fOpen then (fExt, 0w8) else (fOpen, 0w0)
                  in
                    Array.update (fArr, idx (i, 0), fv);
                    Array.update (hArr, idx (i, 0), fv);
                    Word8Array.update (dArr, idx (i, 0), Word8.orb (0w2, fb));
                    initI (i + 1)
                  end
            in
              initJ 1;
              initI 1
            end
          val () =
            let
              fun rLoop i =
                if i > ql then ()
                else
                  let
                    val qi = BioSeq.sub (query, qs + i - 1)
                    fun cLoop j =
                      if j > tl then ()
                      else
                        let
                          val tj = BioSeq.sub (target, ts + j - 1)
                          val eOpen = subInf (Array.sub (hArr, idx (i, j - 1)), oe)
                          val eExt = subInf (Array.sub (eArr, idx (i, j - 1)), extendCost)
                          val (ev, eb) = if eExt >= eOpen then (eExt, 0w4) else (eOpen, 0w0)
                          val fOpen = subInf (Array.sub (hArr, idx (i - 1, j)), oe)
                          val fExt = subInf (Array.sub (fArr, idx (i - 1, j)), extendCost)
                          val (fv, fb) = if fExt >= fOpen then (fExt, 0w8) else (fOpen, 0w0)
                          val mv = addInf (Array.sub (hArr, idx (i - 1, j - 1)), substScore (mat, qi, tj))
                          val (hv, hc) =
                            if mv >= ev andalso mv >= fv then (mv, 0w0)
                            else if ev >= fv then (ev, 0w1)
                            else (fv, 0w2)
                        in
                          Array.update (hArr, idx (i, j), hv);
                          Array.update (eArr, idx (i, j), ev);
                          Array.update (fArr, idx (i, j), fv);
                          Word8Array.update (dArr, idx (i, j), Word8.orb (hc, Word8.orb (eb, fb)));
                          cLoop (j + 1)
                        end
                  in
                    cLoop 1;
                    rLoop (i + 1)
                  end
            in
              rLoop 1
            end
          val startSt =
            if botIsIns = BOpenGap then 2
            else if rightIsDel = BOpenGap then 1
            else 0
          fun trace (ri : int, rj : int, st : int, acc : cigar_op list) =
            if ri = 0 andalso rj = 0 then acc
            else
              let
                val b = Word8Array.sub (dArr, idx (ri, rj))
                val hc = Word8.andb (b, 0w3)
              in
                if st = 0 then
                  if hc = 0w0 then
                    trace (ri - 1, rj - 1, 0, opForPair (query, target, qs + ri - 1, ts + rj - 1) :: acc)
                  else if hc = 0w1 then trace (ri, rj, 1, acc)
                  else trace (ri, rj, 2, acc)
                else if st = 1 then
                  let val nextSt = if Word8.andb (b, 0w4) <> 0w0 then 1 else 0 in
                    trace (ri, rj - 1, nextSt, Del 1 :: acc)
                  end
                else
                  let val nextSt = if Word8.andb (b, 0w8) <> 0w0 then 2 else 0 in
                    trace (ri - 1, rj, nextSt, Ins 1 :: acc)
                  end
              end
        in
          trace (ql, tl, startSt, [])
        end

      fun recSolve (qs : int, ql : int, ts : int, tl : int,
                    topIsIns : boundary_state, botIsIns : boundary_state,
                    leftIsDel : boundary_state, rightIsDel : boundary_state) : cigar_op list =
        if ql = 0 then
          if tl = 0 then [] else [Del tl]
        else if tl = 0 then
          [Ins ql]
        else if ql <= 2 orelse tl <= 2 then
          smallGotoh (qs, ql, ts, tl, topIsIns, botIsIns, leftIsDel, rightIsDel)
        else if ql >= tl then
          let
            val qMid = ql div 2
            val (fwdH, fwdF) = dpRowAffine (qs, qMid, ts, tl, false, topIsIns, leftIsDel)
            val (revH, revF) = dpRowAffine (qs + qMid, ql - qMid, ts, tl, true, botIsIns, rightIsDel)
            fun pickK (k : int, bK : int, bOpen : bool, bSum : int) =
              if k > tl then (bK, bOpen)
              else
                let
                  val sFree = addInf (Array.sub (fwdH, k), Array.sub (revH, tl - k))
                  val gSum = addInf (Array.sub (fwdF, k), Array.sub (revF, tl - k))
                  val sGap = if gSum <= negInf then negInf else gSum + openCost
                  val (kBest, kOpen) = if sGap > sFree then (sGap, true) else (sFree, false)
                in
                  if kBest > bSum then pickK (k + 1, k, kOpen, kBest)
                  else pickK (k + 1, bK, bOpen, bSum)
                end
            val (kBest, gapCont) = pickK (0, 0, false, negInf)
            val midState = if gapCont then BOpenGap else BFree
          in
            recSolve (qs, qMid, ts, kBest, topIsIns, midState, leftIsDel, BFree) @
            recSolve (qs + qMid, ql - qMid, ts + kBest, tl - kBest, midState, botIsIns, BFree, rightIsDel)
          end
        else
          let
            val tMid = tl div 2
            val (fwdH, fwdD) = dpColAffine (qs, ql, ts, tMid, false, topIsIns, leftIsDel)
            val (revH, revD) = dpColAffine (qs, ql, ts + tMid, tl - tMid, true, botIsIns, rightIsDel)
            fun pickK (k : int, bK : int, bOpen : bool, bSum : int) =
              if k > ql then (bK, bOpen)
              else
                let
                  val sFree = addInf (Array.sub (fwdH, k), Array.sub (revH, ql - k))
                  val gSum = addInf (Array.sub (fwdD, k), Array.sub (revD, ql - k))
                  val sGap = if gSum <= negInf then negInf else gSum + openCost
                  val (kBest, kOpen) = if sGap > sFree then (sGap, true) else (sFree, false)
                in
                  if kBest > bSum then pickK (k + 1, k, kOpen, kBest)
                  else pickK (k + 1, bK, bOpen, bSum)
                end
            val (kBest, gapCont) = pickK (0, 0, false, negInf)
            val midState = if gapCont then BOpenGap else BFree
          in
            recSolve (qs, kBest, ts, tMid, topIsIns, BFree, leftIsDel, midState) @
            recSolve (qs + kBest, ql - kBest, ts + tMid, tl - tMid, BFree, botIsIns, midState, rightIsDel)
          end

      val score =
        if m = 0 andalso n = 0 then 0
        else if m = 0 then ~(openCost + n * extendCost)
        else if n = 0 then ~(openCost + m * extendCost)
        else if m >= n then Array.sub (#1 (dpRowAffine (0, m, 0, n, false, BFree, BFree)), n)
        else Array.sub (#1 (dpColAffine (0, m, 0, n, false, BFree, BFree)), m)
      val ops = recSolve (0, m, 0, n, BFree, BFree, BFree, BFree)
    in
      buildResult (query, target, score, 0, m, 0, n, ops)
    end

  (* ---- Banded DP (|i - j| <= bandwidth) ---- *)

  fun bandedAlign (mode : align_mode, mat : subst_matrix, gaps : gap_model, bw : int,
                   limits : BioLimits.limits, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val () =
        if bw < 0 then failBio (BioError.InvalidArgument, "INVALID_BANDWIDTH", "bandwidth must be >= 0")
        else ()
      val m = BioSeq.length query
      val n = BioSeq.length target
      val () =
        if (mode = Global andalso Int.abs (m - n) > bw)
           orelse (mode = SemiGlobal andalso m - n > bw) then
          failBio (BioError.InvalidArgument, "BANDWIDTH_TOO_NARROW",
                   "sequence length difference exceeds Banded bandwidth " ^ Int.toString bw)
        else ()
      val width = 2 * bw + 1
      val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt (m + 1), IntInf.fromInt width))
      val dirs = Word8Array.array ((m + 1) * width, 0w0)
      val (o1, e1, o2, e2, isDual) =
        case gaps of
          LinearGap ext => (0, ext, 0, ext, false)
        | AffineGap {openCost, extendCost} => (openCost, extendCost, openCost, extendCost, false)
        | DualAffineGap {open1, extend1, open2, extend2} => (open1, extend1, open2, extend2, true)
      val oe1 = o1 + e1
      val oe2 = o2 + e2

      fun bandIdx (i : int, j : int) : int =
        let val off = j - i + bw in
          if off < 0 orelse off >= width then ~1 else off
        end

      val pH  = Array.array (width, negInf)
      val cH  = Array.array (width, negInf)
      val pE1 = Array.array (width, negInf)
      val cE1 = Array.array (width, negInf)
      val pF1 = Array.array (width, negInf)
      val cF1 = Array.array (width, negInf)
      val pE2 = Array.array (width, negInf)
      val cE2 = Array.array (width, negInf)
      val pF2 = Array.array (width, negInf)
      val cF2 = Array.array (width, negInf)

      val bestScore = ref (if mode = Local then 0 else negInf)
      val bestI = ref 0
      val bestJ = ref 0

      val () =
        let
          val jMax = Int.min (n, bw)
          fun initJ j =
            if j > jMax then ()
            else
              let
                val b = j + bw
                val (h0, e1v, e2v, d0) =
                  if j = 0 then (0, negInf, negInf, 0w5)
                  else
                    case mode of
                      Global =>
                        let
                          val c1 = ~(o1 + j * e1)
                          val c2 = ~(o2 + j * e2)
                          val eb = if j > 1 then Word8.orb (0w8, 0w32) else 0w0
                        in
                          if c1 >= c2 then (c1, c1, c2, Word8.orb (0w1, eb))
                          else (c2, c1, c2, Word8.orb (0w3, eb))
                        end
                    | _ => (0, negInf, negInf, 0w5)
              in
                Array.update (pH, b, h0);
                Array.update (pE1, b, e1v);
                Array.update (pE2, b, e2v);
                Word8Array.update (dirs, b, d0);
                initJ (j + 1)
              end
        in
          initJ 0
        end

      fun runRows (i : int, prevH : int Array.array, currH : int Array.array,
                   prevE1 : int Array.array, currE1 : int Array.array,
                   prevF1 : int Array.array, currF1 : int Array.array,
                   prevE2 : int Array.array, currE2 : int Array.array,
                   prevF2 : int Array.array, currF2 : int Array.array) =
        if i > m then
          let
            val (endSc, endI, endJ) =
              case mode of
                Global =>
                  let val bi = bandIdx (m, n) in
                    if bi < 0 then (negInf, m, n) else (Array.sub (prevH, bi), m, n)
                  end
              | Local => (!bestScore, !bestI, !bestJ)
              | SemiGlobal =>
                  let
                    val jLo = Int.max (0, m - bw)
                    val jHi = Int.min (n, m + bw)
                    fun findMaxJ (j, bSc, bJ) =
                      if j > jHi then (bSc, m, bJ)
                      else
                        let val v = Array.sub (prevH, j - m + bw) in
                          if v > bSc then findMaxJ (j + 1, v, j) else findMaxJ (j + 1, bSc, bJ)
                        end
                  in
                    if jLo > jHi then (negInf, m, 0) else findMaxJ (jLo, negInf, jLo)
                  end
              | Overlap =>
                  let
                    val jLo = Int.max (0, m - bw)
                    val jHi = Int.min (n, m + bw)
                    fun findMaxJ (j, bSc, bI, bJ) =
                      if j > jHi then (bSc, bI, bJ)
                      else
                        let val v = Array.sub (prevH, j - m + bw) in
                          if v > bSc then findMaxJ (j + 1, v, m, j) else findMaxJ (j + 1, bSc, bI, bJ)
                        end
                  in
                    if jLo > jHi then (!bestScore, !bestI, !bestJ)
                    else findMaxJ (jLo, !bestScore, !bestI, !bestJ)
                  end
            fun trace (ri : int, rj : int, st : int, acc : cigar_op list) =
              let
                val off = bandIdx (ri, rj)
              in
                if off < 0 then (ri, rj, acc)
                else
                  let
                    val b = Word8Array.sub (dirs, ri * width + off)
                    val hc = Word8.andb (b, 0w7)
                  in
                    if st = 0 then
                      if hc = 0w5 orelse (ri = 0 andalso rj = 0) then (ri, rj, acc)
                      else if hc = 0w0 then
                        trace (ri - 1, rj - 1, 0, opForPair (query, target, ri - 1, rj - 1) :: acc)
                      else if hc = 0w1 then trace (ri, rj, 1, acc)
                      else if hc = 0w2 then trace (ri, rj, 2, acc)
                      else if hc = 0w3 then trace (ri, rj, 3, acc)
                      else trace (ri, rj, 4, acc)
                    else if st = 1 then
                      if rj = 0 then (ri, rj, acc)
                      else
                        let val nst = if Word8.andb (b, 0w8) <> 0w0 then 1 else 0 in
                          trace (ri, rj - 1, nst, Del 1 :: acc)
                        end
                    else if st = 2 then
                      if ri = 0 then (ri, rj, acc)
                      else
                        let val nst = if Word8.andb (b, 0w16) <> 0w0 then 2 else 0 in
                          trace (ri - 1, rj, nst, Ins 1 :: acc)
                        end
                    else if st = 3 then
                      if rj = 0 then (ri, rj, acc)
                      else
                        let val nst = if Word8.andb (b, 0w32) <> 0w0 then 3 else 0 in
                          trace (ri, rj - 1, nst, Del 1 :: acc)
                        end
                    else
                      if ri = 0 then (ri, rj, acc)
                      else
                        let val nst = if Word8.andb (b, 0w64) <> 0w0 then 4 else 0 in
                          trace (ri - 1, rj, nst, Ins 1 :: acc)
                        end
                  end
              end
            val (qStart, tStart, ops) = trace (endI, endJ, 0, [])
          in
            buildResult (query, target, endSc, qStart, endI, tStart, endJ, ops)
          end
        else
          let
            val () = Array.modify (fn _ => negInf) currH
            val () = Array.modify (fn _ => negInf) currE1
            val () = Array.modify (fn _ => negInf) currF1
            val () = Array.modify (fn _ => negInf) currE2
            val () = Array.modify (fn _ => negInf) currF2
            val qi = BioSeq.sub (query, i - 1)
            val jLo = Int.max (0, i - bw)
            val jHi = Int.min (n, i + bw)
            val rowOff = i * width

            fun runCols j =
              if j > jHi then ()
              else
                let
                  val off = j - i + bw
                in
                  if j = 0 then
                    let
                      val (h0, f1v, f2v, d0) =
                        case mode of
                          Global =>
                            let val c1 = ~(o1 + i * e1) val c2 = ~(o2 + i * e2)
                                val eb = if i > 1 then Word8.orb (0w16, 0w64) else 0w0
                            in if c1 >= c2 then (c1, c1, c2, Word8.orb (0w2, eb))
                               else (c2, c1, c2, Word8.orb (0w4, eb)) end
                        | SemiGlobal =>
                            let val c1 = ~(o1 + i * e1) val c2 = ~(o2 + i * e2)
                                val eb = if i > 1 then Word8.orb (0w16, 0w64) else 0w0
                            in if c1 >= c2 then (c1, c1, c2, Word8.orb (0w2, eb))
                               else (c2, c1, c2, Word8.orb (0w4, eb)) end
                        | _ => (0, negInf, negInf, 0w5)
                    in
                      Array.update (currH, off, h0);
                      Array.update (currF1, off, f1v);
                      Array.update (currF2, off, f2v);
                      Word8Array.update (dirs, rowOff + off, d0);
                      if mode = Overlap andalso n = 0 andalso h0 > !bestScore then
                        (bestScore := h0; bestI := i; bestJ := 0)
                      else ();
                      runCols (j + 1)
                    end
                  else
                    let
                      val tj = BioSeq.sub (target, j - 1)
                      (* Prev cell (i-1, j-1) has same band offset `off`! *)
                      val mVal = addInf (Array.sub (prevH, off), substScore (mat, qi, tj))
                      (* Left cell (i, j-1) has band offset `off - 1` *)
                      val (e1Val, e1Bit, e2Val, e2Bit) =
                        if off > 0 then
                          let
                            val e1o = subInf (Array.sub (currH, off - 1), oe1)
                            val e1e = subInf (Array.sub (currE1, off - 1), e1)
                            val (v1, b1) = if e1e >= e1o then (e1e, 0w8) else (e1o, 0w0)
                            val (v2, b2) =
                              if isDual then
                                let val e2o = subInf (Array.sub (currH, off - 1), oe2)
                                    val e2e = subInf (Array.sub (currE2, off - 1), e2)
                                in if e2e >= e2o then (e2e, 0w32) else (e2o, 0w0) end
                              else (negInf, 0w0)
                          in (v1, b1, v2, b2) end
                        else (negInf, 0w0, negInf, 0w0)
                      (* Top cell (i-1, j) has band offset `off + 1` *)
                      val (f1Val, f1Bit, f2Val, f2Bit) =
                        if off + 1 < width then
                          let
                            val f1o = subInf (Array.sub (prevH, off + 1), oe1)
                            val f1e = subInf (Array.sub (prevF1, off + 1), e1)
                            val (v1, b1) = if f1e >= f1o then (f1e, 0w16) else (f1o, 0w0)
                            val (v2, b2) =
                              if isDual then
                                let val f2o = subInf (Array.sub (prevH, off + 1), oe2)
                                    val f2e = subInf (Array.sub (prevF2, off + 1), e2)
                                in if f2e >= f2o then (f2e, 0w64) else (f2o, 0w0) end
                              else (negInf, 0w0)
                          in (v1, b1, v2, b2) end
                        else (negInf, 0w0, negInf, 0w0)
                      val (b1, c1) = if mVal >= e1Val then (mVal, 0w0) else (e1Val, 0w1)
                      val (b2, c2) = if f1Val > b1 then (f1Val, 0w2) else (b1, c1)
                      val (b3, c3) = if isDual andalso e2Val > b2 then (e2Val, 0w3) else (b2, c2)
                      val (hBest, hChoice) = if isDual andalso f2Val > b3 then (f2Val, 0w4) else (b3, c3)
                      val (finalH, finalChoice) =
                        if mode = Local andalso hBest <= 0 then (0, 0w5) else (hBest, hChoice)
                      val flags = Word8.orb (finalChoice,
                                    Word8.orb (Word8.orb (e1Bit, f1Bit),
                                               Word8.orb (e2Bit, f2Bit)))
                    in
                      Array.update (currH, off, finalH);
                      Array.update (currE1, off, e1Val);
                      Array.update (currF1, off, f1Val);
                      Array.update (currE2, off, e2Val);
                      Array.update (currF2, off, f2Val);
                      Word8Array.update (dirs, rowOff + off, flags);
                      (case mode of
                         Local =>
                           if finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                       | Overlap =>
                           if j = n andalso finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                       | _ => ());
                      runCols (j + 1)
                    end
                end
          in
            runCols jLo;
            runRows (i + 1, currH, prevH, currE1, prevE1, currF1, prevF1, currE2, prevE2, currF2, prevF2)
          end
    in
      runRows (1, pH, cH, pE1, cE1, pF1, cF1, pE2, cE2, pF2, cF2)
    end

  (* ---- XDrop DP ---- *)

  fun xdropAlign (mode : align_mode, mat : subst_matrix, gaps : gap_model, drop : int,
                  limits : BioLimits.limits, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val () =
        if drop < 0 then failBio (BioError.InvalidArgument, "INVALID_XDROP", "XDrop drop must be >= 0")
        else ()
      val m = BioSeq.length query
      val n = BioSeq.length target
      val (o1, e1, o2, e2, isDual) =
        case gaps of
          LinearGap ext => (0, ext, 0, ext, false)
        | AffineGap {openCost, extendCost} => (openCost, extendCost, openCost, extendCost, false)
        | DualAffineGap {open1, extend1, open2, extend2} => (open1, extend1, open2, extend2, true)
      val oe1 = o1 + e1
      val oe2 = o2 + e2

      type row_trace = {
        jLo : int,
        dirs : Word8Vector.vector
      }
      val rowTraces = DynArray.new (Int.min (m + 1, 256), {jLo = 0, dirs = Word8Vector.fromList []})
      val cellsUsed = ref (IntInf.fromInt 0)
      val cellCap = #maxAlignmentCells limits

      fun addCells (k : int) : unit =
        let val next = IntInf.+ (!cellsUsed, IntInf.fromInt k) in
          cellsUsed := next;
          case cellCap of
            SOME cap =>
              if IntInf.> (next, cap) then
                failBio (BioError.LimitExceeded, "ALIGNMENT_CELLS_EXCEEDED",
                         "XDrop cells exceeded maxAlignmentCells")
              else ()
          | NONE => ()
        end

      val bestGlobal = ref 0
      val bestScore = ref (if mode = Local then 0 else negInf)
      val bestI = ref 0
      val bestJ = ref 0

      (* Row 0 initialization *)
      val (r0Lo, r0Hi, pH0, pE1_0, pF1_0, pE2_0, pF2_0) =
        let
          val d0List = ref []
          val h0List = ref []
          val e1List = ref []
          val e2List = ref []
          fun buildJ (j : int, peak : int) : int =
            if j > n then j - 1
            else
              let
                val (hv, e1v, e2v, d0) =
                  if j = 0 then (0, negInf, negInf, 0w5)
                  else
                    case mode of
                      Global =>
                        let val c1 = ~(o1 + j * e1) val c2 = ~(o2 + j * e2)
                            val eb = if j > 1 then Word8.orb (0w8, 0w32) else 0w0
                        in if c1 >= c2 then (c1, c1, c2, Word8.orb (0w1, eb))
                           else (c2, c1, c2, Word8.orb (0w3, eb)) end
                    | _ => (0, negInf, negInf, 0w5)
                val newPeak = Int.max (peak, hv)
              in
                if hv < newPeak - drop then j - 1
                else
                  (d0List := d0 :: !d0List;
                   h0List := hv :: !h0List;
                   e1List := e1v :: !e1List;
                   e2List := e2v :: !e2List;
                   buildJ (j + 1, newPeak))
              end
          val jHi = buildJ (0, 0)
          val w = jHi + 1
          val () = addCells w
          val () = DynArray.push (rowTraces, {jLo = 0, dirs = Word8Vector.fromList (List.rev (!d0List))})
        in
          (0, jHi, Array.fromList (List.rev (!h0List)), Array.fromList (List.rev (!e1List)),
           Array.array (w, negInf), Array.fromList (List.rev (!e2List)), Array.array (w, negInf))
        end

      fun runRows (i : int, pLo : int, pHi : int,
                   pH : int Array.array, pE1 : int Array.array, pF1 : int Array.array,
                   pE2 : int Array.array, pF2 : int Array.array) : int * int * int =
        if i > m then
          case mode of
            Global =>
              if n >= pLo andalso n <= pHi then (Array.sub (pH, n - pLo), m, n)
              else (negInf, m, n)
          | Local => (!bestScore, !bestI, !bestJ)
          | SemiGlobal =>
              let
                fun findMaxJ (j, bSc, bJ) =
                  if j > pHi then (bSc, m, bJ)
                  else
                    let val v = Array.sub (pH, j - pLo) in
                      if v > bSc then findMaxJ (j + 1, v, j) else findMaxJ (j + 1, bSc, bJ)
                    end
              in
                if pLo > pHi then (negInf, m, 0) else findMaxJ (pLo, negInf, pLo)
              end
          | Overlap =>
              let
                fun findMaxJ (j, bSc, bI, bJ) =
                  if j > pHi then (bSc, bI, bJ)
                  else
                    let val v = Array.sub (pH, j - pLo) in
                      if v > bSc then findMaxJ (j + 1, v, m, j) else findMaxJ (j + 1, bSc, bI, bJ)
                    end
              in
                if pLo > pHi then (!bestScore, !bestI, !bestJ)
                else findMaxJ (pLo, !bestScore, !bestI, !bestJ)
              end
        else if pLo > pHi then
          if mode = Local orelse mode = Overlap then (!bestScore, !bestI, !bestJ)
          else (negInf, m, n)
        else
          let
            val qi = BioSeq.sub (query, i - 1)
            val candLo = pLo
            val candHi = Int.min (n, pHi + 1)
            val cw = candHi - candLo + 1
            val cH  = Array.array (cw, negInf)
            val cE1 = Array.array (cw, negInf)
            val cF1 = Array.array (cw, negInf)
            val cE2 = Array.array (cw, negInf)
            val cF2 = Array.array (cw, negInf)
            val cD  = Word8Array.array (cw, 0w5)
            val rowBest = ref negInf

            fun getPrev (arr : int Array.array, j : int) : int =
              if j < pLo orelse j > pHi then negInf
              else Array.sub (arr, j - pLo)

            fun fill j =
              if j > candHi then ()
              else
                let val off = j - candLo in
                  if j = 0 then
                    let
                      val (h0, f1v, f2v, d0) =
                        case mode of
                          Global =>
                            let val c1 = ~(o1 + i * e1) val c2 = ~(o2 + i * e2)
                                val eb = if i > 1 then Word8.orb (0w16, 0w64) else 0w0
                            in if c1 >= c2 then (c1, c1, c2, Word8.orb (0w2, eb))
                               else (c2, c1, c2, Word8.orb (0w4, eb)) end
                        | SemiGlobal =>
                            let val c1 = ~(o1 + i * e1) val c2 = ~(o2 + i * e2)
                                val eb = if i > 1 then Word8.orb (0w16, 0w64) else 0w0
                            in if c1 >= c2 then (c1, c1, c2, Word8.orb (0w2, eb))
                               else (c2, c1, c2, Word8.orb (0w4, eb)) end
                        | _ => (0, negInf, negInf, 0w5)
                    in
                      Array.update (cH, off, h0);
                      Array.update (cF1, off, f1v);
                      Array.update (cF2, off, f2v);
                      Word8Array.update (cD, off, d0);
                      if h0 > !rowBest then rowBest := h0 else ();
                      if h0 > !bestGlobal then bestGlobal := h0 else ();
                      if mode = Overlap andalso n = 0 andalso h0 > !bestScore then
                        (bestScore := h0; bestI := i; bestJ := 0)
                      else ();
                      fill (j + 1)
                    end
                  else
                    let
                      val tj = BioSeq.sub (target, j - 1)
                      val mVal = addInf (getPrev (pH, j - 1), substScore (mat, qi, tj))
                      val (e1Val, e1Bit, e2Val, e2Bit) =
                        if off > 0 then
                          let
                            val e1o = subInf (Array.sub (cH, off - 1), oe1)
                            val e1e = subInf (Array.sub (cE1, off - 1), e1)
                            val (v1, b1) = if e1e >= e1o then (e1e, 0w8) else (e1o, 0w0)
                            val (v2, b2) =
                              if isDual then
                                let val e2o = subInf (Array.sub (cH, off - 1), oe2)
                                    val e2e = subInf (Array.sub (cE2, off - 1), e2)
                                in if e2e >= e2o then (e2e, 0w32) else (e2o, 0w0) end
                              else (negInf, 0w0)
                          in (v1, b1, v2, b2) end
                        else (negInf, 0w0, negInf, 0w0)
                      val f1o = subInf (getPrev (pH, j), oe1)
                      val f1e = subInf (getPrev (pF1, j), e1)
                      val (f1Val, f1Bit) = if f1e >= f1o then (f1e, 0w16) else (f1o, 0w0)
                      val (f2Val, f2Bit) =
                        if isDual then
                          let val f2o = subInf (getPrev (pH, j), oe2)
                              val f2e = subInf (getPrev (pF2, j), e2)
                          in if f2e >= f2o then (f2e, 0w64) else (f2o, 0w0) end
                        else (negInf, 0w0)
                      val (b1, c1) = if mVal >= e1Val then (mVal, 0w0) else (e1Val, 0w1)
                      val (b2, c2) = if f1Val > b1 then (f1Val, 0w2) else (b1, c1)
                      val (b3, c3) = if isDual andalso e2Val > b2 then (e2Val, 0w3) else (b2, c2)
                      val (hBest, hChoice) = if isDual andalso f2Val > b3 then (f2Val, 0w4) else (b3, c3)
                      val (finalH, finalChoice) =
                        if mode = Local andalso hBest <= 0 then (0, 0w5) else (hBest, hChoice)
                      val flags = Word8.orb (finalChoice,
                                    Word8.orb (Word8.orb (e1Bit, f1Bit),
                                               Word8.orb (e2Bit, f2Bit)))
                    in
                      Array.update (cH, off, finalH);
                      Array.update (cE1, off, e1Val);
                      Array.update (cF1, off, f1Val);
                      Array.update (cE2, off, e2Val);
                      Array.update (cF2, off, f2Val);
                      Word8Array.update (cD, off, flags);
                      if finalH > !rowBest then rowBest := finalH else ();
                      if finalH > !bestGlobal then bestGlobal := finalH else ();
                      (case mode of
                         Local =>
                           if finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                       | Overlap =>
                           if j = n andalso finalH > !bestScore then (bestScore := finalH; bestI := i; bestJ := j) else ()
                       | _ => ());
                      fill (j + 1)
                    end
                end
            val () = fill candLo
            val cutoff = !bestGlobal - drop
            fun trimLo j =
              if j > candHi then j
              else if Array.sub (cH, j - candLo) >= cutoff then j
              else trimLo (j + 1)
            fun trimHi j =
              if j < candLo then j
              else if Array.sub (cH, j - candLo) >= cutoff then j
              else trimHi (j - 1)
            val newLo = trimLo candLo
            val newHi = if newLo > candHi then newLo - 1 else trimHi candHi
            val newW = if newLo > newHi then 0 else newHi - newLo + 1
            val () = addCells newW
            val dVec =
              if newW = 0 then Word8Vector.fromList []
              else Word8Vector.tabulate (newW, fn k => Word8Array.sub (cD, (newLo - candLo) + k))
            val () = DynArray.push (rowTraces, {jLo = newLo, dirs = dVec})
            fun sliceArr arr =
              if newW = 0 then Array.fromList []
              else Array.tabulate (newW, fn k => Array.sub (arr, (newLo - candLo) + k))
          in
            runRows (i + 1, newLo, newHi, sliceArr cH, sliceArr cE1, sliceArr cF1, sliceArr cE2, sliceArr cF2)
          end

      val (endSc, endI, endJ) = runRows (1, r0Lo, r0Hi, pH0, pE1_0, pF1_0, pE2_0, pF2_0)
      fun trace (ri : int, rj : int, st : int, acc : cigar_op list) =
        if ri < 0 orelse ri >= DynArray.length rowTraces then (ri, rj, acc)
        else
          let
            val {jLo, dirs} = DynArray.sub (rowTraces, ri)
            val off = rj - jLo
          in
            if off < 0 orelse off >= Word8Vector.length dirs then (ri, rj, acc)
            else
              let
                val b = Word8Vector.sub (dirs, off)
                val hc = Word8.andb (b, 0w7)
              in
                if st = 0 then
                  if hc = 0w5 orelse (ri = 0 andalso rj = 0) then (ri, rj, acc)
                  else if hc = 0w0 then
                    trace (ri - 1, rj - 1, 0, opForPair (query, target, ri - 1, rj - 1) :: acc)
                  else if hc = 0w1 then trace (ri, rj, 1, acc)
                  else if hc = 0w2 then trace (ri, rj, 2, acc)
                  else if hc = 0w3 then trace (ri, rj, 3, acc)
                  else trace (ri, rj, 4, acc)
                else if st = 1 then
                  if rj = 0 then (ri, rj, acc)
                  else
                    let val nst = if Word8.andb (b, 0w8) <> 0w0 then 1 else 0 in
                      trace (ri, rj - 1, nst, Del 1 :: acc)
                    end
                else if st = 2 then
                  if ri = 0 then (ri, rj, acc)
                  else
                    let val nst = if Word8.andb (b, 0w16) <> 0w0 then 2 else 0 in
                      trace (ri - 1, rj, nst, Ins 1 :: acc)
                    end
                else if st = 3 then
                  if rj = 0 then (ri, rj, acc)
                  else
                    let val nst = if Word8.andb (b, 0w32) <> 0w0 then 3 else 0 in
                      trace (ri, rj - 1, nst, Del 1 :: acc)
                    end
                else
                  if ri = 0 then (ri, rj, acc)
                  else
                    let val nst = if Word8.andb (b, 0w64) <> 0w0 then 4 else 0 in
                      trace (ri - 1, rj, nst, Ins 1 :: acc)
                    end
              end
          end
      val (qStart, tStart, ops) =
        if endSc = negInf then (0, 0, [])
        else trace (endI, endJ, 0, [])
    in
      buildResult (query, target, endSc, qStart, endI, tStart, endJ, ops)
    end

  (* ---- Wavefront Alignment (WFA, Marco-Sola et al. 2021) ---- *)

  fun wfaAlign (mode : align_mode, mat : subst_matrix, openCost : int, extendCost : int,
                limits : BioLimits.limits, query : BioSeq.seq, target : BioSeq.seq) : alignment =
    let
      val () =
        case mode of
          Global => ()
        | SemiGlobal => ()
        | _ => failBio (BioError.InvalidArgument, "WFA_UNSUPPORTED_MODE",
                        "Wavefront strategy supports Global and SemiGlobal modes only")
      val m = BioSeq.length query
      val n = BioSeq.length target
      val () = BioLimits.validate limits
      val stepBase =
        Array.tabulate (m, fn i =>
          let
            val qi = BioSeq.sub (query, i)
            fun maxRow (c : int, mx : int) =
              if c >= 128 then mx
              else maxRow (c + 1, Int.max (mx, substScore (mat, qi, Char.chr c)))
          in
            Int.max (0, maxRow (0, 0))
          end)
      val totalBase = Array.foldl (op +) 0 stepBase
      val oe = openCost + extendCost
      val isUniform =
        if m = 0 then true
        else
          let
            val b0 = Array.sub (stepBase, 0)
            fun allSame i =
              if i >= m then true
              else if Array.sub (stepBase, i) = b0 then allSame (i + 1)
              else false
          in
            allSame 1
          end

      (* Diagonal k = j - i in [~m .. n] -> idx = k + m in 0 .. m + n *)
      val numDiags = m + n + 1
      (* State codes: 0 = I (Ins), 1 = D (Del), 2 = M (Match) *)
      val bestI = if isUniform then Array.array (3 * numDiags, ~1) else Array.fromList []
      val visited = WfaVisited.new (if isUniform then 4 else 256)
      (* Traceback nodes: (parentId, opCode: 0=root, 1=diagStep, 2=ins, 3=del, startI, startJ, len) *)
      type wf_node = {parent : int, kind : int, qi : int, tj : int, len : int}
      val nodes = DynArray.new (256, {parent = ~1, kind = 0, qi = 0, tj = 0, len = 0})
      val _ = DynArray.push (nodes, {parent = ~1, kind = 0, qi = 0, tj = 0, len = 0})

      fun addNode (nd : wf_node) : int =
        let val id = DynArray.length nodes in
          DynArray.push (nodes, nd);
          id
        end

      (* Priority queue entry: (penalty, stateRank, i, diag, nodeId) *)
      type pq_item = int * int * int * int * int
      fun cmpItem ((p1, s1, i1, d1, _), (p2, s2, i2, d2, _)) : order =
        case Int.compare (p1, p2) of
          LESS => LESS
        | GREATER => GREATER
        | EQUAL =>
            (case Int.compare (s1, s2) of
               LESS => LESS
             | GREATER => GREATER
             | EQUAL =>
                 (case Int.compare (i2, i1) of (* prefer larger i first *)
                    LESS => LESS
                  | GREATER => GREATER
                  | EQUAL => Int.compare (d1, d2)))

      val pq = PriorityQueue.new cmpItem
      val () =
        case mode of
          Global =>
            let val id0 = addNode {parent = ~1, kind = 0, qi = 0, tj = 0, len = 0} in
              PriorityQueue.push (pq, (0, 2, 0, 0, id0))
            end
        | SemiGlobal =>
            let
              fun pushJ j =
                if j > n then ()
                else
                  let val id0 = addNode {parent = ~1, kind = 0, qi = 0, tj = j, len = 0} in
                    PriorityQueue.push (pq, (0, 2, 0, j, id0));
                    pushJ (j + 1)
                  end
            in
              pushJ 0
            end
        | _ => ()

      val cellCap = #maxAlignmentCells limits
      val visitedCount = ref (IntInf.fromInt 0)

      fun checkBudget () : unit =
        (visitedCount := IntInf.+ (!visitedCount, IntInf.fromInt 1);
         case cellCap of
           SOME cap =>
             if IntInf.> (!visitedCount, IntInf.* (cap, IntInf.fromInt 4)) then
               failBio (BioError.LimitExceeded, "WFA_CELLS_EXCEEDED",
                        "Wavefront states exceeded budget")
             else ()
         | NONE => ())

      fun runUniform () : int * int * int * int =
        case PriorityQueue.pop pq of
          NONE => (negInf, 0, 0, 0)
        | SOME (p, st, i0, diag, nid) =>
            let
              val diagIdx = diag + m
              val j0 = i0 + diag
            in
              if diagIdx < 0 orelse diagIdx >= numDiags orelse j0 < 0 orelse j0 > n orelse i0 > m then
                runUniform ()
              else
                let
                  val slot = st * numDiags + diagIdx
                  val prevBest = Array.sub (bestI, slot)
                in
                  if i0 <= prevBest then runUniform ()
                  else
                    let
                      val () = Array.update (bestI, slot, i0)
                      val () = checkBudget ()
                    in
                      if st = 2 then
                        let
                          (* WFA_extend along exact 0-penalty steps (exact for constant stepBase) *)
                          fun extend (ii : int, jj : int) =
                            if ii < m andalso jj < n andalso
                               Array.sub (stepBase, ii) - substScore (mat, BioSeq.sub (query, ii), BioSeq.sub (target, jj)) = 0 then
                              extend (ii + 1, jj + 1)
                            else (ii, jj)
                          val (i1, j1) = extend (i0, j0)
                          val extLen = i1 - i0
                          val curId =
                            if extLen > 0 then
                              (Array.update (bestI, slot, i1);
                               addNode {parent = nid, kind = 1, qi = i0, tj = j0, len = extLen})
                            else nid
                          val done =
                            (i1 = m) andalso (mode = SemiGlobal orelse j1 = n)
                        in
                          if done then (totalBase - p, curId, m, j1)
                          else
                            (if i1 < m andalso j1 < n then
                               let
                                 val delta = Array.sub (stepBase, i1) -
                                             substScore (mat, BioSeq.sub (query, i1), BioSeq.sub (target, j1))
                                 val nextId = addNode {parent = curId, kind = 1, qi = i1, tj = j1, len = 1}
                               in
                                 PriorityQueue.push (pq, (p + delta, 2, i1 + 1, diag, nextId))
                               end
                             else ();
                             if i1 < m then
                               let
                                 val costI = oe + Array.sub (stepBase, i1)
                                 val nextId = addNode {parent = curId, kind = 2, qi = i1, tj = j1, len = 1}
                               in
                                 PriorityQueue.push (pq, (p + costI, 0, i1 + 1, diag - 1, nextId))
                               end
                             else ();
                             if j1 < n then
                               let
                                 val costD = oe
                                 val nextId = addNode {parent = curId, kind = 3, qi = i1, tj = j1, len = 1}
                               in
                                 PriorityQueue.push (pq, (p + costD, 1, i1, diag + 1, nextId))
                               end
                             else ();
                             runUniform ())
                        end
                      else if st = 0 then
                        (PriorityQueue.push (pq, (p, 2, i0, diag, nid));
                         if i0 < m then
                           let
                             val costI = extendCost + Array.sub (stepBase, i0)
                             val nextId = addNode {parent = nid, kind = 2, qi = i0, tj = j0, len = 1}
                           in
                             PriorityQueue.push (pq, (p + costI, 0, i0 + 1, diag - 1, nextId))
                           end
                         else ();
                         runUniform ())
                      else
                        (PriorityQueue.push (pq, (p, 2, i0, diag, nid));
                         if j0 < n then
                           let
                             val nextId = addNode {parent = nid, kind = 3, qi = i0, tj = j0, len = 1}
                           in
                             PriorityQueue.push (pq, (p + extendCost, 1, i0, diag + 1, nextId))
                           end
                         else ();
                         runUniform ())
                    end
                end
            end

      (* Exact sparse Dijkstra for non-uniform substitution matrices (BLOSUM, PAM, HOXD70, etc.) *)
      fun runGeneral () : int * int * int * int =
        case PriorityQueue.pop pq of
          NONE => (negInf, 0, 0, 0)
        | SOME (p, st, i0, diag, nid) =>
            let
              val j0 = i0 + diag
            in
              if j0 < 0 orelse j0 > n orelse i0 > m then
                runGeneral ()
              else
                let
                  val key = (st, i0, j0)
                in
                  if WfaVisited.member (visited, key) then runGeneral ()
                  else
                    let
                      val () = WfaVisited.insert (visited, key, ())
                      val () = checkBudget ()
                    in
                      if st = 2 then
                        let
                          val done =
                            (i0 = m) andalso (mode = SemiGlobal orelse j0 = n)
                        in
                          if done then (totalBase - p, nid, m, j0)
                          else
                            (if i0 < m andalso j0 < n then
                               let
                                 val delta = Array.sub (stepBase, i0) -
                                             substScore (mat, BioSeq.sub (query, i0), BioSeq.sub (target, j0))
                                 val nextId = addNode {parent = nid, kind = 1, qi = i0, tj = j0, len = 1}
                               in
                                 PriorityQueue.push (pq, (p + delta, 2, i0 + 1, diag, nextId))
                               end
                             else ();
                             if i0 < m then
                               let
                                 val costI = oe + Array.sub (stepBase, i0)
                                 val nextId = addNode {parent = nid, kind = 2, qi = i0, tj = j0, len = 1}
                               in
                                 PriorityQueue.push (pq, (p + costI, 0, i0 + 1, diag - 1, nextId))
                               end
                             else ();
                             if j0 < n then
                               let
                                 val costD = oe
                                 val nextId = addNode {parent = nid, kind = 3, qi = i0, tj = j0, len = 1}
                               in
                                 PriorityQueue.push (pq, (p + costD, 1, i0, diag + 1, nextId))
                               end
                             else ();
                             runGeneral ())
                        end
                      else if st = 0 then
                        (PriorityQueue.push (pq, (p, 2, i0, diag, nid));
                         if i0 < m then
                           let
                             val costI = extendCost + Array.sub (stepBase, i0)
                             val nextId = addNode {parent = nid, kind = 2, qi = i0, tj = j0, len = 1}
                           in
                             PriorityQueue.push (pq, (p + costI, 0, i0 + 1, diag - 1, nextId))
                           end
                         else ();
                         runGeneral ())
                      else
                        (PriorityQueue.push (pq, (p, 2, i0, diag, nid));
                         if j0 < n then
                           let
                             val nextId = addNode {parent = nid, kind = 3, qi = i0, tj = j0, len = 1}
                           in
                             PriorityQueue.push (pq, (p + extendCost, 1, i0, diag + 1, nextId))
                           end
                         else ();
                         runGeneral ())
                    end
                end
            end

      val (score, finalId, endI, endJ) =
        if isUniform then runUniform () else runGeneral ()
      fun reconstruct (id : int, acc : cigar_op list) : int * int * cigar_op list =
        if id < 0 then (0, 0, acc)
        else
          let val {parent, kind, qi, tj, len} = DynArray.sub (nodes, id) in
            if kind = 0 then (qi, tj, acc)
            else if kind = 1 then
              let
                fun addDiag (off, a) =
                  if off < 0 then a
                  else addDiag (off - 1, opForPair (query, target, qi + off, tj + off) :: a)
              in
                reconstruct (parent, addDiag (len - 1, acc))
              end
            else if kind = 2 then
              reconstruct (parent, Ins len :: acc)
            else
              reconstruct (parent, Del len :: acc)
          end
      val (qStart, tStart, ops) = reconstruct (finalId, [])
    in
      buildResult (query, target, score, qStart, endI, tStart, endJ, ops)
    end

  (* ---- Public align Entrypoint ---- *)

  fun align (cfg : align_config) (query : BioSeq.seq, target : BioSeq.seq) : alignment =
    (let
       val () = BioLimits.validate (#limits cfg)
       val () = validateGapModel (#gaps cfg)
       val mode = #mode cfg
       val mat = #matrix cfg
       val gaps = #gaps cfg
       val limits = #limits cfg
     in
       case #strategy cfg of
         ExactDp =>
           (case gaps of
              LinearGap ext => exactDpLinear (mode, mat, ext, limits, query, target)
            | AffineGap {openCost, extendCost} => exactDpAffine (mode, mat, openCost, extendCost, limits, query, target)
            | DualAffineGap {open1, extend1, open2, extend2} =>
                exactDpDualAffine (mode, mat, open1, extend1, open2, extend2, limits, query, target))
       | Hirschberg =>
           if mode <> Global then
             failBio (BioError.InvalidArgument, "HIRSCHBERG_UNSUPPORTED_MODE",
                      "Hirschberg strategy supports Global alignment mode only")
           else
             (case gaps of
                LinearGap ext => hirschbergLinear (mat, ext, query, target)
              | AffineGap {openCost, extendCost} => hirschbergAffine (mat, openCost, extendCost, query, target)
              | DualAffineGap _ =>
                  failBio (BioError.InvalidArgument, "HIRSCHBERG_UNSUPPORTED_GAP",
                           "Hirschberg strategy supports LinearGap and AffineGap only"))
       | Banded {bandwidth} => bandedAlign (mode, mat, gaps, bandwidth, limits, query, target)
       | XDrop {drop} => xdropAlign (mode, mat, gaps, drop, limits, query, target)
       | Wavefront =>
           (case gaps of
              LinearGap ext => wfaAlign (mode, mat, 0, ext, limits, query, target)
            | AffineGap {openCost, extendCost} => wfaAlign (mode, mat, openCost, extendCost, limits, query, target)
            | DualAffineGap _ =>
                failBio (BioError.InvalidArgument, "WFA_UNSUPPORTED_GAP",
                         "Wavefront strategy supports LinearGap and AffineGap only"))
     end)
    handle exn => wrapExn exn

  (* ---- Pairwise Rendering ---- *)

  fun renderPairwise (query : BioSeq.seq, target : BioSeq.seq, aln : alignment)
      : {alignedQuery : string, midline : string, alignedTarget : string} =
    (let
       val qBuf = CharBuf.new 64
       val mBuf = CharBuf.new 64
       val tBuf = CharBuf.new 64
       fun emit (ops : cigar_op list, qi : int, tj : int) : unit =
         case ops of
           [] => ()
         | op1 :: rest =>
             (case op1 of
                SeqMatch k =>
                  let
                    fun go off =
                      if off >= k then ()
                      else
                        let val qc = BioSeq.sub (query, qi + off)
                            val tc = BioSeq.sub (target, tj + off)
                        in CharBuf.pushChar (qBuf, qc);
                           CharBuf.pushChar (mBuf, #"|");
                           CharBuf.pushChar (tBuf, tc);
                           go (off + 1) end
                  in go 0; emit (rest, qi + k, tj + k) end
              | SeqDiff k =>
                  let
                    fun go off =
                      if off >= k then ()
                      else
                        let val qc = BioSeq.sub (query, qi + off)
                            val tc = BioSeq.sub (target, tj + off)
                        in CharBuf.pushChar (qBuf, qc);
                           CharBuf.pushChar (mBuf, #".");
                           CharBuf.pushChar (tBuf, tc);
                           go (off + 1) end
                  in go 0; emit (rest, qi + k, tj + k) end
              | Match k =>
                  let
                    fun go off =
                      if off >= k then ()
                      else
                        let val qc = BioSeq.sub (query, qi + off)
                            val tc = BioSeq.sub (target, tj + off)
                            val mc = if qc = tc then #"|" else #"."
                        in CharBuf.pushChar (qBuf, qc);
                           CharBuf.pushChar (mBuf, mc);
                           CharBuf.pushChar (tBuf, tc);
                           go (off + 1) end
                  in go 0; emit (rest, qi + k, tj + k) end
              | Ins k =>
                  let
                    fun go off =
                      if off >= k then ()
                      else
                        (CharBuf.pushChar (qBuf, BioSeq.sub (query, qi + off));
                         CharBuf.pushChar (mBuf, #" ");
                         CharBuf.pushChar (tBuf, #"-");
                         go (off + 1))
                  in go 0; emit (rest, qi + k, tj) end
              | Del k =>
                  let
                    fun go off =
                      if off >= k then ()
                      else
                        (CharBuf.pushChar (qBuf, #"-");
                         CharBuf.pushChar (mBuf, #" ");
                         CharBuf.pushChar (tBuf, BioSeq.sub (target, tj + off));
                         go (off + 1))
                  in go 0; emit (rest, qi, tj + k) end
              | RefSkip k =>
                  let
                    fun go off =
                      if off >= k then ()
                      else
                        (CharBuf.pushChar (qBuf, #"-");
                         CharBuf.pushChar (mBuf, #" ");
                         CharBuf.pushChar (tBuf, BioSeq.sub (target, tj + off));
                         go (off + 1))
                  in go 0; emit (rest, qi, tj + k) end
              | SoftClip k => emit (rest, qi + k, tj)
              | HardClip _ => emit (rest, qi, tj)
              | Pad _ => emit (rest, qi, tj))
     in
       emit (#cigar aln, #queryStart aln, #targetStart aln);
       {
         alignedQuery = CharBuf.toString qBuf,
         midline = CharBuf.toString mBuf,
         alignedTarget = CharBuf.toString tBuf
       }
     end)
    handle exn => wrapExn exn

  (* ---- Karlin-Altschul Statistics ---- *)

  (* Robinson & Robinson (1991) protein background frequencies *)
  val rrFreqs : (char * real) list = [
    (#"A", 0.078047), (#"R", 0.051295), (#"N", 0.044873), (#"D", 0.053640),
    (#"C", 0.019246), (#"Q", 0.042644), (#"E", 0.062949), (#"G", 0.073772),
    (#"H", 0.021992), (#"I", 0.051429), (#"L", 0.090191), (#"K", 0.057438),
    (#"M", 0.022425), (#"F", 0.038556), (#"P", 0.052028), (#"S", 0.071198),
    (#"T", 0.058413), (#"W", 0.013298), (#"Y", 0.032165), (#"V", 0.064406)
  ]

  val dnaFreqs : (char * real) list = [
    (#"A", 0.25), (#"C", 0.25), (#"G", 0.25), (#"T", 0.25)
  ]

  val rnaFreqs : (char * real) list = [
    (#"A", 0.25), (#"C", 0.25), (#"G", 0.25), (#"U", 0.25)
  ]

  fun karlinAltschul {matrix : subst_matrix, rawScore : int, queryLen : IntInf.int, dbLen : IntInf.int}
      : karlin_altschul =
    (let
       val () =
         if IntInf.<= (queryLen, IntInf.fromInt 0) orelse IntInf.<= (dbLen, IntInf.fromInt 0) then
           failBio (BioError.InvalidArgument, "INVALID_LENGTH",
                    "queryLen and dbLen must be positive")
         else ()
       val bg =
         case #alphabet matrix of
           SOME BioSeq.Dna => dnaFreqs
         | SOME BioSeq.Rna => rnaFreqs
         | SOME BioSeq.Protein => rrFreqs
         | _ =>
             let
               val raw = List.filter (fn (c, _) => substScore (matrix, c, c) > #defaultScore matrix) rrFreqs
             in
               if List.length raw >= 4 then
                 let val tot = List.foldl (fn ((_, p), s) => s + p) 0.0 raw in
                   List.map (fn (c, p) => (c, p / tot)) raw
                 end
               else dnaFreqs
             end
       val bgTot = List.foldl (fn ((_, p), s) => s + p) 0.0 bg
       val freqs = List.map (fn (c, p) => (c, p / bgTot)) bg

       (* Build compact score distribution (s, prob) *)
       val minS = ref 1000000
       val maxS = ref ~1000000
       val expScore = ref 0.0
       val () =
         List.app (fn (a, pa) =>
           List.app (fn (b, pb) =>
             let val s = substScore (matrix, a, b)
                 val p = pa * pb
             in
               if s < !minS then minS := s else ();
               if s > !maxS then maxS := s else ();
               expScore := !expScore + Real.fromInt s * p
             end) freqs) freqs

       val loS = !minS
       val hiS = !maxS
       val () =
         if !expScore >= 0.0 orelse hiS <= 0 then
           failBio (BioError.InvalidArgument, "NON_NEGATIVE_EXPECTED_SCORE",
                    "Karlin-Altschul requires negative expected score and positive max score")
         else ()

       (* Reduce scores by their lattice span gcd so Karlin-Altschul K is scale-invariant *)
       fun gcd (a : int, b : int) : int =
         if b = 0 then Int.abs a else gcd (b, a mod b)
       val gRef = ref 0
       val () =
         List.app (fn (a, pa) =>
           List.app (fn (b, pb) =>
             if pa * pb > 0.0 then
               let val s = substScore (matrix, a, b) in
                 if s <> 0 then gRef := gcd (!gRef, Int.abs s) else ()
               end
             else ()) freqs) freqs
       val latticeSpan = if !gRef <= 0 then 1 else !gRef
       val loR = loS div latticeSpan
       val hiR = hiS div latticeSpan
       val span = hiR - loR + 1
       val probs = Array.array (span, 0.0)
       val () =
         List.app (fn (a, pa) =>
           List.app (fn (b, pb) =>
             let val s = (substScore (matrix, a, b) div latticeSpan) - loR in
               Array.update (probs, s, Array.sub (probs, s) + pa * pb)
             end) freqs) freqs

       fun evalF (lam : real) : real * real =
         let
           fun loop (idx : int, sumF : real, sumD : real) =
             if idx >= span then (sumF - 1.0, sumD)
             else
               let val p = Array.sub (probs, idx) in
                 if p <= 0.0 then loop (idx + 1, sumF, sumD)
                 else
                   let
                     val s = Real.fromInt (idx + loR)
                     val term = p * Math.exp (lam * s)
                   in
                     loop (idx + 1, sumF + term, sumD + s * term)
                   end
               end
         in
           loop (0, 0.0, 0.0)
         end

       fun findUpper (hi : real, iter : int) : real =
         if iter > 80 then failBio (BioError.InvalidArgument, "KA_LAMBDA_DIVERGED", "failed to bracket lambda")
         else if #1 (evalF hi) > 0.0 then hi
         else findUpper (hi * 2.0, iter + 1)

       val initHi = Real.min (0.5, 1.0 / Real.fromInt (Int.max (1, hiR)))
       val hi0 = findUpper (initHi, 0)
       fun solveLambda (lo : real, hi : real, x : real, iter : int) : real =
         if iter >= 80 orelse (hi - lo) <= 1.0e~13 * Real.max (1.0, x) then 0.5 * (lo + hi)
         else
           let
             val (fx, dfx) = evalF x
             val (nLo, nHi) = if fx < 0.0 then (x, hi) else (lo, x)
             val cand = if Real.abs dfx > 1.0e~15 then x - fx / dfx else 0.5 * (nLo + nHi)
             val nextX = if cand > nLo andalso cand < nHi then cand else 0.5 * (nLo + nHi)
           in
             solveLambda (nLo, nHi, nextX, iter + 1)
           end
       val lambdaR = solveLambda (0.0, hi0, 0.5 * hi0, 0)
       val (_, muR) = evalF lambdaR

       (* Compute exact K via 1D excursion sum over k = 1..maxK on unit lattice *)
       val maxK = 60
       val curMin = ref loR
       val curMax = ref hiR
       val curArr = ref (Array.tabulate (span, fn i => Array.sub (probs, i)))

       fun sumExcursion (k : int, acc : real) : real =
         if k > maxK then acc
         else
           let
             val cMin = !curMin
             val cMax = !curMax
             val arr = !curArr
             val len = Array.length arr
             fun scan (i : int, pGe0 : real, eLt0 : real) =
               if i >= len then (pGe0, eLt0)
               else
                 let val p = Array.sub (arr, i) in
                   if p <= 0.0 then scan (i + 1, pGe0, eLt0)
                   else
                     let val s = i + cMin in
                       if s >= 0 then scan (i + 1, pGe0 + p, eLt0)
                       else scan (i + 1, pGe0, eLt0 + p * Math.exp (lambdaR * Real.fromInt s))
                     end
                 end
             val (pGe0, eLt0) = scan (0, 0.0, 0.0)
             val term = (pGe0 + eLt0) / Real.fromInt k
             val nextAcc = acc + term
             val () =
               if k < maxK andalso term > 1.0e~13 then
                 let
                   val nMin = cMin + loR
                   val nMax = cMax + hiR
                   val nArr = Array.array (nMax - nMin + 1, 0.0)
                   fun convI i =
                     if i >= len then ()
                     else
                       let val pi = Array.sub (arr, i) in
                         if pi > 0.0 then
                           let
                             fun convJ j =
                               if j >= span then ()
                               else
                                 let val pj = Array.sub (probs, j) in
                                   if pj > 0.0 then
                                     let val idx = i + j in
                                       Array.update (nArr, idx, Array.sub (nArr, idx) + pi * pj)
                                     end
                                   else ();
                                   convJ (j + 1)
                                 end
                           in convJ 0 end
                         else ();
                         convI (i + 1)
                       end
                 in
                   convI 0;
                   curMin := nMin;
                   curMax := nMax;
                   curArr := nArr
                 end
               else ()
           in
             if term <= 1.0e~13 then nextAcc
             else sumExcursion (k + 1, nextAcc)
           end

       val series = sumExcursion (1, 0.0)
       val kVal = Math.exp (~2.0 * series) / (muR * (1.0 - Math.exp (~lambdaR)))
       val lambda = lambdaR / Real.fromInt latticeSpan
       val sReal = Real.fromInt rawScore
       val bitScore = (lambda * sReal - Math.ln kVal) / Math.ln 2.0
       val mReal = Real.fromLargeInt queryLen
       val nReal = Real.fromLargeInt dbLen
       val eValue = kVal * mReal * nReal * Math.exp (~lambda * sReal)
     in
       {
         lambda = lambda,
         k = kVal,
         bitScore = bitScore,
         eValue = eValue
       }
     end)
    handle exn => wrapExn exn

  (* ---- Progressive Multiple Sequence Alignment ---- *)

  fun progressiveMsa {matrix : subst_matrix, gaps : gap_model, refineIters : int, limits : BioLimits.limits}
                     (seqs : (string * BioSeq.seq) list) : BioMsa.msa =
    (let
       val () = BioLimits.validate limits
       val () = validateGapModel gaps
       val () =
         if refineIters < 0 then
           failBio (BioError.InvalidArgument, "INVALID_REFINE_ITERS", "refineIters must be >= 0")
         else ()
       val nSeqs = List.length seqs
       val () =
         if nSeqs < 2 then
           failBio (BioError.InvalidArgument, "TOO_FEW_SEQUENCES", "progressiveMsa requires at least 2 sequences")
         else ()
       val seqVec = Vector.fromList seqs
       val firstAlpha = BioSeq.alphabetOf (#2 (Vector.sub (seqVec, 0)))
       val () =
         Vector.app (fn (id, sq) =>
           if id = "" then
             failBio (BioError.InvalidArgument, "EMPTY_SEQUENCE_ID", "sequence id must not be empty")
           else if BioSeq.alphabetOf sq <> firstAlpha then
             failBio (BioError.Alphabet, "ALPHABET_MISMATCH",
                      "sequence '" ^ id ^ "' has mismatched alphabet")
           else ()) seqVec

       val (openCost, extendCost) =
         case gaps of
           LinearGap ext => (0, ext)
         | AffineGap {openCost, extendCost} => (openCost, extendCost)
         | DualAffineGap {open1, extend1, open2, extend2} =>
             if open1 + extend1 <= open2 + extend2 then (open1, extend1) else (open2, extend2)

       (* Pairwise distance matrix via k-mer Jaccard (fast) or exact alignment identity (for short/small) *)
       fun kmerSet (sq : BioSeq.seq, k : int) : string list =
         let
           val len = BioSeq.length sq
           val s = BioSeq.toString sq
           fun collect (i, acc) =
             if i + k > len then acc
             else collect (i + 1, String.substring (s, i, k) :: acc)
         in
           if len < k then []
           else Vector.foldr (op ::) [] (VectorSort.sortUnique String.compare (Vector.fromList (collect (0, []))))
         end

       fun sortedUnionIntersect ([], b, inter, uni) = (inter, uni + List.length b)
         | sortedUnionIntersect (a, [], inter, uni) = (inter, uni + List.length a)
         | sortedUnionIntersect (x :: xs, y :: ys, inter, uni) =
             case String.compare (x, y) of
               LESS => sortedUnionIntersect (xs, y :: ys, inter, uni + 1)
             | GREATER => sortedUnionIntersect (x :: xs, ys, inter, uni + 1)
             | EQUAL => sortedUnionIntersect (xs, ys, inter + 1, uni + 1)

       val maxLen = Vector.foldl (fn ((_, sq), mx) => Int.max (mx, BioSeq.length sq)) 0 seqVec
       val useExactDist = (nSeqs <= 24 andalso maxLen <= 250)
       val kSize = if firstAlpha = BioSeq.Protein then 3 else 5
       val kmerSets = if useExactDist then Vector.fromList []
                      else Vector.map (fn (_, sq) => kmerSet (sq, kSize)) seqVec

       val distMat = Array.array (nSeqs * nSeqs, 0.0)
       val () =
         let
           fun fillI i =
             if i >= nSeqs then ()
             else
               let
                 fun fillJ j =
                   if j >= nSeqs then ()
                   else
                     let
                       val d =
                         if useExactDist then
                           let
                             val (_, sqi) = Vector.sub (seqVec, i)
                             val (_, sqj) = Vector.sub (seqVec, j)
                             val aln = align {mode = Global, matrix = matrix, gaps = gaps,
                                              strategy = ExactDp, limits = limits} (sqi, sqj)
                             val tot = #matches aln + #mismatches aln + #gaps aln
                           in
                             if tot = 0 then 0.0
                             else 1.0 - Real.fromInt (#matches aln) / Real.fromInt tot
                           end
                         else
                           let
                             val (inter, uni) =
                               sortedUnionIntersect (Vector.sub (kmerSets, i), Vector.sub (kmerSets, j), 0, 0)
                           in
                             if uni = 0 then 1.0
                             else 1.0 - Real.fromInt inter / Real.fromInt uni
                           end
                     in
                       Array.update (distMat, i * nSeqs + j, d);
                       Array.update (distMat, j * nSeqs + i, d);
                       fillJ (j + 1)
                     end
               in
                 fillJ (i + 1);
                 fillI (i + 1)
               end
         in
           fillI 0
         end

       (* UPGMA Guide Tree *)
       datatype guide_tree =
           Leaf of int
         | Join of guide_tree * guide_tree

       val active = Array.array (nSeqs, true)
       val trees = Array.tabulate (nSeqs, fn i => Leaf i)
       val sizes = Array.array (nSeqs, 1)

       fun buildTree (rem : int) : guide_tree =
         if rem = 1 then
           let
             fun findRoot i = if Array.sub (active, i) then Array.sub (trees, i) else findRoot (i + 1)
           in findRoot 0 end
         else
           let
             fun findMin (i, bi, bj, bd) =
               if i >= nSeqs then (bi, bj)
               else if not (Array.sub (active, i)) then findMin (i + 1, bi, bj, bd)
               else
                 let
                   fun scanJ (j, cbi, cbj, cbd) =
                     if j >= nSeqs then findMin (i + 1, cbi, cbj, cbd)
                     else if not (Array.sub (active, j)) then scanJ (j + 1, cbi, cbj, cbd)
                     else
                       let val d = Array.sub (distMat, i * nSeqs + j) in
                         if d < cbd then scanJ (j + 1, i, j, d) else scanJ (j + 1, cbi, cbj, cbd)
                       end
                 in
                   scanJ (i + 1, bi, bj, bd)
                 end
             val (ci, cj) = findMin (0, 0, 1, 1.0e30)
             val si = Array.sub (sizes, ci)
             val sj = Array.sub (sizes, cj)
             val sNew = si + sj
             val () = Array.update (trees, ci, Join (Array.sub (trees, ci), Array.sub (trees, cj)))
             val () = Array.update (sizes, ci, sNew)
             val () = Array.update (active, cj, false)
             fun upd k =
               if k >= nSeqs then ()
               else if not (Array.sub (active, k)) orelse k = ci then upd (k + 1)
               else
                 let
                   val dik = Array.sub (distMat, ci * nSeqs + k)
                   val djk = Array.sub (distMat, cj * nSeqs + k)
                   val dNew = (Real.fromInt si * dik + Real.fromInt sj * djk) / Real.fromInt sNew
                 in
                   Array.update (distMat, ci * nSeqs + k, dNew);
                   Array.update (distMat, k * nSeqs + ci, dNew);
                   upd (k + 1)
                 end
           in
             upd 0;
             buildTree (rem - 1)
           end

       val tree = buildTree nSeqs

       (* Profile representation: array of (seqIdx * char array) columns *)
       type profile = {
         indices : int vector,
         cols : char vector vector (* outer: col index 0..width-1; inner: row index 0..nrows-1 *)
       }

       fun leafProfile (idx : int) : profile =
         let
           val (_, sq) = Vector.sub (seqVec, idx)
           val len = BioSeq.length sq
         in
           {
             indices = Vector.fromList [idx],
             cols = Vector.tabulate (len, fn c => Vector.fromList [BioSeq.sub (sq, c)])
           }
         end

       fun isGap c = c = #"-" orelse c = #"."

       fun colPairScore (c1 : char vector, c2 : char vector) : real =
         let
           val n1 = Vector.length c1
           val n2 = Vector.length c2
           fun sum1 (i, acc) =
             if i >= n1 then acc
             else
               let val a = Vector.sub (c1, i) in
                 if isGap a then sum1 (i + 1, acc)
                 else
                   let
                     fun sum2 (j, a2) =
                       if j >= n2 then a2
                       else
                         let val b = Vector.sub (c2, j) in
                           if isGap b then sum2 (j + 1, a2)
                           else sum2 (j + 1, a2 + Real.fromInt (substScore (matrix, a, b)))
                         end
                   in
                     sum1 (i + 1, sum2 (0, acc))
                   end
               end
         in
           sum1 (0, 0.0) / Real.fromInt (n1 * n2)
         end

       fun alignProfiles (p1 : profile, p2 : profile) : profile =
         let
           val cols1 = #cols p1
           val cols2 = #cols p2
           val l1 = Vector.length cols1
           val l2 = Vector.length cols2
           val n1 = Vector.length (#indices p1)
           val n2 = Vector.length (#indices p2)
           val negInfR = ~1.0e30
           val openR = Real.fromInt openCost
           val extR = Real.fromInt extendCost
           val oeR = openR + extR

           val () = checkCellBudget (limits, IntInf.* (IntInf.fromInt (l1 + 1), IntInf.fromInt (l2 + 1)))
           val stride = l2 + 1
           val dirs = Word8Array.array ((l1 + 1) * stride, 0w0)
           val prevH = Array.array (stride, negInfR)
           val currH = Array.array (stride, negInfR)
           val prevE = Array.array (stride, negInfR)
           val currE = Array.array (stride, negInfR)
           val prevF = Array.array (stride, negInfR)
           val currF = Array.array (stride, negInfR)

           (* gap fraction weights for profile columns *)
           fun nonGapFrac (col : char vector) : real =
             let
               val k = Vector.length col
               val ng = Vector.foldl (fn (c, acc) => if isGap c then acc else acc + 1) 0 col
             in Real.fromInt ng / Real.fromInt k end

           val ng1 = Vector.map nonGapFrac cols1
           val ng2 = Vector.map nonGapFrac cols2

           val () =
             let
               fun initJ j =
                 if j > l2 then ()
                 else
                   let val g = if j = 0 then 0.0 else ~(openR + Real.fromInt j * extR)
                       val eb = if j > 1 then 0w4 else 0w0
                   in
                     Array.update (prevH, j, g);
                     Array.update (prevE, j, if j = 0 then negInfR else g);
                     Word8Array.update (dirs, j, if j = 0 then 0w3 else Word8.orb (0w1, eb));
                     initJ (j + 1)
                   end
             in initJ 0 end

           fun runRows (i : int, pH, cH, pE, cE, pF, cF) =
             if i > l1 then ()
             else
               let
                 val col1 = Vector.sub (cols1, i - 1)
                 val w1 = Vector.sub (ng1, i - 1)
                 val rowOff = i * stride
                 val g0 = ~(openR + Real.fromInt i * extR)
                 val fb0 = if i > 1 then 0w8 else 0w0
                 val () = Array.update (cH, 0, g0)
                 val () = Array.update (cE, 0, negInfR)
                 val () = Array.update (cF, 0, g0)
                 val () = Word8Array.update (dirs, rowOff, Word8.orb (0w2, fb0))
                 fun runCols j =
                   if j > l2 then ()
                   else
                     let
                       val col2 = Vector.sub (cols2, j - 1)
                       val w2 = Vector.sub (ng2, j - 1)
                       val eo = Array.sub (cH, j - 1) - oeR * w2
                       val ee = Array.sub (cE, j - 1) - extR * w2
                       val (ev, eb) = if ee >= eo then (ee, 0w4) else (eo, 0w0)
                       val fo = Array.sub (pH, j) - oeR * w1
                       val fe = Array.sub (pF, j) - extR * w1
                       val (fv, fb) = if fe >= fo then (fe, 0w8) else (fo, 0w0)
                       val mv = Array.sub (pH, j - 1) + colPairScore (col1, col2)
                       val (hv, hc) =
                         if mv >= ev andalso mv >= fv then (mv, 0w0)
                         else if ev >= fv then (ev, 0w1)
                         else (fv, 0w2)
                     in
                       Array.update (cH, j, hv);
                       Array.update (cE, j, ev);
                       Array.update (cF, j, fv);
                       Word8Array.update (dirs, rowOff + j, Word8.orb (hc, Word8.orb (eb, fb)));
                       runCols (j + 1)
                     end
               in
                 runCols 1;
                 runRows (i + 1, cH, pH, cE, pE, cF, pF)
               end
           val () = runRows (1, prevH, currH, prevE, currE, prevF, currF)

           val gapVec1 = Vector.tabulate (n1, fn _ => #"-")
           val gapVec2 = Vector.tabulate (n2, fn _ => #"-")
           fun mergeCols (v1 : char vector, v2 : char vector) : char vector =
             Vector.concat [v1, v2]

           fun trace (ri : int, rj : int, st : int, acc : char vector list) : char vector list =
             if ri = 0 andalso rj = 0 then acc
             else
               let
                 val b = Word8Array.sub (dirs, ri * stride + rj)
                 val hc = Word8.andb (b, 0w3)
               in
                 if st = 0 then
                   if hc = 0w0 then
                     trace (ri - 1, rj - 1, 0,
                            mergeCols (Vector.sub (cols1, ri - 1), Vector.sub (cols2, rj - 1)) :: acc)
                   else if hc = 0w1 then trace (ri, rj, 1, acc)
                   else trace (ri, rj, 2, acc)
                 else if st = 1 then
                   let val nst = if Word8.andb (b, 0w4) <> 0w0 then 1 else 0 in
                     trace (ri, rj - 1, nst, mergeCols (gapVec1, Vector.sub (cols2, rj - 1)) :: acc)
                   end
                 else
                   let val nst = if Word8.andb (b, 0w8) <> 0w0 then 2 else 0 in
                     trace (ri - 1, rj, nst, mergeCols (Vector.sub (cols1, ri - 1), gapVec2) :: acc)
                   end
               end
           val mergedCols = trace (l1, l2, 0, [])
         in
           {
             indices = Vector.concat [#indices p1, #indices p2],
             cols = Vector.fromList mergedCols
           }
         end

       fun evalTree (Leaf i) = leafProfile i
         | evalTree (Join (l, r)) = alignProfiles (evalTree l, evalTree r)

       fun profileSpScore (p : profile) : real =
         let
           val cols = #cols p
           val w = Vector.length cols
           val n = Vector.length (#indices p)
           fun colScore c =
             let
               val vec = Vector.sub (cols, c)
               fun loopI (i, acc) =
                 if i >= n then acc
                 else
                   let val a = Vector.sub (vec, i) in
                     if isGap a then loopI (i + 1, acc)
                     else
                       let
                         fun loopJ (j, a2) =
                           if j >= n then a2
                           else
                             let val b = Vector.sub (vec, j) in
                               if isGap b then loopJ (j + 1, a2)
                               else loopJ (j + 1, a2 + Real.fromInt (substScore (matrix, a, b)))
                             end
                       in
                         loopI (i + 1, loopJ (i + 1, acc))
                       end
                   end
             in
               loopI (0, 0.0)
             end
           fun sumCols (c, acc) =
             if c >= w then acc else sumCols (c + 1, acc + colScore c)
           (* gap penalties across rows *)
           fun rowGapPen r =
             let
               fun loop (c, inGap, acc) =
                 if c >= w then acc
                 else if isGap (Vector.sub (Vector.sub (cols, c), r)) then
                   loop (c + 1, true, acc + (if inGap then Real.fromInt extendCost else Real.fromInt (openCost + extendCost)))
                 else
                   loop (c + 1, false, acc)
             in
               loop (0, false, 0.0)
             end
           fun sumGaps (r, acc) =
             if r >= n then acc else sumGaps (r + 1, acc + rowGapPen r)
         in
           sumCols (0, 0.0) - sumGaps (0, 0.0)
         end

       fun splitOneOut (p : profile, leavePos : int) : profile * profile =
         let
           val idxs = #indices p
           val cols = #cols p
           val n = Vector.length idxs
           val w = Vector.length cols
           val leaveIdx = Vector.sub (idxs, leavePos)
           val restIdxs =
             Vector.tabulate (n - 1, fn i => Vector.sub (idxs, if i < leavePos then i else i + 1))

           fun filterCols (c, acc1, acc2) =
             if c >= w then (Vector.fromList (List.rev acc1), Vector.fromList (List.rev acc2))
             else
               let
                 val col = Vector.sub (cols, c)
                 val lc = Vector.sub (col, leavePos)
                 val n1 = if isGap lc then acc1 else Vector.fromList [lc] :: acc1
                 val restCol = Vector.tabulate (n - 1, fn i => Vector.sub (col, if i < leavePos then i else i + 1))
                 val anyNonGap = Vector.exists (fn x => not (isGap x)) restCol
                 val n2 = if anyNonGap then restCol :: acc2 else acc2
               in
                 filterCols (c + 1, n1, n2)
               end
           val (c1, c2) = filterCols (0, [], [])
         in
           ({indices = Vector.fromList [leaveIdx], cols = c1}, {indices = restIdxs, cols = c2})
         end

       fun refine (prof : profile, itersLeft : int) : profile =
         if itersLeft <= 0 then prof
         else
           let
             val n = Vector.length (#indices prof)
             fun pass (pos : int, cur : profile, curScore : real, improved : bool) =
               if pos >= n then (cur, improved)
               else
                 let
                   val (p1, p2) = splitOneOut (cur, pos)
                   val cand = alignProfiles (p1, p2)
                   val candScore = profileSpScore cand
                 in
                   if candScore > curScore + 1.0e~9 then pass (pos + 1, cand, candScore, true)
                   else pass (pos + 1, cur, curScore, improved)
                 end
             val (nextProf, didImprove) = pass (0, prof, profileSpScore prof, false)
           in
             if didImprove then refine (nextProf, itersLeft - 1) else nextProf
           end

       val initProf = evalTree tree
       val finalProf = refine (initProf, refineIters)

       (* Reorder rows back into input sequence order 0 .. nSeqs-1 *)
       val posOfSeq = Array.array (nSeqs, 0)
       val () = Vector.appi (fn (pos, origIdx) => Array.update (posOfSeq, origIdx, pos)) (#indices finalProf)
       val cols = #cols finalProf
       val width = Vector.length cols
       val rows =
         List.tabulate (nSeqs, fn origIdx =>
           let
             val (id, _) = Vector.sub (seqVec, origIdx)
             val rowPos = Array.sub (posOfSeq, origIdx)
             val buf = CharBuf.new width
             fun fill c =
               if c >= width then ()
               else (CharBuf.pushChar (buf, Vector.sub (Vector.sub (cols, c), rowPos)); fill (c + 1))
             val () = fill 0
           in
             {
               id = id,
               description = NONE,
               aligned = BioSeq.fromString firstAlpha (CharBuf.toString buf)
             }
           end)
     in
       BioMsa.fromRows {alphabet = firstAlpha, rows = rows, meta = NONE}
     end)
    handle exn => wrapExn exn
end
