-- Module Data.Kind, which the Haskell 2010 Report does not have: the name of
-- the kind of types, as base 4.9's Data.Kind gives it, for the kinds that
-- KindSignatures and StandaloneKindSignatures write (the haskell2010
-- roadmap's M19). rhc's own code, as provenance.tsv says.
--
-- A kind that names `Type` is `*`: the renamer knows it by the entity it
-- resolves to, never by its spelling, so a qualified name of it and a
-- re-export of it are too, and a kind holds no other name (rhc.md). As a
-- type it has no value a program can make: its constructor, which the module
-- does not export, is there because a data type of the library with none is
-- one of Core's own (the desugarer's isPrimData). base's Constraint is left
-- out, as rhc has no kind of constraints.

module Data.Kind (Type) where

-- | The kind of types, which a kind writes `*` as well.
data Type = KindOfTypes
