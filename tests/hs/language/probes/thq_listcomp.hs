{-# LANGUAGE TemplateHaskellQuotes #-}
module M where
f :: [Int] -> [Int]
f xs = [e|e<-xs]
