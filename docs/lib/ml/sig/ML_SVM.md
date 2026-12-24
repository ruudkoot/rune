# signature ML_SVM

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_SVM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 51 of 51 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_svm\_sig.sml](../../../../lib/ml/ml_svm_sig.sml) |

## Synopsis

```sml
signature ML_SVM
structure MlSvm :> ML_SVM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlSvm`](../str/MlSvm.md) | Support vector machines: LIBSVM SMO (`Svc`, `NuSvc`, `Svr`, `NuSvr`, `OneClassSvm`) and LIBLINEAR coordinate descent (`LinearSvc`, `LinearSvr`). | [lib/ml/ml\_svm.sml](../../../../lib/ml/ml_svm.sml) |

Support vector machines: LIBSVM SMO (`Svc`, `NuSvc`, `Svr`, `NuSvr`,
`OneClassSvm`) and LIBLINEAR coordinate descent (`LinearSvc`, `LinearSvr`).

External equivalents: `scikit-learn` (sklearn.svm), `LIBSVM`, `LIBLINEAR`,
R `e1071::svm`, Julia LIBSVM.jl, Rust `linfa-svm`.

## Contents

[Kernel Classification (\`Svc\`, \`NuSvc\`)](#kernel-classification-svc-nusvc) &middot;
[Kernel Regression (\`Svr\`, \`NuSvr\`)](#kernel-regression-svr-nusvr) &middot;
[One-Class Novelty Detection (\`OneClassSvm\`)](#one-class-novelty-detection-oneclasssvm) &middot;
[LIBLINEAR Coordinate Descent (\`LinearSvc\`, \`LinearSvr\`)](#liblinear-coordinate-descent-linearsvc-linearsvr) &middot;
[First-Class \`MlPipe\` Adapters](#first-class-mlpipe-adapters)

## Interface

<pre>
signature ML_SVM =
sig
  datatype <a href="#type-kernel">kernel</a> =
      <a href="#con-linearkernel">LinearKernel</a>
    | <a href="#con-rbfkernel">RbfKernel</a> of real option
    | <a href="#con-polykernel">PolyKernel</a> of {<a href="#fld-polykernel.degree">degree</a> : int, <a href="#fld-polykernel.gamma">gamma</a> : real option, <a href="#fld-polykernel.coef0">coef0</a> : real}
    | <a href="#con-sigmoidkernel">SigmoidKernel</a> of {<a href="#fld-sigmoidkernel.gamma">gamma</a> : real option, <a href="#fld-sigmoidkernel.coef0">coef0</a> : real}
    | <a href="#con-precomputedkernel">PrecomputedKernel</a>
  datatype <a href="#type-linear_loss">linear_loss</a> =
      <a href="#con-l1hinge">L1Hinge</a>
    | <a href="#con-l2squaredhinge">L2SquaredHinge</a>
  datatype <a href="#type-linear_penalty">linear_penalty</a> =
      <a href="#con-penaltyl2">PenaltyL2</a>
    | <a href="#con-penaltyl1">PenaltyL1</a>
  type <a href="#type-svc_config">svc_config</a> = {
    <a href="#fld-svc_config.c">c</a> : real,
    <a href="#fld-svc_config.kernel">kernel</a> : kernel,
    <a href="#fld-svc_config.tol">tol</a> : real,
    <a href="#fld-svc_config.maxiter">maxIter</a> : int,
    <a href="#fld-svc_config.shrinking">shrinking</a> : bool,
    <a href="#fld-svc_config.cachesizemb">cacheSizeMb</a> : real,
    <a href="#fld-svc_config.probability">probability</a> : bool,
    <a href="#fld-svc_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-svr_config">svr_config</a> = {
    <a href="#fld-svr_config.c">c</a> : real,
    <a href="#fld-svr_config.epsilon">epsilon</a> : real,
    <a href="#fld-svr_config.kernel">kernel</a> : kernel,
    <a href="#fld-svr_config.tol">tol</a> : real,
    <a href="#fld-svr_config.maxiter">maxIter</a> : int,
    <a href="#fld-svr_config.shrinking">shrinking</a> : bool,
    <a href="#fld-svr_config.cachesizemb">cacheSizeMb</a> : real
  }
  type <a href="#type-linear_config">linear_config</a> = {
    <a href="#fld-linear_config.c">c</a> : real,
    <a href="#fld-linear_config.loss">loss</a> : linear_loss,
    <a href="#fld-linear_config.penalty">penalty</a> : linear_penalty,
    <a href="#fld-linear_config.fitintercept">fitIntercept</a> : bool,
    <a href="#fld-linear_config.tol">tol</a> : real,
    <a href="#fld-linear_config.maxiter">maxIter</a> : int,
    <a href="#fld-linear_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-svc_model">svc_model</a>
  type <a href="#type-nu_svc_model">nu_svc_model</a>
  type <a href="#type-svr_model">svr_model</a>
  type <a href="#type-nu_svr_model">nu_svr_model</a>
  type <a href="#type-one_class_model">one_class_model</a>
  type <a href="#type-linear_svc_model">linear_svc_model</a>
  type <a href="#type-linear_svr_model">linear_svr_model</a>
  val <a href="#val-defaultsvcconfig">defaultSvcConfig</a> : svc_config
  val <a href="#val-defaultsvrconfig">defaultSvrConfig</a> : svr_config
  val <a href="#val-defaultlinearconfig">defaultLinearConfig</a> : linear_config
  val <a href="#val-fitsvc">fitSvc</a> : svc_config -&gt; Tensor.f64 * Tensor.i64 -&gt; svc_model
  val <a href="#val-predictsvc">predictSvc</a> : svc_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-decisionfunctionsvc">decisionFunctionSvc</a> : svc_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-predictprobasvc">predictProbaSvc</a> : svc_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-svcsupportvectors">svcSupportVectors</a> : svc_model -&gt; {
    <a href="#fld-svcsupportvectors.supportidx">supportIdx</a> : Tensor.i64,
    <a href="#fld-svcsupportvectors.supportvectors">supportVectors</a> : Tensor.f64,
    <a href="#fld-svcsupportvectors.dualcoef">dualCoef</a> : Tensor.f64,
    <a href="#fld-svcsupportvectors.intercept">intercept</a> : Tensor.f64,
    <a href="#fld-svcsupportvectors.classes">classes</a> : Tensor.i64,
    <a href="#fld-svcsupportvectors.nsupport">nSupport</a> : Tensor.i64,
    <a href="#fld-svcsupportvectors.kernel">kernel</a> : kernel,
    <a href="#fld-svcsupportvectors.proba">probA</a> : Tensor.f64 option,
    <a href="#fld-svcsupportvectors.probb">probB</a> : Tensor.f64 option
  }
  val <a href="#val-fromsvcspec">fromSvcSpec</a> : {
    <a href="#fld-fromsvcspec.supportidx">supportIdx</a> : Tensor.i64,
    <a href="#fld-fromsvcspec.supportvectors">supportVectors</a> : Tensor.f64,
    <a href="#fld-fromsvcspec.dualcoef">dualCoef</a> : Tensor.f64,
    <a href="#fld-fromsvcspec.intercept">intercept</a> : Tensor.f64,
    <a href="#fld-fromsvcspec.classes">classes</a> : Tensor.i64,
    <a href="#fld-fromsvcspec.nsupport">nSupport</a> : Tensor.i64,
    <a href="#fld-fromsvcspec.kernel">kernel</a> : kernel,
    <a href="#fld-fromsvcspec.proba">probA</a> : Tensor.f64 option,
    <a href="#fld-fromsvcspec.probb">probB</a> : Tensor.f64 option
  } -&gt; svc_model
  val <a href="#val-svckktviolation">svcKktViolation</a> : svc_model -&gt; real
  val <a href="#val-fitnusvc">fitNuSvc</a> : {<a href="#fld-fitnusvc.nu">nu</a> : real, <a href="#fld-fitnusvc.kernel">kernel</a> : kernel, <a href="#fld-fitnusvc.tol">tol</a> : real, <a href="#fld-fitnusvc.maxiter">maxIter</a> : int, <a href="#fld-fitnusvc.shrinking">shrinking</a> : bool, <a href="#fld-fitnusvc.cachesizemb">cacheSizeMb</a> : real}
                 -&gt; Tensor.f64 * Tensor.i64 -&gt; nu_svc_model
  val <a href="#val-predictnusvc">predictNuSvc</a> : nu_svc_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-fitsvr">fitSvr</a> : svr_config -&gt; Tensor.f64 * Tensor.f64 -&gt; svr_model
  val <a href="#val-predictsvr">predictSvr</a> : svr_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-svrsupportvectors">svrSupportVectors</a> : svr_model -&gt; {
    <a href="#fld-svrsupportvectors.supportidx">supportIdx</a> : Tensor.i64,
    <a href="#fld-svrsupportvectors.supportvectors">supportVectors</a> : Tensor.f64,
    <a href="#fld-svrsupportvectors.dualcoef">dualCoef</a> : Tensor.f64,
    <a href="#fld-svrsupportvectors.intercept">intercept</a> : real,
    <a href="#fld-svrsupportvectors.kernel">kernel</a> : kernel
  }
  val <a href="#val-fromsvrspec">fromSvrSpec</a> : {
    <a href="#fld-fromsvrspec.supportidx">supportIdx</a> : Tensor.i64,
    <a href="#fld-fromsvrspec.supportvectors">supportVectors</a> : Tensor.f64,
    <a href="#fld-fromsvrspec.dualcoef">dualCoef</a> : Tensor.f64,
    <a href="#fld-fromsvrspec.intercept">intercept</a> : real,
    <a href="#fld-fromsvrspec.kernel">kernel</a> : kernel
  } -&gt; svr_model
  val <a href="#val-svrkktviolation">svrKktViolation</a> : svr_model -&gt; real
  val <a href="#val-fitnusvr">fitNuSvr</a> : {<a href="#fld-fitnusvr.c">c</a> : real, <a href="#fld-fitnusvr.nu">nu</a> : real, <a href="#fld-fitnusvr.kernel">kernel</a> : kernel, <a href="#fld-fitnusvr.tol">tol</a> : real, <a href="#fld-fitnusvr.maxiter">maxIter</a> : int, <a href="#fld-fitnusvr.shrinking">shrinking</a> : bool, <a href="#fld-fitnusvr.cachesizemb">cacheSizeMb</a> : real}
                 -&gt; Tensor.f64 * Tensor.f64 -&gt; nu_svr_model
  val <a href="#val-predictnusvr">predictNuSvr</a> : nu_svr_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitoneclasssvm">fitOneClassSvm</a> : {<a href="#fld-fitoneclasssvm.nu">nu</a> : real, <a href="#fld-fitoneclasssvm.kernel">kernel</a> : kernel, <a href="#fld-fitoneclasssvm.tol">tol</a> : real, <a href="#fld-fitoneclasssvm.maxiter">maxIter</a> : int, <a href="#fld-fitoneclasssvm.shrinking">shrinking</a> : bool, <a href="#fld-fitoneclasssvm.cachesizemb">cacheSizeMb</a> : real}
                       -&gt; Tensor.f64 -&gt; one_class_model
  val <a href="#val-decisionfunctiononeclass">decisionFunctionOneClass</a> : one_class_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-predictoneclass">predictOneClass</a> : one_class_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-fitlinearsvc">fitLinearSvc</a> : linear_config -&gt; MlMatrix.design * Tensor.i64 -&gt; linear_svc_model
  val <a href="#val-predictlinearsvc">predictLinearSvc</a> : linear_svc_model -&gt; MlMatrix.design -&gt; Tensor.i64
  val <a href="#val-decisionfunctionlinearsvc">decisionFunctionLinearSvc</a> : linear_svc_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-linearsvcparams">linearSvcParams</a> : linear_svc_model -&gt; {<a href="#fld-linearsvcparams.classes">classes</a> : Tensor.i64, <a href="#fld-linearsvcparams.coef">coef</a> : Tensor.f64, <a href="#fld-linearsvcparams.intercept">intercept</a> : Tensor.f64}
  val <a href="#val-fromlinearsvcspec">fromLinearSvcSpec</a> : {<a href="#fld-fromlinearsvcspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromlinearsvcspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromlinearsvcspec.intercept">intercept</a> : Tensor.f64} -&gt; linear_svc_model
  val <a href="#val-fitlinearsvr">fitLinearSvr</a> : {<a href="#fld-fitlinearsvr.c">c</a> : real, <a href="#fld-fitlinearsvr.epsilon">epsilon</a> : real, <a href="#fld-fitlinearsvr.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitlinearsvr.tol">tol</a> : real, <a href="#fld-fitlinearsvr.maxiter">maxIter</a> : int, <a href="#fld-fitlinearsvr.seed">seed</a> : Word64.word}
                     -&gt; MlMatrix.design * Tensor.f64 -&gt; linear_svr_model
  val <a href="#val-predictlinearsvr">predictLinearSvr</a> : linear_svr_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-linearsvrparams">linearSvrParams</a> : linear_svr_model -&gt; {<a href="#fld-linearsvrparams.coef">coef</a> : Tensor.f64, <a href="#fld-linearsvrparams.intercept">intercept</a> : real}
  val <a href="#val-fromlinearsvrspec">fromLinearSvrSpec</a> : {<a href="#fld-fromlinearsvrspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromlinearsvrspec.intercept">intercept</a> : real} -&gt; linear_svr_model
  val <a href="#val-assvc">asSvc</a> : svc_config -&gt; MlPipe.classifier_spec
  val <a href="#val-asnusvc">asNuSvc</a> : {<a href="#fld-asnusvc.nu">nu</a> : real, <a href="#fld-asnusvc.kernel">kernel</a> : kernel, <a href="#fld-asnusvc.tol">tol</a> : real, <a href="#fld-asnusvc.maxiter">maxIter</a> : int, <a href="#fld-asnusvc.shrinking">shrinking</a> : bool, <a href="#fld-asnusvc.cachesizemb">cacheSizeMb</a> : real}
                -&gt; MlPipe.classifier_spec
  val <a href="#val-assvr">asSvr</a> : svr_config -&gt; MlPipe.regressor_spec
  val <a href="#val-asnusvr">asNuSvr</a> : {<a href="#fld-asnusvr.c">c</a> : real, <a href="#fld-asnusvr.nu">nu</a> : real, <a href="#fld-asnusvr.kernel">kernel</a> : kernel, <a href="#fld-asnusvr.tol">tol</a> : real, <a href="#fld-asnusvr.maxiter">maxIter</a> : int, <a href="#fld-asnusvr.shrinking">shrinking</a> : bool, <a href="#fld-asnusvr.cachesizemb">cacheSizeMb</a> : real}
                -&gt; MlPipe.regressor_spec
  val <a href="#val-aslinearsvc">asLinearSvc</a> : linear_config -&gt; MlPipe.classifier_spec
  val <a href="#val-aslinearsvr">asLinearSvr</a> : {<a href="#fld-aslinearsvr.c">c</a> : real, <a href="#fld-aslinearsvr.epsilon">epsilon</a> : real, <a href="#fld-aslinearsvr.fitintercept">fitIntercept</a> : bool, <a href="#fld-aslinearsvr.tol">tol</a> : real, <a href="#fld-aslinearsvr.maxiter">maxIter</a> : int, <a href="#fld-aslinearsvr.seed">seed</a> : Word64.word}
                    -&gt; MlPipe.regressor_spec
  val <a href="#val-asoneclasssvm">asOneClassSvm</a> : {<a href="#fld-asoneclasssvm.nu">nu</a> : real, <a href="#fld-asoneclasssvm.kernel">kernel</a> : kernel, <a href="#fld-asoneclasssvm.tol">tol</a> : real, <a href="#fld-asoneclasssvm.maxiter">maxIter</a> : int, <a href="#fld-asoneclasssvm.shrinking">shrinking</a> : bool, <a href="#fld-asoneclasssvm.cachesizemb">cacheSizeMb</a> : real}
                      -&gt; MlPipe.anomaly_spec
end
</pre>

### <a name="type-kernel"></a>`kernel`

```sml
datatype kernel =
    LinearKernel
  | RbfKernel of real option
  | PolyKernel of {degree : int, gamma : real option, coef0 : real}
  | SigmoidKernel of {gamma : real option, coef0 : real}
  | PrecomputedKernel
```

Kernel function family for nonlinear support vector machines.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linearkernel"></a>`LinearKernel` |  | Linear inner product `x . z`. |
| <a name="con-rbfkernel"></a>`RbfKernel` | `real option` | Gaussian RBF `exp(-gamma * \|\|x - z\|\|^2)`; `NONE` resolves `1 / (nFeatures * var(X))`. |
| <a name="con-polykernel"></a>`PolyKernel` | `{degree : int, gamma : real option, coef0 : real}` | Polynomial `(gamma * (x . z) + coef0)^degree`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polykernel.degree"></a>`degree` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polykernel.gamma"></a>`gamma` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polykernel.coef0"></a>`coef0` | `real` |  |
| <a name="con-sigmoidkernel"></a>`SigmoidKernel` | `{gamma : real option, coef0 : real}` | Hyperbolic tangent `tanh(gamma * (x . z) + coef0)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sigmoidkernel.gamma"></a>`gamma` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sigmoidkernel.coef0"></a>`coef0` | `real` |  |
| <a name="con-precomputedkernel"></a>`PrecomputedKernel` |  | Precomputed Gram matrix passed directly as `x`. |

### <a name="type-linear_loss"></a>`linear_loss`

```sml
datatype linear_loss =
    L1Hinge
  | L2SquaredHinge
```

Loss function for linear support vector classification (`LinearSvc`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-l1hinge"></a>`L1Hinge` |  | Standard L1 hinge loss `max(0, 1 - y * f(x))`. |
| <a name="con-l2squaredhinge"></a>`L2SquaredHinge` |  | Squared L2 hinge loss `max(0, 1 - y * f(x))^2`. |

### <a name="type-linear_penalty"></a>`linear_penalty`

```sml
datatype linear_penalty =
    PenaltyL2
  | PenaltyL1
```

Regularization penalty norm for `LinearSvc`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-penaltyl2"></a>`PenaltyL2` |  | Squared L2 regularization `0.5 * \|\|w\|\|_2^2`. |
| <a name="con-penaltyl1"></a>`PenaltyL1` |  | Sparse L1 regularization `\|\|w\|\|_1`. |

### <a name="type-svc_config"></a>`svc_config`

```sml
type svc_config = {
  c : real,
  kernel : kernel,
  tol : real,
  maxIter : int,
  shrinking : bool,
  cacheSizeMb : real,
  probability : bool,
  seed : Word64.word
}
```

Configuration for C-Support Vector Classification ([`fitSvc`](#val-fitsvc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svc_config.c"></a>`c` | `real` |  |
| <a name="fld-svc_config.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-svc_config.tol"></a>`tol` | `real` |  |
| <a name="fld-svc_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-svc_config.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-svc_config.cachesizemb"></a>`cacheSizeMb` | `real` |  |
| <a name="fld-svc_config.probability"></a>`probability` | `bool` |  |
| <a name="fld-svc_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-svr_config"></a>`svr_config`

```sml
type svr_config = {
  c : real,
  epsilon : real,
  kernel : kernel,
  tol : real,
  maxIter : int,
  shrinking : bool,
  cacheSizeMb : real
}
```

Configuration for epsilon-Support Vector Regression ([`fitSvr`](#val-fitsvr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svr_config.c"></a>`c` | `real` |  |
| <a name="fld-svr_config.epsilon"></a>`epsilon` | `real` |  |
| <a name="fld-svr_config.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-svr_config.tol"></a>`tol` | `real` |  |
| <a name="fld-svr_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-svr_config.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-svr_config.cachesizemb"></a>`cacheSizeMb` | `real` |  |

### <a name="type-linear_config"></a>`linear_config`

```sml
type linear_config = {
  c : real,
  loss : linear_loss,
  penalty : linear_penalty,
  fitIntercept : bool,
  tol : real,
  maxIter : int,
  seed : Word64.word
}
```

Configuration for linear coordinate-descent SVM ([`fitLinearSvc`](#val-fitlinearsvc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear_config.c"></a>`c` | `real` |  |
| <a name="fld-linear_config.loss"></a>`loss` | `linear_loss` |  |
| <a name="fld-linear_config.penalty"></a>`penalty` | `linear_penalty` |  |
| <a name="fld-linear_config.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-linear_config.tol"></a>`tol` | `real` |  |
| <a name="fld-linear_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-linear_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-svc_model"></a>`svc_model`

```sml
type svc_model
```

Fitted C-Support Vector Classifier (`Svc`).

### <a name="type-nu_svc_model"></a>`nu_svc_model`

```sml
type nu_svc_model
```

Fitted nu-Support Vector Classifier (`NuSvc`).

### <a name="type-svr_model"></a>`svr_model`

```sml
type svr_model
```

Fitted epsilon-Support Vector Regressor (`Svr`).

### <a name="type-nu_svr_model"></a>`nu_svr_model`

```sml
type nu_svr_model
```

Fitted nu-Support Vector Regressor (`NuSvr`).

### <a name="type-one_class_model"></a>`one_class_model`

```sml
type one_class_model
```

Fitted One-Class Support Vector novelty detector (`OneClassSvm`).

### <a name="type-linear_svc_model"></a>`linear_svc_model`

```sml
type linear_svc_model
```

Fitted linear support vector classifier (`LinearSvc`).

### <a name="type-linear_svr_model"></a>`linear_svr_model`

```sml
type linear_svr_model
```

Fitted linear support vector regressor (`LinearSvr`).

### <a name="val-defaultsvcconfig"></a>`defaultSvcConfig`

```sml
val defaultSvcConfig : svc_config
```

Default configuration for [`fitSvc`](#val-fitsvc): `c = 1.0`, `RbfKernel NONE`, `tol = 1e-3`, `shrinking = true`, `cacheSizeMb = 200.0`, `probability = false`.

### <a name="val-defaultsvrconfig"></a>`defaultSvrConfig`

```sml
val defaultSvrConfig : svr_config
```

Default configuration for [`fitSvr`](#val-fitsvr): `c = 1.0`, `epsilon = 0.1`, `RbfKernel NONE`, `tol = 1e-3`, `shrinking = true`, `cacheSizeMb = 200.0`.

### <a name="val-defaultlinearconfig"></a>`defaultLinearConfig`

```sml
val defaultLinearConfig : linear_config
```

Default configuration for [`fitLinearSvc`](#val-fitlinearsvc): `c = 1.0`, [`L2SquaredHinge`](#con-l2squaredhinge), [`PenaltyL2`](#con-penaltyl2), `fitIntercept = true`, `tol = 1e-4`, `maxIter = 1000`.

## Kernel Classification (\`Svc\`, \`NuSvc\`)

### <a name="val-fitsvc"></a>`fitSvc`

```sml
val fitSvc : svc_config -> Tensor.f64 * Tensor.i64 -> svc_model
```

`fitSvc cfg (x, y)` fits a C-SVC classifier (OvO for \> 2 classes) via Fan-Chen-Lin 2nd-order SMO.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty/non-finite input, or fewer than 2 classes.

### <a name="val-predictsvc"></a>`predictSvc`

```sml
val predictSvc : svc_model -> Tensor.f64 -> Tensor.i64
```

`predictSvc m x` predicts discrete class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

### <a name="val-decisionfunctionsvc"></a>`decisionFunctionSvc`

```sml
val decisionFunctionSvc : svc_model -> Tensor.f64 -> Tensor.f64
```

`decisionFunctionSvc m x` computes raw decision scores (`[n]` for binary, `[n, K]` OvR-reduced for multiclass).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

### <a name="val-predictprobasvc"></a>`predictProbaSvc`

```sml
val predictProbaSvc : svc_model -> Tensor.f64 -> Tensor.f64
```

`predictProbaSvc m x` predicts calibrated `[n, K]` class probabilities when `probability = true`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if fitted with `probability = false`, on shape mismatch, or non-finite input.

### <a name="val-svcsupportvectors"></a>`svcSupportVectors`

```sml
val svcSupportVectors : svc_model -> {
  supportIdx : Tensor.i64,
  supportVectors : Tensor.f64,
  dualCoef : Tensor.f64,
  intercept : Tensor.f64,
  classes : Tensor.i64,
  nSupport : Tensor.i64,
  kernel : kernel,
  probA : Tensor.f64 option,
  probB : Tensor.f64 option
}
```

`svcSupportVectors m` returns support vectors, dual coefficients, intercepts, classes, per-class counts, resolved kernel, and Platt parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svcsupportvectors.supportidx"></a>`supportIdx` | `Tensor.i64` |  |
| <a name="fld-svcsupportvectors.supportvectors"></a>`supportVectors` | `Tensor.f64` |  |
| <a name="fld-svcsupportvectors.dualcoef"></a>`dualCoef` | `Tensor.f64` |  |
| <a name="fld-svcsupportvectors.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-svcsupportvectors.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-svcsupportvectors.nsupport"></a>`nSupport` | `Tensor.i64` |  |
| <a name="fld-svcsupportvectors.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-svcsupportvectors.proba"></a>`probA` | `Tensor.f64 option` |  |
| <a name="fld-svcsupportvectors.probb"></a>`probB` | `Tensor.f64 option` |  |

### <a name="val-fromsvcspec"></a>`fromSvcSpec`

```sml
val fromSvcSpec : {
  supportIdx : Tensor.i64,
  supportVectors : Tensor.f64,
  dualCoef : Tensor.f64,
  intercept : Tensor.f64,
  classes : Tensor.i64,
  nSupport : Tensor.i64,
  kernel : kernel,
  probA : Tensor.f64 option,
  probB : Tensor.f64 option
} -> svc_model
```

`fromSvcSpec spec` validates and reconstructs an opaque [`svc_model`](#type-svc_model) from explicit support vectors and coefficients.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on inconsistent shapes, non-finite weights, invalid `nSupport`, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsvcspec.supportidx"></a>`supportIdx` | `Tensor.i64` |  |
| <a name="fld-fromsvcspec.supportvectors"></a>`supportVectors` | `Tensor.f64` |  |
| <a name="fld-fromsvcspec.dualcoef"></a>`dualCoef` | `Tensor.f64` |  |
| <a name="fld-fromsvcspec.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-fromsvcspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromsvcspec.nsupport"></a>`nSupport` | `Tensor.i64` |  |
| <a name="fld-fromsvcspec.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-fromsvcspec.proba"></a>`probA` | `Tensor.f64 option` |  |
| <a name="fld-fromsvcspec.probb"></a>`probB` | `Tensor.f64 option` |  |

### <a name="val-svckktviolation"></a>`svcKktViolation`

```sml
val svcKktViolation : svc_model -> real
```

`svcKktViolation m` returns the maximum dual KKT violation across all fitted OvO binary subproblems.

### <a name="val-fitnusvc"></a>`fitNuSvc`

```sml
val fitNuSvc : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
               -> Tensor.f64 * Tensor.i64 -> nu_svc_model
```

`fitNuSvc cfg (x, y)` fits a nu-SVC classifier (OvO for \> 2 classes) via LIBSVM `Solver_NU`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on infeasible `nu`, invalid config, non-finite input, or fewer than 2 classes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitnusvc.nu"></a>`nu` | `real` |  |
| <a name="fld-fitnusvc.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-fitnusvc.tol"></a>`tol` | `real` |  |
| <a name="fld-fitnusvc.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitnusvc.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-fitnusvc.cachesizemb"></a>`cacheSizeMb` | `real` |  |

### <a name="val-predictnusvc"></a>`predictNuSvc`

```sml
val predictNuSvc : nu_svc_model -> Tensor.f64 -> Tensor.i64
```

`predictNuSvc m x` predicts discrete class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

## Kernel Regression (\`Svr\`, \`NuSvr\`)

### <a name="val-fitsvr"></a>`fitSvr`

```sml
val fitSvr : svr_config -> Tensor.f64 * Tensor.f64 -> svr_model
```

`fitSvr cfg (x, y)` fits an epsilon-SVR regressor via 2n-variable Fan-Chen-Lin 2nd-order SMO.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite input.

### <a name="val-predictsvr"></a>`predictSvr`

```sml
val predictSvr : svr_model -> Tensor.f64 -> Tensor.f64
```

`predictSvr m x` predicts continuous target values for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

### <a name="val-svrsupportvectors"></a>`svrSupportVectors`

```sml
val svrSupportVectors : svr_model -> {
  supportIdx : Tensor.i64,
  supportVectors : Tensor.f64,
  dualCoef : Tensor.f64,
  intercept : real,
  kernel : kernel
}
```

`svrSupportVectors m` returns support vector indices, vectors, dual coefficients, intercept, and resolved kernel.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svrsupportvectors.supportidx"></a>`supportIdx` | `Tensor.i64` |  |
| <a name="fld-svrsupportvectors.supportvectors"></a>`supportVectors` | `Tensor.f64` |  |
| <a name="fld-svrsupportvectors.dualcoef"></a>`dualCoef` | `Tensor.f64` |  |
| <a name="fld-svrsupportvectors.intercept"></a>`intercept` | `real` |  |
| <a name="fld-svrsupportvectors.kernel"></a>`kernel` | `kernel` |  |

### <a name="val-fromsvrspec"></a>`fromSvrSpec`

```sml
val fromSvrSpec : {
  supportIdx : Tensor.i64,
  supportVectors : Tensor.f64,
  dualCoef : Tensor.f64,
  intercept : real,
  kernel : kernel
} -> svr_model
```

`fromSvrSpec spec` validates and reconstructs an opaque [`svr_model`](#type-svr_model) from explicit support vectors and dual coefficients.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on inconsistent shapes, non-finite weights, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsvrspec.supportidx"></a>`supportIdx` | `Tensor.i64` |  |
| <a name="fld-fromsvrspec.supportvectors"></a>`supportVectors` | `Tensor.f64` |  |
| <a name="fld-fromsvrspec.dualcoef"></a>`dualCoef` | `Tensor.f64` |  |
| <a name="fld-fromsvrspec.intercept"></a>`intercept` | `real` |  |
| <a name="fld-fromsvrspec.kernel"></a>`kernel` | `kernel` |  |

### <a name="val-svrkktviolation"></a>`svrKktViolation`

```sml
val svrKktViolation : svr_model -> real
```

`svrKktViolation m` returns the dual KKT optimality violation of fitted SVR model `m`.

### <a name="val-fitnusvr"></a>`fitNuSvr`

```sml
val fitNuSvr : {c : real, nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
               -> Tensor.f64 * Tensor.f64 -> nu_svr_model
```

`fitNuSvr cfg (x, y)` fits a nu-SVR regressor via 2n-variable LIBSVM `Solver_NU`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `c`/`nu`, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitnusvr.c"></a>`c` | `real` |  |
| <a name="fld-fitnusvr.nu"></a>`nu` | `real` |  |
| <a name="fld-fitnusvr.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-fitnusvr.tol"></a>`tol` | `real` |  |
| <a name="fld-fitnusvr.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitnusvr.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-fitnusvr.cachesizemb"></a>`cacheSizeMb` | `real` |  |

### <a name="val-predictnusvr"></a>`predictNuSvr`

```sml
val predictNuSvr : nu_svr_model -> Tensor.f64 -> Tensor.f64
```

`predictNuSvr m x` predicts continuous target values for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

## One-Class Novelty Detection (\`OneClassSvm\`)

### <a name="val-fitoneclasssvm"></a>`fitOneClassSvm`

```sml
val fitOneClassSvm : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                     -> Tensor.f64 -> one_class_model
```

`fitOneClassSvm cfg x` fits a Scholkopf One-Class SVM novelty detector on training samples `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nu`/config, empty data, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitoneclasssvm.nu"></a>`nu` | `real` |  |
| <a name="fld-fitoneclasssvm.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-fitoneclasssvm.tol"></a>`tol` | `real` |  |
| <a name="fld-fitoneclasssvm.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitoneclasssvm.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-fitoneclasssvm.cachesizemb"></a>`cacheSizeMb` | `real` |  |

### <a name="val-decisionfunctiononeclass"></a>`decisionFunctionOneClass`

```sml
val decisionFunctionOneClass : one_class_model -> Tensor.f64 -> Tensor.f64
```

`decisionFunctionOneClass m x` returns signed distance from the learned separating hyperplane (`>= 0` inlier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

### <a name="val-predictoneclass"></a>`predictOneClass`

```sml
val predictOneClass : one_class_model -> Tensor.f64 -> Tensor.i64
```

`predictOneClass m x` predicts `+1` for inliers and `~1` for outliers.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

## LIBLINEAR Coordinate Descent (\`LinearSvc\`, \`LinearSvr\`)

### <a name="val-fitlinearsvc"></a>`fitLinearSvc`

```sml
val fitLinearSvc : linear_config -> MlMatrix.design * Tensor.i64 -> linear_svc_model
```

`fitLinearSvc cfg (x, y)` fits a linear SVM classifier (OvR for \> 2 classes) over dense or sparse CSR features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty/non-finite data, or fewer than 2 classes.

### <a name="val-predictlinearsvc"></a>`predictLinearSvc`

```sml
val predictLinearSvc : linear_svc_model -> MlMatrix.design -> Tensor.i64
```

`predictLinearSvc m x` predicts class labels for dense or sparse design matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-decisionfunctionlinearsvc"></a>`decisionFunctionLinearSvc`

```sml
val decisionFunctionLinearSvc : linear_svc_model -> MlMatrix.design -> Tensor.f64
```

`decisionFunctionLinearSvc m x` computes raw linear decision scores (`[n]` binary, `[n, K]` multiclass).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-linearsvcparams"></a>`linearSvcParams`

```sml
val linearSvcParams : linear_svc_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64}
```

`linearSvcParams m` returns the sorted class labels, `[nModels, nFeatures]` weight matrix, and `[nModels]` intercept vector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearsvcparams.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-linearsvcparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-linearsvcparams.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fromlinearsvcspec"></a>`fromLinearSvcSpec`

```sml
val fromLinearSvcSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64} -> linear_svc_model
```

`fromLinearSvcSpec spec` validates and reconstructs an opaque [`linear_svc_model`](#type-linear_svc_model) from classes, weights, and intercepts.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on inconsistent shapes, non-finite weights, or fewer than 2 classes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlinearsvcspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromlinearsvcspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromlinearsvcspec.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fitlinearsvr"></a>`fitLinearSvr`

```sml
val fitLinearSvr : {c : real, epsilon : real, fitIntercept : bool, tol : real, maxIter : int, seed : Word64.word}
                   -> MlMatrix.design * Tensor.f64 -> linear_svr_model
```

`fitLinearSvr cfg (x, y)` fits a linear epsilon-SVR regressor via dual coordinate descent over dense or sparse features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlinearsvr.c"></a>`c` | `real` |  |
| <a name="fld-fitlinearsvr.epsilon"></a>`epsilon` | `real` |  |
| <a name="fld-fitlinearsvr.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitlinearsvr.tol"></a>`tol` | `real` |  |
| <a name="fld-fitlinearsvr.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitlinearsvr.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predictlinearsvr"></a>`predictLinearSvr`

```sml
val predictLinearSvr : linear_svr_model -> MlMatrix.design -> Tensor.f64
```

`predictLinearSvr m x` predicts continuous target values for dense or sparse design matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-linearsvrparams"></a>`linearSvrParams`

```sml
val linearSvrParams : linear_svr_model -> {coef : Tensor.f64, intercept : real}
```

`linearSvrParams m` returns the 1-D `[nFeatures]` weight vector and scalar intercept of `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearsvrparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-linearsvrparams.intercept"></a>`intercept` | `real` |  |

### <a name="val-fromlinearsvrspec"></a>`fromLinearSvrSpec`

```sml
val fromLinearSvrSpec : {coef : Tensor.f64, intercept : real} -> linear_svr_model
```

`fromLinearSvrSpec spec` validates and reconstructs an opaque [`linear_svr_model`](#type-linear_svr_model) from weights and intercept.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty/non-finite weights or non-1-D coefficient shape.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlinearsvrspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromlinearsvrspec.intercept"></a>`intercept` | `real` |  |

## First-Class \`MlPipe\` Adapters

### <a name="val-assvc"></a>`asSvc`

```sml
val asSvc : svc_config -> MlPipe.classifier_spec
```

`asSvc cfg` wraps `fitSvc cfg` as a first-class [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-asnusvc"></a>`asNuSvc`

```sml
val asNuSvc : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
              -> MlPipe.classifier_spec
```

`asNuSvc cfg` wraps `fitNuSvc cfg` as a first-class [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asnusvc.nu"></a>`nu` | `real` |  |
| <a name="fld-asnusvc.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-asnusvc.tol"></a>`tol` | `real` |  |
| <a name="fld-asnusvc.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-asnusvc.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-asnusvc.cachesizemb"></a>`cacheSizeMb` | `real` |  |

### <a name="val-assvr"></a>`asSvr`

```sml
val asSvr : svr_config -> MlPipe.regressor_spec
```

`asSvr cfg` wraps `fitSvr cfg` as a first-class [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

### <a name="val-asnusvr"></a>`asNuSvr`

```sml
val asNuSvr : {c : real, nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
              -> MlPipe.regressor_spec
```

`asNuSvr cfg` wraps `fitNuSvr cfg` as a first-class [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asnusvr.c"></a>`c` | `real` |  |
| <a name="fld-asnusvr.nu"></a>`nu` | `real` |  |
| <a name="fld-asnusvr.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-asnusvr.tol"></a>`tol` | `real` |  |
| <a name="fld-asnusvr.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-asnusvr.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-asnusvr.cachesizemb"></a>`cacheSizeMb` | `real` |  |

### <a name="val-aslinearsvc"></a>`asLinearSvc`

```sml
val asLinearSvc : linear_config -> MlPipe.classifier_spec
```

`asLinearSvc cfg` wraps `fitLinearSvc cfg` (dense input) as a first-class [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-aslinearsvr"></a>`asLinearSvr`

```sml
val asLinearSvr : {c : real, epsilon : real, fitIntercept : bool, tol : real, maxIter : int, seed : Word64.word}
                  -> MlPipe.regressor_spec
```

`asLinearSvr cfg` wraps `fitLinearSvr cfg` (dense input) as a first-class [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aslinearsvr.c"></a>`c` | `real` |  |
| <a name="fld-aslinearsvr.epsilon"></a>`epsilon` | `real` |  |
| <a name="fld-aslinearsvr.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-aslinearsvr.tol"></a>`tol` | `real` |  |
| <a name="fld-aslinearsvr.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-aslinearsvr.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-asoneclasssvm"></a>`asOneClassSvm`

```sml
val asOneClassSvm : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                    -> MlPipe.anomaly_spec
```

`asOneClassSvm cfg` wraps `fitOneClassSvm cfg` as a first-class [`MlPipe.anomaly_spec`](../sig/ML_PIPE.md#type-anomaly_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asoneclasssvm.nu"></a>`nu` | `real` |  |
| <a name="fld-asoneclasssvm.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-asoneclasssvm.tol"></a>`tol` | `real` |  |
| <a name="fld-asoneclasssvm.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-asoneclasssvm.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-asoneclasssvm.cachesizemb"></a>`cacheSizeMb` | `real` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_svm\_sig.sml; do not edit.</sub>
