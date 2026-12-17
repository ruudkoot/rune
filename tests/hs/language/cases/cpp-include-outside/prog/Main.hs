{-# LANGUAGE Haskell2010, CPP #-}
module Main (main) where
#include "../Secret.h"

main :: IO ()
main = print SECRET
