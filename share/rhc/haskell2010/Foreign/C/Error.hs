-- Module Foreign.C.Error, chapter 26 of the Haskell 2010 Report, which
-- prints no code for it: base 4.3's, its guards as base writes them, as
-- provenance.tsv says. A modified version of the Report and of base, which
-- does not define Haskell 2010: LICENSE says what was changed.
--
-- getErrno is the errno C left as the program's last foreign call
-- returned, which the VM takes before anything of its own can change it
-- (CorePrimFfi's ffi_errno; the haskell2010 roadmap's G28); resetErrno
-- sets C's errno to 0, through C's own pointer to it (__errno_location,
-- _errno on Windows), so that a call that sets none leaves 0, and makes
-- that the last call's. The values of the errno symbols are the profile's
-- system's (--ffi-profile, Foreign.C.Types): glibc's on Linux, the same on
-- each of its four targets, and the Windows CRT's (mingw-w64's errno.h,
-- as MSVC's), -1 where the system has none, as base's configure gives;
-- isValidErrno says whether a value is not -1, and Eq is base's, an
-- invalid value equal to none. errnoToIOError's IOError is rhc's own of
-- the system's error, as its file operations raise (PreludeRuntime's
-- primFailWith): its kind by the error's name, its text the location and
-- the system's message, and of a value below 0 an illegal operation's.

module Foreign.C.Error (
    Errno(Errno), eOK, e2BIG, eACCES, eADDRINUSE, eADDRNOTAVAIL, eADV,
    eAFNOSUPPORT, eAGAIN, eALREADY, eBADF, eBADMSG, eBADRPC, eBUSY,
    eCHILD, eCOMM, eCONNABORTED, eCONNREFUSED, eCONNRESET, eDEADLK,
    eDESTADDRREQ, eDIRTY, eDOM, eDQUOT, eEXIST, eFAULT, eFBIG, eFTYPE,
    eHOSTDOWN, eHOSTUNREACH, eIDRM, eILSEQ, eINPROGRESS, eINTR, eINVAL,
    eIO, eISCONN, eISDIR, eLOOP, eMFILE, eMLINK, eMSGSIZE, eMULTIHOP,
    eNAMETOOLONG, eNETDOWN, eNETRESET, eNETUNREACH, eNFILE, eNOBUFS,
    eNODATA, eNODEV, eNOENT, eNOEXEC, eNOLCK, eNOLINK, eNOMEM, eNOMSG,
    eNONET, eNOPROTOOPT, eNOSPC, eNOSR, eNOSTR, eNOSYS, eNOTBLK,
    eNOTCONN, eNOTDIR, eNOTEMPTY, eNOTSOCK, eNOTTY, eNXIO, eOPNOTSUPP,
    ePERM, ePFNOSUPPORT, ePIPE, ePROCLIM, ePROCUNAVAIL, ePROGMISMATCH,
    ePROGUNAVAIL, ePROTO, ePROTONOSUPPORT, ePROTOTYPE, eRANGE, eREMCHG,
    eREMOTE, eROFS, eRPCMISMATCH, eRREMOTE, eSHUTDOWN, eSOCKTNOSUPPORT,
    eSPIPE, eSRCH, eSRMNT, eSTALE, eTIME, eTIMEDOUT, eTOOMANYREFS,
    eTXTBSY, eUSERS, eWOULDBLOCK, eXDEV, isValidErrno, getErrno,
    resetErrno, errnoToIOError, throwErrno, throwErrnoIf, throwErrnoIf_,
    throwErrnoIfRetry, throwErrnoIfRetry_, throwErrnoIfMinus1,
    throwErrnoIfMinus1_, throwErrnoIfMinus1Retry, throwErrnoIfMinus1Retry_,
    throwErrnoIfNull, throwErrnoIfNullRetry, throwErrnoIfRetryMayBlock,
    throwErrnoIfRetryMayBlock_, throwErrnoIfMinus1RetryMayBlock,
    throwErrnoIfMinus1RetryMayBlock_, throwErrnoIfNullRetryMayBlock,
    throwErrnoPath, throwErrnoPathIf, throwErrnoPathIf_,
    throwErrnoPathIfNull, throwErrnoPathIfMinus1, throwErrnoPathIfMinus1_
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime (primFailWith, unsafe_perform_io)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Storable (poke)
import Foreign.C.Types (CInt(..))
import ForeignProfile (profileLayout)
import System.IO (Handle)
import System.IO.Error (mkIOError, illegalOperationErrorType)

-- ---- Core's primitive (CorePrimFfi): the errno of the last call ----

ffi_errno :: IO Int

-- ---- 26.1, errno's values ----

newtype Errno = Errno CInt

instance Eq Errno where
    errno1@(Errno no1) == errno2@(Errno no2)
      | isValidErrno errno1 && isValidErrno errno2 = no1 == no2
      | otherwise                                  = False

-- whether the profile's system is Windows, whose errno values are its
-- CRT's
windows :: Bool
windows = take 8 profileLayout == "windows-"

-- an errno symbol's value: Linux's, Windows'
errno :: CInt -> CInt -> Errno
errno linux win = Errno (if windows then win else linux)

-- ---- 26.1.1, the common errno symbols ----

eOK :: Errno
eOK = Errno 0

e2BIG, eACCES, eADDRINUSE, eADDRNOTAVAIL, eADV, eAFNOSUPPORT, eAGAIN,
  eALREADY, eBADF, eBADMSG, eBADRPC, eBUSY, eCHILD, eCOMM, eCONNABORTED,
  eCONNREFUSED, eCONNRESET, eDEADLK, eDESTADDRREQ, eDIRTY, eDOM, eDQUOT,
  eEXIST, eFAULT, eFBIG, eFTYPE, eHOSTDOWN, eHOSTUNREACH, eIDRM, eILSEQ,
  eINPROGRESS, eINTR, eINVAL, eIO, eISCONN, eISDIR, eLOOP, eMFILE, eMLINK,
  eMSGSIZE, eMULTIHOP, eNAMETOOLONG, eNETDOWN, eNETRESET, eNETUNREACH,
  eNFILE, eNOBUFS, eNODATA, eNODEV, eNOENT, eNOEXEC, eNOLCK, eNOLINK,
  eNOMEM, eNOMSG, eNONET, eNOPROTOOPT, eNOSPC, eNOSR, eNOSTR, eNOSYS,
  eNOTBLK, eNOTCONN, eNOTDIR, eNOTEMPTY, eNOTSOCK, eNOTTY, eNXIO,
  eOPNOTSUPP, ePERM, ePFNOSUPPORT, ePIPE, ePROCLIM, ePROCUNAVAIL,
  ePROGMISMATCH, ePROGUNAVAIL, ePROTO, ePROTONOSUPPORT, ePROTOTYPE, eRANGE,
  eREMCHG, eREMOTE, eROFS, eRPCMISMATCH, eRREMOTE, eSHUTDOWN,
  eSOCKTNOSUPPORT, eSPIPE, eSRCH, eSRMNT, eSTALE, eTIME, eTIMEDOUT,
  eTOOMANYREFS, eTXTBSY, eUSERS, eWOULDBLOCK, eXDEV :: Errno

--                       Linux Windows
e2BIG            = errno    7    7
eACCES           = errno   13   13
eADDRINUSE       = errno   98  100
eADDRNOTAVAIL    = errno   99  101
eADV             = errno   68 (-1)
eAFNOSUPPORT     = errno   97  102
eAGAIN           = errno   11   11
eALREADY         = errno  114  103
eBADF            = errno    9    9
eBADMSG          = errno   74  104
eBADRPC          = errno (-1) (-1)
eBUSY            = errno   16   16
eCHILD           = errno   10   10
eCOMM            = errno   70 (-1)
eCONNABORTED     = errno  103  106
eCONNREFUSED     = errno  111  107
eCONNRESET       = errno  104  108
eDEADLK          = errno   35   36
eDESTADDRREQ     = errno   89  109
eDIRTY           = errno (-1) (-1)
eDOM             = errno   33   33
eDQUOT           = errno  122 (-1)
eEXIST           = errno   17   17
eFAULT           = errno   14   14
eFBIG            = errno   27   27
eFTYPE           = errno (-1) (-1)
eHOSTDOWN        = errno  112 (-1)
eHOSTUNREACH     = errno  113  110
eIDRM            = errno   43  111
eILSEQ           = errno   84   42
eINPROGRESS      = errno  115  112
eINTR            = errno    4    4
eINVAL           = errno   22   22
eIO              = errno    5    5
eISCONN          = errno  106  113
eISDIR           = errno   21   21
eLOOP            = errno   40  114
eMFILE           = errno   24   24
eMLINK           = errno   31   31
eMSGSIZE         = errno   90  115
eMULTIHOP        = errno   72 (-1)
eNAMETOOLONG     = errno   36   38
eNETDOWN         = errno  100  116
eNETRESET        = errno  102  117
eNETUNREACH      = errno  101  118
eNFILE           = errno   23   23
eNOBUFS          = errno  105  119
eNODATA          = errno   61  120
eNODEV           = errno   19   19
eNOENT           = errno    2    2
eNOEXEC          = errno    8    8
eNOLCK           = errno   37   39
eNOLINK          = errno   67  121
eNOMEM           = errno   12   12
eNOMSG           = errno   42  122
eNONET           = errno   64 (-1)
eNOPROTOOPT      = errno   92  123
eNOSPC           = errno   28   28
eNOSR            = errno   63  124
eNOSTR           = errno   60  125
eNOSYS           = errno   38   40
eNOTBLK          = errno   15 (-1)
eNOTCONN         = errno  107  126
eNOTDIR          = errno   20   20
eNOTEMPTY        = errno   39   41
eNOTSOCK         = errno   88  128
eNOTTY           = errno   25   25
eNXIO            = errno    6    6
eOPNOTSUPP       = errno   95  130
ePERM            = errno    1    1
ePFNOSUPPORT     = errno   96 (-1)
ePIPE            = errno   32   32
ePROCLIM         = errno (-1) (-1)
ePROCUNAVAIL     = errno (-1) (-1)
ePROGMISMATCH    = errno (-1) (-1)
ePROGUNAVAIL     = errno (-1) (-1)
ePROTO           = errno   71  134
ePROTONOSUPPORT  = errno   93  135
ePROTOTYPE       = errno   91  136
eRANGE           = errno   34   34
eREMCHG          = errno   78 (-1)
eREMOTE          = errno   66 (-1)
eROFS            = errno   30   30
eRPCMISMATCH     = errno (-1) (-1)
eRREMOTE         = errno (-1) (-1)
eSHUTDOWN        = errno  108 (-1)
eSOCKTNOSUPPORT  = errno   94 (-1)
eSPIPE           = errno   29   29
eSRCH            = errno    3    3
eSRMNT           = errno   69 (-1)
eSTALE           = errno  116 (-1)
eTIME            = errno   62  137
eTIMEDOUT        = errno  110  138
eTOOMANYREFS     = errno  109 (-1)
eTXTBSY          = errno   26  139
eUSERS           = errno   87 (-1)
eWOULDBLOCK      = errno   11  140
eXDEV            = errno   18   18

-- ---- 26.1.2, errno's functions ----

isValidErrno :: Errno -> Bool
isValidErrno (Errno n) = n /= -1

getErrno :: IO Errno
getErrno = ffi_errno >>= \n -> return (Errno (fromIntegral n))

-- C's errno set 0, and the last call's 0: C's pointer to it is had again
-- once it is set
resetErrno :: IO ()
resetErrno = errnoLocation >>= \p -> poke p 0 >> errnoLocation >> return ()

errnoLocation :: IO (Ptr CInt)
errnoLocation = if windows then c_errno else c_errno_location

foreign import ccall unsafe "errno.h __errno_location" c_errno_location :: IO (Ptr CInt)
foreign import ccall unsafe "errno.h _errno" c_errno :: IO (Ptr CInt)

-- rhc's IOError of the system's error, as its own operations raise
-- (PreludeRuntime's primFailWith): of the kind of the error's name, its
-- text the location and the system's message; of a value below 0, which
-- is no system's (-1 an invalid one's), an illegal operation's
errnoToIOError :: String -> Errno -> Maybe Handle -> Maybe String -> IOError
errnoToIOError loc (Errno n) maybeHdl maybeName
  | n < 0     = mkIOError illegalOperationErrorType loc maybeHdl maybeName
  | otherwise = unsafe_perform_io (catch (primFailWith loc maybeHdl maybeName (fromIntegral n)) return)

throwErrno :: String -> IO a
throwErrno loc = getErrno >>= \e -> ioError (errnoToIOError loc e Nothing Nothing)

-- ---- 26.1.3, guards for IO operations that may fail ----

throwErrnoIf :: (a -> Bool) -> String -> IO a -> IO a
throwErrnoIf pred loc f = f >>= \res -> if pred res then throwErrno loc else return res

throwErrnoIf_ :: (a -> Bool) -> String -> IO a -> IO ()
throwErrnoIf_ pred loc f = throwErrnoIf pred loc f >> return ()

throwErrnoIfRetry :: (a -> Bool) -> String -> IO a -> IO a
throwErrnoIfRetry pred loc f =
    f >>= \res ->
    if pred res
      then getErrno >>= \err ->
           if err == eINTR then throwErrnoIfRetry pred loc f else throwErrno loc
      else return res

throwErrnoIfRetry_ :: (a -> Bool) -> String -> IO a -> IO ()
throwErrnoIfRetry_ pred loc f = throwErrnoIfRetry pred loc f >> return ()

throwErrnoIfMinus1 :: Num a => String -> IO a -> IO a
throwErrnoIfMinus1 = throwErrnoIf (== -1)

throwErrnoIfMinus1_ :: Num a => String -> IO a -> IO ()
throwErrnoIfMinus1_ = throwErrnoIf_ (== -1)

throwErrnoIfMinus1Retry :: Num a => String -> IO a -> IO a
throwErrnoIfMinus1Retry = throwErrnoIfRetry (== -1)

throwErrnoIfMinus1Retry_ :: Num a => String -> IO a -> IO ()
throwErrnoIfMinus1Retry_ = throwErrnoIfRetry_ (== -1)

throwErrnoIfNull :: String -> IO (Ptr a) -> IO (Ptr a)
throwErrnoIfNull = throwErrnoIf (== nullPtr)

throwErrnoIfNullRetry :: String -> IO (Ptr a) -> IO (Ptr a)
throwErrnoIfNullRetry = throwErrnoIfRetry (== nullPtr)

throwErrnoIfRetryMayBlock :: (a -> Bool) -> String -> IO a -> IO b -> IO a
throwErrnoIfRetryMayBlock pred loc f on_block =
    f >>= \res ->
    if pred res
      then getErrno >>= \err ->
           if err == eINTR then throwErrnoIfRetryMayBlock pred loc f on_block
           else if err == eWOULDBLOCK || err == eAGAIN
             then on_block >> throwErrnoIfRetryMayBlock pred loc f on_block
             else throwErrno loc
      else return res

throwErrnoIfRetryMayBlock_ :: (a -> Bool) -> String -> IO a -> IO b -> IO ()
throwErrnoIfRetryMayBlock_ pred loc f on_block = throwErrnoIfRetryMayBlock pred loc f on_block >> return ()

throwErrnoIfMinus1RetryMayBlock :: Num a => String -> IO a -> IO b -> IO a
throwErrnoIfMinus1RetryMayBlock = throwErrnoIfRetryMayBlock (== -1)

throwErrnoIfMinus1RetryMayBlock_ :: Num a => String -> IO a -> IO b -> IO ()
throwErrnoIfMinus1RetryMayBlock_ = throwErrnoIfRetryMayBlock_ (== -1)

throwErrnoIfNullRetryMayBlock :: String -> IO (Ptr a) -> IO b -> IO (Ptr a)
throwErrnoIfNullRetryMayBlock = throwErrnoIfRetryMayBlock (== nullPtr)

throwErrnoPath :: String -> FilePath -> IO a
throwErrnoPath loc path = getErrno >>= \e -> ioError (errnoToIOError loc e Nothing (Just path))

throwErrnoPathIf :: (a -> Bool) -> String -> FilePath -> IO a -> IO a
throwErrnoPathIf pred loc path f = f >>= \res -> if pred res then throwErrnoPath loc path else return res

throwErrnoPathIf_ :: (a -> Bool) -> String -> FilePath -> IO a -> IO ()
throwErrnoPathIf_ pred loc path f = throwErrnoPathIf pred loc path f >> return ()

throwErrnoPathIfNull :: String -> FilePath -> IO (Ptr a) -> IO (Ptr a)
throwErrnoPathIfNull = throwErrnoPathIf (== nullPtr)

throwErrnoPathIfMinus1 :: Num a => String -> FilePath -> IO a -> IO a
throwErrnoPathIfMinus1 = throwErrnoPathIf (== -1)

throwErrnoPathIfMinus1_ :: Num a => String -> FilePath -> IO a -> IO ()
throwErrnoPathIfMinus1_ = throwErrnoPathIf_ (== -1)
