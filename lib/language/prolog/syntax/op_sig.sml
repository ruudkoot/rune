(* Dynamic Prolog operator tables (ISO/IEC 13211-1 Clause 6.3.4 and 8.14.3).

   An operator table is purely functional and deterministic. Each atom name may
   simultaneously hold at most one prefix definition (`FX` or `FY`) and at most
   one non-prefix definition (either infix `XFX`/`XFY`/`YFX` or postfix
   `XF`/`YF`, never both). Predefined tables cover strict ISO 13211-1 (TC1/2/3),
   ISO 13211-2 modules, and opt-in SWI/CLP/CHR extension layers.

   Area: Compiler and languages *)
signature PL_OP =
sig
  (* The ISO 13211-1 fixity and associativity specifier of an operator. *)
  datatype fixity =
      FX   (* prefix, non-associative *)
    | FY   (* prefix, right-associative *)
    | XF   (* postfix, non-associative *)
    | YF   (* postfix, left-associative *)
    | XFX  (* infix, non-associative *)
    | XFY  (* infix, right-associative *)
    | YFX  (* infix, left-associative *)

  (* The syntactic position class of an operator. *)
  datatype class =
      Prefix   (* `FX` or `FY` *)
    | Infix    (* `XFX`, `XFY`, or `YFX` *)
    | Postfix  (* `XF` or `YF` *)

  (* A single operator definition: priority in `1..1200`, fixity, and name. *)
  type entry = {priority : int, fixity : fixity, name : string}

  (* An immutable, deterministically ordered operator table. *)
  type table

  (* Raised when an operator declaration violates ISO 13211-1 (8.14.3)
     priority or permission constraints. *)
  exception OpError of {kind : string, message : string}

  (* The empty operator table with no operators defined. *)
  val empty : table

  (* The ISO/IEC 13211-1 (TC1/TC2/TC3) core operator table without ISO 13211-2
     module qualification `:`. *)
  val isoCore : table

  (* The default strict ISO operator table: `isoCore` together with ISO/IEC
     13211-2's `:` operator at priority `600` (`xfy`). *)
  val iso : table

  (* SWI-Prolog extension operators for directives, `xor`, `=@=`, `*->`, and `as`.

     Includes directive prefixes (`dynamic`, `multifile`, `discontiguous`,
     `initialization`, `meta_predicate`, `module_transparent`, `table`,
     `public`, `volatile`) as well as `\=@=`. *)
  val swiExt : table

  (* CLP(FD) extension operators (`..`, `#=`, `#\=`, `#<`, `#=<`, `#>`, `#>=`,
     `in`, `ins`, `#\`, `#/\`, `#\/`, `#==>`, `#<==`, `#<==>`). *)
  val clpfdExt : table

  (* SWI rational division operator (`rdiv` at priority `400`, `yfx`). *)
  val rationalExt : table

  (* SWI-7 dict unification operators (`:<` and `>:<` at priority `700`, `xfx`). *)
  val dictExt : table

  (* CHR extension operators (`chr_constraint`, `chr_type`, `chr_option`,
     `<=>`, `==>`, `pragma`, `@`, and infix `\`). *)
  val chrExt : table

  (* `classOf f` is the syntactic position class of fixity `f`. *)
  val classOf : fixity -> class

  (* `fixityToString f` is the ISO specifier atom name of `f` (such as `"xfy"`). *)
  val fixityToString : fixity -> string

  (* `fixityFromString s` parses an ISO specifier atom name into its `fixity`. *)
  val fixityFromString : string -> fixity option

  (* `define (tbl, priority, fixity, name)` updates or removes an operator in `tbl`.

     A `priority` of `0` removes any operator of the matching class for `name`.

     Raises: `OpError` if `priority` is outside `0..1200`, if `name` is `","`,
     `"[]"`, `"{}"`, or an illegal redefinition of `"|"`, or if `name` already
     has an operator of the conflicting infix/postfix class. *)
  val define : table * int * fixity * string -> table

  (* `defineUnchecked (tbl, priority, fixity, name)` updates `tbl` without
     enforcing built-in atom protection, for constructing initial tables.

     Raises: `OpError` if `priority` is outside `0..1200`. *)
  val defineUnchecked : table * int * fixity * string -> table

  (* `merge (base, extra)` overlays every operator in `extra` onto `base`. *)
  val merge : table * table -> table

  (* `lookupPrefix (tbl, name)` is `SOME (priority, fixity)` if `name` is a
     prefix operator in `tbl`, or `NONE`. *)
  val lookupPrefix : table * string -> (int * fixity) option

  (* `lookupInfix (tbl, name)` is `SOME (priority, fixity)` if `name` is an
     infix operator in `tbl`, or `NONE`. *)
  val lookupInfix : table * string -> (int * fixity) option

  (* `lookupPostfix (tbl, name)` is `SOME (priority, fixity)` if `name` is a
     postfix operator in `tbl`, or `NONE`. *)
  val lookupPostfix : table * string -> (int * fixity) option

  (* `lookupInfixOrPostfix (tbl, name)` is `SOME (priority, fixity)` if `name`
     is an infix or postfix operator in `tbl`, or `NONE`. *)
  val lookupInfixOrPostfix : table * string -> (int * fixity) option

  (* `isOperator (tbl, name)` is `true` when `name` has any prefix, infix, or
     postfix definition in `tbl`. *)
  val isOperator : table * string -> bool

  (* `all tbl` lists every operator in `tbl` in deterministic sorted order by
     name, with prefix before infix/postfix. *)
  val all : table -> entry list

  (* `matching (tbl, prioOpt, fixOpt, nameOpt)` lists every operator in `tbl`
     matching the optional priority, fixity, and atom name filters. *)
  val matching : table * int option * fixity option * string option -> entry list
end
