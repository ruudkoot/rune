(* Coxeter systems, Cartan matrices, Coxeter matrices, Coxeter graphs, and
   Dynkin diagrams (`H105`).

   Parses and canonicalizes finite crystallographic (`A_n..G_2`),
   non-crystallographic (`H_3`, `H_4`, `I_2(m)`), affine (`A_n~..G_2~`),
   twisted, non-reduced (`BC_n`), and direct-sum Cartan names, computes exact
   Cartan/Coxeter matrices, diagrams, symmetrizers, highest roots, Coxeter
   numbers, exponents, diagram automorphisms, and classifies arbitrary Cartan
   or Coxeter matrices back to canonical Cartan names.

   Implements: CARTAN *)
structure Cartan :> CARTAN =
struct
  structure E = MathError

  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  datatype family =
      A
    | B
    | C
    | D
    | E
    | F
    | G
    | H
    | I
    | BC
    | T

  datatype kind =
      Finite
    | Affine
    | Indefinite

  type component = {
    family : family,
    rank : int,
    twist : int,
    isAffine : bool,
    dihedralOrder : int option
  }

  type cartan_name = component list

  type coxeter_edge = {
    src : int,
    dst : int,
    weight : int
  }

  type coxeter_graph = {
    rank : int,
    edges : coxeter_edge list
  }

  type dynkin_edge = {
    src : int,
    dst : int,
    multiplicity : int
  }

  type dynkin_diagram = {
    rank : int,
    edges : dynkin_edge list
  }

  (* Internal per-component classification result with Bourbaki-to-actual vertex mapping. *)
  type comp_info = {
    comp : component option, (* NONE for unclassified Indefinite *)
    kind : kind,
    vertices : int vector,   (* 0-based indices in ambient matrix, ordered in Bourbaki order when classified *)
    isReduced : bool
  }

  type t = {
    rank : int,
    cartanOpt : IntMat.t option,
    coxeter : IntMat.t,
    components : comp_info list,
    nameList : cartan_name,
    reduced : bool
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val zm1 : IntInf.int = IntInf.fromInt ~1
  val zm2 : IntInf.int = IntInf.fromInt ~2
  val zm3 : IntInf.int = IntInf.fromInt ~3
  val zm4 : IntInf.int = IntInf.fromInt ~4

  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  fun famOrder (f : family) : int =
    case f of
      A => 0 | B => 1 | C => 2 | D => 3 | E => 4 | F => 5
    | G => 6 | H => 7 | I => 8 | BC => 9 | T => 10

  fun famToString (f : family) : string =
    case f of
      A => "A" | B => "B" | C => "C" | D => "D" | E => "E" | F => "F"
    | G => "G" | H => "H" | I => "I" | BC => "BC" | T => "T"

  fun cmpOptInt (NONE, NONE) = EQUAL
    | cmpOptInt (NONE, SOME _) = LESS
    | cmpOptInt (SOME _, NONE) = GREATER
    | cmpOptInt (SOME a, SOME b) = Int.compare (a, b)

  fun cmpBool (false, false) = EQUAL
    | cmpBool (false, true) = LESS
    | cmpBool (true, false) = GREATER
    | cmpBool (true, true) = EQUAL

  fun cmpComponent (c1 : component, c2 : component) : order =
    case cmpBool (#isAffine c1, #isAffine c2) of
      EQUAL =>
        (case Int.compare (famOrder (#family c1), famOrder (#family c2)) of
           EQUAL =>
             (case Int.compare (#rank c1, #rank c2) of
                EQUAL =>
                  (case Int.compare (#twist c1, #twist c2) of
                     EQUAL => cmpOptInt (#dihedralOrder c1, #dihedralOrder c2)
                   | ord => ord)
              | ord => ord)
         | ord => ord)
    | ord => ord

  (* ---- Validation and canonicalization of Cartan component specs ---- *)

  fun validateComponent (oper : string) (c : component) : unit =
    let
      val fam = #family c
      val r = #rank c
      val tw = #twist c
      val aff = #isAffine c
      val dih = #dihedralOrder c
      fun bad msg = E.raiseError (E.Domain, oper, msg)
      val () =
        if tw <> 1 andalso tw <> 2 andalso tw <> 3 then
          bad ("invalid twist order " ^ Int.toString tw)
        else ()
      val () =
        case fam of
          I =>
            (case dih of
               NONE => bad "dihedral family I requires dihedralOrder SOME m"
             | SOME m =>
                 if r <> 2 orelse m < 3 orelse tw <> 1 orelse aff then
                   bad "invalid dihedral I_2(m) specification"
                 else ())
        | _ =>
            (case dih of
               SOME _ => bad "dihedralOrder is only valid for family I"
             | NONE => ())
    in
      case fam of
        A =>
          if r < 1 then bad "type A requires rank >= 1"
          else if tw = 1 then ()
          else if tw = 2 andalso r >= 2 then ()
          else bad "invalid twist for type A"
      | B =>
          if r < 1 then bad "type B requires rank >= 1"
          else if tw = 1 then ()
          else if tw = 2 andalso r = 2 andalso not aff then ()
          else bad "invalid twist for type B"
      | C =>
          if r < 1 then bad "type C requires rank >= 1"
          else if tw = 1 then ()
          else bad "invalid twist for type C"
      | D =>
          if r < 3 then bad "type D requires rank >= 3"
          else if tw = 1 then ()
          else if tw = 2 andalso r >= 3 then ()
          else if tw = 3 andalso r = 4 then ()
          else bad "invalid twist for type D"
      | E =>
          if r <> 6 andalso r <> 7 andalso r <> 8 then bad "type E requires rank 6, 7, or 8"
          else if tw = 1 then ()
          else if tw = 2 andalso r = 6 then ()
          else bad "invalid twist for type E"
      | F =>
          if r <> 4 then bad "type F requires rank 4"
          else if tw = 1 then ()
          else if tw = 2 andalso not aff then ()
          else bad "invalid twist for type F"
      | G =>
          if r <> 2 then bad "type G requires rank 2"
          else if tw = 1 then ()
          else if tw = 2 andalso not aff then ()
          else bad "invalid twist for type G"
      | H =>
          if (r <> 3 andalso r <> 4) orelse tw <> 1 orelse aff then
            bad "type H requires finite untwisted rank 3 or 4"
          else ()
      | I => ()
      | BC =>
          if r < 1 orelse tw <> 1 orelse aff then
            bad "type BC requires finite untwisted rank >= 1"
          else ()
      | T =>
          if r < 0 orelse tw <> 1 orelse aff then
            bad "type T requires finite untwisted rank >= 0"
          else ()
    end

  fun canonicalizeComponent (c : component) : component =
    let
      val () = validateComponent "Cartan.canonicalizeName" c
      val fam = #family c
      val r = #rank c
      val tw = #twist c
      val aff = #isAffine c
      val dih = #dihedralOrder c
    in
      case (fam, r, tw, aff, dih) of
        (B, 1, 1, _, NONE) => {family = A, rank = 1, twist = 1, isAffine = aff, dihedralOrder = NONE}
      | (C, 1, 1, _, NONE) => {family = A, rank = 1, twist = 1, isAffine = aff, dihedralOrder = NONE}
      | (C, 2, 1, false, NONE) => {family = B, rank = 2, twist = 1, isAffine = false, dihedralOrder = NONE}
      | (C, 2, 1, true, NONE) => {family = B, rank = 2, twist = 1, isAffine = true, dihedralOrder = NONE}
      | (D, 3, _, false, NONE) => {family = A, rank = 3, twist = tw, isAffine = false, dihedralOrder = NONE}
      | (D, 3, 1, true, NONE) => {family = A, rank = 3, twist = 1, isAffine = true, dihedralOrder = NONE}
      | (I, 2, 1, false, SOME 3) => {family = A, rank = 2, twist = 1, isAffine = false, dihedralOrder = NONE}
      | (I, 2, 1, false, SOME 4) => {family = B, rank = 2, twist = 1, isAffine = false, dihedralOrder = NONE}
      | (I, 2, 1, false, SOME 6) => {family = G, rank = 2, twist = 1, isAffine = false, dihedralOrder = NONE}
      | _ => c
    end

  fun canonicalizeName (cs : cartan_name) : cartan_name =
    ListSort.sort cmpComponent (List.map canonicalizeComponent cs)

  (* ---- Parsing and formatting Cartan names ---- *)

  fun formatComponent (c : component) : string =
    let
      val twStr = if #twist c > 1 then Int.toString (#twist c) else ""
      val base =
        case (#family c, #dihedralOrder c) of
          (I, SOME m) => "I2(" ^ Int.toString m ^ ")"
        | _ => famToString (#family c) ^ Int.toString (#rank c)
      val affStr = if #isAffine c then "~" else ""
    in
      twStr ^ base ^ affStr
    end

  fun formatName (cs : cartan_name) : string =
    String.concatWith " " (List.map formatComponent cs)

  fun splitTokens (s : string) : string list =
    let
      val n = String.size s
      fun isSep ch = ch = #" " orelse ch = #"\t" orelse ch = #"\n" orelse ch = #"\r"
                     orelse ch = #"+" orelse ch = #","
      fun loop i acc =
        if i >= n then List.rev acc
        else if isSep (String.sub (s, i)) then loop (i + 1) acc
        else
          let
            fun scan j =
              if j >= n orelse isSep (String.sub (s, j)) then j
              else scan (j + 1)
            val j = scan i
          in
            loop j (String.substring (s, i, j - i) :: acc)
          end
    in
      loop 0 []
    end

  fun parseComponentToken (tok : string) : component =
    let
      val n = String.size tok
      fun bad () = E.raiseError (E.Domain, "Cartan.parseName", "invalid Cartan token: " ^ tok)
      fun sub i = if i < n then SOME (String.sub (tok, i)) else NONE
      fun isDigit ch = ch >= #"0" andalso ch <= #"9"
      fun readInt i =
        let
          fun go j acc =
            case sub j of
              SOME ch =>
                if isDigit ch then
                  go (j + 1) (acc * 10 + (Char.ord ch - Char.ord #"0"))
                else (acc, j)
            | NONE => (acc, j)
        in
          case sub i of
            SOME ch => if isDigit ch then go i 0 else bad ()
          | NONE => bad ()
        end
      (* Optional leading ^twist or twist digit *)
      val (twist0, i0) =
        case sub 0 of
          SOME #"^" =>
            let val (t, j) = readInt 1 in (t, j) end
        | SOME ch =>
            if isDigit ch then
              let val (t, j) = readInt 0 in (t, j) end
            else (1, 0)
        | NONE => bad ()
      (* Family letters *)
      val (fam, i1) =
        case (sub i0, sub (i0 + 1)) of
          (SOME #"B", SOME #"C") => (BC, i0 + 2)
        | (SOME #"b", SOME #"c") => (BC, i0 + 2)
        | (SOME #"A", _) => (A, i0 + 1)
        | (SOME #"a", _) => (A, i0 + 1)
        | (SOME #"B", _) => (B, i0 + 1)
        | (SOME #"b", _) => (B, i0 + 1)
        | (SOME #"C", _) => (C, i0 + 1)
        | (SOME #"c", _) => (C, i0 + 1)
        | (SOME #"D", _) => (D, i0 + 1)
        | (SOME #"d", _) => (D, i0 + 1)
        | (SOME #"E", _) => (E, i0 + 1)
        | (SOME #"e", _) => (E, i0 + 1)
        | (SOME #"F", _) => (F, i0 + 1)
        | (SOME #"f", _) => (F, i0 + 1)
        | (SOME #"G", _) => (G, i0 + 1)
        | (SOME #"g", _) => (G, i0 + 1)
        | (SOME #"H", _) => (H, i0 + 1)
        | (SOME #"h", _) => (H, i0 + 1)
        | (SOME #"I", _) => (I, i0 + 1)
        | (SOME #"i", _) => (I, i0 + 1)
        | (SOME #"T", _) => (T, i0 + 1)
        | (SOME #"t", _) => (T, i0 + 1)
        | _ => bad ()
      (* Optional underscore *)
      val i2 = case sub i1 of SOME #"_" => i1 + 1 | _ => i1
      val (rk, i3) = readInt i2
      (* Optional dihedral parameter (m) *)
      val (dih, i4) =
        case (fam, sub i3) of
          (I, SOME #"(") =>
            let
              val (m, j) = readInt (i3 + 1)
            in
              case sub j of
                SOME #")" => (SOME m, j + 1)
              | _ => bad ()
            end
        | _ => (NONE, i3)
      (* Optional affine suffix ~ or ^(k) *)
      val (twist, isAff, i5) =
        case sub i4 of
          NONE => (twist0, false, i4)
        | SOME #"~" => (twist0, true, i4 + 1)
        | SOME #"^" =>
            (case sub (i4 + 1) of
               SOME #"(" =>
                 let
                   val (k, j) = readInt (i4 + 2)
                 in
                   case sub j of
                     SOME #")" =>
                       if twist0 <> 1 then bad ()
                       else (k, true, j + 1)
                   | _ => bad ()
                 end
             | _ => bad ())
        | _ => bad ()
      val () = if i5 <> n then bad () else ()
      val comp : component = {
        family = fam,
        rank = rk,
        twist = twist,
        isAffine = isAff,
        dihedralOrder = dih
      }
      val () = validateComponent "Cartan.parseName" comp
    in
      comp
    end

  fun parseName (text : string) : cartan_name =
    let
      val toks = splitTokens text
    in
      if List.null toks then
        E.raiseError (E.Domain, "Cartan.parseName", "empty Cartan name")
      else
        List.map parseComponentToken toks
    end

  (* ---- Validation and conversions of Cartan / Coxeter matrices ---- *)

  fun isCartanMatrix (mat : IntMat.t) : bool =
    let
      val r = IntMat.rows mat
      val c = IntMat.cols mat
    in
      if r <> c then false
      else
        let
          fun checkRow i =
            if i >= r then true
            else
              let
                fun checkCol j =
                  if j >= r then true
                  else
                    let
                      val a = IntMat.sub (mat, i, j)
                      val b = IntMat.sub (mat, j, i)
                    in
                      if i = j then
                        a = z2 andalso checkCol (j + 1)
                      else
                        IntInf.<= (a, z0)
                        andalso ((a = z0) = (b = z0))
                        andalso checkCol (j + 1)
                    end
              in
                checkCol 0 andalso checkRow (i + 1)
              end
        in
          checkRow 0
        end
    end

  fun isCoxeterMatrix (mat : IntMat.t) : bool =
    let
      val r = IntMat.rows mat
      val c = IntMat.cols mat
    in
      if r <> c then false
      else
        let
          fun checkRow i =
            if i >= r then true
            else
              let
                fun checkCol j =
                  if j >= r then true
                  else
                    let
                      val a = IntMat.sub (mat, i, j)
                      val b = IntMat.sub (mat, j, i)
                    in
                      if i = j then
                        a = z1 andalso checkCol (j + 1)
                      else
                        a = b
                        andalso (a = z0 orelse IntInf.>= (a, z2))
                        andalso checkCol (j + 1)
                    end
              in
                checkCol 0 andalso checkRow (i + 1)
              end
        in
          checkRow 0
        end
    end

  fun cartanToCoxeterMatrix (mat : IntMat.t) : IntMat.t =
    if not (isCartanMatrix mat) then
      E.raiseError (E.Domain, "Cartan.cartanToCoxeterMatrix", "matrix is not a generalized Cartan matrix")
    else
      let
        val n = IntMat.rows mat
        fun entry (i, j) =
          if i = j then z1
          else
            let
              val p = IntInf.* (IntMat.sub (mat, i, j), IntMat.sub (mat, j, i))
            in
              if p = z0 then z2
              else if p = z1 then zi 3
              else if p = z2 then zi 4
              else if p = zi 3 then zi 6
              else z0
            end
      in
        IntMat.tabulate (n, n, entry)
      end

  (* ---- Symmetrizer computation (exact positive integer diagonal D with D * C symmetric) ---- *)

  fun computeSymmetrizer (cmat : IntMat.t) : IntInf.int vector option =
    let
      val n = IntMat.rows cmat
      fun gcdI (a, b) = Rational.gcd (a, b)
      fun lcmI (a, b) =
        if a = z0 orelse b = z0 then z0
        else IntInf.abs (IntInf.* (IntInf.quot (a, gcdI (a, b)), b))

      (* Assign rational ratios d[j] = d[i] * C[i,j] / C[j,i] via BFS per component *)
      fun solveComp (start : int, assigned : Rational.t option vector) : Rational.t option vector option =
        let
          fun setVec (v, idx, x) =
            Vector.tabulate (Vector.length v, fn k => if k = idx then x else Vector.sub (v, k))
          val init = setVec (assigned, start, SOME Rational.one)
          fun bfs ([], arr) = SOME arr
            | bfs (u :: qs, arr) =
                let
                  val du = valOf (Vector.sub (arr, u))
                  fun scan (v, qAcc, arrAcc) =
                    if v >= n then SOME (qAcc, arrAcc)
                    else if u = v then scan (v + 1, qAcc, arrAcc)
                    else
                      let
                        val cuv = IntMat.sub (cmat, u, v)
                        val cvu = IntMat.sub (cmat, v, u)
                      in
                        if cuv = z0 then scan (v + 1, qAcc, arrAcc)
                        else
                          let
                            (* d[u] * C[u,v] = d[v] * C[v,u] => d[v] = d[u] * C[u,v] / C[v,u] *)
                            val ratio = Rational.make (cuv, cvu)
                            val dv = Rational.* (du, ratio)
                          in
                            case Vector.sub (arrAcc, v) of
                              NONE => scan (v + 1, v :: qAcc, setVec (arrAcc, v, SOME dv))
                            | SOME prev =>
                                if prev = dv then scan (v + 1, qAcc, arrAcc)
                                else NONE
                          end
                      end
                in
                  case scan (0, qs, arr) of
                    NONE => NONE
                  | SOME (qs', arr') => bfs (qs', arr')
                end
        in
          bfs ([start], init)
        end

      fun fillAll (i, arr) =
        if i >= n then SOME arr
        else
          case Vector.sub (arr, i) of
            SOME _ => fillAll (i + 1, arr)
          | NONE =>
              (case solveComp (i, arr) of
                 NONE => NONE
               | SOME arr' => fillAll (i + 1, arr'))
    in
      case fillAll (0, Vector.tabulate (n, fn _ => NONE)) of
        NONE => NONE
      | SOME ratsOpt =>
          let
            val rats = Vector.map valOf ratsOpt
            (* Normalize each connected component separately? Clearing global denominator then dividing by component gcd keeps entries minimal! *)
            val denom =
              Vector.foldl (fn (r, acc) => lcmI (acc, Rational.den r)) z1 rats
            val ints =
              Vector.map (fn r => IntInf.* (Rational.num r, IntInf.quot (denom, Rational.den r))) rats
            val g = Vector.foldl (fn (x, acc) => gcdI (acc, x)) z0 ints
            val res =
              if g = z0 orelse g = z1 then ints
              else Vector.map (fn x => IntInf.quot (x, g)) ints
          in
            SOME res
          end
    end

  (* ---- Standard Bourbaki Cartan / Coxeter matrix builders for irreducible components ---- *)

  fun mkFiniteCartanMatrix (fam : family, r : int) : IntMat.t option =
    let
      fun fromPairs (n, edges : (int * int * IntInf.int * IntInf.int) list) =
        let
          fun entry (i, j) =
            if i = j then z2
            else
              let
                fun find [] = z0
                  | find ((u, v, a, b) :: es) =
                      if i = u andalso j = v then a
                      else if i = v andalso j = u then b
                      else find es
              in
                find edges
              end
        in
          SOME (IntMat.tabulate (n, n, entry))
        end
      fun chainEdges n =
        List.tabulate (if n > 1 then n - 1 else 0, fn i => (i, i + 1, zm1, zm1))
    in
      case fam of
        A => fromPairs (r, chainEdges r)
      | B =>
          if r = 1 then fromPairs (1, [])
          else
            fromPairs (r,
              List.tabulate (r - 2, fn i => (i, i + 1, zm1, zm1))
              @ [(r - 2, r - 1, zm2, zm1)])
      | C =>
          if r = 1 then fromPairs (1, [])
          else
            fromPairs (r,
              List.tabulate (r - 2, fn i => (i, i + 1, zm1, zm1))
              @ [(r - 2, r - 1, zm1, zm2)])
      | D =>
          if r = 3 then
            (* D3: 1-2, 1-3 (isomorphic to A3 with branch at 1) *)
            fromPairs (3, [(0, 1, zm1, zm1), (0, 2, zm1, zm1)])
          else
            fromPairs (r,
              List.tabulate (r - 3, fn i => (i, i + 1, zm1, zm1))
              @ [(r - 3, r - 2, zm1, zm1), (r - 3, r - 1, zm1, zm1)])
      | E =>
          (* Bourbaki numbering: 1-3-4-5-6(-7-8) and 2-4 (0-based: 0-2-3-4-5(-6-7), 1-3) *)
          let
            val base = [(0, 2, zm1, zm1), (1, 3, zm1, zm1), (2, 3, zm1, zm1),
                        (3, 4, zm1, zm1), (4, 5, zm1, zm1)]
            val extra =
              if r = 6 then []
              else if r = 7 then [(5, 6, zm1, zm1)]
              else [(5, 6, zm1, zm1), (6, 7, zm1, zm1)]
          in
            fromPairs (r, base @ extra)
          end
      | F =>
          (* Bourbaki numbering: 1 - 2 => 3 - 4 (0-based: 0-1 => 2-3, C_{1,2} = -2, C_{2,1} = -1) *)
          fromPairs (4, [(0, 1, zm1, zm1), (1, 2, zm2, zm1), (2, 3, zm1, zm1)])
      | G =>
          (* Bourbaki numbering: alpha_1 short, alpha_2 long: C_{0,1} = -1, C_{1,0} = -3 *)
          fromPairs (2, [(0, 1, zm1, zm3)])
      | BC => mkFiniteCartanMatrix (B, r)
      | T => SOME (IntMat.zero (0, 0))
      | H => NONE
      | I => NONE
    end

  fun highestRootCanonical (fam : family, r : int) : IntInf.int vector option =
    case fam of
      A => SOME (Vector.tabulate (r, fn _ => z1))
    | B =>
        if r = 1 then SOME (Vector.fromList [z1])
        else SOME (Vector.tabulate (r, fn i => if i = 0 then z1 else z2))
    | C =>
        if r = 1 then SOME (Vector.fromList [z1])
        else SOME (Vector.tabulate (r, fn i => if i = r - 1 then z1 else z2))
    | D =>
        if r = 3 then SOME (Vector.fromList [z1, z1, z1])
        else
          SOME (Vector.tabulate (r, fn i =>
            if i = 0 orelse i >= r - 2 then z1 else z2))
    | E =>
        if r = 6 then SOME (Vector.fromList (List.map zi [1, 2, 2, 3, 2, 1]))
        else if r = 7 then SOME (Vector.fromList (List.map zi [2, 2, 3, 4, 3, 2, 1]))
        else SOME (Vector.fromList (List.map zi [2, 3, 4, 6, 5, 4, 3, 2]))
    | F => SOME (Vector.fromList (List.map zi [2, 3, 4, 2]))
    | G => SOME (Vector.fromList (List.map zi [3, 2]))
    | BC => SOME (Vector.tabulate (r, fn _ => z2))
    | _ => NONE

  fun highestShortRootCanonical (fam : family, r : int) : IntInf.int vector option =
    case fam of
      B => SOME (Vector.tabulate (r, fn _ => z1))
    | C =>
        if r = 1 then SOME (Vector.fromList [z1])
        else SOME (Vector.tabulate (r, fn i => if i = 0 orelse i = r - 1 then z1 else z2))
    | F => SOME (Vector.fromList (List.map zi [1, 2, 3, 2]))
    | G => SOME (Vector.fromList (List.map zi [2, 1]))
    | BC => SOME (Vector.tabulate (r, fn _ => z1))
    | _ => highestRootCanonical (fam, r)

  fun mkUntwistedAffineCartan (fam : family, r : int) : IntMat.t =
    let
      val cFin = valOf (mkFiniteCartanMatrix (fam, r))
      val theta = valOf (highestRootCanonical (fam, r))
      val sym = valOf (computeSymmetrizer cFin)
      (* d_theta = min_k sym[k] since theta is always a long root *)
      val dTheta = Vector.foldl (fn (x, acc) => if IntInf.< (x, acc) then x else acc) (Vector.sub (sym, 0)) sym
      val n = r + 1
      fun dotThetaCol j =
        let
          fun loop k acc =
            if k >= r then acc
            else loop (k + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (theta, k), IntMat.sub (cFin, k, j))))
        in
          loop 0 z0
        end
      (* Place finite nodes at 0..r-1 and affine node alpha_0 = -theta at index r *)
      fun entry (i, j) =
        if i < r andalso j < r then IntMat.sub (cFin, i, j)
        else if i = r andalso j = r then z2
        else if i = r then IntInf.~ (dotThetaCol j)
        else
          let
            val c0i = IntInf.~ (dotThetaCol i)
            val di = Vector.sub (sym, i)
          in
            IntInf.quot (IntInf.* (c0i, dTheta), di)
          end
    in
      IntMat.tabulate (n, n, entry)
    end

  fun mkTwistedAffineCartan (fam : family, r : int, tw : int) : IntMat.t =
    let
      fun fromPairs (n, edges : (int * int * IntInf.int * IntInf.int) list) =
        let
          fun entry (i, j) =
            if i = j then z2
            else
              let
                fun find [] = z0
                  | find ((u, v, a, b) :: es) =
                      if i = u andalso j = v then a
                      else if i = v andalso j = u then b
                      else find es
              in
                find edges
              end
        in
          IntMat.tabulate (n, n, entry)
        end
    in
      case (fam, tw) of
        (A, 2) =>
          if r = 2 then
            (* A_2^(2): 2x2 matrix [[2, -4], [-1, 2]] *)
            fromPairs (2, [(0, 1, zm4, zm1)])
          else if r mod 2 = 0 then
            (* A_{2l}^(2), l = r div 2 >= 2, size l + 1: 0 => 1 - ... - (l-1) => l *)
            let
              val l = r div 2
              val mid = List.tabulate (l - 2, fn i => (i + 1, i + 2, zm1, zm1))
            in
              fromPairs (l + 1, (0, 1, zm2, zm1) :: mid @ [(l - 1, l, zm2, zm1)])
            end
          else
            (* A_{2l-1}^(2), l = (r + 1) div 2 >= 2, dual of B_l~ *)
            IntMat.transpose (mkUntwistedAffineCartan (B, (r + 1) div 2))
      | (D, 2) =>
          (* D_{l+1}^(2), l = r - 1 >= 2, dual of C_l~ *)
          IntMat.transpose (mkUntwistedAffineCartan (C, r - 1))
      | (D, 3) =>
          (* D_4^(3), dual of G_2~ *)
          IntMat.transpose (mkUntwistedAffineCartan (G, 2))
      | (E, 2) =>
          (* E_6^(2), dual of F_4~ *)
          IntMat.transpose (mkUntwistedAffineCartan (F, 4))
      | _ => E.raiseError (E.Domain, "Cartan.fromName", "unsupported twisted affine type")
    end

  fun mkComponentMatrices (c : component) : IntMat.t option * IntMat.t =
    let
      val () = validateComponent "Cartan.fromName" c
      val fam = #family c
      val r = #rank c
      val tw = #twist c
      val aff = #isAffine c
      val dih = #dihedralOrder c
    in
      if aff then
        let
          val cm =
            if tw = 1 then mkUntwistedAffineCartan (fam, r)
            else mkTwistedAffineCartan (fam, r, tw)
        in
          (SOME cm, cartanToCoxeterMatrix cm)
        end
      else
        case fam of
          H =>
            let
              fun entry (i, j) =
                if i = j then z1
                else if (i = 0 andalso j = 1) orelse (i = 1 andalso j = 0) then zi 5
                else if Int.abs (i - j) = 1 then zi 3
                else z2
            in
              (NONE, IntMat.tabulate (r, r, entry))
            end
        | I =>
            let
              val m = valOf dih
              val cox = IntMat.fromRows (Vector.fromList [
                Vector.fromList [z1, zi m],
                Vector.fromList [zi m, z1]
              ])
              val cOpt =
                if m = 3 then mkFiniteCartanMatrix (A, 2)
                else if m = 4 then mkFiniteCartanMatrix (B, 2)
                else if m = 6 then mkFiniteCartanMatrix (G, 2)
                else NONE
            in
              (cOpt, cox)
            end
        | _ =>
            let
              val cm = valOf (mkFiniteCartanMatrix (fam, r))
            in
              (SOME cm, cartanToCoxeterMatrix cm)
            end
    end

  (* ---- Graph-theoretic classification of connected Coxeter / Cartan components ---- *)

  fun connectedComponents (cox : IntMat.t) : int list list =
    let
      val n = IntMat.rows cox
      fun bfs (start, visited) =
        let
          fun mark (v, vis) = Vector.tabulate (n, fn i => if i = v then true else Vector.sub (vis, i))
          fun loop ([], acc, vis) = (ListSort.sort Int.compare acc, vis)
            | loop (u :: qs, acc, vis) =
                let
                  fun scan (v, qAcc, vAcc) =
                    if v >= n then (qAcc, vAcc)
                    else if u <> v andalso not (Vector.sub (vAcc, v))
                            andalso IntMat.sub (cox, u, v) <> z2 then
                      scan (v + 1, v :: qAcc, mark (v, vAcc))
                    else scan (v + 1, qAcc, vAcc)
                  val (qs', vis') = scan (0, qs, vis)
                in
                  loop (qs', u :: acc, vis')
                end
        in
          loop ([start], [], mark (start, visited))
        end
      fun go (i, vis, acc) =
        if i >= n then List.rev acc
        else if Vector.sub (vis, i) then go (i + 1, vis, acc)
        else
          let
            val (comp, vis') = bfs (i, vis)
          in
            go (i + 1, vis', comp :: acc)
          end
    in
      go (0, Vector.tabulate (n, fn _ => false), [])
    end

  (* Classify a single connected component with 0-based vertex list `verts` (sorted). *)
  fun classifyComponent (cOpt : IntMat.t option, cox : IntMat.t, verts : int list) : comp_info =
    let
      val k = List.length verts
      val vVec = Vector.fromList verts
      fun globalIdx i = Vector.sub (vVec, i)
      fun mAt (i, j) = IntInf.toInt (IntMat.sub (cox, globalIdx i, globalIdx j))
      fun cAt (i, j) =
        case cOpt of
          SOME cm => IntInf.toInt (IntMat.sub (cm, globalIdx i, globalIdx j))
        | NONE => 0
      fun mkInfo (compOpt, knd, orderLocal) =
        {
          comp = compOpt,
          kind = knd,
          vertices = Vector.fromList (List.map globalIdx orderLocal),
          isReduced = true
        }
      fun mkComp (fam, r, tw, aff, dih) =
        SOME {family = fam, rank = r, twist = tw, isAffine = aff, dihedralOrder = dih}
      val allLocal = List.tabulate (k, fn i => i)

      (* Build adjacency lists of edges with weight <> 2 *)
      val adj =
        Vector.tabulate (k, fn i =>
          let
            fun scan j acc =
              if j >= k then List.rev acc
              else if i = j then scan (j + 1) acc
              else
                let val w = mAt (i, j)
                in if w <> 2 then scan (j + 1) ((j, w) :: acc) else scan (j + 1) acc
                end
          in
            scan 0 []
          end)
      fun deg i = List.length (Vector.sub (adj, i))
      val edges =
        let
          fun outer i acc =
            if i >= k then List.rev acc
            else
              let
                fun inner j a =
                  if j >= k then a
                  else
                    let val w = mAt (i, j)
                    in if w <> 2 then inner (j + 1) ((i, j, w) :: a) else inner (j + 1) a
                    end
              in
                outer (i + 1) (inner (i + 1) acc)
              end
        in
          outer 0 []
        end
      val numEdges = List.length edges
      val hasInf = List.exists (fn (_, _, w) => w = 0) edges
      val heavyEdges = List.filter (fn (_, _, w) => w <> 3) edges

      (* Walk a path starting from `start`, avoiding `prev`. *)
      fun walkPath (start, prev) =
        let
          val nexts = List.filter (fn (v, _) => v <> prev) (Vector.sub (adj, start))
        in
          case nexts of
            [] => [start]
          | [(nxt, _)] => start :: walkPath (nxt, start)
          | _ => [start]
        end

      (* Walk an arm starting at `node` coming from `parent`, returning list of vertices excluding `parent`. *)
      fun walkArm (node, parent) =
        let
          val nexts = List.filter (fn (v, _) => v <> parent) (Vector.sub (adj, node))
        in
          case nexts of
            [] => [node]
          | [(nxt, _)] => node :: walkArm (nxt, node)
          | _ => [] (* Not a simple arm *)
        end

      (* Check if Cartan arrow on edge (u, v) points u -> v (i.e. |C_{u,v}| > |C_{v,u}|). *)
      fun arrowPoints (u, v) =
        case cOpt of
          NONE => 0 (* undirected *)
        | SOME _ =>
            let
              val a = Int.abs (cAt (u, v))
              val b = Int.abs (cAt (v, u))
            in
              if a > b then 1 else if b > a then ~1 else 0
            end
    in
      if k = 0 then mkInfo (NONE, Finite, [])
      else if k = 1 then mkInfo (mkComp (A, 1, 1, false, NONE), Finite, [0])
      else if k = 2 then
        let
          val w = mAt (0, 1)
        in
          if w = 3 then mkInfo (mkComp (A, 2, 1, false, NONE), Finite, [0, 1])
          else if w = 4 then
            (case cOpt of
               NONE => mkInfo (mkComp (B, 2, 1, false, NONE), Finite, [0, 1])
             | SOME _ =>
                 if Int.abs (cAt (0, 1)) = 2 then
                   mkInfo (mkComp (B, 2, 1, false, NONE), Finite, [0, 1])
                 else
                   mkInfo (mkComp (C, 2, 1, false, NONE), Finite, [0, 1]))
          else if w = 6 then
            (case cOpt of
               NONE => mkInfo (mkComp (G, 2, 1, false, NONE), Finite, [0, 1])
             | SOME _ =>
                 (* Bourbaki G2 has C[0,1] = -1 (short), C[1,0] = -3 (long) *)
                 if Int.abs (cAt (1, 0)) = 3 then
                   mkInfo (mkComp (G, 2, 1, false, NONE), Finite, [0, 1])
                 else
                   mkInfo (mkComp (G, 2, 1, false, NONE), Finite, [1, 0]))
          else if w = 0 then
            (case cOpt of
               NONE => mkInfo (mkComp (A, 1, 1, true, NONE), Affine, [0, 1])
             | SOME _ =>
                 let
                   val p = cAt (0, 1) * cAt (1, 0)
                 in
                   if p = 4 then
                     if cAt (0, 1) = ~2 andalso cAt (1, 0) = ~2 then
                       mkInfo (mkComp (A, 1, 1, true, NONE), Affine, [0, 1])
                     else
                       mkInfo (mkComp (A, 2, 2, true, NONE), Affine, [0, 1])
                   else
                     mkInfo (NONE, Indefinite, allLocal)
                 end)
          else
            (* w >= 5 and w <> 6: finite dihedral I_2(w) *)
            mkInfo (mkComp (I, 2, 1, false, SOME w), Finite, [0, 1])
        end
      else if hasInf then
        mkInfo (NONE, Indefinite, allLocal)
      else if numEdges > k - 1 then
        (* Has a cycle: only affine A_{k-1}~ (a simple k-cycle with all edges weight 3) *)
        if numEdges = k andalso List.null heavyEdges
           andalso List.all (fn i => deg i = 2) allLocal then
          mkInfo (mkComp (A, k - 1, 1, true, NONE), Affine, allLocal)
        else
          mkInfo (NONE, Indefinite, allLocal)
      else
        (* Connected tree on k >= 3 vertices *)
        let
          val branches = List.filter (fn i => deg i >= 3) allLocal
          val leaves = List.filter (fn i => deg i = 1) allLocal
        in
          case heavyEdges of
            [] =>
              (* Simply laced tree *)
              (case branches of
                 [] =>
                   (* Path A_k *)
                   let val path = walkPath (List.hd leaves, ~1)
                   in mkInfo (mkComp (A, k, 1, false, NONE), Finite, path)
                   end
               | [b] =>
                   let
                     val db = deg b
                     val arms = List.map (fn (nbr, _) => walkArm (nbr, b)) (Vector.sub (adj, b))
                     val armsSorted = ListSort.sort (fn (a1, a2) => Int.compare (List.length a1, List.length a2)) arms
                     val lens = List.map List.length armsSorted
                   in
                     if db = 4 andalso lens = [1, 1, 1, 1] then
                       mkInfo (mkComp (D, 4, 1, true, NONE), Affine, allLocal)
                     else if db = 3 then
                       case lens of
                         [1, 1, c] =>
                           (* Finite D_k: Bourbaki ordering is long arm from leaf to b, then the two leaves *)
                           let
                             val arm0 = List.nth (armsSorted, 0)
                             val arm1 = List.nth (armsSorted, 1)
                             val arm2 = List.nth (armsSorted, 2)
                             val ord = List.rev arm2 @ [b] @ arm0 @ arm1
                           in
                             mkInfo (mkComp (D, k, 1, false, NONE), Finite, ord)
                           end
                       | [1, 2, 2] =>
                           (* Finite E_6: Bourbaki [1=leaf_b, 2=short_arm, 3=mid_b, 4=branch, 5=mid_c, 6=leaf_c] *)
                           let
                             val a1 = List.nth (armsSorted, 0) (* [v2] *)
                             val a2 = List.nth (armsSorted, 1) (* [v3, v1] *)
                             val a3 = List.nth (armsSorted, 2) (* [v5, v6] *)
                             val ord = [List.nth (a2, 1), List.nth (a1, 0), List.nth (a2, 0),
                                        b, List.nth (a3, 0), List.nth (a3, 1)]
                           in
                             mkInfo (mkComp (E, 6, 1, false, NONE), Finite, ord)
                           end
                       | [1, 2, 3] =>
                           (* Finite E_7: Bourbaki [1,2,3,4,5,6,7] *)
                           let
                             val a1 = List.nth (armsSorted, 0) (* [v2] *)
                             val a2 = List.nth (armsSorted, 1) (* [v3, v1] *)
                             val a3 = List.nth (armsSorted, 2) (* [v5, v6, v7] *)
                             val ord = [List.nth (a2, 1), List.nth (a1, 0), List.nth (a2, 0),
                                        b, List.nth (a3, 0), List.nth (a3, 1), List.nth (a3, 2)]
                           in
                             mkInfo (mkComp (E, 7, 1, false, NONE), Finite, ord)
                           end
                       | [1, 2, 4] =>
                           (* Finite E_8: Bourbaki [1,2,3,4,5,6,7,8] *)
                           let
                             val a1 = List.nth (armsSorted, 0) (* [v2] *)
                             val a2 = List.nth (armsSorted, 1) (* [v3, v1] *)
                             val a3 = List.nth (armsSorted, 2) (* [v5, v6, v7, v8] *)
                             val ord = [List.nth (a2, 1), List.nth (a1, 0), List.nth (a2, 0),
                                        b, List.nth (a3, 0), List.nth (a3, 1), List.nth (a3, 2), List.nth (a3, 3)]
                           in
                             mkInfo (mkComp (E, 8, 1, false, NONE), Finite, ord)
                           end
                       | [2, 2, 2] => mkInfo (mkComp (E, 6, 1, true, NONE), Affine, allLocal)
                       | [1, 3, 3] => mkInfo (mkComp (E, 7, 1, true, NONE), Affine, allLocal)
                       | [1, 2, 5] => mkInfo (mkComp (E, 8, 1, true, NONE), Affine, allLocal)
                       | _ => mkInfo (NONE, Indefinite, allLocal)
                     else
                       mkInfo (NONE, Indefinite, allLocal)
                   end
               | [b1, b2] =>
                   (* Two branch vertices: affine D_{k-1}~ iff both have deg 3 and each has 2 leaf neighbors *)
                   let
                     fun leafCount b =
                       List.length (List.filter (fn (v, _) => deg v = 1) (Vector.sub (adj, b)))
                   in
                     if deg b1 = 3 andalso deg b2 = 3 andalso leafCount b1 = 2 andalso leafCount b2 = 2 then
                       mkInfo (mkComp (D, k - 1, 1, true, NONE), Affine, allLocal)
                     else
                       mkInfo (NONE, Indefinite, allLocal)
                   end
               | _ => mkInfo (NONE, Indefinite, allLocal))
          | [(u, v, w)] =>
              (* Single heavy edge of weight w >= 4 *)
              (case branches of
                 [] =>
                   (* Path with one heavy edge (u, v) *)
                   let
                     val armU = walkArm (u, v)
                     val armV = walkArm (v, u)
                     val lu = List.length armU
                     val lv = List.length armV
                     val (shortSide, longSide, sNode, lNode) =
                       if lu <= lv then (armU, armV, u, v) else (armV, armU, v, u)
                     val ls = List.length shortSide
                     val ll = List.length longSide
                     (* dir = 1 means arrow points lNode -> sNode (longSide is longer root, shortSide is shorter root) *)
                     val dir = arrowPoints (lNode, sNode)
                   in
                     if w = 4 then
                       if ls = 1 then
                         (* Finite B_k or C_k: Bourbaki ordering puts longSide leaf first, then ..., then sNode last *)
                         let
                           val ord = List.rev longSide @ shortSide
                         in
                           if dir = ~1 then
                             mkInfo (mkComp (C, k, 1, false, NONE), Finite, ord)
                           else
                             mkInfo (mkComp (B, k, 1, false, NONE), Finite, ord)
                         end
                       else if ls = 2 andalso ll = 2 then
                         (* Finite F_4: Bourbaki 1 - 2 => 3 - 4 puts arrow 2 -> 3 *)
                         let
                           val ord =
                             if dir = ~1 then List.rev shortSide @ longSide
                             else List.rev longSide @ shortSide
                         in
                           mkInfo (mkComp (F, 4, 1, false, NONE), Finite, ord)
                         end
                       else if ls = 2 andalso ll = 3 then
                         (* Affine F_4~ (arrow 3-side -> 2-side) or 2E_6~ (arrow 2-side -> 3-side) *)
                         if dir = ~1 then
                           mkInfo (mkComp (E, 6, 2, true, NONE), Affine, allLocal)
                         else
                           mkInfo (mkComp (F, 4, 1, true, NONE), Affine, allLocal)
                       else
                         mkInfo (NONE, Indefinite, allLocal)
                     else if w = 5 then
                       if ls = 1 andalso ll = 2 then
                         (* H_3: Bourbaki 1 -(5)- 2 - 3 puts sNode first! *)
                         mkInfo (mkComp (H, 3, 1, false, NONE), Finite, shortSide @ longSide)
                       else if ls = 1 andalso ll = 3 then
                         (* H_4: Bourbaki 1 -(5)- 2 - 3 - 4 *)
                         mkInfo (mkComp (H, 4, 1, false, NONE), Finite, shortSide @ longSide)
                       else
                         mkInfo (NONE, Indefinite, allLocal)
                     else if w = 6 then
                       if ls = 1 andalso ll = 2 then
                         (* Affine G_2~ (arrow 2-side -> 1-leaf) or 3D_4~ (arrow 1-leaf -> 2-side) *)
                         if dir = ~1 then
                           mkInfo (mkComp (D, 4, 3, true, NONE), Affine, allLocal)
                         else
                           mkInfo (mkComp (G, 2, 1, true, NONE), Affine, allLocal)
                       else
                         mkInfo (NONE, Indefinite, allLocal)
                     else
                       mkInfo (NONE, Indefinite, allLocal)
                   end
               | [b] =>
                   (* One branch vertex + one heavy edge: affine B_{k-1}~ or 2A_{2k-3}~ *)
                   let
                     val leafNbrs = List.filter (fn (x, wt) => deg x = 1 andalso wt = 3) (Vector.sub (adj, b))
                     val isEndLeaf = (deg u = 1) orelse (deg v = 1)
                     val (endLeaf, innerNode) = if deg u = 1 then (u, v) else (v, u)
                   in
                     if w = 4 andalso deg b = 3 andalso List.length leafNbrs = 2 andalso isEndLeaf then
                       let val dir = arrowPoints (innerNode, endLeaf)
                       in
                         if dir = ~1 then
                           mkInfo (mkComp (A, 2 * k - 3, 2, true, NONE), Affine, allLocal)
                         else
                           mkInfo (mkComp (B, k - 1, 1, true, NONE), Affine, allLocal)
                       end
                     else
                       mkInfo (NONE, Indefinite, allLocal)
                   end
               | _ => mkInfo (NONE, Indefinite, allLocal))
          | [(u1, v1, w1), (u2, v2, w2)] =>
              (* Two heavy edges: affine C_{k-1}~, 2D_k~, or 2A_{2(k-1)}~ *)
              if List.null branches andalso w1 = 4 andalso w2 = 4 then
                let
                  val isEnd1 = deg u1 = 1 orelse deg v1 = 1
                  val isEnd2 = deg u2 = 1 orelse deg v2 = 1
                in
                  if isEnd1 andalso isEnd2 then
                    let
                      val (lf1, in1) = if deg u1 = 1 then (u1, v1) else (v1, u1)
                      val (lf2, in2) = if deg u2 = 1 then (u2, v2) else (v2, u2)
                      (* d1 = +1 if arrow points lf1 -> in1 (inward), -1 if outward *)
                      val d1 = arrowPoints (lf1, in1)
                      val d2 = arrowPoints (lf2, in2)
                    in
                      if d1 = ~1 andalso d2 = ~1 then
                        mkInfo (mkComp (D, k, 2, true, NONE), Affine, allLocal)
                      else if (d1 = 1 andalso d2 = ~1) orelse (d1 = ~1 andalso d2 = 1) then
                        mkInfo (mkComp (A, 2 * (k - 1), 2, true, NONE), Affine, allLocal)
                      else
                        mkInfo (mkComp (C, k - 1, 1, true, NONE), Affine, allLocal)
                    end
                  else
                    mkInfo (NONE, Indefinite, allLocal)
                end
              else
                mkInfo (NONE, Indefinite, allLocal)
          | _ => mkInfo (NONE, Indefinite, allLocal)
        end
    end

  fun buildSystem (cOpt : IntMat.t option, cox : IntMat.t, reducedFlag : bool, overrideNamesOpt : cartan_name option) : t =
    let
      val r = IntMat.rows cox
      val cc = connectedComponents cox
      val infos = List.map (fn vs => classifyComponent (cOpt, cox, vs)) cc
      val nameList =
        case overrideNamesOpt of
          SOME ns => ns
        | NONE =>
            if List.all (fn ci => Option.isSome (#comp ci)) infos then
              List.map (fn ci => valOf (#comp ci)) infos
            else []
      val infosFinal =
        case overrideNamesOpt of
          NONE => infos
        | SOME ns =>
            (* Preserve BC/twist metadata if lengths match *)
            let
              val nonToral = List.filter (fn c => #family c <> T) ns
            in
              if List.length nonToral = List.length infos then
                ListPair.map (fn (ci, c) =>
                  {comp = SOME c, kind = #kind ci, vertices = #vertices ci,
                   isReduced = #family c <> BC}) (infos, nonToral)
              else infos
            end
    in
      {
        rank = r,
        cartanOpt = cOpt,
        coxeter = cox,
        components = infosFinal,
        nameList = nameList,
        reduced = reducedFlag
      }
    end

  (* ---- Constructors ---- *)

  fun blockDiagInt (mats : IntMat.t list) : IntMat.t =
    case mats of
      [] => IntMat.zero (0, 0)
    | _ => IntMat.directSum mats

  fun coxeterDirectSum (mats : IntMat.t list) : IntMat.t =
    let
      val total = List.foldl (fn (m, acc) => acc + IntMat.rows m) 0 mats
      val offsets =
        let
          fun loop ([], _, acc) = List.rev acc
            | loop (m :: ms, off, acc) = loop (ms, off + IntMat.rows m, (off, m) :: acc)
        in
          loop (mats, 0, [])
        end
      fun entry (i, j) =
        let
          fun find [] = if i = j then z1 else z2
            | find ((off, m) :: rest) =
                let val sz = IntMat.rows m
                in
                  if i >= off andalso i < off + sz andalso j >= off andalso j < off + sz then
                    IntMat.sub (m, i - off, j - off)
                  else find rest
                end
        in
          find offsets
        end
    in
      IntMat.tabulate (total, total, entry)
    end

  fun fromName (cs : cartan_name) : t =
    let
      val () = List.app (validateComponent "Cartan.fromName") cs
      val nonToral = List.filter (fn c => #family c <> T) cs
      val pairs = List.map mkComponentMatrices nonToral
      val allCryst = List.all (fn (cOpt, _) => Option.isSome cOpt) pairs
      val cOpt =
        if allCryst then SOME (blockDiagInt (List.map (fn (co, _) => valOf co) pairs))
        else NONE
      val cox = coxeterDirectSum (List.map #2 pairs)
      val red = List.all (fn c => #family c <> BC) cs
    in
      buildSystem (cOpt, cox, red, SOME cs)
    end

  fun fromNameString (text : string) : t =
    fromName (parseName text)

  fun fromCartanMatrix (mat : IntMat.t) : t =
    if not (isCartanMatrix mat) then
      if IntMat.rows mat <> IntMat.cols mat then
        E.raiseError (E.DimensionMismatch, "Cartan.fromCartanMatrix", "Cartan matrix must be square")
      else
        E.raiseError (E.Domain, "Cartan.fromCartanMatrix", "invalid generalized Cartan matrix")
    else
      buildSystem (SOME mat, cartanToCoxeterMatrix mat, true, NONE)

  fun isCrystCoxeter (cox : IntMat.t) : bool =
    let
      val n = IntMat.rows cox
      fun checkRow i =
        if i >= n then true
        else
          let
            fun checkCol j =
              if j >= n then true
              else if i = j then checkCol (j + 1)
              else
                let val m = IntInf.toInt (IntMat.sub (cox, i, j))
                in (m = 2 orelse m = 3 orelse m = 4 orelse m = 6 orelse m = 0)
                   andalso checkCol (j + 1)
                end
          in
            checkCol 0 andalso checkRow (i + 1)
          end
    in
      checkRow 0
    end

  fun coxeterToDefaultCartan (cox : IntMat.t) : IntMat.t option =
    if not (isCrystCoxeter cox) then NONE
    else
      let
        val n = IntMat.rows cox
        val cc = connectedComponents cox
        (* Build canonical orientation per component when recognized, else default i < j *)
        val infos = List.map (fn vs => classifyComponent (NONE, cox, vs)) cc
        fun entry (i, j) =
          if i = j then z2
          else
            let
              val m = IntInf.toInt (IntMat.sub (cox, i, j))
            in
              if m = 2 then z0
              else if m = 3 then zm1
              else if m = 0 then zm2
              else if m = 4 then
                (* Check if (i, j) is in a classified B_k or F_4 component to orient canonically *)
                let
                  fun orient [] = if i < j then zm2 else zm1
                    | orient (ci :: rest) =
                        let
                          val vs = #vertices ci
                          val len = Vector.length vs
                          fun posOf v =
                            let
                              fun lp k = if k >= len then NONE else if Vector.sub (vs, k) = v then SOME k else lp (k + 1)
                            in lp 0
                            end
                        in
                          case (posOf i, posOf j) of
                            (SOME pi, SOME pj) =>
                              (* In Bourbaki B_k (k-2 -> k-1) and F_4 (1 -> 2), smaller Bourbaki idx is longer! *)
                              if pi < pj then zm2 else zm1
                          | _ => orient rest
                        end
                in
                  orient infos
                end
              else if m = 6 then
                (* Bourbaki G_2: idx 0 is short, idx 1 is long => C[0,1] = -1, C[1,0] = -3 *)
                if i < j then zm1 else zm3
              else z0
            end
      in
        SOME (IntMat.tabulate (n, n, entry))
      end

  fun fromCoxeterMatrix (mat : IntMat.t) : t =
    if not (isCoxeterMatrix mat) then
      if IntMat.rows mat <> IntMat.cols mat then
        E.raiseError (E.DimensionMismatch, "Cartan.fromCoxeterMatrix", "Coxeter matrix must be square")
      else
        E.raiseError (E.Domain, "Cartan.fromCoxeterMatrix", "invalid Coxeter matrix")
    else
      buildSystem (coxeterToDefaultCartan mat, mat, true, NONE)

  fun fromCoxeterGraph (g : coxeter_graph) : t =
    let
      val r = #rank g
      val () = if r < 0 then E.raiseError (E.Domain, "Cartan.fromCoxeterGraph", "negative rank") else ()
      val () =
        List.app (fn {src, dst, weight} =>
          if src < 1 orelse src > r orelse dst < 1 orelse dst > r orelse src = dst then
            E.raiseError (E.Domain, "Cartan.fromCoxeterGraph", "edge vertex out of range")
          else if weight <> 0 andalso weight < 3 then
            E.raiseError (E.Domain, "Cartan.fromCoxeterGraph", "Coxeter edge weight must be 0 or >= 3")
          else ()) (#edges g)
      fun checkDups [] = ()
        | checkDups ({src, dst, ...} :: rest) =
            let
              val (a, b) = if src < dst then (src, dst) else (dst, src)
              val dup = List.exists (fn {src = s2, dst = d2, ...} =>
                let val (a2, b2) = if s2 < d2 then (s2, d2) else (d2, s2)
                in a = a2 andalso b = b2
                end) rest
            in
              if dup then E.raiseError (E.Domain, "Cartan.fromCoxeterGraph", "duplicate edge in Coxeter graph")
              else checkDups rest
            end
      val () = checkDups (#edges g)
      fun entry (i, j) =
        if i = j then z1
        else
          let
            val u = i + 1
            val v = j + 1
            fun find [] = z2
              | find ({src, dst, weight} :: es) =
                  if (src = u andalso dst = v) orelse (src = v andalso dst = u) then zi weight
                  else find es
          in
            find (#edges g)
          end
    in
      fromCoxeterMatrix (IntMat.tabulate (r, r, entry))
    end

  fun fromDynkinDiagram (d : dynkin_diagram) : t =
    let
      val r = #rank d
      val () = if r < 0 then E.raiseError (E.Domain, "Cartan.fromDynkinDiagram", "negative rank") else ()
      val () =
        List.app (fn {src, dst, multiplicity} =>
          if src < 1 orelse src > r orelse dst < 1 orelse dst > r orelse src = dst then
            E.raiseError (E.Domain, "Cartan.fromDynkinDiagram", "edge vertex out of range")
          else if multiplicity < 1 orelse multiplicity > 4 then
            E.raiseError (E.Domain, "Cartan.fromDynkinDiagram", "Dynkin bond multiplicity must be in 1..4")
          else ()) (#edges d)
      fun checkDups [] = ()
        | checkDups ({src, dst, ...} :: rest) =
            let
              val (a, b) = if src < dst then (src, dst) else (dst, src)
              val dup = List.exists (fn {src = s2, dst = d2, ...} =>
                let val (a2, b2) = if s2 < d2 then (s2, d2) else (d2, s2)
                in a = a2 andalso b = b2
                end) rest
            in
              if dup then E.raiseError (E.Domain, "Cartan.fromDynkinDiagram", "duplicate edge in Dynkin diagram")
              else checkDups rest
            end
      val () = checkDups (#edges d)
      fun entry (i, j) =
        if i = j then z2
        else
          let
            val u = i + 1
            val v = j + 1
            fun find [] = z0
              | find ({src, dst, multiplicity = m} :: es) =
                  if src = u andalso dst = v then zi (~m)
                  else if src = v andalso dst = u then zm1
                  else find es
          in
            find (#edges d)
          end
    in
      fromCartanMatrix (IntMat.tabulate (r, r, entry))
    end

  fun directSum (c1 : t, c2 : t) : t =
    let
      val cox = coxeterDirectSum [#coxeter c1, #coxeter c2]
      val cOpt =
        case (#cartanOpt c1, #cartanOpt c2) of
          (SOME m1, SOME m2) => SOME (blockDiagInt [m1, m2])
        | _ => NONE
      val red = #reduced c1 andalso #reduced c2
      val namesOpt =
        if List.null (#nameList c1) andalso #rank c1 > 0 then NONE
        else if List.null (#nameList c2) andalso #rank c2 > 0 then NONE
        else SOME (#nameList c1 @ #nameList c2)
    in
      buildSystem (cOpt, cox, red, namesOpt)
    end

  fun subMatrix (m : IntMat.t, vs : int vector) : IntMat.t =
    let
      val k = Vector.length vs
    in
      IntMat.tabulate (k, k, fn (i, j) => IntMat.sub (m, Vector.sub (vs, i), Vector.sub (vs, j)))
    end

  fun irreducibleComponents (c : t) : t list =
    List.map (fn ci =>
      let
        val vs = #vertices ci
        (* Keep vertices in their original ascending order inside the component *)
        val sortedVs = Vector.fromList (ListSort.sort Int.compare (Vector.foldr op:: [] vs))
        val coxSub = subMatrix (#coxeter c, sortedVs)
        val cSubOpt = Option.map (fn cm => subMatrix (cm, sortedVs)) (#cartanOpt c)
        val override = case #comp ci of SOME cp => SOME [cp] | NONE => NONE
      in
        buildSystem (cSubOpt, coxSub, #isReduced ci, override)
      end) (#components c)

  fun dualComponent (cp : component) : component =
    if #isAffine cp then
      case (#family cp, #rank cp, #twist cp) of
        (B, r, 1) => {family = A, rank = 2 * r - 1, twist = 2, isAffine = true, dihedralOrder = NONE}
      | (C, r, 1) => {family = D, rank = r + 1, twist = 2, isAffine = true, dihedralOrder = NONE}
      | (F, 4, 1) => {family = E, rank = 6, twist = 2, isAffine = true, dihedralOrder = NONE}
      | (G, 2, 1) => {family = D, rank = 4, twist = 3, isAffine = true, dihedralOrder = NONE}
      | (A, r, 2) =>
          if r mod 2 = 0 then cp
          else {family = B, rank = (r + 1) div 2, twist = 1, isAffine = true, dihedralOrder = NONE}
      | (D, r, 2) => {family = C, rank = r - 1, twist = 1, isAffine = true, dihedralOrder = NONE}
      | (D, 4, 3) => {family = G, rank = 2, twist = 1, isAffine = true, dihedralOrder = NONE}
      | (E, 6, 2) => {family = F, rank = 4, twist = 1, isAffine = true, dihedralOrder = NONE}
      | _ => cp
    else
      case #family cp of
        B => {family = C, rank = #rank cp, twist = #twist cp, isAffine = false, dihedralOrder = NONE}
      | C => {family = B, rank = #rank cp, twist = #twist cp, isAffine = false, dihedralOrder = NONE}
      | _ => cp

  fun dual (c : t) : t =
    case #cartanOpt c of
      NONE => c
    | SOME cm =>
        let
          val ct = IntMat.transpose cm
          val override =
            if List.null (#nameList c) then NONE
            else SOME (List.map dualComponent (#nameList c))
        in
          buildSystem (SOME ct, #coxeter c, #reduced c, override)
        end

  (* ---- Matrices and diagrams ---- *)

  fun rank (c : t) : int = #rank c

  fun name (c : t) : cartan_name = #nameList c

  fun cartanMatrixOpt (c : t) : IntMat.t option = #cartanOpt c

  fun cartanMatrix (c : t) : IntMat.t =
    case #cartanOpt c of
      SOME m => m
    | NONE => E.raiseError (E.Domain, "Cartan.cartanMatrix", "non-crystallographic Coxeter system has no Cartan matrix")

  fun symmetrizerOpt (c : t) : IntInf.int vector option =
    case #cartanOpt c of
      NONE => NONE
    | SOME cm => computeSymmetrizer cm

  fun coxeterMatrix (c : t) : IntMat.t = #coxeter c

  fun coxeterGraph (c : t) : coxeter_graph =
    let
      val r = #rank c
      val m = #coxeter c
      fun outer i acc =
        if i >= r then List.rev acc
        else
          let
            fun inner j a =
              if j >= r then a
              else
                let val w = IntInf.toInt (IntMat.sub (m, i, j))
                in
                  if w <> 2 then inner (j + 1) ({src = i + 1, dst = j + 1, weight = w} :: a)
                  else inner (j + 1) a
                end
          in
            outer (i + 1) (inner (i + 1) acc)
          end
    in
      {rank = r, edges = outer 0 []}
    end

  fun dynkinDiagramOpt (c : t) : dynkin_diagram option =
    case #cartanOpt c of
      NONE => NONE
    | SOME cm =>
        let
          val r = #rank c
          fun outer i acc =
            if i >= r then List.rev acc
            else
              let
                fun inner j a =
                  if j >= r then a
                  else
                    let
                      val cij = Int.abs (IntInf.toInt (IntMat.sub (cm, i, j)))
                      val cji = Int.abs (IntInf.toInt (IntMat.sub (cm, j, i)))
                    in
                      if cij = 0 then inner (j + 1) a
                      else if cij > cji then
                        inner (j + 1) ({src = i + 1, dst = j + 1, multiplicity = cij} :: a)
                      else if cji > cij then
                        inner (j + 1) ({src = j + 1, dst = i + 1, multiplicity = cji} :: a)
                      else
                        inner (j + 1) ({src = i + 1, dst = j + 1, multiplicity = cij * cji} :: a)
                    end
              in
                outer (i + 1) (inner (i + 1) acc)
              end
        in
          SOME {rank = r, edges = outer 0 []}
        end

  (* ---- Classification predicates and invariants ---- *)

  fun kindOf (c : t) : kind =
    if List.exists (fn ci => #kind ci = Indefinite) (#components c) then Indefinite
    else if List.exists (fn ci => #kind ci = Affine) (#components c) then Affine
    else Finite

  fun isFinite (c : t) : bool =
    List.all (fn ci => #kind ci = Finite) (#components c)

  fun isAffine (c : t) : bool =
    not (List.null (#components c))
    andalso List.all (fn ci => #kind ci = Affine) (#components c)

  fun isCrystallographic (c : t) : bool =
    Option.isSome (#cartanOpt c)

  fun isSimplyLaced (c : t) : bool =
    let
      val r = #rank c
      val m = #coxeter c
      fun row i =
        if i >= r then true
        else
          let
            fun col j =
              if j >= r then true
              else if i = j then col (j + 1)
              else
                let val w = IntInf.toInt (IntMat.sub (m, i, j))
                in (w = 2 orelse w = 3) andalso col (j + 1)
                end
          in
            col 0 andalso row (i + 1)
          end
    in
      row 0
    end

  fun isIrreducible (c : t) : bool =
    List.length (#components c) = 1

  fun isReduced (c : t) : bool = #reduced c

  fun compCoxeterNumber (cp : component) : int option =
    if #isAffine cp then NONE
    else
      case #family cp of
        A => SOME (#rank cp + 1)
      | B => SOME (2 * #rank cp)
      | C => SOME (2 * #rank cp)
      | D => SOME (2 * #rank cp - 2)
      | E => SOME (if #rank cp = 6 then 12 else if #rank cp = 7 then 18 else 30)
      | F => SOME 12
      | G => SOME 6
      | H => SOME (if #rank cp = 3 then 10 else 30)
      | I => #dihedralOrder cp
      | BC => SOME (2 * #rank cp)
      | T => NONE

  fun compDualCoxeterNumber (cp : component) : int option =
    if #isAffine cp then NONE
    else
      case #family cp of
        A => SOME (#rank cp + 1)
      | B => SOME (if #rank cp = 1 then 2 else 2 * #rank cp - 1)
      | C => SOME (#rank cp + 1)
      | D => SOME (2 * #rank cp - 2)
      | E => SOME (if #rank cp = 6 then 12 else if #rank cp = 7 then 18 else 30)
      | F => SOME 9
      | G => SOME 4
      | BC => SOME (2 * #rank cp + 1)
      | I =>
          (case #dihedralOrder cp of
             SOME 3 => SOME 3
           | SOME 4 => SOME 3
           | SOME 6 => SOME 4
           | _ => NONE)
      | H => NONE
      | T => NONE

  fun compExponents (cp : component) : int list option =
    if #isAffine cp then NONE
    else
      let val r = #rank cp
      in
        case #family cp of
          A => SOME (List.tabulate (r, fn i => i + 1))
        | B => SOME (List.tabulate (r, fn i => 2 * i + 1))
        | C => SOME (List.tabulate (r, fn i => 2 * i + 1))
        | D =>
            let val base = List.tabulate (r - 1, fn i => 2 * i + 1)
            in SOME (ListSort.sort Int.compare ((r - 1) :: base))
            end
        | E =>
            if r = 6 then SOME [1, 4, 5, 7, 8, 11]
            else if r = 7 then SOME [1, 5, 7, 9, 11, 13, 17]
            else SOME [1, 7, 11, 13, 17, 19, 23, 29]
        | F => SOME [1, 5, 7, 11]
        | G => SOME [1, 5]
        | H => if r = 3 then SOME [1, 5, 9] else SOME [1, 11, 19, 29]
        | I => SOME [1, valOf (#dihedralOrder cp) - 1]
        | BC => SOME (List.tabulate (r, fn i => 2 * i + 1))
        | T => SOME []
      end

  fun coxeterNumberOpt (c : t) : int option =
    case #components c of
      [ci] =>
        (case #comp ci of
           SOME cp => compCoxeterNumber cp
         | NONE => NONE)
    | _ => NONE

  fun dualCoxeterNumberOpt (c : t) : int option =
    case #components c of
      [ci] =>
        (case #comp ci of
           SOME cp => if isCrystallographic c then compDualCoxeterNumber cp else NONE
         | NONE => NONE)
    | _ => NONE

  fun exponentsOpt (c : t) : int list option =
    if not (isFinite c) then NONE
    else
      let
        fun gather ([], acc) = SOME (ListSort.sort Int.compare acc)
          | gather (ci :: rest, acc) =
              (case #comp ci of
                 NONE => NONE
               | SOME cp =>
                   (case compExponents cp of
                      NONE => NONE
                    | SOME es => gather (rest, es @ acc)))
      in
        gather (#components c, [])
      end

  fun fundamentalDegrees (c : t) : int list =
    case exponentsOpt c of
      SOME es => List.map (fn e => e + 1) es
    | NONE => E.raiseError (E.Domain, "Cartan.fundamentalDegrees", "Coxeter system is not finite")

  fun fundamentalRoots (c : t) : IntInf.int vector vector =
    let
      val r = #rank c
    in
      Vector.tabulate (r, fn i =>
        Vector.tabulate (r, fn j => if i = j then z1 else z0))
    end

  fun permuteToActual (n : int, bourbakiVerts : int vector, canonVec : IntInf.int vector) : IntInf.int vector =
    let
      val k = Vector.length bourbakiVerts
      fun findVal idx =
        let
          fun lp p =
            if p >= k then z0
            else if Vector.sub (bourbakiVerts, p) = idx then Vector.sub (canonVec, p)
            else lp (p + 1)
        in
          lp 0
        end
    in
      Vector.tabulate (n, findVal)
    end

  fun highestRootOpt (c : t) : IntInf.int vector option =
    if not (isCrystallographic c) then NONE
    else
      case #components c of
        [ci] =>
          (case #comp ci of
             SOME cp =>
               if #isAffine cp then NONE
               else
                 let
                   val fam = if #isReduced ci then #family cp else BC
                 in
                   Option.map
                     (fn v => permuteToActual (#rank c, #vertices ci, v))
                     (highestRootCanonical (fam, #rank cp))
                 end
           | NONE => NONE)
      | _ => NONE

  fun highestShortRootOpt (c : t) : IntInf.int vector option =
    if not (isCrystallographic c) then NONE
    else
      case #components c of
        [ci] =>
          (case #comp ci of
             SOME cp =>
               if #isAffine cp then NONE
               else
                 let
                   val fam = if #isReduced ci then #family cp else BC
                 in
                   Option.map
                     (fn v => permuteToActual (#rank c, #vertices ci, v))
                     (highestShortRootCanonical (fam, #rank cp))
                 end
           | NONE => NONE)
      | _ => NONE

  fun weylOrderOpt (c : t) : IntInf.int option =
    case exponentsOpt c of
      NONE => NONE
    | SOME es =>
        SOME (List.foldl (fn (e, acc) => IntInf.* (acc, zi (e + 1))) z1 es)

  fun numPositiveRootsOpt (c : t) : int option =
    if not (isFinite c) then NONE
    else
      let
        fun compPos (ci : comp_info) : int option =
          case #comp ci of
            NONE => NONE
          | SOME cp =>
              if not (#isReduced ci) orelse #family cp = BC then
                SOME (#rank cp * #rank cp + #rank cp)
              else
                Option.map (List.foldl op+ 0) (compExponents cp)
        fun sumAll ([], acc) = SOME acc
          | sumAll (ci :: rest, acc) =
              case compPos ci of
                NONE => NONE
              | SOME n => sumAll (rest, acc + n)
      in
        sumAll (#components c, 0)
      end

  (* ---- Diagram automorphisms via invariant-pruned backtracking ---- *)

  fun diagramAutomorphisms (c : t) : Perm.t list =
    let
      val r = #rank c
    in
      if r = 0 then [Perm.identity 0]
      else
        let
          val mat =
            case #cartanOpt c of
              SOME cm => cm
            | NONE => #coxeter c
          (* Compute structural signature of vertex i for fast pruning *)
          fun vertexSig i =
            let
              val pairs =
                List.tabulate (r, fn j =>
                  (IntInf.toInt (IntMat.sub (mat, i, j)),
                   IntInf.toInt (IntMat.sub (mat, j, i))))
              fun cmpPair ((a1, b1), (a2, b2)) =
                case Int.compare (a1, a2) of
                  EQUAL => Int.compare (b1, b2)
                | ord => ord
            in
              ListSort.sort cmpPair pairs
            end
          val sigs = Vector.tabulate (r, vertexSig)

          (* Backtrack assigning img[0..pos-1] *)
          fun search (pos : int, assigned : int list, used : bool vector, acc : Perm.t list) : Perm.t list =
            if pos >= r then
              let
                val imgs = Vector.fromList (List.map (fn x => x + 1) (List.rev assigned))
              in
                Perm.fromImages imgs :: acc
              end
            else
              let
                val assignedVec = Vector.fromList (List.rev assigned)
                val mySig = Vector.sub (sigs, pos)
                fun fits cand =
                  not (Vector.sub (used, cand))
                  andalso Vector.sub (sigs, cand) = mySig
                  andalso IntMat.sub (mat, cand, cand) = IntMat.sub (mat, pos, pos)
                  andalso
                    let
                      fun checkPrev k =
                        if k >= pos then true
                        else
                          let val prevImg = Vector.sub (assignedVec, k)
                          in
                            IntMat.sub (mat, prevImg, cand) = IntMat.sub (mat, k, pos)
                            andalso IntMat.sub (mat, cand, prevImg) = IntMat.sub (mat, pos, k)
                            andalso checkPrev (k + 1)
                          end
                    in
                      checkPrev 0
                    end
                fun tryCand (cand, curAcc) =
                  if cand >= r then curAcc
                  else if fits cand then
                    let
                      val used' = Vector.tabulate (r, fn k => k = cand orelse Vector.sub (used, k))
                      val acc' = search (pos + 1, cand :: assigned, used', curAcc)
                    in
                      tryCand (cand + 1, acc')
                    end
                  else tryCand (cand + 1, curAcc)
              in
                tryCand (0, acc)
              end
        in
          List.rev (search (0, [], Vector.tabulate (r, fn _ => false), []))
        end
    end
end
