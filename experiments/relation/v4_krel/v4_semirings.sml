(* Concrete commutative semirings: Bool (sets), Nat (bags), Z (DBSP Z-sets),
   Tropical (min-plus shortest-path/cost), and Why (lineage witness sets). *)
structure BoolSemiring :> SEMIRING where type w = bool =
struct
  type w = bool
  val zero = false
  val one = true
  fun isZero b = not b
  fun add (a, b) = a orelse b
  fun mul (a, b) = a andalso b
  fun equal (a, b) = a = b
  val show = Bool.toString
end

structure NatSemiring :> SEMIRING where type w = int =
struct
  type w = int
  val zero = 0
  val one = 1
  fun checkNonNeg n =
    if n < 0 then raise Domain else n
  fun isZero n = (checkNonNeg n) = 0
  fun add (a, b) = checkNonNeg a + checkNonNeg b
  fun mul (a, b) = checkNonNeg a * checkNonNeg b
  fun equal (a, b) = checkNonNeg a = checkNonNeg b
  val show = Int.toString
end

structure ZSemiring :> SIGNED_SEMIRING where type w = int =
struct
  type w = int
  val zero = 0
  val one = 1
  fun isZero z = z = 0
  fun add (a, b) = a + b
  fun mul (a, b) = a * b
  fun neg a = ~a
  fun sub (a, b) = a - b
  fun equal (a, b) = a = b
  val show = Int.toString
end

structure TropicalSemiring :> TROPICAL_SEMIRING =
struct
  datatype w = Inf | Fin of real

  val zero = Inf
  val one = Fin 0.0
  val inf = Inf

  fun fin r =
    if Real.isNan r orelse Real.isFinite r orelse r < 0.0 then Fin r
    else Inf

  fun toRealOption Inf = NONE
    | toRealOption (Fin r) = SOME r

  fun isZero Inf = true
    | isZero (Fin _) = false

  fun add (Inf, y) = y
    | add (x, Inf) = x
    | add (Fin a, Fin b) =
        case #compare OrdHash.realTotal (a, b) of
          GREATER => Fin b
        | _ => Fin a

  fun mul (Inf, _) = Inf
    | mul (_, Inf) = Inf
    | mul (Fin a, Fin b) = fin (a + b)

  fun equal (Inf, Inf) = true
    | equal (Fin a, Fin b) = #compare OrdHash.realTotal (a, b) = EQUAL
    | equal _ = false

  fun show Inf = "inf"
    | show (Fin r) = #show OrdHash.realTotal r
end

structure WhySemiring :> WHY_SEMIRING =
struct
  (* Canonical sorted deduplicated list of canonical sorted deduplicated witness sets. *)
  type w = string list list

  fun sortUniqStr (xs : string list) : string list =
    let
      val sorted = ListSort.sort String.compare xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, acc) =
            case acc of
              y :: _ => if x = y then dedup (rest, acc) else dedup (rest, x :: acc)
            | [] => dedup (rest, [x])
    in
      dedup (sorted, [])
    end

  fun compareSet (a : string list, b : string list) : order =
    case (a, b) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xs, y :: ys) =>
        case String.compare (x, y) of
          EQUAL => compareSet (xs, ys)
        | ord => ord

  fun sortUniqSets (ss : string list list) : string list list =
    let
      val sorted = ListSort.sort compareSet ss
      fun dedup ([], acc) = List.rev acc
        | dedup (s :: rest, acc) =
            case acc of
              prev :: _ =>
                if compareSet (s, prev) = EQUAL then dedup (rest, acc)
                else dedup (rest, s :: acc)
            | [] => dedup (rest, [s])
    in
      dedup (sorted, [])
    end

  val zero : w = []
  val one : w = [[]]

  fun isZero (w : w) : bool = null w

  fun atom (t : string) : w = [[t]]

  fun singleton (ts : string list) : w = [sortUniqStr ts]

  fun fromSets (sets : string list list) : w =
    sortUniqSets (List.map sortUniqStr sets)

  fun toSets (w : w) : string list list = w

  fun add (w1 : w, w2 : w) : w =
    sortUniqSets (w1 @ w2)

  fun mul (w1 : w, w2 : w) : w =
    if null w1 orelse null w2 then []
    else
      let
        val pairs =
          List.concat (List.map (fn s1 =>
            List.map (fn s2 => sortUniqStr (s1 @ s2)) w2) w1)
      in
        sortUniqSets pairs
      end

  fun isSubset (a : string list, b : string list) : bool =
    case (a, b) of
      ([], _) => true
    | (_, []) => false
    | (x :: xs, y :: ys) =>
        case String.compare (x, y) of
          LESS => false
        | EQUAL => isSubset (xs, ys)
        | GREATER => isSubset (a, ys)

  fun minimize (w : w) : w =
    let
      fun keepMinimal ([], acc) = List.rev acc
        | keepMinimal (s :: rest, acc) =
            let
              val subsumed =
                List.exists (fn other =>
                  compareSet (other, s) <> EQUAL andalso isSubset (other, s)) w
            in
              if subsumed then keepMinimal (rest, acc)
              else keepMinimal (rest, s :: acc)
            end
    in
      keepMinimal (w, [])
    end

  fun equal (w1 : w, w2 : w) : bool =
    let
      fun eqList ([], []) = true
        | eqList (a :: xs, b :: ys) =
            compareSet (a, b) = EQUAL andalso eqList (xs, ys)
        | eqList _ = false
    in
      eqList (w1, w2)
    end

  fun show (w : w) : string =
    case w of
      [] => "0"
    | [[]] => "1"
    | _ =>
        let
          fun showSet [] = "{}"
            | showSet xs = "{" ^ String.concatWith "," xs ^ "}"
        in
          "{" ^ String.concatWith "," (List.map showSet w) ^ "}"
        end
end
