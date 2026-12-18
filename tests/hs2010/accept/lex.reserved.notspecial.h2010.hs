-- rows: ffi.lex.specialids
-- Report 2010 2.4 and 8.3: `foreign` joins reservedid, and nothing else does: forall, mdo, proc, rec, family, role,
-- as, hiding and qualified are varids, and so are 8.3's special identifiers, ccall, stdcall, cplusplus, jvm, dotnet,
-- safe, unsafe and export, outside a foreign declaration.
module Main (main) where

main :: IO ()
main = print [forall, mdo, proc, rec, family, role, as, hiding, qualified, ccall, stdcall, cplusplus, jvm, dotnet,
              safe, unsafe, export]
  where
    forall = 1 :: Int
    mdo = 3
    proc = 4
    rec = 5
    family = 6
    role = 7
    as = 8
    hiding = 9
    qualified = 10
    ccall = 11
    stdcall = 12
    cplusplus = 13
    jvm = 14
    dotnet = 15
    safe = 16
    unsafe = 17
    export = 18
