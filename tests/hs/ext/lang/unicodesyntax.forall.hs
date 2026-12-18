-- UnicodeSyntax with ExplicitForAll: `∀` is `forall`, heading a
-- signature's type at the top level, in a class and in a `let`.
-- GHC 9.4.7 prints the same.
module Main (main) where

swap ∷ ∀ a b. (a, b) → (b, a)
swap (x, y) = (y, x)

class Sized f where
  size ∷ ∀ a. f a → Int

instance Sized [] where
  size = length

main ∷ IO ()
main = do
  let twice ∷ ∀ c. c → [c]
      twice c = [c, c]
  print (swap (1 ∷ Int, 'c'), twice True, size "abc")
