(* Structured error taxonomy, mathematical rigor markers, randomized algorithm
   modes, and semi-decidable outcome types shared across all `lib/math/*`
   libraries.

   Area: Mathematics

   Equivalents: PARI/GP `errname`, `factor_proven`; FLINT `truth_t`; Magma
   `Proof`, `Verify`. *)
signature MATH_ERROR =
sig
  (* ---- Error classification ---- *)

  (* Structured classification of mathematical and resource failures. *)
  datatype kind =
      Domain              (* Input lies outside the mathematical domain of definition. *)
    | DivByZero           (* Division or inversion by zero or a non-unit zero-divisor. *)
    | Singular            (* Singular matrix, degenerate curve, or vanishing discriminant. *)
    | NotPrime            (* Prime modulus or prime ideal required where composite given. *)
    | NotIrreducible      (* Irreducible defining polynomial required. *)
    | DimensionMismatch   (* Incompatible vector, matrix, lattice, or basis dimensions. *)
    | RingMismatch        (* Elements belong to incompatible rings, fields, or curves. *)
    | Precision           (* Insufficient bit, p-adic, or power-series precision. *)
    | Budget              (* Operation exceeded an explicit time, size, or degree budget. *)
    | DataMissing         (* Optional external mathematical table (elldata/seadata/smallgrp/...) absent. *)
    | Unsupported         (* Operation not defined for the requested parameter regime. *)

  (* Uniform structured exception raised by `lib/math/*` on precondition or budget failure. *)
  exception Error of {kind : kind, oper : string, msg : string}

  (* ---- Rigor, proof provenance, randomness, and semi-decidability ---- *)

  (* Distinguishes unconditionally proved results from probabilistic/unverified results. *)
  datatype provenance =
      Proven              (* Unconditionally proved (APR-CL, ECPP, Sims verify, or deterministic bound). *)
    | Probable            (* Probabilistic or unverified Monte Carlo witness (e.g. BPSW or unverified BSGS). *)

  (* Distinguishes unconditional class-group/unit results from GRH-conditional ones. *)
  datatype grh_status =
      Unconditional       (* Certified free of GRH via `Bnf.certify` or small-discriminant bound. *)
    | AssumedGRH          (* Computed assuming the Generalized Riemann Hypothesis. *)

  (* Distinguishes mathematically certified ball enclosures from heuristic numerical estimates. *)
  datatype rigor =
      Certified           (* Enclosing ball carries a rigorous mathematical error proof. *)
    | Heuristic           (* Numerical acceleration/extrapolation without a formal tail proof. *)

  (* Verification mode for randomized algebraic algorithms (Schreier-Sims, MeatAxe, Composition Tree). *)
  datatype rand_mode =
      LasVegas                                   (* Default: randomized search followed by exact verification (`Proven`). *)
    | MonteCarlo of {errorBound : Rational.t}    (* Opt-in probabilistic bound `<= errorBound` (`Probable`). *)

  (* Explicit bounded outcome for semi-decidable procedures (Todd-Coxeter, Knuth-Bendix, descent, integral points). *)
  datatype ('a, 'p) decision =
      Decided of 'a                                   (* Procedure terminated with a complete exact answer. *)
    | Undetermined of {reason : string, partial : 'p} (* Stopped cleanly at `MathBudget` with partial witness. *)

  (* Value paired with explicit mathematical proof provenance. *)
  type 'a verified = {
    value : 'a,
    provenance : provenance
  }

  (* ---- Helpers ---- *)

  (* `raiseError (kind, oper, msg)` raises `Error {kind = kind, oper = oper, msg = msg}`.

     Raises: `Error` unconditionally with the supplied diagnostic payload. *)
  val raiseError : kind * string * string -> 'a

  (* `kindToString k` returns a lowercase ASCII identifier naming error kind `k`.

     Example: `MathError.kindToString MathError.DivByZero = "div-by-zero"` *)
  val kindToString : kind -> string

  (* `format {kind, oper, msg}` formats an error payload as a concise single-line diagnostic. *)
  val format : {kind : kind, oper : string, msg : string} -> string
end
