-- A polymorphic argument's type variable is its own: the argument
-- returns its value of the variable's type, which would escape the
-- argument's scope into the result. GHC 9.4.7 refuses it too.
module Main (main) where

runner :: (forall s. s -> Int -> r) -> r
runner f = f () 0

bad = runner (\x _ -> x)

main :: IO ()
main = return ()
