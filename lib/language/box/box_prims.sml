(* The table of box_prims_sig.sml, a line for each symbol. What a line is given
   that it does not take is a fault of the program that the lint does not see,
   since it is behind an extern's type; it stops the run and names the symbol.

   Implements: BOX_PRIMS *)
structure BoxPrims :> BOX_PRIMS =
struct
  open BoxEval
  structure B = Box

  type world = {print : string -> unit, args : string list}

  (* ---- By type ---- *)

  fun result m n t =
    case (BoxTypes.head (types m) t, n) of
      (B.TForall (_, t), _) => result m n t
    | (t, 0) => t
    | (B.TArrow (_, t), _) => result m (n - 1) t
    | (t, _) => raise Fail ("an extern takes more than its type " ^ BoxText.showType t)

  fun named m t =
    case BoxTypes.declared (types m) t of
      (SOME c, _) => c
    | _ => raise Fail ("the type " ^ BoxText.showType t ^ " has no name")

  fun number m t (n : IntInf.int) =
    let
      fun give n = Number {ty = named m t, value = n}
      val two : IntInf.int = 2
    in
      case BoxTypes.view (types m) t of
        SOME B.Natural => give (IntInf.max (n, 0))
      | SOME B.BinaryNatural => give (IntInf.max (n, 0))
      | SOME B.Positive => give (IntInf.max (n, 1))
      | SOME B.Integer => give n
      | SOME B.BinaryInteger => give n
      | SOME (B.Fixed {bits, signed}) =>
          let
            val range = IntInf.pow (two, bits)
            val low = n mod range
          in give (if signed andalso low >= IntInf.div (range, 2) then low - range else low)
          end
      | _ => raise Fail (BoxText.showType t ^ " is not held as a number")
    end

  fun truth m t b =
    let val c = named m t
    in
      case BoxTypes.typeDecl (types m, c) of
        SOME (B.Data {view = SOME (B.Truth yes), constructors, ...}) =>
          construct m (#name (List.nth (constructors, if b then yes else 1 - yes)), [])
      | _ => raise Fail (c ^ " is not held as a truth value")
    end

  fun shape m t = case BoxTypes.typeDecl (types m, named m t) of SOME (B.Data {constructors, ...}) => constructors | _ => []

  fun list m t vs =
    let
      fun one test =
        case List.filter (fn {fields, ...} : B.constructor => test (List.length fields)) (shape m t) of
          [{name, ...}] => name
        | _ => raise Fail (BoxText.showType t ^ " is no type of lists")
      val nil' = one (fn n => n = 0)
      val cons = one (fn n => n = 2)
    in List.foldr (fn (v, vs) => construct m (cons, [v, vs])) (construct m (nil', [])) vs
    end

  fun ofList v =
    let
      fun go (v, vs) =
        case v of
          Cell {fields, ...} =>
            (case Vector.length fields of
               0 => List.rev vs
             | 2 => go (Vector.sub (fields, 1), Vector.sub (fields, 0) :: vs)
             | _ => raise Fail (show v ^ " is no list"))
        | _ => raise Fail (show v ^ " is no list")
    in go (v, [])
    end

  fun nothing m t =
    case BoxTypes.head (types m) t of
      B.TBox => Box
    | t =>
        (case shape m t of
           [{name, fields = [], ...}] => construct m (name, [])
         | _ => raise Fail (BoxText.showType t ^ " is not a type of nothing"))

  (* ---- The table ---- *)

  (* What a line is not made for. *)
  exception Mismatch

  fun num (Number {value, ...}) = value
    | num _ = raise Mismatch

  fun small v =
    let val n = num v
    in IntInf.toInt n handle Overflow => raise Fail ("the number " ^ IntInf.toString n ^ " is too large")
    end

  fun text (Text {value, ...}) = value
    | text _ = raise Mismatch

  fun real (Real {value, ...}) = value
    | real _ = raise Mismatch

  fun array (Vector {ty, elements, default}) = (ty, elements, default)
    | array _ = raise Mismatch

  (* Each line: the symbol, how many values it takes, and what it gives with the
     machine and the type of its result. *)
  type line = string * int * (machine * B.ty -> value list -> value)

  fun one f = fn [a] => f a | _ => raise Mismatch
  fun two f = fn [a, b] => f (a, b) | _ => raise Mismatch
  fun three f = fn [a, b, c] => f (a, b, c) | _ => raise Mismatch

  fun numbers2 (name, f : IntInf.int * IntInf.int -> IntInf.int) : line =
    ("number." ^ name, 2, fn (m, t) => two (fn (a, b) => number m t (f (num a, num b))))
  fun numbers1 (name, f : IntInf.int -> IntInf.int) : line =
    ("number." ^ name, 1, fn (m, t) => one (fn a => number m t (f (num a))))
  fun numbersTest (name, f : IntInf.int * IntInf.int -> bool) : line =
    ("number." ^ name, 2, fn (m, t) => two (fn (a, b) => truth m t (f (num a, num b))))

  fun over0 (f, other) (a : IntInf.int, b : IntInf.int) = if b = 0 then other a else f (a, b)

  fun ediv (a : IntInf.int, b : IntInf.int) = if b > 0 then IntInf.div (a, b) else ~ (IntInf.div (a, ~b))
  fun emod (a : IntInf.int, b : IntInf.int) = IntInf.mod (a, IntInf.abs b)

  fun gcd (a : IntInf.int, b : IntInf.int) = if b = 0 then IntInf.abs a else gcd (b, IntInf.mod (a, b))

  fun word (n : IntInf.int) =
    if n < 0 then raise Fail "a shift by a number below 0"
    else if n > 1073741823 then raise Fail ("a shift by " ^ IntInf.toString n)
    else Word.fromInt (IntInf.toInt n)

  fun power (a : IntInf.int, b : IntInf.int) =
    if b < 0 then 0
    else if a = 0 orelse a = 1 then (if b = 0 then 1 else a)
    else IntInf.pow (a, IntInf.toInt b) handle Overflow => raise Fail ("a power of " ^ IntInf.toString b)

  fun aText (m, t) s = Text {ty = named m t, value = s}

  fun reals2 (name, f : real * real -> real) : line =
    ("real." ^ name, 2, fn (m, t) => two (fn (a, b) => Real {ty = named m t, value = f (real a, real b)}))
  fun reals1 (name, f : real -> real) : line =
    ("real." ^ name, 1, fn (m, t) => one (fn a => Real {ty = named m t, value = f (real a)}))
  fun realsTest (name, f : real * real -> bool) : line =
    ("real." ^ name, 2, fn (m, t) => two (fn (a, b) => truth m t (f (real a, real b))))

  (* The characters of UTF-8, a byte that is none of it by itself. *)
  fun chars s =
    let
      val n = String.size s
      fun byte i = Char.ord (String.sub (s, i))
      fun more (i, k, c) =
        if k = 0 then SOME (c, i)
        else if i < n andalso byte i >= 128 andalso byte i < 192 then more (i + 1, k - 1, c * 64 + (byte i - 128))
        else NONE
      fun go i =
        if i >= n then []
        else
          let
            val b = byte i
            val whole =
              if b < 128 then SOME (b, i + 1)
              else if b >= 192 andalso b < 224 then more (i + 1, 1, b - 192)
              else if b >= 224 andalso b < 240 then more (i + 1, 2, b - 224)
              else if b >= 240 andalso b < 248 then more (i + 1, 3, b - 240)
              else NONE
          in
            case whole of
              SOME (c, i) => c :: go i
            | NONE => b :: go (i + 1)
          end
    in go 0
    end

  fun utf8 c =
    let
      val chr = String.str o Char.chr
      fun last k = chr (128 + (c div k) mod 64)
    in
      if c < 0 orelse c >= 0x110000 then raise Fail ("no character has the number " ^ Int.toString c)
      else if c < 128 then chr c
      else if c < 2048 then chr (192 + c div 64) ^ last 1
      else if c < 65536 then chr (224 + c div 4096) ^ last 64 ^ last 1
      else chr (240 + c div 262144) ^ last 4096 ^ last 64 ^ last 1
    end

  fun table ({print, args} : world) : line list =
    [numbers2 ("add", IntInf.+), numbers2 ("sub", IntInf.-), numbers2 ("mul", IntInf.* ), numbers2 ("pow", power),
     numbers2 ("div", over0 (IntInf.div, fn _ => 0)), numbers2 ("mod", over0 (IntInf.mod, fn a => a)),
     numbers2 ("quot", over0 (IntInf.quot, fn _ => 0)), numbers2 ("rem", over0 (IntInf.rem, fn a => a)),
     numbers2 ("ediv", over0 (ediv, fn _ => 0)), numbers2 ("emod", over0 (emod, fn a => a)),
     numbers2 ("gcd", gcd), numbers2 ("and", IntInf.andb), numbers2 ("or", IntInf.orb), numbers2 ("xor", IntInf.xorb),
     numbers2 ("shl", fn (a, b) => IntInf.<< (a, word b)), numbers2 ("shr", fn (a, b) => IntInf.~>> (a, word b)),
     numbers1 ("neg", IntInf.~), numbers1 ("not", IntInf.notb),
     numbers1 ("log2", fn n => if n <= 0 then 0 else IntInf.fromInt (IntInf.log2 n)), numbers1 ("convert", fn n => n),
     numbersTest ("eq", op =), numbersTest ("lt", IntInf.<), numbersTest ("le", IntInf.<=),
     ("number.text", 1, fn at => one (fn a => aText at (String.map (fn #"~" => #"-" | c => c) (IntInf.toString (num a))))),
     ("text.append", 2, fn at => two (fn (a, b) => aText at (text a ^ text b))),
     ("text.size", 1, fn (m, t) => one (fn a => number m t (IntInf.fromInt (String.size (text a))))),
     ("text.byte", 2, fn (m, t) => two (fn (a, b) =>
        number m t (if num b < 0 orelse num b >= IntInf.fromInt (String.size (text a)) then 0
                    else IntInf.fromInt (Char.ord (String.sub (text a, small b)))))),
     ("text.slice", 3, fn at => three (fn (a, from, n) =>
        let
          val size = IntInf.fromInt (String.size (text a))
          val from = IntInf.max (0, IntInf.min (num from, size))
          val n = IntInf.max (0, IntInf.min (num n, size - from))
        in aText at (String.substring (text a, IntInf.toInt from, IntInf.toInt n))
        end)),
     ("text.eq", 2, fn (m, t) => two (fn (a, b) => truth m t (text a = text b))),
     ("text.lt", 2, fn (m, t) => two (fn (a, b) => truth m t (String.< (text a, text b)))),
     ("text.chars", 1, fn (m, t) => one (fn a =>
        case #2 (BoxTypes.declared (types m) t) of
          [u] => list m t (map (fn c => number m u (IntInf.fromInt c)) (chars (text a)))
        | _ => raise Mismatch)),
     ("text.ofChars", 1, fn at => one (fn a => aText at (String.concat (map (utf8 o small) (ofList a))))),
     ("array.make", 2, fn (m, t) => two (fn (n, v) =>
        Vector {ty = named m t, elements = Vector.tabulate (small n, fn _ => v), default = NONE})),
     ("array.size", 1, fn (m, t) => one (fn a => number m t (IntInf.fromInt (Vector.length (#2 (array a)))))),
     ("array.get", 2, fn _ => two (fn (a, i) =>
        let val (_, elements, default) = array a
        in
          if num i >= 0 andalso num i < IntInf.fromInt (Vector.length elements) then Vector.sub (elements, small i)
          else
            case default of
              SOME v => v
            | NONE => raise Fail ("the element " ^ IntInf.toString (num i) ^ " of an array of " ^ Int.toString (Vector.length elements))
        end)),
     ("array.set", 3, fn _ => three (fn (a, i, v) =>
        let val (ty, elements, default) = array a
        in
          if num i >= 0 andalso num i < IntInf.fromInt (Vector.length elements) then
            Vector {ty = ty, elements = Vector.update (elements, small i, v), default = default}
          else a
        end)),
     ("array.push", 2, fn _ => two (fn (a, v) =>
        let val (ty, elements, default) = array a
        in Vector {ty = ty, elements = Vector.concat [elements, Vector.fromList [v]], default = default}
        end)),
     ("array.pop", 1, fn _ => one (fn a =>
        let val (ty, elements, default) = array a
        in
          Vector {ty = ty, default = default,
                  elements = VectorSlice.vector (VectorSlice.slice (elements, 0, SOME (Int.max (0, Vector.length elements - 1))))}
        end)),
     ("array.list", 1, fn (m, t) => one (fn a => list m t (Vector.foldr (op ::) [] (#2 (array a))))),
     ("array.ofList", 1, fn (m, t) => one (fn a => Vector {ty = named m t, elements = Vector.fromList (ofList a), default = NONE})),
     reals2 ("add", Real.+), reals2 ("sub", Real.-), reals2 ("mul", Real.* ), reals2 ("div", Real./),
     reals1 ("neg", Real.~), reals1 ("sqrt", Math.sqrt),
     ("real.ofNumber", 1, fn (m, t) => one (fn a => Real {ty = named m t, value = Real.fromLargeInt (num a)})),
     ("real.floor", 1, fn (m, t) => one (fn a =>
        number m t (if Real.isFinite (real a) then Real.toLargeInt IEEEReal.TO_NEGINF (real a) else 0))),
     realsTest ("eq", Real.==), realsTest ("lt", Real.<), realsTest ("le", Real.<=),
     ("io.print", 1, fn (m, t) => one (fn a => (print (text a); nothing m t))),
     ("io.args", 0, fn (m, t) => fn _ =>
        case #2 (BoxTypes.declared (types m) t) of
          [u] => list m t (map (aText (m, u)) args)
        | _ => raise Mismatch)]

  val symbols = map #1 (table {print = fn _ => (), args = []})

  fun externs world =
    let val lines = StringMap.fromList (map (fn line as (name, _, _) => (name, line)) (table world))
    in
      fn m => fn {symbol, ty} =>
        Option.map
          (fn (_, arity, f) =>
             {arity = arity, run = fn vs =>
                Return (f (m, result m arity ty) vs)
                handle Mismatch => Refuse ("it is given " ^ String.concatWith " and " (map show vs))
                     | Fail why => Refuse why})
          (StringMap.find (lines, symbol))
    end
end
