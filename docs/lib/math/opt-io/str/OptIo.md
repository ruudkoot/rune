# structure OptIo

[Optimization Problem File I/O and Protobuf Codecs](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OptIo**

|  |  |
| --- | --- |
| Signature | [`OPT_IO`](../sig/OPT_IO.md) |
| Status | required |
| Members | 19 |
| Tests | not listed |
| Source | [lib/math/opt/io/opt\_io.sml](../../../../../lib/math/opt/io/opt_io.sml) |

## Synopsis

```sml
structure OptIo :> OPT_IO
```

Bounded plain and Gzip-compressed file readers and atomic writers for MPS,
QPS, CPLEX `.lp`/`.sol`, SDPA, compact binary snapshots, and OR-Tools
`MPModelProto` files.

## Members

What each means is on [`OPT_IO`](../sig/OPT_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`readAuto`](../sig/OPT_IO.md#val-readauto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readBinary`](../sig/OPT_IO.md#val-readbinary) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readLp`](../sig/OPT_IO.md#val-readlp) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readMathOptModelProto`](../sig/OPT_IO.md#val-readmathoptmodelproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readMathOptResultProto`](../sig/OPT_IO.md#val-readmathoptresultproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> {barrierIterations : int, detail : string, dualBound : real, dualRays : {dualValues : (int * real) list, reducedCosts : (int * real) list} list, dualStatus : OptProto.mathopt_feasibility, firstOrderIterations : int, limit : OptProto.mathopt_limit, nodeCount : int, primalBound : real, primalOrDualInfeasible : bool, primalRays : (int * real) list list, primalStatus : OptProto.mathopt_feasibility, simplexIterations : int, solutions : {basis : {basicDualFeasibility : OptProto.mathopt_feasibility, constraintStatus : (int * OptLp.basis_status) list, variableStatus : (int * OptLp.basis_status) list} option, dual : {dualValues : (int * real) list, feasibilityStatus : OptProto.mathopt_feasibility, objectiveValue : real option, quadDualValues : (int * real) list, reducedCosts : (int * real) list} option, primal : {auxObjectiveValues : (int * real) list, feasibilityStatus : OptProto.mathopt_feasibility, objectiveValue : real, variableValues : (int * real) list} option} list, solveTimeSec : real, status : OptLp.status}` |
| val | [`readMpModelProto`](../sig/OPT_IO.md#val-readmpmodelproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readMps`](../sig/OPT_IO.md#val-readmps) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readQps`](../sig/OPT_IO.md#val-readqps) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OptModel.t` |
| val | [`readSdpa`](../sig/OPT_IO.md#val-readsdpa) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> {aBlocks : (int * int * real Tensor.t) list, b : RealVector.vector, blockStruct : OptSdp.block_spec list, cBlocks : real Tensor.t list}` |
| val | [`readSol`](../sig/OPT_IO.md#val-readsol) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> {objVal : real option, values : (string * real) list}` |
| val | [`writeBinary`](../sig/OPT_IO.md#val-writebinary) | `{compress : bool} -> string * OptModel.t -> unit` |
| val | [`writeLp`](../sig/OPT_IO.md#val-writelp) | `{compress : bool} -> string * OptModel.t -> unit` |
| val | [`writeMathOptModelProto`](../sig/OPT_IO.md#val-writemathoptmodelproto) | `{compress : bool} -> string * OptModel.t -> unit` |
| val | [`writeMathOptResultProto`](../sig/OPT_IO.md#val-writemathoptresultproto) | `{compress : bool} -> string * {barrierIterations : int, detail : string, dualBound : real, dualRays : {dualValues : (int * real) list, reducedCosts : (int * real) list} list, dualStatus : OptProto.mathopt_feasibility, firstOrderIterations : int, limit : OptProto.mathopt_limit, nodeCount : int, primalBound : real, primalOrDualInfeasible : bool, primalRays : (int * real) list list, primalStatus : OptProto.mathopt_feasibility, simplexIterations : int, solutions : {basis : {basicDualFeasibility : OptProto.mathopt_feasibility, constraintStatus : (int * OptLp.basis_status) list, variableStatus : (int * OptLp.basis_status) list} option, dual : {dualValues : (int * real) list, feasibilityStatus : OptProto.mathopt_feasibility, objectiveValue : real option, quadDualValues : (int * real) list, reducedCosts : (int * real) list} option, primal : {auxObjectiveValues : (int * real) list, feasibilityStatus : OptProto.mathopt_feasibility, objectiveValue : real, variableValues : (int * real) list} option} list, solveTimeSec : real, status : OptLp.status} -> unit` |
| val | [`writeMpModelProto`](../sig/OPT_IO.md#val-writempmodelproto) | `{compress : bool} -> string * OptModel.t -> unit` |
| val | [`writeMps`](../sig/OPT_IO.md#val-writemps) | `{compress : bool} -> string * OptModel.t -> unit` |
| val | [`writeQps`](../sig/OPT_IO.md#val-writeqps) | `{compress : bool} -> string * OptModel.t -> unit` |
| val | [`writeSdpa`](../sig/OPT_IO.md#val-writesdpa) | `{compress : bool} -> string * {aBlocks : (int * int * real Tensor.t) list, b : RealVector.vector, blockStruct : OptSdp.block_spec list, cBlocks : real Tensor.t list} -> unit` |
| val | [`writeSol`](../sig/OPT_IO.md#val-writesol) | `{compress : bool} -> string * {objVal : real option, values : (string * real) list} -> unit` |

---

<sub>Generated by runedoc from lib/math/opt/io/opt\_io.sml; do not edit.</sub>
