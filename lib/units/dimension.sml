(* Extensible physical dimensions over exact `Rational.t` exponents paired
   with safe-by-default ISO 80000 quantity-kind tags.

   Implements: DIMENSION *)
structure Dimension :> DIMENSION =
struct
  datatype base_dim =
      Length
    | Mass
    | Time
    | Current
    | Temperature
    | Amount
    | LuminousIntensity
    | Information
    | Custom of string

  datatype quantity_kind =
      KindPlain
    | KindAngle
    | KindSolidAngle
    | KindTorque
    | KindEnergy
    | KindFrequency
    | KindAngularVelocity
    | KindActivity
    | KindAbsorbedDose
    | KindEquivalentDose
    | KindLogRatio
    | KindCustom of string

  datatype kind_policy =
      StrictKinds
    | IgnoreKinds

  type t = {
    exps : (base_dim * Rational.t) list,
    kind : quantity_kind
  }

  fun baseRank b =
    case b of
      Length => 0
    | Mass => 1
    | Time => 2
    | Current => 3
    | Temperature => 4
    | Amount => 5
    | LuminousIntensity => 6
    | Information => 7
    | Custom _ => 8

  fun compareBase (a, b) =
    case Int.compare (baseRank a, baseRank b) of
      EQUAL =>
        (case (a, b) of
          (Custom sa, Custom sb) => String.compare (sa, sb)
        | _ => EQUAL)
    | ord => ord

  fun kindRank k =
    case k of
      KindPlain => 0
    | KindAngle => 1
    | KindSolidAngle => 2
    | KindTorque => 3
    | KindEnergy => 4
    | KindFrequency => 5
    | KindAngularVelocity => 6
    | KindActivity => 7
    | KindAbsorbedDose => 8
    | KindEquivalentDose => 9
    | KindLogRatio => 10
    | KindCustom _ => 11

  fun compareKind (a, b) =
    case Int.compare (kindRank a, kindRank b) of
      EQUAL =>
        (case (a, b) of
          (KindCustom sa, KindCustom sb) => String.compare (sa, sb)
        | _ => EQUAL)
    | ord => ord

  fun mergeSorted [] = []
    | mergeSorted [(b, e)] =
        if Rational.isZero e then [] else [(b, e)]
    | mergeSorted ((b1, e1) :: (rest as (b2, e2) :: tl)) =
        case compareBase (b1, b2) of
          EQUAL => mergeSorted ((b1, Rational.+ (e1, e2)) :: tl)
        | _ =>
            if Rational.isZero e1 then mergeSorted rest
            else (b1, e1) :: mergeSorted rest

  fun canonicalize (pairs, k) =
    let
      val sorted = ListSort.sort (fn ((b1, _), (b2, _)) => compareBase (b1, b2)) pairs
    in
      {exps = mergeSorted sorted, kind = k}
    end

  fun mergeExps ([], ys) = ys
    | mergeExps (xs, []) = xs
    | mergeExps (xs as (b1, e1) :: xt, ys as (b2, e2) :: yt) =
        case compareBase (b1, b2) of
          LESS => (b1, e1) :: mergeExps (xt, ys)
        | GREATER => (b2, e2) :: mergeExps (xs, yt)
        | EQUAL =>
            let
              val sum = Rational.+ (e1, e2)
              val tl = mergeExps (xt, yt)
            in
              if Rational.isZero sum then tl else (b1, sum) :: tl
            end

  fun base b = {exps = [(b, Rational.one)], kind = KindPlain}

  fun fromExponents pairs = canonicalize (pairs, KindPlain)

  fun withKind (k, {exps, ...}) = {exps = exps, kind = k}

  fun stripKind {exps, ...} = {exps = exps, kind = KindPlain}

  val one : t = {exps = [], kind = KindPlain}
  val length = base Length
  val mass = base Mass
  val time = base Time
  val current = base Current
  val temperature = base Temperature
  val amount = base Amount
  val luminousIntensity = base LuminousIntensity
  val information = base Information

  val angle : t = {exps = [], kind = KindAngle}
  val solidAngle : t = {exps = [], kind = KindSolidAngle}

  val two = Rational.fromInt 2
  val three = Rational.fromInt 3
  val four = Rational.fromInt 4
  val neg1 = Rational.fromInt ~1
  val neg2 = Rational.fromInt ~2
  val neg3 = Rational.fromInt ~3

  val area = fromExponents [(Length, two)]
  val volume = fromExponents [(Length, three)]
  val velocity = fromExponents [(Length, Rational.one), (Time, neg1)]
  val acceleration = fromExponents [(Length, Rational.one), (Time, neg2)]
  val force = fromExponents [(Mass, Rational.one), (Length, Rational.one), (Time, neg2)]
  val energy = withKind (KindEnergy, fromExponents [(Mass, Rational.one), (Length, two), (Time, neg2)])
  val torque = withKind (KindTorque, fromExponents [(Mass, Rational.one), (Length, two), (Time, neg2)])
  val power = fromExponents [(Mass, Rational.one), (Length, two), (Time, neg3)]
  val pressure = fromExponents [(Mass, Rational.one), (Length, neg1), (Time, neg2)]
  val frequency = withKind (KindFrequency, fromExponents [(Time, neg1)])
  val angularVelocity = withKind (KindAngularVelocity, fromExponents [(Time, neg1)])
  val activity = withKind (KindActivity, fromExponents [(Time, neg1)])
  val charge = fromExponents [(Time, Rational.one), (Current, Rational.one)]
  val voltage = fromExponents [(Length, two), (Mass, Rational.one), (Time, neg3), (Current, neg1)]
  val resistance = fromExponents [(Length, two), (Mass, Rational.one), (Time, neg3), (Current, neg2)]
  val conductance = fromExponents [(Length, neg2), (Mass, neg1), (Time, three), (Current, two)]
  val capacitance = fromExponents [(Length, neg2), (Mass, neg1), (Time, four), (Current, two)]
  val inductance = fromExponents [(Length, two), (Mass, Rational.one), (Time, neg2), (Current, neg2)]
  val magneticFlux = fromExponents [(Length, two), (Mass, Rational.one), (Time, neg2), (Current, neg1)]
  val magneticField = fromExponents [(Mass, Rational.one), (Time, neg2), (Current, neg1)]
  val density = fromExponents [(Length, neg3), (Mass, Rational.one)]
  val momentum = fromExponents [(Length, Rational.one), (Mass, Rational.one), (Time, neg1)]
  val dynamicViscosity = fromExponents [(Length, neg1), (Mass, Rational.one), (Time, neg1)]
  val entropy = fromExponents [(Length, two), (Mass, Rational.one), (Time, neg2), (Temperature, neg1)]
  val absorbedDose = withKind (KindAbsorbedDose, fromExponents [(Length, two), (Time, neg2)])
  val equivalentDose = withKind (KindEquivalentDose, fromExponents [(Length, two), (Time, neg2)])

  fun combineKindMul (kA, kB) =
    if kA = KindPlain then kB
    else if kB = KindPlain then kA
    else if kA = kB then kA
    else KindPlain

  fun mul (a : t, b : t) : t =
    let
      val exps' = mergeExps (#exps a, #exps b)
      val kind' =
        if List.null exps'
           andalso not (List.null (#exps a))
           andalso not (List.null (#exps b)) then
          KindPlain
        else combineKindMul (#kind a, #kind b)
    in
      {exps = exps', kind = kind'}
    end

  fun inv ({exps, ...} : t) : t =
    {exps = List.map (fn (b, e) => (b, Rational.~ e)) exps,
     kind = KindPlain}

  fun divOp (a : t, b : t) : t =
    let
      val exps = mergeExps (#exps a, List.map (fn (bd, e) => (bd, Rational.~ e)) (#exps b))
      val kind =
        case (#exps b, #kind b) of
          ([], KindPlain) => #kind a
        | _ => KindPlain
    in
      {exps = exps, kind = kind}
    end

  fun checkExponentBounds (lim : UnitLimits.t) q =
    let
      val maxN = IntInf.fromInt (#maxExponentNum lim)
      val maxD = IntInf.fromInt (#maxExponentDen lim)
    in
      if IntInf.abs (Rational.num q) > maxN orelse Rational.den q > maxD then
        UnitError.fail (UnitError.LimitExceeded,
          "Dimension exponent " ^ Rational.toString q ^ " exceeds UnitLimits bounds")
      else ()
    end

  fun powRatWith lim (d : t, q : Rational.t) : t =
    let
      val () = UnitLimits.validate lim
      val () = checkExponentBounds lim q
    in
      if Rational.isZero q then one
      else if q = Rational.one then d
      else
        let
          val exps' =
            List.mapPartial (fn (b, e) =>
              let
                val prod = Rational.* (e, q)
              in
                if Rational.isZero prod then NONE
                else (checkExponentBounds lim prod; SOME (b, prod))
              end) (#exps d)
          val () =
            if List.length exps' > #maxTerms lim then
              UnitError.fail (UnitError.LimitExceeded, "Dimension term count exceeds maxTerms")
            else ()
        in
          {exps = exps', kind = KindPlain}
        end
    end

  fun powRat (d, q) = powRatWith UnitLimits.default (d, q)

  fun pow (d, n) = powRat (d, Rational.fromInt n)

  fun exponents (d : t) = #exps d

  fun exponentOf (d : t, target : base_dim) =
    let
      fun loop [] = Rational.zero
        | loop ((b, e) :: rest) =
            case compareBase (b, target) of
              EQUAL => e
            | LESS => loop rest
            | GREATER => Rational.zero
    in
      loop (#exps d)
    end

  fun kind (d : t) = #kind d

  fun isDimensionless (d : t) = List.null (#exps d)

  fun isPlainDimensionless (d : t) =
    List.null (#exps d) andalso #kind d = KindPlain

  fun isAngle (d : t) =
    List.null (#exps d)
    andalso (#kind d = KindAngle orelse #kind d = KindPlain)

  fun sameExponents (a : t, b : t) =
    let
      fun eqList ([], []) = true
        | eqList ((b1, e1) :: t1, (b2, e2) :: t2) =
            b1 = b2 andalso e1 = e2 andalso eqList (t1, t2)
        | eqList _ = false
    in
      eqList (#exps a, #exps b)
    end

  fun equal (a : t, b : t) =
    #kind a = #kind b andalso sameExponents (a, b)

  fun compatibleWith policy (a : t, b : t) =
    sameExponents (a, b)
    andalso (case policy of
               IgnoreKinds => true
             | StrictKinds =>
                 #kind a = KindPlain
                 orelse #kind b = KindPlain
                 orelse #kind a = #kind b)

  fun compatible (a, b) = compatibleWith StrictKinds (a, b)

  fun compareExps ([], []) = EQUAL
    | compareExps ([], _) = LESS
    | compareExps (_, []) = GREATER
    | compareExps ((b1, e1) :: t1, (b2, e2) :: t2) =
        case compareBase (b1, b2) of
          EQUAL =>
            (case Rational.compare (e1, e2) of
              EQUAL => compareExps (t1, t2)
            | ord => ord)
        | ord => ord

  fun compare (a : t, b : t) =
    case compareExps (#exps a, #exps b) of
      EQUAL => compareKind (#kind a, #kind b)
    | ord => ord

  fun baseToString b =
    case b of
      Length => "L"
    | Mass => "M"
    | Time => "T"
    | Current => "I"
    | Temperature => "Theta"
    | Amount => "N"
    | LuminousIntensity => "J"
    | Information => "Info"
    | Custom s => s

  fun kindToString k =
    case k of
      KindPlain => "Plain"
    | KindAngle => "Angle"
    | KindSolidAngle => "SolidAngle"
    | KindTorque => "Torque"
    | KindEnergy => "Energy"
    | KindFrequency => "Frequency"
    | KindAngularVelocity => "AngularVelocity"
    | KindActivity => "Activity"
    | KindAbsorbedDose => "AbsorbedDose"
    | KindEquivalentDose => "EquivalentDose"
    | KindLogRatio => "LogRatio"
    | KindCustom s => s

  fun formatTerm (b, e) =
    let
      val bs = baseToString b
    in
      if e = Rational.one then bs
      else if Rational.isInt e then bs ^ "^" ^ Rational.toString e
      else bs ^ "^(" ^ Rational.toString e ^ ")"
    end

  fun toString (d : t) =
    let
      val body =
        case #exps d of
          [] => "[1]"
        | ts => "[" ^ String.concatWith " * " (List.map formatTerm ts) ^ "]"
    in
      case #kind d of
        KindPlain => body
      | k => body ^ " (" ^ kindToString k ^ ")"
    end
end
