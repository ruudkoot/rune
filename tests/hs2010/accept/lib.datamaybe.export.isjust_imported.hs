-- rows: lib.datamaybe.export.isnothing lib.datamaybe.export.fromjust lib.datamaybe.export.frommaybe lib.datamaybe.export.listtomaybe lib.datamaybe.export.maybetolist lib.datamaybe.export.catmaybes lib.datamaybe.export.mapmaybe lib.datamaybe.export.maybenothingcjust lib.datamaybe.export.maybe
-- Report 18.1: module Maybe exports each of these: an explicit import of every one compiles, and each name is used.
module Main (main) where

import Data.Maybe as Maybe (isJust, isNothing, fromJust, fromMaybe, listToMaybe, maybeToList, catMaybes, mapMaybe, Maybe(Nothing, Just), maybe)

v0 _ = isJust

v1 _ = isNothing

v2 _ = fromJust

v3 _ = fromMaybe

v4 _ = listToMaybe

v5 _ = maybeToList

v6 _ = catMaybes

v7 _ = mapMaybe

t8 :: Maybe Int -> ()
t8 _ = ()
s8_0 _ = Nothing
s8_1 _ = Just

v9 _ = maybe

main :: IO ()
main = return ()
