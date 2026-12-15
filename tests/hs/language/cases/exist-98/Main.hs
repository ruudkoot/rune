{-# LANGUAGE ExistentialQuantification #-}
-- a module of 98 reads no name from its header: ExistentialQuantification
-- unread, its `forall` refused with D11's hint naming `-X`
module Main (main) where

data Showable = forall a. Show a => MkShowable a

main :: IO ()
main = case MkShowable 'x' of MkShowable v -> print v
