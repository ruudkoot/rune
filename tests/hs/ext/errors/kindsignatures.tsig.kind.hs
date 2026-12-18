-- KindSignatures: a type given its kind, `(t :: k)`, is checked against
-- it, and `Maybe` is of kind * -> *, not *. GHC 9.4.7 refuses it too.
module Main (main) where

nothing :: (Maybe :: *)
nothing = undefined

main :: IO ()
main = return ()
