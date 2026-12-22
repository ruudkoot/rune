# signature BIO_PHYLO_INFER

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PHYLO_INFER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_phylo\_infer\_sig.sml](../../../../lib/bio/bio_phylo_infer_sig.sml) |

## Synopsis

```sml
signature BIO_PHYLO_INFER
structure BioPhyloInfer :> BIO_PHYLO_INFER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPhyloInfer`](../str/BioPhyloInfer.md) |  | [lib/bio/bio\_phylo\_infer.sml](../../../../lib/bio/bio_phylo_infer.sml) |

Evolutionary substitution models and phylogenetic tree inference: pairwise
evolutionary distances (`p`, JC69, K80, F81, F84, TN93, LogDet, Poisson,
JTT, WAG), UPGMA, Neighbor-Joining (NJ), BioNJ, Fitch &amp; Sankoff Maximum
Parsimony, Felsenstein pruning Maximum Likelihood (JC69, K80, F81, HKY85,
GTR + Yang discrete Gamma + Invariant sites + NNI/SPR topology search),
and Felsenstein nonparametric bootstrap support mapping.

## Contents

[Types](#types) &middot;
[Distance Matrices &amp; Distance-Based Reconstruction](#distance-matrices--distance-based-reconstruction) &middot;
[Maximum Parsimony](#maximum-parsimony) &middot;
[Felsenstein Pruning Maximum Likelihood &amp; Bootstrap](#felsenstein-pruning-maximum-likelihood--bootstrap)

## Interface

<pre>
signature BIO_PHYLO_INFER =
sig
  datatype <a href="#type-dist_model">dist_model</a> =
      <a href="#con-pdistance">PDistance</a>
    | <a href="#con-jc69">Jc69</a>
    | <a href="#con-k80">K80</a>
    | <a href="#con-f81">F81</a>
    | <a href="#con-f84">F84</a>
    | <a href="#con-tn93">Tn93</a>
    | <a href="#con-logdet">LogDet</a>
    | <a href="#con-poisson">Poisson</a>
    | <a href="#con-jtt">Jtt</a>
    | <a href="#con-wag">Wag</a>
  datatype <a href="#type-ml_model">ml_model</a> =
      <a href="#con-mljc69">MlJc69</a>
    | <a href="#con-mlk80">MlK80</a> of {<a href="#fld-mlk80.kappa">kappa</a> : real}
    | <a href="#con-mlf81">MlF81</a> of {<a href="#fld-mlf81.freqs">freqs</a> : real * real * real * real}
    | <a href="#con-mlhky85">MlHky85</a> of {<a href="#fld-mlhky85.kappa">kappa</a> : real, <a href="#fld-mlhky85.freqs">freqs</a> : real * real * real * real}
    | <a href="#con-mlgtr">MlGtr</a> of {
        <a href="#fld-mlgtr.rates">rates</a> : {ac : real, ag : real, at : real, cg : real, ct : real, gt : real},
        <a href="#fld-mlgtr.freqs">freqs</a> : real * real * real * real
      }
  type <a href="#type-rate_model">rate_model</a> = {
    <a href="#fld-rate_model.gammacategories">gammaCategories</a> : int,
    <a href="#fld-rate_model.alpha">alpha</a> : real,
    <a href="#fld-rate_model.propinvariant">propInvariant</a> : real
  }
  datatype <a href="#type-search_mode">search_mode</a> =
      <a href="#con-fixedtopology">FixedTopology</a>
    | <a href="#con-searchnni">SearchNni</a>
    | <a href="#con-searchspr">SearchSpr</a>
  type <a href="#type-dist_matrix">dist_matrix</a> = {
    <a href="#fld-dist_matrix.labels">labels</a> : string vector,
    <a href="#fld-dist_matrix.matrix">matrix</a> : LinAlg.mat
  }
  type <a href="#type-ml_result">ml_result</a> = {
    <a href="#fld-ml_result.tree">tree</a> : BioPhylo.tree,
    <a href="#fld-ml_result.loglikelihood">logLikelihood</a> : real,
    <a href="#fld-ml_result.aic">aic</a> : real,
    <a href="#fld-ml_result.bic">bic</a> : real,
    <a href="#fld-ml_result.model">model</a> : ml_model,
    <a href="#fld-ml_result.rates">rates</a> : rate_model,
    <a href="#fld-ml_result.nnimoves">nniMoves</a> : int,
    <a href="#fld-ml_result.sprmoves">sprMoves</a> : int
  }
  val <a href="#val-distancematrix">distanceMatrix</a> : dist_model -&gt; BioMsa.msa -&gt; dist_matrix
  val <a href="#val-upgma">upgma</a> : dist_matrix -&gt; BioPhylo.tree
  val <a href="#val-neighborjoining">neighborJoining</a> : dist_matrix -&gt; BioPhylo.tree
  val <a href="#val-bionj">bioNj</a> : dist_matrix -&gt; BioPhylo.tree
  val <a href="#val-parsimonyscorefitch">parsimonyScoreFitch</a> : BioPhylo.tree * BioMsa.msa -&gt; int
  val <a href="#val-parsimonyscoresankoff">parsimonyScoreSankoff</a> : {<a href="#fld-parsimonyscoresankoff.stepcost">stepCost</a> : char * char -&gt; int} -&gt; BioPhylo.tree * BioMsa.msa -&gt; int
  val <a href="#val-inferparsimony">inferParsimony</a> : {<a href="#fld-inferparsimony.seed">seed</a> : Word64.word, <a href="#fld-inferparsimony.restarts">restarts</a> : int} -&gt; BioMsa.msa -&gt; {
    tree : BioPhylo.tree,
    score : int
  }
  val <a href="#val-uniformrates">uniformRates</a> : rate_model
  val <a href="#val-loglikelihood">logLikelihood</a> : {<a href="#fld-loglikelihood.model">model</a> : ml_model, <a href="#fld-loglikelihood.rates">rates</a> : rate_model} -&gt; BioPhylo.tree * BioMsa.msa -&gt; real
  val <a href="#val-inferml">inferMl</a> : {
    <a href="#fld-inferml.model">model</a> : ml_model,
    <a href="#fld-inferml.rates">rates</a> : rate_model,
    <a href="#fld-inferml.search">search</a> : search_mode,
    <a href="#fld-inferml.optimizemodel">optimizeModel</a> : bool,
    <a href="#fld-inferml.starttree">startTree</a> : BioPhylo.tree option,
    <a href="#fld-inferml.maxiters">maxIters</a> : int,
    <a href="#fld-inferml.tol">tol</a> : real
  } -&gt; BioMsa.msa -&gt; ml_result
  val <a href="#val-bootstrap">bootstrap</a> : {
    <a href="#fld-bootstrap.replicates">replicates</a> : int,
    <a href="#fld-bootstrap.seed">seed</a> : Word64.word,
    <a href="#fld-bootstrap.infer">infer</a> : BioMsa.msa -&gt; BioPhylo.tree
  } -&gt; BioPhylo.tree * BioMsa.msa -&gt; {
    annotatedTree : BioPhylo.tree,
    replicateTrees : BioPhylo.tree list
  }
end
</pre>

## Types

### <a name="type-dist_model"></a>`dist_model`

```sml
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
```

Pairwise evolutionary distance estimator model.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pdistance"></a>`PDistance` |  | Uncorrected fraction of differing sites. |
| <a name="con-jc69"></a>`Jc69` |  | Jukes-Cantor (1969) equal-rate nucleotide correction. |
| <a name="con-k80"></a>`K80` |  | Kimura 2-parameter (1980) transition/transversion correction. |
| <a name="con-f81"></a>`F81` |  | Felsenstein (1981) unequal base frequencies. |
| <a name="con-f84"></a>`F84` |  | Felsenstein (1984) Ts/Tv + unequal base frequencies. |
| <a name="con-tn93"></a>`Tn93` |  | Tamura-Nei (1993) separate purine/pyrimidine transitions. |
| <a name="con-logdet"></a>`LogDet` |  | Lake / Lockhart LogDet non-stationary distance. |
| <a name="con-poisson"></a>`Poisson` |  | Protein Poisson correction `-ln(1 - p)`. |
| <a name="con-jtt"></a>`Jtt` |  | Protein Jones-Taylor-Thornton ML pairwise distance. |
| <a name="con-wag"></a>`Wag` |  | Protein Whelan-Goldman ML pairwise distance. |

### <a name="type-ml_model"></a>`ml_model`

```sml
datatype ml_model =
    MlJc69
  | MlK80 of {kappa : real}
  | MlF81 of {freqs : real * real * real * real}
  | MlHky85 of {kappa : real, freqs : real * real * real * real}
  | MlGtr of {
      rates : {ac : real, ag : real, at : real, cg : real, ct : real, gt : real},
      freqs : real * real * real * real
    }
```

Continuous-time Markov substitution model for Felsenstein ML likelihood.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mljc69"></a>`MlJc69` |  |  |
| <a name="con-mlk80"></a>`MlK80` | `{kappa : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlk80.kappa"></a>`kappa` | `real` |  |
| <a name="con-mlf81"></a>`MlF81` | `{freqs : real * real * real * real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlf81.freqs"></a>`freqs` | `real * real * real * real` |  |
| <a name="con-mlhky85"></a>`MlHky85` | `{kappa : real, freqs : real * real * real * real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlhky85.kappa"></a>`kappa` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlhky85.freqs"></a>`freqs` | `real * real * real * real` |  |
| <a name="con-mlgtr"></a>`MlGtr` | `{ rates : {ac : real, ag : real, at : real, cg : real, ct : real, gt : real}, freqs : real * real * real * real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlgtr.rates"></a>`rates` | `{ac : real, ag : real, at : real, cg : real, ct : real, gt : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlgtr.freqs"></a>`freqs` | `real * real * real * real` |  |

### <a name="type-rate_model"></a>`rate_model`

```sml
type rate_model = {
  gammaCategories : int,
  alpha : real,
  propInvariant : real
}
```

Among-site rate heterogeneity model (Yang 1994 discrete Gamma + invariant sites).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rate_model.gammacategories"></a>`gammaCategories` | `int` | `1` disables Gamma; typically `4` discrete median/mean categories. |
| <a name="fld-rate_model.alpha"></a>`alpha` | `real` | Gamma shape parameter `alpha > 0`. |
| <a name="fld-rate_model.propinvariant"></a>`propInvariant` | `real` | Proportion of invariant sites `pInv in [0, 1)`. |

### <a name="type-search_mode"></a>`search_mode`

```sml
datatype search_mode =
    FixedTopology
  | SearchNni
  | SearchSpr
```

Topology search heuristic for Maximum Likelihood inference.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fixedtopology"></a>`FixedTopology` |  | Optimize branch lengths and model parameters on the starting tree only. |
| <a name="con-searchnni"></a>`SearchNni` |  | Nearest-Neighbor Interchange hill-climbing. |
| <a name="con-searchspr"></a>`SearchSpr` |  | Subtree Pruning and Regrafting + NNI hill-climbing. |

### <a name="type-dist_matrix"></a>`dist_matrix`

```sml
type dist_matrix = {
  labels : string vector,
  matrix : LinAlg.mat
}
```

Named symmetric distance matrix used by UPGMA, NJ, and BioNJ.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dist_matrix.labels"></a>`labels` | `string vector` |  |
| <a name="fld-dist_matrix.matrix"></a>`matrix` | `LinAlg.mat` |  |

### <a name="type-ml_result"></a>`ml_result`

```sml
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
```

Maximum Likelihood evaluation / inference result.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ml_result.tree"></a>`tree` | `BioPhylo.tree` |  |
| <a name="fld-ml_result.loglikelihood"></a>`logLikelihood` | `real` |  |
| <a name="fld-ml_result.aic"></a>`aic` | `real` |  |
| <a name="fld-ml_result.bic"></a>`bic` | `real` |  |
| <a name="fld-ml_result.model"></a>`model` | `ml_model` |  |
| <a name="fld-ml_result.rates"></a>`rates` | `rate_model` |  |
| <a name="fld-ml_result.nnimoves"></a>`nniMoves` | `int` |  |
| <a name="fld-ml_result.sprmoves"></a>`sprMoves` | `int` |  |

## Distance Matrices &amp; Distance-Based Reconstruction

### <a name="val-distancematrix"></a>`distanceMatrix`

```sml
val distanceMatrix : dist_model -> BioMsa.msa -> dist_matrix
```

`distanceMatrix model m` computes the pairwise evolutionary distance matrix of alignment `m` under `model`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `model` is incompatible with `BioMsa.alphabetOf m`.

### <a name="val-upgma"></a>`upgma`

```sml
val upgma : dist_matrix -> BioPhylo.tree
```

`upgma dm` reconstructs an ultrametric rooted tree from `dm` via UPGMA.

### <a name="val-neighborjoining"></a>`neighborJoining`

```sml
val neighborJoining : dist_matrix -> BioPhylo.tree
```

`neighborJoining dm` reconstructs an additive unrooted tree from `dm` via Saitou-Nei Neighbor-Joining.

### <a name="val-bionj"></a>`bioNj`

```sml
val bioNj : dist_matrix -> BioPhylo.tree
```

`bioNj dm` reconstructs an unrooted tree from `dm` via Gascuel (1997) variance-weighted BioNJ.

## Maximum Parsimony

### <a name="val-parsimonyscorefitch"></a>`parsimonyScoreFitch`

```sml
val parsimonyScoreFitch : BioPhylo.tree * BioMsa.msa -> int
```

`parsimonyScoreFitch (t, m)` computes the exact Fitch (1971) unweighted parsimony score of `t` on `m`.

### <a name="val-parsimonyscoresankoff"></a>`parsimonyScoreSankoff`

```sml
val parsimonyScoreSankoff : {stepCost : char * char -> int} -> BioPhylo.tree * BioMsa.msa -> int
```

`parsimonyScoreSankoff {stepCost} (t, m)` computes the exact weighted Sankoff (1975) parsimony score of `t` on `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsimonyscoresankoff.stepcost"></a>`stepCost` | `char * char -> int` |  |

### <a name="val-inferparsimony"></a>`inferParsimony`

```sml
val inferParsimony : {seed : Word64.word, restarts : int} -> BioMsa.msa -> {
  tree : BioPhylo.tree,
  score : int
}
```

`inferParsimony {seed, restarts} m` searches for a minimum-parsimony tree via stepwise addition + SPR/NNI.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inferparsimony.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-inferparsimony.restarts"></a>`restarts` | `int` |  |

## Felsenstein Pruning Maximum Likelihood &amp; Bootstrap

### <a name="val-uniformrates"></a>`uniformRates`

```sml
val uniformRates : rate_model
```

[`uniformRates`](#val-uniformrates) is single-rate homogeneity (`gammaCategories = 1`, `alpha = 1.0`, `propInvariant = 0.0`).

### <a name="val-loglikelihood"></a>`logLikelihood`

```sml
val logLikelihood : {model : ml_model, rates : rate_model} -> BioPhylo.tree * BioMsa.msa -> real
```

`logLikelihood {model, rates} (t, m)` evaluates the exact Felsenstein pruning log-likelihood of `(t, m)` with log-space underflow scaling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loglikelihood.model"></a>`model` | `ml_model` |  |
| <a name="fld-loglikelihood.rates"></a>`rates` | `rate_model` |  |

### <a name="val-inferml"></a>`inferMl`

```sml
val inferMl : {
  model : ml_model,
  rates : rate_model,
  search : search_mode,
  optimizeModel : bool,
  startTree : BioPhylo.tree option,
  maxIters : int,
  tol : real
} -> BioMsa.msa -> ml_result
```

`inferMl {model, rates, search, optimizeModel, startTree, maxIters, tol} m` infers the Maximum Likelihood tree, branch lengths, and AIC/BIC.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inferml.model"></a>`model` | `ml_model` |  |
| <a name="fld-inferml.rates"></a>`rates` | `rate_model` |  |
| <a name="fld-inferml.search"></a>`search` | `search_mode` |  |
| <a name="fld-inferml.optimizemodel"></a>`optimizeModel` | `bool` |  |
| <a name="fld-inferml.starttree"></a>`startTree` | `BioPhylo.tree option` |  |
| <a name="fld-inferml.maxiters"></a>`maxIters` | `int` |  |
| <a name="fld-inferml.tol"></a>`tol` | `real` |  |

### <a name="val-bootstrap"></a>`bootstrap`

```sml
val bootstrap : {
  replicates : int,
  seed : Word64.word,
  infer : BioMsa.msa -> BioPhylo.tree
} -> BioPhylo.tree * BioMsa.msa -> {
  annotatedTree : BioPhylo.tree,
  replicateTrees : BioPhylo.tree list
}
```

`bootstrap {replicates, seed, infer} (refTree, m)` computes nonparametric column-bootstrap support on `refTree`.

Draws `replicates` resampled alignments deterministically via [`Random.gen`](../../random/sig/RANDOM.md#type-gen),
runs `infer` on each replicate, and maps 0..100 split support onto `refTree`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrap.replicates"></a>`replicates` | `int` |  |
| <a name="fld-bootstrap.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-bootstrap.infer"></a>`infer` | `BioMsa.msa -> BioPhylo.tree` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_phylo\_infer\_sig.sml; do not edit.</sub>
