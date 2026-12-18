{-# LANGUAGE Haskell2010, CPP #-}
module Main (main) where
#ifndef __GLASGOW_HASKELL__
#error rhc defines no __GLASGOW_HASKELL__
#endif

main :: IO ()
main = print 1
