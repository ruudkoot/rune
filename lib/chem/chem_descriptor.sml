(* Molecular physicochemical, drug-likeness, structural-alert, topological,
   electronic, and 3D shape/surface descriptors.

   Implements: CHEM_DESCRIPTOR *)
structure ChemDescriptor :> CHEM_DESCRIPTOR =
struct
  (* ---- Shared Sanitization & Heavy-Atom Graph Helpers ---- *)

  fun ensureSanitized (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions mol

  fun getRingInfo (mol : ChemMol.t) : ChemMol.ring_info =
    case ChemMol.ringInfo mol of
      SOME ri => ri
    | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol

  fun heavyDepletedMol (mol : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol
      val hasAnyHeavy =
        let
          fun lp a =
            if a >= n then false
            else if #atomicNum (ChemMol.atom (mol, a)) > 1 then true
            else lp (a + 1)
        in
          lp 0
        end
    in
      if not hasAnyHeavy then mol
      else ChemMol.removeHydrogens {keepChiral = false, keepIsotopes = false, keepMapped = false} mol
    end

  (* ---- Formula, Mass & Composition ---- *)

  fun molecularFormula (mol0 : ChemMol.t) : string =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      fun loop (a, hSum, acc) =
        if a >= n then
          if hSum > 0 then (1, hSum) :: acc else acc
        else
          let
            val at = ChemMol.atom (mol, a)
            val z = #atomicNum at
            val extraH = #implicitH at + #explicitH at
          in
            loop (a + 1, hSum + extraH, (z, 1) :: acc)
          end
    in
      ChemElement.hillFormula (loop (0, 0, []))
    end

  fun atomExactMass (at : ChemMol.atom) : real =
    let
      val z = #atomicNum at
      val base =
        case #isotope at of
          SOME iso =>
            (case ChemElement.isotopeMass (z, iso) of
               SOME m => m
             | NONE => ChemElement.monoisotopicMass z)
        | NONE => ChemElement.monoisotopicMass z
      val hMass = ChemElement.monoisotopicMass 1
      val extraH = #implicitH at + #explicitH at
    in
      base + Real.fromInt extraH * hMass
    end

  fun atomAvgMass (at : ChemMol.atom) : real =
    let
      val z = #atomicNum at
      val base =
        case #isotope at of
          SOME iso =>
            (case ChemElement.isotopeMass (z, iso) of
               SOME m => m
             | NONE => ChemElement.atomicWeight z)
        | NONE => ChemElement.atomicWeight z
      val hMass = ChemElement.atomicWeight 1
      val extraH = #implicitH at + #explicitH at
    in
      base + Real.fromInt extraH * hMass
    end

  fun exactMass (mol0 : ChemMol.t) : real =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else loop (a + 1, acc + atomExactMass (ChemMol.atom (mol, a)))
    in
      loop (0, 0.0)
    end

  fun molWt (mol0 : ChemMol.t) : real =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else loop (a + 1, acc + atomAvgMass (ChemMol.atom (mol, a)))
    in
      loop (0, 0.0)
    end

  fun heavyAtomCount (mol0 : ChemMol.t) : int =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else if #atomicNum (ChemMol.atom (mol, a)) > 1 then loop (a + 1, acc + 1)
        else loop (a + 1, acc)
    in
      loop (0, 0)
    end

  fun formalCharge (mol : ChemMol.t) : int =
    let
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else loop (a + 1, acc + #formalCharge (ChemMol.atom (mol, a)))
    in
      loop (0, 0)
    end

  fun fractionCsp3 (mol0 : ChemMol.t) : real =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      fun loop (a, nC, nSp3) =
        if a >= n then
          if nC = 0 then 0.0 else Real.fromInt nSp3 / Real.fromInt nC
        else
          let val at = ChemMol.atom (mol, a)
          in
            if #atomicNum at = 6 then
              let val sp3 = if #hybridization at = ChemMol.Sp3 then 1 else 0
              in loop (a + 1, nC + 1, nSp3 + sp3)
              end
            else loop (a + 1, nC, nSp3)
          end
    in
      loop (0, 0, 0)
    end

  (* ---- Wildman-Crippen 1999 68-Class LogP & MR ---- *)

  (* Each SMARTS is wrapped in [$(...)] when multi-atom so atom 0 is always
     anchored and never dropped by ChemSmarts.matches set-deduplication. *)
  val crippenRaw : (string * real * real) list = [
    ("[$([CH4])]", 0.1441, 2.503),
    ("[$([CH3]C)]", 0.1441, 2.503),
    ("[$([CH2](C)C)]", 0.1441, 2.503),
    ("[$([CH](C)(C)C)]", 0.0, 2.433),
    ("[$([C](C)(C)(C)C)]", 0.0, 2.433),
    ("[$([CH3][N,O,P,S,F,Cl,Br,I])]", ~0.2035, 2.753),
    ("[$([CH2X4]([N,O,P,S,F,Cl,Br,I])[A;!#1])]", ~0.2035, 2.753),
    ("[$([CH1X4]([N,O,P,S,F,Cl,Br,I])([A;!#1])[A;!#1])]", ~0.2051, 2.731),
    ("[$([CH0X4]([N,O,P,S,F,Cl,Br,I])([A;!#1])([A;!#1])[A;!#1])]", ~0.2051, 2.731),
    ("[$([C]=[!C;A;!#1])]", ~0.2783, 5.007),
    ("[$([CH2]=C)]", 0.1551, 3.513),
    ("[$([CH1](=C)[A;!#1])]", 0.1551, 3.513),
    ("[$([CH0](=C)([A;!#1])[A;!#1])]", 0.1551, 3.513),
    ("[$([C](=C)=C)]", 0.1551, 3.513),
    ("[$([CX2]#[A;!#1])]", 0.0017, 3.888),
    ("[$([CH3]c)]", 0.08452, 2.464),
    ("[$([CH3][a])]", ~0.1444, 2.412),
    ("[$([CH2X4][a])]", ~0.0516, 2.488),
    ("[$([CHX4][a])]", 0.1193, 2.582),
    ("[$([CH0X4][a])]", ~0.0967, 2.576),
    ("[$([cH0]-[A;!C;!N;!O;!S;!F;!Cl;!Br;!I;!#1])]", ~0.5443, 4.041),
    ("[$([c][#9])]", 0.0, 3.257),
    ("[$([c][#17])]", 0.245, 3.564),
    ("[$([c][#35])]", 0.198, 3.18),
    ("[$([c][#53])]", 0.0, 3.104),
    ("[cH]", 0.1581, 3.35),
    ("[$([c](:[a])(:[a]):[a])]", 0.2955, 4.346),
    ("[$([c](:[a])(:[a])-[a])]", 0.2713, 3.904),
    ("[$([c](:[a])(:[a])-C)]", 0.136, 3.509),
    ("[$([c](:[a])(:[a])-N)]", 0.4619, 4.067),
    ("[$([c](:[a])(:[a])-O)]", 0.5437, 3.853),
    ("[$([c](:[a])(:[a])-S)]", 0.1893, 2.673),
    ("[$([c](:[a])(:[a])=[C,N,O])]", ~0.8186, 3.135),
    ("[$([C](=C)([a])[A;!#1])]", 0.264, 4.305),
    ("[$([C](=C)(c)[a])]", 0.264, 4.305),
    ("[$([CH1](=C)[a])]", 0.264, 4.305),
    ("[$([C]=c)]", 0.264, 4.305),
    ("[$([CX4][A;!C;!N;!O;!P;!S;!F;!Cl;!Br;!I;!#1])]", 0.2148, 2.693),
    ("[#6]", 0.08129, 3.243),

    ("[$([#1][#6,#1])]", 0.123, 1.057),
    ("[$([#1]O[CX4,c])]", ~0.2677, 1.395),
    ("[$([#1]O[!C;!N;!O;!S])]", ~0.2677, 1.395),
    ("[$([#1][!C;!N;!O])]", ~0.2677, 1.395),
    ("[$([#1][#7])]", 0.2142, 0.9627),
    ("[$([#1]O[#7])]", 0.2142, 0.9627),
    ("[$([#1]OC=[#6,#7,O,S])]", 0.298, 1.805),
    ("[$([#1]O[O,S])]", 0.298, 1.805),
    ("[#1]", 0.1125, 1.112),

    ("[$([NH2+0][A;!#1])]", ~1.019, 2.262),
    ("[$([NH+0]([A;!#1])[A;!#1])]", ~0.7096, 2.173),
    ("[$([NH2+0][a])]", ~1.027, 2.827),
    ("[$([NH1+0]([!#1;A,a])[a])]", ~0.5188, 3.0),
    ("[$([NH+0]=[!#1;A,a])]", 0.08387, 1.757),
    ("[$([N+0](=[!#1;A,a])[!#1;A,a])]", 0.1836, 2.428),
    ("[$([N+0]([A;!#1])([A;!#1])[A;!#1])]", ~0.3187, 1.839),
    ("[$([N+0]([a])([!#1;A,a])[A;!#1])]", ~0.4458, 2.819),
    ("[$([N+0]([a])([a])[a])]", ~0.4458, 2.819),
    ("[$([N+0]#[A;!#1])]", 0.01508, 1.725),
    ("[NH3,NH2,NH;+,+2,+3]", ~1.95, 0.0),
    ("[n+0]", ~0.3239, 2.202),
    ("[n;+,+2,+3]", ~1.119, 0.0),
    ("[$([NH0;+,+2,+3]([A;!#1])([A;!#1])([A;!#1])[A;!#1])]", ~0.3396, 0.2604),
    ("[$([NH0;+,+2,+3](=[A;!#1])([A;!#1])[!#1;A,a])]", ~0.3396, 0.2604),
    ("[$([NH0;+,+2,+3](=[#6])=[#7])]", ~0.3396, 0.2604),
    ("[$([N;+,+2,+3]#[A;!#1])]", 0.2887, 3.359),
    ("[N;-,-2,-3]", 0.2887, 3.359),
    ("[$([N;+,+2,+3](=[N;-,-2,-3])=N)]", 0.2887, 3.359),
    ("[#7]", ~0.4806, 2.134),

    ("[o]", 0.1552, 1.08),
    ("[OH,OH2]", ~0.2893, 0.8238),
    ("[$([O]([A;!#1])[A;!#1])]", ~0.0684, 1.085),
    ("[$([O]([a])[!#1;A,a])]", ~0.4195, 1.182),
    ("[$([O]=[#7,#8])]", 0.0335, 3.367),
    ("[$([OX1;-,-2,-3][#7])]", 0.0335, 3.367),
    ("[$([OX1;-,-2,-3][#16])]", ~0.3339, 0.7774),
    ("[$([O;-0]=[#16;-0])]", ~0.3339, 0.7774),
    ("[$([O-]C(=O))]", ~1.326, 0.0),
    ("[$([OX1;-,-2,-3][!#1;!N;!S])]", ~1.189, 0.0),
    ("[$([O]=c)]", 0.1788, 3.135),
    ("[$([O]=[CH]C)]", ~0.1526, 0.0),
    ("[$([O]=C(C)([A;!#1]))]", ~0.1526, 0.0),
    ("[$([O]=[CH][N,O])]", ~0.1526, 0.0),
    ("[$([O]=[CH2])]", ~0.1526, 0.0),
    ("[$([O]=[CX2]=O)]", ~0.1526, 0.0),
    ("[$([O]=[CH]c)]", 0.1129, 0.2215),
    ("[$([O]=C([C,c])[a;!#1])]", 0.1129, 0.2215),
    ("[$([O]=C(c)[A;!#1])]", 0.1129, 0.2215),
    ("[$([O]=C([!#1;!#6])[!#1;!#6])]", 0.4833, 0.389),
    ("[#8]", ~0.1188, 0.6865),

    ("[#9-0]", 0.4202, 1.108),
    ("[#17-0]", 0.6895, 5.853),
    ("[#35-0]", 0.8456, 8.927),
    ("[#53-0]", 0.8857, 14.02),
    ("[#9,#17,#35,#53;-]", ~2.996, 0.0),
    ("[#53;+,+2,+3]", ~2.996, 0.0),
    ("[+;#3,#11,#19,#37,#55]", ~2.996, 0.0),

    ("[#15]", 0.8612, 6.92),
    ("[S;-,-2,-3,-4,+1,+2,+3,+5,+6]", ~0.0024, 7.365),
    ("[$([S-0]=[N,O,P,S])]", ~0.0024, 7.365),
    ("[S;A]", 0.6482, 7.591),
    ("[s;a]", 0.6237, 6.691),

    ("[#3,#11,#19,#37,#55]", ~0.3808, 5.754),
    ("[#4,#12,#20,#38,#56]", ~0.3808, 5.754),
    ("[#5,#13,#31,#49,#81]", ~0.3808, 5.754),
    ("[#14,#32,#50,#82]", ~0.3808, 5.754),
    ("[#33,#51,#83]", ~0.3808, 5.754),
    ("[#34,#52,#84]", ~0.3808, 5.754),

    ("[#21,#22,#23,#24,#25,#26,#27,#28,#29,#30]", ~0.0025, 0.0),
    ("[#39,#40,#41,#42,#43,#44,#45,#46,#47,#48]", ~0.0025, 0.0),
    ("[#72,#73,#74,#75,#76,#77,#78,#79,#80]", ~0.0025, 0.0)
  ]

  val compiledCrippenRef : (ChemSmarts.pattern * real * real) list option ref = ref NONE

  fun getCrippenRules () : (ChemSmarts.pattern * real * real) list =
    case !compiledCrippenRef of
      SOME rs => rs
    | NONE =>
        let
          val rs = List.map (fn (sm, lp, mr) => (ChemSmarts.compile sm, lp, mr)) crippenRaw
        in
          compiledCrippenRef := SOME rs;
          rs
        end

  fun crippenLogPAndMR (mol0 : ChemMol.t) : {logP : real, mr : real} =
    let
      val mol = ensureSanitized mol0
      val molH0 = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} mol
      val molH =
        case ChemMol.ringInfo molH0 of
          SOME _ => molH0
        | NONE => ChemPerceive.sanitize ChemPerceive.defaultOptions molH0
      val n = ChemMol.atomCount molH
    in
      if n = 0 then {logP = 0.0, mr = 0.0}
      else
        let
          val rules = getCrippenRules ()
          val assigned = Array.array (n, false)
          val logpArr = Array.array (n, 0.0)
          val mrArr = Array.array (n, 0.0)
          val rem = ref n

          fun applyRules [] = ()
            | applyRules ((pat, lp, mr) :: rest) =
                if !rem <= 0 then ()
                else
                  let
                    val ms = ChemSmarts.matches (pat, molH)
                    val () =
                      List.app (fn tup =>
                        case tup of
                          a :: _ =>
                            if not (Array.sub (assigned, a)) then
                              (Array.update (assigned, a, true);
                               Array.update (logpArr, a, lp);
                               Array.update (mrArr, a, mr);
                               rem := !rem - 1)
                            else ()
                        | [] => ()) ms
                  in
                    applyRules rest
                  end
          val () = applyRules rules

          fun sumArr (arr, i, acc) =
            if i >= n then acc
            else sumArr (arr, i + 1, acc + Array.sub (arr, i))
        in
          {logP = sumArr (logpArr, 0, 0.0), mr = sumArr (mrArr, 0, 0.0)}
        end
    end

  (* ---- Ertl 2000 TPSA ---- *)

  fun tpsa {includeSandP : bool} (mol0 : ChemMol.t) : real =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
    in
      if n = 0 then 0.0
      else
        let
          val ri = getRingInfo mol
          val in3Ring = Array.array (n, false)
          val () =
            List.app (fn {atoms, ...} =>
              if List.length atoms = 3 then
                List.app (fn a => Array.update (in3Ring, a, true)) atoms
              else ()) (#sssr ri)

          fun contribAtom (a : int) : real =
            let
              val at = ChemMol.atom (mol, a)
              val z = #atomicNum at
            in
              if z <> 7 andalso z <> 8 andalso (not includeSandP orelse (z <> 16 andalso z <> 15)) then
                0.0
              else
                let
                  val chg = #formalCharge at
                  val r3 = Array.sub (in3Ring, a)
                  val nbrs = ChemMol.neighbors (mol, a)
                  fun scanNbrs ([], nH, nDeg, nSing, nDoub, nTrip, nArom) =
                        (nH, nDeg, nSing, nDoub, nTrip, nArom)
                    | scanNbrs ((nb, b) :: rest, nH, nDeg, nSing, nDoub, nTrip, nArom) =
                        if #atomicNum (ChemMol.atom (mol, nb)) = 1 then
                          scanNbrs (rest, nH + 1, nDeg, nSing, nDoub, nTrip, nArom)
                        else
                          let val bd = ChemMol.bond (mol, b)
                          in
                            if #aromatic bd then
                              scanNbrs (rest, nH, nDeg + 1, nSing, nDoub, nTrip, nArom + 1)
                            else
                              case #order bd of
                                ChemMol.Single =>
                                  scanNbrs (rest, nH, nDeg + 1, nSing + 1, nDoub, nTrip, nArom)
                              | ChemMol.Double =>
                                  scanNbrs (rest, nH, nDeg + 1, nSing, nDoub + 1, nTrip, nArom)
                              | ChemMol.Triple =>
                                  scanNbrs (rest, nH, nDeg + 1, nSing, nDoub, nTrip + 1, nArom)
                              | ChemMol.Aromatic =>
                                  scanNbrs (rest, nH, nDeg + 1, nSing, nDoub, nTrip, nArom + 1)
                              | _ =>
                                  scanNbrs (rest, nH, nDeg + 1, nSing + 1, nDoub, nTrip, nArom)
                          end
                  val baseH = #implicitH at + #explicitH at
                  val (nHs, numNbrs, nSing, nDoub, nTrip, nArom) =
                    scanNbrs (nbrs, baseH, 0, 0, 0, 0, 0)
                in
                  if z = 7 then
                    let
                      val raw =
                        if numNbrs = 1 then
                          if nHs = 0 andalso nTrip = 1 andalso chg = 0 then 23.79
                          else if nHs = 1 andalso nDoub = 1 andalso chg = 0 then 23.85
                          else if nHs = 2 andalso nSing = 1 andalso chg = 0 then 26.02
                          else if nHs = 2 andalso nDoub = 1 andalso chg = 1 then 25.59
                          else if nHs = 3 andalso nSing = 1 andalso chg = 1 then 27.64
                          else ~1.0
                        else if numNbrs = 2 then
                          if nHs = 0 andalso nSing = 1 andalso nDoub = 1 andalso chg = 0 then 12.36
                          else if nHs = 0 andalso nTrip = 1 andalso nDoub = 1 andalso chg = 0 then 13.60
                          else if nHs = 1 andalso nSing = 2 andalso chg = 0 then
                            (if r3 then 21.94 else 12.03)
                          else if nHs = 0 andalso nTrip = 1 andalso nSing = 1 andalso chg = 1 then 4.36
                          else if nHs = 1 andalso nDoub = 1 andalso nSing = 1 andalso chg = 1 then 13.97
                          else if nHs = 2 andalso nSing = 2 andalso chg = 1 then 16.61
                          else if nHs = 0 andalso nArom = 2 andalso chg = 0 then 12.89
                          else if nHs = 1 andalso nArom = 2 andalso chg = 0 then 15.79
                          else if nHs = 1 andalso nArom = 2 andalso chg = 1 then 14.14
                          else ~1.0
                        else if numNbrs = 3 then
                          if nHs = 0 andalso nSing = 3 andalso chg = 0 then
                            (if r3 then 3.01 else 3.24)
                          else if nHs = 0 andalso nSing = 1 andalso nDoub = 2 andalso chg = 0 then 11.68
                          else if nHs = 0 andalso nSing = 2 andalso nDoub = 1 andalso chg = 1 then 3.01
                          else if nHs = 1 andalso nSing = 3 andalso chg = 1 then 4.44
                          else if nHs = 0 andalso nArom = 3 andalso chg = 0 then 4.41
                          else if nHs = 0 andalso nSing = 1 andalso nArom = 2 andalso chg = 0 then 4.93
                          else if nHs = 0 andalso nDoub = 1 andalso nArom = 2 andalso chg = 0 then 8.39
                          else if nHs = 0 andalso nArom = 3 andalso chg = 1 then 4.10
                          else if nHs = 0 andalso nSing = 1 andalso nArom = 2 andalso chg = 1 then 3.88
                          else ~1.0
                        else if numNbrs = 4 then
                          if nHs = 0 andalso nSing = 4 andalso chg = 1 then 0.0 else ~1.0
                        else ~1.0
                    in
                      if raw >= 0.0 then raw
                      else Real.max (0.0, 30.5 - Real.fromInt numNbrs * 8.2 + Real.fromInt nHs * 1.5)
                    end
                  else if z = 8 then
                    let
                      val raw =
                        if numNbrs = 1 then
                          if nHs = 0 andalso nDoub = 1 andalso chg = 0 then 17.07
                          else if nHs = 1 andalso nSing = 1 andalso chg = 0 then 20.23
                          else if nHs = 0 andalso nSing = 1 andalso chg = ~1 then 23.06
                          else ~1.0
                        else if numNbrs = 2 then
                          if nHs = 0 andalso nSing = 2 andalso chg = 0 then
                            (if r3 then 12.53 else 9.23)
                          else if nHs = 0 andalso nArom = 2 andalso chg = 0 then 13.14
                          else ~1.0
                        else ~1.0
                    in
                      if raw >= 0.0 then raw
                      else Real.max (0.0, 28.5 - Real.fromInt numNbrs * 8.6 + Real.fromInt nHs * 1.5)
                    end
                  else if z = 16 then
                    if chg <> 0 then 0.0
                    else if numNbrs = 1 andalso nHs = 1 andalso nSing = 1 then 38.80
                    else if numNbrs = 1 andalso nHs = 0 andalso nDoub = 1 then 32.09
                    else if numNbrs = 2 andalso nHs = 0 andalso nSing = 2 then 25.30
                    else if numNbrs = 2 andalso nHs = 0 andalso nArom = 2 then 28.24
                    else if numNbrs = 3 andalso nHs = 0 andalso nSing = 2 andalso nDoub = 1 then 19.21
                    else if numNbrs = 4 andalso nHs = 0 andalso nSing = 2 andalso nDoub = 2 then 8.38
                    else 0.0
                  else (* z = 15 *)
                    if chg <> 0 then 0.0
                    else if numNbrs = 2 andalso nHs = 2 andalso nSing = 1 andalso nDoub = 1 then 34.14
                    else if numNbrs = 3 andalso nHs = 0 andalso nSing = 3 then 13.59
                    else if numNbrs = 3 andalso nHs = 1 andalso nSing = 2 andalso nDoub = 1 then 23.47
                    else if numNbrs = 4 andalso nHs = 0 andalso nSing = 3 andalso nDoub = 1 then 9.81
                    else 0.0
                end
            end
          fun loop (a, acc) =
            if a >= n then acc
            else loop (a + 1, acc + contribAtom a)
        in
          loop (0, 0.0)
        end
    end

  (* ---- HBD, HBA, Rotatable Bonds, Aromatic Rings & Drug-Likeness ---- *)

  val hbdSmarts = "[#7,#8,#16;!H0]"
  val hbaRaw = [
    "[oH0;X2]", "[OH1;X2;v2]", "[OH0;X2;v2]", "[OH0;X1;v2]", "[O-;X1]",
    "[SH0;X2;v2]", "[SH0;X1;v2]", "[S-;X1]", "[nH0;X2]", "[NH0;X1;v3]",
    "[$([N;+0;X3;v3]);!$(N[C,S]=O)]"
  ]

  val compiledHbdRef : ChemSmarts.pattern option ref = ref NONE
  val compiledHbaRef : ChemSmarts.pattern list option ref = ref NONE

  fun getHbdPat () : ChemSmarts.pattern =
    case !compiledHbdRef of
      SOME p => p
    | NONE =>
        let val p = ChemSmarts.compile hbdSmarts
        in compiledHbdRef := SOME p; p
        end

  fun getHbaPats () : ChemSmarts.pattern list =
    case !compiledHbaRef of
      SOME ps => ps
    | NONE =>
        let val ps = List.map ChemSmarts.compile hbaRaw
        in compiledHbaRef := SOME ps; ps
        end

  fun hbd (mol0 : ChemMol.t) : int =
    let val mol = ensureSanitized mol0
    in List.length (ChemSmarts.matches (getHbdPat (), mol))
    end

  fun hba (mol0 : ChemMol.t) : int =
    let
      val mol = ensureSanitized mol0
      val pats = getHbaPats ()
      val matched =
        List.foldl (fn (p, acc) =>
          List.foldl (fn (tup, s) =>
            case tup of a :: _ => IntSet.add (s, a) | [] => s)
            acc (ChemSmarts.matches (p, mol))) IntSet.empty pats
    in
      IntSet.size matched
    end

  fun aromaticRings (mol0 : ChemMol.t) : int =
    let
      val mol = ensureSanitized mol0
      val ri = getRingInfo mol
    in
      List.foldl (fn ({bonds, ...}, acc) =>
        if not (List.null bonds)
           andalso List.all (fn b => #aromatic (ChemMol.bond (mol, b))) bonds
        then acc + 1
        else acc) 0 (#sssr ri)
    end

  fun rotatableBonds (mol0 : ChemMol.t) : int =
    let
      val mol = ensureSanitized mol0
      val m = ChemMol.bondCount mol
    in
      if m = 0 then 0
      else
        let
          val ri = getRingInfo mol
          fun heavyNbrs a =
            List.filter (fn (nb, _) => #atomicNum (ChemMol.atom (mol, nb)) > 1)
              (ChemMol.neighbors (mol, a))
          fun isTriplyBonded a =
            List.exists (fn (_, b) => #order (ChemMol.bond (mol, b)) = ChemMol.Triple)
              (heavyNbrs a)
          fun isSymmetricTerminal (a : int, other : int) : bool =
            let
              val at = ChemMol.atom (mol, a)
              val nbs = List.filter (fn (nb, _) => nb <> other) (heavyNbrs a)
            in
              if List.length nbs <> 3 then false
              else
                let
                  fun allEqZ zTarget =
                    List.all (fn (nb, b) =>
                      let
                        val nat = ChemMol.atom (mol, nb)
                        val nbd = ChemMol.bond (mol, b)
                      in
                        #atomicNum nat = zTarget
                        andalso #order nbd = ChemMol.Single
                        andalso List.length (heavyNbrs nb) = 1
                      end) nbs
                in
                  #atomicNum at = 6
                  andalso (allEqZ 9 orelse allEqZ 17 orelse allEqZ 35 orelse allEqZ 6)
                end
            end
          fun isCarbonylCarbon c =
            #atomicNum (ChemMol.atom (mol, c)) = 6 andalso
            List.exists (fn (nb, b) =>
              let val z = #atomicNum (ChemMol.atom (mol, nb))
              in
                (z = 8 orelse z = 16 orelse z = 7)
                andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double
              end) (heavyNbrs c)
          fun isAmideOrEster (u, v) =
            let
              val zu = #atomicNum (ChemMol.atom (mol, u))
              val zv = #atomicNum (ChemMol.atom (mol, v))
            in
              (isCarbonylCarbon u andalso (zv = 7 orelse zv = 8))
              orelse (isCarbonylCarbon v andalso (zu = 7 orelse zu = 8))
            end

          fun loop (b, acc) =
            if b >= m then acc
            else
              let
                val bd = ChemMol.bond (mol, b)
                val u = #src bd
                val v = #dst bd
                val zu = #atomicNum (ChemMol.atom (mol, u))
                val zv = #atomicNum (ChemMol.atom (mol, v))
                val rot =
                  #order bd = ChemMol.Single
                  andalso not (#aromatic bd)
                  andalso not (Vector.sub (#bondRingMembership ri, b))
                  andalso zu > 1 andalso zv > 1
                  andalso List.length (heavyNbrs u) >= 2
                  andalso List.length (heavyNbrs v) >= 2
                  andalso not (isTriplyBonded u)
                  andalso not (isTriplyBonded v)
                  andalso not (isSymmetricTerminal (u, v))
                  andalso not (isSymmetricTerminal (v, u))
                  andalso not (isAmideOrEster (u, v))
              in
                loop (b + 1, if rot then acc + 1 else acc)
              end
        in
          loop (0, 0)
        end
    end

  fun lipinskiViolations (mol0 : ChemMol.t) : int =
    let
      val mol = ensureSanitized mol0
      val mw = molWt mol
      val {logP, ...} = crippenLogPAndMR mol
      val hd = hbd mol
      val ha = hba mol
      val v1 = if mw > 500.0 then 1 else 0
      val v2 = if logP > 5.0 then 1 else 0
      val v3 = if hd > 5 then 1 else 0
      val v4 = if ha > 10 then 1 else 0
    in
      v1 + v2 + v3 + v4
    end

  fun veberPass (mol0 : ChemMol.t) : bool =
    let
      val mol = ensureSanitized mol0
    in
      rotatableBonds mol <= 10 andalso tpsa {includeSandP = false} mol <= 140.0
    end

  fun ghosePass (mol0 : ChemMol.t) : bool =
    let
      val mol = ensureSanitized mol0
      val mw = molWt mol
      val {logP, mr} = crippenLogPAndMR mol
      val n = ChemMol.atomCount mol
      fun totalAtoms (a, acc) =
        if a >= n then acc
        else
          let val at = ChemMol.atom (mol, a)
          in totalAtoms (a + 1, acc + 1 + #implicitH at + #explicitH at)
          end
      val nTot = totalAtoms (0, 0)
    in
      mw >= 160.0 andalso mw <= 480.0
      andalso logP >= ~0.4 andalso logP <= 5.6
      andalso mr >= 40.0 andalso mr <= 130.0
      andalso nTot >= 20 andalso nTot <= 70
    end

  (* ---- Structural Alert Filters (PAINS & Brenk) ---- *)

  (* Baell & Holloway (2010) top 50 PAINS families (PAINS-A 16 + PAINS-B 34) *)
  val painsRaw : (string * string) list = [
    ("ene_six_het_A(483)", "[#6]-1(-[#6](~[!#6&!#1]~[#6]-[!#6&!#1]-[#6]-1=[!#6&!#1])~[!#6&!#1])=[#6;!R]-[#1]"),
    ("hzone_phenol_A(479)", "c:1:c:c(:c(:c:c:1)-[#6]=[#7]-[#7])-[#8]-[#1]"),
    ("anil_di_alk_A(478)", "[#6](-[#1])(-[#1])-[#7](-[#6](-[#1])-[#1])-c:1:c:c(:c(:[c;!H0,$(c-[#6](-[#1])-[#1]),$(c-[#8]-[#6](-[#1])(-[#1])-[#6](-[#1])-[#1])](:c:1))-[#7])-[#1]"),
    ("indol_3yl_alk(461)", "[n;!H0,$(n-[#6;!H0;!H1])]:1(c(c(c:2:c:1:c:c:c:c:2-[#1])-[#6;X4]-[#1])-[$([#6](-[#1])-[#1]),$([#6]=,:[!#6&!#1]),$([#6](-[#1])-[#7]),$([#6](-[#1])(-[#6](-[#1])-[#1])-[#6](-[#1])(-[#1])-[#7](-[#1])-[#6](-[#1])-[#1])])"),
    ("quinone_A(370)", "[!#6&!#1]=[#6]1[#6]=,:[#6][#6](=[!#6&!#1])[#6]=,:[#6]1"),
    ("azo_A(324)", "[#7;!R]=[#7]"),
    ("imine_one_A(321)", "[#6]-[#6](=[!#6&!#1;!R])-[#6](=[!#6&!#1;!R])-[$([#6]),$([#16](=[#8])=[#8])]"),
    ("mannich_A(296)", "[#7]-[#6;X4]-c:1:c:c:c:c:c:1-[#8]-[#1]"),
    ("anil_di_alk_B(251)", "c:1:c:c(:c:c:c:1-[#7](-[#6;X4])-[#6;X4])-[#6]=[#6]"),
    ("anil_di_alk_C(246)", "c:1:c:c(:c:c:c:1-[#8]-[#6;X4])-[#7;$([#7!H0]-[#6;X4]),$([#7](-[#6;X4])-[#6;X4])]"),
    ("ene_rhod_A(235)", "[#7]-1-[#6](=[#16])-[#16]-[#6](=[#6])-[#6]-1=[#8]"),
    ("hzone_phenol_B(215)", "c:1(:c:c:c(:c:c:1)-[#6]=[#7]-[#7])-[#8]-[#1]"),
    ("ene_five_het_A(201)", "[#6]-1(=[#6])-[#6]=[#7]-[!#6&!#1]-[#6]-1=[#8]"),
    ("anil_di_alk_D(198)", "c:1:c:c(:c:c:c:1-[#7](-[#6;X4])-[#6;X4])-[#6;X4]-[$([#8]-[#1]),$([#6]=[#6]-[#1]),$([#7](-[#6X4])-[#6;X4])]"),
    ("imine_one_isatin(189)", "[#8]=[#6]-2-[#6](=!@[#7]-[#7])-c:1:c:c:c:c:c:1-[#7]-2"),
    ("anil_di_alk_E(186)", "[#6](-[#1])-[#7](-[#6](-[#1])-[#1])-c:1:c(:c(:c(:[c;!H0,$(c-[#6](-[#1])-[#1])](:c:1-[#1]))-[#6&!H0;!H1,$([#6]-[#6;!H0])])-[#1])-[#1]"),
    ("ene_five_het_B(180)", "[#6]-1(=[#6])-[#6](=[#8])-[#7]-[#6](=[#8])-[#16]-1"),
    ("catechol_A(175)", "c1c([OH])c([OH])ccc1"),
    ("ene_five_het_C(160)", "[#16]-1-[#6](=[#8])-[#6](=[#6])-[#6](=[#8])-[#7]-1"),
    ("thio_amide_A(150)", "[#6](=[#16])-[#7]"),
    ("quinone_B(140)", "c1ccc2c(c1)C(=O)C=CC2=O"),
    ("het_5_pyrazole_A(130)", "c1(nn(c([c;!H0])1)-[#8]-[#1])-c:2:c:c:c:c:c:2"),
    ("rhod_sat_A(33)", "[#7]-1-[#6](=[#16])-[#16]-[#6;X4]-[#6]-1=[#8]"),
    ("thio_ketone(43)", "[#6]-[#6](=[#16])-[#6]"),
    ("thiophene_hydroxy(28)", "s1ccc(c1)-[#8]-[#1]"),
    ("imine_one_sixes(27)", "[#6]-1(-[#6](=[#8])-[#7]-[#6](=[#8])-[#7]-[#6]-1=[#8])=[#7]"),
    ("thio_dibenzo(23)", "[#16]=[#6]-1-[#6]=,:[#6]-[!#6&!#1]-[#6]=,:[#6]-1"),
    ("ene_cyano_A(19)", "[#6](-[#6]#[#7])(-[#6]#[#7])=[#6]-c:1:c:c:c:c:c:1"),
    ("anthranil_acid_A(19)", "c:1(:c:c:c:c:c:1-[#7](-[#1])-[#7]=[#6])-[#6](=[#8])-[#8]-[#1]"),
    ("ene_one_hal(17)", "[#6]-[#6]=[#6](-[F,Cl,Br,I])-[#6](=[#8])-[#6]"),
    ("cyano_imine_B(17)", "[#6](-[#6]#[#7])(-[#6]#[#7])=[#7]-[#7](-[#1])-c:1:c:c:c:c:c:1"),
    ("ene_five_het_F(15)", "c:1(:c:c:c:c:c:1)-[#6](-[#1])=!@[#6]-3-[#6](=[#8])-c:2:c:c:c:c:c:2-[#16]-3"),
    ("keto_keto_beta_B(12)", "[#6;X4]-1-[#6](=[#8])-[#7]-[#7]-[#6]-1=[#8]"),
    ("keto_phenone_A(11)", "c:1:c-3:c(:c:c:c:1)-[#6]:2:[#7]:[!#1]:[#6]:[#6]:[#6]:2-[#6]-3=[#8]"),
    ("ene_quin_methide(10)", "[!#1]:[!#1]-[#6;!H0,$([#6]-[#6]#[#7])]=[#6]-1-[#6]=,:[#6]-[#6](=[$([#8]),$([#7;!R])])-[#6]=,:[#6]-1"),
    ("acyl_het_A(9)", "[#7+](:[!#1]:[!#1]:[!#1])-[!#1]=[#8]"),
    ("imine_imine_A(9)", "c:1:c:c-2:c(:c:c:1)-[#7]=[#6]-[#6]-2=[#7;!R]"),
    ("imine_one_fives_B(9)", "[#7;!R]=[#6]-2-[#6](=[#8])-c:1:c:c:c:c:c:1-[#16]-2"),
    ("het_thio_66_one(8)", "[#6](=[#8])-[#6]-1=[#6]-[#7]-c:2:c(-[#16]-1):c:c:c:c:2"),
    ("cyano_imine_C(12)", "[#8]=[#16](=[#8])-[#6](-[#6]#[#7])=[#7]-[#7]-[#1]"),
    ("styrene_A(13)", "[#6]-2-[#6]-c:1:c(:c:c:c:c:1)-[#6](-c:3:c:c:c:c:c-2:3)=[#6]-[#6]"),
    ("hzone_anil(14)", "c:1(:c(:c(:c(:c(:c:1-[#1])-[#1])-[#7](-[#1])-[#1])-[#1])-[#1])-[#6]=[#7]-[#7]-[#1]"),
    ("het_65_A(21)", "[#8]=[#6]-c2c1nc(-[#6](-[#1])-[#1])cc(-[#8]-[#1])n1nc2"),
    ("imidazole_A(19)", "n:1:c(:n(:c(:c:1-c:2:c:c:c:c:c:2)-c:3:c:c:c:c:c:3)-[#1])-[#6]:[!#1]"),
    ("ene_one_ester(24)", "[#6]-[#6](=[#8])-[#6](-[#1])=[#6](-[#7](-[#1])-[#6])-[#6](=[#8])-[#8]-[#6]"),
    ("cyano_pyridone_B(27)", "[#6]-,:1(=,:[#6](-,:[#6](=[#8])-,:[#7]-,:[#6](=,:[#7]-,:1)-,:[!#6&!#1])-[#6]#[#7])-[#6]"),
    ("sulfonamide_A(43)", "c:1(:c(:c(:c(:c(:c:1-[#8]-[#1])-[F,Cl,Br,I])-[#1])-[F,Cl,Br,I])-[#1])-[#16](=[#8])(=[#8])-[#7]"),
    ("sulfonamide_B(41)", "c:1:c:c(:c:c:c:1-[#8]-[#1])-[#7](-[#1])-[#16](=[#8])=[#8]"),
    ("ene_five_het_E(44)", "[#7]-[#6]=!@[#6]-2-[#6](=[#8])-c:1:c:c:c:c:c:1-[!#6&!#1]-2"),
    ("thiophene_amino_Aa(45)", "[#7](-[#1])(-[#1])-c:1:c(:c(:c(:s:1)-[!#1])-[!#1])-[#6]=[#8]")
  ]

  (* Brenk (2008) / QED unwanted structural alert SMARTS *)
  val brenkRaw : (string * string) list = [
    ("three_membered_heterocycle", "*1[O,S,N]*1"),
    ("acid_halide", "[S,C](=[O,S])[F,Br,Cl,I]"),
    ("alkyl_halide", "[CX4][Cl,Br,I]"),
    ("sulfonate_ester", "[#6]S(=O)(=O)O[#6]"),
    ("ynone", "[$([CH]),$(CC)]#CC(=O)[#6]"),
    ("propiolate", "[$([CH]),$(CC)]#CC(=O)O[#6]"),
    ("n_hydroxyl_het", "n[OH]"),
    ("ethynyl_sulfone", "[$([CH]),$(CC)]#CS(=O)(=O)[#6]"),
    ("ene_dicarbonyl", "C=C(C=O)C=O"),
    ("halo_pyridine", "n1c([F,Cl,Br,I])cccc1"),
    ("aldehyde", "[CH1](=O)"),
    ("peroxide", "[#8][#8]"),
    ("acyclic_imine", "[C;!R]=[N;!R]"),
    ("acyclic_azo", "[N!R]=[N!R]"),
    ("alpha_dicarbonyl", "[#6](=O)[#6](=O)"),
    ("disulfide", "[#16][#16]"),
    ("hydrazine", "[#7][NH2]"),
    ("acyl_hydrazine", "C(=O)N[NH2]"),
    ("thiocarbonyl", "[#6]=S"),
    ("isolated_alkene_dialkyl", "[$([CH2]),$([CH][CX4]),$(C([CX4])[CX4])]=[$([CH2]),$([CH][CX4]),$(C([CX4])[CX4])]"),
    ("para_quinone", "C1(=[O,N])C=CC(=[O,N])C=C1"),
    ("ortho_quinone", "C1(=[O,N])C(=[O,N])C=CC=C1"),
    ("polycyclic_aromatic_phenanthrene", "[a]21[a][a]3[a]([a][a]1[a][a][a][a]2)[a][a][a][a]3"),
    ("polycyclic_aromatic_anthracene", "[a]31[a]([a]2[a]([a][a]1)[a][a][a][a]2)[a][a][a][a]3"),
    ("polycyclic_aromatic_4ring", "[a]1[a][a]2[a]3[a]([a]1)[A]=[A][A]=[A]3=[A][A]=[A]2"),
    ("aniline", "c1cc([NH2])ccc1"),
    ("heavy_or_unusual_element", "[Hg,Fe,As,Sb,Zn,Se,se,Te,B,Si,Na,Ca,Ge,Ag,Mg,K,Ba,Sr,Be,Ti,Mo,Mn,Ru,Pd,Ni,Cu,Au,Cd,Al,Ga,Sn,Rh,Tl,Bi,Nb,Li,Pb,Hf,Ho]"),
    ("iodine", "I"),
    ("sulfate_anion", "OS(=O)(=O)[O-]"),
    ("nitro", "[N+](=O)[O-]"),
    ("hydroxamic_acid", "C(=O)N[OH]"),
    ("barbiturate", "C1NC(=O)NC(=O)1"),
    ("thiol", "[SH]"),
    ("thiolate", "[S-]"),
    ("trihalo_aryl_123", "c1ccc([Cl,Br,I,F])c([Cl,Br,I,F])c1[Cl,Br,I,F]"),
    ("trihalo_aryl_135", "c1cc([Cl,Br,I,F])cc([Cl,Br,I,F])c1[Cl,Br,I,F]"),
    ("cycloheptane", "[CR1]1[CR1][CR1][CR1][CR1][CR1][CR1]1"),
    ("benzocycloheptane", "[CR1]1[CR1][CR1]cc[CR1][CR1]1"),
    ("cyclooctane", "[CR2]1[CR2][CR2][CR2][CR2][CR2][CR2][CR2]1"),
    ("benzocyclooctane", "[CR2]1[CR2][CR2]cc[CR2][CR2][CR2]1"),
    ("azepane", "[CH2R2]1N[CH2R2][CH2R2][CH2R2][CH2R2][CH2R2]1"),
    ("azocane", "[CH2R2]1N[CH2R2][CH2R2][CH2R2][CH2R2][CH2R2][CH2R2]1"),
    ("alkyne", "C#C"),
    ("crown_ether", "[OR2,NR2]@[CR2]@[CR2]@[OR2,NR2]@[CR2]@[CR2]@[OR2,NR2]"),
    ("n_oxide", "[$([N+R]),$([n+R]),$([N+]=C)][O-]"),
    ("oxime", "[#6]=N[OH]"),
    ("oxime_ester", "[#6]=NOC=O"),
    ("beta_keto_anhydride", "[#6](=O)[CX4,CR0X3,O][#6](=O)"),
    ("coumarin", "c1ccc2c(c1)ccc(=O)o2"),
    ("oxonium_sulfonium", "[O+,o+,S+,s+]"),
    ("isocyanate", "N=C=O"),
    ("n_halo", "[NX3,NX4][F,Cl,Br,I]"),
    ("phenolic_ester", "c1ccccc1OC(=O)[#6]"),
    ("acyclic_diene", "[CR0]=[CR0][CR0]=[CR0]"),
    ("carbo_ion", "[C+,c+,C-,c-]"),
    ("azide", "N=[N+]=[N-]"),
    ("biotin_analogue", "C12C(NC(N1)=O)CSC2"),
    ("catechol_aminophenol", "c1c([OH])c([OH,NH2,NH])ccc1"),
    ("phosphorus", "P"),
    ("hetero_cyanate", "[N,O,S]C#N"),
    ("ketene", "C=C=O"),
    ("silyl_halide", "[Si][F,Cl,Br,I]"),
    ("sulfenic_acid_ester", "[SX2]O"),
    ("triphenyl_methane_silane", "[SiR0,CR0](c1ccccc1)(c2ccccc2)(c3ccccc3)"),
    ("sugar_pyranose_steroid", "O1CCCCC1OC2CCC3CCCCC3C2"),
    ("amidine_guanidine_imine", "N=[CR0][N,n,O,S]"),
    ("benzidine", "[cR2]1[cR2][cR2]([Nv3X3,Nv4X4])[cR2][cR2][cR2]1[cR2]2[cR2][cR2][cR2]([Nv3X3,Nv4X4])[cR2][cR2]2"),
    ("conjugated_nitrile", "C=[C!r]C#N"),
    ("ortho_phenylenediamine", "[cR2]1[cR2]c([N+0X3R0,nX3R0])c([N+0X3R0,nX3R0])[cR2][cR2]1"),
    ("meta_phenylenediamine", "[cR2]1[cR2]c([N+0X3R0,nX3R0])[cR2]c([N+0X3R0,nX3R0])[cR2]1"),
    ("para_phenylenediamine", "[cR2]1[cR2]c([N+0X3R0,nX3R0])[cR2][cR2]c1([N+0X3R0,nX3R0])"),
    ("hydroquinone_aminophenol", "[OH]c1ccc([OH,NH2,NH])cc1"),
    ("phenyl_carbonate", "c1ccccc1OC(=O)O"),
    ("sulfenamide", "[SX2H0][N]"),
    ("benzothiazole_thiol", "c12ccccc1(SC(S)=N2)"),
    ("benzothiazole_thione", "c12ccccc1(SC(=S)N2)"),
    ("acyl_tetrazole", "c1nnnn1C=O"),
    ("thiadiazole_amide", "s1c(S)nnc1NC=O"),
    ("dithiolone", "S1C=CSC1=S"),
    ("acyl_azide_triazole", "C(=O)Onnn"),
    ("triflate", "OS(=O)(=O)C(F)(F)F"),
    ("cyanohydrin", "N#CC[OH]"),
    ("acyl_cyanide", "N#CC(=O)"),
    ("sulfonyl_cyanide", "S(=O)(=O)C#N"),
    ("aminonitrile", "N[CH2]C#N"),
    ("beta_lactam", "C1(=O)NCC1"),
    ("sulfonic_acid", "S(=O)(=O)[O-,OH]"),
    ("n_methyl_halide", "NC[F,Cl,Br,I]"),
    ("acyclic_enol", "C=[C!r]O"),
    ("nitroso", "[NX2+0]=[O+0]"),
    ("peroxide_hydrazine_het", "[OR0,NR0][OR0,NR0]"),
    ("tricarboxylic_acid_ester", "C(=O)O[C,H1].C(=O)O[C,H1].C(=O)O[C,H1]"),
    ("enamine_ynamine", "[CX2R0][NX3R0]"),
    ("stilbene", "c1ccccc1[C;!R]=[C;!R]c2ccccc2"),
    ("aminal_acetal_thioacetal", "[NX3R0,NX4R0,OR0,SX2R0][CX4][NX3R0,NX4R0,OR0,SX2R0]"),
    ("quaternary_ammonium", "[s,S,c,C,n,N,o,O]~[n+,N+](~[s,S,c,C,n,N,o,O])(~[s,S,c,C,n,N,o,O])~[s,S,c,C,n,N,o,O]"),
    ("pyridinium_iminium", "[s,S,c,C,n,N,o,O]~[nX3+,NX3+](~[s,S,c,C,n,N])~[s,S,c,C,n,N]"),
    ("cumulene_azide_diazo", "[*]=[N+]=[*]"),
    ("sulfinic_acid", "[SX3](=O)[O-,OH]"),
    ("diazo_n2", "N#N"),
    ("polyfluoride", "F.F.F.F"),
    ("aliphatic_long_chain", "[R0;D2][R0;D2][R0;D2][R0;D2]"),
    ("imide", "[cR,CR]~C(=O)NC(=O)~[cR,CR]"),
    ("michael_acceptor_enone", "C=!@CC=[O,S]"),
    ("carbonate_ester_anhydride", "[#6,#8,#16][#6](=O)O[#6]"),
    ("aryl_ketone_thioketone", "c[C;R0](=[O,S])[#6]"),
    ("aryl_thioether", "c[SX2][C;!R]"),
    ("allene", "C=C=C"),
    ("halopyrimidine_2", "c1nc([F,Cl,Br,I,S])ncc1"),
    ("halopyrimidine_4", "c1ncnc([F,Cl,Br,I,S])c1"),
    ("halopurine", "c1nc(c2c(n1)nc(n2)[F,Cl,Br,I])"),
    ("tosyl_fluoride", "[#6]S(=O)(=O)c1ccc(cc1)F"),
    ("isotope_15N", "[15N]"),
    ("isotope_13C", "[13C]"),
    ("isotope_18O", "[18O]"),
    ("isotope_34S", "[34S]")
  ]

  val compiledPainsRef : (string * ChemSmarts.pattern) list option ref = ref NONE
  val compiledBrenkRef : (string * ChemSmarts.pattern) list option ref = ref NONE

  fun getPains () : (string * ChemSmarts.pattern) list =
    case !compiledPainsRef of
      SOME ps => ps
    | NONE =>
        let val ps = List.map (fn (name, sm) => (name, ChemSmarts.compile sm)) painsRaw
        in compiledPainsRef := SOME ps; ps
        end

  fun getBrenk () : (string * ChemSmarts.pattern) list =
    case !compiledBrenkRef of
      SOME ps => ps
    | NONE =>
        let val ps = List.map (fn (name, sm) => (name, ChemSmarts.compile sm)) brenkRaw
        in compiledBrenkRef := SOME ps; ps
        end

  fun painsAlerts (mol0 : ChemMol.t) : string list =
    let
      val mol = ensureSanitized mol0
    in
      if ChemMol.atomCount mol = 0 then []
      else
        let
          val molH0 = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} mol
          val molH =
            case ChemMol.ringInfo molH0 of
              SOME _ => molH0
            | NONE => ChemPerceive.sanitize ChemPerceive.defaultOptions molH0
          val hits =
            List.mapPartial (fn (name, pat) =>
              if ChemSmarts.hasMatch (pat, molH) then SOME name else NONE) (getPains ())
        in
          ListSort.sortUnique String.compare hits
        end
    end

  fun brenkAlerts (mol0 : ChemMol.t) : string list =
    let
      val mol = ensureSanitized mol0
    in
      if ChemMol.atomCount mol = 0 then []
      else
        let
          val hits =
            List.mapPartial (fn (name, pat) =>
              if ChemSmarts.hasMatch (pat, mol) then SOME name else NONE) (getBrenk ())
        in
          ListSort.sortUnique String.compare hits
        end
    end

  (* ---- Bickerton et al. (2012) QED ---- *)

  fun adsEval (x : real, {A : real, B : real, C : real, D : real, E : real, F : real, DMAX : real}) : real =
    let
      val arg1 = ~((x - C + D / 2.0) / E)
      val arg2 = ~((x - C - D / 2.0) / F)
      val invExp1 = if arg1 > 500.0 then 0.0 else if arg1 < ~500.0 then 1.0 else 1.0 / (1.0 + Math.exp arg1)
      val invExp2 = if arg2 > 500.0 then 0.0 else if arg2 < ~500.0 then 1.0 else 1.0 / (1.0 + Math.exp arg2)
      val dx = A + B * invExp1 * (1.0 - invExp2)
      val q = dx / DMAX
    in
      if Real.isFinite q then Real.max (0.0, Real.min (1.0, q)) else 0.0
    end

  val adsMW     = {A = 2.817065973, B = 392.5754953, C = 290.7489764, D = 2.419764353, E = 49.22325677, F = 65.37051707, DMAX = 104.9805561}
  val adsALOGP  = {A = 3.172690585, B = 137.8624751, C = 2.534937431, D = 4.581497897, E = 0.822739154, F = 0.576295591, DMAX = 131.3186604}
  val adsHBA    = {A = 2.948620388, B = 160.4605972, C = 3.615294657, D = 4.435986202, E = 0.290141953, F = 1.300669958, DMAX = 148.7763046}
  val adsHBD    = {A = 1.618662227, B = 1010.051101, C = 0.985094388, D = 0.000000001, E = 0.713820843, F = 0.920922555, DMAX = 258.1632616}
  val adsPSA    = {A = 1.876861559, B = 125.2232657, C = 62.90773554, D = 87.83366614, E = 12.01999824, F = 28.51324732, DMAX = 104.5686167}
  val adsROTB   = {A = 0.010000000, B = 272.4121427, C = 2.558379970, D = 1.565547684, E = 1.271567166, F = 2.758063707, DMAX = 105.4420403}
  val adsAROM   = {A = 3.217788970, B = 957.7374108, C = 2.274627939, D = 0.000000001, E = 1.317690384, F = 0.375760881, DMAX = 312.3372610}
  val adsALERTS = {A = 0.010000000, B = 1199.094025, C = ~0.09002883, D = 0.000000001, E = 0.185904477, F = 0.875193782, DMAX = 417.7253140}

  fun qed (mol0 : ChemMol.t) : real =
    let
      val mol = ensureSanitized mol0
    in
      if ChemMol.atomCount mol = 0 then 0.0
      else
        let
          val mw = molWt mol
          val {logP, ...} = crippenLogPAndMR mol
          val haCount =
            let
              val pats = getHbaPats ()
            in
              List.foldl (fn (p, acc) =>
                acc + List.length (ChemSmarts.matches (p, mol))) 0 pats
            end
          val hdCount = hbd mol
          val psaVal = tpsa {includeSandP = false} mol
          val rotbVal = rotatableBonds mol
          val aromVal = aromaticRings mol
          val alertsVal =
            List.foldl (fn ((_, pat), acc) =>
              if ChemSmarts.hasMatch (pat, mol) then acc + 1 else acc) 0 (getBrenk ())

          val terms = [
            (0.66, adsEval (mw, adsMW)),
            (0.46, adsEval (logP, adsALOGP)),
            (0.05, adsEval (Real.fromInt haCount, adsHBA)),
            (0.61, adsEval (Real.fromInt hdCount, adsHBD)),
            (0.06, adsEval (psaVal, adsPSA)),
            (0.65, adsEval (Real.fromInt rotbVal, adsROTB)),
            (0.48, adsEval (Real.fromInt aromVal, adsAROM)),
            (0.95, adsEval (Real.fromInt alertsVal, adsALERTS))
          ]
          val wSum = List.foldl (fn ((w, _), acc) => acc + w) 0.0 terms
          val logSum =
            List.foldl (fn ((w, d), acc) =>
              acc + w * Math.ln (Real.max (1.0e~15, d))) 0.0 terms
        in
          Real.max (0.0, Real.min (1.0, Math.exp (logSum / wSum)))
        end
    end

  (* ---- Topological Indices ---- *)

  val maxApspAtoms : int = 4096

  fun wienerIndex (mol0 : ChemMol.t) : IntInf.int =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
    in
      if n <= 1 then IntInf.fromInt 0
      else
        let
          val adj = Vector.tabulate (n, fn u => List.map #1 (ChemMol.neighbors (mol, u)))
          val dist = Array.array (n, ~1)
          val q = Array.array (n, 0)
          fun bfsFrom (src : int, acc : IntInf.int) : IntInf.int =
            let
              fun clear i =
                if i >= n then ()
                else (Array.update (dist, i, ~1); clear (i + 1))
              val () = clear 0
              val () = Array.update (dist, src, 0)
              val () = Array.update (q, 0, src)
              fun loop (head, tail, sumAcc : IntInf.int) =
                if head >= tail then sumAcc
                else
                  let
                    val u = Array.sub (q, head)
                    val du = Array.sub (dist, u)
                    val tailRef = ref tail
                    val sumRef = ref sumAcc
                    val () =
                      List.app (fn v =>
                        if Array.sub (dist, v) < 0 then
                          let val dv = du + 1
                          in
                            Array.update (dist, v, dv);
                            Array.update (q, !tailRef, v);
                            tailRef := !tailRef + 1;
                            if v > src then sumRef := IntInf.+ (!sumRef, IntInf.fromInt dv)
                            else ()
                          end
                        else ()) (Vector.sub (adj, u))
                  in
                    loop (head + 1, !tailRef, !sumRef)
                  end
            in
              loop (0, 1, acc)
            end
          fun loopSrc (s, acc) =
            if s >= n then acc
            else loopSrc (s + 1, bfsFrom (s, acc))
        in
          loopSrc (0, IntInf.fromInt 0)
        end
    end

  fun balabanEdgeWeight (bd : ChemMol.bond) : real =
    if #aromatic bd then 2.0 / 3.0
    else
      case #order bd of
        ChemMol.Single => 1.0
      | ChemMol.Double => 0.5
      | ChemMol.Triple => 1.0 / 3.0
      | ChemMol.Quadruple => 0.25
      | ChemMol.Aromatic => 2.0 / 3.0
      | _ => 1.0

  fun balabanJ (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
      val q = ChemMol.bondCount mol
    in
      if n <= 1 orelse q = 0 then 0.0
      else if n > maxApspAtoms then
        ChemError.fail (ChemError.LimitExceeded, "DESC-APSP-LIMIT",
          "balabanJ heavy-atom count " ^ Int.toString n ^ " exceeds limit " ^ Int.toString maxApspAtoms)
      else
        let
          val edges =
            List.tabulate (q, fn b =>
              let val bd = ChemMol.bond (mol, b)
              in {src = #src bd, dst = #dst bd, weight = balabanEdgeWeight bd, directed = false}
              end)
          val csr = GraphCsr.fromEdges {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = edges
          }
          val apsp = GraphPath.floydWarshall (GraphCsr.fullView csr)

          (* Count connected components *)
          val comps =
            let
              val vis = Array.array (n, false)
              fun dfs u =
                if Array.sub (vis, u) then ()
                else
                  (Array.update (vis, u, true);
                   List.app (fn (v, _) => dfs v) (ChemMol.neighbors (mol, u)))
              fun lp (u, c) =
                if u >= n then c
                else if Array.sub (vis, u) then lp (u + 1, c)
                else (dfs u; lp (u + 1, c + 1))
            in
              lp (0, 0)
            end
          val mu = q - n + comps
        in
          if mu + 1 <= 0 then 0.0
          else
            let
              val s = Vector.tabulate (n, fn i =>
                let
                  fun sumJ (j, acc) =
                    if j >= n then acc
                    else
                      let val d = GraphPath.apspDist (apsp, i, j)
                      in sumJ (j + 1, if Real.isFinite d then acc + d else acc)
                      end
                in
                  sumJ (0, 0.0)
                end)
              fun sumBonds (b, acc) =
                if b >= q then acc
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val su = Vector.sub (s, #src bd)
                    val sv = Vector.sub (s, #dst bd)
                  in
                    if su > 0.0 andalso sv > 0.0 then
                      sumBonds (b + 1, acc + 1.0 / Math.sqrt (su * sv))
                    else sumBonds (b + 1, acc)
                  end
              val sumInv = sumBonds (0, 0.0)
            in
              (Real.fromInt q / Real.fromInt (mu + 1)) * sumInv
            end
        end
    end

  fun bertzCT (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
    in
      if n < 2 then 0.0
      else if n > maxApspAtoms then
        ChemError.fail (ChemError.LimitExceeded, "DESC-APSP-LIMIT",
          "bertzCT heavy-atom count " ^ Int.toString n ^ " exceeds limit " ^ Int.toString maxApspAtoms)
      else
        let
          val q = ChemMol.bondCount mol
          val edges =
            List.tabulate (q, fn b =>
              let val bd = ChemMol.bond (mol, b)
              in {src = #src bd, dst = #dst bd, weight = balabanEdgeWeight bd, directed = false}
              end)
          val csr = GraphCsr.fromEdges {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = edges
          }
          val apsp = GraphPath.floydWarshall (GraphCsr.fullView csr)

          fun cmpIntList ([], []) = EQUAL
            | cmpIntList ([], _) = LESS
            | cmpIntList (_, []) = GREATER
            | cmpIntList (x :: xs, y :: ys) =
                case Int.compare (x, y) of
                  EQUAL => cmpIntList (xs, ys)
                | ord => ord

          val distSigs =
            Vector.tabulate (n, fn i =>
              ListSort.sort Int.compare
                (List.tabulate (n, fn j =>
                  let val d = GraphPath.apspDist (apsp, i, j)
                  in if Real.isFinite d then Real.round (d * 10000.0) else 1000000000
                  end)))
          val uniqueSigs =
            ListSort.sortUnique cmpIntList (Vector.foldr op:: [] distSigs)
          fun sigIdx (s : int list, idx : int, []) = idx
            | sigIdx (s, idx, x :: xs) =
                if cmpIntList (s, x) = EQUAL then idx
                else sigIdx (s, idx + 1, xs)
          val symClasses =
            Vector.tabulate (n, fn i => sigIdx (Vector.sub (distSigs, i), 1, uniqueSigs))

          val ln2 = Math.ln 2.0
          fun log2 x = Math.ln x / ln2

          fun infoEntropy (xs : real list) : real =
            let
              val tot = List.foldl op+ 0.0 xs
            in
              if tot <= 0.0 then 0.0
              else
                List.foldl (fn (x, acc) =>
                  if x <= 0.0 then acc
                  else
                    let val p = x / tot
                    in acc - p * log2 p
                    end) 0.0 xs
            end

          (* Heteroatom / atomic-number distribution *)
          val zMap =
            let
              fun lp (a, mp) =
                if a >= n then mp
                else
                  let
                    val z = #atomicNum (ChemMol.atom (mol, a))
                    val prev = case IntMap.find (mp, z) of SOME k => k | NONE => 0
                  in
                    lp (a + 1, IntMap.insert (mp, z, prev + 1))
                  end
            in
              lp (0, IntMap.empty)
            end
          val zCounts = List.map (fn (_, c) => Real.fromInt c) (IntMap.toList zMap)
          val atomTypeIE = Real.fromInt n * infoEntropy zCounts

          fun bondOrdReal (bd : ChemMol.bond) : real =
            if #aromatic bd then 1.5
            else
              case #order bd of
                ChemMol.Single => 1.0
              | ChemMol.Double => 2.0
              | ChemMol.Triple => 3.0
              | ChemMol.Quadruple => 4.0
              | ChemMol.Aromatic => 1.5
              | _ => 1.0

          fun cmpKey ([], []) = EQUAL
            | cmpKey ([], _) = LESS
            | cmpKey (_, []) = GREATER
            | cmpKey (x :: xs, y :: ys) =
                case Int.compare (x, y) of
                  EQUAL => cmpKey (xs, ys)
                | ord => ord

          val connPairs = ref ([] : (int list * real) list)
          fun collectA a =
            if a >= n then ()
            else
              let
                val ca = Vector.sub (symClasses, a)
                val nbrs = Vector.fromList (ChemMol.neighbors (mol, a))
                val deg = Vector.length nbrs
                fun loopI i =
                  if i >= deg then ()
                  else
                    let
                      val (ni, bi) = Vector.sub (nbrs, i)
                      val cni = Vector.sub (symClasses, ni)
                      val boi = bondOrdReal (ChemMol.bond (mol, bi))
                      val () =
                        if boi > 1.0 andalso ni > a then
                          let
                            val cnt = boi * (boi - 1.0) / 2.0
                            val key = [Int.min (ca, cni), Int.max (ca, cni)]
                          in
                            connPairs := (key, cnt) :: !connPairs
                          end
                        else ()
                      fun loopJ j =
                        if j >= deg then ()
                        else
                          let
                            val (nj, bj) = Vector.sub (nbrs, j)
                            val cnj = Vector.sub (symClasses, nj)
                            val boj = bondOrdReal (ChemMol.bond (mol, bj))
                            val cnt = boi * boj
                            val key = [Int.min (cni, cnj), ca, Int.max (cni, cnj)]
                          in
                            connPairs := (key, cnt) :: !connPairs;
                            loopJ (j + 1)
                          end
                    in
                      loopJ (i + 1);
                      loopI (i + 1)
                    end
              in
                loopI 0;
                collectA (a + 1)
              end
          val () = collectA 0

          val connList =
            case !connPairs of
              [] => [1.0]
            | raw =>
                let
                  val sorted = ListSort.sort (fn ((k1, _), (k2, _)) => cmpKey (k1, k2)) raw
                  fun agg ([], acc) = acc
                    | agg ((k, v) :: rest, []) = agg (rest, [(k, v)])
                    | agg ((k, v) :: rest, (pk, pv) :: accRest) =
                        if cmpKey (k, pk) = EQUAL then agg (rest, (pk, pv + v) :: accRest)
                        else agg (rest, (k, v) :: (pk, pv) :: accRest)
                in
                  List.map #2 (agg (sorted, []))
                end
          val totConn = List.foldl op+ 0.0 connList
          val connIE =
            if totConn <= 0.0 then 0.0
            else totConn * (infoEntropy connList + log2 totConn)
        in
          atomTypeIE + connIE
        end
    end

  fun zagrebM1 (mol0 : ChemMol.t) : int =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else
          let val d = ChemMol.degree (mol, a)
          in loop (a + 1, acc + d * d)
          end
    in
      loop (0, 0)
    end

  fun zagrebM2 (mol0 : ChemMol.t) : int =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val m = ChemMol.bondCount mol
      fun loop (b, acc) =
        if b >= m then acc
        else
          let
            val bd = ChemMol.bond (mol, b)
            val du = ChemMol.degree (mol, #src bd)
            val dv = ChemMol.degree (mol, #dst bd)
          in
            loop (b + 1, acc + du * dv)
          end
    in
      loop (0, 0)
    end

  fun hallKierAlphaAtom (at : ChemMol.atom) : real =
    let
      val z = #atomicNum at
      val hyb = #hybridization at
    in
      case z of
        6 =>
          (case hyb of
             ChemMol.Sp3 => 0.0
           | ChemMol.Sp2 => ~0.13
           | ChemMol.Sp => ~0.22
           | _ => 0.0)
      | 7 =>
          (case hyb of
             ChemMol.Sp3 => ~0.04
           | ChemMol.Sp2 => ~0.20
           | ChemMol.Sp => ~0.29
           | _ => ~0.04)
      | 8 =>
          (case hyb of
             ChemMol.Sp3 => ~0.04
           | ChemMol.Sp2 => ~0.20
           | _ => ~0.04)
      | 9 => ~0.07
      | 15 =>
          (case hyb of
             ChemMol.Sp2 => 0.38
           | _ => 0.53)
      | 16 =>
          (case hyb of
             ChemMol.Sp2 => 0.22
           | _ => 0.35)
      | 17 => 0.29
      | 35 => 0.48
      | 53 => 0.73
      | 14 => 0.57
      | 5 => ~0.11
      | _ => ChemElement.covalentRadius z / 0.77 - 1.0
    end

  fun totalAlpha (mol : ChemMol.t) : real =
    let
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else loop (a + 1, acc + hallKierAlphaAtom (ChemMol.atom (mol, a)))
    in
      loop (0, 0.0)
    end

  fun countPaths2 (mol : ChemMol.t) : int =
    let
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else
          let val d = ChemMol.degree (mol, a)
          in loop (a + 1, acc + (d * (d - 1)) div 2)
          end
    in
      loop (0, 0)
    end

  fun countPaths3 (mol : ChemMol.t) : int =
    let
      val m = ChemMol.bondCount mol
      fun countCommon (u, v) =
        let
          val nu = ChemMol.neighbors (mol, u)
          val nv = ChemMol.neighbors (mol, v)
        in
          List.foldl (fn ((w, _), c) =>
            if w <> v andalso List.exists (fn (x, _) => x = w) nv then c + 1
            else c) 0 nu
        end
      fun loop (b, acc, commonSum) =
        if b >= m then acc - (2 * commonSum) div 3
        else
          let
            val bd = ChemMol.bond (mol, b)
            val u = #src bd
            val v = #dst bd
            val du = ChemMol.degree (mol, u) - 1
            val dv = ChemMol.degree (mol, v) - 1
            val common = if du > 0 andalso dv > 0 then countCommon (u, v) else 0
          in
            loop (b + 1, acc + du * dv, commonSum + common)
          end
    in
      loop (0, 0, 0)
    end

  fun kappa1 (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
    in
      if n <= 1 then 0.0
      else
        let
          val p1 = Real.fromInt (ChemMol.bondCount mol)
          val alpha = totalAlpha mol
          val a = Real.fromInt n + alpha
          val denom = p1 + alpha
        in
          if Real.abs denom <= 1.0e~12 then 0.0
          else (a * (a - 1.0) * (a - 1.0)) / (denom * denom)
        end
    end

  fun kappa2 (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
    in
      if n <= 2 then 0.0
      else
        let
          val p2 = Real.fromInt (countPaths2 mol)
          val alpha = totalAlpha mol
          val a = Real.fromInt n + alpha
          val denom = p2 + alpha
        in
          if Real.abs denom <= 1.0e~12 then 0.0
          else ((a - 1.0) * (a - 2.0) * (a - 2.0)) / (denom * denom)
        end
    end

  fun kappa3 (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
    in
      if n <= 2 then 0.0
      else
        let
          val p3 = Real.fromInt (countPaths3 mol)
          val alpha = totalAlpha mol
          val a = Real.fromInt n + alpha
          val denom = p3 + alpha
        in
          if Real.abs denom <= 1.0e~12 then 0.0
          else if n mod 2 = 1 then
            ((a - 1.0) * (a - 3.0) * (a - 3.0)) / (denom * denom)
          else
            ((a - 2.0) * (a - 3.0) * (a - 3.0)) / (denom * denom)
        end
    end

  fun valenceElectrons (z : int) : int =
    case z of
      1 => 1 | 2 => 2
    | 3 => 1 | 4 => 2 | 5 => 3 | 6 => 4 | 7 => 5 | 8 => 6 | 9 => 7 | 10 => 8
    | 11 => 1 | 12 => 2 | 13 => 3 | 14 => 4 | 15 => 5 | 16 => 6 | 17 => 7 | 18 => 8
    | 19 => 1 | 20 => 2 | 31 => 3 | 32 => 4 | 33 => 5 | 34 => 6 | 35 => 7 | 36 => 8
    | 37 => 1 | 38 => 2 | 49 => 3 | 50 => 4 | 51 => 5 | 52 => 6 | 53 => 7 | 54 => 8
    | 55 => 1 | 56 => 2 | 81 => 3 | 82 => 4 | 83 => 5 | 84 => 6 | 85 => 7 | 86 => 8
    | _ =>
        (case #group (ChemElement.get z) of
           SOME g => if g > 10 then g - 10 else g
         | NONE => 0)

  fun deltaValence (mol : ChemMol.t, a : int) : real =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val zv = valenceElectrons z
      val h = ChemMol.totalHydrogens (mol, a)
      val num = Real.fromInt (zv - h)
      val den = Real.fromInt (z - zv - 1)
    in
      if z <= 1 then 0.0
      else if den <= 0.0 then Real.max (0.0, num)
      else Real.max (0.0, num / den)
    end

  fun chi0v (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else
          let val dv = deltaValence (mol, a)
          in
            if dv > 0.0 then loop (a + 1, acc + 1.0 / Math.sqrt dv)
            else loop (a + 1, acc)
          end
    in
      loop (0, 0.0)
    end

  fun chi1v (mol0 : ChemMol.t) : real =
    let
      val mol = heavyDepletedMol (ensureSanitized mol0)
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val dvs = Vector.tabulate (n, fn a => deltaValence (mol, a))
      fun loop (b, acc) =
        if b >= m then acc
        else
          let
            val bd = ChemMol.bond (mol, b)
            val du = Vector.sub (dvs, #src bd)
            val dv = Vector.sub (dvs, #dst bd)
          in
            if du > 0.0 andalso dv > 0.0 then
              loop (b + 1, acc + 1.0 / Math.sqrt (du * dv))
            else loop (b + 1, acc)
          end
    in
      loop (0, 0.0)
    end

  (* ---- Marsili-Gasteiger PEOE Partial Charges ---- *)

  fun gasteigerParams (mol : ChemMol.t, a : int) : real * real * real * real =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val hyb = #hybridization at
      fun std (aa, bb, cc) = (aa, bb, cc, aa + bb + cc)
    in
      case z of
        1 => (7.17, 6.24, ~0.56, 20.02)
      | 6 =>
          (case hyb of
             ChemMol.Sp3 => std (7.98, 9.18, 1.88)
           | ChemMol.Sp2 => std (8.79, 9.32, 1.51)
           | ChemMol.Sp => std (10.39, 9.45, 0.73)
           | _ => std (7.98, 9.18, 1.88))
      | 7 =>
          (case hyb of
             ChemMol.Sp3 => std (11.54, 10.82, 1.36)
           | ChemMol.Sp2 => std (12.87, 11.15, 0.85)
           | ChemMol.Sp => std (15.68, 11.70, ~0.27)
           | _ => std (11.54, 10.82, 1.36))
      | 8 =>
          (case hyb of
             ChemMol.Sp3 => std (14.18, 12.92, 1.39)
           | ChemMol.Sp2 => std (17.07, 13.79, 0.47)
           | _ => std (14.18, 12.92, 1.39))
      | 9 => std (14.66, 13.85, 2.31)
      | 17 => std (11.00, 9.69, 1.35)
      | 35 => std (10.08, 8.47, 1.16)
      | 53 => std (9.90, 7.96, 0.96)
      | 16 =>
          (case hyb of
             ChemMol.Sp2 => std (10.88, 9.49, 1.33)
           | _ => std (10.14, 9.13, 1.38))
      | 15 => std (8.90, 8.24, 0.96)
      | 14 => std (7.30, 6.56, 0.65)
      | 5 => std (5.98, 6.82, 1.60)
      | _ =>
          let
            val en =
              case ChemElement.electronegativity z of
                SOME e => e
              | NONE => 2.0
          in
            std (en * 3.0, 8.0, 1.0)
          end
    end

  fun gasteigerCharges {nIter : int} (mol0 : ChemMol.t) : real vector =
    let
      val () =
        if nIter < 0 then
          ChemError.fail (ChemError.Format, "DESC-GASTEIGER-ITER",
            "Gasteiger nIter must be >= 0")
        else ()
      val mol = ensureSanitized mol0
      val origN = ChemMol.atomCount mol
    in
      if origN = 0 then Vector.fromList []
      else
        let
          val molH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} mol
          val n = ChemMol.atomCount molH
          val m = ChemMol.bondCount molH
          val params = Vector.tabulate (n, fn a => gasteigerParams (molH, a))
          val qArr = Array.tabulate (n, fn a =>
            Real.fromInt (#formalCharge (ChemMol.atom (molH, a))))
          val chiArr = Array.array (n, 0.0)
          val dqArr = Array.array (n, 0.0)

          fun step (iter : int, damp : real) : unit =
            if iter >= nIter orelse damp <= 1.0e~15 then ()
            else
              let
                val damp' = damp * 0.5
                fun compChi a =
                  if a >= n then ()
                  else
                    let
                      val (aa, bb, cc, _) = Vector.sub (params, a)
                      val q = Array.sub (qArr, a)
                    in
                      Array.update (chiArr, a, aa + bb * q + cc * q * q);
                      Array.update (dqArr, a, 0.0);
                      compChi (a + 1)
                    end
                val () = compChi 0

                fun transfer b =
                  if b >= m then ()
                  else
                    let
                      val bd = ChemMol.bond (molH, b)
                    in
                      if #order bd = ChemMol.Hydrogen then transfer (b + 1)
                      else
                        let
                          val u = #src bd
                          val v = #dst bd
                          val cu = Array.sub (chiArr, u)
                          val cv = Array.sub (chiArr, v)
                        in
                          if cu < cv then
                            let
                              val (_, _, _, dxu) = Vector.sub (params, u)
                              val d = if dxu > 1.0e~12 then ((cv - cu) / dxu) * damp' else 0.0
                            in
                              if Real.isFinite d then
                                (Array.update (dqArr, u, Array.sub (dqArr, u) + d);
                                 Array.update (dqArr, v, Array.sub (dqArr, v) - d))
                              else ()
                            end
                          else if cv < cu then
                            let
                              val (_, _, _, dxv) = Vector.sub (params, v)
                              val d = if dxv > 1.0e~12 then ((cu - cv) / dxv) * damp' else 0.0
                            in
                              if Real.isFinite d then
                                (Array.update (dqArr, v, Array.sub (dqArr, v) + d);
                                 Array.update (dqArr, u, Array.sub (dqArr, u) - d))
                              else ()
                            end
                          else ();
                          transfer (b + 1)
                        end
                    end
                val () = transfer 0

                fun applyDq a =
                  if a >= n then ()
                  else
                    (Array.update (qArr, a, Array.sub (qArr, a) + Array.sub (dqArr, a));
                     applyDq (a + 1))
                val () = applyDq 0
              in
                step (iter + 1, damp')
              end
          val () = step (0, 1.0)
        in
          Vector.tabulate (origN, fn a => Array.sub (qArr, a))
        end
    end

  (* ---- 3D Descriptors: Principal Moments of Inertia & Shrake-Rupley SASA ---- *)

  fun getConformerCoords (mol : ChemMol.t, confId : int) : Geom3d.point3 vector =
    case List.find (fn c => #id c = confId) (ChemMol.conformers mol) of
      SOME conf =>
        let
          val coords = #coords conf
        in
          if Vector.length coords <> ChemMol.atomCount mol then
            ChemError.fail (ChemError.Format, "DESC-CONF-LEN",
              "conformer coordinate count does not match atomCount")
          else
            (Vector.appi (fn (i, p) =>
               if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p) then ()
               else ChemError.fail (ChemError.Format, "DESC-CONF-NONFINITE",
                 "non-finite 3D coordinate at atom " ^ Int.toString i)) coords;
             coords)
        end
    | NONE =>
        ChemError.fail (ChemError.Format, "DESC-CONF-MISSING",
          "conformer id " ^ Int.toString confId ^ " not found")

  fun pmi (mol0 : ChemMol.t) (confId : int)
      : {pmi1 : real, pmi2 : real, pmi3 : real, npr1 : real, npr2 : real} =
    let
      val mol = ensureSanitized mol0
      val coords = getConformerCoords (mol, confId)
      val n = ChemMol.atomCount mol
    in
      if n = 0 then {pmi1 = 0.0, pmi2 = 0.0, pmi3 = 0.0, npr1 = 0.0, npr2 = 0.0}
      else
        let
          val masses = Vector.tabulate (n, fn a =>
            let val at = ChemMol.atom (mol, a)
            in
              case #isotope at of
                SOME iso =>
                  (case ChemElement.isotopeMass (#atomicNum at, iso) of
                     SOME m => m
                   | NONE => ChemElement.atomicWeight (#atomicNum at))
              | NONE => ChemElement.atomicWeight (#atomicNum at)
            end)
          fun comLoop (a, mSum, sx, sy, sz) =
            if a >= n then (mSum, sx, sy, sz)
            else
              let
                val m = Vector.sub (masses, a)
                val p = Vector.sub (coords, a)
              in
                comLoop (a + 1, mSum + m, sx + m * #x p, sy + m * #y p, sz + m * #z p)
              end
          val (mTot, sx, sy, sz) = comLoop (0, 0.0, 0.0, 0.0, 0.0)
          val (cx, cy, cz) =
            if mTot > 0.0 andalso Real.isFinite sx andalso Real.isFinite sy andalso Real.isFinite sz then
              (sx / mTot, sy / mTot, sz / mTot)
            else (0.0, 0.0, 0.0)

          fun maxCoordLoop (a, mx) =
            if a >= n then mx
            else
              let
                val p = Vector.sub (coords, a)
                val ax = Real.abs (#x p - cx)
                val ay = Real.abs (#y p - cy)
                val az = Real.abs (#z p - cz)
              in
                maxCoordLoop (a + 1, Real.max (mx, Real.max (ax, Real.max (ay, az))))
              end
          val coordScale = maxCoordLoop (0, 0.0)
          val () =
            if not (Real.isFinite coordScale) then
              ChemError.fail (ChemError.Format, "DESC-PMI-OVERFLOW",
                "coordinates overflowed during PMI calculation")
            else ()
          val invScale = if coordScale > 1.0 then 1.0 / coordScale else 1.0
          val eigScale = if coordScale > 1.0 then coordScale * coordScale else 1.0

          fun tensorLoop (a, ixx, iyy, izz, ixy, ixz, iyz) =
            if a >= n then (ixx, iyy, izz, ixy, ixz, iyz)
            else
              let
                val m = Vector.sub (masses, a)
                val p = Vector.sub (coords, a)
                val x = (#x p - cx) * invScale
                val y = (#y p - cy) * invScale
                val z = (#z p - cz) * invScale
              in
                tensorLoop (a + 1,
                  ixx + m * (y * y + z * z),
                  iyy + m * (x * x + z * z),
                  izz + m * (x * x + y * y),
                  ixy - m * x * y,
                  ixz - m * x * z,
                  iyz - m * y * z)
              end
          val (ixx, iyy, izz, ixy, ixz, iyz) = tensorLoop (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
          val {values = (v0, v1, v2), ...} =
            Geom3d.symEigen3x3 ((ixx, ixy, ixz), (ixy, iyy, iyz), (ixz, iyz, izz))
            handle Domain =>
              ChemError.fail (ChemError.Format, "DESC-PMI-OVERFLOW",
                "inertia tensor overflowed during PMI calculation")
          val s0 = Real.max (0.0, v0)
          val s1 = Real.max (0.0, v1)
          val s2 = Real.max (0.0, v2)
          val p1 = s0 * eigScale
          val p2 = s1 * eigScale
          val p3 = s2 * eigScale
          val r1 = if s2 > 1.0e~12 then s0 / s2 else 0.0
          val r2 = if s2 > 1.0e~12 then s1 / s2 else 0.0
        in
          {pmi1 = p1, pmi2 = p2, pmi3 = p3, npr1 = r1, npr2 = r2}
        end
    end

  val maxSasaSpherePoints : int = 1000000

  fun sasa {probeRadius : real, nSpherePoints : int} (mol0 : ChemMol.t) (confId : int)
      : {total : real, perAtom : real vector} =
    let
      val () =
        if not (Real.isFinite probeRadius) orelse probeRadius < 0.0 orelse probeRadius > 1.0e6 then
          ChemError.fail (ChemError.Format, "DESC-SASA-PROBE",
            "SASA probeRadius must be finite and in [0.0, 1.0e6]")
        else if nSpherePoints < 1 then
          ChemError.fail (ChemError.Format, "DESC-SASA-PTS",
            "SASA nSpherePoints must be >= 1")
        else if nSpherePoints > maxSasaSpherePoints then
          ChemError.fail (ChemError.LimitExceeded, "DESC-SASA-LIMIT",
            "SASA nSpherePoints " ^ Int.toString nSpherePoints
            ^ " exceeds limit " ^ Int.toString maxSasaSpherePoints)
        else ()
      val mol = ensureSanitized mol0
      val coords = getConformerCoords (mol, confId)
      val n = ChemMol.atomCount mol
    in
      if n = 0 then {total = 0.0, perAtom = Vector.fromList []}
      else
        let
          val fourPi = 4.0 * Math.pi
          val goldenAngle = Math.pi * (3.0 - Math.sqrt 5.0)
          val nReal = Real.fromInt nSpherePoints
          val spherePts =
            Vector.tabulate (nSpherePoints, fn k =>
              let
                val z = 1.0 - (2.0 * Real.fromInt k + 1.0) / nReal
                val r = Math.sqrt (Real.max (0.0, 1.0 - z * z))
                val phi = Real.fromInt k * goldenAngle
              in
                (r * Math.cos phi, r * Math.sin phi, z)
              end)

          val radii = Vector.tabulate (n, fn a =>
            ChemElement.vdwRadius (#atomicNum (ChemMol.atom (mol, a))) + probeRadius)
          val radiiSq = Vector.tabulate (n, fn a =>
            let val r = Vector.sub (radii, a)
            in r * r
            end)
          val maxR =
            let
              fun lp (a, mx) =
                if a >= n then mx
                else lp (a + 1, Real.max (mx, Vector.sub (radii, a)))
            in
              Real.max (1.0, lp (0, 0.0))
            end

          val tagged = Vector.tabulate (n, fn a => (a, Vector.sub (coords, a)))
          val grid =
            Geom3dSpatial.buildCellGrid (2.0 * maxR) tagged
            handle Domain =>
              ChemError.fail (ChemError.Format, "DESC-SASA-COORDS",
                "coordinates out of valid spatial range for SASA")

          val perAtom =
            Vector.tabulate (n, fn i =>
              let
                val pi = Vector.sub (coords, i)
                val ri = Vector.sub (radii, i)
                val candRaw = Geom3dSpatial.queryRadius (grid, pi, ri + maxR)
                val nbrSpheres =
                  List.mapPartial (fn (j, _) =>
                    if j = i then NONE
                    else
                      let
                        val pj = Vector.sub (coords, j)
                        val rj = Vector.sub (radii, j)
                        val d = Geom3d.dist3 (pi, pj)
                      in
                        if d < ri + rj then SOME (pj, Vector.sub (radiiSq, j))
                        else NONE
                      end) candRaw

                fun isExposed (ux, uy, uz) =
                  let
                    val sx = #x pi + ri * ux
                    val sy = #y pi + ri * uy
                    val sz = #z pi + ri * uz
                    fun check [] = true
                      | check ((pj, rjSq) :: rest) =
                          let
                            val dx = sx - #x pj
                            val dy = sy - #y pj
                            val dz = sz - #z pj
                          in
                            if dx * dx + dy * dy + dz * dz < rjSq then false
                            else check rest
                          end
                  in
                    check nbrSpheres
                  end

                fun countExposed (k, acc) =
                  if k >= nSpherePoints then acc
                  else
                    let val u = Vector.sub (spherePts, k)
                    in countExposed (k + 1, if isExposed u then acc + 1 else acc)
                    end
                val exposed = countExposed (0, 0)
              in
                fourPi * ri * ri * (Real.fromInt exposed / nReal)
              end)
          val total = Vector.foldl op+ 0.0 perAtom
        in
          {total = total, perAtom = perAtom}
        end
    end
end
