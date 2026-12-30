(* Modular curves `X_0(N)` and modular polynomials (classical, Atkin, and
   canonical) computed from exact `q`-expansions of `j(tau)` and Dedekind
   eta-quotients, Atkin-Lehner involutions, `j`-maps, and moduli-point
   interpretation (Magma V2.30 H140-H141).

   Area: Mathematics

   Equivalents: Magma V2.30 H140-H141 `ClassicalModularPolynomial`,
   `AtkinModularPolynomial`, `CanonicalModularPolynomial`, `ModularCurve`,
   `SmallModularCurve`, `AtkinLehnerInvolution`, `jInvariant`,
   `ModuliPoints`, `IsogenyFromKernel`; PARI/GP `polmodular`. *)
signature MOD_CURVE =
sig
  (* ---- Types ---- *)

  (* Family of modular polynomial `Phi_N(X, Y)`. *)
  datatype poly_kind =
      Classical  (* Classical symmetric `j`-invariant modular polynomial `Phi_N(j(tau), j(N*tau)) = 0`. *)
    | Atkin      (* Fricke-invariant Atkin modular polynomial relating `f_N^*(tau)` and `j(tau)`. *)
    | Canonical  (* Canonical Dedekind eta-quotient modular polynomial relating `f_N(tau)` and `j(tau)`. *)

  (* Exact bivariate integer modular polynomial `Phi_N(X, Y)` in variables `["X", "Y"]`. *)
  type modular_poly = {
    level : int,                     (* Modular level `N >= 2`. *)
    kind : poly_kind,                (* Classical, Atkin, or Canonical family. *)
    poly : IntInf.int MPoly.mpoly, (* Exact bivariate polynomial over `Z`. *)
    degX : int,                      (* Degree in `X`. *)
    degY : int                       (* Degree in `Y`. *)
  }

  (* Explicit geometric model of the modular curve `X_0(N)`. *)
  datatype curve_model =
      GenusZero of {
        jNum : IntPoly.t,           (* Numerator `P(t)` of the Hauptmodul map `j(t) = P(t) / Q(t)`. *)
        jDen : IntPoly.t,           (* Denominator `Q(t)` of the Hauptmodul map `j(t)`. *)
        frickeConst : IntInf.int    (* Fricke involution constant `c_N` with `w_N(t) = c_N / t`. *)
      }
    | EllipticModel of {
        weierstrass : Rational.t Ell.weierstrass, (* Minimal Weierstrass model of `X_0(N)` (`g = 1`). *)
        label : string                            (* Cremona label such as `"11a1"`. *)
      }
    | HyperellipticModel of {
        curve : Rational.t Hyperell.curve,        (* Minimal hyperelliptic model `y^2 + h(x)*y = p(x)` (`g = 2`). *)
        label : string                            (* Descriptive label such as `"X0(23)"`. *)
      }
    | GeneralModel of {
        genus : int,                              (* Arithmetic genus `g >= 3`. *)
        level : int                               (* Modular level `N`. *)
      }

  (* Modular curve `X_0(N)` with topological invariants and explicit model. *)
  type x0_curve = {
    level : int,        (* Level `N >= 1`. *)
    genus : int,        (* Exact genus `g(X_0(N))`. *)
    index : IntInf.int, (* Dedekind index `psi(N) = [SL_2(Z) : Gamma_0(N)]`. *)
    cusps : int,        (* Exact number of cusps `nu_inf(N)`. *)
    nu2 : int,          (* Number of elliptic points of order 2. *)
    nu3 : int,          (* Number of elliptic points of order 3. *)
    model : curve_model (* Explicit geometric model for `X_0(N)`. *)
  }

  (* Pure external LMFDB lookup hook supplying explicit `x0_curve` models by level `N`. *)
  type lmfdb_hook = int -> x0_curve option

  (* ---- q-expansions and modular polynomials ---- *)

  (* `jSeries numTerms` computes the exact `q`-expansion `j(q) = q^(-1) + 744 + 196884*q + ...` to `numTerms` significant terms.

     Raises: `MathError.Error` with `Domain` if `numTerms < 1`. *)
  val jSeries : int -> IntInf.int PowerSeries.ser

  (* `etaQuotient (exponents, numTerms)` computes `prod_k (prod_{n>=1} (1 - q^{k*n}))^{e_k}` to `numTerms` terms (omitting fractional `q`-shift).

     Raises: `MathError.Error` with `Domain` if any `k < 1` or `numTerms < 1`. *)
  val etaQuotient : (int * int) list * int -> IntInf.int PowerSeries.ser

  (* `modularPoly (kind, level)` computes the exact modular polynomial `Phi_level(X, Y)` of family `kind` from `q`-expansions.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `level < 2` or unsupported for `kind`.

     Equivalents: Magma V2.30 H140 `ClassicalModularPolynomial`, `AtkinModularPolynomial`, `CanonicalModularPolynomial`; PARI/GP `polmodular`. *)
  val modularPoly : poly_kind * int -> modular_poly

  (* `evalModularPolyCtx ctx (mp, xVal, yVal)` evaluates `mp` at `(xVal, yVal)` over any `RingCtx.ring_ctx`. *)
  val evalModularPolyCtx : 'a RingCtx.ring_ctx -> modular_poly * 'a * 'a -> 'a

  (* `evalModularPolyQ (mp, xVal, yVal)` evaluates `mp` at rational point `(xVal, yVal)`. *)
  val evalModularPolyQ : modular_poly * Rational.t * Rational.t -> Rational.t

  (* `specializeX (mp, xVal)` returns the univariate polynomial `Phi_N(xVal, Y) in Q[Y]`. *)
  val specializeX : modular_poly * Rational.t -> RatPoly.t

  (* ---- Topological invariants, Atkin-Lehner involutions, and moduli interpretation ---- *)

  (* `x0Genus level` computes the exact genus `g(X_0(level))` for any `level >= 1`.

     Raises: `MathError.Error` with `Domain` if `level < 1`. *)
  val x0Genus : int -> int

  (* `x0Invariants level` computes `{index, cusps, nu2, nu3, genus}` for `X_0(level)`.

     Raises: `MathError.Error` with `Domain` if `level < 1`. *)
  val x0Invariants : int -> {index : IntInf.int, cusps : int, nu2 : int, nu3 : int, genus : int}

  (* `jMapGenus0 (crv, t)` evaluates the rational `j`-map `j(t)` on a genus-0 modular curve (`NONE` at a cusp pole).

     Raises: `MathError.Error` with `Domain` if `crv` is not a genus-0 model.

     Equivalents: Magma V2.30 H141 `jInvariant`. *)
  val jMapGenus0 : x0_curve * Rational.t -> Rational.t option

  (* `atkinLehnerGenus0 (crv, d, t)` applies the Atkin-Lehner involution `w_d` (`d || level`) at parameter `t` on genus-0 `crv`.

     Raises: `MathError.Error` with `Domain` if `d` is not a Hall divisor of `#level crv` or `crv` is not genus 0.

     Equivalents: Magma V2.30 H140 `AtkinLehnerInvolution`. *)
  val atkinLehnerGenus0 : x0_curve * int * Rational.t -> Rational.t option

  (* `atkinLehnerEll (crv, d, pt)` applies the Atkin-Lehner involution `w_d` on genus-1 elliptic curve `crv`.

     Raises: `MathError.Error` with `Domain` if `d` is not a Hall divisor of `#level crv` or `crv` is not genus 1.

     Equivalents: Magma V2.30 H140 `AtkinLehnerInvolution`. *)
  val atkinLehnerEll : x0_curve * int * Rational.t Ell.point -> Rational.t Ell.point

  (* `moduliCurves (crv, t)` constructs the `N`-isogenous elliptic curve pair `(E, E')` corresponding to non-cuspidal `t` on genus-0 `X_0(N)`.

     Raises: `MathError.Error` with `Domain` if `crv` is not genus 0.

     Equivalents: Magma V2.30 H141 `IsogenousCurves`, `ModuliPoints`. *)
  val moduliCurves : x0_curve * Rational.t -> (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
end

(* Built-in database of small modular curves `X_0(N)` (`1 <= N <= 40`) with
   explicit genus-0 `j`-maps, genus-1 Cremona models, genus-2 minimal
   hyperelliptic models, Atkin-Lehner involutions, and pure `lmfdb_hook`
   (Magma V2.30 H141).

   Area: Mathematics

   Equivalents: Magma V2.30 H141 `SmallModularCurve`, `jInvariant`,
   `AtkinLehnerInvolution`, `IsogenousCurves`. *)
signature SMALL_MOD_CURVE =
sig
  (* Modular curve handle (`ModCurve.x0_curve`, refined via `where type`). *)
  type curve

  (* Pure external LMFDB lookup hook (`ModCurve.lmfdb_hook`, refined via `where type`). *)
  type lmfdb_hook

  (* Sorted list of built-in levels `N` with explicit geometric models (`1 <= N <= 40`). *)
  val supportedLevels : int list

  (* `smallModularCurve (hookOpt, level)` returns the explicit model of `X_0(level)`, consulting `hookOpt` before built-in tables.

     Raises: `MathError.Error` with `Domain` if `level < 1`.

     Equivalents: Magma V2.30 H141 `SmallModularCurve`. *)
  val smallModularCurve : lmfdb_hook option * int -> curve

  (* `jInvariant (crv, t)` evaluates the modular `j`-invariant at rational parameter `t` on genus-0 `crv`.

     Raises: `MathError.Error` with `Domain` if `crv` is not genus 0.

     Equivalents: Magma V2.30 H141 `jInvariant`. *)
  val jInvariant : curve * Rational.t -> Rational.t option

  (* `atkinLehner (crv, d, t)` evaluates the Atkin-Lehner involution `w_d` at parameter `t` on genus-0 `crv`.

     Raises: `MathError.Error` with `Domain` if `d` is not a Hall divisor or `crv` is not genus 0.

     Equivalents: Magma V2.30 H141 `AtkinLehnerInvolution`. *)
  val atkinLehner : curve * int * Rational.t -> Rational.t option

  (* `isogenyPair (crv, t)` returns the `N`-isogenous elliptic curve pair `(E, E')` attached to non-cuspidal parameter `t`.

     Raises: `MathError.Error` with `Domain` if `crv` is not genus 0.

     Equivalents: Magma V2.30 H141 `IsogenousCurves`. *)
  val isogenyPair : curve * Rational.t -> (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
end
