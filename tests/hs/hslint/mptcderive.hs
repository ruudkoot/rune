{-# LANGUAGE Haskell2010, MultiParamTypeClasses, DeriveAnyClass #-}
-- The haskell2010 roadmap's M21 with M22: DeriveAnyClass derives a class
-- of one parameter, and a deriving clause names a class alone, so that a
-- class of two is refused, by the checker too
module Main (main) where

class Convert a b

data Pair a b = Pair a b deriving Convert

main :: IO ()
main = return ()
