{-# LANGUAGE Haskell2010 #-}
-- `forall` heading a local signature's type without ExplicitForAll: the
-- `.` after the type it begins left unread, with D11's hint
module Main (main) where

main :: IO ()
main = print (g 'x')
  where
    g :: forall b. b -> b
    g y = y
