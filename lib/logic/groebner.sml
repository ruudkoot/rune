(* Exact coefficient fields (RatField, Gf2Field, PrimeFieldFn), multivariate
   polynomial rings, Buchberger's Groebner basis algorithm with Gebauer-Moeller
   criteria and Sugar selection, canonical reduced bases, cofactor certificates,
   ideal operations, and Term <-> Poly conversion (docs/plans/lib/logic.md, M12). *)

(* RatField: exact arbitrary-precision rational field Q.

   Implements: COEFF_FIELD *)
structure RatField :> COEFF_FIELD =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* Invariant: (n, d) with d > 0, gcd(|n|, d) = 1, and n = 0 => d = 1. *)
  type t = IntInf.int * IntInf.int

  fun gcdPos (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if b = zeroI then a
    else gcdPos (b, IntInf.rem (a, b))

  fun mkRat (n : IntInf.int, d : IntInf.int) : t =
    if d = zeroI then
      raise Signature.LogicError "RatField: division by zero"
    else if n = zeroI then
      (zeroI, oneI)
    else
      let
        val (n1, d1) =
          if IntInf.< (d, zeroI) then (IntInf.~ n, IntInf.~ d)
          else (n, d)
        val g = gcdPos (IntInf.abs n1, d1)
      in
        if g = oneI then (n1, d1)
        else (IntInf.quot (n1, g), IntInf.quot (d1, g))
      end

  val zero : t = (zeroI, oneI)
  val one : t = (oneI, oneI)

  fun fromInt (n : IntInf.int) : t = (n, oneI)

  fun isZero ((n, _) : t) : bool = (n = zeroI)

  fun add ((n1, d1) : t, (n2, d2) : t) : t =
    if n1 = zeroI then (n2, d2)
    else if n2 = zeroI then (n1, d1)
    else if d1 = d2 then
      if d1 = oneI then (IntInf.+ (n1, n2), oneI)
      else mkRat (IntInf.+ (n1, n2), d1)
    else
      let
        val g = gcdPos (d1, d2)
        val d1' = IntInf.quot (d1, g)
        val d2' = IntInf.quot (d2, g)
        val num = IntInf.+ (IntInf.* (n1, d2'), IntInf.* (n2, d1'))
        val den = IntInf.* (d1', d2)
      in
        mkRat (num, den)
      end

  fun neg ((n, d) : t) : t = (IntInf.~ n, d)

  fun sub (a : t, b : t) : t = add (a, neg b)

  fun mul ((n1, d1) : t, (n2, d2) : t) : t =
    if n1 = zeroI orelse n2 = zeroI then zero
    else
      let
        val g1 = gcdPos (IntInf.abs n1, d2)
        val g2 = gcdPos (IntInf.abs n2, d1)
        val n1' = if g1 = oneI then n1 else IntInf.quot (n1, g1)
        val d2' = if g1 = oneI then d2 else IntInf.quot (d2, g1)
        val n2' = if g2 = oneI then n2 else IntInf.quot (n2, g2)
        val d1' = if g2 = oneI then d1 else IntInf.quot (d1, g2)
      in
        (IntInf.* (n1', n2'), IntInf.* (d1', d2'))
      end

  fun inv ((n, d) : t) : t =
    if n = zeroI then
      raise Signature.LogicError "RatField.inv: division by zero"
    else if IntInf.< (n, zeroI) then
      (IntInf.~ d, IntInf.~ n)
    else
      (d, n)

  fun divF (a : t, b : t) : t = mul (a, inv b)

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun toString ((n, d) : t) : string =
    if d = oneI then intInfToAscii n
    else intInfToAscii n ^ "/" ^ IntInf.toString d

  fun compare ((n1, d1) : t, (n2, d2) : t) : order =
    IntInf.compare (IntInf.* (n1, d2), IntInf.* (n2, d1))
end

(* Gf2Field: finite prime field GF(2).

   Implements: COEFF_FIELD *)
structure Gf2Field :> COEFF_FIELD =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val twoI : IntInf.int = IntInf.fromInt 2

  type t = bool

  val zero : t = false
  val one : t = true

  fun fromInt (n : IntInf.int) : t =
    IntInf.mod (n, twoI) <> zeroI

  fun isZero (x : t) : bool = not x

  fun add (a : t, b : t) : t = (a <> b)
  fun sub (a : t, b : t) : t = (a <> b)
  fun neg (a : t) : t = a
  fun mul (a : t, b : t) : t = (a andalso b)

  fun inv true = true
    | inv false = raise Signature.LogicError "Gf2Field.inv: division by zero"

  fun divF (a, true) = a
    | divF (_, false) = raise Signature.LogicError "Gf2Field.divF: division by zero"

  fun toString false = "0"
    | toString true = "1"

  fun compare (false, false) = EQUAL
    | compare (false, true) = LESS
    | compare (true, false) = GREATER
    | compare (true, true) = EQUAL
end

(* PrimeFieldFn: finite prime field GF(p).

   Implements: COEFF_FIELD *)
functor PrimeFieldFn (val modulus : IntInf.int) :> COEFF_FIELD =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  val smallPrimes : IntInf.int list =
    List.map IntInf.fromInt
      [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41,
       43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]

  fun modPow (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (b, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then
                IntInf.rem (IntInf.* (acc, b), m)
              else acc
            val b' = IntInf.rem (IntInf.* (b, b), m)
          in
            go (b', IntInf.~>> (e, 0w1), acc')
          end
    in
      go (IntInf.rem (base, m), exp, oneI)
    end

  fun factorTwos (d : IntInf.int, s : int) : IntInf.int * int =
    if IntInf.andb (d, oneI) = zeroI then
      factorTwos (IntInf.~>> (d, 0w1), s + 1)
    else
      (d, s)

  fun passesWitness (n : IntInf.int, d : IntInf.int, s : int, a : IntInf.int) : bool =
    if IntInf.>= (a, n) then true
    else
      let
        val x0 = modPow (a, d, n)
        val nm1 = IntInf.- (n, oneI)
        fun sqLoop (x, r) =
          if r >= s then false
          else
            let
              val x' = IntInf.rem (IntInf.* (x, x), n)
            in
              if x' = nm1 then true
              else if x' = oneI then false
              else sqLoop (x', r + 1)
            end
      in
        if x0 = oneI orelse x0 = nm1 then true
        else sqLoop (x0, 1)
      end

  fun isPrime (n : IntInf.int) : bool =
    if IntInf.< (n, twoI) then false
    else
      let
        fun checkSmall [] =
              if IntInf.< (n, IntInf.fromInt 10201) then true
              else
                let
                  val (d, s) = factorTwos (IntInf.- (n, oneI), 0)
                in
                  List.all (fn a => passesWitness (n, d, s, a)) smallPrimes
                end
          | checkSmall (p :: ps) =
              if n = p then true
              else if IntInf.rem (n, p) = zeroI then false
              else checkSmall ps
      in
        checkSmall smallPrimes
      end

  (* Primality is checked once at functor application and enforced on every
     field operation so invalid moduli raise Signature.LogicError cleanly
     inside Standard ML '97 test harnesses. *)
  val validModulus : bool = isPrime modulus

  fun ensurePrime (opName : string) : unit =
    if validModulus then ()
    else
      raise Signature.LogicError
        ("PrimeFieldFn." ^ opName ^ ": modulus " ^ intInfToAscii modulus ^ " is not a prime >= 2")

  type t = IntInf.int

  val zero : t = zeroI
  val one : t = oneI

  fun fromInt (n : IntInf.int) : t =
    (ensurePrime "fromInt"; IntInf.mod (n, modulus))

  fun isZero (x : t) : bool =
    (ensurePrime "isZero"; x = zeroI)

  fun add (a : t, b : t) : t =
    let
      val () = ensurePrime "add"
      val s = IntInf.+ (a, b)
    in
      if IntInf.>= (s, modulus) then IntInf.- (s, modulus) else s
    end

  fun sub (a : t, b : t) : t =
    let
      val () = ensurePrime "sub"
      val d = IntInf.- (a, b)
    in
      if IntInf.< (d, zeroI) then IntInf.+ (d, modulus) else d
    end

  fun neg (a : t) : t =
    let
      val () = ensurePrime "neg"
    in
      if a = zeroI then zeroI else IntInf.- (modulus, a)
    end

  fun mul (a : t, b : t) : t =
    (ensurePrime "mul"; IntInf.mod (IntInf.* (a, b), modulus))

  fun extGcd (r0 : IntInf.int, r1 : IntInf.int, t0 : IntInf.int, t1 : IntInf.int)
      : IntInf.int * IntInf.int =
    if r1 = zeroI then (r0, t0)
    else
      let
        val (q, r2) = IntInf.quotRem (r0, r1)
      in
        extGcd (r1, r2, t1, IntInf.- (t0, IntInf.* (q, t1)))
      end

  fun inv (a : t) : t =
    let
      val () = ensurePrime "inv"
    in
      if a = zeroI then
        raise Signature.LogicError "PrimeFieldFn.inv: division by zero"
      else
        let
          val (g, tVal) = extGcd (modulus, a, zeroI, oneI)
        in
          if g <> oneI then
            raise Signature.LogicError "PrimeFieldFn.inv: element is not invertible"
          else
            IntInf.mod (tVal, modulus)
        end
    end

  fun divF (a : t, b : t) : t =
    (ensurePrime "divF"; mul (a, inv b))

  fun toString (a : t) : string =
    (ensurePrime "toString"; IntInf.toString a)

  fun compare (a : t, b : t) : order =
    (ensurePrime "compare"; IntInf.compare (a, b))
end

(* GroebnerFn: Buchberger Groebner bases over an exact coefficient field.

   Implements: GROEBNER *)
functor GroebnerFn (structure F : COEFF_FIELD) :> GROEBNER where type coeff = F.t =
struct
  type coeff = F.t
  type mono = int vector

  datatype mono_order =
      Lex
    | GrLex
    | GrevLex
    | Block of int * mono_order * mono_order
    | Weighted of int vector * mono_order

  type ring = {vars : string vector, order : mono_order}

  type term = coeff * mono
  type poly = {ring : ring, terms : term list}

  type budget = {
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  type cofactor_cert = {
    dividend : poly,
    divisors : poly list,
    quotients : poly list,
    remainder : poly
  }

  datatype basis_result =
      ReducedBasis of {
        basis : poly list,
        sPolysReduced : int,
        criteriaSkipped : int
      }
    | BasisBudgetExhausted of {
        partialBasis : poly list,
        sPolysReduced : int,
        reason : string
      }

  type ring_encoding = {
    sign : Signature.t,
    ringSort : Signature.sort_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id,
    addSym : Signature.symbol_id,
    negSym : Signature.symbol_id option,
    subSym : Signature.symbol_id option,
    mulSym : Signature.symbol_id
  }

  val defaultBudget : budget = {
    maxSPolys = 5000,
    maxBasisSize = 256,
    maxDegree = 64,
    maxTerms = 20000
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val twoI : IntInf.int = IntInf.fromInt 2
  val tenI : IntInf.int = IntInf.fromInt 10

  (* ---- Ring, Order & Budget Validation ---- *)

  fun validateOrder (n : int, ord : mono_order) : unit =
    case ord of
      Lex => ()
    | GrLex => ()
    | GrevLex => ()
    | Block (k, o1, o2) =>
        if k < 0 orelse k > n then
          raise Signature.LogicError
            ("Groebner: Block split " ^ Int.toString k
             ^ " out of range 0.." ^ Int.toString n)
        else
          (validateOrder (k, o1); validateOrder (n - k, o2))
    | Weighted (w, tie) =>
        if Vector.length w <> n then
          raise Signature.LogicError
            ("Groebner: Weighted vector length " ^ Int.toString (Vector.length w)
             ^ " does not match numVars " ^ Int.toString n)
        else
          let
            fun checkWeights i =
              if i >= n then ()
              else if Vector.sub (w, i) <= 0 then
                raise Signature.LogicError
                  ("Groebner: weight at index " ^ Int.toString i ^ " must be > 0")
              else checkWeights (i + 1)
          in
            checkWeights 0;
            validateOrder (n, tie)
          end

  fun validateRing (r : ring) : unit =
    let
      (* Touch F so invalid PrimeFieldFn moduli are caught on every ring entry point. *)
      val _ = F.isZero F.zero
      val vars = #vars r
      val n = Vector.length vars
      fun checkDistinct i =
        if i >= n then ()
        else
          let
            val vi = Vector.sub (vars, i)
            val () =
              if String.size vi = 0 then
                raise Signature.LogicError "Groebner: ring variable name must be non-empty"
              else ()
            fun checkAgainst j =
              if j >= n then ()
              else if Vector.sub (vars, j) = vi then
                raise Signature.LogicError
                  ("Groebner: duplicate ring variable name \"" ^ vi ^ "\"")
              else checkAgainst (j + 1)
          in
            checkAgainst (i + 1);
            checkDistinct (i + 1)
          end
    in
      checkDistinct 0;
      validateOrder (n, #order r)
    end

  fun validateBudget (bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      raise Signature.LogicError "Groebner: budget limits must be non-negative"
    else ()

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun equalOrder (Lex, Lex) = true
    | equalOrder (GrLex, GrLex) = true
    | equalOrder (GrevLex, GrevLex) = true
    | equalOrder (Block (k1, a1, b1), Block (k2, a2, b2)) =
        k1 = k2 andalso equalOrder (a1, a2) andalso equalOrder (b1, b2)
    | equalOrder (Weighted (w1, t1), Weighted (w2, t2)) =
        equalIntVec (w1, w2) andalso equalOrder (t1, t2)
    | equalOrder _ = false

  fun equalRing (r1 : ring, r2 : ring) : bool =
    equalStringVec (#vars r1, #vars r2) andalso equalOrder (#order r1, #order r2)

  fun requireSameRing (where_ : string, r1 : ring, r2 : ring) : unit =
    if equalRing (r1, r2) then ()
    else
      raise Signature.LogicError
        ("Groebner." ^ where_ ^ ": polynomials belong to different rings")

  (* ---- Monomial Operations & Monomial Orders ---- *)

  fun validateMono (n : int, m : mono) : unit =
    if Vector.length m <> n then
      raise Signature.LogicError
        ("Groebner: monomial length " ^ Int.toString (Vector.length m)
         ^ " does not match ring numVars " ^ Int.toString n)
    else
      let
        fun go i =
          if i >= n then ()
          else if Vector.sub (m, i) < 0 then
            raise Signature.LogicError "Groebner: monomial exponent must be >= 0"
          else go (i + 1)
      in
        go 0
      end

  fun zeroMono (n : int) : mono =
    Vector.tabulate (n, fn _ => 0)

  fun unitMono (n : int, idx : int) : mono =
    Vector.tabulate (n, fn i => if i = idx then 1 else 0)

  fun monoDegSlice (m : mono, start : int, len : int) : int =
    let
      val stop = start + len
      fun go (i, acc) =
        if i >= stop then acc
        else go (i + 1, acc + Vector.sub (m, i))
    in
      go (start, 0)
    end

  fun monoDeg (m : mono) : int =
    monoDegSlice (m, 0, Vector.length m)

  fun equalMono (a : mono, b : mono) : bool =
    equalIntVec (a, b)

  fun monoDivides (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1)
    in
      go 0
    end

  fun monoCoprime (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else
          (Vector.sub (a, i) = 0 orelse Vector.sub (b, i) = 0)
          andalso go (i + 1)
    in
      go 0
    end

  fun monoMul (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun monoDiv (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))

  fun monoLcm (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))

  fun compareLexSlice (a : mono, b : mono, start : int, len : int) : order =
    let
      val stop = start + len
      fun go i =
        if i >= stop then EQUAL
        else
          let
            val ai = Vector.sub (a, i)
            val bi = Vector.sub (b, i)
          in
            if ai < bi then LESS
            else if ai > bi then GREATER
            else go (i + 1)
          end
    in
      go start
    end

  fun compareGrevLexSlice (a : mono, b : mono, start : int, len : int) : order =
    let
      val degA = monoDegSlice (a, start, len)
      val degB = monoDegSlice (b, start, len)
    in
      if degA < degB then LESS
      else if degA > degB then GREATER
      else
        let
          fun go i =
            if i < start then EQUAL
            else
              let
                val ai = Vector.sub (a, i)
                val bi = Vector.sub (b, i)
              in
                if ai < bi then GREATER
                else if ai > bi then LESS
                else go (i - 1)
              end
        in
          go (start + len - 1)
        end
    end

  fun compareOrderSlice (ord : mono_order, a : mono, b : mono, start : int, len : int) : order =
    case ord of
      Lex => compareLexSlice (a, b, start, len)
    | GrLex =>
        let
          val degA = monoDegSlice (a, start, len)
          val degB = monoDegSlice (b, start, len)
        in
          if degA < degB then LESS
          else if degA > degB then GREATER
          else compareLexSlice (a, b, start, len)
        end
    | GrevLex => compareGrevLexSlice (a, b, start, len)
    | Block (k, o1, o2) =>
        (case compareOrderSlice (o1, a, b, start, k) of
           EQUAL => compareOrderSlice (o2, a, b, start + k, len - k)
         | res => res)
    | Weighted (w, tie) =>
        let
          fun wDeg (m : mono) : IntInf.int =
            let
              fun go (j, acc) =
                if j >= len then acc
                else
                  let
                    val prod = IntInf.* (IntInf.fromInt (Vector.sub (w, j)),
                                         IntInf.fromInt (Vector.sub (m, start + j)))
                  in
                    go (j + 1, IntInf.+ (acc, prod))
                  end
            in
              go (0, zeroI)
            end
        in
          case IntInf.compare (wDeg a, wDeg b) of
            EQUAL => compareOrderSlice (tie, a, b, start, len)
          | res => res
        end

  fun compareMono (ord : mono_order) (a : mono, b : mono) : order =
    compareOrderSlice (ord, a, b, 0, Vector.length a)

  (* ---- Sparse Canonical Term-List Arithmetic ---- *)

  fun addTerms (cmp : mono * mono -> order) (xs : term list, ys : term list) : term list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            (case cmp (ma, mb) of
               GREATER => go (arest, b :: brest, a :: acc)
             | LESS => go (a :: arest, brest, b :: acc)
             | EQUAL =>
                 let
                   val c = F.add (ca, cb)
                 in
                   if F.isZero c then go (arest, brest, acc)
                   else go (arest, brest, (c, ma) :: acc)
                 end)
    in
      go (xs, ys, [])
    end

  fun negTerms (xs : term list) : term list =
    List.map (fn (c, m) => (F.neg c, m)) xs

  fun subTerms (cmp : mono * mono -> order) (xs : term list, ys : term list) : term list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, negTerms bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            (case cmp (ma, mb) of
               GREATER => go (arest, b :: brest, a :: acc)
             | LESS => go (a :: arest, brest, (F.neg cb, mb) :: acc)
             | EQUAL =>
                 let
                   val c = F.sub (ca, cb)
                 in
                   if F.isZero c then go (arest, brest, acc)
                   else go (arest, brest, (c, ma) :: acc)
                 end)
    in
      go (xs, ys, [])
    end

  fun scaleTerms (c : coeff, xs : term list) : term list =
    if F.isZero c then []
    else if c = F.one then xs
    else List.map (fn (ci, mi) => (F.mul (c, ci), mi)) xs

  (* Multiplication by a single nonzero term preserves strict descending order. *)
  fun mulTermTerms (c : coeff, m : mono, ts : term list) : term list =
    if F.isZero c then []
    else
      let
        val isOneC = (c = F.one)
        fun go ([], acc) = List.rev acc
          | go ((ci, mi) :: rest, acc) =
              let
                val c' = if isOneC then ci else F.mul (c, ci)
              in
                go (rest, (c', monoMul (m, mi)) :: acc)
              end
      in
        go (ts, [])
      end

  fun mergeTermLists (cmp : mono * mono -> order) (lists : term list list) : term list =
    let
      fun pairMerge ([], acc) = acc
        | pairMerge ([x], acc) = x :: acc
        | pairMerge (x :: y :: rest, acc) =
            pairMerge (rest, addTerms cmp (x, y) :: acc)
      fun loop [] = []
        | loop [x] = x
        | loop ls = loop (pairMerge (ls, []))
    in
      loop lists
    end

  fun mulTerms (cmp : mono * mono -> order) (xs : term list, ys : term list) : term list =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | ([(cx, mx)], _) => mulTermTerms (cx, mx, ys)
    | (_, [(cy, my)]) => mulTermTerms (cy, my, xs)
    | _ =>
        let
          val (outer, inner) =
            if List.length xs <= List.length ys then (xs, ys) else (ys, xs)
          val products =
            List.map (fn (c, m) => mulTermTerms (c, m, inner)) outer
        in
          mergeTermLists cmp products
        end

  fun makeMonicTerms (ts : term list) : term list =
    case ts of
      [] => []
    | (lc, _) :: _ =>
        if lc = F.one then ts else scaleTerms (F.inv lc, ts)

  fun normalizeRawTerms (cmp : mono * mono -> order) (raw : term list) : term list =
    let
      val filtered = List.filter (fn (c, _) => not (F.isZero c)) raw
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort xs =
            let
              val (l, r) = split (xs, [], [])
            in
              addTerms cmp (sort l, sort r)
            end
    in
      sort filtered
    end

  fun termsStats (ts : term list) : int * int =
    let
      fun go ([], cnt, maxD) = (cnt, maxD)
        | go ((_, m) :: rest, cnt, maxD) =
            let
              val d = monoDeg m
            in
              go (rest, cnt + 1, if d > maxD then d else maxD)
            end
    in
      go (ts, 0, ~1)
    end

  fun totalDegTerms (ts : term list) : int =
    #2 (termsStats ts)

  (* ---- Public Polynomial Constructors & Arithmetic ---- *)

  fun zeroPoly (r : ring) : poly =
    (validateRing r; {ring = r, terms = []})

  fun constPoly (r : ring, c : coeff) : poly =
    let
      val () = validateRing r
    in
      if F.isZero c then {ring = r, terms = []}
      else {ring = r, terms = [(c, zeroMono (Vector.length (#vars r)))]}
    end

  fun varPoly (r : ring, idx : int) : poly =
    let
      val () = validateRing r
      val n = Vector.length (#vars r)
    in
      if idx < 0 orelse idx >= n then
        raise Signature.LogicError
          ("Groebner.varPoly: variable index " ^ Int.toString idx ^ " out of bounds")
      else
        {ring = r, terms = [(F.one, unitMono (n, idx))]}
    end

  fun fromTerms (r : ring, rawTerms : (coeff * mono) list) : poly =
    let
      val () = validateRing r
      val n = Vector.length (#vars r)
      val () = List.app (fn (_, m) => validateMono (n, m)) rawTerms
      val cmp = compareMono (#order r)
    in
      {ring = r, terms = normalizeRawTerms cmp rawTerms}
    end

  fun toTerms (p : poly) : (coeff * mono) list = #terms p

  fun isZeroPoly (p : poly) : bool = List.null (#terms p)

  fun equalTerms ([], []) = true
    | equalTerms ((c1, m1) :: xs, (c2, m2) :: ys) =
        c1 = c2 andalso equalMono (m1, m2) andalso equalTerms (xs, ys)
    | equalTerms _ = false

  fun equalPoly (p : poly, q : poly) : bool =
    equalRing (#ring p, #ring q) andalso equalTerms (#terms p, #terms q)

  fun totalDegree (p : poly) : int =
    totalDegTerms (#terms p)

  fun leadingTerm (p : poly) : (coeff * mono) option =
    case #terms p of
      [] => NONE
    | lt :: _ => SOME lt

  fun addPoly (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("addPoly", r, #ring q)
    in
      {ring = r, terms = addTerms (compareMono (#order r)) (#terms p, #terms q)}
    end

  fun subPoly (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("subPoly", r, #ring q)
    in
      {ring = r, terms = subTerms (compareMono (#order r)) (#terms p, #terms q)}
    end

  fun negPoly (p : poly) : poly =
    {ring = #ring p, terms = negTerms (#terms p)}

  fun mulPoly (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("mulPoly", r, #ring q)
    in
      {ring = r, terms = mulTerms (compareMono (#order r)) (#terms p, #terms q)}
    end

  fun scalePoly (c : coeff, p : poly) : poly =
    {ring = #ring p, terms = scaleTerms (c, #terms p)}

  fun makeMonic (p : poly) : poly =
    {ring = #ring p, terms = makeMonicTerms (#terms p)}

  fun sPolynomial (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("sPolynomial", r, #ring q)
      val cmp = compareMono (#order r)
    in
      case (#terms p, #terms q) of
        ([], _) =>
          raise Signature.LogicError "Groebner.sPolynomial: zero polynomial argument"
      | (_, []) =>
          raise Signature.LogicError "Groebner.sPolynomial: zero polynomial argument"
      | ((lcP, lmP) :: tailP, (lcQ, lmQ) :: tailQ) =>
          let
            val lcmM = monoLcm (lmP, lmQ)
            val mP = monoDiv (lcmM, lmP)
            val mQ = monoDiv (lcmM, lmQ)
            val lhs = mulTermTerms (F.inv lcP, mP, tailP)
            val rhs = mulTermTerms (F.inv lcQ, mQ, tailQ)
          in
            {ring = r, terms = subTerms cmp (lhs, rhs)}
          end
    end

  (* ---- Certified Multivariate Division ---- *)

  fun divmodTerms (cmp : mono * mono -> order, fTerms : term list, gsTerms : term list list)
      : term list list * term list =
    let
      val s = List.length gsTerms
      val divs : (coeff * mono * int * term list) option vector =
        Vector.fromList
          (List.map
             (fn ts =>
                case ts of
                  [] => NONE
                | (lc, lm) :: tail => SOME (lc, lm, monoDeg lm, tail))
             gsTerms)
      val revQs : term list Array.array = Array.array (s, [])

      fun findDiv (lmP : mono, lmDegP : int, i : int)
          : (int * coeff * mono * term list) option =
        if i >= s then NONE
        else
          case Vector.sub (divs, i) of
            NONE => findDiv (lmP, lmDegP, i + 1)
          | SOME (lcG, lmG, lmDegG, tailG) =>
              if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                SOME (i, lcG, lmG, tailG)
              else
                findDiv (lmP, lmDegP, i + 1)

      fun loop ([], revRem) =
            (List.tabulate (s, fn i => List.rev (Array.sub (revQs, i))),
             List.rev revRem)
        | loop ((lt as (lcP, lmP)) :: restP, revRem) =
            (case findDiv (lmP, monoDeg lmP, 0) of
               NONE => loop (restP, lt :: revRem)
             | SOME (i, lcG, lmG, tailG) =>
                 let
                   val qCoeff = if lcG = F.one then lcP else F.divF (lcP, lcG)
                   val qMono = monoDiv (lmP, lmG)
                   val () = Array.update (revQs, i, (qCoeff, qMono) :: Array.sub (revQs, i))
                   val subtrahend = mulTermTerms (qCoeff, qMono, tailG)
                 in
                   loop (subTerms cmp (restP, subtrahend), revRem)
                 end)
    in
      loop (fTerms, [])
    end

  fun divmodWithCofactors (f : poly, gs : poly list) : cofactor_cert =
    let
      val r = #ring f
      val () = List.app (fn g => requireSameRing ("divmodWithCofactors", r, #ring g)) gs
      val cmp = compareMono (#order r)
      val (qTermsList, remTerms) =
        divmodTerms (cmp, #terms f, List.map (fn g => #terms g) gs)
    in
      {
        dividend = f,
        divisors = gs,
        quotients = List.map (fn ts => {ring = r, terms = ts}) qTermsList,
        remainder = {ring = r, terms = remTerms}
      }
    end

  fun verifyCofactorCert (cert : cofactor_cert) : bool =
    let
      val dividend = #dividend cert
      val r = #ring dividend
      val divisors = #divisors cert
      val quotients = #quotients cert
      val remainder = #remainder cert
      fun allSameRing [] = true
        | allSameRing (p :: ps) = equalRing (#ring p, r) andalso allSameRing ps
    in
      List.length divisors = List.length quotients
      andalso equalRing (#ring remainder, r)
      andalso allSameRing divisors
      andalso allSameRing quotients
      andalso
        let
          fun accum ([], [], acc) = acc
            | accum (q :: qs, g :: gs, acc) =
                if isZeroPoly q orelse isZeroPoly g then accum (qs, gs, acc)
                else accum (qs, gs, addPoly (acc, mulPoly (q, g)))
            | accum (_, _, acc) = acc
          val reconstructed = accum (quotients, divisors, remainder)
        in
          equalPoly (dividend, reconstructed)
        end
    end

  (* ---- Buchberger Engine: Gebauer-Moeller Criteria + Sugar Strategy ---- *)

  type basis_entry = {
    id : int,
    terms : term list,
    lm : mono,
    lmDeg : int,
    numTerms : int,
    sugar : int,
    cofs : term list vector option
  }

  type crit_pair = {
    i : int,
    j : int,
    lcm : mono,
    lcmDeg : int,
    sugar : int,
    pairId : int
  }

  datatype 'a bounded_step =
      StepOk of 'a
    | StepExhausted of string

  datatype buchberger_out =
      BComplete of {
        active : basis_entry list,
        sPolysReduced : int,
        criteriaSkipped : int
      }
    | BExhausted of {
        partial : basis_entry list,
        sPolysReduced : int,
        reason : string
      }

  fun comparePair (a : crit_pair, b : crit_pair) : order =
    case Int.compare (#sugar a, #sugar b) of
      EQUAL =>
        (case Int.compare (#lcmDeg a, #lcmDeg b) of
           EQUAL => Int.compare (#pairId a, #pairId b)
         | ord => ord)
    | ord => ord

  fun popMinPair (pairs : crit_pair list) : (crit_pair * crit_pair list) option =
    case pairs of
      [] => NONE
    | p0 :: rest0 =>
        let
          fun findMin (best, [], acc) = (best, acc)
            | findMin (best, p :: ps, acc) =
                (case comparePair (p, best) of
                   LESS => findMin (p, ps, best :: acc)
                 | _ => findMin (best, ps, p :: acc))
        in
          SOME (findMin (p0, rest0, []))
        end

  (* Insert basis id into activeG sorted by ascending (lmDeg, numTerms, id)
     so low-degree sparse reducers are tried first. *)
  fun insertActiveSorted (getEntry : int -> basis_entry, gid : int, active : int list) : int list =
    let
      val eNew = getEntry gid
      val degNew = #lmDeg eNew
      val lenNew = #numTerms eNew
      fun go [] = [gid]
        | go (x :: xs) =
            let
              val ex = getEntry x
            in
              if degNew < #lmDeg ex
                 orelse (degNew = #lmDeg ex andalso lenNew <= #numTerms ex)
              then gid :: x :: xs
              else x :: go xs
            end
    in
      go active
    end

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun merge ([], bs, acc) = List.revAppend (acc, bs)
        | merge (as0, [], acc) = List.revAppend (acc, as0)
        | merge (a :: arest, b :: brest, acc) =
            (case cmp (a, b) of
               GREATER => merge (a :: arest, brest, b :: acc)
             | _ => merge (arest, b :: brest, a :: acc))
      fun sort [] = []
        | sort [x] = [x]
        | sort ls =
            let
              val (l, r) = split (ls, [], [])
            in
              merge (sort l, sort r, [])
            end
    in
      sort xs
    end

  fun runBuchberger (bdg : budget, r : ring, gens : poly list, trackCofs : bool)
      : buchberger_out =
    let
      val nVars = Vector.length (#vars r)
      val cmp = compareMono (#order r)
      val mOrig = List.length gens
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg
      val maxCofTerms = Int.max (maxTerms * 10, 40000)

      (* Growable table of all basis entries ever created, indexed by id. *)
      val storeRef : basis_entry option Array.array ref = ref (Array.array (32, NONE))
      val nextEntryId : int ref = ref 0
      val nextPairId : int ref = ref 0
      val sPolysReduced : int ref = ref 0
      val criteriaSkipped : int ref = ref 0

      fun getEntry (id : int) : basis_entry =
        case Array.sub (!storeRef, id) of
          SOME e => e
        | NONE => raise Signature.LogicError "Groebner: internal basis entry lookup error"

      fun addEntry (terms : term list, sugar : int, cofs : term list vector option) : basis_entry =
        let
          val id = !nextEntryId
          val () = nextEntryId := id + 1
          val arr = !storeRef
          val cap = Array.length arr
          val arr' =
            if id < cap then arr
            else
              let
                val newArr : basis_entry option Array.array = Array.array (cap * 2, NONE)
                fun copy i =
                  if i >= cap then ()
                  else (Array.update (newArr, i, Array.sub (arr, i)); copy (i + 1))
              in
                copy 0;
                storeRef := newArr;
                newArr
              end
          val lm =
            case terms of
              (_, m) :: _ => m
            | [] => raise Signature.LogicError "Groebner: internal zero basis entry"
          val e : basis_entry = {
            id = id,
            terms = terms,
            lm = lm,
            lmDeg = monoDeg lm,
            numTerms = List.length terms,
            sugar = sugar,
            cofs = cofs
          }
        in
          Array.update (arr', id, SOME e);
          e
        end

      fun activeEntries (active : int list) : basis_entry list =
        List.map getEntry active

      fun activeTotalTerms (active : int list) : int =
        List.foldl (fn (gid, acc) => acc + #numTerms (getEntry gid)) 0 active

      (* Normal form reduction modulo activeG with budget guards and optional
         per-reducer quotient logging (only materialized if remainder <> 0). *)
      fun reduceWithLog (pTerms : term list, initSugar : int, active : int list)
          : (term list * int * (int * term list) list) bounded_step =
        let
          val (initCnt, initMaxDeg) = termsStats pTerms
        in
          if initMaxDeg > maxDegree then
            StepExhausted "maxDegree limit exceeded"
          else if initCnt > maxTerms then
            StepExhausted "maxTerms limit exceeded"
          else
            let
              val activeVec : basis_entry vector = Vector.fromList (List.map getEntry active)
              val aLen = Vector.length activeVec
              val revQs : term list Array.array =
                Array.array (if trackCofs then aLen else 0, [])

              fun findReducer (lmP : mono, lmDegP : int, k : int) : (int * basis_entry) option =
                if k >= aLen then NONE
                else
                  let
                    val e = Vector.sub (activeVec, k)
                  in
                    if #lmDeg e <= lmDegP andalso monoDivides (#lm e, lmP) then
                      SOME (k, e)
                    else
                      findReducer (lmP, lmDegP, k + 1)
                  end

              fun collectQuotients () : (int * term list) list =
                if not trackCofs then []
                else
                  let
                    fun go (k, acc) =
                      if k < 0 then acc
                      else
                        case Array.sub (revQs, k) of
                          [] => go (k - 1, acc)
                        | rq => go (k - 1, (#id (Vector.sub (activeVec, k)), List.rev rq) :: acc)
                  in
                    go (aLen - 1, [])
                  end

              fun loop ([], revRem, _, sugar) =
                    StepOk (List.rev revRem, sugar, collectQuotients ())
                | loop ((lt as (lcP, lmP)) :: restP, revRem, remCount, sugar) =
                    let
                      val lmDegP = monoDeg lmP
                    in
                      if lmDegP > maxDegree then
                        StepExhausted "maxDegree limit exceeded"
                      else
                        case findReducer (lmP, lmDegP, 0) of
                          NONE =>
                            let
                              val remCount' = remCount + 1
                            in
                              if remCount' > maxTerms then
                                StepExhausted "maxTerms limit exceeded"
                              else
                                loop (restP, lt :: revRem, remCount', sugar)
                            end
                        | SOME (k, e) =>
                            let
                              val mQuot = monoDiv (lmP, #lm e)
                              val qDeg = lmDegP - #lmDeg e
                              val sugar' = Int.max (sugar, #sugar e + qDeg)
                              val () =
                                if trackCofs then
                                  Array.update (revQs, k, (lcP, mQuot) :: Array.sub (revQs, k))
                                else ()
                              val tailE =
                                case #terms e of
                                  _ :: tlE => tlE
                                | [] => []
                              val subtrahend = mulTermTerms (lcP, mQuot, tailE)
                              val p' = subTerms cmp (restP, subtrahend)
                              val (cnt', maxDeg') = termsStats p'
                            in
                              if maxDeg' > maxDegree then
                                StepExhausted "maxDegree limit exceeded"
                              else if remCount + cnt' > maxTerms then
                                StepExhausted "maxTerms limit exceeded"
                              else
                                loop (p', revRem, remCount, sugar')
                            end
                    end
            in
              loop (pTerms, [], 0, initSugar)
            end
        end

      (* Combine cofactor vector: baseCofs - sum_{(gid, q)} q * cofs(gid),
         then scale by invLc. Enforces maxCofTerms guard. *)
      fun finishCofactors
          (baseCofs : term list vector,
           usedQs : (int * term list) list,
           invLc : coeff) : term list vector bounded_step =
        let
          val accArr : term list Array.array =
            Array.tabulate (mOrig, fn j => Vector.sub (baseCofs, j))

          fun applyQs [] = StepOk ()
            | applyQs ((gid, qTerms) :: rest) =
                (case #cofs (getEntry gid) of
                   NONE => applyQs rest
                 | SOME gCofs =>
                     let
                       fun updateCols j =
                         if j >= mOrig then StepOk ()
                         else
                           let
                             val gj = Vector.sub (gCofs, j)
                           in
                             if List.null gj then updateCols (j + 1)
                             else
                               let
                                 val prod = mulTerms cmp (qTerms, gj)
                                 val updated = subTerms cmp (Array.sub (accArr, j), prod)
                               in
                                 if List.length updated > maxCofTerms then
                                   StepExhausted "maxTerms limit exceeded in cofactor certificate"
                                 else
                                   (Array.update (accArr, j, updated); updateCols (j + 1))
                               end
                           end
                     in
                       case updateCols 0 of
                         StepOk () => applyQs rest
                       | StepExhausted msg => StepExhausted msg
                     end)
        in
          case applyQs usedQs of
            StepExhausted msg => StepExhausted msg
          | StepOk () =>
              let
                val totalLen = ref 0
                fun checkScale j =
                  if j >= mOrig then StepOk ()
                  else
                    let
                      val scaled = scaleTerms (invLc, Array.sub (accArr, j))
                      val () = totalLen := !totalLen + List.length scaled
                    in
                      if !totalLen > maxCofTerms then
                        StepExhausted "maxTerms limit exceeded in cofactor certificate"
                      else
                        (Array.update (accArr, j, scaled); checkScale (j + 1))
                    end
              in
                case checkScale 0 of
                  StepExhausted msg => StepExhausted msg
                | StepOk () => StepOk (Array.vector accArr)
              end
        end

      (* Gebauer-Moeller (1988) UPDATE(activeG, pairs, newEntry). *)
      fun gmUpdate (newEntry : basis_entry, active : int list, pairs : crit_pair list)
          : int list * crit_pair list =
        let
          val t = #id newEntry
          val lmT = #lm newEntry
          val lmDegT = #lmDeg newEntry
          val sugT = #sugar newEntry

          val candidates : (int * mono * bool) list =
            List.map
              (fn g =>
                 let val lmG = #lm (getEntry g)
                 in (g, monoLcm (lmG, lmT), monoCoprime (lmG, lmT)) end)
              active

          (* Step 1: Criterion M & Criterion F on candidate pairs with t. *)
          fun filterMF ([], dAcc, sk) = (dAcc, sk)
            | filterMF ((c as (_, lcmG, coprimeG)) :: restC, dAcc, sk) =
                if coprimeG then
                  filterMF (restC, c :: dAcc, sk)
                else
                  let
                    fun dominates (_, lcmOther, _) = monoDivides (lcmOther, lcmG)
                  in
                    if List.exists dominates restC orelse List.exists dominates dAcc then
                      filterMF (restC, dAcc, sk + 1)
                    else
                      filterMF (restC, c :: dAcc, sk)
                  end

          val (dList, sk1) = filterMF (candidates, [], 0)

          (* Step 2: Product criterion on surviving D. *)
          fun filterProduct ([], eAcc, sk) = (eAcc, sk)
            | filterProduct ((g, lcmG, coprimeG) :: restD, eAcc, sk) =
                if coprimeG then
                  filterProduct (restD, eAcc, sk + 1)
                else
                  let
                    val eG = getEntry g
                    val lcmDeg = monoDeg lcmG
                    val sug = Int.max (#sugar eG + lcmDeg - #lmDeg eG,
                                       sugT + lcmDeg - lmDegT)
                    val pid = !nextPairId
                    val () = nextPairId := pid + 1
                    val pair : crit_pair = {
                      i = g,
                      j = t,
                      lcm = lcmG,
                      lcmDeg = lcmDeg,
                      sugar = sug,
                      pairId = pid
                    }
                  in
                    filterProduct (restD, pair :: eAcc, sk)
                  end

          val (newPairsE, sk2) = filterProduct (dList, [], 0)

          (* Step 3: Criterion B on existing pending pairs. *)
          fun filterB ([], bAcc, sk) = (bAcc, sk)
            | filterB ((p as {i, j, lcm = lcmIJ, ...}) :: restB, bAcc, sk) =
                if monoDivides (lmT, lcmIJ) then
                  let
                    val lcmIT = monoLcm (#lm (getEntry i), lmT)
                    val lcmJT = monoLcm (#lm (getEntry j), lmT)
                  in
                    if equalMono (lcmIT, lcmIJ) orelse equalMono (lcmJT, lcmIJ) then
                      filterB (restB, p :: bAcc, sk)
                    else
                      filterB (restB, bAcc, sk + 1)
                  end
                else
                  filterB (restB, p :: bAcc, sk)

          val (survivingB, sk3) = filterB (pairs, [], 0)
          val () = criteriaSkipped := !criteriaSkipped + sk1 + sk2 + sk3

          (* Step 4 & 5: Merge pairs and prune redundant leading monomials from activeG. *)
          val pairsNew = List.revAppend (newPairsE, survivingB)
          val prunedActive =
            List.filter (fn g => not (monoDivides (lmT, #lm (getEntry g)))) active
          val activeNew = insertActiveSorted (getEntry, t, prunedActive)
        in
          (activeNew, pairsNew)
        end

      (* Prepare initial non-zero generators sorted by ascending (degree, numTerms, origIdx). *)
      val indexedNonZero : (int * term list * int * int) list =
        let
          fun collect ([], _, acc) = List.rev acc
            | collect (g :: gs, idx, acc) =
                (case #terms g of
                   [] => collect (gs, idx + 1, acc)
                 | ts =>
                     let val (cnt, deg) = termsStats ts
                     in collect (gs, idx + 1, (idx, ts, deg, cnt) :: acc) end)
        in
          mergeSortBy
            (fn ((i1, _, d1, c1), (i2, _, d2, c2)) =>
               case Int.compare (d1, d2) of
                 EQUAL =>
                   (case Int.compare (c1, c2) of
                      EQUAL => Int.compare (i1, i2)
                    | ord => ord)
               | ord => ord)
            (collect (gens, 0, []))
        end

      fun unitCofsVec (origIdx : int) : term list vector =
        let
          val zM = zeroMono nVars
        in
          Vector.tabulate (mOrig, fn j => if j = origIdx then [(F.one, zM)] else [])
        end

      (* Phase 1: Insert initial generators with reduction and Gebauer-Moeller UPDATE. *)
      fun initLoop ([], active, pairs) = StepOk (active, pairs, NONE)
        | initLoop ((origIdx, ts, deg, cnt) :: rest, active, pairs) =
            if deg > maxDegree then
              StepExhausted "maxDegree limit exceeded"
            else if cnt > maxTerms then
              StepExhausted "maxTerms limit exceeded"
            else
              (case reduceWithLog (ts, deg, active) of
                 StepExhausted msg => StepExhausted msg
               | StepOk ([], _, _) => initLoop (rest, active, pairs)
               | StepOk (remTerms as ((lcR, lmR) :: _), sugR, usedQs) =>
                   let
                     val invLc = F.inv lcR
                     val monicRem = scaleTerms (invLc, remTerms)
                     val cofsOptStep =
                       if trackCofs then
                         (case finishCofactors (unitCofsVec origIdx, usedQs, invLc) of
                            StepOk v => StepOk (SOME v)
                          | StepExhausted msg => StepExhausted msg)
                       else StepOk NONE
                   in
                     case cofsOptStep of
                       StepExhausted msg => StepExhausted msg
                     | StepOk cofsOpt =>
                         let
                           val e = addEntry (monicRem, sugR, cofsOpt)
                         in
                           if monoDeg lmR = 0 then
                             if maxBasisSize < 1 then
                               StepExhausted "maxBasisSize limit exceeded"
                             else
                               (* Unit ideal <1> discovered immediately. *)
                               StepOk ([ #id e ], [], SOME e)
                           else
                             let
                               val (active', pairs') = gmUpdate (e, active, pairs)
                             in
                               if List.length active' > maxBasisSize then
                                 StepExhausted "maxBasisSize limit exceeded"
                               else if activeTotalTerms active' > maxTerms then
                                 StepExhausted "maxTerms limit exceeded"
                               else
                                 initLoop (rest, active', pairs')
                             end
                         end
                   end)

      (* Phase 2: Main Buchberger critical-pair saturation loop. *)
      fun mainLoop (active : int list, pairs : crit_pair list) : buchberger_out =
        case popMinPair pairs of
          NONE =>
            BComplete {
              active = activeEntries active,
              sPolysReduced = !sPolysReduced,
              criteriaSkipped = !criteriaSkipped
            }
        | SOME (pair, restPairs) =>
            if !sPolysReduced >= maxSPolys then
              BExhausted {
                partial = activeEntries active,
                sPolysReduced = !sPolysReduced,
                reason = "maxSPolys limit exceeded"
              }
            else if #lcmDeg pair > maxDegree then
              BExhausted {
                partial = activeEntries active,
                sPolysReduced = !sPolysReduced,
                reason = "maxDegree limit exceeded"
              }
            else
              let
                val () = sPolysReduced := !sPolysReduced + 1
                val eI = getEntry (#i pair)
                val eJ = getEntry (#j pair)
                val mI = monoDiv (#lcm pair, #lm eI)
                val mJ = monoDiv (#lcm pair, #lm eJ)
                val tailI = case #terms eI of _ :: tlI => tlI | [] => []
                val tailJ = case #terms eJ of _ :: tlJ => tlJ | [] => []
                val sTerms =
                  subTerms cmp (mulTermTerms (F.one, mI, tailI),
                                mulTermTerms (F.one, mJ, tailJ))
              in
                case reduceWithLog (sTerms, #sugar pair, active) of
                  StepExhausted msg =>
                    BExhausted {
                      partial = activeEntries active,
                      sPolysReduced = !sPolysReduced,
                      reason = msg
                    }
                | StepOk ([], _, _) =>
                    mainLoop (active, restPairs)
                | StepOk (remTerms as ((lcR, lmR) :: _), sugR, usedQs) =>
                    let
                      val invLc = F.inv lcR
                      val monicRem = scaleTerms (invLc, remTerms)
                      val cofsOptStep =
                        if trackCofs then
                          let
                            val cofsI =
                              case #cofs eI of
                                SOME v => v
                              | NONE => Vector.tabulate (mOrig, fn _ => [])
                            val cofsJ =
                              case #cofs eJ of
                                SOME v => v
                              | NONE => Vector.tabulate (mOrig, fn _ => [])
                            fun buildSCofs j =
                              let
                                val ci = Vector.sub (cofsI, j)
                                val cj = Vector.sub (cofsJ, j)
                                val pi = if List.null ci then [] else mulTermTerms (F.one, mI, ci)
                                val pj = if List.null cj then [] else mulTermTerms (F.one, mJ, cj)
                              in
                                subTerms cmp (pi, pj)
                              end
                            val sCofs = Vector.tabulate (mOrig, buildSCofs)
                          in
                            case finishCofactors (sCofs, usedQs, invLc) of
                              StepOk v => StepOk (SOME v)
                            | StepExhausted msg => StepExhausted msg
                          end
                        else StepOk NONE
                    in
                      case cofsOptStep of
                        StepExhausted msg =>
                          BExhausted {
                            partial = activeEntries active,
                            sPolysReduced = !sPolysReduced,
                            reason = msg
                          }
                      | StepOk cofsOpt =>
                          let
                            val e = addEntry (monicRem, sugR, cofsOpt)
                          in
                            if monoDeg lmR = 0 then
                              BComplete {
                                active = [e],
                                sPolysReduced = !sPolysReduced,
                                criteriaSkipped = !criteriaSkipped
                              }
                            else
                              let
                                val (active', pairs') = gmUpdate (e, active, restPairs)
                              in
                                if List.length active' > maxBasisSize then
                                  BExhausted {
                                    partial = activeEntries active',
                                    sPolysReduced = !sPolysReduced,
                                    reason = "maxBasisSize limit exceeded"
                                  }
                                else if activeTotalTerms active' > maxTerms then
                                  BExhausted {
                                    partial = activeEntries active',
                                    sPolysReduced = !sPolysReduced,
                                    reason = "maxTerms limit exceeded"
                                  }
                                else
                                  mainLoop (active', pairs')
                              end
                          end
                    end
              end
    in
      case initLoop (indexedNonZero, [], []) of
        StepExhausted msg =>
          BExhausted {
            partial = [],
            sPolysReduced = !sPolysReduced,
            reason = msg
          }
      | StepOk (_, _, SOME unitEntry) =>
          BComplete {
            active = [unitEntry],
            sPolysReduced = !sPolysReduced,
            criteriaSkipped = !criteriaSkipped
          }
      | StepOk (active0, pairs0, NONE) =>
          mainLoop (active0, pairs0)
    end

  (* Inter-reduce a minimal Groebner basis into the unique canonical monic
     reduced Groebner basis sorted descending by leading monomial. *)
  fun interReduceAndSort (bdg : budget, r : ring, entries : basis_entry list)
      : poly list bounded_step =
    let
      val cmp = compareMono (#order r)
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      (* Defensive minimality pass: drop any entry whose LM is divisible by another. *)
      fun isMinimal (e : basis_entry, others : basis_entry list) : bool =
        not
          (List.exists
             (fn oE =>
                #id oE <> #id e
                andalso monoDivides (#lm oE, #lm e)
                andalso (not (equalMono (#lm oE, #lm e)) orelse #id oE < #id e))
             others)
      val minimal = List.filter (fn e => isMinimal (e, entries)) entries
      val k = List.length minimal
      val arr : (term list * mono * int) Array.array =
        Array.fromList (List.map (fn e => (#terms e, #lm e, #lmDeg e)) minimal)

      fun reduceExcluding (selfIdx : int, pTerms : term list) : term list bounded_step =
        let
          fun findDiv (lmP : mono, lmDegP : int, j : int) : (mono * term list) option =
            if j >= k then NONE
            else if j = selfIdx then findDiv (lmP, lmDegP, j + 1)
            else
              let
                val (gTerms, lmG, lmDegG) = Array.sub (arr, j)
              in
                if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                  SOME (lmG, case gTerms of _ :: tlG => tlG | [] => [])
                else
                  findDiv (lmP, lmDegP, j + 1)
              end

          fun loop ([], revRem, _) = StepOk (List.rev revRem)
            | loop ((lt as (lcP, lmP)) :: restP, revRem, remCount) =
                let
                  val lmDegP = monoDeg lmP
                in
                  if lmDegP > maxDegree then
                    StepExhausted "maxDegree limit exceeded during inter-reduction"
                  else
                    case findDiv (lmP, lmDegP, 0) of
                      NONE =>
                        let val remCount' = remCount + 1
                        in
                          if remCount' > maxTerms then
                            StepExhausted "maxTerms limit exceeded during inter-reduction"
                          else
                            loop (restP, lt :: revRem, remCount')
                        end
                    | SOME (lmG, tailG) =>
                        let
                          val mQuot = monoDiv (lmP, lmG)
                          val p' = subTerms cmp (restP, mulTermTerms (lcP, mQuot, tailG))
                          val (cnt', maxDeg') = termsStats p'
                        in
                          if maxDeg' > maxDegree then
                            StepExhausted "maxDegree limit exceeded during inter-reduction"
                          else if remCount + cnt' > maxTerms then
                            StepExhausted "maxTerms limit exceeded during inter-reduction"
                          else
                            loop (p', revRem, remCount)
                        end
                end
        in
          loop (pTerms, [], 0)
        end

      fun reduceAll i =
        if i >= k then StepOk ()
        else
          let
            val (ts, lm, lmDeg) = Array.sub (arr, i)
          in
            case reduceExcluding (i, ts) of
              StepExhausted msg => StepExhausted msg
            | StepOk redTs =>
                let
                  val monicTs = makeMonicTerms redTs
                in
                  Array.update (arr, i, (monicTs, lm, lmDeg));
                  reduceAll (i + 1)
                end
          end
    in
      case reduceAll 0 of
        StepExhausted msg => StepExhausted msg
      | StepOk () =>
          let
            val polys =
              List.tabulate (k, fn i => {ring = r, terms = #1 (Array.sub (arr, i))})
            val sorted =
              mergeSortBy
                (fn (p1, p2) =>
                   case (#terms p1, #terms p2) of
                     ((_, m1) :: _, (_, m2) :: _) =>
                       (* Descending order of leading monomial (matches SymPy.groebner). *)
                       (case cmp (m1, m2) of
                          GREATER => LESS
                        | LESS => GREATER
                        | EQUAL => EQUAL)
                   | _ => EQUAL)
                polys
          in
            StepOk sorted
          end
    end

  fun groebnerBasis (bdg : budget) (r : ring, gens : poly list) : basis_result =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("groebnerBasis", r, #ring g)) gens
    in
      case runBuchberger (bdg, r, gens, false) of
        BExhausted {partial, sPolysReduced, reason} =>
          BasisBudgetExhausted {
            partialBasis = List.map (fn e => {ring = r, terms = #terms e}) partial,
            sPolysReduced = sPolysReduced,
            reason = reason
          }
      | BComplete {active, sPolysReduced, criteriaSkipped} =>
          (case interReduceAndSort (bdg, r, active) of
             StepOk basis =>
               ReducedBasis {
                 basis = basis,
                 sPolysReduced = sPolysReduced,
                 criteriaSkipped = criteriaSkipped
               }
           | StepExhausted reason =>
               BasisBudgetExhausted {
                 partialBasis = List.map (fn e => {ring = r, terms = #terms e}) active,
                 sPolysReduced = sPolysReduced,
                 reason = reason
               })
    end

  (* ---- Certified Ideal Operations ---- *)

  fun composeOrigCert
      (r : ring, gens : poly list, f : poly, basisEntries : basis_entry list)
      : bool * cofactor_cert =
    let
      val cmp = compareMono (#order r)
      val mOrig = List.length gens
      val gsTerms = List.map (fn e => #terms e) basisEntries
      val (qTermsList, remTerms) = divmodTerms (cmp, #terms f, gsTerms)
      val origQArr : term list Array.array = Array.array (mOrig, [])

      fun accumulate ([], []) = ()
        | accumulate (e :: es, qTerms :: qs) =
            if List.null qTerms then accumulate (es, qs)
            else
              (case #cofs e of
                 NONE => accumulate (es, qs)
               | SOME cofsVec =>
                   let
                     fun addCols j =
                       if j >= mOrig then ()
                       else
                         let
                           val cj = Vector.sub (cofsVec, j)
                         in
                           if List.null cj then addCols (j + 1)
                           else
                             let
                               val prod = mulTerms cmp (qTerms, cj)
                             in
                               Array.update (origQArr, j, addTerms cmp (Array.sub (origQArr, j), prod));
                               addCols (j + 1)
                             end
                         end
                   in
                     addCols 0;
                     accumulate (es, qs)
                   end)
        | accumulate _ = ()

      val () = accumulate (basisEntries, qTermsList)
      val cert : cofactor_cert = {
        dividend = f,
        divisors = gens,
        quotients = List.tabulate (mOrig, fn j => {ring = r, terms = Array.sub (origQArr, j)}),
        remainder = {ring = r, terms = remTerms}
      }
    in
      (List.null remTerms, cert)
    end

  fun idealMembership (bdg : budget) (r : ring, gens : poly list, f : poly)
      : bool * cofactor_cert option =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = requireSameRing ("idealMembership", r, #ring f)
      val () = List.app (fn g => requireSameRing ("idealMembership", r, #ring g)) gens
    in
      if isZeroPoly f then
        (true,
         SOME {
           dividend = f,
           divisors = gens,
           quotients = List.map (fn _ => zeroPoly r) gens,
           remainder = zeroPoly r
         })
      else if List.all isZeroPoly gens then
        (false,
         SOME {
           dividend = f,
           divisors = gens,
           quotients = List.map (fn _ => zeroPoly r) gens,
           remainder = f
         })
      else
        case runBuchberger (bdg, r, gens, true) of
          BComplete {active, ...} =>
            let
              val (isMem, cert) = composeOrigCert (r, gens, f, active)
            in
              (isMem, SOME cert)
            end
        | BExhausted {partial, ...} =>
            if List.null partial then (false, NONE)
            else
              let
                val (isMem, cert) = composeOrigCert (r, gens, f, partial)
              in
                if isMem then (true, SOME cert) else (false, NONE)
              end
    end

  fun idealEqual (bdg : budget) (r : ring, gens1 : poly list, gens2 : poly list) : bool option =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("idealEqual", r, #ring g)) gens1
      val () = List.app (fn g => requireSameRing ("idealEqual", r, #ring g)) gens2
      fun eqPolyList ([], []) = true
        | eqPolyList (p :: ps, q :: qs) = equalPoly (p, q) andalso eqPolyList (ps, qs)
        | eqPolyList _ = false
    in
      case groebnerBasis bdg (r, gens1) of
        BasisBudgetExhausted _ => NONE
      | ReducedBasis {basis = b1, ...} =>
          (case groebnerBasis bdg (r, gens2) of
             BasisBudgetExhausted _ => NONE
           | ReducedBasis {basis = b2, ...} => SOME (eqPolyList (b1, b2)))
    end

  fun convertRingPoly (dstRing : ring, p : poly) : poly =
    fromTerms (dstRing, #terms p)

  fun hasZeroPrefix (k : int, m : mono) : bool =
    let
      fun go i =
        if i >= k then true
        else Vector.sub (m, i) = 0 andalso go (i + 1)
    in
      go 0
    end

  fun finishInTargetRing
      (bdg : budget, targetRing : ring, polysInTarget : poly list,
       prevSPolys : int, prevSkipped : int, alreadyGrevLexReduced : bool) : basis_result =
    if alreadyGrevLexReduced orelse List.null polysInTarget then
      ReducedBasis {
        basis = polysInTarget,
        sPolysReduced = prevSPolys,
        criteriaSkipped = prevSkipped
      }
    else
      let
        val remSPolys = Int.max (0, #maxSPolys bdg - prevSPolys)
        val bdg2 : budget = {
          maxSPolys = remSPolys,
          maxBasisSize = #maxBasisSize bdg,
          maxDegree = #maxDegree bdg,
          maxTerms = #maxTerms bdg
        }
      in
        case groebnerBasis bdg2 (targetRing, polysInTarget) of
          ReducedBasis {basis, sPolysReduced, criteriaSkipped} =>
            ReducedBasis {
              basis = basis,
              sPolysReduced = prevSPolys + sPolysReduced,
              criteriaSkipped = prevSkipped + criteriaSkipped
            }
        | BasisBudgetExhausted {partialBasis, sPolysReduced, reason} =>
            BasisBudgetExhausted {
              partialBasis = partialBasis,
              sPolysReduced = prevSPolys + sPolysReduced,
              reason = reason
            }
      end

  fun eliminationIdeal (bdg : budget) (r : ring, k : int, gens : poly list) : basis_result =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val n = Vector.length (#vars r)
      val () =
        if k < 0 orelse k > n then
          raise Signature.LogicError
            ("Groebner.eliminationIdeal: k=" ^ Int.toString k
             ^ " out of range 0.." ^ Int.toString n)
        else ()
      val () = List.app (fn g => requireSameRing ("eliminationIdeal", r, #ring g)) gens
    in
      if k = 0 then
        groebnerBasis bdg (r, gens)
      else
        let
          val rElim : ring = {vars = #vars r, order = Block (k, GrevLex, GrevLex)}
          val gensElim = List.map (fn g => convertRingPoly (rElim, g)) gens
        in
          case groebnerBasis bdg (rElim, gensElim) of
            BasisBudgetExhausted {partialBasis, sPolysReduced, reason} =>
              let
                val kept =
                  List.map (fn p => convertRingPoly (r, p))
                    (List.filter
                       (fn p =>
                          case leadingTerm p of
                            SOME (_, lm) => hasZeroPrefix (k, lm)
                          | NONE => false)
                       partialBasis)
              in
                BasisBudgetExhausted {
                  partialBasis = kept,
                  sPolysReduced = sPolysReduced,
                  reason = reason
                }
              end
          | ReducedBasis {basis, sPolysReduced, criteriaSkipped} =>
              let
                val elimOnly =
                  List.filter
                    (fn p =>
                       case leadingTerm p of
                         SOME (_, lm) => hasZeroPrefix (k, lm)
                       | NONE => false)
                    basis
                val converted = List.map (fn p => convertRingPoly (r, p)) elimOnly
                val isGrevLex = equalOrder (#order r, GrevLex)
              in
                finishInTargetRing (bdg, r, converted, sPolysReduced, criteriaSkipped, isGrevLex)
              end
        end
    end

  fun freshVarName (vars : string vector, base : string) : string =
    let
      fun exists s = Vector.exists (fn v => v = s) vars
      fun go idx =
        let val cand = base ^ Int.toString idx
        in if exists cand then go (idx + 1) else cand end
    in
      if not (exists base) then base else go 0
    end

  fun prependZeroMono (m : mono) : mono =
    Vector.tabulate (Vector.length m + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))

  fun dropHeadMono (m : mono) : mono =
    Vector.tabulate (Vector.length m - 1, fn i => Vector.sub (m, i + 1))

  fun liftPoly (rExt : ring, p : poly) : poly =
    fromTerms (rExt, List.map (fn (c, m) => (c, prependZeroMono m)) (#terms p))

  fun projectPoly (r : ring, p : poly) : poly =
    fromTerms (r, List.map (fn (c, m) => (c, dropHeadMono m)) (#terms p))

  fun idealIntersection (bdg : budget) (r : ring, gens1 : poly list, gens2 : poly list)
      : basis_result =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("idealIntersection", r, #ring g)) gens1
      val () = List.app (fn g => requireSameRing ("idealIntersection", r, #ring g)) gens2
    in
      if List.all isZeroPoly gens1 orelse List.all isZeroPoly gens2 then
        ReducedBasis {basis = [], sPolysReduced = 0, criteriaSkipped = 0}
      else
        let
          val tName = freshVarName (#vars r, "_t")
          val extVars = Vector.concat [Vector.fromList [tName], #vars r]
          val rExt : ring = {vars = extVars, order = Block (1, GrevLex, GrevLex)}
          val tPoly = varPoly (rExt, 0)
          val oneMinusT = subPoly (constPoly (rExt, F.one), tPoly)
          val extGens1 =
            List.map (fn g => mulPoly (tPoly, liftPoly (rExt, g)))
              (List.filter (fn g => not (isZeroPoly g)) gens1)
          val extGens2 =
            List.map (fn h => mulPoly (oneMinusT, liftPoly (rExt, h)))
              (List.filter (fn h => not (isZeroPoly h)) gens2)
        in
          case groebnerBasis bdg (rExt, extGens1 @ extGens2) of
            BasisBudgetExhausted {partialBasis, sPolysReduced, reason} =>
              let
                val proj =
                  List.map (fn p => projectPoly (r, p))
                    (List.filter
                       (fn p =>
                          case leadingTerm p of
                            SOME (_, lm) => hasZeroPrefix (1, lm)
                          | NONE => false)
                       partialBasis)
              in
                BasisBudgetExhausted {
                  partialBasis = proj,
                  sPolysReduced = sPolysReduced,
                  reason = reason
                }
              end
          | ReducedBasis {basis, sPolysReduced, criteriaSkipped} =>
              let
                val elimOnly =
                  List.filter
                    (fn p =>
                       case leadingTerm p of
                         SOME (_, lm) => hasZeroPrefix (1, lm)
                       | NONE => false)
                    basis
                val projected = List.map (fn p => projectPoly (r, p)) elimOnly
                val isGrevLex = equalOrder (#order r, GrevLex)
              in
                finishInTargetRing (bdg, r, projected, sPolysReduced, criteriaSkipped, isGrevLex)
              end
        end
    end

  fun radicalMembership (bdg : budget) (r : ring, gens : poly list, f : poly) : bool option =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = requireSameRing ("radicalMembership", r, #ring f)
      val () = List.app (fn g => requireSameRing ("radicalMembership", r, #ring g)) gens
    in
      if isZeroPoly f then SOME true
      else
        let
          val tName = freshVarName (#vars r, "_rab")
          val extVars = Vector.concat [Vector.fromList [tName], #vars r]
          val rExt : ring = {vars = extVars, order = GrevLex}
          val tPoly = varPoly (rExt, 0)
          val rabPoly = subPoly (constPoly (rExt, F.one), mulPoly (tPoly, liftPoly (rExt, f)))
          val liftedGens = List.map (fn g => liftPoly (rExt, g)) gens
        in
          case groebnerBasis bdg (rExt, rabPoly :: liftedGens) of
            BasisBudgetExhausted _ => NONE
          | ReducedBasis {basis, ...} =>
              (case basis of
                 [b] => SOME (totalDegree b = 0)
               | _ => SOME false)
        end
    end

  (* ---- Bidirectional Term <-> Poly Bridge & Algebraic Formatting ---- *)

  fun checkSymRank (sign : Signature.t, sym : Signature.symbol_id,
                    expectedArgs : Signature.sort_id list, expectedRes : Signature.sort_id,
                    label : string) : unit =
    let
      val info = Signature.symbolInfo (sign, sym)
    in
      if #argSorts info = expectedArgs andalso #resultSort info = expectedRes then ()
      else
        raise Signature.LogicError
          ("Groebner: ring_encoding symbol \"" ^ #name info
           ^ "\" has incompatible rank for " ^ label)
    end

  fun validateEncoding (enc : ring_encoding) : unit =
    let
      val s = #sign enc
      val rs = #ringSort enc
      val _ = Signature.sortName (s, rs)
      val () = checkSymRank (s, #zeroSym enc, [], rs, "zeroSym")
      val () = checkSymRank (s, #oneSym enc, [], rs, "oneSym")
      val () = checkSymRank (s, #addSym enc, [rs, rs], rs, "addSym")
      val () = checkSymRank (s, #mulSym enc, [rs, rs], rs, "mulSym")
      val () =
        case #negSym enc of
          NONE => ()
        | SOME sym => checkSymRank (s, sym, [rs], rs, "negSym")
      val () =
        case #subSym enc of
          NONE => ()
        | SOME sym => checkSymRank (s, sym, [rs, rs], rs, "subSym")
    in
      ()
    end

  fun findVarIndex (vars : string vector, name : string) : int option =
    let
      val n = Vector.length vars
      fun go i =
        if i >= n then NONE
        else if Vector.sub (vars, i) = name then SOME i
        else go (i + 1)
    in
      go 0
    end

  fun fromTerm (r : ring, enc : ring_encoding, tm : Term.t) : poly =
    let
      val () = validateRing r
      val () = validateEncoding enc
      val tmSort = Term.sortOf (#sign enc, tm)
      val () =
        if tmSort = #ringSort enc then ()
        else
          raise Signature.LogicError
            "Groebner.fromTerm: term sort does not match ringSort"
      val vars = #vars r
      val zeroS = #zeroSym enc
      val oneS = #oneSym enc
      val addS = #addSym enc
      val mulS = #mulSym enc
      val negSOpt = #negSym enc
      val subSOpt = #subSym enc

      fun eval (node : Term.t) : poly =
        case node of
          Term.Var v =>
            if #index v <> 0 then
              raise Signature.LogicError
                ("Groebner.fromTerm: variable \"" ^ #name v ^ "\" has non-zero index")
            else
              (case findVarIndex (vars, #name v) of
                 SOME idx => varPoly (r, idx)
               | NONE =>
                   raise Signature.LogicError
                     ("Groebner.fromTerm: unknown variable \"" ^ #name v ^ "\""))
        | Term.App (sym, args) =>
            if sym = zeroS then zeroPoly r
            else if sym = oneS then constPoly (r, F.one)
            else if sym = addS then
              (case args of
                 [a, b] => addPoly (eval a, eval b)
               | _ => raise Signature.LogicError "Groebner.fromTerm: invalid addSym arity")
            else if sym = mulS then
              (case args of
                 [a, b] => mulPoly (eval a, eval b)
               | _ => raise Signature.LogicError "Groebner.fromTerm: invalid mulSym arity")
            else
              (case negSOpt of
                 SOME negS =>
                   if sym = negS then
                     (case args of
                        [a] => negPoly (eval a)
                      | _ => raise Signature.LogicError "Groebner.fromTerm: invalid negSym arity")
                   else
                     (case subSOpt of
                        SOME subS =>
                          if sym = subS then
                            (case args of
                               [a, b] => subPoly (eval a, eval b)
                             | _ => raise Signature.LogicError "Groebner.fromTerm: invalid subSym arity")
                          else
                            raise Signature.LogicError
                              ("Groebner.fromTerm: unrecognized symbol \""
                               ^ #name (Signature.symbolInfo (#sign enc, sym)) ^ "\"")
                      | NONE =>
                          raise Signature.LogicError
                            ("Groebner.fromTerm: unrecognized symbol \""
                             ^ #name (Signature.symbolInfo (#sign enc, sym)) ^ "\""))
               | NONE =>
                   (case subSOpt of
                      SOME subS =>
                        if sym = subS then
                          (case args of
                             [a, b] => subPoly (eval a, eval b)
                           | _ => raise Signature.LogicError "Groebner.fromTerm: invalid subSym arity")
                        else
                          raise Signature.LogicError
                            ("Groebner.fromTerm: unrecognized symbol \""
                             ^ #name (Signature.symbolInfo (#sign enc, sym)) ^ "\"")
                    | NONE =>
                        raise Signature.LogicError
                          ("Groebner.fromTerm: unrecognized symbol \""
                           ^ #name (Signature.symbolInfo (#sign enc, sym)) ^ "\"")))
    in
      eval tm
    end

  fun parseAsciiIntInf (s : string) : IntInf.int option =
    let
      val len = String.size s
      fun parseDigits (i, acc) =
        if i >= len then SOME acc
        else
          let
            val ch = String.sub (s, i)
          in
            if ch >= #"0" andalso ch <= #"9" then
              let
                val d = IntInf.fromInt (Char.ord ch - Char.ord #"0")
              in
                parseDigits (i + 1, IntInf.+ (IntInf.* (acc, tenI), d))
              end
            else NONE
          end
    in
      if len = 0 then NONE
      else if String.sub (s, 0) = #"-" then
        if len = 1 then NONE
        else
          (case parseDigits (1, zeroI) of
             SOME mag => SOME (IntInf.~ mag)
           | NONE => NONE)
      else parseDigits (0, zeroI)
    end

  fun toTerm (enc : ring_encoding, p : poly) : Term.t =
    let
      val () = validateEncoding enc
      val r = #ring p
      val vars = #vars r
      val n = Vector.length vars
      val rs = #ringSort enc
      val zeroTm = Term.mkConst (#zeroSym enc)
      val oneTm = Term.mkConst (#oneSym enc)
      val addS = #addSym enc
      val mulS = #mulSym enc
      val negSOpt = #negSym enc
      val subSOpt = #subSym enc
      val oneI = IntInf.fromInt 1
      val threeI = IntInf.fromInt 3

      fun negateTm (t : Term.t) : Term.t =
        case negSOpt of
          SOME negS => Term.App (negS, [t])
        | NONE =>
            (case subSOpt of
               SOME subS => Term.App (subS, [zeroTm, t])
             | NONE =>
                 raise Signature.LogicError
                   "Groebner.toTerm: negative coefficient requires negSym or subSym")

      (* O(log k) balanced-size representation of positive integer k >= 1. *)
      fun posIntToTm (k : IntInf.int) : Term.t =
        if k = oneI then oneTm
        else if k = twoI then Term.App (addS, [oneTm, oneTm])
        else if k = threeI then Term.App (addS, [Term.App (addS, [oneTm, oneTm]), oneTm])
        else
          let
            val (q, rem) = IntInf.quotRem (k, twoI)
            val twoTm = Term.App (addS, [oneTm, oneTm])
            val doubled = Term.App (mulS, [twoTm, posIntToTm q])
          in
            if rem = zeroI then doubled
            else Term.App (addS, [doubled, oneTm])
          end

      fun coeffToSignedTm (c : coeff) : bool * Term.t =
        if c = F.one then (false, oneTm)
        else
          case parseAsciiIntInf (F.toString c) of
            SOME k =>
              if F.fromInt k <> c then
                raise Signature.LogicError
                  ("Groebner.toTerm: coefficient \"" ^ F.toString c
                   ^ "\" cannot be represented via integer ring constants")
              else if k = zeroI then (false, zeroTm)
              else if IntInf.> (k, zeroI) then (false, posIntToTm k)
              else (true, posIntToTm (IntInf.~ k))
          | NONE =>
              if c = F.neg F.one then (true, oneTm)
              else
                raise Signature.LogicError
                  ("Groebner.toTerm: non-integer coefficient \"" ^ F.toString c
                   ^ "\" cannot be represented in ring_encoding")

      fun powTm (vTm : Term.t, e : int) : Term.t =
        if e <= 1 then vTm
        else
          let
            val half = e div 2
          in
            Term.App (mulS, [powTm (vTm, half), powTm (vTm, e - half)])
          end

      fun monoToTm (m : mono) : Term.t option =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val e = Vector.sub (m, i)
              in
                if e = 0 then go (i + 1, acc)
                else
                  let
                    val factor = powTm (Term.Var (Term.mkVar (Vector.sub (vars, i), rs)), e)
                    val acc' =
                      case acc of
                        NONE => SOME factor
                      | SOME prev => SOME (Term.App (mulS, [prev, factor]))
                  in
                    go (i + 1, acc')
                  end
              end
        in
          go (0, NONE)
        end

      fun termToSignedTm (c : coeff, m : mono) : bool * Term.t =
        let
          val (isNeg, posC) = coeffToSignedTm c
        in
          case monoToTm m of
            NONE => (isNeg, posC)
          | SOME mt =>
              if c = F.one orelse (isNeg andalso F.neg c = F.one) then
                (isNeg, mt)
              else
                (isNeg, Term.App (mulS, [posC, mt]))
        end

      val result =
        case #terms p of
          [] => zeroTm
        | t0 :: rest =>
            let
              val (neg0, body0) = termToSignedTm t0
              val init = if neg0 then negateTm body0 else body0
              fun combine ([], acc) = acc
                | combine (ti :: ts, acc) =
                    let
                      val (negi, bodyi) = termToSignedTm ti
                      val acc' =
                        if not negi then
                          Term.App (addS, [acc, bodyi])
                        else
                          (case subSOpt of
                             SOME subS => Term.App (subS, [acc, bodyi])
                           | NONE => Term.App (addS, [acc, negateTm bodyi]))
                    in
                      combine (ts, acc')
                    end
            in
              combine (rest, init)
            end
      val () = Term.validate (#sign enc, result)
    in
      result
    end

  fun formatPoly (p : poly) : string =
    let
      val vars = #vars (#ring p)
      val n = Vector.length vars

      fun formatMono (m : mono) : string option =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let
                val e = Vector.sub (m, i)
              in
                if e = 0 then go (i - 1, acc)
                else
                  let
                    val vName = Vector.sub (vars, i)
                    val factor =
                      if e = 1 then vName
                      else vName ^ "^" ^ Int.toString e
                  in
                    go (i - 1, factor :: acc)
                  end
              end
        in
          case go (n - 1, []) of
            [] => NONE
          | fs => SOME (String.concatWith "*" fs)
        end

      fun formatTermParts (c : coeff, m : mono) : bool * string =
        let
          val s = F.toString c
          val (isNeg, absStr) =
            if String.size s > 0 andalso String.sub (s, 0) = #"-" then
              (true, String.extract (s, 1, NONE))
            else
              (false, s)
          val body =
            case formatMono m of
              NONE => absStr
            | SOME mStr =>
                if absStr = "1" then mStr
                else absStr ^ "*" ^ mStr
        in
          (isNeg, body)
        end
    in
      case #terms p of
        [] => "0"
      | t0 :: rest =>
          let
            val (neg0, body0) = formatTermParts t0
            val firstPart = if neg0 then "-" ^ body0 else body0
            fun build ([], acc) = String.concat (List.rev acc)
              | build (ti :: ts, acc) =
                  let
                    val (negi, bodyi) = formatTermParts ti
                    val seg = if negi then " - " ^ bodyi else " + " ^ bodyi
                  in
                    build (ts, seg :: acc)
                  end
          in
            build (rest, [firstPart])
          end
    end
end

(* RatGroebner: Buchberger Groebner basis engine over exact rationals Q.

   Implements: GROEBNER where type coeff = RatField.t *)
structure RatGroebner = GroebnerFn (structure F = RatField)

(* Gf2Groebner: Buchberger Groebner basis engine over GF(2).

   Implements: GROEBNER where type coeff = Gf2Field.t *)
structure Gf2Groebner = GroebnerFn (structure F = Gf2Field)
