{-# LANGUAGE Haskell2010, NoFieldSelectors, NoDisambiguateRecordFields #-}
-- DisambiguateRecordFields on by -X, off by the header, the last step:
-- the field `not` and the Prelude's `not` are both what `not` names in a
-- construction.
module Main (main) where

data Foo = Foo { not :: Int }

main :: IO ()
main = print (case Foo {not = 1} of Foo n -> n)
