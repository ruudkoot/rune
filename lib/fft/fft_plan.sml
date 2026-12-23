(* Reusable immutable 1-D FFT plans, prime/smooth length helpers, and
   zero-allocation in-place / out-of-place execution over unboxed arrays and
   mutable tensors.

   Implements: FFT_PLAN *)
structure FftPlan :> FFT_PLAN =
struct
  structure K = FftKernels

  datatype norm = datatype K.norm
  datatype algorithm = datatype K.algorithm

  type plan_info = K.plan_info
  type c128_plan = K.c128_plan
  type rfft_plan = K.rfft_plan
  type c128_scratch = K.c128_scratch

  val factorize = K.factorize
  val nextFastLen = K.nextFastLen
  val nextFastLen7 = K.nextFastLen7
  val prevFastLen = K.prevFastLen

  fun planC128 (n : int) : c128_plan =
    K.planC128WithLimits FftError.defaultLimits n

  val planC128WithLimits = K.planC128WithLimits

  fun planRfft (n : int) : rfft_plan =
    K.planRfftWithLimits FftError.defaultLimits n

  val planRfftWithLimits = K.planRfftWithLimits

  val c128Info = K.c128Info
  val rfftInfo = K.rfftInfo
  val allocScratch = K.allocScratch
  val allocRfftScratch = K.allocRfftScratch
  val execC128InPlace = K.execC128InPlace
  val execC128SplitInPlace = K.execC128SplitInPlace
  val execRfftInto = K.execRfftInto
  val execIrfftInto = K.execIrfftInto

  fun execMutC128 (pl : c128_plan)
                  (opts as {forward : bool, norm : norm})
                  (m : TensorDtype.complex128 Tensor.Mut.t) : unit =
    let
      val shp = Tensor.Mut.shape m
      val rk = List.length shp
      val n = #length (K.c128Info pl)
    in
      if rk = 0 then
        FftError.fail (FftError.InvalidShape, "FftPlan.execMutC128",
          "cannot transform a 0-D scalar tensor")
      else
        let
          val lastDim = List.last shp
        in
          if lastDim <> n then
            FftError.fail (FftError.ShapeMismatch, "FftPlan.execMutC128",
              "last axis length " ^ Int.toString lastDim
              ^ " does not match plan length " ^ Int.toString n)
          else if Tensor.Mut.size m = 0 then ()
          else
            let
              val sc = K.allocScratch pl
              val buf = RealArray.array (2 * n, 0.0)
              val outerDims = Vector.fromList (List.take (shp, rk - 1))
              val outerRank = Vector.length outerDims
              val coords = Array.array (rk, 0)
              fun runFiber () =
                let
                  fun load k =
                    if k >= n then ()
                    else
                      let
                        val () = Array.update (coords, rk - 1, k)
                        val coordList = Array.foldr (op ::) [] coords
                        val {re, im} = Tensor.Mut.get (m, coordList)
                      in
                        RealArray.update (buf, 2 * k, re);
                        RealArray.update (buf, 2 * k + 1, im);
                        load (k + 1)
                      end
                  val () = load 0
                  val () = K.execC128InPlace (pl, sc) opts buf
                  fun store k =
                    if k >= n then ()
                    else
                      let
                        val () = Array.update (coords, rk - 1, k)
                        val coordList = Array.foldr (op ::) [] coords
                      in
                        Tensor.Mut.set (m, coordList, {
                          re = RealArray.sub (buf, 2 * k),
                          im = RealArray.sub (buf, 2 * k + 1)
                        });
                        store (k + 1)
                      end
                in
                  store 0
                end
              fun iterAxes ax =
                if ax >= outerRank then runFiber ()
                else
                  let
                    val d = Vector.sub (outerDims, ax)
                    fun loop i =
                      if i >= d then ()
                      else (Array.update (coords, ax, i); iterAxes (ax + 1); loop (i + 1))
                  in
                    loop 0
                  end
            in
              iterAxes 0
            end
        end
    end
end
