{-# LANGUAGE Haskell2010, NoImplicitPrelude #-}
module Main (main) where
import System.IO (IO)
main :: IO ()
main = Prelude.print (nub [1])
