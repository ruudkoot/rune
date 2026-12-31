(* NAG Mark 31.1 Chapter `D05` integral-equation compatibility facade covering
   smooth and split-kernel Fredholm 2nd-kind equations and weakly-singular
   Abel-Volterra 1st- and 2nd-kind equations.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D05` (`d05aa`, `d05ab`, `d05ba`, `d05bd`,
   `d05be`); `IntEq`. *)
signature NAG_D05 =
sig
  (* ---- Fredholm Integral Equations of the Second Kind (`D05AA`, `D05AB`) ---- *)

  (* `d05aa prob` solves smooth Fredholm 2nd-kind `y(x) - lambda * integral_a^b k(x, t) y(t) dt = g(x)`.

     Equivalents: NAG `d05aa` (`nag_inteq_fredholm2_smooth`); `IntEq.fredholm2`. *)
  val d05aa : {
    kernel : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real,
    nodes : int,
    tol : real
  } -> IntEq.solution

  (* `nag_inteq_fredholm2_smooth prob` solves a smooth Fredholm 2nd-kind equation (`d05aa`). *)
  val nag_inteq_fredholm2_smooth : {
    kernel : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real,
    nodes : int,
    tol : real
  } -> IntEq.solution

  (* `d05ab prob` solves split-kernel Fredholm 2nd-kind with `kLower` (`t <= x`) and `kUpper` (`t > x`).

     Equivalents: NAG `d05ab` (`nag_inteq_fredholm2_split`); `IntEq.fredholm2Split`. *)
  val d05ab : {
    kLower : real * real -> real,
    kUpper : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real,
    nodes : int,
    tol : real
  } -> IntEq.solution

  (* `nag_inteq_fredholm2_split prob` solves a split-kernel Fredholm 2nd-kind equation (`d05ab`). *)
  val nag_inteq_fredholm2_split : {
    kLower : real * real -> real,
    kUpper : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real,
    nodes : int,
    tol : real
  } -> IntEq.solution

  (* ---- Weakly-Singular Abel-Volterra Equations (`D05BA`, `D05BD`, `D05BE`) ---- *)

  (* `d05ba prob` solves linear weakly-singular Abel 2nd-kind `y(x) = g(x) + integral_a^x (x - t)^(-alpha) k(x, t) y(t) dt`.

     Equivalents: NAG `d05ba` (`nag_inteq_abel_weak_lin`); `IntEq.abel2`. *)
  val d05ba : {
    alpha : real,
    kernel : real * real -> real,
    g : real -> real,
    a : real,
    b : real,
    order : int,
    steps : int
  } -> IntEq.solution

  (* `nag_inteq_abel_weak_lin prob` solves a linear weakly-singular Abel 2nd-kind equation (`d05ba`). *)
  val nag_inteq_abel_weak_lin : {
    alpha : real,
    kernel : real * real -> real,
    g : real -> real,
    a : real,
    b : real,
    order : int,
    steps : int
  } -> IntEq.solution

  (* `d05bd prob` solves linear weakly-singular Abel 1st-kind `integral_a^x (x - t)^(-alpha) k(x, t) y(t) dt = g(x)`.

     Equivalents: NAG `d05bd` (`nag_inteq_abel_weak_first`); `IntEq.abel1`. *)
  val d05bd : {
    alpha : real,
    kernel : real * real -> real,
    g : real -> real,
    a : real,
    b : real,
    order : int,
    steps : int
  } -> IntEq.solution

  (* `nag_inteq_abel_weak_first prob` solves a weakly-singular Abel 1st-kind equation (`d05bd`). *)
  val nag_inteq_abel_weak_first : {
    alpha : real,
    kernel : real * real -> real,
    g : real -> real,
    a : real,
    b : real,
    order : int,
    steps : int
  } -> IntEq.solution

  (* `d05be prob` solves nonlinear weakly-singular Abel 2nd-kind `y(x) = g(x) + integral_a^x (x - t)^(-alpha) k(x, t, y(t)) dt`.

     Equivalents: NAG `d05be` (`nag_inteq_abel_weak_nonlin`); `IntEq.abel2`. *)
  val d05be : {
    alpha : real,
    kernel : real * real * real -> real,
    g : real -> real,
    a : real,
    b : real,
    order : int,
    steps : int
  } -> IntEq.solution

  (* `nag_inteq_abel_weak_nonlin prob` solves a nonlinear weakly-singular Abel 2nd-kind equation (`d05be`). *)
  val nag_inteq_abel_weak_nonlin : {
    alpha : real,
    kernel : real * real * real -> real,
    g : real -> real,
    a : real,
    b : real,
    order : int,
    steps : int
  } -> IntEq.solution
end
