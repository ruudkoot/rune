{-# LANGUAGE Haskell2010, NoTypeOperators #-}
-- TypeOperators on by -X, off by the header, the last step.
module Main (main) where

pair :: Int `Either` Bool
pair = Left 1

main :: IO ()
main = print pair
