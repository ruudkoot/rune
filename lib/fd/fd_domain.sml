(* Canonical sorted disjoint non-adjacent closed intervals over IntInf.int. *)

(* Implements: FD_DOMAIN *)
structure FdDomain :> FD_DOMAIN =
struct
  datatype bound = NegInf | Finite of IntInf.int | PosInf
  type t = (bound * bound) list

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1

  fun compareBound (NegInf, NegInf) = EQUAL
    | compareBound (NegInf, _) = LESS
    | compareBound (_, NegInf) = GREATER
    | compareBound (PosInf, PosInf) = EQUAL
    | compareBound (PosInf, _) = GREATER
    | compareBound (_, PosInf) = LESS
    | compareBound (Finite a, Finite b) = IntInf.compare (a, b)

  fun boundLt (a, b) = compareBound (a, b) = LESS
  fun boundLe (a, b) = compareBound (a, b) <> GREATER
  fun boundGt (a, b) = compareBound (a, b) = GREATER
  fun boundGe (a, b) = compareBound (a, b) <> LESS

  fun minBound (a, b) = if boundLe (a, b) then a else b
  fun maxBound (a, b) = if boundGe (a, b) then a else b

  fun boundNeg NegInf = PosInf
    | boundNeg PosInf = NegInf
    | boundNeg (Finite x) = Finite (IntInf.~ x)

  fun boundShift (Finite x, k) = Finite (IntInf.+ (x, k))
    | boundShift (b, _) = b

  fun boundAddLo (NegInf, _) = NegInf
    | boundAddLo (_, NegInf) = NegInf
    | boundAddLo (Finite a, Finite b) = Finite (IntInf.+ (a, b))
    | boundAddLo (PosInf, _) = PosInf
    | boundAddLo (_, PosInf) = PosInf

  fun boundAddHi (PosInf, _) = PosInf
    | boundAddHi (_, PosInf) = PosInf
    | boundAddHi (Finite a, Finite b) = Finite (IntInf.+ (a, b))
    | boundAddHi (NegInf, _) = NegInf
    | boundAddHi (_, NegInf) = NegInf

  (* True if hi1 and lo2 touch or overlap (hi1 + 1 >= lo2). *)
  fun touchesOrOverlaps (PosInf, _) = true
    | touchesOrOverlaps (_, NegInf) = true
    | touchesOrOverlaps (NegInf, _) = false
    | touchesOrOverlaps (_, PosInf) = false
    | touchesOrOverlaps (Finite h1, Finite l2) = IntInf.>= (IntInf.+ (h1, one), l2)

  fun validInterval (PosInf, _) = false
    | validInterval (_, NegInf) = false
    | validInterval (Finite a, Finite b) = IntInf.<= (a, b)
    | validInterval _ = true

  val empty : t = []
  val universal : t = [(NegInf, PosInf)]

  fun singleton (x : IntInf.int) : t = [(Finite x, Finite x)]

  fun interval (lo, hi) : t =
    if validInterval (lo, hi) then [(lo, hi)] else []

  fun mergeSortedIntervals (xs : (bound * bound) list) : t =
    let
      fun go ([], acc) = List.rev acc
        | go (iv :: rest, []) = go (rest, [iv])
        | go ((lo2, hi2) :: rest, (lo1, hi1) :: acc) =
            if touchesOrOverlaps (hi1, lo2) then
              go (rest, (lo1, maxBound (hi1, hi2)) :: acc)
            else
              go (rest, (lo2, hi2) :: (lo1, hi1) :: acc)
    in
      go (xs, [])
    end

  fun fromIntervals (ivs : (bound * bound) list) : t =
    let
      val valid = List.filter validInterval ivs
      fun cmpIv ((l1, h1), (l2, h2)) =
        case compareBound (l1, l2) of
          EQUAL => compareBound (h1, h2)
        | ord => ord
    in
      mergeSortedIntervals (ListSort.sort cmpIv valid)
    end

  fun fromFlatIntervals (xs : IntInf.int list) : t =
    let
      fun pairs ([], acc) = fromIntervals acc
        | pairs ([_], _) = raise Domain
        | pairs (lo :: hi :: rest, acc) =
            if IntInf.<= (lo, hi) then
              pairs (rest, (Finite lo, Finite hi) :: acc)
            else
              pairs (rest, acc)
    in
      pairs (xs, [])
    end

  fun fromList (xs : IntInf.int list) : t =
    let
      val sorted = ListSort.sort IntInf.compare xs
      fun go ([], acc) = List.rev acc
        | go (x :: rest, []) = go (rest, [(Finite x, Finite x)])
        | go (x :: rest, (lo, Finite hi) :: acc) =
            if IntInf.<= (x, IntInf.+ (hi, one)) then
              go (rest, (lo, Finite (if IntInf.> (x, hi) then x else hi)) :: acc)
            else
              go (rest, (Finite x, Finite x) :: (lo, Finite hi) :: acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (sorted, [])
    end

  fun isEmpty [] = true
    | isEmpty _ = false

  fun isSingleton [(Finite a, Finite b)] =
        if a = b then SOME a else NONE
    | isSingleton _ = NONE

  fun min [] = PosInf
    | min ((lo, _) :: _) = lo

  fun max [] = NegInf
    | max [(_, hi)] = hi
    | max (_ :: rest) = max rest

  fun isBounded [] = true
    | isBounded xs =
        (case min xs of NegInf => false | _ => true)
        andalso (case max xs of PosInf => false | _ => true)

  fun size (d : t) : IntInf.int option =
    let
      fun go ([], acc) = SOME acc
        | go ((Finite lo, Finite hi) :: rest, acc) =
            go (rest, IntInf.+ (acc, IntInf.+ (IntInf.- (hi, lo), one)))
        | go (_, _) = NONE
    in
      go (d, zero)
    end

  fun member (d : t, x : IntInf.int) : bool =
    let
      val fx = Finite x
      fun go [] = false
        | go ((lo, hi) :: rest) =
            if boundLt (fx, lo) then false
            else if boundLe (fx, hi) then true
            else go rest
    in
      go d
    end

  fun equal (a : t, b : t) : bool =
    let
      fun go ([], []) = true
        | go ((l1, h1) :: r1, (l2, h2) :: r2) =
            compareBound (l1, l2) = EQUAL
            andalso compareBound (h1, h2) = EQUAL
            andalso go (r1, r2)
        | go _ = false
    in
      go (a, b)
    end

  fun intervals (d : t) : (bound * bound) list = d

  fun toFlatIntervals (d : t) : IntInf.int list option =
    let
      fun go ([], acc) = SOME (List.rev acc)
        | go ((Finite lo, Finite hi) :: rest, acc) =
            go (rest, hi :: lo :: acc)
        | go (_, _) = NONE
    in
      go (d, [])
    end

  fun toList (d : t) : IntInf.int list option =
    if not (isBounded d) then NONE
    else
      let
        fun addRange (lo, hi, acc) =
          if IntInf.> (lo, hi) then acc
          else addRange (lo, IntInf.- (hi, one), hi :: acc)
        fun go [] = []
          | go ((Finite lo, Finite hi) :: rest) =
              addRange (lo, hi, go rest)
          | go (_ :: rest) = go rest
      in
        SOME (go d)
      end

  fun boundToString NegInf = "inf"
    | boundToString PosInf = "sup"
    | boundToString (Finite x) = IntInf.toString x

  fun toString [] = "{}"
    | toString ivs =
        let
          fun fmt (Finite a, Finite b) =
                if a = b then IntInf.toString a
                else IntInf.toString a ^ ".." ^ IntInf.toString b
            | fmt (lo, hi) = boundToString lo ^ ".." ^ boundToString hi
        in
          String.concatWith " \\/ " (List.map fmt ivs)
        end

  (* ---- Set operations ---- *)

  fun union (a : t, b : t) : t =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((l1, h1) :: xs, (l2, h2) :: ys) =
            if boundLe (l1, l2) then (l1, h1) :: merge (xs, (l2, h2) :: ys)
            else (l2, h2) :: merge ((l1, h1) :: xs, ys)
    in
      mergeSortedIntervals (merge (a, b))
    end

  fun inter (a : t, b : t) : t =
    let
      fun go ([], _, acc) = List.rev acc
        | go (_, [], acc) = List.rev acc
        | go ((l1, h1) :: xs, (l2, h2) :: ys, acc) =
            let
              val lo = maxBound (l1, l2)
              val hi = minBound (h1, h2)
              val acc' = if validInterval (lo, hi) then (lo, hi) :: acc else acc
            in
              case compareBound (h1, h2) of
                LESS => go (xs, (l2, h2) :: ys, acc')
              | GREATER => go ((l1, h1) :: xs, ys, acc')
              | EQUAL => go (xs, ys, acc')
            end
    in
      go (a, b, [])
    end

  fun complement (d : t) : t =
    let
      fun go ([], curLo, acc) =
            let val acc' = if validInterval (curLo, PosInf) then (curLo, PosInf) :: acc else acc
            in List.rev acc' end
        | go ((lo, hi) :: rest, curLo, acc) =
            let
              val acc' =
                case lo of
                  NegInf => acc
                | Finite l =>
                    let val gapHi = Finite (IntInf.- (l, one))
                    in if validInterval (curLo, gapHi) then (curLo, gapHi) :: acc else acc end
                | PosInf => acc
            in
              case hi of
                PosInf => List.rev acc'
              | Finite h => go (rest, Finite (IntInf.+ (h, one)), acc')
              | NegInf => go (rest, curLo, acc')
            end
    in
      go (d, NegInf, [])
    end

  fun diff (a : t, b : t) : t =
    case (a, b) of
      ([], _) => []
    | (_, []) => a
    | _ => inter (a, complement b)

  fun subset (a : t, b : t) : bool =
    let
      fun go ([], _) = true
        | go (_, []) = false
        | go ((l1, h1) :: xs, (l2, h2) :: ys) =
            if boundLt (h2, l1) then go ((l1, h1) :: xs, ys)
            else if boundLe (l2, l1) andalso boundLe (h1, h2) then go (xs, (l2, h2) :: ys)
            else false
    in
      go (a, b)
    end

  fun disjoint (a : t, b : t) : bool =
    let
      fun go ([], _) = true
        | go (_, []) = true
        | go ((l1, h1) :: xs, (l2, h2) :: ys) =
            if boundLt (h1, l2) then go (xs, (l2, h2) :: ys)
            else if boundLt (h2, l1) then go ((l1, h1) :: xs, ys)
            else false
    in
      go (a, b)
    end

  fun addElement (d : t, x : IntInf.int) : t = union (d, singleton x)

  fun delElement (d : t, x : IntInf.int) : t =
    let
      val fx = Finite x
      fun go [] = []
        | go ((lo, hi) :: rest) =
            if boundLt (fx, lo) then (lo, hi) :: rest
            else if boundGt (fx, hi) then (lo, hi) :: go rest
            else
              let
                val left = if boundLt (lo, fx) then [(lo, Finite (IntInf.- (x, one)))] else []
                val right = if boundLt (fx, hi) then [(Finite (IntInf.+ (x, one)), hi)] else []
              in
                left @ right @ rest
              end
    in
      go d
    end

  fun removeBelow (d : t, lo : IntInf.int) : t =
    let
      val flo = Finite lo
      fun go [] = []
        | go ((l, h) :: rest) =
            if boundLt (h, flo) then go rest
            else if boundLt (l, flo) then (flo, h) :: rest
            else (l, h) :: rest
    in
      go d
    end

  fun removeAbove (d : t, hi : IntInf.int) : t =
    let
      val fhi = Finite hi
      fun go [] = []
        | go ((l, h) :: rest) =
            if boundGt (l, fhi) then []
            else if boundGt (h, fhi) then [(l, fhi)]
            else (l, h) :: go rest
    in
      go d
    end

  fun simplifyUsingDomain (d : t, refDom : t) : t =
    let
      fun dropBefore ([], _) = []
        | dropBefore ((r as (_, rHi)) :: rs, gLo) =
            if boundLt (rHi, gLo) then dropBefore (rs, gLo)
            else r :: rs
      fun go ([], _, acc) = List.rev acc
        | go ([iv], _, acc) = List.rev (iv :: acc)
        | go ((lo1, hi1) :: (lo2, hi2) :: rest, refs, acc) =
            (case (hi1, lo2) of
               (Finite h1, Finite l2) =>
                 let
                   val gLo = Finite (IntInf.+ (h1, one))
                   val gHi = Finite (IntInf.- (l2, one))
                   val refs' = dropBefore (refs, gLo)
                   val gapEmptyInRef =
                     case refs' of
                       [] => true
                     | (rLo, _) :: _ => boundGt (rLo, gHi)
                 in
                   if gapEmptyInRef then
                     go ((lo1, hi2) :: rest, refs', acc)
                   else
                     go ((lo2, hi2) :: rest, refs', (lo1, hi1) :: acc)
                 end
             | _ => go ((lo2, hi2) :: rest, refs, (lo1, hi1) :: acc))
    in
      go (d, refDom, [])
    end

  fun relaxMaxIntervals (maxK : int, d : t) : t =
    if maxK < 1 then raise Domain
    else
      let
        val m = List.length d
      in
        if m <= maxK then d
        else
          let
            val toMerge = m - maxK
            fun collectGaps ([], _, acc) = List.rev acc
              | collectGaps ([_], _, acc) = List.rev acc
              | collectGaps ((_, hi1) :: (rest as (lo2, _) :: _), idx, acc) =
                  (case (hi1, lo2) of
                     (Finite h1, Finite l2) =>
                       let val gapSz = IntInf.- (IntInf.- (l2, h1), one)
                       in collectGaps (rest, idx + 1, (gapSz, idx) :: acc) end
                   | _ => collectGaps (rest, idx + 1, acc))
            val gaps = collectGaps (d, 0, [])
            fun cmpGap ((g1, i1), (g2, i2)) =
              case IntInf.compare (g1, g2) of
                EQUAL => Int.compare (i1, i2)
              | ord => ord
            val sortedGaps = ListSort.sort cmpGap gaps
            val mergeIdxs =
              IntSet.fromList (List.map #2 (List.take (sortedGaps, toMerge)))
            fun apply ([], _, acc) = List.rev acc
              | apply ([iv], _, acc) = List.rev (iv :: acc)
              | apply ((lo1, hi1) :: (lo2, hi2) :: rest, idx, acc) =
                  if IntSet.member (mergeIdxs, idx) then
                    apply ((lo1, hi2) :: rest, idx + 1, acc)
                  else
                    apply ((lo2, hi2) :: rest, idx + 1, (lo1, hi1) :: acc)
          in
            apply (d, 0, [])
          end
      end

  (* ---- Interval arithmetic ---- *)

  fun neg (d : t) : t =
    List.rev (List.map (fn (lo, hi) => (boundNeg hi, boundNeg lo)) d)

  fun shift (d : t, k : IntInf.int) : t =
    if k = zero then d
    else List.map (fn (lo, hi) => (boundShift (lo, k), boundShift (hi, k))) d

  fun boundScalePos (c : IntInf.int, NegInf) = NegInf
    | boundScalePos (c, PosInf) = PosInf
    | boundScalePos (c, Finite x) = Finite (IntInf.* (c, x))

  fun scale (c : IntInf.int, d : t) : t =
    if isEmpty d then empty
    else if c = zero then singleton zero
    else if c = one then d
    else if c = negOne then neg d
    else if IntInf.> (c, zero) then
      List.map (fn (lo, hi) => (boundScalePos (c, lo), boundScalePos (c, hi))) d
    else
      scale (IntInf.~ c, neg d)

  fun ceilDivPos (a : IntInf.int, c : IntInf.int) : IntInf.int =
    IntInf.~ (IntInf.div (IntInf.~ a, c))

  fun inverseMulPos (d : t, c : IntInf.int) : t =
    let
      fun mapIv ([], acc) = mergeSortedIntervals (List.rev acc)
        | mapIv ((lo, hi) :: rest, acc) =
            let
              val lo' =
                case lo of
                  NegInf => NegInf
                | PosInf => PosInf
                | Finite a => Finite (ceilDivPos (a, c))
              val hi' =
                case hi of
                  PosInf => PosInf
                | NegInf => NegInf
                | Finite b => Finite (IntInf.div (b, c))
            in
              if validInterval (lo', hi') then
                mapIv (rest, (lo', hi') :: acc)
              else
                mapIv (rest, acc)
            end
    in
      mapIv (d, [])
    end

  fun inverseMul (d : t, c : IntInf.int) : t =
    if c = zero then raise Domain
    else if isEmpty d then empty
    else if c = one then d
    else if c = negOne then neg d
    else if IntInf.> (c, zero) then inverseMulPos (d, c)
    else neg (inverseMulPos (d, IntInf.~ c))

  fun continuousMul (d : t, c : IntInf.int) : t = scale (c, d)

  fun lenAtMost (xs : 'a list, lim : int) : int option =
    let
      fun go ([], n) = SOME n
        | go (_ :: rest, n) = if n >= lim then NONE else go (rest, n + 1)
    in
      go (xs, 0)
    end

  fun add (a : t, b : t) : t =
    if isEmpty a orelse isEmpty b then empty
    else
      let
        val small =
          case (lenAtMost (a, 32), lenAtMost (b, 32)) of
            (SOME la, SOME lb) => la * lb <= 32
          | _ => false
      in
        if small then
          let
            val pairs =
              List.concat
                (List.map
                   (fn (l1, h1) =>
                      List.map (fn (l2, h2) => (boundAddLo (l1, l2), boundAddHi (h1, h2))) b)
                   a)
          in
            fromIntervals pairs
          end
        else
          interval (boundAddLo (min a, min b), boundAddHi (max a, max b))
      end

  fun sub (a : t, b : t) : t = add (a, neg b)

  (* Multiply two non-empty purely positive bounds (both >= Finite 1). *)
  fun mulPosBound (PosInf, _) = PosInf
    | mulPosBound (_, PosInf) = PosInf
    | mulPosBound (Finite x, Finite y) = Finite (IntInf.* (x, y))
    | mulPosBound _ = PosInf

  fun mulPosInterval (a : t, b : t) : t =
    if isEmpty a orelse isEmpty b then empty
    else interval (mulPosBound (min a, min b), mulPosBound (max a, max b))

  fun mul (a : t, b : t) : t =
    if isEmpty a orelse isEmpty b then empty
    else
      let
        val aNeg = removeAbove (a, negOne)
        val aPos = removeBelow (a, one)
        val bNeg = removeAbove (b, negOne)
        val bPos = removeBelow (b, one)
        val hasZero = member (a, zero) orelse member (b, zero)
        val zPart = if hasZero then singleton zero else empty
        val pp = mulPosInterval (aPos, bPos)
        val nn = mulPosInterval (neg aNeg, neg bNeg)
        val pn = neg (mulPosInterval (aPos, neg bNeg))
        val np = neg (mulPosInterval (neg aNeg, bPos))
      in
        union (zPart, union (union (pp, nn), union (pn, np)))
      end

  fun divFloorPos (a : t, bPos : t) : t =
    if isEmpty a orelse isEmpty bPos then empty
    else
      let
        val alo = min a
        val ahi = max a
        val blo = case min bPos of Finite v => v | _ => one
        val bhi = max bPos
        val qLo =
          case alo of
            NegInf => NegInf
          | PosInf => PosInf
          | Finite x =>
              if IntInf.>= (x, zero) then
                (case bhi of
                   PosInf => Finite zero
                 | Finite bh => Finite (IntInf.div (x, bh))
                 | NegInf => Finite zero)
              else
                Finite (IntInf.div (x, blo))
        val qHi =
          case ahi of
            PosInf => PosInf
          | NegInf => NegInf
          | Finite x =>
              if IntInf.>= (x, zero) then
                Finite (IntInf.div (x, blo))
              else
                (case bhi of
                   PosInf => Finite negOne
                 | Finite bh => Finite (IntInf.div (x, bh))
                 | NegInf => Finite negOne)
      in
        interval (qLo, qHi)
      end

  fun divFloorNeg (a : t, bNeg : t) : t =
    if isEmpty a orelse isEmpty bNeg then empty
    else
      let
        val alo = min a
        val ahi = max a
        val blo = min bNeg
        val bhi = case max bNeg of Finite v => v | _ => negOne
        val qLo =
          case ahi of
            PosInf => NegInf
          | NegInf => PosInf
          | Finite x =>
              if IntInf.> (x, zero) then
                Finite (IntInf.div (x, bhi))
              else
                (case blo of
                   NegInf => Finite zero
                 | Finite bl => Finite (IntInf.div (x, bl))
                 | PosInf => Finite zero)
        val qHi =
          case alo of
            NegInf => PosInf
          | PosInf => NegInf
          | Finite x =>
              if IntInf.<= (x, zero) then
                Finite (IntInf.div (x, bhi))
              else
                (case blo of
                   NegInf => Finite negOne
                 | Finite bl => Finite (IntInf.div (x, bl))
                 | PosInf => Finite negOne)
      in
        interval (qLo, qHi)
      end

  fun divFloor (a : t, b : t) : t =
    let
      val bPos = removeBelow (b, one)
      val bNeg = removeAbove (b, negOne)
    in
      union (divFloorPos (a, bPos), divFloorNeg (a, bNeg))
    end

  fun modFloor (a : t, b : t) : t =
    let
      val b' = delElement (b, zero)
    in
      if isEmpty a orelse isEmpty b' then empty
      else
        case (isSingleton a, isSingleton b') of
          (SOME x, SOME y) => singleton (IntInf.mod (x, y))
        | _ =>
            let
              val bPos = removeBelow (b', one)
              val bNeg = removeAbove (b', negOne)
              val posPart =
                if isEmpty bPos then empty
                else
                  case (min a, max a, isSingleton bPos) of
                    (Finite alo, Finite ahi, SOME y) =>
                      if IntInf.div (alo, y) = IntInf.div (ahi, y) then
                        interval (Finite (IntInf.mod (alo, y)), Finite (IntInf.mod (ahi, y)))
                      else
                        interval (Finite zero, Finite (IntInf.- (y, one)))
                  | _ =>
                      let val hi = case max bPos of Finite y => Finite (IntInf.- (y, one)) | _ => PosInf
                      in interval (Finite zero, hi) end
              val negPart =
                if isEmpty bNeg then empty
                else
                  case (min a, max a, isSingleton bNeg) of
                    (Finite alo, Finite ahi, SOME y) =>
                      if IntInf.div (alo, y) = IntInf.div (ahi, y) then
                        interval (Finite (IntInf.mod (alo, y)), Finite (IntInf.mod (ahi, y)))
                      else
                        interval (Finite (IntInf.+ (y, one)), Finite zero)
                  | _ =>
                      let val lo = case min bNeg of Finite y => Finite (IntInf.+ (y, one)) | _ => NegInf
                      in interval (lo, Finite zero) end
            in
              union (posPart, negPart)
            end
    end

  fun quotTruncPos (a : t, bPos : t) : t =
    if isEmpty a orelse isEmpty bPos then empty
    else
      let
        val alo = min a
        val ahi = max a
        val blo = case min bPos of Finite v => v | _ => one
        val bhi = max bPos
        val qLo =
          case alo of
            NegInf => NegInf
          | PosInf => PosInf
          | Finite x =>
              if IntInf.>= (x, zero) then
                (case bhi of
                   PosInf => Finite zero
                 | Finite bh => Finite (IntInf.quot (x, bh))
                 | NegInf => Finite zero)
              else
                Finite (IntInf.quot (x, blo))
        val qHi =
          case ahi of
            PosInf => PosInf
          | NegInf => NegInf
          | Finite x =>
              if IntInf.>= (x, zero) then
                Finite (IntInf.quot (x, blo))
              else
                (case bhi of
                   PosInf => Finite zero
                 | Finite bh => Finite (IntInf.quot (x, bh))
                 | NegInf => Finite zero)
      in
        interval (qLo, qHi)
      end

  fun quotTrunc (a : t, b : t) : t =
    let
      val bPos = removeBelow (b, one)
      val bNeg = removeAbove (b, negOne)
    in
      union (quotTruncPos (a, bPos), neg (quotTruncPos (a, neg bNeg)))
    end

  fun abs (d : t) : t =
    if isEmpty d then empty
    else union (removeBelow (d, zero), neg (removeAbove (d, zero)))

  fun remTrunc (a : t, b : t) : t =
    let
      val b' = delElement (b, zero)
    in
      if isEmpty a orelse isEmpty b' then empty
      else
        case (isSingleton a, isSingleton b') of
          (SOME x, SOME y) => singleton (IntInf.rem (x, y))
        | _ =>
            let
              val absB = abs b'
              val maxAbsY = max absB
              val m = case maxAbsY of Finite y => Finite (IntInf.- (y, one)) | _ => PosInf
            in
              case (min a, max a, isSingleton absB) of
                (Finite alo, Finite ahi, SOME y) =>
                  if IntInf.>= (alo, zero) andalso IntInf.quot (alo, y) = IntInf.quot (ahi, y) then
                    interval (Finite (IntInf.rem (alo, y)), Finite (IntInf.rem (ahi, y)))
                  else if IntInf.<= (ahi, zero) andalso IntInf.quot (alo, y) = IntInf.quot (ahi, y) then
                    interval (Finite (IntInf.rem (alo, y)), Finite (IntInf.rem (ahi, y)))
                  else
                    let
                      val lo = if IntInf.>= (alo, zero) then Finite zero else maxBound (Finite alo, boundNeg m)
                      val hi = if IntInf.<= (ahi, zero) then Finite zero else minBound (Finite ahi, m)
                    in
                      interval (lo, hi)
                    end
              | _ =>
                  let
                    val alo = min a
                    val ahi = max a
                    val lo = if boundGe (alo, Finite zero) then Finite zero else maxBound (alo, boundNeg m)
                    val hi = if boundLe (ahi, Finite zero) then Finite zero else minBound (ahi, m)
                  in
                    interval (lo, hi)
                  end
            end
    end
end
