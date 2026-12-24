# structure MlSvm

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlSvm**

|  |  |
| --- | --- |
| Signature | [`ML_SVM`](../sig/ML_SVM.md) |
| Status | required |
| Members | 51 |
| Tests | not listed |
| Source | [lib/ml/ml\_svm.sml](../../../../lib/ml/ml_svm.sml) |

## Synopsis

```sml
structure MlSvm :> ML_SVM
```

Support vector machines: LIBSVM SMO (`Svc`, `NuSvc`, `Svr`, `NuSvr`,
`OneClassSvm`) and LIBLINEAR coordinate descent (`LinearSvc`, `LinearSvr`).

## Members

What each means is on [`ML_SVM`](../sig/ML_SVM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`kernel`](../sig/ML_SVM.md#type-kernel) | `LinearKernel` &#124; `RbfKernel` &#124; `PolyKernel` &#124; `SigmoidKernel` &#124; `PrecomputedKernel` |
| type | [`linear_config`](../sig/ML_SVM.md#type-linear_config) | `{c : real, fitIntercept : bool, loss : linear_loss, maxIter : int, penalty : linear_penalty, seed : Word64.word, tol : real}` |
| datatype | [`linear_loss`](../sig/ML_SVM.md#type-linear_loss) | `L1Hinge` &#124; `L2SquaredHinge` |
| datatype | [`linear_penalty`](../sig/ML_SVM.md#type-linear_penalty) | `PenaltyL2` &#124; `PenaltyL1` |
| type | [`linear_svc_model`](../sig/ML_SVM.md#type-linear_svc_model) | *a type of its own* |
| type | [`linear_svr_model`](../sig/ML_SVM.md#type-linear_svr_model) | *a type of its own* |
| type | [`nu_svc_model`](../sig/ML_SVM.md#type-nu_svc_model) | *a type of its own* |
| type | [`nu_svr_model`](../sig/ML_SVM.md#type-nu_svr_model) | *a type of its own* |
| type | [`one_class_model`](../sig/ML_SVM.md#type-one_class_model) | *a type of its own* |
| type | [`svc_config`](../sig/ML_SVM.md#type-svc_config) | `{c : real, cacheSizeMb : real, kernel : kernel, maxIter : int, probability : bool, seed : Word64.word, shrinking : bool, tol : real}` |
| type | [`svc_model`](../sig/ML_SVM.md#type-svc_model) | *a type of its own* |
| type | [`svr_config`](../sig/ML_SVM.md#type-svr_config) | `{c : real, cacheSizeMb : real, epsilon : real, kernel : kernel, maxIter : int, shrinking : bool, tol : real}` |
| type | [`svr_model`](../sig/ML_SVM.md#type-svr_model) | *a type of its own* |
| val | [`asLinearSvc`](../sig/ML_SVM.md#val-aslinearsvc) | `linear_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asLinearSvr`](../sig/ML_SVM.md#val-aslinearsvr) | `{c : real, epsilon : real, fitIntercept : bool, maxIter : int, seed : Word64.word, tol : real} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asNuSvc`](../sig/ML_SVM.md#val-asnusvc) | `{cacheSizeMb : real, kernel : kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asNuSvr`](../sig/ML_SVM.md#val-asnusvr) | `{c : real, cacheSizeMb : real, kernel : kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asOneClassSvm`](../sig/ML_SVM.md#val-asoneclasssvm) | `{cacheSizeMb : real, kernel : kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> {fit : real Tensor.t -> {decisionFunction : real Tensor.t -> real Tensor.t, name : string, predict : real Tensor.t -> Int64.int Tensor.t}, name : string}` |
| val | [`asSvc`](../sig/ML_SVM.md#val-assvc) | `svc_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asSvr`](../sig/ML_SVM.md#val-assvr) | `svr_config -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`decisionFunctionLinearSvc`](../sig/ML_SVM.md#val-decisionfunctionlinearsvc) | `linear_svc_model -> MlMatrix.design -> real Tensor.t` |
| val | [`decisionFunctionOneClass`](../sig/ML_SVM.md#val-decisionfunctiononeclass) | `one_class_model -> real Tensor.t -> real Tensor.t` |
| val | [`decisionFunctionSvc`](../sig/ML_SVM.md#val-decisionfunctionsvc) | `svc_model -> real Tensor.t -> real Tensor.t` |
| val | [`defaultLinearConfig`](../sig/ML_SVM.md#val-defaultlinearconfig) | `linear_config` |
| val | [`defaultSvcConfig`](../sig/ML_SVM.md#val-defaultsvcconfig) | `svc_config` |
| val | [`defaultSvrConfig`](../sig/ML_SVM.md#val-defaultsvrconfig) | `svr_config` |
| val | [`fitLinearSvc`](../sig/ML_SVM.md#val-fitlinearsvc) | `linear_config -> MlMatrix.design * Int64.int Tensor.t -> linear_svc_model` |
| val | [`fitLinearSvr`](../sig/ML_SVM.md#val-fitlinearsvr) | `{c : real, epsilon : real, fitIntercept : bool, maxIter : int, seed : Word64.word, tol : real} -> MlMatrix.design * real Tensor.t -> linear_svr_model` |
| val | [`fitNuSvc`](../sig/ML_SVM.md#val-fitnusvc) | `{cacheSizeMb : real, kernel : kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> real Tensor.t * Int64.int Tensor.t -> nu_svc_model` |
| val | [`fitNuSvr`](../sig/ML_SVM.md#val-fitnusvr) | `{c : real, cacheSizeMb : real, kernel : kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> real Tensor.t * real Tensor.t -> nu_svr_model` |
| val | [`fitOneClassSvm`](../sig/ML_SVM.md#val-fitoneclasssvm) | `{cacheSizeMb : real, kernel : kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> real Tensor.t -> one_class_model` |
| val | [`fitSvc`](../sig/ML_SVM.md#val-fitsvc) | `svc_config -> real Tensor.t * Int64.int Tensor.t -> svc_model` |
| val | [`fitSvr`](../sig/ML_SVM.md#val-fitsvr) | `svr_config -> real Tensor.t * real Tensor.t -> svr_model` |
| val | [`fromLinearSvcSpec`](../sig/ML_SVM.md#val-fromlinearsvcspec) | `{classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t} -> linear_svc_model` |
| val | [`fromLinearSvrSpec`](../sig/ML_SVM.md#val-fromlinearsvrspec) | `{coef : real Tensor.t, intercept : real} -> linear_svr_model` |
| val | [`fromSvcSpec`](../sig/ML_SVM.md#val-fromsvcspec) | `{classes : Int64.int Tensor.t, dualCoef : real Tensor.t, intercept : real Tensor.t, kernel : kernel, nSupport : Int64.int Tensor.t, probA : real Tensor.t option, probB : real Tensor.t option, supportIdx : Int64.int Tensor.t, supportVectors : real Tensor.t} -> svc_model` |
| val | [`fromSvrSpec`](../sig/ML_SVM.md#val-fromsvrspec) | `{dualCoef : real Tensor.t, intercept : real, kernel : kernel, supportIdx : Int64.int Tensor.t, supportVectors : real Tensor.t} -> svr_model` |
| val | [`linearSvcParams`](../sig/ML_SVM.md#val-linearsvcparams) | `linear_svc_model -> {classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t}` |
| val | [`linearSvrParams`](../sig/ML_SVM.md#val-linearsvrparams) | `linear_svr_model -> {coef : real Tensor.t, intercept : real}` |
| val | [`predictLinearSvc`](../sig/ML_SVM.md#val-predictlinearsvc) | `linear_svc_model -> MlMatrix.design -> Int64.int Tensor.t` |
| val | [`predictLinearSvr`](../sig/ML_SVM.md#val-predictlinearsvr) | `linear_svr_model -> MlMatrix.design -> real Tensor.t` |
| val | [`predictNuSvc`](../sig/ML_SVM.md#val-predictnusvc) | `nu_svc_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictNuSvr`](../sig/ML_SVM.md#val-predictnusvr) | `nu_svr_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictOneClass`](../sig/ML_SVM.md#val-predictoneclass) | `one_class_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictProbaSvc`](../sig/ML_SVM.md#val-predictprobasvc) | `svc_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictSvc`](../sig/ML_SVM.md#val-predictsvc) | `svc_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictSvr`](../sig/ML_SVM.md#val-predictsvr) | `svr_model -> real Tensor.t -> real Tensor.t` |
| val | [`svcKktViolation`](../sig/ML_SVM.md#val-svckktviolation) | `svc_model -> real` |
| val | [`svcSupportVectors`](../sig/ML_SVM.md#val-svcsupportvectors) | `svc_model -> {classes : Int64.int Tensor.t, dualCoef : real Tensor.t, intercept : real Tensor.t, kernel : kernel, nSupport : Int64.int Tensor.t, probA : real Tensor.t option, probB : real Tensor.t option, supportIdx : Int64.int Tensor.t, supportVectors : real Tensor.t}` |
| val | [`svrKktViolation`](../sig/ML_SVM.md#val-svrkktviolation) | `svr_model -> real` |
| val | [`svrSupportVectors`](../sig/ML_SVM.md#val-svrsupportvectors) | `svr_model -> {dualCoef : real Tensor.t, intercept : real, kernel : kernel, supportIdx : Int64.int Tensor.t, supportVectors : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/ml/ml\_svm.sml; do not edit.</sub>
