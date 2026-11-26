// macOS counterpart of NanaZip's K7Base platform layer (NanaZip/K7Base).
// Declares the subset the command line and codec module call. The Windows
// header also carries Detours, BCrypt hashing and WinRT helpers, which the
// macOS build does not link.

#ifndef K7_BASE
#define K7_BASE

#include <Mile.Mobility.Portable.Types.h>

#ifndef EXTERN_C
#ifdef __cplusplus
#define EXTERN_C extern "C"
#else
#define EXTERN_C extern
#endif
#endif

#ifndef _In_
#define _In_
#define _In_opt_
#define _Out_
#endif

EXTERN_C MO_BOOL MOAPI K7BaseGetAllowedHandlerPolicy(_In_ MO_CONSTANT_STRING Name);
EXTERN_C MO_BOOL MOAPI K7BaseGetAllowedCodecPolicy(_In_ MO_CONSTANT_STRING Name);
EXTERN_C MO_UINT32 MOAPI K7BaseGetWriteZoneIdExtractPolicy();
EXTERN_C MO_RESULT MOAPI K7BaseDisableDynamicCodeGeneration();
EXTERN_C MO_RESULT MOAPI K7BaseDisableChildProcessCreation();
EXTERN_C MO_RESULT MOAPI K7BaseInitialize();

#endif
