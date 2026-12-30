(* Ray class groups and computational Class Field Theory (`bnr`): conductors,
   class numbers, discriminant enumeration, Kummer & Stark class-field
   construction, Hecke L-values `L(1, chi)`, root numbers, Stark units, and
   Grunwald-Wang extensions.

   Implements: BNR *)

structure Bnr :> BNR =
struct
  (* ---- Types ---- *)

  type ray_char = AbelianGroup.char_elem

  type t = {
    bnf : Bnf.t,
    k : Nf.t,
    modl : Ideal.modulus,
    bid : Ideal.bid,
    group : AbelianGroup.t,
    clGensCop : (IntInf.int * Ideal.t) list,
    clAlphas : Nf.elt vector,
    allUnits : Nf.elt list,
    snfU : IntMat.t,
    uInvRef : IntMat.t option ref,
    keptRows : int vector,
    relMat : IntMat.t,
    relSolver : (IntInf.int vector -> IntInf.int vector option) option ref,
    gensRef : Ideal.t list option ref,
    fFacs : (Nf.prime_ideal * int) list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  fun colHnfModId (a : IntMat.t, d : IntInf.int) : IntMat.t =
    let
      val n = IntMat.rows a
      val m = IntMat.cols a
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        let
          val aRevT = IntMat.tabulate (m, n, fn (j, i) => IntMat.sub (a, n - 1 - i, j))
          val hRow = IntMat.hnfModId (aRevT, d)
        in
          IntMat.tabulate (n, n, fn (i, j) => IntMat.sub (hRow, n - 1 - j, n - 1 - i))
        end
    end

  fun lllCols (opts : {delta : Rational.t, removeDeps : bool}) (basisCols : IntMat.t) : IntMat.t =
    IntMat.transpose (Lattice.lll opts (IntMat.transpose basisCols))

  fun subIndex (sub : AbelianGroup.subgroup) : IntInf.int =
    case #index sub of
      SOME idx => idx
    | NONE => MathError.raiseError (MathError.Domain, "Bnr", "subgroup must have finite index")

  (* ---- Small integer, matrix, and element helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base : IntInf.int, k : int, acc : IntInf.int) : IntInf.int =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x : IntInf.int, y : IntInf.int) : IntInf.int =
        if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun fromIntElt (k : Nf.t, c : IntInf.int) : Nf.elt =
    let val n = Nf.degree k in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = 0 then Rational.fromIntInf c else Rational.zero))
    end

  fun isZeroIdl (idl : Ideal.t) : bool =
    let val (h, _) = Ideal.toMatrix idl in
      IntMat.rows h = 0 orelse IntMat.sub (h, 0, 0) = zeroI
    end

  fun isIntegralOneIdl (idl : Ideal.t) : bool =
    let val (h, den) = Ideal.toMatrix idl in
      den = oneI andalso IntMat.rows h > 0 andalso IntMat.isDiagonal h andalso
      IntMat.sub (h, 0, 0) = oneI
    end

  fun samePrime (k : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso
    Ideal.fromPrime (k, p1) = Ideal.fromPrime (k, p2)

  fun invUnimodular (u : IntMat.t) : IntMat.t =
    let val n = IntMat.rows u in
      if n = 0 then IntMat.zero (0, 0)
      else
        case RatMat.invOpt (RatMat.fromIntMat u) of
          NONE => MathError.raiseError (MathError.Singular, "Bnr.invUnimodular",
                    "matrix is not invertible")
        | SOME invR =>
            let val (numM, den) = RatMat.clearDenom invR in
              if den = oneI then numM
              else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numM, i, j), den))
            end
    end

  fun solveUpperHnf (h : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    let
      val m = IntMat.rows h
      val n = IntMat.cols h
    in
      if m <> n orelse Vector.length rhs <> m then NONE
      else
        let
          val y = Array.array (m, zeroI)
          fun back i =
            if i < 0 then SOME (Array.vector y)
            else
              let
                fun sumRight (j, acc) =
                  if j >= m then acc
                  else sumRight (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (h, i, j), Array.sub (y, j))))
                val rem = IntInf.- (Vector.sub (rhs, i), sumRight (i + 1, zeroI))
                val diag = IntMat.sub (h, i, i)
              in
                if diag = zeroI then
                  if rem = zeroI then (Array.update (y, i, zeroI); back (i - 1))
                  else NONE
                else
                  let val (q, r) = IntInf.quotRem (rem, diag) in
                    if r <> zeroI then NONE
                    else (Array.update (y, i, q); back (i - 1))
                  end
              end
        in
          back (m - 1)
        end
    end

  fun prepareIntSolver (mMat : IntMat.t) : IntInf.int vector -> IntInf.int vector option =
    let
      val m = IntMat.rows mMat
      val c = IntMat.cols mMat
    in
      if m = 0 then (fn _ => SOME (Vector.tabulate (c, fn _ => zeroI)))
      else if c < m then (fn _ => NONE)
      else
        let
          val {h, u} = IntMat.colHnfWithTransform mMat
          val kRank = c - m
          val hSq = IntMat.tabulate (m, m, fn (i, j) => IntMat.sub (h, i, kRank + j))
          val kCols =
            if kRank = 0 then Array.array (0, Vector.fromList [])
            else
              let
                val kerRaw = IntMat.tabulate (c, kRank, fn (i, j) => IntMat.sub (u, i, j))
                val kerRed =
                  if kRank <= 1 then kerRaw
                  else IntMat.mul (kerRaw, lllCols {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100),
                                                    removeDeps = false} kerRaw)
              in
                Array.tabulate (kRank, fn j => Vector.tabulate (c, fn i => IntMat.sub (kerRed, i, j)))
              end
          fun dotV (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int =
            let
              fun go (i, acc) =
                if i >= c then acc
                else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (a, i), Vector.sub (b, i))))
            in
              go (0, zeroI)
            end
        in
          fn (rhs : IntInf.int vector) =>
            case solveUpperHnf (hSq, rhs) of
              NONE => NONE
            | SOME y =>
                let
                  val x0 = Array.tabulate (c, fn i =>
                    let
                      fun dot (j, acc) =
                        if j >= m then acc
                        else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (u, i, kRank + j),
                                                                  Vector.sub (y, j))))
                    in
                      dot (0, zeroI)
                    end)
                in
                  if kRank = 0 then SOME (Array.vector x0)
                  else
                    let
                      fun pass j =
                        if j < 0 then ()
                        else
                          let
                            val kj = Array.sub (kCols, j)
                            val nn = dotV (kj, kj)
                          in
                            if nn > zeroI then
                              let
                                val xCur = Array.vector x0
                                val dp = dotV (xCur, kj)
                                val twoDp = IntInf.* (twoI, dp)
                                val q =
                                  if IntInf.>= (twoDp, zeroI) then
                                    IntInf.quot (IntInf.+ (twoDp, nn), IntInf.* (twoI, nn))
                                  else
                                    IntInf.~ (IntInf.quot (IntInf.+ (IntInf.~ twoDp, nn), IntInf.* (twoI, nn)))
                              in
                                if q <> zeroI then
                                  let
                                    fun subI i =
                                      if i >= c then ()
                                      else (Array.update (x0, i, IntInf.- (Array.sub (x0, i),
                                              IntInf.* (q, Vector.sub (kj, i))));
                                            subI (i + 1))
                                  in
                                    subI 0
                                  end
                                else ()
                              end
                            else ();
                            pass (j - 1)
                          end
                      val () = (pass (kRank - 1); pass (kRank - 1))
                    in
                      SOME (Array.vector x0)
                    end
                end
        end
    end

  fun solveIntSystem (mMat : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    prepareIntSolver mMat rhs

  fun hnfModDiag (rows : IntInf.int vector list, cyc : IntInf.int list) : AbelianGroup.subgroup =
    let
      val r = List.length cyc
    in
      if r = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
      else
        let
          val diagRows = List.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => if i = j then List.nth (cyc, i) else zeroI))
          val allMat = IntMat.fromRows (Vector.fromList (rows @ diagRows))
          val h = IntMat.hnf allMat
          val hRows = Vector.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => IntMat.sub (h, i, j)))
          fun prodDiag (i, acc) =
            if i >= r then acc
            else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (h, i, i)))
        in
          {index = SOME (prodDiag (0, oneI)), hnfRows = hRows}
        end
    end

  fun trivialSubgroup (g : AbelianGroup.t) : AbelianGroup.subgroup =
    let
      val cyc = AbelianGroup.invariants g
      val ord = AbelianGroup.order g
      val r = List.length cyc
    in
      {
        index = SOME ord,
        hnfRows = Vector.tabulate (r, fn i =>
          Vector.tabulate (r, fn j => if i = j then List.nth (cyc, i) else zeroI))
      }
    end

  fun wholeSubgroup (g : AbelianGroup.t) : AbelianGroup.subgroup =
    let val r = List.length (AbelianGroup.invariants g) in
      {
        index = SOME oneI,
        hnfRows = Vector.tabulate (r, fn i =>
          Vector.tabulate (r, fn j => if i = j then oneI else zeroI))
      }
    end

  fun normalizeSubgroup (oper : string, g : AbelianGroup.t, sub : AbelianGroup.subgroup)
        : AbelianGroup.subgroup * IntMat.t =
    let
      val cyc = AbelianGroup.invariants g
      val r = List.length cyc
      val rows = #hnfRows sub
    in
      if Vector.length rows <> r then
        MathError.raiseError (MathError.DimensionMismatch, oper,
          "subgroup rank does not match ray class group rank")
      else
        let
          val () = Vector.app (fn row =>
            if Vector.length row <> r then
              MathError.raiseError (MathError.DimensionMismatch, oper,
                "subgroup row dimension does not match ray class group rank")
            else ()) rows
        in
          if r = 0 then ({index = SOME oneI, hnfRows = Vector.fromList []}, IntMat.zero (0, 0))
          else
            let
              val rowList = Vector.foldr (op ::) [] rows
              val normSub = hnfModDiag (rowList, cyc)
              val hCol = IntMat.colHnf (IntMat.fromCols (#hnfRows normSub))
            in
              (normSub, hCol)
            end
        end
    end

  fun checkSubgroup (oper : string, g : AbelianGroup.t, sub : AbelianGroup.subgroup) : IntMat.t =
    #2 (normalizeSubgroup (oper, g, sub))

  fun checkChar (oper : string, g : AbelianGroup.t, chi : ray_char) : unit =
    let
      val cyc = AbelianGroup.invariants g
    in
      if List.length chi <> List.length cyc then
        MathError.raiseError (MathError.DimensionMismatch, oper,
          "character length does not match ray class group rank")
      else ()
    end

  fun isInSubgroup (hMat : IntMat.t, coords : IntInf.int vector) : bool =
    if IntMat.rows hMat = 0 then true
    else Option.isSome (solveUpperHnf (hMat, coords))

  (* ---- Ray class group construction: init, bnf, modulus, group ---- *)

  fun computeGensFromData (k : Nf.t, fIdl : Ideal.t, bid : Ideal.bid,
                           clGensCop : (IntInf.int * Ideal.t) list,
                           clRelLogs : IntInf.int list list,
                           uInv : IntMat.t, keptRows : int vector) : Ideal.t list =
    let
      val sLen = List.length clGensCop
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val bidGens = Ideal.bidGens bid
      val tLen = List.length bidCyc
      val clCopVec = Vector.fromList clGensCop
      val bidGenVec = Vector.fromList bidGens
      val bidCycVec = Vector.fromList bidCyc
      val clRelVec = Vector.fromList (List.map Vector.fromList clRelLogs)
      val ok = Ideal.fromInt (k, oneI)
      val fNormVal = Rational.num (Ideal.norm (k, fIdl))
      val fFacs = if fNormVal = oneI then [] else Ideal.factor (k, fIdl)
      val (r1, _) = Nf.sign k
      val bidGenSigns = Vector.map (fn gj => Nf.eltSign (k, gj)) bidGenVec
      fun shrinkModM (x : Nf.elt) : Nf.elt =
        if fNormVal = oneI then x
        else
          let val (hnfF, _) = Ideal.toMatrix fIdl in
            Nf.eltReduce (k, x, hnfF)
          end
      fun powModM (base : Nf.elt, exp : IntInf.int) : Nf.elt =
        let
          fun loop (b, p, rAcc) =
            if p <= zeroI then rAcc
            else
              let
                val rNext = if IntInf.andb (p, oneI) <> zeroI then
                  shrinkModM (Nf.eltMul (k, rAcc, b))
                else rAcc
                val pHalf = IntInf.~>> (p, 0w1)
              in
                if pHalf <= zeroI then rNext
                else loop (shrinkModM (Nf.eltMul (k, b, b)), pHalf, rNext)
              end
        in
          loop (shrinkModM base, exp, Nf.one k)
        end
    in
      List.tabulate (Vector.length keptRows, fn idx =>
        let
          val rowIdx = Vector.sub (keptRows, idx)
          val rqVec = Vector.tabulate (sLen, fn i =>
            let
              val (di, _) = Vector.sub (clCopVec, i)
              val u = IntMat.sub (uInv, i, rowIdx)
              val rem = IntInf.mod (u, di)
            in
              (rem, IntInf.quot (IntInf.- (u, rem), di))
            end)
          fun mulCl (i, acc) =
            if i >= sLen then acc
            else
              let
                val e = #1 (Vector.sub (rqVec, i))
                val (_, gCop) = Vector.sub (clCopVec, i)
              in
                if e = zeroI then mulCl (i + 1, acc)
                else mulCl (i + 1, Ideal.mul (k, acc, Ideal.pow (k, gCop, e)))
              end
          val clPart = mulCl (0, ok)
          val signAcc = Array.array (r1, 1)
          fun mulBid (j, acc) =
            if j >= tLen then acc
            else
              let
                val bj = Vector.sub (bidCycVec, j)
                val gj = Vector.sub (bidGenVec, j)
                fun addExtra (i, s) =
                  if i >= sLen then s
                  else
                    let val q = #2 (Vector.sub (rqVec, i)) in
                      addExtra (i + 1, IntInf.+ (s, IntInf.* (q, Vector.sub (Vector.sub (clRelVec, i), j))))
                    end
                val rawE = IntInf.+ (IntMat.sub (uInv, sLen + j, rowIdx), addExtra (0, zeroI))
                val e = IntInf.mod (rawE, bj)
              in
                if e = zeroI then mulBid (j + 1, acc)
                else
                  let
                    val () =
                      if IntInf.andb (e, oneI) <> zeroI then
                        let
                          val sGj = Vector.sub (bidGenSigns, j)
                          fun updS i =
                            if i >= r1 then ()
                            else (Array.update (signAcc, i, Array.sub (signAcc, i) * Vector.sub (sGj, i));
                                  updS (i + 1))
                        in
                          updS 0
                        end
                      else ()
                  in
                    mulBid (j + 1, shrinkModM (Nf.eltMul (k, acc, powModM (gj, e))))
                  end
              end
          val eltPart0 = mulBid (0, Nf.one k)
          val eltPart =
            if r1 = 0 then eltPart0
            else
              let
                val curSigns = Nf.eltSign (k, eltPart0)
                val needFix =
                  let
                    fun chk i =
                      if i >= r1 then false
                      else if Vector.sub (curSigns, i) <> Array.sub (signAcc, i) then true
                      else chk (i + 1)
                  in
                    chk 0
                  end
              in
                if not needFix then eltPart0
                else
                  let
                    val fCongs = List.map (fn (pr, e) => (pr, e, eltPart0)) fFacs
                    val tgt = Array.vector signAcc
                  in
                    Ideal.chinese (k, fCongs, SOME tgt)
                  end
              end
        in
          Ideal.mul (k, clPart, Ideal.hnf (k, [eltPart]))
        end)
    end

  fun init (baseBnf : Bnf.t, modl as (fIdl, archMask) : Ideal.modulus, computeGens : bool) : t =
    let
      val k = Bnf.nf baseBnf
      val (r1, _) = Nf.sign k
      val (hF, denF) = Ideal.toMatrix fIdl
      val () =
        if IntMat.rows hF <> Nf.degree k orelse IntMat.cols hF <> Nf.degree k then
          MathError.raiseError (MathError.DimensionMismatch, "Bnr.init",
            "modulus ideal degree does not match base field")
        else if isZeroIdl fIdl orelse denF <> oneI then
          MathError.raiseError (MathError.Domain, "Bnr.init",
            "modulus ideal must be nonzero and integral")
        else if Vector.length archMask <> r1 then
          MathError.raiseError (MathError.DimensionMismatch, "Bnr.init",
            "archMask length must equal r1")
        else ()
      val fFacs = if isIntegralOneIdl fIdl then [] else Ideal.factor (k, fIdl)
      val {group = clGrp, gens = clGens} = Bnf.classGroup baseBnf
      val clCyc = AbelianGroup.invariants clGrp
      val fNormOne = List.null fFacs
      val clGensCop = ListPair.map (fn (di, gi) =>
        if fNormOne then (di, gi)
        else
          let
            val cop = Ideal.coprime (k, gi, fIdl)
            val gCop = Ideal.mul (k, Ideal.hnf (k, [cop]), gi)
          in
            (di, gCop)
          end) (clCyc, clGens)
      val bid = Ideal.star (k, modl)
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val sLen = List.length clGensCop
      val tLen = List.length bidCyc
      val dim = sLen + tLen
      val allUnits = #2 (Bnf.torsionUnit baseBnf) :: Bnf.fundUnits baseBnf
    in
      if dim = 0 then
        {
          bnf = baseBnf, k = k, modl = modl, bid = bid,
          group = AbelianGroup.fromInvariants (0, []),
          clGensCop = [], clAlphas = Vector.fromList [],
          allUnits = allUnits,
          snfU = IntMat.identity 0, uInvRef = ref (SOME (IntMat.identity 0)),
          keptRows = Vector.fromList [],
          relMat = IntMat.zero (0, 0),
          relSolver = ref NONE,
          gensRef = ref (if computeGens then SOME [] else NONE),
          fFacs = fFacs
        }
      else
        let
          val uLogs = List.map (fn u => Ideal.log (k, u, bid)) allUnits
          val clRelPairs = List.map (fn (di, gCop) =>
            let
              val gPow = Ideal.pow (k, gCop, di)
              val alpha = Option.valOf (#generator (Bnf.isPrincipal (baseBnf, gPow)))
            in
              (alpha, Ideal.log (k, alpha, bid))
            end) clGensCop
          val clAlphas = Vector.fromList (List.map #1 clRelPairs)
          val clRelLogs = List.map #2 clRelPairs
          val nU = List.length uLogs
          val nCols = dim + nU
          val relMat = IntMat.tabulate (dim, nCols, fn (r, c) =>
            if c < sLen then
              if r = c then #1 (List.nth (clGensCop, c))
              else if r >= sLen then IntInf.~ (List.nth (List.nth (clRelLogs, c), r - sLen))
              else zeroI
            else if c < dim then
              if r = c then List.nth (bidCyc, c - sLen) else zeroI
            else
              let val uIdx = c - dim in
                if r >= sLen then List.nth (List.nth (uLogs, uIdx), r - sLen) else zeroI
              end)
          val hFull = IntMat.colHnf relMat
          val hCols = IntMat.cols hFull
          val hSq = IntMat.tabulate (dim, dim, fn (r, c) => IntMat.sub (hFull, r, hCols - dim + c))
          val {u = snfU, d = snfDiag, ...} = IntMat.snfWithTransforms hSq
          val keptList =
            let
              fun collect (i, acc) =
                if i >= dim then List.rev acc
                else if IntInf.> (Vector.sub (snfDiag, i), oneI) then collect (i + 1, i :: acc)
                else collect (i + 1, acc)
            in
              collect (0, [])
            end
          val keptRows = Vector.fromList keptList
          val cycList = List.map (fn idx => Vector.sub (snfDiag, idx)) keptList
          val grp = AbelianGroup.fromInvariants (0, cycList)
          val (uInvOpt, gensOpt) =
            if not computeGens then (NONE, NONE)
            else
              let
                val uInv = invUnimodular snfU
                val gs = computeGensFromData (k, fIdl, bid, clGensCop, clRelLogs, uInv, keptRows)
              in
                (SOME uInv, SOME gs)
              end
        in
          {
            bnf = baseBnf, k = k, modl = modl, bid = bid,
            group = grp,
            clGensCop = clGensCop, clAlphas = clAlphas,
            allUnits = allUnits,
            snfU = snfU, uInvRef = ref uInvOpt,
            keptRows = keptRows,
            relMat = relMat,
            relSolver = ref NONE,
            gensRef = ref gensOpt,
            fFacs = fFacs
          }
        end
    end

  fun bnf (r : t) : Bnf.t = #bnf r
  fun modulus (r : t) : Ideal.modulus = #modl r
  fun group (r : t) : AbelianGroup.t = #group r

  fun ensureGens (r : t) : Ideal.t list =
    case !(#gensRef r) of
      SOME gs => gs
    | NONE =>
        let
          val uInv =
            case !(#uInvRef r) of
              SOME u => u
            | NONE =>
                let val u = invUnimodular (#snfU r) in
                  #uInvRef r := SOME u;
                  u
                end
          val k = #k r
          val bid = #bid r
          val clRelLogs = List.tabulate (Vector.length (#clAlphas r), fn i =>
            Ideal.log (k, Vector.sub (#clAlphas r, i), bid))
          val gs = computeGensFromData (k, #1 (#modl r), bid, #clGensCop r, clRelLogs, uInv, #keptRows r)
        in
          #gensRef r := SOME gs;
          gs
        end

  (* ---- classNo and classNoList ---- *)

  fun cokerOrderWithBid (k : Nf.t, hCl : IntInf.int, allUnits : Nf.elt list, bid : Ideal.bid) : IntInf.int =
    let
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val tLen = List.length bidCyc
    in
      if tLen = 0 then hCl
      else
        let
          val uLogs = List.map (fn u => Ideal.log (k, u, bid)) allUnits
          val nU = List.length uLogs
          val mat = IntMat.tabulate (tLen, nU + tLen, fn (row, col) =>
            if col < nU then List.nth (List.nth (uLogs, col), row)
            else if col - nU = row then List.nth (bidCyc, row)
            else zeroI)
          val hMat = IntMat.colHnf mat
          fun prodDiag (i, acc) =
            if i >= tLen then acc
            else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (hMat, i, i)))
        in
          IntInf.* (hCl, prodDiag (0, oneI))
        end
    end

  fun classNo (baseBnf : Bnf.t, modl as (fIdl, archMask) : Ideal.modulus,
               subOpt : AbelianGroup.subgroup option) : IntInf.int =
    case subOpt of
      NONE =>
        let
          val k = Bnf.nf baseBnf
          val {group = clGrp, ...} = Bnf.classGroup baseBnf
          val hCl = AbelianGroup.order clGrp
          val bid = Ideal.star (k, modl)
          val allUnits = #2 (Bnf.torsionUnit baseBnf) :: Bnf.fundUnits baseBnf
        in
          cokerOrderWithBid (k, hCl, allUnits, bid)
        end
    | SOME sub =>
        let
          val r = init (baseBnf, modl, false)
          val (normSub, _) = normalizeSubgroup ("Bnr.classNo", #group r, sub)
          val _ = (fIdl, archMask)
        in
          subIndex normSub
        end

  fun classNoList (baseBnf : Bnf.t, idealsWithBid : (Ideal.t * Ideal.bid) list vector)
        : IntInf.int list vector =
    let
      val k = Bnf.nf baseBnf
      val {group = clGrp, ...} = Bnf.classGroup baseBnf
      val hCl = AbelianGroup.order clGrp
      val allUnits = #2 (Bnf.torsionUnit baseBnf) :: Bnf.fundUnits baseBnf
    in
      Vector.map (List.map (fn (_, bid) => cokerOrderWithBid (k, hCl, allUnits, bid))) idealsWithBid
    end

  (* ---- Coordinate mapping & isPrincipal ---- *)

  fun coordsFromVector (r : t, v : IntInf.int vector) : IntInf.int list =
    let
      val keptRows = #keptRows r
      val kRank = Vector.length keptRows
    in
      if kRank = 0 then []
      else
        let
          val cyc = AbelianGroup.invariants (#group r)
          val snfU = #snfU r
          val dim = Vector.length v
        in
          List.tabulate (kRank, fn i =>
            let
              val row = Vector.sub (keptRows, i)
              val modM = List.nth (cyc, i)
              fun dot (j, acc) =
                if j >= dim then IntInf.mod (acc, modM)
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (snfU, row, j),
                                                          Vector.sub (v, j))))
            in
              dot (0, zeroI)
            end)
        end
    end

  fun coordsOfPrincipalElt (r : t, alpha : Nf.elt) : IntInf.int list =
    let
      val sLen = List.length (#clGensCop r)
      val bLog = Ideal.log (#k r, alpha, #bid r)
      val v = Vector.fromList (List.tabulate (sLen, fn _ => zeroI) @ bLog)
    in
      coordsFromVector (r, v)
    end

  fun isPrincipal (r : t, idl : Ideal.t) : {coords : IntInf.int list, generator : Nf.elt option} =
    let
      val k = #k r
      val (hIdl, _) = Ideal.toMatrix idl
      val () =
        if IntMat.rows hIdl <> Nf.degree k orelse IntMat.cols hIdl <> Nf.degree k then
          MathError.raiseError (MathError.DimensionMismatch, "Bnr.isPrincipal",
            "ideal degree does not match base field")
        else if isZeroIdl idl then
          MathError.raiseError (MathError.Domain, "Bnr.isPrincipal", "ideal cannot be zero")
        else ()
      val () = List.app (fn (pr, _) =>
        if Ideal.valAt (k, idl, pr) <> 0 then
          MathError.raiseError (MathError.Domain, "Bnr.isPrincipal",
            "ideal is not coprime to ray modulus")
        else ()) (#fFacs r)
      val baseB = #bnf r
      val {classCoords = cs, ...} = Bnf.isPrincipal (baseB, idl)
      val clGensCop = #clGensCop r
      val jIdl = ListPair.foldl (fn ((_, gCop), ei, acc) =>
        if ei = zeroI then acc
        else Ideal.mul (k, acc, Ideal.pow (k, gCop, IntInf.~ ei))) idl (clGensCop, cs)
      val beta =
        case #generator (Bnf.isPrincipal (baseB, jIdl)) of
          SOME a => a
        | NONE => MathError.raiseError (MathError.Singular, "Bnr.isPrincipal",
                    "adjusted ideal failed to be principal")
      val bLog = Ideal.log (k, beta, #bid r)
      val v = Vector.fromList (cs @ bLog)
      val coords = coordsFromVector (r, v)
      val allZero = List.all (fn c => c = zeroI) coords
    in
      if not allZero then {coords = coords, generator = NONE}
      else if IntMat.rows (#relMat r) = 0 then
        {coords = coords, generator = SOME beta}
      else
        let
          val solver =
            case !(#relSolver r) of
              SOME s => s
            | NONE =>
                let val s = prepareIntSolver (#relMat r) in
                  #relSolver r := SOME s;
                  s
                end
          val xSol =
            case solver v of
              SOME x => x
            | NONE => MathError.raiseError (MathError.Singular, "Bnr.isPrincipal",
                        "trivial ray class failed to solve relation system")
          val sLen = List.length clGensCop
          val tLen = List.length (AbelianGroup.invariants (Ideal.bidGroup (#bid r)))
          val clAlphas = #clAlphas r
          val g0 =
            let
              fun mulCl (i, acc) =
                if i >= sLen then acc
                else
                  let val qi = Vector.sub (xSol, i) in
                    if qi = zeroI then mulCl (i + 1, acc)
                    else mulCl (i + 1, Nf.eltMul (k, acc, Nf.eltPow (k, Vector.sub (clAlphas, i), qi)))
                  end
            in
              mulCl (0, beta)
            end
          val unitStart = sLen + tLen
          val unitVec = Vector.fromList (#allUnits r)
          val gFinal =
            let
              fun mulU (l, acc) =
                if l >= Vector.length unitVec then acc
                else
                  let val zl = Vector.sub (xSol, unitStart + l) in
                    if zl = zeroI then mulU (l + 1, acc)
                    else mulU (l + 1, Nf.eltMul (k, acc,
                           Nf.eltPow (k, Vector.sub (unitVec, l), IntInf.~ zl)))
                  end
            in
              mulU (0, g0)
            end
        in
          {coords = coords, generator = SOME gFinal}
        end
    end

  (* ---- Conductors and discriminants ---- *)

  fun localKernelGensForPrimeStep (r : t, pr : Nf.prime_ideal, eFull : int, eStep : int)
        : Nf.elt list =
    let
      val k = #k r
      val (r1, _) = Nf.sign k
      val (_, archMask) = #modl r
      val hasArch = Vector.exists (fn b => b) archMask
      val archPos = if hasArch then SOME (Vector.tabulate (r1, fn i =>
        if Vector.sub (archMask, i) then 1 else 0)) else NONE
      val otherCongs = List.mapPartial (fn (pr2, e2) =>
        if samePrime (k, pr2, pr) then NONE else SOME (pr2, e2, Nf.one k)) (#fFacs r)
      fun liftGen (g : Nf.elt) : Nf.elt =
        if List.null otherCongs andalso not hasArch then g
        else Ideal.chinese (k, (pr, eFull, g) :: otherCongs, archPos)
    in
      if eStep = 0 then
        let
          val falseArch = Vector.tabulate (r1, fn _ => false)
          val bidPr = Ideal.star (k, (Ideal.fromPrime (k, pr), falseArch))
          val gs = Ideal.bidGens bidPr
        in
          List.map liftGen gs
        end
      else
        let
          val n = Nf.degree k
          val prPow = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt eStep)
          val (hMat, _) = Ideal.toMatrix prPow
          val oneK = Nf.one k
          val raw = List.tabulate (n, fn j =>
            let
              val colElt = Nf.fromCoords (Vector.tabulate (n, fn i =>
                Rational.fromIntInf (IntMat.sub (hMat, i, j))))
            in
              liftGen (Nf.eltAdd (k, oneK, colElt))
            end)
        in
          raw
        end
    end

  fun archSignGen (r : t, placeIdx : int) : Nf.elt =
    let
      val k = #k r
      val (r1, _) = Nf.sign k
      val (_, archMask) = #modl r
      val congs = List.map (fn (pr, e) => (pr, e, Nf.one k)) (#fFacs r)
      val signs = Vector.tabulate (r1, fn i =>
        if i = placeIdx then ~1
        else if Vector.sub (archMask, i) then 1
        else 0)
    in
      Ideal.chinese (k, congs, SOME signs)
    end

  fun conductorByPred (r : t, inKer : IntInf.int list -> bool) : Ideal.modulus =
    let
      val k = #k r
      val (r1, _) = Nf.sign k
      val (_, archMask) = #modl r
      val minPrimes = List.map (fn (pr, eFull) =>
        let
          fun stepDown (eTry : int) : int =
            if eTry < 0 then 0
            else
              let
                val gens = localKernelGensForPrimeStep (r, pr, eFull, eTry)
                val allIn = List.all (fn g => inKer (coordsOfPrincipalElt (r, g))) gens
              in
                if allIn then stepDown (eTry - 1) else eTry + 1
              end
        in
          (pr, stepDown (eFull - 1))
        end) (#fFacs r)
      val f0 = List.foldl (fn ((pr, e), acc) =>
        if e <= 0 then acc
        else Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)))
        (Ideal.fromInt (k, oneI)) minPrimes
      val arch0 = Vector.tabulate (r1, fn i =>
        if not (Vector.sub (archMask, i)) then false
        else
          let val sElt = archSignGen (r, i) in
            not (inKer (coordsOfPrincipalElt (r, sElt)))
          end)
    in
      (f0, arch0)
    end

  fun conductor (r : t, subOpt : AbelianGroup.subgroup option) : Ideal.modulus =
    case subOpt of
      NONE =>
        conductorByPred (r, fn coords => List.all (fn c => c = zeroI) coords)
    | SOME sub =>
        let val hMat = checkSubgroup ("Bnr.conductor", #group r, sub) in
          conductorByPred (r, fn coords => isInSubgroup (hMat, Vector.fromList coords))
        end

  fun conductorOfChar (r : t, chi : ray_char) : Ideal.modulus =
    let
      val g = #group r
      val () = checkChar ("Bnr.conductorOfChar", g, chi)
    in
      conductorByPred (r, fn coords =>
        Rational.isZero (AbelianGroup.charEvalRational (g, chi, coords)))
    end

  fun isConductor (r : t, subOpt : AbelianGroup.subgroup option) : bool =
    let
      val inKer =
        case subOpt of
          NONE => (fn coords => List.all (fn c => c = zeroI) coords)
        | SOME sub =>
            let val hMat = checkSubgroup ("Bnr.isConductor", #group r, sub) in
              fn coords => isInSubgroup (hMat, Vector.fromList coords)
            end
      val (_, archMask) = #modl r
      val (r1, _) = Nf.sign (#k r)
      val primesOk = List.all (fn (pr, eFull) =>
        let val gens = localKernelGensForPrimeStep (r, pr, eFull, eFull - 1) in
          not (List.all (fn g => inKer (coordsOfPrincipalElt (r, g))) gens)
        end) (#fFacs r)
    in
      if not primesOk then false
      else
        let
          fun chkArch i =
            if i >= r1 then true
            else if not (Vector.sub (archMask, i)) then chkArch (i + 1)
            else
              let val sElt = archSignGen (r, i) in
                not (inKer (coordsOfPrincipalElt (r, sElt))) andalso chkArch (i + 1)
              end
        in
          chkArch 0
        end
    end

  fun disc (r : t, subOpt : AbelianGroup.subgroup option)
        : {degree : IntInf.int, r1 : int, absDisc : IntInf.int} =
    let
      val k = #k r
      val grp = #group r
      val cyc = AbelianGroup.invariants grp
      val sub =
        case subOpt of
          NONE => trivialSubgroup grp
        | SOME s => #1 (normalizeSubgroup ("Bnr.disc", grp, s))
      val (f0, arch0) = conductor (r, SOME sub)
      val degRel = subIndex sub
      val degK = Nf.degree k
      val degree = IntInf.* (IntInf.fromInt degK, degRel)
      val unramReal = Vector.foldl (fn (b, acc) => if b then acc else acc + 1) 0 arch0
      val r1Inf = IntInf.* (degRel, IntInf.fromInt unramReal)
      val maxIntInf = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
      val () =
        if IntInf.> (r1Inf, maxIntInf) orelse IntInf.> (degRel, IntInf.fromInt 1000000) then
          MathError.raiseError (MathError.Budget, "Bnr.disc",
            "class field degree exceeds discriminant computation budget")
        else ()
      val r1Out = IntInf.toInt r1Inf
      val r2Inf = IntInf.quot (IntInf.- (degree, r1Inf), twoI)
      val f0Facs = if isIntegralOneIdl f0 then [] else Ideal.factor (k, f0)
      val dRelNorm = List.foldl (fn ((pr, e0), accN) =>
        let
          val eFull =
            case List.find (fn (pr2, _) => samePrime (k, pr2, pr)) (#fFacs r) of
              SOME (_, ef) => ef
            | NONE => e0
          fun loopStep (eStep : int, curSub : AbelianGroup.subgroup, vSum : IntInf.int) : IntInf.int =
            if eStep < 0 then vSum
            else
              let
                val gens = localKernelGensForPrimeStep (r, pr, eFull, eStep)
                val genVecs = List.map (fn g => Vector.fromList (coordsOfPrincipalElt (r, g))) gens
                val existing = Vector.foldr (op ::) [] (#hnfRows curSub)
                val nextSub = hnfModDiag (genVecs @ existing, cyc)
                val term = IntInf.- (degRel, subIndex nextSub)
              in
                loopStep (eStep - 1, nextSub, IntInf.+ (vSum, term))
              end
          val vPr = loopStep (e0 - 1, sub, zeroI)
          val () =
            if IntInf.> (vPr, IntInf.fromInt 1000000) then
              MathError.raiseError (MathError.Budget, "Bnr.disc",
                "relative discriminant exponent exceeds budget")
            else ()
          val nPr = powInf (#p pr, #f pr)
        in
          IntInf.* (accN, powInf (nPr, IntInf.toInt vPr))
        end) oneI f0Facs
      val dKAbs = IntInf.abs (Nf.fieldDisc k)
      val absD = IntInf.* (powInf (dKAbs, IntInf.toInt degRel), dRelNorm)
      val signedD = if IntInf.mod (r2Inf, twoI) = oneI then IntInf.~ absD else absD
    in
      {degree = degree, r1 = r1Out, absDisc = signedD}
    end

  fun allBoolMasks (r1 : int) : bool vector list =
    if r1 = 0 then [Vector.fromList []]
    else
      let
        val sub = allBoolMasks (r1 - 1)
      in
        List.map (fn v => Vector.fromList (false :: Vector.foldr (op ::) [] v)) sub @
        List.map (fn v => Vector.fromList (true :: Vector.foldr (op ::) [] v)) sub
      end

  fun discList (baseBnf : Bnf.t, bound : int, archMaskOpt : bool vector option)
        : {modulus : Ideal.modulus, degree : IntInf.int, absDisc : IntInf.int} list =
    let
      val k = Bnf.nf baseBnf
      val (r1, _) = Nf.sign k
      val () =
        if bound < 0 then
          MathError.raiseError (MathError.Domain, "Bnr.discList", "norm bound must be >= 0")
        else ()
      val masks =
        case archMaskOpt of
          NONE =>
            if r1 > 16 then
              MathError.raiseError (MathError.Budget, "Bnr.discList",
                "r1 > 16 requires explicit archMask to avoid exponential blowup")
            else allBoolMasks r1
        | SOME m =>
            if Vector.length m <> r1 then
              MathError.raiseError (MathError.DimensionMismatch, "Bnr.discList",
                "archMask length must equal r1")
            else [m]
    in
      if bound = 0 then []
      else
        let
          val buckets = Ideal.list (k, bound)
        in
          Vector.foldr (fn (idls, acc) =>
            List.foldr (fn (fIdl, acc2) =>
              List.foldr (fn (arch, acc3) =>
                let
                  val m = (fIdl, arch)
                  val r = init (baseBnf, m, false)
                in
                  if isConductor (r, NONE) then
                    let val {degree, absDisc, ...} = disc (r, NONE) in
                      {modulus = m, degree = degree, absDisc = absDisc} :: acc3
                    end
                  else acc3
                end) acc2 masks) acc idls) [] buckets
        end
    end

  (* ---- Characters: charList ---- *)

  fun solveCongruenceModM (aMat : IntMat.t, rhs : IntInf.int vector, mMod : IntInf.int)
        : (IntInf.int vector * IntMat.t) option =
    (* Solve aMat * x = rhs (mod mMod) returning (particular, kernelBasisModMCols) *)
    let
      val nRows = IntMat.rows aMat
      val nCols = IntMat.cols aMat
    in
      if nRows = 0 then SOME (Vector.tabulate (nCols, fn _ => zeroI), IntMat.identity nCols)
      else
        let
          val extMat = IntMat.tabulate (nRows, nCols + nRows, fn (i, j) =>
            if j < nCols then IntInf.mod (IntMat.sub (aMat, i, j), mMod)
            else if j - nCols = i then mMod
            else zeroI)
          val {h, u} = IntMat.colHnfWithTransform extMat
          val kRank = nCols
          val hSq = IntMat.tabulate (nRows, nRows, fn (i, j) => IntMat.sub (h, i, kRank + j))
        in
          case solveUpperHnf (hSq, rhs) of
            NONE => NONE
          | SOME y =>
              let
                val x0 = Vector.tabulate (nCols, fn i =>
                  let
                    fun dot (j, acc) =
                      if j >= nRows then IntInf.mod (acc, mMod)
                      else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (u, i, kRank + j),
                                                                Vector.sub (y, j))))
                  in
                    dot (0, zeroI)
                  end)
                val kerRaw = IntMat.tabulate (nCols, kRank, fn (i, j) => IntMat.sub (u, i, j))
                val kerHnf = colHnfModId (kerRaw, mMod)
              in
                SOME (x0, kerHnf)
              end
        end
    end

  fun charList (r : t, subgroup : AbelianGroup.subgroup,
                valsOpt : (Nf.elt * Rational.t) list option) : ray_char list =
    let
      val g = #group r
      val cyc = AbelianGroup.invariants g
      val kRank = List.length cyc
      val (normSub, hMat) = normalizeSubgroup ("Bnr.charList", g, subgroup)
      val k = #k r
      val () =
        if IntInf.> (subIndex normSub, IntInf.fromInt 200000) then
          MathError.raiseError (MathError.Budget, "Bnr.charList",
            "character group order exceeds enumeration budget")
        else ()
      fun checkValElt (elt : Nf.elt) : unit =
        let
          val cs = Nf.toCoords elt
        in
          if Vector.length cs <> Nf.degree k then
            MathError.raiseError (MathError.DimensionMismatch, "Bnr.charList",
              "element degree does not match base field")
          else if Vector.all Rational.isZero cs then
            MathError.raiseError (MathError.Domain, "Bnr.charList",
              "element cannot be zero")
          else
            List.app (fn (pr, _) =>
              if Nf.eltVal (k, elt, pr) <> SOME 0 then
                MathError.raiseError (MathError.Domain, "Bnr.charList",
                  "element is not coprime to modulus")
              else ()) (#fFacs r)
        end
    in
      if kRank = 0 then
        let
          val okVals =
            case valsOpt of
              NONE => true
            | SOME pairs =>
                List.all (fn (elt, q) => (checkValElt elt; Rational.isInt q)) pairs
        in
          if okVals then [[]] else []
        end
      else
        let
          val cycVec = Vector.fromList cyc
          val d0 = Vector.sub (cycVec, kRank - 1)
          val dInv = Vector.tabulate (kRank, fn i => IntInf.quot (d0, Vector.sub (cycVec, i)))
          val aMat = IntMat.tabulate (kRank, kRank, fn (i, j) =>
            IntInf.* (IntMat.sub (hMat, j, i), Vector.sub (dInv, j)))
          val extraEqsOpt =
            case valsOpt of
              NONE => SOME []
            | SOME pairs =>
                let
                  fun collect ([], acc) = SOME (List.rev acc)
                    | collect ((elt, q) :: rest, acc) =
                        let
                          val () = checkValElt elt
                          val coords = coordsOfPrincipalElt (r, elt)
                          val qFrac = Rational.- (q, Rational.fromIntInf (Rational.floor q))
                          val d0q = Rational.* (Rational.fromIntInf d0, qFrac)
                        in
                          if not (Rational.isInt d0q) then NONE
                          else
                            let
                              val row = Vector.tabulate (kRank, fn j =>
                                IntInf.* (List.nth (coords, j), Vector.sub (dInv, j)))
                              val rVal = IntInf.mod (Rational.num d0q, d0)
                            in
                              collect (rest, (row, rVal) :: acc)
                            end
                        end
                in
                  collect (pairs, [])
                end
        in
          case extraEqsOpt of
            NONE => []
          | SOME extraEqs =>
              let
                val allRows = List.tabulate (kRank, fn i =>
                  (Vector.tabulate (kRank, fn j => IntMat.sub (aMat, i, j)), zeroI)) @ extraEqs
                val sysMat = IntMat.fromRows (Vector.fromList (List.map #1 allRows))
                val sysRhs = Vector.fromList (List.map #2 allRows)
              in
                case solveCongruenceModM (sysMat, sysRhs, d0) of
                  NONE => []
                | SOME (x0, kerHnf) =>
                    let
                      val diagMat = IntMat.diagonal cycVec
                      val latMat = IntMat.colHnf (IntMat.concatBlocks (Vector.fromList [
                        Vector.fromList [kerHnf, diagMat]]))
                      fun enumCols (j : int, curList : IntInf.int vector list) =
                        if j < 0 then curList
                        else
                          let
                            val dj = Vector.sub (cycVec, j)
                            val hjj = IntMat.sub (latMat, j, j)
                            val stepMax = IntInf.toInt (IntInf.quot (dj, hjj))
                            val colJ = Vector.tabulate (kRank, fn i => IntMat.sub (latMat, i, j))
                            fun addM (m, acc) =
                              if m >= stepMax then acc
                              else
                                let
                                  val mInf = IntInf.fromInt m
                                  val shifted = List.map (fn v =>
                                    Vector.tabulate (kRank, fn i =>
                                      IntInf.mod (IntInf.+ (Vector.sub (v, i),
                                        IntInf.* (mInf, Vector.sub (colJ, i))),
                                        Vector.sub (cycVec, i)))) curList
                                in
                                  addM (m + 1, shifted @ acc)
                                end
                          in
                            enumCols (j - 1, addM (0, []))
                          end
                      val x0Norm = Vector.tabulate (kRank, fn i =>
                        IntInf.mod (Vector.sub (x0, i), Vector.sub (cycVec, i)))
                      val allVecs = enumCols (kRank - 1, [x0Norm])
                    in
                      List.map (fn v => Vector.foldr (op ::) [] v) allVecs
                    end
              end
        end
    end

  (* ---- Galois action: galoisApply, galoisMatrix, isGalois ---- *)

  fun applyAutoToIdeal (k : Nf.t, auto : RatPoly.t, idl : Ideal.t) : Ideal.t =
    let
      val (h, den) = Ideal.toMatrix idl
      val n = Nf.degree k
      val cols = List.tabulate (n, fn j =>
        let
          val c = Nf.fromCoords (Vector.tabulate (n, fn i =>
            Rational.make (IntMat.sub (h, i, j), den)))
        in
          Nf.galoisApply (k, auto, c)
        end)
    in
      Ideal.hnf (k, cols)
    end

  fun autoRealPermutation (k : Nf.t, auto : RatPoly.t) : int vector =
    let
      val (r1, _) = Nf.sign k
    in
      if r1 = 0 then Vector.fromList []
      else
        let
          val thImg = Nf.algToBasis (k, auto)
          fun tryPrec (prec : int) : int vector =
            let
              val kP = if prec <= 128 then k else Nf.newPrec (k, prec)
              val rootsVec = Nf.roots kP
              val thEmbs = Nf.eltEmbed prec (kP, thImg)
              val matches = Vector.tabulate (r1, fn i =>
                let
                  val z = ComplexBall.re (Vector.sub (thEmbs, i))
                  fun collectHits (j, acc) =
                    if j >= r1 then acc
                    else
                      let val rj = ComplexBall.re (Vector.sub (rootsVec, j)) in
                        if RealBall.overlaps (z, rj) then collectHits (j + 1, j :: acc)
                        else collectHits (j + 1, acc)
                      end
                in
                  collectHits (0, [])
                end)
              val uniqueOk = Vector.all (fn hits => List.length hits = 1) matches
            in
              if uniqueOk then
                let
                  val perm = Vector.map List.hd matches
                  val seen = Array.array (r1, false)
                  val () = Vector.app (fn p => Array.update (seen, p, true)) perm
                  val bijOk =
                    let
                      fun chk i = if i >= r1 then true else Array.sub (seen, i) andalso chk (i + 1)
                    in
                      chk 0
                    end
                in
                  if bijOk then perm
                  else if prec < 1024 then tryPrec (prec * 2)
                  else MathError.raiseError (MathError.Precision, "Bnr.autoRealPermutation",
                         "failed to certify real embedding permutation")
                end
              else if prec < 1024 then tryPrec (prec * 2)
              else MathError.raiseError (MathError.Precision, "Bnr.autoRealPermutation",
                     "failed to certify real embedding permutation")
            end
        in
          tryPrec 128
        end
    end

  fun galoisApply (r : t, auto : RatPoly.t, idl : Ideal.t) : IntInf.int list =
    let
      val k = #k r
      val autoIdl = applyAutoToIdeal (k, auto, idl)
    in
      #coords (isPrincipal (r, autoIdl))
    end

  fun galoisMatrix (r : t, auto : RatPoly.t) : IntMat.t =
    let
      val k = #k r
      val () =
        if not (List.exists (fn a => a = auto) (Nf.galoisConj k)) then
          MathError.raiseError (MathError.Domain, "Bnr.galoisMatrix",
            "polynomial is not a field automorphism of base field")
        else ()
      val (fIdl, archMask) = #modl r
      val () =
        if applyAutoToIdeal (k, auto, fIdl) <> fIdl then
          MathError.raiseError (MathError.Domain, "Bnr.galoisMatrix",
            "modulus ideal is not invariant under automorphism")
        else ()
      val perm = autoRealPermutation (k, auto)
      val (r1, _) = Nf.sign k
      val () =
        let
          fun chk i =
            if i >= r1 then ()
            else if Vector.sub (archMask, i) <> Vector.sub (archMask, Vector.sub (perm, i)) then
              MathError.raiseError (MathError.Domain, "Bnr.galoisMatrix",
                "archimedean modulus is not invariant under automorphism")
            else chk (i + 1)
        in
          chk 0
        end
      val cyc = AbelianGroup.invariants (#group r)
      val kRank = List.length cyc
    in
      if kRank = 0 then IntMat.zero (0, 0)
      else
        let
          val gs = ensureGens r
          val cols = List.map (fn gi => Vector.fromList (galoisApply (r, auto, gi))) gs
        in
          IntMat.fromCols (Vector.fromList cols)
        end
    end

  (* ---- Projection map & compositum ---- *)

  fun map (r1 : t, r2 : t) : IntMat.t =
    let
      val k1 = #k r1
      val k2 = #k r2
      val () =
        if Nf.pol k1 <> Nf.pol k2 then
          MathError.raiseError (MathError.Domain, "Bnr.map",
            "ray class groups must share the same base field")
        else ()
      val (f1, arch1) = #modl r1
      val (f2, arch2) = #modl r2
      val divF = Ideal.divI (k1, f1, f2)
      val (_, denDiv) = Ideal.toMatrix divF
      val () =
        if denDiv <> oneI then
          MathError.raiseError (MathError.Domain, "Bnr.map",
            "target modulus must divide source modulus")
        else ()
      val (r1Sig, _) = Nf.sign k1
      val () =
        let
          fun chk i =
            if i >= r1Sig then ()
            else if Vector.sub (arch2, i) andalso not (Vector.sub (arch1, i)) then
              MathError.raiseError (MathError.Domain, "Bnr.map",
                "target archimedean modulus must divide source modulus")
            else chk (i + 1)
        in
          chk 0
        end
      val rank1 = List.length (AbelianGroup.invariants (#group r1))
      val rank2 = List.length (AbelianGroup.invariants (#group r2))
    in
      if rank1 = 0 orelse rank2 = 0 then IntMat.zero (rank2, rank1)
      else
        let
          val gs1 = ensureGens r1
          val cols = List.map (fn g => Vector.fromList (#coords (isPrincipal (r2, g)))) gs1
        in
          IntMat.fromCols (Vector.fromList cols)
        end
    end

  fun projectSubgroup (rFrom : t, subFrom : AbelianGroup.subgroup, rTo : t) : AbelianGroup.subgroup =
    (* Image of subFrom in rTo when rTo | rFrom, or preimage when rFrom | rTo *)
    let
      val (fFrom, archFrom) = #modl rFrom
      val (fTo, archTo) = #modl rTo
      val (_, denDiv) = Ideal.toMatrix (Ideal.divI (#k rFrom, fFrom, fTo))
      val archDiv =
        Vector.length archFrom = Vector.length archTo andalso
        let
          fun chk i =
            if i >= Vector.length archTo then true
            else (not (Vector.sub (archTo, i)) orelse Vector.sub (archFrom, i)) andalso chk (i + 1)
        in
          chk 0
        end
      val cycTo = AbelianGroup.invariants (#group rTo)
      val rToRank = List.length cycTo
    in
      if rToRank = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
      else if denDiv = oneI andalso archDiv then
        let
          val m = map (rFrom, rTo)
          val hFromRows = #hnfRows subFrom
          val mappedRows = Vector.foldr (fn (row, acc) =>
            Vector.tabulate (rToRank, fn i =>
              let
                fun dot (j, s) =
                  if j >= Vector.length row then s
                  else dot (j + 1, IntInf.+ (s, IntInf.* (IntMat.sub (m, i, j), Vector.sub (row, j))))
              in
                dot (0, zeroI)
              end) :: acc) [] hFromRows
        in
          hnfModDiag (mappedRows, cycTo)
        end
      else
        let
          val m = map (rTo, rFrom)
          val rankFrom = List.length (AbelianGroup.invariants (#group rFrom))
          val hFrom = IntMat.fromCols (#hnfRows subFrom)
          val sys = IntMat.tabulate (rankFrom, rToRank + rankFrom, fn (i, j) =>
            if j < rToRank then IntMat.sub (m, i, j)
            else IntInf.~ (IntMat.sub (hFrom, i, j - rToRank)))
          val ker = IntMat.rightKerInt sys
          val cols = List.tabulate (IntMat.cols ker, fn c =>
            Vector.tabulate (rToRank, fn i => IntMat.sub (ker, i, c)))
        in
          hnfModDiag (cols, cycTo)
        end
    end

  fun compositum (r1 : t, s1 : AbelianGroup.subgroup, r2 : t, s2 : AbelianGroup.subgroup)
        : t * AbelianGroup.subgroup =
    let
      val k1 = #k r1
      val k2 = #k r2
      val () =
        if Nf.pol k1 <> Nf.pol k2 then
          MathError.raiseError (MathError.Domain, "Bnr.compositum",
            "ray class groups must share the same base field")
        else ()
      val h1 = checkSubgroup ("Bnr.compositum", #group r1, s1)
      val h2 = checkSubgroup ("Bnr.compositum", #group r2, s2)
      val (f1, arch1) = #modl r1
      val (f2, arch2) = #modl r2
      val fLcm = Ideal.intersect (k1, f1, f2)
      val archLcm = Vector.tabulate (Vector.length arch1, fn i =>
        Vector.sub (arch1, i) orelse Vector.sub (arch2, i))
      val rOut = init (#bnf r1, (fLcm, archLcm), true)
      val cycOut = AbelianGroup.invariants (#group rOut)
      val rRank = List.length cycOut
    in
      if rRank = 0 then (rOut, {index = SOME oneI, hnfRows = Vector.fromList []})
      else
        let
          val m1 = map (rOut, r1)
          val m2 = map (rOut, r2)
          val r1Rank = IntMat.rows h1
          val r2Rank = IntMat.rows h2
          val totalRows = r1Rank + r2Rank
        in
          if totalRows = 0 then (rOut, wholeSubgroup (#group rOut))
          else
            let
              val totalCols = rRank + r1Rank + r2Rank
              val sys = IntMat.tabulate (totalRows, totalCols, fn (row, col) =>
                if row < r1Rank then
                  if col < rRank then IntMat.sub (m1, row, col)
                  else if col < rRank + r1Rank then IntInf.~ (IntMat.sub (h1, row, col - rRank))
                  else zeroI
                else
                  let val r2i = row - r1Rank in
                    if col < rRank then IntMat.sub (m2, r2i, col)
                    else if col >= rRank + r1Rank then
                      IntInf.~ (IntMat.sub (h2, r2i, col - rRank - r1Rank))
                    else zeroI
                  end)
              val ker = IntMat.rightKerInt sys
              val kerCols = List.tabulate (IntMat.cols ker, fn c =>
                Vector.tabulate (rRank, fn i => IntMat.sub (ker, i, c)))
            in
              (rOut, hnfModDiag (kerCols, cycOut))
            end
        end
    end

  (* ---- Hecke L-series construction: l1 and rootNumber ---- *)

  fun projectCharToConductor (r : t, chi : ray_char, rPrim : t) : ray_char =
    let
      val g = #group r
      val gPrim = #group rPrim
      val cycPrim = AbelianGroup.invariants gPrim
      val rankPrim = List.length cycPrim
      val rankR = List.length (AbelianGroup.invariants g)
    in
      if rankPrim = 0 then []
      else
        let
          val mMap = map (r, rPrim)
          val diagPrim = IntMat.diagonal (Vector.fromList cycPrim)
          val sysMat = IntMat.concatBlocks (Vector.fromList [Vector.fromList [mMap, diagPrim]])
        in
          List.tabulate (rankPrim, fn i =>
            let
              val rhs = Vector.tabulate (rankPrim, fn row => if row = i then oneI else zeroI)
              val sol =
                case solveIntSystem (sysMat, rhs) of
                  SOME v => v
                | NONE => MathError.raiseError (MathError.Singular, "Bnr.projectCharToConductor",
                            "projection map failed to be surjective")
              val preimage = List.tabulate (rankR, fn j => Vector.sub (sol, j))
              val q = AbelianGroup.charEvalRational (g, chi, preimage)
              val di = List.nth (cycPrim, i)
              val prod = Rational.* (q, Rational.fromIntInf di)
            in
              IntInf.mod (Rational.num prod, di)
            end)
        end
    end

  fun buildHeckeLSpec (rPrim : t, chiPrim : ray_char) : LSeries.spec =
    let
      val k = #k rPrim
      val (f0, arch0) = #modl rPrim
      val (r1, r2) = Nf.sign k
      val qRam = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 arch0
      val zerosCount = (r1 - qRam) + r2
      val onesCount = qRam + r2
      val gammaShifts =
        List.tabulate (zerosCount, fn _ => ComplexBall.zero) @
        List.tabulate (onesCount, fn _ => ComplexBall.one)
      val dKAbs = IntInf.abs (Nf.fieldDisc k)
      val nF0 = Rational.num (Ideal.norm (k, f0))
      val condL = IntInf.* (dKAbs, nF0)
      val grpPrim = #group rPrim
      val chiOrd = AbelianGroup.charOrder (grpPrim, chiPrim)
      val useRootTable = IntInf.<= (chiOrd, IntInf.fromInt 2048)
      val chiOrdInt = if useRootTable then IntInf.toInt chiOrd else 0
      val f0Primes = #fFacs rPrim
      fun isDivF0 (pr : Nf.prime_ideal) : bool =
        List.exists (fn (pr2, _) => samePrime (k, pr2, pr)) f0Primes
      val primeExpCache : (int * Rational.t) list option array ref = ref (Array.array (1, NONE))
      val lastWpRef = ref 0
      val lastMaxRef = ref 0
      val lastVecRef : ComplexBall.t vector ref = ref (Vector.fromList [])
      fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
        if nMax <= 0 then Vector.fromList []
        else if wp <= !lastWpRef andalso nMax <= !lastMaxRef then
          Vector.tabulate (nMax, fn i => Vector.sub (!lastVecRef, i))
        else
          let
            val () =
              if nMax + 1 > Array.length (!primeExpCache) then
                let
                  val oldArr = !primeExpCache
                  val oldLen = Array.length oldArr
                  val newArr = Array.array (nMax + 1, NONE)
                  fun cp i =
                    if i >= oldLen then ()
                    else (Array.update (newArr, i, Array.sub (oldArr, i)); cp (i + 1))
                in
                  cp 0;
                  primeExpCache := newArr
                end
              else ()
            val cacheArr = !primeExpCache
            val twoPi = RealConst.tau wp
            val rootsU =
              if useRootTable then
                Vector.tabulate (chiOrdInt, fn j =>
                  if j = 0 then ComplexBall.one
                  else
                    let
                      val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp
                        (Rational.make (IntInf.fromInt j, chiOrd)))
                    in
                      ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
                    end)
              else Vector.fromList []
            fun evalCharVal (q : Rational.t) : ComplexBall.t =
              if Rational.isZero q then ComplexBall.one
              else if useRootTable then
                let
                  val idx = IntInf.toInt (IntInf.mod (Rational.num (Rational.* (q, Rational.fromIntInf chiOrd)), chiOrd))
                in
                  Vector.sub (rootsU, idx)
                end
              else
                let
                  val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp q)
                in
                  ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
                end
            fun charRatForPrime (pr : Nf.prime_ideal) : Rational.t =
              let
                val coords = #coords (isPrincipal (rPrim, Ideal.fromPrime (k, pr)))
              in
                AbelianGroup.charEvalRational (grpPrim, chiPrim, coords)
              end
            val arr = Array.array (nMax + 1, ComplexBall.zero)
            val () = Array.update (arr, 1, ComplexBall.one)
            val nMaxInf = IntInf.fromInt nMax
            val primes = Prime.primesInRange (twoI, nMaxInf)
            fun processPrime (p : IntInf.int) : unit =
              let
                val pInt = IntInf.toInt p
                val maxE = #1 (MathBits.logInt (nMaxInf, p))
                val fChiPairs =
                  case Array.sub (cacheArr, pInt) of
                    SOME lst => lst
                  | NONE =>
                      let
                        val prs = Ideal.primeDec (k, p, NONE)
                        val coprimeToF0 = IntInf.rem (nF0, p) <> zeroI
                        val pairs = List.mapPartial (fn pr =>
                          if not coprimeToF0 andalso isDivF0 pr then NONE
                          else SOME (#f pr, charRatForPrime pr)) prs
                      in
                        Array.update (cacheArr, pInt, SOME pairs);
                        pairs
                      end
                val validPairs = List.filter (fn (fDeg, _) => fDeg <= maxE) fChiPairs
              in
                if List.null validPairs then ()
                else
                  let
                    val loc = Array.array (maxE + 1, ComplexBall.zero)
                    val () = Array.update (loc, 0, ComplexBall.one)
                    val () = List.app (fn (fDeg, qVal) =>
                      let
                        val cVal = evalCharVal qVal
                        fun upd e =
                          if e > maxE then ()
                          else
                            (Array.update (loc, e, ComplexBall.add wp (Array.sub (loc, e),
                               ComplexBall.mul wp (cVal, Array.sub (loc, e - fDeg))));
                             upd (e + 1))
                      in
                        upd fDeg
                      end) validPairs
                    val pPows =
                      let
                        fun collect (e, pe, acc) =
                          if e > maxE orelse IntInf.> (pe, nMaxInf) then List.rev acc
                          else
                            let val c = Array.sub (loc, e) in
                              if ComplexBall.isZero c then collect (e + 1, IntInf.* (pe, p), acc)
                              else collect (e + 1, IntInf.* (pe, p), (IntInf.toInt pe, c) :: acc)
                            end
                      in
                        collect (1, p, [])
                      end
                  in
                    if List.null pPows then ()
                    else
                      let
                        val maxM = nMax div pInt
                        fun loopM m =
                          if m < 1 then ()
                          else
                            (if m mod pInt <> 0 andalso not (ComplexBall.isZero (Array.sub (arr, m))) then
                               let val am = Array.sub (arr, m) in
                                 List.app (fn (peInt, ape) =>
                                   let val target = m * peInt in
                                     if target <= nMax then
                                       Array.update (arr, target, ComplexBall.mul wp (am, ape))
                                     else ()
                                   end) pPows
                               end
                             else ();
                             loopM (m - 1))
                      in
                        loopM maxM;
                        List.app (fn (peInt, ape) =>
                          if peInt <= nMax then Array.update (arr, peInt, ape) else ()) pPows
                      end
                  end
              end
            val () = Vector.app processPrime primes
            val vec = Vector.tabulate (nMax, fn i => Array.sub (arr, i + 1))
          in
            lastWpRef := wp;
            lastMaxRef := nMax;
            lastVecRef := vec;
            vec
          end
    in
      {
        an = anFn,
        dualAn = NONE,
        gammaShifts = gammaShifts,
        weight = 1,
        conductor = RealBall.fromIntInf condL,
        rootNumber = NONE,
        poles = []
      }
    end

  fun rootNumberWithSpec (prec : int, spec : LSeries.spec, isReal : bool) : ComplexBall.t =
    let
      val halfBall = RealBall.fromRational prec (Rational.make (oneI, twoI))
      val th = LSeries.thetaInit prec (spec, halfBall, 0)
      val testTs = [
        ComplexBall.one,
        ComplexBall.fromRealBall (RealBall.sqrt prec (RealBall.fromInt 2)),
        ComplexBall.fromRational prec (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10)),
        ComplexBall.fromRational prec (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11))
      ]
      val k = #weight spec
      val tol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.max (16, prec div 4))))
      val quarterBall = RealBall.fromRational prec (Rational.make (oneI, IntInf.fromInt 4))
      fun tryT [] =
            let
              val box : LSeries.domain_box = {
                center = halfBall, halfWidth = RealBall.zero, tMax = RealBall.zero, derivOrder = 0
              }
              val hL = LSeries.init prec (spec, box)
              val {value = {rootNumber = rn, ...}, ...} = LSeries.rootRes prec hL
            in
              rn
            end
        | tryT (t :: ts) =
            let
              val v = ComplexBall.conj (#value (LSeries.theta prec (th, t, 0)))
              val vi = #value (LSeries.theta prec (th, ComplexBall.inv prec t, 0))
              val tk = ComplexBall.powInt prec (t, IntInf.fromInt k)
              val denom = ComplexBall.mul prec (tk, v)
              val absDen = ComplexBall.abs 64 denom
              val magDen = Mag.subLower (BigFloat.magLower (RealBall.mid absDen), RealBall.rad absDen)
            in
              if ComplexBall.containsZero denom orelse Mag.compare (magDen, tol) <> GREATER then
                tryT ts
              else
                let
                  val epsRaw = ComplexBall.divide prec (vi, denom)
                in
                  if isReal then
                    let
                      val dOne = ComplexBall.abs prec (ComplexBall.sub prec (epsRaw, ComplexBall.one))
                      val dNeg = ComplexBall.abs prec (ComplexBall.add prec (epsRaw, ComplexBall.one))
                    in
                      if RealBall.provablyLt (dOne, quarterBall) then ComplexBall.one
                      else if RealBall.provablyLt (dNeg, quarterBall) then ComplexBall.neg ComplexBall.one
                      else epsRaw
                    end
                  else epsRaw
                end
            end
    in
      tryT testTs
    end

  fun rootNumberGaussSumOpt (prec : int, rPrim : t, chiPrim : ray_char) : ComplexBall.t option =
    let
      val k = #k rPrim
      val n = Nf.degree k
      val (f0, arch0) = #modl rPrim
      val f0Facs = #fFacs rPrim
      val tooBig = List.exists (fn (pr, e) =>
        IntInf.> (powInf (#p pr, e * #f pr), IntInf.fromInt 1000)) f0Facs
    in
      if tooBig then NONE
      else
        let
          val grpPrim = #group rPrim
          val chiOrd = AbelianGroup.charOrder (grpPrim, chiPrim)
          val useRootTable = IntInf.<= (chiOrd, IntInf.fromInt 2048)
          val chiOrdInt = if useRootTable then IntInf.toInt chiOrd else 0
          val twoPi = RealConst.tau prec
          val rootsU =
            if useRootTable then
              Vector.tabulate (chiOrdInt, fn j =>
                if j = 0 then ComplexBall.one
                else
                  let
                    val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec
                      (Rational.make (IntInf.fromInt j, chiOrd)))
                  in
                    ComplexElem.exp prec (ComplexBall.rect (RealBall.zero, ang))
                  end)
            else Vector.fromList []
          fun evalChiRat (q : Rational.t) : ComplexBall.t =
            if Rational.isZero q then ComplexBall.one
            else if useRootTable then
              let
                val idx = IntInf.toInt (IntInf.mod (Rational.num (Rational.* (q, Rational.fromIntInf chiOrd)), chiOrd))
              in
                Vector.sub (rootsU, idx)
              end
            else
              let
                val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec q)
              in
                ComplexElem.exp prec (ComplexBall.rect (RealBall.zero, ang))
              end
          val qRam = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 arch0
          val negI = ComplexBall.rect (RealBall.zero, RealBall.neg RealBall.one)
          val wInf = ComplexBall.powInt prec (negI, IntInf.fromInt qRam)
          val diffMat = Nf.diff k
          val dKIdl = Ideal.hnf (k, List.tabulate (n, fn j =>
            Nf.fromCoords (Vector.tabulate (n, fn i =>
              Rational.fromIntInf (IntMat.sub (diffMat, i, j))))))
          fun archSignOfElt (x : Nf.elt) : ComplexBall.t =
            if qRam = 0 then ComplexBall.one
            else
              let
                val sgns = Nf.eltSign (k, x)
                fun prod (i, s) =
                  if i >= Vector.length arch0 then s
                  else if Vector.sub (arch0, i) andalso Vector.sub (sgns, i) < 0 then prod (i + 1, ~s)
                  else prod (i + 1, s)
              in
                if prod (0, 1) < 0 then ComplexBall.neg ComplexBall.one else ComplexBall.one
              end
          val fullIdl = Ideal.mul (k, f0, dKIdl)
          val (redB, factor) = Ideal.red (k, Ideal.inv (k, fullIdl), NONE)
        in
          if List.null f0Facs then
            let
              val bCoords = #coords (isPrincipal (rPrim, redB))
              val chiBInv = evalChiRat (Rational.~ (AbelianGroup.charEvalRational (grpPrim, chiPrim, bCoords)))
              val sBeta = archSignOfElt factor
            in
              SOME (ComplexBall.mul prec (wInf, ComplexBall.mul prec (chiBInv, sBeta)))
            end
          else
            let
              val cCop = Ideal.coprime (k, redB, f0)
              val bIdl = Ideal.mul (k, Ideal.hnf (k, [cCop]), redB)
              val beta = Nf.eltMul (k, cCop, factor)
              val bCoords = #coords (isPrincipal (rPrim, bIdl))
              val chiBInv = evalChiRat (Rational.~ (AbelianGroup.charEvalRational (grpPrim, chiPrim, bCoords)))
              val sBeta = archSignOfElt beta
              (* aInB in bIdl with aInB == 1 (mod f0) so (aInB * x) / beta has well-defined trace mod Z *)
              val aInB =
                if isIntegralOneIdl bIdl then Nf.one k
                else List.hd (Ideal.addToOne (k, [bIdl, f0]))
              val sFacs = List.length f0Facs
              val eIdems =
                if sFacs = 1 then [Nf.one k]
                else
                  let
                    val cofactors = List.map (fn (pr, e) =>
                      Ideal.divI (k, f0, Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e))) f0Facs
                  in
                    Ideal.addToOne (k, cofactors)
                  end
              val localProd = ListPair.foldl (fn ((pr, e), eIdem, accProd) =>
                let
                  val qIdl = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)
                  val (hMat, _) = Ideal.toMatrix qIdl
                  val dims = Vector.tabulate (n, fn i => IntInf.toInt (IntMat.sub (hMat, i, i)))
                  val nLoc = powInf (#p pr, e * #f pr)
                  val oneMinusE = Nf.eltSub (k, Nf.one k, eIdem)
                  val aTimesE = Nf.eltMul (k, aInB, eIdem)
                  val sumLoc = ref ComplexBall.zero
                  fun enumBox (i : int, curCoords : IntInf.int list) : unit =
                    if i >= n then
                      let
                        val xElt = Nf.fromCoords (Vector.fromList (List.map Rational.fromIntInf (List.rev curCoords)))
                      in
                        case Nf.eltVal (k, xElt, pr) of
                          SOME 0 =>
                            let
                              val xLifted =
                                if sFacs = 1 then xElt
                                else Nf.eltAdd (k, oneMinusE, Nf.eltMul (k, eIdem, xElt))
                              val xCoords = coordsOfPrincipalElt (rPrim, xLifted)
                              val chiFinite = ComplexBall.mul prec
                                (evalChiRat (AbelianGroup.charEvalRational (grpPrim, chiPrim, xCoords)),
                                 archSignOfElt xLifted)
                              val trQ = Nf.eltTrace (k, Nf.eltDiv (k, Nf.eltMul (k, aTimesE, xElt), beta))
                              val trFrac = Rational.- (trQ, Rational.fromIntInf (Rational.floor trQ))
                              val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec trFrac)
                              val addChar = ComplexElem.exp prec (ComplexBall.rect (RealBall.zero, ang))
                              val term = ComplexBall.mul prec (chiFinite, addChar)
                            in
                              sumLoc := ComplexBall.add prec (!sumLoc, term)
                            end
                        | _ => ()
                      end
                    else
                      let
                        val di = Vector.sub (dims, i)
                        fun loopV v =
                          if v >= di then ()
                          else (enumBox (i + 1, IntInf.fromInt v :: curCoords); loopV (v + 1))
                      in
                        loopV 0
                      end
                  val () = enumBox (0, [])
                  val invSqrt = RealBall.rsqrt prec (RealBall.fromIntInf nLoc)
                  val locNormed = ComplexBall.scale prec (invSqrt, !sumLoc)
                in
                  ComplexBall.mul prec (accProd, locNormed)
                end) ComplexBall.one (f0Facs, eIdems)
            in
              SOME (ComplexBall.mul prec (wInf,
                ComplexBall.mul prec (chiBInv, ComplexBall.mul prec (sBeta, localProd))))
            end
        end
    end

  fun l1 (prec : int) (r : t, subOpt : AbelianGroup.subgroup option)
        : (ray_char * ComplexBall.t) list =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Bnr.l1", "precision must be positive")
        else ()
      val grp = #group r
      val sub =
        case subOpt of
          NONE => trivialSubgroup grp
        | SOME s => #1 (normalizeSubgroup ("Bnr.l1", grp, s))
      val allChars = charList (r, sub, NONE)
      val nonTriv = List.filter (fn c => List.exists (fn x => x <> zeroI) c) allChars
      fun pairChars ([], acc) = List.rev acc
        | pairChars (chi :: rest, acc) =
            let
              val cBar = AbelianGroup.charConj (grp, chi)
              val isSelf = (chi = cBar)
              val rem = if isSelf then rest else List.filter (fn c => c <> cBar) rest
            in
              pairChars (rem, (chi, not isSelf) :: acc)
            end
      val paired = pairChars (nonTriv, [])
      val box : LSeries.domain_box = {
        center = RealBall.one,
        halfWidth = RealBall.zero,
        tMax = RealBall.zero,
        derivOrder = 0
      }
      val primCache : (Ideal.modulus * t) list ref = ref []
      fun getRPrim (m0 : Ideal.modulus) : t =
        case List.find (fn (m, _) => m = m0) (!primCache) of
          SOME (_, rp) => rp
        | NONE =>
            let val rp = init (#bnf r, m0, false) in
              primCache := (m0, rp) :: (!primCache);
              rp
            end
      val results = List.concat (List.map (fn (chi, hasDual) =>
        let
          val m0 = conductorOfChar (r, chi)
          val rPrim = getRPrim m0
          val chiPrim = projectCharToConductor (r, chi, rPrim)
          val spec0 = buildHeckeLSpec (rPrim, chiPrim)
          val eps =
            case rootNumberGaussSumOpt (prec + 16, rPrim, chiPrim) of
              SOME rn => rn
            | NONE => rootNumberWithSpec (prec + 16, spec0, not hasDual)
          val spec = {
            an = #an spec0,
            dualAn = #dualAn spec0,
            gammaShifts = #gammaShifts spec0,
            weight = #weight spec0,
            conductor = #conductor spec0,
            rootNumber = SOME eps,
            poles = #poles spec0
          }
          val hL = LSeries.init prec (spec, box)
          val {value, ...} = LSeries.eval prec (hL, ComplexBall.one, 0)
        in
          if hasDual then
            [(chi, value), (AbelianGroup.charConj (grp, chi), ComplexBall.conj value)]
          else [(chi, value)]
        end) paired)
    in
      results
    end

  fun rootNumber (prec : int) (r : t, chi : ray_char) : ComplexBall.t =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Bnr.rootNumber", "precision must be positive")
        else ()
      val grp = #group r
      val () = checkChar ("Bnr.rootNumber", grp, chi)
    in
      if List.all (fn x => x = zeroI) chi then ComplexBall.one
      else
        let
          val m0 = conductorOfChar (r, chi)
          val rPrim = init (#bnf r, m0, false)
          val chiPrim = projectCharToConductor (r, chi, rPrim)
          val isReal = (chi = AbelianGroup.charConj (grp, chi))
        in
          case rootNumberGaussSumOpt (prec, rPrim, chiPrim) of
            SOME rn => rn
          | NONE => rootNumberWithSpec (prec, buildHeckeLSpec (rPrim, chiPrim), isReal)
        end
    end

  (* ---- Subgroup SNF decomposition into primary cyclic quotients ---- *)

  fun primaryCyclicQuotients (r : t, sub : AbelianGroup.subgroup)
        : (t * AbelianGroup.subgroup * IntInf.int) list =
    let
      val grp = #group r
      val cyc = AbelianGroup.invariants grp
      val kRank = List.length cyc
      val (normSub, hMat) = normalizeSubgroup ("Bnr.primaryCyclicQuotients", grp, sub)
    in
      if kRank = 0 orelse subIndex normSub = oneI then []
      else
        let
          val {u = snfU, d = snfD, ...} = IntMat.snfWithTransforms hMat
          val uInv = invUnimodular snfU
          fun collect (i : int, acc : (t * AbelianGroup.subgroup * IntInf.int) list) =
            if i >= kRank then List.rev acc
            else
              let val di = Vector.sub (snfD, i) in
                if IntInf.<= (di, oneI) then collect (i + 1, acc)
                else
                  let
                    val {factors, ...} = FactorInt.factorInt di
                    val items = List.map (fn (p, e) =>
                      let
                        val q = powInf (p, e)
                        val colsQ = List.tabulate (kRank, fn j =>
                          let val scale = if j = i then q else oneI in
                            Vector.tabulate (kRank, fn row =>
                              IntInf.* (scale, IntMat.sub (uInv, row, j)))
                          end)
                        val hSub = hnfModDiag (colsQ, cyc)
                        val mComp = conductor (r, SOME hSub)
                        val rComp = init (#bnf r, mComp, false)
                        val hComp = projectSubgroup (r, hSub, rComp)
                      in
                        (rComp, hComp, q)
                      end) factors
                  in
                    collect (i + 1, List.revAppend (items, acc))
                  end
              end
        in
          collect (0, [])
        end
    end

  (* ---- Stark units & Rank-1 Stark class fields over totally real K ---- *)

  fun lllRecognizeInOk (prec : int, k : Nf.t, target : RealBall.t) : Nf.elt option =
    let
      val n = Nf.degree k
      val wp = prec
      val kP = if prec <= 128 then k else Nf.newPrec (k, wp)
      val rootsVec = Nf.roots kP
      val r0 = Vector.sub (rootsVec, 0)
      val zk = Nf.zk kP
      fun evalRatPolyReal (p : RatPoly.t, z : ComplexBall.t) : RealBall.t =
        let
          val d = RatPoly.degree p
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let val ci = ComplexBall.fromRational wp (RatPoly.coeff (p, i)) in
                horner (i - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, z), ci))
              end
        in
          if d < 0 then RealBall.zero else ComplexBall.re (horner (d, ComplexBall.zero))
        end
      val wReals = Vector.map (fn w => evalRatPolyReal (w, r0)) zk
      val inputVec = Vector.tabulate (n + 1, fn i =>
        if i = 0 then ComplexBall.fromRealBall target
        else ComplexBall.fromRealBall (Vector.sub (wReals, i - 1)))
      val bitDrop = Int.max (16, wp div 6)
      val rel = Lattice.linDep wp {bitDrop = SOME bitDrop} inputVec
      val m0 = Vector.sub (rel, 0)
    in
      if m0 = zeroI then NONE
      else
        let
          val coords = Vector.tabulate (n, fn i =>
            Rational.make (IntInf.~ (Vector.sub (rel, i + 1)), m0))
        in
          if not (Vector.all Rational.isInt coords) then NONE
          else
            let
              val recon =
                let
                  fun go (i, acc) =
                    if i >= n then acc
                    else
                      let val ci = RealBall.fromRational wp (Vector.sub (coords, i)) in
                        go (i + 1, RealBall.add wp (acc, RealBall.mul wp (ci, Vector.sub (wReals, i))))
                      end
                in
                  go (0, RealBall.zero)
                end
              val diff = RealBall.abs (RealBall.sub wp (target, recon))
              val tolExp = Int.max (40, wp div 2)
              val tol = RealBall.fromRational wp (Rational.make (oneI, IntInf.<< (oneI, Word.fromInt tolExp)))
            in
              if RealBall.isFinite diff andalso RealBall.provablyLt (diff, tol) then
                SOME (Nf.fromCoords coords)
              else NONE
            end
        end
    end
    handle MathError.Error _ => NONE

  fun solveF2Matrix (rows : IntInf.int vector list, rhs : IntInf.int list, nVars : int)
        : IntInf.int vector option =
    (* Solve A * x = rhs over F_2 *)
    let
      val pivs : IntInf.int array option array = Array.array (nVars, NONE)
      val bad = ref false
      fun insert (rowVec : IntInf.int vector, rVal : IntInf.int) =
        if !bad then ()
        else
          let
            val row = Array.tabulate (nVars + 1, fn j =>
              if j < nVars then IntInf.mod (Vector.sub (rowVec, j), twoI)
              else IntInf.mod (rVal, twoI))
            fun loop c =
              if c >= nVars then
                if Array.sub (row, nVars) <> zeroI then bad := true else ()
              else if Array.sub (row, c) = zeroI then loop (c + 1)
              else
                case Array.sub (pivs, c) of
                  SOME pRow =>
                    let
                      fun sub j =
                        if j > nVars then ()
                        else (Array.update (row, j,
                                IntInf.mod (IntInf.+ (Array.sub (row, j), Array.sub (pRow, j)), twoI));
                              sub (j + 1))
                    in
                      sub c;
                      loop (c + 1)
                    end
                | NONE => Array.update (pivs, c, SOME row)
          in
            loop 0
          end
      val () = ListPair.app insert (rows, rhs)
    in
      if !bad then NONE
      else
        let
          val xArr = Array.array (nVars, zeroI)
          fun back c =
            if c < 0 then ()
            else
              (case Array.sub (pivs, c) of
                 NONE => ()
               | SOME pRow =>
                   let
                     fun sumR (j, acc) =
                       if j >= nVars then acc
                       else sumR (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (pRow, j), Array.sub (xArr, j))))
                     val v = IntInf.mod (IntInf.- (Array.sub (pRow, nVars), sumR (c + 1, zeroI)), twoI)
                   in
                     Array.update (xArr, c, v)
                   end;
               back (c - 1))
          val () = back (nVars - 1)
        in
          SOME (Array.vector xArr)
        end
    end

  fun starkCyclicRel (precReq : int, rComp : t, hComp : AbelianGroup.subgroup, mDeg : IntInf.int)
        : {relPoly : Nf.elt PolyCtx.poly, units : RealBall.t list} =
    let
      val bnfK = #bnf rComp
      val k = #k rComp
      val n = Nf.degree k
      val (fIdl, _) = #modl rComp
      val m = IntInf.toInt mDeg
      val archPlus = Vector.tabulate (n, fn i => i <> 0)
      val archZero = Vector.tabulate (n, fn _ => false)
      val psi =
        let
          val chars = charList (rComp, hComp, NONE)
        in
          case List.find (fn c => AbelianGroup.charOrder (#group rComp, c) = mDeg) chars of
            SOME c => c
          | NONE => MathError.raiseError (MathError.Domain, "Bnr.starkCyclicRel",
                      "subgroup quotient must be cyclic")
        end
      val grpComp = #group rComp
      fun evalPsiCoords (coords : IntInf.int list) : IntInf.int =
        let
          val q = AbelianGroup.charEvalRational (grpComp, psi, coords)
        in
          IntInf.mod (Rational.num (Rational.* (q, Rational.fromIntInf mDeg)), mDeg)
        end
      fun testCandidateModulus (fq : Ideal.t) =
        let
          val rPlus = init (bnfK, (fq, archPlus), true)
          val grpPlus = #group rPlus
          val cycP = AbelianGroup.invariants grpPlus
          val rP = List.length cycP
        in
          if rP = 0 then NONE
          else
            let
              val mMap = map (rPlus, rComp)
              val piRow = Vector.tabulate (rP, fn j =>
                let
                  val col = List.tabulate (IntMat.rows mMap, fn i => IntMat.sub (mMap, i, j))
                in
                  evalPsiCoords col
                end)
              fun piOfVec (v : IntInf.int vector) : IntInf.int =
                let
                  fun go (j, acc) =
                    if j >= rP then IntInf.mod (acc, mDeg)
                    else go (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (piRow, j), Vector.sub (v, j))))
                in
                  go (0, zeroI)
                end
              (* Build subgroup S = ker(pi : rPlus -> Z/mZ) *)
              val cycPVec = Vector.fromList cycP
              val piRowMat = IntMat.fromRows (Vector.fromList [piRow])
              val sSubOpt =
                let
                  val solOpt = solveCongruenceModM (piRowMat, Vector.fromList [zeroI], mDeg)
                in
                  case solOpt of
                    NONE => NONE
                  | SOME (_, kerHnf) =>
                      let
                        val sSub = hnfModDiag (Vector.foldr (op ::) [] (IntMat.toCols kerHnf), cycP)
                      in
                        if subIndex sSub <> mDeg then NONE
                        else SOME sSub
                      end
                end
            in
              case sSubOpt of
                NONE => NONE
              | SOME sSub =>
                  let
                    val hS = IntMat.colHnf (IntMat.fromCols (#hnfRows sSub))
                    val sSigns = List.tabulate (n - 1, fn idx =>
                      let
                        val sElt = archSignGen (rPlus, idx + 1)
                      in
                        Vector.fromList (coordsOfPrincipalElt (rPlus, sElt))
                      end)
                    val diagP = IntMat.diagonal cycPVec
                    val zCyc =
                      let
                        val cols = List.tabulate (rP, fn j =>
                          let
                            val ej = Vector.tabulate (rP, fn i =>
                              if i = j then Vector.sub (cycPVec, i) else zeroI)
                          in
                            Option.valOf (solveUpperHnf (hS, ej))
                          end)
                      in
                        cols
                      end
                    val zRows = List.map (fn col => col) zCyc
                    val signYRows = List.map (fn sv => solveUpperHnf (hS, sv)) sSigns
                  in
                    if List.exists (not o Option.isSome) signYRows then NONE
                    else
                      let
                        val yRows = List.map Option.valOf signYRows
                        val allEqRows = zRows @ yRows
                        val allRhs = List.tabulate (rP, fn _ => zeroI) @
                                     List.tabulate (n - 1, fn _ => oneI)
                      in
                        case solveF2Matrix (allEqRows, allRhs, rP) of
                          NONE => NONE
                        | SOME wVec =>
                            let
                              (* S_0 = {hS * y : wVec . y = 0 mod 2} *)
                              val wMat = IntMat.fromRows (Vector.fromList [wVec])
                            in
                              case solveCongruenceModM (wMat, Vector.fromList [zeroI], twoI) of
                                NONE => NONE
                              | SOME (_, kerW) =>
                                  let
                                    val s0MatRaw = IntMat.mul (hS, kerW)
                                    val twoHS = IntMat.scale (twoI, hS)
                                    val s0Gens =
                                      Vector.foldr (op ::) [] (IntMat.toCols s0MatRaw) @
                                      Vector.foldr (op ::) [] (IntMat.toCols twoHS)
                                    val s0Sub = hnfModDiag (s0Gens, cycP)
                                    val tauCoords = List.hd sSigns
                                    val allChars = charList (rPlus, s0Sub, NONE)
                                    val oddChars = List.filter (fn chi =>
                                      not (Rational.isZero (AbelianGroup.charEvalRational (grpPlus, chi,
                                        Vector.foldr (op ::) [] tauCoords)))) allChars
                                    (* Check Euler factors at fq / cond(chi) do not vanish *)
                                    val fqFacs = #fFacs rPlus
                                    val allNonZero = List.all (fn chi =>
                                      let
                                        val m0 as (fPrim, _) = conductorOfChar (rPlus, chi)
                                        val fPrimPrs = if isIntegralOneIdl fPrim then []
                                                       else List.map #1 (Ideal.factor (k, fPrim))
                                        val droppedPrs = List.filter (fn (pr, _) =>
                                          not (List.exists (fn pr2 => samePrime (k, pr2, pr)) fPrimPrs)) fqFacs
                                      in
                                        if List.null droppedPrs then true
                                        else
                                          let
                                            val rPrim = init (bnfK, m0, false)
                                            val chiPrim = projectCharToConductor (rPlus, chi, rPrim)
                                          in
                                            List.all (fn (pr, _) =>
                                              let
                                                val cPr = #coords (isPrincipal (rPrim, Ideal.fromPrime (k, pr)))
                                              in
                                                not (Rational.isZero (AbelianGroup.charEvalRational (#group rPrim, chiPrim, cPr)))
                                              end) droppedPrs
                                          end
                                      end) oddChars
                                  in
                                    if not allNonZero orelse List.length oddChars <> m then NONE
                                    else
                                      (* Find generator gRep of rPlus with pi(gRep) = 1 mod mDeg *)
                                      case solveCongruenceModM (piRowMat, Vector.fromList [oneI], mDeg) of
                                        NONE => NONE
                                      | SOME (gRep, _) =>
                                          let
                                            val reps = Vector.tabulate (m, fn i =>
                                              let val iInf = IntInf.fromInt i in
                                                Vector.tabulate (rP, fn j =>
                                                  IntInf.mod (IntInf.* (iInf, Vector.sub (gRep, j)),
                                                              Vector.sub (cycPVec, j)))
                                              end)
                                            val _ = (piOfVec, archZero)
                                          in
                                            SOME (rPlus, oddChars, reps, fqFacs)
                                          end
                                  end
                            end
                      end
                  end
            end
        end
      val candQueue : Ideal.t list =
        let
          val fOne = isIntegralOneIdl fIdl
          val baseList = if fOne then [] else [fIdl]
          val primes = Prime.primesInRange (twoI, IntInf.fromInt 127)
          val fFacs = #fFacs rComp
          val qCandsRaw = List.concat (Vector.foldr (fn (p, acc) =>
            let
              val prs = Ideal.primeDec (k, p, NONE)
              val valid = List.filter (fn pr =>
                not (List.exists (fn (pr2, _) => samePrime (k, pr2, pr)) fFacs)) prs
            in
              List.map (fn pr =>
                let
                  val fq = Ideal.mul (k, fIdl, Ideal.fromPrime (k, pr))
                  val nm = Rational.num (Ideal.norm (k, fq))
                in
                  (nm, fq)
                end) valid :: acc
            end) [] primes)
          fun sortByNorm xs =
            let
              fun split [] = ([], [])
                | split [x] = ([x], [])
                | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
              fun merge ([], ys) = ys
                | merge (xs0, []) = xs0
                | merge (a :: as0, b :: bs0) =
                    if IntInf.<= (#1 a, #1 b) then a :: merge (as0, b :: bs0)
                    else b :: merge (a :: as0, bs0)
              fun msort [] = []
                | msort [x] = [x]
                | msort l = let val (a, b) = split l in merge (msort a, msort b) end
            in
              List.map #2 (msort xs)
            end
        in
          baseList @ sortByNorm qCandsRaw
        end
      val (rPlus, oddChars, reps, fqFacs) =
        let
          fun pick [] =
                MathError.raiseError (MathError.Unsupported, "Bnr.starkCyclicRel",
                  "failed to find Rank-1 Stark auxiliary modulus")
            | pick (fq :: rest) =
                case testCandidateModulus fq of
                  SOME res => res
                | NONE => pick rest
        in
          pick candQueue
        end
      val grpPlus = #group rPlus
      fun groupPairs ([], acc) = List.rev acc
        | groupPairs (chi :: rest, acc) =
            let
              val cBar = AbelianGroup.charConj (grpPlus, chi)
              val isSelf = (chi = cBar)
              val rem = if isSelf then rest else List.filter (fn c => c <> cBar) rest
            in
              groupPairs (rem, (chi, not isSelf) :: acc)
            end
      val charPairs = groupPairs (oddChars, [])
      val primData = List.map (fn (chi, hasDual) =>
        let
          val m0 = conductorOfChar (rPlus, chi)
          val rPrim = init (bnfK, m0, false)
          val chiPrim = projectCharToConductor (rPlus, chi, rPrim)
          val fPrimPrs = #fFacs rPrim
          val dropped = List.mapPartial (fn (pr, _) =>
            if List.exists (fn (pr2, _) => samePrime (k, pr2, pr)) fPrimPrs then NONE else SOME pr) fqFacs
          val droppedQuots = List.map (fn pr =>
            let val cPr = #coords (isPrincipal (rPrim, Ideal.fromPrime (k, pr))) in
              AbelianGroup.charEvalRational (#group rPrim, chiPrim, cPr)
            end) dropped
        in
          (chi, hasDual, rPrim, chiPrim, droppedQuots)
        end) charPairs
      fun computeA1 (wp : int) : RealBall.t vector =
        let
          val twoPi = RealConst.tau wp
          val aSums = Array.array (m, ComplexBall.zero)
          val box : LSeries.domain_box = {
            center = RealBall.zero,
            halfWidth = RealBall.zero,
            tMax = RealBall.zero,
            derivOrder = 1
          }
          val () = List.app (fn (chi, hasDual, rPrim, chiPrim, droppedQuots) =>
            let
              val spec0 = buildHeckeLSpec (rPrim, chiPrim)
              val eps =
                case rootNumberGaussSumOpt (wp + 16, rPrim, chiPrim) of
                  SOME rn => rn
                | NONE => rootNumberWithSpec (wp + 16, spec0, not hasDual)
              val spec = {
                an = #an spec0,
                dualAn = #dualAn spec0,
                gammaShifts = #gammaShifts spec0,
                weight = #weight spec0,
                conductor = #conductor spec0,
                rootNumber = SOME eps,
                poles = #poles spec0
              }
              val hL = LSeries.init wp (spec, box)
              val {value = ldPrim, ...} = LSeries.eval wp (hL, ComplexBall.zero, 1)
              val eulerFac = List.foldl (fn (q, acc) =>
                let
                  val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp q)
                  val cp = ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
                in
                  ComplexBall.mul wp (acc, ComplexBall.sub wp (ComplexBall.one, cp))
                end) ComplexBall.one droppedQuots
              val ld = ComplexBall.mul wp (ldPrim, eulerFac)
              fun addCoset (ri : int) : unit =
                if ri >= m then ()
                else
                  let
                    val repCoords = Vector.foldr (op ::) [] (Vector.sub (reps, ri))
                    val q = AbelianGroup.charEvalRational (grpPlus, chi, repCoords)
                    val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.~ q))
                    val chiBar = ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
                    val term = ComplexBall.mul wp (chiBar, ld)
                    val contrib =
                      if hasDual then
                        ComplexBall.fromRealBall (RealBall.mul2Exp (ComplexBall.re term, oneI))
                      else term
                  in
                    Array.update (aSums, ri, ComplexBall.add wp (Array.sub (aSums, ri), contrib));
                    addCoset (ri + 1)
                  end
            in
              addCoset 0
            end) primData
          val scale = RealBall.fromRational wp (Rational.make (oneI, IntInf.fromInt (2 * m)))
        in
          Vector.tabulate (m, fn ri =>
            RealBall.mul wp (ComplexBall.re (Array.sub (aSums, ri)), scale))
        end
      val initPrec = Int.max (128, precReq + 32)
      fun tryRecognize (wp : int, a1V : RealBall.t vector)
            : (Nf.elt PolyCtx.poly * RealBall.t list) option =
        let
          val uPos = Vector.map (fn a =>
            let val ex = RealElem.exp wp a in
              RealBall.add wp (ex, RealBall.inv wp ex)
            end) a1V
          val vR = Vector.map (fn u => RealBall.sqr wp u) uPos
          val epsUnits = Vector.foldr (fn (a, acc) =>
            RealElem.exp wp (RealBall.mul2Exp (a, oneI)) :: acc) [] a1V
          fun isDist (vec : RealBall.t vector) =
            let
              fun chk (i, j) =
                if i >= m then true
                else if j >= m then chk (i + 1, i + 2)
                else if RealBall.overlaps (Vector.sub (vec, i), Vector.sub (vec, j)) then false
                else chk (i, j + 1)
            in
              chk (0, 1)
            end
          fun recPoly (roots : RealBall.t vector) : Nf.elt PolyCtx.poly option =
            let
              val cVec = List.foldl (fn (rt, acc) =>
                let val deg = Vector.length acc in
                  Vector.tabulate (deg + 1, fn i =>
                    let
                      val cPrev = if i > 0 then Vector.sub (acc, i - 1) else RealBall.zero
                      val cSelf = if i < deg then RealBall.mul wp (RealBall.neg rt, Vector.sub (acc, i))
                                  else RealBall.zero
                    in
                      RealBall.add wp (cPrev, cSelf)
                    end)
                end) (Vector.fromList [RealBall.one]) (Vector.foldr (op ::) [] roots)
              fun collect (j, acc) =
                if j >= m then
                  SOME (Vector.fromList (List.rev (Nf.one k :: acc)))
                else
                  case lllRecognizeInOk (wp, k, Vector.sub (cVec, j)) of
                    NONE => NONE
                  | SOME ck => collect (j + 1, ck :: acc)
            in
              collect (0, [])
            end
          fun verifyIrred (p : Nf.elt PolyCtx.poly) : bool =
            let
              val fctx = Nf.fieldCtx k
              val g = PolyCtx.gcd fctx (p, PolyCtx.deriv (#ring fctx) p)
            in
              PolyCtx.degree g = 0 andalso
              ((ignore (Rnf.equation (k, p)); true) handle MathError.Error _ => false)
            end
          val tryU =
            if isDist uPos then
              case recPoly uPos of
                SOME p => if verifyIrred p then SOME (p, epsUnits) else NONE
              | NONE => NONE
            else NONE
        in
          case tryU of
            SOME res => SOME res
          | NONE =>
              let
                val maskOpt =
                  if m > 6 then NONE
                  else
                    let
                      val nMasks = IntInf.toInt (IntInf.<< (oneI, Word.fromInt (m - 1)))
                      fun tryMask mask =
                        if mask >= nMasks then NONE
                        else
                          let
                            val sRoots = Vector.tabulate (m, fn i =>
                              if i = 0 then Vector.sub (uPos, 0)
                              else if (mask div (IntInf.toInt (powInf (twoI, i - 1)))) mod 2 = 1 then
                                RealBall.neg (Vector.sub (uPos, i))
                              else Vector.sub (uPos, i))
                            val sSum = Vector.foldl (fn (rt, s) => RealBall.add wp (s, rt)) RealBall.zero sRoots
                          in
                            case lllRecognizeInOk (wp, k, RealBall.neg sSum) of
                              NONE => tryMask (mask + 1)
                            | SOME _ =>
                                (case recPoly sRoots of
                                   SOME p => if verifyIrred p then SOME (p, epsUnits) else tryMask (mask + 1)
                                 | NONE => tryMask (mask + 1))
                          end
                    in
                      tryMask 1
                    end
              in
                case maskOpt of
                  SOME res => SOME res
                | NONE =>
                    if isDist vR then
                      case recPoly vR of
                        SOME p => if verifyIrred p then SOME (p, epsUnits) else NONE
                      | NONE => NONE
                    else NONE
              end
        end
      val a1Init = computeA1 initPrec
      val (rawPoly, rawUnits) =
        case tryRecognize (initPrec, a1Init) of
          SOME res => res
        | NONE =>
            let
              val maxA = Vector.foldl (fn (a, acc) =>
                let val v = Real.abs (RealBall.toReal a) in
                  if Real.isFinite v then Real.max (acc, v) else acc
                end) 1.0 a1Init
              val maxAClamp = Real.min (maxA, 256.0)
              val precHigh = Int.min (2048, Int.max (initPrec + 128, 192 + 5 * m * Real.ceil maxAClamp))
              val a1High = computeA1 precHigh
            in
              case tryRecognize (precHigh, a1High) of
                SOME res => res
              | NONE =>
                  MathError.raiseError (MathError.Precision, "Bnr.starkCyclicRel",
                    "failed to recognize Stark class polynomial over O_K")
            end
      val outUnits = List.map (fn u => RealBall.add precReq (u, RealBall.zero)) rawUnits
    in
      {relPoly = rawPoly, units = outUnits}
    end

  fun shrinkAbsPoly (p : IntPoly.t) : IntPoly.t =
    let
      val d = IntPoly.degree p
      val discBits = MathBits.bitLength (IntInf.abs (IntPoly.disc p))
    in
      if discBits <= 80 andalso d <= 6 then
        (#1 (Nf.polRedBest p) handle MathError.Error _ => p)
      else if d <= 8 then
        let
          val cands = Nf.polRedOrd p handle MathError.Error _ => []
        in
          List.foldl (fn (q, b) =>
            if IntPoly.degree q = d andalso
               IntInf.< (IntInf.abs (IntPoly.disc q), IntInf.abs (IntPoly.disc b)) then q
            else b) p cands
        end
      else p
    end

  fun reduceRelPolyFast (k : Nf.t, pRel : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val {absPoly, ...} = Rnf.equation (k, pRel)
      val discBits = MathBits.bitLength (IntInf.abs (IntPoly.disc absPoly))
    in
      if discBits <= 64 andalso IntPoly.degree absPoly <= 4 then
        (Rnf.polRedBest (k, pRel) handle MathError.Error _ => pRel)
      else pRel
    end

  fun ratCyclicPoly (fIdl : Ideal.t, arch : bool vector, rComp : t, hComp : AbelianGroup.subgroup)
        : IntPoly.t =
    let
      val k = #k rComp
      val fNorm = Rational.num (Ideal.norm (k, fIdl))
      val deg = IntInf.toInt (subIndex hComp)
    in
      if deg <= 1 then IntPoly.x
      else if IntInf.<= (fNorm, oneI) then IntPoly.x
      else if IntInf.> (fNorm, IntInf.fromInt 100000) then
        let val relP = Rnf.kummer (#bnf rComp, (fIdl, arch), hComp) in
          #absPoly (Rnf.equation (k, relP))
        end
      else
        let
          val isReal = not (Vector.sub (arch, 0))
          val sps = SpecialPoly.subcyclo (fNorm, deg)
          val kBnf = #bnf rComp
          val matchOpt = List.find (fn sp =>
            let
              val okReal = (not isReal) orelse (PolyFactor.sturmCount (RatPoly.fromIntPoly sp, NONE) = deg)
            in
              if not okReal then false
              else
                let
                  val relP = Vector.map (fn c => fromIntElt (k, c)) (IntPoly.toCoeffs sp)
                  val ng = Rnf.normGroup (kBnf, (fIdl, arch), relP)
                in
                  #hnfRows ng = #hnfRows hComp
                end
            end) sps
        in
          case matchOpt of
            SOME p => #1 (Nf.polRedBest p)
          | NONE =>
              let
                val relP = Rnf.kummer (kBnf, (fIdl, arch), hComp)
              in
                #absPoly (Rnf.equation (k, relP))
              end
        end
    end

  fun checkTotallyRealClassField (oper : string, r : t, subOpt : AbelianGroup.subgroup option)
        : Ideal.modulus * AbelianGroup.subgroup =
    let
      val k = #k r
      val (_, r2) = Nf.sign k
      val () =
        if r2 <> 0 then
          MathError.raiseError (MathError.Domain, oper,
            "base field must be totally real for Stark units")
        else ()
      val grp = #group r
      val sub =
        case subOpt of
          NONE => trivialSubgroup grp
        | SOME s => #1 (normalizeSubgroup (oper, grp, s))
      val condMod as (_, arch0) = conductor (r, SOME sub)
      val () =
        if Vector.exists (fn b => b) arch0 then
          MathError.raiseError (MathError.Domain, oper,
            "class field must be totally real for Stark units")
        else ()
    in
      (condMod, sub)
    end

  fun stark (prec : int) (r : t, subOpt : AbelianGroup.subgroup option) : IntPoly.t list =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Bnr.stark", "precision must be positive")
        else ()
      val (_, sub) = checkTotallyRealClassField ("Bnr.stark", r, subOpt)
      val k = #k r
      val n = Nf.degree k
    in
      if subIndex sub = oneI then []
      else
        let
          val comps = primaryCyclicQuotients (r, sub)
        in
          List.map (fn (rComp, hComp, mDeg) =>
            if n = 1 then
              let val (fC, archC) = #modl rComp in
                ratCyclicPoly (fC, archC, rComp, hComp)
              end
            else
              let
                val {relPoly, ...} = starkCyclicRel (prec, rComp, hComp, mDeg)
                val {absPoly, ...} = Rnf.equation (k, relPoly)
              in
                shrinkAbsPoly absPoly
              end) comps
        end
    end

  fun starkUnit (prec : int) (r : t, subOpt : AbelianGroup.subgroup option) : RealBall.t list =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Bnr.starkUnit", "precision must be positive")
        else ()
      val (_, sub) = checkTotallyRealClassField ("Bnr.starkUnit", r, subOpt)
      val k = #k r
      val n = Nf.degree k
    in
      if subIndex sub = oneI then [RealBall.one]
      else
        let
          val comps = primaryCyclicQuotients (r, sub)
        in
          List.concat (List.map (fn (rComp, hComp, mDeg) =>
            if n = 1 then
              let
                val (fC, archC) = #modl rComp
                val pAbs = ratCyclicPoly (fC, archC, rComp, hComp)
                val pRel = Vector.map (fn c => fromIntElt (k, c)) (IntPoly.toCoeffs pAbs)
                val absL = Nf.init {poly = pAbs, prec = Int.max (prec, 128), partialMaxOrder = true}
                val _ = pRel
                val rts = Nf.roots absL
              in
                List.tabulate (Vector.length rts, fn i => ComplexBall.re (Vector.sub (rts, i)))
              end
            else
              #units (starkCyclicRel (prec, rComp, hComp, mDeg))) comps)
        end
    end

  (* ---- Class field construction: Kummer tower + Stark ---- *)

  fun kummerTowerRel (baseBnf : Bnf.t, rComp : t, hComp : AbelianGroup.subgroup, l : IntInf.int,
                      aExp : int) : Nf.elt PolyCtx.poly =
    let
      val k = #k rComp
      val modl as (fIdl, archMask) = #modl rComp
    in
      if aExp <= 1 then
        Rnf.kummer (baseBnf, modl, hComp)
      else
        let
          val grp = #group rComp
          val cyc = AbelianGroup.invariants grp
          val kRank = List.length cyc
          val psi =
            let
              val mFull = powInf (l, aExp)
              val chars = charList (rComp, hComp, NONE)
            in
              case List.find (fn c => AbelianGroup.charOrder (grp, c) = mFull) chars of
                SOME c => c
              | NONE => MathError.raiseError (MathError.Domain, "Bnr.kummerTowerRel",
                          "expected cyclic prime-power quotient")
            end
          val lPower = powInf (l, aExp)
          val diagCyc = IntMat.diagonal (Vector.fromList cyc)
          val psiRow = IntMat.fromRows (Vector.fromList [Vector.tabulate (kRank, fn j =>
            let val ej = List.tabulate (kRank, fn i => if i = j then oneI else zeroI) in
              IntInf.mod (Rational.num (Rational.* (AbelianGroup.charEvalRational (grp, psi, ej),
                Rational.fromIntInf lPower)), lPower)
            end)])
          val h1Sub =
            case solveCongruenceModM (psiRow, Vector.fromList [zeroI], l) of
              SOME (_, kerHnf) =>
                hnfModDiag (Vector.foldr (op ::) [] (IntMat.toCols kerHnf), cyc)
            | NONE => MathError.raiseError (MathError.Singular, "Bnr.kummerTowerRel",
                        "failed to build index-l subgroup")
          val p1 = Rnf.kummer (baseBnf, modl, h1Sub)
          val r1Ext = Rnf.init (k, p1)
          val k1 = Rnf.absNf r1Ext
          val bnf1 = Bnf.init {poly = Nf.pol k1, prec = 128, tech = NONE}
          val f1 = Rnf.idealRelToAbs (r1Ext, Rnf.idealUp (r1Ext, fIdl))
          val (r1SigK, _) = Nf.sign k
          val (r1SigK1, _) = Nf.sign k1
          val thetaKInK1 = Rnf.eltRelToAbs (r1Ext, Rnf.eltUp (r1Ext, Nf.algToBasis (k, RatPoly.x)))
          val arch1 =
            if r1SigK1 = 0 then Vector.fromList []
            else
              let
                val rootsK = Nf.roots k
                val embsK1 = Nf.eltEmbed 128 (k1, thetaKInK1)
              in
                Vector.tabulate (r1SigK1, fn i =>
                  let
                    val z = ComplexBall.re (Vector.sub (embsK1, i))
                    fun findBest (j, bestJ, bestD) =
                      if j >= r1SigK then bestJ
                      else
                        let val d = RealBall.abs (RealBall.sub 128 (z,
                          ComplexBall.re (Vector.sub (rootsK, j)))) in
                          if RealBall.provablyLt (d, bestD) then findBest (j + 1, j, d)
                          else findBest (j + 1, bestJ, bestD)
                        end
                    val parentIdx = findBest (1, 0, RealBall.abs (RealBall.sub 128 (z,
                      ComplexBall.re (Vector.sub (rootsK, 0)))))
                  in
                    Vector.sub (archMask, parentIdx)
                  end)
              end
          val rNext = init (bnf1, (f1, arch1), true)
          val gsNext = ensureGens rNext
          val rankNext = List.length gsNext
          val normCols = List.map (fn g =>
            let
              val gRel = Rnf.idealAbsToRel (r1Ext, g)
              val nIdl = Rnf.idealNormRel (r1Ext, gRel)
            in
              Vector.fromList (#coords (isPrincipal (rComp, nIdl)))
            end) gsNext
          val hMatK = IntMat.fromCols (#hnfRows hComp)
          val mNorm = if rankNext = 0 then IntMat.zero (kRank, 0)
                      else IntMat.fromCols (Vector.fromList normCols)
          val sys = IntMat.tabulate (kRank, rankNext + kRank, fn (row, col) =>
            if col < rankNext then IntMat.sub (mNorm, row, col)
            else IntInf.~ (IntMat.sub (hMatK, row, col - rankNext)))
          val ker = IntMat.rightKerInt sys
          val cycNext = AbelianGroup.invariants (#group rNext)
          val hNextCols = List.tabulate (IntMat.cols ker, fn c =>
            Vector.tabulate (rankNext, fn i => IntMat.sub (ker, i, c)))
          val hNext = hnfModDiag (hNextCols, cycNext)
          val pTop = kummerTowerRel (bnf1, rNext, hNext, l, aExp - 1)
          val rTopExt = Rnf.init (k1, pTop)
          val kTop = Rnf.absNf rTopExt
          val thetaKInTop = Rnf.eltRelToAbs (rTopExt, Rnf.eltUp (rTopExt, thetaKInK1))
          val nK = Nf.degree k
          val mTop = IntInf.toInt lPower
          val nm = nK * mTop
          val tPows = Vector.tabulate (nK, fn i =>
            Nf.eltPow (kTop, thetaKInTop, IntInf.fromInt i))
          fun tryPrim (a : Nf.elt) : Nf.elt PolyCtx.poly option =
            let
              val aPows = Vector.tabulate (mTop + 1, fn j =>
                Nf.eltPow (kTop, a, IntInf.fromInt j))
              val cols = Vector.tabulate (nm, fn colIdx =>
                let
                  val j = colIdx div nK
                  val i = colIdx mod nK
                in
                  Nf.toCoords (Nf.eltMul (kTop, Vector.sub (tPows, i), Vector.sub (aPows, j)))
                end)
              val mat = RatMat.fromRows (Vector.tabulate (nm, fn rIdx =>
                Vector.tabulate (nm, fn cIdx => Vector.sub (Vector.sub (cols, cIdx), rIdx))))
              val rhs = RatMat.fromRows (Vector.tabulate (nm, fn rIdx =>
                Vector.fromList [Vector.sub (Nf.toCoords (Vector.sub (aPows, mTop)), rIdx)]))
            in
              case RatMat.solveRightOpt (mat, rhs) of
                NONE => NONE
              | SOME solMat =>
                  let
                    val cs = List.tabulate (mTop, fn j =>
                      let
                        val qPoly = RatPoly.fromCoeffs (Vector.tabulate (nK, fn i =>
                          RatMat.sub (solMat, j * nK + i, 0)))
                      in
                        Nf.eltSub (k, Nf.zero k, Nf.algToBasis (k, qPoly))
                      end)
                    val pCand = Vector.fromList (cs @ [Nf.one k])
                  in
                    SOME (reduceRelPolyFast (k, pCand))
                  end
            end
          val thetaTop = Nf.algToBasis (kTop, RatPoly.x)
        in
          case tryPrim thetaTop of
            SOME p => p
          | NONE =>
              let
                fun search (c : int) =
                  if c > 1000 then
                    MathError.raiseError (MathError.Budget, "Bnr.kummerTowerRel",
                      "failed to find primitive element for Kummer tower")
                  else
                    let
                      val cand = Nf.eltAdd (kTop, thetaTop,
                        Nf.eltMul (kTop, fromIntElt (kTop, IntInf.fromInt c), thetaKInTop))
                    in
                      case tryPrim cand of
                        SOME p => p
                      | NONE => search (c + 1)
                    end
              in
                search 1
              end
        end
    end

  fun classField (r : t, subOpt : AbelianGroup.subgroup option) : Nf.elt PolyCtx.poly list =
    let
      val grp = #group r
      val sub =
        case subOpt of
          NONE => trivialSubgroup grp
        | SOME s => #1 (normalizeSubgroup ("Bnr.classField", grp, s))
      val k = #k r
      val n = Nf.degree k
      val (_, r2) = Nf.sign k
    in
      if subIndex sub = oneI then []
      else
        let
          val comps = primaryCyclicQuotients (r, sub)
        in
          List.map (fn (rComp, hComp, mDeg) =>
            let
              val (fC, archC) = #modl rComp
              val isRealCF = (r2 = 0) andalso not (Vector.exists (fn b => b) archC)
              val {factors, ...} = FactorInt.factorInt mDeg
              val (l, aExp) = List.hd factors
            in
              if n = 1 then
                let val pAbs = ratCyclicPoly (fC, archC, rComp, hComp) in
                  Vector.map (fn c => fromIntElt (k, c)) (IntPoly.toCoeffs pAbs)
                end
              else if isRealCF then
                let
                  val nF = Rational.num (Ideal.norm (k, fC))
                  val condEst = IntInf.* (IntInf.abs (Nf.fieldDisc k), nF)
                  val useKummerDirect =
                    (n >= 3 andalso ((l = twoI andalso aExp = 1) orelse IntInf.> (condEst, IntInf.fromInt 1000)))
                    orelse IntInf.> (condEst, IntInf.fromInt 10000)
                    orelse IntInf.> (nF, IntInf.fromInt 25000)
                  val starkOpt =
                    if useKummerDirect then NONE
                    else
                      SOME (reduceRelPolyFast (k, #relPoly (starkCyclicRel (96, rComp, hComp, mDeg))))
                      handle MathError.Error _ => NONE
                in
                  case starkOpt of
                    SOME pStark => pStark
                  | NONE => kummerTowerRel (#bnf rComp, rComp, hComp, l, aExp)
                end
              else
                kummerTowerRel (#bnf rComp, rComp, hComp, l, aExp)
            end) comps
        end
    end

  (* ---- isGalois (using classField fallback when K/Q is not Galois) ---- *)

  fun isGalois (r : t, subgroup : AbelianGroup.subgroup) : bool =
    let
      val k = #k r
      val grp = #group r
      val (normSub, _) = normalizeSubgroup ("Bnr.isGalois", grp, subgroup)
    in
      if subIndex normSub = oneI then
        List.length (Nf.galoisConj k) = Nf.degree k
      else
        let
          val autos = Nf.galoisConj k
          val degK = Nf.degree k
        in
          if List.length autos = degK then
            let
              val m0 as (f0, arch0) = conductor (r, SOME normSub)
              val r0 = init (#bnf r, m0, true)
              val h0 = projectSubgroup (r, normSub, r0)
              val (_, h0Mat) = normalizeSubgroup ("Bnr.isGalois", #group r0, h0)
              val f0Inv = List.all (fn auto => applyAutoToIdeal (k, auto, f0) = f0) autos
            in
              if not f0Inv then false
              else
                let
                  val (r1, _) = Nf.sign k
                  val archInv = List.all (fn auto =>
                    let val perm = autoRealPermutation (k, auto) in
                      let
                        fun chk i =
                          if i >= r1 then true
                          else Vector.sub (arch0, i) = Vector.sub (arch0, Vector.sub (perm, i))
                               andalso chk (i + 1)
                      in
                        chk 0
                      end
                    end) autos
                in
                  if not archInv then false
                  else
                    List.all (fn auto =>
                      let
                        val mAuto = galoisMatrix (r0, auto)
                        val prod = IntMat.mul (mAuto, h0Mat)
                      in
                        List.all (fn col => isInSubgroup (h0Mat, col))
                          (Vector.foldr (op ::) [] (IntMat.toCols prod))
                      end) autos
                end
            end
          else
            (* Base field K/Q is not Galois; L/Q can still be Galois if K^gal <= L *)
            let
              val degRel = IntInf.toInt (subIndex normSub)
              val totalDeg = degK * degRel
            in
              if totalDeg > 24 then false
              else
                let
                  val pols = classField (r, SOME normSub)
                in
                  case pols of
                    [] => false
                  | p0 :: rest =>
                      let
                        val fctx = Nf.fieldCtx k
                        fun compositumRel (pa : Nf.elt PolyCtx.poly, pb : Nf.elt PolyCtx.poly) =
                          let
                            val da = PolyCtx.degree pa
                            val db = PolyCtx.degree pb
                            val deg = da * db
                            val xs = Vector.tabulate (deg + 1, fn i => fromIntElt (k, IntInf.fromInt i))
                            fun tryC (cInt : int) =
                              if cInt > 1000 then
                                MathError.raiseError (MathError.Budget, "Bnr.isGalois",
                                  "failed to find squarefree relative compositum")
                              else
                                let
                                  val cElt = fromIntElt (k, IntInf.fromInt cInt)
                                  val ys = Vector.map (fn x0 =>
                                    let
                                      (* pb(x0 - c * y) in y *)
                                      val arg = Vector.fromList [x0, Nf.eltSub (k, Nf.zero k, cElt)]
                                      fun evalPb (j, acc) =
                                        if j < 0 then acc
                                        else
                                          let
                                            val cj = Vector.fromList [Vector.sub (pb, j)]
                                          in
                                            evalPb (j - 1, PolyCtx.add (#ring fctx)
                                              (PolyCtx.mul (#ring fctx) (acc, arg), cj))
                                          end
                                      val qy = evalPb (db, Vector.fromList [])
                                    in
                                      PolyCtx.resultant fctx (pa, qy)
                                    end) xs
                                  val rPoly = PolyCtx.interpolate fctx (xs, ys)
                                  val g = PolyCtx.gcd fctx (rPoly, PolyCtx.deriv (#ring fctx) rPoly)
                                in
                                  if PolyCtx.degree g = 0 then rPoly
                                  else tryC (cInt + 1)
                                end
                          in
                            tryC 1
                          end
                        val pAll = List.foldl (fn (p, acc) => compositumRel (acc, p)) p0 rest
                        val {absPoly, ...} = Rnf.equation (k, pAll)
                        val absL = Nf.init {poly = absPoly, prec = 128, partialMaxOrder = true}
                      in
                        List.length (Nf.galoisConj absL) = Nf.degree absL
                      end
                end
            end
        end
    end

  (* ---- Grunwald-Wang: nfgrunwaldwang ---- *)

  fun grunwaldWang ({baseNf, localExps, degree}
        : {baseNf : Nf.t, localExps : (Nf.prime_ideal * int) list, degree : int})
        : Nf.elt PolyCtx.poly =
    let
      val k = baseNf
      val () =
        if degree < 1 then
          MathError.raiseError (MathError.Domain, "Bnr.grunwaldWang", "degree must be >= 1")
        else ()
      val () = List.app (fn (pr, di) =>
        if Vector.length (Nf.toCoords (#gen pr)) <> Nf.degree k then
          MathError.raiseError (MathError.DimensionMismatch, "Bnr.grunwaldWang",
            "local prime ideal does not match base field degree")
        else if di < 1 orelse degree mod di <> 0 then
          MathError.raiseError (MathError.Domain, "Bnr.grunwaldWang",
            "local degree must be >= 1 and divide total degree")
        else ()) localExps
    in
      if degree = 1 then Vector.fromList [Nf.zero k, Nf.one k]
      else
        let
          val baseBnf = Bnf.init {poly = Nf.pol k, prec = 128, tech = NONE}
          val (r1, _) = Nf.sign k
          val archZero = Vector.tabulate (r1, fn _ => false)
          val {factors = degFacs, ...} = FactorInt.factorInt (IntInf.fromInt degree)
          fun mergeLocal (l : IntInf.int) : (Nf.prime_ideal * int) list =
            let
              fun addPair ((pr, d), acc) =
                let
                  val vl =
                    case MathBits.valuation (IntInf.fromInt d, l) of
                      SOME (v, _) => v
                    | NONE => 0
                in
                  if vl = 0 then acc
                  else
                    let
                      val req = IntInf.toInt (powInf (l, vl))
                      fun ins [] = [(pr, req)]
                        | ins ((pr2, r2) :: rest) =
                            if samePrime (k, pr, pr2) then (pr2, Int.max (req, r2)) :: rest
                            else (pr2, r2) :: ins rest
                    in
                      ins acc
                    end
                end
            in
              List.foldl addPair [] localExps
            end
          fun localGroupImages (r : t, fIdl : Ideal.t, pr : Nf.prime_ideal)
                : IntInf.int list list =
            let
              val e = if isIntegralOneIdl fIdl then 0 else Ideal.valAt (k, fIdl, pr)
            in
              if e = 0 then
                [#coords (isPrincipal (r, Ideal.fromPrime (k, pr)))]
              else
                let
                  val prIdl = Ideal.fromPrime (k, pr)
                  val peIdl = Ideal.pow (k, prIdl, IntInf.fromInt e)
                  val bidPr = Ideal.star (k, (peIdl, archZero))
                  val otherCongs = List.mapPartial (fn (pr2, e2) =>
                    if samePrime (k, pr2, pr) then NONE else SOME (pr2, e2, Nf.one k)) (#fFacs r)
                  val uImgs = List.map (fn g =>
                    let
                      val gLift =
                        if List.null otherCongs then g
                        else Ideal.chinese (k, (pr, e, g) :: otherCongs, NONE)
                    in
                      coordsOfPrincipalElt (r, gLift)
                    end) (Ideal.bidGens bidPr)
                  (* Uniformizer at pr congruent to 1 mod f / pr^e; bIdl = (piLift) / pr is already coprime to f *)
                  val piRaw =
                    case Nf.eltVal (k, #gen pr, pr) of
                      SOME 1 => #gen pr
                    | _ => Ideal.appr (k, prIdl)
                  val piLift =
                    if List.null otherCongs then piRaw
                    else Ideal.chinese (k, (pr, e + 1, piRaw) :: otherCongs, NONE)
                  val bIdl = Ideal.divI (k, Ideal.hnf (k, [piLift]), prIdl)
                  val frobCoords = #coords (isPrincipal (r, bIdl))
                in
                  frobCoords :: uImgs
                end
            end
          fun solvePrimePower (l : IntInf.int, aExp : int) : Nf.elt PolyCtx.poly =
            let
              val qPow = powInf (l, aExp)
              val reqs = mergeLocal l
              val reqPrimes = List.map #1 reqs
              fun tryModulus (fIdl : Ideal.t) : Nf.elt PolyCtx.poly option =
                let
                  val r = init (baseBnf, (fIdl, archZero), false)
                  val grp = #group r
                  val cyc = AbelianGroup.invariants grp
                  val rRank = List.length cyc
                in
                  if rRank = 0 orelse IntInf.rem (List.last cyc, qPow) <> zeroI then NONE
                  else
                    let
                      val locData = List.map (fn (pr, dReq) =>
                        (dReq, localGroupImages (r, fIdl, pr))) reqs
                      fun satisfiesChi (chi : ray_char) : bool =
                        AbelianGroup.charOrder (grp, chi) = qPow andalso
                        List.all (fn (dReq, imgs) =>
                          let
                            val locOrd = List.foldl (fn (v, acc) =>
                              let
                                val q = AbelianGroup.charEvalRational (grp, chi, v)
                                val ordV = Rational.den q
                              in
                                lcmInf (acc, ordV)
                              end) oneI imgs
                          in
                            IntInf.rem (locOrd, IntInf.fromInt dReq) = zeroI
                          end) locData
                      val cycVec = Vector.fromList cyc
                      val steps = Vector.tabulate (rRank, fn i =>
                        let val di = Vector.sub (cycVec, i) in
                          IntInf.quot (di, gcdInf (di, qPow))
                        end)
                      val maxExps = Vector.tabulate (rRank, fn i =>
                        IntInf.toInt (gcdInf (Vector.sub (cycVec, i), qPow)))
                      fun buildCand (coords : int list) : ray_char =
                        List.tabulate (rRank, fn i =>
                          IntInf.mod (IntInf.* (IntInf.fromInt (List.nth (coords, i)),
                                                Vector.sub (steps, i)),
                                      Vector.sub (cycVec, i)))
                      val basisCands = List.tabulate (rRank, fn i =>
                        buildCand (List.tabulate (rRank, fn j => if i = j then 1 else 0)))
                      val pairCands = List.concat (List.tabulate (rRank, fn i =>
                        List.tabulate (rRank - i - 1, fn off =>
                          let val j = i + 1 + off in
                            buildCand (List.tabulate (rRank, fn t =>
                              if t = i orelse t = j then 1 else 0))
                          end)))
                      fun randCands (cnt : int, rng : Random.gen, acc : ray_char list) =
                        if cnt <= 0 then List.rev acc
                        else
                          let
                            fun mk (i, g, cs) =
                              if i >= rRank then (buildCand (List.rev cs), g)
                              else
                                let val (v, g') = Random.int (0, Vector.sub (maxExps, i) - 1) g in
                                  mk (i + 1, g', v :: cs)
                                end
                            val (c, rng') = mk (0, rng, [])
                          in
                            randCands (cnt - 1, rng', c :: acc)
                          end
                      val cands = basisCands @ pairCands @ randCands (64, Random.fromSeed 0w777, [])
                    in
                      case List.find satisfiesChi cands of
                        NONE => NONE
                      | SOME chi =>
                          let
                            val hSub = AbelianGroup.charKer (grp, chi)
                            val cfs = classField (r, SOME hSub)
                          in
                            case cfs of
                              [p] => SOME p
                            | _ => NONE
                          end
                    end
                end
              val okIdl = Ideal.fromInt (k, oneI)
              val auxPrimes =
                let
                  val maxP = 400
                  fun collect (pInt : int, acc : Ideal.t list) =
                    if pInt > maxP orelse List.length acc >= 24 then acc
                    else
                      let val p = IntInf.fromInt pInt in
                        if not (Prime.isPrime p) then collect (pInt + 1, acc)
                        else
                          let
                            val prs = Ideal.primeDec (k, p, NONE)
                            val good = List.filter (fn pr =>
                              not (List.exists (fn q => samePrime (k, q, pr)) reqPrimes) andalso
                              IntInf.rem (IntInf.- (powInf (p, #f pr), oneI), qPow) = zeroI) prs
                            val idls = List.map (fn pr => Ideal.fromPrime (k, pr)) good
                          in
                            collect (pInt + 1, acc @ idls)
                          end
                      end
                in
                  collect (2, [])
                end
              val ramIdls =
                let
                  val twoPrs = List.filter (fn pr => #p pr = l) reqPrimes
                in
                  List.concat (List.map (fn pr =>
                    let
                      val prIdl = Ideal.fromPrime (k, pr)
                      val maxPow = #e pr * (aExp + 3) + 1
                    in
                      List.tabulate (maxPow, fn idx =>
                        Ideal.pow (k, prIdl, IntInf.fromInt (idx + 1)))
                    end) twoPrs)
                end
              fun tryList [] = NONE
                | tryList (f :: rest) =
                    case tryModulus f of
                      SOME p => SOME p
                    | NONE => tryList rest
              val singleCands = okIdl :: auxPrimes
              val pairCands =
                case auxPrimes of
                  p0 :: rest => List.map (fn p1 => Ideal.mul (k, p0, p1)) rest
                | [] => []
              val ramCands =
                let
                  val singleRam = List.concat (List.map (fn rIdl =>
                    rIdl :: List.map (fn qIdl => Ideal.mul (k, rIdl, qIdl))
                             (List.take (auxPrimes, Int.min (4, List.length auxPrimes)))) ramIdls)
                  val twoPrs = List.filter (fn pr => #p pr = l) reqPrimes
                  val jointRam =
                    if List.length twoPrs < 2 then []
                    else
                      let
                        val prodPrs = List.foldl (fn (pr, acc) =>
                          Ideal.mul (k, acc, Ideal.fromPrime (k, pr))) okIdl twoPrs
                        val maxPowJ = aExp + 4
                      in
                        List.tabulate (maxPowJ, fn idx =>
                          Ideal.pow (k, prodPrs, IntInf.fromInt (idx + 1)))
                      end
                in
                  singleRam @ jointRam
                end
            in
              case tryList (singleCands @ pairCands @ ramCands) of
                SOME p => p
              | NONE =>
                  MathError.raiseError (MathError.Unsupported, "Bnr.grunwaldWang",
                    "failed to construct Grunwald-Wang extension")
            end
          val fctx = Nf.fieldCtx k
          fun relCompositum (pa : Nf.elt PolyCtx.poly, pb : Nf.elt PolyCtx.poly)
                : Nf.elt PolyCtx.poly =
            let
              val da = PolyCtx.degree pa
              val db = PolyCtx.degree pb
              val deg = da * db
              val xs = Vector.tabulate (deg + 1, fn i => fromIntElt (k, IntInf.fromInt i))
              fun tryC (cInt : int) =
                if cInt > 1000 then
                  MathError.raiseError (MathError.Budget, "Bnr.grunwaldWang",
                    "failed to find squarefree relative compositum")
                else
                  let
                    val cElt = fromIntElt (k, IntInf.fromInt cInt)
                    val ys = Vector.map (fn x0 =>
                      let
                        val arg = Vector.fromList [x0, Nf.eltSub (k, Nf.zero k, cElt)]
                        fun evalPb (j, acc) =
                          if j < 0 then acc
                          else
                            let val cj = Vector.fromList [Vector.sub (pb, j)] in
                              evalPb (j - 1, PolyCtx.add (#ring fctx)
                                (PolyCtx.mul (#ring fctx) (acc, arg), cj))
                            end
                        val qy = evalPb (db, Vector.fromList [])
                      in
                        PolyCtx.resultant fctx (pa, qy)
                      end) xs
                    val rPoly = PolyCtx.interpolate fctx (xs, ys)
                    val g = PolyCtx.gcd fctx (rPoly, PolyCtx.deriv (#ring fctx) rPoly)
                  in
                    if PolyCtx.degree g = 0 then reduceRelPolyFast (k, rPoly)
                    else tryC (cInt + 1)
                  end
            in
              tryC 1
            end
          val partPols = List.map solvePrimePower degFacs
        in
          case partPols of
            [] => Vector.fromList [Nf.zero k, Nf.one k]
          | [p] => p
          | p0 :: rest => List.foldl (fn (p, acc) => relCompositum (acc, p)) p0 rest
        end
    end
end
