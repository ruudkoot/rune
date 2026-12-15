-- Without EmptyCase, a `case` must have an alternative (3.13), and the
-- refusal names the name that would allow it (D11). GHC 9.4.7 refuses it
-- too under -XHaskell2010 ("Use EmptyCase to allow this").
module Main (main) where

data Void

absurd :: Void -> a
absurd v = case v of {}

main :: IO ()
main = print (length [absurd undefined :: Int])
