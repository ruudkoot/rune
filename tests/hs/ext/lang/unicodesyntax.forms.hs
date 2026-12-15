-- UnicodeSyntax: `∷`, `⇒`, `→` and `←` are `::`, `=>`, `->` and `<-`, each
-- a lexeme alone, in signatures, contexts, alternatives, `do` and a
-- comprehension; `★` is `*` in a kind (KindSignatures here, and
-- StarIsType) and an operator in an expression.
-- GHC 9.4.7 prints the same.
module Main (main) where

newtype W (f ∷ ★ → ★) a = W (f a)

class Box b where
  unbox ∷ b a → Maybe a

instance Box Maybe where
  unbox = id

twice ∷ (Box b, Show a) ⇒ b a → String
twice b = case unbox b of
  Just a → show a ++ show a
  Nothing → ""

(★) ∷ Int → Int → Int
a ★ b = a * b

main ∷ IO ()
main = do
  x ← return (2 ★ 3)
  print (x ∷ Int, twice (Just 'c'))
  case W (Just 'y') of W m → print m
  print [ y | y ← [1, 2 ∷ Int], y > 1 ]
