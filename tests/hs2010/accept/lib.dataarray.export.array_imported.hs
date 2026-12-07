-- rows: lib.dataarray.export.array.2 lib.dataarray.export.listarray lib.dataarray.export.bang lib.dataarray.export.bounds lib.dataarray.export.indices lib.dataarray.export.elems lib.dataarray.export.assocs lib.dataarray.export.accumarray lib.dataarray.export.slashslash lib.dataarray.export.accum lib.dataarray.export.ixmap
-- Report 16.4: module Array exports each of these: an explicit import of every one compiles, and each name is used.
module Main (main) where

import Data.Array as Array (Array, array, listArray, (!), bounds, indices, elems, assocs, accumArray, (//), accum, ixmap)

t0 :: Array Int Int -> ()
t0 _ = ()

v1 _ = array

v2 _ = listArray

v3 _ = (!)

v4 _ = bounds

v5 _ = indices

v6 _ = elems

v7 _ = assocs

v8 _ = accumArray

v9 _ = (//)

v10 _ = accum

v11 _ = ixmap

main :: IO ()
main = return ()
