{-# LANGUAGE Haskell2010, StandaloneKindSignatures #-}
-- StandaloneKindSignatures on by the header of a module of Haskell 2010:
-- the signature gives `f` its kind, which nothing else does.
module Main (main) where

type Phantom :: (* -> *) -> *
data Phantom f = Phantom

phantom :: Phantom Maybe
phantom = Phantom

main :: IO ()
main = case phantom of Phantom -> putStrLn "phantom"
