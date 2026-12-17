{-# LANGUAGE Haskell2010, NoTupleSections #-}
-- TupleSections on by -X, off by the header, the last step.
module Main (main) where

main :: IO ()
main = print (map (, 'z') "ab")
