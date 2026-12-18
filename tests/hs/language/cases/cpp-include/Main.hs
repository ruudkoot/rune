{-# LANGUAGE Haskell2010, CPP #-}
module Main (main) where
#include "Defs.h"

main :: IO ()
main = print (TWICE(SIZE), NAME)
