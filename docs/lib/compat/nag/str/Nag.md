# structure Nag

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Nag**

|  |  |
| --- | --- |
| Signature | [`NAG`](../sig/NAG.md) |
| Status | required |
| Members | 160 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Synopsis

```sml
structure Nag : NAG
```

Unified NAG Mark 31.1 compatibility facade ([`Nag`](Nag.md)) re-exporting all 48
chapter sub-structures across all ten domain slices, the mechanical
51-chapter Mark 31.1 completeness ledger, and flagship short-name and
descriptive long-name aliases with zero algorithmic logic.

## Members

What each means is on [`NAG`](../sig/NAG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`chapter_info`](../sig/NAG.md#type-chapter_info) | `{chapter : string, moduleName : string, nativeLibs : string list, note : string, slice : string, status : chapter_status, title : string}` |
| datatype | [`chapter_status`](../sig/NAG.md#type-chapter_status) | `InScopeMath` &#124; `MappedExisting` &#124; `ExcludedPlatform` |
| val | [`a02aa`](../sig/NAG.md#val-a02aa) | `S.complex -> S.complex` |
| val | [`a02ab`](../sig/NAG.md#val-a02ab) | `S.complex -> real` |
| val | [`c02af`](../sig/NAG.md#val-c02af) | `S.complex vector -> S.complex vector` |
| val | [`c02ag`](../sig/NAG.md#val-c02ag) | `RealVector.vector -> S.complex vector` |
| val | [`c05ay`](../sig/NAG.md#val-c05ay) | `{a : real, b : real, f : real -> real, maxIter : int, tol : real} -> C05.root_result` |
| val | [`c06ba`](../sig/NAG.md#val-c06ba) | `RealVector.vector -> C06Series.accel_result` |
| val | [`c06pa`](../sig/NAG.md#val-c06pa) | `real Tensor.t -> S.complex Tensor.t` |
| val | [`c06pc`](../sig/NAG.md#val-c06pc) | `{forward : bool} -> S.complex Tensor.t -> S.complex Tensor.t` |
| val | [`c09ca`](../sig/NAG.md#val-c09ca) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, cD : real Tensor.t}` |
| val | [`chapterInfo`](../sig/NAG.md#val-chapterinfo) | `string -> chapter_info option` |
| val | [`chapters`](../sig/NAG.md#val-chapters) | `chapter_info list` |
| val | [`d01aj`](../sig/NAG.md#val-d01aj) | `D01.quad_opts -> (real -> real) * real * real -> D01.quad_result` |
| val | [`d02cj`](../sig/NAG.md#val-d02cj) | `{event : (real * RealVector.vector -> real) option, rhs : real * RealVector.vector -> RealVector.vector, t0 : real, t1 : real, tol : real, y0 : RealVector.vector} -> {eval : real -> RealVector.vector, events : {index : int, name : string, t : real, y : RealVector.vector} vector, method : Ivp.method, stats : {jacEvals : int, linearSolves : int, luDecomps : int, rhsEvals : int, stepsAccepted : int, stepsRejected : int}, status : Ivp.status, t0 : real, tEnd : real, ts : RealVector.vector, ys : RealVector.vector vector}` |
| val | [`d03pc`](../sig/NAG.md#val-d03pc) | `{atol : real, initialStep : real option, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxStep : real option, rtol : real} -> {pde : {coupledOde : {numOde : int, residual : {t : real, uAt : int -> RealVector.vector, v : RealVector.vector, vp : RealVector.vector} -> RealVector.vector, v0 : RealVector.vector, varKinds : Dae.var_kind vector option, vp0 : RealVector.vector option} option, flux : {t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector, x : real} -> RealVector.vector, geometry : Pde1dMol.geometry, leftBc : Pde1dMol.boundary_cond, numPde : int, pMatrix : ({t : real, u : RealVector.vector, ux : RealVector.vector, x : real} -> real Tensor.t) option, rightBc : Pde1dMol.boundary_cond, source : {t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector, x : real} -> RealVector.vector}, t0 : real, t1 : real, u0 : real -> RealVector.vector, xs : RealVector.vector} -> {evalAt : real -> RealVector.vector, method : string, numOde : int, numPde : int, steps : int, t0 : real, tEnd : real, ts : RealVector.vector, uFinal : RealVector.vector vector, uHistory : RealVector.vector vector vector, vFinal : RealVector.vector, xHistory : RealVector.vector vector, xs : RealVector.vector}` |
| val | [`d04aa`](../sig/NAG.md#val-d04aa) | `{f : real -> real, maxOrder : int, step : real, x : real} -> D04.deriv_result` |
| val | [`d05aa`](../sig/NAG.md#val-d05aa) | `{a : real, b : real, g : real -> real, kernel : real * real -> real, lambda : real, nodes : int, tol : real} -> {converged : bool, eval : real -> real, maxResidual : real, method : string, nodes : int, xs : RealVector.vector, ys : RealVector.vector}` |
| val | [`d06aa`](../sig/NAG.md#val-d06aa) | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`e01be`](../sig/NAG.md#val-e01be) | `RealVector.vector * RealVector.vector -> Spline.t` |
| val | [`e01bf`](../sig/NAG.md#val-e01bf) | `Spline.t * RealVector.vector -> RealVector.vector` |
| val | [`e02ad`](../sig/NAG.md#val-e02ad) | `{degree : int, domain : (real * real) option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real}` |
| val | [`e02ba`](../sig/NAG.md#val-e02ba) | `{degree : int, interiorKnots : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | [`e04mt`](../sig/NAG.md#val-e04mt) | `OptModel.t -> {dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |
| val | [`e04ra`](../sig/NAG.md#val-e04ra) | `int -> OptModel.t` |
| val | [`e05jb`](../sig/NAG.md#val-e05jb) | `{limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, localPolish : bool, maxFuncEvals : int, maxLevels : int, tol : real} -> {conLower : RealVector.vector option, conUpper : RealVector.vector option, evalCon : (RealVector.vector -> RealVector.vector) option, evalObj : RealVector.vector -> real, lower : RealVector.vector, sense : OptLp.sense, upper : RealVector.vector} -> {funcEvals : int, iterations : int, objVal : real, primalRes : real, rng : Random.gen option, status : OptLp.status, x : RealVector.vector}` |
| val | [`excludedPlatformChapters`](../sig/NAG.md#val-excludedplatformchapters) | `chapter_info list` |
| val | [`f01ec`](../sig/NAG.md#val-f01ec) | `real Tensor.t -> real Tensor.t` |
| val | [`f02fa`](../sig/NAG.md#val-f02fa) | `{uplo : Lapack.uplo} -> real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | [`f03ba`](../sig/NAG.md#val-f03ba) | `'a Tensor.t -> {logabsdet : real Tensor.t, sign : 'a Tensor.t}` |
| val | [`f04ba`](../sig/NAG.md#val-f04ba) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07ad`](../sig/NAG.md#val-f07ad) | `'a Tensor.t -> {l : 'a Tensor.t, p : Int64.int Tensor.t, u : 'a Tensor.t}` |
| val | [`f08fa`](../sig/NAG.md#val-f08fa) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`f10ca`](../sig/NAG.md#val-f10ca) | `{oversample : int, powerIter : int, rank : int, sketch : RandLinAlg.sketch_kind} -> real Tensor.t -> Random.gen -> {s : real Tensor.t, u : real Tensor.t, vt : real Tensor.t} * Random.gen` |
| val | [`f11ja`](../sig/NAG.md#val-f11ja) | `F11.chol_options -> 'a SparseMat.t -> 'a SparseChol.factor` |
| val | [`f11md`](../sig/NAG.md#val-f11md) | `F11.lu_options -> 'a SparseMat.t -> 'a SparseLu.factor` |
| val | [`f12ja`](../sig/NAG.md#val-f12ja) | `F12.feast_options` |
| val | [`f12jb`](../sig/NAG.md#val-f12jb) | `F12.feast_options -> {a : 'a SparseMat.t, emax : real, emin : real} -> 'a F12.feast_hermitian_result` |
| val | [`f16ea`](../sig/NAG.md#val-f16ea) | `{prec : Blas.acc_prec} -> real Tensor.t * real Tensor.t -> real` |
| val | [`g01aa`](../sig/NAG.md#val-g01aa) | `real vector -> {iqr : real, kurtosis : real, mad : real, max : real, mean : real, median : real, min : real, n : int, q25 : real, q75 : real, sd : real, skewness : real, variance : real}` |
| val | [`g01ea`](../sig/NAG.md#val-g01ea) | `real -> real` |
| val | [`g02aa`](../sig/NAG.md#val-g02aa) | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, matrix : real Tensor.t, maxIter : int, tol : real} -> {converged : bool, frobError : real, iterations : int, matrix : real Tensor.t}` |
| val | [`g03aa`](../sig/NAG.md#val-g03aa) | `{data : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nComponents : int option, standardize : bool} -> {components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, mean : real Tensor.t, scores : real Tensor.t, singularValues : real Tensor.t}` |
| val | [`g05kf`](../sig/NAG.md#val-g05kf) | `RandomEngine.engine * Word64.word -> RandomEngine.state` |
| val | [`g13na`](../sig/NAG.md#val-g13na) | `{cost : Changepoint.cost_model, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, minSegLen : int, penalty : Changepoint.penalty} -> RealVector.vector -> {changepoints : int vector, nChangepoints : int, penaltyValue : real, segments : {cost : real, endIdx : int, length : int, mean : real, startIdx : int, variance : real} vector, totalCost : real}` |
| val | [`g22ya`](../sig/NAG.md#val-g22ya) | `{formula : string, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, vars : {kind : StatsFormula.var_kind, name : string} vector} -> StatsFormula.handle_t` |
| val | [`h02bk`](../sig/NAG.md#val-h02bk) | `{branchRule : OptMilp.branch_rule, enableCuts : bool, enableHeuristics : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxCutRounds : int, maxNodes : int, tolAbsGap : real, tolFeas : real, tolGap : real, tolInt : real} -> {a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense, varKinds : OptMilp.var_kind vector} -> {bestBound : real, bestObj : real, cutsAdded : int, gap : real, lpIterations : int, nodesExplored : int, primalRes : real, status : OptLp.status, x : RealVector.vector}` |
| val | [`inScopeChapters`](../sig/NAG.md#val-inscopechapters) | `chapter_info list` |
| val | [`m01ca`](../sig/NAG.md#val-m01ca) | `NagM01.sort_order -> real vector -> real vector` |
| val | [`mappedExistingChapters`](../sig/NAG.md#val-mappedexistingchapters) | `chapter_info list` |
| val | [`markVersion`](../sig/NAG.md#val-markversion) | `string` |
| val | [`nag_1d_cheb_fit`](../sig/NAG.md#val-nag_1d_cheb_fit) | `{degree : int, domain : (real * real) option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real}` |
| val | [`nag_1d_monotonic_eval`](../sig/NAG.md#val-nag_1d_monotonic_eval) | `Spline.t * RealVector.vector -> RealVector.vector` |
| val | [`nag_1d_monotonic_interpolant`](../sig/NAG.md#val-nag_1d_monotonic_interpolant) | `RealVector.vector * RealVector.vector -> Spline.t` |
| val | [`nag_1d_spline_fit_knots`](../sig/NAG.md#val-nag_1d_spline_fit_knots) | `{degree : int, interiorKnots : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | [`nag_complex_abs`](../sig/NAG.md#val-nag_complex_abs) | `S.complex -> real` |
| val | [`nag_complex_sqrt`](../sig/NAG.md#val-nag_complex_sqrt) | `S.complex -> S.complex` |
| val | [`nag_correg_corrmat_nearest`](../sig/NAG.md#val-nag_correg_corrmat_nearest) | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, matrix : real Tensor.t, maxIter : int, tol : real} -> {converged : bool, frobError : real, iterations : int, matrix : real Tensor.t}` |
| val | [`nag_date_time`](../sig/NAG.md#val-nag_date_time) | `unit -> X05.date_time` |
| val | [`nag_ddot_ex`](../sig/NAG.md#val-nag_ddot_ex) | `{prec : Blas.acc_prec} -> real Tensor.t * real Tensor.t -> real` |
| val | [`nag_dgetrf`](../sig/NAG.md#val-nag_dgetrf) | `'a Tensor.t -> {l : 'a Tensor.t, p : Int64.int Tensor.t, u : 'a Tensor.t}` |
| val | [`nag_dsyev`](../sig/NAG.md#val-nag_dsyev) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`nag_dwt_1d`](../sig/NAG.md#val-nag_dwt_1d) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, cD : real Tensor.t}` |
| val | [`nag_euler`](../sig/NAG.md#val-nag_euler) | `real` |
| val | [`nag_feast_default_opts`](../sig/NAG.md#val-nag_feast_default_opts) | `F12.feast_options` |
| val | [`nag_feast_hermitian`](../sig/NAG.md#val-nag_feast_hermitian) | `F12.feast_options -> {a : 'a SparseMat.t, emax : real, emin : real} -> 'a F12.feast_hermitian_result` |
| val | [`nag_fft_complex_1d`](../sig/NAG.md#val-nag_fft_complex_1d) | `{forward : bool} -> S.complex Tensor.t -> S.complex Tensor.t` |
| val | [`nag_fft_real_1d`](../sig/NAG.md#val-nag_fft_real_1d) | `real Tensor.t -> S.complex Tensor.t` |
| val | [`nag_glopt_bnd_mcs_solve`](../sig/NAG.md#val-nag_glopt_bnd_mcs_solve) | `{limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, localPolish : bool, maxFuncEvals : int, maxLevels : int, tol : real} -> {conLower : RealVector.vector option, conUpper : RealVector.vector option, evalCon : (RealVector.vector -> RealVector.vector) option, evalObj : RealVector.vector -> real, lower : RealVector.vector, sense : OptLp.sense, upper : RealVector.vector} -> {funcEvals : int, iterations : int, objVal : real, primalRes : real, rng : Random.gen option, status : OptLp.status, x : RealVector.vector}` |
| val | [`nag_inteq_fredholm2_smooth`](../sig/NAG.md#val-nag_inteq_fredholm2_smooth) | `{a : real, b : real, g : real -> real, kernel : real * real -> real, lambda : real, nodes : int, tol : real} -> {converged : bool, eval : real -> real, maxResidual : real, method : string, nodes : int, xs : RealVector.vector, ys : RealVector.vector}` |
| val | [`nag_lm_formula_init`](../sig/NAG.md#val-nag_lm_formula_init) | `{formula : string, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, vars : {kind : StatsFormula.var_kind, name : string} vector} -> StatsFormula.handle_t` |
| val | [`nag_machine_precision`](../sig/NAG.md#val-nag_machine_precision) | `real` |
| val | [`nag_mesh2d_inc`](../sig/NAG.md#val-nag_mesh2d_inc) | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mip_ilp_sparse`](../sig/NAG.md#val-nag_mip_ilp_sparse) | `{branchRule : OptMilp.branch_rule, enableCuts : bool, enableHeuristics : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxCutRounds : int, maxNodes : int, tolAbsGap : real, tolFeas : real, tolGap : real, tolInt : real} -> {a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense, varKinds : OptMilp.var_kind vector} -> {bestBound : real, bestObj : real, cutsAdded : int, gap : real, lpIterations : int, nodesExplored : int, primalRes : real, status : OptLp.status, x : RealVector.vector}` |
| val | [`nag_mv_prin_comp`](../sig/NAG.md#val-nag_mv_prin_comp) | `{data : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nComponents : int option, standardize : bool} -> {components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, mean : real Tensor.t, scores : real Tensor.t, singularValues : real Tensor.t}` |
| val | [`nag_numdiff_1d_high_order`](../sig/NAG.md#val-nag_numdiff_1d_high_order) | `{f : real -> real, maxOrder : int, step : real, x : real} -> D04.deriv_result` |
| val | [`nag_ode_ivp_adams_roots`](../sig/NAG.md#val-nag_ode_ivp_adams_roots) | `{event : (real * RealVector.vector -> real) option, rhs : real * RealVector.vector -> RealVector.vector, t0 : real, t1 : real, tol : real, y0 : RealVector.vector} -> {eval : real -> RealVector.vector, events : {index : int, name : string, t : real, y : RealVector.vector} vector, method : Ivp.method, stats : {jacEvals : int, linearSolves : int, luDecomps : int, rhsEvals : int, stepsAccepted : int, stepsRejected : int}, status : Ivp.status, t0 : real, tEnd : real, ts : RealVector.vector, ys : RealVector.vector vector}` |
| val | [`nag_opt_bsm_greeks`](../sig/NAG.md#val-nag_opt_bsm_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> S30.greeks` |
| val | [`nag_opt_bsm_price`](../sig/NAG.md#val-nag_opt_bsm_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_handle_init`](../sig/NAG.md#val-nag_opt_handle_init) | `int -> OptModel.t` |
| val | [`nag_opt_handle_solve_lp_ipm`](../sig/NAG.md#val-nag_opt_handle_solve_lp_ipm) | `OptModel.t -> {dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |
| val | [`nag_pde_1d_parab_fd`](../sig/NAG.md#val-nag_pde_1d_parab_fd) | `{atol : real, initialStep : real option, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxStep : real option, rtol : real} -> {pde : {coupledOde : {numOde : int, residual : {t : real, uAt : int -> RealVector.vector, v : RealVector.vector, vp : RealVector.vector} -> RealVector.vector, v0 : RealVector.vector, varKinds : Dae.var_kind vector option, vp0 : RealVector.vector option} option, flux : {t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector, x : real} -> RealVector.vector, geometry : Pde1dMol.geometry, leftBc : Pde1dMol.boundary_cond, numPde : int, pMatrix : ({t : real, u : RealVector.vector, ux : RealVector.vector, x : real} -> real Tensor.t) option, rightBc : Pde1dMol.boundary_cond, source : {t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector, x : real} -> RealVector.vector}, t0 : real, t1 : real, u0 : real -> RealVector.vector, xs : RealVector.vector} -> {evalAt : real -> RealVector.vector, method : string, numOde : int, numPde : int, steps : int, t0 : real, tEnd : real, ts : RealVector.vector, uFinal : RealVector.vector vector, uHistory : RealVector.vector vector vector, vFinal : RealVector.vector, xHistory : RealVector.vector vector, xs : RealVector.vector}` |
| val | [`nag_pi`](../sig/NAG.md#val-nag_pi) | `real` |
| val | [`nag_prob_normal`](../sig/NAG.md#val-nag_prob_normal) | `real -> real` |
| val | [`nag_quad_1d_fin_gen`](../sig/NAG.md#val-nag_quad_1d_fin_gen) | `D01.quad_opts -> (real -> real) * real * real -> D01.quad_result` |
| val | [`nag_rand_init_repeat`](../sig/NAG.md#val-nag_rand_init_repeat) | `RandomEngine.engine * Word64.word -> RandomEngine.state` |
| val | [`nag_rand_svd`](../sig/NAG.md#val-nag_rand_svd) | `{oversample : int, powerIter : int, rank : int, sketch : RandLinAlg.sketch_kind} -> real Tensor.t -> Random.gen -> {s : real Tensor.t, u : real Tensor.t, vt : real Tensor.t} * Random.gen` |
| val | [`nag_real_gen_slogdet`](../sig/NAG.md#val-nag_real_gen_slogdet) | `'a Tensor.t -> {logabsdet : real Tensor.t, sign : 'a Tensor.t}` |
| val | [`nag_real_inner_prod`](../sig/NAG.md#val-nag_real_inner_prod) | `RealVector.vector * RealVector.vector -> real` |
| val | [`nag_real_lin_eqn`](../sig/NAG.md#val-nag_real_lin_eqn) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_real_mat_exp`](../sig/NAG.md#val-nag_real_mat_exp) | `real Tensor.t -> real Tensor.t` |
| val | [`nag_real_sort`](../sig/NAG.md#val-nag_real_sort) | `NagM01.sort_order -> real vector -> real vector` |
| val | [`nag_real_symm_all_eigenvalues`](../sig/NAG.md#val-nag_real_symm_all_eigenvalues) | `{uplo : Lapack.uplo} -> real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | [`nag_sparse_chol_factor`](../sig/NAG.md#val-nag_sparse_chol_factor) | `F11.chol_options -> 'a SparseMat.t -> 'a SparseChol.factor` |
| val | [`nag_sparse_lu_factor`](../sig/NAG.md#val-nag_sparse_lu_factor) | `F11.lu_options -> 'a SparseMat.t -> 'a SparseLu.factor` |
| val | [`nag_specfun_bessel_j0`](../sig/NAG.md#val-nag_specfun_bessel_j0) | `real -> real` |
| val | [`nag_specfun_erf`](../sig/NAG.md#val-nag_specfun_erf) | `real -> real` |
| val | [`nag_sum_accelerate_levin`](../sig/NAG.md#val-nag_sum_accelerate_levin) | `RealVector.vector -> C06Series.accel_result` |
| val | [`nag_summary_stats_1var`](../sig/NAG.md#val-nag_summary_stats_1var) | `real vector -> {iqr : real, kurtosis : real, mad : real, max : real, mean : real, median : real, min : real, n : int, q25 : real, q75 : real, sd : real, skewness : real, variance : real}` |
| val | [`nag_tsa_cp_pelt`](../sig/NAG.md#val-nag_tsa_cp_pelt) | `{cost : Changepoint.cost_model, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, minSegLen : int, penalty : Changepoint.penalty} -> RealVector.vector -> {changepoints : int vector, nChangepoints : int, penaltyValue : real, segments : {cost : real, endIdx : int, length : int, mean : real, startIdx : int, variance : real} vector, totalCost : real}` |
| val | [`nag_zero_cont_func_bd_1`](../sig/NAG.md#val-nag_zero_cont_func_bd_1) | `{a : real, b : real, f : real -> real, maxIter : int, tol : real} -> C05.root_result` |
| val | [`nag_zeros_poly_complex`](../sig/NAG.md#val-nag_zeros_poly_complex) | `S.complex vector -> S.complex vector` |
| val | [`nag_zeros_poly_real`](../sig/NAG.md#val-nag_zeros_poly_real) | `RealVector.vector -> S.complex vector` |
| val | [`s15ae`](../sig/NAG.md#val-s15ae) | `real -> real` |
| val | [`s17ae`](../sig/NAG.md#val-s17ae) | `real -> real` |
| val | [`s30aa`](../sig/NAG.md#val-s30aa) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30ab`](../sig/NAG.md#val-s30ab) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> S30.greeks` |
| val | [`x01aa`](../sig/NAG.md#val-x01aa) | `real` |
| val | [`x01ab`](../sig/NAG.md#val-x01ab) | `real` |
| val | [`x02aj`](../sig/NAG.md#val-x02aj) | `real` |
| val | [`x03aa`](../sig/NAG.md#val-x03aa) | `RealVector.vector * RealVector.vector -> real` |
| val | [`x05aa`](../sig/NAG.md#val-x05aa) | `unit -> X05.date_time` |
| structure | [`A02`](../str/Nag.A02.md) |  |
| structure | [`C02`](../str/Nag.C02.md) |  |
| structure | [`C05`](../str/Nag.C05.md) |  |
| structure | [`C06`](../str/Nag.C06.md) |  |
| structure | [`C06Series`](../str/Nag.C06Series.md) |  |
| structure | [`C09`](../str/Nag.C09.md) |  |
| structure | [`D01`](../str/Nag.D01.md) |  |
| structure | [`D02`](../str/Nag.D02.md) |  |
| structure | [`D03`](../str/Nag.D03.md) |  |
| structure | [`D04`](../str/Nag.D04.md) |  |
| structure | [`D05`](../str/Nag.D05.md) |  |
| structure | [`D06`](../str/Nag.D06.md) |  |
| structure | [`E01`](../str/Nag.E01.md) |  |
| structure | [`E02`](../str/Nag.E02.md) |  |
| structure | [`E04`](../str/Nag.E04.md) |  |
| structure | [`E05`](../str/Nag.E05.md) |  |
| structure | [`F01`](../str/Nag.F01.md) |  |
| structure | [`F02`](../str/Nag.F02.md) |  |
| structure | [`F03`](../str/Nag.F03.md) |  |
| structure | [`F04`](../str/Nag.F04.md) |  |
| structure | [`F05`](../str/Nag.F05.md) |  |
| structure | [`F06`](../str/Nag.F06.md) |  |
| structure | [`F07`](../str/Nag.F07.md) |  |
| structure | [`F08`](../str/Nag.F08.md) |  |
| structure | [`F10`](../str/Nag.F10.md) |  |
| structure | [`F11`](../str/Nag.F11.md) |  |
| structure | [`F12`](../str/Nag.F12.md) |  |
| structure | [`F16`](../str/Nag.F16.md) |  |
| structure | [`G01`](../str/Nag.G01.md) |  |
| structure | [`G02`](../str/Nag.G02.md) |  |
| structure | [`G03`](../str/Nag.G03.md) |  |
| structure | [`G04`](../str/Nag.G04.md) |  |
| structure | [`G05`](../str/Nag.G05.md) |  |
| structure | [`G07`](../str/Nag.G07.md) |  |
| structure | [`G08`](../str/Nag.G08.md) |  |
| structure | [`G10`](../str/Nag.G10.md) |  |
| structure | [`G11`](../str/Nag.G11.md) |  |
| structure | [`G12`](../str/Nag.G12.md) |  |
| structure | [`G13`](../str/Nag.G13.md) |  |
| structure | [`G22`](../str/Nag.G22.md) |  |
| structure | [`H`](../str/Nag.H.md) |  |
| structure | [`M01`](../str/Nag.M01.md) |  |
| structure | [`S`](../str/Nag.S.md) |  |
| structure | [`S30`](../str/Nag.S30.md) |  |
| structure | [`X01`](../str/Nag.X01.md) |  |
| structure | [`X02`](../str/Nag.X02.md) |  |
| structure | [`X03`](../str/Nag.X03.md) |  |
| structure | [`X05`](../str/Nag.X05.md) |  |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
