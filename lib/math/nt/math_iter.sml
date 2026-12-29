(* Lazy mathematical streams and fold iterators covering all 12 pure-math
   number-theoretic and combinatorial `for*` generators from PARI/GP 2.19.1. *)

structure MathIter :> MATH_ITER =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val fourI : IntInf.int = IntInf.fromInt 4
  val segSize : IntInf.int = IntInf.fromInt 4096
  val sieveCutoff : IntInf.int = IntInf.fromInt 1000000000000
  val factoredSieveCutoff : IntInf.int = IntInf.fromInt 10000000000

  datatype 'a stream = Nil | Cons of 'a * (unit -> 'a stream)

  fun fold (f : 'a * 'b -> 'b) (acc : 'b) (s : 'a stream) : 'b =
    case s of
      Nil => acc
    | Cons (x, rest) => fold f (f (x, acc)) (rest ())

  fun app (f : 'a -> unit) (s : 'a stream) : unit =
    case s of
      Nil => ()
    | Cons (x, rest) => (f x; app f (rest ()))

  fun take (n : int, s : 'a stream) : 'a list =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathIter.take", "count must be >= 0")
    else
      let
        fun go (0, _, acc) = List.rev acc
          | go (_, Nil, acc) = List.rev acc
          | go (k, Cons (x, rest), acc) = go (k - 1, rest (), x :: acc)
      in
        go (n, s, [])
      end

  fun fromList (xs : 'a list) : 'a stream =
    case xs of
      [] => Nil
    | x :: rest => Cons (x, fn () => fromList rest)

  fun fromVectorSlice (v : 'a vector, i : int, tailFn : unit -> 'a stream) : 'a stream =
    if i >= Vector.length v then tailFn ()
    else Cons (Vector.sub (v, i), fn () => fromVectorSlice (v, i + 1, tailFn))

  (* ---- Number-theoretic streams ---- *)

  fun primes (lo : IntInf.int, hiOpt : IntInf.int option) : IntInf.int stream =
    let
      val start = IntInf.max (twoI, lo)
      val empty =
        case hiOpt of
          SOME hi => IntInf.> (start, hi)
        | NONE => false
    in
      if empty then Nil
      else if IntInf.<= (start, sieveCutoff) then
        let
          fun nextChunk segLo =
            let
              val overHi =
                case hiOpt of
                  SOME hi => IntInf.> (segLo, hi)
                | NONE => false
            in
              if overHi then Nil
              else
                let
                  val segHi0 = IntInf.+ (segLo, IntInf.- (segSize, oneI))
                  val segHi =
                    case hiOpt of
                      SOME hi => IntInf.min (hi, segHi0)
                    | NONE => segHi0
                  val ps = Prime.primesInRange (segLo, segHi)
                in
                  fromVectorSlice (ps, 0, fn () => nextChunk (IntInf.+ (segHi, oneI)))
                end
            end
        in
          nextChunk start
        end
      else
        let
          fun nextP cur =
            let
              val p = Prime.nextPrime cur
              val ok =
                case hiOpt of
                  SOME hi => IntInf.<= (p, hi)
                | NONE => true
            in
              if ok then Cons (p, fn () => nextP (IntInf.+ (p, oneI)))
              else Nil
            end
        in
          nextP start
        end
    end

  fun primeStep (lo : IntInf.int, hiOpt : IntInf.int option, residue : IntInf.int, modulus : IntInf.int)
      : IntInf.int stream =
    if IntInf.<= (modulus, zeroI) then
      MathError.raiseError (MathError.Domain, "MathIter.primeStep", "modulus must be > 0")
    else
      let
        val r = IntInf.mod (residue, modulus)
        val start = IntInf.max (twoI, lo)
        val rem = IntInf.mod (start, modulus)
        val delta = IntInf.mod (IntInf.- (r, rem), modulus)
        val x0 = IntInf.+ (start, delta)
        fun inBounds x =
          case hiOpt of
            SOME hi => IntInf.<= (x, hi)
          | NONE => true
      in
        if not (inBounds x0) then Nil
        else if FactorInt.gcd (r, modulus) <> oneI then
          if Prime.isPrime x0 then Cons (x0, fn () => Nil) else Nil
        else
          let
            fun stepFrom x =
              if not (inBounds x) then Nil
              else if Prime.isPrime x then
                let
                  val step =
                    if IntInf.andb (modulus, oneI) = oneI andalso IntInf.> (x, twoI) then
                      IntInf.* (twoI, modulus)
                    else modulus
                in
                  Cons (x, fn () => stepFrom (IntInf.+ (x, step)))
                end
              else stepFrom (IntInf.+ (x, modulus))
          in
            stepFrom x0
          end
      end

  fun composites (lo : IntInf.int, hiOpt : IntInf.int option) : IntInf.int stream =
    let
      val start = IntInf.max (fourI, lo)
      fun inBounds x =
        case hiOpt of
          SOME hi => IntInf.<= (x, hi)
        | NONE => true
      fun nextC x =
        if not (inBounds x) then Nil
        else if not (Prime.isPrime x) then Cons (x, fn () => nextC (IntInf.+ (x, oneI)))
        else nextC (IntInf.+ (x, oneI))
    in
      nextC start
    end

  fun divisors (n : IntInf.int) : IntInf.int stream =
    if n = zeroI then
      MathError.raiseError (MathError.Domain, "MathIter.divisors", "n must be nonzero")
    else
      fromVectorSlice (FactorInt.divisors (IntInf.abs n), 0, fn () => Nil)

  fun divisorsFactored (n : IntInf.int) : (IntInf.int * FactorInt.factorization) stream =
    if n = zeroI then
      MathError.raiseError (MathError.Domain, "MathIter.divisorsFactored", "n must be nonzero")
    else
      fromVectorSlice (FactorInt.divisorsFactored (IntInf.abs n), 0, fn () => Nil)

  local
    fun sieveSegment (segLo : IntInf.int, segHi : IntInf.int) : (IntInf.int * FactorInt.factorization) vector =
      let
        val len = IntInf.toInt (IntInf.+ (IntInf.- (segHi, segLo), oneI))
        val remArr = Array.tabulate (len, fn i => IntInf.+ (segLo, IntInf.fromInt i))
        val facArr = Array.array (len, ([] : (IntInf.int * int) list))
        val lim = #1 (MathBits.sqrtInt segHi)
        val ps = Prime.primesInRange (twoI, lim)
        fun applyPrime p =
          let
            val r = IntInf.rem (segLo, p)
            val firstMult = if r = zeroI then segLo else IntInf.+ (segLo, IntInf.- (p, r))
            val startIdx = IntInf.toInt (IntInf.- (firstMult, segLo))
            val pInt = IntInf.toInt p
            fun mark idx =
              if idx >= len then ()
              else
                let
                  val cur = Array.sub (remArr, idx)
                  fun strip (v, e) =
                    let
                      val (q, rem) = IntInf.quotRem (v, p)
                    in
                      if rem = zeroI then strip (q, e + 1) else (v, e)
                    end
                  val (cur', e) = strip (cur, 0)
                in
                  if e > 0 then
                    (Array.update (remArr, idx, cur');
                     Array.update (facArr, idx, (p, e) :: Array.sub (facArr, idx)))
                  else ();
                  mark (idx + pInt)
                end
          in
            mark startIdx
          end
      in
        Vector.app applyPrime ps;
        Vector.tabulate (len, fn i =>
          let
            val n = IntInf.+ (segLo, IntInf.fromInt i)
            val rem = Array.sub (remArr, i)
            val revFs = Array.sub (facArr, i)
            val fs =
              if IntInf.> (rem, oneI) then List.rev ((rem, 1) :: revFs)
              else List.rev revFs
          in
            (n, {sign = 1, factors = fs, provenance = MathError.Proven})
          end)
      end
  in
    fun factored (lo : IntInf.int, hi : IntInf.int) : (IntInf.int * FactorInt.factorization) stream =
      if IntInf.> (lo, hi) then Nil
      else
        let
          fun step cur =
            if IntInf.> (cur, hi) then Nil
            else if IntInf.< (cur, twoI) then
              Cons ((cur, FactorInt.factorInt cur), fn () => step (IntInf.+ (cur, oneI)))
            else if IntInf.<= (cur, factoredSieveCutoff) then
              let
                val segHi0 = IntInf.+ (cur, IntInf.- (segSize, oneI))
                val segHi = IntInf.min (hi, IntInf.min (segHi0, factoredSieveCutoff))
                val vec = sieveSegment (cur, segHi)
              in
                fromVectorSlice (vec, 0, fn () => step (IntInf.+ (segHi, oneI)))
              end
            else
              Cons ((cur, FactorInt.factorInt cur), fn () => step (IntInf.+ (cur, oneI)))
        in
          step lo
        end

    fun squareFree (lo : IntInf.int, hi : IntInf.int) : (IntInf.int * FactorInt.factorization) stream =
      if IntInf.> (lo, hi) then Nil
      else
        let
          fun isSqf (fac : FactorInt.factorization) =
            #sign fac <> 0 andalso List.all (fn (_, e) => e = 1) (#factors fac)
          fun filterStream s =
            case s of
              Nil => Nil
            | Cons ((n, fac), rest) =>
                if isSqf fac then Cons ((n, fac), fn () => filterStream (rest ()))
                else filterStream (rest ())
        in
          filterStream (factored (lo, hi))
        end
  end

  (* ---- Combinatorial streams ---- *)

  fun parts (opts : Comb.part_opts, n : int) : int vector stream =
    if n < 0 then Nil
    else
      let
        val minP =
          case #minPart opts of
            NONE => 1
          | SOME m =>
              if m < 1 then
                MathError.raiseError (MathError.Domain, "MathIter.parts", "minPart must be >= 1")
              else m
        val maxP =
          case #maxPart opts of
            NONE => n
          | SOME m =>
              if m < 0 then
                MathError.raiseError (MathError.Domain, "MathIter.parts", "maxPart must be >= 0")
              else Int.min (n, m)
        val minL =
          case #minLen opts of
            NONE => 0
          | SOME l =>
              if l < 0 then
                MathError.raiseError (MathError.Domain, "MathIter.parts", "minLen must be >= 0")
              else l
        val maxL =
          case #maxLen opts of
            NONE => n
          | SOME l =>
              if l < 0 then
                MathError.raiseError (MathError.Domain, "MathIter.parts", "maxLen must be >= 0")
              else l
      in
        if n = 0 then
          if minL <= 0 andalso 0 <= maxL then Cons (Vector.fromList [], fn () => Nil)
          else Nil
        else if minP > maxP orelse maxL = 0 orelse minL > n then Nil
        else
          let
            datatype frame = Frame of int * int * int * int list * int
            fun nextFrame [] = Nil
              | nextFrame (Frame (rem, curP, len, revParts, hiP) :: rest) =
                  if curP > hiP then nextFrame rest
                  else
                    let
                      val stack1 = Frame (rem, curP + 1, len, revParts, hiP) :: rest
                      val rem' = rem - curP
                      val len' = len + 1
                      val revParts' = curP :: revParts
                    in
                      if rem' = 0 then
                        if len' >= minL andalso len' <= maxL then
                          Cons (Vector.fromList (List.rev revParts'), fn () => nextFrame stack1)
                        else nextFrame stack1
                      else if len' >= maxL orelse rem' < curP then nextFrame stack1
                      else if len' + 1 + (rem' - 1) div maxP > maxL orelse len' + rem' div curP < minL then nextFrame stack1
                      else
                        nextFrame (Frame (rem', curP, len', revParts', Int.min (rem', maxP)) :: stack1)
                    end
          in
            nextFrame [Frame (n, minP, 0, [], Int.min (n, maxP))]
          end
      end

  fun perms (n : int) : Perm.t stream =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathIter.perms", "n must be >= 0")
    else if n = 0 then Cons (Perm.identity 0, fn () => Nil)
    else
      let
        val initVec = Vector.tabulate (n, fn i => i + 1)
        fun nextPerm (v : int vector) : int vector option =
          let
            fun findI i =
              if i < 0 then NONE
              else if Vector.sub (v, i) < Vector.sub (v, i + 1) then SOME i
              else findI (i - 1)
          in
            case findI (n - 2) of
              NONE => NONE
            | SOME i =>
                let
                  val vi = Vector.sub (v, i)
                  fun findJ j =
                    if Vector.sub (v, j) > vi then j else findJ (j - 1)
                  val j = findJ (n - 1)
                  val vj = Vector.sub (v, j)
                  val nextV = Vector.tabulate (n, fn k =>
                    if k < i then Vector.sub (v, k)
                    else if k = i then vj
                    else
                      let
                        val revIdx = n - 1 - (k - i - 1)
                      in
                        if revIdx = j then vi else Vector.sub (v, revIdx)
                      end)
                in
                  SOME nextV
                end
          end
        fun streamFrom v =
          Cons (Perm.fromImages v, fn () =>
            case nextPerm v of
              NONE => Nil
            | SOME v' => streamFrom v')
      in
        streamFrom initVec
      end

  fun subgroups (opts : {bound : IntInf.int option, exactIndex : bool}) (g : AbelianGroup.t)
      : AbelianGroup.subgroup stream =
    fromList (AbelianGroup.subgroupList opts g)

  fun subsets (n : int, kOpt : int option) : int vector stream =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathIter.subsets", "n must be >= 0")
    else
      let
        fun fixedSize k =
          if k < 0 orelse k > n then Nil
          else if k = 0 then Cons (Vector.fromList [], fn () => Nil)
          else
            let
              val initV = Vector.tabulate (k, fn i => i + 1)
              fun nextSub v =
                let
                  fun findI i =
                    if i < 0 then NONE
                    else if Vector.sub (v, i) < n - k + 1 + i then SOME i
                    else findI (i - 1)
                in
                  case findI (k - 1) of
                    NONE => NONE
                  | SOME i =>
                      let
                        val base = Vector.sub (v, i) + 1
                      in
                        SOME (Vector.tabulate (k, fn j =>
                          if j < i then Vector.sub (v, j) else base + (j - i)))
                      end
                end
              fun streamFrom v =
                Cons (v, fn () =>
                  case nextSub v of
                    NONE => Nil
                  | SOME v' => streamFrom v')
            in
              streamFrom initV
            end
        fun allSizes k =
          if k > n then Nil
          else
            let
              fun chain (fixedSizeStream, kCur) =
                case fixedSizeStream of
                  Nil => allSizes (kCur + 1)
                | Cons (v, rest) => Cons (v, fn () => chain (rest (), kCur))
            in
              chain (fixedSize k, k)
            end
      in
        case kOpt of
          SOME k => fixedSize k
        | NONE => allSizes 0
      end

  fun vecs ({bounds, ordering} : {bounds : (IntInf.int * IntInf.int) vector, ordering : int})
      : IntInf.int vector stream =
    if ordering < 0 orelse ordering > 2 then
      MathError.raiseError (MathError.Domain, "MathIter.vecs", "ordering must be 0, 1, or 2")
    else
      let
        val m = Vector.length bounds
      in
        if m = 0 then Cons (Vector.fromList [], fn () => Nil)
        else
          let
            val step = if ordering = 2 then oneI else zeroI
            val effLo = Array.array (m, zeroI)
            val effHi = Array.array (m, zeroI)
            fun initForward i =
              if i >= m then ()
              else
                let
                  val (lo, _) = Vector.sub (bounds, i)
                  val v =
                    if i = 0 orelse ordering = 0 then lo
                    else IntInf.max (lo, IntInf.+ (Array.sub (effLo, i - 1), step))
                in
                  Array.update (effLo, i, v);
                  initForward (i + 1)
                end
            fun initBackward i =
              if i < 0 then ()
              else
                let
                  val (_, hi) = Vector.sub (bounds, i)
                  val v =
                    if i = m - 1 orelse ordering = 0 then hi
                    else IntInf.min (hi, IntInf.- (Array.sub (effHi, i + 1), step))
                in
                  Array.update (effHi, i, v);
                  initBackward (i - 1)
                end
            val () = initForward 0
            val () = initBackward (m - 1)
            fun checkValid i =
              if i >= m then true
              else if IntInf.> (Array.sub (effLo, i), Array.sub (effHi, i)) then false
              else checkValid (i + 1)
          in
            if not (checkValid 0) then Nil
            else
              let
                val initV = Vector.tabulate (m, fn i => Array.sub (effLo, i))
                fun nextVec (v : IntInf.int vector) : IntInf.int vector option =
                  let
                    fun findI i =
                      if i < 0 then NONE
                      else if IntInf.< (Vector.sub (v, i), Array.sub (effHi, i)) then SOME i
                      else findI (i - 1)
                  in
                    case findI (m - 1) of
                      NONE => NONE
                    | SOME i =>
                        let
                          val arr = Array.tabulate (m, fn j =>
                            if j < i then Vector.sub (v, j)
                            else if j = i then IntInf.+ (Vector.sub (v, i), oneI)
                            else zeroI)
                          fun fillTail j =
                            if j >= m then ()
                            else
                              let
                                val loJ = Array.sub (effLo, j)
                                val valJ =
                                  if ordering = 0 then loJ
                                  else IntInf.max (loJ, IntInf.+ (Array.sub (arr, j - 1), step))
                              in
                                Array.update (arr, j, valJ);
                                fillTail (j + 1)
                              end
                        in
                          fillTail (i + 1);
                          SOME (Array.vector arr)
                        end
                  end
                fun streamFrom v =
                  Cons (v, fn () =>
                    case nextVec v of
                      NONE => Nil
                    | SOME v' => streamFrom v')
              in
                streamFrom initV
              end
          end
      end
end
