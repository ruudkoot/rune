-- UnicodeSyntax: `∀` is `forall`, which only ExplicitForAll's types read
-- and rhc does not support, so rhc refuses it rather than read it as an
-- operator.
-- GHC 9.4.7 refuses it too, "Illegal symbol '∀' in type".
module Main (main) where

f ∷ ∀ a. a → a
f x = x

main :: IO ()
main = print (f 'x')
