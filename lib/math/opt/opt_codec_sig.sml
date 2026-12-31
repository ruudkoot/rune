(* Pure string and byte codecs (zero `lib/io` dependency) for MPS, QPS, CPLEX
   `.lp`/`.sol`, SDPA `.dat-s`, and compact binary `OptModel.t` snapshots.

   Supports fixed and free-format MPS (LP/MILP), Maros-Meszaros QPS
   (`QUADOBJ`), CPLEX `.lp` models and `.sol` primal assignments, SDPA sparse
   SDP (`.dat-s`), and deterministic compact binary `OptModel.t` snapshots with
   resource-limit bomb guards.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools `lp_parser` and `sol_reader`; NAG Mark 31.1
   `E04` (`e04sa`, `e04sb`); Netlib MPS; Maros-Meszaros QPS; CPLEX LP/SOL;
   SDPA 7.3.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_MODEL`, `OPT_SDP` *)
signature OPT_CODEC =
sig
  (* ---- MPS & QPS Codecs (LP / MILP / QP) ---- *)

  (* `parseMps lim text` parses fixed or free-format MPS text into an immutable `OptModel.t`.

     Supports `NAME`, `OBJSENSE`, `ROWS`, `COLUMNS` (including `INTORG`/`INTEND`
     markers), `RHS`, `RANGES`, `BOUNDS` (`LO`/`UP`/`FX`/`FR`/`MI`/`PL`/`BV`/`LI`/`UI`),
     and `ENDATA`, enforcing `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`.

     Equivalents: NAG `e04sa` / `h02bu`; Netlib MPS format.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val parseMps : OptLimits.t -> string -> OptModel.t

  (* `formatMps model` serializes an LP or MILP `OptModel.t` into standard free-format MPS text.

     Raises: `OptError.Error` (`CodecError` or `UnsupportedProblemClass`) if `model` has quadratic, conic, or nonlinear terms. *)
  val formatMps : OptModel.t -> string

  (* `parseQps lim text` parses fixed or free-format Maros-Meszaros QPS text (including `QUADOBJ`/`QMATRIX`).

     Enforces all resource bounds in `lim` before allocating matrices.

     Equivalents: `Maros-Meszaros` QPS benchmark format.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val parseQps : OptLimits.t -> string -> OptModel.t

  (* `formatQps model` serializes an LP, MILP, QP, or MIQP `OptModel.t` into QPS text with a `QUADOBJ` section.

     Raises: `OptError.Error` (`CodecError` or `UnsupportedProblemClass`) if `model` has conic or nonlinear terms. *)
  val formatQps : OptModel.t -> string

  (* ---- SDPA Sparse SDP Codec (`e04sa`) ---- *)

  (* `parseSdpa lim text` parses SDPA sparse (`.dat-s`) text into an `OptSdp.problem`.

     Supports comments (`"` or `*`), positive PSD blocks, negative diagonal blocks,
     and 1-based upper-triangle matrix entries while enforcing `lim`.

     Equivalents: NAG `e04sa`; SDPA 7.3 sparse format.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val parseSdpa : OptLimits.t -> string -> OptSdp.problem

  (* `formatSdpa prob` serializes an `OptSdp.problem` into canonical SDPA sparse (`.dat-s`) text. *)
  val formatSdpa : OptSdp.problem -> string

  (* `parseSdpaModel lim text` parses SDPA sparse text into a dual-form LMI `OptModel.t`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val parseSdpaModel : OptLimits.t -> string -> OptModel.t

  (* `formatSdpaModel model` serializes a dual-form LMI `OptModel.t` into SDPA sparse text.

     Raises: `OptError.Error` (`CodecError` or `UnsupportedProblemClass`) if `model` contains BMI, nonlinear, or discrete terms. *)
  val formatSdpaModel : OptModel.t -> string

  (* ---- Compact Binary `OptModel.t` Snapshots (`e04sb`) ---- *)

  (* `encodeBinary model` encodes all algebraic fields and options of `model` into a deterministic little-endian byte vector.

     Equivalents: NAG `e04sb` model handle snapshot serialization.

     Raises: `OptError.Error` (`CodecError`) if `model` contains unserializable nonlinear SML closures. *)
  val encodeBinary : OptModel.t -> Word8Vector.vector

  (* `decodeBinary lim bytes` validates magic, version, and `lim` bounds and decodes a binary snapshot into `OptModel.t`.

     Equivalents: NAG `e04sb` model handle deserialization.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val decodeBinary : OptLimits.t -> Word8Vector.vector -> OptModel.t

  (* ---- CPLEX LP & Solution Codecs (`.lp`, `.sol`) ---- *)

  (* `parseLp lim text` parses CPLEX `.lp` text into an immutable `OptModel.t`.

     Supports `Minimize`/`Maximize`, linear and quadratic `[ ... ] / 2`
     objectives, `Subject To` (`st`, `s.t.`), named and unnamed linear
     constraints (`<=`, `>=`, `=`), `Bounds` (`free`, `<=`, `>=`, `=`, `-inf`,
     `+inf`), `Generals`/`General`, `Binaries`/`Binary`, and `End`, enforcing
     `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`.

     Equivalents: Google OR-Tools `lp_parser`; CPLEX `.lp` format; HiGHS LP reader.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val parseLp : OptLimits.t -> string -> OptModel.t

  (* `formatLp model` serializes an LP, MILP, QP, or MIQP `OptModel.t` into canonical CPLEX `.lp` text.

     Equivalents: Google OR-Tools `lp_parser` writer; CPLEX `.lp` format.

     Raises: `OptError.Error` (`UnsupportedProblemClass`) if `model` has quadratic constraints, SOC, SDP, or nonlinear terms. *)
  val formatLp : OptModel.t -> string

  (* `parseSol lim text` parses a CPLEX/MIPLIB `.sol` primal assignment string into `{objVal, values}`.

     Reads optional `#` comments, `=obj=` or objective-value comment headers,
     and `<varName> <value>` assignment lines while enforcing `#maxBytes` and
     `#maxVars` of `lim`.

     Equivalents: Google OR-Tools `sol_reader`; MIPLIB `.sol` format.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val parseSol : OptLimits.t -> string -> {objVal : real option, values : (string * real) list}

  (* `formatSol sol` serializes `{objVal, values}` into standard CPLEX/MIPLIB `.sol` text.

     Equivalents: Google OR-Tools `sol_reader` writer; MIPLIB `.sol` format.

     Raises: `OptError.Error` (`NonFiniteInput`) if `objVal` or any variable value is non-finite. *)
  val formatSol : {objVal : real option, values : (string * real) list} -> string
end
