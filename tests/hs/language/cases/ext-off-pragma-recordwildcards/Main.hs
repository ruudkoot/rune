{-# LANGUAGE Haskell2010, NoRecordWildCards #-}
-- RecordWildCards on by -X, off by the header, the last step.
module Main (main) where

data P = P { x :: Int }

main :: IO ()
main = case P 1 of P {..} -> print x
