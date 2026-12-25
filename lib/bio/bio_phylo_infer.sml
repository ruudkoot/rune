(* Pure-SML evolutionary substitution models and phylogenetic inference:
   pairwise evolutionary distances (p, JC69, K80, F81, F84, TN93, LogDet,
   Poisson, JTT, WAG), UPGMA, NJ, BioNJ, Fitch & Sankoff Maximum Parsimony,
   Felsenstein pruning ML (JC69, K80, F81, HKY85, GTR + Yang discrete Gamma +
   Invariant sites + NNI/SPR + AIC/BIC), and nonparametric bootstrap. *)

(* Implements: BIO_PHYLO_INFER *)
structure BioPhyloInfer :> BIO_PHYLO_INFER =
struct
  (* ---- Types ---- *)

  datatype dist_model =
      PDistance
    | Jc69
    | K80
    | F81
    | F84
    | Tn93
    | LogDet
    | Poisson
    | Jtt
    | Wag

  datatype ml_model =
      MlJc69
    | MlK80 of {kappa : real}
    | MlF81 of {freqs : real * real * real * real}
    | MlHky85 of {kappa : real, freqs : real * real * real * real}
    | MlGtr of {
        rates : {ac : real, ag : real, at : real, cg : real, ct : real, gt : real},
        freqs : real * real * real * real
      }

  type rate_model = {
    gammaCategories : int,
    alpha : real,
    propInvariant : real
  }

  datatype search_mode =
      FixedTopology
    | SearchNni
    | SearchSpr

  type dist_matrix = {
    labels : string vector,
    matrix : Tensor.f64
  }

  type ml_result = {
    tree : BioPhylo.tree,
    logLikelihood : real,
    aic : real,
    bic : real,
    model : ml_model,
    rates : rate_model,
    nniMoves : int,
    sprMoves : int
  }

  (* ---- Error Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | TensorError.TensorError {message, ...} => failBio (BioError.InvalidArgument, "TENSOR_ERROR", message)
    | StatsError.Error {message, ...} => failBio (BioError.InvalidArgument, "DIST_DOMAIN_ERROR", message)
    | MathError.Error {msg, ...} => failBio (BioError.InvalidArgument, "OPTIMIZATION_ERROR", msg)
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioPhyloInfer")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation size exceeded in BioPhyloInfer")
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioPhyloInfer")
    | _ => failBio (BioError.InvalidArgument, "INFER_ERROR", exnMessage exn)

  (* ---- 1D Brent Minimization (Brent 1973, Chapter 5) ---- *)

  fun brentMinimize {f : real -> real, a : real, b : real, tol : real, maxIter : int} : real * real =
    let
      val cgold = 0.3819660112501051 (* (3 - sqrt 5) / 2 *)
      val zeps = 1.0e~10
      val lo = ref a
      val hi = ref b
      val x = ref (a + cgold * (b - a))
      val w = ref (!x)
      val v = ref (!x)
      val fx = ref (f (!x))
      val fw = ref (!fx)
      val fv = ref (!fx)
      val d = ref 0.0
      val e = ref 0.0
      val iter = ref 0
      val done = ref false
    in
      while !iter < maxIter andalso not (!done) do
        let
          val xm = 0.5 * (!lo + !hi)
          val tol1 = tol * Real.abs (!x) + zeps
          val tol2 = 2.0 * tol1
        in
          if Real.abs (!x - xm) <= tol2 - 0.5 * (!hi - !lo) then
            done := true
          else
            let
              val useGolden = ref true
              val () =
                if Real.abs (!e) > tol1 then
                  let
                    val r = (!x - !w) * (!fx - !fv)
                    val q0 = (!x - !v) * (!fx - !fw)
                    val p0 = (!x - !v) * q0 - (!x - !w) * r
                    val q1 = 2.0 * (q0 - r)
                    val (p, q) = if q1 > 0.0 then (~p0, q1) else (p0, ~q1)
                    val eTemp = !e
                  in
                    if Real.abs p < Real.abs (0.5 * q * eTemp) andalso
                       p > q * (!lo - !x) andalso p < q * (!hi - !x)
                    then
                      (e := !d;
                       d := p / q;
                       let val u = !x + !d
                       in
                         if u - !lo < tol2 orelse !hi - u < tol2 then
                           d := (if xm - !x >= 0.0 then tol1 else ~tol1)
                         else ();
                         useGolden := false
                       end)
                    else ()
                  end
                else ()
              val () =
                if !useGolden then
                  (e := (if !x >= xm then !lo - !x else !hi - !x);
                   d := cgold * (!e))
                else ()
              val u = if Real.abs (!d) >= tol1 then !x + !d
                      else !x + (if !d >= 0.0 then tol1 else ~tol1)
              val fu = f u
            in
              if fu <= !fx then
                (if u >= !x then lo := !x else hi := !x;
                 v := !w; fv := !fw;
                 w := !x; fw := !fx;
                 x := u; fx := fu)
              else
                (if u < !x then lo := u else hi := u;
                 if fu <= !fw orelse Real.== (!w, !x) then
                   (v := !w; fv := !fw; w := u; fw := fu)
                 else if fu <= !fv orelse Real.== (!v, !x) orelse Real.== (!v, !w) then
                   (v := u; fv := fu)
                 else ());
              iter := !iter + 1
            end
        end;
      (!x, !fx)
    end

  (* ---- Alphabet / Symbol Encodings ---- *)

  fun nucIdx (c : char) : int =
    case Ascii.toUpperChar c of
      #"A" => 0
    | #"C" => 1
    | #"G" => 2
    | #"T" => 3
    | #"U" => 3
    | _ => ~1

  fun aaIdx (c : char) : int =
    (* Canonical PAML / JTT / WAG order: A R N D C Q E G H I L K M F P S T W Y V *)
    case Ascii.toUpperChar c of
      #"A" => 0  | #"R" => 1  | #"N" => 2  | #"D" => 3  | #"C" => 4
    | #"Q" => 5  | #"E" => 6  | #"G" => 7  | #"H" => 8  | #"I" => 9
    | #"L" => 10 | #"K" => 11 | #"M" => 12 | #"F" => 13 | #"P" => 14
    | #"S" => 15 | #"T" => 16 | #"W" => 17 | #"Y" => 18 | #"V" => 19
    | _ => ~1

  (* ---- Full 20x20 JTT (Jones, Taylor & Thornton 1992) & WAG (Whelan & Goldman 2001) ---- *)

  val jttFreqs : real vector = Vector.fromList [
    0.076862, 0.051057, 0.042546, 0.051269, 0.020288,
    0.041061, 0.061819, 0.074714, 0.022983, 0.052569,
    0.091111, 0.059498, 0.023414, 0.040530, 0.050532,
    0.068225, 0.058518, 0.014336, 0.032302, 0.067344
  ]

  val jttLower : real vector vector = Vector.fromList (List.map Vector.fromList [
    [],
    [0.310],
    [0.289, 0.341],
    [0.464, 0.088, 2.094],
    [0.296, 0.351, 0.153, 0.036],
    [0.335, 1.564, 0.517, 0.246, 0.056],
    [0.643, 0.190, 0.339, 3.310, 0.038, 1.808],
    [0.903, 0.526, 0.466, 0.526, 0.233, 0.199, 0.495],
    [0.130, 1.483, 1.430, 0.415, 0.218, 2.138, 0.145, 0.123],
    [0.228, 0.145, 0.280, 0.068, 0.104, 0.067, 0.083, 0.049, 0.089],
    [0.175, 0.275, 0.072, 0.042, 0.125, 0.515, 0.066, 0.048, 0.303, 1.559],
    [0.251, 3.124, 1.242, 0.154, 0.032, 1.805, 0.955, 0.165, 0.326, 0.126, 0.103],
    [0.427, 0.264, 0.159, 0.057, 0.166, 0.340, 0.097, 0.079, 0.133, 1.981, 2.094, 0.371],
    [0.097, 0.048, 0.047, 0.029, 0.349, 0.047, 0.036, 0.045, 0.273, 0.728, 1.273, 0.031, 0.431],
    [0.922, 0.354, 0.105, 0.111, 0.084, 0.723, 0.169, 0.149, 0.433, 0.086, 0.453, 0.160, 0.119, 0.110],
    [1.663, 0.489, 2.382, 0.391, 0.924, 0.376, 0.241, 0.999, 0.371, 0.194, 0.269, 0.335, 0.173, 0.427, 1.464],
    [2.028, 0.371, 1.253, 0.276, 0.233, 0.421, 0.275, 0.190, 0.228, 1.213, 0.154, 0.563, 1.095, 0.094, 0.742, 2.843],
    [0.067, 0.971, 0.031, 0.031, 0.678, 0.130, 0.068, 0.243, 0.093, 0.070, 0.310, 0.069, 0.136, 0.347, 0.074, 0.199, 0.069],
    [0.089, 0.148, 0.428, 0.222, 0.733, 0.154, 0.062, 0.044, 2.393, 0.139, 0.143, 0.070, 0.094, 2.911, 0.092, 0.419, 0.139, 0.561],
    [1.640, 0.123, 0.104, 0.172, 0.369, 0.122, 0.348, 0.269, 0.063, 4.716, 1.003, 0.109, 1.608, 0.358, 0.161, 0.201, 0.878, 0.104, 0.126]
  ])

  val wagFreqs : real vector = Vector.fromList [
    0.0866279, 0.0439720, 0.0390894, 0.0570451, 0.0193078,
    0.0367281, 0.0580589, 0.0832518, 0.0244313, 0.0484660,
    0.0862090, 0.0620286, 0.0195027, 0.0384319, 0.0457631,
    0.0695179, 0.0610127, 0.0143859, 0.0352742, 0.0708956
  ]

  val wagLower : real vector vector = Vector.fromList (List.map Vector.fromList [
    [],
    [0.551571],
    [0.509848, 0.635346],
    [0.738998, 0.147304, 5.429420],
    [1.027040, 0.528191, 0.265256, 0.0302949],
    [0.908598, 3.035500, 1.543640, 0.616783, 0.0988179],
    [1.582850, 0.439157, 0.947198, 6.174160, 0.0213520, 5.469470],
    [1.416720, 0.584665, 1.125560, 0.906265, 0.306674, 0.330052, 0.567717],
    [0.316954, 2.137150, 3.956290, 0.930676, 0.248972, 4.294110, 0.570025, 0.249410],
    [0.193335, 0.186979, 0.554236, 0.0394370, 0.170135, 0.113917, 0.127395, 0.0304501, 0.138190],
    [0.397915, 0.497671, 0.131528, 0.0848047, 0.384287, 0.869489, 0.154263, 0.0613037, 0.523742, 4.257460],
    [0.906963, 5.351420, 3.012010, 0.479855, 0.0740339, 3.894900, 2.584430, 0.373558, 0.893496, 0.323832, 0.257555],
    [0.893972, 0.683162, 0.349798, 0.102711, 0.390482, 1.545260, 0.315124, 0.174100, 0.404141, 4.854020, 9.342760, 0.947829],
    [0.210493, 0.102463, 0.0895252, 0.0499310, 0.412509, 0.107093, 0.0798597, 0.0480388, 0.675498, 1.112720, 2.592690, 0.0836881, 1.798850],
    [1.437640, 0.450932, 0.196303, 0.423984, 0.108882, 0.934276, 0.680597, 0.298887, 0.494503, 0.118058, 0.420170, 0.556896, 0.171485, 0.0947098],
    [3.370790, 1.224190, 3.974230, 1.071760, 1.407660, 1.028870, 0.704939, 1.341820, 0.740169, 0.319440, 0.344739, 0.967130, 0.493905, 0.545931, 1.613280],
    [2.121110, 0.554413, 2.030060, 0.467307, 0.511007, 1.079570, 0.822765, 0.233943, 0.472756, 1.458160, 0.339698, 1.386980, 1.516120, 0.177410, 1.449430, 4.770820],
    [0.113133, 1.163920, 0.0719167, 0.129767, 0.717118, 0.215737, 0.156540, 0.343850, 0.264984, 0.214328, 0.673971, 0.137505, 0.463137, 1.534840, 0.138632, 0.523386, 0.110864],
    [0.240735, 0.386185, 0.531591, 0.415014, 0.544427, 0.230157, 0.203669, 0.106659, 5.306830, 0.232724, 0.299442, 0.130663, 0.181203, 6.454280, 0.256295, 0.793132, 0.296863, 2.457120],
    [2.006010, 0.254581, 0.229862, 0.195986, 1.002140, 0.303706, 0.597054, 0.210248, 0.119013, 7.821300, 1.800340, 0.305434, 2.058450, 0.652679, 0.314887, 0.289801, 1.379210, 0.189510, 0.249313]
  ])

  type eigen_model = {
    nStates : int,
    freqs : real vector,
    sqrtFreqs : real vector,
    invSqrtFreqs : real vector,
    evals : real vector,
    evecs : Tensor.f64
  }

  fun buildEigenModel (n : int, rawFreqs : real vector, exchFn : int * int -> real) : eigen_model =
    let
      val fSum = Vector.foldl op+ 0.0 rawFreqs
      val freqs = Vector.map (fn x => x / fSum) rawFreqs
      val sqrtF = Vector.map Math.sqrt freqs
      val invSqrtF = Vector.map (fn x => 1.0 / x) sqrtF

      val qArr = Array2.array (n, n, 0.0)
      val i = ref 0
      val meanRate = ref 0.0
      val () =
        while !i < n do
          let
            val j = ref 0
            val rowSum = ref 0.0
          in
            while !j < n do
              (if !i <> !j then
                 let
                   val s = if !i > !j then exchFn (!i, !j) else exchFn (!j, !i)
                   val qij = s * Vector.sub (freqs, !j)
                 in
                   Array2.update (qArr, !i, !j, qij);
                   rowSum := !rowSum + qij
                 end
               else ();
               j := !j + 1);
            Array2.update (qArr, !i, !i, ~(!rowSum));
            meanRate := !meanRate + Vector.sub (freqs, !i) * (!rowSum);
            i := !i + 1
          end
      val scale = if !meanRate > 0.0 then 1.0 / (!meanRate) else 1.0
      (* Symmetric S = Pi^{1/2} * (Q * scale) * Pi^{-1/2} *)
      val sMat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [r, c] =>
        Vector.sub (sqrtF, r) * (Array2.sub (qArr, r, c) * scale) * Vector.sub (invSqrtF, c)
        | _ => 0.0)
      val {values = valuesT, vectors} = Lapack.eigh {uplo = Lapack.Lower} sMat
      val clampedVals = Vector.map (fn v => if v > 0.0 then 0.0 else v) (Tensor.toVector valuesT)
    in
      {
        nStates = n,
        freqs = freqs,
        sqrtFreqs = sqrtF,
        invSqrtFreqs = invSqrtF,
        evals = clampedVals,
        evecs = vectors
      }
    end

  fun evalEigenTransProb (em : eigen_model, t : real) : real Array2.array =
    let
      val n = #nStates em
      val exps = Vector.map (fn lam => Math.exp (lam * t)) (#evals em)
      val out = Array2.array (n, n, 0.0)
      val u = #evecs em
      val invS = #invSqrtFreqs em
      val s = #sqrtFreqs em
      val i = ref 0
    in
      while !i < n do
        let
          val j = ref 0
          val invSi = Vector.sub (invS, !i)
        in
          while !j < n do
            let
              val k = ref 0
              val acc = ref 0.0
            in
              while !k < n do
                (acc := !acc + Tensor.get (u, [!i, !k]) * Tensor.get (u, [!j, !k]) * Vector.sub (exps, !k);
                 k := !k + 1);
              let val p = invSi * (!acc) * Vector.sub (s, !j)
              in Array2.update (out, !i, !j, if p < 0.0 then 0.0 else p)
              end;
              j := !j + 1
            end;
          i := !i + 1
        end;
      out
    end

  (* ---- Pairwise Distance Matrices ---- *)

  fun det4x4 (m : real Array2.array) : real =
    let
      fun g (r, c) = Array2.sub (m, r, c)
      fun det3 (a1,a2,a3, b1,b2,b3, c1,c2,c3) =
        a1 * (b2 * c3 - b3 * c2) - a2 * (b1 * c3 - b3 * c1) + a3 * (b1 * c2 - b2 * c1)
    in
      g (0,0) * det3 (g(1,1),g(1,2),g(1,3), g(2,1),g(2,2),g(2,3), g(3,1),g(3,2),g(3,3)) -
      g (0,1) * det3 (g(1,0),g(1,2),g(1,3), g(2,0),g(2,2),g(2,3), g(3,0),g(3,2),g(3,3)) +
      g (0,2) * det3 (g(1,0),g(1,1),g(1,3), g(2,0),g(2,1),g(2,3), g(3,0),g(3,1),g(3,3)) -
      g (0,3) * det3 (g(1,0),g(1,1),g(1,2), g(2,0),g(2,1),g(2,2), g(3,0),g(3,1),g(3,2))
    end

  fun distanceMatrix (model : dist_model) (m : BioMsa.msa) : dist_matrix =
    let
      val alpha = BioMsa.alphabetOf m
      val isNuc = (alpha = BioSeq.Dna orelse alpha = BioSeq.Rna)
      val isProt = (alpha = BioSeq.Protein)
      val () =
        case model of
          PDistance => ()
        | Jc69 => if not isNuc then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "Jc69 requires DNA/RNA MSA") else ()
        | K80 => if not isNuc then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "K80 requires DNA/RNA MSA") else ()
        | F81 => if not isNuc then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "F81 requires DNA/RNA MSA") else ()
        | F84 => if not isNuc then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "F84 requires DNA/RNA MSA") else ()
        | Tn93 => if not isNuc then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "Tn93 requires DNA/RNA MSA") else ()
        | LogDet => if not isNuc then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "LogDet requires DNA/RNA MSA") else ()
        | Poisson => if not isProt then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "Poisson requires Protein MSA") else ()
        | Jtt => if not isProt then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "Jtt requires Protein MSA") else ()
        | Wag => if not isProt then failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE", "Wag requires Protein MSA") else ()

      val rows = BioMsa.rows m
      val nSeq = Vector.length rows
      val nCols = BioMsa.columnCount m
      val labels = Vector.map (fn (r : BioMsa.row) => #id r) rows
      val seqStrs = Vector.map (fn (r : BioMsa.row) => BioSeq.toString (#aligned r)) rows

      val safeLn = fn x => if x <= 1.0e~12 then Math.ln 1.0e~12 else Math.ln x
      val maxDist = 10.0

      (* Global nucleotide frequencies for F81/F84/Tn93 *)
      val nucFreqs =
        if isNuc then
          let
            val cnts = Array.array (4, 0)
            val tot = ref 0
            val r = ref 0
          in
            while !r < nSeq do
              let
                val s = Vector.sub (seqStrs, !r)
                val c = ref 0
              in
                while !c < nCols do
                  let val idx = nucIdx (String.sub (s, !c))
                  in
                    if idx >= 0 then
                      (Array.update (cnts, idx, Array.sub (cnts, idx) + 1);
                       tot := !tot + 1)
                    else ();
                    c := !c + 1
                  end;
                r := !r + 1
              end;
            if !tot = 0 then Vector.fromList [0.25, 0.25, 0.25, 0.25]
            else
              let val ft = Real.fromInt (!tot)
              in Vector.tabulate (4, fn i => Real.max (1.0e~6, Real.fromInt (Array.sub (cnts, i)) / ft))
              end
          end
        else Vector.fromList [0.25, 0.25, 0.25, 0.25]

      val aaEigenOpt =
        case model of
          Jtt => SOME (buildEigenModel (20, jttFreqs, fn (i, j) => Vector.sub (Vector.sub (jttLower, i), j)))
        | Wag => SOME (buildEigenModel (20, wagFreqs, fn (i, j) => Vector.sub (Vector.sub (wagLower, i), j)))
        | _ => NONE

      fun isGapOrWild c =
        let val u = Ascii.toUpperChar c
        in u = #"-" orelse u = #"." orelse u = #"?" orelse (isNuc andalso nucIdx u < 0) orelse (isProt andalso aaIdx u < 0)
        end

      fun pairDist (i : int, j : int) : real =
        if i = j then 0.0
        else
          let
            val s1 = Vector.sub (seqStrs, i)
            val s2 = Vector.sub (seqStrs, j)
          in
            case model of
              PDistance =>
                let
                  val valid = ref 0
                  val diff = ref 0
                  val c = ref 0
                in
                  while !c < nCols do
                    let
                      val a = String.sub (s1, !c)
                      val b = String.sub (s2, !c)
                    in
                      if alpha = BioSeq.Custom then
                        (if a <> #"-" andalso a <> #"." andalso b <> #"-" andalso b <> #"." then
                           (valid := !valid + 1;
                            if a <> b then diff := !diff + 1 else ())
                         else ())
                      else if not (isGapOrWild a) andalso not (isGapOrWild b) then
                        (valid := !valid + 1;
                         if Ascii.toUpperChar a <> Ascii.toUpperChar b then diff := !diff + 1 else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 then 0.0 else Real.fromInt (!diff) / Real.fromInt (!valid)
                end
            | Poisson =>
                let
                  val valid = ref 0
                  val diff = ref 0
                  val c = ref 0
                in
                  while !c < nCols do
                    let
                      val a = aaIdx (String.sub (s1, !c))
                      val b = aaIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (valid := !valid + 1;
                         if a <> b then diff := !diff + 1 else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse !diff = 0 then 0.0
                  else
                    let val p = Real.fromInt (!diff) / Real.fromInt (!valid)
                    in Real.min (maxDist, ~(safeLn (1.0 - p)))
                    end
                end
            | Jc69 =>
                let
                  val valid = ref 0
                  val diff = ref 0
                  val c = ref 0
                in
                  while !c < nCols do
                    let
                      val a = nucIdx (String.sub (s1, !c))
                      val b = nucIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (valid := !valid + 1;
                         if a <> b then diff := !diff + 1 else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse !diff = 0 then 0.0
                  else
                    let val p = Real.fromInt (!diff) / Real.fromInt (!valid)
                    in Real.min (maxDist, ~0.75 * safeLn (1.0 - 4.0 * p / 3.0))
                    end
                end
            | K80 =>
                let
                  val valid = ref 0
                  val ts = ref 0
                  val tv = ref 0
                  val c = ref 0
                in
                  while !c < nCols do
                    let
                      val a = nucIdx (String.sub (s1, !c))
                      val b = nucIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (valid := !valid + 1;
                         if a <> b then
                           if (a + b) = 2 orelse (a + b) = 4 then ts := !ts + 1
                           else tv := !tv + 1
                         else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse (!ts = 0 andalso !tv = 0) then 0.0
                  else
                    let
                      val fnV = Real.fromInt (!valid)
                      val p = Real.fromInt (!ts) / fnV
                      val q = Real.fromInt (!tv) / fnV
                      val d = ~0.5 * safeLn (1.0 - 2.0 * p - q) - 0.25 * safeLn (1.0 - 2.0 * q)
                    in
                      Real.max (0.0, Real.min (maxDist, d))
                    end
                end
            | F81 =>
                let
                  val valid = ref 0
                  val diff = ref 0
                  val c = ref 0
                  val sumSq = Vector.foldl (fn (x, acc) => acc + x * x) 0.0 nucFreqs
                  val b = Real.max (1.0e~6, 1.0 - sumSq)
                in
                  while !c < nCols do
                    let
                      val x = nucIdx (String.sub (s1, !c))
                      val y = nucIdx (String.sub (s2, !c))
                    in
                      if x >= 0 andalso y >= 0 then
                        (valid := !valid + 1;
                         if x <> y then diff := !diff + 1 else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse !diff = 0 then 0.0
                  else
                    let val p = Real.fromInt (!diff) / Real.fromInt (!valid)
                    in Real.max (0.0, Real.min (maxDist, ~b * safeLn (1.0 - p / b)))
                    end
                end
            | F84 =>
                let
                  val valid = ref 0
                  val ts = ref 0
                  val tv = ref 0
                  val c = ref 0
                  val piA = Vector.sub (nucFreqs, 0)
                  val piC = Vector.sub (nucFreqs, 1)
                  val piG = Vector.sub (nucFreqs, 2)
                  val piT = Vector.sub (nucFreqs, 3)
                  val piR = piA + piG
                  val piY = piC + piT
                  val af = piA * piG / piR + piC * piT / piY
                  val bf = piA * piG + piC * piT
                  val cf = piR * piY
                in
                  while !c < nCols do
                    let
                      val a = nucIdx (String.sub (s1, !c))
                      val b = nucIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (valid := !valid + 1;
                         if a <> b then
                           if (a + b) = 2 orelse (a + b) = 4 then ts := !ts + 1
                           else tv := !tv + 1
                         else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse (!ts = 0 andalso !tv = 0) then 0.0
                  else
                    let
                      val fnV = Real.fromInt (!valid)
                      val p = Real.fromInt (!ts) / fnV
                      val q = Real.fromInt (!tv) / fnV
                      val t1 = 1.0 - p / (2.0 * af) - (af - bf) * q / (2.0 * af * cf)
                      val t2 = 1.0 - q / (2.0 * cf)
                      val d = ~2.0 * af * safeLn t1 + 2.0 * (af - bf - cf) * safeLn t2
                    in
                      Real.max (0.0, Real.min (maxDist, d))
                    end
                end
            | Tn93 =>
                let
                  val valid = ref 0
                  val tsR = ref 0
                  val tsY = ref 0
                  val tv = ref 0
                  val c = ref 0
                  val piA = Vector.sub (nucFreqs, 0)
                  val piC = Vector.sub (nucFreqs, 1)
                  val piG = Vector.sub (nucFreqs, 2)
                  val piT = Vector.sub (nucFreqs, 3)
                  val piR = piA + piG
                  val piY = piC + piT
                  val ag = piA * piG
                  val ct = piC * piT
                in
                  while !c < nCols do
                    let
                      val a = nucIdx (String.sub (s1, !c))
                      val b = nucIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (valid := !valid + 1;
                         if a <> b then
                           if (a = 0 andalso b = 2) orelse (a = 2 andalso b = 0) then tsR := !tsR + 1
                           else if (a = 1 andalso b = 3) orelse (a = 3 andalso b = 1) then tsY := !tsY + 1
                           else tv := !tv + 1
                         else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse (!tsR = 0 andalso !tsY = 0 andalso !tv = 0) then 0.0
                  else
                    let
                      val fnV = Real.fromInt (!valid)
                      val p1 = Real.fromInt (!tsR) / fnV
                      val p2 = Real.fromInt (!tsY) / fnV
                      val q = Real.fromInt (!tv) / fnV
                      val w1 = 1.0 - piR * p1 / (2.0 * ag) - q / (2.0 * piR)
                      val w2 = 1.0 - piY * p2 / (2.0 * ct) - q / (2.0 * piY)
                      val w3 = 1.0 - q / (2.0 * piR * piY)
                      val c1 = 2.0 * ag / piR
                      val c2 = 2.0 * ct / piY
                      val c3 = 2.0 * (piR * piY - ag * piY / piR - ct * piR / piY)
                      val d = ~c1 * safeLn w1 - c2 * safeLn w2 - c3 * safeLn w3
                    in
                      Real.max (0.0, Real.min (maxDist, d))
                    end
                end
            | LogDet =>
                let
                  val cntMat = Array2.array (4, 4, 0)
                  val valid = ref 0
                  val c = ref 0
                in
                  while !c < nCols do
                    let
                      val a = nucIdx (String.sub (s1, !c))
                      val b = nucIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (Array2.update (cntMat, a, b, Array2.sub (cntMat, a, b) + 1);
                         valid := !valid + 1)
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 then 0.0
                  else
                    let
                      val fnV = Real.fromInt (!valid)
                      val jMat = Array2.tabulate Array2.RowMajor (4, 4, fn (r, k) =>
                        Real.fromInt (Array2.sub (cntMat, r, k)) / fnV)
                      val detJ = det4x4 jMat
                      val rowMarg = Array.tabulate (4, fn r =>
                        Array2.sub (jMat, r, 0) + Array2.sub (jMat, r, 1) +
                        Array2.sub (jMat, r, 2) + Array2.sub (jMat, r, 3))
                      val colMarg = Array.tabulate (4, fn k =>
                        Array2.sub (jMat, 0, k) + Array2.sub (jMat, 1, k) +
                        Array2.sub (jMat, 2, k) + Array2.sub (jMat, 3, k))
                      val prodMarg = ref 0.0
                      val r = ref 0
                      val () =
                        while !r < 4 do
                          let
                            val rm = Array.sub (rowMarg, !r)
                            val cm = Array.sub (colMarg, !r)
                          in
                            if rm > 0.0 andalso cm > 0.0 then
                              prodMarg := !prodMarg + Math.ln (rm * cm)
                            else ();
                            r := !r + 1
                          end
                    in
                      if detJ <= 1.0e~12 then maxDist
                      else
                        let val d = ~0.25 * (Math.ln detJ - 0.5 * (!prodMarg))
                        in Real.max (0.0, Real.min (maxDist, d))
                        end
                    end
                end
            | _ =>
                (* Jtt / Wag pairwise ML distance *)
                let
                  val em = valOf aaEigenOpt
                  val cnts = Array2.array (20, 20, 0)
                  val valid = ref 0
                  val diff = ref 0
                  val c = ref 0
                in
                  while !c < nCols do
                    let
                      val a = aaIdx (String.sub (s1, !c))
                      val b = aaIdx (String.sub (s2, !c))
                    in
                      if a >= 0 andalso b >= 0 then
                        (Array2.update (cnts, a, b, Array2.sub (cnts, a, b) + 1);
                         valid := !valid + 1;
                         if a <> b then diff := !diff + 1 else ())
                      else ();
                      c := !c + 1
                    end;
                  if !valid = 0 orelse !diff = 0 then 0.0
                  else
                    let
                      val nzPairs : (int * int * real) list ref = ref []
                      val a = ref 0
                      val () =
                        while !a < 20 do
                          let val b = ref 0
                          in
                            while !b < 20 do
                              let val k = Array2.sub (cnts, !a, !b)
                              in
                                if k > 0 then nzPairs := (!a, !b, Real.fromInt k) :: (!nzPairs) else ();
                                b := !b + 1
                              end;
                            a := !a + 1
                          end
                      val pairs = !nzPairs
                      val freqs = #freqs em
                      fun negLogL (t : real) : real =
                        let
                          val pMat = evalEigenTransProb (em, t)
                          val acc = ref 0.0
                        in
                          List.app (fn (a, b, w) =>
                            let val p = Vector.sub (freqs, a) * Array2.sub (pMat, a, b)
                            in acc := !acc - w * safeLn p
                            end) pairs;
                          !acc
                        end
                      val (bestT, _) = brentMinimize {f = negLogL, a = 1.0e~6, b = 5.0, tol = 1.0e~6, maxIter = 50}
                    in
                      Real.max (0.0, Real.min (maxDist, bestT))
                    end
                end
          end

      val arr = Array2.array (nSeq, nSeq, 0.0)
      val r = ref 0
    in
      while !r < nSeq do
        let val c = ref (!r + 1)
        in
          while !c < nSeq do
            let val d = pairDist (!r, !c)
            in
              Array2.update (arr, !r, !c, d);
              Array2.update (arr, !c, !r, d);
              c := !c + 1
            end;
          r := !r + 1
        end;
      {
        labels = labels,
        matrix = Tensor.tabulate TensorDtype.f64 ([nSeq, nSeq], fn [i, j] => Array2.sub (arr, i, j) | _ => 0.0)
      }
    end
    handle exn => wrapExn exn

  (* ---- Distance-Based Reconstruction (UPGMA, NJ, BioNJ) ---- *)

  fun validateDistMatrix ({labels, matrix} : dist_matrix) : int =
    let
      val n = Vector.length labels
    in
      if n = 0 then
        failBio (BioError.InvalidArgument, "EMPTY_DISTANCE_MATRIX", "distance matrix must not be empty")
      else if Tensor.shape matrix <> [n, n] then
        failBio (BioError.InvalidArgument, "NON_SQUARE_MATRIX", "distance matrix dimensions must match labels")
      else
        let
          val i = ref 0
        in
          while !i < n do
            let val j = ref 0
            in
              while !j < n do
                let val v = Tensor.get (matrix, [!i, !j])
                in
                  if not (Real.isFinite v) orelse v < 0.0 then
                    failBio (BioError.InvalidArgument, "INVALID_DISTANCE",
                             "distance matrix entries must be finite and non-negative")
                  else ();
                  j := !j + 1
                end;
              i := !i + 1
            end;
          n
        end
    end

  fun mkLeafNode (id : int, label : string, blen : real option) : BioPhylo.node =
    BioPhylo.Node {
      id = id,
      name = SOME label,
      branchLength = blen,
      support = NONE,
      meta = [],
      children = []
    }

  fun setLen (BioPhylo.Node {id, name, support, meta, children, ...}, blen : real option) : BioPhylo.node =
    BioPhylo.Node {
      id = id,
      name = name,
      branchLength = blen,
      support = support,
      meta = meta,
      children = children
    }

  fun assignFreshIds (root : BioPhylo.node) : BioPhylo.node =
    let
      datatype frame =
          V of BioPhylo.node
        | B of {name : string option, branchLength : real option, support : real option,
                meta : BioPhylo.node_meta, nKids : int}
      val work = ref [V root]
      val res : BioPhylo.node list ref = ref []
      val nextId = ref 0
      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript
    in
      while not (List.null (!work)) do
        (case !work of
           V (BioPhylo.Node {name, branchLength, support, meta, children, ...}) :: rest =>
             let val f = B {name = name, branchLength = branchLength, support = support,
                            meta = meta, nKids = List.length children}
             in work := List.foldr (fn (c, acc) => V c :: acc) (f :: rest) children
             end
         | B {name, branchLength, support, meta, nKids} :: rest =>
             let
               val (kids, rem) = popN (nKids, [], !res)
               val nid = !nextId
               val () = nextId := nid + 1
               val nd = BioPhylo.Node {id = nid, name = name, branchLength = branchLength,
                                       support = support, meta = meta, children = kids}
             in
               work := rest;
               res := nd :: rem
             end
         | [] => ());
      hd (!res)
    end

  fun upgma (dm as {labels, matrix} : dist_matrix) : BioPhylo.tree =
    let
      val n = validateDistMatrix dm
    in
      if n = 1 then
        {name = NONE, rooted = true, root = mkLeafNode (0, Vector.sub (labels, 0), NONE)}
      else
        let
          val maxClusters = 2 * n - 1
          val active = Array.array (maxClusters, false)
          val heights = Array.array (maxClusters, 0.0)
          val sizes = Array.array (maxClusters, 1)
          val nodes = Array.array (maxClusters, mkLeafNode (0, "", NONE))
          val d = Array2.array (maxClusters, maxClusters, 0.0)
          val i = ref 0
          val () =
            while !i < n do
              (Array.update (active, !i, true);
               Array.update (nodes, !i, mkLeafNode (!i, Vector.sub (labels, !i), NONE));
               let val j = ref 0
               in
                 while !j < n do
                   (Array2.update (d, !i, !j, Tensor.get (matrix, [!i, !j]));
                    j := !j + 1)
               end;
               i := !i + 1)
          val nextC = ref n
          val rem = ref n
        in
          while !rem > 1 do
            let
              val bestI = ref ~1
              val bestJ = ref ~1
              val bestD = ref Real.posInf
              val a = ref 0
            in
              while !a < !nextC do
                (if Array.sub (active, !a) then
                   let val b = ref (!a + 1)
                   in
                     while !b < !nextC do
                       (if Array.sub (active, !b) then
                          let val dab = Array2.sub (d, !a, !b)
                          in
                            if dab < !bestD then
                              (bestD := dab; bestI := !a; bestJ := !b)
                            else ()
                          end
                        else ();
                        b := !b + 1)
                   end
                 else ();
                 a := !a + 1);
              let
                val ci = !bestI
                val cj = !bestJ
                val u = !nextC
                val hNew = !bestD * 0.5
                val li = Real.max (0.0, hNew - Array.sub (heights, ci))
                val lj = Real.max (0.0, hNew - Array.sub (heights, cj))
                val nI = Array.sub (sizes, ci)
                val nJ = Array.sub (sizes, cj)
                val newSz = nI + nJ
                val childI = setLen (Array.sub (nodes, ci), SOME li)
                val childJ = setLen (Array.sub (nodes, cj), SOME lj)
                val newNode = BioPhylo.Node {
                  id = u, name = NONE, branchLength = NONE,
                  support = NONE, meta = [], children = [childI, childJ]
                }
                val k = ref 0
              in
                Array.update (active, ci, false);
                Array.update (active, cj, false);
                Array.update (active, u, true);
                Array.update (heights, u, hNew);
                Array.update (sizes, u, newSz);
                Array.update (nodes, u, newNode);
                while !k < u do
                  (if Array.sub (active, !k) then
                     let
                       val dk = (Real.fromInt nI * Array2.sub (d, ci, !k) +
                                 Real.fromInt nJ * Array2.sub (d, cj, !k)) / Real.fromInt newSz
                     in
                       Array2.update (d, u, !k, dk);
                       Array2.update (d, !k, u, dk)
                     end
                   else ();
                   k := !k + 1);
                nextC := u + 1;
                rem := !rem - 1
              end
            end;
          {name = NONE, rooted = true, root = assignFreshIds (Array.sub (nodes, !nextC - 1))}
        end
    end
    handle exn => wrapExn exn

  fun njCore (isBioNj : bool) (dm as {labels, matrix} : dist_matrix) : BioPhylo.tree =
    let
      val n = validateDistMatrix dm
    in
      if n = 1 then
        {name = NONE, rooted = false, root = mkLeafNode (0, Vector.sub (labels, 0), NONE)}
      else if n = 2 then
        let
          val half = Tensor.get (matrix, [0, 1]) * 0.5
          val c0 = mkLeafNode (1, Vector.sub (labels, 0), SOME half)
          val c1 = mkLeafNode (2, Vector.sub (labels, 1), SOME half)
          val r = BioPhylo.Node {id = 0, name = NONE, branchLength = NONE, support = NONE, meta = [], children = [c0, c1]}
        in
          {name = NONE, rooted = false, root = r}
        end
      else
        let
          val maxClusters = 2 * n - 2
          val active = Array.array (maxClusters, false)
          val nodes = Array.array (maxClusters, mkLeafNode (0, "", NONE))
          val d = Array2.array (maxClusters, maxClusters, 0.0)
          val v = Array2.array (maxClusters, maxClusters, 0.0)
          val i = ref 0
          val () =
            while !i < n do
              (Array.update (active, !i, true);
               Array.update (nodes, !i, mkLeafNode (!i, Vector.sub (labels, !i), NONE));
               let val j = ref 0
               in
                 while !j < n do
                   let val distIJ = Tensor.get (matrix, [!i, !j])
                   in
                     Array2.update (d, !i, !j, distIJ);
                     Array2.update (v, !i, !j, distIJ);
                     j := !j + 1
                   end
               end;
               i := !i + 1)
          val nextC = ref n
          val rem = ref n
          val rowSums = Array.array (maxClusters, 0.0)
        in
          while !rem > 3 do
            let
              val rReal = Real.fromInt (!rem - 2)
              val a = ref 0
              val () =
                while !a < !nextC do
                  (if Array.sub (active, !a) then
                     let
                       val s = ref 0.0
                       val b = ref 0
                     in
                       while !b < !nextC do
                         (if Array.sub (active, !b) andalso !a <> !b then
                            s := !s + Array2.sub (d, !a, !b)
                          else ();
                          b := !b + 1);
                       Array.update (rowSums, !a, !s)
                     end
                   else ();
                   a := !a + 1)
              val bestI = ref ~1
              val bestJ = ref ~1
              val bestQ = ref Real.posInf
              val p = ref 0
            in
              while !p < !nextC do
                (if Array.sub (active, !p) then
                   let
                     val sp = Array.sub (rowSums, !p)
                     val q = ref (!p + 1)
                   in
                     while !q < !nextC do
                       (if Array.sub (active, !q) then
                          let
                            val qVal = rReal * Array2.sub (d, !p, !q) - sp - Array.sub (rowSums, !q)
                          in
                            if qVal < !bestQ then
                              (bestQ := qVal; bestI := !p; bestJ := !q)
                            else ()
                          end
                        else ();
                        q := !q + 1)
                   end
                 else ();
                 p := !p + 1);
              let
                val ci = !bestI
                val cj = !bestJ
                val dij = Array2.sub (d, ci, cj)
                val li = Real.max (0.0, 0.5 * dij + (Array.sub (rowSums, ci) - Array.sub (rowSums, cj)) / (2.0 * rReal))
                val lj = Real.max (0.0, dij - li)
                val u = !nextC
                val childI = setLen (Array.sub (nodes, ci), SOME li)
                val childJ = setLen (Array.sub (nodes, cj), SOME lj)
                val newNode = BioPhylo.Node {
                  id = u, name = NONE, branchLength = NONE,
                  support = NONE, meta = [], children = [childI, childJ]
                }
                val lam =
                  if not isBioNj then 0.5
                  else
                    let val vij = Array2.sub (v, ci, cj)
                    in
                      if vij <= 1.0e~12 then 0.5
                      else
                        let
                          val sumDiff = ref 0.0
                          val k = ref 0
                        in
                          while !k < u do
                            (if Array.sub (active, !k) andalso !k <> ci andalso !k <> cj then
                               sumDiff := !sumDiff + (Array2.sub (v, cj, !k) - Array2.sub (v, ci, !k))
                             else ();
                             k := !k + 1);
                          let val rawLam = 0.5 + (!sumDiff) / (2.0 * rReal * vij)
                          in Real.max (0.0, Real.min (1.0, rawLam))
                          end
                        end
                    end
                val vij = Array2.sub (v, ci, cj)
                val k = ref 0
              in
                Array.update (active, ci, false);
                Array.update (active, cj, false);
                Array.update (active, u, true);
                Array.update (nodes, u, newNode);
                while !k < u do
                  (if Array.sub (active, !k) then
                     let
                       val dk =
                         if not isBioNj then
                           Real.max (0.0, 0.5 * (Array2.sub (d, ci, !k) + Array2.sub (d, cj, !k) - dij))
                         else
                           Real.max (0.0, lam * (Array2.sub (d, ci, !k) - li) +
                                          (1.0 - lam) * (Array2.sub (d, cj, !k) - lj))
                       val vk =
                         Real.max (0.0, lam * Array2.sub (v, ci, !k) +
                                        (1.0 - lam) * Array2.sub (v, cj, !k) -
                                        lam * (1.0 - lam) * vij)
                     in
                       Array2.update (d, u, !k, dk);
                       Array2.update (d, !k, u, dk);
                       Array2.update (v, u, !k, vk);
                       Array2.update (v, !k, u, vk)
                     end
                   else ();
                   k := !k + 1);
                nextC := u + 1;
                rem := !rem - 1
              end
            end;

          (* Join final 3 clusters into unrooted trifurcation *)
          let
            val last3 : int list ref = ref []
            val k = ref 0
          in
            while !k < !nextC do
              (if Array.sub (active, !k) then last3 := !k :: (!last3) else ();
               k := !k + 1);
            case List.rev (!last3) of
              [a, b, c] =>
                let
                  val dab = Array2.sub (d, a, b)
                  val dac = Array2.sub (d, a, c)
                  val dbc = Array2.sub (d, b, c)
                  val la = Real.max (0.0, 0.5 * (dab + dac - dbc))
                  val lb = Real.max (0.0, 0.5 * (dab + dbc - dac))
                  val lc = Real.max (0.0, 0.5 * (dac + dbc - dab))
                  val root = BioPhylo.Node {
                    id = 0, name = NONE, branchLength = NONE, support = NONE, meta = [],
                    children = [
                      setLen (Array.sub (nodes, a), SOME la),
                      setLen (Array.sub (nodes, b), SOME lb),
                      setLen (Array.sub (nodes, c), SOME lc)
                    ]
                  }
                in
                  {name = NONE, rooted = false, root = assignFreshIds root}
                end
            | _ => failBio (BioError.Format, "NJ_FAILED", "internal error finalizing NJ tree")
          end
        end
    end
    handle exn => wrapExn exn

  val neighborJoining = njCore false
  val bioNj = njCore true

  (* ---- Alignment Pattern Compression & Taxon Validation ---- *)

  type compressed_msa = {
    nSeq : int,
    nSites : int,
    nPatterns : int,
    rowIndex : int StringMap.map,
    labels : string vector,
    patterns : string vector, (* pattern[p] has length nSeq *)
    weights : int vector
  }

  fun compressMsa (m : BioMsa.msa) : compressed_msa =
    let
      val rows = BioMsa.rows m
      val nSeq = Vector.length rows
      val nCols = BioMsa.columnCount m
      val () =
        if nSeq = 0 then
          failBio (BioError.InvalidArgument, "EMPTY_MSA", "MSA must contain at least one sequence")
        else ()
      val labels = Vector.map (fn (r : BioMsa.row) => #id r) rows
      val rowMap = Vector.foldli (fn (i, nm, mp) => StringMap.insert (mp, nm, i)) StringMap.empty labels
      val seqStrs = Vector.map (fn (r : BioMsa.row) => BioSeq.toString (#aligned r)) rows

      val patMap : int StringMap.map ref = ref StringMap.empty
      val patList : string list ref = ref []
      val wtArr = DynArray.new (if nCols < 64 then 64 else nCols div 4, 0)
      val c = ref 0
    in
      while !c < nCols do
        let
          val colStr =
            CharVector.tabulate (nSeq, fn r => Ascii.toUpperChar (String.sub (Vector.sub (seqStrs, r), !c)))
        in
          case StringMap.find (!patMap, colStr) of
            SOME pIdx => DynArray.update (wtArr, pIdx, DynArray.sub (wtArr, pIdx) + 1)
          | NONE =>
              let val pIdx = DynArray.length wtArr
              in
                patMap := StringMap.insert (!patMap, colStr, pIdx);
                patList := colStr :: (!patList);
                DynArray.push (wtArr, 1)
              end;
          c := !c + 1
        end;
      {
        nSeq = nSeq,
        nSites = nCols,
        nPatterns = DynArray.length wtArr,
        rowIndex = rowMap,
        labels = labels,
        patterns = Vector.fromList (List.rev (!patList)),
        weights = DynArray.toVector wtArr
      }
    end

  fun checkTreeMatchesMsa (t : BioPhylo.tree, cm : compressed_msa) : unit =
    let
      val leaves = BioPhylo.leafNames t
      val nLeaves = List.length leaves
    in
      if nLeaves <> #nSeq cm then
        failBio (BioError.InvalidArgument, "TAXA_MISMATCH",
                 "tree leaf count (" ^ Int.toString nLeaves ^ ") does not match MSA row count (" ^
                 Int.toString (#nSeq cm) ^ ")")
      else
        List.app (fn nm =>
          if StringMap.member (#rowIndex cm, nm) then ()
          else failBio (BioError.InvalidArgument, "UNKNOWN_LEAF",
                        "tree leaf '" ^ nm ^ "' not present in MSA")) leaves
    end

  (* ---- Maximum Parsimony (Fitch & Sankoff + Stepwise/SPR/NNI Search) ---- *)

  fun iupacMask4 (c : char) : Word32.word =
    case Ascii.toUpperChar c of
      #"A" => 0wx1  | #"C" => 0wx2  | #"G" => 0wx4  | #"T" => 0wx8  | #"U" => 0wx8
    | #"R" => 0wx5  | #"Y" => 0wxA  | #"S" => 0wx6  | #"W" => 0wx9
    | #"K" => 0wxC  | #"M" => 0wx3  | #"B" => 0wxE  | #"D" => 0wxD
    | #"H" => 0wxB  | #"V" => 0wx7
    | _ => 0wxF

  fun fitchScoreTree (t : BioPhylo.tree, m : BioMsa.msa, cm : compressed_msa) : int =
    let
      val () = checkTreeMatchesMsa (t, cm)
      val alpha = BioMsa.alphabetOf m
      val isNuc = (alpha = BioSeq.Dna orelse alpha = BioSeq.Rna)
      val nNodes = BioPhylo.nodeCount t
      (* Post-order node array: children indices + MSA row index if leaf *)
      datatype pnode =
          PLeaf of int (* rowIdx *)
        | PInternal of int list (* child indices in post-order array *)
      val postNodes = DynArray.new (nNodes, PLeaf 0)
      fun flatten (BioPhylo.Node {name, children, ...}) : int =
        case children of
          [] =>
            let
              val rIdx = valOf (StringMap.find (#rowIndex cm, valOf name))
              val idx = DynArray.length postNodes
            in
              DynArray.push (postNodes, PLeaf rIdx);
              idx
            end
        | _ =>
            let
              val cIdxs = List.map flatten children
              val idx = DynArray.length postNodes
            in
              DynArray.push (postNodes, PInternal cIdxs);
              idx
            end
      val _ = flatten (#root t)
      val nP = #nPatterns cm
      val totalScore = ref 0
      val p = ref 0
    in
      if isNuc then
        let
          val masks = Array.array (nNodes, 0w0 : Word32.word)
          val bitCounts = Array.array (4, 0)
        in
          while !p < nP do
            let
              val pat = Vector.sub (#patterns cm, !p)
              val wt = Vector.sub (#weights cm, !p)
              val patScore = ref 0
              val u = ref 0
            in
              while !u < nNodes do
                (case DynArray.sub (postNodes, !u) of
                   PLeaf rIdx =>
                     Array.update (masks, !u, iupacMask4 (String.sub (pat, rIdx)))
                 | PInternal [c1, c2] =>
                     let
                       val m1 = Array.sub (masks, c1)
                       val m2 = Array.sub (masks, c2)
                       val inter = Word32.andb (m1, m2)
                     in
                       if inter <> 0w0 then
                         Array.update (masks, !u, inter)
                       else
                         (patScore := !patScore + 1;
                          Array.update (masks, !u, Word32.orb (m1, m2)))
                     end
                 | PInternal cIdxs =>
                     (* Exact generalization of Fitch to arbitrary multifurcations *)
                     let
                       val k = ref 0
                       val () =
                         while !k < 4 do (Array.update (bitCounts, !k, 0); k := !k + 1)
                       val nKids = List.length cIdxs
                       val () =
                         List.app (fn cIdx =>
                           let val mk = Array.sub (masks, cIdx)
                           in
                             if Word32.andb (mk, 0w1) <> 0w0 then Array.update (bitCounts, 0, Array.sub (bitCounts, 0) + 1) else ();
                             if Word32.andb (mk, 0w2) <> 0w0 then Array.update (bitCounts, 1, Array.sub (bitCounts, 1) + 1) else ();
                             if Word32.andb (mk, 0w4) <> 0w0 then Array.update (bitCounts, 2, Array.sub (bitCounts, 2) + 1) else ();
                             if Word32.andb (mk, 0w8) <> 0w0 then Array.update (bitCounts, 3, Array.sub (bitCounts, 3) + 1) else ()
                           end) cIdxs
                       val maxCnt = Int.max (Int.max (Array.sub (bitCounts, 0), Array.sub (bitCounts, 1)),
                                             Int.max (Array.sub (bitCounts, 2), Array.sub (bitCounts, 3)))
                       val outMask = ref (0w0 : Word32.word)
                     in
                       if Array.sub (bitCounts, 0) = maxCnt then outMask := Word32.orb (!outMask, 0w1) else ();
                       if Array.sub (bitCounts, 1) = maxCnt then outMask := Word32.orb (!outMask, 0w2) else ();
                       if Array.sub (bitCounts, 2) = maxCnt then outMask := Word32.orb (!outMask, 0w4) else ();
                       if Array.sub (bitCounts, 3) = maxCnt then outMask := Word32.orb (!outMask, 0w8) else ();
                       patScore := !patScore + (nKids - maxCnt);
                       Array.update (masks, !u, !outMask)
                     end;
                 u := !u + 1);
              totalScore := !totalScore + wt * (!patScore);
              p := !p + 1
            end
        end
      else
        (* Protein / Custom: per-pattern state mapping *)
        while !p < nP do
          let
            val pat = Vector.sub (#patterns cm, !p)
            val wt = Vector.sub (#weights cm, !p)
            (* Collect distinct non-gap symbols in pattern *)
            val charMap : int array = Array.array (128, ~1)
            val nStates = ref 0
            val r = ref 0
            val () =
              while !r < #nSeq cm do
                let
                  val ch = String.sub (pat, !r)
                  val ord = Char.ord ch
                in
                  if ch <> #"-" andalso ch <> #"." andalso ch <> #"?" andalso
                     not (alpha = BioSeq.Protein andalso ch = #"X") andalso
                     ord >= 0 andalso ord < 128 andalso Array.sub (charMap, ord) < 0
                  then
                    (Array.update (charMap, ord, !nStates);
                     nStates := !nStates + 1)
                  else ();
                  r := !r + 1
                end
            val kStates = !nStates
          in
            if kStates <= 1 then ()
            else
              let
                val sets = Array.array (nNodes, [] : int list)
                val allStates = List.tabulate (kStates, fn i => i)
                val stateCnt = Array.array (kStates, 0)
                val patScore = ref 0
                val u = ref 0
              in
                while !u < nNodes do
                  (case DynArray.sub (postNodes, !u) of
                     PLeaf rIdx =>
                       let
                         val ch = String.sub (pat, rIdx)
                         val ord = Char.ord ch
                         val st = if ord >= 0 andalso ord < 128 then Array.sub (charMap, ord) else ~1
                       in
                         Array.update (sets, !u, if st >= 0 then [st] else allStates)
                       end
                   | PInternal cIdxs =>
                       let
                         val k = ref 0
                         val () = while !k < kStates do (Array.update (stateCnt, !k, 0); k := !k + 1)
                         val nKids = List.length cIdxs
                         val () =
                           List.app (fn cIdx =>
                             List.app (fn s => Array.update (stateCnt, s, Array.sub (stateCnt, s) + 1))
                                      (Array.sub (sets, cIdx))) cIdxs
                         val maxC = ref 0
                         val () =
                           let val j = ref 0
                           in
                             while !j < kStates do
                               (if Array.sub (stateCnt, !j) > !maxC then maxC := Array.sub (stateCnt, !j) else ();
                                j := !j + 1)
                           end
                         val bestS : int list ref = ref []
                         val () =
                           let val j = ref 0
                           in
                             while !j < kStates do
                               (if Array.sub (stateCnt, !j) = !maxC then bestS := !j :: (!bestS) else ();
                                j := !j + 1)
                           end
                       in
                         patScore := !patScore + (nKids - !maxC);
                         Array.update (sets, !u, List.rev (!bestS))
                       end;
                   u := !u + 1);
                totalScore := !totalScore + wt * (!patScore)
              end;
            p := !p + 1
          end;
      !totalScore
    end

  fun parsimonyScoreFitch (t : BioPhylo.tree, m : BioMsa.msa) : int =
    let
      val cm = compressMsa m
    in
      fitchScoreTree (t, m, cm)
    end
    handle exn => wrapExn exn

  fun parsimonyScoreSankoff {stepCost : char * char -> int} (t : BioPhylo.tree, m : BioMsa.msa) : int =
    let
      val cm = compressMsa m
      val () = checkTreeMatchesMsa (t, cm)
      val alpha = BioMsa.alphabetOf m
      val baseChars =
        case alpha of
          BioSeq.Dna => [#"A", #"C", #"G", #"T"]
        | BioSeq.Rna => [#"A", #"C", #"G", #"U"]
        | BioSeq.Protein => String.explode "ARNDCQEGHILKMFPSTWYV"
        | BioSeq.Custom => []
      val charSet : char list ref = ref []
      val seen = Array.array (128, false)
      fun addChar c =
        let
          val u = if alpha = BioSeq.Custom then c else Ascii.toUpperChar c
          val ord = Char.ord u
        in
          if u <> #"-" andalso u <> #"." andalso u <> #"?" andalso
             not ((alpha = BioSeq.Dna orelse alpha = BioSeq.Rna) andalso u = #"N") andalso
             not (alpha = BioSeq.Protein andalso u = #"X") andalso
             ord >= 0 andalso ord < 128 andalso not (Array.sub (seen, ord))
          then (Array.update (seen, ord, true); charSet := u :: (!charSet))
          else ()
        end
      val () = List.app addChar baseChars
      val () = Vector.app (fn pat =>
        let val i = ref 0 val len = String.size pat
        in while !i < len do (addChar (String.sub (pat, !i)); i := !i + 1)
        end) (#patterns cm)
      val states = Vector.fromList (List.rev (!charSet))
      val kStates = Vector.length states
      val charToState = Array.array (128, ~1)
      val () = Vector.appi (fn (i, c) => Array.update (charToState, Char.ord c, i)) states

      val costMat = Array2.tabulate Array2.RowMajor (kStates, kStates, fn (i, j) =>
        stepCost (Vector.sub (states, i), Vector.sub (states, j)))

      val nNodes = BioPhylo.nodeCount t
      datatype snode = SLeaf of int | SInternal of int list
      val postNodes = DynArray.new (nNodes, SLeaf 0)
      fun flatten (BioPhylo.Node {name, children, ...}) : int =
        case children of
          [] =>
            let
              val rIdx = valOf (StringMap.find (#rowIndex cm, valOf name))
              val idx = DynArray.length postNodes
            in DynArray.push (postNodes, SLeaf rIdx); idx
            end
        | _ =>
            let
              val cIdxs = List.map flatten children
              val idx = DynArray.length postNodes
            in DynArray.push (postNodes, SInternal cIdxs); idx
            end
      val _ = flatten (#root t)

      val infCost = 500000000
      val dp = Array2.array (nNodes, kStates, 0)
      val nP = #nPatterns cm
      val total = ref 0
      val p = ref 0
    in
      if kStates = 0 then 0
      else
        (while !p < nP do
           let
             val pat = Vector.sub (#patterns cm, !p)
             val wt = Vector.sub (#weights cm, !p)
             val u = ref 0
           in
             while !u < nNodes do
               (case DynArray.sub (postNodes, !u) of
                  SLeaf rIdx =>
                    let
                      val ch = String.sub (pat, rIdx)
                      val ord = Char.ord ch
                      val st = if ord >= 0 andalso ord < 128 then Array.sub (charToState, ord) else ~1
                      val masks4 =
                        if alpha = BioSeq.Dna orelse alpha = BioSeq.Rna then iupacMask4 ch else 0w0
                      val s = ref 0
                    in
                      while !s < kStates do
                        let
                          val allowed =
                            if st >= 0 then !s = st
                            else if (alpha = BioSeq.Dna orelse alpha = BioSeq.Rna) andalso !s < 4 then
                              Word32.andb (masks4, Word32.<< (0w1, Word.fromInt (!s))) <> 0w0
                            else true
                        in
                          Array2.update (dp, !u, !s, if allowed then 0 else infCost);
                          s := !s + 1
                        end
                    end
                | SInternal cIdxs =>
                    let val a = ref 0
                    in
                      while !a < kStates do
                        let
                          val sumC = ref 0
                          val () =
                            List.app (fn cIdx =>
                              let
                                val bestB = ref infCost
                                val b = ref 0
                              in
                                while !b < kStates do
                                  let
                                    val dc = Array2.sub (dp, cIdx, !b)
                                    val cand = if dc >= infCost then infCost else Array2.sub (costMat, !a, !b) + dc
                                  in
                                    if cand < !bestB then bestB := cand else ();
                                    b := !b + 1
                                  end;
                                sumC := !sumC + (!bestB)
                              end) cIdxs
                        in
                          Array2.update (dp, !u, !a, !sumC);
                          a := !a + 1
                        end
                    end;
                u := !u + 1);
             let
               val bestRoot = ref infCost
               val s = ref 0
             in
               while !s < kStates do
                 (if Array2.sub (dp, nNodes - 1, !s) < !bestRoot then
                    bestRoot := Array2.sub (dp, nNodes - 1, !s)
                  else ();
                  s := !s + 1);
               total := !total + wt * (!bestRoot)
             end;
             p := !p + 1
           end;
         !total)
    end
    handle exn => wrapExn exn

  (* ---- Unrooted Binary Tree Representation for Search (Parsimony & ML) ---- *)

  (* For n >= 3 leaves (0..n-1) and internal nodes (n..2n-3), edges (0..2n-4):
     Each node stores adjacent edges as (neighbor, edgeId) list *)
  type utree = {
    nLeaves : int,
    nNodes : int,
    nEdges : int,
    edgeU : int array,
    edgeV : int array,
    edgeLen : real array,
    adj : (int * int) list array (* node -> (neighbor, edgeId) list *)
  }

  fun utreeToPhylo (ut : utree, labels : string vector) : BioPhylo.tree =
    let
      val n = #nLeaves ut
    in
      if n = 1 then
        {name = NONE, rooted = false, root = mkLeafNode (0, Vector.sub (labels, 0), NONE)}
      else if n = 2 then
        let
          val bl = Array.sub (#edgeLen ut, 0) * 0.5
          val r = BioPhylo.Node {
            id = 0, name = NONE, branchLength = NONE, support = NONE, meta = [],
            children = [
              mkLeafNode (1, Vector.sub (labels, 0), SOME bl),
              mkLeafNode (2, Vector.sub (labels, 1), SOME bl)
            ]
          }
        in
          {name = NONE, rooted = false, root = r}
        end
      else
        let
          (* Root the output at internal node n *)
          val rootIdx = n
          fun buildNode (u : int, par : int, blOpt : real option) : BioPhylo.node =
            if u < n then
              mkLeafNode (0, Vector.sub (labels, u), blOpt)
            else
              let
                val nbrs = List.filter (fn (v, _) => v <> par) (Array.sub (#adj ut, u))
                val kids = List.map (fn (v, eId) =>
                  buildNode (v, u, SOME (Array.sub (#edgeLen ut, eId)))) nbrs
              in
                BioPhylo.Node {
                  id = 0, name = NONE, branchLength = blOpt,
                  support = NONE, meta = [], children = kids
                }
              end
          val r = buildNode (rootIdx, ~1, NONE)
        in
          {name = NONE, rooted = false, root = assignFreshIds r}
        end
    end

  fun phyloToUtree (t : BioPhylo.tree, rowIndex : int StringMap.map, nLeaves : int) : utree =
    let
      val () =
        if nLeaves < 3 then
          failBio (BioError.InvalidArgument, "TOO_FEW_TAXA", "topology search requires at least 3 taxa")
        else ()
      val maxNodes = 2 * nLeaves - 2
      val maxEdges = 2 * nLeaves - 3
      val edgeU = Array.array (maxEdges, 0)
      val edgeV = Array.array (maxEdges, 0)
      val edgeLen = Array.array (maxEdges, 0.05)
      val adj = Array.array (maxNodes, [] : (int * int) list)
      val nextInternal = ref nLeaves
      val nextEdge = ref 0

      fun addEdge (u : int, v : int, bl : real) : unit =
        let val eId = !nextEdge
        in
          nextEdge := eId + 1;
          Array.update (edgeU, eId, u);
          Array.update (edgeV, eId, v);
          Array.update (edgeLen, eId, Real.max (1.0e~6, bl));
          Array.update (adj, u, (v, eId) :: Array.sub (adj, u));
          Array.update (adj, v, (u, eId) :: Array.sub (adj, v))
        end

      (* Convert arbitrary rooted/unrooted/multifurcating tree into strictly binary unrooted *)
      fun convertSubtree (BioPhylo.Node {name, branchLength, children, ...}) : int * real =
        case children of
          [] =>
            let
              val rIdx =
                case name of
                  SOME nm =>
                    (case StringMap.find (rowIndex, nm) of
                       SOME idx => idx
                     | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF",
                                        "leaf '" ^ nm ^ "' not in MSA"))
                | NONE => failBio (BioError.InvalidArgument, "UNNAMED_LEAF", "unnamed leaf in tree")
            in
              (rIdx, Option.getOpt (branchLength, 0.05))
            end
        | [single] =>
            let
              val (cid, clen) = convertSubtree single
            in
              (cid, clen + Option.getOpt (branchLength, 0.0))
            end
        | c1 :: c2 :: rest =>
            let
              val (id1, l1) = convertSubtree c1
              val (id2, l2) = convertSubtree c2
              fun foldRest (curId, curLen, []) = (curId, curLen)
                | foldRest (curId, curLen, c :: cs) =
                    let
                      val (cid, clen) = convertSubtree c
                      val p = !nextInternal
                      val () = nextInternal := p + 1
                    in
                      addEdge (p, curId, curLen);
                      addEdge (p, cid, clen);
                      foldRest (p, 0.001, cs)
                    end
              val p0 = !nextInternal
              val () = nextInternal := p0 + 1
              val () = addEdge (p0, id1, l1)
              val () = addEdge (p0, id2, l2)
              val (topId, _) = foldRest (p0, 0.001, rest)
            in
              (topId, Option.getOpt (branchLength, 0.05))
            end

      val BioPhylo.Node {children = rootKids, ...} = #root t
      val () =
        case rootKids of
          [c1, c2] =>
            let
              val (id1, l1) = convertSubtree c1
              val (id2, l2) = convertSubtree c2
            in
              addEdge (id1, id2, l1 + l2)
            end
        | c1 :: c2 :: c3 :: rest =>
            let
              val (id1, l1) = convertSubtree c1
              val (id2, l2) = convertSubtree c2
              val (id3, l3) = convertSubtree c3
              fun combineRest ([], curId, curLen) = (curId, curLen)
                | combineRest (c :: cs, curId, curLen) =
                    let
                      val (cid, clen) = convertSubtree c
                      val p = !nextInternal
                      val () = nextInternal := p + 1
                    in
                      addEdge (p, curId, curLen);
                      addEdge (p, cid, clen);
                      combineRest (cs, p, 0.001)
                    end
              val (id3', l3') = combineRest (rest, id3, l3)
              val rNode = !nextInternal
              val () = nextInternal := rNode + 1
            in
              addEdge (rNode, id1, l1);
              addEdge (rNode, id2, l2);
              addEdge (rNode, id3', l3')
            end
        | _ => failBio (BioError.InvalidArgument, "INVALID_TREE_DEGREE", "invalid root children count")
    in
      {
        nLeaves = nLeaves,
        nNodes = maxNodes,
        nEdges = maxEdges,
        edgeU = edgeU,
        edgeV = edgeV,
        edgeLen = edgeLen,
        adj = adj
      }
    end

  fun cloneUtree (ut : utree) : utree =
    {
      nLeaves = #nLeaves ut,
      nNodes = #nNodes ut,
      nEdges = #nEdges ut,
      edgeU = Array.tabulate (#nEdges ut, fn i => Array.sub (#edgeU ut, i)),
      edgeV = Array.tabulate (#nEdges ut, fn i => Array.sub (#edgeV ut, i)),
      edgeLen = Array.tabulate (#nEdges ut, fn i => Array.sub (#edgeLen ut, i)),
      adj = Array.tabulate (#nNodes ut, fn i => Array.sub (#adj ut, i))
    }

  (* Replace neighbor oldNbr with newNbr on node u, keeping edge eId *)
  fun replaceAdjNeighbor (adj : (int * int) list array, u : int, oldNbr : int, newNbr : int, eId : int) : unit =
    Array.update (adj, u, List.map (fn (x, id) => if x = oldNbr then (newNbr, eId) else (x, id)) (Array.sub (adj, u)))

  fun setEdgeEndpoint (ut : utree, eId : int, oldNode : int, newNode : int) : unit =
    if Array.sub (#edgeU ut, eId) = oldNode then Array.update (#edgeU ut, eId, newNode)
    else Array.update (#edgeV ut, eId, newNode)

  (* NNI swap on internal edge eId = (u, v): swap neighbor b of u (via eb) with neighbor c of v (via ec) *)
  fun performNniSwap (ut : utree, u : int, v : int, b : int, eb : int, c : int, ec : int) : unit =
    (replaceAdjNeighbor (#adj ut, u, b, c, ec);
     replaceAdjNeighbor (#adj ut, v, c, b, eb);
     replaceAdjNeighbor (#adj ut, b, u, v, eb);
     replaceAdjNeighbor (#adj ut, c, v, u, ec);
     setEdgeEndpoint (ut, eb, u, v);
     setEdgeEndpoint (ut, ec, v, u))

  fun inferParsimony {seed : Word64.word, restarts : int} (m : BioMsa.msa) : {tree : BioPhylo.tree, score : int} =
    let
      val cm = compressMsa m
      val nSeq = #nSeq cm
      val nRestarts = if restarts < 1 then 1 else restarts
    in
      if nSeq <= 3 then
        let
          val dm = distanceMatrix PDistance m
          val t = bioNj dm
        in
          {tree = t, score = fitchScoreTree (t, m, cm)}
        end
      else
        let
          val bestTreeRef : BioPhylo.tree option ref = ref NONE
          val bestScoreRef : int ref = ref 1000000000
          val genRef = ref (Random.fromSeed seed)

          fun scoreUtree (ut : utree) : int =
            fitchScoreTree (utreeToPhylo (ut, #labels cm), m, cm)

          fun singleRestart () : BioPhylo.tree * int =
            let
              (* Fisher-Yates shuffle of taxon indices 0..nSeq-1 *)
              val order = Array.tabulate (nSeq, fn i => i)
              val i = ref (nSeq - 1)
              val () =
                while !i > 0 do
                  let
                    val (j, g') = Random.int (0, !i) (!genRef)
                    val tmp = Array.sub (order, !i)
                  in
                    genRef := g';
                    Array.update (order, !i, Array.sub (order, j));
                    Array.update (order, j, tmp);
                    i := !i - 1
                  end
              (* Stepwise addition starting from 3-taxon star *)
              val maxNodes = 2 * nSeq - 2
              val maxEdges = 2 * nSeq - 3
              val edgeU = Array.array (maxEdges, 0)
              val edgeV = Array.array (maxEdges, 0)
              val edgeLen = Array.array (maxEdges, 1.0)
              val adj = Array.array (maxNodes, [] : (int * int) list)
              val t0 = Array.sub (order, 0)
              val t1 = Array.sub (order, 1)
              val t2 = Array.sub (order, 2)
              val r0 = nSeq
              fun initEdge (eId, u, v) =
                (Array.update (edgeU, eId, u);
                 Array.update (edgeV, eId, v);
                 Array.update (adj, u, (v, eId) :: Array.sub (adj, u));
                 Array.update (adj, v, (u, eId) :: Array.sub (adj, v)))
              val () = (initEdge (0, r0, t0); initEdge (1, r0, t1); initEdge (2, r0, t2))
              val curNodes = ref (nSeq + 1)
              val curEdges = ref 3

              (* Build a sub-utree helper to score partial topologies *)
              fun scorePartial (nE : int, activeTax : int list) : int =
                let
                  (* Build BioPhylo.tree rooted at r0 for Fitch scoring on active leaves *)
                  fun mkNode (u, par) =
                    if u < nSeq then
                      mkLeafNode (0, Vector.sub (#labels cm, u), NONE)
                    else
                      let val nbrs = List.filter (fn (v, _) => v <> par) (Array.sub (adj, u))
                      in BioPhylo.Node {id = 0, name = NONE, branchLength = NONE,
                                        support = NONE, meta = [],
                                        children = List.map (fn (v, _) => mkNode (v, u)) nbrs}
                      end
                  val subTree = {name = NONE, rooted = false, root = mkNode (r0, ~1)}
                  (* Use direct Fitch on subTree over cm *)
                  val nP = #nPatterns cm
                  val alpha = BioMsa.alphabetOf m
                  val isNuc = (alpha = BioSeq.Dna orelse alpha = BioSeq.Rna)
                  val subNodeCnt = BioPhylo.nodeCount subTree
                  datatype pnode = PLeaf of int | PInternal of int list
                  val pArr = DynArray.new (subNodeCnt, PLeaf 0)
                  fun flat (BioPhylo.Node {name, children, ...}) =
                    case children of
                      [] =>
                        let val rIdx = valOf (StringMap.find (#rowIndex cm, valOf name))
                            val idx = DynArray.length pArr
                        in DynArray.push (pArr, PLeaf rIdx); idx
                        end
                    | _ =>
                        let val cs = List.map flat children
                            val idx = DynArray.length pArr
                        in DynArray.push (pArr, PInternal cs); idx
                        end
                  val _ = flat (#root subTree)
                  val tot = ref 0
                  val p = ref 0
                in
                  if isNuc then
                    let val masks = Array.array (subNodeCnt, 0w0 : Word32.word)
                    in
                      while !p < nP do
                        let
                          val pat = Vector.sub (#patterns cm, !p)
                          val wt = Vector.sub (#weights cm, !p)
                          val sc = ref 0
                          val u = ref 0
                        in
                          while !u < subNodeCnt do
                            (case DynArray.sub (pArr, !u) of
                               PLeaf rIdx => Array.update (masks, !u, iupacMask4 (String.sub (pat, rIdx)))
                             | PInternal cs =>
                                 let
                                   val mAcc = ref (0wxF : Word32.word)
                                   val first = ref true
                                 in
                                   List.app (fn c =>
                                     let val mc = Array.sub (masks, c)
                                     in
                                       if !first then (mAcc := mc; first := false)
                                       else
                                         let val inter = Word32.andb (!mAcc, mc)
                                         in
                                           if inter <> 0w0 then mAcc := inter
                                           else (sc := !sc + 1; mAcc := Word32.orb (!mAcc, mc))
                                         end
                                     end) cs;
                                   Array.update (masks, !u, !mAcc)
                                 end;
                             u := !u + 1);
                          tot := !tot + wt * (!sc);
                          p := !p + 1
                        end
                    end
                  else
                    let val _ = activeTax
                    in
                      (* Exact Fitch via full score when non-nucleotide *)
                      while !p < nP do
                        let
                          val pat = Vector.sub (#patterns cm, !p)
                          val wt = Vector.sub (#weights cm, !p)
                          val sets = Array.array (subNodeCnt, [] : char list)
                          val sc = ref 0
                          val u = ref 0
                        in
                          while !u < subNodeCnt do
                            (case DynArray.sub (pArr, !u) of
                               PLeaf rIdx =>
                                 let val ch = String.sub (pat, rIdx)
                                 in Array.update (sets, !u, if ch = #"-" orelse ch = #"." then [] else [ch])
                                 end
                             | PInternal cs =>
                                 let
                                   val cur = ref ([] : char list)
                                   val first = ref true
                                 in
                                   List.app (fn c =>
                                     let val scList = Array.sub (sets, c)
                                     in
                                       if List.null scList then ()
                                       else if !first then (cur := scList; first := false)
                                       else
                                         let
                                           val inter = List.filter (fn x => List.exists (fn y => x = y) scList) (!cur)
                                         in
                                           if not (List.null inter) then cur := inter
                                           else (sc := !sc + 1;
                                                 cur := (!cur) @ List.filter (fn y => not (List.exists (fn x => x = y) (!cur))) scList)
                                         end
                                     end) cs;
                                   Array.update (sets, !u, !cur)
                                 end;
                             u := !u + 1);
                          tot := !tot + wt * (!sc);
                          p := !p + 1
                        end
                    end;
                  !tot
                end

              val k = ref 3
              val activeTax = ref [t0, t1, t2]
            in
              while !k < nSeq do
                let
                  val newTax = Array.sub (order, !k)
                  val newInt = !curNodes
                  val nE = !curEdges
                  val bestEdge = ref 0
                  val bestSc = ref 1000000000
                  val e = ref 0
                in
                  activeTax := newTax :: (!activeTax);
                  while !e < nE do
                    let
                      val u = Array.sub (edgeU, !e)
                      val v = Array.sub (edgeV, !e)
                      val savedU = Array.sub (adj, u)
                      val savedV = Array.sub (adj, v)
                    in
                      (* Temporarily split edge e with newInt and attach newTax *)
                      Array.update (edgeV, !e, newInt);
                      Array.update (edgeU, nE, newInt); Array.update (edgeV, nE, v);
                      Array.update (edgeU, nE + 1, newInt); Array.update (edgeV, nE + 1, newTax);
                      replaceAdjNeighbor (adj, u, v, newInt, !e);
                      replaceAdjNeighbor (adj, v, u, newInt, nE);
                      Array.update (adj, newInt, [(u, !e), (v, nE), (newTax, nE + 1)]);
                      Array.update (adj, newTax, [(newInt, nE + 1)]);
                      let val sc = scorePartial (nE + 2, !activeTax)
                      in
                        if sc < !bestSc then (bestSc := sc; bestEdge := !e) else ()
                      end;
                      (* Restore *)
                      Array.update (edgeV, !e, v);
                      Array.update (adj, u, savedU);
                      Array.update (adj, v, savedV);
                      Array.update (adj, newInt, []);
                      Array.update (adj, newTax, []);
                      e := !e + 1
                    end;
                  (* Commit bestEdge *)
                  let
                    val be = !bestEdge
                    val u = Array.sub (edgeU, be)
                    val v = Array.sub (edgeV, be)
                  in
                    Array.update (edgeV, be, newInt);
                    Array.update (edgeU, nE, newInt); Array.update (edgeV, nE, v);
                    Array.update (edgeU, nE + 1, newInt); Array.update (edgeV, nE + 1, newTax);
                    replaceAdjNeighbor (adj, u, v, newInt, be);
                    replaceAdjNeighbor (adj, v, u, newInt, nE);
                    Array.update (adj, newInt, [(u, be), (v, nE), (newTax, nE + 1)]);
                    Array.update (adj, newTax, [(newInt, nE + 1)]);
                    curNodes := newInt + 1;
                    curEdges := nE + 2
                  end;
                  k := !k + 1
                end;

              (* NNI hill-climbing on completed utree *)
              let
                val ut : utree = {
                  nLeaves = nSeq,
                  nNodes = maxNodes,
                  nEdges = maxEdges,
                  edgeU = edgeU,
                  edgeV = edgeV,
                  edgeLen = edgeLen,
                  adj = adj
                }
                val curScore = ref (scoreUtree ut)
                val improved = ref true
              in
                while !improved do
                  let
                    val e = ref 0
                  in
                    improved := false;
                    while !e < maxEdges andalso not (!improved) do
                      let
                        val u = Array.sub (edgeU, !e)
                        val v = Array.sub (edgeV, !e)
                      in
                        if u >= nSeq andalso v >= nSeq then
                          let
                            val uNbrs = List.filter (fn (x, _) => x <> v) (Array.sub (adj, u))
                            val vNbrs = List.filter (fn (x, _) => x <> u) (Array.sub (adj, v))
                          in
                            case (uNbrs, vNbrs) of
                              ([(a, _), (b, eb)], [(c, ec), (d, ed)]) =>
                                let
                                  val _ = a
                                in
                                  performNniSwap (ut, u, v, b, eb, c, ec);
                                  let val s1 = scoreUtree ut
                                  in
                                    if s1 < !curScore then
                                      (curScore := s1; improved := true)
                                    else
                                      (performNniSwap (ut, u, v, c, ec, b, eb);
                                       performNniSwap (ut, u, v, b, eb, d, ed);
                                       let val s2 = scoreUtree ut
                                       in
                                         if s2 < !curScore then
                                           (curScore := s2; improved := true)
                                         else
                                           performNniSwap (ut, u, v, d, ed, b, eb)
                                       end)
                                  end
                                end
                            | _ => ()
                          end
                        else ();
                        e := !e + 1
                      end
                  end;
                (utreeToPhylo (ut, #labels cm), !curScore)
              end
            end

          val r = ref 0
        in
          while !r < nRestarts do
            let val (t, sc) = singleRestart ()
            in
              if sc < !bestScoreRef then
                (bestScoreRef := sc; bestTreeRef := SOME t)
              else ();
              r := !r + 1
            end;
          {tree = valOf (!bestTreeRef), score = !bestScoreRef}
        end
    end
    handle exn => wrapExn exn

  (* ---- Felsenstein Pruning Maximum Likelihood ---- *)

  val uniformRates : rate_model = {
    gammaCategories = 1,
    alpha = 1.0,
    propInvariant = 0.0
  }

  datatype subst_precomp =
      PreJc69
    | PreK80 of {kappa : real, beta : real}
    | PreF81 of {freqs : real vector, mu : real}
    | PreHky85 of {kappa : real, freqs : real vector, beta : real, piR : real, piY : real}
    | PreGtr of eigen_model

  fun validateFreqs (f0, f1, f2, f3) : real vector =
    let
      val v = Vector.fromList [f0, f1, f2, f3]
      val () = Vector.app (fn x =>
        if not (Real.isFinite x) orelse x <= 0.0 then
          failBio (BioError.InvalidArgument, "INVALID_FREQS", "base frequencies must be strictly positive")
        else ()) v
      val s = f0 + f1 + f2 + f3
    in
      Vector.map (fn x => x / s) v
    end

  fun precompSubst (model : ml_model) : subst_precomp * real vector * int =
    case model of
      MlJc69 => (PreJc69, Vector.fromList [0.25, 0.25, 0.25, 0.25], 0)
    | MlK80 {kappa} =>
        if not (Real.isFinite kappa) orelse kappa <= 0.0 then
          failBio (BioError.InvalidArgument, "INVALID_KAPPA", "kappa must be positive")
        else
          (PreK80 {kappa = kappa, beta = 1.0 / (kappa + 2.0)},
           Vector.fromList [0.25, 0.25, 0.25, 0.25], 1)
    | MlF81 {freqs} =>
        let
          val fv = validateFreqs freqs
          val sumSq = Vector.foldl (fn (x, acc) => acc + x * x) 0.0 fv
          val mu = 1.0 / Real.max (1.0e~12, 1.0 - sumSq)
        in
          (PreF81 {freqs = fv, mu = mu}, fv, 3)
        end
    | MlHky85 {kappa, freqs} =>
        if not (Real.isFinite kappa) orelse kappa <= 0.0 then
          failBio (BioError.InvalidArgument, "INVALID_KAPPA", "kappa must be positive")
        else
          let
            val fv = validateFreqs freqs
            val piA = Vector.sub (fv, 0)
            val piC = Vector.sub (fv, 1)
            val piG = Vector.sub (fv, 2)
            val piT = Vector.sub (fv, 3)
            val piR = piA + piG
            val piY = piC + piT
            val denom = 2.0 * (piA * piG + piC * piT) * kappa + 2.0 * piR * piY
            val beta = 1.0 / Real.max (1.0e~12, denom)
          in
            (PreHky85 {kappa = kappa, freqs = fv, beta = beta, piR = piR, piY = piY}, fv, 4)
          end
    | MlGtr {rates = {ac, ag, at, cg, ct, gt}, freqs} =>
        let
          val () = List.app (fn x =>
            if not (Real.isFinite x) orelse x <= 0.0 then
              failBio (BioError.InvalidArgument, "INVALID_GTR_RATES", "GTR exchangeability rates must be positive")
            else ()) [ac, ag, at, cg, ct, gt]
          val fv = validateFreqs freqs
          fun gtrExch (i, j) =
            case (i, j) of
              (1, 0) => ac | (2, 0) => ag | (3, 0) => at
            | (2, 1) => cg | (3, 1) => ct | (3, 2) => gt
            | _ => 1.0
          val em = buildEigenModel (4, fv, gtrExch)
        in
          (PreGtr em, #freqs em, 8)
        end

  (* Fill 16-entry row-major 4x4 matrix P(t) into array p16 *)
  fun evalSubst4x4 (pre : subst_precomp, t : real, p16 : real array) : unit =
    let
      val tSafe = if t < 0.0 then 0.0 else t
    in
      case pre of
        PreJc69 =>
          let
            val e = Math.exp (~4.0 * tSafe / 3.0)
            val diag = 0.25 + 0.75 * e
            val off = 0.25 - 0.25 * e
            val i = ref 0
          in
            while !i < 4 do
              let val j = ref 0
              in
                while !j < 4 do
                  (Array.update (p16, !i * 4 + !j, if !i = !j then diag else off);
                   j := !j + 1);
                i := !i + 1
              end
          end
      | PreK80 {kappa, beta} =>
          let
            val e1 = Math.exp (~4.0 * beta * tSafe)
            val e2 = Math.exp (~2.0 * beta * (kappa + 1.0) * tSafe)
            val pSame = 0.25 + 0.25 * e1 + 0.5 * e2
            val pTs = 0.25 + 0.25 * e1 - 0.5 * e2
            val pTv = 0.25 - 0.25 * e1
            val i = ref 0
          in
            while !i < 4 do
              let val j = ref 0
              in
                while !j < 4 do
                  let
                    val v =
                      if !i = !j then pSame
                      else if (!i + !j) = 2 orelse (!i + !j) = 4 then pTs
                      else pTv
                  in
                    Array.update (p16, !i * 4 + !j, if v < 0.0 then 0.0 else v);
                    j := !j + 1
                  end;
                i := !i + 1
              end
          end
      | PreF81 {freqs, mu} =>
          let
            val e = Math.exp (~mu * tSafe)
            val i = ref 0
          in
            while !i < 4 do
              let val j = ref 0
              in
                while !j < 4 do
                  let
                    val pj = Vector.sub (freqs, !j)
                    val v = if !i = !j then pj + (1.0 - pj) * e else pj * (1.0 - e)
                  in
                    Array.update (p16, !i * 4 + !j, if v < 0.0 then 0.0 else v);
                    j := !j + 1
                  end;
                i := !i + 1
              end
          end
      | PreHky85 {kappa, freqs, beta, piR, piY} =>
          let
            val e1 = Math.exp (~beta * tSafe)
            val eR = Math.exp (~beta * (piR * kappa + piY) * tSafe)
            val eY = Math.exp (~beta * (piY * kappa + piR) * tSafe)
            val i = ref 0
          in
            while !i < 4 do
              let
                val iPur = (!i = 0 orelse !i = 2)
                val sI = if iPur then piR else piY
                val eClass = if iPur then eR else eY
                val otherIdx = if !i = 0 then 2 else if !i = 2 then 0 else if !i = 1 then 3 else 1
                val piOther = Vector.sub (freqs, otherIdx)
                val j = ref 0
              in
                while !j < 4 do
                  let
                    val pj = Vector.sub (freqs, !j)
                    val jPur = (!j = 0 orelse !j = 2)
                    val v =
                      if !i = !j then
                        pj * (1.0 + ((1.0 - sI) / sI) * e1) + (piOther / sI) * eClass
                      else if iPur = jPur then
                        pj * (1.0 + ((1.0 - sI) / sI) * e1 - (1.0 / sI) * eClass)
                      else
                        pj * (1.0 - e1)
                  in
                    Array.update (p16, !i * 4 + !j, if v < 0.0 then 0.0 else v);
                    j := !j + 1
                  end;
                i := !i + 1
              end
          end
      | PreGtr em =>
          let
            val exps = Vector.map (fn lam => Math.exp (lam * tSafe)) (#evals em)
            val u = #evecs em
            val invS = #invSqrtFreqs em
            val s = #sqrtFreqs em
            val e0 = Vector.sub (exps, 0)
            val e1 = Vector.sub (exps, 1)
            val e2 = Vector.sub (exps, 2)
            val e3 = Vector.sub (exps, 3)
            val i = ref 0
          in
            while !i < 4 do
              let
                val invSi = Vector.sub (invS, !i)
                val u0i = Tensor.get (u, [!i, 0]) * e0
                val u1i = Tensor.get (u, [!i, 1]) * e1
                val u2i = Tensor.get (u, [!i, 2]) * e2
                val u3i = Tensor.get (u, [!i, 3]) * e3
                val j = ref 0
              in
                while !j < 4 do
                  let
                    val dot = u0i * Tensor.get (u, [!j, 0]) + u1i * Tensor.get (u, [!j, 1]) +
                              u2i * Tensor.get (u, [!j, 2]) + u3i * Tensor.get (u, [!j, 3])
                    val p = invSi * dot * Vector.sub (s, !j)
                  in
                    Array.update (p16, !i * 4 + !j, if p < 0.0 then 0.0 else p);
                    j := !j + 1
                  end;
                i := !i + 1
              end
          end
    end

  fun computeGammaRates (rm : rate_model) : {rates : real vector, weights : real vector, pInv : real, nRateParams : int} =
    let
      val k = #gammaCategories rm
      val alpha = #alpha rm
      val pInv = #propInvariant rm
      val () =
        if k < 1 then failBio (BioError.InvalidArgument, "INVALID_GAMMA_CATS", "gammaCategories must be >= 1")
        else if not (Real.isFinite alpha) orelse alpha <= 0.0 then
          failBio (BioError.InvalidArgument, "INVALID_ALPHA", "Gamma alpha must be > 0")
        else if not (Real.isFinite pInv) orelse pInv < 0.0 orelse pInv >= 1.0 then
          failBio (BioError.InvalidArgument, "INVALID_PINV", "propInvariant must lie in [0, 1)")
        else ()
      val varScale = 1.0 / (1.0 - pInv)
      val nRateParams = (if k > 1 then 1 else 0) + (if pInv > 0.0 then 1 else 0)
    in
      if k = 1 then
        {
          rates = Vector.fromList [varScale],
          weights = Vector.fromList [1.0 - pInv],
          pInv = pInv,
          nRateParams = nRateParams
        }
      else
        let
          val gDist = Dist.GammaDist {shape = alpha, rate = alpha}
          val kf = Real.fromInt k
          val cdfVals = Array.array (k + 1, 0.0)
          val () = Array.update (cdfVals, k, 1.0)
          val i = ref 1
          val () =
            while !i < k do
              let
                val prob = Real.fromInt (!i) / kf
                val q = Dist.quantile gDist prob
                val v = Special.regGammaP (alpha + 1.0, alpha * q)
              in
                Array.update (cdfVals, !i, v);
                i := !i + 1
              end
          val rawRates = Array.tabulate (k, fn idx =>
            let val r = kf * (Array.sub (cdfVals, idx + 1) - Array.sub (cdfVals, idx))
            in if r > 1.0e~12 then r else Dist.quantile gDist ((Real.fromInt idx + 0.5) / kf)
            end)
          val meanR = (Array.foldl op+ 0.0 rawRates) / kf
          val normFactor = if meanR > 0.0 then varScale / meanR else varScale
          val finalRates = Vector.tabulate (k, fn idx => Array.sub (rawRates, idx) * normFactor)
          val catW = (1.0 - pInv) / kf
          val finalWeights = Vector.tabulate (k, fn _ => catW)
        in
          {rates = finalRates, weights = finalWeights, pInv = pInv, nRateParams = nRateParams}
        end
    end

  (* Precompute leaf conditional likelihoods [pattern * 4 + base] and invariant mask [pattern * 4 + base] *)
  fun buildLeafLikelihoods (cm : compressed_msa) : real vector * real vector =
    let
      val nSeq = #nSeq cm
      val nP = #nPatterns cm
      val leafProbs = Array.array (nSeq * nP * 4, 0.0)
      val invMask = Array.array (nP * 4, 1.0)
      val p = ref 0
    in
      while !p < nP do
        let
          val pat = Vector.sub (#patterns cm, !p)
          val s = ref 0
        in
          while !s < nSeq do
            let
              val mk = iupacMask4 (String.sub (pat, !s))
              val baseOff = (!s * nP + !p) * 4
              val pOff = !p * 4
              val b = ref 0
            in
              while !b < 4 do
                let
                  val isSet = Word32.andb (mk, Word32.<< (0w1, Word.fromInt (!b))) <> 0w0
                  val bit = if isSet then 1.0 else 0.0
                in
                  Array.update (leafProbs, baseOff + !b, bit);
                  if not isSet then Array.update (invMask, pOff + !b, 0.0) else ();
                  b := !b + 1
                end;
              s := !s + 1
            end;
          p := !p + 1
        end;
      (Array.vector leafProbs, Array.vector invMask)
    end

  fun logLikelihood {model : ml_model, rates : rate_model} (t : BioPhylo.tree, m : BioMsa.msa) : real =
    let
      val alpha = BioMsa.alphabetOf m
      val () =
        if alpha <> BioSeq.Dna andalso alpha <> BioSeq.Rna then
          failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE",
                   "Felsenstein ML nucleotide model requires DNA or RNA MSA")
        else ()
      val cm = compressMsa m
      val () = checkTreeMatchesMsa (t, cm)
      val (pre, freqs, _) = precompSubst model
      val {rates = catRates, weights = catWeights, pInv, ...} = computeGammaRates rates
      val (leafProbs, invMask) = buildLeafLikelihoods cm
      val nP = #nPatterns cm
      val nNodes = BioPhylo.nodeCount t
      datatype mnode =
          MLeaf of int
        | MInternal of (int * real) list
      val postNodes = DynArray.new (nNodes, MLeaf 0)
      fun flatten (BioPhylo.Node {name, children, ...}) : int * real =
        case children of
          [] =>
            let
              val rIdx = valOf (StringMap.find (#rowIndex cm, valOf name))
              val idx = DynArray.length postNodes
            in DynArray.push (postNodes, MLeaf rIdx); (idx, 0.0)
            end
        | _ =>
            let
              val childPairs = List.map (fn c as BioPhylo.Node {branchLength, ...} =>
                let val (cIdx, _) = flatten c
                in (cIdx, Real.max (0.0, Option.getOpt (branchLength, 0.05)))
                end) children
              val idx = DynArray.length postNodes
            in DynArray.push (postNodes, MInternal childPairs); (idx, 0.0)
            end
      val _ = flatten (#root t)

      val nCats = Vector.length catRates
      val cl = Array.array (nNodes * nP * 4, 0.0)
      val logScale = Array.array (nNodes * nP, 0.0)
      val p16 = Array.array (16, 0.0)
      val catSiteL = Array2.array (nCats, nP, 0.0)
      val catSiteScale = Array2.array (nCats, nP, 0.0)

      val pi0 = Vector.sub (freqs, 0)
      val pi1 = Vector.sub (freqs, 1)
      val pi2 = Vector.sub (freqs, 2)
      val pi3 = Vector.sub (freqs, 3)

      val kCat = ref 0
    in
      while !kCat < nCats do
        let
          val rate = Vector.sub (catRates, !kCat)
          val u = ref 0
        in
          while !u < nNodes do
            (case DynArray.sub (postNodes, !u) of
               MLeaf rIdx =>
                 let
                   val srcOff = rIdx * nP * 4
                   val dstOff = !u * nP * 4
                   val sOff = !u * nP
                   val j = ref 0
                 in
                   while !j < nP * 4 do
                     (Array.update (cl, dstOff + !j, Vector.sub (leafProbs, srcOff + !j));
                      j := !j + 1);
                   let val p = ref 0
                   in while !p < nP do (Array.update (logScale, sOff + !p, 0.0); p := !p + 1)
                   end
                 end
             | MInternal childPairs =>
                 let
                   val dstOff = !u * nP * 4
                   val sOff = !u * nP
                   val p = ref 0
                   val () =
                     while !p < nP * 4 do (Array.update (cl, dstOff + !p, 1.0); p := !p + 1)
                   val () =
                     let val q = ref 0
                     in while !q < nP do (Array.update (logScale, sOff + !q, 0.0); q := !q + 1)
                     end
                   val () =
                     List.app (fn (cIdx, blen) =>
                       let
                         val () = evalSubst4x4 (pre, blen * rate, p16)
                         val cOff = cIdx * nP * 4
                         val csOff = cIdx * nP
                         val p00 = Array.sub (p16, 0)  val p01 = Array.sub (p16, 1)  val p02 = Array.sub (p16, 2)  val p03 = Array.sub (p16, 3)
                         val p10 = Array.sub (p16, 4)  val p11 = Array.sub (p16, 5)  val p12 = Array.sub (p16, 6)  val p13 = Array.sub (p16, 7)
                         val p20 = Array.sub (p16, 8)  val p21 = Array.sub (p16, 9)  val p22 = Array.sub (p16, 10) val p23 = Array.sub (p16, 11)
                         val p30 = Array.sub (p16, 12) val p31 = Array.sub (p16, 13) val p32 = Array.sub (p16, 14) val p33 = Array.sub (p16, 15)
                         val q = ref 0
                       in
                         while !q < nP do
                           let
                             val cq = cOff + !q * 4
                             val l0 = Array.sub (cl, cq)
                             val l1 = Array.sub (cl, cq + 1)
                             val l2 = Array.sub (cl, cq + 2)
                             val l3 = Array.sub (cl, cq + 3)
                             val dq = dstOff + !q * 4
                           in
                             Array.update (cl, dq,     Array.sub (cl, dq)     * (p00*l0 + p01*l1 + p02*l2 + p03*l3));
                             Array.update (cl, dq + 1, Array.sub (cl, dq + 1) * (p10*l0 + p11*l1 + p12*l2 + p13*l3));
                             Array.update (cl, dq + 2, Array.sub (cl, dq + 2) * (p20*l0 + p21*l1 + p22*l2 + p23*l3));
                             Array.update (cl, dq + 3, Array.sub (cl, dq + 3) * (p30*l0 + p31*l1 + p32*l2 + p33*l3));
                             Array.update (logScale, sOff + !q, Array.sub (logScale, sOff + !q) + Array.sub (logScale, csOff + !q));
                             q := !q + 1
                           end
                       end) childPairs
                   val q = ref 0
                 in
                   (* Per-node per-site rescaling to prevent underflow *)
                   while !q < nP do
                     let
                       val dq = dstOff + !q * 4
                       val v0 = Array.sub (cl, dq)
                       val v1 = Array.sub (cl, dq + 1)
                       val v2 = Array.sub (cl, dq + 2)
                       val v3 = Array.sub (cl, dq + 3)
                       val mx = Real.max (Real.max (v0, v1), Real.max (v2, v3))
                     in
                       if mx > 0.0 andalso mx < 1.0e~20 then
                         let val inv = 1.0 / mx
                         in
                           Array.update (cl, dq, v0 * inv);
                           Array.update (cl, dq + 1, v1 * inv);
                           Array.update (cl, dq + 2, v2 * inv);
                           Array.update (cl, dq + 3, v3 * inv);
                           Array.update (logScale, sOff + !q, Array.sub (logScale, sOff + !q) + Math.ln mx)
                         end
                       else ();
                       q := !q + 1
                     end
                 end;
             u := !u + 1);
          let
            val rootOff = (nNodes - 1) * nP * 4
            val rootSOff = (nNodes - 1) * nP
            val q = ref 0
          in
            while !q < nP do
              let
                val rq = rootOff + !q * 4
                val siteL = pi0 * Array.sub (cl, rq) + pi1 * Array.sub (cl, rq + 1) +
                            pi2 * Array.sub (cl, rq + 2) + pi3 * Array.sub (cl, rq + 3)
              in
                Array2.update (catSiteL, !kCat, !q, siteL);
                Array2.update (catSiteScale, !kCat, !q, Array.sub (logScale, rootSOff + !q));
                q := !q + 1
              end
          end;
          kCat := !kCat + 1
        end;

      (* Combine categories + invariant sites in log-space *)
      let
        val totalLogL = ref 0.0
        val q = ref 0
      in
        while !q < nP do
          let
            val wt = Real.fromInt (Vector.sub (#weights cm, !q))
            val maxLog = ref Real.negInf
            val logTerms = Array.array (nCats, Real.negInf)
            val c = ref 0
            val () =
              while !c < nCats do
                let
                  val sL = Array2.sub (catSiteL, !c, !q)
                  val sc = Array2.sub (catSiteScale, !c, !q)
                  val w = Vector.sub (catWeights, !c)
                  val lt = if sL > 0.0 andalso w > 0.0 then Math.ln (w * sL) + sc else Real.negInf
                in
                  Array.update (logTerms, !c, lt);
                  if lt > !maxLog then maxLog := lt else ();
                  c := !c + 1
                end
            val invTerm =
              if pInv > 0.0 then
                let
                  val q4 = !q * 4
                  val invProb = pi0 * Vector.sub (invMask, q4) + pi1 * Vector.sub (invMask, q4 + 1) +
                                pi2 * Vector.sub (invMask, q4 + 2) + pi3 * Vector.sub (invMask, q4 + 3)
                in
                  if invProb > 0.0 then Math.ln (pInv * invProb) else Real.negInf
                end
              else Real.negInf
            val () = if invTerm > !maxLog then maxLog := invTerm else ()
          in
            if Real.== (!maxLog, Real.negInf) then
              totalLogL := Real.negInf
            else
              let
                val sumExp = ref (if Real.== (invTerm, Real.negInf) then 0.0 else Math.exp (invTerm - !maxLog))
                val c2 = ref 0
              in
                while !c2 < nCats do
                  let val lt = Array.sub (logTerms, !c2)
                  in
                    if not (Real.== (lt, Real.negInf)) then
                      sumExp := !sumExp + Math.exp (lt - !maxLog)
                    else ();
                    c2 := !c2 + 1
                  end;
                totalLogL := !totalLogL + wt * (!maxLog + Math.ln (!sumExp))
              end;
            q := !q + 1
          end;
        !totalLogL
      end
    end
    handle exn => wrapExn exn

  (* ---- Fast Directed Partial Likelihoods for Edge Optimization, NNI & SPR ---- *)

  fun inferMl {
    model : ml_model,
    rates : rate_model,
    search : search_mode,
    optimizeModel : bool,
    startTree : BioPhylo.tree option,
    maxIters : int,
    tol : real
  } (m : BioMsa.msa) : ml_result =
    let
      val alpha = BioMsa.alphabetOf m
      val () =
        if alpha <> BioSeq.Dna andalso alpha <> BioSeq.Rna then
          failBio (BioError.InvalidArgument, "ALPHABET_INCOMPATIBLE",
                   "Felsenstein ML nucleotide model requires DNA or RNA MSA")
        else ()
      val cm = compressMsa m
      val nSeq = #nSeq cm
      val nP = #nPatterns cm
      val (leafProbs, invMask) = buildLeafLikelihoods cm
      val tolSafe = if tol > 0.0 then tol else 1.0e~4
      val maxIt = if maxIters > 0 then maxIters else 20

      val startT =
        case startTree of
          SOME t => (checkTreeMatchesMsa (t, cm); t)
        | NONE => bioNj (distanceMatrix Jc69 m)
    in
      if nSeq <= 2 then
        let
          val (_, _, nSubstP) = precompSubst model
          val {nRateParams, ...} = computeGammaRates rates
          val ll = logLikelihood {model = model, rates = rates} (startT, m)
          val nBranches = if nSeq = 2 then 1 else 0
          val kParams = Real.fromInt (nBranches + nSubstP + nRateParams)
          val aic = 2.0 * kParams - 2.0 * ll
          val bic = kParams * Math.ln (Real.fromInt (Int.max (1, #nSites cm))) - 2.0 * ll
        in
          {
            tree = startT,
            logLikelihood = ll,
            aic = aic,
            bic = bic,
            model = model,
            rates = rates,
            nniMoves = 0,
            sprMoves = 0
          }
        end
      else
        let
          val ut = phyloToUtree (startT, #rowIndex cm, nSeq)
          val nNodes = #nNodes ut
          val nEdges = #nEdges ut

          val curModel = ref model
          val curRates = ref rates
          val nniCount = ref 0
          val sprCount = ref 0

          (* Evaluate edge (u, v) likelihood given precomputed conditional arrays clU, scU, clV, scV *)
          fun computeDirectionalSubtree (
            pre : subst_precomp,
            catRates : real vector,
            target : int,
            blocked : int,
            clOut : real array,
            scOut : real array
          ) : unit =
            let
              val nCats = Vector.length catRates
              val p16 = Array.array (16, 0.0)
              fun fill (kCat : int, rate : real, u : int, par : int) : unit =
                let
                  val uOff = (kCat * nNodes + u) * nP * 4
                  val usOff = (kCat * nNodes + u) * nP
                in
                  if u < nSeq then
                    let
                      val srcOff = u * nP * 4
                      val j = ref 0
                    in
                      while !j < nP * 4 do
                        (Array.update (clOut, uOff + !j, Vector.sub (leafProbs, srcOff + !j));
                         j := !j + 1);
                      let val q = ref 0
                      in while !q < nP do (Array.update (scOut, usOff + !q, 0.0); q := !q + 1)
                      end
                    end
                  else
                    let
                      val nbrs = List.filter (fn (v, _) => v <> par) (Array.sub (#adj ut, u))
                      val j = ref 0
                      val () = while !j < nP * 4 do (Array.update (clOut, uOff + !j, 1.0); j := !j + 1)
                      val () =
                        let val q = ref 0
                        in while !q < nP do (Array.update (scOut, usOff + !q, 0.0); q := !q + 1)
                        end
                      val () =
                        List.app (fn (v, eId) =>
                          let
                            val () = fill (kCat, rate, v, u)
                            val () = evalSubst4x4 (pre, Array.sub (#edgeLen ut, eId) * rate, p16)
                            val vOff = (kCat * nNodes + v) * nP * 4
                            val vsOff = (kCat * nNodes + v) * nP
                            val p00 = Array.sub (p16, 0)  val p01 = Array.sub (p16, 1)  val p02 = Array.sub (p16, 2)  val p03 = Array.sub (p16, 3)
                            val p10 = Array.sub (p16, 4)  val p11 = Array.sub (p16, 5)  val p12 = Array.sub (p16, 6)  val p13 = Array.sub (p16, 7)
                            val p20 = Array.sub (p16, 8)  val p21 = Array.sub (p16, 9)  val p22 = Array.sub (p16, 10) val p23 = Array.sub (p16, 11)
                            val p30 = Array.sub (p16, 12) val p31 = Array.sub (p16, 13) val p32 = Array.sub (p16, 14) val p33 = Array.sub (p16, 15)
                            val q = ref 0
                          in
                            while !q < nP do
                              let
                                val vq = vOff + !q * 4
                                val l0 = Array.sub (clOut, vq)
                                val l1 = Array.sub (clOut, vq + 1)
                                val l2 = Array.sub (clOut, vq + 2)
                                val l3 = Array.sub (clOut, vq + 3)
                                val uq = uOff + !q * 4
                              in
                                Array.update (clOut, uq,     Array.sub (clOut, uq)     * (p00*l0 + p01*l1 + p02*l2 + p03*l3));
                                Array.update (clOut, uq + 1, Array.sub (clOut, uq + 1) * (p10*l0 + p11*l1 + p12*l2 + p13*l3));
                                Array.update (clOut, uq + 2, Array.sub (clOut, uq + 2) * (p20*l0 + p21*l1 + p22*l2 + p23*l3));
                                Array.update (clOut, uq + 3, Array.sub (clOut, uq + 3) * (p30*l0 + p31*l1 + p32*l2 + p33*l3));
                                Array.update (scOut, usOff + !q, Array.sub (scOut, usOff + !q) + Array.sub (scOut, vsOff + !q));
                                q := !q + 1
                              end
                          end) nbrs
                      val q = ref 0
                    in
                      while !q < nP do
                        let
                          val uq = uOff + !q * 4
                          val v0 = Array.sub (clOut, uq)
                          val v1 = Array.sub (clOut, uq + 1)
                          val v2 = Array.sub (clOut, uq + 2)
                          val v3 = Array.sub (clOut, uq + 3)
                          val mx = Real.max (Real.max (v0, v1), Real.max (v2, v3))
                        in
                          if mx > 0.0 andalso mx < 1.0e~20 then
                            let val inv = 1.0 / mx
                            in
                              Array.update (clOut, uq, v0 * inv);
                              Array.update (clOut, uq + 1, v1 * inv);
                              Array.update (clOut, uq + 2, v2 * inv);
                              Array.update (clOut, uq + 3, v3 * inv);
                              Array.update (scOut, usOff + !q, Array.sub (scOut, usOff + !q) + Math.ln mx)
                            end
                          else ();
                          q := !q + 1
                        end
                    end
                end
              val kCat = ref 0
            in
              while !kCat < nCats do
                (fill (!kCat, Vector.sub (catRates, !kCat), target, blocked);
                 kCat := !kCat + 1)
            end

          fun evalEdgePairLogL (
            pre : subst_precomp,
            freqs : real vector,
            catRates : real vector,
            catWeights : real vector,
            pInv : real,
            u : int,
            v : int,
            clArr : real array,
            scArr : real array,
            tEdge : real
          ) : real =
            let
              val nCats = Vector.length catRates
              val p16 = Array.array (16, 0.0)
              val pi0 = Vector.sub (freqs, 0)
              val pi1 = Vector.sub (freqs, 1)
              val pi2 = Vector.sub (freqs, 2)
              val pi3 = Vector.sub (freqs, 3)
              val catP = Array.array (nCats * 16, 0.0)
              val c = ref 0
              val () =
                while !c < nCats do
                  (evalSubst4x4 (pre, tEdge * Vector.sub (catRates, !c), p16);
                   let val z = ref 0
                   in while !z < 16 do (Array.update (catP, !c * 16 + !z, Array.sub (p16, !z)); z := !z + 1)
                   end;
                   c := !c + 1)
              val tot = ref 0.0
              val q = ref 0
            in
              while !q < nP do
                let
                  val wt = Real.fromInt (Vector.sub (#weights cm, !q))
                  val maxL = ref Real.negInf
                  val logTerms = Array.array (nCats, Real.negInf)
                  val k = ref 0
                  val () =
                    while !k < nCats do
                      let
                        val uOff = (!k * nNodes + u) * nP * 4 + !q * 4
                        val vOff = (!k * nNodes + v) * nP * 4 + !q * 4
                        val us = Array.sub (scArr, (!k * nNodes + u) * nP + !q)
                        val vs = Array.sub (scArr, (!k * nNodes + v) * nP + !q)
                        val pBase = !k * 16
                        val u0 = Array.sub (clArr, uOff)     val u1 = Array.sub (clArr, uOff + 1)
                        val u2 = Array.sub (clArr, uOff + 2) val u3 = Array.sub (clArr, uOff + 3)
                        val v0 = Array.sub (clArr, vOff)     val v1 = Array.sub (clArr, vOff + 1)
                        val v2 = Array.sub (clArr, vOff + 2) val v3 = Array.sub (clArr, vOff + 3)
                        val s0 = Array.sub (catP, pBase)      * v0 + Array.sub (catP, pBase + 1)  * v1 +
                                 Array.sub (catP, pBase + 2)  * v2 + Array.sub (catP, pBase + 3)  * v3
                        val s1 = Array.sub (catP, pBase + 4)  * v0 + Array.sub (catP, pBase + 5)  * v1 +
                                 Array.sub (catP, pBase + 6)  * v2 + Array.sub (catP, pBase + 7)  * v3
                        val s2 = Array.sub (catP, pBase + 8)  * v0 + Array.sub (catP, pBase + 9)  * v1 +
                                 Array.sub (catP, pBase + 10) * v2 + Array.sub (catP, pBase + 11) * v3
                        val s3 = Array.sub (catP, pBase + 12) * v0 + Array.sub (catP, pBase + 13) * v1 +
                                 Array.sub (catP, pBase + 14) * v2 + Array.sub (catP, pBase + 15) * v3
                        val siteL = pi0 * u0 * s0 + pi1 * u1 * s1 + pi2 * u2 * s2 + pi3 * u3 * s3
                        val w = Vector.sub (catWeights, !k)
                        val lt = if siteL > 0.0 andalso w > 0.0 then Math.ln (w * siteL) + us + vs else Real.negInf
                      in
                        Array.update (logTerms, !k, lt);
                        if lt > !maxL then maxL := lt else ();
                        k := !k + 1
                      end
                  val invT =
                    if pInv > 0.0 then
                      let
                        val q4 = !q * 4
                        val ip = pi0 * Vector.sub (invMask, q4) + pi1 * Vector.sub (invMask, q4 + 1) +
                                 pi2 * Vector.sub (invMask, q4 + 2) + pi3 * Vector.sub (invMask, q4 + 3)
                      in if ip > 0.0 then Math.ln (pInv * ip) else Real.negInf
                      end
                    else Real.negInf
                  val () = if invT > !maxL then maxL := invT else ()
                in
                  if Real.== (!maxL, Real.negInf) then
                    tot := Real.negInf
                  else
                    let
                      val sumE = ref (if Real.== (invT, Real.negInf) then 0.0 else Math.exp (invT - !maxL))
                      val c2 = ref 0
                    in
                      while !c2 < nCats do
                        let val lt = Array.sub (logTerms, !c2)
                        in
                          if not (Real.== (lt, Real.negInf)) then sumE := !sumE + Math.exp (lt - !maxL) else ();
                          c2 := !c2 + 1
                        end;
                      tot := !tot + wt * (!maxL + Math.ln (!sumE))
                    end;
                  q := !q + 1
                end;
              !tot
            end

          fun optimizeOneEdge (eId : int, clArr : real array, scArr : real array) : real =
            let
              val (pre, freqs, _) = precompSubst (!curModel)
              val {rates = catRates, weights = catWeights, pInv, ...} = computeGammaRates (!curRates)
              val u = Array.sub (#edgeU ut, eId)
              val v = Array.sub (#edgeV ut, eId)
              val () = computeDirectionalSubtree (pre, catRates, u, v, clArr, scArr)
              val () = computeDirectionalSubtree (pre, catRates, v, u, clArr, scArr)
              val curLen = Array.sub (#edgeLen ut, eId)
              val hi = Real.max (2.0, Real.min (10.0, curLen * 4.0 + 0.5))
              fun obj t = ~(evalEdgePairLogL (pre, freqs, catRates, catWeights, pInv, u, v, clArr, scArr, t))
              val (bestT, bestNegL) = brentMinimize {f = obj, a = 1.0e~6, b = hi, tol = 1.0e~5, maxIter = 30}
            in
              Array.update (#edgeLen ut, eId, bestT);
              ~bestNegL
            end

          fun optimizeAllBranches (rounds : int) : real =
            let
              val nCats = #gammaCategories (!curRates)
              val clArr = Array.array (nCats * nNodes * nP * 4, 0.0)
              val scArr = Array.array (nCats * nNodes * nP, 0.0)
              val prevLL = ref Real.negInf
              val r = ref 0
              val done = ref false
            in
              while !r < rounds andalso not (!done) do
                let
                  val e = ref 0
                  val lastLL = ref Real.negInf
                in
                  while !e < nEdges do
                    (lastLL := optimizeOneEdge (!e, clArr, scArr);
                     e := !e + 1);
                  if Real.abs (!lastLL - !prevLL) < tolSafe then done := true else ();
                  prevLL := !lastLL;
                  r := !r + 1
                end;
              !prevLL
            end

          fun currentLogL () : real =
            logLikelihood {model = !curModel, rates = !curRates} (utreeToPhylo (ut, #labels cm), m)

          fun optimizeParamsOnce () : unit =
            let
              val treeNow = utreeToPhylo (ut, #labels cm)
              fun sigmoid x = 1.0 / (1.0 + Math.exp (~x))
              fun logit p = Math.ln (p / (1.0 - p))
              fun softmax3 (a, b, c) =
                let
                  val ea = Math.exp (Real.min (30.0, Real.max (~30.0, a)))
                  val eb = Math.exp (Real.min (30.0, Real.max (~30.0, b)))
                  val ec = Math.exp (Real.min (30.0, Real.max (~30.0, c)))
                  val s = 1.0 + ea + eb + ec
                in
                  (ea / s, eb / s, ec / s, 1.0 / s)
                end
              fun invSoftmax3 (f0, f1, f2, f3) =
                (Math.ln (f0 / f3), Math.ln (f1 / f3), Math.ln (f2 / f3))

              val hasGamma = #gammaCategories (!curRates) > 1
              val hasPInv = #propInvariant (!curRates) > 0.0

              fun packRateParams () : real list =
                (if hasGamma then [Math.ln (Real.max (0.01, #alpha (!curRates)))] else []) @
                (if hasPInv then [logit (Real.max (1.0e~4, Real.min (0.99, #propInvariant (!curRates))))] else [])

              fun unpackRateParams (xs : real list) : rate_model =
                let
                  val (alphaVal, xs1) =
                    if hasGamma then
                      (Real.max (0.02, Real.min (100.0, Math.exp (Real.min (5.0, Real.max (~5.0, hd xs))))), tl xs)
                    else (#alpha (!curRates), xs)
                  val pInvVal =
                    if hasPInv then
                      Real.max (1.0e~5, Real.min (0.95, sigmoid (hd xs1)))
                    else #propInvariant (!curRates)
                in
                  {gammaCategories = #gammaCategories (!curRates), alpha = alphaVal, propInvariant = pInvVal}
                end

              val initList : real list =
                (case !curModel of
                   MlJc69 => []
                 | MlK80 {kappa} => [Math.ln (Real.max (0.05, kappa))]
                 | MlF81 {freqs} =>
                     let val (a, b, c) = invSoftmax3 freqs in [a, b, c] end
                 | MlHky85 {kappa, freqs} =>
                     let val (a, b, c) = invSoftmax3 freqs
                     in [Math.ln (Real.max (0.05, kappa)), a, b, c]
                     end
                 | MlGtr {rates = {ac, ag, at, cg, ct, gt}, freqs} =>
                     let val (a, b, c) = invSoftmax3 freqs
                     in
                       [Math.ln (ac / gt), Math.ln (ag / gt), Math.ln (at / gt),
                        Math.ln (cg / gt), Math.ln (ct / gt), a, b, c]
                     end) @ packRateParams ()

              fun unpackModel (v : real vector) : ml_model * rate_model =
                let
                  val lst = Vector.foldr op:: [] v
                  fun safeExp x = Math.exp (Real.min (6.0, Real.max (~6.0, x)))
                in
                  case !curModel of
                    MlJc69 => (MlJc69, unpackRateParams lst)
                  | MlK80 _ =>
                      (case lst of
                         lk :: rest => (MlK80 {kappa = safeExp lk}, unpackRateParams rest)
                       | _ => failBio (BioError.Format, "UNPACK_MODEL", "invalid K80 vector"))
                  | MlF81 _ =>
                      (case lst of
                         a :: b :: c :: rest =>
                           (MlF81 {freqs = softmax3 (a, b, c)}, unpackRateParams rest)
                       | _ => failBio (BioError.Format, "UNPACK_MODEL", "invalid F81 vector"))
                  | MlHky85 _ =>
                      (case lst of
                         lk :: a :: b :: c :: rest =>
                           (MlHky85 {kappa = safeExp lk, freqs = softmax3 (a, b, c)}, unpackRateParams rest)
                       | _ => failBio (BioError.Format, "UNPACK_MODEL", "invalid HKY85 vector"))
                  | MlGtr _ =>
                      (case lst of
                         r0 :: r1 :: r2 :: r3 :: r4 :: a :: b :: c :: rest =>
                           (MlGtr {
                              rates = {ac = safeExp r0, ag = safeExp r1, at = safeExp r2,
                                       cg = safeExp r3, ct = safeExp r4, gt = 1.0},
                              freqs = softmax3 (a, b, c)
                            }, unpackRateParams rest)
                       | _ => failBio (BioError.Format, "UNPACK_MODEL", "invalid GTR vector"))
                end
            in
              if List.null initList then ()
              else
                let
                  val initVec = Vector.fromList initList
                  val stepVec = Vector.map (fn _ => 0.25) initVec
                  val {params, ...} = Optimize.nelderMead {
                    objective = fn v =>
                      let val (md, rt) = unpackModel v
                      in ~(logLikelihood {model = md, rates = rt} (treeNow, m))
                      end,
                    initial = initVec,
                    step = stepVec,
                    tol = Real.max (1.0e~4, tolSafe),
                    maxIter = 80
                  }
                  val (bestMd, bestRt) = unpackModel params
                in
                  curModel := bestMd;
                  curRates := bestRt
                end
            end

          (* Initial branch length + optional model optimization *)
          val curLL = ref (optimizeAllBranches (if optimizeModel then 3 else 5))
          val () =
            if optimizeModel then
              (optimizeParamsOnce ();
               curLL := optimizeAllBranches 4)
            else ()

          (* NNI search pass *)
          fun runNni () : unit =
            let
              val nCats = #gammaCategories (!curRates)
              val clArr = Array.array (nCats * nNodes * nP * 4, 0.0)
              val scArr = Array.array (nCats * nNodes * nP, 0.0)
              val improved = ref true
              val pass = ref 0
            in
              while !improved andalso !pass < maxIt do
                let
                  val e = ref 0
                in
                  improved := false;
                  pass := !pass + 1;
                  while !e < nEdges andalso not (!improved) do
                    let
                      val u = Array.sub (#edgeU ut, !e)
                      val v = Array.sub (#edgeV ut, !e)
                    in
                      if u >= nSeq andalso v >= nSeq then
                        let
                          val uNbrs = List.filter (fn (x, _) => x <> v) (Array.sub (#adj ut, u))
                          val vNbrs = List.filter (fn (x, _) => x <> u) (Array.sub (#adj ut, v))
                        in
                          case (uNbrs, vNbrs) of
                            ([(a, _), (b, eb)], [(c, ec), (d, ed)]) =>
                              let
                                val _ = a
                                val savedLen = Array.sub (#edgeLen ut, !e)
                                val () = performNniSwap (ut, u, v, b, eb, c, ec)
                                val ll1 = optimizeOneEdge (!e, clArr, scArr)
                              in
                                if ll1 > !curLL + tolSafe then
                                  (curLL := ll1; nniCount := !nniCount + 1; improved := true)
                                else
                                  (performNniSwap (ut, u, v, c, ec, b, eb);
                                   Array.update (#edgeLen ut, !e, savedLen);
                                   performNniSwap (ut, u, v, b, eb, d, ed);
                                   let val ll2 = optimizeOneEdge (!e, clArr, scArr)
                                   in
                                     if ll2 > !curLL + tolSafe then
                                       (curLL := ll2; nniCount := !nniCount + 1; improved := true)
                                     else
                                       (performNniSwap (ut, u, v, d, ed, b, eb);
                                        Array.update (#edgeLen ut, !e, savedLen))
                                   end)
                              end
                          | _ => ()
                        end
                      else ();
                      e := !e + 1
                    end
                end
            end

          (* SPR search pass over internal prune edges *)
          fun runSpr () : unit =
            if nSeq < 4 then ()
            else
              let
                val nCats = #gammaCategories (!curRates)
                val clArr = Array.array (nCats * nNodes * nP * 4, 0.0)
                val scArr = Array.array (nCats * nNodes * nP, 0.0)
                val improved = ref true
                val pass = ref 0

                (* Collect all nodes in subtree on the `s` side of edge (p, s) *)
                fun collectSide (s : int, p : int, acc : bool array) : unit =
                  (Array.update (acc, s, true);
                   List.app (fn (nbr, _) =>
                     if nbr <> p then collectSide (nbr, s, acc) else ()) (Array.sub (#adj ut, s)))

                fun trySprOnEdge (pruneEId : int) : bool =
                  let
                    val p = Array.sub (#edgeU ut, pruneEId)
                    val s = Array.sub (#edgeV ut, pruneEId)
                    fun attempt (par : int, subRoot : int) : bool =
                      if par < nSeq then false
                      else
                        let
                          val pNbrs = List.filter (fn (x, _) => x <> subRoot) (Array.sub (#adj ut, par))
                        in
                          case pNbrs of
                            [(a, ea), (b, eb)] =>
                              let
                                val inSub = Array.array (nNodes, false)
                                val () = collectSide (subRoot, par, inSub)
                                val () = Array.update (inSub, par, true)
                                (* Save snapshot of utree *)
                                val savedU = Array.tabulate (nEdges, fn i => Array.sub (#edgeU ut, i))
                                val savedV = Array.tabulate (nEdges, fn i => Array.sub (#edgeV ut, i))
                                val savedL = Array.tabulate (nEdges, fn i => Array.sub (#edgeLen ut, i))
                                val savedAdj = Array.tabulate (nNodes, fn i => Array.sub (#adj ut, i))
                                fun restore () =
                                  let val i = ref 0
                                  in
                                    while !i < nEdges do
                                      (Array.update (#edgeU ut, !i, Array.sub (savedU, !i));
                                       Array.update (#edgeV ut, !i, Array.sub (savedV, !i));
                                       Array.update (#edgeLen ut, !i, Array.sub (savedL, !i));
                                       i := !i + 1);
                                    i := 0;
                                    while !i < nNodes do
                                      (Array.update (#adj ut, !i, Array.sub (savedAdj, !i));
                                       i := !i + 1)
                                  end

                                (* Prune par+subRoot: merge ea and eb into ea connecting (a, b) *)
                                val mergedLen = Array.sub (#edgeLen ut, ea) + Array.sub (#edgeLen ut, eb)
                                val () =
                                  (Array.update (#edgeU ut, ea, a);
                                   Array.update (#edgeV ut, ea, b);
                                   Array.update (#edgeLen ut, ea, mergedLen);
                                   replaceAdjNeighbor (#adj ut, a, par, b, ea);
                                   replaceAdjNeighbor (#adj ut, b, par, a, ea))

                                val bestTarget = ref ~1
                                val bestLL = ref (!curLL + tolSafe)
                                val bestLenS = ref (Array.sub (#edgeLen ut, pruneEId))
                                val bestLenX = ref 0.05
                                val bestLenY = ref 0.05
                                val te = ref 0
                              in
                                while !te < nEdges do
                                  let
                                    val tu = Array.sub (#edgeU ut, !te)
                                    val tv = Array.sub (#edgeV ut, !te)
                                  in
                                    if !te <> pruneEId andalso !te <> eb andalso !te <> ea andalso
                                       not (Array.sub (inSub, tu)) andalso not (Array.sub (inSub, tv))
                                    then
                                      let
                                        val origLen = Array.sub (#edgeLen ut, !te)
                                        val half = Real.max (1.0e~4, origLen * 0.5)
                                      in
                                        (* Regraft par onto target edge te = (tu, tv) using eb for (par, tv) *)
                                        Array.update (#edgeU ut, !te, tu); Array.update (#edgeV ut, !te, par);
                                        Array.update (#edgeLen ut, !te, half);
                                        Array.update (#edgeU ut, eb, par); Array.update (#edgeV ut, eb, tv);
                                        Array.update (#edgeLen ut, eb, half);
                                        replaceAdjNeighbor (#adj ut, tu, tv, par, !te);
                                        replaceAdjNeighbor (#adj ut, tv, tu, par, eb);
                                        Array.update (#adj ut, par, [(subRoot, pruneEId), (tu, !te), (tv, eb)]);
                                        let
                                          val ll = optimizeOneEdge (pruneEId, clArr, scArr)
                                        in
                                          if ll > !bestLL then
                                            (bestLL := ll;
                                             bestTarget := !te;
                                             bestLenS := Array.sub (#edgeLen ut, pruneEId);
                                             bestLenX := Array.sub (#edgeLen ut, !te);
                                             bestLenY := Array.sub (#edgeLen ut, eb))
                                          else ()
                                        end;
                                        (* Undo regraft on te while keeping pruned state *)
                                        Array.update (#edgeU ut, !te, tu); Array.update (#edgeV ut, !te, tv);
                                        Array.update (#edgeLen ut, !te, origLen);
                                        replaceAdjNeighbor (#adj ut, tu, par, tv, !te);
                                        replaceAdjNeighbor (#adj ut, tv, par, tu, !te)
                                      end
                                    else ();
                                    te := !te + 1
                                  end;
                                if !bestTarget >= 0 then
                                  let
                                    val bt = !bestTarget
                                    val tu = Array.sub (#edgeU ut, bt)
                                    val tv = Array.sub (#edgeV ut, bt)
                                  in
                                    Array.update (#edgeU ut, bt, tu); Array.update (#edgeV ut, bt, par);
                                    Array.update (#edgeLen ut, bt, !bestLenX);
                                    Array.update (#edgeU ut, eb, par); Array.update (#edgeV ut, eb, tv);
                                    Array.update (#edgeLen ut, eb, !bestLenY);
                                    Array.update (#edgeLen ut, pruneEId, !bestLenS);
                                    replaceAdjNeighbor (#adj ut, tu, tv, par, bt);
                                    replaceAdjNeighbor (#adj ut, tv, tu, par, eb);
                                    Array.update (#adj ut, par, [(subRoot, pruneEId), (tu, bt), (tv, eb)]);
                                    curLL := optimizeAllBranches 2;
                                    sprCount := !sprCount + 1;
                                    true
                                  end
                                else
                                  (restore (); false)
                              end
                          | _ => false
                        end
                  in
                    attempt (p, s) orelse attempt (s, p)
                  end
              in
                while !improved andalso !pass < maxIt do
                  let val e = ref 0
                  in
                    improved := false;
                    pass := !pass + 1;
                    while !e < nEdges andalso not (!improved) do
                      (if trySprOnEdge (!e) then improved := true else ();
                       e := !e + 1)
                  end
              end

          val () =
            case search of
              FixedTopology => ()
            | SearchNni =>
                (runNni ();
                 if optimizeModel then optimizeParamsOnce () else ();
                 curLL := optimizeAllBranches 3)
            | SearchSpr =>
                (runSpr ();
                 runNni ();
                 if optimizeModel then optimizeParamsOnce () else ();
                 curLL := optimizeAllBranches 3)

          val finalTree = utreeToPhylo (ut, #labels cm)
          val finalLL = currentLogL ()
          val (_, _, nSubstP) = precompSubst (!curModel)
          val {nRateParams, ...} = computeGammaRates (!curRates)
          val kParams = Real.fromInt (nEdges + nSubstP + nRateParams)
          val aic = 2.0 * kParams - 2.0 * finalLL
          val bic = kParams * Math.ln (Real.fromInt (Int.max (1, #nSites cm))) - 2.0 * finalLL
        in
          {
            tree = finalTree,
            logLikelihood = finalLL,
            aic = aic,
            bic = bic,
            model = !curModel,
            rates = !curRates,
            nniMoves = !nniCount,
            sprMoves = !sprCount
          }
        end
    end
    handle exn => wrapExn exn

  (* ---- Nonparametric Bootstrap ---- *)

  fun bootstrap {
    replicates : int,
    seed : Word64.word,
    infer : BioMsa.msa -> BioPhylo.tree
  } (refTree : BioPhylo.tree, m : BioMsa.msa) : {
    annotatedTree : BioPhylo.tree,
    replicateTrees : BioPhylo.tree list
  } =
    let
      val () =
        if replicates < 1 then
          failBio (BioError.InvalidArgument, "INVALID_REPLICATES", "bootstrap requires replicates >= 1")
        else ()
      val nCols = BioMsa.columnCount m
      val () =
        if nCols < 1 then
          failBio (BioError.InvalidArgument, "EMPTY_ALIGNMENT", "bootstrap requires MSA with >= 1 column")
        else ()
      val alpha = BioMsa.alphabetOf m
      val rows = BioMsa.rows m
      val nRows = Vector.length rows
      val rowStrs = Vector.map (fn (r : BioMsa.row) => BioSeq.toString (#aligned r)) rows

      val refLeaves = ListSort.sort String.compare (BioPhylo.leafNames refTree)
      val nTax = List.length refLeaves
      val () =
        if nTax <> nRows then
          failBio (BioError.InvalidArgument, "TAXA_MISMATCH",
                   "bootstrap refTree leaf count does not match MSA rows")
        else ()
      val taxaVec = Vector.fromList refLeaves
      val taxonIdx = Vector.foldli (fn (i, nm, mp) => StringMap.insert (mp, nm, i)) StringMap.empty taxaVec
      val () = Vector.app (fn (r : BioMsa.row) =>
        if StringMap.member (taxonIdx, #id r) then ()
        else failBio (BioError.InvalidArgument, "TAXA_MISMATCH",
                      "MSA row '" ^ #id r ^ "' missing from refTree")) rows

      val genRef = ref (Random.fromSeed seed)
      val repTreesRev : BioPhylo.tree list ref = ref []
      val splitCounts : int StringMap.map ref = ref StringMap.empty

      fun splitKey (sp : BioPhylo.split) : string =
        let
          val b = #sideA sp
          val flip = Vector.length b > 0 andalso not (Vector.sub (b, 0))
          val canon = if flip then Vector.map not b else b
        in
          CharVector.tabulate (Vector.length canon, fn i => if Vector.sub (canon, i) then #"1" else #"0")
        end

      val rep = ref 0
    in
      while !rep < replicates do
        let
          val cols = Array.array (nCols, 0)
          val c = ref 0
          val () =
            while !c < nCols do
              let val (idx, g') = Random.int (0, nCols - 1) (!genRef)
              in
                genRef := g';
                Array.update (cols, !c, idx);
                c := !c + 1
              end
          val resampledRows =
            List.tabulate (nRows, fn r =>
              let
                val origRow = Vector.sub (rows, r)
                val srcStr = Vector.sub (rowStrs, r)
                val buf = CharBuf.new nCols
                val j = ref 0
              in
                while !j < nCols do
                  (CharBuf.pushChar (buf, String.sub (srcStr, Array.sub (cols, !j)));
                   j := !j + 1);
                {
                  id = #id origRow,
                  description = #description origRow,
                  aligned = BioSeq.fromString alpha (CharBuf.toString buf)
                }
              end)
          val repMsa = BioMsa.fromRows {alphabet = alpha, rows = resampledRows, meta = NONE}
          val repTree = infer repMsa
          val () = repTreesRev := repTree :: (!repTreesRev)
          (* Deduplicate splits per replicate (e.g. across degree-2 root) *)
          val repSet =
            List.foldl (fn (sp, st) => StringSet.add (st, splitKey sp))
                       StringSet.empty (BioPhylo.splits repTree)
        in
          List.app (fn k =>
            let val prev = Option.getOpt (StringMap.find (!splitCounts, k), 0)
            in splitCounts := StringMap.insert (!splitCounts, k, prev + 1)
            end) (StringSet.toList repSet);
          rep := !rep + 1
        end;

      (* Map 0..100 support onto internal nodes of refTree *)
      let
        fun annotateNode (BioPhylo.Node {id, name, branchLength, support, meta, children}, isRoot : bool)
            : BioPhylo.node * int list =
          case children of
            [] =>
              let val idx = valOf (StringMap.find (taxonIdx, valOf name))
              in
                (BioPhylo.Node {id = id, name = name, branchLength = branchLength,
                                support = support, meta = meta, children = []}, [idx])
              end
          | _ =>
              let
                val pairs = List.map (fn ch => annotateNode (ch, false)) children
                val newKids = List.map #1 pairs
                val descLeaves = List.concat (List.map #2 pairs)
                val nDesc = List.length descLeaves
                val newSup =
                  if isRoot orelse nDesc <= 1 orelse nDesc >= nTax - 1 then support
                  else
                    let
                      val arr = Array.array (nTax, false)
                      val () = List.app (fn i => Array.update (arr, i, true)) descLeaves
                      val flip = not (Array.sub (arr, 0))
                      val key = CharVector.tabulate (nTax, fn i =>
                        let val b = Array.sub (arr, i)
                        in if (if flip then not b else b) then #"1" else #"0"
                        end)
                      val cnt = Option.getOpt (StringMap.find (!splitCounts, key), 0)
                    in
                      SOME (100.0 * Real.fromInt cnt / Real.fromInt replicates)
                    end
              in
                (BioPhylo.Node {id = id, name = name, branchLength = branchLength,
                                support = newSup, meta = meta, children = newKids}, descLeaves)
              end
        val (annRoot, _) = annotateNode (#root refTree, true)
      in
        {
          annotatedTree = {name = #name refTree, rooted = #rooted refTree, root = annRoot},
          replicateTrees = List.rev (!repTreesRev)
        }
      end
    end
    handle exn => wrapExn exn
end
