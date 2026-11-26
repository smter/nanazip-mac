// C interface to the NanaZip engine for the macOS app.
//
// All strings are UTF-8. Archive paths use '/' separators. One NZArchive must
// not be used from two threads at once; different archives are independent.
// Callbacks run on the thread that called into the engine.

#ifndef NANAZIP_ENGINE_H
#define NANAZIP_ENGINE_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct NZArchive NZArchive;

typedef enum {
    NZStatusOK = 0,
    NZStatusCancelled,
    NZStatusNotAnArchive,
    NZStatusWrongPassword,
    NZStatusUnsupported,
    NZStatusOutOfMemory,
    NZStatusIO,
    NZStatusFailed,
} NZStatus;

typedef enum {
    NZOverwriteYes = 0,
    NZOverwriteYesToAll,
    NZOverwriteNo,
    NZOverwriteNoToAll,
    NZOverwriteAutoRename,
    NZOverwriteCancel,
} NZOverwriteAnswer;

typedef struct {
    uint64_t size;
    double modified;
} NZFileStamp;

typedef struct {
    void *context;
    // Returns a malloc'd password the engine frees, or NULL to cancel.
    char *(*password)(void *context);
    // Returns true to keep going, false to cancel. path may be NULL.
    bool (*progress)(void *context, uint64_t completed, uint64_t total, const char *path);
    NZOverwriteAnswer (*overwrite)(void *context, const char *existingPath, NZFileStamp existing,
                                   const char *archivePath, NZFileStamp incoming);
    // One call per item that could not be processed. path may be NULL.
    void (*failure)(void *context, const char *path, const char *message);
} NZCallbacks;

typedef struct {
    const char *path;
    const char *method;
    const char *symlinkTarget;
    uint64_t size;
    uint64_t packedSize;
    double modified;
    uint32_t crc;
    uint32_t posixMode;
    bool isDirectory;
    bool isEncrypted;
    bool hasSize;
    bool hasPackedSize;
    bool hasModified;
    bool hasCRC;
} NZItem;

typedef struct {
    const char *format;
    const char *method;
    uint64_t physicalSize;
    uint64_t headersSize;
    uint64_t blockCount;
    uint32_t itemCount;
    bool isSolid;
} NZArchiveInfo;

// fileCount and folderCount are the requested items that were processed
// without error.
typedef struct {
    NZStatus status;
    uint64_t fileCount;
    uint64_t folderCount;
    uint64_t failureCount;
} NZResult;

typedef enum {
    NZExtractDefault = 0,
    // Check the data without writing files.
    NZExtractTest = 1 << 0,
    // Drop directory names and write every file straight into the destination.
    NZExtractFlatten = 1 << 1,
    NZExtractOverwriteAll = 1 << 2,
    NZExtractSkipExisting = 1 << 3,
    NZExtractRenameIncoming = 1 << 4,
} NZExtractFlags;

// Loads the codec modules from moduleDirectory. Call once before anything
// else. On failure *message is a malloc'd description the caller frees.
NZStatus nz_initialize(const char *moduleDirectory, char **message);

// On failure returns NULL, sets *status, and sets *message to a malloc'd
// description the caller frees.
NZArchive *nz_open(const char *path, const NZCallbacks *callbacks, NZStatus *status, char **message);
void nz_close(NZArchive *archive);

void nz_archive_info(NZArchive *archive, NZArchiveInfo *info);

// The strings in *item stay valid until the next call on the same archive.
bool nz_get_item(NZArchive *archive, uint32_t index, NZItem *item);

// indices NULL means every item. stripPrefix names leading path components to
// remove from each extracted path, or NULL.
NZResult nz_extract(NZArchive *archive, const uint32_t *indices, uint32_t count,
                    const char *destination, const char *stripPrefix, uint32_t flags,
                    const NZCallbacks *callbacks);

typedef struct {
    const char *name;
    const char *value;
} NZProperty;

typedef struct {
    // The engine's format name such as "7z", "zip" or "tar".
    const char *format;
    // The engine's own method properties, the pairs "-m<name>=<value>" passes
    // on the command line: {"0", "zstd"}, {"x", "5"}, {"he", "on"}.
    const NZProperty *properties;
    uint32_t propertyCount;
    // NULL writes an unencrypted archive.
    const char *password;
} NZCreateOptions;

// Writes a new archive holding the files and folders at inputs, each stored
// under its last path component. Fails when archivePath already exists.
// callbacks->progress and callbacks->failure are used; total is 0 while the
// inputs are still being scanned.
NZResult nz_create(const char *archivePath, const char *const *inputs, uint32_t inputCount,
                   const NZCreateOptions *options, const NZCallbacks *callbacks);

#ifdef __cplusplus
}
#endif

#endif
