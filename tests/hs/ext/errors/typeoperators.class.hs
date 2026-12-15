-- TypeOperators: a class operator has two parameters, so it needs
-- MultiParamTypeClasses, which the refusal hints at. GHC 9.4.7 refuses it
-- too, naming MultiParamTypeClasses.
module Main (main) where

class a :=: b where
  conv :: a -> b

main :: IO ()
main = return ()
