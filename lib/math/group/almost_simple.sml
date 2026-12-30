(* Almost simple groups (`H72`): simple group naming, exact orders, outer
   automorphism and Schur multiplier invariants, Atlas standard generators,
   and low-dimension classical maximal subgroup constructors.

   Zero hidden `ref` caches.

   Implements: ALMOST_SIMPLE where type perm_group = PermGroup.t *)
structure AlmostSimple :> ALMOST_SIMPLE where type perm_group = PermGroup.t =
struct
  type budget = GroupBudget.t
  type perm_group = PermGroup.t

  datatype lie_family =
      FamA
    | FamB
    | FamC
    | FamD
    | Fam2A
    | Fam2B
    | Fam2D
    | Fam2E6
    | Fam2F4
    | Fam2G2
    | Fam3D4
    | FamE6
    | FamE7
    | FamE8
    | FamF4
    | FamG2

  datatype simple_name =
      CyclicPrime of IntInf.int
    | Alternating of int
    | LieSimple of {family : lie_family, rank : int, fieldOrder : IntInf.int}
    | Sporadic of string
    | UnknownSimple of IntInf.int

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val sixI : IntInf.int = IntInf.fromInt 6

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun factInf (n : int) : IntInf.int =
    let
      fun go (i, acc) =
        if i > n then acc
        else go (i + 1, IntInf.* (acc, IntInf.fromInt i))
    in
      go (2, oneI)
    end

  fun parseInf (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => zeroI

  (* ---- Complete Atlas table of all 26 sporadic simple groups + Tits group 2F4(2)' ---- *)

  type sporadic_entry = {
    name : string,
    order : IntInf.int,
    outOrder : IntInf.int,
    schur : IntInf.int list
  }

  val sporadicTable : sporadic_entry list = [
    {name = "M11", order = parseInf "7920", outOrder = oneI, schur = []},
    {name = "M12", order = parseInf "95040", outOrder = twoI, schur = [twoI]},
    {name = "J1", order = parseInf "175560", outOrder = oneI, schur = []},
    {name = "M22", order = parseInf "443520", outOrder = twoI, schur = [IntInf.fromInt 12]},
    {name = "J2", order = parseInf "604800", outOrder = twoI, schur = [twoI]},
    {name = "M23", order = parseInf "10200960", outOrder = oneI, schur = []},
    {name = "2F4(2)'", order = parseInf "17971200", outOrder = twoI, schur = []},
    {name = "HS", order = parseInf "44352000", outOrder = twoI, schur = [twoI]},
    {name = "J3", order = parseInf "50232960", outOrder = twoI, schur = [threeI]},
    {name = "M24", order = parseInf "244823040", outOrder = oneI, schur = []},
    {name = "McL", order = parseInf "898128000", outOrder = twoI, schur = [threeI]},
    {name = "He", order = parseInf "4030387200", outOrder = twoI, schur = []},
    {name = "Ru", order = parseInf "145926144000", outOrder = oneI, schur = [twoI]},
    {name = "Suz", order = parseInf "448345497600", outOrder = twoI, schur = [sixI]},
    {name = "O'N", order = parseInf "460815505920", outOrder = twoI, schur = [threeI]},
    {name = "Co3", order = parseInf "495766656000", outOrder = oneI, schur = []},
    {name = "Co2", order = parseInf "42305421312000", outOrder = oneI, schur = []},
    {name = "Fi22", order = parseInf "64561751654400", outOrder = twoI, schur = [sixI]},
    {name = "HN", order = parseInf "273030912000000", outOrder = twoI, schur = []},
    {name = "Ly", order = parseInf "51765179004000000", outOrder = oneI, schur = []},
    {name = "Th", order = parseInf "90745943887872000", outOrder = oneI, schur = []},
    {name = "Fi23", order = parseInf "4089470473293004800", outOrder = oneI, schur = []},
    {name = "Co1", order = parseInf "4157776806543360000", outOrder = oneI, schur = [twoI]},
    {name = "J4", order = parseInf "86775571046077562880", outOrder = oneI, schur = []},
    {name = "Fi24'", order = parseInf "1255205709190661721292800", outOrder = twoI, schur = [threeI]},
    {name = "B", order = parseInf "4154781481226426191177580544000000", outOrder = oneI, schur = [twoI]},
    {name = "M", order = parseInf "808017424794512875886459904961710757005754368000000000", outOrder = oneI, schur = []}
  ]

  fun normalizeSporadicName (s : string) : string =
    if s = "ON" then "O'N"
    else if s = "Tits" orelse s = "2F_4(2)'" then "2F4(2)'"
    else s

  fun lookupSporadic (s : string) : sporadic_entry option =
    let val key = normalizeSporadicName s in
      List.find (fn e => #name e = key) sporadicTable
    end

  (* ---- Formatting and exact simple group orders ---- *)

  fun formatName (s : simple_name) : string =
    case s of
      CyclicPrime p => "C" ^ IntInf.toString p
    | Alternating n => "A" ^ Int.toString n
    | Sporadic name => normalizeSporadicName name
    | UnknownSimple n => "Simple(" ^ IntInf.toString n ^ ")"
    | LieSimple {family, rank, fieldOrder} =>
        let val qStr = IntInf.toString fieldOrder in
          case family of
            FamA => "PSL(" ^ Int.toString (rank + 1) ^ ", " ^ qStr ^ ")"
          | FamB => "Omega(" ^ Int.toString (2 * rank + 1) ^ ", " ^ qStr ^ ")"
          | FamC => "PSp(" ^ Int.toString (2 * rank) ^ ", " ^ qStr ^ ")"
          | FamD => "POmega+(" ^ Int.toString (2 * rank) ^ ", " ^ qStr ^ ")"
          | Fam2A => "PSU(" ^ Int.toString (rank + 1) ^ ", " ^ qStr ^ ")"
          | Fam2B => "Sz(" ^ qStr ^ ")"
          | Fam2D => "POmega-(" ^ Int.toString (2 * rank) ^ ", " ^ qStr ^ ")"
          | Fam2E6 => "2E6(" ^ qStr ^ ")"
          | Fam2F4 => "2F4(" ^ qStr ^ ")"
          | Fam2G2 => "2G2(" ^ qStr ^ ")"
          | Fam3D4 => "3D4(" ^ qStr ^ ")"
          | FamE6 => "E6(" ^ qStr ^ ")"
          | FamE7 => "E7(" ^ qStr ^ ")"
          | FamE8 => "E8(" ^ qStr ^ ")"
          | FamF4 => "F4(" ^ qStr ^ ")"
          | FamG2 => "G2(" ^ qStr ^ ")"
        end

  fun lieOrder (family : lie_family, n : int, q : IntInf.int) : IntInf.int =
    let
      fun prodLoop (i, hi, f, acc) =
        if i > hi then acc
        else prodLoop (i + 1, hi, f, IntInf.* (acc, f i))
      fun qPow k = powInf (q, k)
      fun qm1 k = IntInf.- (qPow k, oneI)
      fun qp1 k = IntInf.+ (qPow k, oneI)
    in
      case family of
        FamA =>
          let
            val d = n + 1
            val num = prodLoop (2, d, qm1, qPow ((d * (d - 1)) div 2))
            val den = FactorInt.gcd (IntInf.fromInt d, IntInf.- (q, oneI))
          in
            IntInf.quot (num, den)
          end
      | Fam2A =>
          let
            val d = n + 1
            val num =
              prodLoop (2, d, fn i => if i mod 2 = 0 then qm1 i else qp1 i, qPow ((d * (d - 1)) div 2))
            val den = FactorInt.gcd (IntInf.fromInt d, IntInf.+ (q, oneI))
          in
            IntInf.quot (num, den)
          end
      | FamB =>
          let
            val num = prodLoop (1, n, fn i => qm1 (2 * i), qPow (n * n))
            val den = FactorInt.gcd (twoI, IntInf.- (q, oneI))
          in
            IntInf.quot (num, den)
          end
      | FamC =>
          let
            val num = prodLoop (1, n, fn i => qm1 (2 * i), qPow (n * n))
            val den = FactorInt.gcd (twoI, IntInf.- (q, oneI))
          in
            IntInf.quot (num, den)
          end
      | FamD =>
          let
            val num =
              IntInf.* (qPow (n * (n - 1)),
                IntInf.* (qm1 n, prodLoop (1, n - 1, fn i => qm1 (2 * i), oneI)))
            val den = FactorInt.gcd (fourI, qm1 n)
          in
            IntInf.quot (num, den)
          end
      | Fam2D =>
          let
            val num =
              IntInf.* (qPow (n * (n - 1)),
                IntInf.* (qp1 n, prodLoop (1, n - 1, fn i => qm1 (2 * i), oneI)))
            val den = FactorInt.gcd (fourI, qp1 n)
          in
            IntInf.quot (num, den)
          end
      | Fam2B =>
          IntInf.* (qPow 2, IntInf.* (qp1 2, qm1 1))
      | Fam2G2 =>
          IntInf.* (qPow 3, IntInf.* (qp1 3, qm1 1))
      | FamG2 =>
          IntInf.* (qPow 6, IntInf.* (qm1 6, qm1 2))
      | Fam3D4 =>
          IntInf.* (qPow 12,
            IntInf.* (IntInf.+ (qPow 8, IntInf.+ (qPow 4, oneI)),
              IntInf.* (qm1 6, qm1 2)))
      | Fam2F4 =>
          let
            val full =
              IntInf.* (qPow 12,
                IntInf.* (qp1 6, IntInf.* (qm1 4, IntInf.* (qp1 3, qm1 1))))
          in
            if q = twoI then IntInf.quot (full, twoI) else full
          end
      | FamF4 =>
          IntInf.* (qPow 24,
            IntInf.* (qm1 12, IntInf.* (qm1 8, IntInf.* (qm1 6, qm1 2))))
      | FamE6 =>
          let
            val num =
              IntInf.* (qPow 36,
                IntInf.* (qm1 12, IntInf.* (qm1 9, IntInf.* (qm1 8,
                  IntInf.* (qm1 6, IntInf.* (qm1 5, qm1 2))))))
            val den = FactorInt.gcd (threeI, qm1 1)
          in
            IntInf.quot (num, den)
          end
      | Fam2E6 =>
          let
            val num =
              IntInf.* (qPow 36,
                IntInf.* (qm1 12, IntInf.* (qp1 9, IntInf.* (qm1 8,
                  IntInf.* (qm1 6, IntInf.* (qp1 5, qm1 2))))))
            val den = FactorInt.gcd (threeI, qp1 1)
          in
            IntInf.quot (num, den)
          end
      | FamE7 =>
          let
            val num =
              IntInf.* (qPow 63,
                IntInf.* (qm1 18, IntInf.* (qm1 14, IntInf.* (qm1 12,
                  IntInf.* (qm1 10, IntInf.* (qm1 8, IntInf.* (qm1 6, qm1 2)))))))
            val den = FactorInt.gcd (twoI, qm1 1)
          in
            IntInf.quot (num, den)
          end
      | FamE8 =>
          IntInf.* (qPow 120,
            IntInf.* (qm1 30, IntInf.* (qm1 24, IntInf.* (qm1 20,
              IntInf.* (qm1 18, IntInf.* (qm1 14, IntInf.* (qm1 12,
                IntInf.* (qm1 8, qm1 2))))))))
    end

  fun simpleGroupOrder (s : simple_name) : IntInf.int =
    case s of
      CyclicPrime p =>
        if Prime.isPrime p then p
        else MathError.raiseError (MathError.NotPrime, "AlmostSimple.simpleGroupOrder", "expected prime")
    | Alternating n =>
        if n < 5 then
          MathError.raiseError (MathError.Domain, "AlmostSimple.simpleGroupOrder", "A_n requires n >= 5")
        else IntInf.quot (factInf n, twoI)
    | LieSimple {family, rank, fieldOrder} =>
        (case Prime.isPrimePower fieldOrder of
           NONE =>
             MathError.raiseError (MathError.Domain, "AlmostSimple.simpleGroupOrder",
               "fieldOrder must be a prime power")
         | SOME _ => lieOrder (family, rank, fieldOrder))
    | Sporadic name =>
        (case lookupSporadic name of
           SOME e => #order e
         | NONE =>
             MathError.raiseError (MathError.Domain, "AlmostSimple.simpleGroupOrder",
               "unknown sporadic group: " ^ name))
    | UnknownSimple n =>
        if IntInf.<= (n, oneI) then
          MathError.raiseError (MathError.Domain, "AlmostSimple.simpleGroupOrder", "order must be > 1")
        else n

  (* ---- Simple group identification by order and permutation structure ---- *)

  fun canonicalizeSimple (s : simple_name) : simple_name =
    case s of
      LieSimple {family = FamA, rank = 1, fieldOrder} =>
        if fieldOrder = IntInf.fromInt 4 orelse fieldOrder = IntInf.fromInt 5 then Alternating 5
        else if fieldOrder = IntInf.fromInt 9 then Alternating 6
        else s
    | LieSimple {family = FamA, rank = 2, fieldOrder} =>
        if fieldOrder = twoI then LieSimple {family = FamA, rank = 1, fieldOrder = IntInf.fromInt 7}
        else s
    | LieSimple {family = FamA, rank = 3, fieldOrder} =>
        if fieldOrder = twoI then Alternating 8
        else s
    | LieSimple {family = Fam2A, rank = 3, fieldOrder} =>
        if fieldOrder = twoI then LieSimple {family = FamC, rank = 2, fieldOrder = threeI}
        else s
    | LieSimple {family = FamB, rank = 2, fieldOrder} =>
        LieSimple {family = FamC, rank = 2, fieldOrder = fieldOrder}
    | LieSimple {family = FamB, rank, fieldOrder} =>
        if IntInf.rem (fieldOrder, twoI) = zeroI then
          LieSimple {family = FamC, rank = rank, fieldOrder = fieldOrder}
        else s
    | LieSimple {family = Fam2F4, rank = 2, fieldOrder} =>
        if fieldOrder = twoI then Sporadic "2F4(2)'" else s
    | Sporadic name => Sporadic (normalizeSporadicName name)
    | _ => s

  fun sameSimpleName (a : simple_name, b : simple_name) : bool =
    formatName a = formatName b

  fun identifySimpleByOrder (n : IntInf.int) : simple_name list =
    if IntInf.<= (n, oneI) then []
    else if Prime.isPrime n then [CyclicPrime n]
    else if IntInf.rem (n, twoI) <> zeroI then
      (* Feit-Thompson Odd Order Theorem: every non-abelian finite simple group has even order! *)
      []
    else
      let
        fun addUnique (cand : simple_name, acc : simple_name list) : simple_name list =
          let val c = canonicalizeSimple cand in
            if List.exists (fn x => sameSimpleName (x, c)) acc then acc
            else c :: acc
          end
        (* 1. Check all 27 sporadic + Tits groups *)
        val acc0 =
          List.foldl
            (fn (e, acc) => if #order e = n then addUnique (Sporadic (#name e), acc) else acc)
            []
            sporadicTable
        (* 2. Check Alternating A_k (k >= 5) *)
        val acc1 =
          let
            fun scanAlt (k, curOrd) =
              if curOrd = n then addUnique (Alternating k, acc0)
              else if IntInf.> (curOrd, n) then acc0
              else scanAlt (k + 1, IntInf.* (curOrd, IntInf.fromInt (k + 1)))
          in
            scanAlt (5, IntInf.fromInt 60)
          end
        (* 3. Invert Lie-type order formulas using every prime power p^a || n *)
        val facs = #factors (FactorInt.factorInt n)
        fun testFamilyForPrime ((p, a), acc) =
          let
            fun checkLie (fam, rank, e, curAcc) =
              if e < 1 then curAcc
              else
                let val q = powInf (p, e) in
                  if lieOrder (fam, rank, q) = n then
                    addUnique (LieSimple {family = fam, rank = rank, fieldOrder = q}, curAcc)
                  else curAcc
                end
            (* FamA: d >= 2, N = d*(d-1)/2 divides a; exclude non-simple (2,2), (2,3) *)
            fun scanA (d, curAcc) =
              let val nPos = (d * (d - 1)) div 2 in
                if nPos > a then curAcc
                else if a mod nPos = 0 then
                  let
                    val e = a div nPos
                    val q = powInf (p, e)
                    val curAcc' =
                      if d = 2 andalso (q = twoI orelse q = threeI) then curAcc
                      else checkLie (FamA, d - 1, e, curAcc)
                  in
                    scanA (d + 1, curAcc')
                  end
                else scanA (d + 1, curAcc)
              end
            (* Fam2A: d >= 3, N = d*(d-1)/2 divides a; exclude non-simple PSU(3, 2) *)
            fun scan2A (d, curAcc) =
              let val nPos = (d * (d - 1)) div 2 in
                if nPos > a then curAcc
                else if a mod nPos = 0 then
                  let
                    val e = a div nPos
                    val q = powInf (p, e)
                    val curAcc' =
                      if d = 3 andalso q = twoI then curAcc
                      else checkLie (Fam2A, d - 1, e, curAcc)
                  in
                    scan2A (d + 1, curAcc')
                  end
                else scan2A (d + 1, curAcc)
              end
            (* FamC & FamB: r >= 2, N = r^2 divides a; exclude Sp(4, 2) *)
            fun scanBC (r, curAcc) =
              let val nPos = r * r in
                if nPos > a then curAcc
                else if a mod nPos = 0 then
                  let
                    val e = a div nPos
                    val q = powInf (p, e)
                    val curAcc1 =
                      if r = 2 andalso q = twoI then curAcc
                      else checkLie (FamC, r, e, curAcc)
                    val curAcc2 =
                      if r >= 3 andalso p <> twoI then checkLie (FamB, r, e, curAcc1)
                      else curAcc1
                  in
                    scanBC (r + 1, curAcc2)
                  end
                else scanBC (r + 1, curAcc)
              end
            (* FamD & Fam2D: r >= 4, N = r*(r-1) divides a *)
            fun scanD (r, curAcc) =
              let val nPos = r * (r - 1) in
                if nPos > a then curAcc
                else if a mod nPos = 0 then
                  let
                    val e = a div nPos
                    val curAcc1 = checkLie (FamD, r, e, curAcc)
                    val curAcc2 = checkLie (Fam2D, r, e, curAcc1)
                  in
                    scanD (r + 1, curAcc2)
                  end
                else scanD (r + 1, curAcc)
              end
            val a1 = scanA (2, acc)
            val a2 = scan2A (3, a1)
            val a3 = scanBC (2, a2)
            val a4 = scanD (4, a3)
            (* Exceptional & twisted rank-fixed families *)
            val a5 =
              if p = twoI andalso a mod 2 = 0 andalso (a div 2) >= 3 andalso (a div 2) mod 2 = 1 then
                checkLie (Fam2B, 2, a div 2, a4)
              else a4
            val a6 =
              if p = threeI andalso a mod 3 = 0 andalso (a div 3) >= 3 andalso (a div 3) mod 2 = 1 then
                checkLie (Fam2G2, 2, a div 3, a5)
              else a5
            val a7 =
              if a mod 6 = 0 then
                let val e = a div 6 val q = powInf (p, e) in
                  if IntInf.>= (q, threeI) then checkLie (FamG2, 2, e, a6) else a6
                end
              else a6
            val a8 =
              if a mod 12 = 0 then
                let
                  val e = a div 12
                  val t1 = checkLie (Fam3D4, 4, e, a7)
                  val t2 =
                    if p = twoI andalso e >= 3 andalso e mod 2 = 1 then checkLie (Fam2F4, 4, e, t1)
                    else t1
                in
                  t2
                end
              else a7
            val a9 = if a mod 24 = 0 then checkLie (FamF4, 4, a div 24, a8) else a8
            val a10 =
              if a mod 36 = 0 then
                checkLie (Fam2E6, 6, a div 36, checkLie (FamE6, 6, a div 36, a9))
              else a9
            val a11 = if a mod 63 = 0 then checkLie (FamE7, 7, a div 63, a10) else a10
            val a12 = if a mod 120 = 0 then checkLie (FamE8, 8, a div 120, a11) else a11
          in
            a12
          end
        val all = List.foldl testFamilyForPrime acc1 facs
      in
        List.rev all
      end

  fun identifySimplePerm (bdg : budget) (g : perm_group) : simple_name =
    if not (PermSubgroups.isSimple bdg g) then
      MathError.raiseError (MathError.Domain, "AlmostSimple.identifySimplePerm", "group is not simple")
    else
      let
        val ord = PermGroup.order g
        val cands = identifySimpleByOrder ord
      in
        case cands of
          [] => UnknownSimple ord
        | [single] => single
        | _ =>
            (* Disambiguate equal-order non-isomorphic simple groups:
               1) Order 20160: A_8 has elements of order 15 and 6; PSL(3, 4) has max element order 7.
               2) B_r(q) vs C_r(q) (r >= 3, odd q): distinguish by involution conjugacy class count / orders. *)
            if ord = IntInf.fromInt 20160 then
              let
                val ccs = PermSubgroups.conjugacyClasses bdg g
                val has15or6 =
                  List.exists (fn c => #order c = IntInf.fromInt 15 orelse #order c = sixI) ccs
              in
                if has15or6 then Alternating 8
                else LieSimple {family = FamA, rank = 2, fieldOrder = fourI}
              end
            else
              let
                (* Distinguish B_r(q) vs C_r(q) for r >= 3, odd q:
                   In PSp(2r, q), the smallest involution class has centralizer of type Sp(2, q) o Sp(2r-2, q),
                   whose size differs from Omega(2r+1, q)'s involution centralizer O^+(2,q) x O(2r-1,q). *)
                val ccs = PermSubgroups.conjugacyClasses bdg g
                val invClasses = List.filter (fn c => #order c = twoI) ccs
                val minInvClass =
                  List.foldl (fn (c, best) =>
                    if IntInf.< (#length c, best) then #length c else best) ord invClasses
                fun matchBC [] = List.hd cands
                  | matchBC (c :: rest) =
                      (case c of
                         LieSimple {family = FamC, rank = r, fieldOrder = q} =>
                           (* Number of 2D non-degenerate symplectic subspaces in F_q^(2r):
                              q^(2r-2) * (q^(2r) - 1) / (q^2 - 1) *)
                           let
                             val spMinInv =
                               IntInf.quot
                                 (IntInf.* (powInf (q, 2 * r - 2), IntInf.- (powInf (q, 2 * r), oneI)),
                                  IntInf.- (IntInf.* (q, q), oneI))
                           in
                             if minInvClass = spMinInv then c
                             else matchBC rest
                           end
                       | _ => matchBC rest)
              in
                matchBC cands
              end
      end

  fun isAlmostSimple (bdg : budget) (g : perm_group) : bool =
    PermSubgroups.isAlmostSimple bdg g

  fun socleSimpleName (bdg : budget) (g : perm_group) : simple_name option =
    if not (isAlmostSimple bdg g) then NONE
    else
      let val soc = PermSubgroups.socle bdg g in
        SOME (identifySimplePerm bdg soc)
      end

  (* ---- Outer automorphism orders and Schur multiplier invariants ---- *)

  fun outerAutOrder (s : simple_name) : IntInf.int =
    case s of
      CyclicPrime p =>
        if Prime.isPrime p then IntInf.- (p, oneI)
        else MathError.raiseError (MathError.NotPrime, "AlmostSimple.outerAutOrder", "expected prime")
    | Alternating n =>
        if n < 5 then MathError.raiseError (MathError.Domain, "AlmostSimple.outerAutOrder", "A_n requires n >= 5")
        else if n = 6 then fourI
        else twoI
    | Sporadic name =>
        (case lookupSporadic name of
           SOME e => #outOrder e
         | NONE => MathError.raiseError (MathError.Domain, "AlmostSimple.outerAutOrder", "unknown sporadic: " ^ name))
    | UnknownSimple _ =>
        MathError.raiseError (MathError.Unsupported, "AlmostSimple.outerAutOrder", "unknown simple group")
    | LieSimple {family, rank = n, fieldOrder = q} =>
        (case Prime.isPrimePower q of
           NONE => MathError.raiseError (MathError.Domain, "AlmostSimple.outerAutOrder", "fieldOrder not prime power")
         | SOME (p, f) =>
             let val fI = IntInf.fromInt f in
               case family of
                 FamA =>
                   let
                     val d = n + 1
                     val diag = FactorInt.gcd (IntInf.fromInt d, IntInf.- (q, oneI))
                     val graph = if d = 2 then oneI else twoI
                   in
                     IntInf.* (diag, IntInf.* (fI, graph))
                   end
               | Fam2A =>
                   let
                     val d = n + 1
                     val diag = FactorInt.gcd (IntInf.fromInt d, IntInf.+ (q, oneI))
                   in
                     IntInf.* (diag, IntInf.* (twoI, fI))
                   end
               | FamB =>
                   if n = 2 andalso p = twoI then IntInf.* (twoI, fI)
                   else IntInf.* (FactorInt.gcd (twoI, IntInf.- (q, oneI)), fI)
               | FamC =>
                   if n = 2 andalso p = twoI then IntInf.* (twoI, fI)
                   else IntInf.* (FactorInt.gcd (twoI, IntInf.- (q, oneI)), fI)
               | FamD =>
                   let
                     val diag = FactorInt.gcd (fourI, IntInf.- (powInf (q, n), oneI))
                     val graph = if n = 4 then sixI else twoI
                   in
                     IntInf.* (diag, IntInf.* (graph, fI))
                   end
               | Fam2D =>
                   let
                     val diag = FactorInt.gcd (fourI, IntInf.+ (powInf (q, n), oneI))
                   in
                     IntInf.* (diag, IntInf.* (twoI, fI))
                   end
               | Fam2B => fI
               | Fam2G2 => fI
               | Fam2F4 => if q = twoI then twoI else fI
               | FamG2 => if p = threeI then IntInf.* (twoI, fI) else fI
               | Fam3D4 => IntInf.* (threeI, fI)
               | FamF4 => if p = twoI then IntInf.* (twoI, fI) else fI
               | FamE6 => IntInf.* (FactorInt.gcd (threeI, IntInf.- (q, oneI)), IntInf.* (twoI, fI))
               | Fam2E6 => IntInf.* (FactorInt.gcd (threeI, IntInf.+ (q, oneI)), IntInf.* (twoI, fI))
               | FamE7 => IntInf.* (FactorInt.gcd (twoI, IntInf.- (q, oneI)), fI)
               | FamE8 => fI
             end)

  fun schurMultiplierInvariants (s : simple_name) : IntInf.int list =
    case s of
      CyclicPrime p =>
        if Prime.isPrime p then []
        else MathError.raiseError (MathError.NotPrime, "AlmostSimple.schurMultiplierInvariants", "expected prime")
    | Alternating n =>
        if n < 5 then MathError.raiseError (MathError.Domain, "AlmostSimple.schurMultiplierInvariants", "A_n requires n >= 5")
        else if n = 6 orelse n = 7 then [sixI]
        else [twoI]
    | Sporadic name =>
        (case lookupSporadic name of
           SOME e => #schur e
         | NONE => MathError.raiseError (MathError.Domain, "AlmostSimple.schurMultiplierInvariants", "unknown sporadic: " ^ name))
    | UnknownSimple _ =>
        MathError.raiseError (MathError.Unsupported, "AlmostSimple.schurMultiplierInvariants", "unknown simple group")
    | LieSimple {family, rank = n, fieldOrder = q} =>
        (case Prime.isPrimePower q of
           NONE => MathError.raiseError (MathError.Domain, "AlmostSimple.schurMultiplierInvariants", "fieldOrder not prime power")
         | SOME (p, _) =>
             let
               fun singleIfGt1 g = if IntInf.<= (g, oneI) then [] else [g]
             in
               case family of
                 FamA =>
                   let val d = n + 1 in
                     if d = 2 andalso q = fourI then [twoI]
                     else if d = 2 andalso q = IntInf.fromInt 9 then [sixI]
                     else if d = 3 andalso q = twoI then [twoI]
                     else if d = 3 andalso q = fourI then [fourI, IntInf.fromInt 12]
                     else if d = 4 andalso q = twoI then [twoI]
                     else singleIfGt1 (FactorInt.gcd (IntInf.fromInt d, IntInf.- (q, oneI)))
                   end
               | Fam2A =>
                   let val d = n + 1 in
                     if d = 4 andalso q = twoI then [twoI]
                     else if d = 4 andalso q = threeI then [threeI, IntInf.fromInt 12]
                     else if d = 6 andalso q = twoI then [twoI, sixI]
                     else singleIfGt1 (FactorInt.gcd (IntInf.fromInt d, IntInf.+ (q, oneI)))
                   end
               | FamB =>
                   if n = 3 andalso q = threeI then [sixI]
                   else if p = twoI then (if n = 3 andalso q = twoI then [twoI] else [])
                   else [twoI]
               | FamC =>
                   if n = 3 andalso q = twoI then [twoI]
                   else singleIfGt1 (FactorInt.gcd (twoI, IntInf.- (q, oneI)))
               | FamD =>
                   if n = 4 andalso q = twoI then [twoI, twoI]
                   else if p = twoI then []
                   else if n mod 2 = 0 then [twoI, twoI]
                   else singleIfGt1 (FactorInt.gcd (fourI, IntInf.- (powInf (q, n), oneI)))
               | Fam2D =>
                   singleIfGt1 (FactorInt.gcd (fourI, IntInf.+ (powInf (q, n), oneI)))
               | Fam2B => if q = IntInf.fromInt 8 then [twoI, twoI] else []
               | Fam2G2 => []
               | Fam2F4 => []
               | FamG2 =>
                   if q = threeI then [threeI]
                   else if q = fourI then [twoI]
                   else []
               | Fam3D4 => []
               | FamF4 => if q = twoI then [twoI] else []
               | FamE6 => singleIfGt1 (FactorInt.gcd (threeI, IntInf.- (q, oneI)))
               | Fam2E6 =>
                   if q = twoI then [twoI, sixI]
                   else singleIfGt1 (FactorInt.gcd (threeI, IntInf.+ (q, oneI)))
               | FamE7 => singleIfGt1 (FactorInt.gcd (twoI, IntInf.- (q, oneI)))
               | FamE8 => []
             end)

  (* ---- Atlas standard generators for small simple groups ---- *)

  (* Action of a matrix group on projective lines P^{d-1}(F_q) when small enough. *)
  fun projectivePermRep (bdg : budget, ctx : 'a RingCtx.finite_field_ctx, mg : 'a MatGroup.t)
      : {permGroup : perm_group, stdGens : Perm.t list} option =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val d = MatGroup.degree mg
      val q = #order ctx
      val projCount = IntInf.quot (IntInf.- (powInf (q, d), oneI), IntInf.- (q, oneI))
    in
      if IntInf.> (projCount, IntInf.fromInt (#maxCosets bdg)) then NONE
      else
        let
          fun normLine (v : 'a vector) : 'a vector =
            let
              fun findNz i =
                if i >= d then NONE
                else if not (#isZero r (Vector.sub (v, i))) then SOME (Vector.sub (v, i))
                else findNz (i + 1)
            in
              case findNz 0 of
                NONE => v
              | SOME lead =>
                  let val invL = #inv fctx lead in
                    Vector.map (fn x => #mul r (invL, x)) v
                  end
            end
          fun cmpV (u, v) =
            let
              fun go i =
                if i >= d then EQUAL
                else
                  case #compare r (Vector.sub (u, i), Vector.sub (v, i)) of
                    EQUAL => go (i + 1)
                  | c => c
            in
              go 0
            end
          val gens = MatGroup.generators mg
          val gensAndInvs =
            List.foldr (fn (m, acc) =>
              case MatCtx.invOpt fctx m of SOME iv => m :: iv :: acc | NONE => m :: acc) [] gens
          val e0 = Vector.tabulate (d, fn i => if i = 0 then #one r else #zero r)
          fun listHas (x, xs) = List.exists (fn y => cmpV (x, y) = EQUAL) xs
          fun bfs (front, back, accRev) =
            case (front, back) of
              ([], []) => Vector.fromList (List.rev accRev)
            | ([], _) => bfs (List.rev back, [], accRev)
            | (u :: rest, _) =>
                let
                  fun step ([], bk, ar) = bfs (rest, bk, ar)
                    | step (m :: ms, bk, ar) =
                        let val w = normLine (MatGroup.actRow r (u, m)) in
                          if listHas (w, ar) then step (ms, bk, ar)
                          else step (ms, w :: bk, w :: ar)
                        end
                in
                  step (gensAndInvs, back, accRev)
                end
          val pts = bfs ([e0], [], [e0])
          val nPts = Vector.length pts
          fun idxOf v =
            let
              fun go i =
                if i >= nPts then 0
                else if cmpV (Vector.sub (pts, i), v) = EQUAL then i
                else go (i + 1)
            in
              go 0
            end
          val genPerms =
            List.map
              (fn m =>
                Perm.fromImages (Vector.tabulate (nPts, fn i =>
                  idxOf (normLine (MatGroup.actRow r (Vector.sub (pts, i), m))) + 1)))
              gens
          val pg = PermGroup.fromGens bdg (nPts, genPerms)
        in
          SOME {permGroup = pg, stdGens = genPerms}
        end
    end

  fun standardGenerators (bdg : budget) (s : simple_name)
      : {permGroup : perm_group, stdGens : Perm.t list} option =
    case canonicalizeSimple s of
      CyclicPrime p =>
        if not (Prime.isPrime p) orelse IntInf.> (p, IntInf.fromInt (#maxCosets bdg)) then NONE
        else
          let
            val n = IntInf.toInt p
            val pg = PermGroup.cyclic n
          in
            SOME {permGroup = pg, stdGens = PermGroup.generators pg}
          end
    | Alternating n =>
        if n < 5 orelse n > #maxCosets bdg then NONE
        else
          let
            val std =
              if n = 5 then
                [Perm.fromCycles (5, [[1, 2], [3, 4]]), Perm.fromCycles (5, [[1, 3, 5]])]
              else if n = 6 then
                [Perm.fromCycles (6, [[1, 2], [3, 4]]), Perm.fromCycles (6, [[1, 2, 4, 5], [3, 6]])]
              else if n mod 2 = 1 then
                [Perm.fromCycles (n, [[1, 2, 3]]), Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])]
              else
                [Perm.fromCycles (n, [[1, 2, 3]]), Perm.fromCycles (n, [List.tabulate (n - 1, fn i => i + 2)])]
            val pg = PermGroup.fromGens bdg (n, std)
          in
            SOME {permGroup = pg, stdGens = std}
          end
    | Sporadic name =>
        let val key = normalizeSporadicName name in
          if key = "M11" then
            let
              val gs = [Perm.fromCycles (11, [[1,2,3,4,5,6,7,8,9,10,11]]),
                        Perm.fromCycles (11, [[3,7,11,8],[4,10,5,6]])]
            in
              SOME {permGroup = PermGroup.fromGens bdg (11, gs), stdGens = gs}
            end
          else if key = "M12" then
            let
              val gs = [Perm.fromCycles (12, [[1,2,3,4,5,6,7,8,9,10,11]]),
                        Perm.fromCycles (12, [[3,7,11,8],[4,10,5,6]]),
                        Perm.fromCycles (12, [[1,12],[2,11],[3,6],[4,8],[5,9],[7,10]])]
            in
              SOME {permGroup = PermGroup.fromGens bdg (12, gs), stdGens = gs}
            end
          else if key = "M22" then
            let
              val gs = [Perm.fromCycles (22, [[1,2,3,4,5,6,7,8,9,10,11],[12,13,14,15,16,17,18,19,20,21,22]]),
                        Perm.fromCycles (22, [[1,4,5,9,3],[2,8,10,7,6],[12,15,16,20,14],[13,19,21,18,17]]),
                        Perm.fromCycles (22, [[1,21],[2,10,8,6],[3,13,4,17],[5,19,9,18],[11,22],[12,14,16,20]])]
            in
              SOME {permGroup = PermGroup.fromGens bdg (22, gs), stdGens = gs}
            end
          else if key = "M23" then
            let
              val gs = [Perm.fromCycles (23, [[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23]]),
                        Perm.fromCycles (23, [[3,17,10,7,9],[4,13,14,19,5],[8,18,11,12,23],[15,20,22,21,16]])]
            in
              SOME {permGroup = PermGroup.fromGens bdg (23, gs), stdGens = gs}
            end
          else if key = "M24" then
            let
              val gs = [Perm.fromCycles (24, [[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23]]),
                        Perm.fromCycles (24, [[3,17,10,7,9],[4,13,14,19,5],[8,18,11,12,23],[15,20,22,21,16]]),
                        Perm.fromCycles (24, [[1,24],[2,23],[3,12],[4,16],[5,18],[6,10],[7,20],[8,14],[9,21],[11,17],[13,22],[15,19]])]
            in
              SOME {permGroup = PermGroup.fromGens bdg (24, gs), stdGens = gs}
            end
          else NONE
        end
    | LieSimple {family, rank, fieldOrder} =>
        (case Prime.isPrimePower fieldOrder of
           NONE => NONE
         | SOME (p, f) =>
             (case family of
                FamA =>
                  let
                    val d = rank + 1
                    val ff = FiniteField.init (p, f)
                    val ctx = FiniteField.finiteFieldCtx ff
                  in
                    projectivePermRep (bdg, ctx, MatGroup.sl (ctx, d))
                  end
              | FamC =>
                  let
                    val d = 2 * rank
                    val ff = FiniteField.init (p, f)
                    val ctx = FiniteField.finiteFieldCtx ff
                  in
                    projectivePermRep (bdg, ctx, MatGroup.sp (ctx, d))
                  end
              | Fam2A =>
                  let
                    val d = rank + 1
                    val ff = FiniteField.init (p, 2 * f)
                    val ctx = FiniteField.finiteFieldCtx ff
                  in
                    projectivePermRep (bdg, ctx, MatGroup.su (ctx, d))
                  end
              | FamB =>
                  let
                    val d = 2 * rank + 1
                    val ff = FiniteField.init (p, f)
                    val ctx = FiniteField.finiteFieldCtx ff
                  in
                    projectivePermRep (bdg, ctx, MatGroup.omega (ctx, d, 0))
                  end
              | FamD =>
                  let
                    val d = 2 * rank
                    val ff = FiniteField.init (p, f)
                    val ctx = FiniteField.finiteFieldCtx ff
                  in
                    projectivePermRep (bdg, ctx, MatGroup.omega (ctx, d, 1))
                  end
              | Fam2D =>
                  let
                    val d = 2 * rank
                    val ff = FiniteField.init (p, f)
                    val ctx = FiniteField.finiteFieldCtx ff
                  in
                    projectivePermRep (bdg, ctx, MatGroup.omega (ctx, d, ~1))
                  end
              | _ => NONE))
    | UnknownSimple _ => NONE

  (* ---- Low-dimension classical maximal subgroup constructors ---- *)

  fun makeMat (r : 'a RingCtx.ring_ctx) (deg : int, entries : (int * int * 'a) list) : 'a MatCtx.mat =
    let
      val arr = Array.tabulate (deg, fn i =>
        Array.tabulate (deg, fn j => if i = j then #one r else #zero r))
      val () = List.app (fn (i, j, v) => Array.update (Array.sub (arr, i), j, v)) entries
    in
      Vector.tabulate (deg, fn i => Array.vector (Array.sub (arr, i)))
    end

  fun makeMatZero (r : 'a RingCtx.ring_ctx) (deg : int, entries : (int * int * 'a) list) : 'a MatCtx.mat =
    let
      val arr = Array.tabulate (deg, fn _ => Array.array (deg, #zero r))
      val () = List.app (fn (i, j, v) => Array.update (Array.sub (arr, i), j, v)) entries
    in
      Vector.tabulate (deg, fn i => Array.vector (Array.sub (arr, i)))
    end

  (* Exact conjugacy class representatives of maximal subgroups for small classical groups
     via faithful permutation representation + PermSubgroups.maximalSubgroups, and
     explicit Aschbacher C1/C2/C3/C5/C8 matrix constructors for larger low-dimension fields. *)
  fun classicalMaximals (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      ({family, degree = d} : {family : string, degree : int}) : 'a MatCtx.mat list list =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val q = #order ctx
      val p = #prime ctx
      val e = #degree ctx
      val w = #primRoot ctx
      val wInv = #inv fctx w
      val oneF = #one r
      val zeroF = #zero r
      val negOneF = #neg r oneF

      (* Build the ambient classical group and validate family/degree *)
      val (ambient, expectedSmallMax) =
        if family = "L" then
          if d < 2 then MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals", "L requires degree >= 2")
          else if d > 4 then MathError.raiseError (MathError.Unsupported, "AlmostSimple.classicalMaximals", "L supported for degree 2..4")
          else (MatGroup.sl (ctx, d), true)
        else if family = "S" then
          if d < 2 orelse d mod 2 <> 0 then MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals", "S requires even degree >= 2")
          else if d > 6 then MathError.raiseError (MathError.Unsupported, "AlmostSimple.classicalMaximals", "S supported for degree 2, 4, 6")
          else (MatGroup.sp (ctx, d), true)
        else if family = "U" then
          if d < 2 orelse e mod 2 <> 0 then MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals", "U requires degree >= 2 over F_{q^2}")
          else if d > 4 then MathError.raiseError (MathError.Unsupported, "AlmostSimple.classicalMaximals", "U supported for degree 2..4")
          else (MatGroup.su (ctx, d), true)
        else if family = "O+" then
          if d < 4 orelse d mod 2 <> 0 then MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals", "O+ requires even degree >= 4")
          else if d > 6 then MathError.raiseError (MathError.Unsupported, "AlmostSimple.classicalMaximals", "O+ supported for degree 4, 6")
          else (MatGroup.omega (ctx, d, 1), true)
        else if family = "O-" then
          if d < 4 orelse d mod 2 <> 0 then MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals", "O- requires even degree >= 4")
          else if d > 6 then MathError.raiseError (MathError.Unsupported, "AlmostSimple.classicalMaximals", "O- supported for degree 4, 6")
          else (MatGroup.omega (ctx, d, ~1), true)
        else if family = "O" then
          if d < 3 orelse d mod 2 = 0 then MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals", "O requires odd degree >= 3")
          else if d > 5 then MathError.raiseError (MathError.Unsupported, "AlmostSimple.classicalMaximals", "O supported for degree 3, 5")
          else (MatGroup.omega (ctx, d, 0), true)
        else
          MathError.raiseError (MathError.Domain, "AlmostSimple.classicalMaximals",
            "unknown classical family \"" ^ family ^ "\" (expected L, S, U, O+, O-, O)")
      val _ = expectedSmallMax

      (* Try exact permutation-group maximal subgroups when the vector orbit & group order are small *)
      val exactSmallOpt : 'a MatCtx.mat list list option =
        let
          val smallBdg : budget = {
            math = #math bdg,
            maxCosets = Int.min (128, #maxCosets bdg),
            maxBacktrackNodes = #maxBacktrackNodes bdg,
            maxRewriteRules = #maxRewriteRules bdg,
            maxFsaStates = #maxFsaStates bdg,
            maxSubgroups = #maxSubgroups bdg,
            maxCompTreeDepth = #maxCompTreeDepth bdg
          }
        in
          case MatGroup.permRep smallBdg ambient of
            MathError.Undetermined _ => NONE
          | MathError.Decided {permGroup, hom} =>
              if IntInf.> (PermGroup.order permGroup, IntInf.fromInt 360) then NONE
              else
                let
                  val maxes = PermSubgroups.maximalSubgroups bdg permGroup
                  val pre =
                    case #preimageOpt (#map hom) of
                      SOME f => f
                    | NONE => fn _ => NONE
                  val lifted =
                    List.map
                      (fn sc =>
                        List.mapPartial pre (PermGroup.generators (#subgroup sc)))
                      maxes
                in
                  SOME lifted
                end
        end
    in
      case exactSmallOpt of
        SOME res => res
      | NONE =>
          (* Explicit Aschbacher C1, C2, C3, C5, C8 maximal subgroup matrix constructions *)
          let
            (* Helper: proper maximal subfield divisors s | e with e / s prime *)
            val maxSubfieldDegs =
              let
                val primesE = List.map (fn (pr, _) => IntInf.toInt pr) (#factors (FactorInt.factorInt (IntInf.fromInt e)))
              in
                List.map (fn pr => e div pr) primesE
              end
            fun embedSubfieldSL (s : int) : 'a MatCtx.mat list =
              let
                val qSub = powInf (p, s)
                val normExp = IntInf.quot (IntInf.- (q, oneI), IntInf.- (qSub, oneI))
                val ws = RingCtx.pow r (w, normExp)
                val wsInv = #inv fctx ws
                val diagS = makeMat r (d, [(0, 0, ws), (1, 1, wsInv)])
                val t1 = makeMat r (d, [(0, 1, oneF)])
                val tws = makeMat r (d, [(0, 1, ws)])
                val lastSign = if d mod 2 = 0 then negOneF else oneF
                val cyc =
                  makeMatZero r (d,
                    List.tabulate (d, fn i =>
                      if i = d - 1 then (d - 1, 0, lastSign) else (i, i + 1, oneF)))
              in
                if qSub = twoI then [t1, cyc]
                else [diagS, t1, tws, cyc]
              end
            (* Parabolic stabilizer P_k of <e_0, ..., e_{k-1}> inside SL(d, q) *)
            fun parabolicSL (k : int) : 'a MatCtx.mat list =
              let
                val block1 =
                  if k = 1 then []
                  else
                    List.map (fn m => MatCtx.directSum r [m, makeMat r (d - k, [])])
                      (MatGroup.generators (MatGroup.sl (ctx, k)))
                val block2 =
                  if d - k = 1 then []
                  else
                    List.map (fn m => MatCtx.directSum r [makeMat r (k, []), m])
                      (MatGroup.generators (MatGroup.sl (ctx, d - k)))
                val diagLink = makeMat r (d, [(0, 0, w), (k, k, wInv)])
                (* Lower-left unipotent radical: e_k |-> e_k + e_0, e_k |-> e_k + w*e_0 *)
                val unip1 = makeMat r (d, [(k, 0, oneF)])
                val unipW = makeMat r (d, [(k, 0, w)])
                val unips = if e = 1 then [unip1] else [unip1, unipW]
              in
                diagLink :: (unips @ block1 @ block2)
              end
            (* C2 Monomial maximal subgroup in SL(d, q): det-1 diagonals + signed S_d *)
            fun monomialSL () : 'a MatCtx.mat list =
              let
                val diags =
                  List.tabulate (d - 1, fn i => makeMat r (d, [(i, i, w), (i + 1, i + 1, wInv)]))
                val swap01 =
                  makeMat r (d, [(0, 0, zeroF), (0, 1, oneF), (1, 1, zeroF), (1, 0, negOneF)])
                val lastSign = if d mod 2 = 0 then negOneF else oneF
                val cyc =
                  makeMatZero r (d,
                    List.tabulate (d, fn i =>
                      if i = d - 1 then (d - 1, 0, lastSign) else (i, i + 1, oneF)))
              in
                diags @ [swap01, cyc]
              end
            (* C3 Singer normalizer in SL(2, q): norm-1 torus of order q+1 + Frobenius swap *)
            fun singerNormSL2 () : 'a MatCtx.mat list =
              let
                val om2 = MatGroup.generators (MatGroup.go (ctx, 2, ~1))
                val det1Om = List.filter (fn m => #equal r (MatCtx.det fctx m, oneF)) om2
                val swap = makeMat r (2, [(0, 0, zeroF), (0, 1, oneF), (1, 1, zeroF), (1, 0, negOneF)])
              in
                det1Om @ [swap]
              end
          in
            if family = "L" then
              if d = 2 then
                let
                  val borel = parabolicSL 1
                  val c2 = monomialSL ()
                  val c3 = singerNormSL2 ()
                  val c5 = List.map embedSubfieldSL maxSubfieldDegs
                in
                  borel :: c2 :: c3 :: c5
                end
              else
                let
                  val parabs = List.tabulate (d - 1, fn i => parabolicSL (i + 1))
                  val c2 = monomialSL ()
                  val c5 = List.map embedSubfieldSL maxSubfieldDegs
                  val c8Sp = if d mod 2 = 0 then [MatGroup.generators (MatGroup.sp (ctx, d))] else []
                  val c8Orth =
                    if p <> twoI then
                      if d mod 2 = 1 then [MatGroup.generators (MatGroup.so (ctx, d, 0))]
                      else [MatGroup.generators (MatGroup.so (ctx, d, 1)),
                            MatGroup.generators (MatGroup.so (ctx, d, ~1))]
                    else []
                  val c8Unit =
                    if e mod 2 = 0 then [MatGroup.generators (MatGroup.su (ctx, d))] else []
                in
                  parabs @ (c2 :: c5 @ c8Sp @ c8Orth @ c8Unit)
                end
            else if family = "S" then
              if d = 4 andalso q = twoI then
                (* Exact 6 conjugacy class reps of maximal subgroups of Sp(4, 2) ~= S_6:
                   A_6 (360), GO-(4,2) ~= S_5 (120), ovoid S_5 (120), GO+(4,2) ~= S_3 wr 2 (72),
                   P_1 point stabilizer (48), P_2 Lagrangian stabilizer (48). *)
                let
                  fun m2 rows =
                    Vector.fromList (List.map (fn row =>
                      Vector.fromList (List.map (fn b => if b = 1 then oneF else zeroF) row)) rows)
                  val a6 = [m2 [[0,1,0,0],[1,0,0,1],[0,1,0,1],[1,1,1,1]],
                            m2 [[1,0,0,1],[1,1,0,1],[1,1,1,1],[1,0,1,0]]]
                  val s5a = MatGroup.generators (MatGroup.go (ctx, 4, ~1))
                  val s5b = [m2 [[1,0,0,0],[1,1,0,0],[1,0,1,0],[0,1,1,1]],
                             m2 [[0,1,1,1],[1,0,1,0],[0,0,0,1],[0,0,1,0]]]
                  val goPlus = MatGroup.generators (MatGroup.go (ctx, 4, 1))
                  val p1 = [m2 [[0,1,1,1],[1,0,1,1],[1,1,0,1],[1,1,1,0]],
                            m2 [[0,0,0,1],[0,1,1,1],[0,0,1,0],[1,0,1,1]],
                            m2 [[1,0,0,0],[0,0,1,0],[0,1,0,0],[0,0,0,1]],
                            m2 [[1,0,0,0],[0,0,1,0],[1,1,1,0],[1,0,1,1]]]
                  val p2 = [m2 [[1,0,0,1],[0,1,1,0],[1,1,0,1],[1,1,1,0]],
                            m2 [[0,1,0,1],[1,0,1,0],[0,1,0,0],[1,0,0,0]],
                            m2 [[1,0,1,1],[0,1,1,1],[0,0,1,0],[0,0,0,1]]]
                in
                  [p1, p2, goPlus, s5a, s5b, a6]
                end
              else
                let
                  (* C1 isotropic point stabilizer P_1, Lagrangian stabilizer P_m,
                     C2 symplectic decomposition Sp(2, q) wr S_{d/2},
                     C8 orthogonal subgroups in char 2 *)
                  val m = d div 2
                  fun fIdx i = d - 1 - i
                  val p1Diag = makeMat r (d, [(0, 0, w), (fIdx 0, fIdx 0, wInv)])
                  val p1Transv = makeMat r (d, [(0, fIdx 0, oneF)])
                  val p1Cross =
                    if m >= 2 then [makeMat r (d, [(0, 1, oneF), (fIdx 1, fIdx 0, negOneF)])] else []
                  val p1 = p1Diag :: p1Transv :: p1Cross
                  val c2Decomp =
                    if m >= 2 then
                      let
                        val sl2 = MatGroup.generators (MatGroup.sl (ctx, 2))
                        fun embedPair0 mat2 =
                          makeMat r (d, [(0, 0, Vector.sub (Vector.sub (mat2, 0), 0)),
                                         (0, fIdx 0, Vector.sub (Vector.sub (mat2, 0), 1)),
                                         (fIdx 0, 0, Vector.sub (Vector.sub (mat2, 1), 0)),
                                         (fIdx 0, fIdx 0, Vector.sub (Vector.sub (mat2, 1), 1))])
                        val pairCyc =
                          makeMatZero r (d,
                            List.tabulate (m, fn i => (i, (i + 1) mod m, oneF))
                            @ List.tabulate (m, fn i => (fIdx i, fIdx ((i + 1) mod m), oneF)))
                      in
                        [pairCyc :: List.map embedPair0 sl2]
                      end
                    else []
                  val c8Orth =
                    if p = twoI then
                      [MatGroup.generators (MatGroup.go (ctx, d, 1)),
                       MatGroup.generators (MatGroup.go (ctx, d, ~1))]
                    else []
                in
                  p1 :: (c2Decomp @ c8Orth)
                end
            else if family = "U" then
              let
                (* C1 isotropic 1-space stabilizer and non-degenerate (1, d-1) orthogonal split *)
                val halfE = e div 2
                val q0 = powInf (p, halfE)
                val zeta = RingCtx.pow r (w, IntInf.+ (q0, oneI))
                val zetaInv = #inv fctx zeta
                val f0 = d - 1
                val alpha = if p = twoI then oneF else #sub r (w, #frobenius ctx (w, halfE))
                val p1 = [makeMat r (d, [(0, 0, zeta), (f0, f0, zetaInv)]),
                          makeMat r (d, [(0, f0, alpha)])]
                val nonDegSplit =
                  if d >= 3 then
                    let
                      val subU = MatGroup.generators (MatGroup.su (ctx, d - 1))
                      val emb = List.map (fn m => MatCtx.directSum r [makeMat r (1, []), m]) subU
                    in
                      [emb]
                    end
                  else []
              in
                p1 :: nonDegSplit
              end
            else
              (* Orthogonal O+, O-, O: isotropic point stabilizer P_1 + non-degenerate hyperplane stabilizer *)
              let
                val sign = if family = "O+" then 1 else if family = "O-" then ~1 else 0
                val f0 = d - 1
                val w2 = #mul r (w, w)
                val w2Inv = #inv fctx w2
                val p1Diag = makeMat r (d, [(0, 0, w2), (f0, f0, w2Inv)])
                val p1Cross =
                  if d >= 4 then [makeMat r (d, [(0, 1, oneF), (d - 2, f0, negOneF)])] else []
                val p1 = p1Diag :: p1Cross
                val nonDeg =
                  if sign = 0 andalso d >= 3 then
                    [List.map (fn m => MatCtx.directSum r [m, makeMat r (1, [])])
                       (MatGroup.generators (MatGroup.omega (ctx, d - 1, 1))),
                     List.map (fn m => MatCtx.directSum r [m, makeMat r (1, [])])
                       (MatGroup.generators (MatGroup.omega (ctx, d - 1, ~1)))]
                  else if d >= 4 then
                    [List.map (fn m => MatCtx.directSum r [m, makeMat r (1, [])])
                       (MatGroup.generators (MatGroup.omega (ctx, d - 1, 0)))]
                  else []
              in
                p1 :: nonDeg
              end
          end
    end
end
