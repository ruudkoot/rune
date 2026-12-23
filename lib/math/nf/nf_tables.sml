(* Number field enumeration (`nflist` with `nflistdata`/`nftables` readers) and
   cyclotomic Iwasawa invariants (`subcyclohminus`, `subcycloiwasawa`,
   `subcyclopclgp`).

   Implements: NF_TABLES *)

structure NfTables :> NF_TABLES =
struct
  (* ---- Constants and helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4

  type list_query = {
    groupName : string,
    discMin : IntInf.int,
    discMax : IntInf.int,
    onlyReal : bool option,
    dataCfg : MathData.config
  }

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (a, gcdInf (a, b)), b)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun nonEmptyEnv (name : string) : string option =
    case OS.Process.getEnv name of
      SOME s => if String.size s > 0 then SOME s else NONE
    | NONE => NONE

  fun isReadableDir (p : string) : bool =
    OS.FileSys.isDir p handle OS.SysErr _ => false

  fun resolvePackageDir (cfg : MathData.config, pkgName : string) : string option =
    let
      fun tryRoot root =
        let val dir = OS.Path.concat (root, pkgName)
        in if isReadableDir dir then SOME dir else NONE end
    in
      case #dataDir cfg of
        SOME d => if String.size d > 0 then tryRoot d else NONE
      | NONE =>
          let
            val cands =
              List.mapPartial (fn x => x)
                [nonEmptyEnv "RUNE_MATH_DATA",
                 nonEmptyEnv "PARI_DATADIR",
                 nonEmptyEnv "RUNE_PARI_DATA",
                 SOME "/usr/share/pari",
                 SOME "/home/ruud/math/pari/pari-2.19.1/data"]
            fun findFirst [] = NONE
              | findFirst (r :: rs) =
                  case tryRoot r of
                    SOME d => SOME d
                  | NONE => findFirst rs
          in
            findFirst cands
          end
    end

  fun readBoundedText (bdg : MathBudget.t, oper : string, path : string) : string =
    let
      val maxB = #maxDataBytes bdg
      val () =
        if maxB < 0 then
          MathError.raiseError (MathError.Budget, oper, "negative maxDataBytes budget")
        else ()
      val ins = BinIO.openIn path
        handle IO.Io {name, ...} =>
          MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ name ^ "'")
      fun loop (total : int, acc : Word8Vector.vector list) : Word8Vector.vector =
        let
          val chunk = BinIO.inputN (ins, 65536)
          val len = Word8Vector.length chunk
        in
          if len = 0 then Word8Vector.concat (List.rev acc)
          else if total + len > maxB then
            ((BinIO.closeIn ins handle _ => ());
             MathError.raiseError (MathError.Budget, oper,
               "data file '" ^ path ^ "' exceeds budget of " ^ Int.toString maxB ^ " bytes"))
          else loop (total + len, chunk :: acc)
        end
      val bytes =
        (loop (0, []) before BinIO.closeIn ins)
        handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
    in
      CharVector.tabulate (Word8Vector.length bytes, fn i => Char.chr (Word8.toInt (Word8Vector.sub (bytes, i))))
    end

  fun isSquareFree (n : IntInf.int) : bool =
    if IntInf.<= (n, zeroI) then false
    else
      let val {factors, ...} = FactorInt.factorInt n in
        List.all (fn (_, e) => e = 1) factors
      end

  fun isFundamentalDisc (d : IntInf.int) : bool =
    if d = zeroI orelse d = oneI then false
    else
      let val r = IntInf.mod (d, fourI) in
        if r = oneI then isSquareFree (IntInf.abs d)
        else if r = zeroI then
          let
            val m = IntInf.quot (d, fourI)
            val mMod4 = IntInf.mod (m, fourI)
          in
            (mMod4 = twoI orelse mMod4 = threeI) andalso isSquareFree (IntInf.abs m)
          end
        else false
      end

  fun fundamentalDiscsInRange (discMin : IntInf.int, discMax : IntInf.int, onlyReal : bool option)
      : IntInf.int list =
    let
      val dMin = if IntInf.< (discMin, IntInf.fromInt 3) then 3 else IntInf.toInt discMin
      val dMax = IntInf.toInt discMax
      fun collect (k, acc) =
        if k > dMax then List.rev acc
        else
          let
            val kInf = IntInf.fromInt k
            val posOk = onlyReal <> SOME false andalso isFundamentalDisc kInf
            val negOk = onlyReal <> SOME true andalso isFundamentalDisc (IntInf.~ kInf)
            val acc1 = if posOk then kInf :: acc else acc
            val acc2 = if negOk then (IntInf.~ kInf) :: acc1 else acc1
          in
            collect (k + 1, acc2)
          end
    in
      if dMax < 3 orelse dMin > dMax then []
      else collect (dMin, [])
    end

  (* ---- Cyclotomic subgroup reduction & character duality ---- *)

  fun minimalCycloSubgroup (n : IntInf.int, sub : AbelianGroup.subgroup)
      : IntInf.int * ZnStar.group * IntInf.int list * ZnStar.dchar list =
    let
      val () =
        if IntInf.< (n, oneI) then
          MathError.raiseError (MathError.Domain, "NfTables", "modulus must be >= 1")
        else ()
      val zn = ZnStar.init n
      val abG = ZnStar.abelianGroup zn
      val cyc = AbelianGroup.cyc abG
      val r = List.length cyc
      val cycVec = Vector.fromList cyc
      val hCols = #hnfCols sub
      val nH = Vector.length hCols
      val () =
        if nH > 0 andalso Vector.length (Vector.sub (hCols, 0)) <> r then
          MathError.raiseError (MathError.DimensionMismatch, "NfTables", "subgroup rank mismatch")
        else ()
      fun charsTrivialOnH () : ZnStar.dchar list =
        if r = 0 then []
        else
          let
            fun isZeroOnH (chi : IntInf.int list) : bool =
              let
                fun chkCol j =
                  if j >= nH then true
                  else
                    let
                      val col = Vector.sub (hCols, j)
                      val rat = AbelianGroup.charEvalRational (abG, chi,
                        List.tabulate (r, fn i => Vector.sub (col, i)))
                    in
                      Rational.num rat = zeroI andalso chkCol (j + 1)
                    end
              in
                chkCol 0
              end
            fun enum (i, acc) =
              if i >= r then
                let val ordered = List.map List.rev acc in
                  List.map (fn cs => ZnStar.charFromVec (zn, cs)) (List.filter isZeroOnH ordered)
                end
              else
                let
                  val di = IntInf.toInt (Vector.sub (cycVec, i))
                  val nextAcc = List.concat (List.tabulate (di, fn c =>
                    List.map (fn rest => IntInf.fromInt c :: rest) acc))
                in
                  enum (i + 1, nextAcc)
                end
          in
            enum (0, [[]])
          end
      val chars = charsTrivialOnH ()
      val f0 = List.foldl (fn (chi, acc) => lcmInf (acc, ZnStar.charConductor (zn, chi))) oneI chars
      val f = if IntInf.rem (f0, fourI) = twoI then IntInf.quot (f0, twoI) else f0
      val hs = ZnStar.subgroupGenerators (zn, sub)
      val znF = ZnStar.init f
      val hsF = List.map (fn h => IntInf.mod (h, f)) hs
    in
      (f, znF, hsF, chars)
    end

  fun charsInConductor (f : IntInf.int, znF : ZnStar.group, hsF : IntInf.int list)
      : ZnStar.dchar list =
    if IntInf.<= (f, twoI) then []
    else
      let
        val abF = ZnStar.abelianGroup znF
        val cyc = AbelianGroup.cyc abF
        val r = List.length cyc
        val cycVec = Vector.fromList cyc
        val hLogs = List.map (fn h => ZnStar.conreyLog (znF, h)) hsF
        val _ = hLogs
        (* Evaluate every character of znF on generators hsF *)
        fun isTrivialOnHs (chi : ZnStar.dchar) : bool =
          List.all (fn h => Rational.num (ZnStar.charEvalRat (znF, chi, h)) = zeroI) hsF
        fun enum (i, acc) =
          if i >= r then
            List.filter isTrivialOnHs (List.map (fn cs => ZnStar.charFromVec (znF, List.rev cs)) acc)
          else
            let
              val di = IntInf.toInt (Vector.sub (cycVec, i))
              val nextAcc = List.concat (List.tabulate (di, fn c =>
                List.map (fn rest => IntInf.fromInt c :: rest) acc))
            in
              enum (i + 1, nextAcc)
            end
      in
        enum (0, [[]])
      end

  fun subcycloIsReal (f : IntInf.int, znF : ZnStar.group, chars : ZnStar.dchar list) : bool =
    if IntInf.<= (f, twoI) then true
    else List.all (fn chi => not (ZnStar.charIsOdd (znF, chi))) chars

  fun rootOfUnityCount (f : IntInf.int, hsF : IntInf.int list) : IntInf.int =
    if IntInf.<= (f, twoI) then twoI
    else
      let
        val f' = if IntInf.rem (f, twoI) = oneI then IntInf.* (twoI, f) else f
        fun liftOdd h =
          let val h0 = IntInf.mod (h, f) in
            if f' = f then h0
            else if IntInf.rem (h0, twoI) = oneI then h0
            else IntInf.+ (h0, f)
          end
      in
        List.foldl (fn (h, acc) => gcdInf (acc, IntInf.- (liftOdd h, oneI))) f' hsF
      end

  fun subcycloDegAndH (f : IntInf.int, hsF : IntInf.int list) : int * int list =
    if IntInf.<= (f, twoI) then (1, [1])
    else
      let
        val fInt = IntInf.toInt f
        val hArr = Array.array (fInt, false)
        val () = Array.update (hArr, 1, true)
        val coprime = List.filter (fn a => gcdInf (IntInf.fromInt a, f) = oneI)
          (List.tabulate (fInt - 1, fn i => i + 1))
        val hsClean = List.filter (fn h => gcdInf (h, f) = oneI)
          (List.map (fn h => IntInf.mod (h, f)) hsF)
        fun saturate () =
          let
            val cur = List.filter (fn a => Array.sub (hArr, a)) coprime
            val added = List.foldl (fn (h, ch) =>
              let val hI = IntInf.toInt h in
                List.foldl (fn (a, ch2) =>
                  let val p = (a * hI) mod fInt in
                    if Array.sub (hArr, p) then ch2
                    else (Array.update (hArr, p, true); true)
                  end) ch cur
              end) false hsClean
          in
            if added then saturate () else ()
          end
        val () = saturate ()
        val hElems = List.filter (fn a => Array.sub (hArr, a)) coprime
        val phiF = List.length coprime
      in
        (phiF div List.length hElems, hElems)
      end

  (* ---- subcycloHMinus ---- *)

  fun orbitPartitionOddChars (znF : ZnStar.group, chars : ZnStar.dchar list)
      : (ZnStar.dchar * IntInf.int) list =
    let
      val oddChars = List.filter (fn c => ZnStar.charIsOdd (znF, c)) chars
      fun keyOf c = ZnStar.conreyExp (znF, c)
      fun sortByKey [] = []
        | sortByKey [x] = [x]
        | sortByKey xs =
            let
              fun split [] = ([], [])
                | split [a] = ([a], [])
                | split (a :: b :: r) = let val (l, rt) = split r in (a :: l, b :: rt) end
              fun merge ([], ys) = ys
                | merge (xs0, []) = xs0
                | merge (a :: as0, b :: bs0) =
                    if IntInf.<= (keyOf a, keyOf b) then a :: merge (as0, b :: bs0)
                    else b :: merge (a :: as0, bs0)
              val (l, r) = split xs
            in
              merge (sortByKey l, sortByKey r)
            end
      val sorted = sortByKey oddChars
      fun collect ([], seen, acc) = List.rev acc
        | collect (c :: rest, seen, acc) =
            let val k = keyOf c in
              if List.exists (fn s => s = k) seen then collect (rest, seen, acc)
              else
                let
                  val ord = ZnStar.charOrder (znF, c)
                  val orb = ZnStar.charGalois (znF, c)
                  val orbKeys = List.map keyOf orb
                in
                  collect (rest, orbKeys @ seen, (c, ord) :: acc)
                end
            end
    in
      collect (sorted, [], [])
    end

  fun eulerPhi (n : IntInf.int) : int =
    if n = oneI then 1
    else
      let val {factors, ...} = FactorInt.factorInt n in
        IntInf.toInt (List.foldl (fn ((p, e), acc) =>
          IntInf.* (acc, IntInf.* (IntInf.- (p, oneI), powInf (p, e - 1)))) oneI factors)
      end

  fun cycloPoly (d : int) : IntPoly.t = SpecialPoly.cyclo d

  fun bernoulliNormOddOrbit (znF : ZnStar.group, chi : ZnStar.dchar, ord : IntInf.int) : Rational.t =
    let
      val (zn0, chi0) = ZnStar.charToPrimitive (znF, chi)
      val fChi = ZnStar.modulus zn0
      val fInt = IntInf.toInt fChi
      val dInt = IntInf.toInt ord
      (* Compute -B_{1, chi0} / 2 = -(1/(2*fChi)) sum_{a=1}^{fChi-1} a * chi0(a) *)
      val sArr = Array.array (dInt, zeroI)
      fun fill a =
        if a >= fInt then ()
        else
          (if gcdInf (IntInf.fromInt a, fChi) = oneI then
             let
               val r = ZnStar.charEvalRat (zn0, chi0, IntInf.fromInt a)
               val idx = IntInf.toInt (IntInf.mod (IntInf.* (Rational.num r, IntInf.quot (ord, Rational.den r)), ord))
             in
               Array.update (sArr, idx, IntInf.+ (Array.sub (sArr, idx), IntInf.fromInt a))
             end
           else ();
           fill (a + 1))
      val () = fill 1
      val negS = IntPoly.neg (IntPoly.fromCoeffs (Array.vector sArr))
      val phiD = cycloPoly dInt
      val degPhi = eulerPhi ord
      val num = IntPoly.resultant (phiD, negS)
      val den = powInf (IntInf.* (twoI, fChi), degPhi)
    in
      Rational.make (num, den)
    end

  fun unitIndexSubcyclo (degF : int, f : IntInf.int) : IntInf.int option =
    if IntInf.<= (f, twoI) then SOME oneI
    else
      let
        val {factors, ...} = FactorInt.factorInt f
        val r = List.length factors
        val phiF = eulerPhi f
      in
        if r = 1 then SOME oneI
        else if degF = phiF then SOME twoI
        else if r = 2 then
          case factors of
            [(p1, e1), (p2, _)] =>
              if (p1 = twoI andalso e1 = 2) orelse IntInf.> (p1, twoI) then
                SOME (if (phiF div degF) mod 2 = 1 then twoI else oneI)
              else NONE
          | _ => NONE
        else NONE
      end

  fun subcycloHMinusFromData (f : IntInf.int, znF : ZnStar.group, hsF : IntInf.int list, chars : ZnStar.dchar list)
      : IntInf.int =
    if IntInf.<= (f, twoI) orelse subcycloIsReal (f, znF, chars) then oneI
    else
      let
        val (degF, _) = subcycloDegAndH (f, hsF)
        val w = rootOfUnityCount (f, hsF)
        val orbits = orbitPartitionOddChars (znF, chars)
        val prodRat = List.foldl (fn ((chi, ord), acc) =>
          Rational.* (acc, bernoulliNormOddOrbit (znF, chi, ord))) Rational.one orbits
        val wProd = Rational.* (Rational.fromIntInf w, prodRat)
        val qVal =
          case unitIndexSubcyclo (degF, f) of
            SOME q => q
          | NONE =>
              if Rational.den wProd = twoI then twoI
              else
                let
                  val twoWProd = Rational.* (Rational.fromInt 2, wProd)
                in
                  if Rational.den twoWProd = oneI andalso IntInf.rem (Rational.num twoWProd, twoI) = oneI then twoI
                  else oneI
                end
        val resRat = Rational.* (Rational.fromIntInf qVal, wProd)
      in
        IntInf.abs (Rational.num resRat)
      end

  fun subcycloHMinus (n : IntInf.int, sub : AbelianGroup.subgroup) : IntInf.int =
    let
      val (f, znF, hsF, _) = minimalCycloSubgroup (n, sub)
      val chars = charsInConductor (f, znF, hsF)
    in
      subcycloHMinusFromData (f, znF, hsF, chars)
    end

  (* ---- subcycloIwasawa ---- *)

  fun pValuation (x : IntInf.int, p : IntInf.int) : int =
    if x = zeroI then 0
    else
      case MathBits.valuation (IntInf.abs x, p) of
        SOME (v, _) => v
      | NONE => 0

  fun layerSubgroupGens (f : IntInf.int, hsF : IntInf.int list, p : IntInf.int, nLayer : int)
      : IntInf.int * ZnStar.group * IntInf.int list =
    let
      val qLayer = if p = twoI then powInf (twoI, nLayer + 2) else powInf (p, nLayer + 1)
      val modN = lcmInf (f, qLayer)
      val znM = ZnStar.init modN
      (* Subgroup H_n = { x in (Z/modN Z)^* : x mod f in H_f and x mod qLayer in <1 + q0> } *)
      val q0 = if p = twoI then fourI else p
      val q0Lift =
        let
          val mOther = IntInf.quot (modN, qLayer)
          val g0 = IntInf.+ (oneI, q0)
        in
          if mOther = oneI then g0
          else
            let
              val rQ = Zn.make qLayer
              val rO = Zn.make mOther
            in
              case Zn.chinese ((rQ, Zn.ofInt (rQ, g0)), (rO, Zn.one rO)) of
                SOME (_, ans) => Zn.lift ans
              | NONE => g0
            end
        end
      val fLiftGens =
        let
          val mOther = IntInf.quot (modN, f)
          fun liftOne h =
            if gcdInf (h, f) <> oneI then oneI
            else if mOther = oneI then h
            else
              (* Lift h mod f and 1 mod (modN/f) if coprime; otherwise enumerate valid lifts *)
              let val g = gcdInf (f, mOther) in
                if g = oneI then
                  let val rF = Zn.make f val rO = Zn.make mOther in
                    case Zn.chinese ((rF, Zn.ofInt (rF, h)), (rO, Zn.one rO)) of
                      SOME (_, ans) => Zn.lift ans
                    | NONE => h
                  end
                else
                  let
                    val step = f
                    fun findCop k =
                      let val cand = IntInf.+ (h, IntInf.* (IntInf.fromInt k, step)) in
                        if IntInf.>= (cand, modN) then oneI
                        else if gcdInf (cand, modN) = oneI andalso
                                (IntInf.rem (IntInf.- (cand, oneI), q0) = zeroI orelse nLayer = 0)
                        then cand
                        else findCop (k + 1)
                      end
                  in
                    findCop 0
                  end
              end
        in
          List.map liftOne hsF
        end
      (* More generally, construct H_n explicitly as all x in (Z/modN Z)^* with x mod f in H_f and (x mod qLayer)^(p^n) == 1?
         Wait: Gal(Q(zeta_{qLayer})/Q_n) is generated by (Z/q0 Z)^* lifted to (Z/qLayer Z)^*!
         For p odd, (1 + p) generates Z_{p^n} and Teichmuller lifts of (Z/pZ)^* generate the (p-1)-torsion! *)
      val qTorsionLift =
        if p = twoI then
          (* -1 in (Z/2^{n+2}Z)^* if 4 \nmid f? Actually Q_n is fixed by <-1, 5^{2^n}> mod 2^{n+2} *)
          let val rQ = Zn.make qLayer val rO = Zn.make (IntInf.quot (modN, qLayer)) in
            if gcdInf (qLayer, IntInf.quot (modN, qLayer)) = oneI then
              [case Zn.chinese ((rQ, Zn.ofInt (rQ, IntInf.- (qLayer, oneI))), (rO, Zn.one rO)) of
                 SOME (_, a) => Zn.lift a | NONE => oneI]
            else []
          end
        else
          (* Primitive root g of (Z/pZ)^* raised to p^n mod p^{n+1} has order p-1 *)
          let
            val gP = Option.valOf (ZnStar.primRoot qLayer)
            val teich = powInf (gP, IntInf.toInt (powInf (p, nLayer)))
            val tMod = IntInf.mod (teich, qLayer)
            val mO = IntInf.quot (modN, qLayer)
          in
            if gcdInf (qLayer, mO) = oneI then
              let val rQ = Zn.make qLayer val rO = Zn.make mO in
                [case Zn.chinese ((rQ, Zn.ofInt (rQ, tMod)), (rO, Zn.one rO)) of
                   SOME (_, a) => Zn.lift a | NONE => oneI]
              end
            else []
          end
      val _ = q0Lift
      val _ = fLiftGens
      val _ = qTorsionLift
      (* Direct exact enumeration of H_n for small modN, or subgroup intersection *)
      val fInt = IntInf.toInt f
      val (_, hFElems) = subcycloDegAndH (f, hsF)
      val inHF = Array.array (fInt, false)
      val () = List.app (fn a => Array.update (inHF, a, true)) hFElems
      val qInt = IntInf.toInt qLayer
      (* Subgroup K_n <= (Z/qLayer Z)^* fixing Q_n: order (p-1) for p odd, 2 for p=2 *)
      val inKn = Array.array (qInt, false)
      val () =
        if p = twoI then
          (Array.update (inKn, 1, true); Array.update (inKn, qInt - 1, true))
        else
          let
            val gP = Option.valOf (ZnStar.primRoot qLayer)
            val pn = IntInf.toInt (powInf (p, nLayer))
            fun powModQ (b, e) =
              let
                fun go (x, k, acc) =
                  if k <= 0 then acc
                  else go (IntInf.mod (IntInf.* (x, x), qLayer), k div 2,
                           if k mod 2 = 1 then IntInf.mod (IntInf.* (acc, x), qLayer) else acc)
              in
                go (IntInf.mod (b, qLayer), e, oneI)
              end
            val genKn = powModQ (gP, pn)
            fun mark (cur, k) =
              if k >= IntInf.toInt p - 1 then ()
              else (Array.update (inKn, IntInf.toInt cur, true);
                    mark (IntInf.mod (IntInf.* (cur, genKn), qLayer), k + 1))
          in
            mark (oneI, 0)
          end
      val mInt = IntInf.toInt modN
      val hNList = List.filter (fn x =>
        gcdInf (IntInf.fromInt x, modN) = oneI andalso
        Array.sub (inHF, x mod fInt) andalso
        Array.sub (inKn, x mod qInt)) (List.tabulate (mInt - 1, fn i => i + 1))
    in
      (modN, znM, List.map IntInf.fromInt hNList)
    end

  fun subcycloIwasawa (p : IntInf.int, conductor : IntInf.int, sub : AbelianGroup.subgroup)
      : {lambda : int, mu : int, nu : int} =
    let
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "NfTables.subcycloIwasawa", "p must be prime")
        else ()
      val (f, znF, hsF, chars) = minimalCycloSubgroup (conductor, sub)
      val (degF, _) = subcycloDegAndH (f, hsF)
    in
      if degF = 1 orelse subcycloIsReal (f, znF, chars) then
        {lambda = 0, mu = 0, nu = 0}
      else if degF = 2 then
        let
          (* Imaginary quadratic field F = Q(sqrt(d)) *)
          val dAbs = f
          val d = IntInf.~ dAbs
        in
          if p = twoI then
            (* Kida's formula for p = 2 on Q(sqrt(-d)) *)
            let
              val m0 = if IntInf.rem (dAbs, fourI) = zeroI then IntInf.quot (dAbs, fourI) else dAbs
              val mOdd = if IntInf.rem (m0, twoI) = zeroI then IntInf.quot (m0, twoI) else m0
              val lam =
                if IntInf.<= (mOdd, threeI) then 0
                else
                  let val {factors, ...} = FactorInt.factorInt mOdd in
                    List.foldl (fn ((q, _), acc) =>
                      let
                        val v1 = pValuation (IntInf.- (q, oneI), twoI)
                        val v2 = pValuation (IntInf.+ (q, oneI), twoI)
                        val sh = v1 + v2 - 3
                        val term = if sh >= 0 then IntInf.toInt (powInf (twoI, sh)) else 0
                      in
                        acc + term
                      end) (~1) factors
                  end
              (* Compute nu from layers n = 0, 1, 2 *)
              val e0 = pValuation (subcycloHMinusFromData (f, znF, hsF, chars), twoI)
              fun layerExp k =
                let
                  val (mk, znK, hK) = layerSubgroupGens (f, hsF, twoI, k)
                  val cK = charsInConductor (mk, znK, hK)
                  val hk = subcycloHMinusFromData (mk, znK, hK, cK)
                in
                  pValuation (hk, twoI)
                end
              fun findNu (k, prevE) =
                if k >= 4 then prevE - lam * (k - 1)
                else
                  let val ek = layerExp k in
                    if ek - prevE = lam then ek - lam * k
                    else findNu (k + 1, ek)
                  end
              val nu = findNu (1, e0)
            in
              {lambda = lam, mu = 0, nu = nu}
            end
          else if p = threeI andalso dAbs = threeI then
            {lambda = 0, mu = 0, nu = 0}
          else
            (* Gold's theorem for odd prime p on Q(sqrt(d)) *)
            let
              val e0 = pValuation (subcycloHMinusFromData (f, znF, hsF, chars), p)
              val kron =
                if IntInf.rem (d, p) = zeroI then 0
                else
                  let
                    val half = IntInf.quot (IntInf.- (p, oneI), twoI)
                    fun powM (b, e, m) =
                      let
                        fun go (x, k, acc) =
                          if k = zeroI then acc
                          else go (IntInf.mod (IntInf.* (x, x), m), IntInf.~>> (k, 0w1),
                                   if IntInf.andb (k, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, x), m) else acc)
                      in
                        go (IntInf.mod (b, m), e, oneI)
                      end
                    val r = powM (d, half, p)
                  in
                    if r = oneI then 1 else ~1
                  end
            in
              if kron <> 1 andalso e0 = 0 then {lambda = 0, mu = 0, nu = 0}
              else
                let
                  val pInt = IntInf.toInt p
                  fun loop (nLayer, prevE, phiPn) =
                    let
                      val (mn, znN, hN) = layerSubgroupGens (f, hsF, p, nLayer)
                      val cN = charsInConductor (mn, znN, hN)
                      val en = pValuation (subcycloHMinusFromData (mn, znN, hN, cN), p)
                      val diff = en - prevE
                      val done = if kron <> 1 then diff < phiPn else diff <= phiPn
                    in
                      if done orelse nLayer >= 5 then {lambda = diff, mu = 0, nu = en - diff * nLayer}
                      else loop (nLayer + 1, en, phiPn * pInt)
                    end
                in
                  loop (1, e0, pInt - 1)
                end
            end
        end
      else
        (* General imaginary abelian field F: layer-by-layer Gold / Iwasawa stabilization *)
        let
          val _ =
            if p = twoI then
              MathError.raiseError (MathError.Unsupported, "NfTables.subcycloIwasawa",
                "p = 2 only supported for quadratic fields")
            else ()
          val pInt = IntInf.toInt p
          val e0 = pValuation (subcycloHMinusFromData (f, znF, hsF, chars), p)
          fun loop (nLayer, prevE, prevDiff, phiPn) =
            let
              val (mn, znN, hN) = layerSubgroupGens (f, hsF, p, nLayer)
              val cN = charsInConductor (mn, znN, hN)
              val en = pValuation (subcycloHMinusFromData (mn, znN, hN, cN), p)
              val diff = en - prevE
            in
              if (nLayer >= 2 andalso diff = prevDiff andalso diff < phiPn) orelse nLayer >= 4 then
                {lambda = diff, mu = 0, nu = en - diff * nLayer}
              else
                loop (nLayer + 1, en, diff, phiPn * pInt)
            end
        in
          loop (1, e0, ~1, pInt - 1)
        end
    end

  (* ---- subcycloPClGp ---- *)

  fun pSylowOfAbelian (p : IntInf.int, grp : AbelianGroup.t) : AbelianGroup.t =
    let
      val cyc = AbelianGroup.cyc grp
      val pParts = List.mapPartial (fn d =>
        let val v = pValuation (d, p) in
          if v > 0 then SOME (powInf (p, v)) else NONE
        end) cyc
    in
      AbelianGroup.fromCyc pParts
    end

  fun subcycloPClGp (p : IntInf.int, conductor : IntInf.int, sub : AbelianGroup.subgroup)
      : AbelianGroup.t =
    let
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "NfTables.subcycloPClGp", "p must be prime")
        else ()
      val (f, znF, hsF, _) = minimalCycloSubgroup (conductor, sub)
      val (degF, _) = subcycloDegAndH (f, hsF)
    in
      if degF = 1 then AbelianGroup.fromCyc []
      else if degF = 2 then
        let
          val chars = charsInConductor (f, znF, hsF)
          val d = if subcycloIsReal (f, znF, chars) then f else IntInf.~ f
          val {group = cl, ...} = QuadField.classUnit 128 d
        in
          pSylowOfAbelian (p, cl)
        end
      else
        let
          val pol = Galois.subcyclo (ZnStar.init conductor, sub)
          val b = Bnf.certify (Bnf.init {poly = pol, prec = 128, tech = NONE})
          val {group = cl, ...} = Bnf.classGroup b
        in
          pSylowOfAbelian (p, cl)
        end
    end

  (* ---- nfList: enumeration of number fields by Galois group & discriminant ---- *)

  fun parseGroupName (nameIn : string) : string * int * int =
    let
      val s = String.concat (List.map (fn c =>
        if Char.isSpace c then "" else String.str (Char.toUpper c)) (String.explode nameIn))
    in
      if s = "C1" orelse s = "1T1" orelse s = "1" then ("C1", 1, 1)
      else if s = "C2" orelse s = "S2" orelse s = "2T1" then ("C2", 2, 1)
      else if s = "C3" orelse s = "A3" orelse s = "3T1" then ("C3", 3, 1)
      else if s = "S3" orelse s = "D3" orelse s = "3T2" then ("S3", 3, 2)
      else if s = "C4" orelse s = "4T1" then ("C4", 4, 1)
      else if s = "V4" orelse s = "E4" orelse s = "C2XC2" orelse s = "4T2" then ("V4", 4, 2)
      else if s = "D4" orelse s = "4T3" then ("D4", 4, 3)
      else if s = "A4" orelse s = "4T4" then ("A4", 4, 4)
      else if s = "S4" orelse s = "4T5" then ("S4", 4, 5)
      else if s = "C5" orelse s = "5T1" then ("C5", 5, 1)
      else if s = "D5" orelse s = "5T2" then ("D5", 5, 2)
      else if s = "F5" orelse s = "M20" orelse s = "5T3" then ("F5", 5, 3)
      else if s = "A5" orelse s = "5T4" then ("A5", 5, 4)
      else if s = "S5" orelse s = "5T5" then ("S5", 5, 5)
      else if s = "C6" orelse s = "6T1" then ("C6", 6, 1)
      else if s = "D6" orelse s = "S3(6)" orelse s = "D6(6)" orelse s = "6T2" then ("D6", 6, 2)
      else if s = "D6(12)" orelse s = "6T3" then ("D6(12)", 6, 3)
      else if s = "A4(6)" orelse s = "6T4" then ("A4(6)", 6, 4)
      else if s = "A5(6)" orelse s = "PSL2(5)" orelse s = "6T12" then ("A5(6)", 6, 12)
      else if s = "C7" orelse s = "7T1" then ("C7", 7, 1)
      else if s = "D7" orelse s = "7T2" then ("D7", 7, 2)
      else if s = "M21" orelse s = "7T3" then ("M21", 7, 3)
      else if s = "M42" orelse s = "7T4" then ("M42", 7, 4)
      else if s = "C9" orelse s = "9T1" then ("C9", 9, 1)
      else if s = "C3XC3" orelse s = "9T2" then ("C3xC3", 9, 2)
      else if s = "D9" orelse s = "9T3" then ("D9", 9, 3)
      else if s = "M11" orelse s = "11T6" then ("M11", 11, 6)
      else if s = "L11" orelse s = "PSL2(11)" orelse s = "11T5" then ("L11", 11, 5)
      else if String.isPrefix "C" s then
        (case Int.fromString (String.extract (s, 1, NONE)) of
           SOME d => ("C" ^ Int.toString d, d, 1)
         | NONE => MathError.raiseError (MathError.Unsupported, "NfTables.nfList", "unsupported group '" ^ nameIn ^ "'"))
      else if String.isPrefix "D" s then
        (case Int.fromString (String.extract (s, 1, NONE)) of
           SOME d => ("D" ^ Int.toString d, d, 2)
         | NONE => MathError.raiseError (MathError.Unsupported, "NfTables.nfList", "unsupported group '" ^ nameIn ^ "'"))
      else
        (* Parse nTk *)
        let
          val parts = String.fields (fn c => c = #"T") s
        in
          case parts of
            [nStr, kStr] =>
              (case (Int.fromString nStr, Int.fromString kStr) of
                 (SOME d, SOME k) => (Int.toString d ^ "T" ^ Int.toString k, d, k)
               | _ => MathError.raiseError (MathError.Unsupported, "NfTables.nfList",
                        "unsupported group '" ^ nameIn ^ "'"))
          | _ => MathError.raiseError (MathError.Unsupported, "NfTables.nfList",
                   "unsupported group '" ^ nameIn ^ "'")
        end
    end

  fun matchesOnlyReal (onlyReal : bool option, poly : IntPoly.t) : bool =
    case onlyReal of
      NONE => true
    | SOME wantReal =>
        let
          val n = IntPoly.degree poly
          val nr = PolyFactor.sturmCount (RatPoly.fromIntPoly poly, NONE)
        in
          if wantReal then nr = n else nr < n
        end

  fun dedupReducedPolys (ps : (IntInf.int * IntPoly.t) list) : IntPoly.t list =
    let
      fun cmpPol (a : IntPoly.t, b : IntPoly.t) : order =
        let
          val da = IntPoly.degree a
          val db = IntPoly.degree b
        in
          case Int.compare (da, db) of
            EQUAL =>
              let
                fun go i =
                  if i < 0 then EQUAL
                  else
                    case IntInf.compare (IntPoly.coeff (a, i), IntPoly.coeff (b, i)) of
                      EQUAL => go (i - 1)
                    | ord => ord
              in
                go da
              end
          | ord => ord
        end
      fun sort [] = []
        | sort [x] = [x]
        | sort xs =
            let
              fun split [] = ([], [])
                | split [a] = ([a], [])
                | split (a :: b :: r) = let val (l, rt) = split r in (a :: l, b :: rt) end
              fun merge ([], ys) = ys
                | merge (xs0, []) = xs0
                | merge ((d1, p1) :: as0, (d2, p2) :: bs0) =
                    case IntInf.compare (d1, d2) of
                      LESS => (d1, p1) :: merge (as0, (d2, p2) :: bs0)
                    | GREATER => (d2, p2) :: merge ((d1, p1) :: as0, bs0)
                    | EQUAL =>
                        (case cmpPol (p1, p2) of
                           GREATER => (d2, p2) :: merge ((d1, p1) :: as0, bs0)
                         | _ => (d1, p1) :: merge (as0, (d2, p2) :: bs0))
              val (l, r) = split xs
            in
              merge (sort l, sort r)
            end
      val sorted = sort ps
      fun uniq ([], acc) = List.rev acc
        | uniq ([(_, p)], acc) = List.rev (p :: acc)
        | uniq ((d1, p1) :: (d2, p2) :: rest, acc) =
            if d1 = d2 andalso p1 = p2 then uniq ((d2, p2) :: rest, acc)
            else uniq ((d2, p2) :: rest, p1 :: acc)
    in
      uniq (sorted, [])
    end

  fun primeCyclicFields (p : int, dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    if onlyReal = SOME false then []
    else
      let
        val pInf = IntInf.fromInt p
        val p2 = IntInf.* (pInf, pInf)
        (* Discriminant of C_p field of conductor f is f^{p - 1} *)
        fun isValidConductor (f : IntInf.int) : bool =
          if IntInf.<= (f, oneI) then false
          else
            let val {factors, ...} = FactorInt.factorInt f in
              List.all (fn (q, e) =>
                if q = pInf then e = 2
                else e = 1 andalso IntInf.rem (q, pInf) = oneI) factors
            end
        fun findConds (fInt : int, acc : IntPoly.t list) : IntPoly.t list =
          let
            val f = IntInf.fromInt fInt
            val d = powInf (f, p - 1)
          in
            if IntInf.> (d, dMax) then List.rev acc
            else if IntInf.< (d, dMin) orelse not (isValidConductor f) then
              findConds (fInt + 1, acc)
            else
              let
                val zn = ZnStar.init f
                val ab = ZnStar.abelianGroup zn
                val subs = AbelianGroup.subgroupList {bound = SOME pInf, exactIndex = true} ab
                val matching = List.mapPartial (fn sub =>
                  let
                    val (fMin, _, _, _) = minimalCycloSubgroup (f, sub)
                  in
                    if fMin = f then SOME (Galois.subcyclo (zn, sub))
                    else NONE
                  end) subs
              in
                findConds (fInt + 1, List.revAppend (matching, acc))
              end
          end
        val _ = p2
      in
        findConds (2, [])
      end

  fun listS3Fields (dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    let
      val fourI = IntInf.fromInt 4
      val eightI = IntInf.fromInt 8
      val nineI = IntInf.fromInt 9
      val sixteenI = IntInf.fromInt 16
      val twentySevenI = IntInf.fromInt 27
      fun isqrtFloor (n : IntInf.int) : IntInf.int =
        if IntInf.<= (n, zeroI) then zeroI else #1 (MathBits.sqrtInt n)
      fun icbrtFloor (n : IntInf.int) : IntInf.int =
        if IntInf.<= (n, zeroI) then zeroI
        else
          let
            fun hiBound x =
              if IntInf.> (IntInf.* (x, IntInf.* (x, x)), n) then x
              else hiBound (IntInf.* (twoI, x))
            fun bsearch (lo, hi) =
              if IntInf.>= (lo, hi) then lo
              else
                let
                  val mid = IntInf.quot (IntInf.+ (IntInf.+ (lo, hi), oneI), twoI)
                  val cube = IntInf.* (mid, IntInf.* (mid, mid))
                in
                  if IntInf.<= (cube, n) then bsearch (mid, hi)
                  else bsearch (lo, IntInf.- (mid, oneI))
                end
          in
            bsearch (oneI, hiBound oneI)
          end
      fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
        let
          fun g (x, y) = if y = zeroI then x else g (y, IntInf.rem (x, y))
        in
          g (IntInf.abs a, IntInf.abs b)
        end
      fun isSquareFreeInf (n : IntInf.int) : bool =
        if IntInf.<= (n, zeroI) then false
        else if n = oneI then true
        else if IntInf.rem (n, fourI) = zeroI then false
        else
          let
            val n1 = if IntInf.rem (n, twoI) = zeroI then IntInf.quot (n, twoI) else n
            fun checkOdd (m, p) =
              if IntInf.> (IntInf.* (p, p), m) then true
              else if IntInf.rem (m, p) = zeroI then
                let val m' = IntInf.quot (m, p) in
                  if IntInf.rem (m', p) = zeroI then false
                  else checkOdd (m', IntInf.+ (p, twoI))
                end
              else checkOdd (m, IntInf.+ (p, twoI))
          in
            checkOdd (n1, threeI)
          end
      fun sfloordiv (m : IntInf.int, d : IntInf.int) : IntInf.int = IntInf.div (m, d)
      fun sceildiv (m : IntInf.int, d : IntInf.int) : IntInf.int = IntInf.~ (IntInf.div (IntInf.~ m, d))
      fun checkForm (a, b, c, d, pVal, qVal, rVal, bigD) : (IntInf.int * IntPoly.t) option =
        let
          val df = IntInf.quot (bigD, threeI)
          val absDf = IntInf.abs df
        in
          if IntInf.< (absDf, dMin) orelse IntInf.> (absDf, dMax) then NONE
          else if IntInf.> (df, zeroI) andalso #2 (MathBits.sqrtInt df) = zeroI then NONE
          else
            let
              val f = gcdInf (gcdInf (pVal, qVal), rVal)
              val oddF = IntInf.rem (f, twoI) <> zeroI
              val mod2Ok =
                if oddF then
                  let val e = IntInf.mod (bigD, sixteenI) in
                    e <> zeroI andalso e <> IntInf.fromInt 12
                  end
                else IntInf.mod (bigD, eightI) <> zeroI
            in
              if not mod2Ok then NONE
              else
                let
                  val mod3Ok =
                    if IntInf.rem (f, threeI) = zeroI then
                      if IntInf.rem (a, nineI) = zeroI
                         orelse (IntInf.rem (a, threeI) <> zeroI andalso IntInf.rem (d, nineI) = zeroI)
                      then false
                      else
                        let
                          val cond9 =
                            if IntInf.rem (a, threeI) <> zeroI andalso IntInf.rem (d, threeI) <> zeroI then
                              let
                                val eSign = if IntInf.rem (IntInf.- (a, d), threeI) <> zeroI then ~oneI else oneI
                                val expr = IntInf.- (IntInf.+ (a, c), IntInf.* (eSign, IntInf.+ (b, d)))
                              in
                                IntInf.rem (expr, nineI) <> zeroI
                              end
                            else true
                        in
                          cond9 andalso isSquareFreeInf (IntInf.quot (f, nineI))
                        end
                    else
                      IntInf.rem (bigD, twentySevenI) <> zeroI andalso isSquareFreeInf f
                in
                  if not mod3Ok then NONE
                  else
                    let
                      val ff = IntInf.* (f, f)
                      val t0 = IntInf.quot (IntInf.abs bigD, ff)
                      fun strip2 x = if IntInf.rem (x, twoI) = zeroI then strip2 (IntInf.quot (x, twoI)) else x
                      fun strip3 x = if IntInf.rem (x, threeI) = zeroI then strip3 (IntInf.quot (x, threeI)) else x
                      val t = strip3 (strip2 t0)
                    in
                      if gcdInf (t, f) <> oneI orelse not (isSquareFreeInf t) then NONE
                      else
                        let
                          val aa = IntInf.* (a, a)
                          val rawP = IntPoly.fromDescCoeffs [oneI, b, IntInf.* (c, a), IntInf.* (d, aa)]
                          val (pCan, _) = Nf.polRedAbs rawP
                        in
                          SOME (absDf, pCan)
                        end
                    end
                end
            end
        end
      fun cubicReal (acc : (IntInf.int * IntPoly.t) list) : (IntInf.int * IntPoly.t) list =
        if IntInf.< (dMax, IntInf.fromInt 148) then acc
        else
          let
            val x = dMax
            val xinf = dMin
            val sqx = IntInf.+ (isqrtFloor x, oneI)
            val sq3x = IntInf.+ (isqrtFloor (IntInf.* (threeI, x)), oneI)
            val sqx4 = IntInf.+ (isqrtFloor sqx, oneI)
            val cplus = IntInf.+ (IntInf.quot (IntInf.* (IntInf.fromInt 12, x), IntInf.fromInt 216), oneI)
            val cminus = IntInf.~ (IntInf.+ (IntInf.quot (IntInf.* (IntInf.fromInt 82, x), IntInf.fromInt 216), oneI))
            val cmin = IntInf.~ (IntInf.+ (IntInf.quot (sq3x, fourI), oneI))
            val bigDmin = IntInf.~ (IntInf.+ (IntInf.quot (IntInf.* (fourI, sqx), twentySevenI), oneI))
            val bigDsup = IntInf.+ (IntInf.quot (sq3x, IntInf.fromInt 36), oneI)
            val aLim = IntInf.+ (IntInf.quot (IntInf.* (twoI, sqx4), IntInf.fromInt 5), oneI)
            val bsup = IntInf.+ (IntInf.* (twoI, sqx4), oneI)
            val binf = IntInf.~ (IntInf.+ (sqx4, oneI))
            fun loopA (a, aAcc) =
              if IntInf.> (a, aLim) then aAcc
              else
                let
                  val a3 = IntInf.* (threeI, a)
                  val a9 = IntInf.* (nineI, a)
                  val csupa = IntInf.+ (icbrtFloor (sfloordiv (cplus, a)), oneI)
                  val cinfa = IntInf.~ (IntInf.+ (icbrtFloor (IntInf.~ (sceildiv (cminus, a))), oneI))
                  val dsupa = IntInf.+ (sfloordiv (bigDsup, a), oneI)
                  val dinfa = IntInf.- (sceildiv (bigDmin, a), oneI)
                  fun loopB (b, bAcc) =
                    if IntInf.> (b, bsup) then bAcc
                    else
                      let
                        val bb = IntInf.* (b, b)
                        val b3 = IntInf.* (threeI, b)
                        val gcdab = gcdInf (a, b)
                        val (cinfB, csupB, dinfB, dsupB) =
                          if b = zeroI then (cinfa, csupa, dinfa, dsupa)
                          else
                            let
                              val bbb = IntInf.* (bb, b)
                              val sqxb = IntInf.quot (sqx, IntInf.abs b)
                              val (c1, c2, d1, d2) =
                                if IntInf.< (b, zeroI) then
                                  (~sqxb, ~oneI, sceildiv (cplus, bbb), sfloordiv (cminus, bbb))
                                else
                                  (cmin, IntInf.min (csupa, sqxb), sceildiv (cminus, bbb), sfloordiv (cplus, bbb))
                            in
                              (IntInf.max (cinfa, c1), c2, IntInf.max (dinfa, d1), IntInf.min (dsupa, d2))
                            end
                        fun loopC (c, cAcc) =
                          if IntInf.> (c, csupB) then cAcc
                          else
                            let
                              val gcdabc = gcdInf (gcdab, c)
                              val bc = IntInf.* (b, c)
                              val cc = IntInf.* (c, c)
                              val pVal = IntInf.- (bb, IntInf.* (a3, c))
                              val dsupC = IntInf.min (dsupB, sfloordiv (bc, a9))
                              val dinfC =
                                if c = zeroI then dinfB
                                else IntInf.max (dinfB, sceildiv (IntInf.- (bc, IntInf.quot (IntInf.* (fourI, x), IntInf.* (cc, threeI))), a9))
                              fun loopD (d, dAcc) =
                                if IntInf.> (d, dsupC) then dAcc
                                else if gcdInf (gcdabc, d) <> oneI then loopD (IntInf.+ (d, oneI), dAcc)
                                else
                                  let
                                    val qVal = IntInf.- (bc, IntInf.* (a9, d))
                                  in
                                    if IntInf.< (qVal, zeroI) orelse IntInf.> (qVal, pVal) then
                                      loopD (IntInf.+ (d, oneI), dAcc)
                                    else if qVal = zeroI andalso IntInf.<= (b, zeroI) then
                                      loopD (IntInf.+ (d, oneI), dAcc)
                                    else
                                      let
                                        val rVal = IntInf.- (cc, IntInf.* (b3, d))
                                      in
                                        if IntInf.> (pVal, rVal) then
                                          loopD (IntInf.+ (d, oneI), dAcc)
                                        else
                                          let
                                            val bigD = IntInf.- (IntInf.* (fourI, IntInf.* (pVal, rVal)), IntInf.* (qVal, qVal))
                                            val df = IntInf.quot (bigD, threeI)
                                          in
                                            if IntInf.> (df, x) orelse IntInf.< (df, xinf) then
                                              loopD (IntInf.+ (d, oneI), dAcc)
                                            else if pVal = qVal andalso (qVal = rVal orelse IntInf.>= (IntInf.abs b, IntInf.abs (IntInf.- (a3, b)))) then
                                              loopD (IntInf.+ (d, oneI), dAcc)
                                            else if pVal = rVal andalso (IntInf.> (a, IntInf.abs d) orelse (a = IntInf.abs d andalso IntInf.>= (IntInf.abs b, IntInf.abs c))) then
                                              loopD (IntInf.+ (d, oneI), dAcc)
                                            else
                                              case checkForm (a, b, c, d, pVal, qVal, rVal, bigD) of
                                                SOME entry => loopD (IntInf.+ (d, oneI), entry :: dAcc)
                                              | NONE => loopD (IntInf.+ (d, oneI), dAcc)
                                          end
                                      end
                                  end
                            in
                              loopC (IntInf.+ (c, oneI), loopD (dinfC, cAcc))
                            end
                      in
                        loopB (IntInf.+ (b, oneI), loopC (cinfB, bAcc))
                      end
                in
                  loopA (IntInf.+ (a, oneI), loopB (binf, aAcc))
                end
          in
            loopA (oneI, acc)
          end
      fun cubicImag (acc : (IntInf.int * IntPoly.t) list) : (IntInf.int * IntPoly.t) list =
        if IntInf.< (dMax, IntInf.fromInt 23) then acc
        else
          let
            val xLoop = IntInf.max (dMax, IntInf.fromInt 31)
            val sqx = IntInf.+ (isqrtFloor (IntInf.quot (xLoop, twentySevenI)), oneI)
            val sqx4 = IntInf.+ (isqrtFloor sqx, oneI)
            val cplus = IntInf.+ (IntInf.* (threeI, xLoop), oneI)
            val bigDsup = IntInf.+ (IntInf.* (threeI, sqx), oneI)
            val lima = IntInf.+ (IntInf.* (twoI, sqx4), oneI)
            val limb = IntInf.+ (IntInf.* (fourI, sqx4), oneI)
            val x4 = IntInf.* (fourI, xLoop)
            fun loopA (a, aAcc) =
              if IntInf.> (a, lima) then aAcc
              else
                let
                  val a3 = IntInf.* (threeI, a)
                  val a9 = IntInf.* (nineI, a)
                  val csupa = IntInf.+ (icbrtFloor (IntInf.quot (cplus, a)), oneI)
                  val dsupa = IntInf.+ (IntInf.quot (bigDsup, a), oneI)
                  fun loopB (b, bAcc) =
                    if IntInf.> (b, limb) then bAcc
                    else
                      let
                        val b3 = IntInf.* (threeI, b)
                        val bb = IntInf.* (b, b)
                        val gcdab = gcdInf (a, b)
                        val apb = IntInf.+ (a, b)
                        val amb = IntInf.- (a, b)
                        val dsupb = if b <> zeroI then IntInf.min (dsupa, IntInf.quot (cplus, IntInf.* (bb, b))) else dsupa
                        val csup = if b <> zeroI then IntInf.min (csupa, IntInf.quot (IntInf.* (fourI, bigDsup), b)) else csupa
                        fun loopC (c, cAcc) =
                          if IntInf.> (c, csup) then cAcc
                          else
                            let
                              val gcdabc = gcdInf (gcdab, c)
                              val bc = IntInf.* (b, c)
                              val cc = IntInf.* (c, c)
                              val pVal = IntInf.- (bb, IntInf.* (a3, c))
                              val dinf0 = if b <> zeroI then IntInf.~ dsupb else oneI
                              val (dsup1, dinf1) =
                                if c <> zeroI then
                                  let val t = IntInf.quot (x4, cc) in
                                    (IntInf.min (dsupb, sfloordiv (IntInf.+ (bc, t), a)),
                                     IntInf.max (dinf0, sceildiv (IntInf.- (bc, t), a)))
                                  end
                                else (dsupb, dinf0)
                              val dinf = IntInf.max (dinf1, sceildiv (IntInf.+ (IntInf.* (IntInf.~ amb, IntInf.+ (amb, c)), oneI), a))
                              val dsup = IntInf.min (dsup1, sfloordiv (IntInf.- (IntInf.* (apb, IntInf.+ (apb, c)), oneI), a))
                              fun loopD (d, dAcc) =
                                if IntInf.> (d, dsup) then dAcc
                                else if d = zeroI orelse gcdInf (gcdabc, d) <> oneI then
                                  loopD (IntInf.+ (d, oneI), dAcc)
                                else if IntInf.<= (IntInf.+ (IntInf.* (d, IntInf.- (d, b)), IntInf.* (a, IntInf.- (c, a))), zeroI) then
                                  loopD (IntInf.+ (d, oneI), dAcc)
                                else
                                  let
                                    val qVal = IntInf.- (bc, IntInf.* (a9, d))
                                    val rVal = IntInf.- (cc, IntInf.* (b3, d))
                                    val bigD = IntInf.- (IntInf.* (fourI, IntInf.* (pVal, rVal)), IntInf.* (qVal, qVal))
                                  in
                                    case checkForm (a, b, c, d, pVal, qVal, rVal, bigD) of
                                      SOME entry => loopD (IntInf.+ (d, oneI), entry :: dAcc)
                                    | NONE => loopD (IntInf.+ (d, oneI), dAcc)
                                  end
                            in
                              loopC (IntInf.+ (c, oneI), loopD (dinf, cAcc))
                            end
                      in
                        loopB (IntInf.+ (b, oneI), loopC (IntInf.~ csup, bAcc))
                      end
                in
                  loopA (IntInf.+ (a, oneI), loopB (zeroI, aAcc))
                end
          in
            loopA (oneI, acc)
          end
      val realAcc = if onlyReal = SOME false then [] else cubicReal []
      val allAcc = if onlyReal = SOME true then realAcc else cubicImag realAcc
    in
      dedupReducedPolys allAcc
    end

  fun listC4Fields (dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    let
      val fMax = IntInf.toInt (#1 (MathBits.sqrtInt dMax))
      fun isValidC4Cond (f : IntInf.int) : bool =
        if IntInf.< (f, IntInf.fromInt 5) then false
        else
          let val {factors, ...} = FactorInt.factorInt f in
            List.all (fn (q, e) =>
              if q = twoI then e = 2 orelse e = 3 orelse e = 4
              else if IntInf.rem (q, fourI) = oneI then e = 1
              else e = 1) factors
          end
      fun loop (fInt : int, acc : (IntInf.int * IntPoly.t) list) =
        if fInt > fMax then dedupReducedPolys acc
        else
          let val f = IntInf.fromInt fInt in
            if not (isValidC4Cond f) then loop (fInt + 1, acc)
            else
              let
                val zn = ZnStar.init f
                val ab = ZnStar.abelianGroup zn
                val subs = AbelianGroup.subgroupList {bound = SOME fourI, exactIndex = true} ab
                fun procSub (sub, a2) =
                  let
                    val (fMin, znF, hsF, chars) = minimalCycloSubgroup (f, sub)
                  in
                    if fMin <> f then a2
                    else
                      let
                        val isCyclic = List.exists (fn c => ZnStar.charOrder (znF, c) = fourI) chars
                      in
                        if not isCyclic then a2
                        else
                          let
                            val isReal = subcycloIsReal (f, znF, chars)
                            val okReal =
                              case onlyReal of
                                NONE => true
                              | SOME b => b = isReal
                          in
                            if not okReal then a2
                            else
                              let
                                val f2 =
                                  case List.find (fn c => ZnStar.charOrder (znF, c) = twoI) chars of
                                    SOME c2 => ZnStar.charConductor (znF, c2)
                                  | NONE => oneI
                                val discK = IntInf.* (f2, IntInf.* (f, f))
                              in
                                if IntInf.< (discK, dMin) orelse IntInf.> (discK, dMax) then a2
                                else
                                  let val pol = Galois.subcyclo (zn, sub) in
                                    (discK, #1 (Nf.polRedAbs pol)) :: a2
                                  end
                              end
                          end
                      end
                  end
              in
                loop (fInt + 1, List.foldl procSub acc subs)
              end
          end
    in
      loop (5, [])
    end

  fun listV4Fields (dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    let
      val maxD12 = IntInf.fromInt (IntInf.toInt (#1 (MathBits.sqrtInt dMax)))
      val discs = fundamentalDiscsInRange (twoI, maxD12, if onlyReal = SOME true then SOME true else NONE)
      fun corediscProduct (d1 : IntInf.int, d2 : IntInf.int) : IntInf.int =
        let
          val prod = IntInf.* (d1, d2)
          val sgn = if IntInf.< (prod, zeroI) then IntInf.~ oneI else oneI
          val {factors, ...} = FactorInt.factorInt (IntInf.abs prod)
          val sf = List.foldl (fn ((p, e), acc) => if e mod 2 = 1 then IntInf.* (acc, p) else acc) sgn factors
        in
          if IntInf.mod (sf, fourI) = oneI then sf else IntInf.* (fourI, sf)
        end
      fun pairLoop ([], acc) = acc
        | pairLoop (d1 :: rest, acc) =
            let
              val a2 = List.foldl (fn (d2, a3) =>
                let
                  val d3 = corediscProduct (d1, d2)
                  val discK = IntInf.* (IntInf.abs d1, IntInf.* (IntInf.abs d2, IntInf.abs d3))
                  val isReal = IntInf.> (d1, zeroI) andalso IntInf.> (d2, zeroI)
                  val okReal = case onlyReal of NONE => true | SOME b => b = isReal
                in
                  if not okReal orelse IntInf.< (discK, dMin) orelse IntInf.> (discK, dMax) then a3
                  else if IntInf.< (IntInf.abs d3, IntInf.abs d2) then a3
                  else
                    let
                      val comps = Nf.compositum (QuadField.poly d1, QuadField.poly d2)
                    in
                      case comps of
                        c :: _ => (discK, #1 (Nf.polRedAbs (#poly c))) :: a3
                      | [] => a3
                    end
                end) acc rest
            in
              pairLoop (rest, a2)
            end
    in
      dedupReducedPolys (pairLoop (discs, []))
    end

  fun listD4Fields (dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    let
      val maxD = #1 (MathBits.sqrtInt dMax)
      val discs = fundamentalDiscsInRange (twoI, maxD, NONE)
      fun procBase (d : IntInf.int, acc : (IntInf.int * IntPoly.t) list) =
        let
          val d2 = IntInf.* (d, d)
          val relBound = IntInf.toInt (IntInf.quot (dMax, d2))
        in
          if relBound < 1 then acc
          else
            let
              val k2Pol = QuadField.poly d
              val bnf2 = Bnf.init {poly = k2Pol, prec = 128, tech = NONE}
              val nf2 = Bnf.nf bnf2
              val cands = Bnr.discList (bnf2, relBound, NONE)
              fun procMod ({modulus, degree = _, absDisc = _} : {modulus : Ideal.modulus, degree : IntInf.int, absDisc : IntInf.int}, a2) =
                let
                  val r = Bnr.init (bnf2, modulus, true)
                  val grp = Bnr.group r
                in
                  if IntInf.rem (AbelianGroup.order grp, twoI) <> zeroI then a2
                  else
                    let
                      val subs = AbelianGroup.subgroupList {bound = SOME twoI, exactIndex = true} grp
                      fun procSub (sub, a3) =
                        if not (Bnr.isConductor (r, SOME sub)) then a3
                        else
                          case Bnr.classField (r, SOME sub) of
                            [relP] =>
                              let
                                val {absPoly = absPol, ...} = Rnf.equation (nf2, relP)
                              in
                                if not (PolyFactor.isIrreducibleInt absPol) then a3
                                else
                                  let
                                    val nf4 = Nf.init {poly = absPol, prec = 128, partialMaxOrder = true}
                                    val discK = IntInf.abs (Nf.fieldDisc nf4)
                                  in
                                    if IntInf.< (discK, dMin) orelse IntInf.> (discK, dMax) then a3
                                    else if not (matchesOnlyReal (onlyReal, absPol)) then a3
                                    else
                                      let val gid = Galois.polGalois (MathData.defaultConfig, absPol) in
                                        if #index gid = 3 then (discK, #1 (Nf.polRedAbs absPol)) :: a3
                                        else a3
                                      end
                                  end
                              end
                          | _ => a3
                    in
                      List.foldl procSub a2 subs
                    end
                end
            in
              List.foldl procMod acc cands
            end
        end
    in
      dedupReducedPolys (List.foldl procBase [] discs)
    end

  (* Built-in A5 fallback polynomials for small discriminants when nflistdata is absent *)
  val builtinA5Real : (int list * IntInf.int) list = [
    ([9, 18, ~5, ~11, 0, 1], IntInf.fromInt 1762),
    ([~11, 11, 11, ~7, ~2, 1], IntInf.fromInt 2277),
    ([8, 24, ~2, ~14, 0, 1], IntInf.fromInt 2482),
    ([16, 32, 0, ~13, ~1, 1], IntInf.fromInt 2486),
    ([~31, 30, 17, ~12, ~2, 1], IntInf.fromInt 2649)
  ]

  val builtinA5Complex : (int list * IntInf.int) list = [
    ([2, ~2, 2, 0, ~1, 1], IntInf.fromInt 136),
    ([~1, 1, 2, 1, ~1, 1], IntInf.fromInt 207),
    ([2, 3, ~2, ~2, 0, 1], IntInf.fromInt 232),
    ([2, ~1, 3, ~1, ~2, 1], IntInf.fromInt 265),
    ([~8, 10, ~8, 6, ~2, 1], IntInf.fromInt 344)
  ]

  fun listA5FromData (cfg : MathData.config, dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option)
      : IntPoly.t list =
    let
      val fMin = #1 (MathBits.sqrtInt dMin)
      val fMax = #1 (MathBits.sqrtInt dMax)
      fun scanBuiltin entries =
        List.mapPartial (fn (cs, f) =>
          let val disc = IntInf.* (f, f) in
            if IntInf.>= (disc, dMin) andalso IntInf.<= (disc, dMax) then
              SOME (disc, IntPoly.fromCoeffs (Vector.fromList (List.map IntInf.fromInt cs)))
            else NONE
          end) entries
      fun readBucketDir (dirPath : string, acc : (IntInf.int * IntPoly.t) list) =
        let
          val bStart = IntInf.toInt (IntInf.quot (fMin, IntInf.fromInt 100000))
          val bEnd = IntInf.toInt (IntInf.quot (fMax, IntInf.fromInt 100000))
          fun parseEntry (datum : MathData.datum) : (IntInf.int * IntPoly.t) option =
            case datum of
              MathData.DVec v =>
                if Vector.length v >= 2 then
                  (case (Vector.sub (v, 0), Vector.sub (v, 1)) of
                     (MathData.DVec csV, MathData.DInt fVal) =>
                       let
                         val disc = IntInf.* (fVal, fVal)
                         fun toInt (MathData.DInt k) = k
                           | toInt (MathData.DNeg d) = IntInf.~ (toInt d)
                           | toInt _ = zeroI
                       in
                         if IntInf.>= (disc, dMin) andalso IntInf.<= (disc, dMax) then
                           SOME (disc, IntPoly.fromCoeffs (Vector.map toInt csV))
                         else NONE
                       end
                   | _ => NONE)
                else NONE
            | _ => NONE
          fun loopB (b, a2) =
            if b > bEnd then a2
            else
              let val p = OS.Path.concat (dirPath, Int.toString b) in
                if OS.FileSys.access (p, [OS.FileSys.A_READ]) then
                  let
                    val txt = readBoundedText (#budget cfg, "NfTables.nfList", p)
                    val lines = String.fields (fn c => c = #"\n") txt
                    val parsed = List.mapPartial (fn ln =>
                      if String.size ln = 0 then NONE
                      else parseEntry (MathData.parseDatum (#budget cfg, ln))
                           handle _ => NONE) lines
                  in
                    loopB (b + 1, parsed @ a2)
                  end
                else loopB (b + 1, a2)
              end
        in
          loopB (bStart, acc)
        end
    in
      case resolvePackageDir (cfg, "nflistdata") of
        SOME dir =>
          let
            val a5Dir = OS.Path.concat (OS.Path.concat (dir, "5"), "4")
            val r0 =
              if onlyReal = SOME false then []
              else readBucketDir (OS.Path.concat (a5Dir, "0"), [])
            val r2 =
              if onlyReal = SOME true then []
              else readBucketDir (OS.Path.concat (a5Dir, "2"), [])
          in
            dedupReducedPolys (r0 @ r2)
          end
      | NONE =>
          let
            val r0 = if onlyReal = SOME false then [] else scanBuiltin builtinA5Real
            val r2 = if onlyReal = SOME true then [] else scanBuiltin builtinA5Complex
          in
            dedupReducedPolys (r0 @ r2)
          end
    end

  fun specializeQT (cfg : MathData.config, deg : int, tIdx : int,
                    dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    let
      val qtOpt =
        case resolvePackageDir (cfg, "nflistdata") of
          SOME dir =>
            let val p = OS.Path.concat (OS.Path.concat (OS.Path.concat (dir, Int.toString deg), Int.toString tIdx), "QT")
            in if OS.FileSys.access (p, [OS.FileSys.A_READ]) then SOME (readBoundedText (#budget cfg, "NfTables.nfList", p))
               else NONE
            end
        | NONE => NONE
    in
      case qtOpt of
        NONE => []
      | SOME txt =>
          let
            val lines = List.filter (fn l => String.size l > 0) (String.fields (fn c => c = #"\n") txt)
            val tValues = if deg <= 7 then [2, ~1, 0, ~2, 3, ~4, 1, ~3, 4, ~5, 5] else [0, 1, 2, ~1]
            fun partialPolRed (p : IntPoly.t) : IntInf.int * IntPoly.t =
              let
                val k = Nf.init {poly = p, prec = 64, partialMaxOrder = true}
                val discK = IntInf.abs (Nf.fieldDisc k)
                val n = Nf.degree k
                val t2 = Nf.t2Matrix k
                val scale = Real.fromInt 1048576
                val gram = IntMat.tabulate (n, n, fn (i, j) =>
                  let val r = RealBall.toReal (BallLinAlg.realSub (t2, i, j))
                  in IntInf.fromInt (Real.round (r * scale)) end)
                val u = Lattice.lllGram {delta = Rational.make (IntInf.fromInt 3, fourI)} gram
                val basis = Vector.tabulate (n, fn c =>
                  Nf.fromCoords (Vector.tabulate (n, fn r => if r = c then Rational.one else Rational.zero)))
                fun minPolyOf alpha =
                  let
                    val cols = Vector.tabulate (n, fn c => Nf.toCoords (Nf.eltMul (k, alpha, Vector.sub (basis, c))))
                    val m = RatMat.fromRows (Vector.tabulate (n, fn r =>
                      Vector.tabulate (n, fn c => Vector.sub (Vector.sub (cols, c), r))))
                  in
                    RatPoly.clearDenom (RatMat.minPoly m)
                  end
                fun normInf q =
                  let fun go (i, mx) = if i < 0 then mx else go (i - 1, IntInf.max (mx, IntInf.abs (IntPoly.coeff (q, i))))
                  in go (IntPoly.degree q, zeroI) end
                fun tryCol (j, best) =
                  if j >= n then best
                  else
                    let
                      val alpha = Nf.fromCoords (Vector.tabulate (n, fn i => Rational.fromIntInf (IntMat.sub (u, i, j))))
                      val (mp, den) = minPolyOf alpha
                    in
                      if IntPoly.degree mp = n andalso den = oneI then
                        let
                          val q = if IntPoly.lead mp = IntInf.fromInt ~1 then IntPoly.neg mp else mp
                          val best' = if IntInf.< (normInf q, normInf best) then q else best
                        in
                          tryCol (j + 1, best')
                        end
                      else tryCol (j + 1, best)
                    end
              in
                (discK, tryCol (0, p))
              end
            fun toIntDatum (MathData.DInt k) = k
              | toIntDatum (MathData.DNeg d) = IntInf.~ (toIntDatum d)
              | toIntDatum _ = zeroI
            fun evalVecAtT (d : MathData.datum, tVal : IntInf.int) : IntPoly.t option =
              case d of
                MathData.DVec v =>
                  if Vector.length v = deg + 1 then
                    let
                      fun evalCoeff (MathData.DVec csV) =
                            let
                              val nC = Vector.length csV
                              fun go (j, acc) =
                                if j < 0 then acc
                                else go (j - 1, IntInf.+ (IntInf.* (acc, tVal), toIntDatum (Vector.sub (csV, j))))
                            in
                              go (nC - 1, zeroI)
                            end
                        | evalCoeff other = toIntDatum other
                      val cs = Vector.tabulate (deg + 1, fn i => evalCoeff (Vector.sub (v, i)))
                      val pol = IntPoly.fromCoeffs cs
                    in
                      if IntPoly.degree pol = deg andalso IntPoly.lead pol = oneI andalso
                         PolyFactor.isIrreducibleInt pol
                      then SOME pol
                      else NONE
                    end
                  else NONE
              | _ => NONE
            fun evalExprAtT (d : MathData.datum, tVal : IntInf.int) : IntPoly.t option =
              let
                fun eval (MathData.DInt k) = IntPoly.const k
                  | eval (MathData.DRat q) =
                      if Rational.den q = oneI then IntPoly.const (Rational.num q) else IntPoly.zero
                  | eval (MathData.DVar "x") = IntPoly.x
                  | eval (MathData.DVar "t") = IntPoly.const tVal
                  | eval (MathData.DVar "a") = IntPoly.const tVal
                  | eval (MathData.DVar _) = IntPoly.x
                  | eval (MathData.DNeg a) = IntPoly.neg (eval a)
                  | eval (MathData.DAdd (a, b)) = IntPoly.add (eval a, eval b)
                  | eval (MathData.DSub (a, b)) = IntPoly.sub (eval a, eval b)
                  | eval (MathData.DMul (a, b)) = IntPoly.mul (eval a, eval b)
                  | eval (MathData.DPow (a, e)) = if e >= 0 then IntPoly.pow (eval a, e) else IntPoly.zero
                  | eval _ = IntPoly.zero
                val pol = eval d
              in
                if IntPoly.degree pol = deg andalso IntPoly.lead pol = oneI andalso
                   PolyFactor.isIrreducibleInt pol
                then SOME pol
                else NONE
              end
              handle _ => NONE
            fun tryLine line =
              let
                val datum = MathData.parseDatum (#budget cfg, line)
                fun scanTs ([], acc) = acc
                  | scanTs (tInt :: ts, acc) =
                      let
                        val tVal = IntInf.fromInt tInt
                        val polOpt =
                          case evalVecAtT (datum, tVal) of
                            SOME p => SOME p
                          | NONE => evalExprAtT (datum, tVal)
                      in
                        case polOpt of
                          NONE => scanTs (ts, acc)
                        | SOME p =>
                            if not (matchesOnlyReal (onlyReal, p)) then scanTs (ts, acc)
                            else if deg <= 7 then
                              let
                                val pRed = #1 (Nf.polRedAbs p)
                                val discK = IntInf.abs (Nf.disc {poly = pRed, maxPrimeOpt = NONE})
                              in
                                if IntInf.>= (discK, dMin) andalso IntInf.<= (discK, dMax) then
                                  scanTs (ts, (discK, pRed) :: acc)
                                else scanTs (ts, acc)
                              end
                              handle _ => scanTs (ts, acc)
                            else
                              let
                                val (discK, pRed) = partialPolRed p
                              in
                                if IntInf.>= (discK, dMin) andalso IntInf.<= (discK, dMax) then
                                  scanTs (ts, (discK, pRed) :: acc)
                                else scanTs (ts, acc)
                              end
                              handle _ => scanTs (ts, acc)
                      end
              in
                scanTs (tValues, [])
              end
              handle _ => []
          in
            dedupReducedPolys (List.concat (List.map tryLine lines))
          end
    end

  fun checkNfTables (cfg : MathData.config, gName : string,
                     dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list option =
    case resolvePackageDir (cfg, "nftables") of
      NONE => NONE
    | SOME dir =>
        let
          val path = OS.Path.concat (dir, gName)
        in
          if not (OS.FileSys.access (path, [OS.FileSys.A_READ])) then NONE
          else
            let
              val txt = readBoundedText (#budget cfg, "NfTables.nfList", path)
              val lines = List.filter (fn l => String.size l > 0) (String.fields (fn c => c = #"\n") txt)
              fun parseLine ln =
                case MathData.parseDatum (#budget cfg, ln) of
                  MathData.DVec v =>
                    if Vector.length v >= 2 then
                      (case (Vector.sub (v, 0), Vector.sub (v, 1)) of
                         (MathData.DVec csV, MathData.DInt disc) =>
                           let
                             fun toI (MathData.DInt k) = k
                               | toI (MathData.DNeg d) = IntInf.~ (toI d)
                               | toI _ = zeroI
                             val p = IntPoly.fromCoeffs (Vector.map toI csV)
                             val absD = IntInf.abs disc
                           in
                             if IntInf.>= (absD, dMin) andalso IntInf.<= (absD, dMax)
                                andalso matchesOnlyReal (onlyReal, p)
                             then SOME (absD, p)
                             else NONE
                           end
                       | _ => NONE)
                    else NONE
                | _ => NONE
            in
              SOME (dedupReducedPolys (List.mapPartial (fn ln => parseLine ln handle _ => NONE) lines))
            end
        end

  fun listS4Hunter (dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option) : IntPoly.t list =
    let
      val halfD = IntInf.quot (IntInf.+ (dMax, oneI), twoI)
      fun icbrtFloor n =
        if IntInf.<= (n, zeroI) then zeroI
        else
          let
            fun hi x = if IntInf.> (IntInf.* (x, IntInf.* (x, x)), n) then x else hi (IntInf.* (twoI, x))
            fun bs (lo, h) =
              if IntInf.>= (lo, h) then lo
              else
                let val m = IntInf.quot (IntInf.+ (IntInf.+ (lo, h), oneI), twoI) in
                  if IntInf.<= (IntInf.* (m, IntInf.* (m, m)), n) then bs (m, h)
                  else bs (lo, IntInf.- (m, oneI))
                end
          in
            bs (oneI, hi oneI)
          end
      val t2Base = IntInf.toInt (icbrtFloor halfD) + 1
      fun hasIntRootCubic (a2 : int, b1 : int, b0 : int) : bool =
        if b0 = 0 then true
        else
          let
            val absB0 = Int.abs b0
            fun evalAt r =
              let
                val rI = IntInf.fromInt r
                val v = IntInf.+ (IntInf.* (rI, IntInf.+ (IntInf.* (rI, IntInf.- (rI, IntInf.fromInt a2)),
                                                          IntInf.fromInt b1)),
                                  IntInf.fromInt b0)
              in
                v = zeroI
              end
            fun lp d =
              if d * d > absB0 then false
              else if absB0 mod d = 0 then
                let val q = absB0 div d in
                  evalAt d orelse evalAt (~d) orelse evalAt q orelse evalAt (~q) orelse lp (d + 1)
                end
              else lp (d + 1)
          in
            lp 1
          end
      fun hasIntRootQuartic (a3 : IntInf.int, a2 : IntInf.int, a1 : IntInf.int, a0 : IntInf.int) : bool =
        if a0 = zeroI then true
        else
          let
            val absA0 = IntInf.abs a0
            fun evalAt r =
              let
                val v = IntInf.+ (a0, IntInf.* (r, IntInf.+ (a1, IntInf.* (r, IntInf.+ (a2, IntInf.* (r, IntInf.+ (r, a3)))))))
              in v = zeroI end
            fun lp d =
              if IntInf.> (IntInf.* (d, d), absA0) then false
              else if IntInf.rem (absA0, d) = zeroI then
                let val q = IntInf.quot (absA0, d) in
                  evalAt d orelse evalAt (IntInf.~ d) orelse evalAt q orelse evalAt (IntInf.~ q)
                  orelse lp (IntInf.+ (d, oneI))
                end
              else lp (IntInf.+ (d, oneI))
          in
            lp oneI
          end
      (* Exact discriminant of monic x^4 + a3 x^3 + a2 x^2 + a1 x + a0 *)
      fun discQuartic (b : IntInf.int, c : IntInf.int, d : IntInf.int, e : IntInf.int) : IntInf.int =
        let
          val b2 = IntInf.* (b, b)
          val c2 = IntInf.* (c, c)
          val d2 = IntInf.* (d, d)
          val e2 = IntInf.* (e, e)
          val t1 = IntInf.* (IntInf.fromInt 256, IntInf.* (e2, e))
          val t2 = IntInf.* (IntInf.fromInt ~192, IntInf.* (b, IntInf.* (d, e2)))
          val t3 = IntInf.* (IntInf.fromInt ~128, IntInf.* (c2, e2))
          val t4 = IntInf.* (IntInf.fromInt 144, IntInf.* (c, IntInf.* (d2, e)))
          val t5 = IntInf.* (IntInf.fromInt ~27, IntInf.* (d2, d2))
          val t6 = IntInf.* (IntInf.fromInt 144, IntInf.* (b2, IntInf.* (c, e2)))
          val t7 = IntInf.* (IntInf.fromInt ~6, IntInf.* (b2, IntInf.* (d2, e)))
          val t8 = IntInf.* (IntInf.fromInt ~80, IntInf.* (b, IntInf.* (c2, IntInf.* (d, e))))
          val t9 = IntInf.* (IntInf.fromInt 18, IntInf.* (b, IntInf.* (c, IntInf.* (d2, d))))
          val t10 = IntInf.* (IntInf.fromInt 16, IntInf.* (c2, IntInf.* (c2, e)))
          val t11 = IntInf.* (IntInf.fromInt ~4, IntInf.* (c2, IntInf.* (c, d2)))
          val t12 = IntInf.* (IntInf.fromInt ~27, IntInf.* (b2, IntInf.* (b2, e2)))
          val t13 = IntInf.* (IntInf.fromInt 18, IntInf.* (b2, IntInf.* (b, IntInf.* (c, IntInf.* (d, e)))))
          val t14 = IntInf.* (IntInf.fromInt ~4, IntInf.* (b2, IntInf.* (b, IntInf.* (d2, d))))
          val t15 = IntInf.* (IntInf.fromInt ~4, IntInf.* (b2, IntInf.* (c2, IntInf.* (c, e))))
          val t16 = IntInf.* (b2, IntInf.* (c2, d2))
        in
          t1 + t2 + t3 + t4 + t5 + t6 + t7 + t8 + t9 + t10 + t11 + t12 + t13 + t14 + t15 + t16
        end
      fun normModP (p : IntInf.int, xs : IntInf.int list) : IntInf.int list =
        case List.rev xs of
          [] => []
        | revXs =>
            let
              fun dz [] = []
                | dz (y :: ys) = if IntInf.mod (y, p) = zeroI then dz ys else List.rev (y :: ys)
            in dz (List.map (fn y => IntInf.mod (y, p)) revXs) end
      fun toListModP (p : IntInf.int, q : IntPoly.t) : IntInf.int list =
        let val d = IntPoly.degree q in
          if d < 0 then [] else normModP (p, List.tabulate (d + 1, fn i => IntPoly.coeff (q, i)))
        end
      fun gcdModP (p : IntInf.int, aIn : IntInf.int list, bIn : IntInf.int list) : IntInf.int list =
        let
          fun invM a =
            let
              fun eg (x, y) = if y = zeroI then (x, oneI, zeroI) else
                let val (gg, s, t) = eg (y, IntInf.rem (x, y))
                in (gg, t, IntInf.- (s, IntInf.* (IntInf.quot (x, y), t))) end
              val (_, s, _) = eg (IntInf.mod (a, p), p)
            in IntInf.mod (s, p) end
          fun remP (a, b) =
            let
              val db = List.length b - 1
              val lcInv = invM (List.nth (b, db))
              fun lp cur =
                let val dc = List.length cur - 1 in
                  if dc < db then cur
                  else
                    let
                      val fac = IntInf.mod (IntInf.* (List.nth (cur, dc), lcInv), p)
                      val sh = dc - db
                      val sub = List.tabulate (dc + 1, fn i =>
                        let
                          val ci = List.nth (cur, i)
                          val bi = if i >= sh andalso i - sh <= db then IntInf.* (fac, List.nth (b, i - sh)) else zeroI
                        in IntInf.mod (IntInf.- (ci, bi), p) end)
                    in lp (normModP (p, sub)) end
                end
            in lp (normModP (p, a)) end
          fun go (a, b) = if List.null b then a else go (b, remP (a, b))
        in go (aIn, bIn) end
      fun isSqFreeModP (p : IntInf.int, f : IntPoly.t) : bool =
        List.length (gcdModP (p, toListModP (p, f), toListModP (p, IntPoly.deriv f))) <= 1
      (* Dedekind index criterion: true iff p does NOT divide [O_K : Z[x]/(f)] *)
      fun dedekindMaximalAtP (p : IntInf.int, f : IntPoly.t) : bool =
        if isSqFreeModP (p, f) then true
        else
          let
            val (_, facs) = PolyCtx.factorModPrime (p, f)
            val hasMult = List.exists (fn (_, e) => e >= 2) facs
          in
            if not hasMult then true
            else
              let
                val gProd = List.foldl (fn ((g, _), acc) => IntPoly.mul (acc, g)) IntPoly.one facs
                val hProd = List.foldl (fn ((g, e), acc) =>
                  if e <= 1 then acc else IntPoly.mul (acc, IntPoly.pow (g, e - 1))) IntPoly.one facs
                val diff = IntPoly.sub (f, IntPoly.mul (gProd, hProd))
                val r = IntPoly.fromCoeffs (Vector.tabulate (IntPoly.degree diff + 1, fn i =>
                  IntInf.mod (IntInf.quot (IntPoly.coeff (diff, i), p), p)))
                val gRep = List.foldl (fn ((g, e), acc) =>
                  if e >= 2 then IntPoly.mul (acc, g) else acc) IntPoly.one facs
                val gCommon = gcdModP (p, toListModP (p, gRep), toListModP (p, r))
              in
                List.length gCommon <= 1
              end
          end
      fun minDiscBoundHunter (absDP : IntInf.int, qPol : IntPoly.t, useDedekind : bool) : IntInf.int =
        let
          fun lp (m, p, acc) =
            if IntInf.> (acc, dMax) then acc
            else if m = oneI then acc
            else if IntInf.> (IntInf.* (p, p), m) then IntInf.* (acc, m)
            else if IntInf.rem (m, p) = zeroI then
              let
                fun strip (x, e, pe) =
                  if IntInf.rem (x, p) = zeroI then strip (IntInf.quot (x, p), e + 1, IntInf.* (pe, p))
                  else (x, e, pe)
                val (m', e, pe) = strip (m, 0, oneI)
                val maximal = if useDedekind then dedekindMaximalAtP (p, qPol) else isSqFreeModP (p, qPol)
                val contrib =
                  if e = 1 then p
                  else if maximal then pe
                  else if e mod 2 = 1 then p
                  else oneI
              in
                lp (m', if p = twoI then threeI else IntInf.+ (p, twoI), IntInf.* (acc, contrib))
              end
            else lp (m, if p = twoI then threeI else IntInf.+ (p, twoI), acc)
        in
          lp (absDP, twoI, oneI)
        end
      fun passesT2Hunter (a3 : int, a2 : int, a1 : int, a0 : int, t2Limit : real) : bool =
        let
          val c3 = Real.fromInt a3
          val c2 = Real.fromInt a2
          val c1 = Real.fromInt a1
          val c0 = Real.fromInt a0
          fun evalP (xr, xi) =
            let
              val r1 = xr + c3
              val t1r = xr * r1 - xi * xi + c2
              val t1i = xr * xi + xi * r1
              val t2r = xr * t1r - xi * t1i + c1
              val t2i = xr * t1i + xi * t1r
            in
              (xr * t2r - xi * t2i + c0, xr * t2i + xi * t2r)
            end
          fun cDiv ((ar, ai), (br, bi)) =
            let val d = br * br + bi * bi in
              if d < 1.0e~30 then (ar * 1.0e15, ai * 1.0e15)
              else ((ar * br + ai * bi) / d, (ai * br - ar * bi) / d)
            end
          val z0 = Array.fromList [(0.4, 0.9), (~0.7, 0.6), (~0.3, ~0.8), (0.8, ~0.5)]
          fun iter 0 = ()
            | iter k =
                let
                  fun upd i =
                    if i >= 4 then ()
                    else
                      let
                        val zi as (zr, ziI) = Array.sub (z0, i)
                        val pz = evalP zi
                        fun prodJ (j, dr, di) =
                          if j >= 4 then (dr, di)
                          else if j = i then prodJ (j + 1, dr, di)
                          else
                            let
                              val (wr, wi) = Array.sub (z0, j)
                              val xr = zr - wr
                              val xi = ziI - wi
                            in
                              prodJ (j + 1, dr * xr - di * xi, dr * xi + di * xr)
                            end
                        val (qr, qi) = cDiv (pz, prodJ (0, 1.0, 0.0))
                      in
                        Array.update (z0, i, (zr - qr, ziI - qi));
                        upd (i + 1)
                      end
                in
                  upd 0; iter (k - 1)
                end
          val () = iter 24
          fun verifyAndSum (i, maxRes, minSepSq, t2Acc) =
            if i >= 4 then (maxRes, minSepSq, t2Acc)
            else
              let
                val zi as (zr, ziI) = Array.sub (z0, i)
                val (pr, pi) = evalP zi
                val res = Real.abs pr + Real.abs pi
                fun minSep (j, ms) =
                  if j >= 4 then ms
                  else
                    let
                      val (wr, wi) = Array.sub (z0, j)
                      val d2 = (zr - wr) * (zr - wr) + (ziI - wi) * (ziI - wi)
                    in
                      minSep (j + 1, if d2 < ms then d2 else ms)
                    end
                val ms' = minSep (i + 1, minSepSq)
              in
                verifyAndSum (i + 1, if res > maxRes then res else maxRes, ms', t2Acc + zr * zr + ziI * ziI)
              end
          val (maxRes, minSepSq, t2Val) = verifyAndSum (0, 0.0, 1.0e9, 0.0)
        in
          if maxRes < 1.0e~4 andalso minSepSq > 1.0e~6 then
            t2Val <= t2Limit
          else true
        end
      val halfDReal = Real.fromLargeInt (IntInf.toLarge dMax) / 2.0
      val hunterCubeReal = Math.exp (Math.ln (Real.max (1.0, halfDReal)) / 3.0)
      fun dedupIsomQuartics (entries : (IntInf.int * real * IntPoly.t) list) : IntPoly.t list =
        let
          fun cmpEntry ((d1, t1, _), (d2, t2, _)) =
            case IntInf.compare (d1, d2) of
              EQUAL => Real.compare (t1, t2)
            | ord => ord
          fun sort [] = []
            | sort [x] = [x]
            | sort xs =
                let
                  fun sp [] = ([], [])
                    | sp [a] = ([a], [])
                    | sp (a :: b :: r) = let val (l, rt) = sp r in (a :: l, b :: rt) end
                  fun mg ([], ys) = ys
                    | mg (xs0, []) = xs0
                    | mg (a :: as0, b :: bs0) =
                        if cmpEntry (a, b) = GREATER then b :: mg (a :: as0, bs0)
                        else a :: mg (as0, b :: bs0)
                  val (l, rt) = sp xs
                in mg (sort l, sort rt) end
          val sorted = sort entries
          fun isSameField (p1, p2) =
            p1 = p2 orelse
            let
              val k1 = Nf.init {poly = p1, prec = 64, partialMaxOrder = true}
              val k2 = Nf.init {poly = p2, prec = 64, partialMaxOrder = true}
            in
              not (List.null (Nf.isIsom (k1, k2)))
            end
          fun uniq ([], _, acc) = List.rev acc
            | uniq ((d, _, p) :: rest, groupSameD, acc) =
                (case groupSameD of
                   (dPrev, _) :: _ =>
                     if d = dPrev then
                       if List.exists (fn (_, pPrev) => isSameField (p, pPrev)) groupSameD then
                         uniq (rest, groupSameD, acc)
                       else uniq (rest, (d, p) :: groupSameD, p :: acc)
                     else uniq (rest, [(d, p)], p :: acc)
                 | [] => uniq (rest, [(d, p)], p :: acc))
        in
          uniq (sorted, [], [])
        end
      fun isSquareInf n =
        IntInf.> (n, zeroI) andalso #2 (MathBits.sqrtInt n) = zeroI
      fun tryA3 ([], acc) = acc
        | tryA3 (a3 :: restA3, acc) =
            let
              val t2Ceil = t2Base + 1
              val t2ExactLimit = Real.fromInt (a3 * a3) / 4.0 + hunterCubeReal + 0.5
              val a3I = IntInf.fromInt a3
              val a2Min = ((a3 * a3) - t2Ceil) div 2 - 1
              val a2Max = ((a3 * a3) + t2Ceil) div 2 + 1
              val t2Cube = IntInf.fromInt (t2Ceil * t2Ceil * t2Ceil)
              val a1Max = IntInf.toInt (#1 (MathBits.sqrtInt t2Cube)) div 2 + 1
              val a0Max = (t2Ceil * t2Ceil) div 16 + 1
              val a1Min = if a3 = 0 then 0 else ~a1Max
              val hBase = IntInf.quot (IntInf.fromInt (4 * t2Ceil + 5), IntInf.fromInt 6)
              val maxPolyDisc =
                let val h2 = IntInf.* (hBase, hBase) val h3 = IntInf.* (h2, hBase)
                in IntInf.* (h3, h3) end
              fun loopA2 (a2, acc2) =
                if a2 > a2Max then acc2
                else
                  let
                    val a2I = IntInf.fromInt a2
                    fun loopA1 (a1, acc1) =
                      if a1 > a1Max then acc1
                      else
                        let
                          val a1I = IntInf.fromInt a1
                          fun loopA0 (a0, acc0) =
                            if a0 > a0Max then acc0
                            else if a0 = 0 then loopA0 (a0 + 1, acc0)
                            else
                              let
                                val a0I = IntInf.fromInt a0
                                val b1 = a3 * a1 - 4 * a0
                                val b0 = a0 * (4 * a2 - a3 * a3) - a1 * a1
                              in
                                if hasIntRootCubic (a2, b1, b0) then loopA0 (a0 + 1, acc0)
                                else if hasIntRootQuartic (a3I, a2I, a1I, a0I) then loopA0 (a0 + 1, acc0)
                                else
                                  let
                                    val dPoly = discQuartic (a3I, a2I, a1I, a0I)
                                    val absDP = IntInf.abs dPoly
                                  in
                                    if dPoly = zeroI orelse isSquareInf dPoly
                                       orelse IntInf.< (absDP, dMin) orelse IntInf.> (absDP, maxPolyDisc) then
                                      loopA0 (a0 + 1, acc0)
                                    else
                                      let val qPol = IntPoly.fromDescCoeffs [oneI, a3I, a2I, a1I, a0I] in
                                        if IntInf.> (minDiscBoundHunter (absDP, qPol, false), dMax) then
                                          loopA0 (a0 + 1, acc0)
                                        else if not (PolyFactor.isIrreducibleInt qPol) then
                                          loopA0 (a0 + 1, acc0)
                                        else if not (matchesOnlyReal (onlyReal, qPol)) then
                                          loopA0 (a0 + 1, acc0)
                                        else if not (passesT2Hunter (a3, a2, a1, a0, t2ExactLimit)) then
                                          loopA0 (a0 + 1, acc0)
                                        else if IntInf.> (minDiscBoundHunter (absDP, qPol, true), dMax) then
                                          loopA0 (a0 + 1, acc0)
                                        else
                                          let
                                            val absD = IntInf.abs (Nf.disc {poly = qPol, maxPrimeOpt = NONE})
                                          in
                                            if IntInf.< (absD, dMin) orelse IntInf.> (absD, dMax) then
                                              loopA0 (a0 + 1, acc0)
                                            else
                                              loopA0 (a0 + 1, (absD, 0.0, qPol) :: acc0)
                                          end
                                      end
                                  end
                              end
                        in
                          loopA1 (a1 + 1, loopA0 (~a0Max, acc1))
                        end
                  in
                    loopA2 (a2 + 1, loopA1 (a1Min, acc2))
                  end
            in
              tryA3 (restA3, loopA2 (a2Min, acc))
            end
    in
      dedupIsomQuartics (tryA3 ([0, ~1, ~2], []))
    end

  fun listA4S4Fields (isS4 : bool, dMin : IntInf.int, dMax : IntInf.int, onlyReal : bool option)
      : IntPoly.t list =
    if isS4 andalso IntInf.<= (dMax, IntInf.fromInt 4000) then
      listS4Hunter (dMin, dMax, onlyReal)
    else
    let
      val resPols =
        if isS4 then
          listS3Fields (IntInf.fromInt 23, dMax, if onlyReal = SOME true then SOME true else NONE)
        else
          primeCyclicFields (3, IntInf.fromInt 49, dMax, SOME true)
      val targetIdx = if isS4 then 5 else 4
      val fourI = IntInf.fromInt 4

      val shrinkLim = IntInf.fromInt 100000000
      fun needsShrink (x : Nf.elt) : bool =
        let val cs = Nf.toCoords x in
          Vector.exists (fn r =>
            IntInf.> (IntInf.abs (Rational.num r), shrinkLim) orelse
            IntInf.> (Rational.den r, shrinkLim)) cs
        end
      fun shrinkEltModSquares (nf3 : Nf.t, x : Nf.elt) : Nf.elt =
        if not (needsShrink x) then x
        else
        let
          val embs = Nf.eltEmbed 64 (nf3, x)
          val nEmb = Vector.length embs
          val w = Vector.tabulate (nEmb, fn i =>
            let
              val r = RealBall.toReal (ComplexBall.abs 64 (Vector.sub (embs, i)))
              val rPos = if r < 1.0e~20 then 1.0e~20 else r
            in
              RealBall.fromRealExact (0.5 * Math.ln rPos)
            end)
          val v = Ideal.min (nf3, Ideal.fromInt (nf3, oneI), SOME w)
        in
          Nf.eltMul (nf3, x, Nf.eltMul (nf3, v, v))
        end
        handle _ => x

      fun normP2Ideals (nf3 : Nf.t, p : IntInf.int, singleOrbit : bool) : Ideal.t list =
        let
          val prs = Ideal.primeDec (nf3, p, NONE)
          val f2s = List.mapPartial (fn pr => if #f pr = 2 then SOME (Ideal.fromPrime (nf3, pr)) else NONE) prs
          val f1s = List.filter (fn pr => #f pr = 1) prs
          fun mkPairs ([], acc) = List.rev acc
            | mkPairs (a :: rest, acc) =
                let
                  val ia = Ideal.fromPrime (nf3, a)
                  val pairsA = List.map (fn b => Ideal.mul (nf3, ia, Ideal.fromPrime (nf3, b))) rest
                in
                  mkPairs (rest, List.revAppend (pairsA, acc))
                end
          val pairs = mkPairs (f1s, [])
          val all = f2s @ pairs
        in
          if singleOrbit andalso List.length pairs = 3 then
            f2s @ [List.hd pairs]
          else all
        end

      fun oddPrimeFactorsSqFree (n : int) : IntInf.int list option =
        let
          fun lp (m, p, acc) =
            if m = 1 then SOME (List.rev acc)
            else if p * p > m then SOME (List.rev (IntInf.fromInt m :: acc))
            else if m mod p = 0 then
              let val m' = m div p in
                if m' mod p = 0 then NONE
                else lp (m', p + 2, IntInf.fromInt p :: acc)
              end
            else lp (m, p + 2, acc)
        in
          lp (n, 3, [])
        end

      fun oddIdealsForF (nf3 : Nf.t, fOdd : int) : Ideal.t list =
        case oddPrimeFactorsSqFree fOdd of
          NONE => []
        | SOME ps =>
            let
              fun foldP ([], acc) = acc
                | foldP (p :: rest, acc) =
                    let val choices = normP2Ideals (nf3, p, not isS4) in
                      if List.null choices then []
                      else
                        let
                          val nextAcc = List.concat (List.map (fn idl =>
                            List.map (fn c => Ideal.mul (nf3, idl, c)) choices) acc)
                        in
                          foldP (rest, nextAcc)
                        end
                    end
            in
              foldP (ps, [Ideal.fromInt (nf3, oneI)])
            end

      fun findTruePosUnits (nf3 : Nf.t, bnfOpt : Bnf.t option, r1_3 : int, r2_3 : int) : Nf.elt list =
        let
          val rank = r1_3 + r2_3 - 1
          fun normalizePos u =
            let val nrm = Nf.eltNorm (nf3, u) in
              if Rational.< (nrm, Rational.zero) then Nf.eltSub (nf3, Nf.zero nf3, u) else u
            end
          fun isUnitElt u =
            let val nrm = Nf.eltNorm (nf3, u) in
              Rational.den nrm = oneI andalso IntInf.abs (Rational.num nrm) = oneI
            end
          val fu = case bnfOpt of SOME bnf3 => Bnf.fundUnits bnf3 | NONE => []
          val fuAllUnits = List.length fu >= rank andalso List.all isUnitElt fu
          val finalBasis =
            if fuAllUnits then
              List.map (fn u => ([], normalizePos u)) fu
            else
              let
                val splitPrs =
                  let
                    val p3 = Nf.pol nf3
                    val dP3 = IntPoly.disc p3
                    fun hasRootModP (pInt : int, pInf : IntInf.int) : bool =
                      IntInf.rem (dP3, pInf) = zeroI orelse
                      let
                        val d = IntPoly.degree p3
                        fun evalAt x =
                          let
                            fun lp (i, acc) =
                              if i < 0 then acc = zeroI
                              else lp (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, x), IntPoly.coeff (p3, i)), pInf))
                          in lp (d, zeroI) end
                        fun tryX x =
                          if x >= pInt then false
                          else if evalAt (IntInf.fromInt x) then true
                          else tryX (x + 1)
                      in tryX 0 end
                    fun gatherPrs (pInt, acc) =
                      if List.length acc >= 2 orelse pInt > 200 then List.rev acc
                      else
                        let val p = IntInf.fromInt pInt in
                          if not (Prime.isPrime p) orelse not (hasRootModP (pInt, p)) then
                            gatherPrs (pInt + 1, acc)
                          else
                            let val prs = Ideal.primeDec (nf3, p, NONE) in
                              if List.all (fn pr => #e pr = 1 andalso #f pr = 1) prs then
                                gatherPrs (pInt + 1, List.map (fn pr => (p, Nf.modPrInit (nf3, pr))) prs @ acc)
                              else gatherPrs (pInt + 1, acc)
                            end
                        end
                  in
                    gatherPrs (3, [])
                  end
                fun sig2 (u : Nf.elt) : bool list =
                  let
                    val rSigns = Vector.foldr (fn (s, acc) => (s < 0) :: acc) [] (Nf.eltSign (nf3, u))
                    val pBits = List.map (fn (p, mp) =>
                      let
                        val leg = Nf.eltPowModPr (nf3, u, IntInf.quot (IntInf.- (p, oneI), twoI), mp)
                        val diff = Nf.eltSub (nf3, leg, Nf.one nf3)
                      in
                        not (FiniteField.isZero (Nf.modPr (nf3, diff, mp)))
                      end) splitPrs
                  in
                    rSigns @ pBits
                  end
                fun xorVec (a : bool list, b : bool list) : bool list =
                  ListPair.map (fn (x, y) => x <> y) (a, b)
                fun addBasis (u : Nf.elt, basis : (bool list * Nf.elt) list) : (bool list * Nf.elt) list =
                  if not (isUnitElt u) then basis
                  else
                    let
                      val uPos = normalizePos u
                      val v0 = sig2 uPos
                      fun reduce ([], v) = v
                        | reduce ((bi, _) :: bs, v) =
                            let
                              fun firstTrue ([], []) = false
                                | firstTrue (x :: xs, y :: ys) = if x then y else firstTrue (xs, ys)
                                | firstTrue _ = false
                            in
                              if firstTrue (bi, v) then reduce (bs, xorVec (v, bi))
                              else reduce (bs, v)
                            end
                      val rem = reduce (basis, v0)
                    in
                      if List.exists (fn b => b) rem then (rem, uPos) :: basis
                      else basis
                    end
                val b0 = List.foldl addBasis [] fu
                val oK = Ideal.fromInt (nf3, oneI)
                val wDirs =
                  if r1_3 = 3 then
                    let
                      val ts = [3.0, 6.0, 10.0, 1.5, 16.0]
                      fun dirs t =
                        [[2.0*t, ~t, ~t], [~t, 2.0*t, ~t], [~t, ~t, 2.0*t],
                         [t, 0.0, ~t], [0.0, t, ~t], [t, ~t, 0.0],
                         [t, 0.5*t, ~1.5*t], [~1.5*t, t, 0.5*t], [0.5*t, ~1.5*t, t]]
                    in
                      List.concat (List.map dirs ts)
                    end
                  else
                    [[2.0, ~1.0], [~2.0, 1.0], [5.0, ~2.5], [~5.0, 2.5], [9.0, ~4.5], [~9.0, 4.5]]
                fun searchDirs ([], bCur, _) = bCur
                  | searchDirs (ws :: restW, bCur, seenIdls) =
                      if List.length bCur >= rank then bCur
                      else
                        let
                          val w = Vector.fromList (List.map RealBall.fromRealExact ws)
                          val m = Ideal.min (nf3, oK, SOME w)
                        in
                          if isUnitElt m then
                            searchDirs (restW, addBasis (m, bCur), seenIdls)
                          else
                            let
                              val mIdl = Ideal.hnf (nf3, [m])
                              val foundMatch = List.find (fn (idl2, _) => idl2 = mIdl) seenIdls
                            in
                              case foundMatch of
                                SOME (_, m2) =>
                                  let val uQuot = Nf.eltDiv (nf3, m, m2) in
                                    searchDirs (restW, addBasis (uQuot, bCur), seenIdls)
                                  end
                              | NONE => searchDirs (restW, bCur, (mIdl, m) :: seenIdls)
                            end
                        end
              in
                searchDirs (wDirs, b0, [])
              end
        in
          List.map #2 finalBasis
        end

      fun loopRedGen (nf3 : Nf.t, jIdl : Ideal.t) : Nf.elt option =
        let
          fun lp (cur, prodBeta, steps) =
            if Ideal.norm (nf3, cur) = Rational.one then
              SOME (Nf.eltDiv (nf3, Nf.one nf3, prodBeta))
            else if steps <= 0 then NONE
            else
              let val (r, b) = Ideal.red (nf3, cur, NONE) in
                lp (r, Nf.eltMul (nf3, prodBeta, b), steps - 1)
              end
        in
          lp (jIdl, Nf.one nf3, 10)
        end

      fun tryMinWeights (nf3 : Nf.t, jIdl : Ideal.t) : Nf.elt option =
        let
          val (r1, r2) = Nf.sign nf3
          val wList =
            if r1 = 3 andalso r2 = 0 then
              [[2.0, 0.0, ~2.0], [0.0, 2.0, ~2.0], [~2.0, 2.0, 0.0],
               [4.0, ~2.0, ~2.0], [~2.0, 4.0, ~2.0], [~2.0, ~2.0, 4.0],
               [1.5, ~0.75, ~0.75], [~0.75, 1.5, ~0.75]]
            else if r1 = 1 andalso r2 = 1 then
              [[2.0, ~1.0], [~2.0, 1.0], [4.0, ~2.0], [~4.0, 2.0]]
            else []
          fun tryW [] = NONE
            | tryW (ws :: rest) =
                let
                  val w = Vector.fromList (List.map RealBall.fromRealExact ws)
                  val m = Ideal.min (nf3, jIdl, SOME w)
                in
                  if Ideal.hnf (nf3, [m]) = jIdl then SOME m
                  else tryW rest
                end
        in
          tryW wList
        end

      fun proveTrivialClC3 (nf3 : Nf.t, d3 : IntInf.int) : bool =
        let
          val f3 = #1 (MathBits.sqrtInt d3)
          val bMink = IntInf.toInt (IntInf.quot (IntInf.* (twoI, f3), IntInf.fromInt 9))
          val p3 = Nf.pol nf3
          val dP3 = IntPoly.disc p3
          fun hasRootModP (pInt : int, pInf : IntInf.int) : bool =
            IntInf.rem (dP3, pInf) = zeroI orelse
            let
              val d = IntPoly.degree p3
              fun evalAt x =
                let
                  fun lp (i, acc) =
                    if i < 0 then acc = zeroI
                    else lp (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, x), IntPoly.coeff (p3, i)), pInf))
                in lp (d, zeroI) end
              fun tryX x =
                if x >= pInt then false
                else if evalAt (IntInf.fromInt x) then true
                else tryX (x + 1)
            in tryX 0 end
          fun chk pInt =
            if pInt > bMink then true
            else
              let val p = IntInf.fromInt pInt in
                if not (Prime.isPrime p) orelse not (hasRootModP (pInt, p)) then chk (pInt + 1)
                else
                  let val prs = Ideal.primeDec (nf3, p, NONE) in
                    case List.find (fn pr => #f pr = 1) prs of
                      NONE => chk (pInt + 1)
                    | SOME pr0 =>
                        let
                          val prIdl = Ideal.fromPrime (nf3, pr0)
                          val m0 = Ideal.min (nf3, prIdl, NONE)
                        in
                          if Ideal.hnf (nf3, [m0]) = prIdl then chk (pInt + 1)
                          else
                            case loopRedGen (nf3, prIdl) of
                              SOME _ => chk (pInt + 1)
                            | NONE =>
                                (case tryMinWeights (nf3, prIdl) of
                                   SOME _ => chk (pInt + 1)
                                 | NONE => false)
                        end
                  end
              end
        in
          chk 2
        end

      fun exactPrincipalGen (bnfOpt : Bnf.t option, nf3 : Nf.t, jIdl : Ideal.t, fallbackOpt : Nf.elt option) : Nf.elt option =
        let
          val m = Ideal.min (nf3, jIdl, NONE)
        in
          if Ideal.hnf (nf3, [m]) = jIdl then SOME m
          else
            case loopRedGen (nf3, jIdl) of
              SOME g => SOME g
            | NONE =>
                (case tryMinWeights (nf3, jIdl) of
                   SOME g => SOME g
                 | NONE =>
                     let
                       val gOpt =
                         case fallbackOpt of
                           SOME g => SOME g
                         | NONE =>
                             (case bnfOpt of
                                SOME bnf3 => #generator (Bnf.isPrincipal (bnf3, jIdl))
                              | NONE => NONE)
                     in
                       case gOpt of
                         NONE => NONE
                       | SOME g =>
                           let val gIdl = Ideal.hnf (nf3, [g]) in
                             if gIdl = jIdl then SOME g
                             else
                               let val remIdl = Ideal.divI (nf3, gIdl, jIdl) in
                                 case loopRedGen (nf3, remIdl) of
                                   SOME rElt =>
                                     let val gFix = Nf.eltDiv (nf3, g, rElt) in
                                       if Ideal.hnf (nf3, [gFix]) = jIdl then SOME gFix else SOME g
                                     end
                                 | NONE => SOME g
                               end
                           end
                     end)
        end

      fun squareClassGens (bnfOpt : Bnf.t option, nf3 : Nf.t, cyc : IntInf.int list, gens : Ideal.t list, idl : Ideal.t)
          : Nf.elt list =
        if List.null cyc then
          (case exactPrincipalGen (bnfOpt, nf3, idl, NONE) of
             SOME g => [g]
           | NONE => [])
        else
        case bnfOpt of
          NONE => []
        | SOME bnf3 =>
        let
          val {classCoords, generator} = Bnf.isPrincipal (bnf3, idl)
          fun buildBs ([], [], [], bAccs) = SOME bAccs
            | buildBs (ci :: cs, ordI :: ords, gi :: gs, bAccs) =
                if IntInf.rem (ordI, twoI) = zeroI andalso IntInf.rem (ci, twoI) <> zeroI then
                  NONE
                else
                  let
                    val diff = IntInf.mod (IntInf.- (ordI, ci), ordI)
                    val ei =
                      if IntInf.rem (diff, twoI) = zeroI then IntInf.quot (diff, twoI)
                      else IntInf.quot (IntInf.+ (diff, ordI), twoI)
                    val eOpts =
                      if IntInf.rem (ordI, twoI) = zeroI then
                        [ei, IntInf.mod (IntInf.+ (ei, IntInf.quot (ordI, twoI)), ordI)]
                      else [ei]
                    val nextAccs = List.concat (List.map (fn e =>
                      if e = zeroI then bAccs
                      else
                        let val ge = Ideal.pow (nf3, gi, e) in
                          List.map (fn b => Ideal.mul (nf3, b, ge)) bAccs
                        end) eOpts)
                  in
                    buildBs (cs, ords, gs, nextAccs)
                  end
            | buildBs _ = NONE
        in
          case buildBs (classCoords, cyc, gens, [Ideal.fromInt (nf3, oneI)]) of
            NONE => []
          | SOME bIdls =>
              List.mapPartial (fn bIdl =>
                if bIdl = Ideal.fromInt (nf3, oneI) then
                  exactPrincipalGen (bnfOpt, nf3, idl, generator)
                else
                  let val prod = Ideal.mul (nf3, idl, Ideal.mul (nf3, bIdl, bIdl)) in
                    exactPrincipalGen (bnfOpt, nf3, prod, NONE)
                  end) bIdls
        end

      fun procRes (p3 : IntPoly.t, acc : (IntInf.int * IntPoly.t) list) =
        let
          val nf3 = Nf.init {poly = p3, prec = 64, partialMaxOrder = true}
          val d3 = IntInf.abs (Nf.fieldDisc nf3)
        in
          if IntInf.> (d3, dMax) then acc
          else
            let
              val (r1_3, _) = Nf.sign nf3
            in
              if onlyReal = SOME true andalso r1_3 <> 3 then acc
              else
                let
                  val (r1_3, r2_3) = Nf.sign nf3
                  val trivCl = not isS4 andalso proveTrivialClC3 (nf3, d3)
                  val (bnfOpt, clCyc, clGens) =
                    if trivCl then (NONE, [], [])
                    else
                      let
                        val bnf3 = Bnf.init {poly = p3, prec = 64, tech = NONE}
                        val {group = clGrp, gens = gList} = Bnf.classGroup bnf3
                      in
                        (SOME bnf3, AbelianGroup.cyc clGrp, gList)
                      end
                  val posUnits = List.map (fn u => shrinkEltModSquares (nf3, u))
                    (findTruePosUnits (nf3, bnfOpt, r1_3, r2_3))
                  val unitSqs =
                    let
                      fun addUnit (u, us) = us @ List.map (fn x => shrinkEltModSquares (nf3, Nf.eltMul (nf3, x, u))) us
                    in
                      List.foldl addUnit [Nf.one nf3] posUnits
                    end
                  val dP3 = IntPoly.disc p3
                  fun hasRootModP3 (pInt : int, pInf : IntInf.int) : bool =
                    IntInf.rem (dP3, pInf) = zeroI orelse
                    let
                      val d = IntPoly.degree p3
                      fun evalAt x =
                        let
                          fun lp (i, acc) =
                            if i < 0 then acc = zeroI
                            else lp (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, x), IntPoly.coeff (p3, i)), pInf))
                        in lp (d, zeroI) end
                      fun tryX x =
                        if x >= pInt then false
                        else if evalAt (IntInf.fromInt x) then true
                        else tryX (x + 1)
                    in tryX 0 end
                  val d2Ideals =
                    if IntInf.<= (IntInf.* (fourI, d3), dMax) andalso hasRootModP3 (2, twoI) then
                      normP2Ideals (nf3, twoI, not isS4)
                    else []
                  val fOddMax = IntInf.toInt (#1 (MathBits.sqrtInt (IntInf.quot (dMax, d3))))
                  val pIdealCache = Array.array (fOddMax + 1, NONE : Ideal.t list option)
                  fun cachedOddP2 (p : IntInf.int) : Ideal.t list =
                    let val pInt = IntInf.toInt p in
                      case Array.sub (pIdealCache, pInt) of
                        SOME xs => xs
                      | NONE =>
                          let
                            val xs =
                              if not (hasRootModP3 (pInt, p)) then []
                              else normP2Ideals (nf3, p, not isS4)
                          in
                            Array.update (pIdealCache, pInt, SOME xs);
                            xs
                          end
                    end
                  fun cachedOddIdealsForF (fOdd : int) : Ideal.t list =
                    case oddPrimeFactorsSqFree fOdd of
                      NONE => []
                    | SOME ps =>
                        let
                          fun foldP ([], acc) = acc
                            | foldP (p :: rest, acc) =
                                let val choices = cachedOddP2 p in
                                  if List.null choices then []
                                  else
                                    let
                                      val nextAcc = List.concat (List.map (fn idl =>
                                        List.map (fn c => Ideal.mul (nf3, idl, c)) choices) acc)
                                    in
                                      foldP (rest, nextAcc)
                                    end
                                end
                        in
                          foldP (ps, [Ideal.fromInt (nf3, oneI)])
                        end
                  fun loopFOdd (fOdd : int, a2 : (IntInf.int * IntPoly.t) list) =
                    if fOdd > fOddMax then a2
                    else
                      let
                        val oddList = cachedOddIdealsForF fOdd
                      in
                        if List.null oddList then loopFOdd (fOdd + 2, a2)
                        else
                          let
                            val fOddInf = IntInf.fromInt fOdd
                            val with2 =
                              if IntInf.<= (IntInf.* (fourI, IntInf.* (d3, IntInf.* (fOddInf, fOddInf))), dMax) then
                                List.concat (List.map (fn idl =>
                                  List.map (fn d2 => Ideal.mul (nf3, idl, d2)) d2Ideals) oddList)
                              else []
                            val cands = oddList @ with2
                            fun procIdl (idl, a3) =
                              let
                                val gens = squareClassGens (bnfOpt, nf3, clCyc, clGens, idl)
                                fun procOneGen (aRaw, accG) =
                                  let
                                    val aPos =
                                      if Rational.< (Nf.eltNorm (nf3, aRaw), Rational.zero) then
                                        Nf.eltSub (nf3, Nf.zero nf3, aRaw)
                                      else aRaw
                                    val a0 =
                                      if aPos = Nf.one nf3 then aPos
                                      else shrinkEltModSquares (nf3, aPos)
                                    fun procUnit (u, a4) =
                                      let
                                        val a = Nf.eltMul (nf3, a0, u)
                                        val t1R = Nf.eltTrace (nf3, a)
                                        val t2R = Nf.eltTrace (nf3, Nf.eltMul (nf3, a, a))
                                        val nrmR = Nf.eltNorm (nf3, a)
                                      in
                                        if Rational.den t1R <> oneI orelse Rational.den t2R <> oneI
                                           orelse Rational.den nrmR <> oneI then a4
                                        else
                                          let
                                            val t1 = Rational.num t1R
                                            val t2 = Rational.num t2R
                                            val nrm = Rational.num nrmR
                                          in
                                            if IntInf.<= (nrm, zeroI) then a4
                                            else
                                              let val (s, remS) = MathBits.sqrtInt nrm in
                                                if remS <> zeroI then a4
                                                else
                                                  let
                                                    val e1 = t1
                                                    val e2 = IntInf.quot (IntInf.- (IntInf.* (t1, t1), t2), twoI)
                                                    val c2 = IntInf.* (IntInf.fromInt ~2, e1)
                                                    val c1 = IntInf.* (IntInf.fromInt ~8, s)
                                                    val c0 = IntInf.- (IntInf.* (e1, e1), IntInf.* (fourI, e2))
                                                    val qPol = IntPoly.fromDescCoeffs [oneI, zeroI, c2, c1, c0]
                                                  in
                                                    if not isS4 andalso
                                                       let val dp = IntPoly.disc qPol
                                                       in not (IntInf.> (dp, zeroI) andalso #2 (MathBits.sqrtInt dp) = zeroI) end
                                                    then a4
                                                    else if not (PolyFactor.isIrreducibleInt qPol) then a4
                                                    else if not (matchesOnlyReal (onlyReal, qPol)) then a4
                                                    else
                                                      let
                                                        val absD = IntInf.abs (Nf.disc {poly = qPol, maxPrimeOpt = NONE})
                                                      in
                                                        if IntInf.< (absD, dMin) orelse IntInf.> (absD, dMax) then a4
                                                        else
                                                          let
                                                            val gid = Galois.polGalois (MathData.defaultConfig, qPol)
                                                          in
                                                            if #index gid <> targetIdx then a4
                                                            else (absD, qPol) :: a4
                                                          end
                                                      end
                                                  end
                                              end
                                          end
                                      end
                                  in
                                    List.foldl procUnit accG unitSqs
                                  end
                              in
                                List.foldl procOneGen a3 gens
                              end
                          in
                            loopFOdd (fOdd + 2, List.foldl procIdl a2 cands)
                          end
                      end
                in
                  loopFOdd (1, acc)
                end
            end
        end
      val rawList = List.foldl procRes [] resPols
      fun cmpD ((d1, _), (d2, _)) = IntInf.compare (d1, d2)
      fun sortD [] = []
        | sortD [x] = [x]
        | sortD xs =
            let
              fun sp [] = ([], []) | sp [a] = ([a], [])
                | sp (a :: b :: r) = let val (l, rt) = sp r in (a :: l, b :: rt) end
              fun mg ([], ys) = ys | mg (xs0, []) = xs0
                | mg (a :: as0, b :: bs0) = if cmpD (a, b) = GREATER then b :: mg (a :: as0, bs0) else a :: mg (as0, b :: bs0)
              val (l, rt) = sp xs
            in mg (sortD l, sortD rt) end
      fun uniqByIsom ([], _, acc) = List.rev acc
        | uniqByIsom ((d, p) :: rest, grp, acc) =
            (case grp of
               (dPrev, _) :: _ =>
                 if d = dPrev then
                   if List.exists (fn (_, pPrev) =>
                     p = pPrev orelse
                     not (List.null (Nf.isIsom (Nf.init {poly = p, prec = 64, partialMaxOrder = true},
                                                Nf.init {poly = pPrev, prec = 64, partialMaxOrder = true})))) grp then
                     uniqByIsom (rest, grp, acc)
                   else uniqByIsom (rest, (d, p) :: grp, p :: acc)
                 else uniqByIsom (rest, [(d, p)], p :: acc)
             | [] => uniqByIsom (rest, [(d, p)], p :: acc))
    in
      uniqByIsom (sortD rawList, [], [])
    end

  fun nfList (query : list_query) : IntPoly.t list =
    let
      val dMin = #discMin query
      val dMax = #discMax query
      val onlyReal = #onlyReal query
      val cfg = #dataCfg query
    in
      if IntInf.> (dMin, dMax) orelse IntInf.< (dMax, oneI) then []
      else
        let
          val (gNorm, deg, tIdx) = parseGroupName (#groupName query)
        in
          case checkNfTables (cfg, gNorm, dMin, dMax, onlyReal) of
            SOME ps => ps
          | NONE =>
              if gNorm = "C1" then
                if IntInf.<= (dMin, oneI) andalso IntInf.>= (dMax, oneI) andalso onlyReal <> SOME false then
                  [IntPoly.x]
                else []
              else if gNorm = "C2" then
                List.map QuadField.poly (fundamentalDiscsInRange (dMin, dMax, onlyReal))
              else if gNorm = "C3" then primeCyclicFields (3, dMin, dMax, onlyReal)
              else if gNorm = "S3" then listS3Fields (dMin, dMax, onlyReal)
              else if gNorm = "C4" then listC4Fields (dMin, dMax, onlyReal)
              else if gNorm = "V4" then listV4Fields (dMin, dMax, onlyReal)
              else if gNorm = "D4" then listD4Fields (dMin, dMax, onlyReal)
              else if gNorm = "A4" then listA4S4Fields (false, dMin, dMax, onlyReal)
              else if gNorm = "S4" then listA4S4Fields (true, dMin, dMax, onlyReal)
              else if gNorm = "C5" then primeCyclicFields (5, dMin, dMax, onlyReal)
              else if gNorm = "C7" then primeCyclicFields (7, dMin, dMax, onlyReal)
              else if gNorm = "A5" then listA5FromData (cfg, dMin, dMax, onlyReal)
              else if String.isPrefix "C" gNorm andalso Prime.isPrime (IntInf.fromInt deg) then
                primeCyclicFields (deg, dMin, dMax, onlyReal)
              else
                let
                  val fromQt = specializeQT (cfg, deg, tIdx, dMin, dMax, onlyReal)
                in
                  if not (List.null fromQt) then fromQt
                  else if gNorm = "M11" then
                    let
                      val m11Poly = IntPoly.fromDescCoeffs (List.map IntInf.fromInt
                        [1, ~2, ~114, 144, 4806, ~2592, ~83592, ~5832, 330237, ~406782, 0, ~708588])
                      val m11Disc = Option.valOf (IntInf.fromString "294067883764486803456000000")
                    in
                      if IntInf.>= (m11Disc, dMin) andalso IntInf.<= (m11Disc, dMax)
                         andalso matchesOnlyReal (onlyReal, m11Poly)
                      then [m11Poly]
                      else []
                    end
                  else []
                end
        end
    end
end
