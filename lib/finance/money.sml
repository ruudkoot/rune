(* Currency-safe ISO 4217 monetary amounts, multi-currency cash bags, typed
   market dependency identifiers, structured risk-factor pillar keys, and
   ISDA SIMM / Basel III FRTB risk-class taxonomy
   (docs/plans/lib/finance.md, M1). *)

(* Implements: MONEY *)
structure Money :> MONEY =
struct
  (* Packed equality-admitting currency representation: `(code, minorUnits, spotLagDays)`. *)
  type currency = string * int * int

  type amount = {currency : currency, amount : real}

  (* Canonical ascending list sorted by `compareCurrency` with non-zero finite amounts. *)
  type bag = (currency * real) list

  datatype risk_class =
      Girr
    | CsrNonSec
    | EquityRisk
    | FxRisk
    | CommodityRisk

  datatype market_id =
      YieldCurveId of string
    | FxSpotId of currency * currency
    | VolSurfaceId of string
    | EquitySpotId of string
    | DividendCurveId of string
    | CreditCurveId of string
    | CorrelationMatrixId

  (* Canonical deduplicated ascending vector sorted by `compareMarketId`. *)
  type market_id_set = market_id vector

  datatype risk_factor_key =
      RatePillar of {curveId : string, tenor : string}
    | FxSpotFactor of {base : currency, quote : currency}
    | VolFactor of {surfaceId : string, expiry : string, strikeOrDelta : string}
    | EquitySpotFactor of {ticker : string}
    | DividendFactor of {ticker : string}
    | CreditPillar of {entityId : string, tenor : string}
    | CorrelationFactor of {factorA : string, factorB : string}

  (* ---- Built-in ISO 4217 Currencies ---- *)

  val usd : currency = ("USD", 2, 2)
  val eur : currency = ("EUR", 2, 2)
  val gbp : currency = ("GBP", 2, 2)
  val jpy : currency = ("JPY", 0, 2)
  val chf : currency = ("CHF", 2, 2)
  val cad : currency = ("CAD", 2, 1)
  val aud : currency = ("AUD", 2, 2)
  val nzd : currency = ("NZD", 2, 2)
  val sek : currency = ("SEK", 2, 2)
  val nok : currency = ("NOK", 2, 2)
  val dkk : currency = ("DKK", 2, 2)
  val hkd : currency = ("HKD", 2, 2)
  val sgd : currency = ("SGD", 2, 2)
  val cny : currency = ("CNY", 2, 2)
  val brl : currency = ("BRL", 2, 2)
  val mxn : currency = ("MXN", 2, 2)
  val zar : currency = ("ZAR", 2, 2)

  fun currencyFromCode code =
    case code of
      "USD" => usd
    | "EUR" => eur
    | "GBP" => gbp
    | "JPY" => jpy
    | "CHF" => chf
    | "CAD" => cad
    | "AUD" => aud
    | "NZD" => nzd
    | "SEK" => sek
    | "NOK" => nok
    | "DKK" => dkk
    | "HKD" => hkd
    | "SGD" => sgd
    | "CNY" => cny
    | "BRL" => brl
    | "MXN" => mxn
    | "ZAR" => zar
    | _ => FinanceError.fail (FinanceError.InvalidCurrency,
             "Money.currencyFromCode: unrecognized ISO 4217 code: " ^ code)

  fun isUpperAscii c = c >= #"A" andalso c <= #"Z"

  fun customCurrency {code, minorUnits, spotLagDays} =
    if String.size code <> 3
       orelse not (isUpperAscii (String.sub (code, 0)))
       orelse not (isUpperAscii (String.sub (code, 1)))
       orelse not (isUpperAscii (String.sub (code, 2)))
    then FinanceError.fail (FinanceError.InvalidCurrency,
           "Money.customCurrency: code must be 3 uppercase ASCII letters: " ^ code)
    else if minorUnits < 0 orelse minorUnits > 6 then
      FinanceError.fail (FinanceError.InvalidCurrency,
        "Money.customCurrency: minorUnits must be in 0..6, got " ^ Int.toString minorUnits)
    else if spotLagDays < 0 orelse spotLagDays > 5 then
      FinanceError.fail (FinanceError.InvalidCurrency,
        "Money.customCurrency: spotLagDays must be in 0..5, got " ^ Int.toString spotLagDays)
    else (code, minorUnits, spotLagDays)

  fun currencyCode (code, _, _) = code
  fun minorUnits (_, mu, _) = mu
  fun spotLagDays (_, _, lag) = lag

  fun compareCurrency ((c1, m1, l1), (c2, m2, l2)) =
    case String.compare (c1, c2) of
      EQUAL =>
        (case Int.compare (m1, m2) of
           EQUAL => Int.compare (l1, l2)
         | ord => ord)
    | ord => ord

  (* ---- Currency-Safe Monetary Arithmetic ---- *)

  fun checkFinite (whereName, x) =
    if Real.isFinite x then x
    else FinanceError.fail (FinanceError.InvalidAmount,
           whereName ^ ": non-finite monetary value")

  fun pow10 0 = 1.0
    | pow10 n = 10.0 * pow10 (n - 1)

  fun money (c, x) =
    {currency = c, amount = checkFinite ("Money.money", x)}

  fun zero c = {currency = c, amount = 0.0}

  fun add (a : amount, b : amount) : amount =
    if #currency a <> #currency b then
      FinanceError.fail (FinanceError.InvalidCurrency,
        "Money.add: currency mismatch (" ^ currencyCode (#currency a) ^ " vs " ^ currencyCode (#currency b) ^ ")")
    else
      {currency = #currency a, amount = checkFinite ("Money.add", #amount a + #amount b)}

  fun sub (a : amount, b : amount) : amount =
    if #currency a <> #currency b then
      FinanceError.fail (FinanceError.InvalidCurrency,
        "Money.sub: currency mismatch (" ^ currencyCode (#currency a) ^ " vs " ^ currencyCode (#currency b) ^ ")")
    else
      {currency = #currency a, amount = checkFinite ("Money.sub", #amount a - #amount b)}

  fun neg (a : amount) : amount =
    {currency = #currency a, amount = ~(checkFinite ("Money.neg", #amount a))}

  fun scale (k : real, a : amount) : amount =
    let
      val _ = checkFinite ("Money.scale", k)
    in
      {currency = #currency a, amount = checkFinite ("Money.scale", k * #amount a)}
    end

  (* IEEE-754 exact half-away-from-zero rounding without x + 0.5 double-rounding. *)
  val twoPow52 : real = 4503599627370496.0

  fun roundNearest x =
    if not (Real.isFinite x) then x
    else if Real.abs x >= twoPow52 then x
    else if x >= 0.0 then
      let
        val fl = Real.realFloor x
        val frac = x - fl
      in
        if frac >= 0.5 then fl + 1.0 else fl
      end
    else
      let
        val ax = ~x
        val fl = Real.realFloor ax
        val frac = ax - fl
      in
        ~(if frac >= 0.5 then fl + 1.0 else fl)
      end

  fun roundMinor (a : amount) : amount =
    let
      val x = checkFinite ("Money.roundMinor", #amount a)
      val mu = minorUnits (#currency a)
      val clean =
        if Real.== (x, 0.0) then 0.0
        else if mu = 0 then
          let val r = roundNearest x
          in if Real.== (r, 0.0) then 0.0 else r end
        else if Real.abs x >= twoPow52 then
          (* Every binary64 float with |x| >= 2^52 is already an exact integer. *)
          x
        else
          let
            val f = pow10 mu
            val intPart = if x >= 0.0 then Real.realFloor x else ~(Real.realFloor (~x))
            val fracPart = x - intPart
            val r = intPart + roundNearest (fracPart * f) / f
          in
            if Real.== (r, 0.0) then 0.0 else r
          end
    in
      {currency = #currency a, amount = checkFinite ("Money.roundMinor", clean)}
    end

  fun convert fxRate target (a : amount) : amount =
    let
      val amt = checkFinite ("Money.convert", #amount a)
    in
      if #currency a = target then {currency = target, amount = amt}
      else
        let
          val rate = fxRate (#currency a, target)
        in
          if not (Real.isFinite rate) orelse rate <= 0.0 then
            FinanceError.fail (FinanceError.InvalidAmount,
              "Money.convert: non-positive or non-finite FX rate for "
              ^ currencyCode (#currency a) ^ "/" ^ currencyCode target)
          else
            {currency = target, amount = checkFinite ("Money.convert", amt * rate)}
        end
    end

  fun formatAmount (a : amount) : string =
    let
      val mu = minorUnits (#currency a)
      val r = #amount (roundMinor a)
      val negSign = r < 0.0
      val mag = if negSign then ~r else r
      val prefix = if negSign then "-" else ""
      val numStr = Real.fmt (StringCvt.FIX (SOME mu)) mag
      (* Replace SML tilde if any appeared. *)
      val asciiNum = String.map (fn #"~" => #"-" | ch => ch) numStr
    in
      prefix ^ asciiNum ^ " " ^ currencyCode (#currency a)
    end

  (* ---- Multi-Currency Bag ---- *)

  val emptyBag : bag = []

  fun singleBag (a : amount) : bag =
    let
      val v = checkFinite ("Money.singleBag", #amount a)
    in
      if Real.== (v, 0.0) then [] else [(#currency a, v)]
    end

  fun mergeBags (xs : bag, ys : bag, signY : real) : bag =
    let
      fun go (ls, rs, acc) =
        case (ls, rs) of
          ([], []) => List.rev acc
        | (lx :: lt, []) => go (lt, [], lx :: acc)
        | ([], (cy, vy) :: yt) =>
            let val v = checkFinite ("Money.bag", signY * vy)
            in
              if Real.== (v, 0.0) then go ([], yt, acc)
              else go ([], yt, (cy, v) :: acc)
            end
        | ((cx, vx) :: xt, (cy, vy) :: yt) =>
            (case compareCurrency (cx, cy) of
               LESS => go (xt, rs, (cx, vx) :: acc)
             | GREATER =>
                 let val v = checkFinite ("Money.bag", signY * vy)
                 in
                   if Real.== (v, 0.0) then go (ls, yt, acc)
                   else go (ls, yt, (cy, v) :: acc)
                 end
             | EQUAL =>
                 let val s = checkFinite ("Money.bag", vx + signY * vy)
                 in
                   if Real.== (s, 0.0) then go (xt, yt, acc)
                   else go (xt, yt, (cx, s) :: acc)
                 end)
    in
      go (xs, ys, [])
    end

  fun addBag (a, b) = mergeBags (a, b, 1.0)
  fun subBag (a, b) = mergeBags (a, b, ~1.0)

  fun fromAmounts xs =
    List.foldl (fn (a, acc) => addBag (acc, singleBag a)) emptyBag xs

  fun toAmounts b =
    List.map (fn (c, v) => {currency = c, amount = v}) b

  fun amountIn (b : bag, target : currency) : real =
    case b of
      [] => 0.0
    | (c, v) :: rest =>
        (case compareCurrency (c, target) of
           EQUAL => v
         | GREATER => 0.0
         | LESS => amountIn (rest, target))

  fun negBag (b : bag) : bag =
    List.map (fn (c, v : real) => (c, ~v)) b

  fun scaleBag (k, b) =
    let
      val _ = checkFinite ("Money.scaleBag", k)
    in
      if Real.== (k, 0.0) then []
      else
        List.mapPartial (fn (c, v) =>
          let val nv = checkFinite ("Money.scaleBag", k * v)
          in if Real.== (nv, 0.0) then NONE else SOME (c, nv) end) b
    end

  fun valueIn fxRate target b =
    List.foldl
      (fn ((c, v), acc) => add (acc, convert fxRate target {currency = c, amount = v}))
      (zero target)
      b

  (* ---- Market ID Ordering and Sets ---- *)

  fun marketIdTag id =
    case id of
      YieldCurveId _ => 0
    | FxSpotId _ => 1
    | VolSurfaceId _ => 2
    | EquitySpotId _ => 3
    | DividendCurveId _ => 4
    | CreditCurveId _ => 5
    | CorrelationMatrixId => 6

  fun compareMarketId (a, b) =
    case (a, b) of
      (YieldCurveId x, YieldCurveId y) => String.compare (x, y)
    | (FxSpotId (b1, q1), FxSpotId (b2, q2)) =>
        (case compareCurrency (b1, b2) of
           EQUAL => compareCurrency (q1, q2)
         | ord => ord)
    | (VolSurfaceId x, VolSurfaceId y) => String.compare (x, y)
    | (EquitySpotId x, EquitySpotId y) => String.compare (x, y)
    | (DividendCurveId x, DividendCurveId y) => String.compare (x, y)
    | (CreditCurveId x, CreditCurveId y) => String.compare (x, y)
    | (CorrelationMatrixId, CorrelationMatrixId) => EQUAL
    | _ => Int.compare (marketIdTag a, marketIdTag b)

  fun sortAndDedup cmp xs = ListSort.sortUnique cmp xs

  val emptyIds : market_id_set = Vector.fromList []

  fun singleId id : market_id_set = Vector.fromList [id]

  fun idsFromList xs : market_id_set =
    Vector.fromList (sortAndDedup compareMarketId xs)

  fun idsToList (s : market_id_set) : market_id list =
    Vector.foldr op:: [] s

  fun idMember (s : market_id_set, target : market_id) : bool =
    Option.isSome (BinarySearch.find compareMarketId (s, target))

  fun unionIds (a : market_id_set, b : market_id_set) : market_id_set =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go (i, j, acc) =
        if i >= na andalso j >= nb then Vector.fromList (List.rev acc)
        else if i >= na then go (i, j + 1, Vector.sub (b, j) :: acc)
        else if j >= nb then go (i + 1, j, Vector.sub (a, i) :: acc)
        else
          let
            val xa = Vector.sub (a, i)
            val xb = Vector.sub (b, j)
          in
            case compareMarketId (xa, xb) of
              LESS => go (i + 1, j, xa :: acc)
            | GREATER => go (i, j + 1, xb :: acc)
            | EQUAL => go (i + 1, j + 1, xa :: acc)
          end
    in
      go (0, 0, [])
    end

  fun intersectIds (a : market_id_set, b : market_id_set) : market_id_set =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go (i, j, acc) =
        if i >= na orelse j >= nb then Vector.fromList (List.rev acc)
        else
          let
            val xa = Vector.sub (a, i)
            val xb = Vector.sub (b, j)
          in
            case compareMarketId (xa, xb) of
              LESS => go (i + 1, j, acc)
            | GREATER => go (i, j + 1, acc)
            | EQUAL => go (i + 1, j + 1, xa :: acc)
          end
    in
      go (0, 0, [])
    end

  fun disjointIds (a : market_id_set, b : market_id_set) : bool =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go (i, j) =
        if i >= na orelse j >= nb then true
        else
          case compareMarketId (Vector.sub (a, i), Vector.sub (b, j)) of
            LESS => go (i + 1, j)
          | GREATER => go (i, j + 1)
          | EQUAL => false
    in
      go (0, 0)
    end

  (* ---- Risk Factor Keys & Classification ---- *)

  fun rfTag k =
    case k of
      RatePillar _ => 0
    | FxSpotFactor _ => 1
    | VolFactor _ => 2
    | EquitySpotFactor _ => 3
    | DividendFactor _ => 4
    | CreditPillar _ => 5
    | CorrelationFactor _ => 6

  fun cmpPairStr ((a1, b1), (a2, b2)) =
    case String.compare (a1, a2) of
      EQUAL => String.compare (b1, b2)
    | ord => ord

  fun compareRiskFactor (a, b) =
    case (a, b) of
      (RatePillar x, RatePillar y) => cmpPairStr ((#curveId x, #tenor x), (#curveId y, #tenor y))
    | (FxSpotFactor x, FxSpotFactor y) =>
        (case compareCurrency (#base x, #base y) of
           EQUAL => compareCurrency (#quote x, #quote y)
         | ord => ord)
    | (VolFactor x, VolFactor y) =>
        (case String.compare (#surfaceId x, #surfaceId y) of
           EQUAL => cmpPairStr ((#expiry x, #strikeOrDelta x), (#expiry y, #strikeOrDelta y))
         | ord => ord)
    | (EquitySpotFactor x, EquitySpotFactor y) => String.compare (#ticker x, #ticker y)
    | (DividendFactor x, DividendFactor y) => String.compare (#ticker x, #ticker y)
    | (CreditPillar x, CreditPillar y) => cmpPairStr ((#entityId x, #tenor x), (#entityId y, #tenor y))
    | (CorrelationFactor x, CorrelationFactor y) => cmpPairStr ((#factorA x, #factorB x), (#factorA y, #factorB y))
    | _ => Int.compare (rfTag a, rfTag b)

  fun isPrefix (p, s) = String.isPrefix p s

  fun isBuiltInIsoCode code =
    case code of
      "USD" => true | "EUR" => true | "GBP" => true | "JPY" => true
    | "CHF" => true | "CAD" => true | "AUD" => true | "NZD" => true
    | "SEK" => true | "NOK" => true | "DKK" => true | "HKD" => true
    | "SGD" => true | "CNY" => true | "BRL" => true | "MXN" => true
    | "ZAR" => true
    | _ => false

  fun isFxVolSurfaceId surfaceId =
    if isPrefix ("FX:", surfaceId) orelse isPrefix ("FX-", surfaceId) then true
    else
      let
        val n = String.size surfaceId
        val core =
          if n > 4 andalso String.isSuffix "-VOL" surfaceId then
            String.substring (surfaceId, 0, n - 4)
          else surfaceId
        val m = String.size core
      in
        if m = 6 then
          let
            val c1 = String.substring (core, 0, 3)
            val c2 = String.substring (core, 3, 3)
          in
            c1 <> c2 andalso isBuiltInIsoCode c1 andalso isBuiltInIsoCode c2
          end
        else if m = 7 andalso String.sub (core, 3) = #"/" then
          let
            val c1 = String.substring (core, 0, 3)
            val c2 = String.substring (core, 4, 3)
          in
            c1 <> c2 andalso isBuiltInIsoCode c1 andalso isBuiltInIsoCode c2
          end
        else false
      end

  fun riskClassOf k =
    case k of
      RatePillar _ => Girr
    | FxSpotFactor _ => FxRisk
    | EquitySpotFactor _ => EquityRisk
    | DividendFactor _ => EquityRisk
    | CreditPillar _ => CsrNonSec
    | VolFactor {surfaceId, ...} =>
        if isFxVolSurfaceId surfaceId then FxRisk
        else if isPrefix ("IR:", surfaceId) orelse isPrefix ("IR-", surfaceId)
                orelse String.isSubstring "SWAPT" surfaceId
                orelse String.isSubstring "SWPT" surfaceId
                orelse String.isSubstring "CAP" surfaceId
                orelse String.isSubstring "FLOOR" surfaceId
        then Girr
        else EquityRisk
    | CorrelationFactor {factorA, factorB} =>
        if isPrefix ("CR:", factorA) orelse isPrefix ("CR:", factorB) then CsrNonSec
        else if isPrefix ("FX:", factorA) orelse isPrefix ("FX:", factorB) then FxRisk
        else if isPrefix ("EQ:", factorA) orelse isPrefix ("EQ:", factorB) then EquityRisk
        else Girr

  fun riskFactorToString k =
    case k of
      RatePillar {curveId, tenor} => "RATE:" ^ curveId ^ ":" ^ tenor
    | FxSpotFactor {base, quote} => "FX:" ^ currencyCode base ^ "/" ^ currencyCode quote
    | VolFactor {surfaceId, expiry, strikeOrDelta} =>
        "VOL:" ^ surfaceId ^ ":" ^ expiry ^ ":" ^ strikeOrDelta
    | EquitySpotFactor {ticker} => "EQ:" ^ ticker
    | DividendFactor {ticker} => "DIV:" ^ ticker
    | CreditPillar {entityId, tenor} => "CR:" ^ entityId ^ ":" ^ tenor
    | CorrelationFactor {factorA, factorB} => "CORR:" ^ factorA ^ ":" ^ factorB
end
