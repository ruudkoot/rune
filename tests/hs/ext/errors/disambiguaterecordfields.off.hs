-- Without DisambiguateRecordFields a construction's field is any value of
-- its name: a field without its selector (NoFieldSelectors) and the
-- Prelude's `not` make `not` ambiguous there, as GHC's T18999 has it, and
-- `not` alone the Prelude's. GHC 9.4.7 refuses it too.
module Main (main) where

data Foo = Foo { not :: Int }

main :: IO ()
main = print (not True, case Foo {not = 1} of Foo n -> n)
