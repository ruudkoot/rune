(* Extensible physical dimensions over exact `Rational.t` exponents paired
   with safe-by-default ISO 80000 quantity-kind tags.

   Supports the seven SI base dimensions, `Information`, arbitrary user-defined
   base dimensions, exact rational exponents (such as `Hz^(-1/2)` and
   CGS-Gaussian fractional exponents), and quantity-kind discrimination
   (e.g., `Torque` vs `Energy`, `Angle` vs `Plain`, `Frequency` vs `Activity`,
   `AbsorbedDose` vs `EquivalentDose`).

   Area: Science and engineering *)
signature DIMENSION =
sig
  (* Fundamental orthogonal base dimension. *)
  datatype base_dim =
      Length            (* SI length `L` (metre). *)
    | Mass              (* SI mass `M` (kilogram). *)
    | Time              (* SI time `T` (second). *)
    | Current           (* SI electric current `I` (ampere). *)
    | Temperature       (* SI thermodynamic temperature `Theta` (kelvin). *)
    | Amount            (* SI amount of substance `N` (mole). *)
    | LuminousIntensity (* SI luminous intensity `J` (candela). *)
    | Information       (* Information entropy / data capacity `Info` (bit). *)
    | Custom of string  (* User-defined orthogonal base dimension (e.g., `"Currency"`, `"Pixel"`). *)

  (* ISO 80000 / VIM quantity-kind tag distinguishing dimensionally identical quantities. *)
  datatype quantity_kind =
      KindPlain           (* Generic untagged dimension compatible with compound products such as `N*m -> J`. *)
    | KindAngle           (* Plane angle (`rad`, `deg`, `arcsec`, `turn`). *)
    | KindSolidAngle      (* Solid angle (`sr`, `deg^2`). *)
    | KindTorque          (* Moment of force / torque (`N*m`), distinct from `KindEnergy`. *)
    | KindEnergy          (* Work, heat, or energy (`J`, `eV`, `cal`, `Btu`). *)
    | KindFrequency       (* Periodic frequency (`Hz`), distinct from `KindAngularVelocity` and `KindActivity`. *)
    | KindAngularVelocity (* Angular rate (`rad/s`, `rpm`). *)
    | KindActivity        (* Radionuclide activity (`Bq`, `Ci`). *)
    | KindAbsorbedDose    (* Ionizing radiation absorbed dose (`Gy`, `rad_dose`). *)
    | KindEquivalentDose  (* Ionizing radiation equivalent/effective dose (`Sv`, `rem`). *)
    | KindLogRatio        (* Logarithmic level/ratio (`dB`, `Np`, `B`, `pH`). *)
    | KindCustom of string (* Domain-specific user quantity kind. *)

  (* Enforcement policy for quantity-kind checks in comparisons and conversions. *)
  datatype kind_policy =
      StrictKinds (* Reject operations mixing two distinct named kinds while allowing `KindPlain` interop. *)
    | IgnoreKinds (* Compare underlying base-dimension exponent vectors only (UCUM / UDUNITS-2 mode). *)

  (* Canonical physical dimension mapping each non-zero `base_dim` to a `Rational.t` exponent plus a `quantity_kind`. *)
  type t

  (* ---- Standard Base & Derived Dimensions ---- *)

  (* Dimensionless unity (`1`, `KindPlain`). *)
  val one : t

  (* SI base dimension of length (`L`). *)
  val length : t

  (* SI base dimension of mass (`M`). *)
  val mass : t

  (* SI base dimension of time (`T`). *)
  val time : t

  (* SI base dimension of electric current (`I`). *)
  val current : t

  (* SI base dimension of thermodynamic temperature (`Theta`). *)
  val temperature : t

  (* SI base dimension of amount of substance (`N`). *)
  val amount : t

  (* SI base dimension of luminous intensity (`J`). *)
  val luminousIntensity : t

  (* Base dimension of information capacity (`Info`). *)
  val information : t

  (* Dimensionless plane angle (`1`, `KindAngle`). *)
  val angle : t

  (* Dimensionless solid angle (`1`, `KindSolidAngle`). *)
  val solidAngle : t

  (* Derived area (`L^2`). *)
  val area : t

  (* Derived volume (`L^3`). *)
  val volume : t

  (* Derived velocity (`L * T^-1`). *)
  val velocity : t

  (* Derived acceleration (`L * T^-2`). *)
  val acceleration : t

  (* Derived force (`M * L * T^-2`). *)
  val force : t

  (* Derived energy (`M * L^2 * T^-2`, `KindEnergy`). *)
  val energy : t

  (* Derived torque (`M * L^2 * T^-2`, `KindTorque`). *)
  val torque : t

  (* Derived power (`M * L^2 * T^-3`). *)
  val power : t

  (* Derived pressure or stress (`M * L^-1 * T^-2`). *)
  val pressure : t

  (* Derived periodic frequency (`T^-1`, `KindFrequency`). *)
  val frequency : t

  (* Derived angular velocity (`T^-1`, `KindAngularVelocity`). *)
  val angularVelocity : t

  (* Derived radionuclide activity (`T^-1`, `KindActivity`). *)
  val activity : t

  (* Derived electric charge (`I * T`). *)
  val charge : t

  (* Derived electric potential / voltage (`M * L^2 * T^-3 * I^-1`). *)
  val voltage : t

  (* Derived electric resistance (`M * L^2 * T^-3 * I^-2`). *)
  val resistance : t

  (* Derived electric conductance (`M^-1 * L^-2 * T^3 * I^2`). *)
  val conductance : t

  (* Derived electric capacitance (`M^-1 * L^-2 * T^4 * I^2`). *)
  val capacitance : t

  (* Derived inductance (`M * L^2 * T^-2 * I^-2`). *)
  val inductance : t

  (* Derived magnetic flux (`M * L^2 * T^-2 * I^-1`). *)
  val magneticFlux : t

  (* Derived magnetic flux density (`M * T^-2 * I^-1`). *)
  val magneticField : t

  (* Derived mass density (`M * L^-3`). *)
  val density : t

  (* Derived linear momentum (`M * L * T^-1`). *)
  val momentum : t

  (* Derived dynamic viscosity (`M * L^-1 * T^-1`). *)
  val dynamicViscosity : t

  (* Derived entropy / heat capacity (`M * L^2 * T^-2 * Theta^-1`). *)
  val entropy : t

  (* Derived absorbed radiation dose (`L^2 * T^-2`, `KindAbsorbedDose`). *)
  val absorbedDose : t

  (* Derived equivalent radiation dose (`L^2 * T^-2`, `KindEquivalentDose`). *)
  val equivalentDose : t

  (* ---- Constructors & Kind Tagging ---- *)

  (* `base b` creates the unit-exponent dimension for base dimension `b` with `KindPlain`. *)
  val base : base_dim -> t

  (* `fromExponents exps` builds a dimension with `KindPlain` from `(base_dim, Rational.t)` pairs, summing duplicates and dropping zero exponents. *)
  val fromExponents : (base_dim * Rational.t) list -> t

  (* `withKind (k, d)` returns `d` tagged with quantity kind `k`. *)
  val withKind : quantity_kind * t -> t

  (* `stripKind d` resets the quantity kind of `d` to `KindPlain`. *)
  val stripKind : t -> t

  (* ---- Algebra ---- *)

  (* `mul (a, b)` multiplies dimensions `a` and `b` by adding base exponents and combining compatible kinds. *)
  val mul : t * t -> t

  (* `divOp (a, b)` divides dimension `a` by `b` by subtracting base exponents. *)
  val divOp : t * t -> t

  (* `inv d` negates every base exponent of `d`. *)
  val inv : t -> t

  (* `pow (d, n)` raises `d` to integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (d, q)` raises `d` to exact rational power `q`, checking `UnitLimits.default` exponent bounds. *)
  val powRat : t * Rational.t -> t

  (* `powRatWith lim (d, q)` raises `d` to exact rational power `q` enforcing `lim`. *)
  val powRatWith : UnitLimits.t -> t * Rational.t -> t

  (* ---- Inspection, Comparison & Formatting ---- *)

  (* `exponents d` returns the canonically sorted list of non-zero `(base_dim, Rational.t)` exponents of `d`. *)
  val exponents : t -> (base_dim * Rational.t) list

  (* `exponentOf (d, b)` returns the exact rational exponent of `b` in `d` (`Rational.zero` if absent). *)
  val exponentOf : t * base_dim -> Rational.t

  (* `kind d` returns the `quantity_kind` tag of `d`. *)
  val kind : t -> quantity_kind

  (* `isDimensionless d` returns `true` iff all base exponents of `d` are zero (regardless of kind). *)
  val isDimensionless : t -> bool

  (* `isPlainDimensionless d` returns `true` iff `d` is dimensionless and has `KindPlain`. *)
  val isPlainDimensionless : t -> bool

  (* `isAngle d` returns `true` iff `d` is dimensionless with `KindAngle` or `KindPlain`. *)
  val isAngle : t -> bool

  (* `equal (a, b)` tests exact equality of both exponent maps and `quantity_kind` tags. *)
  val equal : t * t -> bool

  (* `sameExponents (a, b)` tests equality of base-dimension exponent maps ignoring `quantity_kind`. *)
  val sameExponents : t * t -> bool

  (* `compatible (a, b)` tests whether `a` and `b` are compatible under `StrictKinds`. *)
  val compatible : t * t -> bool

  (* `compatibleWith policy (a, b)` tests dimensional and kind compatibility under `policy`. *)
  val compatibleWith : kind_policy -> t * t -> bool

  (* `compareBase (a, b)` gives a deterministic total order on `base_dim`. *)
  val compareBase : base_dim * base_dim -> order

  (* `compareKind (a, b)` gives a deterministic total order on `quantity_kind`. *)
  val compareKind : quantity_kind * quantity_kind -> order

  (* `compare (a, b)` gives a deterministic total order on `Dimension.t`. *)
  val compare : t * t -> order

  (* `baseToString b` formats `b` in canonical ASCII (`"L"`, `"M"`, `"T"`, `"I"`, `"Theta"`, `"N"`, `"J"`, `"Info"`, or custom name). *)
  val baseToString : base_dim -> string

  (* `kindToString k` formats `k` as a human-readable ASCII identifier. *)
  val kindToString : quantity_kind -> string

  (* `toString d` formats `d` in canonical ASCII dimensional notation (e.g., `"[M * L^2 * T^-2] (Energy)"`). *)
  val toString : t -> string
end
