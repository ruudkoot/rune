(* Hecke Grossencharacters over number fields (`gchar*`): initialization,
   evaluation on ideals and elements, conductors, algebraic Grossencharacters,
   local components, and discrete logarithms.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `gcharinit`, `gchareval`, `gcharconductor`,
   `gcharalgebraic`, `gcharisalgebraic`, `gcharlocal`, `gcharlog`,
   `gcharduallog`, `gcharidentify`, `gcharnewprec`. *)
signature GCHAR =
sig
  (* Precomputed Grossencharacter group structure for modulus `m` over `Bnf.t`. *)
  type t

  (* Grossencharacter specified by discrete and continuous frequency coordinates. *)
  type chi

  (* `init prec (baseBnf, modl)` initializes the space of Grossencharacters of modulus `modl` at `prec` bits.

     Equivalents: PARI/GP `gcharinit`. *)
  val init : int -> Bnf.t * Ideal.modulus -> t

  (* `newPrec (gc, prec)` recomputes real/complex precision data of `gc` to `prec` bits.

     Equivalents: PARI/GP `gcharnewprec`. *)
  val newPrec : t * int -> t

  (* `eval prec (gc, c, idl)` evaluates Grossencharacter `c` at fractional ideal `idl` coprime to the modulus.

     Equivalents: PARI/GP `gchareval`. *)
  val eval : int -> t * chi * Ideal.t -> ComplexBall.t

  (* `conductor (gc, c)` computes the minimal finite ideal conductor of `c`.

     Equivalents: PARI/GP `gcharconductor`. *)
  val conductor : t * chi -> Ideal.t

  (* `algebraic (gc, infType, finitePart)` constructs an algebraic Grossencharacter (type `A_0`) with prescribed infinity type.

     Equivalents: PARI/GP `gcharalgebraic`. *)
  val algebraic : t * int vector * IntInf.int list -> chi

  (* `isAlgebraic (gc, c)` tests whether `c` is algebraic (type `A_0`) and returns its infinity weights if so.

     Equivalents: PARI/GP `gcharisalgebraic`. *)
  val isAlgebraic : t * chi -> int vector option

  (* `localComponent prec (gc, c, pr, x)` evaluates the local character `c_pr(x)` at prime `pr`.

     Equivalents: PARI/GP `gcharlocal`. *)
  val localComponent : int -> t * chi * Nf.prime_ideal * Nf.elt -> ComplexBall.t

  (* `log prec (gc, idl)` computes the dual basis coordinates of `idl` in the Grossencharacter lattice.

     Equivalents: PARI/GP `gcharlog`. *)
  val log : int -> t * Ideal.t -> RealBall.t vector

  (* `dualLog prec (gc, c)` extracts the character coordinates of `c` in `gc`.

     Equivalents: PARI/GP `gcharduallog`. *)
  val dualLog : int -> t * chi -> RealBall.t vector

  (* `identify prec (gc, c)` identifies a Grossencharacter in canonical generator coordinates.

     Equivalents: PARI/GP `gcharidentify`. *)
  val identify : int -> t * chi -> RealBall.t vector
end
