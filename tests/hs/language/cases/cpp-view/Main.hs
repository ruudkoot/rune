{-# LANGUAGE Haskell2010, CPP #-}
module Main (main) where
#define ANSWER 42

main :: IO ()
main = print ANSWER
