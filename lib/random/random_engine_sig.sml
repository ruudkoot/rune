(* Pure immutable multi-engine pseudo-random number generators with skip-ahead
   and leapfrog independent substream support.

   Extends `lib/random` beyond SplitMix64 to cover all NAG `G05` base
   generators plus modern high-quality statistical engines (`PCG64`,
   `Xoshiro256++`) with strictly zero global mutable state.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G05` (`g05kf`, `g05kg`, `g05kh`, `g05kj`,
   `g05sa`, `g05sb`); NumPy `numpy.random.BitGenerator` (`PCG64`, `MT19937`,
   `Philox`); L'Ecuyer `RngStreams` (`MRG32k3a`). *)
signature RANDOM_ENGINE =
sig
  (* ---- Generator families and immutable state ---- *)

  (* Supported deterministic base pseudo-random number generator families. *)
  datatype engine =
      SplitMix64             (* Vigna SplitMix64 splittable 64-bit generator (`Random.gen`). *)
    | Mt19937_64             (* Matsumoto-Nishimura 64-bit Mersenne Twister (`2^19937 - 1`). *)
    | Mrg32k3a               (* L'Ecuyer combined multiple recursive generator (`2^191`, NAG `G05` ID 3). *)
    | WichmannHill of int    (* Wichmann-Hill II independent generator family (sub-ID `1..273`, NAG `G05` ID 2). *)
    | NagBasic               (* Classical NAG 59-bit multiplicative congruential generator (`G05` ID 1). *)
    | Pcg64                  (* O'Neill PCG64-DXSM 128-bit state generator (NumPy default). *)
    | Xoshiro256pp           (* Blackman-Vigna `xoshiro256++` 256-bit state generator. *)

  (* Immutable generator state value; every draw returns the updated state. *)
  type state

  (* ---- Initialization and substream partitioning ---- *)

  (* `init (eng, seed)` initializes engine `eng` from 64-bit integer `seed`.

     Raises: `Domain` if `eng` is `WichmannHill k` with `k < 1` or `k > 273`.

     Equivalents: NAG `g05kf` (`nag_rand_init_repeat`). *)
  val init : engine * Word64.word -> state

  (* `initArray (eng, seeds)` initializes engine `eng` from an arbitrary non-empty seed array.

     Raises: `Domain` if `seeds` is empty or `eng` has an out-of-range sub-ID. *)
  val initArray : engine * Word64.word vector -> state

  (* `engineOf s` returns the generator family of `s`. *)
  val engineOf : state -> engine

  (* `skipAhead (steps, s)` advances `s` deterministically by `steps >= 0` raw draws in O(log steps) or polynomial matrix time.

     Raises: `Domain` if `steps < 0`.

     Equivalents: NAG `g05kj` (`nag_rand_skip_ahead`). *)
  val skipAhead : IntInf.int * state -> state

  (* `leapfrog {streams, index} s` configures `s` to take every `streams`-th output starting at `0 <= index < streams`.

     Raises: `Domain` if `streams <= 0`, `index < 0`, or `index >= streams`.

     Equivalents: NAG `g05kh` (`nag_rand_leap_frog`). *)
  val leapfrog : {streams : int, index : int} -> state -> state

  (* `split s` derives two independent generator states from `s`. *)
  val split : state -> state * state

  (* ---- Uniform scalar and vector draws ---- *)

  (* `word64 s` draws a uniform 64-bit unsigned word and returns `(w, s')`. *)
  val word64 : state -> Word64.word * state

  (* `real s` draws a uniform double in `[0, 1)` (53-bit dyadic) and returns `(x, s')`.

     Equivalents: NAG `g05sa` (`nag_rand_basic`). *)
  val real : state -> real * state

  (* `realOpen s` draws a uniform double strictly inside `(0, 1)` (safe for `Math.ln` and inverse CDFs). *)
  val realOpen : state -> real * state

  (* `int (lo, hi) s` draws a uniform integer in `[lo, hi]` via Lemire rejection.

     Raises: `Domain` if `hi < lo`. *)
  val int : int * int -> state -> int * state

  (* `fillReal (n, s)` draws `n` uniform `[0, 1)` doubles into an unboxed `RealVector.vector`.

     Raises: `Domain` if `n < 0`. *)
  val fillReal : int * state -> RealVector.vector * state

  (* `fillRealOpen (n, s)` draws `n` uniform `(0, 1)` doubles into an unboxed `RealVector.vector`.

     Raises: `Domain` if `n < 0`. *)
  val fillRealOpen : int * state -> RealVector.vector * state

  (* ---- Serialization and `Random.gen` bridge ---- *)

  (* `toString s` encodes the full generator family and internal state as a portable ASCII token. *)
  val toString : state -> string

  (* `fromString tok` restores a generator state from `toString` output, or returns `NONE` if malformed. *)
  val fromString : string -> state option

  (* `toRandomGen s` derives a `Random.gen` seeded from `s` alongside the advanced state `s'`. *)
  val toRandomGen : state -> Random.gen * state
end
