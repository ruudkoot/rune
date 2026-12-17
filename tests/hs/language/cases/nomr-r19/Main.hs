{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- a signature with a context for a variable of a pattern binding that is not simple (R19)
a :: Num t => t
(a, b) = (1, 'x')
main :: IO ()
main = print (a :: Int, a :: Double, b)
