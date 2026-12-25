(* Number field enumeration (`nflist` with `nflistdata`/`nftables` readers) and
   cyclotomic Iwasawa invariants (`subcyclohminus`, `subcycloiwasawa`,
   `subcyclopclgp`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `nflist`, `subcyclohminus`, `subcycloiwasawa`,
   `subcyclopclgp`. *)
signature NF_TABLES =
sig
  (* Pure external table lookup hook for `nflistdata` and `nftables` (`nfList`). *)
  type nf_hook = {
    readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option,
    readQtExprs : int * int * IntInf.int -> IntInf.int vector list option,
    readNfTable : string -> (IntInf.int vector * IntInf.int) list option
  }

  (* Specification for enumerating number fields of given Galois group and discriminant range (`nflist`). *)
  type list_query = {
    groupName : string,          (* Transitive group name such as `"C3"`, `"S3"`, `"D4"`, `"A4"`, `"S4"`, `"A5"`, `"M11"`. *)
    discMin : IntInf.int,        (* Lower bound on `|d_K|`. *)
    discMax : IntInf.int,        (* Upper bound on `|d_K|`. *)
    onlyReal : bool option,      (* `SOME true` = totally real, `SOME false` = non-totally-real, `NONE` = all. *)
    dataHook : nf_hook option    (* Optional external `nflistdata`/`nftables` lookup hook. *)
  }

  (* `nfList query` enumerates defining polynomials of all number fields matching `query`.

     Equivalents: PARI/GP `nflist`. *)
  val nfList : list_query -> IntPoly.t list

  (* `subcycloHMinus (n, sub)` computes the relative class number `h^-` of the imaginary subfield of `Q(zeta_n)` fixed by `sub`.

     Equivalents: PARI/GP `subcyclohminus`. *)
  val subcycloHMinus : IntInf.int * AbelianGroup.subgroup -> IntInf.int

  (* `subcycloIwasawa (p, conductor, sub)` computes the Iwasawa invariants `(lambda, mu, nu)` of the cyclotomic `Z_p`-extension of a subcyclotomic field.

     Equivalents: PARI/GP `subcycloiwasawa`. *)
  val subcycloIwasawa : IntInf.int * IntInf.int * AbelianGroup.subgroup -> {lambda : int, mu : int, nu : int}

  (* `subcycloPClGp (p, conductor, sub)` computes the `p`-part of the class group of an abelian subfield of `Q(zeta_conductor)`.

     Equivalents: PARI/GP `subcyclopclgp`. *)
  val subcycloPClGp : IntInf.int * IntInf.int * AbelianGroup.subgroup -> AbelianGroup.t
end
