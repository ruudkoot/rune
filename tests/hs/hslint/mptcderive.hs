{-# LANGUAGE Haskell2010, MultiParamTypeClasses, DeriveAnyClass #-}
-- The haskell2010 roadmap's M21 with M22: a deriving clause that names a
-- class of two parameters alone gives it one type, the data type, where
-- it takes two, so it is refused, by the checker too
module Main (main) where

class Convert a b

data Pair a b = Pair a b deriving Convert

main :: IO ()
main = return ()
