-- UnicodeSyntax: `⊸` is LinearTypes' arrow `%1 ->`, which rhc does not
-- support, so rhc refuses it rather than read it as an operator.
-- GHC 9.4.7 refuses it too, without LinearTypes.
module Main (main) where

f ∷ Int ⊸ Int
f x = x

main :: IO ()
main = print (f 1)
