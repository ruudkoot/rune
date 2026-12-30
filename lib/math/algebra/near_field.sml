(* Finite right nearfields: Dickson nearfields `DN(q, v)` via exact Dickson
   coupling maps on `F_{q^v}^*` and all seven exceptional Zassenhaus nearfields
   of orders `5^2, 7^2, 11^2, 11^2, 23^2, 29^2, 59^2` via sharply transitive
   subgroups of `GL(2, p)`. *)

structure NearField :> NEAR_FIELD_MOD =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val fourI : IntInf.int = IntInf.fromInt 4

  datatype elt =
      DicksonElt of FiniteField.elt
    | ZassElt of int * int

  datatype t =
      Dickson of {
        p : IntInf.int,
        h : int,
        q : IntInf.int,
        v : int,
        ord : IntInf.int,
        baseField : FiniteField.field,
        extField : FiniteField.field,
        primGen : FiniteField.elt,
        cosetExp : IntInf.int,
        zetaPows : FiniteField.elt vector,
        invS : int vector
      }
    | Zass of {
        idx : int,
        p : int,
        pInf : IntInf.int,
        ord : IntInf.int,
        kernel : FiniteField.field,
        secondRows : (int * int) vector
      }

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun primePowerDecomp (q : IntInf.int) : (IntInf.int * int) option =
    if IntInf.< (q, twoI) then NONE
    else
      case MathAlgNtInternal.factorInt q of
        [(p, h)] => SOME (p, h)
      | _ => NONE

  fun distinctPrimesSmall (n : int) : int list =
    let
      fun go (x, d, acc) =
        if x <= 1 then List.rev acc
        else if d > x div d then List.rev (x :: acc)
        else if x mod d = 0 then
          let fun strip m = if m mod d = 0 then strip (m div d) else m
          in go (strip x, d + (if d = 2 then 1 else 2), d :: acc) end
        else go (x, d + (if d = 2 then 1 else 2), acc)
    in
      go (n, 2, [])
    end

  fun isDicksonPair (q : IntInf.int, v : int) : bool =
    if v < 1 then false
    else
      case primePowerDecomp q of
        NONE => false
      | SOME _ =>
          let
            val qm1 = IntInf.- (q, oneI)
            val primesV = distinctPrimesSmall v
            val okPrimes =
              List.all (fn r => IntInf.rem (qm1, IntInf.fromInt r) = zeroI) primesV
            val okFour =
              (v mod 4 <> 0) orelse (IntInf.rem (qm1, fourI) = zeroI)
          in
            okPrimes andalso okFour
          end

  fun dickson (q : IntInf.int, v : int) : t =
    if not (isDicksonPair (q, v)) then
      MathError.raiseError
        (MathError.Domain, "NearField.dickson",
         "(" ^ intInfToAscii q ^ ", " ^ Int.toString v ^ ") is not a valid Dickson pair")
    else
      let
        val (p, h) = Option.valOf (primePowerDecomp q)
        val baseField = FiniteField.init (p, h)
        val extField = FiniteField.init (p, h * v)
        val ord = FiniteField.order extField
        val {gen = primGen, ...} = FiniteField.primRoot extField
        val cosetExp = IntInf.quot (IntInf.- (ord, oneI), IntInf.fromInt v)
        val zeta = FiniteField.pow (extField, primGen, cosetExp)
        val zetaArr = Array.array (v, FiniteField.one extField)
        fun fillZeta i =
          if i >= v then ()
          else
            (Array.update (zetaArr, i, FiniteField.mul (extField, Array.sub (zetaArr, i - 1), zeta));
             fillZeta (i + 1))
        val () = fillZeta 1
        (* Build Dickson bijection s(k) = (1 + q + ... + q^{k-1}) mod v and its inverse table invS *)
        val qModV = IntInf.toInt (IntInf.mod (q, IntInf.fromInt v))
        val invSArr = Array.array (v, 0)
        fun fillS (k, sCur) =
          if k >= v then ()
          else
            (Array.update (invSArr, sCur, k);
             fillS (k + 1, (sCur * qModV + 1) mod v))
        val () = fillS (0, 0)
      in
        Dickson {
          p = p,
          h = h,
          q = q,
          v = v,
          ord = ord,
          baseField = baseField,
          extField = extField,
          primGen = primGen,
          cosetExp = cosetExp,
          zetaPows = Array.vector zetaArr,
          invS = Array.vector invSArr
        }
      end

  (* Verified sharply transitive 2x2 generator matrices in GL(2, p) for the 7 exceptional Zassenhaus nearfields. *)
  fun zassenhausSpec (idx : int) : int * (int * int * int * int) list =
    case idx of
      1 => (5, [(0, 4, 1, 0), (1, 3, 4, 3)])
    | 2 => (7, [(0, 6, 1, 0), (1, 3, 6, 5)])
    | 3 => (11, [(0, 10, 1, 0), (1, 5, 6, 9), (4, 0, 0, 4)])
    | 4 => (11, [(0, 10, 1, 0), (0, 3, 7, 3)])
    | 5 => (23, [(0, 22, 1, 0), (1, 8, 9, 4), (2, 0, 0, 2)])
    | 6 => (29, [(0, 28, 1, 0), (1, 9, 10, 4), (7, 0, 0, 7)])
    | 7 => (59, [(0, 58, 1, 0), (1, 9, 10, 32), (4, 0, 0, 4)])
    | _ =>
        MathError.raiseError
          (MathError.Domain, "NearField.zassenhaus",
           "Zassenhaus index must be in 1..7, got " ^ Int.toString idx)

  fun zassenhaus (idx : int) : t =
    let
      val (p, gens) = zassenhausSpec idx
      val p2 = p * p
      val seen = Array.array (p2, false)
      val rows = Array.array (p2, (0, 0))
      fun matMul ((a0, a1, a2, a3), (b0, b1, b2, b3)) =
        ((a0 * b0 + a1 * b2) mod p,
         (a0 * b1 + a1 * b3) mod p,
         (a2 * b0 + a3 * b2) mod p,
         (a2 * b1 + a3 * b3) mod p)
      val idM = (1, 0, 0, 1)
      val () = Array.update (seen, p, true)
      val () = Array.update (rows, p, (0, 1))
      fun bfs [] = ()
        | bfs (cur :: rest) =
            let
              fun stepGens ([], qAcc) = bfs qAcc
                | stepGens (g :: gs, qAcc) =
                    let
                      val nxt as (r00, r01, r10, r11) = matMul (cur, g)
                      val key = r00 * p + r01
                    in
                      if Array.sub (seen, key) then stepGens (gs, qAcc)
                      else
                        (Array.update (seen, key, true);
                         Array.update (rows, key, (r10, r11));
                         stepGens (gs, nxt :: qAcc))
                    end
            in
              stepGens (gens, rest)
            end
      val () = bfs [idM]
      val pInf = IntInf.fromInt p
    in
      Zass {
        idx = idx,
        p = p,
        pInf = pInf,
        ord = IntInf.* (pInf, pInf),
        kernel = FiniteField.init (pInf, 1),
        secondRows = Array.vector rows
      }
    end

  fun order (Dickson r) = #ord r
    | order (Zass r) = #ord r

  fun characteristic (Dickson r) = #p r
    | characteristic (Zass r) = #pInf r

  fun kernelField (Dickson r) = #baseField r
    | kernelField (Zass r) = #kernel r

  fun isField (Dickson r) = (#v r = 1)
    | isField (Zass _) = false

  fun zero (Dickson r) = DicksonElt (FiniteField.zero (#extField r))
    | zero (Zass _) = ZassElt (0, 0)

  fun one (Dickson r) = DicksonElt (FiniteField.one (#extField r))
    | one (Zass _) = ZassElt (1, 0)

  fun invModSmall (a : int, p : int) : int =
    let
      val {u, ...} = MathAlgNtInternal.extGcdInf (IntInf.fromInt a, IntInf.fromInt p)
    in
      IntInf.toInt (IntInf.mod (u, IntInf.fromInt p))
    end

  fun dicksonPhi (r : {
    p : IntInf.int, h : int, q : IntInf.int, v : int, ord : IntInf.int,
    baseField : FiniteField.field, extField : FiniteField.field,
    primGen : FiniteField.elt, cosetExp : IntInf.int,
    zetaPows : FiniteField.elt vector, invS : int vector
  }, b : FiniteField.elt) : int =
    let
      val ym = FiniteField.pow (#extField r, b, #cosetExp r)
      val zp = #zetaPows r
      val v = #v r
      fun find i =
        if i >= v then
          MathError.raiseError (MathError.Domain, "NearField", "internal Dickson coset lookup failure")
        else if Vector.sub (zp, i) = ym then i
        else find (i + 1)
      val eModV = find 0
    in
      Vector.sub (#invS r, eModV)
    end

  fun add (Dickson r, DicksonElt a, DicksonElt b) = DicksonElt (FiniteField.add (#extField r, a, b))
    | add (Zass r, ZassElt (a0, a1), ZassElt (b0, b1)) =
        let val p = #p r
        in ZassElt ((a0 + b0) mod p, (a1 + b1) mod p) end
    | add _ = MathError.raiseError (MathError.RingMismatch, "NearField.add", "elements belong to incompatible nearfields")

  fun sub (Dickson r, DicksonElt a, DicksonElt b) = DicksonElt (FiniteField.sub (#extField r, a, b))
    | sub (Zass r, ZassElt (a0, a1), ZassElt (b0, b1)) =
        let val p = #p r
        in ZassElt (((a0 - b0) mod p + p) mod p, ((a1 - b1) mod p + p) mod p) end
    | sub _ = MathError.raiseError (MathError.RingMismatch, "NearField.sub", "elements belong to incompatible nearfields")

  fun neg (Dickson r, DicksonElt a) = DicksonElt (FiniteField.neg (#extField r, a))
    | neg (Zass r, ZassElt (a0, a1)) =
        let val p = #p r
        in ZassElt ((p - a0) mod p, (p - a1) mod p) end
    | neg _ = MathError.raiseError (MathError.RingMismatch, "NearField.neg", "element belongs to incompatible nearfield")

  fun mul (Dickson r, DicksonElt a, DicksonElt b) =
        let val f = #extField r
        in
          if FiniteField.isZero a orelse FiniteField.isZero b then DicksonElt (FiniteField.zero f)
          else if #v r = 1 then DicksonElt (FiniteField.mul (f, a, b))
          else
            let
              val j = dicksonPhi (r, b)
              val aShift = FiniteField.frobenius (f, a, (#h r) * j)
            in
              DicksonElt (FiniteField.mul (f, aShift, b))
            end
        end
    | mul (Zass r, ZassElt (a0, a1), ZassElt (b0, b1)) =
        if b0 = 0 andalso b1 = 0 then ZassElt (0, 0)
        else
          let
            val p = #p r
            val (r0, r1) = Vector.sub (#secondRows r, b0 * p + b1)
          in
            ZassElt ((a0 * b0 + a1 * r0) mod p, (a0 * b1 + a1 * r1) mod p)
          end
    | mul _ = MathError.raiseError (MathError.RingMismatch, "NearField.mul", "elements belong to incompatible nearfields")

  fun inv (Dickson r, DicksonElt a) =
        let val f = #extField r
        in
          if FiniteField.isZero a then
            MathError.raiseError (MathError.DivByZero, "NearField.inv", "division by zero")
          else if #v r = 1 then DicksonElt (FiniteField.inv (f, a))
          else
            let
              val j = dicksonPhi (r, a)
              val k = (#v r - j) mod (#v r)
              val aInv = FiniteField.inv (f, a)
            in
              DicksonElt (FiniteField.frobenius (f, aInv, (#h r) * k))
            end
        end
    | inv (Zass r, ZassElt (b0, b1)) =
        if b0 = 0 andalso b1 = 0 then
          MathError.raiseError (MathError.DivByZero, "NearField.inv", "division by zero")
        else
          let
            val p = #p r
            val (r0, r1) = Vector.sub (#secondRows r, b0 * p + b1)
            val det = (((b0 * r1 - b1 * r0) mod p) + p) mod p
            val invD = invModSmall (det, p)
          in
            ZassElt ((r1 * invD) mod p, (((p - b1) * invD) mod p))
          end
    | inv _ = MathError.raiseError (MathError.RingMismatch, "NearField.inv", "element belongs to incompatible nearfield")

  fun elements (nf : t) : elt list =
    let
      val ord = order nf
      val maxElems = IntInf.fromInt (#maxIters MathBudget.default)
      val () =
        if IntInf.> (ord, maxElems) then
          MathError.raiseError
            (MathError.Budget, "NearField.elements",
             "nearfield order " ^ intInfToAscii ord ^ " exceeds enumeration budget")
        else ()
    in
      case nf of
        Zass r =>
          let
            val p = #p r
            fun loopA (a0, acc) =
              if a0 < 0 then acc
              else
                let
                  fun loopB (a1, acc2) =
                    if a1 < 0 then loopA (a0 - 1, acc2)
                    else loopB (a1 - 1, ZassElt (a0, a1) :: acc2)
                in
                  loopB (p - 1, acc)
                end
          in
            loopA (p - 1, [])
          end
      | Dickson r =>
          let
            val f = #extField r
            val p = #p r
            val total = IntInf.toInt ord
            fun decode idx =
              let
                fun go (x, acc) =
                  if x = zeroI then List.rev acc
                  else
                    let val (qv, rv) = IntInf.quotRem (x, p)
                    in go (qv, rv :: acc) end
              in
                DicksonElt (FiniteField.fromCoeffs (f, Vector.fromList (go (IntInf.fromInt idx, []))))
              end
          in
            List.tabulate (total, decode)
          end
    end

  fun toString (Dickson r, DicksonElt a) = FiniteField.toString (#extField r, "w", a)
    | toString (Zass _, ZassElt (a0, a1)) = "(" ^ Int.toString a0 ^ ", " ^ Int.toString a1 ^ ")"
    | toString _ = MathError.raiseError (MathError.RingMismatch, "NearField.toString", "element belongs to incompatible nearfield")

  fun compareElt (nf : t) (a : elt, b : elt) : order =
    case (nf, a, b) of
      (Dickson r, DicksonElt x, DicksonElt y) =>
        let
          val fc = FiniteField.fieldCtx (#extField r)
        in
          #compare (#ring fc) (x, y)
        end
    | (Zass _, ZassElt (a0, a1), ZassElt (b0, b1)) =>
        (case Int.compare (a0, b0) of
           EQUAL => Int.compare (a1, b1)
         | ord => ord)
    | _ => MathError.raiseError (MathError.RingMismatch, "NearField.compare", "incompatible nearfield elements")

  fun multGroupCtx (nf : t) : elt RingCtx.group_ctx =
    let
      val ordStar = IntInf.- (order nf, oneI)
      val idE = one nf
      fun powE (a : elt, n : IntInf.int) : elt =
        let
          val e = IntInf.mod (n, ordStar)
          fun go (base, k, acc) =
            if k = zeroI then acc
            else
              let
                val acc' = if IntInf.andb (k, oneI) <> zeroI then mul (nf, acc, base) else acc
                val k' = IntInf.~>> (k, 0w1)
              in
                if k' = zeroI then acc'
                else go (mul (nf, base, base), k', acc')
              end
        in
          go (a, e, idE)
        end
      val randFn =
        case nf of
          Dickson r =>
            (fn rng : Random.gen =>
              let
                val (u, rng') = MathAlgNtInternal.randomBelowInf (ordStar, rng)
              in
                (DicksonElt (FiniteField.pow (#extField r, #primGen r, u)), rng')
              end)
        | Zass r =>
            let val p = #p r
            in
              fn rng : Random.gen =>
                let
                  val (u, rng') = MathAlgNtInternal.randomBelowInf (ordStar, rng)
                  val idx = IntInf.toInt u + 1
                in
                  (ZassElt (idx div p, idx mod p), rng')
                end
            end
      val gName =
        case nf of
          Dickson r => "DN(" ^ intInfToAscii (#q r) ^ ", " ^ Int.toString (#v r) ^ ")^*"
        | Zass r => "Zassenhaus(" ^ Int.toString (#idx r) ^ ")^*"
    in
      {
        name = gName,
        isAbelian = isField nf,
        identity = idE,
        isIdentity = fn x => x = idE,
        equal = fn (a, b) => a = b,
        compare = compareElt nf,
        toString = fn x => toString (nf, x),
        mul = fn (a, b) => mul (nf, a, b),
        inv = fn a => inv (nf, a),
        pow = powE,
        orderOpt = SOME ordStar,
        randomOpt = SOME randFn
      }
    end
end
