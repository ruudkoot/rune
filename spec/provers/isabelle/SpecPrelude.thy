(* SpecPrelude.thy -- the Isabelle/HOL prelude of the runespec export (docs/plans/specification.md, D8, M9),
   written by hand and copied into spec/generated/isabelle by `runespec --isabelle`: what
   spec/provers/hol/SpecPreludeScript.sml gives the HOL4 backend, with the same names.
   Finite sets as lists sorted by their elements' order (4.2 Fin A, equal up to order and repetition; the sorted
   list is the canonical form the engine prints), finite maps as association lists sorted by key (A -fin-> B, one
   entry per key; f + g inserts g's entries into f), atoms as numbers (D2: TyName, ExName and Addr are atoms with
   a stamp), the option type (Some/None) and tuples as Isabelle/HOL's own.
   HOL's equality is polymorphic, so no decidable-equality class is needed; the predicates (memSet, subsetSet,
   notin) are bool, as in HOL4; memb is the boolean membership under the other preludes' name.  The orders:
   str_lt is the byte order of strings, lab_lt the engine's order of record labels (alphabetic before numeric,
   numeric by value), < on numbers.
   Check: isabelle build -D spec/generated/isabelle   (the ROOT beside the theories; the HOL image must be built) *)
theory SpecPrelude
  imports Main
begin

type_synonym atom = nat

section \<open>orders\<close>

fun str_lt :: "string \<Rightarrow> string \<Rightarrow> bool" where
  "str_lt [] [] = False"
| "str_lt [] (d # t) = True"
| "str_lt (c # s) [] = False"
| "str_lt (c # s) (d # t) = (if (of_char c :: nat) < of_char d then True else if c = d then str_lt s t else False)"
definition is_num_lab :: "string \<Rightarrow> bool" where
  "is_num_lab s \<longleftrightarrow> s \<noteq> [] \<and> list_all (\<lambda>c. c \<in> set ''0123456789'') s"
definition num_of_lab :: "string \<Rightarrow> nat" where
  "num_of_lab s = foldl (\<lambda>acc c. 10 * acc + ((of_char c :: nat) - 48)) 0 s"
definition lab_lt :: "string \<Rightarrow> string \<Rightarrow> bool" where
  "lab_lt a b = (if is_num_lab a then is_num_lab b \<and> num_of_lab a < num_of_lab b
                 else if is_num_lab b then True else str_lt a b)"

section \<open>sets as sorted lists\<close>

definition memSet :: "'a \<Rightarrow> 'a list \<Rightarrow> bool" where
  "memSet x s \<longleftrightarrow> x \<in> set s"                        \<comment> \<open>x in s; HOL4: MEM\<close>
definition notin :: "'a \<Rightarrow> 'a list \<Rightarrow> bool" where
  "notin x s \<longleftrightarrow> x \<notin> set s"                         \<comment> \<open>x notin s: the fresh premise of D2\<close>
definition memb :: "'a \<Rightarrow> 'a list \<Rightarrow> bool" where
  "memb x s \<longleftrightarrow> x \<in> set s"
fun insertSetBy :: "('a \<Rightarrow> 'a \<Rightarrow> bool) \<Rightarrow> 'a \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "insertSetBy lt x [] = [x]"
| "insertSetBy lt x (y # s) = (if x = y then y # s else if lt x y then x # y # s else y # insertSetBy lt x s)"
definition unionSetBy :: "('a \<Rightarrow> 'a \<Rightarrow> bool) \<Rightarrow> 'a list \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "unionSetBy lt s t = foldl (\<lambda>acc x. insertSetBy lt x acc) t s"
definition setOfListBy :: "('a \<Rightarrow> 'a \<Rightarrow> bool) \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "setOfListBy lt xs = foldl (\<lambda>acc x. insertSetBy lt x acc) [] xs"
definition insertSet :: "string \<Rightarrow> string list \<Rightarrow> string list" where
  "insertSet x s = insertSetBy str_lt x s"
definition unionSet :: "string list \<Rightarrow> string list \<Rightarrow> string list" where
  "unionSet s t = unionSetBy str_lt s t"
definition setOfList :: "string list \<Rightarrow> string list" where
  "setOfList xs = setOfListBy str_lt xs"
definition insertSetN :: "nat \<Rightarrow> nat list \<Rightarrow> nat list" where
  "insertSetN x s = insertSetBy (\<lambda>a b. a < b) x s"
definition unionSetN :: "nat list \<Rightarrow> nat list \<Rightarrow> nat list" where
  "unionSetN s t = unionSetBy (\<lambda>a b. a < b) s t"
definition interSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "interSet s t = filter (\<lambda>x. x \<in> set t) s"
definition diffSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "diffSet s t = filter (\<lambda>x. x \<notin> set t) s"
definition subsetSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> bool" where
  "subsetSet s t \<longleftrightarrow> set s \<subseteq> set t"                  \<comment> \<open>HOL4: EVERY (\x. MEM x t) s\<close>
definition emptySet :: "'a list" where
  "emptySet = []"
fun subsets :: "'a list \<Rightarrow> 'a list list" where
  "subsets [] = [[]]"
| "subsets (x # xs) = (let ss = subsets xs in ss @ map (\<lambda>s. x # s) ss)"

section \<open>finite maps as sorted association lists (4.2)\<close>

fun lookupMap :: "('k \<times> 'v) list \<Rightarrow> 'k \<Rightarrow> 'v option" where
  "lookupMap [] k = None"
| "lookupMap ((k', v) # rest) k = (if k = k' then Some v else lookupMap rest k)"
definition Dom :: "('k \<times> 'v) list \<Rightarrow> 'k list" where
  "Dom m = map fst m"
definition Ran :: "('k \<times> 'v) list \<Rightarrow> 'v list" where
  "Ran m = map snd m"
definition emptyMap :: "('k \<times> 'v) list" where
  "emptyMap = []"
definition singletonMap :: "'k \<Rightarrow> 'v \<Rightarrow> ('k \<times> 'v) list" where
  "singletonMap k v = [(k, v)]"                       \<comment> \<open>{k |-> v}\<close>
fun insertMapBy :: "('k \<Rightarrow> 'k \<Rightarrow> bool) \<Rightarrow> 'k \<Rightarrow> 'v \<Rightarrow> ('k \<times> 'v) list \<Rightarrow> ('k \<times> 'v) list" where
  "insertMapBy lt k v [] = [(k, v)]"
| "insertMapBy lt k v ((k', v') # rest) =
     (if k = k' then (k, v) # rest else if lt k k' then (k, v) # (k', v') # rest else (k', v') # insertMapBy lt k v rest)"
text \<open>f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise\<close>
definition plusMapBy :: "('k \<Rightarrow> 'k \<Rightarrow> bool) \<Rightarrow> ('k \<times> 'v) list \<Rightarrow> ('k \<times> 'v) list \<Rightarrow> ('k \<times> 'v) list" where
  "plusMapBy lt f g = foldl (\<lambda>acc kv. insertMapBy lt (fst kv) (snd kv) acc) f g"
definition plusMap :: "(string \<times> 'v) list \<Rightarrow> (string \<times> 'v) list \<Rightarrow> (string \<times> 'v) list" where
  "plusMap f g = plusMapBy str_lt f g"
definition plusMapL :: "(string \<times> 'v) list \<Rightarrow> (string \<times> 'v) list \<Rightarrow> (string \<times> 'v) list" where
  "plusMapL f g = plusMapBy lab_lt f g"
definition plusMapN :: "(nat \<times> 'v) list \<Rightarrow> (nat \<times> 'v) list \<Rightarrow> (nat \<times> 'v) list" where
  "plusMapN f g = plusMapBy (\<lambda>a b. a < b) f g"
definition inDom :: "'k \<Rightarrow> ('k \<times> 'v) list \<Rightarrow> bool" where
  "inDom k m \<longleftrightarrow> k \<in> set (Dom m)"

section \<open>strings and the fresh type variables of 4.4's eta-conversion\<close>

definition take2 :: "string \<Rightarrow> string" where
  "take2 s = take 2 s"
definition strcat :: "string \<Rightarrow> string \<Rightarrow> string" where
  "strcat a b = a @ b"
definition fresh_tyvars :: "nat \<Rightarrow> string list" where
  "fresh_tyvars n = map (\<lambda>i. CHR 0x27 # replicate (i + 1) (CHR ''x'')) [0..<n]"

section \<open>the shape of the sanity lemmas the backend may emit; the proofs are not part of the export\<close>

lemma lookupMap_cons_same:
  "lookupMap ((k, v) # rest) k = Some v"
  by simp

end
