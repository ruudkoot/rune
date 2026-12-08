{-# LANGUAGE Haskell98 #-}
-- a module of Haskell 98 in a program of 2010: its own rules, n+k patterns,
-- over the program's library, whose `Numeric` it imports
module Old (fact, hex) where
import Numeric (showHex)

fact :: Integer -> Integer
fact 0 = 1
fact (n+1) = (n+1) * fact n

hex :: Int -> String
hex n = showHex n ""
