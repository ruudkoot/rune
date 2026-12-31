(* Shallow vendor-isolated Google OR-Tools v10.0 Glop LP compatibility facade
   delegating 100% of solving, decomposition, `.lp` text, and Protobuf wire
   encoding/decoding to `OptLp`, `OptCodec`, and `OptProto`.

   Implements: ORTOOLS_GLOP *)
structure OrToolsGlop :> ORTOOLS_GLOP =
struct
  structure E = OptError
  structure L = OptLimits
  structure M = OptModel

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense
  datatype method = datatype OptLp.method
  datatype basis_status = datatype OptLp.basis_status

  type params = OptLp.options
  type warm_basis = OptLp.warm_basis
  type solution = OptLp.solution

  type linear_program = {
    name : string,
    sense : sense,
    objOffset : real,
    numVars : int,
    numCons : int,
    varNames : string IntMap.map,
    varLo : real IntMap.map,
    varHi : real IntMap.map,
    varObj : real IntMap.map,
    conNames : string IntMap.map,
    conLo : real IntMap.map,
    conHi : real IntMap.map,
    rows : real IntMap.map IntMap.map
  }

  val defaultParams : params = OptLp.defaultOptions

  fun isPosInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x > 0.0

  fun isNegInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x < 0.0

  fun checkFinite (ctx : string, x : real) : unit =
    if Real.isFinite x then ()
    else E.fail (E.NonFiniteInput, ctx ^ " must be finite")

  fun checkBounds (ctx : string, lo : real, hi : real) : unit =
    if Real.isNan lo orelse Real.isNan hi then
      E.fail (E.NonFiniteInput, ctx ^ " bound contains NaN")
    else if isPosInf lo then
      E.fail (E.InvalidModel, ctx ^ " lower bound cannot be +inf")
    else if isNegInf hi then
      E.fail (E.InvalidModel, ctx ^ " upper bound cannot be -inf")
    else ()

  fun getOr (m : 'a IntMap.map, k : int, def : 'a) : 'a =
    case IntMap.find (m, k) of
      SOME v => v
    | NONE => def

  fun empty () : linear_program = {
    name = "glop_lp",
    sense = OptLp.Minimize,
    objOffset = 0.0,
    numVars = 0,
    numCons = 0,
    varNames = IntMap.empty,
    varLo = IntMap.empty,
    varHi = IntMap.empty,
    varObj = IntMap.empty,
    conNames = IntMap.empty,
    conLo = IntMap.empty,
    conHi = IntMap.empty,
    rows = IntMap.empty
  }

  fun withName (name : string, lp : linear_program) : linear_program = {
    name = name,
    sense = #sense lp,
    objOffset = #objOffset lp,
    numVars = #numVars lp,
    numCons = #numCons lp,
    varNames = #varNames lp,
    varLo = #varLo lp,
    varHi = #varHi lp,
    varObj = #varObj lp,
    conNames = #conNames lp,
    conLo = #conLo lp,
    conHi = #conHi lp,
    rows = #rows lp
  }

  fun numVariables (lp : linear_program) : int = #numVars lp
  fun numConstraints (lp : linear_program) : int = #numCons lp

  fun addVariable ({name, lower, upper} : {name : string, lower : real, upper : real})
                  (lp : linear_program) : int * linear_program =
    let
      val col = #numVars lp
      val vname = if name = "" then "x" ^ Int.toString col else name
      val () = checkBounds ("variable " ^ vname, lower, upper)
    in
      (col,
       {name = #name lp,
        sense = #sense lp,
        objOffset = #objOffset lp,
        numVars = col + 1,
        numCons = #numCons lp,
        varNames = IntMap.insert (#varNames lp, col, vname),
        varLo = IntMap.insert (#varLo lp, col, lower),
        varHi = IntMap.insert (#varHi lp, col, upper),
        varObj = #varObj lp,
        conNames = #conNames lp,
        conLo = #conLo lp,
        conHi = #conHi lp,
        rows = #rows lp})
    end

  fun addConstraint ({name, lower, upper} : {name : string, lower : real, upper : real})
                    (lp : linear_program) : int * linear_program =
    let
      val row = #numCons lp
      val cname = if name = "" then "c" ^ Int.toString row else name
      val () = checkBounds ("constraint " ^ cname, lower, upper)
    in
      (row,
       {name = #name lp,
        sense = #sense lp,
        objOffset = #objOffset lp,
        numVars = #numVars lp,
        numCons = row + 1,
        varNames = #varNames lp,
        varLo = #varLo lp,
        varHi = #varHi lp,
        varObj = #varObj lp,
        conNames = IntMap.insert (#conNames lp, row, cname),
        conLo = IntMap.insert (#conLo lp, row, lower),
        conHi = IntMap.insert (#conHi lp, row, upper),
        rows = #rows lp})
    end

  fun setVariableBounds ({col, lower, upper} : {col : int, lower : real, upper : real})
                        (lp : linear_program) : linear_program =
    let
      val () =
        if col < 0 orelse col >= #numVars lp then
          E.fail (E.ShapeMismatch, "setVariableBounds: variable index out of range")
        else checkBounds ("variable " ^ Int.toString col, lower, upper)
    in
      {name = #name lp,
       sense = #sense lp,
       objOffset = #objOffset lp,
       numVars = #numVars lp,
       numCons = #numCons lp,
       varNames = #varNames lp,
       varLo = IntMap.insert (#varLo lp, col, lower),
       varHi = IntMap.insert (#varHi lp, col, upper),
       varObj = #varObj lp,
       conNames = #conNames lp,
       conLo = #conLo lp,
       conHi = #conHi lp,
       rows = #rows lp}
    end

  fun setConstraintBounds ({row, lower, upper} : {row : int, lower : real, upper : real})
                          (lp : linear_program) : linear_program =
    let
      val () =
        if row < 0 orelse row >= #numCons lp then
          E.fail (E.ShapeMismatch, "setConstraintBounds: constraint index out of range")
        else checkBounds ("constraint " ^ Int.toString row, lower, upper)
    in
      {name = #name lp,
       sense = #sense lp,
       objOffset = #objOffset lp,
       numVars = #numVars lp,
       numCons = #numCons lp,
       varNames = #varNames lp,
       varLo = #varLo lp,
       varHi = #varHi lp,
       varObj = #varObj lp,
       conNames = #conNames lp,
       conLo = IntMap.insert (#conLo lp, row, lower),
       conHi = IntMap.insert (#conHi lp, row, upper),
       rows = #rows lp}
    end

  fun setCoefficient ({row, col, coeff} : {row : int, col : int, coeff : real})
                     (lp : linear_program) : linear_program =
    let
      val () =
        if row < 0 orelse row >= #numCons lp then
          E.fail (E.ShapeMismatch, "setCoefficient: constraint index out of range")
        else if col < 0 orelse col >= #numVars lp then
          E.fail (E.ShapeMismatch, "setCoefficient: variable index out of range")
        else checkFinite ("setCoefficient", coeff)
      val rowMap = getOr (#rows lp, row, IntMap.empty)
      val rowMap' =
        if Real.== (coeff, 0.0) then IntMap.remove (rowMap, col)
        else IntMap.insert (rowMap, col, coeff)
      val rows' =
        if IntMap.isEmpty rowMap' then IntMap.remove (#rows lp, row)
        else IntMap.insert (#rows lp, row, rowMap')
    in
      {name = #name lp,
       sense = #sense lp,
       objOffset = #objOffset lp,
       numVars = #numVars lp,
       numCons = #numCons lp,
       varNames = #varNames lp,
       varLo = #varLo lp,
       varHi = #varHi lp,
       varObj = #varObj lp,
       conNames = #conNames lp,
       conLo = #conLo lp,
       conHi = #conHi lp,
       rows = rows'}
    end

  fun setObjectiveCoefficient ({col, coeff} : {col : int, coeff : real})
                              (lp : linear_program) : linear_program =
    let
      val () =
        if col < 0 orelse col >= #numVars lp then
          E.fail (E.ShapeMismatch, "setObjectiveCoefficient: variable index out of range")
        else checkFinite ("setObjectiveCoefficient", coeff)
      val varObj' =
        if Real.== (coeff, 0.0) then IntMap.remove (#varObj lp, col)
        else IntMap.insert (#varObj lp, col, coeff)
    in
      {name = #name lp,
       sense = #sense lp,
       objOffset = #objOffset lp,
       numVars = #numVars lp,
       numCons = #numCons lp,
       varNames = #varNames lp,
       varLo = #varLo lp,
       varHi = #varHi lp,
       varObj = varObj',
       conNames = #conNames lp,
       conLo = #conLo lp,
       conHi = #conHi lp,
       rows = #rows lp}
    end

  fun setObjectiveOffset (offset : real) (lp : linear_program) : linear_program =
    let
      val () = checkFinite ("setObjectiveOffset", offset)
    in
      {name = #name lp,
       sense = #sense lp,
       objOffset = offset,
       numVars = #numVars lp,
       numCons = #numCons lp,
       varNames = #varNames lp,
       varLo = #varLo lp,
       varHi = #varHi lp,
       varObj = #varObj lp,
       conNames = #conNames lp,
       conLo = #conLo lp,
       conHi = #conHi lp,
       rows = #rows lp}
    end

  fun setMaximization (isMax : bool) (lp : linear_program) : linear_program = {
    name = #name lp,
    sense = if isMax then OptLp.Maximize else OptLp.Minimize,
    objOffset = #objOffset lp,
    numVars = #numVars lp,
    numCons = #numCons lp,
    varNames = #varNames lp,
    varLo = #varLo lp,
    varHi = #varHi lp,
    varObj = #varObj lp,
    conNames = #conNames lp,
    conLo = #conLo lp,
    conHi = #conHi lp,
    rows = #rows lp
  }

  fun toOptLpProblem (lp : linear_program) : OptLp.problem =
    let
      val m = #numCons lp
      val n = #numVars lp
      val trips =
        IntMap.foldli (fn (r, rowMap, acc) =>
          IntMap.foldli (fn (c, v, a2) => (r, c, v) :: a2) acc rowMap) [] (#rows lp)
      val aMat =
        if List.null trips then SparseMat.empty TensorDtype.f64 (m, n)
        else SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = trips}
    in
      {sense = #sense lp,
       c = RealVector.tabulate (n, fn j => getOr (#varObj lp, j, 0.0)),
       objOffset = #objOffset lp,
       a = aMat,
       rowLower = RealVector.tabulate (m, fn i => getOr (#conLo lp, i, Real.negInf)),
       rowUpper = RealVector.tabulate (m, fn i => getOr (#conHi lp, i, Real.posInf)),
       colLower = RealVector.tabulate (n, fn j => getOr (#varLo lp, j, Real.negInf)),
       colUpper = RealVector.tabulate (n, fn j => getOr (#varHi lp, j, Real.posInf))}
    end

  fun fromOptLpProblemNamed (name : string,
                             vNameFn : int -> string,
                             cNameFn : int -> string,
                             prob : OptLp.problem) : linear_program =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val csr = SparseMat.toCsr (#a prob)
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr

      fun buildVars (j, vn, vl, vh, vo) =
        if j >= n then (vn, vl, vh, vo)
        else
          let
            val cj = RealVector.sub (#c prob, j)
            val vo' = if Real.== (cj, 0.0) then vo else IntMap.insert (vo, j, cj)
          in
            buildVars (j + 1,
              IntMap.insert (vn, j, vNameFn j),
              IntMap.insert (vl, j, RealVector.sub (#colLower prob, j)),
              IntMap.insert (vh, j, RealVector.sub (#colUpper prob, j)),
              vo')
          end
      val (varNames, varLo, varHi, varObj) =
        buildVars (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)

      fun buildCons (i, cn, cl, ch, rm) =
        if i >= m then (cn, cl, ch, rm)
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun rowLoop (p, rowMap) =
              if p >= e then rowMap
              else
                let val v = RealVector.sub (vv, p)
                in
                  if Real.== (v, 0.0) then rowLoop (p + 1, rowMap)
                  else rowLoop (p + 1, IntMap.insert (rowMap, Vector.sub (ci, p), v))
                end
            val rowMap = rowLoop (s, IntMap.empty)
            val rm' = if IntMap.isEmpty rowMap then rm else IntMap.insert (rm, i, rowMap)
          in
            buildCons (i + 1,
              IntMap.insert (cn, i, cNameFn i),
              IntMap.insert (cl, i, RealVector.sub (#rowLower prob, i)),
              IntMap.insert (ch, i, RealVector.sub (#rowUpper prob, i)),
              rm')
          end
      val (conNames, conLo, conHi, rows) =
        buildCons (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)
    in
      {name = name,
       sense = #sense prob,
       objOffset = #objOffset prob,
       numVars = n,
       numCons = m,
       varNames = varNames,
       varLo = varLo,
       varHi = varHi,
       varObj = varObj,
       conNames = conNames,
       conLo = conLo,
       conHi = conHi,
       rows = rows}
    end

  fun fromOptLpProblem (prob : OptLp.problem) : linear_program =
    fromOptLpProblemNamed ("glop_lp",
      fn j => "x" ^ Int.toString j,
      fn i => "c" ^ Int.toString i,
      prob)

  fun toOptModel (lp : linear_program) : M.t =
    let
      val n = #numVars lp
      val m = #numCons lp
      val names = List.tabulate (n, fn j => getOr (#varNames lp, j, "x" ^ Int.toString j))
      val loVec = RealVector.tabulate (n, fn j => getOr (#varLo lp, j, Real.negInf))
      val hiVec = RealVector.tabulate (n, fn j => getOr (#varHi lp, j, Real.posInf))
      val objVec = RealVector.tabulate (n, fn j => getOr (#varObj lp, j, 0.0))
      val m0 = M.setSense (#sense lp, M.withName (#name lp, M.empty ()))
      val m1 = M.addVars {
        count = n, names = SOME names,
        lower = Real.negInf, upper = Real.posInf, kind = M.Continuous
      } m0
      val m2 = M.setAllBounds {lower = loVec, upper = hiVec} m1
      val m3 = M.setLinObj {coeffs = objVec, offset = #objOffset lp} m2
      fun addCons (i, acc) =
        if i >= m then acc
        else
          let
            val cname = getOr (#conNames lp, i, "c" ^ Int.toString i)
            val lo = getOr (#conLo lp, i, Real.negInf)
            val hi = getOr (#conHi lp, i, Real.posInf)
            val terms = IntMap.toList (getOr (#rows lp, i, IntMap.empty))
          in
            addCons (i + 1, M.addLinCon {name = cname, coeffs = terms, lower = lo, upper = hi} acc)
          end
    in
      addCons (0, m3)
    end

  fun fromOptModel (model : M.t) : linear_program =
    let
      val v = M.inspect model
      val () =
        if isSome (#quadObj v) orelse Vector.length (#quadCons v) > 0 orelse
           Vector.length (#socCons v) > 0 orelse Vector.length (#sdpCons v) > 0 orelse
           isSome (#nonlinObj v) orelse Vector.length (#nonlinCons v) > 0 then
          E.fail (E.UnsupportedProblemClass,
            "OrToolsGlop supports only linear programs (LP/LP-relaxation)")
        else ()
      val n = Vector.length (#varNames v)
      val m = Vector.length (#linCons v)
      fun buildVars (j, vn, vl, vh, vo) =
        if j >= n then (vn, vl, vh, vo)
        else
          let
            val cj = RealVector.sub (#linObj v, j)
            val vo' = if Real.== (cj, 0.0) then vo else IntMap.insert (vo, j, cj)
          in
            buildVars (j + 1,
              IntMap.insert (vn, j, Vector.sub (#varNames v, j)),
              IntMap.insert (vl, j, RealVector.sub (#varLower v, j)),
              IntMap.insert (vh, j, RealVector.sub (#varUpper v, j)),
              vo')
          end
      val (varNames, varLo, varHi, varObj) =
        buildVars (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)

      fun buildCons (i, cn, cl, ch, rm) =
        if i >= m then (cn, cl, ch, rm)
        else
          let
            val con = Vector.sub (#linCons v, i)
            val rowMap =
              List.foldl (fn ((col, coeff), acc) =>
                let val next = getOr (acc, col, 0.0) + coeff
                in
                  if Real.== (next, 0.0) then IntMap.remove (acc, col)
                  else IntMap.insert (acc, col, next)
                end) IntMap.empty (#coeffs con)
            val rm' = if IntMap.isEmpty rowMap then rm else IntMap.insert (rm, i, rowMap)
          in
            buildCons (i + 1,
              IntMap.insert (cn, i, #name con),
              IntMap.insert (cl, i, #lower con),
              IntMap.insert (ch, i, #upper con),
              rm')
          end
      val (conNames, conLo, conHi, rows) =
        buildCons (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)
    in
      {name = #name v,
       sense = #sense v,
       objOffset = #objOffset v,
       numVars = n,
       numCons = m,
       varNames = varNames,
       varLo = varLo,
       varHi = varHi,
       varObj = varObj,
       conNames = conNames,
       conLo = conLo,
       conHi = conHi,
       rows = rows}
    end

  fun solve (lp : linear_program) : solution =
    OptLp.solve defaultParams (toOptLpProblem lp)

  fun solveWithParams (params : params) (lp : linear_program) : solution =
    OptLp.solve params (toOptLpProblem lp)

  fun solveWarmStart (params : params) (basisOpt : warm_basis option) (lp : linear_program) : solution =
    OptLp.solveWarmStart params basisOpt (toOptLpProblem lp)

  fun decompose (lp : linear_program) : {blocks : (int vector * int vector * linear_program) list} =
    let
      val {blocks} = OptLp.decompose (toOptLpProblem lp)
      fun wrapBlock (idx, (colsV, rowsV, subProb)) =
        let
          val subLp = fromOptLpProblemNamed (
            #name lp ^ "_block" ^ Int.toString idx,
            fn lj => getOr (#varNames lp, Vector.sub (colsV, lj), "x" ^ Int.toString lj),
            fn li => getOr (#conNames lp, Vector.sub (rowsV, li), "c" ^ Int.toString li),
            subProb)
        in
          (colsV, rowsV, subLp)
        end
      fun mapI (_, []) = []
        | mapI (i, b :: bs) = wrapBlock (i, b) :: mapI (i + 1, bs)
    in
      {blocks = mapI (0, blocks)}
    end

  fun solveDecomposed (params : params) (lp : linear_program) : solution =
    OptLp.solveDecomposed params (toOptLpProblem lp)

  fun toLpString (lp : linear_program) : string =
    OptCodec.formatLp (toOptModel lp)

  fun fromLpString (lim : L.t) (text : string) : linear_program =
    fromOptModel (OptCodec.parseLp lim text)

  fun toMpModelProto (lp : linear_program) : Word8Vector.vector =
    OptProto.encodeMpModel (toOptModel lp)

  fun fromMpModelProto (lim : L.t) (bytes : Word8Vector.vector) : linear_program =
    fromOptModel (OptProto.decodeMpModel lim bytes)

  val encodeParams = OptProto.encodeGlopParams
  val decodeParams = OptProto.decodeGlopParams
  val encodeSolution = OptProto.encodeMpSolution
  val decodeSolution = OptProto.decodeMpSolution
end
