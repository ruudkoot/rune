{-# LANGUAGE OverloadedStrings #-}
-- a literal at a type of another module's, through the store
module Main (main) where
import Greeting
main :: IO ()
main = putStrLn (greeting "world")
