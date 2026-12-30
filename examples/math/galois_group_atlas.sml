(* Standalone Rune-only example: Galois Group Atlas, BSGS Subgroup Lattices,
   Dixon-Schneider Character Tables, & Artin L-Series:
     - Fieker-Kluners Stauduhar Galois groups (`GaloisFk` in `lib/math/nf`)
       across degrees 3 to 8: x^3 - 2 (S_3, 3T2, order 6), x^4 - 2 (D_4, 4T3,
       order 8), x^4 + x + 1 (S_4, 4T5, order 24), x^5 - 2 (F_20, 5T3, order
       20), x^7 - 7x + 3 (PSL_2(F_7), 7T5, order 168, simple non-solvable),
       and Frohlich's totally complex Q_8 field x^8 + 72x^6 + 180x^4 + 144x^2
       + 36 (Q_8, 8T5, order 8), plus certified fixed subfields via
       `GaloisFk.galoisSubfields` and `GaloisFk.fixedSubfield`
     - BSGS subgroup lattices, conjugacy classes, normal subgroups, and
       derived series (`PermGroup`, `PermSubgroups` in `lib/math/group`),
       explicitly certifying the Fundamental Theorem of Galois Theory
       (overgroups of Stab_G(1) in exact bijection with fixed subfields) and
       the non-isomorphism of D_4 vs Q_8
     - Dixon-Schneider ordinary character tables (`CharTable` in `lib/math/rep`)
       for S_3, D_4, Q_8, F_20, and S_4, certifying first & second character
       orthogonality relations, Burnside's sum d_i^2 = |G|, Frobenius-Schur
       indicators, and rational Schur indices distinguishing D_4 (nu_2 = +1,
       m_Q = 1) from Q_8 (nu_2 = -1, m_Q = 2)
     - Artin representations and analytic Artin L-series (`ArtinRep` in
       `lib/math/nf` + `LSeries` in `lib/math/realinf`) for S_3, D_4, S_4,
       and Frohlich's Q_8 field: exact Conductor-Discriminant Formula
       prod N(rho)^(dim rho) = |disc(L)| and N(permRep) = |disc(K)| against
       `Nf.disc`, Frobenius-Schur indicators, exact global Artin root numbers
       (including Frohlich's symplectic W = -1 forcing L(rho_2, 1/2) = 0!),
       local Euler factors at ramified & unramified primes, and certified
       `LSeries.checkFeq` functional equation residuals < -20 bits
     - Validated SVG 2 2-panel subgroup-lattice & Artin L-series figure +
       JSON + Markdown report export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure GaloisGroupAtlasExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure RB = RealBall
  structure CB = ComplexBall
  structure IP = IntPoly
  structure RP = RatPoly
  structure GB = GroupBudget
  structure PG = PermGroup
  structure PS = PermSubgroups
  structure NB = NcalgBudget
  structure CT = CharTable
  structure GF = GaloisFk
  structure AR = ArtinRep
  structure LS = LSeries

  fun z (n : int) : Z.int = Z.fromInt n

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("galois_group_atlas failed: " ^ msg)

  fun descPoly (cs : int list) : IP.t =
    IP.fromDescCoeffs (List.map z cs)

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun sortIntInfs (xs : Z.int list) : Z.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if Z.<= (x, y) then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun fmtSigned (n : int) : string =
    if n < 0 then "-" ^ Int.toString (Int.~ n) else Int.toString n

  fun fmtIntList (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map fmtSigned xs) ^ "]"

  fun fmtZList (xs : Z.int list) : string =
    "[" ^ String.concatWith ", " (List.map Z.toString xs) ^ "]"

  fun fmtIntPoly (p : IP.t) : string =
    let
      val d = IP.degree p
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let val c = IP.coeff (p, i) in
            if c = z 0 then collect (i - 1, acc)
            else
              let
                val neg = Z.< (c, z 0)
                val ac = Z.abs c
                val mag =
                  if i = 0 then Z.toString ac
                  else
                    let val vp = if i = 1 then "x" else "x^" ^ Int.toString i in
                      if ac = z 1 then vp else Z.toString ac ^ "*" ^ vp
                    end
              in
                collect (i - 1, (neg, mag) :: acc)
              end
          end
      val terms = List.rev (collect (d, []))
      fun join ([], _) = "0"
        | join ((neg, mag) :: rest, true) =
            (if neg then "-" else "") ^ mag ^ joinRest rest
        | join (ts, false) = joinRest ts
      and joinRest [] = ""
        | joinRest ((neg, mag) :: rest) =
            (if neg then " - " else " + ") ^ mag ^ joinRest rest
    in
      join (terms, true)
    end

  fun fmtRatPoly (varName : string, p : RP.t) : string =
    let
      val d = RP.degree p
      fun collect (i, acc) =
        if i > d then acc
        else
          let val c = RP.coeff (p, i) in
            if R.isZero c then collect (i + 1, acc)
            else
              let
                val neg = R.sign c < 0
                val ac = R.abs c
                val mag =
                  if i = 0 then R.toString ac
                  else
                    let val vp = if i = 1 then varName else varName ^ "^" ^ Int.toString i in
                      if ac = R.one then vp else R.toString ac ^ "*" ^ vp
                    end
              in
                collect (i + 1, (neg, mag) :: acc)
              end
          end
      val terms = List.rev (collect (0, []))
      fun join ([], _) = "0"
        | join ((neg, mag) :: rest, true) =
            (if neg then "-" else "") ^ mag ^ joinRest rest
        | join (ts, false) = joinRest ts
      and joinRest [] = ""
        | joinRest ((neg, mag) :: rest) =
            (if neg then " - " else " + ") ^ mag ^ joinRest rest
    in
      join (terms, true)
    end

  fun fmtTid (tidOpt : (int * int) option) : string =
    case tidOpt of
      NONE => "unknown"
    | SOME (n, k) => Int.toString n ^ "T" ^ Int.toString k

  fun fmtDegrees (ds : (int * int) list) : string =
    String.concatWith ", "
      (List.map (fn (d, m) => Int.toString d ^ "^" ^ Int.toString m) ds)

  fun ballNearInt (label : string, b : CB.t, expected : int) : unit =
    let
      val diff = CB.abs 64 (CB.sub 64 (b, CB.fromInt expected))
      val up = BigFloat.toReal (BigFloat.ToPosInf, RB.mid diff) + Mag.toReal (RB.rad diff)
    in
      need (up < 1.0e~4, label ^ ": expected " ^ Int.toString expected
                         ^ ", err=" ^ Real.toString up)
    end

  fun intListJson (xs : int list) : Json.value =
    Json.Array (List.map Json.int xs)

  fun zListJson (xs : Z.int list) : Json.value =
    Json.Array (List.map Json.intInf xs)

  (* Verify that subfield polynomial gM(emb) = 0 mod f in Q[x]/(f). *)
  fun verifySubfieldEmbedding (fRat : RP.t, sf : GF.subfield_entry) : bool =
    let
      val gRat = RP.fromIntPoly (#poly sf)
      val emb = #embedding sf
      val d = RP.degree gRat
      fun evalMod (i, acc) =
        if i < 0 then acc
        else
          let
            val prod = RP.add (RP.mul (acc, emb), RP.const (RP.coeff (gRat, i)))
            val (_, rem) = RP.divRem (prod, fRat)
          in
            evalMod (i - 1, rem)
          end
    in
      d >= 1 andalso RP.isZero (evalMod (d, RP.zero))
    end

  (* Expand all distinct conjugate subgroups of a lattice node representative. *)
  fun expandConjugates (gBdg : GB.t, elts : Perm.t list,
                        rep : PG.t, expectedLen : int) : PG.t list =
    let
      fun hasGroup (h : PG.t, gs : PG.t list) : bool =
        List.exists (fn g => PG.equal (h, g)) gs
      fun go ([], acc) = List.rev acc
        | go (x :: xs, acc) =
            if List.length acc >= expectedLen then List.rev acc
            else
              let val c = PG.conjugateSubgroup gBdg (rep, x) in
                if hasGroup (c, acc) then go (xs, acc)
                else go (xs, c :: acc)
              end
      val conjs = go (elts, [rep])
    in
      need (List.length conjs = expectedLen,
            "conjugate subgroup count mismatch (expected "
            ^ Int.toString expectedLen ^ ", got " ^ Int.toString (List.length conjs) ^ ")");
      conjs
    end

  (* Verify Hasse diagram structural invariants of a subgroup lattice. *)
  fun verifySubgroupLattice (grp : PG.t, lat : PS.lattice_node vector) : unit =
    let
      val n = Vector.length lat
      val () = need (n >= 1, "empty subgroup lattice")
      val bot = Vector.sub (lat, 0)
      val top = Vector.sub (lat, n - 1)
      val () = need (#order bot = z 1 andalso #order top = PG.order grp,
                     "lattice bottom/top order mismatch")
      fun checkNode i =
        if i >= n then ()
        else
          let val nd = Vector.sub (lat, i) in
            need (#id nd = i, "lattice node id mismatch");
            need (Z.rem (PG.order grp, #order nd) = z 0, "Lagrange divisibility failed");
            need (List.all (fn p =>
                    p > i andalso p < n
                    andalso Z.rem (#order (Vector.sub (lat, p)), #order nd) = z 0
                    andalso List.exists (fn c => c = i) (#children (Vector.sub (lat, p))))
                    (#parents nd),
                  "lattice parent edge symmetry/divisibility failed");
            need (List.all (fn c =>
                    c >= 0 andalso c < i
                    andalso Z.rem (#order nd, #order (Vector.sub (lat, c))) = z 0
                    andalso List.exists (fn p => p = i) (#parents (Vector.sub (lat, c))))
                    (#children nd),
                  "lattice child edge symmetry/divisibility failed");
            checkNode (i + 1)
          end
    in
      checkNode 0
    end

  (* Independently verify first (row) and second (column) character orthogonality
     and Burnside's degree-square sum on a Dixon-Schneider character table. *)
  fun verifyCharTableStrict (label : string, tbl : Perm.t CT.t) : unit =
    let
      val () = need (CT.verifyOrthogonality tbl, label ^ ": CharTable.verifyOrthogonality failed")
      val ord = CT.groupOrder tbl
      val irreds = CT.irreducibles tbl
      val cls = CT.classes tbl
      val r = Vector.length irreds
      val () = need (r = Vector.length cls, label ^ ": #irreps <> #classes")

      (* Burnside sum_i chi_i(1)^2 = |G| *)
      val degSqSum =
        Vector.foldl (fn (chi, acc) =>
          let val d = CT.degree chi in
            need (R.isInt d andalso R.sign d > 0, label ^ ": non-positive/non-integer degree");
            let val di = R.num d in Z.+ (acc, Z.* (di, di)) end
          end) (z 0) irreds
      val () = need (degSqSum = ord, label ^ ": Burnside sum d_i^2 <> |G|")

      (* First orthogonality (row inner products): <chi_i, chi_j> = delta_{ij} *)
      fun chkRows (i, j) =
        if i >= r then ()
        else if j >= r then chkRows (i + 1, 0)
        else
          let
            val ip = CT.innerProduct (tbl, Vector.sub (irreds, i), Vector.sub (irreds, j))
            val want = if i = j then CT.cycOne else CT.cycZero
          in
            need (CT.cycEqual (ip, want), label ^ ": row orthogonality failed");
            chkRows (i, j + 1)
          end
      val () = chkRows (0, 0)

      (* Second orthogonality (column orthogonality):
         sum_i chi_i(C_a) * conj(chi_i(C_b)) = |C_G(C_a)| * delta_{ab} *)
      fun chkCols (a, b) =
        if a >= r then ()
        else if b >= r then chkCols (a + 1, 0)
        else
          let
            val sumAB =
              Vector.foldl (fn (chi, acc) =>
                let
                  val va = CT.valueAtClass (chi, a)
                  val vb = CT.cycConj (CT.valueAtClass (chi, b))
                in
                  CT.cycAdd (acc, CT.cycMul (va, vb))
                end) CT.cycZero irreds
            val want =
              if a = b then CT.cycFromRat (R.fromIntInf (#centralizerOrder (Vector.sub (cls, a))))
              else CT.cycZero
          in
            need (CT.cycEqual (sumAB, want), label ^ ": column orthogonality failed");
            chkCols (a, b + 1)
          end
      val () = chkCols (0, 0)
    in
      ()
    end

  (* Memoize pure Dirichlet coefficient vector across LSeries.init and checkFeq. *)
  fun memoizeAn (f : int -> int -> CB.t vector) : int -> int -> CB.t vector =
    let
      val cache : (int * int * CB.t vector) option ref = ref NONE
    in
      fn wp => fn n =>
        let val effW = Int.max (64, wp) in
          case !cache of
            SOME (cw, cn, cv) =>
              if cw >= effW andalso cn >= n then
                Vector.tabulate (n, fn i => Vector.sub (cv, i))
              else
                let
                  val nw = Int.max (cw, effW)
                  val nn = Int.max (cn, n)
                  val v = f nw nn
                in
                  cache := SOME (nw, nn, v);
                  Vector.tabulate (n, fn i => Vector.sub (v, i))
                end
          | NONE =>
              let val v = f effW n in
                cache := SOME (effW, n, v);
                v
              end
        end
    end

  type galois_summary = {
    label : string,
    polyStr : string,
    degree : int,
    order : Z.int,
    tid : string,
    groupName : string,
    isEven : bool,
    isPrimitive : bool,
    isSolvable : bool,
    isSimple : bool,
    prime : Z.int,
    unramDeg : int,
    numClasses : int,
    classSizes : Z.int list,
    numNormal : int,
    derivedOrders : Z.int list,
    subfieldDegrees : int list,
    latticeClassCount : int option,
    totalSubgroupCount : int option,
    overgroupCount : int option,
    galoisHandle : GF.t
  }

  type char_summary = {
    label : string,
    order : Z.int,
    numClasses : int,
    degrees : (int * int) list,
    fsIndicators : int list,
    table : Perm.t CT.t
  }

  type artin_summary = {
    label : string,
    polyStr : string,
    fieldDisc : Z.int,
    splittingDisc : Z.int,
    numIrreps : int,
    conductors : Z.int list,
    flagshipDesc : string,
    flagshipDeg : int,
    flagshipCond : Z.int,
    flagshipDimPlus : int,
    flagshipDimMinus : int,
    flagshipFs : int,
    flagshipRootNum : int,
    flagshipFeqBits : int,
    eulerRep : string,
    sampleEuler : (int * string) list
  }

  fun analyzeGaloisHandle (gBdg : GB.t, label : string, g : GF.t,
                           expOrd : int, expTid : int * int,
                           expEven : bool, expPrim : bool, expSolv : bool, expSimple : bool,
                           expClassSizes : int list, expNumNormal : int,
                           expDerived : int list, expSubfieldDegs : int list,
                           latticeSpecOpt : (int * int) option)
      : galois_summary * (PS.lattice_node vector * bool vector) option =
    let
      val poly = GF.poly g
      val grp = GF.group g
      val ord = GF.order g
      val () = need (GF.provenance g = MathError.Proven, label ^ ": Galois group not Proven")
      val () = need (ord = z expOrd, label ^ ": Galois group order mismatch")
      val () = need (GF.transitiveId g = SOME expTid,
                     label ^ ": transitiveId mismatch (got " ^ fmtTid (GF.transitiveId g)
                     ^ " name=" ^ GF.name g ^ ", expected " ^ fmtTid (SOME expTid) ^ ")")
      val () = need (GF.isEven g = expEven, label ^ ": isEven mismatch")
      val () = need (GF.isPrimitive g = expPrim andalso PG.isPrimitive grp = expPrim,
                     label ^ ": isPrimitive mismatch")
      val () = need (GF.isSolvable gBdg g = expSolv andalso PS.isSolvable gBdg grp = expSolv,
                     label ^ ": isSolvable mismatch")
      val () = need (PS.isSimple gBdg grp = expSimple, label ^ ": isSimple mismatch")
      val () = need (PG.isTransitive grp andalso PG.member (grp, GF.frobenius g),
                     label ^ ": transitivity or Frobenius membership failed")

      (* Conjugacy classes, class equation, normal subgroups, derived series *)
      val cls = PS.conjugacyClasses gBdg grp
      val cSizes = sortIntInfs (List.map #length cls)
      val cSum = List.foldl Z.+ (z 0) cSizes
      val () = need (cSum = ord, label ^ ": class equation sum <> |G|")
      val () = need (List.all (fn c => Z.* (#length c, PG.order (#centralizer c)) = ord) cls,
                     label ^ ": orbit-stabilizer |C|*|C_G(x)| <> |G|")
      val () = need (cSizes = List.map z expClassSizes, label ^ ": conjugacy class sizes mismatch")

      val normals = PS.normalSubgroups gBdg grp
      val () = need (List.length normals = expNumNormal, label ^ ": normal subgroup count mismatch")
      val () = need (List.all (fn nc => PG.isNormal (#subgroup nc, grp)) normals,
                     label ^ ": normalSubgroups returned non-normal subgroup")

      val dSeries = PS.derivedSeries gBdg grp
      val dOrders = List.map PG.order dSeries
      val () = need (dOrders = List.map z expDerived, label ^ ": derived series orders mismatch")

      (* Fixed subfields via GaloisFk.galoisSubfields *)
      val sfs = GF.galoisSubfields gBdg g
      val sfDegs = sortInts (List.map #degree sfs)
      val fRat = RP.fromIntPoly poly
      val stab1 = PG.stabilizer gBdg (grp, 1)
      val () = need (sfDegs = expSubfieldDegs, label ^ ": fixed subfield degrees mismatch")
      val () = need (List.all (fn sf =>
                       verifySubfieldEmbedding (fRat, sf)
                       andalso PG.isSubgroup (stab1, #fixingSubgroup sf)
                       andalso PG.isSubgroup (#fixingSubgroup sf, grp)
                       andalso PG.index (grp, #fixingSubgroup sf) = z (#degree sf)) sfs,
                     label ^ ": subfield embedding or fixing subgroup check failed")

      (* Optional full BSGS subgroup lattice + explicit Galois correspondence *)
      val (latClassOpt, totalSubOpt, overCountOpt, latVizOpt) =
        case latticeSpecOpt of
          NONE => (NONE, NONE, NONE, NONE)
        | SOME (expLatClasses, expTotalSubs) =>
            let
              val lat = PS.subgroupLattice gBdg grp
              val () = verifySubgroupLattice (grp, lat)
              val nNodes = Vector.length lat
              val totalSubs =
                Vector.foldl (fn (nd, acc) => acc + Z.toInt (#classLength nd)) 0 lat
              val () = need (nNodes = expLatClasses andalso totalSubs = expTotalSubs,
                             label ^ ": subgroup lattice class/total count mismatch (got "
                             ^ Int.toString nNodes ^ "/" ^ Int.toString totalSubs
                             ^ ", expected " ^ Int.toString expLatClasses ^ "/"
                             ^ Int.toString expTotalSubs ^ ")")
              val elts = PG.elements gBdg grp
              val () = need (List.length elts = expOrd, label ^ ": element enumeration count mismatch")

              val overIndicesRef : int list ref = ref []
              val fixingFlags =
                Vector.tabulate (nNodes, fn i =>
                  let
                    val nd = Vector.sub (lat, i)
                    val conjs = expandConjugates (gBdg, elts, #subgroup nd, Z.toInt (#classLength nd))
                    val overs = List.filter (fn h => PG.isSubgroup (stab1, h)) conjs
                    val idxVal = Z.toInt (Z.div (ord, #order nd))
                  in
                    List.app (fn _ => overIndicesRef := idxVal :: !overIndicesRef) overs;
                    not (List.null overs)
                  end)
              val overIndices = sortInts (!overIndicesRef)
              val () = need (overIndices = sfDegs,
                             label ^ ": Galois correspondence failed (overgroup indices <> subfield degrees)")
            in
              (SOME nNodes, SOME totalSubs, SOME (List.length overIndices), SOME (lat, fixingFlags))
            end

      val summary : galois_summary = {
        label = label,
        polyStr = fmtIntPoly poly,
        degree = GF.degree g,
        order = ord,
        tid = fmtTid (GF.transitiveId g),
        groupName = GF.name g,
        isEven = GF.isEven g,
        isPrimitive = GF.isPrimitive g,
        isSolvable = expSolv,
        isSimple = expSimple,
        prime = GF.prime g,
        unramDeg = GF.unramDeg g,
        numClasses = List.length cls,
        classSizes = cSizes,
        numNormal = List.length normals,
        derivedOrders = dOrders,
        subfieldDegrees = sfDegs,
        latticeClassCount = latClassOpt,
        totalSubgroupCount = totalSubOpt,
        overgroupCount = overCountOpt,
        galoisHandle = g
      }
    in
      (summary, latVizOpt)
    end

  fun analyzeCharTable (rBdg : NB.t, label : string, grp : PG.t,
                        expDegs : (int * int) list, expFsSorted : int list) : char_summary =
    let
      val tbl = CT.fromPermGroupGens rBdg (PG.generators grp)
      val () = verifyCharTableStrict (label, tbl)
      val () = need (CT.groupOrder tbl = PG.order grp, label ^ ": CharTable order mismatch")
      val degs = CT.degrees tbl
      val () = need (degs = expDegs, label ^ ": CharTable degrees mismatch")
      val irreds = CT.irreducibles tbl
      val fsList =
        Vector.foldr (fn (chi, acc) => CT.frobeniusSchurIndicator (tbl, chi) :: acc) [] irreds
      val () = need (sortInts fsList = sortInts expFsSorted, label ^ ": CharTable FS indicators mismatch")
    in
      {
        label = label,
        order = CT.groupOrder tbl,
        numClasses = CT.numClasses tbl,
        degrees = degs,
        fsIndicators = fsList,
        table = tbl
      }
    end

  fun checkArtinFeq (initPrec : int, feqPrec : int, rho : AR.t, tOpt : RB.t option)
      : int * CB.t * LS.ldata =
    let
      val rawSpec = AR.toLSeriesSpec 64 rho
      val wVal =
        case #rootNumber rawSpec of
          SOME w => w
        | NONE => AR.rootNumber 64 rho
      val spec : LS.spec = {
        an = memoizeAn (#an rawSpec),
        dualAn = #dualAn rawSpec,
        gammaShifts = #gammaShifts rawSpec,
        weight = #weight rawSpec,
        conductor = #conductor rawSpec,
        rootNumber = SOME wVal,
        poles = #poles rawSpec
      }
      val half = RB.fromRational initPrec (R.make (z 1, z 2))
      val ldata = LS.init initPrec (spec, {center = half, halfWidth = RB.zero,
                                           tMax = RB.zero, derivOrder = 0})
      val feqErr = LS.checkFeq feqPrec (ldata, tOpt)
    in
      (feqErr, wVal, ldata)
    end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  (* Build validated 2-panel SVG 2 figure:
       Left panel:  BSGS Subgroup Lattice Hasse diagrams (D_4 vs Q_8) with
                    Galois-correspondence subfield-fixing subgroup highlights
       Right panel: Artin L-Series functional equation accuracy (checkFeq bits)
                    and D_4 vs Q_8 character-table / Frobenius-Schur comparison *)
  fun buildSvgFigure (d4Lat : PS.lattice_node vector, d4Fixing : bool vector,
                      q8Lat : PS.lattice_node vector, q8Fixing : bool vector,
                      artinList : artin_summary list,
                      d4Schur : int, q8Schur : int) : Svg.document =
    let
      val canvasW = 880.0
      val canvasH = 420.0
      val colBg = Color.fromRgb8 (250, 251, 253)
      val colCard = Color.white
      val colBorder = Color.fromRgb8 (203, 213, 225)
      val colAxis = Color.fromRgb8 (30, 41, 59)
      val colGrid = Color.fromRgb8 (226, 232, 240)
      val colEdge = Color.fromRgb8 (148, 163, 184)
      val colText = Color.fromRgb8 (15, 23, 42)
      val colMuted = Color.fromRgb8 (71, 85, 105)
      val colBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val colOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val colGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val colPurple = Vector.sub (ColorPalette.okabeIto, 6)
      val colSky = Vector.sub (ColorPalette.okabeIto, 1)

      (* Lay out a subgroup lattice by subgroup-order level (1, 2, 4, 8) *)
      fun latticeDiagram (prefix : string, boxX : real, boxY : real, boxW : real, boxH : real,
                          title : string, subtitle : string, accent : Color.t,
                          lat : PS.lattice_node vector, fixing : bool vector) =
        let
          val n = Vector.length lat
          val nLvls = 4
          fun levelOf (ord : Z.int) : int =
            let val oi = Z.toInt ord in
              if oi = 1 then 0 else if oi = 2 then 1 else if oi = 4 then 2 else 3
            end
          val byLvl =
            Vector.tabulate (nLvls, fn lv =>
              let
                fun collect (i, acc) =
                  if i >= n then List.rev acc
                  else if levelOf (#order (Vector.sub (lat, i))) = lv then collect (i + 1, i :: acc)
                  else collect (i + 1, acc)
              in
                collect (0, [])
              end)
          val posArr = Array.array (n, Geom2d.pt (0.0, 0.0))
          val () =
            List.app (fn lv =>
              let
                val ids = Vector.sub (byLvl, lv)
                val cnt = List.length ids
                val py = boxY + boxH - 36.0 - Real.fromInt lv * ((boxH - 82.0) / 3.0)
              in
                List.app (fn k =>
                  let
                    val nid = List.nth (ids, k)
                    val px =
                      if cnt <= 1 then boxX + boxW * 0.5
                      else boxX + 26.0 + (Real.fromInt k / Real.fromInt (cnt - 1)) * (boxW - 52.0)
                  in
                    Array.update (posArr, nid, Geom2d.pt (px, py))
                  end) (List.tabulate (cnt, fn k => k))
              end) [0, 1, 2, 3]

          val edges =
            List.concat (List.tabulate (n, fn i =>
              let
                val nd = Vector.sub (lat, i)
                val p1 = Array.sub (posArr, i)
              in
                List.map (fn pid =>
                  let
                    val p2 = Array.sub (posArr, pid)
                    val bothFix = Vector.sub (fixing, i) andalso Vector.sub (fixing, pid)
                    val eCol = if bothFix then accent else colEdge
                    val eW = if bothFix then 2.0 else 1.1
                  in
                    SvgBuild.line [SvgBuild.strokeColor eCol, SvgBuild.strokeWidth eW]
                      {x1 = #x p1, y1 = #y p1, x2 = #x p2, y2 = #y p2}
                  end) (#parents nd)
              end))

          val nodes =
            List.tabulate (n, fn i =>
              let
                val nd = Vector.sub (lat, i)
                val p = Array.sub (posArr, i)
                val isFix = Vector.sub (fixing, i)
                val fillC = if isFix then accent else Color.fromRgb8 (241, 245, 249)
                val strokeC = if isFix then colAxis else colMuted
                val txtC = if isFix then Color.bestTextColor fillC else colText
                val cLen = Z.toInt (#classLength nd)
                val lbl = Z.toString (#order nd) ^ (if cLen > 1 then "x" ^ Int.toString cLen else "")
              in
                SvgBuild.g [] [
                  SvgBuild.circle [SvgBuild.fillColor fillC, SvgBuild.strokeColor strokeC,
                                   SvgBuild.strokeWidth (if isFix then 1.8 else 1.1)]
                    {cx = #x p, cy = #y p, r = 13.0},
                  SvgBuild.text [SvgBuild.fillColor txtC, SvgBuild.fontFamily "sans-serif",
                                 SvgBuild.fontSize 9.0, SvgBuild.fontWeight "bold",
                                 SvgBuild.anchorMiddle, SvgBuild.baselineMiddle]
                    {x = #x p, y = #y p} lbl
                ]
              end)
        in
          SvgBuild.g [SvgBuild.id prefix] (
            [SvgBuild.roundedRect [SvgBuild.fillColor (Color.fromRgb8 (248, 250, 252)),
                                   SvgBuild.strokeColor colBorder, SvgBuild.strokeWidth 0.9]
               {x = boxX, y = boxY, width = boxW, height = boxH, rx = 6.0, ry = 6.0},
             SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                            SvgBuild.fontSize 11.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
               {x = boxX + boxW * 0.5, y = boxY + 17.0} title,
             SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                            SvgBuild.fontSize 8.8, SvgBuild.anchorMiddle]
               {x = boxX + boxW * 0.5, y = boxY + boxH - 9.0} subtitle]
            @ edges
            @ nodes
          )
        end

      (* Right panel top: Horizontal bar chart of |checkFeq| precision bits *)
      val rX = 468.0
      val rY = 82.0
      val rW = 374.0
      val barX0 = rX + 104.0
      val barMaxW = 248.0
      val maxBits = 80.0
      val barCols = [colBlue, colGreen, colSky, colOrange]

      val gridR =
        List.map (fn bv =>
          let
            val gx = barX0 + (Real.fromInt bv / maxBits) * barMaxW
            val isThresh = bv = 20
          in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor (if isThresh then colOrange else colGrid),
                             SvgBuild.strokeWidth (if isThresh then 1.4 else 1.0),
                             SvgBuild.dash [3.0, 3.0]]
                {x1 = gx, y1 = rY, x2 = gx, y2 = rY + 116.0},
              SvgBuild.text [SvgBuild.fillColor (if isThresh then colOrange else colMuted),
                             SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 8.8, SvgBuild.anchorMiddle]
                {x = gx, y = rY + 128.0} (if bv = 0 then "0" else "-" ^ Int.toString bv)
            ]
          end) [0, 20, 40, 60, 80]

      val barsR =
        List.tabulate (List.length artinList, fn i =>
          let
            val a = List.nth (artinList, i)
            val absBits = Real.min (maxBits, Real.fromInt (Int.abs (#flagshipFeqBits a)))
            val bw = Real.max (4.0, (absBits / maxBits) * barMaxW)
            val by = rY + 6.0 + Real.fromInt i * 27.0
            val col = List.nth (barCols, i mod List.length barCols)
            val wTag = if #flagshipRootNum a < 0 then "W=-1" else "W=+1"
            val valLbl = fmtSigned (#flagshipFeqBits a) ^ "b (" ^ wTag ^ ")"
          in
            SvgBuild.g [] [
              SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.4, SvgBuild.fontWeight "bold",
                             SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = barX0 - 8.0, y = by + 9.0} (#label a ^ " " ^ #flagshipDesc a),
              SvgBuild.roundedRect [SvgBuild.fillColor col]
                {x = barX0, y = by, width = bw, height = 18.0, rx = 3.0, ry = 3.0},
              SvgBuild.text [SvgBuild.fillColor (Color.bestTextColor col),
                             SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 8.6, SvgBuild.fontWeight "bold",
                             SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = barX0 + bw - 5.0, y = by + 9.0} valLbl
            ]
          end)

      (* Right panel bottom: Compact D_4 vs Q_8 character & invariant comparison table *)
      val tblY = 236.0
      val cmpRows = [
        ("Invariant", "D_4 (x^4-2)", "Q_8 (Frohlich)"),
        ("Character Degrees", "1^4, 2^1 (identical)", "1^4, 2^1 (identical)"),
        ("Subgroup Lattice", "8 classes / 10 subs", "6 classes / 6 subs"),
        ("Fixed Subfields", "3 (deg 1, 2, 4)", "6 (all normal!)"),
        ("2D FS / Schur m_Q", "nu_2 = +1, m_Q = " ^ Int.toString d4Schur,
                              "nu_2 = -1, m_Q = " ^ Int.toString q8Schur),
        ("Artin Root Number", "W(rho_2) = +1", "W(rho_2) = -1 (L(1/2)=0)")
      ]
      val cmpNodes =
        List.tabulate (List.length cmpRows, fn rIdx =>
          let
            val (kTxt, d4Txt, q8Txt) = List.nth (cmpRows, rIdx)
            val ry = tblY + Real.fromInt rIdx * 21.0
            val isHdr = rIdx = 0
            val rowBg =
              if isHdr then Color.fromRgb8 (226, 232, 240)
              else if rIdx mod 2 = 1 then Color.fromRgb8 (248, 250, 252)
              else Color.white
            val fw = if isHdr then "bold" else "normal"
            val q8Col = if rIdx >= 4 then colOrange else colText
          in
            SvgBuild.g [] [
              SvgBuild.rect [SvgBuild.fillColor rowBg, SvgBuild.strokeColor colGrid,
                             SvgBuild.strokeWidth 0.6]
                {x = rX, y = ry, width = rW, height = 21.0},
              SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.fontWeight "bold",
                             SvgBuild.baselineMiddle]
                {x = rX + 6.0, y = ry + 10.5} kTxt,
              SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.fontWeight fw,
                             SvgBuild.baselineMiddle]
                {x = rX + 124.0, y = ry + 10.5} d4Txt,
              SvgBuild.text [SvgBuild.fillColor q8Col, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.fontWeight (if rIdx >= 4 orelse isHdr then "bold" else "normal"),
                             SvgBuild.baselineMiddle]
                {x = rX + 244.0, y = ry + 10.5} q8Txt
            ]
          end)

      val body = [
        SvgBuild.title "Galois Group Atlas: Subgroup Lattices, Character Tables, and Artin L-Series",
        SvgBuild.desc "Hasse diagrams of D_4 and Q_8 subgroup lattices with Galois subfield correspondence and Artin L-series functional equation verification.",
        SvgBuild.rect [SvgBuild.fillColor colBg] {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 26.0}
          "Galois Group Atlas: Subgroup Lattices, Characters & Artin L-Series",
        (* Left card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 18.0, y = 44.0, width = 418.0, height = 356.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 227.0, y = 64.0}
          "BSGS Subgroup Lattices & Galois Correspondence",
        latticeDiagram ("lattice-d4", 30.0, 76.0, 192.0, 274.0,
                        "D_4 = Gal(x^4 - 2)", "8 classes (10 subs) | 3 subfields",
                        colBlue, d4Lat, d4Fixing),
        latticeDiagram ("lattice-q8", 232.0, 76.0, 192.0, 274.0,
                        "Q_8 = Gal(Frohlich deg-8)", "6 classes (6 subs) | 6 subfields",
                        colPurple, q8Lat, q8Fixing),
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
          {x = 227.0, y = 370.0}
          "Colored nodes = overgroups of Stab_G(1) fixing intermediate subfields of K",
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 8.8, SvgBuild.anchorMiddle]
          {x = 227.0, y = 385.0}
          "Also certified: S_3 (6), F_20 (20), S_4 (24), and simple PSL_2(F_7) (7T5, 168)",
        (* Right card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 450.0, y = 44.0, width = 412.0, height = 356.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 656.0, y = 64.0}
          "Artin L-Series Functional Equation Check (LSeries.checkFeq)",
        SvgBuild.g [SvgBuild.id "feq-grid"] gridR,
        SvgBuild.g [SvgBuild.id "feq-bars"] barsR,
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.2]
          {x1 = barX0, y1 = rY, x2 = barX0, y2 = rY + 116.0},
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 8.8, SvgBuild.anchorMiddle]
          {x = barX0 + barMaxW * 0.5, y = 224.0}
          "Log2 Functional Equation Residual (threshold < -20 bits)",
        SvgBuild.g [SvgBuild.id "d4-q8-compare"] cmpNodes,
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 8.8, SvgBuild.anchorMiddle]
          {x = 656.0, y = 384.0}
          "Conductor-Discriminant Formula prod N(rho)^(dim rho) = |disc(L)| verified on all 4"
      ]
    in
      SvgBuild.doc {width = canvasW, height = canvasH} body
    end

  fun runExample (outOpt : string option) : unit =
    let
      val gBdg : GB.t = {
        math = #math GF.strict16MiB,
        maxCosets = 16384,
        maxBacktrackNodes = 100000,
        maxRewriteRules = #maxRewriteRules GF.strict16MiB,
        maxFsaStates = #maxFsaStates GF.strict16MiB,
        maxSubgroups = #maxSubgroups GF.strict16MiB,
        maxCompTreeDepth = #maxCompTreeDepth GF.strict16MiB
      }
      val rBdg : NB.t = NB.strict16MiB
      val artinPrec = 64

      (* ================================================================== *)
      (* 1. Fieker-Kluners Galois Groups (Deg 3..8) & BSGS Subgroup Lattice *)
      (* ================================================================== *)
      val pS3    = descPoly [1, 0, 0, ~2]
      val pD4    = descPoly [1, 0, 0, 0, ~2]
      val pS4    = descPoly [1, 0, 0, 1, 1]
      val pF20   = descPoly [1, 0, 0, 0, 0, ~2]
      val pPsl27 = descPoly [1, 0, 0, 0, 0, 0, ~7, 3]
      val pQ8    = descPoly [1, 0, 72, 0, 180, 0, 144, 0, 36]

      (* Initialize Artin field contexts once and reuse their certified GaloisFk handles *)
      val ctxS3 = AR.initField gBdg artinPrec pS3
      val ctxD4 = AR.initField gBdg artinPrec pD4
      val ctxS4 = AR.initField gBdg artinPrec pS4
      val ctxQ8 = AR.initField gBdg artinPrec pQ8
      val fkF20 = GF.galoisGroupQ gBdg pF20
      val fkPsl27 = GF.galoisGroupQ gBdg pPsl27

      val (galS3, _) =
        analyzeGaloisHandle (gBdg, "S_3", AR.galoisFk ctxS3, 6, (3, 2),
          false, true, true, false, [1, 2, 3], 3, [6, 3, 1], [1, 3], SOME (4, 6))
      val (galD4, d4LatOpt) =
        analyzeGaloisHandle (gBdg, "D_4", AR.galoisFk ctxD4, 8, (4, 3),
          false, false, true, false, [1, 1, 2, 2, 2], 6, [8, 2, 1], [1, 2, 4], SOME (8, 10))
      val (galS4, _) =
        analyzeGaloisHandle (gBdg, "S_4", AR.galoisFk ctxS4, 24, (4, 5),
          false, true, true, false, [1, 3, 6, 6, 8], 4, [24, 12, 4, 1], [1, 4], SOME (11, 30))
      val (galF20, _) =
        analyzeGaloisHandle (gBdg, "F_20", fkF20, 20, (5, 3),
          false, true, true, false, [1, 4, 5, 5, 5], 4, [20, 5, 1], [1, 5], SOME (6, 14))
      val (galPsl27, _) =
        analyzeGaloisHandle (gBdg, "PSL_2(F_7)", fkPsl27, 168, (7, 5),
          true, true, false, true, [1, 21, 24, 24, 42, 56], 2, [168], [1, 7], NONE)
      val (galQ8, q8LatOpt) =
        analyzeGaloisHandle (gBdg, "Q_8", AR.galoisFk ctxQ8, 8, (8, 5),
          true, false, true, false, [1, 1, 2, 2, 2], 6, [8, 2, 1], [1, 2, 2, 2, 4, 8], SOME (6, 6))

      val (d4Lat, d4Fixing) = Option.valOf d4LatOpt
      val (q8Lat, q8Fixing) = Option.valOf q8LatOpt

      val grpS3 = GF.group (#galoisHandle galS3)
      val grpD4 = GF.group (#galoisHandle galD4)
      val grpS4 = GF.group (#galoisHandle galS4)
      val grpF20 = GF.group (#galoisHandle galF20)
      val grpQ8 = GF.group (#galoisHandle galQ8)

      (* Explicitly verify fixedSubfield on center Z(Q_8) (degree-4 biquadratic subfield) *)
      val zQ8 = PS.derivedSubgroup gBdg grpQ8
      val () = need (PG.order zQ8 = z 2, "Z(Q_8) order <> 2")
      val sfBiquad = GF.fixedSubfield gBdg (#galoisHandle galQ8, zQ8)
      val () = need (#degree sfBiquad = 4
                     andalso verifySubfieldEmbedding (RP.fromIntPoly pQ8, sfBiquad),
                     "fixedSubfield on Z(Q_8) failed")

      (* Certify D_4 and Q_8 are non-isomorphic despite identical character tables *)
      val () = need (not (Option.isSome (PS.isIsomorphic gBdg (grpD4, grpQ8))),
                     "D_4 and Q_8 must not be isomorphic")

      val galoisList = [galS3, galD4, galS4, galF20, galPsl27, galQ8]

      (* ================================================================== *)
      (* 2. Dixon-Schneider Character Tables & Schur Indices (CharTable)    *)
      (* ================================================================== *)
      val ctS3  = analyzeCharTable (rBdg, "S_3", grpS3, [(1, 2), (2, 1)], [1, 1, 1])
      val ctD4  = analyzeCharTable (rBdg, "D_4", grpD4, [(1, 4), (2, 1)], [1, 1, 1, 1, 1])
      val ctQ8  = analyzeCharTable (rBdg, "Q_8", grpQ8, [(1, 4), (2, 1)], [~1, 1, 1, 1, 1])
      val ctF20 = analyzeCharTable (rBdg, "F_20", grpF20, [(1, 4), (4, 1)], [0, 0, 1, 1, 1])
      val ctS4  = analyzeCharTable (rBdg, "S_4", grpS4, [(1, 2), (2, 1), (3, 2)], [1, 1, 1, 1, 1])

      (* Rational Schur index of the 2D irreducible distinguishes D_4 (m_Q=1) from Q_8 (m_Q=2) *)
      val d4SchurInfo = CT.schurIndex rBdg (#table ctD4, 4)
      val q8SchurInfo = CT.schurIndex rBdg (#table ctQ8, 4)
      val () = need (#index d4SchurInfo = 1 andalso #realIndex d4SchurInfo = 1,
                     "D_4 2D Schur index should be m_Q = 1, m_R = 1")
      val () = need (#index q8SchurInfo = 2 andalso #realIndex q8SchurInfo = 2,
                     "Q_8 2D Schur index should be m_Q = 2, m_R = 2")

      val charList = [ctS3, ctD4, ctQ8, ctF20, ctS4]

      (* ================================================================== *)
      (* 3. Artin Representations & Artin L-Series (ArtinRep + LSeries)     *)
      (* ================================================================== *)
      val feqPrec = 32

      (* 3a. x^3 - 2 (S_3): |disc(K)| = 108, |disc(L)| = 34992 *)
      val repsS3 = AR.irredReps ctxS3
      val condsS3 = sortIntInfs (List.map AR.conductor repsS3)
      val cdS3 = List.foldl (fn (r, acc) =>
        Z.* (acc, Z.pow (AR.conductor r, AR.degree r))) (z 1) repsS3
      val discS3 = Z.abs (Nf.disc {poly = pS3, maxPrimeOpt = NONE})
      val () = need (List.length repsS3 = 3 andalso condsS3 = [z 1, z 3, z 108]
                     andalso discS3 = z 108 andalso AR.conductor (AR.permRep ctxS3) = discS3
                     andalso cdS3 = z 34992 andalso AR.conductor (AR.regularRep ctxS3) = cdS3,
                     "S_3 Artin Conductor-Discriminant check failed")
      val rhoS3 = Option.valOf (List.find (fn r => AR.degree r = 2) repsS3)
      val {dimPlus = dpS3, dimMinus = dmS3} = AR.complexConjEigenvalues rhoS3
      val () = need (AR.conductor rhoS3 = z 108 andalso dpS3 = 1 andalso dmS3 = 1
                     andalso AR.frobeniusSchurIndicator rhoS3 = 1
                     andalso AR.swanConductor (rhoS3, z 2) = 0
                     andalso AR.swanConductor (rhoS3, z 3) = 1,
                     "S_3 rho_2 local/archimedean invariants failed")
      val efS3_2 = Option.valOf (AR.eulerFactorRatOpt (rhoS3, z 2))
      val efS3_5 = Option.valOf (AR.eulerFactorRatOpt (rhoS3, z 5))
      val efS3_7 = Option.valOf (AR.eulerFactorRatOpt (rhoS3, z 7))
      val () = need (efS3_2 = RP.one
                     andalso efS3_5 = RP.fromCoeffs (Vector.fromList [R.one, R.zero, R.fromInt (~1)])
                     andalso efS3_7 = RP.fromCoeffs (Vector.fromList [R.one, R.one, R.one]),
                     "S_3 rho_2 Euler factors mismatch")
      val (feqS3, wS3, _) = checkArtinFeq (16, feqPrec, rhoS3, NONE)
      val () = ballNearInt ("S_3 rho_2 rootNumber", wS3, 1)
      val () = need (feqS3 < ~20, "S_3 rho_2 LSeries.checkFeq >= -20 bits")

      (* 3b. x^4 - 2 (D_4): |disc(K)| = 2048, |disc(L)| = 2^24 = 16777216 *)
      val repsD4 = AR.irredReps ctxD4
      val condsD4 = sortIntInfs (List.map AR.conductor repsD4)
      val cdD4 = List.foldl (fn (r, acc) =>
        Z.* (acc, Z.pow (AR.conductor r, AR.degree r))) (z 1) repsD4
      val discD4 = Z.abs (Nf.disc {poly = pD4, maxPrimeOpt = NONE})
      val () = need (List.length repsD4 = 5 andalso condsD4 = [z 1, z 4, z 8, z 8, z 256]
                     andalso discD4 = z 2048 andalso AR.conductor (AR.permRep ctxD4) = discD4
                     andalso cdD4 = z 16777216 andalso AR.conductor (AR.regularRep ctxD4) = cdD4,
                     "D_4 Artin Conductor-Discriminant check failed")
      val rhoD4 = Option.valOf (List.find (fn r => AR.degree r = 2) repsD4)
      val {dimPlus = dpD4, dimMinus = dmD4} = AR.complexConjEigenvalues rhoD4
      val () = need (AR.conductor rhoD4 = z 256 andalso dpD4 = 1 andalso dmD4 = 1
                     andalso AR.frobeniusSchurIndicator rhoD4 = 1,
                     "D_4 rho_2 invariants failed")
      val efD4_2 = Option.valOf (AR.eulerFactorRatOpt (rhoD4, z 2))
      val efD4_3 = Option.valOf (AR.eulerFactorRatOpt (rhoD4, z 3))
      val efD4_17 = Option.valOf (AR.eulerFactorRatOpt (rhoD4, z 17))
      val () = need (efD4_2 = RP.one
                     andalso efD4_3 = RP.fromCoeffs (Vector.fromList [R.one, R.zero, R.fromInt (~1)])
                     andalso efD4_17 = RP.fromCoeffs (Vector.fromList [R.one, R.fromInt 2, R.one]),
                     "D_4 rho_2 Euler factors mismatch")
      val (feqD4, wD4, _) = checkArtinFeq (16, feqPrec, rhoD4, NONE)
      val () = ballNearInt ("D_4 rho_2 rootNumber", wD4, 1)
      val () = need (feqD4 < ~20, "D_4 rho_2 LSeries.checkFeq >= -20 bits")

      (* 3c. x^4 + x + 1 (S_4): |disc(K)| = 229 (prime), |disc(L)| = 229^12 *)
      val repsS4 = AR.irredReps ctxS4
      val condsS4 = sortIntInfs (List.map AR.conductor repsS4)
      val cdS4 = List.foldl (fn (r, acc) =>
        Z.* (acc, Z.pow (AR.conductor r, AR.degree r))) (z 1) repsS4
      val discS4 = Z.abs (Nf.disc {poly = pS4, maxPrimeOpt = NONE})
      val () = need (List.length repsS4 = 5
                     andalso condsS4 = [z 1, z 229, z 229, z 229, z 52441]
                     andalso discS4 = z 229 andalso AR.conductor (AR.permRep ctxS4) = discS4
                     andalso cdS4 = Z.pow (z 229, 12)
                     andalso AR.conductor (AR.regularRep ctxS4) = cdS4,
                     "S_4 Artin Conductor-Discriminant check failed")
      val rhoS4_3 = Option.valOf (List.find (fn r => AR.degree r = 3 andalso AR.conductor r = z 229) repsS4)
      val twS4_3 = Option.valOf (List.find (fn r => AR.degree r = 3 andalso AR.conductor r = z 52441) repsS4)
      val sgnS4 = Option.valOf (List.find (fn r => AR.degree r = 1 andalso AR.conductor r = z 229) repsS4)
      val () = ballNearInt ("S_4 <twist(rho3, sgn), tw3>", AR.innerProduct 64 (AR.twist (rhoS4_3, sgnS4), twS4_3), 1)
      val {dimPlus = dpS4_3, dimMinus = dmS4_3} = AR.complexConjEigenvalues rhoS4_3
      val () = need (dpS4_3 = 1 andalso dmS4_3 = 2 andalso AR.frobeniusSchurIndicator rhoS4_3 = 1,
                     "S_4 rho_3 invariants failed")
      val () = ballNearInt ("S_4 rho_3 rootNumber", AR.rootNumber 64 rhoS4_3, 1)
      val efS4_2 = Option.valOf (AR.eulerFactorRatOpt (rhoS4_3, z 2))
      val efS4_3 = Option.valOf (AR.eulerFactorRatOpt (rhoS4_3, z 3))
      val efS4_229 = Option.valOf (AR.eulerFactorRatOpt (rhoS4_3, z 229))
      val () = need (RP.degree efS4_2 = 3 andalso RP.degree efS4_3 = 3
                     andalso RP.degree efS4_229 = 2,
                     "S_4 rho_3 Euler factor degrees mismatch")
      val {dimPlus = dpS4, dimMinus = dmS4} = AR.complexConjEigenvalues sgnS4
      val () = need (dpS4 = 1 andalso dmS4 = 0 andalso AR.frobeniusSchurIndicator sgnS4 = 1,
                     "S_4 sgn invariants failed")
      val (feqS4, wS4, _) = checkArtinFeq (16, feqPrec, sgnS4, NONE)
      val () = ballNearInt ("S_4 sgn rootNumber", wS4, 1)
      val () = need (feqS4 < ~20, "S_4 sgn LSeries.checkFeq >= -20 bits")

      (* 3d. Frohlich totally complex Q_8 field: Galois (K = L), |disc(K)| = 2304^3,
             symplectic 2D irrep with nu_2 = -1, W = -1, forced central zero L(rho_2, 1/2) = 0! *)
      val repsQ8 = AR.irredReps ctxQ8
      val condsQ8 = sortIntInfs (List.map AR.conductor repsQ8)
      val cdQ8 = List.foldl (fn (r, acc) =>
        Z.* (acc, Z.pow (AR.conductor r, AR.degree r))) (z 1) repsQ8
      val discQ8 = Z.abs (Nf.disc {poly = pQ8, maxPrimeOpt = NONE})
      val expDiscQ8 = Z.pow (z 2304, 3)
      val () = need (List.length repsQ8 = 5
                     andalso condsQ8 = [z 1, z 8, z 12, z 24, z 2304]
                     andalso discQ8 = expDiscQ8
                     andalso AR.conductor (AR.permRep ctxQ8) = discQ8
                     andalso cdQ8 = expDiscQ8
                     andalso AR.conductor (AR.regularRep ctxQ8) = cdQ8,
                     "Frohlich Q_8 Conductor-Discriminant check failed")
      val rhoQ8 = Option.valOf (List.find (fn r => AR.degree r = 2) repsQ8)
      val {dimPlus = dpQ8, dimMinus = dmQ8} = AR.complexConjEigenvalues rhoQ8
      val () = need (AR.conductor rhoQ8 = z 2304 andalso dpQ8 = 0 andalso dmQ8 = 2
                     andalso AR.frobeniusSchurIndicator rhoQ8 = ~1,
                     "Frohlich Q_8 symplectic 2D invariants failed")
      val efQ8_2 = Option.valOf (AR.eulerFactorRatOpt (rhoQ8, z 2))
      val efQ8_3 = Option.valOf (AR.eulerFactorRatOpt (rhoQ8, z 3))
      val efQ8_5 = Option.valOf (AR.eulerFactorRatOpt (rhoQ8, z 5))
      val efQ8_7 = Option.valOf (AR.eulerFactorRatOpt (rhoQ8, z 7))
      val () = need (efQ8_2 = RP.one andalso efQ8_3 = RP.one
                     andalso RP.degree efQ8_5 = 2 andalso RP.degree efQ8_7 = 2,
                     "Frohlich Q_8 rho_2 Euler factors mismatch")
      val tOffUnit = RB.fromRational 64 (R.make (z 21, z 20))
      val (feqQ8, wQ8, ldataQ8) = checkArtinFeq (1, 6, rhoQ8, SOME tOffUnit)
      val () = ballNearInt ("Frohlich Q_8 rho_2 rootNumber = -1", wQ8, ~1)
      val () = need (feqQ8 < ~20, "Frohlich Q_8 rho_2 LSeries.checkFeq >= -20 bits")
      (* Symplectic W = -1 forces central vanishing L(rho_2, 1/2) = 0 *)
      val lHalfQ8 = #value (LS.eval 1 (ldataQ8, CB.fromRational 8 (R.make (z 1, z 2)), 0))
      val () = ballNearInt ("Frohlich Q_8 L(rho_2, 1/2) = 0", lHalfQ8, 0)

      val artinList : artin_summary list = [
        {label = "S_3", polyStr = fmtIntPoly pS3, fieldDisc = discS3, splittingDisc = cdS3,
         numIrreps = 3, conductors = condsS3, flagshipDesc = "rho_2", flagshipDeg = 2,
         flagshipCond = z 108, flagshipDimPlus = dpS3, flagshipDimMinus = dmS3,
         flagshipFs = 1, flagshipRootNum = 1, flagshipFeqBits = feqS3,
         eulerRep = "rho_2",
         sampleEuler = [(2, fmtRatPoly ("T", efS3_2)), (5, fmtRatPoly ("T", efS3_5)),
                        (7, fmtRatPoly ("T", efS3_7))]},
        {label = "D_4", polyStr = fmtIntPoly pD4, fieldDisc = discD4, splittingDisc = cdD4,
         numIrreps = 5, conductors = condsD4, flagshipDesc = "rho_2", flagshipDeg = 2,
         flagshipCond = z 256, flagshipDimPlus = dpD4, flagshipDimMinus = dmD4,
         flagshipFs = 1, flagshipRootNum = 1, flagshipFeqBits = feqD4,
         eulerRep = "rho_2",
         sampleEuler = [(2, fmtRatPoly ("T", efD4_2)), (3, fmtRatPoly ("T", efD4_3)),
                        (17, fmtRatPoly ("T", efD4_17))]},
        {label = "S_4", polyStr = fmtIntPoly pS4, fieldDisc = discS4, splittingDisc = cdS4,
         numIrreps = 5, conductors = condsS4, flagshipDesc = "sgn", flagshipDeg = 1,
         flagshipCond = z 229, flagshipDimPlus = dpS4, flagshipDimMinus = dmS4,
         flagshipFs = 1, flagshipRootNum = 1, flagshipFeqBits = feqS4,
         eulerRep = "rho_3",
         sampleEuler = [(2, fmtRatPoly ("T", efS4_2)), (3, fmtRatPoly ("T", efS4_3)),
                        (229, fmtRatPoly ("T", efS4_229))]},
        {label = "Q_8", polyStr = fmtIntPoly pQ8, fieldDisc = discQ8, splittingDisc = cdQ8,
         numIrreps = 5, conductors = condsQ8, flagshipDesc = "rho_2", flagshipDeg = 2,
         flagshipCond = z 2304, flagshipDimPlus = dpQ8, flagshipDimMinus = dmQ8,
         flagshipFs = ~1, flagshipRootNum = ~1, flagshipFeqBits = feqQ8,
         eulerRep = "rho_2",
         sampleEuler = [(2, fmtRatPoly ("T", efQ8_2)), (3, fmtRatPoly ("T", efQ8_3)),
                        (5, fmtRatPoly ("T", efQ8_5)), (7, fmtRatPoly ("T", efQ8_7))]}
      ]

      (* ================================================================== *)
      (* 4. Validated SVG 2 Figure, JSON Report, and Markdown Summary       *)
      (* ================================================================== *)
      val svgDoc = buildSvgFigure (d4Lat, d4Fixing, q8Lat, q8Fixing, artinList,
                                   #index d4SchurInfo, #index q8SchurInfo)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      fun galoisToJson (g : galois_summary) : Json.value =
        let
          val base = [
            ("label", Json.String (#label g)),
            ("poly", Json.String (#polyStr g)),
            ("degree", Json.int (#degree g)),
            ("order", Json.intInf (#order g)),
            ("transitiveId", Json.String (#tid g)),
            ("name", Json.String (#groupName g)),
            ("isEven", Json.Bool (#isEven g)),
            ("isPrimitive", Json.Bool (#isPrimitive g)),
            ("isSolvable", Json.Bool (#isSolvable g)),
            ("isSimple", Json.Bool (#isSimple g)),
            ("splitPrime", Json.intInf (#prime g)),
            ("unramDeg", Json.int (#unramDeg g)),
            ("numClasses", Json.int (#numClasses g)),
            ("classSizes", zListJson (#classSizes g)),
            ("numNormalSubgroups", Json.int (#numNormal g)),
            ("derivedSeriesOrders", zListJson (#derivedOrders g)),
            ("subfieldDegrees", intListJson (#subfieldDegrees g))
          ]
          val latFields =
            case (#latticeClassCount g, #totalSubgroupCount g, #overgroupCount g) of
              (SOME lc, SOME ts, SOME oc) =>
                [("subgroupClasses", Json.int lc),
                 ("totalSubgroups", Json.int ts),
                 ("stab1Overgroups", Json.int oc)]
            | _ => []
        in
          Json.Object (base @ latFields)
        end

      fun charToJson (c : char_summary) : Json.value =
        Json.Object [
          ("label", Json.String (#label c)),
          ("order", Json.intInf (#order c)),
          ("numClasses", Json.int (#numClasses c)),
          ("degrees", Json.Array (List.map (fn (d, m) =>
            Json.Object [("degree", Json.int d), ("count", Json.int m)]) (#degrees c))),
          ("frobeniusSchurIndicators", intListJson (#fsIndicators c)),
          ("orthogonalityVerified", Json.Bool true)
        ]

      fun artinToJson (a : artin_summary) : Json.value =
        Json.Object [
          ("label", Json.String (#label a)),
          ("poly", Json.String (#polyStr a)),
          ("absFieldDisc", Json.intInf (#fieldDisc a)),
          ("absSplittingDisc", Json.intInf (#splittingDisc a)),
          ("numIrreps", Json.int (#numIrreps a)),
          ("conductors", zListJson (#conductors a)),
          ("flagshipRep", Json.String (#flagshipDesc a)),
          ("flagshipDegree", Json.int (#flagshipDeg a)),
          ("flagshipConductor", Json.intInf (#flagshipCond a)),
          ("dimPlus", Json.int (#flagshipDimPlus a)),
          ("dimMinus", Json.int (#flagshipDimMinus a)),
          ("frobeniusSchurIndicator", Json.int (#flagshipFs a)),
          ("rootNumber", Json.int (#flagshipRootNum a)),
          ("checkFeqBits", Json.int (#flagshipFeqBits a)),
          ("eulerRep", Json.String (#eulerRep a)),
          ("eulerFactors", Json.Array (List.map (fn (p, ef) =>
            Json.Object [("prime", Json.int p), ("poly", Json.String ef)]) (#sampleEuler a)))
        ]

      val reportJson = Json.Object [
        ("example", Json.String "galois_group_atlas"),
        ("d4NonIsomorphicToQ8", Json.Bool true),
        ("d4SchurIndex2D", Json.int (#index d4SchurInfo)),
        ("q8SchurIndex2D", Json.int (#index q8SchurInfo)),
        ("q8CentralVanishingVerified", Json.Bool true),
        ("galoisGroups", Json.Array (List.map galoisToJson galoisList)),
        ("characterTables", Json.Array (List.map charToJson charList)),
        ("artinLSeries", Json.Array (List.map artinToJson artinList))
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      fun galoisMdLine (g : galois_summary) : string =
        "- `" ^ #label g ^ "` (`" ^ #polyStr g ^ "`): "
        ^ #tid g ^ ", |G|=" ^ Z.toString (#order g)
        ^ ", solvable=" ^ Bool.toString (#isSolvable g)
        ^ ", classes=" ^ Int.toString (#numClasses g)
        ^ ", normals=" ^ Int.toString (#numNormal g)
        ^ ", derived=" ^ fmtZList (#derivedOrders g)
        ^ ", subfields=" ^ fmtIntList (#subfieldDegrees g)
        ^ (case (#latticeClassCount g, #totalSubgroupCount g, #overgroupCount g) of
             (SOME lc, SOME ts, SOME oc) =>
               ", lattice=" ^ Int.toString lc ^ " classes (" ^ Int.toString ts
               ^ " subs, " ^ Int.toString oc ^ " Stab(1)-overgroups)"
           | _ => "")
        ^ "\n"

      fun charMdLine (c : char_summary) : string =
        "- `" ^ #label c ^ "` (|G|=" ^ Z.toString (#order c)
        ^ ", k=" ^ Int.toString (#numClasses c) ^ "): degrees=`"
        ^ fmtDegrees (#degrees c) ^ "`, FS=`" ^ fmtIntList (#fsIndicators c) ^ "`\n"

      fun artinMdLine (a : artin_summary) : string =
        "- `" ^ #label a ^ "` (`" ^ #polyStr a ^ "`): |disc(K)|="
        ^ Z.toString (#fieldDisc a) ^ ", |disc(L)|=" ^ Z.toString (#splittingDisc a)
        ^ ", conductors=" ^ fmtZList (#conductors a)
        ^ ", " ^ #flagshipDesc a ^ "(N=" ^ Z.toString (#flagshipCond a)
        ^ ", nu_2=" ^ fmtSigned (#flagshipFs a)
        ^ ", W=" ^ fmtSigned (#flagshipRootNum a)
        ^ ", checkFeq=" ^ fmtSigned (#flagshipFeqBits a) ^ " bits)\n"

      val mdText = String.concat (
        ["# Galois Group Atlas, Subgroup Lattices, Character Tables & Artin L-Series\n\n",
         "## 1. Fieker-Kluners Galois Groups & BSGS Subgroup Lattices (`GaloisFk`, `PermGroup`, `PermSubgroups`)\n"]
        @ List.map galoisMdLine galoisList
        @ ["\n## 2. Dixon-Schneider Character Tables (`CharTable`)\n",
           "- Verified `D_4` not isomorphic to `Q_8` despite identical character tables; 2D rational Schur indices `m_Q(D_4) = 1` vs `m_Q(Q_8) = 2`.\n"]
        @ List.map charMdLine charList
        @ ["\n## 3. Artin Representations & Artin L-Series (`ArtinRep`, `LSeries`)\n",
           "- Conductor-Discriminant Formula `prod N(rho)^(dim rho) = |disc(L)|` and `N(permRep) = |disc(K)|` certified against `Nf.disc`.\n",
           "- S_4 3D standard representation `rho_3` (N=229), sign twist `rho_3 (x) sgn = rho_3'` (N=52441), and ramified `P_229(T)` (deg 2) certified.\n",
           "- Frohlich totally complex `Q_8` symplectic root number `W = -1` and central vanishing `L(rho_2, 1/2) = 0` certified.\n"]
        @ List.map artinMdLine artinList
      )

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "galois_group_atlas.svg")
            val pJson = OS.Path.concat (dir, "galois_group_atlas.json")
            val pMd = OS.Path.concat (dir, "galois_group_atlas.md")
            val () = writeText (pSvg, svgText)
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pJson)
            val s3 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size svgText
                           andalso s2 = String.size jsonText
                           andalso s3 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2, s3)
          end)
    in
      print "=== Galois Group Atlas, Subgroup Lattices, Character Tables & Artin L-Series ===\n";
      List.app (fn g =>
        print ("  Galois " ^ #label g ^ " (" ^ #polyStr g ^ "): " ^ #tid g
               ^ " |G|=" ^ Z.toString (#order g)
               ^ " classes=" ^ Int.toString (#numClasses g)
               ^ " normals=" ^ Int.toString (#numNormal g)
               ^ " derived=" ^ fmtZList (#derivedOrders g)
               ^ " subfields=" ^ fmtIntList (#subfieldDegrees g)
               ^ (case (#latticeClassCount g, #totalSubgroupCount g) of
                    (SOME lc, SOME ts) =>
                      " lattice=" ^ Int.toString lc ^ "cls/" ^ Int.toString ts ^ "sub"
                  | _ => "")
               ^ "\n")) galoisList;
      print ("  D_4 vs Q_8: non-isomorphic, identical character tables, 2D Schur m_Q="
             ^ Int.toString (#index d4SchurInfo) ^ " vs " ^ Int.toString (#index q8SchurInfo) ^ "\n");
      List.app (fn c =>
        print ("  CharTable " ^ #label c ^ " (|G|=" ^ Z.toString (#order c)
               ^ "): degs=[" ^ fmtDegrees (#degrees c) ^ "]"
               ^ " FS=" ^ fmtIntList (#fsIndicators c)
               ^ " ortho=true\n")) charList;
      List.app (fn a =>
        print ("  Artin " ^ #label a ^ ": |disc(K)|=" ^ Z.toString (#fieldDisc a)
               ^ " |disc(L)|=" ^ Z.toString (#splittingDisc a)
               ^ " conds=" ^ fmtZList (#conductors a)
               ^ " " ^ #flagshipDesc a ^ "(N=" ^ Z.toString (#flagshipCond a)
               ^ ",nu_2=" ^ fmtSigned (#flagshipFs a)
               ^ ",W=" ^ fmtSigned (#flagshipRootNum a)
               ^ ",feq=" ^ fmtSigned (#flagshipFeqBits a) ^ "b)\n")) artinList;
      print ("  artifacts: svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " json=" ^ Int.toString jsonSz ^ "B"
             ^ " md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (galois_group_atlas.{svg,json,md})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: galois_group_atlas [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GaloisGroupAtlasExample.main ()
