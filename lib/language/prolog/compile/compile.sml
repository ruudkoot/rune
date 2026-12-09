(* Clause compiler from resolved Prolog modules to WAM-lite IR
   (compile_sig.sml; docs/plans/language/prolog.md, D2, D4, and M9a).

   Implements: PL_COMPILE *)
structure PlCompile :> PL_COMPILE =
struct
  structure S = PlSource
  structure A = PlAst
  structure O = PlOp
  structure P = PlParser
  structure M = PlModule
  structure D = PlDcg
  structure T = PlTableExpand
  structure C = PlChr
  structure W = Wam

  (* ---- Errors and configuration ---- *)

  exception CompileError of {span : S.span, kind : string, message : string}

  datatype unknown_mode =
      UnknownError
    | UnknownFail

  type config = {
    moduleConfig : M.config,
    enableIndexing : bool,
    enableDirectCalls : bool,
    enableSpans : bool,
    expandDcg : bool,
    expandTable : bool,
    expandChr : bool,
    unknown : unknown_mode
  }

  type ext_flags = {
    delimited : bool,
    attvar : bool,
    tabling : bool,
    chr : bool,
    swiStrings : bool,
    swiDicts : bool,
    rationals : bool,
    registerRuntimeMeta : bool
  }

  val defaultConfig : config = {
    moduleConfig = M.strictIsoConfig,
    enableIndexing = true,
    enableDirectCalls = true,
    enableSpans = true,
    expandDcg = true,
    expandTable = true,
    expandChr = true,
    unknown = UnknownError
  }

  val swiConfig : config = {
    moduleConfig = M.quintusConfig,
    enableIndexing = true,
    enableDirectCalls = true,
    enableSpans = true,
    expandDcg = true,
    expandTable = true,
    expandChr = true,
    unknown = UnknownError
  }

  val strictIsoExtFlags : ext_flags = {
    delimited = false,
    attvar = false,
    tabling = false,
    chr = false,
    swiStrings = false,
    swiDicts = false,
    rationals = false,
    registerRuntimeMeta = false
  }

  val allExtFlags : ext_flags = {
    delimited = true,
    attvar = true,
    tabling = true,
    chr = true,
    swiStrings = true,
    swiDicts = true,
    rationals = true,
    registerRuntimeMeta = false
  }

  fun defaultExtFlagsFor (cfg : config) : ext_flags =
    let val lex = #lexer (#parserState (#moduleConfig cfg)) in
      {delimited = true,
       attvar = true,
       tabling = #expandTable cfg,
       chr = #expandChr cfg,
       swiStrings = #swiStrings lex,
       swiDicts = #swiDicts lex,
       rationals = #rationals lex,
       registerRuntimeMeta = false}
    end

  type query_program = {
    program : W.program,
    queryPi : W.pi,
    vars : string list
  }

  fun compileErr (sp, kind, msg) =
    raise CompileError {span = sp, kind = kind, message = msg}

  fun formatError {span, kind, message} =
    S.formatSpan span ^ ": compile_" ^ kind ^ ": " ^ message

  (* ---- General deterministic utilities ---- *)

  fun sortBy cmp xs =
    let
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (a, b) = split rest in (x :: a, y :: b) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case cmp (x, y) of
              GREATER => y :: merge (x :: xs, ys)
            | _ => x :: merge (xs, y :: ys)
      fun ms [] = []
        | ms [x] = [x]
        | ms l =
            let val (a, b) = split l in merge (ms a, ms b) end
    in
      ms xs
    end

  fun strMember (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun piMember (p : W.pi, ps : W.pi list) : bool =
    List.exists (fn q => W.piEq (p, q)) ps

  fun intMember (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun gcdIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      val z0 = IntInf.fromInt 0
      fun loop (x, y) = if y = z0 then x else loop (y, IntInf.mod (x, y))
    in
      loop (IntInf.abs a, IntInf.abs b)
    end

  fun normalizeRat (p : IntInf.int, q : IntInf.int, sp : S.span) : IntInf.int * IntInf.int =
    let val z0 = IntInf.fromInt 0 in
      if q = z0 then
        compileErr (sp, "evaluation_error", "rational literal has zero denominator")
      else
        let
          val (p1, q1) =
            if IntInf.< (q, z0) then (IntInf.~ p, IntInf.~ q) else (p, q)
          val g = gcdIntInf (p1, q1)
        in
          if IntInf.> (g, IntInf.fromInt 1) then
            (IntInf.div (p1, g), IntInf.div (q1, g))
          else
            (p1, q1)
        end
    end

  (* ---- Built-in predicate recognition ---- *)

  datatype builtin_spec =
      BuiltinDirect of string      (* Builtin (wname, argRegs, NONE) *)
    | BuiltinResultLast of string  (* Builtin (wname, initArgs, SOME tmp); GetVal (tmp, lastArg) *)

  fun lookupBuiltin (ext : ext_flags, name : string, arity : int) : builtin_spec option =
    case (name, arity) of
      (* Term unification & type inspection *)
      ("unify_with_occurs_check", 2) => SOME (BuiltinDirect "unify_with_occurs_check")
    | ("var", 1) => SOME (BuiltinDirect "var")
    | ("nonvar", 1) => SOME (BuiltinDirect "nonvar")
    | ("atom", 1) => SOME (BuiltinDirect "atom")
    | ("integer", 1) => SOME (BuiltinDirect "integer")
    | ("float", 1) => SOME (BuiltinDirect "float")
    | ("rational", 1) => if #rationals ext then SOME (BuiltinDirect "rational") else NONE
    | ("number", 1) => SOME (BuiltinDirect "number")
    | ("atomic", 1) => SOME (BuiltinDirect "atomic")
    | ("compound", 1) => SOME (BuiltinDirect "compound")
    | ("callable", 1) => SOME (BuiltinDirect "callable")
    | ("ground", 1) => SOME (BuiltinDirect "ground")
    | ("acyclic_term", 1) => SOME (BuiltinDirect "acyclic_term")

      (* Term comparison, variant, sorting *)
    | ("==", 2) => SOME (BuiltinDirect "term_eq")
    | ("\\==", 2) => SOME (BuiltinDirect "term_neq")
    | ("@<", 2) => SOME (BuiltinDirect "term_lt")
    | ("@=<", 2) => SOME (BuiltinDirect "term_le")
    | ("@>", 2) => SOME (BuiltinDirect "term_gt")
    | ("@>=", 2) => SOME (BuiltinDirect "term_ge")
    | ("=@=", 2) => SOME (BuiltinDirect "variant")
    | ("\\=@=", 2) => SOME (BuiltinDirect "not_variant")
    | ("compare", 3) => SOME (BuiltinDirect "compare")
    | ("sort", 2) => SOME (BuiltinDirect "sort")
    | ("keysort", 2) => SOME (BuiltinDirect "keysort")

      (* Term creation & decomposition *)
    | ("functor", 3) => SOME (BuiltinDirect "functor")
    | ("arg", 3) => SOME (BuiltinDirect "arg")
    | ("=..", 2) => SOME (BuiltinDirect "univ")
    | ("copy_term", 2) => SOME (BuiltinResultLast "copy_term")
    | ("copy_term_3", 3) => if #attvar ext then SOME (BuiltinDirect "copy_term_3") else NONE
    | ("subsumes_term", 2) => SOME (BuiltinDirect "subsumes_term")
    | ("term_variables", 2) => SOME (BuiltinDirect "term_variables")

      (* Arithmetic *)
    | ("is", 2) => SOME (BuiltinDirect "is")
    | ("=:=", 2) => SOME (BuiltinDirect "arith_eq")
    | ("=\\=", 2) => SOME (BuiltinDirect "arith_neq")
    | ("<", 2) => SOME (BuiltinDirect "arith_lt")
    | ("=<", 2) => SOME (BuiltinDirect "arith_le")
    | (">", 2) => SOME (BuiltinDirect "arith_gt")
    | (">=", 2) => SOME (BuiltinDirect "arith_ge")

      (* Low-level integer builtins *)
    | ("int_add", 3) => SOME (BuiltinResultLast "int_add")
    | ("int_sub", 3) => SOME (BuiltinResultLast "int_sub")
    | ("int_mul", 3) => SOME (BuiltinResultLast "int_mul")
    | ("int_div", 3) => SOME (BuiltinResultLast "int_div")
    | ("int_mod", 3) => SOME (BuiltinResultLast "int_mod")
    | ("int_quot", 3) => SOME (BuiltinResultLast "int_quot")
    | ("int_rem", 3) => SOME (BuiltinResultLast "int_rem")
    | ("int_neg", 2) => SOME (BuiltinResultLast "int_neg")
    | ("int_abs", 2) => SOME (BuiltinResultLast "int_abs")
    | ("int_eq", 2) => SOME (BuiltinDirect "int_eq")
    | ("int_neq", 2) => SOME (BuiltinDirect "int_neq")
    | ("int_lt", 2) => SOME (BuiltinDirect "int_lt")
    | ("int_le", 2) => SOME (BuiltinDirect "int_le")
    | ("int_gt", 2) => SOME (BuiltinDirect "int_gt")
    | ("int_ge", 2) => SOME (BuiltinDirect "int_ge")

      (* Atom, char, number conversions *)
    | ("atom_length", 2) => SOME (BuiltinDirect "atom_length")
    | ("atom_concat", 3) => SOME (BuiltinDirect "atom_concat")
    | ("$atom_concat_all", 2) => SOME (BuiltinDirect "$atom_concat_all")
    | ("sub_atom", 5) => SOME (BuiltinDirect "sub_atom")
    | ("$sub_atom_all", 2) => SOME (BuiltinDirect "$sub_atom_all")
    | ("atom_chars", 2) => SOME (BuiltinDirect "atom_chars")
    | ("atom_codes", 2) => SOME (BuiltinDirect "atom_codes")
    | ("char_code", 2) => SOME (BuiltinDirect "char_code")
    | ("number_chars", 2) => SOME (BuiltinDirect "number_chars")
    | ("number_codes", 2) => SOME (BuiltinDirect "number_codes")

      (* Flags, operators, char conversion, halt *)
    | ("set_prolog_flag", 2) => SOME (BuiltinDirect "set_prolog_flag")
    | ("current_prolog_flag", 2) => SOME (BuiltinDirect "current_prolog_flag")
    | ("$current_prolog_flags", 1) => SOME (BuiltinDirect "$current_prolog_flags")
    | ("op", 3) => SOME (BuiltinDirect "op")
    | ("current_op", 3) => SOME (BuiltinDirect "current_op")
    | ("$current_ops", 1) => SOME (BuiltinDirect "$current_ops")
    | ("char_conversion", 2) => SOME (BuiltinDirect "char_conversion")
    | ("current_char_conversion", 2) => SOME (BuiltinDirect "current_char_conversion")
    | ("$current_char_conversions", 1) => SOME (BuiltinDirect "$current_char_conversions")
    | ("halt", 0) => SOME (BuiltinDirect "halt")
    | ("halt", 1) => SOME (BuiltinDirect "halt")

      (* Streams & I/O *)
    | ("current_input", 1) => SOME (BuiltinDirect "current_input")
    | ("current_output", 1) => SOME (BuiltinDirect "current_output")
    | ("set_input", 1) => SOME (BuiltinDirect "set_input")
    | ("set_output", 1) => SOME (BuiltinDirect "set_output")
    | ("open", 3) => SOME (BuiltinDirect "open")
    | ("open", 4) => SOME (BuiltinDirect "open")
    | ("close", 1) => SOME (BuiltinDirect "close")
    | ("close", 2) => SOME (BuiltinDirect "close")
    | ("flush_output", 0) => SOME (BuiltinDirect "flush_output")
    | ("flush_output", 1) => SOME (BuiltinDirect "flush_output")
    | ("at_end_of_stream", 0) => SOME (BuiltinDirect "at_end_of_stream")
    | ("at_end_of_stream", 1) => SOME (BuiltinDirect "at_end_of_stream")
    | ("set_stream_position", 2) => SOME (BuiltinDirect "set_stream_position")
    | ("stream_property", 2) => SOME (BuiltinDirect "stream_property")
    | ("$stream_properties", 1) => SOME (BuiltinDirect "$stream_properties")
    | ("$stream_properties", 2) => SOME (BuiltinDirect "$stream_properties")
    | ("get_char", 1) => SOME (BuiltinDirect "get_char")
    | ("get_char", 2) => SOME (BuiltinDirect "get_char")
    | ("get_code", 1) => SOME (BuiltinDirect "get_code")
    | ("get_code", 2) => SOME (BuiltinDirect "get_code")
    | ("peek_char", 1) => SOME (BuiltinDirect "peek_char")
    | ("peek_char", 2) => SOME (BuiltinDirect "peek_char")
    | ("peek_code", 1) => SOME (BuiltinDirect "peek_code")
    | ("peek_code", 2) => SOME (BuiltinDirect "peek_code")
    | ("put_char", 1) => SOME (BuiltinDirect "put_char")
    | ("put_char", 2) => SOME (BuiltinDirect "put_char")
    | ("put_code", 1) => SOME (BuiltinDirect "put_code")
    | ("put_code", 2) => SOME (BuiltinDirect "put_code")
    | ("nl", 0) => SOME (BuiltinDirect "nl")
    | ("nl", 1) => SOME (BuiltinDirect "nl")
    | ("get_byte", 1) => SOME (BuiltinDirect "get_byte")
    | ("get_byte", 2) => SOME (BuiltinDirect "get_byte")
    | ("peek_byte", 1) => SOME (BuiltinDirect "peek_byte")
    | ("peek_byte", 2) => SOME (BuiltinDirect "peek_byte")
    | ("put_byte", 1) => SOME (BuiltinDirect "put_byte")
    | ("put_byte", 2) => SOME (BuiltinDirect "put_byte")
    | ("read", 1) => SOME (BuiltinDirect "read")
    | ("read", 2) => SOME (BuiltinDirect "read")
    | ("read_term", 2) => SOME (BuiltinDirect "read_term")
    | ("read_term", 3) => SOME (BuiltinDirect "read_term")
    | ("write", 1) => SOME (BuiltinDirect "write")
    | ("write", 2) => SOME (BuiltinDirect "write")
    | ("writeq", 1) => SOME (BuiltinDirect "writeq")
    | ("writeq", 2) => SOME (BuiltinDirect "writeq")
    | ("write_canonical", 1) => SOME (BuiltinDirect "write_canonical")
    | ("write_canonical", 2) => SOME (BuiltinDirect "write_canonical")
    | ("write_term", 2) => SOME (BuiltinDirect "write_term")
    | ("write_term", 3) => SOME (BuiltinDirect "write_term")
    | ("print_term", 1) => SOME (BuiltinDirect "print_term")
    | ("print_string", 1) => SOME (BuiltinDirect "print_string")

      (* Dynamic database *)
    | ("asserta", 1) => SOME (BuiltinDirect "asserta")
    | ("asserta", 2) => SOME (BuiltinDirect "asserta")
    | ("assertz", 1) => SOME (BuiltinDirect "assertz")
    | ("assertz", 2) => SOME (BuiltinDirect "assertz")
    | ("retract", 1) => SOME (BuiltinDirect "retract")
    | ("retractall", 1) => SOME (BuiltinDirect "retractall")
    | ("abolish", 1) => SOME (BuiltinDirect "abolish")
    | ("$db_abolish", 1) => SOME (BuiltinDirect "$db_abolish")
    | ("$db_snapshot", 3) => SOME (BuiltinDirect "$db_snapshot")
    | ("$db_retract_id", 2) => SOME (BuiltinDirect "$db_retract_id")
    | ("$db_declare_prop", 2) => SOME (BuiltinDirect "$db_declare_prop")
    | ("$db_current_predicates", 1) => SOME (BuiltinDirect "$db_current_predicates")
    | ("$db_predicate_properties", 2) => SOME (BuiltinDirect "$db_predicate_properties")

      (* Attributed variables *)
    | ("attvar", 1) => if #attvar ext then SOME (BuiltinDirect "attvar") else NONE
    | ("put_attr", 3) => if #attvar ext then SOME (BuiltinDirect "put_attr") else NONE
    | ("get_attr", 3) => if #attvar ext then SOME (BuiltinResultLast "get_attr") else NONE
    | ("del_attr", 2) => if #attvar ext then SOME (BuiltinDirect "del_attr") else NONE
    | ("get_attrs", 2) => if #attvar ext then SOME (BuiltinDirect "get_attrs") else NONE
    | ("put_attrs", 2) => if #attvar ext then SOME (BuiltinDirect "put_attrs") else NONE
    | ("del_attrs", 1) => if #attvar ext then SOME (BuiltinDirect "del_attrs") else NONE

      (* Delimited continuation resumption *)
    | ("call_continuation", 1) => if #delimited ext then SOME (BuiltinDirect "call_continuation") else NONE

      (* SWI-7 strings *)
    | ("string", 1) => if #swiStrings ext then SOME (BuiltinDirect "string") else NONE
    | ("string_length", 2) => if #swiStrings ext then SOME (BuiltinDirect "string_length") else NONE
    | ("string_codes", 2) => if #swiStrings ext then SOME (BuiltinDirect "string_codes") else NONE
    | ("string_chars", 2) => if #swiStrings ext then SOME (BuiltinDirect "string_chars") else NONE
    | ("split_string", 4) => if #swiStrings ext then SOME (BuiltinDirect "split_string") else NONE
    | ("atom_string", 2) => if #swiStrings ext then SOME (BuiltinDirect "atom_string") else NONE
    | ("number_string", 2) => if #swiStrings ext then SOME (BuiltinDirect "number_string") else NONE
    | ("term_string", 2) => if #swiStrings ext then SOME (BuiltinDirect "term_string") else NONE
    | ("term_string", 3) => if #swiStrings ext then SOME (BuiltinDirect "term_string") else NONE
    | ("string_lower", 2) => if #swiStrings ext then SOME (BuiltinDirect "string_lower") else NONE
    | ("string_upper", 2) => if #swiStrings ext then SOME (BuiltinDirect "string_upper") else NONE

      (* SWI-7 dicts *)
    | ("is_dict", 1) => if #swiDicts ext then SOME (BuiltinDirect "is_dict") else NONE
    | ("is_dict", 2) => if #swiDicts ext then SOME (BuiltinDirect "is_dict") else NONE
    | ("dict_create", 3) => if #swiDicts ext then SOME (BuiltinDirect "dict_create") else NONE
    | ("dict_pairs", 3) => if #swiDicts ext then SOME (BuiltinDirect "dict_pairs") else NONE
    | ("get_dict", 5) => if #swiDicts ext then SOME (BuiltinDirect "get_dict") else NONE
    | ("put_dict", 3) => if #swiDicts ext then SOME (BuiltinDirect "put_dict") else NONE
    | ("put_dict", 4) => if #swiDicts ext then SOME (BuiltinDirect "put_dict") else NONE
    | ("del_dict", 4) => if #swiDicts ext then SOME (BuiltinDirect "del_dict") else NONE
    | ("select_dict", 3) => if #swiDicts ext then SOME (BuiltinDirect "select_dict") else NONE
    | (">:<", 2) => if #swiDicts ext then SOME (BuiltinDirect "dict_unify_partial") else NONE
    | (":<", 2) => if #swiDicts ext then SOME (BuiltinDirect "dict_subsumes") else NONE
    | ("dict_unify_partial", 2) => if #swiDicts ext then SOME (BuiltinDirect "dict_unify_partial") else NONE
    | ("dict_subsumes", 2) => if #swiDicts ext then SOME (BuiltinDirect "dict_subsumes") else NONE
    | ("b_set_dict", 3) => if #swiDicts ext then SOME (BuiltinDirect "b_set_dict") else NONE
    | ("nb_set_dict", 3) => if #swiDicts ext then SOME (BuiltinDirect "nb_set_dict") else NONE
    | ("nb_link_dict", 3) => if #swiDicts ext then SOME (BuiltinDirect "nb_link_dict") else NONE

      (* CLP(B) *)
    | ("$clpb_sat", 2) => SOME (BuiltinDirect "$clpb_sat")
    | ("$clpb_taut", 2) => SOME (BuiltinDirect "$clpb_taut")
    | ("$clpb_sat_count", 3) => SOME (BuiltinDirect "$clpb_sat_count")
    | ("$clpb_weighted_max", 3) => SOME (BuiltinDirect "$clpb_weighted_max")
    | ("$clpb_label_one", 1) => SOME (BuiltinDirect "$clpb_label_one")
    | ("$clpb_models", 2) => SOME (BuiltinDirect "$clpb_models")
    | ("$clpb_implied_units", 1) => SOME (BuiltinDirect "$clpb_implied_units")

      (* CLP(Q) *)
    | ("$clpq_var", 1) => SOME (BuiltinDirect "$clpq_var")
    | ("$clpq_add", 3) => SOME (BuiltinDirect "$clpq_add")
    | ("$clpq_entailed", 3) => SOME (BuiltinDirect "$clpq_entailed")
    | ("$clpq_inf", 3) => SOME (BuiltinDirect "$clpq_inf")
    | ("$clpq_sup", 3) => SOME (BuiltinDirect "$clpq_sup")
    | ("$clpq_minimize", 2) => SOME (BuiltinDirect "$clpq_minimize")
    | ("$clpq_maximize", 2) => SOME (BuiltinDirect "$clpq_maximize")
    | ("$clpq_bb_inf", 6) => SOME (BuiltinDirect "$clpq_bb_inf")
    | ("$clpq_project", 2) => SOME (BuiltinDirect "$clpq_project")
    | ("$clpq_fixed", 2) => SOME (BuiltinDirect "$clpq_fixed")

      (* CLP(R) *)
    | ("$clpr_var", 1) => SOME (BuiltinDirect "$clpr_var")
    | ("$clpr_add", 3) => SOME (BuiltinDirect "$clpr_add")
    | ("$clpr_entailed", 3) => SOME (BuiltinDirect "$clpr_entailed")
    | ("$clpr_inf", 3) => SOME (BuiltinDirect "$clpr_inf")
    | ("$clpr_sup", 3) => SOME (BuiltinDirect "$clpr_sup")
    | ("$clpr_minimize", 2) => SOME (BuiltinDirect "$clpr_minimize")
    | ("$clpr_maximize", 2) => SOME (BuiltinDirect "$clpr_maximize")
    | ("$clpr_bb_inf", 6) => SOME (BuiltinDirect "$clpr_bb_inf")
    | ("$clpr_project", 2) => SOME (BuiltinDirect "$clpr_project")
    | ("$clpr_fixed", 2) => SOME (BuiltinDirect "$clpr_fixed")

      (* CLP(FD) *)
    | ("$clpfd_new_var", 2) => SOME (BuiltinDirect "$clpfd_new_var")
    | ("$clpfd_domain", 2) => SOME (BuiltinDirect "$clpfd_domain")
    | ("$clpfd_in", 2) => SOME (BuiltinDirect "$clpfd_in")
    | ("$clpfd_linear", 3) => SOME (BuiltinDirect "$clpfd_linear")
    | ("$clpfd_mul", 3) => SOME (BuiltinDirect "$clpfd_mul")
    | ("$clpfd_div_mod", 4) => SOME (BuiltinDirect "$clpfd_div_mod")
    | ("$clpfd_quot_rem", 4) => SOME (BuiltinDirect "$clpfd_quot_rem")
    | ("$clpfd_abs", 2) => SOME (BuiltinDirect "$clpfd_abs")
    | ("$clpfd_reify_linear", 4) => SOME (BuiltinDirect "$clpfd_reify_linear")
    | ("$clpfd_reify_domain", 3) => SOME (BuiltinDirect "$clpfd_reify_domain")
    | ("$clpfd_bool", 2) => SOME (BuiltinDirect "$clpfd_bool")
    | ("$clpfd_all_different", 1) => SOME (BuiltinDirect "$clpfd_all_different")
    | ("$clpfd_all_distinct", 1) => SOME (BuiltinDirect "$clpfd_all_distinct")
    | ("$clpfd_gcc", 3) => SOME (BuiltinDirect "$clpfd_gcc")
    | ("$clpfd_element", 3) => SOME (BuiltinDirect "$clpfd_element")
    | ("$clpfd_tuples_in", 2) => SOME (BuiltinDirect "$clpfd_tuples_in")
    | ("$clpfd_cumulative", 2) => SOME (BuiltinDirect "$clpfd_cumulative")
    | ("$clpfd_circuit", 1) => SOME (BuiltinDirect "$clpfd_circuit")
    | ("$clpfd_automaton", 4) => SOME (BuiltinDirect "$clpfd_automaton")
    | ("$clpfd_lex_chain", 1) => SOME (BuiltinDirect "$clpfd_lex_chain")
    | ("$clpfd_label", 3) => SOME (BuiltinDirect "$clpfd_label")
    | ("$clpfd_fdset_op", 4) => SOME (BuiltinDirect "$clpfd_fdset_op")
    | ("$clpfd_info", 2) => SOME (BuiltinDirect "$clpfd_info")

      (* CHR *)
    | ("$chr_add", 3) => SOME (BuiltinDirect "$chr_add")
    | ("$chr_kill", 1) => SOME (BuiltinDirect "$chr_kill")
    | ("$chr_alive", 1) => SOME (BuiltinDirect "$chr_alive")
    | ("$chr_lookup", 2) => SOME (BuiltinDirect "$chr_lookup")
    | ("$chr_all", 1) => SOME (BuiltinDirect "$chr_all")
    | ("$chr_history_check_add", 2) => SOME (BuiltinDirect "$chr_history_check_add")

      (* SLG Tabling *)
    | ("$tbl_lookup", 7) => SOME (BuiltinDirect "$tbl_lookup")
    | ("$tbl_status", 2) => SOME (BuiltinDirect "$tbl_status")
    | ("$tbl_set_status", 2) => SOME (BuiltinDirect "$tbl_set_status")
    | ("$tbl_add_answer", 4) => SOME (BuiltinDirect "$tbl_add_answer")
    | ("$tbl_answers", 2) => SOME (BuiltinDirect "$tbl_answers")
    | ("$tbl_add_consumer", 4) => SOME (BuiltinDirect "$tbl_add_consumer")
    | ("$tbl_add_consumer", 5) => SOME (BuiltinDirect "$tbl_add_consumer")
    | ("$tbl_consumers", 2) => SOME (BuiltinDirect "$tbl_consumers")
    | ("$tbl_complete_scc", 1) => SOME (BuiltinDirect "$tbl_complete_scc")
    | ("$tbl_record_dep_pi", 2) => SOME (BuiltinDirect "$tbl_record_dep_pi")
    | ("$tbl_record_dep_entry", 2) => SOME (BuiltinDirect "$tbl_record_dep_entry")
    | ("$tbl_invalidate_pi", 2) => SOME (BuiltinDirect "$tbl_invalidate_pi")
    | ("$tbl_invalidate_call", 2) => SOME (BuiltinDirect "$tbl_invalidate_call")
    | ("$tbl_is_invalid", 1) => SOME (BuiltinDirect "$tbl_is_invalid")
    | ("$tbl_invalid_subgoals", 1) => SOME (BuiltinDirect "$tbl_invalid_subgoals")
    | ("$tbl_directly_depends", 3) => SOME (BuiltinDirect "$tbl_directly_depends")
    | ("$tbl_trans_depends", 3) => SOME (BuiltinDirect "$tbl_trans_depends")
    | ("$tbl_abolish_all", 0) => SOME (BuiltinDirect "$tbl_abolish_all")
    | ("$tbl_abolish_module", 1) => SOME (BuiltinDirect "$tbl_abolish_module")
    | ("$tbl_abolish_subgoals", 3) => SOME (BuiltinDirect "$tbl_abolish_subgoals")
    | ("$tbl_get_residual", 2) => SOME (BuiltinDirect "$tbl_get_residual")
    | ("$tbl_call_residual_program", 2) => SOME (BuiltinDirect "$tbl_call_residual_program")
    | ("$tbl_begin_reeval", 1) => SOME (BuiltinDirect "$tbl_begin_reeval")
    | ("$tbl_finish_reeval", 2) => SOME (BuiltinDirect "$tbl_finish_reeval")

      (* Query reporting, dynamic call & REPL hooks *)
    | ("$report_binding", 2) => SOME (BuiltinDirect "$report_binding")
    | ("$call_dynamic", 2) => SOME (BuiltinDirect "$call_dynamic")
    | ("$repl_call", 2) => SOME (BuiltinDirect "$repl_call")
    | ("$format", 2) => SOME (BuiltinDirect "format")
    | ("$format", 3) => SOME (BuiltinDirect "format")
    | ("$statistics", 0) => SOME (BuiltinDirect "statistics")
    | ("$statistics", 2) => SOME (BuiltinDirect "statistics")
    | ("$working_directory", 2) => SOME (BuiltinDirect "working_directory")
    | ("$pwd", 0) => SOME (BuiltinDirect "pwd")
    | ("$cd", 0) => SOME (BuiltinDirect "cd")
    | ("$cd", 1) => SOME (BuiltinDirect "cd")
    | ("$protocol", 1) => SOME (BuiltinDirect "protocol")
    | ("$noprotocol", 0) => SOME (BuiltinDirect "noprotocol")

      (* Interactive / SWI utilities (gated off in strict ISO batch mode;
         strict-ISO REPL wraps the `$`-prefixed primitives via toplevel.pl) *)
    | ("format", 2) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "format")
        else NONE
    | ("format", 3) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "format")
        else NONE
    | ("statistics", 0) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "statistics")
        else NONE
    | ("statistics", 2) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "statistics")
        else NONE
    | ("working_directory", 2) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "working_directory")
        else NONE
    | ("pwd", 0) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "pwd")
        else NONE
    | ("cd", 0) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "cd")
        else NONE
    | ("cd", 1) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "cd")
        else NONE
    | ("protocol", 1) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "protocol")
        else NONE
    | ("noprotocol", 0) =>
        if #swiStrings ext orelse #swiDicts ext orelse #rationals ext orelse #attvar ext orelse #delimited ext then
          SOME (BuiltinDirect "noprotocol")
        else NONE
    | _ => NONE

  (* ---- AST variable & transparent-cut analysis ---- *)

  fun collectVarsRev (t : A.term, acc : string list) : string list =
    case t of
      A.Var (name, _) =>
        if strMember (name, acc) then acc else name :: acc
    | A.Anon _ => acc
    | A.Atom _ => acc
    | A.Int _ => acc
    | A.Float _ => acc
    | A.Rat _ => acc
    | A.String _ => acc
    | A.Compound (_, args, _) =>
        List.foldl collectVarsRev acc args
    | A.Dict (tag, kvs, _) =>
        List.foldl (fn ((_, v), a) => collectVarsRev (v, a)) (collectVarsRev (tag, acc)) kvs

  fun collectVars (t : A.term) : string list =
    List.rev (collectVarsRev (t, []))

  fun collectVarsList (ts : A.term list) : string list =
    List.rev (List.foldl collectVarsRev [] ts)

  (* Find all distinct variable names not in `alreadyBound` that appear in at
     least two distinct parts of `parts`. *)
  fun sharedUnboundVars (alreadyBound : string list, parts : A.term list list) : string list =
    let
      val partVars = List.map collectVarsList parts
      val allVars =
        List.rev
          (List.foldl
            (fn (vs, acc) =>
               List.foldl (fn (v, a) => if strMember (v, a) then a else v :: a) acc vs)
            [] partVars)
      fun countParts v =
        List.foldl (fn (vs, c) => if strMember (v, vs) then c + 1 else c) 0 partVars
    in
      List.filter (fn v => not (strMember (v, alreadyBound)) andalso countParts v >= 2) allVars
    end

  (* Returns `true` iff `goal` contains a `!` that is NOT shielded by an opaque
     ISO cut barrier (`->` condition, `\+`, `once`, `catch`, `reset`, `call/N`). *)
  fun containsTransparentCut (goal : A.term) : bool =
    case goal of
      A.Atom ("!", _) => true
    | A.Compound (":", [_, inner], _) => containsTransparentCut inner
    | A.Compound (",", [a, b], _) =>
        containsTransparentCut a orelse containsTransparentCut b
    | A.Compound (";", [A.Compound ("->", [_, thn], _), els], _) =>
        containsTransparentCut thn orelse containsTransparentCut els
    | A.Compound (";", [a, b], _) =>
        containsTransparentCut a orelse containsTransparentCut b
    | A.Compound ("->", [_, thn], _) =>
        containsTransparentCut thn
    | A.Compound ("\\+", _, _) => false
    | A.Compound ("once", [_], _) => false
    | A.Compound ("catch", [_, _, _], _) => false
    | A.Compound ("reset", [_, _, _], _) => false
    | A.Compound ("call", _, _) => false
    | _ => false

  fun flattenConj (t : A.term) : A.term list =
    case t of
      A.Compound (",", [a, b], _) => flattenConj a @ flattenConj b
    | A.Compound (":", [A.Atom (m, msp), A.Compound (",", [a, b], _)], _) =>
        flattenConj (A.Compound (":", [A.Atom (m, msp), a], A.spanOf a))
        @ flattenConj (A.Compound (":", [A.Atom (m, msp), b], A.spanOf b))
    | _ => [t]

  (* Flatten plain disjunctions `A ; B` where the left arm is NOT `C -> T`. *)
  fun flattenDisj (curMod : string, t : A.term) : (string * A.term) list =
    case t of
      A.Compound (";", [A.Compound ("->", _, _), _], _) => [(curMod, t)]
    | A.Compound (";", [a, b], _) =>
        flattenDisj (curMod, a) @ flattenDisj (curMod, b)
    | A.Compound (":", [A.Atom (m, _), inner], _) =>
        (case inner of
           A.Compound (";", [A.Compound ("->", _, _), _], _) => [(m, inner)]
         | A.Compound (";", _, _) => flattenDisj (m, inner)
         | _ => [(curMod, t)])
    | _ => [(curMod, t)]

  (* ---- Clause extraction & front-end expansion ---- *)

  type raw_clause = {
    pi : W.pi,
    headArgs : A.term list,
    body : A.term option,
    rawTerm : A.term,
    span : S.span
  }

  type pred_group = {
    pi : W.pi,
    clauses : raw_clause list
  }

  fun stripHeadMod (defaultMod : string, head : A.term) : string * A.term =
    case head of
      A.Compound (":", [A.Atom (m, _), inner], _) => (m, inner)
    | A.Compound (":", [bad, _], _) =>
        compileErr (A.spanOf bad, "type_error", "module qualifier in clause head must be an atom")
    | _ => (defaultMod, head)

  fun extractClause (defaultMod : string, term : A.term, sp : S.span) : raw_clause =
    let
      val (rawHead, bodyOpt) =
        case term of
          A.Compound (":-", [h, b], _) => (h, SOME b)
        | _ => (term, NONE)
      val (modName, innerHead) = stripHeadMod (defaultMod, rawHead)
      val (name, args) =
        case innerHead of
          A.Atom (nm, _) => (nm, [])
        | A.Compound (nm, xs, _) => (nm, xs)
        | _ => compileErr (A.spanOf innerHead, "type_error", "clause head must be callable")
    in
      {pi = {module = modName, name = name, arity = List.length args},
       headArgs = args,
       body = bodyOpt,
       rawTerm = term,
       span = sp}
    end

  fun parseDynDirectivePis (defaultMod : string, arg : A.term) : W.pi list =
    let
      fun go (m, t) =
        case t of
          A.Compound (",", [a, b], _) => go (m, a) @ go (m, b)
        | A.Compound (":", [A.Atom (m2, _), inner], _) => go (m2, inner)
        | A.Compound ("/", [A.Atom (nm, _), A.Int (n, _)], _) =>
            [{module = m, name = nm, arity = IntInf.toInt n}]
        | A.Compound ("//", [A.Atom (nm, _), A.Int (n, _)], _) =>
            [{module = m, name = nm, arity = IntInf.toInt n + 2}]
        | A.Compound ("as", [inner, _], _) => go (m, inner)
        | A.Atom ("[]", _) => []
        | A.Compound (".", _, _) =>
            (case A.asList t of
               SOME (elems, NONE) => List.concat (List.map (fn e => go (m, e)) elems)
             | _ => [])
        | _ => []
    in
      go (defaultMod, arg)
    end

  (* ---- SWI-7 functional dict `.` expansion (`D.k`, `D.get(K)`, `D.put(...)`) ---- *)

  fun prependGoals (gs : A.term list, body : A.term) : A.term =
    List.foldr (fn (g, acc) => A.Compound (",", [g, acc], A.spanOf g)) body gs

  fun appendGoals (body : A.term, gs : A.term list) : A.term =
    List.foldl (fn (g, acc) => A.Compound (",", [acc, g], A.spanOf g)) body gs

  fun expandDictDotsInTerm (nextTmp : int ref, t : A.term) : A.term * A.term list =
    case t of
      A.Compound ("$dict_dot", [dictExpr, funcExpr], sp) =>
        let
          val (d', g1) = expandDictDotsInTerm (nextTmp, dictExpr)
          val (f', g2) = expandDictDotsInTerm (nextTmp, funcExpr)
          val id = !nextTmp
          val () = nextTmp := id + 1
          val tmp = A.Var ("_DictDot_" ^ Int.toString id, sp)
          val evalGoal =
            A.Compound (":", [A.Atom ("swi", sp),
                              A.Compound ("$dict_eval", [d', f', tmp], sp)], sp)
        in
          (tmp, g1 @ g2 @ [evalGoal])
        end
    | A.Compound (nm, args, sp) =>
        let
          val (args', goalsList) =
            ListPair.unzip (List.map (fn a => expandDictDotsInTerm (nextTmp, a)) args)
        in
          (A.Compound (nm, args', sp), List.concat goalsList)
        end
    | A.Dict (tag, kvs, sp) =>
        let
          val (tag', gTag) = expandDictDotsInTerm (nextTmp, tag)
          val (kvs', gVals) =
            ListPair.unzip
              (List.map (fn (k, v) =>
                 let val (v', gv) = expandDictDotsInTerm (nextTmp, v) in
                   ((k, v'), gv)
                 end) kvs)
        in
          (A.Dict (tag', kvs', sp), gTag @ List.concat gVals)
        end
    | _ => (t, [])

  fun expandDictDotsInGoal (nextTmp : int ref, g : A.term) : A.term =
    let
      fun appendUnderExist (goal : A.term, gs : A.term list) : A.term =
        case goal of
          A.Compound ("^", [v, inner], sp) => A.Compound ("^", [v, appendUnderExist (inner, gs)], sp)
        | _ => appendGoals (goal, gs)

      fun expandAllSol (nm, args, sp) =
        let
          val tmpl = List.nth (args, 0)
          val genG = List.nth (args, 1)
          val bag = List.nth (args, 2)
          val (tmpl', tGs) = expandDictDotsInTerm (nextTmp, tmpl)
          val genG' = expandDictDotsInGoal (nextTmp, genG)
          val genWithTmpl =
            if List.null tGs then genG' else appendUnderExist (genG', tGs)
          val (bag', bGs) = expandDictDotsInTerm (nextTmp, bag)
        in
          (A.Compound (nm, [tmpl', genWithTmpl, bag'], sp), bGs)
        end
    in
      case g of
        A.Compound (",", [a, b], sp) =>
          A.Compound (",", [expandDictDotsInGoal (nextTmp, a), expandDictDotsInGoal (nextTmp, b)], sp)
      | A.Compound (";", [a, b], sp) =>
          A.Compound (";", [expandDictDotsInGoal (nextTmp, a), expandDictDotsInGoal (nextTmp, b)], sp)
      | A.Compound ("->", [a, b], sp) =>
          A.Compound ("->", [expandDictDotsInGoal (nextTmp, a), expandDictDotsInGoal (nextTmp, b)], sp)
      | A.Compound ("*->", [a, b], sp) =>
          A.Compound ("*->", [expandDictDotsInGoal (nextTmp, a), expandDictDotsInGoal (nextTmp, b)], sp)
      | A.Compound ("\\+", [a], sp) =>
          A.Compound ("\\+", [expandDictDotsInGoal (nextTmp, a)], sp)
      | A.Compound ("once", [a], sp) =>
          A.Compound ("once", [expandDictDotsInGoal (nextTmp, a)], sp)
      | A.Compound ("call", [a], sp) =>
          A.Compound ("call", [expandDictDotsInGoal (nextTmp, a)], sp)
      | A.Compound ("catch", [bodyG, pat, recG], sp) =>
          let
            val (pat', patGs) = expandDictDotsInTerm (nextTmp, pat)
            val bodyG' = expandDictDotsInGoal (nextTmp, bodyG)
            val recG' = expandDictDotsInGoal (nextTmp, recG)
          in
            prependGoals (patGs, A.Compound ("catch", [bodyG', pat', recG'], sp))
          end
      | A.Compound ("reset", [bodyG, ball, cont], sp) =>
          let
            val (ball', bGs) = expandDictDotsInTerm (nextTmp, ball)
            val (cont', cGs) = expandDictDotsInTerm (nextTmp, cont)
            val bodyG' = expandDictDotsInGoal (nextTmp, bodyG)
          in
            prependGoals (bGs @ cGs, A.Compound ("reset", [bodyG', ball', cont'], sp))
          end
      | A.Compound (":", [modTerm, inner], sp) =>
          (case modTerm of
             A.Atom _ =>
               (case inner of
                  A.Compound (",", _, _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound (";", _, _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("->", _, _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("*->", _, _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("\\+", _, _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("once", _, _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("call", [_], _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("catch", [_, _, _], _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound ("reset", [_, _, _], _) => A.Compound (":", [modTerm, expandDictDotsInGoal (nextTmp, inner)], sp)
                | A.Compound (nm, args, isp) =>
                    if (nm = "findall" orelse nm = "bagof" orelse nm = "setof") andalso List.length args = 3 then
                      let val (c', bGs) = expandAllSol (nm, args, isp) in
                        prependGoals (bGs, A.Compound (":", [modTerm, c'], sp))
                      end
                    else
                      let
                        val (args', gs) =
                          ListPair.unzip (List.map (fn a => expandDictDotsInTerm (nextTmp, a)) args)
                      in
                        prependGoals (List.concat gs, A.Compound (":", [modTerm, A.Compound (nm, args', isp)], sp))
                      end
                | _ => g)
           | _ =>
               let
                 val (mod', gMod) = expandDictDotsInTerm (nextTmp, modTerm)
                 val inner' = expandDictDotsInGoal (nextTmp, inner)
               in
                 prependGoals (gMod, A.Compound (":", [mod', inner'], sp))
               end)
      | A.Compound (nm, args, sp) =>
          if (nm = "findall" orelse nm = "bagof" orelse nm = "setof") andalso List.length args = 3 then
            let val (c', bGs) = expandAllSol (nm, args, sp) in
              prependGoals (bGs, c')
            end
          else
            let
              val (args', gs) =
                ListPair.unzip (List.map (fn a => expandDictDotsInTerm (nextTmp, a)) args)
            in
              prependGoals (List.concat gs, A.Compound (nm, args', sp))
            end
      | _ => g
    end

  fun expandDictDotsInClause (rc : raw_clause) : raw_clause =
    let
      val nextTmp = ref 0
      val (headArgs', headGsList) =
        ListPair.unzip (List.map (fn a => expandDictDotsInTerm (nextTmp, a)) (#headArgs rc))
      val headGs = List.concat headGsList
      val body' =
        case (#body rc, headGs) of
          (NONE, []) => NONE
        | (NONE, g0 :: gs) => SOME (appendGoals (g0, gs))
        | (SOME b, []) => SOME (expandDictDotsInGoal (nextTmp, b))
        | (SOME b, gs) => SOME (prependGoals (gs, expandDictDotsInGoal (nextTmp, b)))
      val rawTerm' =
        if !nextTmp = 0 then #rawTerm rc
        else
          let
            val sp = #span rc
            val headInner =
              if List.null headArgs' then A.Atom (#name (#pi rc), sp)
              else A.Compound (#name (#pi rc), headArgs', sp)
            val qualHead = A.Compound (":", [A.Atom (#module (#pi rc), sp), headInner], sp)
          in
            case body' of
              NONE => qualHead
            | SOME b => A.Compound (":-", [qualHead, b], sp)
          end
    in
      {pi = #pi rc,
       headArgs = headArgs',
       body = body',
       rawTerm = rawTerm',
       span = #span rc}
    end

  fun expandResolvedProgram (cfg : config, resolved : M.resolved_program)
      : {clauses : (string * A.term * S.span) list,
         dynamicPis : W.pi list,
         tabledPis : W.pi list,
         idgInits : (W.pi * string list) list,
         tableRegDirectives : (string * A.term * S.span) list} =
    let
      val clausesAcc : (string * A.term * S.span) list ref = ref []
      val dynAcc : W.pi list ref = ref []
      val tabledAcc : W.pi list ref = ref []
      val idgAcc : (W.pi * string list) list ref = ref []
      val tableRegAcc : (string * A.term * S.span) list ref = ref []

      fun addDyn pi =
        if piMember (pi, !dynAcc) then () else dynAcc := pi :: !dynAcc

      fun addTabled pi =
        if piMember (pi, !tabledAcc) then () else tabledAcc := pi :: !tabledAcc

      fun qualForModule (curMod : string, arg : A.term, sp : S.span) : A.term =
        case arg of
          A.Compound (":", [A.Atom _, _], _) => arg
        | _ => A.Compound (":", [A.Atom (curMod, sp), arg], sp)

      fun processModule (rm : M.resolved_module) =
        let
          val curMod = #name rm
          val () =
            List.app (fn (pd : M.pred_def) =>
              if #isDynamic pd then addDyn (#qualified pd) else ()) (#preds rm)

          val dirItems : A.program_item list =
            List.mapPartial
              (fn M.DirTable (arg, sp) =>
                    if #expandTable cfg then
                      SOME (A.Directive (A.Compound ("table", [qualForModule (curMod, arg, sp)], sp), sp))
                    else NONE
                | M.DirDynamic (_, SOME rawTerm, sp) =>
                    if #expandTable cfg then
                      SOME (A.Directive (A.Compound ("dynamic", [qualForModule (curMod, rawTerm, sp)], sp), sp))
                    else NONE
                | M.DirChrConstraint (arg, sp) =>
                    if #expandChr cfg then
                      SOME (A.Directive (A.Compound ("chr_constraint", [arg], sp), sp))
                    else NONE
                | M.DirChrType (arg, sp) =>
                    if #expandChr cfg then
                      SOME (A.Directive (A.Compound ("chr_type", [arg], sp), sp))
                    else NONE
                | M.DirChrOption (k, v, sp) =>
                    if #expandChr cfg then
                      SOME (A.Directive (A.Compound ("chr_option", [k, v], sp), sp))
                    else NONE
                | _ => NONE)
              (#directives rm)

          val clauseItems : A.program_item list =
            List.map (fn (t, sp) => A.Clause (t, sp)) (#clauses rm)

          val items0 = dirItems @ clauseItems
          val items1 = if #expandDcg cfg then D.expandItems items0 else items0
          val items2 =
            if #expandTable cfg then
              let val res = T.expandItems items1 in
                List.app (fn (ts : T.table_spec) =>
                  let val m = case #module ts of SOME s => s | NONE => curMod in
                    addTabled {module = m, name = #name ts, arity = #arity ts}
                  end) (#tabled res);
                List.app (fn (ds : T.incr_dynamic_spec) =>
                  let
                    val m = case #module ds of SOME s => s | NONE => curMod
                    val pi = {module = m, name = #name ds, arity = #arity ds}
                    val flags =
                      if #incremental ds then ["incremental"] else []
                  in
                    addDyn pi;
                    if not (List.null flags) then idgAcc := (pi, flags) :: !idgAcc else ()
                  end) (#incrementalDynamics res);
                #items res
              end
            else items1
          val items3 =
            if #expandChr cfg then
              #items (C.compileItems items2)
            else items2

          val () =
            List.app
              (fn A.Clause (t, sp) => clausesAcc := (curMod, t, sp) :: !clausesAcc
                | A.Directive (A.Compound ("dynamic", [arg], _), _) =>
                    List.app addDyn (parseDynDirectivePis (curMod, arg))
                | A.Directive (goal as A.Compound ("$table_register", [_, _], _), sp) =>
                    tableRegAcc := (curMod, goal, sp) :: !tableRegAcc
                | A.Directive (goal as A.Compound ("$idg_dynamic", [_, _], _), sp) =>
                    tableRegAcc := (curMod, goal, sp) :: !tableRegAcc
                | A.Directive _ => ())
              items3
        in
          ()
        end

      val () = List.app processModule (#modules resolved)
    in
      {clauses = List.rev (!clausesAcc),
       dynamicPis = List.rev (!dynAcc),
       tabledPis = List.rev (!tabledAcc),
       idgInits = List.rev (!idgAcc),
       tableRegDirectives = List.rev (!tableRegAcc)}
    end

  fun groupClauses (raws : raw_clause list) : pred_group list =
    let
      fun addOne (rc : raw_clause, groups : pred_group list) : pred_group list =
        let
          fun go [] = [{pi = #pi rc, clauses = [rc]}]
            | go ((g : pred_group) :: rest) =
                if W.piEq (#pi g, #pi rc) then
                  {pi = #pi g, clauses = #clauses g @ [rc]} :: rest
                else
                  g :: go rest
        in
          go groups
        end
    in
      List.foldl addOne [] raws
    end

  (* ---- Shared compiler state (atom/functor tables, lifted helpers, stubs) ---- *)

  type compiler_ctx = {
    cfg : config,
    ext : ext_flags,
    entryModule : string,
    atoms : PlTerm.atom_table,
    functors : PlTerm.functor_table,
    definedPis : W.pi list ref,
    dynamicPis : W.pi list,
    tabledPis : W.pi list,
    liftedProcs : W.proc list ref,
    referencedPis : W.pi list ref,
    usedRepeat : bool ref,
    usedMetaCall1 : bool ref,
    nextHelperId : int ref
  }

  fun internAtom (cx : compiler_ctx, s : string) : int =
    PlTerm.internAtom (#atoms cx, s)

  fun internFunctor (cx : compiler_ctx, name : string, arity : int) : int =
    PlTerm.internFunctor (#functors cx, internAtom (cx, name), arity)

  fun isDefinedProc (cx : compiler_ctx, pi : W.pi) : bool =
    piMember (pi, !(#definedPis cx))

  fun registerDefinedProc (cx : compiler_ctx, pi : W.pi) : unit =
    if piMember (pi, !(#definedPis cx)) then ()
    else #definedPis cx := pi :: !(#definedPis cx)

  fun noteReference (cx : compiler_ctx, pi : W.pi) : unit =
    if piMember (pi, !(#referencedPis cx)) then ()
    else #referencedPis cx := pi :: !(#referencedPis cx)

  fun freshHelperPi (cx : compiler_ctx, modName : string, prefix : string, arity : int) : W.pi =
    let
      fun loop () =
        let
          val id = !(#nextHelperId cx)
          val () = #nextHelperId cx := id + 1
          val cand : W.pi = {module = modName, name = prefix ^ Int.toString id, arity = arity}
        in
          if isDefinedProc (cx, cand) then loop ()
          else (registerDefinedProc (cx, cand); cand)
        end
    in
      loop ()
    end

  val repeatPi : W.pi = {module = "system", name = "$repeat", arity = 0}
  val metaCall1Pi : W.pi = {module = "system", name = "$meta_call", arity = 1}
  val metaCallOpaque2Pi : W.pi = {module = "system", name = "$meta_call_opaque", arity = 2}
  val metaCallCut3Pi : W.pi = {module = "system", name = "$meta_call_cut", arity = 3}

  (* ---- Per-procedure basic-block builder ---- *)

  type proc_builder = {
    cx : compiler_ctx,
    pi : W.pi,
    arity : int,
    nextReg : int ref,
    nextLbl : int ref,
    blocks : W.block list ref,
    curLbl : int ref,
    curInstrs : W.instr list ref,
    closed : bool ref,
    lastSpan : (string * int * int) option ref
  }

  fun newProcBuilder (cx : compiler_ctx, pi : W.pi) : proc_builder = {
    cx = cx,
    pi = pi,
    arity = #arity pi,
    nextReg = ref (#arity pi),
    nextLbl = ref 0,
    blocks = ref [],
    curLbl = ref ~1,
    curInstrs = ref [],
    closed = ref true,
    lastSpan = ref NONE
  }

  fun freshReg (pb : proc_builder) : int =
    let val r = !(#nextReg pb) in
      #nextReg pb := r + 1;
      r
    end

  fun freshLbl (pb : proc_builder) : int =
    let val l = !(#nextLbl pb) in
      #nextLbl pb := l + 1;
      l
    end

  fun startBlock (pb : proc_builder, lbl : int) : unit =
    (#curLbl pb := lbl;
     #curInstrs pb := [];
     #closed pb := false;
     #lastSpan pb := NONE)

  fun pushInstr (pb : proc_builder, ins : W.instr) : unit =
    if !(#closed pb) then ()
    else #curInstrs pb := ins :: !(#curInstrs pb)

  fun emitSpan (pb : proc_builder, sp : S.span) : unit =
    if not (#enableSpans (#cfg (#cx pb))) orelse !(#closed pb) then ()
    else if #line sp <= 0 then ()
    else
      let val key = (#file sp, #line sp, #column sp) in
        case !(#lastSpan pb) of
          SOME prev =>
            if prev = key then ()
            else (#lastSpan pb := SOME key; pushInstr (pb, W.Span key))
        | NONE =>
            (#lastSpan pb := SOME key; pushInstr (pb, W.Span key))
      end

  fun closeBlock (pb : proc_builder, termIns : W.instr) : unit =
    if !(#closed pb) then ()
    else
      let
        val instrs = List.rev (termIns :: !(#curInstrs pb))
        val blk : W.block = {label = !(#curLbl pb), instrs = instrs}
      in
        #blocks pb := blk :: !(#blocks pb);
        #curInstrs pb := [];
        #closed pb := true
      end

  fun emitSingleBlock (pb : proc_builder, lbl : int, instrs : W.instr list) : unit =
    #blocks pb := {label = lbl, instrs = instrs} :: !(#blocks pb)

  fun finishProc (pb : proc_builder, entryLbl : int, isDynamic : bool) : W.proc =
    let
      val sortedBlocks =
        sortBy (fn (a : W.block, b : W.block) => Int.compare (#label a, #label b))
               (!(#blocks pb))
    in
      {pi = #pi pb,
       det = W.Nondet,
       shift_free = not isDynamic,
       dynamic = isDynamic,
       arity = #arity pb,
       nregs = !(#nextReg pb),
       entry = entryLbl,
       blocks = sortedBlocks}
    end

  (* ---- Variable map ---- *)

  type var_map = (string * int) list

  fun lookupVar (vm : var_map, name : string) : int option =
    case List.find (fn (n, _) => n = name) vm of
      SOME (_, r) => SOME r
    | NONE => NONE

  fun bindVar (vm : var_map, name : string, r : int) : var_map =
    (name, r) :: vm

  fun boundVarNames (vm : var_map) : string list =
    List.map #1 vm

  (* ---- Term compilation: Put (construction) and Get (unification) ---- *)

  (* Compile `term` into a register containing its constructed runtime value,
     updating `vm` with fresh `PutVar`s for newly encountered named variables. *)
  fun compilePutTerm (pb : proc_builder, term : A.term, vm : var_map) : int * var_map =
    let val cx = #cx pb in
      case term of
        A.Anon _ =>
          let val r = freshReg pb in
            pushInstr (pb, W.PutVar r);
            (r, vm)
          end
      | A.Var (name, _) =>
          (case lookupVar (vm, name) of
             SOME r => (r, vm)
           | NONE =>
               let val r = freshReg pb in
                 pushInstr (pb, W.PutVar r);
                 (r, bindVar (vm, name, r))
               end)
      | A.Atom (s, _) =>
          let val r = freshReg pb in
            pushInstr (pb, W.PutAtom (r, internAtom (cx, s)));
            (r, vm)
          end
      | A.Int (z, _) =>
          let val r = freshReg pb in
            pushInstr (pb, W.PutInt (r, z));
            (r, vm)
          end
      | A.Float (f, _) =>
          let val r = freshReg pb in
            pushInstr (pb, W.PutFloat (r, f));
            (r, vm)
          end
      | A.String (s, _) =>
          let val r = freshReg pb in
            pushInstr (pb, W.PutString (r, s));
            (r, vm)
          end
      | A.Rat ((p, q), sp) =>
          let
            val (p', q') = normalizeRat (p, q, sp)
            val r = freshReg pb
          in
            pushInstr (pb, W.PutRat (r, p', q'));
            (r, vm)
          end
      | A.Compound (s, [], _) =>
          let val r = freshReg pb in
            pushInstr (pb, W.PutAtom (r, internAtom (cx, s)));
            (r, vm)
          end
      | A.Compound (".", [h, t], _) =>
          let
            val (rh, vm1) = compilePutTerm (pb, h, vm)
            val (rt, vm2) = compilePutTerm (pb, t, vm1)
            val dst = freshReg pb
          in
            pushInstr (pb, W.PutList (dst, rh, rt));
            (dst, vm2)
          end
      | A.Compound (s, args, _) =>
          let
            val (argRegsRev, vm') =
              List.foldl
                (fn (arg, (rs, m)) =>
                   let val (r, m') = compilePutTerm (pb, arg, m) in
                     (r :: rs, m')
                   end)
                ([], vm) args
            val argRegs = List.rev argRegsRev
            val fid = internFunctor (cx, s, List.length args)
            val dst = freshReg pb
          in
            pushInstr (pb, W.PutStr (dst, fid, argRegs));
            (dst, vm')
          end
      | A.Dict (tag, kvs, _) =>
          let
            val (rTag, vm1) = compilePutTerm (pb, tag, vm)
            val (pairsRev, vm2) =
              List.foldl
                (fn ((k, v), (ps, m)) =>
                   let
                     val kid = internAtom (cx, k)
                     val (rv, m') = compilePutTerm (pb, v, m)
                   in
                     ((kid, rv) :: ps, m')
                   end)
                ([], vm1) kvs
            val dst = freshReg pb
          in
            pushInstr (pb, W.PutDict (dst, rTag, List.rev pairsRev));
            (dst, vm2)
          end
    end

  (* Compile unification of AST pattern `pat` against an already-populated
     register `targetReg`, updating `vm` with newly bound variables. *)
  fun compileGetTerm (pb : proc_builder, pat : A.term, targetReg : int, vm : var_map) : var_map =
    let val cx = #cx pb in
      case pat of
        A.Anon _ => vm
      | A.Var (name, _) =>
          (case lookupVar (vm, name) of
             SOME r =>
               (if r <> targetReg then pushInstr (pb, W.GetVal (r, targetReg)) else ();
                vm)
           | NONE =>
               (* Registers in WAM-lite are SSA-like: aliasing `targetReg`
                  directly avoids redundant `GetVar` copies. *)
               bindVar (vm, name, targetReg))
      | A.Atom (s, _) =>
          (pushInstr (pb, W.GetAtom (internAtom (cx, s), targetReg)); vm)
      | A.Int (z, _) =>
          (pushInstr (pb, W.GetInt (z, targetReg)); vm)
      | A.Float (f, _) =>
          (pushInstr (pb, W.GetFloat (f, targetReg)); vm)
      | A.String (s, _) =>
          (pushInstr (pb, W.GetString (s, targetReg)); vm)
      | A.Rat ((p, q), sp) =>
          let val (p', q') = normalizeRat (p, q, sp) in
            pushInstr (pb, W.GetRat (p', q', targetReg));
            vm
          end
      | A.Compound (s, [], _) =>
          (pushInstr (pb, W.GetAtom (internAtom (cx, s), targetReg)); vm)
      | A.Compound (".", [h, t], _) =>
          let
            val rh = freshReg pb
            val rt = freshReg pb
            val (vm1, postH) =
              case h of
                A.Anon _ => (vm, NONE)
              | A.Var (nm, _) =>
                  (case lookupVar (vm, nm) of
                     NONE => (bindVar (vm, nm, rh), NONE)
                   | SOME _ => (vm, SOME (h, rh)))
              | _ => (vm, SOME (h, rh))
            val (vm2, postT) =
              case t of
                A.Anon _ => (vm1, NONE)
              | A.Var (nm, _) =>
                  (case lookupVar (vm1, nm) of
                     NONE => (bindVar (vm1, nm, rt), NONE)
                   | SOME _ => (vm1, SOME (t, rt)))
              | _ => (vm1, SOME (t, rt))
            val () = pushInstr (pb, W.GetList (targetReg, rh, rt))
            val vm3 =
              case postH of
                NONE => vm2
              | SOME (ph, r) => compileGetTerm (pb, ph, r, vm2)
            val vm4 =
              case postT of
                NONE => vm3
              | SOME (pt, r) => compileGetTerm (pb, pt, r, vm3)
          in
            vm4
          end
      | A.Compound (s, args, _) =>
          let
            val ar = List.length args
            val fid = internFunctor (cx, s, ar)
            val (argRegsRev, postRev, vm1) =
              List.foldl
                (fn (arg, (rs, posts, m)) =>
                   let val ri = freshReg pb in
                     case arg of
                       A.Anon _ => (ri :: rs, posts, m)
                     | A.Var (nm, _) =>
                         (case lookupVar (m, nm) of
                            NONE => (ri :: rs, posts, bindVar (m, nm, ri))
                          | SOME _ => (ri :: rs, (arg, ri) :: posts, m))
                     | _ => (ri :: rs, (arg, ri) :: posts, m)
                   end)
                ([], [], vm) args
            val () = pushInstr (pb, W.GetStr (fid, ar, targetReg, List.rev argRegsRev))
          in
            List.foldl (fn ((p, r), m) => compileGetTerm (pb, p, r, m)) vm1 (List.rev postRev)
          end
      | A.Dict _ =>
          let val (rDict, vm1) = compilePutTerm (pb, pat, vm) in
            pushInstr (pb, W.GetVal (rDict, targetReg));
            vm1
          end
    end

  (* Compile inline unification `lhs = rhs`. *)
  fun compileUnify (pb : proc_builder, lhs : A.term, rhs : A.term, vm : var_map) : var_map =
    case (lhs, rhs) of
      (A.Anon _, _) => vm
    | (_, A.Anon _) => vm
    | (A.Var (x, _), A.Var (y, _)) =>
        (case (lookupVar (vm, x), lookupVar (vm, y)) of
           (SOME rx, SOME ry) =>
             (if rx <> ry then pushInstr (pb, W.GetVal (rx, ry)) else (); vm)
         | (SOME rx, NONE) => bindVar (vm, y, rx)
         | (NONE, SOME ry) => bindVar (vm, x, ry)
         | (NONE, NONE) =>
             let val r = freshReg pb in
               pushInstr (pb, W.PutVar r);
               if x = y then bindVar (vm, x, r)
               else bindVar (bindVar (vm, x, r), y, r)
             end)
    | (A.Var (x, _), _) =>
        (case lookupVar (vm, x) of
           SOME rx => compileGetTerm (pb, rhs, rx, vm)
         | NONE =>
             (* If `x` also appears inside `rhs` (e.g. rational tree `X = f(X)`),
                allocate `X` first so `compileGetTerm` unifies properly! *)
             if strMember (x, collectVars rhs) then
               let val rx = freshReg pb in
                 pushInstr (pb, W.PutVar rx);
                 compileGetTerm (pb, rhs, rx, bindVar (vm, x, rx))
               end
             else
               let val (rr, vm1) = compilePutTerm (pb, rhs, vm) in
                 bindVar (vm1, x, rr)
               end)
    | (_, A.Var (y, _)) =>
        compileUnify (pb, rhs, lhs, vm)
    | _ =>
        let val (rl, vm1) = compilePutTerm (pb, lhs, vm) in
          compileGetTerm (pb, rhs, rl, vm1)
        end

  (* Pre-emit `PutVar` for each variable name in `names` not already in `vm`. *)
  fun preAllocVars (pb : proc_builder, names : string list, vm : var_map) : var_map =
    List.foldl
      (fn (v, m) =>
         case lookupVar (m, v) of
           SOME _ => m
         | NONE =>
             let val r = freshReg pb in
               pushInstr (pb, W.PutVar r);
               bindVar (m, v, r)
             end)
      vm names

  (* ---- Control-flow & body compiler ---- *)

  datatype cut_ctx =
      CutLocal             (* `!` uses `Wam.NeckCut` (current procedure's `b0`) *)
    | CutViaReg of int     (* `!` uses `Wam.Cut r` (enclosing clause's saved `b0`) *)

  datatype cont_target =
      ContProceed          (* tail position: `Proceed` or `Execute` *)
    | ContJump of int      (* non-tail position: jump to `lbl` *)

  fun finishCont (pb : proc_builder, cont : cont_target) : unit =
    case cont of
      ContProceed => closeBlock (pb, W.Proceed)
    | ContJump l => closeBlock (pb, W.Jump l)

  fun emitChoiceChain (pb : proc_builder, lbls : int list) : int =
    case lbls of
      [] =>
        let val l = freshLbl pb in
          emitSingleBlock (pb, l, [W.Fail]);
          l
        end
    | [l] => l
    | [l1, l2] =>
        let
          val lTry = freshLbl pb
          val lTrust = freshLbl pb
        in
          emitSingleBlock (pb, lTry, [W.Try (l1, lTrust)]);
          emitSingleBlock (pb, lTrust, [W.Trust l2]);
          lTry
        end
    | l1 :: rest =>
        let
          fun buildRetry [lk] =
                let val lTrust = freshLbl pb in
                  emitSingleBlock (pb, lTrust, [W.Trust lk]);
                  lTrust
                end
            | buildRetry (li :: rs) =
                let
                  val lNext = buildRetry rs
                  val lRet = freshLbl pb
                in
                  emitSingleBlock (pb, lRet, [W.Retry (li, lNext)]);
                  lRet
                end
            | buildRetry [] =
                let val l = freshLbl pb in
                  emitSingleBlock (pb, l, [W.Fail]);
                  l
                end
          val lAlt = buildRetry rest
          val lTry = freshLbl pb
        in
          emitSingleBlock (pb, lTry, [W.Try (l1, lAlt)]);
          lTry
        end

  (* Check if a goal is a statically known callable term (for static `call/N`). *)
  fun splitStaticCallable (defaultMod : string, g : A.term) : (string * string * A.term list * S.span) option =
    case g of
      A.Compound (":", [A.Atom (m, _), inner], _) => splitStaticCallable (m, inner)
    | A.Atom (nm, sp) => SOME (defaultMod, nm, [], sp)
    | A.Compound (nm, args, sp) =>
        if nm = ":" then NONE
        else SOME (defaultMod, nm, args, sp)
    | _ => NONE

  fun buildExtendedGoal (m : string, nm : string, args : A.term list, extra : A.term list, sp : S.span) : A.term =
    let
      val allArgs = args @ extra
      val base =
        if List.null allArgs then A.Atom (nm, sp)
        else A.Compound (nm, allArgs, sp)
    in
      A.Compound (":", [A.Atom (m, sp), base], sp)
    end

  fun compileGoals
      (pb : proc_builder, curMod : string, goals : A.term list,
       vm : var_map, cutCtx : cut_ctx, cont : cont_target) : unit =
    case goals of
      [] => finishCont (pb, cont)
    | g :: rest =>
        let
          val cx = #cx pb
          val () = emitSpan (pb, A.spanOf g)

          (* Emit a call or tail-call to `pi` with `argRegs` and compile `rest`. *)
          fun emitProcCall (pi : W.pi, argRegs : int list, vmAfter : var_map) : unit =
            case (rest, cont) of
              ([], ContProceed) => closeBlock (pb, W.Execute (pi, argRegs))
            | ([], ContJump l) => closeBlock (pb, W.Call (pi, argRegs, l))
            | (_ :: _, _) =>
                let val lRest = freshLbl pb in
                  closeBlock (pb, W.Call (pi, argRegs, lRest));
                  startBlock (pb, lRest);
                  compileGoals (pb, curMod, rest, vmAfter, cutCtx, cont)
                end

          (* Lift `Cond -> Then ; Else` into a fresh helper `$ite_k` so
             `NeckCut` inside `$ite_k` cuts ONLY `Else` and `Cond`'s choices,
             while transparent `!` in `Then`/`Else` cuts via `OuterCutReg`. *)
          fun compileIfThenElse (modHere : string, condG : A.term, thenG : A.term, elseG : A.term) : unit =
            let
              val needsOuterCut =
                containsTransparentCut thenG orelse containsTransparentCut elseG
              val (outerCutRegOpt : int option) =
                if not needsOuterCut then NONE
                else
                  case cutCtx of
                    CutViaReg r => SOME r
                  | CutLocal =>
                      let val rCut = freshReg pb in
                        pushInstr (pb, W.GetLevel rCut);
                        SOME rCut
                      end

              val iteVars = collectVarsList [condG, thenG, elseG]
              val restVars = collectVarsList rest
              val envVars =
                List.filter (fn v => Option.isSome (lookupVar (vm, v)) orelse strMember (v, restVars))
                            iteVars
              val vm1 = preAllocVars (pb, envVars, vm)
              val envArgRegs = List.map (fn v => valOf (lookupVar (vm1, v))) envVars
              val allArgRegs =
                case outerCutRegOpt of
                  SOME rCut => envArgRegs @ [rCut]
                | NONE => envArgRegs

              val nEnv = List.length envVars
              val helperArity = List.length allArgRegs
              val helperPi = freshHelperPi (cx, modHere, "$ite_", helperArity)
              val hpb = newProcBuilder (cx, helperPi)

              fun initVm ([], _, acc) = acc
                | initVm (v :: vs, i, acc) = initVm (vs, i + 1, bindVar (acc, v, i))
              val hvm0 = initVm (envVars, 0, [])
              val thenElseCut =
                if needsOuterCut then CutViaReg nEnv else CutLocal

              val lEntry = freshLbl hpb
              val lRunCond = freshLbl hpb
              val lCommit = freshLbl hpb
              val lElse = freshLbl hpb

              val () = startBlock (hpb, lEntry)
              val sharedLocal = sharedUnboundVars (boundVarNames hvm0, [[condG], [thenG], [elseG]])
              val hvm1 = preAllocVars (hpb, sharedLocal, hvm0)
              val () = closeBlock (hpb, W.Try (lRunCond, lElse))

              (* Compile condition with opaque cut barrier *)
              val () =
                if containsTransparentCut condG then
                  let
                    (* Lift `Cond` into `$cond_m` so `!` inside `Cond` uses
                       `$cond_m`'s `b0` (which points to `lElse`, keeping `Else`
                       intact if `Cond` cuts and then fails!). *)
                    val cVars =
                      List.filter (fn v => Option.isSome (lookupVar (hvm1, v))) (collectVars condG)
                    val cArgRegs = List.map (fn v => valOf (lookupVar (hvm1, v))) cVars
                    val condPi = freshHelperPi (cx, modHere, "$cond_", List.length cVars)
                    val cpb = newProcBuilder (cx, condPi)
                    val cvm0 = initVm (cVars, 0, [])
                    val lcEntry = freshLbl cpb
                    val () = startBlock (cpb, lcEntry)
                    val () = compileGoals (cpb, modHere, [condG], cvm0, CutLocal, ContProceed)
                    val () = #liftedProcs cx := finishProc (cpb, lcEntry, false) :: !(#liftedProcs cx)
                  in
                    startBlock (hpb, lRunCond);
                    closeBlock (hpb, W.Call (condPi, cArgRegs, lCommit))
                  end
                else
                  (startBlock (hpb, lRunCond);
                   compileGoals (hpb, modHere, [condG], hvm1, CutLocal, ContJump lCommit))

              (* Commit block: NeckCut cuts `lElse` and `Cond`'s choices, then run `Then`. *)
              val () = startBlock (hpb, lCommit)
              val () = pushInstr (hpb, W.NeckCut)
              val () = compileGoals (hpb, modHere, [thenG], hvm1, thenElseCut, ContProceed)

              (* Else block *)
              val () = startBlock (hpb, lElse)
              val () = compileGoals (hpb, modHere, [elseG], hvm1, thenElseCut, ContProceed)

              val () = #liftedProcs cx := finishProc (hpb, lEntry, false) :: !(#liftedProcs cx)
            in
              emitProcCall (helperPi, allArgRegs, vm1)
            end

          (* Lift `catch(Goal, Ball, Recovery)` into `$catch_k`. *)
          fun compileCatch (modHere : string, bodyG : A.term, ballPat : A.term, recG : A.term) : unit =
            let
              val catchVars = collectVarsList [bodyG, ballPat, recG]
              val restVars = collectVarsList rest
              val envVars =
                List.filter (fn v => Option.isSome (lookupVar (vm, v)) orelse strMember (v, restVars))
                            catchVars
              val vm1 = preAllocVars (pb, envVars, vm)
              val argRegs = List.map (fn v => valOf (lookupVar (vm1, v))) envVars

              val helperPi = freshHelperPi (cx, modHere, "$catch_", List.length envVars)
              val hpb = newProcBuilder (cx, helperPi)
              fun initVm ([], _, acc) = acc
                | initVm (v :: vs, i, acc) = initVm (vs, i + 1, bindVar (acc, v, i))
              val hvm0 = initVm (envVars, 0, [])

              val lEntry = freshLbl hpb
              val lBody = freshLbl hpb
              val lHandler = freshLbl hpb
              val lMatch = freshLbl hpb
              val lRethrow = freshLbl hpb
              val rCaught = freshReg hpb

              val () = startBlock (hpb, lEntry)
              val sharedLocal = sharedUnboundVars (boundVarNames hvm0, [[bodyG], [ballPat], [recG]])
              val hvm1 = preAllocVars (hpb, sharedLocal, hvm0)
              val () = closeBlock (hpb, W.Catch (lBody, rCaught, lHandler))

              (* Body executes with opaque cut barrier (`Catch` sets `b0 = bodyCp`) *)
              val () = startBlock (hpb, lBody)
              val () = compileGoals (hpb, modHere, [bodyG], hvm1, CutLocal, ContProceed)

              (* Handler unifies `rCaught` with `ballPat`; re-throws on mismatch. *)
              val () = startBlock (hpb, lHandler)
              val () = closeBlock (hpb, W.Try (lMatch, lRethrow))

              val () = startBlock (hpb, lMatch)
              val hvm2 = compileGetTerm (hpb, ballPat, rCaught, hvm1)
              val () = pushInstr (hpb, W.NeckCut)
              val () = compileGoals (hpb, modHere, [recG], hvm2, CutLocal, ContProceed)

              val () = startBlock (hpb, lRethrow)
              val () = closeBlock (hpb, W.Throw rCaught)

              val () = #liftedProcs cx := finishProc (hpb, lEntry, false) :: !(#liftedProcs cx)
            in
              emitProcCall (helperPi, argRegs, vm1)
            end

          (* Compile `reset(Goal, Ball, Cont)` inline with `Wam.Reset` so
             `WamLint` sees delimited `Shift` inside `Goal` cleanly. *)
          fun compileReset (modHere : string, bodyG : A.term, ballPat : A.term, contPat : A.term) : unit =
            let
              val shared = sharedUnboundVars (boundVarNames vm, [[bodyG], [ballPat], [contPat], rest])
              val vm1 = preAllocVars (pb, shared, vm)
              val rBallOut = freshReg pb
              val rContOut = freshReg pb
              val lBody = freshLbl pb
              val lAfter = freshLbl pb
            in
              closeBlock (pb, W.Reset (lBody, rBallOut, rContOut, lAfter));
              (* Body executes under prompt with `ContProceed` and opaque cut barrier *)
              startBlock (pb, lBody);
              compileGoals (pb, modHere, [bodyG], vm1, CutLocal, ContProceed);
              (* Continuation after normal completion or shift *)
              startBlock (pb, lAfter);
              let
                val vm2 = compileGetTerm (pb, ballPat, rBallOut, vm1)
                val vm3 = compileGetTerm (pb, contPat, rContOut, vm2)
              in
                compileGoals (pb, curMod, rest, vm3, cutCtx, cont)
              end
            end

          (* Lift a statically known `call(G)` into an opaque-cut helper `$call_k`. *)
          fun compileStaticCall (modHere : string, targetG : A.term) : unit =
            let
              val gVars = collectVars targetG
              val restVars = collectVarsList rest
              val envVars =
                List.filter (fn v => Option.isSome (lookupVar (vm, v)) orelse strMember (v, restVars))
                            gVars
              val vm1 = preAllocVars (pb, envVars, vm)
              val argRegs = List.map (fn v => valOf (lookupVar (vm1, v))) envVars

              val helperPi = freshHelperPi (cx, modHere, "$call_", List.length envVars)
              val hpb = newProcBuilder (cx, helperPi)
              fun initVm ([], _, acc) = acc
                | initVm (v :: vs, i, acc) = initVm (vs, i + 1, bindVar (acc, v, i))
              val hvm0 = initVm (envVars, 0, [])
              val lEntry = freshLbl hpb
              val () = startBlock (hpb, lEntry)
              val () = compileGoals (hpb, modHere, [targetG], hvm0, CutLocal, ContProceed)
              val () = #liftedProcs cx := finishProc (hpb, lEntry, false) :: !(#liftedProcs cx)
            in
              emitProcCall (helperPi, argRegs, vm1)
            end

          (* Compile a runtime dynamic `call(GoalTerm)`. *)
          fun compileDynamicMetaCall (goalTerm : A.term) : unit =
            let
              val (rGoal, vm1) = compilePutTerm (pb, goalTerm, vm)
              val () = #usedMetaCall1 cx := true
              val () = registerDefinedProc (cx, metaCall1Pi)
            in
              emitProcCall (metaCall1Pi, [rGoal], vm1)
            end

          (* Compile a builtin call and continue in the same basic block. *)
          fun compileBuiltin (spec : builtin_spec, args : A.term list) : unit =
            let
              val (argRegsRev, vm1) =
                List.foldl
                  (fn (a, (rs, m)) =>
                     let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                  ([], vm) args
              val argRegs = List.rev argRegsRev
            in
              case spec of
                BuiltinDirect wname =>
                  (pushInstr (pb, W.Builtin (wname, argRegs, NONE));
                   compileGoals (pb, curMod, rest, vm1, cutCtx, cont))
              | BuiltinResultLast wname =>
                  let
                    val n = List.length argRegs
                    val initRegs = List.take (argRegs, n - 1)
                    val lastReg = List.nth (argRegs, n - 1)
                    val rTmp = freshReg pb
                  in
                    pushInstr (pb, W.Builtin (wname, initRegs, SOME rTmp));
                    pushInstr (pb, W.GetVal (rTmp, lastReg));
                    compileGoals (pb, curMod, rest, vm1, cutCtx, cont)
                  end
            end

          (* Cleanly compile disjunction `A ; B` (non-if-then-else), closing the
             current block with a `Try`/`Retry`/`Trust` chain before emitting
             branch blocks and the shared continuation block. *)
          fun compileDisj (modHere : string, disjTerm : A.term) : unit =
            let
              val branches = flattenDisj (modHere, disjTerm)
              val branchTerms = List.map (fn (_, bt) => [bt]) branches
              val shared = sharedUnboundVars (boundVarNames vm, branchTerms @ [rest])
              val vm1 = preAllocVars (pb, shared, vm)
              val (branchCont, restLblOpt) =
                case rest of
                  [] => (cont, NONE)
                | _ =>
                    let val lR = freshLbl pb in (ContJump lR, SOME lR) end
              val branchPairs = List.map (fn (bm, bt) => (freshLbl pb, bm, bt)) branches
              val branchLbls = List.map #1 branchPairs
            in
              case branchLbls of
                [l0] => closeBlock (pb, W.Jump l0)
              | [l1, l2] =>
                  let val lTrust = freshLbl pb in
                    closeBlock (pb, W.Try (l1, lTrust));
                    emitSingleBlock (pb, lTrust, [W.Trust l2])
                  end
              | l1 :: more =>
                  let
                    fun buildRetry [lk] =
                          let val lTrust = freshLbl pb in
                            emitSingleBlock (pb, lTrust, [W.Trust lk]);
                            lTrust
                          end
                      | buildRetry (li :: rs) =
                          let
                            val lNext = buildRetry rs
                            val lRet = freshLbl pb
                          in
                            emitSingleBlock (pb, lRet, [W.Retry (li, lNext)]);
                            lRet
                          end
                      | buildRetry [] =
                          let val l = freshLbl pb in
                            emitSingleBlock (pb, l, [W.Fail]);
                            l
                          end
                    val lAlt = buildRetry more
                  in
                    closeBlock (pb, W.Try (l1, lAlt))
                  end
              | [] => closeBlock (pb, W.Fail);

              List.app
                (fn (lb, bm, bt) =>
                   (startBlock (pb, lb);
                    compileGoals (pb, bm, [bt], vm1, cutCtx, branchCont)))
                branchPairs;

              case restLblOpt of
                SOME lR =>
                  (startBlock (pb, lR);
                   compileGoals (pb, curMod, rest, vm1, cutCtx, cont))
              | NONE => ()
            end

          (* Compile a callable goal `modHere:name(args)` *)
          fun compileCallable (modHere : string, isExplicitMod : bool,
                               name : string, args : A.term list, sp : S.span) : unit =
            let
              val ar = List.length args
              val pi : W.pi = {module = modHere, name = name, arity = ar}
              val userDefined = isDefinedProc (cx, pi)
            in
              case (name, args) of
                ("true", []) =>
                  if userDefined andalso isExplicitMod then emitProcCall (pi, [], vm)
                  else compileGoals (pb, curMod, rest, vm, cutCtx, cont)
              | ("fail", []) =>
                  if userDefined andalso isExplicitMod then emitProcCall (pi, [], vm)
                  else closeBlock (pb, W.Fail)
              | ("false", []) =>
                  if userDefined andalso isExplicitMod then emitProcCall (pi, [], vm)
                  else closeBlock (pb, W.Fail)
              | ("!", []) =>
                  (case cutCtx of
                     CutLocal => pushInstr (pb, W.NeckCut)
                   | CutViaReg r => pushInstr (pb, W.Cut r);
                   compileGoals (pb, curMod, rest, vm, cutCtx, cont))
              | ("repeat", []) =>
                  if userDefined andalso isExplicitMod then emitProcCall (pi, [], vm)
                  else
                    (#usedRepeat cx := true;
                     registerDefinedProc (cx, repeatPi);
                     emitProcCall (repeatPi, [], vm))
              | (",", [a, b]) =>
                  let
                    val a' = if isExplicitMod then A.Compound (":", [A.Atom (modHere, sp), a], A.spanOf a) else a
                    val b' = if isExplicitMod then A.Compound (":", [A.Atom (modHere, sp), b], A.spanOf b) else b
                  in
                    compileGoals (pb, curMod, flattenConj a' @ flattenConj b' @ rest, vm, cutCtx, cont)
                  end
              | (";", [A.Compound ("->", [c, t], _), e]) =>
                  compileIfThenElse (modHere, c, t, e)
              | ("->", [c, t]) =>
                  compileIfThenElse (modHere, c, t, A.Atom ("fail", sp))
              | (";", [_, _]) =>
                  compileDisj (modHere, A.Compound (";", args, sp))
              | ("\\+", [inner]) =>
                  compileIfThenElse (modHere, inner, A.Atom ("fail", sp), A.Atom ("true", sp))
              | ("once", [inner]) =>
                  if userDefined then
                    let
                      val (r, vm1) = compilePutTerm (pb, inner, vm)
                    in emitProcCall (pi, [r], vm1) end
                  else
                    compileIfThenElse (modHere, inner, A.Atom ("true", sp), A.Atom ("fail", sp))
              | ("=", [lhs, rhs]) =>
                  let val vm1 = compileUnify (pb, lhs, rhs, vm) in
                    compileGoals (pb, curMod, rest, vm1, cutCtx, cont)
                  end
              | ("\\=", [lhs, rhs]) =>
                  compileIfThenElse (modHere, A.Compound ("=", [lhs, rhs], sp),
                                     A.Atom ("fail", sp), A.Atom ("true", sp))
              | ("catch", [bodyG, ballPat, recG]) =>
                  compileCatch (modHere, bodyG, ballPat, recG)
              | ("throw", [ballTerm]) =>
                  let val (rBall, _) = compilePutTerm (pb, ballTerm, vm) in
                    closeBlock (pb, W.Throw rBall)
                  end
              | ("reset", [bodyG, ballPat, contPat]) =>
                  if #delimited (#ext cx) andalso not userDefined then
                    compileReset (modHere, bodyG, ballPat, contPat)
                  else
                    let
                      val (argRegsRev, vm1) =
                        List.foldl
                          (fn (a, (rs, m)) =>
                             let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                          ([], vm) args
                      val () = if userDefined then () else noteReference (cx, pi)
                    in
                      emitProcCall (pi, List.rev argRegsRev, vm1)
                    end
              | ("shift", [ballTerm]) =>
                  if #delimited (#ext cx) andalso not userDefined then
                    let val (rBall, vm1) = compilePutTerm (pb, ballTerm, vm) in
                      pushInstr (pb, W.Shift rBall);
                      compileGoals (pb, curMod, rest, vm1, cutCtx, cont)
                    end
                  else
                    let
                      val (argRegsRev, vm1) =
                        List.foldl
                          (fn (a, (rs, m)) =>
                             let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                          ([], vm) args
                      val () = if userDefined then () else noteReference (cx, pi)
                    in
                      emitProcCall (pi, List.rev argRegsRev, vm1)
                    end
              | ("call", closure :: extraArgs) =>
                  if userDefined then
                    let
                      val (argRegsRev, vm1) =
                        List.foldl
                          (fn (a, (rs, m)) =>
                             let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                          ([], vm) args
                    in
                      emitProcCall (pi, List.rev argRegsRev, vm1)
                    end
                  else
                    (case splitStaticCallable (modHere, closure) of
                       SOME (cm, cnm, cargs, csp) =>
                         if List.null extraArgs then
                           compileStaticCall (cm, closure)
                         else
                           compileStaticCall (cm, buildExtendedGoal (cm, cnm, cargs, extraArgs, csp))
                     | NONE =>
                         if List.null extraArgs then
                           compileDynamicMetaCall closure
                         else
                           (* Dynamic call/N with N >= 2: build via univ/2 or call/1 helper *)
                           let
                             val rClosure = freshReg pb
                             val (rC, vm1) = compilePutTerm (pb, closure, vm)
                             val _ = rClosure
                             val (extraRegsRev, vm2) =
                               List.foldl
                                 (fn (a, (rs, m)) =>
                                    let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                                 ([], vm1) extraArgs
                             val extraRegs = List.rev extraRegsRev
                             (* Pack closure =.. L0, append extraArgs, Goal =.. L1, then $meta_call(Goal).
                                Simplest clean fallback when closure is runtime var with extra args:
                                call/N procedure stub or dynamic helper. *)
                             val callNPi : W.pi = {module = "system", name = "call", arity = ar}
                             val () = noteReference (cx, callNPi)
                           in
                             emitProcCall (callNPi, rC :: extraRegs, vm2)
                           end)
              | _ =>
                  if userDefined then
                    let
                      val (argRegsRev, vm1) =
                        List.foldl
                          (fn (a, (rs, m)) =>
                             let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                          ([], vm) args
                    in
                      emitProcCall (pi, List.rev argRegsRev, vm1)
                    end
                  else
                    (case lookupBuiltin (#ext cx, name, ar) of
                       SOME bspec => compileBuiltin (bspec, args)
                     | NONE =>
                         let
                           val (argRegsRev, vm1) =
                             List.foldl
                               (fn (a, (rs, m)) =>
                                  let val (r, m') = compilePutTerm (pb, a, m) in (r :: rs, m') end)
                               ([], vm) args
                           val () = noteReference (cx, pi)
                         in
                           emitProcCall (pi, List.rev argRegsRev, vm1)
                         end)
            end

        in
          case g of
            A.Var _ =>
              compileDynamicMetaCall (A.Compound (":", [A.Atom (curMod, A.spanOf g), g], A.spanOf g))
          | A.Anon _ =>
              compileDynamicMetaCall (A.Compound (":", [A.Atom (curMod, A.spanOf g), g], A.spanOf g))
          | A.Compound (":", [A.Atom (m, _), inner], sp) =>
              (case inner of
                 A.Var _ => compileDynamicMetaCall g
               | A.Anon _ => compileDynamicMetaCall g
               | A.Compound (":", _, _) => compileDynamicMetaCall g
               | A.Compound (";", [A.Compound ("->", [c, t], _), e], _) =>
                   compileIfThenElse (m, c, t, e)
               | A.Compound (";", [_, _], _) => compileDisj (m, inner)
               | A.Atom (nm, isp) => compileCallable (m, true, nm, [], isp)
               | A.Compound (nm, args, isp) => compileCallable (m, true, nm, args, isp)
               | _ => compileErr (sp, "type_error", "goal in module qualification must be callable"))
          | A.Compound (":", [_, _], _) =>
              (* Runtime module variable `M:Goal` -> dynamic meta-call *)
              compileDynamicMetaCall g
          | A.Compound (";", [A.Compound ("->", [c, t], _), e], _) =>
              compileIfThenElse (curMod, c, t, e)
          | A.Compound (";", [_, _], _) =>
              compileDisj (curMod, g)
          | A.Atom (nm, sp) =>
              compileCallable (curMod, false, nm, [], sp)
          | A.Compound (nm, args, sp) =>
              compileCallable (curMod, false, nm, args, sp)
          | _ =>
              compileErr (A.spanOf g, "type_error", "goal must be callable")
        end

  (* ---- Single clause & first-argument indexed procedure compilation ---- *)

  datatype first_key =
      KVar
    | KAtom of int
    | KInt of IntInf.int
    | KFloat of real
    | KList
    | KStruct of int
    | KOther

  fun classifyFirstArg (cx : compiler_ctx, headArgs : A.term list) : first_key =
    case headArgs of
      [] => KVar
    | arg0 :: _ =>
        case arg0 of
          A.Var _ => KVar
        | A.Anon _ => KVar
        | A.Atom (s, _) => KAtom (internAtom (cx, s))
        | A.Compound (s, [], _) => KAtom (internAtom (cx, s))
        | A.Int (z, _) => KInt z
        | A.Float (f, _) => KFloat f
        | A.Compound (".", [_, _], _) => KList
        | A.Compound (s, args, _) => KStruct (internFunctor (cx, s, List.length args))
        | A.String _ => KOther
        | A.Rat _ => KOther
        | A.Dict _ => KOther

  fun compileClauseBody (pb : proc_builder, rc : raw_clause, entryLbl : int) : unit =
    let
      val () = startBlock (pb, entryLbl)
      val () = emitSpan (pb, #span rc)
      fun unifyHead ([], _, vm) = vm
        | unifyHead (pat :: ps, idx, vm) =
            unifyHead (ps, idx + 1, compileGetTerm (pb, pat, idx, vm))
      val vmHead = unifyHead (#headArgs rc, 0, [])
    in
      case #body rc of
        NONE => closeBlock (pb, W.Proceed)
      | SOME body =>
          compileGoals (pb, #module (#pi rc), flattenConj body, vmHead, CutLocal, ContProceed)
    end

  (* Group key-label pairs preserving first-appearance key order and clause order. *)
  fun groupIntKeys (pairs : (int * int) list) : (int * int list) list =
    let
      fun add ((k, l), []) = [(k, [l])]
        | add ((k, l), (k0, ls) :: rest) =
            if k = k0 then (k0, ls @ [l]) :: rest
            else (k0, ls) :: add ((k, l), rest)
    in
      List.foldl add [] pairs
    end

  fun groupIntInfKeys (pairs : (IntInf.int * int) list) : (IntInf.int * int list) list =
    let
      fun add ((k, l), []) = [(k, [l])]
        | add ((k, l), (k0, ls) :: rest) =
            if k = k0 then (k0, ls @ [l]) :: rest
            else (k0, ls) :: add ((k, l), rest)
    in
      List.foldl add [] pairs
    end

  datatype clause_group =
      VarGroup of int
    | IndexGroup of (first_key * int) list

  fun partitionGroups (items : (first_key * int) list) : clause_group list =
    let
      fun finishRun ([], acc) = acc
        | finishRun (runRev, acc) = IndexGroup (List.rev runRev) :: acc
      fun go ([], runRev, acc) = List.rev (finishRun (runRev, acc))
        | go ((KVar, l) :: rest, runRev, acc) =
            go (rest, [], VarGroup l :: finishRun (runRev, acc))
        | go (item :: rest, runRev, acc) =
            go (rest, item :: runRev, acc)
    in
      go (items, [], [])
    end

  fun emitIndexGroup (pb : proc_builder, entries : (first_key * int) list) : int =
    case entries of
      [(_, l)] => l
    | _ =>
        let
          val allLbls = List.map #2 entries
          val lVar = SOME (emitChoiceChain (pb, allLbls))

          val atomPairs =
            List.mapPartial (fn (KAtom a, l) => SOME (a, l) | _ => NONE) entries
          val intPairs =
            List.mapPartial (fn (KInt z, l) => SOME (z, l) | _ => NONE) entries
          val floatLbls =
            List.mapPartial (fn (KFloat _, l) => SOME l | _ => NONE) entries
          val listLbls =
            List.mapPartial (fn (KList, l) => SOME l | _ => NONE) entries
          val structPairs =
            List.mapPartial (fn (KStruct f, l) => SOME (f, l) | _ => NONE) entries
          val otherLbls =
            List.mapPartial (fn (KOther, l) => SOME l | _ => NONE) entries

          val atomGroups = groupIntKeys atomPairs
          val intGroups = groupIntInfKeys intPairs
          val structGroups = groupIntKeys structPairs

          val lAtom =
            case atomGroups of
              [] => NONE
            | [(_, ls)] => SOME (emitChoiceChain (pb, ls))
            | _ =>
                let
                  val table = List.map (fn (a, ls) => (a, emitChoiceChain (pb, ls))) atomGroups
                  val lSw = freshLbl pb
                in
                  emitSingleBlock (pb, lSw, [W.SwitchOnConst {arg = 0, atoms = table, ints = [], default = NONE}]);
                  SOME lSw
                end

          val lInt =
            case intGroups of
              [] => NONE
            | [(_, ls)] => SOME (emitChoiceChain (pb, ls))
            | _ =>
                let
                  val table = List.map (fn (z, ls) => (z, emitChoiceChain (pb, ls))) intGroups
                  val lSw = freshLbl pb
                in
                  emitSingleBlock (pb, lSw, [W.SwitchOnConst {arg = 0, atoms = [], ints = table, default = NONE}]);
                  SOME lSw
                end

          val lFloat =
            if List.null floatLbls then NONE else SOME (emitChoiceChain (pb, floatLbls))

          val lList =
            if List.null listLbls then NONE else SOME (emitChoiceChain (pb, listLbls))

          val lStr =
            case structGroups of
              [] => NONE
            | [(_, ls)] => SOME (emitChoiceChain (pb, ls))
            | _ =>
                let
                  val table = List.map (fn (f, ls) => (f, emitChoiceChain (pb, ls))) structGroups
                  val lSw = freshLbl pb
                in
                  emitSingleBlock (pb, lSw, [W.SwitchOnStruct {arg = 0, table = table, default = NONE}]);
                  SOME lSw
                end

          val lOther =
            if List.null otherLbls then NONE else SOME (emitChoiceChain (pb, otherLbls))

          val lSwitch = freshLbl pb
        in
          emitSingleBlock (pb, lSwitch, [
            W.SwitchOnTerm {
              arg = 0,
              l_var = lVar,
              l_atom = lAtom,
              l_int = lInt,
              l_float = lFloat,
              l_list = lList,
              l_str = lStr,
              l_other = lOther
            }
          ]);
          lSwitch
        end

  fun compileStaticProc (cx : compiler_ctx, pi : W.pi, clauses : raw_clause list) : W.proc =
    let
      val pb = newProcBuilder (cx, pi)
    in
      case clauses of
        [] =>
          let val l0 = freshLbl pb in
            emitSingleBlock (pb, l0, [W.Fail]);
            finishProc (pb, l0, false)
          end
      | [rc] =>
          let val l0 = freshLbl pb in
            compileClauseBody (pb, rc, l0);
            finishProc (pb, l0, false)
          end
      | _ =>
          let
            val compiledClauses =
              List.map
                (fn rc =>
                   let
                     val lc = freshLbl pb
                     val () = compileClauseBody (pb, rc, lc)
                     val key = classifyFirstArg (cx, #headArgs rc)
                   in
                     (key, lc)
                   end)
                clauses
            val entryLbl =
              if #arity pi = 0 orelse not (#enableIndexing (#cfg cx)) then
                emitChoiceChain (pb, List.map #2 compiledClauses)
              else
                let
                  val groups = partitionGroups compiledClauses
                  val groupLbls =
                    List.map
                      (fn VarGroup l => l
                        | IndexGroup es => emitIndexGroup (pb, es))
                      groups
                in
                  emitChoiceChain (pb, groupLbls)
                end
          in
            finishProc (pb, entryLbl, false)
          end
    end

  (* ---- Dynamic predicates & initialization hooks ---- *)

  fun buildPiTermAst (pi : W.pi, sp : S.span) : A.term =
    let
      val slash = A.Compound ("/", [A.Atom (#name pi, sp), A.Int (IntInf.fromInt (#arity pi), sp)], sp)
    in
      A.Compound (":", [A.Atom (#module pi, sp), slash], sp)
    end

  (* Compile a dynamic predicate entry `pi` (marked `dynamic = true`).
     Invokes `Wam.Builtin ("$call_dynamic", [rPi, rArgs], NONE)` when no
     interpreter `dynamic` hook intercepts it. *)
  fun compileDynamicProc (cx : compiler_ctx, pi : W.pi) : W.proc =
    let
      val pb = newProcBuilder (cx, pi)
      val l0 = freshLbl pb
      val () = startBlock (pb, l0)
      val (rPi, _) = compilePutTerm (pb, buildPiTermAst (pi, S.noSpan), [])
      fun packArgs i =
        if i >= #arity pi then
          let val rNil = freshReg pb in
            pushInstr (pb, W.PutAtom (rNil, PlTerm.atomNil));
            rNil
          end
        else
          let
            val rTail = packArgs (i + 1)
            val rCons = freshReg pb
          in
            pushInstr (pb, W.PutList (rCons, i, rTail));
            rCons
          end
      val rArgs = packArgs 0
      val () = pushInstr (pb, W.Builtin ("$call_dynamic", [rPi, rArgs], NONE))
      val () = closeBlock (pb, W.Proceed)
    in
      finishProc (pb, l0, true)
    end

  (* Emit a 0-arity initialization hook declaring `pi` dynamic (and any IDG
     properties) and asserting its static clauses in exact source order. *)
  fun compileDynamicInitHook
      (cx : compiler_ctx, pi : W.pi, clauses : raw_clause list, extraProps : string list) : W.proc =
    let
      val hookPi = freshHelperPi (cx, #module pi, "$init_dyn_", 0)
      val pb = newProcBuilder (cx, hookPi)
      val l0 = freshLbl pb
      val () = startBlock (pb, l0)

      val (rPi, _) = compilePutTerm (pb, buildPiTermAst (pi, S.noSpan), [])
      val rDyn = freshReg pb
      val () = pushInstr (pb, W.PutAtom (rDyn, internAtom (cx, "dynamic")))
      val () = pushInstr (pb, W.Builtin ("$db_declare_prop", [rPi, rDyn], NONE))

      val () =
        List.app (fn propName =>
          let val rProp = freshReg pb in
            pushInstr (pb, W.PutAtom (rProp, internAtom (cx, propName)));
            pushInstr (pb, W.Builtin ("$db_declare_prop", [rPi, rProp], NONE))
          end) extraProps

      val rMod = freshReg pb
      val () = pushInstr (pb, W.PutAtom (rMod, internAtom (cx, #module pi)))

      val () =
        List.app (fn (rc : raw_clause) =>
          let
            val (rClause, _) = compilePutTerm (pb, #rawTerm rc, [])
          in
            pushInstr (pb, W.Builtin ("assertz", [rMod, rClause], NONE))
          end) clauses

      val () = closeBlock (pb, W.Proceed)
    in
      finishProc (pb, l0, false)
    end

  fun compileInitGoal (cx : compiler_ctx, idx : int, modName : string, goal : A.term, sp : S.span) : W.proc =
    let
      fun pickName i =
        let val cand : W.pi = {module = modName, name = "$init_" ^ Int.toString i, arity = 0} in
          if isDefinedProc (cx, cand) then pickName (i + 1)
          else (registerDefinedProc (cx, cand); cand)
        end
      val initPi = pickName idx
      val pb = newProcBuilder (cx, initPi)
      val l0 = freshLbl pb
      val () = startBlock (pb, l0)
      val () = emitSpan (pb, sp)
      val goal' =
        if #swiDicts (#ext cx) then expandDictDotsInGoal (ref 0, goal)
        else goal
      val () = compileGoals (pb, modName, flattenConj goal', [], CutLocal, ContProceed)
    in
      finishProc (pb, l0, false)
    end

  (* Emit a 0-arity initialization hook invoking `tabling:'$table_register'/2` or
     `tabling:'$idg_dynamic'/2` from `PlTableExpand` directives. *)
  fun compileTableRegInitHook (cx : compiler_ctx, modName : string, goal : A.term, sp : S.span) : W.proc =
    let
      val hookPi = freshHelperPi (cx, modName, "$init_tbl_", 0)
      val pb = newProcBuilder (cx, hookPi)
      val l0 = freshLbl pb
      val () = startBlock (pb, l0)
      val () = emitSpan (pb, sp)
      val qualGoal = A.Compound (":", [A.Atom ("tabling", sp), goal], sp)
      val () = compileGoals (pb, modName, [qualGoal], [], CutLocal, ContProceed)
    in
      finishProc (pb, l0, false)
    end

  fun metaArgToAst (a : M.meta_arg, sp : S.span) : A.term =
    case a of
      M.MetaGoal n => A.Int (IntInf.fromInt n, sp)
    | M.MetaColon => A.Atom (":", sp)
    | M.MetaDcg => A.Atom ("//", sp)
    | M.MetaExistential => A.Atom ("^", sp)
    | M.MetaNormal => A.Atom ("?", sp)

  fun metaSpecToPropAst (ms : M.meta_spec, sp : S.span) : A.term =
    let
      val headTerm =
        if #arity ms = 0 then A.Atom (#name ms, sp)
        else A.Compound (#name ms, List.map (fn a => metaArgToAst (a, sp)) (#args ms), sp)
    in
      A.Compound ("meta_predicate", [headTerm], sp)
    end

  fun isInternalPredName (nm : string) : bool =
    String.size nm > 0 andalso String.sub (nm, 0) = #"$"

  (* Emit a per-module 0-arity runtime metadata startup hook registering:
     1. `:- op/3` directives and exported operators via `op/3`
     2. Non-`user` module names via `assertz(user, '$iso_registered_module'(M))`
     3. Static, exported, multifile, and discontiguous predicate properties via `$db_declare_prop/2`
     4. `imported_from(M)` and `meta_predicate(Spec)` properties via a safe caught `$db_declare_prop/2`. *)
  fun compileMetaInitHook
      (cx : compiler_ctx, rm : M.resolved_module, groups : pred_group list,
       dynamicPis : W.pi list) : W.proc option =
    let
      val sp = S.noSpan
      val curMod = #name rm

      (* 1. Operators *)
      val opsAcc : (int * O.fixity * string) list ref = ref []
      fun addOp (p : int, f : O.fixity, nm : string) =
        let val fs = O.fixityToString f in
          if List.exists (fn (p0, f0, nm0) => p0 = p andalso O.fixityToString f0 = fs andalso nm0 = nm) (!opsAcc)
          then ()
          else opsAcc := (p, f, nm) :: !opsAcc
        end
      val () =
        List.app (fn M.DirOp {priority, fixity, name, exported, ...} =>
                       if curMod = "user" orelse exported then addOp (priority, fixity, name) else ()
                   | _ => ()) (#directives rm)
      val () =
        List.app (fn {priority, fixity, name} : O.entry => addOp (priority, fixity, name))
                 (#exportedOps rm)
      val opsToReg = List.rev (!opsAcc)

      (* 2. Simple atom predicate properties *)
      val simplePropsAcc : (W.pi * string) list ref = ref []
      fun addSimpleProp (pi : W.pi, prop : string) =
        if List.exists (fn (q, pr) => W.piEq (q, pi) andalso pr = prop) (!simplePropsAcc) then ()
        else simplePropsAcc := (pi, prop) :: !simplePropsAcc

      val () =
        List.app (fn (g : pred_group) =>
          if #module (#pi g) = curMod
             andalso not (isInternalPredName (#name (#pi g)))
             andalso not (piMember (#pi g, dynamicPis)) then
            addSimpleProp (#pi g, "static")
          else ()) groups

      val compoundPropsAcc : (W.pi * A.term) list ref = ref []
      val () =
        List.app (fn (pd : M.pred_def) =>
          let
            val nm = #name (#pi pd)
            val ar = #arity (#pi pd)
            val localPi : W.pi = {module = curMod, name = nm, arity = ar}
          in
            if isInternalPredName nm then ()
            else
              (if not (#isDynamic pd) andalso not (piMember (localPi, dynamicPis))
                  andalso not (Option.isSome (#importedFrom pd))
                  andalso not (List.null (#clauses pd)) then
                 addSimpleProp (localPi, "static")
               else ();
               if #exported pd then addSimpleProp (localPi, "exported") else ();
               if #isMultifile pd then addSimpleProp (localPi, "multifile") else ();
               if #isDiscontiguous pd then addSimpleProp (localPi, "discontiguous") else ();
               (case #importedFrom pd of
                  SOME orig =>
                    compoundPropsAcc :=
                      (localPi, A.Compound ("imported_from", [A.Atom (#module orig, sp)], sp))
                      :: !compoundPropsAcc
                | NONE => ());
               (case #meta pd of
                  SOME ms =>
                    compoundPropsAcc := (localPi, metaSpecToPropAst (ms, sp)) :: !compoundPropsAcc
                | NONE => ()))
          end) (#preds rm)

      val simpleProps = List.rev (!simplePropsAcc)
      val compoundProps = List.rev (!compoundPropsAcc)
      val regMod = curMod <> "user"
    in
      if List.null opsToReg andalso not regMod andalso List.null simpleProps andalso List.null compoundProps then
        NONE
      else
        let
          val hookPi = freshHelperPi (cx, curMod, "$init_meta_", 0)
          val pb = newProcBuilder (cx, hookPi)
          val l0 = freshLbl pb
          val () = startBlock (pb, l0)

          val () =
            List.app (fn (prio, fix, nm) =>
              let
                val rPrio = freshReg pb
                val rFix = freshReg pb
                val rNm = freshReg pb
              in
                pushInstr (pb, W.PutInt (rPrio, IntInf.fromInt prio));
                pushInstr (pb, W.PutAtom (rFix, internAtom (cx, O.fixityToString fix)));
                pushInstr (pb, W.PutAtom (rNm, internAtom (cx, nm)));
                pushInstr (pb, W.Builtin ("op", [rPrio, rFix, rNm], NONE))
              end) opsToReg

          val () =
            if regMod then
              let
                val rUser = freshReg pb
                val rModAtom = freshReg pb
                val rFact = freshReg pb
              in
                pushInstr (pb, W.PutAtom (rUser, internAtom (cx, "user")));
                pushInstr (pb, W.PutAtom (rModAtom, internAtom (cx, curMod)));
                pushInstr (pb, W.PutStr (rFact, internFunctor (cx, "$iso_registered_module", 1), [rModAtom]));
                pushInstr (pb, W.Builtin ("assertz", [rUser, rFact], NONE))
              end
            else ()

          val () =
            List.app (fn (pi, propAtom) =>
              let
                val (rPi, _) = compilePutTerm (pb, buildPiTermAst (pi, sp), [])
                val rProp = freshReg pb
              in
                pushInstr (pb, W.PutAtom (rProp, internAtom (cx, propAtom)));
                pushInstr (pb, W.Builtin ("$db_declare_prop", [rPi, rProp], NONE))
              end) simpleProps

          val () =
            if List.null compoundProps then ()
            else
              let
                (* Reusable 2-arg caught helper calling `$db_declare_prop(Pi, Prop)` safely *)
                val safePi = freshHelperPi (cx, curMod, "$catch_", 2)
                val spb = newProcBuilder (cx, safePi)
                val lsEntry = freshLbl spb
                val lsBody = freshLbl spb
                val lsHand = freshLbl spb
                val rErr = freshReg spb
                val () = emitSingleBlock (spb, lsEntry, [W.Catch (lsBody, rErr, lsHand)])
                val () = emitSingleBlock (spb, lsBody, [W.Builtin ("$db_declare_prop", [0, 1], NONE), W.Proceed])
                val () = emitSingleBlock (spb, lsHand, [W.Proceed])
                val () = #liftedProcs cx := finishProc (spb, lsEntry, false) :: !(#liftedProcs cx)
              in
                List.app (fn (pi, propAst) =>
                  let
                    val (rPi, _) = compilePutTerm (pb, buildPiTermAst (pi, sp), [])
                    val (rProp, _) = compilePutTerm (pb, propAst, [])
                    val lNext = freshLbl pb
                  in
                    closeBlock (pb, W.Call (safePi, [rPi, rProp], lNext));
                    startBlock (pb, lNext)
                  end) compoundProps
              end

          val () = closeBlock (pb, W.Proceed)
        in
          SOME (finishProc (pb, l0, false))
        end
    end

  (* ---- Synthesized helpers: $repeat/0, $meta_call/1, undefined stubs ---- *)

  fun synthesizeRepeatProc (cx : compiler_ctx) : W.proc =
    let
      val pb = newProcBuilder (cx, repeatPi)
      val l0 = freshLbl pb
      val l1 = freshLbl pb
      val l2 = freshLbl pb
    in
      emitSingleBlock (pb, l0, [W.Try (l1, l2)]);
      emitSingleBlock (pb, l1, [W.Proceed]);
      emitSingleBlock (pb, l2, [W.Execute (repeatPi, [])]);
      finishProc (pb, l0, false)
    end

  fun emitIsoErrorThrow (pb : proc_builder, errTerm : A.term) : unit =
    let val (rErr, _) = compilePutTerm (pb, errTerm, []) in
      closeBlock (pb, W.Throw rErr)
    end

  fun mkExistenceErrorTerm (pi : W.pi) : A.term =
    let
      val sp = S.noSpan
      val piTerm = A.Compound ("/", [A.Atom (#name pi, sp), A.Int (IntInf.fromInt (#arity pi), sp)], sp)
      val qualPi =
        if #module pi = "user" then piTerm
        else A.Compound (":", [A.Atom (#module pi, sp), piTerm], sp)
    in
      A.Compound ("error",
                  [A.Compound ("existence_error", [A.Atom ("procedure", sp), qualPi], sp),
                   A.Atom (#module pi, sp)],
                  sp)
    end

  fun synthesizeUndefinedStub (cx : compiler_ctx, pi : W.pi) : W.proc =
    let
      val pb = newProcBuilder (cx, pi)
      val l0 = freshLbl pb
      val () = startBlock (pb, l0)
      val () =
        case #unknown (#cfg cx) of
          UnknownFail => closeBlock (pb, W.Fail)
        | UnknownError => emitIsoErrorThrow (pb, mkExistenceErrorTerm pi)
    in
      finishProc (pb, l0, false)
    end

  (* Synthesize `system:$meta_call/1(Goal)`, `system:$meta_call_opaque/2(Mod, Goal)`,
     and `system:$meta_call_cut/3(Mod, Goal, CutReg)` with exact ISO cut-barrier
     semantics, delimited continuation resumption (`call_continuation/1` and bare
     continuation blobs), and dispatch to every user procedure in the program. *)
  fun synthesizeMetaCallProcs (cx : compiler_ctx, userProcs : W.proc list) : W.proc list =
    let
      val () = registerDefinedProc (cx, metaCallOpaque2Pi)
      val () = registerDefinedProc (cx, metaCallCut3Pi)
      val () = #usedRepeat cx := true
      val () = registerDefinedProc (cx, repeatPi)

      fun isUserCallable (p : W.proc) =
        let val nm = #name (#pi p) in
          not (String.size nm > 0 andalso String.sub (nm, 0) = #"$")
        end
      val callable = List.filter isUserCallable userProcs

      val modules : string list =
        let
          fun addMod (p : W.proc, acc) =
            let val m = #module (#pi p) in
              if strMember (m, acc) then acc else m :: acc
            end
        in
          sortBy String.compare (List.foldl addMod [] callable)
        end

      (* Emit a dispatch tree inside `pb` for `modReg` (0), `goalReg` (1),
         and `cutReg` (2) over `modProcs` plus ISO control constructs. *)
      fun emitDispatchForProcs (pb : proc_builder, modReg : int, goalReg : int, cutReg : int,
                                modProcs : W.proc list) : int =
        let
          val sp = S.noSpan
          val lTop = freshLbl pb
          val lVarErr = freshLbl pb
          val lTypeErr = freshLbl pb
          val lOther = freshLbl pb
          val lDefault = freshLbl pb

          val () = startBlock (pb, lVarErr)
          val () = emitIsoErrorThrow (pb, A.Compound ("error", [A.Atom ("instantiation_error", sp), A.Atom ("call", sp)], sp))

          val () = startBlock (pb, lTypeErr)
          val () =
            let
              val rErr = freshReg pb
              val rInner = freshReg pb
              val rCal = freshReg pb
              val rCtx = freshReg pb
              val fidType2 = internFunctor (cx, "type_error", 2)
              val fidErr2 = internFunctor (cx, "error", 2)
            in
              pushInstr (pb, W.PutAtom (rCal, internAtom (cx, "callable")));
              pushInstr (pb, W.PutStr (rInner, fidType2, [rCal, goalReg]));
              pushInstr (pb, W.PutAtom (rCtx, internAtom (cx, "call")));
              pushInstr (pb, W.PutStr (rErr, fidErr2, [rInner, rCtx]));
              closeBlock (pb, W.Throw rErr)
            end

          val () = startBlock (pb, lOther)
          val () = pushInstr (pb, W.Builtin ("call_continuation", [goalReg], NONE))
          val () = closeBlock (pb, W.Proceed)

          val () = startBlock (pb, lDefault)
          val () =
            case #unknown (#cfg cx) of
              UnknownFail => closeBlock (pb, W.Fail)
            | UnknownError =>
                if #registerRuntimeMeta (#ext cx) then
                  let
                    val rFlagNm = freshReg pb
                    val rFlagVal = freshReg pb
                    val lUnkFail = freshLbl pb
                    val lUnkErr = freshLbl pb
                    val rName = freshReg pb
                    val rArity = freshReg pb
                    val rPi = freshReg pb
                    val rProc = freshReg pb
                    val rInner = freshReg pb
                    val rCtx = freshReg pb
                    val rErr = freshReg pb
                  in
                    pushInstr (pb, W.PutAtom (rFlagNm, internAtom (cx, "unknown")));
                    pushInstr (pb, W.PutVar rFlagVal);
                    pushInstr (pb, W.Builtin ("current_prolog_flag", [rFlagNm, rFlagVal], NONE));
                    closeBlock (pb, W.SwitchOnConst {
                      arg = rFlagVal,
                      atoms = [(internAtom (cx, "fail"), lUnkFail),
                               (internAtom (cx, "warning"), lUnkFail)],
                      ints = [],
                      default = SOME lUnkErr
                    });
                    emitSingleBlock (pb, lUnkFail, [W.Fail]);
                    emitSingleBlock (pb, lUnkErr, [
                      W.PutVar rName,
                      W.PutVar rArity,
                      W.Builtin ("functor", [goalReg, rName, rArity], NONE),
                      W.PutStr (rPi, internFunctor (cx, "/", 2), [rName, rArity]),
                      W.PutAtom (rProc, internAtom (cx, "procedure")),
                      W.PutStr (rInner, internFunctor (cx, "existence_error", 2), [rProc, rPi]),
                      W.PutAtom (rCtx, internAtom (cx, "call")),
                      W.PutStr (rErr, internFunctor (cx, "error", 2), [rInner, rCtx]),
                      W.Throw rErr
                    ])
                  end
                else
                  let
                    val rErr = freshReg pb
                    val rInner = freshReg pb
                    val rProc = freshReg pb
                    val rCtx = freshReg pb
                    val fidEx2 = internFunctor (cx, "existence_error", 2)
                    val fidErr2 = internFunctor (cx, "error", 2)
                  in
                    pushInstr (pb, W.PutAtom (rProc, internAtom (cx, "procedure")));
                    pushInstr (pb, W.PutStr (rInner, fidEx2, [rProc, goalReg]));
                    pushInstr (pb, W.PutAtom (rCtx, internAtom (cx, "call")));
                    pushInstr (pb, W.PutStr (rErr, fidErr2, [rInner, rCtx]));
                    closeBlock (pb, W.Throw rErr)
                  end

          (* 0-arity atom dispatch *)
          val atomTable : (int * int) list ref = ref []
          fun addAtomEntry (nm, lbl) =
            let val aid = internAtom (cx, nm) in
              if List.exists (fn (k, _) => k = aid) (!atomTable) then ()
              else atomTable := (aid, lbl) :: !atomTable
            end

          val () =
            let
              val lTrue = freshLbl pb
              val lCut = freshLbl pb
              val lFail = freshLbl pb
              val lRep = freshLbl pb
            in
              emitSingleBlock (pb, lTrue, [W.Proceed]);
              emitSingleBlock (pb, lCut, [W.Cut cutReg, W.Proceed]);
              emitSingleBlock (pb, lFail, [W.Fail]);
              emitSingleBlock (pb, lRep, [W.Execute (repeatPi, [])]);
              addAtomEntry ("true", lTrue);
              addAtomEntry ("!", lCut);
              addAtomEntry ("fail", lFail);
              addAtomEntry ("false", lFail);
              addAtomEntry ("repeat", lRep)
            end

          val () =
            List.app (fn (p : W.proc) =>
              if #arity p = 0 then
                let val l = freshLbl pb in
                  emitSingleBlock (pb, l, [W.Execute (#pi p, [])]);
                  addAtomEntry (#name (#pi p), l)
                end
              else ()) modProcs

          val () =
            List.app (fn nm =>
              let val l = freshLbl pb in
                emitSingleBlock (pb, l, [W.Builtin (nm, [], NONE), W.Proceed]);
                addAtomEntry (nm, l)
              end) ["halt", "nl", "flush_output", "at_end_of_stream"]

          val lAtomSw = freshLbl pb
          val () =
            emitSingleBlock (pb, lAtomSw, [
              W.SwitchOnConst {
                arg = goalReg,
                atoms = List.rev (!atomTable),
                ints = [],
                default = SOME lDefault
              }
            ])

          (* Compound functor dispatch *)
          val strTable : (int * int) list ref = ref []
          fun addStrEntry (nm, ar, lbl) =
            let val fid = internFunctor (cx, nm, ar) in
              if List.exists (fn (k, _) => k = fid) (!strTable) then ()
              else strTable := (fid, lbl) :: !strTable
            end

          val () =
            let
              (* `,`/2 — cut passes transparently via `cutReg` *)
              val lConj = freshLbl pb
              val lConj2 = freshLbl pb
              val rA = freshReg pb
              val rB = freshReg pb
              val () = emitSingleBlock (pb, lConj, [
                W.GetStr (internFunctor (cx, ",", 2), 2, goalReg, [rA, rB]),
                W.Call (metaCallCut3Pi, [modReg, rA, cutReg], lConj2)
              ])
              val () = emitSingleBlock (pb, lConj2, [W.Execute (metaCallCut3Pi, [modReg, rB, cutReg])])
              val () = addStrEntry (",", 2, lConj)

              (* `;`/2 — `(C -> T) ; E` (opaque C, transparent T/E) vs plain `A ; B` *)
              val lDisj = freshLbl pb
              val lTryIte = freshLbl pb
              val lIteTry = freshLbl pb
              val lIteC = freshLbl pb
              val lIteCommit = freshLbl pb
              val lIteE = freshLbl pb
              val lPlainOr = freshLbl pb
              val lOrA = freshLbl pb
              val lOrB = freshLbl pb
              val rDA = freshReg pb
              val rDB = freshReg pb
              val rIC = freshReg pb
              val rIT = freshReg pb
              val () = emitSingleBlock (pb, lDisj, [
                W.GetStr (internFunctor (cx, ";", 2), 2, goalReg, [rDA, rDB]),
                W.Try (lTryIte, lPlainOr)
              ])
              val () = emitSingleBlock (pb, lTryIte, [
                W.GetStr (internFunctor (cx, "->", 2), 2, rDA, [rIC, rIT]),
                W.NeckCut,
                W.Jump lIteTry
              ])
              val () = emitSingleBlock (pb, lIteTry, [W.Try (lIteC, lIteE)])
              val () = emitSingleBlock (pb, lIteC, [W.Call (metaCallOpaque2Pi, [modReg, rIC], lIteCommit)])
              val () = emitSingleBlock (pb, lIteCommit, [W.NeckCut, W.Execute (metaCallCut3Pi, [modReg, rIT, cutReg])])
              val () = emitSingleBlock (pb, lIteE, [W.Execute (metaCallCut3Pi, [modReg, rDB, cutReg])])
              val () = emitSingleBlock (pb, lPlainOr, [W.Try (lOrA, lOrB)])
              val () = emitSingleBlock (pb, lOrA, [W.Execute (metaCallCut3Pi, [modReg, rDA, cutReg])])
              val () = emitSingleBlock (pb, lOrB, [W.Execute (metaCallCut3Pi, [modReg, rDB, cutReg])])
              val () = addStrEntry (";", 2, lDisj)

              (* `->`/2 *)
              val lArr = freshLbl pb
              val lArrC = freshLbl pb
              val lArrCommit = freshLbl pb
              val lArrFail = freshLbl pb
              val rAC = freshReg pb
              val rAT = freshReg pb
              val () = emitSingleBlock (pb, lArr, [
                W.GetStr (internFunctor (cx, "->", 2), 2, goalReg, [rAC, rAT]),
                W.Try (lArrC, lArrFail)
              ])
              val () = emitSingleBlock (pb, lArrC, [W.Call (metaCallOpaque2Pi, [modReg, rAC], lArrCommit)])
              val () = emitSingleBlock (pb, lArrCommit, [W.NeckCut, W.Execute (metaCallCut3Pi, [modReg, rAT, cutReg])])
              val () = emitSingleBlock (pb, lArrFail, [W.Fail])
              val () = addStrEntry ("->", 2, lArr)

              (* `\+`/1 *)
              val lNot = freshLbl pb
              val lNotG = freshLbl pb
              val lNotCutFail = freshLbl pb
              val lNotTrue = freshLbl pb
              val rNG = freshReg pb
              val () = emitSingleBlock (pb, lNot, [
                W.GetStr (internFunctor (cx, "\\+", 1), 1, goalReg, [rNG]),
                W.Try (lNotG, lNotTrue)
              ])
              val () = emitSingleBlock (pb, lNotG, [W.Call (metaCallOpaque2Pi, [modReg, rNG], lNotCutFail)])
              val () = emitSingleBlock (pb, lNotCutFail, [W.NeckCut, W.Fail])
              val () = emitSingleBlock (pb, lNotTrue, [W.Proceed])
              val () = addStrEntry ("\\+", 1, lNot)

              (* `once`/1 *)
              val lOnce = freshLbl pb
              val lOnceG = freshLbl pb
              val lOnceCommit = freshLbl pb
              val lOnceFail = freshLbl pb
              val rOG = freshReg pb
              val () = emitSingleBlock (pb, lOnce, [
                W.GetStr (internFunctor (cx, "once", 1), 1, goalReg, [rOG]),
                W.Try (lOnceG, lOnceFail)
              ])
              val () = emitSingleBlock (pb, lOnceG, [W.Call (metaCallOpaque2Pi, [modReg, rOG], lOnceCommit)])
              val () = emitSingleBlock (pb, lOnceCommit, [W.NeckCut, W.Proceed])
              val () = emitSingleBlock (pb, lOnceFail, [W.Fail])
              val () = addStrEntry ("once", 1, lOnce)

              (* `call`/1 — fresh opaque cut barrier *)
              val lCall1 = freshLbl pb
              val rCG = freshReg pb
              val () = emitSingleBlock (pb, lCall1, [
                W.GetStr (internFunctor (cx, "call", 1), 1, goalReg, [rCG]),
                W.Execute (metaCallOpaque2Pi, [modReg, rCG])
              ])
              val () = addStrEntry ("call", 1, lCall1)

              (* `=`/2 and `\=`/2 *)
              val lEq = freshLbl pb
              val rE1 = freshReg pb
              val rE2 = freshReg pb
              val () = emitSingleBlock (pb, lEq, [
                W.GetStr (internFunctor (cx, "=", 2), 2, goalReg, [rE1, rE2]),
                W.GetVal (rE1, rE2),
                W.Proceed
              ])
              val () = addStrEntry ("=", 2, lEq)

              val lNeq = freshLbl pb
              val rN1 = freshReg pb
              val rN2 = freshReg pb
              val () = emitSingleBlock (pb, lNeq, [
                W.GetStr (internFunctor (cx, "\\=", 2), 2, goalReg, [rN1, rN2]),
                W.Builtin ("not_unify", [rN1, rN2], NONE),
                W.Proceed
              ])
              val () = addStrEntry ("\\=", 2, lNeq)

              (* `:`/2 — switch module while preserving `cutReg` *)
              val lCol = freshLbl pb
              val rM = freshReg pb
              val rInner = freshReg pb
              val () = emitSingleBlock (pb, lCol, [
                W.GetStr (internFunctor (cx, ":", 2), 2, goalReg, [rM, rInner]),
                W.Execute (metaCallCut3Pi, [rM, rInner, cutReg])
              ])
              val () = addStrEntry (":", 2, lCol)

              (* `throw`/1, `catch`/3, and gated `reset`/3, `shift`/1, `call_continuation`/1 *)
              val lThr = freshLbl pb
              val rTB = freshReg pb
              val () = emitSingleBlock (pb, lThr, [
                W.GetStr (internFunctor (cx, "throw", 1), 1, goalReg, [rTB]),
                W.Throw rTB
              ])
              val () = addStrEntry ("throw", 1, lThr)

              val lCatch = freshLbl pb
              val lCatchBody = freshLbl pb
              val lCatchHand = freshLbl pb
              val lCatchMatch = freshLbl pb
              val lCatchRethrow = freshLbl pb
              val rCG0 = freshReg pb
              val rCBallPat = freshReg pb
              val rCRec = freshReg pb
              val rCBall = freshReg pb
              val () = emitSingleBlock (pb, lCatch, [
                W.GetStr (internFunctor (cx, "catch", 3), 3, goalReg, [rCG0, rCBallPat, rCRec]),
                W.Catch (lCatchBody, rCBall, lCatchHand)
              ])
              val () = emitSingleBlock (pb, lCatchBody, [W.Execute (metaCallOpaque2Pi, [modReg, rCG0])])
              val () = emitSingleBlock (pb, lCatchHand, [W.Try (lCatchMatch, lCatchRethrow)])
              val () = emitSingleBlock (pb, lCatchMatch, [
                W.GetVal (rCBall, rCBallPat),
                W.NeckCut,
                W.Execute (metaCallOpaque2Pi, [modReg, rCRec])
              ])
              val () = emitSingleBlock (pb, lCatchRethrow, [W.Throw rCBall])
              val () = addStrEntry ("catch", 3, lCatch)

              val () =
                if #delimited (#ext cx) then
                  let
                    val lReset = freshLbl pb
                    val lResetBody = freshLbl pb
                    val lResetAfter = freshLbl pb
                    val rRG0 = freshReg pb
                    val rRBallPat = freshReg pb
                    val rRContPat = freshReg pb
                    val rRBallOut = freshReg pb
                    val rRContOut = freshReg pb
                    val () = emitSingleBlock (pb, lReset, [
                      W.GetStr (internFunctor (cx, "reset", 3), 3, goalReg, [rRG0, rRBallPat, rRContPat]),
                      W.Reset (lResetBody, rRBallOut, rRContOut, lResetAfter)
                    ])
                    val () = emitSingleBlock (pb, lResetBody, [W.Execute (metaCallOpaque2Pi, [modReg, rRG0])])
                    val () = emitSingleBlock (pb, lResetAfter, [
                      W.GetVal (rRBallOut, rRBallPat),
                      W.GetVal (rRContOut, rRContPat),
                      W.Proceed
                    ])
                    val () = addStrEntry ("reset", 3, lReset)

                    val lSh = freshLbl pb
                    val rSB = freshReg pb
                    val () = emitSingleBlock (pb, lSh, [
                      W.GetStr (internFunctor (cx, "shift", 1), 1, goalReg, [rSB]),
                      W.Shift rSB,
                      W.Proceed
                    ])
                    val () = addStrEntry ("shift", 1, lSh)

                    val lCC = freshLbl pb
                    val rCC = freshReg pb
                    val () = emitSingleBlock (pb, lCC, [
                      W.GetStr (internFunctor (cx, "call_continuation", 1), 1, goalReg, [rCC]),
                      W.Builtin ("call_continuation", [rCC], NONE),
                      W.Proceed
                    ])
                    val () = addStrEntry ("call_continuation", 1, lCC)
                  in
                    ()
                  end
                else ()
            in
              ()
            end

          val () =
            List.app (fn (p : W.proc) =>
              if #arity p > 0 then
                let
                  val ar = #arity p
                  val nm = #name (#pi p)
                  val argRegs = List.tabulate (ar, fn _ => freshReg pb)
                  val fid = internFunctor (cx, nm, ar)
                  val l = freshLbl pb
                in
                  emitSingleBlock (pb, l, [
                    W.GetStr (fid, ar, goalReg, argRegs),
                    W.Execute (#pi p, argRegs)
                  ]);
                  addStrEntry (nm, ar, l)
                end
              else ()) modProcs

          (* Direct ISO & enabled extension built-ins callable via meta-call *)
          val () =
            let
              fun addDirBuiltin (plName : string, wName : string, ar : int) =
                let
                  val l = freshLbl pb
                  val rs = List.tabulate (ar, fn _ => freshReg pb)
                in
                  emitSingleBlock (pb, l, [
                    W.GetStr (internFunctor (cx, plName, ar), ar, goalReg, rs),
                    W.Builtin (wName, rs, NONE),
                    W.Proceed
                  ]);
                  addStrEntry (plName, ar, l)
                end
              fun addResLastBuiltin (plName : string, wName : string, ar : int) =
                let
                  val l = freshLbl pb
                  val rs = List.tabulate (ar, fn _ => freshReg pb)
                  val initRs = List.take (rs, ar - 1)
                  val lastR = List.nth (rs, ar - 1)
                  val rTmp = freshReg pb
                in
                  emitSingleBlock (pb, l, [
                    W.GetStr (internFunctor (cx, plName, ar), ar, goalReg, rs),
                    W.Builtin (wName, initRs, SOME rTmp),
                    W.GetVal (rTmp, lastR),
                    W.Proceed
                  ]);
                  addStrEntry (plName, ar, l)
                end
              val ext = #ext cx
            in
              List.app addDirBuiltin [
                ("unify_with_occurs_check", "unify_with_occurs_check", 2),
                ("var", "var", 1), ("nonvar", "nonvar", 1), ("atom", "atom", 1),
                ("integer", "integer", 1), ("float", "float", 1), ("number", "number", 1),
                ("atomic", "atomic", 1), ("compound", "compound", 1), ("callable", "callable", 1),
                ("ground", "ground", 1), ("acyclic_term", "acyclic_term", 1),
                ("==", "term_eq", 2), ("\\==", "term_neq", 2),
                ("@<", "term_lt", 2), ("@=<", "term_le", 2), ("@>", "term_gt", 2), ("@>=", "term_ge", 2),
                ("compare", "compare", 3), ("sort", "sort", 2), ("keysort", "keysort", 2),
                ("functor", "functor", 3), ("arg", "arg", 3), ("=..", "univ", 2),
                ("subsumes_term", "subsumes_term", 2), ("term_variables", "term_variables", 2),
                ("is", "is", 2), ("=:=", "arith_eq", 2), ("=\\=", "arith_neq", 2),
                ("<", "arith_lt", 2), ("=<", "arith_le", 2), (">", "arith_gt", 2), (">=", "arith_ge", 2),
                ("atom_length", "atom_length", 2), ("atom_concat", "atom_concat", 3),
                ("sub_atom", "sub_atom", 5), ("atom_chars", "atom_chars", 2),
                ("atom_codes", "atom_codes", 2), ("char_code", "char_code", 2),
                ("number_chars", "number_chars", 2), ("number_codes", "number_codes", 2),
                ("set_prolog_flag", "set_prolog_flag", 2), ("current_prolog_flag", "current_prolog_flag", 2),
                ("op", "op", 3), ("current_op", "current_op", 3),
                ("char_conversion", "char_conversion", 2),
                ("current_char_conversion", "current_char_conversion", 2),
                ("halt", "halt", 1),
                ("current_input", "current_input", 1), ("current_output", "current_output", 1),
                ("set_input", "set_input", 1), ("set_output", "set_output", 1),
                ("open", "open", 3), ("open", "open", 4),
                ("close", "close", 1), ("close", "close", 2),
                ("flush_output", "flush_output", 1), ("at_end_of_stream", "at_end_of_stream", 1),
                ("set_stream_position", "set_stream_position", 2), ("stream_property", "stream_property", 2),
                ("get_char", "get_char", 1), ("get_char", "get_char", 2),
                ("get_code", "get_code", 1), ("get_code", "get_code", 2),
                ("peek_char", "peek_char", 1), ("peek_char", "peek_char", 2),
                ("peek_code", "peek_code", 1), ("peek_code", "peek_code", 2),
                ("put_char", "put_char", 1), ("put_char", "put_char", 2),
                ("put_code", "put_code", 1), ("put_code", "put_code", 2),
                ("nl", "nl", 1),
                ("get_byte", "get_byte", 1), ("get_byte", "get_byte", 2),
                ("peek_byte", "peek_byte", 1), ("peek_byte", "peek_byte", 2),
                ("put_byte", "put_byte", 1), ("put_byte", "put_byte", 2),
                ("read", "read", 1), ("read", "read", 2),
                ("read_term", "read_term", 2), ("read_term", "read_term", 3),
                ("write", "write", 1), ("write", "write", 2),
                ("writeq", "writeq", 1), ("writeq", "writeq", 2),
                ("write_canonical", "write_canonical", 1), ("write_canonical", "write_canonical", 2),
                ("write_term", "write_term", 2), ("write_term", "write_term", 3),
                ("asserta", "asserta", 1), ("assertz", "assertz", 1),
                ("retract", "retract", 1), ("retractall", "retractall", 1), ("abolish", "abolish", 1)
              ];
              addResLastBuiltin ("copy_term", "copy_term", 2);
              if #attvar ext then
                (List.app addDirBuiltin [
                   ("attvar", "attvar", 1), ("put_attr", "put_attr", 3), ("del_attr", "del_attr", 2),
                   ("get_attrs", "get_attrs", 2), ("put_attrs", "put_attrs", 2), ("del_attrs", "del_attrs", 1),
                   ("copy_term_3", "copy_term_3", 3)
                 ];
                 addResLastBuiltin ("get_attr", "get_attr", 3))
              else ();
              if #rationals ext then addDirBuiltin ("rational", "rational", 1) else ();
              if #swiStrings ext then
                List.app addDirBuiltin [
                  ("string", "string", 1), ("string_length", "string_length", 2),
                  ("string_codes", "string_codes", 2), ("string_chars", "string_chars", 2),
                  ("split_string", "split_string", 4), ("atom_string", "atom_string", 2),
                  ("number_string", "number_string", 2),
                  ("term_string", "term_string", 2), ("term_string", "term_string", 3),
                  ("string_lower", "string_lower", 2), ("string_upper", "string_upper", 2)
                ]
              else ();
              if #swiDicts ext then
                List.app addDirBuiltin [
                  ("is_dict", "is_dict", 1), ("is_dict", "is_dict", 2),
                  ("dict_create", "dict_create", 3), ("dict_pairs", "dict_pairs", 3),
                  ("get_dict", "get_dict", 5), ("put_dict", "put_dict", 3), ("put_dict", "put_dict", 4),
                  ("del_dict", "del_dict", 4), ("select_dict", "select_dict", 3),
                  (">:<", "dict_unify_partial", 2), (":<", "dict_subsumes", 2),
                  ("b_set_dict", "b_set_dict", 3), ("nb_set_dict", "nb_set_dict", 3),
                  ("nb_link_dict", "nb_link_dict", 3)
                ]
              else ()
            end

          val lListTarget =
            case List.find (fn (p : W.proc) => #name (#pi p) = "." andalso #arity p = 2) modProcs of
              SOME dotP =>
                let
                  val lDot = freshLbl pb
                  val rH = freshReg pb
                  val rT = freshReg pb
                in
                  emitSingleBlock (pb, lDot, [
                    W.GetList (goalReg, rH, rT),
                    W.Execute (#pi dotP, [rH, rT])
                  ]);
                  lDot
                end
            | NONE => lDefault

          val lStrSw = freshLbl pb
          val () =
            emitSingleBlock (pb, lStrSw, [
              W.SwitchOnStruct {
                arg = goalReg,
                table = List.rev (!strTable),
                default = SOME lDefault
              }
            ])

          val () =
            emitSingleBlock (pb, lTop, [
              W.SwitchOnTerm {
                arg = goalReg,
                l_var = SOME lVarErr,
                l_atom = SOME lAtomSw,
                l_int = SOME lTypeErr,
                l_float = SOME lTypeErr,
                l_list = SOME lListTarget,
                l_str = SOME lStrSw,
                l_other = SOME (if #delimited (#ext cx) then lOther else lTypeErr)
              }
            ])
        in
          lTop
        end

      (* 1. `system:$meta_call/1(Goal)`: delegates to `$meta_call_opaque/2` in entryModule *)
      val pb1 = newProcBuilder (cx, metaCall1Pi)
      val lE1 = freshLbl pb1
      val rMod1 = freshReg pb1
      val () = emitSingleBlock (pb1, lE1, [
        W.PutAtom (rMod1, internAtom (cx, #entryModule cx)),
        W.Execute (metaCallOpaque2Pi, [rMod1, 0])
      ])
      val proc1 = finishProc (pb1, lE1, false)

      (* 2. `system:$meta_call_opaque/2(Mod, Goal)`: establishes a fresh ISO cut barrier *)
      val pb2 = newProcBuilder (cx, metaCallOpaque2Pi)
      val lE2 = freshLbl pb2
      val rCut2 = freshReg pb2
      val () = emitSingleBlock (pb2, lE2, [
        W.GetLevel rCut2,
        W.Execute (metaCallCut3Pi, [0, 1, rCut2])
      ])
      val proc2 = finishProc (pb2, lE2, false)

      (* 3. `system:$meta_call_cut/3(Mod, Goal, CutReg)`: dispatches by module *)
      val pb3 = newProcBuilder (cx, metaCallCut3Pi)
      val lModEntry = freshLbl pb3
      val lModFallback = emitDispatchForProcs (pb3, 0, 1, 2, [])
      val modAtomPairs =
        List.map
          (fn m =>
             let
               val mProcs = List.filter (fn (p : W.proc) => #module (#pi p) = m) callable
               val lM = emitDispatchForProcs (pb3, 0, 1, 2, mProcs)
             in
               (internAtom (cx, m), lM)
             end)
          modules
      val () =
        emitSingleBlock (pb3, lModEntry, [
          W.SwitchOnConst {
            arg = 0,
            atoms = modAtomPairs,
            ints = [],
            default = SOME lModFallback
          }
        ])
      val proc3 = finishProc (pb3, lModEntry, false)
    in
      [proc1, proc2, proc3]
    end

  (* ---- Post-compilation analyses: shift-freedom, determinism, DirectCall ---- *)

  fun lookupInMap (entries : (W.pi * 'a) list, pi : W.pi) : 'a option =
    case List.find (fn (q, _) => W.piEq (q, pi)) entries of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun updateInMap (entries : (W.pi * 'a) list, pi : W.pi, v : 'a) : (W.pi * 'a) list =
    List.map (fn (q, old) => if W.piEq (q, pi) then (q, v) else (q, old)) entries

  (* Reachable blocks of `p` starting at `#entry p` without descending into the
     delimited `bodyLbl` of `Wam.Reset` (matching `WamLint` rule `shift-free`). *)
  fun reachableOutsideReset (p : W.proc) : W.block list =
    let
      fun dfs ([], _, acc) = List.rev acc
        | dfs (lbl :: stack, visited, acc) =
            if intMember (lbl, visited) then dfs (stack, visited, acc)
            else
              case W.findBlock (p, lbl) of
                NONE => dfs (stack, lbl :: visited, acc)
              | SOME b =>
                  let
                    val nexts =
                      List.foldl
                        (fn (ins, ns) =>
                           case ins of
                             W.Reset (_, _, _, after) => after :: ns
                           | _ => W.targetLabels ins @ ns)
                        [] (#instrs b)
                  in
                    dfs (nexts @ stack, lbl :: visited, b :: acc)
                  end
    in
      dfs ([#entry p], [], [])
    end

  fun analyzeShiftFree (procs : W.proc list, tabledPis : W.pi list) : (W.pi * bool) list =
    let
      fun isMetaProc pi =
        W.piEq (pi, metaCall1Pi) orelse W.piEq (pi, metaCallOpaque2Pi) orelse W.piEq (pi, metaCallCut3Pi)

      fun initialShiftFree (p : W.proc) : bool =
        if #dynamic p then false
        else if piMember (#pi p, tabledPis) then false
        else if isMetaProc (#pi p) then false
        else
          let
            val blks = reachableOutsideReset p
            fun instrOk ins =
              case ins of
                W.Shift _ => false
              | W.Builtin ("call_continuation", _, _) => false
              | W.Builtin ("$call_dynamic", _, _) => false
              | _ => true
          in
            List.all (fn b => List.all instrOk (#instrs b)) blks
          end

      val initMap = List.map (fn p => (#pi p, initialShiftFree p)) procs

      fun step (m : (W.pi * bool) list) : (W.pi * bool) list * bool =
        List.foldl
          (fn (p : W.proc, (acc, changed)) =>
             case lookupInMap (acc, #pi p) of
               SOME false => (acc, changed)
             | _ =>
                 let
                   val blks = reachableOutsideReset p
                   fun calleeOk callee =
                     case lookupInMap (acc, callee) of
                       SOME true => true
                     | _ => false
                   fun instrOk ins =
                     case ins of
                       W.Call (q, _, _) => calleeOk q
                     | W.Execute (q, _) => calleeOk q
                     | W.DirectCall (q, _, _) => calleeOk q
                     | _ => true
                 in
                   if List.all (fn b => List.all instrOk (#instrs b)) blks then
                     (acc, changed)
                   else
                     (updateInMap (acc, #pi p, false), true)
                 end)
          (m, false) procs

      fun fixpoint m =
        let val (m', changed) = step m in
          if changed then fixpoint m' else m'
        end
    in
      fixpoint initMap
    end

  (* Determinism abstract domain: (canFail, canMulti) *)
  type det_flags = {canFail : bool, canMulti : bool}

  fun flagsToDet ({canFail, canMulti} : det_flags) : W.det =
    case (canFail, canMulti) of
      (false, false) => W.Det
    | (true, false) => W.Semidet
    | (false, true) => W.Multi
    | (true, true) => W.Nondet

  type blk_summary = {
    canFail : bool,
    canSucceed : bool,
    canSucceedNoCut : bool,
    canMulti : bool,
    hasCut : bool
  }

  val topSummary : blk_summary = {
    canFail = true,
    canSucceed = true,
    canSucceedNoCut = true,
    canMulti = true,
    hasCut = false
  }

  val failSummary : blk_summary = {
    canFail = true,
    canSucceed = false,
    canSucceedNoCut = false,
    canMulti = false,
    hasCut = false
  }

  fun joinSummary (a : blk_summary, b : blk_summary) : blk_summary = {
    canFail = #canFail a orelse #canFail b,
    canSucceed = #canSucceed a orelse #canSucceed b,
    canSucceedNoCut = #canSucceedNoCut a orelse #canSucceedNoCut b,
    canMulti = #canMulti a orelse #canMulti b,
    hasCut = #hasCut a orelse #hasCut b
  }

  fun analyzeDeterminism (procs : W.proc list) : (W.pi * W.det) list =
    let
      fun isMetaProc pi =
        W.piEq (pi, metaCall1Pi) orelse W.piEq (pi, metaCallOpaque2Pi) orelse W.piEq (pi, metaCallCut3Pi)

      fun initFlags (p : W.proc) : det_flags =
        if #dynamic p then {canFail = true, canMulti = true}
        else if isMetaProc (#pi p) then
          {canFail = true, canMulti = true}
        else {canFail = false, canMulti = false}

      val initMap = List.map (fn p => (#pi p, initFlags p)) procs

      fun calleeFlags (m, q) : det_flags =
        case lookupInMap (m, q) of
          SOME f => f
        | NONE => {canFail = true, canMulti = true}

      fun analyzeProc (m : (W.pi * det_flags) list, p : W.proc) : det_flags =
        if #dynamic p then {canFail = true, canMulti = true}
        else if isMetaProc (#pi p) then
          {canFail = true, canMulti = true}
        else
          let
            fun evalBlock (lbl : int, visiting : int list) : blk_summary =
              if intMember (lbl, visiting) then topSummary
              else
                case W.findBlock (p, lbl) of
                  NONE => failSummary
                | SOME b => evalInstrs (#instrs b, lbl :: visiting)

            and evalOpt (NONE, _) = failSummary
              | evalOpt (SOME l, vis) = evalBlock (l, vis)

            and evalInstrs (instrs : W.instr list, vis : int list) : blk_summary =
              case instrs of
                [] => failSummary
              | ins :: rest =>
                  case ins of
                    W.Span _ => evalInstrs (rest, vis)
                  | W.GetVar _ => evalInstrs (rest, vis)
                  | W.PutVar _ => evalInstrs (rest, vis)
                  | W.PutAtom _ => evalInstrs (rest, vis)
                  | W.PutInt _ => evalInstrs (rest, vis)
                  | W.PutFloat _ => evalInstrs (rest, vis)
                  | W.PutString _ => evalInstrs (rest, vis)
                  | W.PutRat _ => evalInstrs (rest, vis)
                  | W.PutList _ => evalInstrs (rest, vis)
                  | W.PutStr _ => evalInstrs (rest, vis)
                  | W.PutDict _ => evalInstrs (rest, vis)
                  | W.GetLevel _ => evalInstrs (rest, vis)
                  | W.GetVal _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetAtom _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetInt _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetFloat _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetString _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetRat _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetList _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.GetStr _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.NeckCut =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = #canFail s,
                         canSucceed = #canSucceed s,
                         canSucceedNoCut = false,
                         canMulti = #canMulti s,
                         hasCut = true}
                      end
                  | W.Cut _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = #canFail s,
                         canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s,
                         canMulti = #canMulti s,
                         hasCut = true}
                      end
                  | W.Shift _ => topSummary
                  | W.Builtin ("call_continuation", _, _) => topSummary
                  | W.Builtin ("$call_dynamic", _, _) => topSummary
                  | W.Builtin _ =>
                      let val s = evalInstrs (rest, vis) in
                        {canFail = true, canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s, canMulti = #canMulti s, hasCut = #hasCut s}
                      end
                  | W.DirectCall (q, _, dstOpt) =>
                      let
                        val qf = calleeFlags (m, q)
                        val s = evalInstrs (rest, vis)
                      in
                        case dstOpt of
                          SOME _ => s
                        | NONE =>
                            {canFail = #canFail qf orelse #canFail s,
                             canSucceed = #canSucceed s,
                             canSucceedNoCut = #canSucceedNoCut s,
                             canMulti = (#canMulti qf andalso #canSucceedNoCut s) orelse #canMulti s,
                             hasCut = #hasCut s}
                      end
                  | W.Proceed =>
                      {canFail = false, canSucceed = true, canSucceedNoCut = true,
                       canMulti = false, hasCut = false}
                  | W.Fail => failSummary
                  | W.Throw _ =>
                      {canFail = false, canSucceed = false, canSucceedNoCut = false,
                       canMulti = false, hasCut = false}
                  | W.Jump l => evalBlock (l, vis)
                  | W.Trust l => evalBlock (l, vis)
                  | W.Execute (q, _) =>
                      let val qf = calleeFlags (m, q) in
                        {canFail = #canFail qf, canSucceed = true, canSucceedNoCut = true,
                         canMulti = #canMulti qf, hasCut = false}
                      end
                  | W.Call (q, _, contLbl) =>
                      let
                        val qf = calleeFlags (m, q)
                        val s = evalBlock (contLbl, vis)
                      in
                        {canFail = #canFail qf orelse #canFail s,
                         canSucceed = #canSucceed s,
                         canSucceedNoCut = #canSucceedNoCut s,
                         canMulti = (#canMulti qf andalso #canSucceedNoCut s) orelse #canMulti s,
                         hasCut = #hasCut s}
                      end
                  | W.Try (b, a) =>
                      let
                        val sb = evalBlock (b, vis)
                        val sa = evalBlock (a, vis)
                      in
                        {canFail = #canFail sb andalso (if #hasCut sb then true else #canFail sa),
                         canSucceed = #canSucceed sb orelse #canSucceed sa,
                         canSucceedNoCut = #canSucceedNoCut sb orelse #canSucceedNoCut sa,
                         canMulti = #canMulti sb orelse #canMulti sa
                                    orelse (#canSucceedNoCut sb andalso #canSucceed sa),
                         hasCut = #hasCut sb orelse #hasCut sa}
                      end
                  | W.Retry (b, a) =>
                      let
                        val sb = evalBlock (b, vis)
                        val sa = evalBlock (a, vis)
                      in
                        {canFail = #canFail sb andalso (if #hasCut sb then true else #canFail sa),
                         canSucceed = #canSucceed sb orelse #canSucceed sa,
                         canSucceedNoCut = #canSucceedNoCut sb orelse #canSucceedNoCut sa,
                         canMulti = #canMulti sb orelse #canMulti sa
                                    orelse (#canSucceedNoCut sb andalso #canSucceed sa),
                         hasCut = #hasCut sb orelse #hasCut sa}
                      end
                  | W.BranchBool (_, lt, lf) =>
                      joinSummary (evalBlock (lt, vis), evalBlock (lf, vis))
                  | W.SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
                      List.foldl
                        (fn (lo, acc) => joinSummary (acc, evalOpt (lo, vis)))
                        (evalOpt (l_var, vis))
                        [l_atom, l_int, l_float, l_list, l_str, l_other]
                  | W.SwitchOnConst {atoms, ints, default, ...} =>
                      let
                        val base = evalOpt (default, vis)
                        val s1 = List.foldl (fn ((_, l), acc) => joinSummary (acc, evalBlock (l, vis))) base atoms
                      in
                        List.foldl (fn ((_, l), acc) => joinSummary (acc, evalBlock (l, vis))) s1 ints
                      end
                  | W.SwitchOnStruct {table, default, ...} =>
                      let val base = evalOpt (default, vis) in
                        List.foldl (fn ((_, l), acc) => joinSummary (acc, evalBlock (l, vis))) base table
                      end
                  | W.Catch _ => topSummary
                  | W.Reset _ => topSummary

            val s = evalBlock (#entry p, [])
          in
            {canFail = #canFail s, canMulti = #canMulti s}
          end

      fun step (m : (W.pi * det_flags) list) : (W.pi * det_flags) list * bool =
        List.foldl
          (fn (p : W.proc, (acc, changed)) =>
             let
               val old = calleeFlags (acc, #pi p)
               val fresh = analyzeProc (acc, p)
               val joined : det_flags = {
                 canFail = #canFail old orelse #canFail fresh,
                 canMulti = #canMulti old orelse #canMulti fresh
               }
             in
               if #canFail joined = #canFail old andalso #canMulti joined = #canMulti old then
                 (acc, changed)
               else
                 (updateInMap (acc, #pi p, joined), true)
             end)
          (m, false) procs

      fun fixpoint m =
        let val (m', changed) = step m in
          if changed then fixpoint m' else m'
        end

      val finalMap = fixpoint initMap
    in
      List.map (fn (pi, f) => (pi, flagsToDet f)) finalMap
    end

  (* Compute which procedures are eligible for direct-style twin lowering in
     `WamToMid` (matching `WamToMid.computePureDirect` so `DirectCall` always
     targets a guaranteed direct twin). *)
  fun computePureDirect (procs : W.proc list) : (W.pi * bool) list =
    let
      fun instrOk (m : (W.pi * bool) list) (ins : W.instr) : bool =
        case ins of
          W.Try _ => false
        | W.Retry _ => false
        | W.Catch _ => false
        | W.Reset _ => false
        | W.Shift _ => false
        | W.GetLevel _ => false
        | W.Cut _ => false
        | W.Builtin ("call_continuation", _, _) => false
        | W.Builtin ("$call_dynamic", _, _) => false
        | W.Call (q, _, _) =>
            (case lookupInMap (m, q) of SOME true => true | _ => false)
        | W.Execute (q, _) =>
            (case lookupInMap (m, q) of SOME true => true | _ => false)
        | W.DirectCall (q, _, _) =>
            (case lookupInMap (m, q) of SOME true => true | _ => false)
        | _ => true

      fun initOk (p : W.proc) : bool =
        #shift_free p andalso not (#dynamic p)
        andalso (#det p = W.Det orelse #det p = W.Semidet)

      val initMap = List.map (fn p => (#pi p, initOk p)) procs

      fun step m =
        List.foldl
          (fn (p : W.proc, (acc, ch)) =>
             case lookupInMap (acc, #pi p) of
               SOME false => (acc, ch)
             | _ =>
                 if List.all (fn b => List.all (instrOk acc) (#instrs b)) (#blocks p) then
                   (acc, ch)
                 else
                   (updateInMap (acc, #pi p, false), true))
          (m, false) procs

      fun fixpoint m =
        let val (m', ch) = step m in
          if ch then fixpoint m' else m'
        end
    in
      fixpoint initMap
    end

  fun rewriteDirectCalls (procs : W.proc list) : W.proc list =
    let
      val pureMap = computePureDirect procs
      fun isPureDirect pi =
        case lookupInMap (pureMap, pi) of SOME true => true | _ => false

      fun rewriteInstrs [] = []
        | rewriteInstrs [W.Call (callee, args, contLbl)] =
            if isPureDirect callee then
              [W.DirectCall (callee, args, NONE), W.Jump contLbl]
            else
              [W.Call (callee, args, contLbl)]
        | rewriteInstrs (ins :: rest) = ins :: rewriteInstrs rest

      fun rewriteProc (p : W.proc) : W.proc =
        {pi = #pi p,
         det = #det p,
         shift_free = #shift_free p,
         dynamic = #dynamic p,
         arity = #arity p,
         nregs = #nregs p,
         entry = #entry p,
         blocks = List.map (fn b => {label = #label b, instrs = rewriteInstrs (#instrs b)}) (#blocks p)}
    in
      List.map rewriteProc procs
    end

  (* ---- Core compilation driver ---- *)

  datatype query_mode =
      QueryNone
    | QueryArgs of string * A.term * string list
    | QueryReport of string * A.term * string list

  fun compileCore (cfg : config, ext : ext_flags, resolved : M.resolved_program, qmode : query_mode)
      : W.program * W.pi option * string list =
    let
      val expanded = expandResolvedProgram (cfg, resolved)
      val rawClauses0 =
        List.map (fn (m, t, sp) => extractClause (m, t, sp)) (#clauses expanded)
      val rawClauses =
        if #swiDicts ext then List.map expandDictDotsInClause rawClauses0
        else rawClauses0
      val groups = groupClauses rawClauses

      val atoms = PlTerm.newAtomTable ()
      val functors = PlTerm.newFunctorTable ()

      val cx : compiler_ctx = {
        cfg = cfg,
        ext = ext,
        entryModule = #entryModule resolved,
        atoms = atoms,
        functors = functors,
        definedPis = ref [],
        dynamicPis = #dynamicPis expanded,
        tabledPis = #tabledPis expanded,
        liftedProcs = ref [],
        referencedPis = ref [],
        usedRepeat = ref false,
        usedMetaCall1 = ref false,
        nextHelperId = ref 0
      }

      (* Pre-register every static and dynamic procedure PI before compiling bodies *)
      val () = List.app (fn (g : pred_group) => registerDefinedProc (cx, #pi g)) groups
      val () = List.app (fn pi => registerDefinedProc (cx, pi)) (#dynamicPis expanded)

      (* Optional per-module runtime metadata startup hooks (ops, modules, static/pred props) *)
      val metaInitHooks : W.proc list =
        if #registerRuntimeMeta ext then
          List.mapPartial
            (fn rm => compileMetaInitHook (cx, rm, groups, #dynamicPis expanded))
            (#modules resolved)
        else []

      (* Compile user procedures (static or dynamic) and collect dynamic init hooks *)
      val dynInitHooksRev : W.proc list ref = ref []
      val userProcsRev : W.proc list ref = ref []
      val compiledDynPis : W.pi list ref = ref []

      fun findIdgProps (pi : W.pi) : string list =
        List.concat
          (List.mapPartial
            (fn (q, ps) => if W.piEq (q, pi) then SOME ps else NONE)
            (#idgInits expanded))

      val () =
        List.app
          (fn (g : pred_group) =>
             if piMember (#pi g, #dynamicPis expanded) then
               let
                 val p = compileDynamicProc (cx, #pi g)
                 val hook = compileDynamicInitHook (cx, #pi g, #clauses g, findIdgProps (#pi g))
               in
                 userProcsRev := p :: !userProcsRev;
                 dynInitHooksRev := hook :: !dynInitHooksRev;
                 compiledDynPis := #pi g :: !compiledDynPis
               end
             else
               userProcsRev := compileStaticProc (cx, #pi g, #clauses g) :: !userProcsRev)
          groups

      (* Also emit empty dynamic entries & declaration hooks for `:- dynamic p/n` with no static clauses *)
      val () =
        List.app
          (fn pi =>
             if piMember (pi, !compiledDynPis) then ()
             else
               let
                 val p = compileDynamicProc (cx, pi)
                 val hook = compileDynamicInitHook (cx, pi, [], findIdgProps pi)
               in
                 userProcsRev := p :: !userProcsRev;
                 dynInitHooksRev := hook :: !dynInitHooksRev;
                 compiledDynPis := pi :: !compiledDynPis
               end)
          (#dynamicPis expanded)

      (* Compile tabling/IDG registration directives emitted by PlTableExpand *)
      val tblInitHooks =
        List.map
          (fn (m, g, sp) => compileTableRegInitHook (cx, m, g, sp))
          (#tableRegDirectives expanded)

      (* Compile `:- initialization/1` directives in exact source order *)
      val initProcs =
        let
          fun go ([], _, acc) = List.rev acc
            | go ((m, g, sp) :: rest, i, acc) =
                go (rest, i + 1, compileInitGoal (cx, i, m, g, sp) :: acc)
        in
          go (#initGoals resolved, 0, [])
        end

      (* Compile optional query procedure *)
      val (queryProcs, queryPiOpt, queryVars) =
        case qmode of
          QueryNone => ([], NONE, [])
        | QueryArgs (qMod, qGoal, vars) =>
            let
              fun pickQueryPi k =
                let
                  val nm = if k = 0 then "$query" else "$query_" ^ Int.toString k
                  val cand : W.pi = {module = qMod, name = nm, arity = List.length vars}
                in
                  if isDefinedProc (cx, cand) then pickQueryPi (k + 1)
                  else (registerDefinedProc (cx, cand); cand)
                end
              val qPi = pickQueryPi 0
              val pb = newProcBuilder (cx, qPi)
              val l0 = freshLbl pb
              fun initVm ([], _, acc) = acc
                | initVm (v :: vs, i, acc) = initVm (vs, i + 1, bindVar (acc, v, i))
              val vm0 = initVm (vars, 0, [])
              val qGoal' = if #swiDicts ext then expandDictDotsInGoal (ref 0, qGoal) else qGoal
              val () = startBlock (pb, l0)
              val () = emitSpan (pb, A.spanOf qGoal')
              val () = compileGoals (pb, qMod, flattenConj qGoal', vm0, CutLocal, ContProceed)
            in
              ([finishProc (pb, l0, false)], SOME qPi, vars)
            end
        | QueryReport (qMod, qGoal, vars) =>
            let
              fun pickQueryPi k =
                let
                  val nm = if k = 0 then "$query" else "$query_" ^ Int.toString k
                  val cand : W.pi = {module = qMod, name = nm, arity = 0}
                in
                  if isDefinedProc (cx, cand) then pickQueryPi (k + 1)
                  else (registerDefinedProc (cx, cand); cand)
                end
              val qPi = pickQueryPi 0
              val pb = newProcBuilder (cx, qPi)
              val l0 = freshLbl pb
              val lReport = freshLbl pb
              val qGoal' = if #swiDicts ext then expandDictDotsInGoal (ref 0, qGoal) else qGoal
              val () = startBlock (pb, l0)
              val () = emitSpan (pb, A.spanOf qGoal')
              val vm0 = preAllocVars (pb, vars, [])
              val () = compileGoals (pb, qMod, flattenConj qGoal', vm0, CutLocal, ContJump lReport)
              val () = startBlock (pb, lReport)
              val () =
                List.app (fn v =>
                  let
                    val rVal = valOf (lookupVar (vm0, v))
                    val rNm = freshReg pb
                  in
                    pushInstr (pb, W.PutAtom (rNm, internAtom (cx, v)));
                    pushInstr (pb, W.Builtin ("$report_binding", [rNm, rVal], NONE))
                  end) vars
              val () = closeBlock (pb, W.Proceed)
            in
              ([finishProc (pb, l0, false)], SOME qPi, vars)
            end

      val userProcs = List.rev (!userProcsRev)
      val dynInitHooks = List.rev (!dynInitHooksRev)
      val liftedProcs = List.rev (!(#liftedProcs cx))

      (* Synthesize `$meta_call/1` & `$meta_call_mod/2` if used *)
      val metaProcs =
        if !(#usedMetaCall1 cx) then synthesizeMetaCallProcs (cx, userProcs) else []

      (* Synthesize `$repeat/0` if used *)
      val repeatProcs =
        if !(#usedRepeat cx) then [synthesizeRepeatProc cx] else []

      (* Synthesize undefined-predicate stubs for any unresolved referenced PIs *)
      val undefinedPis =
        sortBy W.piCompare
          (List.filter (fn pi => not (isDefinedProc (cx, pi))) (!(#referencedPis cx)))
      val stubProcs =
        List.map (fn pi => (registerDefinedProc (cx, pi); synthesizeUndefinedStub (cx, pi))) undefinedPis

      val allProcs0 =
        userProcs @ liftedProcs @ metaInitHooks @ dynInitHooks @ tblInitHooks
        @ initProcs @ queryProcs @ repeatProcs @ metaProcs @ stubProcs

      (* Analysis Pass 1: Shift-freedom fixpoint *)
      val sfMap = analyzeShiftFree (allProcs0, #tabledPis expanded)

      (* Analysis Pass 2: Determinism fixpoint *)
      val detMap = analyzeDeterminism allProcs0

      val allProcsAnnotated =
        List.map
          (fn (p : W.proc) =>
             let
               val sf = case lookupInMap (sfMap, #pi p) of SOME b => b | NONE => false
               val d = case lookupInMap (detMap, #pi p) of SOME x => x | NONE => W.Nondet
             in
               {pi = #pi p,
                det = d,
                shift_free = sf,
                dynamic = #dynamic p,
                arity = #arity p,
                nregs = #nregs p,
                entry = #entry p,
                blocks = #blocks p}
             end)
          allProcs0

      (* Analysis Pass 3: Optional DirectCall specialization *)
      val finalProcs =
        if #enableDirectCalls cfg then rewriteDirectCalls allProcsAnnotated
        else allProcsAnnotated

      val initPis =
        List.map #pi metaInitHooks
        @ List.map #pi dynInitHooks
        @ List.map #pi tblInitHooks
        @ List.map #pi initProcs

      val prog : W.program = {
        atoms = PlTerm.atomTableToVector atoms,
        functors = PlTerm.functorTableToVector functors,
        procs = finalProcs,
        init = initPis
      }
    in
      (prog, queryPiOpt, queryVars)
    end

  (* ---- Query parsing and module qualification ---- *)

  fun trimTrailingSpace (s : string) : string =
    let
      val n = String.size s
      fun scan i =
        if i <= 0 then 0
        else
          let val c = String.sub (s, i - 1) in
            if c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" then
              scan (i - 1)
            else i
          end
    in
      String.substring (s, 0, scan n)
    end

  fun ensureFullStop (s : string) : string =
    let val t = trimTrailingSpace s in
      if String.size t = 0 then "true."
      else if String.sub (t, String.size t - 1) = #"." then t
      else t ^ " ."
    end

  fun qualifyQueryGoal (ext : ext_flags, resolved : M.resolved_program,
                        entryMod : M.resolved_module option, goal : A.term) : A.term =
    let
      val curMod = #entryModule resolved

      fun resolveLocal (nm : string, ar : int) : string * string =
        case entryMod of
          NONE => (curMod, nm)
        | SOME rm =>
            (case List.find
                    (fn M.ImportPred ip => #localName ip = nm andalso #arity ip = ar
                      | M.ImportOp _ => false)
                    (#imports rm) of
               SOME (M.ImportPred ip) => (#module (#origin ip), #name (#origin ip))
             | _ => (curMod, nm))

      fun isLocalOrImported (nm : string, ar : int) : bool =
        case entryMod of
          NONE => false
        | SOME rm =>
            List.exists (fn (pd : M.pred_def) => #name (#pi pd) = nm andalso #arity (#pi pd) = ar)
                        (#preds rm)

      fun resolveInMod (targetMod : string, nm : string, ar : int, sp : S.span) : string * string =
        if targetMod = curMod then resolveLocal (nm, ar)
        else if targetMod = "system" orelse targetMod = "iso" then (targetMod, nm)
        else
          case M.findModule (resolved, targetMod) of
            NONE =>
              (case #mode resolved of
                 M.Iso13211_2 =>
                   if targetMod = "user" then ("user", nm)
                   else
                     raise M.ModuleError {
                       span = sp,
                       kind = "existence_error",
                       message = "module '" ^ targetMod ^ "' does not exist"
                     }
               | M.Quintus => (targetMod, nm))
          | SOME tm =>
              (case List.find (fn ((p : M.pi), _) => #name p = nm andalso #arity p = ar)
                              (#exportedPreds (#iface tm)) of
                 SOME (_, orig) => (#module orig, #name orig)
               | NONE =>
                   case #mode resolved of
                     M.Iso13211_2 =>
                       if targetMod = "user" then ("user", nm)
                       else
                         raise M.ModuleError {
                           span = sp,
                           kind = "permission_error",
                           message = "predicate " ^ nm ^ "/" ^ Int.toString ar
                                     ^ " is not exported by module '" ^ targetMod ^ "'"
                         }
                   | M.Quintus => (targetMod, nm))

      fun lookupQueryMeta (modName : string, nm : string, ar : int) : M.meta_arg list option =
        case M.findModule (resolved, modName) of
          NONE => NONE
        | SOME rm =>
            (case List.find (fn (ms : M.meta_spec) => #name ms = nm andalso #arity ms = ar) (#metaPreds rm) of
               SOME ms => SOME (#args ms)
             | NONE => NONE)

      fun qual g =
        let
          fun qualGoalArg c =
            case c of
              A.Var (_, csp) => A.Compound (":", [A.Atom (curMod, csp), c], csp)
            | A.Anon csp => A.Compound (":", [A.Atom (curMod, csp), c], csp)
            | A.Compound (":", [A.Atom _, _], _) => qual c
            | A.Compound (":", [_, _], csp) => A.Compound (":", [A.Atom (curMod, csp), c], csp)
            | _ => qual c

          fun qualExist c =
            case c of
              A.Compound ("^", [v, inner], csp) => A.Compound ("^", [v, qualExist inner], csp)
            | _ => qualGoalArg c

          fun qualClosureArg (extra : int, c : A.term) : A.term =
            if extra = 0 then qualGoalArg c
            else
              case c of
                A.Var (_, csp) => A.Compound (":", [A.Atom (curMod, csp), c], csp)
              | A.Anon csp => A.Compound (":", [A.Atom (curMod, csp), c], csp)
              | A.Compound (":", [A.Atom (tm, _), inner], csp) =>
                  (case inner of
                     A.Atom (nm, isp) =>
                       let val (rm, rnm) = resolveInMod (tm, nm, extra, csp) in
                         A.Compound (":", [A.Atom (rm, csp), A.Atom (rnm, isp)], csp)
                       end
                   | A.Compound (nm, args, isp) =>
                       let val (rm, rnm) = resolveInMod (tm, nm, List.length args + extra, csp) in
                         A.Compound (":", [A.Atom (rm, csp), A.Compound (rnm, args, isp)], csp)
                       end
                   | _ =>
                       if #mode resolved = M.Iso13211_2 andalso tm <> curMod then
                         A.Compound (":", [A.Atom (curMod, csp), c], csp)
                       else c)
              | A.Compound (":", [_, _], csp) => A.Compound (":", [A.Atom (curMod, csp), c], csp)
              | A.Atom (nm, csp) =>
                  if isLocalOrImported (nm, extra) then
                    let val (rm, rnm) = resolveLocal (nm, extra) in
                      A.Compound (":", [A.Atom (rm, csp), A.Atom (rnm, csp)], csp)
                    end
                  else if Option.isSome (lookupBuiltin (ext, nm, extra)) then c
                  else A.Compound (":", [A.Atom (curMod, csp), c], csp)
              | A.Compound (nm, args, csp) =>
                  let val effAr = List.length args + extra in
                    if isLocalOrImported (nm, effAr) then
                      let val (rm, rnm) = resolveLocal (nm, effAr) in
                        A.Compound (":", [A.Atom (rm, csp), A.Compound (rnm, args, csp)], csp)
                      end
                    else if Option.isSome (lookupBuiltin (ext, nm, effAr)) then c
                    else A.Compound (":", [A.Atom (curMod, csp), c], csp)
                  end
              | _ => c

          fun qualMetaArgs (modName : string, nm : string, args : A.term list) : A.term list =
            case (nm, args) of
              ("findall", [tmpl, genG, bag]) => [tmpl, qualGoalArg genG, bag]
            | ("bagof", [tmpl, genG, bag]) => [tmpl, qualExist genG, bag]
            | ("setof", [tmpl, genG, bag]) => [tmpl, qualExist genG, bag]
            | _ =>
                (case lookupQueryMeta (modName, nm, List.length args) of
                   SOME specs =>
                     if List.length specs = List.length args then
                       ListPair.map
                         (fn (spec, a) =>
                            case spec of
                              M.MetaGoal n => qualClosureArg (n, a)
                            | M.MetaExistential => qualExist a
                            | M.MetaColon => qualGoalArg a
                            | M.MetaDcg => a
                            | M.MetaNormal => a)
                         (specs, args)
                     else args
                 | NONE => args)
        in
        case g of
          A.Compound (",", [a, b], sp) => A.Compound (",", [qual a, qual b], sp)
        | A.Compound (";", [a, b], sp) => A.Compound (";", [qual a, qual b], sp)
        | A.Compound ("->", [a, b], sp) => A.Compound ("->", [qual a, qual b], sp)
        | A.Compound ("\\+", [a], sp) => A.Compound ("\\+", [qual a], sp)
        | A.Compound ("once", [a], sp) => A.Compound ("once", [qual a], sp)
        | A.Compound ("catch", [a, b, c], sp) => A.Compound ("catch", [qual a, b, qual c], sp)
        | A.Compound ("reset", [a, b, c], sp) =>
            if #delimited ext then A.Compound ("reset", [qual a, b, c], sp)
            else A.Compound (":", [A.Atom (curMod, sp), g], sp)
        | A.Compound ("call", a :: rest, sp) =>
            A.Compound ("call", qualClosureArg (List.length rest, a) :: rest, sp)
        | A.Compound (":", [A.Atom (tm, _), inner], sp) =>
            (case inner of
               A.Atom (nm, isp) =>
                 let val (rm, rnm) = resolveInMod (tm, nm, 0, sp) in
                   A.Compound (":", [A.Atom (rm, sp), A.Atom (rnm, isp)], sp)
                 end
             | A.Compound (nm, args, isp) =>
                 if nm = "," orelse nm = ";" orelse nm = "->" orelse nm = "\\+" then
                   A.Compound (":", [A.Atom (tm, sp), qual inner], sp)
                 else if nm = ":" then
                   if #mode resolved = M.Iso13211_2 andalso tm <> curMod then
                     A.Compound (":", [A.Atom (curMod, sp), g], sp)
                   else qual inner
                 else
                   let
                     val (rm, rnm) = resolveInMod (tm, nm, List.length args, sp)
                     val args' = qualMetaArgs (rm, rnm, args)
                   in
                     A.Compound (":", [A.Atom (rm, sp), A.Compound (rnm, args', isp)], sp)
                   end
             | _ =>
                 if #mode resolved = M.Iso13211_2 andalso tm <> curMod then
                   A.Compound (":", [A.Atom (curMod, sp), g], sp)
                 else g)
        | A.Compound (":", [_, _], sp) =>
            A.Compound (":", [A.Atom (curMod, sp), g], sp)
        | A.Atom (nm, sp) =>
            if nm = "true" orelse nm = "fail" orelse nm = "false"
               orelse nm = "!" orelse nm = "repeat" then g
            else if isLocalOrImported (nm, 0) then
              let val (rm, rnm) = resolveLocal (nm, 0) in
                A.Compound (":", [A.Atom (rm, sp), A.Atom (rnm, sp)], sp)
              end
            else if Option.isSome (lookupBuiltin (ext, nm, 0)) then g
            else
              A.Compound (":", [A.Atom (curMod, sp), g], sp)
        | A.Compound (nm, args, sp) =>
            let val ar = List.length args in
              if nm = "=" orelse nm = "\\=" orelse nm = "throw"
                 orelse (nm = "shift" andalso ar = 1 andalso #delimited ext) then g
              else if isLocalOrImported (nm, ar) then
                let
                  val (rm, rnm) = resolveLocal (nm, ar)
                  val args' = qualMetaArgs (rm, rnm, args)
                in
                  A.Compound (":", [A.Atom (rm, sp), A.Compound (rnm, args', sp)], sp)
                end
              else if Option.isSome (lookupBuiltin (ext, nm, ar)) then g
              else
                let val args' = qualMetaArgs (curMod, nm, args) in
                  A.Compound (":", [A.Atom (curMod, sp), A.Compound (nm, args', sp)], sp)
                end
            end
        | _ => g
        end
    in
      qual goal
    end

  fun parseAndQualifyQuery (cfg : config, ext : ext_flags, resolved : M.resolved_program, goalSrc : string)
      : string * A.term * string list =
    let
      val entryModOpt = M.findModule (resolved, #entryModule resolved)
      val basePst = #parserState (#moduleConfig cfg)
      val pst : P.state =
        case entryModOpt of
          SOME rm => {ops = #ops rm, lexer = #lexer basePst}
        | NONE => basePst
      val rawGoal = P.parseTerm (pst, "<query>", ensureFullStop goalSrc)
      val vars = collectVars rawGoal
      val qualGoal = qualifyQueryGoal (ext, resolved, entryModOpt, rawGoal)
    in
      (#entryModule resolved, qualGoal, vars)
    end

  (* ---- Public entry points ---- *)

  fun compileWithExt (cfg : config, ext : ext_flags, resolved : M.resolved_program) : W.program =
    #1 (compileCore (cfg, ext, resolved, QueryNone))

  fun compile (cfg : config, resolved : M.resolved_program) : W.program =
    compileWithExt (cfg, defaultExtFlagsFor cfg, resolved)

  fun compileSourceWithExt (cfg : config, ext : ext_flags, file : string, src : string) : W.program =
    let
      val mExt : M.ext_flags = {allowTabling = #tabling ext, allowChr = #chr ext}
      val resolved = M.resolveSourceWith (#moduleConfig cfg, mExt, file, src)
    in
      compileWithExt (cfg, ext, resolved)
    end

  fun compileSource (cfg : config, file : string, src : string) : W.program =
    let val resolved = M.resolveSource (#moduleConfig cfg, file, src) in
      compile (cfg, resolved)
    end

  fun compileWithQueryExt (cfg : config, ext : ext_flags, resolved : M.resolved_program, goalSrc : string)
      : query_program =
    let
      val (qMod, qGoal, vars) = parseAndQualifyQuery (cfg, ext, resolved, goalSrc)
      val (prog, qPiOpt, qVars) = compileCore (cfg, ext, resolved, QueryArgs (qMod, qGoal, vars))
    in
      {program = prog, queryPi = valOf qPiOpt, vars = qVars}
    end

  fun compileWithQuery (cfg : config, resolved : M.resolved_program, goalSrc : string) : query_program =
    compileWithQueryExt (cfg, defaultExtFlagsFor cfg, resolved, goalSrc)

  fun compileSourceWithQuery (cfg : config, file : string, src : string, goalSrc : string) : query_program =
    let val resolved = M.resolveSource (#moduleConfig cfg, file, src) in
      compileWithQuery (cfg, resolved, goalSrc)
    end

  fun compileWithQueryReportExt (cfg : config, ext : ext_flags, resolved : M.resolved_program, goalSrc : string)
      : query_program =
    let
      val (qMod, qGoal, vars) = parseAndQualifyQuery (cfg, ext, resolved, goalSrc)
      val (prog, qPiOpt, qVars) = compileCore (cfg, ext, resolved, QueryReport (qMod, qGoal, vars))
    in
      {program = prog, queryPi = valOf qPiOpt, vars = qVars}
    end

  fun compileWithQueryReport (cfg : config, resolved : M.resolved_program, goalSrc : string) : query_program =
    compileWithQueryReportExt (cfg, defaultExtFlagsFor cfg, resolved, goalSrc)
end
