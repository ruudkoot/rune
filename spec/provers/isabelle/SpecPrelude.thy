(* SpecPrelude.thy -- the Isabelle/HOL prelude of the runespec export (docs/plans/specification.md, D8, M9),
   written by hand: what spec/generated/hol/SpecPreludeScript.sml gives the HOL4 backend, with the same names.
   Finite sets as lists (4.2 Fin A, equal up to order and repetition), finite maps as association lists
   (A -fin-> B, the first entry of a key wins), atoms as numbers (D2: TyName, ExName and Addr are atoms with a
   stamp), the option type (Some/None) and tuples as Isabelle/HOL's own.
   HOL's equality is polymorphic, so no decidable-equality class is needed; the predicates (memSet, subsetSet,
   notin) are bool, as in HOL4.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 isabelle process -l HOL -T spec/provers/isabelle/SpecPrelude
   or:    isabelle build -D tests/out/spec/provers/isabelle   (the HOL image must be built already) *)
theory SpecPrelude
  imports Main
begin

type_synonym atom = nat

section \<open>sets as lists\<close>

definition memSet :: "'a \<Rightarrow> 'a list \<Rightarrow> bool" where
  "memSet x s \<longleftrightarrow> x \<in> set s"                        \<comment> \<open>x in s; HOL4: MEM\<close>
definition notin :: "'a \<Rightarrow> 'a list \<Rightarrow> bool" where
  "notin x s \<longleftrightarrow> x \<notin> set s"                         \<comment> \<open>x notin s: the fresh premise of D2\<close>
definition insertSet :: "'a \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "insertSet x s = (if x \<in> set s then s else x # s)"
definition unionSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "unionSet s t = foldl (\<lambda>acc x. insertSet x acc) t s"
definition interSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "interSet s t = filter (\<lambda>x. x \<in> set t) s"
definition diffSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> 'a list" where
  "diffSet s t = filter (\<lambda>x. x \<notin> set t) s"
definition subsetSet :: "'a list \<Rightarrow> 'a list \<Rightarrow> bool" where
  "subsetSet s t \<longleftrightarrow> set s \<subseteq> set t"                  \<comment> \<open>HOL4: EVERY (\x. MEM x t) s\<close>
definition setOfList :: "'a list \<Rightarrow> 'a list" where
  "setOfList xs = foldl (\<lambda>acc x. insertSet x acc) [] xs"
definition emptySet :: "'a list" where
  "emptySet = []"

section \<open>finite maps as association lists (4.2)\<close>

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
text \<open>f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise\<close>
definition plusMap :: "('k \<times> 'v) list \<Rightarrow> ('k \<times> 'v) list \<Rightarrow> ('k \<times> 'v) list" where
  "plusMap f g = g @ filter (\<lambda>(k, v). k \<notin> set (map fst g)) f"
definition inDom :: "'k \<Rightarrow> ('k \<times> 'v) list \<Rightarrow> bool" where
  "inDom k m \<longleftrightarrow> k \<in> set (Dom m)"

section \<open>the shape of the sanity lemmas the backend may emit; the proofs are not part of the export\<close>

lemma lookupMap_append_left:
  "lookupMap g k = Some v \<Longrightarrow> lookupMap (g @ h) k = Some v"
  by (induction g k rule: lookupMap.induct) (auto split: if_splits)

lemma lookupMap_plusMap_left:
  "lookupMap g k = Some v \<Longrightarrow> lookupMap (plusMap f g) k = Some v"
  unfolding plusMap_def by (rule lookupMap_append_left)

end
