(* Immutable exact-`IntInf.int` vehicle routing model builder and inspector.

   Implements: ROUTING_MODEL *)
structure RoutingModel :> ROUTING_MODEL =
struct
  structure E = RoutingError
  structure L = RoutingLimits
  structure I = RoutingIndex

  val z0 : IntInf.int = IntInf.fromInt 0

  datatype pd_policy =
      PdNoOrder
    | PdLifo
    | PdFifo

  type break_interval = {
    name : string,
    startMin : IntInf.int,
    startMax : IntInf.int,
    duration : IntInf.int,
    isOptional : bool
  }

  type pickup_delivery = {
    pickup : int,
    delivery : int,
    policy : pd_policy
  }

  type disjunction = {
    indices : int list,
    penalty : IntInf.int option,
    maxCardinality : int
  }

  type dimension_view = {
    name : string,
    transits : (int * int -> IntInf.int) vector,
    vehicleCapacities : IntInf.int vector,
    slackMax : IntInf.int,
    fixStartCumulToZero : bool,
    cumulWindows : (IntInf.int * IntInf.int) vector,
    slackWindows : (IntInf.int * IntInf.int) vector,
    softLowerBounds : (IntInf.int * IntInf.int) option vector,
    softUpperBounds : (IntInf.int * IntInf.int) option vector,
    piecewiseCosts : PiecewiseLinear.t option vector,
    spanUpperBounds : IntInf.int option vector,
    spanCostCoeffs : IntInf.int vector,
    globalSpanCostCoeff : IntInf.int,
    breaks : break_interval list vector
  }

  type model_view = {
    name : string,
    index : I.t,
    limits : L.t,
    arcEvaluators : (int * int -> IntInf.int) vector,
    firstSolutionEvaluator : (int * int -> IntInf.int) option,
    coordinates : (real * real) vector option,
    vehicleFixedCosts : IntInf.int vector,
    dimensions : dimension_view vector,
    pickupDeliveries : pickup_delivery vector,
    vehiclePdPolicies : pd_policy vector,
    disjunctions : disjunction vector,
    allowedVehicles : int list option vector
  }

  type summary = {
    name : string,
    numNodes : int,
    numVehicles : int,
    numIndices : int,
    numVisits : int,
    numDimensions : int,
    numPickupDeliveries : int,
    numDisjunctions : int,
    hasBreaks : bool
  }

  type t = {
    name : string,
    index : I.t,
    limits : L.t,
    arcEvaluators : (int * int -> IntInf.int) vector,
    firstSolutionEvaluator : (int * int -> IntInf.int) option,
    coordinates : (real * real) vector option,
    vehicleFixedCosts : IntInf.int vector,
    dimensions : dimension_view list,
    pickupDeliveriesRev : pickup_delivery list,
    vehiclePdPolicies : pd_policy vector,
    disjunctionsRev : disjunction list,
    numDisjunctions : int,
    allowedVehicles : int list option vector
  }

  fun vecUpdate (v : 'a vector, idx : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn i => if i = idx then x else Vector.sub (v, i))

  fun checkVehicle (idx : I.t, v : int) : unit =
    if v < 0 orelse v >= I.numVehicles idx then
      E.fail (E.InvalidVehicle, "vehicle " ^ Int.toString v ^ " out of range")
    else ()

  fun checkIndex (idx : I.t, i : int) : unit =
    if i < 0 orelse i >= I.numIndices idx then
      E.fail (E.InvalidNode, "index " ^ Int.toString i ^ " out of range")
    else ()

  fun checkVisit (idx : I.t, i : int) : unit =
    if not (I.isVisit (idx, i)) then
      E.fail (E.InvalidNode, "index " ^ Int.toString i ^ " is a vehicle start or end, not a visit")
    else ()

  fun checkLimits (lim : L.t, idx : I.t, numDims : int, numDisj : int) : unit =
    let
      val () = L.validate lim
    in
      if I.numNodes idx > #maxNodes lim then
        E.fail (E.LimitExceeded, "model numNodes exceeds maxNodes")
      else if I.numVehicles idx > #maxVehicles lim then
        E.fail (E.LimitExceeded, "model numVehicles exceeds maxVehicles")
      else if numDims > #maxDimensions lim then
        E.fail (E.LimitExceeded, "model numDimensions exceeds maxDimensions")
      else if numDisj > #maxDisjunctions lim then
        E.fail (E.LimitExceeded, "model numDisjunctions exceeds maxDisjunctions")
      else ()
    end

  fun zeroTransit (_ : int * int) : IntInf.int = z0

  fun emptyWithLimits (lim : L.t) (idx : I.t) : t =
    let
      val () = checkLimits (lim, idx, 0, 0)
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
    in
      {
        name = "routing",
        index = idx,
        limits = lim,
        arcEvaluators = Vector.tabulate (nv, fn _ => zeroTransit),
        firstSolutionEvaluator = NONE,
        coordinates = NONE,
        vehicleFixedCosts = Vector.tabulate (nv, fn _ => z0),
        dimensions = [],
        pickupDeliveriesRev = [],
        vehiclePdPolicies = Vector.tabulate (nv, fn _ => PdNoOrder),
        disjunctionsRev = [],
        numDisjunctions = 0,
        allowedVehicles = Vector.tabulate (ni, fn _ => NONE)
      }
    end

  fun empty (idx : I.t) : t = emptyWithLimits L.default idx

  fun withName (name : string, m : t) : t =
    {
      name = name,
      index = #index m,
      limits = #limits m,
      arcEvaluators = #arcEvaluators m,
      firstSolutionEvaluator = #firstSolutionEvaluator m,
      coordinates = #coordinates m,
      vehicleFixedCosts = #vehicleFixedCosts m,
      dimensions = #dimensions m,
      pickupDeliveriesRev = #pickupDeliveriesRev m,
      vehiclePdPolicies = #vehiclePdPolicies m,
      disjunctionsRev = #disjunctionsRev m,
      numDisjunctions = #numDisjunctions m,
      allowedVehicles = #allowedVehicles m
    }

  fun withLimits (lim : L.t, m : t) : t =
    let
      val () = checkLimits (lim, #index m, List.length (#dimensions m), #numDisjunctions m)
    in
      {
        name = #name m,
        index = #index m,
        limits = lim,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setArcCostEvaluatorOfAllVehicles (f : int * int -> IntInf.int) (m : t) : t =
    let val nv = I.numVehicles (#index m)
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = Vector.tabulate (nv, fn _ => f),
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setArcCostEvaluatorOfVehicle (v : int, f : int * int -> IntInf.int) (m : t) : t =
    let val () = checkVehicle (#index m, v)
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = vecUpdate (#arcEvaluators m, v, f),
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setFirstSolutionEvaluator (f : int * int -> IntInf.int) (m : t) : t =
    {
      name = #name m,
      index = #index m,
      limits = #limits m,
      arcEvaluators = #arcEvaluators m,
      firstSolutionEvaluator = SOME f,
      coordinates = #coordinates m,
      vehicleFixedCosts = #vehicleFixedCosts m,
      dimensions = #dimensions m,
      pickupDeliveriesRev = #pickupDeliveriesRev m,
      vehiclePdPolicies = #vehiclePdPolicies m,
      disjunctionsRev = #disjunctionsRev m,
      numDisjunctions = #numDisjunctions m,
      allowedVehicles = #allowedVehicles m
    }

  fun setCoordinates (coords : (real * real) vector) (m : t) : t =
    let
      val nn = I.numNodes (#index m)
      val () =
        if Vector.length coords <> nn then
          E.fail (E.InvalidModel, "coordinates length must equal numNodes")
        else ()
      val () =
        Vector.app (fn (x, y) =>
          if not (Real.isFinite x) orelse not (Real.isFinite y) then
            E.fail (E.InvalidModel, "coordinates must be finite real numbers")
          else ()) coords
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = SOME coords,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setVehicleFixedCost (v : int, cost : IntInf.int) (m : t) : t =
    let val () = checkVehicle (#index m, v)
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = vecUpdate (#vehicleFixedCosts m, v, cost),
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setFixedCostOfAllVehicles (cost : IntInf.int) (m : t) : t =
    let val nv = I.numVehicles (#index m)
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = Vector.tabulate (nv, fn _ => cost),
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun addDimensionWithVehicleTransits
        ({name, transits, slackMax, capacities, fixStartCumulToZero} : {
          name : string,
          transits : (int * int -> IntInf.int) vector,
          slackMax : IntInf.int,
          capacities : IntInf.int vector,
          fixStartCumulToZero : bool
        }) (m : t) : t =
    let
      val idx = #index m
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val newCount = List.length (#dimensions m) + 1
      val () = checkLimits (#limits m, idx, newCount, #numDisjunctions m)
      val () =
        if name = "" then
          E.fail (E.InvalidDimension, "dimension name must be non-empty")
        else if List.exists (fn d => #name d = name) (#dimensions m) then
          E.fail (E.InvalidDimension, "duplicate dimension name '" ^ name ^ "'")
        else if Vector.length transits <> nv then
          E.fail (E.InvalidDimension, "transits vector length must equal numVehicles")
        else if Vector.length capacities <> nv then
          E.fail (E.InvalidDimension, "capacities vector length must equal numVehicles")
        else if IntInf.< (slackMax, z0) then
          E.fail (E.InvalidDimension, "slackMax must be non-negative")
        else ()
      val maxCap =
        Vector.foldl (fn (c, acc) =>
          if IntInf.< (c, z0) then
            E.fail (E.InvalidDimension, "vehicle capacity must be non-negative")
          else if IntInf.> (c, acc) then c else acc) z0 capacities
      val cumulWin =
        Vector.tabulate (ni, fn i =>
          case I.startVehicle (idx, i) of
            SOME v =>
              if fixStartCumulToZero then (z0, z0)
              else (z0, Vector.sub (capacities, v))
          | NONE =>
              (case I.endVehicle (idx, i) of
                 SOME v => (z0, Vector.sub (capacities, v))
               | NONE => (z0, maxCap)))
      val dim : dimension_view = {
        name = name,
        transits = transits,
        vehicleCapacities = capacities,
        slackMax = slackMax,
        fixStartCumulToZero = fixStartCumulToZero,
        cumulWindows = cumulWin,
        slackWindows = Vector.tabulate (ni, fn _ => (z0, slackMax)),
        softLowerBounds = Vector.tabulate (ni, fn _ => NONE),
        softUpperBounds = Vector.tabulate (ni, fn _ => NONE),
        piecewiseCosts = Vector.tabulate (ni, fn _ => NONE),
        spanUpperBounds = Vector.tabulate (nv, fn _ => NONE),
        spanCostCoeffs = Vector.tabulate (nv, fn _ => z0),
        globalSpanCostCoeff = z0,
        breaks = Vector.tabulate (nv, fn _ => [])
      }
    in
      {
        name = #name m,
        index = idx,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m @ [dim],
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun addDimensionWithVehicleCapacity
        {name, transit, slackMax, capacities, fixStartCumulToZero} (m : t) : t =
    let val nv = I.numVehicles (#index m)
    in
      addDimensionWithVehicleTransits {
        name = name,
        transits = Vector.tabulate (nv, fn _ => transit),
        slackMax = slackMax,
        capacities = capacities,
        fixStartCumulToZero = fixStartCumulToZero
      } m
    end

  fun addDimension {name, transit, slackMax, capacity, fixStartCumulToZero} (m : t) : t =
    let val nv = I.numVehicles (#index m)
    in
      addDimensionWithVehicleTransits {
        name = name,
        transits = Vector.tabulate (nv, fn _ => transit),
        slackMax = slackMax,
        capacities = Vector.tabulate (nv, fn _ => capacity),
        fixStartCumulToZero = fixStartCumulToZero
      } m
    end

  fun updateDimension (dimName : string, f : dimension_view -> dimension_view) (m : t) : t =
    let
      fun loop [] = E.fail (E.InvalidDimension, "unknown dimension '" ^ dimName ^ "'")
        | loop (d :: rest) =
            if #name d = dimName then f d :: rest
            else d :: loop rest
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = loop (#dimensions m),
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setCumulRange (dimName : string, i : int, lo : IntInf.int, hi : IntInf.int) (m : t) : t =
    let
      val () = checkIndex (#index m, i)
      val () =
        if IntInf.> (lo, hi) then
          E.fail (E.InvalidDimension, "cumul range lower bound exceeds upper bound")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = vecUpdate (#cumulWindows d, i, (lo, hi)),
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setSlackRange (dimName : string, i : int, lo : IntInf.int, hi : IntInf.int) (m : t) : t =
    let
      val () = checkIndex (#index m, i)
      val () =
        if IntInf.< (lo, z0) orelse IntInf.> (lo, hi) then
          E.fail (E.InvalidDimension, "slack range must satisfy 0 <= lo <= hi")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = vecUpdate (#slackWindows d, i, (lo, hi)),
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setCumulSoftLowerBound (dimName : string, i : int, bound : IntInf.int, coeff : IntInf.int) (m : t) : t =
    let
      val () = checkIndex (#index m, i)
      val () =
        if IntInf.< (coeff, z0) then
          E.fail (E.InvalidDimension, "soft lower bound coefficient must be non-negative")
        else ()
      val entry = if coeff = z0 then NONE else SOME (bound, coeff)
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = vecUpdate (#softLowerBounds d, i, entry),
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setCumulSoftUpperBound (dimName : string, i : int, bound : IntInf.int, coeff : IntInf.int) (m : t) : t =
    let
      val () = checkIndex (#index m, i)
      val () =
        if IntInf.< (coeff, z0) then
          E.fail (E.InvalidDimension, "soft upper bound coefficient must be non-negative")
        else ()
      val entry = if coeff = z0 then NONE else SOME (bound, coeff)
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = vecUpdate (#softUpperBounds d, i, entry),
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setCumulPiecewiseCost (dimName : string, i : int, pwl : PiecewiseLinear.t) (m : t) : t =
    let
      val () = checkIndex (#index m, i)
      val () =
        if not (PiecewiseLinear.isConvex pwl) then
          E.fail (E.InvalidDimension, "piecewise-linear cumul cost must be convex")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = vecUpdate (#piecewiseCosts d, i, SOME pwl),
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setSpanUpperBoundForVehicle (dimName : string, v : int, ub : IntInf.int) (m : t) : t =
    let
      val () = checkVehicle (#index m, v)
      val () =
        if IntInf.< (ub, z0) then
          E.fail (E.InvalidDimension, "span upper bound must be non-negative")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = vecUpdate (#spanUpperBounds d, v, SOME ub),
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setSpanCostCoefficientForVehicle (dimName : string, v : int, coeff : IntInf.int) (m : t) : t =
    let
      val () = checkVehicle (#index m, v)
      val () =
        if IntInf.< (coeff, z0) then
          E.fail (E.InvalidDimension, "span cost coefficient must be non-negative")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = vecUpdate (#spanCostCoeffs d, v, coeff),
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setSpanCostCoefficientForAllVehicles (dimName : string, coeff : IntInf.int) (m : t) : t =
    let
      val nv = I.numVehicles (#index m)
      val () =
        if IntInf.< (coeff, z0) then
          E.fail (E.InvalidDimension, "span cost coefficient must be non-negative")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = Vector.tabulate (nv, fn _ => coeff),
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = #breaks d
      }) m
    end

  fun setGlobalSpanCostCoefficient (dimName : string, coeff : IntInf.int) (m : t) : t =
    let
      val () =
        if IntInf.< (coeff, z0) then
          E.fail (E.InvalidDimension, "global span cost coefficient must be non-negative")
        else ()
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = coeff,
        breaks = #breaks d
      }) m
    end

  fun setBreaksOfVehicle (dimName : string, v : int, brks : break_interval list) (m : t) : t =
    let
      val () = checkVehicle (#index m, v)
      val () =
        List.app (fn (b : break_interval) =>
          if IntInf.> (#startMin b, #startMax b) then
            E.fail (E.InvalidDimension, "break '" ^ #name b ^ "' has startMin > startMax")
          else if IntInf.< (#duration b, z0) then
            E.fail (E.InvalidDimension, "break '" ^ #name b ^ "' has negative duration")
          else ()) brks
    in
      updateDimension (dimName, fn d => {
        name = #name d,
        transits = #transits d,
        vehicleCapacities = #vehicleCapacities d,
        slackMax = #slackMax d,
        fixStartCumulToZero = #fixStartCumulToZero d,
        cumulWindows = #cumulWindows d,
        slackWindows = #slackWindows d,
        softLowerBounds = #softLowerBounds d,
        softUpperBounds = #softUpperBounds d,
        piecewiseCosts = #piecewiseCosts d,
        spanUpperBounds = #spanUpperBounds d,
        spanCostCoeffs = #spanCostCoeffs d,
        globalSpanCostCoeff = #globalSpanCostCoeff d,
        breaks = vecUpdate (#breaks d, v, brks)
      }) m
    end

  fun addPickupAndDelivery (req as {pickup, delivery, policy = _} : pickup_delivery) (m : t) : t =
    let
      val () = checkVisit (#index m, pickup)
      val () = checkVisit (#index m, delivery)
      val () =
        if pickup = delivery then
          E.fail (E.InvalidModel, "pickup and delivery indices must be distinct")
        else ()
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = req :: #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setPickupAndDeliveryPolicyOfAllVehicles (policy : pd_policy) (m : t) : t =
    let val nv = I.numVehicles (#index m)
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = Vector.tabulate (nv, fn _ => policy),
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setPickupAndDeliveryPolicyOfVehicle (v : int, policy : pd_policy) (m : t) : t =
    let val () = checkVehicle (#index m, v)
    in
      {
        name = #name m,
        index = #index m,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = vecUpdate (#vehiclePdPolicies m, v, policy),
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun addDisjunction ({indices, penalty, maxCardinality} : disjunction) (m : t) : t =
    let
      val idx = #index m
      val newCount = #numDisjunctions m + 1
      val () = checkLimits (#limits m, idx, List.length (#dimensions m), newCount)
      val () =
        if List.null indices then
          E.fail (E.InvalidModel, "disjunction indices must be non-empty")
        else if maxCardinality <= 0 then
          E.fail (E.InvalidModel, "disjunction maxCardinality must be positive")
        else ()
      val () =
        case penalty of
          NONE => ()
        | SOME p =>
            if IntInf.< (p, z0) then
              E.fail (E.InvalidModel, "disjunction penalty must be non-negative")
            else ()
      val deduped = ListSort.sortUnique Int.compare indices
      val () = List.app (fn i => checkVisit (idx, i)) deduped
      val disj : disjunction = {
        indices = deduped,
        penalty = penalty,
        maxCardinality = Int.min (maxCardinality, List.length deduped)
      }
    in
      {
        name = #name m,
        index = idx,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = disj :: #disjunctionsRev m,
        numDisjunctions = newCount,
        allowedVehicles = #allowedVehicles m
      }
    end

  fun setAllowedVehiclesForIndex (i : int, vehicles : int list) (m : t) : t =
    let
      val idx = #index m
      val () = checkVisit (idx, i)
      val () =
        if List.null vehicles then
          E.fail (E.InvalidVehicle, "allowed vehicle list must be non-empty")
        else ()
      val sorted = ListSort.sortUnique Int.compare vehicles
      val () = List.app (fn v => checkVehicle (idx, v)) sorted
    in
      {
        name = #name m,
        index = idx,
        limits = #limits m,
        arcEvaluators = #arcEvaluators m,
        firstSolutionEvaluator = #firstSolutionEvaluator m,
        coordinates = #coordinates m,
        vehicleFixedCosts = #vehicleFixedCosts m,
        dimensions = #dimensions m,
        pickupDeliveriesRev = #pickupDeliveriesRev m,
        vehiclePdPolicies = #vehiclePdPolicies m,
        disjunctionsRev = #disjunctionsRev m,
        numDisjunctions = #numDisjunctions m,
        allowedVehicles = vecUpdate (#allowedVehicles m, i, SOME sorted)
      }
    end

  fun index (m : t) : I.t = #index m

  fun arcCost (m : t, v : int, fromIdx : int, toIdx : int) : IntInf.int =
    let
      val idx = #index m
      val () = checkVehicle (idx, v)
      val () = checkIndex (idx, fromIdx)
      val () = checkIndex (idx, toIdx)
    in
      Vector.sub (#arcEvaluators m, v) (fromIdx, toIdx)
    end

  fun inspect (m : t) : model_view = {
    name = #name m,
    index = #index m,
    limits = #limits m,
    arcEvaluators = #arcEvaluators m,
    firstSolutionEvaluator = #firstSolutionEvaluator m,
    coordinates = #coordinates m,
    vehicleFixedCosts = #vehicleFixedCosts m,
    dimensions = Vector.fromList (#dimensions m),
    pickupDeliveries = Vector.fromList (List.rev (#pickupDeliveriesRev m)),
    vehiclePdPolicies = #vehiclePdPolicies m,
    disjunctions = Vector.fromList (List.rev (#disjunctionsRev m)),
    allowedVehicles = #allowedVehicles m
  }

  fun summary (m : t) : summary =
    let
      val idx = #index m
      val hasBrk =
        List.exists (fn (d : dimension_view) =>
          Vector.exists (fn bs => not (List.null bs)) (#breaks d)) (#dimensions m)
    in
      {
        name = #name m,
        numNodes = I.numNodes idx,
        numVehicles = I.numVehicles idx,
        numIndices = I.numIndices idx,
        numVisits = Vector.length (I.visitIndices idx),
        numDimensions = List.length (#dimensions m),
        numPickupDeliveries = List.length (#pickupDeliveriesRev m),
        numDisjunctions = #numDisjunctions m,
        hasBreaks = hasBrk
      }
    end
end
