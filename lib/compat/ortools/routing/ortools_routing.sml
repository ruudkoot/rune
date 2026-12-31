(* Shallow vendor-isolated Google OR-Tools v10.0 vehicle routing facade
   delegating 100% of logic to `lib/math/routing` and `lib/math/routing/io`.

   Implements: ORTOOLS_ROUTING *)
structure OrToolsRouting :> ORTOOLS_ROUTING =
struct
  structure E = RoutingError
  structure L = RoutingLimits
  structure I = RoutingIndex
  structure M = RoutingModel
  structure S = RoutingSolver

  type index_manager = I.t
  type transit_callback_id = int
  type search_parameters = S.search_parameters

  type routing_model = {
    model : M.t,
    callbacks : (int * int -> IntInf.int) IntMap.map,
    nextCallbackId : int
  }

  type assignment = {
    index : I.t,
    sol : S.solution,
    nextVar : int vector
  }

  datatype status = datatype S.status
  datatype first_solution_strategy = datatype S.first_solution_strategy
  datatype local_search_metaheuristic = datatype S.metaheuristic
  datatype pickup_and_delivery_policy = datatype M.pd_policy

  val createIndexManager = I.create
  val createIndexManagerWithDepots = I.createWithDepots
  val nodeToIndex = I.nodeToIndex
  val indexToNode = I.indexToNode
  val startOfVehicle = I.startOfVehicle
  val endOfVehicle = I.endOfVehicle

  fun createModel (mgr : index_manager) : routing_model = {
    model = M.empty mgr,
    callbacks = IntMap.empty,
    nextCallbackId = 0
  }

  fun lookupCallback (m : routing_model, id : transit_callback_id) : int * int -> IntInf.int =
    case IntMap.find (#callbacks m, id) of
      SOME f => f
    | NONE => E.fail (E.InvalidModel, "unknown transit callback id " ^ Int.toString id)

  fun withModel (m : routing_model, m' : M.t) : routing_model = {
    model = m',
    callbacks = #callbacks m,
    nextCallbackId = #nextCallbackId m
  }

  fun registerTransitCallback (f : int * int -> IntInf.int) (m : routing_model)
      : transit_callback_id * routing_model =
    let val id = #nextCallbackId m
    in
      (id, {
        model = #model m,
        callbacks = IntMap.insert (#callbacks m, id, f),
        nextCallbackId = id + 1
      })
    end

  fun registerUnaryTransitCallback (f : int -> IntInf.int) (m : routing_model)
      : transit_callback_id * routing_model =
    registerTransitCallback (fn (fromIdx, _) => f fromIdx) m

  fun setArcCostEvaluatorOfAllVehicles cb m =
    withModel (m, M.setArcCostEvaluatorOfAllVehicles (lookupCallback (m, cb)) (#model m))

  fun setArcCostEvaluatorOfVehicle (cb, v) m =
    withModel (m, M.setArcCostEvaluatorOfVehicle (v, lookupCallback (m, cb)) (#model m))

  fun setFixedCostOfAllVehicles cost m =
    withModel (m, M.setFixedCostOfAllVehicles cost (#model m))

  fun setFixedCostOfVehicle (cost, v) m =
    withModel (m, M.setVehicleFixedCost (v, cost) (#model m))

  fun addDimension {callback, slackMax, capacity, fixStartCumulToZero, name} m =
    withModel (m, M.addDimension {
      name = name,
      transit = lookupCallback (m, callback),
      slackMax = slackMax,
      capacity = capacity,
      fixStartCumulToZero = fixStartCumulToZero
    } (#model m))

  fun addDimensionWithVehicleCapacity {callback, slackMax, capacities, fixStartCumulToZero, name} m =
    withModel (m, M.addDimensionWithVehicleCapacity {
      name = name,
      transit = lookupCallback (m, callback),
      slackMax = slackMax,
      capacities = capacities,
      fixStartCumulToZero = fixStartCumulToZero
    } (#model m))

  fun setCumulRange (dimName, idx, lo, hi) m =
    withModel (m, M.setCumulRange (dimName, idx, lo, hi) (#model m))

  fun setCumulSoftLowerBound (dimName, idx, bound, coeff) m =
    withModel (m, M.setCumulSoftLowerBound (dimName, idx, bound, coeff) (#model m))

  fun setCumulSoftUpperBound (dimName, idx, bound, coeff) m =
    withModel (m, M.setCumulSoftUpperBound (dimName, idx, bound, coeff) (#model m))

  fun setSpanUpperBoundForVehicle (dimName, ub, v) m =
    withModel (m, M.setSpanUpperBoundForVehicle (dimName, v, ub) (#model m))

  fun setSpanCostCoefficientForVehicle (dimName, coeff, v) m =
    withModel (m, M.setSpanCostCoefficientForVehicle (dimName, v, coeff) (#model m))

  fun setSpanCostCoefficientForAllVehicles (dimName, coeff) m =
    withModel (m, M.setSpanCostCoefficientForAllVehicles (dimName, coeff) (#model m))

  fun setGlobalSpanCostCoefficient (dimName, coeff) m =
    withModel (m, M.setGlobalSpanCostCoefficient (dimName, coeff) (#model m))

  fun setBreakIntervalsOfVehicle (dimName, brks, v) m =
    withModel (m, M.setBreaksOfVehicle (dimName, v, brks) (#model m))

  fun addPickupAndDelivery (p, d) m =
    withModel (m, M.addPickupAndDelivery {pickup = p, delivery = d, policy = M.PdNoOrder} (#model m))

  fun setPickupAndDeliveryPolicyOfAllVehicles pol m =
    withModel (m, M.setPickupAndDeliveryPolicyOfAllVehicles pol (#model m))

  fun addDisjunction spec m =
    withModel (m, M.addDisjunction spec (#model m))

  fun setAllowedVehiclesForIndex (vehicles, idx) m =
    withModel (m, M.setAllowedVehiclesForIndex (idx, vehicles) (#model m))

  fun underlyingModel (m : routing_model) : M.t = #model m

  fun defaultRoutingSearchParameters () : search_parameters = S.defaultParameters

  fun buildAssignment (idx : I.t, sol : S.solution) : assignment =
    let
      val ni = I.numIndices idx
      val nextArr = Array.tabulate (ni, fn i => i)
      val routes = #routes sol
      val nv = I.numVehicles idx
      fun fillV v =
        if v >= nv then ()
        else
          let
            val s = I.startOfVehicle (idx, v)
            val e = I.endOfVehicle (idx, v)
            val vis = Vector.sub (routes, v)
            fun link (prev, []) = Array.update (nextArr, prev, e)
              | link (prev, u :: us) = (Array.update (nextArr, prev, u); link (u, us))
          in
            link (s, vis);
            fillV (v + 1)
          end
      val () = fillV 0
    in
      {index = idx, sol = sol, nextVar = Array.vector nextArr}
    end

  fun solveWithParameters (params : search_parameters) (m : routing_model) : assignment =
    let
      val sol = S.solve params (#model m)
    in
      buildAssignment (M.index (#model m), sol)
    end

  fun solveFromRoutesWithParameters (params : search_parameters) (m : routing_model, initRoutes : int list vector)
      : assignment =
    let
      val sol = S.solveFromRoutes params (#model m, initRoutes)
    in
      buildAssignment (M.index (#model m), sol)
    end

  val encodeSearchParameters = RoutingProto.encodeSearchParameters
  fun decodeSearchParameters bytes = RoutingProto.decodeSearchParameters L.default bytes

  fun status (a : assignment) = #status (#sol a)
  fun objectiveValue (a : assignment) = #totalCost (#sol a)

  fun isEnd (a : assignment, idx : int) = I.isEnd (#index a, idx)

  fun nextVarValue (a : assignment, idx : int) : int =
    let val _ = I.indexToNode (#index a, idx)
    in Vector.sub (#nextVar a, idx) end

  fun routes (a : assignment) = #routes (#sol a)

  fun routeNodes (a : assignment, v : int) : int list =
    let
      val idx = #index a
      val s = I.startOfVehicle (idx, v)
      val e = I.endOfVehicle (idx, v)
      val vis = Vector.sub (#routes (#sol a), v)
    in
      I.indexToNode (idx, s)
      :: (List.map (fn i => I.indexToNode (idx, i)) vis @ [I.indexToNode (idx, e)])
    end

  fun unperformed (a : assignment) = #unperformed (#sol a)
  fun underlyingSolution (a : assignment) = #sol a
end
