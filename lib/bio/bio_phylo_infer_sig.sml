(* Evolutionary substitution models and phylogenetic tree inference: pairwise
   evolutionary distances (`p`, JC69, K80, F81, F84, TN93, LogDet, Poisson,
   JTT, WAG), UPGMA, Neighbor-Joining (NJ), BioNJ, Fitch & Sankoff Maximum
   Parsimony, Felsenstein pruning Maximum Likelihood (JC69, K80, F81, HKY85,
   GTR + Yang discrete Gamma + Invariant sites + NNI/SPR topology search),
   and Felsenstein nonparametric bootstrap support mapping.

   Area: Science and engineering *)
signature BIO_PHYLO_INFER =
sig
  (* ---- Types ---- *)

  (* Pairwise evolutionary distance estimator model. *)
  datatype dist_model =
      PDistance    (* Uncorrected fraction of differing sites. *)
    | Jc69         (* Jukes-Cantor (1969) equal-rate nucleotide correction. *)
    | K80          (* Kimura 2-parameter (1980) transition/transversion correction. *)
    | F81          (* Felsenstein (1981) unequal base frequencies. *)
    | F84          (* Felsenstein (1984) Ts/Tv + unequal base frequencies. *)
    | Tn93         (* Tamura-Nei (1993) separate purine/pyrimidine transitions. *)
    | LogDet       (* Lake / Lockhart LogDet non-stationary distance. *)
    | Poisson      (* Protein Poisson correction `-ln(1 - p)`. *)
    | Jtt          (* Protein Jones-Taylor-Thornton ML pairwise distance. *)
    | Wag          (* Protein Whelan-Goldman ML pairwise distance. *)

  (* Continuous-time Markov substitution model for Felsenstein ML likelihood. *)
  datatype ml_model =
      MlJc69
    | MlK80 of {kappa : real}
    | MlF81 of {freqs : real * real * real * real}
    | MlHky85 of {kappa : real, freqs : real * real * real * real}
    | MlGtr of {
        rates : {ac : real, ag : real, at : real, cg : real, ct : real, gt : real},
        freqs : real * real * real * real
      }

  (* Among-site rate heterogeneity model (Yang 1994 discrete Gamma + invariant sites). *)
  type rate_model = {
    gammaCategories : int, (* `1` disables Gamma; typically `4` discrete median/mean categories. *)
    alpha : real,          (* Gamma shape parameter `alpha > 0`. *)
    propInvariant : real   (* Proportion of invariant sites `pInv in [0, 1)`. *)
  }

  (* Topology search heuristic for Maximum Likelihood inference. *)
  datatype search_mode =
      FixedTopology  (* Optimize branch lengths and model parameters on the starting tree only. *)
    | SearchNni      (* Nearest-Neighbor Interchange hill-climbing. *)
    | SearchSpr      (* Subtree Pruning and Regrafting + NNI hill-climbing. *)

  (* Named symmetric distance matrix used by UPGMA, NJ, and BioNJ. *)
  type dist_matrix = {
    labels : string vector,
    matrix : LinAlg.mat
  }

  (* Maximum Likelihood evaluation / inference result. *)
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

  (* ---- Distance Matrices & Distance-Based Reconstruction ---- *)

  (* `distanceMatrix model m` computes the pairwise evolutionary distance matrix of alignment `m` under `model`.

     Raises: `BioError.BioError` with `InvalidArgument` if `model` is incompatible with `BioMsa.alphabetOf m`. *)
  val distanceMatrix : dist_model -> BioMsa.msa -> dist_matrix

  (* `upgma dm` reconstructs an ultrametric rooted tree from `dm` via UPGMA. *)
  val upgma : dist_matrix -> BioPhylo.tree

  (* `neighborJoining dm` reconstructs an additive unrooted tree from `dm` via Saitou-Nei Neighbor-Joining. *)
  val neighborJoining : dist_matrix -> BioPhylo.tree

  (* `bioNj dm` reconstructs an unrooted tree from `dm` via Gascuel (1997) variance-weighted BioNJ. *)
  val bioNj : dist_matrix -> BioPhylo.tree

  (* ---- Maximum Parsimony ---- *)

  (* `parsimonyScoreFitch (t, m)` computes the exact Fitch (1971) unweighted parsimony score of `t` on `m`. *)
  val parsimonyScoreFitch : BioPhylo.tree * BioMsa.msa -> int

  (* `parsimonyScoreSankoff {stepCost} (t, m)` computes the exact weighted Sankoff (1975) parsimony score of `t` on `m`. *)
  val parsimonyScoreSankoff : {stepCost : char * char -> int} -> BioPhylo.tree * BioMsa.msa -> int

  (* `inferParsimony {seed, restarts} m` searches for a minimum-parsimony tree via stepwise addition + SPR/NNI. *)
  val inferParsimony : {seed : Word64.word, restarts : int} -> BioMsa.msa -> {
    tree : BioPhylo.tree,
    score : int
  }

  (* ---- Felsenstein Pruning Maximum Likelihood & Bootstrap ---- *)

  (* `uniformRates` is single-rate homogeneity (`gammaCategories = 1`, `alpha = 1.0`, `propInvariant = 0.0`). *)
  val uniformRates : rate_model

  (* `logLikelihood {model, rates} (t, m)` evaluates the exact Felsenstein pruning log-likelihood of `(t, m)` with log-space underflow scaling. *)
  val logLikelihood : {model : ml_model, rates : rate_model} -> BioPhylo.tree * BioMsa.msa -> real

  (* `inferMl {model, rates, search, optimizeModel, startTree, maxIters, tol} m` infers the Maximum Likelihood tree, branch lengths, and AIC/BIC. *)
  val inferMl : {
    model : ml_model,
    rates : rate_model,
    search : search_mode,
    optimizeModel : bool,
    startTree : BioPhylo.tree option,
    maxIters : int,
    tol : real
  } -> BioMsa.msa -> ml_result

  (* `bootstrap {replicates, seed, infer} (refTree, m)` computes nonparametric column-bootstrap support on `refTree`.

     Draws `replicates` resampled alignments deterministically via `Random.gen`,
     runs `infer` on each replicate, and maps 0..100 split support onto `refTree`. *)
  val bootstrap : {
    replicates : int,
    seed : Word64.word,
    infer : BioMsa.msa -> BioPhylo.tree
  } -> BioPhylo.tree * BioMsa.msa -> {
    annotatedTree : BioPhylo.tree,
    replicateTrees : BioPhylo.tree list
  }
end
