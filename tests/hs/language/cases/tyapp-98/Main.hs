{-# LANGUAGE Haskell2010, TypeApplications #-}
module Main (main) where
import Old

main :: IO ()
main = print (twice @Int (+ 1) 0)
