(* Infinite and finite polycyclic groups (Magma V2.30 Chapter `H81`) given by
   consistent polycyclic presentations with arbitrary finite or infinite cyclic
   relative orders (`IntInf.int option`).

   Implements inductive automorphism-extension collection over `IntInf.int`
   exponents (logarithmic binary automorphism squaring), Sims cyclic-extension
   consistency verification, canonical echelonized polycyclic generating
   sequences (IPGS/CGS), subgroup membership, index, quotients, derived and
   lower central series, Fitting and torsion subgroups, torsion-freeness
   certification (including Bieberbach/crystallographic groups), center,
   centralizers, normalizers, intersections, abelian and nilpotent quotients,
   and homomorphisms.

   Implements: GPC_GROUP where type pc_group = PcGroup.t *)
structure GpcGroup :> GPC_GROUP where type pc_group = PcGroup.t =
struct
  structure E = MathError

  type budget = GroupBudget.t
  type pc_group = PcGroup.t
  type gen_power = int * IntInf.int
  type word = gen_power list

  type presentation = {
    relOrders : IntInf.int option vector,
    powers : (int * word) list,
    conjugates : (int * int * word) list,
    invConjugates : (int * int * word) list
  }

  type elt = IntInf.int vector

  (* Compiled polycyclic collector: for each level i in 0..n-1,
     - relOrders[i]: SOME r (r >= 2) or NONE (infinite cyclic Z)
     - powVec[i] / powInvVec[i]: canonical collected elt in G_{i+1} for g_i^r and g_i^-r (identity if NONE)
     - conjPhi[i]: vector of length n - 1 - i giving g_i^-1 * g_{i+1+k} * g_i in G_{i+1}
     - invConjPhi[i]: vector of length n - 1 - i giving g_i * g_{i+1+k} * g_i^-1 in G_{i+1}
     - isTrivialConj[i]: true iff g_i centralizes all of G_{i+1} *)
  type gpc_col = {
    n : int,
    relOrders : IntInf.int option vector,
    powVec : elt vector,
    powInvVec : elt vector,
    conjPhi : elt vector vector,
    invConjPhi : elt vector vector,
    isTrivialConj : bool vector
  }

  type cgs_entry = {
    depth : int,
    lead : IntInf.int,          (* > 0; if relOrders[depth] = SOME r then lead | r and lead < r *)
    relOrd : IntInf.int option, (* SOME (r div lead) or NONE *)
    elt : elt
  }

  type t = {
    ambient : gpc_col,
    cgs : cgs_entry vector,
    isFull : bool,
    subCol : gpc_col
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val twoI : IntInf.int = IntInf.fromInt 2
  val defBdg : budget = GroupBudget.default

  (* ---- General IntInf, vector, and map helpers ---- *)

  fun divModEuc (a : IntInf.int, m : IntInf.int) : IntInf.int * IntInf.int =
    let
      val (q, r) = IntInf.quotRem (a, m)
    in
      if IntInf.< (r, zeroI) then (IntInf.- (q, oneI), IntInf.+ (r, m))
      else (q, r)
    end

  fun isIdVec (v : elt) : bool =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then true
        else Vector.sub (v, i) = zeroI andalso go (i + 1)
    in
      go 0
    end

  fun vecDepth (v : elt) : int =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then n
        else if Vector.sub (v, i) <> zeroI then i
        else go (i + 1)
    in
      go 0
    end

  fun compareElt (a : elt, b : elt) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun compareIntMat (a : IntInf.int vector vector, b : IntInf.int vector vector) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case compareElt (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun eltToString (v : elt) : string =
    "[" ^ String.concatWith "," (List.tabulate (Vector.length v, fn i => IntInf.toString (Vector.sub (v, i)))) ^ "]"

  fun eltToWord (v : elt) : word =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val e = Vector.sub (v, i)
          in
            if e = zeroI then go (i - 1, acc) else go (i - 1, (i, e) :: acc)
          end
    in
      go (n - 1, [])
    end

  fun checkExpBits (bdg : budget, oper : string, e : IntInf.int) : unit =
    if e = zeroI then ()
    else
      let
        val ae = IntInf.abs e
        val bits = IntInf.log2 ae + 1
      in
        if bits > #maxBits (#math bdg) then
          E.raiseError
            (E.Budget, oper,
             "exponent bit length " ^ Int.toString bits ^ " exceeds maxBits "
             ^ Int.toString (#maxBits (#math bdg)))
        else ()
      end

  fun checkVecBits (bdg : budget, oper : string, v : elt) : unit =
    Vector.app (fn e => checkExpBits (bdg, oper, e)) v

  (* Balanced BST map (zero-ref) *)
  structure OrdMap =
  struct
    datatype ('k, 'v) tree =
        Empty
      | Node of int * 'k * 'v * ('k, 'v) tree * ('k, 'v) tree

    fun height Empty = 0 | height (Node (h, _, _, _, _)) = h
    fun make (k, v, l, r) = Node (1 + Int.max (height l, height r), k, v, l, r)

    fun balance (k, v, l, r) =
      let
        val hl = height l
        val hr = height r
      in
        if hl > hr + 1 then
          case l of
            Node (_, lk, lv, ll, lr) =>
              if height ll >= height lr then make (lk, lv, ll, make (k, v, lr, r))
              else
                (case lr of
                   Node (_, lrk, lrv, lrl, lrr) =>
                     make (lrk, lrv, make (lk, lv, ll, lrl), make (k, v, lrr, r))
                 | Empty => make (k, v, l, r))
          | Empty => make (k, v, l, r)
        else if hr > hl + 1 then
          case r of
            Node (_, rk, rv, rl, rr) =>
              if height rr >= height rl then make (rk, rv, make (k, v, l, rl), rr)
              else
                (case rl of
                   Node (_, rlk, rlv, rll, rlr) =>
                     make (rlk, rlv, make (k, v, l, rll), make (rk, rv, rlr, rr))
                 | Empty => make (k, v, l, r))
          | Empty => make (k, v, l, r)
        else make (k, v, l, r)
      end

    fun find cmp (t, key) =
      case t of
        Empty => NONE
      | Node (_, k, v, l, r) =>
          (case cmp (key, k) of
             EQUAL => SOME v
           | LESS => find cmp (l, key)
           | GREATER => find cmp (r, key))

    fun insert cmp (t, key, value) =
      case t of
        Empty => Node (1, key, value, Empty, Empty)
      | Node (_, k, v, l, r) =>
          (case cmp (key, k) of
             EQUAL => make (key, value, l, r)
           | LESS => balance (k, v, insert cmp (l, key, value), r)
           | GREATER => balance (k, v, l, insert cmp (r, key, value)))

    fun toList t =
      let
        fun go (Empty, acc) = acc
          | go (Node (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
      in
        go (t, [])
      end
  end

  (* ---- Core Inductive Automorphism-Extension Collector ---- *)

  fun colIdentity (col : gpc_col) : elt =
    Vector.tabulate (#n col, fn _ => zeroI)

  fun colGen (col : gpc_col, i : int) : elt =
    Vector.tabulate (#n col, fn k => if k = i then oneI else zeroI)

  fun validAmbientVec (col : gpc_col, v : elt) : bool =
    let
      val n = #n col
      val ro = #relOrders col
    in
      if Vector.length v <> n then false
      else
        let
          fun go i =
            if i >= n then true
            else
              let
                val e = Vector.sub (v, i)
              in
                case Vector.sub (ro, i) of
                  NONE => go (i + 1)
                | SOME r => IntInf.>= (e, zeroI) andalso IntInf.< (e, r) andalso go (i + 1)
              end
        in
          go 0
        end
    end

  fun zeroOutHead (v : elt, i : int) : elt =
    Vector.tabulate (Vector.length v, fn k => if k <= i then zeroI else Vector.sub (v, k))

  fun withHead (i : int, e : IntInf.int, tail : elt) : elt =
    Vector.tabulate (Vector.length tail, fn k => if k = i then e else Vector.sub (tail, k))

  (* Mutual recursion for collection from level `start` down to `n - 1`:
     - colMulFrom (bdg, col, start, a, b): assumes a and b have zero entries at indices < start.
     - colPowFrom (bdg, col, start, a, k): exact binary powering a^k in G_start.
     - colInvFrom (bdg, col, start, a): exact inverse a^-1 in G_start.
     - applyAuto (bdg, col, i, phi, x): evaluates automorphism phi : G_{i+1} -> G_{i+1} on x in G_{i+1}.
     - powAuto (bdg, col, i, e): computes phi_i^e on G_{i+1} via O(log |e|) binary automorphism squaring! *)
  fun colMulFrom (bdg : budget, col : gpc_col, start : int, a : elt, b : elt) : elt =
    let
      val n = #n col
    in
      if start >= n then a
      else if isIdVec b then a
      else if isIdVec a then b
      else
        let
          val ai = Vector.sub (a, start)
          val bi = Vector.sub (b, start)
          val aTail = zeroOutHead (a, start)
          val bTail = zeroOutHead (b, start)
          val () = checkExpBits (bdg, "GpcGroup.mul", ai)
          val () = checkExpBits (bdg, "GpcGroup.mul", bi)
          (* Move g_start^{bi} left past aTail: aTail * g_start^{bi} = g_start^{bi} * phi_start^{bi}(aTail) *)
          val conjTail =
            if bi = zeroI orelse isIdVec aTail orelse Vector.sub (#isTrivialConj col, start) then aTail
            else applyPhiPower (bdg, col, start, bi, aTail)
          val tailProd = colMulFrom (bdg, col, start + 1, conjTail, bTail)
          val sumI = IntInf.+ (ai, bi)
          val () = checkExpBits (bdg, "GpcGroup.mul", sumI)
        in
          case Vector.sub (#relOrders col, start) of
            NONE => withHead (start, sumI, tailProd)
          | SOME r =>
              let
                val (q, rem) = divModEuc (sumI, r)
                val finalTail =
                  if q = zeroI then tailProd
                  else
                    let
                      val pw =
                        if IntInf.> (q, zeroI) then
                          colPowFrom (bdg, col, start + 1, Vector.sub (#powVec col, start), q)
                        else
                          colPowFrom (bdg, col, start + 1, Vector.sub (#powInvVec col, start), IntInf.~ q)
                    in
                      colMulFrom (bdg, col, start + 1, pw, tailProd)
                    end
              in
                withHead (start, rem, finalTail)
              end
        end
    end

  and colInvFrom (bdg : budget, col : gpc_col, start : int, a : elt) : elt =
    let
      val n = #n col
    in
      if start >= n orelse isIdVec a then a
      else
        let
          val ai = Vector.sub (a, start)
          val aTail = zeroOutHead (a, start)
          val tailInv = colInvFrom (bdg, col, start + 1, aTail)
          (* (g_i^{ai} * aTail)^-1 = aTail^-1 * g_i^{-ai} = g_i^{-ai} * phi_i^{-ai}(aTail^-1) *)
          val negAi = IntInf.~ ai
          val conjTailInv =
            if ai = zeroI orelse isIdVec tailInv orelse Vector.sub (#isTrivialConj col, start) then tailInv
            else applyPhiPower (bdg, col, start, negAi, tailInv)
        in
          case Vector.sub (#relOrders col, start) of
            NONE => withHead (start, negAi, conjTailInv)
          | SOME r =>
              if ai = zeroI then conjTailInv
              else
                let
                  val rem = IntInf.- (r, ai)
                  val finalTail =
                    colMulFrom (bdg, col, start + 1, Vector.sub (#powInvVec col, start), conjTailInv)
                in
                  withHead (start, rem, finalTail)
                end
        end
    end

  and colPowFrom (bdg : budget, col : gpc_col, start : int, a : elt, k : IntInf.int) : elt =
    let
      val () = checkExpBits (bdg, "GpcGroup.pow", k)
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let
            val (q, r) = IntInf.quotRem (exp, twoI)
            val acc' = if r = oneI then colMulFrom (bdg, col, start, acc, base) else acc
          in
            if q = zeroI then acc'
            else go (colMulFrom (bdg, col, start, base, base), q, acc')
          end
    in
      if k = zeroI orelse isIdVec a then colIdentity col
      else if IntInf.< (k, zeroI) then
        go (colInvFrom (bdg, col, start, a), IntInf.~ k, colIdentity col)
      else
        go (a, k, colIdentity col)
    end

  and applyAutoVec (bdg : budget, col : gpc_col, i : int, phi : elt vector, x : elt) : elt =
    let
      val n = #n col
      val m = n - 1 - i
      fun go (k, acc) =
        if k >= m then acc
        else
          let
            val e = Vector.sub (x, i + 1 + k)
          in
            if e = zeroI then go (k + 1, acc)
            else
              let
                val img = Vector.sub (phi, k)
                val pw = colPowFrom (bdg, col, i + 1, img, e)
                val acc' = colMulFrom (bdg, col, i + 1, acc, pw)
                val () = checkVecBits (bdg, "GpcGroup.applyAuto", acc')
              in
                go (k + 1, acc')
              end
          end
    in
      go (0, colIdentity col)
    end

  and composeAutoVec (bdg : budget, col : gpc_col, i : int, phi1 : elt vector, phi2 : elt vector) : elt vector =
    Vector.map (fn u => applyAutoVec (bdg, col, i, phi2, u)) phi1

  and applyPhiPower (bdg : budget, col : gpc_col, i : int, e : IntInf.int, x : elt) : elt =
    if e = zeroI orelse isIdVec x then x
    else if e = oneI then applyAutoVec (bdg, col, i, Vector.sub (#conjPhi col, i), x)
    else if e = negOneI then applyAutoVec (bdg, col, i, Vector.sub (#invConjPhi col, i), x)
    else
      let
        val (basePhi, mag) =
          if IntInf.> (e, zeroI) then (Vector.sub (#conjPhi col, i), e)
          else (Vector.sub (#invConjPhi col, i), IntInf.~ e)
        val m = #n col - 1 - i
        val idPhi = Vector.tabulate (m, fn k => colGen (col, i + 1 + k))
        fun powPhi (curBase, exp, acc) =
          if exp = zeroI then acc
          else
            let
              val (q, r) = IntInf.quotRem (exp, twoI)
              val acc' = if r = oneI then composeAutoVec (bdg, col, i, acc, curBase) else acc
            in
              if q = zeroI then acc'
              else powPhi (composeAutoVec (bdg, col, i, curBase, curBase), q, acc')
            end
        val phiPow = powPhi (basePhi, mag, idPhi)
      in
        applyAutoVec (bdg, col, i, phiPow, x)
      end

  fun colMul (bdg : budget, col : gpc_col, a : elt, b : elt) : elt =
    colMulFrom (bdg, col, 0, a, b)

  fun colInv (bdg : budget, col : gpc_col, a : elt) : elt =
    colInvFrom (bdg, col, 0, a)

  fun colPow (bdg : budget, col : gpc_col, a : elt, k : IntInf.int) : elt =
    colPowFrom (bdg, col, 0, a, k)

  fun colConjugate (bdg : budget, col : gpc_col, x : elt, y : elt) : elt =
    colMul (bdg, col, colMul (bdg, col, colInv (bdg, col, y), x), y)

  fun colCommutator (bdg : budget, col : gpc_col, x : elt, y : elt) : elt =
    colMul (bdg, col, colMul (bdg, col, colInv (bdg, col, x), colInv (bdg, col, y)), colMul (bdg, col, x, y))

  fun colCollectWord (bdg : budget, col : gpc_col, start : int, w : word) : elt =
    List.foldl (fn ((gIdx, e), acc) =>
      if e = zeroI then acc
      else colMulFrom (bdg, col, start, acc, colPowFrom (bdg, col, start, colGen (col, gIdx), e)))
      (colIdentity col) w

  (* ---- Presentation Compilation & Full Sims Cyclic-Extension Consistency Verification ---- *)

  fun verifyCollectorConsistent (bdg : budget, col : gpc_col) : bool =
    let
      val n = #n col
      val ro = #relOrders col

      (* Check that a vector map `phi : G_{i+1} -> G_{i+1}` preserves ALL power and conjugate
         relations of G_{i+1}! *)
      fun isEndomorphismOfTail (i : int, phi : elt vector) : bool =
        let
          fun img j = Vector.sub (phi, j - i - 1)
          fun checkPows j =
            if j >= n then true
            else
              case Vector.sub (ro, j) of
                NONE => checkPows (j + 1)
              | SOME rj =>
                  let
                    val lhs = colPowFrom (bdg, col, i + 1, img j, rj)
                    val rhs = applyAutoVec (bdg, col, i, phi, Vector.sub (#powVec col, j))
                  in
                    lhs = rhs andalso checkPows (j + 1)
                  end
          fun checkConjs (j, k) =
            if j >= n - 1 then true
            else if k >= n then checkConjs (j + 1, j + 2)
            else
              let
                val ij = img j
                val ik = img k
                val lhs = colMulFrom (bdg, col, i + 1, colMulFrom (bdg, col, i + 1, colInvFrom (bdg, col, i + 1, ij), ik), ij)
                val origConj = Vector.sub (Vector.sub (#conjPhi col, j), k - j - 1)
                val rhs = applyAutoVec (bdg, col, i, phi, origConj)
              in
                lhs = rhs andalso checkConjs (j, k + 1)
              end
        in
          checkPows (i + 1) andalso checkConjs (i + 1, i + 2)
        end

      fun checkLevel i =
        if i < 0 then true
        else
          let
            val phi = Vector.sub (#conjPhi col, i)
            val psi = Vector.sub (#invConjPhi col, i)
            val okEndo = isEndomorphismOfTail (i, phi) andalso isEndomorphismOfTail (i, psi)
            val okInv =
              let
                fun go j =
                  if j >= n then true
                  else
                    let
                      val gj = colGen (col, j)
                      val p1 = applyAutoVec (bdg, col, i, psi, Vector.sub (phi, j - i - 1))
                      val p2 = applyAutoVec (bdg, col, i, phi, Vector.sub (psi, j - i - 1))
                    in
                      p1 = gj andalso p2 = gj andalso go (j + 1)
                    end
              in
                go (i + 1)
              end
            val okPow =
              case Vector.sub (ro, i) of
                NONE => true
              | SOME ri =>
                  let
                    val wi = Vector.sub (#powVec col, i)
                    val wiInv = Vector.sub (#powInvVec col, i)
                    val okFix = applyAutoVec (bdg, col, i, phi, wi) = wi
                    val okInner =
                      let
                        fun go j =
                          if j >= n then true
                          else
                            let
                              val gj = colGen (col, j)
                              val lhs = applyPhiPower (bdg, col, i, ri, gj)
                              val rhs = colMulFrom (bdg, col, i + 1, colMulFrom (bdg, col, i + 1, wiInv, gj), wi)
                            in
                              lhs = rhs andalso go (j + 1)
                            end
                      in
                        go (i + 1)
                      end
                  in
                    okFix andalso okInner
                  end
          in
            okEndo andalso okInv andalso okPow andalso checkLevel (i - 1)
          end
    in
      checkLevel (n - 1)
    end

  fun compilePresentation (bdg : budget, pres : presentation) : gpc_col =
    let
      val ro = #relOrders pres
      val n = Vector.length ro
      (* Validate relOrders *)
      val () =
        Vector.appi (fn (i, rOpt) =>
          case rOpt of
            NONE => ()
          | SOME r =>
              if IntInf.< (r, twoI) then
                E.raiseError (E.Domain, "GpcGroup.fromPresentation",
                  "relative order at index " ^ Int.toString i ^ " must be >= 2")
              else ()) ro

      fun checkUpperWord (label : string, lower : int, w : word) : unit =
        List.app (fn (g, _) =>
          if g <= lower orelse g >= n then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation",
              label ^ " references generator " ^ Int.toString g ^ " outside ("
              ^ Int.toString lower ^ ", " ^ Int.toString n ^ ")")
          else ()) w

      val rawPow : word option array = Array.array (n, NONE)
      val () =
        List.app (fn (i, w) =>
          if i < 0 orelse i >= n then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "power index out of range")
          else if not (Option.isSome (Vector.sub (ro, i))) then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "power relation given for infinite generator " ^ Int.toString i)
          else if Option.isSome (Array.sub (rawPow, i)) then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "duplicate power relation at " ^ Int.toString i)
          else
            (checkUpperWord ("power " ^ Int.toString i, i, w);
             Array.update (rawPow, i, SOME w))) (#powers pres)

      val rawConj : word option array array = Array.tabulate (n, fn j => Array.array (j, NONE))
      val () =
        List.app (fn (j, i, w) =>
          if i < 0 orelse j <= i orelse j >= n then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "conjugate indices must satisfy 0 <= i < j < n")
          else if Option.isSome (Array.sub (Array.sub (rawConj, j), i)) then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "duplicate conjugate (" ^ Int.toString j ^ "," ^ Int.toString i ^ ")")
          else
            (checkUpperWord ("conjugate (" ^ Int.toString j ^ "," ^ Int.toString i ^ ")", i, w);
             Array.update (Array.sub (rawConj, j), i, SOME w))) (#conjugates pres)

      val rawInvConj : word option array array = Array.tabulate (n, fn j => Array.array (j, NONE))
      val () =
        List.app (fn (j, i, w) =>
          if i < 0 orelse j <= i orelse j >= n then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "invConjugate indices must satisfy 0 <= i < j < n")
          else if Option.isSome (Array.sub (Array.sub (rawInvConj, j), i)) then
            E.raiseError (E.Domain, "GpcGroup.fromPresentation", "duplicate invConjugate (" ^ Int.toString j ^ "," ^ Int.toString i ^ ")")
          else
            (checkUpperWord ("invConjugate (" ^ Int.toString j ^ "," ^ Int.toString i ^ ")", i, w);
             Array.update (Array.sub (rawInvConj, j), i, SOME w))) (#invConjugates pres)

      val idV = Vector.tabulate (n, fn _ => zeroI)
      val powVecArr = Array.array (n, idV)
      val powInvVecArr = Array.array (n, idV)
      val conjPhiArr = Array.tabulate (n, fn i => Vector.tabulate (n - 1 - i, fn k => Vector.tabulate (n, fn c => if c = i + 1 + k then oneI else zeroI)))
      val invConjPhiArr = Array.tabulate (n, fn i => Vector.tabulate (n - 1 - i, fn k => Vector.tabulate (n, fn c => if c = i + 1 + k then oneI else zeroI)))
      val trivArr = Array.array (n, true)

      fun snapshot () : gpc_col = {
        n = n,
        relOrders = ro,
        powVec = Vector.tabulate (n, fn i => Array.sub (powVecArr, i)),
        powInvVec = Vector.tabulate (n, fn i => Array.sub (powInvVecArr, i)),
        conjPhi = Vector.tabulate (n, fn i => Array.sub (conjPhiArr, i)),
        invConjPhi = Vector.tabulate (n, fn i => Array.sub (invConjPhiArr, i)),
        isTrivialConj = Vector.tabulate (n, fn i => Array.sub (trivArr, i))
      }

      (* Build bottom-up from i = n - 1 down to 0 *)
      fun buildLevel i =
        if i < 0 then ()
        else
          let
            val snap = snapshot ()
            val m = n - 1 - i
            (* 1. Collect power relation in G_{i+1} *)
            val (pwV, pwInvV) =
              case Vector.sub (ro, i) of
                NONE => (idV, idV)
              | SOME _ =>
                  let
                    val w = case Array.sub (rawPow, i) of SOME w0 => w0 | NONE => []
                    val v = colCollectWord (bdg, snap, i + 1, w)
                    val vi = colInvFrom (bdg, snap, i + 1, v)
                  in
                    (v, vi)
                  end
            val () = Array.update (powVecArr, i, pwV)
            val () = Array.update (powInvVecArr, i, pwInvV)

            (* 2. Collect conjPhi[i] in G_{i+1} *)
            val phiVec =
              Vector.tabulate (m, fn k =>
                let
                  val j = i + 1 + k
                in
                  case Array.sub (Array.sub (rawConj, j), i) of
                    NONE => colGen (snap, j)
                  | SOME w => colCollectWord (bdg, snap, i + 1, w)
                end)
            val () = Array.update (conjPhiArr, i, phiVec)

            val allTriv =
              let
                fun go k =
                  if k >= m then true
                  else Vector.sub (phiVec, k) = colGen (snap, i + 1 + k) andalso go (k + 1)
              in
                go 0
              end

            (* 3. Collect or derive invConjPhi[i] in G_{i+1} *)
            val hasAnyExplicitInv =
              let
                fun go k =
                  if k >= m then false
                  else Option.isSome (Array.sub (Array.sub (rawInvConj, i + 1 + k), i)) orelse go (k + 1)
              in
                go 0
              end

            val psiVec : elt vector =
              if hasAnyExplicitInv then
                Vector.tabulate (m, fn k =>
                  let
                    val j = i + 1 + k
                  in
                    case Array.sub (Array.sub (rawInvConj, j), i) of
                      SOME w => colCollectWord (bdg, snap, i + 1, w)
                    | NONE => colGen (snap, j)
                  end)
              else if allTriv then
                phiVec
              else
                case Vector.sub (ro, i) of
                  SOME ri =>
                    (* Finite relative order r: psi(x) = w_i * phi^{r-1}(x) * w_i^-1! *)
                    let
                      val snap2 = snapshot ()
                      val () = Array.update (trivArr, i, false)
                      val snap3 = snapshot ()
                    in
                      Vector.tabulate (m, fn k =>
                        let
                          val gj = colGen (snap3, i + 1 + k)
                          val pR1 = applyPhiPower (bdg, snap3, i, IntInf.- (ri, oneI), gj)
                        in
                          colMulFrom (bdg, snap3, i + 1, colMulFrom (bdg, snap3, i + 1, pwV, pR1), pwInvV)
                        end)
                    end
                | NONE =>
                    (* Infinite relative order without explicit invConjugates:
                       Try (a) triangular bottom-up inversion, then (b) abelian GL(m, Z) matrix inversion! *)
                    let
                      fun tryTriangular () : elt vector option =
                        let
                          val outArr = Array.array (m, idV)
                          fun solve k =
                            if k < 0 then SOME (Vector.tabulate (m, fn idx => Array.sub (outArr, idx)))
                            else
                              let
                                val j = i + 1 + k
                                val img = Vector.sub (phiVec, k)
                                val d = vecDepth img
                              in
                                if d <> j then NONE
                                else
                                  let
                                    val lead = Vector.sub (img, j)
                                  in
                                    if lead <> oneI andalso lead <> negOneI then NONE
                                    else
                                      let
                                        (* img = g_j^lead * tail, with tail in G_{j+1}.
                                           Apply already-solved psi to tail! *)
                                        val tail = zeroOutHead (img, j)
                                        fun evalPsiTail (c, acc) =
                                          if c >= m then acc
                                          else
                                            let
                                              val e = Vector.sub (tail, i + 1 + c)
                                            in
                                              if e = zeroI then evalPsiTail (c + 1, acc)
                                              else
                                                evalPsiTail (c + 1,
                                                  colMulFrom (bdg, snap, i + 1, acc,
                                                    colPowFrom (bdg, snap, i + 1, Array.sub (outArr, c), e)))
                                            end
                                        val psiTail = evalPsiTail (k + 1, idV)
                                        val gj = colGen (snap, j)
                                        val psiGj =
                                          if lead = oneI then
                                            colMulFrom (bdg, snap, i + 1, gj, colInvFrom (bdg, snap, i + 1, psiTail))
                                          else
                                            colMulFrom (bdg, snap, i + 1, psiTail, colInvFrom (bdg, snap, i + 1, gj))
                                        val () = Array.update (outArr, k, psiGj)
                                      in
                                        solve (k - 1)
                                      end
                                  end
                              end
                        in
                          solve (m - 1)
                        end

                      fun tryAbelianGLZ () : elt vector option =
                        let
                          val allInfAb =
                            let
                              fun go k =
                                if k >= m then true
                                else
                                  let val j = i + 1 + k
                                  in not (Option.isSome (Vector.sub (ro, j)))
                                     andalso Array.sub (trivArr, j)
                                     andalso go (k + 1)
                                  end
                            in
                              go 0
                            end
                        in
                          if not allInfAb orelse m = 0 then NONE
                          else
                            let
                              val mat = IntMat.tabulate (m, m, fn (r, c) => Vector.sub (Vector.sub (phiVec, r), i + 1 + c))
                              val detM = IntMat.det mat
                            in
                              if detM <> oneI andalso detM <> negOneI then NONE
                              else
                                let
                                  val invM = IntMat.scale (detM, IntMat.adjoint mat)
                                in
                                  SOME (Vector.tabulate (m, fn r =>
                                    Vector.tabulate (n, fn colIdx =>
                                      if colIdx <= i then zeroI else IntMat.sub (invM, r, colIdx - i - 1))))
                                end
                            end
                        end
                    in
                      case tryTriangular () of
                        SOME v => v
                      | NONE =>
                          (case tryAbelianGLZ () of
                             SOME v => v
                           | NONE =>
                               E.raiseError
                                 (E.Domain, "GpcGroup.fromPresentation",
                                  "cannot derive invConjugates for infinite generator " ^ Int.toString i))
                    end

            val () = Array.update (invConjPhiArr, i, psiVec)
            val allTrivFinal =
              allTriv andalso
              let
                fun go k =
                  if k >= m then true
                  else Vector.sub (psiVec, k) = colGen (snap, i + 1 + k) andalso go (k + 1)
              in
                go 0
              end
            val () = Array.update (trivArr, i, allTrivFinal)
          in
            buildLevel (i - 1)
          end

      val () = buildLevel (n - 1)
      val finalCol = snapshot ()
    in
      if verifyCollectorConsistent (bdg, finalCol) then finalCol
      else
        E.raiseError (E.Domain, "GpcGroup.fromPresentation", "polycyclic presentation is not consistent")
    end

  (* ---- Canonical Induced Polycyclic Generating Sequence (IPGS / CGS) ---- *)

  fun siftWithExps (bdg : budget, col : gpc_col, cgs : cgs_entry vector, x : elt) : IntInf.int vector option =
    if not (validAmbientVec (col, x)) then NONE
    else
      let
        val k = Vector.length cgs
        val exps = Array.array (k, zeroI)
        fun go (idx : int, cur : elt) : bool =
          if idx >= k then isIdVec cur
          else
            let
              val entry = Vector.sub (cgs, idx)
              val d = #depth entry
              val cd = vecDepth cur
            in
              if cd < d then false
              else if cd > d then go (idx + 1, cur)
              else
                let
                  val e = Vector.sub (cur, d)
                  val lead = #lead entry
                in
                  if IntInf.rem (e, lead) <> zeroI then false
                  else
                    let
                      val q = IntInf.quot (e, lead)
                      val () = Array.update (exps, idx, q)
                      val hqInv = colPow (bdg, col, #elt entry, IntInf.~ q)
                      val cur' = colMul (bdg, col, hqInv, cur)
                    in
                      go (idx + 1, cur')
                    end
                end
            end
      in
        if go (0, x) then SOME (Vector.tabulate (k, fn i => Array.sub (exps, i)))
        else NONE
      end

  fun memberCgs (bdg : budget, col : gpc_col, cgs : cgs_entry vector, x : elt) : bool =
    Option.isSome (siftWithExps (bdg, col, cgs, x))

  fun buildSubCollector (bdg : budget, col : gpc_col, cgs : cgs_entry vector, isFull : bool) : gpc_col =
    if isFull then col
    else
      let
        val k = Vector.length cgs
        val ro = Vector.tabulate (k, fn i => #relOrd (Vector.sub (cgs, i)))
        fun mustSift (label : string, x : elt) : word =
          case siftWithExps (bdg, col, cgs, x) of
            SOME v => eltToWord v
          | NONE => E.raiseError (E.Domain, label, "internal IPGS closure failure")
        val powers =
          let
            fun go (i, acc) =
              if i >= k then List.rev acc
              else
                let
                  val e = Vector.sub (cgs, i)
                in
                  case #relOrd e of
                    NONE => go (i + 1, acc)
                  | SOME r =>
                      let
                        val pw = colPow (bdg, col, #elt e, r)
                      in
                        go (i + 1, (i, mustSift ("GpcGroup.subCol.pow", pw)) :: acc)
                      end
                end
          in
            go (0, [])
          end
        val (conjs, invConjs) =
          let
            fun go (i, j, cAcc, icAcc) =
              if i >= k - 1 then (List.rev cAcc, List.rev icAcc)
              else if j >= k then go (i + 1, i + 2, cAcc, icAcc)
              else
                let
                  val gi = #elt (Vector.sub (cgs, i))
                  val giInv = colInv (bdg, col, gi)
                  val gj = #elt (Vector.sub (cgs, j))
                  val c = colConjugate (bdg, col, gj, gi)
                  val ic = colConjugate (bdg, col, gj, giInv)
                in
                  go (i, j + 1,
                      (j, i, mustSift ("GpcGroup.subCol.conj", c)) :: cAcc,
                      (j, i, mustSift ("GpcGroup.subCol.invConj", ic)) :: icAcc)
                end
          in
            go (0, 1, [], [])
          end
      in
        compilePresentation (bdg, {relOrders = ro, powers = powers, conjugates = conjs, invConjugates = invConjs})
      end

  fun makeFull (col : gpc_col) : t =
    let
      val n = #n col
      val ro = #relOrders col
      val cgs =
        Vector.tabulate (n, fn i => {
          depth = i,
          lead = oneI,
          relOrd = Vector.sub (ro, i),
          elt = colGen (col, i)
        })
    in
      {ambient = col, cgs = cgs, isFull = true, subCol = col}
    end

  fun makeFromCgs (bdg : budget, col : gpc_col, cgs : cgs_entry vector) : t =
    let
      val isFull =
        Vector.length cgs = #n col andalso
        Vector.all (fn e => #lead e = oneI) cgs
      val subCol = buildSubCollector (bdg, col, cgs, isFull)
    in
      {ambient = col, cgs = cgs, isFull = isFull, subCol = subCol}
    end

  (* Sims polycyclic Sift-and-Close + Right-Echelonization (handles BOTH finite & infinite generators!) *)
  fun computeCgs (bdg : budget, col : gpc_col, gens : elt list) : cgs_entry vector =
    let
      val n = #n col
      val ro = #relOrders col
      val maxSteps = #maxIters (#math bdg)
      val table : (IntInf.int * elt) option array = Array.array (n, NONE)

      fun pushConjs (i : int, h : elt, q : elt list) : elt list =
        let
          val hInv = colInv (bdg, col, h)
          fun go (j, acc) =
            if j >= n then acc
            else if j = i then go (j + 1, acc)
            else
              case Array.sub (table, j) of
                NONE => go (j + 1, acc)
              | SOME (_, hj) =>
                  let
                    val hjInv = colInv (bdg, col, hj)
                    val (hi, hiInv, lo) = if i < j then (h, hInv, hj) else (hj, hjInv, h)
                    val c1 = colConjugate (bdg, col, lo, hi)
                    val c2 = colConjugate (bdg, col, lo, hiInv)
                  in
                    go (j + 1, c1 :: c2 :: acc)
                  end
        in
          go (0, q)
        end

      fun processQueue ([], _) = ()
        | processQueue (x :: rest, steps) =
            if steps > maxSteps then
              E.raiseError (E.Budget, "GpcGroup.subgroup", "IPGS closure exceeded maxIters budget")
            else if isIdVec x then processQueue (rest, steps)
            else
              let
                val i = vecDepth x
                val e0 = Vector.sub (x, i)
                (* Ensure positive leading exponent for infinite generator by inverting if e0 < 0 *)
                val (xPos, e) =
                  if IntInf.< (e0, zeroI) then (colInv (bdg, col, x), IntInf.~ e0)
                  else (x, e0)
              in
                case (Vector.sub (ro, i), Array.sub (table, i)) of
                  (NONE, NONE) =>
                    let
                      val () = Array.update (table, i, SOME (e, xPos))
                      val q1 = pushConjs (i, xPos, rest)
                    in
                      processQueue (q1, steps + 1)
                    end
                | (NONE, SOME (di, hi)) =>
                    if IntInf.rem (e, di) = zeroI then
                      let
                        val q = IntInf.quot (e, di)
                        val x' = colMul (bdg, col, colPow (bdg, col, hi, IntInf.~ q), xPos)
                      in
                        processQueue (x' :: rest, steps + 1)
                      end
                    else
                      let
                        val {g = g0, u, v} = FactorInt.gcdExt (di, e)
                        val hNew = colMul (bdg, col, colPow (bdg, col, hi, u), colPow (bdg, col, xPos, v))
                        val () = Array.update (table, i, SOME (g0, hNew))
                        val remOld = colMul (bdg, col, colPow (bdg, col, hNew, IntInf.~ (IntInf.quot (di, g0))), hi)
                        val remX = colMul (bdg, col, colPow (bdg, col, hNew, IntInf.~ (IntInf.quot (e, g0))), xPos)
                        val q1 = if isIdVec remOld then rest else remOld :: rest
                        val q2 = if isIdVec remX then q1 else remX :: q1
                        val q3 = pushConjs (i, hNew, q2)
                      in
                        processQueue (q3, steps + 1)
                      end
                | (SOME mi, NONE) =>
                    let
                      val {g = g0, u = u0, ...} = FactorInt.gcdExt (e, mi)
                      val (_, u) = divModEuc (u0, mi)
                      val h = if u = oneI then xPos else colPow (bdg, col, xPos, u)
                      val () = Array.update (table, i, SOME (g0, h))
                      val powH = colPow (bdg, col, h, IntInf.quot (mi, g0))
                      val remX = colMul (bdg, col, colPow (bdg, col, h, IntInf.~ (IntInf.quot (e, g0))), xPos)
                      val q1 = if isIdVec powH then rest else powH :: rest
                      val q2 = if isIdVec remX then q1 else remX :: q1
                      val q3 = pushConjs (i, h, q2)
                    in
                      processQueue (q3, steps + 1)
                    end
                | (SOME mi, SOME (di, hi)) =>
                    if IntInf.rem (e, di) = zeroI then
                      let
                        val q = IntInf.quot (e, di)
                        val x' = colMul (bdg, col, colPow (bdg, col, hi, IntInf.~ q), xPos)
                      in
                        processQueue (x' :: rest, steps + 1)
                      end
                    else
                      let
                        val {g = g0, u = u0, v = v0} = FactorInt.gcdExt (di, e)
                        val (_, u) = divModEuc (u0, mi)
                        val (_, v) = divModEuc (v0, mi)
                        val hNew = colMul (bdg, col, colPow (bdg, col, hi, u), colPow (bdg, col, xPos, v))
                        val () = Array.update (table, i, SOME (g0, hNew))
                        val powH = colPow (bdg, col, hNew, IntInf.quot (mi, g0))
                        val remOld = colMul (bdg, col, colPow (bdg, col, hNew, IntInf.~ (IntInf.quot (di, g0))), hi)
                        val remX = colMul (bdg, col, colPow (bdg, col, hNew, IntInf.~ (IntInf.quot (e, g0))), xPos)
                        val q1 = if isIdVec powH then rest else powH :: rest
                        val q2 = if isIdVec remOld then q1 else remOld :: q1
                        val q3 = if isIdVec remX then q2 else remX :: q2
                        val q4 = pushConjs (i, hNew, q3)
                      in
                        processQueue (q4, steps + 1)
                      end
              end

      val () = processQueue (gens, 0)

      (* Right-echelonization: bring hi[j] into [0, dj - 1] for all pivots j > i *)
      fun echelonize i =
        if i < 0 then ()
        else
          case Array.sub (table, i) of
            NONE => echelonize (i - 1)
          | SOME (di, hi0) =>
              let
                fun reduceAt (j, cur) =
                  if j >= n then cur
                  else
                    case Array.sub (table, j) of
                      NONE => reduceAt (j + 1, cur)
                    | SOME (dj, hj) =>
                        let
                          val ej = Vector.sub (cur, j)
                          val (q, _) = divModEuc (ej, dj)
                        in
                          if q = zeroI then reduceAt (j + 1, cur)
                          else reduceAt (j + 1, colMul (bdg, col, cur, colPow (bdg, col, hj, IntInf.~ q)))
                        end
                val hiCanon = reduceAt (i + 1, hi0)
                val () = Array.update (table, i, SOME (di, hiCanon))
              in
                echelonize (i - 1)
              end

      val () = echelonize (n - 1)

      fun collect (i, acc) =
        if i < 0 then Vector.fromList acc
        else
          case Array.sub (table, i) of
            NONE => collect (i - 1, acc)
          | SOME (di, hi) =>
              let
                val rOpt =
                  case Vector.sub (ro, i) of
                    NONE => NONE
                  | SOME mi => SOME (IntInf.quot (mi, di))
              in
                collect (i - 1, {depth = i, lead = di, relOrd = rOpt, elt = hi} :: acc)
              end
    in
      collect (n - 1, [])
    end

  fun trivialSubgroup (g : t) : t =
    makeFromCgs (defBdg, #ambient g, Vector.fromList [])

  fun sameAmbient (g1 : t, g2 : t) : bool =
    let
      val c1 = #ambient g1
      val c2 = #ambient g2
    in
      #n c1 = #n c2
      andalso #relOrders c1 = #relOrders c2
      andalso #powVec c1 = #powVec c2
      andalso #conjPhi c1 = #conjPhi c2
      andalso #invConjPhi c1 = #invConjPhi c2
    end

  (* ---- Public Construction, Conversions, and Element Arithmetic ---- *)

  fun fromPresentation (bdg : budget) (pres : presentation) : t =
    makeFull (compilePresentation (bdg, pres))

  fun isConsistent (bdg : budget) (g : t) : bool =
    verifyCollectorConsistent (bdg, #subCol g)

  fun fromPcGroup (pcg : pc_group) : t =
    let
      val pCol = PcGroup.collector pcg
      val n = PcCollector.numGens pCol
      val pRo = PcCollector.relOrders pCol
      val ro = Vector.tabulate (n, fn i => SOME (IntInf.fromInt (Vector.sub (pRo, i))))
      val gens = Vector.tabulate (n, fn i => PcCollector.generator (pCol, i))
      fun toW (v : int vector) : word =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let val e = Vector.sub (v, i)
              in if e = 0 then go (i - 1, acc) else go (i - 1, (i, IntInf.fromInt e) :: acc) end
        in
          go (Vector.length v - 1, [])
        end
      val powers =
        List.tabulate (n, fn i =>
          let
            val gi = Vector.sub (gens, i)
            val pi = IntInf.fromInt (Vector.sub (pRo, i))
          in
            (i, toW (PcCollector.pow defBdg (pCol, gi, pi)))
          end)
      val (conjs, invConjs) =
        let
          fun go (i, j, cA, icA) =
            if i >= n - 1 then (List.rev cA, List.rev icA)
            else if j >= n then go (i + 1, i + 2, cA, icA)
            else
              let
                val gi = Vector.sub (gens, i)
                val giInv = PcCollector.inv defBdg (pCol, gi)
                val gj = Vector.sub (gens, j)
                val c = PcCollector.conjugate defBdg (pCol, gj, gi)
                val ic = PcCollector.conjugate defBdg (pCol, gj, giInv)
              in
                go (i, j + 1, (j, i, toW c) :: cA, (j, i, toW ic) :: icA)
              end
        in
          go (0, 1, [], [])
        end
    in
      fromPresentation defBdg {relOrders = ro, powers = powers, conjugates = conjs, invConjugates = invConjs}
    end

  fun numGenerators (g : t) : int = Vector.length (#cgs g)

  fun relOrders (g : t) : IntInf.int option vector =
    Vector.map #relOrd (#cgs g)

  fun hirschNumber (g : t) : int =
    Vector.foldl (fn (e, acc) => case #relOrd e of NONE => acc + 1 | SOME _ => acc) 0 (#cgs g)

  fun isFinite (g : t) : bool = hirschNumber g = 0

  fun orderOpt (g : t) : IntInf.int option =
    if not (isFinite g) then NONE
    else
      SOME (Vector.foldl (fn (e, acc) =>
        case #relOrd e of SOME r => IntInf.* (acc, r) | NONE => acc) oneI (#cgs g))

  fun toPcGroupOpt (g : t) : pc_group option =
    if not (isFinite g) then NONE
    else
      let
        val col = #subCol g
        val n = #n col
        val ro =
          Vector.tabulate (n, fn i =>
            case Vector.sub (#relOrders col, i) of
              SOME r => (IntInf.toInt r handle Overflow =>
                E.raiseError (E.Domain, "GpcGroup.toPcGroupOpt", "relative order exceeds int range"))
            | NONE => E.raiseError (E.Domain, "GpcGroup.toPcGroupOpt", "infinite generator in finite group"))
        fun toIntWord (v : elt) : (int * int) list =
          let
            fun go (i, acc) =
              if i < 0 then acc
              else
                let val e = Vector.sub (v, i)
                in if e = zeroI then go (i - 1, acc) else go (i - 1, (i, IntInf.toInt e) :: acc) end
          in
            go (n - 1, [])
          end
        val powers = Vector.tabulate (n, fn i => toIntWord (Vector.sub (#powVec col, i)))
        val conjs =
          let
            fun go (i, j, acc) =
              if i >= n - 1 then List.rev acc
              else if j >= n then go (i + 1, i + 2, acc)
              else
                let
                  val w = toIntWord (Vector.sub (Vector.sub (#conjPhi col, i), j - i - 1))
                in
                  go (i, j + 1, (j, i, w) :: acc)
                end
          in
            go (0, 1, [])
          end
      in
        SOME (PcGroup.fromPresentation defBdg {relOrders = ro, powers = powers, conjugates = conjs})
      end

  fun fromAbelianGroup (ab : AbelianGroup.t) : t =
    let
      val r = AbelianGroup.freeRank ab
      val invs = AbelianGroup.invariants ab
      val ro = Vector.fromList (List.tabulate (r, fn _ => NONE) @ List.map SOME invs)
    in
      fromPresentation defBdg {relOrders = ro, powers = [], conjugates = [], invConjugates = []}
    end

  fun identity (g : t) : elt = colIdentity (#ambient g)
  fun generators (g : t) : elt list = Vector.foldr (fn (e, a) => #elt e :: a) [] (#cgs g)
  fun exponents (x : elt) : IntInf.int vector = x

  fun member (bdg : budget) (g : t, x : elt) : bool =
    if #isFull g then validAmbientVec (#ambient g, x)
    else memberCgs (bdg, #ambient g, #cgs g, x)

  fun checkMember (bdg : budget, oper : string, g : t, x : elt) : unit =
    let
      val n = #n (#ambient g)
    in
      if Vector.length x <> n then
        E.raiseError (E.DimensionMismatch, oper, "exponent vector length mismatch")
      else if not (member bdg (g, x)) then
        E.raiseError (E.Domain, oper, "element does not belong to polycyclic group")
      else ()
    end

  fun fromExponents (g : t, v : IntInf.int vector) : elt =
    (checkMember (defBdg, "GpcGroup.fromExponents", g, v); v)

  fun mul (bdg : budget) (g : t, a : elt, b : elt) : elt =
    (checkMember (bdg, "GpcGroup.mul", g, a);
     checkMember (bdg, "GpcGroup.mul", g, b);
     colMul (bdg, #ambient g, a, b))

  fun inv (bdg : budget) (g : t, a : elt) : elt =
    (checkMember (bdg, "GpcGroup.inv", g, a);
     colInv (bdg, #ambient g, a))

  fun pow (bdg : budget) (g : t, a : elt, k : IntInf.int) : elt =
    (checkMember (bdg, "GpcGroup.pow", g, a);
     colPow (bdg, #ambient g, a, k))

  fun conjugate (bdg : budget) (g : t, x : elt, y : elt) : elt =
    (checkMember (bdg, "GpcGroup.conjugate", g, x);
     checkMember (bdg, "GpcGroup.conjugate", g, y);
     colConjugate (bdg, #ambient g, x, y))

  fun commutator (bdg : budget) (g : t, x : elt, y : elt) : elt =
    (checkMember (bdg, "GpcGroup.commutator", g, x);
     checkMember (bdg, "GpcGroup.commutator", g, y);
     colCommutator (bdg, #ambient g, x, y))

  fun elemOrderOpt (bdg : budget) (g : t, x : elt) : IntInf.int option =
    let
      val () = checkMember (bdg, "GpcGroup.elemOrderOpt", g, x)
      val col = #ambient g
      val cgs = #cgs g
      val k = Vector.length cgs
      fun go (cur : elt, multAcc : IntInf.int) : IntInf.int option =
        if isIdVec cur then SOME multAcc
        else
          case siftWithExps (bdg, col, cgs, cur) of
            NONE => E.raiseError (E.Domain, "GpcGroup.elemOrderOpt", "internal sift error")
          | SOME exps =>
              let
                fun firstNonZero i =
                  if i >= k then k
                  else if Vector.sub (exps, i) <> zeroI then i
                  else firstNonZero (i + 1)
                val s = firstNonZero 0
                val entry = Vector.sub (cgs, s)
              in
                case #relOrd entry of
                  NONE => NONE
                | SOME rs =>
                    let
                      val cs = Vector.sub (exps, s)
                      val stepOrd = IntInf.quot (rs, FactorInt.gcd (IntInf.abs cs, rs))
                      val nextCur = colPow (bdg, col, cur, stepOrd)
                    in
                      go (nextCur, IntInf.* (multAcc, stepOrd))
                    end
              end
    in
      go (x, oneI)
    end

  fun isAbelian (g : t) : bool =
    let
      val cgs = #cgs g
      val k = Vector.length cgs
      val col = #ambient g
      fun check (i, j) =
        if i >= k - 1 then true
        else if j >= k then check (i + 1, i + 2)
        else
          isIdVec (colCommutator (defBdg, col, #elt (Vector.sub (cgs, i)), #elt (Vector.sub (cgs, j))))
          andalso check (i, j + 1)
    in
      check (0, 1)
    end

  fun groupCtx (bdg : budget) (g : t) : elt RingCtx.group_ctx = {
    name = "GpcGroup(h=" ^ Int.toString (hirschNumber g) ^ ")",
    isAbelian = isAbelian g,
    identity = identity g,
    isIdentity = isIdVec,
    equal = fn (a, b) => a = b,
    compare = compareElt,
    toString = eltToString,
    mul = fn (a, b) => mul bdg (g, a, b),
    inv = fn a => inv bdg (g, a),
    pow = fn (a, k) => pow bdg (g, a, k),
    orderOpt = orderOpt g,
    randomOpt = NONE
  }

  (* ---- Subgroups, Index, Normality, Quotient, Series ---- *)

  fun subgroup (bdg : budget) (g : t, gens : elt list) : t =
    let
      val () = List.app (fn x => checkMember (bdg, "GpcGroup.subgroup", g, x)) gens
      val cgs = computeCgs (bdg, #ambient g, gens)
    in
      makeFromCgs (bdg, #ambient g, cgs)
    end

  fun equalSub (g1 : t, g2 : t) : bool =
    sameAmbient (g1, g2) andalso #cgs g1 = #cgs g2

  fun isSubgroup (bdg : budget, h : t, g : t) : bool =
    sameAmbient (h, g) andalso
    Vector.all (fn e => member bdg (g, #elt e)) (#cgs h)

  fun indexOpt (bdg : budget) (g : t, h : t) : IntInf.int option =
    if not (isSubgroup (bdg, h, g)) then
      E.raiseError (E.Domain, "GpcGroup.indexOpt", "h is not a subgroup of g")
    else
      let
        val col = #ambient g
        val n = #n col
        val ro = #relOrders col
        val gArr = Array.array (n, NONE : cgs_entry option)
        val hArr = Array.array (n, NONE : cgs_entry option)
        val () = Vector.app (fn e => Array.update (gArr, #depth e, SOME e)) (#cgs g)
        val () = Vector.app (fn e => Array.update (hArr, #depth e, SOME e)) (#cgs h)
        fun go (i, acc) =
          if i >= n then SOME acc
          else
            case Vector.sub (ro, i) of
              NONE =>
                (case (Array.sub (gArr, i), Array.sub (hArr, i)) of
                   (NONE, NONE) => go (i + 1, acc)
                 | (SOME _, NONE) => NONE
                 | (SOME eG, SOME eH) => go (i + 1, IntInf.* (acc, IntInf.quot (#lead eH, #lead eG)))
                 | (NONE, SOME _) => E.raiseError (E.Domain, "GpcGroup.indexOpt", "internal subgroup invariant"))
            | SOME ri =>
                let
                  val dG = case Array.sub (gArr, i) of NONE => ri | SOME eG => #lead eG
                  val dH = case Array.sub (hArr, i) of NONE => ri | SOME eH => #lead eH
                in
                  go (i + 1, IntInf.* (acc, IntInf.quot (dH, dG)))
                end
      in
        go (0, oneI)
      end

  fun isNormal (bdg : budget) (n : t, g : t) : bool =
    isSubgroup (bdg, n, g) andalso
    let
      val col = #ambient g
      val cgsN = #cgs n
      val cgsG = #cgs g
    in
      Vector.all (fn en =>
        Vector.all (fn eg =>
          let
            val a = #elt en
            val b = #elt eg
            val c1 = colConjugate (bdg, col, a, b)
          in
            member bdg (n, c1) andalso
            (case #relOrd eg of
               SOME _ => true
             | NONE => member bdg (n, colConjugate (bdg, col, a, colInv (bdg, col, b))))
          end) cgsG) cgsN
    end

  fun normalClosure (bdg : budget, g : t, h : t) : t =
    let
      val col = #ambient g
      val gGens = generators g
      val gInvGens = List.map (fn x => colInv (bdg, col, x)) gGens
      val allConjBy = gGens @ gInvGens
      fun loop (curCgs : cgs_entry vector) : cgs_entry vector =
        let
          val curGens = Vector.foldr (fn (e, a) => #elt e :: a) [] curCgs
          val extras =
            List.foldl (fn (a, acc) =>
              List.foldl (fn (b, acc2) =>
                let
                  val c = colConjugate (bdg, col, a, b)
                in
                  if memberCgs (bdg, col, curCgs, c) then acc2 else c :: acc2
                end) acc allConjBy) [] curGens
        in
          if List.null extras then curCgs
          else loop (computeCgs (bdg, col, extras @ curGens))
        end
    in
      makeFromCgs (bdg, col, loop (#cgs h))
    end

  fun commutatorSubgroup (bdg : budget, g : t, a : t, b : t) : t =
    let
      val col = #ambient g
      val aGens = generators a
      val bGens = generators b
      val comms =
        List.concat
          (List.map (fn x =>
            List.map (fn y => colCommutator (bdg, col, x, y)) bGens) aGens)
      val base = subgroup bdg (g, comms)
      val joinAB = subgroup bdg (g, aGens @ bGens)
    in
      normalClosure (bdg, joinAB, base)
    end

  fun derivedSubgroup (bdg : budget) (g : t) : t = commutatorSubgroup (bdg, g, g, g)

  fun derivedSeries (bdg : budget) (g : t) : t list =
    let
      fun go (cur, acc) =
        if numGenerators cur = 0 then List.rev (cur :: acc)
        else
          let
            val nxt = derivedSubgroup bdg cur
          in
            if equalSub (nxt, cur) then List.rev (cur :: acc)
            else go (nxt, cur :: acc)
          end
    in
      go (g, [])
    end

  fun lowerCentralSeries (bdg : budget) (g : t) : t list =
    let
      val maxDepth = Int.max (#maxCompTreeDepth bdg, 1)
      fun go (cur, depth, acc) =
        if depth >= maxDepth orelse numGenerators cur = 0 then List.rev (cur :: acc)
        else
          let
            val nxt = commutatorSubgroup (bdg, g, cur, g)
          in
            if equalSub (nxt, cur) then List.rev (cur :: acc)
            else go (nxt, depth + 1, cur :: acc)
          end
    in
      go (g, 0, [])
    end

  fun quotient (bdg : budget) (g : t, n : t) : {quot : t, hom : (elt, elt) MathMap.hom} =
    if not (isNormal bdg (n, g)) then
      E.raiseError (E.Domain, "GpcGroup.quotient", "n is not a normal subgroup of g")
    else
      let
        val col = #ambient g
        val ambientN = #n col
        val ambientRo = #relOrders col
        val cgsG = #cgs g
        val cgsN = #cgs n
        val nArr = Array.array (ambientN, NONE : cgs_entry option)
        val () = Vector.app (fn e => Array.update (nArr, #depth e, SOME e)) cgsN

        type qstep = {
          depth : int,
          dG : IntInf.int,
          hG : elt,
          qOrdOpt : IntInf.int option,  (* SOME 1 => collapsed, SOME q (q>=2) => finite, NONE => infinite *)
          qIdx : int,
          hNOpt : elt option
        }

        val (stepsVec, qGensVec, qRelOrdsVec) =
          let
            val kG = Vector.length cgsG
            fun build (idx, qIdx, sAcc, gAcc, rAcc) =
              if idx >= kG then
                (Vector.fromList (List.rev sAcc),
                 Vector.fromList (List.rev gAcc),
                 Vector.fromList (List.rev rAcc))
              else
                let
                  val eG = Vector.sub (cgsG, idx)
                  val d = #depth eG
                  val dG = #lead eG
                in
                  case Vector.sub (ambientRo, d) of
                    SOME mi =>
                      let
                        val (dN, hNOpt) =
                          case Array.sub (nArr, d) of
                            NONE => (mi, NONE)
                          | SOME eN => (#lead eN, SOME (#elt eN))
                        val qOrd = IntInf.quot (dN, dG)
                      in
                        if qOrd = oneI then
                          build (idx + 1, qIdx,
                                 {depth = d, dG = dG, hG = #elt eG, qOrdOpt = SOME oneI, qIdx = ~1, hNOpt = hNOpt} :: sAcc,
                                 gAcc, rAcc)
                        else
                          build (idx + 1, qIdx + 1,
                                 {depth = d, dG = dG, hG = #elt eG, qOrdOpt = SOME qOrd, qIdx = qIdx, hNOpt = hNOpt} :: sAcc,
                                 #elt eG :: gAcc, SOME qOrd :: rAcc)
                      end
                  | NONE =>
                      (case Array.sub (nArr, d) of
                         NONE =>
                           build (idx + 1, qIdx + 1,
                                  {depth = d, dG = dG, hG = #elt eG, qOrdOpt = NONE, qIdx = qIdx, hNOpt = NONE} :: sAcc,
                                  #elt eG :: gAcc, NONE :: rAcc)
                       | SOME eN =>
                           let
                             val qOrd = IntInf.quot (#lead eN, dG)
                           in
                             if qOrd = oneI then
                               build (idx + 1, qIdx,
                                      {depth = d, dG = dG, hG = #elt eG, qOrdOpt = SOME oneI, qIdx = ~1, hNOpt = SOME (#elt eN)} :: sAcc,
                                      gAcc, rAcc)
                             else
                               build (idx + 1, qIdx + 1,
                                      {depth = d, dG = dG, hG = #elt eG, qOrdOpt = SOME qOrd, qIdx = qIdx, hNOpt = SOME (#elt eN)} :: sAcc,
                                      #elt eG :: gAcc, SOME qOrd :: rAcc)
                           end)
                end
          in
            build (0, 0, [], [], [])
          end

        val qN = Vector.length qRelOrdsVec

        fun projectChecked (x : elt) : elt =
          if not (member bdg (g, x)) then
            E.raiseError (E.Domain, "GpcGroup.quotient.hom", "element not in domain group")
          else
            let
              val out = Array.array (qN, zeroI)
              val kS = Vector.length stepsVec
              fun go (idx, cur) =
                if idx >= kS then
                  if isIdVec cur then Vector.tabulate (qN, fn i => Array.sub (out, i))
                  else E.raiseError (E.Domain, "GpcGroup.quotient.hom", "internal quotient sift mismatch")
                else
                  let
                    val st = Vector.sub (stepsVec, idx)
                    val d = #depth st
                    val e = Vector.sub (cur, d)
                  in
                    if e = zeroI then go (idx + 1, cur)
                    else
                      let
                        val c = IntInf.quot (e, #dG st)
                      in
                        case #qOrdOpt st of
                          NONE =>
                            let
                              val () = Array.update (out, #qIdx st, c)
                              val cur' = colMul (bdg, col, colPow (bdg, col, #hG st, IntInf.~ c), cur)
                            in
                              go (idx + 1, cur')
                            end
                        | SOME qOrd =>
                            let
                              val (k, a) = divModEuc (c, qOrd)
                              val () = if #qIdx st >= 0 then Array.update (out, #qIdx st, a) else ()
                              val cur1 =
                                if a = zeroI then cur
                                else colMul (bdg, col, colPow (bdg, col, #hG st, IntInf.~ a), cur)
                              val cur2 =
                                if k = zeroI then cur1
                                else
                                  case #hNOpt st of
                                    NONE => E.raiseError (E.Domain, "GpcGroup.quotient", "internal hN missing")
                                  | SOME hN => colMul (bdg, col, colPow (bdg, col, hN, IntInf.~ k), cur1)
                            in
                              go (idx + 1, cur2)
                            end
                      end
                  end
            in
              go (0, x)
            end

        val qPowers =
          let
            fun go (i, acc) =
              if i >= qN then List.rev acc
              else
                case Vector.sub (qRelOrdsVec, i) of
                  NONE => go (i + 1, acc)
                | SOME qi =>
                    let
                      val gi = Vector.sub (qGensVec, i)
                      val pw = colPow (bdg, col, gi, qi)
                    in
                      go (i + 1, (i, eltToWord (projectChecked pw)) :: acc)
                    end
          in
            go (0, [])
          end

        val (qConjs, qInvConjs) =
          let
            fun go (i, j, cA, icA) =
              if i >= qN - 1 then (List.rev cA, List.rev icA)
              else if j >= qN then go (i + 1, i + 2, cA, icA)
              else
                let
                  val gi = Vector.sub (qGensVec, i)
                  val giInv = colInv (bdg, col, gi)
                  val gj = Vector.sub (qGensVec, j)
                  val c = colConjugate (bdg, col, gj, gi)
                  val ic = colConjugate (bdg, col, gj, giInv)
                in
                  go (i, j + 1,
                      (j, i, eltToWord (projectChecked c)) :: cA,
                      (j, i, eltToWord (projectChecked ic)) :: icA)
                end
          in
            go (0, 1, [], [])
          end

        val quotGrp =
          fromPresentation bdg {
            relOrders = qRelOrdsVec,
            powers = qPowers,
            conjugates = qConjs,
            invConjugates = qInvConjs
          }

        fun liftQ (y : elt) : elt option =
          if not (member bdg (quotGrp, y)) then NONE
          else
            let
              fun go (i, acc) =
                if i >= qN then SOME acc
                else
                  let
                    val e = Vector.sub (y, i)
                  in
                    if e = zeroI then go (i + 1, acc)
                    else go (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (qGensVec, i), e)))
                  end
            in
              go (0, identity g)
            end

        val m = MathMap.totalMap {
          domainName = "GpcGroup",
          codomainName = "GpcGroup/N",
          apply = projectChecked,
          preimageOpt = SOME liftQ
        }
        val hom = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = m,
          isInjectiveOpt = SOME (numGenerators n = 0),
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME (generators n),
          imageGensOpt = SOME (generators quotGrp)
        }
      in
        {quot = quotGrp, hom = hom}
      end

  fun abelianQuotient (bdg : budget) (g : t) : {quot : AbelianGroup.t, hom : (elt, AbelianGroup.elt) MathMap.hom} =
    let
      val g' = derivedSubgroup bdg g
      val {quot = q, hom = qHom} = quotient bdg (g, g')
      val qCol = #ambient q
      val k = #n qCol
      val ro = #relOrders qCol
      val relRowsList =
        let
          fun go (i, acc) =
            if i >= k then List.rev acc
            else
              case Vector.sub (ro, i) of
                NONE => go (i + 1, acc)
              | SOME ri =>
                  let
                    val pw = Vector.sub (#powVec qCol, i)
                    val row =
                      Vector.tabulate (k, fn j =>
                        if j = i then ri
                        else if j > i then IntInf.~ (Vector.sub (pw, j))
                        else zeroI)
                  in
                    go (i + 1, row :: acc)
                  end
        in
          go (0, [])
        end
      val {group = ab, project = abProj, lift = abLift} =
        AbelianGroup.fromRelations (k, Vector.fromList relRowsList)
      fun applyFn (x : elt) : AbelianGroup.elt =
        abProj (MathMap.applyHom (qHom, x))
      fun preFn (y : AbelianGroup.elt) : elt option =
        let
          val v = abLift y
          fun go (i, acc) =
            if i >= k then acc
            else
              let val e = Vector.sub (v, i)
              in if e = zeroI then go (i + 1, acc)
                 else go (i + 1, colMul (bdg, qCol, acc, colPow (bdg, qCol, colGen (qCol, i), e))) end
        in
          MathMap.preimageHom (qHom, go (0, identity q))
        end
      val m = MathMap.totalMap {
        domainName = "GpcGroup",
        codomainName = "AbelianGroup",
        apply = applyFn,
        preimageOpt = SOME preFn
      }
      val hom = MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = m,
        isInjectiveOpt = SOME (numGenerators g' = 0),
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME (generators g'),
        imageGensOpt = SOME (GroupOps.abelianGenerators ab)
      }
    in
      {quot = ab, hom = hom}
    end

  fun nilpotentQuotient (bdg : budget) (g : t, c : int) : {quot : t, hom : (elt, elt) MathMap.hom} =
    if c < 0 then
      E.raiseError (E.Domain, "GpcGroup.nilpotentQuotient", "nilpotency class c must be >= 0")
    else
      let
        fun gamma (step : int, cur : t) : t =
          if step >= c orelse numGenerators cur = 0 then cur
          else
            let
              val nxt = commutatorSubgroup (bdg, g, cur, g)
            in
              if equalSub (nxt, cur) then cur
              else gamma (step + 1, nxt)
            end
        val ker = gamma (0, g)
      in
        quotient bdg (g, ker)
      end

  fun evalWordInCtx (ctx : 'g RingCtx.group_ctx, imgVec : 'g vector, w : word) : 'g =
    List.foldl (fn ((idx, e), acc) =>
      if e = zeroI then acc
      else #mul ctx (acc, #pow ctx (Vector.sub (imgVec, idx), e)))
      (#identity ctx) w

  fun homFromImages (bdg : budget) (g : t, dst : 'g RingCtx.group_ctx, images : 'g list) : (elt, 'g) MathMap.hom =
    let
      val k = numGenerators g
      val () =
        if List.length images <> k then
          E.raiseError (E.Domain, "GpcGroup.homFromImages",
            "expected " ^ Int.toString k ^ " generator images, got " ^ Int.toString (List.length images))
        else ()
      val imgVec = Vector.fromList images
      val col = #subCol g
      val ro = #relOrders col
      val eqDst = #equal dst
      val () =
        let
          fun checkPows i =
            if i >= k then ()
            else
              case Vector.sub (ro, i) of
                NONE => checkPows (i + 1)
              | SOME ri =>
                  let
                    val lhs = #pow dst (Vector.sub (imgVec, i), ri)
                    val rhs = evalWordInCtx (dst, imgVec, eltToWord (Vector.sub (#powVec col, i)))
                  in
                    if not (eqDst (lhs, rhs)) then
                      E.raiseError (E.Domain, "GpcGroup.homFromImages", "images fail power relation at " ^ Int.toString i)
                    else checkPows (i + 1)
                  end
          fun checkConjs (i, j) =
            if i >= k - 1 then ()
            else if j >= k then checkConjs (i + 1, i + 2)
            else
              let
                val gi = Vector.sub (imgVec, i)
                val giInv = #inv dst gi
                val gj = Vector.sub (imgVec, j)
                val lhs1 = #mul dst (#mul dst (giInv, gj), gi)
                val rhs1 = evalWordInCtx (dst, imgVec, eltToWord (Vector.sub (Vector.sub (#conjPhi col, i), j - i - 1)))
                val lhs2 = #mul dst (#mul dst (gi, gj), giInv)
                val rhs2 = evalWordInCtx (dst, imgVec, eltToWord (Vector.sub (Vector.sub (#invConjPhi col, i), j - i - 1)))
              in
                if not (eqDst (lhs1, rhs1)) orelse not (eqDst (lhs2, rhs2)) then
                  E.raiseError (E.Domain, "GpcGroup.homFromImages",
                    "images fail conjugate relation (" ^ Int.toString j ^ "," ^ Int.toString i ^ ")")
                else checkConjs (i, j + 1)
              end
        in
          checkPows 0;
          checkConjs (0, 1)
        end
      fun applyFn (x : elt) : 'g =
        case siftWithExps (bdg, #ambient g, #cgs g, x) of
          NONE => E.raiseError (E.Domain, "GpcGroup.homFromImages.apply", "element not in domain group")
        | SOME localV => evalWordInCtx (dst, imgVec, eltToWord localV)
      val m = MathMap.totalMap {
        domainName = "GpcGroup",
        codomainName = #name dst,
        apply = applyFn,
        preimageOpt = NONE
      }
    in
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = m,
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME images
      }
    end

  (* ---- Integer Linear Algebra Helpers for Z^d / F_p^d Polycyclic Layers ---- *)

  fun intVecAdd (a : elt, b : elt) : elt =
    Vector.tabulate (Vector.length a, fn i => IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)))

  fun intVecSub (a : elt, b : elt) : elt =
    Vector.tabulate (Vector.length a, fn i => IntInf.- (Vector.sub (a, i), Vector.sub (b, i)))

  fun intVecNeg (a : elt) : elt =
    Vector.map IntInf.~ a

  fun intVecMulMat (v : elt, m : IntMat.t) : elt =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun go (i, acc) =
            if i >= r then acc
            else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          go (0, zeroI)
        end)
    end

  (* Reduce row vector v modulo a row-HNF matrix H (with optional modulus pOpt for F_p^d)!
     Returns (reducedVec, coordsInH). *)
  fun reduceModHnf (v : elt, hMat : IntMat.t) : elt * IntInf.int vector =
    let
      val r = IntMat.rows hMat
      val c = Vector.length v
      val cur = Array.tabulate (c, fn j => Vector.sub (v, j))
      val coeffs = Array.array (r, zeroI)
      fun pivotCol rowIdx =
        let
          fun go j =
            if j >= c then c
            else if IntMat.sub (hMat, rowIdx, j) <> zeroI then j
            else go (j + 1)
        in
          go 0
        end
      fun step rowIdx =
        if rowIdx >= r then ()
        else
          let
            val pc = pivotCol rowIdx
          in
            if pc >= c then step (rowIdx + 1)
            else
              let
                val piv = IntMat.sub (hMat, rowIdx, pc)
                val valAt = Array.sub (cur, pc)
                val (q, _) = divModEuc (valAt, piv)
              in
                if q = zeroI then step (rowIdx + 1)
                else
                  let
                    val () = Array.update (coeffs, rowIdx, q)
                    fun subCol j =
                      if j >= c then ()
                      else
                        (Array.update (cur, j, IntInf.- (Array.sub (cur, j), IntInf.* (q, IntMat.sub (hMat, rowIdx, j))));
                         subCol (j + 1))
                  in
                    subCol pc;
                    step (rowIdx + 1)
                  end
              end
          end
      val () = step 0
    in
      (Vector.tabulate (c, fn j => Array.sub (cur, j)),
       Vector.tabulate (r, fn i => Array.sub (coeffs, i)))
    end

  (* Solve x * A = b over Z (A : r x c, b : length c) using IntMat.hnfWithTransform! *)
  fun solveIntLeft (aMat : IntMat.t, b : elt) : elt option =
    let
      val r = IntMat.rows aMat
      val c = IntMat.cols aMat
    in
      if r = 0 then
        if isIdVec b then SOME (Vector.fromList []) else NONE
      else
        let
          val {h, t} = IntMat.hnfWithTransform aMat
          val (rem, hCoords) = reduceModHnf (b, h)
        in
          if not (isIdVec rem) then NONE
          else
            (* b = hCoords * h = (hCoords * t) * aMat *)
            SOME (intVecMulMat (hCoords, t))
        end
    end

  (* ---- Normal Abelian Series (Layers are EITHER free abelian Z^d OR elementary abelian F_p^d) ---- *)

  datatype layer_kind =
      LayerFree of int                (* Z^d *)
    | LayerMod of int * IntInf.int    (* (Z/pZ)^d with prime p *)

  type ab_layer = {
    hi : t,
    lo : t,
    kind : layer_kind,
    dim : int,
    basis : elt vector,               (* lifts of basis of hi/lo in ambient g *)
    project : elt -> elt              (* projects any x in hi to its coordinates in Z^d or F_p^d *)
  }

  (* Compute a normal series G = N_0 > N_1 > ... > N_r = 1 where each factor N_k / N_{k+1} is
     either Z^d or F_p^d (with prime p)! *)
  fun computeNormalAbelianSeries (bdg : budget, g : t) : ab_layer list =
    let
      val col = #ambient g
      val ds = derivedSeries bdg g

      fun buildLayerFromQuot (hi : t, lo : t, kind : layer_kind, q : t, qHom : (elt, elt) MathMap.hom, basisQ : elt list) : ab_layer =
        let
          val d = List.length basisQ
          val basisVec =
            Vector.fromList
              (List.map (fn y =>
                case MathMap.preimageHom (qHom, y) of
                  SOME x => x
                | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "preimage failed")) basisQ)
          (* Project x in hi -> coordinates in basisQ *)
          val qCol = #ambient q
          val cgsQ = #cgs q
          val projFn =
            fn x =>
              let
                val qx = MathMap.applyHom (qHom, x)
              in
                case siftWithExps (bdg, qCol, cgsQ, qx) of
                  SOME v => v
                | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "layer projection failed")
              end
        in
          {hi = hi, lo = lo, kind = kind, dim = d, basis = basisVec, project = projFn}
        end

      fun splitAbelianFactor (hi : t, lo : t, acc : ab_layer list) : ab_layer list =
        let
          val {quot = q, hom = qHom} = quotient bdg (hi, lo)
        in
          if numGenerators q = 0 then acc
          else
            let
              (* Compute canonical AbelianGroup decomposition Z^r (+) Z/d_1 Z (+) ... *)
              val {quot = ab, hom = abHom} = abelianQuotient bdg q
              val freeR = AbelianGroup.freeRank ab
              val invs = AbelianGroup.invariants ab
              val allAbGens = GroupOps.abelianGenerators ab
            in
              if freeR > 0 andalso not (List.null invs) then
                (* Split off characteristic torsion subgroup T of hi/lo -> mid = preimage of T! *)
                let
                  val torAbGens = List.drop (allAbGens, freeR)
                  val torLifts =
                    List.map (fn y =>
                      case MathMap.preimageHom (abHom, y) of
                        SOME qy =>
                          (case MathMap.preimageHom (qHom, qy) of
                             SOME x => x
                           | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "lift failed"))
                      | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "ab lift failed")) torAbGens
                  val mid = subgroup bdg (g, generators lo @ torLifts)
                  val acc1 = splitAbelianFactor (hi, mid, acc)
                in
                  splitAbelianFactor (mid, lo, acc1)
                end
              else if freeR > 0 then
                (* Pure free abelian Z^freeR! Re-basis via abHom so coordinates are canonical Z^freeR! *)
                let
                  val basisVec =
                    Vector.fromList
                      (List.map (fn y =>
                        case MathMap.preimageHom (abHom, y) of
                          SOME qy =>
                            (case MathMap.preimageHom (qHom, qy) of
                               SOME x => x
                             | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "lift failed"))
                        | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "ab lift failed")) allAbGens)
                  fun proj x = AbelianGroup.toCoords (MathMap.applyHom (abHom, MathMap.applyHom (qHom, x)))
                  val layer = {hi = hi, lo = lo, kind = LayerFree freeR, dim = freeR, basis = basisVec, project = proj}
                in
                  layer :: acc
                end
              else
                (* Finite abelian: peel prime layers p | |ab| via p-th powers! *)
                let
                  val ordAb = AbelianGroup.order ab
                  val pInf = hd (List.map #1 (#factors (FactorInt.factorInt ordAb)))
                  val powGens = List.map (fn x => colPow (bdg, col, x, pInf)) (generators hi)
                  val mid = subgroup bdg (g, generators lo @ powGens)
                  val {quot = qp, hom = qpHom} = quotient bdg (hi, mid)
                  val {quot = abp, hom = abpHom} = abelianQuotient bdg qp
                  val d = List.length (AbelianGroup.invariants abp)
                  val abpGens = GroupOps.abelianGenerators abp
                  val basisVec =
                    Vector.fromList
                      (List.map (fn y =>
                        case MathMap.preimageHom (abpHom, y) of
                          SOME qy =>
                            (case MathMap.preimageHom (qpHom, qy) of
                               SOME x => x
                             | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "lift failed"))
                        | NONE => E.raiseError (E.Domain, "GpcGroup.normalSeries", "abp lift failed")) abpGens)
                  fun proj x = AbelianGroup.toCoords (MathMap.applyHom (abpHom, MathMap.applyHom (qpHom, x)))
                  val layer = {hi = hi, lo = mid, kind = LayerMod (d, pInf), dim = d, basis = basisVec, project = proj}
                  val _ = buildLayerFromQuot
                in
                  splitAbelianFactor (mid, lo, layer :: acc)
                end
            end
        end

      fun walk ([], acc) = List.rev acc
        | walk ([_], acc) = List.rev acc
        | walk (a :: (rest as b :: _), acc) = walk (rest, splitAbelianFactor (a, b, acc))
    in
      walk (ds, [])
    end

  (* Action matrix M(x) of x in G on abelian layer V = hi/lo (row i = proj(x^-1 * b_i * x)) *)
  fun layerMat (bdg : budget, g : t, layer : ab_layer, x : elt) : IntMat.t =
    let
      val col = #ambient g
      val d = #dim layer
      val basis = #basis layer
      val proj = #project layer
      val rows =
        Vector.tabulate (d, fn i =>
          proj (colConjugate (bdg, col, Vector.sub (basis, i), x)))
    in
      IntMat.fromRows rows
    end

  fun embedLayerCoords (bdg : budget, g : t, layer : ab_layer, v : elt) : elt =
    let
      val col = #ambient g
      val d = #dim layer
      val basis = #basis layer
      fun go (i, acc) =
        if i >= d then acc
        else
          let val e = Vector.sub (v, i)
          in if e = zeroI then go (i + 1, acc)
             else go (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (basis, i), e))) end
    in
      go (0, identity g)
    end

  (* Check if matrix M has finite order mod pOpt (up to bound maxOrd) *)
  fun finiteMatOrderOpt (m : IntMat.t, pOpt : IntInf.int option, maxOrd : int) : int option =
    let
      val d = IntMat.rows m
      val idM = IntMat.identity d
      fun redMat a =
        case pOpt of
          NONE => a
        | SOME p =>
            IntMat.tabulate (d, d, fn (r, c) => #2 (divModEuc (IntMat.sub (a, r, c), p)))
      val mRed = redMat m
      fun go (cur, k) =
        if k > maxOrd then NONE
        else if cur = idM then SOME k
        else go (redMat (IntMat.mul (cur, mRed)), k + 1)
    in
      if d = 0 then SOME 1 else go (mRed, 1)
    end

  (* ---- Centralizer, Center, Nilpotency ---- *)

  (* Finite-group helper: delegate cleanly to PcGroup when g is finite! *)
  fun delegateToPcSubgroup (bdg : budget, g : t, pcOp : PcGroup.t -> PcGroup.t) : t =
    case toPcGroupOpt g of
      NONE => E.raiseError (E.Domain, "GpcGroup.delegateToPc", "group is not finite")
    | SOME pcg =>
        let
          val subPc = pcOp pcg
          val col = #ambient g
          val cgs = #cgs g
          val k = Vector.length cgs
          fun pcEltToGpc (v : PcGroup.elt) : elt =
            let
              val ev = PcGroup.exponents v
              fun go (i, acc) =
                if i >= k then acc
                else
                  let val e = Vector.sub (ev, i)
                  in if e = 0 then go (i + 1, acc)
                     else go (i + 1, colMul (bdg, col, acc, colPow (bdg, col, #elt (Vector.sub (cgs, i)), IntInf.fromInt e))) end
            in
              go (0, identity g)
            end
        in
          subgroup bdg (g, List.map pcEltToGpc (PcGroup.pcGens subPc))
        end

  fun gpcEltToPc (bdg : budget, g : t, pcg : PcGroup.t, x : elt) : PcGroup.elt =
    case siftWithExps (bdg, #ambient g, #cgs g, x) of
      NONE => E.raiseError (E.Domain, "GpcGroup.gpcEltToPc", "element not in group")
    | SOME exps =>
        PcGroup.fromExponents (pcg, Vector.map IntInf.toInt exps)

  fun centralizerElem (bdg : budget) (g : t, x : elt) : t =
    let
      val () = checkMember (bdg, "GpcGroup.centralizerElem", g, x)
    in
      if isAbelian g then g
      else if isFinite g then
        delegateToPcSubgroup (bdg, g, fn pcg => PcGroup.centralizerElem bdg (pcg, gpcEltToPc (bdg, g, pcg, x)))
      else
        let
          val col = #ambient g
          val series = computeNormalAbelianSeries (bdg, g)

          (* Lift C_k (containing N_k) down to C_{k+1} (containing N_{k+1}) *)
          fun lift ([], curC) = curC
            | lift (layer :: rest, curC) =
                let
                  val hi = #hi layer
                  val lo = #lo layer
                  val d = #dim layer
                  val pOpt = case #kind layer of LayerFree _ => NONE | LayerMod (_, p) => SOME p
                  val idD = IntMat.identity d
                  val mx = layerMat (bdg, g, layer, x)
                  val iMinusMx = IntMat.subMat (idD, mx)

                  (* 1. C_V(x) = { v in V : v * (I - M(x)) = 0 (mod pOpt) } *)
                  val cvMat =
                    case pOpt of
                      NONE => IntMat.kerInt iMinusMx
                    | SOME p =>
                        let
                          val stacked =
                            IntMat.fromRows
                              (Vector.tabulate (2 * d, fn i =>
                                if i < d then Vector.sub (IntMat.toRows iMinusMx, i)
                                else Vector.tabulate (d, fn j => if j = i - d then p else zeroI)))
                          val ker = IntMat.kerInt stacked
                        in
                          IntMat.fromRows
                            (Vector.map (fn row => Vector.tabulate (d, fn j => Vector.sub (row, j))) (IntMat.toRows ker))
                        end
                  val cvElts =
                    List.tabulate (IntMat.rows cvMat, fn r =>
                      embedLayerCoords (bdg, g, layer, Vector.sub (IntMat.toRows cvMat, r)))

                  (* 2. Generators of curC / hi (modulo hi) *)
                  val {quot = qTop, hom = qTopHom} = quotient bdg (curC, hi)
                  val qTopGens = generators qTop
                  val r = List.length qTopGens
                  val qLifts =
                    Vector.fromList
                      (List.map (fn y =>
                        case MathMap.preimageHom (qTopHom, y) of
                          SOME u => u
                        | NONE => E.raiseError (E.Domain, "GpcGroup.centralizerElem", "preimage failed")) qTopGens)
                  val qTopRos = relOrders qTop

                  (* Matrix W = im(I - M(x)) (+ p*I if mod p) in row HNF *)
                  val wRawRows =
                    case pOpt of
                      NONE => IntMat.toRows iMinusMx
                    | SOME p =>
                        Vector.tabulate (2 * d, fn i =>
                          if i < d then Vector.sub (IntMat.toRows iMinusMx, i)
                          else Vector.tabulate (d, fn j => if j = i - d then p else zeroI))
                  val wMat = IntMat.fromRows wRawRows
                  val {h = wHnf, t = wTrans} = IntMat.hnfWithTransform wMat

                  fun redModW (v : elt) : elt = #1 (reduceModHnf (v, wHnf))
                  fun solveInW (target : elt) : elt option =
                    let
                      val (rem, hCoords) = reduceModHnf (target, wHnf)
                    in
                      if not (isIdVec rem) then NONE
                      else
                        let
                          val fullSol = intVecMulMat (hCoords, wTrans)
                        in
                          SOME (Vector.tabulate (d, fn j => Vector.sub (fullSol, j)))
                        end
                    end

                  fun liftStabElt (s : elt) : elt =
                    let
                      val comm = #project layer (colCommutator (bdg, col, x, s))
                      val negComm = intVecNeg comm
                    in
                      case solveInW negComm of
                        SOME v => colMul (bdg, col, s, embedLayerCoords (bdg, g, layer, v))
                      | NONE => E.raiseError (E.Domain, "GpcGroup.centralizerElem", "internal affine lift failed")
                    end

                  (* Check if qLifts act trivially on V / W *)
                  fun actsTrivModW (u : elt) : bool =
                    let
                      val mu = layerMat (bdg, g, layer, u)
                      val diff = IntMat.subMat (mu, idD)
                    in
                      Vector.all (fn row => isIdVec (redModW row)) (IntMat.toRows diff)
                    end

                  val allTrivOnVW =
                    Vector.all actsTrivModW qLifts

                  val liftedTopElts : elt list =
                    if r = 0 then []
                    else if allTrivOnVW then
                      (* Linear homomorphism phi : curC / hi -> V / W! Solve via ONE IntMat.kerInt call! *)
                      let
                        val phiRows =
                          Vector.tabulate (r, fn i =>
                            #project layer (colCommutator (bdg, col, x, Vector.sub (qLifts, i))))
                        val numWRows = Vector.length wRawRows
                        val bigMat =
                          IntMat.fromRows
                            (Vector.tabulate (r + numWRows, fn i =>
                              if i < r then Vector.sub (phiRows, i)
                              else Vector.sub (wRawRows, i - r)))
                        val ker = IntMat.kerInt bigMat
                        val kerElts =
                          List.tabulate (IntMat.rows ker, fn rowIdx =>
                            let
                              val row = Vector.sub (IntMat.toRows ker, rowIdx)
                              fun mulQ (i, acc) =
                                if i >= r then acc
                                else
                                  let val e = Vector.sub (row, i)
                                  in if e = zeroI then mulQ (i + 1, acc)
                                     else mulQ (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (qLifts, i), e))) end
                              val qPart = mulQ (0, identity g)
                            in
                              if isIdVec qPart then identity g
                              else liftStabElt qPart
                            end)
                        (* Include lifted generators of [curC/hi, curC/hi] since phi factors through abelianization.
                           Finite-relative-order powers q_i^{m_i} need not lie in ker(phi) when they have a
                           nontrivial tail in curC/hi; every element of ker(phi) is already generated by
                           kerElts together with [curC/hi, curC/hi]. *)
                        val qTopDer = derivedSubgroup bdg qTop
                        val commLifts =
                          List.map (fn y =>
                            case MathMap.preimageHom (qTopHom, y) of
                              SOME u => liftStabElt u
                            | NONE => E.raiseError (E.Domain, "GpcGroup.centralizerElem", "derived preimage failed"))
                            (generators qTopDer)
                      in
                        kerElts @ commLifts
                      end
                    else
                      (* Non-trivial action of curC / hi on V / W:
                         1. Precompute (gen, M(gen), [x, gen]) for each generator & inverse.
                         2. If r = 1 and generator is infinite: exact Minkowski torsion cycle test!
                         3. Otherwise: O(1)-queue Schreier BFS (exact for finite curC/hi, bit-capped for infinite)! *)
                      let
                        val zeroD = Vector.tabulate (d, fn _ => zeroI)
                        val maxPts =
                          if isFinite qTop then #maxCosets bdg
                          else Int.min (#maxCosets bdg, 256)

                        fun minkBound (dimPlus1 : int) : int =
                          if dimPlus1 <= 2 then 6
                          else if dimPlus1 <= 4 then 12
                          else if dimPlus1 <= 6 then 30
                          else if dimPlus1 <= 8 then 60
                          else 120

                        fun hnfIsTorsionFree (hM : IntMat.t) : bool =
                          let
                            val rH = IntMat.rows hM
                            val cH = IntMat.cols hM
                            fun checkRow rowIdx =
                              if rowIdx >= rH then true
                              else
                                let
                                  fun firstNZ j =
                                    if j >= cH then NONE
                                    else
                                      let val v = IntMat.sub (hM, rowIdx, j)
                                      in if v <> zeroI then SOME v else firstNZ (j + 1) end
                                in
                                  case firstNZ 0 of
                                    NONE => checkRow (rowIdx + 1)
                                  | SOME pv => pv = oneI andalso checkRow (rowIdx + 1)
                                end
                          in
                            checkRow 0
                          end

                        fun withinBits (v : elt, limBits : int) : bool =
                          Vector.all (fn e => e = zeroI orelse IntInf.log2 (IntInf.abs e) + 1 <= limBits) v

                        fun prepStep (c : elt) =
                          (c, layerMat (bdg, g, layer, c), #project layer (colCommutator (bdg, col, x, c)))

                        fun applyStep (u : elt, (_, mc, comm)) : elt =
                          redModW (intVecAdd (intVecMulMat (u, mc), comm))

                        fun orbitStab () : elt list =
                          if r = 1 andalso not (Option.isSome (Vector.sub (qTopRos, 0)))
                             andalso not (Option.isSome pOpt) andalso hnfIsTorsionFree wHnf
                          then
                            (* Exact Minkowski cycle test for single infinite generator on torsion-free V/W! *)
                            let
                              val u0 = Vector.sub (qLifts, 0)
                              val st0 = prepStep u0
                              val bound = minkBound (d + 1)
                              fun walk (k, pt) =
                                if k > bound then []
                                else
                                  let
                                    val pt' = applyStep (pt, st0)
                                  in
                                    if pt' = zeroD then
                                      [liftStabElt (colPow (bdg, col, u0, IntInf.fromInt k))]
                                    else walk (k + 1, pt')
                                  end
                            in
                              walk (1, zeroD)
                            end
                          else
                            let
                              (* Check each generator: if infinite order and finite matrix order t on V/W, include q^t! *)
                              val extraPows =
                                let
                                  fun go (i, acc) =
                                    if i >= r then acc
                                    else
                                      let
                                        val ui = Vector.sub (qLifts, i)
                                      in
                                        case Vector.sub (qTopRos, i) of
                                          SOME _ => go (i + 1, acc)
                                        | NONE =>
                                            let
                                              val mi = layerMat (bdg, g, layer, ui)
                                            in
                                              case finiteMatOrderOpt (mi, pOpt, 24) of
                                                SOME t =>
                                                  let
                                                    val ut = colPow (bdg, col, ui, IntInf.fromInt t)
                                                    val commT = redModW (#project layer (colCommutator (bdg, col, x, ut)))
                                                  in
                                                    if isIdVec commT then go (i + 1, liftStabElt ut :: acc)
                                                    else go (i + 1, acc)
                                                  end
                                              | NONE => go (i + 1, acc)
                                            end
                                      end
                                in
                                  go (0, [])
                                end
                              val qInvLifts = Vector.map (fn u => colInv (bdg, col, u)) qLifts
                              val rawGens = Vector.foldr op:: (Vector.foldr op:: [] qInvLifts) qLifts
                              val steps = List.map prepStep rawGens
                              val isFinTop = isFinite qTop

                              fun bfs ([], [], _, stabAcc, _) = stabAcc
                                | bfs ([], back, vis, stabAcc, cnt) = bfs (List.rev back, [], vis, stabAcc, cnt)
                                | bfs ((pt, rep) :: front, back, vis, stabAcc, cnt) =
                                    if cnt > maxPts then stabAcc
                                    else
                                      let
                                        val (back', vis', stab', cnt') =
                                          List.foldl (fn (st as (gen, _, _), (bk, vv, ss, cc)) =>
                                            let
                                              val nxtPt = applyStep (pt, st)
                                            in
                                              if (not isFinTop) andalso not (withinBits (nxtPt, 64)) then
                                                (bk, vv, ss, cc)
                                              else
                                                let
                                                  val nxtRep = colMul (bdg, col, rep, gen)
                                                in
                                                  case OrdMap.find compareElt (vv, nxtPt) of
                                                    SOME oldRep =>
                                                      let
                                                        val sch = colMul (bdg, col, nxtRep, colInv (bdg, col, oldRep))
                                                      in
                                                        if isIdVec sch then (bk, vv, ss, cc)
                                                        else (bk, vv, liftStabElt sch :: ss, cc)
                                                      end
                                                  | NONE =>
                                                      if cc >= maxPts then (bk, vv, ss, cc + 1)
                                                      else
                                                        ((nxtPt, nxtRep) :: bk,
                                                         OrdMap.insert compareElt (vv, nxtPt, nxtRep),
                                                         ss, cc + 1)
                                                end
                                            end) (back, vis, stabAcc, cnt) steps
                                      in
                                        bfs (front, back', vis', stab', cnt')
                                      end
                              val initMap = OrdMap.insert compareElt (OrdMap.Empty, zeroD, identity g)
                            in
                              bfs ([(zeroD, identity g)], [], initMap, extraPows, 1)
                            end
                      in
                        orbitStab ()
                      end

                  val nextC = subgroup bdg (g, generators lo @ cvElts @ liftedTopElts)
                in
                  lift (rest, nextC)
                end
        in
          lift (series, g)
        end
    end

  fun center (bdg : budget) (g : t) : t =
    if isAbelian g then g
    else if isFinite g then
      delegateToPcSubgroup (bdg, g, fn pcg => PcGroup.center bdg pcg)
    else
      let
        (* Z(G) = intersection of C_G(g_i) over all generators g_i of G! *)
        val gens = generators g
        (* Intersect iteratively via centralizer inside curZ (using centralizerElem on subgroup?
           Note: g_i may not lie in curZ, so we compute C_g(g_i) and intersect, OR restrict curZ!) *)
        fun centralizeCur (curZ : t, x : elt) : t =
          let
            val cX = centralizerElem bdg (g, x)
          in
            intersection bdg (curZ, cX)
          end
      in
        List.foldl (fn (x, cur) => if numGenerators cur = 0 then cur else centralizeCur (cur, x)) g gens
      end

  and intersection (bdg : budget) (g : t, h : t) : t =
    if not (sameAmbient (g, h)) then
      E.raiseError (E.Domain, "GpcGroup.intersection", "subgroups have incompatible ambients")
    else if isSubgroup (bdg, g, h) then g
    else if isSubgroup (bdg, h, g) then h
    else if isFinite g andalso isFinite h then
      let
        val ambientFull = makeFull (#ambient g)
        val join = subgroup bdg (ambientFull, generators g @ generators h)
      in
        if isFinite join then
          delegateToPcSubgroup (bdg, join, fn pcJoin =>
            let
              val pcG = PcGroup.subgroup (pcJoin, List.map (fn u => gpcEltToPc (bdg, join, pcJoin, u)) (generators g))
              val pcH = PcGroup.subgroup (pcJoin, List.map (fn u => gpcEltToPc (bdg, join, pcJoin, u)) (generators h))
            in
              PcGroup.intersection bdg (pcG, pcH)
            end)
        else
          intersectionInfinite (bdg, join, g, h)
      end
    else
      let
        val ambientFull = makeFull (#ambient g)
        val join = subgroup bdg (ambientFull, generators g @ generators h)
      in
        intersectionInfinite (bdg, join, g, h)
      end

  and intersectionInfinite (bdg : budget, join : t, g : t, h : t) : t =
    let
      val col = #ambient join
      val series = computeNormalAbelianSeries (bdg, join)

      (* Glasby lifting down normal abelian series of <g, h>:
         invariant: gK <= g, hK <= h, gK*N_k = hK*N_k = (g*N_k) cap (h*N_k). *)
      fun lift ([], gK, _) = gK
        | lift (layer :: rest, gK, hK) =
            let
              val hi = #hi layer
              val lo = #lo layer
              val d = #dim layer
              val pOpt = case #kind layer of LayerFree _ => NONE | LayerMod (_, p) => SOME p
              val idD = IntMat.identity d

              (* G_k cap hi / lo and H_k cap hi / lo as sublattices of V *)
              (* Compute sublattice basis in V by checking generators of gK/hK in hi via quotient (gK, lo) *)
              fun subInLayer (sub : t) : elt list * elt list =
                (* Returns (elements of sub in lo, basis coords of (sub cap hi)/lo in V) *)
                let
                  val inLo = List.filter (fn u => member bdg (lo, u)) (generators sub)
                  val inHi = List.filter (fn u => member bdg (hi, u)) (generators sub)
                  (* Wait: sub cap hi might not be generated just by generators of sub lying in hi if hi is not aligned to ambient CGS!
                     Use quotient (join, hi): ker(sub -> join/hi) = sub cap hi! *)
                  val {quot = qJ, hom = qJHom} = quotient bdg (join, hi)
                  val _ = (inLo, inHi)
                  val subGens = generators sub
                  (* Collect elements of sub in hi using CGS of image in qJ (exact!) *)
                  val qJCol = #ambient qJ
                  val qJCgs = computeCgs (bdg, qJCol, List.map (fn u => MathMap.applyHom (qJHom, u)) subGens)
                  (* Compute sub cap hi directly when sub is finite-index or via Schreier / exact sifting!
                     Actually: compute exact kernel of qJHom restricted to sub by tracking lifts in CGS! *)
                  val kerHiGens =
                    let
                      val nQ = #n qJCol
                      val roQ = #relOrders qJCol
                      val tbl : (IntInf.int * elt * elt) option array = Array.array (nQ, NONE)
                      fun loop ([], kerAcc) = kerAcc
                        | loop ((x, qx) :: queue, kerAcc) =
                            if isIdVec qx then loop (queue, x :: kerAcc)
                            else
                              let
                                val i = vecDepth qx
                                val e0 = Vector.sub (qx, i)
                                val (xP, qxP, e) =
                                  if IntInf.< (e0, zeroI) then (colInv (bdg, col, x), colInv (bdg, qJCol, qx), IntInf.~ e0)
                                  else (x, qx, e0)
                                fun pushC (idx, hx, hqx, qq) =
                                  let
                                    val hxInv = colInv (bdg, col, hx)
                                    val hqxInv = colInv (bdg, qJCol, hqx)
                                    fun go (j, a) =
                                      if j >= nQ then a
                                      else if j = idx then go (j + 1, a)
                                      else
                                        case Array.sub (tbl, j) of
                                          NONE => go (j + 1, a)
                                        | SOME (_, hj, hqj) =>
                                            let
                                              val hjInv = colInv (bdg, col, hj)
                                              val hqjInv = colInv (bdg, qJCol, hqj)
                                              val (hiX, hiXI, loX, hiQ, hiQI, loQ) =
                                                if idx < j then (hx, hxInv, hj, hqx, hqxInv, hqj)
                                                else (hj, hjInv, hx, hqj, hqjInv, hqx)
                                              val c1x = colConjugate (bdg, col, loX, hiX)
                                              val c1q = colConjugate (bdg, qJCol, loQ, hiQ)
                                              val c2x = colConjugate (bdg, col, loX, hiXI)
                                              val c2q = colConjugate (bdg, qJCol, loQ, hiQI)
                                            in
                                              go (j + 1, (c1x, c1q) :: (c2x, c2q) :: a)
                                            end
                                  in
                                    go (0, qq)
                                  end
                              in
                                case (Vector.sub (roQ, i), Array.sub (tbl, i)) of
                                  (NONE, NONE) =>
                                    (Array.update (tbl, i, SOME (e, xP, qxP));
                                     loop (pushC (i, xP, qxP, queue), kerAcc))
                                | (NONE, SOME (di, hiX, hiQ)) =>
                                    if IntInf.rem (e, di) = zeroI then
                                      let
                                        val q0 = IntInf.quot (e, di)
                                        val x' = colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP)
                                        val qx' = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, IntInf.~ q0), qxP)
                                      in
                                        loop ((x', qx') :: queue, kerAcc)
                                      end
                                    else
                                      let
                                        val {g = g0, u, v} = FactorInt.gcdExt (di, e)
                                        val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                        val hNQ = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, u), colPow (bdg, qJCol, qxP, v))
                                        val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                        val r1x = colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX)
                                        val r1q = colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ)
                                        val r2x = colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP)
                                        val r2q = colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP)
                                      in
                                        loop (pushC (i, hNX, hNQ, (r1x, r1q) :: (r2x, r2q) :: queue), kerAcc)
                                      end
                                | (SOME mi, NONE) =>
                                    let
                                      val {g = g0, u = u0, ...} = FactorInt.gcdExt (e, mi)
                                      val (_, u) = divModEuc (u0, mi)
                                      val hX = colPow (bdg, col, xP, u)
                                      val hQ = colPow (bdg, qJCol, qxP, u)
                                      val () = Array.update (tbl, i, SOME (g0, hX, hQ))
                                      val pwX = colPow (bdg, col, hX, IntInf.quot (mi, g0))
                                      val pwQ = colPow (bdg, qJCol, hQ, IntInf.quot (mi, g0))
                                      val rX = colMul (bdg, col, colPow (bdg, col, hX, IntInf.~ (IntInf.quot (e, g0))), xP)
                                      val rQ = colMul (bdg, qJCol, colPow (bdg, qJCol, hQ, IntInf.~ (IntInf.quot (e, g0))), qxP)
                                    in
                                      loop (pushC (i, hX, hQ, (pwX, pwQ) :: (rX, rQ) :: queue), kerAcc)
                                    end
                                | (SOME mi, SOME (di, hiX, hiQ)) =>
                                    if IntInf.rem (e, di) = zeroI then
                                      let
                                        val q0 = IntInf.quot (e, di)
                                        val x' = colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP)
                                        val qx' = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, IntInf.~ q0), qxP)
                                      in
                                        loop ((x', qx') :: queue, kerAcc)
                                      end
                                    else
                                      let
                                        val {g = g0, u = u0, v = v0} = FactorInt.gcdExt (di, e)
                                        val (_, u) = divModEuc (u0, mi)
                                        val (_, v) = divModEuc (v0, mi)
                                        val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                        val hNQ = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, u), colPow (bdg, qJCol, qxP, v))
                                        val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                        val pwX = colPow (bdg, col, hNX, IntInf.quot (mi, g0))
                                        val pwQ = colPow (bdg, qJCol, hNQ, IntInf.quot (mi, g0))
                                        val r1x = colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX)
                                        val r1q = colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ)
                                        val r2x = colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP)
                                        val r2q = colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP)
                                      in
                                        loop (pushC (i, hNX, hNQ, (pwX, pwQ) :: (r1x, r1q) :: (r2x, r2q) :: queue), kerAcc)
                                      end
                              end
                      val initQ = List.map (fn x => (x, MathMap.applyHom (qJHom, x))) subGens
                      val rawKer = loop (initQ, [])
                      val _ = qJCgs
                    in
                      rawKer
                    end
                  val kerSub = subgroup bdg (sub, kerHiGens)
                  val kerGens = generators kerSub
                  val coords = List.map (#project layer) kerGens
                in
                  (kerGens, coords)
                end

              val (gInHi, wgRaw) = subInLayer gK
              val (hInHi, whRaw) = subInLayer hK

              (* Lattice intersection W_G cap W_H in V *)
              val wgMat = if List.null wgRaw then IntMat.zero (0, d) else IntMat.fromRows (Vector.fromList wgRaw)
              val whMat = if List.null whRaw then IntMat.zero (0, d) else IntMat.fromRows (Vector.fromList whRaw)
              val kg = List.length wgRaw
              val kh = List.length whRaw
              val gInHiVec = Vector.fromList gInHi
              val hInHiVec = Vector.fromList hInHi

              val (interGElts, interHElts) =
                if kg = 0 orelse kh = 0 then ([], [])
                else
                  let
                    val pRows =
                      case pOpt of
                        NONE => []
                      | SOME p => List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then p else zeroI))
                    val stackRows =
                      wgRaw @ List.map intVecNeg whRaw @ pRows
                    val ker = IntMat.kerInt (IntMat.fromRows (Vector.fromList stackRows))
                    fun buildPair rIdx =
                      let
                        val row = Vector.sub (IntMat.toRows ker, rIdx)
                        fun mulList (vec, off, len) =
                          let
                            fun go (i, acc) =
                              if i >= len then acc
                              else
                                let val e = Vector.sub (row, off + i)
                                in if e = zeroI then go (i + 1, acc)
                                   else go (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (vec, i), e))) end
                          in
                            go (0, identity join)
                          end
                      in
                        (mulList (gInHiVec, 0, kg), mulList (hInHiVec, kg, kh))
                      end
                    val pairs = List.tabulate (IntMat.rows ker, buildPair)
                  in
                    (List.map #1 pairs, List.map #2 pairs)
                  end

              (* Also track elements of gK cap lo and hK cap lo! *)
              fun kerOfLo (sub : t) : elt list =
                let
                  val {quot = qL, hom = qLHom} = quotient bdg (join, lo)
                  val qLCol = #ambient qL
                  val nQ = #n qLCol
                  val roQ = #relOrders qLCol
                  val tbl : (IntInf.int * elt * elt) option array = Array.array (nQ, NONE)
                  fun loop ([], kA) = kA
                    | loop ((x, qx) :: qq, kA) =
                        if isIdVec qx then loop (qq, x :: kA)
                        else
                          let
                            val i = vecDepth qx
                            val e0 = Vector.sub (qx, i)
                            val (xP, qxP, e) =
                              if IntInf.< (e0, zeroI) then (colInv (bdg, col, x), colInv (bdg, qLCol, qx), IntInf.~ e0)
                              else (x, qx, e0)
                            fun pushC (idx, hx, hqx, q0) =
                              let
                                val hxI = colInv (bdg, col, hx)
                                val hqxI = colInv (bdg, qLCol, hqx)
                                fun go (j, a) =
                                  if j >= nQ then a
                                  else if j = idx then go (j + 1, a)
                                  else
                                    case Array.sub (tbl, j) of
                                      NONE => go (j + 1, a)
                                    | SOME (_, hj, hqj) =>
                                        let
                                          val hjI = colInv (bdg, col, hj)
                                          val hqjI = colInv (bdg, qLCol, hqj)
                                          val (hiX, hiXI, loX, hiQ, hiQI, loQ) =
                                            if idx < j then (hx, hxI, hj, hqx, hqxI, hqj)
                                            else (hj, hjI, hx, hqj, hqjI, hqx)
                                        in
                                          go (j + 1,
                                              (colConjugate (bdg, col, loX, hiX), colConjugate (bdg, qLCol, loQ, hiQ))
                                              :: (colConjugate (bdg, col, loX, hiXI), colConjugate (bdg, qLCol, loQ, hiQI))
                                              :: a)
                                        end
                              in
                                go (0, q0)
                              end
                          in
                            case (Vector.sub (roQ, i), Array.sub (tbl, i)) of
                              (NONE, NONE) => (Array.update (tbl, i, SOME (e, xP, qxP)); loop (pushC (i, xP, qxP, qq), kA))
                            | (NONE, SOME (di, hiX, hiQ)) =>
                                if IntInf.rem (e, di) = zeroI then
                                  let val q0 = IntInf.quot (e, di)
                                  in loop ((colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP),
                                            colMul (bdg, qLCol, colPow (bdg, qLCol, hiQ, IntInf.~ q0), qxP)) :: qq, kA) end
                                else
                                  let
                                    val {g = g0, u, v} = FactorInt.gcdExt (di, e)
                                    val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                    val hNQ = colMul (bdg, qLCol, colPow (bdg, qLCol, hiQ, u), colPow (bdg, qLCol, qxP, v))
                                    val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                    val r1 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX),
                                              colMul (bdg, qLCol, colPow (bdg, qLCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ))
                                    val r2 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                              colMul (bdg, qLCol, colPow (bdg, qLCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                  in
                                    loop (pushC (i, hNX, hNQ, r1 :: r2 :: qq), kA)
                                  end
                            | (SOME mi, NONE) =>
                                let
                                  val {g = g0, u = u0, ...} = FactorInt.gcdExt (e, mi)
                                  val (_, u) = divModEuc (u0, mi)
                                  val hX = colPow (bdg, col, xP, u)
                                  val hQ = colPow (bdg, qLCol, qxP, u)
                                  val () = Array.update (tbl, i, SOME (g0, hX, hQ))
                                  val pw = (colPow (bdg, col, hX, IntInf.quot (mi, g0)), colPow (bdg, qLCol, hQ, IntInf.quot (mi, g0)))
                                  val r2 = (colMul (bdg, col, colPow (bdg, col, hX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                            colMul (bdg, qLCol, colPow (bdg, qLCol, hQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                in
                                  loop (pushC (i, hX, hQ, pw :: r2 :: qq), kA)
                                end
                            | (SOME mi, SOME (di, hiX, hiQ)) =>
                                if IntInf.rem (e, di) = zeroI then
                                  let val q0 = IntInf.quot (e, di)
                                  in loop ((colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP),
                                            colMul (bdg, qLCol, colPow (bdg, qLCol, hiQ, IntInf.~ q0), qxP)) :: qq, kA) end
                                else
                                  let
                                    val {g = g0, u = u0, v = v0} = FactorInt.gcdExt (di, e)
                                    val (_, u) = divModEuc (u0, mi)
                                    val (_, v) = divModEuc (v0, mi)
                                    val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                    val hNQ = colMul (bdg, qLCol, colPow (bdg, qLCol, hiQ, u), colPow (bdg, qLCol, qxP, v))
                                    val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                    val pw = (colPow (bdg, col, hNX, IntInf.quot (mi, g0)), colPow (bdg, qLCol, hNQ, IntInf.quot (mi, g0)))
                                    val r1 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX),
                                              colMul (bdg, qLCol, colPow (bdg, qLCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ))
                                    val r2 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                              colMul (bdg, qLCol, colPow (bdg, qLCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                  in
                                    loop (pushC (i, hNX, hNQ, pw :: r1 :: r2 :: qq), kA)
                                  end
                          end
                in
                  loop (List.map (fn x => (x, MathMap.applyHom (qLHom, x))) (generators sub), [])
                end

              val gLoElts = kerOfLo gK
              val hLoElts = kerOfLo hK

              (* Now match top quotient Q = (gK * hi) / hi = (hK * hi) / hi! *)
              val {quot = qJ, hom = qJHom} = quotient bdg (join, hi)
              val qSubG = subgroup bdg (qJ, List.map (fn x => MathMap.applyHom (qJHom, x)) (generators gK))
              val qGens = generators qSubG
              val r = List.length qGens
              val qRos = relOrders qSubG

              (* Lift each generator of qSubG into BOTH gK and hK! *)
              fun buildLifter (sub : t) : elt -> elt =
                let
                  val qJCol = #ambient qJ
                  val nQ = #n qJCol
                  val roQ = #relOrders qJCol
                  val tbl : (IntInf.int * elt * elt) option array = Array.array (nQ, NONE)
                  fun close [] = ()
                    | close ((x, qx) :: qq) =
                        if isIdVec qx then close qq
                        else
                          let
                            val i = vecDepth qx
                            val e0 = Vector.sub (qx, i)
                            val (xP, qxP, e) =
                              if IntInf.< (e0, zeroI) then (colInv (bdg, col, x), colInv (bdg, qJCol, qx), IntInf.~ e0)
                              else (x, qx, e0)
                            fun pushC (idx, hx, hqx, q0) =
                              let
                                val hxI = colInv (bdg, col, hx)
                                val hqxI = colInv (bdg, qJCol, hqx)
                                fun go (j, a) =
                                  if j >= nQ then a
                                  else if j = idx then go (j + 1, a)
                                  else
                                    case Array.sub (tbl, j) of
                                      NONE => go (j + 1, a)
                                    | SOME (_, hj, hqj) =>
                                        let
                                          val hjI = colInv (bdg, col, hj)
                                          val hqjI = colInv (bdg, qJCol, hqj)
                                          val (hiX, hiXI, loX, hiQ, hiQI, loQ) =
                                            if idx < j then (hx, hxI, hj, hqx, hqxI, hqj)
                                            else (hj, hjI, hx, hqj, hqjI, hqx)
                                        in
                                          go (j + 1,
                                              (colConjugate (bdg, col, loX, hiX), colConjugate (bdg, qJCol, loQ, hiQ))
                                              :: (colConjugate (bdg, col, loX, hiXI), colConjugate (bdg, qJCol, loQ, hiQI))
                                              :: a)
                                        end
                              in
                                go (0, q0)
                              end
                          in
                            case (Vector.sub (roQ, i), Array.sub (tbl, i)) of
                              (NONE, NONE) => (Array.update (tbl, i, SOME (e, xP, qxP)); close (pushC (i, xP, qxP, qq)))
                            | (NONE, SOME (di, hiX, hiQ)) =>
                                if IntInf.rem (e, di) = zeroI then
                                  let val q0 = IntInf.quot (e, di)
                                  in close ((colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP),
                                             colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, IntInf.~ q0), qxP)) :: qq) end
                                else
                                  let
                                    val {g = g0, u, v} = FactorInt.gcdExt (di, e)
                                    val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                    val hNQ = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, u), colPow (bdg, qJCol, qxP, v))
                                    val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                    val r1 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX),
                                              colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ))
                                    val r2 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                              colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                  in
                                    close (pushC (i, hNX, hNQ, r1 :: r2 :: qq))
                                  end
                            | (SOME mi, NONE) =>
                                let
                                  val {g = g0, u = u0, ...} = FactorInt.gcdExt (e, mi)
                                  val (_, u) = divModEuc (u0, mi)
                                  val hX = colPow (bdg, col, xP, u)
                                  val hQ = colPow (bdg, qJCol, qxP, u)
                                  val () = Array.update (tbl, i, SOME (g0, hX, hQ))
                                  val pw = (colPow (bdg, col, hX, IntInf.quot (mi, g0)), colPow (bdg, qJCol, hQ, IntInf.quot (mi, g0)))
                                  val r2 = (colMul (bdg, col, colPow (bdg, col, hX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                            colMul (bdg, qJCol, colPow (bdg, qJCol, hQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                in
                                  close (pushC (i, hX, hQ, pw :: r2 :: qq))
                                end
                            | (SOME mi, SOME (di, hiX, hiQ)) =>
                                if IntInf.rem (e, di) = zeroI then
                                  let val q0 = IntInf.quot (e, di)
                                  in close ((colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP),
                                             colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, IntInf.~ q0), qxP)) :: qq) end
                                else
                                  let
                                    val {g = g0, u = u0, v = v0} = FactorInt.gcdExt (di, e)
                                    val (_, u) = divModEuc (u0, mi)
                                    val (_, v) = divModEuc (v0, mi)
                                    val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                    val hNQ = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, u), colPow (bdg, qJCol, qxP, v))
                                    val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                    val pw = (colPow (bdg, col, hNX, IntInf.quot (mi, g0)), colPow (bdg, qJCol, hNQ, IntInf.quot (mi, g0)))
                                    val r1 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX),
                                              colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ))
                                    val r2 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                              colMul (bdg, qJCol, colPow (bdg, qJCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                  in
                                    close (pushC (i, hNX, hNQ, pw :: r1 :: r2 :: qq))
                                  end
                          end
                  val () = close (List.map (fn x => (x, MathMap.applyHom (qJHom, x))) (generators sub))
                in
                  fn yQ =>
                    let
                      fun siftQ (i, curQ, accX) =
                        if i >= nQ then accX
                        else
                          let val e = Vector.sub (curQ, i)
                          in if e = zeroI then siftQ (i + 1, curQ, accX)
                             else
                               case Array.sub (tbl, i) of
                                 NONE => E.raiseError (E.Domain, "GpcGroup.intersection", "internal lift failed")
                               | SOME (di, hiX, hiQ) =>
                                   let
                                     val q0 = IntInf.quot (e, di)
                                     val curQ' = colMul (bdg, qJCol, colPow (bdg, qJCol, hiQ, IntInf.~ q0), curQ)
                                     val accX' = colMul (bdg, col, accX, colPow (bdg, col, hiX, q0))
                                   in
                                     siftQ (i + 1, curQ', accX')
                                   end
                          end
                    in
                      siftQ (0, yQ, identity join)
                    end
                end

              val liftG = buildLifter gK
              val liftH = buildLifter hK
              val gTopVec = Vector.fromList (List.map liftG qGens)
              val hTopVec = Vector.fromList (List.map liftH qGens)

              val wSumRows =
                wgRaw @ whRaw @
                (case pOpt of
                   NONE => []
                 | SOME p => List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then p else zeroI)))
              val wSumMat = if List.null wSumRows then IntMat.zero (0, d) else IntMat.fromRows (Vector.fromList wSumRows)
              val {h = wSumHnf, t = wSumTrans} =
                if List.null wSumRows then {h = IntMat.zero (0, d), t = IntMat.zero (0, 0)}
                else IntMat.hnfWithTransform wSumMat

              fun redModSum (v : elt) : elt =
                if List.null wSumRows then v else #1 (reduceModHnf (v, wSumHnf))

              fun adjustPair (gx : elt, hx : elt) : elt * elt =
                let
                  val diff = #project layer (colMul (bdg, col, colInv (bdg, col, gx), hx))
                in
                  if List.null wSumRows then (gx, hx)
                  else
                    let
                      val (_, hCoords) = reduceModHnf (diff, wSumHnf)
                      val sol = intVecMulMat (hCoords, wSumTrans)
                      fun mulPart (vec, off, len, negate) =
                        let
                          fun go (i, acc) =
                            if i >= len then acc
                            else
                              let
                                val e0 = Vector.sub (sol, off + i)
                                val e = if negate then IntInf.~ e0 else e0
                              in
                                if e = zeroI then go (i + 1, acc)
                                else go (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (vec, i), e)))
                              end
                        in
                          go (0, identity join)
                        end
                      val gAdj = colMul (bdg, col, gx, mulPart (gInHiVec, 0, kg, false))
                      val hAdj = colMul (bdg, col, hx, mulPart (hInHiVec, kg, kh, true))
                    in
                      (gAdj, hAdj)
                    end
                end

              val allTrivOnVW =
                Vector.all (fn gx =>
                  let
                    val m = layerMat (bdg, join, layer, gx)
                    val diff = IntMat.subMat (m, idD)
                  in
                    Vector.all (fn row => isIdVec (redModSum row)) (IntMat.toRows diff)
                  end) gTopVec

              val (newGTop, newHTop) =
                if r = 0 then ([], [])
                else if allTrivOnVW then
                  let
                    val deltaRows =
                      List.tabulate (r, fn i =>
                        #project layer (colMul (bdg, col, colInv (bdg, col, Vector.sub (gTopVec, i)), Vector.sub (hTopVec, i))))
                    val bigMat = IntMat.fromRows (Vector.fromList (deltaRows @ wSumRows))
                    val ker = IntMat.kerInt bigMat
                    val pairs =
                      List.tabulate (IntMat.rows ker, fn rIdx =>
                        let
                          val row = Vector.sub (IntMat.toRows ker, rIdx)
                          fun mulTop (vec) =
                            let
                              fun go (i, acc) =
                                if i >= r then acc
                                else
                                  let val e = Vector.sub (row, i)
                                  in if e = zeroI then go (i + 1, acc)
                                     else go (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (vec, i), e))) end
                            in
                              go (0, identity join)
                            end
                        in
                          adjustPair (mulTop gTopVec, mulTop hTopVec)
                        end)
                    val qSubDer = derivedSubgroup bdg qSubG
                    val commPairs =
                      List.map (fn y => adjustPair (liftG y, liftH y)) (generators qSubDer)
                    val _ = qRos
                    val allP = pairs @ commPairs
                  in
                    (List.map #1 allP, List.map #2 allP)
                  end
                else
                  (* Non-trivial action: affine cocycle orbit-stabilizer on V / (W_G + W_H)! *)
                  let
                    val zeroD = Vector.tabulate (d, fn _ => zeroI)
                    val maxPts = #maxCosets bdg
                    val qGensVec = Vector.fromList qGens
                    val qJCol = #ambient qJ
                    val qStepGens =
                      qGens @ List.map (fn y => colInv (bdg, qJCol, y)) qGens
                    fun actCocycle (u : elt, yQ : elt) : elt =
                      let
                        val gy = liftG yQ
                        val hy = liftH yQ
                        val mgy = layerMat (bdg, join, layer, gy)
                        val delta = #project layer (colMul (bdg, col, colInv (bdg, col, gy), hy))
                      in
                        redModSum (intVecAdd (intVecMulMat (u, mgy), delta))
                      end
                    fun bfs ([], _, stabAcc, _) = stabAcc
                      | bfs ((pt, repQ) :: queue, vis, stabAcc, cnt) =
                          if cnt > maxPts then stabAcc
                          else
                            let
                              val (q', vis', s', c') =
                                List.foldl (fn (genQ, (qq, vv, ss, cc)) =>
                                  let
                                    val nxtPt = actCocycle (pt, genQ)
                                    val nxtRep = colMul (bdg, qJCol, repQ, genQ)
                                  in
                                    case OrdMap.find compareElt (vv, nxtPt) of
                                      SOME oldRep =>
                                        let
                                          val schQ = colMul (bdg, qJCol, nxtRep, colInv (bdg, qJCol, oldRep))
                                        in
                                          if isIdVec schQ then (qq, vv, ss, cc)
                                          else (qq, vv, adjustPair (liftG schQ, liftH schQ) :: ss, cc)
                                        end
                                    | NONE =>
                                        if cc >= maxPts then (qq, vv, ss, cc + 1)
                                        else
                                          (qq @ [(nxtPt, nxtRep)],
                                           OrdMap.insert compareElt (vv, nxtPt, nxtRep),
                                           ss, cc + 1)
                                  end) (queue, vis, stabAcc, cnt) qStepGens
                            in
                              bfs (q', vis', s', c')
                            end
                    val initMap = OrdMap.insert compareElt (OrdMap.Empty, zeroD, identity qJ)
                    val _ = qGensVec
                    val pairs = bfs ([(zeroD, identity qJ)], initMap, [], 1)
                  in
                    (List.map #1 pairs, List.map #2 pairs)
                  end

              val _ = (wgMat, whMat)
              val nextGK = subgroup bdg (g, newGTop @ interGElts @ gLoElts)
              val nextHK = subgroup bdg (h, newHTop @ interHElts @ hLoElts)
            in
              lift (rest, nextGK, nextHK)
            end
    in
      lift (series, g, h)
    end

  (* Deciding nilpotency via the Ascending Upper Central Series (terminates by ACC on polycyclic groups!) *)
  fun isNilpotent (bdg : budget) (g : t) : bool =
    if isAbelian g then true
    else if isFinite g then
      case toPcGroupOpt g of
        SOME pcg => PcGroup.isNilpotent pcg
      | NONE => false
    else
      let
        fun loop (curG : t) : bool =
          if numGenerators curG = 0 orelse isAbelian curG then true
          else
            let
              val z = center bdg curG
            in
              if numGenerators z = 0 then false
              else
                let
                  val {quot = q, ...} = quotient bdg (curG, z)
                in
                  loop q
                end
            end
      in
        loop g
      end

  (* ---- Normalizer in Infinite Polycyclic Groups ---- *)

  fun normalizer (bdg : budget) (g : t, h : t) : t =
    if not (isSubgroup (bdg, h, g)) then
      E.raiseError (E.Domain, "GpcGroup.normalizer", "h is not a subgroup of g")
    else if isNormal bdg (h, g) then g
    else if isFinite g then
      delegateToPcSubgroup (bdg, g, fn pcg =>
        let
          val pcH = PcGroup.subgroup (pcg, List.map (fn u => gpcEltToPc (bdg, g, pcg, u)) (generators h))
        in
          PcGroup.normalizer bdg (pcg, pcH)
        end)
    else
      let
        val col = #ambient g
        val series = computeNormalAbelianSeries (bdg, g)

        fun lift ([], curU) = curU
          | lift (layer :: rest, curU) =
              let
                val hi = #hi layer
                val lo = #lo layer
                val d = #dim layer
                val pOpt = case #kind layer of LayerFree _ => NONE | LayerMod (_, p) => SOME p
                val idD = IntMat.identity d

                val kSub = subgroup bdg (g, generators h @ generators lo)
                val kCapHi = intersection bdg (kSub, hi)
                val wRaw = List.map (#project layer) (generators kCapHi)
                val pRows =
                  case pOpt of
                    NONE => []
                  | SOME p => List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then p else zeroI))
                val wAllRows = wRaw @ pRows
                val wHnf =
                  if List.null wAllRows then IntMat.zero (0, d)
                  else IntMat.hnf (IntMat.fromRows (Vector.fromList wAllRows))
                val wHnfRows = IntMat.toRows wHnf
                fun nonZeroRows (m : IntMat.t) : IntInf.int vector vector =
                  Vector.fromList (List.filter (fn row => not (isIdVec row)) (Vector.foldr op:: [] (IntMat.toRows m)))
                val wCanon = nonZeroRows wHnf

                (* Step A: Q1 = N_U(W) *)
                val {quot = uTop, hom = uTopHom} = quotient bdg (curU, hi)
                val uTopGens = generators uTop
                val uLifts =
                  List.map (fn y =>
                    case MathMap.preimageHom (uTopHom, y) of
                      SOME x => x
                    | NONE => E.raiseError (E.Domain, "GpcGroup.normalizer", "preimage failed")) uTopGens

                val q1Lifts : elt list =
                  if Vector.length wCanon = 0 orelse
                     (Vector.length wCanon = d andalso not (Option.isSome pOpt) andalso IntMat.det (IntMat.fromRows wCanon) = oneI)
                  then uLifts
                  else
                    let
                      fun actW (matRows : IntInf.int vector vector, c : elt) : IntInf.int vector vector =
                        let
                          val mc = layerMat (bdg, g, layer, c)
                          val mapped = IntMat.toRows (IntMat.mul (IntMat.fromRows matRows, mc))
                          val allR = Vector.foldr op:: pRows mapped
                        in
                          nonZeroRows (IntMat.hnf (IntMat.fromRows (Vector.fromList allR)))
                        end
                      val stepGens = uLifts @ List.map (fn u => colInv (bdg, col, u)) uLifts
                      val maxPts = #maxCosets bdg
                      fun bfs ([], _, stabAcc, _) = stabAcc
                        | bfs ((pt, rep) :: qq, vis, stabAcc, cnt) =
                            if cnt > maxPts then stabAcc
                            else
                              let
                                val (q', v', s', c') =
                                  List.foldl (fn (gen, (q0, v0, s0, c0)) =>
                                    let
                                      val np = actW (pt, gen)
                                      val nr = colMul (bdg, col, rep, gen)
                                    in
                                      case OrdMap.find compareIntMat (v0, np) of
                                        SOME oldR =>
                                          let val sch = colMul (bdg, col, nr, colInv (bdg, col, oldR))
                                          in if isIdVec sch then (q0, v0, s0, c0) else (q0, v0, sch :: s0, c0) end
                                      | NONE =>
                                          if c0 >= maxPts then (q0, v0, s0, c0 + 1)
                                          else (q0 @ [(np, nr)], OrdMap.insert compareIntMat (v0, np, nr), s0, c0 + 1)
                                    end) (qq, vis, stabAcc, cnt) stepGens
                              in
                                bfs (q', v', s', c')
                              end
                      val initV = OrdMap.insert compareIntMat (OrdMap.Empty, wCanon, identity g)
                    in
                      bfs ([(wCanon, identity g)], initV, [], 1)
                    end

                (* Step B: modulo W, K is a complement of V/W in K*V/W! *)
                val {quot = gModHi, hom = gModHiHom} = quotient bdg (g, hi)
                val gModHiCol = #ambient gModHi
                val {quot = kTop, hom = kTopHom} = quotient bdg (kSub, kCapHi)
                val kTopGens = generators kTop
                val rK = List.length kTopGens
                val uBarVec =
                  Vector.fromList
                    (List.map (fn y =>
                      case MathMap.preimageHom (kTopHom, y) of
                        SOME x => x
                      | NONE => E.raiseError (E.Domain, "GpcGroup.normalizer", "kTop preimage failed")) kTopGens)
              in
                if rK = 0 then
                  lift (rest, subgroup bdg (g, generators hi @ q1Lifts))
                else
                  let
                    (* Compute N_V(K) mod W = { v in V : [u_i, v] in W for all i }!
                       Note [u_i, v] = v * (I - M(u_i)). *)
                    val uMats = Vector.map (fn u => layerMat (bdg, g, layer, u)) uBarVec
                    val uDiffs = Vector.map (fn m => IntMat.subMat (idD, m)) uMats
                    val totalCols = rK * d
                    (* Stack B = [ I - M(u_0) | ... | I - M(u_{rK-1}) ] (d x rK*d)
                       and diagonal blocks of W (rK * numW x rK*d)! *)
                    val b1Rows =
                      List.tabulate (d, fn a =>
                        Vector.tabulate (totalCols, fn colIdx =>
                          let
                            val i = colIdx div d
                            val c = colIdx mod d
                          in
                            IntMat.sub (Vector.sub (uDiffs, i), a, c)
                          end))
                    val numW = Vector.length wCanon
                    val wBlockRows =
                      List.concat
                        (List.tabulate (rK, fn i =>
                          List.tabulate (numW, fn rw =>
                            let
                              val row = Vector.sub (wCanon, rw)
                            in
                              Vector.tabulate (totalCols, fn colIdx =>
                                if colIdx div d = i then Vector.sub (row, colIdx mod d) else zeroI)
                            end)))
                    val bwRows = b1Rows @ wBlockRows
                    val bwMat = IntMat.fromRows (Vector.fromList bwRows)
                    val kerBW = IntMat.kerInt bwMat
                    val vNormElts =
                      List.tabulate (IntMat.rows kerBW, fn rIdx =>
                        let
                          val row = Vector.sub (IntMat.toRows kerBW, rIdx)
                          val vCoords = Vector.tabulate (d, fn j => Vector.sub (row, j))
                        in
                          embedLayerCoords (bdg, g, layer, vCoords)
                        end)
                    val {h = bwHnf, t = bwTrans} = IntMat.hnfWithTransform bwMat

                    (* Exact lifter: given y in gModHi lying in gModHiHom(sub), returns x in sub with gModHiHom(x) = y *)
                    fun makeSubLifter (sub : t) : elt -> elt =
                      let
                        val nQ = #n gModHiCol
                        val roQ = #relOrders gModHiCol
                        val tbl : (IntInf.int * elt * elt) option array = Array.array (nQ, NONE)
                        fun pushC (idx, hx, hqx, q0) =
                          let
                            val hxI = colInv (bdg, col, hx)
                            val hqxI = colInv (bdg, gModHiCol, hqx)
                            fun go (j, a) =
                              if j >= nQ then a
                              else if j = idx then go (j + 1, a)
                              else
                                case Array.sub (tbl, j) of
                                  NONE => go (j + 1, a)
                                | SOME (_, hj, hqj) =>
                                    let
                                      val hjI = colInv (bdg, col, hj)
                                      val hqjI = colInv (bdg, gModHiCol, hqj)
                                      val (hiX, hiXI, loX, hiQ, hiQI, loQ) =
                                        if idx < j then (hx, hxI, hj, hqx, hqxI, hqj)
                                        else (hj, hjI, hx, hqj, hqjI, hqx)
                                    in
                                      go (j + 1,
                                          (colConjugate (bdg, col, loX, hiX), colConjugate (bdg, gModHiCol, loQ, hiQ))
                                          :: (colConjugate (bdg, col, loX, hiXI), colConjugate (bdg, gModHiCol, loQ, hiQI))
                                          :: a)
                                    end
                          in
                            go (0, q0)
                          end
                        fun close [] = ()
                          | close ((x, qx) :: qq) =
                              if isIdVec qx then close qq
                              else
                                let
                                  val i = vecDepth qx
                                  val e0 = Vector.sub (qx, i)
                                  val (xP, qxP, e) =
                                    if IntInf.< (e0, zeroI) then (colInv (bdg, col, x), colInv (bdg, gModHiCol, qx), IntInf.~ e0)
                                    else (x, qx, e0)
                                in
                                  case (Vector.sub (roQ, i), Array.sub (tbl, i)) of
                                    (NONE, NONE) => (Array.update (tbl, i, SOME (e, xP, qxP)); close (pushC (i, xP, qxP, qq)))
                                  | (NONE, SOME (di, hiX, hiQ)) =>
                                      if IntInf.rem (e, di) = zeroI then
                                        let val q0 = IntInf.quot (e, di)
                                        in close ((colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP),
                                                   colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hiQ, IntInf.~ q0), qxP)) :: qq) end
                                      else
                                        let
                                          val {g = g0, u, v} = FactorInt.gcdExt (di, e)
                                          val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                          val hNQ = colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hiQ, u), colPow (bdg, gModHiCol, qxP, v))
                                          val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                          val r1 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX),
                                                    colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ))
                                          val r2 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                                    colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                        in
                                          close (pushC (i, hNX, hNQ, r1 :: r2 :: qq))
                                        end
                                  | (SOME mi, NONE) =>
                                      let
                                        val {g = g0, u = u0, ...} = FactorInt.gcdExt (e, mi)
                                        val (_, u) = divModEuc (u0, mi)
                                        val hX = colPow (bdg, col, xP, u)
                                        val hQ = colPow (bdg, gModHiCol, qxP, u)
                                        val () = Array.update (tbl, i, SOME (g0, hX, hQ))
                                        val pw = (colPow (bdg, col, hX, IntInf.quot (mi, g0)), colPow (bdg, gModHiCol, hQ, IntInf.quot (mi, g0)))
                                        val r2 = (colMul (bdg, col, colPow (bdg, col, hX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                                  colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                      in
                                        close (pushC (i, hX, hQ, pw :: r2 :: qq))
                                      end
                                  | (SOME mi, SOME (di, hiX, hiQ)) =>
                                      if IntInf.rem (e, di) = zeroI then
                                        let val q0 = IntInf.quot (e, di)
                                        in close ((colMul (bdg, col, colPow (bdg, col, hiX, IntInf.~ q0), xP),
                                                   colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hiQ, IntInf.~ q0), qxP)) :: qq) end
                                      else
                                        let
                                          val {g = g0, u = u0, v = v0} = FactorInt.gcdExt (di, e)
                                          val (_, u) = divModEuc (u0, mi)
                                          val (_, v) = divModEuc (v0, mi)
                                          val hNX = colMul (bdg, col, colPow (bdg, col, hiX, u), colPow (bdg, col, xP, v))
                                          val hNQ = colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hiQ, u), colPow (bdg, gModHiCol, qxP, v))
                                          val () = Array.update (tbl, i, SOME (g0, hNX, hNQ))
                                          val pw = (colPow (bdg, col, hNX, IntInf.quot (mi, g0)), colPow (bdg, gModHiCol, hNQ, IntInf.quot (mi, g0)))
                                          val r1 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (di, g0))), hiX),
                                                    colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hNQ, IntInf.~ (IntInf.quot (di, g0))), hiQ))
                                          val r2 = (colMul (bdg, col, colPow (bdg, col, hNX, IntInf.~ (IntInf.quot (e, g0))), xP),
                                                    colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hNQ, IntInf.~ (IntInf.quot (e, g0))), qxP))
                                        in
                                          close (pushC (i, hNX, hNQ, pw :: r1 :: r2 :: qq))
                                        end
                                end
                        val () = close (List.map (fn x => (x, MathMap.applyHom (gModHiHom, x))) (generators sub))
                      in
                        fn yQ =>
                          let
                            fun siftQ (i, curQ, accX) =
                              if i >= nQ then accX
                              else
                                let val e = Vector.sub (curQ, i)
                                in if e = zeroI then siftQ (i + 1, curQ, accX)
                                   else
                                     case Array.sub (tbl, i) of
                                       NONE => E.raiseError (E.Domain, "GpcGroup.normalizer", "internal sub lift failed")
                                     | SOME (di, hiX, hiQ) =>
                                         let val q0 = IntInf.quot (e, di)
                                         in siftQ (i + 1,
                                                   colMul (bdg, gModHiCol, colPow (bdg, gModHiCol, hiQ, IntInf.~ q0), curQ),
                                                   colMul (bdg, col, accX, colPow (bdg, col, hiX, q0))) end
                                end
                          in
                            siftQ (0, yQ, identity g)
                          end
                      end

                    (* For any c in Q1 normalizing K*V, compute the rK-tuple of defects delta(c) in V^{rK} mod W:
                       u_i^c = w_i(u) * v_i => delta_i(c) = proj(w_i(u)^-1 * u_i^c)! *)
                    val kBarLifter = makeSubLifter kSub

                    fun defectVec (c : elt) : elt =
                      let
                        val out = Array.array (totalCols, zeroI)
                        fun go i =
                          if i >= rK then Vector.tabulate (totalCols, fn idx => Array.sub (out, idx))
                          else
                            let
                              val ui = Vector.sub (uBarVec, i)
                              val uic = colConjugate (bdg, col, ui, c)
                              val yTop = MathMap.applyHom (gModHiHom, uic)
                              val wi = kBarLifter yTop
                              val diff = #project layer (colMul (bdg, col, colInv (bdg, col, wi), uic))
                              fun fill j = if j >= d then () else (Array.update (out, i * d + j, Vector.sub (diff, j)); fill (j + 1))
                            in
                              fill 0;
                              go (i + 1)
                            end
                      in
                        go 0
                      end

                    fun liftNormElt (s : elt) : elt =
                      let
                        val def = defectVec s
                        val negDef = intVecNeg def
                        val (rem, hCoords) = reduceModHnf (negDef, bwHnf)
                      in
                        if not (isIdVec rem) then
                          E.raiseError (E.Domain, "GpcGroup.normalizer", "internal B^1+W lift failed")
                        else
                          let
                            val sol = intVecMulMat (hCoords, bwTrans)
                            val v = Vector.tabulate (d, fn j => Vector.sub (sol, j))
                          in
                            colMul (bdg, col, s, embedLayerCoords (bdg, g, layer, v))
                          end
                      end

                    (* Check if q1Lifts act trivially on V/W and centralize kTop! *)
                    val q1Vec = Vector.fromList q1Lifts
                    val rQ = Vector.length q1Vec
                    val allTrivOnVW =
                      Vector.all (fn c =>
                        let
                          val mc = layerMat (bdg, g, layer, c)
                          val diff = IntMat.subMat (mc, idD)
                          val trivV = Vector.all (fn row => isIdVec (#1 (reduceModHnf (row, wHnf)))) (IntMat.toRows diff)
                          val trivK = Vector.all (fn ui =>
                            MathMap.applyHom (gModHiHom, colCommutator (bdg, col, ui, c)) = identity gModHi) uBarVec
                        in
                          trivV andalso trivK
                        end) q1Vec

                    val liftedQ1 =
                      if rQ = 0 then []
                      else if allTrivOnVW then
                        (* defectVec is a linear homomorphism Q1 -> V^{rK} / (B^1 + W^{rK})! Solve via ONE IntMat.kerInt! *)
                        let
                          val defRows = List.tabulate (rQ, fn i => defectVec (Vector.sub (q1Vec, i)))
                          val bigMat = IntMat.fromRows (Vector.fromList (defRows @ bwRows))
                          val ker = IntMat.kerInt bigMat
                          val kerElts =
                            List.tabulate (IntMat.rows ker, fn rIdx =>
                              let
                                val row = Vector.sub (IntMat.toRows ker, rIdx)
                                fun mulQ (i, acc) =
                                  if i >= rQ then acc
                                  else
                                    let val e = Vector.sub (row, i)
                                    in if e = zeroI then mulQ (i + 1, acc)
                                       else mulQ (i + 1, colMul (bdg, col, acc, colPow (bdg, col, Vector.sub (q1Vec, i), e))) end
                                val qPart = mulQ (0, identity g)
                              in
                                if isIdVec qPart then identity g
                                else liftNormElt qPart
                              end)
                          val commLifts =
                            let
                              fun go (i, j, acc) =
                                if i >= rQ - 1 then acc
                                else if j >= rQ then go (i + 1, i + 2, acc)
                                else
                                  let
                                    val c = colCommutator (bdg, col, Vector.sub (q1Vec, i), Vector.sub (q1Vec, j))
                                  in
                                    go (i, j + 1, liftNormElt c :: acc)
                                  end
                            in
                              go (0, 1, [])
                            end
                        in
                          kerElts @ commLifts
                        end
                      else
                        (* Orbit-stabilizer of K*W mod (B^1 + W^{rK}) under Q1 *)
                        let
                          val zeroZ = Vector.tabulate (totalCols, fn _ => zeroI)
                          val maxPts = #maxCosets bdg
                          val stepGens = q1Lifts @ List.map (fn u => colInv (bdg, col, u)) q1Lifts
                          fun vecToComp (z : elt) : elt list =
                            List.tabulate (rK, fn i =>
                              let
                                val vi = Vector.tabulate (d, fn j => Vector.sub (z, i * d + j))
                              in
                                colMul (bdg, col, Vector.sub (uBarVec, i), embedLayerCoords (bdg, g, layer, vi))
                              end)
                          fun compToVec (lGens : elt list) : elt =
                            let
                              val lSub = subgroup bdg (g, lGens @ generators kCapHi @ generators lo)
                              val lLift = makeSubLifter lSub
                              val out = Array.array (totalCols, zeroI)
                              fun go i =
                                if i >= rK then Vector.tabulate (totalCols, fn idx => Array.sub (out, idx))
                                else
                                  let
                                    val ui = Vector.sub (uBarVec, i)
                                    val wi = lLift (MathMap.applyHom (gModHiHom, ui))
                                    val diff = #project layer (colMul (bdg, col, colInv (bdg, col, ui), wi))
                                    fun fill j = if j >= d then () else (Array.update (out, i * d + j, Vector.sub (diff, j)); fill (j + 1))
                                  in
                                    fill 0;
                                    go (i + 1)
                                  end
                            in
                              go 0
                            end
                          fun actComp (zRed : elt, c : elt) : elt =
                            let
                              val conjL = List.map (fn x => colConjugate (bdg, col, x, c)) (vecToComp zRed)
                              val zRaw = compToVec conjL
                            in
                              #1 (reduceModHnf (zRaw, bwHnf))
                            end
                          fun bfs ([], _, sA, _) = sA
                            | bfs ((pt, rep) :: qq, vis, sA, cnt) =
                                if cnt > maxPts then sA
                                else
                                  let
                                    val (q', v', s', c') =
                                      List.foldl (fn (gen, (q0, v0, s0, c0)) =>
                                        let
                                          val np = actComp (pt, gen)
                                          val nr = colMul (bdg, col, rep, gen)
                                        in
                                          case OrdMap.find compareElt (v0, np) of
                                            SOME oldR =>
                                              let val sch = colMul (bdg, col, nr, colInv (bdg, col, oldR))
                                              in if isIdVec sch then (q0, v0, s0, c0) else (q0, v0, liftNormElt sch :: s0, c0) end
                                          | NONE =>
                                              if c0 >= maxPts then (q0, v0, s0, c0 + 1)
                                              else (q0 @ [(np, nr)], OrdMap.insert compareElt (v0, np, nr), s0, c0 + 1)
                                        end) (qq, vis, sA, cnt) stepGens
                                  in
                                    bfs (q', v', s', c')
                                  end
                          val initV = OrdMap.insert compareElt (OrdMap.Empty, zeroZ, identity g)
                        in
                          bfs ([(zeroZ, identity g)], initV, [], 1)
                        end
                    val _ = wHnfRows
                    val nextU = subgroup bdg (g, generators lo @ generators kCapHi @ vNormElts @ liftedQ1)
                  in
                    lift (rest, nextU)
                  end
              end
      in
        lift (series, g)
      end

  (* ---- Fitting Subgroup, Torsion-Freeness, and Torsion Subgroup ---- *)

  (* Check if a group acts unipotently on free abelian layer V = Z^d (existence of a G-central series of V) *)
  fun actsUnipotentlyOnZ (mats : IntMat.t list, d : int) : bool =
    if d = 0 orelse List.null mats then true
    else
      let
        val idD = IntMat.identity d
        val diffs = List.map (fn m => IntMat.subMat (m, idD)) mats
        (* Iteratively mod out fixed-point subspace V_1 = cap_g ker(M(g) - I) using RatMat/IntMat! *)
        fun stackCols (ms : IntMat.t list, dim : int) : IntMat.t =
          let
            val k = List.length ms
          in
            IntMat.tabulate (dim, k * dim, fn (r, c) =>
              IntMat.sub (List.nth (ms, c div dim), r, c mod dim))
          end
        fun loop (curMats : IntMat.t list, curDim : int) : bool =
          if curDim = 0 then true
          else
            let
              val curId = IntMat.identity curDim
              val curDiffs = List.map (fn m => IntMat.subMat (m, curId)) curMats
              val big = stackCols (curDiffs, curDim)
              val fixed = IntMat.kerInt big
              val fixDim = IntMat.rows fixed
            in
              if fixDim = 0 then false
              else if fixDim = curDim then true
              else
                (* Project to quotient Q^{curDim} / fixed using saturated Z-basis (SNF / HNF complement)! *)
                let
                  val sat = IntMat.saturate (fixed, zeroI)
                  val {u = _, v, d = snfD} = IntMat.snfWithTransforms sat
                  val _ = snfD
                  (* Columns fixDim .. curDim - 1 of v^-1 form a Z-basis of the quotient!
                     Actually v is unimodular and sat * v = [I_{fixDim} | 0], so
                     if we conjugate each M by v (M' = v^-1 * M * v), the bottom-right block is the quotient action! *)
                  val detV = IntMat.det v
                  val vInv = IntMat.scale (detV, IntMat.adjoint v)
                  val qDim = curDim - fixDim
                  val nextMats =
                    List.map (fn m =>
                      let
                        val m' = IntMat.mul (IntMat.mul (vInv, m), v)
                      in
                        IntMat.tabulate (qDim, qDim, fn (r, c) => IntMat.sub (m', fixDim + r, fixDim + c))
                      end) curMats
                in
                  loop (nextMats, qDim)
                end
            end
        val _ = diffs
      in
        loop (mats, d)
      end

  fun fittingSubgroup (bdg : budget) (g : t) : t =
    if isNilpotent bdg g then g
    else if isFinite g then
      delegateToPcSubgroup (bdg, g, fn pcg => PcGroup.fittingSubgroup bdg pcg)
    else
      let
        val series = computeNormalAbelianSeries (bdg, g)

        (* Compute largest normal subgroup Nil_G(layer) acting nilpotently on `layer` *)
        fun nilOfLayer (layer : ab_layer) : t =
          let
            val hi = #hi layer
            val lo = #lo layer
            val d = #dim layer
            val gGens = generators g
          in
            if d = 0 then g
            else
              case #kind layer of
                LayerFree _ =>
                  let
                    val mats = List.map (fn x => layerMat (bdg, g, layer, x)) gGens
                  in
                    if actsUnipotentlyOnZ (mats, d) then g
                    else
                      (* Compute C_G(hi / lo) = cap_i C_{G/lo}(b_i mod lo)! *)
                      let
                        val {quot = q, hom = qHom} = quotient bdg (g, lo)
                        val basisQ = List.tabulate (d, fn i => MathMap.applyHom (qHom, Vector.sub (#basis layer, i)))
                        val centQ =
                          List.foldl (fn (bq, cur) =>
                            intersection bdg (cur, centralizerElem bdg (q, bq))) q basisQ
                        val lifts =
                          List.map (fn y =>
                            case MathMap.preimageHom (qHom, y) of
                              SOME x => x
                            | NONE => E.raiseError (E.Domain, "GpcGroup.fittingSubgroup", "preimage failed")) (generators centQ)
                      in
                        subgroup bdg (g, generators lo @ lifts)
                      end
                  end
              | LayerMod (_, pInf) =>
                  let
                    (* Decompose V = F_p^d into irreducible G-composition factors via SpinBasis,
                       then take intersection of centralizers of each composition factor! *)
                    val ff = FiniteField.init (pInf, 1)
                    val ffCtx = FiniteField.finiteFieldCtx ff
                    val matGens =
                      List.map (fn x =>
                        let
                          val m = layerMat (bdg, g, layer, x)
                        in
                          Vector.tabulate (d, fn r =>
                            Vector.tabulate (d, fn c => FiniteField.ofInt (ff, IntMat.sub (m, r, c))))
                        end) gGens
                    val rng0 = Random.fromSeed 0wx9E3779B97F4A7C15
                    val ({basis = chB, factors}, _) =
                      SpinBasis.compositionSeries bdg ffCtx (rng0, {dim = d, gens = matGens})
                    val basisElts =
                      Vector.tabulate (d, fn r =>
                        let
                          val row = Vector.sub (chB, r)
                          val coords =
                            Vector.tabulate (d, fn c =>
                              let val cs = FiniteField.toCoeffs (ff, Vector.sub (row, c))
                              in if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0) end)
                        in
                          embedLayerCoords (bdg, g, layer, coords)
                        end)
                    fun walkFactors ([], _, _, acc) = acc
                      | walkFactors (f :: rest, off, curLo, acc) =
                          let
                            val fd = #dim f
                            val fElts = List.tabulate (fd, fn i => Vector.sub (basisElts, off + i))
                            val nextHi = subgroup bdg (g, generators curLo @ fElts)
                            val {quot = q, hom = qHom} = quotient bdg (g, curLo)
                            val fQ = List.map (fn u => MathMap.applyHom (qHom, u)) fElts
                            val centQ =
                              List.foldl (fn (u, c) =>
                                intersection bdg (c, centralizerElem bdg (q, u))) q fQ
                            val lifts =
                              List.map (fn y =>
                                case MathMap.preimageHom (qHom, y) of
                                  SOME x => x
                                | NONE => E.raiseError (E.Domain, "GpcGroup.fittingSubgroup", "preimage failed")) (generators centQ)
                            val centG = subgroup bdg (g, generators curLo @ lifts)
                          in
                            walkFactors (rest, off + fd, nextHi, intersection bdg (acc, centG))
                          end
                  in
                    walkFactors (factors, 0, lo, g)
                  end
          end

        val fit = List.foldl (fn (layer, acc) => intersection bdg (acc, nilOfLayer layer)) g series
      in
        fit
      end

  (* Compute the exact torsion subgroup T(G) of a NILPOTENT polycyclic group G! *)
  fun torsionSubgroupNilpotent (bdg : budget, g : t) : t =
    if isFinite g then g
    else if Vector.all (fn e => not (Option.isSome (#relOrd e))) (#cgs g) then
      trivialSubgroup g
    else if isAbelian g then
      let
        val {quot = ab, hom = abHom} = abelianQuotient bdg g
        val r = AbelianGroup.freeRank ab
        val torAbGens = List.drop (GroupOps.abelianGenerators ab, r)
        val torElts =
          List.map (fn y =>
            case MathMap.preimageHom (abHom, y) of
              SOME x => x
            | NONE => E.raiseError (E.Domain, "GpcGroup.torsionSubgroup", "preimage failed")) torAbGens
      in
        subgroup bdg (g, torElts)
      end
    else
      let
        (* Inductive lifting along Z = center(G):
           1. T(Z) is finite characteristic -> pass to Q = G / T(Z) where ZBar = Z/T(Z) is Z^d central!
           2. Recursively compute TBar = T(Q / ZBar) (finite!).
           3. Pull TBar back to H <= Q (central extension of finite TBar by Z^d).
           4. For each element u of finite TBar (order m), lift u to uHat in H;
              u has a torsion lift in H iff m | uHat^m in ZBar = Z^d (unique lift uHat * (-uHat^m / m))! *)
        val z = center bdg g
        val tz = torsionSubgroupNilpotent (bdg, z)
        val {quot = q, hom = qHom} = quotient bdg (g, tz)
        val zBar = subgroup bdg (q, List.map (fn x => MathMap.applyHom (qHom, x)) (generators z))
        val {quot = qModZ, hom = zHom} = quotient bdg (q, zBar)
        val tBar = torsionSubgroupNilpotent (bdg, qModZ)
      in
        if numGenerators tBar = 0 then tz
        else
          let
            val qCol = #ambient q
            val {quot = abZ, hom = abZHom} = abelianQuotient bdg zBar
            val dZ = AbelianGroup.freeRank abZ
            val zBasis =
              Vector.fromList
                (List.map (fn y =>
                  case MathMap.preimageHom (abZHom, y) of
                    SOME x => x
                  | NONE => E.raiseError (E.Domain, "GpcGroup.torsionSubgroup", "zBasis failed")) (GroupOps.abelianGenerators abZ))
            fun embedZ (coords : elt) : elt =
              let
                fun go (i, acc) =
                  if i >= dZ then acc
                  else
                    let val e = Vector.sub (coords, i)
                    in if e = zeroI then go (i + 1, acc)
                       else go (i + 1, colMul (bdg, qCol, acc, colPow (bdg, qCol, Vector.sub (zBasis, i), e))) end
              in
                go (0, identity q)
              end
            (* Enumerate elements of finite tBar via PcGroup *)
            val tBarPc =
              case toPcGroupOpt tBar of
                SOME p => p
              | NONE => E.raiseError (E.Domain, "GpcGroup.torsionSubgroup", "tBar must be finite")
            val tBarEltsPc = PcGroup.elements bdg tBarPc
            val tBarCgs = #cgs tBar
            val tBarCol = #ambient tBar
            val kT = Vector.length tBarCgs
            fun pcToTBar (v : PcGroup.elt) : elt =
              let
                val ev = PcGroup.exponents v
                fun go (i, acc) =
                  if i >= kT then acc
                  else
                    let val e = Vector.sub (ev, i)
                    in if e = 0 then go (i + 1, acc)
                       else go (i + 1, colMul (bdg, tBarCol, acc, colPow (bdg, tBarCol, #elt (Vector.sub (tBarCgs, i)), IntInf.fromInt e))) end
              in
                go (0, identity tBar)
              end
            val torLiftsQ =
              List.mapPartial (fn uPc =>
                let
                  val u = pcToTBar uPc
                  val m = PcGroup.elemOrder (tBarPc, uPc)
                in
                  if m = oneI then NONE
                  else
                    let
                      val uHat =
                        case MathMap.preimageHom (zHom, u) of
                          SOME x => x
                        | NONE => E.raiseError (E.Domain, "GpcGroup.torsionSubgroup", "zHom lift failed")
                      val uPow = colPow (bdg, qCol, uHat, m)
                      val coords = AbelianGroup.toCoords (MathMap.applyHom (abZHom, uPow))
                    in
                      if Vector.all (fn c => IntInf.rem (c, m) = zeroI) coords then
                        let
                          val shift = Vector.map (fn c => IntInf.~ (IntInf.quot (c, m))) coords
                        in
                          SOME (colMul (bdg, qCol, uHat, embedZ shift))
                        end
                      else NONE
                    end
                end) tBarEltsPc
            val torInG =
              List.map (fn y =>
                case MathMap.preimageHom (qHom, y) of
                  SOME x => x
                | NONE => E.raiseError (E.Domain, "GpcGroup.torsionSubgroup", "qHom lift failed")) torLiftsQ
          in
            subgroup bdg (g, generators tz @ torInG)
          end
      end

  (* Decide torsion-freeness of ANY polycyclic group G (including Bieberbach & crystallographic groups!) *)
  fun isTorsionFree (bdg : budget) (g : t) : bool =
    if numGenerators g = 0 then true
    else if isFinite g then false
    else if Vector.all (fn e => not (Option.isSome (#relOrd e))) (#cgs g) then true
    else if List.exists (fn x => Option.isSome (elemOrderOpt bdg (g, x))) (generators g) then false
    else if isNilpotent bdg g then
      numGenerators (torsionSubgroupNilpotent (bdg, g)) = 0
    else
      let
        val col = #ambient g
        (* Step 1: Check Fitting subgroup F(G): if F(G) has nontrivial torsion, G is NOT torsion-free! *)
        val fit = fittingSubgroup bdg g
        val tFit = torsionSubgroupNilpotent (bdg, fit)
      in
        if numGenerators tFit > 0 then false
        else
          (* F(G) is torsion-free! Check if G / F(G) is torsion-free (e.g. Z^2 :| Z) or finite (Bieberbach/D_inf)! *)
          let
            val {quot = qF, hom = qFHom} = quotient bdg (g, fit)
          in
            if isTorsionFree bdg qF then true
            else if isFinite qF andalso isAbelian fit then
              (* Classic crystallographic / Bieberbach / D_inf exact theorem:
                 G is an extension of finite Q = G/A by free abelian A = Z^d!
                 G has torsion iff some prime-order class rep u of Q (order p) has lift uHat with
                 v * (I + M(u) + ... + M(u)^{p-1}) = -uHat^p solvable over Z! *)
              let
                val {quot = abA, hom = abAHom} = abelianQuotient bdg fit
                val dA = AbelianGroup.freeRank abA
                val aBasis =
                  Vector.fromList
                    (List.map (fn y =>
                      case MathMap.preimageHom (abAHom, y) of
                        SOME x => x
                      | NONE => E.raiseError (E.Domain, "GpcGroup.isTorsionFree", "aBasis failed")) (GroupOps.abelianGenerators abA))
                fun actMatOnA (uHat : elt) : IntMat.t =
                  IntMat.fromRows
                    (Vector.tabulate (dA, fn i =>
                      AbelianGroup.toCoords (MathMap.applyHom (abAHom, colConjugate (bdg, col, Vector.sub (aBasis, i), uHat)))))
                val qFPc =
                  case toPcGroupOpt qF of
                    SOME p => p
                  | NONE => E.raiseError (E.Domain, "GpcGroup.isTorsionFree", "qF must be finite")
                val ccs = PcGroup.conjugacyClasses bdg qFPc
                val qFCgs = #cgs qF
                val qFCol = #ambient qF
                val kQ = Vector.length qFCgs
                fun pcToQF (v : PcGroup.elt) : elt =
                  let
                    val ev = PcGroup.exponents v
                    fun go (i, acc) =
                      if i >= kQ then acc
                      else
                        let val e = Vector.sub (ev, i)
                        in if e = 0 then go (i + 1, acc)
                           else go (i + 1, colMul (bdg, qFCol, acc, colPow (bdg, qFCol, #elt (Vector.sub (qFCgs, i)), IntInf.fromInt e))) end
                  in
                    go (0, identity qF)
                  end
                fun hasOrderPTorsion (cc : PcGroup.conj_class) : bool =
                  let
                    val ord = #order cc
                  in
                    if not (Prime.isPrime ord) then false
                    else
                      let
                        val pInt = IntInf.toInt ord
                        val uQ = pcToQF (#rep cc)
                        val uHat =
                          case MathMap.preimageHom (qFHom, uQ) of
                            SOME x => x
                          | NONE => E.raiseError (E.Domain, "GpcGroup.isTorsionFree", "qFHom lift failed")
                        val m = actMatOnA uHat
                        fun sumPows (k0, curM, accM) =
                          if k0 >= pInt then accM
                          else sumPows (k0 + 1, IntMat.mul (curM, m), IntMat.add (accM, curM))
                        val sMat = sumPows (0, IntMat.identity dA, IntMat.zero (dA, dA))
                        val uPowA = AbelianGroup.toCoords (MathMap.applyHom (abAHom, colPow (bdg, col, uHat, ord)))
                      in
                        Option.isSome (solveIntLeft (sMat, intVecNeg uPowA))
                      end
                  end
              in
                not (List.exists hasOrderPTorsion ccs)
              end
            else
              (* General multi-layer check: peel bottom free-abelian normal subgroup A of F(G) (e.g. Z(F(G))),
                 check if G/A is torsion-free; if not, check prime-order lifts! *)
              let
                val zFit = center bdg fit
                val {quot = qZ, hom = qZHom} = quotient bdg (g, zFit)
              in
                if isTorsionFree bdg qZ then true
                else
                  (* Try peeling a finite torsion-free normal quotient or checking prime-order elements of qZ *)
                  case toPcGroupOpt qZ of
                    SOME qZPc =>
                      let
                        val {quot = abA, hom = abAHom} = abelianQuotient bdg zFit
                        val dA = AbelianGroup.freeRank abA
                        val aBasis =
                          Vector.fromList
                            (List.map (fn y =>
                              case MathMap.preimageHom (abAHom, y) of
                                SOME x => x
                              | NONE => E.raiseError (E.Domain, "GpcGroup.isTorsionFree", "aBasis failed")) (GroupOps.abelianGenerators abA))
                        fun actMatOnA uHat =
                          IntMat.fromRows
                            (Vector.tabulate (dA, fn i =>
                              AbelianGroup.toCoords (MathMap.applyHom (abAHom, colConjugate (bdg, col, Vector.sub (aBasis, i), uHat)))))
                        val ccs = PcGroup.conjugacyClasses bdg qZPc
                        val qZCgs = #cgs qZ
                        val qZCol = #ambient qZ
                        val kQ = Vector.length qZCgs
                        fun pcToQZ (v : PcGroup.elt) : elt =
                          let
                            val ev = PcGroup.exponents v
                            fun go (i, acc) =
                              if i >= kQ then acc
                              else
                                let val e = Vector.sub (ev, i)
                                in if e = 0 then go (i + 1, acc)
                                   else go (i + 1, colMul (bdg, qZCol, acc, colPow (bdg, qZCol, #elt (Vector.sub (qZCgs, i)), IntInf.fromInt e))) end
                          in
                            go (0, identity qZ)
                          end
                        fun hasTors (cc : PcGroup.conj_class) : bool =
                          if not (Prime.isPrime (#order cc)) then false
                          else
                            let
                              val pInt = IntInf.toInt (#order cc)
                              val uHat =
                                case MathMap.preimageHom (qZHom, pcToQZ (#rep cc)) of
                                  SOME x => x
                                | NONE => E.raiseError (E.Domain, "GpcGroup.isTorsionFree", "qZHom lift failed")
                              val m = actMatOnA uHat
                              fun sumPows (k0, curM, accM) =
                                if k0 >= pInt then accM
                                else sumPows (k0 + 1, IntMat.mul (curM, m), IntMat.add (accM, curM))
                              val sMat = sumPows (0, IntMat.identity dA, IntMat.zero (dA, dA))
                              val uPowA = AbelianGroup.toCoords (MathMap.applyHom (abAHom, colPow (bdg, col, uHat, #order cc)))
                            in
                              Option.isSome (solveIntLeft (sMat, intVecNeg uPowA))
                            end
                      in
                        not (List.exists hasTors ccs)
                      end
                  | NONE => false
              end
          end
      end

  fun torsionSubgroup (bdg : budget) (g : t) : t option =
    if isFinite g then SOME g
    else if isNilpotent bdg g then SOME (torsionSubgroupNilpotent (bdg, g))
    else
      (* Iteratively peel off T(F(G/K)) until G/K is torsion-free (=> SOME K)
         or T(F(G/K)) = 1 while G/K is not torsion-free (=> NONE, proved!)! *)
      let
        fun loop (curK : t) : t option =
          let
            val {quot = q, hom = qHom} = quotient bdg (g, curK)
          in
            if isTorsionFree bdg q then SOME curK
            else
              let
                val fq = fittingSubgroup bdg q
                val tfq = torsionSubgroupNilpotent (bdg, fq)
              in
                if numGenerators tfq = 0 then NONE
                else
                  let
                    val lifts =
                      List.map (fn y =>
                        case MathMap.preimageHom (qHom, y) of
                          SOME x => x
                        | NONE => E.raiseError (E.Domain, "GpcGroup.torsionSubgroup", "preimage failed")) (generators tfq)
                  in
                    loop (subgroup bdg (g, generators curK @ lifts))
                  end
              end
          end
      in
        loop (trivialSubgroup g)
      end
end
