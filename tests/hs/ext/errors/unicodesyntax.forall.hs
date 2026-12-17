-- UnicodeSyntax without ExplicitForAll: `∀` is `forall`, a keyword only
-- under ExplicitForAll, so rhc refuses it rather than read it as an
-- operator, and its hint names ExplicitForAll.
-- GHC 9.4.7 refuses it too, "Illegal symbol '∀' in type".
module Main (main) where

f ∷ ∀ a. a → a
f x = x

main :: IO ()
main = print (f 'x')
