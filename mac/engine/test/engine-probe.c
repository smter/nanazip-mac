// Opens an archive through the C interface, lists it, and tests or extracts it.
// usage: engine-probe <module dir> <archive> [test | extract <destination>]
//        engine-probe <module dir> <new archive> create <format> <input> [name=value]...
// NZ_PASSWORD supplies the password; NZ_CANCEL_AFTER cancels at that many bytes.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "NanaZipEngine.h"

static unsigned progressCalls;
static unsigned failures;
static uint64_t cancelAfter;

static double now(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static char *password(void *context)
{
    const char *given = getenv("NZ_PASSWORD");
    return given ? strdup(given) : NULL;
}

static bool progress(void *context, uint64_t completed, uint64_t total, const char *path)
{
    progressCalls++;
    return !(cancelAfter && completed >= cancelAfter);
}

static void failure(void *context, const char *path, const char *message)
{
    if (failures++ < 5)
        printf("failure: %s: %s\n", path ? path : "(archive)", message);
}

int main(int argc, char **argv)
{
    char *message = NULL;
    if (nz_initialize(argv[1], &message) != NZStatusOK) {
        printf("initialize failed: %s\n", message);
        return 1;
    }
    if (getenv("NZ_CANCEL_AFTER"))
        cancelAfter = strtoull(getenv("NZ_CANCEL_AFTER"), NULL, 10);

    NZCallbacks callbacks = { NULL, password, progress, NULL, failure };
    if (argc > 5 && strcmp(argv[3], "create") == 0) {
        NZProperty properties[16];
        uint32_t count = 0;
        for (int i = 6; i < argc && count < 16; i++) {
            char *equals = strchr(argv[i], '=');
            *equals = 0;
            properties[count++] = (NZProperty){ argv[i], equals + 1 };
        }
        NZCreateOptions options = { argv[4], properties, count, getenv("NZ_PASSWORD") };
        const char *inputs[] = { argv[5] };
        double started = now();
        NZResult r = nz_create(argv[2], inputs, 1, &options, &callbacks);
        printf("create: %.0f ms, status=%d files=%llu folders=%llu failures=%llu progressCalls=%u\n",
               (now() - started) * 1e3, r.status, (unsigned long long)r.fileCount,
               (unsigned long long)r.folderCount, (unsigned long long)r.failureCount, progressCalls);
        return r.status;
    }
    NZStatus status;
    double t = now();
    NZArchive *archive = nz_open(argv[2], &callbacks, &status, &message);
    if (!archive) {
        printf("open failed: status=%d %s\n", status, message);
        return 2;
    }
    NZArchiveInfo info;
    nz_archive_info(archive, &info);
    printf("open: %.1f ms, format=%s method=[%s] items=%u solid=%d blocks=%llu\n",
           (now() - t) * 1e3, info.format, info.method, info.itemCount, info.isSolid,
           (unsigned long long)info.blockCount);

    t = now();
    uint64_t bytes = 0, dirs = 0, pathBytes = 0;
    NZItem item;
    for (uint32_t i = 0; i < info.itemCount; i++) {
        nz_get_item(archive, i, &item);
        bytes += item.size;
        dirs += item.isDirectory;
        pathBytes += strlen(item.path);
    }
    printf("list: %.1f ms, %llu dirs, %llu bytes, %llu path bytes\n", (now() - t) * 1e3,
           (unsigned long long)dirs, (unsigned long long)bytes, (unsigned long long)pathBytes);

    if (argc > 3) {
        const bool test = strcmp(argv[3], "test") == 0;
        t = now();
        NZResult r = nz_extract(archive, NULL, 0, test ? NULL : argv[4], NULL,
                                test ? NZExtractTest : NZExtractOverwriteAll, &callbacks);
        printf("%s: %.0f ms, status=%d files=%llu folders=%llu failures=%llu progressCalls=%u\n",
               argv[3], (now() - t) * 1e3, r.status, (unsigned long long)r.fileCount,
               (unsigned long long)r.folderCount, (unsigned long long)r.failureCount, progressCalls);
        nz_close(archive);
        return r.status;
    }
    nz_close(archive);
    return 0;
}
