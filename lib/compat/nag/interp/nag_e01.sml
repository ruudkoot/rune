(* NAG Mark 31.1 Chapter E01 interpolation compatibility facade.

   Implements: NAG_E01 *)
structure NagE01 :> NAG_E01 =
struct
  fun pack2d (xs : RealVector.vector, ys : RealVector.vector) : Tensor.f64 =
    let
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n then
          InterpError.fail (InterpError.InvalidInput, "NagE01: xs and ys length mismatch")
        else ()
      val flat = RealVector.tabulate (2 * n, fn k =>
        if k mod 2 = 0 then RealVector.sub (xs, k div 2) else RealVector.sub (ys, k div 2))
    in
      Tensor.fromRealVector ([n, 2], flat)
    end

  fun pack3d (xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector) : Tensor.f64 =
    let
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n orelse RealVector.length zs <> n then
          InterpError.fail (InterpError.InvalidInput, "NagE01: xs, ys, zs length mismatch")
        else ()
      val flat = RealVector.tabulate (3 * n, fn k =>
        let val i = k div 3 val r = k mod 3
        in
          if r = 0 then RealVector.sub (xs, i)
          else if r = 1 then RealVector.sub (ys, i)
          else RealVector.sub (zs, i)
        end)
    in
      Tensor.fromRealVector ([n, 3], flat)
    end

  fun e01ae {nodes} = Interp1d.hermite {nodes = nodes, limits = NONE}
  fun nag_1d_hermite_interp args = e01ae args

  fun e01ba (xs, ys) = Spline.fit Spline.NotAKnotCubic (xs, ys)
  fun nag_1d_spline_interpolant args = e01ba args

  fun e01be (xs, ys) = Spline.fit Spline.MonotonePchip (xs, ys)
  fun nag_1d_monotonic_interpolant args = e01be args

  fun e01bf (s, xs) = RealVector.map (fn x => Spline.eval (s, x)) xs
  fun nag_1d_monotonic_eval args = e01bf args

  fun e01bg (s, xs) = {
    values = RealVector.map (fn x => Spline.eval (s, x)) xs,
    derivs = RealVector.map (fn x => Spline.deriv (s, x)) xs
  }
  fun nag_1d_monotonic_deriv args = e01bg args

  fun e01bh (s, a, b) = Spline.integrate (s, a, b)
  fun nag_1d_monotonic_intg args = e01bh args

  fun e01da {xs, ys, zs} =
    InterpGrid.bicubic {xs = xs, ys = ys, zs = zs, bounds = InterpGrid.BoundsExtrap, limits = NONE}
  fun nag_2d_spline_interpolant args = e01da args

  fun e01sa {xs, ys, fs} =
    InterpScattered.cloughTocher2d {
      points = pack2d (xs, ys),
      values = fs,
      grads = NONE,
      fillValue = NONE,
      limits = NONE
    }
  fun nag_2d_scat_interpolant args = e01sa args

  fun e01sb (s, x, y) = InterpScattered.eval (s, RealVector.fromList [x, y])
  fun nag_2d_scat_eval args = e01sb args

  fun e01sg {xs, ys, fs, nq, nw} =
    InterpScattered.shepard {
      points = pack2d (xs, ys),
      values = fs,
      order = InterpScattered.ShepardQuadratic,
      nq = nq,
      nw = nw,
      limits = NONE
    }
  fun nag_2d_shep_interp args = e01sg args

  fun e01sh (s, x, y) =
    let
      val pt = RealVector.fromList [x, y]
      val v = InterpScattered.eval (s, pt)
      val g = InterpScattered.grad (s, pt)
    in
      {value = v, qx = RealVector.sub (g, 0), qy = RealVector.sub (g, 1)}
    end
  fun nag_2d_shep_eval args = e01sh args

  fun e01tg {xs, ys, zs, fs, nq, nw} =
    InterpScattered.shepard {
      points = pack3d (xs, ys, zs),
      values = fs,
      order = InterpScattered.ShepardQuadratic,
      nq = nq,
      nw = nw,
      limits = NONE
    }
  fun nag_3d_shep_interp args = e01tg args

  fun e01th (s, x, y, z) =
    let
      val pt = RealVector.fromList [x, y, z]
      val v = InterpScattered.eval (s, pt)
      val g = InterpScattered.grad (s, pt)
    in
      {value = v, qx = RealVector.sub (g, 0), qy = RealVector.sub (g, 1), qz = RealVector.sub (g, 2)}
    end
  fun nag_3d_shep_eval args = e01th args

  fun e01zg {points, values, nq, nw} =
    InterpScattered.shepard {
      points = points,
      values = values,
      order = InterpScattered.ShepardQuadratic,
      nq = nq,
      nw = nw,
      limits = NONE
    }
  fun nag_nd_shep_interp args = e01zg args

  fun e01zh (s, pt) =
    {value = InterpScattered.eval (s, pt), grad = InterpScattered.grad (s, pt)}
  fun nag_nd_shep_eval args = e01zh args

  fun e01zm {points, values, kernel, polyDegree, smoothing} =
    InterpScattered.rbf {
      points = points,
      values = values,
      kernel = kernel,
      polyDegree = polyDegree,
      smoothing = smoothing,
      limits = NONE
    }
  fun nag_nd_rbf_interp args = e01zm args
end
