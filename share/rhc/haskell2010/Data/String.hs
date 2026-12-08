{-# LANGUAGE FlexibleInstances #-}
-- Module Data.String, which the Haskell 2010 Report does not have: the
-- class of OverloadedStrings' string literals (the haskell2010 roadmap's
-- M22c), base 4.3.1.0's Data/String.hs, lines 16-30, (c) The University of
-- Glasgow 2007, as provenance.tsv says, under base's licence alone. Changed
-- (LICENSE): this head, for base's pragma and header, FlexibleInstances by
-- a pragma for the instance at [Char]; base's import of GHC.Base under its
-- CPP left out for the Prelude's String.
--
-- A module under OverloadedStrings imports it with no name in scope, a
-- string literal there being `fromString "..."` of a type of IsString's.
-- Its one instance is at [Char], base 4.3's; rhc gives a list's elements
-- Char where IsString wants a list, as base's later
-- `instance (a ~ Char) => IsString [a]` does (rhc.md).

module Data.String (
   IsString(..)
 ) where

-- | Class for string-like datastructures; used by the overloaded string
--   extension (-foverloaded-strings in GHC).
class IsString a where
    fromString :: String -> a

instance IsString [Char] where
    fromString xs = xs
