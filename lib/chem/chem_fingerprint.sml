(* Molecular fingerprints, Morgan/ECFP/FCFP circular invariants, MACCS 166 keys,
   RDKit path/atom-pair/torsion descriptors, bitwise similarity, Taylor-Butina
   clustering, and MaxMin diversity picking.

   Implements: CHEM_FINGERPRINT *)
structure ChemFingerprint :> CHEM_FINGERPRINT =
struct
  type bit_vect = {
    numBits : int,
    words : Word32.word vector
  }

  type count_vect = (Word64.word * int) list

  (* ---- 31-bit-safe Word32 bitwise & popcount helpers ---- *)

  val zero32 : Word32.word = Word32.fromInt 0
  val one32 : Word32.word = Word32.fromInt 1
  val allOnes32 : Word32.word = Word32.notb zero32

  val mask55 : Word32.word = 0wx55555555
  val mask33 : Word32.word = 0wx33333333
  val mask0F : Word32.word = 0wx0F0F0F0F
  val mul01  : Word32.word = 0wx01010101

  fun popcount32 (x0 : Word32.word) : int =
    let
      val x1 = Word32.- (x0, Word32.andb (Word32.>> (x0, 0w1), mask55))
      val x2 = Word32.+ (Word32.andb (x1, mask33), Word32.andb (Word32.>> (x1, 0w2), mask33))
      val x3 = Word32.andb (Word32.+ (x2, Word32.>> (x2, 0w4)), mask0F)
    in
      Word32.toInt (Word32.>> (Word32.* (x3, mul01), 0w24))
    end

  fun tailMask32 (nBits : int) : Word32.word =
    let val rem = nBits mod 32
    in
      if rem = 0 then allOnes32
      else Word32.- (Word32.<< (one32, Word.fromInt rem), one32)
    end

  fun maskLastWord (nBits : int, words : Word32.word vector) : Word32.word vector =
    let
      val nw = Vector.length words
    in
      if nw = 0 then words
      else
        let
          val m = tailMask32 nBits
          val lastIdx = nw - 1
        in
          Vector.tabulate (nw, fn i =>
            if i = lastIdx then Word32.andb (Vector.sub (words, i), m)
            else Vector.sub (words, i))
        end
    end

  val maxFpBits : int = 16777216

  fun checkNBits (nBits : int) : unit =
    if nBits <= 0 then
      ChemError.fail (ChemError.Format, "FP-NBITS",
        "fingerprint nBits must be positive, got " ^ Int.toString nBits)
    else if nBits > maxFpBits then
      ChemError.fail (ChemError.LimitExceeded, "FP-NBITS-LIMIT",
        "fingerprint nBits " ^ Int.toString nBits ^ " exceeds limit " ^ Int.toString maxFpBits)
    else ()

  fun wordsForBits (nBits : int) : int =
    (nBits - 1) div 32 + 1

  fun setBitWordArr (arr : Word32.word array, bitIdx : int) : unit =
    let
      val wi = bitIdx div 32
      val bi = Word.fromInt (bitIdx mod 32)
    in
      Array.update (arr, wi, Word32.orb (Array.sub (arr, wi), Word32.<< (one32, bi)))
    end

  fun emptyBitVect (nBits : int) : bit_vect =
    let
      val () = checkNBits nBits
      val nw = wordsForBits nBits
    in
      {numBits = nBits, words = Vector.tabulate (nw, fn _ => zero32)}
    end

  fun fromOnBits (nBits : int, bits : int list) : bit_vect =
    let
      val () = checkNBits nBits
      val nw = wordsForBits nBits
      val arr = Array.array (nw, zero32)
      fun setOne b =
        if b < 0 orelse b >= nBits then
          ChemError.fail (ChemError.Format, "FP-BIT-RANGE",
            "bit index " ^ Int.toString b ^ " out of range 0.." ^ Int.toString (nBits - 1))
        else
          setBitWordArr (arr, b)
      val () = List.app setOne bits
    in
      {numBits = nBits, words = Array.vector arr}
    end

  fun fromWord32Vector (nBits : int, words : Word32.word vector) : bit_vect =
    let
      val () = checkNBits nBits
      val expected = wordsForBits nBits
      val got = Vector.length words
    in
      if got <> expected then
        ChemError.fail (ChemError.Format, "FP-WORD-LEN",
          "expected " ^ Int.toString expected ^ " words for " ^ Int.toString nBits ^ " bits, got " ^ Int.toString got)
      else
        {numBits = nBits, words = maskLastWord (nBits, words)}
    end

  fun toWord32Vector (bv : bit_vect) : Word32.word vector = #words bv
  fun numBits (bv : bit_vect) : int = #numBits bv

  fun popcount (bv : bit_vect) : int =
    let
      val ws = #words bv
      val nw = Vector.length ws
      fun loop (i, acc) =
        if i >= nw then acc
        else loop (i + 1, acc + popcount32 (Vector.sub (ws, i)))
    in
      loop (0, 0)
    end

  fun getBit (bv : bit_vect, idx : int) : bool =
    let val n = #numBits bv
    in
      if idx < 0 orelse idx >= n then
        ChemError.fail (ChemError.Format, "FP-BIT-RANGE",
          "bit index " ^ Int.toString idx ^ " out of range 0.." ^ Int.toString (n - 1))
      else
        let
          val w = Vector.sub (#words bv, idx div 32)
          val bit = Word32.<< (one32, Word.fromInt (idx mod 32))
        in
          Word32.andb (w, bit) <> zero32
        end
    end

  fun onBits (bv : bit_vect) : int list =
    let
      val n = #numBits bv
      val ws = #words bv
      val nw = Vector.length ws
      fun collectWord (wi, w, acc) =
        if w = zero32 then acc
        else
          let
            val base = wi * 32
            fun scanBit (b, acc') =
              if b >= 32 orelse base + b >= n then acc'
              else
                let val bit = Word32.<< (one32, Word.fromInt b)
                in
                  if Word32.andb (w, bit) <> zero32 then scanBit (b + 1, (base + b) :: acc')
                  else scanBit (b + 1, acc')
                end
          in
            scanBit (0, acc)
          end
      fun loop (wi, acc) =
        if wi >= nw then List.rev acc
        else loop (wi + 1, collectWord (wi, Vector.sub (ws, wi), acc))
    in
      loop (0, [])
    end

  fun checkSameSize (a : bit_vect, b : bit_vect) : unit =
    if #numBits a <> #numBits b then
      ChemError.fail (ChemError.Format, "FP-SIZE-MISMATCH",
        "bit-vector length mismatch: " ^ Int.toString (#numBits a)
        ^ " vs " ^ Int.toString (#numBits b))
    else ()

  fun bitAnd (a : bit_vect, b : bit_vect) : bit_vect =
    let
      val () = checkSameSize (a, b)
      val wa = #words a
      val wb = #words b
    in
      {numBits = #numBits a,
       words = Vector.tabulate (Vector.length wa, fn i =>
         Word32.andb (Vector.sub (wa, i), Vector.sub (wb, i)))}
    end

  fun bitOr (a : bit_vect, b : bit_vect) : bit_vect =
    let
      val () = checkSameSize (a, b)
      val wa = #words a
      val wb = #words b
    in
      {numBits = #numBits a,
       words = Vector.tabulate (Vector.length wa, fn i =>
         Word32.orb (Vector.sub (wa, i), Vector.sub (wb, i)))}
    end

  fun bitXor (a : bit_vect, b : bit_vect) : bit_vect =
    let
      val () = checkSameSize (a, b)
      val wa = #words a
      val wb = #words b
    in
      {numBits = #numBits a,
       words = Vector.tabulate (Vector.length wa, fn i =>
         Word32.xorb (Vector.sub (wa, i), Vector.sub (wb, i)))}
    end

  fun foldCountVect (nBits : int) (cv : count_vect) : bit_vect =
    let
      val () = checkNBits nBits
      val nw = wordsForBits nBits
      val arr = Array.array (nw, zero32)
      val nb64 = Word64.fromInt nBits
      val () =
        List.app (fn (h, c) =>
          if c > 0 then
            let
              val bitIdx = Word64.toInt (Word64.mod (h, nb64))
            in
              setBitWordArr (arr, bitIdx)
            end
          else ()) cv
    in
      {numBits = nBits, words = Array.vector arr}
    end

  fun countTotal (cv : count_vect) : int =
    List.foldl (fn ((_, c), acc) => acc + c) 0 cv

  fun normalizeCountVect (cv : count_vect) : (Word64.word * real) list =
    let
      fun checkFast ([], _) = true
        | checkFast ((h, c) :: rest, prevOpt) =
            if c < 0 then
              ChemError.fail (ChemError.Format, "FP-COUNT-NEG",
                "count_vect contains negative count " ^ Int.toString c)
            else if c = 0 then false
            else
              case prevOpt of
                NONE => checkFast (rest, SOME h)
              | SOME p =>
                  if Word64.< (p, h) then checkFast (rest, SOME h)
                  else false
    in
      if checkFast (cv, NONE) then
        List.map (fn (h, c) => (h, Real.fromInt c)) cv
      else
        let
          val () =
            List.app (fn (_, c) =>
              if c < 0 then
                ChemError.fail (ChemError.Format, "FP-COUNT-NEG",
                  "count_vect contains negative count " ^ Int.toString c)
              else ()) cv
          val nonZero = List.filter (fn (_, c) => c > 0) cv
          val sorted =
            ListSort.sort (fn ((h1, _), (h2, _)) => Word64.compare (h1, h2)) nonZero
          fun merge ([], acc) = List.rev acc
            | merge ((h, c) :: rest, []) = merge (rest, [(h, Real.fromInt c)])
            | merge ((h, c) :: rest, (ph, pc) :: accRest) =
                if h = ph then merge (rest, (ph, pc + Real.fromInt c) :: accRest)
                else merge (rest, (h, Real.fromInt c) :: (ph, pc) :: accRest)
        in
          merge (sorted, [])
        end
    end

  fun countTanimoto (a0 : count_vect, b0 : count_vect) : real =
    let
      val a = normalizeCountVect a0
      val b = normalizeCountVect b0
      fun loop ([], [], inter, uni) = (inter, uni)
        | loop ((_, ca) :: xs, [], inter, uni) = loop (xs, [], inter, uni + ca)
        | loop ([], (_, cb) :: ys, inter, uni) = loop ([], ys, inter, uni + cb)
        | loop ((ha, ca) :: xs, (hb, cb) :: ys, inter, uni) =
            case Word64.compare (ha, hb) of
              LESS => loop (xs, (hb, cb) :: ys, inter, uni + ca)
            | GREATER => loop ((ha, ca) :: xs, ys, inter, uni + cb)
            | EQUAL => loop (xs, ys, inter + Real.min (ca, cb), uni + Real.max (ca, cb))
      val (inter, uni) = loop (a, b, 0.0, 0.0)
    in
      if uni <= 0.0 then 1.0
      else inter / uni
    end

  fun countDice (a0 : count_vect, b0 : count_vect) : real =
    let
      val a = normalizeCountVect a0
      val b = normalizeCountVect b0
      fun loop ([], [], inter, sumA, sumB) = (inter, sumA, sumB)
        | loop ((_, ca) :: xs, [], inter, sumA, sumB) = loop (xs, [], inter, sumA + ca, sumB)
        | loop ([], (_, cb) :: ys, inter, sumA, sumB) = loop ([], ys, inter, sumA, sumB + cb)
        | loop ((ha, ca) :: xs, (hb, cb) :: ys, inter, sumA, sumB) =
            case Word64.compare (ha, hb) of
              LESS => loop (xs, (hb, cb) :: ys, inter, sumA + ca, sumB)
            | GREATER => loop ((ha, ca) :: xs, ys, inter, sumA, sumB + cb)
            | EQUAL => loop (xs, ys, inter + Real.min (ca, cb), sumA + ca, sumB + cb)
      val (inter, sumA, sumB) = loop (a, b, 0.0, 0.0, 0.0)
      val tot = sumA + sumB
    in
      if tot <= 0.0 then 0.0
      else (2.0 * inter) / tot
    end

  (* ---- Similarity, Clustering & MaxMin Picking ---- *)

  fun countsPair (a : bit_vect, b : bit_vect) : int * int * int =
    let
      val () = checkSameSize (a, b)
      val wa = #words a
      val wb = #words b
      val nw = Vector.length wa
      fun loop (i, cAnd, cA, cB) =
        if i >= nw then (cAnd, cA, cB)
        else
          let
            val w1 = Vector.sub (wa, i)
            val w2 = Vector.sub (wb, i)
            val wAnd = Word32.andb (w1, w2)
          in
            loop (i + 1,
                  cAnd + popcount32 wAnd,
                  cA + popcount32 w1,
                  cB + popcount32 w2)
          end
    in
      loop (0, 0, 0, 0)
    end

  fun tanimoto (a : bit_vect, b : bit_vect) : real =
    let
      val (cAnd, cA, cB) = countsPair (a, b)
      val cOr = cA + cB - cAnd
    in
      if cOr = 0 then 1.0
      else Real.fromInt cAnd / Real.fromInt cOr
    end

  fun dice (a : bit_vect, b : bit_vect) : real =
    let
      val (cAnd, cA, cB) = countsPair (a, b)
      val tot = cA + cB
    in
      if tot = 0 then 0.0
      else (2.0 * Real.fromInt cAnd) / Real.fromInt tot
    end

  fun cosine (a : bit_vect, b : bit_vect) : real =
    let
      val (cAnd, cA, cB) = countsPair (a, b)
    in
      if cA = 0 orelse cB = 0 then 0.0
      else Real.fromInt cAnd / Math.sqrt (Real.fromInt cA * Real.fromInt cB)
    end

  fun tversky {alpha : real, beta : real} (a : bit_vect, b : bit_vect) : real =
    let
      val () =
        if not (Real.isFinite alpha) orelse alpha < 0.0 then
          ChemError.fail (ChemError.Format, "FP-TVERSKY-ALPHA", "alpha must be finite and >= 0")
        else if not (Real.isFinite beta) orelse beta < 0.0 then
          ChemError.fail (ChemError.Format, "FP-TVERSKY-BETA", "beta must be finite and >= 0")
        else ()
      val (cAnd, cA, cB) = countsPair (a, b)
    in
      if cA = 0 andalso cB = 0 then 1.0
      else
        let
          val aOnly = Real.fromInt (cA - cAnd)
          val bOnly = Real.fromInt (cB - cAnd)
          val c = Real.fromInt cAnd
          val denom = c + alpha * aOnly + beta * bOnly
        in
          if denom <= 0.0 then 0.0 else c / denom
        end
    end

  fun andPopcount (wa : Word32.word vector, wb : Word32.word vector) : int =
    let
      val nw = Vector.length wa
      fun loop (i, cAnd) =
        if i >= nw then cAnd
        else loop (i + 1, cAnd + popcount32 (Word32.andb (Vector.sub (wa, i), Vector.sub (wb, i))))
    in
      loop (0, 0)
    end

  fun tanimotoWithPops (wa : Word32.word vector, cA : int, wb : Word32.word vector, cB : int) : real =
    let
      val cAnd = andPopcount (wa, wb)
      val cOr = cA + cB - cAnd
    in
      if cOr = 0 then 1.0
      else Real.fromInt cAnd / Real.fromInt cOr
    end

  fun bulkTanimoto (query : bit_vect, targets : bit_vect vector) : real vector =
    let
      val n = Vector.length targets
      val qPop = popcount query
      val qWords = #words query
    in
      Vector.tabulate (n, fn i =>
        let
          val tgt = Vector.sub (targets, i)
          val () = checkSameSize (query, tgt)
        in
          tanimotoWithPops (qWords, qPop, #words tgt, popcount tgt)
        end)
    end

  fun validateFpVector (fps : bit_vect vector) : unit =
    let
      val n = Vector.length fps
    in
      if n <= 1 then ()
      else
        let
          val nb = numBits (Vector.sub (fps, 0))
          fun chk i =
            if i >= n then ()
            else if numBits (Vector.sub (fps, i)) <> nb then
              ChemError.fail (ChemError.Format, "FP-SIZE-MISMATCH",
                "all fingerprints in vector must have equal bit length")
            else chk (i + 1)
        in
          chk 1
        end
    end

  fun butinaCluster {cutoff : real} (fps : bit_vect vector) : int list list =
    let
      val () =
        if not (Real.isFinite cutoff) orelse cutoff < 0.0 orelse cutoff > 1.0 then
          ChemError.fail (ChemError.Format, "FP-BUTINA-CUTOFF",
            "Butina cutoff must be finite and in [0.0, 1.0]")
        else ()
      val () = validateFpVector fps
      val n = Vector.length fps
    in
      if n = 0 then []
      else
        let
          val pops = Vector.tabulate (n, fn i => popcount (Vector.sub (fps, i)))
          val wordsVec = Vector.tabulate (n, fn i => #words (Vector.sub (fps, i)))
          val nbrsArr = Array.array (n, [] : int list)
          val degArr = Array.array (n, 0)
          fun buildI i =
            if i >= n then ()
            else
              let
                val wI = Vector.sub (wordsVec, i)
                val pI = Vector.sub (pops, i)
                fun buildJ j =
                  if j >= n then ()
                  else
                    let
                      val d = 1.0 - tanimotoWithPops (wI, pI, Vector.sub (wordsVec, j), Vector.sub (pops, j))
                    in
                      if d <= cutoff then
                        (Array.update (nbrsArr, i, j :: Array.sub (nbrsArr, i));
                         Array.update (degArr, i, Array.sub (degArr, i) + 1);
                         Array.update (nbrsArr, j, i :: Array.sub (nbrsArr, j));
                         Array.update (degArr, j, Array.sub (degArr, j) + 1))
                      else ();
                      buildJ (j + 1)
                    end
              in
                buildJ (i + 1);
                buildI (i + 1)
              end
          val () = buildI 0

          val candidates =
            ListSort.sort (fn (i, j) =>
              case Int.compare (Array.sub (degArr, j), Array.sub (degArr, i)) of
                EQUAL => Int.compare (i, j)
              | ord => ord) (List.tabulate (n, fn i => i))

          val claimed = Array.array (n, false)
          fun clusterLoop ([], acc) = acc
            | clusterLoop (leader :: rest, acc) =
                if Array.sub (claimed, leader) then clusterLoop (rest, acc)
                else
                  let
                    val () = Array.update (claimed, leader, true)
                    val rawNbrs = ListSort.sort Int.compare (Array.sub (nbrsArr, leader))
                    fun takeUnclaimed ([], mAcc, cnt) = (List.rev mAcc, cnt)
                      | takeUnclaimed (u :: us, mAcc, cnt) =
                          if Array.sub (claimed, u) then takeUnclaimed (us, mAcc, cnt)
                          else (Array.update (claimed, u, true); takeUnclaimed (us, u :: mAcc, cnt + 1))
                    val (members, mCnt) = takeUnclaimed (rawNbrs, [], 1)
                  in
                    clusterLoop (rest, (mCnt, leader :: members) :: acc)
                  end
          val rawClusters = clusterLoop (candidates, [])
          val sortedClusters =
            ListSort.sort (fn ((len1, c1), (len2, c2)) =>
              case Int.compare (len2, len1) of
                EQUAL => Int.compare (List.hd c1, List.hd c2)
              | ord => ord) rawClusters
        in
          List.map #2 sortedClusters
        end
    end

  fun maxMinPick {count : int, seed : Word64.word} (fps : bit_vect vector) : int list =
    let
      val () =
        if count < 0 then
          ChemError.fail (ChemError.Format, "FP-MAXMIN-COUNT",
            "MaxMin pick count must be non-negative")
        else ()
      val () = validateFpVector fps
      val n = Vector.length fps
      val k = Int.min (count, n)
    in
      if k = 0 then []
      else
        let
          val pops = Vector.tabulate (n, fn i => popcount (Vector.sub (fps, i)))
          val wordsVec = Vector.tabulate (n, fn i => #words (Vector.sub (fps, i)))
          val rng = Random.fromSeed seed
          val (first, _) = Random.int (0, n - 1) rng
          val picked = Array.array (n, false)
          val () = Array.update (picked, first, true)
          val w0 = Vector.sub (wordsVec, first)
          val p0 = Vector.sub (pops, first)
          val minDist = Array.tabulate (n, fn i =>
            if i = first then ~1.0
            else 1.0 - tanimotoWithPops (w0, p0, Vector.sub (wordsVec, i), Vector.sub (pops, i)))

          fun step (rem, acc) =
            if rem <= 0 then List.rev acc
            else
              let
                fun findBest (i, bestIdx, bestD) =
                  if i >= n then bestIdx
                  else if Array.sub (picked, i) then findBest (i + 1, bestIdx, bestD)
                  else
                    let val d = Array.sub (minDist, i)
                    in
                      if bestIdx < 0 orelse d > bestD then findBest (i + 1, i, d)
                      else findBest (i + 1, bestIdx, bestD)
                    end
                val nextIdx = findBest (0, ~1, ~1.0)
              in
                if nextIdx < 0 then List.rev acc
                else
                  let
                    val () = Array.update (picked, nextIdx, true)
                    val wNext = Vector.sub (wordsVec, nextIdx)
                    val pNext = Vector.sub (pops, nextIdx)
                    fun updateD j =
                      if j >= n then ()
                      else if Array.sub (picked, j) then updateD (j + 1)
                      else
                        let
                          val d = 1.0 - tanimotoWithPops (wNext, pNext, Vector.sub (wordsVec, j), Vector.sub (pops, j))
                        in
                          if d < Array.sub (minDist, j) then Array.update (minDist, j, d)
                          else ();
                          updateD (j + 1)
                        end
                    val () = updateD 0
                  in
                    step (rem - 1, nextIdx :: acc)
                  end
              end
        in
          step (k - 1, [first])
        end
    end

  (* ---- Shared Molecule Preparation & XXH64 Hashing Helpers ---- *)

  fun ensureSanitized (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions mol

  fun getRingInfo (mol : ChemMol.t) : ChemMol.ring_info =
    case ChemMol.ringInfo mol of
      SOME ri => ri
    | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol

  fun hashWords64 (seed : Word64.word, ws : Word64.word list) : Word64.word =
    let
      val len = List.length ws
      val arr = Word8Array.array (len * 8, 0w0)
      fun writeOne (idx, w) =
        let
          val off = idx * 8
          fun wb (k, sh) =
            Word8Array.update (arr, off + k,
              Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, sh), 0wxFF))))
        in
          wb (0, 0w0); wb (1, 0w8); wb (2, 0w16); wb (3, 0w24);
          wb (4, 0w32); wb (5, 0w40); wb (6, 0w48); wb (7, 0w56)
        end
      fun loop (_, []) = ()
        | loop (i, x :: xs) = (writeOne (i, x); loop (i + 1, xs))
      val () = loop (0, ws)
    in
      Xxh64.hash (seed, Word8Array.vector arr)
    end

  fun hashInts (seed : Word64.word, xs : int list) : Word64.word =
    hashWords64 (seed, List.map Word64.fromInt xs)

  fun bondOrderCode (ord : ChemMol.bond_order, isArom : bool) : int =
    if isArom then 4
    else
      case ord of
        ChemMol.Single => 1
      | ChemMol.Double => 2
      | ChemMol.Triple => 3
      | ChemMol.Aromatic => 4
      | ChemMol.Quadruple => 5
      | ChemMol.Dative => 6
      | ChemMol.Hydrogen => 7
      | ChemMol.BondAny => 8

  fun heavyGraphInfo (mol : ChemMol.t) : {
    isActive : bool vector,
    activeAtoms : int list,
    heavyNbrs : (int * int) list vector
  } =
    let
      val n = ChemMol.atomCount mol
      val hasAnyHeavy =
        let
          fun loop a =
            if a >= n then false
            else if #atomicNum (ChemMol.atom (mol, a)) <> 1 then true
            else loop (a + 1)
        in
          loop 0
        end
      val isActive =
        Vector.tabulate (n, fn a =>
          let val at = ChemMol.atom (mol, a)
          in
            if not hasAnyHeavy then true
            else if #atomicNum at <> 1 then true
            else if isSome (#isotope at) then true
            else ChemMol.degree (mol, a) <> 1
          end)
      val activeAtoms =
        let
          fun lp (a, acc) =
            if a < 0 then acc
            else if Vector.sub (isActive, a) then lp (a - 1, a :: acc)
            else lp (a - 1, acc)
        in
          lp (n - 1, [])
        end
      val heavyNbrs =
        Vector.tabulate (n, fn a =>
          if not (Vector.sub (isActive, a)) then []
          else List.filter (fn (nb, _) => Vector.sub (isActive, nb)) (ChemMol.neighbors (mol, a)))
    in
      {isActive = isActive, activeAtoms = activeAtoms, heavyNbrs = heavyNbrs}
    end

  (* ---- Morgan / ECFP / FCFP ---- *)

  fun stereoCode (st : ChemMol.atom_stereo, cipOpt : ChemMol.cip_label option) : int =
    case cipOpt of
      SOME ChemMol.CipR => 1
    | SOME ChemMol.CipS => 2
    | SOME ChemMol.CipLowerR => 3
    | SOME ChemMol.CipLowerS => 4
    | _ =>
        (case st of
           ChemMol.TetraCW => 5
         | ChemMol.TetraCCW => 6
         | _ => 0)

  fun pharmacophoreMask (mol : ChemMol.t, a : int, heavyNbrs : (int * int) list vector) : int =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val q = #formalCharge at
      val arom = #aromatic at
      val totH = ChemMol.totalHydrogens (mol, a)
      val nbrs = Vector.sub (heavyNbrs, a)

      fun isCarbonylCarbon c =
        let val cat = ChemMol.atom (mol, c)
        in
          #atomicNum cat = 6 andalso
          List.exists (fn (n2, b2) =>
            let
              val at2 = ChemMol.atom (mol, n2)
              val bd2 = ChemMol.bond (mol, b2)
            in
              (#atomicNum at2 = 8 orelse #atomicNum at2 = 16)
              andalso #order bd2 = ChemMol.Double
            end) (Vector.sub (heavyNbrs, c))
        end

      fun isSulfonylSulfur s =
        let val sat = ChemMol.atom (mol, s)
        in
          #atomicNum sat = 16 andalso
          List.exists (fn (n2, b2) =>
            #atomicNum (ChemMol.atom (mol, n2)) = 8
            andalso #order (ChemMol.bond (mol, b2)) = ChemMol.Double)
            (Vector.sub (heavyNbrs, s))
        end

      fun isPhosphorylP p =
        let val pat = ChemMol.atom (mol, p)
        in
          #atomicNum pat = 15 andalso
          List.exists (fn (n2, b2) =>
            #atomicNum (ChemMol.atom (mol, n2)) = 8
            andalso #order (ChemMol.bond (mol, b2)) = ChemMol.Double)
            (Vector.sub (heavyNbrs, p))
        end

      val hasEwgNbr =
        List.exists (fn (nb, _) =>
          isCarbonylCarbon nb orelse isSulfonylSulfur nb orelse isPhosphorylP nb) nbrs

      val hasTripleNbr =
        List.exists (fn (_, b) => #order (ChemMol.bond (mol, b)) = ChemMol.Triple) nbrs

      val isDonor =
        (z = 7 orelse z = 8 orelse z = 16) andalso totH > 0 andalso q >= 0

      val isAcceptor =
        if q > 0 then false
        else if z = 8 then not arom orelse q < 0
        else if z = 7 then
          if arom then totH = 0
          else not hasEwgNbr andalso not hasTripleNbr
        else if z = 16 then q < 0
        else false

      val isAcidic =
        q < 0
        orelse (z = 8 andalso totH > 0 andalso hasEwgNbr)

      val isBasic =
        q > 0
        orelse (z = 7 andalso q = 0 andalso not arom andalso not hasEwgNbr andalso not hasTripleNbr)

      val isAromatic = arom
      val isHalogen = z = 9 orelse z = 17 orelse z = 35 orelse z = 53

      val m0 = if isDonor then 1 else 0
      val m1 = if isAcceptor then m0 + 2 else m0
      val m2 = if isAcidic then m1 + 4 else m1
      val m3 = if isBasic then m2 + 8 else m2
      val m4 = if isAromatic then m3 + 16 else m3
      val m5 = if isHalogen then m4 + 32 else m4
    in
      m5
    end

  val seedEcfp : Word64.word = 0wx517CC1B727220A95
  val seedFcfp : Word64.word = 0wx9E3779B97F4A7C15
  val seedIter : Word64.word = 0wxC2B2AE3D27D4EB4F
  val seedPath : Word64.word = 0wx27D4EB2F165667C5
  val seedAp   : Word64.word = 0wx85EBCA77C2B2AE63
  val seedTor  : Word64.word = 0wx165667B19E3779F9

  fun morganCore {
        radius : int,
        useChirality : bool,
        useBondTypes : bool,
        featureMode : bool
      } (mol0 : ChemMol.t) : (Word64.word * int * int) list =
    let
      val () =
        if radius < 0 then
          ChemError.fail (ChemError.Format, "FP-MORGAN-RADIUS",
            "Morgan radius must be >= 0, got " ^ Int.toString radius)
        else ()
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
    in
      if n = 0 then []
      else
        let
          val ri = getRingInfo mol
          val {isActive, activeAtoms, heavyNbrs} = heavyGraphInfo mol
          val seed0 : Word64.word =
            if featureMode then seedFcfp
            else seedEcfp

          fun twoValence a =
            List.foldl (fn ((_, b), acc) =>
              let val bd = ChemMol.bond (mol, b)
              in
                acc + (case #order bd of
                         ChemMol.Single => 2
                       | ChemMol.Double => 4
                       | ChemMol.Triple => 6
                       | ChemMol.Aromatic => 3
                       | ChemMol.Quadruple => 8
                       | _ => 2)
              end) 0 (Vector.sub (heavyNbrs, a))

          val initInv = Array.tabulate (n, fn a =>
            if not (Vector.sub (isActive, a)) then 0w0
            else if featureMode then
              let
                val mask = pharmacophoreMask (mol, a, heavyNbrs)
                val st = if useChirality then stereoCode (#stereo (ChemMol.atom (mol, a)), #cip (ChemMol.atom (mol, a))) else 0
              in
                hashInts (seed0, [mask, st])
              end
            else
              let
                val at = ChemMol.atom (mol, a)
                val hDeg = List.length (Vector.sub (heavyNbrs, a))
                val val2 = twoValence a
                val q = #formalCharge at
                val totH = ChemMol.totalHydrogens (mol, a)
                val inR = if Vector.sub (#atomRingMembership ri, a) then 1 else 0
                val iso = case #isotope at of SOME m => m | NONE => 0
                val st = if useChirality then stereoCode (#stereo at, #cip at) else 0
              in
                hashInts (seed0, [#atomicNum at, hDeg, val2, q, totH, inR, iso, st])
              end)

          val envBonds = Array.tabulate (n, fn _ => IntSet.empty)

          (* Hash-bucket set of sorted bond lists for O(1) amortized exact deduplication *)
          val numBuckets =
            let
              fun pow2 p = if p >= n * 4 orelse p >= 65536 then p else pow2 (p * 2)
            in
              pow2 64
            end
          val bucketMask = Word64.fromInt (numBuckets - 1)
          val seenBuckets = Array.array (numBuckets, [] : (Word64.word * int list) list)

          fun sameBondSet ([], []) = true
            | sameBondSet (x :: xs, y :: ys) = x = y andalso sameBondSet (xs, ys)
            | sameBondSet _ = false

          fun hashBondList (bl : int list) : Word64.word =
            List.foldl (fn (b, h) =>
              Word64.* (Word64.xorb (h, Word64.fromInt b + 0wx9E3779B97F4A7C15), 0wxBF58476D1CE4E5B9))
              0wx517CC1B727220A95 bl

          fun insertSeenBondList (bl : int list) : bool =
            let
              val bh = hashBondList bl
              val bi = Word64.toInt (Word64.andb (bh, bucketMask))
              val bucket = Array.sub (seenBuckets, bi)
              val exists = List.exists (fn (h0, prev) => h0 = bh andalso sameBondSet (bl, prev)) bucket
            in
              if exists then false
              else (Array.update (seenBuckets, bi, (bh, bl) :: bucket); true)
            end

          val featuresRev : (Word64.word * int * int) list ref = ref []
          val () =
            List.app (fn a =>
              featuresRev := (Array.sub (initInv, a), a, 0) :: !featuresRev) activeAtoms

          fun stepRadius (r : int, curInv : Word64.word array, curEnv : IntSet.set array) : unit =
            if r > radius then ()
            else
              let
                val nextInv = Array.array (n, 0w0)
                val nextEnv = Array.array (n, IntSet.empty)
                val candidates = ref ([] : (Word64.word * int * int list) list)
                val () =
                  List.app (fn a =>
                    let
                      val nbrPairs =
                        List.map (fn (nb, b) =>
                          let
                            val bd = ChemMol.bond (mol, b)
                            val bTag =
                              if useBondTypes then
                                Word64.fromInt (bondOrderCode (#order bd, #aromatic bd))
                              else 0w1
                          in
                            (bTag, Array.sub (curInv, nb), b, nb)
                          end) (Vector.sub (heavyNbrs, a))
                      val sortedPairs =
                        ListSort.sort (fn ((bt1, h1, _, _), (bt2, h2, _, _)) =>
                          case Word64.compare (bt1, bt2) of
                            EQUAL => Word64.compare (h1, h2)
                          | ord => ord) nbrPairs
                      val wordSeq =
                        Word64.fromInt r :: Array.sub (curInv, a) ::
                        List.foldr (fn ((bt, h, _, _), acc) => bt :: h :: acc) [] sortedPairs
                      val nh = hashWords64 (seedIter, wordSeq)
                      val unionEnv =
                        List.foldl (fn ((_, _, b, nb), acc) =>
                          IntSet.union (IntSet.add (acc, b), Array.sub (curEnv, nb)))
                          (Array.sub (curEnv, a)) nbrPairs
                    in
                      Array.update (nextInv, a, nh);
                      Array.update (nextEnv, a, unionEnv);
                      if IntSet.size unionEnv > IntSet.size (Array.sub (curEnv, a)) then
                        candidates := (nh, a, IntSet.toList unionEnv) :: !candidates
                      else ()
                    end) activeAtoms
              in
                if List.null (!candidates) then ()
                else
                  let
                    val sortedCands =
                      ListSort.sort (fn ((h1, a1, _), (h2, a2, _)) =>
                        case Word64.compare (h1, h2) of
                          EQUAL => Int.compare (a1, a2)
                        | ord => ord) (!candidates)
                    val () =
                      List.app (fn (h, a, bl) =>
                        if insertSeenBondList bl then
                          featuresRev := (h, a, r) :: !featuresRev
                        else ()) sortedCands
                  in
                    stepRadius (r + 1, nextInv, nextEnv)
                  end
              end

          val () = stepRadius (1, initInv, envBonds)
        in
          List.rev (!featuresRev)
        end
    end

  fun morganWithBitInfo {
        radius : int,
        nBits : int,
        useChirality : bool,
        useBondTypes : bool,
        featureMode : bool
      } (mol : ChemMol.t) : {fp : bit_vect, bitInfo : (int * (int * int) list) list} =
    let
      val () = checkNBits nBits
      val feats = morganCore {
        radius = radius,
        useChirality = useChirality,
        useBondTypes = useBondTypes,
        featureMode = featureMode
      } mol
      val nb64 = Word64.fromInt nBits
      val mapped =
        List.map (fn (h, center, rad) =>
          (Word64.toInt (Word64.mod (h, nb64)), (center, rad))) feats
      val sorted =
        ListSort.sort (fn ((b1, (c1, r1)), (b2, (c2, r2))) =>
          case Int.compare (b1, b2) of
            EQUAL =>
              (case Int.compare (r1, r2) of
                 EQUAL => Int.compare (c1, c2)
               | ord => ord)
          | ord => ord) mapped

      fun group ([], []) = []
        | group ([], (pb, pinfos) :: accRest) = List.rev ((pb, List.rev pinfos) :: accRest)
        | group ((b, info) :: rest, []) = group (rest, [(b, [info])])
        | group ((b, info) :: rest, (pb, pinfos) :: accRest) =
            if b = pb then
              let
                val pinfos' =
                  if List.exists (fn x => x = info) pinfos then pinfos
                  else info :: pinfos
              in
                group (rest, (pb, pinfos') :: accRest)
              end
            else
              group (rest, (b, [info]) :: (pb, List.rev pinfos) :: accRest)

      val grouped = group (sorted, [])
      val bits = List.map #1 grouped
    in
      {fp = fromOnBits (nBits, bits), bitInfo = grouped}
    end

  fun morgan cfg (mol : ChemMol.t) : bit_vect =
    #fp (morganWithBitInfo cfg mol)

  fun morganCount {
        radius : int,
        useChirality : bool,
        useBondTypes : bool,
        featureMode : bool
      } (mol : ChemMol.t) : count_vect =
    let
      val feats = morganCore {
        radius = radius,
        useChirality = useChirality,
        useBondTypes = useBondTypes,
        featureMode = featureMode
      } mol
      val sorted = ListSort.sort (fn ((h1, _, _), (h2, _, _)) => Word64.compare (h1, h2)) feats
      fun agg ([], acc) = List.rev acc
        | agg ((h, _, _) :: rest, []) = agg (rest, [(h, 1)])
        | agg ((h, _, _) :: rest, (ph, pc) :: accRest) =
            if h = ph then agg (rest, (ph, pc + 1) :: accRest)
            else agg (rest, (h, 1) :: (ph, pc) :: accRest)
    in
      agg (sorted, [])
    end

  (* ---- MACCS 166 Structural Keys ---- *)

  datatype maccs_rule =
      MaccsNone
    | MaccsSmarts of ChemSmarts.pattern * int
    | MaccsAromRingsGt1
    | MaccsFragsGt1

  val maccsRaw : (int * string * int) list = [
    (2, "[#104]", 0),
    (3, "[#32,#33,#34,#50,#51,#52,#82,#83,#84]", 0),
    (4, "[Ac,Th,Pa,U,Np,Pu,Am,Cm,Bk,Cf,Es,Fm,Md,No,Lr]", 0),
    (5, "[Sc,Ti,Y,Zr,Hf]", 0),
    (6, "[La,Ce,Pr,Nd,Pm,Sm,Eu,Gd,Tb,Dy,Ho,Er,Tm,Yb,Lu]", 0),
    (7, "[V,Cr,Mn,Nb,Mo,Tc,Ta,W,Re]", 0),
    (8, "[!#6;!#1]1~*~*~*~1", 0),
    (9, "[Fe,Co,Ni,Ru,Rh,Pd,Os,Ir,Pt]", 0),
    (10, "[Be,Mg,Ca,Sr,Ba,Ra]", 0),
    (11, "*1~*~*~*~1", 0),
    (12, "[Cu,Zn,Ag,Cd,Au,Hg]", 0),
    (13, "[#8]~[#7](~[#6])~[#6]", 0),
    (14, "[#16]-[#16]", 0),
    (15, "[#8]~[#6](~[#8])~[#8]", 0),
    (16, "[!#6;!#1]1~*~*~1", 0),
    (17, "[#6]#[#6]", 0),
    (18, "[#5,#13,#31,#49,#81]", 0),
    (19, "*1~*~*~*~*~*~*~1", 0),
    (20, "[#14]", 0),
    (21, "[#6]=[#6](~[!#6;!#1])~[!#6;!#1]", 0),
    (22, "*1~*~*~1", 0),
    (23, "[#7]~[#6](~[#8])~[#8]", 0),
    (24, "[#7]-[#8]", 0),
    (25, "[#7]~[#6](~[#7])~[#7]", 0),
    (26, "[#6]=;@[#6](@*)@*", 0),
    (27, "[I]", 0),
    (28, "[!#6;!#1]~[CH2]~[!#6;!#1]", 0),
    (29, "[#15]", 0),
    (30, "[#6]~[!#6;!#1](~[#6])(~[#6])~*", 0),
    (31, "[!#6;!#1]~[F,Cl,Br,I]", 0),
    (32, "[#6]~[#16]~[#7]", 0),
    (33, "[#7]~[#16]", 0),
    (34, "[CH2]=*", 0),
    (35, "[Li,Na,K,Rb,Cs,Fr]", 0),
    (36, "[#16R]", 0),
    (37, "[#7]~[#6](~[#8])~[#7]", 0),
    (38, "[#7]~[#6](~[#6])~[#7]", 0),
    (39, "[#8]~[#16](~[#8])~[#8]", 0),
    (40, "[#16]-[#8]", 0),
    (41, "[#6]#[#7]", 0),
    (42, "F", 0),
    (43, "[!#6;!#1;!H0]~*~[!#6;!#1;!H0]", 0),
    (44, "[!#1;!#6;!#7;!#8;!#9;!#14;!#15;!#16;!#17;!#35;!#53]", 0),
    (45, "[#6]=[#6]~[#7]", 0),
    (46, "Br", 0),
    (47, "[#16]~*~[#7]", 0),
    (48, "[#8]~[!#6;!#1](~[#8])(~[#8])", 0),
    (49, "[!+0]", 0),
    (50, "[#6]=[#6](~[#6])~[#6]", 0),
    (51, "[#6]~[#16]~[#8]", 0),
    (52, "[#7]~[#7]", 0),
    (53, "[!#6;!#1;!H0]~*~*~*~[!#6;!#1;!H0]", 0),
    (54, "[!#6;!#1;!H0]~*~*~[!#6;!#1;!H0]", 0),
    (55, "[#8]~[#16]~[#8]", 0),
    (56, "[#8]~[#7](~[#8])~[#6]", 0),
    (57, "[#8R]", 0),
    (58, "[!#6;!#1]~[#16]~[!#6;!#1]", 0),
    (59, "[#16]!:*:*", 0),
    (60, "[#16]=[#8]", 0),
    (61, "*~[#16](~*)~*", 0),
    (62, "*@*!@*@*", 0),
    (63, "[#7]=[#8]", 0),
    (64, "*@*!@[#16]", 0),
    (65, "c:n", 0),
    (66, "[#6]~[#6](~[#6])(~[#6])~*", 0),
    (67, "[!#6;!#1]~[#16]", 0),
    (68, "[!#6;!#1;!H0]~[!#6;!#1;!H0]", 0),
    (69, "[!#6;!#1]~[!#6;!#1;!H0]", 0),
    (70, "[!#6;!#1]~[#7]~[!#6;!#1]", 0),
    (71, "[#7]~[#8]", 0),
    (72, "[#8]~*~*~[#8]", 0),
    (73, "[#16]=*", 0),
    (74, "[CH3]~*~[CH3]", 0),
    (75, "*!@[#7]@*", 0),
    (76, "[#6]=[#6](~*)~*", 0),
    (77, "[#7]~*~[#7]", 0),
    (78, "[#6]=[#7]", 0),
    (79, "[#7]~*~*~[#7]", 0),
    (80, "[#7]~*~*~*~[#7]", 0),
    (81, "[#16]~*(~*)~*", 0),
    (82, "*~[CH2]~[!#6;!#1;!H0]", 0),
    (83, "[!#6;!#1]1~*~*~*~*~1", 0),
    (84, "[NH2]", 0),
    (85, "[#6]~[#7](~[#6])~[#6]", 0),
    (86, "[C;H2,H3][!#6;!#1][C;H2,H3]", 0),
    (87, "[F,Cl,Br,I]!@*@*", 0),
    (88, "[#16]", 0),
    (89, "[#8]~*~*~*~[#8]", 0),
    (90, "[$([!#6;!#1;!H0]~*~*~[CH2]~*),$([!#6;!#1;!H0;R]1@[R]@[R]@[CH2;R]1),$([!#6;!#1;!H0]~[R]1@[R]@[CH2;R]1)]", 0),
    (91, "[$([!#6;!#1;!H0]~*~*~*~[CH2]~*),$([!#6;!#1;!H0;R]1@[R]@[R]@[R]@[CH2;R]1),$([!#6;!#1;!H0]~[R]1@[R]@[R]@[CH2;R]1),$([!#6;!#1;!H0]~*~[R]1@[R]@[CH2;R]1)]", 0),
    (92, "[#8]~[#6](~[#7])~[#6]", 0),
    (93, "[!#6;!#1]~[CH3]", 0),
    (94, "[!#6;!#1]~[#7]", 0),
    (95, "[#7]~*~*~[#8]", 0),
    (96, "*1~*~*~*~*~1", 0),
    (97, "[#7]~*~*~*~[#8]", 0),
    (98, "[!#6;!#1]1~*~*~*~*~*~1", 0),
    (99, "[#6]=[#6]", 0),
    (100, "*~[CH2]~[#7]", 0),
    (101, "[$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]1),$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]1),$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]1),$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]1),$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]1),$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]1),$([R]@1@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]@[R]1)]", 0),
    (102, "[!#6;!#1]~[#8]", 0),
    (103, "Cl", 0),
    (104, "[!#6;!#1;!H0]~*~[CH2]~*", 0),
    (105, "*@*(@*)@*", 0),
    (106, "[!#6;!#1]~*(~[!#6;!#1])~[!#6;!#1]", 0),
    (107, "[F,Cl,Br,I]~*(~*)~*", 0),
    (108, "[CH3]~*~*~*~[CH2]~*", 0),
    (109, "*~[CH2]~[#8]", 0),
    (110, "[#7]~[#6]~[#8]", 0),
    (111, "[#7]~*~[CH2]~*", 0),
    (112, "*~*(~*)(~*)~*", 0),
    (113, "[#8]!:*:*", 0),
    (114, "[CH3]~[CH2]~*", 0),
    (115, "[CH3]~*~[CH2]~*", 0),
    (116, "[$([CH3]~*~*~[CH2]~*),$([CH3]~*1~*~[CH2]1)]", 0),
    (117, "[#7]~*~[#8]", 0),
    (118, "[$(*~[CH2]~[CH2]~*),$(*1~[CH2]~[CH2]1)]", 1),
    (119, "[#7]=*", 0),
    (120, "[!#6;R]", 1),
    (121, "[#7;R]", 0),
    (122, "*~[#7](~*)~*", 0),
    (123, "[#8]~[#6]~[#8]", 0),
    (124, "[!#6;!#1]~[!#6;!#1]", 0),
    (126, "*!@[#8]!@*", 0),
    (127, "*@*!@[#8]", 1),
    (128, "[$(*~[CH2]~*~*~*~[CH2]~*),$([R]1@[CH2;R]@[R]@[R]@[R]@[CH2;R]1),$(*~[CH2]~[R]1@[R]@[R]@[CH2;R]1),$(*~[CH2]~*~[R]1@[R]@[CH2;R]1)]", 0),
    (129, "[$(*~[CH2]~*~*~[CH2]~*),$([R]1@[CH2]@[R]@[R]@[CH2;R]1),$(*~[CH2]~[R]1@[R]@[CH2;R]1)]", 0),
    (130, "[!#6;!#1]~[!#6;!#1]", 1),
    (131, "[!#6;!#1;!H0]", 1),
    (132, "[#8]~*~[CH2]~*", 0),
    (133, "*@*!@[#7]", 0),
    (134, "[F,Cl,Br,I]", 0),
    (135, "[#7]!:*:*", 0),
    (136, "[#8]=*", 1),
    (137, "[!C;!c;R]", 0),
    (138, "[!#6;!#1]~[CH2]~*", 1),
    (139, "[O;!H0]", 0),
    (140, "[#8]", 3),
    (141, "[CH3]", 2),
    (142, "[#7]", 1),
    (143, "*@*!@[#8]", 0),
    (144, "*!:*:*!:*", 0),
    (145, "*1~*~*~*~*~*~1", 1),
    (146, "[#8]", 2),
    (147, "[$(*~[CH2]~[CH2]~*),$([R]1@[CH2;R]@[CH2;R]1)]", 0),
    (148, "*~[!#6;!#1](~*)~*", 0),
    (149, "[C;H3,H4]", 1),
    (150, "*!@*@*!@*", 0),
    (151, "[#7;!H0]", 0),
    (152, "[#8]~[#6](~[#6])~[#6]", 0),
    (153, "[!#6;!#1]~[CH2]~*", 0),
    (154, "[#6]=[#8]", 0),
    (155, "*!@[CH2]!@*", 0),
    (156, "[#7]~*(~*)~*", 0),
    (157, "[#6]-[#8]", 0),
    (158, "[#6]-[#7]", 0),
    (159, "[#8]", 1),
    (160, "[C;H3,H4]", 0),
    (161, "[#7]", 0),
    (162, "[a]", 0),
    (163, "*1~*~*~*~*~*~1", 0),
    (164, "[#8]", 0),
    (165, "[R]", 0)
  ]

  val compiledMaccsRef : (int * maccs_rule) list option ref = ref NONE

  fun getMaccsRules () : (int * maccs_rule) list =
    case !compiledMaccsRef of
      SOME rs => rs
    | NONE =>
        let
          val compiled =
            List.map (fn (k, sm, cnt) =>
              (k, MaccsSmarts (ChemSmarts.compile sm, cnt))) maccsRaw
          val allRules = (1, MaccsNone) :: (125, MaccsAromRingsGt1) :: (166, MaccsFragsGt1) :: compiled
        in
          compiledMaccsRef := SOME allRules;
          allRules
        end

  fun maccs166 (mol0 : ChemMol.t) : bit_vect =
    let
      val mol = ensureSanitized mol0
      val rules = getMaccsRules ()
      val riOpt = ref NONE
      fun getRi () =
        case !riOpt of
          SOME ri => ri
        | NONE =>
            let val ri = getRingInfo mol
            in riOpt := SOME ri; ri
            end
      fun isRingArom ({bonds, ...} : {atoms : ChemMol.atom_id list, bonds : ChemMol.bond_id list}) =
        not (List.null bonds)
        andalso List.all (fn b => #aromatic (ChemMol.bond (mol, b))) bonds
      fun evalRule r =
        case r of
          MaccsNone => false
        | MaccsSmarts (pat, minGt) =>
            if minGt = 0 then ChemSmarts.hasMatch (pat, mol)
            else List.length (ChemSmarts.matches (pat, mol)) > minGt
        | MaccsAromRingsGt1 =>
            let
              val ri = getRi ()
              val nArom = List.foldl (fn (ring, acc) =>
                if isRingArom ring then acc + 1 else acc) 0 (#sssr ri)
            in
              nArom > 1
            end
        | MaccsFragsGt1 => List.length (ChemMol.splitFragments mol) > 1
      val onList =
        List.foldl (fn ((k, rule), acc) =>
          if evalRule rule then k :: acc else acc) [] rules
    in
      fromOnBits (167, onList)
    end

  (* ---- RDKit Path, Atom Pair & Topological Torsion ---- *)

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun rdkitPath {minPath : int, maxPath : int, nBits : int} (mol0 : ChemMol.t) : bit_vect =
    let
      val () =
        if minPath < 1 orelse maxPath < minPath then
          ChemError.fail (ChemError.Format, "FP-PATH-RANGE",
            "invalid path length range [" ^ Int.toString minPath ^ ", " ^ Int.toString maxPath ^ "]")
        else checkNBits nBits
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
    in
      if n = 0 then emptyBitVect nBits
      else
        let
          val {activeAtoms, heavyNbrs, ...} = heavyGraphInfo mol
          val nb64 = Word64.fromInt nBits

          fun atomType (a : int) : int list =
            let
              val at = ChemMol.atom (mol, a)
              val deg = List.length (Vector.sub (heavyNbrs, a))
            in
              [#atomicNum at, if #aromatic at then 1 else 0, deg]
            end

          val aTypes = Vector.tabulate (n, fn a => atomType a)
          val wordArr = Array.array (wordsForBits nBits, zero32)
          val visited = Array.array (n, false)
          val maxPaths = 200000
          val maxVisits = 500000
          val pathCount = ref 0
          val visitCount = ref 0

          fun canonSeq (atomsRev : int list, bondsRev : int list) : int list =
            let
              val aFwd = List.rev atomsRev
              val bFwd = List.rev bondsRev
              val aRev = atomsRev
              val bRev = bondsRev
              fun seqOf (as0, bs0) =
                let
                  fun merge ([a], []) = Vector.sub (aTypes, a)
                    | merge (a :: ar, b :: br) =
                        let
                          val bd = ChemMol.bond (mol, b)
                          val bc = bondOrderCode (#order bd, #aromatic bd)
                        in
                          Vector.sub (aTypes, a) @ (bc :: merge (ar, br))
                        end
                    | merge _ = []
                in
                  merge (as0, bs0)
                end
              val sFwd = seqOf (aFwd, bFwd)
              val sRev = seqOf (aRev, bRev)
            in
              case cmpIntList (sFwd, sRev) of
                GREATER => sRev
              | _ => sFwd
            end

          fun dfs (cur : int, start : int, depth : int, atomsRev : int list, bondsRev : int list) : unit =
            if !pathCount >= maxPaths orelse !visitCount >= maxVisits then ()
            else
              let
                val () = visitCount := !visitCount + 1
                val () =
                  if depth >= minPath andalso cur > start then
                    let
                      val seq = canonSeq (atomsRev, bondsRev)
                      val h = hashInts (seedPath, seq)
                      val bit = Word64.toInt (Word64.mod (h, nb64))
                    in
                      setBitWordArr (wordArr, bit);
                      pathCount := !pathCount + 1
                    end
                  else ()
              in
                if depth >= maxPath then ()
                else
                  List.app (fn (nb, b) =>
                    if Array.sub (visited, nb) then ()
                    else
                      (Array.update (visited, nb, true);
                       dfs (nb, start, depth + 1, nb :: atomsRev, b :: bondsRev);
                       Array.update (visited, nb, false))) (Vector.sub (heavyNbrs, cur))
              end

          val () =
            List.app (fn s =>
              if !pathCount >= maxPaths orelse !visitCount >= maxVisits then ()
              else
                (Array.update (visited, s, true);
                 dfs (s, s, 0, [s], []);
                 Array.update (visited, s, false))) activeAtoms
        in
          {numBits = nBits, words = Array.vector wordArr}
        end
    end

  fun hashIntKey (k : int list) : Word64.word =
    List.foldl (fn (x, h) =>
      Word64.* (Word64.xorb (h, Word64.fromInt x + 0wx9E3779B97F4A7C15), 0wxBF58476D1CE4E5B9))
      0wx27D4EB2F165667C5 k

  fun nextCountForKey (buckets : (Word64.word * int list * int ref) list array,
                       mask : Word64.word,
                       k : int list) : int =
    let
      val kh = hashIntKey k
      val bi = Word64.toInt (Word64.andb (kh, mask))
      val bucket = Array.sub (buckets, bi)
      fun find [] =
            (Array.update (buckets, bi, (kh, k, ref 1) :: bucket); 0)
        | find ((h0, k0, cntRef) :: rest) =
            if h0 = kh andalso cmpIntList (k0, k) = EQUAL then
              let val occ = !cntRef
              in cntRef := occ + 1; occ
              end
            else find rest
    in
      find bucket
    end

  fun numPiElectrons (mol : ChemMol.t, a : int, heavyNbrs : (int * int) list vector) : int =
    let
      val at = ChemMol.atom (mol, a)
    in
      if #aromatic at then 1
      else
        List.foldl (fn ((_, b), acc) =>
          case #order (ChemMol.bond (mol, b)) of
            ChemMol.Double => acc + 1
          | ChemMol.Triple => acc + 2
          | ChemMol.Aromatic => acc + 1
          | _ => acc) 0 (Vector.sub (heavyNbrs, a))
    end

  fun atomPair {minLen : int, maxLen : int, nBits : int} (mol0 : ChemMol.t) : bit_vect =
    let
      val () =
        if minLen < 1 orelse maxLen < minLen then
          ChemError.fail (ChemError.Format, "FP-AP-RANGE",
            "invalid atomPair length range [" ^ Int.toString minLen ^ ", " ^ Int.toString maxLen ^ "]")
        else checkNBits nBits
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
    in
      if n = 0 then emptyBitVect nBits
      else
        let
          val {activeAtoms, heavyNbrs, ...} = heavyGraphInfo mol
          val codes = Vector.tabulate (n, fn a =>
            let
              val at = ChemMol.atom (mol, a)
              val deg = List.length (Vector.sub (heavyNbrs, a))
              val piE = numPiElectrons (mol, a, heavyNbrs)
            in
              (#atomicNum at, deg, piE)
            end)

          fun cmpCode ((z1, d1, p1), (z2, d2, p2)) =
            case Int.compare (z1, z2) of
              EQUAL =>
                (case Int.compare (d1, d2) of
                   EQUAL => Int.compare (p1, p2)
                 | ord => ord)
            | ord => ord

          fun bfsFrom (src : int) : int array =
            let
              val dist = Array.array (n, ~1)
              val () = Array.update (dist, src, 0)
              fun loop q =
                case Queue.dequeue q of
                  NONE => ()
                | SOME (u, qRest) =>
                    let
                      val du = Array.sub (dist, u)
                      val qNext =
                        if du < maxLen then
                          List.foldl (fn ((v, _), accQ) =>
                            if Array.sub (dist, v) < 0 then
                              (Array.update (dist, v, du + 1); Queue.enqueue (accQ, v))
                            else accQ) qRest (Vector.sub (heavyNbrs, u))
                        else qRest
                    in
                      loop qNext
                    end
              val () = loop (Queue.enqueue (Queue.empty, src))
            in
              dist
            end

          val numBuckets = 4096
          val bucketMask = Word64.fromInt (numBuckets - 1)
          val countBuckets = Array.array (numBuckets, [] : (Word64.word * int list * int ref) list)
          val nb64 = Word64.fromInt nBits
          val wordArr = Array.array (wordsForBits nBits, zero32)

          val () =
            List.app (fn i =>
              let
                val dist = bfsFrom i
                val ci = Vector.sub (codes, i)
              in
                List.app (fn j =>
                  if j <= i then ()
                  else
                    let val d = Array.sub (dist, j)
                    in
                      if d >= minLen andalso d <= maxLen then
                        let
                          val cj = Vector.sub (codes, j)
                          val (cMin, cMax) =
                            case cmpCode (ci, cj) of
                              GREATER => (cj, ci)
                            | _ => (ci, cj)
                          val key = [#1 cMin, #2 cMin, #3 cMin, d, #1 cMax, #2 cMax, #3 cMax]
                          val occ = nextCountForKey (countBuckets, bucketMask, key)
                          val h = hashInts (seedAp, occ :: key)
                          val bit = Word64.toInt (Word64.mod (h, nb64))
                        in
                          setBitWordArr (wordArr, bit)
                        end
                      else ()
                    end) activeAtoms
              end) activeAtoms
        in
          {numBits = nBits, words = Array.vector wordArr}
        end
    end

  fun topologicalTorsion {nBits : int} (mol0 : ChemMol.t) : bit_vect =
    let
      val () = checkNBits nBits
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
    in
      if n < 4 then emptyBitVect nBits
      else
        let
          val {activeAtoms, heavyNbrs, ...} = heavyGraphInfo mol
          val codes = Vector.tabulate (n, fn a =>
            let
              val at = ChemMol.atom (mol, a)
              val deg = List.length (Vector.sub (heavyNbrs, a))
              val piE = numPiElectrons (mol, a, heavyNbrs)
            in
              [#atomicNum at, deg, piE]
            end)

          val numBuckets = 4096
          val bucketMask = Word64.fromInt (numBuckets - 1)
          val countBuckets = Array.array (numBuckets, [] : (Word64.word * int list * int ref) list)
          val nb64 = Word64.fromInt nBits
          val wordArr = Array.array (wordsForBits nBits, zero32)

          val () =
            List.app (fn a0 =>
              List.app (fn (a1, _) =>
                List.app (fn (a2, _) =>
                  if a2 = a0 then ()
                  else
                    List.app (fn (a3, _) =>
                      if a3 = a1 orelse a3 = a0 orelse a3 <= a0 then ()
                      else
                        let
                          val fwd = Vector.sub (codes, a0) @ Vector.sub (codes, a1)
                                    @ Vector.sub (codes, a2) @ Vector.sub (codes, a3)
                          val rev = Vector.sub (codes, a3) @ Vector.sub (codes, a2)
                                    @ Vector.sub (codes, a1) @ Vector.sub (codes, a0)
                          val key =
                            case cmpIntList (fwd, rev) of
                              GREATER => rev
                            | _ => fwd
                          val occ = nextCountForKey (countBuckets, bucketMask, key)
                          val h = hashInts (seedTor, occ :: key)
                          val bit = Word64.toInt (Word64.mod (h, nb64))
                        in
                          setBitWordArr (wordArr, bit)
                        end) (Vector.sub (heavyNbrs, a2))) (Vector.sub (heavyNbrs, a1)))
              (Vector.sub (heavyNbrs, a0))) activeAtoms
        in
          {numBits = nBits, words = Array.vector wordArr}
        end
    end
end
